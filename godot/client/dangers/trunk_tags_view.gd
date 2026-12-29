# The ring test on screen (RT1; the rules are sim/dangers/trunk_tags.gd). A view for each tagged trunk; the first also stands the
# old crew's paint, the bands and the arrow boards (sim/blazes.gd), all over the wood.
#
# Everything drawn is the host's: the needle goes by the record's state, since and swing, so every screen sees the same swing, and
# whoever comes late finds the drag pointer where it stopped. Nothing here knows which trunk is hollow before its needle has swung.
#
# WHAT IT SAYS WITHOUT WORDS. The dial has two parts: a thin plain line with a full round dot over it, and a broad striped field with an
# empty ring over it. A sound trunk throws the needle a little way and it falls back; the hollow one throws it far into the stripes.
# The red pointer the needle pushes before it stays where it got to. The return is one firm note, soon over, or a low knock that comes
# back twice over a note that wavers (assets_src/sfx/dangers/ring_test.py). While the one who hears the wood can be heard, the return
# stands back for him (_he_sounds): it can be told by ear while he is away, and by the pointer always.
#
# The models are assets_src/blender/ring_test's (assets/props/ring_test). The dial is drawn here and gives a little light of its own:
# it is read from REACH off with the lamp out. Sounds: made of recordings the game already has.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/trunk_tags.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Level = preload("res://client/level.gd")
const Batch = preload("res://client/model_batch.gd")
const Wood = preload("res://client/arboretum_view.gd")

const DIR := "res://assets/props/ring_test/"
const STRIKE := "HOLD F  STRIKE"
const HANG := "HOLD F  HANG THE TAG"
## An answer comes and does not go again. No advice to stand there: he may be on his way.
const WAIT := "THE NEEDLE WILL HOLD"

const SND_IRON := preload("res://assets/sfx/dangers/grabber/clang.wav")
const SND_KNOCK := preload("res://assets/sfx/ward/flex_pop.ogg")
const SND_FULL := preload("res://assets/sfx/dangers/ring_test/full.ogg")
const SND_LOW := preload("res://assets/sfx/dangers/ring_test/low.ogg")
const SND_RATTLE := preload("res://assets/sfx/dangers/playthings/playthings_clatter.ogg")
const SND_HOLD := preload("res://assets/sfx/annex/staple_1.ogg")
## [unit size, how far heard (m)]: a strike, as he hears it, across the wood; its return, for whoever is near; the tag.
const FAR := [14.0, 100.0]
## Close by it is as loud as the voice, not over it.
const STRIKE_TOP := -6.0
const NEAR := [6.0, 26.0]
## Close by the return is as loud as its recording, no louder.
const NEAR_TOP := 0.0
## By how much the return stands back while he is heard (dB), how fast it goes and comes again (dB a second), and how long after a clink
## of his he still is.
const HUSH_DB := -12.0
const HUSH_DOWN := 400.0
const HUSH_UP := 24.0
const HIS_TELLS := 1.0
const TAG := [3.0, 16.0]

## The gauge's pivot and the dial's face, the plate, the two hooks (assets_src/blender/ring_test).
const PIVOT := Vector3(0.0, 1.262, 0.180)
const PLATE := Vector3(0.0, 1.655, 0.158)
const HAMMER_AT := Vector3(0.062, 1.146, 0.190)
const TAG_AT := Vector3(-0.062, 1.146, 0.190)
## The dial's picture, metres, its foot FOOT under the pivot; how far the needle goes either way.
const DIAL := Vector2(0.316, 0.190)
const FOOT := 0.030
const DIAL_PX := 640.0
const TURN := deg_to_rad(76.0)
## The needle is thrown in OUT seconds and falls back in BACK.
const OUT := 0.28
const BACK := 1.6
const FALLS := 0.42
const LIES := 3.0
const FACE := Color("#ddd2ac")
const INK := Color("#1c1812")

## How bright the dial is by itself, and how much the paint, the plate and the leaves give back unlit.
const DIAL_BRIGHT := 0.50
const PAINT_EMIT := 0.07
const COPPER_EMIT := 0.05

## The arrows stand over the plank and the bands, on the side one comes from, leaning the way they point.
const ARROW_Y := 1.84
const LEAN := deg_to_rad(38.0)
const BACK_SCALE := 0.72
const BANDS_Y := 1.62
const BANDS_APART := 0.145

var needle: MeshInstance3D = null
var pointer: MeshInstance3D = null
var hammer: MeshInstance3D = null
var tag: MeshInstance3D = null
## Tests: where the needle and the drag pointer stand, in 100 of the scale; every mark drawn.
var needle_at := 0.0
var pointer_at := 0.0
var marks: Array[Dictionary] = []
var paint: Node3D = null
var _struck_at := -100.0
var _fell_at := -100.0
var _hand_on := -1.0
var _return: AudioStreamPlayer3D = null
var _hush := 0.0
static var _dial: ImageTexture = null

func build(rec: Dictionary, ctx: Dictionary) -> void:
	add_child(_piece("station", COPPER_EMIT))
	add_child(_piece("leaves", COPPER_EMIT * 1.6))
	var number := _piece("digit_%d" % int((rec["n"] as Array)[Rules.NUMBER]))
	number.position = PLATE
	number.scale = Vector3.ONE * 1.25
	add_child(number)
	var dial := MeshInstance3D.new()
	dial.name = "Dial"
	var q := QuadMesh.new()
	q.size = DIAL
	dial.mesh = q
	dial.position = Vector3(0, PIVOT.y - FOOT + DIAL.y * 0.5, PIVOT.z - 0.003)
	dial.material_override = _own_light(dial_picture(), DIAL_BRIGHT)
	dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dial)
	pointer = _piece("pointer", 0.35)
	pointer.position = PIVOT + Vector3(0, 0, 0.001)
	pointer.scale = Vector3(1.4, 1.0, 1.0)
	add_child(pointer)
	needle = _piece("needle", 0.0)
	needle.position = PIVOT + Vector3(0, 0, 0.005)
	add_child(needle)
	hammer = _piece("hammer", COPPER_EMIT)
	hammer.position = HAMMER_AT
	add_child(hammer)
	tag = _piece("tag", PAINT_EMIT)
	tag.position = TAG_AT
	add_child(tag)
	if int((rec["n"] as Array)[Rules.NUMBER]) == 1 and ctx.get("plan") is Floor.FloorPlan and base != null:
		_lay(ctx["plan"], (base.get("block") as Dictionary).get("r", []))
	frame(rec, float(base.get("ht")) if base != null else float(rec["since"]), 0.0)

## For a scripted playthrough: every mark, [x, z, its long finger's tag, its short one's, whether it is on a tagged trunk].
func told() -> Dictionary:
	return {"marks": marks.map(func(m: Dictionary) -> Array: return [m["x"], m["z"], m["ahead"], m["behind"], m["tag"]])} if not marks.is_empty() else {}

func _piece(what: String, emit := 0.0) -> MeshInstance3D:
	var made: Array = Batch.model(DIR + what + ".glb")
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	mi.mesh = made[0]
	mi.material_override = Level.prop_material(Color.WHITE, made[1], false, 0.0, emit)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _own_light(tex: Texture2D, bright: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.albedo_color = Color(bright, bright, bright)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

# --- the dial ------------------------------------------------------------------------------------------------------

## Which way the needle points at `swing` (in 100 of the scale), from straight up, to the left first.
static func turn_of(swing: float) -> float:
	return TURN - 2.0 * TURN * swing / 100.0

## The dial: half round; the plain part a thin line, the marked part a broad striped field; over the one a full dot, over the other an empty ring.
static func dial_picture() -> ImageTexture:
	if _dial != null:
		return _dial
	var w := int(DIAL.x * DIAL_PX)
	var h := int(DIAL.y * DIAL_PX)
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	var mark := turn_of(Rules.MARKED)
	var dot := Vector2.UP.rotated(-turn_of(Rules.MARKED * 0.5)) * 0.070
	var ring := Vector2.UP.rotated(-turn_of((Rules.MARKED + 100.0) * 0.5)) * 0.062
	for y in h:
		for x in w:
			var p := Vector2((x + 0.5) / DIAL_PX - DIAL.x * 0.5, (y + 0.5) / DIAL_PX - (DIAL.y - FOOT))
			var r := p.length()
			if r > 0.158 and p.y < 0.0:
				img.set_pixel(x, y, Color(FACE, 0.0))
				continue
			var c := FACE
			var a := atan2(-p.x, -p.y)   # from straight up, to the left first
			if absf(a) <= TURN + 0.02 and p.y < 0.01:
				if a > mark:
					if r > 0.128 and r < 0.134:
						c = INK
				elif r > 0.100 and r < 0.150:
					# Black, so that the red pointer is seen over it.
					c = INK if r < 0.105 or r > 0.145 or a > mark - 0.03 or a < -TURN + 0.01 or fposmod((a * 0.125 + r) * 1.0, 0.022) < 0.012 else FACE
				# A stroke at each tenth.
				var step := fposmod((TURN - a) / (2.0 * TURN) * 10.0 + 0.5, 1.0) - 0.5
				if a > mark + 0.02 and absf(step) * 2.0 * TURN / 10.0 * r < 0.0016 and r > 0.114 and r < 0.146:
					c = INK
			if p.distance_to(dot) < 0.0135:
				c = INK
			var to_ring := p.distance_to(ring)
			if to_ring < 0.0190 and to_ring > 0.0120:
				c = INK
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_dial = ImageTexture.create_from_image(img)
	return _dial

## Where the needle stands `t` seconds after it was thrown to `swing`: out at once, back with a shiver.
static func thrown(swing: float, t: float) -> float:
	if t < 0.0 or t > OUT + BACK:
		return 0.0
	if t < OUT:
		return swing * sin(t / OUT * PI * 0.5)
	var u := (t - OUT) / BACK
	return swing * (1.0 - u) * (1.0 - u) * (0.86 + 0.14 * cos(u * 21.0))

# --- the old crew's paint ----------------------------------------------------------------------------------------

## How thick a mark's bearer is drawn where the bands go (client/arboretum_view.gd _tree, _lamp).
static func girth_of(p: Furniture.Piece) -> float:
	if p.kind == &"lamp":
		return 0.052
	return (0.24 if p.kind == &"dead_tree" else 0.15) * (0.70 + 0.16 * Wood._hash01(p.x, p.y, 6))

func _lay(plan: Floor.FloorPlan, records: Array) -> void:
	marks = Rules.marks(plan, records)
	if marks.is_empty():
		return
	paint = Node3D.new()
	paint.name = "Paint"
	paint.top_level = true
	add_child(paint)
	paint.global_transform = Transform3D.IDENTITY
	var thick := {}
	for p in Furniture.pieces_for(plan):
		if p.kind in [&"trunk", &"dead_tree", &"lamp"]:
			thick[Vector2i(p.x, p.y)] = girth_of(p)
	var bands: Array[Transform3D] = []
	var arrows: Array[Transform3D] = []
	var digits := {1: [] as Array[Transform3D], 2: [] as Array[Transform3D], 3: [] as Array[Transform3D]}
	for m in marks:
		var at := Vector3(float(m["x"]), 0.0, float(m["z"]))
		var girth: float = thick.get(Vector2i(roundi(at.x * 100.0), roundi(at.z * 100.0)), 0.12)
		if not bool(m["tag"]):
			for k in int(m["ahead"]):
				var wide := (girth + 0.006) / 0.125
				bands.append(Transform3D(Basis(Vector3.UP, at.x * 7.0 + k * 2.1).scaled(Vector3(wide, 1.0, wide)), at + Vector3.UP * (BANDS_Y - BANDS_APART * k)))
		for row: Array in [[m["ahead"], m["to"], 1.0], [m["behind"], m["back"], BACK_SCALE]]:
			if int(row[0]) == 0:
				continue
			var xf := arrow_at(at, row[1], girth, float(row[2]))
			arrows.append(xf)
			(digits[int(row[0])] as Array).append(xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.62), Vector3(0.0, 0.092, 0.0066)))
	_many("band", bands, PAINT_EMIT)
	_many("arrow", arrows, PAINT_EMIT)
	for n: int in digits:
		_many("digit_%d" % n, digits[n], 0.0)

## An arrow board on the trunk at `at`: on the side one comes from, its face to whoever comes, leaning the way it points (`to`).
static func arrow_at(at: Vector3, to: Vector2, girth: float, big: float) -> Transform3D:
	var ahead := Vector3(to.x, 0, to.y)
	var up := Vector3.UP * cos(LEAN) + ahead * sin(LEAN)
	var face := -ahead * cos(LEAN) + Vector3.UP * sin(LEAN)
	return Transform3D(Basis(up.cross(face), up, face).scaled_local(Vector3.ONE * big), at + Vector3.UP * ARROW_Y - ahead * (girth + 0.012 + 0.302 * big * sin(LEAN)))

func _many(what: String, places: Array[Transform3D], emit: float) -> void:
	if places.is_empty():
		return
	var made: Array = Batch.model(DIR + what + ".glb")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = made[0]
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = what.capitalize().replace(" ", "") + "s"
	mi.multimesh = mm
	mi.material_override = Level.prop_material(Color.WHITE, made[1], false, 0.0, emit)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.add_child(mi)

# --- as it goes ----------------------------------------------------------------------------------------------------

func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) != "dangerCue":
		return
	var at := global_transform * (PIVOT + Vector3(0, 0, 0.1)) if is_inside_tree() else Vector3(float(e["x"]), 1.3, float(e["z"]))
	match str(e["cue"]):
		"strike":
			_struck_at = ht
			_far(SND_IRON, at, FAR, 0.80, STRIKE_TOP)
			_far(SND_KNOCK, at, FAR, 0.72, STRIKE_TOP)
		"full":
			_answer(SND_FULL, at)
		"low":
			_answer(SND_LOW, at)
		"fall":
			_fell_at = ht
			_far(SND_RATTLE, at, TAG, 1.0)
		"hung":
			_far(SND_HOLD, at, TAG, 0.8)

func _far(stream: AudioStream, at: Vector3, reach: Array, pitch: float, top := 3.0) -> AudioStreamPlayer3D:
	var p := play_cue(stream, at, &"effect")
	p.unit_size = reach[0]
	p.max_db = top
	p.max_distance = reach[1]
	p.pitch_scale = pitch
	return p

## The return, already back if he is heard as it begins.
func _answer(stream: AudioStream, at: Vector3) -> void:
	_return = _far(stream, at, NEAR, 1.0, NEAR_TOP)
	_hush = 0.0
	_stand_back(HUSH_DB if _he_sounds() else 0.0)

func _stand_back(to: float) -> void:
	_return.volume_db += to - _hush
	_return.max_db += to - _hush
	_hush = to

## Whether the Groundskeeper can be heard here: on a charge, clinking on his way, or at the end of one with his shears.
func _he_sounds() -> bool:
	var level: Variant = (base.get("_ctx") as Dictionary).get("level") if base != null else null
	if not is_instance_valid(level) or not (level as Object).has_meta(&"arboretum"):
		return false
	var him: Variant = (level as Object).get_meta(&"arboretum").get(&"keeper")
	if not is_instance_valid(him):
		return false
	return him.charge or him.ringing < HIS_TELLS or (str(him.drawn.get("anim", "")) in ["lean", "catch"] and _wall_ear().distance_to(him.global_position) < him.CLINK_NEAR)

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	if is_instance_valid(_return) and not _return.is_queued_for_deletion():
		_stand_back(maxf(HUSH_DB, _hush - HUSH_DOWN * delta) if _he_sounds() else minf(0.0, _hush + HUSH_UP * delta))
	var state := str(rec["state"])
	var swing := float((rec["n"] as Array)[Rules.SWING])
	var t := ht - float(rec["since"])
	match state:
		"struck":
			# It shivers while the blow goes through the wood: the same at every trunk.
			needle_at = 1.6 + 1.6 * sin(ht * 23.0)
			pointer_at = 4.0
		"read":
			needle_at = thrown(swing, t)
			pointer_at = maxf(4.0, swing * sin(clampf(t / OUT, 0.0, 1.0) * PI * 0.5))
		"hung":
			needle_at = 0.0
			pointer_at = swing
		_:
			needle_at = 0.0
			pointer_at = 0.0
	needle.rotation.z = turn_of(needle_at)
	pointer.rotation.z = turn_of(pointer_at)
	# The hammer: drawn back by the hand that holds it (on its own screen), and swinging out after the blow.
	var since := ht - _struck_at
	if _hand_on >= 0.0 and state == "quiet":
		hammer.rotation.x = -1.25 * smoothstep(0.0, 1.0, clampf((ht - _hand_on) / Rules.STRIKE, 0.0, 1.0))
	elif since >= 0.0 and since < 5.0:
		hammer.rotation.x = -0.55 * absf(sin(since * 4.6)) * exp(-since * 1.1)
	else:
		hammer.rotation.x = 0.0
	var fell := ht - _fell_at
	tag.visible = state == "hung" or (fell >= 0.0 and fell < LIES)
	if state == "hung":
		tag.position = TAG_AT
		tag.rotation = Vector3(0, 0, 0.30 * sin(t * 5.0) * exp(-t * 1.3) if t < 6.0 else 0.0)
	elif tag.visible:
		var u := clampf(fell / FALLS, 0.0, 1.0)
		tag.position = TAG_AT + Vector3(-0.05 * u, (0.03 - TAG_AT.y) * u * u, 0.16 * u)
		tag.rotation = Vector3(-PI * 0.5 * u, 0.0, 1.9 * u)

# --- the aim -------------------------------------------------------------------------------------------------------

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var got := _press(rec, look)
	if got.is_empty():
		_hand_on = -1.0
	return got

func _press(rec: Dictionary, look: Dictionary) -> Array:
	if look.is_empty() or int(look["level"]) != int(rec["level"]):
		return []
	var state := str(rec["state"])
	var done := Rules.done_of(Rules.parts_of((base.get("block") as Dictionary).get("r", [])))
	if done or not (Rules.offered(rec, done) or state == "struck") or not Rules.looked_at(rec, look["at"], float(look["yaw"]), float(look["pitch"])) \
			or walled_off(Rules.point_of(rec, Rules.GAUGE), look["at"], false):
		return []
	return [{"quiet": STRIKE, "struck": WAIT}.get(state, HANG), Rules.thing_of(rec)]

func bar_from_press() -> bool:
	return true

## The needle is there to be read first.
func press_waits() -> bool:
	return false

func press_fill_of(rec: Dictionary, holding: bool) -> float:
	var state := str(rec["state"])
	if not holding or state == "struck":
		_hand_on = -1.0
		return 0.0 if state != "struck" else -1.0
	var ht := float(base.get("ht"))
	if _hand_on < 0.0:
		_hand_on = ht
	return clampf((ht - _hand_on) / (host_number(Rules.S_STRIKE, Rules.STRIKE) if state == "quiet" else host_number(Rules.S_HANG, Rules.HANG)), 0.0, 1.0)

## While the needle swings nothing is said over it to whoever stands there.
func warns(rec: Dictionary, feet: Vector3) -> bool:
	return str(rec["state"]) == "read" and base != null and float(base.get("ht")) - float(rec["since"]) < OUT + BACK \
		and Vector2(feet.x - float(rec["x"]), feet.z - float(rec["z"])).length() < Rules.REACH + 1.0
