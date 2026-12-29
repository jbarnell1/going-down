# The missing piece (MP1): the Playroom's required job (sim/assignment.gd). Not a danger: it rides on their base
# (sim/dangers.gd "extra", "every": on every Playroom of a run with jobs, off otherwise).
#
# THE JOB. One of the floor's marble runs (sim/dangers/playthings.gd) has a gap: its third wheel, the elbow the ball goes
# round by, is gone. A ball sent down runs to the gap, falls into a chute there, knocks its way through the climbing frame
# and comes out far off, where a flap of the track's colour jumps, and claps again and again: the elbow lies in that flap's tray.
# Whoever brings it back and fits it sends a ball again; it runs the whole track, the bell rings, and the job is done.
# It takes the place of that toy's first stage: the toy is not worked before (Toys.gapped), and its stage pays when the bell
# rings, as it would have. So a floor's toys hold what they always held.
#
# RECORDS a floor, from its seed, the same for every player, in this order (each reads the one before it):
#   the gap      stands exactly where its toy does (that is what binds them). open -> run (a ball on its way) -> open ... ->
#                fitted -> last (the ball that gets through) -> whole, for good. Times count from `since`: FALLEN, ARRIVED, THROUGH.
#   the flap     on a wall, yaw facing out of it. still -> swing (since: when the ball came; on every screen it claps on by that
#                time) -> still, once the elbow is out of its tray or `swing` seconds are over. An empty tray calls nobody.
#   the elbow    home (in the flap's tray) -> carried -> lying (where its carrier was found, fell, left the game, or last stood
#                before they got into the lift) -> carried ... -> set. n = [tag() of who has it; lying: 1 while somebody sits in a
#                hide by it (HUSHED), else 0]. Never lost: it lies only where somebody stood, and calls from there.
#
# F asks with the inventory request "lock" and a number: BALL, FIT and HAND are held (PUSH, SET and HAND_FOR seconds, Who.use),
# TAKE is a press.
#
# HAND TO HAND (MP1c, MP1d). Whoever stands within arm's reach of its carrier can take it from them, so nobody who stops playing
# keeps it from the crew. Whoever hides keeps it with them, and a friend who stands before that hide can take it out of there,
# without a sound, and the one inside stays hidden; but not in a count: then F before a hide only ever hides, and neither the ball
# nor the gap can be worked before the count is over. It does not go into the lift: it stays on the floor before it.
#
# WHAT IT COSTS. The ball that falls is a noise of `ball` in 100 of the Minder's bar, by the bar's own rule and blamed on who
# sent it, as every toy's (Asks.work); the last one is a toy's ball. While a count runs neither the ball nor the gap can be worked;
# a ball on its way lands. The elbow can be taken up at any time. Nothing here is told where the Minder is, and nothing here
# tells it anything: not that it is in a hide, nor that a friend takes it out of there.
#
# WHERE (place): any toy's kind of wall (Toys.spots_in: a hide near enough to run to in the time to hide, none at hand, off the
# doors, stairs and squeakers), on the frame's upper deck; where that has none, in one of the crawl dens below. Far from the lift
# and WAY from the toy on foot. The kind's name sorts after the toys', which must stand before it can choose one.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Seek = preload("res://sim/seek.gd")
const Reach = preload("res://sim/dangers/reach.gd")
const Toys = preload("res://sim/dangers/playthings.gd")

const KIND := "track_gap"
const S_BALL := &"danger.track_gap.ball"
const S_PUSH := &"danger.track_gap.push"
const S_SET := &"danger.track_gap.fit"
const S_SWING := &"danger.track_gap.swing"
const BALL_NOISE := 50.0
const PUSH := 0.8
const SET := 2.0
const SWING := 240.0

## None of the toys' things (0 to 10); 15 is the most a request may say.
const BALL := 11
const FIT := 12
const TAKE := 13
const HAND := 14
const STATES: Array[StringName] = [&"open", &"run", &"fitted", &"last", &"whole", &"still", &"swing", &"home", &"carried", &"lying", &"set"]

## Which of the track's four wheels is gone.
const WHEEL := 2
## Seconds from the push: the ball falls into the chute, comes out at the flap, and (through) rings the bell.
const FALLEN := Toys.RUN_IN + Toys.RUN_STEP * WHEEL + Toys.FALL
const ARRIVED := FALLEN + 3.9
const THROUGH := Toys.RUN_IN + Toys.RUN_STEP * 4

## Where the elbow lies in the flap's tray, from the flap's record.
const TRAY := Vector3(0.0, 0.92, 0.17)
const TAKE_FROM := 1.6
const REACH_SLACK := 0.5
## From a friend's hands: how long F is held; how much further off the host lets them be (a screen shows a friend where they were
## a moment ago); how far above or below, for the stairs; and where their hands are.
const HAND_FOR := 0.5
const HAND_SLACK := 1.0
const HAND_UP := 1.3
const HANDS := Vector3(0, 1.16, 0)
## Whoever sits in a hide this near to where it lies is not given away by its rattle on a friend's screen, nor kept from listening.
const BY_HIDE := 2.5
const HUSHED := 1
const EYE := 1.65
const VIEW_ACROSS := 34.0
const VIEW_UP := 60.0
## A hand off F no longer than this is still on it; a carrier the host has not heard from for SILENT has left.
const OFF := 0.2
const SILENT := 6.0

## Placement: the flap from this deep (0 at the lift, 1 at the far end, in steps on foot), else from the next.
const DEEP_FROM: Array[float] = [0.6, 0.45, 0.3, 0.15]
## From the toy to the flap, on foot (metres): at least, and at most, else the next.
const WAY := 20.0
const WAY_MOST: Array[float] = [48.0, 64.0]
## Where the upper deck has no place: the dens on the ground.
const BELOW: Array[StringName] = [&"den", &"nook"]

func kind_name() -> StringName:
	return &"track_gap"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if p.plan == null or p.place != &"playroom" or p.plan.landing == null:
		return none
	var runs := p.taken.filter(func(r: Dictionary) -> bool: return str(r["kind"]) == "playthings" and int(r["n"][0]) == Toys.MARBLE)
	if runs.is_empty():
		return none
	var far := 0
	for d in p.lift_steps:
		far = maxi(far, d)
	# The nearest to the lift first: that is the way in, and the flap is the way deeper.
	var off := func(r: Dictionary) -> Array: return [p.lift_steps[Floor.pos_index(p.plan, _cell_before(p.plan, r))], float(r["x"]), float(r["z"])]
	runs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return off.call(a) < off.call(b))
	var steps: Array[PackedInt32Array] = []
	for r: Dictionary in runs:
		steps.append(Floor.distances_from(p.plan, _cell_before(p.plan, r)))
	var spots := Toys.spots_in(p)
	# The nearest toy, if a flap for it is to be had anywhere; the places in the order of how good they are.
	for i in runs.size():
		for above: bool in [true, false]:
			for most: float in WAY_MOST:
				for from: float in DEEP_FROM:
					var good := spots.filter(func(s: Dictionary) -> bool:
						var way := steps[i][s["cell"]] * float(p.plan.cell_size)
						return p.lift_steps[s["cell"]] >= from * far and way >= WAY and way <= most and _fair(p.plan, s, above))
					if not good.is_empty():
						return _records(p.plan, runs[i], p.rng.pick(good))
	return none

static func _fair(plan: Floor.FloorPlan, s: Dictionary, above: bool) -> bool:
	if above:
		return int(s["level"]) == 1
	var c := int(s["cell"]) % (plan.width * plan.height)
	@warning_ignore("integer_division")
	return int(s["level"]) == 0 and BELOW.has(plan.rooms[Floor.room_id_at(plan, 0, c % plan.width, c / plan.width)].kind)

static func _cell_before(plan: Floor.FloorPlan, toy: Dictionary) -> Floor.Pos:
	return Move.cell_of(plan, Toys.before(toy))

static func _records(plan: Floor.FloorPlan, toy: Dictionary, s: Dictionary) -> Array[Dictionary]:
	var n: Vector2 = s["n"]
	var at: Vector2 = s["at"]
	var level := int(s["level"])
	var flap := {"x": at.x, "y": Move.feet_height(plan, level, at.x, at.y), "z": at.y, "level": level, "yaw": atan2(n.x, n.y), "state": &"still", "n": [], "k": {}}
	var elbow := flap.duplicate(true)
	elbow["state"] = &"home"
	elbow["n"] = [0]
	elbow["k"] = {"who": "", "at": null, "seen": -1.0, "hands": {}}
	return [{"x": toy["x"], "y": toy["y"], "z": toy["z"], "level": toy["level"], "yaw": toy["yaw"], "state": &"open", "n": [],
		"k": {"hold": null, "by": "", "fell": false}}, flap, elbow]

# --- what F works (the host and every screen) ----------------------------------------------------------------

static func part_of(rec: Dictionary) -> String:
	match str(rec["state"]):
		"still", "swing":
			return "flap"
		"home", "carried", "lying", "set":
			return "elbow"
	return "gap"

## The job's records by what they are ({gap, flap, elbow}) among `records` of any kind, or {}.
static func parts_of(records: Array) -> Dictionary:
	var out := {}
	for r: Dictionary in records:
		if str(r.get("kind", "")) == KIND:
			out[part_of(r)] = r
	return out if out.size() == 3 else {}

## A player's mark on the elbow they carry: a number for the wire, the same on every machine.
static func tag(id: String) -> int:
	return 1 + id.hash() % 999983

static func carried_by(elbow: Dictionary, id: String) -> bool:
	return str(elbow["state"]) == "carried" and int((elbow["n"] as Array)[0]) == tag(id)

## Whether it calls from where it lies.
static func calls(elbow: Dictionary) -> bool:
	return str(elbow["state"]) == "lying" and int((elbow["n"] as Array)[0]) != HUSHED

static func point_of(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * local

## Where the hand goes for a thing; `rec`: the gap's record, for TAKE the elbow's.
static func aim_point(rec: Dictionary, thing: int) -> Vector3:
	match thing:
		BALL:
			return Toys.thing_at(rec, Toys.LEVER)
		FIT:
			return Toys.thing_at(rec, Toys.PIECE + WHEEL)
	return point_of(rec, TRAY if str(rec["state"]) == "home" else Vector3(0, 0.08, 0))

## Whether F does something with a thing for player `id`, as the records stand.
static func offered(parts: Dictionary, thing: int, id: String) -> bool:
	if parts.is_empty():
		return false
	match thing:
		BALL:
			return str(parts["gap"]["state"]) in ["open", "fitted"]
		FIT:
			return str(parts["gap"]["state"]) == "open" and carried_by(parts["elbow"], id)
		TAKE:
			return str(parts["elbow"]["state"]) in ["home", "lying"]
		HAND:
			return str(parts["elbow"]["state"]) == "carried" and not carried_by(parts["elbow"], id)
	return false

static func _holder(parts: Dictionary, thing: int) -> Dictionary:
	return parts["elbow"] if thing in [TAKE, HAND] else parts["gap"]

## Whether somebody whose eye (or feet) are at `from` is where the thing is worked from.
static func _placed(rec: Dictionary, thing: int, from: Vector3, slack: float) -> bool:
	var at := aim_point(rec, thing)
	if Vector2(at.x - from.x, at.z - from.z).length() > (TAKE_FROM if thing == TAKE else Toys.REACH) + slack:
		return false
	return str(rec["state"]) == "lying" or (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (from - at)).z > 0.0

## Whether somebody whose feet are at `from` stands before the hide a friend sits in: where F would get them into it.
static func _at_opening(front: Vector3, from: Vector3, slack: float) -> bool:
	return Vector2(front.x - from.x, front.z - from.z).length() <= Seek.HIDE_REACH + slack and absf(front.y - from.y) <= HAND_UP

## Whether somebody whose feet are at `from` can reach the hands of a friend whose feet are at `to`.
static func _at_hand(to: Vector3, from: Vector3, slack: float) -> bool:
	return Vector2(to.x - from.x, to.z - from.z).length() <= TAKE_FROM + slack and absf(to.y - from.y) <= HAND_UP

## The thing a player `id` looking so from `eye` (on storey `level`) would work, or -1: the one nearest the middle of the view.
## `carrier`: the feet of the friend who has the elbow, as the screen draws them, or null; `front`: the spot before the hide that
## friend sits in, or null.
static func aimed(parts: Dictionary, id: String, eye: Vector3, level: int, yaw: float, pitch: float, carrier: Variant = null, front: Variant = null) -> int:
	var best := -1
	var best_off := INF
	for thing: int in [BALL, FIT, TAKE, HAND]:
		if not offered(parts, thing, id):
			continue
		var rec := _holder(parts, thing)
		if thing == HAND:
			var feet := eye - Vector3(0, EYE, 0)
			if not carrier is Vector3 or not (_at_opening(front, feet, 0.0) if front is Vector3 else _at_hand(carrier, feet, 0.0)):
				continue
		elif int(rec["level"]) != level or not _placed(rec, thing, eye, 0.0):
			continue
		var d: Vector3 = (carrier + HANDS if thing == HAND else aim_point(rec, thing)) - eye
		var flat := Vector2(d.x, d.z).length()
		var across := rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z))))
		var up := rad_to_deg(absf(atan2(d.y, flat) - pitch))
		if flat < 0.35 and (thing == HAND or str(rec["state"]) == "lying"):
			across = 0.0   # at their feet
		if across > VIEW_ACROSS or up > VIEW_UP:
			continue
		var off := Vector2(across, up).length()
		if off < best_off:
			best = thing
			best_off = off
	return best

## Whether the host takes an ask (or a hand kept there) from `w` for this thing.
static func may_work(parts: Dictionary, thing: int, w: Api.Who, k: Api.Tick) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null or not offered(parts, thing, w.id) or (k.counting and thing not in [TAKE, HAND]):
		return false
	if thing == HAND:
		return _may_hand(parts["elbow"], w, k)
	var rec := _holder(parts, thing)
	if w.body.level != int(rec["level"]) or not _placed(rec, thing, Vector3(w.body.x, w.body.y, w.body.z), REACH_SLACK):
		return false
	var at := aim_point(rec, thing)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > 0.5 and absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(80.0):
		return false
	return not Reach.refused(k, at + Vector3(0, 0.2, 0), w.body)

## From the hands of whoever has it, where the host has them now; out of a hide through its opening, and not in a count.
static func _may_hand(elbow: Dictionary, w: Api.Who, k: Api.Tick) -> bool:
	var other := k.who(str(elbow["k"]["who"]))
	if other == null or other.body == null:
		return false
	var to := Vector3(other.body.x, other.body.y, other.body.z)
	var from := Vector3(w.body.x, w.body.y, w.body.z)
	var through := to
	if other.hidden:
		through = Vector3(other.front.x, other.front.y, other.front.z)
		if k.counting or not _at_opening(through, from, REACH_SLACK):
			return false
	elif not _at_hand(to, from, HAND_SLACK):
		return false
	var d := Vector2(to.x - w.body.x, to.z - w.body.z)
	if d.length() > 0.5 and absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(80.0):
		return false
	return not Reach.refused(k, through + HANDS, w.body)

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var parts := parts_of(k.records)
	if parts.is_empty():
		return
	var part := part_of(rec)
	parts[part] = rec
	match part:
		"gap":
			_step_gap(rec, parts, k, ask)
		"flap":
			_step_flap(rec, parts, k, ask)
		"elbow":
			_step_elbow(rec, parts, k, ask)

func _step_gap(rec: Dictionary, parts: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var age := k.t - float(rec["since"])
	match StringName(rec["state"]):
		&"run":
			if age >= FALLEN - 1e-9 and not bool(own["fell"]):
				own["fell"] = true
				ask.cue(rec, &"fall", Toys.before(rec))
				Toys._loud(rec, k, ask, str(own["by"]), Settings.f(k.tuning, S_BALL, BALL_NOISE))
			if age >= ARRIVED - 1e-9:
				ask.set_state(rec, &"open")
		&"last":
			if age >= THROUGH - 1e-9:
				ask.set_state(rec, &"whole")
				ask.cue(rec, &"bell", Toys.before(rec))
				Toys._loud(rec, k, ask, str(own["by"]), Toys._num(k, "drop", Toys.DROP))
	for w in k.players:
		if own["hold"] != null and str(own["hold"][0]) == w.id and w.press >= 0:
			own["hold"] = null
		if own["hold"] == null and w.press in [BALL, FIT] and may_work(parts, w.press, w, k):
			# [who, since when, when their hand was last on it, what they are at]
			own["hold"] = [w.id, k.t, k.t, w.press]
	if own["hold"] == null:
		return
	var h: Array = own["hold"]
	var w := k.who(str(h[0]))
	if w != null and w.use:
		h[2] = k.t
	if w == null or not may_work(parts, int(h[3]), w, k) or k.t - float(h[2]) > OFF + 1e-9:
		own["hold"] = null
		return
	var fits := int(h[3]) == FIT
	if not w.use or k.t - float(h[1]) < Settings.f(k.tuning, S_SET if fits else S_PUSH, SET if fits else PUSH) - 1e-9:
		return
	own["hold"] = null
	if fits:
		ask.set_state(rec, &"fitted")
		ask.cue(rec, &"fit", Toys.before(rec))
		return
	own["by"] = w.id
	own["fell"] = false
	ask.set_state(rec, &"last" if str(rec["state"]) == "fitted" else &"run")
	ask.cue(rec, &"push", Toys.before(rec))

func _step_flap(rec: Dictionary, parts: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var gap: Dictionary = parts["gap"]
	var there := str(parts["elbow"]["state"]) == "home"
	# The gap was stepped just before: it is open again from the very tick its ball came out here.
	if there and bool(gap["k"]["fell"]) and str(gap["state"]) == "open" and float(gap["since"]) >= k.t - 1e-9:
		ask.set_state(rec, &"still")
		ask.set_state(rec, &"swing")
	elif str(rec["state"]) == "swing" and (not there or k.t - float(rec["since"]) >= Settings.f(k.tuning, S_SWING, SWING) - 1e-9):
		ask.set_state(rec, &"still")

func _step_elbow(rec: Dictionary, parts: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if str(rec["state"]) == "set":
		return
	if not str(parts["gap"]["state"]) in ["open", "run"]:
		_let_go(rec)
		ask.set_state(rec, &"set")
		return
	if str(rec["state"]) == "carried":
		_keep(rec, k, ask)
	if str(rec["state"]) == "lying":
		rec["n"][0] = HUSHED if k.players.any(_sits_by.bind(rec)) else 0
	for w in k.players:
		if (w.press == TAKE and may_work(parts, TAKE, w, k)) or _takes_over(rec, parts, w, k):
			var had := k.who(str(rec["k"]["who"]))
			rec["k"]["who"] = w.id
			rec["k"]["at"] = _floor_under(k, w.body, _body_at(rec) if str(rec["state"]) == "home" else rec["k"]["at"])
			rec["k"]["seen"] = k.t
			rec["k"]["hands"] = {}
			rec["n"][0] = tag(w.id)
			ask.set_state(rec, &"carried")
			if had == null or not had.hidden:   # out of a hide it goes without a sound
				ask.cue(rec, &"take", w.body)
			return

static func _sits_by(w: Api.Who, rec: Dictionary) -> bool:
	return w.hidden and w.body != null and w.body.level == int(rec["level"]) and Vector2(w.body.x - float(rec["x"]), w.body.z - float(rec["z"])).length() <= BY_HIDE

## Whether `w` has now held F long enough at the friend who carries it. Everybody's hold counts for itself (id -> [since when,
## when their hand was last on it]); the first to be done has it, and the others' are over.
static func _takes_over(rec: Dictionary, parts: Dictionary, w: Api.Who, k: Api.Tick) -> bool:
	var hands: Dictionary = rec["k"]["hands"]
	if w.press >= 0:
		hands.erase(w.id)
	if w.press == HAND:
		hands[w.id] = [k.t, k.t]
	if not hands.has(w.id):
		return false
	if w.use:
		hands[w.id][1] = k.t
	if not may_work(parts, HAND, w, k) or k.t - float(hands[w.id][1]) > OFF + 1e-9:
		hands.erase(w.id)
		return false
	return w.use and k.t - float(hands[w.id][0]) >= HAND_FOR - 1e-9

static func _let_go(rec: Dictionary) -> void:
	rec["k"]["who"] = ""
	rec["k"]["hands"] = {}
	rec["n"][0] = 0

## The floor under a body (also of one who jumps), or `other` where there is none.
static func _floor_under(k: Api.Tick, b: Move.Body, other: Move.Body) -> Move.Body:
	if k.plan == null:
		return b
	var c := Move.cell_of(k.plan, b)
	return Move.Body.make(b.x, b.z, b.level, Move.feet_height(k.plan, b.level, b.x, b.z)) if Floor.is_walkable(k.plan, c.level, c.x, c.y) else other

## The carrier: where they last stood on open floor (never the inside of a hide or of the lift). There the elbow stays when they
## are found, fall, leave the game or are not heard from, and, laid down quietly, when they are in the lift. In a hide they keep it.
static func _keep(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var w := k.who(str(own["who"]))
	if w != null and w.up:
		own["seen"] = k.t
		if w.hidden:
			return
		if not w.aboard:
			own["at"] = _floor_under(k, w.body, own["at"])
			return
	elif w != null and not (w.down or w.out or w.pinned) and k.t - float(own["seen"]) < SILENT:
		return
	var at: Move.Body = own["at"]
	_let_go(rec)
	rec["x"] = at.x
	rec["y"] = at.y
	rec["z"] = at.z
	rec["level"] = at.level
	ask.set_state(rec, &"lying")
	ask.cue(rec, &"lay" if w != null and w.up else &"drop", at)

static func _body_at(rec: Dictionary) -> Move.Body:
	var at := point_of(rec, Vector3(0, 0, 0.4))
	return Move.Body.make(at.x, at.z, int(rec["level"]), at.y)

## The test channel: only what the part can be, and the elbow only where nobody has to hold it.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	var made := {"state": state}
	if part_of(made) != part_of(rec) or state in [&"carried", &"lying"]:
		return
	if part_of(rec) == "elbow":
		_let_go(rec)
	ask.set_state(rec, state)
