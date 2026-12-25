# The camcorder's 5x7 character-generator font (src/render/pixelFont.ts, written to
# data/pixel_font.json by tools/build_rules.mjs). Draws on a CanvasItem or into an Image.
class_name PixelFont
extends RefCounted

static var _glyphs := {}

static func _load() -> void:
	if not _glyphs.is_empty():
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/pixel_font.json"))
	if d is Dictionary:
		_glyphs = d
	# The few marks speech needs that the OSD font lacks (src/game/announcer.ts EXTRA).
	_glyphs[","] = ["00000", "00000", "00000", "00000", "01100", "00100", "01000"]
	_glyphs["!"] = ["00100", "00100", "00100", "00100", "00100", "00000", "00100"]
	_glyphs["?"] = ["01110", "10001", "00001", "00010", "00100", "00000", "00100"]
	# K2: a percent sign, so no "%" is ever drawn blank (the lift terminal itself prints no percent since K3R).
	_glyphs["%"] = ["11000", "11001", "00010", "00100", "01000", "10011", "00011"]

static func known(ch: String) -> bool:
	_load()
	return _glyphs.has(ch)

static func rows(ch: String) -> Array:
	_load()
	if _glyphs.has(ch):
		return _glyphs[ch]
	var up := ch.to_upper()
	if _glyphs.has(up):
		return _glyphs[up]
	return _glyphs.get(" ", [])

## Width in font pixels (6 per character, no trailing gap).
static func width(text: String) -> int:
	return maxi(0, text.length() * 6 - 1)

## SM1: microseconds spent in draw() since the last take_spent_us() (the test channel's `perf` rows read it). Looks only.
static var _spent_us := 0

static func take_spent_us() -> int:
	var v := _spent_us
	_spent_us = 0
	return v

static func draw(ci: CanvasItem, text: String, pos: Vector2, px: float, col: Color) -> void:
	var us := Time.get_ticks_usec()
	_draw_text(ci, text, pos, px, col)
	_spent_us += Time.get_ticks_usec() - us

static func _draw_text(ci: CanvasItem, text: String, pos: Vector2, px: float, col: Color) -> void:
	# SM1: the same rectangles in the same order as before, read from a cache instead of worked out from the glyph
	# strings every frame (the HUD draws every frame). Same arithmetic: an int times px, so the floats are identical.
	var r := runs(text)
	var n := r.size()
	var k := 0
	while k < n:
		ci.draw_rect(Rect2(pos + Vector2(r[k] * px, r[k + 1] * px), Vector2(r[k + 2] * px, px)), col)
		k += 3

## SM1: each text's runs of lit pixels, three ints per run (x and y of its first pixel in font pixels, its width),
## in drawing order: characters left to right, rows top to bottom, runs left to right.
static var _runs := {}
const RUNS_CAP := 2048

static func runs(text: String) -> PackedInt32Array:
	var got: Variant = _runs.get(text)
	if got != null:
		return got
	var out := PackedInt32Array()
	for i in text.length():
		var r := rows(text[i])
		for y in r.size():
			var row: String = r[y]
			var x := 0
			while x < 5:
				if row[x] == "1":
					# Merge runs of lit pixels into one rectangle.
					var x1 := x
					while x1 + 1 < 5 and row[x1 + 1] == "1":
						x1 += 1
					out.append(i * 6 + x)
					out.append(y)
					out.append(x1 - x + 1)
					x = x1 + 1
				else:
					x += 1
	if _runs.size() >= RUNS_CAP:
		_runs.clear()   # the clock's text changes every second: keep the cache bounded
	_runs[text] = out
	return out

## Text with the camcorder's one-pixel dark drop shadow.
static func draw_shadowed(ci: CanvasItem, text: String, pos: Vector2, px: float, col: Color, shadow := Color(0, 0, 0, 0.55)) -> void:
	draw(ci, text, pos + Vector2(px, px), px, shadow)
	draw(ci, text, pos, px, col)

static func blit(img: Image, text: String, at: Vector2i, col: Color, scale := Vector2i(1, 1), flip := false) -> void:
	var w := width(text)
	for i in text.length():
		var r := rows(text[i])
		for y in r.size():
			var row: String = r[y]
			for x in 5:
				if row[x] != "1":
					continue
				var fx := i * 6 + x
				var fy := y
				if flip:
					fx = w - 1 - fx
					fy = 6 - fy
				for sy in scale.y:
					for sx in scale.x:
						var p := at + Vector2i(fx * scale.x + sx, fy * scale.y + sy)
						if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
							img.set_pixelv(p, col)

## TX2: a picture of writing as its texture takes it (Level.text_material): SHARP times as fine, with its mipmaps, so
## that from afar a stroke grows thin and does not drop out, and from near its edge stays an edge.
const SHARP := 4
static func sharp(img: Image) -> Image:
	var out := img.duplicate() as Image
	out.resize(img.get_width() * SHARP, img.get_height() * SHARP, Image.INTERPOLATE_NEAREST)
	out.generate_mipmaps()
	return out

## Wraps text into lines of at most `max_chars` characters, on spaces.
static func wrap(text: String, max_chars: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		if line == "":
			line = word
		elif line.length() + 1 + word.length() <= max_chars:
			line += " " + word
		else:
			out.append(line)
			line = word
	if line != "":
		out.append(line)
	return out

## Like wrap, in the same number of lines, but a last line that would hold one word alone ("...SQUEAK ALL" /
## "FLOOR") takes words from the lines above: the narrowest width that still needs no more lines is used.
static func wrap_even(text: String, max_chars: int) -> PackedStringArray:
	var out := PixelFont.wrap(text, max_chars)
	if out.size() < 2 or out[out.size() - 1].contains(" "):
		return out
	var w := max_chars
	while w > 1 and PixelFont.wrap(text, w - 1).size() == out.size():
		w -= 1
	return PixelFont.wrap(text, w)
