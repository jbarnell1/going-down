# PY4, friends share the Annex's chase (sim/run.gd "PY4", _share_chase; net/host_rules.gd chase_share). The owner,
# 26 Dec, asked whether friends who stay close to the chased player should share the pay for the chase: "Yes, share it".
# Proved here, with the whole run's own ticks on real Annex floors:
#   1. Off unless asked, only where the Temp chases; the game's rooms ask for it; off, a friend records nothing.
#   2. A friend near enough, up, with the instrument out records the chase, at the same part as the chased player, and
#      the crew's total of every tick is what it was: 1, 2 or 7 friends, one repeat, one slip, one chase's most.
#   3. Too far, instrument away, down, in the car, in a hide: no part. The chased player's instrument away: no pay at all.
#   4. Company ends the chase as it always did, so sharing it needs a friend out of sight and more than 8 m off.
#   5. The host's distance (annex.share_reach) is what decides.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Instr = preload("res://sim/instrument.gd")
const Lonely = preload("res://sim/lonely.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Settings = preload("res://sim/settings.gd")
const HostRules = preload("res://net/host_rules.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const EF = preload("res://tests/prop_economy_fix.gd")

const DT := 0.05

## An Annex floor with the Temp running at p0 from a few metres off, and spots for the others: `near` (9 to 13.5 m from
## p0, no company), `far` (15 to 22 m, no company) and `close` (under 8 m: company).
class Scene:
	var s: Run.RunState
	var at := {}
	var near: Array[Move.Body] = []
	var far: Move.Body = null
	var close: Move.Body = null
	var ok := false

	func _init(seed_: String, crew: int, share: bool, tuning := {}, fair := false) -> void:
		s = HostRules.new(true, 3, Places.with_annex2(Places.FULL)).prepare(Run.create_run(seed_, EF._ids(crew), Places.FULL, false, true, true))
		s = Run.with_lonely(s)
		if fair:
			s = Run.with_fair_pay(s)
		if share:
			s = Run.with_chase_share(s)
		if not tuning.is_empty():
			s = Run.with_tuning(s, tuning)
		s.phase = &"away"
		var cells: Array[Floor.Pos] = []
		for z in s.plan.height:
			for x in s.plan.width:
				if Floor.is_walkable(s.plan, 0, x, z):
					cells.append(Floor.Pos.make(0, x, z))
		for i in range(0, cells.size(), 7):
			var p0 := Lonely.Person.make("p0", Move.body_at_cell(s.plan, cells[i]), 1.65, true)
			if Run.in_car(s.car, p0.body):
				continue
			var from: Move.Body = null
			near = []
			far = null
			close = null
			for c in cells:
				var b := Move.body_at_cell(s.plan, c)
				if Run.rect_distance(s.car.rect, b.x, b.z) < 1.0:
					continue
				var d := Instr.feet_distance(b, p0.body)
				var other := Lonely.Person.make("x", b, 1.65, true)
				if d >= 6.0 and d <= 8.0:
					var o := s.orderly.copy()
					o.body = b
					if from == null and Lonely.line_to(s.plan, o, p0):
						from = b
					elif close == null:
						close = b
				elif d >= 9.0 and d <= 13.5 and near.size() < 7 and not Lonely.company(s.plan, p0, other):
					near.append(b)
				elif d >= 15.0 and d <= 22.0 and far == null and not Lonely.company(s.plan, p0, other):
					far = b
			if from != null and near.size() == 7 and far != null and close != null:
				ok = true
				var o := s.orderly.copy()
				o.body = from
				o.mode = &"hunting"
				o.lonely_phase = &"chase"
				o.lonely_target = "p0"
				o.target_id = "p0"
				s.orderly = o
				at["p0"] = p0.body
				for k in range(1, crew):
					at["p%d" % k] = far
				return

	## The run for `seconds`: {rates: [{id: rate} a tick], values: {id: readings' worth}, slips, closed, ended, needles}.
	func play(seconds: float, down_instr := {}) -> Dictionary:
		var out := {"rates": [], "values": {}, "slips": [], "ended": [], "caught": 0, "shown": []}
		for _i in roundi(seconds / DT):
			var ins: Array[Run.PlayerInput] = []
			for p in s.players:
				var i := Run.PlayerInput.make(p.id, at[p.id], 1.65, 0.0, 0.0, 90.0, 70.0)
				i.raised = not down_instr.has(p.id)
				ins.append(i)
			var r := Run.step_run(s, ins, DT)
			s = r.state
			var rates := {}
			var shown := {}
			for m in s.crew.members:
				rates[m.id] = m.instrument.rate
				shown[m.id] = m.instrument.current.shown if m.instrument.current != null else 0.0
			out.rates.append(rates)
			out.shown.append(shown)
			for e in r.events:
				match str(e["type"]):
					"readingClosed": out["values"][e["playerId"]] = float(out["values"].get(e["playerId"], 0.0)) + float(e["value"])
					"slip": out["slips"].append(e["playerId"])
					"chaseEnded": out["ended"].append(e["why"])
					"caught", "downed": out["caught"] += 1
		return out

static func _sum(d: Dictionary) -> float:
	var n := 0.0
	for id: String in d:
		n += float(d[id])
	return n

static func _seeds(t: T) -> Array:
	return ["py4-chase-0", "py4-chase-1"] if t.quick else ["py4-chase-0", "py4-chase-1", "py4-chase-2", "py4-chase-3", "py4-chase-4", "py4-chase-5"]

# ---------------------------------------------------------------------------------------------

func test_off_unless_asked_for(t: T) -> void:
	t.check(not HostRules.new(true, 3).chase_share and not Run.create_run("py4", EF._ids(2)).chase_share, "a run made as before: off")
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	var at := names.find("chase_share_")
	t.eq(names[at - 1], "deep_pay_", "HostRules._init: chase_share_ comes after deep_pay_")
	for lonely: bool in [true, false]:
		var args: Array = [true, 3, Places.FULL]
		while args.size() <= at:
			var n := names[args.size()]
			args.append([] if n == "dangers_" else (lonely if n == "lonely_" else n == "chase_share_"))
		var r: HostRules = Callable(HostRules, "new").callv(args)
		var s := r.prepare(Run.create_run("py4", EF._ids(2), Places.FULL))
		t.eq([r.chase_share, s.chase_share, s.copy().chase_share], [lonely, lonely, lonely], "asked for by position, lonely %s" % lonely)
	var saved := Session.deck
	for row: Array in [[Places.FULL, "", true], [Places.FULL, "chase_share", false], [Places.CLINIC_ONLY, "", false]]:
		Session.deck = row[0]
		var off: Array[String] = []
		if row[1] != "":
			off.append(row[1])
		HostRules.test_off = off
		var room := LocalRoom.new()
		room.open_local("py4-share", "ANA", false)
		room.start_run()
		HostRules.test_off = [] as Array[String]
		t.eq(room.host.state.chase_share, row[2], "alone, %d places%s" % [(row[0] as Array).size(), "" if row[1] == "" else ", started with chase_share=0"])
		room.leave()
	Session.deck = saved
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.chase_share_by_arg()"), "server/room.gd asks for it")

func test_off_only_the_chased_is_paid(t: T) -> void:
	for sd: String in _seeds(t):
		var c := Scene.new(sd, 3, false)
		if not t.check(c.ok, "%s: the scene is set" % sd):
			continue
		c.at["p1"] = c.near[0]
		var r := c.play(1.2)
		var got := 0.0
		for rates: Dictionary in r.rates:
			got += rates["p0"]
			t.eq([rates["p1"], rates["p2"]], [0.0, 0.0], "%s: off, a friend records nothing" % sd)
		t.check(got > 0.0, "%s: and the chased player is paid" % sd)
		t.eq(c.s.chase_with, [] as Array[String], "%s: nobody shares" % sd)

func test_the_same_pay_split_evenly(t: T) -> void:
	for sd: String in _seeds(t):
		for friends: int in [1, 2, 7]:
			var crew := friends + 1
			var was := Scene.new(sd, crew, false)
			var now := Scene.new(sd, crew, true)
			if not t.check(was.ok and now.ok, "%s: the scene is set" % sd):
				continue
			for k in friends:
				was.at["p%d" % (k + 1)] = was.near[k]
				now.at["p%d" % (k + 1)] = now.near[k]
			# Until it has them, and the readings have closed.
			var a := was.play(5.0)
			var b := now.play(5.0)
			var shared := 0
			var uneven := ""
			for i in (a.rates as Array).size():
				var ra: Dictionary = a.rates[i]
				var rb: Dictionary = b.rates[i]
				if absf(_sum(ra) - _sum(rb)) > 1e-6 * maxf(1.0, _sum(ra)) and uneven == "":
					uneven = "tick %d: %s, was %s" % [i, rb, ra]
				if _sum(rb) > 0.0:
					shared += 1
					for id: String in rb:
						if absf(float(rb[id]) - float(rb["p0"])) > 1e-9 and uneven == "":
							uneven = "tick %d: %s" % [i, rb]
			t.eq(uneven, "", "%s, %d friends: every tick pays the crew what it did, in even parts" % [sd, friends])
			t.check(shared > 10, "%s: over %d ticks" % [sd, shared])
			t.check(absf(_sum(a["values"]) - _sum(b["values"])) < 0.01 and (b["values"] as Dictionary).size() == crew, "%s: the readings hold %.1f between %d, one held %.1f" % [sd, _sum(b["values"]), (b["values"] as Dictionary).size(), _sum(a["values"])])
			t.check(absf(now.s.floor_earned - was.s.floor_earned) < 0.01, "%s: the floor counts the same" % sd)
			t.eq(now.s.crew.repeats, was.s.crew.repeats, "%s: and it is one repeat, not %d" % [sd, crew])
			t.eq([a["slips"], b["slips"]], [["p0"], ["p0"]], "%s: one slip, the chased player's" % sd)
			t.eq(a["ended"], b["ended"], "%s: the chase went as it did" % sd)
			# What each needle shows is what each is paid.
			var last: Dictionary = b.shown[20]
			t.check(float(last["p1"]) > 0.0 and absf(float(last["p1"]) - float(last["p0"])) < 1e-6, "%s: each needle shows its own part" % sd)

func test_who_takes_no_part(t: T) -> void:
	for sd: String in _seeds(t):
		for why: String in ["far", "away", "down", "car", "chased away"]:
			var c := Scene.new(sd, 2, true)
			if not t.check(c.ok, "%s: the scene is set" % sd):
				continue
			c.at["p1"] = c.near[0]
			var lowered := {}
			match why:
				"far": c.at["p1"] = c.far
				"away": lowered = {"p1": true}
				"chased away": lowered = {"p0": true}
				"down":
					var events: Array[Dictionary] = []
					c.s.players[1].body = c.near[0]
					Run._go_down(c.s, c.s.players, 1, c.s.t, &"catch", events)
				"car":
					# Whoever is in the car records nothing where the car waits, however near.
					c.s = Run.with_car_waits(c.s)
					c.at["p1"] = Run.car_body(c.s.car, 1.0, 0.0)
					c.s = Run.with_tuning(c.s, {&"annex.share_reach": 1000.0})
					if Lonely.company(c.s.plan, Lonely.Person.make("p0", c.at["p0"], 1.65, true), Lonely.Person.make("p1", c.at["p1"], 1.65, false)):
						continue
			var r := c.play(1.0, lowered)
			var p0 := 0.0
			var p1 := 0.0
			for rates: Dictionary in r.rates:
				p0 += rates["p0"]
				p1 += rates["p1"]
			t.eq(p1, 0.0, "%s, %s: the friend has no part" % [sd, why])
			t.eq(p0 > 0.0, why != "chased away", "%s, %s: the chased player %s" % [sd, why, "has nothing to share" if why == "chased away" else "is paid all of it"])
		# In a hide (sim/run.gd _in_hide): the same spot, no part.
		var h := Scene.new(sd, 2, true)
		if h.ok:
			h.at["p1"] = h.near[0]
			var ticks: Array[Instr.EntityTick] = []
			var holders: Array[Instr.CrewPlayer] = []
			for id: String in ["p0", "p1"]:
				h.s.crew = Instr.set_raised(h.s.crew, id, true)
				holders.append(Instr.CrewPlayer.make(id, h.at[id], true))
			for hid: bool in [false, true]:
				var et := Instr.EntityTick.make(h.s.entity_id, &"lonely", h.s.orderly, h.s.orderly, [])
				et.acting = true
				et.holders = {"p0": true}
				ticks = [et]
				if hid:
					var hs := Run.Hiding.HidingState.new()
					var hp := Run.Hiding.HidePlayer.new()
					hp.id = "p1"
					hp.phase = &"inside"
					hs.players = [hp] as Array[Run.Hiding.HidePlayer]
					h.s.hiding = hs
				Run._share_chase(h.s, ticks, holders)
				t.eq((et.holders as Dictionary).size(), 1 if hid else 2, "%s: %s" % [sd, "in a hide: no part" if hid else "beside it: a part"])

func test_company_still_ends_it(t: T) -> void:
	t.check(Run.CHASE_SHARE_REACH > Lonely.COMPANY_NEAR and Settings.row(&"annex.share_reach").lo > Lonely.COMPANY_NEAR, "the share reaches further (%.0f m, never under %.0f) than the company that ends a chase (%.0f m)" % [Run.CHASE_SHARE_REACH, Settings.row(&"annex.share_reach").lo, Lonely.COMPANY_NEAR])
	for sd: String in _seeds(t):
		var c := Scene.new(sd, 2, true)
		if not t.check(c.ok, "%s: the scene is set" % sd):
			continue
		c.at["p1"] = c.near[0]
		var a := c.play(0.5)
		t.eq([a["ended"], a["caught"]], [[], 0], "%s: a friend round the corner shares and it runs on" % sd)
		c.at["p1"] = c.close
		var b := c.play(0.1)
		t.eq([b["ended"], b["caught"]], [["company"], 0], "%s: they step in, and it gives up" % sd)
		t.eq(_sum(b.rates[-1]), 0.0, "%s: and nobody is paid for that" % sd)

## The slip is the chased player's, also when a friend stands before them in the crew's list.
func test_the_slip_is_the_chased_players(t: T) -> void:
	for sd: String in _seeds(t):
		var c := Scene.new(sd, 2, true)
		if not t.check(c.ok, "%s: the scene is set" % sd):
			continue
		c.at["p1"] = c.near[0]
		c.s.crew.members.reverse()
		t.eq(c.s.crew.members[0].id, "p1", "%s: the friend is first in the list" % sd)
		var r := c.play(0.5)
		t.check(float(r.rates[5]["p1"]) > 0.0, "%s: and shares" % sd)
		t.eq(r["slips"], ["p0"], "%s: one slip, the chased player's" % sd)

## A caught player drops their tape; the friend's part is on the friend's own.
func test_the_friends_part_outlives_a_catch(t: T) -> void:
	for sd: String in _seeds(t):
		var c := Scene.new(sd, 2, true)
		if not t.check(c.ok, "%s: the scene is set" % sd):
			continue
		c.at["p1"] = c.near[0]
		c.s.downs = false  # Out at once, so the tape falls there and then.
		var r := c.play(4.5)
		t.eq(r["caught"] > 0, true, "%s: it has them" % sd)
		var lost := 0.0
		for f in c.s.crew.floor:
			lost += f.tape.total
		var kept := Instr.member(c.s.crew, "p1").tape.total
		t.check(kept > 0.0 and absf(kept - lost) < 0.05 * kept, "%s: %.0f on the carpet, %.0f still on the friend's tape" % [sd, lost, kept])

## PAY2's most for one chase is for them all together.
func test_one_chase_is_good_for_the_same(t: T) -> void:
	var total := {}
	for friends: int in [0, 1, 3]:
		var c := Scene.new("py4-chase-0", 4, friends > 0, {}, true)
		if not t.check(c.ok, "the scene is set"):
			return
		var holders: Array[Instr.CrewPlayer] = []
		for k in 4:
			c.s.crew = Instr.set_raised(c.s.crew, "p%d" % k, true)
			holders.append(Instr.CrewPlayer.make("p%d" % k, c.at["p0"] if k == 0 else (c.near[k] if k <= friends else c.far), true))
		var paid := 0.0
		for _i in roundi(200.0 / DT):
			var et := Instr.EntityTick.make(c.s.entity_id, &"lonely", c.s.orderly, c.s.orderly, [])
			et.acting = true
			et.holders = {"p0": true}
			Run._chase_pay(c.s, et, c.s.players, "p0")
			if c.s.chase_share:
				Run._share_chase(c.s, [et] as Array[Instr.EntityTick], holders)
			c.s.crew = Run._crew_tick(c.s, holders, [et] as Array[Instr.EntityTick], DT).crew
			Run._note_chase(c.s, DT)
			for m in c.s.crew.members:
				paid += m.instrument.rate * DT * Run.pay_multiplier(c.s)
		total[friends] = paid
		for k in friends + 1:
			t.check(absf(c.s.crew.members[k].instrument.tick_hz - Instr.TICK_REST_HZ) < 0.1, "%d friends: spent, p%d's ticks once a second (%.2f)" % [friends, k, c.s.crew.members[k].instrument.tick_hz])
	t.check(absf(total[1] - total[0]) < 0.001 * total[0] and absf(total[3] - total[0]) < 0.001 * total[0], "one chase: %.0f alone, %.0f with one friend, %.0f with three" % [total[0], total[1], total[3]])

func test_the_hosts_distance_decides(t: T) -> void:
	for sd: String in _seeds(t):
		for reach: float in [9.0, 14.0, 24.0]:
			for spot: String in ["near", "far"]:
				var c := Scene.new(sd, 2, true, {&"annex.share_reach": reach})
				if not t.check(c.ok, "%s: the scene is set" % sd):
					continue
				c.at["p1"] = c.near[0] if spot == "near" else c.far
				var d := Instr.feet_distance(c.at["p1"], c.at["p0"])
				var r := c.play(0.5)
				t.eq(float(r.rates[5]["p1"]) > 0.0, d <= reach, "%s: %.1f m off, a reach of %.0f" % [sd, d, reach])
