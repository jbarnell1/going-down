# WA1: the way of the Hanging Ward's dead telephone line, worked out from the layout alone, so the host and every screen have
# the same line and none of it is sent. Pure geometry: nothing here draws, and nothing the Rigger does reads it.
#
# It runs in legs, each from one stop to the next: from the board beside the front door of the lift's house, to one exchange,
# to the next, to the call station. Between houses it goes the shortest way on foot over the fixed walkways (never the
# drawbridge), so whoever follows it from below is always on their way.
#   OUT   along a house's outer wall on porcelain knobs, over its windows and doors and under its front door's hood;
#   SPAN  over a walkway in one stretch, wall to wall, above the middle of the deck: more than half a metre from the ropes
#         and hangers on either side of it, and as far from the corners of a house where the Rigger's lines hold it;
#   IN    along a room's wall, on knobs, over its inner doors;
#   DROP  down the wall to what hangs there.
extends RefCounted

const House = preload("res://sim/ward/house.gd")
const Homes = preload("res://sim/ward/homes.gd")

## How high over its floor it runs, and how far out of a wall's face the first leg does; the next legs LANE further each.
const HIGH := 2.24
const OFF := 0.12
const IN_OFF := 0.09
const LANE := 0.035
const WALL := House.WALL_THICKNESS
## A house's board: its bell, its lamp and its name plate's height, on the front wall beside the door, on the side the house's
## number is not (client/ward/skin.gd plate_x).
const BOARD_OUT := 0.36
const BOARD_UP := 1.62
## The tops the line drops to: an exchange's and the station's post (client/ward/view.gd _show_station).
const BOX_TOP := 1.76
const POST_TOP := 1.22

enum { OUT, SPAN, IN, DROP }

## One leg: its points (world), and for each stretch between two of them its kind, the way out of its wall (zero for a SPAN),
## and the house it is at (-1 for a SPAN).
class Leg:
	extends RefCounted
	var pts := PackedVector3Array()
	var kinds := PackedByteArray()
	var outs := PackedVector3Array()
	var houses := PackedInt32Array()
	## The metres from its beginning to each point.
	var along := PackedFloat32Array()

	func add(to: Vector3, kind: int, out: Vector3, house: int) -> void:
		if pts.is_empty():
			pts.append(to)
			along.append(0.0)
			return
		var far := pts[-1].distance_to(to)
		if far < 0.005:
			return
		pts.append(to)
		along.append(along[-1] + far)
		kinds.append(kind)
		outs.append(out)
		houses.append(house)

	func length() -> float:
		return along[-1] if not along.is_empty() else 0.0

	## Where it is `far` metres from its beginning.
	func at(far: float) -> Vector3:
		for i in range(1, pts.size()):
			if far <= along[i]:
				return pts[i - 1].lerp(pts[i], clampf((far - along[i - 1]) / maxf(along[i] - along[i - 1], 1e-6), 0.0, 1.0))
		return pts[-1]

	## [how far along it, how far from `p`] is the point of it nearest to `p`.
	func nearest(p: Vector3) -> Array:
		var best := [0.0, INF]
		for i in range(1, pts.size()):
			var q := Geometry3D.get_closest_point_to_segment(p, pts[i - 1], pts[i])
			var d := q.distance_to(p)
			if d < float(best[1]):
				best = [along[i - 1] + pts[i - 1].distance_to(q), d]
		return best

# --- the way from house to house ----------------------------------------------------------------------------

## The walks from house `from` to every other over the fixed walkways: {"far": metres, middle to middle, "by": the bridge each
## is come to by, -1 for none}.
static func ways(ward: Variant, from: int) -> Dictionary:
	var n: int = ward.houses.size()
	var far := PackedFloat64Array()
	far.resize(n)
	far.fill(INF)
	var by := PackedInt32Array()
	by.resize(n)
	by.fill(-1)
	far[from] = 0.0
	var done := {}
	for _k in n:
		var best := -1
		for i in n:
			if not done.has(i) and is_finite(far[i]) and (best < 0 or far[i] < far[best]):
				best = i
		if best < 0:
			break
		done[best] = true
		for e: int in ward.layout.bridges.size():
			var edge: Dictionary = ward.layout.bridges[e]
			if edge.kind == "winch" or (int(edge.a) != best and int(edge.b) != best):
				continue
			var other := int(edge.b) if int(edge.a) == best else int(edge.a)
			var d: float = far[best] + ward._walkway_length(edge)
			if d < far[other] - 1e-9:
				far[other] = d
				by[other] = e
	return {"far": far, "by": by}

## The walkways from house `a` to house `b` in order: [[bridge, whether it is walked from its a end], ...].
static func crossings(ward: Variant, a: int, b: int) -> Array:
	var by: PackedInt32Array = ways(ward, a)["by"]
	var out: Array = []
	var at := b
	while at != a and by[at] >= 0 and out.size() < 32:
		var edge: Dictionary = ward.layout.bridges[by[at]]
		var from_a := int(edge.b) == at
		out.push_front([by[at], from_a])
		at = int(edge.a) if from_a else int(edge.b)
	return out

# --- round a rectangle --------------------------------------------------------------------------------------

## How far round a rectangle's edge (from its first corner, by +x) a point of the edge is.
static func _turn(r: Rect2, p: Vector2) -> float:
	var gaps := [absf(p.y - r.position.y), absf(p.x - r.end.x), absf(p.y - r.end.y), absf(p.x - r.position.x)]
	match gaps.find(gaps.min()):
		0:
			return p.x - r.position.x
		1:
			return r.size.x + p.y - r.position.y
		2:
			return r.size.x + r.size.y + r.end.x - p.x
	return r.size.x * 2.0 + r.size.y + r.end.y - p.y

## The points round the edge of `r` from `a` to `b`, both first put onto it, the shorter way that crosses none of `no`; [] when
## neither way is free.
static func round_edge(r: Rect2, a: Vector2, b: Vector2, no: Array[Rect2]) -> PackedVector2Array:
	var from := _on_edge(r, a)
	var to := _on_edge(r, b)
	var whole := 2.0 * (r.size.x + r.size.y)
	var s := _turn(r, from)
	var e := _turn(r, to)
	var corners := [[0.0, r.position], [r.size.x, Vector2(r.end.x, r.position.y)], [r.size.x + r.size.y, r.end], [r.size.x * 2.0 + r.size.y, Vector2(r.position.x, r.end.y)]]
	var best := PackedVector2Array()
	var best_far := INF
	for way: float in [1.0, -1.0]:
		var far := fposmod((e - s) * way, whole)
		var pts := PackedVector2Array([from])
		var on: Array = corners.map(func(c: Array) -> Array: return [fposmod((float(c[0]) - s) * way, whole), c[1]])
		on.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for c: Array in on:
			if float(c[0]) > 1e-4 and float(c[0]) < far - 1e-4:
				pts.append(c[1])
		pts.append(to)
		if far < best_far and _free(pts, no):
			best = pts
			best_far = far
	return best

static func _on_edge(r: Rect2, p: Vector2) -> Vector2:
	var q := p.clamp(r.position, r.end)
	var gaps := [q.y - r.position.y, r.end.x - q.x, r.end.y - q.y, q.x - r.position.x]
	match gaps.find(gaps.min()):
		0:
			q.y = r.position.y
		1:
			q.x = r.end.x
		2:
			q.y = r.end.y
		3:
			q.x = r.position.x
	return q

static func _free(pts: PackedVector2Array, no: Array[Rect2]) -> bool:
	for i in range(1, pts.size()):
		for r in no:
			if Rect2(pts[i - 1], Vector2.ZERO).expand(pts[i]).grow(0.01).intersects(r):
				return false
	return true

# --- a house -----------------------------------------------------------------------------------------------

## The line round a house's outside, in its own frame (x, z).
static func outside(house: House, lane: int) -> Rect2:
	var off := OFF + LANE * float(lane)
	var half := house.floor_bounds.size.x * 0.5
	return Rect2(-half - WALL - off, -WALL * 0.5 - off, (half + WALL + off) * 2.0, house.floor_bounds.size.y + WALL * 1.5 + off * 2.0)

## The line round a room's inside.
static func inside(room: Dictionary, lane: int) -> Rect2:
	return (room.rect as Rect2).grow(-WALL * 0.5 - IN_OFF - LANE * float(lane))

## Where a house's board hangs: beside its front door, on the wall's outer face (its own frame, on the floor).
static func board_of(house: House) -> Vector2:
	return Vector2(house.door.position.x - BOARD_OUT, -WALL * 0.5)

## Where the lift stands against its house: the line keeps off that wall.
static func _lift_side(house: House, id: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if id == 0:
		out.append(Rect2(-house.floor_bounds.size.x * 0.5 - 1.5, 0.3, 1.4, house.floor_bounds.size.y - 0.6))
	return out

static func _room(house: House, name: StringName) -> Dictionary:
	for room: Dictionary in house.rooms_by_level[0]:
		if room.name == name:
			return room
	return {}

## The line indoors, in the house's own frame: from its hole in the front wall to a place in room `to`; [] when the stair is in the
## way both ways round. The first point is the hole.
static func indoors(house: House, to: StringName, at: Vector2, lane: int) -> PackedVector2Array:
	var no: Array[Rect2] = []
	if (house.plan.storeys as Array).size() > 1:
		no.append(Homes.shaft(house.plan.storeys[1].stair))
	var front := house.front_room()
	var rooms: Array[StringName] = _through(house, front, to)
	if rooms.is_empty():
		return PackedVector2Array()
	var span: Rect2 = _room(house, front).rect
	var best := PackedVector2Array()
	var best_far := INF
	for hole: float in [house.door.position.x - BOARD_OUT, house.door.end.x + BOARD_OUT]:
		if hole < span.position.x + 0.2 or hole > span.end.x - 0.2:
			continue
		var pts := PackedVector2Array([Vector2(hole, -WALL * 0.5)])
		for i in rooms.size():
			var r := inside(_room(house, rooms[i]), lane)
			var goal := at if i == rooms.size() - 1 else _doorway(house, rooms[i], rooms[i + 1])
			var part := round_edge(r, pts[-1], goal, no)
			if part.is_empty():
				pts.clear()
				break
			pts.append_array(part)
			if i < rooms.size() - 1:
				pts.append(goal)
		if pts.is_empty():
			continue
		var far := 0.0
		for i in range(1, pts.size()):
			far += pts[i].distance_to(pts[i - 1])
		if far < best_far:
			best = pts
			best_far = far
	return best

## The rooms from one of the ground floor to another through its inner doorways, both included; [] when there is no way.
static func _through(house: House, from: StringName, to: StringName) -> Array[StringName]:
	var came := {from: &""}
	var todo: Array[StringName] = [from]
	while not todo.is_empty():
		var at: StringName = todo.pop_front()
		if at == to:
			var out: Array[StringName] = [to]
			while came[out[0]] != &"":
				out.push_front(came[out[0]])
			return out
		for d: Dictionary in house.inner_doors:
			if int(d.level) == 0 and (d.rooms as Array).has(at):
				var other: StringName = d.rooms[1] if d.rooms[0] == at else d.rooms[0]
				if not came.has(other):
					came[other] = at
					todo.append(other)
	return [] as Array[StringName]

static func _doorway(house: House, a: StringName, b: StringName) -> Vector2:
	for d: Dictionary in house.inner_doors:
		if int(d.level) == 0 and (d.rooms as Array).has(a) and (d.rooms as Array).has(b):
			return Vector2(d.at.x, d.at.z)
	return Vector2.ZERO

# --- the legs ---------------------------------------------------------------------------------------------

## A place on a house's ground floor as the line's end: {"house", "room", "at" (its own frame), "drop" (how high it hangs)}.
static func stop_at(ward: Variant, id: int, feet: Vector3, drop: float) -> Dictionary:
	var house: House = ward.houses[id]
	var q := house.to_local(feet)
	return {"house": id, "room": house.room_at(0, Vector3(q.x, 1.0, q.z)), "at": Vector2(q.x, q.z), "drop": drop}

## The legs of the line through `stops` (stop_at), the board of the lift's house first.
static func legs(ward: Variant, stops: Array) -> Array[Leg]:
	var out: Array[Leg] = []
	var before := {}
	for i in stops.size():
		out.append(_leg(ward, before, stops[i], i))
		before = stops[i]
	return out

static func _leg(ward: Variant, from: Dictionary, to: Dictionary, lane: int) -> Leg:
	var leg := Leg.new()
	var id := 0 if from.is_empty() else int(from["house"])
	var house: House = ward.houses[id]
	var at: Vector2
	if from.is_empty():
		at = board_of(house)
		leg.add(_world(house, at + Vector2(0, -0.06), BOARD_UP), DROP, _way(house, Vector2(0, -1)), id)
		at = _on_edge(outside(house, lane), at)
		leg.add(_world(house, at, HIGH), DROP, _way(house, Vector2(0, -1)), id)
	else:
		var way := indoors(house, from["room"], from["at"], lane)
		way.reverse()
		leg.add(_world(house, from["at"], float(from["drop"])), DROP, Vector3.ZERO, id)
		leg.add(_world(house, from["at"], HIGH), DROP, Vector3.ZERO, id)
		_lay(leg, house, id, way, IN)
		at = _on_edge(outside(house, lane), way[-1] if not way.is_empty() else board_of(house))
		leg.add(_world(house, at, HIGH), IN, Vector3.ZERO, id)
	for c: Array in crossings(ward, id, int(to["house"])):
		var edge: Dictionary = ward.layout.bridges[c[0]]
		var ends: Array = [edge.path[0], edge.path[-1]] if c[1] else [edge.path[-1], edge.path[0]]
		_lay(leg, house, id, round_edge(outside(house, lane), at, _dock(house, ends[0]), _lift_side(house, id)), OUT)
		id = int(edge.b) if c[1] else int(edge.a)
		house = ward.houses[id]
		at = _on_edge(outside(house, lane), _dock(house, ends[1]))
		leg.add(_world(house, at, HIGH), SPAN, Vector3.ZERO, -1)
	var end := indoors(house, to["room"], to["at"], lane)
	if end.is_empty():
		end = PackedVector2Array([board_of(house), to["at"]])
	_lay(leg, house, id, round_edge(outside(house, lane), at, end[0], _lift_side(house, id)), OUT)
	_lay(leg, house, id, end, IN)
	leg.add(_world(house, to["at"], HIGH), IN, Vector3.ZERO, id)
	leg.add(_world(house, to["at"], float(to["drop"])), DROP, Vector3.ZERO, id)
	return leg

## A walkway's end in the house's own frame.
static func _dock(house: House, p: Array) -> Vector2:
	var q := house.to_local(Vector3(p[0], p[2], p[1]))
	return Vector2(q.x, q.z)

static func _world(house: House, p: Vector2, up: float) -> Vector3:
	return house.to_world(Vector3(p.x, up, p.y))

static func _way(house: House, d: Vector2) -> Vector3:
	return (house.to_world(Vector3(d.x, 0, d.y)) - house.to_world(Vector3.ZERO)).normalized()

## Points of a house laid on: a stretch along its wall has the way out of that wall.
static func _lay(leg: Leg, house: House, id: int, pts: PackedVector2Array, kind: int) -> void:
	for i in pts.size():
		var out := Vector3.ZERO
		if i > 0:
			var d := (pts[i] - pts[i - 1]).normalized()
			var side := Vector2(-d.y, d.x)
			# Out of the wall: away from the house's middle outdoors, toward the room's indoors.
			var mid := house.floor_bounds.get_center() if kind == OUT else _middle(house, pts[i - 1].lerp(pts[i], 0.5))
			var away := (pts[i - 1].lerp(pts[i], 0.5) - mid).dot(side) > 0.0
			out = _way(house, side if away == (kind == OUT) else -side)
		leg.add(_world(house, pts[i], HIGH), kind, out, id)

static func _middle(house: House, p: Vector2) -> Vector2:
	for room: Dictionary in house.rooms_by_level[0]:
		if (room.rect as Rect2).has_point(p):
			return (room.rect as Rect2).get_center()
	return house.floor_bounds.get_center()
