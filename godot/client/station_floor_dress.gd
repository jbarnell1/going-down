# DR6: the Reactor's turbine hall and control gallery dressed (looks only; client/station_view.gd calls build() once the
# station is drawn). The station was already dressed (AR1 client/station_dress.gd: pipes, growths, frames, kerbs, beams,
# walk lines, signs, the rotor; LA7 client/station_rooms.gd: the side rooms). What stayed bare (.local audit DR6):
#  - the turbine hall read as a long low corridor: nothing said "a hall where turbines were lifted";
#  - the control gallery, a named room of the design, was an empty box behind the wired glass.
# Four pieces in dull paint, in one material of their own:
#  - Crane runways (_runways): a steel runway girder along the top of each long wall of the hall, carried on knee
#    brackets under the ceiling beams' ends, with an end stop at each end.
#  - The crane (_crane): the hall's maintenance crane parked at the rotor's end, hung under the two runways: two end
#    carriages, a twin girder bridge across the hall and its trolley on top. Nothing hangs from it (no hook, no rope).
#  - The switchboard (_boards, MD6): the gallery's back wall carries a run of switchboard bays from the floor up, modelled
#    in Blender (assets_src/blender/station): the generator's with its great dial and wheel (one, in the middle), the
#    lines out, the recorders whose pens drew the last night, the relays, one of them burnt (once), and one
#    bay somebody had open (once, never beside the generator's). Every needle lies dead or stuck. No lamps, no words.
#  - The control desk (_desk, MD6): sections of a narrow sloping desk on the low wall under the wired glass; at one of
#    them the telephone lies off its rest. POL6: the others are of two kinds, in an order from the seed, all in one mesh.
#
# Nothing here is a rule and nothing can be walked into, hidden behind or seen through:
#  - overhead pieces lie wholly above HIGH (over every point of a figure the rules look at, over the doors' heads and
#    the wired glass's head), on the hall's side of its walls and within RUNWAY_OUT of a wall, or in the crane's bay;
#  - wall pieces stand at most PROUD out from a wall's face (inside the station's own wall band: bodies keep 0.3 m off a
#    wall line), clear of every doorway, and the desk stays under the glass's sill, so the view through it is as it was.
# No collision, no light, no shadow, no text. One material for what is made here and one a model, all the game's lit prop
# shader with the station walls' own baked-in light (client/station_view.gd SELF_LIT, as station_surface.gdshader's self_light: the same share of its own
# colour, never more) while the mains are on and none in the cut (set_lit, from the view's _apply on the same frame as
# the walls), so the pieces read as the walls read and go dark with them; in the cut only the emergency lamps and the
# player's own near light show them, as they show the walls. Nothing pale on the floor, nothing hanging, nothing like a lamp, a
# fuse, a socket or the cassette; the cabinet stays the only box of its kind on the floor.
# Placed from the plan's geometry and anchors only, no randomness: the same on every screen, mirrored with the plan.
#
# Dangers on this floor: the grabber hangs only over the hall's inner cells, off its centre line, never in its first
# row (sim/dangers/grabber.gd candidate_ok), so it is always more than GRABBER_CLEAR from a runway, and the crane parks that far from its first place;
# the steam's hall jet crosses the hall at a row at least two rows from its end (sim/dangers/steam.gd hall_bands) at
# the steam main's height, below the runways, and its crawl jet is in the crawl, where nothing here goes. So no
# keep-clear zone is drawn (and no gap can hint at anything); tests/test_station_floor_dress.gd proves it on placed
# records, and that no bracket stands over a steam jet's band.
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Pace = preload("res://client/build_ahead.gd")   # SPD3: where building may stop
const AnnexView = preload("res://client/annex_view.gd")
const ModelBatch = preload("res://client/model_batch.gd")

## Off for the tests that compare the floor with and without this dressing.
static var enabled := true
## Tests only: one deliberate break by name, to prove the checks.
static var test_break := ""

const S := 2.0
const LH := 3.2
const WALL_HALF := 0.07
## Everything overhead lies wholly above this (m): over a figure (2.6 m), the doors' frames and the glass's head (2.85).
const HIGH := 2.6
## A wall piece stands at most this far out from the wall's face.
const PROUD := 0.16
## The runway girder: its middle's distance from the wall line, its width, its underside and top.
const RUNWAY_D := 0.5
const RUNWAY_W := 0.28
const RUNWAY_LOW := 2.86
const RUNWAY_TOP := 3.05
## Overhead pieces keep within this of a long wall's line (the crane's bay apart).
const RUNWAY_OUT := RUNWAY_D + RUNWAY_W * 0.5 + 0.02
## Brackets: under each ceiling beam's end (client/station_dress.gd _beams: every 4 m from 4 m in), not on the glass.
const BEAM_STEP := 4.0
const BRACKET_LOW := 2.62
## The crane: its bridge's underside and its bay's half depth along the hall.
const CRANE_LOW := 2.62
const CRANE_HALF := 0.75
## How far the grabber's lamp always is from any piece (m, flat).
const GRABBER_CLEAR := 1.5
## The nearest a grabber hangs to the hall's end (the middle of its second row), and how far the crane's girders and
## trolley reach from its middle: the crane parks clear of it.
const GRABBER_FIRST := 3.0
const CRANE_REACH := 0.52
## The models: a bay's length and height, a desk section's length and its front edge's height (build_station.py).
const DIR := "res://assets/props/station/"
const BOARD_TOP := 2.0
const BAY := 1.15
const DESK_W := 1.2
const DESK_FRONT := 0.78
const GENERATOR := "board_gen"
const OPENED := "board_open"
const BURNT := "board_burnt"
const RELAYS := "board_relay"
## The bays that may stand anywhere and more than once, in turn.
const COMMON: Array[String] = ["board_feed", "board_rec", RELAYS]
const DESK_CALL := "desk_call"
## The two plain sections, in one file: the first at x under 0, the second at x over 0, each DESK_W long.
const DESK_PLAIN := "desk_plain"
const DESK_KINDS: Array[String] = ["desk_keys", "desk_watch"]
## Margins: from a room's corner, from a doorway's row.
const CORNER := 0.3
const DOOR_GAP := 0.2
## Colours (the landing props' material takes them as they are): the station's old green paint on the crane's runways
## (client/station_dress.gd C_FRAME). All dull.
const C_RUNWAY := Color(0.4, 0.5, 0.43)
const C_SEAM := Color(0.1, 0.11, 0.11)

var v: Node3D
var lv: Level
var anchors := {}
var records: Array[Dictionary] = []
var _sts := {}
var _mat: Material
## The models' materials, one a model file.
var _model_mats := {}

## The walls' baked-in light with the mains and in the cut (client/station_view.gd SELF_LIT, SELF_CUT; a test holds
## them equal).
const OWN_LIT := 0.22
## The turbine shows more of itself: the battens point straight down past its wheel, which looks along the hall and must be
## made out from the lift, through the haze of the whole hall.
const TURBINE_LIT := 0.42

## What the turbine shows of itself now: with the mains on it goes down with the lamps (`level_k`, 0 to 1), in the cut it
## is as the walls are.
static func light_turbine(level: Level, on: bool, level_k: float) -> void:
	if level == null or not level.has_meta(&"station_turbine_mat"):
		return
	var m: ShaderMaterial = level.get_meta(&"station_turbine_mat")
	var want := lerpf(OWN_LIT, TURBINE_LIT, level_k) if on or test_break == "cut" else OWN_CUT
	if not is_equal_approx(float(m.get_shader_parameter("emit")), want):
		m.set_shader_parameter("emit", want)
const OWN_CUT := 0.0

## The pieces' material: the prop shader in vertex colours, no texture; its own light is set by set_lit.
static func material() -> ShaderMaterial:
	return Level.prop_material(Color.WHITE, null, true)

## With the mains (on) the pieces carry the walls' baked-in light, in the cut none (called by client/station_view.gd
## _apply whenever the power changes).
static func set_lit(level: Level, on: bool) -> void:
	var mats: Array = level.get_meta(&"station_dr6_mats") if level != null and level.has_meta(&"station_dr6_mats") else []
	var own: float = OWN_LIT if on or test_break == "cut" else OWN_CUT
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("emit", own)

## Dresses the hall and the gallery of `view` (client/station_view.gd). Returns the records of what was drawn.
static func build(view: Node3D) -> Array[Dictionary]:
	if not enabled or view == null:
		return []
	var lvl: Level = view.get(&"lv")
	var dresser: Node = view.get(&"dresser")
	if lvl == null or dresser == null or str(lvl.plan.get("place", "")) != "reactor":
		return []
	var k := new()
	k.v = view
	k.lv = lvl
	k.anchors = view.get(&"anchors")
	k._mat = material()
	lvl.set_meta(&"station_dr6_mat", k._mat)
	var hall: Rect2 = view.call(&"rect", k.anchors.get("hall"))
	var gal: Rect2 = view.call(&"rect", k.anchors.get("gallery"))
	if not hall.has_area():
		return []
	var rotor: Node3D = dresser.get(&"rotor_node")
	if rotor != null:
		lvl.set_meta(&"station_turbine_mat", rotor.get_meta(&"mat"))
	var zc := crane_z(hall, rotor)
	k._runways(hall, zc)
	if Pace.due(): await Pace.next()
	k._crane(hall, zc)
	if gal.has_area():
		if Pace.due(): await Pace.next()
		k._boards(hall, gal)
		if Pace.due(): await Pace.next()
		k._desk(hall, gal)
	if Pace.due(): await Pace.next()
	k._commit()
	lvl.set_meta(&"station_dr6_mats", [k._mat] + k._model_mats.values())
	set_lit(lvl, bool(view.call(&"lit")))
	lvl.set_meta(&"station_dr6", k.records)
	return k.records

func _record(kind: String, at: Vector3, extra := {}) -> void:
	var r := {"kind": kind, "at": at}
	r.merge(extra, true)
	records.append(r)

## The edge kind of the vertical cell edge at column line xi (between cells xi - 1 and xi) in row cy, "glass" for the
## wired glass.
func _edge(xi: int, cy: int) -> String:
	if cy < 0 or cy >= lv.H or xi < 0 or xi > lv.W:
		return "none"
	if bool(v.call(&"_glass_edge", 0, Vector2i(xi - 1, cy), Vector2i(xi, cy))):
		return "glass"
	return str((lv.edges[0].vertical as Array)[cy * (lv.W + 1) + xi])

## Spans (z0, z1) along the wall line x = X over rows z0..z1 of a room whose rows' edges are of kind `want`, shrunk
## CORNER from a plain end and DOOR_GAP from a row of any other kind that is a doorway.
func _spans(X: float, row0: int, row1: int, want: String) -> Array[Vector2]:
	var xi := roundi(X / S)
	var out: Array[Vector2] = []
	var cy := row0
	while cy <= row1:
		if _edge(xi, cy) != want:
			cy += 1
			continue
		var start := cy
		while cy + 1 <= row1 and _edge(xi, cy + 1) == want:
			cy += 1
		var z0 := float(start) * S + (DOOR_GAP if start > row0 and _edge(xi, start - 1) == "door" else CORNER)
		var z1 := float(cy + 1) * S - (DOOR_GAP if cy < row1 and _edge(xi, cy + 1) == "door" else CORNER)
		if z1 - z0 > 0.6:
			out.append(Vector2(z0, z1))
		cy += 1
	return out

# --- the crane runways ----------------------------------------------------------------------------------------------

## A runway girder along each long wall of the hall, the hall's whole length, on knee brackets.
func _runways(hall: Rect2, crane: float) -> void:
	for side: Array in [[hall.position.x, 1.0], [hall.end.x, -1.0]]:
		var X: float = side[0]
		var nx: float = side[1]
		var z0 := hall.position.y + WALL_HALF + 0.02
		var z1 := hall.end.y - 0.35
		var c := X + nx * RUNWAY_D
		# A box girder, its underside darker (the flange the crane's wheels run on).
		_abox(Vector3(c, (RUNWAY_LOW + RUNWAY_TOP) * 0.5, (z0 + z1) * 0.5), Vector3(RUNWAY_W, RUNWAY_TOP - RUNWAY_LOW, z1 - z0), C_RUNWAY)
		_abox(Vector3(c, RUNWAY_LOW - 0.01, (z0 + z1) * 0.5), Vector3(RUNWAY_W + 0.04, 0.02, z1 - z0), _dk(C_RUNWAY, 0.6))
		# The end stop at the landing's end: a steel block under the flange.
		_abox(Vector3(c, RUNWAY_LOW - 0.1, z1 - 0.08), Vector3(RUNWAY_W - 0.04, 0.16, 0.16), C_SEAM)
		_record("runway", Vector3(c, RUNWAY_LOW, (z0 + z1) * 0.5), {"x": c, "z0": z0, "z1": z1})
		var z := hall.position.y + BEAM_STEP
		while z < hall.end.y - 0.5:
			var glass := _edge(roundi(X / S), floori(z / S)) == "glass" or _edge(roundi(X / S), floori(z / S) - 1) == "glass"
			if (glass and test_break != "glass") or absf(z - crane) < CRANE_HALF + 0.2:
				z += BEAM_STEP
				continue
			_bracket(X, nx, z)
			z += BEAM_STEP

## A knee bracket at z on the wall line X: a plate on the wall, an arm out under the girder, a strut up to the arm.
func _bracket(X: float, nx: float, z: float) -> void:
	var face := X + nx * WALL_HALF
	var arm_end := X + nx * (RUNWAY_D + RUNWAY_W * 0.5)
	var low := BRACKET_LOW if test_break != "low" else 1.4
	_abox(Vector3(face + nx * 0.01, (low + RUNWAY_LOW) * 0.5, z), Vector3(0.02, RUNWAY_LOW - low, 0.22), C_RUNWAY)
	_abox(Vector3((face + arm_end) * 0.5, RUNWAY_LOW - 0.04, z), Vector3(absf(arm_end - face), 0.08, 0.1), C_RUNWAY)
	# The strut: from the plate's foot to the arm's middle, a square bar.
	var a := Vector3(face + nx * 0.03, low + 0.05, z)
	var b := Vector3(X + nx * RUNWAY_D * 0.8, RUNWAY_LOW - 0.08, z)
	_bar(a, b, 0.06, C_RUNWAY)
	_record("bracket", Vector3(X + nx * 0.3, RUNWAY_LOW, z), {"z": z})

# --- the crane ------------------------------------------------------------------------------------------------------

## Where the crane is parked along the hall: over the rotor when the rotor is low enough, else just in front of it.
static func crane_z(hall: Rect2, rotor: Node3D) -> float:
	var zc := hall.position.y + 1.4
	if rotor != null and rotor.has_meta(&"bounds"):
		var b: AABB = rotor.get_meta(&"bounds")
		zc = b.get_center().z
		if b.end.y > CRANE_LOW - 0.08:
			zc = b.end.z + CRANE_HALF + 0.1
		elif test_break != "crane_near":
			zc = minf(zc, hall.position.y + GRABBER_FIRST - GRABBER_CLEAR - CRANE_REACH)
	return clampf(zc, hall.position.y + CRANE_HALF + 0.1, hall.end.y - CRANE_HALF)

## The crane parked at z = zc, its girders from runway to runway (assets_src/blender/station/build_station.py, crane).
func _crane(hall: Rect2, zc: float) -> void:
	var mx := hall.get_center().x
	var mi := _put("crane", Transform3D(Basis.IDENTITY, Vector3(mx, CRANE_LOW - (0.3 if test_break == "hangs" else 0.0), zc)))
	mi.name = "Station_crane_sdr6"
	_record("crane", Vector3(mx, CRANE_LOW, zc), {"z": zc})

# --- the gallery ----------------------------------------------------------------------------------------------------

## The gallery's glass wall and back wall: their lines and normals into the gallery.
static func gallery_walls(hall: Rect2, gal: Rect2) -> Dictionary:
	var east := gal.position.x >= hall.end.x - 0.01
	return {"glass": gal.position.x if east else gal.end.x, "glass_n": 1.0 if east else -1.0,
		"back": gal.end.x if east else gal.position.x, "back_n": -1.0 if east else 1.0}

## How many whole pieces `w` long stand in the span, and where the first one's middle is: the run is centred.
static func run_of(sp: Vector2, w: float) -> Vector2:
	var n := floorf((sp.y - sp.x + 0.001) / w)
	return Vector2(n, (sp.x + sp.y) * 0.5 - (n - 1.0) * w * 0.5)

## Which models stand in a run of n bays: the generator's in the middle, the burnt one beside it, the opened one a little
## way off, each once; the others in turn, beginning where the floor's seed says. The plain relays never stand beside the
## burnt ones: they are the same bay but for the scorch.
static func bay_kinds(n: int, sd: String) -> Array[String]:
	var mid := n / 2
	var once := {mid: GENERATOR}
	if n >= 3:
		once[mid - 1] = BURNT
	if n >= 4 and test_break != "opened":
		once[mid + 2 if mid + 2 < n else mid - 2] = OPENED
	var line: Array[String] = []
	# Dice of its own: the hash itself, divided by three, hardly differs from one name to the next.
	var dice := RandomNumberGenerator.new()
	dice.seed = ("%s:bays" % sd).hash()
	var from := dice.randi_range(0, COMMON.size() - 1)
	for i in n:
		line.append(COMMON[(from + i) % COMMON.size()])
	var out: Array[String] = []
	for i in n:
		if once.has(i):
			out.append(once[i])
		elif line[0] == RELAYS and once.get(i + 1, "") == BURNT:
			out.append(line.pop_at(1))
		else:
			out.append(line.pop_front())
	return out

## One model at `xf`, in the landing props' shader and its own painted colours.
func _put(what: String, xf: Transform3D) -> MeshInstance3D:
	var made := ModelBatch.model(DIR + what + ".glb")
	if not _model_mats.has(what):
		_model_mats[what] = Level.prop_material(Color.WHITE, made[1])
	var mi := MeshInstance3D.new()
	mi.name = "Station_%s_%d_sdr6" % [what, records.size()]
	mi.mesh = made[0]
	mi.material_override = _model_mats[what]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = xf
	v.add_child(mi)
	return mi

## One model on a wall whose normal is (nx, 0, 0), its back on the wall's face, its middle at z.
func _stand(what: String, X: float, nx: float, z: float) -> MeshInstance3D:
	var out := WALL_HALF + (0.5 if test_break == "proud" else 0.0)
	return _put(what, Transform3D(Basis(Vector3.UP, PI * 0.5 * nx), Vector3(X + nx * out, 0.12 if test_break == "high" else 0.0, z)))

## The switchboard on the gallery's back wall, on its plain stretches.
func _boards(hall: Rect2, gal: Rect2) -> void:
	var w := gallery_walls(hall, gal)
	var X: float = w["back"]
	var nx: float = w["back_n"]
	var at: Array[float] = []
	for sp in _spans(X, floori(gal.position.y / S), floori(gal.end.y / S) - 1, "wall"):
		var run := run_of(sp, BAY)
		for i in int(run.x):
			at.append(run.y + BAY * i)
	var kinds := bay_kinds(at.size(), str(lv.plan.get("seed", "")))
	for i in at.size():
		var kind := kinds[i]
		_stand(kind, X, nx, at[i])
		_record("board", Vector3(X + nx * WALL_HALF, BOARD_TOP * 0.5, at[i]), {"what": kind})

## Which sections stand in a desk of n: the one with the telephone second, the plain ones as the floor's seed throws them, never
## three that look alike in a row (the telephone's has the same two doors as the first plain one).
static func desk_kinds(n: int, sd: String) -> Array[String]:
	var dice := RandomNumberGenerator.new()
	dice.seed = ("%s:desk" % sd).hash()
	var out: Array[String] = []
	var looks: Array[int] = []
	for i in n:
		if i == 1:
			out.append(DESK_CALL)
			looks.append(0)
			continue
		var k := dice.randi_range(0, 1)
		if i >= 2 and looks[i - 1] == k and looks[i - 2] == k and test_break != "march":
			k = 1 - k
		looks.append(k)
		out.append(DESK_KINDS[k])
	return out

## Plain sections as one mesh: `row` is [which (0, 1), its middle along the desk (m)]. A vertex belongs to a section by the
## side of x 0 it is on; its triangles come along whole.
static func desk_mesh(row: Array) -> ArrayMesh:
	var made: Mesh = ModelBatch.model(DIR + DESK_PLAIN + ".glb")[0]
	var out := ArrayMesh.new()
	if made.get_surface_count() == 0 or row.is_empty():
		return out
	var a := made.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	# Each half once: its vertices and its triangles in its own numbers.
	var half: Array = []
	for k in 2:
		var new_of := {}
		var hv := PackedVector3Array()
		var hn := PackedVector3Array()
		var hu := PackedVector2Array()
		var hi := PackedInt32Array()
		for t in range(0, ix.size(), 3):
			if int((v[ix[t]].x + v[ix[t + 1]].x + v[ix[t + 2]].x) > 0.0) != k:
				continue
			for c in 3:
				var i := ix[t + c]
				if not new_of.has(i):
					new_of[i] = hv.size()
					hv.append(v[i] - Vector3((k - 0.5) * DESK_W, 0, 0))
					hn.append(n[i])
					hu.append(uv[i])
				hi.append(new_of[i])
		half.append([hv, hn, hu, hi])
	var av := PackedVector3Array()
	var an := PackedVector3Array()
	var au := PackedVector2Array()
	var ai := PackedInt32Array()
	for one: Array in row:
		var h: Array = half[one[0]]
		var from := av.size()
		for p: Vector3 in h[0]:
			av.append(p + Vector3(float(one[1]), 0, 0))
		an.append_array(h[1])
		au.append_array(h[2])
		for i: int in h[3]:
			ai.append(from + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = av
	arr[Mesh.ARRAY_NORMAL] = an
	arr[Mesh.ARRAY_TEX_UV] = au
	arr[Mesh.ARRAY_INDEX] = ai
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

## The control desk on the low wall under the wired glass: the telephone's section, and one mesh of all the plain ones.
func _desk(hall: Rect2, gal: Rect2) -> void:
	var w := gallery_walls(hall, gal)
	var X: float = w["glass"]
	var nx: float = w["glass_n"]
	var at: Array[float] = []
	for sp in _spans(X, floori(gal.position.y / S), floori(gal.end.y / S) - 1, "glass"):
		var run := run_of(sp, DESK_W)
		for i in int(run.x):
			at.append(run.y + DESK_W * i)
	if at.is_empty():
		return
	var kinds := desk_kinds(at.size(), str(lv.plan.get("seed", "")))
	var mid := (at[0] + at[-1]) * 0.5
	var row: Array = []
	for i in at.size():
		if kinds[i] == DESK_CALL:
			_stand(DESK_CALL, X, nx, at[i])
		else:
			# Along the wall its own x runs against z on one side of the hall and with it on the other.
			row.append([DESK_KINDS.find(kinds[i]), (mid - at[i]) * nx])
		_record("desk", Vector3(X + nx * WALL_HALF, DESK_FRONT, at[i]), {"what": kinds[i]})
	if not row.is_empty():
		_stand(DESK_PLAIN, X, nx, mid).mesh = desk_mesh(row)

# --- geometry -------------------------------------------------------------------------------------------------------

## The one SurfaceTool (the pieces are few and the hall's lamps few; tests/test_light_pairs.gd holds the pairs).
func _st(what := "hall") -> SurfaceTool:
	if not _sts.has(what):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[what] = st
	return _sts[what]

## An axis-aligned box round `c`.
func _abox(c: Vector3, size: Vector3, col: Color) -> void:
	AnnexView.box(_st(), Transform3D.IDENTITY, size, c, col)

## A square bar from a to b, `w` across.
func _bar(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var axis := b - a
	var len := axis.length()
	if len < 0.001:
		return
	var y := axis / len
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP
	var x := ref.cross(y).normalized()
	var z := x.cross(y).normalized()
	var xf := Transform3D(Basis(x, y, z), (a + b) * 0.5)
	AnnexView.box(_st(), xf, Vector3(w, len, w), Vector3.ZERO, col)

static func _dk(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, c.a)

func _commit() -> void:
	for key: String in _sts:
		var st: SurfaceTool = _sts[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.name = "Station_%s_sdr6" % key
		mi.mesh = st.commit()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.add_child(mi)
	_sts.clear()
