# PT4-WARD: on the Hanging Ward, no opening is walked through blind. The owner, after the playtest of 27 Nov: "The ward
# level made us walk through a door, we couldn't see where we were going." Reproduced in the exported game (floor 6,
# run seed pt4-b, walking out of the lift's house along the game's own route): the open front door's leaf filled the
# screen and the player walked through it. A plain house's leaf (the homes off, as played) is only a picture, with no
# body in the walk model while open, and it stood square into the entry room across the way from the front door to the
# first room's door, in every house. The rear and entry take-up weights also hung at eye height beside room doorways.
# Checked here on the Ward as it was played (the layout from the floor seed, the lift's house never the lowest, the
# stairs' bodies, the homes off), at every spot the walk model lets a walker stand, at the heights the camera and the
# body pass through:
#   1. no part of an open front door is there: the leaf folds back flat against the inside of the front wall;
#   2. the folded leaf lies along the front wall, inside the house, clear of the doorway and of the entry room;
#   3. no take-up fitting hangs into a standing player's eyes.
# Looks only: the rules (sim/ward) are untouched; a home's leaf (the run flag ward_homes) is unchanged.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const Dress = preload("res://client/ward/dress.gd")
const Layout = preload("res://sim/ward/layout.gd")
const House = preload("res://sim/ward/house.gd")
const Eye = preload("res://client/eye_height.gd")

## The camera's near plane (client/main.gd cam.near): anything closer than this to the eye is cut open on screen.
const NEAR := 0.05
## Heights above the feet that must stay clear: the body, and the eye from creeping to standing (client/eye_height.gd).
const HEIGHTS := [0.3, 0.9, Eye.CREEP, (Eye.CREEP + Eye.STAND) * 0.5, Eye.STAND]
## The spacing of the walkable spots looked at (metres).
const GRID := 0.1

## The Ward as played on 27 Nov: the generated layout, the lift's house never the lowest, the stairs' bodies, no homes.
static func options() -> Dictionary:
	var o := Layout.options(null, true)
	o["stairs"] = 1
	return o

static func seeds(t: T) -> Array[int]:
	var out: Array[int] = [441280502, 8143]
	if t.size_key() != "quick":
		out.append_array([23, 190057, 4059166054, 77001])
	return out

static func _view(seed_value: int) -> View:
	var view := View.new(seed_value, Vector3.ZERO, Layout.to_wire(options()))
	view.own_hud = false
	view.own_camera = false
	view.own_environment = false
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

## The drawn boxes under `node` (visible ones).
static func _boxes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh is BoxMesh and m.is_visible_in_tree():
			out.append(m)
	return out

## Every spot (feet, world) on each storey of a house where the walk model lets a walker stand, on a GRID.
static func _walkable(w: Variant, fixture: House) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var b := fixture.floor_bounds
	var x := b.position.x + GRID * 0.5
	while x < b.end.x:
		var z := b.position.y + GRID * 0.5
		while z < b.end.y:
			for level in fixture.storeys.size() - 1:
				var p := fixture.to_world(Vector3(x, float(level) * House.HEIGHT, z))
				var hy: float = w.footing.walking_height(Vector2(p.x, p.z), p.y, false)
				if is_finite(hy) and absf(hy - p.y) < 0.6:
					var feet := Vector3(p.x, hy, p.z)
					if w.walk_clear(feet, feet):
						out.append(feet)
			z += GRID
		x += GRID
	return out

## How many (spot, box) pairs put a point of the walker at HEIGHTS within NEAR of one of `boxes`; the first few named.
static func _met(spots: Array[Vector3], boxes: Array[MeshInstance3D], fixture: House, found: Array[String]) -> int:
	var count := 0
	for m: MeshInstance3D in boxes:
		var inv := m.global_transform.affine_inverse()
		var box := m.mesh.get_aabb().grow(NEAR)
		var world := m.global_transform * m.mesh.get_aabb()
		for feet: Vector3 in spots:
			if absf(feet.x - world.get_center().x) > world.size.x * 0.5 + 0.3 or absf(feet.z - world.get_center().z) > world.size.z * 0.5 + 0.3:
				continue
			for up: float in HEIGHTS:
				if box.has_point(inv * (feet + Vector3.UP * up)):
					count += 1
					if found.size() < 4:
						found.append("a %s box at local %s, met from feet at local %s at %.2f m" % [str((m.mesh as BoxMesh).size),
							str(fixture.to_local(m.global_position).snapped(Vector3.ONE * 0.01)), str(fixture.to_local(feet).snapped(Vector3.ONE * 0.01)), up])
					break
	return count

func test_no_open_front_door_stands_where_a_walker_goes(t: T) -> void:
	for seed_value: int in seeds(t):
		var view := _view(seed_value)
		var spots_seen := 0
		for h in view.houses.size():
			var fixture: House = view.houses[h].fixture
			var hinge: Node3D = view.door_hinges[h]
			t.check(is_equal_approx(hinge.rotation.y, view.door_open_turn[h]) and view.walk_model.requested_doors.get(h, true) == true,
				"seed %d house %d: the front door starts open, as the rules have it" % [seed_value, h])
			var spots := _walkable(view.walk_model, fixture)
			spots_seen += spots.size()
			var found: Array[String] = []
			var n := _met(spots, _boxes(hinge), fixture, found)
			t.check(n == 0, "seed %d house %d: no walkable spot puts the body or the eyes in the open front door (%d do: %s)" % [seed_value, h, n, str(found)])
		t.check(spots_seen > 1000, "seed %d: the walkable spots were found (%d)" % [seed_value, spots_seen])
		view.free()

func test_the_open_leaf_lies_flat_along_the_front_wall_inside(t: T) -> void:
	for seed_value: int in seeds(t):
		var view := _view(seed_value)
		for h in view.houses.size():
			var fixture: House = view.houses[h].fixture
			var hinge: Node3D = view.door_hinges[h]
			var door := fixture.door
			# Every drawn part of the leaf, in the house's frame.
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			for m: MeshInstance3D in _boxes(hinge):
				var aabb := m.mesh.get_aabb()
				for corner in 8:
					var c := aabb.position + aabb.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1)
					var p := fixture.to_local(m.global_transform * c)
					lo = lo.min(p)
					hi = hi.max(p)
			var inner_face := door.end.z
			var half := fixture.floor_bounds.size.x * 0.5
			t.check(lo.z > inner_face - 0.03 and hi.z < inner_face + House.WALL_THICKNESS + 0.06,
				"seed %d house %d: the open leaf lies against the front wall's inside face (z %.3f to %.3f, the face at %.3f)" % [seed_value, h, lo.z, hi.z, inner_face])
			t.check(hi.x <= door.position.x + 0.03 and lo.x >= -half,
				"seed %d house %d: beside the doorway, not across it, and within the wall (x %.3f to %.3f, doorway from %.3f, wall to %.3f)" % [seed_value, h, lo.x, hi.x, door.position.x, -half])
			var first_face := fixture.room_doors[0].z - House.WALL_THICKNESS * 0.5
			t.check(hi.z < first_face - 0.5, "seed %d house %d: the entry room between the front door and the first room's door is clear of it" % [seed_value, h])
		view.free()

func test_no_take_up_fitting_hangs_into_the_eyes(t: T) -> void:
	for seed_value: int in seeds(t):
		var view := _view(seed_value)
		for h in view.houses.size():
			var fixture: House = view.houses[h].fixture
			var boxes: Array[MeshInstance3D] = []
			for joint: Node3D in view.houses[h].ties:
				boxes.append_array(_boxes(joint))
			t.check(not boxes.is_empty(), "seed %d house %d: the take-up fittings are drawn" % [seed_value, h])
			var found: Array[String] = []
			var n := _met(_walkable(view.walk_model, fixture), boxes, fixture, found)
			t.check(n == 0, "seed %d house %d: no walkable spot puts the body or the eyes in a take-up fitting (%d do: %s)" % [seed_value, h, n, str(found)])
		view.free()
