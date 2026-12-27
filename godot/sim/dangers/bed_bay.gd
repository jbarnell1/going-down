# A bed bay of the bed count (BC1, sim/dangers/bed_count.gd): how large it is and what its drawn curtain hides. Pure
# numbers and no other file, so the host's sight (sim/dangers/effects.gd), the screens and the rules use the very same box.
#
# A bay stands with its head against a wall: x to the right as somebody at its foot faces the wall's way out (the record's
# yaw), z out of the wall's face. The bed is inside it and the curtain hangs just round the bed on three sides, so nobody
# can stand between the two: the whole box is solid, drawn or not, and only what can be SEEN through it changes.
extends RefCounted

## Half the bay's width and its depth from the wall's face (metres).
const HALF := 0.62
const DEEP := 2.16
## A wall's face from its wall line.
const FACE := 0.07
## The curtain: its hem and its rail over the floor.
const HEM := 0.28
const RAIL := 2.24
const KIND := "bed_count"
## The state of a bay whose curtain is drawn round it.
const DRAWN := "drawn"

## The bay's box on the floor, wall line to curtain: [x0, z0, x1, z1]. (`x`, `z`): the record's own place on the wall's face.
static func box(x: float, z: float, yaw: float) -> PackedFloat64Array:
	var n := Vector2(roundf(sin(yaw)), roundf(cos(yaw)))
	var along := Vector2(-n.y, n.x).abs()
	var a := Vector2(x, z) - n * FACE - along * HALF
	var b := Vector2(x, z) + n * DEEP + along * HALF
	return whole_cm(a, b)

## The box from corner to corner in whole centimetres, as the network carries it (net/pose.gd q2): the host and every
## screen walk round the very same box, to the last digit.
static func whole_cm(a: Vector2, b: Vector2) -> PackedFloat64Array:
	var out := PackedFloat64Array([minf(a.x, b.x), minf(a.y, b.y), maxf(a.x, b.x), maxf(a.y, b.y)])
	for i in 4:
		out[i] = floorf(out[i] * 100.0 + 0.5) / 100.0
	return out

## The boxes nothing is seen through, as [level, x0, z0, x1, z1], from the records of a world's "dangers" block.
static func drawn_in(records: Array) -> Array:
	var out: Array = []
	for r: Variant in records:
		if r is Dictionary and str(r.get("kind", "")) == KIND and str(r.get("state", "")) == DRAWN:
			var b := box(float(r["x"]), float(r["z"]), float(r["yaw"]))
			out.append([int(r["level"]), b[0], b[1], b[2], b[3]])
	return out
