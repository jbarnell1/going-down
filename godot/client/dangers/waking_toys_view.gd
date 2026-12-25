# Toys that wake (DG3): how a sleepy toy looks and sounds. Rules: sim/dangers/waking_toys.gd. Everything here follows
# the record's state, since (host time) and n = [colourway, wakers], so every screen shows and plays the same moment.
#
# The toy, our own: a fat little crescent moon of soft plastic sitting on two stubby feet against a wall, about a shin
# high, eyes shut in two lid slits, a round speaker grille for a mouth. Three sun-faded colourways (pale yellow,
# faded blue, faded pink). Built here from code (a tapered arc, swept), under 1,500 triangles.
#   asleep   eyes shut: the slits keep only a faint glow (two low dashes in the dark), still, silent;
#   aware    the eyes open a crack and glow, the body breathes, and it snores (soft electronic snore, every 2 s);
#   waking   a rising electronic chirp (a toy booting up, a yawn); it rocks, the eyes widen;
#   singing  a loud tinny tune (our own, square and triangle voices, a little crushed; the same tune for every toy, so
#            it is learnt); it bounces on its feet in time, the eyes wide and pulsing, the grille glowing;
#   back to asleep from waking (the cue "mumble"): the chirp stalls into a falling two-note grumble, it settles;
#   spent    a battery run-down groan, the eyes dim out, the head droops.
# Never a music box (that is the Minder's), never a squeak (the tiles'), never the shop toy's tin wind.
# No light of its own (glow materials only), no collision, nothing decided here.
# The body is drawn in the Playroom's own lit material (client/playroom_shade.gdshader, registered with the floor's
# view as the Minder's body is): as bright and hazy as the room round it, bleached further from the lift, and black in
# the count's dark and the lift's blink. In the dark the grille is off and the eyes are off while it sleeps; from aware
# on they keep only a faint slit (EYE_DARK), so a toy near you can still be told in the dark.
#
# Sounds are made here from arithmetic (no files), once per run, their loudness set in the stream to the game's mix
# (the base's play_cue: Sfx.BASE_DB, max_db 0, the category's bus and distances), each started part way in by
# seconds_in() so every screen hears the same moment.
extends "res://client/dangers/kind_view.gd"

const Toys = preload("res://sim/dangers/waking_toys.gd")
const PlayroomView = preload("res://client/playroom_view.gd")
const Settings = preload("res://sim/settings.gd")

const RATE := 22050
## The colourways: the floor's own faded yellow, blue and red (playroom_view.gd PAL), so a toy is one family with the
## slides, mats and padding round it: the same colours, bleached the same way further from the lift (BLEACH_SHARE 1,
## the floor's own `_tone`), the same baked-in light (SELF_LIGHT, the props'), the same wear (GRIME) and the same
## light and dark over its shape as the tube slides (SHADE from LIGHT_DIR). It never glows: only its eyes and grille do.
const COLOURS: Array[Color] = [PlayroomView.YELLOW, PlayroomView.BLUE, PlayroomView.RED]
const BLEACH_SHARE := 1.0
## The feet: the pale grey of the slides' flanges.
const FOOT := Color(0.84, 0.84, 0.8)
## The wear and the shape's own light and dark, as the floor's tube slides (playroom_view.gd PIECE_GRIME, SLIDE_SHADE).
const GRIME := 0.15
const SHADE := 0.24
const LIGHT_DIR := Vector3(0.36, 0.8, -0.48)
## While the Playroom counts every toy sound is quieter (live settings danger.waking_toys.duck_count and duck_search):
## DUCK_DB while the count is spoken (the call to hide, the numbers, the bell), so a song never masks it; DUCK_SEARCH_DB
## in the search, where only the Minder's music box plays, so the crew still hears the song that turned it.
const DUCK_DB := 10.0
const DUCK_SEARCH_DB := 4.0
## The duck eases in and out over this long (host time): never a jump in one frame.
const DUCK_EASE := 0.3
## In the count's dark the plastic's colour is this share of its lit colour (the room is lit only by the player's near
## light and the dim night then, and the bare plastic came out lighter than the padding behind it; measured).
## A colourway lighter than the floor's average plastic (the yellow) comes down to that average in the dark, so it is no
## lighter than the padding round it; the blue and the red are at or under it and keep their colour (gain 1).
static func dark_skin(col: Color) -> float:
	var y := func(c: Color) -> float:
		var l := c.srgb_to_linear()
		return l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722
	var mean := 0.0
	for c: Color in PlayroomView.PAL:
		mean += y.call(c)
	mean /= float(PlayroomView.PAL.size())
	return minf(1.0, mean / maxf(y.call(col), 0.0001))
const DARK := Color(0.13, 0.12, 0.14)
## The eyes' and grille's glow: a warm amber, unlike the Playroom's green glow-in-the-dark stars and signs.
const EYE := Color(1.0, 0.72, 0.34)
## Eye glow (emission energy) by state, and the share kept in the dark.
const EYE_ASLEEP := 0.3
## Low enough that the brightest eye pixel stays amber through the tape look: the eye colour times its glow keeps every
## channel under white (it clipped to white at 4.2 and 6, and still at 1.4 to 2.8, measured in the pictures).
const EYE_AWARE := 0.6
const EYE_WAKE := 0.8
const EYE_SING := 1.0
## The grille's glow while it sings, at its peak (it clipped to white at 2.2).
const GRILLE_SING := 1.0
## In the dark: the eyes' glow from aware on (asleep they are off), and none from the grille.
const EYE_DARK := 0.5
## The toy is drawn this many times its modelled size (about 0.55 m high, knee high: it must read as a toy across a
## room), and lights itself this much in the Playroom's lit material (as the floor's props).
const SIZE := 1.7
const SELF_LIGHT := PlayroomView.SELF_PROPS
## The eye slits' height (m) shut, a crack open, wide.
const SLIT_SHUT := 0.003
const SLIT_CRACK := 0.011
const SLIT_WIDE := 0.026
## The body: the arc's centre over the floor, its radius, the swept tube's fattest and thinnest half-thickness, depth.
const ARC_Y := 0.19
const ARC_R := 0.13
const FAT := 0.09
const THIN := 0.018
const DEPTH := 1.15
const ARC_FROM := deg_to_rad(62.0)
const ARC_TO := deg_to_rad(298.0)
const RINGS := 36
const SIDES := 16
## The tune: an eighth-note step (s), 32 steps (4 s): semitones over C5, -99 a rest. Our own. The bass under it, one
## note per eight steps (semitones over C3).
const STEP := 0.125
## It opens falling (never the rising major triad of the count's call to hide, sfx.gd XYLO_PITCH).
const TUNE: Array[int] = [7, 4, 0, 4, 7, 12, 7, -99, 9, 5, 2, 5, 9, 14, 9, -99, 4, 7, 11, 16, 14, 11, 7, 4, 5, 4, 2, -1, 0, -99, 0, -99]
const BASS: Array[int] = [0, 2, 4, 7]
const C5 := 523.25
const C3 := 130.81
## The mix (the base's play_cue; assets/sfx/MIX.md): each sound's loudness is set in its stream to a target inside its
## category's band (KindView.BANDS, the base's simple loudness: the RMS of the part above -50 dBFS), and it plays at
## the voice's level (Sfx.BASE_DB) with max_db 0 on the category's bus and distances. The song is the cost and the
## loudest (the top of the effects' band), the yawn a warning to notice, the run-down and the snore under it, the
## mumble small and close (an item). Category, loudness target (dBFS) and the farthest it is heard (m; the category's
## own unless shorter).
const SOUNDS := {
	"song": [&"effect", -19.6, 30.0],
	"yawn": [&"effect", -21.0, 30.0],
	"down": [&"effect", -22.5, 30.0],
	"snore": [&"effect", -23.5, 9.0],
	"mumble": [&"item", -21.5, 8.0],
}
## Never louder than this in a stream (dBFS): under the base's PEAK_MAX_DB with a margin.
const PEAK_CAP_DB := -1.5
## An aware toy's snore starts this far into its 2 s breath, at the purr, so the first thing heard is a machine.
const SNORE_FROM := 1.15
## Sound lengths (s).
const SNORE_TIME := 2.0
const YAWN_TIME := 1.5
const MUMBLE_TIME := 0.6
const DOWN_TIME := 0.8

static var _sounds := {}
static var _mesh: ArrayMesh

var _colour := 0
var _body: Node3D
var _eyes: Array[MeshInstance3D] = []
var _eye_mat: StandardMaterial3D
var _skin: ShaderMaterial
## The plastic in the count's dark (dark_skin() of its colour), swapped in as the room goes dark.
var _skin_dark: ShaderMaterial
var _body_mi: MeshInstance3D
## The duck now (dB) and the host time it was last eased at.
var _duck := 0.0
var _duck_ht := -1.0
var _grille_mat: StandardMaterial3D
## The floor's view (client/playroom_view.gd), when there is one: its count_dark is the count's dark.
var _pv: Object = null
var _player: AudioStreamPlayer3D
var _playing := ""
## The screen's count (client/hide_view.gd, its count_phase), found once in the tree; null headless.
var _hv: Object = null
var _hv_look := 0

# --- building --------------------------------------------------------------------------------------------------------

func build(rec: Dictionary, ctx: Dictionary) -> void:
	var n: Array = rec.get("n", [0, 0])
	_colour = clampi(int(n[0]) if n.size() > 0 else 0, 0, COLOURS.size() - 1)
	# The floor's view (the count's dark, and the lit material's brightness), and how far in from the lift it sits.
	var lv: Variant = ctx.get("level")
	var corr := 0.0
	if lv is Node and is_instance_valid(lv):
		if (lv as Node).has_meta(&"playroom"):
			_pv = (lv as Node).get_meta(&"playroom")
		if (lv as Node).has_method(&"corruption_at"):
			corr = float((lv as Node).call(&"corruption_at", Vector3(float(rec.get("x", 0.0)), float(rec.get("y", 0.0)), float(rec.get("z", 0.0)))))
	# Everything below is drawn at 1 and shown SIZE times bigger (knee high: it must read across a room).
	var sized := Node3D.new()
	sized.scale = Vector3.ONE * SIZE
	add_child(sized)
	_body = Node3D.new()
	_body.name = "Moon"
	sized.add_child(_body)
	_eye_mat = _glow(EYE)
	_grille_mat = _glow(EYE)
	_skin = lit_mat(COLOURS[_colour], corr, SELF_LIGHT)
	_skin_dark = lit_mat(COLOURS[_colour], corr, SELF_LIGHT, dark_skin(COLOURS[_colour]))
	_body_mi = _part(_body, body_mesh(), _skin, Vector3.ZERO)
	var foot := lit_mat(FOOT, corr, SELF_LIGHT)
	if _pv != null:
		_pv.call(&"add_lit", _skin)
		_pv.call(&"add_lit", _skin_dark)
		_pv.call(&"add_lit", foot)
	for sz: float in [-1.0, 1.0]:
		_part(_body, _ball(0.034, 10), foot, Vector3(-0.07, 0.022, sz * 0.042), Vector3.ZERO, Vector3(1.35, 0.65, 1.0))
	# The face on the front of the fattest part (front is -z), the eyes a little apart, the grille under them.
	var mid := Vector3(-ARC_R, ARC_Y, 0.0)
	var dark := _mat(DARK)
	for sx: float in [-1.0, 1.0]:
		var at := mid + Vector3(sx * 0.04, 0.03, -FAT * DEPTH * 0.88)
		var lid := _part(_body, _box(0.066, 0.016, 0.006), dark, at + Vector3(0, 0, 0.001), Vector3(0.25, sx * 0.42, 0))
		lid.name = "Lid"
		_eyes.append(_part(_body, _box(0.06, 1.0, 0.004), _eye_mat, at + Vector3(0, 0, -0.003), Vector3(0.25, sx * 0.42, 0), Vector3(1, SLIT_SHUT, 1)))
	var g := mid + Vector3(0, -0.035, -FAT * DEPTH * 0.92)
	_part(_body, _cyl(0.026, 0.026, 0.006, 16), dark, g, Vector3(PI / 2.0 - 0.3, 0, 0))
	_part(_body, _cyl(0.019, 0.019, 0.007, 16), _grille_mat, g + Vector3(0, 0, -0.0015), Vector3(PI / 2.0 - 0.3, 0, 0))
	for i in 3:
		_part(_body, _box(0.034 - absf(float(i) - 1.0) * 0.01, 0.003, 0.009), dark, g + Vector3(0, (float(i) - 1.0) * 0.011, -0.003), Vector3(-0.3, 0, 0))
	if n.size() > 2 and int(n[2]) == 1:
		_note()

## The company's printed note on the wall behind the floor's first room toy: a sheet of paper, a little crooked.
func _note() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = note_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.9
	var q := QuadMesh.new()
	q.size = NOTE_SIZE
	# The wall face is OFF_WALL less the wall's half thickness behind the toy (+z); the sheet faces the room (-z).
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Pinned over the padded band (which stands 2 cm off the wall at this height): NOTE_PROUD off the wall face.
	var mi := _part(self, q, m, Vector3(0.04, NOTE_Y, Toys.OFF_WALL - 0.07 - NOTE_PROUD), Vector3(0, PI, 0.035))
	mi.name = "Note"

## The note's words, in the company's voice: a hint, never an explanation. Two words in big letters (NOTE_SCALE times
## the font's size), so it reads from across the room.
const NOTE_LINES: Array[String] = ["PLEASE", "TIPTOE."]
const NOTE_SCALE := 3
const NOTE_PX := Vector2i(140, 76)
const NOTE_SIZE := Vector2(0.88, 0.48)
const NOTE_Y := 1.45
const NOTE_PROUD := 0.03
static var _note_tex: ImageTexture

static func note_texture() -> ImageTexture:
	if _note_tex != null:
		return _note_tex
	var img := Image.create(NOTE_PX.x, NOTE_PX.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.95, 0.94, 0.89))
	var ink := Color(0.2, 0.18, 0.22)
	# The company's banner: a red rule across the top.
	img.fill_rect(Rect2i(4, 4, NOTE_PX.x - 8, 4), Color(0.74, 0.3, 0.28))
	var y := 16
	for line in NOTE_LINES:
		var wpx := PixelFont.width(line) * NOTE_SCALE
		PixelFont.blit(img, line, Vector2i((NOTE_PX.x - wpx) / 2, y), ink, Vector2i(NOTE_SCALE, NOTE_SCALE))
		y += 28
	_note_tex = ImageTexture.create_from_image(img)
	return _note_tex

## The crescent: an arc in the x-y plane opening toward +x, swept with an elliptical section that is fattest at the
## middle (the face) and tapers to the horns. Shared by every toy.
static func body_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array = []
	for i in RINGS + 1:
		var u := float(i) / float(RINGS)
		var phi := lerpf(ARC_FROM, ARC_TO, u)
		var a := THIN + (FAT - THIN) * sin(PI * u)
		var c := Vector3(cos(phi) * ARC_R, ARC_Y + sin(phi) * ARC_R, 0.0)
		var radial := Vector3(cos(phi), sin(phi), 0.0)
		var pts: Array[Vector3] = []
		for j in SIDES:
			var th := TAU * float(j) / float(SIDES)
			pts.append(c + radial * cos(th) * a + Vector3(0, 0, sin(th) * a * DEPTH))
		ring.append(pts)
	for i in RINGS:
		var r0: Array[Vector3] = ring[i]
		var r1: Array[Vector3] = ring[i + 1]
		for j in SIDES:
			var j1 := (j + 1) % SIDES
			st.add_vertex(r0[j]); st.add_vertex(r1[j]); st.add_vertex(r1[j1])
			st.add_vertex(r0[j]); st.add_vertex(r1[j1]); st.add_vertex(r0[j1])
	# Caps on the horns (they are thin; a fan closes each).
	for e: int in [0, RINGS]:
		var r: Array[Vector3] = ring[e]
		var c := Vector3.ZERO
		for p in r:
			c += p
		c /= float(r.size())
		for j in SIDES:
			var j1 := (j + 1) % SIDES
			if e == 0:
				st.add_vertex(c); st.add_vertex(r[j]); st.add_vertex(r[j1])
			else:
				st.add_vertex(c); st.add_vertex(r[j1]); st.add_vertex(r[j])
	st.generate_normals()
	# The shape's own light and dark, baked into its vertex colour as the floor's tube slides are: the side away from
	# the light a little darker (the lit material multiplies its colour by it).
	var arr := st.commit_to_arrays()
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cols := PackedColorArray()
	cols.resize(ns.size())
	for i in ns.size():
		cols[i] = shade_at(ns[i])
	arr[Mesh.ARRAY_COLOR] = cols
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _mesh

## The shade a face pointing along `n` takes: 1 toward LIGHT_DIR, 1 - SHADE away from it (alpha 1: never glows).
static func shade_at(n: Vector3) -> Color:
	var k := 1.0 - SHADE * (0.5 - 0.5 * n.normalized().dot(LIGHT_DIR.normalized()))
	return Color(k, k, k, 1.0)

## The Playroom's own lit material for the toy's plastic, made as the floor's furniture and tube slides are (mode 1:
## the colour times the vertex colour, the shape's shade), its colour bleached on the CPU exactly as the floor tones its
## props (`toned`), its self-light scaled by the floor's light and the count, worn by the floor's grime.
static func lit_mat(col: Color, corr: float, self_light: float, gain := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://client/playroom_shade.gdshader")
	var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
	# The texture is read as sRGB (source_color), so it holds the toned colour before its conversion to linear.
	var tl := toned(col, corr * BLEACH_SHARE)
	img.set_pixel(0, 0, Color(tl.r * gain, tl.g * gain, tl.b * gain).linear_to_srgb())
	m.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(img))
	m.set_shader_parameter("mode", 1.0)
	m.set_shader_parameter("corr_fixed", 0.0)
	m.set_shader_parameter("grime_tex", PlayroomView.GRIME_PHOTO)
	m.set_shader_parameter("grime_amt", GRIME)
	m.set_shader_parameter("grime_scale", 1.0 / PlayroomView.GRIME_M)
	m.set_shader_parameter("self_light", self_light)
	m.set_shader_parameter("energy", 1.0)
	m.set_shader_parameter("bleach", PlayroomView.BLEACH)
	m.set_shader_parameter("haze", PlayroomView.HAZE)
	m.set_shader_parameter("haze_density", PlayroomView.HAZE_DENSITY)
	return m

## A colour as the floor tones its props (playroom_view.gd `_tone`): bleached toward grey by how far in it is, linear.
static func toned(col: Color, corr: float) -> Color:
	var b := smoothstep(0.25, 1.0, corr) * PlayroomView.BLEACH
	var l := col.r * 0.3 + col.g * 0.59 + col.b * 0.11
	var out := col.lerp(Color(l * 0.8 + 0.16, l * 0.8 + 0.16, l * 0.8 + 0.16, col.a), b)
	out.a = 1.0
	return out.srgb_to_linear()

static func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.6
	m.metallic_specular = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _glow(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.4
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.0
	m.roughness = 0.3
	return m

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func _cyl(top: float, bottom: float, h: float, seg := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func _ball(r: float, seg := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s

# --- each frame ------------------------------------------------------------------------------------------------------

func changed(rec: Dictionary, _before: Dictionary, ht: float) -> void:
	_sound(rec, ht)

## What the toy looks like at `t` seconds into `state`: {eye: glow, slit: height (m), grille: glow, pos, rot, breathe}.
static func pose(state: StringName, t: float) -> Dictionary:
	var eye := EYE_ASLEEP
	var slit := SLIT_SHUT
	var grille := 0.0
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	var breathe := 1.0
	match state:
		Toys.AWARE:
			var b := 0.5 - 0.5 * cos(TAU * t / SNORE_TIME)
			eye = EYE_AWARE * (0.8 + 0.2 * b)
			slit = SLIT_CRACK
			breathe = 1.0 + 0.03 * b
		Toys.WAKING:
			# It sits up and leans back over the yawn, rocks hard, and its eyes are wide by half way: unmistakable
			# from across a room with the sound low.
			var p := clampf(t / YAWN_TIME, 0.0, 1.0)
			var up := clampf(p * 2.0, 0.0, 1.0)
			eye = lerpf(EYE_AWARE, EYE_WAKE, up)
			slit = lerpf(SLIT_CRACK, SLIT_WIDE, up)
			rot.x = 0.3 * sin(up * PI * 0.5)
			rot.z = sin(t * 11.0) * 0.2 * (0.4 + 0.6 * p)
			pos.y = 0.015 * up
			breathe = 1.0 + 0.06 * up
		Toys.SINGING:
			var beat := t / (STEP * 2.0)
			var hop := absf(sin(PI * beat))
			eye = EYE_SING * (0.75 + 0.25 * hop)
			slit = SLIT_WIDE
			grille = GRILLE_SING * (0.5 + 0.5 * hop)
			# The hop is in the model's size (drawn SIZE times bigger: about 8 cm).
			pos.y = hop * 0.048
			rot.x = 0.12
			rot.z = sin(PI * beat * 0.5) * 0.25
			breathe = 1.0 - 0.05 * hop
		Toys.SPENT:
			var f := clampf(1.0 - t / DOWN_TIME, 0.0, 1.0)
			eye = lerpf(EYE_ASLEEP * 0.6, EYE_SING, f * f)
			slit = lerpf(SLIT_SHUT, SLIT_WIDE, f)
			rot.z = -0.18 * (1.0 - f)
	return {"eye": eye, "slit": slit, "grille": grille, "pos": pos, "rot": rot, "breathe": breathe}

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	if _body == null:
		return
	var state := StringName(rec.get("state", Toys.ASLEEP))
	var t := maxf(seconds_in(rec, ht), 0.0)
	var ps := pose(state, t)
	var dk := dark_amount()
	var g := glow_in(state, ps, dk)
	_eye_mat.emission_energy_multiplier = g.x
	_grille_mat.emission_energy_multiplier = g.y
	# The body's light: the floor's view sets it with the room's (count dark, blink); without one, the lift's blink and
	# a danger's dark region here still take it out. In the dark the darker plastic, swapped as the room goes dark.
	if _pv == null:
		_skin.set_shader_parameter("energy", 1.0 - dk)
		_skin_dark.set_shader_parameter("energy", 1.0 - dk)
	var want := _skin_dark if dk > 0.5 else _skin
	if _body_mi.material_override != want:
		_body_mi.material_override = want
	for e in _eyes:
		e.scale = Vector3(1, float(ps["slit"]), 1)
	_body.position = ps["pos"]
	_body.rotation = ps["rot"]
	var b: float = ps["breathe"]
	_body.scale = Vector3(1.0 + (b - 1.0) * 0.5, b, 1.0 + (b - 1.0) * 0.5)
	if _playing == "" or _player == null or not is_instance_valid(_player) or not _player.playing:
		_sound(rec, ht)
	ease_duck(ht)
	if _player != null and is_instance_valid(_player):
		_set_duck(_player)

## A player at its own level less the duck, and the most it may play at too (max_db): close by, a sound stands at that, and
## lowering its level alone took only part of the duck off it there.
func _set_duck(p: AudioStreamPlayer3D) -> void:
	p.volume_db = float(p.get_meta(&"v0", p.volume_db)) - _duck
	p.max_db = -_duck

## Moves the duck toward duck_db() at DUCK_DB per DUCK_EASE seconds of host time (the first call takes it at once).
func ease_duck(ht: float) -> float:
	var target := duck_db()
	if _duck_ht < 0.0:
		_duck = target
	else:
		_duck = move_toward(_duck, target, maxf(DUCK_DB, 1.0) / DUCK_EASE * clampf(ht - _duck_ht, 0.0, 1.0))
	_duck_ht = ht
	return _duck

## How much quieter the toy's sounds should be now: the count's duck while this screen's Playroom speaks its count, the
## search's in the search (the host's live settings, from the count's view), else 0.
func duck_db() -> float:
	if _hv == null or not is_instance_valid(_hv):
		_hv = null
		_hv_look -= 1
		if _hv_look <= 0 and is_inside_tree():
			_hv_look = 30
			_hv = get_tree().root.find_child("HideView", true, false)
	if _hv == null:
		return 0.0
	var ph := String(_hv.get("count_phase"))
	var tun: Variant = _hv.get("tuning")
	var tv: Settings.Values = tun if tun is Settings.Values else null
	if ph == "hide":
		return Settings.f(tv, &"danger.waking_toys.duck_count", DUCK_DB)
	if ph == "seek":
		return Settings.f(tv, &"danger.waking_toys.duck_search", DUCK_SEARCH_DB)
	return 0.0

## How dark the room is at the toy, 0 lit to 1 dark: the Playroom's count dark (its view's flag), the lift's blink or
## blackout, a danger's dark region.
func dark_amount() -> float:
	var d := 0.0 if lit(global_position + Vector3(0, 0.2, 0)) else 1.0
	if _pv != null and is_instance_valid(_pv):
		d = maxf(d, clampf(float(_pv.get("count_dark")), 0.0, 1.0))
	return d

## The eyes' and the grille's glow for a pose, `dark` 0..1: lit, as the pose says; dark, the grille off, the eyes off
## while it sleeps and at most a faint EYE_DARK slit from aware on.
static func glow_in(state: StringName, ps: Dictionary, dark: float) -> Vector2:
	var eye_dark := 0.0 if state == Toys.ASLEEP else minf(float(ps["eye"]), EYE_DARK)
	return Vector2(lerpf(float(ps["eye"]), eye_dark, dark), lerpf(float(ps["grille"]), 0.0, dark))

func event(e: Dictionary, ht: float) -> void:
	if String(e.get("cue", "")) != "mumble":
		return
	var t0 := float(e.get("t", ht))
	var from := maxf(ht - t0, 0.0)
	if from >= MUMBLE_TIME:
		return
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_player.queue_free()
	_player = null
	_playing = ""
	_cue("mumble", from)

## Plays one of the toy's sounds `from` seconds in, at the toy, in its category of the mix (see SOUNDS).
func _cue(name: String, from: float) -> AudioStreamPlayer3D:
	var row: Array = SOUNDS[name]
	var p := play_cue(stream(name), global_position + Vector3(0, 0.15 * SIZE, 0), row[0], 0.0, from)
	if p != null:
		p.max_distance = minf(p.max_distance, float(row[2]))
		p.set_meta(&"v0", p.volume_db)
		_set_duck(p)
	return p

# --- sound -----------------------------------------------------------------------------------------------------------

## Which sound the state wants `t` seconds in: "" none.
static func sound_for(state: StringName, t: float) -> String:
	match state:
		Toys.AWARE:
			return "snore"
		Toys.WAKING:
			return "yawn" if t < YAWN_TIME else ""
		Toys.SINGING:
			return "song"
		Toys.SPENT:
			return "down" if t < DOWN_TIME else ""
	return ""

func _sound(rec: Dictionary, ht: float) -> void:
	var state := StringName(rec.get("state", Toys.ASLEEP))
	var t := maxf(seconds_in(rec, ht), 0.0)
	var want := sound_for(state, t)
	var alive := _player != null and is_instance_valid(_player) and _player.playing
	if want == _playing and (want == "" or alive or want == "yawn" or want == "down"):
		return
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_player.queue_free()
	_player = null
	_playing = want
	if want == "":
		return
	var st := stream(want)
	var length := st.get_length()
	var from := t
	if want == "snore":
		from = fmod(t + SNORE_FROM, length)
	elif want == "song":
		from = fmod(t, length)
	elif from >= length:
		return
	_player = _cue(want, from)

## A sound by name (snore, yawn, song, mumble, down), made once and kept.
static func stream(name: String) -> AudioStreamWAV:
	if _sounds.has(name):
		return _sounds[name]
	var s: PackedFloat32Array
	var loop := false
	match name:
		"snore":
			s = make_snore()
			loop = true
		"yawn":
			s = make_yawn()
		"song":
			s = make_song()
			loop = true
		"mumble":
			s = make_mumble()
		"down":
			s = make_down()
		_:
			s = PackedFloat32Array([0.0])
	if SOUNDS.has(name):
		s = to_level(s, float(SOUNDS[name][1]))
	var w := _wav(s, loop)
	_sounds[name] = w
	return w

## The samples scaled so their loudness (the base's measure: the RMS of the part above -50 dBFS) is `target` dBFS,
## never peaking over PEAK_CAP_DB.
static func to_level(s: PackedFloat32Array, target: float) -> PackedFloat32Array:
	var floor_lin := pow(10.0, -50.0 / 20.0)
	var sum := 0.0
	var n := 0
	var peak := 0.0
	for v in s:
		var a := absf(v)
		peak = maxf(peak, a)
		if a >= floor_lin:
			sum += v * v
			n += 1
	if n == 0 or peak <= 0.0:
		return s
	var gain := db_to_linear(target - 10.0 * log(sum / n) / log(10.0))
	gain = minf(gain, db_to_linear(PEAK_CAP_DB) / peak)
	var out := s.duplicate()
	for i in out.size():
		out[i] = out[i] * gain
	return out

static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w

static func _buf(seconds: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(seconds * RATE))
	return a

## A small fixed noise source (no engine randomness: every screen makes the same samples).
static func _noise(i: int) -> float:
	var h := (i * 1103515245 + 12345) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 20001) / 10000.0 - 1.0

## A cheap toy speaker: a few levels only.
static func _crush(v: float, levels := 20.0) -> float:
	return roundf(v * levels) / levels

static func _square(ph: float, duty := 0.5) -> float:
	return 1.0 if fmod(ph, 1.0) < duty else -1.0

static func _tri(ph: float) -> float:
	return 4.0 * absf(fmod(ph, 1.0) - 0.5) - 1.0

## The snore: two seconds, a breath of filtered noise swelling in and falling out, with a small electronic purr under
## it on the out-breath. Loops.
static func make_snore() -> PackedFloat32Array:
	var out := _buf(SNORE_TIME)
	var lp := 0.0
	var ph := 0.0
	for i in out.size():
		var tt := float(i) / RATE
		var inn := clampf(tt / 1.1, 0.0, 1.0)
		var env := sin(PI * inn) if tt < 1.1 else 0.0
		var outb := clampf((tt - 1.15) / 0.75, 0.0, 1.0)
		var env2 := sin(PI * outb) if tt >= 1.15 and tt < 1.9 else 0.0
		lp += (_noise(i) - lp) * 0.08
		ph += lerpf(62.0, 48.0, outb) / RATE
		var purr := _square(ph, 0.3) * 0.5 * env2 * (0.6 + 0.4 * sin(TAU * 23.0 * tt))
		out[i] = _crush(lp * 1.6 * env * 0.7 + lp * env2 * 0.4 + purr * 0.35, 24.0)
	return out

## The yawn: a rising square-wave chirp with a bent pitch, a toy booting up, 1.5 s.
static func make_yawn() -> PackedFloat32Array:
	var out := _buf(YAWN_TIME)
	var ph := 0.0
	for i in out.size():
		var tt := float(i) / RATE
		var p := tt / YAWN_TIME
		# Up from 260 Hz, a sag a third of the way (the yawn's bend), then up to 980 Hz with a little wobble.
		var hz := lerpf(260.0, 980.0, p * p) * (1.0 - 0.18 * exp(-pow((p - 0.35) / 0.1, 2.0))) * (1.0 + 0.02 * sin(TAU * 7.0 * tt))
		ph += hz / RATE
		var env := minf(tt / 0.03, 1.0) * clampf((YAWN_TIME - tt) / 0.05, 0.0, 1.0) * lerpf(0.55, 1.0, p)
		out[i] = _crush(_square(ph, 0.25) * 0.42 * env + _tri(ph * 0.5) * 0.2 * env, 18.0)
	return out

## The song: 4 s of the tune, a square lead over a triangle bass, crushed, loud. Loops (when a host sets a longer
## song). The same for every toy.
static func make_song() -> PackedFloat32Array:
	var out := _buf(STEP * TUNE.size())
	var step_n := int(STEP * RATE)
	var ph := 0.0
	var bph := 0.0
	for i in out.size():
		var s := mini(i / step_n, TUNE.size() - 1)
		var tt := float(i - s * step_n) / RATE
		var semi := TUNE[s]
		var v := 0.0
		if semi != -99:
			ph += C5 * pow(2.0, float(semi) / 12.0) / RATE
			var env := minf(tt / 0.004, 1.0) * clampf(1.0 - (tt - STEP * 0.72) / (STEP * 0.2), 0.0, 1.0)
			v += _square(ph, 0.5 if s % 4 < 2 else 0.25) * 0.36 * env
		var bar := mini(s / 8, BASS.size() - 1)
		bph += C3 * pow(2.0, float(BASS[bar]) / 12.0) / RATE
		var btt := float(i % (step_n * 2)) / RATE
		v += _tri(bph) * 0.34 * clampf(1.0 - btt / (STEP * 2.0), 0.3, 1.0)
		out[i] = _crush(v, 16.0) * 0.95
	return out

## The mumble: the chirp stalls and two notes fall, back to sleep. 0.6 s.
static func make_mumble() -> PackedFloat32Array:
	var out := _buf(MUMBLE_TIME)
	var ph := 0.0
	for i in out.size():
		var tt := float(i) / RATE
		var hz := 700.0 * (1.0 - 0.3 * minf(tt / 0.15, 1.0)) if tt < 0.2 else (440.0 if tt < 0.38 else 330.0)
		ph += hz / RATE
		var env := minf(tt / 0.01, 1.0) * clampf((MUMBLE_TIME - tt) / 0.12, 0.0, 1.0)
		if tt > 0.18 and tt < 0.22:
			env *= 0.1
		out[i] = _crush(_square(ph, 0.3) * 0.32 * env, 16.0)
	return out

## Running down: the tune's last note dropping more than an octave and stuttering out. 0.8 s.
static func make_down() -> PackedFloat32Array:
	var out := _buf(DOWN_TIME)
	var ph := 0.0
	for i in out.size():
		var tt := float(i) / RATE
		var p := tt / DOWN_TIME
		ph += C5 * lerpf(1.0, 0.38, p * p) / RATE
		var gate := 1.0 if fmod(tt * lerpf(5.0, 13.0, p), 1.0) < 0.7 else 0.15
		out[i] = _crush(_square(ph, 0.5) * 0.36 * (1.0 - p) * gate, 16.0)
	return out
