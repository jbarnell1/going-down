# Somebody who does the bed count (BC1; sim/dangers/bed_count.gd), one tick at a time. Not a test file: tests/prop_bed_count.gd
# and the crews of bots use it. It knows what a player's screen shows (a record's place, state and n, never its "k") and
# finds its way as every bot of these tests does.
extends RefCounted

const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Follow = preload("res://sim/follow.gd")
const Rules = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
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
	if job.is_empty() or bool(job["done"]):
		return false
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
	body = Follow.step_resident_walk(s.plan, walk, body, to, PACE * dt, RADIUS, solids if solids != null else Move.Solids.new())
	left_at = body
	var went := Vector2(body.x - was.x, body.z - was.z).length()
	metres += went
	if went > 0.001 and key != "":
		yaw = atan2(-(body.x - was.x), -(body.z - was.z))

## For tests about something else that ride on: the floor's job as if the crew had done it.
static func sign_off(s: Run.RunState) -> void:
	if s.dangers == null:
		return
	for r: Dictionary in s.dangers.records:
		if str(r["kind"]) == "bed_count" and Rules.is_register(r):
			r["n"] = (r["k"]["listed"] as Array).duplicate()
			r["state"] = &"done"
