# The counterweight (PZ4): in one of the Hanging Ward's homes a netted bundle hangs under the ceiling, out of reach; its
# rope runs out through the wall and over the gap to another home, down to a square steel plate on the floor there, with
# three sandbags stacked beside it. Two weights on the plate bring the bundle down to the chest of whoever stands under
# it, for as long as they stay on. Not a danger: it rides on their base (sim/dangers.gd "extra", as the first three
# puzzles: lens_lock, breakers, standpipes).
#
# ONE RECORD a run, the same for every player, from the floor's seed. Its place is the plate: x, y, z the middle of its
# foot, yaw the way out from the wall behind it. States, by the weights on the plate:
#   rest (none) - one - down (two or more) - done (the bundle is empty: it hangs where it was emptied, and nothing here
#   works or sounds any more).
#   n = [the bundle's x, its floor's y, its z, the way it faces, how far down it was when the state began (0 to 1), one
#        number for five things (see _pack: what was taken, 1 the envelope and 2 the other thing; whether the other
#        thing is a carton and not a flare; whether the stack is on the plate's +x side; how many bags lie on the plate),
#        when a bag was last thrown (-1 never), when they last slid back (-1 never)]. Eight numbers: the wire takes no more.
#   How far down the bundle is now follows from the state, since and n (fall_of): the same on every screen, for one who
#   joins late too, and right when somebody steps off half way.
#
# THE RULES (step).
#   A player standing on the plate is a weight, and so is a bag that lies on it. One: the bundle sinks a hand's breadth.
#   Two: it comes down in TRAVEL seconds. Fewer again: it goes back up the same way. A player's own feet stay where they
#   are: nobody is lifted, moved or held, and nothing here is solid.
#   F kept down at the stack for THROW seconds throws a bag onto the plate. HOLD seconds (danger.counterweight.hold) after
#   the last one was thrown the plate tips and all of them slide back to the stack.
#   F at the bundle while it is down takes the envelope, and again what lies beside it, paid as the standpipes' chest pays.
#
# WHAT IS HEARD. A bag landing and the bags sliding back are a thud (danger.counterweight.thud_loud), the plate giving
# under somebody's step or rising after it a creak (danger.counterweight.creak_loud, a walked step's), taking from the
# bundle a careful search's noise. They go the way every noise of the Ward goes (net/host.gd hands them to
# sim/ward/state.gd hear_loud) and nothing here is told to the Rigger or asked of it. All but the last are at the plate,
# at the feet of whoever makes them: nobody can call the Rigger to the bundle's house, or to any house but the one they
# are in, by working the plate. The bags sliding back are nobody's noise, in the plate's house, once for a throw.
#
# WHERE (place): both ends on the ground floors of two of the homes (indoors: a step back from anything on a gallery is a
# step into the web), never the lift's, at best two that a fixed walkway joins, so that the rope crosses beside the way
# between them; the plate with its post against a wall, the bundle over open floor; both off the furniture, the doorways,
# the stairs, the windows, the lamps, the hang points and the station; the walk between them walk_min to walk_max seconds.
# The Ward is only read.
extends "res://sim/dangers/kind.gd"

const Move = preload("res://sim/move.gd")
const Noises = preload("res://sim/noise.gd")
const Settings = preload("res://sim/settings.gd")
const House = preload("res://sim/ward/house.gd")
const Homes = preload("res://sim/ward/homes.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Arm = preload("res://sim/ward/arm.gd")

const S_HOLD := &"danger.counterweight.hold"
const S_THUD := &"danger.counterweight.thud_loud"
const S_CREAK := &"danger.counterweight.creak_loud"
const S_PAY := &"danger.counterweight.pay"
const S_MIN := &"danger.counterweight.walk_min"
const S_MAX := &"danger.counterweight.walk_max"
const HOLD := 45.0
## Whoever throws a bag, looks at what it does, throws another and goes to see is not taken for it on nine Wards in ten
## (measured with the Rigger hearing as he does: at 15 m taken on 2 of 24, at 20 m on 6). Where he hears it he nearly always takes them.
const THUD_LOUD := 15.0
const CREAK_LOUD := 9.0
const PAY := 3.0
const WALK_MIN := 8.0
const WALK_MAX := 20.0
## Walking pace (m/s), for walk_min and walk_max.
const PACE := 3.0

## F kept down this long throws a bag. A hand off it (a lost packet) shorter than SLACK does not count.
const THROW := 2.0
const SLACK := 0.2
## Somebody on the plate whose inputs stop coming is a weight this much longer (a lost packet is not a step off).
const STAY := 0.3
## At most one creak in this long.
const REST := 1.0
## The bundle's whole way takes this long (seconds), and with one weight it is this much of the way down.
const TRAVEL := 2.0
const SAG := 0.13
## A screen offers the bundle from this far down, and the host still gives from this far (it went up meanwhile).
const OFFER := 0.9
const GIVE := 0.55

const STATES: Array[StringName] = [&"rest", &"one", &"down", &"done"]
const BAGS := 3
const ASKS := 2

## What F works, by number.
const STACK := 0
const TAKE := 1
const REACH := 1.7
const VIEW_ACROSS := 26.0
const VIEW_UP := 65.0
const REACH_SLACK := 0.6
## A thing is behind a wall when neither its middle nor a point this far to either side of it (as the eye sees it) can be
## seen. Whose hand is on it already keeps it while it can be seen from EYE_GIVE beside their eye: the last place a screen
## offers it at a door's edge, and the few centimetres between a screen and the host, take nothing out of a hand.
const PART := 0.12
const EYE_GIVE := 0.04
## Feet this far from a floor's height are on it.
const FLOOR_NEAR := 0.6

## Sizes (metres). The plate, its middle at the record's place, and how far past its edge a foot on it still counts.
const PLATE := 1.10
const EDGE := 0.07
## The post behind it (its wheel's middle at the top of the rope's way up), and its foot.
const POST_Z := -0.70
const POST_FOOT := 0.30
const POST_TOP := 2.205
## The stack beside it, the bags lying along the wall's normal.
const STACK_X := 0.84
const STACK_Z := -0.22
const BAG := Vector3(0.34, 0.20, 0.55)
## The bundle: its height over the floor, up and down (the hook it hangs by), and how tall and wide it is.
const HOOK_UP := 2.60
const HOOK_DOWN := 1.55
const LOAD_TALL := 0.592
const LOAD_WIDE := 0.41
## The rope goes through the homes' walls at this height, over every door and under the ceiling.
const ROPE_HIGH := 2.74

## Clear floor under the bundle, round its middle.
const LOAD_CLEAR := 0.45
const FROM_LAMP := 0.6
## From the web's hang points (over sim/ward/state.gd CUT_REACH: a cut's F is not ours) and the lift's button.
const FROM_HANG := 1.5
## The rope keeps this far from a lamp's chain.
const ROPE_FROM_LAMP := 0.25
## Where somebody at the stack stands, before it; nobody there is in reach of a door's own F.
const STAND := 0.75
## Out of reach of an inner door's F and of a hide's (sim/ward/state.gd INNER_DOOR_REACH, HIDE_REACH), and a little more.
const DOOR_FAR := 0.95
## The front door's own F is wider, and so is the way kept off it.
const FRONT_FAR := 1.2
## Better, where the Ward has it: a stand that is still nobody else's F when whoever takes it is this far beside it.
const ROOMY := 0.4

func kind_name() -> StringName:
	return &"counterweight"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.ward == null or p.ward.houses.is_empty() or not p.ward.houses[0].homes():
		return out
	var least := Settings.f(p.tuning, S_MIN, WALK_MIN) * PACE
	var most := maxf(least, Settings.f(p.tuning, S_MAX, WALK_MAX) * PACE)
	var ways := outdoor_ways(p.ward)
	# Every two houses, those a fixed walkway joins first, each half in the seed's order.
	var pairs: Array = []
	var n: int = p.ward.houses.size()
	for a in range(1, n):
		for b in range(1, n):
			if a != b:
				pairs.append([0.0 if _joined(p.ward, a, b) else 1.0, p.rng.next(), a, b])
	pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	var turn := p.rng.next()
	var reached := {}
	# First only where there is room to spare for whoever throws and whoever takes, then any that fit.
	for roomy: bool in [true, false]:
		var got := _pick(p, pairs, ways, turn, roomy, least, most, reached)
		if not got.is_empty():
			out.append(got)
			break
	return out

## The record at the first of these pairs of homes that has a plate and a bundle the right walk apart; {} when none has.
static func _pick(p: Api.Place, pairs: Array, ways: Array, turn: float, roomy: bool, least: float, most: float, reached: Dictionary) -> Dictionary:
	var plates := {}
	var loads := {}
	for pair: Array in pairs:
		var a: int = pair[2]
		var b: int = pair[3]
		if not plates.has(a):
			plates[a] = _some(plate_spots(p.ward, a).filter(func(s: Dictionary) -> bool: return not roomy or float(s["spare"]) >= ROOMY), turn)
		if (plates[a] as Array).is_empty():
			continue
		if not loads.has(b):
			loads[b] = _some(load_spots(p.ward, b).filter(func(l: Dictionary) -> bool: return not roomy or l["wide"]), turn)
		var best: Array = []
		var walls := 99
		for s: Dictionary in plates[a]:
			for l: Dictionary in loads[b]:
				var far: float = float(s["in"]) + float((ways[a] as Array)[b]) + float(l["in"])
				if far < least or far > most:
					continue
				var through := rope_walls(p.ward, a, s["post"], b, l["at"])
				if through < 0 or through > walls:
					continue
				if through < walls:
					best = []
					walls = through
				best.append([s, l])
		var first := int(floor(turn * float(best.size())))
		for i in best.size():
			var got: Array = best[(first + i) % best.size()]
			# Only where the Rigger's hand comes: nobody stands on the plate out of its reach. Looked at last: it is slow.
			var key := "%d:%s" % [a, got[0]["room"]]
			if not reached.has(key):
				reached[key] = hand_comes(p.ward.houses[a], got[0]["room"])
			if reached[key]:
				return _record(p, got[0], got[1])
	return {}

## At most this many spots of a house are looked at: evenly through the list, from where the seed says.
const LOOK := 14

static func _some(all: Array, turn: float) -> Array:
	if all.size() <= LOOK:
		return all
	var out: Array[Dictionary] = []
	for i in LOOK:
		out.append(all[int(floor((float(i) + turn) * float(all.size()) / float(LOOK)))])
	return out

static func _record(p: Api.Place, s: Dictionary, l: Dictionary) -> Dictionary:
	var at: Vector3 = s["at"]
	var under: Vector3 = l["at"]
	return {"x": snappedf(at.x, 0.01), "y": snappedf(at.y, 0.001), "z": snappedf(at.z, 0.01), "level": 0, "yaw": snappedf(float(s["yaw"]), 0.001), "state": &"rest",
		"n": [snappedf(under.x, 0.01), snappedf(under.y, 0.001), snappedf(under.z, 0.01), snappedf(float(l["yaw"]), 0.001), 0.0,
			_packed(0, 0 if p.flares else 1, 1 if float(s["side"]) > 0.0 else 0, 0), -1.0, -1.0],
		"k": {"on": {}, "hold": {}, "by": "", "crept": -INF, "houses": [s["house"], l["house"]]}}

static func _joined(ward: Variant, a: int, b: int) -> bool:
	for edge: Dictionary in ward.layout.bridges:
		if edge.kind != "winch" and ((int(edge.a) == a and int(edge.b) == b) or (int(edge.a) == b and int(edge.b) == a)):
			return true
	return false

## The parts of a home's ground floor (x and z, its own frame) nothing of ours may touch: the doorways' clear approaches,
## the front door's and the quarter its leaf swings through, the stairs, and before every window (the hand's own way in).
static func kept(house: House) -> Array[Rect2]:
	var plan: Dictionary = house.plan
	var ground: Dictionary = plan.storeys[0]
	var above: Dictionary = plan.storeys[1].stair if (plan.storeys as Array).size() > 1 else {}
	var out: Array[Rect2] = Homes.approaches(ground.doors, {}, above, house.floor_bounds)
	var x := float(plan.door.x)
	var w := float(plan.door.w)
	out.append(Rect2(x - w * 0.5, 0.0, w, Homes.APPROACH * 1.5))
	var leaf := Homes.front_leaf(x, w, int(plan.door.hinge))
	var hinge: Vector2 = leaf.hinge
	var long := float(leaf.length)
	out.append(Rect2(hinge.x if int(leaf.side) < 0 else hinge.x - long, 0.0, long, long))
	if not above.is_empty():
		out.append(Homes.shaft(above).grow(0.05))
	for win: Dictionary in ground.windows:
		out.append(Homes._window_front(win, house.floor_bounds))
	return out

## The furniture's footprints on the ground floor.
static func _footprints(house: House) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for piece: Dictionary in house.furniture:
		if int(piece.level) == 0:
			var b: AABB = piece.box
			out.append(Rect2(b.position.x, b.position.z, b.size.x, b.size.z))
	return out

static func _hits(r: Rect2, list: Array[Rect2]) -> bool:
	for o in list:
		if o.has_area() and r.intersects(o):
			return true
	return false

## Whether the Rigger's hand comes to this ground-floor room of a home from one opening or another.
static func hand_comes(house: House, room: StringName) -> bool:
	for opening: Dictionary in house.openings():
		if int(opening.get("storey", 0)) == 0 and house.reachable_areas(opening).has(room):
			return true
	return false

## Whether F at these feet (world) works a winch, a door or a hide of the Ward: nothing of ours is offered or taken there.
static func door_near(ward: Variant, feet: Vector3) -> bool:
	if int(ward.hide_in_reach(feet)[0]) >= 0:
		return true
	for button: Dictionary in ward.switches:
		if feet.distance_to(button.position) <= ward.WINCH_REACH:
			return true
	if int(ward._inner_door_near(feet)[0]) >= 0:
		return true
	for house: House in ward.houses:
		var near := house.to_local(feet)
		near.x -= house.door.get_center().x
		if Vector2(near.x, near.z).length() < 1.12 and absf(near.y) < FLOOR_NEAR:
			return true
	return false

## Whether a player may stand at this spot of a home's ground floor (its own frame), in room `room`: clear of what
## stands there (`things`) and of the stair, and out of reach of every door's and every hide's own F.
static func _stand_ok(house: House, room: Dictionary, things: Array[Rect2], at: Vector2) -> bool:
	if not (room.rect as Rect2).grow(-0.25).has_point(at):
		return false
	for o in things:
		if o.grow(0.17).has_point(at):
			return false
	return _spare(house, at) >= 0.0

## How far (metres) a spot of a home's ground floor is past being out of reach of the nearest door's or hide's own F.
static func _spare(house: House, at: Vector2) -> float:
	var out := at.distance_to(Vector2(house.door.get_center().x, 0.0)) - FRONT_FAR
	for d: Dictionary in house.inner_doors:
		if int(d.level) == 0:
			out = minf(out, at.distance_to(Vector2(d.at.x, d.at.z)) - DOOR_FAR)
	for hide: Dictionary in house.hides:
		var b: AABB = hide.box
		if absf(b.position.y) < FLOOR_NEAR:
			var near := at.clamp(Vector2(b.position.x, b.position.z), Vector2(b.end.x, b.end.z))
			out = minf(out, at.distance_to(near) - DOOR_FAR)
	return out

## What stands on the ground floor: the furniture and the stair.
static func _things(house: House) -> Array[Rect2]:
	var out := _footprints(house)
	if (house.plan.storeys as Array).size() > 1:
		out.append(Homes.shaft(house.plan.storeys[1].stair))
	return out

## Every place in house `id` the plate fits, its post against a wall: {house, room, at, yaw, side (of the stack), post
## (the post's middle), in (the walk to the front door), spare (_spare where somebody stands to throw)}, the places in the world.
static func plate_spots(ward: Variant, id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var house: House = ward.houses[id]
	var no: Array[Rect2] = kept(house)
	no.append_array(_footprints(house))
	var things := _things(house)
	var half := PLATE * 0.5
	for room: Dictionary in house.rooms_by_level[0]:
		var r := (room.rect as Rect2).grow(-House.WALL_THICKNESS * 0.5)
		for wall in 4:
			# `out_`: from the wall into the room; `along`: to the right of who looks at the wall's things from the room.
			var out_ := Vector2(0, 1).rotated(-PI * 0.5 * wall).round()
			var along := Vector2(out_.y, -out_.x)
			var span := absf(along.x) * r.size.x + absf(along.y) * r.size.y
			var back := r.get_center() - out_ * (absf(out_.x) * r.size.x + absf(out_.y) * r.size.y) * 0.5
			for side: float in [-1.0, 1.0]:
				var u := -span * 0.5 + 0.05
				while u <= span * 0.5 - 0.05:
					var at := back + along * u + out_ * (POST_FOOT * 0.5 - POST_Z + 0.02)
					u += 0.15
					var far := STACK_X + BAG.x * 0.5
					var box := Rect2(at + along * -side * half + out_ * (POST_Z - POST_FOOT * 0.5), Vector2.ZERO).expand(at + along * side * far + out_ * half).abs()
					if not r.encloses(box) or _hits(box, no):
						continue
					var stack := at + along * side * STACK_X + out_ * STACK_Z
					var stand := stack + out_ * (BAG.z * 0.5 + STAND - 0.25)
					if not _stand_ok(house, room, things, stand) or not _stand_ok(house, room, things, at):
						continue
					if _near_fixture(ward, id, house, at, FROM_HANG) or _near_fixture(ward, id, house, stand, FROM_HANG):
						continue
					var post := at + out_ * POST_Z
					var turn := house.to_world(Vector3(out_.x, 0, out_.y)) - house.to_world(Vector3.ZERO)
					# The stack's side in the plate's own frame, whose x goes with `along` turned as yaw turns it.
					var yaw := atan2(turn.x, turn.z)
					var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
					var to_stack := house.to_world(Vector3(along.x * side, 0, along.y * side)) - house.to_world(Vector3.ZERO)
					out.append({"house": id, "room": room.name, "at": house.to_world(Vector3(at.x, 0, at.y)), "yaw": yaw,
						"side": 1.0 if right.dot(to_stack) > 0.0 else -1.0, "post": house.to_world(Vector3(post.x, 0, post.y)),
						"in": indoor_way(house, room.name, at), "spare": _spare(house, stand)})
	return out

## Every place in house `id` the bundle can hang over: {house, room, at (the floor under it), yaw, in, wide (room to spare before it)}.
static func load_spots(ward: Variant, id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var house: House = ward.houses[id]
	var no: Array[Rect2] = kept(house)
	no.append_array(_footprints(house))
	var things := _things(house)
	for room: Dictionary in house.rooms_by_level[0]:
		var r := (room.rect as Rect2).grow(-House.WALL_THICKNESS * 0.5 - LOAD_CLEAR)
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		var x := r.position.x
		while x <= r.end.x:
			var z := r.position.y
			while z <= r.end.y:
				var at := Vector2(x, z)
				z += 0.25
				if _hits(Rect2(at - Vector2.ONE * LOAD_CLEAR, Vector2.ONE * LOAD_CLEAR * 2.0), no):
					continue
				if _near_lamp(house, at, at, FROM_LAMP) or _near_fixture(ward, id, house, at, FROM_HANG):
					continue
				# Somebody has to stand before it: at least three of eight ways round it, and it faces the one in the middle of them.
				var open: Array[Vector2] = []
				var way := Vector2.ZERO
				for k in 8:
					var d := Vector2.from_angle(TAU * k / 8.0)
					if _stand_ok(house, room, things, at + d * 0.8) and not _near_fixture(ward, id, house, at + d * 0.8, FROM_HANG):
						open.append(d)
						way += d
				if open.size() < 3:
					continue
				if way.length() < 0.5:
					way = Vector2(house.door.get_center().x, 0.0) - at
				# Of those, one with room to spare if there is one.
				var wide := open.filter(func(d: Vector2) -> bool: return _spare(house, at + d * 0.8) >= ROOMY)
				var front: Vector2 = wide[0] if not wide.is_empty() else open[0]
				for d: Vector2 in (wide if not wide.is_empty() else open):
					if d.dot(way) > front.dot(way):
						front = d
				way = front
				var turn := house.to_world(Vector3(way.x, 0, way.y)) - house.to_world(Vector3.ZERO)
				out.append({"house": id, "room": room.name, "at": house.to_world(Vector3(at.x, 0, at.y)), "yaw": atan2(turn.x, turn.z),
					"in": indoor_way(house, room.name, at), "wide": not wide.is_empty()})
			x += 0.25
	return out

## Whether the line from `a` to `b` (a home's frame) passes this near a ground-floor lamp's chain.
static func _near_lamp(house: House, a: Vector2, b: Vector2, near: float) -> bool:
	for room: StringName in house.areas:
		var lamp: Vector3 = house.areas[room]
		if Geometry2D.get_closest_point_to_segment(Vector2(lamp.x, lamp.z), a, b).distance_to(Vector2(lamp.x, lamp.z)) < near:
			return true
	return false

## Whether a spot is this near where somebody hangs in the web, or the station's button.
static func _near_fixture(ward: Variant, id: int, house: House, at: Vector2, near: float) -> bool:
	var here := house.to_world(Vector3(at.x, 0, at.y))
	for h: Dictionary in ward.hang_points:
		if int(h.house) == id and here.distance_to(h.at) < near:
			return true
	return int(ward.station_house) == id and here.distance_to(ward.station) < near

## The walk (metres) from a spot of a home's room to its front door, through its inner doorways.
static func indoor_way(house: House, room: StringName, at: Vector2) -> float:
	var front := Vector2(house.door.get_center().x, 0.3)
	# [how far, room, where]: the nearest first, every doorway once.
	var todo: Array = [[0.0, room, at]]
	var seen := {}
	while not todo.is_empty():
		var i := 0
		for k in todo.size():
			if float(todo[k][0]) < float(todo[i][0]):
				i = k
		var e: Array = todo.pop_at(i)
		if e[1] == &"":
			return e[0]
		if e[1] == house.front_room():
			todo.append([float(e[0]) + (e[2] as Vector2).distance_to(front) + 0.3, &"", front])
		for k in house.inner_doors.size():
			var d: Dictionary = house.inner_doors[k]
			if int(d.level) != 0 or seen.has([k, e[1]]) or not (d.rooms as Array).has(e[1]):
				continue
			seen[[k, e[1]]] = true
			var there := Vector2(d.at.x, d.at.z)
			var other: StringName = d.rooms[1] if d.rooms[0] == e[1] else d.rooms[0]
			todo.append([float(e[0]) + (e[2] as Vector2).distance_to(there), other, there])
	return INF

## The walk (metres) outdoors from every home's front door to every other's: round the galleries and over the fixed
## walkways, never the drawbridge. INF: none.
static func outdoor_ways(ward: Variant) -> Array:
	var places: Array = []   # [house, where round its gallery (m), where]
	var n: int = ward.houses.size()
	for i in n:
		var house: House = ward.houses[i]
		var door := house.to_world(Vector3(house.door.get_center().x, 0.0, -0.8))
		places.append([i, _round(ward, i, door), door])
	var links: Array = []    # [place, place, how far]
	for edge: Dictionary in ward.layout.bridges:
		if edge.kind == "winch":
			continue
		var path: Array = edge.path
		var far := 0.0
		for k in range(1, path.size()):
			far += Vector3(path[k][0], path[k][2], path[k][1]).distance_to(Vector3(path[k - 1][0], path[k - 1][2], path[k - 1][1]))
		for e: Array in [[int(edge.a), path[0]], [int(edge.b), path[-1]]]:
			var at := Vector3(e[1][0], e[1][2], e[1][1])
			places.append([e[0], _round(ward, e[0], at), at])
		links.append([places.size() - 2, places.size() - 1, far + 1.6])
	var m := places.size()
	var d: Array = []
	for i in m:
		var row := PackedFloat64Array()
		row.resize(m)
		row.fill(INF)
		row[i] = 0.0
		for j in m:
			if i != j and places[i][0] == places[j][0]:
				var site: Dictionary = ward.layout.houses[places[i][0]]
				var whole := 2.0 * (float(site.w) + float(site.d) + 2.0 * Layout.GALLERY)
				var gap := absf(float(places[i][1]) - float(places[j][1]))
				row[j] = minf(gap, whole - gap)
		d.append(row)
	for l: Array in links:
		d[l[0]][l[1]] = l[2]
		d[l[1]][l[0]] = l[2]
	for k in m:
		for i in m:
			for j in m:
				if d[i][k] + d[k][j] < d[i][j]:
					d[i][j] = d[i][k] + d[k][j]
	return d

## How far round the middle of house `id`'s gallery a place is, from its north-west corner on.
static func _round(ward: Variant, id: int, at: Vector3) -> float:
	var site: Dictionary = ward.layout.houses[id]
	var h := Vector2(float(site.w), float(site.d)) * 0.5 + Vector2.ONE * Layout.GALLERY * 0.5
	var q := (Vector2(at.x - float(site.x), at.z - float(site.y))).clamp(-h, h)
	# Onto the nearest side.
	var gaps := [q.y + h.y, h.x - q.x, h.y - q.y, q.x + h.x]
	match gaps.find(gaps.min()):
		0:
			return q.x + h.x
		1:
			return h.x * 2.0 + q.y + h.y
		2:
			return h.x * 2.0 + h.y * 2.0 + h.x - q.x
	return h.x * 4.0 + h.y * 2.0 + h.y - q.y

# --- the rope ----------------------------------------------------------------------------------------------

## How many inner walls the rope from the post (world) to over the bundle goes through on its straight way, or -1 when it
## cannot go so: through a third house, a stair's well, a lamp's chain, or the board over a front door.
static func rope_walls(ward: Variant, plate_house: int, post: Vector3, load_house: int, under: Vector3) -> int:
	var a := Vector2(post.x, post.z)
	var b := Vector2(under.x, under.z)
	for i: int in ward.houses.size():
		if i != plate_house and i != load_house:
			var site: Dictionary = ward.layout.houses[i]
			var r := Rect2(float(site.x) - float(site.w) * 0.5, float(site.y) - float(site.d) * 0.5, float(site.w), float(site.d)).grow(0.5)
			if not through(r, a, b).is_empty():
				return -1
	var walls := 0
	for e: Array in [[plate_house, post, under], [load_house, under, post]]:
		var house: House = ward.houses[e[0]]
		var from := house.to_local(e[1])
		var to := house.to_local(e[2])
		var p := Vector2(from.x, from.z)
		var cut := through(house.floor_bounds, p, Vector2(to.x, to.z))
		if cut.is_empty():
			return -1
		var q: Vector2 = cut[1]
		if q.y < 0.05 and absf(q.x - house.door.get_center().x) < 1.0:
			return -1
		if _near_lamp(house, p, q, ROPE_FROM_LAMP):
			return -1
		var above: Dictionary = house.plan.storeys[1].stair if (house.plan.storeys as Array).size() > 1 else {}
		if not above.is_empty() and not through(Homes.shaft(above), p, q).is_empty():
			return -1
		for w: AABB in house.walls:
			var flat := Rect2(w.position.x, w.position.z, w.size.x, w.size.z)
			if w.position.y >= 0.0 and w.end.y > ROPE_HIGH and house.floor_bounds.grow(-0.2).has_point(flat.get_center()) and not through(flat, p, q).is_empty():
				walls += 1
	return walls

## Where a straight line goes into and out of a rectangle: [in, out], or [] when it misses it.
static func through(r: Rect2, a: Vector2, b: Vector2) -> Array:
	var lo := 0.0
	var hi := 1.0
	var d := b - a
	for k in 2:
		if absf(d[k]) < 1e-9:
			if a[k] < r.position[k] or a[k] > r.end[k]:
				return []
			continue
		var s := (r.position[k] - a[k]) / d[k]
		var e := (r.end[k] - a[k]) / d[k]
		lo = maxf(lo, minf(s, e))
		hi = minf(hi, maxf(s, e))
	return [] if lo > hi else [a + d * lo, a + d * hi]

## The rope's fixed points between the post's wheel and the pulley over the bundle: where it leaves the plate's house and
## where it goes into the bundle's (world, ROPE_HIGH over each floor). [] when the houses cannot be told.
static func rope_holes(ward: Variant, rec: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var post := post_of(rec)
	var under := under_of(rec)
	for e: Array in [[post, under], [under, post]]:
		for house: House in ward.houses:
			var p := house.to_local(e[0])
			if absf(p.y) < 0.3 and house.floor_bounds.has_point(Vector2(p.x, p.z)):
				var q := house.to_local(e[1])
				var cut := through(house.floor_bounds, Vector2(p.x, p.z), Vector2(q.x, q.z))
				if not cut.is_empty():
					out.append(house.to_world(Vector3((cut[1] as Vector2).x, ROPE_HIGH, (cut[1] as Vector2).y)))
				break
	return out if out.size() == 2 else [] as Array[Vector3]

# --- the numbers on the wire ----------------------------------------------------------------------------------

static func _packed(taken: int, carton: int, right: int, bags: int) -> int:
	return taken + carton * 4 + right * 8 + bags * 16

static func _pack(rec: Dictionary) -> int:
	return int(roundf(float((rec["n"] as Array)[5])))

## What was taken: 1 the envelope, 2 the other thing.
static func taken(rec: Dictionary) -> int:
	return _pack(rec) & 3

static func is_carton(rec: Dictionary) -> bool:
	return _pack(rec) & 4 != 0

## The side of the plate the stack is on, in its own frame: 1 or -1.
static func side_of(rec: Dictionary) -> float:
	return 1.0 if _pack(rec) & 8 != 0 else -1.0

static func bags_on(rec: Dictionary) -> int:
	return _pack(rec) >> 4

static func _set_bags(rec: Dictionary, bags: int) -> void:
	rec["n"][5] = (_pack(rec) & 15) + bags * 16

## The floor under the bundle.
static func under_of(rec: Dictionary) -> Vector3:
	var n: Array = rec["n"]
	return Vector3(float(n[0]), float(n[1]), float(n[2]))

static func _in_world(rec: Dictionary, local: Vector3) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * local

static func post_of(rec: Dictionary) -> Vector3:
	return _in_world(rec, Vector3(0, 0, POST_Z))

static func stack_of(rec: Dictionary) -> Vector3:
	return _in_world(rec, Vector3(STACK_X * side_of(rec), 0, STACK_Z))

## How far down the bundle hangs for ever in `state` (0 up, 1 down).
static func rests_at(state: StringName) -> float:
	match state:
		&"one":
			return SAG
		&"down", &"done":
			return 1.0
	return 0.0

## How far down it is at host time `t`.
static func fall_of(rec: Dictionary, t: float) -> float:
	return move_toward(float((rec["n"] as Array)[4]), rests_at(StringName(str(rec["state"]))), maxf(0.0, t - float(rec["since"])) / TRAVEL)

## The bundle's hook at host time `t`.
static func hook_of(rec: Dictionary, t: float) -> Vector3:
	return under_of(rec) + Vector3.UP * lerpf(HOOK_UP, HOOK_DOWN, fall_of(rec, t))

# --- what F works -------------------------------------------------------------------------------------

## The things that can be worked at host time `t`, by number; `from`: how far down the bundle must be.
static func open_things(rec: Dictionary, t: float, from := OFFER) -> Array[int]:
	var out: Array[int] = []
	if StringName(str(rec["state"])) == &"done":
		return out
	if bags_on(rec) < BAGS:
		out.append(STACK)
	if fall_of(rec, t) >= from:
		out.append(TAKE)
	return out

static func thing_at(rec: Dictionary, i: int, t: float) -> Vector3:
	if i == STACK:
		return stack_of(rec) + Vector3.UP * BAG.y * maxf(1.0, float(BAGS - bags_on(rec)))
	return hook_of(rec, t) + Vector3.DOWN * LOAD_TALL * 0.5

## The thing a player looking from `eye` would work, or -1 (the first lock's rule: in reach and view, the nearest the
## middle of it, across above all).
static func aimed(rec: Dictionary, eye: Vector3, yaw: float, pitch: float, t: float) -> int:
	var best := -1
	var best_off := INF
	for i in open_things(rec, t):
		var d := thing_at(rec, i, t) - eye
		if d.length() > REACH:
			continue
		var across := rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z))))
		var up := rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch))
		if across > VIEW_ACROSS or up > VIEW_UP:
			continue
		var off := Vector2(across, up / 3.0).length()
		if off < best_off:
			best = i
			best_off = off
	return best

## Whether a wall, a floor or a shut door of the Ward's homes stands between an eye and thing `i`: the same for what a
## screen offers and for what the host takes (`held`: the hand is on it already, and the host's own measure always).
static func walled(ward: Variant, rec: Dictionary, i: int, eye: Vector3, t: float, held := false) -> bool:
	if ward == null:
		return false
	var at := thing_at(rec, i, t)
	if _hidden(ward, at, eye):
		if not held:
			return true
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			if not _hidden(ward, at, eye + way * EYE_GIVE):
				return false
		return true
	return false

static func _hidden(ward: Variant, at: Vector3, eye: Vector3) -> bool:
	var beside := Vector3(eye.z - at.z, 0, at.x - eye.x).normalized() * PART
	return _crosses(ward, eye, at) and _crosses(ward, eye, at + beside) and _crosses(ward, eye, at - beside)

static func _crosses(ward: Variant, from: Vector3, to: Vector3) -> bool:
	for h: int in ward.houses.size():
		var house: House = ward.houses[h]
		var a := house.to_local(from)
		var b := house.to_local(to)
		if not Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z))).grow(0.3).intersects(house.floor_bounds):
			continue
		var solid: Array[AABB] = house.walls.duplicate()
		solid.append_array(house.upper_envelope)
		for storey in house.storeys:
			solid.append_array(storey.slab)
			solid.append_array(storey.partitions)
		var open: bool = ward.arm.door_open if ward.resident_house == h and ward.arm != null else bool(ward.requested_doors.get(h, true))
		if not open:
			solid.append(house.door)
		for d: int in house.inner_doors.size():
			if house.inner_open[d] == 0:
				solid.append(house.inner_doors[d].leaf)
		for box: AABB in solid:
			if Arm._hits_box(a, b, box, 0.0):
				return true
	return false

## Whether the host takes an ask for thing `i` from this player: it is there to be worked, and they are up, free, on its
## floor, in reach (REACH_SLACK more than their screen asked), about facing it, with no wall between, and at no door.
static func may_work(rec: Dictionary, i: int, w: Api.Who, k: Api.Tick) -> bool:
	if not open_things(rec, k.t, GIVE).has(i) or not at_large(w, k):
		return false
	var at := thing_at(rec, i, k.t)
	var ground := float(rec["y"]) if i == STACK else under_of(rec).y
	var d := Vector2(at.x - w.body.x, at.z - w.body.z)
	if absf(w.body.y - ground) > FLOOR_NEAR or d.length() > REACH + REACH_SLACK:
		return false
	# Right under the bundle no way is towards it.
	if d.length() > 0.3 and absf(angle_difference(w.yaw, atan2(-d.x, -d.y))) > deg_to_rad(75.0):
		return false
	var feet := Vector3(w.body.x, w.body.y, w.body.z)
	return k.ward == null or not (walled(k.ward, rec, i, feet + Vector3.UP * House.STAND_EYE, k.t, true) or door_near(k.ward, feet))

## On their feet and at nobody's mercy: not hidden, caught, hung in the web or aboard.
static func at_large(w: Api.Who, k: Api.Tick) -> bool:
	if not w.up or w.hidden or w.aboard or w.body == null:
		return false
	return k.ward == null or not (k.ward.hidden.has(w.id) or k.ward.webbed.has(w.id) or k.ward.caught.has(w.id))

## Whether feet are on the plate, `by` metres past its edge still counting.
static func on_plate(rec: Dictionary, at: Move.Body, by := 0.0) -> bool:
	if at == null or absf(at.y - float(rec["y"])) > FLOOR_NEAR:
		return false
	var q := Basis(Vector3.UP, float(rec["yaw"])).inverse() * Vector3(at.x - float(rec["x"]), 0, at.z - float(rec["z"]))
	return maxf(absf(q.x), absf(q.z)) <= PLATE * 0.5 + by

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if StringName(rec["state"]) == &"done":
		return
	var own: Dictionary = rec["k"]
	var stepped := _feet(rec, k)
	var threw := ""
	for w in k.players:
		if w.press >= 0:
			# A key pressed again was let go before.
			(own["hold"] as Dictionary).erase(w.id)
		if (w.press == STACK or w.press == TAKE) and may_work(rec, w.press, w, k):
			if w.press == TAKE:
				_take(rec, w, k, ask)
				if StringName(rec["state"]) == &"done":
					return
			else:
				# [since when, when their hand was last on it]
				own["hold"][w.id] = [k.t, k.t]
		if (own["hold"] as Dictionary).has(w.id) and _hold(rec, w, k, ask):
			threw = w.id
	for id: String in (own["hold"] as Dictionary).keys():
		if k.who(id) == null:
			(own["hold"] as Dictionary).erase(id)
	var n: Array = rec["n"]
	var slid := false
	if bags_on(rec) > 0 and k.t - float(n[6]) >= Settings.f(k.tuning, S_HOLD, HOLD) - 1e-9:
		_set_bags(rec, 0)
		n[7] = k.t
		slid = true
		ask.cue(rec, &"slide", _plate(rec))
		ask.noise(rec, _plate(rec), Settings.f(k.tuning, S_THUD, THUD_LOUD), "", str(own["by"]))
	var weight := bags_on(rec) + (own["on"] as Dictionary).size()
	var state: StringName = [&"rest", &"one", &"down"][mini(weight, ASKS)]
	if state == StringName(rec["state"]):
		return
	var up := rests_at(state) < rests_at(StringName(rec["state"]))
	n[4] = snappedf(fall_of(rec, k.t), 0.001)
	ask.set_state(rec, state)
	ask.cue(rec, &"rise" if up else (&"taut" if state == &"one" else &"haul"), _plate(rec))
	# A thud says it already; a step on or off the plate is heard as its own creak.
	if threw == "" and not slid and k.t - float(own["crept"]) >= REST - 1e-9:
		own["crept"] = k.t
		var by := k.who(stepped) if stepped != "" else null
		ask.noise(rec, by.body if by != null and by.body != null else _plate(rec), Settings.f(k.tuning, S_CREAK, CREAK_LOUD), stepped if by != null else "")

static func _plate(rec: Dictionary) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))

## Who stands on the plate now (k.on: id -> when they were last seen there); returns who stepped on or off it last.
static func _feet(rec: Dictionary, k: Api.Tick) -> String:
	var on: Dictionary = rec["k"]["on"]
	var last := ""
	for w in k.players:
		if at_large(w, k) and on_plate(rec, w.body, EDGE if on.has(w.id) else 0.0):
			if not on.has(w.id):
				last = w.id
			on[w.id] = k.t
		elif on.has(w.id) and (w.up or w.down or w.out or w.pinned or k.t - float(on[w.id]) > STAY + 1e-9):
			on.erase(w.id)
			last = w.id
	for id: String in on.keys():
		if k.who(id) == null:
			on.erase(id)
			last = id
	return last

## A hand on the stack: kept there THROW seconds a bag goes over. Off it, turned away or gone, none does. True: it went.
static func _hold(rec: Dictionary, w: Api.Who, k: Api.Tick, ask: Api.Asks) -> bool:
	var own: Dictionary = rec["k"]
	var h: Array = own["hold"][w.id]
	if w.use:
		h[1] = k.t
	if not may_work(rec, STACK, w, k) or k.t - float(h[1]) > SLACK + 1e-9:
		(own["hold"] as Dictionary).erase(w.id)
		return false
	if not w.use or k.t - float(h[0]) < THROW - 1e-9:
		return false
	(own["hold"] as Dictionary).erase(w.id)
	_set_bags(rec, bags_on(rec) + 1)
	rec["n"][6] = k.t
	own["by"] = w.id
	ask.cue(rec, &"thud", _plate(rec))
	ask.noise(rec, w.body, Settings.f(k.tuning, S_THUD, THUD_LOUD), w.id)
	return true

## The envelope first, then what lies beside it. A bag too full for that leaves it there.
static func _take(rec: Dictionary, w: Api.Who, k: Api.Tick, ask: Api.Asks) -> void:
	var got := false
	if taken(rec) & 1 == 0:
		got = ask.found(rec, w.id, Settings.f(k.tuning, S_PAY, PAY))
		if got:
			rec["n"][5] = _pack(rec) | 1
	elif taken(rec) & 2 == 0:
		got = ask.carton(rec, w.id) if is_carton(rec) else ask.flare(rec, w.id)
		if got:
			rec["n"][5] = _pack(rec) | 2
	if not got:
		return
	ask.noise(rec, w.body, Noises.search_radius(false, k.tuning), w.id)
	if taken(rec) == 3:
		rec["n"][4] = snappedf(fall_of(rec, k.t), 0.001)
		rec["k"]["hold"] = {}
		ask.set_state(rec, &"done")

## The test channel's `dangerstate`: the state with the bags that keep it (they slide back as any do).
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	if not STATES.has(state):
		return
	rec["n"][4] = snappedf(fall_of(rec, k.t), 0.001)
	rec["k"]["hold"] = {}
	_set_bags(rec, {&"one": 1, &"down": 2}.get(state, 0))
	rec["n"][6] = k.t if bags_on(rec) > 0 else -1.0
	rec["n"][5] = (_pack(rec) & ~3) + (3 if state == &"done" else 0)
	ask.set_state(rec, state)
