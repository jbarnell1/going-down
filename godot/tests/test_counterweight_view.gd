# PZ4, the counterweight on screen (client/dangers/counterweight_view.gd; its part of client/dangers/dangers_view.gd and
# client/main.gd) and over the network.
#   1. Drawn as the host says: the bundle, the plate, the bags, one rope from end to end; and the same by a screen that
#      comes late. Out of reach when it is up, at a chest's height when it is down.
#   2. The aim: what F says and does at the stack and at the bundle, the bar, two words and no more.
#   3. The sounds: which, where, how far.
#   4. With a real host and real screens, with no delay and with 200 ms each way: who leaves, comes back or comes late.
extends RefCounted

const T = preload("res://tests/t.gd")
const Me = preload("res://tests/test_counterweight_view.gd")
const Prop = preload("res://tests/prop_counterweight.gd")
const Net = preload("res://tests/test_breakers_view.gd")
const Roost = preload("res://tests/test_danger_roost.gd")
const Dangers = preload("res://sim/dangers.gd")
const Protocol = preload("res://net/protocol.gd")
const Sfx = preload("res://client/sfx.gd")
const Rules = preload("res://sim/dangers/counterweight.gd")
const View = preload("res://client/dangers/counterweight_view.gd")
const KindView = preload("res://client/dangers/kind_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const Batch = preload("res://client/model_batch.gd")

const SEED := "pz4-1"

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _rec(state := &"rest", bags := 0, taken := 0, since := 0.0, from := 0.0, thrown := -1.0, slid := -1.0) -> Dictionary:
	var r: Dictionary = Prop.Sim.new(SEED).rec.duplicate(true)
	r["state"] = String(state)
	r["since"] = since
	r["kind"] = "counterweight"
	r["n"][4] = from
	r["n"][5] = (int(r["n"][5]) & 12) + taken + bags * 16
	r["n"][6] = thrown
	r["n"][7] = slid
	r.erase("k")
	return r

static func _base(rec: Dictionary, ht := 0.0) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup({"ward": Prop.Sim.new(SEED).ward})
	v.update({"r": [rec]}, ht, null, 0.0)
	return v

static func _run(b: DangersView, rec: Dictionary, from: float, to: float, step := 0.05) -> void:
	var ht := from
	while ht < to - 1e-6:
		ht = minf(to, ht + step)
		b.update({"r": [rec]}, ht, null, step)

static func _look(at: Vector3, to: Vector3) -> Dictionary:
	var eye := at + Vector3.UP * 1.65
	var d := to - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

static func _heard(v: View) -> Array:
	return v.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and not n.is_queued_for_deletion())

# --- 1. drawn as the host says -----------------------------------------------------------------------------------

func test_the_bundle_and_the_plate(t: T) -> void:
	var b := _base(_rec())
	var v: View = b._views[0]
	var rec := _rec()
	var ground := Rules.under_of(rec).y
	var box := func() -> AABB:
		var m := v.bundle.get_child(0) as MeshInstance3D
		return m.global_transform * m.get_aabb()
	t.check(v.bundle.global_position.distance_to(Rules.hook_of(rec, 0.0)) < 0.01, "it hangs where the rules have it")
	t.check((box.call() as AABB).position.y - ground > 1.95, "up, its bottom is over every head (%.2f m)" % ((box.call() as AABB).position.y - ground))
	t.check((box.call() as AABB).end.y - ground < 2.75, "and under the ceiling")
	_run(b, _rec(&"one", 0, 0, 10.0), 10.0, 14.0)
	var low := (box.call() as AABB).position.y - ground
	t.check(low < 1.95 and low > 1.75, "one weight: a hand's breadth lower (%.2f m)" % low)
	t.check(v.plate.position.y < -0.01 and v.plate.position.y > -0.05, "and the plate has dipped a little (%.3f)" % v.plate.position.y)
	_run(b, _rec(&"down", 0, 0, 20.0, Rules.SAG), 20.0, 21.0)
	var half := (box.call() as AABB).position.y - ground
	_run(b, _rec(&"down", 0, 0, 20.0, Rules.SAG), 21.0, 28.0)
	low = (box.call() as AABB).position.y - ground
	t.check(half < 1.8 and half > low + 0.2, "two: it is on its way after a second (%.2f)" % half)
	t.check(low > 0.7 and low + Rules.LOAD_TALL < 1.65, "and hangs at a chest's height (%.2f to %.2f m)" % [low, low + Rules.LOAD_TALL])
	t.check(v.envelope.is_visible_in_tree() and v.gift.is_visible_in_tree(), "with the envelope and the flare in it")
	_run(b, _rec(&"down", 0, 1, 20.0, Rules.SAG), 28.0, 28.1)
	t.check(not v.envelope.visible and v.gift.visible, "the envelope gone")
	_run(b, _rec(&"done", 0, 3, 29.0, 1.0), 29.0, 40.0)
	t.check(not v.gift.visible and absf((box.call() as AABB).position.y - ground - low) < 0.02, "empty it hangs where it was emptied")
	b.free()

func test_the_bags(t: T) -> void:
	var b := _base(_rec())
	var v: View = b._views[0]
	var beside := func(i: int) -> bool: return absf(v.bags[i].position.x) > 0.6
	t.eq([0, 1, 2].map(beside), [true, true, true], "three in a stack beside the plate")
	t.check(v.bags[0].position.y > v.bags[1].position.y and v.bags[1].position.y > v.bags[2].position.y and v.bags[2].position.y == 0.0, "one on another, from the floor up")
	var one := _rec(&"one", 1, 0, 10.0, 0.0, 10.0)
	_run(b, one, 10.0, 10.0 + View.FLY * 0.5, 0.02)
	t.check(v.bags[0].position.y > 0.4, "the top one flies over")
	_run(b, one, 10.2, 12.0)
	t.check(absf(v.bags[0].position.x) < 0.5 and absf(v.bags[0].position.y - View.TREAD) < 0.06, "and lies on the plate")
	t.eq([beside.call(1), beside.call(2)], [true, true], "the others where they were")
	var three := _rec(&"down", 3, 0, 14.0, 0.1, 15.0)
	_run(b, three, 15.0, 17.0)
	for i in 3:
		for k in i:
			var gap := (v.bags[i].position - v.bags[k].position).abs()
			t.check(gap.x > 0.33 or gap.z > 0.55, "bags %d and %d do not lie in each other" % [k, i])
	t.check(v.bags.all(func(n: Node3D) -> bool: return n.position.z < 0.05), "and leave its front free to stand on")
	var back := _rec(&"rest", 0, 0, 60.0, 1.0, 15.0, 60.0)
	_run(b, back, 60.0, 60.2, 0.02)
	t.check(absf(v.plate.rotation.z) > 0.05, "the plate tips")
	_run(b, back, 60.2, 62.0)
	t.eq([0, 1, 2].map(beside), [true, true, true], "and they are in their stack again")
	t.check(v.plate.rotation.z == 0.0, "the plate level")
	b.free()

## Whoever finds one end can follow the rope to the other: its pieces meet, from the plate's ring to the bundle's hook.
func test_one_rope(t: T) -> void:
	for state: Array in [[&"rest", 0.0], [&"down", 1.0]]:
		var b := _base(_rec(state[0], 0, 0, 5.0, state[1]))
		var v: View = b._views[0]
		_run(b, _rec(state[0], 0, 0, 5.0, state[1]), 5.0, 30.0, 0.5)
		var ends := v.ropes.map(func(m: MeshInstance3D) -> Array: return [m.global_transform * Vector3(0, 0, 0.5), m.global_transform * Vector3(0, 0, -0.5)])
		var prev: Vector3 = v.global_transform * View.RING
		for i in ends.size():
			var e: Array = ends[i]
			var near: int = 0 if (e[0] as Vector3).distance_to(prev) < (e[1] as Vector3).distance_to(prev) else 1
			t.check((e[near] as Vector3).distance_to(prev) < 0.28, "%s: piece %d begins where the last one ends (%.2f m)" % [state[0], i, (e[near] as Vector3).distance_to(prev)])
			prev = e[1 - near]
		t.check(prev.distance_to(v.bundle.global_position) < 0.1, "%s: and the last one holds the bundle" % state[0])
		t.check(v.ropes.all(func(m: MeshInstance3D) -> bool: return m.visible), "%s: all five drawn" % state[0])
		t.eq(v.find_children("Collar*", "MeshInstance3D", true, false).size() + v.get_children().filter(func(n: Node) -> bool: return str(n.name).begins_with("@MeshInstance3D")).size(), 2, "%s: a collar at each wall" % state[0])
		b.free()

## The strip of rag on the rope at the plate: whoever stands there sees by it that something moved, and by how much.
func test_the_rag(t: T) -> void:
	var b := _base(_rec())
	var v: View = b._views[0]
	var plate_y := v.global_position.y
	var up := v.rag.global_position.y - plate_y
	t.check(up > 0.8 and up < 1.3, "over the plate, under the eyes (%.2f m)" % up)
	var high := func() -> float: return v.rag.global_position.y - plate_y - up
	_run(b, _rec(&"one", 0, 0, 10.0), 10.0, 14.0)
	var one: float = high.call()
	t.check(absf(one - Rules.SAG * (Rules.HOOK_UP - Rules.HOOK_DOWN)) < 0.01, "one weight: a hand's breadth up (%.2f m)" % one)
	var down := _rec(&"down", 0, 0, 20.0, Rules.SAG)
	_run(b, down, 20.0, 21.0)
	var half: float = high.call()
	t.check(absf(half - (Rules.HOOK_UP - Rules.hook_of(down, 21.0).y + Rules.under_of(down).y)) < 0.01 and half > one + 0.2, "two: up as far as the bundle is down, at the same moment (%.2f m)" % half)
	_run(b, down, 21.0, 25.0)
	t.check(absf(float(high.call()) - 1.05) < 0.02, "a metre in all (%.2f m)" % high.call())
	t.check(up + 1.05 < Rules.POST_TOP, "and it stays under the post's wheel")
	_run(b, _rec(&"rest", 0, 0, 60.0, 1.0), 60.0, 64.0)
	t.check(absf(high.call()) < 0.01, "and down again")
	# On the rope, and nowhere thinner than two centimetres: thinner cloth breaks into dashes across a room.
	var ends := [v.ropes[0].global_transform * Vector3(0, 0, 0.5), v.ropes[0].global_transform * Vector3(0, 0, -0.5)]
	t.check(Geometry3D.get_closest_point_to_segment(v.rag.global_position, ends[0], ends[1]).distance_to(v.rag.global_position) < 0.01, "it is on the rope")
	for part: Array in View.RAG:
		t.check((part[0] as Vector3)[(part[0] as Vector3).min_axis_index()] >= 0.02, "thick enough to be seen (%s)" % part[0])
	b.free()

func test_a_late_screen_draws_it_as_it_stands(t: T) -> void:
	for rec: Dictionary in [_rec(&"one", 1, 0, 40.0, 0.0, 40.0), _rec(&"down", 2, 0, 49.2, Rules.SAG, 49.2), _rec(&"down", 0, 1, 30.0, 0.5), _rec(&"rest", 0, 0, 20.0, 1.0, 5.0, 20.0), _rec(&"done", 2, 3, 45.0, 1.0, 20.0)]:
		var early := _base(_rec())
		_run(early, rec, 38.0, 50.0, 0.02)
		var late := _base(rec, 50.0)
		late.update({"r": [rec]}, 50.0, null, 0.016)
		var pose := func(v: View) -> Array:
			return [v.bundle.position.snapped(Vector3.ONE * 0.01), v.bags.map(func(n: Node3D) -> Vector3: return n.position.snapped(Vector3.ONE * 0.05)), v.envelope.visible, v.gift.visible]
		t.eq(pose.call(late._views[0]), pose.call(early._views[0]), "%s: the bundle, the bags and what is left" % rec["state"])
		t.eq(_heard(late._views[0]).size(), 0, "%s: and hears nothing that is over" % rec["state"])
		early.free()
		late.free()

## The room each model may take (its own frame), as it was made to: the plate with the ring at its back, the post with its foot.
const MADE := {
	"plate": AABB(Vector3(-0.55, 0, -0.55), Vector3(1.10, 0.23, 1.10)),
	"bag": AABB(Vector3(-0.275, 0, -0.17), Vector3(0.55, 0.20, 0.34)),
	"load": AABB(Vector3(-0.33, -0.955, -0.30), Vector3(0.66, 0.955, 0.60)),
	"pulley": AABB(Vector3(-0.08, -0.42, -0.13), Vector3(0.16, 0.42, 0.26)),
	"post": AABB(Vector3(-0.15, 0, -0.15), Vector3(0.30, 2.30, 0.30)),
}

## Every triangle of what this node draws, in the world.
static func _faces(n: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for v: Vector3 in n.mesh.get_faces():
		out.append(n.global_transform * v)
	return out

## How much of `of` an eye at `eye` sees past the pieces `before`: the share of its triangles' middles that face the eye.
static func _seen(eye: Vector3, of: MeshInstance3D, before: Array) -> float:
	var walls := PackedVector3Array()
	for n: MeshInstance3D in before:
		walls.append_array(_faces(n))
	var f := _faces(of)
	var faced := 0
	var free := 0
	for i: int in range(0, f.size(), 3):
		var mid := (f[i] + f[i + 1] + f[i + 2]) / 3.0
		if (f[i + 2] - f[i]).cross(f[i + 1] - f[i]).dot(eye - mid) <= 0.0:
			continue
		faced += 1
		var hit := false
		for k: int in range(0, walls.size(), 3):
			if Geometry3D.segment_intersects_triangle(eye, mid, walls[k], walls[k + 1], walls[k + 2]) != null:
				hit = true
				break
		free += int(not hit)
	return float(free) / float(maxi(faced, 1))

## From where somebody stands, nothing of the models is before what they have to see, and nothing hangs in the air.
func test_what_must_be_seen_is_seen(t: T) -> void:
	var rec := _rec(&"down", 2, 0, 50.0, 0.0, 50.0)
	var b := _base(rec, 100.0)
	var v: View = b._views[0]
	var bundle := v.bundle.get_child(0) as MeshInstance3D
	var hull := _faces(bundle)
	for side: float in [-0.5, 0.0, 0.5]:
		var way := Prop.load_stand(rec) - Rules.under_of(rec)
		var eye := Rules.under_of(rec) + way.rotated(Vector3.UP, side) + Vector3.UP * 1.65
		for thing: MeshInstance3D in [v.envelope, v.gift]:
			var share := _seen(eye, thing, [bundle] + v.ropes)
			t.check(share > 0.9, "%s: nothing stands before it (%.2f of it seen, %.1f to the side)" % [thing.name, share, side])
	for thing: MeshInstance3D in [v.envelope, v.gift]:
		var near := INF
		for p in _faces(thing):
			for i: int in range(0, hull.size(), 3):
				near = minf(near, p.distance_to(hull[i]))
		t.check(near < 0.03, "%s: against the net, not in the air before it (%.3f m)" % [thing.name, near])
	# The stack, from where one throws.
	var up := _rec()
	b.update({"r": [up]}, 200.0, null, 0.05)
	v = b._views[0]
	var at := Prop.stack_stand(up) + Vector3.UP * 1.65
	var top := v.bags[0]
	var seen := _seen(at, top as MeshInstance3D, [v.plate, v.get_node("Post")])
	t.check(seen > 0.9, "the next bag to go is seen from where it is thrown (%.2f)" % seen)
	# Three bags on the plate: none through the ring the rope is tied to, none through another.
	b.update({"r": [_rec(&"down", 3, 0, 50.0, 0.0, 50.0)]}, 300.0, null, 0.05)
	var ring := AABB(View.RING - Vector3(0.06, 0.12, 0.05), Vector3(0.12, 0.17, 0.10))
	for bag: MeshInstance3D in v.bags:
		t.check(not (bag.transform * bag.mesh.get_aabb()).intersects(ring), "%s: clear of the rope's ring" % bag.name)
	b.free()

## The painted models ship, and fit what the rules and the drawing need of them.
func test_the_pieces(t: T) -> void:
	for what: String in View.STAND_INS:
		var stood: AABB = MADE[what]
		t.check(ResourceLoader.exists(View.path_of(what)), "%s: its model ships" % what)
		var made := View._piece(what) as MeshInstance3D
		t.check(made.mesh != null and made.mesh.get_surface_count() == 1, "%s: one mesh is drawn" % what)
		t.check(stood.grow(0.035).encloses(made.mesh.get_aabb()), "%s: no larger than it should be (%s)" % [what, made.mesh.get_aabb()])
		made.free()
	for what: String in ["envelope", "carton", "flare"]:
		t.check(ResourceLoader.exists(View.path_of(what)), "%s: its model ships (%s)" % [what, View.path_of(what)])

# --- 2. the aim ----------------------------------------------------------------------------------------------------

func test_what_f_says_and_does(t: T) -> void:
	var words := {}
	var b := _base(_rec())
	var ask := func(rec: Dictionary, at: Vector3, to: Vector3) -> Array:
		b.look = _look(at, to)
		b.update({"r": [rec]}, 100.0, null, 0.016)
		words[b.press_prompt] = true
		return [b.press, b.press_prompt]
	var rec := _rec()
	var stack := Prop.stack_stand(rec)
	var top := Rules.stack_of(rec) + Vector3.UP * 0.5
	var load_at := Prop.load_stand(rec)
	t.eq(ask.call(rec, stack, top), [Rules.STACK, "HOLD F  THROW"], "at the stack")
	t.eq(ask.call(_rec(&"down", 2, 0, 50.0, 0.0, 50.0), stack, Rules.stack_of(rec) + Vector3.UP * 0.2), [Rules.STACK, "HOLD F  THROW"], "with one bag left too")
	t.eq(ask.call(_rec(&"down", 3, 0, 50.0, 0.0, 50.0), stack, top), [-1, ""], "nothing when all three are over")
	t.eq(ask.call(rec, stack, stack + Vector3(5, 1, 0) if Rules.side_of(rec) == 0.0 else stack + (stack - top)), [-1, ""], "nor with their back to it")
	t.eq(ask.call(rec, load_at, Rules.thing_at(rec, Rules.TAKE, 100.0)), [-1, ""], "nothing under the bundle while it is up")
	t.eq(ask.call(_rec(&"one", 0, 0, 50.0), load_at, Rules.thing_at(rec, Rules.TAKE, 100.0)), [-1, ""], "nor a hand's breadth lower")
	for taken in 2:
		var down := _rec(&"down", 0, taken, 50.0)
		t.eq(ask.call(down, load_at, Rules.thing_at(down, Rules.TAKE, 100.0)), [Rules.TAKE, "F  TAKE"], "down, while something is in it (%d)" % taken)
	var done := _rec(&"done", 0, 3, 50.0, 1.0)
	t.eq(ask.call(done, load_at, Rules.thing_at(done, Rules.TAKE, 100.0)), [-1, ""], "nothing once it is empty")
	t.eq(ask.call(done, stack, top), [-1, ""], "nor at the stack then")
	b.look = {}
	b.update({"r": [rec]}, 101.0, null, 0.016)
	t.eq(b.press, -1, "nothing with their hands full of something else")
	words.erase("")
	t.eq(words.keys(), ["HOLD F  THROW", "F  TAKE"], "and no other word")
	b.free()

## The other side of a wall, near enough and looking right at it: nothing is offered (tests/prop_counterweight.gd has the
## host's side, and every Ward's).
func test_nothing_through_a_wall(t: T) -> void:
	var tried := 0
	for seed: String in [SEED, "pz4-6", "pz4-18"]:
		var sim := Prop.Sim.new(seed)
		var rec: Dictionary = sim.rec.duplicate(true)
		rec["state"] = "down"
		rec["kind"] = "counterweight"
		var b := DangersView.new()
		_tree().root.add_child(b)
		b.setup({"ward": sim.ward})
		var offered := 0
		for what: int in [Rules.STACK, Rules.TAKE]:
			var goal := Rules.thing_at(rec, what, 100.0)
			for spot: Array in Prop.behind_a_wall(sim.ward, rec, what, 0.2):
				tried += 1
				b.look = _look(spot[0], goal)
				b.update({"r": [rec]}, 100.0, null, 0.016)
				offered += int(b.press >= 0 or b.press_prompt != "")
			b.look = _look(Prop.stack_stand(rec) if what == Rules.STACK else Prop.load_stand(rec), goal)
			b.update({"r": [rec]}, 100.0, null, 0.016)
			t.eq(b.press, what, "%s: right before it, it is offered (%d)" % [seed, what])
		t.eq(offered, 0, "%s: behind a wall never" % seed)
		b.free()
	t.check(tried > 20, "(%d places)" % tried)

func test_the_bar_fills(t: T) -> void:
	var b := _base(_rec())
	var bar := func(rec: Dictionary, ht: float, down: bool) -> float:
		b.look = _look(Prop.stack_stand(rec), Rules.stack_of(rec) + Vector3.UP * 0.4)
		b.holding = down
		b.update({"r": [rec]}, ht, null, 0.016)
		return snappedf(b.press_fill, 0.01)
	t.eq(bar.call(_rec(), 10.0, false), 0.0, "an empty bar is there before anything is pressed")
	var got: Array[float] = []
	for k in 5:
		got.append(bar.call(_rec(), 11.0 + k * Rules.THROW / 4.0, true))
	t.eq(got, [0.0, 0.25, 0.5, 0.75, 1.0] as Array[float], "it fills as F is kept down")
	var one := _rec(&"one", 1, 0, 13.1, 0.0, 13.1)
	t.eq([bar.call(one, 13.1, true), bar.call(one, 14.0, true)], [0.0, 0.0], "a bag gone over it is empty, though F is still down")
	t.eq(bar.call(one, 14.1, false), 0.0, "let go")
	bar.call(one, 14.2, true)
	t.eq(bar.call(one, 15.2, true), 0.5, "and pressed again it fills again")
	b.look = _look(Prop.load_stand(one), Rules.under_of(one) + Vector3.UP * 1.2)
	b.update({"r": [_rec(&"down", 0, 0, 10.0)]}, 20.0, null, 0.016)
	t.eq([b.press, b.press_fill], [Rules.TAKE, -1.0], "no bar at the bundle, where a press is enough")
	# F brought along from elsewhere: the host was never asked, and the bar does not say that it was.
	bar.call(_rec(), 30.0, false)
	var elsewhere := func(ht: float) -> void:
		b.look = _look(Prop.stack_stand(one), Prop.stack_stand(one) + (Prop.stack_stand(one) - Rules.stack_of(one)) + Vector3.UP * 1.65)
		b.holding = true
		b.update({"r": [_rec()]}, ht, null, 0.016)
	elsewhere.call(31.0)
	t.eq([bar.call(_rec(), 31.5, true), bar.call(_rec(), 33.0, true)], [0.0, 0.0], "F already down when they came to the stack fills nothing")
	bar.call(_rec(), 33.5, false)
	bar.call(_rec(), 34.0, true)
	elsewhere.call(35.0)
	t.eq(bar.call(_rec(), 35.5, true), 0.0, "nor after a look right away from it")
	b.free()

## On the Hanging Ward the game draws the Ward's own line over the main one: ours has to come through it, or F does
## nothing (client/main.gd press_lock works what the prompt on screen is about).
func test_the_ward_lets_the_prompt_through(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	var from := src.find("func _ward_frame(")
	var body := src.substr(from, src.find("\nfunc ", from + 5) - from)
	var at := body.find("hud.prompt = _ward_floor.prompt_line")
	t.check(at > 0 and body.find("own_prompt == dangers_view.press_prompt", at) > at, "the Ward's frame keeps it when it has no line of its own")
	t.check(body.find("dangers_view.press >= 0", at) > at, "and only while there is something to press")
	t.check(src.contains("hud.prompt != dangers_view.press_prompt"), "(and F asks for what is on screen)")

## A Ward's node as far as our sounds ask it: whether his warning is sounding.
class FakeWard:
	extends Node3D
	class FakeView:
		extends Node3D
		var colors := {}
		var load_sound := AudioStreamPlayer3D.new()
		func _init() -> void:
			load_sound.stream = View.SND_SLIDE
			add_child(load_sound)
	var view := FakeView.new()
	func _init() -> void:
		add_child(view)

## On the Hanging Ward no view is given the hidden floor plan: its walls are not there, and muffled what they do not hide.
func test_the_hidden_plan_muffles_nothing(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("dangers_view.setup({\"plan\": null if on_ward else link.plan,"), "the game gives the plan's walls on every floor but the Ward")
	var plan: Object = Prop.Session.plan_for(Prop.Run.day_seed(SEED, 0), Prop.HostRules.WARD_DEPTH, Prop.Places.FULL, true)
	var hidden := 0
	for i in 24:
		var seed := "pz4-%d" % i
		var recs := Prop.place_on(Prop.ward_of(seed), Prop.Run.day_seed(seed, 0) + ":%d" % Prop.HostRules.WARD_DEPTH)
		if recs.is_empty():
			continue
		var ear := Prop.stack_stand(recs[0]) + Vector3.UP * 1.65
		var at := Vector3(recs[0]["x"], float(recs[0]["y"]) + 0.3, recs[0]["z"])
		hidden += int(KindView.through_wall(plan, ear, at))
		t.check(not KindView.through_wall(null, ear, at), "%s: at arm's length nothing is in the way" % seed)
	t.check(hidden > 0, "(with the plan %d of 24 would be muffled)" % hidden)

# --- 3. the sounds ---------------------------------------------------------------------------------------------------------

func test_the_sounds(t: T) -> void:
	var rec := _rec()
	var b := _base(rec)
	var v: View = b._views[0]
	var plate := Vector3(rec["x"], rec["y"], rec["z"])
	var under := Rules.under_of(rec)
	var cue := func(name: String, ht: float) -> void:
		b.ht = ht
		v.event({"type": "dangerCue", "id": 0, "kind": "counterweight", "cue": name, "x": rec["x"], "y": rec["y"], "z": rec["z"], "level": 0}, ht)
	var at_ends := func() -> Array:
		var out := [0, 0]
		for p: AudioStreamPlayer3D in _heard(v):
			var g := p.global_position
			out[0 if Vector2(g.x - plate.x, g.z - plate.z).length() < Vector2(g.x - under.x, g.z - under.z).length() else 1] += 1
		return out
	var clear := func() -> void:
		for p: Node in _heard(v):
			p.free()
	cue.call("taut", 1.0)
	_run(b, rec, 1.0, 1.05)
	t.eq(at_ends.call(), [1, 1], "the rope creaks at both of its ends: whoever stands at one hears it answer")
	t.check(_heard(v).all(func(p: AudioStreamPlayer3D) -> bool: return p.stream is AudioStreamWAV and (p.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED), "once, not on and on")
	_run(b, rec, 1.05, 2.0)
	t.eq(_heard(v).size(), 0, "and it is over within the second")
	cue.call("haul", 5.0)
	_run(b, rec, 5.0, 5.05)
	t.eq(at_ends.call(), [1, 2], "two weights: a creak, and the pulley's pawl at the bundle")
	clear.call()
	_run(b, rec, 5.05, 8.0)
	clear.call()
	cue.call("rise", 9.0)
	_run(b, rec, 9.0, 9.05)
	t.eq(at_ends.call(), [1, 2], "the same going up, softer")
	clear.call()
	_run(b, rec, 9.05, 11.0)
	clear.call()
	cue.call("thud", 12.0)
	t.eq(_heard(v).size(), 0, "a bag is not heard before it lands")
	_run(b, rec, 12.0, 12.0 + View.FLY + 0.05)
	t.eq(at_ends.call(), [1, 0], "then it is, at the plate")
	var thud: AudioStreamPlayer3D = _heard(v)[0]
	t.check(thud.stream == View.SND_THUD and thud.max_distance >= Rules.THUD_LOUD, "as far as the Rigger hears it and further (%.0f m)" % thud.max_distance)
	clear.call()
	# Under a bag the rope creaks when the bag lands and the plate gives, not while it flies.
	cue.call("thud", 14.0)
	cue.call("taut", 14.0)
	_run(b, rec, 14.0, 14.0 + View.FLY - 0.08)
	t.eq(_heard(v).size(), 0, "nothing creaks while a bag flies")
	_run(b, rec, 14.0 + View.FLY - 0.08, 14.0 + View.FLY + 0.05)
	t.eq(at_ends.call(), [2, 1], "it lands, and the rope creaks at both ends")
	clear.call()
	# The Ward's own warning is the Rigger's alone: while it sounds the rope keeps still, and the bag is heard as ever.
	var his := FakeWard.new()
	_tree().root.add_child(his)
	(b._ctx as Dictionary)["ward_node"] = his
	his.view.load_sound.play()
	t.check(his.view.load_sound.playing, "(his line is loading)")
	cue.call("thud", 16.0)
	cue.call("haul", 16.0)
	_run(b, rec, 16.0, 16.0 + View.FLY + 0.05)
	t.check(_heard(v).all(func(p: AudioStreamPlayer3D) -> bool: return p.stream == View.SND_THUD or p.stream == View.SND_PAWL) and at_ends.call()[0] == 1, "no creak of ours over his")
	his.view.load_sound.stop()
	clear.call()
	_run(b, rec, 16.4, 18.0)
	clear.call()
	cue.call("taut", 18.0)
	_run(b, rec, 18.0, 18.05)
	t.eq(at_ends.call(), [1, 1], "and with him still again it creaks")
	clear.call()
	(b._ctx as Dictionary).erase("ward_node")
	his.free()
	_run(b, rec, 18.05, 20.0)
	clear.call()
	cue.call("slide", 20.0)
	_run(b, rec, 20.0, 21.0)
	t.check(_heard(v).any(func(p: AudioStreamPlayer3D) -> bool: return p.stream == View.SND_SLIDE) and _heard(v).any(func(p: AudioStreamPlayer3D) -> bool: return p.stream == View.SND_THUD), "sliding back: the slide, then the thud")
	t.check(_heard(v).all(func(p: AudioStreamPlayer3D) -> bool: return p.volume_db <= Sfx.BASE_DB and p.max_db <= 0.0), "nothing over its file")
	clear.call()
	b.me = "ann"
	for e: Array in [["dangerFound", "ann", 2], ["dangerFound", "bob", 1], ["dangerFlare", "ann", 1], ["dangerCarton", "bob", 1]]:
		v.event({"type": e[0], "id": 0, "playerId": e[1]}, 30.0)
		t.eq(_heard(v).size(), e[2], "%s for %s" % [e[0], e[1]])
		clear.call()
	for s: AudioStream in [View.SND_THUD, View.SND_SLIDE, View.SND_CREAK, View.SND_PAWL]:
		t.check(float(KindView.measure(Roost.as_wav(s))["loud_db"]) <= -16.1, "%s: under the voice" % s.resource_path.get_file())
	b.free()

# --- 4. over the network -------------------------------------------------------------------------------------------------------

func test_it_crosses_the_wire(t: T) -> void:
	for row: Array in [[_rec(), 0, 0], [_rec(&"down", 3, 1, 1234.567, 0.13, 1230.05, 900.25), 3, 1], [_rec(&"done", 2, 3, 99.0, 1.0), 2, 3]]:
		var rec: Dictionary = row[0]
		var block := {"r": [rec], "dark": [], "doors": [], "solids": [], "fx": [], "pins": [], "prompts": []}
		var back: Variant = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(block))))
		var got: Dictionary = back["r"][0]
		t.eq([Rules.bags_on(got), Rules.taken(got), Rules.is_carton(got), Rules.side_of(got), str(got["state"])], [row[1], row[2], Rules.is_carton(rec), Rules.side_of(rec), str(rec["state"])], "%s: what is packed into one number comes out of it" % rec["state"])
		for ht: float in [0.0, 0.7, 30.0]:
			t.check(absf(Rules.fall_of(got, float(rec["since"]) + ht) - Rules.fall_of(rec, float(rec["since"]) + ht)) < 0.005 and Rules.hook_of(got, 5000.0).distance_to(Rules.hook_of(rec, 5000.0)) < 0.01, "%s: and the bundle hangs there too" % rec["state"])

## Every client's own view, fed what its own client has.
class Screens:
	var g: Prop.Game
	var views := {}
	func _init(game: Prop.Game) -> void:
		g = game
		for id: String in g.clients:
			add(id)
	func add(id: String) -> void:
		var v := DangersView.new()
		Me._tree().root.add_child(v)
		v.setup({"ward": g.ward()})
		v.me = id
		views[id] = v
	func block(id: String) -> Variant:
		return (g.clients[id].latest as Dictionary).get("dangers") if g.clients[id].latest is Dictionary else null
	func rec(id: String) -> Dictionary:
		var b: Variant = block(id)
		if b is Dictionary:
			for r: Dictionary in b["r"]:
				if str(r["kind"]) == "counterweight":
					return r
		return {}
	func view(id: String) -> View:
		for v: Node in (views[id] as DangersView)._views.values():
			if v is View:
				return v
		return null
	func draw() -> void:
		for id: String in views:
			var c: Prop.Client = g.clients[id]
			(views[id] as DangersView).update(block(id), c.clock.host_time(g.now), null, Prop.Game.STEP)
	func secs(s: float) -> void:
		for _k in ceili(s / Prop.Game.STEP):
			g.tick()
			draw()
	func close() -> void:
		for v: DangersView in views.values():
			v.free()

func test_over_the_network(t: T) -> void:
	for delay: float in [0.0, 0.2]:
		var tag := "%d ms each way" % roundi(delay * 1000.0)
		var far := 0.5 + 2.0 * delay
		var g := Prop.Game.new(SEED, ["ann", "bob"], true, {"rigger.steps_reach": 0.0, String(Rules.S_THUD): 0.0, String(Rules.S_CREAK): 0.0}, delay)
		var s := Screens.new(g)
		s.secs(1.0)
		var rec := g.rec()
		var on := Vector3(rec["x"], rec["y"], rec["z"])
		t.check(s.view("ann") != null and s.view("bob") != null, "%s: both screens draw it" % tag)
		g.go("ann", Prop.stack_stand(rec), Rules.stack_of(rec))
		g.go("bob", Prop.load_stand(rec), Rules.under_of(rec))
		s.secs(far)
		# Held as long as the bar on ann's own screen says, plus nothing: the line's delay takes no part of it.
		g.ops["ann"] = Rules.STACK
		g.held["ann"] = true
		s.secs(Rules.THROW + 0.15)
		g.held.erase("ann")
		s.secs(far)
		t.eq([Rules.bags_on(g.rec()), Rules.bags_on(s.rec("bob"))], [1, 1], "%s: one bag, on both ends of the line" % tag)
		g.go("ann", on + Vector3(0, 0, 0))
		s.secs(Rules.TRAVEL + 1.0 + far)
		t.eq(StringName(str(s.rec("bob")["state"])), &"down", "%s: ann on the plate, bob sees it down" % tag)
		var host_hook := Rules.hook_of(g.rec(), g.host.state.t)
		for id: String in ["ann", "bob"]:
			t.check(s.view(id).bundle.global_position.distance_to(host_hook) < 0.03, "%s: %s's screen has it where the host has it" % [tag, id])
		# ann's line goes dead as she stands on it: her weight goes with her.
		g.net.disconnect_peer("ann")
		g.clients.erase("ann")
		(s.views["ann"] as DangersView).free()
		s.views.erase("ann")
		s.secs(3.0 + far)
		t.eq(g.state(), &"one", "%s: a player who drops out is no weight" % tag)
		t.eq(StringName(str(s.rec("bob")["state"])), &"one", "%s: and bob sees it go up" % tag)
		# bob throws a second bag. Somebody who comes now (ann again: a player who dropped out returns as a new one) finds
		# it as it stands, and what happens next reaches them too.
		g.go("bob", Prop.stack_stand(rec), Rules.stack_of(rec))
		s.secs(far)
		g.ops["bob"] = Rules.STACK
		g.held["bob"] = true
		s.secs(Rules.THROW + 0.15)
		g.held.erase("bob")
		s.secs(Rules.TRAVEL + far)
		g.bodies["cy"] = g.bodies["bob"]
		g.yaws["cy"] = 0.0
		g.join("cy")
		s.add("cy")
		s.secs(1.5 + far)
		t.eq([str(s.rec("cy").get("state", "")), Rules.bags_on(s.rec("cy")) if not s.rec("cy").is_empty() else -1], ["down", 2], "%s: one who joins now has it down, two bags on" % tag)
		t.check(s.view("cy") != null and s.view("cy").bundle.global_position.distance_to(Rules.hook_of(g.rec(), g.host.state.t)) < 0.03, "%s: and draws it there" % tag)
		g.go("bob", Prop.load_stand(rec), Rules.under_of(rec))
		s.secs(far)
		# bob takes both.
		for k in 2:
			g.ops["bob"] = Rules.TAKE
			s.secs(0.2 + far)
			t.eq([Rules.taken(g.rec()), Rules.taken(s.rec("cy"))], [[1, 3][k], [1, 3][k]], "%s: taken once, and gone on the other screen" % tag)
		t.check(not s.view("cy").envelope.visible and not s.view("cy").gift.visible, "%s: nothing is drawn in it" % tag)
		t.eq([g.events("dangerFound").size(), g.events("dangerFlare").size() + g.events("dangerCarton").size()], [1, 1], "%s: paid once" % tag)
		s.close()
