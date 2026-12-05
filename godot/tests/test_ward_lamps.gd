# WARD1: no lamp hangs in the air on the Hanging Ward. The owner, 2 Dec, after the live build: "Floating lights in
# ward". Each room's lamp (client/ward/view.gd _lamp) was a glowing box 2.45 m up with nothing holding it. Now it is a
# small iron lantern on a chain that reaches what is drawn over it (a slab or the roof). Checked on the view as built,
# homes on and off: every light in a house has its lantern, the lantern's glass is where the light is, its chain runs
# unbroken from the lantern's cap up to a height where a drawn box of the house is, over the lamp. The light itself is
# not moved, brightened or widened (the per-mesh light limit, tests/test_light_pairs.gd).
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Ward = preload("res://sim/ward/state.gd")
const GustsView = preload("res://client/dangers/gusts_view.gd")

static func _view(seed_value: int, homes: bool) -> View:
	var opts := Layout.options(null)
	if homes:
		opts["homes"] = 1
	var view := View.new(seed_value, Vector3.ZERO, Layout.to_wire(opts))
	view.own_hud = false
	view.own_camera = false
	view.own_environment = false
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	return view

## Every drawn box under a house's root that is not a lantern, in the root's frame.
static func _drawn(root: Node3D) -> Array[AABB]:
	var out: Array[AABB] = []
	var inv := root.global_transform.affine_inverse()
	for mi: Node in root.find_children("*", "MeshInstance3D", true, false):
		if mi.get_parent().has_meta(&"lamp_at"):
			continue
		var m := mi as MeshInstance3D
		out.append((inv * m.global_transform) * m.get_aabb())
	return out

## What is wrong with one lamp of a house, or "".
static func _fault(light: OmniLight3D, lanterns: Array[Node], drawn: Array[AABB]) -> String:
	var lantern: Node3D = null
	for n: Node in lanterns:
		if (n.get_meta(&"lamp_at", Vector3.INF) as Vector3).is_equal_approx(light.position):
			lantern = n
	if lantern == null:
		return "no lantern at %s" % str(light.position)
	var glass := false
	var iron: Array[AABB] = []
	for mi: Node in lantern.get_children():
		for part: Array in mi.get_meta(&"parts", []):
			var box: AABB = (part[0] as Transform3D) * (part[1] as AABB)
			if String(mi.name) == "bulb" and box.grow(0.01).has_point(light.position):
				glass = true
			elif String(mi.name) == "iron":
				iron.append(box)
	if not glass:
		return "no glowing glass round the light at %s" % str(light.position)
	var top := float(lantern.get_meta(&"hung_from", NAN))
	if is_nan(top):
		return "nothing over the lamp at %s to hang it from" % str(light.position)
	# The iron climbs without a gap from the glass to the top.
	var reach := light.position.y
	var grew := true
	while grew:
		grew = false
		for box in iron:
			if box.position.y <= reach + 0.005 and box.end.y > reach + 0.001 \
					and absf(box.get_center().x - light.position.x) < 0.1 and absf(box.get_center().z - light.position.z) < 0.1:
				reach = box.end.y
				grew = true
	if reach < top - 0.005:
		return "the chain at %s stops at %.2f, short of %.2f" % [str(light.position), reach, top]
	var probe := Vector3(light.position.x, top + 0.01, light.position.z)
	for box in drawn:
		if box.grow(0.005).has_point(probe):
			return ""
	return "the chain at %s ends at %.2f under nothing drawn" % [str(light.position), top]

func test_every_house_lamp_hangs_from_something(t: T) -> void:
	for row: Array in [[8143, true], [26, true], [190057, true], [273673180, false], [26, false]]:
		var view := _view(int(row[0]), bool(row[1]))
		var faults: Array[String] = []
		var lamps := 0
		for i in view.houses.size():
			var root: Node3D = view.houses[i].root
			var lanterns: Array[Node] = root.get_children().filter(func(n: Node) -> bool: return n.has_meta(&"lamp_at"))
			var drawn := _drawn(root)
			for light: Node in root.find_children("*", "OmniLight3D", true, false):
				lamps += 1
				var why := _fault(light as OmniLight3D, lanterns, drawn)
				if why != "":
					faults.append("house %d: %s" % [i, why])
		t.check(lamps >= 8, "seed %d homes %s: the houses have their lamps (%d)" % [row[0], row[1], lamps])
		t.check(faults.is_empty(), "seed %d homes %s: every house lamp hangs from something drawn over it: %s" % [row[0], row[1], str(faults.slice(0, 5))])
		view.queue_free()

func test_the_lamps_are_where_they_were(t: T) -> void:
	# Looks only: the lights keep their height, colour, energy and range.
	var view := _view(8143, true)
	var bad: Array[String] = []
	for house: Dictionary in view.houses:
		for light: Node in (house.root as Node3D).find_children("*", "OmniLight3D", true, false):
			var l := light as OmniLight3D
			var y := fposmod(l.position.y, 3.05)
			if not (is_equal_approx(y, 2.45) and is_equal_approx(l.light_energy, 0.84) and is_equal_approx(l.omni_range, 4.5) and l.light_color == Color("#ffc381")):
				bad.append("%s %.2f %.2f %.2f" % [str(l.position), y, l.light_energy, l.omni_range])
	t.check(bad.is_empty(), "every room lamp is 2.45 m over its floor, energy 0.84, range 4.5, as before: %s" % str(bad.slice(0, 4)))
	view.queue_free()

## The walkways' storm lanterns (client/dangers/gusts_view.gd, the gusts are on every Ward): each hangs from its bar by a
## chain thick enough to see at the game's 480x270 view (4 cm across or more, seen from one side) that runs unbroken from the bar to the
## lantern's hood, and the bar's two poles stand on the deck.
func test_every_walkway_lantern_hangs_from_its_bar(t: T) -> void:
	for homes: bool in [false, true]:
		var opts := Layout.options(null)
		if homes:
			opts["homes"] = 1
		var ward := Ward.new(8143, opts)
		var view: Node3D = GustsView.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(view)
		var rec := {"id": 0, "kind": "gusts", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "calm", "since": 0.0, "n": [40.0, 2.5, 3.0, 0, 1.0]}
		view.call("build", rec, {"ward": ward, "place": "ward"})
		var faults: Array[String] = []
		var lanterns: Array = view.get("_lanterns")
		for l: Dictionary in lanterns:
			var pivot: Node3D = l.pivot
			var deck: Vector3 = l.deck
			var bar_y := pivot.global_position.y
			var hood_top := bar_y - GustsView.HANGER
			# What is thick enough to see, in world space: the eye, the chain and the hood.
			var iron: Array[AABB] = []
			for mi: Node in pivot.get_children():
				var m := mi as MeshInstance3D
				var box := m.global_transform * m.get_aabb()
				if maxf(box.size.x, box.size.z) >= 0.04:
					iron.append(box)
			var reach := hood_top - 0.05
			var grew := true
			while grew:
				grew = false
				for box in iron:
					if box.position.y <= reach + 0.005 and box.end.y > reach + 0.001:
						reach = box.end.y
						grew = true
			if reach < bar_y - 0.01:
				faults.append("%s: the chain seen stops %.2f m under the bar" % [pivot.name, bar_y - reach])
			var poles := (pivot.get_parent() as Node3D).find_children("LanternPole*", "MeshInstance3D", false, false)
			if poles.size() != 2:
				faults.append("%s: %d poles" % [pivot.name, poles.size()])
			for p: Node in poles:
				var pb := (p as MeshInstance3D).global_transform * (p as MeshInstance3D).get_aabb()
				if pb.position.y > deck.y + 0.05 or pb.end.y < bar_y - 0.05:
					faults.append("%s: a pole from %.2f to %.2f, the deck at %.2f and the bar at %.2f" % [pivot.name, pb.position.y, pb.end.y, deck.y, bar_y])
		t.check(lanterns.size() >= 4, "homes %s: the walkways have their lanterns (%d)" % [homes, lanterns.size()])
		t.check(faults.is_empty(), "homes %s: every walkway lantern hangs on a chain you can see from a bar on two poles standing on the deck: %s" % [homes, str(faults.slice(0, 4))])
		view.queue_free()

## ROUGH1: the walkway lantern's chain was a 4.5 by 1.4 cm iron link, near black: from 6 m under a pixel of the
## game's 480 x 270 picture, lost in the Ward's dark. Each link is now at least 1.5 pixels across its face and
## 0.9 across its edge at 8 m (the game's 70 degree view), and its steel shows without any light on it: it glows
## faintly with the lantern's warmth, most at the hood. Nothing else on the Ward is brighter for it.
func test_the_walkway_lantern_chain_reads_from_8_m(t: T) -> void:
	var px_at_8 := 2.0 * 8.0 * tan(deg_to_rad(70.0 * 0.5)) / 270.0
	var ward := Ward.new(8143, Layout.options(null))
	var view: Node3D = GustsView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	var rec := {"id": 0, "kind": "gusts", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "calm", "since": 0.0, "n": [40.0, 2.5, 3.0, 0, 1.0]}
	view.call("build", rec, {"ward": ward, "place": "ward"})
	var faults: Array[String] = []
	var links := 0
	var lanterns: Array = view.get("_lanterns")
	for l: Dictionary in lanterns:
		var pivot: Node3D = l.pivot
		var low := INF
		var high := -INF
		for mi: Node in pivot.get_children():
			# The links: the pivot's boxes one CHAIN_LINK long (Godot renames all but the first "ChainLink").
			var m := mi as MeshInstance3D
			if m == null or not (m.mesh is BoxMesh) or not is_equal_approx((m.mesh as BoxMesh).size.y, GustsView.CHAIN_LINK):
				continue
			links += 1
			var size := (m.mesh as BoxMesh).size
			var face := maxf(size.x, size.z) / px_at_8
			var edge := minf(size.x, size.z) / px_at_8
			if face < 1.5 or edge < 0.9:
				faults.append("%s: a link %.1f by %.1f px at 8 m" % [pivot.name, face, edge])
			var mat := m.material_override as StandardMaterial3D
			var glow := 0.0
			if mat != null and mat.emission_enabled:
				glow = mat.emission.get_luminance() * mat.emission_energy_multiplier
			if glow < 0.35:
				faults.append("%s: a link glows %.2f unlit" % [pivot.name, glow])
			if mat == null or mat.albedo_color.get_luminance() < Color("#6e5546").get_luminance():
				faults.append("%s: a link darker than the gantry's rust" % pivot.name)
			elif m.position.y < -0.4:
				low = minf(low, glow)
			else:
				high = maxf(high, glow)
		if is_finite(low) and is_finite(high) and low <= high:
			faults.append("%s: the chain is not brightest by the lantern (%.2f low, %.2f high)" % [pivot.name, low, high])
	t.check(lanterns.size() >= 4 and links >= 4 * lanterns.size(), "the walkways' lanterns have their chains (%d lanterns, %d links)" % [lanterns.size(), links])
	t.check(faults.is_empty(), "every link reads at 8 m: %s" % str(faults.slice(0, 4)))
	view.queue_free()
