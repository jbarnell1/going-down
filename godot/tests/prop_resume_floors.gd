# RC1, the next day starts at the next floor (sim/run.gd "RC1": deepest_done, _floor_done, resume_start, the day's
# "next_start"; net/host_rules.gd resume_floors; client/prison_view.gd day_text's TOMORROW row). Checked:
#   1. a BANK from the Annex (3): tomorrow is the Playroom (4), the result says so, and the board prints TOMORROW STARTS B4;
#   2. a ride down from the Annex and a wipe on the Playroom (a missed day): tomorrow is the Playroom again; a wipe on
#      the day's first floor finishes nothing;
#   3. a game over: floor 1, nothing finished;
#   4. one Clinic per descent: a BANK from floor 1 starts tomorrow on the Annex (3);
#   5. the Reactor (7): tomorrow is floor 8, cycle 2's Clinic, as the cycles give; and the Ward's lift down counts;
#   6. a shallower BANK never lowers it;
#   7. the day quota is the same when a day starts deep;
#   8. every start floor 2 to 9 with the game's late floors: the morning lands there, the floor is the one its seed
#      gives, and the floor runs;
#   9. through the host with two clients: BANK from 3, bed, the morning is floor 4 on every screen;
#  10. off, nothing changes: the same BANK from 3 starts tomorrow on floor 1, no "next_start", no board row.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const Floor = preload("res://sim/floor.gd")
const Day = preload("res://sim/day.gd")
const HostRules = preload("res://net/host_rules.gd")
const Session = preload("res://net/session.gd")
const PrisonView = preload("res://client/prison_view.gd")
const Main = preload("res://client/main.gd")
const PropCycles = preload("res://tests/prop_cycles.gd")
const Rig = preload("res://tests/cycles_rig.gd")
const PropDayView = preload("res://tests/prop_day_view.gd")
const LevelScript = preload("res://client/level.gd")

const DT := 0.05
const IDS: Array[String] = ["one", "two"]
const BASE: Array[String] = ["days_", "late_floors_", "cycles_", "car_waits_"]

static func rules(depth: int, on: bool, extra: Array[String] = []) -> HostRules:
	var list: Array[String] = BASE.duplicate()
	list.append_array(extra)
	if on:
		list.append("resume_floors_")
	return PropCycles.rules_with(depth, list)

static func start(depth: int, on: bool, seed := "rc1-resume", extra: Array[String] = []) -> Run.RunState:
	var r := rules(depth, on, extra)
	return r.prepare(Run.create_run(seed, IDS, r.deck))

static func bank(s: Run.RunState) -> void:
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	var events: Array[Dictionary] = []
	Run._bank(s, players, IDS, s.t, events)
	s.players = players

static func ride_down(s: Run.RunState) -> void:
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	var events: Array[Dictionary] = []
	var aboard := {}
	for id in IDS:
		aboard[id] = true
	Run._ride_down(s, players, aboard, s.t, events)
	s.players = players

## Everyone caught on this floor: the wipe settles a missed day.
static func wipe(s: Run.RunState) -> void:
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		np.status = &"caught"
		players.append(np)
	s.players = players
	var events: Array[Dictionary] = []
	Run._wipe_if_out(s, players, s.t, events)

static func morning(s: Run.RunState) -> Dictionary:
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	var events: Array[Dictionary] = []
	Run._morning(s, players, s.t, events)
	s.players = players
	return events[-1]

static func next_start(s: Run.RunState) -> int:
	return int((s.day_result as Dictionary).get("next_start", -1)) if s.day_result is Dictionary else -1

# ---------------------------------------------------------------------------------------------

func test_bank_from_the_annex_starts_tomorrow_on_the_playroom(t: T) -> void:
	var s := start(3, true)
	t.eq(s.plan.place, Places.ANNEX, "floor 3 is the Annex")
	bank(s)
	t.eq(s.deepest_done, 3, "the BANK finishes the Annex")
	t.eq(next_start(s), 4, "the day's result says tomorrow starts on floor 4")
	var board := PrisonView.day_text({"day": 1, "quota": 600, "result": s.day_result}, "")
	t.check(board.has("TOMORROW STARTS B4"), "the prison's board prints TOMORROW STARTS B4 (%s)" % str(board))
	var e := morning(s)
	t.eq(s.depth, 4, "the next morning is floor 4")
	t.eq(int(e["depth"]), 4, "and its newDay says so")
	t.eq(s.plan.place, Places.PLAYROOM, "the Playroom")
	t.eq(Floor.hash_plan(s.plan), Floor.hash_plan(Places.generate(s.seed, 4, s.deck, s.garden_search)), "the floor its seed gives")

func test_a_missed_day_keeps_the_finished_floors(t: T) -> void:
	var s := start(3, true)
	ride_down(s)
	t.eq(s.deepest_done, 3, "riding down finishes the Annex")
	s.timer = 0.0
	var ins: Array[Run.PlayerInput] = []
	for p in s.players:
		ins.append(Run.PlayerInput.make(p.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0))
	s = Run.step_run(s, ins, DT).state
	t.eq(s.depth, 4, "the car stops on the Playroom")
	wipe(s)
	t.check(s.day_result is Dictionary and bool((s.day_result as Dictionary).get("wiped", false)), "nobody came back: the missed day")
	t.eq(s.deepest_done, 3, "the wipe finishes nothing")
	t.eq(next_start(s), 4, "tomorrow is the Playroom again")
	morning(s)
	t.eq(s.depth, 4, "and the morning is floor 4")
	# A wipe on the day's first floor: nothing new, the same floor.
	var f := start(1, true)
	wipe(f)
	t.eq(next_start(f), 1, "a wipe on floor 1 before anything is finished: floor 1 again")
	morning(f)
	t.eq(f.depth, 1, "the morning is floor 1")

func test_a_game_over_goes_back_to_floor_1(t: T) -> void:
	var s := start(5, true)
	s.deepest_done = 4
	var ds := s.day_state.copy()
	ds.misses = Day.MISSES_FOR_GAME_OVER - 1
	s.day_state = ds
	wipe(s)
	t.eq(str((s.day_result as Dictionary).get("kind", "")), "game_over", "the third missed day is the game over")
	t.eq(next_start(s), 1, "tomorrow is floor 1")
	morning(s)
	t.eq(s.depth, 1, "the morning is floor 1")
	t.eq(s.deepest_done, 0, "and nothing is finished")

func test_one_clinic_per_descent(t: T) -> void:
	var s := start(1, true, "rc1-oc1", ["clinic_once_"] as Array[String])
	t.check(s.clinic_once, "OC1 on")
	bank(s)
	t.eq(next_start(s), 3, "a BANK from the Clinic: tomorrow is the Annex, the second Clinic passed")
	morning(s)
	t.eq(s.depth, 3, "the morning is floor 3")
	t.eq(s.plan.place, Places.ANNEX, "the Annex")

func test_after_the_reactor_and_the_ward(t: T) -> void:
	var s := start(7, true, "rc1-reactor", ["reactor_place_"] as Array[String])
	t.eq(s.plan.place, Places.REACTOR, "floor 7 is the Reactor")
	var events: Array[Dictionary] = []
	Run.bank_reactor(s, s.t, events)
	t.eq(s.deepest_done, 7, "the Reactor's lift up finishes it")
	t.eq(s.cycles_done, 1, "and the first cycle")
	t.eq(next_start(s), 8, "tomorrow is floor 8")
	morning(s)
	t.eq(s.depth, 8, "the morning is floor 8, as the cycles give")
	t.eq(s.plan.place, Places.CLINIC, "cycle 2's Clinic")
	# The Ward's lift down to the Reactor finishes the Ward.
	var w := start(6, true, "rc1-ward", ["ward_place_", "reactor_place_"] as Array[String])
	ride_down(w)
	t.eq(w.deepest_done, 6, "riding down from the Ward finishes it")
	t.eq(Run.resume_start(w), 7, "a missed day on the Reactor starts again on the Reactor")
	# Deep: cycle 2's Reactor.
	var d := start(14, true, "rc1-deep", ["reactor_place_"] as Array[String])
	Run.bank_reactor(d, d.t, events)
	t.eq(next_start(d), 15, "after cycle 2's Reactor (14): 15")

func test_a_shallower_bank_never_lowers_it(t: T) -> void:
	var s := start(2, true)
	s.deepest_done = 4
	bank(s)
	t.eq(s.deepest_done, 4, "BANK from 2 after 4 was finished: still 4")
	t.eq(next_start(s), 5, "tomorrow is 5")

func test_the_day_quota_is_the_same(t: T) -> void:
	var on := start(3, true)
	var off := start(3, false)
	bank(on)
	bank(off)
	t.eq(int((on.day_result as Dictionary)["next_quota"]), int((off.day_result as Dictionary)["next_quota"]), "tomorrow owes the same on the board")
	morning(on)
	morning(off)
	t.eq(on.depth, 4, "on: floor 4")
	t.eq(off.depth, 1, "off: floor 1")
	t.eq(Day.day_quota(on.day_state, Run.day_floor_quota(on)), Day.day_quota(off.day_state, Run.day_floor_quota(off)), "the day quota does not change with a deep start")
	t.eq(on.day_state.day, off.day_state.day, "the same day number")

## The judge (RC1): with the dedicated server's own flag list (server/room.gd, through its real room code: the rules
## its run was started with), a morning on every floor 2 to 9 is the floor its seed gives and runs on past its doors
## opening (mornings never started below floor 1 before RC1; the Ward on 6 and the Reactor on 7 included).
const PropHostMove = preload("res://tests/prop_host_move.gd")
const PAST_DOORS_S := 90.0
func test_every_start_floor_runs(t: T) -> void:
	var room: Object = PropHostMove._room("rc1-every-floors", false)
	var r: HostRules = room.get("rules")
	t.check(r != null and r.days and r.resume_floors, "the room's rules have days and next-floor mornings on")
	if r == null:
		return
	for want: int in range(2, 10):
		var s := r.prepare(Run.create_run("rc1-every-%d" % want, IDS, r.deck))
		s = s.copy()
		s.deepest_done = want - 1
		s.day_result = {"kind": "missed"}
		var expect := Places.next_depth(want - 1, s.deck, s.clinic_once)
		morning(s)
		t.eq(s.depth, expect, "finished %d: the morning is floor %d" % [want - 1, expect])
		t.eq(Floor.hash_plan(s.plan), Floor.hash_plan(Places.generate(s.seed, expect, s.deck, s.garden_search)), "floor %d is the floor its seed gives" % expect)
		var seen_open := false
		var past := false
		var ok := true
		var phases: Array[String] = []
		var k := 0
		while k < int(PAST_DOORS_S / DT) and not past:
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				ins.append(Run.PlayerInput.make(p.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0))
			var st := r.step(s, ins, DT)
			s = st.state
			if s.depth != expect or s.phase == &"ended":
				ok = false
				break
			if not phases.has(String(s.phase)):
				phases.append(String(s.phase))
			if s.phase == &"unloading" and not seen_open:
				# The room's car waits for an empty car (car_waits_): the crew steps out onto the landing.
				var out: Array[Run.RunPlayer] = []
				for i in s.players.size():
					var np := s.players[i].copy()
					np.body = Run._landing_slot(s.car, i)
					np.aboard = false
					out.append(np)
				s.players = out
			seen_open = seen_open or s.phase == &"unloading"
			past = seen_open and s.phase != &"unloading"
			k += 1
		t.check(ok and past, "floor %d: the doors opened and the floor ran on past them, %.1f s (phases %s)" % [expect, k * DT, str(phases)])

func test_through_the_host(t: T) -> void:
	var crew := Rig.Crew.new("rc1-host", rules(3, true), IDS, true)
	crew.tick_for(0.3)
	var s := crew.host.state.copy()
	var events: Array[Dictionary] = []
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	Run._bank(s, players, IDS, s.t, events)
	crew.host.state = s
	t.check(crew.tick_for(30.0, func() -> bool: return crew.host.state.depth == 0), "home from floor 3")
	t.eq(int(((crew.host.world().get("day", {}) as Dictionary).get("result", {}) as Dictionary).get("next_start", -1)), 4, "the snapshot's day result says floor 4")
	crew.tick_for(0.5)
	for c in crew.clients:
		var day: Variant = c.latest.day if c.latest != null else null
		var res: Variant = (day as Dictionary).get("result") if day is Dictionary else null
		t.eq(int((res as Dictionary).get("next_start", -1)) if res is Dictionary else -1, 4, "%s's board has floor 4" % c.id)
	crew.to_bed()
	t.check(crew.tick_for(90.0, func() -> bool: return crew.host.state.depth >= 1), "the next morning")
	t.eq(crew.host.state.depth, 4, "starts at floor 4")
	crew.tick_for(0.5)
	for c in crew.clients:
		t.eq(int(c.latest.depth), 4, "%s is on floor 4" % c.id)
		t.eq(Floor.hash_plan(Session.plan_for(str(c.seed), int(c.latest.depth), crew.rules.deck)), Floor.hash_plan(crew.host.state.plan), "%s's seed and deck give the host's floor 4" % c.id)

func test_off_changes_nothing(t: T) -> void:
	for cycles: bool in [true, false]:
		var list: Array[String] = ["days_"]
		if cycles:
			list = BASE.duplicate()
		var r := PropCycles.rules_with(3, list)
		var s := r.prepare(Run.create_run("rc1-off", IDS, r.deck))
		t.check(not s.resume_floors, "off")
		bank(s)
		t.eq(s.deepest_done, 0, "nothing is counted")
		t.check(not (s.day_result as Dictionary).has("next_start"), "the result has no next_start")
		var board := PrisonView.day_text({"day": 1, "quota": 600, "result": s.day_result}, "")
		t.check(board.filter(func(x: String) -> bool: return x.begins_with("TOMORROW STARTS")).is_empty(), "the board has no floor row (%s)" % str(board))
		morning(s)
		t.eq(s.depth, 1, "the next morning is floor 1 (cycles %s)" % str(cycles))

func test_the_board_names_the_floor_as_the_lift_does(t: T) -> void:
	for d: int in [1, 4, 9, 10, 15]:
		var rows := PrisonView.day_text({"day": 2, "quota": 600, "result": {"kind": "made", "next_quota": 900, "misses": 0, "next_start": d}}, "")
		t.check(rows.has("TOMORROW STARTS " + Main._floor_label(d)), "floor %d: TOMORROW STARTS %s, the lift's own label (%s)" % [d, Main._floor_label(d), str(rows)])
	# The extra row fits the board in the bank room, with the longest lines it may stand among.
	var lv := LevelScript.new()
	lv.build(PrisonView.plain_plan(), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var img_w := pv.day_board_image.get_width()
	var img_h := pv.day_board_image.get_height()
	var lines := PrisonView.day_text({"day": 12, "quota": 24000, "result": {"kind": "short", "wiped": true, "next_quota": 24000, "misses": 2, "next_start": 15}}, "IN BED 0 OF 8")
	var drawn := PrisonView.day_rows(lines, img_w, img_h)
	var got: Array[String] = []
	var last := -1
	for r: Array in drawn:
		if int(r[3]) == last:
			got[got.size() - 1] += " " + str(r[0])
		else:
			got.append(str(r[0]))
		last = int(r[3])
		t.check(int(r[2]) + 7 * int(r[1]) <= img_h and PropDayView.BOARD_FITS(str(r[0]), int(r[1]), img_w), "'%s' inside the board" % r[0])
	t.eq(got, lines, "the board says every line, TOMORROW STARTS 15 among them")
	lv.free()
