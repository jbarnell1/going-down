# The day quota on screen and in voice (FD3; docs/floors/findables-and-day.md section 1, "Where it is shown"
# and "The lines"), headless. The two-client check over a lossy link (every frame's HUD line, monitor rows
# and BANK paint against the host's own block at the same tick) is tests/prop_day_net.gd's lock session.
#   1. client/day_view.gd: the HUD's corner line ("DAY EARNED 1650/2400", "... MET" once met), the monitor's rows
#      (sim/day.gd monitor_rows from the block's numbers; the third only while boarding), LOCKED exactly
#      when the host says locked, CLOSED UNTIL MORNING at home once the car is shut; nothing without the lock.
#   2. The lift (client/lift.gd) as built: the day monitor shows the rows; the BANK paint reads LOCKED on
#      every sampled block the host says is locked, and never otherwise.
#   3. The announcer (fake clock, no audio): each refused vote plays one bank_refused line with its caption
#      EARNED N OF Q, never the same line twice running, in place of that bell's ride line; dayMet plays a
#      day_met line with its caption; hint_day stands in for the night's first ride line.
#   4. The prison's boards: a wipe after the quota was met never reads "SHORT BY 0"; the day board gives
#      today's result, tomorrow's quota and the misses.
#   5. The recordings: every bank_refused and day_met line is in the manifest, in both shipped voices.
extends RefCounted

const T = preload("res://tests/t.gd")
const Rng = preload("res://sim/rng.gd")
const Day = preload("res://sim/day.gd")
const Run = preload("res://sim/run.gd")
const Clinic = preload("res://sim/clinic.gd")
const DayView = preload("res://client/day_view.gd")
const LiftScript = preload("res://client/lift.gd")
const LevelScript = preload("res://client/level.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const AnnouncerScript = preload("res://client/announcer.gd")
const PrisonView = preload("res://client/prison_view.gd")

static func block(day: int, earned: int, quota: int, aboard: int, each: int, stakes := "IF NOBODY COMES BACK: NOTHING TO TAKE. MISS 1 OF 3.") -> Dictionary:
	return {"index": day, "day": day, "quota": quota, "streak": 0, "misses": 0, "inBed": [], "countFrom": null, "lightsOutAt": null,
		"result": null, "crew": 2, "earned": earned, "locked": earned < quota, "aboard": aboard, "each": each, "stakes": stakes}

static func frame(d: Variant, depth: int, phase: String, up := false) -> Dictionary:
	return {"day": d, "depth": depth, "phase": phase, "goingUp": up, "events": []}

func test_the_hud_line_and_the_monitor_rows_are_the_hosts_numbers(t: T) -> void:
	var v := DayView.new()
	v.update(frame(block(2, 1650, 2400, 900, 450), 1, "away"))
	t.eq(v.hud_line, "DAY EARNED 1650/2400", "the corner line while owed")
	t.check(not v.met and v.locked, "owed: not met, BANK locked")
	t.eq(v.rows, PackedStringArray(["DAY 2. EARNED 1650 OF 2400.", "BANK LOCKED. 750 TO GO."]), "two rows off boarding")
	v.update(frame(block(2, 2610, 2400, 2380, 595), 3, "boarding"))
	t.eq(v.hud_line, "DAY EARNED 2610/2400 MET", "met: amber, MET")
	t.check(v.met and not v.locked, "met: BANK open")
	t.eq(v.rows, PackedStringArray(["DAY 2. EARNED 2610 OF 2400.", "BANK OPEN. ABOARD 2380. EACH GETS 595.", "IF NOBODY COMES BACK: NOTHING TO TAKE. MISS 1 OF 3."]), "three rows while boarding")
	v.update(frame(block(2, 2610, 2400, 0, 0), 0, "night"))
	t.check(v.hud_line == "" and v.rows.is_empty() and v.closed == DayView.CLOSED_TEXT, "home for the night: no line, no rows, CLOSED UNTIL MORNING")
	v.update(frame(block(2, 2610, 2400, 0, 0), 0, "unloading"))
	t.eq(v.closed, "", "home, the doors still open: not yet closed")
	v.update(frame(block(2, 2610, 2400, 0, 0), 4, "riding", true))
	t.eq(v.hud_line, "DAY EARNED 2610/2400 MET", "riding up: still the day's line")
	# Without the lock (no earned in the block, or no block at all): nothing.
	var plain := block(1, 0, 600, 0, 0)
	plain.erase("earned")
	v.update(frame(plain, 1, "boarding"))
	t.check(v.hud_line == "" and v.rows.is_empty() and not v.locked and v.closed == "", "a day block without the lock shows nothing")
	v.update(frame(null, 1, "boarding"))
	t.check(v.hud_line == "" and v.rows.is_empty(), "no day block shows nothing")
	# Random blocks against the rules' own rows.
	var rng := Rng.make_rng("day-view")
	for i in (300 if t.quick else 2000):
		var q := rng.int_in(1, 9000)
		var e := q + rng.int_in(-q, q)
		var a := rng.int_in(0, 6000)
		var b := block(rng.int_in(1, 9), e, q, a, a / 3)
		var boarding := rng.chance(0.5)
		v.update(frame(b, rng.int_in(1, 6), "boarding" if boarding else "away"))
		var want := Day.monitor_rows(int(b["day"]), e, q, a, a / 3, str(b["stakes"]))
		if not boarding:
			want = want.slice(0, 2)
		t.eq(v.rows, want, "case %d: the monitor rows are sim/day.gd's from the host's numbers" % i)
		t.eq(v.locked, e < q, "case %d: locked exactly when the host says" % i)
		t.eq(v.hud_line, "DAY EARNED %d/%d%s" % [e, q, "" if e < q else " MET"], "case %d: the corner line" % i)

func test_the_lift_monitor_and_the_bank_paint(t: T) -> void:
	var p := Clinic.generate_clinic("day-lift", 1)
	var c := Run.car_geometry(p)
	var lv: Node3D = LevelScript.new()
	lv.set("props_on", false)
	lv.call("build", PlanDump.dump(p, c), "day-lift")
	var lift: Node3D = LiftScript.new()
	lift.call("build", PlanDump.car_plain(c), lv.call("lift_left_wall"))
	var v := DayView.new()
	var rng := Rng.make_rng("day-paint")
	var locked_n := 0
	for i in 400:
		var q := rng.int_in(100, 3000)
		var b := block(1, rng.int_in(0, 2 * q), q, rng.int_in(0, 3000), 0)
		var phase := "boarding" if rng.chance(0.5) else "unloading"
		v.update(frame(b, 1, phase))
		lift.call("show_day", v.rows)
		lift.call("set_bank_locked", v.locked)
		if bool(b["locked"]):
			locked_n += 1
		t.eq(bool(lift.get("bank_locked")), bool(b["locked"]), "sample %d: the BANK paint reads LOCKED exactly when the host says locked" % i)
		t.eq(Array(lift.get("day_rows")), Array(v.rows), "sample %d: the monitor shows the rows" % i)
		# Readable from the car: no line longer than DAY_COLS, rows 1 and 2 shown whole (wrapped), row 3 a window of it.
		var lines: PackedStringArray = lift.call("day_lines")
		var first := v.rows.slice(0, 2)
		var whole := PackedStringArray()
		for k in lines.size():
			t.check(lines[k].length() <= LiftScript.DAY_COLS, "sample %d: line %d is %d characters" % [i, k, lines[k].length()])
			if k < lines.size() - (1 if v.rows.size() > 2 else 0):
				whole.append(lines[k])
		t.eq(" ".join(whole), " ".join(first), "sample %d: rows 1 and 2 are on the monitor whole" % i)
		if v.rows.size() > 2:
			t.check((v.rows[2] + "    " + v.rows[2]).contains(lines[lines.size() - 1]), "sample %d: the last line is a window of row 3" % i)
	t.check(locked_n > 50 and locked_n < 350, "not vacuous: %d of 400 locked" % locked_n)
	var d: Dictionary = lift.call("drawn_car")
	t.check((d["bank"] as AABB).size.x > 1.5, "the BANK half is still drawn its full width")
	lift.free()
	lv.free()

func _announcer(seed_text: String) -> Node:
	var a: Node = AnnouncerScript.new()
	a.fake = true
	a.persist = false
	a.clock_ms = 0
	a.my_id = "ann"
	a.days_on = true
	a.day_lock_on = true
	a._rng.seed = hash(seed_text)
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
	a.use_manifest(m if m is Dictionary else {})
	return a

## Runs the fake announcer until it is quiet; returns the history entries started since `from`.
static func _drain(a: Node, from: int) -> Array:
	for _k in 400:
		a.clock_ms = int(a.clock_ms) + 100
		a.update()
	return (a.history as Array).slice(from)

func test_a_refused_vote_plays_one_bank_refused_line_with_its_caption(t: T) -> void:
	var a := _announcer("refused")
	var last := ""
	var ids := {}
	for i in 24:
		var from: int = (a.history as Array).size()
		var earned := 300 + 37 * i
		a.on_events([{"type": "bell", "t": 1.0, "bank": 2, "down": 0, "outcome": "ride", "refused": true},
			{"type": "bankRefused", "t": 1.0, "bank": 2, "down": 0, "day": 1, "earned": earned, "quota": 1800},
			{"type": "doorsClosed", "t": 1.0, "aboard": ["ann"], "pushedOut": {}},
			{"type": "carLeft", "t": 1.0, "reason": "ride"}], 1)
		var caption := ""
		var said: Array = []
		for _k in 400:
			a.clock_ms = int(a.clock_ms) + 100
			a.update()
			if str(a.subtitle).contains("EARNED"):
				caption = str(a.subtitle)
		said = (a.history as Array).slice(from)
		var refused_n := 0
		var ride_n := 0
		for h: Dictionary in said:
			if str(h.moment) == "bank_refused":
				refused_n += 1
				t.check(str(h.id) != last, "refusal %d: %s twice running" % [i, h.id])
				last = str(h.id)
				ids[last] = true
			elif str(h.moment) == "ride" or str(h.moment) == "hint_day":
				ride_n += 1
		t.eq(refused_n, 1, "refusal %d: one bank_refused line" % i)
		t.eq(ride_n, 0, "refusal %d: no ride line over it" % i)
		t.check(caption.ends_with("\nDAY EARNED %d OF 1800" % earned), "refusal %d: the caption carries the fact: %s" % [i, caption.replace("\n", " / ")])
	t.check(not ids.has("bank_refused_5"), "BANK never says an unlabeled quota was missed")
	t.check(ids.size() >= 6, "the lines are dealt round: %d different over 24 refusals" % ids.size())
	a.free()

func test_day_met_and_the_first_ride(t: T) -> void:
	var a := _announcer("met")
	a.start_run(true, "night-1")
	_drain(a, 0)
	var from: int = (a.history as Array).size()
	a.on_events([{"type": "carLeft", "t": 5.0, "reason": "ride"}], 1)
	var first := _drain(a, from)
	t.check(first.size() == 1 and str((first[0] as Dictionary).moment) == "hint_day", "the night's first ride: hint_day in place of the ride line: %s" % str(first))
	from = (a.history as Array).size()
	a.clock_ms = int(a.clock_ms) + 70000
	a.on_events([{"type": "carLeft", "t": 90.0, "reason": "ride"}], 1)
	var second := _drain(a, from)
	t.check(second.size() == 1 and str((second[0] as Dictionary).moment) == "ride", "the second ride: the ride line: %s" % str(second))
	from = (a.history as Array).size()
	a.on_events([{"type": "dayMet", "t": 95.0, "day": 1, "earned": 1810, "quota": 1800}], 1)
	var caption := ""
	for _k in 200:
		a.clock_ms = int(a.clock_ms) + 100
		a.update()
		if str(a.subtitle).contains("EARNED"):
			caption = str(a.subtitle)
	var met := (a.history as Array).slice(from)
	t.check(met.size() == 1 and str((met[0] as Dictionary).moment) == "day_met", "dayMet: a day_met line: %s" % str(met))
	t.check(caption.contains("\nDAY EARNED 1810 OF 1800"), "its caption: %s" % caption.replace("\n", " / "))
	# The floor's quota met in the same tick: the day_met line stands in for the quota line.
	var c := _announcer("met-and-quota")
	c.on_events([{"type": "quotaMet", "t": 9.0, "depth": 2, "earned": 1700, "needed": 1160, "top": "ann"},
		{"type": "dayMet", "t": 9.0, "day": 1, "earned": 1700, "quota": 1200}], 1)
	var both := _drain(c, 0)
	t.check(both.size() == 1 and str((both[0] as Dictionary).moment) == "day_met", "quotaMet and dayMet together: one day_met line, no quota line: %s" % str(both))
	c.free()
	# Without the lock the first ride is the ride line, as before.
	var b := _announcer("nolock")
	b.day_lock_on = false
	b.start_run(true, "night-2")
	_drain(b, 0)
	from = (b.history as Array).size()
	b.on_events([{"type": "carLeft", "t": 5.0, "reason": "ride"}], 1)
	var plain := _drain(b, from)
	t.check(plain.size() == 1 and str((plain[0] as Dictionary).moment) == "ride", "no lock: the ride line: %s" % str(plain))
	a.free()
	b.free()

func test_the_prison_boards_word_a_wipe_and_the_day(t: T) -> void:
	var wipe := {"kind": "missed", "day": 3, "quota": 2400, "banked": 0, "earned": 2600, "wiped": true, "short_by": 0, "streak": 0,
		"misses": 1, "misses_left": 2, "odds": "nothing to take", "taken": [], "shares": {"a": 0}, "credits": {"a": 10}, "next_quota": 2400}
	var lines := PrisonView.report_text(wipe, {"a": "Ann"})
	t.eq(lines[0], "DAY 3  NOBODY CAME BACK", "the verdict of a wipe")
	for l in lines:
		t.check(not l.begins_with("SHORT"), "a wipe after the quota was met never says %s" % l)
	t.check(lines.has("EARNED 2600: NOTHING CAME BACK"), "what was earned, and that nothing came back: %s" % str(lines))
	var short := wipe.duplicate()
	short["wiped"] = false
	short["earned"] = 300
	short["short_by"] = 2100
	t.check(PrisonView.report_text(short, {}).has("SHORT BY 2100"), "a short BANK (a run without the lock) still says SHORT BY")
	var day := block(3, 2600, 2400, 0, 0)
	day["result"] = wipe
	t.eq(PrisonView.day_text(day, "IN BED 0 OF 2"), ["DAY 3", "TODAY NOBODY CAME BACK", "TOMORROW OWES 2400", "MISSES 1 OF 3", "IN BED 0 OF 2"] as Array[String], "the day board")
	var made := wipe.duplicate()
	made["kind"] = "made"
	made["wiped"] = false
	made["misses"] = 0
	made["next_quota"] = 3000
	day["result"] = made
	t.eq(PrisonView.day_text(day, ""), ["DAY 3", "TODAY MADE", "TOMORROW OWES 3000", "MISSES 0 OF 3"] as Array[String], "the day board after a made day")

## POL1: the day board's main line (its first) reads from the bank room's door: at least 5 pixels a letter across and
## 12 tall at the game's 480x270 from the hall cell at that door, looking at the board 2 m along the same wall; every
## line on the board is day_text's own, in order, and inside the board.
func test_the_day_boards_main_line_reads_from_the_bank_door(t: T) -> void:
	var lv := LevelScript.new()
	lv.build(PrisonView.plain_plan(), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var img_w := pv.day_board_image.get_width()
	var img_h := pv.day_board_image.get_height()
	var board := pv.day_board
	var size := (board.mesh as QuadMesh).size
	var eye := Vector3((PrisonView.Prison.BANK_DOOR_X + 0.5) * 2.0, 1.6, (PrisonView.Prison.HALL_ROW + 0.5) * 2.0)
	var to := board.position - eye
	var n := board.basis.z.normalized()
	var facing := absf(to.normalized().dot(n))
	var d := to.length()
	var span_v := 2.0 * d * tan(deg_to_rad(70.0) * 0.5)
	var px_m := 270.0 / span_v
	var day := {"day": 12, "quota": 2400, "result": {"kind": "short", "wiped": true, "next_quota": 2400, "misses": 1}}
	for lines: Array[String] in [PrisonView.day_text({"day": 3, "quota": 1600}, "IN BED 0 OF 4"), PrisonView.day_text(day, "IN BED 0 OF 8"), PrisonView.day_text(day, "")]:
		var rows := PrisonView.day_rows(lines, img_w, img_h)
		# POL3: a line may be drawn as two rows (split between words); its rows joined again are the line.
		var got: Array[String] = []
		var last := -1
		for r: Array in rows:
			if int(r[3]) == last:
				got[got.size() - 1] += " " + str(r[0])
			else:
				got.append(str(r[0]))
			t.check(int(r[3]) >= last, "'%s': rows in the lines' order" % r[0])
			last = int(r[3])
			t.check(int(r[2]) + 7 * int(r[1]) <= img_h and BOARD_FITS(str(r[0]), int(r[1]), img_w), "'%s' inside the board" % r[0])
		t.eq(got, lines, "the board says what day_text says, in order")
		var sc := int(rows[0][1])
		var texel := size.x / float(img_w)
		var wide := 6.0 * sc * texel * facing * px_m
		var tall := 7.0 * sc * texel * px_m
		t.check(wide >= 5.0 and tall >= 12.0, "'%s' from the bank door (%.1f m): %.1f px a letter across, %.1f tall" % [lines[0], d, wide, tall])
	lv.free()

## POL3: before the day is settled, the lines under DAY (what is owed, who is in bed) read from the bank door too: at
## least 3.5 pixels a letter across and 9 tall at the game's 480x270 (they were 2.6 and 6, a blur), in the board, the
## words day_text's; after a settled day (four lines under it) the board is as before.
func test_the_owed_and_bed_lines_read_from_the_bank_door(t: T) -> void:
	var lv := LevelScript.new()
	lv.build(PrisonView.plain_plan(), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	var img_w := pv.day_board_image.get_width()
	var img_h := pv.day_board_image.get_height()
	var board := pv.day_board
	var size := (board.mesh as QuadMesh).size
	var eye := Vector3((PrisonView.Prison.BANK_DOOR_X + 0.5) * 2.0, 1.6, (PrisonView.Prison.HALL_ROW + 0.5) * 2.0)
	var to := board.position - eye
	var facing := absf(to.normalized().dot(board.basis.z.normalized()))
	var px_m := 270.0 / (2.0 * to.length() * tan(deg_to_rad(70.0) * 0.5))
	var texel := size.x / float(img_w)
	for lines: Array[String] in [PrisonView.day_text({"day": 3, "quota": 1600}, "IN BED 0 OF 4"), PrisonView.day_text({"day": 12, "quota": 24000}, "IN BED 0 OF 8"),
			PrisonView.day_text({"day": 3, "quota": 1600}, "")]:
		var rows := PrisonView.day_rows(lines, img_w, img_h)
		for r: Array in rows.slice(1):
			var sc := int(r[1])
			var wide := 6.0 * sc * texel * facing * px_m
			var tall := 7.0 * sc * texel * px_m
			t.check(wide >= 3.5 and tall >= 9.0, "'%s' from the bank door: %.1f px a letter across, %.1f tall" % [r[0], wide, tall])
	var settled := PrisonView.day_text({"day": 12, "quota": 2400, "result": {"kind": "short", "wiped": true, "next_quota": 2400, "misses": 1}}, "IN BED 0 OF 8")
	var srows := PrisonView.day_rows(settled, img_w, img_h)
	t.eq(srows.size(), settled.size(), "a settled day: one row a line, as before")
	t.check(srows.size() > 1 and int(srows[1][1]) == 1, "a settled day: the four lines single size, as before")
	lv.free()

static func BOARD_FITS(line: String, sc: int, img_w: int) -> bool:
	return PixelFont.width(line) * sc <= img_w - 2 * PrisonView.BOARD_PAD or sc == 1

func test_the_day_lines_are_recorded_in_both_voices(t: T) -> void:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
	if not t.check(m is Dictionary, "the manifest loads"):
		return
	var ids := {}
	for l: Dictionary in (m as Dictionary)["lines"]:
		ids[str(l["id"])] = l
	for id: String in ["bank_refused_1", "bank_refused_2", "bank_refused_3", "bank_refused_4", "bank_refused_5", "bank_refused_6", "bank_refused_7", "bank_refused_8", "day_met_1", "day_met_2", "day_met_3"]:
		t.check(ids.has(id), "%s is in the manifest" % id)
		t.check(ResourceLoader.exists("res://assets/voice/bella/%s.mp3" % id), "%s is in the game (Bella)" % id)
		if ids.has(id):
			t.check(not str(ids[id]["plain"]).contains("0") and not str(ids[id]["plain"]).contains("1"), "%s carries no numbers" % id)
	t.check((m as Dictionary)["moments"].has("bank_refused") and (m as Dictionary)["moments"].has("day_met"), "both moments have priorities")

func test_floor_and_day_are_independent_and_floor_resets_at_descent(t: T) -> void:
	const FloorQuota = preload("res://client/quota_view.gd")
	var d := DayView.new()
	for floor_paid: bool in [false, true]:
		for day_paid: bool in [false, true]:
			var q := {"earned": 800 if floor_paid else 299, "needed": 800}
			d.update(frame(block(1, 1200 if day_paid else 700, 1200, 0, 0), 2, "away"))
			t.eq(FloorQuota.floor_met(q), floor_paid, "only the floor opens CALL")
			t.eq(d.met, day_paid, "only the day unlocks BANK")
			t.eq(FloorQuota.floor_hud_text(q, 2, "away"), "FLOOR RECORDED %d/800%s" % [q.earned, " MET" if floor_paid else ""], "live floor recorded/required")
			t.eq(d.hud_line, "DAY EARNED %d/1200%s" % [1200 if day_paid else 700, " MET" if day_paid else ""], "live day earned/required")
	t.eq(FloorQuota.floor_hud_text({"earned": 800, "needed": 800}, 1, "riding"), "", "old floor disappears in transit")
	t.eq(FloorQuota.floor_hud_text({"earned": 0, "needed": 1160}, 2, "arriving"), "FLOOR RECORDED 0/1160", "new floor starts at zero")
	t.eq(FloorQuota.floor_hud_text({"earned": 0, "needed": 0}, 2, "away"), "", "no quota shows no floor line")
	t.eq(FloorQuota.floor_hud_text(null, 2, "away"), "", "flag off shows no floor line")
	t.eq(FloorQuota.floor_hud_text({"earned": 800, "needed": 800}, 0, "night"), "", "home shows no floor line")

func test_day_first_intercom_uses_safe_recording_and_keeps_later_call_event(t: T) -> void:
	var a := _announcer("quota-day-first")
	a.day_lock_on = true
	var day := {"type": "dayMet", "t": 5.0, "day": 1, "earned": 1200, "quota": 1200}
	var floor_event := {"type": "quotaMet", "t": 6.0, "depth": 2, "earned": 1160, "needed": 1160, "top": "ann"}
	a.on_events([day], 1, {"earned": 350, "needed": 1160})
	t.eq(a.request_log.size(), 1, "payment while short makes one announcement")
	if not a.queue.is_empty():
		t.eq(a.queue[0].id, "day_met_3", "only the debt line is said without CALL")
		t.check(str(a.queue[0].caption2).contains("STILL NEEDED TO CALL"), "day caption explains remaining floor requirement")
	a.request_log.clear()
	a.queue.clear()
	a.on_events([day, floor_event], 1, {"earned": 1160, "needed": 1160})
	t.eq(a.request_log.size(), 2, "separate ticks delivered together keep both announcements")
	t.check(a.request_log.any(func(r: Dictionary) -> bool: return r.moment == "quota"), "the later CALL message survives")
	a.request_log.clear()
	a.queue.clear()
	floor_event["t"] = day["t"]
	a.on_events([day, floor_event], 1, {"earned": 1160, "needed": 1160})
	t.eq(a.request_log.size(), 1, "real simultaneous unlock combines the captions")
	if not a.queue.is_empty():
		t.check(str(a.queue[0].caption2).contains("DAY EARNED") and str(a.queue[0].caption2).contains("CALL READY"), "combined cue captions both gates")
	a.free()

func test_day_caption_drops_stale_call_warning_without_cutting_the_take(t: T) -> void:
	var a := _announcer("quota-live-caption")
	a.day_lock_on = true
	var short := {"earned": 400, "needed": 1160}
	var paid := {"earned": 1160, "needed": 1160}
	a.on_events([{"type": "dayMet", "t": 5.0, "day": 1, "earned": 1200, "quota": 1200}], 1, short)
	a.clock_ms = 1000
	a.update()
	t.check(str(a.shown(short)).ends_with("BANK UNLOCKED. FLOOR QUOTA STILL NEEDED TO CALL."),
		"while the live floor gate is short, the day caption names CALL's remaining condition")
	var current := str(a.shown(paid))
	t.check(current.ends_with("DAY EARNED 1200 OF 1200\nBANK UNLOCKED.") and not current.contains("STILL NEEDED"),
		"the active caption drops the stale floor clause as soon as the host floor gate is met")
	t.check(a.history.size() == 1 and a.history[0].id == "day_met_3",
		"fresh gate information neither cuts nor replaces the playing recording")
	a.free()

func test_call_refusal_flash_yields_to_the_paid_floor(t: T) -> void:
	const FloorQuota = preload("res://client/quota_view.gd")
	var v := FloorQuota.new()
	v.flash_text = FloorQuota.refused_text(0, 800)
	v.flash_until = 2200
	# TX2: what the panel says (v.text); the line under the prompt is the Hanging Ward's only (the last argument).
	t.eq(v.update({"earned": 0, "needed": 800}, null, FloorQuota.CALL_PROMPT, 1000, false), v.flash_text, "early CALL shows the refusal")
	t.eq(v.text, v.flash_text, "on the panel too")
	t.eq(v.update({"earned": 800, "needed": 800}, null, FloorQuota.CALL_PROMPT, 1001, false), "QUOTA MET. CALL THE CAR.", "paid floor immediately overrides old refusal")
	t.eq(v.text, "QUOTA MET. CALL THE CAR.", "on the panel too")
	t.check(not v.flashing and v.tone == "met", "paid color and gate agree")

func test_quota_prompt_and_refusal_fit_above_a_long_intercom_caption(t: T) -> void:
	const HudView = preload("res://client/hud.gd")
	var hud := HudView.new()
	hud.size = Vector2(640, 360)
	hud.prompt = "F  CALL"
	hud.quota_line = "NOT YET: 400 OF 1160"
	hud.subtitle = "That's today's debt covered. Anything further is greed, and we encourage greed.\nDAY EARNED 1200 OF 1200\nBANK UNLOCKED. FLOOR QUOTA STILL NEEDED TO CALL."
	# POL-C: the caption moves for the prompts, never the prompts for the caption (tests/test_caption_band.gd).
	t.check(not hud.subtitle_rect().intersects(hud.prompt_band()) and hud.prompt_band().size.y > 0.0, "CALL panel clears the caption at 640x360")
	t.check(hud.subtitle_rect().end.y < 315.0, "caption clears the inventory slots, wherever it sits")
	t.check(hud._subtitle_bottom() < 315.0, "caption clears the inventory slots")
	hud.quota_line = ""
	t.eq(hud._prompt_y(2.0), 360.0 * 0.62, "unrelated prompts keep the old position")
	hud.free()


func test_every_seat_reads_all_named_loss_odds_before_the_roll(t: T) -> void:
	const Host = preload("res://net/host.gd")
	const Protocol = preload("res://net/protocol.gd")
	const Transport = preload("res://net/transport.gd")
	const Client = preload("res://net/client.gd")
	const Upgrades = preload("res://sim/upgrades.gd")
	const PixelFont = preload("res://client/pixel_font.gd")
	var st := Run.RunState.new()
	st.days = true
	st.day_state = Day.start_night()
	st.day_lock = true
	var car := Run.car_geometry(Clinic.generate_clinic("loss-board", 1))
	var lift := LiftScript.new()
	lift.build(PlanDump.car_plain(car))
	for crew_size: int in [1, 3, 4, 8]:
		st.wallets.clear()
		var names := {}
		var roster: Array[String] = []
		var expected := PackedStringArray(["LOSE ONE ON WIPE: ODDS PER UPGRADE"])
		for index: int in crew_size:
			var id := str(index + 1)
			roster.append(id)
			var wallet := Upgrades.UpgradeState.make()
			var count := 1 if index % 2 == 0 else 4
			wallet.owned.append("deep_pockets")
			if count == 4:
				wallet.owned.append_array(["second_wind", "long_burn", "soft_shoes"])
			st.wallets[id] = wallet
			var name := "CREW MEMBER %02d" % (index + 1)
			names[id] = name
			expected.append("%s  1 IN %d" % [name, count])
		var local := Host.day_block(st)
		var with_reel := local.duplicate()
		with_reel["reel"] = {"day": 1, "started": 1.0, "crew": crew_size, "votes": [], "skipped": false}
		var validation := Protocol._V.new()
		var decoded := Protocol.dec_day(validation, Protocol.enc_day(with_reel))
		t.check(not validation.bad and decoded.has("reel"), "%d owners decode odds with the existing reel suffix" % crew_size)
		t.eq(DayView.loss_rows(decoded, names), expected, "%d owners see all fractions with the reel active" % crew_size)
		var network := Transport.MemoryNetwork.new("pre-roll-odds-%d" % crew_size)
		var host := Host.new(network.connect_peer("host"), "loss-board", roster, 0.0, func(initial: Run.RunState) -> Run.RunState:
			var campaign := Run.with_day_lock(Run.with_days(initial))
			campaign.wallets = st.wallets.duplicate()
			return campaign)
		var clients: Array[Client] = []
		for id in roster:
			clients.append(Client.new(network.connect_peer(id), "host", str(names[id]), 0.0))
		for tick in range(1, 10):
			network.now = tick * 0.05
			host.update(network.now)
			for joined in clients:
				joined.receive(network.now)
		for joined in clients:
			if t.check(joined.latest is Dictionary, "%d owners seat %s received a real host snapshot" % [crew_size, joined.name]):
				var rows := DayView.loss_rows(joined.latest.get("day"), names)
				t.eq(rows, expected, "%d owners seat %s sees every fraction before a miss" % [crew_size, joined.name])
				print("  odds evidence | %d owners | %s | %s" % [crew_size, joined.name, " / ".join(rows)])
		lift.show_loss_odds(DayView.loss_rows(local, names))
		t.eq(lift.loss_rows, expected, "%d owners see the complete named list on the lift monitor" % crew_size)
		t.check(lift.get_node("LossOddsMonitor").visible, "the fixed monitor displays the odds")
		# TX2: the monitor's rows are placed by loss_layout, the heading on two.
		var plan: Dictionary = LiftScript.loss_layout(lift.loss_rows)
		var placed: Array = plan["rows"]
		t.eq(placed.size(), expected.size() + 1, "every row has its place")
		for row: Array in placed:
			var end: Vector2i = (row[1] as Vector2i) + Vector2i(PixelFont.width(str(row[0])), 7)
			t.check(end.x + 2 <= plan["size"].x and end.y + 2 <= plan["size"].y, "\"%s\" fits the monitor" % row[0])
			t.check(PixelFont.width(str(row[0])) * 2 + 29 <= 480, "the full line fits the 480-pixel HUD (the Hanging Ward's car)")
	st.quick_fingers = true
	var trained: Upgrades.UpgradeState = st.wallets["2"]
	trained.owned.append("quick_fingers")
	var trade_day := Host.day_block(st)
	t.eq(int(trade_day.get("lossOdds", {}).get("2", 0)), 2, "trade odds include only the licensed branch and its induction")
	var protected: Upgrades.UpgradeState = st.wallets["1"]
	protected.owned.assign(["marker_pad"])
	t.check(not Host.day_block(st).get("lossOdds", {}).has("1"), "a protected-only wallet has no odds row")
	st.day_state.misses = Day.MISSES_FOR_GAME_OVER - 1
	var final := Host.day_block(st)
	t.check(not final.has("lossOdds"), "the deterministic third miss has no roll")
	t.check(DayView.loss_rows(final, {}).is_empty(), "the third miss draws no odds")
	lift.show_loss_odds(DayView.loss_rows(final, {}))
	t.check(not lift.get_node("LossOddsMonitor").visible, "the fixed odds panel clears")
	st.day_state = Day.start_night()
	st.wallets.clear()
	t.check(DayView.loss_rows(Host.day_block(st), {}).is_empty(), "no owned upgrades means no loss odds")
	st.wallets["1"] = protected
	t.check(DayView.loss_rows(Host.day_block(st), {}).is_empty(), "protected-only crew gets no list")
	lift.free()


func test_day_odds_wire_extension_preserves_old_reels_and_rejects_malformed_tails(t: T) -> void:
	const Protocol = preload("res://net/protocol.gd")
	var old_day := block(2, 1200, 1200, 1000, 500)
	old_day["reel"] = {"day": 2, "started": 1.0, "crew": 2, "votes": ["2"], "skipped": false}
	var wire := Protocol.enc_day(old_day)
	var validation := Protocol._V.new()
	var decoded := Protocol.dec_day(validation, wire)
	t.check(not validation.bad and decoded.has("reel") and not decoded.has("lossOdds"), "old reel packet still decodes without an odds list")
	t.eq(decoded.get("reel", {}).get("votes"), ["2"], "old reel vote survives")
	for tail: Variant in [[], {}, {"1": 0}, {"1": "4"}, {"": 4}]:
		validation = Protocol._V.new()
		Protocol.dec_day(validation, wire + [tail])
		t.check(validation.bad, "reject malformed odds tail %s" % [tail])
	validation = Protocol._V.new()
	Protocol.dec_day(validation, [])
	t.check(validation.bad, "reject an empty day array")

func test_call_prompt_exact_code_points_and_quota_line(t: T) -> void:
	const FloorQuota = preload("res://client/quota_view.gd")
	const HudView = preload("res://client/hud.gd")
	var hud := HudView.new()
	hud.prompt = FloorQuota.CALL_PROMPT
	var cps: Array[int] = []
	for i in hud.prompt.length():
		cps.append(hud.prompt.unicode_at(i))
	t.eq(cps, [0x46, 0x20, 0x20, 0x25bc, 0x20, 0x43, 0x41, 0x4c, 0x4c],
		"CALL displays an exact U+25BC down triangle with the original spacing")
	var quota := FloorQuota.new()
	var q := {"earned": 0, "needed": 800}
	# TX2: the words are on the panel over the button, not under the prompt as well; only the Hanging Ward's button, which
	# has no panel (the last argument), has them there.
	t.eq(quota.update(q, null, hud.prompt, 500), "", "the prompt does not repeat the panel")
	t.eq(quota.text, "RECORDED 0 OF 800", "the panel shows the quota")
	t.eq(quota.update(q, null, hud.prompt, 500, false), "RECORDED 0 OF 800", "without a panel the same displayed prompt shows quota")
	t.eq(quota.update(q, null, "F  CALL", 500, false), "", "an unrelated prompt does not show quota")
	hud.free()
