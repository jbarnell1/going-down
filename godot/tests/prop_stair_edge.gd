# A player at the very top edge of a stair (sim/move.gd on_own_side, net/protocol.gd q_body, net/host.gd): a place on
# the wire is whole centimetres, and rounding must not carry anyone over the edge to where nobody can stand, or no
# resident could come for them.
#   - on every stair of every place, from both sides of the edge, wherever the feet are within the last centimetre:
#     the rounded body is in the player's own cell on their own level, at most 1 cm further off than rounding alone
#     puts it, and the floor's landing has a way there;
#   - no other body is changed by it;
#   - through a real host: walking, creeping and sprinting over the edge both ways with a stop on it, the host has the
#     player within 1.5 cm of their screen, always where one can stand, and refuses no step; and it puts nobody
#     over the edge either.
# Run alone: npm run godot:test -- prop_stair_edge
extends RefCounted

const T = preload("res://tests/t.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Protocol = preload("res://net/protocol.gd")
const Harness = preload("res://tests/net_harness.gd")
const Client = preload("res://net/client.gd")
const Run = preload("res://sim/run.gd")
const Rng = preload("res://sim/rng.gd")

const RADIUS := 0.3
const GAITS: Array[String] = ["walk", "creep", "sprint"]

## Every place, the Clinic in both its layouts, the second cycle's floors too: [name, depth, deck].
static func floors() -> Array:
	var deck := Places.with_reactor(Places.with_cycles(Places.FULL))
	return [["prison", 0, deck], ["clinic ring", 1, deck], ["clinic second", 2, Places.with_skeletons(deck)], ["annex", 3, deck], ["playroom", 4, deck],
		["arboretum", 5, deck], ["reactor", 7, deck], ["annex", 10, deck], ["playroom", 11, deck]]

## The top edge of `st`: {"at": Vector2 its middle, "dir": Vector2 upwards}.
static func top_of(plan: Floor.FloorPlan, st: Floor.Stair) -> Dictionary:
	var s := float(plan.cell_size)
	var v := Vector2(Floor.dir_dx(st.dir), Floor.dir_dy(st.dir))
	return {"at": (Vector2(st.x + 0.5, st.y + 0.5) + v * (st.length - 0.5)) * s, "dir": v}

func test_every_stair_from_both_sides(t: T) -> void:
	var seeds := 2 if t.quick else 20
	for row: Array in floors():
		var stairs := 0
		var turned := 0
		var layouts := {}
		for i in seeds:
			var plan := Places.generate("edge-%d" % i, row[1], row[2])
			layouts[String(plan.skeleton)] = true
			var dist := Floor.distances_from(plan, plan.landing)
			for st: Floor.Stair in plan.stairs:
				stairs += 1
				var top := top_of(plan, st)
				var up: Vector2 = top["dir"]
				var side := Vector2(-up.y, up.x)
				for mm: float in [-9.9, -5.1, -4.9, -2.0, -0.01, 0.01, 2.0, 4.9, 5.1, 9.9]:
					for off: float in [-0.68, -0.1234, 0.0, 0.5055]:
						var p: Vector2 = top["at"] + up * mm / 1000.0 + side * off
						var level := 0 if mm < 0.0 else 1
						var b := Move.Body.make(p.x, p.y, level, Move.feet_height(plan, level, p.x, p.y))
						var own := Move.cell_of(plan, b)
						var alone := Protocol.q_body(b)
						var q := Protocol.q_body(b, plan)
						var c := Move.cell_of(plan, q)
						var tag := "%s %s stair %d,%d %s, %.2f mm from the edge on level %d" % [row[0], plan.seed, st.x, st.y, st.dir, mm, level]
						turned += int(not q.same(alone))
						if not Floor.is_walkable(plan, own.level, own.x, own.y):
							t.check(false, "%s: not a place to stand to begin with" % tag)
							continue
						t.check(c.equals(own), "%s: the wire has them in cell %d,%d level %d, they are in %d,%d" % [tag, c.x, c.y, c.level, own.x, own.y])
						t.check(dist[Floor.pos_index(plan, c)] >= 0, "%s: no way there" % tag)
						t.check(Vector2(q.x - b.x, q.z - b.z).length() < 0.0151 and absf(q.y - Move.feet_height(plan, q.level, q.x, q.z)) < 0.02, "%s: moved too far" % tag)
						t.check(Protocol.q_body(q, plan).same(q), "%s: rounding it again moves it" % tag)
		t.note("%s, floor %d: %d stairs, %d of the places were put back, layouts %s" % [row[0], row[1], stairs, turned, layouts.keys()])
		if String(row[0]).begins_with("clinic") or row[0] in ["annex", "playroom"]:
			t.check(stairs > 0 and turned > 0, "%s: there are stairs, and rounding does carry some over" % row[0])

func test_no_other_body_is_changed(t: T) -> void:
	for row: Array in floors():
		var plan := Places.generate("edge-other", row[1], row[2])
		var tops: Array = []
		for st: Floor.Stair in plan.stairs:
			tops.append(top_of(plan, st))
		var rng := Rng.make_rng("edge-other:%d" % int(row[1]))
		for _k in 400:
			# As often on a cell's very line as not.
			var x := float(rng.int_in(0, plan.width * 2)) + (0.0 if rng.chance(0.5) else rng.next())
			var z := float(rng.int_in(0, plan.height * 2)) + (0.0 if rng.chance(0.5) else rng.next())
			var near := tops.any(func(top: Dictionary) -> bool: return (top["at"] as Vector2).distance_to(Vector2(x, z)) < 1.6)
			var b := Move.Body.make(x, z, rng.int_in(0, 1), rng.next() * 3.2)
			if not near:
				t.check(Protocol.q_body(b, plan).same(Protocol.q_body(b)), "%s: a body at %.3f, %.3f level %d is changed" % [row[0], x, z, b.level])
	var line := Move.Body.make(4.0, 4.0, 0, 0.0)
	t.check(Move.on_own_side(null, line) == line, "without a floor (the Hanging Ward) nothing is changed")

## A player's own screen walks over a stair's edge and back, through a real host.
func test_through_a_real_host(t: T) -> void:
	var stops := 0
	var dirs := {}
	var dirs_seen := 0
	for i in (3 if t.quick else 5):
		var h := Harness.new("edge-net-%d" % i, 1, Harness.zero())
		h.run(1.0)
		var plan := h.host.state.plan
		var m := h.machines[1]
		var c := m.client
		for st: Floor.Stair in plan.stairs:
			var top := top_of(plan, st)
			var up: Vector2 = top["dir"]
			if t.quick and dirs.has(st.dir):
				continue
			dirs[st.dir] = true
			dirs_seen += 1
			# In the quick set one stair of each direction, each at one pace.
			for gait: String in ([GAITS[dirs_seen % 3]] if t.quick else GAITS):
				var speed: float = {"walk": 3.0, "creep": 1.2, "sprint": 5.0}[gait]
				var tag := "%s stair %d,%d %s, %s" % [plan.seed, st.x, st.y, st.dir, gait]
				var start: Vector2 = top["at"] - up * 1.2
				var body := Move.Body.make(start.x, start.y, 0, Move.feet_height(plan, 0, start.x, start.y))
				# Put there by the host.
				var place := _put(h, m, body)
				t.check(place != null and Move.cell_of(plan, place).equals(Move.cell_of(plan, body)), "%s: put on the stair" % tag)
				var clamped := h.host.stats.clamped_inputs
				for way: float in [1.0, -1.0]:
					for stop: float in [-0.004, -0.0007, 0.0007, 0.004]:
						# To the stop, `stop` metres past the edge on the way walked, stand there, then on to a metre past it.
						for goal: float in [stop * way, way * 1.1, -way * 1.1]:
							var stood := 0.0
							for _k in 240:
								var to: Vector2 = top["at"] + up * goal - Vector2(body.x, body.z)
								var d := to.dot(up)
								var step := clampf(d, -speed * Harness.FRAME, speed * Harness.FRAME)
								if absf(d) > 1e-9:
									body = Move.move_with_collision(plan, body, up.x * step, up.y * step, RADIUS)
								else:
									stood += Harness.FRAME
								_frame(h, m, body, gait if stood == 0.0 else "walk")
								if stood > 0.15:
									break
							var held := h.host._players[c.id].body as Move.Body
							var cell := Move.cell_of(plan, held)
							stops += 1
							t.check(Floor.is_walkable(plan, cell.level, cell.x, cell.y) and cell.equals(Move.cell_of(plan, body)), "%s: stopped %.2f mm past the edge going %s, the host has them in %d,%d level %d" % [tag, goal * 1000.0, "up" if way > 0.0 else "down", cell.x, cell.y, cell.level])
							t.check(Vector2(held.x - body.x, held.z - body.z).length() < 0.0151 and held.level == body.level, "%s: the host has them where their screen does" % tag)
				t.eq(h.host.stats.clamped_inputs, clamped, "%s: no step was refused" % tag)
				# Put within the edge's last half centimetre by the host (a danger's or a resident's hold ends there).
				for mm: float in [-3.0, 3.0]:
					var at: Vector2 = top["at"] + up * mm / 1000.0
					var lv := 0 if mm < 0.0 else 1
					var got := _put(h, m, Move.Body.make(at.x, at.y, lv, Move.feet_height(plan, lv, at.x, at.y)))
					var gc := Move.cell_of(plan, got) if got != null else null
					t.check(gc != null and Floor.is_walkable(plan, gc.level, gc.x, gc.y), "%s: put %.0f mm from the edge, their screen has a place to stand" % [tag, mm])
	t.check((dirs.has(&"e") or dirs.has(&"s")) and (dirs.has(&"w") or dirs.has(&"n")), "stairs that climb towards + and towards -")
	t.note("%d stops, stairs that climb %s" % [stops, dirs.keys()])

## One frame of `m`'s own screen with its body at `body`, the host and the link run up to it. The placement, if any.
static func _frame(h: Harness, m: Harness.Machine, body: Move.Body, gait: String) -> Move.Body:
	h.g += Harness.FRAME
	h.net.now = h.g
	_hold(h)
	h.host.update(h.g)
	m.client.receive(h.g + m.offset)
	var lf := Client.LocalFrame.new()
	lf.body = body
	lf.gait = gait
	return m.client.frame(h.g + m.offset, lf).placed

## Nobody is caught meanwhile and no lift comes: the resident sleeps and the car is away.
static func _hold(h: Harness) -> void:
	var s := h.host.state.copy()
	s.phase = &"away"
	s.orderly = s.orderly.copy()
	s.orderly.mode = &"waiting"
	s.orderly.path = []
	h.host.state = s

## The host puts `m`'s player at `body`; returns where their screen is told they are.
static func _put(h: Harness, m: Harness.Machine, body: Move.Body) -> Move.Body:
	h.host._place(m.client.id, body, h.host.state.depth, h.host.state)
	var told: Move.Body = null
	var at := body
	for _k in 40:
		var placed := _frame(h, m, at, "walk")
		if placed != null:
			told = placed
			at = placed
	return told
