# OWALL1: how much room a tall figure's head has among the walls as they are drawn. It only measures: nobody's place or rule
# depends on it, and the same place gives the same answer on every screen.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Walls = preload("res://sim/walls.gd")

var _plan: Floor.FloorPlan = null
var _cell := Vector3i(-1, -1, -1)
## The walls of the cells round about, each from its low end to its high end. What ends at a doorway ends at its jamb; a rail
## is no wall for a head.
var _from := PackedVector2Array()
var _to := PackedVector2Array()

func _wall(a: Vector2, b: Vector2) -> void:
	var last := _from.size() - 1
	if last >= 0 and _to[last].is_equal_approx(a) and (_from[last].x == b.x or _from[last].y == b.y):
		_to[last] = b
		return
	_from.append(a)
	_to.append(b)

func _edge(kind: StringName, a: Vector2, b: Vector2) -> void:
	if kind == Walls.WALL:
		_wall(a, b)
	elif kind == Walls.DOOR:
		var jamb := (b - a) * (0.5 - 0.5 * Walls.DOOR_WIDTH / a.distance_to(b))
		_wall(a, a + jamb)
		_wall(b - jamb, b)

func _look_round(plan: Floor.FloorPlan, cell: Vector3i) -> void:
	_plan = plan
	_cell = cell
	_from.clear()
	_to.clear()
	# The tables themselves: this is done in one frame, and a call for each edge takes three times as long.
	var s := float(plan.cell_size)
	var tables: Array = Walls._tables(plan)[cell.z]
	var west: Array = tables[0]
	var north: Array = tables[1]
	var kind := &""
	for x in range(maxi(cell.x - 1, 0), mini(cell.x + 2, plan.width) + 1):
		for y in range(maxi(cell.y - 1, 0), mini(cell.y + 1, plan.height - 1) + 1):
			kind = west[y * (plan.width + 1) + x]
			if kind == Walls.WALL or kind == Walls.DOOR:
				_edge(kind, Vector2(x, y) * s, Vector2(x, y + 1) * s)
	for y in range(maxi(cell.y - 1, 0), mini(cell.y + 2, plan.height) + 1):
		for x in range(maxi(cell.x - 1, 0), mini(cell.x + 1, plan.width - 1) + 1):
			kind = north[y * plan.width + x]
			if kind == Walls.WALL or kind == Walls.DOOR:
				_edge(kind, Vector2(x, y) * s, Vector2(x + 1, y) * s)

## How near the middle of a wall comes to `at` (x), and to the way from there to `head` (y; 0: one stands in between): metres.
## Right up to a cell's width away. `by`: whose walls round about to go by, when `at` is a step further on.
func between(plan: Floor.FloorPlan, level: int, at: Vector2, head: Vector2, by := at) -> Vector2:
	var cell := Vector3i(floori(by.x / plan.cell_size), floori(by.y / plan.cell_size), level)
	if cell != _cell or plan != _plan:
		_look_round(plan, cell)
	var nearest := INF
	var way := INF
	for i in _from.size():
		var own := at.distance_squared_to(at.clamp(_from[i], _to[i]))
		nearest = minf(nearest, own)
		if own < 4.0:
			var two := Geometry2D.get_closest_points_between_segments(at, head, _from[i], _to[i])
			way = minf(way, two[0].distance_squared_to(two[1]))
	return Vector2(sqrt(nearest), sqrt(way))

## How far it is from `from` the way `way` goes to the wall he (`at`) is before, less `air` from the middle of it: metres, below 0
## when it is through. What goes past the end of a wall has that much more room by how far past.
func ahead(plan: Floor.FloorPlan, level: int, at: Vector2, from: Vector2, way: Vector2, air: float) -> float:
	var cell := Vector3i(floori(at.x / plan.cell_size), floori(at.y / plan.cell_size), level)
	if cell != _cell or plan != _plan:
		_look_round(plan, cell)
	var room := INF
	for i in _from.size():
		var a := _from[i]
		var b := _to[i]
		# Across the wall (0: x) and along it.
		var c := 0 if a.x == b.x else 1
		var l := 1 - c
		var side := 1.0 if at[c] >= a[c] else -1.0
		var into := -way[c] * side
		if into > 0.01:
			var gap := (from[c] - a[c]) * side
			var meets := from[l] + way[l] * gap / into
			room = minf(room, (gap - air) / into + 2.0 * maxf(0.0, maxf(a[l] - meets, meets - b[l])))
		# The end of it, at a doorway or a corner.
		if at[l] < a[l] or at[l] > b[l]:
			var end := a[l] if at[l] < a[l] else b[l]
			var on := way[l] * (1.0 if at[l] < a[l] else -1.0)
			if on > 0.01:
				var gap := absf(end - from[l]) * (1.0 if (end - from[l]) * way[l] > 0.0 else -1.0)
				var off := absf(from[c] + way[c] * gap / on - a[c])
				room = minf(room, (gap - air) / on + 2.0 * maxf(0.0, off - air))
	return room
