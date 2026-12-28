# Somebody who does the ring test (RT1; sim/dangers/trunk_tags.gd) and has never seen the floor, one tick at a time. Not a test file:
# tests/prop_trunk_tags.gd uses it. The Groundskeeper is awake.
#   What it sees: bands, boards and tagged trunks SEES metres off, ahead of it (AHEAD degrees to either side: a carried lamp's light),
#   with no thicket and no trunk between; the ground it has looked over. It turns to look about, which takes its time.
#   What it knows of the trunks: only what it read standing before their gauges (bed_worker.gd read_gauges).
#   What it hears: the Groundskeeper's steps, CLINKS metres off, and within HUSH that the garden has gone quiet. After a strike it stays
#   for the needle unless it hears him; then it creeps out of the way, stands still until he has done, and goes on.
#   Where he stands listening before a gauge it still wants, it whistles from farther off and goes round.
extends "res://tests/bed_worker.gd"

@warning_ignore_start("integer_division")

const Blazes = preload("res://sim/blazes.gd")

const SEES := 10.0
const AHEAD := 32.0
const TURNS := deg_to_rad(150.0)
const CLINKS := 16.0
const HUSH := 9.0
## So near him it creeps (gravel is heard ten metres off).
const CREEPS := 11.0
## How far it goes the way a board points before it looks about.
const LED := 9.0
const REMEMBERS := 12.0
## As near to him as it goes while he stands, and how far from its own noise it is before it stands still.
const KEEPS_OFF := 3.6
const AWAY := 5.0
## So long after its own strike or whistle it stays off that place: his way there and his lean.
const STAYS_OFF := 7.5

var wood: Blazes.Wood = null
var marks: Array[Dictionary] = []
var gait: StringName = &"walk"
var whistle := false
## Which marks and tags it has seen, and whose fingers it has followed ([mark, which]).
var seen := {}
var been := {}
var tags := {}
var looked := {}
## The last board it stood at: which way that points.
var board := Vector2.ZERO
var led_from := Vector2.INF
var led_to := -1
var made_at := Vector2.INF
var made_when := -100.0
var strikes := 0
## The trunk it holds F at, until the hammer has fallen.
var mine := 0
## The trunk it goes back to for its gauge.
var going_back := 0
## Run times: when it had seen each tag, and when it hung.
var when := {}
var turned := 0.0
var ways := PackedInt32Array()
var to_cell := -1
var away_cell := -1
var lure_cell := -1
## What it started it goes through with, so many seconds at the most.
var luring := 0.0
var silent := 0.0
var lures := 0
var waiting := 0.0
## What it did with each second.
var spent := {}
var _doing := ""

func begin(s: Run.RunState) -> void:
	wood = Blazes.Wood.new(s.plan, s.dangers.records)
	marks = Tags.marks(s.plan, s.dangers.records)

func go_on(s: Run.RunState, from: Move.Body, dt: float) -> bool:
	var was := body
	body = from
	press = -1
	whistle = false
	gait = &"walk"
	var held := use
	use = false
	var job := Assignment.of_floor(s.dangers)
	if bool(job["done"]):
		return false
	var trunks: Array = job["trunks"]
	_look(s, trunks)
	_doing = "walks"
	_decide(s, trunks, dt, held)
	spent[_doing] = float(spent.get(_doing, 0.0)) + dt
	var went := Vector2(body.x - from.x, body.z - from.z).length()
	metres += went
	return true

func _here() -> Vector2:
	return Vector2(body.x, body.z)

func _sees(at: Vector2, i: int) -> bool:
	var d := at - _here()
	if d.length() > SEES:
		return false
	if d.length() > 1.6 and absf(angle_difference(yaw, atan2(-d.x, -d.y))) > deg_to_rad(AHEAD):
		return false
	return wood.seen(_here(), i)

func _look(s: Run.RunState, trunks: Array) -> void:
	for i in marks.size():
		var at := Vector2(marks[i]["x"], marks[i]["z"])
		if not seen.has(i) and not bool(marks[i]["tag"]) and _sees(at, Blazes._trunk_at(wood, at)):
			seen[i] = true
			turned = 0.0
	for r: Dictionary in trunks:
		var n := int(r["n"][Tags.NUMBER])
		var at := Vector2(r["x"], r["z"])
		if not tags.has(n) and _sees(at, Blazes._trunk_at(wood, at)):
			tags[n] = true
			when[n] = s.t
			turned = 0.0
	if int(s.t / 0.05) % 5 == 0:
		var here := wood.cell_of(_here())
		for dy in range(-5, 6):
			for dx in range(-5, 6):
				var c := here + dy * wood.plan.width + dx
				if c >= 0 and c < wood.cost.size() and wood.cost[c] > 0 and not looked.has(c):
					var d := wood.mid(c) - _here()
					if d.length() < 2.5 or (d.length() <= SEES and absf(angle_difference(yaw, atan2(-d.x, -d.y))) <= deg_to_rad(AHEAD) \
							and Blazes.Sight.has_line_of_sight(wood.plan, Tags._eye(_here()), Tags._eye(wood.mid(c)))):
						looked[c] = true

func _decide(s: Run.RunState, trunks: Array, dt: float, held: bool) -> void:
	var k: Variant = s.garden.keeper if s.garden != null else null
	var him := Vector2(k.body.x, k.body.z) if k != null else Vector2.INF
	var steps: bool = k != null and bool(k.moving) and him.distance_to(_here()) <= CLINKS
	for r: Dictionary in trunks:
		if int(r["n"][Tags.NUMBER]) == mine and str(r["state"]) != "quiet":
			mine = 0
			strikes += 1
			made_at = _here()
			made_when = s.t
	var near: bool = k != null and k.mode != &"listening" and k.mode != &"coming" and him.distance_to(_here()) <= HUSH
	# Its own step called him, if nothing louder of its own did: that is where he comes to.
	if silent > 1.5 and (steps or near) and made_when < s.t - 6.0:
		made_at = _here()
		made_when = s.t
	silent = 0.0 if steps or near else silent + dt
	if silent < 1.5 or (k != null and s.t < made_when + STAYS_OFF):
		_doing = "hides from him"
		if away_cell < 0:
			away_cell = _aside(him)
		var off := made_at.distance_to(_here()) if made_when > s.t - 20.0 else INF
		gait = &"creep" if off > 2.6 and him.distance_to(_here()) < 12.0 else &"walk"
		# Near enough to hear a sole on a leaf, it stands still, if it is off the place at all.
		if off < AWAY and not (off > 2.6 and him.distance_to(_here()) < 5.5):
			_toward(away_cell, him, dt)
		return
	away_cell = -1
	if him.distance_to(_here()) < CREEPS:
		gait = &"creep"
	read_gauges(trunks)
	if luring > 0.0:
		luring -= dt
		_lure(s, him, dt)
		return
	var at := hollow_of(trunks)
	if at.is_empty() or not tags.has(int(at["n"][Tags.NUMBER])):
		at = {}
		var by_number := trunks.duplicate()
		for r: Dictionary in by_number:
			if at.is_empty() and str(r["state"]) == "quiet" and tags.has(int(r["n"][Tags.NUMBER])):
				at = r
		if at.is_empty() and trunks.all(func(r: Dictionary) -> bool: return str(r["state"]) != "quiet"):
			for r: Dictionary in by_number:
				if not reads.has(int(r["n"][Tags.NUMBER])) and (at.is_empty() or _here().distance_to(Vector2(r["x"], r["z"])) < _here().distance_to(Vector2(at["x"], at["z"]))):
					at = r
	# Nobody else in the wood: it stays for the needle.
	for r: Dictionary in trunks:
		if str(r["state"]) == "struck" and Vector2(r["x"], r["z"]).distance_to(_here()) < Tags.REACH:
			_doing = "waits for the needle"
			_face(Tags.point_of(r, Tags.GAUGE))
			return
	# What it struck and has not read it reads before it goes on, unless he stands there.
	if hollow_of(trunks).is_empty():
		for r: Dictionary in trunks:
			var there := wood.mid(wood.cell_of(Vector2(r["x"], r["z"])))
			if str(r["state"]) == "read" and not reads.has(int(r["n"][Tags.NUMBER])) and (there.distance_to(_here()) < 12.0 or going_back == int(r["n"][Tags.NUMBER])) and there.distance_to(him) >= KEEPS_OFF:
				at = r
				going_back = int(r["n"][Tags.NUMBER])
	if at.is_empty():
		_search(s, dt, him)
		return
	var cell := wood.cell_of(Vector2(at["x"], at["z"]))
	if him.distance_to(wood.mid(cell)) < KEEPS_OFF:
		_lure(s, him, dt)
		return
	if _toward(cell, him, dt):
		_doing = "works"
		_face(Tags.point_of(at, Tags.GAUGE))
		if str(at["state"]) == "struck":
			return
		if not reads.has(int(at["n"][Tags.NUMBER])) and str(at["state"]) == "read":
			return
		_hold(Tags.thing_of(at), held)
		mine = int(at["n"][Tags.NUMBER]) if str(at["state"]) == "quiet" else 0

## To the marks it has seen and not been at, the nearest first; where there is none it looks about, first the way the last board
## points; and then it goes where it has not looked.
func _search(s: Run.RunState, dt: float, him: Vector2) -> void:
	var best := -1
	for i in marks.size():
		if not seen.has(i) and not (bool(marks[i]["tag"]) and tags.has(int(marks[i]["leg"]) + 1)):
			continue
		var way := _which(marks[i])
		if way == "" or been.has([i, way]):
			continue
		var at := Vector2(marks[i]["x"], marks[i]["z"])
		if at.distance_to(_here()) < 2.4:
			been[[i, way]] = true
			board = marks[i][way]
			led_from = Vector2.INF
			turned = 0.0
			best = -1
			break
		if best < 0 or at.distance_to(_here()) < Vector2(marks[best]["x"], marks[best]["z"]).distance_to(_here()):
			best = i
	# What it has just read comes before a mark it remembers from farther back, and before it goes back there it looks about.
	if best >= 0 and ((board == Vector2.ZERO and turned >= TAU) or Vector2(marks[best]["x"], marks[best]["z"]).distance_to(_here()) < REMEMBERS):
		_doing = "follows"
		board = Vector2.ZERO
		led_from = Vector2.INF
		var to := Vector2(marks[best]["x"], marks[best]["z"])
		if him.distance_to(to) < KEEPS_OFF:
			_lure(s, him, dt)
		else:
			_toward(_beside(to), him, dt)
		return
	if board != Vector2.ZERO:
		# It reads the board, turns that way, and walks as it points until it sees the next or has gone LED metres.
		_doing = "follows"
		var ahead := atan2(-board.x, -board.y)
		if led_from == Vector2.INF:
			yaw = rotate_toward(yaw, ahead, TURNS * dt)
			if absf(angle_difference(yaw, ahead)) < 0.02:
				led_from = _here()
				led_to = _along(board)
			return
		if led_to < 0 or _toward(led_to, him, dt):
			board = Vector2.ZERO
			led_from = Vector2.INF
			turned = 0.0
		return
	if turned < TAU:
		_doing = "looks about"
		yaw = wrapf(yaw + TURNS * dt, -PI, PI)
		turned += TURNS * dt
		return
	_doing = "searches"
	if to_cell < 0 or looked.has(to_cell):
		var steps := Tags.Arboretum._dist(PackedInt32Array([wood.cell_of(_here())]), _open())
		to_cell = -1
		for c in steps.size():
			if steps[c] > 0 and not looked.has(c) and (to_cell < 0 or steps[c] < steps[to_cell]):
				to_cell = c
		if to_cell < 0:
			looked.clear()
			return
	if _toward(to_cell, him, dt):
		looked[to_cell] = true
		to_cell = -1
		turned = 0.0

## The finger of a mark that leads to a tag it has not seen: "to", "back" or "" (neither does). It has read the number on each.
func _which(m: Dictionary) -> String:
	if int(m["ahead"]) > 0 and not tags.has(int(m["ahead"])):
		return "to"
	return "back" if int(m["behind"]) > 0 and not tags.has(int(m["behind"])) else ""

## The ground farthest that way, LED metres at most and little to the side, that it can walk to without a long way round.
func _along(way: Vector2) -> int:
	var steps := Tags.Arboretum._dist(PackedInt32Array([wood.cell_of(_here())]), _open())
	var best := -1
	var worth := 1.0
	for c in steps.size():
		var d := wood.mid(c) - _here()
		if steps[c] <= 0 or d.length() > LED or steps[c] * 2.0 > d.length() * 1.6 + 4.0:
			continue
		var w := d.dot(way) - 1.5 * absf(d.cross(way))
		if w > worth:
			worth = w
			best = c
	return best

func _open() -> PackedByteArray:
	var out := PackedByteArray()
	for c in wood.cost:
		out.append(1 if c > 0 else 0)
	return out

func _beside(at: Vector2) -> int:
	var home := wood.cell_of(at)
	if wood.cost[home] > 0:
		return home
	for off: int in [1, -1, wood.plan.width, -wood.plan.width]:
		if wood.cost[home + off] > 0:
			return home + off
	return home

## Toward a cell, by the middles of cells and round him. True once there.
func _toward(cell: int, him: Vector2, dt: float) -> bool:
	var goal := wood.mid(cell)
	if goal.distance_to(_here()) < 0.05:
		return true
	var here := wood.cell_of(_here())
	if ways.is_empty() or ways[ways.size() - 1] != cell or not ways.has(here):
		var was := {}
		if him.is_finite():
			for c in wood.cost.size():
				if wood.cost[c] > 0 and wood.mid(c).distance_to(him) < KEEPS_OFF:
					was[c] = wood.cost[c]
					wood.cost[c] = 90
		ways = wood.way(here, cell)
		for c: int in was:
			wood.cost[c] = was[c]
	var far := {&"walk": Stamina.WALK_SPEED, &"creep": Stamina.CREEP_SPEED}[gait] * dt as float
	var i := ways.find(here)
	var next := wood.mid(ways[mini(i + 1, ways.size() - 1)]) if i >= 0 else goal
	# Straight on where the next but one lies in a line; else by the middles.
	var d := next - _here()
	var to := _here() + d.limit_length(far)
	if d.length() > 0.001:
		var want := atan2(-d.x, -d.y)
		yaw = rotate_toward(yaw, want, TURNS * 2.0 * dt)
	body = Move.Body.make(to.x, to.y, body.level, body.y)
	return false

## A cell away from its own last noise and from him, the nearest such.
func _aside(him: Vector2) -> int:
	var from := made_at if made_at.is_finite() and made_at.distance_to(_here()) < 8.0 else _here()
	var steps := Tags.Arboretum._dist(PackedInt32Array([wood.cell_of(_here())]), _open())
	var best := -1
	var worth := INF
	for c in steps.size():
		if steps[c] < 1 or steps[c] > 9 or wood.mid(c).distance_to(from) < AWAY:
			continue
		var w := float(steps[c]) - 0.5 * minf(12.0, wood.mid(c).distance_to(him)) + (2.0 if wood.g.cells[c] != 1 else 0.0)
		if w < worth:
			worth = w
			best = c
	return best if best >= 0 else wood.cell_of(_here())

## He stands where it wants to be: it goes 10 to 15 m off, whistles, and is gone from there before he comes.
func _lure(s: Run.RunState, him: Vector2, dt: float) -> void:
	_doing = "lures him"
	luring = 25.0 if luring <= 0.0 else luring
	var d := him.distance_to(_here())
	if d >= 12.0 and d <= 17.0 and _here().distance_to(made_at) > 4.0:
		whistle = true
		lures += 1
		made_at = _here()
		made_when = s.t
		silent = 0.0
		lure_cell = -1
		luring = 0.0
		return
	if lure_cell < 0 or wood.cell_of(_here()) == lure_cell or wood.mid(lure_cell).distance_to(him) < 12.5:
		var steps := Tags.Arboretum._dist(PackedInt32Array([wood.cell_of(_here())]), _open())
		lure_cell = -1
		for c in steps.size():
			var e := wood.mid(c).distance_to(him)
			if steps[c] > 0 and e >= 12.5 and e <= 16.0 and wood.mid(c).distance_to(made_at) > 5.0 and (lure_cell < 0 or steps[c] < steps[lure_cell]):
				lure_cell = c
	if lure_cell >= 0:
		_toward(lure_cell, him, dt)
