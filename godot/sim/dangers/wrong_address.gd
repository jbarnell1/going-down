# The wrong address (WA1): the Hanging Ward's required job (sim/assignment.gd). Not a danger: it rides on their base
# (sim/dangers.gd "extra", "every": on every Hanging Ward of a run with jobs, off otherwise).
#
# THE JOB. The line to the lift's call button is dead. It runs from the lift's house over the walkways to the house with the
# button, by two hand exchanges on the way, each in a house farther on foot than the last. Cranking the first (F held,
# CRANK seconds; it may be done in parts and never runs back) lights the second, cranking the second connects the button.
# What is connected stays so, whatever becomes of anybody. Nothing is carried and nothing needs two; with friends one cranks
# and the rest listen for the bell of the next house.
#
# RECORDS: the two exchanges, from the floor's seed, the same for every player. x, y, z: the wall's face behind it, on the
# floor; yaw: the way out of the wall. The line itself is not sent: it follows from these and the layout (sim/ward/phone_line.gd).
#   dead     the line has not come this far.
#   lit      its lamp is on and its house's bell rings now and then: it can be cranked.
#   turning  somebody cranks it.
#   done     connected.
#   n = [INDEX: 0 or 1, HOUSE, BEFORE: seconds cranked when the state began, TOTAL: how many it takes, LIT_AT: host time its lamp
#        came on]. How far it is follows from the state, since and n (cranked): the same on every screen.
#
# F asks with the inventory request "lock" and a number, FIRST + INDEX. It is held; the screen asks again while it is kept down and
# nobody turns the crank, so a second hand goes on where the first lets go. Whoever looks at the crank has it under F, also where a door, a winch or a hide is in reach as well (has_f): the look says which is meant.
#
# A crank is loud where the one who turns it stands, and that is all the Rigger learns of any of this: he hears it as he hears
# every noise (net/host.gd, sim/ward/state.gd hear_loud). The bells ring for the crew alone.
extends "res://sim/dangers/kind.gd"

const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const House = preload("res://sim/ward/house.gd")
const Line = preload("res://sim/ward/phone_line.gd")
const Reach = preload("res://sim/dangers/reach.gd")
const Weight = preload("res://sim/dangers/counterweight.gd")

const KIND := "wrong_address"
const S_CRANK := &"danger.wrong_address.crank"
const S_LOUD := &"danger.wrong_address.loud"
const CRANK := 3.0
const LOUD := 60.0
## The bell of the exchange that is lit begins to ring this often (s), by host time, until the first hand is on its crank: the next
## one heard is always the next house's.
const RING := 14.0
## The call button's, once it is connected: after a moment's silence, then as often as a telephone does, by time and not by who is
## near, so that whoever walks there hears it under way and at the door. It gives up after BUTTON_FOR, or when the car is called.
const BUTTON_FIRST := 1.5
const BUTTON_RING := 6.0
const BUTTON_FOR := 90.0

const STATES: Array[StringName] = [&"dead", &"lit", &"turning", &"done"]
const EXCHANGES := 2
## None of the counterweight's (sim/dangers/counterweight.gd, 0 and 1).
const FIRST := 4

const INDEX := 0
const HOUSE := 1
const BEFORE := 2
const TOTAL := 3
const LIT_AT := 4

## An exchange's box on its wall: half its width, how far out it comes, the middle of its height, and the crank's hub.
const HALF := 0.26
const DEEP := 0.24
const UP := 1.34
const HUB := Vector3(0.0, 1.30, 0.20)
## In reach and view, as the first lock has it; the host allows a little more.
const REACH := 1.7
const REACH_SLACK := 0.6
const VIEW_ACROSS := 30.0
const VIEW_UP := 60.0
const FLOOR_NEAR := 0.6
## A hand off F no longer than this is still on it.
const OFF := 0.2
## A crank is heard once it has gone round this long, and again each time it has gone round as long as a whole crank takes by default: one
## crank is one noise, and one that the host has set longer (danger.wrong_address.crank) makes one for every so many seconds of it.
const LOUD_FROM := 0.3
const LOUD_EVERY := CRANK
## Placement: where somebody stands to crank, from the wall; from where the web hangs and from the call button; from the
## counterweight's ends.
const STAND := 0.75
## And so far round that spot F works nothing else (a door, a hide): nobody stands on it to the centimetre.
const ROUND := 0.45
const FROM_HANG := 1.2
const FROM_WEIGHT := 1.5
## The line may be so many metres longer on foot than the shortest one of the floor.
const LONGER := 14.0

func kind_name() -> StringName:
	return &"wrong_address"

func states() -> Array[StringName]:
	return STATES

# --- placement ---------------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# With the Ward's own clock (ward.lift_clock) nobody calls the car and no button wants a line. The setting is asked, not the
	# Ward: a floor laid out ahead of time (sim/ahead.gd) is not told yet.
	if p.ward == null or p.ward.houses.is_empty() or not p.ward.houses[0].homes() or Settings.i(p.tuning, &"ward.lift_clock", 0) != 0 or int(p.ward.station_house) <= 0:
		return out
	var got := _two(p)
	for i in got.size():
		var s: Dictionary = got[i]
		var at: Vector3 = s["at"]
		out.append({"x": snappedf(at.x, 0.01), "y": snappedf(at.y, 0.001), "z": snappedf(at.z, 0.01), "level": 0, "yaw": snappedf(float(s["yaw"]), 0.001),
			"state": &"lit" if i == 0 else &"dead", "n": [i, int(s["house"]), 0.0, maxf(0.1, Settings.f(p.tuning, S_CRANK, CRANK)), 0.0],
			"k": {"hold": [], "loud": 0}})
	return out

## The two places, or []: in two houses each farther from the lift on foot than the last, the button's house behind both, never the
## house the Rigger lives under. Of the pairs whose line is not much longer than the shortest, the seed's.
static func _two(p: Api.Place) -> Array:
	var ward: Variant = p.ward
	var last: int = ward.station_house
	var from: Array = []
	for i: int in ward.houses.size():
		from.append(Line.ways(ward, i)["far"])
	var pairs: Array = []
	var least := INF
	for a in range(1, from.size()):
		for b in range(1, from.size()):
			if a == b or a == last or b == last or a == int(ward.lair) or b == int(ward.lair):
				continue
			if not (from[0][a] < from[0][b] and from[0][b] < from[0][last]) or not is_finite(from[0][last]):
				continue
			var far: float = from[0][a] + from[a][b] + from[b][last]
			least = minf(least, far)
			pairs.append([far, p.rng.next(), a, b])
	pairs.sort_custom(func(x: Array, y: Array) -> bool:
		var near := [float(x[0]) <= least + LONGER, float(y[0]) <= least + LONGER]
		if near[0] != near[1]:
			return near[0]
		return x[1] < y[1] if near[0] else x[0] < y[0])
	var turn := p.rng.next()
	var found := {}
	for pair: Array in pairs:
		var two: Array = []
		for id: int in [pair[2], pair[3]]:
			if not found.has(id):
				found[id] = spots(ward, id, p.taken)
			var all: Array = found[id]
			if not all.is_empty():
				two.append(all[int(floor(turn * float(all.size())))])
		if two.size() == 2:
			return two
	return []

## Every place in house `id` an exchange fits on a wall of its ground floor: {house, room, at (world, the wall's face, on the floor),
## yaw}. Those in the room behind the front door, and only when it has none those of the others.
static func spots(ward: Variant, id: int, taken: Array = []) -> Array[Dictionary]:
	var house: House = ward.houses[id]
	var no: Array[Rect2] = Weight.kept(house)
	no.append_array(Weight._footprints(house))
	var things := Weight._things(house)
	var out: Array[Dictionary] = []
	var rooms: Array = house.rooms_by_level[0].duplicate()
	var front := house.front_room()
	rooms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name == front and b.name != front)
	for room: Dictionary in rooms:
		if room.name != front and not out.is_empty():
			break
		var r := (room.rect as Rect2).grow(-House.WALL_THICKNESS * 0.5)
		for wall in 4:
			var into := Vector2(0, 1).rotated(-PI * 0.5 * wall).round()
			var side := Vector2(into.y, -into.x)
			var span := absf(side.x) * r.size.x + absf(side.y) * r.size.y
			var back := r.get_center() - into * (absf(into.x) * r.size.x + absf(into.y) * r.size.y) * 0.5
			var u := -span * 0.5 + HALF + 0.05
			while u <= span * 0.5 - HALF - 0.05:
				var at := back + side * u
				u += 0.15
				var stand := at + into * STAND
				if Weight._hits(Rect2(at - side * HALF, Vector2.ZERO).expand(at + side * HALF + into * DEEP).abs(), no) or not Weight._stand_ok(house, room, things, stand):
					continue
				if Weight._near_fixture(ward, id, house, stand, FROM_HANG) or _near_weight(house, stand, taken) or Line.indoors(house, room.name, at, 0).is_empty() or Line.indoors(house, room.name, at, 1).is_empty():
					continue
				if not _free_round(ward, house, r, stand):
					continue
				var way := house.to_world(Vector3(into.x, 0, into.y)) - house.to_world(Vector3.ZERO)
				out.append({"house": id, "room": room.name, "at": house.to_world(Vector3(at.x, 0, at.y)), "yaw": atan2(way.x, way.z)})
	return out

## Whether F works nothing else anywhere in the room (`r`) within ROUND of where somebody stands to crank.
static func _free_round(ward: Variant, house: House, r: Rect2, stand: Vector2) -> bool:
	for k in 8:
		var at := stand + Vector2(ROUND, 0).rotated(TAU * k / 8.0)
		if r.has_point(at) and Weight.door_near(ward, house.to_world(Vector3(at.x, 0, at.y)), true):   # WR7: hides through walls count here still, so every exchange hangs where it did
			return false
	return true

## Whether the counterweight's plate or its bundle is this near (it is placed before this).
static func _near_weight(house: House, stand: Vector2, taken: Array) -> bool:
	var here := house.to_world(Vector3(stand.x, 0, stand.y))
	for r: Dictionary in taken:
		var ends: Array[Vector3] = [Vector3(r["x"], r["y"], r["z"])]
		if str(r["kind"]) == "counterweight":
			ends.append(Weight.under_of(r))
		for e in ends:
			if e.distance_to(here) < FROM_WEIGHT:
				return true
	return false

# --- reading a record -----------------------------------------------------------------------------------------

## The two exchanges of a floor's records, the first first, or [].
static func parts_of(records: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in records:
		if str(r["kind"]) == KIND:
			out.append(r)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["n"][INDEX]) < int(b["n"][INDEX]))
	if out.size() != EXCHANGES:
		out.clear()
	return out

## How many of them are connected.
static func done_of(parts: Array) -> int:
	return parts.filter(func(r: Dictionary) -> bool: return str(r["state"]) == "done").size()

## How long it has been cranked at host time `t`, of n[TOTAL].
static func cranked(rec: Dictionary, t: float) -> float:
	var n: Array = rec["n"]
	if str(rec["state"]) == "done":
		return n[TOTAL]
	return minf(float(n[TOTAL]), float(n[BEFORE]) + (maxf(0.0, t - float(rec["since"])) if str(rec["state"]) == "turning" else 0.0))

static func point_of(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(rec["x"], rec["y"], rec["z"]) + Basis(Vector3.UP, float(rec["yaw"])) * local

static func hub_of(rec: Dictionary) -> Vector3:
	return point_of(rec, HUB)

## The line's legs for these two exchanges: to the first, to the second, to the call button.
static func legs(ward: Variant, parts: Array) -> Array[Line.Leg]:
	var stops: Array = []
	for r: Dictionary in parts:
		stops.append(Line.stop_at(ward, int(r["n"][HOUSE]), Vector3(r["x"], r["y"], r["z"]) + Basis(Vector3.UP, float(r["yaw"])) * Vector3(0, 0, 0.01), Line.BOX_TOP))
	stops.append(Line.stop_at(ward, int(ward.station_house), ward.station, Line.POST_TOP))
	return Line.legs(ward, stops)

# --- what F works --------------------------------------------------------------------------------------------------

## Whether a player looking from `eye` looks at it, near enough to work it.
static func looked_at(rec: Dictionary, eye: Vector3, yaw: float, pitch: float) -> bool:
	var d := hub_of(rec) - eye
	if d.length() > REACH:
		return false
	return rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z)))) <= VIEW_ACROSS and rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch)) <= VIEW_UP

## Whether the host takes a hand of this player on it: they are up, free, on its floor, in reach, about facing it, with no wall between
## (a door, a winch or a hide in reach as well changes nothing: has_f).
static func may_crank(rec: Dictionary, w: Api.Who, k: Api.Tick) -> bool:
	if not Weight.at_large(w, k):
		return false
	var at := hub_of(rec)
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if absf(w.body.y - float(rec["y"])) > FLOOR_NEAR or d.length() > REACH + REACH_SLACK or absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(75.0):
		return false
	return k.ward == null or not Reach.refused(k, at, w.body)

## Whether this press of F (the input's request and number, and where they look from) is an exchange's: the Ward then works no door and
## no winch with it (net/host.gd). `op` comes with the press; if it came a tick before, they are at the crank already.
static func has_f(records: Array, id: String, op: StringName, arg: Variant, eye: Vector3, yaw: float, pitch: float) -> bool:
	for rec in parts_of(records):
		if str(rec["state"]) == "done":
			continue
		if op == &"lock" and arg != null and int(arg) == FIRST + int(rec["n"][INDEX]):
			return true
		var hold: Array = rec["k"]["hold"]
		if not hold.is_empty() and str(hold[0]) == id and looked_at(rec, eye, yaw, pitch):
			return true
	return false

# --- the rules -----------------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	match StringName(str(rec["state"])):
		&"dead":
			var parts := parts_of(k.records)
			if parts.is_empty() or str(parts[int(n[INDEX]) - 1]["state"]) == "done":
				n[LIT_AT] = k.t
				ask.set_state(rec, &"lit")
		&"lit":
			for w in k.players:
				# (F still down: a request that comes late turns nothing with nobody's hand on it.)
				if w.press == FIRST + int(n[INDEX]) and w.use and may_crank(rec, w, k):
					rec["k"]["hold"] = [w.id, k.t]
					ask.set_state(rec, &"turning")
					ask.cue(rec, &"crank", _body(rec))
					return
		&"turning":
			_turn(rec, k, ask)

static func _turn(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var n: Array = rec["n"]
	var w := k.who(str(own["hold"][0])) if not (own["hold"] as Array).is_empty() else null
	if w != null and w.use:
		own["hold"][1] = k.t
	var far := cranked(rec, k.t)
	if w == null or k.t - float(own["hold"][1]) > OFF + 1e-9 or not may_crank(rec, w, k):
		n[BEFORE] = snappedf(far, 0.001)
		own["hold"] = []
		ask.set_state(rec, &"lit")
		return
	if w.use and far >= LOUD_FROM + LOUD_EVERY * float(own["loud"]) - 1e-9:
		own["loud"] = int(own["loud"]) + 1
		ask.noise(rec, w.body, Settings.f(k.tuning, S_LOUD, LOUD), w.id)
	if far >= float(n[TOTAL]) - 1e-9:
		n[BEFORE] = n[TOTAL]
		own["hold"] = []
		ask.set_state(rec, &"done")
		ask.cue(rec, &"through", _body(rec))

static func _body(rec: Dictionary) -> Move.Body:
	var at := point_of(rec, Vector3(0, 0, 0.3))
	return Move.Body.make(at.x, at.z, 0, at.y)

## The test channel. Nobody's hand is on it then.
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	if not state in [&"dead", &"lit", &"done"] or (state == &"dead" and int(rec["n"][INDEX]) == 0):
		return
	rec["k"]["hold"] = []
	if state == &"lit" and str(rec["state"]) != "lit":
		rec["n"][LIT_AT] = k.t
		rec["n"][BEFORE] = 0.0
		rec["k"]["loud"] = 0
	ask.set_state(rec, state)
