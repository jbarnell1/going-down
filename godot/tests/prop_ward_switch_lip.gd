# PLAY2: the winch switches of the Hanging Ward hang over the drop beside a walkway (sim/ward/state.gd _add_switch:
# 0.59 m off the walkway's line), so with open edges a player who walks straight at one steps off into the web
# (tools/play_late.mjs did, build 44: seed 183025961, switch 0 of house 5, the deck ending about 0.23 m short of it).
# Checked here, on the playthrough's own Ward and a few more seeds, with the edges open, for every switch, from every
# deck spot 1.2 m round it:
#   1. a walker CREEPING straight at the switch never falls, and ends within the host's reach of it (WINCH_REACH),
#      so a switch is always worked from the deck by a careful player (the playthrough now creeps the last steps);
#   2. the same line walked (not crept) on toward the switch falls from at least one of those spots: the edge is real,
#      which is why the creep matters (not vacuous).
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Footing = preload("res://sim/ward/footing.gd")

## The options the Ward is built with in the playthrough's run (net/host.gd _prebuild_roam: layout v2, homes, stairs).
const OPTIONS := {"version": 2, "spread": 1.1, "rise": 1.5, "lift_clear": true, "homes": 1, "stairs": 1}
const SEEDS: Array[int] = [183025961, 8143, 1677350247]
const STEP := 0.025   # one drawn frame of a half-pace walk, about

func test_a_switch_is_worked_from_the_deck_by_creeping(t: T) -> void:
	var spots := 0
	var held := 0
	var in_reach := 0
	var walked_off := 0
	var worst := 0.0
	for seed_value in SEEDS:
		var w := Ward.new(seed_value, OPTIONS)
		w.phase = &"away"
		w.open_edges = true
		for s: Dictionary in w.switches:
			var sp: Vector3 = s.position
			for a in 24:
				var ang := TAU * a / 24.0
				var q := Vector2(sp.x, sp.z) + Vector2(cos(ang), sin(ang)) * 1.2
				var y := w.footing.walking_height(q, sp.y, false)
				# Only spots a walker stands on at about the switch's level, with a clear body there.
				if not is_finite(y) or absf(y - sp.y) > Footing.MAX_STEP_UP or not w.walk_clear(Vector3(q.x, y, q.y), Vector3(q.x, y, q.y)):
					continue
				spots += 1
				var start := Vector3(q.x, y, q.y)
				var creep := _straight(w, start, sp, true)
				if not creep.fell:
					held += 1
				var end: Vector3 = creep.at
				if end.distance_to(sp) <= Ward.WINCH_REACH:
					in_reach += 1
				else:
					worst = maxf(worst, end.distance_to(sp))
				if _straight(w, start, sp, false).fell:
					walked_off += 1
	t.note("%d deck spots round %d Wards' switches: creeping held %d, ended in reach %d (worst out of reach %.2f m), walking fell %d" % [spots, SEEDS.size(), held, in_reach, worst, walked_off])
	t.check(spots >= SEEDS.size() * 4, "not vacuous: deck spots round the switches (%d)" % spots)
	t.eq(held, spots, "creeping straight at a switch never steps off the deck")
	t.eq(in_reach, spots, "and ends within the host's reach of the switch (%.2f m)" % Ward.WINCH_REACH)
	t.check(walked_off > 0, "walking (not creeping) the same lines on falls from some spots: the edge by a switch is real (%d)" % walked_off)

## Straight at `target` in steps of STEP until within 0.1 m flat, held still or 3 m walked: where it ended, and if it fell.
func _straight(w: Ward, from: Vector3, target: Vector3, careful: bool) -> Dictionary:
	var at := from
	for i in int(3.0 / STEP):
		var d := Vector2(target.x - at.x, target.z - at.z)
		if d.length() <= 0.1:
			break
		var nxt := w.walk(at, d.normalized() * minf(STEP, d.length()), careful)
		if nxt.y < at.y - Footing.MAX_STEP_UP - 1e-6:
			return {"at": nxt, "fell": true}
		if nxt.is_equal_approx(at):
			break
		at = nxt
	return {"at": at, "fell": false}
