# What everyone shares who stands bent over somebody he caught (client/temp_bent.gd, client/orderly_bent.gd): whom he has,
# when he caught them by the host's time, and where they lie while nothing is between. It is read from the snapshots only,
# so every screen knows the same at the same host time, and one that joined SPAN_S ago agrees with the rest exactly.
extends RefCounted

const Rng = preload("res://sim/rng.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const BedBay = preload("res://sim/dangers/bed_bay.gd")

## Nothing moves before this on the bend's clock (s): the caught player's own scene (client/caught_scene.gd) is over.
const START_S := 1.25
## Where they lie counts over this long.
const SPAN_S := 1.6
## How high a player on the floor is looked at.
const LYING_Y := 0.3

## Whom he has, as the host says it, and the host time he caught them.
var victim := ""
var since := -INF
## Which row of a snapshot is his: the floor's resident, or the second of a pair.
var row := "orderly"

var _seen := {}   # a snapshot's host time -> [in open view, where: what `_way` makes of it, they lie there, he is bent]

## How high his eyes are, and where a player lies for him: two numbers, and whether he can turn to them at all.
func _eye_y() -> float:
	return 1.0

func _way(_o: Dictionary, _b: Move.Body) -> Vector2:
	return Vector2.ZERO

func _can_turn(_way_to: Vector2) -> bool:
	return true

## The mean over the last SPAN_S seconds, its middle counting most: [how long of it the way was open, of how
## long, where they lay then].
func _lately(host_t: float) -> Array:
	var sum := 0.0
	var open := 0.0
	var to := Vector2.ZERO
	for at: float in _seen.keys():
		var ago := (host_t - at) / SPAN_S
		if ago >= 1.0:
			_seen.erase(at)
		elif ago > 0.0:
			var w := 0.5 - 0.5 * cos(TAU * ago)
			sum += w
			if _seen[at][0]:
				open += w
				to += (_seen[at][1] as Vector2) * w
	return [open, sum, to / open] if open > 0.0 else [0.0, 1.0, Vector2.ZERO]

## Where they lay, whatever is between, over the same time but only since he bent down: [place, how much it counts] each, 1
## in all. So it is known from the first snapshot of the bend on, and is less than 1 once they lie there no more.
func _places(host_t: float) -> Array[Array]:
	var sum := 0.0
	var out: Array[Array] = []
	for at: float in _seen:
		var ago := (host_t - at) / SPAN_S
		if ago > 0.0 and ago < 1.0 and _seen[at][3]:
			var w := 0.5 - 0.5 * cos(TAU * ago)
			sum += w
			if _seen[at][2]:
				out.append([_seen[at][1], w])
	for lay in out:
		lay[1] = float(lay[1]) / sum
	return out

## A length from `a` to `b`, mostly short, now and then long.
static func _mostly_short(rng: RandomNumberGenerator, a: float, b: float) -> float:
	return lerpf(a, b, pow(rng.randf(), 2.2))

static func _side(rng: RandomNumberGenerator) -> float:
	return -1.0 if rng.randf() < 0.5 else 1.0

## The downed player of a snapshot whom its resident is bent over, and when he caught them: [id, host time] or [].
## The snapshot does not name them. It is the one caught when this bend began.
static func caught_in(snap: Dictionary, which := "orderly") -> Array:
	var o: Variant = snap.get(which)
	if not o is Dictionary or o.get("mode") != "bending" or not snap.get("downs") is Dictionary:
		return []
	var began := float(snap["ht"]) - float(o["animTime"])
	var best := []
	var off := 0.5
	for d: Dictionary in snap["downs"]["down"]:
		if d["by"] == "catch" and absf(float(d["at"]) - began) < off:
			off = absf(float(d["at"]) - began)
			best = [str(d["id"]), float(d["at"])]
	return best

## Takes one snapshot in: whether they lie in his open view in it, and where. Each is looked at once.
func note(snap: Dictionary, plan: Floor.FloorPlan) -> void:
	var at := float(snap["ht"])
	if _seen.has(at):
		return
	_seen[at] = [false, Vector2.ZERO, false, false]
	var o: Variant = snap.get(row)
	if not o is Dictionary or o.get("mode") != "bending" or plan == null:
		return
	_seen[at][3] = true
	for p: Dictionary in snap["players"]:
		if str(p["id"]) == victim and p["status"] == "down" and p.get("body") != null:
			var b: Move.Body = p["body"]
			var to := _way(o, b)
			_seen[at] = [b.level == int(o["level"]) and _can_turn(to) and _open_line(o, b, plan, snap.get("dangers")), to, b.level == int(o["level"]), true]
			return

## No wall, no shut door and no drawn bed curtain between his eyes and them.
func _open_line(o: Dictionary, b: Move.Body, plan: Floor.FloorPlan, dangers: Variant) -> bool:
	var level := int(o["level"])
	var from := Sight.Point3.make(float(o["x"]), float(o["y"]) + _eye_y(), float(o["z"]), level)
	var to := Sight.Point3.make(b.x, b.y + LYING_Y, b.z, level)
	if not Sight.has_line_of_sight(plan, from, to):
		return false
	var shut := DangerFx.from_block(dangers)
	if shut == null:
		return true
	var screens := {}
	for box: Array in BedBay.drawn_in((dangers as Dictionary).get("r", [])):
		screens[str(screens.size())] = box
	shut.screens = screens
	return not DangerFx.line_blocked(shut, level, from.x, from.z, to.x, to.z, float(plan.cell_size))
