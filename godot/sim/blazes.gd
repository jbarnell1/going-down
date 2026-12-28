# The way to the Arboretum's tagged trunks (RT1; the job is sim/dangers/trunk_tags.gd): worn bands of paint on trunks, left by whoever tagged
# them. One band leads to tag 1, from the lift; two lead on from there to tag 2, three from there to tag 3. By each a finger
# board points at the next, or at the tagged trunk itself, with that tag's number; from tag 1 on a short finger points back the same way.
# (None points back to the lift: that is the player's to find.)
#
# Like the old arrows of the Annex (sim/former_marks.gd) they are always true and the same for everybody, no rule asks for them and nothing of
# them is on the wire: marks() is a function of the floor's plan and the job's records, which every machine has.
#
# HOW TO FOLLOW THEM: from each the next is seen: within SEEN metres, with no thicket and no other trunk before it. They stand by the shortest
# way that keeps off the floor's roosts, snares and twig falls.
extends RefCounted

@warning_ignore_start("integer_division")

const Arboretum = preload("res://sim/arboretum.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Noises = preload("res://sim/noise.gd")
const Sight = preload("res://sim/sight.gd")

## How far the next one is at the most (m), and how far a trunk with one stands off the way.
const SEEN := 9.5
const ASIDE := 3.4
## Two marks no nearer each other than this, where it can be helped.
const NEAR := 4.0
## What bears a mark: the wood's trunks, its dead trees and the park's lamp posts.
const BEARERS: Array[StringName] = [&"trunk", &"dead_tree", &"lamp"]
## No other trunk's middle this near the line of sight (m).
const CLEAR := 0.24
const EYE := 1.6
## What a cell costs on the way: open ground, open ground with nothing beside it to mark, and what a careful crew keeps off.
const COST := 2
const COST_BARE := 4
const COST_KEEPS_OFF := 24
const KEEPS_OFF := {"roost": 3.6, "snare": 1.6}

## A floor's trunks as the way uses them: [Vector2 (m)], and those by cell.
class Wood:
	extends RefCounted
	var plan: Floor.FloorPlan
	var g: Arboretum.Garden
	var trunks: PackedVector2Array = PackedVector2Array()
	var in_cell := {}
	## Which of them are trunks a tag can hang on.
	var plain := {}
	var cost := PackedInt32Array()

	func _init(plan_: Floor.FloorPlan, records: Array) -> void:
		plan = plan_
		g = Arboretum.garden_of(plan)
		for p: Furniture.Piece in Furniture.pieces_for(plan):
			if p.kind in BEARERS:
				var cell: int = (p.y / Arboretum.CM) * plan.width + p.x / Arboretum.CM
				if not in_cell.has(cell):
					in_cell[cell] = []
				(in_cell[cell] as Array).append(trunks.size())
				plain[trunks.size()] = p.kind == &"trunk"
				trunks.append(Vector2(p.x, p.y) / 100.0)
		cost.resize(g.cells.size())
		for c in cost.size():
			cost[c] = 0 if g.cells[c] == Noises.NONE else (COST_KEEPS_OFF if g.cells[c] == Noises.TWIG else (COST if _bears(c) else COST_BARE))
		for r: Dictionary in records:
			if KEEPS_OFF.has(str(r["kind"])):
				var at := Vector2(float(r["x"]), float(r["z"]))
				for c in cost.size():
					if cost[c] > 0 and mid(c).distance_to(at) < float(KEEPS_OFF[str(r["kind"])]):
						cost[c] = COST_KEEPS_OFF

	func _bears(c: int) -> bool:
		for off: int in [0, 1, -1, plan.width, -plan.width]:
			if in_cell.has(c + off):
				return true
		return false

	func mid(cell: int) -> Vector2:
		return Vector2(cell % plan.width + 0.5, cell / plan.width + 0.5) * float(plan.cell_size)

	func cell_of(at: Vector2) -> int:
		return floori(at.y / plan.cell_size) * plan.width + floori(at.x / plan.cell_size)

	## Whether trunk `to` is seen from `from`: no thicket, no wall and no other trunk before it.
	func seen(from: Vector2, to: int) -> bool:
		var at := trunks[to]
		# To the near side of it: a trunk may stand in a cell's very edge.
		var near := at + (from - at).normalized() * 0.2
		if not Sight.has_line_of_sight(plan, Sight.Point3.make(from.x, EYE, from.y, 0), Sight.Point3.make(near.x, EYE, near.y, 0)):
			return false
		var lo := Vector2(minf(from.x, at.x), minf(from.y, at.y)) - Vector2.ONE * CLEAR
		var hi := Vector2(maxf(from.x, at.x), maxf(from.y, at.y)) + Vector2.ONE * CLEAR
		for cy in range(floori(lo.y / plan.cell_size), floori(hi.y / plan.cell_size) + 1):
			for cx in range(floori(lo.x / plan.cell_size), floori(hi.x / plan.cell_size) + 1):
				for i: int in in_cell.get(cy * plan.width + cx, []):
					if i != to and Geometry2D.get_closest_point_to_segment(trunks[i], from, at).distance_to(trunks[i]) < CLEAR:
						return false
		return true

	## The bearers beside cell `c` that whoever passes there sees: [how far off, which], the nearest first. Kept.
	func beside(c: int) -> Array:
		if not _beside.has(c):
			var out: Array = []
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					for i: int in in_cell.get(c + dy * plan.width + dx, []):
						var off := trunks[i].distance_to(mid(c))
						if off < ASIDE and seen(mid(c), i):
							out.append([off, i])
			out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
			_beside[c] = out
		return _beside[c]

	## seen() from the middle of cell `c`, kept.
	func seen_from(c: int, i: int) -> bool:
		var key := c * 8192 + i
		if not _seen.has(key):
			_seen[key] = seen(mid(c), i)
		return _seen[key]

	var _beside := {}
	var _seen := {}

	## The way from cell `a` to cell `b`, both in it, or empty.
	func way(a: int, b: int) -> PackedInt32Array:
		var best := PackedInt32Array()
		best.resize(cost.size())
		best.fill(1 << 30)
		var before := PackedInt32Array()
		before.resize(cost.size())
		before.fill(-1)
		best[a] = 0
		var queue: Array[Array] = [[a]]
		var d := 0
		while d < queue.size() and best[b] >= d:
			for c: int in queue[d]:
				if best[c] != d:
					continue
				for off: int in [-plan.width, -1, plan.width, 1]:
					var to := c + off
					if cost[to] == 0 or d + cost[to] >= best[to]:
						continue
					best[to] = d + cost[to]
					before[to] = c
					while queue.size() <= best[to]:
						queue.append([])
					queue[best[to]].append(to)
			d += 1
		var out := PackedInt32Array()
		if best[b] < 1 << 30:
			var at := b
			while at >= 0:
				out.append(at)
				at = before[at]
			out.reverse()
		return out

## Every mark of the floor in order from the lift: {x, z (m, the trunk's middle), leg (0 to 2), tag (whether it is a tagged trunk's own
## board: no bands there), ahead (the number of the tag its long finger points on to, 0: it has none; as many bands), to (Vector2, that way,
## one long), behind (of the tag its short finger points back to, 0: none), back}, or [] where the way cannot be marked so. `tags`: the tagged trunks in order (m).
static func marks(plan: Floor.FloorPlan, records: Array, tags: Array, wood: Wood = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var none: Array[Dictionary] = []
	if plan == null or Arboretum.garden_of(plan) == null or tags.is_empty():
		return out
	var w := wood if wood != null else Wood.new(plan, records)
	var used := {}
	var tagged: Array[int] = []
	for at: Vector2 in tags:
		var i := _trunk_at(w, at)
		if i < 0:
			return none
		tagged.append(i)
		used[i] = true
	# The marks and the tagged trunks as they follow each other from the lift.
	var line: Array[int] = []
	var from := w.g.door_out
	for leg in tagged.size():
		var goal := tagged[leg]
		var cells := w.way(from, w.cell_of(w.trunks[goal]))
		if cells.is_empty():
			return none
		var laid := _leg(w, cells, goal, used)
		if not laid.is_empty() and laid[0] == -1:
			return none
		for i in laid:
			used[i] = true
			line.append(i)
			out.append({"leg": leg, "tag": false, "ahead": leg + 1, "behind": leg})
		line.append(goal)
		out.append({"leg": leg, "tag": true, "ahead": leg + 2 if leg + 1 < tagged.size() else 0, "behind": leg})
		from = w.cell_of(w.trunks[goal])
	for k in out.size():
		out[k]["x"] = w.trunks[line[k]].x
		out[k]["z"] = w.trunks[line[k]].y
		out[k]["to"] = (w.trunks[line[k + 1]] - w.trunks[line[k]]).normalized() if int(out[k]["ahead"]) > 0 else Vector2.ZERO
		out[k]["back"] = (w.trunks[line[k - 1]] - w.trunks[line[k]]).normalized() if int(out[k]["behind"]) > 0 else Vector2.ZERO
	return out

## Whether the way from cell `from` (at bearer `here`, -1 for none) to trunk `goal` can be marked (`apart_only`: with no two marks on top of each other).
static func can_mark(w: Wood, from: int, here: int, goal: int, apart_only := false) -> bool:
	var cells := w.way(from, w.cell_of(w.trunks[goal]))
	if cells.is_empty():
		return false
	var laid := _leg(w, cells, goal, {here: true, goal: true}, apart_only)
	return laid.is_empty() or laid[0] != -1

static func _trunk_at(w: Wood, at: Vector2) -> int:
	for i: int in w.in_cell.get(w.cell_of(at), []):
		if w.trunks[i].distance_to(at) < 0.02:
			return i
	return -1

## The trunks to mark along `cells` to trunk `goal`, each seen from where the one before is passed, as few as go; [-1] where there are none
## such. From each the farthest that goes on is taken; where that leads nowhere the next farthest is. First without boards that stand on top
## of each other or of the tag (NEAR: whoever follows one that far looks past the next), then, unless `apart_only`, with them.
static func _leg(w: Wood, cells: PackedInt32Array, goal: int, used: Dictionary, apart_only := false) -> Array[int]:
	var out: Array[int] = []
	for near_too: bool in ([false] if apart_only else [false, true]):
		out.clear()
		if _on(w, cells, goal, used, 0, out, {}, not near_too):
			return out
	out.assign([-1])
	return out

static func _on(w: Wood, cells: PackedInt32Array, goal: int, used: Dictionary, at: int, out: Array[int], lost: Dictionary, apart: bool) -> bool:
	var eye := w.mid(cells[at])
	if eye.distance_to(w.trunks[goal]) <= SEEN and w.seen_from(cells[at], goal):
		return true
	var last := w.trunks[out[-1]] if not out.is_empty() else Vector2.INF
	for j in range(cells.size() - 1, at, -1):
		var c := cells[j]
		if lost.has(j) or w.mid(c).distance_to(eye) > SEEN + ASIDE:
			continue
		var best := -1
		for row: Array in w.beside(c):
			var i: int = row[1]
			if not used.has(i) and not out.has(i) and w.trunks[i].distance_to(eye) <= SEEN and w.seen_from(cells[at], i) \
					and not (apart and minf(w.trunks[i].distance_to(last), w.trunks[i].distance_to(w.trunks[goal])) < NEAR):
				best = i
				break
		if best < 0:
			continue
		out.append(best)
		if _on(w, cells, goal, used, j, out, lost, apart):
			return true
		out.pop_back()
		lost[j] = true
	return false
