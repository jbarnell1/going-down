# SPD3: a floor made on the ride (client/build_ahead.gd, client/main.gd "a floor made ahead"), a few milliseconds a frame,
# is the very floor that was made in one go on arrival:
#  1. every place, over several seeds: the same nodes in the same order, with the same places, meshes, materials, lamps and
#     metas, made in slices outside the tree and made in one go inside it; the Hanging Ward's world likewise;
#  2. dropped anywhere in the middle, nothing of it is left;
#  3. in the game: the floor is ready when the car is there, and under the Ward no floor plan is drawn; a host's move, a
#     lost connection and leaving in the middle of a ride leave nothing behind, and the next floor is right.
extends RefCounted

const T = preload("res://tests/t.gd")
const Game = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const BuildAhead = preload("res://client/build_ahead.gd")
const Level = preload("res://client/level.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Hides = preload("res://sim/hides.gd")
const LocalRoom = preload("res://net/local_room.gd")
const WardFloor = preload("res://client/ward/floor.gd")
const Cameras = preload("res://sim/cameras.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const PrisonView = preload("res://client/prison_view.gd")
const WearWard = preload("res://client/wear_ward.gd")
const WallDress = preload("res://client/clinic_dress.gd")
const LightPairs = preload("res://tests/test_light_pairs.gd")

# --- a tree as plain words ---

static var _digits: RegEx = null
static func _name(n: String) -> String:
	if not n.begins_with("@"):
		return n
	if _digits == null:
		_digits = RegEx.create_from_string("[0-9]+")
	return _digits.sub(n, "", true)   # the engine's own running number for a node without a name

## One value; `seen` keeps every resource already told, so a shared one is told once and stays known as shared.
static func _val(v: Variant, seen: Dictionary, depth := 0) -> Variant:
	if v is Object:
		if not is_instance_valid(v):
			return "null"
		if v is Node:
			return "node " + _name(String((v as Node).name))
		if v is Resource:
			return _res(v, seen, depth)
		return "object " + (v as Object).get_class()
	if v is Dictionary:
		var out := []
		for k: Variant in v:
			out.append([str(_val(k, seen, depth + 1)), _val((v as Dictionary)[k], seen, depth + 1) if depth < 6 else "deep"])
		return out
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _val(x, seen, depth + 1)) if depth < 6 else "deep"
	if v is Callable or v is Signal or v is RID:
		return "call"
	return str(hash(v)) if typeof(v) >= TYPE_PACKED_BYTE_ARRAY else var_to_str(v)

static func _res(r: Resource, seen: Dictionary, depth: int) -> Variant:
	if seen.has(r):
		return "again %d" % seen[r]
	seen[r] = seen.size()
	if r.resource_path != "" and not r.resource_path.contains("::"):
		return "file " + r.resource_path
	var out: Array = [r.get_class()]
	if r is ArrayMesh:
		var m := r as ArrayMesh
		for i in m.get_surface_count():
			out.append([m.surface_get_primitive_type(i), hash(m.surface_get_arrays(i)), _val(m.surface_get_material(i), seen, depth + 1)])
		return out
	if r is ImageTexture:
		out.append(hash((r as ImageTexture).get_image().get_data()))
		return out
	if depth > 6:
		return out
	for p: Dictionary in r.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_STORAGE and str(p["name"]) not in ["resource_path", "resource_scene_unique_id", "script"]:
			out.append([p["name"], _val(r.get(p["name"]), seen, depth + 1)])
	return out

static func describe(n: Node, out: PackedStringArray, seen: Dictionary, path := "") -> PackedStringArray:
	var at := path + "/" + _name(String(n.name))
	var row := [n.get_class(), (n.get_script() as Script).resource_path if n.get_script() != null else "", n.get_groups().map(func(g: StringName) -> String: return String(g)).filter(func(g: String) -> bool: return not g.begins_with("_"))]
	for p: Dictionary in n.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_STORAGE and str(p["name"]) not in ["script", "process_mode", "owner", "multiplayer", "name"]:
			row.append([p["name"], _val(n.get(p["name"]), seen)])
	for k: StringName in n.get_meta_list():
		row.append(["meta " + k, _val(n.get_meta(k), seen)])
	out.append(at + " " + str(row))
	for c: Node in n.get_children():
		describe(c, out, seen, at)
	return out

static func _first_other(a: PackedStringArray, b: PackedStringArray) -> String:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			var k := 0
			while k < mini(a[i].length(), b[i].length()) and a[i][k] == b[i][k]:
				k += 1
			return "row %d: %s ... %s  against  %s" % [i, a[i].left(90), a[i].substr(maxi(0, k - 60), 140), b[i].substr(maxi(0, k - 60), 140)]
	return "%d rows against %d" % [a.size(), b.size()]

static func _world(tree: SceneTree) -> Node3D:
	var w := Node3D.new()
	tree.root.add_child(w)
	return w

static func _new_level() -> Level:
	var lv := Level.new()
	lv.name = "Level"
	return lv

## Works a job to its end in slices of `us`.
static func _slices(job: BuildAhead, us: int) -> bool:
	for i in 200000:
		if job.work(us):
			return true
	return false

func test_every_place_is_the_same_made_in_slices(t: T) -> void:
	var floors := []
	for seed_text: String in (["spd3-a", "spd3-b"] if t.quick else ["spd3-a", "spd3-b", "spd3-c", "spd3-d", "spd3-e"]):
		for depth: int in ([0, 1, 2, 3, 4, 5, 7, 9] if not t.quick else ([0, 1, 2, 3, 4, 7] if seed_text == "spd3-a" else [5, 9])):
			floors.append([seed_text, depth])
	_same_in_slices(t, floors, 6, false)

## The floors a crew comes to a second and a third time, with what has come off them (client/wear*.gd): the ruin is made in
## slices too. (The Ward's are below.)
func test_the_ruined_floors_are_the_same_made_in_slices(t: T) -> void:
	var floors := []
	for seed_text: String in (["spd3-w"] if t.quick else ["spd3-w", "spd3-x", "spd3-y"]):
		for depth: int in [8, 10, 11, 12, 14, 15, 17, 18, 19, 21]:
			floors.append([seed_text, depth])
	_same_in_slices(t, floors, 5, true)

static func _same_in_slices(t: T, floors: Array, kinds: int, ruined: bool) -> void:
	var original := Session.deck
	Session.deck = Places.with_reactor(Places.with_cycles(Places.FULL))   # (each place comes again, seven floors down)
	var tree := Engine.get_main_loop() as SceneTree
	var places := {}
	for f: Array in floors:
		var seed_text := str(f[0])
		var depth := int(f[1])
		var p := Session.plan_for(seed_text, depth)
		var dict := PlanDump.dump(p, Session.car_for(p), true)
		var its_hides := Hides.hides_for(p, p.seed)
		var world := _world(tree)
		seed(7)
		var whole := _new_level()
		world.add_child(whole)
		whole.build(dict, seed_text, p, its_hides)
		var want := describe(whole, PackedStringArray(), {})
		whole.free()
		seed(7)
		var sliced := _new_level()
		var job := BuildAhead.new([func() -> void: await sliced.build(dict, seed_text, p, its_hides)] as Array[Callable])
		t.check(_slices(job, 1500), "%s %d is finished in slices" % [seed_text, depth])
		t.check(job.turns > 5, "%s %d took several frames (%d)" % [seed_text, depth, job.turns])
		world.add_child(sliced)
		var got := describe(sliced, PackedStringArray(), {})
		t.check(want == got, "%s %d (%s): the same floor in slices as in one go: %s" % [seed_text, depth, p.place, _first_other(want, got) if want != got else ""])
		t.check(want.size() > 20, "%s %d: there is a floor to compare (%d nodes)" % [seed_text, depth, want.size()])
		if ruined:
			t.check(_is_ruined(want), "%s %d (%s): it is a ruined one" % [seed_text, depth, p.place])
		places[p.place] = maxi(int(places.get(p.place, 0)), job.longest)
		world.free()
	t.check(places.size() >= kinds, "every place was looked at: %s" % [places.keys()])
	t.note("longest slice of 1.5 ms asked, by place (us): %s" % [places])
	Session.deck = original

## Whether client/wear*.gd was at it: each leaves a meta of that name.
static func _is_ruined(rows: PackedStringArray) -> bool:
	for row in rows:
		if row.contains("meta wear"):
			return true
	return false

func test_the_ward_is_the_same_made_in_slices(t: T) -> void:
	if not ResourceLoader.exists(WardFloor.View.RIGGER_PATH):
		t.note("without the Ward's files: not looked at")
		return
	var tree := Engine.get_main_loop() as SceneTree
	for run: Array in [[11, 6], [12, 6], [13, 13], [14, 20]]:   # (from its second visit on its houses are worn)
		var seed_value := int(run[0])
		var wire: Array = [2, 100, 0, 1, 1, 1] if seed_value != 12 else []
		var world := _world(tree)
		seed(7)
		var whole := WardFloor.new()
		whole.depth = int(run[1])
		whole.setup(seed_value, true, 3, wire)
		world.add_child(whole)
		t.check(whole.view.made, "made in one go")
		var want := describe(whole, PackedStringArray(), {})
		whole.free()
		seed(7)
		var sliced := WardFloor.new()
		sliced.visible = false
		sliced.process_mode = Node.PROCESS_MODE_DISABLED
		var work := func() -> void:
			sliced.depth = int(run[1])
			sliced.setup(seed_value, true, 0, wire)
			world.add_child(sliced)
			while not sliced.view.made:
				await BuildAhead.next()
		var job := BuildAhead.new([work] as Array[Callable])
		t.check(_slices(job, 1500) and job.turns > 5, "the Ward is made in slices (%d)" % job.turns)
		sliced.join_here(3)
		var got := describe(sliced, PackedStringArray(), {})
		t.check(want == got, "Ward %d, floor %d: the same in slices as in one go: %s" % [seed_value, run[1], _first_other(want, got) if want != got else ""])
		t.eq(sliced.view.has_meta(WearWard.GROUP), int(run[1]) > 6, "floor %d: worn from the second visit on" % run[1])
		world.free()

func test_dropped_in_the_middle_nothing_is_left(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.with_reactor(Places.FULL)
	for depth: int in [0, 1, 2, 3, 4, 5, 7]:
		var p := Session.plan_for("spd3-drop", depth)
		var dict := PlanDump.dump(p, Session.car_for(p), true)
		var its_hides := Hides.hides_for(p, p.seed)
		for stop: int in ([4, 25] if t.quick else [1, 2, 4, 8, 16, 32, 64]):
			var nodes := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
			var lv := _new_level()
			var job := BuildAhead.new([func() -> void: await lv.build(dict, "spd3-drop", p, its_hides)] as Array[Callable])
			for i in stop:
				job.work(1000)
			t.check(nodes < int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), "something of it was there")
			job = null
			lv.free()
			t.eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), nodes, "floor %d dropped after %d frames: no node left" % [depth, stop])
	t.check(not BuildAhead.due(), "and nobody else's building stops")
	Session.deck = original

## What is worked out a piece at a time besides the drawing: the plan of a garden, the walls' edges and the cameras.
func test_the_pieces_are_the_whole(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.with_reactor(Places.FULL)
	var seen := 0
	for seed_text: String in ["spd3-a", "spd3-b"]:
		for depth: int in [1, 2, 3, 4, 5, 7, 8]:
			var p := Session.plan_for(seed_text, depth)
			var blocks := Cameras._blocks(p, [])
			var rooms := {}
			for i in p.rooms.size():
				rooms[i] = Cameras.room_at(p, blocks, i)
			var cams := Cameras.for_plan(p)
			seen += cams.size()
			t.eq(var_to_str(Cameras.for_plan(p, [], rooms)), var_to_str(cams), "%s %d: the same cameras room by room" % [seed_text, depth])
			var car := Session.car_for(p)
			t.eq(var_to_str(PlanDump.dump(p, car, true, [PlanDump.edges_of(p, 0), PlanDump.edges_of(p, 1)])), var_to_str(PlanDump.dump(p, car, true)), "%s %d: the same walls storey by storey" % [seed_text, depth])
	t.check(seen > 20, "there are cameras to compare (%d)" % seen)
	for depth: int in [5, 12]:
		var garden: Object = null
		for attempt: int in Arboretum.TRIES:
			garden = Arboretum.one_try("spd3-g", depth, attempt)
			if garden != null:
				break
		var whole := Arboretum.generate_arboretum("spd3-g", depth)
		t.eq(var_to_str(PlanDump.dump(garden, Session.car_for(garden), true)), var_to_str(PlanDump.dump(whole, Session.car_for(whole), true)), "garden %d: the same try by try" % depth)
	Session.deck = original

## The views of a floor's dangers and the recreation room's machines: a few a frame while the doors are shut, all of them
## at once when they are open.
func test_the_views_come_a_few_a_frame_behind_shut_doors(t: T) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for shut: bool in [true, false]:
		var dv := DangersView.new()
		tree.root.add_child(dv)
		dv.setup({"plan": null, "place": "clinic", "depth": 1, "level": null, "floor_seed": "x"})
		dv.doors_shut = shut
		dv.make_us = 0
		var recs := []
		for i in 4:
			recs.append({"id": i, "kind": "test_tile", "x": i * 2.0, "y": 0.0, "z": 0.0, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []})
		var count: Array[int] = []
		for f in 5:
			dv.update({"r": recs}, 1.0 + f, null, 0.016)
			count.append(dv._views.size())
		t.eq(count, [1, 2, 3, 4, 4] if shut else [4, 4, 4, 4, 4], "four dangers, doors %s: one a frame" % ["shut" if shut else "open: all at once, not"])
		dv.free()
		var lv := Level.new()
		lv.build(PrisonView.plain_plan(true), "prison")
		var rv := RecView.new()
		rv.doors_shut = shut
		count = []
		for f in 4:
			rv.update(lv, lv.get_meta(&"prison"), {"bays": [[0, "coin", "idle", 0.0, []], [1, "coin", "idle", 0.0, []], [2, "coin", "idle", 0.0, []]], "plays": [], "allow": [], "ledger": [], "given": []}, {}, "p0", 1.0, 0.016)
			count.append(rv.views.size())
		t.eq(count, [1, 2, 3, 3] if shut else [3, 3, 3, 3], "three machines, doors %s" % ["shut: one a frame" if shut else "open: all at once"])
		lv.free()

## The dressing drawn again clear of the dangers: a little a frame behind the shut doors, at once when they open, and the
## same either way.
func test_the_dressing_is_cleared_a_little_a_frame(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.with_reactor(Places.FULL)
	var tree := Engine.get_main_loop() as SceneTree
	var p := Session.plan_for("spd3-a", 1)
	var dict := PlanDump.dump(p, Session.car_for(p), true)
	var its_hides := Hides.hides_for(p, p.seed)
	var trees := []
	var frames := []
	for way: String in ["open", "shut", "opening"]:
		var world := _world(tree)
		seed(7)
		var lv := _new_level()
		world.add_child(lv)
		lv.build(dict, "spd3-a", p, its_hides)
		var before := describe(lv, PackedStringArray(), {})
		var lock: Dictionary = LightPairs._lock_in_the_way(lv)["r"][0]
		lock.merge({"id": 0, "since": 0.0, "n": []})
		lock["kind"] = "lens_lock"
		var dv := DangersView.new()
		world.add_child(dv)
		dv._ctx = {"level": lv}
		dv._recs[0] = lock   # (its view is not what is looked at)
		dv.doors_shut = way != "open"
		dv.make_us = 1000
		dv.clear_for({"r": [lock, {"id": 1, "kind": "trapdoor", "x": 5.0, "y": 0.0, "z": 5.0, "level": 0, "yaw": 0.0, "state": "idle", "since": 0.0, "n": []}]})
		var n := 0
		while dv._clearing != null and n < 5000:
			if way == "opening" and n == 3:
				dv.doors_shut = false
			dv.clear_some(false)
			n += 1
		frames.append(n)
		var after := describe(lv, PackedStringArray(), {})
		t.check(after != before, "%s: something had to go" % way)
		trees.append(after)
		world.free()
	t.eq(frames[0], 1, "doors open: at once")
	t.check(int(frames[1]) > 5, "doors shut: over several frames (%d)" % frames[1])
	t.eq(frames[2], 4, "and as they open, all that is left")
	t.check(trees[0] == trees[1] and trees[0] == trees[2], "the same whichever way: %s" % (_first_other(trees[0], trees[1]) if trees[0] != trees[1] else ""))
	Session.deck = original

# --- in the game ---

static func _frames(game: Node, n: int) -> void:
	for i in n:
		game._process(1.0 / 60.0)
		OS.delay_usec(16667)

static func _ride(room: LocalRoom, seconds := 6.0) -> void:
	var s: Variant = room.host.state.copy()
	s.phase = &"riding"
	s.going_up = false
	s.timer = seconds
	room.host.state = s

## Frames until the game stands on `depth` (its floor put up).
static func _until(game: Node, depth: int) -> bool:
	for i in 900:
		_frames(game, 1)
		if game.built_depth == depth and game._held.is_empty():
			return true
	return false

static func _start(tree: SceneTree, depth: int) -> Node:
	var game := GameScene.instantiate()
	game.automated = true
	tree.root.add_child(game)
	game.start.playtest_available = true
	_frames(game, 5)
	game._open_playtest()
	game.start.press(str(depth))
	_until(game, depth)
	_frames(game, 90)
	return game

func test_in_the_game(t: T) -> void:
	var original := Session.deck
	var tree := Engine.get_main_loop() as SceneTree
	var game := _start(tree, 4)
	var room := game.link.rc as LocalRoom
	t.eq(game.built_depth, 4, "the game is on floor 4")
	t.check(game._ahead.is_empty(), "nothing is made ahead off a ride")
	# The plan it asks for ahead is the plan everybody makes, a garden's too (which is tried out try by try).
	for seed_text: String in ["spd3-m1", "spd3-m2", "spd3-m3"]:
		for depth: int in [4, 5]:
			game.link.make_next(seed_text, depth, true, true, [] as Array[StringName], false)
			var plain := Places.generate(seed_text, depth, Session.deck, false)
			t.eq(var_to_str(hash(var_to_str(game.link.next_floor["dict"]))), var_to_str(hash(var_to_str(PlanDump.dump(plain, Session.car_for(plain), true)))), "%s %d: the plan made ahead is the plan" % [seed_text, depth])
	game.link.next_floor = {}
	# A ride: the next floor is made on it, outside the tree, and put up on arrival.
	_ride(room)
	_frames(game, 30)
	var early: Variant = game._ahead.get("level")
	t.check(is_instance_valid(early) and not (early as Node).is_inside_tree(), "half a second into the ride the next floor is begun, out of sight")
	t.check(_until(game, 5), "the car gets to floor 5")
	t.check(is_same(game.level, early), "the floor put up is the one made on the ride")
	t.check(game._ahead.is_empty(), "and nothing is kept of the work")
	t.eq(var_to_str(game.cam_feed.cams), var_to_str(Cameras.for_plan(game.link.plan)), "its cameras are the plan's")
	seed(7)
	var fresh := _new_level()
	fresh.shadows = game.level.shadows
	fresh.build(game.link.plan_dict, str(game.snap.get("seed", "")), game.link.plan, game.link.hides)
	t.check(game.level.find_children("*", "MeshInstance3D", true, false).size() >= fresh.find_children("*", "MeshInstance3D", true, false).size(), "with all its meshes")
	fresh.free()
	# To the Ward: its world is made on the ride, and no floor plan is drawn under it.
	_frames(game, 60)
	_ride(room)
	_frames(game, 60)
	var mid: Variant = game._ahead.get("ward")
	for i in 280:
		if is_instance_valid(mid):
			break
		_frames(game, 1)
		mid = game._ahead.get("ward")
	t.check(is_instance_valid(mid) and not (mid as Node3D).visible, "the Ward is made on the ride, unseen")
	t.check(_until(game, 6), "the car gets to the Ward")
	_frames(game, 3)
	t.check(is_same(game._ward_floor, mid) and game._ward_floor.visible and game._ward_floor.can_process(), "the Ward played is the one made on the ride")
	t.check(game.level.bare and game.level.find_children("*", "MeshInstance3D", true, false).is_empty() and game.level.main_lights.is_empty(), "no floor plan is drawn under it")
	t.check(int(game.level.landing.y) == int(game.link.plan.landing.x), "but the level knows its plan")
	# On from it, and in the middle of that ride the host moves the crew: what was begun goes, the floor asked for comes.
	_frames(game, 60)
	_ride(room)
	_frames(game, 60)
	var begun: Variant = game._ahead.get("level")
	t.check(is_instance_valid(begun), "the floor after it is begun")
	t.eq(str(room.host.move_crew(3, LocalRoom.ME)), "", "the host moves the crew to 3")
	t.check(_until(game, 3), "the crew is on 3")
	t.check(not is_instance_valid(begun), "what was begun is gone")
	t.check(not game.level.bare and str(game.level.plan.place) == str(game.link.plan.place) and game.level.find_children("*", "MeshInstance3D", true, false).size() > 20, "floor 3 is all there")
	# The connection drops in the middle of a ride; then a new game.
	_frames(game, 90)
	_ride(room)
	_frames(game, 60)
	begun = game._ahead.get("level")
	t.check(is_instance_valid(begun), "the floor after 3 is begun")
	room.status = "closed"
	_frames(game, 3)
	t.check(game.link == null and not is_instance_valid(begun) and game._ahead.is_empty() and game._held.is_empty(), "the connection lost: nothing is left of it")
	t.check(game.start.screen != "", "and the title is there")
	game.free()
	# Closed in the middle of a ride to the Ward.
	game = _start(tree, 5)
	_ride(game.link.rc as LocalRoom)
	mid = null
	for i in 340:   # (a busy machine draws fewer frames in the six seconds)
		_frames(game, 1)
		mid = game._ahead.get("ward")
		if is_instance_valid(mid):
			break
	begun = game._ahead.get("level")
	t.check(is_instance_valid(begun) and is_instance_valid(mid), "the Ward is on its way")
	game.free()
	t.check(not is_instance_valid(begun) and not is_instance_valid(mid), "the game closed: nothing is left")
	Session.deck = original

func test_a_wrong_guess_and_an_unfinished_floor(t: T) -> void:
	var original := Session.deck
	var tree := Engine.get_main_loop() as SceneTree
	var game := _start(tree, 5)
	var room := game.link.rc as LocalRoom
	# The host's Ward has another layout than the guess: that one is not used.
	game._ward_wire_seen = [2, 77, 3]
	_ride(room)
	_frames(game, 60)
	t.check(_until(game, 6), "the car gets to the Ward")
	for i in 60:
		if game._ward_floor != null:
			break
		_frames(game, 1)
	t.check(game._ward_floor != null and game._ward_floor.layout_wire != [2, 77, 3], "the guess is never put up, not even for a frame")
	_frames(game, 3)
	var block: Dictionary = game.link.client().latest["ward"]
	t.check(game._ward_floor != null and game._ward_floor.layout_wire == block.get("layout", []) and game._ward_floor.layout_wire != [2, 77, 3], "the Ward played is the host's, not the guess")
	# A ride too short to make the floor: it is finished behind the shut doors, and what the host said once is not lost.
	_frames(game, 60)
	_ride(room, 0.05)
	var waited := false
	var turned := true
	var kept := []
	for i in 300:
		if not game._held.is_empty() and not waited:
			(game._held["events"] as Array).append({"type": "spd3", "t": 0.0})
			kept = (game._held["events"] as Array).duplicate()
			waited = true
		_frames(game, 1)
		if game.built_depth == 7:
			break
		turned = turned and str(room.host.state.phase) in ["riding", "arriving"]
	t.check(waited, "the floor was not ready when the car was there, and waited for")
	t.check(game.snap.get("placed") is Dictionary and (game.snap["events"] as Array).slice(0, kept.size()) == kept, "what the host said once meanwhile is told with the floor: %s" % [game.snap.get("events")])
	t.check(turned, "it was up before the doors opened, or on the frame they did")
	t.check(game.built_depth == 7 and game._held.is_empty() and game.level.has_meta(&"station"), "and it came, all of it")
	game.free()
	Session.deck = original

static func _orphans() -> int:
	return Node.get_orphan_node_ids().filter(func(i: int) -> bool: return instance_from_id(i) is Node3D).size()

## The start of a game: Ready-up, the practice floor, the first paid floor.
func test_the_first_floor_of_a_run(t: T) -> void:
	var original := Session.deck
	var tree := Engine.get_main_loop() as SceneTree
	var orphans := _orphans()
	var game := GameScene.instantiate()
	game.automated = true
	game.ready_arg = false
	game._orientation_campaign = true
	tree.root.add_child(game)
	_frames(game, 5)
	game._play_alone()
	# On Ready-up a floor like the first one is made for what it reads, and shown to nobody.
	var early: Variant = null
	for i in 400:
		_frames(game, 1)
		early = game._first.get("level")
		if is_instance_valid(early):
			break
	t.check(is_instance_valid(early) and not (early as Node).is_inside_tree(), "on Ready-up a floor is begun, out of sight")
	t.eq(game.start.screen, "lobby", "and Ready-up is what is seen")
	# READY: practice; the floor after it is begun under the stand-by card.
	game.start.press("ready")
	for i in 300:
		_frames(game, 1)
		if game.level != null and is_instance_valid(game._ahead.get("level")):
			break
	t.eq(str(game.link.plan_dict.get("place", "")), "orientation", "the crew is on the practice floor")
	t.eq(str(game.snap.get("phase", "")), "arriving", "with its doors shut")
	var first: Variant = game._ahead.get("level")
	t.check(is_instance_valid(first) and not (first as Node).is_inside_tree() and not is_same(first, early), "the first paid floor is begun, out of sight")
	_frames(game, 90)
	_ride(game.link.rc as LocalRoom, 3.0)
	t.check(_until(game, 1), "the car gets to floor 1")
	t.check(is_same(game.level, first), "the floor put up is the one begun in practice")
	t.check(not is_instance_valid(early) and game._first.is_empty(), "the one of Ready-up is gone")
	var c: Variant = game.link.client()
	var plain := Places.generate(str(c.seed), 1, c.placed_deck(), false)
	t.eq(hash(var_to_str(game.link.plan.cells)), hash(var_to_str(plain.cells)), "and it is the run's own floor")
	_frames(game, 60)
	t.check(game._first.is_empty(), "no other is made during the run")
	game.free()
	# Back out of Ready-up: nothing stays.
	game = GameScene.instantiate()
	game.automated = true
	game.ready_arg = false
	tree.root.add_child(game)
	_frames(game, 5)
	game._play_alone()
	_frames(game, 60)
	early = game._first.get("level")
	t.check(not game._first.is_empty(), "it is begun again on the next Ready-up")
	game._back_to_title()
	t.check(game._first.is_empty() and not is_instance_valid(early), "and gone with it")
	game.free()
	t.eq(_orphans(), orphans, "nothing of any floor is left over")
	Session.deck = original
