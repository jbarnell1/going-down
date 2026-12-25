# The breakers (PZ2): a breaker panel in one side room of the Annex, and somewhere else a tall steel records cabinet
# whose door a magnet holds. Each of the panel's four big knife switches cuts the lights of one block of the lattice
# round it, for a while. The magnet lives on its own block's lights: no light, no lock. One pulls, one goes and looks;
# alone it is pulled and walked. Not a danger: it rides on their base (sim/dangers.gd "extra", as PZ1's lock).
#
# TWO RECORDS a floor, the same for every player, from the floor's seed:
#   the panel     at the foot of its wall's face, yaw facing into its room. States: up (all four switches on), or one,
#                 two, three, four (that switch is down and its block is dark).
#                 n = [until (host time the switch throws itself back), the dark block's low corner x and z (metres)],
#                 zeros while all are up. Which switch is which block is never on the wire until it is pulled.
#   the cabinet   the same, in a room of one of the four blocks. States: shut -> opening -> open.
#                 n = [what was taken (1 the envelope, 2 the other thing), what the other thing is (0 a flare, 1 a
#                 carton), its block's low corner x and z].
#
# THE RULES (step). A player asks with the inventory request "lock" and a number of theirs (SWITCH to GIFT below, apart
# from the first lock's). Taken in the run's player order, each from the switches as they stand then:
#   a switch that is up comes down and its block is dark for DARK seconds; only one block is dark at a time, so another
#   that was down goes back up. A switch that is down is pushed up by hand. When the time is over it throws itself back.
#   Every throw is one clack, an honest noise of its reach (danger.breakers.clack_loud). A switch that has just moved
#   takes nothing for REST seconds, so two hands on one switch are one pull, and no block can be made to flicker.
#   The dark is the base's own dark region, as failing_lights': MARGIN inside the block's walls, so a resident counts as
#   unlit only well inside. The rules' dark begins LEAD seconds after the pull (every screen is dark by then) and ends
#   at the moment the switch goes up (screens light the block a moment after, client/dangers/breakers_view.gd).
#   Residents do in it what their own rules do in any dark (sim/dangers/effects.gd hides_resident); nothing here is told
#   to them or asked of them.
#   The magnet holds while the middle of the cabinet's block is lit. The lift's blink and blackout put those lights out
#   too, so they let it go as well: anyone at the cabinet in a blink may open it. Opened, it stays open.
#   Tried while it holds: a dull thunk, nothing else (no noise a resident hears).
#   GRACE: a press made while the lamp was dark on that player's screen still counts this long after the lights are back.
#   The envelope pays `pay` drawers' worth of found credits (never the floor quota); beside it is one spare flare, or a
#   juice carton in a run without flares.
#
# WHERE (place), all on one storey:
#   - the panel in a closed room, a side room (a stores or a closet off another room) before any other, on a whole bare
#     wall clear of furniture, hides and doors, `from` cells of walking or more from the lift, NEAR_RECORD from a danger;
#   - its four blocks: the nearest on foot that have rooms, are closed on every side, hold no lift, atrium, stair or
#     danger, are not the panel's own, and of which no doorway of the panel's room sees even a doorway (so no spot of that
#     room sees in: every line out of a closed room passes one of its doorways);
#   - the cabinet in one of the four, on a whole wall with room for its door, at most `walk` seconds from the panel.
# The plan is only read; no door of the floor is touched. The panel and the cabinet are solid, like furniture.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Walls = preload("res://sim/walls.gd")
const Sight = preload("res://sim/sight.gd")
const Settings = preload("res://sim/settings.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")
const Reach = preload("res://sim/dangers/reach.gd")

const S_DARK := &"danger.breakers.dark"
const S_PAY := &"danger.breakers.pay"
const S_CLACK := &"danger.breakers.clack_loud"
const S_FROM := &"danger.breakers.from"
const S_WALK := &"danger.breakers.walk"
const DARK := 30.0
const PAY := 3.0
const CLACK_LOUD := 16.0
const FROM := 5
const WALK := 18.0
## Walking pace (m/s), for `walk`.
const PACE := 3.0

const LEAD := 0.35
const GRACE := 0.6
const REST := 1.0
## A press that said the lamp was dark but came before the rules' own dark: how long it waits for it.
const WAIT := LEAD + 0.15
## At most one thunk of the held door in this long.
const THUNK := 0.4
## The cabinet's door swings this long; then what is inside can be taken.
const OPEN := 0.9
## The dark region stops this far inside the block's walls (failing_lights' own).
const MARGIN := 1.1

const DOWN: Array[StringName] = [&"one", &"two", &"three", &"four"]
const STATES: Array[StringName] = [&"up", &"one", &"two", &"three", &"four", &"shut", &"opening", &"open"]
const CABINET_STATES: Array[StringName] = [&"shut", &"opening", &"open"]

## The lattice: a corridor line every PITCH cells, blocks of BLOCK between them (sim/annex.gd).
const PITCH := 7
const BLOCK := 6

## Sizes (metres), a wall face FACE from its wall line.
const FACE := 0.07
const PANEL_WIDE := 0.92
const PANEL_DEEP := 0.20
const PANEL_TALL := 1.00
const PANEL_FOOT := 0.85
const PIVOTS: Array[float] = [-0.30, -0.10, 0.10, 0.30]
const PIVOT_Y := 0.42
const PIVOT_Z := 0.15
const CAB_WIDE := 0.84
const CAB_DEEP := 0.50
const CAB_TALL := 1.62
const SHELF := 0.92
## The door under the fixed header the magnet sits in.
const DOOR_TALL := 1.45
## The magnet's lamp on the cabinet's top right corner.
const LAMP := Vector3(0.33, 1.54, 0.55)

## What F works, by number: the four switches, the cabinet's door (the lamp dead), the same tried while the lamp burns,
## the envelope, the thing beside it.
const SWITCH := 8
const DOOR := 12
const TRY := 13
const ENVELOPE := 14
const GIFT := 15
## Where each is in its record's own frame (x to the right as a player faces it, y over the floor, z out of the wall).
const THINGS := {
	8: Vector3(-0.30, PANEL_FOOT + 0.55, 0.22), 9: Vector3(-0.10, PANEL_FOOT + 0.55, 0.22),
	10: Vector3(0.10, PANEL_FOOT + 0.55, 0.22), 11: Vector3(0.30, PANEL_FOOT + 0.55, 0.22),
	12: Vector3(0.0, 1.20, 0.52), 13: Vector3(0.0, 1.20, 0.52),
	14: Vector3(-0.16, SHELF + 0.06, 0.30), 15: Vector3(0.16, SHELF + 0.08, 0.30),
}
const REACH := 1.7
const VIEW_ACROSS := 26.0
const VIEW_UP := 65.0
const REACH_SLACK := 0.6

const NEAR_RECORD := 3.0
const STAND := 0.8
## Clear wall to each side of the cabinet's middle and clear floor out from its front: the door's swing, and a body.
const CAB_HALF := 0.72
const CAB_CLEAR := 1.0
const PER_ROOM := 3

func kind_name() -> StringName:
	return &"breakers"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

## One block of the lattice on one storey.
class Block:
	extends RefCounted
	var level := 0
	## Its low corner cell.
	var x := 0
	var y := 0
	var rooms: Array[Floor.Room] = []
	## Whether a switch may cut it.
	var fits := false
	## Where one could look in: the middle of each doorway on its walls (x and z), and the way in.
	var ways: Array = []

	func has(level_: int, cx: int, cy: int) -> bool:
		return level_ == level and cx >= x and cx < x + BLOCK and cy >= y and cy < y + BLOCK

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := p.plan
	if plan == null or plan.place != &"annex" or p.lift_steps.is_empty():
		return out
	var blocks := blocks_of(plan, p.taken)
	var from := Settings.i(p.tuning, S_FROM, FROM)
	var most := int(floor(Settings.f(p.tuning, S_WALK, WALK) * PACE / float(plan.cell_size)))
	var shut := _shut_doors(plan, p.taken)
	var tiers: Array = [[], []]
	for r in plan.rooms:
		if Lock.closed_room(plan, r):
			(tiers[0 if r.branch == &"side" else 1] as Array).append(r)
	for tier: Array in tiers:
		while not tier.is_empty():
			var i := int(floor(p.rng.next() * float(tier.size())))
			var r: Floor.Room = tier[i]
			tier[i] = tier[tier.size() - 1]
			tier.pop_back()
			var own: Block = null
			for b in blocks:
				if b.has(r.level, r.x, r.y):
					own = b
			if own == null:
				continue
			var spots: Array[Dictionary] = []
			for s in Lock.wall_spots(plan, r, PANEL_WIDE * 0.5 + 0.1, FACE + PANEL_DEEP + STAND, p.pieces, p.hides):
				if _usable(p, s, from) and doors_clear(plan, r, box_of(s["at"], s["n"], PANEL_WIDE, PANEL_DEEP)):
					spots.append(s)
			if spots.is_empty():
				continue
			var panel := spots[int(floor(p.rng.next() * float(spots.size())))]
			var walk := walks_from(plan, panel["cell"], shut)
			var four := _four(plan, blocks, own, r, walk)
			if four.size() < 4:
				continue
			_shuffle(four, p.rng)
			var order: Array = [0, 1, 2, 3]
			_shuffle(order, p.rng)
			for which: int in order:
				var cab := _cabinet(p, four[which], walk, most, from)
				if not cab.is_empty():
					return _records(p, panel, cab, four, which)
	return out

static func _shuffle(list: Array, rng: Api.Rng) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := int(floor(rng.next() * float(i + 1)))
		var was: Variant = list[i]
		list[i] = list[j]
		list[j] = was

## The four nearest blocks on foot that fit and that the panel's room cannot see into; fewer when there are not four.
static func _four(plan: Floor.FloorPlan, blocks: Array[Block], own: Block, room: Floor.Room, walk: PackedInt32Array) -> Array:
	var near: Array = []
	for i in blocks.size():
		var b := blocks[i]
		if b == own or not b.fits or b.level != own.level:
			continue
		var steps := -1
		for w: Array in b.ways:
			var k := walk[Floor.pos_index(plan, w[2])]
			if k >= 0 and (steps < 0 or k < steps):
				steps = k
		if steps >= 0:
			near.append([steps, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for e: Array in near:
		if not room_sees(plan, room, blocks[e[1]]):
			out.append(blocks[e[1]])
			if out.size() == 4:
				break
	return out

## A spot for the cabinet in block `b`, at most `most` cells' walk from the panel, the seed's pick; {} when none.
static func _cabinet(p: Api.Place, b: Block, walk: PackedInt32Array, most: int, from: int) -> Dictionary:
	var spots: Array[Dictionary] = []
	for r in b.rooms:
		for s in Lock._some(Lock.wall_spots(p.plan, r, CAB_HALF, FACE + CAB_DEEP + CAB_CLEAR, p.pieces, p.hides), PER_ROOM, p.rng):
			var steps := walk[Floor.pos_index(p.plan, s["cell"])]
			if steps >= 0 and steps <= most and _usable(p, s, from) and doors_clear(p.plan, r, box_of(s["at"], s["n"], CAB_WIDE, CAB_DEEP)):
				spots.append(s)
	return {} if spots.is_empty() else spots[int(floor(p.rng.next() * float(spots.size())))]

static func _records(p: Api.Place, panel: Dictionary, cab: Dictionary, four: Array, which: int) -> Array[Dictionary]:
	var cs := float(p.plan.cell_size)
	var corners: Array = four.map(func(b: Block) -> Array: return [b.x * cs, b.y * cs])
	var out: Array[Dictionary] = []
	out.append(_record(panel, &"up", [0.0, 0.0, 0.0], {"solid": false, "blocks": corners, "size": BLOCK * cs, "moved": [-1.0, -1.0, -1.0, -1.0]}))
	out.append(_record(cab, &"shut", [0, 0 if p.flares else 1, corners[which][0], corners[which][1]],
		{"solid": false, "size": BLOCK * cs, "lit": -1.0, "asked": -1.0, "by": "", "thunk": -1.0}))
	return out

static func _record(s: Dictionary, state: StringName, n: Array, k: Dictionary) -> Dictionary:
	var nv: Vector2 = s["n"]
	var at: Vector2 = (s["at"] as Vector2) + nv * FACE
	return {"x": at.x, "y": int(s["level"]) * Move.LEVEL_HEIGHT, "z": at.y, "level": s["level"], "yaw": atan2(nv.x, nv.y), "state": state,
		"n": n, "k": k}

static func _usable(p: Api.Place, s: Dictionary, from: int) -> bool:
	if p.lift_steps[Floor.pos_index(p.plan, s["cell"])] < from:
		return false
	for t: Dictionary in p.taken:
		if int(t["level"]) == int(s["level"]) and Vector2(float(t["x"]), float(t["z"])).distance_to(s["at"]) < NEAR_RECORD:
			return false
	return true

## Every block of the lattice, both storeys. The lattice is the bounding box of level 0's corridor (its outer ring is
## never pruned).
static func blocks_of(plan: Floor.FloorPlan, taken: Array) -> Array[Block]:
	var out: Array[Block] = []
	# The second layout (sim/annex_wings.gd) is no lattice: it says itself where its suites are.
	for k in range(0, plan.suites.size(), 3):
		var suite := Block.new()
		suite.level = plan.suites[k]
		suite.x = plan.suites[k + 1]
		suite.y = plan.suites[k + 2]
		out.append(suite)
	if not out.is_empty():
		return _filled(plan, out, taken)
	var x0 := plan.width
	var y0 := plan.height
	var x1 := -1
	var y1 := -1
	for y in plan.height:
		for x in plan.width:
			if Floor.cell_at(plan, 0, x, y) == Floor.CORRIDOR:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	var w := x1 - x0
	if w <= 0 or w != y1 - y0 or w % PITCH != 0:
		return out
	for level in 2:
		for r in w / PITCH:
			for c in w / PITCH:
				var b := Block.new()
				b.level = level
				b.x = x0 + PITCH * c + 1
				b.y = y0 + PITCH * r + 1
				out.append(b)
	return _filled(plan, out, taken)

## The blocks with their rooms, and whether a switch may cut each.
static func _filled(plan: Floor.FloorPlan, out: Array[Block], taken: Array) -> Array[Block]:
	for room in plan.rooms:
		for b in out:
			if b.has(room.level, room.x, room.y):
				b.rooms.append(room)
	for b in out:
		b.fits = _fits(plan, b, taken)
	return out

static func _fits(plan: Floor.FloorPlan, b: Block, taken: Array) -> bool:
	if b.rooms.is_empty():
		return false
	for r in b.rooms:
		if r.kind == &"lobby" or r.kind == &"atrium" or r.x + r.w > b.x + BLOCK or r.y + r.h > b.y + BLOCK:
			return false
	for y in range(b.y, b.y + BLOCK):
		for x in range(b.x, b.x + BLOCK):
			if (Floor.is_walkable(plan, b.level, x, y) and Floor.cell_at(plan, b.level, x, y) != Floor.ROOM) \
					or Floor.cell_at(plan, b.level, x, y) in [Floor.STAIR, Floor.ATRIUM_OPEN] or plan.landing.level == b.level and plan.landing.x == x and plan.landing.y == y:
				return false
	var cs := float(plan.cell_size)
	var box := Rect2(b.x * cs, b.y * cs, BLOCK * cs, BLOCK * cs).grow(0.3)
	for t: Dictionary in taken:
		if int(t["level"]) == b.level and box.has_point(Vector2(float(t["x"]), float(t["z"]))):
			return false
	# Closed all round: a wall or a doorway at every edge.
	b.ways = []
	for v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		for i in BLOCK:
			var c := Vector2i(b.x + i, b.y if v.y < 0 else b.y + BLOCK - 1) if v.x == 0 else Vector2i(b.x if v.x < 0 else b.x + BLOCK - 1, b.y + i)
			var e := Lock._edge(plan, b.level, c, v)
			if e == Walls.DOOR:
				b.ways.append([Vector2((c.x + 0.5 + v.x * 0.5) * cs, (c.y + 0.5 + v.y * 0.5) * cs), Vector2(-v.x, -v.y), Floor.Pos.make(b.level, c.x, c.y)])
			elif e != Walls.WALL and Floor.is_walkable(plan, b.level, c.x, c.y):
				return false
	return not b.ways.is_empty()

## Whether any doorway of a closed room sees any doorway of block `b` (nine points across each, on the wall line of the
## one and a hand inside the other). Every line in either passes one, at any height: a doorway is open from the floor up.
static func room_sees(plan: Floor.FloorPlan, room: Floor.Room, b: Block) -> bool:
	for d: Array in Lock._doorways(plan, room):
		var mid: Vector2 = (d[0] as Vector2) + (d[1] as Vector2) * 0.05
		var along := Vector2(-(d[1] as Vector2).y, (d[1] as Vector2).x)
		for w: Array in b.ways:
			var to: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * 0.1
			var side := Vector2(-(w[1] as Vector2).y, (w[1] as Vector2).x)
			for k in range(-4, 5):
				var e := mid + along * (k * 0.5 / 4.0)
				for j in range(-4, 5):
					var q := to + side * (j * 0.5 / 4.0)
					var y := b.level * Move.LEVEL_HEIGHT + 1.5
					if Sight.has_line_of_sight(plan, Sight.Point3.make(e.x, y, e.y, b.level), Sight.Point3.make(q.x, y, q.y, b.level)):
						return true
	return false

## The badge doors among the floor's dangers, as pairs of cell positions a walk cannot count on.
static func _shut_doors(plan: Floor.FloorPlan, taken: Array) -> Dictionary:
	var out := {}
	for t: Dictionary in taken:
		if StringName(t["kind"]) == &"badge_doors":
			var n: Array = t["n"]
			var a := Floor.pos_index(plan, Floor.Pos.make(int(t["level"]), int(n[0]), int(n[1])))
			var b := Floor.pos_index(plan, Floor.Pos.make(int(t["level"]), int(n[2]), int(n[3])))
			out[Vector2i(a, b)] = true
			out[Vector2i(b, a)] = true
	return out

## Steps on foot from `from` per cell, never through the doorways in `shut`.
static func walks_from(plan: Floor.FloorPlan, from: Floor.Pos, shut: Dictionary) -> PackedInt32Array:
	if shut.is_empty():
		return Floor.distances_from(plan, from)
	var adj := Floor.adjacency_of(plan)
	var dist := PackedInt32Array()
	dist.resize(plan.width * plan.height * 2)
	dist.fill(-1)
	var queue := PackedInt32Array([Floor.pos_index(plan, from)])
	dist[queue[0]] = 0
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for k in range(adj.start[u], adj.start[u + 1]):
			var v := adj.list[k]
			if dist[v] < 0 and not shut.has(Vector2i(u, v)):
				dist[v] = dist[u] + 1
				queue.append(v)
	return dist

## A box `wide` along the wall and `deep` out from its face, wall line to front: [x0, z0, x1, z1].
static func box_of(at: Vector2, n: Vector2, wide: float, deep: float) -> PackedFloat64Array:
	var along := Vector2(-n.y, n.x).abs()
	var a := at - along * wide * 0.5
	var b := at + along * wide * 0.5 + n * (FACE + deep)
	return PackedFloat64Array([minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y)])

## Whether a box leaves every doorway of room `r` as wide as it was.
static func doors_clear(plan: Floor.FloorPlan, r: Floor.Room, b: PackedFloat64Array) -> bool:
	for d: Array in Lock._doorways(plan, r):
		var mid: Vector2 = d[0]
		if Vector2(clampf(mid.x, b[0], b[2]), clampf(mid.y, b[1], b[3])).distance_to(mid) < 1.1:
			return false
	return true

# --- what F works -------------------------------------------------------------------------------------

static func is_cabinet(rec: Dictionary) -> bool:
	return CABINET_STATES.has(StringName(str(rec.get("state", ""))))

## The switch that is down (0 to 3), or -1.
static func down_of(rec: Dictionary) -> int:
	return DOWN.find(StringName(str(rec.get("state", ""))))

## The things that can be worked in this state, by number. `dead`: whether the cabinet's lamp is out.
static func open_things(rec: Dictionary, dead := true) -> Array[int]:
	var out: Array[int] = []
	match StringName(str(rec.get("state", ""))):
		&"shut":
			out = [DOOR if dead else TRY]
		&"opening":
			pass
		&"open":
			var taken := int((rec["n"] as Array)[0])
			if taken & 1 == 0:
				out.append(ENVELOPE)
			if taken & 2 == 0:
				out.append(GIFT)
		_:
			out = [SWITCH, SWITCH + 1, SWITCH + 2, SWITCH + 3]
	return out

static func thing_at(rec: Dictionary, i: int) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * (THINGS[i] as Vector3)

## The thing a player looking from `eye` would work, or -1: of those in reach and view, the nearest the middle of it,
## across above all (the first lock's rule).
static func aimed(rec: Dictionary, eye: Vector3, yaw: float, pitch: float, dead := true) -> int:
	var best := -1
	var best_off := INF
	for i in open_things(rec, dead):
		var at := thing_at(rec, i)
		var d := at - eye
		if (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (eye - at)).z < 0.05 or d.length() > REACH:
			continue
		var across := rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z))))
		var up := rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch))
		if across > VIEW_ACROSS or up > VIEW_UP:
			continue
		var off := Vector2(across, up / 3.0).length()
		if off < best_off:
			best = i
			best_off = off
	return best

## Whether the host takes an ask for thing `i` from this player: it is there to be worked, and they are up, before it, in
## reach (REACH_SLACK more than their screen asked) and about facing it, with no wall and no shut door between.
static func may_work(rec: Dictionary, i: int, w: Api.Who, k: Api.Tick) -> bool:
	if not (open_things(rec).has(i) or (i == TRY and open_things(rec).has(DOOR))):
		return false
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]):
		return false
	var at := thing_at(rec, i)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > REACH + REACH_SLACK or absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(75.0):
		return false
	return (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (Vector3(w.body.x, at.y, w.body.z) - at)).z > 0.0 and not Reach.refused(k, at, w.body)

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var cab := is_cabinet(rec)
	if not bool(rec["k"]["solid"]):
		var n := Vector2(sin(float(rec["yaw"])), cos(float(rec["yaw"])))
		var b := box_of(Vector2(float(rec["x"]), float(rec["z"])) - n * FACE, n, CAB_WIDE if cab else PANEL_WIDE, CAB_DEEP if cab else PANEL_DEEP)
		rec["k"]["solid"] = ask.solid(rec, 0, int(rec["level"]), b[0], b[1], b[2], b[3])
	if cab:
		_step_cabinet(rec, k, ask)
	else:
		_step_panel(rec, k, ask)

static func _at(rec: Dictionary) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))

static func _step_panel(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if down_of(rec) >= 0 and k.t >= float((rec["n"] as Array)[0]) - 1e-9:
		_up(rec, k, ask, "")
	for w in k.players:
		var i := w.press - SWITCH
		if i < 0 or i > 3 or not may_work(rec, w.press, w, k) or k.t - float(rec["k"]["moved"][i]) < REST - 1e-9:
			continue
		var was := down_of(rec)
		if was == i:
			_up(rec, k, ask, w.id)
		else:
			if was >= 0:
				ask.end_dark(rec)
				rec["k"]["moved"][was] = k.t
			_down(rec, i, k, ask, w.id)

static func _down(rec: Dictionary, i: int, k: Api.Tick, ask: Api.Asks, by: String) -> void:
	var corner: Array = rec["k"]["blocks"][i]
	var size := float(rec["k"]["size"])
	var until := k.t + Settings.f(k.tuning, S_DARK, DARK)
	ask.set_state(rec, DOWN[i])
	rec["n"] = [until, corner[0], corner[1]]
	rec["k"]["moved"][i] = k.t
	ask.dark(rec, int(rec["level"]), corner[0] + MARGIN, corner[1] + MARGIN, corner[0] + size - MARGIN, corner[1] + size - MARGIN, until, k.t + LEAD)
	_clack(rec, k, ask, by)

static func _up(rec: Dictionary, k: Api.Tick, ask: Api.Asks, by: String) -> void:
	rec["k"]["moved"][down_of(rec)] = k.t
	ask.end_dark(rec)
	ask.set_state(rec, &"up")
	rec["n"] = [0.0, 0.0, 0.0]
	_clack(rec, k, ask, by)

static func _clack(rec: Dictionary, k: Api.Tick, ask: Api.Asks, by: String) -> void:
	ask.noise(rec, _at(rec), Settings.f(k.tuning, S_CLACK, CLACK_LOUD), by)

static func _step_cabinet(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var n: Array = rec["n"]
	if StringName(rec["state"]) == &"opening" and k.t - float(rec["since"]) >= OPEN - 1e-9:
		ask.set_state(rec, &"open")
	# `lit`: since when its lights have been on without a break (the magnet takes hold GRACE after).
	var half := float(own["size"]) * 0.5
	var lit := k.lit(int(rec["level"]), float(n[2]) + half, float(n[3]) + half)
	if not lit:
		own["lit"] = -1.0
	elif float(own["lit"]) < 0.0:
		# On a fresh floor nothing was dark before: the magnet has held from the start.
		own["lit"] = k.t if own.has("dark") else k.t - GRACE
	if not lit:
		own["dark"] = true
	var free := not lit or k.t - float(own["lit"]) < GRACE - 1e-9
	if StringName(rec["state"]) == &"shut" and float(own["asked"]) >= 0.0:
		if free:
			_open(rec, ask)
		elif k.t - float(own["asked"]) > WAIT:
			own["asked"] = -1.0
			_thunk(rec, k, ask)
	for w in k.players:
		if w.press < DOOR or not may_work(rec, w.press, w, k):
			continue
		match w.press:
			DOOR, TRY:
				if free:
					_open(rec, ask)
				elif w.press == TRY:
					_thunk(rec, k, ask)
				elif float(own["asked"]) < 0.0:
					own["asked"] = k.t
			ENVELOPE:
				if ask.found(rec, w.id, Settings.f(k.tuning, S_PAY, PAY)):
					n[0] = int(n[0]) | 1
			GIFT:
				if (ask.flare(rec, w.id) if int(n[1]) == 0 else ask.carton(rec, w.id)):
					n[0] = int(n[0]) | 2

static func _open(rec: Dictionary, ask: Api.Asks) -> void:
	ask.set_state(rec, &"opening")
	ask.cue(rec, &"open", _at(rec))

static func _thunk(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if k.t - float(rec["k"]["thunk"]) >= THUNK - 1e-9:
		rec["k"]["thunk"] = k.t
		ask.cue(rec, &"held", _at(rec))

## The test channel's `dangerstate`: the panel into up or one of its switches down, the cabinet into any of its own.
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	if is_cabinet(rec):
		if CABINET_STATES.has(state):
			ask.set_state(rec, state)
		return
	var i := DOWN.find(state)
	if down_of(rec) >= 0 and down_of(rec) != i:
		if i < 0 and state == &"up":
			_up(rec, k, ask, "")
			return
		ask.end_dark(rec)
	if i >= 0 and down_of(rec) != i:
		_down(rec, i, k, ask, "")
