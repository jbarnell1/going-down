# The Reactor's generating station as the main game draws it (docs/floors/native-late-floors.md, "On screen";
# the place is the-intact-crew.md "The generating station"). What Level draws when plan.place is "reactor":
# the plan is an ordinary floor plan (sim/station.gd) and its anchors (`station`: lift_door, sill, plinth,
# lockers, rotor, hall, gallery, crawl, fuse_spots, cabinet, bodies, growths, lamps) say where the named
# things stand. Nothing here is a rule: the host's `reactor` block says the power, where the fuse and the
# cassette are and who carries them, and where the four are; this only draws it.
#
# The look: long stretches of ordinary board-marked concrete in the corridors; old green paint to dado height
# in the rooms; amber caged service lamps; warm battens on the ceiling while the mains are on; the stopped
# rotor at the far end of the turbine hall; wired glass where the control gallery looks back over the hall;
# four locker hooks, four time-card slots and the striped sill on the landing; cable trays over the crawl;
# the seeded growths (pipe collar, cracked insulation, split cable tray) placed from the anchors.
#
# The power (the block's `power`: 0 the mains, 1 the cut, 2 restored): every batten and every amber lamp is
# on while the mains are; on the cut they all go out together on the frame that carries the host's cut, and
# only the lamps the anchors mark as emergency stay, dim, so the spaces players saw on arrival can still be
# found by torch (the main game's near light comes up: the level's "near_light" meta). Restored brings
# everything back. The tape filter sees green, amber and the pale screen drawings as different colours.
#
# The props, with the main game's own use key (F, the "use" action the host reads): the fuse at `fuseAt`
# (drawn where the rules hid it, out of plain sight), the marked service cabinet and its socket, the glowing
# cassette on its table beside the lift. `prompt` says what F would do now, only in the rules' own reach and
# only when the rules would accept it (sim/reactor.gd use(): the same order and reach, client/reactor_marks.gd).
extends Node3D

const AnnexView = preload("res://client/annex_view.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const ModelBatch = preload("res://client/model_batch.gd")
const Marks = preload("res://client/reactor_marks.gd")
const CrewFour = preload("res://client/station_crew_view.gd")
const Point = preload("res://client/station_point.gd")
const Move = preload("res://sim/move.gd")
const Dress = preload("res://client/station_dress.gd")
const Rooms = preload("res://client/station_rooms.gd")
## DR6: the hall's crane and the gallery's boards (client/station_floor_dress.gd).
const FloorDress = preload("res://client/station_floor_dress.gd")
const WearStation = preload("res://client/wear_station.gd")

const S := 2.0
const LH := 3.2
const WALL_T := 0.14
const DOOR_W := 1.1
const DOOR_H := 2.1
const EMERGENCY := 1
const RESTORED := 2
## Prompts (the main game's use key).
const FUSE_PROMPT := "F  TAKE FUSE"
const INSTALL_PROMPT := "F  INSTALL FUSE"
## WR2: in reach of the panel with it out of the picture: where to turn. F puts the fuse in all the same.
const PANEL_AHEAD := "PANEL IN FRONT OF YOU"
const PANEL_LEFT := "PANEL ON YOUR LEFT"
const PANEL_RIGHT := "PANEL ON YOUR RIGHT"
const PANEL_BEHIND := "PANEL BEHIND YOU"
## The lettered plate over the socket (_cabinet), metres.
const PLATE_OVER := 0.29
## Turned further from it than this (degrees) it is behind.
const PANEL_BACK := 135.0
const UNFED_PROMPT := "NO POWER IN A. SEND THE LIGHT HERE"
const TAPE_PROMPT := "F  PICK UP CASSETTE"
## Paint and light.
const C_GREEN := Color(0.31, 0.5, 0.37)
const C_GREEN_DARK := Color(0.17, 0.29, 0.22)
const C_CONCRETE := Color(0.56, 0.55, 0.52)
const C_STEEL := Color(0.42, 0.44, 0.45)
const C_RUST := Color(0.42, 0.24, 0.14)
const C_YELLOW := Color(0.86, 0.68, 0.12)
const C_BLACK := Color(0.07, 0.07, 0.07)
const C_GROWTH := Color(0.64, 0.47, 0.44)
const C_GROWTH_DARK := Color(0.38, 0.22, 0.24)
const AMBER := Color(1.0, 0.62, 0.22)
const BATTEN := Color(1.0, 0.92, 0.78)
const AMBIENT_LIT := Color(0.52, 0.52, 0.44)
const AMBIENT_CUT := Color(0.07, 0.05, 0.03)
const LAMP_ENERGY := 1.6
const LAMP_REACH := 7.0
const EM_ENERGY := 0.42
const EM_REACH := 5.5
## RN3: the battens are the Clinic's ceiling panels' numbers (client/level.gd _build_lights: the same placement,
## spot angle, cone softness and reach), a little stronger because board-marked concrete and green paint reflect
## less than the Clinic's cream paint and linoleum; tests/test_station_look.gd holds the hall's floor light at
## least as bright as a Clinic's through the same numbers.
const BATTEN_ENERGY := 1.25
const BATTEN_ANGLE := 78.0
const BATTEN_SOFT := 0.6
const BATTEN_REACH := 7.5
const BATTEN_LIMIT := 120
## The baked-in light of the architecture (surface.gdshader self_light), with the mains and in the cut (the
## Clinic's ceiling has 0.22).
const SELF_LIT := 0.22
const SELF_CUT := 0.0
## The player's near light share in the cut (client/main.gd reads the level's meta).
const NEAR_CUT := 0.95
## The concrete's greys (sRGB): pale enough that the mains read as a lit, safe place (RN3).
const WALL_GREY := 0.64
const FLOOR_GREY := 0.6
const CEIL_GREY := 0.56
const CASSETTE_GLOW := Color("#ffb347")
## The cassette's own glow (RN3: "A glowing VHS cassette lies near the elevator door"): its whole shell lit, its
## label brighter, a soft halo that still reads as a few pixels through the 480x270 tape picture, and a small warm
## light that reaches the table top but not across the landing. None of it is on the mains: the cut leaves it lit.
const TAPE_SHELL_GLOW := 1.0
const TAPE_FACE_GLOW := 1.8
const TAPE_LIGHT_ENERGY := 1.4
const TAPE_LIGHT_REACH := 1.8
const TAPE_HALO := 0.5
## The cassette table's top above its foot (sim/station.gd PLINTH_TOP).
const PLINTH_TOP := 0.9
## Tests only: one-line breaks the tests prove themselves with. "lights": the cut leaves the battens on;
## "anchor": every anchored prop is drawn at the landing instead; "reach": prompts ignore the reach; "fill": the side
## rooms get no fill (the station as it was before LA8, for the checks that measure the difference).
static var test_break := ""

var lv: Level
var fp: RefCounted
var anchors := {}
## What was drawn, for checks: counts by kind, and each anchored prop with where it went (world).
var drawn := {}
var placed: Array[Dictionary] = []
## The block's power as drawn now (0 the mains, 1 the cut, 2 restored).
var power := 0
## What F would do now: "" or one of the prompts above.
var prompt := ""
var crew: Node3D
## AR1: the pipes, growths, frames, signs and rotor (client/station_dress.gd).
var dresser: Dress
var sfx: Node = null
var link: Object = null
## BL1: the station in three sections (client/station_sections.gd), on a floor with that job; null on any other.
var sections: Node3D = null

var _hall := Rect2()
var _gallery := Rect2()
var _crawl := {}            # Vector3i(level, x, y) -> true
var _glass := {}            # "ax,ay,bx,by" (both orders) -> true: the anchors' wired-glass cell edges
var mat_wall_c: ShaderMaterial
var mat_wall_g: ShaderMaterial
var mat_floor: ShaderMaterial
var mat_ceil: ShaderMaterial
var mat_props: ShaderMaterial
var mat_glass: ShaderMaterial
var mat_sill: ShaderMaterial
## MD6: the landing's and the cabinet's modelled pieces (assets_src/blender/station), one material a model.
const MODELS := "res://assets/props/station/"
const MODEL_KINDS: Array[String] = ["cabinet", "hook", "card_slot", "table"]
var model_mats := {}
## Amber lamps: {light: OmniLight3D, globe: ShaderMaterial, emergency: bool}.
var lamps: Array[Dictionary] = []
var _batten_mats: Array[ShaderMaterial] = []
var _applied := -1
## Movable props.
var fuse_node: Node3D
var cassette_node: Node3D
var socket_fuse: Node3D
var socket_lamp: ShaderMaterial
var _tape_light: OmniLight3D
var _tape_halo: MeshInstance3D
## The cassette shell's glow (glow.gdshader `energy`), for checks.
var tape_shell: ShaderMaterial
var _socket := Vector3.INF
var _plinth_top := -INF
var _plinth := Vector3.INF

static var _tex := {}

## Dresses `level` (built up to its room index by Level.build) as the station. Returns the view, also kept as
## the level's "station" meta and added as its child (it sets the lights every frame after Level.update_lights).
static func dress(level: Level, source_plan: RefCounted = null) -> Node3D:
	var v: Node3D = new()
	v.name = "StationView"
	v.process_priority = 1000
	await v.call(&"_dress", level, source_plan)
	return v

## The anchors for this plan: the rules plan's `station` (a property or meta of sim/station.gd's plan), else
## the drawn plan's "station" key; {} when neither has one.
static func anchors_of(plan_dict: Dictionary, source_plan: RefCounted) -> Dictionary:
	if source_plan != null:
		var a: Variant = source_plan.get("station")
		if a is Dictionary and not (a as Dictionary).is_empty():
			return a
		if source_plan.has_meta(&"station"):
			var m: Variant = source_plan.get_meta(&"station")
			if m is Dictionary:
				return m
	var d: Variant = plan_dict.get("station")
	return d if d is Dictionary else {}

func _dress(level: Level, source_plan: RefCounted) -> void:
	lv = level
	fp = source_plan
	level.set_meta(&"station", self)
	level.add_child(self)
	level.shadows = false
	level.ambient_lit = AMBIENT_LIT
	level.ambient_dark = AMBIENT_CUT
	level.set_meta(&"fog_color", Color(0.03, 0.03, 0.025))
	level.set_meta(&"fog_density", 0.03)
	anchors = anchors_of(level.plan, source_plan)
	_hall = rect(anchors.get("hall"))
	_gallery = rect(anchors.get("gallery"))
	for c: Variant in anchors.get("crawl", []):
		_crawl[cell3(c)] = true
	for e: Variant in anchors.get("glass", []):
		if e is Array and (e as Array).size() >= 4:
			var g: Array = e
			_glass["%d,%d,%d,%d" % [int(g[0]), int(g[1]), int(g[2]), int(g[3])]] = true
			_glass["%d,%d,%d,%d" % [int(g[2]), int(g[3]), int(g[0]), int(g[1])]] = true
	if Pace.due(): await Pace.next()
	_materials()
	if Pace.due(): await Pace.next()
	_floors_and_ceilings()
	if Pace.due(): await Pace.next()
	_walls()
	# LA1: grey steel frames on the doorways (client/door_frames.gd).
	var frames := preload("res://client/door_frames.gd")
	await frames.build(lv, frames.STEEL, Color(0, 0, 0, 0), frames.STEEL_TEX)
	if Pace.due(): await Pace.next()
	lv._build_stairs()
	if Pace.due(): await Pace.next()
	_battens()
	if Pace.due(): await Pace.next()
	_lamps()
	dresser = Dress.new()
	add_child(dresser)
	if Pace.due(): await Pace.next()
	await dresser.prepare(lv, self, anchors)
	if Pace.due(): await Pace.next()
	_rotor()
	if Pace.due(): await Pace.next()
	await dresser.build()
	# LA7: the side rooms' own look, looks only (client/station_rooms.gd).
	if Pace.due(): await Pace.next()
	await Rooms.dress(lv, self, dresser, anchors)
	# LA8: the side rooms' walls, ceilings and dressing lit as their floors are, with the mains.
	if Pace.due(): await Pace.next()
	_side_fill()
	if Pace.due(): await Pace.next()
	_landing()
	if Pace.due(): await Pace.next()
	_plinth_table()
	if Pace.due(): await Pace.next()
	_crawl_trays()
	if Pace.due(): await Pace.next()
	_growths()
	if Pace.due(): await Pace.next()
	_cabinet()
	if Pace.due(): await Pace.next()
	await _commit()
	if Pace.due(): await Pace.next()
	_movables()
	if Pace.due(): await Pace.next()
	await CrewFour.soak_suits()   # SPD3
	crew = CrewFour.new()
	crew.name = "StationCrew"
	add_child(crew)
	crew.call(&"set_bodies", anchors.get("bodies", []))
	level.props_placed = placed.size()
	if Pace.due(): await Pace.next()
	_apply()
	if Pace.due(): await Pace.next()
	await FloorDress.build(self)
	# WEAR4: the station as it looks the second and third time a crew comes here (client/wear_station.gd; nothing the first).
	WearStation.build(self)

# --- anchors -----------------------------------------------------------------------------------------

## A point in world metres from any of the shapes an anchor may come in: Vector3, Vector2 (x, z), [x, y, z],
## [x, z], {x, y, z} / {x, z}, or {at: ...} / {pos: ...}.
static func v3(a: Variant, y := 0.0) -> Vector3:
	return Point.v3(a, y)

## A floor rectangle (x, z, metres) from Rect2, {x0, z0, x1, z1}, {x, z, w, h} or [x0, z0, x1, z1].
static func rect(a: Variant) -> Rect2:
	if a is Rect2:
		return a
	if a is Array and (a as Array).size() >= 4:
		var r: Array = a
		return Rect2(Vector2(float(r[0]), float(r[1])), Vector2.ZERO).expand(Vector2(float(r[2]), float(r[3])))
	if a is Dictionary:
		var d: Dictionary = a
		if d.has("x0"):
			return Rect2(Vector2(float(d["x0"]), float(d["z0"])), Vector2.ZERO).expand(Vector2(float(d["x1"]), float(d["z1"])))
		if d.has("w"):
			return Rect2(float(d["x"]), float(d.get("z", d.get("y", 0.0))), float(d["w"]), float(d["h"]))
	return Rect2()

## A cell (level, x, y) from Vector3i, Vector2i (level 0), [x, y], [level, x, y] or {level, x, y}.
static func cell3(a: Variant) -> Vector3i:
	if a is Vector3i:
		return a
	if a is Vector2i:
		return Vector3i(0, (a as Vector2i).x, (a as Vector2i).y)
	if a is Array:
		var r: Array = a
		return Vector3i(int(r[0]), int(r[1]), int(r[2])) if r.size() >= 3 else Vector3i(0, int(r[0]), int(r[1]))
	if a is Dictionary:
		var d: Dictionary = a
		return Vector3i(int(d.get("level", 0)), int(d["x"]), int(d["y"]))
	return Vector3i(-1, -1, -1)

## The yaw (radians, the model's +z turned to face this way) an anchor asks for: its `facing` / `dir`
## ("n", "s", "e", "w"), or `yaw`; else facing from the point toward the middle of the cell it stands in.
func _facing(a: Variant, at: Vector3) -> float:
	if a is Dictionary:
		var d: Dictionary = a
		for k: String in ["facing", "dir", "wall"]:
			if d.has(k) and (d[k] is String or d[k] is StringName):
				match str(d[k]):
					"n": return PI
					"s": return 0.0
					"e": return PI * 0.5
					"w": return -PI * 0.5
		if d.has("yaw"):
			return float(d["yaw"]) + PI   # the anchors' yaw faces (-sin, -cos) (sim/entity.gd yaw_toward)
	var cx := (floorf(at.x / S) + 0.5) * S
	var cz := (floorf(at.z / S) + 0.5) * S
	var to := Vector2(cx - at.x, cz - at.z)
	if to.length() < 0.2:
		var v := lv._dir_vec(lv.lift_dir)
		to = -Vector2(v.x, v.y)
	return atan2(to.x, to.y)

func _place(kind: String, at: Vector3) -> void:
	placed.append({"kind": kind, "at": at})
	drawn[kind] = int(drawn.get(kind, 0)) + 1

func _anchor_at(a: Variant) -> Vector3:
	var p := v3(a)
	if test_break == "anchor" and p != Vector3.INF:
		return lv.cell_center(lv.landing.x, lv.landing.y, lv.landing.z)
	return p

# --- textures ------------------------------------------------------------------------------------------

static func _hash01(x: int, y: int, k: int) -> float:
	var h := (x * 374761393 + y * 668265263 + k * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

static func _finish(key: String, img: Image) -> Texture2D:
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

## AR1: the station's surfaces are CC0 photo maps (godot/assets/reactor, SOURCES.md there; made by
## assets_src/reactor_textures.py at the old greys' brightness), laid in world metres by station_surface.gdshader.
## Board-marked poured concrete above, old green paint worn to the concrete below (`green`: the paint map).
static func wall_tex(green: bool) -> Texture2D:
	return Dress.tex("wall_paint.webp" if green else "wall_concrete.webp")

static func floor_tex() -> Texture2D:
	return Dress.tex("floor_concrete.webp")

static func ceil_tex() -> Texture2D:
	return Dress.tex("ceiling_concrete.webp")

## Yellow and black hazard stripes on the lift sill and the cabinet.
static func stripe_tex() -> Texture2D:
	if _tex.has("stripe"):
		return _tex["stripe"]
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var worn := _hash01(x / 2, y / 2, 31) > 0.85
			var c := C_YELLOW if ((x + y) / 8) % 2 == 0 else C_BLACK
			img.set_pixel(x, y, c.lerp(Color(0.4, 0.4, 0.38), 0.6) if worn else c)
	return _finish("stripe", img)

# --- materials -----------------------------------------------------------------------------------------

## Metres one copy of each map covers (the photographs' own sizes, near enough: Poly Haven gives 2 to 3 m).
const WALL_TILE := 2.3
const PAINT_TILE := 2.0
const FLOOR_TILE := 3.0
const CEIL_TILE := 2.0
const DADO := 1.2

func _surface(tex: Texture2D, stain: float, tile: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Level._shader("res://client/station_surface.gdshader")
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("stain_tex", load("res://assets/textures/decal_rust_stain.png"))
	m.set_shader_parameter("stain_amount", stain)
	m.set_shader_parameter("self_light", SELF_LIT)
	m.set_shader_parameter("tile_m", tile)
	m.set_shader_parameter("storey", LH)
	return m

func _materials() -> void:
	mat_wall_c = _surface(wall_tex(false), 0.8, WALL_TILE)
	mat_wall_g = _surface(wall_tex(false), 0.8, WALL_TILE)
	mat_wall_g.set_shader_parameter("paint_tex", wall_tex(true))
	mat_wall_g.set_shader_parameter("paint_tile_m", PAINT_TILE)
	mat_wall_g.set_shader_parameter("dado", DADO)
	mat_floor = _surface(floor_tex(), 0.7, FLOOR_TILE)
	mat_ceil = _surface(ceil_tex(), 0.5, CEIL_TILE)
	mat_props = Level.prop_material(Color.WHITE, null, true)
	mat_sill = Level.prop_material(Color.WHITE, stripe_tex())
	for what in MODEL_KINDS:
		model_mats[what] = Level.prop_material(Color.WHITE, ModelBatch.model(MODELS + what + ".glb")[1])
	mat_glass = ShaderMaterial.new()
	mat_glass.shader = load("res://client/wire_glass.gdshader")

func _commit() -> void:
	for key: String in lv._chunks:
		if Pace.due(): await Pace.next()
		var st: SurfaceTool = lv._chunks[key]
		var what := key.get_slice("_", 3)
		st.index()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.name = key
		match what:
			"swallc", "srail": mi.material_override = mat_wall_c
			"swallg": mi.material_override = mat_wall_g
			"sfloor": mi.material_override = mat_floor
			"sceil": mi.material_override = mat_ceil
			"sprops": mi.material_override = mat_props
			"ssill":
				mi.material_override = mat_sill
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"sglass":
				mi.material_override = mat_glass
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lv.add_child(mi)
	lv._chunks.clear()

# --- architecture ----------------------------------------------------------------------------------------

func _room_cell(level: int, x: int, y: int) -> bool:
	return lv.kind(level, x, y) == "room"

func _floors_and_ceilings() -> void:
	for y in lv.H:
		for x in lv.W:
			if lv.walkable(0, x, y):
				if lv.kind(0, x, y) != "stair":
					lv._floor_quad(0, x, y, 0.0, true, "sfloor")
				var above := lv.kind(1, x, y)
				if above != "atriumOpen" and above != "stair":
					lv._floor_quad(0, x, y, LH - 0.001, false, "sceil")
			var k1 := lv.kind(1, x, y)
			if k1 == "corridor" or k1 == "room" or k1 == "landing":
				lv._floor_quad(1, x, y, LH, true, "sfloor")
			if k1 == "corridor" or k1 == "room" or k1 == "atriumOpen" or k1 == "stair" or k1 == "landing":
				lv._floor_quad(1, x, y, 2 * LH - 0.001, false, "sceil")

## Green in the rooms, plain concrete along the corridors (a wall between the two takes the room's paint).
func _wall_what(level: int, a: Vector2i, b: Vector2i) -> String:
	return "swallg" if _room_cell(level, a.x, a.y) or _room_cell(level, b.x, b.y) else "swallc"

## A wall between the gallery and the hall: low wall, wired glass, a lintel.
func _glass_edge(level: int, a: Vector2i, b: Vector2i) -> bool:
	if not _glass.is_empty():
		return level == 0 and _glass.has("%d,%d,%d,%d" % [a.x, a.y, b.x, b.y])
	if not _gallery.has_area() or not _hall.has_area():
		return false
	var ga := _gallery.has_point(Vector2((a.x + 0.5) * S, (a.y + 0.5) * S))
	var gb := _gallery.has_point(Vector2((b.x + 0.5) * S, (b.y + 0.5) * S))
	var ha := _hall.has_point(Vector2((a.x + 0.5) * S, (a.y + 0.5) * S))
	var hb := _hall.has_point(Vector2((b.x + 0.5) * S, (b.y + 0.5) * S))
	return level >= 0 and ((ga and hb and not gb) or (gb and ha and not ga))

func _edge(level: int, x0: float, z0: float, x1: float, z1: float, a: Vector2i, b: Vector2i, k: String, is_lift: bool, ext0: bool, ext1: bool) -> void:
	if (k == "wall" or k == "rail") and not is_lift and _glass_edge(level, a, b):
		var low := 1.0
		var top := LH - 0.35
		lv._wall_edge(level, x0, z0, x1, z1, a, b, [[0.0, S]], 0.0, low, "swallg", ext0, ext1)
		lv._wall_edge(level, x0, z0, x1, z1, a, b, [[0.0, S]], top, LH, "swallg", ext0, ext1)
		var st := lv._st(level, (x0 + x1) * 0.5, (z0 + z1) * 0.5, "sglass")
		var base := level * LH
		var n := Vector3(z1 - z0, 0, x0 - x1).normalized()
		AnnexView.quad(st, Vector3(x0, base + low, z0), Vector3(x1, base + low, z1), Vector3(x1, base + top, z1), Vector3(x0, base + top, z0),
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, n, Color.WHITE)
		drawn["glass"] = int(drawn.get("glass", 0)) + 1
		return
	for piece: Array in lv._edge_parts(level, k, is_lift):
		var what: String = "srail" if piece.size() > 3 else _wall_what(level, a, b)
		lv._wall_edge(level, x0, z0, x1, z1, a, b, piece[0], piece[1], piece[2], what, ext0, ext1)

func _walls() -> void:
	var lift_edge := lv._lift_edge()
	for level in 2:
		var vert: Array = lv.edges[level].vertical
		var hor: Array = lv.edges[level].horizontal
		for y in lv.H:
			for x in lv.W + 1:
				var k: String = vert[y * (lv.W + 1) + x]
				var is_lift := level == lv.landing.x and lift_edge == Vector4i(0, x, y, 1)
				var before: String = vert[(y - 1) * (lv.W + 1) + x] if y > 0 else "none"
				var after: String = vert[(y + 1) * (lv.W + 1) + x] if y + 1 < lv.H else "none"
				_edge(level, x * S, y * S, x * S, (y + 1) * S, Vector2i(x - 1, y), Vector2i(x, y), k, is_lift, lv._ext(k, before), lv._ext(k, after))
		for y in lv.H + 1:
			for x in lv.W:
				var k: String = hor[y * lv.W + x]
				var is_lift := level == lv.landing.x and lift_edge == Vector4i(1, x, y, 1)
				var before: String = hor[y * lv.W + x - 1] if x > 0 else "none"
				var after: String = hor[y * lv.W + x + 1] if x + 1 < lv.W else "none"
				_edge(level, x * S, y * S, (x + 1) * S, y * S, Vector2i(x, y - 1), Vector2i(x, y), k, is_lift, lv._ext(k, before), lv._ext(k, after))

# --- light -----------------------------------------------------------------------------------------------

## Warm battens on the ceiling with the mains: along the corridors every third cell, in the rooms on a 3-cell
## grid. They are the level's main lights (Level.update_lights dims them in a blink; this view cuts them).
## The hall is up to 36 m from the lift to the turbine, further than a lamp is drawn (it fades out with its distance from
## the player): its end was black from the landing. The lamps over the last END_LIT metres of the hall burn from anywhere.
const END_LIT := 8.0
const END_SEEN := 60.0

func _by_the_turbine(at: Vector3) -> bool:
	return test_break != "end" and _hall.has_area() and _hall.has_point(Vector2(at.x, at.z)) and at.z < _hall.position.y + END_LIT

func _battens() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.08, 1.25)
	for level in 2:
		for y in lv.H:
			for x in lv.W:
				if lv.main_lights.size() >= BATTEN_LIMIT:
					return
				var k := lv.kind(level, x, y)
				var want := (k == "corridor" or k == "room" or k == "landing") and lv._want_panel(level, x, y)
				if not want or _crawl.has(Vector3i(level, x, y)):
					continue
				var pos := lv.cell_center(level, x, y)
				pos.y = level * LH + LH - 0.06
				var gm := Level.glow_material(BATTEN, 1.0)
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.material_override = gm
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.position = pos
				add_child(mi)
				_batten_mats.append(gm)
				var l := SpotLight3D.new()
				l.position = pos - Vector3(0, 0.06, 0)
				l.rotation_degrees = Vector3(-90, 0, 0)
				l.spot_angle = BATTEN_ANGLE
				l.spot_angle_attenuation = BATTEN_SOFT
				l.spot_range = BATTEN_REACH
				l.light_color = BATTEN
				l.light_energy = BATTEN_ENERGY
				l.distance_fade_enabled = true
				l.distance_fade_begin = 18.0 if not _by_the_turbine(pos) else END_SEEN
				l.distance_fade_length = 6.0
				add_child(l)
				lv.main_lights.append(l)
				lv._base_energy.append(BATTEN_ENERGY)
	drawn["batten"] = lv.main_lights.size()

## The amber service lamps from the anchors (each {at, emergency}); the emergency ones stay on, dim, in the cut.
## With no lamp anchors, every fourth landing or corridor cell gets one, the even ones on the emergency circuit.
func _lamps() -> void:
	var list: Array = anchors.get("lamps", [])
	if list.is_empty():
		var i := 0
		for y in lv.H:
			for x in lv.W:
				var k := lv.kind(0, x, y)
				if (k == "corridor" or k == "landing") and (x * 3 + y) % 4 == 0:
					list.append({"at": lv.cell_center(0, x, y) + Vector3(0, LH - 0.35, 0), "emergency": i % 2 == 0})
					i += 1
	var cage := BoxMesh.new()
	cage.size = Vector3(0.22, 0.16, 0.16)
	var globe := SphereMesh.new()
	globe.radius = 0.075
	globe.height = 0.15
	for a: Variant in list:
		var at := _anchor_at(a)
		if at == Vector3.INF:
			continue
		if at.y < 0.5 + floorf(at.y / LH) * LH:
			at.y = floorf(at.y / LH) * LH + LH - 0.35   # a lamp given at floor level hangs under the ceiling
		var em := bool((a as Dictionary).get("emergency", (a as Dictionary).get("em", false))) if a is Dictionary else false
		var housing := MeshInstance3D.new()
		housing.mesh = cage
		housing.material_override = Level.prop_material(Color(0.2, 0.2, 0.18))
		housing.position = at + Vector3(0, 0.1, 0)
		add_child(housing)
		var gm := Level.glow_material(AMBER, 1.4)
		var g := MeshInstance3D.new()
		g.mesh = globe
		g.material_override = gm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = at
		add_child(g)
		var o := OmniLight3D.new()
		o.position = at - Vector3(0, 0.12, 0)
		o.light_color = AMBER
		o.light_energy = LAMP_ENERGY
		o.omni_range = LAMP_REACH
		o.omni_attenuation = 1.2
		o.distance_fade_enabled = true
		o.distance_fade_begin = 22.0 if not _by_the_turbine(at) else END_SEEN
		o.distance_fade_length = 6.0
		add_child(o)
		lamps.append({"light": o, "globe": gm, "emergency": em, "at": at})
		_place("lamp", at)

## LA8: the side rooms with the mains on. The battens are spots pointing straight down (BATTEN_ANGLE from the vertical),
## so a wall is lit only low down and only near one, and the ceiling not at all. Near the lift the surfaces' own light
## (SELF_LIT) covers that, but the walk from the lift takes most of it away (station_surface.gdshader: less with the
## corruption, which also darkens the paint and the concrete), and the side rooms are the farthest part of the station:
## under bright battens their upper walls and ceilings fell to near black. So each side room's walls (from FILL_FROM up,
## all of it from FILL_TO) and ceiling get their own light topped up to what a lit room's read as: the light already on
## them (the battens, the amber lamps, the ambient and their own, worked out here as the renderer adds it up) is brought
## to WALL_TARGET and CEIL_TARGET on bare concrete, more where the grime has darkened the surface, nothing where a wall is
## already that bright. The dressing (client/station_rooms.gd) takes FILL_PROPS of its room's wall fill. No light is
## added: it is the surfaces' own light, in the materials the station already has, from one texel per cell (red the
## walls', green the ceiling's; zero outside the side rooms). It goes with the battens on the same path (_apply): none in
## the cut, and down with them in a blink. Floors, the fuse, the hall, the gallery, the landing, the crawl and the switch
## room are as they were. The targets were set from LA8's real-window pictures.
const WALL_TARGET := 0.57
## A narrow room (two cells or less across: the closets) is seen from close up, through little of the station's haze, so
## its walls take this share of the target (in the pictures a closet's wall at 1 m read brightest of all).
const NARROW_SHARE := 0.88
const CEIL_TARGET := 0.54
## How much more a grimed room is given than the grime's tint alone takes away (its stains darken it further; the real-
## window pictures had the dirtiest rooms reading darkest for the same worked-out light).
const GRIME_POWER := 1.4
const FILL_PROPS := 0.6
const FILL_FROM := 0.6
const FILL_TO := 2.0
## The fill one full texel stands for.
const FILL_REF := 1.5
## A lamp's light as the renderer gives it against the surfaces' own light (energy x Lambert x pi: Godot's punctual
## lights come with the Lambert term's 1/pi already taken out). The real-window pictures put the lit floors far brighter
## against the walls than the plain sum did (tests/station_light.gd DIRECT_GAIN).
const RENDER_GAIN := PI
## The game's ambient energy with the lights on (client/main.gd).
const AMBIENT_ENERGY := 0.12
## Room id -> the light already on its walls between 1.5 and 2.5 m, with the mains (before the albedo).
var fill_rooms := {}
## Vector2i cell -> Vector2(the walls' texel, the ceiling's texel), 0..1 as stored.
var fill_cells := {}
## The fill's share now (1 with the mains and every light up, 0 in the cut).
var fill_k := 0.0
## [material, uniform, gain]: what _apply drives.
var _fill_mats: Array = []
var _fill_tex: ImageTexture

static func _lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722

## The light one spot or omni light throws on point p of a surface facing n with the given energy, as the renderer adds
## it up (no shadows on the station).
static func light_on(l: Light3D, energy: float, p: Vector3, n: Vector3) -> float:
	var rel := l.position - p
	var d := rel.length()
	var spot := l as SpotLight3D
	var reach: float = spot.spot_range if spot else (l as OmniLight3D).omni_range
	var decay: float = spot.spot_attenuation if spot else (l as OmniLight3D).omni_attenuation
	if d < 1e-4 or d >= reach:
		return 0.0
	var ndl := maxf(n.dot(rel / d), 0.0)
	if ndl <= 0.0:
		return 0.0
	var nd := pow(d / reach, 4.0)
	var att := pow(maxf(1.0 - nd, 0.0), 2.0) * pow(d, -decay)
	if spot:
		var cutoff := cos(deg_to_rad(spot.spot_angle))
		var scos := maxf((-rel / d).dot(-spot.transform.basis.z.normalized()), cutoff)
		var rim := maxf(0.0001, (1.0 - scos) / (1.0 - cutoff))
		att *= 1.0 - pow(rim, spot.spot_angle_attenuation)
	return _lum(l.light_color) * energy * ndl * att * RENDER_GAIN

## How much the corruption at t leaves of a surface's brightness (station_surface.gdshader: the grime's tint on a grey).
static func grime(t: float) -> float:
	var dirt := smoothstep(0.2, 0.85, t)
	return lerpf(1.0, 0.74 * 0.2126 + 0.7 * 0.7152 + 0.52 * 0.0722, dirt)

## The light on point p facing n with the mains on, before the albedo: battens, amber lamps, ambient, own (corruption t).
func _lit_at(p: Vector3, n: Vector3, t: float) -> float:
	var sum := AMBIENT_ENERGY * _lum(AMBIENT_LIT) + SELF_LIT * (1.0 - smoothstep(0.2, 0.85, t) * 0.85)
	for i in lv.main_lights.size():
		var l := lv.main_lights[i]
		if l.position.y < LH:
			sum += light_on(l, lv._base_energy[i], p, n)
	for d: Dictionary in lamps:
		sum += light_on(d["light"], LAMP_ENERGY, p, n)
	return sum

func _side_fill() -> void:
	var img := Image.create(maxi(1, lv.W), maxi(1, lv.H), false, Image.FORMAT_RGB8)
	img.fill(Color(0, 0, 0))
	var steps: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var vert: Array = lv.edges[0].vertical
	var hor: Array = lv.edges[0].horizontal
	for r: Dictionary in lv.plan.rooms:
		if int(r.get("level", 0)) != 0 or not Rooms.KINDS.has(str(r.kind)):
			continue
		var wall_sum := 0.0
		var wall_n := 0
		var ceil_sum := 0.0
		var ceil_n := 0
		for y in range(int(r.y), int(r.y) + int(r.h)):
			for x in range(int(r.x), int(r.x) + int(r.w)):
				var c := lv.cell_center(0, x, y)
				var t := lv.corruption(0, x, y)
				ceil_sum += _lit_at(c + Vector3(0, LH - 0.001, 0), Vector3.DOWN, t)
				ceil_n += 1
				for o in steps:
					var e: String
					if o.y != 0:
						e = hor[(y + maxi(o.y, 0)) * lv.W + x]
					else:
						e = vert[y * (lv.W + 1) + x + maxi(o.x, 0)]
					if e != "wall":
						continue
					var nn := Vector3(-o.x, 0, -o.y)
					for h: float in [1.5, 2.0, 2.5]:
						wall_sum += _lit_at(c - nn * (S * 0.5 - WALL_T * 0.5) + Vector3(0, h, 0), nn, t)
						wall_n += 1
		var wall_lit := wall_sum / maxf(1.0, wall_n)
		var wall_want := WALL_TARGET * (NARROW_SHARE if mini(int(r.w), int(r.h)) <= 2 else 1.0)
		var ceil_lit := ceil_sum / maxf(1.0, ceil_n)
		fill_rooms[int(r.id)] = wall_lit
		for y in range(int(r.y), int(r.y) + int(r.h)):
			for x in range(int(r.x), int(r.x) + int(r.w)):
				var g := pow(grime(lv.corruption(0, x, y)), GRIME_POWER)
				var fw := maxf(0.0, wall_want / g - wall_lit)
				var fc := maxf(0.0, CEIL_TARGET / g - ceil_lit)
				var v := Vector2(roundf(clampf(fw / FILL_REF, 0.0, 1.0) * 255.0), roundf(clampf(fc / FILL_REF, 0.0, 1.0) * 255.0)) / 255.0
				img.set_pixel(x, y, Color(v.x, v.y, 0))
				fill_cells[Vector2i(x, y)] = v
	_fill_tex = ImageTexture.create_from_image(img)
	var area := Vector2(lv.W * S, lv.H * S)
	for m: ShaderMaterial in [mat_wall_c, mat_wall_g, mat_ceil]:
		m.set_shader_parameter("fill_tex", _fill_tex)
		m.set_shader_parameter("fill_area", area)
		m.set_shader_parameter("fill_from", FILL_FROM)
		m.set_shader_parameter("fill_to", FILL_TO)
		m.set_shader_parameter("fill", 0.0)
		_fill_mats.append([m, "fill", FILL_REF])
	# The dressing's two materials (the landing props' and the station dressing's steel): only its own cells have any.
	var props: Array[ShaderMaterial] = [mat_props]
	for m: ShaderMaterial in model_mats.values():
		props.append(m)
	if dresser != null and (dresser.get(&"_mats") as Dictionary).has("steel"):
		props.append((dresser.get(&"_mats") as Dictionary)["steel"])
	for m in props:
		m.set_shader_parameter("rise_tex", _fill_tex)
		m.set_shader_parameter("rise_area", area)
		m.set_shader_parameter("rise_from", FILL_FROM)
		m.set_shader_parameter("rise_to", FILL_TO)
		m.set_shader_parameter("rise_storey", LH)
		m.set_shader_parameter("rise", 0.0)
		_fill_mats.append([m, "rise", FILL_PROPS * FILL_REF])

## The fill a station surface of material m shows now at p facing n (what station_surface.gdshader and prop.gdshader add
## to their own light, before the albedo): for checks and the measuring scripts.
func fill_at(m: Material, n: Vector3, p: Vector3) -> float:
	if p.y >= LH:
		return 0.0
	for e: Array in _fill_mats:
		if e[0] != m:
			continue
		var is_prop: bool = e[1] == "rise"
		if not is_prop and n.y >= 0.5:
			return 0.0
		var wall := absf(n.y) < 0.5
		var q := p + n * 0.3 if wall and not is_prop else p
		var v: Vector2 = fill_cells.get(Vector2i(floori(q.x / S), floori(q.z / S)), Vector2.ZERO)
		var up := smoothstep(FILL_FROM, FILL_TO, fposmod(p.y + 0.001, LH)) if wall or is_prop else 1.0
		return float(e[2]) * fill_k * (v.x if wall or is_prop else v.y) * up
	return 0.0

## The power from the block: 0 the mains, 1 the cut, 2 restored.
func set_power(p: int) -> void:
	power = p

func lit() -> bool:
	return power != EMERGENCY

func _process(delta: float) -> void:
	if lv == null:
		return
	if crew != null:
		crew.set(&"frame_dt", delta)
	if link != null:
		_follow_frame()
	_apply()

## Every light and material for the power now. Runs after Level.update_lights (process_priority) so the cut
## holds whatever the main game's blink dial says.
func _apply() -> void:
	var on := lit() or test_break == "lights"
	var level_k := clampf(lv._level, 0.0, 1.0)
	for i in lv.main_lights.size():
		if sections != null and power == EMERGENCY and _applied == power:
			break   # BL1: the sections have them
		var l := lv.main_lights[i]
		l.visible = on and level_k > 0.02
		l.light_energy = lv._base_energy[i] * level_k if on else 0.0
	# LA8: the side rooms' fill goes with the battens, frame by frame (the blink included).
	fill_k = level_k if on and level_k > 0.02 and test_break != "fill" else 0.0
	if sections != null and power == EMERGENCY and _applied == power:
		fill_k = 1.0   # BL1: by the sections' own cells
	for e: Array in _fill_mats:
		var want: float = float(e[2]) * fill_k
		var m: ShaderMaterial = e[0]
		if not is_equal_approx(float(m.get_shader_parameter(e[1])), want):
			m.set_shader_parameter(e[1], want)
	FloorDress.light_turbine(lv, on, level_k)
	if _applied == power:
		if sections != null and power == EMERGENCY:
			sections.call(&"apply")
			_socket_light()
		return
	_applied = power
	for m in _batten_mats:
		m.set_shader_parameter("energy", 1.0 if on else 0.05)
	for d: Dictionary in lamps:
		var l: OmniLight3D = d["light"]
		var em := bool(d["emergency"])
		l.visible = on or em
		l.light_energy = LAMP_ENERGY if on else EM_ENERGY
		l.omni_range = LAMP_REACH if on else EM_REACH
		(d["globe"] as ShaderMaterial).set_shader_parameter("energy", 1.4 if on else (0.7 if em else 0.06))
	for m: ShaderMaterial in [mat_wall_c, mat_wall_g, mat_floor, mat_ceil]:
		m.set_shader_parameter("self_light", SELF_LIT if on else SELF_CUT)
	FloorDress.set_lit(lv, on)
	if dresser != null:
		dresser.set_lit(on)
	lv.ambient_lit = AMBIENT_LIT if on else AMBIENT_CUT
	lv.set_meta(&"near_light", 0.0 if on else NEAR_CUT)
	if socket_lamp != null:
		socket_lamp.set_shader_parameter("color", Color(0.3, 1.0, 0.4) if power == RESTORED else Color(1.0, 0.2, 0.1))
	if sections != null:
		sections.call(&"begin" if power == EMERGENCY else &"rest")
		_socket_light()

## BL1: the station's sections, from the lever's view as it is built; null as it goes.
func take_sections(s: Node3D) -> void:
	sections = s
	_applied = -1

## BL1: the panel's lamp is dead while its section has no light.
func _socket_light() -> void:
	if socket_lamp != null:
		var dead: bool = power == EMERGENCY and sections.call(&"panel_dark")
		var want := 0.06 if dead else 1.2
		if socket_lamp.get_shader_parameter("energy") != want:
			socket_lamp.set_shader_parameter("energy", want)

## What a test reads of the lights now.
func lights() -> Dictionary:
	var battens_on := 0
	for l in lv.main_lights:
		battens_on += int(l.visible and l.light_energy > 0.01)
	var lamps_on := 0
	var em_on := 0
	for d: Dictionary in lamps:
		var l: OmniLight3D = d["light"]
		if l.visible and l.light_energy > 0.01:
			lamps_on += 1
			em_on += int(bool(d["emergency"]))
	return {"battens": lv.main_lights.size(), "battensOn": battens_on, "lamps": lamps.size(), "lampsOn": lamps_on, "emergencyOn": em_on,
		"near": float(lv.get_meta(&"near_light", 0.0)), "ambient": lv.ambient_lit}

# --- the named places ----------------------------------------------------------------------------------

func _box(level: int, at: Vector3, size: Vector3, yaw: float, centre: Vector3, col: Color, what := "sprops") -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	AnnexView.box(lv._st(level, at.x, at.z, what), xf, size, centre, col)

## One modelled piece, in the landing props' shader and its own painted colours.
func _model(what: String, xf: Transform3D) -> void:
	var made := ModelBatch.model(MODELS + what + ".glb")
	var mi := MeshInstance3D.new()
	mi.name = "Station_%s_%d_smodel" % [what, get_child_count()]
	mi.mesh = made[0]
	mi.material_override = model_mats[what]
	mi.transform = xf
	add_child(mi)

func _lvl(at: Vector3) -> int:
	return clampi(int(floorf((at.y + 0.5) / LH)), 0, 1)

func _prim(mesh: PrimitiveMesh, xf: Transform3D, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Level.prop_material(col)
	mi.transform = xf
	add_child(mi)

static func _cyl(r_top: float, r_bot: float, h: float, seg := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

## The stopped turbine at the hall's far end, its shaft down the hall's long side so the sightline from the landing
## ends on the face of its great wheel (client/station_dress.gd rotor()).
func _rotor() -> void:
	var at := _anchor_at(anchors.get("rotor"))
	if at == Vector3.INF:
		return
	at.y = floorf((at.y + 0.5) / LH) * LH
	var along_x := _hall.has_area() and _hall.size.x >= _hall.size.y
	var wall_z := _hall.position.y if _hall.has_area() and not along_x else -INF
	dresser.rotor(at, along_x, wall_z)
	_place("rotor", at)

## The landing at shift change: the striped sill at the lift door, a board of four locker hooks over four
## time-card slots, each slot holding a card.
func _landing() -> void:
	var v := lv._dir_vec(lv.lift_dir)
	var lift_v := Vector3(v.x, 0, v.y)
	var door := lv.cell_center(lv.landing.x, lv.landing.y, lv.landing.z) + lift_v * (S * 0.5)
	var along := Vector3(-v.y, 0, v.x)
	var sill := _anchor_at(anchors.get("sill"))
	if sill == Vector3.INF:
		sill = door - lift_v * 0.2
	sill.y = lv.landing.x * LH + 0.006
	var sa: Variant = anchors.get("sill")
	var half := float((sa as Dictionary).get("width", lv.lift_half * 2.0)) * 0.5 if sa is Dictionary else lv.lift_half
	var st := lv._st(lv.landing.x, sill.x, sill.z, "ssill")
	var a := sill - along * half - lift_v * 0.2
	var b := sill + along * half - lift_v * 0.2
	var c := sill + along * half + lift_v * 0.2
	var d := sill - along * half + lift_v * 0.2
	AnnexView.quad(st, a, b, c, d, Vector2(0, 0), Vector2(half * 2.0 / 0.4, 0), Vector2(half * 2.0 / 0.4, 1), Vector2(0, 1), Vector3.UP, Color.WHITE)
	_place("sill", sill)
	# The four locker hooks (sim/station.gd: four {at, yaw, seat} on the landing's west wall) and the four
	# time-card slots (four on its east wall), each with its card; one point instead draws a row of four hooks.
	var hooks: Variant = anchors.get("lockers")
	if hooks is Array:
		for h: Variant in hooks:
			_hook(h)
	elif hooks != null:
		var at := _anchor_at(hooks)
		if at != Vector3.INF:
			var yaw := _facing(hooks, at)
			for i in 4:
				_hook({"at": at + Basis(Vector3.UP, yaw) * Vector3(-0.54 + i * 0.36, 0, 0), "yaw": yaw - PI})
	for tc: Variant in anchors.get("time_cards", []):
		_card(tc)

## One locker hook on the wall: an iron peg on a wooden board.
func _hook(h: Variant) -> void:
	var at := _anchor_at(h)
	if at == Vector3.INF:
		return
	var yaw := _facing(h, at)
	var lvl := _lvl(at)
	var base := Vector3(at.x, lvl * LH, at.z)
	_model("hook", Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 1.72, 0)))
	_place("locker", at)

## One time-card slot on the wall with its card standing in it (at the anchor's own height).
func _card(c: Variant) -> void:
	var at := _anchor_at(c)
	if at == Vector3.INF:
		return
	var yaw := _facing(c, at)
	var lvl := _lvl(at)
	var y := at.y - lvl * LH
	if y < 0.5:
		y = 1.3
	var base := Vector3(at.x, lvl * LH, at.z)
	_model("card_slot", Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, y, 0)))
	_place("time_card", at)

## The cassette's table beside the lift door.
func _plinth_table() -> void:
	var at := _anchor_at(anchors.get("plinth"))
	if at == Vector3.INF:
		return
	var lvl := _lvl(at)
	var base := Vector3(at.x, lvl * LH, at.z)
	var top := PLINTH_TOP
	_model("table", Transform3D(Basis.IDENTITY, base))
	_plinth = base
	_plinth_top = base.y + top
	_place("plinth", at)

## The crawl under the gallery: a low concrete soffit and cable trays both sides, cables sagging in them.
func _crawl_trays() -> void:
	for c: Vector3i in _crawl:
		var level := c.x
		var mid := lv.cell_center(level, c.y, c.z)
		var base := Vector3(mid.x, level * LH, mid.z)
		_box(level, base, Vector3(S, 0.18, S), 0.0, Vector3(0, 1.32, 0), C_CONCRETE)
		for side: float in [-0.78, 0.78]:
			for h: float in [0.42, 1.0]:
				var along_x := lv.walkable(level, c.y + 1, c.z) or lv.walkable(level, c.y - 1, c.z)
				var off := Vector3(0, h, side) if along_x else Vector3(side, h, 0)
				var size := Vector3(S, 0.05, 0.32) if along_x else Vector3(0.32, 0.05, S)
				_box(level, base, size, 0.0, off, C_STEEL.darkened(0.2))
				var cable := Vector3(S, 0.06, 0.24) if along_x else Vector3(0.24, 0.06, S)
				_box(level, base, cable, 0.0, off + Vector3(0, 0.05, 0), Color(0.08, 0.08, 0.09))
		_place("crawl", base)

## The growths from the anchors (each {at, kind}: a warm pipe collar split open, cracked lagging, a split cable
## tray): AR1, client/station_dress.gd roots each on the run of its kind on the nearest wall. One placed record per
## anchor, at the root it was drawn on.
func _growths() -> void:
	for c: Dictionary in dresser.clusters:
		if c["anchor"] == Vector3.INF:
			continue
		placed.append({"kind": "growth", "at": c["at"], "growth": c["kind"], "anchor": c["anchor"]})
		drawn["growth"] = int(drawn.get("growth", 0)) + 1
## The service cabinet's words: the door plates' type, as large as fits the cabinet's 0.8 m front.
const FUSE_LABEL_PX := 0.0026
## The marked service cabinet against its wall: grey steel, hazard stripes, a stencilled label, the fuse socket
## and its lamp (red while the socket is empty and the power is cut, green once restored).
func _cabinet() -> void:
	var ca: Variant = anchors.get("cabinet")
	var at := _anchor_at(ca)
	if at == Vector3.INF:
		return
	_socket = at
	var yaw := _facing(ca, at)
	var lvl := _lvl(at)
	var base := Vector3(at.x, lvl * LH, at.z)
	_model("cabinet", Transform3D(Basis(Vector3.UP, yaw), base))
	var stripe := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.78, 0.12)
	stripe.mesh = q
	stripe.material_override = mat_sill
	var b := Basis(Vector3.UP, yaw)
	stripe.transform = Transform3D(b, base + b * Vector3(0, 0.12, 0.365))
	add_child(stripe)
	# POL2: lettered like the floor's door plates (client/station_dress.gd _door_plate: the same type, its cream,
	# lit by the room rather than glowing, on the plates' dark enamel), not the brightest thing in the dark.
	var enamel := MeshInstance3D.new()
	enamel.name = "FuseLabelPlate"
	var em := BoxMesh.new()
	em.size = Vector3(0.76, 0.4, 0.006)
	enamel.mesh = em
	enamel.material_override = Level.prop_material(Dress.C_PLATE)
	enamel.transform = Transform3D(b, base + b * Vector3(0, 1.34, 0.363))
	add_child(enamel)
	var label := Label3D.new()
	label.name = "FuseLabel"
	label.text = "SERVICE\nFUSE"
	label.font_size = 64
	label.pixel_size = FUSE_LABEL_PX
	label.modulate = Dress.C_SIGN
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = Transform3D(b, base + b * Vector3(0, 1.34, 0.368))
	add_child(label)
	var lamp := SphereMesh.new()
	lamp.radius = 0.03
	lamp.height = 0.06
	socket_lamp = Level.glow_material(Color(1.0, 0.2, 0.1), 1.2)
	var li := MeshInstance3D.new()
	li.mesh = lamp
	li.material_override = socket_lamp
	li.position = base + b * Vector3(0.2, 1.05, 0.38)
	add_child(li)
	socket_fuse = _fuse_mesh()
	socket_fuse.transform = Transform3D(b * Basis(Vector3.FORWARD, PI * 0.5), base + b * Vector3(0, 1.05, 0.4))
	socket_fuse.visible = false
	add_child(socket_fuse)
	_place("cabinet", at)

# --- props the block moves -------------------------------------------------------------------------------

func _fuse_mesh() -> Node3D:
	var n := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _cyl(0.035, 0.035, 0.16, 10)
	body.material_override = Level.prop_material(Color(0.9, 0.88, 0.82), null, false, 0.0, 0.15)
	n.add_child(body)
	for e: float in [-0.09, 0.09]:
		var cap := MeshInstance3D.new()
		cap.mesh = _cyl(0.04, 0.04, 0.03, 10)
		cap.material_override = Level.prop_material(Color(0.72, 0.58, 0.25))
		cap.position = Vector3(0, e, 0)
		n.add_child(cap)
	return n

func _movables() -> void:
	fuse_node = _fuse_mesh()
	fuse_node.name = "Fuse"
	fuse_node.visible = false
	add_child(fuse_node)
	cassette_node = Node3D.new()
	cassette_node.name = "Cassette"
	var shell := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.19, 0.025, 0.105)
	shell.mesh = bm
	tape_shell = Level.glow_material(CASSETTE_GLOW.darkened(0.45), TAPE_SHELL_GLOW)
	shell.material_override = tape_shell
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cassette_node.add_child(shell)
	var face := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.12, 0.027, 0.05)
	face.mesh = fm
	face.material_override = Level.glow_material(CASSETTE_GLOW.lightened(0.2), TAPE_FACE_GLOW)
	cassette_node.add_child(face)
	_tape_halo = MeshInstance3D.new()
	_tape_halo.name = "Halo"
	var hq := QuadMesh.new()
	hq.size = Vector2(TAPE_HALO, TAPE_HALO)
	_tape_halo.mesh = hq
	_tape_halo.material_override = _halo_material()
	_tape_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tape_halo.position = Vector3(0, 0.03, 0)
	cassette_node.add_child(_tape_halo)
	_tape_light = OmniLight3D.new()
	_tape_light.light_color = CASSETTE_GLOW
	_tape_light.light_energy = TAPE_LIGHT_ENERGY
	_tape_light.omni_range = TAPE_LIGHT_REACH
	_tape_light.omni_attenuation = 1.0
	_tape_light.shadow_enabled = false
	_tape_light.position = Vector3(0, 0.25, 0)
	cassette_node.add_child(_tape_light)
	cassette_node.visible = false
	add_child(cassette_node)

## The halo round the cassette: a soft warm disc, added on top of what is behind it, always facing the camera.
static func _halo_material() -> StandardMaterial3D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 32
	gt.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = gt
	m.albedo_color = Color(CASSETTE_GLOW.r, CASSETTE_GLOW.g, CASSETTE_GLOW.b, 0.55)
	return m

## Where a player's carried thing is drawn: the camera's lower right for this player, at another's hip.
func _carried_at(block: Dictionary, id: String, me: String, side: float) -> Variant:
	if id == me:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			return cam.global_transform * Vector3(0.2 * side, -0.24, -0.42)
	var p := v3(block.get("players", {}).get(id, null))
	if p == Vector3.INF:
		return null
	return p + Vector3(0.22 * side, 0.95, 0.0)

static func _id(v: Variant) -> String:
	var s := str(v)
	return "" if s in ["0", "", "<null>", "null"] else s

## Draws the block's props and works out the prompt for player `me`.
func show_block(block: Variant, me: String) -> void:
	if not block is Dictionary:
		prompt = ""
		return
	var b: Dictionary = block
	set_power(int(b.get("power", 0)))
	var holder := _id(b.get("holder", 0))
	var fuse_at := v3(b.get("fuseAt"))
	if holder.is_empty():
		fuse_node.visible = fuse_at != Vector3.INF and power != RESTORED
		if fuse_node.visible:
			fuse_node.transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), fuse_at + Vector3(0, 0.04, 0))
	else:
		var c: Variant = _carried_at(b, holder, me, 1.0)
		fuse_node.visible = c != null
		if c != null:
			fuse_node.position = c
	if socket_fuse != null:
		socket_fuse.visible = power == RESTORED
	var tape_holder := _id(b.get("cassetteHolder", ""))
	var tape_at := v3(b.get("tapeAt"))
	if not bool(b.get("cassette", false)) and tape_at != Vector3.INF:
		var p := tape_at
		if _plinth != Vector3.INF and Vector2(p.x - _plinth.x, p.z - _plinth.z).length() < 0.6 and p.y < _plinth_top:
			p.y = _plinth_top
		cassette_node.position = p + Vector3(0, 0.014, 0)
		cassette_node.visible = true
		_tape_light.visible = true
		_tape_halo.visible = true
	elif not tape_holder.is_empty():
		var c2: Variant = _carried_at(b, tape_holder, me, -1.0)
		cassette_node.visible = c2 != null
		if c2 != null:
			cassette_node.position = c2
		_tape_light.visible = tape_holder != me
		_tape_halo.visible = tape_holder != me   # not a glare in your own hand
	else:
		cassette_node.visible = false
	prompt = prompt_for(b, me, _socket)
	if prompt == INSTALL_PROMPT and sections != null and sections.call(&"panel_dark"):
		prompt = UNFED_PROMPT
	elif prompt == INSTALL_PROMPT:
		prompt = _panel_line()
	if crew != null:
		crew.call(&"set_power", power)

## WR2: what is said in reach of the panel with the fuse in hand: the key while its socket or its plate is in the picture,
## else where it is.
func _panel_line() -> String:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return INSTALL_PROMPT
	var at := to_global(_socket)
	if cam.is_position_in_frustum(at) or cam.is_position_in_frustum(at + Vector3.UP * PLATE_OVER):
		return INSTALL_PROMPT
	var d := at - cam.global_position
	var off := rad_to_deg(angle_difference(cam.global_rotation.y, atan2(-d.x, -d.z)))
	if absf(off) > PANEL_BACK:
		return PANEL_BEHIND
	if absf(off) < cam.fov * 0.5:
		return PANEL_AHEAD
	return PANEL_LEFT if off > 0.0 else PANEL_RIGHT

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() if a != Vector3.INF and b != Vector3.INF else INF

## What F would do for `me` now, as sim/reactor.gd use() would take it (its order and its reach): take the fuse,
## install it at the socket, pick up the cassette; "" when the rules would refuse. From the host's own block
## (the body the host accepted), never from the drawing.
static func prompt_for(block: Dictionary, me: String, socket: Vector3) -> String:
	if me.is_empty() or str(block.get("status", {}).get(me, "")) != "up":
		return ""
	var feet := v3(block.get("players", {}).get(me, null))
	if feet == Vector3.INF:
		return ""
	var reach := INF if test_break == "reach" else 1.0
	var holder := _id(block.get("holder", 0))
	var emergency := int(block.get("power", -1)) == EMERGENCY
	# Measured across the floor, as the station's rules measure it (sim/station_floor.gd _flat).
	if emergency and holder.is_empty() and _flat(feet, v3(block.get("fuseAt"))) < Marks.FUSE_REACH * reach:
		return FUSE_PROMPT
	if emergency and holder == me and socket != Vector3.INF and _flat(feet, socket) < Marks.FUSE_REACH * reach:
		return INSTALL_PROMPT
	if not bool(block.get("cassette", true)) and _flat(feet, v3(block.get("tapeAt"))) < Marks.TAPE_REACH * reach:
		return TAPE_PROMPT
	return ""

# --- following the room ------------------------------------------------------------------------------------

## The main game hands over its link (client/play_link.gd) and sound library; from then on each frame reads the
## host's newest `reactor` block for the power, the props and the prompt, and the client's interpolated pair of
## snapshots (the same render time every other resident is drawn at) for where the four are.
func follow(play_link: Object, sound: Node) -> void:
	link = play_link
	sfx = sound
	if crew != null:
		crew.set(&"sfx", sound)
		var lit: Array[Vector3] = []
		for d: Dictionary in lamps:
			if bool(d["emergency"]):
				lit.append(to_global(d["at"]))
		crew.set(&"em_lamps", lit)

func _follow_frame() -> void:
	var c: Object = link.call(&"client")
	if c == null:
		return
	var latest: Variant = c.get("latest")
	var block: Variant = (latest as Dictionary).get("reactor") if latest is Dictionary else null
	var me := str(link.call(&"my_id"))
	var was := power
	show_block(block, me)
	if was != EMERGENCY and power == EMERGENCY and sfx != null:
		sfx.call(&"play", "pop")
	if power == EMERGENCY and sfx != null:
		sfx.call(&"set_hum", 0.0, true)
	if crew != null:
		# AV7V: while this player lies downed, nobody is drawn standing in their camera.
		var body: Variant = link.get("body")
		var lies: bool = block is Dictionary and str(((block as Dictionary).get("status", {}) as Dictionary).get(me, "")) == "down" and body != null
		crew.set(&"lying_at", Vector3(body.x, body.y, body.z) if lies else Vector3.INF)
		if lies:
			var solids: Variant = link.call(&"floor_solids")
			crew.set(&"spot_free", func(q: Vector2) -> bool: return Move.clear_at(link.get("plan"), solids, body.level, q.x, q.y, 0.3))
	var rt: Variant = c.get("_rt")
	var br: Array = c.call(&"_bracket", rt if rt != null else INF) if c.has_method(&"_bracket") else []
	if br.size() == 3 and crew != null:
		crew.call(&"show_blocks", (br[0] as Dictionary).get("reactor"), (br[1] as Dictionary).get("reactor"), float(br[2]))
	elif crew != null:
		crew.call(&"show_blocks", block, block, 1.0)

## Whether a player standing at (x, z) metres is in the crawl (sim/station.gd creep_only). RN3: the creep itself is
## client/play_link.gd's (in_crawl, crawl_step_ok), and the host refuses a standing step in (net/host.gd).
func crouch_at(x: float, z: float) -> bool:
	return _crawl.has(Vector3i(0, floori(x / S), floori(z / S)))

## What a check reads of the cassette's glow: drawn, its shell's energy, its own light and halo.
func tape_glow() -> Dictionary:
	return {"drawn": cassette_node.visible, "shell": float(tape_shell.get_shader_parameter("energy")),
		"light": _tape_light.visible and cassette_node.visible, "energy": _tape_light.light_energy, "reach": _tape_light.omni_range,
		"halo": _tape_halo.visible and cassette_node.visible}

## What a check reads: counts, the anchors placed, the lights, the prompt.
func check() -> Dictionary:
	return {"drawn": drawn.duplicate(), "placed": placed.size(), "power": power, "prompt": prompt, "lights": lights()}
