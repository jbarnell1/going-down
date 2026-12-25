# The standpipes (PZ3): three rusty water pipes in the Arboretum, each by a landmark of its own, and by a fourth an iron
# pump chest that is locked. Opened from the lowest note to the highest, the three valves let the chest's lock drop. A
# tap tested gives one soft note and a little water; which note is which pipe's has to be found out on the spot, by ear
# or by eye. Three people stand at three pipes and call it; alone it is walked. Not a danger: it rides on their base
# (sim/dangers.gd "extra", as PZ1's lock and PZ2's breakers).
#
# ONE RECORD a floor, the same for every player, from the floor's seed: the chest, at the foot of its wall's face, yaw
# facing out. States:
#   shut -> one -> two -> free (the lock has dropped) -> opening -> open; and shriek (a wrong valve) -> shut.
#   n = [three pipe codes (cell number * 4 + the corner it stands in, see pipe_at), the valves (one digit a pipe, base
#        VALVE, the first pipe the lowest digit: 0 shut, 1 low, 2 middle, 3 high and open, 4 a hand is turning it),
#        what was taken (1 the envelope, 2 the other thing), what the other thing is (0 a flare, 1 a carton)].
#   Which note is which pipe's is never on the wire until that pipe is tested (the cue) or opened (its digit).
#
# THE RULES (step). A player asks with the inventory request "lock" and a number of theirs (PIPE to GIFT below; the other
# locks' numbers again, on floors those never stand on). Taken in the run's player order, each from things as they are then:
#   F at a shut pipe tests its tap: one soft note (the cue low, middle or high; screens show the water with it) and a
#   noise by that player where they stand, of danger.standpipes.tap_loud, no more than a step on moss.
#   F kept down at it for HOLD seconds opens the valve. Let go, turned away or walked off before that: nothing.
#   The right valve (the lowest not open yet) stays open and whistles once.  Any other: all three shriek once, for SHRIEK
#   seconds, and shut, and all are jammed for danger.standpipes.jam seconds: a tap can still be tested, but no valve
#   turns. Then it begins again. Nothing else is lost and nobody is hurt. The jam is why nobody can keep the
#   Groundskeeper at one pipe by turning a wrong valve over and over.
#   F at the chest, locked or not, is a noise by that player where they stand, as far as a careful search's: the lock's
#   thunk, and the lid.
#   The envelope and what lies beside it pay as the breakers' do (sim/dangers/breakers.gd), through the same asks.
#
# WHAT IS HEARD. A whistle is one noise before the pipe's spout (OUT), as it opens, of danger.standpipes.whistle_loud: more than the garden
# is wide, so the Groundskeeper always hears it. A shriek is the same noise at each of the three. They go the way every
# noise goes (sim/dangers.gd "noise", sim/run.gd, sim/hearing.gd) and nothing here is told to it or asked of it: it tilts
# its head, comes to where the noise WAS, and leans to who is still there or sweeps and listens again. Two things follow
# from its own rule, not from here: while it comes to a whistle no quieter noise from further off turns it, and one from
# nearer does. They are the pipes' own noises, not a player's ("by" is empty; the player is the `cause`, for their own
# meter): it snatches at once whoever makes a noise in its reach, and the hand at one pipe is not standing at the others.
#
# WHERE (place): each pipe in a corner of a cell of a landmark's clearing, the chest against a big landmark's building on
# a side with no hide; never the landmark the Groundskeeper starts at if another fits, never the lift's. The clearings
# are moss and moss ways join them, so all of it can be reached creeping unheard. Of all the ways to choose them, only
# those whose walk alone (walk_of) is at most danger.standpipes.walk seconds; of the shorter half of these the seed takes one. The plan
# is only read. The pipes and the chest are solid, like furniture, and never on the line between two cells' middles.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Noises = preload("res://sim/noise.gd")
const Settings = preload("res://sim/settings.gd")
const Furniture = preload("res://sim/furniture.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const GardenSites = preload("res://sim/garden_sites.gd")
const Reach = preload("res://sim/dangers/reach.gd")

const S_WHISTLE := &"danger.standpipes.whistle_loud"
const S_TAP := &"danger.standpipes.tap_loud"
const S_PAY := &"danger.standpipes.pay"
const S_FROM := &"danger.standpipes.from"
const S_WALK := &"danger.standpipes.walk"
const S_JAM := &"danger.standpipes.jam"
const WHISTLE_LOUD := 90.0
const TAP_LOUD := 3.0
const PAY := 3.0
const FROM := 5
const WALK := 90.0
const JAM := 15.0
## Walking pace (m/s), for `walk`.
const PACE := 3.0

## F kept down this long opens a valve: longer than a tap's note, so who holds on to hear it out has not opened it. A hand
## off it (a lost packet) shorter than SLACK does not count.
const HOLD := 1.4
const SLACK := 0.2
## At most one note of a tap, one thunk of the lid, in this long.
const REST := 0.4
## The shriek and the spitting; the jam that begins with them is danger.standpipes.jam.
const SHRIEK := 1.6
## The lid swings this long; then what is inside can be taken.
const OPEN := 0.9

const STATES: Array[StringName] = [&"shut", &"one", &"two", &"free", &"opening", &"open", &"shriek"]
## States by how many valves are open.
const COUNT: Array[StringName] = [&"shut", &"one", &"two", &"free"]
const NOTES: Array[StringName] = [&"low", &"middle", &"high"]
const VALVE := 5
const TURNING := 4

## Sizes (metres). The chest: its back FACE off the wall line, its lid hinged at the back.
const FACE := 0.07
const WIDE := 0.80
const DEEP := 0.50
const BODY_TALL := 0.72
const TALL := 0.78
## A pipe: how far from the cell's middle on both axes, the side of its solid foot, its valve's height and its spout's.
const CORNER := 0.68
const FOOT := 0.30
const PIPE_TALL := 1.05
const VALVE_Y := 0.92
const SPOUT_Y := 0.62
## A whistle and a shriek are heard from this far out before the spout: open ground, where whoever comes to it can stand
## clear of the iron.
const OUT := 0.52

## What F works, by number: the three pipes, the lid (the lock off), the lid tried while it is locked, the envelope,
## the thing beside it.
const PIPE := 0
const LID := 3
const TRY := 4
const ENVELOPE := 5
const GIFT := 6
## Where the chest's are in its own frame (x to the right as a player faces it, y over the ground, z out of the wall).
const THINGS := {3: Vector3(0.0, 0.74, 0.44), 4: Vector3(0.0, 0.74, 0.44), 5: Vector3(-0.17, 0.55, 0.27), 6: Vector3(0.17, 0.57, 0.27)}
const REACH := 1.7
const VIEW_ACROSS := 26.0
const VIEW_UP := 65.0
const REACH_SLACK := 0.6

const NEAR_RECORD := 3.0
const ORDERS := [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]

func kind_name() -> StringName:
	return &"standpipes"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var g := Arboretum.garden_of(p.plan)
	if g == null or p.lift_steps.is_empty():
		return out
	var solids := Furniture.solids_of(p.plan)
	var pieces := GardenSites.pieces(p.plan)
	var from := Settings.i(p.tuning, S_FROM, FROM)
	# One spot for a pipe by every landmark that has one, and one for the chest by every big one; the seed's picks.
	var pipes: Array[Dictionary] = []
	var chests: Array[Dictionary] = []
	var keeper := Floor.pos_index(p.plan, p.plan.entity_start) if p.plan.entity_start != null else -1
	for l in g.landmarks:
		if l.id == 0:
			continue
		var its := l.cells().has(keeper)
		var a := _pick(pipe_spots(p, l, solids, pieces, from), p.rng)
		if not a.is_empty() and not its:
			a["mark"] = l.id
			pipes.append(a)
		var b := _pick(chest_spots(p, l, solids, pieces, from), p.rng)
		if not b.is_empty():
			b["mark"] = l.id
			# The shed row's one side without a hide is its own front: only when nothing else does.
			b["last"] = its or l.kind == &"sheds"
			chests.append(b)
	if pipes.size() < 3 or chests.is_empty():
		return out
	var home := Floor.pos_index(p.plan, p.plan.landing)
	var quiet := Arboretum._dist(PackedInt32Array([home]), quiet_ground(p.plan))
	pipes = pipes.filter(func(a: Dictionary) -> bool: return quiet[a["cell"]] >= 0)
	chests = chests.filter(func(c: Dictionary) -> bool: return quiet[c["cell"]] >= 0)
	var lift := ways_from(p.plan, home)
	for a in pipes:
		a["dist"] = ways_from(p.plan, a["cell"])
	var most := int(floor(Settings.f(p.tuning, S_WALK, WALK) * PACE / float(p.plan.cell_size) * CELL))
	var threes: Array = []
	for i in pipes.size():
		for j in range(i + 1, pipes.size()):
			for k in range(j + 1, pipes.size()):
				var three: Array[Dictionary] = [pipes[i], pipes[j], pipes[k]]
				threes.append([three, _tour(three, lift)])
	for last: bool in [false, true]:
		var fits: Array = []
		for c in chests:
			if bool(c["last"]) != last:
				continue
			for e: Array in threes:
				var three: Array[Dictionary] = e[0]
				if three[0]["mark"] == c["mark"] or three[1]["mark"] == c["mark"] or three[2]["mark"] == c["mark"]:
					continue
				for o: Array in ORDERS:
					var steps := _then(three, o, c["cell"], e[1])
					if steps >= 0 and steps <= most:
						fits.append([steps, fits.size(), three, o, c])
		if not fits.is_empty():
			fits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
			var f: Array = fits[int(floor(p.rng.next() * ceilf(fits.size() * 0.5)))]
			out.append(_record(p, f[2], f[3], f[4]))
			return out
	return out

static func _pick(list: Array[Dictionary], rng: Api.Rng) -> Dictionary:
	var at := rng.next()
	return {} if list.is_empty() else list[int(floor(at * float(list.size())))]

## `order`: which of the three is the low, the middle and the high one.
static func _record(p: Api.Place, three: Array[Dictionary], order: Array, c: Dictionary) -> Dictionary:
	var pitch: Array = [0, 0, 0]
	for r in 3:
		pitch[order[r]] = r + 1
	var nv: Vector2 = c["n"]
	var at: Vector2 = c["at"]
	return {"x": at.x, "y": 0.0, "z": at.y, "level": 0, "yaw": atan2(nv.x, nv.y), "state": &"shut",
		"n": [three[0]["code"], three[1]["code"], three[2]["code"], 0, 0, 0 if p.flares else 1],
		"k": {"solid": false, "wide": p.plan.width, "pitch": pitch, "hold": [null, null, null], "rung": [-1.0, -1.0, -1.0], "thunk": -1.0}}

## Ground a careful player walks unheard: moss, and the lift's own floor and apron, which there is no way round.
static func quiet_ground(plan: Floor.FloorPlan) -> PackedByteArray:
	var g := Arboretum.garden_of(plan)
	var ok := PackedByteArray()
	ok.resize(g.cells.size())
	for i in g.cells.size():
		if g.cells[i] == Noises.MOSS:
			ok[i] = 1
	for i in g.landmarks[0].cells():
		ok[i] = 1
	for i in ok.size():
		if in_pavilion(plan, i):
			ok[i] = 1 if i % plan.width == plan.landing.x else 0
	return ok

## Whether a cell is inside the lift's pavilion. The way out of it is straight ahead: its side cells lead nowhere.
static func in_pavilion(plan: Floor.FloorPlan, c: int) -> bool:
	return Floor.cell_at(plan, 0, c % plan.width, c / plan.width) in [Floor.ROOM, Floor.LANDING]

## A step to the next cell, and one corner to corner, in the walk's own measure.
const CELL := 10
const ACROSS := 14

## The shortest walk over the open ground from cell `from` to every cell, corners cut only where nothing can stand in
## them (never in litter, nor in a landmark's clearing). -1: no way.
static func ways_from(plan: Floor.FloorPlan, from: int) -> PackedInt32Array:
	var g := Arboretum.garden_of(plan)
	var w := plan.width
	var bare := bare_corners(plan)
	var ok := PackedByteArray()
	ok.resize(g.cells.size())
	for c in ok.size():
		ok[c] = 1 if g.cells[c] != Noises.NONE and (c % w == plan.landing.x or not in_pavilion(plan, c)) else 0
	var out := PackedInt32Array()
	out.resize(g.cells.size())
	out.fill(-1)
	out[from] = 0
	# Cells by how far they are; one step is at most ACROSS on.
	var at: Array = [[from]]
	var d := 0
	while d < at.size():
		for c: int in at[d]:
			if out[c] != d:
				continue
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var to := c + dy * w + dx
					if ok[to] == 0 or out[to] >= 0 and out[to] <= d:
						continue
					var far := d + CELL
					if dx != 0 and dy != 0:
						if bare[c] + bare[to] + bare[c + dx] + bare[c + dy * w] < 4:
							continue
						far = d + ACROSS
					if out[to] < 0 or far < out[to]:
						out[to] = far
						while at.size() <= far:
							at.append([])
						at[far].append(to)
		d += 1
	return out

## 1 where a cell can be counted on to be open in its corners: no trunk, lamp, landmark's piece or pipe is ever there.
static func bare_corners(plan: Floor.FloorPlan) -> PackedByteArray:
	var g := Arboretum.garden_of(plan)
	var out := PackedByteArray()
	out.resize(g.cells.size())
	for c in out.size():
		out[c] = 1 if g.cells[c] in [Noises.MOSS, Noises.GRAVEL] and not in_pavilion(plan, c) else 0
	for l in g.landmarks:
		if l.id != 0:
			for c in l.cells():
				out[c] = 0
	return out

## The walk alone, in the measure of ways_from, of someone who knows nothing: from the lift to the nearest pipe, the nearest
## untried and the last, testing each, then back to the low, the middle and the high one, then to the chest. -1: no way.
static func _alone(three: Array[Dictionary], order: Array, chest: int, lift: PackedInt32Array) -> int:
	return _then(three, order, chest, _tour(three, lift))

## Its first half, whichever pipe is which: [how far, the last pipe tried].
static func _tour(three: Array[Dictionary], lift: PackedInt32Array) -> Array:
	var steps := 0
	var from := lift
	var left := [0, 1, 2]
	var near := 0
	while not left.is_empty():
		near = left[0]
		for i: int in left:
			if from[three[i]["cell"]] < from[three[near]["cell"]]:
				near = i
		if from[three[near]["cell"]] < 0:
			return [-1, near]
		steps += from[three[near]["cell"]]
		left.erase(near)
		from = three[near]["dist"]
	return [steps, near]

static func _then(three: Array[Dictionary], order: Array, chest: int, tour: Array) -> int:
	var home := (three[order[2]]["dist"] as PackedInt32Array)[chest]
	if int(tour[0]) < 0 or home < 0:
		return -1
	return int(tour[0]) + (three[tour[1]]["dist"] as PackedInt32Array)[three[order[0]]["cell"]] \
		+ (three[order[0]]["dist"] as PackedInt32Array)[three[order[1]]["cell"]] + (three[order[1]]["dist"] as PackedInt32Array)[three[order[2]]["cell"]] + home

## The same for a record as it stands, in seconds at walking pace (-1: none). `quiet`: on the moss alone.
static func walk_of(plan: Floor.FloorPlan, rec: Dictionary, quiet := false) -> float:
	var ok := quiet_ground(plan)
	var from := func(c: int) -> PackedInt32Array: return Arboretum._dist(PackedInt32Array([c]), ok) if quiet else ways_from(plan, c)
	var three: Array[Dictionary] = []
	for i in 3:
		var cell := int((rec["n"] as Array)[i]) / 4
		three.append({"cell": cell, "dist": from.call(cell)})
	var order: Array = [0, 0, 0]
	for i in 3:
		order[int(rec["k"]["pitch"][i]) - 1] = i
	var steps := _alone(three, order, front_cell(plan, rec), from.call(Floor.pos_index(plan, plan.landing)))
	return -1.0 if steps < 0 else steps * float(plan.cell_size) / PACE / (1.0 if quiet else float(CELL))

## The cell a player at the chest stands in.
static func front_cell(plan: Floor.FloorPlan, rec: Dictionary) -> int:
	var s := float(plan.cell_size)
	return int(floor((float(rec["z"]) + cos(float(rec["yaw"])) * 0.9) / s)) * plan.width + int(floor((float(rec["x"]) + sin(float(rec["yaw"])) * 0.9) / s))

## Every corner of landmark `l`'s clearing a pipe fits in: {cell, code}.
static func pipe_spots(p: Api.Place, l: Arboretum.Landmark, solids: Move.Solids, pieces: Array, from: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cell in l.cells():
		if p.lift_steps[cell] < from or _searched_from(p.plan, pieces, cell):
			continue
		for corner in 4:
			var at := pipe_at(cell * 4 + corner, p.plan.width)
			if Move.clear_at(p.plan, solids, 0, at.x, at.z, FOOT * 0.5 + 0.1) and p.clear(0, at.x, at.z, FOOT * 0.5) \
					and _off(p, Vector2(at.x, at.z), Vector2(FOOT, FOOT) * 0.5, pieces):
				out.append({"cell": cell, "code": cell * 4 + corner})
	return out

## Every side of landmark `l`'s building the chest fits against: {cell, at (its back's middle on the wall's face), n}.
static func chest_spots(p: Api.Place, l: Arboretum.Landmark, solids: Move.Solids, pieces: Array, from: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if l.building < 0:
		return out
	var w := p.plan.width
	for d: Vector2i in Arboretum.DIRS:
		var cell := l.building + d.y * w + d.x
		if p.lift_steps[cell] < from or _searched_from(p.plan, pieces, cell):
			continue
		var n := Vector2(d)
		var face := Vector2(l.building % w + 0.5, l.building / w + 0.5) * float(p.plan.cell_size) + n * (1.0 + FACE)
		var mid := face + n * DEEP * 0.5
		var half := (Vector2(-n.y, n.x).abs() * WIDE + n.abs() * DEEP) * 0.5
		if Move.box_clearance(solids, 0, mid.x, mid.y) >= half.length() + 0.1 and p.clear(0, mid.x, mid.y, 0.45) and _off(p, mid, half, pieces):
			out.append({"cell": cell, "at": face, "n": n})
	return out

## Whether a thing that is searched is searched from the middle of this cell: its prompt keeps the cell to itself.
static func _searched_from(plan: Floor.FloorPlan, pieces: Array, cell: int) -> bool:
	var s := float(plan.cell_size)
	for q: Furniture.Piece in pieces:
		if int(floor(q.y / 100.0 / s)) * plan.width + int(floor(q.x / 100.0 / s)) == cell:
			return true
	return false

## Whether a box round `at` keeps off the floor's dangers and the things that are searched.
static func _off(p: Api.Place, at: Vector2, half: Vector2, pieces: Array) -> bool:
	for t: Dictionary in p.taken:
		if int(t["level"]) == 0 and Vector2(float(t["x"]), float(t["z"])).distance_to(at) < NEAR_RECORD:
			return false
	for q: Furniture.Piece in pieces:
		var turned: bool = q.facing in [&"e", &"w"]
		var h := Vector2(q.d if turned else q.w, q.w if turned else q.d) / 200.0 + half + Vector2.ONE * 0.1
		if absf(q.x / 100.0 - at.x) < h.x and absf(q.y / 100.0 - at.y) < h.y:
			return false
	return true

# --- the pipes on the wire ----------------------------------------------------------------------------

## Where the pipe with this code stands, on the ground. The Arboretum's width when none is given.
static func pipe_at(code: int, width := Arboretum.W) -> Vector3:
	var cell := code / 4
	var c := corner_of(code)
	return Vector3((cell % width) * 2.0 + 1.0 + c.x * CORNER, 0.0, (cell / width) * 2.0 + 1.0 + c.y * CORNER)

## The corner it stands in, as signs: x, z.
static func corner_of(code: int) -> Vector2:
	return Vector2(1.0 if code % 4 in [1, 2] else -1.0, 1.0 if code % 4 >= 2 else -1.0)

## The way it faces: out of its corner, to the middle of its cell.
static func pipe_yaw(code: int) -> float:
	var c := corner_of(code)
	return atan2(-c.x, -c.y)

## The digit of pipe `i` (see n above).
static func valve(rec: Dictionary, i: int) -> int:
	return int((rec["n"] as Array)[3]) / [1, VALVE, VALVE * VALVE][i] % VALVE

static func _set_valve(rec: Dictionary, i: int, v: int) -> void:
	rec["n"][3] = int(rec["n"][3]) + (v - valve(rec, i)) * [1, VALVE, VALVE * VALVE][i]

## How many valves are open.
static func opened(rec: Dictionary) -> int:
	var c := 0
	for i in 3:
		if valve(rec, i) in [1, 2, 3]:
			c += 1
	return c

# --- what F works -------------------------------------------------------------------------------------

## The things that can be worked in this state, by number.
static func open_things(rec: Dictionary) -> Array[int]:
	var out: Array[int] = []
	match StringName(str(rec.get("state", ""))):
		&"shut", &"one", &"two", &"shriek":
			for i in 3:
				if valve(rec, i) in [0, TURNING]:
					out.append(PIPE + i)
			out.append(TRY)
		&"free":
			out.append(LID)
		&"open":
			var taken := int((rec["n"] as Array)[4])
			if taken & 1 == 0:
				out.append(ENVELOPE)
			if taken & 2 == 0:
				out.append(GIFT)
	return out

static func thing_at(rec: Dictionary, i: int) -> Vector3:
	if i < LID:
		var code := int((rec["n"] as Array)[i])
		return pipe_at(code) + Vector3(sin(pipe_yaw(code)) * 0.1, float(rec["y"]) + VALVE_Y, cos(pipe_yaw(code)) * 0.1)
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * (THINGS[i] as Vector3)

## Whether `from` is on the side of thing `i` it is worked from: a pipe from all round, the chest from its front.
static func _before(rec: Dictionary, i: int, at: Vector3, from: Vector3) -> bool:
	return i < LID or (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (from - at)).z > 0.0

## The thing a player looking from `eye` would work, or -1: of those in reach and view, the nearest the middle of it,
## across above all (the first lock's rule).
static func aimed(rec: Dictionary, eye: Vector3, yaw: float, pitch: float) -> int:
	var best := -1
	var best_off := INF
	for i in open_things(rec):
		var at := thing_at(rec, i)
		var d := at - eye
		if d.length() > REACH or not _before(rec, i, at, eye):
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
## reach (REACH_SLACK more than their screen asked) and about facing it, with no wall between.
static func may_work(rec: Dictionary, i: int, w: Api.Who, k: Api.Tick) -> bool:
	var there := open_things(rec)
	if not (there.has(i) or (i == TRY and there.has(LID))):
		return false
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]):
		return false
	var at := thing_at(rec, i)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > REACH + REACH_SLACK or absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(75.0):
		return false
	return _before(rec, i, at, Vector3(w.body.x, at.y, w.body.z)) and not Reach.refused(k, at, w.body)

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	if not bool(own["solid"]):
		own["solid"] = _solids(rec, ask)
	var state := StringName(rec["state"])
	var age := k.t - float(rec["since"])
	if state == &"opening" and age >= OPEN - 1e-9:
		ask.set_state(rec, &"open")
	elif state == &"shriek" and age >= maxf(SHRIEK, Settings.f(k.tuning, S_JAM, JAM)) - 1e-9:
		ask.set_state(rec, &"shut")
	for w in k.players:
		if w.press >= 0:
			# A key pressed again was let go before: quick taps never add up to a hand kept there.
			for i in 3:
				if own["hold"][i] != null and str(own["hold"][i][0]) == w.id:
					_let_go(rec, i)
		if w.press >= PIPE and w.press <= GIFT and may_work(rec, w.press, w, k):
			_work(rec, w, k, ask)
		for i in 3:
			if own["hold"][i] != null and str(own["hold"][i][0]) == w.id:
				_hold(rec, i, w, k, ask)
	# Someone who has left the game lets go.
	for i in 3:
		if own["hold"][i] != null and k.who(str(own["hold"][i][0])) == null:
			_let_go(rec, i)

static func _solids(rec: Dictionary, ask: Api.Asks) -> bool:
	var level := int(rec["level"])
	for i in 3:
		var at := pipe_at(int(rec["n"][i]))
		if not ask.solid(rec, i, level, at.x - FOOT * 0.5, at.z - FOOT * 0.5, at.x + FOOT * 0.5, at.z + FOOT * 0.5):
			return false
	var b := chest_box(rec)
	return ask.solid(rec, 3, level, b.position.x, b.position.y, b.end.x, b.end.y)

## The chest's foot on the ground (x and z).
static func chest_box(rec: Dictionary) -> Rect2:
	var n := Vector2(roundf(sin(float(rec["yaw"]))), roundf(cos(float(rec["yaw"]))))
	var half := Vector2(-n.y, n.x).abs() * WIDE * 0.5
	var at := Vector2(float(rec["x"]), float(rec["z"]))
	return Rect2(at - half, Vector2.ZERO).expand(at + half + n * DEEP).abs()

static func _at(rec: Dictionary) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))

static func _pipe_body(rec: Dictionary, i: int) -> Move.Body:
	var at := pipe_at(int(rec["n"][i]))
	return Move.Body.make(at.x, at.z, int(rec["level"]), float(rec["y"]))

## Where pipe `i`'s whistle and shriek are heard from.
static func spout_body(rec: Dictionary, i: int) -> Move.Body:
	var code := int(rec["n"][i])
	var at := pipe_at(code) + Vector3(sin(pipe_yaw(code)), 0.0, cos(pipe_yaw(code))) * OUT
	return Move.Body.make(at.x, at.z, int(rec["level"]), float(rec["y"]))

static func _work(rec: Dictionary, w: Api.Who, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var n: Array = rec["n"]
	match w.press:
		LID, TRY:
			if StringName(rec["state"]) == &"free":
				ask.set_state(rec, &"opening")
				ask.cue(rec, &"open", _at(rec))
				ask.noise(rec, w.body, Noises.search_radius(false, k.tuning), w.id)
			elif k.t - float(own["thunk"]) >= REST - 1e-9:
				own["thunk"] = k.t
				ask.cue(rec, &"held", _at(rec))
				ask.noise(rec, w.body, Noises.search_radius(false, k.tuning), w.id)
		ENVELOPE:
			if ask.found(rec, w.id, Settings.f(k.tuning, S_PAY, PAY)):
				n[4] = int(n[4]) | 1
		GIFT:
			if (ask.flare(rec, w.id) if int(n[5]) == 0 else ask.carton(rec, w.id)):
				n[4] = int(n[4]) | 2
		_:
			var i := w.press - PIPE
			if k.t - float(own["rung"][i]) >= REST - 1e-9:
				own["rung"][i] = k.t
				ask.cue(rec, NOTES[int(own["pitch"][i]) - 1], _pipe_body(rec, i))
				ask.noise(rec, w.body, Settings.f(k.tuning, S_TAP, TAP_LOUD), w.id)
			if own["hold"][i] == null:
				# [who, since when, when their hand was last on it]
				own["hold"][i] = [w.id, k.t, k.t]
				_set_valve(rec, i, TURNING)

## The hand on valve `i`: kept there long enough it opens; off it, turned away or gone, it does not. Jammed, it does not
## turn, and a hand still there when it frees begins then.
static func _hold(rec: Dictionary, i: int, w: Api.Who, k: Api.Tick, ask: Api.Asks) -> void:
	var h: Array = rec["k"]["hold"][i]
	if w.use:
		h[2] = k.t
	if not may_work(rec, PIPE + i, w, k) or k.t - float(h[2]) > SLACK + 1e-9:
		_let_go(rec, i)
	elif StringName(rec["state"]) == &"shriek":
		h[1] = k.t
	elif w.use and k.t - float(h[1]) >= HOLD - 1e-9:
		_let_go(rec, i)
		_turn(rec, i, w.id, k, ask)

static func _let_go(rec: Dictionary, i: int) -> void:
	rec["k"]["hold"][i] = null
	if valve(rec, i) == TURNING:
		_set_valve(rec, i, 0)

## Valve `i` is opened by `by`: the next one up, or not.
static func _turn(rec: Dictionary, i: int, by: String, k: Api.Tick, ask: Api.Asks) -> void:
	var pitch := int(rec["k"]["pitch"][i])
	var loud := Settings.f(k.tuning, S_WHISTLE, WHISTLE_LOUD)
	var have := opened(rec)
	if pitch == have + 1:
		_set_valve(rec, i, pitch)
		ask.set_state(rec, COUNT[pitch])
		ask.cue(rec, StringName("whistle_" + NOTES[pitch - 1]), _pipe_body(rec, i))
		ask.noise(rec, spout_body(rec, i), loud, "", by)
		if pitch == 3:
			ask.cue(rec, &"drop", _at(rec))
		return
	rec["n"][3] = 0
	rec["k"]["hold"] = [null, null, null]
	ask.set_state(rec, &"shriek")
	for j in 3:
		ask.cue(rec, &"shriek", _pipe_body(rec, j))
		ask.noise(rec, spout_body(rec, j), loud, "", by)

## The test channel's `dangerstate`: any state, its valves with it.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	if not STATES.has(state):
		return
	rec["k"]["hold"] = [null, null, null]
	rec["n"][3] = 0
	var have := 3 if state in [&"opening", &"open"] else maxi(0, COUNT.find(state))
	for i in 3:
		var pitch := int(rec["k"]["pitch"][i])
		if pitch <= have:
			_set_valve(rec, i, pitch)
	ask.set_state(rec, state)
