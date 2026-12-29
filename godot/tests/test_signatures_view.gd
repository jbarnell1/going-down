# AX1 on screen: the two signatures' desks, blotter and form (client/dangers/signatures_view.gd) and the job's words
# (client/job_view.gd, client/quota_view.gd). The rules are tests/prop_signatures.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const LiveSettings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Assignment = preload("res://sim/assignment.gd")
const View = preload("res://client/dangers/signatures_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const JobView = preload("res://client/job_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const FloorDress = preload("res://client/annex_floor_dress.gd")
const Hud = preload("res://client/hud.gd")
const GameScene = preload("res://main.tscn")
const GameScript = preload("res://client/main.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Move = preload("res://sim/move.gd")
const LocalRoom = preload("res://net/local_room.gd")
const MarkPeel = preload("res://client/mark_peel.gd")
const Frames = preload("res://tests/test_main_frames.gd")
const Prop = preload("res://tests/prop_signatures.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Dangers = preload("res://sim/dangers.gd")
const Run = preload("res://sim/run.gd")

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _rec(id: int, state: String, n: Array = [], since := 0.0) -> Dictionary:
	return {"id": id, "kind": "signatures", "x": 10.0 + 8.0 * id, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": state, "since": since, "n": n}

## The four records: desk TWO in `two`, the form in `form`, its strip dry at `dry` of 30 s, carried by `who`.
static func _recs(two := "cold", form := "tray", dry := 0.0, who := "", since := 0.0) -> Array:
	return [_rec(0, "one"), _rec(1, two, [12.0], since), _rec(2, "blotter"), _rec(3, form, [1 if dry > 0.0 else 0, dry, 30.0, Rules.tag(who) if who != "" else 0])]

static func _base(recs: Array, ht := 0.0, me := "a") -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup({})
	v.me = me
	v.update({"r": recs}, ht, null, 0.0)
	return v

static func _look(rec: Dictionary, back := 0.9) -> Dictionary:
	var at := Rules.aim_point(rec)
	var eye := Vector3(at.x, 1.65, at.z + back)
	var d := at - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

static func _prompt(b: DangersView, recs: Array, i: int, ht: float) -> Array:
	b.look = _look(recs[i])
	b.update({"r": recs}, ht, null, 0.0)
	return [b.press_prompt, b.press]

func test_the_words_at_each_thing(t: T) -> void:
	# [the records, whose thing, at, what it says and sends]
	for row: Array in [
			[_recs(), 0, 1.0, [View.TAKE_FIRST, Rules.ONE]],
			[_recs(), 1, 1.0, ["", -1]], [_recs(), 2, 1.0, ["", -1]],
			[_recs("cold", "carried", 30.0, "a"), 0, 5.0, ["", -1]],
			[_recs("cold", "carried", 30.0, "a"), 1, 5.0, [View.WARMING, Rules.TWO]],
			[_recs("warming", "carried", 30.0, "a"), 1, 5.0, [View.WARMING, Rules.TWO]],
			# Said before the wait, not after it: 10 s of ink against 12, and 10 against the 7 that are left.
			[_recs("cold", "carried", 30.0, "a"), 1, 20.0, [View.FIND, Rules.TWO]],
			[_recs("warming", "carried", 30.0, "a", 19.5), 1, 20.0, [View.FIND, Rules.TWO]],
			[_recs("warming", "carried", 30.0, "a", 15.0), 1, 20.0, [View.WARMING, Rules.TWO]],
			[_recs("cold", "carried", 30.0, "a"), 1, 31.0, [View.FIND, Rules.TWO]],
			[_recs("cold", "carried", 30.0, "b"), 1, 5.0, ["", -1]],
			[_recs("warm", "carried", 30.0, "a"), 1, 5.0, [View.STAMP, Rules.TWO]],
			[_recs("warm", "carried", 30.0, "b"), 1, 5.0, ["", -1]],
			[_recs("warm", "carried", 30.0, "a"), 1, 31.0, [View.FIND, Rules.TWO]],
			[_recs("warm", "carried", 30.0, "a"), 2, 31.0, [View.WET, Rules.BLOT]],
			[_recs("warm", "carried", 30.0, "a"), 0, 31.0, [View.STAMP_AGAIN, Rules.ONE]],
			[_recs("cold", "lying", 30.0), 3, 5.0, [View.TAKE, Rules.FORM]],
			[_recs("warm", "filed", 30.0), 1, 5.0, ["", -1]], [_recs("warm", "filed", 30.0), 0, 5.0, ["", -1]]]:
		var b := _base(row[0], row[2])
		t.eq(_prompt(b, row[0], row[1], row[2]), row[3], "%s, thing %d at %.0f s" % [row[0].map(func(r: Dictionary) -> String: return r["state"]), row[1], row[2]])
		b.free()
	for text: String in [View.TAKE_FIRST, View.STAMP, View.STAMP_AGAIN, View.WET, View.TAKE, View.WARMING, View.FIND]:
		t.check(text.length() <= 24, "few words: \"%s\"" % text)

## MP1c: the bar is full when the host is satisfied, whatever its live setting.
func test_the_bar_follows_the_hosts_setting(t: T) -> void:
	for row: Array in [[0, Rules.S_STAMP, 4.0], [2, Rules.S_WET, 6.0]]:
		var recs := _recs("warm", "carried", 30.0, "a")
		var b := _base(recs, 31.0)
		b.tuning = LiveSettings.make({row[1]: row[2]})
		b.holding = true
		_prompt(b, recs, row[0], 31.0)
		_prompt(b, recs, row[0], 31.0 + float(row[2]) * 0.5)
		t.check(absf(b.press_fill - 0.5) < 0.01, "%s at %s s: half full after half of it (%.2f)" % [row[1], row[2], b.press_fill])
		b.free()

## BL1c: F that waits at desk TWO begins the stamp as the desk is warm, by asking once more; F from elsewhere has no bar, and a full
## bar that the host does not answer goes.
func test_f_kept_down_at_the_second_desk(t: T) -> void:
	for waits: bool in [true, false]:
		var b := _base(_recs("warming", "carried", 30.0, "a"), 5.0)
		if not waits:
			b.holding = true
			b.look = {}
			b.f_told = true
			b.went_down()
		_prompt(b, _recs("warming", "carried", 30.0, "a"), 1, 5.0)
		b.holding = true
		_prompt(b, _recs("warming", "carried", 30.0, "a"), 1, 5.1)
		t.eq([b.press_prompt, b.press_again], [View.WARMING, false], "nothing to ask for yet")
		var warm := _recs("warm", "carried", 30.0, "a")
		_prompt(b, warm, 1, 6.0)
		t.eq([b.press_prompt, b.press_again and b.here, b.press_fill], [View.STAMP, waits, 0.0], "warm, F %s: the host is asked first" % ("waited here" if waits else "from elsewhere"))
		if b.press_again and b.here:
			b.asked()
		var got: Array = []
		for ht: float in [6.1, 6.1 + Rules.STAMP * 0.5, 6.1 + Rules.STAMP, 6.5 + Rules.STAMP, 6.9 + Rules.STAMP, 9.0 + Rules.STAMP]:
			_prompt(b, warm, 1, ht)
			got.append(snappedf(b.press_fill, 0.01))
		t.eq(got, [0.0, 0.5, 1.0, 1.0, 0.0, 0.0] if waits else [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "its bar")
		t.check(not (b.press_again and b.here), "and no second time")
		b.free()

func test_the_lamps_go_by_their_desks_alone(t: T) -> void:
	t.eq([View.lamp_of(_rec(0, "one"), 5.0), View.lamp_of(_rec(1, "cold", [12.0]), 5.0), View.lamp_of(_rec(1, "warm", [12.0]), 5.0)], [1.0, 0.0, 1.0], "lit, dark, lit")
	var was := -1.0
	for k in 13:
		var up := View.lamp_of(_rec(1, "warming", [12.0], 100.0), 100.0 + k)
		t.check(up > was or k == 12, "it comes up as the desk warms (%d s: %.2f)" % [k, up])
		was = up
	t.check(was < 0.7 and was > 0.5, "and is not full before it is warm")
	var b := _base(_recs("warm"), 5.0)
	var two: View = b._views[1]
	t.eq([two.lamp_up, two.glow.visible, two.pool.visible], [1.0, true, true], "a warm desk's lamp is on")
	var bright := (two.panes[0].material_override as StandardMaterial3D).albedo_color.get_luminance()
	b.resident = {"x": two.position.x, "y": 0.0, "z": two.position.z}
	b.update({"r": _recs("warm")}, 6.0, null, 0.0)
	t.eq(two.lamp_up, 1.0, "whoever stands near")
	b.update({"r": _recs("cold")}, 7.0, null, 0.0)
	t.eq([two.lamp_up, two.glow.visible, two.pool.visible], [0.0, false, false], "a cold one's is not")
	t.check((two.panes[0].material_override as StandardMaterial3D).albedo_color.get_luminance() < bright * 0.7, "and its pane of glass is dull")
	t.eq((two.panes[0].material_override as StandardMaterial3D).transparency, BaseMaterial3D.TRANSPARENCY_DISABLED, "nobody sees through the glass")
	var src := FileAccess.get_file_as_string("res://client/dangers/signatures_view.gd")
	t.check(not src.contains("resident") and not src.contains("orderly"), "nothing here asks where anybody is")
	b.free()

func test_the_strip_and_whose_hands_the_form_is_in(t: T) -> void:
	var cam := Camera3D.new()
	_tree().root.add_child(cam)
	cam.global_position = Vector3(3, 1.65, 4)
	cam.make_current()
	var recs := _recs("cold", "carried", 30.0, "a")
	var b := _base(recs, 0.0)
	var form: View = b._views[3]
	for row: Array in [[0.0, 1.0], [15.0, 0.5], [30.0, 0.0], [45.0, 0.0]]:
		b.update({"r": recs}, row[0], null, 0.0)
		t.check(absf(form.wet - row[1]) < 1e-6 and form.strip.visible == (row[1] > 0.0), "%.0f s: the strip is wet for %.2f of its length" % [row[0], form.wet])
	t.check(form.held_by == "a" and form.visible and form.global_position.distance_to(cam.global_position) < 0.5, "mine is before my eyes")
	var to_eye := (cam.global_position - form.global_position).normalized()
	t.check(form.global_basis.y.normalized().dot(to_eye) > 0.6, "its face to them (%.2f)" % form.global_basis.y.normalized().dot(to_eye))
	# What is written on it, from the title to the second line, in a 16:9 picture: above a caption of two rows (0.775 of the
	# height) and the nerve bar, left of a prompt.
	for row: float in [3.0, 54.0]:
		for x: float in [-0.09, 0.09]:
			var p := cam.global_transform.affine_inverse() * (form.global_transform * Vector3(x, 0.011, 0.006 + (row / 86.0 - 0.5) * 0.278))
			var half := tan(deg_to_rad(GameScript.VFOV) * 0.5)
			var at := Vector2(0.5 + p.x / -p.z / (half * 16.0 / 9.0) * 0.5, 0.5 - p.y / -p.z / half * 0.5)
			t.check(at.y > 0.3 and at.y < 0.775 and at.x > 0.1 and at.x < 0.40, "row %.0f of the form is at %s of the picture" % [row, str(at)])
	b.me = "z"
	b.update({"r": recs}, 1.0, null, 0.0)
	t.check(not form.visible, "a friend's is not drawn where nobody is seen to carry it")
	var fig := Node3D.new()
	_tree().root.add_child(fig)
	fig.global_position = Vector3(30, 0, 30)
	b.figures = {"q": {"view": Node3D.new()}, "a": {"view": fig}}
	b.update({"r": recs}, 1.0, null, 0.0)
	t.check(form.visible and form.held_by == "a" and form.global_position.distance_to(fig.global_position + Vector3(0, 1.1, 0)) < 0.5, "in their hands where they stand")
	(b.figures["q"]["view"] as Node).free()
	recs[3]["state"] = "lying"
	b.update({"r": recs}, 1.0, null, 0.0)
	t.check(form.visible and form.global_position.distance_to(Vector3(34, 0, 20)) < 0.1, "dropped, it lies where the host says")
	b.free()
	fig.free()
	cam.free()

func test_the_stamps_fall_at_their_own_desk_and_every_piece_is_there(t: T) -> void:
	var recs := _recs("warm", "carried", 30.0, "a")
	var b := _base(recs, 10.0)
	b.on_events([{"type": "dangerCue", "id": 3, "kind": "signatures", "cue": "filed", "t": 10.0, "x": 18.0, "y": 0.0, "z": 20.0, "level": 0}])
	b.update({"r": recs}, 10.1, null, 0.0)
	t.check((b._views[1] as View).head.position.y < View.HEAD.y - 0.08, "the second desk's stamp is down")
	t.eq((b._views[0] as View).head.position.y, View.HEAD.y, "the first one's is not")
	t.eq([View.fall_of(-1.0), View.fall_of(0.1), View.fall_of(0.6)], [0.0, 1.0, 0.0], "down and up again")
	for piece: String in ["desk", "head", "tray", "blotter", "form"]:
		t.check(ResourceLoader.exists(View.DIR + piece + ".glb"), "%s is in this build" % piece)
	b.free()

func test_the_crews_list_and_the_words(t: T) -> void:
	var job := func(recs: Array) -> Dictionary: return Assignment.of(recs)
	t.eq(JobView.rows_of(job.call(_recs()), 1.0), PackedStringArray(), "nothing before the first stamp")
	t.eq(JobView.rows_of(job.call(_recs("cold", "carried", 30.0, "a")), 6.5), PackedStringArray(["INK DRY IN 23 S", "DESK 2 COLD. NEEDS 12 S"]), "how long it is wet yet")
	t.eq(JobView.rows_of(job.call(_recs("cold", "carried", 30.0, "a")), 31.0), PackedStringArray(["INK DRY. FIND THE BLOTTER", "DESK 2 COLD. NEEDS 12 S"]), "dry")
	t.eq(JobView.rows_of(job.call(_recs("cold", "lying", 30.0)), 10.0), PackedStringArray(["INK DRY IN 20 S", "DESK 2 COLD. NEEDS 12 S", "FORM DROPPED"]), "dropped")
	t.eq(JobView.rows_of(job.call(_recs("warming", "carried", 30.0, "a", 6.0)), 10.0)[1], "DESK 2 WARM IN 8 S", "it counts down as it warms")
	t.eq(JobView.rows_of(job.call(_recs("warm", "carried", 30.0, "a", 6.0)), 10.0)[1], "DESK 2 WARM", "and is warm")
	t.eq(JobView.rows_of(job.call(_recs("warm", "filed", 30.0)), 10.0), PackedStringArray(), "nothing once it is done")
	t.eq(QuotaView.panel_text({"needed": 100, "earned": 100}, job.call(_recs())), "PAY MET. FORM NOT DONE.", "the panel")
	var rows := JobView.SIGN_ARRIVED.split("\n")
	t.check(rows.size() == 2 and rows[0].length() <= Hud.BRIEF_COLS and rows[1].length() <= Hud.BRIEF_COLS, "told in two rows (%d and %d letters)" % [rows[0].length(), rows[1].length()])

## Desk 2 shows how warm it is, and the form whether its ink outlasts a cold desk 2.
func test_the_gauge_and_the_notch(t: T) -> void:
	var recs := _recs("cold", "carried", 30.0, "a")
	var b := _base(recs, 0.0)
	var two: View = b._views[1]
	var form: View = b._views[3]
	t.check(not two.gauge.visible, "a cold desk's gauge is empty")
	t.check((b._views[0] as View).gauge == null, "the first desk has none")
	t.check(form.notch.visible and absf(form.notch.position.x - View.STRIP.x * (12.5 / 30.0 - 0.5)) < 1e-6, "the notch is at 12 s and the half second for F, of 30 s")
	for row: Array in [[17.4, View.STRIP_WET], [17.6, View.STRIP_SHORT]]:
		b.update({"r": recs}, row[0], null, 0.0)
		t.eq((form.strip.material_override as StandardMaterial3D).albedo_color, row[1], "%.1f s: the ink above and below it" % row[0])
	recs = _recs("warming", "carried", 30.0, "a", 100.0)
	for row: Array in [[103.0, 0.25], [109.0, 0.75]]:
		b.update({"r": recs}, row[0], null, 0.0)
		t.check(two.gauge.visible and absf(two.gauge.scale.x - row[1]) < 1e-5, "%.0f s: the gauge is %.2f full" % [row[0], two.gauge.scale.x])
	b.update({"r": _recs("warm", "carried", 30.0, "a")}, 120.0, null, 0.0)
	t.check(two.gauge.visible and is_equal_approx(two.gauge.scale.x, 1.0), "and full when it is warm")
	b.free()

## "INK LASTS" only where the ink outlasts the warming by the half second a person needs for F; the strip in the hand says the same,
## and neither changes in one warming, for a crew's 12 s and for the 6 s of somebody alone.
func test_ink_lasts_only_with_time_for_f(t: T) -> void:
	t.eq(View.TO_PRESS, 0.5, "half a second")
	for need: float in [12.0, 6.0]:
		for row: Array in [[-1.0, false], [0.1, false], [0.4, false], [0.49, false], [0.5, true], [0.51, true], [3.0, true]]:
			var words: String = View.WARMING if row[1] else View.FIND
			var said := {}
			for state: String in ["cold", "warming"]:
				var recs := _recs(state, "carried", 40.0, "a", 40.0 - need - float(row[0]))
				recs[1]["n"] = [need]
				var since := float(recs[1]["since"])
				var b := _base(recs, since)
				var form: View = b._views[3]
				# Cold: the moment somebody comes to it. Warming: all of it, tick by tick, and a late word that it is warm.
				for k in (roundi(need / 0.05) + 5 if state == "warming" else 1):
					var ht := since + k * 0.05
					said[_prompt(b, recs, 1, ht)[0]] = true
					if form.strip.visible:
						said[View.WARMING if (form.strip.material_override as StandardMaterial3D).albedo_color == View.STRIP_WET else View.FIND] = true
				b.free()
			t.eq(said.keys(), [words], "%.0f s to warm, ink %.2f s longer: one thing said, by the words and the strip" % [need, row[0]])

## Whoever walks from desk ONE to desk TWO alone and presses 0.3 s after it is warm, on floors where the ink is all but dry then:
## the host's own rules, and what stands on the screen as they wait.
func test_no_promise_that_the_host_then_breaks(t: T) -> void:
	for i: int in ([41, 64] if t.quick else [41, 55, 64, 70, 89, 1]):
		var got := walk_over(i)
		t.check(bool(got["came"]), "floor %d: they came to the second desk" % i)
		t.check((got["said"] as Array).size() == 1, "floor %d: one thing said while it warms (%s)" % [i, got["said"]])
		t.eq([got["filed"], got["said"]], [true, [View.WARMING]] if i == 1 else [false, [View.FIND]], "floor %d: stamped, and what was said before" % i)

## One player on the Annex, straight from desk ONE to desk TWO at a walk: what the desk says while it warms, and whether the host
## takes a stamp begun `pause` s after it is warm.
static func walk_over(i: int, pause := 0.3) -> Dictionary:
	var rules := Prop._rules(true, 1 + i % 5, false, ["all", "breakers"] if i % 2 == 0 else [])
	rules.solo_desk = true
	var s := rules.prepare(Run.create_run("dk-lay-%d" % i, ["a"] as Array[String], rules.deck))
	var w := Worker.new()
	w.me = "a"
	w.pace = 3.0
	w.body = Move.body_at_cell(s.plan, s.plan.landing)
	var b := DangersView.new()
	_tree().root.add_child(b)
	b.setup({})
	b.me = "a"
	var out := {"came": false, "filed": false, "said": []}
	var ready := -1.0
	var stage := 0
	var pressed := false
	while s.t < 200.0:
		var job := Assignment.of_floor(s.dangers)
		var inp := Run.PlayerInput.make("a", w.body, 1.65, w.yaw, 0.0, 90.0, 70.0)
		inp.gait = &"walk"
		if not job.is_empty():
			if stage == 0 and Rules.signed(job["form"]):
				stage = 1
				ready = -1.0
				pressed = false
			elif bool(job["done"]) or stage == 1 and pressed and job["form"]["k"]["hold"] == null:
				out["filed"] = job["done"]
				break
			var rec: Dictionary = job["one"] if stage == 0 else job["two"]
			if w._go(s, Worker.spot(rec, 0.0, Rules.DESK_DEEP + Rules.SEAT), "d%d" % stage, 0.05):
				w._face(Rules.aim_point(rec))
				if stage == 1 and str(rec["state"]) == "warming":
					out["came"] = true
					var eye := Vector3(w.body.x, w.body.y + 1.65, w.body.z)
					var d := Rules.aim_point(rec) - eye
					b.look = {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": w.body.level}
					b.update(Dangers.block(s), s.t, null, 0.0)
					if not (out["said"] as Array).has(b.press_prompt):
						(out["said"] as Array).append(b.press_prompt)
				if stage == 0 or str(rec["state"]) == "warm":
					ready = s.t if ready < 0.0 else ready
					if s.t - ready >= pause - 1e-6:
						inp.use = true
						if not pressed:
							inp.inv_op = &"lock"
							inp.inv_arg = Rules.ONE if stage == 0 else Rules.TWO
							pressed = true
			inp.body = w.body
			inp.yaw = w.yaw
		s = rules.step(s, [inp] as Array[Run.PlayerInput], 0.05).state
	b.free()
	return out

## A stamp at desk TWO by the host's own rules, "a" with F down from `wet` s before the ink dries (below 0: after), and the screen
## beside it, told each tick what the host has: [[seconds from F, the words, the bar, whether the host has the hold, the form's state]].
## `then` is called every tick with the seconds from F and the rig.
static func _stamped(wet: float, then := Callable()) -> Array:
	var rig := Prop.Rig.new("dk-lay-1", ["a"] as Array[String], 2)
	rig.signed_by("a")
	rig.by("a", "two")
	for _k in 400:
		rig.tick()
		if str(rig.job()["two"]["state"]) == "warm":
			break
	rig.form()["n"][Rules.DRY_AT] = rig.s.t + 0.5 + wet
	var b := DangersView.new()
	_tree().root.add_child(b)
	b.setup({})
	b.me = "a"
	b.f_told = true
	var see := func() -> void:
		var body: Move.Body = rig.at["a"][0]
		var d := Rules.aim_point(rig.job()["two"]) - Vector3(body.x, body.y + 1.65, body.z)
		b.look = {"at": Vector3(body.x, body.y + 1.65, body.z), "yaw": rig.at["a"][1], "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": body.level}
		b.update(Dangers.block(rig.s), rig.s.t, null, 0.05)
	for _k in 10:
		see.call()
		rig.tick()
	see.call()
	var out: Array = []
	var from := rig.s.t
	rig.press["a"] = b.press
	rig.use["a"] = true
	b.went_down()
	b.holding = true
	while rig.s.t - from < 3.0:
		if then.is_valid():
			then.call(rig.s.t - from, rig)
		rig.tick()
		b.holding = rig.use["a"]
		see.call()
		out.append([rig.s.t - from, b.press_prompt, b.press_fill, rig.form()["k"]["hold"] != null, str(rig.form()["state"])])
		if str(rig.form()["state"]) == "filed":
			break
	b.free()
	return out

## The words and the bar of a stamp stay for as long as the host has the hand on it, though the ink dries under it, and go with it.
func test_a_stamp_goes_on_as_its_ink_dries(t: T) -> void:
	# F down with this much ink left; whether the host takes it (it has the ask a tick later, and allows 0.25 s).
	for row: Array in [[5.0, true], [0.75, true], [0.05, true], [-0.05, true], [-0.15, true], [-0.25, false], [-0.4, false]]:
		var got := _stamped(row[0])
		t.eq(str(got[-1][4]) == "filed", row[1], "ink for %.2f s as F goes down: the host" % row[0])
		var held := got.filter(func(r: Array) -> bool: return r[3])
		var free := got.filter(func(r: Array) -> bool: return not r[3] and r[4] != "filed")
		t.eq(held.size() > 20, row[1], "%.2f s: it is held" % row[0])
		t.check(held.all(func(r: Array) -> bool: return r[1] == View.STAMP), "%.2f s: \"%s\" all the while (%s)" % [row[0], View.STAMP, held.filter(func(r: Array) -> bool: return r[1] != View.STAMP).slice(0, 1)])
		t.check(free.all(func(r: Array) -> bool: return r[1] == View.FIND), "%.2f s: and never where the host has no hand on it (%s)" % [row[0], free.filter(func(r: Array) -> bool: return r[1] != View.FIND).slice(0, 1)])
		for r: Array in held:
			if not t.check(absf(float(r[2]) - (float(r[0]) - 0.05) / Rules.STAMP) < 0.001 + 0.05 / Rules.STAMP, "%.2f s: the bar after %.2f s is %.2f" % [row[0], r[0], r[2]]):
				break

## What ends it on the host ends it on the screen at once: the hand off it, too far away, looking right away, down on the floor. What
## the host allows a hand that is on it (a look aside, a step back) ends it on neither.
func test_a_stamp_that_ends_says_so_at_once(t: T) -> void:
	# [what, turned by (degrees), this far from the stamp (m, 0: as it was), whether the host goes on]
	for row: Array in [["let go", 0.0, 0.0, false], ["turned away", 100.0, 0.0, false], ["stepped away", 0.0, 2.3, false], ["fell", 0.0, 0.0, false],
			["looked aside", 60.0, 0.0, true], ["stepped back", 0.0, 1.8, true]]:
		var got := _stamped(0.4, func(at: float, rig: Prop.Rig) -> void:
			if absf(at - 0.8) > 0.01:
				return
			var body: Move.Body = rig.at["a"][0]
			var aim := Rules.aim_point(rig.job()["two"])
			var out := Vector2(body.x - aim.x, body.z - aim.z).normalized() * float(row[2])
			if row[2] > 0.0:
				body = Move.Body.make(aim.x + out.x, aim.z + out.y, body.level, body.y)
			rig.at["a"] = [body, float(rig.at["a"][1]) + deg_to_rad(row[1])]
			rig.use["a"] = row[0] != "let go"
			if row[0] == "fell":
				rig.fall("a"))
		t.eq(str(got[-1][4]) == "filed", row[3], "%s: whether it is filed" % row[0])
		var before := got.filter(func(r: Array) -> bool: return r[0] < 0.81)
		var after := got.filter(func(r: Array) -> bool: return r[0] > 0.81 and r[4] != "filed")
		t.check(before.size() > 10 and before.all(func(r: Array) -> bool: return r[1] == View.STAMP), "%s: \"%s\" until then" % [row[0], View.STAMP])
		t.check(after.size() > 5 and after.all(func(r: Array) -> bool: return (r[1] == View.STAMP) == row[3]), "%s: and then %s (%s)" % [row[0], "still" if row[3] else "no more", after.slice(0, 2)])
		if row[0] == "let go":
			t.eq(after[0][1], View.FIND, "let go with the ink dry: at once")

## Over a slow line the host has the ask later: what it would refuse by then is not promised.
func test_a_slow_line_is_counted(t: T) -> void:
	for row: Array in [[0.05, -0.1, true], [0.2, -0.1, false], [0.3, 0.02, false], [0.3, 0.2, true]]:
		var recs := _recs("warm", "carried", 30.0, "a")
		var b := _base(recs, 0.0)
		b.f_told = true
		b.to_host = row[0]
		var at := 30.0 - float(row[1])
		_prompt(b, recs, 1, at)
		b.went_down()
		b.holding = true
		t.eq(_prompt(b, recs, 1, 30.3)[0], View.STAMP if row[2] else View.FIND, "%.2f s to the host, F down with ink for %.2f s" % [row[0], row[1]])
		b.free()

## F kept down through the warming asks as the desk is warm; that stamp too goes on over its ink.
func test_f_that_waited_goes_on_over_its_ink(t: T) -> void:
	var b := _base(_recs("warming", "carried", 30.0, "a", 17.0), 28.0)
	b.f_told = true
	_prompt(b, _recs("warming", "carried", 30.0, "a", 17.0), 1, 28.0)
	b.went_down()
	b.holding = true
	t.eq(_prompt(b, _recs("warming", "carried", 30.0, "a", 17.0), 1, 28.5)[0], View.WARMING, "it waits")
	var warm := _recs("warm", "carried", 30.0, "a", 29.0)
	_prompt(b, warm, 1, 29.1)
	t.check(b.press_again and b.here, "the host is asked")
	b.asked()
	var got: Array = []
	for ht: float in [29.2, 29.95, 30.3, 30.7]:
		got.append([_prompt(b, warm, 1, ht)[0], snappedf(b.press_fill, 0.01)])
	t.eq(got, [[View.STAMP, 0.0], [View.STAMP, 0.5], [View.STAMP, 0.73], [View.STAMP, 1.0]], "the words and the bar")
	t.check(not b.press_again, "and it is not asked again")
	b.free()

## Desk ONE and the blotter have no such moment: what they offer is offered still as the ink dries.
func test_the_other_two_say_one_thing(t: T) -> void:
	for row: Array in [["one", 0, 30.5, View.STAMP_AGAIN], ["blotter", 2, 29.5, View.WET]]:
		var recs := _recs("cold", "carried", 30.0, "a")
		var b := _base(recs, 0.0)
		b.f_told = true
		_prompt(b, recs, row[1], row[2])
		b.went_down()
		b.holding = true
		for k in 20:
			t.eq(_prompt(b, recs, row[1], float(row[2]) + k * 0.05)[0], row[3], "%s after %.2f s" % [row[0], k * 0.05])
			t.check(b.press_fill <= k * 0.05 / Rules.WET + 0.001 or row[1] == 0, "its bar")
		b.free()

## The real game (client/main.gd) and its own host: the prompt at each of the three places, F by the key's own way, and what the host makes of it.
func test_the_whole_job_in_the_real_game(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	_tree().root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	game._open_playtest()
	for d: Dictionary in LocalRoom.playtest_destinations(game.seed, Session.deck):
		if d["place"] == &"annex":
			game.start.press(str(int(d["depth"])))
			break
	var parts := func() -> Dictionary:
		var c: Variant = game.link.client() if game.link != null else null
		return Rules.parts_of(((c.latest as Dictionary).get("dangers", {}) as Dictionary).get("r", [])) if c != null and c.latest is Dictionary and (c.latest as Dictionary).get("dangers") is Dictionary else {}
	for i in 60:
		Frames._frames(game, 30)
		if game.dangers_view != null and not (parts.call() as Dictionary).is_empty() and str(game.snap.get("phase", "")) not in ["arriving", "riding"]:
			break
	t.check(not (parts.call() as Dictionary).is_empty(), "the job on the Annex's first floor")
	if not (parts.call() as Dictionary).is_empty():
		var stand := func(part: String) -> void:
			var rec: Dictionary = parts.call()[part]
			var at := Rules.point_of(rec, Vector3(0, 0, (Rules.BLOT_DEEP if part == "blot" else Rules.DESK_DEEP) + Rules.SEAT))
			game.link.body = Move.Body.make(at.x, at.z, int(rec["level"]), float(rec["y"]))
			game.link.rc.place(game.link.body)
			var d := Rules.aim_point(rec) - (at + Vector3(0, 1.65, 0))
			game.yaw = atan2(-d.x, -d.z)
			game.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		# The old arrows lie there, and over one of them, looking down at it, there is nothing for F to peel.
		var arrows: Array = game.dangers_view.told(int(parts.call()["one"]["id"])).get("arrows", [])
		t.check(arrows.size() >= 3, "the old arrows lie in the game (%d)" % arrows.size())
		if not arrows.is_empty():
			var a: Array = arrows[0]
			game.link.body = Move.Body.make(a[1] * 2.0 + 1.0, a[2] * 2.0 + 1.0, a[0], a[0] * Move.LEVEL_HEIGHT)
			game.link.rc.place(game.link.body)
			game.pitch = deg_to_rad(-80.0)
			Frames._frames(game, 12)
			t.check(game.peel_target < 0 and game.hud.prompt != MarkPeel.PROMPT, "no peeling one (\"%s\")" % game.hud.prompt)
			t.check(game.marks_view != null and game.marks_view.arrows.is_empty(), "none is a mark of the crew's")
		# [where, what stands there, what is so once F was held]
		for row: Array in [["one", View.TAKE_FIRST, "carried"], ["blot", View.WET, "carried"], ["two", View.STAMP, "filed"]]:
			var words := {}
			var ok := false
			var dry: float = parts.call()["form"]["n"][Rules.DRY_AT]
			var from := float(game.snap.get("hostNow", 0.0))
			while float(game.snap.get("hostNow", 0.0)) - from < Rules.WARM + 6.0:
				stand.call(row[0])
				Frames._frames(game, 3)
				words[game.hud.prompt] = true
				if game.hud.prompt == row[1]:
					if game.t_use != true:
						game.t_use = true
						t.check(game.press_lock(), "%s: F is this thing's" % row[0])
				var form: Dictionary = parts.call()["form"]
				if str(form["state"]) == row[2] and (row[0] == "two" or float(form["n"][Rules.DRY_AT]) > dry):
					ok = true
					break
			game.t_use = null
			t.check(words.has(row[1]), "%s: \"%s\" (%s)" % [row[0], row[1], str(words.keys())])
			t.check(ok, "%s: the host takes it" % row[0])
			Frames._frames(game, 40)
		t.check(game.hud.job_line == "TWO SIGNATURES DONE", "and the list says so (%s)" % game.hud.job_line)
	game.free()
	Session.deck = original

func test_the_dressing_keeps_off(t: T) -> void:
	var zones := FloorDress.danger_zones({"r": _recs("cold", "lying")})
	t.eq((zones[0] as Array).size(), 3, "three things keep clear, the form none")
