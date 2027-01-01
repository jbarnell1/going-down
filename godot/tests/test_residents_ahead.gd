# ENTRY2: nobody meets a resident's first picture on the open floor (client/warm_up.gd start_ahead, client/main.gd "who
# lives there"). Its shaders are compiled the first time it is drawn, and that stood the picture still for over a second.
#  1. for every place somebody lives in, each material of its figure is put up in each of the ride's light sets, one thing
#     at a time; where nobody lives, nothing is;
#  2. it is done on the ride, and nothing of it is in the car: no figure to be seen, no sound, no lamp in reach;
#  3. a resident that stands beyond the warm-up's reach on arrival is put up then, and one within its reach is swept;
#  4. with the warm-up switched off, nothing is made and nothing drawn.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ahead = preload("res://tests/test_build_ahead.gd")
const WarmUp = preload("res://client/warm_up.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Orientation = preload("res://sim/orientation.gd")
const LocalRoom = preload("res://net/local_room.gd")
const CrewFour = preload("res://client/station_crew_view.gd")
const TempView = preload("res://client/temp_view.gd")
const MinderView = preload("res://client/minder_view.gd")
const OrderlyView = preload("res://client/orderly_view.gd")
const GroundskeeperView = preload("res://client/groundskeeper_view.gd")
const OrientationView = preload("res://client/orientation_view.gd")

## Every place a floor can be (the Ward has its own check, on its ride), and the figure that lives there.
static func _who() -> Dictionary:
	return {Places.CLINIC: OrderlyView, Places.ANNEX: TempView, Places.PLAYROOM: MinderView, Places.ARBORETUM: GroundskeeperView,
		Places.REACTOR: CrewFour, Orientation.PLACE: OrientationView, Places.PRISON: null}

static func _mats(n: Node) -> Dictionary:
	var its := WarmUp.collect(n)
	var out: Dictionary = (its["shown"] as Dictionary).duplicate()
	out.merge(its["hidden"])
	return out

## Steps the warm-up to its end as the ride does. Returns {material id: {row: true}} and the most things up at once.
static func _step_all(warm: WarmUp) -> Dictionary:
	var rows := {}
	var most := 0
	for i in 20000:
		if warm.done:
			break
		var next: Dictionary = warm.queue[0] if not warm.queue.is_empty() else {}
		var before := warm.queue.size()
		warm._rest_until = 0   # (the car's rest is counted on the clock)
		warm.step()
		most = maxi(most, before - warm.queue.size())
		if warm.queue.size() < before:
			var id := (next["mat"] as Material).get_instance_id()
			if not rows.has(id):
				rows[id] = {}
			for b: Node in warm._batch:
				(rows[id] as Dictionary)[warm._rows.find(b.get_parent())] = true
			most = maxi(most, warm._batch.size())
	return {"rows": rows, "most": most, "done": warm.done}

## What of `n` could be noticed from the car: shown, sounding, lit.
static func _noticed(n: Node, eye: Vector3) -> String:
	if n is Node3D and (n as Node3D).is_visible_in_tree():
		return "%s is shown" % n.name
	for a: Node in n.find_children("*", "", true, false):
		if (a is AudioStreamPlayer3D or a is AudioStreamPlayer) and a.get("playing"):
			return "%s sounds" % a.name
		if a is Light3D and (a as Light3D).is_visible_in_tree():
			return "%s shines" % a.name
	if n is Node3D and (n as Node3D).is_inside_tree() and (n as Node3D).global_position.distance_to(eye) < 1000.0:
		return "%s is near" % n.name
	return ""

func test_everybody_is_drawn_ahead(t: T) -> void:
	var original := Session.deck
	var tree := Engine.get_main_loop() as SceneTree
	var game := Ahead._start(tree, 4)
	game.warm_up.stop()
	var who := _who()
	for p: StringName in Places.FULL:
		if p not in [Places.CYCLES, Places.RECREATION, Places.SKELETONS, Places.ANNEX2]:   # (marks in the deck, not places)
			t.check(who.has(p), "%s: this test knows who lives there" % p)
	for p: StringName in who:
		var lv := Node3D.new()
		game._ahead = {"level": lv, "floor": {"dict": {"place": String(p)}}}
		var node: Node = game._resident_of_ahead()
		if who[p] == null:
			t.check(node == null and game._next_resident == null, "%s: nobody lives there and nothing is made" % p)
		else:
			var same: bool = game.resident_kind(String(p)) == game._resident_kind and p != Places.REACTOR
			var figure: Node = node if same else node.get_child(0) if node != null else null
			t.check(figure != null and is_same(figure.get_script(), who[p]), "%s: the one who lives there" % p)
			if figure != null:
				var mats := _mats(node)
				t.check(mats.size() > 0, "%s: %d materials" % [p, mats.size()])
				if not same:
					t.eq(_noticed(node, game.cam.global_position), "", "%s: nothing of it in the car" % p)
					t.check(not node.can_process(), "%s: and it does nothing" % p)
				game.warm_up.start_ahead(node)
				var did := _step_all(game.warm_up)
				t.check(did["done"] and not game.warm_up.riding, "%s: it comes to an end" % p)
				t.eq(did["most"], 1, "%s: one thing at a time" % p)
				var missed := 0
				for id: int in mats:
					missed += 0 if (did["rows"] as Dictionary).get(id, {}).size() == WarmUp.RIDE_SETS.size() else 1
				t.eq(missed, 0, "%s: every material in every light set" % p)
		game._drop_next_resident()
		lv.free()
		game._ahead = {}
	t.eq(WarmUp.RIDE_SETS.size(), WarmUp.SETS.filter(func(s: Array) -> bool: return not bool(s[2])).size(), "every light set without a shadowed lamp")
	game.free()
	Session.deck = original

## A ride from `from`; what was seen on the way until the next floor stood, or the first 400 frames to the Ward's.
func _ride_from(t: T, from: int, to: int, warm: bool) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var game := Ahead._start(tree, from)
	game._warm_on = warm
	var out := {"made": false, "drew": 0, "noticed": "", "mats": {}, "visited": {}, "cover": false, "late": false}
	Ahead._ride(game.link.rc as LocalRoom, 9.0)
	for i in 1200:
		Ahead._frames(game, 1)
		if game.built_depth == to and game._held.is_empty():
			break
		if not game.warm_up.riding:
			continue
		out["drew"] += 1
		out["cover"] = out["cover"] or game.load_cover.covering()
		out["late"] = out["late"] or str(game.snap.get("phase", "")) != "riding"
		var ward: Variant = game._ahead.get("ward")
		var who: Node = (ward as Node).get("view").rigger if is_instance_valid(ward) else game._next_resident
		if who != null and out["noticed"] == "":
			out["made"] = true
			out["mats"] = _mats(who)
			out["noticed"] = _noticed(who, game.cam.global_position) if not is_instance_valid(ward) else "the Rigger is shown" if (who as Node3D).is_visible_in_tree() else ""
		(out["visited"] as Dictionary).merge(game.warm_up.visited)
	t.eq(game.built_depth, to, "the car gets to floor %d" % to)
	t.check(game._next_resident == null and not game.warm_up.riding, "%d: nothing of the ride's is kept" % to)
	out["game"] = game
	return out

func test_on_the_ride(t: T) -> void:
	var original := Session.deck
	for way: Array in [[3, 4], [4, 5], [5, 6]]:
		var r := _ride_from(t, way[0], way[1], true)
		t.check(r["made"] and int(r["drew"]) > 0, "%d: who lives there is drawn on the ride (%d frames)" % [way[1], r["drew"]])
		t.eq(r["noticed"], "", "%d: and nobody in the car notices" % way[1])
		t.check(not r["cover"] and not r["late"], "%d: under no card, and only on the ride" % way[1])
		var left: Array = (r["mats"] as Dictionary).keys().filter(func(id: int) -> bool: return not (r["visited"] as Dictionary).has(id))
		t.eq(left.size(), 0, "%d: all %d materials" % [way[1], (r["mats"] as Dictionary).size()])
		r["game"].free()
	Session.deck = original

func test_switched_off(t: T) -> void:
	var original := Session.deck
	var r := _ride_from(t, 3, 4, false)
	t.check(not r["made"] and r["drew"] == 0, "the warm-up switched off: nothing is made or drawn on the ride")
	t.check(r["game"].warm_up.done and r["game"].warm_up.queue.is_empty(), "nor on arrival")
	r["game"].free()
	Session.deck = original

func test_beyond_the_reach(t: T) -> void:
	var original := Session.deck
	var tree := Engine.get_main_loop() as SceneTree
	# A bare world: the same figure near, and far beyond the sweep.
	for metres: float in [20.0, 58.0, 90.0]:
		var world := SubViewport.new()
		world.own_world_3d = true
		tree.root.add_child(world)
		var warm := WarmUp.new()
		world.add_child(warm)
		warm.setup(world.find_world_3d())
		var figure := MeshInstance3D.new()
		figure.mesh = BoxMesh.new()
		figure.material_override = StandardMaterial3D.new()
		figure.position = Vector3(metres, 0, 0)
		world.add_child(figure)
		warm.start(world, Transform3D.IDENTITY, [figure] as Array[Node3D])
		for i in 200:
			warm.step()
		t.check(warm.done, "%d m: it comes to an end" % metres)
		t.eq(warm.visited.has(figure.material_override.get_instance_id()), metres > 50.0, "%d m: %s" % [metres, "put up" if metres > 50.0 else "the sweep draws it"])
		world.free()
	# In the game: who lives on the floor is told to the warm-up.
	for depth: int in [1, 3, 5]:
		var game := Ahead._start(tree, depth)
		t.check(game.orderly in game._residents_here(), "%d: the warm-up knows who lives here" % depth)
		game.free()
	# And the Minder, who starts far off and is shown already, is put up on arrival: the game's own frames of it.
	var game := Ahead._start(tree, 4)
	Ahead._frames(game, 5)
	var far: float = game.orderly.global_position.distance_to(game.cam.global_position)
	t.check(far > WarmUp.FAR and game.orderly.is_visible_in_tree(), "the Minder is shown, beyond the sweep (%.0f m)" % far)
	game.snap["phase"] = "arriving"
	game._warm_on = true
	game._load_begin(4, "playroom")
	for i in 600:
		game._load_frame()
		if game._warm_wait <= 0 and game.warm_up.done:
			break
	var mats := _mats(game.orderly)
	var left := mats.keys().filter(func(id: int) -> bool: return not game.warm_up.visited.has(id))
	t.check(mats.size() > 0 and left.is_empty(), "and all he is drawn with was put up (%d left of %d)" % [left.size(), mats.size()])
	game.free()
	Session.deck = original
