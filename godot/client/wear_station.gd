# WEAR4: the Reactor's station when a crew comes back to it (floors 14 and 21): its green paint has let go of the walls,
# concrete has come off down to its steel, water has run, and what grows there has got into the walls. The first time it
# is as it always was, the second time worn, the third time wrecked. Looks only: no rule, no sound, no light, nothing
# solid, and not one triangle more (the floor has none to spare): the walls', floors' and ceilings' own materials are
# told how worn they are (`wear` in client/station_surface.gdshader), and the gallery's wired glass is starred with cracks
# (client/wire_glass.gdshader), thin enough to see through as before. On a first visit nothing at all is set.
#
# As they were: the desk, the switchboards, every gauge, valve, screen, prop and lamp (none of them is in these
# materials); and the wall round whatever has to be read or used on it: the lift's doorway, the landing's hooks and time
# cards, the cassette's table, the fuse's cabinet and every lettered plate (`wear_calm`). A place where the fuse may lie
# or a danger may be is never kept whole: a clean patch there would give it away.
extends RefCounted

const Places = preload("res://sim/places.gd")

## The whole of it, on or off: false gives every station the look of its first visit.
const ON := true
## For tests and pictures only: a step put in the place of the floor's own (0 none, 1, 2); -1 as the floor says.
static var forced := -1

## The spheres the shader holds.
const CALM := 16
const META := &"wear_station"
## How far the wall is whole round each (m); the shader lets the wear in from two thirds of it out.
const ROUND := {"sill": 2.0, "lockers": 1.5, "time_cards": 1.5, "plinth": 1.3, "cabinet": 1.7, "sign": 1.1}

static func step(depth: int) -> int:
	if not ON:
		return 0
	return forced if forced >= 0 else clampi(Places.cycle_of(depth) - 1, 0, 2)

## The one call, when the station is drawn (client/station_view.gd _dress).
static func build(view: Node3D) -> void:
	var level: Level = view.get("lv")
	var worn := step(int(level.plan.get("depth", 0)))
	if worn == 0:
		return
	var calm := calm_of(view)
	if calm.size() > CALM:
		push_error("wear: %d places to keep whole, the shader holds %d" % [calm.size(), CALM])
	var all := PackedVector4Array()
	for i in CALM:
		all.append(calm[i] if i < calm.size() else Vector4.ZERO)
	var x := absi(hash("wear_station:%s" % str(level.plan.get("seed", ""))))
	var at := Vector2(float(x % 193), float((x / 193) % 211))
	for m in materials(view):
		m.set_shader_parameter("wear", float(worn))
		m.set_shader_parameter("wear_at", at)
		m.set_shader_parameter("wear_calm", all)
	var glass: ShaderMaterial = view.get("mat_glass")
	glass.set_shader_parameter("wear", float(worn))
	glass.set_shader_parameter("wear_at", at)
	view.set_meta(META, {"step": worn, "calm": calm})

static func materials(view: Node3D) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for name: String in ["mat_wall_c", "mat_wall_g", "mat_floor", "mat_ceil"]:
		out.append(view.get(name))
	return out

## [x, y, z, how far] of what the wall must be whole round.
static func calm_of(view: Node3D) -> Array[Vector4]:
	var at := {"sill": [], "lockers": [], "time_cards": [], "plinth": [], "cabinet": []}
	var name_of := {"locker": "lockers", "time_card": "time_cards"}
	for p: Dictionary in view.get("placed"):
		var key: String = name_of.get(str(p.kind), str(p.kind))
		if at.has(key):
			(at[key] as Array).append(p.at)
	var out: Array[Vector4] = []
	for key: String in at:
		# Things of a kind side by side share one; the hooks and the cards stand either side of the landing.
		var left: Array = (at[key] as Array).duplicate()
		while not left.is_empty():
			var row: Array = left.filter(func(p: Vector3) -> bool: return p.distance_to(left[0]) < ROUND[key])
			var mid := Vector3.ZERO
			for p: Vector3 in row:
				mid += p / float(row.size())
				left.erase(p)
			var storey := floorf((mid.y + 0.1) / 3.2) * 3.2
			out.append(Vector4(mid.x, storey + 1.35, mid.z, ROUND[key]))
	var level: Level = view.get("lv")
	for l: Label3D in level.find_children("*", "Label3D", true, false):
		var p := Vector3.ZERO
		var n: Node = l
		while n != level and n is Node3D:
			p = (n as Node3D).transform * p
			n = n.get_parent()
		var held := false
		for c in out:
			held = held or Vector3(c.x, c.y, c.z).distance_to(p) < c.w * 0.5
		if not held:
			out.append(Vector4(p.x, p.y, p.z, ROUND.sign))
	return out
