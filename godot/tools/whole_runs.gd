# Whole runs, headless and faster than real time (tests/whole_runs.gd says how the bots play and what is checked).
#
#   godot --headless --path godot --script res://tools/whole_runs.gd -- flare=1 lamp=1 lens_lock=1 hoist=1 breakers=1
#       standpipes=1 playthings=1 skeletons=1 annex2=1 engine_solid=1 counterweight=1 runs=10 crews=1,2,4,8 days=4 seed=whole out=C:/.../runs.jsonl
#   (the switches are the home server's own: keep them the same as in server/run-on-host.sh)
#
# runs     how many seeds (seed-0, seed-1, ...) of each crew size; from=N begins at another number
# crews    the crew sizes, played one after another for each seed
# days     how many days a run is played (a run also ends at `minutes` of play, default 150)
# practice 1 with the practice floor first, 0 without, leave out: without on every third seed
# start=N  starts on floor N by the game's own floor picker (0 the prison ... 7)
# rate=N   the host's live settings "pay rate up close" at N (the game's own is 140) and "quota grows, a floor" at 1: floors go by sooner
# move=N   the host sends the whole crew to floor N at second move_at (20): the quick way to floors past the picker's
# times=1  prints the host's own time a tick, by place: average, middle, worst tenth
# profile=N  every Nth tick the engine's profiler takes the host's step apart, function by function (engine with -d)
# twice=1  plays every run twice and says whether both were the same
# verbose=1 prints each run's story; story=1 prints it only for a run with a fault
# trace=N  with verbose=1, where every player stands each N seconds; watch=c1/120/125 follows one player tick by tick
# out      a file each run adds one line of JSON to; runs already in it are not played again
extends SceneTree

const Whole = preload("res://tests/whole_runs.gd")

func _initialize() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv := x.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var crews: PackedStringArray = str(a.get("crews", "1,2,4,8")).split(",")
	var out := str(a.get("out", ""))
	var have := {}
	if out != "" and FileAccess.file_exists(out):
		for l in FileAccess.get_file_as_string(out).split("\n", false):
			var d: Variant = JSON.parse_string(l)
			if d is Dictionary:
				have["%s/%d/%d" % [d.seed, int(d.crew), int(d.start)]] = true
	var tap := Whole.Tap.new()
	OS.add_logger(tap)
	var played := 0
	var bad := 0
	var from := int(a.get("from", "0"))
	var stop_at := float(a.get("budget", "0"))
	var began := Time.get_ticks_msec()
	for i in range(from, from + int(a.get("runs", "1"))):
		for cs in crews:
			var n := int(cs)
			var seed := "%s-%d" % [a.get("seed", "whole"), i]
			if have.has("%s/%d/%d" % [seed, n, int(a.get("start", "-1"))]):
				continue
			if stop_at > 0.0 and (Time.get_ticks_msec() - began) / 1000.0 > stop_at:
				continue
			var practice := str(a.get("practice", "")) == "1" if a.has("practice") else i % 3 != 1
			var r := _one(seed, n, practice, a, tap)
			if a.has("twice"):
				var r2 := _one(seed, n, practice, a, tap)
				r["same"] = r.digest == r2.digest and r.ticks == r2.ticks
				if not r.same:
					print("NOT THE SAME twice: %s crew %d: %d ticks and %d" % [seed, n, r.ticks, r2.ticks])
					bad += 1
			played += 1
			bad += (r.faults as Array).size()
			if out != "":
				var f := FileAccess.open(out, FileAccess.READ_WRITE if FileAccess.file_exists(out) else FileAccess.WRITE)
				f.seek_end()
				f.store_line(JSON.stringify(r))
				f.close()
	OS.remove_logger(tap)
	print("whole runs: %d played, %d faults" % [played, bad])
	quit(0 if bad == 0 else 1)

func _one(seed: String, n: int, practice: bool, a: Dictionary, tap: Whole.Tap) -> Dictionary:
	var g := Whole.Game.new(seed, n, practice)
	g.tap = tap
	g.verbose = a.has("verbose")
	g.rate = float(a.get("rate", "0"))
	g.start = int(a.get("start", "-1"))
	g.trace = float(a.get("trace", "0"))
	var wt := str(a.get("watch", "")).split("/")   # watch=<player>/<from second>/<to second>
	if wt.size() == 3:
		g.watch = wt[0]
		g.watch_from = float(wt[1])
		g.watch_to = float(wt[2])
	g.move_to = int(a.get("move", "0"))
	g.move_at = float(a.get("move_at", "20"))
	g.keep_times = a.has("times")
	g.profile = int(a.get("profile", "0"))
	var t0 := Time.get_ticks_msec()
	g.begin()
	g.play(int(a.get("days", "4")), 60.0 * float(a.get("minutes", "150")))
	var ms := Time.get_ticks_msec() - t0
	print("%s crew %d%s%s: %d days, floors %s, %.0f s of play in %.0f s, wipes %d, %s, %d faults" % [seed, n, "" if practice else " (no practice)", "" if g.start < 0 else " from floor %d" % g.start, g.days_done, JSON.stringify(g.floors), g.now, ms / 1000.0, g.wipes, g.ended, g.faults.size()])
	if a.has("cost"):
		print("  ms a tick: bots %.2f, screens %.2f, host %.2f, checks %.2f (reading what came %.2f)" % [g.cost[0] / 1000.0 / g.ticks, g.cost[1] / 1000.0 / g.ticks, g.cost[2] / 1000.0 / g.ticks, g.cost[3] / 1000.0 / g.ticks, g.polled / g.ticks])
		print("  grounds built %d in %d ms" % [Whole.Ground.built, Whole.Ground.built_ms])
	for k: String in g.times:
		var all: Array = g.times[k]
		all.sort()
		var worst := all.slice(all.size() - maxi(1, all.size() / 10))
		var sum := func(v: Array) -> float: return v.reduce(func(x: int, y: int) -> int: return x + y, 0) / 1000.0 / v.size()
		print("  host at %s: %d ticks, average %.2f ms, the middle one %.2f, the worst tenth from %.2f and %.2f on average, the worst %.1f" % [
			k, all.size(), sum.call(all), all[all.size() / 2] / 1000.0, worst[0] / 1000.0, sum.call(worst), all[-1] / 1000.0])
	for f in g.faults:
		print("  ", Whole.Game.fault_line(f))
	if a.has("story") and not g.faults.is_empty():
		for l in g.log_lines:
			print("    ", l)
	return {"seed": seed, "crew": n, "practice": practice, "start": g.start, "rate": g.rate, "days": g.days_done, "floors": g.floors, "seconds": g.now, "ticks": g.ticks, "ms": ms, "wipes": g.wipes,
		"ended": g.ended, "faults": g.faults, "did": g.did, "tick": g.tick_us, "snap": g.snap, "digest": g.digest}
