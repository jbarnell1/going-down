# BC1 on screen: the bed count's beds, patients, curtains and register (client/dangers/bed_count_view.gd) and the required
# job's words (client/job_view.gd, client/quota_view.gd, client/announcer.gd). The rules are tests/prop_bed_count.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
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

# --- the job's words ---------------------------------------------------------------------------------------------

class Say:
	extends RefCounted
	var said: Array[String] = []
	func deal_say(text: String, _id := "") -> void:
		said.append(text)
	func job_done_said(text: String) -> void:
		said.append("VOICE " + text)

func test_the_lines_beside_the_pay_and_the_crews_list(t: T) -> void:
	var hud := Hud.new()
	var say := Say.new()
	var jv := JobView.new()
	var recs := [_bed(&"drawn", [1, 0, 0, 0, 0, 1]), _bed(&"open", [2, 1, 417, 71, 1, 1], 0.0, 0.0, 1), _reg()]
	jv.update({"r": recs}, "0/1", "arriving", false, hud, say)
	t.eq([hud.job_line, say.said.size()], ["BED COUNT 1/2", 0], "beside the pay while the car arrives; not a word yet")
	jv.update({"r": recs}, "0/1", "unloading", false, hud, say)
	jv.update({"r": recs}, "0/1", "away", false, hud, say)
	t.eq(say.said, [JobView.ARRIVED], "told once, when the doors open")
	t.eq(Array(hud.job_rows), ["BED 2  NO 417  12 MAR"], "what was read, for everybody")
	recs[2] = _reg(&"jam", [104, 417, 233, 417, 580])
	jv.update({"r": recs}, "0/1", "away", false, hud, say)
	t.eq(Array(hud.job_rows), ["REGISTER  104  417  233", "417  580", "BED 2  NO 417  12 MAR", "STAMP JAMMED"], "and the register's numbers, and a stamp that sticks")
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

func test_it_shows_on_change_and_on_tab_and_fades(t: T) -> void:
	var hud := Hud.new()
	hud.osd_on = true
	hud.job_line = "BED COUNT 1/5"
	hud.job_rows = PackedStringArray(["BED 2  NO 417  12 MAR"])
	t.check("BED COUNT 1/5" in hud.visible_lines(1000) and "BED 2  NO 417  12 MAR" in hud.visible_lines(1000), "both show at first")
	t.check(not "BED COUNT 1/5" in hud.visible_lines(20000) and not "BED 2  NO 417  12 MAR" in hud.visible_lines(20000), "and fade")
	hud.display = true
	t.check("BED 2  NO 417  12 MAR" in hud.visible_lines(21000), "Tab brings the list back")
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
