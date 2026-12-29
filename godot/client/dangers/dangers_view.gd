# Dangers (DG0) on screen: the base. client/main.gd makes one per floor that has a "dangers" block (net/protocol.gd
# "dg"; sim/dangers.gd block) and calls update() every frame and on_events() with the host's events. It makes one
# view per record (client/dangers/registry.gd), tells each its changes and events, shows the prompts kinds ask for,
# whites out a blinded player's own screen and staggers a stumbling one's camera (shake()). Everything here is the
# host's: times are host times, counted against the screen's estimate of the host clock.
extends Node3D

const Session = preload("res://net/session.gd")
const Registry = preload("res://client/dangers/registry.gd")
const DownView = preload("res://client/down_view.gd")
const Run = preload("res://sim/run.gd")
const WallDress = preload("res://client/clinic_dress.gd")
const FloorDress = preload("res://client/clinic_floor_dress.gd")
const AnnexFloorDress = preload("res://client/annex_floor_dress.gd")
const PlayroomFloorDress = preload("res://client/playroom_floor_dress.gd")
const Wear = preload("res://client/wear.gd")
const WearWard = preload("res://client/wear_ward.gd")
const BuildAhead = preload("res://client/build_ahead.gd")

## Set by client/main.gd each frame: the local player's id and whether the lift's blink or blackout darkens the floor.
var me := ""
var blink_dark := false
## The block as last seen, and the host time now.
var block: Dictionary = {}
var ht := 0.0
## The prompt for the local player this frame ("" for none), from a kind's ask.prompt.
var prompt := ""
## PZ1: set by client/main.gd each frame: where the local player looks from and to ({} when they can work nothing), the
## carried lamps lit now (client/lamp_view.gd beams) and the flares burning (client/flare_view.gd lights).
var look := {}
var lamps := {}
var flares := {}
## PZ5: where the floor's resident is drawn from ({x, y, z, level, ...}, or null), set by client/main.gd each frame: the
## playthings (client/dangers/playthings_view.gd) go quieter as it comes near, so whoever works one still hears it.
var resident: Variant = null
## PZ5: whether this screen's count is on, the counting aloud or the search (client/hide_view.gd count_phase; set by
## client/main.gd each frame): as long as it is, no plaything can be worked.
var counting := false
## PO2: whether the search is on, and whether the local player sits in a hide (set by client/main.gd each frame).
var searching := false
var hidden := false
## MP1c: whether F would get the local player into a hide here, and the run's live settings as this client has them, null for
## none (set by client/main.gd each frame). MP1d: whether that hide has room for them, and the spot before the hide each friend
## sits in (id -> Vector3).
var at_hide := false
var room_here := false
var fronts := {}
var tuning: Variant = null
## PZ1: the thing F would work this frame: its prompt ("" for none) and its number (-1), from a kind's press_of.
var press_prompt := ""
## AX1: the other players' figures (client/others_view.gd figures), for a view that puts something in their hands.
var figures := {}
var press := -1
## MP1d: set by a kind's press_of: F held is this thing's, but only tapped it gets into the hide before the player.
var tap_hides := false
## PZ3: whether F is down (set by client/main.gd each frame), and how full that prompt's bar is (-1: it has none).
var holding := false
var press_fill := -1.0
## WA1c: whether F kept down on it asks for it again (kind_view.gd press_again_of).
var press_again := false
## BL1c: whether the F that is down went down at what it is on now, and has its work there still before it: a look brings no F
## with it, and one press does one thing. F that went down where there was only something to read ("...IS WARMING") waits for the
## work that comes there (kind_view.gd press_waits). `f_told`: client/main.gd says itself when F goes down (went_down); else it is the frame `holding` begins.
var here := false
var f_told := false
## How long (s) an ask of now is on its way until the host judges it: its next tick at least (client/main.gd adds the line's).
var to_host := Session.TICK
## Looked away for no longer than this, the hand has not left it; a bar that stays full for longer has done all it will.
const GLANCE := 0.15
const FULL_FOR := 0.6
const F_IN_WORDS := "F  "
var _down: Array = []        # [record, number, words] F went down on; [] for none, or once it is done
var _down_as: Array = []     # the record as it then was
var _gone_at := -1.0         # since when it is not looked at (-1: it is)
var _full_at := -1.0
var _ask := false
var _was_down := false
var _shown := -1
## BC2: whether a danger beside this player gives its warning now (a kind's warns()): client/main.gd then shows no prompt
## and holds the voice.
var warning := false
## PZ2: whether the lights where the camera is are cut (client/dangers/breakers_view.gd), so the tubes' hum is gone there.
var hush := false
## SPD3: set by client/main.gd each frame: the car's doors are still shut on this floor, so nobody can see it. Then the
## views are made a few a frame (make_us microseconds, one at least), not all in the one frame the block came in.
var doors_shut := false
var make_us := 25000
## The floor's dressing drawn again clear of the dangers (_clear_dressing), behind the shut doors a little a frame too.
var _clearing: BuildAhead = null
## PZ2: how much of the near light a cut block asks for where the camera is (0 to 1), in place of near_dark's own reach
## round a dark region: only inside the block and in its doorways, so a lit corridor beside it never brightens and its
## walls tell nobody which block is out. -1 on a floor without the breakers.
var cut_near := -1.0
var _ctx: Dictionary = {}
var _views := {}
var _recs := {}
## The blind white-out: the player's CAUGHT SCENES SOFT setting (set by client/main.gd) halves its peak; a kind's view
## may set the tint (warm grey-white by default). It eases in over BLIND_IN and fades over the last BLIND_OUT.
var soft := false
var blind_tint := Color(0.93, 0.91, 0.86)
const BLIND_PEAK := 0.85
const BLIND_IN := 0.08
const BLIND_OUT := 0.6
var _white: TextureRect = null
var _blind_from := -1.0
var _blind_until := -1.0

func setup(ctx: Dictionary) -> void:
	_ctx = ctx
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	# A soft, uneven edge: a radial gradient, full in the middle, thinner towards the corners.
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1.0))
	g.set_color(1, Color(1, 1, 1, 0.55))
	g.add_point(0.62, Color(1, 1, 1, 0.92))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 0.95)
	tex.width = 128
	tex.height = 128
	_white = TextureRect.new()
	_white.texture = tex
	_white.stretch_mode = TextureRect.STRETCH_SCALE
	_white.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_white.modulate = Color(blind_tint, 0.0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_white)

## AX1: what the view of record `id` has to say to a scripted playthrough (its told()), or {}.
func told(id: int) -> Dictionary:
	return (_views[id] as Node).call("told") if _views.has(id) and (_views[id] as Node).has_method("told") else {}

## The white-out's alpha at host time `now` for a blind that began at `from` and ends at `until` (pure, for tests):
## eased in over BLIND_IN, held at the peak (half with `soft_on`), faded over the last BLIND_OUT.
static func blind_alpha(now: float, from: float, until: float, soft_on: bool) -> float:
	if from < 0.0 or now >= until:
		return 0.0
	var peak := BLIND_PEAK * (0.5 if soft_on else 1.0)
	var rise := clampf((now - from) / BLIND_IN, 0.0, 1.0)
	var fall := clampf((until - now) / BLIND_OUT, 0.0, 1.0)
	return peak * smoothstep(0.0, 1.0, rise) * fall

## (T14B, see update.) The dressing is to be drawn again clear of `b`'s dangers.
func clear_for(b: Dictionary) -> void:
	if _clearing != null:
		_clearing.finish()
	_clearing = BuildAhead.new([_clear_dressing.bind(b)] as Array[Callable])

## This frame's part of it: all that is left once the doors open. `busy`: the frame made a danger's view already.
func clear_some(busy: bool) -> void:
	if _clearing == null or (doors_shut and busy):
		return
	if (_clearing.work(make_us) if doors_shut else _clearing.finish()):
		_clearing = null

func _clear_dressing(b: Dictionary) -> void:
	await FloorDress.keep_clear(_ctx.get("level"), b)
	if BuildAhead.due(): await BuildAhead.next()
	# PZ1: and the Clinic's walls clear of the two-view lock (client/clinic_dress.gd keep_clear; nothing without one).
	await WallDress.keep_clear(_ctx.get("level"), b)
	if BuildAhead.due(): await BuildAhead.next()
	# DR3: the Annex's clocks and sprinklers likewise (client/annex_floor_dress.gd keep_clear; nothing elsewhere).
	await AnnexFloorDress.keep_clear(_ctx.get("level"), b)
	if BuildAhead.due(): await BuildAhead.next()
	# DR4: the Playroom's ceiling speakers and grilles likewise (client/playroom_floor_dress.gd keep_clear).
	await PlayroomFloorDress.keep_clear(_ctx.get("level"), b)
	if BuildAhead.due(): await BuildAhead.next()
	# WEAR1: the broken things of the deep floors are not drawn on a danger's spot (client/wear.gd; nothing higher up).
	Wear.keep_clear(_ctx.get("level"), b)
	# WEAR4: and on the Ward those of its worn houses (client/wear_ward.gd).
	WearWard.keep_clear(_ctx.get("ward_node"), b)

## One frame: the newest block (or null), the host time now, the local player's feet (or null) and the frame's delta.
func update(b: Variant, host_now: float, my_feet: Variant, delta: float) -> void:
	ht = host_now
	block = b if b is Dictionary else {}
	var seen := {}
	var first := false
	var later := false
	var from := Time.get_ticks_usec()
	for r: Dictionary in block.get("r", []):
		var id := int(r["id"])
		var v: Node = _views.get(id)
		if v == null and not _recs.has(id):
			if doors_shut and first and Time.get_ticks_usec() - from > make_us:
				later = true
				continue
			first = true
			seen[id] = true
			var script := Registry.script_of(StringName(str(r["kind"])))
			_recs[id] = r
			if script == null:
				continue
			v = script.new()
			v.set("base", self)
			v.set("rec_id", id)
			v.set("kind", StringName(str(r["kind"])))
			add_child(v)
			(v as Node3D).position = Vector3(float(r["x"]), float(r["y"]), float(r["z"]))
			(v as Node3D).rotation.y = float(r["yaw"])
			_views[id] = v
			v.call("build", r, _ctx)
			continue
		seen[id] = true
		var before: Dictionary = _recs.get(id, {})
		if v != null and (str(before.get("state")) != str(r["state"]) or float(before.get("since", 0.0)) != float(r["since"]) or before.get("n") != r["n"]):
			v.call("changed", r, before, ht)
		_recs[id] = r
	# T14B: a record shown for the first time: the Clinic's floor dressing is drawn again clear of every danger's spot
	# and marks (client/clinic_floor_dress.gd keep_clear; nothing on other floors). Only when one first shows.
	if first and not later:
		clear_for(block)
	clear_some(first)
	for id: int in _views.keys():
		if not seen.has(id) and block.has("r"):
			pass  # a record never disappears mid-floor; the next floor makes a new base
	for id: int in _views:
		if seen.has(id):
			(_views[id] as Node).call("frame", _recs[id], ht, delta)
			# DG0R3: its looping sounds muffled again through walls as the ear moves.
			if (_views[id] as Node).has_method("wall_check"):
				(_views[id] as Node).call("wall_check", Time.get_ticks_msec() / 1000.0)
	press_prompt = ""
	press = -1
	tap_hides = false
	press_fill = -1.0
	press_again = false
	here = false
	if not holding and _was_down:
		_down = []
	for id: int in _views:
		if seen.has(id):
			var pr: Array = (_views[id] as Node).call("press_of", _recs[id], look)
			if press < 0 and pr.size() == 2:
				press_prompt = str(pr[0])
				press = int(pr[1])
				if holding and not _was_down and not f_told:
					went_down(id)
					press_prompt = str(_down[2])
				var v: Node = _views[id]
				var from_press := bool(v.call("bar_from_press"))
				var again := bool(v.call("press_again_of", _recs[id]))
				here = _still_here(id, from_press, again)
				press_fill = float(v.call("press_fill_of", _recs[id], here and not _ask if from_press else holding))
				press_again = again or here and from_press and _ask and press_prompt.contains(F_IN_WORDS)
				if press_fill < 1.0:
					_full_at = -1.0
				elif _full_at < 0.0:
					_full_at = ht
	_was_down = holding
	if here:
		_gone_at = -1.0
	elif _gone_at < 0.0:
		_gone_at = ht
	warning = my_feet is Vector3 and _views.keys().any(func(id: int) -> bool: return seen.has(id) and bool((_views[id] as Node).call("warns", _recs[id], my_feet)))
	prompt = ""
	if my_feet is Vector3:
		for p: Array in block.get("prompts", []):
			var r: Variant = _recs.get(int(p[0]))
			if r is Dictionary and Vector3(float(r["x"]), float(r["y"]), float(r["z"])).distance_to(my_feet) <= float(p[2]):
				prompt = str(p[1])
				break
	if _white != null:
		var f: Variant = fx_of(me, "blind")
		if f is Array:
			if _blind_from < 0.0 or float(f[2]) > _blind_until + 0.05 and ht >= _blind_until:
				_blind_from = ht
			_blind_until = float(f[2])
		elif ht >= _blind_until:
			_blind_from = -1.0
		_white.modulate = Color(blind_tint, blind_alpha(ht, _blind_from, _blind_until, soft))

## BL1c: F has gone down on what the prompt was about, and the host is asked for it; `id` -1: the one shown now.
func went_down(id := -1) -> void:
	_down = [id if id >= 0 else _shown, press, press_prompt] if press >= 0 else []
	var held := _asked_words()
	if held != "":
		_down[2] = held
	_down_as = []
	_gone_at = -1.0
	_full_at = -1.0
	_ask = false

func let_go() -> void:
	_down = []

## The host has been asked once more: the bar begins with that.
func asked() -> void:
	_ask = false
	_asked_words()

func _asked_words() -> String:
	return str((_views[int(_down[0])] as Node).call("asked_of", _recs[int(_down[0])])) if not _down.is_empty() and _views.has(int(_down[0])) else ""

## Whether the F that is down went down on thing `number` of record `id`, and has not been let go or done all it will.
func f_is_on(id: int, number: int) -> bool:
	return holding and not _down.is_empty() and int(_down[0]) == id and int(_down[1]) == number

func _ask_anew() -> void:
	_ask = true
	_full_at = -1.0

func _still_here(id: int, from_press: bool, again: bool) -> bool:
	_shown = id
	if not holding or _down.is_empty() or int(_down[0]) != id or int(_down[1]) != press:
		return false
	var rec: Dictionary = _recs[id]
	var words := str(_down[2])
	if not press_prompt.contains(F_IN_WORDS):
		_ask_anew()
		return true
	if not words.contains(F_IN_WORDS) and bool((_views[id] as Node).call("press_waits")):
		_down[2] = press_prompt
		_ask_anew()
	elif press_prompt.get_slice("HOLD F", 1) != words.get_slice("HOLD F", 1):   # (what stands before it may change: TAP F  HIDE)
		_down = []
		return false
	elif from_press and _gone_at >= 0.0 and ht - _gone_at > GLANCE:
		if not again and (_full_at >= 0.0 or not _down_as.is_empty() and _down_as != [rec["state"], rec["n"]]):
			_down = []
			return false
		_ask_anew()
	if from_press and _full_at >= 0.0 and ht - _full_at > FULL_FOR:
		_down = []
		return false
	_down_as = [rec["state"], (rec["n"] as Array).duplicate()]
	return true

## The host's events: each danger event goes to its record's view.
func on_events(events: Array) -> void:
	for e: Dictionary in events:
		var ty := str(e.get("type", ""))
		if not ty.begins_with("danger") or not e.has("id"):
			continue
		var v: Node = _views.get(int(e["id"]))
		if v != null:
			v.call("event", e, ht)
			if ty == "dangerHold" or ty == "dangerStumble":
				_ask_lurch(e, v)

## A player's running effect [id, kind, until] or null; `kind` ("" any) picks one when several run (hold and blind).
func fx_of(id: String, kind := "") -> Variant:
	for f: Array in block.get("fx", []):
		if str(f[0]) == id and float(f[2]) > ht and (kind == "" or str(f[1]) == kind):
			return f
	return null

## The hint line on a pinned player's down screen: the text of a negative-reach prompt of the record that pinned them
## (pin [id, style, x, y, z, record id]); "" when that record asks none. Never another record's hint.
static func hint_for(b: Dictionary, pin: Array) -> String:
	if pin.size() < 6:
		return ""
	for p: Array in b.get("prompts", []):
		if float(p[2]) < 0.0 and int(p[0]) == int(pin[5]):
			return str(p[1])
	return ""

## A player's pin [id, style, x, y, z, record id] or null.
func pin_of(id: String) -> Variant:
	return pin_in(block, id)

static func pin_in(b: Dictionary, id: String) -> Variant:
	for p: Array in b.get("pins", []):
		if str(p[0]) == id:
			return p
	return null

## POL1: what a hung player reads a crewmate does: stand under them (the run's heal reach is flat, from the spot under
## the hung body, sim/run.gd HEAL_REACH) and hold F. It said only that a crewmate can cut them down, and before that
## "HOLD F BESIDE YOU", which is loose for someone hanging overhead.
const HANG_LINE := "A CREWMATE BELOW CAN CUT YOU DOWN"

## DG0R4: the down screen's words (client/down_view.gd `dv`, already updated this frame from snapshot `s`) for a
## danger's pinned player. A cut down or pull up is never counted as a heal (sim/run.gd: free on floors with counted
## heals), so for a pinned crewmate the helper reads the plain action and its bar, never "NO HEALS LEFT" nor a heal
## count; the pinned player reads who may cut them down or pull them up, and who is doing it. `holding`: F held.
static func down_words(dv: Object, b: Dictionary, my: String, s: Dictionary, holding: bool) -> void:
	var target := str(dv.get("target"))
	var pin: Variant = pin_in(b, target) if target != "" else null
	var prompt := str(dv.get("prompt"))
	if pin is Array and (prompt == DownView.NO_HEALS or prompt.begins_with("HOLD F TO HELP")):
		dv.set("prompt", "HOLD F TO CUT THEM DOWN" if str(pin[1]) == "hang" else "HOLD F TO PULL THEM UP")
		var fill := 0.0
		var downs: Variant = s.get("downs")
		var row: Variant = DownView._row((downs as Dictionary)["down"], target) if downs is Dictionary else null
		if holding and row is Dictionary and str(row["healer"]) == my and row["healFrom"] != null:
			fill = clampf((float(s.get("hostNow", 0.0)) - float(row["healFrom"])) / float(row.get("healFor", Run.HEAL_TIME)), 0.0, 1.0)
		dv.set("fill", fill)
	var mine: Variant = pin_in(b, my)
	if mine is Array and str(dv.get("line2")) != "":
		var hang := str(mine[1]) == "hang"
		dv.set("line2", hint_for(b, mine))
		var line := str(dv.get("line"))
		if line.begins_with("A CREWMATE CAN HOLD F") or line == DownView.NO_HEALS:
			dv.set("line", HANG_LINE if hang else "A CREWMATE CAN PULL YOU UP")
		elif line.ends_with(" IS HELPING YOU UP"):
			dv.set("line", line.trim_suffix(" IS HELPING YOU UP") + (" IS CUTTING YOU DOWN" if hang else " IS PULLING YOU UP"))

## DG0R4: the players a kind's view draws itself while they are pinned (its draws_pinned(pin) says so), id -> true. The
## game's own lying figure of each (client/others_view.gd) is hidden while it is here, on every screen, and drawn again
## as soon as the pin ends or the view goes.
func self_drawn() -> Dictionary:
	var out := {}
	for p: Array in block.get("pins", []):
		var v: Node = _views.get(int(p[5])) if p.size() > 5 else null
		if v != null and v.has_method("draws_pinned") and bool(v.call("draws_pinned", p)):
			out[str(p[0])] = true
	return out

## The camera's stagger (radians of roll) for the local player's stumble, 0 otherwise; plus (DG0R4) a kind's lurch.
func shake() -> float:
	var roll := lurch_now().x
	var f: Variant = fx_of(me, "stumble")
	if not f is Array:
		return roll
	var left := float(f[2]) - ht
	return sin(left * 18.0) * 0.06 * clampf(left, 0.0, 1.0) + roll

## DG0R4, the hold's camera lurch: a kind's view may answer a dangerHold or dangerStumble event of its own on the local
## player with lurch(e) -> Vector2(roll, dip) in degrees (default none). The base then eases the victim's own camera
## over the hold's host time: a quick lean in (LURCH_IN of the hold), held, and eased back out by its end. At most
## LURCH_MAX degrees each way; halved with CAUGHT SCENES SOFT. It ends with the hold (a pin, or the hold gone, stops it).
const LURCH_MAX := 6.0
const LURCH_IN := 0.2
## [from, until, roll rad, dip rad] or empty.
var _lurch: Array = []

## The lurch's weight (0..1) at `u` (0 at the hold's start, 1 at its end): eased in over LURCH_IN, out over the rest.
static func lurch_weight(u: float) -> float:
	if u <= 0.0 or u >= 1.0:
		return 0.0
	if u < LURCH_IN:
		return smoothstep(0.0, LURCH_IN, u)
	return 1.0 - smoothstep(LURCH_IN, 1.0, u)

## (roll, pitch) radians for the local camera now: roll added by shake(), the dip by client/main.gd to the pitch.
func lurch_now() -> Vector2:
	if _lurch.is_empty():
		return Vector2.ZERO
	var from := float(_lurch[0])
	var until := float(_lurch[1])
	if ht >= until or (fx_of(me, "hold") == null and fx_of(me, "stumble") == null) or pin_of(me) != null:
		if ht >= until:
			_lurch = []
		return Vector2.ZERO
	var w := lurch_weight((ht - from) / maxf(1e-3, until - from)) * (0.5 if soft else 1.0)
	return Vector2(float(_lurch[2]), float(_lurch[3])) * w

func _ask_lurch(e: Dictionary, v: Node) -> void:
	if str(e.get("playerId", "")) != me or not v.has_method("lurch"):
		return
	var a: Variant = v.call("lurch", e)
	if not a is Vector2 or (a as Vector2) == Vector2.ZERO:
		return
	var deg := (a as Vector2).clamp(Vector2(-LURCH_MAX, -LURCH_MAX), Vector2(LURCH_MAX, LURCH_MAX))
	_lurch = [float(e.get("t", ht)), float(e.get("until", ht)), deg_to_rad(deg.x), deg_to_rad(deg.y)]

## Whether the room's light is on at `at` now (see kind_view.gd lit()).
func lit(at: Vector3) -> bool:
	if blink_dark:
		return false
	for r: Array in block.get("dark", []):
		if ht >= float(r[6]) and ht < float(r[5]) and at.x >= float(r[1]) and at.x <= float(r[3]) and at.z >= float(r[2]) and at.z <= float(r[4]):
			if int(r[0]) == (1 if at.y > 1.6 else 0):
				return false
	return true

func my_id() -> String:
	return me

# DG0D: the near light (client/main.gd near_light: things within its reach of the camera keep a little light on this
# screen when it is dark, as in the blink). A danger's dark region brings it on round the camera, and nothing else of
# the blink. main.gd sets these after its light block each frame, so a view's frame() reads the previous frame's.
## Where the near light is (the camera, world) and how far it reaches now (0: off).
var near_at := Vector3.ZERO
var near_reach := 0.0

## How much a danger dark region asks of the near light at `at` on `level` (0 to 1): 1 inside a live region or within
## half of `reach` of one, easing to 0 at `reach`, so walking up to a dark stretch brings it on without a pop.
static func near_dark(b: Dictionary, host_now: float, level: int, at: Vector3, reach: float) -> float:
	var w := 0.0
	if reach <= 0.0:
		return 0.0
	for r: Array in b.get("dark", []):
		if int(r[0]) != level or host_now < float(r[6]) or host_now >= float(r[5]):
			continue
		var dx := maxf(0.0, maxf(float(r[1]) - at.x, at.x - float(r[3])))
		var dz := maxf(0.0, maxf(float(r[2]) - at.z, at.z - float(r[4])))
		var d := sqrt(dx * dx + dz * dz)
		w = maxf(w, clampf((reach - d) / (0.5 * reach), 0.0, 1.0))
	return w

## The test channel: the records as this screen has them.
func describe() -> Array:
	var out: Array = []
	for r: Dictionary in block.get("r", []):
		out.append(r)
	return out
