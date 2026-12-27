# The bed count (BC1): the Clinic's required job (sim/assignment.gd). Not a danger: it rides on their base (sim/dangers.gd
# "extra", "every": on every Clinic floor of a run with jobs, off otherwise).
#
# THE JOB. The register, in the working part of the floor, lists the numbers of the patients in the deep part's beds: one
# number is there twice. On each patient's wristband stand a number and an admission date. Of the two with that number the
# one admitted LATER is false: its bed is voided, at its foot, and the job is done. Everything read stays read, for all.
#
# RECORDS a floor, from its seed, the same for every player (the beds first, so that the register, stepped last, sees them):
#   a bed        at its wall's face, yaw facing into the room (sim/dangers/bed_bay.gd: its box). States: drawn (the curtain
#                round it: nobody sees in or through) -> open, for good; and of one that is alive and springs up, once ever:
#                open -> stir (its breath catches, its fingers close on the rail) -> rise (it sits up and swipes) -> sunk.
#                n = [its number on the plate, MARK, the band's number, the band's day of the year, LOOK, the side its arm
#                lies on]. The band's two are 0 until somebody has read it, the look 0 until the curtain is open, and the
#                look never tells a springer from the dead: what a screen is not to show is not sent to it.
#   the register at its wall's face. States: closed -> book (read) -> jam (a wrong void: the stamp sticks) -> book -> done.
#                n = the numbers it lists, 0 until it is read.
#
# F asks with the inventory request "lock" and a number: 2 * (bed - 1) works the curtain, then the band; one more is the
# void; REGISTER the book. The band and the void take a hand kept there (READ and VOID seconds, Who.use); one hand a bed.
#
# THE LIVING. `springers` of the beds; the seed's pick. The warning always comes first, never shorter than WARN_LEAST, and
# breaks off the reading. Then the reader is startled (nerve), and the arm hits whoever still stands nearest within its reach,
# never through a curtain or a wall (health, the Playroom's). A step back is enough. One or two more only breathe or turn
# their heads. None ever leaves its bed. They are not residents: nothing records them and they wake nobody.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Walls = preload("res://sim/walls.gd")
const Settings = preload("res://sim/settings.gd")
const Furniture = preload("res://sim/furniture.gd")
const Playroom = preload("res://sim/playroom.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")
const Reach = preload("res://sim/dangers/reach.gd")
const Effects = preload("res://sim/dangers/effects.gd")

const S_SPRINGERS := &"danger.bed_count.springers"
const S_WARN := &"danger.bed_count.warn"
const S_NERVE := &"danger.bed_count.nerve"
const S_HEALTH := &"danger.bed_count.health"
const S_ARM := &"danger.bed_count.arm"
const S_READ := &"danger.bed_count.read"
const S_JAM := &"danger.bed_count.jam"
const S_BUZZ := &"danger.bed_count.buzz_loud"
const SPRINGERS := 2
const WARN := 1.0
const WARN_LEAST := 0.8
const NERVE := 35.0
const HEALTH := 15.0
const ARM := 1.7
const READ := 1.5
const JAM := 25.0
const BUZZ_LOUD := 16.0
const VOID := 2.0
const RINGS_LOUD := 5.0
const LUNGE_LOUD := 10.0

## Beds on the first floor down and on any deeper one.
const BEDS_FIRST := 5
const BEDS_DEEP := 6
const REGISTER := 12
const STATES: Array[StringName] = [&"drawn", &"open", &"stir", &"rise", &"sunk", &"closed", &"book", &"jam", &"done"]

## n of a bed.
const PLATE := 0
const MARK := 1
const NUMBER := 2
const DAY := 3
const LOOK := 4
const SIDE := 5
## MARK.
const UNREAD := 0
const BAND_READ := 1
const VOIDED := 2
const NOT_FALSE := 3
## LOOK.
const UNSEEN := 0
const STILL := 1
const BREATHES := 2
const TURNS := 3

## The reading before a springer stirs (from, to), the rise until its arm lands, and until it has sunk back.
const FUSE := Vector2(0.4, 0.8)
const SWIPE := 0.38
const RISE := 1.5
## A hand off F for no longer than this is still there.
const SLACK := 0.2
## The hip a swipe turns about, out of the wall; the wrist and the foot's plate (x: to the arm's side).
const HIP := 1.05
const WRIST := Vector3(0.36, 0.78, 1.12)
const FOOT_PLATE := Vector3(0.0, 0.72, 2.02)
## The wrist from the reader, over the floor: nearer than the arm reaches from the foot too, so nowhere is a safe place to read.
const READ_FROM := 1.45
const CURTAIN_REACH := 1.5
const REACH_SLACK := 0.5
const VIEW_ACROSS := 32.0
const VIEW_UP := 78.0

## The register's desk: its size, and the book on it.
const DESK_HALF := 0.42
const DESK_DEEP := 0.46
const BOOK := Vector3(0.0, 1.06, 0.26)

## Placement: beds from this dirty (sim/orderly_fix.gd dirt: 0 at the lift, 1 at the far end), else from the next.
const DEEP_FROM: Array[float] = [0.6, 0.5, 0.4]
## The register between these.
const DESK_DIRT := Vector2(0.12, 0.5)
const PER_ROOM := 3
## Clear floor at a bed's foot, beside its arm, and between two beds.
const FOOT_CLEAR := 1.0
const SIDE_CLEAR := 0.85
const APART := 0.95
const DOOR_CLEAR := 1.15
const NEAR_RECORD := 1.6
## The lattice a room is walked on to see that the beds shut nothing in, and the body that walks it.
const LATTICE := 0.25
const BODY := 0.38
## A corner cut off by a gap this near a bay or the desk may have been open to a body until it stood there.
const BESIDE := 0.9

func kind_name() -> StringName:
	return &"bed_count"

func states() -> Array[StringName]:
	return STATES

static func beds_on(depth: int) -> int:
	return BEDS_FIRST if depth <= 1 else BEDS_DEEP

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var plan := p.plan
	var none: Array[Dictionary] = []
	if plan == null or plan.place != &"clinic" or p.lift_steps.is_empty():
		return none
	var far := 0
	for d in p.lift_steps:
		far = maxi(far, d)
	if far <= 0:
		return none
	var want := beds_on(p.depth)
	var chosen: Array[Dictionary] = []
	for from: float in DEEP_FROM:
		chosen = _beds(p, want, from * far, p.rng.fork("beds:%d" % roundi(from * 10.0)))
		if chosen.size() == want:
			break
	if chosen.size() < want:
		return none
	var desk := _desk(p, far, chosen)
	if desk.is_empty():
		return none
	return _records(p, chosen, desk)

## `want` bays no nearer the lift than `from` cells on foot, or fewer: a room of the seed's pick first, then the rooms
## nearest it.
static func _beds(p: Api.Place, want: int, from: float, rng: Api.Rng) -> Array[Dictionary]:
	var plan := p.plan
	var by_room := {}
	for r in plan.rooms:
		if not r.kind in [&"ward", &"exam", &"station"]:
			continue
		var deepest := 0
		for c: Vector2i in [Vector2i(r.x, r.y), Vector2i(r.x + r.w - 1, r.y), Vector2i(r.x, r.y + r.h - 1), Vector2i(r.x + r.w - 1, r.y + r.h - 1)]:
			deepest = maxi(deepest, p.lift_steps[Floor.pos_index(plan, Floor.Pos.make(r.level, c.x, c.y))])
		if float(deepest) < from:
			continue
		var openings := _openings(plan, r)
		var spots: Array[Dictionary] = []
		for s in Lock.wall_spots(plan, r, Bay.HALF + 0.06, Bay.FACE + Bay.DEEP + FOOT_CLEAR, p.pieces, p.hides):
			if float(p.lift_steps[Floor.pos_index(plan, s["cell"])]) >= from and _bay_fits(p, r, s, openings):
				spots.append(s)
		if not spots.is_empty():
			by_room[r.id] = [r, spots]
	var ids: Array = by_room.keys()
	var out: Array[Dictionary] = []
	if ids.is_empty():
		return out
	var full: Array = ids.filter(func(id: int) -> bool: return (by_room[id][1] as Array).size() >= 3)
	var first: Floor.Room = by_room[rng.pick(full if not full.is_empty() else ids)][0]
	var walk := Floor.distances_from(plan, Floor.Pos.make(first.level, first.x, first.y))
	ids.sort_custom(func(a: int, b: int) -> bool:
		var da := walk[_room_index(plan, by_room[a][0])]
		var db := walk[_room_index(plan, by_room[b][0])]
		return a < b if da == db else da < db)
	for id: int in ids:
		var r: Floor.Room = by_room[id][0]
		var spots: Array[Dictionary] = by_room[id][1]
		var here: Array[Dictionary] = []
		var ways := _ways(plan, r)
		var open := _open_floor(p, r)
		var before := _walked(ways, open, here)
		var work := _work_spots(p, r, before)
		while not spots.is_empty() and here.size() < PER_ROOM and out.size() < want:
			var s: Dictionary = spots.pop_at(rng.int_in(0, spots.size() - 1))
			if here.any(func(o: Dictionary) -> bool: return _gap(o["box"], s["box"]) < APART):
				continue
			here.append(s)
			var side := _side(ways, open, here, before, work)
			if side == 0:
				here.pop_back()
				continue
			s["side"] = side
			out.append(s)
		if out.size() >= want:
			break
	return out

static func _room_index(plan: Floor.FloorPlan, r: Floor.Room) -> int:
	return Floor.pos_index(plan, Floor.Pos.make(r.level, r.x, r.y))

## Whether a bay at spot `s` keeps off the doors, the lift's things, the resident's start and the floor's dangers.
static func _bay_fits(p: Api.Place, r: Floor.Room, s: Dictionary, openings: Array[Vector2]) -> bool:
	var plan := p.plan
	var n: Vector2 = s["n"]
	var face: Vector2 = (s["at"] as Vector2) + n * Bay.FACE
	var b := Bay.box(face.x, face.y, atan2(n.x, n.y))
	s["box"] = b
	var cs := float(plan.cell_size)
	var bounds := Rect2(r.x * cs, r.y * cs, r.w * cs, r.h * cs)
	var foot := face + n * (Bay.DEEP + 0.45)
	if not bounds.grow(-0.4).has_point(foot):
		return false
	for mid in openings:
		if _from_box(b, mid) < DOOR_CLEAR:
			return false
	var start := plan.entity_start
	if start != null and start.level == r.level and _from_box(b, Vector2((start.x + 0.5) * cs, (start.y + 0.5) * cs)) < 1.0:
		return false
	for st in plan.stairs:
		if _from_box(b, Vector2((st.x + 0.5) * cs, (st.y + 0.5) * cs)) < 1.6:
			return false
	for t: Dictionary in p.taken:
		if int(t["level"]) == r.level and _from_box(b, Vector2(float(t["x"]), float(t["z"]))) < NEAR_RECORD:
			return false
		# Where a floor that gives way lets somebody down.
		var fall: Array = t["k"].get("fall", [])
		if fall.size() == 3 and roundi(float(fall[2]) / Move.LEVEL_HEIGHT) == r.level and _from_box(b, Vector2(float(fall[0]), float(fall[1]))) < 1.0:
			return false
	return true

## The middle of every edge of a room that is no wall.
static func _openings(plan: Floor.FloorPlan, r: Floor.Room) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var cs := float(plan.cell_size)
	for v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		for c in Lock._side_cells(r, v):
			if Lock._edge(plan, r.level, c, v) != Walls.WALL:
				out.append(Vector2((c.x + 0.5 + v.x * 0.5) * cs, (c.y + 0.5 + v.y * 0.5) * cs))
	return out

static func _from_box(b: PackedFloat64Array, q: Vector2) -> float:
	return Vector2(clampf(q.x, b[0], b[2]), clampf(q.y, b[1], b[3])).distance_to(q)

static func _gap(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var dx := maxf(0.0, maxf(a[0] - b[2], b[0] - a[2]))
	var dz := maxf(0.0, maxf(a[1] - b[3], b[1] - a[3]))
	return Vector2(dx, dz).length()

## The lattice points of room `r` where a body stands clear of walls and furniture.
static func _open_floor(p: Api.Place, r: Floor.Room) -> Dictionary:
	var cs := float(p.plan.cell_size)
	var solids := Furniture.solids_of(p.plan, true)
	var out := {}
	for y in range(ceili((r.y * cs + BODY) / LATTICE), floori(((r.y + r.h) * cs - BODY) / LATTICE) + 1):
		for x in range(ceili((r.x * cs + BODY) / LATTICE), floori(((r.x + r.w) * cs - BODY) / LATTICE) + 1):
			out[Vector2i(x, y)] = true
	var boxes: PackedFloat64Array = solids.boxes[r.level]
	for i in range(0, boxes.size(), 4):
		if boxes[i] < (r.x + r.w) * cs and boxes[i + 2] > r.x * cs and boxes[i + 1] < (r.y + r.h) * cs and boxes[i + 3] > r.y * cs:
			_cover(out, boxes.slice(i, i + 4))
	return out

## Takes the points out of `open` that a body cannot stand at for the box.
static func _cover(open: Dictionary, b: PackedFloat64Array) -> void:
	for y in range(floori((b[1] - BODY) / LATTICE), ceili((b[3] + BODY) / LATTICE) + 1):
		for x in range(floori((b[0] - BODY) / LATTICE), ceili((b[2] + BODY) / LATTICE) + 1):
			if _from_box(b, Vector2(x, y) * LATTICE) < BODY:
				open.erase(Vector2i(x, y))

## Those of `open` a body walks to from the room's first way in, round `bays`: point -> true.
static func _walked(ways: Array[Vector2i], open: Dictionary, bays: Array[Dictionary]) -> Dictionary:
	var left := open.duplicate()
	for s in bays:
		_cover(left, s["box"])
	var out := {}
	var queue: Array[Vector2i] = []
	for c in ways:
		if left.has(c):
			queue.append(c)
			left.erase(c)
			break
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		out[c] = true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if left.erase(c + d):
				queue.append(c + d)
	# What the beds shut in is told by the points that are left over: kept under a key no point has.
	out["shut"] = left
	return out

## The lattice point just inside each way into the room.
static func _ways(plan: Floor.FloorPlan, r: Floor.Room) -> Array[Vector2i]:
	var cs := float(plan.cell_size)
	var out: Array[Vector2i] = []
	for mid in _openings(plan, r):
		out.append(Vector2i(roundi(clampf(mid.x, r.x * cs + 0.5, (r.x + r.w) * cs - 0.5) / LATTICE), roundi(clampf(mid.y, r.y * cs + 0.5, (r.y + r.h) * cs - 0.5) / LATTICE)))
	return out

## Where each piece of furniture in room `r` is worked from: before it, or else the first of its sides that can be walked to.
static func _work_spots(p: Api.Place, r: Floor.Room, walked: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for pc: Furniture.Piece in p.pieces:
		if pc.level != r.level or pc.room != r.id:
			continue
		var f := Vector2(Floor.dir_dx(pc.facing), Floor.dir_dy(pc.facing))
		for off: Array in [[f, pc.d], [Vector2(-f.y, f.x), pc.w], [Vector2(f.y, -f.x), pc.w], [-f, pc.d]]:
			var q := Vector2(pc.x / 100.0, pc.y / 100.0) + (off[0] as Vector2) * (float(off[1]) / 200.0 + 0.45)
			if _reached(walked, q):
				out.append(q)
				break
	return out

## Whether a drawer's spot `q` can no longer be stood at for the box `b`: not walked to, or the box on it by a hair.
static func _spoiled(now: Dictionary, b: PackedFloat64Array, q: Vector2) -> bool:
	return not _reached(now, q) or _from_box(b, q) < BODY

## Whether the box `b` cuts off a part of the room: points walked to before it (`before`) and not now, or a corner right
## beside it that this lattice never reached, but a body can squeeze into (it is a little narrower than BODY).
static func _shuts_in(now: Dictionary, before: Dictionary, b: PackedFloat64Array) -> bool:
	for c: Vector2i in now["shut"]:
		if before.has(c) or _from_box(b, Vector2(c) * LATTICE) < BESIDE:
			return true
	return false

## The side (1 or -1, to the right or left as one faces the wall) of the last of `bays` that somebody can stand at, or 0:
## its foot or both sides cannot be stood at, or it shuts a part of the room in or stands where a drawer is opened
## from (`work`). `before`: _walked without it and the others.
static func _side(ways: Array[Vector2i], open: Dictionary, bays: Array[Dictionary], before: Dictionary, work: Array[Vector2]) -> int:
	var now := _walked(ways, open, bays)
	for q in work:
		if bays.any(func(s: Dictionary) -> bool: return _spoiled(now, s["box"], q)):
			return 0
	if bays.any(func(s: Dictionary) -> bool: return _shuts_in(now, before, s["box"])):
		return 0
	for s in bays:
		if not _reached(now, _local(s, 0.0, Bay.DEEP + 0.55)):
			return 0
	var last: Dictionary = bays[-1]
	var good: Array[int] = []
	for side: int in [1, -1]:
		if _reached(now, _local(last, side * (Bay.HALF + 0.5), WRIST.z)):
			good.append(side)
	return 0 if good.is_empty() else good[(int(absf(float(last["at"].x) + float(last["at"].y))) % good.size())]

static func _reached(walked: Dictionary, q: Vector2) -> bool:
	var c := Vector2i(roundi(q.x / LATTICE), roundi(q.y / LATTICE))
	for d: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if walked.has(c + d):
			return true
	return false

## A point of spot `s`: `x` to the right as one faces the wall, `z` out of its face.
static func _local(s: Dictionary, x: float, z: float) -> Vector2:
	var n: Vector2 = s["n"]
	return (s["at"] as Vector2) + n * (Bay.FACE + z) + Vector2(n.y, -n.x) * x

## The register's place: the working part, a nurses' station first.
static func _desk(p: Api.Place, far: int, beds: Array[Dictionary]) -> Dictionary:
	for tier: Array in _desk_places(p, far, beds):
		if not tier.is_empty():
			return p.rng.fork("desk").pick(tier)
	return {}

## Every place the register could have, the best first: [nurses' stations, other rooms, the far end of the working part].
static func _desk_places(p: Api.Place, far: int, beds: Array[Dictionary]) -> Array:
	var plan := p.plan
	var tiers: Array = [[], [], []]
	for r in plan.rooms:
		if r.kind in [&"lobby", &"atrium"] or beds.any(func(b: Dictionary) -> bool: return int(b["room"]) == r.id):
			continue
		var openings := _openings(plan, r)
		var before := {}
		var work: Array[Vector2] = []
		for s in Lock.wall_spots(plan, r, DESK_HALF + 0.08, Bay.FACE + DESK_DEEP + 0.8, p.pieces, p.hides):
			var dirt := float(p.lift_steps[Floor.pos_index(plan, s["cell"])]) / far
			if dirt < DESK_DIRT.x or dirt > DEEP_FROM[0]:
				continue
			var b := desk_box((s["at"] as Vector2) + (s["n"] as Vector2) * Bay.FACE, s["n"])
			if openings.any(func(mid: Vector2) -> bool: return _from_box(b, mid) < DOOR_CLEAR):
				continue
			if p.taken.any(func(t: Dictionary) -> bool: return int(t["level"]) == r.level and _from_box(b, Vector2(float(t["x"]), float(t["z"]))) < 2.0):
				continue
			if before.is_empty():
				before = _walked(_ways(plan, r), _open_floor(p, r), [] as Array[Dictionary])
				work = _work_spots(p, r, before)
			var now := _walked(_ways(plan, r), _open_floor(p, r), [{"box": b}] as Array[Dictionary])
			if work.any(func(q: Vector2) -> bool: return _spoiled(now, b, q)) or _shuts_in(now, before, b):
				continue
			(tiers[2 if dirt > DESK_DIRT.y else (0 if r.kind == &"station" else 1)] as Array).append(s)
	return tiers

## The desk's box on the floor from its place on the wall's face, wall line to front.
static func desk_box(face: Vector2, n: Vector2) -> PackedFloat64Array:
	var along := Vector2(-n.y, n.x).abs()
	var a := face - n * Bay.FACE - along * DESK_HALF
	var b := face + n * DESK_DEEP + along * DESK_HALF
	return Bay.whole_cm(a, b)

static func _records(p: Api.Place, beds: Array[Dictionary], desk: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var paper := p.rng.fork("paper")
	var count := beds.size()
	var numbers: Array = []
	while numbers.size() < count - 1:
		var v := paper.int_in(1000, 9899)
		if not numbers.has(v):
			numbers.append(v)
	numbers.append(numbers[0])
	var days: Array = []
	var from := paper.int_in(10, 300)
	while days.size() < count:
		var v := from + paper.int_in(0, 48)
		if not days.has(v):
			days.append(v)
	# Who lies where: bed `order[0]` and the last share a number; the later day of the two is the false one.
	var order := _shuffled(count, paper)
	var living := _shuffled(count, p.rng.fork("living"))
	var springers := clampi(Settings.i(p.tuning, S_SPRINGERS, SPRINGERS), 0, count)
	var fuses := p.rng.fork("fuses")
	var pair := [order[0], order[count - 1]]
	var false_bed: int = pair[0] if int(days[pair[0]]) > int(days[pair[1]]) else pair[1]
	var stirring := 1 if count <= BEDS_FIRST else 2
	for i in count:
		var s := beds[i]
		var at := living.find(i)
		var look := STILL
		if at >= springers and at < springers + stirring:
			look = BREATHES if (at - springers) % 2 == 0 else TURNS
		out.append(_record(s, &"drawn", [i + 1, UNREAD, 0, 0, UNSEEN, int(s["side"])], {"number": numbers[order.find(i)], "day": days[i], "false": i == false_bed,
			"look": look, "springs": at < springers, "fuse": FUSE.x + fuses.next() * (FUSE.y - FUSE.x), "hold": null, "who": "", "swung": false, "laid": false,
			"tried": -1.0}))
	var listed: Array = []
	for i: int in _shuffled(count, paper):
		listed.append(numbers[i])
	var blank: Array = []
	blank.resize(count)
	blank.fill(0)
	out.append(_record(desk, &"closed", blank, {"listed": listed, "laid": false}))
	return out

static func _shuffled(count: int, rng: Api.Rng) -> Array:
	var left := range(count)
	var out: Array = []
	while not left.is_empty():
		out.append(left.pop_at(rng.int_in(0, left.size() - 1)))
	return out

static func _record(s: Dictionary, state: StringName, n: Array, k: Dictionary) -> Dictionary:
	var nv: Vector2 = s["n"]
	var at: Vector2 = (s["at"] as Vector2) + nv * Bay.FACE
	return {"x": at.x, "y": int(s["level"]) * Move.LEVEL_HEIGHT, "z": at.y, "level": s["level"], "yaw": atan2(nv.x, nv.y), "state": state, "n": n, "k": k}

# --- what F works (the host and every screen) ----------------------------------------------------------------

static func is_register(rec: Dictionary) -> bool:
	return StringName(str(rec.get("state", ""))) in [&"closed", &"book", &"jam", &"done"]

## The floor's register among `records` of any kind, or {}.
static func register_of(records: Array) -> Dictionary:
	for r: Dictionary in records:
		if str(r.get("kind", "")) == "bed_count" and is_register(r):
			return r
	return {}

static func thing_of(rec: Dictionary, void_it := false) -> int:
	return REGISTER if is_register(rec) else 2 * (int((rec["n"] as Array)[PLATE]) - 1) + (1 if void_it else 0)

static func point_of(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * local

## `q` in the record's own frame.
static func local_of(rec: Dictionary, q: Vector3) -> Vector3:
	return Basis(Vector3.UP, float(rec["yaw"])).inverse() * (q - Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])))

static func wrist_of(rec: Dictionary) -> Vector3:
	return point_of(rec, Vector3(WRIST.x * float((rec["n"] as Array)[SIDE]), WRIST.y, WRIST.z))

## Whether the thing can be asked for as the record stands. `reg`: the floor's register.
static func offered(rec: Dictionary, thing: int, reg: Dictionary) -> bool:
	var state := StringName(str(rec["state"]))
	if is_register(rec):
		return thing == REGISTER and state == &"closed"
	var mark := int((rec["n"] as Array)[MARK])
	if thing == thing_of(rec):
		return state == &"drawn" or (state in [&"open", &"sunk"] and mark == UNREAD)
	return thing == thing_of(rec, true) and state in [&"open", &"sunk"] and mark == BAND_READ and not reg.is_empty() and not StringName(str(reg["state"])) in [&"jam", &"done"]

## Whether somebody whose eye (or feet) are at `from` stands where thing `thing` is worked from; `slack` metres more for the host.
static func _placed(rec: Dictionary, thing: int, from: Vector3, slack: float) -> bool:
	var q := local_of(rec, from)
	if q.z < 0.0:
		return false
	if is_register(rec):
		return Vector2(q.x - BOOK.x, q.z - BOOK.z).length() <= 1.5 + slack
	if StringName(str(rec["state"])) == &"drawn":
		return Vector2(q.x - clampf(q.x, -Bay.HALF, Bay.HALF), q.z - clampf(q.z, 0.0, Bay.DEEP)).length() <= CURTAIN_REACH + slack
	if thing == thing_of(rec, true):
		return q.z > Bay.DEEP - 0.05 and absf(q.x) <= Bay.HALF + 0.35 + slack and q.z <= Bay.DEEP + 1.3 + slack
	return Vector2(q.x - WRIST.x * float((rec["n"] as Array)[SIDE]), q.z - WRIST.z).length() <= READ_FROM + slack

static func aim_point(rec: Dictionary, thing: int) -> Vector3:
	if is_register(rec):
		return point_of(rec, BOOK)
	return point_of(rec, FOOT_PLATE) if thing == thing_of(rec, true) else wrist_of(rec)

## The thing of this record a player looking from `eye` would work, or -1; `off`, when given, takes how far from the middle.
static func aimed(rec: Dictionary, eye: Vector3, yaw: float, pitch: float, reg: Dictionary) -> int:
	var things: Array[int] = [thing_of(rec)]
	if not is_register(rec):
		things.push_front(thing_of(rec, true))
	for thing in things:
		if not offered(rec, thing, reg) or not _placed(rec, thing, eye, 0.0):
			continue
		if StringName(str(rec["state"])) == &"drawn":
			var b := Bay.box(float(rec["x"]), float(rec["z"]), float(rec["yaw"]))
			var to := Vector2(eye.x, eye.z) + Vector2(-sin(yaw), -cos(yaw)) * CURTAIN_REACH
			if Effects._segment_hits_box(eye.x, eye.z, to.x, to.y, b):
				return thing
			continue
		var d := aim_point(rec, thing) - eye
		var across := rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z))))
		var up := rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch))
		if across <= VIEW_ACROSS and up <= VIEW_UP:
			return thing
	return -1

## Whether the host takes an ask (or a hand kept there) for this thing.
static func may_work(rec: Dictionary, thing: int, w: Api.Who, k: Api.Tick) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]) or not offered(rec, thing, register_of(k.records)):
		return false
	if not _placed(rec, thing, Vector3(w.body.x, float(rec["y"]), w.body.z), REACH_SLACK):
		return false
	var at := aim_point(rec, thing)
	if StringName(str(rec["state"])) == &"drawn":
		return not Reach.refused(k, Vector3(at.x, float(rec["y"]) + 1.2, at.z), w.body)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	return absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) <= deg_to_rad(80.0) and not Reach.refused(k, at, w.body)

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var level := int(rec["level"])
	if is_register(rec):
		if not bool(own["laid"]):
			var yaw := float(rec["yaw"])
			var b := desk_box(Vector2(float(rec["x"]), float(rec["z"])), Vector2(roundf(sin(yaw)), roundf(cos(yaw))))
			own["laid"] = ask.solid(rec, 0, level, b[0], b[1], b[2], b[3])
		_step_register(rec, k, ask)
		return
	if not bool(own["laid"]):
		var b := Bay.box(float(rec["x"]), float(rec["z"]), float(rec["yaw"]))
		own["laid"] = ask.solid(rec, 0, level, b[0], b[1], b[2], b[3])
		if StringName(rec["state"]) == &"drawn":
			ask.screen(rec, 0, level, b[0], b[1], b[2], b[3])
	var age := k.t - float(rec["since"])
	match StringName(rec["state"]):
		&"stir":
			if age >= maxf(WARN_LEAST, Settings.f(k.tuning, S_WARN, WARN)) - 1e-9:
				ask.set_state(rec, &"rise")
				ask.cue(rec, &"lunge", _hip(rec))
				ask.noise(rec, _hip(rec), LUNGE_LOUD)
				ask.startle(rec, str(own["who"]), Settings.f(k.tuning, S_NERVE, NERVE))
		&"rise":
			if age >= SWIPE - 1e-9 and not bool(own["swung"]):
				own["swung"] = true
				var hit := in_reach(rec, k)
				if hit != "" and ask.hurt(rec, hit, Settings.f(k.tuning, S_HEALTH, HEALTH)):
					ask.cue(rec, &"hit", _hip(rec))
			if age >= RISE - 1e-9:
				ask.set_state(rec, &"sunk")
	for w in k.players:
		if own["hold"] != null and str(own["hold"][0]) == w.id and w.press >= 0:
			own["hold"] = null
		if w.press >= 0 and own["hold"] == null and (w.press == thing_of(rec) or w.press == thing_of(rec, true)) and may_work(rec, w.press, w, k):
			if StringName(rec["state"]) == &"drawn":
				open_up(rec, ask)
				ask.noise(rec, _hip(rec), RINGS_LOUD, w.id)
			else:
				# [who, since when, when their hand was last on it, what they are at]
				own["hold"] = [w.id, k.t, k.t, w.press]
	if own["hold"] != null:
		_hold(rec, k, ask)

## The curtain is drawn back, for good.
static func open_up(rec: Dictionary, ask: Api.Asks) -> void:
	ask.unscreen(rec, 0)
	ask.set_state(rec, &"open")
	rec["n"][LOOK] = int(rec["k"]["look"])
	ask.cue(rec, &"curtain", _hip(rec))

static func _hold(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var h: Array = own["hold"]
	var w := k.who(str(h[0]))
	if w != null and w.use:
		h[2] = k.t
	if w == null or not may_work(rec, int(h[3]), w, k) or k.t - float(h[2]) > SLACK + 1e-9:
		own["hold"] = null
		return
	var held := k.t - float(h[1])
	if int(h[3]) == thing_of(rec, true):
		if w.use and held >= VOID - 1e-9:
			own["hold"] = null
			own["tried"] = k.t
			rec["n"][MARK] = VOIDED if bool(own["false"]) else NOT_FALSE
			ask.cue(rec, &"stamp" if bool(own["false"]) else &"wrong", _hip(rec))
			if not bool(own["false"]):
				ask.noise(rec, w.body, Settings.f(k.tuning, S_BUZZ, BUZZ_LOUD), w.id)
	elif bool(own["springs"]) and StringName(rec["state"]) == &"open" and held >= float(own["fuse"]) - 1e-9:
		own["hold"] = null
		own["who"] = w.id
		ask.set_state(rec, &"stir")
		ask.cue(rec, &"stir", _hip(rec))
	elif w.use and held >= Settings.f(k.tuning, S_READ, READ) - 1e-9:
		own["hold"] = null
		rec["n"][MARK] = BAND_READ
		rec["n"][NUMBER] = int(own["number"])
		rec["n"][DAY] = int(own["day"])
		ask.cue(rec, &"band", _hip(rec))

func _step_register(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var state := StringName(rec["state"])
	if state == &"done":
		return
	for r in k.records:
		if str(r["kind"]) == "bed_count" and not is_register(r) and float(r["k"]["tried"]) >= k.t - 1e-9:
			if int(r["n"][MARK]) == VOIDED:
				rec["n"] = (rec["k"]["listed"] as Array).duplicate()
				ask.set_state(rec, &"done")
				return
			ask.set_state(rec, &"jam")
			state = &"jam"
	if state == &"jam" and k.t - float(rec["since"]) >= Settings.f(k.tuning, S_JAM, JAM) - 1e-9:
		ask.set_state(rec, &"book" if int(rec["n"][0]) > 0 else &"closed")
	for w in k.players:
		if w.press == REGISTER and may_work(rec, REGISTER, w, k):
			rec["n"] = (rec["k"]["listed"] as Array).duplicate()
			ask.set_state(rec, &"book")
			ask.cue(rec, &"page", Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"])))
			return

static func _hip(rec: Dictionary) -> Move.Body:
	var at := point_of(rec, Vector3(0.0, 0.0, HIP))
	return Move.Body.make(at.x, at.z, int(rec["level"]), at.y)

## Whom the arm hits now: the nearest on their feet within its reach, with nothing between; "" for nobody.
static func in_reach(rec: Dictionary, k: Api.Tick) -> String:
	var hip := _hip(rec)
	var best := ""
	var near := Settings.f(k.tuning, S_ARM, ARM)
	for w in k.players:
		if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != hip.level:
			continue
		var d := Vector2(w.body.x - hip.x, w.body.z - hip.z).length()
		if d <= near and not Reach.refused(k, Vector3(hip.x, hip.y + 1.0, hip.z), w.body) and not _curtained(k, hip, w.body):
			best = w.id
			near = d
	return best

static func _curtained(k: Api.Tick, a: Move.Body, b: Move.Body) -> bool:
	for row: Array in Bay.drawn_in(k.records):
		if Effects.screened(row, a.level, a.x, a.z, b.x, b.z):
			return true
	return false

func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	if not is_register(rec) and StringName(rec["state"]) == &"drawn" and state != &"drawn":
		open_up(rec, ask)
	if StringName(rec["state"]) != state:
		ask.set_state(rec, state)
