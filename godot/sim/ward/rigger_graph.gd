# RR1: the Rigger's surface graph. Where his body can be in the Hanging Ward and how he gets from one place to another,
# built from the floor's layout (sim/ward/layout.gd), its houses (sim/ward/house.gd) and its walkway spans (the same
# path points sim/ward/footing.gd walks), so it is the same on the host and on every screen for a seed, and follows the
# layout whatever the layout generator makes: nothing here names a coordinate of the Ward.
#
# His body is a set of spheres in the figure's own frame (assets/ward/rigger_v2.glb, measured in its "hang" pose):
# origin the abdomen's centre, +Y away from the surface he holds (his back), +Z forward (his torso and arm). His leg tips
# hold a surface STAND metres along -Y; the tips themselves are not in the volume (they touch what he grips).
#
# Nodes are poses (a centre and an orientation) on every surface his body fits against:
#   - the outer walls of every house (across its windows and doors), its roof and its underside, and every edge
#     between those (arcs at 30 and 60 degrees, so he rolls over an eave or under a sill);
#   - the gallery decks around each house: their tops, outer sides and undersides;
#   - the walkways and the drawbridge (always, raised or lowered, so the graph never changes with the winch): their
#     tops, sides and undersides;
#   - the four taut lines at each gallery's corners, from his lair below up past the roof;
#   - his lair, below the lowest house, joined to the foot of every house's lines;
#   - reach poses: for every opening of a house his arm can enter by (the front door and each ground-floor window),
#     the poses whose wrist is exactly at the arm's shoulder outside that opening (sim/ward/house.gd openings).
# A pose is kept only when no sphere of the body touches any solid (house, roof cap, chimney, gallery deck, walkway
# span with its rails, bridge, lift car, line). An edge joins two poses within EDGE_R when the body sweeps clear between
# them: proved without sampling by each sphere's clearance at both ends (a sphere's distance to a box changes by at most
# the distance it moves; when the clearances at both ends add up to at least the length of its path, no point between
# can touch), and halved until it is (or a piece is shorter than a centimetre and still touching, then the edge is not
# made). Only the part of the graph joined to the lair is kept.
#
# Its cost: about a second to build on the host once per Ward (tests/prop_rigger_graph.gd prints it).
extends RefCounted

const House = preload("res://sim/ward/house.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Footing = preload("res://sim/ward/footing.gd")

## The body (figure frame), [offset, radius]: the abdomen; the torso, head and lamp; the folded arm to the wrist; and,
## per leg, the knee (half way out, raised as his legs arch). His lower legs bend to their holds (the view sets each
## foot on the surface), so they are not part of the solid.
const BODY := [
	[Vector3(0.0, 0.15, -0.2), 2.1],
	[Vector3(0.0, 1.0, 2.2), 0.7], [Vector3(0.0, 2.3, 2.4), 0.65], [Vector3(0.0, 3.4, 2.4), 0.55], [Vector3(0.03, 4.1, 3.3), 0.2],
	[Vector3(0.5, 2.55, 3.7), 0.25], [Vector3(0.79, 2.48, 4.97), 0.15],
	[Vector3(2.5, 0.25, 3.7), 0.4], [Vector3(2.4, 0.4, 2.75), 0.4], [Vector3(2.9, 0.4, 1.7), 0.4], [Vector3(2.4, 0.9, -0.95), 0.4],
	[Vector3(-2.5, 0.25, 3.7), 0.4], [Vector3(-2.4, 0.4, 2.75), 0.4], [Vector3(-2.85, 0.4, 1.7), 0.4], [Vector3(-2.3, 0.9, -0.8), 0.4],
]
## His wrist and head in the same frame (client/ward/view.gd RIGGER_WRIST_V2; the rig's head bone).
const WRIST := Vector3(0.788, 2.484, 4.965)
const HEAD := Vector3(0.01, 3.36, 2.25)
## AV7C: his arm's shoulder in the same frame (the rig's arm_shoulder bone as he hangs), and the body it reaches for out
## of doors: the middle of a player's chest over their feet, and how far from it their body begins.
const SHOULDER := Vector3(0.2, 2.6, 2.4)
const TORSO := 1.25
const TORSO_ROUND := 0.28
## How far his centre stands off a surface his legs hold.
const STAND := 2.8
## Spacing of poses over a face, and the farthest two poses an edge may join.
const GRID := 2.3
const EDGE_R := 3.6
## Edges to and from his lines and his reach poses may be longer and turn more (they stand off the houses).
const EDGE_R_LONG := 5.5
## And to a reach pose, from the surfaces near the opening.
const EDGE_R_REACH := 7.0
const EDGE_TURN_LONG := deg_to_rad(120.0)
## Two poses turned further apart than this are never joined directly (an eave is rounded by the arcs between).
const EDGE_TURN := deg_to_rad(80.0)
## Clearance every sphere keeps from every solid.
const MARGIN := 0.05
## Clearances are kept up to this (a solid farther than this from a sphere does not matter to any edge).
const CLEAR_CAP := 3.0
## The longest the body reaches from its centre (any sphere's offset plus radius).
const BODY_REACH := 5.9
## His lines: how far below and above a gallery's deck they run (client/ward/view.gd draws them 18 m down, 25 up), and
## the spacing of his holds on them.
const LINE_DOWN := 18.0
const LINE_UP := 25.0
const LINE_STEP := 3.0
## His lair: this far below the lowest house's deck (below the end of every line, with his whole body).
const LAIR_DEPTH := 26.0

## What a pose is on. The surfaces' speeds are live settings (sim/ward/state.gd).
enum { LAIR, LINE, WALL, ROOF, UNDER, DECK, REACH }
const KIND_NAMES := ["lair", "line", "wall", "roof", "under", "deck", "reach"]

## Solids: oriented boxes. centre, axes (orthonormal), half extents, bounding radius, and what they are.
var ob_o := PackedVector3Array()
var ob_b: Array[Basis] = []
var ob_h := PackedVector3Array()
## The same axes, packed (the distance test reads these).
var ob_x := PackedVector3Array()
var ob_y := PackedVector3Array()
var ob_z := PackedVector3Array()
var ob_r := PackedFloat32Array()
## [kind, house or bridge index]: kind is "house", "chimney", "gallery", "span", "joint", "lift", "line".
var ob_what: Array = []

## Poses.
var pos := PackedVector3Array()
var rot: Array[Quaternion] = []
var kind := PackedByteArray()
## The house a pose belongs to (-1 none), and the walkway/bridge index of a span pose (-1 none).
var house_of := PackedInt32Array()
var bridge_of := PackedInt32Array()
## The corner of a line pose (its house's line, client/ward/view.gd's order), -1 for others.
var corner_of := PackedInt32Array()
var clear: Array[PackedFloat32Array] = []
var adj: Array[PackedInt32Array] = []
## His home in the lair: the lair pose below the lowest house's first line. Every line has its own lair pose straight
## below it, and the lair poses are joined to one another (his web, far below the houses).
var lair := -1
var lair_nodes := PackedInt32Array()
## Per house: [{opening: Dictionary (house.gd openings), node: int, shoulder: Vector3 (world)}], every opening with a
## reach pose joined to the lair. The opening keeps its index in the house's openings.
var reach: Array = []
## Per house: [corner][holds], the line poses, bottom first.
var lines: Array = []
var build_ms := 0
var layout: Dictionary
var houses: Array[House]

## The Ward's solids only, no poses or edges (a screen's: client/ward/rigger_feet.gd finds his holds on them). Cheap.
static func solids_only(layout_: Dictionary, houses_: Array[House], lift_door: Vector3) -> RefCounted:
	var g: RefCounted = load("res://sim/ward/rigger_graph.gd").new()
	g.layout = layout_
	g.houses = houses_
	g._solids(lift_door)
	return g

static func build(layout_: Dictionary, houses_: Array[House], lift_door: Vector3) -> RefCounted:
	var g: RefCounted = load("res://sim/ward/rigger_graph.gd").new()
	g._build(layout_, houses_, lift_door)
	return g

func _build(layout_: Dictionary, houses_: Array[House], lift_door: Vector3) -> void:
	begin(layout_, houses_, lift_door)
	advance(-1)

## The build in pieces (the host does a few milliseconds of it a tick, net/host.gd _prebuild_roam, so no tick waits for
## it): begin, then advance until it says it is done. LOAD2: every piece is one small step (one pose tried, one edge
## tried, one reach turn tried, one pose of the lair search), and the steps are the same whatever the budget, in the same
## order, so the graph is the same as one built at once and no call runs much past its budget.
func begin(layout_: Dictionary, houses_: Array[House], lift_door: Vector3) -> void:
	layout = layout_
	houses = houses_
	_solids(lift_door)
	_stage = 0
	_cursor = 0
	_spent_us = 0
	_queue = []
	_queue_i = 0
	_holds = PackedInt32Array()
	_per_corner = []
	_r_phase = R_HOUSE
	_pairs = PackedInt32Array()
	_stack = PackedInt32Array()
	units = 0

var _stage := -1
var _cursor := 0
var _cells := {}
var _spent_us := 0
## LOAD2: the build's steps done so far.
var units := 0
## FIX41: the build's work so far, counted the same on every machine: one for each solid a point is measured against
## (a pose's spheres against the solids near it, a sweep's midpoint, the solids near a point found). The host asks for
## at least ROAM_BUILD_MIN_WORK of it a call (net/host.gd) as well as its few milliseconds, so a slow machine still
## finishes the graph in a bounded number of calls.
var work := 0
## LOAD2: the costly operations done so far, counted where they are done whatever step does them: the solids near a
## point found (every pose tried, every reach turn tried), an edge tried, a pose of the lair search. A step does at most
## two (tests/test_rigger_graph_steps.gd), so no call runs much past its budget on any machine.
var ops := 0

## Whether the build is finished.
func done() -> bool:
	return _stage == 6

## SPD2: the Ward may begin while the graph is still being built (net/host.gd): his lair is known once every pose on the
## lines is tried, and he lies there until he first hears somebody. What needs the edges or the reach poses asks for the
## whole graph first, which builds what is left at once: the same graph, whenever it is asked for.
func lair_known() -> bool:
	return _stage >= 2 or _stage < 0

func whole() -> void:
	if _stage >= 0 and _stage < 6:
		advance(-1)

## Builds steps for about `budget_usec` microseconds (a negative budget: to the end), at least one step a call, and
## (FIX41) at least `min_work` of work (counted the same on every machine) before the time may stop it; with
## `max_steps` above 0, also stops after that many steps (tests: a bound that does not depend on the machine). True
## when it is finished.
func advance(budget_usec: int, max_steps := 0, min_work := 0) -> bool:
	var started := Time.get_ticks_usec()
	var first := units
	var first_work := work
	while _stage < 6:
		_step()
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec and work - first_work >= min_work:
			break
		if max_steps > 0 and units - first >= max_steps:
			break
	_spent_us += Time.get_ticks_usec() - started
	build_ms = _spent_us / 1000
	return _stage == 6

## One step of the build: each stage keeps its place (a queue of poses to try, a cursor, the reach search's phase), so it
## can stop after any step and carry on at the next call.
func _step() -> void:
	units += 1
	match _stage:
		0:
			# Poses over every solid's faces and edges: the solid's candidates made (cheap), then one tried a step.
			if _queue_i < _queue.size():
				var c: Array = _queue[_queue_i]
				_queue_i += 1
				_add(c[0], c[1], c[2], c[3], c[4])
			elif _cursor < ob_o.size():
				_queue = _solid_poses(_cursor)
				_queue_i = 0
				_cursor += 1
			else:
				_queue = _line_candidates()
				_queue_i = 0
				_stage = 1
		1:
			if _queue_i < _queue.size():
				_line_step(_queue[_queue_i])
				_queue_i += 1
			else:
				_queue = []
				_stage = 2
				_cursor = 0
				_r_phase = R_HOUSE
		2:
			if _reach_step():
				_edges_begin()
				_stage = 3
				_cursor = 0
				_pairs = PackedInt32Array()
				_queue_i = 0
		3:
			# Edges from each pose: its candidates gathered (cheap), then one tried a step.
			if _queue_i < _pairs.size():
				var j := _pairs[_queue_i]
				_queue_i += 1
				if _try(_cursor - 1, j):
					_link(_cursor - 1, j)
			elif _cursor < pos.size():
				_pairs = _edge_candidates(_cursor)
				_queue_i = 0
				_cursor += 1
			else:
				_pairs = _end_pairs()
				_queue_i = 0
				_stage = 4
		4:
			# The lair poses to one another, then each line's holds to the next: one pair a step.
			if _queue_i < _pairs.size():
				var a := _pairs[_queue_i]
				var b := _pairs[_queue_i + 1]
				var line_pair := _pairs[_queue_i + 2] == 1
				_queue_i += 3
				if line_pair and adj[b].has(a):
					return
				if _try(a, b):
					_link(a, b)
			else:
				_pairs = PackedInt32Array()
				_keep_begin()
				_stage = 5
		5:
			if _keep_step():
				_stage = 6

## The build's own measure: milliseconds to place the poses, edges tried.
var poses_ms := 0
## Tools: print the build's progress.
static var verbose := false
var tries := 0

# ---------------------------------------------------------------------------------------------
# Solids, from the layout.

func _box(centre: Vector3, axes: Basis, half: Vector3, what: Array) -> int:
	ob_o.append(centre)
	ob_b.append(axes)
	ob_x.append(axes.x)
	ob_y.append(axes.y)
	ob_z.append(axes.z)
	ob_h.append(half)
	ob_r.append(half.length())
	ob_what.append(what)
	return ob_o.size() - 1

## A house's frame (its local x across, y up, z into the house from the front wall) as world axes.
static func house_axes(h: House) -> Basis:
	var o := h.to_world(Vector3.ZERO)
	return Basis(h.to_world(Vector3.RIGHT) - o, h.to_world(Vector3.UP) - o, h.to_world(Vector3.BACK) - o)

## The roof cap's top above the house's floor (client/ward/view.gd _dress_house: the slab and the two pitched panels).
static func roof_top(h: House) -> float:
	return House.HEIGHT * float(h.storeys.size() - 1) + 0.85

## Spans of every walkway and of the bridge: [from, to, joint at to, bridge index].
func spans() -> Array:
	var out := []
	for b: int in layout.bridges.size():
		var path: Array = layout.bridges[b].path
		for i in range(1, path.size()):
			out.append([Footing.path_point(path[i - 1]), Footing.path_point(path[i]), i < path.size() - 1, b])
	return out

static func span_axes(from: Vector3, to: Vector3) -> Basis:
	var z := (to - from).normalized()
	var x := Vector3.UP.cross(z).normalized()
	return Basis(x, z.cross(x), z)

func _solids(lift_door: Vector3) -> void:
	for i in houses.size():
		var h := houses[i]
		var site: Dictionary = layout.houses[i]
		var axes := house_axes(h)
		var half := h.floor_bounds.size.x * 0.5
		var depth := h.floor_bounds.size.y
		var top := roof_top(h)
		# The house with its roof: the cap's footprint (it overhangs the walls), floor slab to the roof's top.
		var hx := half + 0.2
		var z0 := -0.24
		var z1 := depth + 0.24
		var local := Vector3(0.0, (top - 0.14) * 0.5, (z0 + z1) * 0.5)
		_box(h.to_world(local), axes, Vector3(hx, (top + 0.14) * 0.5, (z1 - z0) * 0.5), ["house", i])
		# The chimney (client/ward/view.gd _dress_house).
		var roof_y := House.HEIGHT * float(h.storeys.size() - 1)
		_box(h.to_world(Vector3(-h.floor_bounds.size.x * 0.28, roof_y + 0.6, depth * 0.5 - 0.61)), axes, Vector3(0.25, 0.5, 0.25), ["chimney", i])
		# The gallery deck all round (world axes, as the view lays it).
		var deck_y := float(site.z) + 0.15
		var across := float(site.w) + Layout.GALLERY * 2.0
		var deep := float(site.d) + Layout.GALLERY * 2.0
		_box(Vector3(float(site.x), deck_y - 0.12, float(site.y)), Basis.IDENTITY, Vector3(across * 0.5, 0.12, deep * 0.5), ["gallery", i])
		# The four taut lines at its corners.
		for c in 4:
			var corner := _corner(i, c)
			_box(Vector3(corner.x, deck_y + (LINE_UP - LINE_DOWN) * 0.5, corner.z), Basis.IDENTITY, Vector3(0.05, (LINE_UP + LINE_DOWN) * 0.5, 0.05), ["line", i])
	for s: Array in spans():
		var from: Vector3 = s[0]
		var to: Vector3 = s[1]
		var axes := span_axes(from, to)
		# The deck (0.22 under the walking line) and its rails (to 0.94 over it), as client/ward/view.gd _build_bridge.
		_box((from + to) * 0.5 + axes.y * 0.36, axes, Vector3(0.8, 0.58, from.distance_to(to) * 0.5 + 0.06), ["span", int(s[3])])
		if s[2]:
			_box(to + Vector3.UP * 0.36, Basis.IDENTITY, Vector3(Footing.JOINT_WIDTH * 0.5, 0.58, Footing.JOINT_WIDTH * 0.5), ["joint", int(s[3])])
	# The lift car beside the parlour (client/ward/view.gd _build_lift: it runs back along -z from the doorway).
	_box(lift_door + Vector3(0.0, 1.05, -1.5), Basis.IDENTITY, Vector3(0.8, 1.3, 1.62), ["lift", 0])

## A gallery corner's line (world, at deck height): corner c of house i in the order client/ward/view.gd builds its lines
## (x outer, z inner: 0 is -x -z, 1 -x +z, 2 +x -z, 3 +x +z).
func _corner(i: int, c: int) -> Vector3:
	var site: Dictionary = layout.houses[i]
	var across := float(site.w) + Layout.GALLERY * 2.0
	var deep := float(site.d) + Layout.GALLERY * 2.0
	var sx := -1.0 if c < 2 else 1.0
	var sz := -1.0 if c % 2 == 0 else 1.0
	return Vector3(float(site.x) + sx * (across * 0.5 - 0.13), float(site.z) + 0.15, float(site.y) + sz * (deep * 0.5 - 0.13))

# ---------------------------------------------------------------------------------------------
# Distances.

## Signed distance from a point to solid k (negative inside).
func box_distance(k: int, p: Vector3) -> float:
	var q := ((p - ob_o[k]) * ob_b[k]).abs() - ob_h[k]
	var e := maxf(q.x, maxf(q.y, q.z))
	return e if e <= 0.0 else q.max(Vector3.ZERO).length()

# SPD2: the loops below measure the same distance as box_distance, written out where it is needed (a call each cost more
# than the measuring), and leave a solid out as soon as its nearest face alone shows that it changes nothing (NEAR_ENOUGH
# more than rounding could be). Every number they give is box_distance's, to the last bit.
const NEAR_ENOUGH := 0.001

## The solids that can matter to a body centred at `c` or moving up to `extra` from it (within BODY_REACH +
## CLEAR_CAP + `extra` of it; a solid farther off is more than CLEAR_CAP from every sphere, so leaving it out never
## overstates a clearance).
func near_solids(c: Vector3, extra := 0.0) -> PackedInt32Array:
	ops += 1
	work += ob_o.size()
	return _within(c, BODY_REACH + CLEAR_CAP + extra)

## The solids within `reach` of a point.
func _within(c: Vector3, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in ob_o.size():
		if c.distance_to(ob_o[k]) - ob_r[k] <= reach and box_distance(k, c) <= reach:
			out.append(k)
	return out

## Each sphere's clearance (distance to the nearest solid less its radius and MARGIN, at most CLEAR_CAP) for a body
## at `c` turned by `q`. `among` are the solids to consider (near_solids).
func clearances(c: Vector3, q: Quaternion, among: PackedInt32Array) -> PackedFloat32Array:
	work += BODY.size() * among.size()
	var out := PackedFloat32Array()
	out.resize(BODY.size())
	var b := Basis(q)
	for s in BODY.size():
		out[s] = _room(c + b * BODY_AT[s], BODY_RADIUS[s], among)
	return out

## One sphere's clearance (clearances).
func _room(p: Vector3, radius: float, among: PackedInt32Array) -> float:
	var best := CLEAR_CAP
	for k in among:
		var q := ((p - ob_o[k]) * ob_b[k]).abs() - ob_h[k]
		var e := maxf(q.x, maxf(q.y, q.z))
		if e - radius - MARGIN < best + NEAR_ENOUGH:
			best = minf(best, (e if e <= 0.0 else q.max(Vector3.ZERO).length()) - radius - MARGIN)
	return best

## The least of the clearances of a body at `c` over `_r_near`, its spheres at `body` from `first` on: min_of(clearances).
func _least_room(c: Vector3, body: PackedVector3Array, first: int) -> float:
	work += BODY.size() * _r_near.size()
	var best := CLEAR_CAP
	for k in _r_near:
		var o := ob_o[k]
		var b := ob_b[k]
		var h := ob_h[k]
		var whole := maxf(0.0, (((c - o) * b).abs() - h).max(Vector3.ZERO).length() - NEAR_ENOUGH)
		if whole - BODY_REACH - MARGIN >= best:
			continue
		for s in BODY.size():
			if whole - BODY_FAR[s] >= best:
				continue
			var q := ((c + body[first + s] - o) * b).abs() - h
			var e := maxf(q.x, maxf(q.y, q.z))
			if e - BODY_RADIUS[s] - MARGIN < best + NEAR_ENOUGH:
				best = minf(best, (e if e <= 0.0 else q.max(Vector3.ZERO).length()) - BODY_RADIUS[s] - MARGIN)
	# As the clearances are kept (32 bits).
	return PackedFloat32Array([best])[0]

## Whether no sphere of a body at `c` turned by `q` touches any of `among` (stops at the first that does).
func quick_clear(c: Vector3, q: Quaternion, among: PackedInt32Array) -> bool:
	work += BODY.size() * among.size()
	var b := Basis(q)
	for s in BODY.size():
		if _touches(c + b * BODY_AT[s], BODY_MARGIN[s], among):
			return false
	return true

## Whether a sphere touches any of `among`.
func _touches(p: Vector3, r: float, among: PackedInt32Array) -> bool:
	for k in among:
		var q := ((p - ob_o[k]) * ob_b[k]).abs() - ob_h[k]
		var e := maxf(q.x, maxf(q.y, q.z))
		if e <= r + NEAR_ENOUGH and (e if e <= 0.0 else q.max(Vector3.ZERO).length()) <= r:
			return true
	return false

## Whether a segment of radius `r` touches no solid (sampled every 5 cm; for his arm's short run outside an opening).
func segment_clear(a: Vector3, b: Vector3, r: float) -> bool:
	var among := near_solids(a, a.distance_to(b))
	var steps := maxi(1, ceili(a.distance_to(b) / 0.05))
	work += (steps + 1) * among.size()
	for i in steps + 1:
		if _touches(a.lerp(b, float(i) / steps), r, among):
			return false
	return true

## AV7C: the solids that can stand between his shoulder and a player's torso no more than `within` from it: houses,
## chimneys, decks, walkways with their rails and the lift; not a taut line (10 cm thick: the arm goes past it), nor a
## screen's own shaft posts (client/ward/view.gd add_shaft_holds; the host has none), nor the drawbridge while it is up.
func between(torso: Vector3, within: float, bridge_down: bool) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in ob_o.size():
		if ob_o[k].distance_to(torso) - ob_r[k] > within:
			continue
		var what: Array = ob_what[k]
		if what[0] in ["line", "shaft"]:
			continue
		if not bridge_down and what[0] in ["span", "joint"] and layout.bridges[int(what[1])].kind == "winch":
			continue
		out.append(k)
	return out

## AV7C: how far his shoulder is from a player's torso for a body at `c` turned by `q`, or INF when that is over `within`
## or one of `among` (between) stands on the straight line from it to their body.
func arm_way(c: Vector3, q: Quaternion, torso: Vector3, within: float, among: PackedInt32Array) -> float:
	var a := c + Basis(q) * SHOULDER
	var far := a.distance_to(torso)
	if far > within:
		return INF
	var run := (torso - a) * (maxf(0.0, far - TORSO_ROUND) / maxf(far, 1e-6))
	for k in among:
		var o := (a - ob_o[k]) * ob_b[k]
		var v := run * ob_b[k]
		var h := ob_h[k]
		var enter := 0.0
		var leave := 1.0
		for axis in 3:
			if absf(v[axis]) < 1e-9:
				if absf(o[axis]) > h[axis]:
					leave = -1.0
				continue
			var t1 := (-h[axis] - o[axis]) / v[axis]
			var t2 := (h[axis] - o[axis]) / v[axis]
			enter = maxf(enter, minf(t1, t2))
			leave = minf(leave, maxf(t1, t2))
		if enter <= leave:
			return INF
	return far

static func min_of(values: PackedFloat32Array) -> float:
	var m := INF
	for v in values:
		m = minf(m, v)
	return m

## Whether a body at `c` turned by `q` touches nothing (every sphere at least MARGIN clear).
func pose_clear(c: Vector3, q: Quaternion) -> bool:
	return min_of(clearances(c, q, near_solids(c))) > 0.0

## The longest any sphere's centre travels from pose a to pose b (centre's straight move plus the turn).
static func sphere_paths(a: Vector3, qa: Quaternion, b: Vector3, qb: Quaternion) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(BODY.size())
	var move := a.distance_to(b)
	var turn := qa.angle_to(qb)
	for s in BODY.size():
		out[s] = move + turn * (BODY[s][0] as Vector3).length()
	return out

## Whether the body sweeps clear from pose a to pose b (the clearances at both ends given), halving as needed.
func sweep_clear(a: Vector3, qa: Quaternion, ca: PackedFloat32Array, b: Vector3, qb: Quaternion, cb: PackedFloat32Array, among: PackedInt32Array, depth := 0) -> bool:
	if among.is_empty():
		return true
	var all := PackedInt32Array()
	for s in BODY.size():
		all.append(s)
	return _sweep(a, qa, ca, b, qb, cb, among, all, depth)

## The sweep for the spheres `which` only (a sphere whose bound holds over a piece holds over every part of it, so the
## halves need only those that did not).
func _sweep(a: Vector3, qa: Quaternion, ca: PackedFloat32Array, b: Vector3, qb: Quaternion, cb: PackedFloat32Array, among: PackedInt32Array, which: PackedInt32Array, depth: int) -> bool:
	# FIX41: each piece's own reckoning, as work too (a sweep of many short pieces costs more than its solids measured).
	work += 2 * BODY.size()
	var move := a.distance_to(b)
	var turn := qa.angle_to(qb)
	var failing := PackedInt32Array()
	for s in which:
		if ca[s] + cb[s] < move + turn * BODY_LENGTH[s]:
			failing.append(s)
	if failing.is_empty():
		return true
	sweeps += 1
	if depth > 10 or move + turn * BODY_REACH < 0.02:
		return false
	var m := a.lerp(b, 0.5)
	var qm := qa.slerp(qb, 0.5)
	var cm := PackedFloat32Array()
	cm.resize(BODY.size())
	var basis := Basis(qm)
	work += failing.size() * among.size()
	for s in failing:
		var p: Vector3 = m + basis * BODY_AT[s]
		var best := CLEAR_CAP
		var r := BODY_MARGIN[s]
		for k in among:
			var q := ((p - ob_o[k]) * ob_b[k]).abs() - ob_h[k]
			var e := maxf(q.x, maxf(q.y, q.z))
			if e - r < best + NEAR_ENOUGH:
				best = minf(best, (e if e <= 0.0 else q.max(Vector3.ZERO).length()) - r)
		if best <= 0.0:
			return false
		cm[s] = best
	return _sweep(a, qa, ca, m, qm, cm, among, failing, depth + 1) and _sweep(m, qm, cm, b, qb, cb, among, failing, depth + 1)

## How far each sphere's centre is from the body's centre.
static var BODY_LENGTH: PackedFloat32Array = _lengths()

## The body's spheres (BODY), packed: where, how big, and how big with MARGIN.
static var BODY_AT: PackedVector3Array = BODY.map(func(s: Array) -> Vector3: return s[0])
static var BODY_RADIUS: PackedFloat64Array = BODY.map(func(s: Array) -> float: return float(s[1]))
## How far each reaches from the body's centre, with MARGIN.
static var BODY_FAR: PackedFloat64Array = BODY.map(func(s: Array) -> float: return (s[0] as Vector3).length() + float(s[1]) + MARGIN)
static var BODY_MARGIN: PackedFloat64Array = BODY.map(func(s: Array) -> float: return float(s[1]) + MARGIN)

static func _lengths() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s: Array in BODY:
		out.append((s[0] as Vector3).length())
	return out

# ---------------------------------------------------------------------------------------------
# Poses.

## A body pose: back along `up`, facing `forward` (made perpendicular to up).
static func pose_basis(up: Vector3, forward: Vector3) -> Quaternion:
	var y := up.normalized()
	var z := (forward - y * forward.dot(y))
	if z.length() < 1e-4:
		z = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
		if z.length() < 1e-4:
			z = Vector3.RIGHT
	z = z.normalized()
	var x := y.cross(z)
	return Basis(x, y, z).get_rotation_quaternion()

func _add(c: Vector3, q: Quaternion, k: int, house: int, bridge: int, corner := -1) -> int:
	var among := near_solids(c, EDGE_R_REACH)
	if not quick_clear(c, q, among):
		return -1
	var cl := clearances(c, q, among)
	if min_of(cl) <= 0.0:
		return -1
	pos.append(c)
	rot.append(q)
	kind.append(k)
	house_of.append(house)
	bridge_of.append(bridge)
	corner_of.append(corner)
	clear.append(cl)
	_near.append(among)
	return pos.size() - 1

## Per pose: the solids within reach of any edge from it (near_solids with EDGE_R).
var _near: Array[PackedInt32Array] = []
## Tests and the build's note: how many sweep pieces were checked.
var sweeps := 0

## A forward for a surface of normal n at `at` on a solid centred at `centre`: up the face (and so over an eave or under a
## sill: the way up along the surface) while the face is not flat; on a flat top or underside, towards the solid's
## middle (the way he came over its edge) for a house or a gallery, along `along` (the long axis) for a walkway.
static func surface_forward(n: Vector3, along: Vector3, at: Vector3, centre: Vector3, radial: bool) -> Vector3:
	if absf(n.y) < 0.97:
		return Vector3.UP
	var inward := Vector3(centre.x - at.x, 0.0, centre.z - at.z)
	if radial and inward.length() > 0.5:
		return inward
	return along

## The candidate poses of solid k, in the order they are tried: [centre, turn, kind, house, bridge] each (_add).
func _solid_poses(k: int) -> Array:
	var what: Array = ob_what[k]
	var out := []
	match what[0]:
		"house":
			_face_poses(out, k, [true, true, true, true, true, true], int(what[1]), -1, false)
		"gallery":
			_face_poses(out, k, [true, true, true, true, true, true], int(what[1]), -1, true)
		"span":
			# Not on its ends: they meet a gallery or a joint.
			_face_poses(out, k, [true, true, true, true, false, false], -1, int(what[1]), true)
	return out

## Poses over the faces of solid k (faces +x -x +y -y +z -z as `faces` allows) and over the edges between two allowed
## faces (arcs at 30 and 60 degrees), appended to `out` as candidates.
func _face_poses(out: Array, k: int, faces: Array, house: int, bridge: int, deck: bool) -> void:
	var b := ob_b[k]
	var h := ob_h[k]
	var axes := [b.x, b.y, b.z]
	var halves := [h.x, h.y, h.z]
	var long_axis: Vector3 = b.x if h.x >= h.z else b.z
	for f in 6:
		if not faces[f]:
			continue
		var a := f / 2
		var sign := 1.0 if f % 2 == 0 else -1.0
		var n: Vector3 = axes[a] * sign
		var t1 := (a + 1) % 3
		var t2 := (a + 2) % 3
		var c0: Vector3 = ob_o[k] + n * float(halves[a])
		for u in _grid(float(halves[t1])):
			for v in _grid(float(halves[t2])):
				var p: Vector3 = c0 + axes[t1] * u + axes[t2] * v
				out.append([p + n * STAND, pose_basis(n, surface_forward(n, long_axis, p, ob_o[k], bridge < 0)), _surface_kind(n, deck), house, bridge])
	# Edges: two faces on different axes.
	for f in 6:
		for g in range(f + 1, 6):
			if f / 2 == g / 2 or not faces[f] or not faces[g]:
				continue
			var a1 := f / 2
			var a2 := g / 2
			var n1: Vector3 = axes[a1] * (1.0 if f % 2 == 0 else -1.0)
			var n2: Vector3 = axes[a2] * (1.0 if g % 2 == 0 else -1.0)
			var t := 3 - a1 - a2
			var e0: Vector3 = ob_o[k] + n1 * float(halves[a1]) + n2 * float(halves[a2])
			for w in _grid(float(halves[t])):
				var p: Vector3 = e0 + axes[t] * w
				for frac: float in [1.0 / 3.0, 2.0 / 3.0]:
					var n := n1.slerp(n2, frac).normalized()
					out.append([p + n * STAND, pose_basis(n, surface_forward(n, long_axis, p, ob_o[k], bridge < 0)), _surface_kind(n, deck), house, bridge])

static func _grid(half: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := maxi(1, ceili(half * 2.0 / GRID))
	for i in count:
		out.append(-half + (float(i) + 0.5) * half * 2.0 / count)
	return out

static func _surface_kind(n: Vector3, deck: bool) -> int:
	if n.y < -0.7:
		return UNDER
	if deck:
		return DECK
	return ROOF if n.y > 0.7 else WALL

## The line and lair poses in the order they are tried: [centre, turn, kind, house, corner, is the lair pose, last of its
## corner, last of its house] each (_line_step).
func _line_candidates() -> Array:
	var cands := []
	var lowest := INF
	_lair_house = 0
	for i in houses.size():
		if float(layout.houses[i].z) < lowest:
			lowest = float(layout.houses[i].z)
			_lair_house = i
	var lair_y := lowest + 0.15 - LAIR_DEPTH
	for i in houses.size():
		var deck_y := float(layout.houses[i].z) + 0.15
		var top := houses[i].to_world(Vector3.UP * roof_top(houses[i])).y
		for c in 4:
			var corner := _corner(i, c)
			var centre := Vector3(float(layout.houses[i].x), 0.0, float(layout.houses[i].y))
			var out := Vector3(corner.x - centre.x, 0.0, corner.z - centre.z).normalized()
			cands.append([Vector3(corner.x, lair_y, corner.z) + out * STAND, pose_basis(out, Vector3.UP), LAIR, i, c, true, false, false])
			var y := deck_y - LINE_DOWN + LINE_STEP
			while y <= top + LINE_STEP:
				var at := Vector3(corner.x, y, corner.z) + out * STAND
				cands.append([at, pose_basis(out, Vector3.UP), LINE, i, c, false, false, false])
				y += LINE_STEP
			cands[cands.size() - 1][6] = true
		cands[cands.size() - 1][7] = true
	return cands

## One line or lair pose tried, and kept in its corner's holds (bottom first); a corner's holds go to its house's list,
## a house's list to `lines`, after their last pose.
func _line_step(cand: Array) -> void:
	var i: int = cand[3]
	var node := _add(cand[0], cand[1], cand[2], i, -1, cand[4])
	if node >= 0:
		if cand[5]:
			lair_nodes.append(node)
			if lair < 0 and i == _lair_house:
				lair = node
		_holds.append(node)
	if cand[6]:
		_per_corner.append(_holds)
		_holds = PackedInt32Array()
	if cand[7]:
		lines.append(_per_corner)
		_per_corner = []

var _queue: Array = []
var _queue_i := 0
var _lair_house := 0
var _holds := PackedInt32Array()
var _per_corner: Array = []

## The poses that put his wrist on the arm's shoulder outside an opening: facing the opening, turned up to 60 degrees
## either way and leaning forward or back, as his body fits.
const REACH_YAWS := [0.0, -30.0, 30.0, -60.0, 60.0, -90.0, 90.0]
const REACH_PITCHES := [0.0, 25.0, 40.0, 55.0, 70.0]
const REACH_ROLLS := [0.0, -25.0, 25.0, -50.0, 50.0, -90.0, 90.0]
## His wrist at the arm's shoulder, or this far further out and up (the arm drawn from wrist to shoulder).
const REACH_SLACK := [Vector2(0.0, 0.0), Vector2(0.8, 0.6)]
## How many of an opening's reach poses are kept: the clearest.
const REACH_KEEP := 10
const REACH_SPREAD := 1.2
var _reach_candidates: Array = []

## The reach search in steps (LOAD2): per house, per opening, per slack, every turn tried one a step (REACH_YAWS, then
## REACH_PITCHES, then REACH_ROLLS, innermost last), the found sorted once per slack, then the clearest kept one a step.
## True once every house is done.
enum { R_HOUSE, R_OPEN, R_SLACK, R_TRY, R_KEEP }
var _r_phase := R_HOUSE
var _r_axes := Basis()
var _r_openings: Array = []
var _r_op := 0
var _r_per: Array = []
var _r_shoulder := Vector3.ZERO
var _r_inward := Vector3.ZERO
var _r_wrist := Vector3.ZERO
var _r_slack := 0
var _r_try := 0
var _r_found: Array = []
var _r_f := 0
var _r_kept := 0
var _r_touch := PackedInt32Array()
var _r_near := PackedInt32Array()
var _r_hit := 0

## SPD2: the turns tried at an opening (R_TRY), in their order, for the openings that face one way: each turn, and where
## it puts his wrist and his spheres from his centre. Worked out as they are first tried.
class Turns:
	var rot: Array[Quaternion] = []
	var wrist := PackedVector3Array()
	var body := PackedVector3Array()
## By the way the opening faces.
var _r_turns := {}
var _r_turn: Turns = null

func _reach_step() -> bool:
	match _r_phase:
		R_HOUSE:
			if _cursor >= houses.size():
				return true
			var h := houses[_cursor]
			_r_axes = house_axes(h)
			_r_openings = h.openings()
			_r_op = 0
			_r_per = []
			_r_phase = R_OPEN
		R_OPEN:
			if _r_op >= _r_openings.size():
				_reach_candidates.append(_r_per)
				_cursor += 1
				_r_phase = R_HOUSE
				return false
			var opening: Dictionary = _r_openings[_r_op]
			_r_shoulder = houses[_cursor].to_world(opening.shoulder)
			_r_inward = (_r_axes * (opening.inward as Vector3)).normalized()
			_r_found = []
			_r_slack = 0
			_r_phase = R_SLACK
		R_SLACK:
			if _r_slack >= REACH_SLACK.size():
				_r_f = 0
				_r_kept = 0
				_r_phase = R_KEEP
				return false
			var slack: Vector2 = REACH_SLACK[_r_slack]
			_r_wrist = _r_shoulder - _r_inward * slack.x + Vector3.UP * slack.y
			if slack != Vector2.ZERO and not segment_clear(_r_wrist, _r_shoulder, 0.1):
				_r_slack += 1
				return false
			_r_try = 0
			_r_phase = R_TRY
			# SPD2: his wrist is here whatever the turn, so his centre is as far from it as WRIST is long: the solids that can
			# touch him, and those that can matter to his clearances (near_solids), are found once for all the turns.
			ops += 1
			work += ob_o.size() * 2
			_r_touch = _within(_r_wrist, WRIST.length() + BODY_REACH + MARGIN + 0.05)
			_r_near = _within(_r_wrist, WRIST.length() + BODY_REACH + CLEAR_CAP + 0.05)
			if not _r_turns.has(_r_inward):
				_r_turns[_r_inward] = Turns.new()
			_r_turn = _r_turns[_r_inward]
		R_TRY:
			var per_yaw := REACH_PITCHES.size() * REACH_ROLLS.size()
			if _r_try >= REACH_YAWS.size() * per_yaw:
				# The clearest REACH_KEEP of them (ties: the order tried).
				_r_found.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
				_r_slack += 1
				_r_phase = R_SLACK
				return false
			var turns := _r_turn
			if _r_try >= turns.rot.size():
				var yaw: float = REACH_YAWS[_r_try / per_yaw]
				var pitch: float = REACH_PITCHES[(_r_try / REACH_ROLLS.size()) % REACH_PITCHES.size()]
				var roll: float = REACH_ROLLS[_r_try % REACH_ROLLS.size()]
				var f0 := _r_inward.rotated(Vector3.UP, deg_to_rad(yaw))
				var x0 := Vector3.UP.cross(f0).normalized()
				var turned := Basis(x0, Vector3.UP, f0).rotated(x0, deg_to_rad(pitch))
				turns.rot.append(turned.rotated(turned.z, deg_to_rad(roll)).get_rotation_quaternion())
				var b := Basis(turns.rot[_r_try])
				turns.wrist.append(b * WRIST)
				for at in BODY_AT:
					turns.body.append(b * at)
			var centre := _r_wrist - turns.wrist[_r_try]
			var first := _r_try * BODY.size()
			var i := _r_try
			_r_try += 1
			ops += 1
			# The sphere that touched at the turn before most often touches at this one: it is looked at first.
			work += _r_touch.size()
			if _touches(centre + turns.body[first + _r_hit], BODY_MARGIN[_r_hit], _r_touch):
				return false
			for s in BODY.size():
				work += _r_touch.size()
				if _touches(centre + turns.body[first + s], BODY_MARGIN[s], _r_touch):
					_r_hit = s
					return false
			_r_found.append([_least_room(centre, turns.body, first), centre, turns.rot[i], _r_wrist])
		R_KEEP:
			# The clearest, each at least REACH_SPREAD from those kept (so they stand in different places).
			if _r_f >= _r_found.size() or _r_kept >= REACH_KEEP:
				_r_found = []
				_r_op += 1
				_r_phase = R_OPEN
				return false
			var opening: Dictionary = _r_openings[_r_op]
			var f := _r_f
			_r_f += 1
			for r: Dictionary in _r_per:
				if int(r.opening.index) == int(opening.index) and pos[int(r.node)].distance_to(_r_found[f][1]) < REACH_SPREAD:
					return false
			var node := _add(_r_found[f][1], _r_found[f][2], REACH, _cursor, -1)
			if node >= 0:
				_r_kept += 1
				_r_per.append({"opening": opening, "node": node, "shoulder": _r_shoulder, "wrist": _r_found[f][3]})
	return false

# ---------------------------------------------------------------------------------------------
# Edges.

func _edges_begin() -> void:
	var n := pos.size()
	adj.resize(n)
	for i in n:
		adj[i] = PackedInt32Array()
	# A grid of cells EDGE_R_REACH wide.
	_cells = {}
	for i in n:
		var key := Vector3i((pos[i] / EDGE_R_REACH).floor())
		if not _cells.has(key):
			_cells[key] = PackedInt32Array()
		_cells[key].append(i)

## The poses an edge from pose i may join, in the order they are tried (each tried by _try, then linked).
func _edge_candidates(i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var cells := _cells
	var ki := kind[i]
	if ki == LAIR:
		return out
	var at := pos[i]
	var turn := rot[i]
	var key := Vector3i((at / EDGE_R_REACH).floor())
	for dx: int in [-1, 0, 1]:
		for dy: int in [-1, 0, 1]:
			for dz: int in [-1, 0, 1]:
				var other: Variant = cells.get(key + Vector3i(dx, dy, dz))
				if other == null:
					continue
				for j: int in (other as PackedInt32Array):
					if j <= i:
						continue
					var far := at.distance_to(pos[j])
					if far > EDGE_R_REACH:
						continue
					var kj := kind[j]
					if kj == LAIR or (ki == REACH and kj == REACH):
						continue
					var reach_edge := ki == REACH or kj == REACH
					var long := reach_edge or ki == LINE or kj == LINE
					if far > (EDGE_R_REACH if reach_edge else (EDGE_R_LONG if long else EDGE_R)) or turn.angle_to(rot[j]) > (EDGE_TURN_LONG if long else EDGE_TURN):
						continue
					out.append(j)
	return out

## The last edges, as [a, b, is a line's pair] triples in the order they are tried: the lair poses to one another, and
## each line's holds (its lair pose first) to the next (skipped when already joined).
func _end_pairs() -> PackedInt32Array:
	_cells = {}
	var out := PackedInt32Array()
	for a in lair_nodes.size():
		for b in range(a + 1, lair_nodes.size()):
			out.append_array([lair_nodes[a], lair_nodes[b], 0])
	for per_corner: Array in lines:
		for holds: PackedInt32Array in per_corner:
			for k in range(1, holds.size()):
				out.append_array([holds[k - 1], holds[k], 1])
	return out

var _pairs := PackedInt32Array()

func _try(i: int, j: int) -> bool:
	tries += 1
	ops += 1
	var d := pos[i].distance_to(pos[j])
	if d <= EDGE_R_REACH:
		if _near[i].is_empty():
			return true
		# SPD2: of the solids near the first pose, those that come within CLEAR_CAP of a sphere somewhere between the two
		# (its middle is at most half the way from any point of it); the others leave every clearance at CLEAR_CAP.
		work += _near[i].size()
		var middle := pos[i].lerp(pos[j], 0.5)
		var reach := BODY_REACH + CLEAR_CAP + d * 0.5 + 0.05
		var close := PackedInt32Array()
		for k in _near[i]:
			var q := ((middle - ob_o[k]) * ob_b[k]).abs() - ob_h[k]
			if maxf(q.x, maxf(q.y, q.z)) <= reach and q.max(Vector3.ZERO).length() <= reach:
				close.append(k)
		return _sweep(pos[i], rot[i], clear[i], pos[j], rot[j], clear[j], close, ALL_SPHERES, 0)
	var among := near_solids(pos[i], d)
	if among.is_empty():
		return true
	# LOAD2: a long edge (his lair poses, tens of metres apart) is swept against only the solids that can come within
	# CLEAR_CAP of a sphere somewhere along it. Every other solid leaves every clearance at CLEAR_CAP, so the answer is
	# the one sweep_clear gives with them all, at a fraction of the cost (one such edge was up to 8 ms).
	return _sweep(pos[i], rot[i], clear[i], pos[j], rot[j], clear[j], _along(among, pos[i], pos[j]), ALL_SPHERES, 0)

## Every sphere of the body, by index.
static var ALL_SPHERES: PackedInt32Array = _all_spheres()

static func _all_spheres() -> PackedInt32Array:
	var out := PackedInt32Array()
	for s in BODY.size():
		out.append(s)
	return out

## Of `among`, the solids that may come within BODY_REACH + CLEAR_CAP (and a little more) of some point between a and b.
## Kept unless proved farther: by its bounding sphere from the segment, or, piece by piece, by its distance from each
## piece's middle less half the piece.
func _along(among: PackedInt32Array, a: Vector3, b: Vector3) -> PackedInt32Array:
	var reach := BODY_REACH + CLEAR_CAP + MARGIN + 0.05
	var out := PackedInt32Array()
	var ab := b - a
	var len2 := ab.length_squared()
	var pieces := maxi(1, ceili(sqrt(len2) / 2.0))
	var half := sqrt(len2) / pieces * 0.5
	work += among.size() * (pieces + 1)
	for k in among:
		var u := clampf((ob_o[k] - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.0 else 0.0
		if ob_o[k].distance_to(a + ab * u) - ob_r[k] > reach:
			continue
		var near := false
		for n in pieces:
			if box_distance(k, a + ab * ((float(n) + 0.5) / pieces)) - half <= reach:
				near = true
				break
		if near:
			out.append(k)
	return out

func _link(i: int, j: int) -> void:
	adj[i].append(j)
	adj[j].append(i)

## Keeps the reach poses joined to the lair (the others' edges stay; they are unreachable).
## In steps (LOAD2): the search from the lair, one pose taken off its stack a step, then the reach poses kept.
func _keep_begin() -> void:
	_seen = PackedByteArray()
	_seen.resize(pos.size())
	_stack = PackedInt32Array([lair])
	_seen[lair] = 1

## True once done.
func _keep_step() -> bool:
	if not _stack.is_empty():
		ops += 1
		var i := _stack[_stack.size() - 1]
		_stack.resize(_stack.size() - 1)
		for j in adj[i]:
			if _seen[j] == 0:
				_seen[j] = 1
				_stack.append(j)
		return false
	_joined = _seen
	# SPD2: what only the build needs goes with it: a server keeps the graphs of several days.
	_near = []
	_r_turns = {}
	_r_turn = null
	reach.clear()
	for i in houses.size():
		var per := []
		for r: Dictionary in _reach_candidates[i]:
			if _seen[int(r.node)] == 1:
				per.append(r)
		reach.append(per)
	return true

var _seen := PackedByteArray()
var _stack := PackedInt32Array()

var _joined := PackedByteArray()

func joined(node: int) -> bool:
	whole()
	return node >= 0 and node < _joined.size() and _joined[node] == 1

## Every opening index of house `h` with a reach pose joined to the lair.
func openings_of(h: int) -> PackedInt32Array:
	whole()
	var out := PackedInt32Array()
	for r: Dictionary in reach[h]:
		var index := int(r.opening.index)
		if not out.has(index):
			out.append(index)
	return out

## The reach poses of one opening.
func reach_nodes(h: int, opening: int) -> PackedInt32Array:
	whole()
	var out := PackedInt32Array()
	for r: Dictionary in reach[h]:
		if int(r.opening.index) == opening:
			out.append(int(r.node))
	return out

# ---------------------------------------------------------------------------------------------
# Paths.

## Seconds to cross from pose i to pose j at `speeds` (per kind of the pose arrived at, m/s).
func edge_time(i: int, j: int, speeds: PackedFloat32Array) -> float:
	var k := kind[j] if kind[j] != REACH else kind[i]
	if kind[i] == LAIR or kind[j] == LAIR:
		k = LAIR
	return pos[i].distance_to(pos[j]) / maxf(0.05, speeds[k])

## The fastest path from pose `from` to any of `targets` (nodes, from included), or empty when none is joined.
func path(from: int, targets: PackedInt32Array, speeds: PackedFloat32Array) -> PackedInt32Array:
	whole()
	var n := pos.size()
	var cost := PackedFloat64Array()
	cost.resize(n)
	cost.fill(INF)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var goal := {}
	for t in targets:
		goal[t] = true
	cost[from] = 0.0
	# A binary heap of [cost, node].
	var heap: Array = [[0.0, from]]
	var found := -1
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var i: int = top[1]
		if float(top[0]) > cost[i]:
			continue
		if goal.has(i):
			found = i
			break
		for j in adj[i]:
			var c := cost[i] + edge_time(i, j, speeds)
			if c < cost[j] - 1e-9:
				cost[j] = c
				parent[j] = i
				_push(heap, [c, j])
	var out := PackedInt32Array()
	if found < 0:
		return out
	var k := found
	while k >= 0:
		out.append(k)
		k = parent[k]
	out.reverse()
	return out

static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if float(heap[p][0]) < float(heap[i][0]) or (float(heap[p][0]) == float(heap[i][0]) and int(heap[p][1]) <= int(heap[i][1])):
			break
		var t: Array = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p

static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < heap.size() and _less(heap[l], heap[m]):
			m = l
		if r < heap.size() and _less(heap[r], heap[m]):
			m = r
		if m == i:
			break
		var t: Array = heap[m]
		heap[m] = heap[i]
		heap[i] = t
		i = m
	return top

static func _less(a: Array, b: Array) -> bool:
	return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1]))

## The joined pose nearest a point (ties: the lower index).
func nearest(p: Vector3, kinds: Array = []) -> int:
	whole()
	var best := -1
	var d := INF
	for i in pos.size():
		if not joined(i) or (not kinds.is_empty() and not kinds.has(int(kind[i]))):
			continue
		var e := pos[i].distance_squared_to(p)
		if e < d:
			d = e
			best = i
	return best

## His wrist and head for a body at `c` turned by `q`.
static func wrist_at(c: Vector3, q: Quaternion) -> Vector3:
	return c + Basis(q) * WRIST

static func head_at(c: Vector3, q: Quaternion) -> Vector3:
	return c + Basis(q) * HEAD

## The body's spheres in the world for a pose: [centre, radius] pairs.
static func spheres(c: Vector3, q: Quaternion) -> Array:
	var out := []
	var b := Basis(q)
	for s: Array in BODY:
		out.append([c + b * (s[0] as Vector3), float(s[1])])
	return out

## A digest of the graph (tests: the same for a seed).
func digest() -> int:
	var parts := PackedStringArray()
	for i in pos.size():
		parts.append("%d:%.3f,%.3f,%.3f:%d:%d" % [i, pos[i].x, pos[i].y, pos[i].z, kind[i], adj[i].size()])
	return "|".join(parts).hash()
