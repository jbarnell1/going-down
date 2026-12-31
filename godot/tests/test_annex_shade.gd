# AV13: the depth inside the Annex's sameness (client/annex_shade.gd, drawn by client/annex_shade.gdshader), over several
# generated floors, as the game builds them:
#   1. the same seed gives the same pictures, dot for dot;
#   2. two cells of the same make are shaded the same: what a cell's dot says follows from the walls, doors and floors of
#      the nine cells round it alone, read from any side and in a mirror; so does a piece's stamp;
#   3. the lift is nowhere in it: with the landing somewhere else the dots are the same; and no hall's carpet shows what
#      stands in a room behind its wall;
#   4. the shade never steps at a cell's border (a step there is what a trapdoor's tile looks like), the trapdoor's tile
#      keeps its contrast, the crew's marks and the notes are read against no less than before;
#   5. every state of the two desks and of the form differs from every other by more than its colour, and the desk's light
#      follows its own state;
#   6. the pane over a desk is the same glass, the same way up and as bright, on both faces of its wall in every state, and
#      the lamp's own light stays on the desk's side;
#   7. nothing is added to the floor's nodes, meshes, materials and lamps.
# The shader draws on the graphics card and these tests have none: `light_at` below works the carpet out as the shader
# does, from the same dots and the same numbers.
extends RefCounted

const T = preload("res://tests/t.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const Shade = preload("res://client/annex_shade.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const TrapdoorView = preload("res://client/dangers/trapdoor_view.gd")
const View = preload("res://client/dangers/signatures_view.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Sig = preload("res://tests/test_signatures_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const Prop = preload("res://tests/prop_signatures.gd")
const Dangers = preload("res://sim/dangers.gd")
const Marks = preload("res://client/marks_view.gd")

const SEEDS: Array[String] = ["av13-a", "av13-b", "av13-c", "alpha", "beta", "gamma"]
const QUICK_SEEDS: Array[String] = ["av13-a", "beta"]
const S := 2.0
## Set after measuring (see each use).
const STEP_MOST := 0.02
const CELL_LEAST := 0.94
const CELL_MOST := 1.10
const SPOT_MOST := 1.30
const MARK_LEAST := 0.88
const MARK_MOST := 1.20

static func _built(sd: String, depth := 3) -> Level:
	var fp: Floor.FloorPlan = AnnexPlan.generate_annex(sd, depth)
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _shade(lv: Level) -> Shade:
	return (lv.get_meta(&"annex") as RefCounted).get("shade") as Shade

static func _seeds(t: T) -> Array[String]:
	return QUICK_SEEDS if t.quick else SEEDS

static func _dot(lv: Level, level: int, x: int, y: int) -> Color:
	return _shade(lv).cells.get_pixel(level * lv.W + x, y)

# --- a cell's make, read here and not by the builder ----------------------------------------------------------------

## The eight ways to lay a cell on itself: quarter turns k & 3, mirrored first when k & 4.
static func _lay(p: Vector2i, k: int) -> Vector2i:
	var q := Vector2i(-p.x, p.y) if k & 4 else p
	for i in k & 3:
		q = Vector2i(-q.y, q.x)
	return q

static func _side(k: int, i: int) -> int:
	return Shade.DIRS.find(_lay(Shade.DIRS[i], k))

const CORNERS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]

## The nine cells round (x, y) as they lie under `k`: what each is and its four sides. A landing is a hall like any other.
static func _make_under(lv: Level, level: int, x: int, y: int, k: int) -> String:
	var rows := {}
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := Vector2i(x + dx, y + dy)
			var what := lv.kind(level, c.x, c.y)
			if what == "landing":
				what = "corridor"
			var sides := ["", "", "", ""]
			if c.x >= 0 and c.y >= 0 and c.x < lv.W and c.y < lv.H:
				for i in 4:
					sides[_side(k, i)] = Shade.edge(lv, level, c.x, c.y, i)
			rows[_lay(Vector2i(dx, dy), k)] = [what, "none" if level == 1 else lv.kind(1, c.x, c.y), sides]
	var out := []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append(rows[Vector2i(dx, dy)])
	return str(out)

## A dot as it reads under `k`.
static func _dot_under(c: Color, k: int) -> Vector3i:
	var sides := 0
	var ways := 0
	var corners := 0
	for i in 4:
		sides |= ((c.r8 >> (2 * i)) & 3) << (2 * _side(k, i))
		ways |= ((c.g8 >> (4 + i)) & 1) << _side(k, i)
		corners |= ((c.g8 >> i) & 1) << CORNERS.find(_lay(CORNERS[i], k))
	var stairs := 0
	for i in 4:
		stairs |= (1 if c.b8 & (Shade.TO_STAIRS << i) else 0) << _side(k, i)
	return Vector3i(sides, corners | ways << 4, (c.b8 & 7) | stairs << 3)

func test_cells_of_one_make_are_shaded_alike(t: T) -> void:
	var seen := {}
	var cells := 0
	var bad := 0
	for sd in _seeds(t):
		var lv := _built(sd)
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					if not Shade.hall(lv.kind(level, x, y)) and (x + y) % 3 > 0:
						continue
					cells += 1
					var best := ""
					var at := Vector3i.ZERO
					for k in 8:
						var m := _make_under(lv, level, x, y, k)
						var d := _dot_under(_dot(lv, level, x, y), k)
						# A cell that is its own mirror image must have a dot that is one too.
						if best == "" or m < best:
							best = m
							at = d
						elif m == best and d != at:
							bad += 1
					if seen.has(best) and seen[best] != at:
						bad += 1
					seen[best] = at
		lv.free()
	t.check(cells > 500 and seen.size() < cells / 2, "%d cells looked at, of %d makes" % [cells, seen.size()])
	t.eq(bad, 0, "no two cells of one make differ")

func test_a_piece_is_shaded_the_same_everywhere(t: T) -> void:
	for size: Vector2i in [Vector2i(46, 66), Vector2i(160, 80), Vector2i(52, 52), Vector2i(180, 46)]:
		for at: Vector2i in [Vector2i(0, 0), Vector2i(3, 7), Vector2i(9, 2)]:
			var turned := Vector2i(posmod(-(at.x + size.x), 10), at.y)
			var a: Array = Shade.stamp(size, at, Shade.REACH_TALL)
			var b: Array = Shade.stamp(size, turned, Shade.REACH_TALL)
			var worst := 0.0
			for y in (a[0] as Image).get_height():
				for x in (a[0] as Image).get_width():
					# As far on the other side of its middle (cm).
					var off := (x - int(a[1]) + 0.5) * 10.0 - (at.x + size.x * 0.5)
					var u := roundi((turned.x + size.x * 0.5 - off) / 10.0 - 0.5) + int(b[1])
					var other := (b[0] as Image).get_pixel(u, y).a if u >= 0 and u < (b[0] as Image).get_width() else 0.0
					worst = maxf(worst, absf((a[0] as Image).get_pixel(x, y).a - other))
			t.check(worst < 0.004, "%s at %s: its mirror image is shaded as its mirror image (%.4f)" % [size, at, worst])

func test_the_tread_repeats(t: T) -> void:
	# One picture for every cell: read from any side and in a mirror it is itself, so it says no direction either.
	var img := Shade.tread_tex().get_image()
	var bad := 0
	var n := Shade.TREAD
	for y in n:
		for x in n:
			for p: Vector2i in [Vector2i(n - 1 - x, y), Vector2i(x, n - 1 - y), Vector2i(y, x), Vector2i(n - 1 - y, x)]:
				bad += 1 if img.get_pixel(x, y) != img.get_pixelv(p) else 0
	t.eq(bad, 0, "the tread is the same from all four sides and in a mirror")
	var src := FileAccess.get_file_as_string("res://client/annex_shade.gdshader")
	t.check(src.contains("texture(shade_tread, at * 0.5)") and src.count("texture(shade_tread") == 1, "and it is laid by the place in the cell, never by the place on the floor")

func test_the_same_seed_the_same_pictures(t: T) -> void:
	var a := _built("av13-a")
	var b := _built("av13-a")
	t.check(_shade(a).cells.get_data() == _shade(b).cells.get_data(), "the cells")
	t.check(_shade(a).things.get_data() == _shade(b).things.get_data(), "the furniture")
	t.check(_shade(a).things.get_data().count(255) < _shade(a).things.get_data().size(), "and there is furniture in it")
	a.free()
	b.free()

# --- no way to be found by it ---------------------------------------------------------------------------------------

func test_the_lift_is_nowhere_in_it(t: T) -> void:
	for sd in _seeds(t):
		var lv := _built(sd)
		var was := _shade(lv).cells.get_data()
		var here := lv.landing
		lv.landing = Vector3i(here.x, 1, 1)
		lv.cells[here.x][here.z * lv.W + here.y] = "corridor"
		var k := Shade.new()
		k._size = Vector2i(lv.W, lv.H)
		k._read_cells(lv)
		t.check(k.cells.get_data() == was, "%s: the landing's own cells are a hall's" % sd)
		lv.free()

func test_a_hall_shows_nothing_of_the_rooms(t: T) -> void:
	for sd in _seeds(t):
		var lv := _built(sd)
		var halls := 0
		var touched := 0
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					if not Shade.hall(lv.kind(level, x, y)):
						continue
					var shut := true
					for i in 4:
						shut = shut and (Shade.edge(lv, level, x, y, i) in ["wall", "door"] or Shade.hall(lv.kind(level, x + Shade.DIRS[i].x, y + Shade.DIRS[i].y)))
					var stands := false
					for pc: Furniture.Piece in lv.pieces:
						stands = stands or (pc.level == level and Shade.hall(lv.kind(level, floori(pc.x / 200.0), floori(pc.y / 200.0))) and pc.foot.grow(62).intersects(Rect2i(x * 200, y * 200, 200, 200)))
					if not shut or stands:
						continue
					halls += 1
					for v in 2:
						var part := _shade(lv).things.get_region(Rect2i((level * lv.W + x) * Shade.GRAIN, (v * lv.H + y) * Shade.GRAIN, Shade.GRAIN, Shade.GRAIN))
						if part.get_data().count(255) != Shade.GRAIN * Shade.GRAIN:
							touched += 1
		t.check(halls > 40, "%s: %d halls with nothing standing in or by them" % [sd, halls])
		t.eq(touched, 0, "%s: the carpet of none shows a room's furniture" % sd)
		lv.free()

# --- what must stay readable ----------------------------------------------------------------------------------------

static func _near(d: float, by: Vector2) -> float:
	var k := clampf(1.0 - d / by.y, 0.0, 1.0)
	return 1.0 - by.x * k * k

## The carpet's light at `at` (m) in a cell, from its dot, without furniture: annex_shade.gdshader's part 1.
static func light_at(c: Color, at: Vector2) -> float:
	var k := 1.0
	var shut := [false, false, false, false]
	for i in 4:
		var side := (c.r8 >> (2 * i)) & 3
		shut[i] = side != 0
		if side == 0:
			continue
		var off: float = [at.y, S - at.x, S - at.y, at.x][i]
		var along := absf((at.x if i % 2 == 0 else at.y) - 1.0)
		var d := maxf(off - 0.07, 0.0)
		if side == Shade.DOORWAY:
			d = Vector2(d, maxf(0.55 - along, 0.0)).length()
		k *= _near(d, Shade.FLOOR_WALL)
	for i in 4:
		if (c.g8 >> i) & 1 and not shut[i] and not shut[(i + 3) % 4]:
			k *= _near(maxf(at.distance_to((Vector2(CORNERS[i]) + Vector2.ONE) * 1.0) - 0.07, 0.0), Shade.FLOOR_WALL)
	var far := 9.0
	for i in 4:
		if (c.g8 >> (4 + i)) & 1:
			var d := Vector2(Shade.DIRS[i])
			far = minf(far, (at - Vector2.ONE - d * clampf((at - Vector2.ONE).dot(d), 0.0, 1.0)).length())
	if far < 8.0:
		var img := Shade.tread_tex().get_image()
		var tread := img.get_pixel(int(at.x / S * Shade.TREAD) % Shade.TREAD, int(at.y / S * Shade.TREAD) % Shade.TREAD).r - 0.5
		var w := Shade.WAY
		var on := 1.0 - smoothstep(w.y - w.z * 0.5, w.y + w.z, far + tread * 0.34)
		k *= 1.0 - w.x * on * (1.0 + tread * 0.5)
		k *= 1.0 + w.w * smoothstep(w.y, w.y + 0.3, far) * (1.0 - smoothstep(0.7, 1.0, far))
	return k * Shade.EVEN

func test_the_shade_never_steps_at_a_border(t: T) -> void:
	var worst := 0.0
	var least := 2.0
	var most := 0.0
	var spot := 0.0
	var usual := {}
	for sd in _seeds(t):
		var lv := _built(sd)
		for level in 2:
			for y in lv.H - 1:
				for x in lv.W - 1:
					var c := _dot(lv, level, x, y)
					if not c.b8 & Shade.HAS_FLOOR:
						continue
					if Shade.hall(lv.kind(level, x, y)):
						var sum := 0.0
						for j in 100:
							var l := light_at(c, Vector2(0.1 + 0.2 * (j % 10), 0.1 + 0.2 * (j / 10)))
							sum += l
							spot = maxf(spot, l)
						least = minf(least, sum * 0.01)
						most = maxf(most, sum * 0.01)
						usual[snappedf(sum * 0.01, 0.001)] = int(usual.get(snappedf(sum * 0.01, 0.001), 0)) + 1
					for i: int in [1, 2]:
						var to := _dot(lv, level, x + Shade.DIRS[i].x, y + Shade.DIRS[i].y)
						if Shade.edge(lv, level, x, y, i) != "open" or not to.b8 & Shade.HAS_FLOOR:
							continue
						for j in 19:
							var u := 0.1 + 0.1 * j
							var a := light_at(c, Vector2(S - 0.001, u) if i == 1 else Vector2(u, S - 0.001))
							var b := light_at(to, Vector2(0.001, u) if i == 1 else Vector2(u, 0.001))
							worst = maxf(worst, absf(a - b))
		lv.free()
	print("  annex shade: the largest step at a border %.4f; a hall's cell keeps %.3f to %.3f of its light, no spot over %.3f; how many keep what: %s" % [worst, least, most, spot, usual])
	t.check(worst <= STEP_MOST, "no step at a border: %.4f" % worst)
	# The tile over a trapdoor is this much darker than the carpet beside it, whatever the carpet's light: twenty times any step.
	t.check(TrapdoorView.ANNEX_TILE_DARK >= STEP_MOST * 20.0, "the trapdoor's tile is told from it")
	t.check(least >= CELL_LEAST and most <= CELL_MOST, "and a hall's cell is as light as it was: %.3f to %.3f" % [least, most])
	# The crew's marks are paler than the carpet and must stay so.
	t.check(spot <= SPOT_MOST, "no spot of it much lighter: %.3f" % spot)

static func _bright(c: Color) -> float:
	return c.srgb_to_linear().get_luminance()

func test_the_shade_runs_out_before_the_stairs(t: T) -> void:
	var flags := 0
	var bad := 0
	for sd in _seeds(t):
		var lv := _built(sd)
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					var c := _dot(lv, level, x, y)
					for i in 4:
						var said := (c.b8 & (Shade.TO_STAIRS << i)) != 0
						var there := lv.kind(level, x + Shade.DIRS[i].x, y + Shade.DIRS[i].y) == "stair"
						flags += 1 if said else 0
						var is_so := there and lv.kind(level, x, y) != "stair" and lv.kind(level, x, y) != "void" and Shade.side_of(Shade.edge(lv, level, x, y, i), level) == Shade.OPEN
						bad += 1 if said != is_so else 0
		lv.free()
	t.check(flags > 0 and bad == 0, "said of the side the stairs begin at, and of no other: %d sides, %d wrong" % [flags, bad])

func test_marks_and_the_tile_in_numbers(t: T) -> void:
	# The carpet as it is without the shade (1.0), and everywhere in every hall with it, against a mark's inks, its dark edge
	# and the trapdoor's cover: the share by which one differs from the other. How bright the carpet is on screen: its
	# picture's mean, given back by self_light and, about as much again, by the ceiling's lamps.
	var img: Image = (load("res://assets/textures/annex_carpet.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(1, 1, Image.INTERPOLATE_LANCZOS)
	var carpet := _bright(img.get_pixel(0, 0)) * 0.34 * 1.2 * 2.0
	var least := 9.0
	var most := 0.0
	var rows := {}
	for sd in _seeds(t):
		var lv := _built(sd)
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					if not Shade.hall(lv.kind(level, x, y)):
						continue
					var c := _dot(lv, level, x, y)
					if rows.has(c):
						continue
					var sum := 0.0
					var light := PackedFloat32Array()
					for j in 400:
						light.append(light_at(c, Vector2(0.05 + 0.1 * (j % 20), 0.05 + 0.1 * (j / 20))))
						sum += light[j]
					rows[c] = sum / 400.0
					# A mark is 0.76 m wide. It is told from the carpet under and round it: a square of one metre.
					for my in 11:
						for mx in 11:
							var round_it := 0.0
							for j in 100:
								round_it += light[(my + j / 10) * 20 + mx + j % 10]
							least = minf(least, round_it / 100.0)
							most = maxf(most, round_it / 100.0)
		lv.free()
	var ink := 9.0
	for i in Marks.INKS.size():
		ink = minf(ink, _bright(Marks.INKS[i]) * _bright(Color(0.82, 0.82, 0.82)))
	var edge := _bright(Marks.EDGE) * _bright(Color(0.82, 0.82, 0.82))
	var tile: Array = [9.0, 0.0]
	for c: Color in rows:
		tile = [minf(tile[0], rows[c]), maxf(tile[1], rows[c])]
	print("  annex shade: the dullest ink is %.2f times the carpet before, %.2f to %.2f after; the carpet is %.1f times the mark's edge before, %.1f to %.1f after; the trapdoor's tile stands out by %.2f to %.2f of what it did" % [
		ink / carpet, ink / (carpet * most), ink / (carpet * least), carpet / edge, carpet * least / edge, carpet * most / edge, tile[0], tile[1]])
	t.check(least >= MARK_LEAST and most <= MARK_MOST, "the carpet round a mark, wherever it lies in a hall, is within a fifth of as light as before: %.3f to %.3f" % [least, most])
	t.check(ink > carpet * most * 1.4, "the dullest ink on the lightest carpet")
	t.check(carpet * least > edge * 5.0, "and its dark edge on the darkest")
	t.check(tile[0] >= CELL_LEAST and tile[1] <= CELL_MOST, "the trapdoor's tile stands out as it did")

func test_notes_and_marks_are_read_as_before(t: T) -> void:
	# A note's paper, and a hand's width round it, hang where a wall away from a corner has all of its light.
	t.check(Shade.FOOT.y < 1.49 - 0.35 and 3.2 - Shade.TOP.y > 1.49 + 0.35, "the wall round a note is as bright as it was")
	# A mark is paler than the brightest carpet by itself, and no carpet is brighter than before by more than the shoulder.
	t.check(Shade.WAY.w <= 0.08, "the carpet beside the way is hardly lighter")

# --- the desks ------------------------------------------------------------------------------------------------------

## What of a desk is seen that is not colour: whether there is light on it, how wide the pool lies, the gauge's length and
## thickness.
static func _shape(v: View) -> Array:
	return [v.pool.visible, snappedf(v.pool.scale.x, 0.01), v.gauge != null and v.gauge.visible, snappedf(v.gauge.scale.y, 0.01) if v.gauge != null and v.gauge.visible else 0.0]

func test_every_state_of_a_desk_has_its_own_shape(t: T) -> void:

	var shapes := {}
	for state: String in ["cold", "warming", "warm"]:
		var recs: Array = Sig._recs(state)
		var b: DangersView = Sig._base(recs, 3.0)
		var v: View = b._views[1]
		shapes[state] = _shape(v)
		t.check(is_equal_approx(v.lamp_up, View.lamp_of(recs[1], 3.0)), "%s: the lamp is the state's" % state)
		b.free()
	t.check(shapes["cold"] != shapes["warming"] and shapes["warming"] != shapes["warm"] and shapes["cold"] != shapes["warm"], "three states, three shapes: %s" % shapes)
	t.check(not shapes["cold"][0] and shapes["warm"][0] and shapes["warm"][1] == 1.0 and float(shapes["warming"][1]) <= View.POOL_TO, "no pool, a small one, the whole of it")

## Everything of a desk that shows its lamp: the colours of bulb, glow, pool, gauge and glass.
static func _coloured(v: View) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in [v.bulb, v.glow, v.pool] + v.panes + ([v.gauge] if v.gauge != null else []):
		out.append((mi.material_override as StandardMaterial3D).albedo_color)
	return out

## Amber: more red than blue. Cool: the other way round.
static func _amber(c: Color) -> bool:
	return c.r > c.b * 1.3

func test_the_lamp_is_amber_only_when_the_host_says_warm(t: T) -> void:
	var recs: Array = Sig._recs("cold")
	var b: DangersView = Sig._base(recs, 100.0)
	var two: View = b._views[1]
	var one: View = b._views[0]
	var need := float((recs[1]["n"] as Array)[0])
	# What the host says frame by frame. Its word may come after this screen's own clock has run out, or before: the word counts.
	var told: Array = [["cold", 0.0, 100.0], ["warming", 100.0, 100.0], ["warming", 100.0, 100.0 + need * 0.5], ["warming", 100.0, 100.0 + need],
		["warming", 100.0, 100.4 + need], ["warm", 100.4 + need, 100.4 + need], ["warm", 100.4 + need, 130.0], ["cold", 130.0, 130.0],
		["warming", 131.0, 131.0], ["warm", 131.1, 131.1], ["warming", 131.2, 131.2], ["cold", 131.3, 131.3]]
	var wrong: Array = []
	for row: Array in told:
		recs[1]["state"] = row[0]
		recs[1]["since"] = row[1]
		b.update({"r": recs}, float(row[2]), null, 0.0)
		var is_warm: bool = row[0] == "warm"
		for c: Color in _coloured(two).slice(1):
			if _amber(c) != is_warm:
				wrong.append([row, c])
		if _amber(_coloured(two)[0]) != is_warm:
			wrong.append([row, "bulb"])
		if two.gauge.visible and (two.gauge.scale.y == 1.0) != is_warm:
			wrong.append([row, "how thick the bar is"])
		if (two.pool.visible and two.pool.scale.x == 1.0) != is_warm:
			wrong.append([row, "how wide the pool is"])
		for c: Color in _coloured(one):
			if _amber(c):
				wrong.append([row, "the first desk", c])
	t.eq(wrong, [], "amber in the very frame the host says warm, and in no other")
	# Both alike: told the same, the two desks show the same.
	for state: String in ["cold", "warming", "warm"]:
		var got: Array = []
		for v: View in [one, two]:
			var rec: Dictionary = (recs[1] as Dictionary).duplicate(true)
			rec["state"] = state
			rec["since"] = 200.0
			v.frame(rec, 203.0, 0.0)
			got.append(_coloured(v).slice(0, 4))
		t.eq(got[0], got[1], "%s: the two desks have one light" % state)
		t.check(View.lit_of(state).get_luminance() * View.burn_of(state, two.lamp_up) <= View.LIT_WARM.get_luminance() * 0.75 or state == "warm", "%s: dim until it is warm" % state)
	b.free()

func test_dry_ink_is_a_pattern(t: T) -> void:

	for row: Array in [["tray", 0.0, false, false], ["carried", 20.0, true, false], ["carried", 2.0, false, true], ["filed", 2.0, false, false]]:
		var b: DangersView = Sig._base(Sig._recs("warm", row[0], row[1], "a"), 5.0)
		for id: Variant in b._views:
			var v: View = b._views[id]
			if v.part == "form":
				t.check(v.strip.visible == row[2] and v.dried.visible == row[3], "%s, dry at %s, at 5 s: strip %s, hatched %s" % [row[0], row[1], v.strip.visible, v.dried.visible])
		b.free()

## How much of a desk's own light falls on a point of the wall's paper that faces `n`: annex_shade.gdshader's desk_lamp.
static func _thrown(m: ShaderMaterial, which: int, p: Vector3, n: Vector3) -> float:
	var lamp: Vector4 = PackedVector4Array(m.get_shader_parameter("desk_lamp"))[which]
	var out: Vector3 = PackedVector3Array(m.get_shader_parameter("desk_out"))[which]
	var to := Vector3(lamp.x, lamp.y, lamp.z) - p
	var near := clampf(1.0 - to.length() / float(m.get_shader_parameter("desk_reach")), 0.0, 1.0)
	if to.x * out.x + to.z * out.y > out.z or to.normalized().dot(n) < 0.0:
		return 0.0
	return lamp.w * near * near * (0.35 + 0.65 * to.normalized().dot(n))

func test_the_glass_from_both_sides(t: T) -> void:
	var twice := 0
	for i in (3 if t.quick else 10):
		var rig: Prop.Rig = Prop.Rig.new("av13-pane-%d" % i, ["a"] as Array[String])
		var fp: Floor.FloorPlan = rig.s.plan
		var lv := Level.new()
		lv.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
		Sig._tree().root.add_child(lv)
		var block: Dictionary = (Dangers.block(rig.s) as Dictionary).duplicate(true)
		var recs: Array = (block["r"] as Array).filter(func(r: Dictionary) -> bool: return r["kind"] == "signatures")
		var b := DangersView.new()
		lv.add_child(b)
		b.setup({"level": lv, "plan": fp})
		b.me = "a"
		var ht := float(rig.s.t)
		var looks := {}
		for state: String in ["cold", "warming", "warm"]:
			for r: Dictionary in recs:
				if str(r["state"]) in ["cold", "warming", "warm"]:
					r["state"] = state
					r["since"] = ht - 3.0
			b.update({"r": recs}, ht, null, 0.0)
			for v: View in b._views.values():
				if v.part != "one" and v.part != "two":
					continue
				var out := (v.global_transform.basis * Vector3.BACK).normalized()
				var back := v.global_position - out
				var stands := Floor.is_walkable(fp, 0 if v.global_position.y < 3.0 else 1, floori(back.x / S), floori(back.z / S))
				t.eq(v.panes.size(), 2 if stands else 1, "%s of floor %d: a pane on each face somebody can stand before" % [v.part, i])
				var front := v.panes[0]
				# Each has the colour of its own state, also on the wall, whatever the other does.
				var lit := View.LIT_WARM if v.part == "two" and state == "warm" else View.LIT_WARMING
				var paper := (lv.get_meta(&"annex") as RefCounted).get("mat_wall") as ShaderMaterial
				var tints: PackedVector3Array = paper.get_shader_parameter("desk_tint")
				var own := lit.srgb_to_linear()
				t.check(tints.size() == 2 and tints[0 if v.part == "one" else 1].is_equal_approx(Vector3(own.r, own.g, own.b)), "%s, %s: the wall takes this desk's own colour" % [v.part, state])
				if v.gauge != null:
					t.check((v.gauge.material_override as StandardMaterial3D).albedo_color.is_equal_approx(lit.lerp(Color.WHITE, View.BULB_PALE)), "%s: and so does its gauge" % state)
				var cold := (front.material_override as StandardMaterial3D).albedo_color
				looks[v.part + state] = cold.get_luminance()
				t.check(cold.is_equal_approx(View.GLASS.lerp(lit.lerp(Color.WHITE, View.GLASS_PALE) * 1.15, View.burn_of("one" if v.part == "one" else state, v.lamp_up))), "%s, %s: as bright as its lamp" % [v.part, state])
				var wall := (lv.get_meta(&"annex") as RefCounted).get("mat_wall") as ShaderMaterial
				var which := 0 if v.part == "one" else 1
				var lamp := v.global_transform * Vector3(View.BULB.x, View.BULB.y, 0.0)
				t.check((_thrown(wall, which, lamp, out) > 0.0) == (v.lamp_up > 0.0), "%s, %s: its light on the wall behind it goes with its lamp" % [v.part, state])
				t.eq(_thrown(wall, which, lamp - out * 0.14, -out), 0.0, "and none on the wall's other face")
				t.eq(_thrown(wall, which, lamp - out * 0.3, out.cross(Vector3.UP)), 0.0, "nor on a wall that runs away behind it")
				if v.panes.size() < 2:
					continue
				twice += 1
				var rear := v.panes[1]
				var a := front.material_override as StandardMaterial3D
				var c := rear.material_override as StandardMaterial3D
				t.check(rear.visible and a.albedo_color == c.albedo_color and a.albedo_texture == c.albedo_texture and a.shading_mode == c.shading_mode and a.disable_fog == c.disable_fog, "%s, %s: the same glass, as bright, on both faces" % [v.part, state])
				# Each stands a finger's breadth off its own face of the wall (0.07 either way from its middle) and looks away from it.
				var middle := v.global_position - out * 0.07
				var one := (front.global_position - middle).dot(out)
				var other := (rear.global_position - middle).dot(out)
				t.check(absf(one + other) < 0.001 and one > 0.075 and one < 0.10, "each just off its own face: %.3f and %.3f" % [one, other])
				t.check(front.global_transform.basis.z.dot(out) > 0.99 and rear.global_transform.basis.z.dot(out) < -0.99 and rear.global_transform.basis.y.y > 0.99, "each looks away from the wall, the right way up")
				t.check(Vector2(front.global_position.x - rear.global_position.x, front.global_position.z - rear.global_position.z).length() < 0.2 and absf(front.global_position.y - rear.global_position.y) < 0.001, "and they are one window")
		t.check(looks["twocold"] < looks["twowarming"] and looks["twowarming"] < looks["twowarm"] and looks["onecold"] == looks["onewarm"] and looks["onecold"] < looks["twowarm"], "dull, half lit, lit; the first desk's always the same")
		lv.free()
	t.check(twice > 0, "seen from behind %d times" % twice)

# --- what it costs --------------------------------------------------------------------------------------------------

static func _count(lv: Level) -> Array:
	var mats := {}
	var lamps := 0
	var drawn := 0
	for n in lv.find_children("*", "", true, false):
		if n is Light3D:
			lamps += 1
		elif n is GeometryInstance3D:
			drawn += 1
			mats[(n as GeometryInstance3D).material_override] = true
	return [drawn, mats.size(), lamps, lv.panels.size()]

func test_it_adds_nothing_to_draw(t: T) -> void:
	for sd in _seeds(t):
		var a := _built(sd)
		Shade.enabled = false
		var b := _built(sd)
		Shade.enabled = true
		t.eq(_count(a), _count(b), "%s: as many things drawn, materials and lamps as without it" % sd)
		t.check(_shade(b) == null and (b.get_meta(&"annex").get("mat_floor") as ShaderMaterial).get_shader_parameter("shade_part") == null, "and off it is off")
		a.free()
		b.free()
