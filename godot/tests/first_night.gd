# FT1: a helper for tests/test_first_night_lines.gd: the first stretch of a night, played for real in no time. The rules
# run in the game's own room (net/local_room.gd alone, server/room.gd for a crew), each screen is the game's own link
# (client/play_link.gd), and what it shows goes to a real announcer with a fake clock and no audio, in the order
# client/main.gd does it. The players are only put where a player would walk to, and the readings are written in.
extends RefCounted

const LocalRoom = preload("res://net/local_room.gd")
const Worker = preload("res://tests/bed_worker.gd")
const RoomClient = preload("res://net/room_client.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const PlayLink = preload("res://client/play_link.gd")
const HintCues = preload("res://client/hint_cues.gd")
const TenantClock = preload("res://client/tenant_clock.gd")
const DayView = preload("res://client/day_view.gd")
const DealView = preload("res://client/deal_view.gd")
const AnnouncerScript = preload("res://client/announcer.gd")
const Game = preload("res://client/main.gd")
const Run = preload("res://sim/run.gd")
const Instr = preload("res://sim/instrument.gd")

const DT := 0.1
const WELCOME_MS := 2000

## The server's door with no sockets: what a client sends goes in, what the room sends goes to that client.
class PipeDoor extends WsServer:
	var clients := {}

	func _init() -> void:
		super._init("unused-test-secret", true, func(_s: String) -> void: pass)

	func send(id: String, text: String) -> void:
		if clients.has(id):
			(clients[id] as PipeClient).inbox.append(text)

	func kick(_id: String, _code: int, _reason: String) -> void:
		pass

## A friend's client with no socket.
class PipeClient extends RoomClient:
	var door: PipeDoor
	var pid := ""
	var inbox: Array[String] = []

	func _flush(now: float) -> void:
		while not _out.is_empty() and float(_out[0][0]) <= now:
			door.events.append({"kind": "message", "id": pid, "data": _out[0][1]})
			_out.pop_front()

	func poll(now: float) -> void:
		_now = now
		while not inbox.is_empty():
			_on_text(inbox.pop_front(), now)
		if client != null:
			client.receive(now)
		_flush(now)

## One screen: the link, the announcer and what else speaks, fed as client/main.gd feeds them.
class Screen:
	var id := ""
	var link: PlayLink
	var ann: Node
	var cues := HintCues.new()
	var beats := TenantClock.new()
	var deal: Control
	var s: Dictionary = {}
	var began := -1
	var call_now := false
	var bell_left := INF
	var log_from := 0
	var req_from := 0
	var said_from := 0
	## [ms, "asked" | "refused (why)" | "SPOKEN", line or moment, place, depth], and the moment after a spoken one
	var lines: Array = []
	## line id -> when it last stopped being said.
	var ended := {}
	var _saying := ""

	func frame(now: float) -> void:
		var ms := int(round(now * 1000.0))
		ann.clock_ms = ms
		s = link.step(now, {"dt": DT, "f": 0.0, "r": 0.0, "sprint": false, "creep": false, "yaw": 0.0, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0, "call": call_now})
		call_now = false
		if not s.has("me"):
			return
		var c := link.client()
		if began < 0:
			began = ms
		ann.place = str(link.plan_dict.get("place", ""))
		ann.late_floor = Game.late_floor_of(c.latest)
		ann.ward_called = Game.ward_called_on(c.latest)
		ann.days_on = s.get("day") != null
		ann.day_lock_on = DayView.lock_of(s.get("day")) != null
		if ann.has_method(&"see"):
			ann.see(s)
		ann.my_id = link.my_id()
		# The reel on the ride home holds the voice (client/main.gd hold_chatter).
		var day: Variant = s.get("day")
		var reel: Variant = (day as Dictionary).get("reel") if day is Dictionary else null
		ann.hold_chatter = bool(s.get("goingUp", false)) and reel is Dictionary and not bool((reel as Dictionary).get("skipped", false))
		var events: Array = s.get("events", [])
		if not events.is_empty():
			ann.tenant_latest = c.latest
			ann.on_events(events, 1, c.quota())
			for e: Dictionary in events:
				if str(e.type) == "newDay":
					ann.start_run(false)
		if str(s.phase) == "boarding":
			var bl := float(s["bellLeft"])
			if bell_left > Game.ANNOUNCE_BELL_AT and bl <= Game.ANNOUNCE_BELL_AT:
				ann.bell_soon()
			bell_left = bl
		else:
			bell_left = INF
		var welcomed := ms - began >= WELCOME_MS
		if welcomed and ms - began - WELCOME_MS < int(DT * 1000.0):
			ann.start_run(true, "first-night")
		if welcomed:
			ann.update()
		var beat := beats.step(c.latest)
		if str(beat["moment"]) != "" and welcomed:
			ann.tenant_beat(str(beat["moment"]), roundi(float((c.latest["tenant"] as Dictionary).get("len", 600.0)) / 60.0))
		_deal(c)
		cues.update(ann, s, c.latest, c.quota(), "", ms)
		_collect()

	func _deal(c: Variant) -> void:
		var latest: Dictionary = c.latest
		var aboard: Array[String] = []
		for row: Dictionary in latest["players"]:
			if str(row["status"]) == "ok" and bool(row.get("aboard", false)):
				aboard.append(str(row["id"]))
		var day: Variant = latest.get("day")
		deal.update(latest.get("deal"), link.my_id(), aboard, link.names(), c.tuning, float(s.get("hostNow", 0.0)), int(latest.get("depth", -1)),
			int(day["index"]) if day is Dictionary else 1, str(s.phase) == "riding")
		for line: String in deal.said:
			ann.deal_say(line)
		deal.said.clear()

	func _collect() -> void:
		var where := [ann.place, int(s.get("depth", -1))]
		for r: Dictionary in ann.request_log.slice(req_from):
			lines.append([int(r.at), "asked", str(r.moment)] + where)
		req_from = ann.request_log.size()
		for h: Dictionary in ann.hint_log.slice(log_from):
			if str(h.what) in ["requested", "refused"]:
				lines.append([int(h.at), "asked" if str(h.what) == "requested" else "refused (%s)" % str(h.why), str(h.moment)] + where)
		log_from = ann.hint_log.size()
		for h: Dictionary in ann.history.slice(said_from):
			lines.append([int(h.at), "SPOKEN", str(h.id)] + where + [str(h.moment)])
		said_from = ann.history.size()
		var now_saying := str(ann.current.get("id", ""))
		if _saying != "" and now_saying != _saying:
			ended[_saying] = int(ann.clock_ms)
		_saying = now_saying

	## When `moment` was first spoken at `depth` ("" place: any), or -1.
	func spoken(moment: String, depth := -9, place := "") -> int:
		for l: Array in lines:
			if l[1] == "SPOKEN" and l[5] == moment and (depth == -9 or l[4] == depth) and (place == "" or l[3] == place):
				return int(l[0])
		return -1

	## When the line of `moment` last spoken stopped, or -1.
	func stopped(moment: String) -> int:
		for l: Array in lines:
			if l[1] == "SPOKEN" and l[5] == moment:
				return int(ended.get(l[2], -1))
		return -1

	func first_asked(moment: String) -> int:
		for l: Array in lines:
			if l[1] == "asked" and l[2] == moment:
				return int(l[0])
		return -1

	func times(moment: String) -> int:
		return lines.filter(func(l: Array) -> bool: return l[1] == "SPOKEN" and l[5] == moment).size()

	## How often `moment` was let into the queue (the gate's refusals are not counted).
	func asked(moment: String, place := "", depth := -9) -> int:
		return lines.filter(func(l: Array) -> bool: return l[2] == moment and l[1] == "asked" and (place == "" or l[3] == place) and (depth == -9 or l[4] == depth)).size()

	func table() -> String:
		var out := PackedStringArray()
		for l: Array in lines:
			out.append("- %6.1f s  %s %d  %s  %s" % [(int(l[0]) - began) / 1000.0, l[3], l[4], l[1], l[2]])
		return "\n".join(out)

var screens: Array[Screen] = []
var local: LocalRoom = null
var room: Room = null
var clock := 0.0
## How this crew plays: seconds before stepping out, on the floor before the call, and before stepping onto a side.
var out_after := 1.0
var work := 4.0
var board_after := 0.5
var practice_board_after := 0.5
## The floor whose work meets the day's quota: the crew rides home from it.
var bank_from := 2
var _phase := ""
var _since := 0.0
var _paid := ""

static func _announcer() -> Node:
	var a: Node = AnnouncerScript.new()
	a.fake = true
	a.persist = false
	if &"fake_beats" in a:
		a.fake_beats = true
	a.clock_ms = 0
	a._rng.seed = 7
	a.use_manifest(JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json")))
	# AV7A: the first ride line is chosen, not dealt: the longest (ride_3) runs so far into the first floor that a crew this
	# quick has met its quota before the Tenant's line, on the old deck too. Which line is dealt is not what is tested here.
	a.decks["ride"] = ["ride_1"]
	return a

func _screen(id: String, link: PlayLink) -> void:
	var sc := Screen.new()
	sc.id = id
	sc.link = link
	sc.ann = _announcer()
	sc.deal = DealView.new()
	screens.append(sc)

func alone(seed_text: String, practice := true) -> void:
	local = LocalRoom.new()
	local.open_local(seed_text, "ANN", true)
	local.days = true
	local.orientation_campaign = practice
	local.late_archive_root = ""
	local.set_ready(true)
	_screen("", PlayLink.new(local, true))

func crew(seed_text: String, n: int) -> void:
	var door := PipeDoor.new()
	room = Room.new(door, func(_s: String) -> void: pass)
	room.fixed_seed = seed_text
	room.orientation_campaign = true
	for i in n:
		var c := PipeClient.new()
		c.profile_directory = ""
		c.door = door
		c.pid = "c%d" % (i + 1)
		door.clients[c.pid] = c
		door.events.append({"kind": "joined", "id": c.pid, "name": "P%d" % (i + 1)})
		_screen(c.pid, PlayLink.new(c, false))
		c.set_ready(true)

func host() -> Variant:
	return local.host if local != null else room.host

func _put(i: int, u: float, v: float) -> void:
	var st: Run.RunState = host().state
	var body := Run.car_body(st.car, u, v)
	if local != null:
		screens[i].link.body = body
	else:
		host().place_player(screens[i].id, body)

## The readings a crew would bring: this floor's quota, and today's too on the floor they ride home from; and the floor's
## job done, where it has one (BC1).
func _earn() -> void:
	var st: Run.RunState = host().state.copy()
	st.floor_earned = maxf(st.floor_earned, float(st.floor_needed) + 5.0)
	if st.days:
		st.day_earned = float(Run.day_quota_now(st)) + 5.0 if st.depth >= bank_from else st.day_earned + 5.0
	Worker.sign_off(st)
	host().state = st

func step() -> void:
	clock += DT
	if room != null:
		room.update(clock)
	for sc in screens:
		sc.frame(clock)
	if host() == null or screens.any(func(x: Screen) -> bool: return not x.s.has("me")):
		return
	var st: Run.RunState = host().state
	var key := "%d/%s" % [st.depth, st.phase]
	if key != _phase:
		_phase = key
		_since = clock
	var t := clock - _since
	var n := screens.size()
	match st.phase:
		&"unloading":
			if t >= out_after and t < out_after + DT:
				for i in n:
					_put(i, -0.8, (i - (n - 1) * 0.5) * 0.7)
		&"away":
			if t >= work and _paid != str(st.depth):
				_paid = str(st.depth)
				_earn()
			elif t >= work + 1.0 and fmod(t, 1.0) < DT:
				screens[0].call_now = true
		&"boarding":
			var wait := practice_board_after if st.orientation else board_after
			if t >= wait and t < wait + DT:
				var bank: bool = st.orientation or st.depth >= bank_from
				for i in n:
					_put(i, 1.35 + 0.9 * (i % 2), -0.55 if bank else 0.55)

## Plays until `until` holds (called with the host's state) or `secs` have gone; whether it held.
func play(secs: float, until: Callable) -> bool:
	var end := clock + secs
	while clock < end:
		step()
		if host() != null and until.call(host().state):
			return true
	return false

func wait(secs: float) -> void:
	var end := clock + secs
	while clock < end:
		step()

func close() -> void:
	for sc in screens:
		sc.link.rc.leave()
		sc.ann.free()
		sc.deal.free()
	if room != null and room.host != null:
		room.host.close()
	screens.clear()
