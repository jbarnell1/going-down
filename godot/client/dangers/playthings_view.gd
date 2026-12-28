# The playthings on screen (PZ5; the rules are sim/dangers/playthings.gd). One view a toy.
#
# Everything drawn is the host's: how far a stage is wound, how the pieces of the track stand, where the ball got to, how
# many notes have been played back and how many stages are done are all the record's numbers, so one who joins late or
# comes back sees the toy as it was left. The ball's way down goes by the record's `since` in host time. The bars light
# with the host's cue for each note. The aim (press_of) is only what this screen offers.
#
# WHAT IT SAYS WITHOUT WORDS.
#   Three lamps of pale glass on top of every toy: one lights for each finished stage, for good. A lit one is seen across a
#   room and in the count's dark, where the others are as dark as the room.
#   The wind-up   its key turns under a hand and stays where it was let go; the prompt's bar is how far this stage is wound.
#   The marble run the rails of the stage run from piece to piece; a piece's bent channel is as light as they are, so an
#                 open way reads as one line from the top to the bell. The ball falls out where the line is broken and lies
#                 in the tray under that place.
#   The chimes    four bars, four colours, four lengths, the longest the lowest. A bar lights as it sounds. The small studs
#                 over the bars are the tune: one for each of its notes, lit as they are played back, dark again at a
#                 wrong one, when all four bars jump; then the toy plays the tune again. The big red
#                 knob at the left plays it when asked.
#
# The models are the lead's (assets/props/playthings: windup, windup_key with its origin on its axle, marble, marble_turn,
# chimes, chimes_bar); until a file is there a plain stand-in of the same size is drawn. marble_turn unturned joins its
# TOP and its RIGHT as a player sees it. The rails, the ball, the lamps, the lever and the studs are drawn here.
#
# Words: HOLD F  WIND, F  TURN, F  DROP, F  LISTEN, F  PLAY, and nothing else.
# Sounds (SOUNDS): the toys' own, made from arithmetic (assets_src/sfx/dangers/playthings.mjs), and a few the game has.
# A loud one is heard as far as its noise counts, a bar of the chimes about as far as the meter shows it. What a toy is
# doing is heard: the key winds higher as the stage fills and its pawl falls when it is let go before that; the marble
# knocks higher at every piece it gets through, and ends in the tray or on the bell; a wrong note is a dull knock.
# While the Minder is within QUIET_NEAR of a toy its sounds are QUIET_DB quieter,
# easing back over QUIET_EASE metres more, so whoever works it still hears the Minder come; and while the count is spoken
# they make room for it as the floor's waking toys do. As long as that count lasts F is offered at none of them.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/playthings.gd")
const PlayroomView = preload("res://client/playroom_view.gd")
const Toy = preload("res://client/dangers/waking_toys_view.gd")
const MissingPiece = preload("res://sim/dangers/track_gap.gd")

const DIR := "res://assets/props/playthings/"
const WIND_PROMPT := "HOLD F  WIND"
const TURN_PROMPT := "F  TURN"
const DROP_PROMPT := "F  DROP"
const LISTEN_PROMPT := "F  LISTEN"
const PLAY_PROMPT := "F  PLAY"

const BAR_COLOURS: Array[Color] = [PlayroomView.RED, PlayroomView.YELLOW, PlayroomView.GREEN, PlayroomView.BLUE]
const BAR_LONG: Array[float] = [1.0, 0.86, 0.72, 0.58]
const PALE := Color(0.88, 0.86, 0.78)
const DARK := Color(0.17, 0.16, 0.18)
const BRASS := Color(0.70, 0.55, 0.26)
const LAMP_OFF := Color(0.60, 0.67, 0.68)
const LAMP_ON := Color(1.0, 0.72, 0.30)
## Self light: as the floor's props, and of what F would work.
const PLAIN := PlayroomView.SELF_PROPS
const AIMED := 0.95
## The chimes' bars less than that, so that none looked at seems to sound; the knob is always a little brighter.
const AIMED_BAR := 0.65
const KNOB := 0.75

## The key goes round so often for one stage, and never faster than KEY_SPEED (radians a second).
const KEY_TURNS := 3.0
const KEY_SPEED := 6.0
## The marble run: a piece's radius, the front the rails lie on, the top the ball comes from, the bell, the tray.
const PIECE_R := 0.13
const RAIL_Z := 0.30
const BELL := Vector2(0.0, 0.34)
const TRAY_Y := 0.13
const BALL_R := 0.035
const LEVER_FOOT := Vector3(0.655, 1.0, 0.265)
const LEVER_BACK := 0.5
## A bar is lit this long; the bars jump this long at a wrong one.
const LIT := 0.38
const JUMP := 0.35

## MP1: the wheel that a gap waits for, and where a ball falls into the chute under it (assets_src/blender/missing_piece).
const LOST := "res://assets/props/missing_piece/elbow.glb"
const CHUTE_Y := -0.20

const QUIET_NEAR := 8.0
const STOREY := Rules.Move.LEVEL_HEIGHT
const QUIET_EASE := 2.0
const QUIET_DB := 12.0

## Cue -> [file, category, trim, pitch, unit size, how far heard (m)]. The trim holds beside the toy too (max_db). At LOUD
## a sound can be told from the room to some 16 m, the noise's own reach (Rules.SHOWN), and through a wall to some 10.
const OWN := "dangers/playthings/playthings_"
const LOUD := [6.0, 30.0]
const SOUNDS := {
	"wind": [OWN + "wind.ogg", &"effect", 0.0, 0.8, LOUD[0], LOUD[1]],
	"let_go": [OWN + "let_go.ogg", &"effect", 0.0, 1.0, 3.0, 16.0],
	"turn": ["recreation/payroll/stop.wav", &"item", -4.0, 1.2, 1.5, 8.0],
	"lever": ["recreation/payroll/lever.wav", &"effect", 0.0, 1.0, 3.0, 20.0],
	"tick": [OWN + "tick.ogg", &"effect", 0.0, 1.0, 3.0, 16.0],
	"clatter": [OWN + "clatter.ogg", &"effect", 0.0, 1.0, LOUD[0], LOUD[1]],
	"bell": [OWN + "bell.ogg", &"effect", 0.0, 1.0, 4.0, 26.0],
	"note0": [OWN + "bar.ogg", &"effect", 0.0, 0.5, 2.0, 14.0],
	"note1": [OWN + "bar.ogg", &"effect", 0.0, 0.595, 2.0, 14.0],
	"note2": [OWN + "bar.ogg", &"effect", 0.0, 0.707, 2.0, 14.0],
	"note3": [OWN + "bar.ogg", &"effect", 0.0, 0.841, 2.0, 14.0],
	"wrong": [OWN + "wrong.ogg", &"effect", 0.0, 1.0, LOUD[0], LOUD[1]],
	"stage": ["recreation/payroll/pay.wav", &"effect", 0.0, 1.0, 3.0, 30.0],
	"done": ["recreation/payroll/top.wav", &"effect", -2.0, 1.0, 3.0, 30.0],
	"paid": ["prison/teller_ding.ogg", &"ui", 0.0, 1.0, 3.0, 30.0],
}
## The key's pitch as a stage fills (from the "wind" row's), and how fast it gets there; the marble's at each piece on.
const WOUND_PITCH := 1.1
const PITCH_SPEED := 0.6
const PIECE_PITCH := 0.12

static var _streams := {}
static var _meshes := {}

var sort := 0
var lamps: Array[MeshInstance3D] = []
var key: Node3D = null
var pieces: Array[Node3D] = []
var rails: MeshInstance3D = null
var ball: MeshInstance3D = null
var lever: Node3D = null
var bars: Array[Node3D] = []
var studs: Array[MeshInstance3D] = []
var listen: Node3D = null
var body: Node3D = null
var aimed_at := -1
var _aim_light := PLAIN
var glass: ShaderMaterial = null
var winding: AudioStreamPlayer3D = null
## The playing one-offs and the loop with the level each would have, for the quiet near the Minder.
var _players: Array = []
var quiet := 0.0
var _corr := 0.0
var _pv: Object = null
var _mats: Array[ShaderMaterial] = []
var _lit_until: Array[float] = [-1.0, -1.0, -1.0, -1.0]
var _jump_until := -1.0
var _lever_at := -100.0
var _drawn_layout := -1
var _drawn_open := false
var _ticked := -1
## MP1: whether this track is the one with the gap: its lost wheel is the yellow one, once it is back.
var lost: Node3D = null
var _hv: Object = null
var _hv_look := 0
## The floor's plan, for what a wall stands before (press_of).
var plan: Rules.Floor.FloorPlan = null

func build(rec: Dictionary, ctx: Dictionary) -> void:
	plan = ctx.get("plan")
	sort = int((rec["n"] as Array)[0])
	var lv: Variant = ctx.get("level")
	if lv is Node and is_instance_valid(lv):
		if (lv as Node).has_meta(&"playroom"):
			_pv = (lv as Node).get_meta(&"playroom")
			clear_pieces(_pv, lv, rec)
		if (lv as Node).has_method(&"corruption_at"):
			_corr = float((lv as Node).call(&"corruption_at", Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))))
	var size: Vector3 = Rules.SIZE[sort]
	glass = _lit(null, LAMP_OFF)
	match sort:
		Rules.WINDUP:
			body = _piece("windup", _windup_mesh)
			key = _piece("windup_key", _key_mesh)
			key.position = Rules.THINGS[Rules.KEY]
			add_child(key)
			key.rotation.z = key_angle(rec)
		Rules.MARBLE:
			body = _piece("marble", _marble_mesh)
			for j in 4:
				var p := _piece("marble_turn", _turn_mesh)
				p.position = Vector3(Rules.THINGS[Rules.PIECE + j].x, Rules.THINGS[Rules.PIECE + j].y, 0.30)
				p.rotation.z = piece_angle(Rules.piece(int(rec["n"][2]), j))
				# Its run as light as the rails, so that an open way is one line.
				if ResourceLoader.exists(DIR + "marble_turn.glb"):
					p.add_child(_shown("Run", _coloured("run", _run_mesh), _lit(null)))
				add_child(p)
				pieces.append(p)
			if not _gap_rec(rec).is_empty():
				var made: Array = preload("res://client/model_batch.gd").model(LOST)
				var old := pieces[MissingPiece.WHEEL]
				lost = _shown("Lost", made[0], _lit(made[1]))
				lost.position = old.position
				lost.rotation = old.rotation
				remove_child(old)
				old.free()
				add_child(lost)
				pieces[MissingPiece.WHEEL] = lost
			rails = _shown("Rails", null, _lit(null))
			add_child(rails)
			ball = _shown("Ball", _coloured("ball", func(s: SurfaceTool) -> void: _ball(s, Vector3.ZERO, BALL_R, PlayroomView.RED * 1.1)), _lit(null))
			add_child(ball)
			lever = Node3D.new()
			lever.position = LEVER_FOOT
			lever.add_child(_shown("Lever", _coloured("lever", _lever_mesh), _lit(null)))
			add_child(lever)
		Rules.CHIMES:
			body = _piece("chimes", _chimes_mesh)
			for i in Rules.BARS:
				var b := _piece("chimes_bar", _bar_mesh, BAR_COLOURS[i])
				b.position = Vector3(Rules.THINGS[Rules.BAR + i].x, 0.95, 0.28)
				b.scale.z = BAR_LONG[i]
				add_child(b)
				bars.append(b)
			listen = _shown("Listen", _coloured("listen", _knob_mesh), _lit(null))
			listen.position = Rules.THINGS[Rules.LISTEN] + Vector3(0, 0.05, 0)
			_brighten(Rules.LISTEN, KNOB)
			add_child(listen)
			for i in Rules.NOTES[-1]:
				var st := _shown("Stud", _coloured("stud", func(s: SurfaceTool) -> void: _ball(s, Vector3.ZERO, 0.022, Color.WHITE)), glass)
				st.position = Vector3(-0.16 + 0.13 * i, 1.03, 0.06)
				add_child(st)
				studs.append(st)
	add_child(body)
	for i in Rules.STAGES:
		var l := _shown("Lamp%d" % i, _coloured("lamp", func(s: SurfaceTool) -> void: _ball(s, Vector3.ZERO, 0.045, Color.WHITE)), glass)
		# On top; at the chimes on the board behind the bars, left of the studs.
		l.position = Vector3(-0.62 + 0.12 * i, 1.04, 0.06) if sort == Rules.CHIMES else Vector3((i - 1) * 0.16, size.y + (0.01 if sort == Rules.MARBLE else 0.03), size.z * 0.4)
		add_child(l)
		lamps.append(l)
	frame(rec, float(rec["since"]) + 100.0, 0.0)

## The floor's big soft-play pieces are only drawn: one that would stand in this toy or on the floor before it is left out.
static func clear_pieces(pv: Object, lv: Node, rec: Dictionary) -> int:
	var out := 0
	var own := Rules.box_of(rec)
	var yaw := float(rec["yaw"])
	own = own.expand(Vector2(float(rec["x"]) + sin(yaw) * 2.2, float(rec["z"]) + cos(yaw) * 2.2))
	var list: Array = pv.get("pieces")
	for i in list.size():
		var p: Dictionary = list[i]
		if int(p["level"]) != int(rec["level"]):
			continue
		for c: Vector2i in p["cells"]:
			if Rect2(Vector2(c) * PlayroomView.S, Vector2.ONE * PlayroomView.S).intersects(own):
				var n := lv.get_node_or_null("Piece_%s_%d" % [p["kind"], i])
				if n != null:
					(n as Node3D).visible = false
					out += 1
				break
	return out

# --- the pieces and their stand-ins --------------------------------------------------------------------------

## The lead's model `what`, or its stand-in. `tint`: painted this colour.
func _piece(what: String, stand_in: Callable, tint := Color.WHITE) -> MeshInstance3D:
	var path := DIR + what + ".glb"
	if ResourceLoader.exists(path):
		var made: Array = preload("res://client/model_batch.gd").model(path)
		return _shown(what.to_pascal_case(), made[0] if tint == Color.WHITE else _to_paint(made[0]), _lit(made[1], tint))
	return _shown(what.to_pascal_case(), _coloured(what, stand_in), _lit(null, tint))

## The model with all of it marked as its first colour's: the floor's shader paints only what the vertex colour marks
## (red 0), and the pale models bring no marks.
static func _to_paint(mesh: Mesh) -> Mesh:
	var k := "paint:" + mesh.resource_path + str(mesh.get_rid().get_id())
	if not _meshes.has(k):
		var a := mesh.surface_get_arrays(0)
		var marks := PackedColorArray()
		marks.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		marks.fill(Color(0, 1, 1, 1))
		a[Mesh.ARRAY_COLOR] = marks
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_meshes[k] = m
	return _meshes[k]

static func _shown(what: String, mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = what
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## The floor's own lit material: as bright and as faded as the room, and black in the count's dark.
func _lit(picture: Texture2D, tint := Color.WHITE) -> ShaderMaterial:
	var m := Toy.lit_mat(tint, _corr, PLAIN)
	if picture != null:
		m.set_shader_parameter("photo_tex", picture)
		m.set_shader_parameter("mode", 5.0)
		# As bright as the floor's own models are drawn; the shader does the bleaching.
		m.set_shader_parameter("photo_gain", PlayroomView.MODEL_GAIN)
		m.set_shader_parameter("col_a", tint)
		m.set_shader_parameter("col_b", Color.WHITE)
		m.set_shader_parameter("corr_fixed", _corr)
	if _pv != null:
		_pv.call(&"add_lit", m)
	_mats.append(m)
	return m

static func _glow(col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://client/playroom_glow.gdshader")
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", 1.0)
	m.set_shader_parameter("haze", PlayroomView.HAZE)
	m.set_shader_parameter("haze_density", 0.0)
	return m

static func _coloured(name_: String, draw: Callable) -> Mesh:
	if not _meshes.has(name_):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		draw.call(s)
		_meshes[name_] = s.commit()
	return _meshes[name_]

static func _quad(s: SurfaceTool, c: Vector3, u: Vector3, v: Vector3, n: Vector3, col: Color) -> void:
	var p := [c - u - v, c + u - v, c + u + v, c - u + v]
	for i: int in ([0, 2, 1, 0, 3, 2] if u.cross(v).dot(n) > 0.0 else [0, 1, 2, 0, 2, 3]):
		s.set_normal(n)
		s.set_color(col)
		s.set_uv(Vector2.ZERO)
		s.add_vertex(p[i])

## A box from its middle and its whole size.
static func _box(s: SurfaceTool, at: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	for a in 3:
		var n := Vector3.ZERO
		n[a] = 1.0
		var u := Vector3.ZERO
		u[(a + 1) % 3] = h[(a + 1) % 3]
		var v := Vector3.ZERO
		v[(a + 2) % 3] = h[(a + 2) % 3]
		for e: float in [-1.0, 1.0]:
			_quad(s, at + n * h[a] * e, u, v, n * e, col)

static func _rod(s: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, sides := 8) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP).normalized()
	var v := d.cross(u)
	var half := PI / sides
	for k in sides:
		var m := u * cos(TAU * (k + 0.5) / sides) + v * sin(TAU * (k + 0.5) / sides)
		_quad(s, (a + b) * 0.5 + m * r * cos(half), d.cross(m) * r * sin(half), d * a.distance_to(b) * 0.5, m, col)
		for e: float in [-1.0, 1.0]:
			var c := b if e > 0.0 else a
			var p1 := c + (u * cos(TAU * k / sides) + v * sin(TAU * k / sides)) * r
			var p2 := c + (u * cos(TAU * (k + 1) / sides) + v * sin(TAU * (k + 1) / sides)) * r
			for q: Vector3 in ([c, p2, p1] if e > 0.0 else [c, p1, p2]):
				s.set_normal(d * e)
				s.set_color(col)
				s.set_uv(Vector2.ZERO)
				s.add_vertex(q)

static func _ball(s: SurfaceTool, at: Vector3, r: float, col: Color) -> void:
	for i in 6:
		for j in 10:
			var p := func(a: int, b: int) -> Vector3:
				var up := PI * (a / 6.0 - 0.5)
				return Vector3(cos(up) * cos(TAU * b / 10.0), sin(up), cos(up) * sin(TAU * b / 10.0))
			var q: Array = [p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1), p.call(i, j + 1)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				s.set_normal(q[k])
				s.set_color(col)
				s.set_uv(Vector2.ZERO)
				s.add_vertex(at + q[k] * r)

static func _windup_mesh(s: SurfaceTool) -> void:
	_box(s, Vector3(0, 0.10, 0.35), Vector3(1.20, 0.20, 0.70), PlayroomView.BLUE)
	_box(s, Vector3(0, 0.55, 0.33), Vector3(1.04, 0.70, 0.58), PlayroomView.RED)
	_box(s, Vector3(0, 0.75, 0.64), Vector3(0.34, 0.34, 0.06), BRASS)
	_box(s, Vector3(0, 0.95, 0.35), Vector3(1.20, 0.10, 0.70), PlayroomView.YELLOW)
	for x: float in [-0.38, 0.0, 0.38]:
		_rod(s, Vector3(x, 1.0, 0.35), Vector3(x, 1.24, 0.35), 0.13, PALE)
	_box(s, Vector3(0, 1.27, 0.35), Vector3(1.10, 0.06, 0.40), PlayroomView.GREEN)

## A key's bow on its stem, turning about z.
static func _key_mesh(s: SurfaceTool) -> void:
	_rod(s, Vector3(0, 0, -0.06), Vector3(0, 0, 0.10), 0.030, BRASS)
	for x: float in [-1.0, 1.0]:
		_box(s, Vector3(x * 0.12, 0, 0.10), Vector3(0.16, 0.16, 0.035), BRASS)

## The chimes' knob: a big red button with a brass rim and a pale grip across it, that goes round while they play.
static func _knob_mesh(s: SurfaceTool) -> void:
	_rod(s, Vector3(0, 0, -0.06), Vector3(0, 0, 0.03), 0.100, BRASS, 16)
	_rod(s, Vector3(0, 0, 0.03), Vector3(0, 0, 0.06), 0.085, PlayroomView.RED * 1.15, 16)
	_box(s, Vector3(0, 0, 0.07), Vector3(0.14, 0.035, 0.03), PALE)

static func _marble_mesh(s: SurfaceTool) -> void:
	_box(s, Vector3(0, 0.95, 0.12), Vector3(1.40, 1.70, 0.24), PlayroomView.BLUE * 0.62)
	_box(s, Vector3(0, 0.05, 0.15), Vector3(1.40, 0.10, 0.30), PALE)
	for x: float in [-0.68, 0.68]:
		_box(s, Vector3(x, 0.92, 0.15), Vector3(0.04, 1.76, 0.30), PlayroomView.YELLOW)
	_box(s, Vector3(0, 0.10, 0.29), Vector3(1.32, 0.05, 0.02), PALE)
	_rod(s, Vector3(BELL.x, BELL.y - 0.07, 0.24), Vector3(BELL.x, BELL.y - 0.07, 0.34), 0.075, BRASS, 12)

## A round piece with its bent channel: unturned it joins its top and its right.
static func _turn_mesh(s: SurfaceTool) -> void:
	_rod(s, Vector3(0, 0, -0.06), Vector3(0, 0, 0.0), PIECE_R, DARK, 16)
	_run_mesh(s)

static func _run_mesh(s: SurfaceTool) -> void:
	var last := Vector3(0, PIECE_R, 0.012)
	for k in range(1, 7):
		var a := PI * 0.5 * k / 6.0
		var p := Vector3(PIECE_R - cos(a) * PIECE_R, PIECE_R - sin(a) * PIECE_R, 0.012)
		_rod(s, last, p, 0.022, PALE)
		last = p

static func _lever_mesh(s: SurfaceTool) -> void:
	_rod(s, Vector3.ZERO, Vector3(0, 0.17, 0.05), 0.016, BRASS)
	_ball(s, Vector3(0, 0.19, 0.055), 0.036, PlayroomView.RED)

static func _chimes_mesh(s: SurfaceTool) -> void:
	_box(s, Vector3(0, 0.82, 0.25), Vector3(1.40, 0.16, 0.50), PlayroomView.GREEN)
	for x: float in [-0.62, 0.62]:
		_box(s, Vector3(x, 0.37, 0.25), Vector3(0.12, 0.74, 0.44), PALE)
	_box(s, Vector3(0, 0.95, 0.03), Vector3(1.40, 0.10, 0.06), PALE)
	_box(s, Vector3(0, 0.40, 0.25), Vector3(1.20, 0.08, 0.10), PlayroomView.YELLOW)

static func _bar_mesh(s: SurfaceTool) -> void:
	_box(s, Vector3.ZERO, Vector3(0.24, 0.06, 0.34), Color.WHITE)

# --- the track ------------------------------------------------------------------------------------------------

## A piece's turn on screen for its way: a quarter clockwise each, as a player before it sees it.
static func piece_angle(way: int) -> float:
	return -PI * 0.5 * way

static func _mid(j: int) -> Vector2:
	var v: Vector3 = Rules.THINGS[Rules.PIECE + j]
	return Vector2(v.x, v.y)

static func _side(j: int, side: int) -> Vector2:
	return _mid(j) + [Vector2.UP * -1.0, Vector2.RIGHT, Vector2.DOWN * -1.0, Vector2.LEFT][side] * PIECE_R

## The track of a layout: its rails, each the points from where it begins to where it ends: to the first piece, from each
## to the next, and to the bell. In the board's own x and height.
static func track(layout: int) -> Array:
	var out: Array = []
	var from := Vector2(0.0, 1.74)
	for j in 5:
		var pts := PackedVector2Array([from])
		if j > 0:
			var side: int = Rules.sides(layout, j - 1)[1]
			pts.append(from + (from - _mid(j - 1)).normalized() * 0.07)
			if side == 2:
				pts[1] = from + Vector2(0, -0.02)
		if j < 4:
			var s: int = Rules.sides(layout, j)[0]
			var end := _side(j, s)
			# From above it comes down onto the piece; from the side it comes in along a slope.
			pts.append(end + (Vector2(0, 0.02) if s == 0 else Vector2(0.10 if s == 1 else -0.10, 0.03)))
			pts.append(end)
			from = _side(j, Rules.sides(layout, j)[1])
		else:
			pts.append(BELL)
		out.append(pts)
	return out

## `gap` (MP1): the rail that leaves the lost wheel begins clear of the chute's mouth under it.
static func _rails_mesh(layout: int, gap := false) -> Mesh:
	return _coloured("rails%d%s" % [layout, ":gap" if gap else ""], func(s: SurfaceTool) -> void:
		var all := track(layout)
		if gap:
			var cut := PackedVector2Array()
			for k in range(4, 11):
				cut.append(_along(all[MissingPiece.WHEEL + 1], k / 10.0))
			all[MissingPiece.WHEEL + 1] = cut
		for pts: PackedVector2Array in all:
			for i in pts.size() - 1:
				_rod(s, Vector3(pts[i].x, pts[i].y, RAIL_Z), Vector3(pts[i + 1].x, pts[i + 1].y, RAIL_Z), 0.022, PALE))

static func _along(pts: PackedVector2Array, u: float) -> Vector2:
	var whole := 0.0
	for i in pts.size() - 1:
		whole += pts[i].distance_to(pts[i + 1])
	var left := whole * clampf(u, 0.0, 1.0)
	for i in pts.size() - 1:
		var d := pts[i].distance_to(pts[i + 1])
		if left <= d and d > 0.0:
			return pts[i].lerp(pts[i + 1], left / d)
		left -= d
	return pts[-1]

## Where the ball is `t` seconds after it was dropped, bound for `to`: on the rails, through the pieces that are right, and
## then down past the one that is not, into the tray; or on the bell.
static func ball_at(layout: int, to: int, t: float) -> Vector2:
	var rails_ := track(layout)
	if t < Rules.RUN_IN:
		return _along(rails_[0], t / Rules.RUN_IN)
	var j := mini(int((t - Rules.RUN_IN) / Rules.RUN_STEP), 4)
	if j < to:
		var u := (t - Rules.RUN_IN - Rules.RUN_STEP * j) / Rules.RUN_STEP
		# A quarter of the time through the piece, the rest along the rail to the next.
		if u < 0.25:
			var a := _side(j, Rules.sides(layout, j)[0])
			var b := _side(j, Rules.sides(layout, j)[1])
			var v := u / 0.25
			return a.lerp(_mid(j), v * 2.0) if v < 0.5 else _mid(j).lerp(b, v * 2.0 - 1.0)
		return _along(rails_[j + 1], (u - 0.25) / 0.75)
	if to >= 4:
		return BELL
	var edge := _side(to, Rules.sides(layout, to)[0])
	var f := clampf((t - Rules.RUN_IN - Rules.RUN_STEP * to) / Rules.FALL, 0.0, 1.0)
	return Vector2(edge.x + 0.05 * f * signf(edge.x + 0.01), lerpf(edge.y, TRAY_Y, f * f))

# --- the host's news ----------------------------------------------------------------------------------------------

func event(e: Dictionary, ht: float) -> void:
	match str(e.get("type", "")):
		"dangerCue":
			var cue := str(e["cue"])
			if SOUNDS.has(cue):
				_play(cue)
			if cue.begins_with("note"):
				_lit_until[int(cue.substr(4))] = ht + LIT
			elif cue == "wrong":
				_jump_until = ht + JUMP
			elif cue == "lever":
				_lever_at = ht
				_ticked = -1
		"dangerFound":
			if str(e.get("playerId", "")) == my_id():
				_play("paid")

func _at() -> Vector3:
	return (global_transform if is_inside_tree() else transform) * Vector3(0, 1.0, 0.35)

func _play(cue: String) -> AudioStreamPlayer3D:
	var row: Array = SOUNDS[cue]
	var p := play_cue(stream(row[0]), _at(), row[1], row[2])
	_place(p, row)
	return p

## A row's own pitch, reach and trim on a player just begun. The trim and the quiet are taken off the most it may play at
## as well (max_db): close by, a sound stands at that, and lowering its level alone took next to nothing off it there.
func _place(p: AudioStreamPlayer3D, row: Array) -> void:
	p.pitch_scale = row[3]
	p.unit_size = row[4]
	p.max_distance = row[5]
	p.max_db = float(row[2]) - quiet
	p.volume_db -= quiet
	_players.append([p, quiet])

static func stream(file: String, loop := false) -> AudioStream:
	var k := file + (":loop" if loop else "")
	if not _streams.has(k):
		var st: AudioStream = load("res://assets/sfx/" + file)
		if loop:
			st = st.duplicate()
			(st as AudioStreamOggVorbis).loop = true
		_streams[k] = st
	return _streams[k]

## How much quieter a toy at `at` plays now (dB): the Minder near it, or the count being spoken.
static func quiet_for(at: Vector3, resident: Variant, near := QUIET_NEAR) -> float:
	if not resident is Dictionary:
		return 0.0
	var r: Dictionary = resident
	# On the other storey it is no nearer than that sounds: a hush there would say it is close by.
	if absf(float(r.get("y", 0.0)) + 1.0 - at.y) > STOREY * 0.5:
		return 0.0
	var d := at.distance_to(Vector3(float(r.get("x", INF)), float(r.get("y", 0.0)) + 1.0, float(r.get("z", INF))))
	return QUIET_DB * (1.0 - clampf((d - near) / QUIET_EASE, 0.0, 1.0))

func _near_quiet(resident: Variant) -> float:
	return quiet_for(_at(), resident)

func _count_quiet() -> float:
	if _hv == null or not is_instance_valid(_hv):
		_hv = null
		_hv_look -= 1
		if _hv_look <= 0 and is_inside_tree():
			_hv_look = 30
			_hv = get_tree().root.find_child("HideView", true, false)
	if _hv == null:
		return 0.0
	return {"hide": Toy.DUCK_DB, "seek": Toy.DUCK_SEARCH_DB}.get(String(_hv.get("count_phase")), 0.0)

## Every playing sound of the toy brought to `quiet` under its own level.
func _hush(delta: float) -> void:
	var want := maxf(_near_quiet(base.get("resident") if base != null else null), _count_quiet())
	quiet = move_toward(quiet, want, QUIET_DB / 0.25 * delta) if delta > 0.0 else want
	var kept: Array = []
	for row: Array in _players:
		if is_instance_valid(row[0]) and not (row[0] as Node).is_queued_for_deletion():
			var p := row[0] as AudioStreamPlayer3D
			p.volume_db -= quiet - float(row[1])
			p.max_db -= quiet - float(row[1])
			row[1] = quiet
			kept.append(row)
	_players = kept

# --- every frame ------------------------------------------------------------------------------------------------------

static func key_angle(rec: Dictionary) -> float:
	var n: Array = rec["n"]
	return -TAU * KEY_TURNS * (int(n[1]) + int(n[2]) / 100.0)

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	var n: Array = rec["n"]
	for i in lamps.size():
		lamps[i].material_override = _lamp_glow() if i < int(n[1]) else glass
	if _pv == null:
		var on := 1.0 if lit(_at()) else 0.0
		for m in _mats:
			m.set_shader_parameter("energy", on)
	match sort:
		Rules.WINDUP:
			_wind(rec, delta)
		Rules.MARBLE:
			_roll(rec, ht, delta)
		Rules.CHIMES:
			for i in bars.size():
				var on := ht < _lit_until[i]
				(bars[i] as MeshInstance3D).material_overlay = _bar_glow(i) if on else null
				var jump := 0.012 * absf(sin(ht * 50.0)) if ht < _jump_until else 0.0
				bars[i].position.y = 0.95 + jump - (0.008 if on else 0.0)
			for i in studs.size():
				studs[i].visible = i < int(n[3]) and int(n[1]) < Rules.STAGES
				studs[i].material_override = _lamp_glow() if i < int(n[2]) else glass
			listen.rotation.z = move_toward(listen.rotation.z, listen.rotation.z - 1.0, 2.5 * delta) if StringName(str(rec["state"])) == &"tune" else listen.rotation.z
	_hush(delta)

func _wind(rec: Dictionary, delta: float) -> void:
	var want := key_angle(rec)
	key.rotation.z = want if absf(want - key.rotation.z) > TAU else move_toward(key.rotation.z, want, KEY_SPEED * delta)
	var on := int(rec["n"][3]) == 1
	if on == (winding != null):
		if on:
			winding.pitch_scale = move_toward(winding.pitch_scale, wind_pitch(rec), PITCH_SPEED * delta)
		return
	if on:
		var row: Array = SOUNDS["wind"]
		winding = play_loop(stream(row[0], true), _at(), row[1], row[2])
		_place(winding, row)
		winding.pitch_scale = wind_pitch(rec)
	else:
		winding.queue_free()
		winding = null
		if int(rec["n"][2]) > 0:
			_play("let_go")

## The winding's pitch: higher the nearer this stage is to its end.
static func wind_pitch(rec: Dictionary) -> float:
	return lerpf(float(SOUNDS["wind"][3]), WOUND_PITCH, int((rec["n"] as Array)[2]) / 100.0)

## MP1: the gap in this track as this screen has it, or {}.
func _gap_rec(rec: Dictionary) -> Dictionary:
	return Rules.gap_of(rec, (base.get("block") as Dictionary).get("r", [])) if base != null and base.get("block") is Dictionary else {}

## MP1: where a ball is `t` seconds after it was sent down a track with a gap: along the rails, and over the last of them
## into the chute's mouth. INF: it is in there.
static func ball_to_gap(layout: int, t: float) -> Vector2:
	var at := Rules.RUN_IN + Rules.RUN_STEP * MissingPiece.WHEEL
	if t < at:
		return ball_at(layout, MissingPiece.WHEEL, t)
	var f := (t - at) / Rules.FALL
	if f >= 1.0:
		return Vector2.INF
	var edge := _side(MissingPiece.WHEEL, Rules.sides(layout, MissingPiece.WHEEL)[0])
	var mid := _mid(MissingPiece.WHEEL)
	return Vector2(lerpf(edge.x, mid.x, minf(1.0, f * 1.6)), lerpf(edge.y, mid.y + CHUTE_Y, f * f))

## MP1: the ball, the lever and the lost wheel while the gap's own record goes on (its state and since).
func _roll_gap(gap: Dictionary, ht: float) -> void:
	var state := str(gap["state"])
	var t := ht - float(gap["since"])
	lost.visible = not state in ["open", "run"]
	var at := Vector2(0.0, 1.76)
	if state == "run":
		at = ball_to_gap(_drawn_layout, t)
	elif state in ["last", "whole"]:
		at = ball_at(_drawn_layout, 4, t if state == "last" else 100.0)
	ball.visible = at.is_finite()
	if ball.visible:
		ball.position = Vector3(at.x, at.y, RAIL_Z + 0.03)
	if state in ["run", "last"]:
		var j := mini(int((t - Rules.RUN_IN) / Rules.RUN_STEP), 3) if t >= Rules.RUN_IN else -1
		if j > _ticked and j < (MissingPiece.WHEEL if state == "run" else 4):
			_ticked = j
			_play("tick").pitch_scale += PIECE_PITCH * j
	else:
		_ticked = -1
	lever.rotation.x = LEVER_BACK * clampf(1.0 - t / 0.4, 0.0, 1.0) if state in ["run", "last"] else 0.0
	_brighten(Rules.LEVER, AIMED if int(base.get("press")) == MissingPiece.BALL else PLAIN)

func _roll(rec: Dictionary, ht: float, delta: float) -> void:
	var n: Array = rec["n"]
	for j in 4:
		var want := piece_angle(Rules.piece(int(n[2]), j))
		# Always on round the same way: the quarter it was asked for, never back.
		var left := fposmod(pieces[j].rotation.z - want, TAU)
		pieces[j].rotation.z = wrapf(pieces[j].rotation.z - minf(left, 9.0 * delta), -PI, PI) if left < TAU - 0.01 else want
	var gap := _gap_rec(rec) if lost != null and Rules.gapped(rec) else {}
	var open := not gap.is_empty() and str(gap["state"]) in ["open", "run"]
	if int(n[3]) != _drawn_layout or open != _drawn_open:
		_drawn_layout = int(n[3])
		_drawn_open = open
		rails.mesh = _rails_mesh(_drawn_layout, open)
	if lost != null and Rules.gapped(rec):
		if not gap.is_empty():
			_roll_gap(gap, ht)
			return
	ball.visible = true
	if lost != null:
		lost.visible = true
	var t := ht - float(rec["since"])
	var running := StringName(str(rec["state"])) == &"run"
	var to := int(n[4])
	# Lying where the last one ended: in the tray under the place, or on the bell; a new stage's ball waits at the top.
	var at := ball_at(_drawn_layout, to, t if running else 100.0)
	if not running and to == 4:
		at = Vector2(0.0, 1.76)
	ball.position = Vector3(at.x, at.y, RAIL_Z + 0.03)
	if running:
		var j := mini(int((t - Rules.RUN_IN) / Rules.RUN_STEP), 3) if t >= Rules.RUN_IN else -1
		if j > _ticked and j <= to:
			_ticked = j
			_play("tick").pitch_scale += PIECE_PITCH * j
	lever.rotation.x = LEVER_BACK * clampf(1.0 - (ht - _lever_at) / 0.4, 0.0, 1.0)

static var _on: ShaderMaterial = null
static func _lamp_glow() -> ShaderMaterial:
	if _on == null:
		_on = _glow(LAMP_ON)
	return _on

static var _bar_glows := {}
static func _bar_glow(i: int) -> ShaderMaterial:
	if not _bar_glows.has(i):
		_bar_glows[i] = _glow(BAR_COLOURS[i].lerp(Color.WHITE, 0.35))
	return _bar_glows[i]

# --- the aim ----------------------------------------------------------------------------------------------------------

static func prompt_of(i: int) -> String:
	if i == Rules.KEY:
		return WIND_PROMPT
	if i < Rules.LEVER:
		return TURN_PROMPT
	return DROP_PROMPT if i == Rules.LEVER else (LISTEN_PROMPT if i == Rules.LISTEN else PLAY_PROMPT)

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var i := -1
	if not look.is_empty() and int(look["level"]) == int(rec["level"]) and not (base != null and base.get("counting") == true):
		i = Rules.aimed(rec, look["at"], float(look["yaw"]), float(look["pitch"]), plan, aimed_at)
	var by := AIMED if i < Rules.BAR else (PLAIN if str(rec["state"]) == "tune" else AIMED_BAR)
	if i != aimed_at or by != _aim_light:
		_brighten(aimed_at, KNOB if aimed_at == Rules.LISTEN else PLAIN)
		_brighten(i, by)
		aimed_at = i
		_aim_light = by
	return [] if i < 0 else [prompt_of(i), i]

## The prompt's bar at the wind-up: how far this stage is wound, a hand on it or not.
func press_fill_of(rec: Dictionary, _holding: bool) -> float:
	return int((rec["n"] as Array)[2]) / 100.0 if aimed_at == Rules.KEY else -1.0

func _brighten(i: int, by: float) -> void:
	var n: Node3D = null
	if i == Rules.KEY:
		n = key
	elif i == Rules.LEVER:
		n = lever.get_child(0)
	elif i == Rules.LISTEN:
		n = listen
	elif i >= Rules.BAR:
		n = bars[i - Rules.BAR]
	elif i >= Rules.PIECE:
		n = pieces[i - Rules.PIECE]
	if n != null:
		((n as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("self_light", by)
