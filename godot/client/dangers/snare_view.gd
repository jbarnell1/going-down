# Dangers on screen: the bent sapling (sim/dangers/snare.gd). A young tree beside the path, bowed over in a crook and
# its crown pegged down by the loop; a pale hemp rope from the crown to the peg and on to a loop lying open on the
# path. Drawn in code like every tree on this floor, in the floor's own bark and leaf, with no light, glow or shine of
# its own: the trunk is thick and pale grey-brown like the floor's dead wood, rooted in the open ground beside the path
# and bowed over it above head height like a loaded rod, its thin end held down in the air past the far edge by a taut
# line to the peg, the wilted crown hanging there like a pale bush (one foot on the ground, never a garden arch's two),
# split pale along its outer bend where the bark has cracked under the load; the rope is a dull twisted hemp,
# matte, seen only by the light that falls on the floor (a lamp, a landmark's lamp), darker than gravel, paler than moss.
#
# Heard first: while it is set, within the record's hum reach (n[1]), the bent wood ticks and groans every STRAIN
# seconds (counted from the record's host time, so every screen hears the same groan) and the taut line hums. Sprung:
# the tree whips upright (drawn from the state's host time), with a whoosh, a crack (the floor's own twig crack, low)
# and a thrash of leaves. Holding: the hung crewmate swings under the crown on the rope and turns slowly; the rope
# creaks with each swing; a kick (n[3], its host time) shakes the crown and swings them again. Cut down: the rope
# parts, a short end swings from the crown. Let go: the rope slips and hangs slack with its loop.
#
# The hung player's pose. The base draws a downed player lying; until it draws a hung one, this view holds the hung
# crewmate's own figure (client/crew_view.gd, found by its name) in a standing pose, upside down from the ankle, and,
# on the hung player's own screen, turns the camera over and puts it at their head under the crown. It does so in a
# _process that runs after client/main.gd's (process_priority), so it only changes what is drawn this frame. Every
# sound here is made from arithmetic (seeded, the same every run) except the crack, the floor's recorded twig.
extends "res://client/dangers/kind_view.gd"

const Snare = preload("res://sim/dangers/snare.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Noises = preload("res://sim/noise.gd")
const ArboretumView = preload("res://client/arboretum_view.gd")
const BARK_MAP = preload("res://assets/arboretum/willow_bark.png")
const TWIG_1 = preload("res://assets/sfx/arboretum/twig_1.ogg")
const TWIG_2 = preload("res://assets/sfx/arboretum/twig_2.ogg")

const RATE := 22050
## Seconds between the strain's groans while set: short enough that a sprinter crossing the hum's reach hears one.
const STRAIN := 1.2
## The hung player: one swing (s), its first size (rad) and how fast it dies (s), the sway that stays, a kick's swing,
## one slow turn on the rope (s, the record's n[0] when it has one), the rope from the crown to the ankle (m), the eye under the ankle (m).
const SWING_T := 2.3
const SWING_A := 0.42
const SWING_DIE := 3.5
const SWING_REST := 0.07
const KICK_A := 0.22
const ROPE := Snare.CROWN - Snare.HANG_FEET
const EYE_DOWN := 1.62
## The hung player's own view (hung_cam): the whip's roll (rad) over FLIP s, settling over SETTLE s to HEEL; the eye
## takes EYE_SHARE of the swing; the small sway dies between REST_FADE[0] and [1] s; the release eases over RELEASE s.
## With CAUGHT SCENES SOFT: no swing in the eye, a fixed SOFT_HEEL reached over SOFT_FLIP s, kicks never move it.
const FLIP := 0.45
const WHIP_ROLL := 2.5
const SETTLE := 1.5
const HEEL := 0.35
const EYE_SHARE := 0.5
const REST_FADE := Vector2(6.0, 8.0)
## The first big swing dies faster on the hung player's own eye than on the figure others see (s).
const EYE_DIE := 2.5
const RELEASE := 0.3
const SOFT_FLIP := 0.8
const SOFT_HEEL := 0.2
## The clip the hung figure is held in, and where in it: the crew's cheer, arms up, so hung by the ankle the hands hang
## toward the path, both arms alike with no elbow out (0.36 s in); a fresh kick shows as the scared start for KICK_POSE s.
const HUNG_CLIP := "cheer"
const HUNG_AT := 0.36
const KICK_CLIP := "scared"
const KICK_AT := 0.25
const KICK_POSE := 0.6
## Colours (multiplied by the floor's own bark and leaf maps): the bark between the floor's living trunks and its dead
## ones, the fresh wood showing where the bark split, a dull hemp, the peg, the scuffed soil.
const C_BARK := Color(0.56, 0.5, 0.4)
const C_SPLIT := Color(0.78, 0.72, 0.58)
const C_LEAF := Color(0.3, 0.42, 0.17)
## The crown pegged down for weeks has wilted: dry straw-brown leaves, pale enough to see as a clump at one foot of the
## bow, and up in the air above a hung crewmate. Matte, the floor's own leaf map.
const C_LEAF_WILT := Color(0.66, 0.57, 0.36)
## The hung crewmate's own legs on their own screen (the suit and the boots).
const C_SUIT := Color(0.8, 0.79, 0.74)
const C_BOOT := Color(0.12, 0.11, 0.1)
const C_ROPE := Color(0.42, 0.36, 0.26)
## The rope against its ground (the loop must be findable in a still at 10 m, never dark on dark): pale bleached hemp on
## the dark moss and the litter, a tarred dark cord on the pale gravel. Matte either way: lit only by the floor.
const C_ROPE_PALE := Color(0.66, 0.6, 0.47)
const C_ROPE_DARK := Color(0.24, 0.2, 0.15)
const C_PEG := Color(0.4, 0.32, 0.22)
const C_SOIL := Color(0.24, 0.19, 0.13)
## The floor's own surface finish (client/arboretum_view.gd _lit): no shine.
const SPECULAR := 0.1
## The sounds' categories in the game's mix (kind_view.gd CATS and BANDS): the line's hum is a room tone (quiet,
## steady, the first thing heard); everything else is an effect.
const CAT_OF := {"hum": &"room"}
const SIDES := 7
## How far the hanging rope's creak carries (m): the effect category's reach (kind_view.gd CATS).
const CREAK_REACH := 30.0
## The empty loop hanging after a slip or a let-go: its plane tilted this far (rad) from upright, so from below it opens
## as a ring rather than a stick edge-on.
const SLACK_TILT := PI / 3.0

## The trunk's centre line in the view's own frame (the loop's middle at the origin, +z toward the root, the root at
## z = Snare.ROOT, just past the path's edge), root first. Bowed (set): ONE foot on the ground. A loaded rod: thick and
## upright from its foot, bending over the path above head height to just past the far edge, where its thin end droops
## at 2 m with the wilted crown bunched round it like a pale bush, and a taut pale line runs from it straight down to the
## peg. It never comes back to the ground (that would be a garden arch's second leg). Twisted a little out of its plane
## by the load. Nothing of it is over the path below head height. Sprung: upright, the crown leaning back over the path
## (Snare.crown: Snare.CROWN up, Snare.ROOT - Snare.LEAN from the loop). x is mirrored by the record's id.
const BOWED: Array[Vector3] = [Vector3(0.0, 0.0, 1.25), Vector3(0.03, 0.7, 1.3), Vector3(0.08, 1.4, 1.28),
	Vector3(0.14, 2.0, 1.12), Vector3(0.2, 2.4, 0.85), Vector3(0.25, 2.62, 0.5),
	Vector3(0.26, 2.68, 0.12), Vector3(0.22, 2.62, -0.25), Vector3(0.15, 2.47, -0.6), Vector3(0.08, 2.27, -0.9), Vector3(0.02, 2.02, -1.15)]
## The wilted crown bunched round the bowed tip (offsets from it): a pale bush that reads at 10 m against the dark
## garden and the sky, over the far edge of the path and above head height. Leaf cards in the floor's leaf map, and among them
## solid pale leaves (no map) so it does not thin out to nothing at a distance.
const CLUMP_CARDS := 40
const CLUMP_SIZE := 1.1
const CLUMP_SOLID := 90
const SPRUNG: Array[Vector3] = [Vector3(0.0, 0.0, 1.25), Vector3(0.0, 0.5, 1.25), Vector3(0.0, 1.0, 1.25),
	Vector3(0.0, 1.5, 1.24), Vector3(0.0, 2.0, 1.21), Vector3(0.0, 2.48, 1.15), Vector3(0.0, 2.92, 1.04),
	Vector3(0.0, 3.3, 0.89), Vector3(0.0, 3.58, 0.71), Vector3(0.0, 3.75, 0.52), Vector3(0.0, 3.8, 0.35)]
## A trunk as thick as the floor's own young trees at the foot (16 cm), thinning plainly to 3 cm at the crown.
const RADII: Array[float] = [0.16, 0.145, 0.13, 0.115, 0.1, 0.087, 0.074, 0.062, 0.05, 0.04, 0.03]
## The bowed trunk's split bark: the segments along the top of the hoop where the fresh wood shows.
const SPLIT_FROM := 3
const SPLIT_TO := 8
## The hoop's middle (for the split's outer side).
const HOOP_MID := Vector3(0.0, 1.2, 0.1)
## The trigger peg, just past the far edge of the path below the crown; the rope's thickness (radius; 1.5 times while it
## holds someone) and the length of one twist of its lay.
const PEG := Vector3(0.0, 0.0, -1.04)
const TWINE := 0.014
const TWINE_LOADED := 0.021
const LAY := 0.06

var _mesh: MeshInstance3D
var _bark: StandardMaterial3D
var _leaf: StandardMaterial3D
var _rope: StandardMaterial3D
var _peg: StandardMaterial3D
var _rope_col := C_ROPE
## The hung player's own view at its last frame (for the release), and whether this screen was the one hung.
var _last_head := Vector3.ZERO
var _last_roll := 0.0
var _was_me := false
var _strain: AudioStreamPlayer3D
var _hum: AudioStreamPlayer3D
var _rec: Dictionary = {}
var _ht := 0.0
var _cycle := -1
var _swing_cycle := -1
var _victim := ""
var _fig: Node3D = null
var _seed := 0
## The state last drawn as it rests (far off or still), so it is not rebuilt again until something moves.
var _drawn := ""
## Beyond this (m) from the camera the shape is not rebuilt each frame.
const FAR := 30.0

static var _sounds := {}

func build(rec: Dictionary, ctx: Dictionary) -> void:
	process_priority = 100
	# Every sound made once now, as the floor opens, so the spring never waits on arithmetic.
	for key in KEYS:
		_sound(key)
	_rec = rec
	_seed = int(rec.get("id", 0)) * 7919
	_bark = _matte()
	_bark.albedo_texture = BARK_MAP
	_bark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_leaf = _matte()
	_leaf.albedo_texture = ArboretumView._leaf_tex()
	_leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_leaf.alpha_scissor_threshold = 0.5
	_leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	_leaf.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_rope = _matte()
	_peg = _matte()
	_rope_col = rope_colour(ctx.get("plan"), float(rec["x"]), float(rec["z"]))
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	# The strain and the hum come from the bent wood, in the mix's categories, heard no further than the record says.
	var bend := to_global(Vector3(0.0, 2.0, 0.2)) if is_inside_tree() else Vector3(0.0, 2.0, 0.2)
	_strain = _player3d(_sound("strain_0"), bend, &"effect", 0.0)
	_hum = _player3d(_sound("hum"), bend, CAT_OF["hum"], 0.0)
	for p: AudioStreamPlayer3D in [_strain, _hum]:
		p.max_distance = float(rec["n"][Snare.N_HUM])
	_redraw(0.0)

## A material in the floor's own finish: vertex colour over a map, rough, no shine, no glow.
static func _matte() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = SPECULAR
	return m

func changed(rec: Dictionary, _before: Dictionary, ht: float) -> void:
	_rec = rec
	_ht = ht

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	_rec = rec
	_ht = ht
	var state := str(rec["state"])
	var t := seconds_in(rec, ht)
	if state == "set":
		if not _hum.playing:
			_hum.play(fmod(t, (_hum.stream as AudioStreamWAV).data.size() / 2.0 / RATE))
		var c := int(floor(t / STRAIN))
		if c != _cycle:
			if _cycle >= 0 or fmod(t, STRAIN) < 0.2:
				_strain.stream = _sound("strain_%d" % posmod(c + _seed, 3))
				_strain.volume_db = Sfx.BASE_DB
				_strain.play(fmod(t, STRAIN))
			_cycle = c
	else:
		if _hum.playing:
			_hum.stop()
		if state == "holding":
			var half := int(floor(t / (SWING_T * 0.5)))
			# The loaded rope's creak carries as far as any effect (not only the set strain's hum reach).
			_strain.max_distance = CREAK_REACH
			if half != _swing_cycle and t > 0.6:
				_strain.stream = _sound("creak_%d" % posmod(half, 2))
				_strain.volume_db = Sfx.BASE_DB + (-4.0 if t < 8.0 else -9.0)
				_strain.play()
			_swing_cycle = half
	# Rebuilt only while it moves where someone could see it move: the shiver of a groan, the whip, the swing.
	var cam := get_viewport().get_camera_3d()
	var far := cam != null and cam.global_position.distance_to(global_position) > FAR
	var still := (state == "set" and fmod(t, STRAIN) > 0.55) or (state == "sprung" and t > 12.0)
	if (far or still) and _drawn == state:
		return
	_drawn = state if (far or still) else ""
	_redraw(t)

func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) != "dangerCue":
		return
	var at := Vector3(float(e.get("x", global_position.x)), float(e.get("y", global_position.y)), float(e.get("z", global_position.z)))
	var late := maxf(0.0, ht - float(e.get("t", ht)))
	match str(e.get("cue", "")):
		"whip":
			play_cue(_sound("whip"), at, &"effect", 0.0, late)
			play_cue(TWIG_1, at, &"effect", 0.0, late).pitch_scale = 0.62
		"slip":
			play_cue(_sound("slip"), at, &"effect", 0.0, late)
			play_cue(_sound("whip"), at, &"effect", -3.0, late)
			play_cue(TWIG_2, at, &"effect", -2.0, late).pitch_scale = 0.7
		"kick":
			play_cue(_sound("kick"), at, &"effect", 0.0, late)
		"cut":
			play_cue(_sound("cut"), at, &"effect", 0.0, late)
		"drop":
			play_cue(_sound("drop"), at, &"effect", 0.0, late)

# ---------------------------------------------------------------------------------------------
# The shape, rebuilt each frame (a few hundred triangles).

## How bowed the trunk is: 1 set, 0 upright; below 0 it has whipped past upright.
func _bend(state: String, how: int, t: float) -> float:
	if state == "set":
		# The strain's shiver with each groan.
		var k := fmod(t, STRAIN)
		return 1.0 + (0.012 * sin(k * 70.0) * exp(-k * 6.0) if k < 0.5 else 0.0)
	if state == "sprung" and (how == Snare.HOW_CUT or how == Snare.HOW_LET_GO):
		# The load let go: a small recoil.
		return -0.1 * exp(-t * 3.0) * sin(t * 10.0)
	return exp(-t * 4.0) * cos(t * 12.0)

func _swing(t: float) -> float:
	var a := SWING_A * exp(-t / SWING_DIE) * sin(TAU * t / SWING_T) + SWING_REST * sin(TAU * t / SWING_T + 0.6)
	var kick := float(_rec["n"][Snare.N_KICK])
	if kick >= 0.0 and _ht >= kick:
		var k := _ht - kick
		a += KICK_A * exp(-k / 1.8) * sin(TAU * k / SWING_T)
	return a

## The trunk's centre line now: bowed `b` of the way (1 bowed, 0 upright, below 0 whipped past), mirrored to the
## record's side, with a sway along the path (m at the crown).
func _trunk(b: float, sway: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in SPRUNG.size():
		var u := float(i) / (SPRUNG.size() - 1)
		var p: Vector3 = SPRUNG[i] + (BOWED[i] - SPRUNG[i]) * b
		p.x = p.x * _side() + sway * u * u
		pts.append(p)
	return pts

func _side() -> float:
	return 1.0 if posmod(int(_rec.get("id", 0)), 2) == 0 else -1.0

func _redraw(t: float) -> void:
	var state := str(_rec.get("state", "set"))
	var how := int(_rec["n"][Snare.N_HOW])
	var b := _bend(state, how, t)
	var sway := 0.0
	if state != "set":
		sway = 0.03 * sin(_ht * 1.3 + _seed) + (0.05 * _swing(t) if state == "holding" else 0.0)
	var pts := _trunk(b, sway)
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(bark, pts, PackedFloat32Array(RADII), C_BARK, 7, 0.5)
	# A root flare, and side shoots off the upper trunk.
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		_tube(bark, PackedVector3Array([pts[0] + Vector3(0, 0.18, 0), pts[0] + Vector3(cos(a) * 0.22, -0.02, sin(a) * 0.22)]),
			PackedFloat32Array([0.05, 0.015]), C_BARK * 0.85, 4, 0.3)
	# The bark split along the outside of the hoop while it is bent (fades as it straightens).
	if b > 0.4:
		for j in range(SPLIT_FROM, SPLIT_TO):
			var out0 := (pts[j] - HOOP_MID).normalized()
			var out1 := (pts[j + 1] - HOOP_MID).normalized()
			var r0: float = RADII[j]
			var r1: float = RADII[j + 1]
			for side: float in [-0.3, 0.25]:
				var w0 := out0.rotated((pts[j + 1] - pts[j]).normalized(), side)
				var w1 := out1.rotated((pts[j + 1] - pts[j]).normalized(), side)
				_tube(bark, PackedVector3Array([pts[j] + w0 * r0, pts[j + 1] + w1 * r1]), PackedFloat32Array([0.026, 0.02]), C_SPLIT, 4, 0.3)
	# Bare twigs standing off the bent trunk (all above head height while bowed), so its outline is a tree's, not a
	# smooth garden arch.
	for j: int in [4, 5, 6, 7, 8]:
		var tw_dir := Vector3(0.55 * (1.0 if j % 2 == 0 else -1.0), 1.0, 0.25 * sin(j * 1.7)).normalized()
		_tube(bark, PackedVector3Array([pts[j], pts[j] + tw_dir * (0.42 - 0.03 * j)]), PackedFloat32Array([0.016, 0.004]), C_BARK * 0.9, 4, 0.3)
	var shoots: Array = []
	# Shoots only along the top of the arch, high over the path (none low by the far edge, where a walker passes).
	for j: int in [5, 6]:
		var tan := (pts[j + 1] - pts[j]).normalized()
		var off := Vector3(1.0 if j % 2 == 0 else -1.0, 0.0, 0.0)
		var side := (off - tan * off.dot(tan)).normalized()
		var end := pts[j] + (side * 0.8 + tan * 0.3 + Vector3.UP * 0.5).normalized() * (0.55 - 0.04 * j)
		_tube(bark, PackedVector3Array([pts[j], end]), PackedFloat32Array([0.018, 0.005]), C_BARK * 0.9, 4, 0.3)
		shoots.append([pts[j], end, tan])
	# The crown: leaves along the shoots and round the tip (bowed, they hang low by the peg).
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for sh: Array in shoots:
		for q in 5:
			var at: Vector3 = (sh[0] as Vector3).lerp(sh[1], 0.3 + 0.17 * q)
			_leaf_at(leaf, at, sh[2], n)
			n += 1
	var solid_leaves: Array = []
	for q in CLUMP_CARDS:
		# The wilted crown: bowed, a pale bush round the tip past the far edge, high (never over the path below head
		# height, where a walker's body passes); upright, a pale bunch round the tip, plain above a hung crewmate.
		var at: Vector3
		if b > 0.5:
			at = pts[pts.size() - 1] + clump_offset(q)
			_leaf_at(leaf, at, Vector3(0.25 * sin(q * 1.3), -1.0, -0.3).normalized(), n, CLUMP_SIZE)
		else:
			at = pts[pts.size() - 1] + Vector3(0.3 * sin(q * 2.3), 0.15 - 0.03 * float(q % 9), 0.3 * cos(q * 1.9))
			_leaf_at(leaf, at, (pts[10] - pts[9]).normalized(), n, 1.0)
		n += 1
	for q in CLUMP_SOLID:
		var at: Vector3
		if b > 0.5:
			at = pts[pts.size() - 1] + clump_offset(q + 7) * 1.05
		else:
			at = pts[pts.size() - 1] + Vector3(0.36 * sin(q * 2.9), 0.2 - 0.05 * float(q % 9), 0.36 * cos(q * 1.3))
		solid_leaves.append([at, Vector3(0.4 * sin(q * 1.7), -1.0, 0.4 * cos(q * 2.3)).normalized(), C_LEAF_WILT * (0.85 + 0.03 * float(q % 6)) * leaf_shade(at - pts[pts.size() - 1], b > 0.5)])
	var rope := SurfaceTool.new()
	rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := pts[pts.size() - 1]
	var peg := Vector3(PEG.x * _side(), PEG.y, PEG.z)
	if state == "set":
		# The taut line in the air from the crown to the peg's notch (pale hemp), then on the ground (the ground's
		# colour) a slack S from the peg to the knot, and the loop lying open on the path at exactly loop_r.
		_rope_through(rope, _line(tip, peg + Vector3(0, 0.24, 0)), C_ROPE_PALE, TWINE)
		var rr := ring_radius(_rec)
		var a0 := atan2(peg.x, peg.z)
		var knot := Vector3(sin(a0) * rr, TWINE, cos(a0) * rr)
		var run := PackedVector3Array()
		var from := peg + Vector3(0, 0.05, 0)
		for k in 13:
			var u := float(k) / 12.0
			var p := from.lerp(knot, u)
			var across := Vector3(cos(a0), 0, -sin(a0))
			run.append(Vector3(p.x, maxf(TWINE, p.y), p.z) + across * 0.05 * sin(TAU * u))
		_rope_through(rope, run, _rope_col, TWINE)
		var ring := PackedVector3Array()
		var steps := 48
		for k in steps + 1:
			var a := a0 + TAU * k / steps
			# One short arc lifted a little, as if propped on a twig.
			var lift := 0.012 * maxf(0.0, sin((float(k) / steps - 0.55) * TAU * 3.0)) if k > steps / 2 and k < steps * 0.72 else 0.0
			var r := rr + 0.006 * sin(a * 3.0 + 1.1)
			ring.append(Vector3(sin(a) * r, TWINE + lift, cos(a) * r))
		_rope_through(rope, ring, _rope_col, TWINE)
		# The knot where the loop closes on its standing part: a short fat bead.
		_rope_through(rope, _line(knot - Vector3(cos(a0), 0, -sin(a0)) * 0.02, knot + Vector3(cos(a0), 0, -sin(a0)) * 0.02), _rope_col, TWINE * 2.0)
	elif state == "holding":
		var ankle := _ankle(tip, t)
		_rope_through(rope, _line(tip, ankle), C_ROPE_PALE, TWINE_LOADED)
		var nz := PackedVector3Array()
		for k in 13:
			var a := TAU * k / 12.0
			nz.append(ankle + Vector3(sin(a) * 0.065, -0.04, cos(a) * 0.065))
		_rope_through(rope, nz, C_ROPE_PALE, TWINE_LOADED)
	else:
		# Sprung: a short cut end, or the rope and its empty loop hanging slack.
		var cut := how == Snare.HOW_CUT
		var sw := 0.25 * exp(-t / 3.0) * sin(TAU * t / 1.6) + 0.04 * sin(_ht * 1.7 + _seed)
		var dir := Vector3(0, -1, 0).rotated(Vector3.RIGHT, sw)
		var end := tip + dir * (0.3 if cut else 1.0)
		_rope_through(rope, _line(tip, end), C_ROPE_PALE, TWINE)
		if not cut:
			var nz := PackedVector3Array()
			for k in 17:
				var a := TAU * k / 16.0
				nz.append(end + dir * 0.14 + Vector3(sin(a) * 0.14, cos(a) * 0.14, 0).rotated(Vector3.RIGHT, sw + SLACK_TILT))
			_rope_through(rope, nz, C_ROPE_PALE, TWINE)
	var pegs := SurfaceTool.new()
	pegs.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The trigger peg: a split stick driven in, a notch near its top (a dark band) and a short crosspiece caught in it;
	# after it has gone, it leans and the crosspiece lies by it. Round it, three small scuffs of bare soil.
	var lean := 0.0 if state == "set" else 0.35
	var up := Vector3(0, 1, 0).rotated(Vector3.RIGHT, -lean)
	var top := peg + up * 0.3
	_tube(pegs, PackedVector3Array([peg + Vector3(0, -0.05, 0), peg + up * 0.2]), PackedFloat32Array([0.03, 0.026]), C_PEG, 5, 0.5)
	_tube(pegs, PackedVector3Array([peg + up * 0.2, peg + up * 0.235]), PackedFloat32Array([0.018, 0.018]), C_PEG * 0.4, 5, 0.5)
	_tube(pegs, PackedVector3Array([peg + up * 0.235, top]), PackedFloat32Array([0.026, 0.02]), C_PEG, 5, 0.5)
	var cross := Vector3(0.14, 0, 0)
	if state == "set":
		_tube(pegs, PackedVector3Array([peg + up * 0.22 - cross, peg + up * 0.22 + cross]), PackedFloat32Array([0.014, 0.012]), C_PEG * 1.15, 4, 0.5)
	else:
		_tube(pegs, PackedVector3Array([peg + Vector3(0.12, 0.012, 0.18), peg + Vector3(0.3, 0.012, 0.1)]), PackedFloat32Array([0.012, 0.012]), C_PEG * 1.15, 4, 0.5)
	for k in 3:
		_disc(pegs, peg + Vector3(0.09 * sin(k * 2.4 + 0.3), 0.004 + 0.001 * k, 0.08 * cos(k * 2.4 + 0.3)), 0.06 + 0.02 * k, C_SOIL * (0.9 + 0.08 * k))
	# Their own legs on the hung player's own screen (above their eye, up to the rope round their ankle).
	if state == "holding" and _victim != "" and _victim == my_id():
		var ankle := _ankle(tip, t)
		var down := (Vector3(0, -1, 0)).rotated(Vector3.RIGHT, _ankle_angle(t))
		for side: float in [-0.09, 0.09]:
			var foot := ankle + Vector3(side, 0, 0)
			_tube(pegs, PackedVector3Array([foot - down * 0.06, foot + down * 0.1]), PackedFloat32Array([0.06, 0.055]), C_BOOT, 6, 0.5)
			_tube(pegs, PackedVector3Array([foot + down * 0.1, foot + down * 0.85]), PackedFloat32Array([0.07, 0.09]), C_SUIT, 6, 0.5)
	for sl: Array in solid_leaves:
		_solid_leaf(pegs, sl[0], sl[1], sl[2])
	var mesh := ArrayMesh.new()
	bark.commit(mesh)
	mesh.surface_set_material(0, _bark)
	leaf.commit(mesh)
	mesh.surface_set_material(1, _leaf)
	rope.commit(mesh)
	mesh.surface_set_material(2, _rope)
	pegs.commit(mesh)
	mesh.surface_set_material(3, _peg)
	_mesh.mesh = mesh

## The drawn loop's radius: exactly loop_r (n[2]), the line a body's middle must cross to be taken (the lead's ruling):
## a player whose feet are outside the rope they see is always safe.
static func ring_radius(rec: Dictionary) -> float:
	return float(rec["n"][Snare.N_LOOP])

## The rope's colour on the ground the loop lies on (the floor's own surface map).
static func rope_colour(plan: Variant, x: float, z: float) -> Color:
	var g: Variant = Arboretum.garden_of(plan) if plan != null else null
	if g == null:
		return C_ROPE
	var cs := float(plan.cell_size)
	var i := int(floor(z / cs)) * int(plan.width) + int(floor(x / cs))
	if i < 0 or i >= int(g.cells.size()):
		return C_ROPE
	return C_ROPE_DARK if int(g.cells[i]) == Noises.GRAVEL else C_ROPE_PALE

## A straight run of rope from a to b, in short pieces so its lay shows.
static func _line(a: Vector3, b: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := maxi(2, int(ceil(a.distance_to(b) / (LAY * 0.5))))
	for k in n + 1:
		out.append(a.lerp(b, float(k) / n))
	return out

## Rope along `pts`: a matte tube whose two strands twist round it (darker grooves spiralling along its lay), the
## floor's light alone showing it.
func _rope_through(st: SurfaceTool, pts: PackedVector3Array, col: Color, radius: float) -> void:
	var v := 0.0
	var sides := 6
	for r in pts.size() - 1:
		var axis := (pts[r + 1] - pts[r])
		var len := axis.length()
		if len < 1e-5:
			continue
		axis = axis / len
		var ref := Vector3.FORWARD if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var u := ref.cross(axis).normalized()
		var w := u.cross(axis).normalized()
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var s0 := u * cos(a0) + w * sin(a0)
			var s1 := u * cos(a1) + w * sin(a1)
			var q := [pts[r] + s0 * radius, pts[r] + s1 * radius, pts[r + 1] + s1 * radius, pts[r + 1] + s0 * radius]
			var lay := [[a0, v], [a1, v], [a1, v + len], [a0, v + len]]
			var nrm := [s0, s1, s1, s0]
			for k: int in [0, 1, 2, 0, 2, 3]:
				var groove := 0.72 + 0.28 * absf(sin(2.0 * float(lay[k][0]) + TAU * float(lay[k][1]) / LAY))
				st.set_normal(nrm[k])
				st.set_color(col * groove)
				st.set_uv(Vector2(float(i) / sides, float(lay[k][1])))
				st.add_vertex(q[k])
		v += len

## The hung player's ankle (local), swinging on the rope under the crown, across the path.
func _ankle(tip: Vector3, t: float) -> Vector3:
	return tip + Vector3(0, -ROPE, 0).rotated(Vector3.RIGHT, _ankle_angle(t))

## The rope's angle from the vertical: the full swing for everyone else; on the hung player's own screen, the calmer
## swing their eye follows (hung_cam), so the rope and their legs meet their eye.
func _ankle_angle(t: float) -> float:
	if _victim != "" and _victim == my_id():
		return hung_cam(t, _kick_age(), _soft()).x
	return _swing(t)

func _kick_age() -> float:
	var kick := float(_rec["n"][Snare.N_KICK])
	return _ht - kick if kick >= 0.0 and _ht >= kick else -1.0

func _soft() -> bool:
	return base != null and bool(base.get("soft"))

## The hung player's own view at `t` s into the hang, `kick_age` s after their last kick (-1: none), with CAUGHT SCENES
## SOFT or not: x = the rope's angle the eye hangs at (rad, across the path), y = the camera's roll (rad). Pure.
static func hung_cam(t: float, kick_age: float, soft: bool) -> Vector2:
	if soft:
		return Vector2(0.0, SOFT_HEEL * smoothstep(0.0, SOFT_FLIP, t))
	var rest := SWING_REST * (1.0 - smoothstep(REST_FADE.x, REST_FADE.y, t))
	var a := SWING_A * exp(-t / EYE_DIE) * sin(TAU * t / SWING_T) + rest * sin(TAU * t / SWING_T + 0.6)
	if kick_age >= 0.0:
		a += KICK_A * exp(-kick_age / 1.8) * sin(TAU * kick_age / SWING_T)
	var eye := a * EYE_SHARE
	var roll: float
	if t < FLIP:
		roll = WHIP_ROLL * smoothstep(0.0, FLIP, t)
	else:
		roll = lerpf(WHIP_ROLL, HEEL, smoothstep(0.0, SETTLE, t - FLIP))
	return Vector2(eye, roll + eye * 0.6)

## The release: how much of the last hung view is left `tr` s after the hang ended (1 at once, 0 after RELEASE). Pure.
static func release_left(tr: float) -> float:
	return 1.0 - smoothstep(0.0, RELEASE, tr)

func _tube(st: SurfaceTool, pts: PackedVector3Array, radii: PackedFloat32Array, col: Color, sides: int, uv_len: float) -> void:
	var v := 0.0
	for r in pts.size() - 1:
		var axis := (pts[r + 1] - pts[r])
		if axis.length() < 1e-5:
			continue
		axis = axis.normalized()
		var ref := Vector3.FORWARD if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var u := ref.cross(axis).normalized()
		var w := u.cross(axis).normalized()
		var len := pts[r].distance_to(pts[r + 1]) * uv_len
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var s0 := u * cos(a0) + w * sin(a0)
			var s1 := u * cos(a1) + w * sin(a1)
			var ra := radii[mini(r, radii.size() - 1)]
			var rb := radii[mini(r + 1, radii.size() - 1)]
			var q := [pts[r] + s0 * ra, pts[r] + s1 * ra, pts[r + 1] + s1 * rb, pts[r + 1] + s0 * rb]
			var uv := [Vector2(float(i) / sides, v), Vector2(float(i + 1) / sides, v), Vector2(float(i + 1) / sides, v + len), Vector2(float(i) / sides, v + len)]
			var nrm := [s0, s1, s1, s0]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(nrm[k])
				st.set_color(col)
				st.set_uv(uv[k])
				st.add_vertex(q[k])
		v += len

func _card(st: SurfaceTool, at: Vector3, along: Vector3, across: Vector3, col: Color) -> void:
	var n := across.cross(along).normalized()
	var q := [at - across - along, at + across - along, at + across + along, at - across + along]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uv[k])
		st.add_vertex(q[k])

## One leaf card near `at` (wilted straw-brown), turned by its number so the crown is not a row of cards.
func _leaf_at(st: SurfaceTool, at: Vector3, tan: Vector3, n: int, size := 1.0) -> void:
	var across := tan.cross(Vector3(0.4 * sin(n * 2.1), 1.0, 0.4 * cos(n * 1.7))).normalized()
	var along := (tan * 0.6 + across.cross(tan) * 0.6 * (1.0 if n % 2 == 0 else -1.0)).normalized()
	_card(st, at, along * 0.36 * size, across * 0.3 * size, C_LEAF_WILT * (0.82 + 0.04 * float(n % 7)))

## Where the q-th leaf of the bowed crown sits, from the tip: bunched up round the drooping end, over the far edge and
## high enough that even a card's corner stays out of the path below head height (seen down the path over the hedges).
static func clump_offset(q: int) -> Vector3:
	var u := float(q % 11) / 10.0
	return Vector3(0.32 * sin(q * 2.3), 0.28 + 0.5 * u, 0.25 - 0.4 * absf(cos(q * 1.9)))

## One solid wilted leaf (a pointed blade, both faces), hanging along `dir`.
func _solid_leaf(st: SurfaceTool, at: Vector3, dir: Vector3, col: Color) -> void:
	var side := dir.cross(Vector3(0.3, 0.2, 1.0)).normalized() * 0.045
	var tip := at + dir * 0.17
	var n := dir.cross(side).normalized()
	for face: float in [1.0, -1.0]:
		var q := [at, at + dir * 0.07 + side, tip, at + dir * 0.07 - side]
		var order: Array = [0, 1, 2, 0, 2, 3] if face > 0.0 else [0, 2, 1, 0, 3, 2]
		for k: int in order:
			st.set_normal(n * face)
			st.set_color(col)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(q[k])

## A solid leaf's shade by where it sits in the crown (offset from the tip): the inner leaves, in the bunch's own shadow,
## darker (down to 0.6), the outer ones as they are, so from close below the bunch has depth, not one flat pale mass.
static func leaf_shade(off: Vector3, bowed: bool) -> float:
	var mid := Vector3(0.0, 0.55, 0.05) if bowed else Vector3(0.0, 0.0, 0.0)
	return lerpf(0.6, 1.0, clampf((off - mid).length() / 0.4, 0.0, 1.0))

## The base's lurch (base round four asks it by name; an older base never calls it): the slip's stagger on the lone
## player's own camera, a small roll and a dip, so the stop reads as a stagger. Degrees.
func lurch(e: Dictionary) -> Vector2:
	return Vector2(3.0, 4.0) if str(e.get("type", "")) == "dangerStumble" else Vector2.ZERO

func _disc(st: SurfaceTool, at: Vector3, r: float, col: Color) -> void:
	for k in 10:
		var a0 := TAU * k / 10.0
		var a1 := TAU * (k + 1) / 10.0
		var r0 := r * (0.8 + 0.2 * sin(a0 * 3.0))
		var r1 := r * (0.8 + 0.2 * sin(a1 * 3.0))
		for p: Vector3 in [at, at + Vector3(sin(a1) * r1, 0, cos(a1) * r1), at + Vector3(sin(a0) * r0, 0, cos(a0) * r0)]:
			st.set_normal(Vector3.UP)
			st.set_color(col)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(p)

# ---------------------------------------------------------------------------------------------
# The hung player: their figure upside down from the ankle, and their own camera turned over. After client/main.gd.

func _process(_delta: float) -> void:
	if _rec.is_empty():
		return
	var holding := str(_rec.get("state", "")) == "holding"
	if not holding:
		_let_go()
		# The hang ended on this screen's own player: ease the eye and the roll back over RELEASE s (by host time).
		if _was_me:
			var left := release_left(seconds_in(_rec, _ht))
			var cam0 := get_viewport().get_camera_3d()
			if cam0 != null and left > 0.0:
				cam0.global_position = cam0.global_position.lerp(_last_head, left)
				cam0.rotation.z += _last_roll * left
			if left <= 0.0:
				_was_me = false
		return
	if _victim == "":
		_victim = _find_victim()
		if _victim == "":
			return
	var t := seconds_in(_rec, _ht)
	var pts_tip := to_global(_tip_local(t))
	var swing := _swing(t)
	var turn := maxf(1.0, float(_rec["n"][Snare.N_TURN]))
	var spin := TAU * fmod(_ht, turn) / turn
	var across := global_transform.basis * Vector3.RIGHT
	var turned := Basis(across.normalized(), swing) * Basis(Vector3.UP, spin + rotation.y) * Basis(Vector3.RIGHT, PI)
	var ankle := pts_tip + (Basis(across.normalized(), swing) * Vector3(0, -ROPE, 0))
	if _victim == my_id():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			# Hung by the ankle: the eye at the head a forearm off the ground, swinging with half the rope's swing, the
			# view rolled hard in the whip and settling heeled over, never upside down; SOFT: still, a small heel.
			var soft := _soft()
			var hc := hung_cam(t, _kick_age(), soft)
			var eb := Basis(across.normalized(), hc.x)
			var head := pts_tip + eb * Vector3(0, -(ROPE + EYE_DOWN), 0)
			var f := smoothstep(0.0, SOFT_FLIP if soft else FLIP, t)
			cam.global_position = cam.global_position.lerp(head, f)
			cam.rotation.z += hc.y
			_last_head = cam.global_position
			_last_roll = hc.y
			_was_me = true
		return
	if _fig == null or not is_instance_valid(_fig):
		_fig = get_tree().root.find_child("Crew_%s" % _victim, true, false) as Node3D
	if _fig != null and _fig.has_method("debug_pose"):
		var ka := _kick_age()
		if ka >= 0.0 and ka < KICK_POSE:
			_fig.call("debug_pose", KICK_CLIP, KICK_AT + ka)
		else:
			_fig.call("debug_pose", HUNG_CLIP, HUNG_AT)
		_fig.global_transform = Transform3D(turned, ankle)

func _tip_local(t: float) -> Vector3:
	var sway := 0.03 * sin(_ht * 1.3 + _seed) + 0.05 * _swing(t)
	var pts := _trunk(_bend("holding", Snare.HOW_HOLDING, t), sway)
	return pts[pts.size() - 1]

func _let_go() -> void:
	if _fig != null and is_instance_valid(_fig) and _fig.has_method("debug_pose"):
		_fig.call("debug_pose", "", 0.0)
	_fig = null
	_victim = ""

## The hung player's id: the pin hanging under this crown.
func _find_victim() -> String:
	if base == null:
		return ""
	var at := Snare.hang_at(_rec, null)
	for p: Array in (base.get("block") as Dictionary).get("pins", []):
		if str(p[1]) == "hang" and Vector2(float(p[2]) - at.x, float(p[4]) - at.z).length() < 0.2:
			return str(p[0])
	return ""

## Tests and the look script: what this view draws now.
func describe() -> Dictionary:
	var t := seconds_in(_rec, _ht)
	return {"state": str(_rec.get("state", "")), "bend": _bend(str(_rec.get("state", "")), int(_rec["n"][Snare.N_HOW]), t),
		"victim": _victim, "hum": _hum.playing, "strain": _strain.playing}

# ---------------------------------------------------------------------------------------------
# The sounds, made once from arithmetic (a seeded generator, so every run makes the same ones).

static func _sound(key: String) -> AudioStreamWAV:
	if _sounds.has(key):
		return _sounds[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var a: PackedFloat32Array
	var loop := false
	match key:
		"hum":
			a = _hum_wave(rng)
			loop = true
		"whip":
			a = _whip_wave(rng)
		"slip":
			a = _slip_wave(rng)
		"kick":
			a = _kick_wave(rng)
		"cut":
			a = _cut_wave(rng)
		"drop":
			a = _drop_wave(rng)
		_:
			if key.begins_with("strain_"):
				a = _strain_wave(rng, int(key.get_slice("_", 1)))
			else:
				a = _creak_wave(rng, int(key.get_slice("_", 1)), 520.0, 0.5)
	var band: Array = BANDS[category_of(key)]
	var w := _wav(a, loop, (float(band[0]) + float(band[1])) * 0.5)
	_sounds[key] = w
	return w

## Every sound this view makes, by name (the test measures each against its category's band).
const KEYS: Array[String] = ["hum", "whip", "slip", "kick", "cut", "drop", "strain_0", "strain_1", "strain_2", "creak_0", "creak_1"]

## The mix category a sound of this view plays in.
static func category_of(key: String) -> StringName:
	return CAT_OF.get(key, &"effect")

## The loudness measure() takes (the RMS in dBFS of the samples above -50 dBFS).
static func _loud(a: PackedFloat32Array) -> float:
	var floor_lin := db_to_linear(-50.0)
	var sum := 0.0
	var n := 0
	for v in a:
		if absf(v) >= floor_lin:
			sum += v * v
			n += 1
	return 10.0 * log(sum / n) / log(10.0) if n > 0 else -INF

## A 16-bit stream at `loud_db` (the middle of its category's band), its peaks held under -1.5 dBFS by a soft limit.
static func _wav(a: PackedFloat32Array, loop: bool, loud_db: float) -> AudioStreamWAV:
	var peak := 0.0001
	for v in a:
		peak = maxf(peak, absf(v))
	var ceiling := db_to_linear(-1.5)
	var gain := 1.0 / peak
	var y := PackedFloat32Array()
	y.resize(a.size())
	for _it in 6:
		for i in a.size():
			y[i] = ceiling * tanh(a[i] * gain / ceiling)
		var l := _loud(y)
		if absf(l - loud_db) < 0.25:
			break
		gain *= db_to_linear(loud_db - l)
	var data := PackedByteArray()
	data.resize(a.size() * 2)
	for i in a.size():
		data.encode_s16(i * 2, int(clampf(y[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = a.size()
	return w

static func _buf(secs: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(secs * RATE))
	return a

## A two-pole resonator over a signal (a band at `hz`, its width set by `q`).
class Reso:
	var y1 := 0.0
	var y2 := 0.0
	func run(x: float, hz: float, q: float) -> float:
		var r := exp(-PI * hz / q / RATE)
		var c := 2.0 * r * cos(TAU * hz / RATE)
		var y := x * (1.0 - r) + c * y1 - r * r * y2
		y2 = y1
		y1 = y
		return y

## Wood under strain: a dry tick, then a groan of stick-slip pulses (rate falling) through the trunk's low bands.
static func _strain_wave(rng: RandomNumberGenerator, v: int) -> PackedFloat32Array:
	var a := _buf(1.15)
	var tick := Reso.new()
	for i in int(0.03 * RATE):
		var t := float(i) / RATE
		a[i] += tick.run((rng.randf() - 0.5) * exp(-t * 400.0), 1900.0 + 300.0 * v, 9.0) * 3.0
	var lo := Reso.new()
	var mid := Reso.new()
	var hi := Reso.new()
	var phase := 0.0
	var start := 0.12 + 0.03 * v
	var dur := 0.7 + 0.08 * v
	for i in range(int(start * RATE), a.size()):
		var t := float(i) / RATE - start
		if t > dur:
			break
		var env := sin(PI * t / dur) * (0.6 + 0.4 * sin(t * 17.0 + v))
		var rate := lerpf(38.0 + 6.0 * v, 17.0, t / dur)
		phase += rate / RATE
		var pulse := 0.0
		if phase >= 1.0:
			phase -= 1.0
			pulse = 1.0 + 0.4 * rng.randf()
		var x := pulse + (rng.randf() - 0.5) * 0.05
		var f0 := lerpf(185.0, 120.0, t / dur)
		a[i] += (lo.run(x, f0, 6.0) * 1.4 + mid.run(x, f0 * 2.7, 9.0) * 0.8 + hi.run(x, 950.0 + 80.0 * v, 14.0) * 0.35) * env
	return a

## The taut line in the air: a breathy whistle with a slow swell (a loop).
static func _hum_wave(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _buf(4.8)
	var r := Reso.new()
	for i in a.size():
		var t := float(i) / RATE
		var swell := 0.55 + 0.45 * sin(TAU * t / 4.8) * sin(TAU * t / 2.4 + 0.5)
		a[i] = (r.run((rng.randf() - 0.5), 310.0 + 6.0 * sin(TAU * t / 1.2), 60.0) * 2.0 + sin(TAU * 310.0 * t) * 0.02) * swell
	# A clean seam.
	for i in 400:
		var k := float(i) / 400.0
		a[i] *= k
		a[a.size() - 1 - i] *= k
	return a

## The whip: a rising whoosh, the crack, and the leaves thrashing.
static func _whip_wave(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _buf(1.4)
	var r := Reso.new()
	for i in int(0.32 * RATE):
		var t := float(i) / RATE
		var env := pow(t / 0.32, 2.0)
		a[i] += r.run(rng.randf() - 0.5, lerpf(300.0, 2400.0, t / 0.32), 3.0) * env * 2.5
	var c0 := int(0.3 * RATE)
	var thump := Reso.new()
	for i in range(c0, mini(a.size(), c0 + int(0.25 * RATE))):
		var t := float(i - c0) / RATE
		a[i] += (rng.randf() - 0.5) * exp(-t * 90.0) * 2.2 + thump.run((rng.randf() - 0.5) * exp(-t * 30.0), 110.0, 4.0) * 3.0
	var leaves := Reso.new()
	for i in range(c0, a.size()):
		var t := float(i - c0) / RATE
		var flutter := 0.5 + 0.5 * sin(t * 55.0 + sin(t * 13.0) * 3.0)
		a[i] += leaves.run(rng.randf() - 0.5, 3200.0, 1.5) * exp(-t * 3.2) * flutter * 1.2
	return a

## The peg slipping: a knock and the rope's slither.
static func _slip_wave(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _buf(0.8)
	var knock := Reso.new()
	for i in int(0.12 * RATE):
		var t := float(i) / RATE
		a[i] += knock.run((rng.randf() - 0.5) * exp(-t * 120.0), 230.0, 8.0) * 4.0
	var r := Reso.new()
	for i in range(int(0.05 * RATE), a.size()):
		var t := float(i) / RATE - 0.05
		var grain := 1.0 if rng.randf() < 0.3 else 0.2
		a[i] += r.run((rng.randf() - 0.5) * grain, 2800.0, 2.0) * exp(-t * 5.0) * 1.5
	return a

## A kick: the leaves thrash and the rope twangs.
static func _kick_wave(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _buf(0.9)
	var leaves := Reso.new()
	for i in a.size():
		var t := float(i) / RATE
		a[i] += leaves.run(rng.randf() - 0.5, 3000.0, 1.5) * exp(-t * 5.0) * (0.5 + 0.5 * sin(t * 48.0)) * 1.2
		a[i] += (sin(TAU * 140.0 * t) + 0.5 * sin(TAU * 281.0 * t) + 0.25 * sin(TAU * 423.0 * t)) * exp(-t * 7.0) * 0.25
	return a

## Cut down: the rope parts with a twang, a body lands on the path.
static func _cut_wave(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _buf(1.0)
	for i in a.size():
		var t := float(i) / RATE
		a[i] += (sin(TAU * 180.0 * t * (1.0 - 0.15 * t)) + 0.4 * sin(TAU * 362.0 * t)) * exp(-t * 9.0) * 0.4
		a[i] += (rng.randf() - 0.5) * exp(-t * 200.0) * 0.8
	_thud(rng, a, 0.32)
	return a

## Let go: the rope slips and a body drops.
static func _drop_wave(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _slip_wave(rng)
	_thud(rng, a, 0.4)
	return a

static func _thud(rng: RandomNumberGenerator, a: PackedFloat32Array, at: float) -> void:
	var r := Reso.new()
	var r2 := Reso.new()
	for i in range(int(at * RATE), a.size()):
		var t := float(i) / RATE - at
		var x := (rng.randf() - 0.5) * exp(-t * 25.0)
		a[i] += r.run(x, 75.0, 3.0) * 6.0 + r2.run(x, 600.0, 2.0) * 0.6

## The loaded rope's creak with each swing: a short stick-slip at a higher pitch.
static func _creak_wave(rng: RandomNumberGenerator, v: int, hz: float, secs: float) -> PackedFloat32Array:
	var a := _buf(secs)
	var r := Reso.new()
	var r2 := Reso.new()
	var phase := 0.0
	for i in a.size():
		var t := float(i) / RATE
		phase += lerpf(60.0, 35.0 + 8.0 * v, t / secs) / RATE
		var pulse := 0.0
		if phase >= 1.0:
			phase -= 1.0
			pulse = 1.0
		var env := sin(PI * t / secs)
		a[i] = (r.run(pulse, hz + 60.0 * v, 12.0) + r2.run(pulse, hz * 2.3, 16.0) * 0.5) * env
	return a
