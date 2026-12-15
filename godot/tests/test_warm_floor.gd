# SM2: playing alone, a floor's searchable pieces are worked out before the doors open (net/local_room.gd warm_floor,
# warm), so the tick the doors open on the Annex (and the Clinic) no longer stalls for about a tenth of a second.
# What the rules then decide must be exactly what they decided without it:
#  - the pieces and the fill made from the kept pieces equal those made from nothing, over many seeds;
#  - a whole solo arrival, with and without the warm-up, sends the client the very same messages;
#  - the pieces are already kept before the doors open.
# And on this screen (client/play_link.gd warm_solids): the floor's solid furniture for the player's own walk is worked
# out on the floor's first frame, not on the first step out of the car, and equals a fresh working-out.
extends RefCounted

const T = preload("res://tests/t.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Places = preload("res://sim/places.gd")
const Session = preload("res://net/session.gd")
const Findables = preload("res://sim/findables.gd")
const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const PlayLink = preload("res://client/play_link.gd")
const Protocol = preload("res://net/protocol.gd")
const Move = preload("res://sim/move.gd")

## A value with every script object spelled out field by field (a floor plan only by its seed and depth), so two
## results made apart compare equal when they hold the same things.
static func _flat(v: Variant, depth := 0) -> Variant:
	if depth > 10:
		return "<deep>"
	if v is Object:
		if v == null:
			return null
		if v is Floor.FloorPlan:
			return "plan %s/%d" % [(v as Floor.FloorPlan).seed, (v as Floor.FloorPlan).depth]
		var d := {}
		for prop: Dictionary in (v as Object).get_property_list():
			if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				d[prop["name"]] = _flat((v as Object).get(prop["name"]), depth + 1)
		return d
	if v is Array:
		var a := []
		for x: Variant in v:
			a.append(_flat(x, depth + 1))
		return a
	if v is Dictionary:
		var o := {}
		for k: Variant in v:
			o[k] = _flat(v[k], depth + 1)
		return o
	return v

static func _seeds(t: T) -> Array[String]:
	var n := 3 if t.quick else 12
	var out: Array[String] = []
	for i in n:
		out.append("sm2-warm-%d" % i)
	return out

static func _clear_kept() -> void:
	Findables._spots.clear()
	Findables._spot_order.clear()

## The floor's findables as the rules make them on the tick the doors open (Run._step_findables's arguments).
static func _start(s: Run.RunState) -> Findables.FindFloor:
	return Findables.start_floor(s.plan, s.plan.seed, s.depth, 300, Findables.trait_for(s.plan.place, s.lonely), 1, [], s.garden_search, 0.0)

func test_kept_pieces_equal_fresh(t: T) -> void:
	var checked := 0
	for sd in _seeds(t):
		for depth: int in [1, 2, 3]:
			_clear_kept()
			var warm := Run._create_run(sd, ["me"], Places.FULL, depth)
			warm.findables = true
			if not Run.finds_here(warm):
				continue
			LocalRoom.warm(warm)
			var kept: Variant = Findables._spots.get(warm.plan)
			if not t.check(kept != null, "%s/%d: the warm-up kept the pieces" % [sd, depth]):
				continue
			var a := _start(warm)
			t.check(is_same(a.pieces, kept[1]), "%s/%d: the fill used the kept pieces" % [sd, depth])
			_clear_kept()
			var cold := Run._create_run(sd, ["me"], Places.FULL, depth)
			cold.findables = true
			var b := _start(cold)
			t.check(not is_same(a.pieces, b.pieces), "%s/%d: the fresh pieces were worked out again" % [sd, depth])
			t.eq(_flat(a.pieces), _flat(b.pieces), "%s/%d: kept pieces equal fresh ones" % [sd, depth])
			t.eq(_flat(a.fill), _flat(b.fill), "%s/%d: the fill from kept pieces equals the fresh fill" % [sd, depth])
			checked += 1
	t.check(checked >= 2 * _seeds(t).size(), "the Clinic and the Annex floors were checked (%d)" % checked)

## A solo arrival on `depth`: every message the host sends the client over 1.5 s (through the doors opening) and
## the findables the rules made. `warm` false: the warm-up is skipped (the plan is marked as done before each poll).
static func _arrival(sd: String, depth: int, warm: bool) -> Dictionary:
	_clear_kept()
	var deck := Session.deck
	Session.deck = Places.FULL
	var room := LocalRoom.new()
	room.open_local(sd, "Tester", true)
	room.start_playtest(depth)
	var sent: Array[String] = []
	var pass_on: Callable = room._host_pipe._out
	room._host_pipe._out = func(to: String, data: String) -> void:
		sent.append(data)
		pass_on.call(to, data)
	var kept_before_doors := false
	var opened := false
	for i in 90:
		if not warm:
			room._warmed_plan = room.host.state.plan
		var before := room.host.state.phase
		room.poll((i + 1) / 60.0)
		var s := room.host.state
		if i == 0:
			var kept: Variant = Findables._spots.get(s.plan)
			kept_before_doors = kept != null and kept[0] == "%s/%d/%d" % [s.plan.seed, s.depth, int(s.garden_search)]
		if before == &"arriving" and s.phase != &"arriving":
			opened = true
	var find: Variant = room.host.state.find
	var out := {"sent": sent, "find": _flat(find), "has_find": find != null, "opened": opened, "kept": kept_before_doors}
	room.leave()
	Session.deck = deck
	return out

func test_solo_arrival_sends_the_same(t: T) -> void:
	var seeds := ["perf1"] if t.quick else ["perf1", "sm2-arrive"]
	for sd: String in seeds:
		for depth: int in [2, 3]:
			var a := _arrival(sd, depth, true)
			var b := _arrival(sd, depth, false)
			t.check(a["opened"] and b["opened"], "%s/%d: the doors opened in both" % [sd, depth])
			t.check(a["has_find"] and b["has_find"], "%s/%d: the rules made the floor's findables in both" % [sd, depth])
			t.check(a["kept"], "%s/%d: the pieces were kept after the first poll, before the doors opened" % [sd, depth])
			t.check(not b["kept"], "%s/%d: without the warm-up they were not" % [sd, depth])
			t.check((a["sent"] as Array).size() > 20, "%s/%d: the host sent its snapshots (%d)" % [sd, depth, (a["sent"] as Array).size()])
			t.eq(a["sent"], b["sent"], "%s/%d: every message to the client is the same with the warm-up" % [sd, depth])
			t.eq(a["find"], b["find"], "%s/%d: the floor's findables are the same with the warm-up" % [sd, depth])

func test_screen_walk_solids_kept_before_the_doors(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	for depth: int in [2, 3]:
		Furniture._solids.clear()
		Furniture._restored_solids.clear()
		Furniture._solid_order.clear()
		var lr := LocalRoom.new()
		lr.open_local("sm2-walk", "T", true)
		lr.start_playtest(depth)
		var link := PlayLink.new(lr, true)
		var clock := 0.0
		var checked := false
		for i in 240:
			clock += 1.0 / 60.0
			var s := link.step(clock, {"dt": 1.0 / 60.0, "f": 0.0, "r": 0.0, "sprint": false, "creep": false, "yaw": 0.0, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0})
			if link.plan == null or not s.has("me") or link.client() == null or link.client().latest == null:
				continue
			var code: Variant = link.client().latest.get("solid")
			if not t.check(code != null, "%d: the floor's furniture is solid" % depth):
				break
			var layout: bool = code == Protocol.SOLID_RESTORED
			var cache: Dictionary = Furniture._restored_solids if layout else Furniture._solids
			t.check(cache.has(link.plan), "%d: the walk's solids are kept on the floor's first frame (phase %s)" % [depth, s.get("phase")])
			t.check(str(s.get("phase")) == "arriving", "%d: that is before the doors open" % depth)
			if cache.has(link.plan):
				var kept: Move.Solids = cache[link.plan]
				var c := link.client()
				var fresh_plan := Places.generate(str(c.seed), c.local_depth, c.placed_deck(), c.garden_dense)
				var fresh := Furniture.solids_from(fresh_plan, Furniture.pieces_for(fresh_plan, "", -1, layout))
				t.check(not is_same(kept, fresh), "%d: worked out again from nothing" % depth)
				t.eq(_flat(kept.boxes), _flat(fresh.boxes), "%d: the kept solids equal fresh ones" % depth)
			checked = true
			break
		t.check(checked, "%d: the screen reached the floor" % depth)
		lr.leave()
	Session.deck = deck
