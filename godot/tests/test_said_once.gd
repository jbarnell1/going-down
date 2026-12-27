# TX2: what is on a wall or a monitor beside the player is not said again on the screen, and it can be read there.
#   1. The report board in the bank room is the only place the day's report is read: every word of every report is on
#      it, its smallest letters are at least a 45th of the picture's height from 3 m, and it hangs clear of the corner,
#      the remission notice and the counter.
#   2. The odds of losing an upgrade are on the car's fixed monitor, whole, from the unloading to the boarding, so before
#      BANK or DOWN can be chosen, for one owner to eight, its heading too, in letters read from the middle of the car;
#      the screen lists them in the Hanging Ward's car only, which has no monitor.
#   3. At the call button the panel over it speaks and the screen does not; whoever is elsewhere is still told on the
#      screen who the car waits for; ALL ABOARD is on the screen and not on the panel. The Ward's far button has no
#      panel, so there the words stay under the prompt.
#   4. The game's own scene does all of that.
#   5. The four surfaces with writing are drawn so that no stroke drops out: the world is a picture of 270 lines, so a
#      letter's dot is about one of its pixels. (Seen in the game's window: with the nearest texel the board was a smear.)
extends RefCounted

const T = preload("res://tests/t.gd")
const WallWords = preload("res://tests/wall_words.gd")
const LiftLook = preload("res://tests/test_lift_look.gd")
const PrisonView = preload("res://client/prison_view.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const DayView = preload("res://client/day_view.gd")
const CallReach = preload("res://client/call_reach.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Clinic = preload("res://sim/clinic.gd")
const Run = preload("res://sim/run.gd")
const Prison = preload("res://sim/prison.gd")
const Places = preload("res://sim/places.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Worker = preload("res://tests/bed_worker.gd")
const HostRules = preload("res://net/host_rules.gd")
const Main = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")

## The least a capital may be, as a share of the picture's height, to be read (32 lines of 1440, 16 of 720).
const READ := 1.0 / 45.0
const EYE := 1.65
## The world's own picture (client/main.gd): a dot of a letter should be about one of its lines, or more.
const LINES := 270.0
const DOT := 0.75
const NAMES: Array[String] = ["Ann", "Bartholomew", "Cy", "Dorothea", "Christopher Lee", "Flo", "Gus", "Maximilian Long"]

## How much of the picture's height `metres` takes from `away` metres.
static func _share(metres: float, away: float) -> float:
	return metres / (2.0 * away * tan(deg_to_rad(Main.VFOV) * 0.5))

## Whether a point `to` from the eye is in a 16:9 picture looking along `look`.
static func _in_picture(to: Vector3, look: Vector3) -> bool:
	var p := Basis.looking_at(look).inverse() * to
	var up := tan(deg_to_rad(Main.VFOV) * 0.5)
	return p.z < 0.0 and absf(p.y) < -p.z * up and absf(p.x) < -p.z * up * 16.0 / 9.0

static func _names(n: int) -> Dictionary:
	var out := {}
	for i in n:
		out["p%d" % i] = NAMES[i]
	return out

## A settled day as the host sends it, for a crew of `n`.
static func _result(kind: String, n: int) -> Dictionary:
	var r := {"kind": kind, "day": 12, "quota": 7200, "banked": 9800, "earned": 9900, "wiped": false, "short_by": 0, "streak": 11, "misses": 0,
		"misses_left": 3, "odds": "", "taken": [], "shares": {}, "credits": {}, "next_quota": 7800}
	var odds := PackedStringArray()
	for i in n:
		r["shares"]["p%d" % i] = 9800 / n
		r["credits"]["p%d" % i] = 12340 + i
		odds.append("p%d 1 in %d" % [i, i % 4 + 1])
	if kind == "missed":
		r.merge({"banked": 0, "wiped": true, "misses": 1, "misses_left": 2, "streak": 0, "odds": ", ".join(odds)}, true)
		for i in n:
			r["taken"].append({"player": "p%d" % i, "node": "second_wind", "name": "Second Wind"})
	elif kind == "game_over":
		r.merge({"banked": 0, "wiped": true, "misses": 3, "misses_left": 0, "streak": 0, "credits_kept": true}, true)
	return r

static func _report(kind: String, n: int, extra: bool) -> Array[String]:
	var lines := PrisonView.report_text(_result(kind, n), _names(n))
	if extra:
		# The practice floor's pay is on the first day's report only, and no crew can be out of misses by then.
		if kind != "game_over":
			lines.insert(2, "PRACTICE PAID 40 TO CREW")
		lines = RecView.board_with_award(lines, RecView.award_lines({"given": [["p0", 120]]}, _names(n)), true)
	return lines

# --- 1. The report board. ---

func test_the_report_is_whole_and_large(t: T) -> void:
	for n in range(1, 9):
		var least := 1.0
		for kind: String in ["made", "missed", "game_over"]:
			for extra: bool in [false, true]:
				var lines := _report(kind, n, extra)
				var plan := PrisonView.report_layout(lines)
				var size: Vector2i = plan["size"]
				var said := {}
				var boxes: Array[Rect2i] = []
				var outside := 0
				var touching := 0
				var tag := "%s, %d in the crew%s" % [kind, n, ", with the extra lines" if extra else ""]
				for r: Array in plan["rows"]:
					t.check(not str(r[0]).begins_with("IN ") and not str(r[0]).begins_with("1 IN") and not str(r[0]).ends_with(" IN"), "%s: no odds are parted from their name or number: %s" % [tag, r[0]])
					said[int(r[2])] = (str(said.get(int(r[2]), "")) + " " + str(r[0])).strip_edges()
					var box := Rect2i(r[1], Vector2i(PixelFont.width(str(r[0])), 7))
					if box.position.x < 2 or box.position.y < 2 or box.end.x > size.x - 2 or box.end.y > size.y - 2:
						outside += 1
					for b in boxes:
						if b.intersects(box):
							touching += 1
					boxes.append(box)
				# The award's sentence comes cut in pieces and is one line on the board: what is compared is the whole of it.
				var got := PackedStringArray()
				for i in said.size():
					got.append(str(said.get(i, "?")))
				t.eq(" ".join(" ".join(got).split(" ", false)), " ".join(" ".join(PackedStringArray(lines)).split(" ", false)), "%s: every line is there whole" % tag)
				t.eq([outside, touching], [0, 0], "%s: rows off the picture, rows over each other" % tag)
				var dot := minf(PrisonView.REPORT_SIZE.x / size.x, PrisonView.REPORT_SIZE.y / size.y)
				least = minf(least, _share(7.0 * dot, 3.0))
				t.check(_share(7.0 * dot, 3.0) >= READ, "%s: a capital from 3 m is 1/%.1f of the picture's height" % [tag, 1.0 / _share(7.0 * dot, 3.0)])
				t.check(_share(dot, 3.0) * LINES >= DOT, "%s: a dot is %.2f of a line of the world's picture" % [tag, _share(dot, 3.0) * LINES])
		t.note("%d in the crew: the smallest letters of any report are 1/%.1f of the picture's height from 3 m (%.1f lines of 720); the old board's were 1/%.1f" % [n,
			1.0 / least, least * 720.0, 1.0 / _share(7.0 * 1.6 / 192.0, 3.0)])

func test_the_board_hangs_clear_and_is_painted(t: T) -> void:
	for rec: bool in [false, true]:
		var lv := Level.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(lv)
		lv.build(PrisonView.plain_plan(rec), "prison")
		var pv: PrisonView = lv.get_meta(&"prison")
		var lines := _report("made", 4, true)
		pv.show_report(lines)
		var b := pv.report_board
		var half := PrisonView.REPORT_SIZE * 0.5 + Vector2(0.05, 0.05)
		var room := Rect2(Prison.BANK_ROOM.position * 2, Prison.BANK_ROOM.size * 2)
		var z0 := b.position.z - half.x
		var z1 := b.position.z + half.x
		t.check(z0 >= room.position.y + 0.07 and b.position.y - half.y > 0.2 and b.position.y + half.y < Level.LH - 0.3, "the board is on the wall (%.2f to %.2f along it)" % [z0, z1])
		var title := lv.find_child("ReportBoardTitle", false, false) as MeshInstance3D
		var th := (title.mesh as QuadMesh).size.y * 0.5
		t.check(title.position.y - th > b.position.y + half.y and title.position.y + th < Level.LH - 0.2, "its title is over it, under the ceiling")
		var nh := (pv.remission_notice.mesh as QuadMesh).size.x * 0.5
		t.check(pv.remission_notice.position.z - nh > z1 and pv.remission_notice.position.z + nh < room.end.y - 0.25, "the remission notice is between it and the counter")
		pv.show_remission_notice(true)
		var eye := Vector3(room.end.x - 1.0, EYE, pv.remission_notice.position.z)
		t.check(pv.remission_in_reach(eye, Vector3(1, 0, 0)), "and can be read by whoever stands before it")
		t.check(not pv.remission_in_reach(Vector3(room.end.x - 1.0, EYE, (Prison.REPORT_BOARD.y + 0.5) * 2.0), Vector3(1, 0, 0)), "not by whoever stands at the board")
		# What is drawn on it is the whole report: every row's letters are where the layout puts them, and nothing else is lit.
		var plan := PrisonView.report_layout(lines)
		var want := Image.create(plan["size"].x, plan["size"].y, false, Image.FORMAT_RGBA8)
		want.fill(PrisonView.SCREEN)
		for r: Array in plan["rows"]:
			PixelFont.blit(want, str(r[0]), r[1], PrisonView.BOARD_HEAD if int(r[2]) == 0 else PrisonView.BOARD_INK)
		t.check(want.get_data() == pv.report_board_image.get_data(), "the board's picture is the report, row for row")
		t.eq(pv.report_board_texture.get_size(), Vector2(plan["size"]) * PixelFont.SHARP, "and the wall shows that picture, printed fine")
		lv.free()

# --- 2. The odds in the car. ---

static func _day(n: int) -> Dictionary:
	var odds := {}
	for i in n:
		odds["p%d" % i] = i % 4 + 1
	return {"day": 2, "quota": 1200, "earned": 0, "locked": true, "aboard": 0, "each": 0, "stakes": "", "lossOdds": odds}

func test_the_odds_are_read_from_anywhere_in_the_car(t: T) -> void:
	var lift := LiftLook._game_car()
	var mon := lift.get_node("LossOddsMonitor") as MeshInstance3D
	for n in range(1, 9):
		var rows := DayView.loss_rows(_day(n), _names(n))
		t.eq(rows.size(), n + 1, "a heading and %d owners" % n)
		lift.show_loss_odds(rows)
		var plan := Lift.loss_layout(rows)
		var size: Vector2i = plan["size"]
		var said := PackedStringArray()
		var from := {}
		var boxes: Array[Rect2i] = []
		for r: Array in plan["rows"]:
			from[int(r[2])] = (str(from.get(int(r[2]), "")) + " " + str(r[0])).strip_edges()
			var box := Rect2i(r[1], Vector2i(PixelFont.width(str(r[0])), 7))
			t.check(Rect2i(Vector2i.ZERO, size).grow(-2).encloses(box), "%d owners: \"%s\" is inside it" % [n, r[0]])
			t.check(not boxes.any(func(b: Rect2i) -> bool: return b.grow(1).intersects(box)), "%d owners: \"%s\" stands clear of the others" % [n, r[0]])
			boxes.append(box)
		for i in rows.size():
			said.append(str(from.get(i, "")))
		t.eq(said, rows, "%d owners: every row is on the monitor, whole" % n)
		t.eq((plan["rows"] as Array).filter(func(r: Array) -> bool: return int(r[2]) == 0).size(), 2, "%d owners: the heading on two rows" % n)
		# Every row has the same letters: the heading's are the smallest too.
		var dot := Lift.LOSS_SIZE / Vector2(size)
		var middle := Vector3(0, EYE, -lift.depth * 0.5).distance_to(mon.position)
		t.check(_share(7.0 * dot.y, middle) >= READ, "%d owners: from the middle of the car a capital is 1/%.1f of the picture's height" % [n, 1.0 / _share(7.0 * dot.y, middle)])
		t.check(_share(minf(dot.x, dot.y), middle) * LINES >= DOT, "%d owners: a dot is %.2f of a line of the world's picture" % [n, _share(minf(dot.x, dot.y), middle) * LINES])
		# Every place where the host counts a choice: both halves of the car, back wall to doors.
		var worst := 1.0
		for x: float in [-1.7, -1.0, -0.2, 0.2, 1.0, 1.7]:
			for z: float in [-0.3, -1.5, -lift.depth + 0.8]:
				worst = minf(worst, _share(7.0 * dot.y, Vector3(x, EYE, z).distance_to(mon.position)))
		t.note("%d owners: 1/%.1f from the middle of the car, 1/%.1f from its worst corner; a dot %.2f x %.2f lines" % [n, 1.0 / _share(7.0 * dot.y, middle), 1.0 / worst,
			_share(dot.x, middle) * LINES, _share(dot.y, middle) * LINES])
	# Eight of the longest names there can be: still all of them, whole.
	var long := PackedStringArray(["LOSE ONE ON WIPE: ODDS PER UPGRADE"])
	for i in 8:
		long.append("WWWWWWWWWWWWWWW%d  1 IN 4" % i)
	var kept := Lift.loss_layout(long)
	t.eq((kept["rows"] as Array).size(), 10, "eight of the longest names: all there")
	for r: Array in kept["rows"]:
		var end: Vector2i = (r[1] as Vector2i) + Vector2i(PixelFont.width(str(r[0])), 7)
		t.check(end.x + 2 <= kept["size"].x and end.y + 2 <= kept["size"].y, "\"%s\" is on the monitor" % r[0])
	lift.free()

# --- 5. The letters are drawn whole. ---

func test_no_stroke_of_the_boards_drops_out(t: T) -> void:
	var lift := LiftLook._game_car()
	lift.show_day(PackedStringArray(["DAY 1. EARNED 0 OF 600.", "BANK LOCKED. 600 TO GO."]))
	lift.show_loss_odds(DayView.loss_rows(_day(4), _names(4)))
	lift.show_notice(12)
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(false), "prison")
	var pv: PrisonView = lv.get_meta(&"prison")
	pv.show_report(_report("made", 4, false))
	var shown := {"the day monitor": lift.get_node("DayMonitor"), "the odds monitor": lift.get_node("LossOddsMonitor"), "the paper notice": lift.get_node("TenantNotice"), "the report board": pv.report_board}
	for name: String in shown:
		var m := (shown[name] as MeshInstance3D).material_override as ShaderMaterial
		var tex := m.get_shader_parameter("tex") as ImageTexture
		t.check(m.shader.code.contains("filter_linear_mipmap") and not m.shader.code.contains("filter_nearest"), "%s: its texels are blended, and shrunk by mipmaps" % name)
		var img := tex.get_image()
		t.check(img != null and img.has_mipmaps(), "%s: its picture has the mipmaps" % name)
		if img != null:
			img.clear_mipmaps()
			var same := true
			for p: Vector2i in [Vector2i(9, 9), Vector2i(40, 21), Vector2i(77, 14)]:
				var at := p * PixelFont.SHARP
				same = same and img.get_pixelv(at) == img.get_pixelv(at + Vector2i.ONE * (PixelFont.SHARP - 1))
			t.check(same and img.get_width() % PixelFont.SHARP == 0, "%s: a dot of its letters is %d texels wide, sharp from near" % [name, PixelFont.SHARP])
	# From the middle of the car the day monitor's letters and the notice's are large enough too.
	var middle := Vector3(0, EYE, -lift.depth * 0.5)
	var day := _share(7.0 * Lift.DAY_SIZE.x / Lift.DAY_PX.x, middle.distance_to((shown["the day monitor"] as Node3D).position))
	var paper := _share(Lift.NOTICE_GLYPH_M, middle.distance_to((shown["the paper notice"] as Node3D).position))
	t.check(day >= READ and paper >= READ, "from the middle of the car: the day monitor's capitals 1/%.1f of the height, the notice's 1/%.1f" % [1.0 / day, 1.0 / paper])
	lv.free()
	lift.free()

# --- 3. The call panel. ---

func test_the_panel_is_in_view_wherever_the_call_is_pressed(t: T) -> void:
	for left: bool in [false, true]:
		var car := Run.car_geometry(Clinic.generate_clinic("tx2-panel", 1))
		var lift := Lift.new()
		lift.build(PlanDump.car_plain(car), left)
		var node := lift.get_node("QuotaPanel") as Node3D
		var letter := 7.0 * Lift.QUOTA_TALL * Lift.QUOTA_SIZE.y / Lift.QUOTA_PX.y
		var at := 0
		var worst := 1.0
		var unseen := 0
		for ix in range(-10, 11):
			for iz in range(0, 12):
				var feet := Vector3(ix * 0.2, 0.0, Lift.LAND + 0.3 + iz * 0.2)
				if Vector2(feet.x, feet.z).length() > Run.CALL_REACH or (left and absf(feet.x) > 0.6):
					continue
				if (absf(feet.x - lift.call_at.x) if left else feet.z - Lift.LAND) < 0.25:
					continue    # in the wall: no body stands there
				at += 1
				var eye := feet + Vector3(0, EYE, 0)
				var look := (lift.call_at - eye).normalized()
				var level := Vector3(look.x, 0.0, look.z).normalized()
				var off := absf(feet.x - lift.call_at.x) if left else feet.z - lift.call_at.z
				var to := node.position - eye
				worst = minf(worst, _share(letter, to.length()))
				# With a level gaze from anywhere; looking down at the button itself, from 0.6 m off its wall (nearer, the
				# button is so far down that the panel over it is above the picture: pressing asks no look at the button).
				if node.basis.z.dot(-to) <= 0.0 or not _in_picture(to, level) or (off >= 0.6 and not _in_picture(to, look)):
					unseen += 1
		t.check(at > 40, "%d places in reach of the button" % at)
		t.eq(unseen, 0, "turned to the button at any of them, the panel is in view and faces the player (%s)" % ("the side wall" if left else "the landing's wall"))
		t.check(worst >= READ, "and a capital on it is 1/%.1f of the picture's height or more" % (1.0 / worst))
		lift.free()

func test_the_words_go_under_the_prompt_only_without_a_panel(t: T) -> void:
	var q := {"earned": 3, "needed": 4}
	var v := QuotaView.new()
	t.eq(v.update(q, null, QuotaView.CALL_PROMPT, 1000), "", "at a button with its panel: nothing under the prompt")
	t.eq(v.text, "RECORDED 3 OF 4", "the panel says it")
	t.eq(v.update(q, null, QuotaView.CALL_PROMPT, 1000, false), "RECORDED 3 OF 4", "at a button without one: under the prompt")
	v.flash_text = QuotaView.refused_text(3, 4)
	v.flash_until = 2000
	t.eq(v.update(q, null, QuotaView.CALL_PROMPT, 1100), "", "a refused press: not under the prompt")
	t.eq([v.text, v.tone], ["NOT YET: 3 OF 4", "refused"], "the panel says it, in red")
	t.eq(v.update(q, null, QuotaView.CALL_PROMPT, 1100, false), "NOT YET: 3 OF 4", "without a panel: under the prompt")

func test_who_stands_at_the_panel(t: T) -> void:
	var car := Run.car_geometry(Clinic.generate_clinic("tx2-panel", 1))
	var snap := func(u: float, aboard: bool, status := "ok") -> Dictionary:
		var b := Run.car_body(car, u, 0.0)
		return {"me": {"id": "p0", "x": b.x, "y": b.y, "z": b.z, "level": b.level, "status": status, "aboard": aboard}}
	t.check(CallReach.at_panel(snap.call(-1.0, false), car, false), "a metre before the doors: at the panel")
	t.check(not CallReach.at_panel(snap.call(-Run.CALL_REACH - 0.5, false), car, false), "out of the button's reach: not")
	t.check(not CallReach.at_panel(snap.call(1.0, true), car, false), "in the car: not, the panel is outside")
	t.check(not CallReach.at_panel(snap.call(-1.0, false, "caught"), car, false), "down: not")
	t.check(not CallReach.at_panel(snap.call(-1.0, false), car, true), "on the Hanging Ward: never, there is no panel")

# --- 4. The game's own scene. ---

static func _frames(game: Main, n: int, until := Callable()) -> bool:
	for i in n:
		game._process(1.0 / 60.0)
		OS.delay_usec(3000)
		if until.is_valid() and bool(until.call()):
			return true
	return false

static func _open(floor_id: String) -> Main:
	var game := GameScene.instantiate() as Main
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	_frames(game, 20)
	game._open_playtest()
	game.start.press(floor_id)
	return game

## The odds as the screen and the car show them for `n` owners in `phase`: [the screen's rows, the monitor's rows].
static func _odds(game: Main, phase: String, n: int) -> Array:
	var s: Dictionary = game.snap.duplicate()
	s["phase"] = phase
	s["day"] = (game.snap["day"] as Dictionary).duplicate()
	s["day"].merge(_day(n), true)
	game._show_day_lock(s)
	return [game.hud.loss_rows.size(), game.lift.loss_rows.size()]

func test_the_game_on_a_floor_and_at_home(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := _open("1")
	t.check(_frames(game, 600, func() -> bool: return str(game.snap.get("phase", "")) == "unloading"), "on floor 1, the car open")
	var c: Variant = game.link.client()
	# Aboard, with one to eight owners, from the unloading on: the monitor, and not the screen.
	for n in range(1, 9):
		for phase: String in ["unloading", "away", "coming", "boarding"]:
			t.eq(_odds(game, phase, n), [0, n + 1], "%s with %d owners: rows on the screen, rows on the car's monitor" % [phase, n])
	t.check((game.lift.get_node("LossOddsMonitor") as Node3D).is_visible_in_tree(), "the monitor is lit")
	# Out to the button.
	var land: Variant = game.link.plan.landing
	game.link.teleport(land.level, land.x, land.y)
	t.check(_frames(game, 1200, func() -> bool: return game.hud.prompt == QuotaView.CALL_PROMPT), "at the button, the car gone (%s, \"%s\")" % [game.snap.get("phase"), game.hud.prompt])
	# Floor 1 has a job (BC1): the panel names the pay and the job, and once it is done the pay alone.
	for job: bool in [true, false]:
		if not job:
			Worker.sign_off((game.link.rc as LocalRoom).host.state)
			t.check(_frames(game, 400, func() -> bool: return game.lift.quota_text.begins_with("RECORDED ")), "the job done, the panel is of the pay again")
		if t.check(game.lift.quota_text.begins_with("PAY " if job else "RECORDED ") and game.lift.quota_text.contains("BEDS NOT DONE") == job, "the panel: %s" % game.lift.quota_text):
			t.eq(game.hud.quota_line, "", "nothing under the prompt")
		var was := game.quota_view.refusals
		game.pending_call = true
		t.check(_frames(game, 120, func() -> bool: return game.quota_view.refusals > was), "a press too early is refused")
		t.check(game.lift.quota_text.contains("THE BED COUNT IS NOT DONE") if job else game.lift.quota_text.begins_with("NOT YET: "), "the panel: %s" % game.lift.quota_text)
		t.eq(game.hud.quota_line, "", "nothing under the prompt")
	# Somebody keeps the car: the panel for whoever is at it, the screen for whoever is not.
	var held: Variant = c.latest
	var w: Dictionary = (held as Dictionary).duplicate(true)
	w["phase"] = "unloading"
	(w["players"] as Array).append({"id": "BO", "status": "ok", "active": true, "aboard": true})
	c.latest = w
	var now := Time.get_ticks_msec()
	game._unload_since = now - Main.CAR_WAIT_SHOW_MS - 1
	game._show_quota(game.snap, now)
	t.eq([game.lift.quota_text, game.hud.quota_line], ["CAR WAITING FOR: BO", ""], "at the panel: the panel, the screen")
	for how: String in ["away from it", "in the car"]:
		var s: Dictionary = game.snap.duplicate(true)
		if how == "in the car":
			s["me"]["aboard"] = true
		else:
			s["me"]["x"] = float(s["me"]["x"]) + 12.0
		game._show_quota(s, now)
		t.eq(game.hud.quota_line, "CAR WAITING FOR: BO", "%s: on the screen" % how)
	# Everybody in: the screen, not the panel behind them.
	w["phase"] = "boarding"
	w["bellLeft"] = 4.6
	w["held"] = false
	for p: Dictionary in w["players"]:
		p.merge({"status": "ok", "active": true, "aboard": true}, true)
	game._show_quota(game.snap, now)
	t.eq(game.hud.quota_line, "ALL ABOARD. DOORS CLOSE IN 5", "everybody aboard: on the screen")
	t.check(not game.lift.quota_text.contains("ABOARD"), "not on the panel: \"%s\"" % game.lift.quota_text)
	c.latest = held
	# Home: the report is on the wall, and the screen has no copy of it.
	var host: Variant = (game.link.rc as LocalRoom).host
	var st: Run.RunState = host.state.copy()
	var events: Array[Dictionary] = []
	var players: Array[Run.RunPlayer] = st.players.duplicate()
	Run._bank(st, players, [LocalRoom.ME] as Array[String], st.t, events)
	st.players = players
	st.timer = 0.0
	host.state = st
	var there := _frames(game, 1200, func() -> bool:
		return game.level != null and game.level.has_meta(&"prison") and (game.level.get_meta(&"prison") as PrisonView).report_lines.size() > 4)
	if t.check(there, "home, with a report on the wall"):
		var pv: PrisonView = game.level.get_meta(&"prison")
		game.link.teleport(0, Prison.BANK_ROOM.position.x + 1, Prison.BANK_ROOM.position.y + 1)
		_frames(game, 20)
		t.eq(pv.report_lines, game._board, "the wall has the whole report")
		t.check(pv.report_lines.has(PrisonView.REPORT_SHARES), "with the shares: %s" % str(pv.report_lines))
		t.check(not "board_lines" in game.hud, "the screen has no report to draw")
	game.free()
	Session.deck = original

func test_the_wards_car_and_button_have_nothing_but_the_screen(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := _open(str(HostRules.WARD_DEPTH))
	if t.check(_frames(game, 900, func() -> bool: return game._ward_floor != null and game.hud.prompt != ""), "on the Hanging Ward"):
		t.check(not game.lift.visible, "the floor plan's car, with its monitors and its panel, is not drawn")
		var words := PackedStringArray()
		for p in WallWords.pieces(game._ward_floor):
			words.append(str(p.text))
		t.check(not words.has("RECORDED") and not " ".join(words).contains("ODDS"), "nothing there says the odds or the quota: %s" % str(words))
		t.check(CallReach.host_aboard(game.link.client().latest, game.link.my_id()), "in the Ward's car")
		for n in range(1, 9):
			for phase: String in ["unloading", "boarding"]:
				t.eq(int(_odds(game, phase, n)[0]), n + 1, "%s with %d owners: the screen lists the odds" % [phase, n])
		# At the far button.
		game.hud.prompt = QuotaView.CALL_PROMPT
		game._show_quota(game.snap, Time.get_ticks_msec())
		t.check(game.hud.quota_line != "" and game.hud.quota_line == game.quota_view.text, "at the far button the words are under the prompt: \"%s\"" % game.hud.quota_line)
		# Out of the car: no list on the screen.
		var me := game.link.my_id()
		var c: Variant = game.link.client()
		var held: Variant = c.latest
		c.latest = (held as Dictionary).duplicate(true)
		for p: Dictionary in c.latest["players"]:
			if str(p["id"]) == me:
				p["aboard"] = false
		t.eq(int(_odds(game, "away", 3)[0]), 0, "out of the car: not")
		c.latest = held
	game.free()
	Session.deck = original
