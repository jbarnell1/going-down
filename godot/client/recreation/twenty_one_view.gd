# TWENTY-ONE on screen (G3; sim/recreation/twenty_one.gd is its rules). A company dealing machine in the prison's
# cream and green against the back of the bay: a cabinet whose top is a wire-glass case with the card shoe inside, a
# steel gantry over the tray with a carriage and a dropping arm that lays each card, and in front of it a green felt
# tray sloped towards the players. The dealer's cards lie in a row at the back of the tray; the four seats' hands lie
# in a row nearer the front, each with a total tile (big numbers, its colour the hand's result: red BUST, green WIN,
# grey TIE, brass NATURAL, dark LOSE; amber while that seat's clock runs, a bar under it the clock), its brass coins
# and a name plate on the front lip. The odds are on the bay's one plate, printed by the base; the table keeps to the
# left of the bay (as the player faces it), clear of the plate.
#
# Every screen draws the same table from the host's block. A card exists on screen only once the host has written it
# into the block (the deal is laid by the host one card at a time); the face-down card is a back until the host
# turns it. The bust chance in the prompt is counted from the cards on the table (the face-down one counted unseen).
extends "res://client/recreation/machine_view.gd"

const TwentyOne = preload("res://sim/recreation/twenty_one.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const PayrollView = preload("res://client/recreation/payroll_view.gd")
const SND := "res://assets/sfx/recreation/payroll/"
const TELLER_DING := "res://assets/sfx/prison/teller_ding.ogg"

# --- The table (metres, in the view's frame: the origin on the floor at the bay's back wall, -Z into the room; +X is
# the player's left as they face the bay).
const TX := 0.62
const TW := 1.86
const CAB_Z := -0.5
const CAB_H := 1.95
## The tray: its middle, its slope (far edge up), its depth along the slope.
const TRAY_Y := 1.0
const TRAY_Z := -1.0
const TILT := 0.42
const TD := 1.0
## Cards (big company cards, read from the rail) and their pictures (pixels).
const CARD_W := 0.17
const CARD_H := 0.24
const CARD_T := 0.004
const CARD_PX := Vector2i(40, 56)
## The rank: top left (the corner a fanned card leaves showing), three pixels wide and five high per font pixel.
const RANK_SCALE := Vector2i(3, 5)
## Where things lie on the tray (its own frame: x across, z up the slope; -z towards the players).
const SEAT_W := 0.46
const DEALER_Z := 0.28
const DEALER_TILE_Z := 0.07
const HAND_Z := -0.14
const TILE_Z := -0.36
const TILE_W := 0.28
const TILE_PX := Vector2i(72, 40)
const NAME_Z := -0.485
## A card slides from the shoe to its place in SLIDE s; the carriage follows.
const SLIDE := 0.3
## The call's lamps blink and tick every TICK s.
const TICK := 0.5
const GANTRY_Y := 1.58
const GANTRY_Z := -0.64

const CREAM := Color(0.83, 0.79, 0.64)
const GREEN := Color(0.33, 0.42, 0.37)
const FELT := Color(0.16, 0.3, 0.22)
const STEEL := Color(0.44, 0.48, 0.49)
const STEEL_DARK := Color(0.22, 0.25, 0.26)
const BRASS := Color(0.72, 0.56, 0.28)
const INK := Color(0.14, 0.15, 0.13)
const RED_INK := Color(0.62, 0.02, 0.0)
const CARD_FACE := Color(0.95, 0.93, 0.86)
const CARD_INK := Color(0.04, 0.04, 0.04)
const LAMP_OFF := Color(0.3, 0.12, 0.05)
const LAMP_ON := Color(1.0, 0.55, 0.2)
## The tiles' looks by the hand's state: [background, ink, word, glow].
const STYLE := {
	"idle": [INK, CREAM, "", 0.0],
	"turn": [Color(0.9, 0.56, 0.16), Color(0.02, 0.02, 0.02), "", 0.25],
	"wait": [INK, CREAM, "", 0.0],
	"stood": [INK, CREAM, "", 0.0],
	"bust": [Color(0.55, 0.08, 0.06), CREAM, "BUST", 0.35],
	"win": [Color(0.62, 0.96, 0.56), Color(0.02, 0.06, 0.02), "WIN", 0.3],
	"natural": [Color(0.8, 0.62, 0.25), INK, "NATURAL", 0.55],
	"push": [Color(0.5, 0.5, 0.47), INK, "TIE", 0.2],
	"lose": [Color(0.09, 0.09, 0.08), Color(0.45, 0.43, 0.36), "LOSE", 0.0],
	"call": [Color(0.85, 0.5, 0.12), INK, "DEAL IN", 0.5],
}
## The suits' pips (7 x 7): hearts and diamonds red, clubs and spades black.
const SUITS := [
	["0110110", "1111111", "1111111", "1111111", "0111110", "0011100", "0001000"],
	["0001000", "0011100", "0111110", "1111111", "0111110", "0011100", "0001000"],
	["0011100", "0011100", "1101011", "1111111", "1101011", "0001000", "0011100"],
	["0001000", "0011100", "0111110", "1111111", "1111111", "0001000", "0011100"],
]
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

var cfg: Dictionary = {}
var tray: Node3D
var carriage: Node3D
var arm: MeshInstance3D
var lamps: Array[MeshInstance3D] = []
var _lamp_off: Material
var _lamp_on: Material
var _cards_root: Node3D
var _coins_root: Node3D
## Card nodes by key ("d<i>" dealer, "p<play>:<i>" a hand): [node, card (-1 a back), first seen (host time)].
var _cards := {}
var _tiles: Array[MeshInstance3D] = []
var _tile_key: Array[String] = []
var _bars: Array[MeshInstance3D] = []
var _names: Array[MeshInstance3D] = []
var _name_key: Array[String] = []
var _dealer_tile: MeshInstance3D
var _dealer_key := ""
var _streams := {}
var _heard := {}
var _primed := false
var _player_names := {}
## The purse for a double: the allowance left and the savings (-1: not known), from the base each frame.
var _left := -1
var _savings := -1
## RC1 (percentage stakes): when my hand could double but the allowance left or the savings do not cover the same
## again, the HUD's allowance line says why (no_double_now; the base, rec_view.gd, hands it to the HUD) instead of the
## double being left out silently. Not on the turn's keys: with the odds and the keys that row is already 466 of the
## 640 pixels of the smallest picture. Set by the base from the block's "pct"; off, nothing is said, as before.
var say_no_double := false
## The words for it.
const NO_DOUBLE_ALLOWANCE := "NO DOUBLE: ALLOWANCE"
const NO_DOUBLE_SAVINGS := "NO DOUBLE: SAVINGS"
## What this screen shows now (also the tests' and the look script's): the bay's state, since, numbers; the plays.
var bay_state := "idle"
var bay_since := 0.0
var _bn: Array = []
var _plays: Array = []
var _ht := 0.0
var calling := false
var lamp_lit := false
var _ticks := -1
## For the tests' state command: the table as drawn.
var table := {}

func build(_bay_rec: Array, ctx: Dictionary) -> void:
	cfg = ctx.get("cfg", {})
	_build_cabinet()
	_build_tray()
	_build_gantry()
	for s: String in ["lever", "stop", "pay", "big", "nothing"]:
		var path := SND + s + ".wav"
		if ResourceLoader.exists(path):
			_streams[s] = load(path)
	if ResourceLoader.exists(TELLER_DING):
		_streams["ding"] = load(TELLER_DING)

# --- Building ------------------------------------------------------------------------------------

func _box(mat: Material, centre: Vector3, size: Vector3, parent: Node3D = null, name_ := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if name_ != "":
		mi.name = name_
	(parent if parent != null else self).add_child(mi)
	return mi

## A flat picture lying face up on the tray (its top towards the back, read from the players' side).
func _flat(tex: Texture2D, centre: Vector3, size: Vector2, parent: Node3D, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = Level.prop_material(Color.WHITE, tex, false, 0.5, emit)
	mi.position = centre
	mi.rotation = Vector3(0, PI, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## A picture's texture. A card's face has no smaller copies (mipmaps): seen low across the tray, the prop shader's nearest
## mip would pick a copy too small to hold the rank.
static func _tex(img: Image, mips := true) -> ImageTexture:
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_cabinet() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var depth := absf(CAB_Z) - 0.03
	var zc := -0.03 - depth * 0.5
	# The body: grey-green below the tray, a cream band, then the wire-glass case with the shoe inside.
	_box(Level.prop_material(GREEN), Vector3(TX, 0.55, zc), Vector3(TW, 1.1, depth), null, "Cabinet")
	_box(Level.prop_material(CREAM), Vector3(TX, 1.17, zc), Vector3(TW, 0.14, depth))
	_box(Level.prop_material(GREEN.darkened(0.35)), Vector3(TX, 1.58, zc - 0.03), Vector3(TW - 0.06, 0.68, depth - 0.06), null, "Case")
	_box(Level.prop_material(CREAM), Vector3(TX, CAB_H - 0.015, zc), Vector3(TW, 0.07, depth))
	for sx: float in [-1.0, 1.0]:
		_box(Level.prop_material(CREAM), Vector3(TX + sx * (TW * 0.5 - 0.03), 1.58, zc), Vector3(0.06, 0.7, depth))
	# The shoe in the case: a steel box angled towards the slot, a few card backs showing.
	_box(Level.prop_material(STEEL), Vector3(TX, 1.36, CAB_Z + 0.12), Vector3(0.26, 0.18, 0.2), null, "Shoe")
	_box(Level.prop_material(GREEN.darkened(0.2)), Vector3(TX, 1.46, CAB_Z + 0.12), Vector3(0.2, 0.02, 0.17))
	# The wire glass: a steel frame and a grid of wires across the case's front.
	var wire := Level.prop_material(STEEL)
	var gz := CAB_Z - 0.005
	for k in 9:
		var x := TX - TW * 0.5 + 0.06 + float(k) * (TW - 0.12) / 8.0
		_box(wire, Vector3(x, 1.58, gz), Vector3(0.008, 0.66, 0.008))
	for k in 6:
		_box(wire, Vector3(TX, 1.26 + float(k) * 0.128, gz), Vector3(TW - 0.12, 0.008, 0.008))
	# The call lamps: two amber bulbs on the case's top corners.
	_lamp_off = Level.prop_material(LAMP_OFF)
	_lamp_on = Level.prop_material(LAMP_ON, null, false, 0.0, 1.0)
	for sx: float in [-1.0, 1.0]:
		var l := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.05
		sm.height = 0.1
		l.mesh = sm
		l.material_override = _lamp_off
		l.position = Vector3(TX + sx * (TW * 0.5 - 0.12), CAB_H + 0.05, CAB_Z + 0.08)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.name = "CallLamp"
		add_child(l)
		lamps.append(l)

func _build_tray() -> void:
	tray = Node3D.new()
	tray.name = "Tray"
	tray.position = Vector3(TX, TRAY_Y, TRAY_Z)
	tray.rotation = Vector3(-TILT, 0, 0)
	add_child(tray)
	var dark := Level.prop_material(STEEL_DARK)
	# The felt on a steel pan with a raised lip all round; a cream line marks each seat.
	_box(dark, Vector3(0, -0.03, 0), Vector3(TW, 0.05, TD), tray, "Pan")
	_box(Level.prop_material(FELT), Vector3(0, -0.004, 0), Vector3(TW - 0.04, 0.004, TD - 0.04), tray, "Felt")
	for sx: float in [-1.0, 1.0]:
		_box(dark, Vector3(sx * (TW * 0.5 - 0.01), 0.0, 0), Vector3(0.03, 0.04, TD), tray)
	_box(Level.prop_material(BRASS.darkened(0.25)), Vector3(0, 0.0, -TD * 0.5 + 0.015), Vector3(TW, 0.035, 0.03), tray, "Lip")
	var line := Level.prop_material(CREAM.darkened(0.35))
	for i in 5:
		var x := (2.0 - float(i)) * SEAT_W
		_box(line, Vector3(x, 0.0, (HAND_Z + TILE_Z) * 0.5 - 0.02), Vector3(0.008, 0.002, 0.5), tray)
	_box(line, Vector3(0, 0.0, (HAND_Z + DEALER_TILE_Z) * 0.5 + 0.005), Vector3(4.0 * SEAT_W, 0.002, 0.008), tray)
	# Legs under the front of the tray.
	for sx: float in [-1.0, 1.0]:
		_box(dark, Vector3(TX + sx * (TW * 0.5 - 0.06), 0.42, TRAY_Z - 0.38), Vector3(0.05, 0.84, 0.05), null, "Leg")
	_cards_root = Node3D.new()
	_cards_root.name = "Cards"
	tray.add_child(_cards_root)
	_coins_root = Node3D.new()
	_coins_root.name = "Coins"
	tray.add_child(_coins_root)
	for i in 4:
		var t := _flat(_tex(tile_image("", STYLE["idle"])), Vector3(seat_x(i), 0.002, TILE_Z), Vector2(TILE_W, TILE_W * float(TILE_PX.y) / float(TILE_PX.x)), tray)
		t.name = "Tile%d" % i
		_tiles.append(t)
		_tile_key.append("")
		var bar := _box(Level.prop_material(LAMP_ON, null, false, 0.0, 0.8), Vector3(seat_x(i), 0.003, TILE_Z - 0.095), Vector3(TILE_W, 0.004, 0.018), tray)
		bar.name = "Clock%d" % i
		bar.visible = false
		_bars.append(bar)
		var np := _flat(_tex(name_image("")), Vector3(seat_x(i), 0.02, NAME_Z), Vector2(0.36, 0.036), tray)
		np.rotation = Vector3(-0.9, PI, 0)
		np.name = "Name%d" % i
		_names.append(np)
		_name_key.append("")
	_dealer_tile = _flat(_tex(tile_image("", STYLE["idle"])), Vector3(0, 0.002, DEALER_TILE_Z), Vector2(TILE_W, TILE_W * float(TILE_PX.y) / float(TILE_PX.x)), tray)
	_dealer_tile.name = "DealerTile"

func _build_gantry() -> void:
	var dark := Level.prop_material(STEEL_DARK)
	var steel := Level.prop_material(STEEL)
	# A steel beam across the tray's back on two arms from the case, a carriage on it, the arm hanging from the carriage.
	_box(steel, Vector3(TX, GANTRY_Y, GANTRY_Z), Vector3(TW - 0.1, 0.04, 0.04), null, "Gantry")
	for sx: float in [-1.0, 1.0]:
		_box(dark, Vector3(TX + sx * (TW * 0.5 - 0.08), GANTRY_Y, (GANTRY_Z + CAB_Z) * 0.5), Vector3(0.04, 0.04, absf(GANTRY_Z - CAB_Z) + 0.02))
	carriage = Node3D.new()
	carriage.name = "Carriage"
	carriage.position = Vector3(TX, GANTRY_Y, GANTRY_Z)
	add_child(carriage)
	_box(dark, Vector3(0, 0, 0), Vector3(0.12, 0.08, 0.08), carriage)
	arm = _box(steel, Vector3(0, -0.12, 0), Vector3(0.025, 0.2, 0.025), carriage, "Arm")
	_box(Level.prop_material(INK), Vector3(0, -0.12, 0), Vector3(0.06, 0.02, 0.06), arm, "Pad")

## Seat i's slot on the tray: the first two in the middle (nearest the staking spot), then the left, then the right.
const SLOT_OF: Array[int] = [1, 2, 0, 3]

static func seat_x(i: int) -> float:
	return (1.5 - float(SLOT_OF[clampi(i, 0, 3)])) * SEAT_W

# --- Pictures ------------------------------------------------------------------------------------

static func card_image(c: int) -> Image:
	var img := Image.create(CARD_PX.x, CARD_PX.y, false, Image.FORMAT_RGBA8)
	img.fill(CARD_FACE)
	var edge := INK
	img.fill_rect(Rect2i(0, 0, CARD_PX.x, 1), edge)
	img.fill_rect(Rect2i(0, CARD_PX.y - 1, CARD_PX.x, 1), edge)
	img.fill_rect(Rect2i(0, 0, 1, CARD_PX.y), edge)
	img.fill_rect(Rect2i(CARD_PX.x - 1, 0, 1, CARD_PX.y), edge)
	var s := TwentyOne.suit(c)
	var ink := RED_INK if s < 2 else CARD_INK
	var text: String = RANKS[TwentyOne.rank(c)]
	# Drawn twice a pixel apart: a bolder stroke that holds through the camcorder's blur.
	PixelFont.blit(img, text, Vector2i(3, 3), ink, RANK_SCALE)
	PixelFont.blit(img, text, Vector2i(4, 3), ink, RANK_SCALE)
	var pip: Array = SUITS[s]
	for y in 7:
		for x in 7:
			if str(pip[y])[x] == "1":
				img.fill_rect(Rect2i(3 + x * 2, 41 + y * 2, 2, 2), ink)
	return img

static func back_image() -> Image:
	var img := Image.create(CARD_PX.x, CARD_PX.y, false, Image.FORMAT_RGBA8)
	img.fill(CREAM)
	img.fill_rect(Rect2i(2, 2, CARD_PX.x - 4, CARD_PX.y - 4), GREEN.darkened(0.15))
	var rows: Array = PayrollView.ICONS["stamp"]
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "#":
				img.set_pixel(CARD_PX.x / 2 - row.length() / 2 + x, CARD_PX.y / 2 - rows.size() / 2 + y, CREAM)
	return img

## A tile's look [background, ink, word, glow]; my own hand's says YOU, and while it waits it is cream where a friend's is
## dark (found at a glance even where the word is too small to read).
static func tile_style(style: String, mine: bool) -> Array:
	var st: Array = (STYLE.get(style, STYLE["idle"]) as Array).duplicate()
	if mine:
		st[2] = "YOU"
		if style != "turn":
			st[0] = CREAM
			st[1] = INK
	return st

## A total's print scale on a tile: 3, or 2 when that is too wide ("10/20").
static func total_scale(total: String) -> int:
	return 3 if PixelFont.width(total) * 3 <= TILE_PX.x - 2 else 2

## A total's print size on a tile [across, up]. A two-count total ("5/15") is drawn taller (the tray's slope squashes it
## as seen from the rail), its word under it a size smaller.
static func total_size(total: String) -> Vector2i:
	var sx := total_scale(total)
	return Vector2i(sx, 4) if total.contains("/") else Vector2i(sx, sx)

## A total tile: the number big, a word under it, on the state's colour.
static func tile_image(total: String, style: Array) -> Image:
	var img := Image.create(TILE_PX.x, TILE_PX.y, false, Image.FORMAT_RGBA8)
	img.fill(style[0])
	var ink: Color = style[1]
	var word := str(style[2])
	var tall := total.contains("/")
	var top := (2 if tall else 3) if word != "" else (6 if tall else 9)
	if total != "":
		var tz := total_size(total)
		var w := PixelFont.width(total) * tz.x
		PixelFont.blit(img, total, Vector2i((TILE_PX.x - w) / 2, top + (0 if tall else (3 - tz.x) * 3)), ink, tz)
	if word != "":
		var sc := 2 if PixelFont.width(word) * 2 <= TILE_PX.x - 4 and not tall else 1
		var ww := PixelFont.width(word) * sc
		var wy := (top + 23 if total != "" else 13) + (3 if sc == 1 else 0)
		if tall and total != "":
			wy = top + 30
		PixelFont.blit(img, word, Vector2i((TILE_PX.x - ww) / 2, wy), ink, Vector2i(sc, sc))
	return img

static func name_image(text: String) -> Image:
	var t := text.to_upper().left(16)
	var img := Image.create(100, 10, false, Image.FORMAT_RGBA8)
	img.fill(BRASS)
	if t != "":
		PixelFont.blit(img, t, Vector2i((100 - PixelFont.width(t)) / 2, 1), INK)
	return img

# --- Reading the block ---------------------------------------------------------------------------

## The hand on the table now (0: none).
func hand_no() -> int:
	return int(_bn[TwentyOne.B_HAND]) if _bn.size() > TwentyOne.B_HAND else 0

func dealer_cards() -> Array:
	return _bn.slice(TwentyOne.B_CARDS) if _bn.size() > TwentyOne.B_CARDS else []

func hole_down() -> bool:
	return _bn.size() > TwentyOne.B_HOLE and int(_bn[TwentyOne.B_HOLE]) == 1

func turn_id() -> int:
	return int(_bn[TwentyOne.B_TURN]) if _bn.size() > TwentyOne.B_TURN else 0

static func cards_of(p: Array) -> Array:
	var n: Array = p[7]
	return n.slice(TwentyOne.N_CARDS) if n.size() > TwentyOne.N_CARDS else []

static func seat_of(p: Array) -> int:
	var n: Array = p[7]
	return int(n[TwentyOne.N_SEAT]) if n.size() > TwentyOne.N_SEAT else -1

static func state_of(p: Array) -> int:
	var n: Array = p[7]
	return int(n[TwentyOne.N_STATE]) if n.size() > TwentyOne.N_STATE else 0

## The plays seated at this table now: this hand's (by its number), or in the call those waiting for the deal.
func seated(plays: Array) -> Array:
	var out: Array = []
	var h := hand_no()
	for p: Array in plays:
		var n: Array = p[7]
		if n.size() <= TwentyOne.N_HAND or seat_of(p) < 0 or seat_of(p) > 3:
			continue
		if bay_state == "call" or bay_state == "idle":
			if str(p[8]) == "":
				out.append(p)
		elif h > 0 and int(n[TwentyOne.N_HAND]) == h:
			out.append(p)
	return out

## Every card face up on the table this hand.
func seen_cards(plays: Array) -> Array:
	var all: Array = dealer_cards().duplicate()
	for p: Array in seated(plays):
		all.append_array(cards_of(p))
	# Cards come over the network as numbers that may be floats: counted as whole cards, or none would be seen.
	var out: Array = []
	for c: Variant in all:
		out.append(int(c))
	return out

## "BUST 5 IN 13": the chance the next card busts `cards`, from the cards not face up (exact for what is seen).
static func bust_text(cards: Array, seen: Array) -> String:
	var o := TwentyOne.bust_odds(cards, TwentyOne.unseen_of(seen))
	var a := o[0]
	var b := o[1]
	if a > 0:
		var g := _gcd(a, b)
		a /= g
		b /= g
	return "BUST %d IN %d" % [a, b]

static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var t := a % b
		a = b
		b = t
	return maxi(1, a)

## The look of a hand's tile: by the host's line once it has landed, else by its state.
func style_of(p: Array, ht: float) -> String:
	var cards := cards_of(p)
	var line := str(p[8])
	var reveal := float(p[10])
	if line != "" and reveal >= 0.0 and ht >= reveal:
		return line
	if TwentyOne.hard(cards) > 21:
		return "bust"
	if state_of(p) == TwentyOne.ON_TURN and int(p[0]) == turn_id():
		return "turn"
	return "wait"

## A hand's total as the tile prints it ("" before its cards): both counts while an ace counts eleven under 21 ("7/17",
## a lone ace "1/11").
static func total_text(cards: Array) -> String:
	if cards.is_empty():
		return ""
	var h := TwentyOne.hard(cards)
	var b := TwentyOne.best(cards)
	return "%d/%d" % [h, b] if b != h and b < 21 else str(b)

# --- Every frame --------------------------------------------------------------------------------

func set_names(names: Dictionary) -> void:
	_player_names = names

## This screen's player (their own tile reads YOU).
var _me := ""

func set_me(id: String) -> void:
	_me = id

func set_purse(left: int, savings: int) -> void:
	_left = left
	_savings = savings

func frame(bay_rec: Array, plays: Array, ht: float, _delta: float) -> void:
	if tray == null:
		return
	_bn = bay_rec[4] if bay_rec.size() > 4 else []
	bay_state = str(bay_rec[2]) if bay_rec.size() > 2 else "idle"
	bay_since = float(bay_rec[3]) if bay_rec.size() > 3 else 0.0
	_plays = plays
	_ht = ht
	var sat := seated(plays)
	_place_cards(sat, ht)
	_place_tiles(sat, ht)
	_place_coins(sat, ht)
	_sounds(sat, ht)
	# The call: the lamps blink and the shoe ticks each second; the dealer's tile counts down.
	calling = bay_state == "call"
	var tick_n := floori((ht - bay_since) / TICK) if calling and ht >= bay_since else -1
	lamp_lit = calling and tick_n % 2 == 0
	for l: MeshInstance3D in lamps:
		var m: Material = _lamp_on if lamp_lit else _lamp_off
		if l.material_override != m:
			l.material_override = m
	if calling and tick_n != _ticks and tick_n % 2 == 0:
		_cue("stop", _here(), -8.0, 1.6)
	_ticks = tick_n
	_primed = true
	var hands := {}
	for p: Array in sat:
		hands[str(p[0])] = {"player": str(p[1]), "seat": seat_of(p), "cards": cards_of(p), "total": total_text(cards_of(p)), "style": style_of(p, ht),
			"tile": _tile_key[seat_of(p)] if seat_of(p) >= 0 and seat_of(p) < 4 else ""}
	table = {"state": bay_state, "turn": turn_id(), "dealer": dealer_cards(), "hole": hole_down(), "hand": hand_no(),
		"dealerTile": _dealer_key, "hands": hands, "lamp": lamp_lit, "cards": _cards.size()}

func _here() -> Vector3:
	return to_global(Vector3(TX, 1.3, CAB_Z - 0.2)) if is_inside_tree() else Vector3.ZERO

## Where card `i` of a row of `n` lies on the tray, the row centred on `x0`.
static func card_spot(x0: float, z: float, i: int, n: int, room: float) -> Vector3:
	var step := minf(CARD_W * 0.8, (room - CARD_W) / float(maxi(1, n - 1)))
	return Vector3(x0 + (float(n - 1) * 0.5 - float(i)) * step, 0.004 + float(i) * 0.0015, z)

func _place_cards(sat: Array, ht: float) -> void:
	var want := {}
	var dc := dealer_cards()
	var dn := dc.size() + (1 if hole_down() else 0)
	for i in dc.size():
		want["d%d" % i] = [int(dc[i]), card_spot(0.0, DEALER_Z, i, dn, 4.0 * SEAT_W - 0.2)]
	if hole_down():
		want["d%d" % dc.size()] = [-1, card_spot(0.0, DEALER_Z, dc.size(), dn, 4.0 * SEAT_W - 0.2)]
	for p: Array in sat:
		var cs := cards_of(p)
		for i in cs.size():
			want["p%d:%d" % [int(p[0]), i]] = [int(cs[i]), card_spot(seat_x(seat_of(p)), HAND_Z, i, cs.size(), SEAT_W - 0.04)]
	var flipped := {}
	for key: String in _cards.keys():
		var have: Array = _cards[key]
		if not want.has(key) or int(want[key][0]) != int(have[1]):
			# The face-down card turned over where it lies: no slide from the shoe.
			if want.has(key) and int(have[1]) == -1:
				flipped[key] = true
			(have[0] as Node3D).queue_free()
			_cards.erase(key)
	var newest: Vector3 = Vector3.INF
	var newest_t := -INF
	for key: String in want:
		var spot: Vector3 = want[key][1]
		if not _cards.has(key):
			var node := _make_card(int(want[key][0]))
			_cards_root.add_child(node)
			_cards[key] = [node, int(want[key][0]), ht if _primed and not flipped.has(key) else -INF]
			node.set_meta(&"from", Vector3(0, 0.06, TD * 0.5 - 0.06))
			if _primed:
				_cue("stop", _here(), -12.0, 2.3)
		var entry: Array = _cards[key]
		var node3: Node3D = entry[0]
		var f := clampf((ht - float(entry[2])) / SLIDE, 0.0, 1.0)
		var from: Vector3 = node3.get_meta(&"from")
		node3.position = from.lerp(spot, f * (2.0 - f)) + Vector3(0, 0.05 * sin(PI * f), 0)
		if float(entry[2]) > newest_t:
			newest_t = float(entry[2])
			newest = spot
	# The carriage: over the newest card while it slides, else over the seat on turn (or home over the shoe).
	var to_x := TX
	if newest != Vector3.INF and ht - newest_t < SLIDE + 0.2:
		to_x = TX + newest.x
	elif turn_id() > 0:
		for p: Array in sat:
			if int(p[0]) == turn_id():
				to_x = TX + seat_x(seat_of(p))
	carriage.position.x = lerpf(carriage.position.x, to_x, 0.25)
	var drop := 1.0 if ht - newest_t < SLIDE else 0.0
	arm.position.y = lerpf(arm.position.y, -0.12 - 0.12 * drop, 0.35)

func _make_card(c: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Card"
	_box(Level.prop_material(CREAM.darkened(0.1)), Vector3.ZERO, Vector3(CARD_W, CARD_T, CARD_H), root)
	var face := _flat(_tex(back_image() if c < 0 else card_image(c), false), Vector3(0, CARD_T * 0.5 + 0.0015, 0), Vector2(CARD_W - 0.002, CARD_H - 0.002), root, 0.18)
	face.name = "Face"
	root.set_meta(&"card", c)
	return root

func _place_tiles(sat: Array, ht: float) -> void:
	var by_seat := {}
	for p: Array in sat:
		by_seat[seat_of(p)] = p
	for i in 4:
		var key := ""
		var style := "idle"
		var total := ""
		var clock := -1.0
		var mine := false
		if by_seat.has(i):
			var p: Array = by_seat[i]
			style = style_of(p, ht)
			total = total_text(cards_of(p))
			mine = _me != "" and str(p[1]) == _me
			if style == "turn" and bay_state == "turn":
				var turn := TwentyOne.f_of(cfg, "turn", TwentyOne.TURN)
				clock = clampf(1.0 - (ht - bay_since) / maxf(0.01, turn), 0.0, 1.0)
				# The seat on turn blinks as its clock runs low.
				if clock < 0.35 and fmod(ht, 0.5) < 0.25:
					style = "wait"
		# My own hand's tile says YOU under the total while it waits or plays (seats fill by id, not by where I stand).
		mine = mine and style in ["wait", "stood", "turn"]
		key = "%s|%s%s" % [style, total, "|YOU" if mine else ""]
		if _tile_key[i] != key:
			_tile_key[i] = key
			var st := tile_style(style, mine)
			_tiles[i].material_override = Level.prop_material(Color.WHITE, _tex(tile_image(total, st)), false, 0.0, float(st[3]))
		_bars[i].visible = clock >= 0.0
		if clock >= 0.0:
			_bars[i].scale = Vector3(maxf(0.01, clock), 1, 1)
		var who := str(_player_names.get(str(by_seat[i][1]), by_seat[i][1])) if by_seat.has(i) else ""
		if _name_key[i] != who:
			_name_key[i] = who
			_names[i].material_override = Level.prop_material(Color.WHITE, _tex(name_image(who)), false, 0.0, 0.05)
	# The dealer's tile: the count in the call, the dealer's total once cards lie (BUST over 21).
	var dst: Array = STYLE["idle"]
	var dc := dealer_cards()
	if bay_state == "call":
		var left := ceili(TwentyOne.f_of(cfg, "call", TwentyOne.CALL) - (ht - bay_since))
		_set_dealer_tile("call|%d" % maxi(0, left), str(maxi(0, left)), STYLE["call"])
		return
	if not dc.is_empty():
		var d := TwentyOne.best(dc)
		if d > 21:
			dst = STYLE["bust"]
		elif not hole_down() and TwentyOne.is_natural(dc):
			dst = STYLE["natural"]
		_set_dealer_tile("%s|%s" % [str(dst[2]), total_text(dc)], total_text(dc), dst)
	else:
		_set_dealer_tile("", "", STYLE["idle"])

func _set_dealer_tile(key: String, total: String, st: Array) -> void:
	if _dealer_key == key and _dealer_tile.material_override != null:
		return
	_dealer_key = key
	_dealer_tile.material_override = Level.prop_material(Color.WHITE, _tex(tile_image(total, st)), false, 0.0, float(st[3]))

## Brass coins by each seat's tile: the stake while it rides (twice for a double); once landed only a winner's, its pay.
func _place_coins(sat: Array, ht: float) -> void:
	var want: Array = []
	for p: Array in sat:
		var reveal := float(p[10])
		var n := int(p[4]) / 5
		if str(p[8]) != "" and reveal >= 0.0 and ht >= reveal:
			n = int(p[9]) / 5
		if TwentyOne.hard(cards_of(p)) > 21:
			n = 0
		if n > 0:
			want.append([seat_of(p), mini(n, 16)])
	var key := str(want)
	if _coins_root.get_meta(&"key", "") == key:
		return
	_coins_root.set_meta(&"key", key)
	for ch: Node in _coins_root.get_children():
		ch.free()
	var brass := Level.prop_material(BRASS)
	for wv: Array in want:
		var x := seat_x(int(wv[0])) - TILE_W * 0.5 - 0.035
		for c in int(wv[1]):
			var coin := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.026
			cm.bottom_radius = 0.026
			cm.height = 0.01
			cm.radial_segments = 12
			cm.rings = 1
			coin.mesh = cm
			coin.material_override = brass
			coin.position = Vector3(x, 0.006 + 0.011 * float(c % 8), TILE_Z + (0.03 if c >= 8 else -0.03))
			coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_coins_root.add_child(coin)

## How many coins lie on the tray (the tests).
func coins() -> int:
	return _coins_root.get_child_count() if _coins_root != null else 0

# --- Sound ---------------------------------------------------------------------------------------

func _cue(name_: String, at: Vector3, trim_db := 0.0, pitch := 1.0) -> AudioStreamPlayer3D:
	if not is_inside_tree() or not _streams.has(name_):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[name_]
	p.bus = &"Effects"
	p.volume_db = Sfx.BASE_DB + clampf(trim_db, -18.0, 0.0)
	p.max_db = 0.0
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.pitch_scale = pitch
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()
	return p

## Each hand's result as it lands: a natural rings big (and the bank's bell), a win the small pay, a bust or a loss the
## buzz, a tie a soft click.
func _sounds(sat: Array, ht: float) -> void:
	for p: Array in sat:
		var reveal := float(p[10])
		var key := "%d:result" % int(p[0])
		if str(p[8]) == "" or reveal < 0.0 or ht < reveal or _heard.has(key):
			continue
		_heard[key] = true
		if ht > reveal + 0.5:
			continue
		match str(p[8]):
			"natural":
				_cue("big", _here())
				_cue("ding", _here(), -6.0)
			"win":
				_cue("pay", _here())
			"push":
				_cue("stop", _here(), -6.0)
			_:
				_cue("nothing", _here(), -4.0)

# --- The prompt and the keys ----------------------------------------------------------------------

## My open play at this table, or [].
func _mine(me: String, plays: Array) -> Array:
	for p: Array in plays:
		if str(p[1]) == me and (float(p[10]) < 0.0 or _ht < float(p[10])):
			return p
	return []

## Whether my hand may double now: two cards, not doubled, and the allowance and savings cover the same again.
func can_double(row: Array) -> bool:
	var n: Array = row[7]
	if cards_of(row).size() != 2 or (n.size() > TwentyOne.N_DOUBLED and int(n[TwentyOne.N_DOUBLED]) == 1):
		return false
	var stake := int(row[4])
	return (_left < 0 or _left >= stake) and (_savings < 0 or _savings >= stake)

## RC1: why my hand may not double now ("" when it may, or when the reason is not one of money: three cards, doubled).
func no_double_text(row: Array) -> String:
	var n: Array = row[7]
	if cards_of(row).size() != 2 or (n.size() > TwentyOne.N_DOUBLED and int(n[TwentyOne.N_DOUBLED]) == 1):
		return ""
	var stake := int(row[4])
	if _left >= 0 and _left < stake:
		return NO_DOUBLE_ALLOWANCE
	if _savings >= 0 and _savings < stake:
		return NO_DOUBLE_SAVINGS
	return ""

## RC1: on my turn, with say_no_double, why my hand may not double now; "" otherwise.
func no_double_now(me: String, plays: Array) -> String:
	var row := _mine(me, plays)
	if not say_no_double or row.is_empty() or not my_turn(row) or can_double(row):
		return ""
	return no_double_text(row)

func my_turn(row: Array) -> bool:
	return bay_state == "turn" and turn_id() == int(row[0]) and state_of(row) == TwentyOne.ON_TURN

## The prompt: in the call the count, on my turn the bust chance and the keys, else what my hand waits for.
func prompt(me: String, plays: Array) -> String:
	var row := _mine(me, plays)
	if row.is_empty():
		return ""
	if bay_state == "call":
		return "DEAL IN %d" % maxi(1, ceili(TwentyOne.f_of(cfg, "call", TwentyOne.CALL) - (_ht - bay_since)))
	if my_turn(row):
		var keys := "F  HIT    E  STAND" + ("    HOLD F  DOUBLE" if can_double(row) else "")
		# My total first, in the HUD's crisp text, whatever the tile looks like from where I stand.
		return total_text(cards_of(row)) + "  " + bust_text(cards_of(row), seen_cards(plays)) + "    " + keys
	if TwentyOne.hard(cards_of(row)) > 21:
		return "BUST"
	if bay_state == "deal":
		return "DEALING"
	if state_of(row) == TwentyOne.WAIT:
		return "WAIT FOR YOUR TURN"
	# Stood while friends still play: the dealer has not begun.
	if bay_state == "turn":
		return "WAIT"
	return "DEALER'S TURN"

## On my turn: F hits (carrying the cards I see), E stands, F held doubles when it is offered. Nothing otherwise.
func request(key: StringName, me: String, plays: Array) -> Array:
	var row := _mine(me, plays)
	if row.is_empty() or not my_turn(row):
		return []
	match key:
		&"use":
			return ["act", TwentyOne.ACT_HIT + cards_of(row).size()]
		&"alt":
			return ["act", TwentyOne.ACT_STAND]
		&"hold":
			return ["act", TwentyOne.ACT_DOUBLE] if can_double(row) else []
	return []

func uses_hold() -> bool:
	return true

## Stakes are closed from the deal until the table clears.
func stakes_closed() -> bool:
	return bay_state in ["deal", "turn", "dealer", "done"]

## A fifth player at a table of four.
func full_text() -> String:
	return "TABLE FULL"

func closed_text() -> String:
	return "WAIT FOR THE NEXT HAND."

## The names on the seats' plates show who is in, so the plate prints no IN PLAY lines.
func shows_riders() -> bool:
	return true

## What a player's hand came to, for the line their result gets ("19 BEATS 18"); "" when closed early or not known.
func landed_for(e: Dictionary) -> String:
	if str(e.get("closed", "")) != "" or str(e.get("how", "")) == "refund":
		return ""
	for p: Array in _plays:
		if int(p[0]) == int(e.get("play", -1)):
			return landed_words(str(e.get("line", "")), cards_of(p), dealer_cards())
	return ""

static func landed_words(line: String, cards: Array, dealer: Array) -> String:
	var p := TwentyOne.best(cards)
	var d := TwentyOne.best(dealer)
	match line:
		"bust":
			return "BUST AT %d" % TwentyOne.hard(cards)
		"natural":
			return "NATURAL 21"
		"win":
			return "DEALER BUST AT %d" % d if d > 21 else "%d BEATS %d" % [p, d]
		"push":
			return "%d TIES %d" % [p, d]
		"lose":
			return "DEALER NATURAL" if TwentyOne.is_natural(dealer.slice(0, 2)) else "%d LOSES TO %d" % [p, d]
	return ""
