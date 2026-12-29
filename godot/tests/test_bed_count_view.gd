# BC1 on screen: the bed count's beds, patients, curtains and register (client/dangers/bed_count_view.gd) and the required
# job's words (client/job_view.gd, client/quota_view.gd, client/announcer.gd). The rules are tests/prop_bed_count.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const LiveSettings = preload("res://sim/settings.gd")
const Me = preload("res://tests/test_bed_count_view.gd")
const Rules = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const View = preload("res://client/dangers/bed_count_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const JobView = preload("res://client/job_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const Announcer = preload("res://client/announcer.gd")
const Lift = preload("res://client/lift.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Pose = preload("res://net/pose.gd")
const Move = preload("res://sim/move.gd")
const WallDress = preload("res://client/clinic_dress.gd")
const FloorDress = preload("res://client/clinic_floor_dress.gd")
const Hud = preload("res://client/hud.gd")
const GameScene = preload("res://main.tscn")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Frames = preload("res://tests/test_main_frames.gd")

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _bed(state := &"open", n: Array = [1, 0, 0, 0, 1, 1], since := 0.0, yaw := 0.0, id := 0) -> Dictionary:
	return {"id": id, "kind": "bed_count", "x": 10.0 + 4.0 * id, "y": 0.0, "z": 20.0, "level": 0, "yaw": yaw, "state": String(state), "since": since, "n": n}

static func _reg(state := &"closed", n: Array = [0, 0, 0, 0, 0]) -> Dictionary:
	return {"id": 9, "kind": "bed_count", "x": 40.0, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": String(state), "since": 0.0, "n": n}

static func _base(recs: Array, ht := 0.0) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup({})
	v.update({"r": recs}, ht, null, 0.0)
	return v

static func _look(rec: Dictionary, from: Vector3, at: Vector3) -> Dictionary:
	var eye := Rules.point_of(rec, from)
	var d := Rules.point_of(rec, at) - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

static func _bone(v: View, name: String) -> Vector3:
	var sk := v.patient.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var i := sk.find_bone(name)
	return (v._in_view(sk) * sk.get_bone_global_pose(i)).origin if i >= 0 else Vector3.INF

# --- the bed -----------------------------------------------------------------------------------------------

func test_the_curtain_hides_the_patient_until_it_is_drawn_back(t: T) -> void:
	var rec := _bed(&"drawn", [3, 0, 0, 0, 0, 1])
	var b := _base([rec])
	var v: View = b._views[0]
	t.check(v.patient != null and v.player != null, "the patient's model is in this build")
	t.eq([v.patient.visible, v.band.visible, v.cloth.get_shader_parameter("open")], [false, false, 0.0], "drawn round it: nobody is drawn behind it, whatever the eye's height")
	t.eq(v.get_node("Plate").get_meta(&"says"), ["BED", "3"], "its number hangs outside")
	var open := _bed(&"open", [3, 0, 0, 0, 1, 1], 5.0)
	b.update({"r": [open]}, 5.35, null, 0.016)
	var half := float(v.cloth.get_shader_parameter("open"))
	t.check(half > 0.3 and half < 0.95 and v.patient.visible, "halfway through it runs back (%.2f)" % half)
	b.update({"r": [open]}, 7.0, null, 0.016)
	t.eq(float(v.cloth.get_shader_parameter("open")), 1.0, "and stays back")
	b.free()

func test_the_words_at_each_thing(t: T) -> void:
	for side: int in [1, -1]:
		for yaw: float in [0.0, PI / 2.0]:
			var rec := _bed(&"drawn", [1, 0, 0, 0, 0, side], 0.0, yaw)
			var reg := _reg()
			var b := _base([rec, reg])
			var foot := Vector3(0, 1.6, Bay.DEEP + 0.5)
			var beside := Vector3((Bay.HALF + 0.45) * side, 1.6, 1.15)
			var ask := func(r: Dictionary, from: Vector3, at: Vector3) -> Array:
				b.look = _look(r, from, at)
				b.update({"r": [r if r != reg else rec, reg]}, 20.0, null, 0.016)
				return [b.press_prompt, b.press, b.press_fill >= 0.0]
			t.eq(ask.call(rec, foot, Vector3(0, 1.4, 1.0)), [View.DRAW, 0, false], "at the curtain")
			t.eq(ask.call(rec, foot, Vector3(0, 1.6, 6.0)), ["", -1, false], "with one's back to it: nothing")
			rec = _bed(&"open", [1, 0, 0, 0, 1, side], 0.0, yaw)
			t.eq(ask.call(rec, beside, Vector3(0.36 * side, 0.78, 1.12)), [View.READ_BAND, 0, true], "beside the arm")
			rec = _bed(&"open", [1, 1, 417, 71, 1, side], 0.0, yaw)
			t.eq(ask.call(rec, foot, Rules.FOOT_PLATE), [View.VOID_IT, 1, true], "at the foot, once the band is read")
			t.eq(ask.call(rec, beside, Vector3(0.36 * side, 0.78, 1.12)), ["", -1, false], "the band is not read twice")
			t.eq(ask.call(reg, Vector3(0, 1.6, 1.0), Rules.BOOK), [View.READ_BOOK, Rules.REGISTER, false], "at the register")
			b.free()

## BL1c: the F that drew the curtain reads no band: no bar until it goes down again.
func test_the_f_that_drew_the_curtain(t: T) -> void:
	var rec := _bed(&"drawn", [1, 0, 0, 0, 0, 1])
	var b := _base([rec, _reg()])
	b.look = _look(rec, Vector3(0, 1.6, Bay.DEEP + 0.5), Vector3(0, 1.4, 1.0))
	b.holding = true
	b.update({"r": [rec, _reg()]}, 20.0, null, 0.016)
	t.eq(b.press_prompt, View.DRAW, "F down at the curtain")
	rec = _bed(&"open", [1, 0, 0, 0, 1, 1], 20.1)
	b.look = _look(rec, Vector3(Bay.HALF + 0.45, 1.6, 1.15), Vector3(0.36, 0.78, 1.12))
	var at := 21.0
	for down: bool in [true, false, true]:
		b.holding = down
		for more: float in [0.1, Rules.READ * 0.5]:
			at += more
			b.update({"r": [rec, _reg()]}, at, null, 0.016)
		if at < 21.1 + Rules.READ:
			t.eq([b.press_prompt, b.press_fill, b.press_again], [View.READ_BAND, 0.0, false], "F still down: no bar on the band")
	t.check(b.press_prompt == View.READ_BAND and absf(b.press_fill - 0.5) < 0.01, "a new press fills it (%.2f)" % b.press_fill)
	b.free()

## MP1c: the bar is full when the host is satisfied, whatever its live setting.
func test_the_bar_follows_the_hosts_setting(t: T) -> void:
	var rec := _bed(&"open", [1, 0, 0, 0, 1, 1])
	var b := _base([rec, _reg()])
	b.tuning = LiveSettings.make({Rules.S_READ: 3.0})
	b.holding = true
	b.look = _look(rec, Vector3(Bay.HALF + 0.45, 1.6, 1.15), Vector3(0.36, 0.78, 1.12))
	for at: float in [20.0, 21.5]:
		b.update({"r": [rec, _reg()]}, at, null, 0.016)
	t.check(b.press == 0 and absf(b.press_fill - 0.5) < 0.01, "a band read in 3 s: half full after half of it (%.2f)" % b.press_fill)
	b.free()

func test_what_was_read_stands_on_the_band_and_the_chart(t: T) -> void:
	for side: int in [1, -1]:
		var b := _base([_bed(&"open", [2, 0, 0, 0, 1, side])], 10.0)
		var v: View = b._views[0]
		t.eq([v.chart.get_meta(&"says"), v.band.get_meta(&"says")], [["BED 2"], []], "unread: its number and nothing else")
		b.update({"r": [_bed(&"open", [2, 1, 417, 71, 1, side])]}, 11.0, null, 0.016)
		t.eq(v.chart.get_meta(&"says"), ["BED 2", "NO 417", "12 MAR"], "read: on the chart")
		t.eq(v.band.get_meta(&"says"), ["NO 417", "12 MAR"], "and on the band")
		var wrist := Vector3(Rules.WRIST.x * side, Rules.WRIST.y, Rules.WRIST.z)
		t.check(v.band.position.distance_to(wrist) < 0.06, "the writing lies on the wrist the rules know (%.3f m off)" % v.band.position.distance_to(wrist))
		t.check(v.band.basis.z.y > 0.9 and v.band.basis.determinant() > 0.0, "face up and not mirrored, whichever side the arm is")
		t.check((v.band.basis.y).dot(Vector3(-side, 0, 0)) > 0.8, "its lines the right way up for whoever stands on that side")
		b.update({"r": [_bed(&"open", [2, 2, 417, 71, 1, side])]}, 12.0, null, 0.016)
		t.check("VOID" in v.chart.get_meta(&"says"), "voided: stamped")
		b.free()

func test_the_register_shows_its_numbers_once_read(t: T) -> void:
	var b := _base([_reg()])
	var v: View = b._views[9]
	t.eq(v.pages.map(func(p: Node) -> Array: return p.get_meta(&"says")), [["PATIENTS"], ["NUMBERS"]], "shut to the eye until it is read")
	b.update({"r": [_reg(&"book", [104, 417, 233, 417, 580])]}, 1.0, null, 0.016)
	t.eq(v.pages.map(func(p: Node) -> Array: return p.get_meta(&"says")), [["PATIENTS", "NO 104", "NO 417", "NO 233"], ["NUMBERS", "NO 417", "NO 580"]], "then its numbers, in its order")
	b.free()

# --- the living ------------------------------------------------------------------------------------------------

func test_the_warning_and_the_swipe_as_the_host_times_them(t: T) -> void:
	for side: int in [1, -1]:
		var b := _base([_bed(&"stir", [1, 0, 0, 0, 1, side], 10.0)], 10.0)
		var v: View = b._views[0]
		var at := func(state: StringName, secs: float) -> void:
			b.update({"r": [_bed(state, [1, 0, 0, 0, 1, side], 10.0)]}, 10.0 + secs, null, 0.016)
		at.call(&"stir", 0.0)
		var hip := _bone(v, "hip")
		var lay := _bone(v, "head").y
		var rest := _bone(v, "hand.R") if _bone(v, "hand.R").is_finite() else _bone(v, "hand_R")
		var hand := func() -> Vector3: return _bone(v, "hand.R") if _bone(v, "hand.R").is_finite() else _bone(v, "hand_R")
		at.call(&"stir", 0.6)
		t.check((hand.call() as Vector3).y > rest.y + 0.12 and absf((hand.call() as Vector3).x) > absf(rest.x) + 0.05, "by 0.6 s of the warning the hand is up on the rail (%s from %s)" % [hand.call(), rest])
		t.check(_bone(v, "head").y < 1.2, "and it still lies down")
		at.call(&"rise", Rules.SWIPE)
		var out: Vector3 = hand.call()
		t.check(_bone(v, "head").y > lay + 0.3, "when the arm lands it sits up (head at %.2f m from %.2f)" % [_bone(v, "head").y, lay])
		t.check(out.x * side > 0.6, "and the arm is out over its own side of the bed (%.2f m)" % (out.x * side))
		t.check(_bone(v, "hip").distance_to(hip) < 0.03, "its hips never leave the bed")
		at.call(&"rise", Rules.RISE)
		t.check(_bone(v, "head").y < 1.2 and (hand.call() as Vector3).distance_to(rest) < 0.12, "at the end of it, it has sunk back and the band can be read (%.3f m)" % (hand.call() as Vector3).distance_to(rest))
		b.free()

func test_the_warning_is_seen(t: T) -> void:
	# With the sound off: the hand has left the sheet by so much within prop_bed_count's SEEN.
	var b := _base([_bed(&"stir", [1, 0, 0, 0, 1, 1], 10.0)], 10.0)
	var v: View = b._views[0]
	var hand := func() -> Vector3: return _bone(v, "hand.R") if _bone(v, "hand.R").is_finite() else _bone(v, "hand_R")
	var lay: Vector3 = hand.call()
	var at := -1.0
	for i in 60:
		b.update({"r": [_bed(&"stir", [1, 0, 0, 0, 1, 1], 10.0)]}, 10.0 + i / 60.0, null, 0.016)
		if (hand.call() as Vector3).distance_to(lay) >= 0.05:
			at = i / 60.0
			break
	t.note("the hand is 5 cm off the sheet after %.2f s" % at)
	t.check(at >= 0.0 and at <= preload("res://tests/prop_bed_count.gd").SEEN, "the hand moves early in the warning (%.2f s)" % at)
	b.free()

func test_a_screen_that_comes_late_draws_the_same(t: T) -> void:
	for row: Array in [[&"open", 2], [&"open", 3], [&"stir", 1], [&"rise", 1], [&"sunk", 1]]:
		var rec := _bed(row[0], [1, 0, 0, 0, row[1], 1], 100.0)
		var early := _base([rec], 100.0)
		for k in 12:
			early.update({"r": [rec]}, 100.0 + 0.07 * k, null, 0.07)
		var late := _base([rec], 100.0 + 0.77)
		late.update({"r": [rec]}, 100.77, null, 0.016)
		# Only the host's time moves it: at the same host time, later by this machine's clock, the clip is at the same second.
		var there := View.clip_of(rec, 100.77)
		OS.delay_msec(7)
		t.eq(View.clip_of(rec, 100.77), there, "%s, look %d: no clock of its own" % [row[0], row[1]])
		for bone: String in ["head", "chest"]:
			t.check(_bone(early._views[0], bone).distance_to(_bone(late._views[0], bone)) < 0.002, "%s, look %d: the %s is where it is for the rest" % [row[0], row[1], bone])
		early.free()
		late.free()

func test_a_springer_looks_like_the_dead(t: T) -> void:
	# All a screen is told of it before it stirs is the look, and that says still.
	t.eq(View.clip_of(_bed(&"open", [1, 0, 0, 0, Rules.STILL, 1]), 50.0), [&"still", 0.0], "still")
	t.eq(View.clip_of(_bed(&"open", [1, 0, 0, 0, Rules.BREATHES, 1]), 50.0)[0], &"breathe", "one that breathes")
	t.eq(View.clip_of(_bed(&"open", [1, 0, 0, 0, Rules.TURNS, 1]), 50.0)[0], &"turn", "one that turns its head")

## What the light beside the bed is on every thing it falls on: [where from the bed (x to the arm's side), how strong].
static func _side_lights(v: View) -> Array:
	var side := signf(float((v.base._recs[v.rec_id]["n"] as Array)[Rules.SIDE]))
	var out: Array = []
	var mats: Array = v.side_lit.map(func(row: Array) -> ShaderMaterial: return row[0])
	mats.append(v.band.material_override)
	for m: ShaderMaterial in mats:
		var at: Vector3 = v.global_transform.affine_inverse() * (m.get_shader_parameter("side_at") as Vector3)
		out.append([(at * Vector3(side, 1, 1)).snapped(Vector3.ONE * 0.001), snappedf(float(m.get_shader_parameter("side_on")), 0.0001)])
	return out

func test_the_light_beside_the_bed_is_the_same_in_every_open_bay(t: T) -> void:
	var want: Array = []
	for side: int in [1, -1]:
		for yaw: float in [0.0, PI / 2.0]:
			# Everything a screen can be told of a bay with its curtain back: who lies in it, read or not, and through the warning.
			for row: Array in [[&"open", Rules.STILL, 0], [&"open", Rules.BREATHES, 0], [&"open", Rules.TURNS, 0], [&"open", Rules.STILL, 1], [&"stir", Rules.STILL, 0], [&"rise", Rules.STILL, 0], [&"sunk", Rules.STILL, 1]]:
				var b := _base([_bed(row[0], [4, row[2], 417 * int(row[2]), 71 * int(row[2]), row[1], side], 10.0, yaw)], 30.0)
				var got := _side_lights(b._views[0])
				if want.is_empty():
					want = got
				t.eq(got, want, "%s, look %d, side %d: as in any other bay" % [row[0], row[1], side])
				b.free()
	t.check(want.size() >= 4 and want.all(func(l: Array) -> bool: return float(l[1]) > 0.0), "it falls on the patient, the bed and the band (%s)" % str(want))
	var b := _base([_bed(&"drawn", [1, 0, 0, 0, 0, 1])], 30.0)
	t.check(_side_lights(b._views[0]).all(func(l: Array) -> bool: return float(l[1]) == 0.0), "behind a drawn curtain it is out, so nothing shows under the hem")
	b.free()

func test_the_light_reaches_the_hand_on_the_rail_and_the_eyes(t: T) -> void:
	for side: int in [1, -1]:
		var b := _base([_bed(&"stir", [1, 0, 0, 0, 1, side], 10.0)], 10.9)
		var v: View = b._views[0]
		var lamp := Vector3(View.SIDE_LIGHT.x * side, View.SIDE_LIGHT.y, View.SIDE_LIGHT.z)
		var hand := _bone(v, "hand.R") if _bone(v, "hand.R").is_finite() else _bone(v, "hand_R")
		for at: Array in [["hand", hand], ["head", _bone(v, "head")]]:
			var near := 1.0 - lamp.distance_to(at[1]) / 1.7
			t.check(View.SIDE_STRENGTH * near * near >= 0.5, "the %s is in it (%.2f)" % [at[0], View.SIDE_STRENGTH * near * near])
		b.free()

func test_every_sound_is_there(t: T) -> void:
	for name: String in ["curtain", "breathe", "stir", "lunge", "hit", "stamp"]:
		t.check(View._sound(name) != null, "%s.ogg" % name)
	t.check(View._sound("stir").get_length() >= Rules.WARN_LEAST, "the warning is heard for as long as the shortest there may be")
	var b := _base([_bed(&"stir", [1, 0, 0, 0, 1, 1])])
	var v: View = b._views[0]
	var before := v.get_child_count()
	b.on_events([{"type": "dangerCue", "id": 0, "cue": "stir", "t": 0.0}])
	t.eq(v.get_child_count(), before + 1, "the cue plays it at the bed")
	b.free()

func test_no_two_curtains_sound_the_same(t: T) -> void:
	var takes: Array = []
	for plate in range(1, Rules.BEDS_DEEP + 1):
		# Whoever lies there and whoever listens: the take goes by the bed's number and nothing else.
		var mine: Array = []
		for look: int in [Rules.STILL, Rules.BREATHES, Rules.TURNS]:
			var b := _base([_bed(&"open", [plate, 0, 0, 0, look, 1], 0.0, 0.0, look)])
			var v: View = b._views[look]
			v.event({"type": "dangerCue", "id": look, "cue": "curtain", "t": 0.0}, 0.0)
			var p := v.get_child(v.get_child_count() - 1) as AudioStreamPlayer3D
			t.eq([p.stream, p.volume_db], [View._sound("curtain"), Sfx.BASE_DB], "bed %d: the one recording, at its own level" % plate)
			mine.append([v.take_of(View.CURTAIN_TAKES), p.pitch_scale])
			b.free()
		t.check(mine.all(func(m: Array) -> bool: return m == mine[0]), "bed %d: the same whoever lies in it" % plate)
		takes.append(mine[0][0])
		t.check(is_equal_approx(float(mine[0][1]), float(takes[-1][1])) and float(takes[-1][0]) <= 0.12 and absf(float(takes[-1][1]) - 1.0) <= 0.12, "bed %d: a little off, no more (%s)" % [plate, str(takes[-1])])
	for i in takes.size():
		for j in i:
			t.check(absf(float(takes[i][1]) - float(takes[j][1])) >= 0.029, "beds %d and %d differ to the ear (%s, %s)" % [j + 1, i + 1, takes[j], takes[i]])

# --- the warning has the screen and the ear to itself -------------------------------------------------------------------

func test_the_warning_is_for_whoever_stands_at_the_bed(t: T) -> void:
	for row: Array in [[&"drawn", false], [&"open", false], [&"stir", true], [&"rise", true], [&"sunk", false]]:
		var rec := _bed(row[0], [1, 0, 0, 0, 0 if row[0] == &"drawn" else 1, 1], 0.0, PI / 2.0)
		var b := _base([rec])
		for at: Array in [[Vector3(Bay.HALF + 0.45, 0, 1.15), true], [Vector3(0, 0, Bay.DEEP + 0.5), true], [Vector3(0, 0, Rules.HIP + 5.0), false]]:
			b.update({"r": [rec]}, 0.5, Rules.point_of(rec, at[0]), 0.016)
			t.eq(b.warning, bool(row[1]) and bool(at[1]), "%s, from %s" % [row[0], at[0]])
		b.free()

func test_no_voice_over_the_breath(t: T) -> void:
	var a: Node = preload("res://tests/test_intercom.gd").new()._make("bed")
	a.place = "clinic"
	a.request("ride", Announcer.EXPIRE_LONG_MS, "", "ride_1")
	a.update()
	t.eq(str(a.current.get("moment", "")), "ride", "a line is being said")
	a.hold_all = true
	a.update()
	a.on_events([{"type": "caught", "t": 3.0, "playerId": "bob"}], 1)
	a.deal_say("words with no recording")
	for i in 25:
		a.clock_ms += 100
		a.update()
		t.check(not a.speaking() and a.subtitle == "" and a.shown() == "", "not a word for %.1f s" % (0.1 * (i + 1)))
	a.hold_all = false
	var said: Array = []
	for i in 200:
		a.clock_ms += 100
		a.update()
		if a.shown() != "" and not said.has(a.shown()):
			said.append(a.shown())
	t.check(a.history.filter(func(h: Dictionary) -> bool: return h.moment == "ride").size() == 2, "then the line is said from its start")
	t.check(a.history.any(func(h: Dictionary) -> bool: return h.moment == "taken"), "and the one that waited")
	t.check(said.any(func(l: String) -> bool: return "words with no recording" in l), "and what has no recording is shown")
	a.free()

## The real game (client/main.gd) at a bed: the prompt is gone from the warning until the arm has sunk back.
func test_no_prompt_in_the_real_game_while_it_stirs(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	_tree().root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	game._open_playtest()
	game.start.press("1")
	var recs := func() -> Array: return ((game.link.client().latest as Dictionary).get("dangers", {}) as Dictionary).get("r", []) if game.link != null and game.link.client() != null and game.link.client().latest is Dictionary else []
	for i in 40:
		Frames._frames(game, 30)
		if game.dangers_view != null and not Rules.register_of(recs.call()).is_empty() and str(game.snap.get("phase", "")) not in ["arriving", "riding"]:
			break
	var bed: Dictionary = {}
	for r: Dictionary in recs.call():
		if str(r["kind"]) == "bed_count" and not Rules.is_register(r):
			bed = r
			break
	t.check(not bed.is_empty(), "a bed on the Clinic's first floor")
	if not bed.is_empty():
		var at := Rules.point_of(bed, Vector3((Bay.HALF + 0.42) * float(bed["n"][Rules.SIDE]), 0, Rules.WRIST.z))
		var stand := func() -> void:
			game.link.body = Move.Body.make(at.x, at.z, int(bed["level"]), float(bed["y"]))
			game.link.rc.place(game.link.body)
			var d := Rules.wrist_of(bed) - (at + Vector3(0, 1.6, 0))
			game.yaw = atan2(-d.x, -d.z)
			game.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		var seen := {}
		for state: StringName in [&"open", &"stir", &"rise", &"sunk"]:
			game.link.rc.test_danger_state(int(bed["id"]), state)
			for i in 14:
				stand.call()
				Frames._frames(game, 3)
				for r: Dictionary in recs.call():
					if int(r["id"]) == int(bed["id"]):
						seen[str(r["state"])] = (seen.get(str(r["state"]), []) as Array) + [game.hud.prompt]
						if str(r["state"]) == "stir":
							t.check(game.announcer.hold_all and game.hud.warned, "the voice is held, and the list")
		t.check(View.READ_BAND in seen.get("open", []), "before it: %s" % str(seen.get("open")))
		for state: String in ["stir", "rise"]:
			t.check(seen.has(state) and (seen[state] as Array).slice(1).all(func(p: String) -> bool: return p == ""), "%s: nothing under the crosshair (%s)" % [state, str(seen.get(state))])
		t.check(View.READ_BAND in seen.get("sunk", []) and not game.announcer.hold_all, "after it: %s" % str(seen.get("sunk")))
	game.free()
	Session.deck = original

# --- the job's words ---------------------------------------------------------------------------------------------

class Say:
	extends RefCounted
	var said: Array[String] = []
	func deal_say(text: String, _id := "") -> void:
		said.append(text)
	func brief(text: String) -> void:
		if text != "":
			said.append(text)
	func job_done_said(text: String) -> void:
		said.append("VOICE " + text)

func test_the_briefing_comes_after_the_greeting_alone(t: T) -> void:
	var a: Node = preload("res://tests/test_intercom.gd").new()._make("brief")
	a.place = "clinic"
	a.request("ride", Announcer.EXPIRE_LONG_MS, "", "ride_1")
	a.update()
	a.brief(JobView.ARRIVED)
	var greeted := false
	var shown := 0
	for i in 300:
		a.clock_ms += 100
		a.update()
		var now: String = a.shown()
		greeted = greeted or now != "" and not a.briefing()
		if "wristbands" in now:
			shown += 1
			t.check(greeted and a.current.is_empty() and not a.speaking() and now == JobView.ARRIVED, "after the greeting, alone (%s)" % now)
			if shown == 10:
				a.request("banked", Announcer.EXPIRE_LONG_MS)
				a.deal_say("words with no recording")
	t.check(shown >= 70 and shown <= 82, "for some eight seconds, once (%.1f s)" % (0.1 * shown))
	t.check(not _heard_of(a, "banked").is_empty() and int(_heard_of(a, "banked")["at"]) > 5000, "what was asked for meanwhile is said after it")
	t.eq(a.history.filter(func(h: Dictionary) -> bool: return h.moment == "ride").size(), 1, "the greeting was never cut short for it")
	# A danger's line goes before it, and it comes back whole.
	a.brief(JobView.ARRIVED)
	for i in 30:
		a.clock_ms += 100
		a.update()
	t.check(a.briefing(), "shown again")
	a.on_events([{"type": "caught", "t": 3.0, "playerId": "bob"}], 1)
	a.update()
	a.update()
	t.check(not a.briefing() and not _heard_of(a, "taken").is_empty(), "a danger's line is not kept waiting")
	shown = 0
	for i in 300:
		a.clock_ms += 100
		a.update()
		shown += 1 if a.briefing() else 0
	t.check(shown >= 78, "then the whole of it (%.1f s)" % (0.1 * shown))
	a.brief(JobView.ARRIVED)
	a.brief("")
	for i in 30:
		a.clock_ms += 100
		a.update()
		t.check(a.shown() == "", "taken away: not shown")
	a.free()

static func _heard_of(a: Node, moment: String) -> Dictionary:
	for h: Dictionary in a.history:
		if h.moment == moment:
			return h
	return {}

func test_the_briefing_is_two_rows_and_never_shrunk(t: T) -> void:
	for size: Vector2 in [Vector2(640, 360), Vector2(1280, 720), Vector2(1920, 1080)]:
		var hud := Hud.new()
		hud.size = size
		hud.subtitle_cols = Hud.BRIEF_COLS
		hud.subtitle = JobView.ARRIVED
		var bare: Dictionary = hud._subtitle_layout()
		t.eq([int(bare["rows"]), float(bare["sc"]) >= 2.0], [2, true], "%s: two rows, large enough to read (%s)" % [size, str(bare)])
		hud.prompt = "E  INSTRUMENT OUT"
		t.eq([hud._subtitle_layout()["sc"], hud._subtitle_layout()["rows"]], [bare["sc"], 2], "%s: no smaller with a prompt up" % size)
		hud.free()

func test_the_lines_beside_the_pay_and_the_crews_list(t: T) -> void:
	var hud := Hud.new()
	var say := Say.new()
	var jv := JobView.new()
	var recs := [_bed(&"drawn", [1, 0, 0, 0, 0, 1]), _bed(&"open", [2, 1, 417, 71, 1, 1], 0.0, 0.0, 1), _reg()]
	jv.update({"r": recs}, "0/1", "arriving", false, hud, say)
	t.eq([hud.job_line, say.said.size()], ["BANDS READ 1/2", 0], "beside the pay while the car arrives; not a word yet")
	jv.update({"r": recs}, "0/1", "unloading", false, hud, say)
	jv.update({"r": recs}, "0/1", "away", false, hud, say)
	t.eq(say.said, [JobView.ARRIVED], "told once, when the doors open")
	t.eq(Array(hud.job_rows), ["BED 2  417  12 MAR"], "what was read, for everybody")
	recs[2] = _reg(&"jam", [104, 417, 233, 417, 580])
	jv.update({"r": recs}, "0/1", "away", false, hud, say)
	t.eq(Array(hud.job_rows), ["REGISTER  104  417  233", "          417  580", "BED 2  417  12 MAR", "STAMP JAMMED"], "and the register's numbers, and a stamp that sticks")
	recs[2] = _reg(&"done", [104, 417, 233, 417, 580])
	jv.update({"r": recs}, "0/1", "away", false, hud, say)
	jv.update({"r": recs}, "0/1", "away", true, hud, say)
	t.eq([hud.job_line, hud.job_done, say.said.slice(1)], ["BED COUNT DONE", true, [JobView.DONE_PAY]], "done before the pay: said once, and that the pay is short")
	jv.reset()
	recs[2] = _reg()
	jv.update({"r": recs}, "0/1", "away", true, hud, say)
	recs[2] = _reg(&"done")
	jv.update({"r": recs}, "0/1", "away", true, hud, say)
	t.eq(say.said[-1], "VOICE " + JobView.DONE_CALL, "done with the pay met: now the car may be called")
	jv.update({"r": []}, "0/2", "away", false, hud, say)
	t.eq([hud.job_line, hud.job_rows.size(), say.said.size()], ["", 0, 4], "a floor with no job: nothing")
	hud.free()

func test_the_list_has_room_and_is_read(t: T) -> void:
	# The most there can be: six beds, six numbers, a stamp that sticks.
	var beds: Array = []
	for i in 6:
		beds.append(_bed(&"open", [i + 1, 3 if i == 2 else 1, 8566 - i, 40 + i * 9, 1, 1], 0.0, 0.0, i))
	var rows := JobView.rows_of(preload("res://sim/assignment.gd").of(beds + [_reg(&"jam", [8566, 8565, 8564, 8563, 8562, 8566])]))
	t.eq(rows.size(), 9, "its rows: %s" % str(rows))
	for size: Vector2 in [Vector2(640, 360), Vector2(1280, 720), Vector2(1920, 1080)]:
		var hud := Hud.new()
		hud.size = size
		hud.osd_on = true
		hud.job_rows = rows
		var px := hud._scale()
		var at := hud.job_rows_at(maxf(size.y * 0.06, 12.0) + 48.0 * px)
		for i in at.size():
			var tall := 7.0 * float(at[i][2])
			t.check(tall >= size.y / 45.0, "%s: capitals of %.0f px" % [size, tall])
			if i > 0:
				var gap: float = (at[i][1] as Vector2).y - (at[i - 1][1] as Vector2).y - tall
				t.check(gap >= (tall * 0.6 if size.y >= 720.0 else 3.0), "%s: %.0f px between two rows" % [size, gap])
			t.check((at[i][1] as Vector2).x == (at[0][1] as Vector2).x and (at[i][1] as Vector2).x > size.x * (0.4 if size.y >= 720.0 else 0.35), "%s: one left edge, off the middle" % size)
			t.check((at[i][1] as Vector2).x + PixelFont.width(rows[i]) * float(at[i][2]) <= size.x * 0.95 and (at[i][1] as Vector2).y + tall < size.y * 0.94 - 23.0 * px, "%s: inside the picture, over the tape's corner" % size)
		hud.free()
	t.eq(rows[4], "BED 3  8564  27 FEB  NOT FALSE", "a bed's row: no word that says nothing")
	t.eq([rows[5].length(), rows[2].length()], [19, 19], "a day of one figure takes as much room as one of two")

func test_it_shows_on_change_and_on_tab_and_fades(t: T) -> void:
	var hud := Hud.new()
	hud.osd_on = true
	hud.job_line = "BANDS READ 1/5"
	hud.job_rows = PackedStringArray(["BED 2  417  12 MAR"])
	t.check("BANDS READ 1/5" in hud.visible_lines(1000) and "BED 2  417  12 MAR" in hud.visible_lines(1000), "both show at first")
	t.check(not "BANDS READ 1/5" in hud.visible_lines(20000) and not "BED 2  417  12 MAR" in hud.visible_lines(20000), "and fade")
	hud.display = true
	t.check("BED 2  417  12 MAR" in hud.visible_lines(21000), "Tab brings the list back")
	hud.warned = true
	t.check(not "BED 2  417  12 MAR" in hud.visible_lines(21100) and "BANDS READ 1/5" in hud.visible_lines(21100), "never over a patient who stirs")
	hud.warned = false
	t.check("BED 2  417  12 MAR" in hud.visible_lines(21200), "and it is back after that")
	hud.free()

func test_the_panel_names_what_is_missing(t: T) -> void:
	var job := {"job": &"bed_count", "done": false, "part": 2, "of": 5}
	var done := {"job": &"bed_count", "done": true, "part": 5, "of": 5}
	t.eq(QuotaView.panel_text({"earned": 640, "needed": 1200}, job), "PAY 640 OF 1200. BEDS NOT DONE.", "both")
	t.eq(QuotaView.panel_text({"earned": 1200, "needed": 1200}, job), "PAY MET. BEDS NOT DONE.", "the job alone: never a word of calling")
	t.eq(QuotaView.panel_text({"earned": 640, "needed": 1200}, done), "RECORDED 640 OF 1200", "the pay alone")
	t.eq(QuotaView.panel_text({"earned": 1200, "needed": 1200}, done), "QUOTA MET. CALL THE CAR.", "neither")
	t.eq(QuotaView.panel_text({"earned": 1200, "needed": 1200}), "QUOTA MET. CALL THE CAR.", "no job: as it was")
	t.eq(QuotaView.panel_text(null, job), "BEDS NOT DONE.", "no pay asked")
	for q: Dictionary in [{"earned": 0, "needed": 580}, {"earned": 640, "needed": 1200}, {"earned": 1200, "needed": 1200}]:
		var rows := Lift.quota_layout(QuotaView.panel_text(q, job))
		t.check(rows.size() == 2 and rows.all(func(r: Array) -> bool: return (r[2] as Vector2i).y == Lift.QUOTA_TALL), "two rows, both drawn tall: %s" % str(rows))
	for text: String in [QuotaView.panel_text({"earned": 11640, "needed": 11200}, job), QuotaView.panel_text({"earned": 640, "needed": 11200}, job), "12000 MORE TO RECORD. THE BED COUNT IS NOT DONE."]:
		var low := 0
		for line: Array in Lift.quota_layout(text):
			low = maxi(low, (line[1] as Vector2i).y + 7 * (line[2] as Vector2i).y)
			t.check((line[1] as Vector2i).x >= 0 and PixelFont.width(str(line[0])) * (line[2] as Vector2i).x <= Lift.QUOTA_PX.x, "\"%s\" fits the panel's width" % line[0])
		t.check(low <= Lift.QUOTA_PX.y, "\"%s\" fits its height (%d of %d)" % [text, low, Lift.QUOTA_PX.y])

func test_the_quota_line_does_not_call_a_car_that_will_not_come(t: T) -> void:
	t.eq(Announcer._floor_caption({"earned": 400, "needed": 400}, true), "FLOOR RECORDED 400 OF 400. THE REQUIRED JOB IS NOT DONE.", "with the job open")
	t.eq(Announcer._floor_caption({"earned": 400, "needed": 400}), "FLOOR RECORDED 400 OF 400. CALL READY.", "without: as it was")
	t.check(JobView.missing_in({"r": [_reg()]}) and not JobView.missing_in({"r": [_reg(&"done")]}) and not JobView.missing_in(null), "whether it is open is read off the records")

func test_the_health_bar_only_when_it_says_something(t: T) -> void:
	var job := {"job": &"bed_count", "done": false}
	t.eq(JobView.health_shown(job, {"health": 85.0}, "ok"), 85.0, "below full: shown")
	t.eq(JobView.health_shown(job, {"health": 100.0}, "ok"), -1.0, "whole: not")
	t.eq(JobView.health_shown({}, {"health": 85.0}, "ok"), -1.0, "no job on this floor: not")
	t.eq(JobView.health_shown(job, {"health": 85.0}, "down"), -1.0, "down: not")
	t.eq(JobView.health_shown(job, null, "ok"), -1.0, "nothing sent: not")

# --- round it ------------------------------------------------------------------------------------------------

func test_the_dressing_and_the_resident_as_the_curtain_has_it(t: T) -> void:
	var zones := WallDress.lock_zones({"r": [_bed(&"drawn"), _reg()]})
	t.eq(zones.size(), 2, "the walls behind a bay and the desk are kept clear")
	t.check((zones[0]["box"] as AABB).has_point(Vector3(10.5, 2.0, 20.3)) and not (zones[0]["box"] as AABB).has_point(Vector3(11.2, 2.0, 20.3)), "the bay's own width")
	var floors: Array = FloorDress.danger_zones({"r": [_bed(&"drawn")]})
	t.check((floors[0] as Array).any(func(r: Rect2) -> bool: return r.has_point(Vector2(10.0, 22.0))), "and the floor under it, to its foot")
	var c: Client = Client.new(Transport.MemoryNetwork.new("bc").connect_peer("me"), "host", "me", 0.0)
	c.latest = {"dangers": {"r": [_bed(&"drawn")]}}
	var cam := Pose.Camera.make(Move.Body.make(8.0, 21.0, 0, 0.0), 1.6, 0.0, 0.0, 90.0, 70.0)
	t.check(c._curtained(cam, {"x": 12.0, "z": 21.0, "level": 0}), "somebody behind a drawn curtain is not seen on this screen either")
	t.check(not c._curtained(cam, {"x": 12.0, "z": 25.0, "level": 0}), "beside it they are")
	c.latest = {"dangers": {"r": [_bed(&"open")]}}
	t.check(not c._curtained(cam, {"x": 12.0, "z": 21.0, "level": 0}), "and so they are once it is drawn back")
