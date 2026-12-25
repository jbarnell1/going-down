# Dangers, the Hanging Ward's gusts (DG5) on screen. One view for the whole cavern's weather (the record sits over the
# Ward's middle; this view draws in world space). Everything moves by the record's state and since (host time), so
# every screen sees and hears the same moment:
#   - the rise: a moan from everywhere (2D), audible from its first half second and climbing; and from each walkway
#     itself (3D) its boards starting to knock and its lantern's chain to clink, so the walkway that will sway is heard
#     from where it is; the storm lanterns hung over each walkway start to swing (their light pool sliding on the deck),
#     the rags tied along the hand ropes lift off limp, and soft dust starts to blow past;
#   - the sway: a low roar (2D, nothing high in it, so the Rigger's creak still cuts through), each walkway's boards
#     rattling and its chain clinking (3D at the walkway), the lanterns swinging their widest, the rags streaming out over
#     the drop, dust blowing through;
#   - a stumble: two heavy board bangs and a scuff at the feet (3D, heard far), and in the stumbler's own ears (only) the
#     bang close and a sharp breath. The base staggers the stumbler's camera and pulses their noise meter.
# The wind and the walkways duck while the Rigger's line creaks or a door rattles, and are muffled for an ear inside a
# house (the base's own muffling values). The drawbridge's dressing and sound show only while it is lowered.
# Sounds are made here from arithmetic with a fixed seed (no files, no service), the same on every screen, each set to
# its category's loudness in the game's mix (kind_view.gd BANDS; tests/test_danger_gusts.gd measures them).
# Nothing here moves the Rigger, his lines or the Ward's own nodes: the dressing is this view's own. (The Ward's ducking
# reads the Ward view's sound players; it changes none of them.)
extends "res://client/dangers/kind_view.gd"

const Gusts = preload("res://sim/dangers/gusts.gd")
const Footing = preload("res://sim/ward/footing.gd")
const House = preload("res://sim/ward/house.gd")

const RATE := 22050
## How long the wind takes to die away after the sway (s), for sound and look.
const TAIL := 1.4
## The walkways' swing (Hz) and the lanterns' widest swing (degrees).
const SWING_HZ := 0.6
const LANTERN_DEG := 14.0
## Rags along the hand ropes: seeded uneven spacing between RAG_GAP_MIN and RAG_GAP_MAX metres, about RAG_LEN long and
## RAG_WIDTH to RAG_WIDTH_MAX wide (broad enough to read as cloth, not a rod, at the game's low resolution from 5 m).
const RAG_GAP_MIN := 1.2
const RAG_GAP_MAX := 3.5
const RAG_LEN := 0.6
const RAG_WIDTH := 0.22
const RAG_WIDTH_MAX := 0.32
## Each rag is jointed in this many pieces, narrowing to a frayed tail, so it ripples like cloth instead of a board.
const RAG_SEGS := 3
## How far the wind lifts a rag off its rope at the sway's height (degrees): out over the drop, short of flat.
const RAG_LIFT_DEG := 62.0
## Each rag hangs twisted about its own hanging axis, as cloth tied by a corner does, by a seeded RAG_TWIST_MIN to
## RAG_TWIST_MAX degrees either way, so its face (not its edge) shows to someone looking along the walkway; the wind
## turns it a little more (RAG_TWIST_WIND).
const RAG_TWIST_MIN := 40.0
const RAG_TWIST_MAX := 70.0
const RAG_TWIST_WIND := 12.0
## Dust blowing past each walkway in the wind: how many soft wisps, over how long a stretch (m).
const GRIT := 10
const GRIT_RUN := 11.0
## The local camera's widest roll on a walkway in the sway (degrees).
const ROLL_DEG := 2.0
## The lantern's bar over the deck (m), its hanger, and where its glass hangs below the bar: high enough that nobody
## walks into the lantern (its foot about 2.3 m up), long enough that the swing travels.
const LANTERN_TOP := 3.4
const HANGER := 0.75
const GLASS_DROP := HANGER + 0.2
## WARD1: one link of a lantern's chain (m).
const CHAIN_LINK := 0.1
## ROUGH1: a link's width and thickness (m; were 0.045 and 0.014, under a pixel of the game's 480 x 270 picture at 6 m),
## and the chain's paint: worn steel a shade lighter than the gantry's rust, catching the lantern's glow from below
## (CHAIN_GLOW at the hood, fading to CHAIN_GLOW_TOP at the bar). It lights nothing round it.
const CHAIN_W := 0.07
const CHAIN_T := 0.04
const CHAIN_STEEL := Color("#8c7866")
const CHAIN_GLOW := 0.9
const CHAIN_GLOW_TOP := 0.45
## The sign over the first walkway: the middle of its plate, metres above the deck (its foot about 2.1 m up).
const SIGN_HEIGHT := 2.5
const SIGN_SIZE := Vector2(1.3, 0.74)
const SIGN_TEXT := "IN A DRAUGHT,\nSTAND STILL\nOR STOOP."
## The category of each sound in the mix (kind_view.gd CATS and BANDS). The wind is the warning everyone must notice,
## so it is an effect (MIX.md: "A warning you must notice"), not a bed.
const WIND_CAT := &"effect"
const WALKWAY_CAT := &"effect"
const BANG_CAT := &"effect"
const OWN_CAT := &"player"
## While the Rigger's line creaks or a door rattles (the Ward view's own players), the wind and walkways duck by DUCK_DB,
## and stay down DUCK_HOLD s after.
const DUCK_DB := -10.0
const DUCK_HOLD := 1.5
## The duck eases in and out over this long (s of host time), never a hard step.
const DUCK_RAMP := 0.3
## How the sway's roar sits under the rise's peak (dB), and the crossfade between them (s).
const SWAY_UNDER_DB := -3.0
const CROSSFADE := 0.4
## The roar's low-pass (Hz, four poles).
const ROAR_HZ := 650.0

var _world: Node3D
var _lanterns: Array[Dictionary] = []   # {pivot, glow, phase, at, deck, pool, pool_mat}
var _rags: Array[Dictionary] = []       # {node: Node3D, segs: Array[Node3D], phase, side, dir}
var _grit: Array[Dictionary] = []       # {mm: MultiMesh, node: MultiMeshInstance3D, mid, across, rows}
var _walkway_sounds: Array[AudioStreamPlayer3D] = []
## Per walkway (layout bridge index): its dressing's node, and whether it is the drawbridge.
var _groups: Array[Node3D] = []
var _winch := -1
var _wind: AudioStreamPlayer
var _wind_muffled: AudioStreamPlayer
var _own: AudioStreamPlayer
var _ward: Variant = null
var _ward_view: Variant = null
var _heading := 0.0
var _built_rise := -1.0
var _built_sway := -1.0
## The roll this view asks for the local camera now (radians), for the base or main to add.
var roll_now := 0.0
## Tests: what the view last started ([name, from]); which walkways' sounds were started last.
var played: Array = []
var sounding: Array[int] = []
var _join := false
var _dressed := false
## Where the sign hangs (world), and the size its words take on the plate (m), for the tests and the look script.
var sign_at := Vector3.INF
var sign_words := Vector2.ZERO
## Tests: an ear (feet) to use instead of the camera's.
var ear_override := Vector3.INF
## Whether the ear is inside a house now, and the host time the duck lasts until.
var indoors := false
var duck_until := -INF
## The duck as applied now (dB, 0 to DUCK_DB) and the host time it was last eased.
var duck_now := 0.0
var _duck_at := -INF
var _room_next := 0.0
var _duck_next := 0.0

static var _cache := {}

## PERF1: make this kind's sounds for a rise and a sway now (the Ward's scene is made behind the shut doors,
## client/main.gd _enter_ward_floor), so build() at the doors finds them made. The same arithmetic, the same
## streams: build() only reads them from the cache. Rise and sway as the rules send them (Gusts.rise_secs and
## sway_secs of the room's settings); other values are simply made at build() as before.
static func prewarm(rise: float, sway: float) -> void:
	_made_by_now()
	wind(rise, sway)
	muffled(rise, sway)
	walkway(rise, sway)
	stumble()
	own_stumble()

## SPD2: the same, beside the game, on the ride down to the Ward: making them takes most of a second, and in the frame that
## builds the Ward it was most of what that frame took. Whoever wants a sound before the work is done waits for the rest of
## it. A browser has no thread to spare: there they are made with the Ward, as before.
static var _making := -1
static func prewarm_beside(rise: float, sway: float) -> void:
	if _making >= 0 or OS.has_feature("web") or prewarmed(rise, sway):
		return
	_making = WorkerThreadPool.add_task(prewarm.bind(rise, sway), false, "the Ward's wind")

## Before anything reads or writes the sounds kept: the work beside the game is over (from that work itself: nothing).
static func _made_by_now() -> void:
	if _making >= 0 and OS.get_thread_caller_id() == OS.get_main_thread_id():
		WorkerThreadPool.wait_for_task_completion(_making)
		_making = -1

## Tests: whether the sounds for this rise and sway are made already.
static func prewarmed(rise: float, sway: float) -> bool:
	_made_by_now()
	return _cache.has("wind:%.2f:%.2f" % [rise, sway]) and _cache.has("muffled:%.2f:%.2f" % [rise, sway]) 		and _cache.has("walkway:%.2f:%.2f" % [rise, sway]) and _cache.has("stumble") and _cache.has("own")

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_ward = ctx.get("ward")
	var n: Array = rec.get("n", [])
	_heading = float(n[4]) if n.size() > 4 else 0.0
	_world = Node3D.new()
	_world.name = "GustsWorld"
	_world.top_level = true
	add_child(_world)
	_world.global_transform = Transform3D.IDENTITY
	_wind = _player2d(WIND_CAT)
	_wind_muffled = _player2d(WIND_CAT)
	_wind_muffled.volume_db = -80.0
	_own = _player2d(OWN_CAT)
	_own.stream = own_stumble()
	_dress_when_ready()
	_ensure_streams(rec)
	# A screen that comes in mid-gust joins the sound at its first frame, when it knows the host time.
	_join = StringName(str(rec.get("state", "calm"))) != &"calm"

## A 2D player at the mix's level for a category (Sfx.BASE_DB, the category's bus).
func _player2d(category: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = (CATS[category] as Array)[0]
	p.volume_db = Sfx.BASE_DB
	add_child(p)
	return p

## A 3D player that stays (the walkway's sound), at the mix's level, unit size and reach for a category.
func _player3d_kept(category: StringName, at: Vector3, parent: Node3D) -> AudioStreamPlayer3D:
	var row: Array = CATS[category]
	var p := AudioStreamPlayer3D.new()
	p.bus = row[0]
	p.volume_db = Sfx.BASE_DB
	p.max_db = 0.0
	p.unit_size = float(row[1])
	p.max_distance = float(row[2])
	p.attenuation_filter_cutoff_hz = CLEAR_CUTOFF_HZ
	parent.add_child(p)
	p.global_position = at
	return p

## The Ward's walk model: the one the base hands over, or, when the danger block reached this screen before the
## Ward was built (the base's ctx then has none), the game's own once it exists. Dresses the cavern once it has it.
func _dress_when_ready() -> void:
	if _dressed:
		return
	var floor_node: Node = null
	if is_inside_tree():
		var scene := get_tree().current_scene
		var found: Variant = scene.get("_ward_floor") if scene != null else null
		if found is Node and is_instance_valid(found):
			floor_node = found
	if _ward == null and floor_node != null:
		_ward = floor_node.get("model")
	if _ward == null:
		return
	_dressed = true
	# The Ward is drawn by its own floor node, not under the level the base puts this view in (that level is not
	# shown on the Ward): the lanterns, rags and sign go under the Ward's node, and leave with this view.
	var colors := {}
	if floor_node != null and floor_node is Node3D:
		_world.reparent(floor_node, false)
		_world.global_transform = Transform3D.IDENTITY
		tree_exiting.connect(func() -> void:
			if is_instance_valid(_world):
				_world.queue_free())
		var ward_view: Variant = floor_node.get("view")
		if ward_view is Object and is_instance_valid(ward_view):
			_ward_view = ward_view
			if ward_view.get("colors") is Dictionary:
				colors = ward_view.get("colors")
	_dress(_ward.layout, colors)
	if _has_sign_room():
		_sign(colors)
	_built_rise = -1.0
	var bridge_mid := Vector3.INF
	if _winch >= 0:
		var bp: Array = _ward.layout.bridges[_winch].path
		bridge_mid = Footing.path_point(bp[0]).lerp(Footing.path_point(bp[-1]), 0.5)
	print("gusts view: dressed %d walkways, %d lanterns, %d rags, sign at %s, drawbridge at %s" % [_ward.layout.bridges.size(), _lanterns.size(), _rags.size(), str(sign_at), str(bridge_mid)])

# --- the look --------------------------------------------------------------------------------------

func _mat(color: Color, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	return m

## ROUGH1: the chain's steel at `down` (0 at the bar, 1 at the hood), its glow the lantern's warm light; one material
## per tenth, shared.
func _chain_mat(down: float) -> StandardMaterial3D:
	var k := "chain%d" % roundi(down * 10.0)
	_made_by_now()
	if _cache.has(k):
		return _cache[k]
	var m := _mat(CHAIN_STEEL)
	m.metallic = 0.35
	m.roughness = 0.6
	m.emission_enabled = true
	m.emission = Color("#ffd09a")
	m.emission_energy_multiplier = lerpf(CHAIN_GLOW_TOP, CHAIN_GLOW, float(roundi(down * 10.0)) / 10.0)
	_cache[k] = m
	return m

## The gantries' iron: rust-worn and a shade lighter than the Ward's dark iron, so a pole and its bar read against the
## shaft (the Ward's own iron is near black there).
func _rust() -> StandardMaterial3D:
	var m := _mat(Color("#6e5546"))
	m.metallic = 0.35
	m.roughness = 0.8
	return m

## A soft round alpha texture (full in the middle, nothing at the edge), for dust and the lantern's pool.
static func _soft() -> GradientTexture2D:
	_made_by_now()
	if _cache.has("soft"):
		return _cache["soft"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 32
	_cache["soft"] = t
	return t

## A number in [0, 1) from integers alone (the same on every screen).
static func _hash(a: int, b: int) -> float:
	return fposmod(sin(float(a * 127 + b * 311) * 12.9898) * 43758.5453, 1.0)

## Storm lanterns over each walkway, rags along its hand ropes, dust to blow past it, and its sound, each walkway's under
## one node (the drawbridge's shown only while it is lowered).
func _dress(layout: Dictionary, colors: Dictionary) -> void:
	var iron := _rust()
	var glass := _mat(Color("#ffd09a"), 1.3)
	# Soot-stained sacking and linen: the Ward's own palette, one step darker than the hand rope, so a lifted rag reads as
	# cloth and not as a fresh plank.
	var cloths: Array[StandardMaterial3D] = []
	for c: String in ["#9a8a70", "#8c7c64", "#94846a", "#857560", "#90806a"]:
		var m := _mat(Color(c))
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		cloths.append(m)
	var knot := _mat(Color("#2f2822"))
	var dust := StandardMaterial3D.new()
	dust.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust.vertex_color_use_as_albedo = true
	dust.albedo_color = Color("#9c8b72")
	dust.albedo_texture = _soft()
	dust.cull_mode = BaseMaterial3D.CULL_DISABLED
	var count := 0
	for b: int in layout.bridges.size():
		var edge: Dictionary = layout.bridges[b]
		var group := Node3D.new()
		group.name = "Walkway%d" % b
		_world.add_child(group)
		_groups.append(group)
		if edge.kind == "winch":
			_winch = b
		var path: Array = edge.path
		# The lantern hangs over the walkway's longest span, at its middle, from a bar between two poles.
		var best := 1
		for i in range(1, path.size()):
			if Footing.path_point(path[i - 1]).distance_to(Footing.path_point(path[i])) > Footing.path_point(path[best - 1]).distance_to(Footing.path_point(path[best])):
				best = i
		var a := Footing.path_point(path[best - 1])
		var c := Footing.path_point(path[best])
		var mid := a.lerp(c, 0.5)
		var heading := (c - a).normalized()
		var side := heading.cross(Vector3.UP).normalized()
		_lantern(group, mid, heading, side, iron, glass, b)
		_grit_for(group, mid, side, dust, b)
		for i in range(1, path.size()):
			var p := Footing.path_point(path[i - 1])
			var q := Footing.path_point(path[i])
			var length := p.distance_to(q)
			var dir := (q - p) / maxf(length, 0.001)
			var across := dir.cross(Vector3.UP).normalized()
			var trim := minf(0.82, length * 0.24) + 0.25
			for flip: float in [-1.0, 1.0]:
				var along := trim + _hash(b * 13 + i, int(flip)) * RAG_GAP_MIN
				var n := 0
				while along <= length - trim:
					count += 1
					var at := p + dir * along + across * flip * 0.73 + Vector3.UP * 0.92
					_rag(group, at, dir, cloths[(count * 7 + b) % cloths.size()], knot, float(count) * 1.37, flip)
					n += 1
					along += lerpf(RAG_GAP_MIN, RAG_GAP_MAX, _hash(count, b))

func _lantern(group: Node3D, mid: Vector3, heading: Vector3, side: Vector3, iron: Material, glass: StandardMaterial3D, b: int) -> void:
	var top := mid + Vector3.UP * LANTERN_TOP
	# Two poles standing on the deck's edges, a bar across. WARD1 (owner, 2 Dec: "Floating lights in ward"): the poles
	# used to start at hand-rope height and the lantern hung on a 2 cm rod, so at the game's low resolution the glass
	# hung in the air; now the poles stand on the deck with an iron foot each, and the lantern hangs on a chain thick
	# enough to see from an eye on the bar.
	for flip: float in [-1.0, 1.0]:
		var pole := MeshInstance3D.new()
		pole.name = "LanternPole"
		pole.mesh = _box(Vector3(0.07, LANTERN_TOP, 0.07))
		pole.material_override = iron
		group.add_child(pole, true)
		pole.global_position = mid + side * flip * 0.73 + Vector3.UP * (LANTERN_TOP * 0.5)
		var foot := MeshInstance3D.new()
		foot.mesh = _box(Vector3(0.16, 0.04, 0.16))
		foot.material_override = iron
		group.add_child(foot)
		foot.global_position = mid + side * flip * 0.73 + Vector3.UP * 0.02
	var bar := MeshInstance3D.new()
	bar.mesh = _box(Vector3(1.54, 0.06, 0.06))
	bar.material_override = iron
	group.add_child(bar)
	bar.global_transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)).orthonormalized(), top)
	var pivot := Node3D.new()
	pivot.name = "Lantern%d" % b
	group.add_child(pivot)
	pivot.global_transform = Transform3D(Basis.looking_at(heading, Vector3.UP), top)
	var parts: Array = [
		# [mesh, y]
		[_box(Vector3(0.07, 0.07, 0.07)), -0.01],
		[_cyl(0.035, 0.15, 0.09), -HANGER - 0.04],
		[_cyl(0.1, 0.1, 0.24), -GLASS_DROP],
		[_cyl(0.13, 0.13, 0.04), -GLASS_DROP - 0.14],
	]
	for k in parts.size():
		var mi := MeshInstance3D.new()
		mi.mesh = parts[k][0]
		mi.position = Vector3(0, float(parts[k][1]), 0)
		pivot.add_child(mi)
		if k == 2:
			var g := glass.duplicate() as StandardMaterial3D
			mi.material_override = g
			_lanterns.append({"pivot": pivot, "glow": g, "phase": float(b) * 0.9, "at": top - Vector3.UP * GLASS_DROP, "deck": mid})
		else:
			mi.material_override = iron
	# The chain: links a quarter turn apart, from the eye on the bar down to the hood.
	var y := -0.04
	var turn := false
	while y > -HANGER - 0.01:
		var link := MeshInstance3D.new()
		link.name = "ChainLink"
		link.mesh = _box(Vector3(CHAIN_W, CHAIN_LINK, CHAIN_T))
		link.material_override = _chain_mat(clampf((y - CHAIN_LINK * 0.5) / -HANGER, 0.0, 1.0))
		link.position = Vector3(0, y - CHAIN_LINK * 0.5, 0)
		link.rotation.y = PI * 0.5 if turn else 0.0
		pivot.add_child(link)
		y -= CHAIN_LINK - 0.015
		turn = not turn
	for corner in 4:
		var wire := MeshInstance3D.new()
		wire.mesh = _box(Vector3(0.022, 0.27, 0.022))
		wire.material_override = iron
		var ang := TAU * corner / 4.0 + PI / 4.0
		wire.position = Vector3(cos(ang) * 0.115, -GLASS_DROP, sin(ang) * 0.115)
		pivot.add_child(wire)
	# The lantern's pool of light on the deck: a soft warm patch (no light of its own) that slides as it swings.
	var pool := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 1.5)
	pool.mesh = q
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.albedo_texture = _soft()
	pm.albedo_color = Color(1.0, 0.72, 0.42, 0.28)
	pool.material_override = pm
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(pool)
	pool.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), mid + Vector3.UP * 0.03)
	_lanterns[-1]["pool"] = pool
	_lanterns[-1]["pool_mat"] = pm
	# The walkway's own sound (boards and chain), at its middle, a little over the deck.
	_walkway_sounds.append(_player3d_kept(WALKWAY_CAT, mid + Vector3.UP * 0.8, group))

func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 8
	return m

func _rag(group: Node3D, at: Vector3, dir: Vector3, mat: StandardMaterial3D, knot_mat: StandardMaterial3D, phase: float, side: float) -> void:
	var pivot := Node3D.new()
	group.add_child(pivot)
	# Its x axis along the rope, so a turn about x lifts it out sideways.
	pivot.global_transform = Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)).orthonormalized(), at)
	var rag_len := RAG_LEN * (0.6 + 0.6 * fmod(phase * 0.618, 1.0))
	var width := lerpf(RAG_WIDTH, RAG_WIDTH_MAX, fmod(phase * 0.37, 1.0))
	var piece := rag_len / RAG_SEGS
	var parent: Node3D = pivot
	var segs: Array[Node3D] = []
	for k in RAG_SEGS:
		var seg := Node3D.new()
		seg.position = Vector3(0, 0.0 if k == 0 else -piece, 0)
		parent.add_child(seg)
		if k < RAG_SEGS - 1:
			var strip := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(width * (1.0 - 0.18 * k), piece + 0.012)
			strip.mesh = q
			strip.material_override = mat
			strip.position = Vector3(0, -piece * 0.5, 0)
			seg.add_child(strip)
		else:
			# The tail frays: two or three narrow torn strips of uneven length.
			var tails := 2 + int(fmod(phase * 3.1, 2.0))
			for f in tails:
				var strip := MeshInstance3D.new()
				var q := QuadMesh.new()
				var tl := piece * (0.6 + 0.6 * fmod(phase * (1.7 + f), 1.0))
				q.size = Vector2(width * 0.28, tl)
				strip.mesh = q
				strip.material_override = mat
				strip.position = Vector3(0, -tl * 0.5, (float(f) - float(tails - 1) * 0.5) * width * 0.3)
				strip.rotation.x = (float(f) - float(tails - 1) * 0.5) * 0.25
				seg.add_child(strip)
		segs.append(seg)
		parent = seg
	var k_mesh := MeshInstance3D.new()
	k_mesh.mesh = _box(Vector3(0.05, 0.035, 0.035))
	k_mesh.material_override = knot_mat
	pivot.add_child(k_mesh)
	# The twist: seeded from the rag's own number (the same on every screen), either way.
	var tw := deg_to_rad(lerpf(RAG_TWIST_MIN, RAG_TWIST_MAX, fmod(phase * 0.731, 1.0))) * (1.0 if fmod(phase * 2.17, 1.0) < 0.5 else -1.0)
	var rest := pivot.transform.basis
	pivot.transform.basis = rest * Basis(Vector3.UP, tw)
	_rags.append({"node": pivot, "segs": segs, "phase": phase, "side": side, "dir": dir, "rest": rest, "twist": tw})

## Dust for one walkway: GRIT soft wisps of uneven size in one multimesh near its middle, shown only while it blows.
func _grit_for(group: Node3D, mid: Vector3, side: Vector3, mat: StandardMaterial3D, b: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = GRIT
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	group.add_child(node)
	node.global_position = mid
	var rows: Array = []
	for i in GRIT:
		# Fixed per wisp, from its number alone (the same on every screen): across, height, phase, length, depth, slant.
		rows.append([lerpf(-2.6, 2.6, _hash(i * 3 + 1, b)), lerpf(0.2, 2.6, _hash(i * 5 + 2, b)), _hash(i * 7 + 3, b),
			lerpf(0.3, 1.5, _hash(i * 11 + 4, b)), lerpf(0.08, 0.22, _hash(i * 13 + 5, b)), lerpf(-0.3, 0.3, _hash(i * 17 + 6, b))])
	_grit.append({"mm": mm, "node": node, "mid": mid, "across": side, "rows": rows})

## Whether the Ward has its parlour (house 0, where the lift opens) to hang the sign by.
func _has_sign_room() -> bool:
	return _ward != null and _ward.houses.size() > 0

## A small enamel plate over the mouth of the first walkway out of the parlour (the lift's house), facing the house,
## in the company's dry voice: the first walkway a crew steps onto. Two posts on the hand-rope line, a bar, the plate
## hung under it above head height. Dark enamel with pale words, like the Ward's house plates, sooted along the top.
func _sign(_colors: Dictionary) -> void:
	for edge: Dictionary in _ward.layout.bridges:
		if int(edge.a) != 0 and int(edge.b) != 0:
			continue
		if edge.kind == "winch":
			continue
		var path: Array = edge.path
		var dock := Footing.path_point(path[0] if int(edge.a) == 0 else path[-1])
		var next := Footing.path_point(path[1] if int(edge.a) == 0 else path[-2])
		var heading := (next - dock).normalized()
		var across := heading.cross(Vector3.UP).normalized()
		var foot := dock + heading * 0.55
		var iron := _rust()
		var bar_y := SIGN_HEIGHT + SIGN_SIZE.y * 0.5 + 0.12
		for flip: float in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			post.mesh = _box(Vector3(0.06, bar_y, 0.06))
			post.material_override = iron
			_world.add_child(post)
			post.global_position = foot + across * flip * 0.76 + Vector3.UP * bar_y * 0.5
		var zdir := -heading
		var face := Basis(Vector3.UP.cross(zdir).normalized(), Vector3.UP, zdir)
		var bar := MeshInstance3D.new()
		bar.mesh = _box(Vector3(1.6, 0.06, 0.06))
		bar.material_override = iron
		_world.add_child(bar)
		bar.global_transform = Transform3D(face, foot + Vector3.UP * bar_y)
		_plate(face, foot + Vector3.UP * SIGN_HEIGHT, zdir, iron, bar_y - SIGN_HEIGHT)
		return

func _plate(face: Basis, at: Vector3, inward: Vector3, iron: Material, up_to_bar: float) -> void:
	var frame := MeshInstance3D.new()
	frame.mesh = _box(Vector3(SIGN_SIZE.x + 0.06, SIGN_SIZE.y + 0.06, 0.02))
	frame.material_override = iron
	_world.add_child(frame)
	frame.global_transform = Transform3D(face, at - inward * 0.004)
	var plate := MeshInstance3D.new()
	plate.mesh = _box(Vector3(SIGN_SIZE.x, SIGN_SIZE.y, 0.02))
	plate.material_override = _mat(Color("#39322b"))
	plate.name = "GustSign"
	_world.add_child(plate)
	plate.global_transform = Transform3D(face, at + inward * 0.004)
	# Soot along the top edge and a chip or two at the corners.
	var soot := _mat(Color("#191512"))
	for row: Array in [[Vector3(0, SIGN_SIZE.y * 0.5 - 0.035, 0), Vector3(SIGN_SIZE.x, 0.07, 0.004)],
			[Vector3(-SIGN_SIZE.x * 0.5 + 0.06, -SIGN_SIZE.y * 0.5 + 0.05, 0), Vector3(0.07, 0.05, 0.004)],
			[Vector3(SIGN_SIZE.x * 0.5 - 0.1, SIGN_SIZE.y * 0.5 - 0.09, 0), Vector3(0.05, 0.04, 0.004)]]:
		var s := MeshInstance3D.new()
		s.mesh = _box(row[1])
		s.material_override = soot
		_world.add_child(s)
		s.global_transform = Transform3D(face, at + face * (row[0] as Vector3) + inward * 0.016)
	sign_at = at
	for flip: float in [-1.0, 1.0]:
		var hook := MeshInstance3D.new()
		hook.mesh = _box(Vector3(0.018, up_to_bar - SIGN_SIZE.y * 0.5, 0.018))
		hook.material_override = iron
		_world.add_child(hook)
		hook.global_transform = Transform3D(face, at + face.x * flip * (SIGN_SIZE.x * 0.5 - 0.08) + Vector3.UP * (SIGN_SIZE.y * 0.5 + (up_to_bar - SIGN_SIZE.y * 0.5) * 0.5))
	var label := Label3D.new()
	label.text = SIGN_TEXT
	label.font_size = 48
	label.outline_size = 0
	label.modulate = Color("#d6cbb0")
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.shaded = true
	label.double_sided = false
	# Sized to sit inside the plate with a margin: the widest line and all lines measured in the label's font.
	var px := words_size(label.font_size)
	label.pixel_size = minf(SIGN_SIZE.x * 0.86 / px.x, SIGN_SIZE.y * 0.78 / px.y)
	sign_words = px * label.pixel_size
	label.name = "GustSignWords"
	_world.add_child(label)
	label.global_transform = Transform3D(face, at + inward * 0.02 - Vector3.UP * 0.02)

## The sign's words at a font size, in pixels: the widest line and the height of every line.
static func words_size(font_size: int) -> Vector2:
	var font: Font = ThemeDB.fallback_font
	var lines := SIGN_TEXT.split("\n")
	var widest := 0.0
	for line in lines:
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return Vector2(widest, font.get_height(font_size) * lines.size())

# --- the wind ---------------------------------------------------------------------------------------

## How hard the wind blows now (0 calm .. 1 the sway), from the record and host time alone.
static func strength(state: StringName, secs: float, rise: float, sway: float) -> float:
	match state:
		&"rising":
			# A first stir at once (the rags lift off limp, the lantern starts its first swing, dust starts), so even a
			# still a third of a second in is plainly not a calm; then the build.
			var k := clampf(secs / maxf(rise, 0.01), 0.0, 1.0)
			return 0.55 * smoothstep(0.0, 0.3, secs) + 0.25 * k * k
		&"swaying":
			var fade := clampf((sway - secs) / 1.0, 0.0, 1.0)
			return lerpf(0.35, 1.0, minf(1.0, secs / 0.4)) * (0.4 + 0.6 * fade)
		&"calm":
			return 0.4 * clampf(1.0 - secs / TAIL, 0.0, 1.0)
	return 0.0

func frame(rec: Dictionary, ht: float, _delta: float) -> void:
	if not _dressed:
		_dress_when_ready()
		if _dressed:
			_ensure_streams(rec)
	if _join:
		_join = false
		changed(rec, {}, ht)
	var n: Array = rec.get("n", [])
	var rise := float(n[1]) if n.size() > 1 else Gusts.RISE
	var sway := float(n[2]) if n.size() > 2 else Gusts.SWAY
	# The state as host time has it (the base's scheduled()): a rise whose length has run is drawn as the sway, and a
	# sway whose length has run as the calm, before the snapshot that says so has come down the wire.
	var state := StringName(str(rec.get("state", "calm")))
	var secs := seconds_in(rec, ht)
	var since := float(rec.get("since", ht))
	if state == &"rising" and scheduled(rec, ht, &"rising", rise, &"swaying") == &"swaying":
		state = &"swaying"
		secs = maxf(0.0, ht - since - rise)
	elif state == &"swaying" and scheduled(rec, ht, &"swaying", sway, &"calm") == &"calm":
		state = &"calm"
		secs = maxf(0.0, ht - since - sway)
	# A calm that follows nothing yet (the floor's start) has no tail.
	if state == &"calm" and n.size() > 3 and int(n[3]) == 0:
		secs = TAIL
	var w := strength(state, secs, rise, sway)
	var t := ht
	_show_bridge()
	for l: Dictionary in _lanterns:
		var pivot: Node3D = l.pivot
		var swing := deg_to_rad(LANTERN_DEG) * w * sin(TAU * SWING_HZ * t + float(l.phase))
		var flutter := deg_to_rad(1.2) * sin(TAU * 0.23 * t + float(l.phase) * 2.0)
		pivot.rotation.z = swing + flutter
		pivot.rotation.x = 0.35 * swing * sin(TAU * 0.41 * t + float(l.phase))
		var on := lit(l.at)
		var g: StandardMaterial3D = l.glow
		g.emission_energy_multiplier = 1.3 if on else 0.4
		# The pool under it slides with the glass.
		var glass := pivot.global_transform * Vector3(0, -GLASS_DROP, 0)
		var deck: Vector3 = l.deck
		var pool: Node3D = l.pool
		pool.global_position = Vector3(deck.x + (glass.x - deck.x) * 1.6, deck.y + 0.03, deck.z + (glass.z - deck.z) * 1.6)
		(l.pool_mat as StandardMaterial3D).albedo_color.a = 0.28 if on else 0.06
	var across := Vector3(cos(_heading), 0.0, sin(_heading))
	for r: Dictionary in _rags:
		var node: Node3D = r.node
		var ph := float(r.phase)
		# Out over the drop on the downwind side, in against the rope on the other.
		var lean := signf(across.dot((r.dir as Vector3).cross(Vector3.UP)) * float(r.side))
		if lean == 0.0:
			lean = 1.0
		# The square root: the cloth lifts off limp at the first stir, then streams out as the wind builds.
		var lift := deg_to_rad(RAG_LIFT_DEG) * sqrt(w) * lean
		var flap := deg_to_rad(4.0 + 26.0 * w) * sin(TAU * (1.1 + 3.5 * w) * t + ph)
		# Lifted about its own rope (the rest basis's x axis), out over the drop whichever way the walkway runs; then turned
		# about its own hanging axis by its twist, a little more in the wind, so its face shows along the walkway.
		var twist := float(r.twist) + deg_to_rad(RAG_TWIST_WIND) * w * sin(TAU * 0.9 * t + ph * 1.3) * signf(float(r.twist))
		node.basis = (r.rest as Basis) * Basis.from_euler(Vector3(lift + flap, 0.0, deg_to_rad(6.0) * w * sin(TAU * 2.3 * t + ph * 1.7))) * Basis(Vector3.UP, twist)
		# The ripple runs down the cloth: each piece bends a little more, a little later; in a calm a slight sag.
		var segs: Array = r.segs
		for k in range(1, segs.size()):
			(segs[k] as Node3D).rotation.x = deg_to_rad(3.0 + 24.0 * w) * (0.6 + 0.4 * k) * sin(TAU * (1.1 + 3.5 * w) * t + ph - 1.1 * k) + deg_to_rad(5.0) * (1.0 - w) * lean
	_blow_grit(w, t, across)
	_room_and_duck(ht)
	roll_now = 0.0
	if state == &"swaying" and _ward != null:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null and Gusts.on_walkway(_ward, cam.global_position - Vector3.UP * 1.6):
			roll_now = deg_to_rad(ROLL_DEG) * w * sin(TAU * SWING_HZ * t)

## The drawbridge's dressing and sound only while the Ward's bridge is lowered (this screen's copy follows the snapshot).
func _show_bridge() -> void:
	if _winch < 0 or _ward == null or _winch >= _groups.size():
		return
	var lowered := bool(_ward.bridge_lowered)
	_groups[_winch].visible = lowered
	if not lowered and _winch < _walkway_sounds.size() and _walkway_sounds[_winch].playing:
		_walkway_sounds[_winch].stop()

## Where this screen's ear is (feet): the test's override, else the camera's, else INF.
func _ear() -> Vector3:
	if ear_override.is_finite():
		return ear_override
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	return cam.global_position - Vector3.UP * 1.6 if cam != null else Vector3.INF

## Whether feet stand inside one of the Ward's houses (the rules' own test, sim/ward/roam.gd house_holding).
static func inside_house(ward: Variant, feet: Vector3) -> bool:
	if ward == null or not feet.is_finite():
		return false
	for h: Variant in ward.houses:
		var local: Vector3 = h.to_local(feet + Vector3.UP * 0.5)
		if h.floor_bounds.has_point(Vector2(local.x, local.z)) and local.y >= -0.3 and local.y <= House.HEIGHT * float(h.storeys.size() - 1):
			return true
	return false

## Whether the Ward view is playing the Rigger's creak (his loaded line, a hang or a cut) or a door rattle now.
static func resident_sound_playing(ward_view: Variant) -> bool:
	if ward_view == null or not is_instance_valid(ward_view):
		return false
	var load_sound: Variant = ward_view.get("load_sound")
	if load_sound is AudioStreamPlayer3D and (load_sound as AudioStreamPlayer3D).playing:
		return true
	for child: Node in (ward_view as Node).get_children():
		if child is AudioStreamPlayer3D and (child as AudioStreamPlayer3D).playing:
			var s: AudioStream = (child as AudioStreamPlayer3D).stream
			if String(child.name).begins_with("DoorRattle") or (load_sound is AudioStreamPlayer3D and s != null and s == (load_sound as AudioStreamPlayer3D).stream):
				return true
	return false

## Indoors (muffled, the base's values) and the duck under the Rigger's creak, checked about ten times a second.
func _room_and_duck(ht: float) -> void:
	if ht >= _room_next or ht < _room_next - 1.0:
		_room_next = ht + 0.25
		indoors = inside_house(_ward, _ear())
	if ht >= _duck_next or ht < _duck_next - 1.0:
		_duck_next = ht + 0.1
		if resident_sound_playing(_ward_view):
			duck_until = ht + DUCK_HOLD
	apply_levels(ht)

## The wind's and the walkways' levels for now: indoors the clear wind is swapped for its muffled copy (low-passed at
## the base's MUFFLED_CUTOFF_HZ, at MUFFLED_GAIN) and the walkways are muffled the same way; under a duck all are lower.
func apply_levels(ht: float) -> void:
	var want := DUCK_DB if ht < duck_until else 0.0
	var gap := clampf(ht - _duck_at, 0.0, DUCK_RAMP) if is_finite(_duck_at) else 0.0
	_duck_at = ht
	duck_now = move_toward(duck_now, want, absf(DUCK_DB) / DUCK_RAMP * gap)
	var duck := duck_now
	var muffle := linear_to_db(MUFFLED_GAIN)
	_wind.volume_db = (-80.0 if indoors else Sfx.BASE_DB + duck)
	_wind_muffled.volume_db = (Sfx.BASE_DB + muffle + duck if indoors else -80.0)
	for p in _walkway_sounds:
		p.attenuation_filter_cutoff_hz = MUFFLED_CUTOFF_HZ if indoors else CLEAR_CUTOFF_HZ
		p.volume_db = Sfx.BASE_DB + duck + (muffle if indoors else 0.0)

## Dust streams along the wind past each walkway, faster the harder it blows; none in a calm. Soft wisps of uneven
## size, slanted and tumbling a little, drifting up; turned to face this screen's camera; dim where the light is out.
func _blow_grit(w: float, t: float, wind_dir: Vector3) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() and get_viewport() != null else null
	for g: Dictionary in _grit:
		var node: MultiMeshInstance3D = g.node
		node.visible = w > 0.03
		if not node.visible:
			continue
		var mm: MultiMesh = g.mm
		var rows: Array = g.rows
		var side: Vector3 = g.across
		var mid: Vector3 = g.mid
		var speed := 2.5 + 6.0 * w
		var dim := 1.0 if lit(mid + Vector3.UP) else 0.3
		for i in rows.size():
			var row: Array = rows[i]
			var run := fposmod(t * speed + float(row[2]) * GRIT_RUN, GRIT_RUN)
			var frac := run / GRIT_RUN
			var at := side * float(row[0]) + Vector3.UP * (float(row[1]) + 0.5 * frac + 0.12 * sin(TAU * (0.4 * t + float(row[2])))) + wind_dir * (run - GRIT_RUN * 0.5)
			var to_cam := (cam.global_position - (mid + at)).normalized() if cam != null else -side
			var slant := float(row[5]) + 0.25 * sin(TAU * (0.7 * t + float(row[2]) * 3.0))
			var x_axis := wind_dir.rotated(to_cam, slant)
			x_axis = (x_axis - to_cam * x_axis.dot(to_cam)).normalized()
			if not x_axis.is_finite() or x_axis.length() < 0.5:
				x_axis = wind_dir
			var y_axis := to_cam.cross(x_axis).normalized()
			var basis := Basis(x_axis * float(row[3]), y_axis * float(row[4]), to_cam)
			mm.set_instance_transform(i, Transform3D(basis, at))
			var fade := sin(PI * frac)
			mm.set_instance_color(i, Color(1, 1, 1, clampf(0.18 + 0.35 * w, 0.0, 0.5) * fade * dim))

## The roll a kind asks the local camera to add now (radians).
func roll() -> float:
	return roll_now

## A stumble's lurch on the stumbler's own camera (degrees: a roll and a dip forward), for a base that eases one over
## the hold (KindView.lurch, base round four); nothing for any other event.
const LURCH := Vector2(3.0, 4.0)
func lurch(e: Dictionary) -> Vector2:
	return LURCH if str(e.get("type", "")) == "dangerStumble" else Vector2.ZERO

func changed(rec: Dictionary, before: Dictionary, ht: float) -> void:
	_ensure_streams(rec)
	var state := StringName(str(rec.get("state", "calm")))
	var was := StringName(str(before.get("state", "")))
	var n: Array = rec.get("n", [])
	var rise := float(n[1]) if n.size() > 1 else Gusts.RISE
	var secs := seconds_in(rec, ht)
	if state == &"rising" and was != &"rising":
		_start_wind(secs)
		_start_walkways(secs)
	elif state == &"swaying" and was != &"swaying":
		if not _wind.playing:
			_start_wind(rise + secs)
		if not _walkways_playing():
			_start_walkways(rise + secs)

## Whether any walkway's sound started for this gust is still playing.
func _walkways_playing() -> bool:
	for b in sounding:
		if b < _walkway_sounds.size() and _walkway_sounds[b].playing:
			return true
	return false

func _start_wind(from: float) -> void:
	_wind.play(maxf(0.0, from))
	_wind_muffled.play(maxf(0.0, from))
	played.append(["wind", from])

## Each walkway from where it hangs, a touch apart in pitch and start (from its index alone, the same on every screen),
## so no two play in lockstep; the drawbridge only while lowered.
func _start_walkways(from: float) -> void:
	sounding = []
	for b in _walkway_sounds.size():
		if b == _winch and _ward != null and not bool(_ward.bridge_lowered):
			continue
		var p := _walkway_sounds[b]
		p.pitch_scale = 1.0 + 0.035 * (float((b * 37) % 7) - 3.0) / 3.0
		p.play(maxf(0.0, from + 0.05 * float(b % 4)))
		sounding.append(b)
	played.append(["walkway", from])

func event(e: Dictionary, _ht: float) -> void:
	var ty := str(e.get("type", ""))
	if ty == "dangerCue" and str(e.get("cue", "")) == "gust_stumble":
		var at := Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0)))
		# The stumbler hears it once, in their own ears (own_stumble has the bang): not again at their feet.
		var ear := _ear()
		if ear.is_finite() and Vector2(ear.x - at.x, ear.z - at.z).length() < 0.8 and absf(ear.y - at.y) < 1.0:
			played.append(["bang skipped", 0.0])
			return
		play_cue(stumble(), at + Vector3.UP * 0.2, BANG_CAT)
		played.append(["bang", 0.0])
	elif ty == "dangerStumble" and str(e.get("playerId", "")) == my_id():
		_own.play()
		played.append(["own", 0.0])

func _ensure_streams(rec: Dictionary) -> void:
	var n: Array = rec.get("n", [])
	var rise := float(n[1]) if n.size() > 1 else Gusts.RISE
	var sway := float(n[2]) if n.size() > 2 else Gusts.SWAY
	if is_equal_approx(rise, _built_rise) and is_equal_approx(sway, _built_sway):
		return
	_built_rise = rise
	_built_sway = sway
	_wind.stream = wind(rise, sway)
	_wind_muffled.stream = muffled(rise, sway)
	var r := walkway(rise, sway)
	for p in _walkway_sounds:
		p.stream = r

# --- the sounds, from arithmetic ---------------------------------------------------------------------

static func _to_wav(a: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(a.size() * 2)
	for i in a.size():
		data.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w

static func _from_wav(w: AudioStreamWAV) -> PackedFloat32Array:
	# PERF1: the samples read from one copy (w.data hands out a fresh copy of the whole buffer at every read).
	var data := w.data
	var a := PackedFloat32Array()
	a.resize(data.size() / 2)
	for i in a.size():
		a[i] = data.decode_s16(i * 2) / 32767.0
	return a

## One-pole low-pass coefficient for a cutoff.
static func _lp(hz: float) -> float:
	return 1.0 - exp(-TAU * hz / RATE)

## The sound set into the mix: scaled so its loudness (measure()'s figure) sits in the middle of its category's band,
## with a soft knee keeping every sample under the peak ceiling. Three passes: the knee takes a little loudness.
static func _fit(a: PackedFloat32Array, category: StringName) -> AudioStreamWAV:
	var band: Array = BANDS[category]
	var target := (float(band[0]) + float(band[1])) * 0.5
	var ceiling := db_to_linear(PEAK_MAX_DB - 0.5)
	var knee := ceiling * 0.7
	var w := _to_wav(a)
	for _pass in 3:
		var gain := db_to_linear(target - float(measure(w)["loud_db"]))
		for j in a.size():
			var v := a[j] * gain
			var m := absf(v)
			if m > knee:
				v = signf(v) * (knee + (ceiling - knee) * tanh((m - knee) / (ceiling - knee)))
			a[j] = v
		w = _to_wav(a)
	return w

## The whole gust: the rise (a moan from 10 dB under its peak, cutoff sweeping 150 to 600 Hz, rope ticks late), then,
## crossfaded over CROSSFADE s, the sway's roar: a four-pole low-pass at ROAR_HZ with a hollow howl riding on it, kept
## SWAY_UNDER_DB under the rise's peak and falling away over its last second; then a short tail. Nothing above about
## 1.2 kHz is loud, so the Rigger's creak (a crack at 1.6 to 6 kHz) still cuts through it. One stream, no seam.
static func wind(rise: float, sway: float) -> AudioStreamWAV:
	_made_by_now()
	var key := "wind:%.2f:%.2f" % [rise, sway]
	if _cache.has(key):
		return _cache[key]
	var out := _fit(_wind_raw(rise, sway), WIND_CAT)
	_cache[key] = out
	return out

static func _wind_raw(rise: float, sway: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501
	var total := rise + sway + TAIL
	var a := PackedFloat32Array()
	a.resize(int(total * RATE))
	var m1 := 0.0
	var m2 := 0.0
	var r1 := 0.0
	var r2 := 0.0
	var r3 := 0.0
	var r4 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var ticks: Array[float] = []
	var tt := rise * 0.55
	while tt < rise + sway * 0.8:
		ticks.append(tt)
		tt += rng.randf_range(0.12, 0.45)
	var roar_lp := _lp(ROAR_HZ)
	var under := db_to_linear(SWAY_UNDER_DB)
	for i in a.size():
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		var gust := 0.72 + 0.18 * sin(TAU * 0.37 * t) + 0.1 * sin(TAU * 0.93 * t + 1.3)
		# The moan (the rise's voice): low-passed, its cutoff and level climbing.
		var k := clampf(t / maxf(rise, 0.01), 0.0, 1.0)
		var cutoff := lerpf(150.0, 600.0, k * k)
		m1 += _lp(cutoff) * (x - m1)
		m2 += _lp(cutoff) * (m1 - m2)
		var moan := m2 * db_to_linear(lerpf(-10.0, 0.0, pow(k, 0.8)))
		# The roar (the sway's voice): four poles at ROAR_HZ, gusting.
		r1 += roar_lp * (x - r1)
		r2 += roar_lp * (r1 - r2)
		r3 += roar_lp * (r2 - r3)
		r4 += roar_lp * (r3 - r4)
		var roar := r4 * 1.2 * under * (1.0 + 0.2 * sin(TAU * 1.7 * t) * sin(TAU * 0.29 * t))
		if t >= rise + sway:
			roar *= clampf(1.0 - (t - rise - sway) / TAIL, 0.0, 1.0) * 0.3
		elif t >= rise:
			roar *= clampf((rise + sway - t) / 1.0, 0.3, 1.0)
		# The crossfade, centred on the rise's end.
		var xf := smoothstep(rise - CROSSFADE * 0.5, rise + CROSSFADE * 0.5, t)
		# A hollow howl riding on both: a resonant band whose pitch follows the gust.
		var f := lerpf(180.0, 330.0, clampf(gust * k, 0.0, 1.4) / 1.4)
		var w0 := TAU * f / RATE
		b1 += w0 * b2 + 0.012 * x
		b2 -= w0 * b1
		b2 *= 0.9995
		var howl := b1 * 0.35 * lerpf(db_to_linear(lerpf(-10.0, 0.0, pow(k, 0.8))), under, xf)
		a[i] = ((moan * (1.0 - xf) + roar * xf) * 3.2 + howl) * gust
	# Rope ticks: short damped knocks with a little body.
	for at in ticks:
		var s0 := int(at * RATE)
		var amp := rng.randf_range(0.05, 0.1)
		var hz := rng.randf_range(420.0, 620.0)
		for j in int(0.06 * RATE):
			if s0 + j >= a.size():
				break
			var t := float(j) / RATE
			a[s0 + j] += sin(TAU * hz * t) * exp(-t * 60.0) * amp
	return a

## The wind as an ear inside a house hears it: the same stream low-passed at the base's MUFFLED_CUTOFF_HZ (two poles);
## its gain (MUFFLED_GAIN) is the player's volume.
static func muffled(rise: float, sway: float) -> AudioStreamWAV:
	_made_by_now()
	var key := "muffled:%.2f:%.2f" % [rise, sway]
	if _cache.has(key):
		return _cache[key]
	var a := _from_wav(wind(rise, sway))
	var c := _lp(MUFFLED_CUTOFF_HZ)
	var l1 := 0.0
	var l2 := 0.0
	for i in a.size():
		l1 += c * (a[i] - l1)
		l2 += c * (l1 - l2)
		a[i] = l2
	var out := _to_wav(a)
	_cache[key] = out
	return out

## One walkway through a gust, from where it hangs: in the rise its boards start to knock (a woody 200 to 500 Hz body
## under a click) and its lantern's chain to clink, sparse and soft, thickening; in the sway the boards rattle hard,
## swelling with each swing of the deck, and the chain clinks at each end of the lantern's swing (short inharmonic
## metal partials at about 2.1, 3.4 and 5.7 kHz). No creak of a loaded line: that is the Rigger's alone. The clicks
## are kept dull (low-passed at 1.8 kHz) so the walkways never fill the creak's band.
static func walkway(rise: float, sway: float) -> AudioStreamWAV:
	_made_by_now()
	var key := "walkway:%.2f:%.2f" % [rise, sway]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5507
	var total := rise + sway + 0.6
	var a := PackedFloat32Array()
	a.resize(int(total * RATE))
	var t0 := 0.15
	while t0 < rise + sway:
		var swing := absf(sin(TAU * SWING_HZ * t0))
		var amp: float
		var gap: float
		if t0 < rise:
			var f := t0 / rise
			amp = lerpf(0.18, 0.45, f * f) * rng.randf_range(0.5, 1.0)
			gap = lerpf(0.45, 0.12, f) * rng.randf_range(0.6, 1.4)
		else:
			var s := t0 - rise
			var fade := clampf((sway - s) / 1.0, 0.25, 1.0)
			amp = (0.15 + 0.55 * swing) * fade * rng.randf_range(0.5, 1.0)
			gap = rng.randf_range(0.03, 0.12) / (0.4 + swing)
		var body_hz := rng.randf_range(200.0, 500.0)
		var s0 := int(t0 * RATE)
		var lp := 0.0
		var lp2 := 0.0
		for j in int(0.08 * RATE):
			if s0 + j >= a.size():
				break
			var t := float(j) / RATE
			var x := rng.randf_range(-1.0, 1.0)
			lp += _lp(1800.0) * (x - lp)
			lp2 += _lp(1800.0) * (lp - lp2)
			var click := lp2 * exp(-t * 180.0) * 0.8
			var body := sin(TAU * body_hz * t) * exp(-t * 45.0) * 0.6
			a[s0 + j] += (click + body) * amp
		t0 += gap
	# The chain: a faint clink late in the rise, fuller at each end of the swing in the sway.
	var k := 0
	while true:
		var at := rise * 0.5 + (float(k) + 0.5) / (2.0 * SWING_HZ)
		if at >= rise + sway:
			break
		var level := 0.16 * clampf((rise + sway - at) / 1.0, 0.3, 1.0) if at >= rise else 0.16 * lerpf(0.2, 0.55, (at - rise * 0.5) / (rise * 0.5))
		for clink in 2:
			var s0 := int((at + 0.045 * clink) * RATE)
			for j in int(0.06 * RATE):
				if s0 + j >= a.size():
					break
				var t := float(j) / RATE
				var e := exp(-t * 70.0)
				a[s0 + j] += (sin(TAU * 2100.0 * t) * 0.5 + sin(TAU * 3420.0 * t) * 0.3 + sin(TAU * 5730.0 * t) * 0.15) * e * level * (1.0 - 0.4 * clink)
		k += 1
	var out := _fit(a, WALKWAY_CAT)
	_cache[key] = out
	return out

## A stumble as everyone hears it: two heavy board bangs (a 110 to 130 Hz thump, so small speakers still carry it, and a
## woody crack under 2.5 kHz) and a scuff.
static func stumble() -> AudioStreamWAV:
	_made_by_now()
	if _cache.has("stumble"):
		return _cache["stumble"]
	var a := _stumble_raw()
	var out := _fit(a, BANG_CAT)
	_cache["stumble"] = out
	return out

static func _stumble_raw() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5513
	var a := PackedFloat32Array()
	a.resize(int(0.6 * RATE))
	for hit: Array in [[0.0, 128.0, 1.0], [0.15, 114.0, 0.8]]:
		var s0 := int(float(hit[0]) * RATE)
		var hp := 0.0
		var lp := 0.0
		for j in int(0.3 * RATE):
			if s0 + j >= a.size():
				break
			var t := float(j) / RATE
			var x := rng.randf_range(-1.0, 1.0)
			lp += _lp(2500.0) * (x - lp)
			hp += _lp(700.0) * (lp - hp)
			var thump := sin(TAU * float(hit[1]) * t * (1.0 - 0.15 * t)) * exp(-t * 14.0)
			var crack := (lp - hp) * exp(-t * 55.0) * 3.3
			a[s0 + j] += (thump * 0.9 + crack) * float(hit[2])
	var lp2 := 0.0
	for j in int(0.3 * RATE):
		var s0 := int(0.24 * RATE) + j
		if s0 >= a.size():
			break
		var t := float(j) / RATE
		lp2 += _lp(900.0) * (rng.randf_range(-1.0, 1.0) - lp2)
		a[s0] += lp2 * sin(PI * t / 0.3) * 0.9
	return a

## In the stumbler's own ears: the bang close and a sharp breath in.
static func own_stumble() -> AudioStreamWAV:
	_made_by_now()
	if _cache.has("own"):
		return _cache["own"]
	var bang := _stumble_raw()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	var a := PackedFloat32Array()
	a.resize(int(0.75 * RATE))
	var top := 0.0
	for v in bang:
		top = maxf(top, absf(v))
	for i in mini(bang.size(), a.size()):
		a[i] = bang[i] / maxf(top, 0.001) * 0.7
	var lp := 0.0
	var hp := 0.0
	for j in int(0.32 * RATE):
		var s0 := int(0.08 * RATE) + j
		if s0 >= a.size():
			break
		var t := float(j) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		lp += _lp(4200.0) * (x - lp)
		hp += _lp(1300.0) * (lp - hp)
		var env := pow(sin(PI * clampf(t / 0.32, 0.0, 1.0)), 0.6) * (1.0 - 0.5 * t / 0.32)
		a[s0] += (lp - hp) * env * 1.6
	var out := _fit(a, OWN_CAT)
	_cache["own"] = out
	return out
