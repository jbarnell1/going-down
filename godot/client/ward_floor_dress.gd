# DR7: the Hanging Ward's homes dressed outside so each reads as a house, not a brick box (looks only).
#  - The roof: two slate slopes from the eaves to a ridge board, a gable in the house's own brick at each end, pale
#    verge boards under the slopes' ends (the ridge, verges and string courses are pale so the shape reads at 10 m), an iron gutter along each eave and one downpipe on the back wall. The flat
#    iron lid view.gd draws stays under it as the ceiling's cap, and reads as the fascia under the slates.
#  - The chimney: a brick stack with an iron cap where the rules already have one (sim/ward/rigger_graph.gd _solids, the
#    0.5 by 1.0 by 0.5 m box), topped by the style's pots, cowl or vent pipe (client/ward/skin.gd CHIMNEY).
#  - Outside trim: corner boards, a string course at every storey line, a door hood on two brackets (the door's casing
#    is client/ward/dress.gd door_leaf's), and a stone lintel and sill at every window.
#  - Inside: a timber architrave round every window hole (two sides and a head) and a sill board under it, flat on the
#    wall's face, never in the hole.
#
# Everything stands inside the box the rules give the house and its roof (0.2 m past the side walls, 0.24 m past front
# and back, up to the roof's top, rigger_graph.gd roof_top) or inside the rules' chimney, so the Rigger's feet on a
# roof and the drawn roof agree (tests/test_ward_floor_dress.gd checks every drawn vertex against the rules' boxes).
# Nothing is solid, nothing gives light, nothing is text, nothing moves. Placement reads only the house's own layout
# site, its rules (sim/ward/house.gd) and its style: never the seed's other choices (the call station, hang points, the
# loaded support), so no house is marked out. No rail anywhere: fall edges stay open. The parlour's lift side keeps no
# gutter, string course or window trim outside, so nothing comes near the lift's shaft or its upper windows' view.
# One batch per house outside and one inside (never one mesh across houses: each mesh meets few lamps).
extends RefCounted

const House = preload("res://sim/ward/house.gd")
const Graph = preload("res://sim/ward/rigger_graph.gd")
const WardSkin = preload("res://client/ward/skin.gd")
const HomesDress = preload("res://client/ward/homes_dress.gd")
const Homes = preload("res://sim/ward/homes.gd")

## Off for the tests that compare the Ward with and without this dressing.
static var enabled := true

## The group every node this file adds is in (its tests find them by it).
const GROUP := &"ward_floor_dress"

## The rules' house box past the walls (rigger_graph.gd _solids: half + 0.2 across, -0.24 and depth + 0.24 along).
const BOX_SIDE := 0.2
const BOX_END := 0.24
## How far inside the rules' boxes every piece keeps.
const MARGIN := 0.006
## The flat iron lid's half thickness over the top storey (view.gd _build_home: 0.18 m, centred on the roof).
const LID_HALF := 0.09
## The slates: the eave's line out from the wall's inside face, the slope's thickness.
const EAVE_OUT := 0.08
const SLATE := 0.05
## The ridge board: across and high; its top this far under the rules' roof top.
const RIDGE_W := 0.2
const RIDGE_H := 0.08
const RIDGE_UNDER := 0.01
## The ridge turns across a house when that shortens the slopes' run by more than this (m, both sides together).
const TURN_GAIN := 0.3
## The gable's sloped tops under the slates' underside.
const GABLE_GAP := 0.02
## How far one slope's verge boards, and the ridge board's ends, stand in from the other faces at the roof's ends.
const VERGE_STAGGER := 0.003
## How far a front corner board reaches past the side wall's inside face into the front wall.
const CORNER_TUCK := 0.002
## The chimney: the rules' box (rigger_graph.gd _solids: x -0.28 width, roof + 0.1 to roof + 1.1, depth / 2 - 0.61).
const CHIMNEY_X := -0.28
const CHIMNEY_Z := -0.61
const CHIMNEY_LO := 0.1
const CHIMNEY_HI := 1.1
const CHIMNEY_HALF := 0.25
## How proud the outside lintels and sills stand off the wall, and the inside architrave and sill.
const OUT_PROUD := 0.045
const IN_PROUD := 0.02
const IN_SILL_PROUD := 0.04
const ARCHITRAVE := 0.07
## A window hole (sim/ward/house.gd _init_homes): sill height, height, width.
const WIN_SILL := 0.82
const WIN_H := 1.25
const WIN_HALF := 0.71

## The rules' box round a home and its roof, local to the house (its root's frame).
static func house_box(fixture: House) -> AABB:
	var half := fixture.floor_bounds.size.x * 0.5
	var depth := fixture.floor_bounds.size.y
	var top := Graph.roof_top(fixture)
	return AABB(Vector3(-half - BOX_SIDE, -0.14, -BOX_END), Vector3((half + BOX_SIDE) * 2.0, top + 0.14, depth + BOX_END * 2.0))

## The rules' chimney box, local to the house.
static func chimney_box(fixture: House) -> AABB:
	var roof := House.HEIGHT * float(fixture.storeys.size() - 1)
	var centre := Vector3(fixture.floor_bounds.size.x * CHIMNEY_X, roof + (CHIMNEY_LO + CHIMNEY_HI) * 0.5, fixture.floor_bounds.size.y * 0.5 + CHIMNEY_Z)
	return AABB(centre - Vector3(CHIMNEY_HALF, (CHIMNEY_HI - CHIMNEY_LO) * 0.5, CHIMNEY_HALF), Vector3(CHIMNEY_HALF * 2.0, CHIMNEY_HI - CHIMNEY_LO, CHIMNEY_HALF * 2.0))

static func _at(centre: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, centre)

## An axis-aligned box from corner `lo` to corner `hi`.
static func _span(batch: WardSkin.Batch, key: String, lo: Vector3, hi: Vector3, color := Color.WHITE) -> void:
	batch.box(key, _at((lo + hi) * 0.5), hi - lo, color)

## A box in the house's brick, outside, above the damp plinth (ward_house.gdshader reads UV2.x as the height).
static func _house_box(batch: WardSkin.Batch, lo: Vector3, hi: Vector3, color: Color) -> void:
	var st := batch._tool("house")
	var e := (hi - lo) * 0.5
	var mid := (hi + lo) * 0.5
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = e[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = e[(axis + 2) % 3]
			var c := mid + n * e
			WardSkin.Batch.quad(st, c - u - v, c + u - v, c + u + v, c - u + v, n, color, Vector4(5, 5, 5, 5))
	(batch.parts["house"] as Array).append([Transform3D.IDENTITY, AABB(lo, hi - lo)])

## A home's dressing: {"out": Batch, "in": Batch}, in the house's own frame. Empty batches for a house without homes.
static func dress(fixture: House, site: Dictionary) -> Dictionary:
	var out := WardSkin.Batch.new()
	var inside := WardSkin.Batch.new()
	if not fixture.homes():
		return {"out": out, "in": inside}
	var bounds := fixture.floor_bounds
	var width := bounds.size.x
	var depth := bounds.size.y
	var half := width * 0.5
	var floors := fixture.rooms_by_level.size()
	var top := House.HEIGHT * float(floors)
	var wall := House.WALL_THICKNESS
	var lift_house := int(site.id) == 0
	var finish := Color(1.0, 0.0, (float(WardSkin.FINISH.get(str(site.style), 0)) + 0.5) / 4.0)
	var roof_top := Graph.roof_top(fixture)
	var z0 := -BOX_END + MARGIN
	var z1 := depth + BOX_END - MARGIN
	# --- the roof ---------------------------------------------------------------------------------------------
	# The ridge runs along the house's depth, as the old houses' did; across a house much wider than deep it runs across
	# the short span instead (never on the parlour, whose lift side keeps its gutterless eave), for a steeper pitch in
	# the same box. `across` is the axis the slopes fall along, `along` the ridge's.
	var y0 := top + LID_HALF
	var turned := not lift_house and depth + 2.0 * EAVE_OUT + wall + 0.005 < width + 2.0 * EAVE_OUT - TURN_GAIN
	var front_eave := -wall * 0.5 - EAVE_OUT
	var back_eave := depth + wall + 0.005
	var centre := (front_eave + back_eave) * 0.5 if turned else 0.0
	var run := (back_eave - front_eave) * 0.5 if turned else half + EAVE_OUT
	var across_lo := -BOX_END + MARGIN if turned else -half - BOX_SIDE + MARGIN
	var across_hi := depth + BOX_END - MARGIN if turned else half + BOX_SIDE - MARGIN
	var along_lo := -half - BOX_SIDE + MARGIN if turned else z0
	var along_hi := half + BOX_SIDE - MARGIN if turned else z1
	var at := func(across: float, y: float, along: float) -> Vector3:
		return Vector3(along, y, across) if turned else Vector3(across, y, along)
	var rise_room := roof_top - RIDGE_UNDER - RIDGE_H + 0.02 - y0
	var rise := rise_room
	for i in 3:
		rise = rise_room - run * SLATE / sqrt(run * run + rise * rise)
	var slope := sqrt(run * run + rise * rise)
	var mid_along := (along_lo + along_hi) * 0.5
	for s: float in [-1.0, 1.0]:
		var eave: Vector3 = at.call(centre + s * run, y0, 0.0)
		var ridge: Vector3 = at.call(centre, y0 + rise, 0.0)
		var u := (eave - ridge) / slope
		var n: Vector3 = at.call(s * rise / slope, run / slope, 0.0)
		var basis := Basis(u, n, u.cross(n))
		var mid: Vector3 = (eave + ridge) * 0.5 + n * SLATE * 0.5 + at.call(0.0, 0.0, mid_along)
		out.box("slate", Transform3D(basis, mid), Vector3(slope, SLATE, along_hi - along_lo))
		# The verge boards under each end of the slope, pale so the roof's outline reads across the gap; 3 mm under the
		# slates, so their faces never meet.
		# One slope's boards stand 3 mm further in than the other's, so where the two cross under the ridge their end
		# faces are never in one plane.
		var verge_in := 0.025 + (VERGE_STAGGER if s > 0.0 else 0.0)
		for e: float in [along_lo + verge_in, along_hi - verge_in]:
			var off: Vector3 = at.call(0.0, 0.0, e) - n * 0.053
			out.beam("plaster", ridge + off, eave + off - u * 0.01, 0.04, 0.1)
		# The gutter along the eave, on the lid's edge (none on the lift's side of the parlour).
		if not (lift_house and s < 0.0):
			var inner := centre + s * (run + 0.005)
			var outer := across_hi if s > 0.0 else across_lo
			_span(out, "iron", at.call(minf(inner, outer), y0, along_lo + 0.01), at.call(maxf(inner, outer), y0 + 0.08, along_hi - 0.01))
	# The ridge board's ends stop 3 mm short of the slates' ends (never in one plane with them).
	_span(out, "plaster", at.call(centre - RIDGE_W * 0.5, roof_top - RIDGE_UNDER - RIDGE_H, along_lo + VERGE_STAGGER),
		at.call(centre + RIDGE_W * 0.5, roof_top - RIDGE_UNDER, along_hi - VERGE_STAGGER))
	# The gables, in the house's own brick, standing on the lid under the slopes: their sloped tops run GABLE_GAP under
	# the slates' underside all the way, so the two never meet (no flicker at the overhang).
	var gable := run * (1.0 - GABLE_GAP / rise)
	var apex := y0 + rise - GABLE_GAP
	if turned:
		out.prism("house", Vector3(-half, y0, centre - gable), Vector3(-half, y0, centre + gable), Vector3(-half, apex, centre), Vector3.LEFT, wall, finish)
		out.prism("house", Vector3(half, y0, centre - gable), Vector3(half, y0, centre + gable), Vector3(half, apex, centre), Vector3.RIGHT, wall, finish)
	else:
		out.prism("house", Vector3(-gable, y0, wall * 0.5), Vector3(gable, y0, wall * 0.5), Vector3(0, apex, wall * 0.5), Vector3.FORWARD, wall, finish)
		out.prism("house", Vector3(-gable, y0, depth), Vector3(gable, y0, depth), Vector3(0, apex, depth), Vector3.BACK, wall, finish)
	# --- the chimney, inside the rules' box -------------------------------------------------------------------
	var c := chimney_box(fixture)
	var cx := c.get_center().x
	var cz := c.get_center().z
	var base := c.position.y
	var stack_top := base + 0.74
	_house_box(out, Vector3(cx - 0.22, base, cz - 0.22), Vector3(cx + 0.22, stack_top, cz + 0.22), finish)
	var cap := CHIMNEY_HALF - MARGIN
	_span(out, "iron", Vector3(cx - cap, stack_top, cz - cap), Vector3(cx + cap, stack_top + 0.06, cz + cap))
	var crown := stack_top + 0.06
	var peak := c.end.y - MARGIN
	match int(WardSkin.CHIMNEY.get(str(site.style), 0)):
		0:
			for dx: float in [-0.11, 0.11]:
				_span(out, "brick", Vector3(cx + dx - 0.065, crown, cz - 0.065), Vector3(cx + dx + 0.065, peak, cz + 0.065))
		1:
			_span(out, "iron", Vector3(cx - 0.07, crown, cz - 0.07), Vector3(cx + 0.07, peak - 0.1, cz + 0.07))
			_span(out, "iron", Vector3(cx - 0.16, peak - 0.1, cz - 0.16), Vector3(cx + 0.16, peak - 0.03, cz + 0.16))
			_span(out, "iron", Vector3(cx - 0.05, peak - 0.03, cz - 0.05), Vector3(cx + 0.05, peak, cz + 0.05))
		_:
			_span(out, "iron", Vector3(cx - 0.04, crown, cz - 0.04), Vector3(cx + 0.04, peak - 0.035, cz + 0.04))
			_span(out, "iron", Vector3(cx - 0.09, peak - 0.035, cz - 0.09), Vector3(cx + 0.09, peak, cz + 0.09))
	# --- the walls outside ------------------------------------------------------------------------------------
	var eaves := top - LID_HALF
	for s: float in [-1.0, 1.0]:
		# Corner boards: they close the notch where the front wall meets the sides, and frame the back corners. The front
		# ones reach CORNER_TUCK into the front wall, so their inner face is never in the side wall's inside plane.
		var tuck := half - CORNER_TUCK
		_span(out, "trim", Vector3(minf(s * tuck, s * (half + 0.17)), -0.1, -0.1), Vector3(maxf(s * tuck, s * (half + 0.17)), eaves, 0.03))
		_span(out, "trim", Vector3(minf(s * (half + 0.04), s * (half + 0.17)), -0.1, depth + 0.04), Vector3(maxf(s * (half + 0.04), s * (half + 0.17)), eaves, depth + 0.17))
	for level in range(1, floors):
		var y := float(level) * House.HEIGHT
		_span(out, "plaster", Vector3(-half - wall, y - 0.06, -wall * 0.5 - 0.04), Vector3(half + wall, y + 0.06, -wall * 0.5))
		# At the back the upper storeys' face is half a wall in from the ground storey's: the first course caps that step
		# (from the upper face out past the ground face), the higher ones lie on the upper face. It runs out over the side
		# courses' ends to their outer face, and they stop where it starts, so no two of their faces lie in one plane and
		# none lies on the back wall's end.
		var back_x := half + wall + 0.04
		_span(out, "plaster", Vector3(-half - wall if lift_house else -back_x, y - 0.06, depth + wall * 0.5),
			Vector3(back_x, y + 0.06, (depth + wall if level == 1 else depth + wall * 0.5) + 0.04))
		for s: float in [-1.0, 1.0]:
			if lift_house and s < 0.0:
				continue
			_span(out, "plaster", Vector3(minf(s * (half + wall), s * back_x), y - 0.06, -wall * 0.5 - 0.04),
				Vector3(maxf(s * (half + wall), s * back_x), y + 0.06, depth + wall * 0.5))
	# The door's hood on two brackets, over its casing (client/ward/dress.gd door_leaf).
	var door := fixture.door
	var hood_w := door.size.x + 0.5
	var dx := door.get_center().x
	_span(out, "slate", Vector3(dx - hood_w * 0.5, 2.44, -BOX_END + MARGIN), Vector3(dx + hood_w * 0.5, 2.5, -wall * 0.5))
	for s: float in [-1.0, 1.0]:
		var bx := dx + s * (hood_w * 0.5 - 0.06)
		_span(out, "trim", Vector3(bx - 0.03, 2.28, -wall * 0.5 - 0.12), Vector3(bx + 0.03, 2.44, -wall * 0.5))
	# The downpipe on the back wall, at the right corner unless a back window is there.
	var pipe_x := half - 0.12
	for o: Dictionary in fixture.openings():
		if o.kind == &"window" and o.get("wall", &"") == &"back" and absf((o.hole as AABB).get_center().x - pipe_x) < WIN_HALF + 0.45:
			pipe_x = -pipe_x
			break
	var pz := depth + wall + 0.015
	_span(out, "iron", Vector3(pipe_x - 0.03, 0.3, pz), Vector3(pipe_x + 0.03, eaves, pz + 0.06))
	_span(out, "iron", Vector3(pipe_x - 0.05, 0.22, pz - 0.005), Vector3(pipe_x + 0.05, 0.3, pz + 0.075))
	for level in floors:
		var y := float(level) * House.HEIGHT + 1.6
		# Each bracket reaches back to its own storey's face (the upper storeys' is half a wall in).
		var face := depth + wall if level == 0 else depth + wall * 0.5
		_span(out, "iron", Vector3(pipe_x - 0.045, y, face), Vector3(pipe_x + 0.045, y + 0.05, pz + 0.07))
	# --- the windows, outside and in --------------------------------------------------------------------------
	for o: Dictionary in fixture.openings():
		if o.kind != &"window":
			continue
		var level := int(o.get("storey", 0))
		var hole: AABB = o.hole
		var wall_name := StringName(o.get("wall", &""))
		var sill := float(level) * House.HEIGHT + WIN_SILL
		var head := sill + WIN_H
		var along_x := wall_name == &"front" or wall_name == &"back"
		var a := (hole.get_center().x if along_x else hole.get_center().z)
		# Each face: [outward sign along the wall's normal, the face's position], outside and inside.
		var out_face: float
		var in_face: float
		var outward: float
		match wall_name:
			&"left":
				outward = -1.0
				out_face = -half - wall
				in_face = -half
			&"right":
				outward = 1.0
				out_face = half + wall
				in_face = half
			&"front":
				outward = -1.0
				out_face = -wall * 0.5
				in_face = wall * 0.5
			_:
				outward = 1.0
				out_face = depth + wall if level == 0 else depth + wall * 0.5
				in_face = depth if level == 0 else depth - wall * 0.5
		var board := func(b: WardSkin.Batch, key: String, lo_a: float, hi_a: float, lo_y: float, hi_y: float, face: float, proud: float) -> void:
			var f0 := minf(face, face + proud)
			var f1 := maxf(face, face + proud)
			if along_x:
				_span(b, key, Vector3(lo_a, lo_y, f0), Vector3(hi_a, hi_y, f1))
			else:
				_span(b, key, Vector3(f0, lo_y, lo_a), Vector3(f1, hi_y, hi_a))
		if not (lift_house and wall_name == &"left"):
			board.call(out, "plaster", a - WIN_HALF - 0.1, a + WIN_HALF + 0.1, head, head + 0.14, out_face, outward * OUT_PROUD)
			board.call(out, "plaster", a - WIN_HALF - 0.06, a + WIN_HALF + 0.06, sill - 0.07, sill, out_face, outward * OUT_PROUD)
		# Inside: kept off the furniture, stairs, doorways and the front door's leaf (homes_dress.gd keep_out, without
		# its own window fronts: these boards lie flat on the wall round the window, under or beside its hole).
		var keep := _keep_out(fixture, level)
		var pieces := [[a - WIN_HALF - ARCHITRAVE, a - WIN_HALF, sill, head + ARCHITRAVE, IN_PROUD],
			[a + WIN_HALF, a + WIN_HALF + ARCHITRAVE, sill, head + ARCHITRAVE, IN_PROUD],
			[a - WIN_HALF, a + WIN_HALF, head, head + ARCHITRAVE, IN_PROUD],
			[a - WIN_HALF - 0.05, a + WIN_HALF + 0.05, sill - 0.03, sill, IN_SILL_PROUD]]
		for p: Array in pieces:
			var f := in_face - outward * float(p[4])
			var lo := Vector3(float(p[0]), float(p[2]), minf(in_face, f)) if along_x else Vector3(minf(in_face, f), float(p[2]), float(p[0]))
			var hi := Vector3(float(p[1]), float(p[3]), maxf(in_face, f)) if along_x else Vector3(maxf(in_face, f), float(p[3]), float(p[1]))
			var box := AABB(lo, hi - lo)
			var clear := true
			for k: AABB in keep:
				if k.intersects(box):
					clear = false
					break
			if clear:
				board.call(inside, "trim", float(p[0]), float(p[1]), float(p[2]), float(p[3]), in_face, -outward * float(p[4]))
	return {"out": out, "in": inside}

## homes_dress.gd keep_out for a storey, less its window fronts (and with the stairs' shafts on every storey they cross).
static func _keep_out(fixture: House, level: int) -> Array[AABB]:
	var all := HomesDress.keep_out(fixture, level)
	var fronts: Array[AABB] = []
	var base := float(level) * House.HEIGHT
	var bounds := Rect2(fixture.floor_bounds.position.x, 0.0, fixture.floor_bounds.size.x, fixture.floor_bounds.size.y)
	for win: Dictionary in (fixture.plan.storeys[level] as Dictionary).windows:
		var r := Homes._window_front(win, bounds)
		fronts.append(AABB(Vector3(r.position.x, base, r.position.y), Vector3(r.size.x, House.HEIGHT, r.size.y)))
	var out: Array[AABB] = []
	for box: AABB in all:
		var front := false
		for f: AABB in fronts:
			if f.is_equal_approx(box):
				front = true
		if not front:
			out.append(box)
	return out

## Draws a home's dressing under its root (view.gd _build_home): one node outside, one inside, each a mesh per material.
static func build(root: Node3D, fixture: House, site: Dictionary, colors: Dictionary) -> void:
	if not enabled or not fixture.homes():
		return
	var made := dress(fixture, site)
	for side: String in ["out", "in"]:
		var batch: WardSkin.Batch = made[side]
		if batch.tools.is_empty():
			continue
		var node := batch.commit(root, "HomeOutside" if side == "out" else "HomeInside", colors)
		node.add_to_group(GROUP)
		for mesh: Node in node.get_children():
			mesh.add_to_group(GROUP)
			if side == "in":
				# Inside pieces are small: drawn only near, as the homes' own furniture (homes_dress.gd FAR).
				(mesh as MeshInstance3D).visibility_range_end = HomesDress.FAR
				# Boards 2 cm proud: their shadows would only be flicker on the wall.
				(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
