# NERVE3: how long Nerve takes to come back in real play, by the bots of tests/evening_bench.gd on one floor.
#
#   godot --headless --path godot --script res://tools/nerve_back.gd -- runs=10 crews=1,2 start=1 bots=careful,new [at=20] [budget=60]
#
# For every time somebody is SHAKEN: seconds from their last tick in danger to the tick they are not any more, what else ended it
# (down, the ride, the evening), and what the returned lift gave (its 5 a second) and to how many of the boardings.
# at     the reading everybody has when a danger first ends (the bots seldom fall under 25 by themselves); at=0: untouched
# start  the floor; budget: seconds after which no new run is begun; minutes: minutes on the floor a run may take
extends SceneTree

const Bench = preload("res://tests/evening_bench.gd")
const Run = preload("res://sim/run.gd")
const Nerve = preload("res://sim/nerve.gd")

func _initialize() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv := x.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tap := Bench.Whole.Tap.new()
	OS.add_logger(tap)
	var from := Time.get_ticks_msec()
	for cs in str(a.get("crews", "1,2")).split(","):
		for kind in str(a.get("bots", "careful,new")).split(","):
			var sum := {"left": [], "whole": [], "ends": {}, "boarded": 0, "lift": 0, "points": 0.0, "runs": 0, "clear": 0.0, "danger": 0.0, "why": {}, "spells": []}
			for i in int(a.get("runs", "10")):
				if (Time.get_ticks_msec() - from) / 1000.0 > float(a.get("budget", "1000000")):
					break
				_one("nb-%d" % i, int(cs), kind, a, tap, sum)
			var left: Array = sum.left
			left.sort()
			var whole: Array = sum.whole
			whole.sort()
			print("crew %s %s, %d runs: SHAKEN ended by itself %d times, seconds from the last danger: %s; from the first one: %s; else %s" % [cs, kind, sum.runs, left.size(), _spread(left), _spread(whole), str(sum.ends)])
			var spells: Array = sum.spells
			spells.sort()
			var long := spells.filter(func(x: float) -> bool: return x > 5.0).size()
			print("   danger was: %s; %d clear spells, %s, %d of them over 5 s" % [", ".join(sum.why.keys().map(func(k: String) -> String: return "%s %.0f s" % [k, sum.why[k]])), spells.size(), _spread(spells), long])
			print("   the returned lift: %d boarded, %d of them gained by it, %.0f points in all; on the floor %.0f s clear, %.0f s in danger" % [sum.boarded, sum.lift, sum.points, sum.clear, sum.danger])
	OS.remove_logger(tap)
	print("nerve_back: done")
	quit(0)

static func _spread(v: Array) -> String:
	if v.is_empty():
		return "-"
	return "least %.1f, middle %.1f, most %.1f" % [v[0], v[int(v.size() / 2.0)], v[-1]]

func _one(seed: String, n: int, kind: String, a: Dictionary, tap: Bench.Whole.Tap, sum: Dictionary) -> void:
	var g := Bench.Evening.new(seed, n, kind == "new", true)
	g.tap = tap
	g.from_floor = int(a.get("start", "1"))
	g.floors_most = 1
	g.minutes = float(a.get("minutes", "12"))
	g.real_minutes = 3.0
	g.begin()
	var at := float(a.get("at", "20"))
	var was := {}      # id -> their reading a tick ago
	var last := {}     # id -> run time of their last tick in danger while shaken
	var first := {}    # id -> of the first one
	var set_low := {}
	var aboard := {}
	var clear_for := {}
	sum.runs += 1
	while g.step():
		var s: Run.RunState = g.state()
		if not s.nerve_recovery or not Run.shows_nerve(s) or Run.at_home(s):
			continue
		for p in s.players:
			var v := Run.nerve_of(s, p.id)
			var shaken := Run.shaken(s, p.id)
			var held: Variant = s.nerve_calm.get(p.id)
			var danger: bool = p.status == &"ok" and s.phase in [&"away", &"coming", &"boarding", &"unloading"] and (held == null or float(held[0]) == 0.0)
			if s.phase == &"away":
				sum["danger" if danger else "clear"] += 0.05
				if danger and p.status == &"ok":
					var o := Run.nearest_orderly(s, p.body)
					var why := "the dark" if Run.blinking(s) else ("within 8 m" if o != null and Run._nerve_near(p.body, o.body) else "other, or a clear line to one that is after them")
					sum.why[why] = float(sum.why.get(why, 0.0)) + 0.05
				if danger and float(clear_for.get(p.id, 0.0)) > 0.0:
					sum.spells.append(clear_for[p.id])
				clear_for[p.id] = 0.0 if danger else float(clear_for.get(p.id, 0.0)) + 0.05
			if at > 0.0 and danger and not set_low.has(p.id):
				set_low[p.id] = true
				var ns := s.copy()
				var r := ns.nerve_readings.duplicate()
				r[p.id] = minf(v, at)
				ns.nerve_readings = r
				g.quick.state = ns
				was[p.id] = r[p.id]
				last[p.id] = s.t
				first[p.id] = s.t
				continue
			if last.has(p.id) and not shaken:
				if s.phase == &"riding" or s.phase == &"arriving":
					sum.ends["the ride"] = int(sum.ends.get("the ride", 0)) + 1
				else:
					sum.left.append(s.t - float(last[p.id]))
					sum.whole.append(s.t - float(first[p.id]))
				last.erase(p.id)
				first.erase(p.id)
			elif last.has(p.id) and p.status != &"ok":
				sum.ends[String(p.status)] = int(sum.ends.get(String(p.status), 0)) + 1
				last.erase(p.id)
				first.erase(p.id)
			elif shaken and p.status == &"ok" and danger:
				last[p.id] = s.t
				if not first.has(p.id):
					first[p.id] = s.t
			if p.aboard and s.phase == &"boarding":
				if not aboard.has(p.id):
					aboard[p.id] = false
					sum.boarded += 1
				if v - float(was.get(p.id, v)) > Nerve.CREW * 0.05 + 1e-6 and not danger:
					sum.points += v - float(was[p.id])
					if not aboard[p.id]:
						aboard[p.id] = true
						sum.lift += 1
			was[p.id] = v
	for id: String in last:
		sum.ends["the end"] = int(sum.ends.get("the end", 0)) + 1
	g.quick.close()
	for b in g.bots:
		b.g = null
	g.bots.clear()
