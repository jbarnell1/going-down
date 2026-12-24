extends RefCounted
## G1: the Recreation Room on screen (client/prison_view.gd _rec_room, client/recreation/rec_view.gd), looks only. On
## the plan with the room: the hanging sign before its door on the hall side, three bays against the south wall each
## with its plate holder and a small red lamp in it until a machine is fitted, a caged lamp over each; a machine view is hung at its bay's origin and the red lamp goes; the HUD's allowance line only in the room; the
## report board's award. Without the room nothing of it is built.

const T = preload("res://tests/t.gd")
const PrisonView = preload("res://client/prison_view.gd")
const Prison = preload("res://sim/prison.gd")
const Recreation = preload("res://sim/recreation.gd")
const RecView = preload("res://client/recreation/rec_view.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Run = preload("res://sim/run.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const WallWords = preload("res://tests/wall_words.gd")

static func _prison(rec: bool) -> Level:
	var level := Level.new()
	level.build(PrisonView.plain_plan(rec), "prison")
	return level

static func _block(bays: Array, allow: Array = [], ledger: Array = [], given: Array = []) -> Dictionary:
	var rows := []
	for i in bays.size():
		rows.append([i, str(bays[i]), "idle", 0.0, []])
	return {"bays": rows, "plays": [], "allow": allow, "ledger": ledger, "given": given}

func test_the_room_is_built_only_with_the_plan(t: T) -> void:
	var off := _prison(false)
	var pv_off: PrisonView = off.get_meta(&"prison")
	t.check(pv_off.rec_bay_origins.is_empty() and off.find_child("RecHangingSign*", true, false) == null, "the recorded prison has no room, sign or bay")
	off.free()
	var lv := _prison(true)
	var pv: PrisonView = lv.get_meta(&"prison")
	var hung := 0
	for c in lv.get_children():
		hung += int(String(c.name).begins_with("RecHangingSign"))
	t.eq(hung, 2, "REC ROOM hangs in the hall, one face each way")
	# TX1: the hanging sign is the room's only writing until a machine prints its odds.
	for p in WallWords.pieces(lv):
		t.check(not str(p.where).begins_with("Rec") or str(p.text) == "REC ROOM" or str(p.where).begins_with("RecInner"), "%s says %s" % [p.where, p.text])
	var door_x := (Prison.REC_DOOR_X + 0.5) * 2.0
	t.eq(pv.rec_bay_origins.size(), 3, "three bays")
	for i in 3:
		var o: Vector3 = pv.rec_bay_origins[i]
		t.check(absf(o.x - Prison.REC_BAY_X_M[i]) < 1e-6 and absf(o.z - (Prison.REC_ROOM.end.y * 2.0 - 0.07)) < 1e-6 and o.y == 0.0, "bay %d's origin is on the floor at its back wall (%s)" % [i + 1, str(o)])
		t.check(pv.rec_empty_cards[i] != null and pv.rec_empty_cards[i].visible and pv.rec_plate_rows[i].is_empty(), "bay %d's plate is a red lamp: no machine is fitted yet" % (i + 1))
		var lamp := (pv.rec_empty_cards[i].mesh as QuadMesh).size
		t.check(lamp.x <= 0.3 and lamp.y <= 0.3, "bay %d's lamp is small (%s)" % [i + 1, str(lamp)])
	var red := PrisonView.rec_empty_image()
	var mid := red.get_pixel(red.get_width() / 2, red.get_height() / 2)
	t.check(mid.r > 0.8 and mid.g < 0.4 and WallWords.read(red) == "", "a round red lens and no word (%s)" % str(mid))
	# The style judge (F3): two fills, as bright as the hall; a lamp over each bay.
	t.eq(pv.rec_lights.size(), 5, "a lamp over each bay and two fills")
	var fills := 0
	for l in pv.rec_lights:
		t.check(not l.shadow_enabled, "no room light casts a shadow")
		if l is OmniLight3D:
			fills += 1
			t.check(l.light_energy >= 1.3 - 1e-6, "a fill at the hall's brightness (%.2f)" % l.light_energy)
	t.eq(fills, 2, "two fills, west and east")
	# Lights out (F4): the fills go, the bay spots follow the Level's light (as the hall's lamps), the orange night lamp
	# over the door stays.
	t.check(pv.rec_night_lamp != null and pv.rec_night_lamp.light_color.r > pv.rec_night_lamp.light_color.b * 3.0, "an orange night lamp over the door")
	var door_z := Prison.REC_ROOM.position.y * 2.0
	t.check(absf(pv.rec_night_lamp.position.x - door_x) < 0.01 and pv.rec_night_lamp.position.z > door_z and pv.rec_night_lamp.position.y > Level.DOOR_H, "inside, over the door (%s)" % str(pv.rec_night_lamp.position))
	pv.set_lights_out(true)
	t.check(not (pv.rec_lights[3] as Node3D).visible and not (pv.rec_lights[4] as Node3D).visible, "the fills go at lights out")
	t.check(pv.rec_night_lamp.visible, "the night lamp stays on at lights out")
	for k in 3:
		t.check(lv.main_lights.has(pv.rec_lights[k]), "bay %d's spot follows the Level's light at lights out" % (k + 1))
	# F7, on the walls only: the clock and the second notice.
	t.check(lv.find_child("RecClock", true, false) != null, "a clock inside, flat on the wall")
	t.check(lv.find_child("RecInnerNotice", true, false) == null, "TEXT2: no second notice (the refusal at lights out says it)")
	lv.free()

## U1 / F1 / F2: the odds plate is the base's one plate, in its own bay at eye height, turned to the staking spot,
## within 30 degrees of the view from there, its letters big enough to read from there.
func test_the_plate_faces_the_staking_spot(t: T) -> void:
	var lv := _prison(true)
	var pv: PrisonView = lv.get_meta(&"prison")
	for i in 3:
		var sp := PrisonView.rec_stake_spot(i)
		var eye := Vector3(sp.x, PrisonView.REC_EYE, sp.y)
		var ahead := (Vector3(Prison.REC_BAY_X_M[i], PrisonView.REC_EYE, Prison.REC_BAY_FRONT_Z_M + Prison.REC_BAY_D_M * 0.5) - eye).normalized()
		var plate: MeshInstance3D = pv.rec_plates[i]
		var to := plate.position - eye
		var off := rad_to_deg(ahead.angle_to(to.normalized()))
		# G2F (the lead's ruling 1): the larger table plate hangs just inside the front on the right, about 35 degrees off.
		# PN1: the HUD copy that first justified 36 is gone; the bound stays because test_rec_payroll's
		# test_every_bay_reads_its_plate_from_the_staking_spot proves the whole plate is in the picture from the spot and
		# its letters read on the tape at every bay.
		t.check(off <= 36.0, "bay %d's plate is %.1f degrees off straight ahead from the staking spot (at most 36)" % [i + 1, off])
		t.check(absf(plate.position.x - Prison.REC_BAY_X_M[i]) < Prison.REC_BAY_W_M * 0.5 and plate.position.z > Prison.REC_BAY_FRONT_Z_M, "bay %d's plate is inside its own bay" % (i + 1))
		t.check(plate.position.y > 1.1 and plate.position.y < 1.9, "at eye height (%.2f)" % plate.position.y)
		var facing := -plate.global_transform.basis.z if plate.is_inside_tree() else -plate.transform.basis.z
		var back_to_eye := Vector3(eye.x - plate.position.x, 0, eye.z - plate.position.z).normalized()
		# RC1 (the lead): the plate is turned REC_PLATE_TURN_DEG past facing the spot, so that facing the machine square on
		# the whole of it is in the picture (test_rec_payroll). Its face still looks at the spot, at that angle exactly.
		# (The printed side is the quad's +z, PrisonView._face; `facing` above is its back.)
		var turned := rad_to_deg((-facing).normalized().angle_to(back_to_eye))
		t.check(absf(turned - PrisonView.REC_PLATE_TURN_DEG) < 0.5 and PrisonView.REC_PLATE_TURN_DEG <= 50.0,
			"bay %d's plate is turned %.1f degrees from the staking spot (REC_PLATE_TURN_DEG %.0f, at most 50), its face to the spot" % [i + 1, turned, PrisonView.REC_PLATE_TURN_DEG])
		t.check(to.length() < 2.0, "the staking spot is %.2f m from the plate" % to.length())
	var img := PrisonView.rec_plate_image(PrisonView.rec_plate_wrap(Recreation.plate_lines(Recreation.plate_of(&"coin"))))
	var letter := PrisonView.REC_PLATE_W / float(img.get_width()) * 7.0
	t.check(letter >= 0.04, "plate letters are %.3f m tall (at least 4 cm)" % letter)
	lv.free()

func test_a_machine_hangs_in_its_bay(t: T) -> void:
	var lv := _prison(true)
	var pv: PrisonView = lv.get_meta(&"prison")
	var rv := RecView.new()
	var me := {"x": Prison.REC_BAY_X_M[0], "z": Prison.REC_BAY_FRONT_Z_M - 1.0, "level": 0}
	var names := {"p0": "Ana", "p1": "Bo"}
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 40, 10]]), me, "p0", 1.0, 0.016, names)
	t.check(rv.views.has(0) and (rv.views[0] as Node3D).get_parent() == lv, "the coin's view stands in bay 1")
	t.check(((rv.views[0] as Node3D).position - pv.rec_bay_origins[0]).length() < 1e-6, "at the bay's origin")
	var lines := Recreation.plate_rows(Recreation.plate_of(&"coin"))
	t.eq(pv.rec_plate_rows[0], PrisonView.rec_plate_wrap(lines, [""]), "bay 1's plate carries exactly the plate's rows (G2F: a table, a footer row kept)")
	t.check(pv.rec_empty_cards[0] == null and pv.rec_empty_cards[1] != null and pv.rec_empty_cards[1].visible, "the red lamp is gone from bay 1; the empty bays keep theirs")
	t.eq(rv.bay_here, 0, "the player stands at bay 1")
	# The base's stake pattern (U6): the game's prompt style, E for the next printed stake.
	t.eq(rv.prompt, "F  STAKE 5    E  CHANGE", "the base's stake prompt")
	t.eq(rv.request(&"use"), ["stake", 5], "F asks the host for the picked stake, nothing more")
	t.check(rv.step_stake(), "E steps the stake")
	t.eq(rv.prompt, "F  STAKE 10    E  CHANGE", "to 10")
	t.eq(rv.request(&"use"), ["stake", 10], "F asks for 10")
	rv.step_stake()
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 40, 10]]), me, "p0", 1.05, 0.016, names)
	t.eq(rv.prompt, "F  STAKE 5    E  CHANGE", "and round to 5")
	# U5: less left than 10, only 5 is offered; less than 5, the allowance is spent.
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 37, 30]]), me, "p0", 1.1, 0.016, names)
	t.eq(rv.prompt, "F  STAKE 5", "7 left: only 5, and no E")
	t.check(not rv.step_stake(), "E has nothing to step")
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 37, 35]]), me, "p0", 1.1, 0.016, names)
	t.eq(rv.prompt, Recreation.SPENT_TEXT, "2 left, less than the smallest stake: spent")
	t.eq(rv.request(&"use"), [], "and F asks nothing")
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 0, 0]]), me, "p0", 1.1, 0.016, names)
	t.eq(rv.prompt, RecView.NO_CREDITS_TEXT, "nothing saved: said plainly")
	# A play in the air: the machine's own prompt, and the plate says who is playing for what.
	var flying := _block(["coin", "", ""], [["p0", 40, 15], ["p1", 40, 0]])
	flying["plays"] = [[1, "p0", 0, "coin", 5, "decided", 1.0, [1, 12], "heads", 10, 3.0]]
	rv.update(lv, pv, flying, me, "p0", 1.2, 0.016, names)
	t.eq(rv.prompt, "FLIPPING", "a decided coin still in the air says so")
	t.check(pv.rec_plate_rows[0].any(func(r: String) -> bool: return r.begins_with("IN PLAY: ANA, 5")), "the plate shows who is playing and the stake (%s)" % str(pv.rec_plate_rows[0]))
	# U8: one seat; a second convict is told who has it.
	rv.update(lv, pv, flying, me, "p1", 1.2, 0.016, names)
	t.eq(rv.prompt, "IN USE BY ANA", "a second convict at a one-seat machine")
	t.eq(rv.request(&"use"), [], "and F asks nothing")
	rv.update(lv, pv, flying, me, "p0", 3.0 + RecView.HOLD_AFTER + 0.1, 0.016, names)
	t.eq(rv.prompt, "F  STAKE 5    E  CHANGE", "landed (and HOLD_AFTER on, G2F), the bay takes the next stake")
	t.eq(pv.rec_plate_rows[0], PrisonView.rec_plate_wrap(lines, [""]), "and the plate's footer is empty again")
	# U10: reach is measured to the front line: the bay's corner is in reach.
	var corner := {"x": Prison.REC_BAY_X_M[0] + Prison.REC_BAY_W_M * 0.5 - 0.1, "z": Prison.REC_BAY_FRONT_Z_M - 1.0, "level": 0}
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 40, 10]]), corner, "p0", 4.0, 0.016, names)
	t.eq(rv.bay_here, 0, "1 m in front of the bay's corner is at the bay")
	var far := {"x": Prison.REC_BAY_X_M[0], "z": Prison.REC_BAY_FRONT_Z_M - 1.3, "level": 0}
	rv.update(lv, pv, _block(["coin", "", ""], [["p0", 40, 10]]), far, "p0", 4.0, 0.016, names)
	t.eq(rv.bay_here, -1, "1.3 m in front of the line is out of reach (1.2)")
	t.eq((rv.describe()["views"] as Dictionary).size(), 1, "the test channel describes the machine while the prison stands")
	lv.free()
	# SHIP-ON: the car leaves, the prison's level is freed; the views go with it and nothing reads them.
	t.eq((rv.describe()["views"] as Dictionary).size(), 0, "the prison freed, no machine view is described")
	t.check(rv.views.is_empty(), "and the views are forgotten")

func test_the_allowance_line_and_the_award(t: T) -> void:
	var b := _block(["coin", "", ""], [["p0", 40, 10], ["p1", 30, 30]])
	var in_room := Vector2(Prison.REC_BAY_X_M[1], Prison.REC_BAY_FRONT_Z_M - 2.0)
	t.eq(RecView.hud_line(b, "p0", in_room.x, in_room.y, 0), "ALLOWANCE LEFT 30 OF 40", "in the room: the allowance in credits and what is left")
	t.eq(RecView.hud_line(b, "p1", in_room.x, in_room.y, 0), "ALLOWANCE LEFT 0 OF 30", "spent: the numbers only (the words are the prompt's)")
	t.eq(RecView.hud_line(b, "p0", 9.0, 17.0, 0), "", "nothing in the hall")
	t.eq(RecView.hud_line(null, "p0", in_room.x, in_room.y, 0), "", "nothing with the flag off")
	var ledger := [[1, "p0", "coin", 10, 0, "tails", "paid"], [2, "p1", "coin", 10, 20, "heads", "paid"], [3, "p1", "coin", 5, 0, "", "refund"]]
	var award := RecView.award_lines(_block(["coin"], [], ledger, [["p0", 10], ["p1", -10]]), {"p0": "Ana", "p1": "Bo"})
	t.eq(award[0], "MOST GENEROUS TO THE COMPANY", "the award's title")
	t.eq(" ".join(PackedStringArray(award.slice(1))), "ANA GAVE 10 CREDITS BACK TO THE COMPANY TONIGHT. IT WAS NOTICED.", "the data file's own sentence, with the name and credits")
	for row in award:
		t.check(row.length() <= 30, "a board row fits (%s)" % row)
	t.eq(RecView.award_lines(_block(["coin"], [], []), {}), [] as Array[String], "no award before anyone plays")
	# F6 / U9: never under NO REPORT YET.
	var none: Array[String] = ["NO REPORT YET"]
	t.eq(RecView.board_with_award(none, award, false), award, "no report yet: the award stands alone")
	var rep: Array[String] = ["DAY 1  MADE"]
	t.eq(RecView.board_with_award(rep, award, true).size(), 1 + award.size(), "under a real report")
	t.eq(RecView.board_with_award(none, [] as Array[String], false), none, "no award: the board as it was")

## U2: every stake ends with one line saying what it came to; a refusal says why; a stake closed early says where it went.
func test_every_stake_ends_with_a_line(t: T) -> void:
	var names := {"p0": "Ana", "p1": "Bo"}
	var won := {"type": "recSettled", "playerId": "p0", "machine": "coin", "stake": 5, "pay": 10, "line": "heads", "how": "paid", "closed": ""}
	t.eq(RecView.note_for(won, "p0", names, false, false), "HEADS. 10 CREDITS INTO YOUR SAVINGS.", "a win")
	var lost := {"type": "recSettled", "playerId": "p0", "machine": "coin", "stake": 5, "pay": 0, "line": "tails", "how": "paid", "closed": ""}
	t.eq(RecView.note_for(lost, "p0", names, false, false), "TAILS. YOUR 5 CREDITS WENT TO THE COMPANY.", "a loss")
	var back := {"type": "recSettled", "playerId": "p0", "machine": "coin", "stake": 5, "pay": 5, "line": "", "how": "refund", "closed": "lights_out"}
	t.eq(RecView.note_for(back, "p0", names, true, false), "LIGHTS OUT. 5 CREDITS BACK TO SAVINGS.", "lights out refunds: where it went")
	var early := {"type": "recSettled", "playerId": "p0", "machine": "coin", "stake": 5, "pay": 10, "line": "heads", "how": "paid", "closed": "lights_out"}
	t.eq(RecView.note_for(early, "p0", names, true, false), "LIGHTS OUT. HEADS. 10 CREDITS INTO YOUR SAVINGS.", "lights out pays what was decided")
	t.eq(RecView.note_for(won, "p1", names, false, false), "", "nobody else's stake is my line")
	var cases := [["spent", Recreation.SPENT_TEXT, false, false], ["poor", "NOT ENOUGH CREDITS SAVED.", false, false], ["open", "FINISH THIS PLAY FIRST.", false, false],
		["closed", RecView.CLOSED_NIGHT, true, false], ["closed", RecView.CLOSED_MORNING, false, true], ["closed", RecView.CLOSED_BAY, false, false]]
	for c: Array in cases:
		t.eq(RecView.note_for({"type": "recRefused", "playerId": "p0", "why": c[0]}, "p0", names, c[2], c[3]), str(c[1]), "refused %s" % str(c[0]))
	t.eq(RecView.note_for({"type": "recRefused", "playerId": "p0", "why": "in use", "by": "p1"}, "p0", names, false, false), "IN USE BY BO.", "in use: by whom")
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(main.contains("RecView.note_for(e, link.my_id()") and main.contains("inv_view.say(rec_note, now)"), "client/main.gd says the line in the inventory's note")

## U3: in the morning wake a bay offers nothing; the lift's countdown keeps the prompt.
func test_the_morning_wake_keeps_the_lift_countdown(t: T) -> void:
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	var at := main.find("prompt = rec_view.prompt   # G1")
	t.check(at > 0, "the bay's prompt in the prompt chain")
	var head := main.rfind("\n", main.rfind("\n", at) - 1)
	var line := main.substr(head, main.rfind("\n", at) - head)
	t.check(line.contains("wake_left < 0.0"), "only outside the morning wake (%s)" % line.strip_edges())
	t.check(at < main.find("LIFT LEAVES IN %d"), "and before the countdown, which it then never hides")

## The look run's test hook (`credits <n>`, alone only): the player's savings become n, and nothing else in the run moves.
func test_the_look_runs_credits_hook(t: T) -> void:
	var lr := LocalRoom.new()
	lr.open_local("g1-credits", "T", false)
	t.check(not lr.test_credits(50), "no run: nothing to set")
	lr.start_run()
	var before: Run.RunState = lr.host.state
	t.check(lr.test_credits(250), "alone, with a run")
	var after: Run.RunState = lr.host.state
	t.eq((after.wallets[LocalRoom.ME] as Upgrades.UpgradeState).credits, 250, "the player's savings are the number asked")
	t.eq(after.players.size(), before.players.size(), "nobody else changes")
	t.check(not lr.test_credits(-1), "never below nothing")
	t.check(not lr.test_standin_stake(5), "no stand-in (bots=1 and standin): no stake")

## POL1: the Recreation Room's door is marked from down the hall: a sign hung across the hall before the door, facing
## back towards the lift (lettered on its back too), its foot above the doorways and its top under the ceiling, inside
## the hall's width; its letters at least 5 pixels wide at the game's 480x270 from REC_HANG_READ_M metres (the font is
## 5 pixels and a gap). Only on the plan with the room.
func test_the_door_is_marked_from_down_the_hall(t: T) -> void:
	var off := _prison(false)
	t.check(off.find_child("RecHangingSign", true, false) == null, "the recorded prison has no hanging sign")
	off.free()
	var lv := _prison(true)
	var pv: PrisonView = lv.get_meta(&"prison")
	t.eq(pv.rec_hanging.size(), 2, "the sign, lettered both sides")
	var front: MeshInstance3D = pv.rec_hanging[0]
	var n := front.basis.z.normalized()
	t.check(n.x < -0.99, "the front faces back down the hall, towards the lift (%s)" % str(n))
	t.check((pv.rec_hanging[1] as MeshInstance3D).basis.z.normalized().x > 0.99, "the back faces the other way")
	var q := front.mesh as QuadMesh
	var door_x := (Prison.REC_DOOR_X + 0.5) * 2.0
	var hz := (Prison.HALL_ROW + 0.5) * 2.0
	t.check(front.position.x < door_x - 0.5 and front.position.x > door_x - 2.0, "just before the door, on the way to it (x %.2f, door %.2f)" % [front.position.x, door_x])
	t.check(absf(front.position.z - hz) < 0.01 and q.size.x <= 2.0 - 0.14 - 0.1, "across the hall, inside its width (%.2f m)" % q.size.x)
	t.check(front.position.y - q.size.y * 0.5 > Level.DOOR_H + 0.1 and front.position.y + q.size.y * 0.5 < Level.LH - 0.2, "above the doorways, under the ceiling (%.2f to %.2f)" % [front.position.y - q.size.y * 0.5, front.position.y + q.size.y * 0.5])
	var chars := PrisonView.REC_HANG_TEXT.length()
	var char_m := q.size.x * float(6 * 2) / float(PixelFont.width(PrisonView.REC_HANG_TEXT) * 2 + 6)
	var span := 2.0 * PrisonView.REC_HANG_READ_M * tan(deg_to_rad(70.0) * 0.5) * (480.0 / 270.0)
	var px := char_m / span * 480.0
	t.check(px >= 5.0, "%d letters, each %.1f px wide at 480x270 from %.0f m" % [chars, px, PrisonView.REC_HANG_READ_M])
	t.check(PrisonView.REC_HANG_READ_M >= 7.0, "read from mid-hall (%.0f m)" % PrisonView.REC_HANG_READ_M)
	lv.free()
