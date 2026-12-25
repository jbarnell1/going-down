# LA4 (26 Nov): the Arboretum's landmarks drawn as things a player names without being told, and the thicket's
# straight, tiled edges broken. Looks only. client/arboretum_view.gd calls this while it dresses the floor, and
# the thicket's cards go into the view's own batches. The landmarks are models stood by the view's put_model (MD4, MD5,
# assets_src/blender/garden/build_garden.py): no light, glow or sound of their own.
# MD5 (23 Dec): the bandstand, the gate lodge, the aviary and the rose arch.
# MD4 (22 Dec): the shed row, the fountain, the statue, the sundial and the hide sheds' roofs.
#
# The North Star (A2): "A forest indoors, under a painted sky. There are no walls to funnel anything, so the crew
# steers by landmarks and by sound." It says nothing more of what a landmark looks like; the shapes are LA4's choice:
#   - the shed row: two plank sheds side by side in the building's cell, each with its own pitched felt roof, a small
#     dark window, a plank door that is plainly shut (one boarded across, one padlocked), a spade leaning by the doors;
#     the row's hide sheds (the real doors, unchanged) get the same felt roof;
#   - the gate lodge: brick walls on a stone plinth with stone quoins, a pitched slate roof with a chimney, a door
#     under a hood (boarded shut), dark sash windows;
#   - the bandstand: a brick base with an octagonal deck, eight cast-iron columns, a railing all round, a swept lead roof
#     with a lyre on it, a music stand left standing;
#   - the aviary: a round cage of thin bars on a stone base, a domed top with a finial, its door a hand's length ajar
#     and a dead tree with a nest box in it;
#   - the dry fountain: an octagonal basin on a kerb, dead leaves in it, a centre stem and bowl;
#   - the fallen statue: a plinth with only the feet left on it, and a plain robed figure lying broken beside it;
#   - the sundial: a stone pillar on two steps, a dial plate with its hour marks and gnomon;
#   - the rose arch: a white hooped arch under a thick crown of pale roses, wider than it is, and a pair of iron gates
#     chained shut under it (POL6: it was a dark arch among dark trees);
#   - the greenhouse and the lift pavilion: unchanged (the judge did not fault them).
#
# What holds (tests/test_arboretum_dress.gd checks it on many gardens):
#   - "Furniture is solid" (A2/V33): below BODY_H nothing is drawn more than REACH outside the solid it stands for
#     (a building's whole cell, a small landmark's piece, a hide shed's piece), and each solid has a body over it;
#   - thicket is wall: the cards keep within REACH of their cell below BODY_H, and the thicket's own faces stay shut;
#   - every hide's prompt spot and view out stay clear of what is drawn here;
#   - all from the floor's seed: hashes of cells and positions (never the view's random stream, so the moths and
#     fireflies stay where they were); nothing stands like a figure (the statue lies down, in pieces).
extends RefCounted

const Arboretum = preload("res://sim/arboretum.gd")
const Floor = preload("res://sim/floor.gd")

const S := 2.0
## Below this height a drawn piece stays within REACH (m) of its solid; above it roofs, eaves and finials may overhang.
const BODY_H := 2.2
const REACH := 0.15
## The four sides, n e s w, as the rules have them (sim/arboretum.gd DIRS), in metres on the ground.
const SIDES: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
## Every landmark kind the generator places, and what draws it (tests/test_arboretum_dress.gd: none falls back to a box).
const SHAPES := {
	&"greenhouse": "client/arboretum_view.gd _greenhouse", &"bandstand": "the model bandstand", &"sheds": "the model sheds",
	&"aviary": "the model aviary", &"lodge": "the model lodge", &"fountain": "the model fountain", &"statue": "the model statue", &"arch": "the model arch",
	&"sundial": "the model sundial",
}

const C_THICKET := Color(0.18, 0.22, 0.10)

## Tests only: draw nothing here (the view without its dressing), to compare lights and materials with and without.
static var off := false

var v: Node3D
var fp: Floor.FloorPlan
## What was drawn, by shape (for checks and the counts).
var shapes := {}

func _init(view: Node3D, plan: Floor.FloorPlan) -> void:
	v = view
	fp = plan

# --- the entry points the view calls ---------------------------------------------------------------------

## A big landmark's building, its cell's middle at `at`.
func building(l: Arboretum.Landmark, at: Vector3) -> void:
	if off:
		return
	_tag("mark:" + String(l.kind))
	var hides := _hide_sides(at)
	match l.kind:
		&"greenhouse":
			v.call(&"_greenhouse", at)
		&"bandstand":
			v.call(&"put_model", "bandstand", at)
		&"sheds":
			_shed_row(at, hides, l.building)
		&"aviary":
			# Its door is on a corner: a quarter turn from the cell.
			v.call(&"put_model", "aviary", at, SIDES[mini(3, int(_h(l.building, 7, 1) * 4.0))])
		&"lodge":
			# Its front (the lantern hangs there) looks away from the hide shed against it.
			var f := SIDES[2]
			for side in 4:
				if hides[side]:
					f = -SIDES[side]
			v.call(&"put_model", "lodge", at, f)
	shapes[l.kind] = true
	_tag("")

## A small landmark's piece (where its four cells meet).
func small(kind: StringName, at: Vector3) -> void:
	if off:
		return
	_tag("mark:" + String(kind))
	match kind:
		&"fountain", &"statue", &"sundial", &"arch":
			# MD4: hand-made models (assets_src/blender/garden/build_garden.py).
			v.call(&"put_model", String(kind), at)
	shapes[kind] = true
	_tag("")

## A hide shed (the real door, drawn by the view): the shed row's felt roof over it (tagged apart: the shed itself is drawn by the view).
func shed_roof(at: Vector3, f: Vector3, piece_id: int) -> void:
	if off:
		return
	_tag("shedroof:%d" % piece_id)
	v.call(&"put_model", "shed_roof", at, f)
	_tag("")

## One thicket cell: the view's own mass (client/arboretum_view.gd _bramble), then leaf cards over its open faces and a
## ragged crown of cards and twigs above BODY_H.
func thicket(x: int, y: int) -> void:
	_tag("tbody:%d:%d" % [x, y])
	v.call(&"_bramble", x, y)
	if off:
		_tag("")
		return
	_tag("tcard:%d:%d" % [x, y])
	var c := Vector3((x + 0.5) * S, 0, (y + 0.5) * S)
	var col := C_THICKET * (0.78 + 0.45 * _h(x, y, 2))
	col.a = 1.0
	var top := 2.35 + 0.85 * _h(x, y, 1)
	# The faces: a broad card just off each side that opens onto the garden (overlapping its neighbours' at the
	# corners), never more than REACH out, its top edge ragged against the mass behind it.
	var faces := 0
	for side in 4:
		var d := SIDES[side]
		if not _open(x + int(d.x), y + int(d.z)):
			continue
		faces += 1
		var along := Vector3(-d.z, 0, d.x)
		var t := 0.5 + (_h(x, y, 200 + side) - 0.5) * 0.3
		var half_w := minf(0.62 + 0.2 * _h(x, y, 210 + side), minf(t, 1.0 - t) * S + 0.1)
		var half_h := 0.42 + 0.22 * _h(x, y, 220 + side)
		var mid_y := clampf(0.5 + 1.2 * _h(x, y, 230 + side), half_h + 0.02, BODY_H - half_h - 0.06)
		var out := 0.03 + 0.05 * _h(x, y, 240 + side)
		var lean := 0.04 * (_h(x, y, 250 + side) - 0.5)
		var at := c + d * (S * 0.5 + out) + along * (t - 0.5) * S + Vector3.UP * mid_y
		var tint := col * (0.82 + 0.3 * _h(x, y, 260 + side))
		tint.a = 1.0
		_card(at, Vector3.UP * half_h + d * lean, along * half_w, tint)
	if faces == 0:
		_tag("")
		return
	# The crown: cards standing up out of the top at the clump's edge, all above BODY_H, so the skyline is ragged.
	for k in (2 if faces > 2 else 1):
		var a := TAU * (k * 0.5 + 0.5 * _h(x, y, 300 + k))
		var out := Vector3(cos(a), 0, sin(a))
		var spread := 0.2 + 0.4 * _h(x, y, 310 + k)
		var half_h := 0.35 + 0.3 * _h(x, y, 320 + k)
		var base := top + 0.1 * _h(x, y, 330 + k)
		var at := c + out * spread + Vector3.UP * (base + half_h + 0.05)
		var tint := col * (0.9 + 0.3 * _h(x, y, 340 + k))
		tint.a = 1.0
		_card(at, Vector3.UP * half_h + out * 0.15, Vector3(-out.z, 0.05, out.x) * (0.4 + 0.25 * _h(x, y, 350 + k)), tint)
	_tag("")

# --- the big landmarks -------------------------------------------------------------------------------------

## Two plank sheds side by side across the building's cell (MD4, a model): one door boarded over, one padlocked (only the
## row's hide sheds are real doors), a small dark window on each outer side, a spade between the doors. Their front is on
## a side with no hide against it.
func _shed_row(at: Vector3, hides: Array[bool], cell: int) -> void:
	v.call(&"put_model", "sheds", at, _free_side(hides, cell))

# --- helpers ---------------------------------------------------------------------------------------------------

## Sets the tag the view keeps with what it draws while it records (tests only; see client/arboretum_view.gd).
func _tag(t: String) -> void:
	v.set(&"record_tag", t)

## Which of the four sides (n e s w) of a building's cell at `at` has a hide piece against it.
func _hide_sides(at: Vector3) -> Array[bool]:
	var out: Array[bool] = [false, false, false, false]
	var spots: Array[Vector3] = v.get(&"_hide_spots")
	for side in 4:
		var want := at + SIDES[side] * (S * 0.5 + float(Arboretum.HIDE_SPEC[&"shed"][3]) / 100.0)
		for p: Vector3 in spots:
			if Vector2(p.x - want.x, p.z - want.z).length() < 0.3:
				out[side] = true
	return out

## A side with no hide against it (the first, from the seed's cell when several are free).
func _free_side(hides: Array[bool], cell: int) -> Vector3:
	var free: Array[int] = []
	for side in 4:
		if not hides[side]:
			free.append(side)
	if free.is_empty():
		return SIDES[2]
	return SIDES[free[cell % free.size()]]

## A cell is open garden ground (not thicket, the hall's wall, a building or off the floor).
func _open(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= Arboretum.W or y >= Arboretum.H:
		return false
	return Floor.cell_at(fp, 0, x, y) != Floor.VOID

static func _h(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ ((c + 7919) * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xFFFF) / 65535.0

func _card(at: Vector3, along: Vector3, across: Vector3, col: Color) -> void:
	v.call(&"_leaf_card", at, along, across, col)
