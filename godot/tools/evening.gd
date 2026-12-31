# Whole evenings by bots, with and without the required jobs (tests/evening_bench.gd says how they play and what is counted).
#
#   godot --headless --path godot --script res://tools/evening.gd -- flare=1 lamp=1 lens_lock=1 hoist=1 breakers=1 standpipes=1
#       playthings=1 skeletons=1 annex2=1 engine_solid=1 counterweight=1 fair_pay=1 runs=20 crews=1,2,4 out=C:/.../evenings.jsonl
#   (the switches are the home server's own: server/run-on-host.sh)
#
# runs, from   seeds ev-<from> to ev-<from+runs-1>; `seed` changes the word before the number
# crews, bots (careful,new,passing,sharing), jobs (1,0)   each combination is one run for each seed
# wind         who owns Second Wind: one (the first player) or all; tune=<setting>:<value>,...   live settings as if set before the
#              start; tune_from=<second>   only from then on (1: on a floor laid as without them); lead12=1 alone on the Annex the Temp is led round as for 12 s at the second desk whatever the setting says.
#              save=<metres>   whoever owns Second Wind keeps it for an escape: not used while earning, and only with the resident hunting this near
#              escape=<metres>   no evening but a trial: ends 30 s after the hunting resident came that near the first player, whose tank is emptied there and who runs
#              breath=0   only to play evenings of before 29 December 2026 again: the new crew ran on though the host had it winded
#              help=stock | all   who goes to a friend who is down while the pay is open, see tests/evening_bench.gd
#              him=<metres>   the passing crew goes to a bed only with the resident further off than this (7)
#              sight=<metres>   how far off the passing crew notices a bay (7)
#              nudge=<seconds>   the first player stands still that long, 20 s after the doors open, and nothing else is changed.
#              outfit=own   the crew owns and uses what one can own by floor 6 (tests/evening_kit.gd); watch=1   what they are exposed to is
#              written down as with it, and they own nothing: the other half of a pair
#              unused=toy   with outfit=own: on the Ward the toy stays in the hand, everything else is played as with it
#              Such runs need an `out` of their own: these are written into a line, but a run already in `out` is known by the rest.
# floors       floors to play (7; 1 ends with the first one, left or lost); minutes: minutes on floors a run may take (90)
# start        begins on that floor by the lobby's floor picker (for a look at one floor)
# out          a file each run adds one line of JSON to; runs already in it are not played again, so it goes on where it stopped
# budget       seconds after which no new run is begun
# hold         a file: while it exists no new run is begun, and the tool ends (exit code 3)
# step         every how many seeds (2 for two processes, one from an even seed, one from an odd one, each with its own `out`)
# real         minutes on the clock on the wall after which an evening ends as "stuck" (10)
# tick         seconds the host's part of one tick may take (2), and bots_tick the bots' part (20: a way
#              across the Ward takes a bot 1 to 2 s): then a line with "ended": "stuck" and the place goes to `out`, and the process ends
#              itself, for nothing else can end a loop. Start it again until it prints "all played": the stuck evening is not
#              played a second time.
# verbose=1    prints each run's story; with trace=N where everybody is each N seconds, from second trace_from on
extends SceneTree

const Bench = preload("res://tests/evening_bench.gd")

var _watched: Bench.Evening = null
var _lock := Mutex.new()
var _over := false
var _named := {}
var _out := ""

func _initialize() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv := x.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out := str(a.get("out", ""))
	_out = out
	var have := {}
	if out != "" and FileAccess.file_exists(out):
		for l in FileAccess.get_file_as_string(out).split("\n", false):
			var d: Variant = JSON.parse_string(l)
			if d is Dictionary:
				have["%s/%d/%s/%d" % [d.seed, int(d.crew), d.bots, int(d.jobs)]] = true
	var tap := Bench.Whole.Tap.new()
	OS.add_logger(tap)
	var began := Time.get_ticks_msec()
	var code := 0
	var dog := Thread.new()
	dog.start(_watch.bind(float(a.get("tick", "2")), float(a.get("bots_tick", "20"))))
	for i in range(int(a.get("from", "0")), int(a.get("from", "0")) + int(a.get("runs", "1")) * int(a.get("step", "1")), int(a.get("step", "1"))):
		for cs in str(a.get("crews", "1,2,4")).split(","):
			for kind in str(a.get("bots", "careful,new")).split(","):
				for js in str(a.get("jobs", "1,0")).split(","):
					var seed := "%s-%d" % [a.get("seed", "ev"), i]
					if code != 0 or have.has("%s/%d/%s/%d" % [seed, int(cs), kind, int(js)]):
						continue
					if a.has("hold") and FileAccess.file_exists(str(a["hold"])) or a.has("budget") and (Time.get_ticks_msec() - began) / 1000.0 > float(a["budget"]):
						code = 3
						continue
					_write(_one(seed, int(cs), kind, int(js), a, tap))
	OS.remove_logger(tap)
	_lock.lock()
	_over = true
	_lock.unlock()
	dog.wait_to_finish()
	if code == 0:
		print("all played")
	quit(code)

## The second thread: a tick that does not end cannot be ended from inside, so the line is written and the process goes.
func _watch(host_most: float, bots_most: float) -> void:
	while true:
		OS.delay_msec(100)
		_lock.lock()
		var over := _over
		var g := _watched
		var most := bots_most if g != null and g.at_part in [2, 3, 4] else host_most
		if g != null and g.at_part > 0 and Time.get_ticks_usec() - g.tick_from > most * 1000000.0:
			var row := _named.duplicate()
			row.merge({"ended": "stuck", "where": g.where(), "minutes": snappedf(g.on_floors / 60.0, 0.01), "wipes": g.wipes, "rows": g.rows, "days": g.day_rows, "seconds": snappedf(g.now, 0.1), "faults": []}, true)
			print("STUCK %s crew %d %s jobs %d: one tick over %.1f s. %s" % [row.seed, row.crew, row.bots, row.jobs, most, row.where])
			_write(row)
			OS.kill(OS.get_process_id())
		g = null
		_lock.unlock()
		if over:
			return

func _write(r: Dictionary) -> void:
	if _out == "":
		return
	var f := FileAccess.open(_out, FileAccess.READ_WRITE if FileAccess.file_exists(_out) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(JSON.stringify(r))
	f.close()

func _set_watched(g: Bench.Evening, named: Dictionary) -> void:
	_lock.lock()
	_watched = g
	_named = named
	_lock.unlock()

func _one(seed: String, n: int, kind: String, jobs: int, a: Dictionary, tap: Bench.Whole.Tap) -> Dictionary:
	var g := Bench.Evening.new(seed, n, kind != "careful", jobs == 1)
	g.eyes = kind == "passing"
	g.wind = str(a.get("wind", ""))
	for pair in str(a.get("tune", "")).split(",", false):
		g.tune[StringName(pair.get_slice(":", 0))] = float(pair.get_slice(":", 1))
	g.tune_from = float(a.get("tune_from", "0"))
	g.lead_as_12 = a.has("lead12")
	g.breath = str(a.get("breath", "1")) != "0"
	g.escape = float(a.get("escape", "0"))
	g.share = kind == "sharing"
	g.help = str(a.get("help", ""))
	g.wind_saved = float(a.get("save", "0"))
	g.him_off = float(a.get("him", str(Bench.Passing.HIM_PAY)))
	g.bed_sight = float(a.get("sight", str(Bench.Passing.SEES)))
	g.nudge = float(a.get("nudge", "0"))
	g.outfit = str(a.get("outfit", ""))
	Bench.Kit.unused = str(a.get("unused", ""))
	g.watching = a.has("watch")
	g.tap = tap
	g.verbose = a.has("verbose")
	g.show_every = float(a.get("trace", "0"))
	g.from_floor = int(a.get("start", "-1"))
	g.watch_from = float(a.get("trace_from", "0"))
	g.keep_times = a.has("times")
	g.floors_most = int(a.get("floors", "7"))
	g.minutes = float(a.get("minutes", "90"))
	var t0 := Time.get_ticks_msec()
	g.real_minutes = float(a.get("real", "10"))
	g.begin()
	_set_watched(g, {"seed": seed, "crew": n, "bots": kind, "jobs": jobs})
	g.play_all()
	_set_watched(null, {})
	var ms := Time.get_ticks_msec() - t0
	print("%s crew %d %s jobs %d: %d floors in %.1f min on floors (%s), %d misses, %.0f s of play in %.0f s, ms a tick: bots %.2f host %.2f rest %.2f" % [seed, n, kind, jobs, g.rows.size(), g.on_floors / 60.0, g.ended, g.wipes, g.now, ms / 1000.0,
		g.cost[0] / 1000.0 / g.ticks, g.cost[2] / 1000.0 / g.ticks, g.cost[3] / 1000.0 / g.ticks])
	if a.has("rows"):
		for r in g.rows:
			print("   ", JSON.stringify(r))
	if a.has("times"):
		for k: String in g.tick_us:
			print("   %s: %d ticks, %.2f ms, worst %.1f" % [k, g.tick_us[k][0], g.tick_us[k][1] / 1000.0 / g.tick_us[k][0], g.tick_us[k][2] / 1000.0])
	for f in g.faults:
		print("   ", Bench.Whole.Game.fault_line(f))
	var line := {"seed": seed, "crew": n, "bots": kind, "jobs": jobs, "wind": g.wind, "tune": str(a.get("tune", "")), "tune_from": g.tune_from, "lead12": g.lead_as_12, "nudge": g.nudge, "help": g.help, "save": g.wind_saved, "escape": g.escape, "breath": g.breath, "him": g.him_off, "sight": g.bed_sight, "ended": g.ended, "minutes": snappedf(g.on_floors / 60.0, 0.01), "wipes": g.wipes, "rows": g.rows, "days": g.day_rows, "ms": ms, "seconds": snappedf(g.now, 0.1), "faults": g.faults, "host_worst": g.host_worst, "no_way": g.no_way}
	if g.kit != null:
		line["outfit"] = g.outfit
		if Bench.Kit.unused != "":
			line["unused"] = Bench.Kit.unused
	return line
