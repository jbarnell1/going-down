# The Annex laid out a second way, "the wings". The same offices, corridors, stairs and atrium as sim/annex.gd's
# lattice (which is what every floor is unless a deck with the marker Places.ANNEX2 and the floor's seed say otherwise),
# and walked quite differently:
#   - The floor is two wings side by side (three from 42 cells), of unequal width, with one corridor between them, the
#     seam. Each wing has its own order of deep rows (6 cells) and shallow ones (3 cells), so a corridor that
#     runs along one wing seldom goes on in the next: it ends at the seam, in a T.
#   - Along a row the corridor that crosses it stands somewhere else than in the rows above and below. So there are no
#     regular crossroads and hardly a "straight on": at nearly every junction it is one way or the other.
#   - The rows are blocks of unequal length: the lattice's own 6 by 6 suites, singly or two together, with 3 cells of
#     small offices beside them; the shallow rows are cabins, one after the other, and here and there a break room one can
#     walk through. An open-plan room opens into the room next to it, so the way round is often through the rooms.
#   - Upstairs the crossing corridors are drawn again, so upstairs is not downstairs.
# What stays: every corridor is part of a loop (none is a bridge, none ends blind), every block keeps corridor on two
# sides or more, the same suite comes round again and again, the lift hangs off a south line that is never cut.
#
# How: draw the wings, their rows and crossings, the stairs (each in a 3 by 6 slot) and the atrium (a suite that stands
# alone between corridors), again if they do not all find a place (DRAWS times at most; then the caller lays the lattice);
# hand out the suites' templates by a regular pattern; take some of the corridor segments away; stamp the rooms. The caller
# (sim/annex.gd) turns or mirrors the plan and does the rest as it does for the lattice.
#
# Whole-number maths, every draw from a named fork of the floor's seed.
extends RefCounted

@warning_ignore_start("integer_division")

const Rng = preload("res://sim/rng.gd")
const Floor = preload("res://sim/floor.gd")
const Clinic = preload("res://sim/clinic.gd")

const MARGIN := 1
const DEEP := 6
const SHALLOW := 3
const STAIR_LENGTH := 4
## The most rooms on a floor below 42 cells, and from 42.
const MAX_ROOMS: Array[int] = [66, 80]
## One corridor segment in this many is taken away. (The lattice loses a quarter; here nothing goes straight on as it is.)
const PRUNE := 6
## Upstairs, where not every piece has rooms: up to one in this many goes to leave less long bare hall (_bare_hall) ...
const PRUNE_BARE := 4
## ... which is what a straight stretch has past this many cells with no hall off it on either side.
const BARE_FROM := 8
const LOBBY_W := 5
const LOBBY_D := 3
const SHAFT_W := 3
const SHAFT_D := 2
## How often a floor's wings are drawn before the lattice is laid instead.
const DRAWS := 60
## The least suites downstairs (the atrium apart), so that each of the three templates comes round.
const SUITES_LEAST := 7
## Stairs stand at least this far apart (cells, the larger of across and down, middle to middle).
const STAIRS_APART := 12
## Two corridors that meet the seam from either side do so at the same place or at least this far apart.
const JOG := 3

## What stands on a piece of a row. The templates (of a suite) are the lattice's own (sim/annex.gd).
const SUITE := 0
const SLOT := 1
const CABIN := 2
const STAIR := 3
const ATRIUM := 4
## A break room of 6 by 3 cells among the cabins: a door to each side, so one gets through the row by it.
const KITCHEN := 5

const OFFICES := 0
const CUBICLES := 1
const MEETING := 2
const COPY := 3
const BREAK := 4

const DIRS: Array[StringName] = [&"n", &"e", &"s", &"w"]
const FRONT_ORDER: Array[StringName] = [&"s", &"n", &"e", &"w"]

class Piece:
	var kind := SUITE
	var x := 0
	var y := 0
	var w := 0
	var h := 0
	## A suite's template, -1 for none (left solid).
	var t := -1
	## A stair's foot side; the head is opposite.
	var front: StringName = &"s"
	## No rooms stand here (_share: the floor has as many as it may): it stays solid.
	var bare := false

## A run of pieces with corridor lines on its four sides.
class Block:
	var x := 0
	var y := 0
	var w := 0
	var h := 0
	var pieces: Array[Piece] = []

## A wing's row on one level.
class Row:
	var y := 0
	var h := 0
	## Where the corridor across it is (cells from the wing's first), or -1: none.
	var cross := -1
	var blocks: Array[Block] = []
	## It holds a stair or the atrium: the same upstairs.
	var fixed := false

class Wing:
	var x := 0
	var w := 0
	## The heights of its rows, from the north.
	var rows: Array[int] = []

class Drawn:
	var wings: Array[Wing] = []
	var x0 := 0
	var y0 := 0
	var width := 0
	var height := 0
	## levels[level][wing] = its rows.
	var levels: Array = [[], []]
	var stairs: Array[Piece] = []
	var atria: Array[Piece] = []

## The corridor segments of one level: runs of cells between junctions.
class Net:
	var nodes := 0
	var cells: Array[PackedInt32Array] = []
	var seg_a := PackedInt32Array()
	var seg_b := PackedInt32Array()
	var node_segs: Array[PackedInt32Array] = []

# ---------------------------------------------------------------------------------------------
# Drawing the wings.

## Every order of `deep` deep and `shallow` shallow rows.
static func _orders(deep: int, shallow: int) -> Array:
	if deep == 0 and shallow == 0:
		return [[]]
	var out: Array = []
	if deep > 0:
		for o: Array in _orders(deep - 1, shallow):
			out.append([DEEP] + o)
	if shallow > 0:
		for o: Array in _orders(deep, shallow - 1):
			out.append([SHALLOW] + o)
	return out

## Whether two wings with these rows may stand side by side: at most one corridor goes straight on across the seam, and
## no two miss each other by a cell or two.
static func _rows_differ(a: Array, b: Array) -> bool:
	var ya := _lines(a)
	var yb := _lines(b)
	var same := 0
	for p: int in ya:
		for q: int in yb:
			if p == q:
				same += 1
			elif absi(p - q) < JOG:
				return false
	return same <= 1

## The lines between a wing's rows, from its first.
static func _lines(rows: Array) -> Array[int]:
	var out: Array[int] = []
	var y := 0
	for k in rows.size() - 1:
		y += int(rows[k]) + 1
		out.append(y)
	return out

static func _draw(rng: Rng, W: int, depth: int) -> Drawn:
	var d := Drawn.new()
	var widths: Array = rng.pick([[13, 13], [10, 16], [16, 10]])
	var orders := _orders(3, 2)
	if W >= 42:
		widths = rng.pick([[13, 10, 10], [10, 13, 10], [10, 10, 13]])
		orders = _orders(4, 1) if rng.int_in(0, 1) == 0 else _orders(3, 3)
	d.width = 1
	for w: int in widths:
		d.width += w + 1
	d.x0 = rng.int_in(MARGIN, W - MARGIN - d.width)
	d.y0 = MARGIN
	var x := d.x0 + 1
	for w: int in widths:
		var wing := Wing.new()
		wing.x = x
		wing.w = w
		x += w + 1
		var fit: Array = []
		for o: Array in orders:
			if d.wings.is_empty() or _rows_differ(d.wings[-1].rows, o):
				fit.append(o)
		if fit.is_empty():
			return null
		wing.rows.assign(rng.pick(fit))
		d.wings.append(wing)
	d.height = 1
	for h in d.wings[0].rows:
		d.height += h + 1

	# Downstairs: the crossings, then the stairs and the atrium among what they leave.
	for wing in d.wings:
		var rows: Array[Row] = []
		for k in wing.rows.size():
			rows.append(_new_row(d, wing, k))
		_cross_rows(rng, wing, rows)
		(d.levels[0] as Array).append(rows)
	var slots: Array = []
	var alone: Array = []
	var suites := 0
	for wi in d.wings.size():
		for row: Row in d.levels[0][wi]:
			for bl in row.blocks:
				for p in bl.pieces:
					if p.kind == SLOT:
						slots.append([p, row])
					elif p.kind == SUITE:
						suites += 1
						if bl.w == DEEP:
							alone.append([p, row])
	for s: Array in Clinic._shuffled(rng, slots):
		if d.stairs.size() >= (3 if depth >= 4 else 2):
			break
		var p: Piece = s[0]
		var apart := true
		for q in d.stairs:
			if maxi(absi(q.x - p.x), absi(q.y - p.y)) < STAIRS_APART:
				apart = false
		if not apart:
			continue
		p.kind = STAIR
		p.front = &"s" if rng.int_in(0, 1) == 0 else &"n"
		(s[1] as Row).fixed = true
		d.stairs.append(p)
	for s: Array in Clinic._shuffled(rng, alone):
		if d.atria.size() >= (2 if depth >= 4 else 1):
			break
		var near := false
		for q in d.atria:
			if maxi(absi(q.x - (s[0] as Piece).x), absi(q.y - (s[0] as Piece).y)) < STAIRS_APART:
				near = true
		if near:
			continue
		(s[0] as Piece).kind = ATRIUM
		(s[1] as Row).fixed = true
		d.atria.append(s[0])
		suites -= 1
	if d.stairs.size() < (3 if depth >= 4 else 2) or d.atria.size() < (2 if depth >= 4 else 1) or suites < SUITES_LEAST:
		return null

	# Upstairs: the rows of the stairs and the atrium stand; the others are crossed anew.
	for wi in d.wings.size():
		var wing := d.wings[wi]
		var rows: Array[Row] = []
		for k in wing.rows.size():
			var below: Row = d.levels[0][wi][k]
			if not below.fixed:
				rows.append(_new_row(d, wing, k))
				continue
			var row := _new_row(d, wing, k)
			row.fixed = true
			row.cross = below.cross
			for bl in below.blocks:
				var nb := Block.new()
				nb.x = bl.x
				nb.y = bl.y
				nb.w = bl.w
				nb.h = bl.h
				for p in bl.pieces:
					var q := _piece(p.kind, p.x, p.y, p.w, p.h)
					q.front = p.front
					nb.pieces.append(q)
				row.blocks.append(nb)
			rows.append(row)
		_cross_rows(rng, wing, rows)
		(d.levels[1] as Array).append(rows)
	return d

static func _new_row(d: Drawn, wing: Wing, k: int) -> Row:
	var row := Row.new()
	row.h = wing.rows[k]
	row.y = d.y0 + 1
	for j in k:
		row.y += wing.rows[j] + 1
	return row

## Draws where each row of a wing is crossed (the fixed ones stand) and lays its pieces. Never in line with the row
## above or below; at most one deep row of a wing is not crossed at all.
static func _cross_rows(rng: Rng, wing: Wing, rows: Array[Row]) -> void:
	var whole := 0
	for row in rows:
		if row.fixed and row.h == DEEP and row.cross < 0:
			whole += 1
	for k in rows.size():
		var row := rows[k]
		if row.fixed:
			continue
		var options: Array[int] = []
		if row.h == DEEP:
			for c in range(3, wing.w - 3, 3):
				options.append(c)
			if whole == 0:
				options.append(-1)
		else:
			for c in range(6, wing.w - 6, 3):
				options.append(c)
		var fit: Array[int] = []
		for c in options:
			if c >= 0 and ((k > 0 and rows[k - 1].cross == c) or (k + 1 < rows.size() and rows[k + 1].fixed and rows[k + 1].cross == c)):
				continue
			fit.append(c)
		row.cross = rng.pick(fit) if not fit.is_empty() else -1
		whole += 1 if row.h == DEEP and row.cross < 0 else 0
		if row.cross >= 0:
			row.blocks.append(_block(rng, wing.x, row.y, row.cross, row.h, -1))
			row.blocks.append(_block(rng, wing.x + row.cross + 1, row.y, wing.w - row.cross - 1, row.h, -1))
		else:
			row.blocks.append(_block(rng, wing.x, row.y, wing.w, row.h, 0))

static func _piece(kind: int, x: int, y: int, w: int, h: int) -> Piece:
	var p := Piece.new()
	p.kind = kind
	p.x = x
	p.y = y
	p.w = w
	p.h = h
	return p

## A block's pieces, west to east. `gap` 0: the block is one cell longer than its pieces, and that cell stays solid,
## somewhere between them or at an end.
static func _block(rng: Rng, x: int, y: int, w: int, h: int, gap: int) -> Block:
	var bl := Block.new()
	bl.x = x
	bl.y = y
	bl.w = w
	bl.h = h
	var threes := w / 3
	var sizes: Array = []
	if h == SHALLOW:
		for _k in threes:
			sizes.append(3)
		if threes >= 2 and rng.int_in(0, 1) == 0:
			sizes.resize(threes - 2)
			sizes.insert(rng.int_in(0, sizes.size()), 6)
	else:
		for _k in threes / 2:
			sizes.append(6)
		if threes % 2 == 1:
			sizes.insert(rng.int_in(0, sizes.size()), 3)
		elif threes == 4 and rng.int_in(0, 2) == 0:
			sizes = [3, 6, 3]
	var solid_at := rng.int_in(0, sizes.size()) if gap == 0 else -1
	var at := x
	for k in sizes.size():
		if k == solid_at:
			at += 1
		var s: int = sizes[k]
		var kind := (KITCHEN if s == 6 else CABIN) if h == SHALLOW else (SUITE if s == 6 else SLOT)
		bl.pieces.append(_piece(kind, at, y, s, h))
		at += s
	return bl

# ---------------------------------------------------------------------------------------------
# The corridors.

## Every corridor line of a level: 1 per cell of the grid.
static func _corridors(d: Drawn, level: int, W: int, H: int) -> PackedByteArray:
	var corr := PackedByteArray()
	corr.resize(W * H)
	var x1 := d.x0 + d.width - 1
	var y1 := d.y0 + d.height - 1
	for x in range(d.x0, x1 + 1):
		corr[d.y0 * W + x] = 1
		corr[y1 * W + x] = 1
	for y in range(d.y0, y1 + 1):
		corr[y * W + d.x0] = 1
		for wing in d.wings:
			corr[y * W + wing.x + wing.w] = 1
	for wi in d.wings.size():
		var wing := d.wings[wi]
		for row: Row in d.levels[level][wi]:
			for x in range(wing.x, wing.x + wing.w):
				corr[(row.y - 1) * W + x] = 1
			if row.cross >= 0:
				for y in range(row.y, row.y + row.h):
					corr[y * W + wing.x + row.cross] = 1
	return corr

static func _make_net(corr: PackedByteArray, W: int) -> Net:
	var net := Net.new()
	var steps := PackedInt32Array([-W, 1, W, -1])
	var node_at := {}
	for i in corr.size():
		if corr[i] == 0:
			continue
		var ways := 0
		for s in steps:
			ways += corr[i + s]
		if ways != 2 or corr[i - 1] != corr[i + 1]:
			node_at[i] = net.nodes
			net.nodes += 1
			net.node_segs.append(PackedInt32Array())
	for i: int in node_at:
		for s: int in [1, W]:
			if corr[i + s] == 0:
				continue
			var list := PackedInt32Array()
			var j := i + s
			while not node_at.has(j):
				list.append(j)
				j += s
			var id := net.cells.size()
			net.cells.append(list)
			net.seg_a.append(node_at[i])
			net.seg_b.append(node_at[j])
			for nd: int in [node_at[i], node_at[j]]:
				var segs := net.node_segs[nd]
				segs.append(id)
				net.node_segs[nd] = segs
	return net

## Whether the segments left join every junction into one piece and none of them is a bridge (Tarjan, iterative).
static func _sound(net: Net, present: PackedByteArray) -> bool:
	var disc := PackedInt32Array()
	disc.resize(net.nodes)
	disc.fill(-1)
	var low := PackedInt32Array()
	low.resize(net.nodes)
	var st_node := PackedInt32Array([0])
	var st_edge := PackedInt32Array([-1])
	var st_next := PackedInt32Array([0])
	disc[0] = 0
	var timer := 1
	while not st_node.is_empty():
		var top := st_node.size() - 1
		var u := st_node[top]
		var segs := net.node_segs[u]
		var k := st_next[top]
		if k < segs.size():
			st_next[top] = k + 1
			var e := segs[k]
			if present[e] == 0 or e == st_edge[top]:
				continue
			var v := net.seg_a[e] if net.seg_b[e] == u else net.seg_b[e]
			if disc[v] == -1:
				disc[v] = timer
				low[v] = timer
				timer += 1
				st_node.append(v)
				st_edge.append(e)
				st_next.append(0)
			else:
				low[u] = mini(low[u], disc[v])
		else:
			st_node.resize(top)
			st_edge.resize(top)
			st_next.resize(top)
			if top > 0:
				var p := st_node[top - 1]
				low[p] = mini(low[p], low[u])
				if low[u] > disc[p]:
					return false
	return timer == net.nodes

## Takes one segment in PRUNE away, in a seeded order: never a kept cell, never one that would leave a bridge, a block
## with corridor on fewer than two sides (unless nothing of it holds rooms), or a piece without its way in. Where some
## pieces hold no rooms (upstairs), first those whose going leaves less long bare hall (_bare_hall),
## up to one in PRUNE_BARE, and then none that leaves more. `corr` is changed in place.
static func _prune(rng: Rng, net: Net, corr: PackedByteArray, W: int, keep: Dictionary, blocks: Array[Block]) -> PackedByteArray:
	var present := PackedByteArray()
	present.resize(net.cells.size())
	present.fill(1)
	var order: Array = []
	for s in net.cells.size():
		order.append(s)
	order = Clinic._shuffled(rng, order)
	var target := net.cells.size() / PRUNE
	var gone := 0
	if blocks.any(func(bl: Block) -> bool: return bl.pieces.any(func(q: Piece) -> bool: return q.bare)):
		var bare := _bare_hall(corr, W)
		for first: bool in [true, false]:
			for s: int in order:
				if gone >= (net.cells.size() / PRUNE_BARE if first else target):
					break
				if present[s] == 0 or not _take(net, present, corr, W, keep, blocks, s):
					continue
				var now := _bare_hall(corr, W)
				if now < bare or (now == bare and not first):
					bare = now
					gone += 1
				else:
					_give_back(net, present, corr, s)
		return corr
	for s: int in order:
		if gone >= target:
			break
		gone += 1 if _take(net, present, corr, W, keep, blocks, s) else 0
	return corr

## Takes segment `s` away if it may go; whether it went.
static func _take(net: Net, present: PackedByteArray, corr: PackedByteArray, W: int, keep: Dictionary, blocks: Array[Block], s: int) -> bool:
	for i in net.cells[s]:
		if keep.has(i):
			return false
	present[s] = 0
	for i in net.cells[s]:
		corr[i] = 0
	var ok := _sound(net, present)
	if ok:
		var a := net.cells[s][0]
		var b := net.cells[s][net.cells[s].size() - 1]
		for bl in blocks:
			if a % W > bl.x + bl.w or b % W < bl.x - 1 or a / W > bl.y + bl.h or b / W < bl.y - 1:
				continue
			if not _block_ok(corr, W, bl):
				ok = false
				break
	if not ok:
		_give_back(net, present, corr, s)
	return ok

static func _give_back(net: Net, present: PackedByteArray, corr: PackedByteArray, s: int) -> void:
	present[s] = 1
	for i in net.cells[s]:
		corr[i] = 1

## How many hall cells there are past the first BARE_FROM of every straight stretch with no hall off it on either side.
static func _bare_hall(corr: PackedByteArray, W: int) -> int:
	var out := 0
	var H := corr.size() / W
	for way in 2:
		var along := 1 if way == 0 else W
		var side := W if way == 0 else 1
		for a in range(1, (H if way == 0 else W) - 1):
			var run := 0
			for b in range(1, (W if way == 0 else H) - 1):
				var i := a * side + b * along
				run = run + 1 if corr[i] == 1 and corr[i - side] == 0 and corr[i + side] == 0 else 0
				out += 1 if run > BARE_FROM else 0
	return out

static func _block_ok(corr: PackedByteArray, W: int, bl: Block) -> bool:
	if not bl.pieces.is_empty() and bl.pieces.all(func(q: Piece) -> bool: return q.bare):
		return true
	var sides := 0
	for d in DIRS:
		sides += 1 if _way(corr, W, bl.x, bl.y, bl.w, bl.h, d, []) != Vector2i(-1, -1) else 0
	if sides < 2:
		return false
	for p in bl.pieces:
		if p.bare:
			continue
		match p.kind:
			SUITE:
				if p.t >= 0 and _front_for(corr, W, p) == &"":
					return false
			SLOT, CABIN:
				if not _corr(corr, W, p.x + 1, p.y - 1) and not _corr(corr, W, p.x + 1, p.y + p.h):
					return false
			KITCHEN:
				if not _corr(corr, W, p.x + 1, p.y - 1) and not _corr(corr, W, p.x + 4, p.y + p.h):
					return false
	return true

static func _corr(corr: PackedByteArray, W: int, x: int, y: int) -> bool:
	return corr[y * W + x] == 1

## The cell outside a rectangle's side `d` where a door to a corridor may go: the first of `prefer` (cells along the side
## from its west or north end) that is corridor, else the first that is; (-1, -1) when none is.
static func _way(corr: PackedByteArray, W: int, x: int, y: int, w: int, h: int, d: StringName, prefer: Array) -> Vector2i:
	var along := w if d == &"n" or d == &"s" else h
	for k: int in prefer + range(along):
		var c := Vector2i(x + k, y - 1)
		match d:
			&"s":
				c = Vector2i(x + k, y + h)
			&"w":
				c = Vector2i(x - 1, y + k)
			&"e":
				c = Vector2i(x + w, y + k)
		if _corr(corr, W, c.x, c.y):
			return c
	return Vector2i(-1, -1)

# ---------------------------------------------------------------------------------------------
# The rooms.

## A suite's local cell (its front to the south, as sim/annex.gd's Stamp) to cells from its north-west one.
static func _map(front: StringName, x: int, y: int) -> Vector2i:
	return Stamp.map_local(front, x, y)

## The side a suite's template can face: the first with corridor before its front doors, or &"".
static func _front_for(corr: PackedByteArray, W: int, p: Piece) -> StringName:
	for f in FRONT_ORDER:
		var a := _map(f, 1, DEEP) + Vector2i(p.x, p.y)
		var b := _map(f, 4, DEEP) + Vector2i(p.x, p.y)
		var mid := _map(f, 2, DEEP) + Vector2i(p.x, p.y)
		var ok := false
		match p.t:
			OFFICES, MEETING:
				ok = _corr(corr, W, a.x, a.y) and _corr(corr, W, b.x, b.y)
			_:
				ok = _corr(corr, W, mid.x, mid.y)
		if ok:
			return f
	return &""

static func _rooms_of(t: int) -> int:
	match t:
		OFFICES:
			return 4
		CUBICLES:
			return 1
		BREAK:
			return 2
	return 3

class Stamp:
	var b: Clinic.Builder
	var level := 0
	var at := Vector2i.ZERO
	var front: StringName = &"s"

	static func map_local(f: StringName, x: int, y: int) -> Vector2i:
		match f:
			&"s":
				return Vector2i(x, y)
			&"n":
				return Vector2i(DEEP - 1 - x, DEEP - 1 - y)
			&"e":
				return Vector2i(y, DEEP - 1 - x)
		return Vector2i(DEEP - 1 - y, x)

	func room(kind: StringName, x: int, y: int, w: int, h: int) -> void:
		var a := at + map_local(front, x, y)
		var c := at + map_local(front, x + w - 1, y + h - 1)
		Clinic._add_room(b, level, kind, mini(a.x, c.x), mini(a.y, c.y), absi(c.x - a.x) + 1, absi(c.y - a.y) + 1)

	func door(ax: int, ay: int, bx: int, by: int) -> void:
		var p := at + map_local(front, ax, ay)
		var q := at + map_local(front, bx, by)
		Clinic._add_door(b, level, p.x, p.y, q.x, q.y)

## One suite, the lattice's templates (sim/annex.gd _stamp), each door only where there is corridor.
static func _suite(b: Clinic.Builder, corr: PackedByteArray, W: int, level: int, p: Piece) -> void:
	var s := Stamp.new()
	s.b = b
	s.level = level
	s.at = Vector2i(p.x, p.y)
	s.front = _front_for(corr, W, p)
	var out := func(x: int, y: int) -> bool:
		var c := s.at + _map(s.front, x, y)
		return _corr(corr, W, c.x, c.y)
	match p.t:
		OFFICES:
			s.room(&"office", 0, 0, 3, 3)
			s.room(&"office", 3, 0, 3, 3)
			s.room(&"office", 0, 3, 3, 3)
			s.room(&"office", 3, 3, 3, 3)
			for x: int in [1, 4]:
				s.door(x, 5, x, 6)
				if out.call(x, -1):
					s.door(x, 0, x, -1)
				else:
					s.door(x, 2, x, 3)
		CUBICLES:
			s.room(&"cubicles", 0, 0, 6, 6)
			for d in DIRS:
				var c := _way(corr, W, p.x, p.y, 6, 6, d, [3, 2] if d == &"n" or d == &"w" else [2, 3])
				if c.x >= 0:
					Clinic._add_door(b, level, clampi(c.x, p.x, p.x + 5), clampi(c.y, p.y, p.y + 5), c.x, c.y)
		MEETING:
			s.room(&"meeting", 0, 2, 6, 4)
			s.door(1, 5, 1, 6)
			s.door(4, 5, 4, 6)
			s.room(&"closet", 0, 0, 3, 2)
			s.door(1, 1, 1, 2)
			s.room(&"closet", 3, 0, 3, 2)
			s.door(4, 1, 4, 2)
		COPY:
			s.room(&"copy", 0, 4, 6, 2)
			s.door(2, 5, 2, 6)
			s.room(&"store", 0, 0, 3, 4)
			s.door(1, 3, 1, 4)
			s.room(&"store", 3, 0, 3, 4)
			s.door(4, 3, 4, 4)
		BREAK:
			s.room(&"break", 0, 0, 4, 6)
			s.door(2, 5, 2, 6)
			if out.call(1, -1):
				s.door(1, 0, 1, -1)
			s.room(&"closet", 4, 0, 2, 6)
			s.door(3, 3, 4, 3)

## A slot: two small offices back to back, each on its own corridor, or one through the other where that is gone.
static func _slot(b: Clinic.Builder, corr: PackedByteArray, W: int, level: int, p: Piece) -> void:
	Clinic._add_room(b, level, &"office", p.x, p.y, 3, 3)
	Clinic._add_room(b, level, &"office", p.x, p.y + 3, 3, 3)
	var n := _corr(corr, W, p.x + 1, p.y - 1)
	var s := _corr(corr, W, p.x + 1, p.y + 6)
	if n:
		Clinic._add_door(b, level, p.x + 1, p.y, p.x + 1, p.y - 1)
	if s:
		Clinic._add_door(b, level, p.x + 1, p.y + 5, p.x + 1, p.y + 6)
	if not n or not s:
		Clinic._add_door(b, level, p.x + 1, p.y + 2, p.x + 1, p.y + 3)

## A cabin: one small office with one door, to the north and to the south by turns.
static func _cabin(b: Clinic.Builder, corr: PackedByteArray, W: int, level: int, p: Piece, north: bool) -> void:
	Clinic._add_room(b, level, &"office", p.x, p.y, 3, 3)
	var n := _corr(corr, W, p.x + 1, p.y - 1)
	if n and (north or not _corr(corr, W, p.x + 1, p.y + 3)):
		Clinic._add_door(b, level, p.x + 1, p.y, p.x + 1, p.y - 1)
	else:
		Clinic._add_door(b, level, p.x + 1, p.y + 2, p.x + 1, p.y + 3)

static func _kitchen(b: Clinic.Builder, corr: PackedByteArray, W: int, level: int, p: Piece) -> void:
	Clinic._add_room(b, level, &"break", p.x, p.y, 6, 3)
	if _corr(corr, W, p.x + 1, p.y - 1):
		Clinic._add_door(b, level, p.x + 1, p.y, p.x + 1, p.y - 1)
	if _corr(corr, W, p.x + 4, p.y + 3):
		Clinic._add_door(b, level, p.x + 4, p.y + 2, p.x + 4, p.y + 3)

## An open-plan suite's doors into the rooms beside it in the same block: never into a side branch's.
static func _through(b: Clinic.Builder, W: int, level: int, bl: Block) -> void:
	var at := {}
	for r in b.rooms:
		if r.level != level:
			continue
		for y in range(r.y, r.y + r.h):
			for x in range(r.x, r.x + r.w):
				at[y * W + x] = r.kind
	for k in bl.pieces.size() - 1:
		var p := bl.pieces[k]
		var q := bl.pieces[k + 1]
		if p.x + p.w != q.x or not ((p.kind == SUITE and p.t == CUBICLES) or (q.kind == SUITE and q.t == CUBICLES)):
			continue
		for y: int in [bl.y + 4, bl.y + 1, bl.y + 3, bl.y + 2]:
			if at.get(y * W + q.x - 1, &"") in [&"office", &"cubicles", &"break", &"meeting"] and at.get(y * W + q.x, &"") in [&"office", &"cubicles", &"break", &"meeting"]:
				Clinic._add_door(b, level, q.x - 1, y, q.x, y)
				break

# ---------------------------------------------------------------------------------------------

## The pieces of each level in the order they get their rooms, [piece, its place in its block]; those the floor has no
## rooms left for are marked bare. Downstairs all of them; upstairs in a seeded order while there is room for more.
## `rooms`: how many stand already, of `most`.
static func _share(tr: Rng, blocks: Array, rooms: int, most: int) -> Array:
	var out: Array = []
	for level in 2:
		var list: Array = []
		for bl: Block in blocks[level]:
			for k in bl.pieces.size():
				if bl.pieces[k].kind in [SUITE, SLOT, CABIN, KITCHEN]:
					list.append([bl.pieces[k], k])
		if level == 1:
			# The suites first, then one piece of every block that has none, so no block is bare while there is room.
			var first: Array = []
			var second: Array = []
			var third: Array = []
			for bl: Block in blocks[level]:
				var small: Array = []
				for e: Array in list:
					if bl.pieces.has(e[0]):
						(first if (e[0] as Piece).kind == SUITE else small).append(e)
				small = Clinic._shuffled(tr, small)
				if not small.is_empty() and not bl.pieces.any(func(q: Piece) -> bool: return q.kind == SUITE):
					second.append(small.pop_front())
				third.append_array(small)
			list = Clinic._shuffled(tr, first) + Clinic._shuffled(tr, second) + Clinic._shuffled(tr, third)
		for e: Array in list:
			var p: Piece = e[0]
			var need := _rooms_of(p.t) if p.kind == SUITE else (2 if p.kind == SLOT else 1)
			p.bare = rooms + need > most
			rooms += 0 if p.bare else need
		out.append(list)
	return out

class Laid:
	var canon: Clinic.Canonical
	## The suites that hold rooms, [level, x, y] (the north-west cell).
	var suites: Array[Vector3i] = []

## The whole floor before it is turned or mirrored; null when no draw found room for everything.
static func lay_out(root: Rng, depth: int, W: int, H: int) -> Laid:
	var d: Drawn = null
	for k in DRAWS:
		d = _draw(root.fork("wings:%d" % k), W, depth)
		if d != null:
			break
	if d == null:
		return null
	var out := Laid.new()
	var b := Clinic._new_builder(W, H)
	b.budget = Clinic.UNLIMITED
	var spine_y := d.y0 + d.height - 1

	# --- Templates, by a regular pattern along the rows: downstairs three (the copy suite, the
	# open-plan room, and less often one of the others), upstairs the open-plan and the meeting room.
	var tr := root.fork("templates")
	var blocks: Array = [[] as Array[Block], [] as Array[Block]]
	var suites: Array = [[], []]
	for level in 2:
		for wi in d.wings.size():
			for row: Row in d.levels[level][wi]:
				for bl in row.blocks:
					(blocks[level] as Array[Block]).append(bl)
					for p in bl.pieces:
						if p.kind == SUITE:
							(suites[level] as Array).append(p)
	var other: int = tr.pick([OFFICES, MEETING, BREAK])
	var pattern: Array = [COPY, CUBICLES, other, COPY, CUBICLES] if tr.int_in(0, 1) == 0 else [COPY, other, CUBICLES, COPY, CUBICLES]
	for k in (suites[0] as Array).size():
		((suites[0] as Array)[k] as Piece).t = pattern[k % pattern.size()]
	var turn := tr.int_in(0, 1)
	for k in (suites[1] as Array).size():
		((suites[1] as Array)[k] as Piece).t = [CUBICLES, MEETING][(k + turn) % 2]

	# --- Which pieces get their rooms, and so which stay solid (besides the lobby and the atria).
	var lists := _share(tr, blocks, 1 + d.atria.size(), MAX_ROOMS[1 if W >= 42 else 0])

	# --- Corridors, some of them taken away.
	var corrs: Array[PackedByteArray] = []
	for level in 2:
		var corr := _corridors(d, level, W, H)
		var keep := {}
		if level == 0:
			for x in range(d.x0, d.x0 + d.width):
				keep[spine_y * W + x] = true
		for p in d.stairs:
			keep[(p.y + DEEP if (p.front == &"s") == (level == 0) else p.y - 1) * W + p.x + 1] = true
		if level == 1:
			for p in d.atria:
				for k in DEEP:
					for c: Vector2i in [Vector2i(p.x + k, p.y - 1), Vector2i(p.x + k, p.y + DEEP), Vector2i(p.x - 1, p.y + k), Vector2i(p.x + DEEP, p.y + k)]:
						keep[c.y * W + c.x] = true
		corr = _prune(root.fork("prune%d" % level), _make_net(corr, W), corr, W, keep, blocks[level])
		corrs.append(corr)
		for i in corr.size():
			if corr[i] == 1:
				Clinic._set_cell(b, level, i % W, i / W, Floor.CORRIDOR)

	# --- The lift's lobby off the south line, as the lattice's: two doors, the shaft and the car's space kept solid.
	var lx := root.fork("lobby").int_in(d.x0 + 2, d.x0 + d.width - 3 - (LOBBY_W - 1))
	var lobby := Clinic._add_room(b, 0, &"lobby", lx, spine_y + 1, LOBBY_W, LOBBY_D)
	Clinic._add_door(b, 0, lx, spine_y, lx, spine_y + 1)
	Clinic._add_door(b, 0, lx + LOBBY_W - 1, spine_y, lx + LOBBY_W - 1, spine_y + 1)
	var landing := Floor.Pos.make(0, lx + LOBBY_W / 2, lobby.y + lobby.h - 1)
	Clinic._set_cell(b, 0, landing.x, landing.y, Floor.LANDING)

	# --- Stairs: four cells from the foot's corridor, up the middle of the slot; two cells of corridor to the head's.
	for p in d.stairs:
		var up := -1 if p.front == &"s" else 1
		var foot := p.y + DEEP - 1 if p.front == &"s" else p.y
		var stair := Floor.Stair.make(p.x + 1, foot, &"n" if up < 0 else &"s", STAIR_LENGTH)
		b.stairs.append(stair)
		for c in Floor.stair_cells(stair):
			Clinic._set_cell(b, 0, c.x, c.y, Floor.STAIR)
			Clinic._set_cell(b, 1, c.x, c.y, Floor.STAIR)
		for k in 2:
			Clinic._set_cell(b, 1, p.x + 1, foot + up * (STAIR_LENGTH + k), Floor.CORRIDOR)

	# --- Atria: a room with a door on every side that has corridor, open to a balcony all round upstairs.
	for p in d.atria:
		Clinic._add_room(b, 0, &"atrium", p.x, p.y, DEEP, DEEP)
		for s in DIRS:
			var c := _way(corrs[0], W, p.x, p.y, DEEP, DEEP, s, [2] if s == &"n" or s == &"e" else [3])
			if c.x >= 0:
				Clinic._add_door(b, 0, c.x, c.y, clampi(c.x, p.x, p.x + DEEP - 1), clampi(c.y, p.y, p.y + DEEP - 1))
		Clinic._carve(b, 1, p.x, p.y, DEEP, DEEP, Floor.ATRIUM_OPEN)

	# --- Rooms.
	for level in 2:
		for e: Array in lists[level]:
			var p: Piece = e[0]
			if p.bare:
				p.t = -1
				continue
			match p.kind:
				SUITE:
					_suite(b, corrs[level], W, level, p)
					out.suites.append(Vector3i(level, p.x, p.y))
				SLOT:
					_slot(b, corrs[level], W, level, p)
				KITCHEN:
					_kitchen(b, corrs[level], W, level, p)
				CABIN:
					_cabin(b, corrs[level], W, level, p, int(e[1]) % 2 == 0)
		for bl: Block in blocks[level]:
			_through(b, W, level, bl)

	out.canon = Clinic.Canonical.new()
	out.canon.b = b
	out.canon.landing = landing
	return out
