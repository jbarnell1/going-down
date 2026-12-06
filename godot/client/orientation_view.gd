extends Node3D

const Orientation = preload("res://sim/orientation.gd")
const FaceCodec = preload("res://face/face_codec.gd")
const CrewView = preload("res://client/crew_view.gd")

const BLUE := Color("#233b6a")
const YELLOW := Color("#f0c84b")
const BOARD := Color("#b48957")
const STEEL := Color("#393c38")
const STANDEE_CLICK = preload("res://assets/sfx/annex/staple_soft.ogg")
const POP_LEAD := 0.16
const POP_TIME := 0.29
const FALL_BEGINS := 0.76
const FALL_TIME := 0.36

var _face: MeshInstance3D
var _face_code := " "
var _honk: AudioStreamPlayer3D

static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	node.mesh = shape
	var ink := StandardMaterial3D.new()
	ink.albedo_color = color
	node.material_override = ink
	node.position = at
	parent.add_child(node)
	return node

## T12: each sign is a drawn picture plus at most SIGN_WORDS words (the 2 Dec text cuts). The picture carries the
## lesson: the real keys as keycaps, the mouse button to press, and the thing itself (lamp, flare, instrument, lift).
const SIGN_WORDS := 3
const INK := Color("#1b1d22")
const CAP := Color("#e9e4d6")
const RED := Color("#c8402e")
const WHITE := Color("#f2efe6")
## Wall signs hang with their lower edge above a popped standee's head, so neither hides the other.
const WALL_SIGN_Y := 2.14
const WALL_SIGN := Vector2(1.6, 0.95)
## A wall sign's picture is drawn this much larger than the overhead one's, to read from across the corridor.
const WALL_PICTURE := 1.45
## What each sign teaches, its words, and where it hangs (wall: -1 left, 1 right, 0 overhead; z back from the
## landing edge in metres).
const SIGNS := [
	{"teaches": &"move", "words": "FOLLOW THE TAPE", "wall": 0, "back": 1.6},
	{"teaches": &"bank", "words": "BANK THE READING", "wall": 1, "back": 0.9},
	{"teaches": &"lamp", "words": "LAMP", "wall": -1, "back": 3.6},
	{"teaches": &"instrument", "words": "TAKE A READING", "wall": 1, "back": 3.2},
	{"teaches": &"needle", "words": "WATCH THE NEEDLE", "wall": -1, "back": 6.4},
	{"teaches": &"flare", "words": "THROW A FLARE", "wall": 1, "back": 7.4},
]
static var _inks := {}

static func _ink(color: Color) -> StandardMaterial3D:
	if not _inks.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_inks[color] = m
	return _inks[color]

## A flat piece of a sign's picture: a box `size` at `at` on the board's face, unlit so it reads in the dark.
static func _flat(parent: Node3D, at: Vector3, size: Vector3, color: Color, roll := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	node.mesh = shape
	node.material_override = _ink(color)
	node.position = at
	node.rotation.z = roll
	parent.add_child(node)
	return node

static func _word(parent: Node3D, at: Vector3, text: String, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.005
	label.modulate = color
	label.outline_size = 0
	label.position = at
	parent.add_child(label)
	return label

## A keyboard key with its letter, as the player's keyboard has it.
static func _keycap(parent: Node3D, at: Vector2, letter: String) -> void:
	_flat(parent, Vector3(at.x, at.y - 0.012, 0.024), Vector3(0.17, 0.17, 0.012), INK)
	_flat(parent, Vector3(at.x, at.y, 0.031), Vector3(0.15, 0.15, 0.014), CAP)
	_word(parent, Vector3(at.x, at.y, 0.040), letter, 30, INK).set_meta(&"keycap", letter)

## A mouse with one button lit (`button`: -1 left, 1 right, 0 none).
static func _mouse(parent: Node3D, at: Vector2, button: int) -> void:
	_flat(parent, Vector3(at.x, at.y - 0.05, 0.026), Vector3(0.15, 0.17, 0.014), CAP)
	for side: int in [-1, 1]:
		_flat(parent, Vector3(at.x + side * 0.038, at.y + 0.07, 0.028), Vector3(0.068, 0.085, 0.016), YELLOW if side == button else CAP)
	_flat(parent, Vector3(at.x, at.y + 0.07, 0.034), Vector3(0.008, 0.085, 0.006), INK)
	if button != 0:
		parent.set_meta(&"mouse", button)

## A chevron pointing down the corridor (up the board).
static func _arrow(parent: Node3D, at: Vector2) -> void:
	_flat(parent, Vector3(at.x, at.y - 0.06, 0.028), Vector3(0.07, 0.2, 0.012), YELLOW)
	for side: float in [-1.0, 1.0]:
		_flat(parent, Vector3(at.x + side * 0.055, at.y + 0.06, 0.03), Vector3(0.06, 0.17, 0.012), YELLOW, side * 0.72)

static func _picture(panel: Node3D, teaches: StringName) -> void:
	match teaches:
		&"move":
			_keycap(panel, Vector2(-0.78, 0.12), "W")
			for i in 3:
				_keycap(panel, Vector2(-0.96 + i * 0.18, -0.06), ["A", "S", "D"][i])
			_mouse(panel, Vector2(-0.36, 0.02), 0)
			_arrow(panel, Vector2(0.86, 0.02))
		&"lamp":
			# A hand lamp throwing a yellow beam, and its key.
			_flat(panel, Vector3(-0.22, 0.14, 0.03), Vector3(0.2, 0.13, 0.014), CAP)
			_flat(panel, Vector3(-0.30, 0.06, 0.03), Vector3(0.05, 0.12, 0.014), CAP)
			for i in 3:
				_flat(panel, Vector3(0.02, 0.14 + (i - 1) * 0.06, 0.028), Vector3(0.26, 0.035, 0.01), YELLOW, (i - 1) * 0.28)
			_keycap(panel, Vector2(0.34, 0.10), "L")
		&"instrument":
			# The dial with its needle, the key that takes it out and the button that records.
			_flat(panel, Vector3(-0.34, 0.11, 0.026), Vector3(0.27, 0.22, 0.014), WHITE)
			_flat(panel, Vector3(-0.34, 0.05, 0.034), Vector3(0.028, 0.17, 0.008), RED, -0.6)
			_keycap(panel, Vector2(0.02, 0.10), "E")
			_mouse(panel, Vector2(0.30, 0.10), 1)
		&"needle":
			# An eye over the dial: keep the needle in view.
			_flat(panel, Vector3(-0.2, 0.12, 0.026), Vector3(0.3, 0.13, 0.012), WHITE)
			_flat(panel, Vector3(-0.2, 0.12, 0.034), Vector3(0.08, 0.08, 0.01), INK)
			_flat(panel, Vector3(0.22, 0.11, 0.026), Vector3(0.24, 0.2, 0.014), WHITE)
			_flat(panel, Vector3(0.22, 0.06, 0.034), Vector3(0.028, 0.16, 0.008), RED, 0.5)
		&"flare":
			# A red stick with a burst at its tip, the slot key and the button that throws it.
			_flat(panel, Vector3(-0.32, 0.07, 0.028), Vector3(0.05, 0.22, 0.014), RED, -0.5)
			for i in 6:
				_flat(panel, Vector3(-0.25, 0.19, 0.03), Vector3(0.03, 0.18, 0.01), YELLOW, i * PI / 6.0)
			_keycap(panel, Vector2(0.04, 0.10), "1")
			_mouse(panel, Vector2(0.30, 0.10), -1)
		&"bank":
			# The lift's two doors with its call arrows, and the key that calls it.
			_flat(panel, Vector3(-0.24, 0.10, 0.024), Vector3(0.3, 0.26, 0.012), INK)
			for side: float in [-1.0, 1.0]:
				_flat(panel, Vector3(-0.24 + side * 0.07, 0.09, 0.031), Vector3(0.12, 0.22, 0.012), CAP)
			_flat(panel, Vector3(-0.24, 0.255, 0.032), Vector3(0.08, 0.03, 0.01), YELLOW)
			_keycap(panel, Vector2(0.24, 0.10), "F")

## One sign: a blue board with a yellow rule, its picture, and its few words in yellow along the bottom.
static func _sign(parent: Node3D, at: Vector3, yaw: float, spec: Dictionary, size: Vector2, scale := 1.0) -> Node3D:
	var panel := Node3D.new()
	parent.add_child(panel)
	panel.position = at
	panel.rotation.y = yaw
	panel.set_meta(&"teaches", spec["teaches"])
	_flat(panel, Vector3.ZERO, Vector3(size.x, size.y, 0.035), BLUE)
	_flat(panel, Vector3(0, size.y * 0.5 - 0.03, 0.02), Vector3(size.x, 0.06, 0.008), YELLOW)
	var text := str(spec["words"])
	# The words fit the board: a narrower font for a longer line (about 0.6 of the font size per letter).
	var font := mini(34, int(size.x * 0.9 / (text.length() * 0.6 * 0.005)))
	var words := _word(panel, Vector3(0, -size.y * 0.5 + 0.13, 0.023), text, font, YELLOW)
	panel.set_meta(&"words", words)
	var picture := Node3D.new()
	picture.position = Vector3(0, -0.05 if scale > 1.0 else 0.0, 0)
	picture.scale = Vector3(scale, scale, 1.0)
	panel.add_child(picture)
	_picture(picture, spec["teaches"])
	if picture.has_meta(&"mouse"):
		panel.set_meta(&"mouse", picture.get_meta(&"mouse"))
	return panel

static func dress(parent: Node3D, _prelude := false) -> void:
	var x := (Orientation.CENTRE + 0.5) * Orientation.CELL
	var end := Orientation.LANDING_ROW * Orientation.CELL
	var signs: Array[Node3D] = []
	for spec: Dictionary in SIGNS:
		var wall := int(spec["wall"])
		var z := end - float(spec["back"])
		if wall == 0:
			# Face the lift from the first open part of the corridor, above the taped path.
			signs.append(_sign(parent, Vector3(x, 2.68, z), 0.0, spec, Vector2(2.30, 0.78)))
			for side: float in [-1.0, 1.0]:
				_box(parent, Vector3(x + side * 0.80, 3.13, z), Vector3(0.045, 0.15, 0.045), STEEL)
		else:
			signs.append(_sign(parent, Vector3(x + wall * 2.91, WALL_SIGN_Y, z), -wall * PI / 2.0, spec, WALL_SIGN, WALL_PICTURE))
	parent.set_meta(&"orientation_signs", signs)
	for row in range(3, Orientation.LANDING_ROW):
		for side: float in [-1.0, 1.0]:
			_box(parent, Vector3(x + side * 0.95, 0.009, (row + 0.5) * Orientation.CELL), Vector3(0.10, 0.014, 1.25), YELLOW)
	_add_standees(parent)

static func _add_standees(parent: Node3D) -> void:
	var props: Array[Dictionary] = []
	for id in Orientation.STANDEE_BAYS.size():
		var bay: Vector2 = Orientation.STANDEE_BAYS[id]
		var side := -1.0 if id == 0 else 1.0
		var base := Node3D.new()
		base.position = Vector3(bay.x, 0.0, bay.y)
		# T12: the board's printed front turns to the walkway, so it pops up at the player face-on.
		base.rotation.y = -side * PI / 2.0
		parent.add_child(base)
		_box(base, Vector3(0.0, 0.10, 0.0), Vector3(0.62, 0.20, 0.40), STEEL)
		_box(base, Vector3(0.0, 0.13, 0.206), Vector3(0.50, 0.04, 0.016), YELLOW)
		var card := Node3D.new()
		card.visible = false
		base.add_child(card)
		_box(card, Vector3(0.0, 0.60, 0.0), Vector3(0.57, 1.05, 0.036), BOARD)
		_box(card, Vector3(0.0, 1.25, 0.0), Vector3(0.38, 0.39, 0.036), BOARD)
		_box(card, Vector3(0.0, 1.43, 0.0), Vector3(0.43, 0.13, 0.052), YELLOW)
		_box(card, Vector3(0.0, 0.80, 0.023), Vector3(0.53, 0.26, 0.013), BLUE)
		var arm := _box(card, Vector3(side * 0.27, 1.11, 0.0), Vector3(0.14, 0.64, 0.036), BOARD)
		arm.rotation.z = -side * 0.62
		for eye: float in [-0.075, 0.075]:
			_box(card, Vector3(eye, 1.27, 0.025), Vector3(0.045, 0.058, 0.012), STEEL)
		var latch := AudioStreamPlayer3D.new()
		latch.stream = STANDEE_CLICK
		latch.volume_db = -10.0
		latch.bus = &"Effects"
		latch.max_distance = 9.0
		base.add_child(latch)
		props.append({"card": card, "latch": latch, "played": false})
	parent.set_meta(&"orientation_standees", props)

## Shared host times animate the boards. A late visitor sees the settled pose without replaying the sound.
static func show_standees(parent: Node3D, stamps: Variant, now: float) -> void:
	if not stamps is Array:
		return
	var props: Array = parent.get_meta(&"orientation_standees", [])
	for id in props.size():
		var at := float(stamps[id])
		if at < 0.0 or now < at:
			continue
		var age := now - at
		var prop: Dictionary = props[id]
		var card: Node3D = prop["card"]
		if not prop["played"]:
			prop["played"] = true
			if age < POP_LEAD:
				(prop["latch"] as AudioStreamPlayer3D).play()
		card.visible = age >= POP_LEAD
		var rise := clampf((age - POP_LEAD) / POP_TIME, 0.0, 1.0)
		var lift := 1.0 - (1.0 - rise) * (1.0 - rise)
		card.position = Vector3((0.39 if id == 0 else -0.39) * lift, lerpf(-1.3, 0.13, lift), 0.0)
		if id == 1:
			# It tips over backwards, turning as it goes so it lands flat on its back along the walkway, face up,
			# clear of the wall behind it.
			var fall := clampf((age - FALL_BEGINS) / FALL_TIME, 0.0, 1.0)
			card.rotation.x = -PI * 0.5 * fall * fall
			card.rotation.y = PI * 0.5 * fall
			card.position.y -= 0.08 * fall

func _ready() -> void:
	_box(self, Vector3(0, 0.21, 0), Vector3(0.64, 0.14, 0.5), BLUE)
	_box(self, Vector3(0, 0.68, 0), Vector3(0.20, 0.90, 0.25), STEEL)
	_box(self, Vector3(0, 1.02, 0.05), Vector3(0.58, 0.78, 0.105), BOARD)
	_box(self, Vector3(0, 1.54, 0.05), Vector3(0.43, 0.43, 0.105), BOARD)
	for side: float in [-1.0, 1.0]:
		_box(self, Vector3(side * 0.36, 1.03, 0.05), Vector3(0.15, 0.66, 0.095), BOARD)
		for axle: float in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			var tyre := CylinderMesh.new()
			tyre.top_radius = 0.115
			tyre.bottom_radius = 0.115
			tyre.height = 0.09
			wheel.mesh = tyre
			var rubber := StandardMaterial3D.new()
			rubber.albedo_color = STEEL
			wheel.material_override = rubber
			wheel.position = Vector3(side * 0.29, 0.11, axle * 0.17)
			wheel.rotation.z = PI / 2.0
			add_child(wheel)
	_face = MeshInstance3D.new()
	var sticker := QuadMesh.new()
	sticker.size = Vector2(0.34, 0.34)
	_face.mesh = sticker
	_face.position = Vector3(0, 1.54, 0.105)
	add_child(_face)
	set_crew([])
	_honk = AudioStreamPlayer3D.new()
	_honk.stream = _make_honk()
	_honk.bus = &"Effects"
	_honk.unit_size = 4.0
	_honk.max_distance = 16.0
	add_child(_honk)
	reset()

func reset() -> void:
	visible = false

func set_crew(codes: Array[String]) -> void:
	var face := "" if codes.is_empty() else str(codes.back())
	if face == _face_code:
		return
	_face_code = face
	var texture := FaceCodec.decode(face)
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = texture if texture != null else CrewView.default_face()
	ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_face.material_override = ink

func show_pose(pose: Variant, show: bool) -> void:
	visible = pose != null and show
	if pose != null:
		position = Vector3(float(pose.x), float(pose.y), float(pose.z))
		rotation.y = float(pose.yaw) + PI

func honk() -> void:
	_honk.play()

static func _make_honk() -> AudioStreamWAV:
	const RATE := 22050
	const LENGTH := 0.21
	var bytes := PackedByteArray()
	bytes.resize(int(RATE * LENGTH) * 2)
	for i in int(RATE * LENGTH):
		var t := float(i) / RATE
		var shape := minf(1.0, t / 0.025) * minf(1.0, (LENGTH - t) / 0.075)
		var tone := 0.65 * sin(TAU * 253.0 * t) + 0.23 * sin(TAU * 505.0 * t) + 0.12 * sin(TAU * 761.0 * t)
		bytes.encode_s16(i * 2, int(11000.0 * shape * tone))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = bytes
	return sound
