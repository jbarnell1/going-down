# UX1: what a brand-new player finds unclear in the first five minutes (client only). Proved here:
#   1. Arriving in the car (the run's start and every new floor), the view looks out through the middle of the doorway
#      from every spawn spot (they stand a metre to the side, where straight out of the car was the wall beside the
#      doors); a player who turned the view during the ride keeps it; other placements (bunk, hide) turn as before.
#   2. The practice floor's key prompts come one at a time, outside the car only, each gone once done: lamp, instrument,
#      flare; then nothing. A run's first floor asks for the instrument from the doors opening until it is raised once.
#      Every line names a key and an action only, and fits at 640 x 360 clear of the nerve block and the slot row.
#   3. The practice floor's goal is a corner line that stays; a run's first floor keeps its recorded line up until the
#      first credit, then it fades as before.
#   5. Alone, no F6/F8 line on arrival (FT1: never, not only after the tape); the caption keeps above the slot row.
#   6. The cabinet card holds its two lines, and its keys name the squares it shows.
#   7. The shop's item words are at full size, one line for the picked item, inside the card.
#   8. Esc CONTROLS at 640 x 360 is on the screen, title included; the notes line is on the top page only.
#   9. Tab while calm says what low nerve costs; not while shaken (the cure line is there then).
#  11. The tape look reads ON before anything sets it (the shader parameter is null until then), and T turns it off.
#  SM2. On the practice floor, held up and before the first credit, one line on how the instrument works (distance, not
#      where it points); it names no resident's rule and fits at 640 x 360 clear of the HUD's other lines.
extends RefCounted

const T = preload("res://tests/t.gd")
const Game = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const PlayLink = preload("res://client/play_link.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Shop = preload("res://sim/shop.gd")
const Inventory = preload("res://sim/inventory.gd")
const Nerve = preload("res://sim/nerve.gd")
const FirstSteps = preload("res://client/first_steps.gd")
const QuotaView = preload("res://client/quota_view.gd")
const HudScript = preload("res://client/hud.gd")
const CabView = preload("res://client/cabinet_view.gd")
const ShopView = preload("res://client/shop_view.gd")
const NoteReader = preload("res://client/note_reader.gd")

const SMALL := Vector2(640, 360)
const SIZES: Array[Vector2] = [Vector2(640, 360), Vector2(1280, 720), Vector2(1920, 1080)]
const DT := 1.0 / 60.0

## Where a view from `b` turned to `yaw` crosses the car's door line, as metres right of the doorway's middle (INF when
## it does not look out of the car).
static func _door_cross(car: Run.CarGeometry, b: Move.Body, yaw: float) -> float:
	var f := Vector2(-sin(yaw), -cos(yaw))
	var l := Run.car_local(car, b.x, b.z)
	var fu := f.x * car.in_x + f.y * car.in_z
	var fv := f.x * car.right_x + f.y * car.right_z
	if fu >= -1e-6:
		return INF
	return l[1] + (l[0] / -fu) * fv

func test_arrival_faces_the_doorway_from_every_spot(t: T) -> void:
	var margin := Run.CAR_DOOR_WIDTH / 2.0 - 0.3
	var cases := 0
	for sd: String in ["ux1-a", "ux1-b", "ux1-c", "late-2"]:
		for depth in range(0, 6):
			var car := Session.car_for(Session.plan_for(sd, depth, Places.FULL))
			for i in 4:
				var b := Run._car_slot(car, i)
				var cross := _door_cross(car, b, PlayLink.door_yaw(car, b))
				t.check(absf(cross) <= margin, "%s depth %d spot %d: the view leaves through the doorway (%.2f m off its middle)" % [sd, depth, i, cross])
				cases += 1
	t.check(cases == 96, "every seed, depth and spot was checked (%d)" % cases)

func test_the_game_places_you_facing_out(t: T) -> void:
	var lr := LocalRoom.new()
	lr.open_local("ux1-look", "T", true)
	lr.days = true
	lr.orientation_campaign = true
	lr.set_ready(true)
	var link := PlayLink.new(lr, true)
	var clock := 0.0
	var placed: Variant = null
	for i in 600:
		clock += DT
		var s := link.step(clock, {"dt": DT, "f": 0.0, "r": 0.0, "sprint": false, "creep": false, "yaw": 0.0, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0})
		if s.get("placed") is Dictionary:
			placed = s["placed"]
			break
	if not t.check(placed is Dictionary and link.body != null and link.car != null, "the run places the player"):
		lr.leave()
		return
	var p: Dictionary = placed
	t.check(Run.in_car(link.car, link.body), "placed in the car")
	t.check(bool(p.get("arrival", false)), "the placement is marked as an arrival")
	var cross := _door_cross(link.car, link.body, float(p["yaw"]))
	t.check(absf(cross) <= Run.CAR_DOOR_WIDTH / 2.0 - 0.3, "the yaw given looks out through the doorway (%.2f m off its middle)" % cross)
	lr.leave()

## The real game from Ready-up to the practice floor (whose spawn spots stand a metre to the side of the doorway's
## middle, even alone): once in the car the view looks out through the doorway, wherever it pointed before.
func test_ready_up_to_the_car_faces_the_doors(t: T) -> void:
	var game := GameScene.instantiate() as Game
	game.automated = true
	game.ready_arg = false
	game._orientation_campaign = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game._play_alone()
	for i in 20:
		game._process(0.016)
		OS.delay_msec(10)
	t.check(game.mode != "game", "on Ready-up before READY (%s)" % game.mode)
	game.yaw = 2.9
	game._on_ready_pressed(true)
	var frames := 0
	for i in 200:
		game._process(0.016)
		OS.delay_msec(10)
		if game.mode == "game" and game.link != null and game.link.body != null and game.snap.has("me"):
			frames += 1
			if frames >= 10:
				break
	if not t.check(frames >= 10 and game.link.car != null, "in the car, in the game (%s, %d frames)" % [game.mode, frames]):
		game.free()
		return
	t.eq(str(game.link.plan.place), "orientation", "the practice floor")
	t.check(game.announcer.bank_open and not game.announcer.friend_up, "FT1: the voice is told what this screen's world says")
	game._process(0.016)
	t.check(game.hud.menu_rows().has(["L", "LAMP"]) and not game.hud.menu_rows().has(["TAP R", "CLOSE THE WHEEL"]), "with lamps, the Esc list has the lamp's key")
	game.snap.erase("lamps")
	game._host_tools_hud()
	t.check(not game.hud.menu_rows().has(["L", "LAMP"]) and game.hud.menu_rows().has(["TAP R", "CLOSE THE WHEEL"]), "without, the list as it was")
	var l := Run.car_local(game.link.car, game.link.body.x, game.link.body.z)
	t.check(absf(l[1]) >= 0.9, "standing to the side of the doorway's middle (%.2f m)" % l[1])
	var cross := _door_cross(game.link.car, game.link.body, game.yaw)
	t.check(absf(cross) <= Run.CAR_DOOR_WIDTH / 2.0 - 0.3, "the view looks out through the doorway (yaw %.2f, %.2f m off its middle)" % [game.yaw, cross])
	game.free()

func test_a_turned_view_is_kept_on_arrival(t: T) -> void:
	t.eq(Game.placed_view_yaw({"x": 0.0, "yaw": 1.25, "arrival": true}, false), 1.25, "an arrival turns a view nobody moved")
	t.eq(Game.placed_view_yaw({"x": 0.0, "yaw": 1.25, "arrival": true}, true), null, "an arrival keeps a view turned during the ride")
	t.eq(Game.placed_view_yaw({"x": 0.0, "yaw": 0.5}, true), 0.5, "the bunk or a hide turns the view as before")
	t.eq(Game.placed_view_yaw({"x": 0.0}, false), null, "a placement with no yaw does not turn")
	t.eq(Game.placed_view_yaw(null, false), null, "no placement, no turn")

func test_practice_steps_one_at_a_time(t: T) -> void:
	var f := FirstSteps.new()
	t.eq(f.practice_line(false, true, 0, true), "", "never in the car")
	t.eq(f.practice_line(true, true, 0, true), FirstSteps.LAMP, "out of the car: the lamp first")
	f.note(true, [], "me")
	t.eq(f.practice_line(true, true, 0, true), FirstSteps.LAMP, "the instrument raised early does not skip the lamp's line")
	f.note(false, [{"type": "lampSwitched", "playerId": "other"}], "me")
	t.eq(f.practice_line(true, true, 0, true), FirstSteps.LAMP, "a crewmate's lamp is not yours")
	f.note(false, [{"type": "lampSwitched", "playerId": "me", "on": true}], "me")
	t.eq(f.practice_line(true, true, 2, true), FirstSteps.FLARE_IN_HAND, "lamp and instrument done: the flare in hand")
	t.eq(f.practice_line(true, true, 2, false), "3 THEN CLICK  THROW A FLARE", "the flare in slot 3, not in hand")
	f.note(false, [{"type": "flareUsed", "playerId": "me"}], "me")
	t.eq(f.practice_line(true, true, 2, false), "", "all three done: nothing")
	var g := FirstSteps.new()
	t.eq(g.practice_line(true, false, -1, false), FirstSteps.INSTRUMENT, "no lamp: straight to the instrument")
	g.note(true, [], "me")
	t.eq(g.practice_line(true, false, -1, false), "", "no flare either: nothing after the instrument")

func test_first_floor_asks_for_the_instrument_once(t: T) -> void:
	var f := FirstSteps.new()
	t.check(not f.is_first_floor(1, 0), "home or the practice floor is not the first floor")
	t.check(f.is_first_floor(1, 1), "the first floor below home")
	t.check(not FirstSteps.out_on_floor("unloading", true), "aboard with the doors open is not out")
	t.check(FirstSteps.out_on_floor("unloading", false) and FirstSteps.out_on_floor("away", false), "stepped off: out")
	t.check(not FirstSteps.out_on_floor("riding", false), "riding is not out")
	t.eq(f.first_floor_line(true, FirstSteps.out_on_floor("unloading", true)), "", "not in the car")
	f.note(true, [], "me", true)
	t.eq(f.first_floor_line(true, true), FirstSteps.INSTRUMENT, "a raise in the car (nothing records there) does not finish it: out of the car it asks")
	t.check(not f.is_first_floor(1, 2), "the next floor is not")
	t.eq(f.first_floor_line(false, true), "", "nor asked there")
	t.check(not f.is_first_floor(2, 1), "the next day's floor 1 is not either")
	f.note(true, [], "me")
	t.eq(f.first_floor_line(true, true), "", "raised once: never again")
	f.reset()
	t.check(f.is_first_floor(1, 3), "a new run: its own first floor")

func test_step_words_are_short_and_fit(t: T) -> void:
	var lines: Array[String] = [FirstSteps.LAMP, FirstSteps.INSTRUMENT, FirstSteps.FLARE_IN_HAND, FirstSteps.FLARE_SLOT % 4, QuotaView.PRACTICE_MET, "PRACTICE RECORDED 0/1"]
	for l in lines:
		t.check(l.length() <= 28, "\"%s\" is short (%d)" % [l, l.length()])
		for word: String in ["RESIDENT", "LOOK", "WATCH", "MOVE", "NEAR", "CLOSE", "AIM", "POINT", "RULE"]:
			t.check(not l.contains(word), "\"%s\" says nothing about what it records or a rule (%s)" % [l, word])
	for sz in SIZES:
		var hud: Hud = HudScript.new()
		hud.size = sz
		hud.nerve = [100.0, -3.0, -2.0, -1.0, 1.0, -15.0, 0.0]
		hud.plan(0)
		var px := hud._scale()
		for l: String in lines.slice(0, 4):
			hud.prompt = l
			var nerve := hud.nerve_box(px)   # as drawn with the line up: at 640 x 360 it steps up off a long one (AV7V)
			var w := PixelFont.width(l) * px
			var r := Rect2((sz.x - w) * 0.5, hud._prompt_y(px) - 3.0 * px, w, 16.0 * px)
			t.check(Rect2(Vector2.ZERO, sz).encloses(r), "%s: \"%s\" is on the screen" % [sz, l])
			t.check(not r.intersects(nerve), "%s: \"%s\" is clear of the nerve block" % [sz, l])
			t.check(r.end.y <= hud.slot_row_top(), "%s: \"%s\" is above the slot row" % [sz, l])
		hud.free()

func test_goal_lines_stay_until_met(t: T) -> void:
	t.eq(QuotaView.practice_hud_text({"earned": 0, "needed": 1}, "away"), "PRACTICE RECORDED 0/1", "the practice goal")
	t.eq(QuotaView.practice_hud_text({"earned": 1, "needed": 1}, "away"), QuotaView.PRACTICE_MET, "met: what to do next")
	t.eq(QuotaView.practice_hud_text({"earned": 0, "needed": 1}, "riding"), "", "not while riding")
	t.eq(QuotaView.practice_hud_text(null, "away"), "", "no quota, no line")
	var hud: Hud = HudScript.new()
	hud.size = Vector2(1280, 720)
	hud.osd_on = true
	hud.floor_quota_line = "FLOOR RECORDED 0/400"
	hud.floor_quota_keep = true
	t.check(hud.visible_lines(1000).has("FLOOR RECORDED 0/400"), "shown on arrival")
	t.check(hud.visible_lines(60000).has("FLOOR RECORDED 0/400"), "kept: still up a minute later")
	hud.floor_quota_keep = false
	hud.floor_quota_line = "FLOOR RECORDED 40/400"
	t.check(hud.visible_lines(61000).has("FLOOR RECORDED 40/400"), "the first credit shows")
	t.check(not hud.visible_lines(61000 + 6000).has("FLOOR RECORDED 40/400"), "then it fades as before")
	hud.free()

func test_caption_keeps_above_the_slot_row(t: T) -> void:
	for sz in SIZES:
		var hud: Hud = HudScript.new()
		hud.size = sz
		hud.subtitle = "WELCOME ABOARD! EVERY FLOOR YOU VISIT BRINGS YOUR FREEDOM A LITTLE CLOSER. STATISTICALLY."
		var sr := hud.subtitle_rect()
		t.check(sr.end.y <= hud.slot_row_top(), "%s: the caption %s ends above the slot row (%.0f)" % [sz, sr, hud.slot_row_top()])
		if sz.y >= 720.0:
			t.check(absf(sr.end.y - sz.y * 0.91) < 0.01, "%s: where it was before at this size (%.2f)" % [sz, sr.end.y])
		hud.free()

func test_alone_no_line_about_the_hosts_keys(t: T) -> void:
	var game := GameScene.instantiate() as Game
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	game._play_alone()
	t.eq(game.hud.note, "", "alone on this PC: no F6/F8 line")
	game.start.playtest_available = false
	game._host_keys_notice()
	t.eq(game.hud.note, "", "nor the shared room's line where there is no floor picker")
	game.start.playtest_available = true
	game._process(0.016)
	t.check(game.hud.menu_rows().any(func(r: Array) -> bool: return str(r[0]) == "F6"), "the controls card still lists F6")
	# 11: the tape look before anything set it.
	t.eq(game.tape_mat.get_shader_parameter("strength"), null, "the cause: the parameter reads null until set")
	t.check(bool(game.esc_menu.tabs.tape_get.call()), "Settings, Picture: TAPE LOOK reads ON")
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_T
	k.physical_keycode = KEY_T
	game._input(k)
	t.eq(float(game.tape_mat.get_shader_parameter("strength")), 0.0, "the first T turns it off")
	t.check(not bool(game.esc_menu.tabs.tape_get.call()), "and the setting reads OFF")
	game._input(k)
	t.eq(float(game.tape_mat.get_shader_parameter("strength")), 1.0, "T again: on")
	game.free()

func test_cabinet_card_holds_its_words(t: T) -> void:
	for sz in SIZES:
		for open_slots: int in [4, 6, 8]:
			var v: Control = CabView.new()
			v.size = sz
			v.set(&"cab_open", open_slots)
			v.set(&"cab", Shop.empty_cabinet())
			var shown: int = v.call(&"shown_count")
			var keys := CabView.keys_line(shown)
			t.check(keys.contains("SHIFT 1-%d TAKE OUT" % open_slots), "%s, %d open: the keys name %d squares (%s)" % [sz, open_slots, open_slots, keys])
			var px := maxf(2.0, floor(sz.y / 320.0))
			var card: Rect2 = v.call(&"card_rect")
			for l: String in [CabView.LINE, keys]:
				t.check((PixelFont.width(l) + 12) * px <= card.size.x + 0.01, "%s, %d open: \"%s\" is inside the card" % [sz, open_slots, l])
			t.check(Rect2(Vector2.ZERO, sz).encloses(card), "%s, %d open: the card is on the screen" % [sz, open_slots])
			v.free()

func test_shop_words_full_size_inside_the_card(t: T) -> void:
	for item: String in Shop.ITEMS:
		var words := str(Inventory.item_row(item).get("shop", ""))
		t.check(words != "" and PixelFont.width(words) + 12 <= ShopView.CARD_WIDTH, "%s: its words fit the card at full size (%d)" % [item, PixelFont.width(words)])
	var v: Control = ShopView.new()
	for k in Shop.ITEMS.size():
		var key := InputEventKey.new()
		key.pressed = true
		key.physical_keycode = KEY_1 + k
		v.call(&"key", key)
		t.eq(v.call(&"desc_line"), str(Inventory.item_row(Shop.ITEMS[k]).get("shop", "")), "key %d: the line under the list is that item's words" % (k + 1))
	v.free()
	var src := FileAccess.get_file_as_string("res://client/shop_view.gd")
	t.check(not src.contains("px * 0.5, DIM if not can else PALE"), "no half-size column of words")
	t.check(src.contains("PixelFont.draw(self, desc_line(), Vector2(p0.x + 6.0 * px, y), px, PALE)"), "the drawn line is desc_line, at full size, under the list")
	t.check(src.contains("(Shop.ITEMS.size() + 1) * row_h"), "the card has the row for them")

func test_controls_card_fits_640x360(t: T) -> void:
	var hud: Hud = HudScript.new()
	hud.size = SMALL
	hud.menu_note = "THE RUN DOES NOT PAUSE"
	hud.f6_row = true
	hud.f8_row = "host"
	var card: Dictionary = hud.menu_card(SMALL)
	var r: Rect2 = card["rect"]
	t.check(Rect2(Vector2.ZERO, SMALL).encloses(r), "the card %s is on the screen, its title included" % r)
	t.eq((card["cols"] as Array).size(), 2, "two columns")
	for sz: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var big: Dictionary = hud.menu_card(sz)
		t.check(bool(big["fits"]) and float(big["sc"]) >= 1.0, "%s: as before, a layout that fits with its margin" % sz)
	hud.free()
	var nr: Control = NoteReader.new()
	nr.set(&"menu_on", true)
	nr.set(&"menu_top", true)
	t.check(str(nr.call(&"menu_line")).begins_with("N  NOTES READ TONIGHT"), "the notes line on the Esc top page")
	nr.set(&"menu_top", false)
	t.eq(nr.call(&"menu_line"), "", "not over CONTROLS")
	nr.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("note_reader.menu_top = hud.menu_page == \"top\""), "the game tells the reader which page is up")

## The eye marks at 640 x 360 with a prompt and a one-row caption: clear of both (the caption kept off the slot row had
## put the eyes into the prompt's band).
func test_eyes_clear_of_prompt_and_caption(t: T) -> void:
	for sz in SIZES:
		var hud: Hud = HudScript.new()
		hud.size = sz
		hud.eyes = {"on": true, "need": 1, "lit": 0, "all": false}
		hud.prompt = FirstSteps.FLARE_IN_HAND
		hud.subtitle = "YOU'RE IN GOOD HANDS! NOT OURS."
		var px := hud._scale()
		var y := hud.eyes_y(px)
		var h := 7.0 * px
		var band := Rect2(0.0, y - h * 0.5 - 3.0 * px, sz.x, h + 6.0 * px)
		var pr := Rect2(0.0, hud._prompt_y(px) - 3.0 * px, sz.x, 16.0 * px)
		t.check(not band.intersects(pr), "%s: the eyes %s are clear of the prompt %s" % [sz, band, pr])
		t.check(not band.intersects(hud.subtitle_rect()), "%s: and of the caption %s" % [sz, hud.subtitle_rect()])
		t.check(band.position.y >= 0.0, "%s: on the screen" % sz)
		hud.free()

## The marks draw what the host asks for, however many (from floor 8 a crew of four needs three, a crew of eight more):
## "held" is shown only when it is held, and one eye short it is the last mark that pulses.
func test_eyes_show_as_many_as_are_needed(t: T) -> void:
	for need in range(1, 8):
		for lit in range(0, need + 2):
			var m: Dictionary = HudScript.eye_marks({"on": true, "need": need, "lit": lit, "all": lit >= need})
			t.eq(int(m["need"]), need, "%d needed: as many marks" % need)
			t.eq(int(m["lit"]), mini(lit, need), "%d of %d lit" % [lit, need])
			t.eq(bool(m["all"]), lit >= need, "%d of %d: held or not" % [lit, need])
			t.eq(bool(m["last"]), need > 1 and lit == need - 1, "%d of %d: one short or not" % [lit, need])
	for sz in SIZES:
		var hud: Hud = HudScript.new()
		hud.size = sz
		t.check(hud.eyes_width(7, hud._scale()) + 8.0 * hud._scale() <= sz.x, "%s: seven marks are on the screen" % sz)
		hud.free()

func test_tab_says_what_low_nerve_costs(t: T) -> void:
	var hud: Hud = HudScript.new()
	hud.size = Vector2(1280, 720)
	hud.display = true
	hud.nerve = [100.0, -3.0, -2.0, -1.0, 1.0, -15.0, 0.0]
	var want := "UNDER %d: %s" % [int(Nerve.SHAKEN_BELOW), HudScript.NERVE_COST]
	var drawn := hud.nerve_drawn_lines()
	t.eq(drawn[drawn.size() - 1], want, "Tab while calm ends with the cost")
	t.check(hud.visible_lines(1000).has(want), "and it is on the screen")
	hud.display = false
	t.check(not hud.nerve_drawn_lines().has(want), "not without Tab")
	hud.display = true
	hud.nerve = [18.0, -3.0, -2.0, -1.0, 1.0, -15.0, 1.0]
	t.check(not hud.nerve_drawn_lines().has(want), "not while shaken (the cure line is shown then)")
	for sz in SIZES:
		hud.size = sz
		hud.nerve = [100.0, -3.0, -2.0, -1.0, 1.0, -15.0, 0.0]
		var box := hud.nerve_box(hud._scale())
		t.check(Rect2(Vector2.ZERO, sz).encloses(box), "%s: the Tab block %s is on the screen" % [sz, box])
		t.check((PixelFont.width(want) + 6) * hud._scale() <= box.size.x, "%s: the line is inside its box" % sz)
		hud.prompt = FirstSteps.FLARE_SLOT % 1
		hud.subtitle = "WELCOME ABOARD! EVERY FLOOR YOU VISIT BRINGS YOUR FREEDOM A LITTLE CLOSER. STATISTICALLY."
		var px := hud._scale()
		var pw := PixelFont.width(hud.prompt) * px
		var pr := Rect2((sz.x - pw) * 0.5, hud._prompt_y(px) - 3.0 * px, pw, 16.0 * px)
		var tb := hud.nerve_box(px)
		t.check(not tb.intersects(pr) and Rect2(Vector2.ZERO, sz).encloses(tb), "%s: Tab's block %s is clear of a prompt %s, on the screen" % [sz, tb, pr])
		t.check(not tb.intersects(hud.subtitle_rect()), "%s: and of the caption" % sz)
		hud.prompt = ""
		hud.subtitle = ""
	hud.free()

## SM2: on the practice floor, once the instrument step is done, while it is held up and until the floor's first
## credit: one short line on how the instrument works (distance, not where it points), nothing about any resident.
func test_practice_says_how_the_instrument_works(t: T) -> void:
	var f := FirstSteps.new()
	t.eq(f.practice_line(true, true, 2, false, true, 0), FirstSteps.LAMP, "the lamp's step still comes first")
	f.note(false, [{"type": "lampSwitched", "playerId": "me", "on": true}], "me")
	t.eq(f.practice_line(true, true, 2, false, false, 0), FirstSteps.INSTRUMENT, "then the instrument's step")
	f.note(true, [], "me")
	t.eq(f.practice_line(true, true, 2, false, true, 0), FirstSteps.RECORD, "held up, nothing recorded yet: how it works")
	t.eq(f.practice_line(false, true, 2, false, true, 0), "", "never in the car")
	t.eq(f.practice_line(true, true, 2, false, false, 0), "3 THEN CLICK  THROW A FLARE", "lowered: the flare's step")
	t.eq(f.practice_line(true, true, 2, false, true, 1), "3 THEN CLICK  THROW A FLARE", "after the first credit: never again")
	t.eq(f.practice_line(true, true, -1, false, true, -1), "", "no quota block: not shown")
	t.eq(f.first_floor_line(true, true), "", "a run's first floor never shows it")
	var l := FirstSteps.RECORD
	t.check(l.length() <= 28, "\"%s\" is short (%d)" % [l, l.length()])
	for word: String in ["RESIDENT", "LOOK", "WATCH", "SEE", "EYE", "MOVE", "STILL", "TURN", "AWAY", "BACK", "BEHIND", "ALONE", "RULE", "WHILE", "WHEN"]:
		t.check(not l.contains(word), "\"%s\" says nothing about a resident's rule (%s)" % [l, word])
	for sz in SIZES:
		var hud: Hud = HudScript.new()
		hud.size = sz
		hud.nerve = [100.0, -3.0, -2.0, -1.0, 1.0, -15.0, 0.0]
		hud.eyes = {"on": true, "need": 1, "lit": 0, "all": false}
		hud.osd_on = true
		hud.floor_quota_line = "PRACTICE RECORDED 0/1"
		hud.floor_quota_keep = true
		hud.prompt = l
		hud.subtitle = "WELCOME ABOARD! EVERY FLOOR YOU VISIT BRINGS YOUR FREEDOM A LITTLE CLOSER. STATISTICALLY."
		hud.plan(1000)
		var px := hud._scale()
		var w := PixelFont.width(l) * px
		var r := Rect2((sz.x - w) * 0.5, hud._prompt_y(px) - 3.0 * px, w, 16.0 * px)
		t.check(Rect2(Vector2.ZERO, sz).encloses(r), "%s: on the screen" % sz)
		t.check(not r.intersects(hud.nerve_box(px)), "%s: clear of the nerve block" % sz)
		t.check(r.end.y <= hud.slot_row_top(), "%s: above the slot row" % sz)
		t.check(not r.intersects(hud.subtitle_rect()), "%s: clear of the caption %s" % [sz, hud.subtitle_rect()])
		var eh := 7.0 * px
		t.check(not r.intersects(Rect2(0.0, hud.eyes_y(px) - eh * 0.5 - 3.0 * px, sz.x, eh + 6.0 * px)), "%s: clear of the eye marks" % sz)
		var gw := PixelFont.width(hud.floor_quota_line) * px
		var goal := Rect2(sz.x - gw - 40.0 * px, 0.0, gw + 40.0 * px, 60.0 * px)
		t.check(not r.intersects(goal), "%s: clear of the corner goal line" % sz)
		hud.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("inst is Dictionary and bool((inst as Dictionary).get(\"raised\", false)), recorded)"), "the game passes the raised instrument and the floor's credits")
