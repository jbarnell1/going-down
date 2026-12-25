# No puzzle is worked through a wall (sim/dangers/reach.gd): the two-view lock, the breakers and the standpipes, over many
# floors of the game's own. (The counterweight asks the same function; tests/prop_counterweight.gd has every Ward's walls.)
#   1. Wherever somebody can stand with a wall between them and the thing, no screen offers F and the host takes none;
#      wherever nothing is between, both do; and what a screen offers the host never refuses for a wall.
#   2. The same in a real game, F pressed and kept down, and on a real screen.
#   3. A door the floor has shut is a wall while it is shut (the badge doors).
#   4. A hand on it already is not lost by four centimetres at a door's edge.
# Whether a wall is between is told here from the walls a body walks into (sim/walls.gd), not from the rules' own sight.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Walls = preload("res://sim/walls.gd")
const Dangers = preload("res://sim/dangers.gd")
const Reach = preload("res://sim/dangers/reach.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const LockProp = preload("res://tests/prop_lens_lock.gd")
const CutProp = preload("res://tests/prop_breakers.gd")
const PipeProp = preload("res://tests/prop_standpipes.gd")
const Lock = preload("res://sim/dangers/lens_lock.gd")
const Cut = preload("res://sim/dangers/breakers.gd")
const Pipes = preload("res://sim/dangers/standpipes.gd")

const EYE := 1.65
const BODY := 0.3
## More than the rules see round a wall's end: Reach.PART, Reach.GIVE and the slack of their own sight at a corner.
const BEND := 0.27
const OPEN := 0
const WALL := 1
const CORNER := 2
const EDGE := 3
const PARTLY := 4
## Floors known to have places with a wall between, looked at first where only a few are.
const KNOWN := {"lens_lock": [0, 15, 25, 22, 8, 35], "breakers": [7, 12, 8, 14, 1, 33], "standpipes": [2, 7, 13, 17, 33, 38]}
const KINDS: Array[String] = ["lens_lock", "breakers", "standpipes"]
const RULES := {"lens_lock": Lock, "breakers": Cut, "standpipes": Pipes}
const PROPS := {"lens_lock": LockProp, "breakers": CutProp, "standpipes": PipeProp}
## The states with something to work, by the state a record is placed in.
const WORKED := {"lens_lock shut": [&"shut", &"open"], "breakers up": [&"up"], "breakers shut": [&"shut", &"open"], "standpipes shut": [&"shut", &"free", &"open"]}

## Whether a straight way from `a` to `b` meets a wall, `less` metres or more from the end of that piece of it.
static func _meets(segs: PackedFloat64Array, a: Vector2, b: Vector2, less := 0.0) -> bool:
	for i in range(0, segs.size(), 4):
		var p := Vector2(segs[i], segs[i + 1])
		var q := Vector2(segs[i + 2], segs[i + 3])
		var in_ := (q - p).normalized() * less
		if Geometry2D.segment_intersects_segment(a, b, p + in_, q - in_) != null:
			return true
	return false

## 0: nothing between. WALL: a wall, and no way round its end within BEND of the straight one either. CORNER: a building's
## corner or a wall's end hides it, its middle and a hand's breadth to either side. PARTLY: its middle is hidden and one
## side of it is not. EDGE: between those two, too near to tell.
static func between(segs: PackedFloat64Array, a: Vector2, b: Vector2) -> int:
	if not _meets(segs, a, b):
		return 0
	var side := (b - a).orthogonal().normalized()
	for along: float in [0.1, 0.25, 0.5, 0.75, 0.9]:
		for off: float in [-BEND, -BEND * 0.5, BEND * 0.5, BEND]:
			var via := a.lerp(b, along) + side * off
			if not _meets(segs, a, via) and not _meets(segs, via, b):
				if not _meets(segs, a, b - side * Reach.PART) or not _meets(segs, a, b + side * Reach.PART):
					return PARTLY
				for by: float in [0.0, -Reach.PART, Reach.PART]:
					if not _meets(segs, a, b + side * by, 0.11):
						return EDGE
				return CORNER
	return WALL

## Every place round thing `i` where somebody can stand and would be offered it if there were no walls:
## [feet, the way they look, what is between]. `far`: how far from it on the ground, in place of what a screen offers.
static func spots(s: Run.RunState, rules: GDScript, rec: Dictionary, i: int, step: float, far := 0.0) -> Array:
	var out: Array = []
	var solids := Run.solids_in(s)
	var level := int(rec["level"])
	var at: Vector3 = rules.thing_at(rec, i)
	var goal := Vector2(at.x, at.z)
	var n := roundi(maxf(far, rules.REACH) / step)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var x := at.x + ix * step
			var z := at.z + iz * step
			var eye := Vector3(x, float(rec["y"]) + EYE, z)
			var look := looking(eye, at)
			if (rules.aimed(rec, eye, look["yaw"], look["pitch"]) != i if far <= 0.0 else Vector2(x, z).distance_to(goal) > far) or not Move.clear_at(s.plan, solids, level, x, z, BODY):
				continue
			var from := Vector2(x, z)
			var cs := float(s.plan.cell_size)
			var segs := Walls.segments_near(s.plan, level, int(floor(x / cs)), int(floor(z / cs)))
			out.append([Move.Body.make(x, z, level, float(rec["y"])), look["yaw"], between(segs, from, goal)])
	return out

static func looking(eye: Vector3, at: Vector3, level := 0) -> Dictionary:
	var d := at - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": level}

static func eye_of(b: Move.Body) -> Vector3:
	return Vector3(b.x, b.y + EYE, b.z)

static func _who(b: Move.Body, yaw: float) -> Dangers.Api.Who:
	var w := Dangers.Api.Who.new()
	w.id = "a"
	w.up = true
	w.body = b
	w.yaw = yaw
	return w

static func _tick_of(s: Run.RunState, doors: Array = []) -> Dangers.Api.Tick:
	var k := Dangers.Api.Tick.new()
	k.plan = s.plan
	k._shut = func() -> Array: return doors
	return k

## A floor's records of `kind`, one for every state it can be worked in.
static func records(s: Run.RunState, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec: Dictionary in PROPS[kind]._records(s):
		for state: StringName in WORKED.get("%s %s" % [kind, rec["state"]], []):
			var r := rec.duplicate(true)
			r["state"] = state
			out.append(r)
	return out

# --- 1. every floor, every place -------------------------------------------------------------------------------

func _over_the_floors(t: T, kind: String) -> void:
	var rules: GDScript = RULES[kind]
	var floors := 0
	var walled_floors := 0
	var n := {OPEN: 0, WALL: 0, CORNER: 0, EDGE: 0, PARTLY: 0}
	var edges := 0
	var bad := {}
	var wrong := func(what: String, seed: String) -> void:
		if not (bad.get(what, []) as Array).has(seed):
			bad[what] = bad.get(what, []) + [seed]
	var looked: Array = (KNOWN[kind] as Array).slice(0, 2) + range(60, 64) if t.quick else range(150 if t.full else 40)
	for f: int in looked:
		var seed := "%s-%d" % [kind, f]
		var s: Run.RunState = PROPS[kind]._floor_of(seed, [kind])
		var k := _tick_of(s)
		var some := false
		var here := 0
		for rec in records(s, kind):
			some = true
			for i: int in rules.open_things(rec):
				var at: Vector3 = rules.thing_at(rec, i)
				# Right before it, a step off, always.
				var out := Vector3(sin(float(rec["yaw"])), 0, cos(float(rec["yaw"])))
				if kind == "standpipes" and i < Pipes.LID:
					var yaw := Pipes.pipe_yaw(int(rec["n"][i]))
					out = Vector3(sin(yaw), 0, cos(yaw))
				var stand := at + out * 0.75
				var b := Move.Body.make(stand.x, stand.z, int(rec["level"]), float(rec["y"]))
				if Reach.walled(s.plan, [], at, eye_of(b)) or not rules.may_work(rec, i, _who(b, atan2(out.x, out.z)), k):
					wrong.call("not offered or not taken right before it", seed)
				for spot: Array in spots(s, rules, rec, i, 0.2 if t.quick and kind != "standpipes" else 0.1):
					var eye := eye_of(spot[0])
					var offered := not Reach.walled(s.plan, [], at, eye)
					var kept := not Reach.walled(s.plan, [], at, eye, true)
					var taken: bool = rules.may_work(rec, i, _who(spot[0], spot[1]), k)
					n[spot[2]] += 1
					match int(spot[2]):
						WALL:
							here += 1
							if offered or kept:
								wrong.call("offered through a wall", seed)
							if taken:
								wrong.call("the host takes it through a wall", seed)
						CORNER:
							here += 1
							if offered:
								wrong.call("offered round a corner that hides it", seed)
						OPEN, PARTLY:
							if not offered:
								wrong.call("not offered with it in sight", seed)
					if taken != kept:
						wrong.call("the host and a hand on it differ", seed)
					if offered and not taken:
						wrong.call("offered and refused", seed)
					# The last place it is offered on the way to each side, and four centimetres from there.
					if offered:
						for way in Reach.WAYS:
							if not Reach.walled(s.plan, [], at, eye + way * 0.2):
								continue
							var seen := eye
							var not_seen := eye + way * 0.2
							for _n in 6:
								var mid := (seen + not_seen) * 0.5
								if Reach.walled(s.plan, [], at, mid):
									not_seen = mid
								else:
									seen = mid
							edges += 1
							for by in Reach.WAYS:
								if Reach.walled(s.plan, [], at, seen + by * Reach.GIVE, true):
									wrong.call("lost by four centimetres", seed)
		floors += int(some)
		walled_floors += int(here > 0)
	t.eq(bad, {}, "%s: before it always, through a wall never" % kind)
	# (In the Arboretum every pipe stands out in a clearing: only a building's corner can come between.)
	var hidden: int = n[CORNER] if kind == "standpipes" else n[WALL]
	t.check(floors * 10 >= looked.size() * 8 and n[OPEN] > floors * 50 and hidden > 0 and (edges > 0 and n[PARTLY] > 0 or kind != "standpipes"), "(%d floors, %s, %d edges)" % [floors, n, edges])
	t.note("%s: %d floors, on %d of them places behind a wall: %d, and %d behind a corner; %d with nothing between, %d with half of it in sight, %d edges" % [kind, floors, walled_floors, n[WALL], n[CORNER], n[OPEN], n[PARTLY], edges])

func test_the_two_view_lock(t: T) -> void:
	_over_the_floors(t, "lens_lock")

func test_the_breakers(t: T) -> void:
	_over_the_floors(t, "breakers")

func test_the_standpipes(t: T) -> void:
	_over_the_floors(t, "standpipes")

# --- 2. a real game and a real screen --------------------------------------------------------------------------

static func _told(rig: Object, kind: String) -> Array:
	var said: Array = rig.events.filter(func(e: Dictionary) -> bool: return e["type"] in ["dangerCue", "dangerNoise"])
	return [PROPS[kind]._records(rig.s).map(func(r: Dictionary) -> Array: return [r["state"], str(r["n"])]), said.size()]

## F pressed at thing `i` and kept down two seconds from where `b` stands; whether anything came of it.
static func _worked(rig: Object, kind: String, rec: Dictionary, i: int, b: Array) -> bool:
	rig.at["a"] = b
	rig.tick()
	var was := _told(rig, kind)
	rig.press["a"] = i
	if kind == "standpipes":
		rig.held["a"] = true
	rig.tick(40)
	if kind == "standpipes":
		rig.held.erase("a")
	rig.tick()
	return _told(rig, kind) != was

## Whether nothing of thing `i` can be had from there, four centimetres beside it neither.
static func _hidden(s: Run.RunState, at: Vector3, spot: Array) -> bool:
	return spot[2] == WALL or spot[2] == CORNER and Reach.walled(s.plan, [], at, eye_of(spot[0]), true)

func test_in_a_real_game(t: T) -> void:
	for kind in KINDS:
		var rules: GDScript = RULES[kind]
		var tried := 0
		var games := 0
		for f: int in KNOWN[kind].slice(0, 2 if t.quick else 6):
			var rig: Object = PROPS[kind].Rig.new("%s-%d" % [kind, f], ["a"] as Array[String])
			for rec: Dictionary in PROPS[kind]._records(rig.s):
				for i: int in rules.open_things(rec):
					var all := spots(rig.s, rules, rec, i, 0.1)
					var behind := all.filter(func(e: Array) -> bool: return _hidden(rig.s, rules.thing_at(rec, i), e))
					if behind.is_empty():
						continue
					games += 1
					# The lamp over the cabinet burns: its door is tried, not opened.
					var thing: int = Cut.TRY if i == Cut.DOOR and kind == "breakers" else i
					for spot: Array in [behind[0], behind[behind.size() / 2], behind[-1]]:
						tried += 1
						t.check(not _worked(rig, kind, rec, thing, [spot[0], spot[1]]), "%s-%d: thing %d answers nobody behind a wall" % [kind, f, i])
					var open := all.filter(func(e: Array) -> bool: return e[2] == OPEN)
					t.check(not open.is_empty() and _worked(rig, kind, rec, thing, [open[0][0], open[0][1]]), "%s-%d: and thing %d answers who has nothing between" % [kind, f, i])
					break
		t.check(games >= 2 and tried >= 6, "(%s: %d games, %d places)" % [kind, games, tried])

func test_on_a_real_screen(t: T) -> void:
	for kind in KINDS:
		var rules: GDScript = RULES[kind]
		var n := {OPEN: 0, WALL: 0, CORNER: 0}
		var wrong := {OPEN: 0, WALL: 0, CORNER: 0}
		for f: int in KNOWN[kind].slice(0, 2) if t.quick else KNOWN[kind] + range(40, 60):
			var s: Run.RunState = PROPS[kind]._floor_of("%s-%d" % [kind, f], [kind])
			var b := DangersView.new()
			(Engine.get_main_loop() as SceneTree).root.add_child(b)
			b.setup({"plan": s.plan})
			var block: Dictionary = Dangers.block(s)
			for rec in records(s, kind):
				for row: Dictionary in block["r"]:
					if row["id"] == rec["id"]:
						row["state"] = String(rec["state"])
				for i: int in rules.open_things(rec):
					for spot: Array in spots(s, rules, rec, i, 0.1 if kind == "standpipes" else 0.2):
						if spot[2] in [EDGE, PARTLY]:
							continue
						# From afar first: no hand is on anything as they come.
						b.look = {}
						b.update(block, 100.0, null, 0.016)
						b.look = looking(eye_of(spot[0]), rules.thing_at(rec, i), int(rec["level"]))
						b.update(block, 100.0, null, 0.016)
						n[spot[2]] += 1
						wrong[spot[2]] += int((b.press >= 0 or b.press_prompt != "") != (spot[2] == OPEN))
			b.free()
		t.eq(wrong, {OPEN: 0, WALL: 0, CORNER: 0}, "%s: not offered with nothing between, offered through a wall, round a corner" % kind)
		t.check(n[OPEN] > 100 and n[WALL] + n[CORNER] > 0, "(%s: %s)" % [kind, n])
		t.note("%s on a screen: %d places with nothing between, %d behind a wall, %d behind a corner" % [kind, n[OPEN], n[WALL], n[CORNER]])

# --- 3. a shut door --------------------------------------------------------------------------------------------

## The badge doors stand on the breakers' floors. The placement keeps a panel out of reach of every doorway, so here one is
## moved to face a doorway of its own floor from the other side: through the open one F works, through the same one shut it
## does not, on the host and on the screen, and another door shut is nothing to it.
func test_a_shut_door_is_a_wall(t: T) -> void:
	var rig: Object = CutProp.Rig.new("breakers-0", ["a"] as Array[String])
	var plan: Floor.FloorPlan = rig.s.plan
	var view := DangersView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	view.setup({"plan": plan})
	var at_home: Array = rig.s.dangers.doors
	var level := int(rig.panel()["level"])
	var here := plan.doors.filter(func(d: Floor.Door) -> bool: return d.level == level)
	var row := func(d: Floor.Door) -> Array: return [d.level, d.ax, d.ay, d.bx, d.by, rig.s.t + 1000.0, 0]
	var tried := 0
	for n in mini(here.size() - 1, 4 if t.quick else 20):
		var d: Floor.Door = here[n]
		var middle := Vector2(d.ax + d.bx + 1, d.ay + d.by + 1)
		var way := Vector2(d.bx - d.ax, d.by - d.ay)
		var foot := middle + way * 0.9
		var rec: Dictionary = rig.s.dangers.records.filter(func(r: Dictionary) -> bool: return r["id"] == rig.panel()["id"])[0]
		rec["x"] = foot.x
		rec["z"] = foot.y
		rec["yaw"] = atan2(-way.x, -way.y)
		var feet := middle - way * 0.6
		var stand := Move.Body.make(feet.x, feet.y, level, float(rec["y"]))
		var look := looking(eye_of(stand), Cut.thing_at(rec, Cut.SWITCH + 1), level)
		tried += 1
		for doors: Array in [[row.call(d)], [row.call(here[n + 1])], at_home]:
			var shut: bool = doors.size() == 1 and doors[0] == row.call(d)
			rig.s.dangers.doors = doors
			rig.s.dangers.dirty()
			view.look = {}
			view.update(Dangers.block(rig.s), rig.s.t, null, 0.016)
			view.look = look
			view.update(Dangers.block(rig.s), rig.s.t, null, 0.016)
			t.eq(view.press >= 0, not shut, "doorway %d: offered, its door %s" % [n, "shut" if shut else "open"])
			t.eq(_worked(rig, "breakers", rec, Cut.SWITCH + 1, [stand, look["yaw"]]), not shut, "doorway %d: taken, its door %s" % [n, "shut" if shut else "open"])
	view.free()
	t.check(tried >= 4, "(%d doorways)" % tried)

# --- 4. nothing known, nothing in the way ------------------------------------------------------------------------

func test_without_a_floor(t: T) -> void:
	t.check(not Reach.walled(null, [], Vector3.ZERO, Vector3(1, 1, 1)), "no plan and no Ward: nothing is known to stand there")
	var k := Dangers.Api.Tick.new()
	t.eq([k.shut_doors(), Reach.refused(k, Vector3.ZERO, Move.Body.make(1, 1, 0, 0))], [[], false], "nor on the host")
