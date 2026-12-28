# The ring test (RT1): the Arboretum's required job (sim/assignment.gd). Not a danger: it rides on their base (sim/dangers.gd "extra",
# "every": on every Arboretum of a run with jobs, off otherwise).
#
# THE JOB. Three trunks in the wood carry a numbered tag, with a hammer on a chain and a gauge beside it. One of the three is hollow. Struck,
# a trunk rings, and the return comes DELAY seconds later: the gauge's needle swings and the pointer it drags along stays where it got to, for
# good. The Company's tag is to be hung on the hollow one. On a sound one it does not hold: it drops, with a rattle, and nothing else
# is lost by it.
#
# RECORDS: the three trunks, from the floor's seed, the same for every player. They are trunks the garden has anyway (sim/arboretum.gd
# props), so nothing solid is added. x, z: the trunk's middle; yaw: the way its plate faces, to the middle of its cell.
#   quiet   not struck.
#   struck  struck since then: the return is on its way.
#   read    it came: the pointer stands at n[SWING].
#   hung    the hollow one, with the tag on it: the job is done, whatever becomes of anybody.
#   n = [NUMBER: 1 to 3, SWING: how far the needle swung, in 100 of its scale, NONE until it has].
#   Which one is hollow is on no wire before its needle has swung.
#
# F asks with the inventory request "lock" and a number, FIRST + NUMBER - 1. It is held: STRIKE seconds at a quiet trunk, HANG at a read one.
#
# THE NOISES go the way every noise goes (sim/dangers.gd "noise"): a strike is one of the player's own, where they stand, and so is a tag's fall.
# The Groundskeeper hears them by his rule and is told nothing else. The return is for the crew alone, as the standpipes' knock is.
extends "res://sim/dangers/kind.gd"

@warning_ignore_start("integer_division")

const Arboretum = preload("res://sim/arboretum.gd")
const Blazes = preload("res://sim/blazes.gd")
const Floor = preload("res://sim/floor.gd")
const GardenCones = preload("res://sim/garden_cones.gd")
const Move = preload("res://sim/move.gd")
const Noises = preload("res://sim/noise.gd")
const Settings = preload("res://sim/settings.gd")
const Sight = preload("res://sim/sight.gd")
const Reach = preload("res://sim/dangers/reach.gd")
const Pipes = preload("res://sim/dangers/standpipes.gd")

const KIND := "trunk_tags"
const S_LOUD := &"danger.trunk_tags.loud"
const S_DELAY := &"danger.trunk_tags.delay"
const S_STRIKE := &"danger.trunk_tags.strike"
const S_HANG := &"danger.trunk_tags.hang"
const S_DROP := &"danger.trunk_tags.drop"
const LOUD := 40.0
const DELAY := 6.0
const STRIKE := 1.0
const HANG := 1.5
const DROP := 14.0

const STATES: Array[StringName] = [&"quiet", &"struck", &"read", &"hung"]
const TAGS := 3
## None of the standpipes' (0 to 6).
const FIRST := 8

const NUMBER := 0
const SWING := 1
const NONE := -1
## The marked part of the scale begins here (in 100). A sound trunk stays under SOUND's end, the hollow one comes over HOLLOW's beginning.
const MARKED := 62
const SOUND := Vector2i(16, 40)
const HOLLOW := Vector2i(80, 94)

## The plate, the gauge under it and the hammer on its chain, from the record (z out of the trunk).
const PLATE := Vector3(0.0, 1.62, 0.15)
const GAUGE := Vector3(0.0, 1.30, 0.17)
const HOOK := Vector3(0.0, 1.06, 0.16)
const REACH := 1.75
const REACH_SLACK := 0.6
const VIEW_ACROSS := 32.0
const VIEW_UP := 60.0
## A hand off F no longer than this is still on it.
const OFF := 0.2
## A tag that dropped is tried again no sooner (s).
const REST := 1.0

## Placement. On foot from the lift (cells): the first at least, and the whole way by all three.
const DEEP := 17
const TOUR := Vector2i(40, 62)
const NEARER := 13
const WIDER := Vector2i(34, 70)
## From one to the next, on foot (cells) and straight across (m).
const LEG := 9
const APART := 15.0
## From what stands on the floor to a tagged trunk (m), and from where he starts.
const FROM_PIPE := 6.0
const FROM_RECORD := 5.0
const FROM_CONE := 2.2
const FROM_START := 14.0
## A hide's front, on foot (cells): never at its mouth, never out of reach.
const HIDE := Vector2i(2, 11)
const FROM_HIDE := 4.2
## The ways out of his lean from there: open cells this far off straight (m), within so many cells on foot, at least so many, and on two sides.
const OUT := 4.4
const OUT_STEPS := 4
const OUT_LEAST := 5
## Cells its bands are seen from, at least.
const OPEN := 10
const OPEN_FROM := 9.0
const LOOKED_AT := 26
const TRIES := 20
## The trunk nearest the lift is the hollow one on one floor in so many; the others are as often as each other.
const FIRST_HOLLOW := 8

func kind_name() -> StringName:
	return &"trunk_tags"

func states() -> Array[StringName]:
	return STATES

# --- placement ---------------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Arboretum.garden_of(p.plan) == null or p.lift_steps.is_empty():
		return out
	var wood := Blazes.Wood.new(p.plan, p.taken)
	var three := _three(p, wood, DEEP, TOUR, true)
	# Where there are none such: with marks closer together; and then somewhat nearer, or somewhat farther.
	if three.is_empty():
		three = _three(p, wood, DEEP, TOUR, false)
	if three.is_empty():
		three = _three(p, wood, NEARER, WIDER, false)
	if three.is_empty():
		return out
	var hollow := hollow_of(p.rng.int_in(0, 2 * FIRST_HOLLOW - 1))
	for i in TAGS:
		var at: Vector2 = wood.trunks[int(three[i]["trunk"])]
		var face := (wood.mid(int(three[i]["cell"])) - at).normalized()
		var span := HOLLOW if i == hollow else SOUND
		out.append({"x": snappedf(at.x, 0.01), "y": 0.0, "z": snappedf(at.y, 0.01), "level": 0, "yaw": snappedf(atan2(face.x, face.y), 0.001),
			"state": &"quiet", "n": [i + 1, NONE], "k": {"swing": p.rng.int_in(span.x, span.y), "hollow": i == hollow, "hold": [], "tried": -100.0}})
	return out

## Which is hollow (0 the first) for a number drawn from 2 * FIRST_HOLLOW. MP1c: seldom the first, or the job is over at one
## strike; but not never, or nobody would strike it.
static func hollow_of(drawn: int) -> int:
	return 0 if drawn < 2 else 1 + drawn % (TAGS - 1)

## The three trunks in order ({trunk, cell, at}), or []. The first is the nearest to the lift.
static func _three(p: Api.Place, wood: Blazes.Wood, deep: int, tour: Vector2i, apart_only: bool) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	var all := sites(p, wood, p.rng, LOOKED_AT, deep)
	var lift := {"cell": wood.g.door_out, "trunk": -1}
	var steps := {}
	var ways := {}
	# How far on foot, and whether the way can be marked.
	var far := func(a: Dictionary, b: Dictionary) -> int:
		if not steps.has(a["cell"]):
			steps[a["cell"]] = Floor.distances_from(p.plan, Floor.Pos.make(0, int(a["cell"]) % p.plan.width, int(a["cell"]) / p.plan.width))
		return (steps[a["cell"]] as PackedInt32Array)[int(b["cell"])]
	var marked := func(a: Dictionary, b: Dictionary) -> bool:
		var key := Vector2i(a["cell"], b["cell"])
		if not ways.has(key):
			ways[key] = Blazes.can_mark(wood, a["cell"], a["trunk"], b["trunk"], apart_only)
		return ways[key]
	var tried := 0
	for a in all:
		var first := p.lift_steps[int(a["cell"])]
		for b in all:
			if (a["at"] as Vector2).distance_to(b["at"]) < APART or p.lift_steps[int(b["cell"])] < first:
				continue
			var ab: int = far.call(a, b)
			if ab < LEG or first + ab + LEG > tour.y or not marked.call(lift, a) or not marked.call(a, b):
				continue
			for c in all:
				if (a["at"] as Vector2).distance_to(c["at"]) < APART or (b["at"] as Vector2).distance_to(c["at"]) < APART or p.lift_steps[int(c["cell"])] < first:
					continue
				var bc: int = far.call(b, c)
				if bc < LEG or first + ab + bc > tour.y or first + ab + bc < tour.x or not marked.call(b, c):
					continue
				if not Blazes.marks(p.plan, p.taken, [a["at"], b["at"], c["at"]], wood).is_empty():
					return [a, b, c]
				tried += 1
				if tried >= TRIES:
					return none
	return none

## Trunks a tag can hang on: {trunk, cell, at}. `most` of them in the order `rng` gives, or every one.
static func sites(p: Api.Place, wood: Blazes.Wood, rng: Api.Rng = null, most := 1 << 30, deep := DEEP) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := p.plan
	var g := wood.g
	var w := plan.width
	var off_limits := {}
	for l in g.landmarks:
		for y in range(l.y - 2, l.y + l.h + 2):
			for x in range(l.x - 2, l.x + l.w + 2):
				off_limits[y * w + x] = true
	for d in g.dead:
		off_limits[d.cell] = true
	for c in g.cells.size():
		if g.cells[c] == Noises.TWIG:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					off_limits[c + dy * w + dx] = true
	var keep: Array = []   # [where, how far off]
	for r: Dictionary in p.taken:
		if str(r["kind"]) == "standpipes":
			for i in 3:
				var at := Pipes.pipe_at(int((r["n"] as Array)[i]), w)
				keep.append([Vector2(at.x, at.z), FROM_PIPE])
		keep.append([Vector2(float(r["x"]), float(r["z"])), FROM_RECORD])
	for c in GardenCones.placements(plan):
		keep.append([Vector2(c.x, c.z), FROM_CONE])
	for h: Variant in p.hides:
		keep.append([Vector2(h.front.x, h.front.y) / 100.0, FROM_HIDE])
	if plan.entity_start != null:
		keep.append([wood.mid(plan.entity_start.y * w + plan.entity_start.x), FROM_START])
	var hides := PackedInt32Array()
	for h: Variant in p.hides:
		hides.append((h.front.y / Arboretum.CM) * w + h.front.x / Arboretum.CM)
	var ground := PackedByteArray()
	for c in g.cells:
		ground.append(0 if c == Noises.NONE else 1)
	var to_hide := Arboretum._dist(hides, ground)
	var cells: Array = wood.in_cell.keys()
	cells.sort()
	if rng != null:
		for i in range(cells.size() - 1, 0, -1):
			var j := rng.int_in(0, i)
			var tmp: int = cells[i]
			cells[i] = cells[j]
			cells[j] = tmp
	for cell: int in cells:
		if out.size() >= most:
			break
		var mid := wood.mid(cell)
		if off_limits.has(cell) or g.cells[cell] != Noises.LITTER or p.lift_steps[cell] < deep or to_hide[cell] < HIDE.x or to_hide[cell] > HIDE.y \
				or _in_lift_sight(plan, g, mid):
			continue
		var best := -1
		var seen_best := OPEN - 1
		for i: int in wood.in_cell[cell]:
			# From the trunk itself, not from the middle of its cell: it may stand a metre and more off that.
			var at := wood.trunks[i]
			if not bool(wood.plain[i]) or keep.any(func(k: Array) -> bool: return at.distance_to(k[0]) < float(k[1])) or not _ways_out(plan, cell, at):
				continue
			var from := _seen_from(wood, i)
			if from > seen_best:
				seen_best = from
				best = i
		if best >= 0:
			out.append({"trunk": best, "cell": cell, "at": wood.trunks[best]})
	return out

## Whether whoever stands in the lift's doorway or on its apron sees this place.
static func _in_lift_sight(plan: Floor.FloorPlan, g: Arboretum.Garden, mid: Vector2) -> bool:
	for c: int in [Floor.pos_index(plan, plan.landing), g.door_out]:
		if Sight.has_line_of_sight(plan, _eye(Vector2(c % plan.width + 0.5, c / plan.width + 0.5) * float(plan.cell_size)), _eye(mid)):
			return true
	return false

static func _eye(at: Vector2) -> Sight.Point3:
	return Sight.Point3.make(at.x, 1.6, at.y, 0)

## From how many open cells within OPEN_FROM trunk `i` is seen whole.
static func _seen_from(wood: Blazes.Wood, i: int) -> int:
	var at := wood.trunks[i]
	var w := wood.plan.width
	var home := wood.cell_of(at)
	var r := ceili(OPEN_FROM / wood.plan.cell_size)
	var out := 0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := home % w + dx
			var y := home / w + dy
			if x < 0 or y < 0 or x >= w or y >= wood.plan.height or wood.cost[y * w + x] == 0:
				continue
			var from := wood.mid(y * w + x)
			if from.distance_to(at) <= OPEN_FROM and wood.seen(from, i):
				out += 1
	return out

## Whether whoever struck here can be out of his lean in time: open ground OUT metres off, few steps away, on two sides.
static func _ways_out(plan: Floor.FloorPlan, cell: int, at: Vector2) -> bool:
	var g := Arboretum.garden_of(plan)
	var w := plan.width
	var steps := {cell: 0}
	var queue := [cell]
	var ends: Array[Vector2] = []
	while not queue.is_empty():
		var c: int = queue.pop_front()
		var off := Vector2(c % w + 0.5, c / w + 0.5) * float(plan.cell_size) - at
		if off.length() >= OUT:
			ends.append(off.normalized())
		if int(steps[c]) == OUT_STEPS:
			continue
		for d: int in [-w, -1, w, 1]:
			if g.cells[c + d] != Noises.NONE and not steps.has(c + d):
				steps[c + d] = int(steps[c]) + 1
				queue.append(c + d)
	return ends.size() >= OUT_LEAST and ends.all(func(a: Vector2) -> bool: return ends.any(func(b: Vector2) -> bool: return a.dot(b) < 0.1))

# --- reading a record --------------------------------------------------------------------------------------------

## The three of a floor's records by number, or [].
static func parts_of(records: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in records:
		if str(r.get("kind", "")) == KIND:
			out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["n"][NUMBER]) < int(b["n"][NUMBER]))
	if out.size() != TAGS:
		out.clear()
	return out

static func done_of(parts: Array) -> bool:
	return parts.any(func(r: Dictionary) -> bool: return str(r["state"]) == "hung")

static func struck_of(parts: Array) -> int:
	return parts.filter(func(r: Dictionary) -> bool: return str(r["state"]) != "quiet").size()

static func point_of(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * local

static func thing_of(rec: Dictionary) -> int:
	return FIRST + int((rec["n"] as Array)[NUMBER]) - 1

## The bands and boards that lead there (sim/blazes.gd), from the plan and any records with the three among them.
static func marks(plan: Floor.FloorPlan, records: Array) -> Array[Dictionary]:
	return Blazes.marks(plan, records.filter(func(r: Dictionary) -> bool: return str(r["kind"]) != KIND),
		parts_of(records).map(func(r: Dictionary) -> Vector2: return Vector2(float(r["x"]), float(r["z"]))))

# --- what F works --------------------------------------------------------------------------------------------------

## Whether F does something here: a strike, or hanging the tag once its needle has swung. Nothing more once the tag hangs.
static func offered(rec: Dictionary, done: bool) -> bool:
	return not done and str(rec["state"]) in ["quiet", "read"]

static func looked_at(rec: Dictionary, eye: Vector3, yaw: float, pitch: float) -> bool:
	var d := point_of(rec, GAUGE) - eye
	if Vector2(d.x, d.z).length() > REACH:
		return false
	return rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z)))) <= VIEW_ACROSS and rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch)) <= VIEW_UP \
		and (Basis(Vector3.UP, float(rec["yaw"])).inverse() * -d).z > 0.0

static func may_work(rec: Dictionary, w: Api.Who, k: Api.Tick) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]) or not offered(rec, done_of(parts_of(k.records))):
		return false
	var at := point_of(rec, GAUGE)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > REACH + REACH_SLACK or absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(80.0):
		return false
	return (Basis(Vector3.UP, float(rec["yaw"])).inverse() * Vector3(-d.x, 0, -d.y)).z > -0.1 and not Reach.refused(k, at, w.body)

# --- the rules -----------------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	if str(rec["state"]) == "struck" and k.t - float(rec["since"]) >= Settings.f(k.tuning, S_DELAY, DELAY) - 1e-9:
		(rec["n"] as Array)[SWING] = int(own["swing"])
		ask.set_state(rec, &"read")
		ask.cue(rec, &"low" if bool(own["hollow"]) else &"full", _body(rec))
	for w in k.players:
		if w.press == thing_of(rec) and ((own["hold"] as Array).is_empty() or str(own["hold"][0]) == w.id) and may_work(rec, w, k):
			own["hold"] = [w.id, k.t, k.t]
	if not (own["hold"] as Array).is_empty():
		_hold(rec, k, ask)

static func _hold(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var h: Array = own["hold"]
	var w := k.who(str(h[0]))
	if w != null and w.use:
		h[2] = k.t
	if w == null or not may_work(rec, w, k) or k.t - float(h[2]) > OFF + 1e-9:
		own["hold"] = []
		return
	var strikes := str(rec["state"]) == "quiet"
	if not w.use or k.t - float(h[1]) < (Settings.f(k.tuning, S_STRIKE, STRIKE) if strikes else Settings.f(k.tuning, S_HANG, HANG)) - 1e-9 \
			or (not strikes and k.t - float(own["tried"]) < REST - 1e-9):
		return
	own["hold"] = []
	if strikes:
		ask.set_state(rec, &"struck")
		ask.cue(rec, &"strike", _body(rec))
		ask.noise(rec, w.body, Settings.f(k.tuning, S_LOUD, LOUD), w.id)
	elif bool(own["hollow"]):
		ask.set_state(rec, &"hung")
		ask.cue(rec, &"hung", _body(rec))
	else:
		own["tried"] = k.t
		ask.cue(rec, &"fall", _body(rec))
		ask.noise(rec, w.body, Settings.f(k.tuning, S_DROP, DROP), w.id)

static func _body(rec: Dictionary) -> Move.Body:
	var at := point_of(rec, Vector3(0, 0, 0.2))
	return Move.Body.make(at.x, at.z, int(rec["level"]), at.y)

## The test channel: any state it can really be in.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	if not STATES.has(state) or (state == &"hung" and not bool(rec["k"]["hollow"])):
		return
	rec["k"]["hold"] = []
	(rec["n"] as Array)[SWING] = int(rec["k"]["swing"]) if state in [&"read", &"hung"] else NONE
	ask.set_state(rec, state)
