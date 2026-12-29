# Two signatures (AX1): the Annex's required job (sim/assignment.gd). Not a danger: it rides on their base (sim/dangers.gd
# "extra", "every": on every Annex floor of a run with jobs, off otherwise).
#
# THE JOB. One form wants two stamps, at two desks far apart in the deep part of the floor. The first (desk ONE) wets a strip
# on it, which dries in the time the straight way to desk TWO takes at a walk, and SLACK more. Desk TWO only stamps when it is
# warm: that takes WARM seconds with somebody standing at it, and it is cold again when they leave. So with a friend waiting
# there the straight way does; whoever comes to a cold desk goes by the BLOTTER, close to desk TWO and off the straight way,
# which wets the strip again as often as they like. A form stamped twice is filed, for good.
#
# DESK6 (the run's solo_desk): on a floor that began with a crew of one (the count its pay is set for: Run.quota_crew) desk TWO
# is warm after WARM_ALONE seconds. Told once a floor, as the lift's doors open (a player admitted at the stop counts), and kept in
# desk TWO's own record: whoever joins or leaves later changes nothing before the next floor. Where the three stand and how long the
# strip lasts never ask for it.
#
# RECORDS a floor, from its seed, the same for every player:
#   desk ONE     state one. At its wall's face, yaw facing into the room, as the other two.
#   desk TWO     cold -> warming -> warm -> cold ... Warm stays while somebody stands there. n = [how long it takes to warm on
#                this floor (s)]: what every screen shows it by.
#   the blotter  state blotter.
#   the form     tray (in desk ONE's tray) -> carried -> lying (where its carrier fell or was taken; anybody takes it) ->
#                carried ... -> filed. It goes back into the tray when its carrier leaves the game, so it is never lost.
#                n = [SIGNED: 0 or 1, DRY_AT: host time, 0 unsigned, TOTAL: how long a wet strip lasts (s), WHO: tag() of the carrier].
#                It holds the job's rules; the desks and the blotter only stand there, and desk TWO warms.
#
# F asks with the inventory request "lock" and a number: ONE, TWO and BLOT are held (STAMP and WET seconds, Who.use), FORM is a press.
#
# Nobody hunts by any of this and it knows nothing of the resident: a stamp makes the noise a drawer does, as every noise here.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const Stamina = preload("res://sim/stamina.gd")
const Settings = preload("res://sim/settings.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Beds = preload("res://sim/dangers/bed_count.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")
const Reach = preload("res://sim/dangers/reach.gd")

const KIND := "signatures"
const S_SLACK := &"danger.signatures.slack"
const S_WARM := &"danger.signatures.warm"
const S_WARM_ALONE := &"danger.signatures.warm_alone"
const S_STAMP := &"danger.signatures.stamp"
const S_WET := &"danger.signatures.wet"
const S_LOUD := &"danger.signatures.loud"
const SLACK := 25.0
const WARM := 12.0
const WARM_ALONE := 6.0
const STAMP := 1.5
const WET := 1.0
const LOUD := 8.0

## None of the Annex's other things (sim/dangers/breakers.gd, 8 to 15).
const ONE := 0
const TWO := 1
const BLOT := 2
const FORM := 3
const STATES: Array[StringName] = [&"one", &"cold", &"warming", &"warm", &"blotter", &"tray", &"carried", &"lying", &"filed"]

## n of the form.
const SIGNED := 0
const DRY_AT := 1
const TOTAL := 2
const WHO := 3

## The desks' half width and depth out of the wall's face, and the blotter's stand.
const DESK_HALF := 0.60
const DESK_DEEP := 0.62
const BLOT_HALF := 0.30
const BLOT_DEEP := 0.40
## What a hand goes to, from the record: the stamp on a desk, the roller on the blotter.
const STAMP_AT := Vector3(0.12, 0.84, 0.36)
const BLOT_AT := Vector3(0.0, 1.02, 0.22)
const HAND := 1.5
const REACH_SLACK := 0.5
const TAKE_FROM := 1.6
const VIEW_ACROSS := 34.0
const VIEW_UP := 60.0
## Somebody stands at desk TWO within this of where its chair would be.
const AT_DESK := 1.5
const SEAT := 0.55
## Away from it no longer than this is still there; a hand off F no longer than this is still on it.
const AWAY := 0.5
const OFF := 0.2
## A strip that dried within this long before the stamp still takes it: a screen is a little behind the host.
const LATE := 0.25
## The blotter is offered once the strip has lost this much (s).
const WORN := 1.0
## A carrier the host has not heard from for this long has left: the form goes back.
const SILENT := 6.0

## Placement: the desks from this deep (0 at the lift, 1 at the far end, in steps on foot), else from the next.
const DEEP_FROM: Array[float] = [0.5, 0.42]
## The straight way between the desks (metres on foot).
const WAY := Vector2(44.0, 84.0)
## How much longer that way may be with every badge door shut (sim/dangers/badge_doors.gd: a red one stays shut for longer
## than a strip has to spare). The strip is made for the way that is always open.
const ROUND := 4.0
## Straight across they are at least this far apart: well past where people are together through a wall (sim/lonely.gd).
const ACROSS := 16.0
## What is left of a strip wetted at the blotter when desk TWO is warm and the stamp has come down, at a walk (s).
const SPARE := 2.0
## The way by the blotter is at least this much longer (metres).
const DETOUR := 8.0
const TRIES := 28
## Of so many places for the three the one with the fewest old arrows to it (sim/former_marks.gd); so few are taken at once.
const LOOKED_AT := 4
const FEW := 8
const ROOMS: Array[StringName] = [&"office", &"cubicles", &"meeting", &"copy", &"store", &"break"]

func kind_name() -> StringName:
	return &"signatures"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if p.plan == null or p.plan.place != &"annex" or p.lift_steps.is_empty():
		return none
	var far := 0
	for d in p.lift_steps:
		far = maxi(far, d)
	if far <= 0:
		return none
	var walk := {}
	for from: float in DEEP_FROM:
		var got := _three(p, from * far, p.rng.fork("desks:%d" % roundi(from * 100.0)), walk)
		if not got.is_empty():
			return _records(p, got)
	return none

## What a crew's desk TWO takes to warm. The places are chosen by it for everybody (_three).
static func warm_of(tuning: Settings.Values) -> float:
	return maxf(0.0, Settings.f(tuning, S_WARM, WARM))

## DESK6: what this floor's desk TWO takes: on a floor somebody began alone the shorter time, and never longer than a crew's.
static func warm_here(two: Dictionary, tuning: Settings.Values) -> float:
	var crew := warm_of(tuning)
	return minf(crew, maxf(0.0, Settings.f(tuning, S_WARM_ALONE, WARM_ALONE))) if bool((two["k"] as Dictionary).get("alone", false)) else crew

## How long a wet strip lasts for a straight way of `metres`.
static func strip_for(metres: float, tuning: Settings.Values) -> float:
	return metres / Stamina.WALK_SPEED * (1.0 + Settings.f(tuning, S_SLACK, SLACK) / 100.0)

## Desk ONE, desk TWO, the blotter and the metres between the desks, or [].
static func _three(p: Api.Place, from: float, rng: Api.Rng, walk: Dictionary) -> Array:
	var desks := _spots(p, from, DESK_HALF, DESK_DEEP)
	var stands := _spots(p, from * 0.8, BLOT_HALF, BLOT_DEEP)
	if desks.size() < 2 or stands.is_empty():
		return []
	var cs := float(p.plan.cell_size)
	var closed := closable(p.plan, p.taken)
	var left := desks.duplicate()
	var best: Array = []   # [the three, the arrows to them]
	var found := 0
	for _try in TRIES:
		if left.is_empty():
			break
		var two: Dictionary = left.pop_at(rng.int_in(0, left.size() - 1))
		var to_two := steps_from(p.plan, two["cell"], closed)
		var short := to_two if closed.is_empty() else Floor.distances_from(p.plan, two["cell"])
		var ones := desks.filter(func(s: Dictionary) -> bool:
			var way := to_two[Floor.pos_index(p.plan, s["cell"])] * cs
			return way >= WAY.x and way <= WAY.y and way - short[Floor.pos_index(p.plan, s["cell"])] * cs <= ROUND and int(s["room"]) != int(two["room"]) and _apart(p.plan, s, two))
		if ones.is_empty() or not _fits(p, two, walk):
			continue
		for _one in 3:
			if ones.is_empty():
				break
			var one: Dictionary = ones.pop_at(rng.int_in(0, ones.size() - 1))
			var way := to_two[Floor.pos_index(p.plan, one["cell"])] * cs
			var near := (strip_for(way, p.tuning) - warm_of(p.tuning) - Settings.f(p.tuning, S_STAMP, STAMP) - SPARE) * Stamina.WALK_SPEED
			if near <= 0.0 or not _fits(p, one, walk):
				continue
			var to_one := steps_from(p.plan, one["cell"], closed)
			var blots := stands.filter(func(s: Dictionary) -> bool:
				var i := Floor.pos_index(p.plan, s["cell"])
				return to_two[i] * cs <= near and (to_two[i] + to_one[i]) * cs >= way + DETOUR and not int(s["room"]) in [int(one["room"]), int(two["room"])])
			while not blots.is_empty():
				var blot: Dictionary = blots.pop_at(rng.int_in(0, blots.size() - 1))
				if _fits(p, blot, walk):
					var got := [one, two, blot, way]
					var recs: Array = p.taken.duplicate()
					for r in _records(p, got):
						r["kind"] = KIND
						recs.append(r)
					var arrows: int = load("res://sim/former_marks.gd").arrows(p.plan, recs, p.pieces).size()
					if best.is_empty() or arrows < int(best[1]):
						best = [got, arrows]
					found += 1
					if arrows <= FEW or found >= LOOKED_AT:
						return best[0]
					break
	return [] if best.is_empty() else best[0]

## The ways a badge door may shut, as steps_from takes them (one cell to the next, both ways).
static func closable(plan: Floor.FloorPlan, records: Array) -> Dictionary:
	var out := {}
	for r: Dictionary in records:
		if str(r["kind"]) == "badge_doors":
			var n: Array = r["n"]
			var a := Floor.pos_index(plan, Floor.Pos.make(int(r["level"]), int(n[0]), int(n[1])))
			var b := Floor.pos_index(plan, Floor.Pos.make(int(r["level"]), int(n[2]), int(n[3])))
			out[Vector2i(a, b)] = true
			out[Vector2i(b, a)] = true
	return out

## Floor.distances_from with the ways in `closed` shut.
static func steps_from(plan: Floor.FloorPlan, from: Floor.Pos, closed: Dictionary) -> PackedInt32Array:
	if closed.is_empty() or not Floor.is_walkable(plan, from.level, from.x, from.y):
		return Floor.distances_from(plan, from)
	var dist := PackedInt32Array()
	dist.resize(plan.width * plan.height * 2)
	dist.fill(-1)
	var adj := Floor.adjacency_of(plan)
	var queue := PackedInt32Array([Floor.pos_index(plan, from)])
	dist[queue[0]] = 0
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for k in range(adj.start[at], adj.start[at + 1]):
			var to := adj.list[k]
			if dist[to] == -1 and not closed.has(Vector2i(at, to)):
				dist[to] = dist[at] + 1
				queue.append(to)
	return dist

## Whether two people at the desks are apart for sure: far across, and neither sees the other.
static func _apart(plan: Floor.FloorPlan, a: Dictionary, b: Dictionary) -> bool:
	if int(a["level"]) != int(b["level"]):
		return true
	var pa := _seat(a)
	var pb := _seat(b)
	return pa.distance_to(pb) >= ACROSS and not Sight.has_line_of_sight(plan, _eye(a, pa), _eye(b, pb))

static func _seat(s: Dictionary) -> Vector2:
	return (s["at"] as Vector2) + (s["n"] as Vector2) * (Bay.FACE + DESK_DEEP + SEAT)

static func _eye(s: Dictionary, at: Vector2) -> Sight.Point3:
	return Sight.Point3.make(at.x, int(s["level"]) * Move.LEVEL_HEIGHT + 1.65, at.y, int(s["level"]))

## Every place on a wall for something `half` wide each way and `deep`, no nearer the lift than `from` steps.
static func _spots(p: Api.Place, from: float, half: float, deep: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := p.plan
	for r in plan.rooms:
		if not r.kind in ROOMS:
			continue
		var openings: Array[Vector2] = []
		for s in Lock.wall_spots(plan, r, half + 0.08, Bay.FACE + deep + 0.85, p.pieces, p.hides):
			if float(p.lift_steps[Floor.pos_index(plan, s["cell"])]) < from:
				continue
			if openings.is_empty():
				openings = Beds._openings(plan, r)
			s["box"] = box_of((s["at"] as Vector2) + (s["n"] as Vector2) * Bay.FACE, s["n"], half, deep)
			if _keeps_off(p, r, s["box"], openings):
				out.append(s)
	return out

## Clear of the ways in, the stairs, where the resident starts, and whatever else the floor has.
static func _keeps_off(p: Api.Place, r: Floor.Room, b: PackedFloat64Array, openings: Array[Vector2]) -> bool:
	var cs := float(p.plan.cell_size)
	for mid in openings:
		if Beds._from_box(b, mid) < Beds.DOOR_CLEAR:
			return false
	var start := p.plan.entity_start
	if start != null and start.level == r.level and Beds._from_box(b, Vector2((start.x + 0.5) * cs, (start.y + 0.5) * cs)) < 2.0:
		return false
	for st in p.plan.stairs:
		if Beds._from_box(b, Vector2((st.x + 0.5) * cs, (st.y + 0.5) * cs)) < 1.6:
			return false
	for t: Dictionary in p.taken:
		if int(t["level"]) == r.level and Beds._from_box(b, Vector2(float(t["x"]), float(t["z"]))) < 2.0:
			return false
		var fall: Array = t["k"].get("fall", [])
		if fall.size() == 3 and roundi(float(fall[2]) / Move.LEVEL_HEIGHT) == r.level and Beds._from_box(b, Vector2(float(fall[0]), float(fall[1]))) < 1.0:
			return false
	return true

## Whether every drawer of the room can still be opened and every corner of it walked to with this standing there. `walk`: room
## id -> [its ways in, its open floor, what is walked to, where its drawers are opened from], kept over the tries.
static func _fits(p: Api.Place, s: Dictionary, walk: Dictionary) -> bool:
	var id := int(s["room"])
	if not walk.has(id):
		for r in p.plan.rooms:
			if r.id == id:
				var ways := Beds._ways(p.plan, r)
				var open := Beds._open_floor(p, r)
				var before := Beds._walked(ways, open, [] as Array[Dictionary])
				walk[id] = [ways, open, before, Beds._work_spots(p, r, before)]
				break
	var w: Array = walk[id]
	var b: PackedFloat64Array = s["box"]
	var now := Beds._walked(w[0], w[1], [s] as Array[Dictionary])
	if (w[3] as Array).any(func(q: Vector2) -> bool: return Beds._spoiled(now, b, q)) or Beds._shuts_in(now, w[2], b):
		return false
	return Beds._reached(now, (s["at"] as Vector2) + (s["n"] as Vector2) * (Bay.FACE + 1.0))

## The box on the floor, wall line to front, in whole centimetres (bed_bay.gd whole_cm: the same on every screen).
static func box_of(face: Vector2, n: Vector2, half: float, deep: float) -> PackedFloat64Array:
	var along := Vector2(-n.y, n.x).abs()
	return Bay.whole_cm(face - n * Bay.FACE - along * half, face + n * deep + along * half)

static func _records(p: Api.Place, got: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append(Beds._record(got[0], &"one", [], {"laid": false}))
	var two := Beds._record(got[1], &"cold", [], {"laid": false, "seen": -1.0})
	if p.solo_desk:
		two["k"]["alone"] = p.crew == 1
	two["n"] = [snappedf(warm_here(two, p.tuning), 0.1)]
	out.append(two)
	out.append(Beds._record(got[2], &"blotter", [], {"laid": false}))
	var form := Beds._record(got[0], &"tray", [0, 0.0, snappedf(strip_for(got[3], p.tuning), 0.1), 0], {"home": [], "hold": null, "who": "", "at": null, "seen": -1.0, "way": got[3]})
	var tray := point_of(form, Vector3(-0.32, 0.0, 0.30))
	form["x"] = tray.x
	form["z"] = tray.z
	form["k"]["home"] = [tray.x, tray.y, tray.z, form["level"], form["yaw"]]
	out.append(form)
	return out

# --- what F works (the host and every screen) ----------------------------------------------------------------

## The job's records by what they are ({one, two, blot, form}) among `records` of any kind, or {}.
static func parts_of(records: Array) -> Dictionary:
	var out := {}
	for r: Dictionary in records:
		if str(r.get("kind", "")) == KIND:
			out[part_of(r)] = r
	return out if out.size() == 4 else {}

static func part_of(rec: Dictionary) -> String:
	match str(rec["state"]):
		"one":
			return "one"
		"cold", "warming", "warm":
			return "two"
		"blotter":
			return "blot"
	return "form"

## A player's mark on the form they carry: a number for the wire, the same on every machine.
static func tag(id: String) -> int:
	return 1 + id.hash() % 999983

static func signed(form: Dictionary) -> bool:
	return int((form["n"] as Array)[SIGNED]) == 1

## How long the strip stays wet yet at host time `t`.
static func wet_left(form: Dictionary, t: float) -> float:
	return maxf(0.0, float((form["n"] as Array)[DRY_AT]) - t) if signed(form) else 0.0

static func carried_by(form: Dictionary, id: String) -> bool:
	return str(form["state"]) == "carried" and int((form["n"] as Array)[WHO]) == tag(id)

static func point_of(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * local

static func thing_of(rec: Dictionary) -> int:
	return {"one": ONE, "two": TWO, "blot": BLOT, "form": FORM}[part_of(rec)]

static func aim_point(rec: Dictionary) -> Vector3:
	match part_of(rec):
		"blot":
			return point_of(rec, BLOT_AT)
		"form":
			return point_of(rec, Vector3(0, 0.05, 0))
	return point_of(rec, STAMP_AT)

## Whether F does something at this record for player `id` at host time `t`; `late`: how long ago the strip may have dried.
static func offered(rec: Dictionary, form: Dictionary, id: String, t: float, late := 0.0) -> bool:
	if form.is_empty():
		return false
	var mine := carried_by(form, id)
	match part_of(rec):
		"one":
			return str(form["state"]) == "tray" or (mine and (not signed(form) or wet_left(form, t) <= 0.0))
		"two":
			return mine and signed(form) and str(rec["state"]) == "warm" and wet_left(form, t - late) > 0.0
		"blot":
			return mine and signed(form) and wet_left(form, t) <= float((form["n"] as Array)[TOTAL]) - WORN
	return str(rec["state"]) == "lying"

## How long desk TWO still takes to be warm at host time `t`, if somebody stands at it from now on.
static func warm_left(two: Dictionary, t: float) -> float:
	match str(two["state"]):
		"warm":
			return 0.0
		"warming":
			return maxf(0.0, float((two["n"] as Array)[0]) - maxf(0.0, t - float(two["since"])))
	return float((two["n"] as Array)[0])

static func _placed(rec: Dictionary, from: Vector3, slack: float) -> bool:
	var at := aim_point(rec)
	var flat := Vector2(at.x - from.x, at.z - from.z).length()
	if part_of(rec) == "form":
		return flat <= TAKE_FROM + slack
	return flat <= HAND + slack and (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (from - at)).z > -0.1

## Whether a player looking so from `eye` has this record's thing before them.
static func looked_at(rec: Dictionary, eye: Vector3, yaw: float, pitch: float) -> bool:
	if not _placed(rec, eye, 0.0):
		return false
	var d := aim_point(rec) - eye
	var flat := Vector2(d.x, d.z).length()
	if flat < 0.35 and part_of(rec) == "form":
		return pitch < deg_to_rad(-35.0)
	return rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z)))) <= VIEW_ACROSS and rad_to_deg(absf(atan2(d.y, flat) - pitch)) <= VIEW_UP

## Whether the host takes an ask (or a hand kept there) from `w` for this record.
static func may_work(rec: Dictionary, form: Dictionary, w: Api.Who, k: Api.Tick, late := LATE) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]) or not offered(rec, form, w.id, k.t, late):
		return false
	var at := aim_point(rec)
	if not _placed(rec, Vector3(w.body.x, w.body.y, w.body.z), REACH_SLACK):
		return false
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > 0.5 and absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(80.0):
		return false
	return not Reach.refused(k, at + Vector3(0, 0.3, 0), w.body)

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var part := part_of(rec)
	if part == "form":
		_step_form(rec, k, ask)
		return
	var own: Dictionary = rec["k"]
	if not bool(own["laid"]):
		var yaw := float(rec["yaw"])
		var small := part == "blot"
		var b := box_of(Vector2(float(rec["x"]), float(rec["z"])), Vector2(roundf(sin(yaw)), roundf(cos(yaw))), BLOT_HALF if small else DESK_HALF, BLOT_DEEP if small else DESK_DEEP)
		own["laid"] = ask.solid(rec, 0, int(rec["level"]), b[0], b[1], b[2], b[3])
	if part == "two":
		_step_two(rec, k, ask)

## Desk TWO warms while anybody on their feet stands at it. Filed, it stays as it is.
static func _step_two(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var form: Dictionary = parts_of(k.records).get("form", {})
	if form.is_empty() or str(form["state"]) == "filed":
		return
	# DESK6: who is waiting at the stop is let in after the records are laid, up to the tick the doors open.
	if k.solo_desk and (k.phase == &"arriving" or k.floor_t == 0.0):
		rec["k"]["alone"] = k.crew == 1
	(rec["n"] as Array)[0] = snappedf(warm_here(rec, k.tuning), 0.1)
	if k.players.any(func(w: Api.Who) -> bool: return at_desk(rec, w, k)):
		rec["k"]["seen"] = k.t
	var there := k.t - float(rec["k"]["seen"]) <= AWAY + 1e-9 and float(rec["k"]["seen"]) >= 0.0
	match StringName(rec["state"]):
		&"cold":
			if there:
				ask.set_state(rec, &"warming")
				ask.cue(rec, &"on", _body_at(rec))
		&"warming":
			if not there:
				ask.set_state(rec, &"cold")
				ask.cue(rec, &"off", _body_at(rec))
			elif k.t - float(rec["since"]) >= warm_here(rec, k.tuning) - 1e-9:
				ask.set_state(rec, &"warm")
				ask.cue(rec, &"warm", _body_at(rec))
		&"warm":
			if not there:
				ask.set_state(rec, &"cold")
				ask.cue(rec, &"off", _body_at(rec))

static func at_desk(rec: Dictionary, w: Api.Who, k: Api.Tick) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]):
		return false
	var seat := point_of(rec, Vector3(0, 0, DESK_DEEP + SEAT))
	return Vector2(seat.x - w.body.x, seat.z - w.body.z).length() <= AT_DESK and not Reach.refused(k, point_of(rec, STAMP_AT) + Vector3(0, 0.3, 0), w.body)

static func _step_form(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if str(rec["state"]) == "filed":
		return
	var own: Dictionary = rec["k"]
	if str(rec["state"]) == "carried":
		_keep(rec, k, ask)
	var parts := parts_of(k.records)
	if parts.is_empty():
		return
	parts["form"] = rec
	for w in k.players:
		if w.press < ONE or w.press > FORM:
			continue
		var at: Dictionary = parts[["one", "two", "blot", "form"][w.press - ONE]]
		if own["hold"] != null and str(own["hold"][0]) == w.id:
			own["hold"] = null
		if own["hold"] != null or not may_work(at, rec, w, k):
			continue
		if w.press == FORM:
			_take(rec, w, k, ask)
			ask.cue(rec, &"take", w.body)
		else:
			own["hold"] = [w.id, k.t, k.t, w.press]
	if own["hold"] != null:
		_hold(rec, parts, k, ask)

## The carrier: where they are, or what becomes of the form without them.
static func _keep(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var w := k.who(str(own["who"]))
	if w != null and w.up:
		own["at"] = w.body
		own["seen"] = k.t
		return
	if w != null and not (w.down or w.out or w.pinned) and k.t - float(own["seen"]) < SILENT:
		return   # not heard from: a moment, or for good
	own["hold"] = null
	own["who"] = ""
	rec["n"][WHO] = 0
	var at: Move.Body = own["at"]
	if w == null or not (w.down or w.out or w.pinned) or at == null:
		_home(rec)
		ask.set_state(rec, &"tray")
		return
	rec["x"] = at.x
	rec["y"] = at.y
	rec["z"] = at.z
	rec["level"] = at.level
	ask.set_state(rec, &"lying")
	ask.cue(rec, &"drop", at)

## Back in desk ONE's tray, as it came: whoever takes it stamps it there anyway.
static func _home(rec: Dictionary) -> void:
	var home: Array = rec["k"]["home"]
	rec["x"] = home[0]
	rec["y"] = home[1]
	rec["z"] = home[2]
	rec["level"] = home[3]
	rec["yaw"] = home[4]
	rec["n"][SIGNED] = 0
	rec["n"][DRY_AT] = 0.0

static func _take(rec: Dictionary, w: Api.Who, k: Api.Tick, ask: Api.Asks) -> void:
	rec["k"]["who"] = w.id
	rec["k"]["at"] = w.body
	rec["k"]["seen"] = k.t
	rec["n"][WHO] = tag(w.id)
	ask.set_state(rec, &"carried")

static func _hold(rec: Dictionary, parts: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var h: Array = own["hold"]
	var w := k.who(str(h[0]))
	var at: Dictionary = parts[["one", "two", "blot"][int(h[3]) - ONE]]
	if w != null and w.use:
		h[2] = k.t
	# A hand that was on the stamp while the strip was wet stays good: the strip may run out under it.
	if w == null or not may_work(at, rec, w, k, LATE + k.t - float(h[1])) or k.t - float(h[2]) > OFF + 1e-9:
		own["hold"] = null
		return
	if not w.use or k.t - float(h[1]) < Settings.f(k.tuning, S_WET if int(h[3]) == BLOT else S_STAMP, WET if int(h[3]) == BLOT else STAMP) - 1e-9:
		return
	own["hold"] = null
	match int(h[3]):
		ONE:
			_take(rec, w, k, ask)
			_wet(rec, k)
			ask.cue(rec, &"stamp", _body_at(at))
			ask.noise(rec, _body_at(at), Settings.f(k.tuning, S_LOUD, LOUD), w.id)
		BLOT:
			_wet(rec, k)
			ask.cue(rec, &"wet", _body_at(at))
		TWO:
			own["who"] = ""
			rec["n"][WHO] = 0
			rec["x"] = float(at["x"])
			rec["y"] = float(at["y"])
			rec["z"] = float(at["z"])
			rec["level"] = int(at["level"])
			rec["yaw"] = float(at["yaw"])
			ask.set_state(rec, &"filed")
			ask.cue(rec, &"filed", _body_at(at))
			ask.noise(rec, _body_at(at), Settings.f(k.tuning, S_LOUD, LOUD), w.id)

static func _wet(rec: Dictionary, k: Api.Tick) -> void:
	rec["n"][SIGNED] = 1
	rec["n"][DRY_AT] = k.t + float(rec["n"][TOTAL])

static func _body_at(rec: Dictionary) -> Move.Body:
	var at := point_of(rec, Vector3(0, 0, 0.3))
	return Move.Body.make(at.x, at.z, int(rec["level"]), at.y)

## The test channel: only what the part can be, and the form only where nobody has to hold it.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	if part_of(rec) == "two" and state in [&"cold", &"warming", &"warm"] or part_of(rec) == "form" and state in [&"tray", &"filed"]:
		if state == &"tray":
			_home(rec)
		rec["k"]["who"] = "" if part_of(rec) == "form" else rec["k"].get("who", "")
		ask.set_state(rec, state)
