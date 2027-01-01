# SK3: the Annex's second layout (sim/annex_wings.gd, "the wings"). What its own rules are:
#   1. off, not one byte of any floor changes, whatever else is on; on, a floor drawn the old way is still that very floor;
#   2. the seed draws the layout, about half and half, the same on the host, on every screen and in a run begun or
#      ridden as the game does it;
#   3. a floor on it keeps every guarantee the lattice gives: all of it walkable from the lift and back, every hall on a
#      way round, blocks open on two sides, the same rooms again and again, the lift's car zone clear, at most 80 rooms;
#   4. it is walked another way (it has no lattice, and hardly a crossroads), and is about as big, as long a walk, as far
#      to see across and as near to a hide;
#   5. the dangers, the breakers and the drawers are found on it as often;
#   6. nobody can lead the resident round it for longer, and nobody running for the lift is caught more often.
# That it also keeps the rules of furniture, hides, drawers and dressing is checked by those tests' own functions, run once
# more on it (test_the_other_rules_hold_on_it).
extends RefCounted

@warning_ignore_start("integer_division")

const T = preload("res://tests/t.gd")
const Annex = preload("res://sim/annex.gd")
const Wings = preload("res://sim/annex_wings.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Hides = preload("res://sim/hides.gd")
const Findables = preload("res://sim/findables.gd")
const Furniture = preload("res://sim/furniture.gd")
const HostRules = preload("res://net/host_rules.gd")
const RoomClient = preload("res://net/room_client.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Level = preload("res://client/level.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const PropAnnex = preload("res://tests/prop_annex.gd")
const PropHides = preload("res://tests/prop_hides.gd")
const PropFurniture = preload("res://tests/prop_furniture.gd")
const PropFindables = preload("res://tests/prop_findables.gd")
const PropPlaces = preload("res://tests/prop_places.gd")
const PropBreakers = preload("res://tests/prop_breakers.gd")
const Plans = preload("res://tests/plans.gd")
const Sk = preload("res://tests/prop_skeletons.gd")
const LightPairs = preload("res://tests/test_light_pairs.gd")
const PerfBudgets = preload("res://tests/test_perf_budgets.gd")
const FloorDress = preload("res://tests/test_annex_floor_dress.gd")
const Waits = preload("res://tests/waits.gd")

const BOTH: Array[StringName] = [&"lattice", &"wings"]
## The floors with an Annex the game has, and the depths its generator is tested at.
const DEPTHS: Array[int] = [1, 2, 3, 4]

static func seeds_of(t: T) -> int:
	return 10 if t.quick else 200

static func wings(sd: String, depth: int) -> Floor.FloorPlan:
	return Annex.generate_annex(sd, depth, Annex.WINGS)

## Runs `test` with every Annex laid as `kind`, and leaves nothing of it behind in the other tests' stores of floors.
static func laid_as(kind: StringName, test: Callable) -> void:
	var stores: Array[Dictionary] = [PropAnnex._cache, PropHides._cache, PropFurniture._cache, PropFindables._cache]
	var kept := stores.map(func(d: Dictionary) -> Dictionary: return d.duplicate())
	for d in stores:
		d.clear()
	Annex.test_layout = kind
	Plans.annex_only = true
	test.call()
	Plans.annex_only = false
	Annex.test_layout = &""
	for k in stores.size():
		stores[k].clear()
		stores[k].merge(kept[k])

# ---------------------------------------------------------------------------------------------
# 1. Off.

func test_off_nothing_changes(t: T) -> void:
	var annexes := 0
	var kept := 0
	var both := Places.with_skeletons(Places.FULL)
	for i in seeds_of(t):
		var sd := "seed-%d" % i
		var today := Sk.bytes_of(Annex.generate_annex(sd, 3))
		t.check(not today.contains("skeleton") and not today.contains("suites"), "%s: a floor made as before says nothing of layouts" % sd)
		for deck: Array[StringName] in [Places.FULL, both]:
			t.check(Sk.bytes_of(Places.generate(sd, 3, deck)) == today, "%s: without the marker, the floor it was (the Clinic's second layout on: %s)" % [sd, deck == both])
		annexes += 1
		if Annex.layout_for(sd, 3) == Annex.LATTICE:
			kept += 1
			t.check(Sk.bytes_of(Places.generate(sd, 3, Places.with_annex2(both))) == today, "%s: with it, a lattice is still that very floor" % sd)
	t.check(kept > 0 and kept < annexes, "lattices drawn with the marker on were compared (%d of %d)" % [kept, annexes])
	var with_ := Places.with_annex2(both)
	for sd: String in ["a", "b", "c"]:
		for depth in range(1, 15):
			var place := Places.place_at(sd, depth, both)
			t.eq(Places.place_at(sd, depth, with_), place, "%s/%d: the marker moves no place" % [sd, depth])
			if place != Places.ANNEX and depth <= 5:
				t.eq(Sk.bytes_of(Places.generate(sd, depth, with_)), Sk.bytes_of(Places.generate(sd, depth, both)), "%s/%d: nor any other place's floor (%s)" % [sd, depth, place])

func test_the_flag(t: T) -> void:
	var plain := HostRules.new(true, 1, Places.FULL)
	t.check(not plain.with_annex2 and not plain.deck.has(Places.ANNEX2), "HostRules: off unless asked")
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	t.eq(names[-10], "with_annex2_", "before RB1, the last parameter of HostRules._init but PY4's deep_pay_ and chase_share_ BC1's assignments_, AV7C's rigger_near_ and NERVE3's nerve_recovery_ (then DESK6's solo_desk_)")
	var args: Array = [true, 1, Places.FULL]
	while args.size() < names.find("with_annex2_"):
		args.append(Sk.plain_default(names[args.size()]))
	args.append(true)
	var on: HostRules = Callable(HostRules, "new").callv(args)
	t.check(on.with_annex2 and on.deck.has(Places.ANNEX2), "asked for by position: the deck carries the marker")
	t.check(not on.deck.has(Places.SKELETONS), "and not the Clinic's")
	t.check(not HostRules.annex2_by_arg(), "no annex2=1 on this command line: a server started so does not ask for it")
	HostRules.test_on = ["annex2"] as Array[String]
	t.check(HostRules.annex2_by_arg(), "annex2=1: it does")
	HostRules.test_on = [] as Array[String]
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.annex2_by_arg(),"), "the server passes it")
	t.check(FileAccess.get_file_as_string("res://net/local_room.gd").contains("HostRules.annex2_alone_by_arg(),"), "and so does the room for playing alone")
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("lobby[\"annex2\"] = true"), "and tells every screen")

## On for who plays alone with the full deck, and on the home server; `annex2=0` takes it out.
func test_it_is_on_where_it_should_be(t: T) -> void:
	var saved := Session.deck
	for row: Array in [[Places.FULL, "", true], [Places.FULL, "annex2", false], [Places.CLINIC_ONLY, "", false]]:
		Session.deck = row[0]
		if row[1] != "":
			HostRules.test_off = [row[1]] as Array[String]
		var room := LocalRoom.new()
		room.open_local("annex2-alone", "ANA", false)
		room.start_run()
		HostRules.test_off = [] as Array[String]
		t.eq([room.rules.with_annex2, room.rules.deck.has(Places.ANNEX2)], [row[2], row[2]], "alone, %d places%s" % [(row[0] as Array).size(), "" if row[1] == "" else ", started with annex2=0"])
		room.leave()
	Session.deck = saved
	var line := ""
	for l: String in FileAccess.get_file_as_string("res://server/run-on-host.sh").split("\n"):
		if l.contains(" going-down-server "):
			line = l
	t.check(line.contains(" annex2=1 "), "the home server starts with annex2=1 (%s)" % line.right(80))

# ---------------------------------------------------------------------------------------------
# 2. The draw, and the same floor for everybody.

func test_the_seed_draws_it(t: T) -> void:
	var n := 400
	var got := 0
	for i in n:
		var k := Annex.layout_for("draw-%d" % i, 3)
		t.check(Annex.LAYOUTS.has(k), "a layout there is (%s)" % k)
		t.eq(Annex.layout_for("draw-%d" % i, 3), k, "the same again")
		got += 1 if k == Annex.WINGS else 0
	t.check(got * 100 >= n * 42 and got * 100 <= n * 58, "about half the floors (%d of %d)" % [got, n])
	for i in seeds_of(t) / 5:
		for depth in DEPTHS:
			var a := wings("seed-%d" % i, depth)
			t.eq(a.skeleton, Annex.WINGS, "seed-%d/%d: the plan says so" % [i, depth])
			t.check(Sk.bytes_of(a) == Sk.bytes_of(wings("seed-%d" % i, depth)), "seed-%d/%d: the same floor again" % [i, depth])
			t.check(Sk.bytes_of(a.copy()) == Sk.bytes_of(a), "seed-%d/%d: copy() keeps it" % [i, depth])
	t.note("%d of %d floors laid as wings" % [got, n])

## The floor fits the grid on every seed: a floor that fell back to the lattice would be fair, but not what was drawn.
func test_the_wings_always_fit(t: T) -> void:
	var n := 0
	for depth: int in [1, 2, 3, 4, 5, 7, 10]:
		for i in seeds_of(t) / 2:
			n += 1
			t.eq(wings("fit-%d" % i, depth).skeleton, Annex.WINGS, "fit-%d/%d is laid as wings" % [i, depth])
	t.note("%d floors down to depth 10" % n)

func test_the_host_and_every_screen_walk_the_same_floor(t: T) -> void:
	var got := 0
	for i in 12:
		var sd := "sk3-net-%d" % i
		var rules := HostRules.new(true, 3, Places.with_annex2(Places.FULL))
		var host := rules.prepare(Run.create_run(sd, Sk.ids(2))).plan
		var rc := RoomClient.new()
		rc._join_run(1, 0.0, true, false, false, false, false, false, false, true)
		var mine := Session.plan_for(sd, 3, rc.client.floor_deck)
		t.check(Sk.bytes_of(mine) == Sk.bytes_of(host), "%s: the client told of the second layout draws the host's floor" % sd)
		got += 1 if host.skeleton == Annex.WINGS else 0
	t.check(got > 2 and got < 10, "both layouts were compared (%d of 12 wings)" % got)
	t.check(FileAccess.get_file_as_string("res://net/room_client.gd").contains("p.get(\"annex2\") == true"), "and the lobby's word is what tells it")

## Runs begun as the game begins them, in the room for playing alone, with the Clinic's second layout on as it is: one
## ridden down from floor 1, others begun on floor 3 as the floor picker does. The host's floor, the floor the screen
## draws, the lift, the player and the instruments are all of one layout.
func test_a_real_run_walks_the_floor_it_draws(t: T) -> void:
	var saved := Session.deck
	Session.deck = Places.FULL
	var seen := {}
	for k in (4 if t.quick else 12):
		var r := PropPlaces.Ride.new()
		r.room = LocalRoom.new()
		var sd := "sk3-run-%d" % k
		r.room.open_local(sd, "T", false)
		r.room.late_archive_root = ""
		var ridden := k < (2 if t.quick else 4)
		if ridden:
			r.room.start_run()
			for i in 40:
				PropPlaces._frame(r, false)
			while r.room.host.state.depth < 3:
				if not t.check(PropPlaces._ride_one(r), "%s: rides to the next floor" % sd):
					break
		else:
			t.check(r.room.start_playtest(3), "%s: begun on floor 3" % sd)
		for i in 40:
			PropPlaces._frame(r, false)
		var st := r.room.host.state
		var c := r.room.client
		var mine := Session.plan_for(str(c.seed), 3, c.placed_deck(), c.garden_dense)
		seen[mine.skeleton] = true
		var what := "%s, %s, laid as \"%s\"" % [sd, "ridden" if ridden else "begun there", mine.skeleton]
		t.eq([st.depth, st.plan.place, c.local_depth], [3, Places.ANNEX, 3], what + ": on floor 3, the Annex")
		t.eq(mine.skeleton, Annex.WINGS if Annex.layout_for(st.seed, 3) == Annex.WINGS else &"", what + ": as the seed draws it")
		t.eq(Sk.bytes_of(st.plan), Sk.bytes_of(mine), what + ": the host's floor is the screen's")
		t.check(Run.in_car(Run.car_geometry(mine), st.players[0].body), what + ": the player stands in the car the screen draws")
		t.check(Sk.bodies_agree(st), what + ": and the instruments know them to stand there")
		var o := st.orderly.body
		t.check(Floor.is_walkable(mine, o.level, int(o.x / mine.cell_size), int(o.z / mine.cell_size)), what + ": the resident stands on the drawn floor")
		r.room.leave()
	t.eq(seen.size(), 2, "both layouts were walked")
	Session.deck = saved

## The view makes its furniture from the plan it is given (client/level.gd, client/annex_view.gd): it must be the rules'.
func test_the_drawn_furniture_is_the_rules_furniture(t: T) -> void:
	for row: Array in [["seed-0", true], ["seed-3", false]]:
		var sd: String = row[0]
		var plan := wings(sd, 3)
		var lv := Level.new()
		# As the game hands it over, and with the plan left out, when the view makes it again from what it was told.
		lv.build(PlanDump.dump(plan, Run.car_geometry(plan)), sd, plan if row[1] else null)
		var want := Furniture.pieces_for(plan, sd, 3)
		t.eq(lv.pieces.size(), want.size(), "%s: as many pieces drawn as the rules have" % sd)
		var off := 0
		for k in mini(want.size(), lv.pieces.size()):
			var a: Furniture.Piece = lv.pieces[k]
			off += 1 if a.kind != want[k].kind or a.x != want[k].x or a.y != want[k].y or a.level != want[k].level else 0
		t.eq(off, 0, "%s: each where the rules have it" % sd)
		lv.free()

# ---------------------------------------------------------------------------------------------
# 3. The guarantees.

## Those of prop_annex that do not speak of the lattice, as they stand.
func test_it_keeps_what_the_annex_promises(t: T) -> void:
	var suite := PropAnnex.new()
	laid_as(Annex.WINGS, func() -> void:
		t.eq(PropAnnex.plan("seed-0", 3).skeleton, Annex.WINGS, "the floors asked for")
		suite.test_every_walkable_cell_reachable(t)
		suite.test_steps_work_both_ways(t)
		suite.test_dead_ends_are_shallow(t)
		suite.test_long_views_entity_and_lobby(t)
		suite.test_room_count_and_shaft(t))

## Whether a level's corridor cells are one piece, and stay one piece when any single one of them is shut (no hall is a
## bridge and none ends blind). Returns [pieces, cells whose loss cuts it].
static func halls(p: Floor.FloorPlan, level: int) -> Array[int]:
	var ids := {}
	var cells: Array[Vector2i] = []
	for y in p.height:
		for x in p.width:
			if Floor.cell_at(p, level, x, y) == Floor.CORRIDOR:
				ids[Vector2i(x, y)] = cells.size()
				cells.append(Vector2i(x, y))
	var near: Array[PackedInt32Array] = []
	for c in cells:
		var list := PackedInt32Array()
		for d: Vector2i in Floor.STEPS:
			if ids.has(c + d) and Floor.can_step_xy(p, level, c.x, c.y, level, c.x + d.x, c.y + d.y):
				list.append(ids[c + d])
		near.append(list)
	var by_stair := {}
	for st in p.stairs:
		var head := Floor.stair_top(st)
		if head.level == level and ids.has(Vector2i(head.x, head.y)):
			by_stair[ids[Vector2i(head.x, head.y)]] = true
	var cut := 0
	var pieces := 0
	for shut in range(-1, cells.size()):
		# A junction may be shut only with its arms still joined round it, so only the cells of a hall's middle count.
		if shut >= 0 and near[shut].size() != 2:
			continue
		var seen := PackedByteArray()
		seen.resize(cells.size())
		var left := cells.size()
		if shut >= 0:
			seen[shut] = 1
			left -= 1
		var parts := 0
		for from in cells.size():
			if seen[from] == 1:
				continue
			seen[from] = 1
			var stack := PackedInt32Array([from])
			var held := 0
			while not stack.is_empty():
				var u := stack[-1]
				stack.resize(stack.size() - 1)
				held += 1
				for v in near[u]:
					if seen[v] == 0:
						seen[v] = 1
						stack.append(v)
			# The single cell between a hall and a stair's head is not cut off: the stair is its other way.
			parts += 0 if held == 1 and by_stair.has(from) else 1
		if shut < 0:
			pieces = parts
		elif parts > 1:
			cut += 1
	return [pieces, cut]

func test_every_hall_is_part_of_a_way_round(t: T) -> void:
	var n := 0
	for i in seeds_of(t) / 2:
		for depth: int in [1, 3, 4]:
			var p := wings("seed-%d" % i, depth)
			for level in 2:
				n += 1
				var h := halls(p, level)
				t.eq(h, [1, 0] as Array[int], "seed-%d/%d, storey %d: the halls are one piece, and shutting any one hall leaves them so" % [i, depth, level])
			for si in p.stairs.size():
				var shut := {}
				for c in Floor.stair_cells(p.stairs[si]):
					shut[Floor.pos_index(p, c)] = true
				var seen := PropAnnex._flood(p, p.landing, shut, false)
				var lost := 0
				for level in 2:
					for y in p.height:
						for x in p.width:
							var key := Floor.pos_index(p, Floor.Pos.make(level, x, y))
							lost += 1 if Floor.is_walkable(p, level, x, y) and not shut.has(key) and not seen.has(key) else 0
				t.eq(lost, 0, "seed-%d/%d: with stair %d shut everything else can be reached" % [i, depth, si])
			t.check(p.stairs.size() >= (3 if depth >= 4 else 2), "seed-%d/%d: %d stairs" % [i, depth, p.stairs.size()])
	t.note("%d storeys: one hall at a time shut" % n)

## Rooms repeat: of the suites downstairs, three or more hold the same rooms, however turned; and every suite is one of the
## lattice's own (its rooms, by kind and size, are a suite's there).
func test_rooms_repeat(t: T) -> void:
	var known := {}
	for i in 20:
		for level in 2:
			for s in _suites(Annex.generate_annex("seed-%d" % i, 3, Annex.LATTICE), level, _lattice_corners("seed-%d" % i)):
				known[s] = true
	var fewest := 1 << 30
	for i in seeds_of(t):
		for depth: int in [1, 3, 4]:
			var p := wings("seed-%d" % i, depth)
			var most := 0
			for level in 2:
				var count := {}
				var corners: Array[Vector2i] = []
				for k in range(0, p.suites.size(), 3):
					if p.suites[k] == level:
						corners.append(Vector2i(p.suites[k + 1], p.suites[k + 2]))
				for s in _suites(p, level, corners):
					t.check(known.has(s), "seed-%d/%d: a suite the lattice does not have: %s" % [i, depth, s])
					count[s] = int(count.get(s, 0)) + 1
					if level == 0:
						most = maxi(most, count[s])
			fewest = mini(fewest, most)
			t.check(most >= 3, "seed-%d/%d: the commonest suite downstairs comes %d times" % [i, depth, most])
	t.note("the commonest suite downstairs comes at least %d times on every floor; %d kinds of suite, all the lattice's own" % [fewest, known.size()])

static func _lattice_corners(sd: String) -> Array[Vector2i]:
	var lat := PropAnnex._lattice(Annex.generate_annex(sd, 3, Annex.LATTICE))
	var out: Array[Vector2i] = []
	for r: int in lat[2]:
		for c: int in lat[2]:
			out.append(Vector2i(int(lat[0]) + 7 * c + 1, int(lat[1]) + 7 * r + 1))
	return out

## What each 6 by 6 suite holds: its rooms' kinds and sizes, however turned.
static func _suites(p: Floor.FloorPlan, level: int, corners: Array[Vector2i]) -> Array[String]:
	var out: Array[String] = []
	for c in corners:
		var parts: Array[String] = []
		for r in p.rooms:
			if r.level == level and r.x >= c.x and r.y >= c.y and r.x + r.w <= c.x + 6 and r.y + r.h <= c.y + 6:
				parts.append("%s %dx%d" % [r.kind, mini(r.w, r.h), maxi(r.w, r.h)])
		parts.sort()
		if not parts.is_empty():
			out.append(", ".join(parts))
	return out

# ---------------------------------------------------------------------------------------------
# 4. The shape.

## [crossroads, junctions of three] of both storeys.
static func junctions(p: Floor.FloorPlan) -> Array[int]:
	var out: Array[int] = [0, 0]
	for level in 2:
		for y in p.height:
			for x in p.width:
				if Floor.cell_at(p, level, x, y) != Floor.CORRIDOR:
					continue
				var ways := 0
				for d: Vector2i in Floor.STEPS:
					ways += 1 if Floor.cell_at(p, level, x + d.x, y + d.y) == Floor.CORRIDOR else 0
				if ways >= 3:
					out[0 if ways == 4 else 1] += 1
	return out

## Whether the junctions downstairs all stand a multiple of seven cells apart, as the lattice's do.
static func on_a_grid(p: Floor.FloorPlan) -> bool:
	var xs := {}
	var ys := {}
	for y in p.height:
		for x in p.width:
			if Floor.cell_at(p, 0, x, y) != Floor.CORRIDOR:
				continue
			var ways := 0
			for d: Vector2i in Floor.STEPS:
				ways += 1 if Floor.cell_at(p, 0, x + d.x, y + d.y) == Floor.CORRIDOR else 0
			if ways >= 3:
				xs[x % 7] = true
				ys[y % 7] = true
	return xs.size() == 1 and ys.size() == 1

func test_it_is_walked_another_way(t: T) -> void:
	var cross := {}
	var tees := {}
	for kind: StringName in BOTH:
		var grids := 0
		var n := 0
		var sum := [0, 0]
		for i in seeds_of(t):
			for depth: int in [3, 4]:
				var p := Annex.generate_annex("seed-%d" % i, depth, kind)
				n += 1
				grids += 1 if on_a_grid(p) else 0
				var j := junctions(p)
				sum[0] += j[0]
				sum[1] += j[1]
		t.eq(grids, n if kind == &"lattice" else 0, "%s: floors whose junctions all stand seven cells apart" % kind)
		cross[kind] = float(sum[0]) / n
		tees[kind] = float(sum[1]) / n
	t.check(float(cross[&"wings"]) <= 0.5 * float(cross[&"lattice"]) and float(cross[&"wings"]) <= 1.5, "hardly a crossroads: %.1f a floor, %.1f on the lattice" % [cross[&"wings"], cross[&"lattice"]])
	t.check(float(tees[&"wings"]) >= 1.25 * float(tees[&"lattice"]), "but many a one-way-or-the-other: %.1f, %.1f" % [tees[&"wings"], tees[&"lattice"]])

func test_as_big_as_far_and_as_open_as_the_lattice(t: T) -> void:
	for depth: int in [3, 4]:
		var got := {}
		for kind: StringName in BOTH:
			var g := {"walkable": [], "farthest": [], "average": [], "resident": [], "rooms": [], "longest hall": [], "loops": [], "dead end": [], "blind hall": [], "to a hide": [], "furthest from a hide": [], "seen most": [], "seen average": []}
			for i in seeds_of(t):
				var sd := "seed-%d" % i
				var p := Annex.generate_annex(sd, depth, kind)
				var w := Sk.ways_round(p)
				var dist := Floor.distances_from(p, p.landing)
				var far := 0
				var sum := 0.0
				for d in dist:
					if d >= 0:
						far = maxi(far, d)
						sum += d
				var hall := 0
				for s in p.sightlines:
					hall = maxi(hall, s.length)
				var to_hide := Hides.steps_to_hides(p, Hides.hides_for(p, sd))
				var hs := 0.0
				var hn := 0
				var hm := 0
				for d in to_hide:
					if d >= 0:
						hs += d
						hn += 1
						hm = maxi(hm, d)
				g["walkable"].append(float(w["walk"]))
				g["farthest"].append(float(far))
				g["average"].append(sum / float(w["walk"]))
				g["resident"].append(float(dist[Floor.pos_index(p, p.entity_start)]))
				g["rooms"].append(float(p.rooms.size()))
				g["longest hall"].append(float(hall))
				g["loops"].append(float(w["loops"]))
				g["dead end"].append(float(w["deep"]))
				g["blind hall"].append(float(w["hall"]))
				g["to a hide"].append(hs / hn)
				g["furthest from a hide"].append(float(hm))
				if i < (4 if t.quick else 40):
					var seen := Sk.far_seen(p, dist)
					g["seen most"].append(seen[0])
					g["seen average"].append(seen[1])
			got[kind] = g
		var r: Dictionary = got[&"lattice"]
		var s: Dictionary = got[&"wings"]
		var line: Array[String] = []
		for k: String in r:
			line.append("%s %.1f (%.0f-%.0f) / %.1f (%.0f-%.0f)" % [k, Sk._mean(r[k]), (r[k] as Array).min(), (r[k] as Array).max(), Sk._mean(s[k]), (s[k] as Array).min(), (s[k] as Array).max()])
		t.note("floor %d, lattice / wings: %s" % [depth, "; ".join(line)])
		# A quick run's ten seeds are too few for a mean to stand as close.
		var slack := 0.08 if t.quick else 0.0
		for lim: Array in [["walkable", 0.92, 1.08], ["farthest", 0.88, 1.14], ["average", 0.88, 1.12], ["rooms", 0.9, 1.1], ["to a hide", 0.8, 1.15], ["furthest from a hide", 0.8, 1.1], ["seen most", 0.8, 1.1], ["seen average", 0.7, 1.1]]:
			var share := Sk._mean(s[lim[0]]) / Sk._mean(r[lim[0]])
			t.check(share >= float(lim[1]) - slack and share <= float(lim[2]) + slack, "floor %d: %s is %.2f of the lattice's (%.2f to %.2f)" % [depth, lim[0], share, lim[1], lim[2]])
		t.check((s["longest hall"] as Array).max() <= (r["longest hall"] as Array).max() + 1.0, "floor %d: no hall longer than the lattice's longest by more than a cell (%.0f, %.0f)" % [depth, (s["longest hall"] as Array).max(), (r["longest hall"] as Array).max()])
		t.check((s["dead end"] as Array).max() <= (r["dead end"] as Array).max(), "floor %d: no dead end deeper than the lattice's deepest (%.0f, %.0f)" % [depth, (s["dead end"] as Array).max(), (r["dead end"] as Array).max()])
		t.eq((s["blind hall"] as Array).max(), 0.0, "floor %d: no hall ends blind" % depth)
		t.check(Sk._mean(s["loops"]) >= 0.9 * Sk._mean(r["loops"]), "floor %d: as many ways round (%.1f, %.1f)" % [depth, Sk._mean(s["loops"]), Sk._mean(r["loops"])])
		t.check((s["resident"] as Array).min() >= 36.0, "floor %d: the resident starts well away from the lift (%.0f cells at least)" % [depth, (s["resident"] as Array).min()])

# ---------------------------------------------------------------------------------------------
# 5. What is found on it.

## The stretches of straight hall, ten cells (20 m) or longer, with neither a door nor a way off on either side.
static func bare_stretches(p: Floor.FloorPlan, level: int) -> int:
	var out := 0
	for v: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var side := Vector2i(v.y, v.x)
		for a in (p.height if v.x == 1 else p.width):
			var run := 0
			for b in (p.width if v.x == 1 else p.height):
				var c := Vector2i(b, a) if v.x == 1 else Vector2i(a, b)
				var bare := Floor.cell_at(p, level, c.x, c.y) == Floor.CORRIDOR
				for d: Vector2i in [side, -side]:
					bare = bare and not Floor.can_step_xy(p, level, c.x, c.y, level, c.x + d.x, c.y + d.y) \
							and Floor.cell_at(p, level, c.x + d.x, c.y + d.y) != Floor.ATRIUM_OPEN
				run = run + 1 if bare else 0
				out += 1 if run == 10 else 0
	return out

## Upstairs not every block has rooms. Which halls are taken away there is chosen so that no more long ones are left with
## nothing beside them than the lattice has.
func test_no_more_long_bare_halls_upstairs(t: T) -> void:
	var n := 40 if t.quick else 150
	var got := [0, 0]
	for i in n:
		got[0] += bare_stretches(Annex.generate_annex("seed-%d" % i, 3, Annex.LATTICE), 1)
		got[1] += bare_stretches(wings("seed-%d" % i, 3), 1)
	t.note("stretches of 20 m upstairs with nothing on either side, a floor: lattice %.2f, wings %.2f" % [float(got[0]) / n, float(got[1]) / n])
	t.check(got[1] <= got[0], "no more than on the lattice (%d and %d on %d floors)" % [got[1], got[0], n])

func test_the_dangers_breakers_and_drawers_are_there_as_often(t: T) -> void:
	var n := 16 if t.quick else 100
	var got := {}
	for kind: StringName in BOTH:
		var g := {"drawers": 0}
		laid_as(kind, func() -> void:
			for i in n:
				var s := PropBreakers._floor_of("sk3-%d" % i, ["all", "breakers"], 3)
				t.eq(s.plan.skeleton, &"" if kind == &"lattice" else Annex.WINGS, "the floor asked for")
				if s.dangers != null:
					var on := {}
					for r: Dictionary in s.dangers.records:
						on[r["kind"]] = true
					for k: StringName in on:
						g[String(k)] = int(g.get(String(k), 0)) + 1
				g["drawers"] += Findables.spots_for(s.plan, s.plan.seed, 3).size())
		got[kind] = g
	var r: Dictionary = got[&"lattice"]
	var w: Dictionary = got[&"wings"]
	t.eq(r["breakers"], n, "the lattice: breakers on every floor")
	t.eq(w.get("breakers", 0), n, "the wings: breakers on every floor")
	for k: String in ["badge_doors", "trapdoor", "grabber"]:
		t.check(int(r.get(k, 0)) > 0, "%s: some on the lattice" % k)
		t.check(int(w.get(k, 0)) >= int(r.get(k, 0)) - maxi(2, ceili(n * 0.05)), "%s: on %d of %d floors of the wings, %d of the lattice" % [k, w.get(k, 0), n, r.get(k, 0)])
	var share := float(w["drawers"]) / float(r["drawers"])
	t.check(share >= 0.88 and share <= 1.15, "drawers to look in: %.2f of the lattice's" % share)
	t.note("floor 3, %d floors, lattice / wings: %s / %s" % [n, r, w])

## The signs hang at every junction as at the lattice's, by the same fixed rule (client/annex_view.gd lift_arrow): one on
## each way in but the one they point down, and never into a wall.
func test_the_signs_hang_as_they_did(t: T) -> void:
	var count := {}
	for kind: StringName in BOTH:
		count[kind] = 0
		for i in (2 if t.quick else 6):
			var sd := "seed-%d" % i
			var plan := Annex.generate_annex(sd, 3, kind)
			var lv := Level.new()
			lv.build(PlanDump.dump(plan, Run.car_geometry(plan)), sd, plan)
			var view: RefCounted = lv.get_meta(&"annex")
			count[kind] += (view.signs as Array).size()
			var j := junctions(plan)
			t.eq((view.junctions as Array).size(), j[0] + j[1], "%s %s: every junction has its signs" % [kind, sd])
			t.eq((view.signs as Array).size(), 3 * j[0] + 2 * j[1], "%s %s: one on each way in but one" % [kind, sd])
			for at: Dictionary in view.junctions:
				var to: Vector2i = (at.cell as Vector2i) + (at.arrow as Vector2i)
				t.check(Floor.can_step_xy(plan, at.level, at.cell.x, at.cell.y, at.level, to.x, to.y), "%s %s: a sign points down a hall" % [kind, sd])
			lv.free()
	t.check(int(count[&"wings"]) >= int(count[&"lattice"]), "as many signs: %d, %d on the lattice" % [count[&"wings"], count[&"lattice"]])
	t.note("signs: lattice %d, wings %d" % [count[&"lattice"], count[&"wings"]])

## It costs the renderer about what the lattice does: as many lamps lit (the second layout has more junctions, and so more
## short halls, client/annex_view.gd), no mesh under more of them than the renderer lights one with (LightPairs), and no
## hall far from a lamp.
func test_it_is_lit_as_the_lattice_is(t: T) -> void:
	var lit := {}
	var meshes := {}
	var cap := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object"))
	for kind: StringName in BOTH:
		lit[kind] = 0
		meshes[kind] = 0
		for sd: String in (["alpha", "beta", "seed-0"] if t.quick else ["alpha", "beta", "perf1", "seed-0", "seed-1", "seed-2", "seed-3", "seed-4"]):
			var plan := Annex.generate_annex(sd, 3, kind)
			var lv := Level.new()
			lv.build(PlanDump.dump(plan, Run.car_geometry(plan)), sd, plan)
			var pairs := LightPairs.pair_counts(lv)
			lit[kind] += lv.main_lights.size()
			meshes[kind] += int(pairs.meshes)
			t.check(int(pairs.worst_spot) <= cap and int(pairs.worst_omni) <= cap, "%s %s: %d lamps on %s, the renderer has %d" % [kind, sd, pairs.worst_spot, pairs.spot_mesh, cap])
			var furthest := 0.0
			for level in 2:
				for y in plan.height:
					for x in plan.width:
						if Floor.cell_at(plan, level, x, y) != Floor.CORRIDOR:
							continue
						var at := lv.cell_center(level, x, y)
						var near := INF
						for l: Light3D in lv.main_lights:
							if l is SpotLight3D and l.position.y > level * Level.LH and l.position.y < (level + 2) * Level.LH:
								near = minf(near, Vector2(l.position.x - at.x, l.position.z - at.z).length())
						furthest = maxf(furthest, near)
			t.check(furthest <= 11.0, "%s %s: no hall further from a lamp than it reaches (%.1f m)" % [kind, sd, furthest])
			lv.free()
	t.check(int(lit[&"wings"]) <= 1.1 * int(lit[&"lattice"]), "lamps lit: %d, %d on the lattice" % [lit[&"wings"], lit[&"lattice"]])
	t.check(int(meshes[&"wings"]) <= 1.15 * int(meshes[&"lattice"]), "meshes: %d, %d on the lattice" % [meshes[&"wings"], meshes[&"lattice"]])
	t.note("lamps lit, lattice / wings: %d / %d; meshes %d / %d" % [lit[&"lattice"], lit[&"wings"], meshes[&"lattice"], meshes[&"wings"]])

## What a floor of the wings may cost to draw, furnished as the game's rooms are: floor 3's nodes, meshes and draws of
## furniture, and the triangles of the second dressing on floor 6 (client/annex_floor_dress.gd). The lattice's own are in
## test_perf_budgets, test_annex_models and test_annex_floor_dress; these are under them.
const NODES := 1170
const MESHES := 1005
const FURNITURE_DRAWS := 210
const DRESSING_TRIANGLES := 29500

func test_the_wings_draw_within_their_budgets(t: T) -> void:
	var seeds: Array[String] = ["perf1", "md2-0", "dr3-a", "beta"]
	for i in (0 if t.quick else 12):
		seeds.append("cost-%d" % i)
	var cap := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object")) - 8
	var most := [0, 0, 0, 0, 0]
	for sd in seeds:
		var lv := _drawn(sd, 3)
		var c := [0, 0, 0, 0]
		PerfBudgets._count(lv, c)
		var v: RefCounted = lv.get_meta(&"annex")
		var batches := {}
		for d: Dictionary in v.models_drawn.values():
			var box: AABB = (d.xf as Transform3D) * (v.model(d.name)[0] as Mesh).get_aabb()
			batches[d.node] = box if not batches.has(d.node) else (batches[d.node] as AABB).merge(box)
		var lamps := 0
		for node: MultiMeshInstance3D in batches:
			var n := 0
			for l: Node in lv.get_children():
				if l is Light3D and ((l as Light3D).light_cull_mask & node.layers) != 0:
					n += 1 if ((l as Light3D).transform * (l as Light3D).get_aabb()).intersects(batches[node]) else 0
			lamps = maxi(lamps, n)
		lv.free()
		var deep := _drawn(sd, 6)
		var tris := 0
		for r: Dictionary in deep.get_meta(&"annex_dr3"):
			tris += LOUVER_TRIANGLES if str(r.kind) == "louver" else 0
		for mi in FloorDress._mine(deep):
			tris += FloorDress._tris(mi)
		deep.free()
		t.check(int(c[0]) <= NODES, "%s: %d nodes, budget %d" % [sd, c[0], NODES])
		t.check(int(c[1]) <= MESHES, "%s: %d meshes, budget %d" % [sd, c[1], MESHES])
		t.check(batches.size() > 50 and batches.size() <= FURNITURE_DRAWS, "%s: the furniture in %d draws, budget %d" % [sd, batches.size(), FURNITURE_DRAWS])
		t.check(lamps <= cap, "%s: %d lamps on one draw of furniture, %d at most" % [sd, lamps, cap])
		t.check(tris > 10000 and tris <= DRESSING_TRIANGLES, "%s, floor 6: %d triangles of dressing, budget %d" % [sd, tris, DRESSING_TRIANGLES])
		var got := [c[0], c[1], batches.size(), lamps, tris]
		for k in 5:
			most[k] = maxi(most[k], got[k])
	t.note("%d floors, the most: %d nodes, %d meshes, furniture in %d draws with %d lamps on one, %d triangles of dressing on floor 6" % ([seeds.size()] + most))

## The triangles of one light fitting's grid: its rim and three strips across it and one along, two each.
const LOUVER_TRIANGLES := 16

static func _drawn(sd: String, depth: int) -> Level:
	var plan := Annex.generate_annex(sd, depth, Annex.WINGS)
	var lv := Level.new()
	var plain := PlanDump.dump(plan, Run.car_geometry(plan))
	plain["furnitureLayout"] = true
	lv.build(plain, sd, plan)
	return lv

## The tests of furniture, hides and drawers, as they stand, on their quick set of floors (all 800 in a full run: an hour).
## (Not those that compare with a stored list of the lattice's.)
func test_the_other_rules_hold_on_it(t: T) -> void:
	var own := T.new()
	own.quick = not t.full
	own.full = t.full
	laid_as(Annex.WINGS, func() -> void:
		var h := PropHides.new()
		h.test_reach_capacity_and_spots(own)
		var f := PropFurniture.new()
		f.test_where_pieces_stand(own)
		if not t.quick:
			h.test_same_shaped_rooms_identical(own)
			f.test_nobody_sealed_in_or_stuck(own)
		var d := PropFindables.new()
		d.test_where_the_searchable_pieces_are(own)
		d.test_what_is_inside(own))
	t.failures.append_array(own.failures)
	t.notes.append_array(own.notes)

# ---------------------------------------------------------------------------------------------
# 6. A chase, and the lift's blackout.

func test_nobody_circles_it_for_nothing_and_nobody_is_trapped_more(t: T) -> void:
	if t.quick:
		t.note("too few chases to tell in a quick run: the default and full runs")
		return
	var n := 40
	var limit := 60.0
	var got := {}
	for kind: StringName in BOTH:
		var walks := {&"caught": 0, &"home": 0, &"free": 0}
		var runs := {&"caught": 0, &"home": 0, &"free": 0}
		var times: Array[float] = []
		for i in n:
			var p := Annex.generate_annex("seed-%d" % i, 3, kind)
			var a := Sk.flight(p, "walk-%d" % i, false, limit)
			walks[a[0]] = int(walks[a[0]]) + 1
			times.append(float(a[1]))
			var b := Sk.flight(p, "home-%d" % i, true, limit)
			runs[b[0]] = int(runs[b[0]]) + 1
		times.sort()
		got[kind] = {"free": int(walks[&"free"]), "lost": int(runs[&"caught"]), "half": times[n / 2]}
		t.note("%s: walking round it, %d of %d caught within %.0f s, half of them by %.0f s; out of breath and making for the lift, %d home, %d caught, %d still running" % [
			kind, walks[&"caught"], n, limit, times[n / 2], runs[&"home"], runs[&"caught"], runs[&"free"]])
	var r: Dictionary = got[&"lattice"]
	var w: Dictionary = got[&"wings"]
	var slack := maxi(2, ceili(n * 0.1))
	t.check(int(w["free"]) <= int(r["free"]) + slack, "no more walk round it for ever than on the lattice (%d, %d of %d)" % [w["free"], r["free"], n])
	t.check(float(w["half"]) <= float(r["half"]) * 1.35 + 3.0, "nor for much longer (half caught by %.0f s, %.0f s)" % [w["half"], r["half"]])
	t.check(int(w["lost"]) <= int(r["lost"]) + slack, "no more are caught on the way to the lift than on the lattice (%d, %d of %d)" % [w["lost"], r["lost"], n])

## A crew that leaves the lift in the dark and comes back loses somebody no more often than on the lattice, and one that
## stays loses somebody as often.
func test_the_blackout_is_as_fair(t: T) -> void:
	if t.quick:
		t.note("too few waits to tell in a quick run: the default and full runs")
		return
	var n := 60
	var lost := {}
	Waits.annex = true
	for kind: StringName in BOTH:
		Annex.test_layout = kind
		for style: StringName in [&"flee", &"stay"]:
			var tb := Waits.wait_table(style, 3, n)
			lost["%s %s" % [kind, style]] = tb.lost
			t.note("%s: %s" % [kind, Waits.table_line(tb)])
	Annex.test_layout = &""
	Waits.annex = false
	var a := int(lost["lattice flee"])
	var b := int(lost["wings flee"])
	t.check(b <= a + maxi(3, ceili(2.0 * sqrt(a + b))), "fleeing: %d of %d waits lost someone, %d on the lattice" % [b, n, a])
	t.check(int(lost["wings stay"]) >= int(lost["lattice stay"]) - ceili(n * 0.15), "staying: %d of %d, %d on the lattice" % [lost["wings stay"], n, lost["lattice stay"]])
