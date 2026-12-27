# The arrows of the crew that was here before (AX1), for the Annex's required job (sim/dangers/signatures.gd): worn marks on
# the carpet from the first junction by the lift to desk ONE, from desk ONE to desk TWO and to the blotter, and from desk TWO
# to the blotter.
#
# They are the crew's marks as any others (sim/marks.gd): always true, the same for everybody, and the Temp has nothing to do
# with them. But nobody can peel them, they are on nobody's pad and they never made a sound: no rule asks for them, and there
# is no state. arrows() is a function of the floor's plan, its furniture and the job's records, all of which every machine
# has, so nothing of them is on the wire. No job on the floor: no arrows.
#
# HOW TO READ THEM: go straight on from an arrow, round a bend where the hall only goes on so, until the next is seen: ahead,
# or down a hall aside (within SEEN cells). There is one at the first junction by the lift, one in the way out of the rooms of
# the desks, and one wherever the way turns at a junction, but none where the next is seen from there. None lies in the room a
# way ends in. An arrow carries the sign of each place it leads to (`signs`: ONE, TWO, BLOT). The way is one that no badge door
# shuts, and it keeps off the floor's trapdoor and grabber.
#
# Whole numbers only, and the ways out of a cell always in the same order: the same arrows on every machine.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const Rules = preload("res://sim/dangers/signatures.gd")

const ONE := "one"
const TWO := "two"
const BLOT := "blot"

## Half the side of the paper (client/marks_view.gd draws a crew's mark 0.76 m square), and a hand more, in cm.
const HALF := 38
const CLEAR := 4
## Two arrows in one cell that point different ways: each this far from its middle, the way it points (m).
const APART := 0.45

## What a way costs: a cell, a turn (few turns: few arrows), a cell of a room, a turn where no arrow can lie, a cell with a
## danger in its floor or ceiling.
const COST_CELL := 2
const COST_TURN := 8
const COST_BEND := 1
const COST_ROOM := 1
const COST_NO_ARROW := 30
const COST_DANGER := 60
## An arrow is seen from this far down a hall (cells).
const SEEN := 5
const KEEPS_OFF := ["trapdoor", "grabber"]
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]

## Every arrow of the floor: {x, z (m), level, dir (sim/marks.gd's eight), cell (Vector2i), signs (Array of ONE, TWO, BLOT),
## ways ([which way, how many arrows before it]: 0 lift to ONE, 1 ONE to TWO, 2 ONE to the blotter, 3 TWO to the blotter)}.
## `records`: the floor's dangers of any kind, as the run or as the wire has them. `pieces`: its furniture.
static func arrows(plan: Floor.FloorPlan, records: Array, pieces: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if plan == null or plan.landing == null:
		return out
	var job := Rules.parts_of(records)
	if job.is_empty():
		return out
	var f := _Ways.new(plan, records, pieces)
	var lift := Floor.pos_index(plan, plan.landing)
	var one := cell_before(plan, job[ONE])
	var two := cell_before(plan, job[TWO])
	var blot := cell_before(plan, job[BLOT])
	var on := f.ways(one, [two, blot])
	var to_one := f.turns(f.ways(lift, [one])[0], true)
	var to_two := f.turns(on[0], false)
	var to_blot := f.turns(on[1], false)
	f.thin([to_one])
	f.thin([to_two, to_blot])
	# From desk TWO, up to where the way from desk ONE already says how it goes on.
	var back := f.turns(f.ways(two, [blot])[0], false, to_blot)
	f.thin([back])
	var ways: Array = [[to_one, ONE], [to_two, TWO], [to_blot, BLOT], [back, BLOT]]
	for k in ways.size():
		for i in (ways[k][0] as Array).size():
			_add(out, plan, ways[k][0][i][0], ways[k][0][i][1], ways[k][1], [k, i])
	for a in out:
		var others := out.any(func(b: Dictionary) -> bool: return b != a and b["level"] == a["level"] and b["cell"] == a["cell"])
		var c: Vector2i = a["cell"]
		var d := DIRS[int(a["dir"]) / 2]
		var off := APART if others else 0.0
		a["x"] = (c.x + 0.5) * plan.cell_size + d.x * off
		a["z"] = (c.y + 0.5) * plan.cell_size + d.y * off
	return out

## The cell in front of a desk or the blotter, where whoever works at it stands.
static func cell_before(plan: Floor.FloorPlan, rec: Dictionary) -> int:
	var at := Rules.point_of(rec, Vector3(0, 0, 1.0))
	return Floor.pos_index(plan, Floor.Pos.make(int(rec["level"]), floori(at.x / plan.cell_size), floori(at.z / plan.cell_size)))

static func _add(out: Array[Dictionary], plan: Floor.FloorPlan, cell: int, dir: int, sign_: String, nth: Array) -> void:
	var p := Floor.pos_from_index(plan, cell)
	for a in out:
		if a["level"] == p.level and a["cell"] == Vector2i(p.x, p.y) and a["dir"] == dir * 2 and not a["signs"].has(ONE):
			if not a["signs"].has(sign_):
				(a["signs"] as Array).append(sign_)
			(a["ways"] as Array).append(nth)
			return
	out.append({"x": 0.0, "z": 0.0, "level": p.level, "dir": dir * 2, "cell": Vector2i(p.x, p.y), "signs": [sign_], "ways": [nth]})

## The ways of one floor.
class _Ways:
	var plan: Floor.FloorPlan
	var adj: Floor.Adjacency
	var n := 0
	var closed := {}
	var room := {}      # cell -> its room's id
	var danger := {}    # cell -> true
	var taken: Array = [[], []]   # per storey, what stands on the floor (cm)
	var lies := {}      # cell -> whether an arrow can lie there

	func _init(p: Floor.FloorPlan, records: Array, pieces: Array) -> void:
		plan = p
		adj = Floor.adjacency_of(p)
		n = p.width * p.height
		closed = Rules.closable(p, records)
		for r in p.rooms:
			for y in range(r.y, r.y + r.h):
				for x in range(r.x, r.x + r.w):
					if Floor.cell_at(p, r.level, x, y) == Floor.ROOM:
						room[r.level * n + y * p.width + x] = r.id
		for pc: Furniture.Piece in pieces:
			(taken[pc.level] as Array).append(pc.foot)
		for r: Dictionary in records:
			var level := int(r["level"])
			var at := Vector2(float(r["x"]), float(r["z"]))
			if str(r["kind"]) in KEEPS_OFF:
				danger[level * n + floori(at.y / p.cell_size) * p.width + floori(at.x / p.cell_size)] = true
			elif str(r["kind"]) == Rules.KIND and Rules.part_of(r) != "form":
				var yaw := float(r["yaw"])
				var small := Rules.part_of(r) == "blot"
				var b := Rules.box_of(at, Vector2(roundf(sin(yaw)), roundf(cos(yaw))), Rules.BLOT_HALF if small else Rules.DESK_HALF, Rules.BLOT_DEEP if small else Rules.DESK_DEEP)
				var lo := Vector2i(roundi(b[0] * 100.0), roundi(b[1] * 100.0))
				(taken[level] as Array).append(Rect2i(lo, Vector2i(roundi(b[2] * 100.0), roundi(b[3] * 100.0)) - lo))

	## Whether an arrow can lie in cell `i`: flat carpet with nothing on it, all the way out to where a second one goes.
	func can_lie(i: int) -> bool:
		if not lies.has(i):
			var p := Floor.pos_from_index(plan, i)
			var kind := Floor.cell_at(plan, p.level, p.x, p.y)
			var mid := Vector2i(roundi((p.x + 0.5) * plan.cell_size * 100.0), roundi((p.y + 0.5) * plan.cell_size * 100.0))
			var r := HALF + CLEAR + roundi(APART * 100.0)
			var box := Rect2i(mid - Vector2i(r, r), Vector2i(2 * r, 2 * r))
			lies[i] = (kind == Floor.CORRIDOR or kind == Floor.ROOM) and not danger.has(i) \
				and not (taken[p.level] as Array).any(func(f: Rect2i) -> bool: return f.intersects(box))
		return lies[i]

	## Whether `i` is a bend for whoever comes into it by `into`: a wall ahead, and the hall only goes on round a corner. It needs
	## no arrow.
	func bend(i: int, into: int) -> bool:
		if room.has(i):
			return false
		var halls := 0
		for j in range(adj.start[i], adj.start[i + 1]):
			halls += 0 if room.has(adj.list[j]) else 1
			if heading(i, adj.list[j]) == into:
				return false
		return halls == 2

	## The way one goes from cell `a` to the next, `b` (DIRS).
	func heading(a: int, b: int) -> int:
		var d := b % n - a % n
		return 0 if d == -plan.width else (1 if d == -1 else (2 if d == plan.width else 3))

	## The cells from `from` to each of `goals`: short, with few turns, and open whatever the badge doors do. Empty for one that
	## cannot be reached so.
	func ways(from: int, goals: PackedInt32Array) -> Array[PackedInt32Array]:
		# A place is a cell and the way one came into it (4: none yet).
		var best := PackedInt32Array()
		best.resize(n * 2 * 5)
		best.fill(1 << 30)
		var before := PackedInt32Array()
		before.resize(n * 2 * 5)
		before.fill(-1)
		var ends := {}
		best[from * 5 + 4] = 0
		var queue: Array[Array] = [[from * 5 + 4]]   # by cost
		var cost := -1
		while cost + 1 < queue.size() and ends.size() < goals.size():
			cost += 1
			for at: int in queue[cost]:
				if best[at] != cost:
					continue
				best[at] = -1   # done
				var cell := at / 5
				var into := at % 5
				if goals.has(cell) and not ends.has(cell):
					ends[cell] = at
				var turn := -1
				for j in range(adj.start[cell], adj.start[cell + 1]):
					var next := adj.list[j]
					if not closed.is_empty() and closed.has(Vector2i(cell, next)):
						continue
					var h := heading(cell, next)
					var c := cost + COST_CELL + (COST_ROOM if room.has(next) else 0) + (COST_DANGER if danger.has(next) else 0)
					if into != 4 and h != into:
						if turn < 0:
							turn = COST_BEND if bend(cell, into) else COST_TURN + (0 if can_lie(cell) else COST_NO_ARROW)
						c += turn
					var there := next * 5 + h
					if c < best[there]:
						best[there] = c
						before[there] = at
						while queue.size() <= c:
							queue.append([])
						queue[c].append(there)
		var out: Array[PackedInt32Array] = []
		for g in goals:
			var way := PackedInt32Array()
			var at: int = ends.get(g, -1)
			while at >= 0:
				way.append(at / 5)
				at = before[at]
			way.reverse()
			out.append(way)
		return out

	## Takes out what the next arrow makes needless: whoever stands there sees that one, down the hall they have to take. Never
	## two running, never the first or the last of a way. Ways with a beginning in common keep the same arrows on it.
	func thin(ways: Array) -> void:
		var order: Array = []   # [how far along, cell, heading], the last first
		for w: Array in ways:
			for k in range(1, w.size() - 1):
				order.append([k, w[k][0], w[k][1]])
		order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] * 100000 + a[1] * 4 + a[2] > b[0] * 100000 + b[1] * 4 + b[2])
		for o: Array in order:
			var needless := true
			for w: Array in ways:
				var k := w.find([o[1], o[2]])
				if k == 0 or k == w.size() - 1 or (k > 0 and not seen_from(o[1], w[k + 1][0])):
					needless = false
			if needless:
				for w: Array in ways:
					w.erase([o[1], o[2]])

	func seen_from(from: int, to: int) -> bool:
		var a := Floor.pos_from_index(plan, from)
		var b := Floor.pos_from_index(plan, to)
		return a.level == b.level and maxi(absi(a.x - b.x), absi(a.y - b.y)) <= SEEN and mini(absi(a.x - b.x), absi(a.y - b.y)) == 0 \
			and Sight.has_line_of_sight(plan, _eye(a), _eye(b))

	func _eye(p: Floor.Pos) -> Sight.Point3:
		return Sight.Point3.make((p.x + 0.5) * plan.cell_size, p.level * Move.LEVEL_HEIGHT + 1.65, (p.y + 0.5) * plan.cell_size, p.level)

	## Where the arrows of a way lie: [cell, heading]. `from_lift`: with one at its first junction. `laid`: the arrows of
	## another way there; at the first of them it ends.
	func turns(cells: PackedInt32Array, from_lift: bool, laid: Array = []) -> Array:
		var out: Array = []
		if cells.size() < 3:
			return out
		var first: int = room.get(cells[0], -1)
		var final: int = room.get(cells[cells.size() - 1], -1)
		var met := not from_lift
		for i in range(1, cells.size() - 1):
			var c := cells[i]
			var h := heading(c, cells[i + 1])
			for l: Array in laid:
				if l[0] == c:
					out.append(l)
					return out
			var here: int = room.get(c, -2)
			if here == final or not can_lie(c):
				continue
			var junction: bool = not met and here == -2 and adj.start[c + 1] - adj.start[c] >= 3
			met = met or junction
			var leaves: bool = here == first and room.get(cells[i + 1], -2) != first
			if leaves and not from_lift or junction or (met and here != first and h != heading(cells[i - 1], c) and not (bend(c, heading(cells[i - 1], c)) and not room.has(cells[i + 1]) and not room.has(cells[i - 1]))):
				out.append([c, h])
		return out
