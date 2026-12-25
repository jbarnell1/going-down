# MD8: the payroll, the card table and the wheel as hand-made pieces (assets_src/blender/recreation/
# build_recreation.py), looks only.
#   1. Every piece is there, light enough, and as large as the view that stands it says.
#   2. Nothing of them stands between a player at the staking spot and what is read there: the drums, the card and the
#      name; the hands, tiles and names on the table; the numbers of the board and those on the wheel's upper half.
#   3. What moves goes through nothing: the lever over its pull, the dealer's arm over the table, the wheel past its
#      bracket. The clacker's leather hangs between the pegs.
#   4. The tray holds the coins and the table lies under the cards.
#   5. No words: the pieces carry their own paint, and the views print what they printed before.
extends RefCounted

const T = preload("res://tests/t.gd")
const Prison = preload("res://sim/prison.gd")
const Recreation = preload("res://sim/recreation.gd")
const PrisonView = preload("res://client/prison_view.gd")
const Registry = preload("res://client/recreation/registry.gd")
const MachineView = preload("res://client/recreation/machine_view.gd")
const PayrollView = preload("res://client/recreation/payroll_view.gd")
const TableView = preload("res://client/recreation/twenty_one_view.gd")
const WheelView = preload("res://client/recreation/wheel_view.gd")
const Hoist = preload("res://tests/test_rec_hoist.gd")

## Each piece: its triangles at most, and its size (m; x, y up, z), as the views' own measures ask, to 6 cm.
const PIECES := {
	"payroll_case": [6000, Vector3(1.57, 2.46, 1.59)],
	"payroll_lever": [1200, Vector3(0.09, 0.69, 0.09)],
	"dealer_cabinet": [7000, Vector3(1.88, 1.97, 1.39)],
	"dealer_table": [2000, Vector3(1.88, 0.1, 1.01)],
	"dealer_carriage": [900, Vector3(0.12, 0.09, 0.13)],
	"dealer_arm": [600, Vector3(0.06, 0.335, 0.06)],
	"wheel_mount": [5500, Vector3(2.13, 2.12, 0.35)],
	"wheel_body": [4500, Vector3(1.98, 1.98, 0.16)],
	"wheel_peg": [220, Vector3(0.04, 0.76, 0.07)],
	"wheel_flap": [300, Vector3(0.05, 0.135, 0.02)],
	"wheel_desk": [4000, Vector3(1.95, 1.15, 0.43)],
}

static func _made(name_: StringName) -> Node3D:
	var v: Node3D = Registry.make(name_)
	var plate := Recreation.plate_of(name_)
	v.build([0, str(name_), "idle", 0.0, []], {"plate": plate, "lines": Recreation.plate_lines(plate), "cfg": Recreation.cfg(name_), "pct": true})
	return v

## A player's eye at the staking spot of the first bay, `aside` metres to the side, in the machine's frame.
static func _eye(aside := 0.0) -> Vector3:
	var sp := PrisonView.rec_stake_spot(0)
	return Vector3(sp.x - Prison.REC_BAY_X_M[0] + aside, PrisonView.REC_EYE, sp.y - (Prison.REC_BAY_FRONT_Z_M + Prison.REC_BAY_D_M))

## Every hand-made piece of a machine as [name, its triangles to cast at] in the machine's frame, pegs too.
static func _solids(v: Node3D) -> Array:
	var out: Array = []
	for n: Node in v.find_children("*", "", true, false):
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh and (n as MeshInstance3D).mesh.resource_path.contains("props/recreation"):
			var s := Hoist._solid(n, v)
			out.append([str(n.name), s["tm"]])
		elif n is MultiMeshInstance3D:
			var faces := PackedVector3Array()
			var f := (n as MultiMeshInstance3D).multimesh.mesh.get_faces()
			for x: Transform3D in n.get_meta(&"places"):
				faces.append_array(_frame(n, v) * (x * f))
			var tm := TriangleMesh.new()
			tm.create_from_faces(faces)
			out.append([str(n.name), tm])
	return out

static func _frame(n: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != top:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

## The pieces that stand between `eye` and `at`.
static func _before(solids: Array, eye: Vector3, at: Vector3) -> Array:
	return solids.filter(func(s: Array) -> bool: return not (s[1] as TriangleMesh).intersect_segment(eye, at + (eye - at).normalized() * 0.004).is_empty()).map(func(s: Array) -> String: return s[0])

## The four corners (drawn in by a tenth) and the middle of a flat picture, in the machine's frame.
static func _points(mi: MeshInstance3D, top: Node3D) -> Array:
	var box := mi.mesh.get_aabb()
	var out: Array = []
	for k: Vector2 in [Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.1, 0.9), Vector2(0.9, 0.9), Vector2(0.5, 0.5)]:
		var p := box.position + Vector3(box.size.x * k.x, box.size.y * k.y, box.size.z * (k.y if box.size.y < 0.0001 else 0.5))
		out.append(_frame(mi, top) * p)
	return out

func _sees(t: T, v: Node3D, what: Array, asides: Array, note: String) -> void:
	var solids := _solids(v)
	t.check(not solids.is_empty(), "%s: hand-made pieces are standing" % note)
	var hidden := {}
	for aside: float in asides:
		for mi: MeshInstance3D in what:
			for p: Vector3 in _points(mi, v):
				for by: String in _before(solids, _eye(aside), p):
					hidden["%s by %s" % [mi.name, by]] = true
	t.eq(hidden.keys(), [], "%s: nothing of the pieces is before them (%d looked at)" % [note, what.size()])

## A lamp in its guard: the wires may cross it, but at least six tenths of what the lamp shows is in sight. Rays from the
## eye over the whole lamp; those that meet the lamp are counted, and of them those no piece stops first.
func _shines(t: T, v: Node3D, lamps: Array, note: String) -> void:
	var solids := _solids(v)
	for aside: float in [-0.3, 0.0, 0.3]:
		var eye := _eye(aside)
		for mi: MeshInstance3D in lamps:
			var own: TriangleMesh = Hoist._solid(mi, v)["tm"]
			var box := _frame(mi, v) * mi.mesh.get_aabb()
			var mid := box.get_center()
			var side := (mid - eye).cross(Vector3.UP).normalized()
			var up := side.cross(mid - eye).normalized()
			var half := box.size.length() * 0.5
			var met := 0
			var clear := 0
			for i in range(-10, 11):
				for j in range(-10, 11):
					var to := mid + side * half * i * 0.1 + up * half * j * 0.1
					var hit := own.intersect_segment(eye, eye + (to - eye) * 1.2)
					if hit.is_empty():
						continue
					met += 1
					if _before(solids, eye, hit["position"]).is_empty():
						clear += 1
			t.check(met >= 20 and clear >= met * 0.6, "%s: %s shines through its guard (%d of %d rays, %.1f m aside)" % [note, mi.name, clear, met, aside])
			t.note("%s %.1f m aside: %d of %d rays" % [mi.name, aside, clear, met])

func test_each_piece_is_there_and_light(t: T) -> void:
	for piece: String in PIECES:
		var got: Array = MachineView.ModelBatch.model(MachineView.PIECES % piece)
		var m: Mesh = got[0]
		var n := m.get_faces().size() / 3
		t.check(n > 60 and n <= int(PIECES[piece][0]), "%s: %d triangles, at most %d" % [piece, n, PIECES[piece][0]])
		t.eq(m.get_surface_count(), 1, "%s is drawn in one go" % piece)
		t.check(got[1] != null, "%s carries its own paint" % piece)
		var off: Vector3 = (m.get_aabb().size - (PIECES[piece][1] as Vector3)).abs()
		t.check(maxf(off.x, maxf(off.y, off.z)) <= 0.06, "%s is %s m" % [piece, m.get_aabb().size])
	for name_: StringName in [&"payroll", &"twenty_one", &"wheel"]:
		var v := _made(name_)
		var draws := 0
		var tris := 0
		for n: Node in v.find_children("*", "", true, false):
			if n is MeshInstance3D and (n as MeshInstance3D).visible:
				draws += (n as MeshInstance3D).mesh.get_surface_count()
				tris += (n as MeshInstance3D).mesh.get_faces().size() / 3
			elif n is MultiMeshInstance3D:
				draws += 1
				tris += (n as MultiMeshInstance3D).multimesh.mesh.get_faces().size() / 3 * (n as MultiMeshInstance3D).multimesh.instance_count
		t.note("%s: %d draws, %d triangles" % [name_, draws, tris])
		t.check(draws <= 80 and tris <= 22000, "%s: %d draws and %d triangles, at most 80 and 22,000" % [name_, draws, tris])
		v.free()

func test_the_payroll_is_read_past_its_case(t: T) -> void:
	var v: PayrollView = _made(&"payroll")
	var solids := _solids(v)
	for aside: float in [-0.3, 0.0, 0.3]:
		for i in 3:
			for dx: float in [-0.10, 0.0, 0.10]:
				var at := Vector3(PayrollView.DRUM_X[i] + dx, PayrollView.DRUM_Y, PayrollView.DRUM_Z - PayrollView.DRUM_R - 0.005)
				t.eq(_before(solids, _eye(aside), at), [], "drum %d on the pay line is in sight (%.1f m aside)" % [i + 1, aside])
	_sees(t, v, [v.card, v.get_node("Stencil0")], [-0.3, 0.0, 0.3], "the card and the name")
	_shines(t, v, [v.duty_lamp], "the lamp over it")
	v.free()

func test_the_table_is_read_past_the_dealer(t: T) -> void:
	var v: TableView = _made(&"twenty_one")
	var what: Array = v._tiles.duplicate()
	what.append(v._dealer_tile)
	what.append_array(v._names)
	_sees(t, v, what, [-0.3, 0.0, 0.3], "the tiles and the names")
	# Where the dealer's cards and the hands lie.
	var solids := _solids(v)
	for x: float in [-0.6, -0.2, 0.2, 0.6]:
		for z: float in [TableView.DEALER_Z, TableView.HAND_Z]:
			var at := v.tray.transform * Vector3(x, TableView.CARD_T, z)
			t.eq(_before(solids, _eye(), at), [], "a card at %.1f, %.2f is in sight" % [x, z])
			var down := v.tray.transform.basis.y
			var hit := _down(solids, at + down * 0.05, -down)
			t.check(hit > 0.045 and hit < 0.062, "and the table is right under it (%.4f m)" % (hit - 0.05))
	v.free()

## How far from `from` along `dir` the nearest piece is (INF: none).
static func _down(solids: Array, from: Vector3, dir: Vector3) -> float:
	var best := INF
	for s: Array in solids:
		var hit: Dictionary = (s[1] as TriangleMesh).intersect_ray(from, dir)
		if not hit.is_empty():
			best = minf(best, from.distance_to(hit["position"]))
	return best

func test_the_wheel_and_its_board_are_read(t: T) -> void:
	var v: WheelView = _made(&"wheel")
	_sees(t, v, [v.board], [-0.3, 0.0, 0.3], "the number board")
	_shines(t, v, v.lamps, "the call lamps")
	var upper: Array = v._labels.filter(func(m: MeshInstance3D) -> bool: return (_frame(m, v) * Vector3.ZERO).y > WheelView.WHEEL_Y)
	t.check(upper.size() >= 10, "%d numbers on the wheel's upper half" % upper.size())
	# The clacker's leather and the pointer hang over the segment that lies under them, as they always did.
	upper = upper.filter(func(m: MeshInstance3D) -> bool: return absf((v.face.transform.affine_inverse() * (_frame(m, v) * Vector3.ZERO)).x - WheelView.WHEEL_X) > 0.1)
	_sees(t, v, upper, [0.0], "the wheel's numbers")
	# A peg between every two segments, none on a number.
	var pegs: MultiMeshInstance3D = v.wheel.get_node("Pegs")
	t.eq(pegs.multimesh.instance_count, v.segs, "one peg to a segment")
	for i in v.segs:
		var up: Vector3 = (pegs.get_meta(&"places")[i] as Transform3D) * Vector3(0, WheelView.R_PEG, 0)
		var a := v.pivots[i].transform * Vector3(0, WheelView.R_PEG, 0)
		var b := v.pivots[(i + 1) % v.segs].transform * Vector3(0, WheelView.R_PEG, 0)
		t.check(absf(up.distance_to(a) - up.distance_to(b)) < 0.0005 and up.distance_to(a) < 0.14, "peg %d stands midway between its segments" % i)
	v.free()

func test_what_moves_goes_through_nothing(t: T) -> void:
	var p: PayrollView = _made(&"payroll")
	var case := Hoist._solid(p.get_node("Case"), p)
	var arm := Hoist._solid(p.lever.get_node("Arm"), p.lever)
	for k in 11:
		var turn := Basis(Vector3.RIGHT, -PayrollView.LEVER_TILT - PayrollView.PULL_ANGLE * float(k) / 10.0)
		# The hub sits against its plate; the arm and the ball go clear.
		var got := Hoist._crossings(arm, Transform3D(turn, p.lever.position), case).filter(func(x: Vector3) -> bool: return x.distance_to(p.lever.position) > 0.07)
		t.eq(got.size(), 0, "the lever at %d tenths of its pull is clear of the case" % k)
	t.check((arm["box"] as AABB).end.y > PayrollView.LEVER_LEN and (arm["box"] as AABB).end.y < PayrollView.LEVER_LEN + 0.05, "its ball is at the end of the arm")
	# The coins lie on the tray's floor.
	var solids := _solids(p)
	for c: MeshInstance3D in p.tray_coins.slice(0, 8):
		var h := _down(solids, c.position, Vector3.DOWN)
		t.check(h > 0.0 and h < 0.012, "a coin lies on the tray (%.4f m over it)" % h)
	p.free()
	var d: TableView = _made(&"twenty_one")
	var cab := Hoist._solid(d.get_node("Cabinet"), d)
	var top := Hoist._solid(d.tray.get_node("Table"), d)
	var rod := Hoist._solid(d.arm, d.arm)
	var saddle: AABB = (d.arm.get_parent().get_node("Saddle") as MeshInstance3D).mesh.get_aabb()
	t.check((rod["box"] as AABB).end.y - 0.24 > saddle.position.y + 0.005, "the arm's rod is still in its saddle when it is down on a card")
	for x: float in [-0.75, -0.4, 0.0, 0.4, 0.75]:
		for y: float in [-0.12, -0.24]:
			var m := Transform3D(Basis.IDENTITY, Vector3(TableView.TX + x, TableView.GANTRY_Y + y, TableView.GANTRY_Z)) * Transform3D(d.arm.transform.basis, Vector3.ZERO)
			var hits := Hoist._crossings(rod, m, top).size()
			# The rod runs through its own beam's saddle: only what is below the beam counts.
			hits += Hoist._crossings(rod, m, cab).filter(func(q: Vector3) -> bool: return q.y < TableView.GANTRY_Y - 0.04).size()
			t.eq(hits, 0, "the dealer's arm at %.2f, %.2f touches nothing" % [x, y])
	d.free()
	var w: WheelView = _made(&"wheel")
	var mount := Hoist._solid(w.face.get_node("Backboard"), w.face)
	var body := Hoist._solid(w.wheel.get_node("Body"), w.wheel)
	var flap := Hoist._solid(w.clacker.get_node("Flap"), w.face)
	var one: Mesh = (w.wheel.get_node("Pegs") as MultiMeshInstance3D).multimesh.mesh
	var alone := MeshInstance3D.new()
	alone.mesh = one
	w.wheel.add_child(alone)
	for k in 24:
		var at := Transform3D(Basis(Vector3.BACK, TAU * float(k) / 24.0), w.wheel.position)
		# The axle goes into the wheel's middle.
		var got := Hoist._crossings(body, at, mount).filter(func(x: Vector3) -> bool: return Vector2(x.x - WheelView.WHEEL_X, x.y - WheelView.WHEEL_Y).length() > 0.12)
		t.eq(got.size(), 0, "the wheel at %d of 24 turns clear of its mount" % k)
	var peg := Hoist._solid(alone, w.wheel)
	var touched := 0
	for k in 72:
		var at := Transform3D(Basis(Vector3.BACK, TAU * float(k) / 72.0 / 24.0 * 3.0 - TAU / 48.0) * MachineView.HALF_TURN, w.wheel.position) * (alone.transform.affine_inverse())
		t.eq(Hoist._crossings(peg, at, mount).size(), 0, "a peg goes under the clacker's block")
		touched += 1 if not Hoist._crossings(peg, at, flap).is_empty() else 0
	t.check(touched > 0 and touched < 30, "a peg passing the top meets the leather, and is clear of it between (%d of 72)" % touched)
	# At rest the pegs stand half a segment to each side of it.
	var rest := Transform3D(Basis(Vector3.BACK, TAU / 48.0) * MachineView.HALF_TURN, w.wheel.position)
	t.eq(Hoist._crossings(peg, rest, flap).size(), 0, "at rest the leather hangs free between two pegs")
	w.free()

# --- POL6 --------------------------------------------------------------------------------------------------------------

## The table's felt as it is baked: its middle colour, over the flat of the table.
static func _felt() -> Color:
	var made: Array = MachineView.ModelBatch.model(MachineView.PIECES % "dealer_table")
	var a: Array = (made[0] as Mesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var img := (made[1] as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var sum := Color(0, 0, 0)
	var n := 0
	for i in range(0, ix.size(), 3):
		var up := true
		for c in 3:
			up = up and absf(v[ix[i + c]].y + 0.002) < 0.0003
		if not up:
			continue
		for j in range(1, 40):
			for k in range(1, 40 - j):
				var w := Vector3(j, k, 40 - j - k) / 40.0
				var at := uv[ix[i]] * w.x + uv[ix[i + 1]] * w.y + uv[ix[i + 2]] * w.z
				sum += img.get_pixel(clampi(int(at.x * img.get_width()), 0, img.get_width() - 1), clampi(int(at.y * img.get_height()), 0, img.get_height() - 1))
				n += 1
	return sum / maxf(1.0, n)

## The colour the tiles are checked against (test_rec_twenty_one) is the felt's own; an empty seat stands out on it.
func test_the_felt_is_the_colour_the_code_says(t: T) -> void:
	var felt := _felt()
	var off := maxf(absf(felt.r - TableView.FELT.r), maxf(absf(felt.g - TableView.FELT.g), absf(felt.b - TableView.FELT.b)))
	t.check(off < 0.01, "the felt is baked %.3f, %.3f, %.3f and FELT says %.3f, %.3f, %.3f" % [felt.r, felt.g, felt.b, TableView.FELT.r, TableView.FELT.g, TableView.FELT.b])
	t.check(felt.get_luminance() - TableView.INK.get_luminance() > 0.09, "an empty seat's tile is darker than the felt (%.3f)" % (felt.get_luminance() - TableView.INK.get_luminance()))

## What is fixed to the payroll touches it: the pay line's pointers lie on the window's frame, the lever's shaft goes into
## its boss; and the finger under its hub stops short of both stops.
func test_what_is_fixed_to_the_payroll_touches_it(t: T) -> void:
	var p: PayrollView = _made(&"payroll")
	var solids := [["Case", Hoist._solid(p.get_node("Case"), p)["tm"]]]
	for name_: String in ["PayLinePointerLeft", "PayLinePointerRight"]:
		var ptr: MeshInstance3D = p.get_node(name_)
		var back := ptr.position + Vector3(0, 0, (ptr.mesh as PrismMesh).size.z * 0.5)
		for dx: float in [-0.010, 0.0, 0.010]:
			var gap := _down(solids, back + Vector3(dx, 0, -0.004), Vector3(0, 0, 1)) - 0.004
			t.check(gap > -0.0015 and gap < 0.0005, "%s lies on the frame (%.4f m off it)" % [name_, gap])
	# The shaft: a ray from the hub along the axle, just inside its radius, leaves the shaft only inside the boss.
	var arm := Hoist._solid(p.lever.get_node("Arm"), p.lever)
	var side := signf(PayrollView.CAB_X - PayrollView.LEVER_X)
	var end := 0.0
	for v: Vector3 in (p.lever.get_node("Arm") as MeshInstance3D).mesh.get_faces():
		var q: Vector3 = (p.lever.get_node("Arm") as Node3D).transform * v
		if Vector2(q.y, q.z).length() < 0.025:
			end = maxf(end, q.x * side)
	var boss := _down(solids, p.lever.position + Vector3(0, 0.02, 0), Vector3(side, 0, 0))
	t.check(end > boss + 0.002 and end < boss + 0.02, "the lever's shaft reaches %.3f m, its boss is %.3f m off" % [end, boss])
	# The stops: turned past either end of its travel by a little more than the pull, the finger meets one; within it, none.
	var case := Hoist._solid(p.get_node("Case"), p)
	for row: Array in [[-0.12, true], [0.0, false], [0.5, false], [1.0, false], [1.12, true]]:
		var turn := Basis(Vector3.RIGHT, -PayrollView.LEVER_TILT - PayrollView.PULL_ANGLE * float(row[0]))
		var hits := Hoist._crossings(arm, Transform3D(turn, p.lever.position), case).filter(func(x: Vector3) -> bool: return x.distance_to(p.lever.position) > 0.07)
		t.eq(not hits.is_empty(), row[1], "the lever at %.2f of its pull %s" % [row[0], "is against a stop" if row[1] else "is free"])
	p.free()

## A model that is not in the build: said once, by name, and whoever stands it gets a node with nothing in it and goes on.
func test_a_missing_piece_is_an_empty_node(t: T) -> void:
	var v := MachineView.new()
	var said := MachineView.ModelBatch.missing.size()
	MachineView.ModelBatch.quiet = true
	var mi := v.stand("no_such_piece", Vector3(1, 2, 3), null, "Gone")
	t.check(mi != null and mi.get_parent() == v and mi.mesh.get_surface_count() == 0, "it stands, with nothing to draw")
	t.eq(v.stand("no_such_piece", Vector3.ZERO).mesh, mi.mesh, "asked again, it is the same nothing")
	t.eq(MachineView.ModelBatch.draw(v, "Many", MachineView.PIECES % "no_such_piece", [Transform3D.IDENTITY, Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)], null).size(), 2, "and a batch of it, mirrored copies too")
	MachineView.ModelBatch.quiet = false
	t.eq(MachineView.ModelBatch.missing.size(), said + 1, "and it is said once, by name")
	v.free()

func test_the_views_print_no_new_word(t: T) -> void:
	for name_: StringName in [&"payroll", &"twenty_one", &"wheel"]:
		var v := _made(name_)
		t.eq(v.find_children("*", "Label3D", true, false).size(), 0, "%s: no floating text" % name_)
		v.free()
	var p: PayrollView = _made(&"payroll")
	var printed: Array = p.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and (n as MeshInstance3D).mesh is QuadMesh and (n as MeshInstance3D).material_override is ShaderMaterial).map(func(n: Node) -> String: return str(n.name))
	t.eq(printed, ["ResultCard", "Stencil0"], "the payroll prints its card and its name, as before")
	p.free()
