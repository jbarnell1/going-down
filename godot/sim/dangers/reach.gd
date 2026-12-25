# Whether a wall stands between somebody's eye and a thing F would work: one answer for every puzzle, for what a screen
# offers and for what the host takes (lens_lock, breakers, standpipes, counterweight, playthings).
#   What stops a hand: on a floor with a plan its walls, its storey's slab, the wall beside and over a doorway, and a door a
#   danger has shut (sim/dangers.gd close_edge: the badge doors); on the Ward its homes' walls and floors, their shut inner
#   doors and a shut front door. Furniture, rails and other things that stand about never do.
#   A thing is behind a wall when neither its middle nor a point PART to either side of it (as the eye sees it) can be seen.
#   Who has it already keeps it while it can be seen from GIVE beside their eye: a step at a door's edge, or the few
#   centimetres between a screen and the host, take nothing out of a hand. The host always measures so: it never refuses
#   for a wall what a screen with the same place offered.
# It reads only, and draws nothing from chance.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const Effects = preload("res://sim/dangers/effects.gd")
const Api = preload("res://sim/dangers/api.gd")
const House = preload("res://sim/ward/house.gd")
const Arm = preload("res://sim/ward/arm.gd")

const PART := 0.12
const GIVE := 0.04
const WAYS: Array[Vector3] = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]

## `on`: the floor's plan, or the Ward (sim/ward/state.gd); null: nothing is known to stand there, so nothing does.
## `doors`: the doors shut on a floor with a plan, as the host and the snapshot both have them: [level, ax, ay, bx, by, ...].
## `held`: the hand is on it already.
static func walled(on: Variant, doors: Array, at: Vector3, eye: Vector3, held := false) -> bool:
	if on == null or not _hidden(on, doors, at, eye):
		return false
	if held:
		for way in WAYS:
			if not _hidden(on, doors, at, eye + way * GIVE):
				return false
	return true

## The host's side of it, for a player on their feet at `body`.
static func refused(k: Api.Tick, at: Vector3, body: Move.Body) -> bool:
	return walled(k.ward if k.ward != null else k.plan, k.shut_doors(), at, Vector3(body.x, body.y + House.STAND_EYE, body.z), true)

static func _hidden(on: Variant, doors: Array, at: Vector3, eye: Vector3) -> bool:
	if not _crosses(on, doors, eye, at):
		return false
	var beside := Vector3(eye.z - at.z, 0, at.x - eye.x).normalized() * PART
	return _crosses(on, doors, eye, at + beside) and _crosses(on, doors, eye, at - beside)

static func _crosses(on: Variant, doors: Array, from: Vector3, to: Vector3) -> bool:
	return _crosses_plan(on, doors, from, to) if on is Floor.FloorPlan else _crosses_ward(on, from, to)

static func _storey(y: float) -> int:
	return 1 if y >= Move.LEVEL_HEIGHT else 0

static func _crosses_plan(plan: Floor.FloorPlan, doors: Array, from: Vector3, to: Vector3) -> bool:
	var level := _storey(to.y)
	for e: Array in doors:
		if int(e[0]) == level and Effects._segment_hits_box(from.x, from.z, to.x, to.z,
				Effects.edge_box(float(plan.cell_size), int(e[1]), int(e[2]), int(e[3]), int(e[4]))):
			return true
	return not Sight.has_line_of_sight(plan, Sight.Point3.make(from.x, from.y, from.z, _storey(from.y)), Sight.Point3.make(to.x, to.y, to.z, level))

static func _crosses_ward(ward: Variant, from: Vector3, to: Vector3) -> bool:
	for h: int in ward.houses.size():
		var house: House = ward.houses[h]
		var a := house.to_local(from)
		var b := house.to_local(to)
		if not Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z))).grow(0.3).intersects(house.floor_bounds):
			continue
		if _hits(a, b, house.walls) or _hits(a, b, house.upper_envelope):
			return true
		for storey in house.storeys:
			if _hits(a, b, storey.slab) or _hits(a, b, storey.partitions):
				return true
		var open: bool = ward.arm.door_open if ward.resident_house == h and ward.arm != null else bool(ward.requested_doors.get(h, true))
		if not open and Arm._hits_box(a, b, house.door, 0.0):
			return true
		for d: int in house.inner_doors.size():
			if house.inner_open[d] == 0 and Arm._hits_box(a, b, house.inner_doors[d].leaf, 0.0):
				return true
	return false

static func _hits(a: Vector3, b: Vector3, boxes: Array[AABB]) -> bool:
	for box in boxes:
		if Arm._hits_box(a, b, box, 0.0):
			return true
	return false
