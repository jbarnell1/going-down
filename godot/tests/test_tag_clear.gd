# POL-C: a crewmate's name tag never lands on the HUD's fixed elements (client/hud.gd tag_at, fixed_rects). Reviewers'
# pictures showed "BOT-1 - NO MIC" over the red banner ("ALL CAMERAS ON ..."), and over PLAY with its end off the
# screen. Checked at three window sizes with every fixed element up at once, for a tag anywhere on the screen.
extends RefCounted

const T = preload("res://tests/t.gd")
const HudView = preload("res://client/hud.gd")

const SIZES: Array[Vector2] = [Vector2(640, 360), Vector2(1280, 720), Vector2(1920, 1080)]

static func _busy_hud(wh: Vector2) -> Node:
	var hud: Node = HudView.new()
	hud.size = wh
	hud.osd_on = true
	hud.tape_text = "TAPES 340"
	hud.floor_quota_line = "FLOOR 400 OF 1160"
	hud.day_line = "DAY 900 OF 2400"
	hud.tenant_line = "TENANT IN 4:10"
	hud.stand_line = "ALL CAMERAS ON BOT-1, THE LAST ONE UP"
	hud.mark_line = "MARKS 2 OF 3"
	hud.subtitle = "The car is now leaving. Should you need us, press the button, and be patient."
	hud.prompt = "HOLD F TO PULL THEM UP"
	return hud

## The tag's drawn box, outline included, as hud.gd draws it.
static func _tag_rect(hud: Node, t: Dictionary) -> Rect2:
	var px: float = hud._scale()
	var tp := roundf(px * float(t["size"]))
	var o := maxf(1.0, floorf(tp * 0.5))
	var at: Vector2 = hud.tag_at(t, px)
	return Rect2(at - Vector2(o, o), Vector2(PixelFont.width(str(t["text"])) * tp + 2.0 * o, 7.0 * tp + 2.0 * o))

func test_the_pictures_cases_are_clear(t: T) -> void:
	var hud := _busy_hud(Vector2(1280, 720))
	# clinic-13: the tag drawn over the banner's line; cutter-after-cut: over PLAY, its end off the screen.
	for pos: Vector2 in [Vector2(640, 128), Vector2(1180, 70)]:
		var tag := {"text": "BOT-1 - NO MIC", "pos": pos, "alpha": 1.0, "size": 1.5}
		var r := _tag_rect(hud, tag)
		for k: Rect2 in hud.fixed_rects():
			t.check(not r.intersects(k), "a tag at %s (%s) is clear of %s" % [pos, r, k])
		t.check(r.position.x >= 0.0 and r.end.x <= 1280.0, "and on the screen (%s)" % r)
	hud.free()

func test_no_tag_lands_on_the_hud_anywhere(t: T) -> void:
	var bad := 0
	var n := 0
	for wh: Vector2 in SIZES:
		var hud := _busy_hud(wh)
		var keep: Array = hud.fixed_rects()
		for gx in 25:
			for gy in 25:
				var pos := Vector2(wh.x * (gx + 0.5) / 25.0, wh.y * (gy + 0.5) / 25.0)
				var tag := {"text": "BOT-1 - NO MIC", "pos": pos, "alpha": 1.0, "size": 1.5}
				var r := _tag_rect(hud, tag)
				n += 1
				var hit := not (r.position.x >= 0.0 and r.end.x <= wh.x and r.position.y >= 0.0 and r.end.y <= wh.y)
				for k: Rect2 in keep:
					hit = hit or r.intersects(k)
				if hit:
					bad += 1
					if bad <= 5:
						t.check(false, "at %dx%d a tag for %s lands at %s on the HUD" % [wh.x, wh.y, pos, r])
		hud.free()
	t.eq(bad, 0, "no tag lands on the HUD (%d placed)" % n)

func test_a_tag_in_the_clear_stays_over_its_crewmate(t: T) -> void:
	var hud := _busy_hud(Vector2(1280, 720))
	var tag := {"text": "BOT-1", "pos": Vector2(400, 330), "alpha": 1.0, "size": 1.5}
	var px: float = hud._scale()
	var tp := roundf(px * 1.5)
	var at: Vector2 = hud.tag_at(tag, px)
	t.eq(at, Vector2(floorf(400 - PixelFont.width("BOT-1") * tp * 0.5), floorf(330 - 9 * tp)), "nothing in the way: the tag is where it always was")
	hud.free()

# K2X: the lift terminal's panel (client/terminal_view.gd, handed over by client/main.gd as hud.tag_clear_rects while
# it is up): a tag that would touch it is not drawn (its crewmate is behind the panel); with none handed over nothing
# changes.
func test_no_tag_sits_under_the_terminal_panel(t: T) -> void:
	var bad := 0
	for wh: Vector2 in [Vector2(960, 540), Vector2(1280, 720)]:
		var hud := _busy_hud(wh)
		var panel := Rect2(wh.x * 0.015, wh.y * 0.2, wh.x * 0.97, wh.y * 0.45)
		hud.tag_clear_rects = [panel] as Array[Rect2]
		for gx in 25:
			for gy in 25:
				var tag := {"text": "BARTHOLOMEW - NO MIC", "pos": Vector2(wh.x * (gx + 0.5) / 25.0, wh.y * (gy + 0.5) / 25.0), "alpha": 1.0, "size": 1.5}
				var r := _tag_rect(hud, tag)
				var px: float = hud._scale()
				if r.intersects(panel) and not hud.tag_hidden(tag, px):
					bad += 1
					if bad <= 3:
						t.check(false, "at %dx%d a tag lands at %s on the panel %s" % [wh.x, wh.y, r, panel])
		hud.free()
	t.eq(bad, 0, "no tag is drawn on the terminal's panel")
	var clear := _busy_hud(Vector2(1280, 720))
	var far := {"text": "BOT-1", "pos": Vector2(400, 690), "alpha": 1.0, "size": 1.5}
	t.check(not clear.tag_hidden(far, clear._scale()), "with no panel no tag is hidden")
	clear.tag_clear_rects = [Rect2(0, 0, 1280, 200)] as Array[Rect2]
	t.check(not clear.tag_hidden(far, clear._scale()), "a tag clear of the panel is drawn")
	clear.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("hud.tag_clear_rects = "), "main hands the panel to the HUD")
