# CL9: how many lamps each mesh of a floor meets, over many seeds and every place. The Compatibility renderer lights
# a mesh with at most `rendering/limits/opengl/max_lights_per_object` lamps of a kind (spots, omnis); a mesh that meets
# more loses the farthest, and which those are changes as a carried lamp comes and goes. This prints, per place and
# floor: how many floors have a mesh over the room (the limit less the slots kept for the crew's own lights), how many
# are over the limit itself, the worst count, the families of meshes over the room, and what the floor costs. The
# emergency lights are counted lit; a mesh drawn in an unshaded material (panels, glowing strips, the Annex's clocks)
# meets no lamp and is not counted.
# cut=0 leaves the patches uncut (client/lamp_cut.gd), as they were before.
# The counting is the test's own (tests/test_light_pairs.gd). No window.
#   godot --headless --path godot --script res://tools/lamp_survey.gd -- [seeds=25] [from=0] [places=ring,spine,...] [detail=1] [cut=0]
extends SceneTree

const Pairs = preload("res://tests/test_light_pairs.gd")

func _initialize() -> void:
	await process_frame  # the Ward builds itself once it is in the tree
	var seeds := 25
	var from := 0
	var detail := false
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		match a.get_slice("=", 0):
			"seeds": seeds = int(v)
			"from": from = int(v)
			"places": only = v.split(",")
			"cut": Level.LAMP_CUT.off = v == "0"
			"detail": detail = v == "1"
	var cap := int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object"))
	var room := cap - Pairs.HEADROOM
	print("lamps of a kind per mesh: the renderer's limit %d, room %d; %d seeds from %d" % [cap, room, seeds, from])
	for row: Array in Pairs.PLACES:
		var place: String = row[0]
		if not only.is_empty() and not only.has(place):
			continue
		for depth: int in row[1]:
			_place(place, depth, seeds if row[2] else 1, from, room, cap, detail)
	quit()

func _place(place: String, depth: int, seeds: int, from: int, room: int, cap: int, detail: bool) -> void:
	var over_room := 0
	var over_cap := 0
	var worst := {"spot": 0, "omni": 0}
	var by := {}
	var cost := {"nodes": 0, "draws": 0, "ms": 0.0}
	var lines := PackedStringArray()
	for i in range(from, from + seeds):
		var t0 := Time.get_ticks_usec()
		var floor_ := Pairs.built(place, "seed-%d" % i, depth)
		cost.ms += (Time.get_ticks_usec() - t0) / 1000.0
		_cost(floor_, cost)
		var top := 0
		for m: Dictionary in Pairs.meshes_met(floor_, true):
			if not Level.LAMP_CUT.lit(m.node):
				continue
			for kind: String in ["spot", "omni"]:
				var n: int = m[kind]
				worst[kind] = maxi(worst[kind], n)
				top = maxi(top, n)
				if n <= room:
					continue
				var fam := "%s (%ss)" % [family(str(m.name)), kind]
				var f: Array = by.get(fam, [0, 0])
				by[fam] = [f[0] + 1, maxi(f[1], n)]
				if detail:
					lines.append("    seed-%d: %d %ss on %s, box %s" % [i, n, kind, m.name, m.box])
		over_room += 1 if top > room else 0
		over_cap += 1 if top > cap else 0
		floor_.free()
	print("%s/%d: %d floors, over %d on %d, over %d on %d, worst %d spots %d omnis; mean %d nodes, %d draws, %d ms; %s" % [place, depth, seeds,
		room, over_room, cap, over_cap, worst.spot, worst.omni, cost.nodes / seeds, cost.draws / seeds, int(cost.ms / seeds), by])
	for l in lines:
		print(l)

## A mesh's family: its name without the storey, the patch and any number.
static func family(name: String) -> String:
	var parts := name.trim_prefix("@").rstrip("0123456789@").split("_")
	var out := PackedStringArray()
	for p in parts:
		if not p.trim_prefix("-").is_valid_int():
			out.append(p)
	return "_".join(out)

## Adds a floor's nodes and its draws (a mesh's surfaces; a batch is one draw a surface).
static func _cost(n: Node, cost: Dictionary) -> void:
	cost.nodes += 1
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		cost.draws += (n as MeshInstance3D).mesh.get_surface_count()
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
		cost.draws += (n as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
	for c in n.get_children():
		_cost(c, cost)
