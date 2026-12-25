# DR4: the Playroom's ceilings dressed (looks only; client/playroom_view.gd calls build() after LA6's dressing).
# The walls are dressed (client/playroom_dress.gd) and the floor carries the floor's tells (squeaker tiles, the glowing
# mat lines, the hides' fronts), so the floor is left alone; the ceiling was the one blank surface.
#  - Speakers (_speakers): the floor's tune comes from ceiling speakers. A round pale grey speaker with a darker grille, along
#    the walkways at every fourth cell (off the strip light's line) and over the rooms. Far from the lift a share of
#    them have lost their grille and show a dark hole: the place running down, never a light.
#  - Fittings (_fittings): every strip light gets a shallow pale grey batten tray fixed to the ceiling above it, with grey
#    end caps. The tray lies wholly above the strip's lower face (FIT_DEPTH < the strip's top), so the glowing strip
#    shows exactly as before from every side.
#  - Air grilles (_grilles): a grey slatted square in the ceiling of every room at least 3 by 3 cells.
#
# Nothing here is a rule and nothing can be walked into, climbed, hidden behind or seen through: every piece lies
# within DROP_MAX of a flat ceiling (2.6 m and more over the floor is above every point of a figure the rules look at).
# No collision, no light, no glow, no shadow: the pieces are drawn in LA6's material (the view's lit shader, an atlas of
# solid colours, bleached by the walk from the lift in the vertex colour's red), so they go black with the strip lights
# in the count's dark and never outshine the stars, the mat lines, the EXIT signs or the Minder's mask. No text.
# Kept off the ceiling's glow-in-the-dark stars, the strips and their fittings, and every hanging piece of LA6 (the
# clouds, stars, roof bars and bunting). Placed from the plan and the floor's seed only (cells in index order, rooms in
# the plan's order, nothing sorted), so every screen draws the same.
#
# Kept clear of the floor's dangers (keep_clear(), called by client/dangers/dangers_view.gd when a record first shows):
# the speakers and grilles are drawn again without any within a danger's zone; for the waking toys that zone is
# TOY_KEEP m round the toy (on its own storey and the one under it), so no speaker hangs near a toy whose song a player
# could then think came from the ceiling. The fittings belong to the strips and stay.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const AnnexView = preload("res://client/annex_view.gd")
const PlayroomDress = preload("res://client/playroom_dress.gd")
const WearPlayroom = preload("res://client/wear_playroom.gd")
const ClinicFlush = preload("res://client/clinic_floor_dress.gd")

## Off for the tests that compare the Playroom with and without this dressing.
static var enabled := true
## Tests only: one deliberate break by name, to prove the checks.
static var test_break := ""

const S := 2.0
const LH := 3.2
## No piece hangs lower than this under its ceiling.
const DROP_MAX := 0.04
## The strip lights (client/playroom_view.gd _strip_lights): 1.7 by 0.04 by 0.16 m, their middle 0.03 under the
## view's ceiling line (_ceiling_y, itself 0.02 under the drawn ceiling).
const STRIP := Vector3(1.7, 0.04, 0.16)
const STRIP_MID := 0.05
## The fitting: a tray FIT_LEN by FIT_W from the ceiling down to FIT_DEPTH, its two ends capped CAP long in grey.
const FIT_LEN := 1.84
const FIT_W := 0.26
const FIT_DEPTH := 0.028
const CAP := 0.06
## Speakers: the rim's radius, the grille's, the holes' half size; along the walkways one in every SPEAKER_EVERY cells
## (by x + y), SPEAKER_OFF m off the cell's middle across the strip.
const SPEAKER_R := 0.25
const GRILLE_R := 0.2
const HOLE := 0.014
const SPEAKER_EVERY := 4
const SPEAKER_OFF := 0.5
## Far from the lift (Level.corruption past FAR) this share of the speakers has lost its grille.
const FAR := 0.72
const BARE_SHARE := 0.4
## Air grilles: GRILLE m square, SLATS slats.
const VENT := 0.6
const SLATS := 5
## Clearances (m, in plan): off a star's middle, off a strip's fitting, between pieces, round LA6's hanging pieces.
const STAR_CLEAR := 0.3
const FIT_CLEAR := 0.06
const PIECE_CLEAR := 0.3
const HANG_CLEAR := 0.1
## LA6's records counted as hanging (their tops near the ceiling).
const HANGING: Array[String] = ["hang", "bar", "bunting"]
## Round a waking toy, the zone the speakers and grilles keep out of (its notice reach).
const TOY_KEEP := 4.5
## Meshes: one per GROUP cells square per storey (few enough lamps meet each, tests/test_light_pairs.gd).
const GROUP := 12

var v: Node3D
var lv: Level
var records: Array[Dictionary] = []
## Per storey: Rect2 zones nothing discrete goes in (the dangers').
var _keep: Array = [[], []]
var _sts := {}

## Dresses the view's ceilings. `zones`: per storey, the danger zones to keep clear (keep_clear()).
static func build(view: Node3D, zones: Array = [[], []]) -> Array[Dictionary]:
	if not enabled or view == null:
		return []
	var lvl: Level = view.get("lv")
	if lvl == null or str(lvl.plan.get("place", "")) != "playroom" or view.get("mat_dress") == null:
		return []
	var k := new()
	k.v = view
	k.lv = lvl
	for l in 2:
		(k._keep[l] as Array).append_array(zones[l] if l < zones.size() and test_break != "zones" else [])
	k._index()
	if Pace.due(): await Pace.next()
	k._fittings()
	if Pace.due(): await Pace.next()
	k._speakers()
	if Pace.due(): await Pace.next()
	k._grilles()
	if Pace.due(): await Pace.next()
	k._commit()
	lvl.set_meta(&"playroom_dr4", k.records)
	return k.records

## The zones round the floor's dangers, per storey: TOY_KEEP round a waking toy, the Clinic dressing's own for any
## other kind; a record on the upper storey keeps the lower one's ceiling clear too.
static func danger_zones(block: Variant) -> Array:
	var out: Array = [[], []]
	if not block is Dictionary:
		return out
	for r: Variant in (block as Dictionary).get("r", []):
		if not r is Dictionary:
			continue
		var half := TOY_KEEP if str(r.get("kind", "")) == "waking_toys" else ClinicFlush.KEEP_OTHER
		var x := float(r.get("x", 0.0))
		var z := float(r.get("z", 0.0))
		var box := Rect2(x - half, z - half, half * 2.0, half * 2.0)
		var level := clampi(int(r.get("level", 0)), 0, 1)
		(out[level] as Array).append(box)
		if level == 1:
			(out[0] as Array).append(box)
	return out

## Keeps the speakers and grilles off the floor's dangers: called with the "dangers" block whenever a record first shows
## (client/dangers/dangers_view.gd). Draws the dressing again with danger_zones(block) kept clear; nothing when those
## zones are the ones already kept clear, or the level has no such dressing.
static func keep_clear(level: Variant, block: Variant) -> void:
	WearPlayroom.keep_clear(level, block)
	if not level is Level or not (level as Level).has_meta(&"playroom_dr4"):
		return
	var lvl := level as Level
	var zones := danger_zones(block)
	var sig := str(zones)
	if str(lvl.get_meta(&"playroom_dr4_zones", str([[], []]))) == sig:
		return
	for c in lvl.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_pdr4"):
			lvl.remove_child(c)
			c.free()
	await build(lvl.get_meta(&"playroom", null) as Node3D, zones)
	Level.LAMP_CUT.fit(lvl, "_pdr4")
	lvl.set_meta(&"playroom_dr4_zones", sig)

# --- where things may go --------------------------------------------------------------------------------------------

## The drawn ceiling's height over cell (x, y) of `level` when it is the storey's own flat ceiling; -1 where the cell
## opens to the storey above (the ball pits' atriums, the stairs) or is not a walkable cell of this storey.
func ceiling(level: int, x: int, y: int) -> float:
	var k := lv.kind(level, x, y)
	if k != "corridor" and k != "room":
		return -1.0
	if level == 0 and (lv.kind(1, x, y) == "atriumOpen" or lv.kind(1, x, y) == "stair"):
		return -1.0
	if level == lv.landing.x and Vector2i(x, y) == Vector2i(lv.landing.y, lv.landing.z):
		return -1.0
	return level * LH + LH - 0.001

## Whether a footprint (Rect2 in plan, metres) on `level` is clear of the stars, the strips' fittings, LA6's hanging
## pieces, the pieces already placed and the danger zones, and lies under one flat ceiling all over.
func clear(level: int, foot: Rect2, top: float) -> bool:
	for c: Vector2 in [foot.position, Vector2(foot.end.x, foot.position.y), foot.end, Vector2(foot.position.x, foot.end.y)]:
		if not is_equal_approx(ceiling(level, floori(c.x / S), floori(c.y / S)), top):
			return false
	for z: Rect2 in _keep[level]:
		if z.intersects(foot):
			return false
	for gz in range(floori(foot.position.y / S), floori(foot.end.y / S) + 1):
		for gx in range(floori(foot.position.x / S), floori(foot.end.x / S) + 1):
			for b: Rect2 in _grid.get(Vector3i(level, gx, gz), []):
				if b.intersects(foot):
					return false
	return true

## What the pieces keep off, each grown by its clearance and filed under every cell it touches.
var _grid := {}

func _block(level: int, r: Rect2) -> void:
	for gz in range(floori(r.position.y / S), floori(r.end.y / S) + 1):
		for gx in range(floori(r.position.x / S), floori(r.end.x / S) + 1):
			var g := Vector3i(level, gx, gz)
			if not _grid.has(g):
				_grid[g] = []
			(_grid[g] as Array).append(r)

func _index() -> void:
	if test_break != "stars":
		for st: Vector3 in v.get("stars"):
			_block(0 if st.y < LH + 0.1 else 1, Rect2(st.x, st.z, 0, 0).grow(STAR_CLEAR))
	for sp: Array in v.get("strip_spots"):
		_block(int(sp[0]), fit_rect(sp).grow(FIT_CLEAR))
	for r: Dictionary in lv.get_meta(&"playroom_dress", []):
		if not HANGING.has(str(r.kind)):
			continue
		var b: AABB = r.aabb
		_block(int(r.level), Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(HANG_CLEAR))

func _place(level: int, foot: Rect2) -> void:
	_block(level, foot.grow(PIECE_CLEAR))

## A strip's fitting in plan (Rect2).
static func fit_rect(sp: Array) -> Rect2:
	var p: Vector3 = sp[1]
	var half := Vector2(FIT_LEN, FIT_W) * 0.5 if bool(sp[2]) else Vector2(FIT_W, FIT_LEN) * 0.5
	return Rect2(Vector2(p.x, p.z) - half, half * 2.0)

func _corr(level: int, at: Vector3) -> float:
	return lv.corruption(level, floori(at.x / S), floori(at.z / S))

func _h01(text: String) -> float:
	return float(absi(hash(str(lv.plan.seed) + ":dr4:" + text + ("" if test_break != "seed" else str(Time.get_ticks_usec())))) % 10007) / 10007.0

func _record(kind: String, level: int, at: Vector3, box: AABB, extra := {}) -> void:
	var r := {"kind": kind, "level": level, "at": at, "aabb": box, "cell": Vector2i(floori(at.x / S), floori(at.z / S))}
	r.merge(extra, true)
	records.append(r)

# --- the fittings ---------------------------------------------------------------------------------------------------

## Over every strip the view drew: a tray from the ceiling down to FIT_DEPTH, its sides and its underside, the ends in
## grey. Its underside lies above the strip's top, so nothing of the glowing strip is covered.
func _fittings() -> void:
	var pale := PlayroomDress.solid(11)
	var grey := PlayroomDress.solid(5)
	for sp: Array in v.get("strip_spots"):
		var level := int(sp[0])
		var p: Vector3 = sp[1]
		var along_x: bool = sp[2]
		var top := p.y + STRIP_MID - 0.001
		var depth := FIT_DEPTH if test_break != "deep" else 0.09
		var bottom := top - depth
		var corr := _corr(level, p)
		var col := Color(corr, 0, 0, 1)
		var ax := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		var cr := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		var st := _st(level, p)
		var hl := FIT_LEN * 0.5
		var hw := FIT_W * 0.5
		var c := Vector3(p.x, bottom, p.z)
		var t := Vector3(p.x, top, p.z)
		# Underside: the pale middle, then the grey caps a hair lower at each end.
		AnnexView.quad(st, c - ax * (hl - CAP) - cr * hw, c + ax * (hl - CAP) - cr * hw, c + ax * (hl - CAP) + cr * hw, c - ax * (hl - CAP) + cr * hw, pale, pale, pale, pale, Vector3.DOWN, col)
		for s: float in [-1.0, 1.0]:
			var e := c - Vector3(0, 0.001, 0) + ax * s * (hl - CAP * 0.5)
			AnnexView.quad(st, e - ax * CAP * 0.5 - cr * hw, e + ax * CAP * 0.5 - cr * hw, e + ax * CAP * 0.5 + cr * hw, e - ax * CAP * 0.5 + cr * hw, grey, grey, grey, grey, Vector3.DOWN, col)
			# The long sides (the ends are too short to see).
			var sd := cr * s * hw
			AnnexView.quad(st, c + sd - ax * hl, c + sd + ax * hl, t + sd + ax * hl, t + sd - ax * hl, pale, pale, pale, pale, cr * s, col)
		var half := ax * hl + cr * hw
		var lo := Vector3(p.x - absf(half.x), bottom, p.z - absf(half.z))
		_record("fitting", level, Vector3(p.x, bottom, p.z), AABB(lo, Vector3(absf(half.x) * 2.0, depth, absf(half.z) * 2.0)), {"strip": sp, "top": top})

# --- the speakers ---------------------------------------------------------------------------------------------------

## Along the walkways, in every cell whose x + y is a multiple of SPEAKER_EVERY: one SPEAKER_OFF m to one side of the
## strip (the other side when that one is not clear). Over the rooms: one at the middle, two in a room of 30 cells or
## more (at a third and two thirds across), each at the first clear spot of a few round its point.
func _speakers() -> void:
	var by_cell := {}
	for sp: Array in v.get("strip_spots"):
		var p: Vector3 = sp[1]
		by_cell[Vector3i(int(sp[0]), floori(p.x / S), floori(p.z / S))] = bool(sp[2])
	var W: int = lv.W
	var H: int = lv.H
	for level in 2:
		for y in H:
			for x in W:
				if lv.kind(level, x, y) != "corridor" or (x + y) % SPEAKER_EVERY != 0:
					continue
				var top := ceiling(level, x, y)
				if top < 0.0:
					continue
				var along_x: bool = by_cell.get(Vector3i(level, x, y), true)
				var c := lv.cell_center(level, x, y)
				var across := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
				for s: float in [1.0, -1.0]:
					if _speaker(level, c + across * SPEAKER_OFF * s, top, "c%d_%d_%d" % [level, x, y]):
						break
	var offs: Array[Vector2] = [Vector2.ZERO, Vector2(0.6, 0), Vector2(-0.6, 0), Vector2(0, 0.6), Vector2(0, -0.6), Vector2(0.6, 0.6), Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(-0.6, 0.6)]
	for r: Dictionary in lv.plan.rooms:
		var level := int(r.level)
		var rw := int(r.w)
		var rh := int(r.h)
		if rw * rh < 4:
			continue
		var o := Vector2(int(r.x), int(r.y)) * S
		var size := Vector2(rw, rh) * S
		var points: Array[Vector2] = []
		if rw * rh < 30:
			points.append(o + size * 0.5)
		else:
			points.append(o + size / 3.0)
			points.append(o + size * 2.0 / 3.0)
		for i in points.size():
			for d: Vector2 in offs:
				var at := points[i] + d
				var top := ceiling(level, floori(at.x / S), floori(at.y / S))
				if top >= 0.0 and _speaker(level, Vector3(at.x, level * LH, at.y), top, "r%d_%d" % [int(r.id), i]):
					break

## One speaker at `at` (its plan point) under the ceiling at `top`, if clear. Returns whether it was drawn.
func _speaker(level: int, at: Vector3, top: float, key: String) -> bool:
	var foot := Rect2(at.x - SPEAKER_R, at.z - SPEAKER_R, SPEAKER_R * 2.0, SPEAKER_R * 2.0)
	if not clear(level, foot, top):
		return false
	_place(level, foot)
	var corr := _corr(level, at)
	var col := Color(corr, 0, 0, 1)
	var bare := corr > FAR and _h01("bare:" + key) < BARE_SHARE
	var st := _st(level, at)
	var p := Vector3(at.x, top if test_break != "low" else top - 0.4, at.z)
	_disc(st, p - Vector3(0, 0.006, 0), SPEAKER_R, 12, PlayroomDress.solid(11), col)
	if bare:
		_disc(st, p - Vector3(0, 0.008, 0), GRILLE_R, 12, PlayroomDress.solid(6), col)
	else:
		# The grille a clear step darker than the rim (cord grey against light grey), so it reads at eye height.
		_disc(st, p - Vector3(0, 0.008, 0), GRILLE_R, 12, PlayroomDress.solid(5), col)
		var ink := PlayroomDress.solid(6)
		var holes: Array[Vector2] = [Vector2.ZERO]
		for i in 6:
			holes.append(Vector2.from_angle(TAU * i / 6.0) * 0.07)
		for i in 8:
			holes.append(Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 0.14)
		for hv: Vector2 in holes:
			var hc := p + Vector3(hv.x, -0.0095, hv.y)
			AnnexView.quad(st, hc + Vector3(-HOLE, 0, -HOLE), hc + Vector3(HOLE, 0, -HOLE), hc + Vector3(HOLE, 0, HOLE), hc + Vector3(-HOLE, 0, HOLE), ink, ink, ink, ink, Vector3.DOWN, col)
	_record("speaker", level, p, AABB(Vector3(at.x - SPEAKER_R, top - 0.0095, at.z - SPEAKER_R), Vector3(SPEAKER_R * 2.0, 0.0095, SPEAKER_R * 2.0)), {"bare": bare, "corr": corr, "top": top})
	return true

# --- the air grilles ------------------------------------------------------------------------------------------------

## In every room at least 3 by 3 cells: one grille at the first clear spot of a quarter of the way in from each corner.
func _grilles() -> void:
	for r: Dictionary in lv.plan.rooms:
		var level := int(r.level)
		if int(r.w) < 3 or int(r.h) < 3:
			continue
		var o := Vector2(int(r.x), int(r.y)) * S
		var size := Vector2(int(r.w), int(r.h)) * S
		for f: Vector2 in [Vector2(0.25, 0.25), Vector2(0.75, 0.75), Vector2(0.75, 0.25), Vector2(0.25, 0.75)]:
			var at := o + size * f
			var top := ceiling(level, floori(at.x / S), floori(at.y / S))
			if top < 0.0:
				continue
			var foot := Rect2(at - Vector2(VENT, VENT) * 0.5, Vector2(VENT, VENT))
			if not clear(level, foot, top):
				continue
			_place(level, foot)
			_vent(level, Vector3(at.x, top, at.y))
			break

func _vent(level: int, p: Vector3) -> void:
	var corr := _corr(level, p)
	var col := Color(corr, 0, 0, 1)
	var st := _st(level, p)
	var grey := PlayroomDress.solid(5)
	var ink := PlayroomDress.solid(6)
	var h := VENT * 0.5
	var c := p - Vector3(0, 0.005, 0)
	AnnexView.quad(st, c + Vector3(-h, 0, -h), c + Vector3(h, 0, -h), c + Vector3(h, 0, h), c + Vector3(-h, 0, h), grey, grey, grey, grey, Vector3.DOWN, col)
	var inner := h - 0.05
	var d := p - Vector3(0, 0.007, 0)
	AnnexView.quad(st, d + Vector3(-inner, 0, -inner), d + Vector3(inner, 0, -inner), d + Vector3(inner, 0, inner), d + Vector3(-inner, 0, inner), ink, ink, ink, ink, Vector3.DOWN, col)
	var e := p - Vector3(0, 0.009, 0)
	var pitch := inner * 2.0 / SLATS
	for i in SLATS:
		var z := -inner + pitch * (i + 0.5)
		AnnexView.quad(st, e + Vector3(-inner, 0, z - pitch * 0.25), e + Vector3(inner, 0, z - pitch * 0.25), e + Vector3(inner, 0, z + pitch * 0.25), e + Vector3(-inner, 0, z + pitch * 0.25), grey, grey, grey, grey, Vector3.DOWN, col)
	_record("grille", level, p, AABB(Vector3(p.x - h, p.y - 0.009, p.z - h), Vector3(VENT, 0.009, VENT)), {"top": p.y})

# --- geometry -------------------------------------------------------------------------------------------------------

## A flat disc of `n` segments round `at`, facing down, one solid colour of the atlas.
static func _disc(st: SurfaceTool, at: Vector3, r: float, n: int, uv: Vector2, col: Color) -> void:
	for i in n:
		var a0 := TAU * float(i) / n
		var a1 := TAU * float(i + 1) / n
		var p0 := at + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := at + Vector3(cos(a1), 0, sin(a1)) * r
		# Wound to face down.
		for q: Vector3 in [at, p1, p0]:
			st.set_normal(Vector3.DOWN)
			st.set_color(col)
			st.set_uv(uv)
			st.add_vertex(q)

func _st(level: int, at: Vector3) -> SurfaceTool:
	var key := "%d_%d_%d_pdr4" % [level, floori(at.x / (S * GROUP)), floori(at.z / (S * GROUP))]
	if not _sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[key] = st
	return _sts[key]

func _commit() -> void:
	var mat: ShaderMaterial = v.get("mat_dress")
	if test_break == "mat":
		mat = mat.duplicate()
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key.begins_with("0_"):
			mi.layers = Level.LOWER_LAYER
		lv.add_child(mi)
	_sts.clear()
