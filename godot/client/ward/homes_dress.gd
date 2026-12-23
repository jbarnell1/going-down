# WH3: the Hanging Ward's homes dressed with real furniture (stage 2 of the homes; the run flag ward_homes). The owner
# approved the homes' defaults on 21 Nov ("Good with these defaults."): soot-stained brick staff housing, lived in and
# left, with eight modelled pieces (the range, the kitchen table, the dresser, the iron bed, the claw-foot bath, the
# long-case clock, the wash copper with its mangle, and a pram). This file only draws; no rule reads it.
#   - Every piece of furniture the rules place (sim/ward/house.gd furniture, solid to walkers and the arm) is drawn
#     inside its own rules box: one of the modelled pieces fitted to the box where there is one (assets_src/blender/
#     ward/build_ward_meshy.py made them small), and since WM1 (22 Dec) the plain ones too (a hearth, an armchair, coat
#     hooks, a stone sink, a chest of drawers, a shelf of tins, a toilet, lockers ...: assets_src/blender/ward/
#     build_ward.py), their long side to the room. A hide's piece (a bed, a table, a bath, a wardrobe) is drawn under
#     its hide node (client/ward/view.gd _hide_piece), so the camera inside sees out of it.
#   - Besides, a few things that are not solid, so they change no rule: pictures and a crockery shelf high on the
#     walls, rugs flat on the floor, and a pram stood against a hall wall. They keep out of every doorway's clear
#     approach (sim/ward/homes.gd approaches), the front door's leaf, the stairs, the windows, every piece of furniture,
#     every hide and the space in front of it (tests/prop_ward_homes_dress.gd also checks the arm's routes). The
#     pictures and the shelves are models too since WM2 (23 Dec): twelve pictures, without a word on any.
# All of it comes from the house's plan and one random stream of its own, "ward_homes_dress:<floor seed>:<house id>",
# which no rule draws from: the same on every screen, and the floor's own streams are untouched. (Which picture hangs in
# which place is a second such stream's, "ward_pictures:...".)
extends RefCounted

const House = preload("res://sim/ward/house.gd")
const Homes = preload("res://sim/ward/homes.gd")
const Hides = preload("res://sim/hides.gd")
const HidesView = preload("res://client/ward/hides_view.gd")
const WardSkin = preload("res://client/ward/skin.gd")

const DIR := "res://assets/ward/homes/"
## The modelled pieces: [file, size as built (x along its front, y up, z front to back; tests check the files agree),
## how it is fitted]. The front of every model faces +z. "fit": scaled alike on every axis to fit the box, each axis
## then allowed `stretch` times further towards the box; "fill": scaled to fill the box's floor, `top` metres tall.
const MODELS := {
	&"range": ["range.glb", Vector3(1.633, 1.902, 1.124), "fit"],
	&"table": ["table.glb", Vector3(1.903, 0.73, 0.921), "fill"],
	&"dresser": ["dresser.glb", Vector3(1.185, 1.903, 0.527), "fit"],
	&"bed": ["bed.glb", Vector3(1.178, 1.292, 1.908), "fill"],
	&"bath": ["bath.glb", Vector3(1.894, 0.863, 0.91), "fill"],
	&"clock": ["clock.glb", Vector3(0.646, 1.905, 0.458), "fit"],
	&"copper": ["copper.glb", Vector3(0.881, 1.161, 0.893), "fit"],
	&"mangle": ["mangle.glb", Vector3(1.016, 1.581, 0.606), "fit"],
	&"pram": ["pram.glb", Vector3(1.895, 1.883, 0.915), "fit"],
	# WM1 (22 Dec): the plain pieces, made by hand at their boxes' sizes (assets_src/blender/ward/build_ward.py).
	&"armchair": ["armchair.glb", Vector3(0.60, 0.90, 0.60), "fill"],
	&"hearth": ["hearth.glb", Vector3(1.20, 1.10, 0.42), "fill"],
	&"drawers": ["drawers.glb", Vector3(0.85, 0.90, 0.45), "fill"],
	&"cabinet": ["cabinet.glb", Vector3(1.00, 1.10, 0.45), "fill"],
	&"sideboard": ["sideboard.glb", Vector3(1.25, 1.00, 0.47), "fill"],
	&"shelf": ["shelf.glb", Vector3(1.05, 1.45, 0.36), "fill"],
	&"sink": ["sink.glb", Vector3(0.80, 0.85, 0.45), "fit"],
	&"toilet": ["toilet.glb", Vector3(0.45, 0.80, 0.47), "fill"],
	&"hooks": ["hooks.glb", Vector3(1.25, 1.80, 0.30), "fill"],
	&"desk": ["desk.glb", Vector3(0.98, 0.75, 0.72), "fill"],
	&"lockers": ["lockers.glb", Vector3(1.75, 1.80, 0.47), "fill"],
	&"workbench": ["workbench.glb", Vector3(1.92, 0.90, 0.70), "fill"],
	&"tool_wall": ["tool_wall.glb", Vector3(1.40, 2.00, 0.42), "fill"],
	&"coal_bin": ["coal_bin.glb", Vector3(0.85, 0.80, 0.62), "fill"],
	&"drying_rack": ["drying_rack.glb", Vector3(1.80, 1.80, 0.30), "fill"],
	&"under_stair": ["under_stair.glb", Vector3(1.95, 1.00, 1.06), "fill"],
	&"wardrobe": ["wardrobe.glb", Vector3(0.72, 2.00, 0.60), "fill"],
	&"wardrobe_wide": ["wardrobe_wide.glb", Vector3(1.42, 2.00, 0.45), "fill"],
	# WM2 (23 Dec): what hangs on the walls, by the same script. No words on any.
	&"picture_street": ["picture_street.glb", Vector3(0.56, 0.36, 0.035), "fit"],
	&"picture_roped": ["picture_roped.glb", Vector3(0.36, 0.44, 0.035), "fit"],
	&"picture_gang": ["picture_gang.glb", Vector3(0.50, 0.38, 0.035), "fit"],
	&"picture_couple": ["picture_couple.glb", Vector3(0.34, 0.44, 0.035), "fit"],
	&"picture_sea": ["picture_sea.glb", Vector3(0.56, 0.34, 0.035), "fit"],
	&"picture_fruit": ["picture_fruit.glb", Vector3(0.40, 0.34, 0.035), "fit"],
	&"picture_city": ["picture_city.glb", Vector3(0.44, 0.40, 0.035), "fit"],
	&"picture_child": ["picture_child.glb", Vector3(0.34, 0.30, 0.035), "fit"],
	&"picture_profile": ["picture_profile.glb", Vector3(0.32, 0.40, 0.035), "fit"],
	&"picture_moths": ["picture_moths.glb", Vector3(0.46, 0.34, 0.035), "fit"],
	&"picture_fern": ["picture_fern.glb", Vector3(0.32, 0.46, 0.035), "fit"],
	&"picture_light": ["picture_light.glb", Vector3(0.36, 0.46, 0.035), "fit"],
	&"china_a": ["china_a.glb", Vector3(0.90, 0.33, 0.20), "fit"],
	&"china_b": ["china_b.glb", Vector3(1.12, 0.33, 0.20), "fit"],
}
## Which model draws each kind of furniture, and how: [model, top (fill: metres; fit: the most it may stand above its
## box's floor; 0: as high as the box), stretch (fit), long axis of the model (fill: &"x" or &"z", laid along the box's longer side)].
## The bed's head and foot rails rise above its rules box (0.55 m, the mattress); the range's flue above its top, but
## not into the arm's path through a room (sim/ward/house.gd ARM_HEIGHT less sim/ward/arm.gd PALM_RADIUS, 1.07 m).
const DRAWN_BY := {
	&"range": [&"range", 1.0, 1.2, &""],
	&"stove": [&"range", 0.95, 1.2, &""],
	&"table": [&"table", 0.0, 0.0, &"x"],
	&"long_table": [&"table", 0.0, 0.0, &"x"],
	&"dresser": [&"dresser", 2.0, 1.2, &""],
	&"bed": [&"bed", 0.95, 0.0, &"z"],
	&"bath": [&"bath", 0.6, 0.0, &"x"],
	&"clock": [&"clock", 2.0, 1.6, &""],
	&"copper": [&"copper", 1.15, 1.2, &""],
	&"mangle": [&"mangle", 1.3, 1.2, &""],
	&"armchair": [&"armchair", 0.0, 0.0, &""],
	&"hearth": [&"hearth", 0.0, 0.0, &"x"],
	&"drawers": [&"drawers", 0.0, 0.0, &"x"],
	&"cabinet": [&"cabinet", 0.0, 0.0, &"x"],
	&"sideboard": [&"sideboard", 0.0, 0.0, &"x"],
	&"shelf": [&"shelf", 0.0, 0.0, &"x"],
	&"sink": [&"sink", 0.0, 1.35, &""],
	&"toilet": [&"toilet", 0.0, 0.0, &""],
	&"hooks": [&"hooks", 0.0, 0.0, &"x"],
	&"desk": [&"desk", 0.0, 0.0, &"x"],
	&"lockers": [&"lockers", 0.0, 0.0, &"x"],
	&"bench": [&"workbench", 0.0, 0.0, &"x"],
	&"tool_wall": [&"tool_wall", 0.0, 0.0, &"x"],
	&"coal_bin": [&"coal_bin", 0.0, 0.0, &"x"],
	&"drying_rack": [&"drying_rack", 0.0, 0.0, &"x"],
	&"under_stair": [&"under_stair", 0.0, 0.0, &"x"],
}
## A wardrobe wider than this across its doors (metres) is the wide one.
const WIDE_WARDROBE := 1.0
## A pram stands this tall (metres), against a hall wall: below the arm's path through a room (sim/ward/house.gd
## ARM_HEIGHT less the palm, sim/ward/arm.gd PALM_RADIUS).
const PRAM_TOP := 1.0
## The colour maps of the modelled pieces are darker than the Ward's photographs; drawn this much brighter.
const MODEL_GAIN := 1.15
## The hand-made pieces' (WM1) maps are painted as seen in daylight: held down to the houses' lamps, and to the old ones.
const PLAIN_TINT := Color(0.86, 0.80, 0.74)
const PLAIN: Array[StringName] = [&"armchair", &"hearth", &"drawers", &"cabinet", &"sideboard", &"shelf", &"sink", &"toilet", &"hooks", &"desk",
	&"lockers", &"workbench", &"tool_wall", &"coal_bin", &"drying_rack", &"under_stair", &"wardrobe", &"wardrobe_wide",
	&"picture_street", &"picture_roped", &"picture_gang", &"picture_couple", &"picture_sea", &"picture_fruit", &"picture_city", &"picture_child",
	&"picture_profile", &"picture_moths", &"picture_fern", &"picture_light", &"china_a", &"china_b"]
## The prints a house hangs from, HOUSE_SET of them and none twice, so no two houses look alike; the two there is only one of on a floor, each in a house
## of its own; and the crockery shelves.
const PICTURES: Array[StringName] = [&"picture_street", &"picture_roped", &"picture_couple", &"picture_sea", &"picture_fruit", &"picture_city",
	&"picture_profile", &"picture_moths", &"picture_fern", &"picture_light"]
const ONLY_ONE: Array[StringName] = [&"picture_child", &"picture_gang"]
const SHELVES: Array[StringName] = [&"china_a", &"china_b"]
const HOUSE_SET := 5
## The houses of a floor (sim/ward/layout.gd), one of which each picture of ONLY_ONE is in.
const HOUSES := 8
## A picture is stretched no more than this one way; it is passed over for a place it would fill less of; and bare wall
## is left round it in its place (metres), so none is jammed against a window's frame.
const PICTURE_STRETCH := 1.1
const PICTURE_FILLS := 0.55
const PICTURE_GAP := 0.03
## Inside pieces are not drawn from farther than this (metres; the homes design's frame-rate budget).
const FAR := 25.0
## The group every node this file adds is in.
const GROUP := &"ward_homes_dress"

## Wall things: pictures hang with their bottom at least this high (above the arm's path through a room, and above a
## walker's shoulders); the crockery shelf at this height.
const PICTURE_LOW := 1.5
const SHELF_Y := 1.98
## Floor things keep this far off every piece of furniture and every wall they are not stood against.
const GAP := 0.05
## A hide's view is kept clear of anything extra this far out from its eyes (metres).
const VIEW_REACH := 2.0
## Room kinds that get a rug, a crockery shelf, a pram.
const RUG_ROOMS := [&"parlour", &"bedroom", &"dining", &"bedsit", &"hall", &"landing"]
const SHELF_ROOMS := [&"kitchen"]
const PRAM_ROOMS := [&"hall"]
## How many places a thing is tried at before the room goes without it.
const TRIES := 40

static var _mesh_cache := {}

# ------------------------------------------------------------------------------------------------
# The plan: what stands where, from the house and its own stream. No node is made here.

## Every dressed thing of a home (house.gd with the homes): [{"kind", "what" (&"model" | &"built" | &"extra"),
## "piece" (index in fixture.furniture, or -1), "level", "room", "box" (AABB, local: where it is drawn), "yaw"
## (its front faces (sin yaw, 0, cos yaw)), and for a model "model", "at" (local: its base's middle), "scale"}].
## [] for a house without the homes.
static func plan(fixture: House, seed_value: int, house_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not fixture.homes():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = ("ward_homes_dress:%d:%d" % [seed_value, house_id]).hash()
	for i in fixture.furniture.size():
		out.append(_piece(fixture, i))
	for level in fixture.rooms_by_level.size():
		var keep := keep_out(fixture, level)
		var placed: Array[AABB] = []
		for room: Dictionary in fixture.rooms_by_level[level]:
			_extras(fixture, level, room, keep, placed, rng, out)
	_hang(out, seed_value, house_id)
	return out

## Which picture hangs in each picture's place, and which shelf on each shelf's: "model", "at" and "scale" (as a model's
## row has them). From streams of its own, so what is placed where is as it was before there were pictures to choose.
## Every room gets its first picture before any gets a second; a place left when the house has hung its set stays bare
## wall (its row has no model, and nothing is drawn).
static func _hang(rows: Array[Dictionary], seed_value: int, house_id: int) -> void:
	var first: Array[Dictionary] = []
	var second: Array[Dictionary] = []
	var rooms := {}
	for row in rows:
		if row.kind == &"crockery":
			var w := _across(row)
			var shelf := SHELVES[0]
			for name in SHELVES:
				if absf((MODELS[name][1] as Vector3).x - w) < absf((MODELS[shelf][1] as Vector3).x - w):
					shelf = name
			row.merge({"model": shelf, "at": _foot(row), "scale": Vector3(w / (MODELS[shelf][1] as Vector3).x, 1.0, 1.0)})
		elif row.kind == &"picture":
			var room := "%d %s" % [int(row.level), row.room]
			(second if rooms.has(room) else first).append(row)
			rooms[room] = true
	# The two there is one of on the floor, where they fit best.
	var floor_rng := RandomNumberGenerator.new()
	floor_rng.seed = ("ward_pictures:%d" % seed_value).hash()
	var house := floor_rng.randi_range(0, HOUSES - 1)
	for name in ONLY_ONE:
		if house == house_id and not first.is_empty():
			var best := first[0]
			for row in first:
				if _fills(name, row) > _fills(name, best):
					best = row
			_hang_one(name, best)
			first.erase(best)
		house = (house + floor_rng.randi_range(1, HOUSES - 1)) % HOUSES
	var rng := RandomNumberGenerator.new()
	rng.seed = ("ward_pictures:%d:%d" % [seed_value, house_id]).hash()
	var left: Array[StringName] = PICTURES.duplicate()
	for row: Dictionary in first + second:
		if left.size() <= PICTURES.size() - HOUSE_SET:
			break
		var from := rng.randi_range(0, left.size() - 1)
		var chosen := left[from]
		for k in left.size():
			var name := left[(from + k) % left.size()]
			if _fills(name, row) > _fills(chosen, row):
				chosen = name
			if _fills(chosen, row) >= PICTURE_FILLS:
				break
		left.erase(chosen)
		_hang_one(chosen, row)

static func _hang_one(name: StringName, row: Dictionary) -> void:
	var s := _picture_scale(name, row)
	row.merge({"model": name, "scale": s, "at": _foot(row) + Vector3.UP * ((row.box as AABB).size.y - (MODELS[name][1] as Vector3).y * s.y) * 0.5})

## A thing on a wall: how wide its place is, and the middle of the place's foot.
static func _across(row: Dictionary) -> float:
	var size := (row.box as AABB).size
	return size.x if is_zero_approx(sin(float(row.yaw))) else size.z

static func _foot(row: Dictionary) -> Vector3:
	var box: AABB = row.box
	return Vector3(box.get_center().x, box.position.y, box.get_center().z)

## A picture as large as its place allows, nearly its own shape; and how much of the place it then fills (0 to 1).
static func _picture_scale(name: StringName, row: Dictionary) -> Vector3:
	var size: Vector3 = MODELS[name][1]
	var x := (_across(row) - 2.0 * PICTURE_GAP) / size.x
	var y := ((row.box as AABB).size.y - 2.0 * PICTURE_GAP) / size.y
	var even := minf(x, y)
	return Vector3(minf(x, even * PICTURE_STRETCH), minf(y, even * PICTURE_STRETCH), 1.0)

static func _fills(name: StringName, row: Dictionary) -> float:
	var size: Vector3 = MODELS[name][1]
	var s := _picture_scale(name, row)
	return size.x * s.x * size.y * s.y / ((_across(row) - 2.0 * PICTURE_GAP) * ((row.box as AABB).size.y - 2.0 * PICTURE_GAP))

## Whether a row is a hide's piece, drawn under its hide's node (client/ward/view.gd _hide_piece) rather than by build():
## a bed, table, bath or wardrobe as its model.
static func in_hide(row: Dictionary) -> bool:
	return int(row.piece) >= 0 and Hides.WARD_SPEC.has(StringName(row.get("hide", "")))

## One piece of furniture, drawn inside its rules box. A hide's model is turned (of the ways its box allows) so that
## the camera inside it sees out of its open side (a bath's tap end, a bed's hanging sheet away from it).
static func _piece(fixture: House, i: int) -> Dictionary:
	var piece: Dictionary = fixture.furniture[i]
	var box: AABB = piece.box
	var kind := StringName(piece.kind)
	var room := _room_rect(fixture, int(piece.level), StringName(piece.room))
	var row := {"kind": kind, "piece": i, "level": int(piece.level), "room": StringName(piece.room),
		"hide": StringName(piece.get("hide", "")), "box": box}
	if kind == &"wardrobe" and Hides.WARD_SPEC.has(StringName(row.hide)):
		# WM1: its doors on the side the rules have a player look out of (client/ward/hides_view.gd), whichever that is.
		var out := HidesView.out_local(fixture, _hide_of(fixture, i))
		var across := box.size.z if out.x != 0.0 else box.size.x
		return _fit(row, box, [&"wardrobe_wide" if across > WIDE_WARDROBE else &"wardrobe", 0.0, 0.0, &""], atan2(out.x, out.z))
	if DRAWN_BY.has(kind):
		var how: Array = DRAWN_BY[kind]
		var yaws := _facings(box, room, StringName(how[3]), kind == &"bed")
		var fitted := _fit(row, box, how, yaws[0])
		if Hides.WARD_SPEC.has(StringName(row.hide)):
			var hide := _hide_of(fixture, i)
			for yaw: float in yaws:
				var maybe := _fit(row, box, how, yaw)
				if view_clear(fixture, hide, model_faces(maybe)):
					fitted = maybe
					break
		return fitted
	row.merge({"what": &"built", "yaw": _facings(box, room, &"", false)[0]})
	return row

## Which of its house's hides piece `i` is.
static func _hide_of(fixture: House, i: int) -> int:
	var hide := 0
	for j in i:
		if Hides.WARD_SPEC.has(StringName(fixture.furniture[j].get("hide", ""))):
			hide += 1
	return hide

## A modelled piece fitted to its box, facing `yaw`.
static func _fit(row: Dictionary, box: AABB, how: Array, yaw: float) -> Dictionary:
	var model := StringName(how[0])
	var spec: Array = MODELS[model]
	var size: Vector3 = spec[1]
	var along_x := is_zero_approx(sin(yaw))
	# The box's extent across the model's front (its x) and front to back (its z).
	var w := box.size.x if along_x else box.size.z
	var d := box.size.z if along_x else box.size.x
	var s := Vector3.ONE
	if spec[2] == "fill":
		s = Vector3(w / size.x, float(how[1]) / size.y if float(how[1]) > 0.0 else box.size.y / size.y, d / size.z)
	else:
		var top := float(how[1]) if float(how[1]) > 0.0 else box.size.y
		var even := minf(minf(w / size.x, d / size.z), top / size.y)
		var most := even * float(how[2])
		s = Vector3(minf(w / size.x, most), minf(top / size.y, most), minf(d / size.z, most))
	# Its back against the box's back (the wall side), its middle across the box's middle.
	var front := Vector3(sin(yaw), 0.0, cos(yaw))
	var centre := box.get_center()
	var back_gap := (d - size.z * s.z) * 0.5
	var at := Vector3(centre.x, box.position.y, centre.z) - front * back_gap * (0.0 if spec[2] == "fill" else 1.0)
	var drawn := Vector3(size.x * s.x, size.y * s.y, size.z * s.z)
	var extent := Vector3(drawn.x if along_x else drawn.z, drawn.y, drawn.z if along_x else drawn.x)
	var out := row.duplicate()
	out.merge({"what": &"model", "model": model, "yaw": yaw, "at": at, "scale": s,
		"box": AABB(Vector3(at.x - extent.x * 0.5, at.y, at.z - extent.z * 0.5), extent)}, true)
	return out

## The ways a piece may face (yaws), nearest wall first: out of a room wall, into the room. `long` (&"x" or &"z") is the
## model's axis to lay along the box's longer side; `along` true faces along that side (a bed's foot), false across it.
static func _facings(box: AABB, room: Rect2, long: StringName, along: bool) -> Array[float]:
	var x_longer := box.size.x >= box.size.z
	# [facing (x, z), how far its back is from a wall of the room]
	var options := [
		[Vector2(1, 0), box.position.x - room.position.x],
		[Vector2(-1, 0), room.end.x - box.end.x],
		[Vector2(0, 1), box.position.z - room.position.y],
		[Vector2(0, -1), room.end.y - box.end.z],
	]
	var kept: Array = []
	for o: Array in options:
		var f: Vector2 = o[0]
		if long != &"":
			# The model's long axis (x or z) must lie along the box's longer side.
			var faces_x := f.x != 0.0
			var model_long_on_x := (long == &"x") != faces_x
			if model_long_on_x != x_longer:
				continue
			if along != (faces_x == x_longer):
				continue
		kept.append(o)
	# Nearest wall first; a stable order for ties (the list's own).
	var out: Array[float] = []
	while not kept.is_empty():
		var best := 0
		for k in kept.size():
			if float(kept[k][1]) < float(kept[best][1]) - 1e-6:
				best = k
		var f: Vector2 = kept[best][0]
		out.append(atan2(f.x, f.y))
		kept.remove_at(best)
	if out.is_empty():
		out.append(0.0)
	return out

## A model's triangles where its row puts them (local to its house).
static func model_faces(row: Dictionary) -> PackedVector3Array:
	var mesh: Mesh = model_mesh(StringName(row.model))[0]
	var xf := Transform3D(Basis(Vector3.UP, float(row.yaw)).scaled_local(row.scale), row.at)
	var out := mesh.get_faces()
	for n in out.size():
		out[n] = xf * out[n]
	return out

## Whether the camera in a hide (client/ward/hides_view.gd eye_local) sees out of its open side past `faces`: straight
## out, and half way to each limit of its view, as far as its eyes are in from that side and a quarter metre more.
static func view_clear(fixture: House, hide: int, faces: PackedVector3Array) -> bool:
	var kind := StringName(fixture.hides[hide].kind)
	var eye := HidesView.eye_local(fixture, hide)
	var d := HidesView.out_local(fixture, hide)
	var half := float(HidesView.VIEW_HALF[kind])
	var far := float(HidesView.INSET[kind]) + 0.25
	for a: float in [-half * 0.5, 0.0, half * 0.5]:
		var dir := d.rotated(Vector3.UP, deg_to_rad(a))
		if segment_hits(faces, eye, eye + dir * far / maxf(0.2, cos(deg_to_rad(a)))):
			return false
	return true

static func segment_hits(faces: PackedVector3Array, a: Vector3, b: Vector3) -> bool:
	var seg := AABB(a, Vector3.ZERO).expand(b).grow(0.01)
	for n in range(0, faces.size(), 3):
		var tri := AABB(faces[n], Vector3.ZERO).expand(faces[n + 1]).expand(faces[n + 2])
		if not tri.intersects(seg):
			continue
		if Geometry3D.segment_intersects_triangle(a, b, faces[n], faces[n + 1], faces[n + 2]) != null:
			return true
	return false

static func _room_rect(fixture: House, level: int, name: StringName) -> Rect2:
	for r: Dictionary in fixture.rooms_by_level[level]:
		if r.name == name:
			return r.rect
	return Rect2()

## Where nothing extra may stand on a storey, as boxes (local): each doorway's clear approach (both sides), the
## stairs' ends and shafts, the front door's approach and its leaf open and swinging, the lift's doorway, each window's
## front and every piece of furniture (the hides' views are kept clear by in_view).
static func keep_out(fixture: House, level: int) -> Array[AABB]:
	var base := float(level) * House.HEIGHT
	var top := base + House.HEIGHT
	var plan_storeys: Array = fixture.plan.storeys
	var storey: Dictionary = plan_storeys[level]
	var next: Dictionary = (plan_storeys[level + 1] as Dictionary).stair if level + 1 < plan_storeys.size() else {}
	var bounds := Rect2(fixture.floor_bounds.position.x, 0.0, fixture.floor_bounds.size.x, fixture.floor_bounds.size.y)
	var flat: Array[Rect2] = Homes.approaches(storey.doors, storey.stair, next, bounds)
	for st: Dictionary in [storey.stair, next]:
		if not st.is_empty():
			flat.append(Homes.shaft(st))
	for win: Dictionary in storey.windows:
		flat.append(Homes._window_front(win, bounds))
	if level == 0:
		var door_x := float(fixture.plan.door.x)
		var door_w := float(fixture.plan.door.w)
		flat.append(Rect2(door_x - door_w * 0.5, 0.0, door_w, Homes.APPROACH + Homes.WALL))
		var leaf := Homes.front_leaf(door_x, door_w, int(fixture.plan.door.hinge))
		flat.append(leaf.rest)
		var length := float(leaf.length)
		var hinge: Vector2 = leaf.hinge
		flat.append(Rect2(hinge.x if int(leaf.side) < 0 else hinge.x - length, 0.0, length, length))
		if fixture.plan.type == "parlour":
			flat.append(Rect2(bounds.position.x, bounds.size.y * 0.5 - Homes.LIFT_GATE * 0.5 - 0.1, Homes.APPROACH, Homes.LIFT_GATE + 0.2))
	var out: Array[AABB] = []
	for r in flat:
		if r.has_area():
			out.append(AABB(Vector3(r.position.x, base, r.position.y), Vector3(r.size.x, top - base, r.size.y)))
	for piece: Dictionary in fixture.furniture:
		if int(piece.level) == level:
			out.append((piece.box as AABB).grow(GAP))
	return out

## The hides of a storey as their views: [eye (local), out (local), half the view's width in degrees].
static func views(fixture: House, level: int) -> Array:
	var out := []
	for k in fixture.hides.size():
		if int(fixture.hides[k].level) == level:
			out.append([HidesView.eye_local(fixture, k), HidesView.out_local(fixture, k), float(HidesView.VIEW_HALF[StringName(fixture.hides[k].kind)])])
	return out

## Whether a box stands across a hide's view: any ray from its eyes out of its open side, every 10 degrees within its
## limits, level and turned up or down as far as the view turns, VIEW_REACH long.
static func in_view(box: AABB, views_: Array) -> bool:
	for v: Array in views_:
		var eye: Vector3 = v[0]
		var d: Vector3 = v[1]
		var half: float = v[2]
		var a := -half
		while a <= half + 0.01:
			var ray := d.rotated(Vector3.UP, deg_to_rad(a))
			for pitch: float in [-HidesView.PITCH, 0.0, HidesView.PITCH]:
				var dir := (ray * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
				if box.intersects_segment(eye, eye + dir * VIEW_REACH) != null:
					return true
			a += 10.0
	return false

## Every wall of the house as boxes (local), the rules' own (window holes are not cut in them).
static func _walls(fixture: House) -> Array[AABB]:
	var out: Array[AABB] = fixture.walls.duplicate()
	out.append_array(fixture.upper_envelope)
	for storey: House.Storey in fixture.storeys:
		out.append_array(storey.partitions)
	return out

static func _in_any(p: Vector3, boxes: Array[AABB]) -> bool:
	for b in boxes:
		if b.has_point(p):
			return true
	return false

## Whether a box meets any in a list (by more than a hair).
static func meets_any(box: AABB, list: Array[AABB]) -> bool:
	var a := box.grow(-0.002)
	for b in list:
		if a.intersects(b):
			return true
	return false

## Pictures, a crockery shelf, a rug and a pram for one room, where they keep out of `keep` and of each other.
static func _extras(fixture: House, level: int, room: Dictionary, keep: Array[AABB], placed: Array[AABB],
		rng: RandomNumberGenerator, out: Array[Dictionary]) -> void:
	var r: Rect2 = room.rect
	var kind := StringName(room.kind)
	var name := StringName(room.name)
	var base := float(level) * House.HEIGHT
	var walls := _walls(fixture)
	var seen := views(fixture, level)
	var holes: Array[AABB] = []
	for o: Dictionary in fixture.openings():
		if (o.hole as AABB).has_volume():
			holes.append((o.hole as AABB).grow(0.08))
	# The lift's doorway in the parlour cottage's left wall.
	if fixture.plan.type == "parlour" and level == 0:
		var mid := fixture.floor_bounds.size.y * 0.5
		holes.append(AABB(Vector3(fixture.floor_bounds.position.x - 0.5, 0.0, mid - Homes.LIFT_GATE * 0.5 - 0.1), Vector3(1.0, House.HEIGHT, Homes.LIFT_GATE + 0.2)))
	# Pictures: one, or two in a room of more than 9 square metres.
	var pictures := 1 + (1 if r.get_area() > 9.0 and rng.randf() < 0.7 else 0)
	for n in pictures:
		var w := rng.randf_range(0.32, 0.6)
		var h := rng.randf_range(0.28, 0.5)
		var y := base + PICTURE_LOW + rng.randf_range(0.0, 0.3)
		var spot := _wall_spot(fixture, level, r, w, h, 0.035, y, walls, holes, keep, placed, seen, rng)
		if not spot.is_empty():
			spot.merge({"kind": &"picture", "what": &"extra", "piece": -1, "level": level, "room": name,
				"tone": rng.randi_range(0, 3)})  # No longer drawn by; the draw stays, so everything after it is as it was.
			placed.append(spot.box)
			out.append(spot)
	# A shelf of crockery high on a kitchen wall.
	if SHELF_ROOMS.has(kind):
		var w := rng.randf_range(0.8, 1.2)
		var spot := _wall_spot(fixture, level, r, w, 0.36, 0.2, base + SHELF_Y - 0.12, walls, holes, keep, placed, seen, rng)
		if not spot.is_empty():
			spot.merge({"kind": &"crockery", "what": &"extra", "piece": -1, "level": level, "room": name})
			placed.append(spot.box)
			out.append(spot)
	# A rug on the floor, or a runner in a hall or on a landing.
	if RUG_ROOMS.has(kind):
		var runner := kind == &"hall" or kind == &"landing"
		for t in TRIES:
			var a := rng.randf_range(1.2, 2.2) if not runner else rng.randf_range(1.6, 2.8)
			var b := rng.randf_range(0.8, 1.4) if not runner else rng.randf_range(0.6, 0.75)
			var turned := rng.randf() < 0.5
			var size := Vector3(b if turned else a, 0.012, a if turned else b)
			var inner := r.grow(-0.25)
			if size.x > inner.size.x or size.z > inner.size.y:
				continue
			var p := Vector3(rng.randf_range(inner.position.x, inner.end.x - size.x), base, rng.randf_range(inner.position.y, inner.end.y - size.z))
			var box := AABB(p, size)
			if meets_any(box, keep) or meets_any(box, placed) or in_view(box, seen):
				continue
			out.append({"kind": &"rug", "what": &"extra", "piece": -1, "level": level, "room": name, "box": box,
				"yaw": 0.0, "tone": rng.randi_range(0, 2)})
			placed.append(box)
			break
	# A pram left against a hall wall, one a house.
	if PRAM_ROOMS.has(kind) and level == 0:
		var spec: Array = MODELS[&"pram"]
		var size: Vector3 = spec[1]
		var s := PRAM_TOP / size.y
		for t in TRIES:
			var side := rng.randi_range(0, 3)
			var turned := side >= 2
			var along := size.x * s
			var deep := size.z * s
			var ext := Vector3(deep if not turned else along, PRAM_TOP, along if not turned else deep)
			var inner := r.grow(-(Homes.WALL * 0.5 + GAP))
			if ext.x > inner.size.x or ext.z > inner.size.y:
				continue
			var p := Vector3(rng.randf_range(inner.position.x, inner.end.x - ext.x), base, rng.randf_range(inner.position.y, inner.end.y - ext.z))
			# Against the wall its side picks: 0 low x, 1 high x, 2 low z, 3 high z.
			match side:
				0: p.x = inner.position.x
				1: p.x = inner.end.x - ext.x
				2: p.z = inner.position.y
				3: p.z = inner.end.y - ext.z
			var box := AABB(p, ext)
			if meets_any(box, keep) or meets_any(box, placed) or in_view(box, seen):
				continue
			var front := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][side] as Vector2
			# Its long side to the wall, its front (model +z) into the room.
			var yaw := atan2(front.x, front.y)
			out.append({"kind": &"pram", "what": &"model", "model": &"pram", "piece": -1, "level": level, "room": name,
				"box": box, "yaw": yaw, "at": Vector3(box.get_center().x, base, box.get_center().z), "scale": Vector3.ONE * s})
			placed.append(box)
			break

## A place on a wall of the room for a flat thing `w` wide, `h` tall and `deep` off the wall, its bottom at `y`:
## {"box", "yaw" (facing into the room), "wall_at" (local: its back's middle)}; {} if none of TRIES places is clear.
## Clear: the wall is solid behind the whole of it (no doorway, window or the lift's doorway), and it meets nothing in
## `keep` or `placed`.
static func _wall_spot(fixture: House, level: int, r: Rect2, w: float, h: float, deep: float, y: float,
		walls: Array[AABB], holes: Array[AABB], keep: Array[AABB], placed: Array[AABB], seen: Array, rng: RandomNumberGenerator) -> Dictionary:
	for t in TRIES:
		var side := rng.randi_range(0, 3)
		var into: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][side]
		var length := r.size.y if side < 2 else r.size.x
		if length < w + 0.4:
			continue
		var along := rng.randf_range(0.2 + w * 0.5, length - 0.2 - w * 0.5)
		var edge := Vector3(r.position.x if side == 0 else r.end.x, y, r.position.y + along) if side < 2 \
			else Vector3(r.position.x + along, y, r.position.y if side == 2 else r.end.y)
		# The wall's face: step into the room from inside the wall until out of it.
		var face := edge - into * 0.2
		var steps := 0
		while _in_any(face + Vector3.UP * h * 0.5, walls) == false and steps < 40:
			face += into * 0.01
			steps += 1
		while _in_any(face + Vector3.UP * h * 0.5, walls) and steps < 80:
			face += into * 0.01
			steps += 1
		if steps >= 80 or (face - edge).dot(into) > 0.2:
			continue
		var across := Vector3(-into.z, 0.0, into.x)
		var solid := true
		for u: float in [-0.5, 0.0, 0.5]:
			for v: float in [0.05, 0.95]:
				if not _in_any(face - into * 0.03 + across * (u * w) + Vector3.UP * (v * h), walls):
					solid = false
		if not solid:
			continue
		var c := face + into * deep * 0.5 + Vector3.UP * h * 0.5
		var ext := Vector3(absf(across.x) * w + absf(into.x) * deep, h, absf(across.z) * w + absf(into.z) * deep)
		var box := AABB(c - ext * 0.5, ext)
		if meets_any(box, holes) or meets_any(box, keep) or meets_any(box, placed) or in_view(box, seen):
			continue
		return {"box": box, "yaw": atan2(into.x, into.z), "wall_at": face}
	return {}

# ------------------------------------------------------------------------------------------------
# Drawing.

## A modelled piece's mesh and material, loaded once: [ArrayMesh, Material].
static func model_mesh(model: StringName) -> Array:
	if _mesh_cache.has(model):
		return _mesh_cache[model]
	var scene: PackedScene = load(DIR + str((MODELS[model] as Array)[0]))
	var root := scene.instantiate()
	var found: Array = [null, null]
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			found[0] = mi.mesh
			var m := mi.get_active_material(0)
			if m is BaseMaterial3D:
				var lit := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				lit.albedo_color = PLAIN_TINT if PLAIN.has(model) else Color(MODEL_GAIN, MODEL_GAIN, MODEL_GAIN)
				found[1] = lit
			break
		stack.append_array(n.get_children())
	root.free()
	_mesh_cache[model] = found
	return found

## A modelled thing's node under `parent` (a house's root or a hide's node), placed as its plan row says.
static func add_model(parent: Node3D, row: Dictionary) -> MeshInstance3D:
	var found := model_mesh(StringName(row.model))
	var mi := MeshInstance3D.new()
	mi.name = "Model_%s" % str(row.kind)
	mi.mesh = found[0]
	if found[1] != null:
		mi.material_override = found[1]
	mi.transform = Transform3D(Basis(Vector3.UP, float(row.yaw)).scaled_local(row.scale), row.at)
	mi.visibility_range_end = FAR
	mi.add_to_group(GROUP)
	parent.add_child(mi)
	return mi

## Everything of a home's plan but the pieces drawn in their hides, under the house's root. `colors` are the Ward's
## materials (client/ward/view.gd colors, client/ward/skin.gd materials).
static func build(root: Node3D, rows: Array[Dictionary], colors: Dictionary, seed_value: int, house_id: int) -> Node3D:
	var node := Node3D.new()
	node.name = "HomeDress"
	node.add_to_group(GROUP)
	root.add_child(node)
	var mats := _materials(colors)
	for row: Dictionary in rows:
		if in_hide(row):
			continue
		if row.has("model"):
			add_model(node, row)
		elif row.kind == &"picture":
			continue
		elif row.what == &"built":
			_built(node, row, mats)
		else:
			_extra(node, row, mats)
	return node

## The materials the built pieces use: the Ward's own (client/ward/skin.gd materials), and three rugs' made from the same
## photographs (the wallpaper's, darkened).
static func _materials(colors: Dictionary) -> Dictionary:
	var out := colors.duplicate()
	if _extra_mats.is_empty():
		_extra_mats = {
			"fabric": WardSkin._tri("paper.webp", 0.7, Color(0.55, 0.26, 0.22)),
			"fabric_b": WardSkin._tri("paper.webp", 0.7, Color(0.3, 0.34, 0.27)),
			"fabric_c": WardSkin._tri("paper.webp", 0.7, Color(0.42, 0.34, 0.45)),
		}
	out.merge(_extra_mats)
	return out

static var _extra_mats := {}

## One box of a built piece, in the piece's frame: x along its wall (centred), y up from its floor, z out from its back.
static func _part(node: Node3D, mats: Dictionary, key: String, lo: Vector3, hi: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = (hi - lo).abs()
	mi.mesh = mesh
	mi.material_override = mats.get(key)
	mi.position = (lo + hi) * 0.5
	mi.visibility_range_end = FAR
	node.add_child(mi)

## A piece no model draws (the rules place none today): a plain chest filling its box.
static func _built(parent: Node3D, row: Dictionary, mats: Dictionary) -> void:
	var box: AABB = row.box
	var node := Node3D.new()
	node.name = "Built_%s" % str(row.kind)
	parent.add_child(node)
	_part(node, mats, "panel", box.position, box.end)
	for child: Node in node.get_children():
		(child as Node3D).add_to_group(GROUP)

## A thing that is not furniture and no model draws: a rug.
static func _extra(parent: Node3D, row: Dictionary, mats: Dictionary) -> void:
	var box: AABB = row.box
	var node := Node3D.new()
	node.name = "Extra_%s" % str(row.kind)
	parent.add_child(node)
	match StringName(row.kind):
		&"rug":
			var key := ["fabric", "fabric_b", "fabric_c"][int(row.get("tone", 0)) % 3] as String
			_part(node, mats, key, box.position, box.end)
	for child: Node in node.get_children():
		(child as Node3D).add_to_group(GROUP)
