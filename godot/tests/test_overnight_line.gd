extends RefCounted
## PN1 (owner, 11 Dec: "I bought speed from the store, it was not there when I woke up the next day"). The rules are
## unchanged: what is carried is cleared overnight, only the cabinet keeps things. The screen now says so:
##   1. at the bunk, while anything is carried, the sleep prompt warns; with empty hands it is the plain prompt;
##   2. on waking, one line names what was carried at lights out and is gone, for a few seconds; nothing if nothing;
##   3. the shop card's line about the cabinet is drawn as brightly as the item rows, not in dim grey.

const T = preload("res://tests/t.gd")
const InvView = preload("res://client/inventory_view.gd")
const ShopView = preload("res://client/shop_view.gd")

const SIZES: Array[Vector2] = [Vector2(640, 360), Vector2(960, 540), Vector2(1280, 720), Vector2(1920, 1080)]
const EMPTY := [["", 0], ["", 0], ["", 0], ["", 0]]

func test_the_bunk_warns_only_while_carrying(t: T) -> void:
	t.eq(InvView.sleep_prompt(EMPTY), "HOLD F TO SLEEP", "empty hands: the plain prompt")
	t.eq(InvView.sleep_prompt([]), "HOLD F TO SLEEP", "no inventory: the plain prompt")
	var one := [["", 0], ["speed", 1], ["", 0], ["", 0]]
	t.eq(InvView.sleep_prompt(one), "HOLD F TO SLEEP. HANDS EMPTY BY MORNING", "carrying: the warning")
	t.eq(InvView.sleep_prompt([["marker", 0], ["", 0], ["", 0], ["", 0]]), "HOLD F TO SLEEP", "an empty count is not carrying")
	for sz in SIZES:
		var px := maxf(2.0, floor(sz.y / 320.0))
		var w := (PixelFont.width(InvView.sleep_prompt(one)) + 8) * px
		t.check(w <= sz.x * 0.94, "%s: the warned prompt fits across the screen (%.0f px)" % [sz, w])
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(main.contains("prompt = InventoryViewScript.sleep_prompt(inv_view.slots)"), "main.gd: the bunk's prompt is that")
	t.check(not main.contains("prompt = \"HOLD F TO SLEEP\""), "main.gd: no plain prompt left at the bunk")

func test_the_morning_names_what_went(t: T) -> void:
	t.eq(InvView.carried([["speed", 1], ["", 0], ["juice", 2], ["flare", 0]]), ["speed", "juice"] as Array[String], "carried: the items held, in slot order")
	t.eq(InvView.cleared_line(["speed"] as Array[String], EMPTY), "CLEARED OVERNIGHT: SPEED", "speed carried at lights out, gone: named")
	t.eq(InvView.cleared_line(["speed", "juice", "speed"] as Array[String], EMPTY), "CLEARED OVERNIGHT: SPEED, JUICE", "each name once")
	t.eq(InvView.cleared_line([] as Array[String], EMPTY), "", "nothing carried: nothing said")
	t.eq(InvView.cleared_line(["speed"] as Array[String], [["speed", 1], ["", 0], ["", 0], ["", 0]]), "", "still in the hands: not named")
	t.eq(InvView.cleared_line(["glow", "salts"] as Array[String], [["", 0], ["salts", 1], ["", 0], ["", 0]]), "CLEARED OVERNIGHT: GLOW", "only what went")
	var longest := InvView.cleared_line(["speed", "salts", "flare", "pinecone"] as Array[String], EMPTY)
	for sz in SIZES:
		var px := maxf(2.0, floor(sz.y / 320.0))
		t.check(PixelFont.width(longest) * px <= sz.x * 0.94, "%s: four items named fit across the screen (%s)" % [sz, longest])
	t.check(InvView.CLEARED_MS >= 4000, "it stays a few seconds (%d ms)" % InvView.CLEARED_MS)
	var v: Control = InvView.new()
	v.say(longest, 1000, InvView.CLEARED_MS)
	t.eq(v.message_now(1000 + InvView.CLEARED_MS - 1), longest, "on screen until its time")
	t.eq(v.message_now(1000 + InvView.CLEARED_MS + 1), "", "then gone")
	v.free()
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(main.contains("if _lights_out and not was_out:\n\t\t_night_bag = InventoryViewScript.carried(inv_view.slots)"),
		"main.gd: the bag is remembered as the lights go out")
	var upd := main.find("\tinv_view.update(s.get(\"inv\")")
	var woke := main.find("if str(e.get(\"type\", \"\")) == \"wokeUp\":")
	t.check(upd > 0 and woke > upd, "main.gd: on waking, compared with the hands after this frame's update")
	t.check(main.contains("var cleared := InventoryViewScript.cleared_line(_night_bag, inv_view.slots)") and main.contains("inv_view.say(cleared, now, InventoryViewScript.CLEARED_MS)"),
		"main.gd: the line is said for its time")

func test_the_shop_line_is_as_bright_as_the_rows(t: T) -> void:
	t.eq(ShopView.KEEP_INK, ShopView.PALE, "drawn in the item rows' colour")
	t.check(ShopView.KEEP_INK.a >= ShopView.DIM.a and ShopView.KEEP_INK.v > ShopView.DIM.v, "brighter than the old dim grey")
	t.eq(ShopView.KEEP_LINE, "KEEP IT IN YOUR CABINET OVERNIGHT.", "the same words, none added")
	var src := FileAccess.get_file_as_string("res://client/shop_view.gd")
	t.check(src.contains("PixelFont.draw_shadowed(self, KEEP_LINE, p0 + Vector2(6, 15) * px, px, KEEP_INK)"), "the card draws it so")
