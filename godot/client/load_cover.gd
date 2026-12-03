# LOAD1: the stand-by card shown while a floor loads where nothing else hides it (the first floor of a run, a floor
# picked from the host's list or the solo picker, a host's move): the tape's blue screen with its yellow type,
# tracking noise rolling down, STAND BY and the floor's number (four words at most). It lifts with a tape cut as soon
# as the floor's warm-up (client/warm_up.gd) is done, never before MIN_S (so it does not flash), never after CAP_S.
# A floor reached by riding the lift gets no card: the closed doors hide the load.
# It is up ONLY while the rules hold everyone in the car behind shut doors (allowed(): phase arriving or riding),
# so nothing on the floor can reach the player while it is up; the moment that stops being true it is gone, cut or
# not. It catches no mouse and no key. With the tape effects turned off in the settings it is plain black.
extends Control

const TapeSymbols = preload("res://client/tape_symbols.gd")

## Shortest and longest time up, and the cut's length, in seconds.
const MIN_S := 0.5
const CAP_S := 3.0
const CUT_S := 0.15
const W := 480.0
const H := 270.0

## "off", "up" or "cut" (the tape cut, still covering).
var state := "off"
var shown_at := 0.0
var cut_at := 0.0
## The lines on the card.
var lines: PackedStringArray = []
## Whether the card has the tape look (false: plain black).
var tape := true
var _sub: SubViewport
var _card: Control
var _screen: TextureRect
var _mat: ShaderMaterial
var _black: ColorRect

## Whether the cover may be up: only while the rules hold the crew in the closed car (the doors shut on arrival or on
## a ride) or no run is drawn yet. Everything else (doors open, the car gone, boarding, the end) is never covered.
static func allowed(phase: String, in_run: bool) -> bool:
	if not in_run:
		return true
	return phase == "arriving" or phase == "riding"

## The card's words for a floor: STAND BY and the floor as the lift's panel names it (the prison: no number).
static func words_for(depth: int, place: String) -> PackedStringArray:
	if place == "prison" or depth <= 0:
		return PackedStringArray(["STAND BY"])
	return PackedStringArray(["STAND BY", "FLOOR %d" % depth])

## Whether the card covers the picture this frame (up or cutting).
func covering() -> bool:
	return state != "off"

## Put the card up (if it may be up now).
func raise(now: float, words: PackedStringArray, may: bool) -> void:
	if not may:
		return
	lines = words
	if state != "up":
		shown_at = now
	state = "up"
	_sync()

## Drop it at once (a run left, a screen changed).
func drop() -> void:
	state = "off"
	_sync()

## One frame: `may` is allowed() now, `work_left` whether the warm-up still has something to draw.
func tick(now: float, may: bool, work_left: bool) -> void:
	match state:
		"up":
			if not may:
				state = "off"
			elif (not work_left and now - shown_at >= MIN_S) or now - shown_at >= CAP_S:
				state = "cut"
				cut_at = now
		"cut":
			if not may or now - cut_at >= CUT_S:
				state = "off"
	_sync()
	if state != "off" and _mat != null:
		_mat.set_shader_parameter("clock", now)
		var k := clampf((now - cut_at) / CUT_S, 0.0, 1.0) if state == "cut" else 0.0
		_mat.set_shader_parameter("tear", 0.25 + 0.75 * k if state == "cut" else 0.0)
		_mat.set_shader_parameter("jitter", 6.0 * k)
		_mat.set_shader_parameter("band", fposmod(now * 0.35, 1.3) - 0.15)
		_card.queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(false)
	set_process_unhandled_input(false)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_black)
	_sub = SubViewport.new()
	_sub.size = Vector2i(int(W), int(H))
	_sub.disable_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sub)
	_card = Card.new()
	_card.set("cover", self)
	_card.size = Vector2(W, H)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_child(_card)
	_screen = TextureRect.new()
	_screen.texture = _sub.get_texture()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://client/tape_vcr.gdshader")
	_screen.material = _mat
	add_child(_screen)
	_sync()

func _sync() -> void:
	visible = state != "off"
	# Its parent is not a Control (client/main.gd is a Node): it sizes itself to the window.
	if visible and is_inside_tree():
		position = Vector2.ZERO
		size = get_viewport_rect().size
	if _sub == null:
		return
	_black.visible = not tape
	_screen.visible = tape
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible and tape else SubViewport.UPDATE_DISABLED

## The card at the tape's 480x270: blue, the words in yellow, centred, in the tape's pixel type.
class Card extends Control:
	var cover: Object

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), TapeSymbols.BLUE)
		if cover == null:
			return
		var ls: PackedStringArray = cover.get("lines")
		var px := 3.0
		var gap := 6.0 * px
		var total := float(ls.size()) * 7.0 * px + float(maxi(ls.size() - 1, 0)) * gap
		var y := floorf((size.y - total) / 2.0)
		for l: String in ls:
			var w := float(PixelFont.width(l)) * px
			PixelFont.draw(self, l, Vector2(floorf((size.x - w) / 2.0), y), px, TapeSymbols.YELLOW)
			y += 7.0 * px + gap
