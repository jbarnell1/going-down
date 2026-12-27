# Every number the home server can send reaches every screen, on every floor, for every crew.
#
# Twice a number the rules may hold was one a screen's reader refused (net/protocol.gd, net/*_wire.gd): the whole
# message was then dropped, and every screen of the crew stood still. So this test builds the server's own room
# (server/room.gd, the door without sockets), puts a crew on a floor and lets them do what crews do, takes the world
# the host would send, writes and reads it as the network does, and asks:
#   - that it reads at all;
#   - that every field and every row that was sent arrived, equal (to the centimetre or the millisecond it is sent in);
#   - that the eye marks a screen draws for it are as many as the host asks for, and are joined up only when enough look.
# Floors 1 to 21, the prison and the practice floor; crews of 1, 4 and 8, with somebody left behind, somebody late, somebody who quit and
# somebody at the prison's tape deck; every live setting at its least and at its most, one at a time and all together.
#
# The quick and the default size take the cases that would have caught both old freezes. The whole of it, by hand,
# in parts that may run side by side (or without --part, one after another):
#   godot --headless --path godot --script res://tests/run_tests.gd -- prop_every_number --full --part=1/69
# (69: one floor and one crew a part.)
# Each part prints the fields that never held anything in it. The part that finishes last judges them all together: a field,
# a block or a word of the reader's lists that no part ever saw fails it, unless NEVER says why (so a new field is covered here).
extends RefCounted

const T = preload("res://tests/t.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Protocol = preload("res://net/protocol.gd")
const Review = preload("res://net/reactor_review.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Settings = preload("res://sim/settings.gd")
const Dangers = preload("res://sim/dangers.gd")
const Inventory = preload("res://sim/inventory.gd")
const Shop = preload("res://sim/shop.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Prison = preload("res://sim/prison.gd")
const Station = preload("res://sim/station.gd")
const SR = preload("res://sim/station_floor.gd")
const TapeLib = preload("res://sim/tape.gd")
const Hud = preload("res://client/hud.gd")
const Orientation = preload("res://sim/orientation.gd")
const Places = preload("res://sim/places.gd")
const Split = preload("res://sim/split.gd")
const Deal = preload("res://sim/deal.gd")
const Contract = preload("res://sim/contract.gd")
const Instr = preload("res://sim/instrument.gd")
const Seek = preload("res://sim/seek.gd")
const WardWire = preload("res://net/ward_wire.gd")

const DT := 0.05
const SEED := "every-number"
const LAST_DEPTH := 21
## The practice floor before a first run, among the depths this test begins on.
const PRACTICE := -1
const CREWS: Array[int] = [1, 4, 8]
## What the home server is started with, beyond the room's own defaults (server/run-on-host.sh).
const Switches = preload("res://tests/server_switches.gd")
## Numbers travel in centimetres or milliseconds.
const NEAR := 0.0051
## Fields left out of the message on purpose: a false sight goes only to the one it is for, so it does not say whose it is.
const LEFT_OUT: Array[String] = ["split.sights[].for"]

# ---------------------------------------------------------------------------------------------
# The room and its crew.

## The door without sockets: it keeps the last run message it was given for each player.
class Door extends WsServer:
	var last := {}

	func _init() -> void:
		super._init("x", true, func(_l: String) -> void: pass)

	func send(id: String, text: String) -> void:
		last_sent = true
		if text.begins_with("n"):
			last[id] = text.substr(text.find("|") + 1)

class Rig:
	var ws := Door.new()
	var room: Room
	var host: Host
	var now := 0.0
	var ids: Array[String] = []
	## Per player: running counts of presses, and where they stand and what they do now.
	var said := {}
	var where := {}
	var doing := {}
	var rev := 1
	var tag := ""
	## Whether the crew banks when the car comes; and how many changes of parts the car has stood there, or been under way.
	var banks := false
	var boarding := 0
	var riding := 0
	var abed := 0
	## Counts the states of late(), so that each is read by another of the crew.
	var turn := 0

	func _init(seed: String, depth: int, n: int) -> void:
		room = Room.new(ws, func(_l: String) -> void: pass)
		room.configure_campaign_trades({})
		room.fixed_seed = seed
		for i in n:
			come("p%d" % (i + 1))
		room.update(now)
		# As the host's START ON does it (the prison), or the first floor.
		if depth == 0:
			room.start_on = 0
		elif depth == PRACTICE:
			room.orientation_campaign = true
		else:
			room.first_depth = depth
		for id in ids:
			room.ready[id] = now
		room._begin(now)
		host = room.host
		tag = ("floor %d, %d players" % [depth, n]) if depth != PRACTICE else ("the practice floor, %d players" % n)
		if host == null:
			return
		var kinds: Array = Dangers.data_enabled()
		for kind in Switches.dangers():
			if not kinds.has(StringName(kind)):
				kinds.append(StringName(kind))
		host.state = Dangers.with_dangers(Run.with_lamp(Run.with_flare(host.state)), kinds)
		for id in ids:
			say(id, {"type": "join", "name": name_of(id), "ct": now})
		# The Ward's climbing paths are built when a Ward is reached (once for a seed), not a piece a tick on every floor.
		host._roam_build = null
		tick()

	## As long as the door lets a name be.
	func name_of(id: String) -> String:
		return id.to_upper().rpad(16, "W")

	## The connection of `id` ends.
	func go(id: String) -> void:
		ids.erase(id)
		ws.events.append({"kind": "left", "id": id})
		tick()

	func come(id: String) -> void:
		ids.append(id)
		said[id] = {"seq": 0, "hides": 0, "calls": 0, "pickUps": 0, "invs": 0, "marks": 0, "peels": 0}
		ws.events.append({"kind": "joined", "id": id, "name": name_of(id)})

	func say(id: String, m: Dictionary) -> void:
		ws.events.append({"kind": "message", "id": id, "data": "n%d|%s" % [room.epoch, Protocol.encode(m)]})

	func press(id: String, what: String) -> void:
		said[id][what] += 1

	## One tick of the server, with what every player's screen sends first.
	func tick(times := 1) -> void:
		for k in times:
			now += DT
			for id in ids:
				var p: Variant = host._players.get(id)
				if p == null or p.left or p.body == null:
					continue
				# Where they stand is this test's to say: no walk to judge.
				host._trusted[id] = true
				var c: Dictionary = said[id]
				c["seq"] += 1
				var m := {"type": "input", "seq": c["seq"], "ct": now, "body": where.get(id, p.body), "eye": 1.6, "yaw": 0.0, "pitch": 0.0,
					"hFovDeg": 100.0, "vFovDeg": 70.0, "raised": true, "holdDoors": false, "gait": "walk", "seeing": false,
					"calls": c["calls"], "pickUps": c["pickUps"], "ackEvent": host.event_log.size(), "ackHt": now, "renderTime": now,
					"placeAck": int(p.place["seq"]) if p.place != null else 0, "seen": [], "hides": c["hides"], "fastHides": 0,
					"marks": c["marks"], "peels": c["peels"], "invs": c["invs"], "invSel": 0}
				m.merge(doing.get(id, {}), true)
				if m["gait"] != "walk":
					# To and fro: a runner who stands is not running.
					var b: Move.Body = m["body"]
					m["body"] = Move.Body.make(b.x + (0.2 if int(c["seq"]) % 2 == 0 else 0.0), b.z, b.level, b.y)
				say(id, m)
			room.update(now)

	## Live settings as the desk puts them in force.
	func tune(values: Dictionary) -> void:
		rev += 1
		host.set_tuning(values, rev)

	## The crew arrives on this floor anew, so that what is fixed on arrival is fixed by the settings in force.
	func arrive_again() -> void:
		var s := host.state.copy()
		s.phase = &"riding"
		s.going_up = false
		s.timer = 60.0
		host.state = s
		where.clear()
		host.move_crew(s.depth, "")
		tick()

	func up() -> Array[String]:
		var out: Array[String] = []
		for p in host.state.players:
			if p.status == &"ok" and ids.has(p.id):
				out.append(p.id)
		return out

	func stop() -> void:
		if room.running():
			room._end_run()

## Somebody left behind, somebody who joined late and stays, somebody who quit.
static func odd_ones(r: Rig) -> void:
	if r.ids.size() >= WsServer.MAX_PLAYERS:
		r.go(r.ids[3])
	r.come("late")
	r.room.update(r.now)
	r.say("late", {"type": "join", "name": r.name_of("late"), "ct": r.now})
	r.tick()
	r.host._join("gone", "", "Gone")
	r.host.admit_only = null
	r.host.state = r.host._admit(r.host.state)
	r.host._leave("gone")
	r.tick()
	if r.host.state.depth > 0 and r.ids.size() > 2:
		var s := r.host.state.copy()
		var players: Array[Run.RunPlayer] = []
		for p in s.players:
			var np := p.copy()
			if np.id == "p2":
				np.status = &"leftBehind"
			players.append(np)
		s.players = players
		r.host.state = s

## The prison after the station's floor: the tape is on the deck, and it is started by somebody who did not ride up.
static func film(r: Rig) -> void:
	var host := r.host
	var riders := {}
	var watcher := r.ids[-1]
	for rp in host.state.players:
		# Those the host counts on that floor (Host._station_block): connected, and not left behind.
		var hp: Variant = host._players.get(rp.id)
		if rp.id != watcher and hp != null and hp.connected and rp.status != &"leftBehind":
			riders[rp.id] = rp
	host._station_archive = Review.Archive.new("")
	host._station_archive.bank()
	host._station_home = Review.native_snapshot(SR.make(Station.generate_station(host.seed, 7)), riders, host.state.tuning)
	host._station_home_plan = null
	r.tick(2)
	r.where[watcher] = Move.Body.make(Review.STATION_POSITION.x, Review.STATION_POSITION.z, 0, 0.0)
	r.tick(2)
	host.reactor_screening(watcher, "watch", 0)

# ---------------------------------------------------------------------------------------------
# What a crew does.

const ROLES := 8

static func facing(from: Move.Body, x: float, z: float) -> float:
	return atan2(from.x - x, from.z - z)

## The centre of a cell `steps` steps from `at` (the first there is, `skip` further on), or `at`.
static func near(plan: Floor.FloorPlan, at: Move.Body, steps: int, skip := 0) -> Move.Body:
	var cell := Move.cell_of(plan, at)
	if cell.x < 0 or cell.y < 0 or cell.x >= plan.width or cell.y >= plan.height:
		return at
	var dist := Floor.distances_from(plan, cell)
	var found: Move.Body = at
	for y in plan.height:
		for x in plan.width:
			var pos := Floor.Pos.make(cell.level, x, y)
			if dist[Floor.pos_index(plan, pos)] == steps:
				found = Move.body_at_cell(plan, pos)
				if skip <= 0:
					return found
				skip -= 1
	return found

## Every player's part for the next ticks; `k` counts the changes of parts.
static func parts(r: Rig, k: int) -> void:
	var s := r.host.state
	var rng := RandomNumberGenerator.new()
	rng.seed = k * 7919 + s.depth
	for i in r.ids.size():
		var id := r.ids[i]
		var hp: Variant = r.host._players.get(id)
		if hp == null or hp.body == null:
			continue
		var m := {"mic": i % 3 != 2, "voice": (k * 5 + i) % 16, "pitch": 0.3 * float((k + i) % 3 - 1), "holdDoors": k % 3 == 0}
		var at: Move.Body = null
		if r.host._ward_review != null:
			at = _ward_part(r, id, i, k, m)
		elif s.depth == 0:
			at = _prison_part(r, id, i, k, m)
		else:
			at = _floor_part(r, id, i, k, m)
		if at != null:
			r.where[id] = at
		r.doing[id] = m

static func _floor_part(r: Rig, id: String, i: int, k: int, m: Dictionary) -> Move.Body:
	var s := r.host.state
	var it: Move.Body = s.orderly.body
	if s.station != null:
		it = (s.station as SR.StationFloor).bodies[(i + k) % 4].body
	var at: Move.Body = null
	if s.phase == &"riding" or (s.phase == &"boarding" and r.boarding > 2):
		_answer(r, id, k, m)
		return _in_car(r, i)
	match (i + k) % ROLES:
		0, 1:
			# Looks at it.
			at = near(s.plan, it, 2, i)
			m["seeing"] = true
			m["seeing2"] = true
			if s.station != null and i % 2 == 0:
				m["use"] = true
		2:
			# Runs past it, hopping.
			at = near(s.plan, it, 1, i)
			m["gait"] = "sprint"
			m["hop"] = true
			m["raised"] = false
		3:
			# Hides, or comes out.
			var h: Variant = null
			if s.seek != null:
				h = s.seek.floor.hides[(i * 3 + k) % s.seek.floor.hides.size()]
			elif s.hiding != null and not s.hiding.floor.hides.is_empty():
				h = s.hiding.floor.hides[(i * 3 + k) % s.hiding.floor.hides.size()]
			if h != null:
				at = Run.Seek.hide_front_body(s.plan, h)
				r.press(id, "hides")
				m["peek"] = true
		4:
			# Searches a drawer; on the station's floor, stands at the tape or the fuse.
			if s.station != null:
				var v: Vector3 = s.station.tape if k % 2 == 0 else s.station.fuse
				at = Move.Body.make(v.x, v.z, 0, 0.0)
				m["use"] = true
				m["gait"] = "creep"
			elif s.find != null and not s.find.pieces.is_empty():
				var piece: Variant = s.find.pieces[(i * 5 + k) % s.find.pieces.size()]
				at = near(s.plan, Move.Body.make(piece.x / 100.0, piece.y / 100.0, piece.level, 0.0), 0)
				m["search"] = true
				m["searchFast"] = k % 2 == 0
				m["yaw"] = facing(at, piece.x / 100.0, piece.y / 100.0)
		5:
			# Helps whoever is down, or calls the lift.
			for down_id: String in s.down:
				if down_id != id and not (s.phase == &"away" and k % 2 == 0):
					for p in s.players:
						if p.id == down_id:
							at = p.body
					m["use"] = true
			if at == null:
				at = Move.Body.make(s.car.door_x, s.car.door_z, s.car.level, s.car.floor_y)
				r.press(id, "calls")
		6:
			# Stands at a danger or a puzzle and presses.
			if s.dangers != null and not s.dangers.records.is_empty():
				var rec: Dictionary = s.dangers.records[(i + k) % s.dangers.records.size()]
				at = Move.Body.make(rec["x"], rec["z"], rec["level"], rec["y"])
				_ask(r, id, m, "lock", (k * 3 + i) % 16)
				m["use"] = true
		7:
			# On the landing, or aboard early.
			at = _in_car(r, i) if s.phase == &"boarding" else Run._landing_slot(s.car, i % 8)
	if at != null and not m.has("yaw"):
		m["yaw"] = facing(at, it.x, it.z)
	if not m.has("invOp"):
		_hands(r, id, i, k, m)
	return at

## In the car, on the half that goes down, or on the half that banks.
static func _in_car(r: Rig, i: int) -> Move.Body:
	return Run.car_body(r.host.state.car, 0.8 + 0.5 * float(i / 2), (-0.5 if r.banks else 0.5) - 0.1 * float(i % 2))

## A request of the hands or the pad, another each time.
static func _hands(r: Rig, id: String, i: int, k: int, m: Dictionary) -> void:
	var s := r.host.state
	match (i * 3 + k) % 7:
		0:
			_ask(r, id, m, "throw", 0)
		1:
			_ask(r, id, m, "lamp", 1)
		2:
			_ask(r, id, m, "use", 0)
		3:
			_ask(r, id, m, "drop", 0)
		4:
			if not s.pickups.is_empty():
				var pk: Inventory.Pickup = s.pickups[k % s.pickups.size()]
				_ask(r, id, m, "take", pk.id)
		5:
			r.press(id, "marks")
		6:
			r.press(id, "pickUps")
	m["invSel"] = (k + i) % Inventory.SLOTS

static func _ask(r: Rig, id: String, m: Dictionary, op: String, arg: Variant) -> void:
	r.press(id, "invs")
	m["invOp"] = op
	m["invArg"] = arg

## An answer to the ride's card and to the contract, when there are any.
static func _answer(r: Rig, id: String, k: int, m: Dictionary) -> void:
	var s := r.host.state
	var card := 0
	var paper := 0
	if s.deal != null and s.deal.offer != null:
		card = s.deal.offer.seq
	if s.terminal != null and s.terminal.offer != null:
		paper = s.terminal.offer.seq
	m["deal"] = [card, 1 if k % 5 != 4 else 2, "p1", 1 + k % 2, s.depth if k % 3 == 0 else -1, paper, 1, 1 + k % 3, "p1"]

static func _prison_part(r: Rig, id: String, i: int, k: int, m: Dictionary) -> Move.Body:
	var s := r.host.state
	if r.host._station_archive != null and r.host._station_archive.tickets.has(id):
		return null
	var crew: Array[String] = []
	for p in s.players:
		crew.append(p.id)
	if k % 24 >= 16:
		# To bed, but for the one who sits up.
		m["use"] = k % 2 == 0 or i > 0
		return Run.bunk_body(s.plan, crew, id)
	match (i + k) % 4:
		0, 1:
			var bays: int = s.recreation.bays.size() if s.recreation != null else 0
			if bays == 0:
				return null
			var bay := (i + k) % bays
			var front := Prison.rec_bay_front(bay) + Prison.rec_bay_facing(bay) * 0.5
			if k % 2 == 0:
				_ask(r, id, m, "stake", 1 + 9 * (k % 3))
			else:
				_ask(r, id, m, "act", (k / 2 + i) % 6)
			return Move.Body.make(front.x, front.y, 0, 0.0)
		2:
			var cell := Shop.cabinet_cell(crew, id)
			_ask(r, id, m, "stash" if k % 2 == 0 else "fetch", k % 4)
			return Move.body_at_cell(s.plan, Floor.Pos.make(0, cell.x, cell.y))
	for y in s.plan.height:
		for x in s.plan.width:
			if Prison.station_at(Vector2i(x, y)) == &"shop":
				if k % 3 == 2:
					_ask(r, id, m, "skill", k % 10)
				else:
					_ask(r, id, m, "buy", k % Shop.ITEMS.size())
				return Move.body_at_cell(s.plan, Floor.Pos.make(0, x, y))
	return null

static func _ward_part(r: Rig, id: String, i: int, k: int, m: Dictionary) -> Move.Body:
	var ward := r.host._ward_review
	var at := ward.lift_door() + Vector3(0.0, 0.0, 1.2)
	match (i + k) % 5:
		0:
			if ward.station.is_finite():
				at = ward.station
				r.press(id, "calls")
		1:
			var house := (i + k) % ward.houses.size()
			if not ward.houses[house].hides.is_empty():
				at = ward.hide_feet_at(house, k % ward.houses[house].hides.size())
				r.press(id, "hides")
		2:
			for other: String in ward.webbed:
				if other != id:
					at = ward.web_body(other)
					at.y = ward.hang_points[int(ward.webbed[other].point)].at.y
			m["use"] = true
			m["gait"] = "sprint"
		3:
			at = ward.lift_door() + Vector3(0.0, 0.0, -1.0)
	if not m.has("invOp"):
		_hands(r, id, i, k, m)
	return Move.Body.make(at.x, at.z, 0, at.y)

## What would take a crew many minutes, put there between two ticks: things in their hands, money and training, one of
## them down, a danger in each of its states, their exposure, the lift's floors gone by.
static func stir(r: Rig, k: int) -> void:
	var host := r.host
	if k % 6 == 5:
		record(r, Settings.f(host.state.tuning, &"record.rate", 140.0), 60.0)
	var s := host.state.copy()
	s.bags = s.bags.duplicate()
	s.wallets = s.wallets.duplicate()
	for i in s.players.size():
		var id := s.players[i].id
		if s.inventory:
			var bag := Inventory.bag_of(s.bags, id)
			for j in 2:
				bag = Inventory.add(bag, Inventory.ITEMS[(k * 2 + i + j * 5) % Inventory.ITEMS.size()], 1, Inventory.stack_limit(s.tuning, id)).bag
			s.bags[id] = bag
		var w: Upgrades.UpgradeState = s.wallets[id].copy() if s.wallets.get(id) != null else Upgrades.UpgradeState.make()
		w.credits = maxi(w.credits, 5000)
		var learnt: Array = [["deep_pockets", "steady_gaze"], ["second_wind", "throwing_arm"], ["soft_shoes", "quick_fingers"], ["long_burn", "field_dressing"]][(i + k) % 4]
		w.owned.assign(learnt)
		w.last_id = learnt[0] if k % 2 == 0 else ""
		s.wallets[id] = w
	if s.quota and k >= 6:
		s.floor_earned = float(s.floor_needed)
	if s.split != null:
		s.split = s.split.copy()
		for p in s.players:
			s.split.exposure[p.id] = 1.0
		s.split.next_roll = s.t
	if s.bed != null and s.bed.count_from >= 0.0:
		# The wait for lights out, gone by.
		s.bed = s.bed.copy()
		s.bed.count_from = minf(s.bed.count_from, s.t - 1000.0) if r.abed > 2 else s.bed.count_from
		r.abed += 1
	if s.call != null:
		s.call = s.call.copy()
		s.call.next_at = minf(s.call.next_at, s.t + 0.2)
	r.boarding = r.boarding + 1 if s.phase == &"boarding" else 0
	r.riding = r.riding + 1 if s.phase == &"riding" else 0
	# A ride is cut short once its card is answered; the car's bell soon rings.
	if s.phase != &"riding" or r.riding > 6:
		s.timer = minf(s.timer, 1.0)
	if r.boarding > 3:
		s.bell_left = minf(s.bell_left, 0.5)
		s.hold_left = minf(s.hold_left, 0.5)
	var events: Array[Dictionary] = []
	var up := r.up()
	var ward := host._ward_review
	if s.depth > 0 and ward == null and s.downs and s.seek == null and s.phase in [&"away", &"coming"] and up.size() > 1 and s.down.size() < 2:
		var players: Array[Run.RunPlayer] = s.players.duplicate()
		for i in players.size():
			if players[i].id == up[k % up.size()]:
				Run._go_down(s, players, i, s.t, &"catch", events)
		s.players = players
	elif k % 4 == 3 and up.size() > 2 and s.down.size() > 0:
		# One who was down is out: their tape lies there, for the next to pick up.
		var downed: Dictionary = s.down.duplicate()
		var who: String = downed.keys()[0]
		downed[who] = downed[who].copy()
		downed[who].until = minf(downed[who].until, s.t + 0.1)
		s.down = downed
	if s.day_state != null and k % 6 == 4:
		# A day or two into the night's count.
		s.day_state = s.day_state.copy()
		s.day_state.streak = maxi(s.day_state.streak, 2)
		s.day_state.misses = maxi(s.day_state.misses, 1)
	if s.relocation and s.depth > 0 and s.seek == null and k % 6 == 4:
		s.orderly = s.orderly.copy()
		s.orderly.relocations += 1
	if s.seek != null and not s.seek.players.is_empty():
		s.seek = s.seek.copy()
		s.seek.anger = 1.0
	if s.dangers != null:
		for rec: Dictionary in s.dangers.records:
			var states: Array = Dangers.kind_of(StringName(rec["kind"])).states()
			Dangers.force_state(s, int(rec["id"]), states[(k + int(rec["id"])) % states.size()])
	if s.station != null:
		var sf: SR.StationFloor = s.station
		sf.stirred = true
		sf.hold_left = minf(sf.hold_left, 0.5)
	host.state = s
	if ward != null and up.size() > 0:
		if k % 3 == 1:
			var id := up[k % up.size()]
			var body: Move.Body = host._players[id].body
			ward.web_catch(id, Vector3(body.x, body.y, body.z), s.t, {}, k % 2 == 0)
			if not ward.caught.has(id):
				ward.caught.append(id)
		ward.collection_at = minf(ward.collection_at, s.t + 20.0) if ward.collection_at > 0.0 else ward.collection_at

## `seconds` of recording at `rate`, closed as the rules close and book a reading: on everybody's tape, and (one of
## them) in what the floor and the day have earned. Returns the money.
static func record(r: Rig, rate: float, seconds: float) -> float:
	var s := r.host.state.copy()
	var value := rate * seconds * Run.pay_multiplier(s)
	if value <= 0.0 or s.crew.members.is_empty() or s.depth < 1:
		return 0.0
	s.crew = s.crew.copy()
	for i in s.crew.members.size():
		var m := s.crew.members[i].copy()
		var got := TapeLib.Reading.new()
		got.id = "reading-long-%d-%d" % [i, r.rev]
		got.player_id = m.id
		got.entity_id = s.entity_id
		got.trait_name = &"stillness"
		got.value = value
		got.duration = seconds
		got.peak_rate = rate
		got.closed_at = s.t
		m.tape = TapeLib.add_reading(m.tape, got)
		s.crew.members[i] = m
	s.floor_earned += value
	s.day_earned += value
	r.host.state = s
	return value

# ---------------------------------------------------------------------------------------------
# Sent against arrived.

## What a run of this test has seen: every field's path, and whether it ever held anything; and what went wrong, once each.
class Tally:
	var t: T
	var seen := {}
	var held := {}
	var words := {}
	var wrong := {}
	var looks := 0
	var most_need := 0
	var most_rate := 0.0
	var most_pot := 0
	var names := {}
	var events := {}

	func fault(key: String, message: String) -> void:
		if not wrong.has(key):
			t.check(false, message)
		wrong[key] = int(wrong.get(key, 0)) + 1

## Fields whose values are words out of a fixed list: which of them were ever sent is worth knowing.
const WORDS: Array[String] = ["phase", "orderly.anim", "orderly.mode", "players[].status", "players[].gait", "crew[].needle", "seek.players[].phase",
	"seek.players[].status", "downs.down[].by", "find.opened[].what", "ward.phase", "ward.encounter", "reactor.lift", "dangers.r[].kind"]
## Those the reader keeps a list of: every word on it is to be sent once.
const LISTS := {"phase": Protocol.PHASES, "orderly.anim": Protocol.ANIMS, "orderly.mode": Protocol.MODES, "players[].status": Protocol.STATUSES,
	"players[].gait": Protocol.GAITS, "crew[].needle": Protocol.NEEDLES, "seek.players[].phase": Protocol.SEEK_PHASES,
	"seek.players[].status": Protocol.SEEK_STATUSES, "downs.down[].by": Protocol.DOWN_BY, "ward.phase": WardWire.LIFT_PHASES,
	"ward.encounter": WardWire.RIGGER_PHASES}

static func _nothing(v: Variant) -> bool:
	return v == null or ((v is Array or v is Dictionary) and v.is_empty()) or ((v is String or v is StringName) and str(v) == "") \
		or (v is bool and not v) or ((v is int or v is float) and float(v) == 0.0)

## Every difference between what was sent and what arrived, into `out` as lines; every field's path into the tally.
static func compare(sent: Variant, got: Variant, path: String, out: PackedStringArray, y: Tally) -> void:
	y.seen[path] = true
	if not _nothing(sent):
		y.held[path] = true
	if WORDS.has(path):
		if not y.words.has(path):
			y.words[path] = {}
		y.words[path][str(sent)] = true
	if sent is Move.Body:
		if not got is Move.Body:
			out.append("%s: a place was sent, %s arrived" % [path, got])
		elif sent.level != got.level or absf(sent.x - got.x) > NEAR or absf(sent.y - got.y) > NEAR or absf(sent.z - got.z) > NEAR:
			out.append("%s: sent (%s, %s, %s), arrived (%s, %s, %s)" % [path, sent.x, sent.y, sent.z, got.x, got.y, got.z])
		return
	if sent is Vector3:
		sent = [sent.x, sent.y, sent.z]
	if got is Vector3:
		got = [got.x, got.y, got.z]
	if sent is Dictionary:
		if not got is Dictionary:
			out.append("%s: a block was sent, %s arrived" % [path, got])
			return
		for key: Variant in sent:
			var sub: String = "{who}" if y.names.has(str(key)) else str(key)
			var deeper := sub if path == "" else path + "." + sub
			if LEFT_OUT.has(deeper):
				continue
			if not got.has(key) and not got.has(str(key)):
				y.seen[deeper] = true
				out.append("%s: sent (%s), did not arrive" % [deeper, str(sent[key]).left(60)])
				continue
			compare(sent[key], got[key] if got.has(key) else got[str(key)], deeper, out, y)
		for key: Variant in got:
			if not sent.has(key) and not sent.has(str(key)):
				out.append("%s.%s: arrived (%s), was not sent" % [path, key, str(got[key]).left(60)])
		return
	if typeof(sent) >= TYPE_ARRAY:
		if typeof(got) < TYPE_ARRAY or sent.size() != got.size():
			out.append("%s: %d rows sent, %s arrived" % [path, sent.size(), str(got.size()) if typeof(got) >= TYPE_ARRAY else str(got)])
			return
		for i: int in sent.size():
			compare(sent[i], got[i], path + "[]", out, y)
		return
	if sent is String or sent is StringName:
		if not (got is String or got is StringName) or str(sent) != str(got):
			out.append("%s: sent '%s', arrived '%s'" % [path, sent, got])
		return
	if sent is bool or sent == null:
		if typeof(sent) != typeof(got) or sent != got:
			out.append("%s: sent %s, arrived %s" % [path, sent, got])
		return
	var close: bool = (got is int or got is float) and (float(got) == float(sent) if sent is int else absf(float(got) - float(sent)) <= NEAR)
	if not close:
		out.append("%s: sent %s, arrived %s" % [path, sent, got])

static func _message(r: Rig, id: String, world: Dictionary) -> String:
	return Protocol.encode({"type": "welcome", "you": id, "seed": r.host.seed, "playing": true, "evFrom": 1, "world": world})

const EVERY_MESSAGE: Array[String] = ["tick", "ht", "phase", "depth", "timer", "floorsAway", "bellLeft", "holdLeft", "held", "blink", "orderly", "players", "crew",
	"floor", "summary"]

## The blocks a message is refused for: those that make the part every message has unreadable when they are put with it.
static func _culprit(r: Rig, id: String, world: Dictionary) -> String:
	var bare := {}
	for key in EVERY_MESSAGE:
		bare[key] = world[key]
	if Protocol.decode(_message(r, id, bare)) == null:
		return "the part every message has"
	var bad := PackedStringArray()
	for key: String in world:
		if EVERY_MESSAGE.has(key):
			continue
		var one := bare.duplicate()
		one[key] = world[key]
		if Protocol.decode(_message(r, id, one)) == null:
			bad.append("%s = %s" % [key, str(world[key]).left(500)])
	return "; ".join(bad) if not bad.is_empty() else "no block alone"

## The host's world as player `id` would get it now, through the wire and back.
static func look(y: Tally, r: Rig, id: String, what: String, shared: Variant = null) -> void:
	var hp: Variant = r.host._players.get(id)
	if hp == null or hp.left:
		return
	y.looks += 1
	for p in r.host.state.players:
		y.names[p.id] = true
	var world := r.host._world_for(shared if shared != null else r.host.world(true), hp)
	for c: Dictionary in world["crew"]:
		y.most_rate = maxf(y.most_rate, float(c["rate"]))
	var tag := "%s (now on floor %d, %s), %s" % [r.tag, world["depth"], world["phase"], what]
	var m: Variant = Protocol.decode(_message(r, id, world))
	if m == null:
		var why := _culprit(r, id, world)
		y.fault("lost " + why.get_slice(" ", 0) + what.get_slice("=", 0), "%s: no screen can read the message, every one stands still. %s" % [tag, why])
		return
	var diffs := PackedStringArray()
	compare(world, m["world"], "", diffs, y)
	for d in diffs:
		y.fault(d.get_slice(":", 0), "%s: %s" % [tag, d])
	for key: String in ["watch", "watch2"]:
		if not world.has(key):
			continue
		var need := int(world[key]["need"])
		y.most_need = maxi(y.most_need, need)
		var arrived: Variant = m["world"].get(key)
		var asked := int(arrived["need"]) if arrived != null else 0
		for lit in need + 1:
			var marks: Dictionary = Hud.eye_marks({"need": asked, "lit": lit})
			if int(marks["need"]) != need or bool(marks["all"]) != (lit >= need):
				y.fault("marks %d of %d" % [lit, need], "%s: %d must look; with %d looking a screen draws %s marks, joined up: %s" % [tag, need, lit, marks["need"], marks["all"]])

## The last message the room really sent `id` (their tank, their place and the events with it).
static func look_sent(y: Tally, r: Rig, id: String, what: String) -> void:
	if r.ws.last.has(id) and Protocol.decode(r.ws.last[id]) == null:
		y.fault("sent", "%s, %s: what the room sent %s does not read" % [r.tag, what, id])

static func look_all(y: Tally, r: Rig, what: String) -> void:
	var shared := r.host.world(true)
	for id in r.ids:
		look(y, r, id, what, shared)
		look_sent(y, r, id, what)

## The crew does things for `rounds` changes of parts, looked at every few ticks.
static func busy(y: Tally, r: Rig, rounds: int, what: String) -> void:
	y.most_rate = 0.0
	for k in rounds:
		if not r.room.running():
			return
		stir(r, k)
		parts(r, k)
		for n in 5:
			r.tick(2)
			if not r.room.running():
				return
			look(y, r, r.ids[(k + n) % r.ids.size()], what)
		look_sent(y, r, r.ids[k % r.ids.size()], what)
	for e in r.host.event_log:
		y.events[str(e.e["type"])] = int(y.events.get(str(e.e["type"]), 0)) + 1
	if r.room.running() and record(r, y.most_rate, 600.0) > 0.0:
		look_all(y, r, what + ", ten minutes recorded")

# ---------------------------------------------------------------------------------------------
# What a crew reaches late, or seldom: each state made by the rules' own functions where one can be called by itself, else
# set as the line named beside it sets it. Looked at at once, with no tick between, and the run put back as it was.

## A state no run of this test gets to by itself, read as the screens read it by player `id` (or the next in turn).
static func posed(y: Tally, r: Rig, s: Run.RunState, what: String, id := "") -> void:
	var keep := r.host.state
	r.host.state = s
	r.turn += 1
	look(y, r, id if id != "" else r.ids[r.turn % r.ids.size()], what)
	r.host.state = keep

static func late(y: Tally, r: Rig, what: String) -> void:
	if not r.room.running():
		return
	var s := r.host.state
	if s.orientation:
		return _late_practice(y, r, what)
	if s.depth == 0:
		_late_home(y, r, what)
	elif r.host._ward_review != null:
		_late_ward(y, r, what)
	elif s.station != null:
		_late_station(y, r, what)
	else:
		_late_floor(y, r, what)
	if s.seek != null:
		_late_playroom(y, r, what)
	if s.depth > 0:
		_late_ride(y, r, what)
		_late_stand(y, r, what)
		_late_day(y, r, what)

## The practice floor: a crew walks its corridor past the two props (sim/orientation.gd trigger_standees).
static func _late_practice(y: Tally, r: Rig, what: String) -> void:
	for spot: Vector2 in Orientation.STANDEE_BAYS:
		for id in r.up():
			r.where[id] = Move.Body.make((Orientation.CENTRE + 0.5) * Orientation.CELL, spot.y, 0, 0.0)
		r.tick(4)
		look_all(y, r, what + ", at a prop")

## The prison: the film run to its end by everybody, and the days a crew can come home from.
static func _late_home(y: Tally, r: Rig, what: String) -> void:
	var tape := r.host._station_archive
	if tape != null:
		var kept := tape.tickets.duplicate(true)
		for id in r.ids:
			tape.action(id, "watch", 0, r.host.state.t)
		posed(y, r, r.host.state, what + ", everybody at the film")
		for id: String in tape.tickets.keys():
			tape.action(id, "end", int(tape.tickets[id].ticket), r.host.state.t + tape.FILM_SECONDS)
		posed(y, r, r.host.state, what + ", the film seen")
		tape.tickets = kept
		posed(y, r, r.host.state, what + ", the film again")
	_late_day(y, r, what)

## A day settled (sim/run.gd _settle_day): with nothing earned, one credit short, met and wiped, on the first miss and on
## the one that ends the game.
static func _late_day(y: Tally, r: Rig, what: String) -> void:
	if not r.host.state.days:
		return
	var quota := int(r.host.world(true)["day"]["quota"])
	for miss: int in [0, 2]:
		for earned: int in [0, maxi(0, quota - 1), quota]:
			for wiped: bool in [false, true]:
				var s := r.host.state.copy()
				s.day_state = s.day_state.copy()
				s.day_state.misses = miss
				s.day_earned = float(earned)
				s.wallets = s.wallets.duplicate()
				for id in r.ids:
					# Something to lose (sim/upgrades.gd buy).
					s.wallets[id] = Upgrades.UpgradeState.make(5000)
					s.wallets[id].owned.assign(["deep_pockets", "steady_gaze"])
				var events: Array[Dictionary] = []
				Run._settle_day(s, s.t, 0 if wiped else earned, events, wiped)
				posed(y, r, s, "%s, a day of %d of %d, missed before: %d, wiped: %s" % [what, earned, quota, miss, wiped])

	if r.host.state.depth < 1:
		return
	# The ride up with its film, and the votes to skip it (sim/run.gd _ride_up, with_reel_votes); the crew's last tally (_summarize).
	var base := r.host.state
	r.host.state = base.copy()
	record(r, Instr.RATE_NEAR, 600.0)
	var full := r.host.state
	r.host.state = base
	for day in range(1, 6):
		var s := full.copy()
		s.day_state = s.day_state.copy()
		s.day_state.day = day
		var players := s.players.duplicate()
		var some: Array[String] = [r.ids[0]]
		var none: Array[String] = []
		var tapes: Array[TapeLib.Tape] = []
		for m in s.crew.members:
			tapes.append(m.tape)
		Run._ride_up(s, players, r.ids, true)
		s.players = players
		s.summary = Run._summarize(s, tapes, day % 2 == 0)
		posed(y, r, s, "%s, up on day %d" % [what, day])
		posed(y, r, Run.with_reel_votes(s, r.ids, none), "%s, up on day %d, nobody skips" % [what, day])
		posed(y, r, Run.with_reel_votes(s, r.ids, some), "%s, up on day %d, one skips" % [what, day])
		posed(y, r, Run.with_reel_votes(s, r.ids, r.ids), "%s, up on day %d, all skip" % [what, day])

## The last one on their feet, and everybody caught (sim/last_stand.gd after_tick, as sim/run.gd _step_last_stand calls it).
static func _late_stand(y: Tally, r: Rig, what: String) -> void:
	var s := r.host.state.copy()
	if not s.last_stand:
		return
	var floor := "%d:%d" % [s.day_index, s.depth]
	for resident: String in ["orderly", "temp", "minder", "groundskeeper", "four", "rigger"]:
		for n: int in [1, 2]:
			var who := r.ids[r.turn % r.ids.size()]
			var alone: Array[String] = [who]
			var none: Array[String] = []
			var events: Array[Dictionary] = []
			var st: Run.LastStand.State = Run.LastStand.after_tick(s.stand, alone, r.ids.size(), true, s.t, floor, s.depth, s.day_index, resident, s.tuning, events)
			s.stand = st
			posed(y, r, s, "%s, the last on their feet" % what)
			events = [{"type": "caught", "playerId": who, "n": n}, {"type": "wiped"}]
			s.stand = Run.LastStand.after_tick(st, none, r.ids.size(), true, s.t, floor, s.depth, s.day_index, resident, s.tuning, events)
			posed(y, r, s, "%s, the last caught by the %s" % [what, resident])

## Any floor with streets: the dark before the car, tapes picked up, a second one that moved, a danger's hold on everybody,
## false sights.
static func _late_floor(y: Tally, r: Rig, what: String) -> void:
	var base := r.host.state
	var ids: Array[String] = []
	for p in base.players:
		if r.ids.has(p.id) and p.body != null:
			ids.append(p.id)
	if base.seek == null:
		for index: int in [0, 1, 4]:
			# The car called (sim/run.gd _step_lift, "called").
			var s := base.copy()
			var c := Run.CallState.new()
			c.index = index
			c.at = s.t
			c.plan = Run.call_plan(s.seed, index, s.last_floors, s.depth, s.long_dark, s.tuning)
			c.floors_away = c.plan.floors
			c.next_at = s.t + c.plan.delay + c.plan.floor_time
			s.call = c
			s.phase = &"coming"
			for n in c.plan.darks.size():
				s.blink = Run._blink_of(c, n)
				posed(y, r, s, "%s, dark %d of call %d" % [what, n, index])
				# As it starts (sim/run.gd _step_blink).
				s.blink.announced = true
				s.blink.ends_at = s.blink.at + s.blink.len
				posed(y, r, s, "%s, dark %d of call %d begun" % [what, n, index])
	# Everybody's tape on the floor (sim/instrument.gd step_crew, a fall) and picked up by one (pick_up_tape).
	r.host.state = base.copy()
	record(r, Instr.RATE_NEAR, 60.0)
	var with_tapes := r.host.state
	r.host.state = base
	with_tapes.crew = with_tapes.crew.copy()
	var picker: Instr.CrewMember = null
	for i in with_tapes.crew.members.size():
		var m := with_tapes.crew.members[i].copy()
		with_tapes.crew.members[i] = m
		if picker == null and m.body != null and m.active:
			picker = m
	if picker != null:
		for m in with_tapes.crew.members:
			with_tapes.crew.floor.append(Instr.FloorTape.make(m.tape, picker.body))
			m.tape = TapeLib.empty_tape("tape-%d" % with_tapes.crew.next_tape, m.id)
			with_tapes.crew.next_tape += 1
		posed(y, r, with_tapes, what + ", everybody's tape on the floor")
		for f: Instr.FloorTape in with_tapes.crew.floor.duplicate():
			var got := Instr.pick_up_tape(with_tapes.crew, picker.id, f.tape.id)
			y.t.check(got.ok, "%s: %s picks up a tape (%s)" % [r.tag, picker.id, got.reason])
			with_tapes.crew = got.crew
		posed(y, r, with_tapes, what + ", every tape in one hand")
	_late_downs(y, r, what, &"danger")
	# The doors held open (sim/run.gd, "boarding").
	var held := base.copy()
	held.phase = &"boarding"
	held.held = true
	posed(y, r, held, what + ", the doors held")
	if base.annex != null:
		# A second annex of a run: the notes of the first count on (sim/run.gd AnnexFloor.start).
		var s := base.copy()
		s.annex = s.annex.copy()
		s.annex.notes_from = 40
		posed(y, r, s, what + ", notes from an earlier annex")
	if base.seek == null and base.plan.place == &"clinic":
		# sim/entity.gd: walking through a doorway, and over somebody who is down.
		for pose: Array in [[&"hunting", &"duck"], [&"bending", &"bend"]]:
			var s := base.copy()
			s.orderly = s.orderly.copy()
			s.orderly.mode = pose[0]
			s.orderly.anim = pose[1]
			posed(y, r, s, "%s, the Orderly: %s" % [what, pose])
	if base.plan.place == &"arboretum":
		# sim/hearing.gd, after a catch from a lean.
		var s := base.copy()
		s.orderly = s.orderly.copy()
		s.orderly.mode = &"beat"
		s.orderly.anim = &"lean"
		posed(y, r, s, what + ", after a catch")
	if base.orderly2 != null:
		# sim/entity.gd relocated().
		var s := base.copy()
		s.orderly2 = s.orderly2.copy()
		s.orderly2.relocations += 1
		posed(y, r, s, what + ", the second has moved")
	if base.dangers != null and not base.dangers.records.is_empty() and base.seek == null:
		var rec: Dictionary = base.dangers.records[0]
		for style: StringName in [&"hang", &"ledge"]:
			# sim/dangers.gd _do "pin", and "prompt" (sim/dangers/grabber.gd, snare.gd).
			var s := base.copy()
			s.dangers = s.dangers.copy()
			s.dangers.pins = {}
			s.dangers.prompts = []
			for id in ids:
				var at: Move.Body = s.players[_player_index(s, id)].body
				s.dangers.pins[id] = {"style": style, "at": at, "stand": at, "fall": at, "rec": int(rec["id"])}
				s.dangers.prompts.append([int(rec["id"]), "KICK: HOLD F" if style == &"hang" else "KICKING", -1.0])
			posed(y, r, s, "%s, everybody pinned (%s)" % [what, style])
		for op: StringName in [&"hold", &"stumble"]:
			# sim/dangers.gd _do "hold", "stumble" and "blind": two rows a player, the longest a danger may.
			var s := base.copy()
			s.dangers = s.dangers.copy()
			s.dangers.fx = {}
			var until := s.t + Settings.f(s.tuning, &"danger.hold_max", Dangers.HOLD_MAX)
			for id in ids:
				s.dangers.fx[id + "|move"] = {"kind": op, "until": until, "body": s.players[_player_index(s, id)].body}
				s.dangers.fx[id + "|blind"] = {"kind": &"blind", "until": until, "body": null}
			posed(y, r, s, "%s, everybody held and blind (%s)" % [what, op])
	if base.split != null and Split.sight_floor(base):
		for kind: StringName in Split.KINDS:
			# sim/split.gd _roll and place: a sight for each of the crew; the face is a crewmate's.
			var s := base.copy()
			s.split = s.split.copy()
			s.split.sights = [] as Array[Dictionary]
			for i in ids.size():
				var mate := ids[(i + 1) % ids.size()]
				if kind == &"face" and mate == ids[i]:
					continue
				var at: Move.Body = s.players[_player_index(s, mate)].body
				s.split.seq += 1
				s.split.sights.append({"x": at.x, "y": at.y, "z": at.z, "level": at.level, "yaw": PI if i % 2 == 0 else -PI, "who": mate if kind == &"face" else "",
					"id": s.split.seq, "for": ids[i], "kind": String(kind), "from": s.t, "until": s.t + Settings.f(s.tuning, &"split.lasts", Split.LASTS),
					"gone": s.t if i % 2 == 1 else -1.0})
			for id in ids:
				posed(y, r, s, "%s, a false %s" % [what, kind], id)

## Everybody down by `by` (sim/run.gd _go_down, as sim/dangers.gd, sim/run.gd's Playroom and its Ward call it), and everybody
## caught (sim/run.gd _crew_tick and step_ward).
static func _late_downs(y: Tally, r: Rig, what: String, by: StringName) -> void:
	var events: Array[Dictionary] = []
	for down: bool in [true, false]:
		var s := r.host.state.copy()
		var players := s.players.duplicate()
		s.players = players
		for i in players.size():
			if players[i].body == null:
				continue
			if down:
				Run._go_down(s, players, i, s.t, by, events)
			else:
				players[i] = players[i].copy()
				players[i].status = &"caught"
		posed(y, r, s, "%s, everybody %s" % [what, ("down by " + by) if down else "caught"])

static func _player_index(s: Run.RunState, id: String) -> int:
	for i in s.players.size():
		if s.players[i].id == id:
			return i
	return -1

## The Playroom, by its own steps (sim/seek.gd): the eye on everybody, some found and seated, the table being freed, the last
## count, and the end of it.
static func _late_playroom(y: Tally, r: Rig, what: String) -> void:
	var s := r.host.state.copy()
	var events: Array[Dictionary] = []
	var ss: Seek.SeekState = s.seek.copy()
	s.seek = ss
	var players: Array[Seek.SeekPlayer] = []
	for p in ss.players:
		players.append(p.copy())
	ss.players = players
	ss.minder = ss.minder.copy()
	Seek._live = s.tuning
	Seek._start_count(ss, s.t, players[0].id, &"", false, events)
	posed(y, r, s, what + ", a count")
	# Its own steps between two of its turns (sim/seek.gd _minder_step and what it calls), as they are set together there.
	for pose: Array in [[&"wander", &"stand"], [&"wander", &"straighten"], [&"search", &"sweep"], [&"search", &"look"], [&"search", &"slump"],
			[&"run", &"run"], [&"catch", &"catch"], [&"search", &"prowl"], [&"look", &"look"], [&"sweep", &"sweep"], [&"slump", &"slump"],
			[&"grab", &"catch"], [&"drag", &"walk"]]:
		# The screens are told of it as of any resident (sim/run.gd _step_seek).
		var minding := s.copy()
		minding.orderly = s.orderly.copy()
		minding.orderly.mode = pose[0]
		minding.orderly.anim = pose[1]
		posed(y, r, minding, "%s, the Minder: %s" % [what, pose])
	_late_downs(y, r, what, &"health")
	for i in players.size():
		# Step 6: all but found by the eye, or in the gap of a hide they peek from (step 3).
		var p := players[i]
		p.sight = Seek.FOUND_TIME
		p.gap = Seek.FOUND_TIME
		p.hide = ss.floor.hides[ss.floor.hides.size() - 1 if i % 2 == 0 else 0].id
		p.phase = &"inside"
		p.peeking = true
	posed(y, r, s, what + ", everybody peeks and is seen")
	for i in players.size():
		if i > 0 or players.size() == 1:
			Seek._found(ss, players[i], &"gap", s.t, events)
	posed(y, r, s, what + ", found")
	for p in players:
		if p.status == &"found":
			Seek._take(ss, p, s.t, events)
	posed(y, r, s, what + ", seated")
	if players.size() > 1 and ss.party:
		# _fetch_step: the one still up holds F at the table.
		players[0].phase = &"out"
		players[0].hide = -1
		players[0].peeking = false
		ss.fetch_by = players[0].id
		ss.fetch_from = s.t - DT
		ss.fetch_len = Seek.fetch_time(s.tuning)
		posed(y, r, s, what + ", the table being freed")
	Seek._end_count(ss, s.t, events)
	posed(y, r, s, what + ", the count over")
	# Called during a count: the last one waits (LAST_AFTER), then runs, then all is done.
	ss.called = true
	ss.last_at = s.t + Seek.LAST_AFTER
	posed(y, r, s, what + ", the last count to come")
	ss.last_at = null
	Seek._start_count(ss, s.t, players[0].id, &"call", true, events)
	posed(y, r, s, what + ", the last count")
	players[0].status = &"down"
	players[0].health = 0.0
	posed(y, r, s, what + ", worn out")
	Seek._end_count(ss, s.t, events)
	posed(y, r, s, what + ", the last count over")

## The Ward: the Rigger after everybody in turn (sim/ward/roam.gd start_chase and step), home again; the bridge; the car gone.
static func _late_ward(y: Tally, r: Rig, what: String) -> void:
	var ward := r.host._ward_review
	var s := r.host.state
	var roam: Variant = ward.roam
	if not y.t.check(roam != null, "%s: the Rigger crawls" % r.tag):
		return
	# The house and the Rigger are not copied by the rules as the other floors are: put back by hand at the end.
	var ward_was := _kept(ward)
	var roam_was := _kept(roam)
	ward.caught = [] as Array[String]
	ward._queued_house = -1
	# sim/ward/state.gd: the car at the door for the last time.
	ward.phase = &"boarding"
	posed(y, r, s, what + ", the car waits")
	ward.phase = &"away"
	var now := s.t
	var events: Array[Dictionary] = []
	# On a walkway: in a house he would hunt them as a house is hunted.
	var out := Vector3.INF
	for k: int in roam.g.pos.size():
		if roam.g.bridge_of[k] >= 0 and roam.house_holding(roam.g.pos[k]) < 0:
			out = roam.g.pos[k]
			break
	if not y.t.check(out.is_finite(), "%s: there is a place out of doors" % r.tag):
		return
	var crew := {}
	var speeds := {}
	for id in r.ids:
		crew[id] = {"position": out, "active": true, "aboard": false}
		speeds[id] = 4.0
	for id in r.ids:
		roam.start_chase(id, now, events)
		posed(y, r, s, "%s, the Rigger after %s" % [what, id])
		if roam.near:
			# AV7C: he has to come within reach first, a tick at a time.
			var by := now + 90.0
			while ward.encounter == &"chasing" and now < by:
				now += DT
				roam.step(now, DT, crew, speeds, events)
		else:
			now += roam._f(&"rigger.chase_time", roam.CHASE_TIME) + DT
			roam.step(now, DT, crew, speeds, events)
		y.t.check(ward.encounter == &"rearing", "%s: the Rigger rears (%s)" % [r.tag, ward.encounter])
		posed(y, r, s, "%s, the Rigger rears" % what)
		now += roam._f(&"rigger.reach_pause", roam.REACH_PAUSE) + DT
		roam.step(now, DT, crew, speeds, events)
		y.t.check(ward.caught.has(id), "%s: the Rigger takes %s" % [r.tag, id])
		posed(y, r, s, "%s, the Rigger has %s" % [what, id])
	now += roam._f(&"rigger.linger", roam.LINGER) + DT
	roam.step(now, DT, crew, speeds, events)
	posed(y, r, s, "%s, the Rigger goes home" % what)
	for k in 6:
		now += 1.0
		roam.step(now, 1.0, crew, speeds, events)
		posed(y, r, s, "%s, the Rigger on his way" % what)
	for button: Dictionary in ward.switches:
		ward._use_near(button.position, now, {}, events)
		posed(y, r, s, "%s, the bridge worked" % what)
	# Every inner door shut (sim/ward/state.gd use_inner_door).
	var leaves := []
	for h in ward.houses:
		leaves.append(h.inner_open.duplicate())
		h.inner_open.fill(0)
	posed(y, r, s, "%s, every door shut" % what)
	for k in leaves.size():
		ward.houses[k].inner_open = leaves[k]
	_late_downs(y, r, what, &"fall")
	# The car has left (net/host.gd _after_ward_lift).
	ward.phase = &"departed"
	for one: bool in [false, true]:
		for i in r.ids.size():
			if one == (i % 2 == 0):
				ward.boarded.append(r.ids[i])
			else:
				ward.left_behind.append(r.ids[i])
		posed(y, r, s, "%s, the car gone" % what)
		ward.boarded.clear()
		ward.left_behind.clear()
	_put_back(ward, ward_was)
	_put_back(roam, roam_was)

## Everything an object holds, and back again.
static func _kept(o: Object) -> Dictionary:
	var out := {}
	for p: Dictionary in o.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = o.get(p["name"])
			out[p["name"]] = v.duplicate(true) if v is Array or v is Dictionary else v
	return out

static func _put_back(o: Object, was: Dictionary) -> void:
	for name: String in was:
		o.set(name, was[name])

## The Reactor by its own step (sim/station_floor.gd step, board): the cut, the fuse, the mains, the tape, the lift.
static func _late_station(y: Tally, r: Rig, what: String) -> void:
	var s := r.host.state.copy()
	var sf: SR.StationFloor = s.station.copy()
	s.station = sf
	var events: Array[Dictionary] = []
	var id := r.ids[0]
	var t := s.t
	var act := func(at: Vector3, said: String) -> void:
		for use: bool in [false, true]:
			t += DT
			var one: Array[SR.Crew] = []
			for k in r.ids:
				one.append(SR.Crew.make(k, Move.Body.make(at.x, at.z, 0, 0.0), &"ok", &"creep", use and k == id, true))
			SR.step(sf, one, t, DT, s.tuning, events)
		posed(y, r, s, "%s, %s" % [what, said])
	sf.hold_left = 0.0
	act.call(sf.cabinet, "the power cut")
	act.call(sf.fuse, "the fuse in hand")
	y.t.check(sf.holder == id, "%s: the fuse is taken" % r.tag)
	act.call(sf.cabinet, "the fuse fitted")
	y.t.check(sf.fuse_uses == 1, "%s: the fuse is fitted" % r.tag)
	if sf.cassette_holder == "" and not sf.collected:
		act.call(sf.tape, "the tape in hand")
	for clip: String in ["still", "zombie_crawl", "zombie_walk", "zombie_run"]:
		# Each of the four's clips at its start and its end (step: fmod by the clip), a long time after the cut.
		for ends: float in [0.0, (SR.CRAWL_CLIP if clip == "zombie_crawl" else SR.RUN_CLIP) - 0.001]:
			sf.awake = 0.0 if ends == 0.0 else 4.0 * 3600.0
			for b in sf.bodies:
				b.phase = clip
				b.clock = ends
				b.yaw = PI if ends == 0.0 else -PI
			posed(y, r, s, "%s, the four: %s" % [what, clip])
	SR.board(sf, r.ids, t, events)
	y.t.check(sf.returned, "%s: the lift goes up" % r.tag)
	var tape: Variant = r.host._station_archive
	if tape != null:
		var had: bool = tape.recovered
		if sf.extracted:
			tape.bank()
		posed(y, r, s, "%s, up with the tape" % what)
		tape.recovered = had
	posed(y, r, s, "%s, up" % what)

## The ride down with its card and its contract, decided every way they can be, by their own rules (sim/deal.gd,
## sim/contract.gd): everything they print, with nothing on the tapes and with the most.
static func _late_ride(y: Tally, r: Rig, what: String) -> void:
	var base := r.host.state
	if base.deal == null or not Deal.deals_on(base.depth):
		return
	var t := base.t
	var ids := r.ids
	var to := Places.next_depth(base.depth, base.deck, base.clinic_once)
	var place := Places.place_at(base.seed, to, base.deck)
	var flares := {}
	for i in ids.size():
		flares[ids[i]] = i
	var cards := {}
	for day in range(1, 60):
		var s := base.copy()
		var events: Array[Dictionary] = []
		var d := Deal.open(Deal.DealState.new(), s.tuning, s.seed, day, s.depth, s.deck, t, Deal.ride_time(s.tuning), 3.0, s.clinic_once)
		if d.offer == null:
			continue
		var took := day % 5 != 4
		var said := {}
		for i in ids.size():
			said[ids[i]] = [d.offer.seq, Deal.TAKE if took else Deal.PASS, ids[(i + day) % ids.size()], 1 + day % 2, 0]
		var some := {ids[0]: said[ids[0]]}
		var open := Deal.answer(d, s.tuning, s.seed, s.deck, ids, some, flares, t, events, s.clinic_once)
		var done := Deal.answer(open, s.tuning, s.seed, s.deck, ids, said, flares, t + 4.0, events, s.clinic_once)
		var key := "%s %s %s %s" % [d.offer.card, done.offer.state, done.offer.outcome, done.offer.dbl_card]
		if cards.has(key):
			continue
		cards[key] = true
		var twice := Deal.answer(done, s.tuning, s.seed, s.deck, ids, said, flares, t + 5.0, events, s.clinic_once)
		var there := Deal.arrive(twice, to, day, t + 9.0, events)
		var used := Deal.use_second(there, ids[-1], to, day, t + 10.0, events)
		s.phase = &"riding"
		for step: Deal.DealState in [d, open, done, twice, there, used]:
			s.deal = step
			posed(y, r, s, "%s, the card %s" % [what, key])
	if base.terminal == null or not Contract.PLACES.has(place):
		return
	var rich := base.copy()
	var keep := r.host.state
	r.host.state = rich
	record(r, maxf(y.most_rate, Instr.RATE_NEAR), 600.0)
	rich = r.host.state
	r.host.state = keep
	var most := Run.terminal_pot(rich)
	y.most_pot = maxi(y.most_pot, most)
	for kind: StringName in Contract.KINDS:
		if not Contract.prints_on(kind, place):
			continue
		var entry := Contract.record_key(place, kind, ids.size(), to)
		for pot: int in [_least_pot(base, kind, place, ids.size(), to), most]:
			if pot < 1:
				continue
			for judged: Array in [[0, 0], [9999, 9999], [0, 9999]]:
				_contract(y, r, rich if pot == most else base, "%s, the contract %s for %d (%d of %d)" % [what, kind, pot, judged[0], judged[1]],
					{entry: judged}, kind, place, pot, to)

## The fewest credits on the tapes that a contract of `kind` can be offered on (sim/run.gd _terminal_ride).
static func _least_pot(s: Run.RunState, kind: StringName, place: StringName, n: int, to: int) -> int:
	for pot in range(1, 400):
		if Contract.with_room(Contract.preview(s.tuning, {}, kind, place, pot, n, to), Contract.room_of(s.tuning, pot, 0)) != null:
			return pot
	return 0

static func _contract(y: Tally, r: Rig, base: Run.RunState, what: String, kept: Dictionary, kind: StringName, place: StringName, pot: int, to: int) -> void:
	var s := base.copy()
	var ids := r.ids
	var events: Array[Dictionary] = []
	var offer := Contract.with_room(Contract.preview(s.tuning, kept, kind, place, pot, ids.size(), to), Contract.room_of(s.tuning, pot, 0))
	if offer == null:
		return
	var times := Contract.halt_times(s.tuning, 0.0, Contract.read_time(s.tuning, offer))
	var st := Contract.open(Contract.make(kept), offer, s.day_index, s.depth, s.t, times)
	s.phase = &"riding"
	var show := func(now: Contract.TerminalState, said: String) -> void:
		s.terminal = now
		posed(y, r, s, "%s, %s" % [what, said])
	show.call(st, "offered")
	var some := {ids[0]: [0, 0, "", 0, 0, st.offer.seq, Contract.PASS, 0, ""]}
	show.call(Contract.answer(st, ids, some, s.t, events), "one passes")
	var all := {}
	for id in ids:
		all[id] = [0, 0, "", 0, 0, st.offer.seq, Contract.TAKE, 3, ids[-1]]
	var taken := Contract.answer(st, ids, all, s.t + 1.0, events)
	y.t.check(taken.offer.state == &"taken", "%s, %s: taken" % [r.tag, what])
	show.call(taken, "taken")
	var moved := Contract.release(taken, s.t + 2.0, events)
	show.call(moved, "the car moves")
	var live := Contract.arrive(moved, to, s.day_index, ids, s.t + 9.0, events)
	show.call(live, "in force")
	show.call(Contract.arrive(moved, to + 1, s.day_index, ids, s.t + 9.0, events), "its floor skipped")
	show.call(Contract.moved(live, s.t + 9.0, events), "the crew moved")
	var facts := {"players": [], "recorders": ids, "quota_met": true, "dropped": []}
	for id in ids:
		facts["players"].append({"id": id, "status": "ok", "aboard": false, "at_lift": true, "red": false})
	var on := Contract.observe(live, facts, s.t + 10.0, events)
	show.call(on, "judged")
	var ok := {}
	for id in ids:
		ok[id] = true
	var paid := Contract.leave(on, ok, s.t + 60.0, events)
	show.call(paid, "settled")
	show.call(Contract.leave(live, {}, s.t + 60.0, events), "nobody aboard")
	facts["dropped"] = [ids[-1]]
	var short := Contract.observe(live, facts, s.t + 10.0, events)
	show.call(Contract.leave(short, ok, s.t + 60.0, events), "one dropped off")
	facts["dropped"] = []
	facts["quota_met"] = false
	facts["lights"] = true
	for row: Dictionary in facts["players"]:
		row["red"] = true
		row["status"] = "out"
	var lost := Contract.observe(Contract.observe(live, facts, s.t + 10.0, events), facts, s.t + 1000.0, events)
	show.call(lost, "lost")
	show.call(Contract.leave(lost, {}, s.t + 1001.0, events), "lost and settled")

# ---------------------------------------------------------------------------------------------
# The settings.

## The furthest value of `s` towards its most (`up`) or least that the desk takes beside `given`: a few settings are
## held to each other (a creep is slower than a walk).
static func reach(s: Settings.Setting, up: bool, given: Dictionary) -> float:
	var v := s.hi if up else s.lo
	var step := absf(s.hi - s.lo) / 40.0
	for k in 41:
		if Settings.check(s.id, v, given) == &"":
			return Settings.snap(s.id, v)
		v += -step if up else step
	return s.today

static func all_at(up: bool) -> Dictionary:
	var out := {}
	# Twice: a setting held back by one after it in the table goes the rest of the way the second time.
	for pass_ in 2:
		for s in Settings.list():
			out[s.id] = reach(s, up, out)
	return out

## Every setting at its least and at its most, one at a time: on a floor a third of them, the next third on the same
## floor of the next cycle, so that the three cycles together have them all in every place. In the prison, all.
static func one_by_one(y: Tally, r: Rig) -> void:
	var depth := r.host.state.depth
	var on_a_floor := depth > 0 and r.host._ward_review == null
	var n := 0
	var row := 0
	for s in Settings.list():
		row += 1
		if depth > 0 and (row + (depth - 1) / 7) % 3 != 0:
			continue
		for up: bool in [false, true]:
			if not r.room.running():
				return
			var v := reach(s, up, {})
			r.tune({s.id: v})
			if s.holds == &"floor" and on_a_floor:
				r.arrive_again()
			else:
				r.tick()
			n += 1
			look(y, r, r.ids[n % r.ids.size()], "%s=%s" % [s.id, v])
	r.tune({})

static func begin(t: T, y: Tally, seed: String, depth: int, n: int) -> Rig:
	var r := Rig.new(seed, depth, n)
	if not t.check(r.host != null and (r.host.state.orientation if depth == PRACTICE else r.host.state.depth == depth), "%s: the run is on" % r.tag):
		return null
	for id in r.ids:
		y.names[id] = true
	odd_ones(r)
	if depth == 0:
		film(r)
		r.tick(2)
		t.check(r.host._station_archive.tickets.has(r.ids[-1]), "%s: the film runs" % r.tag)
	return r

# ---------------------------------------------------------------------------------------------
# What was seen, and what was not.

## Every block the host's world can have, read from its source.
static func blocks() -> Array[String]:
	var source := FileAccess.get_file_as_string("res://net/host.gd")
	var from := source.find("\nfunc world(")
	source = source.substr(from, source.find("\nfunc tenant_block", from) - from)
	var out: Array[String] = []
	for m in RegEx.create_from_string('\\b(?:out|own)\\["(\\w+)"\\] =').search_all(source):
		if not out.has(m.get_string(1)):
			out.append(m.get_string(1))
	return out

static func tell(t: T, y: Tally) -> void:
	t.note("%d messages read; the most eyes asked for: %d; the most credits on a crew's tapes: %d" % [y.looks, y.most_need, y.most_pot])
	var never := []
	for b in blocks():
		if not y.seen.has(b):
			never.append(b)
	t.note("blocks never sent: %s" % (", ".join(never) if not never.is_empty() else "none"))
	var empty := []
	for path: String in y.seen:
		if path != "" and not y.held.has(path):
			empty.append(path)
	empty.sort()
	t.note("fields that never held anything: %s" % (", ".join(empty) if not empty.is_empty() else "none"))
	t.note("what happened: %s" % [y.events])
	for path in WORDS:
		t.note("%s: %s" % [path, ", ".join((y.words.get(path, {}) as Dictionary).keys())])

static func _server(on: bool) -> void:
	HostRules.test_on.assign(Switches.all() if on else [])

# ---------------------------------------------------------------------------------------------

func test_every_number_reaches_the_screen(t: T) -> void:
	_server(true)
	var y := Tally.new()
	y.t = t
	if t.full:
		_whole(t, y)
	else:
		_short(t, y)
	tell(t, y)
	_server(false)

## The cases that would have caught both old freezes, and the settings at both ends. The default size does more.
func _short(t: T, y: Tally) -> void:
	for c: Array in [[8, 4], [0, 4], [15, 8]]:
		var r := begin(t, y, SEED, c[0], c[1])
		if r == null:
			continue
		look_all(y, r, "as it comes")
		if not t.quick or c[0] != 15:
			late(y, r, "as it comes")
		busy(y, r, 3 if t.quick else 30, "as it comes")
		for up: bool in [true, false]:
			if not r.room.running():
				break
			r.tune(all_at(up))
			if r.host.state.depth > 0:
				r.arrive_again()
			var what := "every setting at its %s" % ("most" if up else "least")
			look_all(y, r, what)
			busy(y, r, 1 if t.quick else 10, what)
		r.stop()

func _whole(t: T, y: Tally) -> void:
	var part := 0
	var of := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = int(a.get_slice("=", 1).get_slice("/", 0)) - 1
			of = int(a.get_slice("/", 1))
	var case := -1
	for depth in range(PRACTICE, LAST_DEPTH + 1):
		for n in CREWS:
			case += 1
			if case % of != part:
				continue
			var t0 := Time.get_ticks_msec()
			for round: String in ["as it comes", "most", "least"]:
				var r := begin(t, y, "%s-%d" % [SEED, case], depth, n)
				if r == null:
					continue
				var what := round
				if round != "as it comes":
					what = "every setting at its " + round
					r.tune(all_at(round == "most"))
					if depth > 0 and r.host._ward_review == null:
						r.arrive_again()
				look_all(y, r, what)
				late(y, r, what)
				if round == "as it comes" and n == 4 and depth != PRACTICE:
					one_by_one(y, r)
				r.banks = depth % 3 == 2
				# Long enough for a crew of four to ride on, or to bank and go to bed.
				busy(y, r, (52 if n == 4 else 10) if round == "as it comes" else 4, what)
				r.stop()
			t.note("floor %d, %d players: %.1f s" % [depth, n, (Time.get_ticks_msec() - t0) / 1000.0])
	_judge(t, y, part, of)

# ---------------------------------------------------------------------------------------------
# Every field, or a reason.

## The fields (and blocks) that may stay empty, each with why. A field that is on neither side fails the full size: bring
## the crew to it in late() or in their parts, or say here why it cannot be.
const NEVER := {
	"find.items": "what a search found before there were bags: with the bags on, as in every room, nothing is put in it",
	"terminal.live.paid": "what a contract paid is counted as it is settled, and from then on it is the last one (sim/contract.gd leave)",
	"phase: ended": "only a run without days ends: a room's always has them (sim/run.gd _wipe_if_out)",
	"crew[].needle: contaminated": "kept for later, never set (sim/instrument.gd)",
}

## The full size is judged when its last part is done: each part leaves what it saw in the machine's folder for passing
## files, under a mark of the rules, the network and this test as they stand, and the one that finds them all judges.
static func _judge(t: T, y: Tally, part: int, of: int) -> void:
	var folder := OS.get_temp_dir().path_join("prop_every_number_%s_%d" % [_mark(), of])
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder.path_join("%d.json" % part), FileAccess.WRITE)
	file.store_string(JSON.stringify({"seen": y.seen.keys(), "held": y.held.keys() + words(y)}))
	file.close()
	var seen := {}
	var held := {}
	var missing := PackedStringArray()
	for k in of:
		var text := FileAccess.get_file_as_string(folder.path_join("%d.json" % k)) if FileAccess.file_exists(folder.path_join("%d.json" % k)) else ""
		var one: Variant = JSON.parse_string(text) if text != "" else null
		if one == null:
			missing.append(str(k + 1))
			continue
		for path: String in one["seen"]:
			seen[path] = true
		for path: String in one["held"]:
			held[path] = true
	if not missing.is_empty():
		t.note("fields are judged once every part has run on these files; still to run: %s of %d" % [", ".join(missing), of])
		return
	var empty := unseen(seen, held)
	t.check(empty.is_empty(), "fields no part ever saw anything in, and NEVER does not say why: %s" % ", ".join(empty))
	for path: String in NEVER:
		t.check(not held.has(path), "%s: NEVER says it stays empty, and it did not" % path)
	t.note("every part has run: %d fields seen, %d of them never with anything in them" % [seen.size(), seen.keys().filter(func(path: String) -> bool: return not held.has(path)).size()])

## The paths never seen with anything in them, the blocks never sent and the words of LISTS never sent, that NEVER does not name.
static func unseen(seen: Dictionary, held: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for path: String in seen:
		if path != "" and not held.has(path) and not NEVER.has(path):
			out.append(path)
	for b in blocks():
		if not seen.has(b) and not NEVER.has(b):
			out.append(b)
	for path: String in LISTS:
		for word: String in LISTS[path]:
			if not held.has("%s: %s" % [path, word]) and not NEVER.has("%s: %s" % [path, word]):
				out.append("%s: %s" % [path, word])
	out.sort()
	return out

## Every word sent, as "field: word".
static func words(y: Tally) -> Array:
	var out := []
	for path: String in y.words:
		for word: String in y.words[path]:
			out.append("%s: %s" % [path, word])
	return out

static func _mark() -> String:
	var all := PackedStringArray()
	for from: String in ["res://sim", "res://net", "res://server"]:
		var folders := [from]
		while not folders.is_empty():
			var folder: String = folders.pop_back()
			for name in DirAccess.get_directories_at(folder):
				folders.append(folder.path_join(name))
			for name in DirAccess.get_files_at(folder):
				if name.ends_with(".gd"):
					all.append(FileAccess.get_md5(folder.path_join(name)))
	all.append(FileAccess.get_md5("res://tests/prop_every_number.gd"))
	return "".join(all).md5_text().left(12)

## A reader says so when it cannot use a message: an empty world is not a world.
func test_a_field_nobody_saw_is_named(t: T) -> void:
	var seen := {}
	var held := {}
	for b in blocks():
		seen[b] = true
		held[b] = true
	for path: String in LISTS:
		for word: String in LISTS[path]:
			held["%s: %s" % [path, word]] = true
	t.eq(unseen(seen, held), PackedStringArray(), "nothing to name when all has been seen")
	for path: String in NEVER:
		held.erase(path)
	t.eq(unseen(seen, held), PackedStringArray(), "nor when only what NEVER names is empty")
	seen["dangers.brand_new"] = true
	held.erase("ward.encounter: rearing")
	seen.erase("standee")
	t.eq(unseen(seen, held), PackedStringArray(["dangers.brand_new", "standee", "ward.encounter: rearing"]), "a new field, a block and a word nobody saw")

func test_a_message_it_cannot_use_is_refused(t: T) -> void:
	_server(true)
	var r := Rig.new("every-number", 1, 1)
	var text := _message(r, "p1", r.host.world(true))
	t.check(text.contains('"leaps":1') and Protocol.decode(text) != null, "the world reads, and says that hops are on")
	t.check(Protocol.decode(text.replace('"leaps":1', '"leaps":2')) == null, "a hops flag nobody sends: refused, not read as an empty world")
	r.stop()
	_server(false)
