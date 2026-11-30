# The lift's terminal in the car (K2): the self-assessment kiosk, bolted to the car's back wall in its left corner
# (the BANK side's far corner, clear of the doors, the faces and day monitors, the paper notices and both floor
# halves: tests/test_terminal_view.gd). Its body is assets/props/terminal_kiosk.glb (rebuilt from nothing by
# assets_src/blender/terminal/build_terminal.py), drawn with the prop material so it takes the car's light as the lining
# does: K2X, the company's cream and green (the Recreation Room's), its wear painted in its textures. On its markers this
# file draws: the screen (both offers' names, the pay, the stakes, the halt's countdown and one lamp pair per player: the
# card's and the contract's), the lamp on top (lit amber while the car is held, blinking, and throwing an amber pool on
# the corner; "HELD FOR SELF-ASSESSMENT" on the screen), the two big buttons' glow, the plate under the screen and the
# SELF-ASSESSMENT stencil on the hood.
# It decides nothing: client/terminal_view.gd screen() gives it the host's blocks as plain values.
extends Node3D

const MODEL: PackedScene = preload("res://assets/props/terminal_kiosk.glb")

## The screen's picture (pixels; the pixel font is 6 a character, 9 a line) and its size on the machine (m). Few big
## characters, not many small ones: 14 a row puts each one 2.5 cm wide on the glass, so the screen reads from a
## metre through the tape (tests/test_terminal_view.gd). The full words are on each player's own panel.
const SCREEN_PX := Vector2i(86, 59)
const SCREEN_M := Vector2(0.36, 0.36 * 59.0 / 86.0)
const SCREEN_CHARS := 14
const SCREEN_ROWS := 6
## K2X: the plate under the screen, one sentence on two lines, each letter about 3.9 cm tall (twice K2's), and the
## stencil on the hood's fascia.
const PLATE_PX := Vector2i(93, 18)
const PLATE_M := Vector2(0.50, 0.50 * 18.0 / 93.0)
const PLATE_TEXT: Array[String] = ["YOUR CONFIDENCE", "IS AN ASSET."]
const STENCIL_PX := Vector2i(93, 11)
const STENCIL_M := Vector2(0.44, 0.44 * 11.0 / 93.0)
const STENCIL_TEXT := "SELF-ASSESSMENT"
## K2X: the lamp's pool while the car is held (lit and between blinks), its reach.
const POOL_LIT := 1.5
const POOL_DIM := 0.9
const POOL_RANGE := 3.0
## Where it stands in the car's frame (client/lift.gd: x right walking in, z out of the car, the back wall at -depth):
## its middle this far in from the left wall, its back this far off the back wall's lining.
const FROM_LEFT := 0.30
const OFF_BACK := 0.045
## The glb's back face is this far behind its origin (build_terminal.py: the pedestal's half depth).
const BACK := 0.13

const BG := Color("#071010")
const INK := Color("#bfe8dc")
const AMBER := Color("#ffb02a")
const GREEN := Color("#8dff9e")
const RED := Color("#ff5a44")
const DIM := Color("#3c5a54")
const CARD := Color("#ffd27a")

var _screen_img: Image
var _screen_tex: ImageTexture
var _screen_key := ""
var _lamp_mat: ShaderMaterial
var _btn_mats: Array[ShaderMaterial] = []
var _lamp_light: OmniLight3D
## What the screen shows (tests, the state command): its rows of text.
var screen_rows: Array[String] = []
var lamp_lit := false

var _built := false

func _ready() -> void:
	build()

## Builds the machine (once; _ready calls it, tests call it without a tree).
func build() -> void:
	if _built:
		return
	_built = true
	name = "Terminal"
	var body: Node3D = MODEL.instantiate()
	body.name = "Body"
	add_child(body)
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(i)
			var col := Color(0.4, 0.45, 0.46)
			var tex: Texture2D = null
			if m is BaseMaterial3D:
				col = (m as BaseMaterial3D).albedo_color
				tex = (m as BaseMaterial3D).albedo_texture
			# A painted face (the wear) keeps its texture; the rest are plain colours.
			mi.set_surface_override_material(i, Level.prop_material(Color.WHITE if tex != null else col, tex))
	_screen_img = Image.create(SCREEN_PX.x, SCREEN_PX.y, false, Image.FORMAT_RGB8)
	_screen_img.fill(BG)
	_screen_tex = ImageTexture.create_from_image(_screen_img)
	_quad(body, "Screen", SCREEN_M, Level.glow_material(Color.WHITE, 0.9, _screen_tex), "TerminalScreen")
	var plate_img := Image.create(PLATE_PX.x, PLATE_PX.y, false, Image.FORMAT_RGBA8)
	plate_img.fill(Color(0.74, 0.62, 0.36))
	for i in PLATE_TEXT.size():
		var t: String = PLATE_TEXT[i]
		PixelFont.blit(plate_img, t, Vector2i((PLATE_PX.x - PixelFont.width(t)) / 2, 1 + i * 9), Color(0.12, 0.09, 0.04))
	_quad(body, "Plate", PLATE_M, Level.prop_material(Color.WHITE, ImageTexture.create_from_image(plate_img)), "TerminalPlate")
	var sten_img := Image.create(STENCIL_PX.x, STENCIL_PX.y, false, Image.FORMAT_RGBA8)
	sten_img.fill(Color(0.33, 0.42, 0.37))
	PixelFont.blit(sten_img, STENCIL_TEXT, Vector2i((STENCIL_PX.x - PixelFont.width(STENCIL_TEXT)) / 2, 2), Color(0.86, 0.84, 0.74))
	_quad(body, "Stencil", STENCIL_M, Level.prop_material(Color.WHITE, ImageTexture.create_from_image(sten_img)), "TerminalStencil")
	_lamp_mat = Level.glow_material(Color(0.35, 0.2, 0.08), 0.6)
	var lamp_at := _marker(body, "Lamp")
	var dome := SphereMesh.new()
	dome.radius = 0.045
	dome.height = 0.06
	var lamp := MeshInstance3D.new()
	lamp.name = "TerminalLamp"
	lamp.mesh = dome
	lamp.material_override = _lamp_mat
	lamp.position = lamp_at - Vector3(0, 0.02, 0)
	add_child(lamp)
	_lamp_light = OmniLight3D.new()
	_lamp_light.light_color = Color(1.0, 0.62, 0.2)
	_lamp_light.light_energy = 0.0
	_lamp_light.omni_range = POOL_RANGE
	_lamp_light.shadow_enabled = false
	_lamp_light.position = lamp_at + Vector3(0, 0.05, 0.05)
	add_child(_lamp_light)
	for b: String in ["ButtonLeft", "ButtonRight"]:
		var cap := CylinderMesh.new()
		cap.top_radius = 0.046
		cap.bottom_radius = 0.046
		cap.height = 0.006
		var bm := MeshInstance3D.new()
		bm.name = "Terminal" + b
		bm.mesh = cap
		var mat := Level.glow_material(Color(0.25, 0.22, 0.18), 0.4)
		bm.material_override = mat
		bm.position = _marker(body, b)
		bm.rotation = Vector3(PI / 2.0, 0, 0)
		add_child(bm)
		_btn_mats.append(mat)
	show_screen({"mode": "idle"})

## Places the kiosk in a car of half-width `half` and depth `depth` (client/lift.gd's frame).
func place(half: float, depth: float) -> void:
	position = Vector3(-half + FROM_LEFT, 0.0, -depth + Lift.LINE_OFF + OFF_BACK + BACK)

## The kiosk's footprint on the car floor in the car's frame (x, z), from its drawn meshes (tests).
func footprint() -> Rect2:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf := transform * _local_xf(mi)
		var bb: AABB = xf * mi.mesh.get_aabb()
		if bb.position.y > 1.9:
			continue   # the conduit's top, on the wall above everyone's head
		box = bb if first else box.merge(bb)
		first = false
	return Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))

func _local_xf(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _marker(body: Node3D, n: String) -> Vector3:
	var m := body.find_child(n, true, false)
	return _local_xf(m).origin if m is Node3D else Vector3.ZERO

func _quad(body: Node3D, at: String, sz: Vector2, mat: Material, n: String) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = sz
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = q
	mi.material_override = mat
	mi.position = _marker(body, at) + Vector3(0, 0, 0.002)
	add_child(mi)
	return mi

## The three stakes in one row of the screen ("40/100/200"), or the half alone when that is too long for it.
static func stakes_text(st: Array) -> String:
	var t := "%d/%d/%d" % [int(st[0]), int(st[1]), int(st[2])]
	return t if t.length() <= SCREEN_CHARS else "HALF %d" % int(st[2])

## K2L: seconds each page of a long settle stays on the glass.
const PAGE_S := 3.0

## The settle's lines (Contract.settle_lines, the rules' words) wrapped to the glass, as pages of at most SCREEN_ROWS rows:
## one page when they all fit; otherwise the first line (CONTRACT LOST: NAME.) heads every page and each later line
## (the why, the credits) has a page of its own, so no word is ever cut off the foot of the glass.
static func settle_pages(lines: Array) -> Array:
	var wrapped: Array = []
	var total := 0
	for l: Variant in lines:
		if str(l) != "":
			var w := Array(PixelFont.wrap(str(l), SCREEN_CHARS))
			wrapped.append(w)
			total += w.size()
	if wrapped.is_empty():
		return [[]]
	if total <= SCREEN_ROWS or wrapped.size() < 2:
		var all: Array = []
		for w: Array in wrapped:
			all.append_array(w)
		return [all]
	var pages: Array = []
	for i in range(1, wrapped.size()):
		pages.append((wrapped[0] as Array) + (wrapped[i] as Array))
	return pages

## Draws the screen, the lamp and the buttons for `s` (client/terminal_view.gd screen()).
func show_screen(s: Dictionary) -> void:
	var mode := str(s.get("mode", "off"))
	var blink := int(floorf(float(s.get("t", 0.0)) * 2.0)) % 2 == 0
	var halted := bool(s.get("halted", false))
	lamp_lit = halted and blink
	var key := str(s) + str(lamp_lit)
	if key == _screen_key:
		return
	_screen_key = key
	_lamp_mat.set_shader_parameter("color", Color(1.0, 0.65, 0.2) if lamp_lit else (Color(0.6, 0.38, 0.12) if halted else Color(0.3, 0.18, 0.07)))
	_lamp_mat.set_shader_parameter("energy", 1.6 if lamp_lit else 0.6)
	_lamp_light.light_energy = (POOL_LIT if lamp_lit else POOL_DIM) if halted else 0.0
	var open := mode == "offer" and int(s.get("contract_state", 1)) == 0
	for m in _btn_mats:
		m.set_shader_parameter("color", Color(1.0, 0.78, 0.4) if open else Color(0.25, 0.22, 0.18))
		m.set_shader_parameter("energy", 1.0 if open else 0.4)
	var rows: Array[Array] = []   # [text, colour]
	match mode:
		"offer":
			# The halt and its seconds, the card (amber, as its frame on the panel), the contract, its pay, the stakes.
			rows.append([("HELD  %d S" % int(s.get("left", 0))) if halted else "MOVING", AMBER if halted else INK])
			rows.append([str(s.get("card", "")), CARD])
			rows.append([str(s.get("contract", "")), INK])
			rows.append([str(s.get("pays", "")), GREEN])
			rows.append([stakes_text(s.get("stakes", [0, 0, 0])) if s.has("stakes") else "", INK])
		"settle":
			var status := int(s.get("settle_status", 0))
			var pages := settle_pages(Array(s.get("settle", PackedStringArray())))
			for w: String in pages[int(floorf(float(s.get("t", 0.0)) / PAGE_S)) % pages.size()]:
				rows.append([w, GREEN if status == 1 else (RED if status == 2 else INK)])
		"idle":
			rows.append(["SELF-", DIM])
			rows.append(["ASSESSMENT.", DIM])
			rows.append(["READY.", DIM])
	_screen_img.fill(BG)
	screen_rows.clear()
	# An offer keeps the foot for the lamps.
	for i in mini(rows.size(), SCREEN_ROWS - (1 if mode == "offer" else 0)):
		var t := str(rows[i][0]).substr(0, SCREEN_CHARS)
		screen_rows.append(t)
		if t != "":
			PixelFont.blit(_screen_img, t, Vector2i(1, 2 + i * 9), rows[i][1])
	if mode == "offer":
		# The lamps: one pair a player (the card's, the contract's), along the screen's foot.
		var lamps: Array = s.get("lamps", [])
		for i in mini(lamps.size(), 8):
			var l: Array = lamps[i]
			var x := 2 + i * 10
			for k in 2:
				var v := int(l[2 + k])
				var c := GREEN if v == 1 else (RED if v == 2 else DIM)
				_screen_img.fill_rect(Rect2i(x + k * 5, SCREEN_PX.y - 8, 4, 6), c)
	_screen_tex.update(_screen_img)
