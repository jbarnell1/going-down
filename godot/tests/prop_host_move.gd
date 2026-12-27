# PT4-HOST: the host moves the whole crew to another floor during a run (sim/host_move.gd; net/host.gd move_crew;
# server/room.gd "moveTo"; client/main.gd's MOVE THE CREW). Through the dedicated server's real room code (its
# messages pushed in as its socket would, every answer it sends kept), and on the rules alone:
#   - only the host, only in a run, only to a floor on offer; anything else is refused to the sender, changes
#     nothing, and never closes the connection; `host_move=0` refuses every move;
#   - a move is made on the next tick: everyone is in the car on the chosen floor, on their feet (a downed, out or
#     left-out player too), the floor drawn from the day's seed exactly as every screen draws it, its own quota,
#     the doors about to open; held tapes go along, tapes on the ground are lost; the day goes on, nothing is
#     banked, and it is never a wipe (no "wiped", the day's misses unchanged);
#   - the late floors: moving to 6 starts the Hanging Ward, away from it ends it; 7 is the Reactor;
#   - from the prison the morning comes first; from the car riding up the crew arrives home first; from the
#     campaign's practice stop the practice ends and the paid run begins;
#   - many moves in a row across every floor on offer keep the run whole;
#   - a room whose host never moves the crew runs exactly as a room with moving switched off.
# Run alone: npm run godot:test -- prop_host_move
extends RefCounted

const T = preload("res://tests/t.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const Run = preload("res://sim/run.gd")
const HostMove = preload("res://sim/host_move.gd")
const HostRules = preload("res://net/host_rules.gd")
const Places = preload("res://sim/places.gd")
const Protocol = preload("res://net/protocol.gd")
const Instr = preload("res://sim/instrument.gd")
const TapeLib = preload("res://sim/tape.gd")
const Move = preload("res://sim/move.gd")
const Session = preload("res://net/session.gd")
const Game = preload("res://client/main.gd")

## The room's socket, as the room sees it: what arrives is pushed into `events`; what the room sends is kept.
class Wire extends WsServer:
	var sent: Array = []
	var kicked: Array = []

	func _init() -> void:
		super("host-move-test", false, func(_l: String) -> void: pass)

	func send(id: String, text: String) -> void:
		sent.append([id, text])

	func kick(id: String, code: int, reason: String) -> void:
		kicked.append([id, code, reason])

## A room with Ann (the host) and Bob, its run started. `move_on`: the room's host_move.
static func _room(seed := "host-move", move_on := true) -> Room:
	var wire := Wire.new()
	var room := Room.new(wire, func(_l: String) -> void: pass)
	room.fixed_seed = seed
	room.host_move = move_on
	wire.events.append({"kind": "joined", "id": "a", "name": "Ann"})
	wire.events.append({"kind": "joined", "id": "b", "name": "Bob"})
	room.update(0.0)
	room.ready = {"a": 0.0, "b": 0.0}
	room._begin(0.0)
	return room

static func _say(room: Room, id: String, m: Dictionary) -> void:
	(room._ws as Wire).events.append({"kind": "message", "id": id, "data": "m|" + JSON.stringify(m)})

## Steps the room for `secs` from `now`; the new now.
static func _run(room: Room, now: float, secs: float) -> float:
	var end := now + secs
	while now < end - 1e-6:
		now += 0.05
		room.update(now)
	return now

static func _refusals(room: Room, id: String) -> Array[String]:
	var out: Array[String] = []
	for s: Array in (room._ws as Wire).sent:
		if s[0] == id and str(s[1]).contains("\"moveToNo\""):
			out.append(str((JSON.parse_string(str(s[1]).substr(2)) as Dictionary)["why"]))
	return out

static func _types(room: Room, from_seq: int) -> Array[String]:
	var out: Array[String] = []
	for le in room.host.event_log:
		if le.seq > from_seq:
			out.append(str(le.e["type"]))
	return out

## Every player on their feet, aboard, in the car of floor `depth`.
static func _all_in_car(s: Run.RunState, depth: int) -> bool:
	if s.depth != depth:
		return false
	for p in s.players:
		if p.status != &"ok" or not p.aboard or not Run.in_car(s.car, p.body):
			return false
	return true

func test_only_the_host_moves_the_crew_and_only_in_a_run(t: T) -> void:
	var room := _room()
	var now := _run(room, 0.0, 0.5)
	var wire := room._ws as Wire
	_say(room, "b", {"t": "moveTo", "depth": 3})
	now = _run(room, now, 0.3)
	t.eq(_refusals(room, "b"), ["host"] as Array[String], "a guest's move is refused as not the host's")
	t.eq(room.host.state.depth, 1, "and the crew stays on floor 1")
	for bad: Variant in [0, 99, -1, "3", 2.5, null]:
		_say(room, "a", {"t": "moveTo", "depth": bad})
	_say(room, "a", {"t": "moveTo", "depth": 1})
	now = _run(room, now, 0.3)
	t.eq(_refusals(room, "a"), ["depth", "depth", "depth", "depth", "depth", "depth", "here"] as Array[String], "a floor not on offer is refused, and so is the floor the crew is on")
	t.eq(room.host.state.depth, 1, "nothing moved")
	t.check(wire.kicked.is_empty(), "nobody was disconnected (%s)" % [wire.kicked])
	t.eq(room.move_destinations(), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14] as Array[int], "the floors on offer: START ON's without the prison")
	# Off: every move refused.
	var off := _room("host-move", false)
	var n2 := _run(off, 0.0, 0.5)
	_say(off, "a", {"t": "moveTo", "depth": 3})
	n2 = _run(off, n2, 0.3)
	t.eq(_refusals(off, "a"), ["off"] as Array[String], "host_move=0 refuses the move")
	t.eq(off.host.state.depth, 1, "and nothing moves")
	off._end_run()
	_say(off, "a", {"t": "moveTo", "depth": 3})
	off.host_move = true
	off.update(n2 + 0.05)
	t.eq(_refusals(off, "a").back(), "none", "with no run on, there is nothing to move")
	room._end_run()

func test_a_move_takes_everyone_and_keeps_the_day(t: T) -> void:
	var room := _room("host-move-day")
	var now := _run(room, 0.0, 1.5)
	var host := room.host
	# Bob is down, his tape has a reading, and a tape lies on the floor.
	var s := host.state.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		if p.id == "b":
			np.aboard = false
			np.body = Move.Body.make(np.body.x + 6.0, np.body.z, np.body.level, np.body.y)
		players.append(np)
	var down_ev: Array[Dictionary] = []
	Run._go_down(s, players, 1, s.t, &"catch", down_ev)
	s.players = players
	var crew := s.crew.copy()
	var r := TapeLib.Reading.new()
	r.id = "r-test"
	r.player_id = "b"
	r.entity_id = s.entity_id
	r.trait_name = &"stillness"
	r.value = 12.0
	var members: Array[Instr.CrewMember] = []
	for m in crew.members:
		var nm := m.copy()
		if m.id == "b":
			nm.tape = TapeLib.add_reading(m.tape, r)
		members.append(nm)
	crew.members = members
	var lying := TapeLib.add_reading(TapeLib.empty_tape("tape-lying", "a"), r)
	crew.floor = [Instr.FloorTape.make(lying, players[0].body)] as Array[Instr.FloorTape]
	s.crew = crew
	s.left_out = {"a": true}
	var day0 := s.day_state.day
	var misses0 := s.day_state.misses
	var day_index0 := s.day_index
	host.state = s
	var seq0 := host.event_log.size()
	_say(room, "a", {"t": "moveTo", "depth": 4})
	now = _run(room, now, 0.1)
	var st := host.state
	t.eq(host.moves, 1, "the move was made")
	t.check(_all_in_car(st, 4), "everyone is in the car on floor 4, on their feet (%s)" % [st.players.map(func(p: Run.RunPlayer) -> String: return "%s %s %s" % [p.id, p.status, p.aboard])])
	t.check(st.down.is_empty() and st.left_out.is_empty(), "nobody is down or left out any more")
	t.eq(st.plan.place, Places.place_at(st.seed, 4, st.deck), "the place this run has at floor 4")
	var drawn := Session.plan_for(st.seed, 4, st.deck)
	t.eq([drawn.seed, drawn.place, drawn.rooms.size(), drawn.doors.size(), drawn.landing.x, drawn.landing.y], [st.plan.seed, st.plan.place, st.plan.rooms.size(), st.plan.doors.size(), st.plan.landing.x, st.plan.landing.y], "the floor is the one every screen draws from the day's seed")
	var bob := Instr.member(st.crew, "b")
	t.check(bob.tape.readings.size() == 1 and is_equal_approx(bob.tape.total, 12.0), "Bob's tape went with him")
	t.check(st.crew.floor.is_empty(), "the tape on the ground stayed with the floor")
	t.eq(st.day_index, day_index0, "the same day")
	t.eq(st.day_state.day, day0, "the same day number")
	t.eq(st.day_state.misses, misses0, "no day missed")
	t.check(st.summary == null and st.day_result == null, "nothing banked, nothing wiped")
	var types := _types(room, seq0)
	t.check(types.has("hostMoved") and types.has("rodeDown") and types.has("floorTapesLost"), "the events say so (%s)" % [types])
	t.check(not types.has("wiped") and not types.has("banked") and not types.has("out"), "no wipe, no bank, nobody out")
	t.eq(st.floor_earned, 0.0, "the new floor's quota starts at nothing")
	t.eq(st.floor_needed, Run.floor_quota(4, Run.quota_crew(st.players), st.tuning, Run.pressure_quota_mult(st, st.tuning), st.economy_fix, false, st.deep_pay), "and asks floor 4's quota")
	for id: String in ["a", "b"]:
		var hp: Variant = host._players[id]
		t.check(hp.place != null and int(hp.place["depth"]) == 4, "%s's screen is told floor 4" % id)
	now = _run(room, now, 2.0)
	t.eq(host.state.phase, &"unloading", "the doors open on the new floor")
	t.check(host.state.seek != null, "the Playroom's rules are on")
	room._end_run()

func test_the_late_floors(t: T) -> void:
	var room := _room("host-move-late")
	var now := _run(room, 0.0, 1.0)
	var host := room.host
	_say(room, "a", {"t": "moveTo", "depth": 6})
	now = _run(room, now, 0.5)
	var w: Dictionary = host.world()
	t.eq(host.state.depth, 6, "moved to floor 6")
	t.check(w.has("ward") and not w.has("reactor"), "the Hanging Ward is on")
	_say(room, "a", {"t": "moveTo", "depth": 3})
	now = _run(room, now, 0.5)
	w = host.world()
	t.check(host.state.depth == 3 and not w.has("ward"), "away from it, the Ward is gone (depth %d)" % host.state.depth)
	t.eq(host.state.plan.place, Places.place_at(host.state.seed, 3, host.state.deck), "and floor 3 is this run's")
	_say(room, "a", {"t": "moveTo", "depth": 7})
	now = _run(room, now, 0.5)
	w = host.world()
	t.check(host.state.depth == 7 and host.state.station != null and w.has("reactor") and not w.has("ward"), "floor 7 is the Reactor")
	_say(room, "a", {"t": "moveTo", "depth": 8})
	now = _run(room, now, 0.5)
	t.check(host.state.depth == 8 and host.state.station == null and host.state.cycles_done >= 1, "floor 8 starts cycle two (done %d)" % host.state.cycles_done)
	_say(room, "a", {"t": "moveTo", "depth": 2})
	now = _run(room, now, 0.5)
	t.check(host.state.depth == 2 and host.state.cycles_done >= 1, "back up to 2, the cycle done stays done")
	room._end_run()

func test_from_the_prison_and_the_ride_up(t: T) -> void:
	var room := _room("host-move-home")
	var now := _run(room, 0.0, 1.0)
	var host := room.host
	# The prison: the car arrives home (as after a BANK).
	var s := host.state.copy()
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	var ev: Array[Dictionary] = []
	Run._arrive_home(s, players, s.t, ev)
	s.players = players
	host.state = s
	now = _run(room, now, 2.0)
	t.check(Run.at_home(host.state), "home")
	var day0 := host.state.day_index
	_say(room, "a", {"t": "moveTo", "depth": 3})
	now = _run(room, now, 0.2)
	t.check(_all_in_car(host.state, 3), "from the prison: everyone in the car on floor 3")
	t.eq(host.state.day_index, day0 + 1, "the morning came first")
	# Riding up (a BANK's ride): the crew arrives home, the morning comes, and the car goes to the floor.
	var s2 := host.state.copy()
	var p2: Array[Run.RunPlayer] = s2.players.duplicate()
	var nobody: Array[String] = []
	Run._ride_up(s2, p2, nobody, true)
	s2.players = p2
	host.state = s2
	var day1 := host.state.day_index
	_say(room, "a", {"t": "moveTo", "depth": 2})
	now = _run(room, now, 0.2)
	t.check(_all_in_car(host.state, 2) and host.state.day_index == day1 + 1 and not host.state.going_up, "riding up: home, the morning, then floor 2")
	room._end_run()

func test_from_the_practice_stop(t: T) -> void:
	var wire := Wire.new()
	var room := Room.new(wire, func(_l: String) -> void: pass)
	room.fixed_seed = "host-move-practice"
	room.orientation_campaign = true
	wire.events.append({"kind": "joined", "id": "a", "name": "Ann"})
	wire.events.append({"kind": "joined", "id": "b", "name": "Bob"})
	room.update(0.0)
	room.ready = {"a": 0.0, "b": 0.0}
	room._begin(0.0)
	var now := _run(room, 0.0, 1.0)
	t.check(room.host.state.orientation and room.host.state.orientation_resume != null, "the campaign starts at its practice stop")
	_say(room, "a", {"t": "moveTo", "depth": 3})
	now = _run(room, now, 0.2)
	var st := room.host.state
	t.check(not st.orientation and st.orientation_resume == null, "the practice is over")
	t.check(_all_in_car(st, 3) and st.players.size() == 2, "and the whole crew is in the car on floor 3")
	t.check(st.days and st.day_index == 1 and st.quota, "on day 1 of the paid run, with its quota")
	t.check(not room._lobby_text(now).contains("orientationPrelude"), "the lobby no longer says practice")
	room._end_run()

func test_many_moves_keep_the_run_whole(t: T) -> void:
	var seeds: Array[String] = ["soak-1"]
	if not t.quick:
		seeds.append_array(["soak-2", "soak-3"])
	for seed in seeds:
		var room := _room(seed)
		var now := _run(room, 0.0, 1.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed.hash()
		var offer := room.move_destinations()
		var made := 0
		for k in (12 if t.quick else 24):
			var to := offer[rng.randi_range(0, offer.size() - 1)]
			var here := room.host.state.depth
			_say(room, "a", {"t": "moveTo", "depth": to})
			now = _run(room, now, rng.randf_range(0.1, 3.0))
			if to == here:
				continue
			made += 1
			var st := room.host.state
			if not t.check(st.depth == to and st.phase != &"ended" and st.players.all(func(p: Run.RunPlayer) -> bool: return p.status == &"ok"), "%s move %d: on floor %d with everyone up (depth %d, phase %s)" % [seed, k, to, st.depth, st.phase]):
				break
			t.check(room.host.world().has("ward") == (Places.local_depth(to, st.deck) == HostRules.WARD_DEPTH), "%s move %d: the Ward exactly on floor 6" % [seed, k])
		t.eq(room.host.moves, made, "%s: every move asked for was made" % seed)
		t.eq(room.host.state.day_state.misses, 0, "%s: no day missed" % seed)
		room._end_run()

func test_no_move_changes_nothing(t: T) -> void:
	var digests: Array[String] = []
	for on: bool in [true, false]:
		var room := _room("host-move-same", on)
		var out: Array[String] = []
		var now := 0.0
		for i in 80:
			now += 0.05
			room.update(now)
			out.append(Protocol.world_json(room.host.world()))
		out.append(room._lobby_text(now))
		digests.append("|".join(out).sha256_text())
		room._end_run()
	t.eq(digests[0], digests[1], "a room whose host never moves runs tick for tick as one with moving off")

func test_the_rules_refuse(t: T) -> void:
	var ids: Array[String] = ["a", "b"]
	var s := HostRules.new(true, 1, Places.FULL, true, true, true).prepare(Run.create_run("refuse", ids, Places.FULL))
	t.eq(HostMove.refusal(s, 1), "here", "the floor the crew is on")
	t.eq(HostMove.refusal(s, 0), "depth", "the prison is not a floor to move to")
	t.eq(HostMove.refusal(s, 2), "", "another floor is fine")
	var riding := s.copy()
	riding.phase = &"riding"
	t.eq(HostMove.refusal(riding, 1), "", "riding, the crew is on no floor")
	var ended := s.copy()
	ended.phase = &"ended"
	t.eq(HostMove.refusal(ended, 2), "ended", "an ended run")
	var practice := s.copy()
	practice.orientation = true
	t.eq(HostMove.refusal(practice, 2), "practice", "Practice")
	var ev: Array[Dictionary] = []
	var a := HostMove.apply(s, 3, s.t, ev, "Ann")
	var ev2: Array[Dictionary] = []
	var b := HostMove.apply(s, 3, s.t, ev2, "Ann")
	t.eq(s.depth, 1, "the state given is not changed")
	t.eq(Protocol.plain(ev), Protocol.plain(ev2), "the same move makes the same events")
	t.check(a.plan.seed == b.plan.seed and a.orderly.body.x == b.orderly.body.x and a.orderly.body.z == b.orderly.body.z, "and the same floor and resident")
	t.eq(str(ev.back()["type"]), "hostMoved", "the last event is the move")
	t.eq(str(ev.back()["by"]), "Ann", "with the host's name")

func test_the_host_sees_the_floors_and_the_line(t: T) -> void:
	var deck := Places.with_reactor(Places.with_cycles(Places.BEFORE_ARBORETUM))
	var choices := Game.move_choices("pick-seed", deck, 3)
	var ids: Array = choices.map(func(c: Dictionary) -> String: return str(c["id"]))
	t.eq(ids, ["1", "2", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14"], "every floor but the one the crew is on")
	t.eq(str(choices[4]["label"]), "FLOOR 6 - " + Game.playtest_area("ward"), "floor 6 is the Ward")
	t.eq(str(choices[5]["label"]), "FLOOR 7 - " + Game.playtest_area("reactor"), "floor 7 the Reactor")
	t.eq(Game.move_label("pick-seed", deck, 2), "FLOOR 2 - " + Game.playtest_area(Places.place_at("pick-seed", 2, deck)), "the others as this run draws them")
	t.eq(Game.host_moved_line("FLOOR 4 - THE PLAYROOM", false), "THE HOST IS MOVING THE CREW TO FLOOR 4 - THE PLAYROOM", "a guest's line")
	t.eq(Game.host_moved_line("FLOOR 4 - THE PLAYROOM", true), "MOVING THE CREW TO FLOOR 4 - THE PLAYROOM", "the host's line")
	var plain := Game.move_choices("pick-seed", Places.BEFORE_ARBORETUM, -1)
	t.eq(plain.size(), 5, "without the late floors, floors 1 to 5")
