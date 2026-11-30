# K3: the lift contracts' make-rates, rebuilt from nothing (sim/contract.gd; data/contracts.json "rates"). Headless, no
# window, no network, one engine. How a trial is played, how the bots play each contract and why the careful crews'
# rate is the printed one: tests/contract_bench.gd's header (the same code the tests run).
#
# Every trial's result goes to a cache (one JSON line each), so a long run can stop and pick up where it was; the table
# is a pure function of the cache's trials (each entry uses exactly the trials contract_bench.gd entry_trials names),
# so the same seeds give the same table on any machine.
#   "$GODOT" --headless --path godot --script res://tools/contract_rates.gd -- cache=<file> [progress=<file>]
#       [bands=3-4,2,5-8,1] [places=clinic,annex,playroom,arboretum] [tempers=careful,careless] [spread=30]
#       [hours=H] [phase=pool,clock,stays]
#     plays the trials not yet in the cache, in this order: for each band, then place: the pooled trials (the first
#     POOL_PER_CYCLE of each cycle), then the rest of each cycle's (ON THE CLOCK), then ONE STAYS's own; the careless
#     temperament only `spread` trials a cell (the spread is reported, never printed). Stops after `hours`.
#   ... -- cache=<file> report=1     prints every entry: rate, runs, 95 % interval, pay, the return per stake, and the
#                                    careless rate on the same seeds; and the entries made almost always or never.
#   ... -- cache=<file> write=1      writes the measured table into data/contracts.json (only "rates"; the rest kept).
#   ... -- day=1 [days=4000]         whole days, crews of 1, 2, 4, 8, every kind paying 2 or 9 for 1, made at an assumed
#                                    10, 30, 60 or 90 in 100, every offer taken at the largest stake, against none.
#   ... -- place=clinic cycle=1 n=4 k=3 [temper=careless] [stays=1] [trace=1]   a probe: k trials, printed.
extends SceneTree

const B = preload("res://tests/contract_bench.gd")
const Contract = preload("res://sim/contract.gd")

var args := {}

func _init() -> void:
	for raw in OS.get_cmdline_user_args():
		var a := raw.trim_prefix("--")
		args[a.get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else "1"
	B.trace = _arg("trace", "0") == "1"
	if args.has("place"):
		_probe()
	elif _arg("report", "0") == "1":
		_report(_load_cache())
	elif _arg("write", "0") == "1":
		_write(_load_cache())
	elif _arg("day", "0") == "1":
		_days()
	else:
		_measure()
	quit(0)

func _arg(k: String, d: String) -> String:
	return str(args.get(k, d))

func _list(k: String, d: String) -> Array[String]:
	var out: Array[String] = []
	for v in _arg(k, d).split(",", false):
		out.append(v)
	return out

# ---------------------------------------------------------------------------------------------

func _probe() -> void:
	var place := StringName(_arg("place", "clinic"))
	var cycle := int(_arg("cycle", "1"))
	var n := int(_arg("n", "4"))
	var temper := StringName(_arg("temper", "careful"))
	var stays := _arg("stays", "0") == "1"
	for i in int(_arg("k", "3")):
		var t0 := Time.get_ticks_msec()
		var seed := _arg("seed", "probe:%s:%d:%d" % [place, cycle, i])
		var r := B.trial(seed, B.depth_of(place, cycle), n, temper, stays, _arg("given", "0") == "1")
		print("%s c%d n%d %s #%d %s (%.1f s real; bots %.1f s, rules %.1f s)" % [place, cycle, n, temper, i, r,
			(Time.get_ticks_msec() - t0) / 1000.0, B.us[0] / 1e6, B.us[1] / 1e6])
		B.us = [0, 0, 0]

func _load_cache() -> Dictionary:
	var cache := {}
	var path := _arg("cache", "")
	if path == "" or not FileAccess.file_exists(path):
		return cache
	var f := FileAccess.open(path, FileAccess.READ)
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var v: Variant = JSON.parse_string(line)
		if v is Dictionary and (v as Dictionary).has("key"):
			cache[str(v["key"])] = v
	return cache

func _append(path: String, line: String) -> void:
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	f.seek_end()
	f.store_line(line)
	f.close()

func _log(path: String, line: String) -> void:
	print(line)
	_append(path, line)

## The trials to play, in order: [temper, place, band, cycle, k, stays].
func _plan() -> Array:
	var out: Array = []
	var phases := _list("phase", "pool,clock,stays")
	var spread := int(_arg("spread", "30"))
	for band in _list("bands", "3-4,2,5-8,1"):
		for p in _list("places", "clinic,annex,playroom,arboretum"):
			var place := StringName(p)
			for temper in _list("tempers", "careful,careless"):
				var careful := temper == String(B.MEASURED_TEMPER)
				var per := B.POOL_PER_CYCLE if careful else mini(spread, B.POOL_PER_CYCLE)
				if phases.has("pool"):
					for c: int in [1, 2, 3]:
						for k in per:
							out.append([temper, place, band, c, k, false])
				if phases.has("clock") and careful:
					for c: int in [1, 2, 3]:
						for k in range(B.POOL_PER_CYCLE, B.CLOCK_TRIALS):
							out.append([temper, place, band, c, k, false])
				if phases.has("stays") and band != "1" and Contract.prints_on(&"stays", place):
					for c: int in [1, 2, 3]:
						for k in per:
							out.append([temper, place, band, c, k, true])
	return out

func _measure() -> void:
	var cache_path := _arg("cache", "")
	if cache_path == "":
		print("cache=<file> is needed")
		return
	var progress := _arg("progress", "")
	var cache := _load_cache()
	var plan := _plan()
	var todo: Array = []
	for t: Array in plan:
		if not cache.has(B.key_of(StringName(t[0]), t[1], t[2], t[3], t[4], t[5])):
			todo.append(t)
	var stop_at := Time.get_ticks_msec() + int(float(_arg("hours", "1000")) * 3600000.0)
	_log(progress, "%s start: %d trials planned, %d in the cache, %d to play" % [Time.get_datetime_string_from_system(), plan.size(), plan.size() - todo.size(), todo.size()])
	var done := 0
	var t_start := Time.get_ticks_msec()
	for t: Array in todo:
		if Time.get_ticks_msec() >= stop_at:
			_log(progress, "%s stopped at the time limit" % Time.get_datetime_string_from_system())
			break
		var temper := StringName(t[0])
		var t0 := Time.get_ticks_msec()
		var r := B.cell_trial(temper, t[1], t[2], t[3], t[4], t[5])
		r.erase("record")
		r["key"] = B.key_of(temper, t[1], t[2], t[3], t[4], t[5])
		r["secs"] = snappedf(float(r["secs"]), 0.01)
		_append(cache_path, JSON.stringify(r, "", true))
		done += 1
		var each := float(Time.get_ticks_msec() - t_start) / done / 1000.0
		_log(progress, "%s %s %s %s c%d k%d%s n%d: %s %s (%.0f s; %d of %d; %.1f s a trial, %.1f h left)" % [
			Time.get_datetime_string_from_system(), temper, t[1], t[2], t[3], t[4], " stays" if t[5] else "", B.size_of(t[2], t[4]),
			r["end"], _brief(r), (Time.get_ticks_msec() - t0) / 1000.0, done, todo.size(), each, each * (todo.size() - done) / 3600.0])
	_log(progress, "%s done: %d played" % [Time.get_datetime_string_from_system(), done])

func _brief(r: Dictionary) -> String:
	var out := ""
	for k: String in ["home", "clock", "soft", "second", "dark", "stays"]:
		if r.has(k):
			out += "%s=%s " % [k, str(r[k]).substr(0, 1)]
	return out.strip_edges() + (" MISMATCH" if bool(r.get("mismatch", false)) else "")

# ---------------------------------------------------------------------------------------------

func _report(cache: Dictionary) -> void:
	var mism := 0
	var ends := {}
	for key: String in cache:
		var r: Dictionary = cache[key]
		if bool(r.get("mismatch", false)):
			mism += 1
		ends[str(r.get("end", "?"))] = int(ends.get(str(r.get("end", "?")), 0)) + 1
	print("trials in the cache: %d; how they ended: %s; real-judge mismatches: %d" % [cache.size(), ends, mism])
	print("place kind band cycle | measured rate runs [95 % interval] pay | back per 100 staked | careless rate (same seeds, settled)")
	var never: Array[String] = []
	for e: Array in B.entries():
		var place: StringName = e[0]
		var kind: StringName = e[1]
		var band: String = e[2]
		var cyc: String = e[3]
		if not B.measurable(kind, band):
			continue
		var en := B.entry_from(cache, place, kind, band, cyc)
		var cl := _partial(cache, &"careless", place, kind, band, cyc)
		var cw := "%.3f (%d)" % [float(cl[0]) / cl[1], cl[1]] if int(cl[1]) > 0 else "-"
		if not bool(en["measured"]):
			var pc := _partial(cache, B.MEASURED_TEMPER, place, kind, band, cyc)
			print("%s %s %s %s | not measured (%d settled so far%s) | | %s" % [place, kind, band, cyc, pc[1],
				", rate %.3f" % (float(pc[0]) / pc[1]) if int(pc[1]) > 0 else "", cw])
			continue
		var rate := float(en["rate"])
		var w := B.wilson(int(en["made"]), int(en["runs"]))
		var pay := Contract.pay_for(null, rate)
		var offered := Contract.offerable(null, en)
		print("%s %s %s %s | %.4f %d [%.3f, %.3f] %s | %s | %s" % [place, kind, band, cyc, rate, int(en["runs"]), w[0], w[1],
			("pays %d for 1" % pay) if offered else "NOT OFFERED (pay %d)" % pay,
			("%.1f" % (rate * pay * 100.0)) if offered else "-", cw])
		if not offered:
			never.append("%s %s %s %s (rate %.3f)" % [place, kind, band, cyc, rate])
	print("measured but not offered (made almost always or almost never): %d" % never.size())
	for l in never:
		print("  " + l)

## [made, settled] over the trials of an entry that are in the cache (any count).
func _partial(cache: Dictionary, temper: StringName, place: StringName, kind: StringName, band: String, cyc: String) -> Array:
	var made := 0
	var runs := 0
	for tr: Array in B.entry_trials(kind, band, cyc):
		var l := B.letter(cache, temper, place, kind, band, int(tr[0]), int(tr[1]), bool(tr[2]))
		if l == "M":
			made += 1
		if l == "M" or l == "L":
			runs += 1
	return [made, runs]

func _write(cache: Dictionary) -> void:
	var path := "res://data/contracts.json"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data["rates"] = B.table_from(cache)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(B.data_text(data))
	f.close()
	var n := 0
	for e: Array in B.entries():
		if bool(Contract.entry_at(data["rates"], e[0], e[1], e[2], e[3]).get("measured", false)):
			n += 1
	print("wrote %s: %d of %d entries measured; fingerprint %s" % [path, n, B.entries().size(), B.fingerprint(data["rates"])])

func _days() -> void:
	var days := int(_arg("days", "4000"))
	print("whole days of cycle 1 (floors 1 to 5, banked at 5), %d seeded days a row; every kind pays P for 1 (no record yet);" % days)
	print("taking every offer at the largest stake, made at the assumed rate, against taking none")
	print("crew | pay | assumed rate | none | every offer: mean (x none) | lowest | highest | day cap | over the cap? | offers a day")
	var bugs := 0
	for n: int in [1, 2, 4, 8]:
		for pay: int in [2, 9]:
			for rate: float in [0.1, 0.3, 0.6, 0.9]:
				var r: Dictionary = B.day_sim(n, pay, rate, true, days)
				var over := int(r["high"]) > int(r["cap"])
				if over:
					bugs += 1
				print("%d | %d | %d in 100 | %d | %.1f (x%.3f) | %d | %d | %d | %s | %.2f" % [n, pay, roundi(rate * 100.0), int(r["none"]), float(r["mean"]),
					float(r["mean"]) / float(r["none"]), int(r["low"]), int(r["high"]), int(r["cap"]), "OVER (a bug)" if over else "no", float(r["offers"])])
	print("days over the cap: %d rows" % bugs)
