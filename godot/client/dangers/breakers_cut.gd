# PZ2: a block of the Annex with its lights cut (client/dangers/breakers_view.gd says which and when). One hard cut, exact
# to the block's walls and its storey, and no new material, mesh or light:
#   - the surfaces: the Annex's own shaders have the dark in them as four boxes (annex_shade.gdshader,
#     annex_glow.gdshader and annex_flat.gdshader, #ifdef BREAKERS). That part is compiled in only for a floor with a panel: watch() swaps the
#     shader of the level's own materials for the variant as the panel's view is made, behind the closed doors, before
#     the floor's warm-up (client/warm_up.gd), so the first pull compiles nothing. Every other floor has the shaders it had.
#   - the block's own lamps: their strength in the level's table is 0 while it is dark (as failing_lights does to its
#     neighbours), so the floor's light count only goes down.
#   - the corridors' lamps shine through walls (none casts a shadow): the shader leaves them out inside the block. It
#     knows a ceiling lamp by its specular (MARK), which the Annex's own surfaces do not use.
#   - the green running-man signs over that block's doors, which are drawn only in the lift's blackout: shown, and the
#     shader leaves out all others. In the blackout itself the level has them back, all lit.
# In the lift's blink or blackout everything else dims as ever and the block stays as dark as it was: the darker wins.
extends RefCounted

const Level = preload("res://client/level.gd")

const SHADE := "res://client/annex_shade.gdshader"
const GLOW := "res://client/annex_glow.gdshader"
const FLAT := "res://client/annex_flat.gdshader"
## The ceiling lamps' light_specular on a floor with a panel (0.5 as made): the shader sees twice that.
const MARK := 0.4375
const MOST := 4
## The near light comes on across the doorway (metres either side of the wall line; nobody in the corridor stands nearer
## the wall than the first).
const NEAR_OUT := 0.25
const NEAR_IN := 0.5

var lv: Level = null
var storey := 0
var size := 12.0
## The dark blocks now: each its low corner, metres.
var dark: Array[Vector2] = []
var _mats: Array[ShaderMaterial] = []
var _exit: ShaderMaterial = null
var _seen := 0
## The block's lamps while they are out: index into the level's main_lights -> their own strength.
var _out := {}
var _signs := false

static var _variants := {}

## The shader with its dark compiled in.
static func variant(path: String) -> Shader:
	if not _variants.has(path):
		var sh := Shader.new()
		sh.code = (load(path) as Shader).code.replace("shader_type spatial;", "shader_type spatial;\n#define BREAKERS")
		_variants[path] = sh
	return _variants[path]

func _init(level: Variant, storey_: int, size_: float) -> void:
	storey = storey_
	size = size_
	if not level is Level or not (level as Level).has_meta(&"annex"):
		return
	lv = level
	for l in lv.main_lights:
		l.light_specular = MARK
	_exit = (lv.get_meta(&"annex") as RefCounted).get("mat_exit")
	if _exit != null:
		_exit.shader = variant(GLOW)
	watch()
	_tell()

## Takes over the level's materials, and any made since (an opened drawer's, the resident's).
func watch() -> void:
	if lv == null or lv.panels.size() == _seen:
		return
	for i in range(_seen, lv.panels.size()):
		var m := (lv.panels[i] as Dictionary)["mat"] as ShaderMaterial
		if m == null or m.shader == null or not m.shader.resource_path in [SHADE, GLOW, FLAT]:
			continue
		m.shader = variant(m.shader.resource_path)
		_mats.append(m)
		_boxes(m)
	_seen = lv.panels.size()

func _boxes(m: ShaderMaterial) -> void:
	var rows := PackedVector4Array()
	for i in MOST:
		rows.append(Vector4(dark[i].x, dark[i].y, dark[i].x + size, dark[i].y + size) if i < dark.size() else Vector4.ZERO)
	m.set_shader_parameter("cut_box", rows)
	m.set_shader_parameter("cut_y", Vector2(storey * Level.LH, (storey + 1) * Level.LH))

func _tell() -> void:
	for m in _mats:
		_boxes(m)
	if _exit != null:
		_boxes(_exit)

## The dark blocks from now on (low corners).
func show(blocks: Array[Vector2]) -> void:
	watch()
	if blocks != dark:
		dark = blocks.duplicate()
		_tell()
		_lamps()
	_show_signs()

func has(at: Vector3) -> bool:
	if floori(at.y / Level.LH) != storey:
		return false
	for b in dark:
		if at.x >= b.x and at.x <= b.x + size and at.z >= b.y and at.z <= b.y + size:
			return true
	return false

## How deep in a dark block `at` is: 0 from NEAR_OUT outside its wall line, 1 from NEAR_IN inside it.
func near(at: Vector3) -> float:
	var most := 0.0
	if floori(at.y / Level.LH) != storey:
		return most
	for b in dark:
		var deep := minf(minf(at.x - b.x, b.x + size - at.x), minf(at.z - b.y, b.y + size - at.z))
		most = maxf(most, clampf((deep + NEAR_OUT) / (NEAR_OUT + NEAR_IN), 0.0, 1.0))
	return most

func _lamps() -> void:
	if lv == null:
		return
	for i in lv.main_lights.size():
		var gone := has(lv.main_lights[i].position)
		if gone and not _out.has(i):
			_out[i] = lv._base_energy[i]
			lv._base_energy[i] = 0.0
			lv.main_lights[i].light_energy = 0.0
		elif not gone and _out.has(i):
			lv._base_energy[i] = _out[i]
			lv.main_lights[i].light_energy = float(_out[i]) * lv._level
			_out.erase(i)

func _show_signs() -> void:
	if lv == null or _exit == null:
		return
	var emergency := lv._emergency > 0.001
	var want := not dark.is_empty() and not emergency
	if want:
		_exit.set_shader_parameter("only", 1.0)
		_exit.set_shader_parameter("energy", 1.0)
		for n in lv.emergency_nodes:
			n.visible = true
	elif _signs:
		_exit.set_shader_parameter("only", 0.0)
		_exit.set_shader_parameter("energy", lv._emergency)
		for n in lv.emergency_nodes:
			n.visible = emergency
	_signs = want
