# SPD2: coming to the Hanging Ward no longer keeps every screen waiting, and it is the same Ward. The Rigger's climbing graph
# is worked out in a quarter of the time and for every day ahead, not the first only; the floor a crew rides to is made
# piece by piece while the car moves (sim/ahead.gd); and what a floor is made of comes to exactly what it came to before.
#   1. The graph, the Playroom's hides and squeakers, the Orderlies' starts and where a resident is settled are those the
#      slower code made (digests of what it made, kept here).
#   2. What is kept on a Playroom's plan is that plan's and that seed's.
#   3. A ride with the next floor made ahead, and a Ward begun with the graph half made, send the same bytes as a ride whose
#      floor is made at once on arrival and a Ward whose graph is whole; and the floor really was the one made ahead.
#   4. A guess that turns out wrong is thrown away: a setting changed or a player gone on the ride gives the floor it always gave.
#   5. The next day's graph is ready before the day is over, and is begun again when a setting lays the Ward out otherwise.
#   6. The Ward's wind made beside the game on the ride down is, sample for sample, the wind made at once.
extends RefCounted

const T = preload("res://tests/t.gd")
const Texts = preload("res://tests/host_texts.gd")
const Steps = preload("res://tests/test_rigger_graph_steps.gd")
const G = preload("res://sim/ward/rigger_graph.gd")
const Roam = preload("res://sim/ward/roam.gd")
const Floor = preload("res://sim/floor.gd")
const Playroom = preload("res://sim/playroom.gd")
const Clinic = preload("res://sim/clinic.gd")
const Furniture = preload("res://sim/furniture.gd")
const StationPlan = preload("res://sim/station.gd")
const OrderlyFix = preload("res://sim/orderly_fix.gd")
const Move = preload("res://sim/move.gd")
const Rng = preload("res://sim/rng.gd")
const Run = preload("res://sim/run.gd")
const Dangers = preload("res://sim/dangers.gd")
const Api = preload("res://sim/dangers/api.gd")
const Session = preload("res://net/session.gd")
const Settings = preload("res://sim/settings.gd")
const Places = preload("res://sim/places.gd")
const GustsView = preload("res://client/dangers/gusts_view.gd")

# --- 1. the same as before ------------------------------------------------------------------------------------

## Made by the code before SPD2 (`made`, twice each). Never made again from newer code.
const BEFORE := {
	"graph": ["8c99b5a6397daab386a3", "2a2f183f98580f65bca3"],
	"playroom": ["64f425ac337579a98f66", "0073828898b1f0e23d17"],
	"starts": ["cf5e1ad71a205619a1bb", "edf611b36e8976232cdb"],
	"starts_near": ["e808f588008f8ff7c725", "d83a46e26b8008cdf080"],
	"settle": ["a4e1b147ea964647d245", "c952ecd1e520781395af"],
}

# <made>
static func made(what: String, block: int) -> String:
	var text := ""
	match what:
		"graph":
			var w := Steps.ward(("before-%d" % block).hash(), "homes_stairs")
			text = Steps.fingerprint(G.build(w.layout, w.houses, w.lift_door()) as G)
		"playroom":
			for i in 6:
				var plan := Playroom.generate_playroom("before-%d-%d" % [block, i], 3 + i)
				text += Playroom.hash_plain(Playroom.hides_plain(Playroom.hides(plan))) + str(Playroom.squeakers(plan))
				text += Playroom.hash_plain(Playroom.hides_plain(Playroom.hides(plan, "other"))) + str(Playroom.squeakers(plan, "other")) + "\n"
		"starts":
			for i in 8:
				var plan := Clinic.generate_clinic("before-%d-%d" % [block, i], 1 + i % 5)
				var r := Run.car_geometry(plan).rect
				for many: int in [1, 2]:
					for dirty: float in [60.0, 85.0]:
						for c: Floor.Pos in OrderlyFix.starts(plan, plan.seed, plan.depth, PackedFloat64Array([r.x0, r.z0, r.x1, r.z1]), 0, many, dirty):
							text += "%d,%d,%d " % [c.level, c.x, c.y]
				text += "\n"
		"starts_near":
			# From near the lift, where some cells are in view of its doors and are passed over.
			var plan := Clinic.generate_clinic("before-%d-2" % block, 3)
			var r := Run.car_geometry(plan).rect
			for i in 150:
				for c: Floor.Pos in OrderlyFix.starts(plan, "near-%d" % i, plan.depth, PackedFloat64Array([r.x0, r.z0, r.x1, r.z1]), 0, 2, 1.0):
					text += "%d,%d,%d " % [c.level, c.x, c.y]
		"settle":
			var rng := Rng.make_rng("settle-%d" % block)
			for plan: Floor.FloorPlan in [Clinic.generate_clinic("before-%d" % block, 2), StationPlan.generate_station("before-%d" % block, 7)]:
				var solids := StationPlan.with_engine(plan, Furniture.solids_of(plan, true))
				var from: Array[Vector3] = []
				var resident := Move.body_at_cell(plan, plan.entity_start)
				from.append(Vector3(resident.x, resident.z, resident.level))
				for level in 2:
					var b: PackedFloat64Array = solids.boxes[level]
					for _k in (12 if not b.is_empty() else 0):
						var j := rng.int_in(0, b.size() / 4 - 1) * 4
						from.append(Vector3(lerpf(b[j], b[j + 2], rng.next()), lerpf(b[j + 1], b[j + 3], rng.next()), level))
				for f: Vector3 in from:
					var got := Move.settle(plan, solids, Move.Body.make(f.x, f.y, int(f.z), 0.0), 0.35)
					text += "%s %s %d\n" % [var_to_str(got.x), var_to_str(got.z), got.level]
	return text.sha256_text().substr(0, 20)
# </made>

func test_it_all_comes_to_what_it_came_to(t: T) -> void:
	for what: String in BEFORE:
		for block in (1 if t.quick else 2):
			t.eq(made(what, block), BEFORE[what][block], "%s, block %d: what the slower code made" % [what, block])

# --- 2. what is kept on a Playroom's plan -------------------------------------------------------------------------

func test_a_playroom_keeps_its_own_lists(t: T) -> void:
	var plan := Playroom.generate_playroom("kept-1", 3)
	var hides := Playroom.hides(plan)
	var tiles := Playroom.squeakers(plan)
	var was := Playroom.hash_plain(Playroom.hides_plain(hides))
	t.check(not hides.is_empty() and is_same(Playroom.hides(plan)[0], hides[0]), "asked again, the same hides")
	hides.clear()
	t.eq(Playroom.hash_plain(Playroom.hides_plain(Playroom.hides(plan))), was, "a caller's list is the caller's")
	var tiles_were := str(tiles)
	tiles.clear()
	t.eq(str(Playroom.squeakers(plan)), tiles_were, "and so are its squeakers")
	t.check(Playroom.hash_plain(Playroom.hides_plain(Playroom.hides(plan, "kept-2"))) != was, "another seed on the same plan has its own hides")
	t.eq(Playroom.hash_plain(Playroom.hides_plain(Playroom.hides(plan))), was, "and the first seed's stand")
	var copy := plan.copy()
	t.check(copy._hides.is_empty() and copy._squeakers.is_empty() and copy._lattice == null, "a copy has nothing kept")

# --- 3 and 4. a floor made ahead --------------------------------------------------------------------------------

## One room's ride down to `depth` and `after` steps on it. `ahead` false: nothing is made on the ride and a Ward's graph is
## whole when it begins. `on_ride`: called with the crew halfway down.
class Ride:
	extends RefCounted
	var bytes := ""
	var steps := 0
	var plan_made: Variant = null
	var plan_got: Variant = null
	var ward_made: Variant = null
	var ward_got: Variant = null
	var place := &""
	var ward_whole := true

	func _init(seed: String, crew: int, depth: int, ahead: bool, after: int, on_ride := Callable()) -> void:
		var deck := Session.deck   # (the crew plays the whole deck; the tests after this one have their own back)
		var g := Texts.Crew.new(seed, crew, depth - 1)
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		for k in 40:
			_step(g, ahead, ctx)
		var s := g.host().state.copy()
		s.phase = &"riding"
		s.going_up = false
		s.timer = 2.0
		g.host().state = s
		var stood := 0
		for k in 200:
			if k == 20 and on_ride.is_valid():
				on_ride.call(g)
			_step(g, ahead, ctx)
			if g.host() == null:
				break
			if g.host().state.phase == &"riding":
				var a: Variant = g.host()._ahead
				if a != null:
					plan_made = a.s.plan
					ward_made = a.ward if a.ward != null else ward_made
			else:
				if stood == 0:
					plan_got = g.host().state.plan
					place = g.host().state.plan.place
					ward_got = g.host()._ward_review
					if ward_got != null and ward_got.roam != null:
						ward_whole = ward_got.roam.g.done()
				stood += 1
				# A noise in the Ward: he comes, by the graph.
				if ward_got != null and stood == 30:
					g.host().test_ward_noise(ward_got.houses[1].to_world(Vector3.ZERO))
			if stood >= after:
				break
		bytes = ctx.finish().hex_encode().substr(0, 20)
		g.close()
		Session.deck = deck

	func _step(g: Texts.Crew, ahead: bool, ctx: HashingContext) -> void:
		if not ahead:
			g.host()._ahead_tick = g.host().tick + 1
			if g.host()._roam_ward != null and steps == 0:
				g.host()._advance_roam_build(true)
		g.step()
		steps += 1
		if g.host() == null:
			return
		var ids: Array = g.door.snaps.keys()
		ids.sort()
		for id: String in ids:
			ctx.update((id + str(g.door.snaps[id])).to_utf8_buffer())

func test_a_floor_made_on_the_ride_is_the_floor(t: T) -> void:
	var rides: Array = [["ride-0", 1, 6], ["ride-1", 4, 6], ["ride-2", 1, 7]] if t.quick else \
		[["ride-0", 1, 6], ["ride-1", 4, 6], ["ride-2", 1, 7], ["ride-3", 8, 6], ["ride-4", 1, 13], ["ride-5", 4, 13], ["ride-6", 4, 3], ["ride-7", 1, 5], ["ride-8", 4, 4], ["ride-9", 8, 7]]
	for r: Array in rides:
		var slow := Ride.new(r[0], r[1], r[2], false, 60)
		Roam._graphs.clear()
		var fast := Ride.new(r[0], r[1], r[2], true, 60)
		var what := "%s, crew of %d to floor %d (%s)" % [r[0], r[1], r[2], fast.place]
		t.check(slow.plan_made == null and fast.plan_made != null and is_same(fast.plan_made, fast.plan_got), "%s: the floor they came to is the one made on the ride" % what)
		if int(r[2]) in [6, 13]:
			t.check(fast.ward_got != null and is_same(fast.ward_made, fast.ward_got), "%s: and so is the Ward" % what)
			t.check(slow.ward_whole and not fast.ward_whole, "%s: its graph was still being made" % what)
		t.check(slow.steps == fast.steps and slow.bytes == fast.bytes, "%s: every byte sent is the same as with the floor made at once (%s, %s)" % [what, slow.bytes, fast.bytes])

func test_a_wrong_guess_is_thrown_away(t: T) -> void:
	# On a Playroom beneath, the toys follow the crew's size and the live settings, both changed halfway down.
	var gone := func(g: Texts.Crew) -> void: g.leave(g.players[-1])
	var fewer := func(g: Texts.Crew) -> void:
		var s := g.host().state.copy()
		g.host().state = Run.with_tuning(s, {"danger.waking_toys.count": 3.0, "ward.spread": 1.3})
	var moved := func(g: Texts.Crew) -> void:
		var s := g.host().state.copy()
		s.depth += 1
		g.host().state = s
	for r: Array in [["guess-0", 4, 6, gone, "a player leaves"], ["guess-0", 1, 6, fewer, "a setting changes"], ["guess-2", 1, 4, moved, "the car stops elsewhere"]]:
		var slow := Ride.new(r[0], r[1], r[2], false, 40, r[3])
		var fast := Ride.new(r[0], r[1], r[2], true, 40, r[3])
		t.check(slow.steps == fast.steps and slow.bytes == fast.bytes, "%s on the ride: the floor it always was (%s, %s)" % [r[4], slow.bytes, fast.bytes])

func test_a_guess_is_compared_in_everything(t: T) -> void:
	# What a danger placed ahead stands only if it was given the very same: every field of Api.Place, a new one too.
	var a := Api.Place.new()
	a.plan = Playroom.generate_playroom("asked", 3)
	a.ward = RefCounted.new()
	a.tuning = Settings.Values.new()
	a.car = RefCounted.new()
	a.taken = [{"id": 1, "since": 2.0, "kind": &"snare", "x": 3.0}] as Array[Dictionary]
	var given: Array[String] = []
	for f: Dictionary in (Api.Place as GDScript).get_script_property_list():
		if (int(f.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 and str(f.name) != "rng" and not str(f.name).begins_with("_"):
			given.append(str(f.name))
	t.check(given.size() >= 14, "(what a danger is given: %s)" % str(given))
	var again := func() -> Api.Place:
		var b := Api.Place.new()
		for f in given:
			var v: Variant = a.get(f)
			b.set(f, v.duplicate() if v is Array else v)
		return b
	t.check(Dangers._same_place(a, again.call()), "given the same again: it stands")
	var renumbered: Api.Place = again.call()
	renumbered.taken = [{"id": 9, "since": 7.0, "kind": &"snare", "x": 3.0}] as Array[Dictionary]
	t.check(Dangers._same_place(a, renumbered), "and when those before it only have other numbers and times")
	for f in given:
		var b: Api.Place = again.call()
		var v: Variant = b.get(f)
		if v is Floor.FloorPlan:
			v = (v as Floor.FloorPlan).copy()
		elif v is Settings.Values:
			v = Settings.Values.new()
		elif v is Object:
			v = RefCounted.new()
		elif v is Array:
			v.append({"x": 1.0})
		elif v is PackedInt32Array:
			v = PackedInt32Array([1])
		elif v is bool:
			v = not v
		elif v is int:
			v = int(v) + 1
		else:
			v = str(v) + "x"
		b.set(f, v)
		t.check(not Dangers._same_place(a, b), "another %s: it is placed again" % f)
	# A floor made ahead goes only to who asks for that very floor, and once.
	var deck := Run.deck_of([])
	var made_ahead := Run.make_ahead("floor-0", 3, deck, false)
	t.eq(Run._floor_for("floor-0", 4, deck).plan.depth, 4, "another depth: that floor")
	t.eq(Run._floor_for("floor-1", 3, deck).plan.seed, "floor-1", "another seed: that floor")
	t.check(not is_same(Run._floor_for("floor-0", 3, deck, true), made_ahead), "the garden searched: another floor")
	t.check(not is_same(Run._floor_for("floor-0", 3, [&"playroom"] as Array[StringName]), made_ahead), "another deck: another floor")
	t.check(is_same(Run._floor_for("floor-0", 3, deck), made_ahead), "the very floor: the one made ahead")
	t.check(not is_same(Run._floor_for("floor-0", 3, deck), made_ahead), "once")

# --- 5. every day's graph -----------------------------------------------------------------------------------------

func test_the_next_days_graph_is_made_ahead(t: T) -> void:
	var deck := Session.deck
	var g := Texts.Crew.new("days-0", 1, 1)
	var h := g.host()
	var s := h.state
	t.check(s.days, "(a run of days)")
	var today := Roam.key_of(h.late_seed(s), h._ward_options())
	var next := Roam.key_of(Run.day_seed(s.base_seed, s.day_index + 1).hash(), h._ward_options())
	h._advance_roam_build(true)
	t.check(Roam.kept(today) != null, "today's Ward is made first")
	h._prebuild_roam()
	h._advance_roam_build(true)
	t.check(Roam.kept(next) != null, "then the next day's")
	# The host moves the houses apart: the graph for them as they stand now.
	h.state = Run.with_tuning(h.state, {"ward.spread": 1.3})
	h._prebuild_roam()
	h._advance_roam_build(true)
	var other := Roam.key_of(h.late_seed(h.state), h._ward_options())
	t.check(other != today and Roam.kept(other) != null, "a setting that lays the Ward out otherwise: its graph")
	g.close()
	Session.deck = deck

# --- 6. the wind ----------------------------------------------------------------------------------------------------

func test_the_wind_made_beside_the_game_is_the_wind(t: T) -> void:
	var sounds := func() -> Array:
		return [GustsView.wind(1.5, 3.0), GustsView.muffled(1.5, 3.0), GustsView.walkway(1.5, 3.0), GustsView.stumble(), GustsView.own_stumble()].map(func(w: AudioStreamWAV) -> PackedByteArray: return w.data)
	var kept := GustsView._cache.duplicate()
	GustsView._cache.clear()
	GustsView.prewarm(1.5, 3.0)
	var at_once: Array = sounds.call()
	GustsView._cache.clear()
	GustsView.prewarm_beside(1.5, 3.0)
	t.check(GustsView._making >= 0, "it is made beside the game")
	# Asked for at once: whoever asks waits for it.
	var beside: Array = sounds.call()
	t.check(GustsView._making < 0 and GustsView.prewarmed(1.5, 3.0), "and is there when it is asked for")
	t.check((at_once[0] as PackedByteArray).size() > 10000 and at_once == beside, "the same samples, all five")
	GustsView.prewarm_beside(1.5, 3.0)
	t.check(GustsView._making < 0, "made once")
	GustsView._cache.clear()
	GustsView._cache.merge(kept)
