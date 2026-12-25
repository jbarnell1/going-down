# LOAD2: the crawling Rigger's graph (sim/ward/rigger_graph.gd) built in small steps, as the host builds it a few
# milliseconds a tick from the start of a run (net/host.gd _prebuild_roam). The owner, 2 Dec: "there is an intial
# lag/framedrop when a level loads": the build's pieces were whole houses, whole reach searches and every lair edge at
# once (up to 1.3 s in one call). Only WHEN the work is done changed, never what it makes. Proved:
#   1. The same graph: built one step a call (the most stops and restarts there can be) it equals the graph built in one
#      go, every pose, turn, kind, owner, clearance, edge (in order), line, lair pose and reach pose, for several seeds,
#      on today's fixed layout, the seeded layout, and the seeded layout with the homes, their stairs and the lift kept
#      clear (as a game room has them).
#   2. Small steps on any machine: the costly operations (the solids near a point found for a pose or a reach turn, an
#      edge tried, a pose of the lair search) are counted where they are done, and no call of one step does more than
#      two, whatever stage it is in; a call with the host's budget stops at the first step past it.
#   3. Ready in time on any machine (FIX41): the host asks each call for at least a fixed amount of the build's work,
#      counted the same everywhere, so the calls the build can take are bounded, and that many host updates come long
#      before the earliest moment the crew could reach the Ward on the lift.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Layout = preload("res://sim/ward/layout.gd")
const G = preload("res://sim/ward/rigger_graph.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Run = preload("res://sim/run.gd")

## The layouts: today's fixed one, the seeded one (WG1), and the seeded one with the homes (WH1), their stairs (ST1)
## and the lift's house kept from being the lowest (RL1), as a game room starts the Ward.
const LAYOUTS := ["fixed", "generated", "homes_stairs"]

static func options(layout: String) -> Dictionary:
	match layout:
		"generated":
			return Layout.options(null)
		"homes_stairs":
			var o := Layout.options(null, true)
			o["homes"] = 1
			o["stairs"] = 1
			return o
	return {}

static func ward(seed_value: int, layout: String) -> Ward:
	return Ward.new(seed_value, options(layout))

## Everything the graph holds once built, bit for bit (the engine's own binary form of every value), as a SHA-256 and its
## length, so two builds compare whole.
static func fingerprint(g: RefCounted) -> String:
	var reach_parts: Array = []
	for per: Array in g.get("reach"):
		var list: Array = []
		for r: Dictionary in per:
			list.append([int(r.opening.index), int(r.node), r.shoulder, r.wrist])
		reach_parts.append(list)
	var joined := PackedByteArray()
	for i in (g.get("pos") as PackedVector3Array).size():
		joined.append(1 if g.call("joined", i) else 0)
	var all: Array = [g.get("pos"), g.get("rot"), g.get("kind"), g.get("house_of"), g.get("bridge_of"), g.get("corner_of"),
		g.get("clear"), g.get("adj"), g.get("lair"), g.get("lair_nodes"), g.get("lines"), reach_parts, joined, g.get("tries")]
	var bytes := var_to_bytes(all)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return "%s/%d" % [ctx.finish().hex_encode(), bytes.size()]

## A graph built one step a call; returns [graph, the most costly operations any one call did, calls].
static func build_in_steps(w: Ward) -> Array:
	var g := G.new()
	g.begin(w.layout, w.houses, w.lift_door())
	var most := 0
	var calls := 0
	while true:
		var before := g.ops
		var finished := g.advance(1000000, 1)
		calls += 1
		most = maxi(most, g.ops - before)
		if finished:
			break
	return [g, most, calls]

func test_built_in_steps_is_the_graph_built_at_once(t: T) -> void:
	var seeds: Array = [8143, 2] if t.quick else [8143, 1, 2, 3, 4]
	for layout: String in LAYOUTS:
		for seed_value: int in seeds:
			var whole := G.build(ward(seed_value, layout).layout, ward(seed_value, layout).houses, ward(seed_value, layout).lift_door()) as G
			var stepped: Array = build_in_steps(ward(seed_value, layout))
			var a := fingerprint(whole)
			var b := fingerprint(stepped[0])
			t.check(whole.pos.size() > 500 and a == b, "%s seed %d: built in %d steps, the same graph as built at once (%d poses, %s)" % [
				layout, seed_value, int(stepped[2]), whole.pos.size(), a])

func test_no_step_does_more_than_two_costly_operations(t: T) -> void:
	# The game room's Ward: the biggest graph.
	var stepped: Array = build_in_steps(ward(8143, "homes_stairs"))
	var g: G = stepped[0]
	t.check(int(stepped[1]) <= 2, "at most 2 costly operations in any one-step call (the most: %d, over %d calls)" % [int(stepped[1]), int(stepped[2])])
	# And the work was really counted (every pose tried and every edge tried did some).
	t.check(g.ops > g.tries and g.tries > 1000, "the operations were counted: %d, %d edges tried" % [g.ops, g.tries])

func test_a_call_stops_at_the_first_step_past_its_budget(t: T) -> void:
	var w := ward(2, "homes_stairs")
	var g := G.new()
	g.begin(w.layout, w.houses, w.lift_door())
	# A budget already spent: exactly one step a call, whatever the stage.
	var calls := 0
	var worst := 0
	while calls < 20000 and not g.done():
		var before := g.units
		g.advance(0)
		worst = maxi(worst, g.units - before)
		calls += 1
	t.check(worst == 1, "a call with no budget left does one step (the most: %d over %d calls)" % [worst, calls])

func test_ready_long_before_the_crew_can_reach_the_ward(t: T) -> void:
	# FIX41: counted in the build's own work (the same on every machine), not wall time. The host asks each call for its
	# few milliseconds AND at least ROAM_BUILD_MIN_WORK (net/host.gd). On the slowest machine the milliseconds do almost
	# nothing, so only the floor counts: a call with no time at all (budget 0) does exactly that much, and the calls it
	# takes are the most the build can ever take. One call per host update: every frame solo, every server loop (at least
	# 20 a second, one per tick). Counted here at 20 a second (the tick rate; a solo game below 20 frames a second is
	# not playable anyway).
	var earliest_s := float(HostRules.WARD_DEPTH - 1) * (Run.ALL_ABOARD_COUNT + Run.RIDE_TIME)
	for layout: String in ["homes_stairs", "generated"]:
		for seed_value: int in ([8143] if t.quick else [8143, 1, 2]):
			var w := ward(seed_value, layout)
			var g := G.new()
			g.begin(w.layout, w.houses, w.lift_door())
			var calls := 1
			while not g.advance(0, 0, Host.ROAM_BUILD_MIN_WORK):
				calls += 1
			# The earliest the Ward can start on the lift: the run's first floor is reached without a ride, then each floor
			# down to HostRules.WARD_DEPTH takes at least the doors' all-aboard count and the ride (sim/run.gd). On a run begun
			# on the Ward, or moved there by the host, the build goes on while he lies in his lair, and what is left of it is
			# done when he first asks for a way (net/host.gd start_ward_review, sim/ward/rigger_graph.gd whole).
			t.check(calls <= Host.ROAM_BUILD_MAX_CALLS and Host.ROAM_BUILD_MAX_CALLS / 20.0 < earliest_s,
				"%s seed %d: at most %d calls on any machine (work %d, %d a call); at 20 a second done in %.0f s, before the Ward could start (%.0f s)" % [
				layout, seed_value, calls, g.work, Host.ROAM_BUILD_MIN_WORK, calls / 20.0, earliest_s])
