# The four on the Reactor's floor (the-intact-crew.md: "Each has a wasted human body, a bloody, loose uniform,
# and its own drawn face on a damaged TV screen"; "Film the same crewmate bodies and rigs the players use").
# Each is the players' own figure (client/crew_view.gd, assets/entities/crewmate.glb, built by
# assets_src/blender/convict/build_crewmate.py), dressed here: the skin drained grey, the suit darkened and
# blood-soaked from a pattern seeded by seat, the limbs and trunk drawn thinner (a skeleton modifier, so the
# suit hangs on a wasted frame), the screen cracked with a dead band across it and lit pale so the drawing reads
# in the dark, and the seat number 1 to 4 on the patches.
#
# The host's `reactor` block says where each is and what it does (crew: [x, y, z, yaw, tilt, phase, clock] per
# seat, or {at, yaw, phase/state, clock, seat}); this draws it at the client's render time, between the two
# snapshots every other resident is interpolated between (client/station_view.gd hands both blocks over), so a
# late packet never shows one further on than the host has it. States: lying still while the station has power,
# crawling, standing, pursuing. Clips: the crew rig's own "taken" (its last frame lies on the floor), "crawl",
# "get_up" and "run"; the two downloaded Mixamo takes "zombie_crawl" and "zombie_run", retargeted onto this same
# rig and baked into the game model assets/station/crew_zombie.glb (assets_src/blender/convict/build_zombie_clips.py
# and zombie_clips.mjs), are played instead, at the host's clock, when every track resolves on this skeleton.
# Without that file the rig's own crawl and run are played.
#
# Heard before seen: the scrape (the library's bed roll, assets/sfx/clinic/bed_roll.ogg) plays from the four the
# moment the power cuts, before any of them moves (the host starts the first crawl 1.1 s after the cut); a
# figure the block already shows moving is held in its last still pose until that cue has been heard for
# HEARD_LEAD seconds. While they crawl, the library's crawl drag (player/crawl.ogg) comes from each; standing,
# the crew's winded breath (player/breath_winded.ogg) and the crew's footsteps (Sfx.step_at).
extends Node3D

const FaceImage = preload("res://client/station_faces.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const Point = preload("res://client/station_point.gd")
## How the four look the second and the third time the Reactor comes (client/worn_figure.gd; wear() below).
const Worn = preload("res://client/worn_figure.gd")
const Rise = preload("res://client/crew_rise.gd")
const Way = preload("res://client/dangers/way_heard.gd")
const WORN_KIT := "res://assets/entities/worn/crew_worn.glb"
const WORN_SUIT := "res://assets/entities/worn/crew_%d_%d.webp"
const ZOMBIE_MOTION := "res://assets/station/crew_zombie.glb"
const ZOMBIE_CLIPS: Array[String] = ["zombie_crawl", "zombie_run"]
const SEATS := 4
const HEARD_LEAD := 0.25
const SCREEN_GLOW := 0.95
const SKIN_TINT := Color(0.70, 0.72, 0.64)
const THIN := 0.78
## Thinned across: the trunk (so the neck, shoulders and arms under it follow) and both legs. The head is scaled
## back so the mask keeps its size.
const THIN_BONES: Array[String] = ["Spine", "LeftUpLeg", "RightUpLeg"]
const STEP_LEN := 1.0
const CRAWL_SND := "res://assets/sfx/player/crawl.ogg"
const BREATH_SND := "res://assets/sfx/player/breath_winded.ogg"
const CUE_SND := "res://assets/sfx/clinic/bed_roll.ogg"
## Tests only. "face": every seat wears seat 1's face; "smooth": draw the newer snapshot only (no interpolation);
## "state": every figure is drawn lying whatever the block says.
static var test_break := ""
## Off: play the rig's own crawl and run, as without assets/station/crew_zombie.glb (tests of that fallback).
static var zombie_motion := true

var figures: Array[CrewView] = []
var sfx: Node = null
var power := 0
var zombie_clips := false
## Per seat: the state drawn, the clip, the seat number, how far it has gone (for the stride-matched clips).
var states: Array[String] = []
var seats: Array[int] = []
var _dist: Array[float] = []
var _last: Array[Vector3] = []
var _steps: Array[float] = []
## How each gets from one clip to the next (client/crew_rise.gd): up from the floor, onto its front, between walk and run.
var _ways: Array[Rise] = []
var _yaw: Array[float] = [0.0, 0.0, 0.0, 0.0]
const TURN_RATE := 9.0   # radians a second, as the players' own figures turn on the spot
const TURN_LOW := 3.6    # and along the floor, or with its hands or one foot on it: its feet are a metre from its middle
var _part: Array[float] = []   # how much of its clip each has played (0 to 1), as drawn
var _crawl: Array[AudioStreamPlayer3D] = []
var _breath: Array[AudioStreamPlayer3D] = []
var _cue: AudioStreamPlayer3D
var _cue_at := -1.0          # seconds (Time) the scrape started; -1 not yet
var _bodies: Array = []
var _built := false

static var _suits := {}
static var _zombie_lib: AnimationLibrary = null
static var _zombie_tried := false

func _ready() -> void:
	_build()

func _build() -> void:
	if _built:
		return
	_built = true
	worn_now = _step_here()
	for i in SEATS:
		var v := CrewView.new()
		v.name = "Seat%d" % (i + 1)
		add_child(v)
		figures.append(v)
		states.append("lying")
		seats.append(i + 1)
		_dist.append(0.0)
		_last.append(Vector3.INF)
		_steps.append(0.0)
		_crawl.append(_drag_player())
		_breath.append(_audio(BREATH_SND, &"Entity", 1.5, 8.0, true))
		v.add_child(_crawl[i])
		v.add_child(_breath[i])
		_dress(v, i + 1)
		_make_glint(v)
		_part.append(0.0)
		_ways.append(Rise.new())
		_ways[i].active = false
		v.skel.add_child(_ways[i])
	_cue = _audio(CUE_SND, &"Entity", 6.0, 45.0, false)
	add_child(_cue)
	zombie_clips = _add_zombie_clips()
	set_bodies(_bodies)

func _audio(path: String, bus: StringName, unit: float, far: float, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = bus
	p.unit_size = unit
	p.max_distance = far
	p.volume_db = Sfx.BASE_DB
	p.position = Vector3(0, 0.5, 0)
	if ResourceLoader.exists(path):
		var st: AudioStream = load(path)
		if loop and st is AudioStreamOggVorbis:
			st = (st as AudioStreamOggVorbis).duplicate()
			(st as AudioStreamOggVorbis).loop = true
		p.stream = st
	return p

## How worn the four are on the floor being played; the caught scene's figure (client/caught_scene.gd) follows it.
static var worn_now := 0
static var _paint: ShaderMaterial = null

## The floor's level is some way above this node; without one (a test, the caught scene) nothing is worn.
func _step_here() -> int:
	var n := get_parent()
	while n != null and not (n is Level):
		n = n.get_parent()
	return Worn.step_of(n)

## Dresses seat n's figure for how worn it is: its split suit with what is gone cut out, the triangles there left out, new
## parts on the same bones, and a worse screen with the same drawing. 0 puts back what _dress gave it.
static func wear(v: CrewView, n: int, how := worn_now) -> bool:
	var body := v.body_mesh
	var suit: ShaderMaterial = v._mats.get("convict_suit")
	if body == null or suit == null or (how <= 0 and not body.has_meta(Worn.KEPT)):
		return false
	for old: Node in v.skel.find_children(Worn.NODE, "MeshInstance3D", false, false):
		v.skel.remove_child(old)
		old.queue_free()
	if body.has_meta(Worn.KEPT):
		var kept: Array = body.get_meta(Worn.KEPT)
		body.mesh = kept[0]
		suit.set_shader_parameter("tex", kept[1])
		suit.set_shader_parameter("scissor", 0.0)
		body.remove_meta(Worn.KEPT)
		v.set_face(face_for(n))
	var path := WORN_SUIT % [how + 1, n]
	if how <= 0 or not ResourceLoader.exists(WORN_KIT) or not ResourceLoader.exists(path):
		return false
	if _paint == null:
		_paint = Level.prop_material(Color.WHITE, null, true)
	if not Worn.hang(body, WORN_KIT, "worn_%d%d" % [how + 1, n], _paint):
		return false
	var cut: Texture2D = load(path)
	body.set_meta(Worn.KEPT, [body.mesh, suit.get_shader_parameter("tex")])
	body.mesh = Worn.trimmed(body.mesh, cut)
	suit.set_shader_parameter("tex", cut)
	suit.set_shader_parameter("scissor", 0.5)
	v.set_face(FaceImage.damaged(1 if test_break == "face" else n, how))
	return true

## The look for seat n (1 to 4) on the players' own figure.
func _dress(v: CrewView, n: int) -> void:
	v.set_number(n)
	v.set_skin((n - 1) % 4)
	v.set_headwear(&"none")
	var skin: ShaderMaterial = v._mats.get("convict_skin")
	if skin != null:
		skin.set_shader_parameter("albedo", SKIN_TINT)
	var suit: ShaderMaterial = v._mats.get("convict_suit")
	if suit != null:
		var base: Texture2D = suit.get_shader_parameter("tex")
		if v.body_mesh != null and v.body_mesh.has_meta(Worn.KEPT):
			base = v.body_mesh.get_meta(Worn.KEPT)[1]   # its own cloth, not the worn one it has on
			(v.body_mesh.get_meta(Worn.KEPT) as Array)[1] = bloodied_suit(base, n)
		else:
			suit.set_shader_parameter("tex", bloodied_suit(base, n))
	v.set_face(face_for(n))
	var screen: ShaderMaterial = v._mats.get("face_screen")
	if screen != null:
		screen.set_shader_parameter("emit", SCREEN_GLOW)
	var thin := Thin.new()
	for b: String in THIN_BONES:
		var id := v.skel.find_bone(b)
		if id >= 0:
			thin.bones.append(id)
	thin.head = v.skel.find_bone("Head")
	v.skel.add_child(thin)
	wear(v, n)

## The face on seat n's screen: the game's drawing for that seat (assets/station/faces, the same four the
## recovered tape shows), else station_faces.gd's own drawing for the seat; cracked either way.
static func face_for(n: int) -> Texture2D:
	if test_break == "face":
		n = 1
	return FaceImage.damaged(n)

## The suit darkened, stained and soaked from the collar and the hem, a pattern seeded by seat.
static func bloodied_suit(base: Texture2D, n: int) -> Texture2D:
	if not _suits.has(n):
		_soak(base, n)
	return _suits[n]

## SPD3: the four seats' suits (an eighth of a second each, once a process) made ahead, row by row.
static func soak_suits() -> void:
	for n in range(1, SEATS + 1):
		await _soak(load("res://assets/entities/crewmate_convict_suit.png"), n)

static func _soak(base: Texture2D, n: int) -> void:
	if _suits.has(n):
		return
	var img: Image = base.get_image().duplicate() if base != null else Image.create(64, 64, false, Image.FORMAT_RGB8)
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("station-suit-%d" % n)
	var blots: Array[Vector3] = []
	for k in 26:
		blots.append(Vector3(rng.randf() * w, rng.randf() * h, rng.randf_range(0.03, 0.11) * w))
	for y in h:
		if Pace.due(): await Pace.next()
		for x in w:
			var c := img.get_pixel(x, y)
			var g := (c.r + c.g + c.b) / 3.0
			c = c.lerp(Color(g, g, g), 0.35) * 0.72
			var soak := 0.0
			for b in blots:
				var d := Vector2(x - b.x, (y - b.y) * 1.6).length()
				soak = maxf(soak, 1.0 - smoothstep(b.z * 0.55, b.z, d))
			if soak > 0.0:
				c = c.lerp(Color(0.25, 0.03, 0.02), soak * 0.85)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_suits[n] = t

## The downloaded crawl and run for this rig, added to each figure's player as "station/zombie_crawl" and
## "station/zombie_run", only when every track of both resolves on the crew skeleton. False otherwise.
func _add_zombie_clips() -> bool:
	if not zombie_motion or figures.is_empty():
		return false
	if not _zombie_tried:
		_zombie_tried = true
		_zombie_lib = zombie_library(figures[0])
	if _zombie_lib == null:
		return false
	for v in figures:
		v.ap.add_animation_library(&"station", _zombie_lib)
	return true

## The two clips from the game model at `path`, checked against a crew figure's skeleton: null when the file is
## not there or any track would not resolve. Read once per process by the view.
static func zombie_library(probe: CrewView, path := ZOMBIE_MOTION) -> AnimationLibrary:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var src := scene.instantiate()
	var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var ok := sap != null
	var lib := AnimationLibrary.new()
	if ok:
		for name: String in ZOMBIE_CLIPS:
			if not sap.has_animation(name):
				ok = false
				break
			var a: Animation = sap.get_animation(name).duplicate()
			a.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(name, a)
	if ok:
		var ap := probe.ap
		var root := ap.get_node(ap.root_node)
		for name: String in ZOMBIE_CLIPS:
			var a := lib.get_animation(name)
			for tr in a.get_track_count():
				var track := a.track_get_path(tr)
				var node := root.get_node_or_null(NodePath(str(track.get_concatenated_names())))
				if node == null:
					ok = false
					break
				if node is Skeleton3D and track.get_subname_count() > 0 and (node as Skeleton3D).find_bone(str(track.get_subname(0))) < 0:
					ok = false
					break
	src.free()
	return lib if ok else null

## Where the four lie before any block has come (the plan's `bodies` anchors: {at, yaw / facing, seat}).
func set_bodies(bodies: Array) -> void:
	_bodies = bodies
	if figures.is_empty():
		return
	for i in mini(SEATS, bodies.size()):
		var b: Variant = bodies[i]
		var at := Point.v3(b)
		if at == Vector3.INF:
			continue
		# The anchors' yaw, as the block's crew yaw, is the camera's convention (sim/entity.gd yaw_toward).
		var yaw := float((b as Dictionary).get("yaw", 0.0)) if b is Dictionary else 0.0
		if b is Dictionary and (b as Dictionary).has("seat"):
			_set_seat(i, int((b as Dictionary)["seat"]))
		_draw(i, {"at": at, "yaw": yaw, "phase": "still", "clock": 0.0})

func _set_seat(i: int, n: int) -> void:
	if n >= 1 and n <= 4 and seats[i] != n:
		seats[i] = n
		_dress(figures[i], n)
		figures[i].skel.move_child(_ways[i], -1)   # after what draws it thinner: it reaches with the limbs as they are drawn

func set_power(p: int) -> void:
	if p == 1 and power != 1:
		_scrape()
	power = p

func _scrape() -> void:
	if _cue_at >= 0.0 or _cue == null:
		return
	_cue_at = Time.get_ticks_msec() / 1000.0
	var c := Vector3.ZERO
	for v in figures:
		c += v.position
	if not figures.is_empty():
		_cue.position = c / figures.size() + Vector3(0, 0.3, 0)
	if _cue.stream != null and _cue.is_inside_tree():
		_cue.play()

## Whether the scrape has been heard long enough for a moving figure to be drawn moving.
func heard() -> bool:
	return _cue_at >= 0.0 and Time.get_ticks_msec() / 1000.0 - _cue_at >= HEARD_LEAD

# --- the block --------------------------------------------------------------------------------------

## One seat's entry in either shape, as {at, yaw, phase, clock, seat}; {} when there is none.
static func pose_of(e: Variant) -> Dictionary:
	if e is Array and (e as Array).size() >= 3:
		var r: Array = e
		return {"at": Vector3(float(r[0]), float(r[1]), float(r[2])), "yaw": float(r[3]) if r.size() > 3 else 0.0,
			"phase": str(r[5]) if r.size() > 5 else "still", "clock": float(r[6]) if r.size() > 6 else 0.0, "seat": 0}
	if e is Dictionary:
		var d: Dictionary = e
		var at := Point.v3(d)
		if at == Vector3.INF:
			return {}
		return {"at": at, "yaw": float(d.get("yaw", 0.0)), "phase": str(d.get("phase", d.get("state", "still"))),
			"clock": float(d.get("clock", d.get("t", 0.0))), "seat": int(d.get("seat", 0))}
	return {}

## Between two snapshots' entries for one seat at `alpha`: the position and facing interpolated, the newer's
## state and clock (its clock interpolated only within one state, never back across a loop).
static func lerp_pose(a: Dictionary, b: Dictionary, alpha: float) -> Dictionary:
	if a.is_empty() or test_break == "smooth":
		return b
	if b.is_empty():
		return a
	var pa: Vector3 = a["at"]
	var pb: Vector3 = b["at"]
	if pa.distance_to(pb) > 2.0:
		return b
	var out := b.duplicate()
	out["at"] = pa.lerp(pb, alpha)
	out["yaw"] = lerp_angle(float(a["yaw"]), float(b["yaw"]), alpha)
	if str(a["phase"]) == str(b["phase"]):
		# (Over the end of its loop it goes on, it does not stand still for a snapshot.)
		var round_again: float = LOOPS.get(str(b["phase"]), 0.0) if float(b["clock"]) < float(a["clock"]) else 0.0
		if float(b["clock"]) + round_again >= float(a["clock"]):
			out["clock"] = lerpf(float(a["clock"]), float(b["clock"]) + round_again, alpha)
	return out

## How long the host's clock runs in each phase before it begins again (sim/station_floor.gd CRAWL_CLIP, RUN_CLIP).
const LOOPS := {"zombie_crawl": 5.13, "zombie_run": 0.8, "zombie_walk": 0.8}

## The four states from the host's phase names (today's "still", "zombie_crawl", "zombie_run", and plain ones).
static func state_of(phase: String) -> String:
	if test_break == "state":
		return "lying"
	match phase:
		"zombie_crawl", "crawl", "crawling":
			return "crawling"
		"stand", "standing", "rise", "rising", "zombie_stand", "get_up":
			return "standing"
		"zombie_run", "run", "pursue", "pursuing", "chase", "hunt":
			return "pursuing"
		# RX3: a body that has lost everyone walks and looks (the host's "zombie_walk"): told apart from the run.
		"zombie_walk", "search", "searching":
			return "searching"
	return "lying"

func clip_for(state: String) -> String:
	match state:
		"crawling":
			return "station/zombie_crawl" if zombie_clips else "crawl"
		"standing":
			return "get_up"
		"pursuing":
			return "station/zombie_run" if zombie_clips else "run"
		"searching":
			return "walk"
	return "taken"

## Draws the four between two blocks (the older, the newer, how far between: client/net/client.gd's bracket).
func show_blocks(a: Variant, b: Variant, alpha: float) -> void:
	if figures.is_empty():
		return
	var ca: Array = (a as Dictionary).get("crew", []) if a is Dictionary else []
	var cb: Array = (b as Dictionary).get("crew", []) if b is Dictionary else []
	var seat_list: Array = (b as Dictionary).get("seats", []) if b is Dictionary else []
	for i in mini(SEATS, cb.size()):
		var pb := pose_of(cb[i])
		if pb.is_empty():
			continue
		var pa := pose_of(ca[i]) if i < ca.size() else {}
		var p := lerp_pose(pa, pb, alpha)
		if int(p.get("seat", 0)) > 0:
			_set_seat(i, int(p["seat"]))
		elif i < seat_list.size():
			_set_seat(i, int(seat_list[i]))
		_draw(i, p, true)

## AV7V: where this screen's own player lies downed (Vector3.INF: on their feet, or out), and whether a body may be
## drawn at a point (x, z). The one who struck stays right over them by the rules (sim/station_floor.gd `feeding`), less
## than a step from a camera on the floor: on that screen alone he is drawn KEEP metres off it, at the same side of them
## or the nearest open one, so that his legs are never the whole picture. Where he is does not change.
const KEEP := 1.2
const KEEP_PACE := 3.0
var lying_at := Vector3.INF
var spot_free := Callable()
var frame_dt := 0.0   # this frame's, from client/station_view.gd
var _off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

## How far off its place a body at `at` is drawn for a player lying at `lying`.
static func stand_off(at: Vector3, lying: Vector3, free: Callable) -> Vector3:
	var to := Vector2(at.x - lying.x, at.z - lying.z)
	if lying == Vector3.INF or absf(at.y - lying.y) > 1.0 or to.length() >= KEEP:
		return Vector3.ZERO
	var way := to.normalized() if to.length() > 0.02 else Vector2(0, 1)
	for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2]:
		var q := Vector2(lying.x, lying.z) + way.rotated(turn) * KEEP
		if not free.is_valid() or bool(free.call(q)):
			return Vector3(q.x - at.x, 0.0, q.y - at.z)
	return Vector3.ZERO

## AV7V: the emergency lamps still lit in the cut (world), from client/station_view.gd. While one of the four crawls by
## their light, the nearest of them shines as a narrow line on one of its sleeves and that hand, so that the crawl can be
## followed between the glimpses of its face (client/station_glint.gdshader). It lights nothing: the room stays as dark.
const GLINT := 0.42
const GLINT_BONES: Array[String] = ["RightForeArm", "RightHand"]
var em_lamps: Array[Vector3] = []
var _glints: Array[ShaderMaterial] = []

func _make_glint(v: CrewView) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://client/station_glint.gdshader")
	_glints.append(m)
	for mname: String in v._mats:
		if not mname.begins_with("face"):
			(v._mats[mname] as ShaderMaterial).next_pass = m   # from the floor's build, so that it is ready before the cut

func _step_glint(i: int, v: CrewView, state: String) -> void:
	var m := _glints[i]
	var on := state == "crawling" and power == 1 and not em_lamps.is_empty()
	m.set_shader_parameter("strength", GLINT if on else 0.0)
	if not on:
		return
	var ends: Array[Vector3] = []
	var hand := Vector3.ZERO
	var turning := _ways[i].arm if _ways[i].busy() else {}   # while it turns over: where the arm was drawn last
	for b: String in GLINT_BONES:
		var id := v.skel.find_bone(b)
		if id < 0:
			m.set_shader_parameter("strength", 0.0)
			return
		var x := v.skel.global_transform * (turning.get(b, v.skel.get_bone_global_pose(id)) as Transform3D)
		ends.append(x.origin)
		hand = x.basis.y.normalized()   # the rig's bones point along their own +Y
	var near := em_lamps[0]
	for l in em_lamps:
		if l.distance_squared_to(ends[1]) < near.distance_squared_to(ends[1]):
			near = l
	m.set_shader_parameter("elbow", ends[0])
	m.set_shader_parameter("wrist", ends[1])
	m.set_shader_parameter("tips", ends[1] + hand * 0.16)
	m.set_shader_parameter("lamp", near)

## Whether each has been drawn as a block has it: before that it lies where the floor's plan has it, and whoever joins late
## sees it at once as it is, not getting up from there.
var _met: Array[bool] = [false, false, false, false]

func _draw(i: int, p: Dictionary, sent := false) -> void:
	var v := figures[i]
	var at: Vector3 = p["at"]
	var state := state_of(str(p["phase"]))
	var jumped := not _met[i] or _last[i] == Vector3.INF or Vector2(at.x - _last[i].x, at.z - _last[i].z).length() > 2.0
	var shown := sent
	if state != "lying" and not heard():
		_scrape()
		if not heard():
			state = "lying"
			shown = false
			at = _last[i] if _last[i] != Vector3.INF else at
	var d := 0.0
	if _last[i] != Vector3.INF:
		d = Vector2(at.x - _last[i].x, at.z - _last[i].z).length()
		if d > 2.0:
			d = 0.0
	_last[i] = at
	_dist[i] += minf(d, float(FASTEST.get(state, 0.0)) * frame_dt) if frame_dt > 0.0 else d
	if state != states[i]:
		_change(i, states[i], state, jumped, float(p["clock"]))
	states[i] = state
	var clip := clip_for(state)
	var length := v.ap.get_animation(clip).length if v.ap.has_animation(clip) else 1.0
	var t := 0.0
	match state:
		"lying":
			t = maxf(0.0, length - 0.02)
		"standing":
			t = clampf(float(p["clock"]), 0.0, length)
		_:
			if zombie_clips and state != "searching":   # (that clip is not the host's: its clock is shorter)
				t = _follow(i, fposmod(float(p["clock"]), length), length, state, jumped)
			else:
				t = fposmod(_dist[i] / maxf(0.05, CrewView.stride(clip)), length)
	_part[i] = t / length
	v.debug_pose(clip, t)
	# The block lifts a resting body a little (the old pack's lying pose); the crew rig's clips stand on the floor.
	at.y = floorf((at.y + 0.5) / Level.LH) * Level.LH
	var off := stand_off(at, lying_at, spot_free) if state != "lying" and state != "crawling" else Vector3.ZERO
	_off[i] = _off[i].move_toward(off, KEEP_PACE * frame_dt)
	# The host turns a body from one tick to the next: the figure comes round after it, its place stays the host's.
	_yaw[i] = float(p["yaw"]) if jumped or frame_dt <= 0.0 else rotate_toward(_yaw[i], float(p["yaw"]), (TURN_LOW if state in ["lying", "crawling"] or _ways[i].kind == "rise" else TURN_RATE) * frame_dt)
	v.set_body(at + _off[i], _yaw[i])
	v.visible = true
	_ways[i].step(frame_dt)
	_met[i] = _met[i] or shown
	_step_glint(i, v, state)
	_sound(i, state, d, at)

## The host's clock as drawn: after lost messages it comes after the host's a little faster, and does not leap.
var _clock: Array[float] = [-1.0, -1.0, -1.0, -1.0]
const FASTEST := {"crawling": 0.8, "searching": 2.0, "pursuing": 5.0}   # metres a second the clips that go by the way are played at
func _follow(i: int, host: float, length: float, state: String, jumped: bool) -> float:
	if _clock[i] < 0.0 or jumped or frame_dt <= 0.0:
		_clock[i] = host
	var behind := fposmod(host - _clock[i], length)
	if behind < length * 0.8:
		_clock[i] = fposmod(_clock[i] + minf(behind, frame_dt * Rise.HURRY * (RUN_RATE if state == "pursuing" else 1.0)), length)
	return _clock[i]

## The host's clock of a run, per second (sim/station_floor.gd RUN_CLIP_RATE).
const RUN_RATE := 3.4 / 3.03
const TICK := 0.05
## Where in the walk, and in the rig's own run, a body that has just got up sets its second foot down.
const FIRST_STEP := {"searching": 0.17, "pursuing": 0.84}

## It does something else from this frame on: the way there is drawn over the clip (client/crew_rise.gd). A body put
## somewhere else altogether (a late joiner's first sight of it) is simply there.
func _change(i: int, was: String, now: String, jumped: bool, clock: float) -> void:
	var way := _ways[i]
	if jumped:
		way.stop()
		_clock[i] = -1.0
		return
	_clock[i] = -1.0
	var up := not now in ["lying", "crawling"]
	var was_up := not was in ["lying", "crawling"]
	if up and FIRST_STEP.has(now):
		var clip := clip_for(now)
		var from: float = FIRST_STEP[now]
		if was_up:   # the same foot in front as in the run it leaves
			from = fposmod(_part[i] + 0.09, 1.0) * figures[i].ap.get_animation(clip).length
		_dist[i] = from * CrewView.stride(clip)
	if up and not was_up:
		way.begin("rise", Rise.RISE, maxf(0.0, clock / RUN_RATE - TICK) if now == "pursuing" else 0.0)
	elif up:
		way.begin("blend", Rise.FADE if zombie_clips else 0.45)
	elif was == "lying" or now == "lying":
		way.begin("blend", Rise.TURN, 0.0, true)
	else:
		way.begin("blend", Rise.DROP)

func _sound(i: int, state: String, d: float, at: Vector3) -> void:
	var crawl := _crawl[i]
	var breath := _breath[i]
	var crawling := state == "crawling"
	# RX3: a searching body breathes too (it is always heard), but only a pursuing one runs on loud steps.
	var up := state == "standing" or state == "pursuing" or state == "searching"
	if crawl.stream != null and crawl.is_inside_tree():
		if crawling:
			_place_drag(i, at)
		if crawling and not crawl.playing:
			crawl.play()
		elif not crawling and crawl.playing:
			crawl.stop()
	if breath.stream != null and breath.is_inside_tree():
		if up and not breath.playing:
			breath.play()
		elif not up and breath.playing:
			breath.stop()
	if state == "pursuing" and sfx != null:
		_steps[i] += d / STEP_LEN
		if _steps[i] >= 1.0:
			_steps[i] -= floorf(_steps[i])
			var step := _near_step(i, at + Vector3(0, 0.05, 0))
			sfx.call(&"step_at", step["put"], STEP_DB + float(step["more"]))

# --- the last metres of a run, heard ---------------------------------------------------------------------------------

## NEAR1: a running step grows by the engine's fall alone, 3.4 dB from 4.5 m to 3 (the ear is 1.6 m over the floor), and lay
## under the crew's own hard breath up to the catch. So from NEAR_END metres in it is raised, by NEAR_DB at NEAR_FULL metres,
## and by NEAR_LESS less again right beside the ear, where the engine makes it loud and two of them and a lever have to fit
## under the Master limiter. Of several that run the nearest has it whole, the others NEAR_CROWD less. Behind something solid
## the way on foot counts, not the straight line. Only running steps: who searches, crawls or is further off sounds as before.
const STEP_DB := -6.0
const NEAR_END := 6.0
const NEAR_FULL := 3.5   # one lands every metre: so that a full one has landed by 3 m
const NEAR_DB := 10.0
const NEAR_LESS := 5.5
const NEAR_CROWD := 3.0
const NEAR_SIDE := 0.5   # and drawn out to its side (aside), as the engine pans at half strength

## How much louder a running step is, so many metres off (dB).
static func near_db(d: float) -> float:
	return NEAR_DB * (1.0 - smoothstep(NEAR_FULL, NEAR_END, d)) - NEAR_LESS * (1.0 - clampf(d / NEAR_FULL, 0.0, 1.0))

## What a running step of figure i at `at` gets for the ear there is: {more: dB, put: where it sounds from}.
func _near_step(i: int, at: Vector3) -> Dictionary:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return {"more": 0.0, "put": at}
	var ear := cam.global_position
	var d := Vector2(at.x - ear.x, at.z - ear.z).length()
	var first := true
	for k in SEATS:
		if k != i and states[k] == "pursuing" and _last[k] != Vector3.INF:
			var other := Vector2(_last[k].x - ear.x, _last[k].z - ear.z).length()
			first = first and (d < other or (d == other and i < k))
	if d >= NEAR_END or absf(ear.y - at.y) >= Level.LH:
		return {"more": 0.0, "put": at}
	var plan: Variant = get_parent().get("fp") if get_parent() != null else null
	if plan is Way.Floor.FloorPlan:
		var from := Way.heard(plan, ear, at + Vector3(0, 1.0, 0))
		d = maxf(d, Vector2(from.x - ear.x, from.z - ear.z).length())
	var in_close := 1.0 - smoothstep(NEAR_FULL, NEAR_END, d)
	return {"more": near_db(d) if first else maxf(0.0, near_db(d) - NEAR_CROWD), "put": at.lerp(aside(ear, cam.global_basis.x, at, NEAR_SIDE), in_close)}

# --- the crawl, heard -----------------------------------------------------------------------------------------------

## Their crawling, as the ear has it. Up to DRAG_NEAR metres it is as loud as it was (the engine's fall from 2 m, nothing at 14);
## from there it falls more slowly, DRAG_FAR_DB at DRAG_FAR metres, and is gone DRAG_END metres off. The engine pans at half
## strength, 2.7 dB between the ears for one 30 degrees aside: this is panned nearly whole and its place drawn a little out
## to its side (6 dB). Behind something solid it is heard from the first opening on the way to it, further back and duller,
## and never less than WALL_LEAST_DB while it is within DRAG_FAR.
const DRAG_NEAR := 3.0
const DRAG_FAR := 20.0
const DRAG_FAR_DB := -17.0
const DRAG_END := 22.0
const DRAG_PAN := 1.7
const DRAG_SIDE := 0.7
const WALL_DB := -4.0
const WALL_LEAST_DB := -23.0
const WALL_DULL := -16.0
const FAR_DULL := -8.0
## Several at once: each after the loudest stands this much further back (dB), the nearest ones never.
const CROWD_DB := -3.0
const CROWD_FROM := Vector2(3.0, 5.0)
const DRAG_LOOK := 0.2      # seconds between two looks for a wall, each
const DRAG_EASE := 12.0     # dB a second the wall and the crowd come and go
var _drags: Array[Dictionary] = [{}, {}, {}, {}]

func _drag_player() -> AudioStreamPlayer3D:
	var p := _audio(CRAWL_SND, &"Entity", 2.0, 0.0, true)
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # drag_db says how loud
	p.panning_strength = DRAG_PAN
	return p

## How loud one is so many metres off with nothing between (dB, over the file and Sfx.BASE_DB).
static func drag_db(d: float) -> float:
	var old := func(x: float) -> float: return linear_to_db(2.0 / maxf(x, 0.05)) + linear_to_db(maxf(1e-4, 1.0 - x / 14.0))
	if d <= DRAG_NEAR:
		return old.call(d)
	var near: float = old.call(DRAG_NEAR)
	var db := near + (DRAG_FAR_DB - near) * log(d / DRAG_NEAR) / log(DRAG_FAR / DRAG_NEAR)
	return db + linear_to_db(maxf(1e-4, 1.0 - clampf((d - DRAG_FAR) / (DRAG_END - DRAG_FAR), 0.0, 1.0)))

## The same behind a wall: `way` metres of way to it, `straight` metres off.
static func walled_db(way: float, straight: float) -> float:
	var db := maxf(WALL_LEAST_DB, drag_db(way) + WALL_DB)
	return db + linear_to_db(maxf(1e-4, 1.0 - clampf((straight - DRAG_FAR) / (DRAG_END - DRAG_FAR), 0.0, 1.0)))

## Where the player that sounds from `from` is put for an ear at `ear` whose right is `right`: as far off, further to its side.
static func aside(ear: Vector3, right: Vector3, from: Vector3, less := DRAG_SIDE) -> Vector3:
	var to := Vector3(from.x - ear.x, 0.0, from.z - ear.z)
	var far := to.length()
	var r := Vector3(right.x, 0.0, right.z).normalized()
	if far < 0.05 or r == Vector3.ZERO:
		return from
	var side := to.dot(r) / far
	var ahead := (to - r * side * far)
	var wide := signf(side) * pow(absf(side), less)
	var k := smoothstep(0.3, 1.5, far)   # right beside you it is where it is
	wide = lerpf(side, wide, k)
	var on := ahead.normalized() * sqrt(maxf(0.0, 1.0 - wide * wide))
	return Vector3(ear.x, from.y, ear.z) + (r * wide + on) * far

func _place_drag(i: int, at: Vector3) -> void:
	var p := _crawl[i]
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var mouth := at + Vector3(0, 0.5, 0)
	if cam == null:
		p.volume_db = Sfx.BASE_DB + drag_db(DRAG_NEAR)
		return
	hear(i, cam.global_position, cam.global_basis.x, global_transform * mouth, not p.playing or frame_dt <= 0.0)
	var d := _drags[i]
	p.global_position = d["put"]
	p.volume_db = minf(p.max_db, Sfx.BASE_DB + float(d["db"]))
	p.attenuation_filter_db = float(d["dull"])

## What the ear has of figure i's crawl from `mouth`: kept in _drags[i] (db, dull, put: how loud, how dull, from where).
func hear(i: int, ear: Vector3, right: Vector3, mouth: Vector3, at_once: bool) -> void:
	var d := _drags[i]
	var plan: Variant = get_parent().get("fp") if get_parent() != null else null
	d["wait"] = float(d.get("wait", 0.0)) - frame_dt
	if at_once or float(d["wait"]) <= 0.0:
		d["wait"] = DRAG_LOOK
		var from := Way.heard(plan, ear, mouth) if plan is Way.Floor.FloorPlan else mouth
		d["seen"] = from == mouth
		d["round"] = from - ear
	var straight := Vector2(mouth.x - ear.x, mouth.z - ear.z).length()
	var open := bool(d["seen"])
	var to: Vector3 = mouth - ear if open else d["round"]
	var was: Vector3 = to if at_once else d["to"]
	d["to"] = was.lerp(to, 1.0 if at_once else minf(1.0, frame_dt * 10.0))
	var clear := drag_db(straight)
	var level := clear if open else walled_db(Vector2(to.x, to.z).length(), straight)
	# Its place among those that crawl now, loudest first.
	d["clear"] = level
	var before := 0
	for k in SEATS:
		if k != i and _crawl[k].playing and (float(_drags[k].get("clear", -INF)) > level or (float(_drags[k].get("clear", -INF)) == level and k < i)):
			before += 1
	var less := level - clear + CROWD_DB * before * smoothstep(CROWD_FROM.x, CROWD_FROM.y, straight)
	d["less"] = less if at_once else move_toward(float(d["less"]), less, DRAG_EASE * frame_dt)
	d["db"] = clear + float(d["less"])
	d["dull"] = lerpf(-24.0, FAR_DULL if open else WALL_DULL, smoothstep(DRAG_NEAR, 8.0, straight))
	d["put"] = aside(ear, right, ear + (d["to"] as Vector3))

## What a test reads of seat index i: the state drawn, the clip, the seat on the patch, the face on the screen.
func describe(i: int) -> Dictionary:
	if i < 0 or i >= figures.size():
		return {}
	var v := figures[i]
	var patch: ShaderMaterial = v._mats.get("number_patch")
	var screen: ShaderMaterial = v._mats.get("face_screen")
	return {"state": states[i], "clip": v.clip, "seat": seats[i], "visible": v.visible, "at": v.position,
		"faceHash": v.face_hash(), "numberHash": CrewView.texture_hash(patch.get_shader_parameter("tex") as Texture2D) if patch != null else "",
		"glow": float(screen.get_shader_parameter("emit")) if screen != null else 0.0,
		"crawlSound": _crawl[i].playing, "breath": _breath[i].playing}

## The wasted frame: limbs and trunk drawn thinner across, after the clip and the crew rig's own modifiers.
class Thin extends SkeletonModifier3D:
	var bones := PackedInt32Array()
	var head := -1
	var k := THIN

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		for b in bones:
			sk.set_bone_pose_scale(b, sk.get_bone_pose_scale(b) * Vector3(k, 1.0, k))
		if head >= 0:
			sk.set_bone_pose_scale(head, sk.get_bone_pose_scale(head) * Vector3(1.0 / k, 1.0, 1.0 / k))
