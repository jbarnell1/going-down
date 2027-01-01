# OC1, one Clinic floor per descent (sim/run.gd "OC1"; sim/places.gd next_depth; net/host_rules.gd clinic_once, the
# last parameter; net/host.gd and net/protocol.gd "next"; client/main.gd ride_next and ride_floor). The owner, 21 Nov:
# day 1 is the Clinic with one Orderly and then straight to the Annex; from the next day the Clinic has two. Checked:
#   1. off by default (HostRules, a run made as before), on as the last parameter, on in the game's rooms
#      (clinic_once=0 switches it off), copy() keeps it;
#   2. the order of floors: the ride from a cycle's Clinic stops at the Annex (1 to 3, 8 to 10), every other ride is
#      one floor; off, and with any deck that is not the game's, every ride is one floor;
#   3. day 1 and day 2 on the pure rules: day 1's Clinic has one Orderly and its ride stops on the Annex; day 2 starts
#      on the Clinic with two Orderlies and its ride stops on the Annex too; off, the ride stops on floor 2 and day 2's
#      Clinic has one;
#   4. off, nothing changes: 600+ ticks of a ride from floor 1, tick for tick the same as HostRules made without the
#      parameter, and the car stops on floor 2; on, a ride from floor 3 is tick for tick the run with it off;
#   5. the Express card is never dealt with it on (its own rule: it would skip the Annex), and is still dealt off;
#   6. the day quota: a plain crew that records only each floor's quota meets day 1's quota at its second stop and
#      banks (many seeded day runs on the pure rules), and floor 1 plus floor 3 cover day 1's quota for every crew;
#   7. the screens: with a 200 ms link, every client's indicator and next-floor sheet name the floor the car really
#      stops at, during the whole ride, and a player who joins during the ride arrives on that floor with the crew;
#   8. the host's floor picker still offers floor 2, the Clinic with two Orderlies, and sends the crew there.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const Deal = preload("res://sim/deal.gd")
const Day = preload("res://sim/day.gd")
const Move = preload("res://sim/move.gd")
const HostMove = preload("res://sim/host_move.gd")
const Settings = preload("res://sim/settings.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Session = preload("res://net/session.gd")
const Transport = preload("res://net/transport.gd")
const DayRigLib = preload("res://tests/day_rig.gd")
const PropO2 = preload("res://tests/prop_second_orderly.gd")
const Main = preload("res://client/main.gd")

const DT := 0.05

## The game's deck: the four places, the late floors and the cycles.
static func game_deck() -> Array[StringName]:
	return Places.with_cycles(Places.with_reactor(Places.FULL))

static func ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

## HostRules._init's parameter names, in order.
static func init_names() -> Array[String]:
	var out: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				out.append(str(a["name"]))
	return out

## HostRules made by position, every parameter given: `flags` by name (the rest false; the deck the game's FULL).
static func rules(depth: int, flags: Dictionary, entity := false) -> HostRules:
	var args: Array = []
	for n: String in init_names():
		match n:
			"entity_on":
				args.append(entity)
			"depth":
				args.append(depth)
			"deck_":
				args.append(Places.FULL)
			"dangers_":
				args.append([])
			_:
				args.append(bool(flags.get(n, false)))
	return Callable(HostRules, "new").callv(args)

## The same, the last parameter left out (as every caller made it before OC1).
static func rules_without_last(depth: int, flags: Dictionary) -> HostRules:
	var names := init_names()
	var args: Array = []
	# RC1 added three parameters after clinic_once_: cut where it stands.
	for n: String in names.slice(0, names.find("clinic_once_")):
		match n:
			"entity_on":
				args.append(false)
			"depth":
				args.append(depth)
			"deck_":
				args.append(Places.FULL)
			"dangers_":
				args.append([])
			_:
				args.append(bool(flags.get(n, false)))
	return Callable(HostRules, "new").callv(args)

## How many Orderlies floor 1 has on day `day` (1 or 2), the second decided as it is when the floor is made
## (Run.with_second_orderly decides it again, as the car's arrival does). `once`: one Clinic floor per descent.
static func orderlies_on_floor_one(seed: String, day: int, once: bool, tuning: Dictionary = {}) -> int:
	var r := rules(1, {"days_": true, "clinic_once_": once}, true)
	var s := r.prepare(Run.create_run(seed, ids(2)))
	s = s.copy()
	s.day_index = day
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
	s = Run.with_second_orderly(s)
	return 1 + (1 if s.orderly2 != null else 0)

# ---------------------------------------------------------------------------------------------
# 1. The flag.

func test_off_by_default_and_on_in_the_rooms(t: T) -> void:
	t.check(not HostRules.new(true, 1).clinic_once, "HostRules: off unless asked")
	t.check(not Run.create_run("oc1", ids(2)).clinic_once, "a run made as before: off")
	var names := init_names()
	# RC1 added three parameters after clinic_once_ (rec_pct_, resume_floors_, shop_cabinet_), in that agreed order.
	var at_oc := names.find("clinic_once_")
	t.check(at_oc > 0, "clinic_once_ is a HostRules._init parameter")
	t.eq(str(names.slice(at_oc + 1)), str(["rec_pct_", "resume_floors_", "shop_cabinet_", "with_skeletons_", "gone_mark_", "with_annex2_", "deep_pay_", "chase_share_", "assignments_", "rigger_near_", "nerve_recovery_", "solo_desk_", "solo_calm_", "resident_bursts_", "alone_ring_"]), "only RC1's three, SK1's with_skeletons_, NF1's gone_mark_, SK3's with_annex2_, PY4's two, BC1's assignments_ and AV7C's rigger_near_ (then NERVE3's nerve_recovery_ and DESK6's solo_desk_) follow clinic_once_")
	t.eq(names[at_oc - 1], "door_time_", "right after T6C's door_time_")
	var r := rules(1, {"clinic_once_": true})
	var s := r.prepare(Run.create_run("oc1", ids(2), Places.FULL))
	t.check(r.clinic_once and s.clinic_once, "passed by position as the last parameter: the prepared run has it")
	t.check(not rules(1, {}).prepare(Run.create_run("oc1", ids(2), Places.FULL)).clinic_once, "false in the same place: off")
	t.check(Run.with_clinic_once(Run.create_run("oc1", ids(2))).copy().clinic_once, "copy() keeps it")
	t.check(HostRules.clinic_once_by_arg(), "no clinic_once=0 on this command line: the rooms ask for it")
	HostRules.test_off = ["clinic_once"] as Array[String]
	t.check(not HostRules.clinic_once_by_arg(), "clinic_once=0: off")
	HostRules.test_off = [] as Array[String]
	for f: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		var src := FileAccess.get_file_as_string(f)
		var at := src.find("HostRules.clinic_once_by_arg()")
		t.check(at > 0 and at > src.find("HostRules.door_time_by_arg()") and at < src.find("HostRules.rec_pct_by_arg()"), "%s passes it after the doors' time (RC1's three follow)" % f)

# ---------------------------------------------------------------------------------------------
# 2. The order of floors.

func test_the_order_of_floors(t: T) -> void:
	var game := game_deck()
	var want := {0: 1, 1: 3, 2: 3, 3: 4, 4: 5, 5: 6, 6: 7, 7: 8, 8: 10, 9: 10, 13: 14, 14: 15, 15: 17, 16: 17}
	for d: int in want:
		t.eq(Places.next_depth(d, game, true), want[d], "on, the game's deck: the ride from floor %d stops at %d" % [d, want[d]])
		t.eq(Places.next_depth(d, Places.FULL, true), want[d] if d < 7 else d + 1, "on, the four places without cycles: from %d" % d)
	for d in range(0, 22):
		for deck: Array in [game, Places.FULL, Places.CLINIC_ONLY, Places.ORIENTATION_ONLY, [] as Array]:
			t.eq(Places.next_depth(d, deck, false), d + 1, "off: the ride from floor %d is one floor (deck %s)" % [d, str(deck)])
		for deck: Array in [Places.CLINIC_ONLY, Places.ORIENTATION_ONLY, [] as Array]:
			t.eq(Places.next_depth(d, deck, true), d + 1, "on, a deck that is not the game's: one floor from %d (%s)" % [d, str(deck)])
	t.eq(String(Places.place_at("oc1", 3, game)), "annex", "the floor the ride from the Clinic stops at is the Annex")
	t.eq(String(Places.place_at("oc1", 2, game)), "clinic", "the floor passed is the second Clinic (its number is kept)")

# ---------------------------------------------------------------------------------------------
# 3. Day 1 and day 2.

## A crew of two through day 1 (floor 1, the ride down, BANK on the next floor, bed) into day 2's first floor and its
## ride down, on the pure rules. Returns what was seen.
static func two_days(seed: String, once: bool) -> Dictionary:
	var got := {}
	var rig := DayRigLib.DayRig.new(seed, ids(2), true, game_deck())
	if once:
		rig.st = Run.with_clinic_once(rig.st)
	rig.st = Run.with_second_orderly(rig.st)
	got["d1_place"] = String(rig.st.plan.place)
	got["d1_orderlies"] = 1 + (1 if rig.st.orderly2 != null else 0)
	for id in rig.ids:
		rig.vote[id] = "down"
	if not rig.until(func(s: Run.RunState) -> bool: return s.depth != 1 and s.phase == &"arriving", 300.0):
		return got
	got["d1_next"] = rig.st.depth
	got["d1_next_place"] = String(rig.st.plan.place)
	got["d1_next_orderlies"] = 1 + (1 if rig.st.orderly2 != null else 0)
	# The second Orderly of floor 2 (with it off) is parked, as the first is: the rig only rides.
	rig.st = rig.st.copy()
	rig.st.orderly2 = null
	for id in rig.ids:
		rig.vote[id] = "bank"
	if rig.until_event("banked", 300.0).is_empty():
		return got
	if rig.until_event("newDay", 200.0).is_empty():
		return got
	got["d2_day"] = rig.st.day_index
	got["d2_depth"] = rig.st.depth
	got["d2_place"] = String(rig.st.plan.place)
	got["d2_orderlies"] = 1 + (1 if rig.st.orderly2 != null else 0)
	got["d2_id2"] = rig.st.entity_id2
	rig.st = rig.st.copy()
	rig.st.orderly2 = null
	for id in rig.ids:
		rig.vote[id] = "down"
	if not rig.until(func(s: Run.RunState) -> bool: return s.depth != 1 and s.phase == &"arriving", 300.0):
		return got
	got["d2_next"] = rig.st.depth
	got["d2_next_place"] = String(rig.st.plan.place)
	return got

func test_day_one_and_day_two(t: T) -> void:
	var on := two_days("oc1-days", true)
	t.eq(on.get("d1_place"), "clinic", "on: day 1 starts on the Clinic")
	t.eq(on.get("d1_orderlies"), 1, "on: day 1's Clinic has one Orderly")
	t.eq(on.get("d1_next"), 3, "on: day 1's ride from the Clinic stops on floor 3")
	t.eq(on.get("d1_next_place"), "annex", "on: floor 3 is the Annex")
	t.eq(on.get("d1_next_orderlies"), 1, "on: the Annex has its own resident, no second Orderly")
	t.eq(on.get("d2_day"), 2, "on: the next morning is day 2")
	t.eq(on.get("d2_depth"), 1, "on: day 2 starts on floor 1")
	t.eq(on.get("d2_place"), "clinic", "on: day 2 starts on the Clinic")
	t.eq(on.get("d2_orderlies"), 2, "on: day 2's Clinic has two Orderlies")
	t.eq(on.get("d2_id2"), "orderly2-1", "on: the second is its own resident of floor 1")
	t.eq(on.get("d2_next"), 3, "on: day 2's ride from the Clinic stops on the Annex too")
	t.eq(on.get("d2_next_place"), "annex", "on: day 2's floor 3 is the Annex")
	var off := two_days("oc1-days", false)
	t.eq(off.get("d1_orderlies"), 1, "off: day 1's Clinic has one Orderly")
	t.eq(off.get("d1_next"), 2, "off: the ride from floor 1 stops on floor 2")
	t.eq(off.get("d1_next_place"), "clinic", "off: floor 2 is the second Clinic")
	t.eq(off.get("d1_next_orderlies"), 2, "off: floor 2's Clinic has two Orderlies")
	t.eq(off.get("d2_orderlies"), 1, "off: day 2's floor 1 has one Orderly")
	t.eq(off.get("d2_next"), 2, "off: day 2's ride stops on floor 2")
	t.note("on: %s; off: %s" % [str(on), str(off)])

## One Orderly on floor 1 on day 1, two from orderly2.first_day; off, one every day.
func test_orderlies_by_day(t: T) -> void:
	for seed: String in ["oc1-o-a", "oc1-o-b", "oc1-o-c"]:
		t.eq([orderlies_on_floor_one(seed, 1, true), orderlies_on_floor_one(seed, 2, true), orderlies_on_floor_one(seed, 5, true)], [1, 2, 2], "%s on: Orderlies on floor 1 on days 1, 2 and 5" % seed)
		t.eq([orderlies_on_floor_one(seed, 1, false), orderlies_on_floor_one(seed, 2, false), orderlies_on_floor_one(seed, 5, false)], [1, 1, 1], "%s off: one Orderly on floor 1 every day" % seed)
		t.eq(orderlies_on_floor_one(seed, 2, true, {&"orderly2.first_day": 3.0}), 1, "%s on, first day 3: day 2 still has one" % seed)
		t.eq(orderlies_on_floor_one(seed, 3, true, {&"orderly2.first_day": 3.0}), 2, "%s on, first day 3: day 3 has two" % seed)

# ---------------------------------------------------------------------------------------------
# 4. Off, nothing changes.

## The inputs that ride a crew on: out onto the landing while the car is there or away (the first calls), on DOWN
## at boarding.
static func ride_inputs(s: Run.RunState, who: Array[String], bodies: Dictionary) -> Array[Run.PlayerInput]:
	var out: Array[Run.PlayerInput] = []
	for i in who.size():
		var id := who[i]
		var b: Move.Body = bodies.get(id, null)
		var call := false
		if not Run.at_home(s):
			match s.phase:
				&"unloading", &"away", &"coming":
					b = Run.car_body(s.car, -1.0, -0.5 + 0.5 * (i % 3))
					call = s.phase == &"away" and i == 0
				&"boarding":
					b = Run.car_body(s.car, 1.0 + 0.6 * (i % 4), 1.0)
		if b == null:
			for p in s.players:
				if p.id == id:
					b = p.body
		bodies[id] = b
		var inp := Run.PlayerInput.make(id, b, 1.65, 0.0, 0.0, 90.0, 70.0)
		inp.call = call
		out.append(inp)
	return out

## The run's digest every tick for `ticks` ticks (stepped through the rules' own step), and the depths it stood on.
static func drive(r: HostRules, s0: Run.RunState, ticks: int) -> Array:
	var s := s0
	var who: Array[String] = []
	for p in s.players:
		who.append(p.id)
	var bodies := {}
	var digests: Array[String] = []
	var depths: Array[int] = []
	for _k in ticks:
		var step := r.step(s, ride_inputs(s, who, bodies), DT)
		for e in step.events:
			if e["type"] == "rodeDown" or e["type"] == "doorsClosed":
				var bs: Dictionary = e.get("bodies", e.get("pushedOut", {}))
				for id: String in bs:
					bodies[id] = bs[id]
		s = step.state
		digests.append(PropO2.digest(s, step.events))
		if depths.is_empty() or depths[-1] != s.depth:
			depths.append(s.depth)
	return [digests, depths]

func test_off_nothing_changes(t: T) -> void:
	var flags := {"days_": true, "deal_": true}
	var ticks := 3600
	var a := rules_without_last(1, flags)
	var b := rules(1, flags)
	var ra: Array = drive(a, a.prepare(Run.create_run("oc1-off", ids(2), Places.FULL)), ticks)
	var rb: Array = drive(b, b.prepare(Run.create_run("oc1-off", ids(2), Places.FULL)), ticks)
	var same := 0
	for k in ticks:
		if ra[0][k] != rb[0][k]:
			break
		same += 1
	t.eq(same, ticks, "off: every tick of %d is the run made without the parameter (first difference at %d)" % [ticks, same])
	t.eq((rb[1] as Array).slice(0, 2), [1, 2], "off: the car's first stop is floor 2 (%s)" % str(rb[1]))
	# On, a ride that does not leave the Clinic: from floor 3, tick for tick the run with it off.
	var c := rules(3, flags)
	var d := rules(3, flags.merged({"clinic_once_": true}))
	var rc: Array = drive(c, c.prepare(Run.create_run("oc1-off3", ids(2), Places.FULL)), ticks)
	var rd: Array = drive(d, d.prepare(Run.create_run("oc1-off3", ids(2), Places.FULL)), ticks)
	same = 0
	for k in ticks:
		if rc[0][k] != rd[0][k]:
			break
		same += 1
	t.eq(same, ticks, "on, from floor 3: every tick of %d is the run with it off (first difference at %d)" % [ticks, same])
	t.eq((rd[1] as Array).slice(0, 2), [3, 4], "on, from floor 3: the car's first stop is floor 4 (%s)" % str(rd[1]))
	# And on, from floor 1, the same crew stops on floor 3.
	var e := rules(1, flags.merged({"clinic_once_": true}))
	var re: Array = drive(e, e.prepare(Run.create_run("oc1-off", ids(2), Places.FULL)), ticks)
	t.eq((re[1] as Array).slice(0, 2), [1, 3], "on, from floor 1: the car's first stop is floor 3 (%s)" % str(re[1]))

# ---------------------------------------------------------------------------------------------
# 5. The Express card.

func test_express_is_not_dealt(t: T) -> void:
	var game := game_deck()
	var seen_off := 0
	for d in range(1, 22):
		for k in 30:
			var seed := "oc1-x%d" % k
			t.check(not Deal.express_safe(seed, d, game, true), "on: Express is never safe on the ride from %d (%s)" % [d, seed])
			t.check(not Deal.eligible(null, seed, d, game, true).has(&"express"), "on: Express is not in the cards from %d (%s)" % [d, seed])
			for day: int in [1, 2, 3]:
				var c := Deal.draw(null, seed, day, d, game, true)
				t.check(c != &"express" and c != &"express_awake", "on: the ride from %d on day %d never deals Express (%s)" % [d, day, seed])
			if Deal.express_safe(seed, d, game, false):
				seen_off += 1
				t.check(Places.local_depth(d, game) == 1, "off: Express only on the ride from a cycle's first floor (%d)" % d)
	t.check(seen_off > 0, "off: Express is still dealt (%d rides)" % seen_off)
	t.eq(Deal.arrival_depth(null, 1, game, true), 3, "on: with no card the ride from 1 stops on 3")
	t.eq(Deal.arrival_depth(null, 1, game, false), 2, "off: with no card the ride from 1 stops on 2")
	t.eq(Deal.arrival_depth(null, 1), 2, "the old call: one floor")

# ---------------------------------------------------------------------------------------------
# 6. The day quota.

## A plain crew of `n` with days, the floor quota and the day lock: on each floor it records exactly that floor's
## quota, votes DOWN on floor 1 and BANK on the next stop. Returns [stop depth, day quota, earned, events by type].
static func plain_day(seed: String, n: int, once: bool) -> Array:
	var rig := DayRigLib.DayRig.new(seed, ids(n), true, game_deck())
	rig.st = Run.with_day_lock(Run.with_quota(rig.st))
	if once:
		rig.st = Run.with_clinic_once(rig.st)
	for id in rig.ids:
		rig.vote[id] = "down"
	var quota := Run.day_quota_now(rig.st)
	for stop in 2:
		if not rig.until(func(s: Run.RunState) -> bool: return s.phase == &"away", 200.0):
			return [rig.st.depth, quota, rig.st.day_earned, {"stuck": "away"}]
		rig.st = DayRigLib.record(rig.st, "p0", float(rig.st.floor_needed), "plain-%d" % stop)
		if stop == 1:
			for id in rig.ids:
				rig.vote[id] = "bank"
		var from := rig.st.depth
		var types := {}
		var stop_depth := from
		var earned := rig.st.day_earned
		for _k in roundi(240.0 / DT):
			var r := rig.step()
			for e in r.events:
				types[String(e["type"])] = e
			if stop == 0 and rig.st.depth != from and rig.st.phase == &"arriving":
				break
			if stop == 1 and (types.has("banked") or types.has("bankRefused")):
				break
		if stop == 1:
			return [stop_depth, quota, earned, types]
	return [rig.st.depth, quota, rig.st.day_earned, {}]

func test_a_plain_crew_meets_day_one(t: T) -> void:
	var seeds := 3 if t.quick else 10
	var crews: Array[int] = [1, 2, 4]
	if not t.quick:
		crews = [1, 2, 3, 4, 6, 8] as Array[int]
	var runs := 0
	var lines: Array[String] = []
	for n: int in crews:
		for k in seeds:
			var seed := "oc1-q%d-%d" % [n, k]
			var got: Array = plain_day(seed, n, true)
			var types: Dictionary = got[3]
			t.eq(got[0], 3, "%s, crew %d: the second stop is floor 3" % [seed, n])
			t.check(types.has("banked") and not types.has("bankRefused"), "%s, crew %d: BANK on floor 3 is not refused (earned %.0f of %d; %s)" % [seed, n, float(got[2]), int(got[1]), str(types.keys())])
			var ended: Dictionary = types.get("dayEnded", {}).get("result", {})
			t.eq(str(ended.get("kind", "")), "made", "%s, crew %d: day 1 is made" % [seed, n])
			runs += 1
			if k == 0:
				lines.append("crew %d: day quota %d, earned %.0f by floor 3" % [n, int(got[1]), float(got[2])])
	# The same plain crew with it off banks on floor 2, as before.
	var old: Array = plain_day("oc1-q-off", 2, false)
	t.eq(old[0], 2, "off: the second stop is floor 2")
	t.check((old[3] as Dictionary).has("banked"), "off: BANK on floor 2 is made")
	t.note("%d plain day-1 runs, every one banked on floor 3; %s" % [runs, "; ".join(lines)])
	# The arithmetic for every crew: floor 1's and floor 3's quotas cover day 1's quota (floor 3's alone does).
	for n in range(1, 9):
		var q1 := Run.floor_quota(1, n)
		var q3 := Run.floor_quota(3, n)
		var day1 := Day.quota_for(0, n, Run.DAY_FLOOR_QUOTA)
		t.check(q3 >= day1 and q1 + q3 >= day1, "crew %d: floor 1 (%d) and floor 3 (%d) cover day 1's quota (%d)" % [n, q1, q3, day1])

# ---------------------------------------------------------------------------------------------
# 7. The screens, over a delayed link, and a late joiner.

func test_screens_show_where_the_car_goes(t: T) -> void:
	var seed := "oc1-net"
	var who := ids(2)
	var net := Transport.MemoryNetwork.new("%s:net" % seed)
	var r := rules(1, {"days_": true, "clinic_once_": true})
	var host := Host.new(net.connect_peer("host"), seed, who, 0.0, Callable(r, "prepare"), Callable(r, "step"))
	var clients: Array[Client] = []
	var link := Transport.LinkConfig.make(0.2)
	for id in who:
		var tr := net.connect_peer(id)
		net.set_link("host", id, link)
		net.set_link(id, "host", link)
		clients.append(Client.new(tr, "host", id, 0.0))
		# As the room's client sets it (net/room_client.gd, net/local_room.gd): the run's deck.
		clients[-1].floor_deck = r.deck
	var g := [0.0]
	var step := func(seconds: float, list: Array[Client], each: Callable) -> void:
		for _k in roundi(seconds / DT):
			g[0] += DT
			net.now = g[0]
			host.update(g[0])
			for c in list:
				c.receive(g[0])
			for c in list:
				var lf := Client.LocalFrame.new()
				var me: Run.RunPlayer = null
				for p in host.state.players:
					if p.id == c.name:
						me = p
				lf.body = me.body if me != null else Move.Body.make(0.0, 0.0, 0, 0.0)
				c.frame(g[0], lf)
			each.call()
	step.call(2.0, clients, func() -> void: pass)
	# Everyone aboard and the car leaves floor 1.
	var s := host.state.copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		np.aboard = true
		np.body = Run.car_body(s.car, 1.0, 0.0)
		players.append(np)
	s.players = players
	var ev: Array[Dictionary] = []
	Run._ride_down(s, players, {"p0": true, "p1": true}, s.t, ev)
	s.players = players
	host.state = s
	t.eq(Run.next_depth(host.state), 3, "the host's car is bound for floor 3")
	var all: Array[Client] = clients.duplicate()
	var late: Array = [null]
	var late_phase := [""]
	var riding_seen := [0]
	var wrong: Array[String] = []
	var shown := {}
	var check := func() -> void:
		for c in all:
			var w: Variant = c.latest
			if not w is Dictionary or str((w as Dictionary).get("phase", "")) != "riding" or int((w as Dictionary)["depth"]) != 1:
				continue
			riding_seen[0] += 1
			var to := Main.ride_next(w, 1)
			if to != 3:
				wrong.append("%s at %.2f: next %d" % [c.name, g[0], to])
			var plan := Session.plan_for(str(c.seed), to, c.floor_deck, c.garden_dense)
			if String(plan.place) != "annex":
				wrong.append("%s: the sheet is for the %s" % [c.name, plan.place])
			for k: float in [0.0, 0.2, 0.5, 0.8, 1.0]:
				shown["%.1f" % k] = Main.ride_floor(1, to, k)
	var joined := func() -> void:
		check.call()
		if late[0] == null and g[0] >= 3.0:
			var tr := net.connect_peer("late")
			net.set_link("host", "late", link)
			net.set_link("late", "host", link)
			late[0] = Client.new(tr, "host", "late", g[0])
			(late[0] as Client).floor_deck = r.deck
			late_phase[0] = String(host.state.phase)
			all.append(late[0])
	step.call(30.0, all, joined)
	t.eq(wrong, [] as Array[String], "every client, every snapshot of the ride: the indicator and the sheet name floor 3, the Annex")
	t.check(riding_seen[0] > 20, "not vacuous: %d riding snapshots checked" % riding_seen[0])
	t.eq(shown, {"0.0": 1, "0.2": 1, "0.5": 2, "0.8": 3, "1.0": 3}, "the indicator: floor 1, the floor passed for a third of the ride, then floor 3")
	t.check(host.state.depth == 3 and host.state.phase != &"riding", "the car stopped on floor 3 (%d, %s)" % [host.state.depth, host.state.phase])
	for c in all:
		t.eq(int((c.latest as Dictionary)["depth"]), 3, "%s's screen is on floor 3" % c.name)
		t.eq(c.local_depth, 3, "%s builds floor 3" % c.name)
		t.check((c.latest as Dictionary).get("next") == null, "%s: on the Annex nothing is sent (the next ride is one floor)" % c.name)
	t.eq(late_phase[0], "riding", "the late joiner connected while the car was passing floor 2")
	var in_run := false
	for p in host.state.players:
		if p.id == "late":
			in_run = true
	t.check(in_run, "the late joiner is in the run on floor 3")
	# With the flag off nothing is sent: a host without it never puts "next" in a snapshot.
	var r0 := rules(1, {"days_": true})
	var s0 := r0.prepare(Run.create_run(seed, who))
	var ps0: Array[Run.RunPlayer] = s0.players.duplicate()
	Run._ride_down(s0, ps0, {"p0": true, "p1": true}, s0.t, ev)
	s0.players = ps0
	var net0 := Transport.MemoryNetwork.new("%s:net0" % seed)
	var host0 := Host.new(net0.connect_peer("host"), seed, who, 0.0, Callable(r0, "prepare"), Callable(r0, "step"))
	host0.state = s0
	t.check(host0.world(true).get("next") == null, "off: the snapshot carries no next floor")
	t.eq(Main.ride_next(host0.world(true), 1), 2, "off: the screens' next floor is floor 2")
	# The car held by the terminal (K2): the floor left while held; once it moves it counts past floor 2 like a plain
	# ride; a one-floor ride (flag off) shows the next floor at once, as before.
	var held := {}
	for k: float in [0.0, 0.5, 1.0]:
		held["held %.1f" % k] = Main.held_ride_floor(1, 3, true, k)
		held["moving %.1f" % k] = Main.held_ride_floor(1, 3, false, k)
		held["one floor %.1f" % k] = Main.held_ride_floor(1, 2, false, k)
	t.eq(held, {"held 0.0": 1, "held 0.5": 1, "held 1.0": 1, "moving 0.0": 1, "moving 0.5": 2, "moving 1.0": 3,
		"one floor 0.0": 2, "one floor 0.5": 2, "one floor 1.0": 2}, "the held car's indicator passes floor 2 once it moves")

# ---------------------------------------------------------------------------------------------
# 8. The host's floor picker.

func test_the_picker_still_offers_the_two_orderly_clinic(t: T) -> void:
	var game := game_deck()
	var labels := {}
	for c: Dictionary in Main.move_choices("oc1-pick", game, 1):
		labels[c["id"]] = c["label"]
	t.eq(labels.get("2"), "FLOOR 2 - %s" % Main.playtest_area(&"clinic"), "the picker offers floor 2, a Clinic")
	var r := rules(1, {"days_": true, "second_orderly_": true, "clinic_once_": true}, true)
	var s := r.prepare(Run.create_run("oc1-pick", ids(2), Places.FULL))
	t.check(s.orderly2 == null, "day 1, floor 1: one Orderly")
	var ev: Array[Dictionary] = []
	var moved := HostMove.apply(s, 2, s.t, ev, "host")
	t.eq(moved.depth, 2, "the host's move goes to floor 2")
	t.eq(String(moved.plan.place), "clinic", "floor 2 is a Clinic")
	t.check(moved.orderly2 != null, "with two Orderlies")
	t.eq(Run.next_depth(moved), 3, "and its ride stops on the Annex")
