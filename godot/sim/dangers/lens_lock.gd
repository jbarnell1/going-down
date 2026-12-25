# The two-view lock (PZ1): a steel wall cabinet with three picture drums and a pull handle in one side room of the
# Clinic, and in another side room the three pictures, painted on a wall so dull that only a lamp or a flare shows them.
# One player reads, one turns, and they talk; alone it is read, remembered and walked. Not a danger: it only rides on
# their base (sim/dangers.gd "extra": placed after the floor's dangers, once a run, off unless asked by name).
#
# TWO RECORDS a floor, the same for every player, from the floor's seed:
#   the cabinet   at the foot of its wall's face, yaw facing into its room. States: shut -> stuck (a wrong pull; the
#                 handle will not move for STUCK seconds) -> shut; shut -> opening (a right pull) -> open.
#                 n = [the picture each drum shows (0 to 5), three of them; what was taken (1 the envelope, 2 the carton)].
#   the painting  the same, in the other room, always in state "paint". n = [the three pictures, left to right].
# The pictures: PICTURES, in the order of the picture sheet and of the drums' faces.
#
# THE RULES (step). A player asks with the inventory request "lock" and the number of the thing they aim at (THINGS):
#   a drum shows the next picture, always the same way round; the handle is pulled; the envelope and the carton are taken
#   once the door stands open. The host takes the asks in the run's player order, each from the drums as they stand then,
#   so two hands on one drum both count and a pull never uses a drum that has not turned yet or misses one that has.
#   A right pull opens the door over OPEN seconds with a scrape; a wrong one is a buzz and a stuck handle. Both are
#   honest noises of their reach, heard as every noise is (the Orderly hunts by none). The pictures never change, nothing
#   is ever locked out, nobody is hurt or held.
#   The envelope pays `pay` drawers' worth of found credits (never the floor quota), the carton is one juice carton.
#
# WHERE (place): two different side rooms on one storey, whose doors are the only way to look in or out:
#   - each on a whole wall from corner to corner with no door in it, clear of all furniture, hides and their fronts, `from`
#     cells of walking or more from the lift, and NEAR_RECORD or more from every danger of the floor;
#   - WALK_MIN to WALK_MAX metres apart on foot, and no doorway of the cabinet's room sees any of the painting (so no
#     spot in that room does: every line out of a closed room passes one of its doorways);
#   - the best of what is left: within a talking voice's reach of each other (the live setting noise.voice_talk) first,
#     then a shout's. (The security cameras are not asked: no rule reads them.)
# The plan is only read. The cabinet is solid, like a tall piece of furniture.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Walls = preload("res://sim/walls.gd")
const Sight = preload("res://sim/sight.gd")
const Settings = preload("res://sim/settings.gd")
const Furniture = preload("res://sim/furniture.gd")
const Playroom = preload("res://sim/playroom.gd")
const Reach = preload("res://sim/dangers/reach.gd")

const S_PAY := &"danger.lens_lock.pay"
const S_STUCK := &"danger.lens_lock.stuck"
const S_BUZZ := &"danger.lens_lock.buzz_loud"
const S_SCRAPE := &"danger.lens_lock.scrape_loud"
const S_FROM := &"danger.lens_lock.from"
const PAY := 3.0
const STUCK := 5.0
const BUZZ_LOUD := 16.0
const SCRAPE_LOUD := 10.0
const FROM := 5
## The shutter's run (seconds); screens draw it from the record's `since`.
const OPEN := 2.0

const PICTURES: Array[StringName] = [&"cross", &"eye", &"drop", &"tooth", &"heart", &"bone"]
const STATES: Array[StringName] = [&"shut", &"stuck", &"opening", &"open", &"paint"]

## The cabinet (metres): its size, its foot over the floor, and a wall face's distance from the wall line.
const WIDE := 0.96
const DEEP := 0.36
const TALL := 0.86
const FOOT := 0.98
const FACE := 0.07
## The painting: a picture's edge, how high their middles are, and how far apart.
const PAINT_SIZE := 0.42
const PAINT_Y := 1.55
const PAINT_GAP := 0.5
const PAINT_HALF := PAINT_GAP + PAINT_SIZE * 0.5
## The little lamp painted over the middle one: its middle's height and its edge.
const SIGN_Y := 1.93
const SIGN_SIZE := 0.26

## What F can work, by number: the three drums, the handle, the envelope, the carton; and where each is in the cabinet's
## own frame (x to the right as a player faces it, y over the floor, z out of the wall).
const HANDLE := 3
const ENVELOPE := 4
const CARTON := 5
const THINGS: Array[Vector3] = [Vector3(-0.27, FOOT + 0.24, 0.37), Vector3(0.0, FOOT + 0.24, 0.37), Vector3(0.27, FOOT + 0.24, 0.37),
	Vector3(0.42, FOOT + 0.36, 0.40), Vector3(-0.13, FOOT + 0.60, 0.20), Vector3(0.12, FOOT + 0.63, 0.20)]
## In reach: this far from the eye to the thing; in view: this near the middle of the view across, and this far up or down.
const REACH := 1.7
const VIEW_ACROSS := 26.0
const VIEW_UP := 65.0
## The host allows this much more reach than the screen that asked, for what a body walks while its ask is on its way.
const REACH_SLACK := 0.6

const WALK_MIN := 6.0
const WALK_MAX := 20.0
const NEAR_RECORD := 3.0
## Clear floor before the cabinet (a body and room to turn), past its front.
const STAND := 0.8
## Spots looked at on each room's walls, and pairs looked at for sight before a floor is given up.
const PER_ROOM := 4
const TRIES := 80

func kind_name() -> StringName:
	return &"lens_lock"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := p.plan
	if plan == null or plan.place != &"clinic" or p.lift_steps.is_empty():
		return out
	var pieces := p.pieces
	var hides := p.hides
	var from := Settings.i(p.tuning, S_FROM, FROM)
	var cabs: Array[Dictionary] = []
	var paints: Array[Dictionary] = []
	for r in plan.rooms:
		if r.branch != &"side" or not closed_room(plan, r):
			continue
		var bad := false
		for t: Dictionary in p.taken:
			if int(t["level"]) == r.level and Rect2(r.x * plan.cell_size, r.y * plan.cell_size, r.w * plan.cell_size, r.h * plan.cell_size).has_point(Vector2(float(t["x"]), float(t["z"]))):
				bad = true
		if bad:
			continue
		for s in _some(wall_spots(plan, r, WIDE * 0.5 + 0.1, FACE + DEEP + STAND, pieces, hides), PER_ROOM, p.rng):
			if _usable(p, s, from) and _doors_clear(plan, r, s):
				cabs.append(s)
		for s in _some(wall_spots(plan, r, PAINT_HALF + 0.1, 0.6, pieces, hides), PER_ROOM, p.rng):
			if _usable(p, s, from):
				paints.append(s)
	# Every pair on one storey, in tiers, best first; a tier's pairs are tried in an order the seed picks.
	var talk := Settings.f(p.tuning, &"noise.voice_talk", 8.0)
	var shout := Settings.f(p.tuning, &"noise.voice_shout", 16.0)
	var tiers: Array = [[], [], []]
	for a in cabs.size():
		var walk := Floor.distances_from(plan, cabs[a]["cell"])
		for b in paints.size():
			var ca := cabs[a]
			var pb := paints[b]
			if ca["room"] == pb["room"] or ca["level"] != pb["level"]:
				continue
			var far := (ca["at"] as Vector2).distance_to(pb["at"])
			var steps := walk[Floor.pos_index(plan, pb["cell"])]
			if steps < 0 or steps * plan.cell_size < WALK_MIN or steps * plan.cell_size > WALK_MAX:
				continue
			(tiers[0 if far <= talk else (1 if far <= shout else 2)] as Array).append(Vector2i(a, b))
	var tries := 0
	for tier: Array in tiers:
		while not tier.is_empty() and tries < TRIES:
			tries += 1
			var i := int(floor(p.rng.next() * float(tier.size())))
			var pair: Vector2i = tier[i]
			tier[i] = tier[tier.size() - 1]
			tier.pop_back()
			if not doorway_sees(plan, int(cabs[pair.x]["room"]), paints[pair.y]):
				return _records(p, cabs[pair.x], paints[pair.y])
	return out

## At most `most` of a list, the seed's pick.
static func _some(list: Array[Dictionary], most: int, rng: Api.Rng) -> Array[Dictionary]:
	while list.size() > most:
		list.remove_at(int(floor(rng.next() * float(list.size()))))
	return list

static func _records(p: Api.Place, ca: Dictionary, pb: Dictionary) -> Array[Dictionary]:
	var rng := p.rng.fork("pictures")
	var left: Array = [0, 1, 2, 3, 4, 5]
	var code: Array = []
	for _k in 3:
		code.append(left.pop_at(rng.int_in(0, left.size() - 1)))
	# No drum starts on its own picture, so every drum has to be turned.
	var drums: Array = []
	for k in 3:
		drums.append((int(code[k]) + rng.int_in(1, 5)) % 6)
	var out: Array[Dictionary] = []
	out.append(_record(p, ca, &"shut", [drums[0], drums[1], drums[2], 0], {"code": code, "solid": false}))
	out.append(_record(p, pb, &"paint", code, {}))
	return out

static func _record(_p: Api.Place, s: Dictionary, state: StringName, n: Array, k: Dictionary) -> Dictionary:
	var nv: Vector2 = s["n"]
	var at: Vector2 = (s["at"] as Vector2) + nv * FACE
	return {"x": at.x, "y": int(s["level"]) * Move.LEVEL_HEIGHT, "z": at.y, "level": s["level"], "yaw": atan2(nv.x, nv.y), "state": state,
		"n": n.duplicate(), "k": k}

static func _usable(p: Api.Place, s: Dictionary, from: int) -> bool:
	var steps := p.lift_steps[Floor.pos_index(p.plan, s["cell"])]
	if steps < from:
		return false
	for t: Dictionary in p.taken:
		if int(t["level"]) == int(s["level"]) and Vector2(float(t["x"]), float(t["z"])).distance_to(s["at"]) < NEAR_RECORD:
			return false
	return true

## Whether every outer edge of a room is a plain wall or a doorway: nothing looks into it or out but through a doorway.
static func closed_room(plan: Floor.FloorPlan, r: Floor.Room) -> bool:
	for v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		for c in _side_cells(r, v):
			if Floor.room_id_at(plan, r.level, c.x, c.y) != r.id:
				return false
			var e := _edge(plan, r.level, c, v)
			if e != Walls.WALL and e != Walls.DOOR:
				return false
	return true

static func _edge(plan: Floor.FloorPlan, level: int, c: Vector2i, v: Vector2i) -> StringName:
	if v.x != 0:
		return Walls.west_edge(plan, level, c.x + (1 if v.x > 0 else 0), c.y)
	return Walls.north_edge(plan, level, c.x, c.y + (1 if v.y > 0 else 0))

static func _side_cells(r: Floor.Room, v: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if v.x == 0:
		for x in range(r.x, r.x + r.w):
			out.append(Vector2i(x, r.y if v.y < 0 else r.y + r.h - 1))
	else:
		for y in range(r.y, r.y + r.h):
			out.append(Vector2i(r.x if v.x < 0 else r.x + r.w - 1, y))
	return out

## Every spot (a metre apart) on a room's whole walls where something `half` metres either way and `deep` metres out
## touches no furniture and no hide. A spot: {room, level, at (the wall line, x and z), n (into the room), cell (the cell a
## metre before it)}.
static func wall_spots(plan: Floor.FloorPlan, r: Floor.Room, half: float, deep: float, pieces: Array, hides: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cs := float(plan.cell_size)
	for v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var cells := _side_cells(r, v)
		var whole := true
		for c in cells:
			if _edge(plan, r.level, c, v) != Walls.WALL:
				whole = false
		if not whole:
			continue
		var length := cells.size() * cs
		var n := Vector2(-v.x, -v.y)
		var along := Vector2(1, 0) if v.x == 0 else Vector2(0, 1)
		var corner := Vector2(r.x * cs, (r.y if v.y < 0 else r.y + r.h) * cs) if v.x == 0 else Vector2((r.x if v.x < 0 else r.x + r.w) * cs, r.y * cs)
		var u := half + FACE
		while u <= length - half - FACE + 1e-6:
			var at := corner + along * u
			var box := Rect2(at - along * half, Vector2.ZERO).expand(at + along * half).expand(at + along * half + n * deep)
			if _free(box, at, n, r, pieces, hides):
				var c := at + n
				out.append({"room": r.id, "level": r.level, "at": at, "n": n, "cell": Floor.Pos.make(r.level, floori(c.x / cs), floori(c.y / cs))})
			u += 1.0
	return out

static func _free(box: Rect2, at: Vector2, n: Vector2, r: Floor.Room, pieces: Array, hides: Array) -> bool:
	for pc: Furniture.Piece in pieces:
		if pc.level == r.level and Rect2(pc.foot.position.x / 100.0, pc.foot.position.y / 100.0, pc.foot.size.x / 100.0, pc.foot.size.y / 100.0).grow(0.05).intersects(box):
			return false
	for h: Playroom.Hide in hides:
		if h.level != r.level or h.room != r.id:
			continue
		var inside := Vector2(h.inside.x / 100.0, h.inside.y / 100.0)
		# A bed's curtain hangs on the wall beside it, so a hide against the same wall keeps the more of it.
		var along := absf((inside - at).dot(Vector2(-n.y, n.x)))
		if absf((inside - at).dot(n)) < 1.0 and along < 1.5 + box.size.length() * 0.35:
			return false
		if box.grow(0.6).has_point(inside) or box.grow(0.4).has_point(Vector2(h.front.x / 100.0, h.front.y / 100.0)):
			return false
	return true

## The cabinet's box leaves every doorway of its room wide enough to walk through as before.
static func _doors_clear(plan: Floor.FloorPlan, r: Floor.Room, s: Dictionary) -> bool:
	var b := solid_box(s["at"], s["n"])
	for mid: Array in _doorways(plan, r):
		var near := Vector2(clampf(mid[0].x, b[0], b[2]), clampf(mid[0].y, b[1], b[3]))
		if near.distance_to(mid[0]) < 1.1:
			return false
	return true

## The cabinet's solid box on the floor, wall line to front: [x0, z0, x1, z1].
static func solid_box(at: Vector2, n: Vector2) -> PackedFloat64Array:
	var along := Vector2(-n.y, n.x).abs()
	var a := at - along * WIDE * 0.5
	var b := at + along * WIDE * 0.5 + n * (FACE + DEEP)
	return PackedFloat64Array([minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y)])

## A room's doorways: [the middle on the wall line, the way into the room].
static func _doorways(plan: Floor.FloorPlan, r: Floor.Room) -> Array:
	var out: Array = []
	var cs := float(plan.cell_size)
	for v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		for c in _side_cells(r, v):
			if _edge(plan, r.level, c, v) == Walls.DOOR:
				out.append([Vector2((c.x + 0.5 + v.x * 0.5) * cs, (c.y + 0.5 + v.y * 0.5) * cs), Vector2(-v.x, -v.y)])
	return out

## A point of the painting: `off` metres along it from its middle, a hand off the wall.
static func paint_point(s: Dictionary, off: float) -> Vector3:
	var n: Vector2 = s["n"]
	var at: Vector2 = (s["at"] as Vector2) + n * (FACE + 0.05) + Vector2(n.y, -n.x) * off
	return Vector3(at.x, int(s["level"]) * Move.LEVEL_HEIGHT + PAINT_Y, at.y)

## Whether any doorway of room `room` sees any of the painting at spot `s`.
static func doorway_sees(plan: Floor.FloorPlan, room: int, s: Dictionary) -> bool:
	var level := int(s["level"])
	for r in plan.rooms:
		if r.id != room:
			continue
		for d: Array in _doorways(plan, r):
			var mid: Vector2 = d[0]
			var inward: Vector2 = d[1]
			var along := Vector2(-inward.y, inward.x)
			for k in range(-4, 5):
				var e := mid + inward * 0.05 + along * (k * 0.5 / 4.0)
				for y: float in [1.0, 1.65]:
					var eye := Sight.Point3.make(e.x, level * Move.LEVEL_HEIGHT + y, e.y, level)
					for off: float in [-PAINT_HALF, -PAINT_GAP, 0.0, PAINT_GAP, PAINT_HALF]:
						var q := paint_point(s, off)
						if Sight.has_line_of_sight(plan, eye, Sight.Point3.make(q.x, q.y, q.z, level)):
							return true
	return false

# --- what F works -------------------------------------------------------------------------------------

## The things that can be worked in this state, by number.
static func open_things(rec: Dictionary) -> Array[int]:
	var out: Array[int] = []
	match StringName(str(rec.get("state", ""))):
		&"shut":
			out = [0, 1, 2, HANDLE]
		&"stuck":
			out = [0, 1, 2]
		&"open":
			var taken := int((rec["n"] as Array)[3])
			if taken & 1 == 0:
				out.append(ENVELOPE)
			if taken & 2 == 0:
				out.append(CARTON)
	return out

## Where thing `i` of the cabinet is in the world.
static func thing_at(rec: Dictionary, i: int) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * THINGS[i]

## The thing a player looking from `eye` along yaw and pitch would work, or -1: of those in reach and in view, the nearest
## the middle of the view, across above all (the drums stand side by side). A stuck handle still counts as looked at, and
## is -1: F there does nothing, and never turns the drum beside it.
static func aimed(rec: Dictionary, eye: Vector3, yaw: float, pitch: float, slack := 0.0) -> int:
	var best := -1
	var best_off := INF
	var things := open_things(rec)
	var stuck := StringName(str(rec.get("state", ""))) == &"stuck"
	if stuck:
		things.append(HANDLE)
	for i in things:
		var off := _off_view(rec, i, eye, yaw, pitch, slack)
		if off < best_off:
			best = i
			best_off = off
	return -1 if stuck and best == HANDLE else best

## How far thing `i` is from the middle of the view (degrees, up and down counted a third), INF out of reach or view.
static func _off_view(rec: Dictionary, i: int, eye: Vector3, yaw: float, pitch: float, slack: float) -> float:
	var at := thing_at(rec, i)
	var d := at - eye
	# Only from in front of it.
	if (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (eye - at)).z < 0.05 or d.length() > REACH + slack:
		return INF
	var across := rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z))))
	var up := rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch))
	if across > VIEW_ACROSS + 40.0 * slack or up > VIEW_UP + 30.0 * slack:
		return INF
	return Vector2(across, up / 3.0).length()

## Whether the host takes an ask for thing `i` from a player whose body and view it has: it is there to be worked, and
## they stand before it, in reach (REACH_SLACK more than their screen asked) and about facing it, with no wall between.
static func may_work(rec: Dictionary, i: int, w: Api.Who, k: Api.Tick) -> bool:
	if not open_things(rec).has(i) or not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]):
		return false
	var at := thing_at(rec, i)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > REACH + REACH_SLACK or absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(75.0):
		return false
	var before := Basis(Vector3.UP, float(rec["yaw"])).inverse() * (Vector3(w.body.x, at.y, w.body.z) - at)
	return before.z > 0.0 and not Reach.refused(k, at, w.body)

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if StringName(rec["state"]) == &"paint":
		return
	var at := Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))
	if not bool(rec["k"]["solid"]):
		var n := Vector2(sin(float(rec["yaw"])), cos(float(rec["yaw"])))
		var b := solid_box(Vector2(at.x, at.z) - n * FACE, n)
		rec["k"]["solid"] = ask.solid(rec, 0, at.level, b[0], b[1], b[2], b[3])
	match StringName(rec["state"]):
		&"stuck":
			if k.t - float(rec["since"]) >= Settings.f(k.tuning, S_STUCK, STUCK) - 1e-9:
				ask.set_state(rec, &"shut")
		&"opening":
			if k.t - float(rec["since"]) >= OPEN - 1e-9:
				ask.set_state(rec, &"open")
	for w in k.players:
		if w.press < 0 or not may_work(rec, w.press, w, k):
			continue
		var nums: Array = rec["n"]
		match w.press:
			HANDLE:
				if _right(rec):
					ask.set_state(rec, &"opening")
					ask.cue(rec, &"open", at)
					ask.noise(rec, at, Settings.f(k.tuning, S_SCRAPE, SCRAPE_LOUD), w.id)
				else:
					ask.set_state(rec, &"stuck")
					ask.cue(rec, &"wrong", at)
					ask.noise(rec, at, Settings.f(k.tuning, S_BUZZ, BUZZ_LOUD), w.id)
			ENVELOPE:
				if ask.found(rec, w.id, Settings.f(k.tuning, S_PAY, PAY)):
					nums[3] = int(nums[3]) | 1
			CARTON:
				if ask.carton(rec, w.id):
					nums[3] = int(nums[3]) | 2
			_:
				nums[w.press] = (int(nums[w.press]) + 1) % PICTURES.size()

static func _right(rec: Dictionary) -> bool:
	var code: Array = rec["k"]["code"]
	for i in 3:
		if int((rec["n"] as Array)[i]) != int(code[i]):
			return false
	return true

## The test channel's `dangerstate`: the cabinet into any of its own states; the painting stays the painting.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	if StringName(rec["state"]) != &"paint" and state != &"paint":
		ask.set_state(rec, state)
