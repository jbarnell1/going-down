# SK1: the Clinic's second skeleton (sim/clinic.gd _lay_out_spine, "the two streets"). What its own rules are:
#   1. off, not one byte of any floor changes; on, a floor drawn the old way is still that very floor;
#   2. the seed draws the skeleton, about half and half, the same on the host and on every screen;
#   3. a floor on it is about as big, as long a walk and as far to see across as the ring, and has no blind halls;
#   4. the dangers and the lens lock are found on it as often;
#   5. nobody can kite the Orderly round it for longer, and nobody running for the lift is caught more often.
# That it also keeps every rule the ring keeps is checked by the ring's own tests, run once more on it: see
# tests/plans.gd on_spine and the tests named ..._on_the_spine in prop_clinic, prop_hides, prop_furniture,
# prop_findables, prop_lift, prop_entity, prop_orderly_fix, prop_lens_lock, prop_blackout and the dangers' own files.
extends RefCounted

@warning_ignore_start("integer_division")

const T = preload("res://tests/t.gd")
const Plans = preload("res://tests/plans.gd")
const Clinic = preload("res://sim/clinic.gd")
const Floor = preload("res://sim/floor.gd")
const Places = preload("res://sim/places.gd")
const Rng = preload("res://sim/rng.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const Follow = preload("res://sim/follow.gd")
const Furniture = preload("res://sim/furniture.gd")
const Entity = preload("res://sim/entity.gd")
const Stamina = preload("res://sim/stamina.gd")
const Bot = preload("res://sim/bot.gd")
const Run = preload("res://sim/run.gd")
const HostRules = preload("res://net/host_rules.gd")
const RoomClient = preload("res://net/room_client.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Hides = preload("res://sim/hides.gd")
const Findables = preload("res://sim/findables.gd")
const Level = preload("res://client/level.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const PropFix = preload("res://tests/prop_orderly_fix.gd")
const PropLock = preload("res://tests/prop_lens_lock.gd")

const DT := 0.05
const BOTH: Array[StringName] = [&"ring", &"spine"]

static func seeds_of(t: T) -> int:
	return 40 if t.quick else 200

static func ids(n: int) -> Array[String]:
	var out: Array[String] = []
	for i in n:
		out.append("p%d" % i)
	return out

## Every byte of a plan, as it is sent to the view.
static func bytes_of(p: Floor.FloorPlan) -> String:
	return JSON.stringify(Floor.plan_to_plain(p))

static func _mean(v: Array) -> float:
	var s := 0.0
	for x: float in v:
		s += x
	return s / maxf(1.0, v.size())

# ---------------------------------------------------------------------------------------------
# 1. Off.

func test_off_nothing_changes(t: T) -> void:
	var kept := 0
	for depth: int in [1, 2, 3, 4]:
		for i in seeds_of(t) / 4:
			var sd := "seed-%d" % i
			var ring := bytes_of(Clinic.generate_clinic(sd, depth))
			t.check(not ring.contains("skeleton"), "%s/%d: a floor made as before says nothing of skeletons" % [sd, depth])
			if Places.place_at(sd, depth, Places.CLINIC_ONLY) == Places.CLINIC:
				t.check(bytes_of(Places.generate(sd, depth, Places.CLINIC_ONLY)) == ring, "%s/%d: without the marker, the floor it was" % [sd, depth])
				if Clinic.skeleton_for(sd, depth) == Clinic.RING:
					kept += 1
					t.check(bytes_of(Places.generate(sd, depth, Places.with_skeletons(Places.CLINIC_ONLY))) == ring, "%s/%d: with it, a ring is still that very floor" % [sd, depth])
	t.check(kept > 0, "rings drawn with the marker on were compared (%d)" % kept)
	for depth in range(1, 15):
		for sd: String in ["a", "b", "c"]:
			t.eq(Places.place_at(sd, depth, Places.with_skeletons(Places.FULL)), Places.place_at(sd, depth, Places.FULL), "%s/%d: the marker moves no place" % [sd, depth])
			if Places.place_at(sd, depth, Places.FULL) != Places.CLINIC and depth <= 4:
				t.eq(Floor.hash_plan(Places.generate(sd, depth, Places.with_skeletons(Places.FULL))), Floor.hash_plan(Places.generate(sd, depth, Places.FULL)), "%s/%d: nor any other place's floor" % [sd, depth])

func test_the_flag(t: T) -> void:
	var plain := HostRules.new(true, 1, Places.FULL)
	t.check(not plain.with_skeletons and not plain.deck.has(Places.SKELETONS), "HostRules: off unless asked")
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			for a: Dictionary in m["args"]:
				names.append(str(a["name"]))
	t.eq(names[-11], "with_skeletons_", "before RB1, the last parameter of HostRules._init but NF1's gone_mark_, SK3's with_annex2_, PY4's two BC1's assignments_, AV7C's rigger_near_ and NERVE3's nerve_recovery_ (then DESK6's solo_desk_)")
	var args: Array = [true, 1, Places.FULL]
	while args.size() < names.find("with_skeletons_"):
		args.append(plain_default(names[args.size()]))
	args.append(true)
	var on: HostRules = Callable(HostRules, "new").callv(args)
	t.check(on.with_skeletons and on.deck.has(Places.SKELETONS), "asked for by position: the deck carries the marker")
	t.check(not HostRules.skeletons_by_arg(), "no skeletons=1 on this command line: the rooms do not ask for it")
	HostRules.test_on = ["skeletons"] as Array[String]
	t.check(HostRules.skeletons_by_arg(), "skeletons=1: they do")
	HostRules.test_on = [] as Array[String]
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("HostRules.skeletons_by_arg(),"), "the server passes it")
	t.check(FileAccess.get_file_as_string("res://net/local_room.gd").contains("HostRules.skeletons_alone_by_arg(),"), "and so does the room for playing alone")
	t.check(FileAccess.get_file_as_string("res://server/room.gd").contains("lobby[\"skeletons\"] = true"), "the server tells every screen")

## On for who plays alone and on the home server, and out again by one word.
func test_it_is_on_where_it_should_be(t: T) -> void:
	var saved := Session.deck
	for row: Array in [[Places.FULL, "", true], [Places.FULL, "skeletons", false], [Places.CLINIC_ONLY, "", false]]:
		Session.deck = row[0]
		HostRules.test_off = [row[1]] as Array[String]
		var room := LocalRoom.new()
		room.open_local("skeletons-alone", "ANA", false)
		room.start_run()
		HostRules.test_off = [] as Array[String]
		var how := "alone, %d places%s" % [(row[0] as Array).size(), "" if row[1] == "" else ", started with skeletons=0"]
		t.eq([room.rules.with_skeletons, room.rules.deck.has(Places.SKELETONS)], [row[2], row[2]], how)
		room.leave()
	Session.deck = saved
	var line := ""
	for l: String in FileAccess.get_file_as_string("res://server/run-on-host.sh").split("\n"):
		if l.contains(" going-down-server "):
			line = l
	t.check(line.contains(" skeletons=1 "), "the home server starts with skeletons=1 (%s)" % line.right(80))

## The value HostRules._init has for a parameter this test does not care about.
static func plain_default(name: String) -> Variant:
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			var all: Array = m["args"]
			var defaults: Array = m["default_args"]
			for k in all.size():
				if str((all[k] as Dictionary)["name"]) == name:
					return defaults[k - (all.size() - defaults.size())]
	return null

# ---------------------------------------------------------------------------------------------
# 2. The draw.

func test_the_seed_draws_it(t: T) -> void:
	var spines := 0
	var n := 0
	var by_floor := {}
	for i in 200:
		for depth: int in [1, 2]:
			n += 1
			var k := Clinic.skeleton_for("draw-%d" % i, depth)
			t.check(k == Clinic.RING or k == Clinic.SPINE, "a skeleton there is (%s)" % k)
			t.eq(Clinic.skeleton_for("draw-%d" % i, depth), k, "the same again")
			spines += 1 if k == Clinic.SPINE else 0
			by_floor["%d/%d" % [i, depth]] = k
	var mixed := 0
	for i in 200:
		mixed += 1 if by_floor["%d/1" % i] != by_floor["%d/2" % i] else 0
	t.check(spines * 100 >= n * 42 and spines * 100 <= n * 58, "about half the floors (%d of %d)" % [spines, n])
	t.check(mixed >= 70 and mixed <= 130, "floors 1 and 2 of a run draw on their own (%d of 200 runs have one of each)" % mixed)
	for i in seeds_of(t) / 4:
		for depth: int in [1, 3]:
			var a := Clinic.generate_clinic("seed-%d" % i, depth, 0, 0, Clinic.SPINE)
			t.eq(a.skeleton, Clinic.SPINE, "the plan says so")
			t.check(bytes_of(a) == bytes_of(Clinic.generate_clinic("seed-%d" % i, depth, 0, 0, Clinic.SPINE)), "seed-%d/%d: the same floor again" % [i, depth])
			t.check(bytes_of(a.copy()) == bytes_of(a), "copy() keeps it")
	t.note("%d of %d floors on the spine; %d of 200 runs have one of each on floors 1 and 2" % [spines, n, mixed])

func test_the_host_and_every_screen_walk_the_same_floor(t: T) -> void:
	var spines := 0
	for i in 12:
		var sd := "sk1-net-%d" % i
		var rules := HostRules.new(true, 1, Places.with_skeletons(Places.FULL))
		var host := rules.prepare(Run.create_run(sd, ids(2))).plan  # as net/host.gd makes it: without the deck
		var rc := RoomClient.new()
		rc._join_run(1, 0.0, true, false, false, false, false, false, true)
		var mine := Session.plan_for(sd, 1, rc.client.floor_deck)
		t.check(bytes_of(mine) == bytes_of(host), "%s: the client told of skeletons draws the host's floor" % sd)
		spines += 1 if host.skeleton == Clinic.SPINE else 0
	t.check(spines > 2 and spines < 10, "both kinds were compared (%d of 12 on the spine)" % spines)
	var src := FileAccess.get_file_as_string("res://net/room_client.gd")
	t.check(src.contains("p.get(\"skeletons\") == true"), "and the lobby's word is what tells it")

## Whether everyone's instrument has them where the run has them.
static func bodies_agree(s: Run.RunState) -> bool:
	for i in s.players.size():
		var a := s.players[i].body
		var b: Move.Body = s.crew.members[i].body
		if b != null and (a.level != b.level or not is_equal_approx(a.x, b.x) or not is_equal_approx(a.z, b.z)):
			return false
	return true

## A run begun as the game begins one, alone on floor 1: the host's floor, the floor the screen draws, the car and the
## player's own body are all of one layout. (Until 24 Dec the host kept the old layout's floor 1 whenever the seed drew
## the new one, and the player began in the dark outside the car: the tests above made the run their own way.)
func test_a_run_alone_begins_on_the_floor_it_draws(t: T) -> void:
	var saved := Session.deck
	Session.deck = Places.FULL
	var seen := {}
	for k in (6 if t.quick else 24):
		var room := LocalRoom.new()
		room.open_local("sk1-begin-%d" % k, "T", true)
		room.late_archive_root = ""
		room.start_run()
		var st := room.host.state
		for i in 40:
			room.poll(float(i) * 0.05)
		t.eq(room.client.seed, st.seed, "the screen has been told the seed")
		var mine := Session.plan_for(str(room.client.seed), 1, room.client.floor_deck, room.client.garden_dense)
		seen[mine.skeleton] = true
		var what := "%s, laid as \"%s\"" % [room.client.seed, mine.skeleton]
		t.eq(st.depth, 1, what + ": begins on floor 1")
		t.eq(bytes_of(st.plan), bytes_of(mine), what + ": the host's floor 1 is the screen's")
		t.check(Run.in_car(Run.car_geometry(mine), st.players[0].body), what + ": the player stands in the car the screen draws")
		t.check(bodies_agree(st), what + ": and the instruments know them to stand there")
		var o := st.orderly.body
		var cx := int(o.x / mine.cell_size)
		var cy := int(o.z / mine.cell_size)
		t.check(Floor.is_walkable(mine, o.level, cx, cy) and is_equal_approx(o.x, (cx + 0.5) * mine.cell_size), what + ": the Orderly waits in the middle of a cell of the drawn floor")
		t.check(Run.in_car(Run.car_geometry(mine), room.host.state.players[0].body), what + ": two seconds in, still in that car")
		room.leave()
	t.eq(seen.size(), 2, "runs of both layouts were begun")
	Session.deck = saved

## The view makes its furniture from the plan it is given (client/level.gd): it must be the rules' furniture.
func test_the_drawn_furniture_is_the_rules_furniture(t: T) -> void:
	for sd: String in ["seed-0", "seed-3"]:
		var plan := Clinic.generate_clinic(sd, 1, 0, 0, Clinic.SPINE)
		var lv := Level.new()
		lv.build(PlanDump.dump(plan, Run.car_geometry(plan)), sd, plan)
		var want := Furniture.pieces_for(plan, sd, 1)
		t.eq(lv.pieces.size(), want.size(), "%s: as many pieces drawn as the rules have" % sd)
		var off := 0
		for k in mini(want.size(), lv.pieces.size()):
			var a: Furniture.Piece = lv.pieces[k]
			off += 1 if a.kind != want[k].kind or a.x != want[k].x or a.y != want[k].y or a.level != want[k].level else 0
		t.eq(off, 0, "%s: each where the rules have it" % sd)
		lv.free()

# ---------------------------------------------------------------------------------------------
# 3. The shape.

## The floor as a graph of places (a room, a square of hall, a stair cell): which cells lie on some way round, how
## many independent ways round there are, and how deep the rest goes. {loops, deep, hall (deepest blind hall), walk,
## round: PackedByteArray by pos_index}.
static func ways_round(p: Floor.FloorPlan) -> Dictionary:
	var n := p.width * p.height * 2
	var par := PackedInt32Array()
	par.resize(n)
	for i in n:
		par[i] = i
	var find := func(x: int) -> int:
		while par[x] != x:
			par[x] = par[par[x]]
			x = par[x]
		return x
	var first := {}
	for i in n:
		var q := Floor.pos_from_index(p, i)
		if not Floor.is_walkable(p, q.level, q.x, q.y):
			continue
		var r := Floor.room_id_at(p, q.level, q.x, q.y)
		if r >= 0:
			if first.has(r):
				par[find.call(i)] = find.call(first[r])
			else:
				first[r] = i
		elif Floor.cell_at(p, q.level, q.x, q.y) == Floor.CORRIDOR:
			var square := true
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				square = square and Floor.cell_at(p, q.level, q.x + d.x, q.y + d.y) == Floor.CORRIDOR
			if square:
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					par[find.call(i)] = find.call(i + d.x + d.y * p.width)
	var a := Floor.adjacency_of(p)
	var adj := {}
	var edges := 0
	for i in n:
		for k in range(a.start[i], a.start[i + 1]):
			var j := a.list[k]
			var u: int = find.call(i)
			var v: int = find.call(j)
			if j <= i or u == v:
				continue
			if not adj.has(u):
				adj[u] = []
			if not adj.has(v):
				adj[v] = []
			adj[u].append(v)
			adj[v].append(u)
			edges += 1
	var degree := {}
	var ends: Array[int] = []
	for u: int in adj:
		degree[u] = (adj[u] as Array).size()
		if int(degree[u]) <= 1:
			ends.append(u)
	var gone := {}
	while not ends.is_empty():
		var u: int = ends.pop_back()
		if gone.has(u):
			continue
		gone[u] = true
		for v: int in adj[u]:
			if not gone.has(v):
				degree[v] = int(degree[v]) - 1
				if int(degree[v]) == 1:
					ends.append(v)
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	var round_ := PackedByteArray()
	round_.resize(n)
	var queue := PackedInt32Array()
	var walk := 0
	for i in n:
		var q := Floor.pos_from_index(p, i)
		if Floor.is_walkable(p, q.level, q.x, q.y):
			walk += 1
			var u: int = find.call(i)
			if adj.has(u) and not gone.has(u):
				round_[i] = 1
				dist[i] = 0
				queue.append(i)
	var head := 0
	var deep := 0
	var hall := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var q := Floor.pos_from_index(p, i)
		deep = maxi(deep, dist[i])
		if Floor.cell_at(p, q.level, q.x, q.y) == Floor.CORRIDOR:
			hall = maxi(hall, dist[i])
		for k in range(a.start[i], a.start[i + 1]):
			if dist[a.list[k]] < 0:
				dist[a.list[k]] = dist[i] + 1
				queue.append(a.list[k])
	return {"loops": edges - adj.size() + 1, "deep": deep, "hall": hall, "walk": walk, "round": round_}

## How far one sees: [the farthest anyone can (m), the farthest from an average spot (m)], from a sample of cells.
static func far_seen(p: Floor.FloorPlan, dist: PackedInt32Array) -> Array[float]:
	var cells: Array[Floor.Pos] = []
	for i in dist.size():
		if dist[i] >= 0:
			cells.append(Floor.pos_from_index(p, i))
	var most := 0.0
	var sum := 0.0
	var n := 0
	for k in range(0, cells.size(), 37):
		var a := Sight.eye_point(Move.body_at_cell(p, cells[k]), 1.65)
		var best := 0.0
		for m in range(0, cells.size(), 5):
			var b := Sight.eye_point(Move.body_at_cell(p, cells[m]), 1.65)
			var d := Vector2(a.x - b.x, a.z - b.z).length()
			if d > best and Sight.has_line_of_sight(p, a, b):
				best = d
		most = maxf(most, best)
		sum += best
		n += 1
	return [most, sum / n]

## The ring's deepest dead end over 200 seeds, in cells (a quick run's few seeds may not hold one so deep).
const DEAD_END := 18.0

func test_as_big_as_far_and_as_open_as_the_ring(t: T) -> void:
	for depth: int in [1, 2, 3]:
		var got := {}
		for kind: StringName in BOTH:
			var g := {"walkable": [], "farthest": [], "average": [], "resident": [], "rooms": [], "longest hall": [], "loops": [], "dead end": [], "blind hall": [], "seen most": [], "seen average": []}
			for i in seeds_of(t):
				var p := Clinic.generate_clinic("seed-%d" % i, depth, 0, 0, kind)
				var w := ways_round(p)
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
				g["walkable"].append(float(w["walk"]))
				g["farthest"].append(float(far))
				g["average"].append(sum / float(w["walk"]))
				g["resident"].append(float(dist[Floor.pos_index(p, p.entity_start)]))
				g["rooms"].append(float(p.rooms.size()))
				g["longest hall"].append(float(hall))
				g["loops"].append(float(w["loops"]))
				g["dead end"].append(float(w["deep"]))
				g["blind hall"].append(float(w["hall"]))
				if i < (10 if t.quick else 40):
					var seen := far_seen(p, dist)
					g["seen most"].append(seen[0])
					g["seen average"].append(seen[1])
			got[kind] = g
		var r: Dictionary = got[&"ring"]
		var s: Dictionary = got[&"spine"]
		var line: Array[String] = []
		for k: String in r:
			line.append("%s %.1f (%.0f-%.0f) / %.1f (%.0f-%.0f)" % [k, _mean(r[k]), (r[k] as Array).min(), (r[k] as Array).max(), _mean(s[k]), (s[k] as Array).min(), (s[k] as Array).max()])
		t.note("floor %d, ring / spine: %s" % [depth, "; ".join(line)])
		for lim: Array in [["walkable", 0.88, 1.12], ["farthest", 0.85, 1.12], ["average", 0.85, 1.12], ["rooms", 0.9, 1.1], ["seen most", 0.8, 1.1], ["seen average", 0.8, 1.1]]:
			var share := _mean(s[lim[0]]) / _mean(r[lim[0]])
			t.check(share >= float(lim[1]) and share <= float(lim[2]), "floor %d: %s is %.2f of the ring's (%.2f to %.2f)" % [depth, lim[0], share, lim[1], lim[2]])
		t.check((s["longest hall"] as Array).max() <= (r["longest hall"] as Array).max() + 1.0, "floor %d: no hall longer than the ring's longest by more than a cell (%.0f, %.0f)" % [depth, (s["longest hall"] as Array).max(), (r["longest hall"] as Array).max()])
		t.check((s["dead end"] as Array).max() <= DEAD_END, "floor %d: no dead end deeper than the ring's deepest, %.0f (%.0f)" % [depth, DEAD_END, (s["dead end"] as Array).max()])
		t.check((s["blind hall"] as Array).max() <= 2.0, "floor %d: no hall ends blind more than two cells on (%.0f)" % [depth, (s["blind hall"] as Array).max()])
		t.check((s["loops"] as Array).min() >= 8.0, "floor %d: at least eight ways round (%.0f)" % [depth, (s["loops"] as Array).min()])
		t.check((s["farthest"] as Array).min() >= Clinic.FAR_LEAST, "floor %d: the far side is never near the lift (%.0f cells at least)" % [depth, (s["farthest"] as Array).min()])
		t.check((s["resident"] as Array).min() >= 36.0, "floor %d: the resident starts well away from the lift (%.0f cells at least)" % [depth, (s["resident"] as Array).min()])

## It is another floor to walk, not the ring with its rooms moved: the halls downstairs do not go round.
func test_it_is_another_way_to_lay_a_floor(t: T) -> void:
	for kind: StringName in BOTH:
		var closed := 0
		var n := seeds_of(t) / 2
		for i in n:
			var p := Clinic.generate_clinic("seed-%d" % i, 1 + i % 3, 0, 0, kind)
			closed += 1 if halls_go_round(p) else 0
		if kind == &"ring":
			t.eq(closed, n, "the ring's halls downstairs go round")
		else:
			t.eq(closed, 0, "the spine's do not: the way round is through the wards")

## Someone at the lift's doors who knows only the halls has two ways to run: wherever in the halls near the lift the
## resident stands, they can still get RUN_FAR cells away without a step past it, and without going into a room (but the
## lift's own and the atrium). How often it saves them is in prop_blackout.
const RUN_FAR := 40

func test_two_ways_to_run_from_the_lift(t: T) -> void:
	for kind: StringName in BOTH:
		var tried := 0
		var least := 1 << 30
		var bad := 0
		for i in seeds_of(t):
			var p := Clinic.generate_clinic("seed-%d" % i, 1 + i % 3, 0, 0, kind)
			var open := _by_halls(p, null)
			for idx in open.size():
				if open[idx] < 4 or open[idx] > 12:
					continue
				var at := Floor.pos_from_index(p, idx)
				if Floor.cell_at(p, at.level, at.x, at.y) != Floor.CORRIDOR:
					continue
				var far := 0
				for d in _by_halls(p, at):
					far = maxi(far, d)
				tried += 1
				least = mini(least, far)
				bad += 1 if far < RUN_FAR else 0
				if far < RUN_FAR and bad <= 3:
					t.check(false, "%s seed-%d/%d: with the hall shut at %d,%d one gets %d cells away" % [kind, i, 1 + i % 3, at.x, at.y, far])
		if kind == &"spine":
			t.eq(bad, 0, "spots near the lift that shut a runner in")
			t.check(tried > 0, "spots were tried (%d)" % tried)
		t.note("%s: %d spots near the lift, the least run past one %d cells, %d under %d" % [kind, tried, least, bad, RUN_FAR])

## Cells from the landing by the halls, the stairs, the lift's room and the atrium alone, with the hall shut for a cell
## round `shut`.
static func _by_halls(p: Floor.FloorPlan, shut: Floor.Pos) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(p.width * p.height * 2)
	dist.fill(-1)
	var start := Floor.pos_index(p, p.landing)
	dist[start] = 0
	var queue := PackedInt32Array([start])
	var a := Floor.adjacency_of(p)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for k in range(a.start[i], a.start[i + 1]):
			var j := a.list[k]
			if dist[j] >= 0:
				continue
			var q := Floor.pos_from_index(p, j)
			var c := Floor.cell_at(p, q.level, q.x, q.y)
			if c == Floor.ROOM and not p.rooms[Floor.room_id_at(p, q.level, q.x, q.y)].kind in [&"lobby", &"atrium"]:
				continue
			if shut != null and c == Floor.CORRIDOR and q.level == shut.level and maxi(absi(q.x - shut.x), absi(q.y - shut.y)) <= 1:
				continue
			dist[j] = dist[i] + 1
			queue.append(j)
	return dist

## Whoever goes round by the back passage finds a door on it, on every floor, and the rooms there are rooms like any
## other: as many of them have somewhere to hide, and drawers or a gurney that can hold something, as of the other small
## rooms downstairs. (Which of those pieces can be searched goes by the walk from the lift, the furthest first
## (sim/findables.gd): on either skeleton the rooms this near it seldom or never have one.)
func test_the_back_passage_has_rooms_worth_opening(t: T) -> void:
	var by_doors := {}
	var here := {"rooms": 0, "hide": 0, "drawers": 0, "search": 0}
	var there := {"rooms": 0, "hide": 0, "drawers": 0, "search": 0}
	var holds: Dictionary = Findables.SEARCHABLE[&"clinic"][&"exam"]
	for i in seeds_of(t):
		for depth: int in [1, 2, 3]:
			var sd := "seed-%d" % i
			var p := Clinic.generate_clinic(sd, depth, 0, 0, Clinic.SPINE)
			var tag := "%s/%d" % [sd, depth]
			var on := {}
			for c in p.passage:
				on[c] = true
				t.check(Floor.cell_at(p, 0, c % p.width, c / p.width) == Floor.CORRIDOR, "%s: the passage is hall" % tag)
			t.check(on.size() >= 14, "%s: the plan says where the passage is (%d cells)" % [tag, on.size()])
			var rooms := {}
			for d in p.doors:
				if d.level != 0:
					continue
				for end: Array in [[d.ax, d.ay, d.bx, d.by], [d.bx, d.by, d.ax, d.ay]]:
					var r := Floor.room_id_at(p, 0, end[2], end[3])
					if on.has(int(end[1]) * p.width + int(end[0])) and r >= 0 and p.rooms[r].kind != &"atrium":
						rooms[r] = true
			t.check(rooms.size() >= 2, "%s: two rooms or more open on the passage (%d)" % [tag, rooms.size()])
			by_doors[rooms.size()] = int(by_doors.get(rooms.size(), 0)) + 1
			if i >= 40:
				continue
			var hides := {}
			for h in Hides.hides_for(p, sd):
				hides[h.room] = true
			var search := {}
			for q in Findables.spots_for(p, sd, depth):
				search[q.room] = true
			var drawers := {}
			for q in Furniture.pieces_for(p, sd, depth):
				if q.hide < 0 and holds.has(q.kind):
					drawers[q.room] = true
			# On every floor, not only as a share: a closet of one cell would be a door and nothing behind it.
			var good := rooms.keys().filter(func(id: int) -> bool: return p.rooms[id].kind == &"exam" and hides.has(id))
			t.check(good.size() >= 1, "%s: one of the rooms on the passage is a proper room, with somewhere to hide" % tag)
			for r in p.rooms:
				if r.level != 0 or r.kind != &"exam":
					continue
				var g := here if rooms.has(r.id) else there
				g["rooms"] += 1
				g["hide"] += 1 if hides.has(r.id) else 0
				g["drawers"] += 1 if drawers.has(r.id) else 0
				g["search"] += 1 if search.has(r.id) else 0
	for k: String in ["hide", "drawers"]:
		var a := float(here[k]) / float(here["rooms"])
		var b := float(there[k]) / float(there["rooms"])
		t.check(a >= b - 0.1, "%s: in %.2f of the small rooms on the passage, %.2f of the others" % [k, a, b])
	t.note("floors by rooms on the passage: %s; small rooms on it / elsewhere downstairs: %s / %s" % [by_doors, here, there])

## The passage's rail is not the streets': another colour, and a paler one, at every stage of the grime. Drawn on the
## passage's walls and on no other's, and not at all on a floor laid the old way.
func test_the_back_passage_does_not_look_like_a_street(t: T) -> void:
	for k in 11:
		var dirt := k / 10.0
		for j in Level.BUMPER_COLOURS.size():
			var street := Level.bumper_colour(j, dirt, false)
			var service := Level.bumper_colour(j, dirt, true)
			t.check(service.get_luminance() >= street.get_luminance() * 1.15, "grime %.1f, band %d: paler (%.2f, %.2f)" % [dirt, j, service.get_luminance(), street.get_luminance()])
			t.check(service.r - service.b >= 0.12 and street.r - street.b <= 0.03, "grime %.1f, band %d: warm where the street's is cold" % [dirt, j])
	for kind: StringName in BOTH:
		var p := Clinic.generate_clinic("seed-0", 1, 0, 0, kind)
		var lv := Level.new()
		lv.build(PlanDump.dump(p, Run.car_geometry(p)), "seed-0", p)
		var want := {}
		for c in p.passage:
			want[Vector2i(c % p.width, c / p.width)] = true
		var wrong := 0
		var seen := {}
		for c in lv.get_children():
			if not c is MeshInstance3D or not String(c.name).ends_with("bumper"):
				continue
			var arrays := (c as MeshInstance3D).mesh.surface_get_arrays(0)
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var facing: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var col: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(at.size()))
			for k in range(0, tris.size(), 3):
				var v := tris[k]
				if minf(absf(facing[v].x), absf(facing[v].z)) > 0.01:
					continue  # the turned end of a rail, at a corner or a doorway
				# A hand off the middle of the piece: well inside the cell it faces.
				var mid := (at[v] + at[tris[k + 1]] + at[tris[k + 2]]) / 3.0 + _side_of(facing[v]) * 0.3
				var cell := Vector2i(floori(mid.x / Level.S), floori(mid.z / Level.S))
				var service := col[v].r - col[v].b >= 0.1
				if service:
					seen[cell] = true
				wrong += 1 if service != (at[v].y < Level.LH and want.has(cell)) else 0
		t.eq(wrong, 0, "%s: pieces of rail in the wrong colour for where they are" % kind)
		t.check(seen.size() == 0 if kind == &"ring" else seen.size() >= want.size() - 2, "%s: the rail is there (%d of %d cells)" % [kind, seen.size(), want.size()])
		lv.free()

## The level direction a face looks, along x or z.
static func _side_of(n: Vector3) -> Vector3:
	return Vector3(signf(n.x), 0, 0) if absf(n.x) > absf(n.z) else Vector3(0, 0, signf(n.z))

## Whether the halls of the ground floor alone, without a room or a stair, hold a way round.
static func halls_go_round(p: Floor.FloorPlan) -> bool:
	var cells := 0
	var steps := 0
	var squares := 0
	for y in p.height:
		for x in p.width:
			if Floor.cell_at(p, 0, x, y) != Floor.CORRIDOR:
				continue
			cells += 1
			var e := Floor.cell_at(p, 0, x + 1, y) == Floor.CORRIDOR
			var s := Floor.cell_at(p, 0, x, y + 1) == Floor.CORRIDOR
			steps += (1 if e else 0) + (1 if s else 0)
			squares += 1 if e and s and Floor.cell_at(p, 0, x + 1, y + 1) == Floor.CORRIDOR else 0
	# Euler: pieces - ways round = cells - steps + squares; the halls are one piece.
	return cells - steps + squares < 1

# ---------------------------------------------------------------------------------------------
# 4. The dangers and the lens lock.

func test_the_dangers_and_the_lens_lock_are_there_as_often(t: T) -> void:
	var n := seeds_of(t)
	var got := {}
	for kind: StringName in BOTH:
		Clinic.test_skeleton = kind
		var g := {}
		for i in n:
			var s := PropLock._floor_of("pz1-%d" % i, ["all", "lens_lock"])
			t.eq(s.plan.skeleton, &"" if kind == &"ring" else Clinic.SPINE, "the floor asked for")
			var on := {}
			for r: Dictionary in PropLock._records(s, false):
				on[r["kind"]] = true
			if not PropLock._records(s).is_empty():
				on[&"lens_lock"] = true
			on[&"any danger"] = not PropLock._records(s, false).is_empty()
			for k: StringName in on:
				g[k] = int(g.get(k, 0)) + (1 if on[k] else 0)
		got[kind] = g
	Clinic.test_skeleton = &""
	var ring: Dictionary = got[&"ring"]
	var spine: Dictionary = got[&"spine"]
	var line: Array[String] = []
	for k: StringName in ring:
		line.append("%s %d / %d" % [k, ring[k], spine.get(k, 0)])
		var slack := maxi(4, ceili(n * 0.1))
		t.check(int(spine.get(k, 0)) >= int(ring[k]) - slack, "%s: on %d of %d floors on the spine, %d on the ring" % [k, spine.get(k, 0), n, ring[k]])
	t.note("first floors of %d with one, ring / spine: %s" % [n, ", ".join(line)])

# ---------------------------------------------------------------------------------------------
# 5. A chase.

## One player alone who never looks back (looking would hold it), with the Orderly hunting them. They know the floor
## and run its ways round, never into a dead end. `home` false, the free ride: it starts 8 to 14 cells off and they only
## walk, which costs them nothing. `home` true, the bad moment: it starts 4 to 7 cells off, they are out of breath and
## sprint when they can (the paced tank), and make for the lift whenever they would be first at every step of the way.
## Ends when caught, home, or after `limit` seconds. Returns [&"caught" | &"home" | &"free", seconds].
static func flight(p: Floor.FloorPlan, sd: String, home: bool, limit: float) -> Array:
	var rng := Rng.make_rng(sd + ":flight")
	var round_: PackedByteArray = ways_round(p)["round"]
	var from_lift := Floor.distances_from(p, p.landing)
	var far := 0
	for d in from_lift:
		far = maxi(far, d)
	var starts: Array[int] = []
	for i in from_lift.size():
		if round_[i] == 1 and from_lift[i] * 2 >= far:
			starts.append(i)
	var at := Floor.pos_from_index(p, starts[rng.int_in(0, starts.size() - 1)])
	var from_me := Floor.distances_from(p, at)
	var theirs: Array[int] = []
	for i in from_me.size():
		if from_me[i] >= (4 if home else 8) and from_me[i] <= (7 if home else 14) and round_[i] == 1:
			theirs.append(i)
	var o := PropFix.hunter(p, Floor.pos_from_index(p, theirs[rng.int_in(0, theirs.size() - 1)]))
	var solids := Furniture.solids_of(p, true)
	var body := Move.body_at_cell(p, at)
	var tank := Stamina.Stamina.make(0.0, true, Stamina.PACED_SPRINT_SECONDS)
	var walk: Follow.PathWalk = null
	var rethink := 0.0
	var yaw := 0.0
	var secs := 0.0
	while secs < limit:
		secs += DT
		rethink -= DT
		if rethink <= 0.0 or walk == null or Follow.path_done(p, walk, body):
			rethink = 1.5
			var here := Move.cell_of(p, body)
			var mine := Floor.distances_from(p, here)
			var its := Floor.distances_from(p, Move.cell_of(p, o.body))
			var goal: Floor.Pos = null
			if home and its[Floor.pos_index(p, p.landing)] > mine[Floor.pos_index(p, p.landing)] and _clear(Floor.find_path(p, here, p.landing), p, its):
				goal = p.landing
			if goal == null:
				var best := -INF
				for i in mine.size():
					if round_[i] == 0 or mine[i] < 4 or mine[i] > 20 or its[i] < mine[i] + 2:
						continue
					var score := its[i] - 0.25 * mine[i]
					if score > best:
						best = score
						goal = Floor.pos_from_index(p, i)
			if goal != null:
				var path := Floor.find_path(p, here, goal)
				walk = Follow.PathWalk.make(path, 1) if path.size() > 1 else null
		var gap := Vector2(o.body.x - body.x, o.body.z - body.z).length() if o.body.level == body.level else INF
		var gait := Stamina.gait_for(tank, home and gap < 10.0, false, walk != null, INF)
		var before := body
		if walk != null:
			body = Follow.step_path_walk(p, walk, body, Stamina.speed_for(gait) * DT, Bot.BOT_RADIUS, solids)
		var went := Vector2(body.x - before.x, body.z - before.z).length()
		tank = Stamina.step_stamina(tank, gait, went / DT, DT)
		if went > 1e-6:
			yaw = Entity.yaw_toward(body.x - before.x, body.z - before.z)
		if home and Move.cell_of(p, body).equals(p.landing):
			return [&"home", secs]
		var players: Array[Entity.PlayerView] = [PropFix.view("p0", body, yaw, true)]
		var r := Entity.step_entity(p, o, players, DT, PropFix.HUNT, true, 1, solids, false, 1.0)
		o = r.state
		for e in r.events:
			if str(e["type"]) == "caught":
				return [&"caught", secs]
	return [&"free", secs]

## Whether a player on `path` is ahead of the Orderly at every cell of it.
static func _clear(path: Array[Floor.Pos], p: Floor.FloorPlan, its: PackedInt32Array) -> bool:
	for k in path.size():
		if its[Floor.pos_index(p, path[k])] <= k + 1:
			return false
	return not path.is_empty()

func test_nobody_circles_it_for_nothing_and_nobody_is_trapped_more(t: T) -> void:
	var n := 5 if t.quick else 40
	var limit := 60.0
	var got := {}
	for kind: StringName in BOTH:
		var walks := {&"caught": 0, &"home": 0, &"free": 0}
		var runs := {&"caught": 0, &"home": 0, &"free": 0}
		var times: Array[float] = []
		for i in n:
			var p := Clinic.generate_clinic("seed-%d" % i, 1 + i % 3, 0, 0, kind)
			var a := flight(p, "walk-%d" % i, false, limit)
			walks[a[0]] = int(walks[a[0]]) + 1
			times.append(float(a[1]))
			var b := flight(p, "home-%d" % i, true, limit)
			runs[b[0]] = int(runs[b[0]]) + 1
		times.sort()
		got[kind] = {"free": int(walks[&"free"]), "lost": int(runs[&"caught"]), "half": times[n / 2]}
		t.note("%s: walking round it, %d of %d caught within %.0f s, half of them by %.0f s; out of breath and making for the lift, %d home, %d caught, %d still running" % [
			kind, walks[&"caught"], n, limit, times[n / 2], runs[&"home"], runs[&"caught"], runs[&"free"]])
	var ring: Dictionary = got[&"ring"]
	var spine: Dictionary = got[&"spine"]
	var slack := maxi(2, ceili(n * 0.1))
	t.check(int(spine["free"]) <= int(ring["free"]) + slack, "no more walk round it for ever than on the ring (%d, %d of %d)" % [spine["free"], ring["free"], n])
	if not t.quick:
		t.check(float(spine["half"]) <= float(ring["half"]) * 1.35 + 3.0, "nor for much longer (half caught by %.0f s, %.0f s)" % [spine["half"], ring["half"]])
	t.check(int(spine["lost"]) <= int(ring["lost"]) + slack, "no more are caught on the way to the lift than on the ring (%d, %d of %d)" % [spine["lost"], ring["lost"], n])
