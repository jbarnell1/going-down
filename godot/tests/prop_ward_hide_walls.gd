# WR7: on the Hanging Ward nobody gets into a hiding place through a wall, and nobody is ever stuck in one.
#   1. A hide is offered, and taken, only where some part of it within reach has no wall and no shut door before it. A doorway and
#      an open door are free, and no place in the hide's own room is lost. Every place about every hide of whole Wards, against a
#      plain search of its own (_open: many lines at three heights, where the rules look along the edges).
#   2. Two real screens and the real host: from the stair in a terrace's hall, over the kitchen table behind the wall, whose eyes
#      are lower than the feet there, F used to put a player where the host took nothing more from them. Now F does nothing there.
#   3. And should somebody be in a hide whose eyes are under their feet all the same (a piece beside a stair, any height the
#      rules allow), every input is one the host takes, F gets them out, and they walk on.
#   4. In a hide F is the way out and nothing else: not the call button's beside it, not that of an item no hand is free for
#      (this one on every floor with hides).
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const HideRace = preload("res://tests/prop_ward_hide_race.gd")
const WardButton = preload("res://tests/test_ward_button.gd")
const HidesView = preload("res://client/ward/hides_view.gd")
const HideView = preload("res://client/hide_view.gd")
const Ward = preload("res://sim/ward/state.gd")
const House = preload("res://sim/ward/house.gd")
const Hides = preload("res://sim/hides.gd")
const Exchange = preload("res://sim/dangers/wrong_address.gd")
const Run = preload("res://sim/run.gd")
const Seek = preload("res://sim/seek.gd")
const Inventory = preload("res://sim/inventory.gd")
const Move = preload("res://sim/move.gd")
const Protocol = preload("res://net/protocol.gd")
const Transport = preload("res://net/transport.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")

const FRAME := HideRace.FRAME
const GET_OUT := HideRace.GET_OUT

# ---------------------------------------------------------------------------------------------
# The rules alone.

## The hide of the rule before this one: the nearest in reach, whatever is between.
static func _nearest(w: Ward, feet: Vector3) -> Array:
	var best := [-1, -1]
	var near := 0.9
	for i in w.houses.size():
		var l := w.houses[i].to_local(feet)
		for k in w.houses[i].hides.size():
			var box: AABB = w.houses[i].hides[k].box
			var gap := Vector2(l.x - clampf(l.x, box.position.x, box.end.x), l.z - clampf(l.z, box.position.z, box.end.z)).length()
			if absf(l.y - box.position.y) <= 0.6 and gap <= near:
				near = gap
				best = [i, k]
	return best

## Every wall, floor and shut inner door of a house, a centimetre slimmer (a line along a wall's face is not through it).
static func _solid(h: House) -> Array[AABB]:
	var all: Array[AABB] = h.walls.duplicate()
	all.append_array(h.upper_envelope)
	for s in h.storeys:
		all.append_array(s.slab)
		all.append_array(s.partitions)
	for k in h.inner_doors.size():
		if h.inner_open[k] == 0:
			all.append(h.inner_doors[k].leaf)
	var out: Array[AABB] = []
	for b in all:
		out.append(b.grow(-0.01))
	return out

static func _free(solid: Array[AABB], a: Vector3, b: Vector3) -> bool:
	for s in solid:
		if s.has_point(a) or s.has_point(b) or s.intersects_segment(a, b) != null:
			return false
	return true

## Whether some part of a hide's sides within 0.9 m (flat) can be seen from a player's waist, chest or eyes.
static func _open(solid: Array[AABB], box: AABB, l: Vector3) -> bool:
	var nx := maxi(1, roundi(box.size.x / 0.1))
	var nz := maxi(1, roundi(box.size.z / 0.1))
	var rim: Array[Vector2] = []
	for i in nx + 1:
		for z: float in [box.position.z, box.end.z]:
			rim.append(Vector2(box.position.x + box.size.x * i / nx, z))
	for i in nz + 1:
		for x: float in [box.position.x, box.end.x]:
			rim.append(Vector2(x, box.position.z + box.size.z * i / nz))
	rim.append(Vector2(clampf(l.x, box.position.x, box.end.x), clampf(l.z, box.position.z, box.end.z)))
	for p in rim:
		if p.distance_to(Vector2(l.x, l.z)) > 0.9 + 1e-6:
			continue
		for up: float in [0.15, minf(box.size.y, 1.4)]:
			for y: float in [0.84, 1.25, 1.6]:
				if _free(solid, l + Vector3.UP * y, Vector3(p.x, box.position.y + up, p.y)):
					return true
	return false

## The places (feet) where a body can stand within 1.2 m of a hide, `grid` apart, at any height the rules allow.
static func _about(w: Ward, house: int, hide: int, grid: float) -> Array[Vector3]:
	var h := w.houses[house]
	var box: AABB = h.hides[hide].box
	var out: Array[Vector3] = []
	var had := {}
	for ix in range(-ceili(1.2 / grid), ceili((box.size.x + 1.2) / grid) + 1):
		for iz in range(-ceili(1.2 / grid), ceili((box.size.z + 1.2) / grid) + 1):
			for from: float in [0.0, 0.5, -0.5]:
				var q := h.to_world(box.position + Vector3(ix * grid, from, iz * grid))
				var y := w.footing.walking_height(Vector2(q.x, q.z), q.y, w.bridge_lowered)
				if not is_finite(y) or absf(y - q.y + from) > 0.6:
					continue
				q.y = y
				var key := Vector3i(ix, iz, roundi(y * 20.0))
				if not had.has(key) and w.walk_clear(q, q):
					had[key] = true
					out.append(q)
	return out

static func _room(h: House, l: Vector3) -> StringName:
	return h.area_at_any(l + Vector3.UP)

func test_no_offer_through_a_wall_and_none_lost(t: T) -> void:
	var n := {"own room": 0, "through a doorway": 0, "wall, from outside": 0, "wall, from another room": 0, "another hide there": 0}
	var us := 0
	var calls := 0
	for i in (2 if t.quick else 8):
		var w := HideRace._ward("wr5-%d" % i)
		for house in w.houses.size():
			var h := w.houses[house]
			var solid := _solid(h)
			for hide in h.hides.size():
				for feet in _about(w, house, hide, 0.2):
					var was := _nearest(w, feet)
					var now := w.hide_in_reach(feet)
					var t0 := Time.get_ticks_usec()
					w.hide_in_reach(feet)
					us += Time.get_ticks_usec() - t0
					calls += 1
					if was != [house, hide]:
						continue
					var l := h.to_local(feet)
					var what := "wr5-%d %d/%d (%s, %s) at %s" % [i, house, hide, h.hides[hide].kind, h.hides[hide].room, l]
					var own: bool = _room(h, l) == StringName(h.hides[hide].room)
					if _open(solid, h.hides[hide].box, l):
						n["own room" if own else "through a doorway"] += 1
						t.check(now == was, "%s: nothing between, offered as ever: %s" % [what, now])
					else:
						n["wall, from outside" if _room(h, l) == &"" else "wall, from another room"] += 1
						t.check(not own, "%s: a wall between, in its own room" % what)
						t.check(now != was, "%s: not through the wall" % what)
						if int(now[0]) >= 0:
							n["another hide there"] += 1
							var other := w.houses[now[0]]
							t.check(_open(_solid(other), other.hides[now[1]].box, other.to_local(feet)), "%s: nor another one through a wall: %s" % [what, now])
	t.note("places: %s; %.1f us a call" % [n, float(us) / maxi(1, calls)])
	t.check(n["own room"] > 1000 and n["through a doorway"] > 0 and n["wall, from outside"] > 100 and n["wall, from another room"] > 50, "every sort was met: %s" % [n])

## Feet from which a screen offers a hide through an open doorway: [house, hide, feet, the door that shuts it off], or [].
static func _by_doorway(w: Ward) -> Array:
	for house in w.houses.size():
		var h := w.houses[house]
		for hide in h.hides.size():
			for feet in _about(w, house, hide, 0.2):
				if _room(h, h.to_local(feet)) in [StringName(h.hides[hide].room), &""] or HidesView.near(w, feet, null) != [house, hide]:
					continue
				for door in h.inner_doors.size():
					h.inner_open[door] = 0
					var shut := w.hide_in_reach(feet)
					h.inner_open[door] = 1
					if shut != [house, hide]:
						return [house, hide, feet, door]
	return []

## Where an exchange may hang keeps clear of every hide in reach, behind a wall or not, as before: a floor's seed gives what it gave.
func test_the_exchanges_hang_where_they_did(t: T) -> void:
	var beside := 0
	for i: int in ([0, 3] if t.quick else range(24)):
		var w := HideRace._ward("wr5-%d" % i)
		var now := []
		for house in range(1, w.houses.size()):
			now.append(str(Exchange.spots(w, house)))
		for house in range(1, w.houses.size()):
			var h := w.houses[house]
			for hide in h.hides.size():
				h._walls_by_hide[hide] = [] as Array[AABB]   # (no wall counts: the rule before)
			t.eq(now[house - 1], str(Exchange.spots(w, house)), "wr5-%d, house %d" % [i, house])
			beside += int(now[house - 1] != "[]")
	t.check(beside > 0, "exchanges fit there")

func test_a_shut_door_is_a_wall(t: T) -> void:
	var met := 0
	for i: int in ([0, 3] if t.quick else [0, 1, 2, 3, 4, 5, 6, 7]):
		var w := HideRace._ward("wr5-%d" % i)
		var c := _by_doorway(w)
		if c.is_empty():
			continue
		met += 1
		var feet: Vector3 = c[2]
		var events: Array[Dictionary] = []
		t.check(w.use_inner_door(c[0], c[3], false, 1.0, events), "wr5-%d: the inner door shuts" % i)
		t.check(w.hide_in_reach(feet) != [c[0], c[1]] and not (w.toggle_hide("p1", feet, false, 1.0, events) and [w.hidden.p1.house, w.hidden.p1.hide] == [c[0], c[1]]), "wr5-%d: shut, no way to the hide behind it" % i)
		w.hidden.clear()
		w.use_inner_door(c[0], c[3], false, 1.0, events)
		t.check(w.hide_in_reach(feet) == [c[0], c[1]] and w.toggle_hide("p1", feet, false, 1.0, events), "wr5-%d: open again, into it" % i)
	t.check(met > 0, "a hide through a doorway was met")
	# A front door: a piece just inside one (no home has any there).
	var w := HideRace._ward("wr5-0")
	var h := w.houses[1]
	var at := h.door.get_center()
	h.hides.append(_piece(AABB(Vector3(at.x - 0.4, 0.0, 0.3), Vector3(0.8, 0.75, 0.6)), h))
	var feet := h.to_world(Vector3(at.x, 0.0, -0.4))
	t.eq(w.hide_in_reach(feet), [1, h.hides.size() - 1], "through the open front door")
	w.requested_doors[1] = false
	t.eq(w.hide_in_reach(feet), [-1, -1], "not through the shut one")

static func _piece(box: AABB, h: House) -> Dictionary:
	var made := Hides.ward_home_hides([{"kind": &"table", "hide": &"table", "level": 0, "room": h.room_at(0, box.get_center()), "box": box}])
	return made[0]

# ---------------------------------------------------------------------------------------------
# Real screens, the real host.

## HideRace's two screens, their W, and F as client/main.gd _game_input gives it out: the call's before the hide's. Everything a
## screen sends is read as the host reads it.
class Rig extends HideRace.Rig:
	var refused := {}
	var lowest := {}

	func frame() -> void:
		now += FRAME
		net.now = now
		host.update(now)
		for s in screens:
			if s.floor != null:
				s.link.ward_model = s.floor.model
				s.link.call_spot = s.floor.call_spot()
			var key: Array = keys.get(s.id, [false, false])
			var last: Dictionary = snaps.get(s.id, {})
			var call: bool = key[0] and bool((last.get("me", {}) as Dictionary).get("canCall", false))
			var hide: bool = key[0] and not call and (int(last.get("nearHide", -1)) >= 0 or note(s.id) == GET_OUT)
			snaps[s.id] = s.link.step(now, {"dt": FRAME, "f": s.f, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "use": s.use, "hfov": 90.0, "vfov": 70.0,
				"hide": hide, "hideFast": key[1], "call": call})
			var c: Variant = s.link.client()
			if c != null and c.last_input != "":
				var m: Variant = Protocol.decode(c.last_input)
				if m == null:
					refused[s.id] = int(refused.get(s.id, 0)) + 1
				else:
					lowest[s.id] = minf(float(lowest.get(s.id, 99.0)), m["eye"])
			_ward_frame(s)
		keys.clear()

	func press(id: String, seconds := 0.4) -> void:
		keys = {id: [true, false]}
		frame()
		WalkNet._settle(self, seconds)

static func _rig(run_seed: String) -> Rig:
	var rig := Rig.new(run_seed, Transport.LinkConfig.make(0.04), false, ["ann", "bob"] as Array[String])
	rig.host.set_tuning({&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0}, rig.host.tune_rev + 1)
	WalkNet._settle(rig, 1.0)
	for id: String in ["ann", "bob"]:
		HideRace._put(rig, id, rig.ward().lift_door() + Vector3(0.0, 0.0, 1.4))
	for i in 900:
		rig.frame()
		if rig.ward().phase == &"away":
			break
	return rig

## Ann at `feet`, both screens up to date, nothing counted yet.
static func _stand(rig: Rig, feet: Vector3) -> void:
	rig.screens[0].f = 0.0
	HideRace._put(rig, "ann", feet)
	WalkNet._settle(rig, 1.2)
	rig.refused.clear()
	rig.lowest.clear()

## Ann walks off from where she stands: whether the host has her go, and her screen with her.
static func _walks(rig: Rig) -> bool:
	var ann := rig.screens[0]
	var here := rig.host_body("ann")
	for k in 16:
		var way := Vector2.from_angle(TAU * k / 16.0)
		var to := rig.ward().walk(here, way * 0.3, true)
		if Vector2(to.x - here.x, to.z - here.z).length() > 0.28:
			ann.yaw = atan2(-way.x, -way.y)
			ann.f = 1.0
			WalkNet._settle(rig, 0.3)
			ann.f = 0.0
			WalkNet._settle(rig, 0.3)
			var there := rig.host_body("ann")
			return there.distance_to(here) > 0.25 and there.distance_to(WalkNet.Rig.feet(ann)) < 0.05
	return false

static func _drawn(rig: Rig, of: String) -> Dictionary:
	for o: Dictionary in rig.snaps["bob"].others:
		if str(o.id) == of:
			return o
	return {}

## In by F, seen by the other screen, out by F, on the way again.
static func _in_and_out(t: T, rig: Rig, house: int, hide: int, what: String) -> void:
	var from := rig.host_body("ann")
	t.eq([rig.note("ann"), int(rig.snaps["ann"].nearHide)], [HideView.HIDE_PROMPT, house * 64 + hide], "%s: offered" % what)
	rig.press("ann", 1.0)
	t.eq(rig.ward().hidden.keys(), ["ann"], "%s: F, and she is in it" % what)
	t.check(rig.note("ann") == GET_OUT and _drawn(rig, "ann").has("wardHide"), "%s: both screens have her in it" % what)
	_out(t, rig, from, what)

static func _out(t: T, rig: Rig, from: Vector3, what: String) -> void:
	t.check(int(rig.refused.get("ann", 0)) == 0, "%s: the host can take every input from in there (%d not, the lowest eyes %.2f)" % [what, rig.refused.get("ann", 0), rig.lowest.get("ann", 0.0)])
	rig.press("ann")
	t.check(rig.ward().hidden.is_empty() and rig.note("ann") != GET_OUT and not _drawn(rig, "ann").has("wardHide"), "%s: F gets her out: %s" % [what, rig.ward().hidden])
	t.check(rig.host_body("ann").distance_to(from) < 0.03, "%s: where she went in" % what)
	t.check(_walks(rig), "%s: and she walks on" % what)

## A place from where the old rule would have taken a hide of `kind` (&"": any) through a wall: with its eyes under the feet,
## or from outside. [house, hide, feet], or [].
static func _old_place(w: Ward, kind: StringName, outside: bool) -> Array:
	for house in w.houses.size():
		var h := w.houses[house]
		var solid := _solid(h)
		for hide in h.hides.size():
			var row: Dictionary = h.hides[hide]
			if kind != &"" and StringName(row.kind) != kind:
				continue
			var spot := w.hide_feet_at(house, hide)
			for feet in _about(w, house, hide, 0.1):
				var l := h.to_local(feet)
				var up := l.y - (row.box as AABB).position.y
				var fits: bool = _room(h, l) == &"" and absf(up) < 0.3 if outside else float(row.eye) - up < -0.02
				if fits and _nearest(w, feet) == [house, hide] and Vector2(feet.x - spot.x, feet.z - spot.z).length() < 1.2 and not _open(solid, row.box, l):
					return [house, hide, feet]
	return []

func test_two_screens_at_walls_and_doorways(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig("wr5-0")
		var w := rig.ward()
		HideRace._put(rig, "bob", w.lift_door() + Vector3(0.0, 0.0, 1.4))
		for c: Array in [["the hall stair over the kitchen table", _old_place(w, &"table", false)], ["the walkway outside a house", _old_place(w, &"", true)]]:
			var what: String = c[0]
			if not t.check(not (c[1] as Array).is_empty(), "%s: such a place is there" % what):
				continue
			var at: Array = c[1]
			var feet: Vector3 = at[2]
			_stand(rig, feet)
			t.check(rig.host_body("ann").distance_to(feet) < 0.02, "%s: she stands there" % what)
			t.check(rig.note("ann") == "" and int(rig.snaps["ann"].nearHide) < 0, "%s: no line: %s" % [what, rig.note("ann")])
			var logged := rig.host.event_log.size()
			rig.press("ann", 1.0)
			t.check(w.hidden.is_empty(), "%s: F, and she is in none" % what)
			# (A press that comes over the wire all the same.)
			rig.host._players["ann"].hide_pending = true
			WalkNet._settle(rig, 0.3)
			t.check(w.hidden.is_empty(), "%s: nor when it is asked of the host" % what)
			t.check(not rig.host.event_log.slice(logged).any(func(le: Variant) -> bool: return str(le.e["type"]).begins_with("ward_hide")), "%s: nobody hears of it" % what)
			# (Were she in one now, that is where she would be stuck: F, and on.)
			if not w.hidden.is_empty():
				rig.press("ann")
			t.check(int(rig.refused.get("ann", 0)) == 0 and w.hidden.is_empty() and _walks(rig), "%s: she walks on; inputs the host cannot take %d, in %s" % [what, rig.refused.get("ann", 0), w.hidden])
			w.hidden.clear()
		var door := _by_doorway(w)
		if t.check(not door.is_empty(), "a hide through a doorway"):
			_stand(rig, door[2])
			_in_and_out(t, rig, door[0], door[1], "through a doorway")
		rig.close())

## In a hide with the feet at every height the rules allow over and under its floor, on a real stair beside a piece in the open.
func test_from_a_stair_the_way_out_works(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig("wr5-0")
		var w := rig.ward()
		HideRace._put(rig, "bob", w.lift_door() + Vector3(0.0, 0.0, 1.4))
		var n := 0
		var tried := 0
		var heights: Array[float] = []
		for house in w.houses.size():
			var h := w.houses[house]
			if h.stairs.is_empty() or n >= (2 if t.quick else 6):
				continue
			var stair: House.Stair = h.stairs[0]
			for up: float in [0.3, 0.55]:
				# On the treads, `up` over the floor; a table with its near side 0.5 m to one side or the other, where no wall is between.
				var on := stair.from.lerp(stair.to, up / House.HEIGHT)
				var side := Vector3(0.0, 0.0, 1.0) if absf(stair.to.x - stair.from.x) > 0.1 else Vector3(1.0, 0.0, 0.0)
				for way: float in [1.0, -1.0]:
					var middle := on + side * way * 1.0
					var row := _piece(AABB(Vector3(middle.x - 0.5, 0.0, middle.z - 0.5), Vector3(1.0, 0.75, 1.0)), h)
					for m: Ward in [w, rig.screens[0].floor.model, rig.screens[1].floor.model]:
						m.houses[house].hides.append(row)
					var k := h.hides.size() - 1
					var feet := h.to_world(on)
					var y := w.footing.walking_height(Vector2(feet.x, feet.z), feet.y, false)
					feet.y = y
					tried += 1
					if is_finite(y) and w.walk_clear(feet, feet) and HidesView.near(w, feet, null) == [house, k]:
						n += 1
						heights.append(snappedf(h.to_local(feet).y, 0.01))
						_stand(rig, feet)
						_in_and_out(t, rig, house, k, "house %d, %.2f m up its stair" % [house, h.to_local(feet).y])
						w.hidden.clear()
						HideRace._put(rig, "ann", w.lift_door() + Vector3(0.0, 0.0, 1.4))
						WalkNet._settle(rig, 0.3)
					for m: Ward in [w, rig.screens[0].floor.model, rig.screens[1].floor.model]:
						m.houses[house].hides.pop_back()
						m.houses[house]._walls_by_hide.erase(k)
		t.check(n >= 2 and heights.max() > 0.4, "hides beside a stair: %d of %d, feet at %s" % [n, tried, heights])
		t.note("beside a stair: %d, feet %s m over the hide's floor, the lowest eyes sent %.2f" % [n, heights, rig.lowest.get("ann", 99.0)])
		# However they came to be in it: the old way in, through the wall.
		var c := _old_place(w, &"table", false)
		_stand(rig, c[2])
		w.hidden["ann"] = {"house": c[0], "hide": c[1], "heard": false}
		WalkNet._settle(rig, 1.0)
		t.eq(rig.note("ann"), GET_OUT, "in it with the eyes under the feet")
		_out(t, rig, rig.host_body("ann"), "eyes under the feet")
		rig.close())

## In a hide with the call button in reach and the lift away. (F there is the call, so a player on foot does not get in: she is put in.)
func test_near_the_call_button(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := _rig("wr5-0")
		var w := rig.ward()
		var c := []
		for hide in w.houses[w.station_house].hides.size():
			for feet in _about(w, w.station_house, hide, 0.2):
				if c.is_empty() and feet.distance_to(w.station) < 2.0 and HidesView.near(w, feet, null) == [w.station_house, hide]:
					c = [w.station_house, hide, feet]
		if t.check(not c.is_empty(), "a hide by the button"):
			_stand(rig, c[2])
			t.check(w.phase == &"away" and bool(rig.snaps["ann"].me.canCall), "the lift is away and the button in reach")
			w.hidden["ann"] = {"house": c[0], "hide": c[1], "heard": false}
			WalkNet._settle(rig, 0.4)
			t.eq(rig.note("ann"), GET_OUT, "she is in the hide")
			var logged := rig.host.event_log.size()
			_out(t, rig, rig.host_body("ann"), "near the button")
			t.check(not rig.host.event_log.slice(logged).any(func(le: Variant) -> bool: return str(le.e["type"]) in ["callRefused", "called"]), "and the lift was not asked for")
			_stand(rig, c[2])
			t.check(bool(rig.snaps["ann"].me.canCall), "out of it the button is in reach as ever")
		rig.close())

## The whole game (client/main.gd): in a hide with an item in reach and every hand full.
func test_an_item_no_hand_is_free_for(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	var game := WardButton._on_the_ward(t)
	if game != null:
		var lr := game.link.rc as LocalRoom
		var w: Ward = lr.host._ward_review
		var c := []
		for house in w.houses.size():
			for hide in w.houses[house].hides.size():
				if c.is_empty():
					for feet in _about(w, house, hide, 0.2):
						if c.is_empty() and HidesView.near(w, feet, null) == [house, hide] and w._inner_door_near(feet)[0] < 0 and feet.distance_to(w.station) > 3.0:
							c = [house, hide, feet]
		var feet: Vector3 = c[2]
		game._ward_test_command(PackedStringArray(["wardat", str(feet.x), str(feet.y), str(feet.z)]))
		WardButton._frames(game, 0.4)
		WardButton._look(game, w.houses[c[0]].to_world((w.houses[c[0]].hides[c[1]].box as AABB).get_center()))
		WardButton._frames(game, 0.2)
		_tap(game)
		t.check(w.hidden.size() == 1 and game.hud.seek_note == GET_OUT, "F: in the hide (%s)" % game.hud.seek_note)
		_hands_full(lr)
		WardButton._frames(game, 0.4)
		t.check(game.inv_view.f_op == "take", "an item lies in reach")
		t.eq([game.hud.prompt, game.hud.seek_note], ["", GET_OUT], "the line is the way out")
		_tap(game)
		t.check(w.hidden.is_empty(), "F: out")
		t.check(not game.link.client().events.any(func(e: Dictionary) -> bool: return str(e.get("type", "")) == "invRefused"), "and the item was not asked for")
		# And the same with a paper in reach that F would open to read again.
		lr.host.state.pickups.clear()
		w.hidden[lr.host.state.players[0].id] = {"house": c[0], "hide": c[1], "heard": false}
		WardButton._frames(game, 0.4)
		t.eq(game.hud.seek_note, GET_OUT, "in the hide again")
		game.search_view.read_id = game.REMISSION_NOTE_ID
		_tap(game)
		t.check(w.hidden.is_empty() and not game.note_reader.is_open(), "F: out, and nothing to read (%s)" % w.hidden)
		WardButton._frames(game, 0.2)
		game.free()
	Input.action_release("use")
	Session.deck = deck

## The same on the floors whose hides are the floor plan's own.
func test_nor_on_the_other_floors(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	for depth: int in ([1] if t.quick else [1, 3, 4, 5]):
		var game := WardButton.GameScene.instantiate() as WardButton.Game
		game.automated = true
		(Engine.get_main_loop() as SceneTree).root.add_child(game)
		game.start.playtest_available = true
		game.start.show_screen("playtest")
		game._select_playtest(str(depth))
		var lr := (game.link.rc if game.link != null else null) as LocalRoom
		if t.check(lr != null, "floor %d was picked (%s)" % [depth, game.start.error]):
			for k in 40:
				WardButton._frames(game, 0.25)
				if str(lr.host.state.phase) in ["unloading", "away"]:
					break
			var h := game.link.hides[game.link.hides.size() / 2]
			var id: String = lr.host.state.players[0].id
			var what := "%s, a %s" % [lr.host.state.plan.place, h.kind]
			# (Whoever lives here sleeps through it.)
			var asleep := lr.host.state.orderly.copy()
			asleep.mode = &"dormant"
			asleep.dormant_left = 1000.0
			lr.host.replace_orderly(asleep)
			lr.host.place_player(id, Seek.hide_front_body(lr.host.state.plan, h))
			WardButton._frames(game, 0.4)
			lr.host._players[id].hide_pending = true   # (a desk has no key to get in by)
			for k in 20:
				WardButton._frames(game, 0.1)
				if game._in_hide():
					break
			_hands_full(lr)
			WardButton._frames(game, 0.4)
			t.check(game._in_hide() and game.inv_view.f_op == "take", "%s: in it, an item in reach" % what)
			t.check(game.hud.prompt != game.inv_view.prompt and game.hud.seek_note.contains("OUT"), "%s: the line is the way out (%s, %s)" % [what, game.hud.prompt, game.hud.seek_note])
			_tap(game)
			WardButton._frames(game, 0.6)
			t.eq(str((game.snap.mySeek as Dictionary).phase), "out", "%s: F: out" % what)
		Input.action_release("use")
		game.free()
	Session.deck = deck

## The first player with all four hands full, and one more thing at their feet.
static func _hands_full(lr: LocalRoom) -> void:
	var s: Run.RunState = lr.host.state.copy()
	var bag := Inventory.Bag.new()
	for item: String in ["marker", "glow", "flash", "speed"]:
		bag.slots.append([item, 1])
	s.bags = {s.players[0].id: bag}
	s.pickups = [Inventory.Pickup.make(901, "toy", 1, s.players[0].body)]
	s.pickups_plan = s.plan
	lr.host.state = s

static func _tap(game: WardButton.Game) -> void:
	WardButton._f(game, true)
	WardButton._frames(game, 0.1)
	WardButton._f(game, false)
	WardButton._frames(game, 0.4)
