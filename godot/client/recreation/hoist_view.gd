# THE HOIST on screen (HS1; sim/recreation/hoist.gd is its rules): on the room's east wall a tall iron frame over a dark
# well with a curb, a crate on a chain, six notches up the right-hand post with what each pays and the chance of a slip on
# the haul up to it, a winch on the left-hand post that turns as the crate goes, a tag in each rider's own colour on the chain, and a red lamp that burns while letting go is shut.
#
# Every screen draws the same hoist from the host's block and the host's clock, nothing else: how high the crate hangs is
# a pure function of the bay's state, since when, and its notch (foot_at), so a screen that joins late draws it where it is.
# A haul moves nothing before the host's block says climb or slip: in the call and after it the chain only shivers, the
# same for both, and the first moments of a slip are the first moments of a climb.
#
# What each thing means, one meaning each: the crate's height is the notch; the bright label is the notch the crate is
# at, the one E would be paid; the bright odds over it are the next haul's, the one F
# would start; tags on the chain ride, tags on a peg let go there, and mine is the big one;
# the red lamp blinks while the time to let go runs out and burns while it is too late. Words: "X1.5" at each notch,
# "1 IN 3" between two, "SLIPS 1 IN 3" on the bright one, and the prompt.
#
# The models are the lead's (assets/props/hoist: frame, crate, link, tag, pit, winch); a plain piece made here stands in for a
# missing file. They are made like the prison's, their back at z = 0 and their front to +z; here the room is to -z, so
# what has a front is turned round.
#
# Sounds (all files the game already has): a haul and the ratchet of the climb recreation/payroll/lever.wav and stop.wav; the
# call's ticks stop.wav; a slip dangers/grabber/let_go.wav; the crash dangers/grabber/clang.wav, low, over orderly/thud.ogg;
# a let go paid recreation/payroll/pay.wav; the top recreation/payroll/big.wav; a let go too late lift/refused.ogg, quietly.
extends "res://client/recreation/machine_view.gd"

const Hoist = preload("res://sim/recreation/hoist.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const ModelBatch = preload("res://client/model_batch.gd")

const DIR := "res://assets/props/hoist/"

# --- The frame (metres, in the view's frame: the origin on the floor at the bay's back wall, -Z into the room; +X is the
# player's left as they face the bay, so the right-hand post is at -X).
const FRAME_W := 1.9
const FRAME_H := 2.75
const FRAME_D := 0.9
const POST := 0.08
const POST_X := -(FRAME_W * 0.5 - POST * 0.5)
## The crate hangs here, between the frame's front and back beams.
const CRATE_Z := -0.47
const CRATE := Vector3(0.62, 0.55, 0.62)
## Where the crate's foot is at each notch, and at rest (sunk behind the pit's curb).
const HEIGHTS: Array[float] = [0.55, 0.90, 1.25, 1.60, 1.95, 2.30]
const REST := -0.15
const LINK := 0.10
## The winch an F hauls with: the middle of its shaft, which lies along z, on the left-hand post. It turns once round for
## every TURN_M the crate goes (a notch), from the crate's own height and nothing else (turn_of).
const WINCH_AT := Vector3(0.66, 1.02, -0.47)
const TURN_M := 0.35
## The chain comes out of the ceiling here: at the top notch the crate's hook is higher than the frame.
const CHAIN_TOP := 3.17
## A slip begins as a climb does for this long, then the crate falls.
const SLIP_LIFT := 0.35
## Once nobody is on, the crate hangs this long before it comes down.
const DOWN_HOLD := 1.0
const TICK := 1.0
const RATCHET := 0.4

# --- The labels, on brackets outside the right-hand post, and the tags.
## (In front of the post, not beside it: further back, the post hid the left of every label from the staking spot.)
const LABEL_X := -1.25
const LABEL_Z := -0.935
const LABEL_PX := 0.0062
const LABEL_SIZE := Vector2i(90, 23)
## The odds stand between the notches, on the way up to the next: under a notch's pay, a lit "1 IN 4" read as the chance
## still to come, when it was the chance just taken.
const ODDS_SIZE := Vector2i(90, 18)
const ODDS_DROP := 0.142
const ODDS_GROUND := Color(0.11, 0.14, 0.12)
const ODDS_LIT := Color(0.98, 0.66, 0.2)
## The next haul's odds are a longer board over the plain one, and the only one with a word: bare, "1 IN 2" by "X8" read as
## the chance to win. Its left edge stands where the plain ones' does.
const NEXT_SIZE := Vector2i(164, 18)
const NEXT_WORD := "SLIPS "
const LABEL_LIT := 0.75
const LABEL_DULL := 0.12
const MINE := 1.35
const PEG := 0.43
const PEG_STEP := 0.05
## The eight seats' tags: far apart in hue, and none the lamp's red.
const TAGS: Array[Color] = [Color(0.95, 0.93, 0.86), Color(0.96, 0.78, 0.12), Color(0.2, 0.45, 0.95), Color(0.2, 0.72, 0.3),
	Color(0.96, 0.45, 0.08), Color(0.62, 0.3, 0.85), Color(0.15, 0.8, 0.85), Color(0.95, 0.5, 0.72)]

const IRON := Color(0.24, 0.26, 0.26)
const STEEL := Color(0.44, 0.48, 0.49)
const WOOD := Color(0.42, 0.31, 0.19)
const DARK := Color(0.02, 0.02, 0.02)
const BRASS := Color(0.72, 0.56, 0.28)
const CREAM := Color(0.86, 0.84, 0.74)
const INK := Color(0.1, 0.12, 0.1)
const LAMP_OFF := Color(0.22, 0.05, 0.04)
const LAMP_ON := Color(1.0, 0.16, 0.08)
## The lamp, on the inner side of the right-hand post between two pegs, by the crate: over the frame's head, where it
## first was, nobody at the staking spot saw it.
const LAMP_AT := Vector3(-0.79, 1.47, -0.885)
const LAMP_R := 0.055
## So long before everyone is let go for want of a haul the lamp blinks, quicker than in a call.
const IDLE_WARN := 3.0

const SOUNDS := {
	"lever": "res://assets/sfx/recreation/payroll/lever.wav",
	"stop": "res://assets/sfx/recreation/payroll/stop.wav",
	"pay": "res://assets/sfx/recreation/payroll/pay.wav",
	"big": "res://assets/sfx/recreation/payroll/big.wav",
	"run": "res://assets/sfx/dangers/grabber/let_go.wav",
	"crash": "res://assets/sfx/dangers/grabber/clang.wav",
	"thud": "res://assets/sfx/orderly/thud.ogg",
	"shut": "res://assets/sfx/lift/refused.ogg",
}
## The crash is the loudest thing here: this far under the clang's own level, which is about the voice's.
const CRASH_DB := -3.0

var cfg: Dictionary = {}
## The crate, by its hook, with the chain and the riders' tags on it.
var crate: Node3D
var chain: MultiMeshInstance3D
var winch: Node3D
var lamp: MeshInstance3D
var labels: Array[MeshInstance3D] = []
var odds: Array[MeshInstance3D] = []
## The bright board, and the haul it is for (0: none).
var next_odds: MeshInstance3D
var next_haul := 0
var tags: Array[MeshInstance3D] = []
var _tag_mats: Array[Material] = []
var _tag_mine: Array[Material] = []
var _label_dull: Array[Material] = []
var _label_lit: Array[Material] = []
var _next_mats: Array[Material] = []
var _lamp_off: Material
var _lamp_on: Material

## What this screen shows now: the bay's state and since when, the notch the crate is at, how high its foot is, whether
## the call runs, whether the red lamp burns, and each seat's code.
var bay_state := "idle"
var bay_since := 0.0
var notch := 0
var foot := REST
var calling := false
var lamp_lit := false
var hung: Array[int] = []
var _me := ""
var _ht := 0.0
var _heard := {}
var _streams := {}
## A let go asked for and not yet answered (the play and the notch, and when), so a second press sends nothing.
var _asked := ""
var _asked_ms := 0

func build(_bay_rec: Array, ctx: Dictionary) -> void:
	cfg = ctx.get("cfg", {})
	var turned := Basis(Vector3.UP, PI)
	for what: String in ["frame", "pit"]:
		var piece := _piece(what)
		piece.transform = Transform3D(turned, Vector3.ZERO)
		add_child(piece)
	crate = Node3D.new()
	crate.name = "CrateHook"
	add_child(crate)
	var box := _piece("crate")
	box.transform = Transform3D(turned, Vector3.ZERO)
	crate.add_child(box)
	winch = _piece("winch")
	add_child(winch)
	_build_chain()
	_build_labels()
	_build_tags()
	_lamp_off = Level.prop_material(LAMP_OFF)
	_lamp_on = Level.prop_material(LAMP_ON, null, false, 0.0, 1.6)
	_box(self, Vector3(0.15, 0.13, 0.04), LAMP_AT + Vector3(0, 0, 0.02), IRON)
	lamp = _box(self, Vector3.ONE, LAMP_AT, LAMP_OFF)
	var ball := SphereMesh.new()
	ball.radius = LAMP_R
	ball.height = LAMP_R * 2.0
	ball.radial_segments = 14
	ball.rings = 7
	lamp.mesh = ball
	lamp.name = "ShutLamp"
	for s: String in SOUNDS:
		if ResourceLoader.exists(SOUNDS[s]):
			_streams[s] = load(SOUNDS[s])

# --- Building ------------------------------------------------------------------------------------

func _box(parent: Node3D, size: Vector3, centre: Vector3, colour: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Level.prop_material(colour)
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Many boxes ([size, centre]) of one colour, drawn as one.
func _boxes(name_: String, list: Array, colour: Color) -> void:
	var st := SurfaceTool.new()
	for b: Array in list:
		var bm := BoxMesh.new()
		bm.size = b[0]
		st.append_from(bm, 0, Transform3D(Basis.IDENTITY, b[1]))
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	mi.material_override = Level.prop_material(colour)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## One of the lead's pieces, or a plain one in its place.
func _piece(what: String) -> Node3D:
	var path := DIR + what + ".glb"
	var n := Node3D.new()
	n.name = what.capitalize()
	if ResourceLoader.exists(path):
		var made: Array = ModelBatch.model(path)
		var mi := MeshInstance3D.new()
		mi.mesh = made[0]
		mi.material_override = Level.prop_material(Color.WHITE, made[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		return n
	for p: Array in _stand_in(what):
		_box(n, p[0], p[1], p[2])
	return n

## The plain pieces: [size, centre, colour], the front to +z as the lead's models.
static func _stand_in(what: String) -> Array:
	var out: Array = []
	match what:
		"frame":
			for x: float in [-1.0, 1.0]:
				for z: float in [POST * 0.5, FRAME_D - POST * 0.5]:
					out.append([Vector3(POST, FRAME_H, POST), Vector3(x * -POST_X, FRAME_H * 0.5, z), IRON])
				out.append([Vector3(POST, POST, FRAME_D), Vector3(x * -POST_X, FRAME_H - POST * 0.5, FRAME_D * 0.5), IRON])
			for z: float in [POST * 0.5, FRAME_D - POST * 0.5]:
				out.append([Vector3(FRAME_W, POST, POST), Vector3(0, FRAME_H - POST * 0.5, z), IRON])
			for h: float in HEIGHTS:
				out.append([Vector3(POST + 0.03, 0.03, 0.03), Vector3(-POST_X, h, FRAME_D), BRASS])
		"pit":
			out.append([Vector3(0.86, 0.01, 0.8), Vector3(0, 0.005, -CRATE_Z), DARK])
			for s: float in [-1.0, 1.0]:
				out.append([Vector3(0.08, 0.1, 0.84), Vector3(s * 0.44, 0.05, -CRATE_Z), STEEL])
				out.append([Vector3(0.8, 0.1, 0.06), Vector3(0, 0.05, -CRATE_Z + s * 0.39), STEEL])
		"winch":
			out.append([Vector3(0.08, 0.08, 0.9), Vector3(0, 0, 0.1), STEEL])
			out.append([Vector3(0.05, 0.2, 0.05), Vector3(0, 0.1, 0.55), IRON])
		"crate":
			out.append([CRATE, Vector3(0, -CRATE.y * 0.5, 0), WOOD])
			for y: float in [-0.05, -CRATE.y + 0.05]:
				out.append([Vector3(CRATE.x + 0.02, 0.05, CRATE.z + 0.02), Vector3(0, y, 0), IRON])
	return out

## The chain, from the crate's hook up into the ceiling: the links go up and down with the crate.
func _build_chain() -> void:
	var path := DIR + "link.glb"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mat: Material
	if ResourceLoader.exists(path):
		var made: Array = ModelBatch.model(path)
		mm.mesh = made[0]
		mat = Level.prop_material(Color.WHITE, made[1])
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, LINK + 0.02, 0.016)
		mm.mesh = bm
		mat = Level.prop_material(STEEL)
	mm.instance_count = ceili((CHAIN_TOP - REST - CRATE.y) / LINK)
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI * 0.5 * float(i % 2)), Vector3(0, LINK * (float(i) + 0.5), 0)))
	chain = MultiMeshInstance3D.new()
	chain.name = "Chain"
	chain.multimesh = mm
	chain.material_override = mat
	chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crate.add_child(chain)

## How many links show with the crate's hook at `hook`: none goes through the ceiling.
static func links_at(hook: float) -> int:
	return maxi(0, floori((CHAIN_TOP - hook) / LINK + 1e-4))

## A board's picture: `text` in the middle, at `scale`.
static func _board_image(text: String, size: Vector2i, scale: int, ground: Color, ink: Color) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(CREAM.darkened(0.45))
	img.fill_rect(Rect2i(1, 1, size.x - 2, size.y - 2), ground)
	PixelFont.blit(img, text, Vector2i((size.x - PixelFont.width(text) * scale) / 2, (size.y - 7 * scale) / 2), ink, Vector2i(scale, scale))
	img.generate_mipmaps()
	return img

## Notch `k`'s label, at the notch: what it pays.
static func label_image(c: Dictionary, k: int) -> Image:
	return _board_image(Hoist.pay_text(c, k), LABEL_SIZE, 3, CREAM, INK)

## The board between notch `k` - 1 and `k`: the chance of a slip on that haul.
static func odds_image(c: Dictionary, k: int) -> Image:
	return _board_image(Hoist.odds_text(c, k), ODDS_SIZE, 2, ODDS_GROUND, CREAM)

## The bright board, over the odds of the haul to come: what they are odds of.
static func next_text(c: Dictionary, k: int) -> String:
	return NEXT_WORD + Hoist.odds_text(c, k)

static func next_image(c: Dictionary, k: int) -> Image:
	return _board_image(next_text(c, k), NEXT_SIZE, 2, ODDS_LIT, INK)

func _board(what: String, img: Image, at: Vector3) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(img.get_size()) * LABEL_PX
	var mi := MeshInstance3D.new()
	mi.name = what
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation = Vector3(0, PI, 0)
	add_child(mi)
	return mi

func _build_labels() -> void:
	var boards: Array = []
	var pegs: Array = []
	for k in range(1, Hoist.top(cfg) + 1):
		var h := HEIGHTS[k - 1]
		for b: Array in [[LABEL_SIZE, h], [ODDS_SIZE, h - ODDS_DROP]]:
			var size := Vector2(b[0] as Vector2i) * LABEL_PX
			boards.append([Vector3(size.x + 0.02, size.y + 0.02, 0.015), Vector3(LABEL_X, float(b[1]), LABEL_Z + 0.012)])
			boards.append([Vector3(0.12, 0.03, 0.03), Vector3(POST_X - 0.06, float(b[1]), LABEL_Z + 0.02)])
		var pay := label_image(cfg, k)
		var tex := ImageTexture.create_from_image(pay)
		_label_dull.append(Level.prop_material(Color.WHITE, tex, false, 0.0, LABEL_DULL))
		_label_lit.append(Level.prop_material(Color.WHITE, tex, false, 0.0, LABEL_LIT))
		labels.append(_board("Notch%d" % k, pay, Vector3(LABEL_X, h, LABEL_Z)))
		labels[-1].material_override = _label_dull[-1]
		var chance := odds_image(cfg, k)
		odds.append(_board("Odds%d" % k, chance, Vector3(LABEL_X, h - ODDS_DROP, LABEL_Z)))
		odds[-1].material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(chance), false, 0.0, LABEL_DULL)
		var bright := next_image(cfg, k)
		_next_mats.append(Level.prop_material(Color.WHITE, ImageTexture.create_from_image(bright), false, 0.0, LABEL_LIT))
		if next_odds == null:
			next_odds = _board("NextOdds", bright, Vector3.ZERO)
			next_odds.visible = false
		# The peg a tag is hung on when its rider lets go here, from the post in towards the crate, and short of the
		# pointer at the crate's foot, which passes here.
		pegs.append([Vector3(PEG, 0.014, 0.014), Vector3(POST_X + POST * 0.5 + PEG * 0.5, h + 0.1, -FRAME_D + POST)])
	_boxes("Boards", boards, IRON)
	_boxes("Pegs", pegs, BRASS)

func _build_tags() -> void:
	var path := DIR + "tag.glb"
	var made: Array = ModelBatch.model(path) if ResourceLoader.exists(path) else []
	for i in Hoist.SEATS:
		var mi := MeshInstance3D.new()
		mi.name = "Tag%d" % i
		if made.is_empty():
			# A plain tag, its hole at the origin.
			var st := SurfaceTool.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.06, 0.1, 0.008)
			st.append_from(bm, 0, Transform3D(Basis.IDENTITY, Vector3(0, -0.04, 0)))
			mi.mesh = st.commit()
		else:
			mi.mesh = made[0]
		var tex: Texture2D = null if made.is_empty() else made[1]
		_tag_mats.append(Level.prop_material(TAGS[i], tex, false, 0.0, 0.3))
		_tag_mine.append(Level.prop_material(TAGS[i], tex, false, 0.0, 0.7))
		mi.material_override = _tag_mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		tags.append(mi)

# --- Every frame --------------------------------------------------------------------------------

static func height_of(k: int) -> float:
	return REST if k <= 0 else HEIGHTS[clampi(k, 1, HEIGHTS.size()) - 1]

static func _ease(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)

## How high the crate's foot is at host time `ht`: from the bay's state, since when, and the notch, and nothing else.
static func foot_at(c: Dictionary, state: String, since: float, k: int, ht: float) -> float:
	var tau := maxf(0.0, ht - since)
	match state:
		"climb":
			var climb := maxf(0.001, Hoist.seconds(c, "climb"))
			return lerpf(height_of(k - 1), height_of(k), _ease(tau / climb))
		"slip":
			var climb := maxf(0.001, Hoist.seconds(c, "climb"))
			var lift := func(x: float) -> float: return lerpf(height_of(k), height_of(k + 1), _ease(x / climb))
			if tau <= SLIP_LIFT:
				return lift.call(tau)
			var fall := maxf(0.001, Hoist.seconds(c, "fall") - SLIP_LIFT)
			var f := clampf((tau - SLIP_LIFT) / fall, 0.0, 1.0)
			return lerpf(lift.call(SLIP_LIFT), REST, f * f)
		"down":
			var run := maxf(0.001, Hoist.seconds(c, "down") - DOWN_HOLD)
			return lerpf(height_of(k), REST, _ease((tau - DOWN_HOLD) / run))
		"idle":
			return REST
	return height_of(k)

## How far round the winch is with the crate's foot at `at`: up, its grip goes over the top towards the crate; a fall
## spins it back as fast as the crate falls.
static func turn_of(at: float) -> float:
	return TAU * (at - REST) / TURN_M

func frame(bay_rec: Array, plays: Array, ht: float, _delta: float) -> void:
	if crate == null:
		return
	var n: Array = bay_rec[4] if bay_rec.size() > 4 else []
	bay_state = str(bay_rec[2])
	bay_since = float(bay_rec[3])
	_ht = ht
	notch = int(n[Hoist.B_NOTCH]) if not n.is_empty() else 0
	foot = foot_at(cfg, bay_state, bay_since, notch, ht)
	calling = bay_state == "call" and ht < bay_since + Hoist.seconds(cfg, "call")
	lamp_lit = lamp_now()
	_set_mat(lamp, _lamp_on if lamp_lit else _lamp_off)
	# The label of the notch the crate is at, for as long as E is paid it.
	var at := notch if bay_state == "up" or calling or (bay_state == "down" and ht < bay_since + DOWN_HOLD) else 0
	for i in labels.size():
		_set_mat(labels[i], _label_lit[i] if i + 1 == at else _label_dull[i])
	# The odds of the haul an F would start, or has started: from the notch the crate hangs at to the next.
	next_haul = 1 if bay_state == "idle" else (notch + 1 if bay_state in ["up", "call", "shut"] and notch < odds.size() else 0)
	next_odds.visible = next_haul > 0
	if next_haul > 0:
		_set_mat(next_odds, _next_mats[next_haul - 1])
		next_odds.position = Vector3(LABEL_X - (NEXT_SIZE.x - ODDS_SIZE.x) * 0.5 * LABEL_PX, HEIGHTS[next_haul - 1] - ODDS_DROP, LABEL_Z - 0.003)
	var hook := foot + CRATE.y
	crate.position = Vector3(0, hook, CRATE_Z)
	winch.transform = Transform3D(Basis(Vector3.BACK, turn_of(foot)) * Basis(Vector3.UP, PI), WINCH_AT)
	# The loaded chain shivers from an F to the draw, the same whatever comes.
	crate.rotation.z = 0.012 * sin((ht - bay_since) * 22.0) if bay_state in ["call", "shut"] else 0.0
	chain.multimesh.visible_instance_count = mini(links_at(hook), chain.multimesh.instance_count)
	_place_tags(n, plays)
	_sounds(ht)

static func _set_mat(mi: MeshInstance3D, m: Material) -> void:
	if mi.material_override != m:
		mi.material_override = m

## Whether the red lamp burns at this moment: in a call it blinks with the ticks (half a second lit, half dark); from the
## call's end until the crate hangs again it burns; before everyone is let go for want of a haul it blinks twice as quick.
func lamp_now() -> bool:
	var tau := _ht - bay_since
	if calling:
		return fposmod(tau, TICK) < TICK * 0.5
	if bay_state == "up":
		return tau >= Hoist.seconds(cfg, "idle") - IDLE_WARN and fposmod(tau, TICK * 0.5) < TICK * 0.25
	return bay_state in ["call", "shut", "climb", "slip"]

## Where a tag hangs: riding (and slipped), in two columns up the chain over the crate, the upper ones in front, and the
## topmost still under the ceiling's collar at the top notch; let go at notch `code`, in a row on that notch's peg, by
## seat, from its inner end (by the post they were lost behind the frame).
func tag_place(code: int, seat: int) -> Vector3:
	if code == Hoist.RIDING or code == Hoist.SLIPPED:
		return crate.transform * Vector3(-0.045 if seat % 2 == 0 else 0.045, 0.12 + 0.045 * float(seat / 2), -0.03 - 0.0125 * float(seat / 2))
	return Vector3(POST_X + POST * 0.5 + PEG - 0.045 - PEG_STEP * float(seat), HEIGHTS[code - 1] + 0.1, -FRAME_D + POST - 0.015 - 0.011 * float(seat % 2))

func _place_tags(n: Array, plays: Array) -> void:
	var mine := -1
	for p: Array in plays:
		if str(p[1]) == _me and not (p[7] as Array).is_empty():
			mine = int(p[7][0])
	hung = []
	for i in tags.size():
		var code := int(n[Hoist.B_SEATS + i]) if n.size() > Hoist.B_SEATS + i else Hoist.NONE
		hung.append(code)
		tags[i].visible = code != Hoist.NONE
		if code == Hoist.NONE:
			continue
		tags[i].position = tag_place(code, i)
		tags[i].rotation = Vector3(0, PI, 0)
		tags[i].scale = Vector3.ONE * (MINE if i == mine else 1.0)
		_set_mat(tags[i], _tag_mine[i] if i == mine else _tag_mats[i])

func set_me(id: String) -> void:
	_me = id

# --- Sound ---------------------------------------------------------------------------------------

func _cue(name_: String, trim_db := 0.0, pitch := 1.0) -> void:
	if not is_inside_tree() or not _streams.has(name_):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[name_]
	p.bus = &"Effects"
	p.volume_db = Sfx.BASE_DB + clampf(trim_db, -18.0, 0.0)
	p.max_db = 0.0
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.pitch_scale = pitch
	add_child(p)
	p.position = Vector3(0, 1.4, CRATE_Z)
	p.finished.connect(p.queue_free)
	p.play()

## Once per moment of the bay's own clock, and not at all on a screen that comes to it more than half a second late.
func _once(key: String, at_t: float) -> bool:
	if _ht < at_t or _ht > at_t + 0.5:
		return false
	var full := "%s:%.3f" % [key, at_t]
	if _heard.has(full):
		return false
	if _heard.size() > 64:
		_heard.clear()
	_heard[full] = true
	return true

func _sounds(ht: float) -> void:
	var tau := ht - bay_since
	match bay_state:
		"call":
			var k := floori(tau / TICK)
			if calling and k >= 0 and _once("tick", bay_since + TICK * float(k)):
				_cue("lever" if k == 0 else "stop", -6.0, 1.0 if k == 0 else 1.4)
		"climb":
			var k := floori(tau / RATCHET)
			if tau < Hoist.seconds(cfg, "climb") and k >= 0 and _once("ratchet", bay_since + RATCHET * float(k)):
				_cue("stop", -4.0, 0.8)
		"slip":
			# The ear learns no more than the eye: the first ratchet of a climb.
			if _once("ratchet", bay_since):
				_cue("stop", -4.0, 0.8)
			if _once("run", bay_since + SLIP_LIFT):
				_cue("run", -4.0)
			if _once("crash", bay_since + Hoist.seconds(cfg, "fall")):
				_cue("crash", CRASH_DB, 0.75)
				_cue("thud")

func event(e: Dictionary, _ht_: float) -> void:
	match str(e.get("type", "")):
		"recCue":
			if str(e.get("cue", "")) == String(Hoist.CUE_SHUT):
				_cue("shut", -10.0)
		"recSettled":
			if int(e.get("pay", 0)) > 0 and str(e.get("how", "")) == "paid":
				var best := str(e.get("line", "")) == Hoist.line_of(Hoist.top(cfg))
				_cue("big" if best else "pay", 0.0 if best else -4.0)

# --- The prompt and the keys ----------------------------------------------------------------------

## My stake still riding (undecided) at this bay, or [].
static func _mine(me: String, plays: Array) -> Array:
	for p: Array in plays:
		if str(p[1]) == me and str(p[8]) == "" and float(p[10]) < 0.0:
			return p
	return []

func prompt(me: String, plays: Array) -> String:
	if _mine(me, plays).is_empty():
		return ""
	return prompt_for(bay_state, notch, calling)

static func prompt_for(state: String, k: int, in_call: bool) -> String:
	if state == "idle":
		return "F  HAUL"
	if state == "up":
		return "F  HAUL    E  LET GO"
	return "E  LET GO" if in_call and k > 0 else ""

## F hauls, held or tapped; E lets go. Each carries the notch this screen shows, so the host takes it for that haul only.
func request(key: StringName, me: String, plays: Array) -> Array:
	var row := _mine(me, plays)
	if row.is_empty():
		return []
	if key == &"use" or key == &"hold":
		return ["act", Hoist.ACT_HAUL + notch] if bay_state in ["idle", "up"] else []
	if key == &"alt" and notch > 0 and (bay_state == "up" or calling):
		var what := "%d:%d" % [int(row[0]), notch]
		if what == _asked and Time.get_ticks_msec() - _asked_ms < 1000:
			return []
		_asked = what
		_asked_ms = Time.get_ticks_msec()
		return ["act", Hoist.ACT_LET + notch]
	return []

## The tags show who is on, so the plate prints no IN PLAY lines.
func shows_riders() -> bool:
	return true

## Stakes are open in the pit and through the first call.
func stakes_closed() -> bool:
	return bay_state != "idle" and not (calling and notch == 0)

func closed_text() -> String:
	return "WAIT FOR THE CRATE."

func full_text() -> String:
	return "HOIST FULL."
