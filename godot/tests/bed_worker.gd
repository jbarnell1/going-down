# Somebody who does the floor's required job (sim/assignment.gd), one tick at a time: the bed count (BC1; sim/dangers/bed_count.gd)
# or the two signatures (AX1; sim/dangers/signatures.gd, _sign below) or the missing piece (MP1; sim/dangers/track_gap.gd, _piece)
# or the ring test (RT1; sim/dangers/trunk_tags.gd, _ring). Not a test file: tests/prop_bed_count.gd
# and the crews of bots use it. It knows what a player's screen shows (a record's place, state and n, never its "k") and
# finds its way as every bot of these tests does.
extends RefCounted

const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Follow = preload("res://sim/follow.gd")
const Rules = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Sign = preload("res://sim/dangers/signatures.gd")
const Gap = preload("res://sim/dangers/track_gap.gd")
const Toys = preload("res://sim/dangers/playthings.gd")
const Tags = preload("res://sim/dangers/trunk_tags.gd")
const Line = preload("res://sim/dangers/wrong_address.gd")
const Stamina = preload("res://sim/stamina.gd")
const Assignment = preload("res://sim/assignment.gd")

const RADIUS := 0.3
const PACE := 2.4

## Reads the band from the foot of the bed (true) or from its side; steps back at the warning, or stands there.
var from_foot := false
var steps_back := true
## Voids every bed it has read in turn instead of the right one.
var guesses := false
var left_at: Move.Body = null
var walk: Follow.ResidentWalk = null
var goal_key := ""
var body: Move.Body
var yaw := 0.0
var press := -1
var use := false
## AX1: who it is ("": the only one who works), whether it only stands at the second desk, whether it goes there straight
## whatever the strip will last, whether it stamps the first time only when somebody is at the second, and how fast it walks.
var me := ""
var waits := false
var straight := false
var meets := false
var pace := PACE
## MP1: balls it sends before it goes to where they come out; how many it has sent, and what the gap was last.
var balls := 1
var _sent := 0
var _was := "open"
var _holding := 0.0
## How far it walked.
var metres := 0.0

## The bed to void by what has been read, or {}: of two bands with one number, the later day's.
static func false_bed(beds: Array) -> Dictionary:
	for a: Dictionary in beds:
		for b: Dictionary in beds:
			if int(a["n"][Rules.NUMBER]) > 0 and int(a["n"][Rules.NUMBER]) == int(b["n"][Rules.NUMBER]) and int(a["n"][Rules.DAY]) > int(b["n"][Rules.DAY]):
				return a
	return {}

static func spot(rec: Dictionary, x: float, z: float) -> Move.Body:
	var p := Rules.point_of(rec, Vector3(x, 0.0, z))
	return Move.Body.make(p.x, p.z, int(rec["level"]), p.y)

static func reading_spot(rec: Dictionary, foot: bool) -> Move.Body:
	return spot(rec, 0.0, Bay.DEEP + 0.36) if foot else spot(rec, (Bay.HALF + 0.42) * float(rec["n"][Rules.SIDE]), Rules.WRIST.z)

## What it does this tick from where it stands: sets body, yaw, press and use. True while there is something to do.
func step(s: Run.RunState, from: Move.Body, dt: float) -> bool:
	body = from
	press = -1
	var held := use
	use = false
	var job := Assignment.of_floor(s.dangers)
	if job.is_empty() or bool(job["done"]) or job["job"] == &"wrong_address":   # the Ward has ways of its own (whole_runs.gd _ward)
		return false
	if job["job"] == &"borrowed_light":
		return false   # the Reactor's crews do it themselves (sim/bot.gd)
	if job["job"] == &"signatures":
		pace = Stamina.WALK_SPEED if pace == PACE else pace
		_sign(s, job, dt, held)
		return true
	if job["job"] == &"track_gap":
		pace = Stamina.WALK_SPEED if pace == PACE else pace
		_piece(s, job, dt, held)
		return true
	if job["job"] == &"trunk_tags":
		pace = Stamina.WALK_SPEED if pace == PACE else pace
		_ring(s, job, dt, held)
		return true
	var reg: Dictionary = job["register"]
	var beds: Array = job["beds"]
	if str(reg["state"]) == "closed":
		if _go(s, spot(reg, 0.0, 0.9), "register", dt):
			_face(Rules.aim_point(reg, Rules.REGISTER))
			press = Rules.REGISTER
		return true
	for b: Dictionary in beds:
		if str(b["state"]) in ["stir", "rise"] and Vector2(b["x"] - from.x, b["z"] - from.z).length() < 4.0 and int(b["level"]) == from.level:
			_face(Rules.wrist_of(b))
			if steps_back:
				# Back past the foot of the bed, still looking at it.
				var side := signf(Rules.local_of(b, Vector3(from.x, from.y, from.z)).x)
				_step_to(s, spot(b, side * 0.95 if side != 0.0 else 0.0, Bay.DEEP + 0.8), "", dt)
			return true
	var target := false_bed(beds)
	if guesses:
		for b: Dictionary in beds:
			if int(b["n"][Rules.MARK]) == Rules.BAND_READ:
				target = b
				break
	if not target.is_empty() and int(target["n"][Rules.MARK]) == Rules.BAND_READ:
		if _go(s, spot(target, 0.0, Bay.DEEP + 0.6), "void%d" % int(target["id"]), dt):
			_face(Rules.aim_point(target, Rules.thing_of(target, true)))
			# While the stamp is stuck the hand is off; then it is put there afresh.
			if str(reg["state"]) != "jam":
				_hold(Rules.thing_of(target, true), held)
		return true
	var next := {}
	var near := INF
	for b: Dictionary in beds:
		if int(b["n"][Rules.MARK]) == Rules.UNREAD:
			var d := Vector2(b["x"] - from.x, b["z"] - from.z).length() + (0.0 if int(b["level"]) == from.level else 60.0) + 0.1 * int(b["n"][Rules.PLATE])
			if goal_key == "read%d" % int(b["id"]):
				d = -1.0
			if d < near:
				near = d
				next = b
	if next.is_empty():
		return true
	if _go(s, reading_spot(next, from_foot), "read%d" % int(next["id"]), dt):
		_face(Rules.wrist_of(next))
		if str(next["state"]) == "drawn":
			press = Rules.thing_of(next)
		else:
			_hold(Rules.thing_of(next), held)
	return true

## The two signatures: the form from its tray or the floor, the first stamp, then desk TWO, by the blotter unless the strip
## lasts until that desk is warm.
func _sign(s: Run.RunState, job: Dictionary, dt: float, held: bool) -> void:
	var form: Dictionary = job["form"]
	var two: Dictionary = job["two"]
	var seat := spot(two, 0.0, Sign.DESK_DEEP + Sign.SEAT)
	var mine := str(form["state"]) == "carried" and (me == "" or Sign.carried_by(form, me))
	if waits or str(form["state"]) == "carried" and not mine:
		if _go(s, seat, "seat", dt):
			_face(Sign.aim_point(two))
		return
	if str(form["state"]) == "lying":
		var at := Move.Body.make(form["x"], form["z"], int(form["level"]), form["y"])
		if _go(s, at, "form", dt) or at.level == body.level and Vector2(at.x - body.x, at.z - body.z).length() < 1.0:
			_face(Sign.aim_point(form))
			press = Sign.FORM
		return
	if not mine or not Sign.signed(form):
		if _go(s, spot(job["one"], 0.0, Sign.DESK_DEEP + Sign.SEAT), "one", dt):
			_face(Sign.aim_point(job["one"]))
			if not meets or str(two["state"]) != "cold":
				_hold(Sign.ONE, held)
		return
	var left := Sign.wet_left(form, s.t)
	if goal_key == "two" and (left > 0.0 or held):
		if _go(s, seat, "two", dt):
			_face(Sign.aim_point(two))
			if str(two["state"]) == "warm" and (left > 0.0 or held):
				_hold(Sign.TWO, held)
		return
	if straight and goal_key == "one" and left > 0.0:
		_go(s, seat, "two", dt)
		return
	if left > float(form["n"][Sign.TOTAL]) - Sign.WORN and goal_key == "blot":
		_go(s, seat, "two", dt)
		return
	if _go(s, spot(job["blot"], 0.0, Sign.BLOT_DEEP + 0.5), "blot", dt):
		_face(Sign.aim_point(job["blot"]))
		_hold(Sign.BLOT, held)

## The missing piece: a ball down the track, to the flap for the elbow, back, the elbow in, and a ball again.
func _piece(s: Run.RunState, parts: Dictionary, dt: float, held: bool) -> void:
	var gap: Dictionary = parts["gap"]
	var elbow: Dictionary = parts["elbow"]
	var state := str(gap["state"])
	if state != _was and state in ["run", "last"]:
		_sent += 1
	_was = state
	# A hold the host broke off (a count began) is begun afresh.
	_holding = _holding + dt if held else 0.0
	if _holding > 3.0:
		_holding = 0.0
		return
	var mine := str(elbow["state"]) == "carried" and (me == "" or Gap.carried_by(elbow, me))
	if mine or state in ["fitted", "last"]:
		if not _knows("toy", parts):
			_wander(s, dt)
			return
		var thing := Gap.FIT if state in ["open", "run"] else Gap.BALL
		if _go(s, _stand(gap, thing), "fit" if thing == Gap.FIT else "ball", dt):
			_face(Gap.aim_point(gap, thing))
			if state != "last" and state != "run":
				_hold(thing, held)
	elif str(elbow["state"]) != "carried" and _knows("elbow", parts):
		if _go(s, _stand(elbow, Gap.TAKE), "elbow", dt):
			_face(Gap.aim_point(elbow, Gap.TAKE))
			press = Gap.TAKE
	elif _knows("toy", parts) and _sent < balls:
		if _go(s, _stand(gap, Gap.BALL), "ball", dt):
			_face(Gap.aim_point(gap, Gap.BALL))
			if state == "open":
				_hold(Gap.BALL, held)
	elif state != "run" or not _knows("toy", parts):   # (while a ball runs it stands and listens)
		_wander(s, dt)

## Whether it can go straight to a thing: the elbow once its balls have shown where it is, or where somebody dropped it.
func _knows(what: String, parts: Dictionary) -> bool:
	return what == "toy" or str(parts["elbow"]["state"]) == "lying" or _sent >= balls and str(parts["gap"]["state"]) != "run"

func _wander(_s: Run.RunState, _dt: float) -> void:
	pass

static func _stand(rec: Dictionary, thing: int) -> Move.Body:
	if str(rec["state"]) == "lying":
		return Move.Body.make(rec["x"], rec["z"], int(rec["level"]), rec["y"])
	var n := Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"])))
	var at := Gap.aim_point(rec, thing)
	var out := Vector3(at.x - float(rec["x"]), 0, at.z - float(rec["z"])).dot(n)
	at += n * (0.95 - out)
	return Move.Body.make(at.x, at.z, int(rec["level"]), rec["y"])

## The ring test: strikes the trunks in order, reads each gauge it stands at once its needle has swung, and hangs the tag where the
## pointer stands in the marked part. `reads`: what it has read itself, by number.
var reads := {}

static func trunk_spot(s: Run.RunState, rec: Dictionary) -> Move.Body:
	return Move.body_at_cell(s.plan, Move.cell_of(s.plan, Move.Body.make(rec["x"], rec["z"], 0, 0.0)))

func read_gauges(trunks: Array) -> void:
	for r: Dictionary in trunks:
		if str(r["state"]) == "read" and Vector2(r["x"] - body.x, r["z"] - body.z).length() <= Tags.REACH:
			reads[int(r["n"][Tags.NUMBER])] = int(r["n"][Tags.SWING])

## Which of the three is hollow by what has been read ({}: not known yet): the one in the marked part, or the only one not read.
func hollow_of(trunks: Array) -> Dictionary:
	var left := trunks.filter(func(r: Dictionary) -> bool: return not reads.has(int(r["n"][Tags.NUMBER])) or int(reads[int(r["n"][Tags.NUMBER])]) >= Tags.MARKED)
	for r: Dictionary in left:
		if reads.has(int(r["n"][Tags.NUMBER])) or (left.size() == 1 and str(r["state"]) != "quiet"):
			return r
	return {}

func _ring(s: Run.RunState, job: Dictionary, dt: float, held: bool) -> void:
	var trunks: Array = job["trunks"]
	read_gauges(trunks)
	var at := hollow_of(trunks)
	if at.is_empty():
		var quiet := trunks.filter(func(r: Dictionary) -> bool: return str(r["state"]) == "quiet")
		var unread := trunks.filter(func(r: Dictionary) -> bool: return str(r["state"]) != "quiet" and not reads.has(int(r["n"][Tags.NUMBER])))
		at = quiet[0] if unread.is_empty() or (not quiet.is_empty() and not waits) else unread[0]
	if _go(s, trunk_spot(s, at), "tag%d" % int(at["n"][Tags.NUMBER]), dt):
		_face(Tags.point_of(at, Tags.GAUGE))
		if str(at["state"]) != "struck":
			_hold(Tags.thing_of(at), held)

func _hold(thing: int, held: bool) -> void:
	use = true
	if not held:
		press = thing

func _face(at: Vector3) -> void:
	if Vector2(at.x - body.x, at.z - body.z).length() > 0.01:
		yaw = atan2(-(at.x - body.x), -(at.z - body.z))

func _go(s: Run.RunState, to: Move.Body, key: String, dt: float) -> bool:
	if body.level == to.level and Vector2(to.x - body.x, to.z - body.z).length() <= 0.12:
		goal_key = key
		return true
	_step_to(s, to, key, dt)
	return false

func _step_to(s: Run.RunState, to: Move.Body, key: String, dt: float) -> void:
	# A new way for a new goal, and when something else (running from the resident) has moved it since its last step.
	if key != "" and key != goal_key or walk == null or left_at == null or left_at.level != body.level or Vector2(left_at.x - body.x, left_at.z - body.z).length() > 0.3:
		walk = Follow.ResidentWalk.new()
	goal_key = key
	var solids := Run.solids_in(s)
	var was := body
	body = Follow.step_resident_walk(s.plan, walk, body, to, pace * dt, RADIUS, solids if solids != null else Move.Solids.new())
	left_at = body
	var went := Vector2(body.x - was.x, body.z - was.z).length()
	metres += went
	if went > 0.001 and key != "":
		yaw = atan2(-(body.x - was.x), -(body.z - was.z))

## Who of a crew works the job this tick: whoever carries the two signatures' form or the missing piece, else `first`.
static func on_job(s: Run.RunState, first: String) -> String:
	var job := Assignment.of_floor(s.dangers)
	if job.has("form") and str(job["form"]["state"]) == "carried":
		for p in s.players:
			if p.status == &"ok" and Sign.carried_by(job["form"], p.id):
				return p.id
	if job.has("elbow") and str(job["elbow"]["state"]) == "carried":
		for p in s.players:
			if p.status == &"ok" and Gap.carried_by(job["elbow"], p.id):
				return p.id
	return first

## For tests about something else that ride on: the floor's job as if the crew had done it.
static func sign_off(s: Run.RunState) -> void:
	if s.dangers == null:
		return
	for r: Dictionary in s.dangers.records:
		if str(r["kind"]) == "bed_count" and Rules.is_register(r):
			r["n"] = (r["k"]["listed"] as Array).duplicate()
			r["state"] = &"done"
		elif str(r["kind"]) == Sign.KIND and Sign.part_of(r) == "form":
			r["state"] = &"filed"
		elif str(r["kind"]) == Gap.KIND and Gap.part_of(r) in ["gap", "elbow"]:
			r["state"] = &"whole" if Gap.part_of(r) == "gap" else &"set"
		elif str(r["kind"]) == "playthings" and Toys.gapped(r):
			(r["n"] as Array).resize(5)   # and nobody is paid for it
		elif str(r["kind"]) == Tags.KIND and bool(r["k"]["hollow"]):
			r["state"] = &"hung"
		elif str(r["kind"]) in [Line.KIND, "borrowed_light"]:
			r["state"] = &"done"
