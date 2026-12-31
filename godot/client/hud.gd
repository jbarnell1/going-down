# What is drawn crisp over the tape picture, in the camcorder's pixel font: the on-screen display
# (PLAY, the tape counter, the value of the tapes held), the announcer's subtitles, the lift prompt,
# the black cut and the line of being taken, being down (the timer) and out, and the end screen. Like src/render/osd.ts,
# endScreen.ts, caughtFx.ts and the subtitles in src/game/announcer.ts.
class_name Hud
extends Control

const JUMP_MS := 900
const JUMP_BLINK_MS := 150
const Nerve = preload("res://sim/nerve.gd")
const FirstSteps = preload("res://client/first_steps.gd")
## Two-watcher Stillness (docs/floors/traits-and-hiding.md section 1, "What the screen shows"; T19a): the eye
## marks at the bottom of the picture. The owner has not yet said whether to show them: false hides them
## everywhere, and nothing else changes.
const EYE_MARKS := true

var start_sec := 1500
var t0 := 0
var tape_count := 0
var tape_value := 0.0
var _jump_at := -100000
var subtitle := ""
var prompt := ""
## K2X: rects a name tag is never drawn on (the lift terminal's panel while it is up; client/main.gd sets it, and with the
## terminal off it stays empty, so nothing changes). A tag there belongs to a crewmate the panel hides, so it is not drawn.
var tag_clear_rects: Array[Rect2] = []
var black := false
var went_down := false
var end_lines: Array = []      # [{text, strong}]
var center_note := ""
## The mouse is free on entering the run (the browser) or after the window lost it: one undimmed line, CLICK
## TO LOOK, where the controls menu used to show (findables-and-day.md section 2; Esc still shows the menu).
var click_to_look := false
var osd_on := true
var tape_text := ""
## The menu shown while the mouse is free (Esc, or before the first click): the controls.
## The game does not stop behind it; with friends in the run it cannot.
var menu_on := false
## EM1: the Esc menu's page (client/esc_menu.gd): the key list below is drawn only on its CONTROLS page ("controls",
## the default, also when the HUD is used alone).
var menu_page := "controls"
const MENU_ROWS: Array[Array] = [
	["W A S D", "WALK"],
	["SHIFT", "SPRINT"],
	["CTRL OR C", "CREEP"],
	["MOUSE", "LOOK"],
	["E", "INSTRUMENT OUT / AWAY"],
	["RIGHT MOUSE", "HOLD THE INSTRUMENT UP"],
	["F", "CALL / HOLD DOORS / PICK UP / SLEEP / HIDE"],
	["HOLD F BY A FRIEND", "HELP THEM UP"],
	# The four-slot inventory (S1, client/inventory_view.gd).
	["1 2 3 4 / WHEEL", "PICK WHAT YOU HOLD"],
	["G", "DROP WHAT YOU HOLD"],
	# The shop's items (S2, client/shop_view.gd): the left mouse button uses the one in your hand.
	["LEFT MOUSE", "USE WHAT YOU HOLD"],
	["F FACING A FRIEND", "GIVE THEM WHAT YOU HOLD"],
	["W IN A HIDE", "LEAN TO THE GAP"],
	["T", "TAPE LOOK ON / OFF"],
	["HOLD R", "EMOTE WHEEL: AIM, LET GO"],
	WHEEL_ROW,
	# HUD1: the camcorder's DISPLAY button: every count, rate and the nerve while held.
	["HOLD TAB", "DISPLAY: EVERY COUNT"],
	# TEXT2: the lift's card, no longer explained on the card itself.
	["Y / N", "LIFT DEAL: MAJORITY DECIDES"],
	["", "NO ANSWER IS A PASS"],
	["ESC", "THIS MENU"],
]
## The host's tools on the card (PT6), only where each works (client/main.gd _host_tools_hud): F6 in a game played
## alone; F8 in any game, live for the host ("host"), read-only for everyone else ("guest"), "" for none.
const F6_ROW: Array = ["F6", "JUMP TO A FLOOR"]
const F8_HOST_ROW: Array = ["F8", "HOST SETTINGS"]
const F8_GUEST_ROW: Array = ["F8", "SEE THE HOST'S SETTINGS"]
var f6_row := false
## MOVE3: Space hops, loudly: the row shows only while the room's jumping is on (client/main.gd _hops_on).
const HOP_ROW: Array = ["SPACE", "HOP. LOUD"]
var hop_row := false
## FT1: the lamp's key, in a run whose crew carries lamps, in place of the wheel's second row (client/main.gd).
const LAMP_ROW: Array = ["L", "LAMP"]
const WHEEL_ROW: Array = ["TAP R", "CLOSE THE WHEEL"]
var lamp_row := false
var f8_row := ""
## The menu's setting row: the announcer's hints (H; client/hints.gd, kept per player).
var hints_on := true
## The line under the menu (the start screen says how to go back instead).
var menu_foot := "CLICK TO PLAY"
## ES1b: the line under the card's title in a run: the game goes on behind the menu, alone or with friends, and the
## card says so (client/main.gd sets "" on the start screen, where there is no run).
const RUN_NOTE := "THE RUN DOES NOT PAUSE"
var menu_note := RUN_NOTE
## Name tags over other players: [{text, pos (window pixels, the text's bottom centre), alpha}].
var tags: Array = []
## The emote wheel: open, the labels clockwise from the top, the one aimed at (-1: none).
var wheel_on := false
var wheel_labels: Array = []
var wheel_sel := -1
## A short line under the prompt (the emote you just sent).
var note := ""
## The day loop. The bed count over the cell doors ("IN BED 1 OF 2", the lights-out countdown), drawn
## at the top; how far the bunk prompt's hold has got (0..1, or -1 for no bar); a big line in the middle
## ("LIGHTS OUT", "DAY 2"); black over the picture (0..1: lights out going to sleep).
var count_text := ""
var prompt_fill := -1.0
var big_note := ""
var fade := 0.0
## The Playroom (client/hide_view.gd): what started the count, under the count line; a line of what you
## can do here (F to hide, W to peek, LOWER IT); the health bar (0..100; below 0 not shown) with its
## rates printed beside it (North Star: the numbers are always printed).
var count_by := ""
var seek_note := ""
var health := -1.0
var health_rates := ""
## The viewer's host reading and four passive rates. Empty when the preview is off. NERVE3: 14 values with the arrow and
## the room's recovery (sim/run.gd nerve_view).
var nerve: Array = []
## NERVE3 (main.gd, by the floor): whether Nerve comes back here at all (not on the Ward, where it stands still), and
## whether it does for somebody alone (not on the Annex, where being alone itself takes from it).
var nerve_returns := true
var nerve_alone := true
## And whether anybody is there to rest by: a crewmate on their feet or down (nerve_crew is the first half only).
var nerve_friend := true
## The tuned Playroom (T15m): how angry the Minder is, 0..1 (below 0 not shown), the host's own number;
## what fills it, printed under it.
var anger := -1.0
var anger_rates := ""
## The party table (T15h, client/hide_view.gd party_warning): who is seated and that the lift leaves without
## them, on every screen while anyone is ("" none).
var party_note := ""
## The line under the prompt: who the car waits for, how soon its doors close, and on the Hanging Ward, whose call button
## has no panel, the floor quota's words (client/quota_view.gd); its tone ("count", "met", "refused").
var quota_line := ""
var quota_tone := ""
## Down first, then out (client/down_view.gd). Down: `down_head` non-empty says you are down (DR1, the owner on 20
## Nov: "Instead of text, float an O in the center of player screen that slowly runs out": its words are no longer
## drawn); how much of the time is left (0..1) is a red ring in the centre that empties clockwise from the top (below
## 0 not shown); a line of what can happen now, a second line (what you can do), and how far a heal has got (0..1, or
## -1 for none). Out: the screen goes dark and says so.
var down_head := ""
var down_left := -1.0
var down_line := ""
var down_line2 := ""
var down_heal := -1.0
var out_on := false
var out_lines: Array = []
## DV1: out and watching a crewmate (client/crew_watch.gd): the out screen's words in one line, red, near the top.
var watch_note := ""
## The eye marks (see EYE_MARKS), from the frame: {on (the resident is in your view), need (1 or 2), lit,
## all}, or {} for none. One mark per watcher needed; one lit per watcher the host counts, your own the frame
## you look; all lit, the row closes into a bar (it is held); one of two lit, the second pulses ("one more").
var eyes: Dictionary = {}
## The day quota (client/day_view.gd, FD3): the corner line under PLAY ("DAY 1650/2400"), "" for none, and
## whether it is met (then amber, "... MET").
var floor_quota_line := ""
## BC1 (client/job_view.gd): the floor's required job beside its pay, done or not, and what the crew has read of it: shown
## when it changes and while DISPLAY is held.
var job_line := ""
var job_done := false
var job_rows := PackedStringArray()
## BC2: a danger beside this player gives its warning now (client/main.gd warned): the list is not drawn over it.
var warned := false
var mark_line := ""
var floor_quota_met := false
## UX1: the floor line stays at full instead of fading (the practice floor, and a run's first floor until its first
## credit): the goal a new player has not yet met.
var floor_quota_keep := false
var day_line := ""
## G1: the Recreation Room's allowance while standing in the room ("RECREATION ALLOWANCE 40  LEFT 30", or the spent
## words; "" elsewhere): client/recreation/rec_view.gd hud_line. G2F: drawn steady at the top centre under the bed
## count (rec_line_at), off the odds plate's rows in the right of the picture.
var rec_line := ""
## G2F: at a bay of the Recreation Room the prompt sits on the low row (the inventory's note row: _prompt_y), clear of
## the drums, the result card and the plate; client/main.gd holds it back while that note shows.
var prompt_low := false
## The odds of losing an upgrade: only in the Hanging Ward's car (TX2; every other car has them on its own monitor).
var loss_rows := PackedStringArray()
var day_met := false
## The Tenant clock (client/tenant_clock.gd, TT1): its line, last in the corner stack under PLAY ("" for none), and
## whether it is in the warning colour (the last minute).
var tenant_line := ""
var tenant_warn := false
## LS1 (North Star B7; client/last_stand_view.gd): the spotlight's line, at the top, in the survivor's amber or the
## watchers' red ("" for none); and the wipe's scene (client/wipe_scene.gd): black bars top and bottom, nothing else.
var stand_line := ""
var stand_self := false
var letterbox := false

## HUD1 (the screen plan, stage 1, the owner's yes of 21 Nov: "Lift and tab, no keeping them on screen"): the counters
## show when they change and fade (client/hud_fade.gd); urgent ones stay. `display`: Tab (DISPLAY) is held, so every
## counter, every rate line and the nerve show at full. The values are never changed here, only how visible they are.
const HudFade = preload("res://client/hud_fade.gd")
var fades := HudFade.new()
var display := false
## The Tenant clock's moments (client/tenant_clock.gd TenantBeats): true while the line belongs on the glass (the
## doors, 5:00, 2:00, the last minute). True by default, so a clock that sets no beats (the Ward's) keeps showing.
var tenant_beat := true
var _tenant_beat_ms := -100000
## The place shown ("" none; client/main.gd sets the floor's depth): the tape's timecode shows on each arrival, then fades.
var place := ""
## How visible each managed element is this frame (plan()): floor, day, tenant, time, tape, nerve, anger.
var _a := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	t0 = Time.get_ticks_msec()

func set_seed(seed: String) -> void:
	# The counter starts part-way into the tape, picked from the seed (this is not the first recording).
	start_sec = 1500 + (hash(seed) & 0x7fffffff) % 4800

func set_tapes(count: int, value: float) -> void:
	if floor(value) > floor(tape_value):
		_jump_at = Time.get_ticks_msec()
	tape_count = count
	tape_value = value

func _process(_d: float) -> void:
	# Parented to a plain Node, so it follows the window itself.
	var want := get_viewport_rect().size
	if size != want:
		position = Vector2.ZERO
		size = want
	queue_redraw()

func _scale() -> float:
	return maxf(2.0, floor(size.y / 320.0))

var annex_forehead_note := false

## BC1: how long the crew's list of what was read stays up after something new is on it (ms).
const JOB_ROWS_MS := 7000

## HUD1: works out how visible each counter is at `now` (ms) and keeps it for the draw. Called once a frame by _draw;
## tests call it with their own times.
func plan(now: int) -> Dictionary:
	_a = {}
	_a["floor"] = fades.see("floor", floor_quota_line, now, floor_quota_keep, display) if floor_quota_line != "" else 0.0
	_a["job"] = fades.see("job", job_line, now, floor_quota_keep, display) if job_line != "" else 0.0
	_a["jobs"] = fades.see("jobs", job_rows, now, false, display, JOB_ROWS_MS) if not job_rows.is_empty() else 0.0
	if warned:
		_a["jobs"] = 0.0
	_a["day"] = fades.see("day", day_line, now, false, display) if day_line != "" else 0.0
	if tenant_beat or display:
		_tenant_beat_ms = now
	_a["tenant"] = HudFade.alpha(_tenant_beat_ms, now, false, 0) if tenant_line != "" else 0.0
	_a["time"] = fades.see("time", place, now, false, display)
	_a["tape"] = fades.see("tape", tape_text_of(), now, false, display) if tape_text_of() != "" else 0.0
	if nerve.is_empty():
		_a["nerve"] = 0.0
	else:
		_a["nerve"] = fades.see("nerve", ceili(float(nerve[0])) / 10, now, nerve_shaken() or nerve_drinking, display)
	# NERVE2: the hint shows for NERVE_HINT_MS from the moment you become shaken; the bar and SHAKEN stay.
	if not nerve.is_empty() and nerve_shaken():
		# NERVE3: back under the line while the bar still stands: the same time shaken goes on, its hint does not come again.
		if _calm_at >= 0 and now - _calm_at < NERVE_CALM_MS:
			_shaken_at = _shaken_before
		_calm_at = -1
		if _shaken_at < 0:
			_shaken_at = now
		_hint_on = now - _shaken_at < NERVE_HINT_MS
	else:
		if _shaken_at >= 0 and nerve.size() >= 14:
			_calm_at = now
			_shaken_before = _shaken_at
		_shaken_at = -1
		_hint_on = false
		# NERVE3: the bar that was up does not go in the moment SHAKEN does.
		if nerve.is_empty():
			_calm_at = -1
		elif _calm_at >= 0:
			_a["nerve"] = maxf(float(_a["nerve"]), HudFade.alpha(_calm_at, now, false, NERVE_CALM_MS))
	if anger < 0.0:
		_a["anger"] = 0.0
	else:
		_a["anger"] = fades.see("anger", roundi(anger * 20.0), now, anger >= 0.75 or count_text != "", display)
	return _a

## The tape value's words ("" for none), as drawn.
func tape_text_of() -> String:
	if tape_count > 0 or tape_value > 0.0:
		return "#x%d %04d" % [tape_count, int(floor(tape_value))]
	return ""

## HUD1: the words the managed parts of the HUD show at `now` (each line whose visibility is above zero), plus PLAY.
## Tests count them; the state command reports them.
func visible_lines(now: int) -> PackedStringArray:
	plan(now)
	var out := PackedStringArray()
	if osd_on:
		out.append("PLAY >")
		if float(_a["floor"]) > 0.01:
			out.append(floor_quota_line)
		if float(_a["job"]) > 0.01:
			out.append(job_line)
		if float(_a["jobs"]) > 0.01:
			out.append_array(job_rows)
		if float(_a["day"]) > 0.01:
			out.append(day_line)
		out.append_array(loss_rows)
		if rec_line != "":
			out.append(rec_line)
		if float(_a["tenant"]) > 0.01 and down_head == "" and not out_on:
			out.append(tenant_line)
		if float(_a["time"]) > 0.01:
			out.append("SP")
		if float(_a["tape"]) > 0.01:
			out.append(tape_text_of())
	if not nerve.is_empty() and float(_a["nerve"]) > 0.01:
		var nl := nerve_lines()
		out.append(nl[0])
		if display:
			out.append_array(nerve_drawn_lines().slice(1))
		elif nerve_hint() != "":
			out.append(nerve_hint())
	if anger >= 0.0 and float(_a["anger"]) > 0.01:
		out.append("ANGER")
		if display and anger_rates != "":
			out.append(anger_rates)
	if health >= 0.0:
		out.append("HEALTH")
		if display and health_rates != "":
			out.append(health_rates)
	return out

## A colour at `a` of its own alpha.
static func _fa(c: Color, a: float) -> Color:
	return Color(c, c.a * clampf(a, 0.0, 1.0))

## SM1: how long the last _draw took, in microseconds (the test channel's `perf` rows read it). Looks only.
var draw_us := 0

func _draw() -> void:
	var us := Time.get_ticks_usec()
	_draw_hud()
	draw_us = Time.get_ticks_usec() - us

func _draw_hud() -> void:
	var px := _scale()
	var now := Time.get_ticks_msec()
	plan(now)
	if black:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if not end_lines.is_empty():
		_draw_end()
		return
	if letterbox:
		# The wipe's scene: the shot alone, between two bars, then its fade (and the voice's subtitles, if it speaks).
		var bar := floorf(size.y * 0.12)
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, bar)), Color.BLACK)
		draw_rect(Rect2(Vector2(0, size.y - bar), Vector2(size.x, bar)), Color.BLACK)
		if fade > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(fade, 0.0, 1.0)))
		if subtitle != "":
			_draw_subtitle(px)
		_draw_skip(px)
		return
	if beat_on():
		if osd_on:
			PixelFont.draw_shadowed(self, "PLAY >", fixed_rects()[0].position + Vector2(2, 2) * px, px, Color("#f4f4ec"))
		if big_note != "":
			_draw_big_note(px)
		return
	if fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(fade, 0.0, 1.0)))
	if stand_line != "" and not black:
		var sw0 := PixelFont.width(stand_line) * px
		var sp0 := Vector2(floorf((size.x - sw0) * 0.5), floorf(size.y * 0.13))
		draw_rect(Rect2(sp0 - Vector2(4, 3) * px, Vector2(sw0 + 8 * px, 13 * px)), Color(0, 0, 0, 0.55))
		PixelFont.draw_shadowed(self, stand_line, sp0, px, Color("#ffd27a") if stand_self else Color("#ff7a6a"))
	if annex_forehead_note and not black:
		var w := size.x
		var h := size.y
		draw_colored_polygon(PackedVector2Array([Vector2(w * 0.30, 0), Vector2(w * 0.65, 0),
			Vector2(w * 0.63, h * 0.17), Vector2(w * 0.34, h * 0.20)]), Color("#d3b14f"))
	if out_on and not black:
		_draw_out(px)
	if watch_note != "" and not out_on and not black:
		var ww := PixelFont.width(watch_note) * px
		var wp := Vector2(floorf((size.x - ww) * 0.5), floorf(size.y * 0.2))
		draw_rect(Rect2(wp - Vector2(4, 3) * px, Vector2(ww + 8 * px, 13 * px)), Color(0, 0, 0, 0.45))
		PixelFont.draw_shadowed(self, watch_note, wp, px, Color("#ff7a6a"))
	if osd_on:
		var blink_on := (now / 700) % 2 == 0
		var top := "PLAY >" if blink_on else "PLAY  "
		var tw := PixelFont.width(top) * px
		var margin := Vector2(maxf(size.x * 0.06, 16.0), maxf(size.y * 0.06, 12.0))
		PixelFont.draw_shadowed(self, top, Vector2(size.x - margin.x - PixelFont.width("PLAY >") * px, margin.y), px, Color("#f4f4ec"))
		if not black:
			_draw_quota_corner(px, margin)
		var s := start_sec + (now - t0) / 1000
		var bottom := "SP %d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
		var bw := PixelFont.width(bottom) * px
		var by := size.y - margin.y - 9 * px
		var ta := float(_a["time"])
		if ta > 0.01:
			PixelFont.draw_shadowed(self, bottom, Vector2(size.x - margin.x - bw, by), px, _fa(Color("#f4f4ec"), ta), _fa(Color(0, 0, 0, 0.55), ta))
		var since := now - _jump_at
		var blink_off := since < JUMP_MS and (since / JUMP_BLINK_MS) % 2 == 1
		tape_text = tape_text_of()
		var tpa := float(_a["tape"])
		if tape_text != "" and tpa > 0.01:
			if not blink_off:
				PixelFont.draw_shadowed(self, tape_text, Vector2(size.x - margin.x - PixelFont.width(tape_text) * px, by - 12 * px), px, _fa(Color("#f4f4ec"), tpa), _fa(Color(0, 0, 0, 0.55), tpa))
	if prompt != "" and not black and not menu_on:
		var pw := PixelFont.width(prompt) * px
		var pp := Vector2((size.x - pw) * 0.5, _prompt_y(px))
		draw_rect(Rect2(pp - Vector2(4, 3) * px, Vector2(pw + 8 * px, 13 * px)), Color(0, 0, 0, 0.45))
		PixelFont.draw_shadowed(self, prompt, pp, px, Color("#f4f4ec"))
		if prompt_fill >= 0.0:
			# The hold's progress, under the prompt.
			var bar := Rect2(pp + Vector2(0, 11 * px), Vector2(pw, 2 * px))
			draw_rect(bar, Color(0, 0, 0, 0.55))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(prompt_fill, 0.0, 1.0), bar.size.y)), Color("#ffd27a"))
	if quota_line != "" and not black:
		_draw_quota(px, now)
	if mark_line != "" and not black:
		var at := Vector2(maxf(size.x * 0.06, 16.0), maxf(size.y * 0.06, 12.0))
		draw_rect(Rect2(at - Vector2(4, 3) * px, Vector2(PixelFont.width(mark_line) + 8, 13) * px), Color(0, 0, 0, 0.58))
		PixelFont.draw_shadowed(self, mark_line, at, px, Color("#ffd27a"))
	if count_text != "" and not black:
		var cw := PixelFont.width(count_text) * px
		var cp := Vector2(floorf((size.x - cw) * 0.5), maxf(size.y * 0.06, 12.0))
		draw_rect(Rect2(cp - Vector2(4, 3) * px, Vector2(cw + 8 * px, 13 * px)), Color(0, 0, 0, 0.45))
		PixelFont.draw_shadowed(self, count_text, cp, px, Color("#ffd27a"))
	if count_by != "" and not black:
		var bw2 := PixelFont.width(count_by) * px
		var bp := Vector2(floorf((size.x - bw2) * 0.5), maxf(size.y * 0.06, 12.0) + 14 * px)
		PixelFont.draw_shadowed(self, count_by, bp, px, Color("#f4f4ec"))
	if seek_note != "" and not black and prompt == "":
		var sw := PixelFont.width(seek_note) * px
		var sp := Vector2(floorf((size.x - sw) * 0.5), floorf(size.y * 0.66))
		draw_rect(Rect2(sp - Vector2(4, 3) * px, Vector2(sw + 8 * px, 13 * px)), Color(0, 0, 0, 0.45))
		PixelFont.draw_shadowed(self, seek_note, sp, px, Color("#f4f4ec"))
	if health >= 0.0 and not black:
		_draw_health(px)
	if not nerve.is_empty() and not black and not out_on and down_head.is_empty() and watch_note == "":
		_draw_nerve(px)
	if anger >= 0.0 and not black:
		_draw_anger(px)
	if party_note != "" and not black:
		var nw := PixelFont.width(party_note) * px
		var np := Vector2(floorf((size.x - nw) * 0.5), floorf(size.y * 0.22))
		draw_rect(Rect2(np - Vector2(4, 3) * px, Vector2(nw + 8 * px, 13 * px)), Color(0, 0, 0, 0.5))
		PixelFont.draw_shadowed(self, party_note, np, px, Color("#ff7a6a"))
	if down_head != "" and not black:
		_draw_down(px)
	if EYE_MARKS and not black and not eyes.is_empty() and bool(eyes.get("on", false)):
		_draw_eyes(px, now)
	if big_note != "" and not black:
		_draw_big_note(px)
	if went_down:
		var t := "YOU WENT DOWN"
		var p2 := px * 2.0
		PixelFont.draw_shadowed(self, t, Vector2((size.x - PixelFont.width(t) * p2) * 0.5, size.y * 0.42), p2, Color("#f4f4ec"))
	if not black and not wheel_on and not out_on:   # the wheel's labels sit where the tags would
		_draw_tags(px)
	if note != "" and not black:
		PixelFont.draw_shadowed(self, note, note_rect().position, px, Color("#ffd27a"))
	if center_note != "":
		PixelFont.draw_shadowed(self, center_note, Vector2((size.x - PixelFont.width(center_note) * px) * 0.5, size.y * 0.3), px, Color("#ffd27a"))
	if move_note != "" and not black:
		# PT4-HOST: the host's move, high on the screen, where no subtitle reaches (move_note_rect).
		var mr := move_note_rect()
		draw_rect(mr, Color(0, 0, 0, 0.55))
		PixelFont.draw_shadowed(self, move_note, mr.position + Vector2(3.0, 2.0) * px, px, Color("#ffd27a"))
	if subtitle != "":
		_draw_subtitle(px)
	if not black:
		_draw_skip(px)
	if wheel_on and not black:
		_draw_wheel(px)
	if click_to_look and not menu_on and not black and end_lines.is_empty():
		var cl := "CLICK TO LOOK"
		PixelFont.draw_shadowed(self, cl, Vector2(floorf((size.x - PixelFont.width(cl) * px) * 0.5), floorf(size.y * 0.42)), px, Color("#f4f4ec"))
	if menu_on and not black and menu_page == "controls":
		_draw_menu()

func _draw_quota_corner(px: float, margin: Vector2) -> void:
	# The Playroom count uses two centered rows near PLAY. Keep the quota rows below it.
	var y := margin.y + (31.0 if count_text != "" or count_by != "" else 12.0) * px
	# HUD1: each line shows on change and fades (its place is kept only while it shows).
	var fa := float(_a.get("floor", 0.0))
	if floor_quota_line != "" and fa > 0.01:
		var x := size.x - margin.x - PixelFont.width(floor_quota_line) * px
		PixelFont.draw_shadowed(self, floor_quota_line, Vector2(x, y), px, _fa(Color("#ffd27a") if floor_quota_met else Color("#f4f4ec"), fa), _fa(Color(0, 0, 0, 0.55), fa))
		y += 10.0 * px
	var ja := float(_a.get("job", 0.0))
	if job_line != "" and ja > 0.01:
		var x := size.x - margin.x - PixelFont.width(job_line) * px
		PixelFont.draw_shadowed(self, job_line, Vector2(x, y), px, _fa(Color("#ffd27a") if job_done else Color("#f4f4ec"), ja), _fa(Color(0, 0, 0, 0.55), ja))
		y += 10.0 * px
	var da := float(_a.get("day", 0.0))
	if day_line != "" and da > 0.01:
		var x := size.x - margin.x - PixelFont.width(day_line) * px
		PixelFont.draw_shadowed(self, day_line, Vector2(x, y), px, _fa(Color("#ffd27a") if day_met else Color("#f4f4ec"), da), _fa(Color(0, 0, 0, 0.55), da))
		y += 10.0 * px
	for i in loss_rows.size():
		var x := size.x - margin.x - PixelFont.width(loss_rows[i]) * px
		PixelFont.draw_shadowed(self, loss_rows[i], Vector2(x, y), px, Color("#ffd27a") if i == 0 else Color("#f4f4ec"))
		y += 10.0 * px
	if rec_line != "" and osd_on:
		PixelFont.draw_shadowed(self, rec_line, rec_line_at(px), px, Color("#f4f4ec"), Color(0, 0, 0, 0.55))
	# Not over the down timer (big, at a fifth of the height) or the out screen.
	var tna := float(_a.get("tenant", 0.0))
	if tenant_line != "" and down_head == "" and not out_on and tna > 0.01:
		PixelFont.draw_shadowed(self, tenant_line, Vector2(size.x - margin.x - PixelFont.width(tenant_line) * px, y), px, _fa(Color("#ff7a6a") if tenant_warn else Color("#f4f4ec"), tna), _fa(Color(0, 0, 0, 0.55), tna))

	# BC1: what the crew has read, last, so that no line above it moves when it comes and goes.
	var ra := float(_a.get("jobs", 0.0))
	if ra > 0.01 and down_head == "" and not out_on:
		for row: Array in job_rows_at(y + 6.0 * px):
			PixelFont.draw_shadowed(self, row[0], row[1], row[2], _fa(Color("#d8ddd9"), ra), _fa(Color(0, 0, 0, 0.55), ra))

## BC2: where each row of the crew's list is drawn from `y` down: [words, top left, size]. One left edge, so that the
## numbers and the dates stand under each other to be compared; capitals a 45th of the picture or more; clear of the tape's
## corner at the bottom, however many rows there are.
func job_rows_at(y: float) -> Array:
	var px := _scale()
	var margin := Vector2(maxf(size.x * 0.06, 16.0), maxf(size.y * 0.06, 12.0))
	var sc := maxf(px, ceilf(size.y / 45.0 / 7.0))
	var wide := 0
	for row in job_rows:
		wide = maxi(wide, PixelFont.width(row))
	var pitch := minf(12.0 * sc, floorf((size.y - margin.y - 25.0 * px - y) / maxi(1, job_rows.size())))
	var out: Array = []
	for i in job_rows.size():
		out.append([job_rows[i], Vector2(floorf(size.x - margin.x - wide * sc), y + pitch * i), sc])
	return out

## AV7V: the Minder's smile has the picture (client/caught_scene.gd smile_alone, set by client/main.gd each frame): only
## PLAY and FOUND are drawn with it. Only words wait: every key they name works meanwhile.
var first_beat := false

func beat_on() -> bool:
	return first_beat and not black and not menu_on and not letterbox and end_lines.is_empty()

func _draw_big_note(px: float) -> void:
	PixelFont.draw_shadowed(self, big_note, big_note_rect(px).position, px * 2.0, Color("#f4f4ec"))

## AV7V: with the smile, under it.
func big_note_rect(px: float) -> Rect2:
	var p3 := px * 2.0
	var w := PixelFont.width(big_note) * p3
	return Rect2(floorf((size.x - w) * 0.5), floorf(size.y * (0.9 if beat_on() else 0.42)), w, 7.0 * p3)

## The call panel's words under the prompt: amber while counting, green once met, red (blinking) when a
## press was refused.
## POL-C: a prompt for an action never moves for a caption (the caption moves: _subtitle_layout).
func _prompt_y(px: float) -> float:
	if is_low():
		# G2F: the inventory's note row (client/inventory_view.gd: its row's top less 16 font pixels).
		# AV7V: a key line one higher, off the notch over the slot in the hand.
		return floorf(size.y - 21.0 * px) - (16.0 if prompt_low else 17.0) * px
	return size.y * 0.62

## AV7V: whether the prompt sits on the low row: a bay of the Recreation Room (prompt_low), or a new player's one-time
## key line (client/first_steps.gd is_step), on every floor, so that the middle of the picture is left to what comes.
func is_low() -> bool:
	return prompt_low or FirstSteps.is_step(prompt)

## The call panel's line: under the prompt; at the prompts' own place while the prompt is on the low row.
func _quota_y(px: float) -> float:
	if is_low():
		return floorf(size.y * 0.62)
	return floorf(_prompt_y(px)) + (15 * px if prompt != "" else 0.0)

## G2F: where the Recreation allowance line is drawn (its text's top left): centred, under the bed count's two rows.
func rec_line_at(px: float) -> Vector2:
	return Vector2(floorf((size.x - PixelFont.width(rec_line) * px) * 0.5), maxf(size.y * 0.06, 12.0) + 28.0 * px)

## The call panel's words under the prompt: amber while counting, green once met, red (blinking) for a refusal.
func _draw_quota(px: float, now: int) -> void:
	var qw := PixelFont.width(quota_line) * px
	var qp := Vector2(floorf((size.x - qw) * 0.5), _quota_y(px))
	draw_rect(Rect2(qp - Vector2(4, 3) * px, Vector2(qw + 8 * px, 13 * px)), Color(0, 0, 0, 0.55))
	var ink := Color("#ffd27a")
	if quota_tone == "met":
		ink = Color("#9fe0a0")
	elif quota_tone == "refused":
		ink = Color("#ff7a6a") if (now / 160) % 2 == 0 else Color("#7a2a22")
	PixelFont.draw_shadowed(self, quota_line, qp, px, ink)

## DR1: the down ring's radius and line width, in HUD pixels (times px).
const RING_RADIUS := 18.0
const RING_WIDTH := 3.0

## DR1: the arc of the down ring still left, as [start, end] angles (radians, Godot's: 0 along +x, growing
## clockwise on screen): full is the whole circle from the top; it empties clockwise from the top, so the arc left
## always ends at the top and starts `1 - left` of a turn round from it. Empty (left 0) is [end, end].
static func ring_arc(left: float) -> PackedFloat64Array:
	var f := clampf(left, 0.0, 1.0)
	var top := -PI * 0.5
	return PackedFloat64Array([top + TAU * (1.0 - f), top + TAU])

## Where the first of the two lines stands while you are down: low, so that whoever bends over you is seen, and only the
## ring is in the middle (the owner wants it there). Never up into the ring on a small screen.
func _down_y(px: float) -> float:
	return maxf(floorf(size.y * 0.7), floorf(size.y * 0.5) + (RING_RADIUS + 10.0) * px)

## Down: the ring in the centre of the screen, draining (DR1: no words, no number), then the lines far below it
## and, while a crewmate holds F beside you, their hold's bar.
func _draw_down(px: float) -> void:
	var red := Color("#ff7a6a")
	var centre := Vector2(floorf(size.x * 0.5), floorf(size.y * 0.5))
	var r := RING_RADIUS * px
	if down_left >= 0.0:
		draw_arc(centre, r, 0.0, TAU, 64, Color(0, 0, 0, 0.55), (RING_WIDTH + 2.0) * px, true)
		var arc := ring_arc(down_left)
		if arc[1] - arc[0] > 1e-4:
			draw_arc(centre, r, arc[0], arc[1], maxi(2, ceili(64.0 * (arc[1] - arc[0]) / TAU)), red, RING_WIDTH * px, true)
	var y := _down_y(px)
	for l: String in [down_line, down_line2]:
		if l == "":
			continue
		var lw := PixelFont.width(l) * px
		var lp := Vector2(floorf((size.x - lw) * 0.5), y)
		draw_rect(Rect2(lp - Vector2(4, 3) * px, Vector2(lw + 8 * px, 13 * px)), Color(0, 0, 0, 0.45))
		PixelFont.draw_shadowed(self, l, lp, px, Color("#f4f4ec") if l == down_line else Color("#ffd27a"))
		if l == down_line and down_heal >= 0.0:
			var hb := Rect2(lp + Vector2(0, 11 * px), Vector2(lw, 2 * px))
			draw_rect(hb, Color(0, 0, 0, 0.55))
			draw_rect(Rect2(hb.position, Vector2(hb.size.x * clampf(down_heal, 0.0, 1.0), hb.size.y)), Color("#9fe0a0"))
		y += 16 * px

## Out: the picture goes nearly black; the lines in the middle, the first big and red.
func _draw_out(px: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.0, 0.0, 0.93))
	var y := floorf(size.y * 0.38)
	for i in out_lines.size():
		var l := str(out_lines[i])
		var sc := px * 2.0 if i == 0 else px
		var lw := PixelFont.width(l) * sc
		PixelFont.draw_shadowed(self, l, Vector2(floorf((size.x - lw) * 0.5), y), sc, Color("#ff7a6a") if i == 0 else Color("#d8ddd9"))
		y += (24 if i == 0 else 13) * px
## The eye marks' centre height (window pixels): low in the middle, above the subtitles, never over them. UX1: and
## never over a prompt (with the caption kept off the slot row, at 640 x 360 the old place reached the prompt's band):
## just above it then.
func eyes_y(px: float) -> float:
	var h := 7.0 * px
	var y := floorf(size.y * 0.84)
	if subtitle != "" and bool(_subtitle_layout()["below"]):
		y = minf(y, floorf(_subtitle_top() - h * 0.5 - 6.0 * px))
	if prompt != "" and not black and not menu_on:
		var top := _prompt_y(px) - 3.0 * px
		if y - h * 0.5 - 3.0 * px < top + 16.0 * px and y + h * 0.5 + 3.0 * px > top:
			y = floorf(top - h * 0.5 - 4.0 * px)
	return y

## What the eye marks show of `e` (see `eyes`): as many as the host asks for, never fewer, or two of three would read
## as held while it walks. {need, lit, all, last: one short of held}.
static func eye_marks(e: Dictionary) -> Dictionary:
	var need := clampi(int(e.get("need", 1)), 1, 7)
	var lit := clampi(int(e.get("lit", 0)), 0, need)
	return {"need": need, "lit": lit, "all": lit >= need, "last": need > 1 and lit == need - 1}

## How wide `need` eye marks are together (window pixels).
func eyes_width(need: int, px: float) -> float:
	return need * 13.0 * px + (need - 1) * 7.0 * px

## The eye marks, bottom middle (see `eyes`): a pale outline each, amber with a pupil when lit, joined by a
## bar when every one is; with only one missing, that one pulses.
func _draw_eyes(px: float, now: int) -> void:
	var m := eye_marks(eyes)
	var need: int = m["need"]
	var lit: int = m["lit"]
	var all: bool = m["all"]
	var w := 13.0 * px
	var h := 7.0 * px
	var gap := 7.0 * px
	var total := eyes_width(need, px)
	var y := eyes_y(px)
	var x0 := floorf((size.x - total) * 0.5)
	var amber := Color("#ffd27a")
	var pale := Color(0.96, 0.96, 0.92, 0.55)
	if all:
		var bar := Rect2(Vector2(x0 - 4.0 * px, y - h * 0.5 - 3.0 * px), Vector2(total + 8.0 * px, h + 6.0 * px))
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(bar, amber, false, px)
		draw_rect(Rect2(Vector2(x0, y - px * 0.5), Vector2(total, px)), amber)
	for i in need:
		var c := Vector2(x0 + i * (w + gap) + w * 0.5, y)
		var on := i < lit
		var col := amber if on else pale
		if not on and bool(m["last"]):
			col = Color(amber, 0.3 + 0.6 * (0.5 + 0.5 * sin(float(now) * 0.012)))
		_draw_eye(c, w, h, col, on, px)

## One almond eye centred on `c`, `w` by `h`: outlined, with a pupil when `open`.
func _draw_eye(c: Vector2, w: float, h: float, col: Color, open: bool, px: float) -> void:
	var n := 10
	var pts := PackedVector2Array()
	for k in n + 1:
		var u := float(k) / n
		pts.append(c + Vector2(-w * 0.5 + w * u, -h * 0.5 * sin(PI * u)))
	for k in range(n - 1, 0, -1):
		var u := float(k) / n
		pts.append(c + Vector2(-w * 0.5 + w * u, h * 0.5 * sin(PI * u)))
	var ring := pts.duplicate()
	ring.append(pts[0])
	draw_colored_polygon(pts, Color(0, 0, 0, 0.45))
	draw_polyline(ring, Color(0, 0, 0, 0.7), px * 2.0)
	draw_polyline(ring, col, px)
	if open:
		draw_circle(c, h * 0.3, col)

## The health bar, bottom left: HEALTH and the number, the bar, the rates under it.
func _draw_health(px: float) -> void:
	var margin := Vector2(maxf(size.x * 0.06, 16.0), maxf(size.y * 0.06, 12.0))
	var label := "HEALTH %d" % ceili(health)
	var bar_w := 80.0 * px
	var y := size.y - margin.y - 44 * px
	var low := health < 30.0
	PixelFont.draw_shadowed(self, label, Vector2(margin.x, y), px, Color("#ff7a6a") if low else Color("#f4f4ec"))
	var bar := Rect2(Vector2(margin.x, y + 10 * px), Vector2(bar_w, 4 * px))
	draw_rect(bar.grow(px), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bar.position, Vector2(bar_w * clampf(health / 100.0, 0.0, 1.0), bar.size.y)), Color("#ff7a6a") if low else Color("#9fe0a0"))
	# HUD1: the rates are read on Tab (DISPLAY), not kept on the glass.
	if health_rates != "" and display:
		PixelFont.draw_shadowed(self, health_rates, Vector2(margin.x, y + 17 * px), px, Color("#d8ddd9"))

func nerve_lines() -> PackedStringArray:
	if nerve.is_empty():
		return []
	var rates: Array[String] = []
	for i in range(1, mini(nerve.size(), 6)):
		rates.append(String.num(nerve[i], 2).trim_suffix(".0"))
	var low := nerve_shaken()
	var shown := ceili(float(nerve[0]))
	if low:
		shown = mini(shown, int(Nerve.SHAKEN_BELOW) - 1)
	if nerve_recovers():
		return _nerve_recovery_lines("NERVE %d/100%s" % [shown, "  SHAKEN" if low else ""], rates)
	var lines := PackedStringArray(["NERVE %d/100%s" % [shown, "  SHAKEN" if low else ""],
		"DARK %s/S  RESIDENT %s/S" % [rates[0], rates[1]],
		"APART %s/S  WITH CREW +%s/S" % [rates[2], rates[3]]])
	if rates.size() > 4:
		lines.append("SEE A CATCH %s" % rates[4])
	return lines

## SN1: whether being alone takes from the bar, as the host says.
func nerve_apart_costs() -> bool:
	return nerve.size() < 4 or float(nerve[3]) != 0.0

## NERVE3: whether this room's Nerve comes back out of danger on this floor.
func nerve_recovers() -> bool:
	return nerve.size() >= 14 and nerve_returns

## NERVE3: 1 while the reading rises, -1 while it falls, 0 for no arrow, as the host says: the change itself, never why.
func nerve_arrow() -> int:
	return int(nerve[7]) if nerve.size() >= 14 else 0

## The arrow as it is on the screen now: only beside a bar that shows. Needs plan() to have run this frame.
func nerve_arrow_shown() -> int:
	return nerve_arrow() if float(_a.get("nerve", 0.0)) > 0.01 else 0

## NERVE3: Tab with recovery on: what takes from the bar, how long to stay clear and how far it comes back alone, and
## that it comes back faster and all the way by a friend or in the lift. In this room's own numbers.
func _nerve_recovery_lines(head: String, rates: Array[String]) -> PackedStringArray:
	var n: Array[String] = []
	for i in range(8, 14):
		n.append(String.num(nerve[i], 2).trim_suffix(".0"))
	# Six lines at most with the cost under them: more do not fit over a caption and a prompt at 640 x 360.
	var lines := PackedStringArray([head, "DARK %s/S RESIDENT %s/S%s SEE CATCH %s" % [rates[0], rates[1],
		# SN1: nothing about being apart where it costs nothing.
		" APART %s/S" % rates[2] if nerve_apart_costs() else "", rates[4]]])
	if nerve_alone:
		lines.append("ALONE: %s S CLEAR, MAX %s  BOARDING +%s/S" % [n[0], n[3], n[5]])
		lines.append("STAND STILL +%s/S  SLOW IN LIGHT +%s/S" % [n[1], n[2]])
	if nerve_friend:
		lines.append("STILL BY A FRIEND +%s/S, IN DANGER +%s/S" % [n[4], rates[3]])
	if not nerve_alone:
		lines.append("LIFT BOARDING +%s/S" % n[5])
	return lines

## PN1 (owner, 11 Dec: "what does no nerve left do?"): the line under the bar for NERVE_HINT_MS after you become shaken
## says what being shaken costs (a shorter sprint, a slower careful search), in as few words as it can.
const NERVE_COST := "SHORT SPRINT, SLOW SEARCH"
## T21b: what steadies a shaken player. PN1: on Tab only, under the rates, while SHAKEN, and only the half that is
## true here: CREW while another crewmate is on their feet, JUICE where a carton can be drunk (main.gd sets both each
## frame); nothing when neither.
const NERVE_HINT := "CREW OR JUICE STEADIES YOU"
const NERVE_HINT_CREW := "CREW STEADIES YOU"
const NERVE_HINT_JUICE := "JUICE STEADIES YOU"
const NERVE_HINT_MS := 6000
var nerve_crew := true
var nerve_juice := true
## NERVE2: my carton is being drunk (main.gd from play_link's drink_until): the bar shows and pulses.
var nerve_drinking := false
var _shaken_at := -1
## NERVE3: how long the bar stays after SHAKEN has gone (then it fades as every line does), when that was (-1: not since the
## floor's bar came up), and when that time shaken had begun.
const NERVE_CALM_MS := 2000
var _calm_at := -1
var _shaken_before := -1
var _hint_on := false

## The hint as it shows now under the bar ("" for none): the cost of being shaken, for NERVE_HINT_MS from becoming
## shaken. Needs plan() to have run this frame.
func nerve_hint() -> String:
	if not _hint_on or not nerve_shaken():
		return ""
	return NERVE_COST

## PN1: what steadies you, as the Tab view shows it while shaken ("" when calm or when nothing here would).
func nerve_cure() -> String:
	if not nerve_shaken():
		return ""
	if nerve_crew and nerve_juice:
		return NERVE_HINT
	if nerve_crew:
		return NERVE_HINT_CREW
	if nerve_juice:
		return NERVE_HINT_JUICE
	return ""

## UX1 (finding 9): on Tab while calm, what low nerve would cost, before it happens (the shaken hint's own words with
## the level it starts at); "" while shaken (the cure line is shown then).
func nerve_calm_line() -> String:
	if nerve.is_empty() or nerve_shaken():
		return ""
	return "UNDER %d: %s" % [int(Nerve.SHAKEN_BELOW), NERVE_COST]

## The bar's fill at `now` (ms): red while shaken, amber otherwise; while a carton is drunk it pulses brighter.
func nerve_fill(now: int) -> Color:
	var c := NERVE_LOW if nerve_shaken() else Color("#ffd27a")
	if nerve_drinking:
		c = c.lerp(Color.WHITE, 0.25 + 0.25 * sin(now / 90.0))
	return c
const NERVE_LOW := Color("#ff7a6a")

func nerve_shaken() -> bool:
	return nerve.size() >= 7 and nerve[6] == 1.0

## The nerve block's lines as drawn: the level; on Tab the rates and, while SHAKEN, what steadies you; while SHAKEN
## (not on Tab) the cost, for a few seconds.
func nerve_drawn_lines() -> PackedStringArray:
	var lines := nerve_lines()
	if display:
		if nerve_cure() != "":
			lines.append(nerve_cure())
		elif nerve_calm_line() != "":
			lines.append(nerve_calm_line())
	else:
		lines = lines.slice(0, 1)
		if nerve_hint() != "":
			lines.append(nerve_hint())
	return lines

## T21b: the nerve block's box, bottom left; moved up clear of a caption that would cover it (the caption band's
## own rule keeps it off the prompts; this keeps it off the bar).
func nerve_box(px: float) -> Rect2:
	var lines := nerve_drawn_lines()
	var x := maxf(size.x * 0.06, 16.0)
	var extra := (lines.size() - 3) * 9.0
	var y := size.y - maxf(size.y * 0.06, 12.0) - ((79.0 if health >= 0.0 else 50.0) + extra) * px
	var width := (80 if nerve.size() < 14 else 80 + NERVE_ARROW_GAP + 7) * px
	for l in lines:
		width = maxf(width, PixelFont.width(l) * px)
	var box := Rect2(Vector2(x - 3 * px, y - 2 * px), Vector2(width + 6 * px, (35 + extra) * px))
	if subtitle != "":
		var sr := subtitle_rect()
		if sr.intersects(box):
			box.position.y -= box.end.y - sr.position.y + 2 * px
	# UX1: on Tab at 640 x 360 the rates reach the middle; they go above a prompt rather than under it.
	if prompt != "" and not black and not menu_on:
		var pw := PixelFont.width(prompt) * px
		var pr := Rect2((size.x - pw) * 0.5 - 4.0 * px, _prompt_y(px) - 3.0 * px, pw + 8.0 * px, 16.0 * px)
		if pr.intersects(box):
			box.position.y -= box.end.y - pr.position.y + 2 * px
	return box

## NERVE3: the arrow beside the bar, seven font pixels wide and four high, as rows; `at` is the block's text corner.
const NERVE_ARROW_GAP := 3
func nerve_arrow_rows(at: Vector2, px: float, dir: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in 4:
		var w := 1 + 2 * (r if dir > 0 else 3 - r)
		out.append(Rect2(at + Vector2(80 + NERVE_ARROW_GAP + (7 - w) / 2, 8 + r) * px, Vector2(w, 1) * px))
	return out

func _draw_nerve(px: float) -> void:
	# HUD1: the level and its bar show on change (each ten points), stay while SHAKEN; the rates only on Tab.
	var na := float(_a.get("nerve", 0.0))
	if na <= 0.01:
		return
	var lines := nerve_drawn_lines()
	var box := nerve_box(px)
	var x := box.position.x + 3 * px
	var y := box.position.y + 2 * px
	draw_rect(box, Color(0, 0, 0, 0.52 * na))
	PixelFont.draw_shadowed(self, lines[0], Vector2(x, y), px, _fa(Color("#f4f4ec"), na), _fa(Color(0, 0, 0, 0.55), na))
	var bar := Rect2(Vector2(x, y + 9 * px), Vector2(80 * px, 3 * px))
	draw_rect(bar, _fa(Color("#59584d"), na))
	# Shaken: the bar turns the health bar's low red, so low reads before the words do.
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(nerve[0]) / 100.0, bar.size.y)), _fa(nerve_fill(Time.get_ticks_msec()), na))
	var arrow := nerve_arrow_shown()
	if arrow != 0:
		for r in nerve_arrow_rows(Vector2(x, y), px, arrow):
			draw_rect(r, _fa(Color("#f4f4ec"), na))
	for i in range(1, lines.size()):
		var hint := not display and i == lines.size() - 1 and lines[i] == nerve_hint()
		PixelFont.draw_shadowed(self, lines[i], Vector2(x, y + (6 + i * 9) * px), px, _fa(NERVE_LOW, na) if hint else Color("#d8ddd9"))

## PL1: where the anger bar's label starts: 6 % of the screen in from the top left, and never higher than ANGER_BELOW
## pixel-font rows, so the noise meter's row above it (client/mic_hud.gd: 5 rows down, 11 tall with its marks, so its
## last row is 14) stays clear at every size (at 480x270 the 6 % margin alone put ANGER on the meter).
const ANGER_BELOW := 17.0
static func anger_at(sz: Vector2, px: float) -> Vector2:
	return Vector2(maxf(sz.x * 0.06, 16.0), maxf(maxf(sz.y * 0.06, 12.0), ANGER_BELOW * px))

## The anger bar (T15m), top left (clear of the count's lines in the middle and the tape's PLAY): ANGER and the number out of 100, the bar (amber, red and pulsing once nearly full or while it
## counts), and what fills it under it.
func _draw_anger(px: float) -> void:
	var bar_w := 80.0 * px
	var at := anger_at(size, px)
	var x := at.x
	var y := at.y
	var hot := anger >= 0.75
	# HUD1: the bar shows when it moves and stays from 75 and during a count; what fills it only on Tab.
	var aa := float(_a.get("anger", 1.0))
	if aa <= 0.01:
		return
	var label := "ANGER %d/100" % roundi(anger * 100.0)
	PixelFont.draw_shadowed(self, label, Vector2(x, y), px, _fa(Color("#ff7a6a") if hot else Color("#f4f4ec"), aa), _fa(Color(0, 0, 0, 0.55), aa))
	var bar := Rect2(Vector2(x, y + 10 * px), Vector2(bar_w, 4 * px))
	draw_rect(bar.grow(px), Color(0, 0, 0, 0.6 * aa))
	var col := Color("#ff5a4a") if hot else Color("#ffd27a")
	if hot:
		col.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 120.0)
	draw_rect(Rect2(bar.position, Vector2(bar_w * clampf(anger, 0.0, 1.0), bar.size.y)), _fa(col, aa))
	# What fills it, while it can still fill (a full bar is a count: its own lines are under the count line).
	if anger_rates != "" and anger < 1.0 and display:
		PixelFont.draw_shadowed(self, anger_rates, Vector2(x, y + 17 * px), px, Color("#d8ddd9"))

func _draw_tags(px: float) -> void:
	for t: Dictionary in tags:
		var text: String = t["text"]
		var a := float(t["alpha"])
		if a <= 0.01:
			continue
		# Half as big again as the HUD (main.gd), whole pixels; a dark outline all round reads on any wall.
		var tp := roundf(px * float(t.get("size", 1.0)))
		var at := tag_at(t, px)
		var o := maxf(1.0, floorf(tp * 0.5))
		if tag_hidden(t, px):
			continue
		var ink := Color(0, 0, 0, 0.8 * a)
		for dv: Vector2 in [Vector2(-o, 0), Vector2(o, 0), Vector2(0, -o), Vector2(0, o), Vector2(-o, -o), Vector2(o, -o), Vector2(-o, o), Vector2(o, o)]:
			PixelFont.draw(self, text, at + dv, tp, ink)
		PixelFont.draw(self, text, at, tp, Color(0.96, 0.96, 0.92, a))

## POL-C: where name tag `t` is drawn (its text's top left, window pixels): over its crewmate's head, but kept on the
## screen and clear of the HUD's fixed elements (fixed_rects): a tag that would land on one is moved just past it, down
## for one in the upper half of the screen, up for one in the lower half.
func tag_at(t: Dictionary, px: float) -> Vector2:
	var tp := roundf(px * float(t.get("size", 1.0)))
	var w := PixelFont.width(str(t["text"])) * tp
	var h := 7.0 * tp
	var o := maxf(1.0, floorf(tp * 0.5))
	var p: Vector2 = t["pos"]
	var at := Vector2(floorf(p.x - w * 0.5), floorf(p.y - 9 * tp))
	at.x = clampf(at.x, o + px, maxf(o + px, size.x - w - o - px))
	at.y = clampf(at.y, o + px, maxf(o + px, size.y - h - o - px))
	var keep := fixed_rects()
	var want := at.y
	for _i in 6:
		var r := Rect2(at - Vector2(o, o), Vector2(w + 2.0 * o, h + 2.0 * o))
		var hit := -1
		for k in keep.size():
			if keep[k].intersects(r):
				hit = k
				break
		if hit < 0:
			break
		var kr := keep[hit]
		if kr.get_center().y < size.y * 0.5:
			at.y = kr.end.y + o + px
		else:
			at.y = kr.position.y - h - o - px
	if _tag_hits(at, w, h, o, keep):
		# UX1: pushed back and forth between two elements with no room between them (640 x 360 with the caption above
		# the prompts): the free height just above or below one of them nearest the tag's own.
		var best := INF
		for k: Rect2 in keep:
			for y: float in [k.end.y + o + px, k.position.y - h - o - px]:
				var c := Vector2(at.x, y)
				if y >= o + px and y <= size.y - h - o - px and not _tag_hits(c, w, h, o, keep) and absf(y - want) < absf(best - want):
					best = y
		if best != INF:
			at.y = best
	return at.floor()

func _tag_hits(at: Vector2, w: float, h: float, o: float, keep: Array[Rect2]) -> bool:
	var r := Rect2(at - Vector2(o, o), Vector2(w + 2.0 * o, h + 2.0 * o))
	for k in keep:
		if k.intersects(r):
			return true
	return false

## K2X: whether tag `t` would touch one of tag_clear_rects (the terminal's panel) and so is not drawn.
func tag_hidden(t: Dictionary, px: float) -> bool:
	if tag_clear_rects.is_empty():
		return false
	var tp := roundf(px * float(t.get("size", 1.0)))
	var o := maxf(1.0, floorf(tp * 0.5))
	var r := Rect2(tag_at(t, px) - Vector2(o, o), Vector2(PixelFont.width(str(t["text"])) * tp + 2.0 * o, 7.0 * tp + 2.0 * o))
	for k in tag_clear_rects:
		if k.intersects(r):
			return true
	return false

## POL-C: the HUD's fixed elements as drawn now (window pixels), which name tags keep clear of: PLAY and the corners'
## lines, the noise meter's corner, the banners and notes high on the screen, the subtitles and the prompts.
func fixed_rects() -> Array[Rect2]:
	var px := _scale()
	var out: Array[Rect2] = []
	var margin := Vector2(maxf(size.x * 0.06, 16.0), maxf(size.y * 0.06, 12.0))
	if beat_on():
		if osd_on:
			var play := PixelFont.width("PLAY >") * px
			out.append(Rect2(size.x - margin.x - play - 2.0 * px, margin.y - 2.0 * px, play + 4.0 * px, 11.0 * px))
		return out
	var centred := func(text: String, y: float) -> void:
		if text != "":
			var tw := PixelFont.width(text) * px
			out.append(Rect2(floorf((size.x - tw) * 0.5) - 4.0 * px, y - 3.0 * px, tw + 8.0 * px, 13.0 * px))
	if osd_on:
		var pw := PixelFont.width("PLAY >") * px
		# PLAY and the corner's lines under it (the floor, the day, the losses, the Tenant: at most a few rows).
		var rows := 1 + (1 if floor_quota_line != "" else 0) + (1 if job_line != "" else 0) + (1 if day_line != "" else 0) + loss_rows.size() + (1 if tenant_line != "" else 0)
		var cw := pw
		for l: String in [floor_quota_line, job_line, day_line, tenant_line]:
			cw = maxf(cw, PixelFont.width(l) * px)
		for l: String in loss_rows:
			cw = maxf(cw, PixelFont.width(l) * px)
		var top := margin.y + (31.0 if count_text != "" or count_by != "" else 12.0) * px
		out.append(Rect2(size.x - margin.x - cw - 2.0 * px, margin.y - 2.0 * px, cw + 4.0 * px, top - margin.y + 10.0 * px * maxi(0, rows - 1) + 11.0 * px))
		# The time and the tape's value, bottom right.
		var bw := maxf(PixelFont.width("SP 0:00:00"), PixelFont.width(tape_text)) * px
		out.append(Rect2(size.x - margin.x - bw - 2.0 * px, size.y - margin.y - 23.0 * px, bw + 4.0 * px, 25.0 * px))
	# The top-left corner: the noise meter (client/mic_hud.gd) and the mark line.
	out.append(Rect2(0.0, 0.0, maxf(PixelFont.width("NOISE ") * px + 80.0 * px, PixelFont.width(mark_line) * px + 8.0 * px + margin.x), margin.y + 12.0 * px))
	centred.call(stand_line, floorf(size.y * 0.13))
	if rec_line != "" and osd_on:
		var ra := rec_line_at(px)
		out.append(Rect2(ra - Vector2(2, 2) * px, Vector2(PixelFont.width(rec_line) + 4, 11) * px))
	if not out_on:
		centred.call(watch_note, floorf(size.y * 0.2))
	centred.call(count_text, maxf(size.y * 0.06, 12.0))
	centred.call(count_by, maxf(size.y * 0.06, 12.0) + 14 * px)
	centred.call(party_note, floorf(size.y * 0.22))
	if move_note != "":
		out.append(move_note_rect())
	if subtitle != "":
		out.append(subtitle_rect())
	if skip_line != "":
		out.append(skip_rect())
	# The prompts, each as wide as it is drawn (the caption's band is the whole width; a tag beside a prompt is fine).
	if prompt != "" and not black and not menu_on:
		var pw := PixelFont.width(prompt) * px
		out.append(Rect2((size.x - pw) * 0.5 - 4.0 * px, _prompt_y(px) - 3.0 * px, pw + 8.0 * px, 16.0 * px))
	if quota_line != "" and not black:
		centred.call(quota_line, _quota_y(px))
	if seek_note != "" and not black and prompt == "":
		centred.call(seek_note, floorf(size.y * 0.66))
	if down_head != "" and not black:
		var y := _down_y(px)
		for l: String in [down_line, down_line2]:
			if l != "":
				centred.call(l, y)
				y += 16 * px
	return out

## Six labels round the middle of the screen, the one aimed at lit; a line toward it.
func _draw_wheel(px: float) -> void:
	var c := size * 0.5
	var n := wheel_labels.size()
	if n == 0:
		return
	var r := minf(size.x, size.y) * 0.3
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
	draw_arc(c, r * 0.22, 0.0, TAU, 32, Color(0.95, 0.95, 0.9, 0.5), px)
	for i in n:
		var ang := -PI / 2.0 + TAU * i / n
		var p := c + Vector2(cos(ang), sin(ang)) * r
		var label: String = wheel_labels[i]
		var w := PixelFont.width(label) * px
		var on := i == wheel_sel
		var box := Rect2(p - Vector2(w * 0.5 + 4 * px, 6 * px), Vector2(w + 8 * px, 13 * px))
		draw_rect(box, Color(0.02, 0.02, 0.025, 0.85))
		draw_rect(box, Color("#ffd27a") if on else Color(0.55, 0.57, 0.55), false, px)
		PixelFont.draw_shadowed(self, label, Vector2(floorf(p.x - w * 0.5), floorf(p.y - 3 * px)), px, Color("#ffd27a") if on else Color("#f4f4ec"))
		if on:
			draw_line(c + Vector2(cos(ang), sin(ang)) * r * 0.22, c + Vector2(cos(ang), sin(ang)) * (r - 10 * px), Color("#ffd27a"), px)
	var mid := "EMOTE"
	PixelFont.draw_shadowed(self, mid, Vector2(floorf(c.x - PixelFont.width(mid) * px * 0.5), floorf(c.y - 3 * px)), px, Color("#f4f4ec"))

## The menu's rows: the controls, then the settings.
func menu_rows() -> Array[Array]:
	var rows: Array[Array] = MENU_ROWS.duplicate()
	if lamp_row:
		rows[rows.find(WHEEL_ROW)] = LAMP_ROW
	var at := rows.size() - 1   # before ESC
	if hop_row:
		rows.insert(3, HOP_ROW)   # after CREEP
		at += 1
	if f8_row != "":
		rows.insert(at, F8_HOST_ROW if f8_row == "host" else F8_GUEST_ROW)
	if f6_row:
		rows.insert(at, F6_ROW)
	rows.append(["H", "HINTS: ON" if hints_on else "HINTS: OFF"])
	rows.append(["B", "BRIGHTNESS"])
	# MU1: every player's own MASTER, MUSIC and EFFECTS (the settings panel's YOUR SOUND page).
	# ES1a: the announcer's voice is chosen on the same page.
	rows.append(["V", "SOUND AND ANNOUNCER VOICE"])
	# VC3: the microphone's own key (client/main.gd, client/mic.gd).
	rows.append(["M", "MICROPHONE ON / OFF"])
	return rows

## ES1c: the controls card keeps this many window pixels clear on every side.
const MENU_MARGIN := 16.0
const MENU_COL_GAP := 16

## ES1c: the card's rows in `cols` columns (1 or 2, the first column the longer): [{rows, key_w, act_w, x}] and the
## card's size in font pixels. MOVE3: `longer_first` gives the first of two columns one row more (menu_card uses it only
## when it reads larger, as when a wide key such as W IN A HIDE would otherwise open the second column).
func menu_card_dims(cols: int, longer_first := false) -> Dictionary:
	var all_rows := menu_rows()
	var per := ceili(all_rows.size() / float(cols)) + (1 if longer_first and cols == 2 else 0)
	var out: Array = []
	var x := 8
	for c in cols:
		var part := all_rows.slice(c * per, mini(all_rows.size(), (c + 1) * per))
		var key_w := 0
		var act_w := 0
		for row: Array in part:
			key_w = maxi(key_w, PixelFont.width(str(row[0])))
			act_w = maxi(act_w, PixelFont.width(str(row[1])))
		out.append({"rows": part, "key_w": key_w, "act_w": act_w, "x": x})
		x += key_w + 10 + act_w + MENU_COL_GAP
	var note_rows := 1 if menu_note != "" else 0
	var w := maxi(maxi(x - MENU_COL_GAP + 8, PixelFont.width(menu_note) + 16), PixelFont.width(menu_foot) + 16)
	var h := (per + 4 + note_rows) * 12 + 8
	return {"cols": out, "w": w, "h": h, "note_rows": note_rows, "per": per}

## The largest whole scale at which `dims` fits a window of `at_size` with MENU_MARGIN clear (0 when none).
static func menu_scale_for(dims: Dictionary, at_size: Vector2) -> float:
	return floor(minf((at_size.x - 2.0 * MENU_MARGIN) / float(dims["w"]), (at_size.y - 2.0 * MENU_MARGIN) / float(dims["h"])))

## ES1b/ES1c: the controls card in a window of `at_size`: one column, or two when two read larger (at 1280x720 one
## column only fits at scale 1, too small to read). The largest whole scale that fits with MENU_MARGIN clear, never
## under 1. {w, h, sc, origin, rect, cols, note_rows, per} (the drawing and tests/test_esc_card.gd use these).
## ROUGH1: `avoid` (window pixels; empty for none) is the caption up now: when the card at its best size would cover it,
## the card takes the space above the caption instead (or below, when that fits larger), never the caption's; only when
## it fits in neither at scale 1 does it keep the whole window.
func menu_card(at_size: Vector2, avoid := Rect2()) -> Dictionary:
	var d := _menu_card_in(Rect2(Vector2.ZERO, at_size))
	if avoid.size.y <= 0.0 or not (d["rect"] as Rect2).intersects(avoid):
		return d
	var best: Dictionary = {}
	for area: Rect2 in [Rect2(0.0, 0.0, at_size.x, avoid.position.y), Rect2(0.0, avoid.end.y, at_size.x, at_size.y - avoid.end.y)]:
		if area.size.y <= 2.0 * MENU_MARGIN:
			continue
		var c := _menu_card_in(area)
		if bool(c["fits"]) and (best.is_empty() or float(c["sc"]) > float(best["sc"])):
			best = c
	return d if best.is_empty() else best

## The card at the largest whole scale that fits `area` with MENU_MARGIN clear (never under 1; "fits" false when even
## scale 1 does not), centred in it.
func _menu_card_in(area: Rect2) -> Dictionary:
	var at_size := area.size
	var one := menu_card_dims(1)
	var two := menu_card_dims(2)
	var s1 := menu_scale_for(one, at_size)
	var s2 := menu_scale_for(two, at_size)
	var d := two if s2 > s1 else one
	var sc := maxf(1.0, maxf(s1, s2))
	var two_b := menu_card_dims(2, true)
	var s2b := menu_scale_for(two_b, at_size)
	if s2b > maxf(s1, s2):
		d = two_b
		sc = s2b
	if maxf(s1, maxf(s2, s2b)) < 1.0:
		# UX1: no layout fits at scale 1 with the margin (640 x 360): the one that fits the area itself, not one column
		# running off the top and bottom.
		for cand: Dictionary in [two, two_b, one]:
			if float(cand["w"]) <= at_size.x and float(cand["h"]) <= at_size.y:
				d = cand
				break
	var w: int = d["w"]
	var h: int = d["h"]
	var origin := area.position + Vector2(floorf((at_size.x - w * sc) * 0.5), floorf((at_size.y - h * sc) * 0.5))
	d["sc"] = sc
	d["origin"] = origin
	d["rect"] = Rect2(origin, Vector2(w, h) * sc)
	d["fits"] = maxf(s1, maxf(s2, s2b)) >= 1.0
	return d

## ROUGH1: the card as _draw_menu draws it now: clear of the caption when one is up.
func menu_card_now() -> Dictionary:
	return menu_card(size, subtitle_rect() if subtitle != "" else Rect2())

## ROUGH1: the one-line note's box (window pixels; the host's F6/F8 line as a run starts): at seven tenths of the
## height, or, when the caption up now would reach it, just above the caption (the caption keeps its size and place).
func note_rect() -> Rect2:
	var px := _scale()
	var w := PixelFont.width(note) * px
	var r := Rect2((size.x - w) * 0.5, size.y * 0.7, w, 9.0 * px)
	if subtitle != "":
		var sr := subtitle_rect()
		if r.grow(2.0 * px).intersects(sr):
			r.position.y = floorf(sr.position.y - 12.0 * px)
	return r

func _draw_menu() -> void:
	var card := menu_card_now()
	var title := "CONTROLS"
	var foot := menu_foot
	var gap := 10
	var note := menu_note
	var note_rows: int = card["note_rows"]
	var w: int = card["w"]
	var line := 12
	var h: int = card["h"]
	var sc: float = card["sc"]
	var origin: Vector2 = card["origin"]
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(origin, Vector2(w, h) * sc), Color(0.02, 0.02, 0.025, 0.88))
	var amber := Color("#ffd27a")
	var pale := Color("#f4f4ec")
	PixelFont.draw_shadowed(self, title, origin + Vector2(floorf((w - PixelFont.width(title)) / 2.0), 6) * sc, sc, amber)
	if note != "":
		PixelFont.draw_shadowed(self, note, origin + Vector2(floorf((w - PixelFont.width(note)) / 2.0), 6 + line) * sc, sc, Color(0.62, 0.64, 0.6))
	for col: Dictionary in card["cols"]:
		var key_w: int = col["key_w"]
		var cx: int = col["x"]
		var rows: Array = col["rows"]
		for i in rows.size():
			var row: Array = rows[i]
			var key: String = row[0]
			var act: String = row[1]
			var y := 6 + (i + 2 + note_rows) * line
			PixelFont.draw_shadowed(self, key, origin + Vector2(cx + key_w - PixelFont.width(key), y) * sc, sc, amber)
			PixelFont.draw_shadowed(self, act, origin + Vector2(cx + key_w + gap, y) * sc, sc, pale)
	if (Time.get_ticks_msec() / 600) % 2 == 0:
		PixelFont.draw_shadowed(self, foot, origin + Vector2(floorf((w - PixelFont.width(foot)) / 2.0), 6 + (int(card["per"]) + 3 + note_rows) * line) * sc, sc, amber)

## TEXT2 (rule B): the caption without the lines in `said` (compared without case), each caption line on its own
## row as main.gd joins them with a line break. The voice still plays; only its words are not drawn twice.
static func strip_caption(text: String, said: Array) -> String:
	if text == "" or said.is_empty():
		return text
	var drop := {}
	for l: Variant in said:
		drop[str(l).to_upper().strip_edges()] = true
	var keep: Array[String] = []
	for part: String in text.split("\n"):
		if not drop.has(part.to_upper().strip_edges()):
			keep.append(part)
	return "\n".join(keep)

## The subtitle's rows as drawn (upper case, only the font's characters, wrapped).
func _subtitle_rows() -> PackedStringArray:
	var text := subtitle.to_upper().replace("’", "'").replace("‘", "'").replace("…", "...")
	# A second caption line (the waiting car's names) starts on its own row.
	var rows := PackedStringArray()
	for part: String in text.split("\n"):
		var clean := ""
		for ch: String in part:
			if ch == " " or _known(ch):
				clean += ch
		rows.append_array(PixelFont.wrap(clean, subtitle_cols))
	return rows

## Letters in a row of the caption. BC2: a job's briefing (client/announcer.gd brief) has BRIEF_COLS, the most that is still
## drawn twice its size at 640 x 360, so that its two lines stay two.
const SUBTITLE_COLS := 38
const BRIEF_COLS := 48
var subtitle_cols := SUBTITLE_COLS
## While a bedtime film runs the caption lies over the lift's terminal, with letters of its own behind it: a solid backing.
var subtitle_solid := false

func subtitle_backing() -> Color:
	return Color(0, 0, 0, 1.0 if subtitle_solid else 0.45)

## PT4-HOST: the line that says the host is moving the crew (client/main.gd sets and clears it).
var move_note := ""

## The move line's box (window pixels): centred, its top at a fifth of the height, under the floor sign and the
## top corners' lines, far above the tallest subtitle box (tests/test_host_tools.gd checks both window sizes).
func move_note_rect() -> Rect2:
	var px := _scale()
	var w := (PixelFont.width(move_note) + 6.0) * px
	var h := 11.0 * px
	return Rect2(floorf((size.x - w) * 0.5), floorf(size.y * 0.2), w, h)

## The subtitle box (window pixels) for the subtitle as it is now (tests).
func subtitle_rect() -> Rect2:
	var l := _subtitle_layout()
	var sc := float(l["sc"])
	var h := (int(l["rows"]) * 10 + 4) * sc
	return Rect2((size.x - int(l["w"]) * sc) * 0.5, float(l["bottom"]) - h, int(l["w"]) * sc, h)

## Where the subtitle box's bottom edge sits in the bottom band (window pixels). AV7V: just above a prompt on the low row.
func _subtitle_bottom() -> float:
	var px := _scale()
	var y := minf(size.y * (0.87 if quota_line != "" else 0.91), slot_row_top() - 2.0 * px)
	if letterbox:
		return minf(y, size.y - floorf(size.y * 0.12) - 4.0 * px)   # clear of the lower bar, which is the skip line's
	if is_low() and prompt != "" and not black and not menu_on:
		y = minf(y, _prompt_y(px) - 6.0 * px)
	if skip_line != "":
		y = minf(y, skip_rect().position.y - 5.0 * px)
	return y

## AV7V: SPACE TO SKIP and its votes, while a reel may be skipped: a line of its own, in the wipe scene's lower bar, else
## on the low row (over a key line that is there); captions keep above it.
var skip_line := ""

func skip_rect() -> Rect2:
	var px := _scale()
	var w := PixelFont.width(skip_line) * px
	var y := size.y - floorf(size.y * 0.06) - 4.0 * px
	if not letterbox:
		y = floorf(size.y - 38.0 * px) - (16.0 * px if is_low() and prompt != "" else 0.0)
	return Rect2(floorf((size.x - w) * 0.5) - 4.0 * px, y - 2.0 * px, w + 8.0 * px, 12.0 * px)

func _draw_skip(px: float) -> void:
	if skip_line == "":
		return
	var r := skip_rect()
	if not letterbox:
		draw_rect(r, Color(0, 0, 0, 0.55))
	PixelFont.draw_shadowed(self, skip_line, r.position + Vector2(4, 2) * px, px, Color("#f4f4ec"))

## UX1: the top of the inventory's slot row with its hand notch (client/inventory_view.gd _draw: squares of 18 font
## pixels, 3 above the bottom edge; the notch 4 over them). Captions keep above it at every size.
func slot_row_top() -> float:
	var px := _scale()
	return floorf(size.y - 18.0 * px - 3.0 * px) - 4.0 * px

func _subtitle_top() -> float:
	return subtitle_rect().position.y

## POL-C, captions and prompts: a prompt for an action is never covered by a caption. Prompts keep their own band
## (prompt_band: the prompt and its bar, the call panel's line under it, the hide's line, the down lines and their bar);
## captions keep to the bottom band. Where the caption at its size would reach up into the prompts, it moves, never the
## prompt: first smaller, down to 2 (the smallest size that reads at 640 x 360), then, if it still does not
## fit under them, above the prompts at its own size; under them at the smallest size only when neither fits.
## {sc, w (font pixels), rows, bottom (window pixels), below}.
func _subtitle_layout() -> Dictionary:
	var rows := _subtitle_rows()
	var w := 10
	for r in rows:
		w = maxi(w, PixelFont.width(r))
	w += 6
	var n := rows.size()
	var nat := clampf(floor(size.x * 0.92 / w), 1.0, 4.0)
	var bottom := _subtitle_bottom()
	var out := {"sc": nat, "w": w, "rows": n, "bottom": bottom, "below": true}
	var band := prompt_band()
	if band.size.y <= 0.0:
		return out
	var gap := 3.0 * _scale()
	var lo := band.end.y + gap
	for sc: float in [nat, nat - 1.0, nat - 2.0]:
		if sc >= minf(2.0, nat) and bottom - (n * 10 + 4) * sc >= lo:
			out["sc"] = sc
			return out
	# Above the prompts: under the high notes (the host's move line, at a fifth of the height).
	var hi := size.y * 0.2 + 14.0 * _scale()
	# While you are down also above the ring in the middle, if there is room (not for a long caption in a small window).
	var above: Array[float] = [band.position.y - gap]
	if down_head != "":
		above.push_front(minf(above[0], size.y * 0.5 - (RING_RADIUS + RING_WIDTH) * _scale() - gap))
	for foot in above:
		for sc: float in [nat, nat - 1.0, 1.0]:
			if sc >= 1.0 and foot - (n * 10 + 4) * sc >= hi:
				return {"sc": sc, "w": w, "rows": n, "bottom": foot, "below": false}
	out["sc"] = 1.0
	return out

## POL-C: the band the prompts for an action take now (window pixels; an empty rect when none shows): the union of
## every one drawn this frame, as _draw places them.
func prompt_band() -> Rect2:
	var px := _scale()
	var band := Rect2()
	var any := false
	var parts: Array[Rect2] = []
	if prompt != "" and not black and not menu_on and not is_low():   # the low row: _subtitle_bottom
		var py := _prompt_y(px)
		parts.append(Rect2(0.0, py - 3.0 * px, size.x, 16.0 * px))
	if quota_line != "" and not black:
		var qy := _quota_y(px)
		parts.append(Rect2(0.0, qy - 3.0 * px, size.x, 13.0 * px))
	if seek_note != "" and not black and prompt == "":
		parts.append(Rect2(0.0, floorf(size.y * 0.66) - 3.0 * px, size.x, 13.0 * px))
	if down_head != "" and not black:
		var y := _down_y(px)
		for l: String in [down_line, down_line2]:
			if l != "":
				parts.append(Rect2(0.0, y - 3.0 * px, size.x, 16.0 * px))
				y += 16 * px
	for r in parts:
		band = r if not any else band.merge(r)
		any = true
	return band

func _draw_subtitle(_px: float) -> void:
	var rows := _subtitle_rows()
	var l := _subtitle_layout()
	var w := int(l["w"])
	var h := rows.size() * 10 + 4
	var sc := float(l["sc"])
	var origin := Vector2((size.x - w * sc) * 0.5, float(l["bottom"]) - h * sc)
	draw_rect(Rect2(origin, Vector2(w, h) * sc), subtitle_backing())
	for i in rows.size():
		var r: String = rows[i]
		var x := floorf((w - PixelFont.width(r)) / 2.0)
		var p := origin + Vector2(x, 2 + i * 10) * sc
		PixelFont.draw(self, r, p + Vector2(sc, sc), sc, Color(0, 0, 0, 0.7))
		PixelFont.draw(self, r, p, sc, Color("#f4f4ec"))

func _known(ch: String) -> bool:
	return PixelFont.known(ch)

func _draw_end() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.025))
	var w := 10
	for l: Dictionary in end_lines:
		w = maxi(w, PixelFont.width(l.text))
	w += 4
	var h := end_lines.size() * 11 + 2
	var sc := maxf(2.0, floor(minf(size.x * 0.8 / w, size.y * 0.7 / h)))
	var origin := Vector2((size.x - w * sc) * 0.5, (size.y - h * sc) * 0.5)
	for i in end_lines.size():
		var l: Dictionary = end_lines[i]
		var x := floorf((w - PixelFont.width(l.text)) / 2.0)
		var p := origin + Vector2(x, 2 + i * 11) * sc
		PixelFont.draw(self, l.text, p + Vector2(sc, sc), sc, Color(0, 0, 0, 0.6))
		PixelFont.draw(self, l.text, p, sc, Color("#ffd27a") if l.get("strong", false) else Color("#d8ddd9"))
