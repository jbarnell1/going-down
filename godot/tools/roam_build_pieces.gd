# LOAD2: how long each piece of the crawling Rigger's graph build takes when the host builds it a few milliseconds a
# tick (net/host.gd _advance_roam_build), for a Ward made as the host makes it for a run. Prints one line per seed:
# the Ward's own make, the number of calls, the longest call and the calls over 2x and 5x the budget.
#   "$GODOT" --headless --path godot --script res://tools/roam_build_pieces.gd -- [seeds=1,2,3] [budget=3000]
#        [homes=1] [stairs=1] [lift_clear=1] [min_work=0 (FIX41: the floor of work a call)] [all=1 (print every call)]
extends SceneTree

const Ward = preload("res://sim/ward/state.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Roam = preload("res://sim/ward/roam.gd")

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var budget := int(args.get("budget", "3000"))
	var seeds: Array = []
	for s: String in str(args.get("seeds", "1,2,3")).split(","):
		seeds.append(int(s))
	for seed_value: int in seeds:
		var options := Layout.options(null, args.get("lift_clear", "1") == "1")
		if args.get("homes", "1") == "1":
			options["homes"] = 1
		if args.get("stairs", "1") == "1":
			options["stairs"] = 1
		var t0 := Time.get_ticks_usec()
		var w := Ward.new(seed_value, options)
		var ward_us := Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
		var g: RefCounted = Roam.begin_graph(w)
		var begin_us := Time.get_ticks_usec() - t0
		var calls := 0
		var worst := 0
		var over2 := 0
		var over5 := 0
		var total := 0
		var line := PackedStringArray()
		while true:
			t0 = Time.get_ticks_usec()
			var finished: bool = g.call("advance", budget, 0, int(args.get("min_work", "0")))
			var us := Time.get_ticks_usec() - t0
			calls += 1
			total += us
			worst = maxi(worst, us)
			if us > budget * 2:
				over2 += 1
			if us > budget * 5:
				over5 += 1
			if args.get("all", "0") == "1" or us > budget * 2:
				line.append("%d:%.1f(s%d)" % [calls, us / 1000.0, int(g.get("_stage"))])
			if finished:
				break
		print("PIECES seed %d: ward make %.1f ms, begin %.1f ms, %d calls, total %.0f ms, longest %.1f ms, over 2x %d, over 5x %d, %d poses, work %d, steps %d, digest %d" % [
			seed_value, ward_us / 1000.0, begin_us / 1000.0, calls, total / 1000.0, worst / 1000.0, over2, over5, g.get("pos").size(), g.get("work"), g.get("units"), g.call("digest")])
		if not line.is_empty():
			print("  long calls (call:ms): ", " ".join(line))
	quit()
