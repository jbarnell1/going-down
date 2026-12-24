extends RefCounted
## Reads the writing on a built floor, as it is drawn: every Label3D; every picture made in code (the letters are read
## back from the pixels, by the shapes of client/pixel_font.gd, and counted once for every quad that shows them); a
## picture from a file by its name when it is a sign; and letters built of boxes from the lists their views keep.
## Headless, a texture updated in place still gives its first picture: read such a picture itself (the kiosk's glass).
## For tests/test_wall_words.gd.

const PixelFont = preload("res://client/pixel_font.gd")

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
## The sizes the font is printed at (pixels across and up for one font pixel).
const SCALES: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 3), Vector2i(4, 4)]

static var _glyphs := {}       # the seven rows as one number -> the letter
static var _tops := {}         # the first row -> how far in its first lit pixel is
static var _read := {}         # Texture2D -> {letters, and the text of each part asked for}

static func _load() -> void:
	if not _glyphs.is_empty():
		return
	for ch in LETTERS:
		var key := 0
		var rows := PixelFont.rows(ch)
		for y in 7:
			var bits := 0
			for x in 5:
				bits = bits * 2 + int(str(rows[y])[x] == "1")
			key = key * 32 + bits
			if y == 0:
				_tops[bits] = str(rows[0]).find("1")
		_glyphs[key] = ch

## The letters in a picture: [letter, rect (pixels), its size (one of SCALES), its colour].
static func _letters(img: Image) -> Array:
	_load()
	var im := img.duplicate() as Image
	if im.is_compressed():
		return []
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	var px := im.get_data().to_int32_array()
	var out: Array = []
	for sc in SCALES:
		if w < 11 * sc.x or h < 7 * sc.y:
			continue
		for y in h - 7 * sc.y + 1:
			var at := y * w
			for x in w:
				var ink := px[at + x]
				if (x > 0 and px[at + x - 1] == ink) or (y > 0 and px[at + x - w] == ink):
					continue
				for top: int in _tops:
					var x0 := x - int(_tops[top]) * sc.x
					if x0 < 0 or x0 + 5 * sc.x > w or _row(px, at + x0, sc.x, ink) != top:
						continue
					var key := top
					for r in range(1, 7):
						key = key * 32 + _row(px, at + r * sc.y * w + x0, sc.x, ink)
					if _glyphs.has(key):
						out.append([_glyphs[key], Rect2i(x0, y, 5 * sc.x, 7 * sc.y), sc, ink])
	return out

## The writing in the part `part` (pixels) of a picture whose letters are `letters`, its lines one space apart: letters
## side by side are a word (a letter on its own is none), words up to three letters apart are one line.
static func _text_in(letters: Array, part: Rect2) -> String:
	var lines := PackedStringArray()
	for sc in SCALES:
		var found := {}
		for l: Array in letters:
			if l[2] == sc and part.encloses(Rect2(l[1])):
				found[(l[1] as Rect2i).position] = l
		var starts := found.keys()
		starts.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		var used := {}
		for p: Vector2i in starts:
			if used.has(p):
				continue
			var text := ""
			var q := p
			var gap := 0
			var touching := false
			while gap < 4:
				if found.has(q) and int(found[q][3]) == int(found[p][3]):
					touching = touching or (gap == 0 and text != "")
					text += (" " if gap > 0 else "") + str(found[q][0])
					used[q] = true
					gap = 0
				else:
					gap += 1
				q.x += 6 * sc.x
			if touching:
				lines.append(text)
	return " ".join(lines)

## The writing in a whole picture.
static func read(img: Image) -> String:
	return _text_in(_letters(img), Rect2(Vector2.ZERO, img.get_size()))

static func _row(px: PackedInt32Array, at: int, step: int, ink: int) -> int:
	return (int(px[at] == ink) << 4) | (int(px[at + step] == ink) << 3) | (int(px[at + 2 * step] == ink) << 2) | (int(px[at + 3 * step] == ink) << 1) | int(px[at + 4 * step] == ink)

## The writing a picture shows in its part `uv`.
static func _shown(tex: Texture2D, uv: Vector4) -> String:
	if not tex is ImageTexture:
		# A picture from a file: no letters are read from it, but a sign is a sign by its name.
		var file := tex.resource_path.get_file()
		return file.get_basename().to_upper() if file.begins_with("sign_") else ""
	if not _read.has(tex):
		var img := tex.get_image()
		_read[tex] = {"letters": _letters(img) if img != null else []}
	var known: Dictionary = _read[tex]
	if (known.letters as Array).is_empty():
		return ""
	if not known.has(uv):
		var size := Vector2(tex.get_size())
		known[uv] = _text_in(known.letters, Rect2(Vector2(uv.x, uv.y) * size, Vector2(uv.z - uv.x, uv.w - uv.y) * size).grow(0.6))
	return known[uv]

static func _textures(m: Material) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null:
		out.append((m as BaseMaterial3D).albedo_texture)
	elif m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		for u: Dictionary in (m as ShaderMaterial).shader.get_shader_uniform_list():
			var v: Variant = (m as ShaderMaterial).get_shader_parameter(u.name)
			if v is Texture2D:
				out.append(v)
	return out

## Every piece of writing under `root`: {text (its lines, one space between), where (the node's name)}.
static func pieces(root: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_walk(root, out)
	return out

static func _walk(n: Node, out: Array[Dictionary]) -> void:
	if n is Label3D:
		out.append({"text": " ".join((n as Label3D).text.replace("\n", " ").split(" ", false)), "where": String(n.name)})
	elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		_mesh(n as MeshInstance3D, out)
	if n.has_meta(&"playroom_dress"):
		for t: String in _box_letters(n.get_meta(&"playroom_dress")):
			out.append({"text": t, "where": "letters of boxes"})
	# What a view keeps of the letters it builds of boxes: their texts, or a record of each.
	var list: Variant = n.get(&"words")
	if list is PackedStringArray:
		for t in list as PackedStringArray:
			out.append({"text": t, "where": "stencil"})
	elif list is Array:
		for w: Variant in list as Array:
			if w is Dictionary and (w as Dictionary).has("text"):
				out.append({"text": str(w.text), "where": "letters of boxes"})
	for c in n.get_children():
		_walk(c, out)

## The words of the Playroom dressing's single letters: a record a letter, each with its whole word.
static func _box_letters(records: Array) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	for r: Dictionary in records:
		if str(r.get("kind", "")) != "letter":
			continue
		var key := "%s %s %s" % [r.level, r.face, r.n]
		if not seen.has(key):
			seen[key] = true
			out.append(str(r.text))
	return out

static func _mesh(mi: MeshInstance3D, out: Array[Dictionary]) -> void:
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		if mat == null:
			continue
		for tex in _textures(mat):
			var arr := mi.mesh.surface_get_arrays(s)
			var uv: Variant = arr[Mesh.ARRAY_TEX_UV]
			if uv == null or (uv as PackedVector2Array).is_empty():
				continue
			var uvs: PackedVector2Array = uv
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var n := idx.size() if not idx.is_empty() else uvs.size()
			var parts := {}            # the part of the picture shown -> triangles
			for k in range(0, n - 2, 3):
				var a := uvs[idx[k] if not idx.is_empty() else k]
				var b := uvs[idx[k + 1] if not idx.is_empty() else k + 1]
				var c := uvs[idx[k + 2] if not idx.is_empty() else k + 2]
				var lo := a.min(b).min(c)
				var hi := a.max(b).max(c)
				if hi.x - lo.x > 0.001 and hi.y - lo.y > 0.001:
					var key := Vector4(lo.x, lo.y, hi.x, hi.y).snappedf(0.0005)
					parts[key] = int(parts.get(key, 0)) + 1
			for key: Vector4 in parts:
				var text := _shown(tex, key)
				if text != "":
					for i in ceili(int(parts[key]) / 2.0):
						out.append({"text": text, "where": String(mi.name)})

## The words of a text: what has a letter in it (numbers alone are numbers, not words).
static func words_of(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for w in text.to_upper().split(" ", false):
		for ch in w:
			if ch >= "A" and ch <= "Z":
				out.append(w)
				break
	return out

## How many draws the floor asks for: a surface of a mesh, a batch, a label.
static func draws(n: Node) -> int:
	var k := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		k = (n as MeshInstance3D).mesh.get_surface_count()
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null and (n as MultiMeshInstance3D).multimesh.mesh != null:
		k = (n as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
	elif n is Label3D or n is GPUParticles3D or n is CPUParticles3D:
		k = 1
	for c in n.get_children():
		k += draws(c)
	return k
