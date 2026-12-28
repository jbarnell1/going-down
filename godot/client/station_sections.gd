# Borrowed light on screen (BL1; the rules are sim/dangers/borrowed_light.gd): the station's lamps by sections in the cut, the
# exit strips along every wall and the letters at the lines. The lever's own view (client/dangers/borrowed_light_view.gd) puts
# one of these under the station's (client/station_view.gd) on a floor with levers, and hands it the records and the host's
# clock; on any other Reactor there is none and the station is as it was.
#
# The section with light has its amber lamps, all of them, and its battens at a part of their light; they come up one after the
# other, by their way from the lever that sent it. The others have none: the strips, and what each player's lamp shows. The
# four are drawn by whatever light is there. When a lamp comes up is the rules' to say (Rules.lamps_of), for the four
# see somebody under a lamp that burns further than somebody in the dark; nothing here tells the rules anything.
#
# A section is told by its letter, its strip's pattern (A one band, B two, C broken) and its colour; never by colour alone.
extends Node3D

const Rules = preload("res://sim/dangers/borrowed_light.gd")
const Level = preload("res://client/level.gd")
const StationView = preload("res://client/station_view.gd")
const PixelFont = preload("res://client/pixel_font.gd")

const COLORS: Array[Color] = [Color(0.52, 1.0, 0.56), Color(0.62, 0.84, 1.0), Color(1.0, 0.72, 0.30)]
const S := 2.0
const FACE := 0.07

## The section with light: its amber lamps and its battens (of client/station_view.gd BATTEN_ENERGY).
const LAMP := 1.6
const LAMP_REACH := 7.0
const LAMP_GLOBE := 1.4
const EMBER := 0.10
const BATTEN := 0.70
const BATTEN_GLOW := 0.75
## The walls' and the ceiling's own light in the section with light, of what they have with the mains (client/station_view.gd
## SELF_LIT and its side rooms' fill). A player's own lamp shows the floor and the foot of the walls far down the hall, so it is by
## the upper walls and the ceiling that a section with light is told from a dark one at the lever.
const SURFACE := 0.8
## The strips: with the mains, in the section with light, in one without. The letters on the walls glow only where there is light:
## elsewhere they are dull, and the one bright letter by a lever is the lever's own.
const STRIP_MAINS := 0.30
const STRIP_LIT := 0.45
const STRIP_DARK := 0.85
const LETTER_LIT := 0.60
const LETTER_DULL := 0.16
## The lamps of the section left behind go out this long after the lever.
const OUT := 0.08

const SND_STRIKE := preload("res://assets/sfx/dangers/borrowed_light/strike.wav")

var view: Node3D = null
var levers: Array[Dictionary] = []
var ht := 0.0
var of := {}
## Per lamp and per batten: [section, when it begins to strike after a pull at each lever, how far up it is now].
var _lamps: Array = []
var _battens: Array = []
var _strips: Array[ShaderMaterial] = []
## Per cell of the lower storey: [cell, section, when its nearest lamp begins to strike after a pull at each lever, its colour in
## the fill's texture, how far up it is now].
var _cells: Array = []
var _fill_img: Image
var _fill_tex: ImageTexture
var _shown := -2
var _since := -INF
var _settled := false
var strip_runs := 0
## The strikes sounded: [lamp, where] (for the tests).
var struck: Array = []

func lay(station: Node3D, plan: Object, both: Array[Dictionary]) -> void:
	view = station
	levers = both
	of = Rules.sections(plan, Rules.rows_of(both))
	var table := Rules.lamps_of(plan, both)
	for d: Dictionary in station.get("lamps"):
		_lamps.append(_seat(table, d["at"]))
	for l: SpotLight3D in (station.get("lv") as Level).main_lights:
		_battens.append(_seat(table, l.position))
	_lay_cells(table)
	_build_strips(plan)
	_build_letters(plan)

func section_at(p: Vector3) -> int:
	return int(of.get(Vector2i(floori(p.x / S), floori(p.z / S)), Rules.A))

func _lay_cells(table: PackedFloat64Array) -> void:
	var lv: Level = view.get("lv")
	_fill_img = Image.create(maxi(1, lv.W), maxi(1, lv.H), false, Image.FORMAT_RGB8)
	_fill_tex = ImageTexture.create_from_image(_fill_img)
	var rooms: Dictionary = view.get("fill_cells")
	for c: Vector2i in of:
		if c.x < 0 or c.y < 0 or c.x >= lv.W or c.y >= lv.H:
			continue
		var best := INF
		var starts := [Rules.FIRST, Rules.FIRST]
		for i in range(0, table.size(), Rules.LAMP_ROW):
			var d := Vector2(table[i] - (c.x + 0.5) * S, table[i + 1] - (c.y + 0.5) * S).length()
			if int(table[i + 2]) == int(of[c]) and d < best:
				best = d
				starts = [table[i + 3], table[i + 4]]
		var room: Vector2 = rooms.get(c, Vector2.ZERO)
		var v := (Vector2.ONE * StationView.SELF_LIT / StationView.FILL_REF + room) * SURFACE
		_cells.append([c, int(of[c]), starts, Color(minf(v.x, 1.0), minf(v.y, 1.0), 0.0), 0.0])

## Which cells the walls and the ceiling take their fill from: these (in the cut), or the side rooms' own.
func _fill_from(tex: Texture2D) -> void:
	for e: Array in view.get("_fill_mats"):
		(e[0] as ShaderMaterial).set_shader_parameter(str(e[1]) + "_tex", tex)

## A lamp by its row in the rules' table.
func _seat(table: PackedFloat64Array, at: Vector3) -> Array:
	for i in range(0, table.size(), Rules.LAMP_ROW):
		if absf(table[i] - at.x) < 0.02 and absf(table[i + 1] - at.z) < 0.02:
			return [int(table[i + 2]), [table[i + 3], table[i + 4]], 0.0]
	return [section_at(at), [Rules.FIRST, Rules.FIRST], 0.0]

## The section with light now (-1: all of them).
func lit() -> int:
	return Rules.lit(levers) if not levers.is_empty() else -1

func panel_dark() -> bool:
	return lit() > Rules.A

## How far up a lamp is `t` seconds after the lever that begins to strike at `starts`.
static func up_of(t: float, starts: float) -> float:
	var on := t - starts
	if on < 0.0:
		return 0.0
	if on > Rules.STRIKE:
		return 1.0
	return [1.0, 0.25, 0.8, 0.45, 1.0][clampi(int(on / Rules.STRIKE * 5.0), 0, 4)]

## Every lamp for the cut. The station's _apply calls it each frame of it; it touches only what changes.
func apply() -> void:
	var now := lit()
	if now < 0:
		return
	var last := Rules.newest(levers)
	var since := float(last["since"])
	if now != _shown or since != _since:
		_shown = now
		_since = since
		_settled = false
		_marks(now)
	if _settled:
		return
	var t := ht - since
	var from := Rules.line_from(levers)
	var still := false
	var lamps: Array = view.get("lamps")
	var heard := {}   # a batten over an amber lamp strikes with it
	for i in _lamps.size():
		var was := float(_lamps[i][2])
		var up := up_of(t, _lamps[i][1][from]) if int(_lamps[i][0]) == now else (0.0 if t >= OUT else was)
		still = still or (int(_lamps[i][0]) == now and t < float(_lamps[i][1][from]) + Rules.STRIKE + 0.1) or t < OUT
		if up == was:
			continue
		if was == 0.0 and t < 6.0 and is_inside_tree():
			_strike(lamps[i]["at"], i)
			heard[_key(lamps[i]["at"])] = true
		_lamps[i][2] = up
		_lamp(lamps[i], up)
	var lv: Level = view.get("lv")
	var glow: Array = view.get("_batten_mats")
	for i in _battens.size():
		var was := float(_battens[i][2])
		var up := up_of(t, _battens[i][1][from]) if int(_battens[i][0]) == now else (0.0 if t >= OUT else was)
		still = still or (int(_battens[i][0]) == now and t < float(_battens[i][1][from]) + Rules.STRIKE + 0.1)
		if up == was:
			continue
		if was == 0.0 and t < 6.0 and is_inside_tree() and not heard.has(_key(lv.main_lights[i].position)):
			_strike(lv.main_lights[i].position, lamps.size() + i)
		_battens[i][2] = up
		lv.main_lights[i].visible = up > 0.0
		lv.main_lights[i].light_energy = lv._base_energy[i] * BATTEN * up
		(glow[i] as ShaderMaterial).set_shader_parameter("energy", lerpf(0.05, BATTEN_GLOW, up))
	var drawn := false
	for row: Array in _cells:
		var up := up_of(t, row[2][from]) if int(row[1]) == now else (0.0 if t >= OUT else float(row[4]))
		if up != float(row[4]):
			row[4] = up
			var at: Vector2i = row[0]
			_fill_img.set_pixel(at.x, at.y, (row[3] as Color) * up)
			drawn = true
	if drawn:
		_fill_tex.update(_fill_img)
	_settled = not still
	if view.get("crew") != null:
		var shine: Array[Vector3] = []
		for i in _lamps.size():
			if float(_lamps[i][2]) > 0.0:
				shine.append(view.to_global(lamps[i]["at"]))
		(view.get("crew") as Object).set(&"em_lamps", shine)

static func _lamp(d: Dictionary, up: float) -> void:
	var l: OmniLight3D = d["light"]
	l.visible = up > 0.0
	l.light_energy = LAMP * up
	l.omni_range = LAMP_REACH
	(d["globe"] as ShaderMaterial).set_shader_parameter("energy", lerpf(EMBER, LAMP_GLOBE, up))

## As the station's own cut left them: every lamp and batten is set again on the next frame of the cut.
func begin() -> void:
	_shown = -2
	_settled = false
	for d: Dictionary in view.get("lamps"):
		_lamp(d, 0.0)
	for row: Array in _lamps:
		row[2] = 0.0
	for row: Array in _battens:
		row[2] = 0.0
	for row: Array in _cells:
		row[4] = 0.0
	_fill_img.fill(Color.BLACK)
	_fill_tex.update(_fill_img)
	_fill_from(_fill_tex)

## The mains are back, or were never gone.
func rest() -> void:
	_shown = -2
	_fill_from(view.get("_fill_tex"))
	_marks(-1)

func _marks(now: int) -> void:
	for i in _strips.size():
		var lit := i % 3 == now
		var up := (LETTER_LIT if lit else LETTER_DULL) if i >= 3 else (STRIP_LIT if lit else STRIP_DARK)
		_strips[i].set_shader_parameter("energy", STRIP_MAINS if now < 0 else up)

static func _key(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x * 20.0), roundi(at.z * 20.0))

func _strike(at: Vector3, i: int) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = SND_STRIKE
	p.bus = &"Effects"
	p.volume_db = -2.0
	p.max_db = 0.0
	p.unit_size = 7.0
	p.max_distance = 40.0
	p.pitch_scale = 0.92 + 0.04 * float(i % 5)
	add_child(p)
	p.position = at
	p.finished.connect(p.queue_free)
	p.play()
	struck.append([i, at])

# --- the marks ---------------------------------------------------------------------------------------------

## A metre of each section's strip, along x.
static func _band(which: int) -> ImageTexture:
	var img := Image.create(32, 8, false, Image.FORMAT_RGB8)
	for x in 32:
		for y in 8:
			var on := y >= 2 and y < 6
			match which:
				Rules.B: on = y < 3 or y >= 5
				Rules.C: on = on and x % 16 < 9
			img.set_pixel(x, y, Color.WHITE if on else Color(0.03, 0.03, 0.03))
	return ImageTexture.create_from_image(img)

## A letter over a piece of its section's strip.
static func letter(which: int) -> ImageTexture:
	var img := Image.create(64, 80, false, Image.FORMAT_RGB8)
	img.fill(Color(0.03, 0.03, 0.03))
	PixelFont.blit(img, Rules.LETTERS[which], Vector2i(12, 4), Color.WHITE, Vector2i(8, 8))
	for x in range(4, 60):
		for y in 12:
			var on := y >= 2 and y < 10
			match which:
				Rules.B: on = y < 4 or y >= 8
				Rules.C: on = on and (x - 4) % 20 < 12
			if on:
				img.set_pixel(x, 65 + y, Color.WHITE)
	return ImageTexture.create_from_image(PixelFont.sharp(img))

func _glow(which: int, tex: Texture2D, text := false) -> ShaderMaterial:
	var m := Level.text_material(tex, STRIP_MAINS) if text else Level.glow_material(COLORS[which], STRIP_MAINS, tex)
	m.set_shader_parameter("color", COLORS[which])
	m.set_shader_parameter("energy", STRIP_MAINS)
	_strips.append(m)
	return m

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u := 1.0) -> void:
	var p := [a, b, c, a, c, d]
	var t := [Vector2(0, 0), Vector2(u, 0), Vector2(u, 1), Vector2(0, 0), Vector2(u, 1), Vector2(0, 1)]
	for i in 6:
		st.set_color(Color.WHITE)
		st.set_uv(t[i])
		st.add_vertex(p[i])

func _mesh(st: SurfaceTool, m: Material, called: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = called
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = Level.LOWER_LAYER
	add_child(mi)

## Along the foot of every wall of the station, on the floor, one piece as long as the wall runs on; a doorway breaks it.
func _build_strips(_plan: Object) -> void:
	var lv: Level = view.get("lv")
	var made: Array[SurfaceTool] = []
	for i in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		made.append(st)
	var hor: Array = lv.edges[0].horizontal
	var vert: Array = lv.edges[0].vertical
	const IN := 0.12
	const WIDE := 0.07
	const Y := 0.014
	for side: int in [0, 1]:
		# Walls across (north and south faces), then along (west and east).
		for line in lv.H:
			var from := -1
			for x in lv.W + 1:
				var c := Vector2i(x, line)
				var on: bool = x < lv.W and of.has(c) and hor[(line + side) * lv.W + x] == "wall"
				if from >= 0 and (not on or of[c] != of[Vector2i(from, line)]):
					var z := float(line + side) * S + (IN if side == 0 else -IN - WIDE)
					var u := float(x - from) * S
					_quad(made[of[Vector2i(from, line)]], Vector3(from * S + 0.1, Y, z), Vector3(x * S - 0.1, Y, z), Vector3(x * S - 0.1, Y, z + WIDE), Vector3(from * S + 0.1, Y, z + WIDE), u)
					strip_runs += 1
					from = -1
				if on and from < 0:
					from = x
		for line in lv.W:
			var from := -1
			for y in lv.H + 1:
				var c := Vector2i(line, y)
				var on: bool = y < lv.H and of.has(c) and vert[y * (lv.W + 1) + line + side] == "wall"
				if from >= 0 and (not on or of[c] != of[Vector2i(line, from)]):
					var x := float(line + side) * S + (IN if side == 0 else -IN - WIDE)
					var u := float(y - from) * S
					_quad(made[of[Vector2i(line, from)]], Vector3(x, Y, from * S + 0.1), Vector3(x, Y, y * S - 0.1), Vector3(x + WIDE, Y, y * S - 0.1), Vector3(x + WIDE, Y, from * S + 0.1), u)
					strip_runs += 1
					from = -1
				if on and from < 0:
					from = y
	for i in 3:
		_mesh(made[i], _glow(i, _band(i)), "Strip" + Rules.LETTERS[i])

## On both walls of the hall, a letter on each side of each line.
func _build_letters(plan: Object) -> void:
	var hall: Rect2 = (plan.get("station") as Dictionary)["hall"]
	var lv: Level = view.get("lv")
	var vert: Array = lv.edges[0].vertical
	var made: Array[SurfaceTool] = []
	for i in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		made.append(st)
	# Between the lagged pipe and the steam line, so that neither hides a stroke of it.
	const W := 0.40
	const H := 0.50
	const UP := 1.98
	for line in 2:
		var row := roundi(float(levers[line]["z"]) / S)
		for south: bool in [true, false]:
			var which := line if south else line + 1
			for west: bool in [true, false]:
				var ex := roundi(hall.position.x / S) if west else roundi(hall.end.x / S)
				# The first whole wall on that side of the line, no farther than the second cell.
				for step in 2:
					var y := row + step if south else row - 1 - step
					if y < 0 or y >= lv.H or vert[y * (lv.W + 1) + ex] != "wall" or int(of.get(Vector2i(ex if west else ex - 1, y), -1)) != which:
						continue
					var x := float(ex) * S + (FACE + 0.012) * (1.0 if west else -1.0)
					# Clear of the lever's own post.
					var z := (float(y) + 0.5) * S
					var h := (W if west else -W) * 0.5
					_quad(made[which], Vector3(x, UP + H * 0.5, z + h), Vector3(x, UP + H * 0.5, z - h), Vector3(x, UP - H * 0.5, z - h), Vector3(x, UP - H * 0.5, z + h))
					break
	for i in 3:
		_mesh(made[i], _glow(i, letter(i), true), "Letter" + Rules.LETTERS[i])

## For checks.
func told() -> Dictionary:
	var up := [0, 0, 0]
	for row: Array in _lamps + _battens:
		if float(row[2]) > 0.0:
			up[int(row[0])] += 1
	return {"lit": lit(), "up": up, "strips": strip_runs}
