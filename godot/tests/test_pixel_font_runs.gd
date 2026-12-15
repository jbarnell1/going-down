# SM1: the pixel font draws from a cache of each text's lit runs instead of working them out from the glyph strings
# every frame. What it draws must not change at all (the HUD is the instrument's voice on screen): the same
# rectangles, in the same order, with the same float values. The reference below is the drawing loop as it was before
# the cache (client/pixel_font.gd at 163678d), kept here word for word, building the Rect2 list it drew.
extends RefCounted

const T = preload("res://tests/t.gd")

## The old loop, its draw_rect turned into an append.
static func _old_rects(text: String, pos: Vector2, px: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in text.length():
		var r := PixelFont.rows(text[i])
		for y in r.size():
			var row: String = r[y]
			var x := 0
			while x < 5:
				if row[x] == "1":
					var x1 := x
					while x1 + 1 < 5 and row[x1 + 1] == "1":
						x1 += 1
					out.append(Rect2(pos + Vector2((i * 6 + x) * px, y * px), Vector2((x1 - x + 1) * px, px)))
					x = x1 + 1
				else:
					x += 1
	return out

## The new loop's rectangles: _draw_text's expression over runs(text) (the source check below keeps the two the same).
static func _new_rects(text: String, pos: Vector2, px: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var r := PixelFont.runs(text)
	var n := r.size()
	var k := 0
	while k < n:
		out.append(Rect2(pos + Vector2(r[k] * px, r[k + 1] * px), Vector2(r[k + 2] * px, px)))
		k += 3
	return out

const DRAW_LINE := "ci.draw_rect(Rect2(pos + Vector2(r[k] * px, r[k + 1] * px), Vector2(r[k + 2] * px, px)), col)"

static func _texts() -> Array[String]:
	var out: Array[String] = ["", " ", "PLAY >", "PLAY  ", "SP 1:02:03", "#x3 0420", "HOLD F TO PULL THEM UP",
		"ALL CAMERAS ON BOT-1, THE LAST ONE UP", "the car is now leaving. should you need us?", "100% DONE!", "~`^{}|\\<é>ü€",
		"TENANT IN 4:10", "FLOOR 400 OF 1160", "DAY 900 OF 2400"]
	# Every character code from space to tilde, alone and all in one line.
	var all := ""
	for c in range(32, 127):
		out.append(String.chr(c))
		all += String.chr(c)
	out.append(all)
	out.append(all.to_lower())
	return out

func test_same_rectangles_in_the_same_order(t: T) -> void:
	var cases := 0
	for text in _texts():
		for px: float in [1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 0.75]:
			for pos: Vector2 in [Vector2.ZERO, Vector2(17, 9), Vector2(640.5, 359.5), Vector2(1003.25, 77.125), Vector2(-3, 2)]:
				var a := _old_rects(text, pos, px)
				var b := _new_rects(text, pos, px)
				cases += 1
				if a != b:
					t.check(false, "'%s' at %s, px %s: %d rects before, %d after, first differing %s" % [text, pos, px, a.size(), b.size(), _first_diff(a, b)])
					return
	t.check(cases > 3000, "every case compared (%d)" % cases)

static func _first_diff(a: Array[Rect2], b: Array[Rect2]) -> String:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return "#%d %s vs %s" % [i, a[i], b[i]]
	return "(lengths)"

func test_cache_hits_and_stays_bounded(t: T) -> void:
	var first := PixelFont.runs("SP 0:00:00")
	t.check(PixelFont.runs("SP 0:00:00") == first, "a second ask gives the same runs")
	for i in PixelFont.RUNS_CAP + 10:
		PixelFont.runs("SP %d" % i)
	t.check(PixelFont._runs.size() <= PixelFont.RUNS_CAP, "the cache stays at most %d texts (%d)" % [PixelFont.RUNS_CAP, PixelFont._runs.size()])
	t.check(PixelFont.runs("PLAY >") == PixelFont.runs("PLAY >"), "and still answers after a clear")

func test_draw_uses_the_checked_expression(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://client/pixel_font.gd")
	t.check(src.contains(DRAW_LINE), "client/pixel_font.gd draws each run with the expression this test checks")
	t.check(src.count("draw_rect(") == 1, "and draws nothing else (%d draw_rect calls)" % src.count("draw_rect("))
