# A helper for tests/test_host_texts.gd and tools/host_step_bench.gd, not a test file itself: the room the home server
# runs (server/room.gd) with pretend players who walk and speak as real ones do, and the way the host wrote its
# messages before HN1 (the whole world again for every player), kept as the yardstick for the bytes and for the time.
extends RefCounted

const Room = preload("res://server/room.gd")
const Host = preload("res://net/host.gd")
const WsServer = preload("res://net/ws_server.gd")
const Transport = preload("res://net/transport.gd")
const Session = preload("res://net/session.gd")
const Protocol = preload("res://net/protocol.gd")
const JsJson = preload("res://net/jsjson.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Bot = preload("res://sim/bot.gd")

const DT := 0.05

# ---------------------------------------------------------------------------------------------
# The old way. Do not make it faster: it is what the new way is measured and compared with.

## The number's text by the exact writer alone (after the old short way for up to three places).
static func old_num(x: float) -> String:
	if is_nan(x) or is_inf(x):
		return "null"
	if x == 0.0:
		return "0"
	var neg := x < 0.0
	var a := absf(x)
	if a < 1e15:
		for j in 4:
			var p := JsJson._p10[j]
			var v := a * p
			var n := roundf(v)
			if n < 1e15 and n / p == a:
				var text := JsJson._place(str(int(n)), j)
				return "-" + text if neg else text
	var r := JsJson._shortest(a)
	var text := JsJson._layout(r[0], r[1])
	return "-" + text if neg else text

static func old_quote(s: String) -> String:
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 0x20 or c == 0x22 or c == 0x5c:
			return JsJson._quote(s)
	return "\"" + s + "\""

static func old_text(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			return old_num(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return old_quote(String(v))
		TYPE_ARRAY:
			var a: Array = v
			var parts := PackedStringArray()
			for x: Variant in a:
				parts.append(old_text(x))
			return "[" + ",".join(parts) + "]"
		TYPE_PACKED_FLOAT64_ARRAY:
			var pa: PackedFloat64Array = v
			var parts2 := PackedStringArray()
			for x in pa:
				parts2.append(old_num(x))
			return "[" + ",".join(parts2) + "]"
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var parts3 := PackedStringArray()
			for k: Variant in d:
				parts3.append(old_quote(str(k)) + ":" + old_text(d[k]))
			return "{" + ",".join(parts3) + "}"
	push_error("cannot write a %s" % type_string(typeof(v)))
	return "null"

## A player's own world as it was made: the shared one, or a copy of it with their nerve and split put in.
static func old_world_for(h: Host, shared: Dictionary, p: Host.HostPlayer) -> Dictionary:
	if not p.in_run:
		return shared
	var nerve := Run.shows_nerve(h.state)
	var split: Variant = Host.Split.view(h.state, p.id)
	if not nerve and split == null:
		return shared
	var own := shared.duplicate()
	if nerve:
		own["nerve"] = Run.Nerve.view(Run.nerve_of(h.state, p.id))
	if split != null:
		own["split"] = split
	return own

## Everything the host sends at the end of a step, as it was made: {peer: text}. Changes nothing in the host.
static func old_send(h: Host, ht: float) -> Dictionary:
	var out := {}
	var w := h.world()
	var text := old_text(Protocol.enc_world(w))
	for p: Host.HostPlayer in h._players.values():
		if not p.connected or p.left or not p.joined:
			continue
		var evs := PackedStringArray()
		var bytes := 0
		for i in range(p.ack_event, h.event_log.size()):
			var logged := h.event_log[i]
			var et := logged.text
			if logged.e.get("type") == "doorwayShadow" and logged.e.get("playerId") != p.id:
				et = '{"type":"privateEvent"}'
			var b := et.length() + 1
			if evs.size() > 0 and bytes + b > Session.EVENT_BUDGET:
				break
			evs.append(et)
			bytes += b
		var place: Variant = p.place if (p.place != null and int(p.place["seq"]) > p.place_ack) else null
		var echo: Variant = [p.echo[0], ht - float(p.echo[1])] if p.echo != null else null
		var st: Variant = p.stamina if p.in_run else null
		var own := old_world_for(h, w, p)
		var world := text if is_same(own, w) else old_text(Protocol.enc_world(own))
		var parts := PackedStringArray([
			old_num(ht), str(p.last_seq),
			old_text(echo) if echo != null else "0",
			str(p.ack_seen), str(p.ack_event + 1),
			"[" + ",".join(evs) + "]",
			old_text(Protocol._enc_place(place)) if place != null else "0",
			old_text(Protocol._enc_tank(st)) if st != null else "0",
		])
		out[p.peer] = "[%d,\"S\",[%s],%s]" % [Protocol.PROTOCOL_VERSION, ",".join(parts), world]
	return out

# ---------------------------------------------------------------------------------------------
# The room.

## The door without sockets: what the room sends is kept, the newest snapshot of each player apart.
class Door extends WsServer:
	var snaps := {}
	var sent := 0

	func _init() -> void:
		super._init("x", true, func(_l: Variant) -> void: pass)

	func send(id: String, text: String) -> void:
		last_sent = true
		sent += 1
		if text.begins_with("n") and text.substr(0, 24).contains("\"S\""):
			snaps[id] = text.substr(text.find("|") + 1)

	func last_heard(_id: String) -> float:
		return INF

	func kick(id: String, code: int, reason: String) -> void:
		push_error("the room put %s out: %d %s" % [id, code, reason])

## Takes what the host sends and does nothing with it.
class Sink extends Transport.Transport:
	var texts := {}
	func send(to: String, data: String) -> void:
		texts[to] = data

class Player:
	var id := ""
	var k := 0
	var seq := 0
	var epoch := -1
	var bot: Bot.Bot = null
	var plan: Variant = null
	var place := 0
	## Says nothing any more, though the door still holds them.
	var mute := false

class Crew:
	var door := Door.new()
	var room: Room
	var now := 0.0
	var players: Array[Player] = []

	## `depth`: the floor the room's own picker starts on (0 the prison), or past it by the host's own move.
	func _init(seed: String, n: int, depth: int) -> void:
		Session.deck = Places.FULL
		room = Room.new(door, func(_l: Variant) -> void: pass)
		room.fixed_seed = seed
		room.configure_campaign_trades({})
		for _i in n:
			join()
		room.update(now)
		var start := mini(depth, 7)
		_ask(0, {"t": "startOn", "depth": start})
		room.update(now)
		for i in n:
			_ask(i, {"t": "ready", "on": true})
		while room.host == null and now < 20.0:
			now += DT
			room.update(now)
		step()
		if depth > 7:
			room.host.move_crew(depth, "P1")
			step()
			step()

	func join() -> Player:
		var p := Player.new()
		p.k = players.size()
		p.id = "c%d" % (p.k + 1)
		players.append(p)
		door.events.append({"kind": "joined", "id": p.id, "name": "P%d" % (p.k + 1)})
		return p

	func ready(p: Player) -> void:
		_ask(p.k, {"t": "ready", "on": true})

	func leave(p: Player) -> void:
		p.mute = true
		door.events.append({"kind": "left", "id": p.id})

	func _ask(i: int, m: Dictionary) -> void:
		door.events.append({"kind": "message", "id": players[i].id, "data": "m|" + JSON.stringify(m)})

	func host() -> Host:
		return room.host

	## Everybody speaks, and the room runs its step.
	func step() -> void:
		now += DT
		for p in players:
			if not p.mute:
				_speak(p)
		room.update(now)

	func _say(p: Player, m: Dictionary) -> void:
		door.events.append({"kind": "message", "id": p.id, "data": "n%d|%s" % [room.epoch, Protocol.encode(m)]})

	func _speak(p: Player) -> void:
		var h := room.host
		if h == null:
			return
		if p.epoch != room.epoch:
			p.epoch = room.epoch
			p.place = 0
			p.bot = null
			_say(p, {"type": "join", "name": "P%d" % (p.k + 1), "ct": now})
			return
		var hp: Host.HostPlayer = h._players.get(p.id)
		if hp == null or not hp.joined:
			return
		var s := h.state
		if hp.in_run and hp.body != null:
			var seq := int(hp.place["seq"]) if hp.place != null else 0
			if p.bot == null or p.plan != s.plan or seq != p.place or Vector2(hp.body.x - p.bot.body.x, hp.body.z - p.bot.body.z).length() > 1.5:
				p.bot = Bot.create_bot(s.plan, "%s/%d" % [p.id, h.tick], s.seed, 0.7, false, Move.cell_of(s.plan, hp.body))
				p.bot.body = hp.body
				p.plan = s.plan
				p.place = seq
			if h._ward_review == null and s.phase not in [&"riding", &"arriving", &"ended"]:
				var out_at := Move.body_at_cell(s.plan, s.plan.landing)
				var gap := Vector2(out_at.x - p.bot.body.x, out_at.z - p.bot.body.z)
				if _aboard(p.id) and s.phase == &"unloading" and s.depth > 0 and gap.length() > 0.2:
					# Out of the lift, straight to the landing; from there the bots know their way.
					var to := gap.limit_length(0.1)
					p.bot.body = Move.Body.make(p.bot.body.x + to.x, p.bot.body.z + to.y, out_at.level, out_at.y)
				else:
					Bot.step_bot(s.plan, p.bot, DT, null, INF, Run.solids_in(s))
			else:
				p.bot.yaw = wrapf(p.bot.yaw + 0.037, -PI, PI)
		p.seq += 1
		var b: Move.Body = p.bot.body if p.bot != null else Move.Body.make(0.0, 0.0, 0, 0.0)
		var out := s.phase not in [&"riding", &"arriving", &"ended"]
		_say(p, {"type": "input", "seq": p.seq, "ct": now, "body": b, "eye": 1.6, "yaw": p.bot.yaw if p.bot != null else 0.0,
			"pitch": p.bot.pitch if p.bot != null else 0.0, "hFovDeg": Bot.BOT_HFOV_DEG, "vFovDeg": Bot.BOT_VFOV_DEG,
			"raised": out and (h.tick / 60 + p.k) % 3 != 0, "holdDoors": false, "seeing": false,
			"gait": String(p.bot.move_gait) if p.bot != null else "walk", "use": (h.tick / 40 + p.k) % 4 == 0, "calls": 0, "pickUps": h.tick / 100,
			"ackEvent": maxi(0, h.event_log.size() - (p.k % 3)), "ackHt": s.t, "renderTime": maxf(0.0, s.t - 0.1), "placeAck": p.place, "seen": []})

	func _aboard(id: String) -> bool:
		return room.host.state.players.any(func(rp: Run.RunPlayer) -> bool: return rp.id == id and rp.aboard)

	func in_run(p: Player) -> bool:
		var hp: Host.HostPlayer = room.host._players.get(p.id) if room.host != null else null
		return hp != null and hp.in_run

	func close() -> void:
		if room.host != null:
			room.host.close()

	## The host's sending again, into nowhere, with nothing left changed: [the texts, microseconds].
	func send_again() -> Array:
		var h := room.host
		var sink := Sink.new()
		var real: Transport.Transport = h._transport
		var kept := [h._tune_list_due, h._tune_last_full, h.stats.snapshots, h.stats.snapshot_bytes, h.stats.max_snapshot_bytes]
		h._transport = sink
		var t0 := Time.get_ticks_usec()
		h._send_snapshots(h.host_time(now))
		var us := Time.get_ticks_usec() - t0
		h._transport = real
		h._tune_list_due = kept[0]
		h._tune_last_full = kept[1]
		h.stats.snapshots = kept[2]
		h.stats.snapshot_bytes = kept[3]
		h.stats.max_snapshot_bytes = kept[4]
		return [sink.texts, us]
