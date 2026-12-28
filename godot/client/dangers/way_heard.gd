# MP1: where a sound that calls somebody to it is heard from (the missing piece's clap, rattle and knocks,
# client/dangers/track_gap_view.gd). A straight line through a floor or a wall often points away from the way on foot: at the
# marble run it does by more than 45 degrees on most floors, and whoever followed it stood before a wall. So while anything
# solid is between, a sound comes from the first opening on the way to it, from as far off as that way is long; with nothing
# between, from where it is.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Move = preload("res://sim/move.gd")

const EAR := 1.65

static func _level(y: float) -> int:
	return 1 if y >= Move.LEVEL_HEIGHT else 0

static func _sees(plan: Floor.FloorPlan, a: Vector3, b: Vector3) -> bool:
	return Sight.has_line_of_sight(plan, Sight.Point3.make(a.x, a.y, a.z, _level(a.y)), Sight.Point3.make(b.x, b.y, b.z, _level(b.y)))

static func _cell(plan: Floor.FloorPlan, at: Vector3) -> Floor.Pos:
	var x := floori(at.x / plan.cell_size)
	var y := floori(at.z / plan.cell_size)
	var level := _level(at.y)
	# (On the stairs an ear is over the upper floor before its feet are.)
	return Floor.Pos.make(level if Floor.is_walkable(plan, level, x, y) else 1 - level, x, y)

## The way on foot between two places, cell by cell, at the height of an ear. Empty if there is none.
static func way(plan: Floor.FloorPlan, from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c in Floor.find_path(plan, _cell(plan, from), _cell(plan, to)):
		var b := Move.body_at_cell(plan, c)
		out.append(Vector3(b.x, b.y + EAR, b.z))
	return out

## Where an ear hears what sounds at `at`.
static func heard(plan: Floor.FloorPlan, ear: Vector3, at: Vector3) -> Vector3:
	if plan == null or not ear.is_finite() or _sees(plan, ear, at):
		return at
	var steps := way(plan, ear, at)
	if steps.size() < 2:
		return at
	var k := 1
	while k + 1 < steps.size() and _sees(plan, ear, steps[k + 1]):
		k += 1
	var to := Vector3(steps[k].x - ear.x, 0.0, steps[k].z - ear.z)
	return ear + to.normalized() * (to.length() + float(plan.cell_size) * (steps.size() - 1 - k))

## MP1c: how far off (m) something on the other storey is heard to be straight through the floor: as far as it is, and what the
## floor takes. INF on the same storey. For whoever stands under it, where the way there is long: it is louder there than its
## way says, and dull, so that it can be told to be on the other storey; where to go, the way still says (heard).
const SLAB := 20.0
static func through(ear: Vector3, at: Vector3) -> float:
	return ear.distance_to(at) + SLAB if ear.is_finite() and _level(ear.y) != _level(at.y) else INF

## How much louder the left ear has a sound at `at` than the right (dB), as the engine pans it for two speakers.
static func lead(ear: Vector3, yaw: float, at: Vector3, strength: float) -> float:
	var to := Vector2(at.x - ear.x, at.z - ear.z).normalized()
	var right := to.dot(Vector2(cos(yaw), -sin(yaw)))
	var loose := 1.0 - strength * float(ProjectSettings.get_setting("audio/general/3d_panning_strength", 0.5))
	var f := (1.0 - loose * loose) / (1.0 + loose * loose)
	return 10.0 * log(maxf(1e-6, 1.0 - right * f) / maxf(1e-6, 1.0 + right * f)) / log(10.0)
