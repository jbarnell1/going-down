# Borrowed light (BL1): the Reactor's required job from the second visit on (sim/assignment.gd). Not a danger: it rides on their
# base (sim/dangers.gd "extra", "every"; off without jobs). The first Reactor of a run has none: it is as it always was.
#
# THE JOB. After the power cut there is current for ONE of three sections at a time: A (the landing, the hall's end by it and the
# switch room with the fuse's panel), B and C, one behind the other up the turbine hall. Each side room goes with the part of the
# hall its door opens to, the gallery and the crawl with the gallery's door. A lever stands on the hall's wall at each of the two
# lines between them. It moves the light between its own two sections and no others, from either side: A|B from B to A and from A
# to B, B|C from C to B and from B to C (target()). While the light is in the third it does nothing, and the screen says where the
# light is. So from C it goes to A by both levers. It stays as it is set, for as long as nobody pushes one. The panel takes the
# fuse only while there is light in A (sim/station_floor.gd panel_dark).
#
# RECORDS: the two levers, from the floor's seed, the same for every player.
#   state  mains (before the cut) -> a | b | c (where the light is) ... -> done (the power is back).
#   n      [LINE: which line it stands on, 0 (A|B) or 1 (B|C); FROM: the lever that sent the light, -1 at the cut].
# Both say the same; for the one step in which only one of them has moved, the one that moved last counts (lit()). There is always
# one section with light, never two.
#
# At the cut the light is in C on every floor (START), so both levers are needed. sim/station_floor.gd's rules for the four know
# nothing of it: they see, hear, wake and walk as on every Reactor, and the lever makes no noise for them, as the panel's socket
# makes none.
#
# F asks with the inventory request "lock" and a number, held for held_for() seconds: thing() (which lever, where the light is to go).
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Station = preload("res://sim/station.gd")
const Places = preload("res://sim/places.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Reach = preload("res://sim/dangers/reach.gd")

const KIND := "borrowed_light"
const S_HOLD := &"danger.borrowed_light.hold"
const S_FAR := &"danger.borrowed_light.hold_far"
const S_FROM := &"danger.borrowed_light.from"
const HOLD := 1.5
## The far lever (B|C) goes over sooner: whoever pulls it is alone at the hall's far end, with the way back before them.
const HOLD_FAR := 0.8
## The first cycle whose Reactor has it (sim/places.gd cycle_of).
const FROM_CYCLE := 2

const STATES: Array[StringName] = [&"mains", &"a", &"b", &"c", &"done"]
const LETTERS: Array[String] = ["A", "B", "C"]
const A := 0
const B := 1
const C := 2
## Where the light is at the cut.
const START := C

## n.
const LINE := 0
const FROM := 1

## The lever's box: half its width along the wall and its depth out of the wall's face. The four walk through the middle of the
## cells, 1 m off the wall, and are 0.3 m wide each way.
const HALF := 0.16
const DEEP := 0.53
## What a hand goes to, from the record, and how far off it may be.
const LEVER_AT := Vector3(0.0, 1.02, 0.6)
const HAND := 1.35
const REACH_SLACK := 0.5
const VIEW_ACROSS := 40.0
const VIEW_UP := 60.0
## A hand off F no longer than this is still on it.
const OFF := 0.2

## Placement (rows of the hall, 2 m each): the least each of the sections has of the hall, and what a place keeps clear of.
const LEAST := 3
## The four go back to the hall's middle when they have lost everybody, and look about there: the far lever stands this far (metres
## along the hall) toward the hall's far end from it, where there is a place.
const OFF_MIDDLE := 7.0
const BODY_CLEAR := 1.7
const GRAB_CLEAR := 2.4
const GROWTH_CLEAR := 1.8

## The lamps of the section with light come up one after the other by their way from the lever, evenly: its nearest FIRST seconds
## after the pull, its farthest SPREAD later, however long the section is; each strikes for STRIKE seconds and then burns. The screen
## (client/station_sections.gd) draws them by this, and the four see by it (burning).
const FIRST := 0.28
const SPREAD := 1.35
const STRIKE := 0.35
## Numbers a lamp takes in the table of lamps_of: x, z, its section, when it begins to strike after a pull at each lever.
const LAMP_ROW := 5
## The fuse is taken from 2 m off, through a wall too (sim/station_floor.gd USE_REACH): never by whoever works a lever.
const FUSE_CLEAR := 3.5

func kind_name() -> StringName:
	return &"borrowed_light"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.plan == null or p.plan.place != Station.PLACE or p.plan.station.is_empty():
		return out
	if Places.cycle_of(p.depth) < Settings.i(p.tuning, S_FROM, FROM_CYCLE):
		return out
	var got := _laid_out(p)
	if got.is_empty():
		return out
	for line in 2:
		var s: Dictionary = got[line]
		out.append({"x": s["at"].x, "y": 0.0, "z": s["at"].y, "level": 0, "yaw": atan2(s["n"].x, s["n"].y), "state": STATES[0],
			"n": [line, -1], "k": {"laid": false, "hold": null}})
	out[0]["k"]["lamps"] = lamps_of(p.plan, out)
	return out

## The best two places, [the lever on A|B, the lever on B|C], each {row, at, n}, or [].
static func _laid_out(p: Api.Place) -> Array:
	var plan := p.plan
	var hall: Rect2 = plan.station["hall"]
	var top := roundi(hall.position.y / Station.CELL)
	var end := roundi(hall.end.y / Station.CELL)
	var fuse: Vector3 = (plan.station["fuse_spots"] as Array)[load("res://sim/station_floor.gd").fuse_index(plan)]
	var best := []
	var least := INF
	# The line A|B is as near the lift as it can be: the row of the switch room's door is the last of the hall and is A's.
	for one in range(end - 3, end):
		for two in range(top + LEAST, one - LEAST + 1):
			var rows := Vector2i(one, two)
			var of := sections(plan, rows)
			var far := hall.get_center().y - float(two * Station.CELL)
			var bad := maxf(0.0, OFF_MIDDLE - far) * 6.0 + float(end - one) * 0.5
			if int(of.get(Station.cell_of(fuse.x, fuse.z), A)) == A:
				bad += 8.0
			for b: Dictionary in plan.station["bodies"]:
				var at: Vector3 = b["at"]
				if int(of.get(Station.cell_of(at.x, at.z), A)) == A:
					bad += 100.0   # (before any distance: none of the four lies in A)
			var got := []
			for row: int in [one, two]:
				var on := _best_at(p, row, fuse)
				if on.is_empty():
					break
				got.append(on)
				bad += float(on["bad"])
			if got.size() == 2:
				bad += p.rng.next()
				if bad < least:
					least = bad
					best = got
	return best

## The better of the hall's two walls for a lever on the line before row `row`, or {}.
static func _best_at(p: Api.Place, row: int, fuse: Vector3) -> Dictionary:
	var hall: Rect2 = p.plan.station["hall"]
	var z := float(row * Station.CELL)
	var best := {}
	for west: bool in [true, false]:
		var n := Vector2(1, 0) if west else Vector2(-1, 0)
		var at := Vector2(hall.position.x + Bay.FACE if west else hall.end.x - Bay.FACE, z)
		var bad := p.rng.next()
		for d in p.plan.doors:
			# A doorway beside it: it can be walked round, but stands in the way.
			var into := mini(d.ax, d.bx) if west else maxi(d.ax, d.bx)
			var from := maxi(d.ax, d.bx) if west else mini(d.ax, d.bx)
			if from == (roundi(hall.position.x / 2.0) if west else roundi(hall.end.x / 2.0) - 1) and into != from and d.ay in [row - 1, row]:
				bad += 6.0
		for g: Dictionary in p.plan.station["growths"]:
			var q: Vector3 = g["at"]
			var off := Vector2(q.x, q.z).distance_to(at)
			if off < GROWTH_CLEAR:
				# It hangs before the sign, and a B with its right side covered is an E.
				bad += 20.0 if off < 1.2 else 5.0   # (more than a row nearer the middle)
		for e: Array in p.plan.station["glass"]:
			if int(e[1]) in [row - 1, row] and west == (float(int(e[0]) * 2) < hall.position.x + 1.0):
				bad += 1.0
		if _barred(p, at, n, fuse):
			continue
		if best.is_empty() or bad < float(best["bad"]):
			best = {"row": row, "at": at, "n": n, "bad": bad}
	return best

## What a lever never stands by: where one of the four lies, the fuse, a jet's band, a grabber.
static func _barred(p: Api.Place, at: Vector2, n: Vector2, fuse: Vector3) -> bool:
	var out := at + n * DEEP
	for b: Dictionary in p.plan.station["bodies"]:
		var q: Vector3 = b["at"]
		if Vector2(q.x, q.z).distance_to(out) < BODY_CLEAR:
			return true
	if Vector2(fuse.x, fuse.z).distance_to(out) < FUSE_CLEAR:
		return true
	for r: Dictionary in p.taken:
		var q := Vector2(float(r["x"]), float(r["z"]))
		if str(r["kind"]) == "steam":
			var b: Array = r["n"]
			if Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1])).grow(0.1).intersects(Rect2(out, Vector2.ZERO).grow(1.2)):
				return true
		elif q.distance_to(out) < GRAB_CLEAR:
			return true
	return false

## Which section each cell of the station is in (Vector2i -> A, B or C); `rows`: the first row of the hall south of each line
## (the line A|B, the line B|C). The hall and the landing by their rows; a room as the hall before its door; what lies behind
## a room as that room; the crawl as the gallery it runs under.
static func sections(plan: Floor.FloorPlan, rows: Vector2i) -> Dictionary:
	var by_room := {}
	var hall_id := int(plan.station["rooms"]["hall"])
	var room_at := {}
	var out := {}
	for r in plan.rooms:
		for y in range(r.y, r.y + r.h):
			for x in range(r.x, r.x + r.w):
				room_at[Vector2i(x, y)] = r.id
				if r.id == hall_id:
					out[Vector2i(x, y)] = A if y >= rows.x else (B if y >= rows.y else C)
	for deep in 2:
		for d in plan.doors:
			var a := int(room_at.get(Vector2i(d.ax, d.ay), -1))
			var b := int(room_at.get(Vector2i(d.bx, d.by), -1))
			for pair: Array in [[a, b, Vector2i(d.ax, d.ay)], [b, a, Vector2i(d.bx, d.by)]]:
				if by_room.has(pair[1]) or int(pair[1]) == hall_id:
					continue
				if int(pair[0]) == hall_id:
					by_room[pair[1]] = out[pair[2]]
				elif deep > 0 and by_room.has(pair[0]):
					by_room[pair[1]] = by_room[pair[0]]
	for name: String in ["crawl_v", "crawl_h"]:
		by_room[int(plan.station["rooms"][name])] = by_room.get(int(plan.station["rooms"]["gallery"]), B)
	for c: Vector2i in room_at:
		if not out.has(c):
			out[c] = int(by_room.get(room_at[c], A))
	return out

# --- what the records say (the host and every screen) -----------------------------------------------------

## The two levers among `records` of any kind, the one on A|B first, or [].
static func levers_of(records: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in records:
		if str(r.get("kind", "")) == KIND:
			out.append(r)
	if out.size() != 2:
		return []
	if int((out[0]["n"] as Array)[LINE]) != 0:
		out.reverse()
	return out

## The one that moved last.
static func newest(levers: Array) -> Dictionary:
	return levers[1] if float(levers[1]["since"]) > float(levers[0]["since"]) else levers[0]

## The section with light: A, B or C, or -1 while the mains are on.
static func lit(levers: Array) -> int:
	return STATES.find(StringName(str(newest(levers)["state"]))) - 1 if str(newest(levers)["state"]) in ["a", "b", "c"] else -1

## Every lamp the job lights: the station's amber ones, all of them, then the battens on the ceiling (the grid is
## client/station_view.gd _battens': a test holds the two together).
static func lamps_of(plan: Floor.FloorPlan, levers: Array) -> PackedFloat64Array:
	var of := sections(plan, rows_of(levers))
	var out := PackedFloat64Array()
	for l: Dictionary in plan.station.get("lamps", []):
		var at: Vector3 = l["at"]
		_seat(out, at.x, at.z, of, levers)
	for r in plan.rooms:
		var step := 3 if r.w * r.h > 12 else 99
		var cx := 1 if step == 3 else r.w / 2
		var cy := 1 if step == 3 else r.h / 2
		for y in range(cy, r.h, step):
			for x in range(cx, r.w, step):
				var kind := Floor.cell_at(plan, 0, r.x + x, r.y + y)
				if kind == Floor.ROOM and not Station.creep_only(plan, r.x + x, r.y + y):
					_seat(out, Station.wc(r.x + x), Station.wc(r.y + y), of, levers)
	for y in plan.height:
		for x in plan.width:
			var kind := Floor.cell_at(plan, 0, x, y)
			if (kind == Floor.LANDING or kind == Floor.CORRIDOR and (x + y) % 2 == 0) and not Station.creep_only(plan, x, y):
				_seat(out, Station.wc(x), Station.wc(y), of, levers)
	# From metres to seconds: in each section one after the other, evenly, so that each is heard by itself.
	for col: int in [3, 4]:
		for which in 3:
			var order: Array[Vector3] = []
			for i in range(0, out.size(), LAMP_ROW):
				var one := Vector3(out[i + col], out[i], out[i + 1])
				if int(out[i + 2]) == which and not order.has(one):
					order.append(one)   # two at one place are one
			order.sort()
			var due := {}
			for k in order.size():
				due[order[k]] = FIRST + SPREAD * float(k) / maxf(1.0, order.size() - 1)
			var own := out.duplicate()
			for i in range(0, out.size(), LAMP_ROW):
				if int(out[i + 2]) == which:
					own[i + col] = due[Vector3(out[i + col], out[i], out[i + 1])]
			out = own
	return out

static func _seat(out: PackedFloat64Array, x: float, z: float, of: Dictionary, levers: Array) -> void:
	out.append_array([x, z, float(of.get(Station.cell_of(x, z), A)), way(levers[0], x, z), way(levers[1], x, z)])

## Metres from a lever to a lamp, along the hall and across.
static func way(lever: Dictionary, x: float, z: float) -> float:
	return absf(x - float(lever["x"])) + absf(z - float(lever["z"]))

## The line the light went out from: the lever's that sent it; at the cut the one on the lift's side of its section.
static func line_from(levers: Array) -> int:
	var from := int((newest(levers)["n"] as Array)[FROM])
	return from if from >= 0 else (0 if lit(levers) == B else 1)

## Where a lamp of `table` burns at `t`: in the section with light, its strike over; the section left behind has none from the
## moment the lever goes. Never sooner than a screen shows it.
static func burning(table: PackedFloat64Array, levers: Array, t: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var now := lit(levers)
	if now < A:
		return out
	var on := t - float(newest(levers)["since"]) - STRIKE
	var from := line_from(levers)
	for i in range(0, table.size(), LAMP_ROW):
		if int(table[i + 2]) == now and on >= table[i + 3 + from]:
			out.append(Vector2(table[i], table[i + 1]))
	return out

static func rows_of(levers: Array) -> Vector2i:
	return Vector2i(roundi(float(levers[0]["z"]) / Station.CELL), roundi(float(levers[1]["z"]) / Station.CELL))

## Where lever `line` sends the light that is in `now`: to the other of its own two sections, whichever side somebody stands on.
## -1: it does nothing (the light is in the third, or there is none to send).
static func target(line: int, now: int) -> int:
	if now == line:
		return line + 1
	return line if now == line + 1 else -1

## F's number: lever `line`, light to `to`.
static func thing(line: int, to: int) -> int:
	return line * 3 + to

static func point_of(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * local

## The middle of the cell in front of the lever, on the lift's side of the line or the other.
static func stand(rec: Dictionary, south: bool) -> Vector2:
	var at := point_of(rec, Vector3(0, 0, 1.0 - Bay.FACE))
	return Vector2(at.x, at.z + (1.0 if south else -1.0))

static func _near(rec: Dictionary, from: Vector3, slack: float) -> bool:
	var at := point_of(rec, LEVER_AT)
	return Vector2(at.x - from.x, at.z - from.z).length() <= HAND + slack

## Whether a player looking so from `eye` has the lever before them.
static func looked_at(rec: Dictionary, eye: Vector3, yaw: float, pitch: float) -> bool:
	if not _near(rec, eye, 0.0):
		return false
	var d := point_of(rec, LEVER_AT) - eye
	var flat := Vector2(d.x, d.z).length()
	return (flat < 0.35 or rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z)))) <= VIEW_ACROSS) and rad_to_deg(absf(atan2(d.y, flat) - pitch)) <= VIEW_UP

## Whether the host lets `w` have a hand on this lever.
static func may_work(rec: Dictionary, w: Api.Who, k: Api.Tick) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null or w.body.level != 0 or not _near(rec, Vector3(w.body.x, 0, w.body.z), REACH_SLACK):
		return false
	var at := point_of(rec, LEVER_AT)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if d.length() > 0.5 and absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(85.0):
		return false
	return not Reach.refused(k, at, w.body)

# --- the rules ------------------------------------------------------------------------------------------

static func box_of(rec: Dictionary) -> PackedFloat64Array:
	var yaw := float(rec["yaw"])
	var n := Vector2(roundf(sin(yaw)), roundf(cos(yaw)))
	var face := Vector2(float(rec["x"]), float(rec["z"]))
	var along := Vector2(-n.y, n.x).abs()
	return Bay.whole_cm(face - n * Bay.FACE - along * HALF, face + n * DEEP + along * HALF)

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	if not bool(own["laid"]):
		var b := box_of(rec)
		own["laid"] = ask.solid(rec, 0, 0, b[0], b[1], b[2], b[3])
	# The other lever moved since, or in the same tick as this one (then the first has the word): this one goes with it.
	var both := levers_of(k.records)
	if not both.is_empty():
		var last := newest(both)
		if int(last["id"]) != int(rec["id"]) and (float(last["since"]) > float(rec["since"]) or str(last["state"]) != str(rec["state"])):
			rec["state"] = StringName(str(last["state"]))
			rec["since"] = last["since"]
			rec["n"][FROM] = last["n"][FROM]
	for e in k.events:
		match str(e.get("type", "")):
			"powerCut":
				_send(rec, STATES[START + 1], -1, k, ask)
				if int(rec["n"][LINE]) == 0:
					ask.cue(rec, &"cut", _body_at(rec))
			"powerRestored":
				_send(rec, &"done", -1, k, ask)
	var now := lit([rec, rec])
	if now < A:
		own["hold"] = null
		return
	for w in k.players:
		var to := w.press - thing(int(rec["n"][LINE]), 0)
		if w.press < 0 or to < A or to > C:
			continue
		if own["hold"] != null and str(own["hold"][0]) == w.id and int(own["hold"][3]) != to:
			own["hold"] = null
		if own["hold"] == null and to == target(int(rec["n"][LINE]), now) and may_work(rec, w, k):
			own["hold"] = [w.id, k.t, k.t, to]
			ask.cue(rec, &"grip", _body_at(rec))
	if own["hold"] != null and int(own["hold"][3]) != target(int(rec["n"][LINE]), now):
		own["hold"] = null   # a friend at the other lever took it away meanwhile
	if own["hold"] != null:
		_hold(rec, k, ask)

static func _send(rec: Dictionary, state: StringName, from: int, k: Api.Tick, ask: Api.Asks) -> void:
	ask.set_state(rec, state)
	rec["since"] = k.t
	rec["n"][FROM] = from

## How long the lever on line `line` is held.
static func held_for(line: int, tuning: Settings.Values = null) -> float:
	return Settings.f(tuning, S_HOLD, HOLD) if line == 0 else Settings.f(tuning, S_FAR, HOLD_FAR)

static func _hold(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var h: Array = rec["k"]["hold"]
	var w := k.who(str(h[0]))
	if w != null and w.use:
		h[2] = k.t
	if w == null or not may_work(rec, w, k) or k.t - float(h[2]) > OFF + 1e-9:
		rec["k"]["hold"] = null
		return
	if not w.use or k.t - float(h[1]) < held_for(int(rec["n"][LINE]), k.tuning) - 1e-9:
		return
	rec["k"]["hold"] = null
	var to: StringName = STATES[int(h[3]) + 1]
	if StringName(rec["state"]) != to:
		_send(rec, to, int(rec["n"][LINE]), k, ask)
		ask.cue(rec, &"relay", _body_at(rec))

static func _body_at(rec: Dictionary) -> Move.Body:
	var at := point_of(rec, LEVER_AT)
	return Move.Body.make(at.x, at.z, 0, 0.0)

## The test channel: the light in A, B or C while the power is out.
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	if state in [&"a", &"b", &"c"] and str(rec["state"]) in ["a", "b", "c"]:
		_send(rec, state, int(rec["n"][LINE]), k, ask)
		ask.cue(rec, &"relay", _body_at(rec))
