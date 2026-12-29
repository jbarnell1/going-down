# Whole runs, headless: bots play the game from its start as players do, day after day, and every tick is checked.
# Used by tools/whole_runs.gd (wide: many seeds) and tests/test_whole_runs.gd (the quick list's few).
#
# HOW A GAME IS BEGUN. Alone: net/local_room.gd opened, set and made ready with the calls client/main.gd _play_alone
# makes. A crew: server/room.gd, the room the home server runs, behind a door with no socket (class Door): each player
# joins it, presses ready, the count runs, and the room starts the run itself. Every player has the game's own client
# (net/room_client.gd, class Line: only the socket is replaced) and the game's own step (client/play_link.gd), so a
# screen's plan comes only from what that screen was sent, and a body moves only by the screen's own walk, with its
# walls, furniture, stamina and holds, and is then judged by the host as any player's is.
#
# THE BOTS (class Bot) press what a player presses, and nothing else reaches the host. They do look at the host's state
# to decide (where the resident is, which switch is which): the point is to play widely, not fairly.
#
# THE CHECKS (class Game: _check_*) write a fault as one line with the seed, the crew's size, the day, the floor and the
# second. A bot that is slow or caught is no fault. Everything a bot draws comes from the seed: same seed, same run.
#
# The start switches the home server gives (tools/whole_runs.gd START) are read from the engine's own arguments by
# net/host_rules.gd, so the wide runner is started with them; the quick test turns on what tests can turn on.
extends RefCounted

const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const RoomClient = preload("res://net/room_client.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const PlayLink = preload("res://client/play_link.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Client = preload("res://net/client.gd")
const Protocol = preload("res://net/protocol.gd")
const JsJson = preload("res://net/jsjson.gd")
const Host = preload("res://net/host.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Follow = preload("res://sim/follow.gd")
const Bot0 = preload("res://sim/bot.gd")
const Stamina = preload("res://sim/stamina.gd")
const Instr = preload("res://sim/instrument.gd")
const Entity = preload("res://sim/entity.gd")
const Seek = preload("res://sim/seek.gd")
const Hides = preload("res://sim/hides.gd")
const Playroom = preload("res://sim/playroom.gd")
const Furniture = preload("res://sim/furniture.gd")
const Findables = preload("res://sim/findables.gd")
const Inventory = preload("res://sim/inventory.gd")
const Prison = preload("res://sim/prison.gd")
const Shop = preload("res://sim/shop.gd")
const Recreation = preload("res://sim/recreation.gd")
const Deal = preload("res://sim/deal.gd")
const Contract = preload("res://sim/contract.gd")
const Effects = preload("res://sim/dangers/effects.gd")
const Breakers = preload("res://sim/dangers/breakers.gd")
const Standpipes = preload("res://sim/dangers/standpipes.gd")
const LensLock = preload("res://sim/dangers/lens_lock.gd")
const Ward = preload("res://sim/ward/state.gd")
const WardLayout = preload("res://sim/ward/layout.gd")
const WardRoute = preload("res://client/ward/route.gd")
const WardBots = preload("res://sim/ward/bots.gd")
const HostRules = preload("res://net/host_rules.gd")
const Walls = preload("res://sim/walls.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Assignment = preload("res://sim/assignment.gd")
const CallLine = preload("res://sim/dangers/wrong_address.gd")
const M = preload("res://sim/jsmath.gd")

const DT := 0.05
const RADIUS := 0.3

# ---------------------------------------------------------------------------------------------
# The log: every engine or script error or warning while a run is played is a fault of that run.

class Tap extends Logger:
	var mutex := Mutex.new()
	var rows: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		if rows.size() < 50:
			rows.append("%s (%s:%d %s)" % [rationale if not rationale.is_empty() else code, file, line, function])
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> Array[String]:
		mutex.lock()
		var out := rows
		rows = []
		mutex.unlock()
		return out

# ---------------------------------------------------------------------------------------------
# A crew's door and lines, without sockets.

class Door extends WsServer:
	var lines := {}
	var bytes := 0
	var kicked: Array[String] = []

	func _init() -> void:
		super._init("x", true, func(_l: Variant) -> void: pass)

	func send(id: String, text: String) -> void:
		bytes += text.length()
		last_sent = lines.has(id)
		if last_sent:
			(lines[id] as Line).inbox.append(text)

	func last_heard(id: String) -> float:
		return (lines[id] as Line)._now if lines.has(id) else -INF

	func kick(id: String, code: int, reason: String) -> void:
		kicked.append("%s %d %s" % [id, code, reason])

class Line extends RoomClient:
	var door: WeakRef
	var cid := ""
	var inbox: Array[String] = []
	var longest := 0
	## A line that loses most of what it is sent: only every so many-th snapshot comes (the first player's all do).
	var every := 1
	var _count := 0
	## Snapshots this screen was handed and would not take (net/client.gd drops a message its decoder refuses without a
	## word, and the player's screen stands still), and the newest of them.
	var refused := 0
	var refused_text := ""
	## The newest snapshot handed to the screen.
	var newest_text := ""

	func open(d: Door, id: String, name: String) -> void:
		door = weakref(d)
		cid = id
		_name = name
		d.lines[id] = self
		d.events.append({"kind": "joined", "id": id, "name": name})

	func _flush(_n: float) -> void:
		var d: Door = door.get_ref()
		while not _out.is_empty():
			var text := str(_out.pop_front()[1])
			longest = maxi(longest, text.length())
			d.events.append({"kind": "message", "id": cid, "data": text})

	func poll(now: float) -> void:
		_now = now
		var texts := inbox
		inbox = []
		var given := false
		for text in texts:
			var snap := text.substr(0, 24).contains("\"S\"")
			if every > 1 and snap:
				_count += 1
				if _count % every != 0:
					continue
			_on_text(text, now)
			if snap and client != null and client.id != null and text.begins_with("n%d|" % _epoch_joined):
				given = true
				newest_text = text.substr(text.find("|") + 1)
		if client != null:
			var was := newest_tick(client)
			client.receive(now)
			if given and newest_tick(client) == was:
				refused += 1
				refused_text = newest_text
		_flush(now)

	static func newest_tick(c: Client) -> int:
		return int((c.latest as Dictionary)["tick"]) if c != null and c.latest is Dictionary else -1

	## Which parts of a snapshot the decoder will not have: each is put alone into the same message without any.
	const PARTS := ["day", "seek", "quota", "annex", "downs", "watch", "reloc", "lonely", "solid", "tune", "find", "inv", "shop"]

	static func why_refused(text: String) -> String:
		if Protocol.decode(text) != null:
			return "nothing: the decoder takes it"
		var p := JsJson.parse(text)
		if not p.ok or not p.value is Array or (p.value as Array).size() != 4 or not p.value[3] is Array or (p.value[3] as Array).size() < 15:
			return "its whole: it does not read as a snapshot"
		var msg: Array = p.value
		var world: Array = msg[3]
		var bare := world.slice(0, 15)
		while bare.size() < Protocol.WORLD_FLOOR_EXTENSIONS_INDEX:
			bare.append(null)
		bare.append({})
		var takes := func(w: Array) -> bool: return Protocol.decode(JsJson.stringify([msg[0], msg[1], msg[2], w])) != null
		if not takes.call(bare):
			return "its first part (players, lift, residents) or its head"
		var out: Array[String] = []
		for i in range(15, world.size()):
			if world[i] == null:
				continue
			var parts := {}
			if i == Protocol.WORLD_FLOOR_EXTENSIONS_INDEX and world[i] is Dictionary:
				parts = world[i]
			else:
				parts[PARTS[i - 15] if i - 15 < PARTS.size() else str(i)] = world[i]
			for k: String in parts:
				var w := bare.duplicate()
				w[i] = {k: parts[k]} if i == Protocol.WORLD_FLOOR_EXTENSIONS_INDEX else parts[k]
				if not takes.call(w):
					out.append("its %s: %s" % [k, JsJson.stringify(parts[k]).left(200)])
		return " and ".join(out) if not out.is_empty() else "its parts together, not one alone"

## The game's own step of a screen, without the dictionary it draws from (nothing of the play is in it).
class Screen extends PlayLink:
	func _snapshot(c: Client, _f: Client.Frame, _latest: Dictionary, _me: Variant, _phase: String, _raised: bool) -> Dictionary:
		# What the real screen's own walk takes from the events (client/play_link.gd _snapshot): a carton being drunk
		# stops the sprint here as on the host, and a full tank is full on both. The rest is drawing.
		var mid := str(c.id)
		while _ev_index < c.events.size():
			var e: Dictionary = c.events[_ev_index]
			_ev_index += 1
			match str(e.get("type", "")):
				"secondWind":
					if str(e.playerId) == mid and int(e.depth) == c.local_depth and int(e.day) == c.day_index:
						tank = Stamina.Stamina.make(1.0, false, tank.tank)
				"itemUsed":
					if str(e.playerId) == mid and str(e.get("item", "")) == "juice":
						drink_until = float(e.get("until", -INF))
				"drank":
					if str(e.playerId) == mid:
						drink_until = -INF
						tank = Stamina.Stamina.make(1.0, false, tank.tank)
		return {}

# ---------------------------------------------------------------------------------------------
# The floor's ground on foot: every quarter metre where a body of a player's size is clear of walls and solid things,
# joined where the game's walk goes from one to the next (stairs change the level as sim/move.gd does). The bots find
# their ways on it, and what is not joined to the lift cannot be reached.

class Ground extends RefCounted:
	const STEP := 0.25
	var star := AStar3D.new()
	var plan: Floor.FloorPlan
	var gw := 0
	var gh := 0
	var start := -1
	var from_lift := {}
	static var kept := {}
	static var order: Array[String] = []

	static var last: Ground = null
	static var last_plan: Floor.FloorPlan = null
	static var last_t := -INF
	static var built := 0
	static var built_ms := 0

	static func of(s: Run.RunState) -> Ground:
		# A danger's doors open again: the ground is the floor's with every door open.
		var shut: bool = s.dangers != null and not (s.dangers as Effects.DangerFloor).doors.is_empty()
		if last_plan == s.plan and s.t >= last_t and (shut or s.t < last_t + 2.0):
			return last
		last = _find(s)
		last_plan = s.plan
		last_t = s.t
		return last

	static func _find(s: Run.RunState) -> Ground:
		var solids := Run.solids_in(s)
		var key := "%s|%d|%s|%s" % [s.plan.seed, s.depth, s.plan.skeleton, Game._solids_text(solids)]
		if kept.has(key):
			return kept[key]
		var t0 := Time.get_ticks_msec()
		var g := Ground.new(s.plan, solids)
		built += 1
		built_ms += Time.get_ticks_msec() - t0
		kept[key] = g
		order.append(key)
		if order.size() > 6:
			kept.erase(order.pop_front())
		return g

	var _shut := PackedByteArray()

	func _init(p: Floor.FloorPlan, solids: Move.Solids) -> void:
		plan = p
		var per := int(round(p.cell_size / STEP))
		gw = p.width * per
		gh = p.height * per
		_shut.resize(gw * gh * 2)
		for level in 2:
			var seen := {}
			for cy in p.height:
				for cx in p.width:
					if not Floor.is_walkable(p, level, cx, cy):
						continue
					var segs := Walls.segments_near(p, level, cx, cy)
					for i in range(0, segs.size(), 4):
						var q := Vector4(segs[i], segs[i + 1], segs[i + 2], segs[i + 3])
						if not seen.has(q):
							seen[q] = true
							_block(level, minf(q.x, q.z), minf(q.y, q.w), maxf(q.x, q.z), maxf(q.y, q.w))
			if solids != null:
				var b: PackedFloat64Array = solids.boxes[level]
				for i in range(0, b.size(), 4):
					_block(level, b[i], b[i + 1], b[i + 2], b[i + 3])
		var at := p.landing
		star.reserve_space(65536)
		start = _id(at.level, at.x * per + per / 2, at.y * per + per / 2)
		star.add_point(start, _point(start))
		var known := {start: true}
		var todo: Array[int] = [start]
		var steps := {}
		var size := gw * gh
		while not todo.is_empty():
			var n: int = todo.pop_back()
			var level := n / size
			var ix := n % gw
			var iz := n / gw % gh
			for d in 4:
				var jx := ix + (1 if d == 0 else (-1 if d == 1 else 0))
				var jz := iz + (1 if d == 2 else (-1 if d == 3 else 0))
				if jx < 1 or jz < 1 or jx >= gw - 1 or jz >= gh - 1:
					continue
				var nl := level
				if jx / per != ix / per or jz / per != iz / per:
					var sk := ((level * p.height + iz / per) * p.width + ix / per) * 4 + d
					if not steps.has(sk):
						var to := Move._level_after_step(p, Floor.Pos.make(level, ix / per, iz / per), jx / per, jz / per)
						steps[sk] = to if to >= 0 and Floor.is_walkable(p, to, jx / per, jz / per) else -1
					nl = steps[sk]
					if nl < 0:
						continue
				var m := nl * size + jz * gw + jx
				if _shut[m] != 0:
					continue
				if not known.has(m):
					known[m] = true
					star.add_point(m, _point(m))
					todo.append(m)
				star.connect_points(n, m, false)
		for n: int in known:
			for d: int in [gw + 1, gw - 1]:
				var m := n + d
				if known.has(m) and known.has(n + gw) and known.has(n + d - gw) and star.are_points_connected(n, n + gw, false) and star.are_points_connected(n + gw, m, false):
					star.connect_points(n, m)

	## No body's middle within its own radius of this wall or box.
	func _block(level: int, x0: float, z0: float, x1: float, z1: float) -> void:
		var r := RADIUS + 0.005
		for iz in range(maxi(0, ceili((z0 - r) / STEP)), mini(gh - 1, floori((z1 + r) / STEP)) + 1):
			var dz := maxf(maxf(z0 - iz * STEP, iz * STEP - z1), 0.0)
			for ix in range(maxi(0, ceili((x0 - r) / STEP)), mini(gw - 1, floori((x1 + r) / STEP)) + 1):
				var dx := maxf(maxf(x0 - ix * STEP, ix * STEP - x1), 0.0)
				if dx * dx + dz * dz < r * r:
					_shut[level * gw * gh + iz * gw + ix] = 1

	func _id(level: int, ix: int, iz: int) -> int:
		return level * gw * gh + iz * gw + ix

	## Points of the upper level are far away, so the nearest point is on the right one.
	func _point(n: int) -> Vector3:
		return Vector3(n % gw * STEP, n / (gw * gh) * 100.0, n / gw % gh * STEP)

	func nearest(x: float, z: float, level: int) -> int:
		return star.get_closest_point(Vector3(x, level * 100.0, z))

	## How far the nearest ground one can walk to from the lift is from a point.
	func off(x: float, z: float, level: int) -> float:
		return star.get_point_position(nearest(x, z, level)).distance_to(Vector3(x, level * 100.0, z))

	func way(from: Move.Body, x: float, z: float, level: int) -> PackedVector3Array:
		return star.get_point_path(nearest(from.x, from.z, from.level), nearest(x, z, level), true)

# ---------------------------------------------------------------------------------------------
# The Hanging Ward's walk for a screen without a picture: client/ward/floor.gd walk and _sync, on the screen's own
# model built from the block it was sent (seed and layout). The falls of an open edge are left out: the hop's live
# setting ships at 0, and with it no edge is open.

class WardWalk extends RefCounted:
	var stumble_hold := 0.5
	var fall_lip_new: Move.Body = null
	var model: Ward
	var seed_value := 0
	var wire: Array = []
	var _sent := {}
	var _last_seq := -1

	func _init(seed_: int, layout: Array) -> void:
		seed_value = seed_
		wire = layout
		model = Ward.new(seed_, WardLayout.from_wire(layout))

	func sync(ward: Dictionary) -> void:
		model.bridge_lowered = bool(ward.get("bridgeLowered", false))
		model.phase = StringName(str(ward.get("phase", "unloading")))
		var doors: Array = ward.get("doors", [])
		for i in doors.size():
			model.requested_doors[i] = bool(doors[i])
		var inner: Variant = (ward.get("extras", {}) as Dictionary).get("inner")
		if inner is Array:
			model.set_inner_doors_wire(inner)

	func walk(body: Move.Body, dx: float, dz: float, careful := false, _open := false) -> Move.Body:
		var from := Vector3(body.x, body.y, body.z)
		var to := model.walk(from, Vector2(dx, dz), careful)
		if to == from:
			return body
		var y := snappedf(to.y, 0.01)
		var exact := Vector3(snappedf(to.x, 0.01), y, snappedf(to.z, 0.01))
		if model.walk_clear(exact, exact):
			return Move.Body.make(to.x, to.z, body.level, to.y)
		var best := Vector3.INF
		for gx: float in [floorf(to.x * 100.0) / 100.0, ceilf(to.x * 100.0) / 100.0]:
			for gz: float in [floorf(to.z * 100.0) / 100.0, ceilf(to.z * 100.0) / 100.0]:
				var c := Vector3(gx, y, gz)
				if c.distance_to(to) < best.distance_to(to) and model.walk_clear(c, c) and model.walk_clear(from, c):
					best = c
		if best == Vector3.INF:
			return body
		return Move.Body.make(best.x, best.z, body.level, best.y)

	func reconcile(own: Move.Body, host_body: Move.Body, sent: int, ack: int, placed: bool) -> Move.Body:
		if placed:
			_sent.clear()
			_last_seq = sent
			return own
		if sent != _last_seq:
			_last_seq = sent
			_sent[sent] = own
		var at := Vector3(host_body.x, host_body.y, host_body.z)
		if _sent.has(ack):
			var was: Move.Body = _sent[ack]
			for k: int in _sent.keys():
				if k < ack:
					_sent.erase(k)
			if Vector3(was.x, was.y, was.z).distance_to(at) > 0.03:
				_sent.clear()
				return host_body
		return own

# ---------------------------------------------------------------------------------------------
# One whole game.

class Game:
	var seed := ""
	var n := 1
	var prelude := true
	var now := 0.0
	var ticks := 0
	var solo: LocalRoom = null
	var room: Room = null
	var door: Door = null
	var bots: Array[Bot] = []
	var faults: Array[Dictionary] = []
	var log_lines: Array[String] = []
	var verbose := false
	## Tests and hunting faults: a line for every player each `trace` seconds.
	var trace := 0.0
	## What was played: floors by place, errands done, how floors ended, time per tick and snapshot sizes by place.
	var floors := {}
	var did := {}
	var tick_us := {}
	var snap := {}
	var days_done := 0
	var wipes := 0
	var ended := ""
	var digest := 0
	var tap: Tap = null
	## Checks to leave out (tests only).
	var _floor_key := ""
	var _arrived := false
	var _floor_at := 0.0
	var _screens_at := -1.0
	var _ev := 0
	var _wallet := {}
	var _credit_delta := {}
	var _bad := {}
	var _seen_fault := {}
	var _nobody_since := -1.0
	var _phase := &""
	var _phase_at := 0.0
	var _arrival_at := -1.0
	var _stakes := {}
	var _trained := {}
	var _solo_sent := 0
	## The host's own setting "pay rate up close", asked for as a host does (0: the game's own 140), with
	## "quota grows, a floor" at 1, so floors go by sooner.
	var rate := 0.0
	## The game's own floor picker ("START ON"): -1 a game from the first floor, else the floor it starts on.
	var start := -1
	var _reach_queue: Array = []
	var _dead: Dictionary = {}
	## Where the real time goes: the bots' thinking, the screens' step (with the host's alone), the host's, the checks (microseconds).
	var cost := [0, 0, 0, 0]
	var polled := 0.0
	var _epoch := 0
	var _apart := {}

	func _init(seed_: String, n_: int, prelude_ := true) -> void:
		seed = seed_
		n = n_
		prelude = prelude_

	func begin() -> void:
		Session.deck = Places.FULL
		if n == 1:
			# client/main.gd _play_alone and _open_ready's I'M READY.
			solo = LocalRoom.new()
			solo.open_local(seed, "Ash", true, "", 0)
			solo.days = true
			solo.orientation_campaign = prelude
			solo.badge_search = true
			solo.quick_fingers = true
			solo.long_burn = true
			solo.field_dressing = true
			solo.steady_gaze = true
			solo.throwing_arm = true
			solo.open_settings("")
			solo.late_archive_root = ""
			bots.append(Bot.new(self, Screen.new(solo, true), "me", 0))
			solo.poll(0.0)
			if rate > 0.0:
				solo.tune_set(&"record.rate", rate)
				solo.tune_set(&"quota.step", 1.0)
			if start >= 0:
				if not solo.start_playtest(start, {"record.rate": rate, "quota.step": 1.0} if rate > 0.0 else {}):
					fault("start", "the floor picker does not offer floor %d" % start, "")
					return
			else:
				solo.set_ready(true)
			solo.rules.rec_secret = "whole"
			if solo.host.state.recreation != null:
				solo.host.state.recreation.secret = "whole"
			return
		door = Door.new()
		room = Room.new(door, func(_l: Variant) -> void: pass)
		room.fixed_seed = seed
		room.orientation_campaign = prelude
		room.configure_campaign_trades({})
		for i in n:
			var line := Line.new()
			line.profile_directory = "res://nowhere"
			line.every = 1 if i == 0 else 3
			line.open(door, "c%d" % (i + 1), "P%d" % (i + 1))
			bots.append(Bot.new(self, Screen.new(line, false), "c%d" % (i + 1), i))
		for _k in 10:
			_pump()
		if rate > 0.0:
			bots[0].link.rc.tune_set(&"record.rate", rate)
			bots[0].link.rc.tune_set(&"quota.step", 1.0)
			_pump()
		if start >= 0:
			bots[0].link.rc.set_start_on(start)
			_pump()
		for b in bots:
			b.link.rc.set_ready(true)
		var guard := 0
		while room.host == null and guard < 400:
			guard += 1
			_pump()
		if room.host == null:
			fault("start", "everybody is ready and the room started no run", "")
			return
		if room.host.state.recreation != null:
			room.host.state.recreation.secret = "whole"

	func _pump() -> void:
		now += DT
		for b in bots:
			b.link.step(now, {"dt": DT})
		room.update(now)

	func host() -> Host:
		if solo != null:
			return solo.host
		return room.host if room != null else null

	func state() -> Run.RunState:
		var h := host()
		return h.state if h != null else null

	func ward() -> Ward:
		return host()._ward_review

	func place() -> StringName:
		var s := state()
		if s == null:
			return &"none"
		if Run.at_home(s):
			return &"prison"
		if ward() != null:
			return &"ward"
		if s.station != null:
			return &"reactor"
		return s.plan.place

	func row(id: String) -> Run.RunPlayer:
		for p in state().players:
			if p.id == id:
				return p
		return null

	func note(text: String) -> void:
		var s := state()
		var line := "%7.1f d%d f%d %-9s %-9s %s" % [now, s.day_index if s != null else 0, s.depth if s != null else 0, place(), s.phase if s != null else &"-", text]
		log_lines.append(line)
		if log_lines.size() > 400:
			log_lines.pop_front()
		if verbose:
			print(line)

	## Whether the crew means to bank: the day's floors are done and the day may be banked.
	func wants_bank(s: Run.RunState) -> bool:
		if s.orientation:
			return true
		if Run.day_locked(s):
			return false
		return int(_day_floors.get(s.day_index, {}).size()) >= 1 + (hash(seed) + s.day_index) % 3

	var _day_floors := {}
	var _mind: Bot0.StationMind = null
	var _station_tick := -1
	var _station := {}
	var _graph: Array = [null, null]
	var _route_tick := -1

	## The Reactor's crew, thought out once a tick for everybody (sim/bot.gd station_inputs).
	func station_input(id: String) -> Run.PlayerInput:
		if _mind == null:
			_mind = Bot0.station_mind([&"careless", &"sensible", &"expert"][absi(hash(seed)) % 3])
		if _station_tick != ticks:
			_station_tick = ticks
			_station.clear()
			for i in Bot0.station_inputs(state(), _mind, DT):
				_station[i.id] = i
		return _station.get(id)

	func ward_graph() -> WardBots.Graph:
		if _graph[0] != ward():
			_graph = [ward(), WardBots.build_graph(ward())]
		return _graph[1]

	## The house the crew goes to: near the lift's call first, another every 90 s.
	func ward_house(w: Ward) -> int:
		var order := w.walking_order()
		var list: Array[int] = []
		for h: int in order:
			if h >= 1:
				list.append(h)
		return list[int((now - _floor_at) / 90.0) % list.size()]

	## One Ward route a tick, whoever asks first (they are dear).
	func route_free() -> bool:
		if _route_tick == ticks:
			return false
		_route_tick = ticks
		return true

	func first_up() -> int:
		for b in bots:
			var p := row(b.id)
			if p != null and p.status == &"ok" and not ward().webbed.has(b.id):
				return b.k
		return 0

	func done(what: String) -> void:
		did[what] = int(did.get(what, 0)) + 1

	## A fault: once a run for each kind and `key`, with where and when.
	func fault(kind: String, text: String, key: String) -> void:
		var k := kind + "|" + key
		_seen_fault[k] = int(_seen_fault.get(k, 0)) + 1
		if int(_seen_fault[k]) > 1:
			return
		var s := state()
		faults.append({"kind": kind, "seed": seed, "crew": n, "prelude": prelude, "day": s.day_index if s != null else 0,
			"floor": s.depth if s != null else 0, "place": String(place()), "second": snappedf(now - _floor_at, 0.1), "t": snappedf(now, 0.1), "text": text})
		note("FAULT %s: %s" % [kind, text])

	static func fault_line(f: Dictionary) -> String:
		return "%s: seed %s crew %d%s day %d floor %d (%s) second %.1f of it, %.1f of the run: %s" % [f.kind, f.seed, f.crew, "" if f.prelude else " no practice",
			f.day, f.floor, f.place, f.second, f.t, f.text]

	## Plays one tick. False once the game is over.
	## To see how a player and the host part: every tick of player `watch` from `watch_from` to `watch_to` (seconds).
	var watch := ""
	## The crew sent to floor `move_to` by the host at second `move_at`; every tick's host time kept, by place and crew.
	var move_to := 0
	var move_at := 20.0
	var keep_times := false
	## Every how many ticks the host's step is taken apart by the engine's profiler (engine started with -d); 0 never.
	var profile := 0
	var times := {}
	var watch_from := 0.0
	var watch_to := 0.0

	func step() -> bool:
		now += DT
		ticks += 1
		var where := "%s/%d" % [place(), n]
		var us := 0
		for b in bots:
			if (ticks + b.k) % b.every != 0:
				continue
			var c0 := Time.get_ticks_usec()
			var inp := b.think()
			var c1 := Time.get_ticks_usec()
			var u0 := solo.host_us if solo != null else 0
			b.step(inp)
			if solo != null:
				us += solo.host_us - u0
			cost[0] += c1 - c0
			polled += b.link.poll_ms
			cost[1] += Time.get_ticks_usec() - c1 - us
		if room != null:
			var b0 := door.bytes
			# The engine's own profiler round the host's step alone (it prints when it is switched off).
			var look := profile > 0 and now >= move_at + 5.0 and ticks % profile == 0 and EngineDebugger.is_active()
			if look:
				print("PROFILE %s" % where)
				EngineDebugger.profiler_enable("scripts", true)
			var t0 := Time.get_ticks_usec()
			room.update(now)
			us = Time.get_ticks_usec() - t0
			if look:
				EngineDebugger.profiler_enable("scripts", false)
			_tally(snap, where, (door.bytes - b0) / n)
			if not door.kicked.is_empty():
				fault("door", "the room closed a player's connection: %s" % door.kicked[0], door.kicked[0].get_slice(" ", 1))
				door.kicked.clear()
			for b in bots:
				var ln: Line = b.link.rc
				if ln.longest > WsServer.MAX_MESSAGE:
					fault("door", "a message of %d bytes, more than the door takes" % ln.longest, "long")
		_tally(tick_us, where, us)
		if keep_times:
			if not times.has(where):
				times[where] = []
			(times[where] as Array).append(us)
			# The same small sum every tick: how fast the PC is just now, for other programs share it.
			var g0 := Time.get_ticks_usec()
			var d := {}
			for i in 2000:
				d[i % 500] = [i, sqrt(float(i))]
			var gauge := Time.get_ticks_usec() - g0
			var key := where + " gauge"
			if not times.has(key):
				times[key] = []
			(times[key] as Array).append(gauge)
		if move_to > 0 and now >= move_at and state() != null and not state().orientation:
			# As the host's MOVE TO does it (server/room.gd _on_move_to), and past the seven floors it offers.
			var no := host().move_crew(move_to)
			if no != "" and no != "here":
				fault("start", "the crew cannot be sent to floor %d: %s" % [move_to, no], "")
			move_to = 0
		if watch != "" and now >= watch_from and now <= watch_to and host() != null:
			for b in bots:
				var hp: RefCounted = host()._players.get(b.id)
				if b.id == watch and hp != null and hp.get("body") != null and b.link.body != null:
					note("watch %s host %.3f, %.3f may move %.3f tank %.3f gait %s ct %.3f %s | screen %.3f, %.3f tank %.3f gait %s" % [watch, hp.get("body").x, hp.get("body").z, hp.get("allowance"),
						hp.get("stamina").level, hp.get("gait"), float(hp.get("last_ct")) if hp.get("last_ct") != null else -1.0, _heights(b), b.link.body.x, b.link.body.z, b.link.tank.level, b.link.gait])
		if tap != null:
			for r in tap.take():
				fault("log", r, r.left(90))
		if host() == null:
			ended = "the room closed the run"
			return false
		cost[2] += us
		var c2 := Time.get_ticks_usec()
		_check()
		cost[3] += Time.get_ticks_usec() - c2
		return ended == ""

	static func _tally(into: Dictionary, key: String, v: int) -> void:
		var a: Array = into.get(key, [0, 0, 0])
		into[key] = [int(a[0]) + 1, int(a[1]) + v, maxi(int(a[2]), v)]

	## Plays until `days` days are banked, `seconds` of play are over, or the run is over.
	## Plays on for so many days or seconds. `keep` leaves the game open (a test looks into it, then calls _close).
	func play(days: int, seconds: float, keep := false) -> void:
		while step():
			if days_done >= days and state().phase != &"riding" and not Run.at_home(state()):
				ended = "played %d days" % days_done
			elif now > seconds:
				ended = "time"
			elif not faults.is_empty() and int(_seen_fault.size()) > 60:
				ended = "too many faults"
		if not keep:
			_close()

	func _close() -> void:
		for r: Dictionary in host().state.wallets.values().map(func(w: RefCounted) -> Dictionary: return {"c": w.get("credits")}):
			digest = hash([digest, r.c])
		if solo != null:
			solo.leave()
		for b in bots:
			b.g = null
		bots.clear()

	# -----------------------------------------------------------------------------------------
	# The checks.

	func _check() -> void:
		var s := state()
		var key := "%d/%d/%d" % [s.day_index, s.depth, int(s.orientation)]
		if s.phase != _phase:
			note("phase %s -> %s" % [_phase, s.phase])
			_phase = s.phase
			_phase_at = now
		if key != _floor_key:
			_floor_key = key
			_arrived = false
			_floor_at = now
			_bad.clear()
			_apart.clear()
		_check_heard(s)
		_check_events(s)
		if not _arrived and (s.phase in [&"unloading", &"arriving", &"away"] or Run.at_home(s)):
			_arrived = true
			_floor_at = now
			floors[String(place())] = int(floors.get(String(place()), 0)) + 1
			if not Run.at_home(s) and not s.orientation:
				if not _day_floors.has(s.day_index):
					_day_floors[s.day_index] = {}
				_day_floors[s.day_index][s.depth] = true
			# The Ward's own floor is under the crew from the tick after the lift stops.
			_arrival_at = now + (0.1 if ward() != null else 0.0)
			_screens_at = now + 2.5
		if _arrival_at >= 0.0 and now >= _arrival_at:
			_arrival_at = -1.0
			_check_arrival(s)
		if _screens_at > 0.0 and now >= _screens_at:
			_screens_at = -1.0
			_check_screens(s)
			if not Run.at_home(s) and ward() == null:
				_queue_reach(s)
		_check_numbers(s)
		_check_bodies(s)
		_check_life(s)
		_step_reach(s)
		digest = hash([digest, s.players.map(func(p: Run.RunPlayer) -> Array: return [roundi(p.body.x * 100.0), roundi(p.body.z * 100.0), p.status])])

	## The longest a screen may stand still while the host goes on, seconds.
	const SILENT := 5.0
	var _heard := {}

	## Every screen takes what the host sends: a message refused is a fault at once, and so is a screen on which nothing
	## has come for SILENT seconds, whatever the reason.
	func _check_heard(s: Run.RunState) -> void:
		for b in bots:
			var tick := Line.newest_tick(b.link.client())
			var was: Array = _heard.get(b.id, [-2, now])
			if tick != int(was[0]):
				_heard[b.id] = [tick, now]
			elif now - float(was[1]) > SILENT:
				fault("silent", "%s's screen has taken nothing from the host for %d s while the host went on (the host at tick %d, the screen at %d)" % [b.id, int(SILENT), host().tick, tick], b.id)
			var line := b.link.rc as Line
			if line != null and line.refused > 0:
				fault("refused", "%s's screen refuses the host's message (%d characters) for %s" % [b.id, line.refused_text.length(), Line.why_refused(line.refused_text)], b.id)
				line.refused = 0

	func _check_arrival(s: Run.RunState) -> void:
		var names: Array = []
		for p in s.players:
			names.append("%s %s" % [p.id, p.status])
		note("arrived %s: %s" % [place(), ", ".join(names)])
		if Run.at_home(s):
			return
		for p in s.players:
			if p.status != &"ok":
				continue
			var at := p.body
			# The Ward's crew is put in its lift one tick after the floor begins, and the run's own list follows with each
			# player's first input: until then the place the host has given them is the one that counts.
			var hp: RefCounted = host()._players.get(p.id)
			if ward() != null and hp != null and hp.get("input") == null and hp.get("body") != null:
				at = hp.get("body")
				note("%s has sent nothing yet: the run has them at %.2f, %.2f, the host has put them at %.2f, %.2f" % [p.id, p.body.x, p.body.z, at.x, at.z])
			var inside := ward().in_lift(Vector3(at.x, at.y, at.z)) if ward() != null else Run.in_car(s.car, at)
			if not inside:
				fault("lift", "%s begins the floor outside the lift, at %.2f, %.2f level %d (the lift's door %.1f, %.1f)" % [p.id, p.body.x, p.body.z, p.body.level, s.car.door_x, s.car.door_z], "outside")

	## Every screen's floor against the host's: what each screen built from what it was sent.
	func _check_screens(s: Run.RunState) -> void:
		if ward() != null:
			for b in bots:
				if b.ward == null:
					fault("screens", "%s's screen has no Ward" % b.id, "ward")
				elif not _same_ward(b.ward.model, ward()):
					fault("screens", "%s's Ward is not the host's (seed %d)" % [b.id, b.ward.seed_value], "ward")
			return
		var want := plan_text(PlanDump.dump(s.plan, s.car, s.furniture_layout))
		var hides := Hides.hash_of(Hides.hides_for(s.plan, s.plan.seed))
		var solids := _solids_text(Run.solids_in(s))
		for b in bots:
			if b.link.plan == null:
				fault("screens", "%s's screen has no floor" % b.id, "plan")
				continue
			if plan_text(b.link.plan_dict) != want:
				fault("screens", "%s's floor is not the host's: %s skeleton '%s' landing %s, the host %s '%s' %s" % [b.id, b.link.plan.place, b.link.plan.skeleton,
					_pos(b.link.plan.landing), s.plan.place, s.plan.skeleton, _pos(s.plan.landing)], "plan")
			if Hides.hash_of(b.link.hides) != hides:
				fault("screens", "%s's hides are not the host's" % b.id, "hides")
			var c := b.link.client()
			if c == null or c.latest == null:
				continue
			var l: Dictionary = c.latest
			var mine := Run.solids_in(Session.walk_view(b.link.plan, l["phase"], l.get("solid") != null, l.get("solid") == Protocol.SOLID_RESTORED, l.get("dangers"), Session.engine_solid(l)))
			var apart := _solids_apart(mine, Run.solids_in(s)) if mine != null or solids != "" else ""
			if apart != "":
				fault("screens", "%s's screen walks round other solid things than the host (%s)" % [b.id, apart], "solids")

	static func plan_text(d: Dictionary) -> String:
		var c := d.duplicate()
		c.erase("_new")
		return JSON.stringify(c).md5_text()

	static func _pos(p: Floor.Pos) -> String:
		return "%d:%d,%d" % [p.level, p.x, p.y]

	static func _solids_text(x: Move.Solids) -> String:
		return "" if x == null else str(hash(x.boxes))

	## The wire carries a danger's box to the centimetre.
	static func _boxes_same(x: PackedFloat64Array, y: PackedFloat64Array) -> bool:
		if x.size() != y.size():
			return false
		for i in x.size():
			if absf(x[i] - y[i]) > 0.011:
				return false
		return true

	static func _solids_apart(a: Move.Solids, b: Move.Solids) -> String:
		if a == null or b == null:
			return "one has none"
		for level in 2:
			var x: PackedFloat64Array = a.boxes[level]
			var y: PackedFloat64Array = b.boxes[level]
			for i in range(0, maxi(x.size(), y.size()), 4):
				if not _boxes_same(x.slice(i, i + 4), y.slice(i, i + 4)):
					return "level %d box %d: the screen's %s of %d, the host's %s of %d" % [level, i / 4, x.slice(i, i + 4), x.size() / 4, y.slice(i, i + 4), y.size() / 4]
		return ""

	static func _same_ward(a: Ward, b: Ward) -> bool:
		if a.houses.size() != b.houses.size() or a.lift_door() != b.lift_door():
			return false
		return var_to_str(a.layout) == var_to_str(b.layout)

	func _check_numbers(s: Run.RunState) -> void:
		for id: String in s.wallets:
			var w: RefCounted = s.wallets[id]
			var c := int(w.get("credits"))
			if c < 0:
				fault("money", "%s has %d credits" % [id, c], "negative")
			if _wallet.has(id):
				var change := c - int(_wallet[id])
				if change != int(_credit_delta.get(id, 0)):
					fault("money", "%s's credits went from %d to %d, but what happened adds up to %d" % [id, int(_wallet[id]), c, int(_credit_delta.get(id, 0))], "sum")
			_wallet[id] = c
		_credit_delta.clear()
		for v: float in [s.floor_earned, s.day_earned, float(s.floor_needed), s.timer, s.t]:
			if is_nan(v) or is_inf(v):
				fault("numbers", "a number of the run is not a number", "nan")
		if s.floor_earned < 0.0 or s.day_earned < 0.0 or s.floor_needed < 0:
			fault("numbers", "floor earned %.2f of %d, day earned %.2f" % [s.floor_earned, s.floor_needed, s.day_earned], "quota")
		if s.recreation != null:
			for p in s.players:
				var a := Recreation.allowance(s, p.id)
				if int(a.left) < 0 or int(a.staked) < 0 or int(a.staked) > int(a.cap):
					fault("numbers", "%s's allowance is %s" % [p.id, a], "allowance")
		var k: Seek.SeekState = s.seek
		if k != null:
			for sp in k.players:
				if is_nan(sp.health) or sp.health < 0.0 or sp.health > Seek.HEALTH_MAX:
					fault("numbers", "%s's health is %f" % [sp.id, sp.health], "health")

	## What happened this tick: the money it moves, the odds it was printed with, and the story.
	func _check_events(s: Run.RunState) -> void:
		var h := host()
		while _ev < h.event_log.size():
			var e: Dictionary = h.event_log[_ev].e
			_ev += 1
			var type := str(e.get("type", ""))
			var who := str(e.get("playerId", ""))
			digest = hash([digest, type, who])
			match type:
				"bought":
					_credit_delta[who] = int(_credit_delta.get(who, 0)) - int(e.price)
					done("bought " + str(e.item))
				"trained":
					var node := Upgrades.induction_node(str(e.node))
					_credit_delta[who] = int(_credit_delta.get(who, 0)) - int(node.get("price_shares", 0)) * Shop.SHARE
					_trained[who] = int(node.get("price_shares", 0)) * Shop.SHARE
					done("trained " + str(e.node))
				"trainingUndone":
					_credit_delta[who] = int(_credit_delta.get(who, 0)) + int(_trained.get(who, 0))
					done("undid " + str(e.node))
				"recStaked", "recRaised":
					var stake := int(e.stake) if type == "recStaked" else int(e.extra)
					_credit_delta[who] = int(_credit_delta.get(who, 0)) - stake
					if type == "recStaked":
						_stakes[int(e.play)] = stake
						done("staked " + str(e.machine))
					else:
						_stakes[int(e.play)] = int(_stakes.get(int(e.play), 0)) + stake
				"recSettled":
					_credit_delta[who] = int(_credit_delta.get(who, 0)) + int(e.get("pay", 0))
					_check_pay(e)
				"dayEnded":
					_day_ended(s, e)
				"orientationPaid":
					for id: String in e.shares:
						_credit_delta[id] = int(_credit_delta.get(id, 0)) + int(e.shares[id])
					note("the practice paid %s" % [e.shares])
				"wiped":
					wipes += 1
					note("wiped")
				"downed", "out", "caught", "taken", "healed", "dangerDown", "ward_hung", "ward_contact":
					done("event " + type)
					note("%s %s %s" % [type, who if who != "" else str(e.get("id", "")), str(e.get("why", ""))])
				"dealTaken", "dealPassed", "dealDoubled", "dealOffered", "dealLanded", "contractTaken", "contractPassed", "contractMade", "contractLost", "contractVoid", "contractSettled":
					done("event " + type)
				"invRefused", "recRefused":
					done("refused " + str(e.get("op", "stake")) + " " + str(e.get("why", "")))
				_:
					if verbose and not type in ["noise", "footstep", "sound", "searching"]:
						done("ev " + type)
		_check_deal(s)

	## Every pay a machine makes is one its plate prints for that line.
	func _check_pay(e: Dictionary) -> void:
		var name := StringName(str(e.get("machine", "")))
		var stake := int(_stakes.get(int(e.get("play", -1)), 0))
		var pay := int(e.get("pay", 0))
		var line := str(e.get("line", ""))
		did["pays %s %s" % [name, line if line != "" else "refund"]] = int(did.get("pays %s %s" % [name, line if line != "" else "refund"], 0)) + 1
		if line == "" or name == &"" or stake <= 0:
			return
		for l: Dictionary in Recreation.plate_of(name).get("lines", []):
			if str(l.get("id", "")) != line:
				continue
			var p: Variant = l.get("pays")
			var want := -1.0
			if p is Array and (p as Array).size() == 2:
				want = float(stake) * float(p[0]) / float(p[1])
			elif p is float or p is int:
				want = float(stake) * float(p)
			if want >= 0.0 and absf(want - float(pay)) > 0.51:
				fault("odds", "%s paid %d for '%s' on a stake of %d; its plate prints %s" % [name, pay, line, stake, str(p)], "pay" + String(name) + line)

	## The deal's card: the odds printed are the odds drawn.
	var _deal_seq := -1
	func _check_deal(s: Run.RunState) -> void:
		var d: Deal.DealState = s.deal
		if d == null or d.offer == null or d.offer.roll < 0 or d.offer.seq == _deal_seq:
			return
		_deal_seq = d.offer.seq
		var won := d.offer.roll < d.offer.n
		done("deal %d in 12 %s" % [d.offer.n, "won" if won else "lost"])
		if (d.offer.outcome == &"boon") != won:
			fault("odds", "the card printed %d in 12, rolled %d and gave the %s" % [d.offer.n, d.offer.roll, d.offer.outcome], "deal")

	func _day_ended(s: Run.RunState, e: Dictionary) -> void:
		days_done += 1
		var result: Variant = e.get("result")
		var shares: Dictionary = {}
		if result is Dictionary:
			shares = (result as Dictionary).get("shares", {})
		elif result is Object:
			shares = (result as Object).get("shares")
		var banked := 0
		for id: String in shares:
			_credit_delta[id] = int(_credit_delta.get(id, 0)) + int(shares[id])
			banked += int(shares[id])
		note("day ended: %s" % [shares])
		if result is Dictionary and (result as Dictionary).has("banked") and int(result["banked"]) != banked and not shares.is_empty():
			fault("money", "the day banked %s and the shares add up to %d" % [result["banked"], banked], "shares")
		done("days banked" if banked > 0 else "days with nothing")
		if wipes > 0 and s.phase == &"ended":
			fault("wipe", "the run ended for good", "ended")

	## Nobody and nothing inside a wall, a piece of furniture or the turbine, off the floor or off the map.
	func _check_bodies(s: Run.RunState) -> void:
		var riding := s.phase == &"riding" or s.phase == &"arriving"
		var solids: Move.Solids = null
		var w := ward()
		if w == null and not riding:
			solids = Run.solids_in(s)
		for b in bots:
			var p := row(b.id)
			if p == null:
				continue
			var at := p.body
			if is_nan(at.x) or is_nan(at.z) or is_nan(at.y):
				fault("body", "%s is at no place: %s" % [p.id, at], "nan")
				continue
			# The screen and the host agree where a player stands.
			if b.link.body != null and p.status in [&"ok", &"down"]:
				var gap := Vector3(b.link.body.x, b.link.body.y, b.link.body.z).distance_to(Vector3(at.x, at.y, at.z))
				if gap > 1.0:
					if not _apart.has(p.id):
						_apart[p.id] = now
						_apart_why[p.id] = _why_apart(s, b)
						note("%s's screen and the host part: %s" % [p.id, _apart_why[p.id]])
					elif now - float(_apart[p.id]) > 2.0:
						fault("apart", "%s stands %.1f m from where their own screen has them, for 2 s (screen %.2f, %.2f level %d; host %.2f, %.2f level %d; as they parted: %s; now: %s)" % [p.id, gap, b.link.body.x, b.link.body.z, b.link.body.level, at.x, at.z, at.level, _apart_why[p.id], _why_apart(s, b)], p.id)
				else:
					_apart.erase(p.id)
			if riding or not p.status in [&"ok", &"down"] or b.held() or Run.in_car(s.car, at):
				_bad.erase(p.id)
				continue
			var why := ""
			if w != null:
				var f := Vector3(at.x, at.y, at.z)
				if not w.in_lift(f) and not w.webbed.has(p.id) and not w.walk_clear(f, f):
					why = "stands where nobody can stand on the Ward"
			else:
				why = _body_fault(s, solids, at, 0.24)
			if why == "":
				_bad.erase(p.id)
			else:
				_bad[p.id] = int(_bad.get(p.id, 0)) + 1
				if int(_bad[p.id]) == 10:
					fault("body", "%s (%s) %s at %.2f, %.2f, height %.2f, level %d" % [p.id, p.status, why, at.x, at.z, at.y, at.level], why.left(20) + p.id)
		if w == null and not riding and not Run.at_home(s):
			_check_things(s, solids)

	var _apart_why := {}

	## The level and height the host holds, the height the floor has there, and the same on the screen.
	func _heights(b: Bot) -> String:
		var s := host().state
		var h: Move.Body = row(b.id).body
		var m := b.link.body
		if h == null or m == null or s == null:
			return ""
		return "level %d height %.2f floor %.2f %s, on the screen level %d height %.2f, held %s, %s" % [h.level, h.y, Move.feet_height(s.plan, h.level, h.x, h.z), row(b.id).status, m.level, m.y, b._held_by(s), b._goal]

	func _why_apart(s: Run.RunState, b: Bot) -> String:
		var c := b.link.client()
		var out := "host %.2f, %.2f/%d screen %.2f, %.2f/%d sent %d taken %d, %s%s" % [row(b.id).body.x, row(b.id).body.z, row(b.id).body.level, b.link.body.x, b.link.body.z, b.link.body.level,
			c._seq, c._host_tank_seq, b.gait, b._held_by(s)]
		var hp: RefCounted = host()._players.get(b.id)
		if hp != null:
			var hs: Stamina.Stamina = hp.get("stamina")
			out += ", host's placement %s taken up %d, may move %.2f, tank host %.2f%s screen %.2f%s, refused so far %d" % ["-" if hp.get("place") == null else str(hp.get("place")["seq"]), c._place_applied, float(hp.get("allowance")),
				hs.level, " winded" if hs.winded else "", b.link.tank.level, " winded" if b.link.tank.winded else "", int(host().stats.clamped_inputs)]
		if s.shop and Shop.drinking_now(s.shop_state, b.id, s.t):
			out += ", drinking (the screen knows: %s)" % (b.link.drink_until > s.t)
		if s.dangers != null:
			var df: Effects.DangerFloor = s.dangers
			out += ", doors shut %d" % df.doors.size()
			for rec: Dictionary in df.records:
				if M.hypot2(float(rec["x"]) - row(b.id).body.x, float(rec["z"]) - row(b.id).body.z) < 3.0:
					out += ", beside %s (%s)" % [rec["kind"], rec["state"]]
			for f: Variant in df.fx:
				if str(f).begins_with(b.id + "|"):
					out += ", fx " + str(f)
		return out

	## "" when a body of `r` at `at` is somewhere one can stand; else what is wrong.
	func _body_fault(s: Run.RunState, solids: Move.Solids, at: Move.Body, r: float) -> String:
		var plan := s.plan
		var cx := floori(at.x / plan.cell_size)
		var cy := floori(at.z / plan.cell_size)
		if cx < 0 or cy < 0 or cx >= plan.width or cy >= plan.height or at.level < 0 or at.level > 1:
			return "is off the map"
		if M.hypot2(at.x - s.car.door_x, at.z - s.car.door_z) < 1.4 and at.level == s.car.level:
			return ""
		if Move.wall_clearance(plan, at.level, at.x, at.z) < r:
			return "is inside a wall"
		if absf(at.y - Move.feet_height(plan, at.level, at.x, at.z)) > 0.08:
			return "is not on the floor (it is at %.2f)" % Move.feet_height(plan, at.level, at.x, at.z)
		if solids != null and Move.box_clearance(solids, at.level, at.x, at.z) < r:
			return "is inside a solid thing"
		return ""

	## Tapes, dropped things and the residents: never inside anything solid.
	func _check_things(s: Run.RunState, solids: Move.Solids) -> void:
		if ticks % 4 != 0:
			return
		for pk: Inventory.Pickup in s.pickups:
			if s.pickups_plan == s.plan and _seen_fault.get("thing|p%d%s" % [pk.id, _floor_key], 0) == 0 and not Run.in_car(s.car, pk.at):
				var why := _body_fault(s, solids, pk.at, 0.0)
				if why != "" and not why.begins_with("is not on"):
					fault("thing", "a dropped %s %s at %.2f, %.2f level %d" % [pk.item, why, pk.at.x, pk.at.z, pk.at.level], "p%d%s" % [pk.id, _floor_key])
		for o: Entity.OrderlyState in [s.orderly, s.orderly2]:
			if o == null or o.body == null or s.station != null:
				continue
			if Run.in_car(s.car, o.body) or o.mode == &"away":
				continue
			var why := _body_fault(s, solids, o.body, 0.12)
			var id := "resident" + ("" if o == s.orderly else "2")
			if why == "is inside a solid thing" and s.plan.place == Places.ARBORETUM:
				# By its own rule the garden's resident walks through trunks (sim/hearing.gd, "It walks by the plan alone").
				done("the resident in a trunk (0.2 s each)")
				why = ""
			if why == "" or why.begins_with("is not on"):
				_bad.erase(id)
			else:
				_bad[id] = int(_bad.get(id, 0)) + 1
				if int(_bad[id]) == 5:
					fault("resident", "the floor's resident (%s) %s at %.2f, %.2f level %d" % [o.mode, why, o.body.x, o.body.z, o.body.level], id + why)

	## A run always goes on: somebody can play, or the wipe comes within seconds; the lift's phases end.
	func _check_life(s: Run.RunState) -> void:
		var up := 0
		for p in s.players:
			if p.status == &"ok":
				up += 1
		var down := 0
		for p in s.players:
			if p.status == &"down":
				down += 1
		if up == 0 and down == 0 and s.phase in [&"unloading", &"away", &"coming", &"boarding"] and s.struggling.is_empty():
			if _nobody_since < 0.0:
				_nobody_since = now
			elif now - _nobody_since > 12.0:
				fault("wipe", "nobody has been on their feet or down for 12 s, and the run has not gone on", "limbo")
		else:
			_nobody_since = -1.0
		var most: float = {&"riding": 200.0, &"arriving": 30.0, &"unloading": 240.0, &"coming": 200.0, &"boarding": 240.0}.get(s.phase, 100000.0)
		if now - _phase_at > most:
			fault("phase", "the lift has been %s for %.0f s" % [s.phase, now - _phase_at], String(s.phase))
		if s.phase == &"ended":
			ended = "the run ended"
			note("ended")

	# -----------------------------------------------------------------------------------------
	# Reaching things on foot: a walker of a player's size goes from the lift to each by the game's own walk.

	func _queue_reach(s: Run.RunState) -> void:
		_reach_queue.clear()
		var key := "%s/%d" % [s.plan.seed, s.depth]
		if _dead.has(key) or s.phase == &"riding":
			return
		_dead[key] = true
		for h in Hides.hides_for(s.plan, s.plan.seed):
			_reach_queue.append(["hide %d (%s)" % [h.id, h.kind], h.front.x / 100.0, h.front.y / 100.0, h.level, 0.6])
		if s.find != null:
			for p: Furniture.Piece in (s.find as Findables.FindFloor).pieces:
				var at := piece_stand(s, p)
				_reach_queue.append(["drawer %d (%s)" % [p.id, p.kind], at.x, at.y, p.level, 0.6])
		if s.dangers != null:
			for rec: Dictionary in (s.dangers as Effects.DangerFloor).records:
				for part: Array in puzzle_stands(rec):
					_reach_queue.append(["%s: %s" % [rec["kind"], part[0]], part[1].x, part[1].y, int(rec["level"]), 0.6])
		if s.station != null:
			for at: Vector3 in s.plan.station["fuse_spots"]:
				_reach_queue.append(["a fuse's place", at.x, at.z, 0, 1.5])
			var cab: Vector3 = s.plan.station["cabinet"]["at"]
			_reach_queue.append(["the fuse cabinet", cab.x, cab.z, 0, 1.5])

	func _step_reach(s: Run.RunState) -> void:
		if _reach_queue.is_empty():
			return
		var ground := Ground.of(s)
		for q: Array in _reach_queue:
			var off := ground.off(q[1], q[2], q[3])
			done("reached on foot")
			if off > float(q[4]):
				fault("reach", "%s at %.2f, %.2f level %d cannot be reached on foot from the lift: the nearest ground is %.2f m off" % [q[0], q[1], q[2], q[3], off], q[0])
		_reach_queue.clear()

	## Where one stands to search piece `p`: before its front, on the side of its room.
	static func piece_stand(s: Run.RunState, p: Furniture.Piece) -> Vector2:
		var f := Vector2(Floor.dir_dx(p.facing), Floor.dir_dy(p.facing))
		var solids := Run.solids_in(s)
		var c := Vector2(p.x / 100.0, p.y / 100.0)
		var best := c + f * (p.d / 200.0 + 0.45)
		for off: Array in [[f, p.d], [Vector2(-f.y, f.x), p.w], [Vector2(f.y, -f.x), p.w], [-f, p.d]]:
			var v: Vector2 = off[0]
			var at := c + v * (float(off[1]) / 200.0 + 0.45)
			var cx := floori(at.x / s.plan.cell_size)
			var cy := floori(at.y / s.plan.cell_size)
			if cx < 0 or cy < 0 or cx >= s.plan.width or cy >= s.plan.height:
				continue
			if Floor.room_id_at(s.plan, p.level, cx, cy) == p.room and Move.clear_at(s.plan, solids, p.level, at.x, at.y, RADIUS):
				return at
		return best

	## Where one stands to work each part of a puzzle's record: [[name, Vector2 stand, thing number, Vector3 the thing]...].
	static func puzzle_stands(rec: Dictionary) -> Array:
		var out: Array = []
		var kind := StringName(rec["kind"])
		var face := Vector2(sin(float(rec["yaw"])), cos(float(rec["yaw"])))
		var at := Vector2(float(rec["x"]), float(rec["z"]))
		match kind:
			&"breakers":
				if Breakers.is_cabinet(rec):
					out.append(["the cabinet", at + face * 1.05, Breakers.DOOR, Breakers.thing_at(rec, Breakers.DOOR)])
				else:
					out.append(["the panel", at + face * 0.8, Breakers.SWITCH, Breakers.thing_at(rec, Breakers.SWITCH)])
			&"lens_lock":
				if StringName(rec["state"]) == &"paint":
					out.append(["the pictures", at + face * 1.0, -1, Vector3(at.x, 1.5, at.y)])
				else:
					out.append(["the cabinet", at + face * 0.95, LensLock.HANDLE, LensLock.thing_at(rec, LensLock.HANDLE)])
			&"standpipes":
				for i in 3:
					var code := int(rec["n"][i])
					var pipe := Standpipes.pipe_at(code)
					var y := Standpipes.pipe_yaw(code)
					out.append(["pipe %d" % (i + 1), Vector2(pipe.x, pipe.z) + Vector2(sin(y), cos(y)) * 0.75, i, Standpipes.thing_at(rec, i)])
				out.append(["the chest", at + face * 1.0, Standpipes.LID, Standpipes.thing_at(rec, Standpipes.LID)])
		return out

# ---------------------------------------------------------------------------------------------
# One player.

class Bot extends RefCounted:
	const PANIC := 2.6
	const HOLD_AT := 5.0
	const STUCK := 20.0

	## The first player's screen runs at 20 pictures a second; the others' at 10, as on a slow computer.
	var every := 1
	var dt := DT
	var g: Game
	var link: PlayLink
	var id := ""
	var k := 0
	var rng := RandomNumberGenerator.new()
	## How it plays: careless ones run, never look away in time, walk into things and heal nobody.
	var careless := false
	var body: Move.Body = null
	var yaw := 0.0
	var pitch := 0.0
	var want := Vector2.ZERO
	var gait := &"walk"
	var raised := false
	var ward: WardWalk = null

	var _goal := Vector3.INF
	var _press_at := 0.0
	var _errands: Array[Dictionary] = []
	var _floor := ""
	var _floor_t := 0.0
	var _panic_until := -1.0
	var _panic_goal: Floor.Pos = null
	var _roam_until := -1.0
	var _scout: Floor.Pos = null
	var _anchor := Vector3.INF
	var _want_time := 0.0
	var _want_sum := Vector2.ZERO
	var _want_len := 0.0
	var _hide_at := 0.0
	var _route: Array = []
	var _route_goal := Vector3.INF
	var _route_t := -INF
	var _home: Array[Dictionary] = []
	var _home_key := ""
	var _votes := {}
	var _drop := 0.0

	func _init(game: Game, l: PlayLink, id_: String, k_: int) -> void:
		g = game
		link = l
		id = id_
		k = k_
		every = 1 if k_ == 0 else 2
		dt = DT * every
		rng.seed = hash("%s|%s|%d" % [g.seed, id_, g.n])
		careless = rng.randf() < (0.15 if g.n == 1 else 0.3)

	## The screen's own frame, and what client/main.gd does round it on the Ward.
	func step(inp: Dictionary) -> void:
		link.step(g.now, inp)
		var c := link.client()
		var latest: Variant = c.latest if c != null else null
		var block: Variant = (latest as Dictionary).get("ward") if latest is Dictionary else null
		if not block is Dictionary or (block as Dictionary).get("native") != true:
			if ward != null:
				ward = null
				link.walker = Callable()
				link.ward_model = null
				link.call_spot = null
			return
		var wire: Array = block["layout"] if (block as Dictionary).get("layout") is Array else []
		if ward == null or ward.seed_value != int(block["seed"]) or ward.wire != wire:
			ward = WardWalk.new(int(block["seed"]), wire)
			link.walker = ward.walk
			link.ward_model = ward.model
		ward.sync(block)
		var extras: Dictionary = (block as Dictionary).get("extras", {})
		if extras.get("called", false) == true and extras.get("station") is Array:
			var p: Array = extras["station"]
			link.call_spot = Vector3(float(p[0]), float(p[1]), float(p[2]))
		for r: Dictionary in latest["players"]:
			if str(r["id"]) == id and link.body != null:
				link.body = ward.reconcile(link.body, r["body"], c._seq, c._host_tank_seq, link.frame != null and link.frame.placed != null)

	## Whether something of the rules holds this player where they are (a hide, a rope, a seat, a search).
	func held() -> bool:
		var c := link.client()
		if c == null or c.latest == null:
			return true
		var s := g.state()
		if s.dangers != null and ((s.dangers as Effects.DangerFloor).pins.has(id) or (s.dangers as Effects.DangerFloor).fx.has(id + "|move")):
			return true
		var r: Variant = PlayLink.seek_row_of(c.latest, id)
		if r is Dictionary and (str(r["phase"]) != "out" or str(r["status"]) != "ok"):
			return true
		if s.find != null and Findables.searching(s.find, id):
			return true
		if Run._in_hide(s, id):
			return true
		if g.ward() != null and (g.ward().webbed.has(id) or g.ward().hidden.has(id)):
			return true
		return s.bed != null and s.bed.in_bed.has(id)

	func _held_by(s: Run.RunState) -> String:
		var r: Variant = PlayLink.seek_row_of(link.client().latest, id)
		var out := "" if not r is Dictionary or str(r["phase"]) == "out" else "hide:%s" % r["phase"]
		if s.dangers != null and (s.dangers as Effects.DangerFloor).pins.has(id):
			out += " pinned"
		return out

	func think() -> Dictionary:
		var inp := {"dt": dt, "yaw": yaw, "pitch": pitch, "hfov": 90.0, "vfov": 70.0}
		want = Vector2.ZERO
		gait = &"walk"
		raised = false
		var s := g.state()
		var c := link.client()
		if s == null or c == null or c.latest == null or link.body == null or link.plan == null:
			return inp
		body = link.body
		var me := g.row(id)
		if me == null:
			return inp
		var fk := "%d/%d/%d" % [s.day_index, s.depth, int(s.orientation)]
		if fk != _floor:
			_floor = fk
			_floor_t = g.now
			_way_t = -INF
			_errands.clear()
			_panic_until = -1.0
			_dry = -1.0
			_route.clear()
			_scout = null
			_anchor = Vector3.INF
			_drop = 0.0
		if me.status == &"down":
			_down(s, inp)
		elif me.status == &"ok":
			var place := g.place()
			if s.phase == &"riding" or s.phase == &"arriving":
				_ride(s, inp)
			elif place == &"prison":
				_at_home(s, inp)
			elif place == &"ward":
				_ward(s, inp)
			elif place == &"reactor":
				_reactor(s, inp)
			else:
				_rooms(s, me, inp)
		_finish(s, inp, me.status)
		return inp

	## Turns the wanted step into the keys: how far forward and to the side of where the player looks.
	func _finish(s: Run.RunState, inp: Dictionary, status: StringName) -> void:
		inp["yaw"] = yaw
		inp["pitch"] = pitch
		inp["raised"] = raised
		inp["sprint"] = gait == &"sprint"
		inp["creep"] = gait == &"creep"
		if want.length() > 1e-5:
			var sp := Stamina.speed_for(gait)
			if raised:
				sp = minf(sp, Instr.max_walk_speed(true, Stamina.WALK_SPEED))
			if status == &"down":
				sp = PlayLink.CRAWL_PACE
			var v := want / (sp * dt)
			if v.length() > 1.0:
				v = v.normalized()
			inp["f"] = -sin(yaw) * v.x - cos(yaw) * v.y
			inp["r"] = cos(yaw) * v.x - sin(yaw) * v.y
		if g.trace > 0.0 and fmod(g.now, g.trace) < dt:
			var r := threat(s)
			g.note("  %s at %.2f, %.2f/%d wants %.3f, %.3f %s to %s way %d/%d gap %s raised %s quota %s errand %s %s" % [id, body.x, body.z, body.level, want.x, want.y, gait, _goal, _way_i, _way.size(),
				"-" if r == null or r.body == null else "%.1f" % M.hypot2(r.body.x - body.x, r.body.z - body.z), raised, "%.1f/%d" % [s.floor_earned, s.floor_needed], "-" if _errands.is_empty() else str(_errands[0].kind), _held_by(s)])
		_watch_stuck(s, status)

	## A walker who wants to go somewhere and has not moved for 20 s.
	func _watch_stuck(s: Run.RunState, status: StringName) -> void:
		var at := Vector3(body.x, body.y, body.z)
		if _anchor == Vector3.INF or at.distance_to(_anchor) > 0.6 or status != &"ok" or held() or s.phase == &"riding":
			_anchor = at
			_want_time = 0.0
			_want_sum = Vector2.ZERO
			_want_len = 0.0
			return
		if want.length() < 0.01 or _goal == Vector3.INF or s.t < _panic_until:
			return
		if s.dangers != null and not (s.dangers as Effects.DangerFloor).doors.is_empty():
			return
		_want_time += dt
		_want_sum += want
		_want_len += want.length()
		if _want_time < STUCK:
			return
		_want_time = 0.0
		var one_way := _want_sum.length() > 0.7 * _want_len
		_want_sum = Vector2.ZERO
		_want_len = 0.0
		if not one_way:
			# It could not make up its mind: the bot's own doing.
			g.done("a bot dithered")
			_roam_until = s.t + 8.0
			_scout = null
			_wait_hide = null
			if not _errands.is_empty():
				_errands.pop_front()
			return
		var ghost := "?"
		if g.ward() == null and _goal != Vector3.INF:
			ghost = walk_from(s, body, _goal)
		g.fault("stuck", "%s has tried to walk from %.2f, %.2f level %d to %.2f, %.2f for 20 s and has not moved (doing: %s; a walker sent from there: %s; %s)" % [id, body.x, body.z, body.level,
			_goal.x, _goal.z, str(_errands[0].get("kind", "")) if not _errands.is_empty() else "none", ghost if ghost != "" else "gets there", in_the_way(s)], "%d,%d" % [roundi(body.x), roundi(body.z)])
		if not _errands.is_empty():
			_errands.pop_front()
		_way_t = -INF
		_roam_until = s.t + 10.0

	## What stands within a step of the bot, for the host and for its own screen, and the dangers near by.
	func in_the_way(s: Run.RunState) -> String:
		var latest: Dictionary = link.client().latest if link.client() != null and link.client().latest is Dictionary else {}
		var seen := Run.solids_in(Session.walk_view(s.plan, s.phase, s.furniture, s.furniture_layout, latest.get("dangers"), Session.engine_solid(latest)))
		var mine := Run.solids_in(s)
		var out := "walls at %.2f m, solid things at %.2f m for the host and %.2f m for the screen" % [Move.wall_clearance(s.plan, body.level, body.x, body.z),
			Move.box_clearance(mine, body.level, body.x, body.z), Move.box_clearance(seen, body.level, body.x, body.z)]
		if s.dangers != null:
			for rec: Dictionary in (s.dangers as Effects.DangerFloor).records:
				var near_by := M.hypot2(float(rec["x"]) - body.x, float(rec["z"]) - body.z)
				if near_by < 3.0:
					out += ", %s (%s) %.1f m off" % [rec["kind"], rec["state"], near_by]
		return out

	static func walk_from(s: Run.RunState, from: Move.Body, goal: Vector3) -> String:
		var ground := Ground.of(s)
		var way := ground.way(from, goal.x, goal.z, int(goal.y))
		if way.is_empty():
			return "no way there"
		var solids := Run.solids_in(s)
		var b := from
		for w in way:
			for _i in 4:
				b = Move.move_with_collision(s.plan, b, clampf(w.x - b.x, -0.2, 0.2), clampf(w.z - b.z, -0.2, 0.2), RADIUS, solids)
			if M.hypot2(b.x - w.x, b.z - w.z) > 0.2:
				return "also stops at %.2f, %.2f" % [b.x, b.z]
		return ""

	# --- small things ------------------------------------------------------------------------

	func aim(x: float, z: float, y := INF) -> void:
		yaw = atan2(-(x - body.x), -(z - body.z))
		pitch = 0.0
		if y != INF:
			pitch = atan2(y - (body.y + 1.6), maxf(0.1, M.hypot2(x - body.x, z - body.z)))

	func near(x: float, z: float, d: float) -> bool:
		return M.hypot2(x - body.x, z - body.z) <= d

	## One press of an item or puzzle key, at most every 0.45 s.
	func press(inp: Dictionary, op: String, arg: Variant = null, sel := -1) -> bool:
		if g.now < _press_at:
			return false
		_press_at = g.now + 0.45
		inp["invOp"] = op
		inp["invArg"] = arg
		if sel >= 0:
			inp["invSel"] = sel
		return true

	func straight(x: float, z: float) -> void:
		var d := Vector2(x - body.x, z - body.z)
		_goal = Vector3(x, body.level, z)
		want = d.limit_length(Stamina.speed_for(gait) * dt)

	## On along the floor's ground to a cell. False when there or when there is no way.
	func go(s: Run.RunState, to: Floor.Pos) -> bool:
		if to == null:
			return false
		return walk_to(s, to.x * s.plan.cell_size + 1.0, to.y * s.plan.cell_size + 1.0, to.level)

	var _way := PackedVector3Array()
	var _way_i := 0
	var _way_to := Vector3.INF
	var _way_t := -INF

	func walk_to(s: Run.RunState, x: float, z: float, level: int) -> bool:
		var to := Vector3(x, level * 100.0, z)
		var moved := _way_to.distance_to(to)
		if moved > 1.5 or (moved > 0.01 and _way_to.distance_to(Vector3(body.x, body.level * 100.0, body.z)) < 3.0) or g.now >= _way_t:
			_way = Ground.of(s).way(body, x, z, level)
			_way_i = 0
			_way_to = to
			_way_t = g.now + 4.0
		_goal = Vector3(x, level, z)
		var step := Stamina.speed_for(gait) * dt
		if _way_i < _way.size() and near(_way[_way_i].x, _way[_way_i].z, 0.06):
			_way_i += 1
			# As far ahead as one can walk straight.
			var solids := Run.solids_in(s)
			for ahead: int in [16, 8, 4, 2]:
				var j := _way_i + ahead
				if j < _way.size() and _way[j].y == body.level * 100.0 and Move.straight_to(s.plan, solids, body, Move.Body.make(_way[j].x, _way[j].z, body.level, body.y), RADIUS):
					_way_i = j
					break
		if _way_i >= _way.size():
			return false
		var w := _way[_way_i]
		want = Vector2(w.x - body.x, w.z - body.z).limit_length(step)
		yaw = atan2(-want.x, -want.y)
		pitch = 0.0
		return true

	## To a point; true once within `d` of it.
	func reach(s: Run.RunState, x: float, z: float, level: int, d := 0.3) -> bool:
		if body.level == level and near(x, z, d):
			return true
		var at := Move.Body.make(x, z, level, Move.feet_height(s.plan, level, x, z))
		if body.level == level and (near(x, z, 0.4) or (near(x, z, 6.0) and Move.straight_to(s.plan, Run.solids_in(s), body, at, RADIUS))):
			straight(x, z)
			yaw = atan2(-want.x, -want.y)
			return false
		if not walk_to(s, x, z, level):
			straight(x, z)
		return false

	func threat(s: Run.RunState) -> Entity.OrderlyState:
		return Run.nearest_orderly(s, body)

	func slot_of(s: Run.RunState, item: String) -> int:
		var b := Inventory.bag_of(s.bags, id)
		for i in Inventory.SLOTS:
			if b.item(i) == item and b.count(i) > 0:
				return i
		return -1

	# --- riding: the card, the contract, the reel ----------------------------------------------

	func _ride(s: Run.RunState, inp: Dictionary) -> void:
		if g.place() != &"prison" and s.car != null and link.car != null and g.ward() == null and Run.in_car(link.car, body):
			var to := Run.car_body(link.car, 0.8 + 0.6 * float(k / 2 % 4) / 2.0, -0.5 + float(k % 2))
			if not near(to.x, to.z, 0.1):
				straight(to.x, to.z)
		var day: Variant = link.client().latest.get("day")
		if day is Dictionary and day.get("reel") is Dictionary and not bool(day["reel"]["skipped"]) and (k + s.day_index) % 3 != 0:
			inp["skipReelAt"] = day["reel"]["started"]
		var a: Array = [0, 0, "", 0, 0, 0, 0, 0, ""]
		var d: Deal.DealState = s.deal
		if d != null and d.offer != null:
			var o := d.offer
			if not _votes.has("d%d" % o.seq):
				_votes["d%d" % o.seq] = [Deal.TAKE if rng.randf() < 0.6 else Deal.PASS, 1 if rng.randf() < 0.5 else 2, g.now + rng.randf_range(1.0, 6.0)]
			var v: Array = _votes["d%d" % o.seq]
			if g.now >= float(v[2]):
				a[0] = o.seq
				a[1] = v[0]
				a[2] = id if v[0] == Deal.TAKE else ""
				if o.dbl_state == &"offered":
					a[3] = v[1]
		var t: Contract.TerminalState = s.terminal
		if t != null and t.offer != null:
			var ck := "c%d" % t.offer.seq
			if not _votes.has(ck):
				_votes[ck] = [Contract.TAKE if rng.randf() < 0.6 else Contract.PASS, rng.randi_range(1, 3), g.now + rng.randf_range(2.0, 9.0)]
			var v2: Array = _votes[ck]
			if g.now >= float(v2[2]):
				a[5] = t.offer.seq
				a[6] = v2[0]
				a[7] = v2[1]
				a[8] = id
		if a[0] != 0 or a[5] != 0:
			inp["deal"] = a

	func _down(s: Run.RunState, inp: Dictionary) -> void:
		inp["use"] = fmod(g.now, 2.0) < 1.0
		var best: Run.RunPlayer = null
		for q in s.players:
			if q.id != id and q.status == &"ok" and q.body.level == body.level and (best == null or M.hypot2(q.body.x - body.x, q.body.z - body.z) < M.hypot2(best.body.x - body.x, best.body.z - body.z)):
				best = q
		if best != null and not near(best.body.x, best.body.z, 1.0) and g.ward() == null and not held():
			want = Vector2(best.body.x - body.x, best.body.z - body.z).limit_length(PlayLink.CRAWL_PACE * dt)
			yaw = atan2(-want.x, -want.y)

	# --- the lift, on a floor of rooms -----------------------------------------------------------

	## Which half of the car the crew has agreed on: BANK once the day's floors are done and the day may be banked.
	func _side(s: Run.RunState) -> float:
		return -0.6 if g.wants_bank(s) else 0.6

	## The wait for the car in the nearest hide with room, as a careful player does. False with none near.
	func _wait_hidden(s: Run.RunState, gap: float, inp: Dictionary) -> bool:
		if _wait_floor != _floor:
			_wait_floor = _floor
			_wait_hide = null
			var best := 24.0
			for h in link.hides:
				var d := M.hypot2(h.front.x / 100.0 - s.car.door_x, h.front.y / 100.0 - s.car.door_z) + float((h.id + k) % g.n) * 2.0
				if h.level == s.car.level and d < best:
					best = d
					_wait_hide = h
		if _wait_hide == null or gap < 2.5:
			return false
		if reach(s, _wait_hide.front.x / 100.0, _wait_hide.front.y / 100.0, _wait_hide.level, 0.4):
			_press_at = g.now + 1.5
			_wait_tries += 1
			inp["hide"] = true
			g.done("waited for the car in a hide")
			if _wait_tries > 6:
				_wait_hide = null
				_wait_tries = 0
		return true

	var _wait_floor := ""
	var _wait_hide: Playroom.Hide = null
	var _wait_tries := 0

	## The eyes on a resident that moves only unseen, whatever the feet do.
	func _watch(s: Run.RunState, res: Entity.OrderlyState, gap: float) -> void:
		if gap < 14.0 and s.plan.place == &"clinic" and (fposmod(s.t + k, 6.0) > (1.2 if careless else 0.3) or gap < (1.5 if careless else 5.0)):
			aim(res.body.x, res.body.z, res.body.y + 1.6)

	func _board(s: Run.RunState, car: Run.CarGeometry, inp: Dictionary) -> void:
		var seat := Run.car_body(car, 0.8 + 0.5 * float(k / 2 % 4), _side(s) + 0.12 * float(k % 3 - 1))
		if Run.in_car(car, body):
			if not near(seat.x, seat.z, 0.08):
				straight(seat.x, seat.z)
			if not careless and s.phase == &"boarding" and k == 0 and g.now - g._phase_at < 40.0:
				for q in s.players:
					if q.status == &"ok" and not Run.in_car(car, q.body):
						inp["hold"] = true
			return
		if s.phase == &"coming":
			var wait := Run.car_body(car, -0.8 - 0.45 * float(k / 3), 0.45 * float(k % 3 - 1))
			reach(s, wait.x, wait.z, car.level, 0.3)
			return
		if near(car.door_x, car.door_z, 1.6) and body.level == car.level:
			var into := Run.car_body(car, 0.7, 0.0)
			straight(into.x, into.z)
			yaw = atan2(-want.x, -want.y)
			return
		var out := Run.car_body(car, -0.8, 0.0)
		if reach(s, out.x, out.z, car.level, 0.5):
			var in2 := Run.car_body(car, 0.7, 0.0)
			straight(in2.x, in2.z)

	func _rooms(s: Run.RunState, me: Run.RunPlayer, inp: Dictionary) -> void:
		var res := threat(s)
		var gap := INF
		if res != null and res.body != null and res.body.level == body.level:
			gap = M.hypot2(res.body.x - body.x, res.body.z - body.z)
		_floor_play(s, me, inp, res, gap)
		if not raised and not inp.has("invOp") and not inp.has("search") and inp.get("use", false) != true and gap < 9.0 and not (careless and s.t < _panic_until):
			_watch(s, res, gap)
		_fiddle(s, gap, inp)
		if s.plan.place == &"arboretum" and gap < 16.0 and s.t >= _panic_until and not careless:
			# It goes by its ears.
			gait = &"creep"
			want = want.limit_length(Stamina.speed_for(gait) * dt)

	var _fiddle_at := 20.0

	## Now and then a hand in the bag: an item used, thrown, dropped or handed over, one picked up, a word said aloud.
	func _fiddle(s: Run.RunState, _gap: float, inp: Dictionary) -> void:
		if fposmod(g.now + 7.0 * k, 41.0) < 1.2:
			inp["voice"] = 8 + (k + int(g.now)) % 8
		if g.now < _fiddle_at or inp.has("invOp") or raised or s.phase == &"boarding":
			return
		_fiddle_at = g.now + rng.randf_range(12.0, 30.0)
		for pk: Inventory.Pickup in s.pickups:
			if pk.at.level == body.level and near(pk.at.x, pk.at.z, Inventory.PICKUP_REACH - 0.1):
				if press(inp, "take", pk.id):
					g.done("reached for a dropped " + pk.item)
				return
		var full: Array[int] = []
		var bag := Inventory.bag_of(s.bags, id)
		for i in Inventory.SLOTS:
			if bag.item(i) != "" and bag.count(i) > 0 and bag.item(i) != "badge":
				full.append(i)
		if full.is_empty():
			return
		var slot := full[rng.randi_range(0, full.size() - 1)]
		var op: String = ["use", "throw", "drop", "use", "give"][rng.randi_range(0, 4)]
		var to: Variant = null
		if op == "give":
			for q in s.players:
				if q.id != id and q.status == &"ok" and q.body.level == body.level and near(q.body.x, q.body.z, 1.6):
					to = q.id
			if to == null:
				return
		if press(inp, op, to, slot):
			g.done("%s %s" % [op, bag.item(slot)])

	func _floor_play(s: Run.RunState, _me: Run.RunPlayer, inp: Dictionary, res: Entity.OrderlyState, gap: float) -> void:
		if _hiding(s, res, gap, inp):
			return
		if s.phase == &"unloading" and Run.in_car(s.car, body):
			var out := Run.car_body(s.car, -1.3 - 0.35 * float(k / 3), 0.7 * float(k % 3 - 1))
			var mid := Run.car_body(s.car, 0.2, 0.0)
			if absf(float(Run.car_local(s.car, body.x, body.z)[1])) > 0.45 and not near(mid.x, mid.z, 0.3):
				straight(mid.x, mid.z)
			else:
				straight(out.x, out.z)
			yaw = atan2(-want.x, -want.y)
			return
		if s.phase == &"coming" and not careless and g.now >= _press_at and _wait_hidden(s, gap, inp):
			return
		if s.phase in [&"coming", &"boarding"]:
			if s.phase == &"boarding" and near(s.car.door_x, s.car.door_z, 4.0) or gap > PANIC or g.now - _floor_t > 300.0:
				if careless and not near(s.car.door_x, s.car.door_z, 8.0):
					gait = &"sprint"
				_board(s, s.car, inp)
				return
		if s.phase == &"unloading" and g.now - _floor_t < 25.0:
			# Clear of the doors, so the lift can go.
			var o2 := Run.car_body(s.car, -2.4, 1.2 * float(k % 3 - 1))
			if near(s.car.door_x, s.car.door_z, 1.8):
				straight(o2.x, o2.z)
				yaw = atan2(-want.x, -want.y)
				return
		# With the quota made and long on the floor, past the resident rather than back and forth before it for ever.
		if not (Run.quota_reached(s) and g.now - _floor_t > 200.0 and fposmod(g.now, 90.0) < 60.0) and _flee(s, res, gap, inp):
			return
		if _heal(s, inp):
			return
		var spent := g.now - _floor_t
		if _errands.is_empty() and not _made.has(_floor):
			_made[_floor] = true
			_errand_time = [50.0, 80.0, 130.0][rng.randi_range(0, 2)]
			_plan_errands(s)
		if not _errands.is_empty() and spent < _errand_time and s.t >= _roam_until:
			if _errand(s, inp, res, gap):
				return
			_errands.pop_front()
			_way_t = -INF
			return
		if Run.quota_reached(s) and Run.job_missing(s):
			_job(s, inp)
			return
		if Run.quota_reached(s):
			var spot := Run.car_body(s.car, -0.7 - 0.5 * float(k / 3), 0.4 * float(k % 3 - 1))
			if reach(s, spot.x, spot.z, s.car.level, 0.4):
				aim(s.car.in_x + body.x, s.car.in_z + body.z)
			if s.phase == &"away" and Run._at_call(body, s.car, {}) and g.now >= _press_at:
				_press_at = g.now + 1.0
				inp["call"] = true
				g.done("called the lift")
			return
		_record(s, res, gap, inp)

	## BC1: the floor's required job: the first of the crew on their feet works it, the others come along.
	var _worker: Worker = null
	func _job(s: Run.RunState, inp: Dictionary) -> void:
		var first: Run.RunPlayer = null
		for p in s.players:
			if first == null and p.status == &"ok":
				first = p
		var on := Worker.on_job(s, first.id if first != null else "")
		for p in s.players:
			if p.id == on:
				first = p
		if first != null and first.id != id:
			if first.body.level != body.level or not near(first.body.x, first.body.z, 3.0 + float(k)):
				reach(s, first.body.x, first.body.z, first.body.level, 2.0)
			return
		if _worker == null:
			_worker = Worker.new()
			_worker.me = id
			_worker.steps_back = not careless
			_worker.from_foot = k % 2 == 0
		if not _worker.step(s, body, dt):
			return
		want = Vector2(_worker.body.x - body.x, _worker.body.z - body.z)
		_goal = Vector3(_worker.body.x, body.level, _worker.body.z)
		yaw = _worker.yaw
		pitch = -0.3
		inp["use"] = _worker.use
		if _worker.press >= 0:
			inp["invOp"] = "lock"
			inp["invArg"] = _worker.press
			g.done("worked at the floor's job")

	var _made := {}
	var _errand_time := 100.0
	var _face := false
	var _dry := -1.0
	var _dry_at := 0.0
	var _dry_near := 0.0

	## The tape: near the resident with the instrument up, looking at it, looking away now and then; nobody near: about.
	func _record(s: Run.RunState, res: Entity.OrderlyState, gap: float, _inp: Dictionary) -> void:
		var there := res != null and res.body != null
		# Long beside it without the pay going up: off for a while, so it comes after them.
		if s.t < _roam_until or _dry < 0.0 or s.floor_earned > _dry_at + 0.01:
			_dry = s.t
			_dry_at = s.floor_earned
		elif gap <= 14.0:
			_dry_near += dt
		if _dry == s.t:
			_dry_near = 0.0
		elif _dry_near > 20.0:
			_dry_near = 0.0
			_roam_until = s.t + 12.0
			_scout = null
			_dry = -1.0
		if there and s.t >= _roam_until and gap <= 9.0 and s.plan.place in [&"clinic", &"orientation"]:
			# It comes only unseen, and only its coming is worth a tape: back to it until it is near, then face it and back off.
			if gap < (2.4 if careless else 3.4):
				if not _face:
					_panic_goal = null
				_face = true
			elif gap > 6.0:
				_face = false
			raised = fposmod(s.t + 2.0 * k, 12.0) < 10.5
			aim(res.body.x, res.body.z, res.body.y + 1.6)
			if _face:
				# Backwards along the floor's ways, the eyes on it.
				if s.orientation:
					want = Vector2(body.x - res.body.x, body.z - res.body.z).normalized() * dt * Instr.RAISED_SPEED_CAP
				else:
					var eyes := Vector2(yaw, pitch)
					if _panic_goal == null or not go(s, _panic_goal):
						_panic_goal = Bot0.flee_goal(s.plan, body, res.body, true)
					yaw = eyes.x
					pitch = eyes.y
				_goal = Vector3.INF
				_anchor = Vector3.INF
			else:
				yaw = wrapf(yaw + PI, -PI, PI)
				pitch = 0.0
			return
		if there and s.t >= _roam_until and gap <= Entity.HEAR_RANGE:
			var hold := 3.1 if careless else (7.0 if s.plan.place == &"arboretum" else HOLD_AT)
			raised = fposmod(s.t + 2.0 * k, 10.0) < 8.0 and gap < Instr.RECORD_RANGE
			if gap > hold:
				if s.plan.place == &"arboretum" and gap < 12.0:
					gait = &"creep"
				go(s, Move.cell_of(s.plan, res.body))
			elif gap < hold - 0.4:
				var away := Vector2(body.x - res.body.x, body.z - res.body.z).normalized() * dt * Instr.RAISED_SPEED_CAP
				want = away
			aim(res.body.x, res.body.z, res.body.y + 1.6)
			if fposmod(s.t + 0.06 * k, 5.0) < (1.15 if careless else 0.6):
				yaw = wrapf(yaw + PI, -PI, PI)
				pitch = 0.0
			return
		if there and s.t >= _roam_until:
			gait = &"creep" if s.plan.place == &"arboretum" and fmod(s.t, 20.0) < 8.0 else &"walk"
			if go(s, Move.cell_of(s.plan, res.body)):
				return
		if _scout == null or not go(s, _scout):
			_scout = _somewhere(s)

	func _somewhere(s: Run.RunState) -> Floor.Pos:
		var d := Floor.distances_from(s.plan, s.plan.landing)
		for _i in 30:
			var at := rng.randi_range(0, d.size() - 1)
			if d[at] > 0:
				var size := s.plan.width * s.plan.height
				return Floor.Pos.make(at / size, at % s.plan.width, at % size / s.plan.width)
		return s.plan.landing

	## Away from a resident that is on them; a flare if one is held. True while running.
	func _flee(s: Run.RunState, res: Entity.OrderlyState, gap: float, inp: Dictionary) -> bool:
		if s.seek != null and not (s.seek as Seek.SeekState).counting:
			return false
		var near_it := 1.6 if careless else PANIC
		if s.plan.place == &"clinic" and not careless:
			# It cannot move while it is looked at: away along the floor's ways, slowly, the eyes on it (_watch).
			if gap < 1.8 and s.t >= _panic_until:
				_panic_until = s.t + 6.0
				_panic_goal = Bot0.flee_goal(s.plan, body, res.body, true)
			if s.t < _panic_until and gap < 6.0:
				if _panic_goal == null or not go(s, _panic_goal):
					_panic_until = -1.0
					return false
				return true
			return false
		if gap < near_it and s.t >= _panic_until and s.t >= _roam_until:
			_panic_until = s.t + 4.0
			_panic_goal = Bot0.flee_goal(s.plan, body, res.body, true)
			var f := slot_of(s, "flare")
			if f >= 0 and rng.randf() < 0.6:
				aim(res.body.x, res.body.z, res.body.y + 1.2)
				if press(inp, "use", null, f):
					g.done("threw a flare")
					return true
		if s.t < _panic_until:
			gait = &"sprint"
			if _panic_goal != null and go(s, _panic_goal):
				return true
			_panic_until = -1.0
		return false

	func _heal(s: Run.RunState, inp: Dictionary) -> bool:
		if careless and s.players.size() > 2:
			return false
		var best: Run.RunPlayer = null
		var best_d := 45.0
		for q in s.players:
			if q.id == id or q.status != &"down" or (g.ward() == null and q.body.level != body.level and s.plan.place != &"clinic"):
				continue
			var r := Run.nearest_orderly(s, q.body)
			if r != null and r.body != null and r.body.level == q.body.level and M.hypot2(r.body.x - q.body.x, r.body.z - q.body.z) < 4.0:
				continue
			var d := M.hypot2(q.body.x - body.x, q.body.z - body.z)
			if d < best_d:
				best = q
				best_d = d
		if best == null:
			return false
		aim(best.body.x, best.body.z)
		if best.body.level == body.level and best_d <= Run.HEAL_REACH - 0.25:
			inp["use"] = true
			_goal = Vector3.INF
			return true
		gait = &"sprint"
		if best_d < 2.0 and best.body.level == body.level:
			straight(best.body.x, best.body.z)
		elif not go(s, Move.cell_of(s.plan, best.body)):
			straight(best.body.x, best.body.z)
		return true

	## In or going to a hide: in the Playroom's count, and out again once it is over. True while it is about that.
	func _hiding(s: Run.RunState, res: Entity.OrderlyState, gap: float, inp: Dictionary) -> bool:
		var r: Variant = PlayLink.seek_row_of(link.client().latest, id)
		if r == null:
			return false
		var phase := str(r["phase"])
		var st := str(r["status"])
		var sk: Seek.SeekState = s.seek
		var count := sk != null and sk.counting
		if st == "taken":
			inp["hide"] = fmod(g.now, 0.6) < dt * 1.5
			return true
		if st != "ok":
			return true
		if phase == "inside":
			inp["peek"] = fmod(g.now, 7.0) > 6.0
			if sk != null and not count and gap < 9.0 and gap > 2.0:
				# A tape from the hide, looking out.
				inp["peek"] = fmod(g.now, 7.0) > 2.0
				raised = true
				_hide_at = g.now + 6.0
			var stay: bool = (count or g.now < _hide_at) if sk != null else g.now < _hide_at or (gap < 7.0 and g.now < _hide_at + 25.0)
			if sk == null and s.phase == &"coming":
				stay = true
			if not stay and g.now >= _press_at:
				_press_at = g.now + 1.2
				inp["hide"] = true
				g.done("out of a hide")
			return true
		if phase != "out":
			return true
		if not count or res == null:
			return false
		var best: Playroom.Hide = null
		var best_d := INF
		for h in link.hides:
			if h.level != body.level:
				continue
			var taken := 0
			for q: Dictionary in link.client().latest["seek"]["players"]:
				if int(q["hide"]) == h.id:
					taken += 1
			if taken >= h.capacity:
				continue
			var d := M.hypot2(h.front.x / 100.0 - body.x, h.front.y / 100.0 - body.z) + (3.0 * float((h.id + k) % 3))
			if d < best_d:
				best = h
				best_d = d
		if best == null or (careless and (sk.counts + k) % 4 == 0):
			return false
		gait = &"sprint" if best_d > 12.0 else &"walk"
		if reach(s, best.front.x / 100.0, best.front.y / 100.0, best.level, 0.4) and g.now >= _press_at:
			_press_at = g.now + 1.2
			inp["hide"] = true
			inp["hideFast"] = s.t > sk.t0 + sk.hide_len - 3.0
			g.done("hid in the count")
		return true

	# --- errands: what there is to do on a floor besides the tape ----------------------------------

	func _plan_errands(s: Run.RunState) -> void:
		var list: Array[Dictionary] = []
		if s.find != null:
			var ff: Findables.FindFloor = s.find
			var mine: Array = []
			for i in ff.pieces.size():
				if i % g.n == k % maxi(1, mini(g.n, ff.pieces.size())):
					mine.append(ff.pieces[i])
			for i in mini(mine.size(), 2 + rng.randi_range(0, 3)):
				var p: Furniture.Piece = mine[rng.randi_range(0, mine.size() - 1)]
				list.append({"kind": "search", "piece": p, "at": Game.piece_stand(s, p), "level": p.level, "most": 45.0})
		if not link.hides.is_empty() and s.seek == null and rng.randf() < 0.5:
			var h: Playroom.Hide = link.hides[rng.randi_range(0, link.hides.size() - 1)]
			list.append({"kind": "hide", "hide": h, "at": Vector2(h.front.x, h.front.y) / 100.0, "level": h.level, "most": 50.0})
		if s.dangers != null:
			var seen := {}
			for rec: Dictionary in (s.dangers as Effects.DangerFloor).records:
				var kind := StringName(rec["kind"])
				if kind in [&"breakers", &"standpipes", &"lens_lock"]:
					if not seen.has(kind) and (hash("%s%s%d" % [g.seed, kind, s.depth]) % g.n == k):
						list.push_front({"kind": String(kind), "most": 170.0, "wrong": rng.randf() < 0.3})
					seen[kind] = true
				elif rng.randf() < (0.08 if g.n == 1 and kind in [&"snare", &"grabber", &"trapdoor"] else (0.7 if careless else 0.3)) and kind != &"track_gap":   # MP1: it hangs on the wall, and the job goes there
					list.append({"kind": "danger", "what": String(kind), "rec": int(rec["id"]), "at": Vector2(float(rec["x"]), float(rec["z"])), "level": int(rec["level"]), "most": 40.0})
		# Not everything at once: a floor is not a list.
		while list.size() > (4 if g.n == 1 else 6):
			list.pop_back()
		_errands = list

	## Works on the first errand. False once it is over.
	func _errand(s: Run.RunState, inp: Dictionary, _res: Entity.OrderlyState, _gap: float) -> bool:
		var e: Dictionary = _errands[0]
		if not e.has("t0"):
			e["t0"] = g.now
		if g.now - float(e.t0) > float(e.most):
			g.done("gave up " + str(e.kind) + (" " + str(e.what) if e.has("what") else ""))
			return false
		match str(e.kind):
			"search":
				return _search(s, e, inp)
			"hide":
				var h: Playroom.Hide = e.hide
				if e.has("in"):
					return false
				if reach(s, e.at.x, e.at.y, e.level, 0.35) and g.now >= _press_at:
					_press_at = g.now + 1.2
					inp["hide"] = true
					inp["hideFast"] = careless
					_hide_at = g.now + rng.randf_range(4.0, 9.0)
					e["tries"] = int(e.get("tries", 0)) + 1
					g.done("into a hide (%s)" % h.kind)
					if int(e.tries) > 2:
						return false
				return true
			"danger":
				gait = &"walk" if not e.what in ["steam"] or careless else &"creep"
				if reach(s, e.at.x, e.at.y, e.level, 0.35) or Move.cell_of(s.plan, body) == null:
					e["stay"] = float(e.get("stay", 0.0)) + dt
					if float(e.stay) > 3.0:
						g.done("stood at " + str(e.what))
						return false
				return true
			"breakers":
				return _breakers(s, e, inp)
			"standpipes":
				return _standpipes(s, e, inp)
			"lens_lock":
				return _lens(s, e, inp)
			"take":
				return false
		return false

	func _search(s: Run.RunState, e: Dictionary, inp: Dictionary) -> bool:
		var ff: Findables.FindFloor = s.find
		var p: Furniture.Piece = e.piece
		if ff == null or ff.opened.has(p.id):
			if e.has("on"):
				g.done("searched")
			return false
		if not reach(s, e.at.x, e.at.y, p.level, 0.25):
			return true
		aim(p.x / 100.0, p.y / 100.0)
		e["on"] = float(e.get("on", 0.0)) + dt
		inp["search"] = true
		inp["searchFast"] = careless
		if float(e.on) > 7.0:
			if Findables.piece_in_reach(ff, body, yaw) == p:
				g.fault("search", "%s stood at the %s %d and held the key for 7 s and it did not open (at %.2f, %.2f)" % [id, p.kind, p.id, body.x, body.z], "piece%d" % p.id)
			else:
				g.done("no drawer in reach")
			return false
		return true

	func _recs(s: Run.RunState, kind: StringName) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		if s.dangers != null:
			for r: Dictionary in (s.dangers as Effects.DangerFloor).records:
				if StringName(r["kind"]) == kind:
					out.append(r)
		return out

	func _stand(s: Run.RunState, rec: Dictionary, at: Vector2, thing: Vector3) -> bool:
		var there := reach(s, at.x, at.y, int(rec["level"]), 0.3)
		if there:
			aim(thing.x, thing.z, thing.y)
		return there

	func _breakers(s: Run.RunState, e: Dictionary, inp: Dictionary) -> bool:
		var recs := _recs(s, &"breakers")
		if recs.size() < 2:
			return false
		var panel := recs[0] if not Breakers.is_cabinet(recs[0]) else recs[1]
		var cab := recs[1] if Breakers.is_cabinet(recs[1]) else recs[0]
		var state := StringName(cab["state"])
		if state == &"open":
			var st: Array = Game.puzzle_stands(cab)[0]
			if _stand(s, cab, st[1], Breakers.thing_at(cab, Breakers.ENVELOPE)):
				var got := int(cab["n"][0])
				if got & 1 == 0:
					press(inp, "lock", Breakers.ENVELOPE)
				elif got & 2 == 0 and int(e.get("gift", 0)) < 3:
					if press(inp, "lock", Breakers.GIFT):
						e["gift"] = int(e.get("gift", 0)) + 1
				else:
					g.done("opened the breakers' cabinet")
					return false
			return true
		var right := -1
		for i in 4:
			var b: Array = panel["k"]["blocks"][i]
			if absf(float(b[0]) - float(cab["n"][2])) < 0.1 and absf(float(b[1]) - float(cab["n"][3])) < 0.1:
				right = i
		if right < 0:
			g.fault("puzzle", "no switch of the breakers' panel darkens the cabinet's block", "breakers")
			return false
		var pull := right
		if e.wrong and not e.has("tried"):
			pull = (right + 1) % 4
		if Breakers.down_of(panel) != right:
			var st: Array = Game.puzzle_stands(panel)[0]
			if _stand(s, panel, st[1], Breakers.thing_at(panel, Breakers.SWITCH + pull)):
				if Breakers.down_of(panel) == pull:
					e["tried"] = true
				elif press(inp, "lock", Breakers.SWITCH + pull):
					g.done("pulled a breaker")
			return true
		gait = &"sprint"
		var c: Array = Game.puzzle_stands(cab)[0]
		if _stand(s, cab, c[1], c[3]) and state == &"shut":
			press(inp, "lock", Breakers.DOOR)
		return true

	func _standpipes(s: Run.RunState, e: Dictionary, inp: Dictionary) -> bool:
		var recs := _recs(s, &"standpipes")
		if recs.is_empty():
			return false
		var rec := recs[0]
		var state := StringName(rec["state"])
		var stands := Game.puzzle_stands(rec)
		if state in [&"free", &"opening", &"open"]:
			var thing := Standpipes.LID if state == &"free" else (Standpipes.ENVELOPE if int(rec["n"][4]) & 1 == 0 else Standpipes.GIFT)
			if _stand(s, rec, stands[3][1], Standpipes.thing_at(rec, thing)):
				if state == &"open" and (int(rec["n"][4]) == 3 or int(e.get("gift", 0)) > 3):
					g.done("opened the pump chest")
					return false
				if state != &"opening" and press(inp, "lock", thing) and thing == Standpipes.GIFT:
					e["gift"] = int(e.get("gift", 0)) + 1
			return true
		var next := Standpipes.opened(rec) + 1
		var pipe := -1
		for i in 3:
			if int(rec["k"]["pitch"][i]) == next:
				pipe = i
		if e.wrong and not e.has("tried") and state != &"shriek":
			pipe = (pipe + 1) % 3
		if state == &"shriek":
			e["tried"] = true
		if pipe < 0:
			return false
		gait = &"creep" if near(stands[pipe][1].x, stands[pipe][1].y, 3.0) else &"walk"
		if _stand(s, rec, stands[pipe][1], Standpipes.thing_at(rec, pipe)) and state != &"shriek":
			var h: Variant = rec["k"]["hold"][pipe]
			if h != null and str(h[0]) == id:
				inp["use"] = true
			elif press(inp, "lock", Standpipes.PIPE + pipe):
				inp["use"] = true
				e["presses"] = int(e.get("presses", 0)) + 1
				g.done("a hand on a pipe")
		return true

	func _lens(s: Run.RunState, e: Dictionary, inp: Dictionary) -> bool:
		var cab := {}
		for r in _recs(s, &"lens_lock"):
			if StringName(r["state"]) != &"paint":
				cab = r
		if cab.is_empty():
			return false
		var state := StringName(cab["state"])
		var st: Array = Game.puzzle_stands(cab)[0]
		var thing := LensLock.HANDLE
		if state == &"open":
			thing = LensLock.ENVELOPE if int(cab["n"][3]) & 1 == 0 else LensLock.CARTON
			if int(cab["n"][3]) == 3 or int(e.get("gift", 0)) > 3:
				g.done("opened the lens lock")
				return false
		elif not (e.wrong and not e.has("tried")):
			for i in 3:
				if int(cab["n"][i]) != int(cab["k"]["code"][i]):
					thing = i
					break
		if _stand(s, cab, st[1], LensLock.thing_at(cab, thing)) and state in [&"shut", &"open"] and press(inp, "lock", thing):
			if thing == LensLock.HANDLE:
				e["tried"] = true
			elif thing == LensLock.CARTON:
				e["gift"] = int(e.get("gift", 0)) + 1
		return true

	# --- the Reactor: the game's own station crews (sim/bot.gd), pressed as keys -----------------------

	var _slip_from := Vector2.INF
	var _slip_at := 0.0
	var _slip_until := -INF
	var _slip_side := 1.0
	var _slip_way := Vector2.ZERO

	func _reactor(s: Run.RunState, inp: Dictionary) -> void:
		var want_in := g.station_input(id)
		if want_in == null:
			return
		var p := g.row(id)
		want = Vector2(want_in.body.x - p.body.x, want_in.body.z - p.body.z) * every
		if want.length() > 1e-4:
			_goal = Vector3(body.x + want.x * 20.0, 0, body.z + want.y * 20.0)
			# These crews press straight on against the side of the engine: after a second and a half, a second's walk to
			# one side, and the next time to the other.
			if g.now < _slip_until:
				want = want.orthogonal().normalized() * want.length() * _slip_side if _slip_way == Vector2.ZERO else _slip_way
				_slip_way = want
			elif M.hypot2(body.x - _slip_from.x, body.z - _slip_from.y) > 0.25:
				_slip_from = Vector2(body.x, body.z)
				_slip_at = g.now
			elif g.now - _slip_at > 1.5:
				_slip_until = g.now + 1.0
				_slip_side = -_slip_side
				_slip_way = Vector2.ZERO
				_slip_from = Vector2.INF
		gait = want_in.gait
		yaw = want_in.yaw
		pitch = want_in.pitch
		raised = want_in.raised == true
		inp["use"] = want_in.use
		if want_in.inv_op == &"lock":
			inp["invOp"] = "lock"
			inp["invArg"] = int(want_in.inv_arg)
			g.done("sent the light on")
		inp["hold"] = want_in.hold_doors
		if want_in.call and g.now >= _press_at:
			_press_at = g.now + 1.0
			inp["call"] = true
		if s.phase == &"boarding" and Run.in_car(s.car, body):
			var seat := Run.car_body(s.car, 0.8 + 0.5 * float(k / 2 % 4), 0.5 * float(k % 2 * 2 - 1))
			straight(seat.x, seat.z)

	# --- the Hanging Ward -------------------------------------------------------------------------------

	## On along the Ward's own ways to a point; true once within `d`.
	func _ward_go(to: Vector3, d := 0.5) -> bool:
		if near(to.x, to.z, d) and absf(to.y - body.y) < 1.0:
			return true
		var at := Vector3(body.x, body.y, body.z)
		if _route_goal.distance_to(to) > 0.3 or (_route.is_empty() and g.now >= _route_t):
			if g.route_free():
				_route = WardRoute.find(ward.model, at, Vector2(to.x, to.z), 0.4, 30000, 0, null, to.y)
				_route_goal = to
				_route_t = g.now + 4.0
				if _route.is_empty():
					g.done("no Ward route")
		while not _route.is_empty() and M.hypot2((_route[0] as Vector3).x - body.x, (_route[0] as Vector3).z - body.z) < 0.12:
			_route.pop_front()
		if _route.is_empty():
			return false
		var w: Vector3 = _route[0]
		_goal = Vector3(w.x, w.y, w.z)
		want = Vector2(w.x - body.x, w.z - body.z).limit_length(Stamina.speed_for(gait) * dt)
		if want.length() > 1e-4:
			yaw = atan2(-want.x, -want.y)
			pitch = 0.0
		if at.distance_to(_ward_last) < 0.01:
			_ward_still += dt
			if _ward_still > 1.5:
				_route.clear()
				_ward_still = 0.0
		else:
			_ward_still = 0.0
		_ward_last = at
		return false

	var _ward_last := Vector3.INF
	var _ward_still := 0.0

	func _ward(s: Run.RunState, inp: Dictionary) -> void:
		var w := g.ward()
		if ward == null or w.webbed.has(id):
			inp["use"] = fmod(g.now, 0.5) < 0.25
			return
		var door := w.lift_door()
		var at := Vector3(body.x, body.y, body.z)
		if s.phase == &"unloading" or (s.phase == &"away" and not w.clear_of_lift(at)):
			_ward_go(door + Vector3(-0.3 + 0.35 * float(k % 3 - 1), 0.0, 2.4 + 0.5 * float(k / 3)), 0.3)
			return
		var limb := w.posed_limb(s.t)
		var gap := INF
		var tip := Vector3.INF
		for p in limb:
			var d := p.distance_to(at + Vector3.UP * 1.25)
			if d < gap:
				gap = d
				tip = p
		if s.phase in [&"coming", &"boarding"]:
			var car := g.host()._ward_car
			if s.phase == &"boarding":
				var seat := Run.car_body(car, 0.8 + 0.4 * float(k / 2 % 4), _side(s) * 0.55)
				if w.in_lift(at) or near(door.x, door.z, 1.4):
					straight(seat.x, seat.z)
				else:
					_ward_go(door + Vector3(0.0, 0.0, 0.7), 0.4)
			else:
				_ward_go(door + Vector3(0.35 * float(k % 3 - 1), 0.0, 1.9 + 0.5 * float(k / 3)), 0.4)
			return
		# A crewmate in the web: cut them down once he is gone.
		for id2: String in w.webbed:
			var hung := w.web_body(id2)
			if gap > 9.0 and not careless:
				aim(hung.x, hung.z)
				if near(hung.x, hung.z, Run.HEAL_REACH - 0.3):
					inp["use"] = true
				else:
					# At the height of the ground under the web, not their own: from 1.003 m up no spot there was within the route's
					# GOAL_RISE, and it searched the whole Ward for a minute, every 4 s.
					_ward_go(w.hang_points[int(w.webbed[id2].point)].at, Run.HEAL_REACH - 0.35)
				return
		# WA1: the call line first: one cranks, the others wait by the lift. Not in a house he is at.
		if Run.quota_reached(s) and Run.job_missing(s) and g.now - _floor_t < 600.0:
			var line := Assignment.of_floor(s.dangers)
			if line.get("job") == &"wrong_address" and (w.encounter == &"idle" or w.resident_house != int(line["exchanges"][int(line["part"])]["n"][CallLine.HOUSE])):
				var ex: Dictionary = line["exchanges"][int(line["part"])]
				if k != g.first_up():
					_ward_go(door + Vector3(0.35 * float(k % 3 - 1), 0.0, 1.9 + 0.5 * float(k / 3)), 0.4)
				elif _ward_go(CallLine.point_of(ex, Vector3(0, 0, CallLine.STAND)), 0.35):
					aim(CallLine.hub_of(ex).x, CallLine.hub_of(ex).z, CallLine.hub_of(ex).y)
					inp["use"] = true
					if str(ex["state"]) == "lit" and g.now >= _press_at:
						_press_at = g.now + 0.6
						inp["invOp"] = "lock"
						inp["invArg"] = CallLine.FIRST + int(line["part"])
						g.done("cranked an exchange")
				return
		if Run.quota_reached(s) or g.now - _floor_t > 420.0:
			if w.called and w.station != Vector3.INF and k == g.first_up():
				if _ward_go(w.station, 0.45) and g.now >= _press_at:
					_press_at = g.now + 1.0
					inp["call"] = true
			else:
				_ward_go(door + Vector3(0.35 * float(k % 3 - 1), 0.0, 1.9 + 0.5 * float(k / 3)), 0.4)
			return
		# The tape: bring him to a house, record him from its entry, walk out when he comes near.
		var gr := g.ward_graph()
		var active := w.encounter in [&"warning", &"climbing", &"searching"]
		var house: int = w.resident_house if active and w.resident_house >= 1 else g.ward_house(w)
		var out: Vector3 = gr.pts[gr.door_out[house]]
		if gap < 2.2:
			gait = &"sprint" if gap < 1.5 else &"walk"
			_ward_go(out)
			return
		if active and gap < 9.0:
			raised = true
			aim(tip.x, tip.z, tip.y)
			return
		var entry: Vector3 = gr.pts[gr.rooms[house][&"entry"]]
		if active:
			_ward_go(entry if k % 2 == 0 else out)
			return
		if k == g.first_up():
			# The lure: a run back and forth between the entry and the gallery.
			gait = &"sprint"
			if _drop > 0.0:
				if _ward_go(out):
					_drop = 0.0
			elif _ward_go(entry):
				_drop = 1.0
		else:
			_ward_go(out, 1.2)

	# --- the prison -----------------------------------------------------------------------------------------

	func _at_home(s: Run.RunState, inp: Dictionary) -> void:
		var hk := "%d" % s.day_index
		if s.bed != null and s.bed.in_bed.has(id):
			return
		var sh: Shop.ShopState = s.shop_state
		var waking := sh != null and sh.wake_until >= 0.0
		var key := hk + ("w" if waking else "")
		if key != _home_key:
			_home_key = key
			_home.clear()
			if waking:
				_home.append({"kind": "cabinet"})
			else:
				for i in rng.randi_range(0, 2):
					_home.append({"kind": "shop"})
				if rng.randf() < 0.6:
					_home.append({"kind": "skills"})
				if s.recreation != null:
					for i in rng.randi_range(1, 4):
						_home.append({"kind": "rec", "bay": rng.randi_range(0, 3)})
				if rng.randf() < 0.4:
					_home.append({"kind": "cabinet"})
				_home.append({"kind": "bed"})
		if _home.is_empty() or s.lights_out_t >= 0.0:
			return
		var e: Dictionary = _home[0]
		if not e.has("t0"):
			e["t0"] = g.now
		var over := g.now - float(e.t0) > 60.0
		match str(e.kind):
			"shop":
				if _to_station(s, &"shop") and g.now >= _press_at:
					var n := rng.randi_range(0, Shop.ITEMS.size() - 1)
					press(inp, "buy", n)
					over = true
			"skills":
				if _to_station(s, &"skills") and g.now >= _press_at:
					press(inp, "skill", [0, 2, 4, 6, 5, 7, 8, 9][rng.randi_range(0, 7)])
					e["n"] = int(e.get("n", 0)) + 1
					over = over or int(e.n) >= 2
			"rec":
				over = _gamble(s, e, inp) or (over and Recreation._open_play_of(s.recreation, id).is_empty())
			"cabinet":
				var ids := Run._ids_of(s.players)
				if Shop.at_cabinet(s.plan, ids, id, body):
					e["n"] = int(e.get("n", 0)) + (1 if press(inp, "fetch" if int(e.get("n", 0)) % 2 == 0 else "stash", rng.randi_range(0, 3)) else 0)
					over = over or int(e.n) >= 6
				else:
					var cc := Shop.cabinet_cell(ids, id)
					if not go(s, Floor.Pos.make(0, cc.x, cc.y)):
						over = true
			"bed":
				var bunk := Run.bunk_body(s.plan, Run._ids_of(s.players), id)
				if reach(s, bunk.x, bunk.z, 0, 0.4):
					inp["use"] = true
				over = false
				if g.now - float(e.t0) > 90.0 and s.lights_out_t < 0.0:
					g.fault("bed", "%s has held the key at their bunk for long and is not in bed" % id, id)
		if over:
			_home.pop_front()
			_way_t = -INF

	func _to_station(s: Run.RunState, kind: StringName) -> bool:
		var here := Move.cell_of(s.plan, body)
		if here != null and Prison.station_at(Vector2i(here.x, here.y)) == kind:
			return true
		for c in Prison.window_positions():
			if Prison.station_at(c) == kind:
				go(s, Floor.Pos.make(0, c.x, c.y))
				return false
		return false

	## Up to three plays at one machine. True when through with it.
	func _gamble(s: Run.RunState, e: Dictionary, inp: Dictionary) -> bool:
		var r: Recreation.RecState = s.recreation
		var play := Recreation._open_play_of(r, id)
		var bay := int(e.bay) if play.is_empty() else int(play["bay"])
		var name := &""
		for b in r.bays:
			if int(b["bay"]) == bay and bool(b.get("open", true)):
				name = StringName(b["machine"])
		if name == &"":
			return true
		var f := Prison.rec_bay_front(bay)
		var face := Prison.rec_bay_facing(bay)
		var at := f + face * 0.6
		at.x += 0.35 * float(k % 3 - 1) * absf(face.y)
		at.y += 0.35 * float(k % 3 - 1) * absf(face.x)
		if not reach(s, at.x, at.y, 0, 0.35):
			return false
		aim(f.x - face.x, f.y - face.y)
		if not play.is_empty():
			var cfg: Dictionary = Recreation.cfg(name).duplicate()
			cfg["stop"] = 1 + (k + int(play["number"])) % 6
			cfg["back"] = ["cream", "green", "number"][(k + int(play["number"])) % 3]
			var a := Recreation.machine(name).auto(play, cfg)
			if a >= 0 and str(play["line"]) == "" and g.now >= _press_at:
				if name == &"twenty_one" and (k + int(play["number"])) % 3 == 0 and a != 1:
					a = 2 if not e.has("dbl%d" % int(play["id"])) else a
					e["dbl%d" % int(play["id"])] = true
				press(inp, "act", a)
			return false
		var left := Recreation.pct_left(s, id)
		var stakes := Recreation.pct_stakes(left, Recreation.plate_of(name))
		if stakes.is_empty() or int(e.get("n", 0)) >= 3:
			return true
		if g.now >= _press_at:
			press(inp, "stake", stakes[rng.randi_range(0, stakes.size() - 1)])
			_press_at = g.now + 1.0
			e["n"] = int(e.get("n", 0)) + 1
		return false
