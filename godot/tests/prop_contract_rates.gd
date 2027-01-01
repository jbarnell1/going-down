# K3, the lift contracts (tests/contract_bench.gd, tools/contract_rates.gd, sim/contract.gd "The record"):
#   The simulated make-rates (the tool, kept for when bots can finish a floor; data/contracts.json "rates"):
#   - the shipped table is exactly what the tool makes: every measured entry's rate, runs and made follow from its own
#     trial letters, the whole table is rebuilt from those letters unchanged, and a fixed sample of trials, played
#     again here by the game's rules, gives the same letters (so a rate cannot be hand-edited);
#   - the tool never marks an entry measured under 385 settled trials (95 % interval narrower than 5 points);
#   - the simulated table is never printed or offered (the lead's ruling, 29 Nov).
#   The record of real play (the ruling): only judged contracts count, at their judging (also tests/prop_terminal.gd);
#   - the printed counts are the stored ones, "NO RECORD YET." at zero, the pay from them; every offer at most 25 words;
#   - the record survives a save and load (net/profile_store.gd, as the solo game keeps it); a broken or missing file is
#     an empty record;
#   - a trial's judging beside the real contract agrees with the game's own judge, and the host's record counts it;
#   - a whole day of contracts at pay 2 or 9 and any make-rate never banks above the day's cap;
#   - with the flag off (the game's rooms today) nothing changes and no record is kept or written.
extends RefCounted

const T = preload("res://tests/t.gd")
const B = preload("res://tests/contract_bench.gd")
const Contract = preload("res://sim/contract.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const HostRules = preload("res://net/host_rules.gd")
const LocalRoom = preload("res://net/local_room.gd")
const ProfileStore = preload("res://net/profile_store.gd")

## A cache with `letters` (M, L, V) as the careful trials of one entry, in entry_trials order.
static func cache_of(place: StringName, kind: StringName, band: String, cyc: String, letters: String, into: Dictionary = {}) -> Dictionary:
	var trials := B.entry_trials(kind, band, cyc)
	for i in mini(letters.length(), trials.size()):
		var tr: Array = trials[i]
		var key := B.key_of(B.MEASURED_TEMPER, place, band, int(tr[0]), int(tr[1]), bool(tr[2]))
		var r: Dictionary = into.get(key, {"key": key})
		r[String(kind)] = {"M": "made", "L": "lost", "V": "void"}[letters[i]]
		into[key] = r
	return into

## A letters string of `n` trials with `made` M's spread through it, `voids` V's, the rest L.
static func letters_of(n: int, made: int, voids: int) -> String:
	var out := ""
	for i in n:
		if i < voids:
			out += "V"
		elif (i - voids) * made / maxi(1, n - voids) != (i - voids + 1) * made / maxi(1, n - voids):
			out += "M"
		else:
			out += "L"
	return out

## The shipped entries: [[place, kind, band, cyc, entry]].
static func shipped() -> Array:
	var rates := Contract.data_rates()
	var out: Array = []
	for e: Array in B.entries():
		out.append([e[0], e[1], e[2], e[3], Contract.entry_at(rates, e[0], e[1], e[2], e[3])])
	return out

func test_the_shipped_table_is_the_tools(t: T) -> void:
	var cache := {}
	var measured := 0
	for row: Array in shipped():
		var en: Dictionary = row[4]
		t.check(Contract.entry_ok(en), "%s %s %s %s is in shape" % [row[0], row[1], row[2], row[3]])
		if not bool(en.get("measured", false)):
			continue
		measured += 1
		var letters := str(en.get("trials", ""))
		var made := letters.count("M")
		var runs := made + letters.count("L")
		t.eq(letters.length(), B.entry_trials(row[1], row[2], row[3]).size(), "%s %s %s %s: one letter per trial it is made from" % [row[0], row[1], row[2], row[3]])
		t.eq(int(en["made"]), made, "%s %s %s %s: made is its letters' M count" % [row[0], row[1], row[2], row[3]])
		t.eq(int(en["runs"]), runs, "%s %s %s %s: runs are its settled letters" % [row[0], row[1], row[2], row[3]])
		t.eq(float(en["rate"]), B.rate_of(made, runs), "%s %s %s %s: the rate is made / runs" % [row[0], row[1], row[2], row[3]])
		cache_of(row[0], row[1], row[2], row[3], letters, cache)
	# The whole table, rebuilt by the tool's own function from the shipped letters, is the shipped table.
	t.eq(B.fingerprint(B.table_from(cache)), B.fingerprint(Contract.data_rates()), "the shipped rates are table_from their own trials")
	t.note("%d of %d entries measured; fingerprint %s" % [measured, B.entries().size(), B.fingerprint(Contract.data_rates())])
	# A fixed sample of trials played again by the game's rules: the first measured entry of each kind (trial 0; at
	# default size trial 1 too). With nothing measured, the first trial of the first entry: it must settle nothing
	# printable on its own (the table stays unmeasured) and its judging agrees with the game's.
	var sample: Array = []
	var seen := {}
	for row: Array in shipped():
		var en: Dictionary = row[4]
		if bool(en.get("measured", false)) and not seen.has(row[1]):
			seen[row[1]] = true
			sample.append(row)
	for row: Array in sample.slice(0, 1 if t.quick else 3):
		var en: Dictionary = row[4]
		for i in (1 if t.quick else 2):
			var tr: Array = B.entry_trials(row[1], row[2], row[3])[i]
			var r := B.cell_trial(B.MEASURED_TEMPER, row[0], row[2], int(tr[0]), int(tr[1]), bool(tr[2]))
			var got: String = {"made": "M", "lost": "L", "void": "V"}[str(r[String(row[1])])]
			t.eq(got, str(en["trials"])[i], "%s %s %s %s trial %d played again gives the shipped letter" % [row[0], row[1], row[2], row[3], i])
	if sample.is_empty():
		t.note("nothing measured: no shipped letter to play again")

func test_the_tool_measures_only_with_enough_runs(t: T) -> void:
	# MIN_RUNS is the least count whose 95 % interval is narrower than plus or minus 5 points for any rate.
	t.check(1.959964 * sqrt(0.25 / B.MIN_RUNS) < 0.05, "at %d runs the worst interval is under 5 points" % B.MIN_RUNS)
	t.check(1.959964 * sqrt(0.25 / (B.MIN_RUNS - 1)) >= 0.05, "and %d is the least such" % B.MIN_RUNS)
	var n := B.entry_trials(&"home", "3-4", "").size()
	# 400 settled of 420: measured; 380 settled: not.
	var ok := B.entry_from(cache_of(&"clinic", &"home", "3-4", "", letters_of(n, 100, 20)), &"clinic", &"home", "3-4", "")
	t.check(bool(ok["measured"]) and int(ok["runs"]) == 400 and int(ok["made"]) == 100 and float(ok["rate"]) == 0.25, "400 settled trials, 100 made: measured at 0.25: %s %s %s %s" % [ok["measured"], ok["runs"], ok.get("made"), ok["rate"]])
	var thin := B.entry_from(cache_of(&"clinic", &"home", "3-4", "", letters_of(n, 100, n - 380)), &"clinic", &"home", "3-4", "")
	t.check(not bool(thin["measured"]), "380 settled trials: not measured")
	var part := B.entry_from(cache_of(&"clinic", &"home", "3-4", "", letters_of(n - 1, 100, 0)), &"clinic", &"home", "3-4", "")
	t.check(not bool(part["measured"]), "a trial missing from the cache: not measured")
	t.check(not bool(B.entry_from(cache_of(&"clinic", &"second", "1", "", letters_of(n, 100, 0)), &"clinic", &"second", "1", "")["measured"]), "SECOND LOOK for one: never measured")
	for row: Array in shipped():
		var en: Dictionary = row[4]
		if bool(en.get("measured", false)):
			var w := B.wilson(int(en["made"]), int(en["runs"]))
			t.check(int(en["runs"]) >= B.MIN_RUNS and (w[1] - w[0]) / 2.0 < 0.05, "%s %s %s %s: %d runs, interval %.3f-%.3f" % [row[0], row[1], row[2], row[3], int(en["runs"]), w[0], w[1]])

func test_the_simulated_table_is_never_printed(t: T) -> void:
	# The lead's ruling (29 Nov): the kiosk prints the real record, never a simulated rate. A fully measured simulated
	# table in the data changes no offer: the same kinds, the same pay, the same words.
	var keep := Contract._data
	var before: Array = []
	for place in Contract.PLACES:
		for n: int in [1, 2, 4, 8]:
			for k in Contract.eligible(place, {"crew": n, "lights": true, "quota": true}):
				before.append(" ".join(Contract.offer_lines(Contract.preview(null, {}, k, place, 300, n, B.depth_of(place, 1)))))
	var full := keep.duplicate(true)
	full["rates"] = B.synthetic_table()
	Contract._data = full
	var after: Array = []
	for place in Contract.PLACES:
		for n: int in [1, 2, 4, 8]:
			for k in Contract.eligible(place, {"crew": n, "lights": true, "quota": true}):
				after.append(" ".join(Contract.offer_lines(Contract.preview(null, {}, k, place, 300, n, B.depth_of(place, 1)))))
	Contract._data = keep
	t.eq(after, before, "a measured simulated table changes no offer")
	for w: String in before:
		t.check(w.contains("NO RECORD YET.") and not w.contains("IN 100") and not w.contains("%"), "no simulated figure: %s" % w)

## A record with `made` of `judged` on every key of every kind, place, band and cycle.
static func full_record(made: int, judged: int) -> Dictionary:
	var out := {}
	for e: Array in B.entries():
		var n: int = B.BAND_SIZES[e[2]][0]
		var depth := B.depth_of(e[0], int(str(e[3]).substr(1)) if e[3] != "" else 1)
		out[Contract.record_key(e[0], e[1], n, depth)] = [made, judged]
	return out

func test_the_printed_counts_are_the_stored_ones(t: T) -> void:
	var checked := 0
	for rec: Array in [[0, 0], [0, 1], [1, 1], [3, 7], [17, 29], [12, 30], [0, 30], [999999998, 999999999]]:
		var record := full_record(rec[0], rec[1]) if int(rec[1]) > 0 else {}
		for e: Array in B.entries():
			for n: int in B.BAND_SIZES[e[2]]:
				var depth := B.depth_of(e[0], int(str(e[3]).substr(1)) if e[3] != "" else 1)
				var o := Contract.preview(null, record, e[1], e[0], 123456789, n, depth)
				var words := " ".join(Contract.offer_lines(o))
				var c := Contract.record_counts(record, Contract.record_key(e[0], e[1], n, depth))
				if c[1] == 0:
					t.check(words.contains("NO RECORD YET.") and not words.contains("COMPANY RECORD"), "no judged contract: NO RECORD YET. (%s)" % words)
				else:
					t.check(words.contains("COMPANY RECORD: MADE %d OF %d." % [c[0], c[1]]), "the stored counts %s are printed: %s" % [c, words])
				t.eq([o.rec_made, o.rec_judged], [c[0], c[1]], "the offer carries the stored counts")
				t.eq(o.pay, Contract.pay_of(null, e[1], c[0], c[1]), "the pay is set from them")
				for pay: int in [2, 9, 50]:
					o.pay = pay
					var n_words := " ".join(Contract.offer_lines(o)).split(" ", false).size()
					t.check(n_words <= Contract.MAX_WORDS, "at most 25 words (%d): %s" % [n_words, " ".join(Contract.offer_lines(o))])
				checked += 1
	t.check(checked > 1000, "offers read: %d" % checked)

func test_the_record_survives_a_save_and_load(t: T) -> void:
	var record := {"home:clinic:3-4": [3, 7], "clock:annex:5-8:c2": [0, 4], "stays:arboretum:2": [12, 30], "second:playroom:2": [999999999, 999999999]}
	var text := Contract.record_text(record)
	t.eq(Contract.record_from_text(text), record, "record -> text -> record: the same counts (%s)" % text)
	t.eq(Contract.record_from_text(Contract.record_text({})), {}, "an empty record round-trips")
	t.check(Contract.record_text(full_record(999999999, 999999999)).length() <= 3072, "a full record fits a save line")
	# Through the same store the solo save uses (net/profile_store.gd), as net/local_room.gd keeps it.
	var path := "user://k3-test/solo-contracts.txt"
	t.check(ProfileStore.store(path, text), "stored beside a save")
	t.eq(Contract.record_from_text(ProfileStore.read(path)), record, "read back the same")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_a_broken_record_is_an_empty_record(t: T) -> void:
	var good := Contract.record_text({"home:clinic:3-4": [3, 7]})
	for bad: String in ["", "garbage", "GDK1", "GDK2|0.0.2=3/7", good + ",", good.replace("3/7", "8/7"), good.replace("3/7", "3/0"),
			good.replace("3/7", "-1/7"), good.replace("3/7", "3/x"), good.replace("0.0.2", "9.0.2"), good.replace("0.0.2", "1.0.2"),
			good + "," + good.substr(5), good.substr(0, good.length() - 2), "GDK1|0.0.2=3/7=1"]:
		t.eq(Contract.record_from_text(bad), {}, "broken (%s): an empty record" % bad)
	t.eq(Contract.record_from_text(ProfileStore.read("user://k3-test/no-such-file.txt")), {}, "a missing file: an empty record")
	var path := "user://k3-test/broken.txt"
	ProfileStore.store(path, "GDK1|this is not a record")
	t.eq(Contract.record_from_text(ProfileStore.read(path)), {}, "a broken file: an empty record")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_judging_beside_agrees_with_the_game(t: T) -> void:
	# The real contract is judged and settled by sim/run.gd itself and beside it by the bench; they agree, and every kind
	# settles as made, lost or void. Today's bots rarely finish a floor, so the trials here are given the floor's quota
	# at the start (quota_given): the crew walks back, calls and leaves, and the judging at a real departure is compared.
	var runs: Array = [[&"clinic", 2, false]]
	if not t.quick:
		runs.append([&"clinic", 3, true])
	for rr: Array in runs:
		# With the flag of RB1 off, as these crews were chosen: they are to come home, so that a made contract is judged.
		HostRules.test_off = ["resident_bursts"] as Array[String]
		var r := B.trial("k3-beside:%s" % rr[0], B.depth_of(rr[0], 1), rr[1], B.MEASURED_TEMPER, rr[2], true)
		HostRules.test_off = [] as Array[String]
		t.eq(str(r["end"]), "left", "%s: the crew left with the car: %s" % [rr, r])
		t.check(not bool(r["mismatch"]), "%s: the judge beside agrees with the game's own: %s" % [rr, r])
		if not rr[2]:
			t.eq(str(r["home"]), "made", "%s: everyone came home, so EVERYONE HOME is made by both judges: %s" % [rr, r])
		for k: StringName in ([&"stays"] if rr[2] else B.PLAIN_KINDS):
			t.check(str(r.get(String(k), "")) in ["made", "lost"], "%s %s settles: %s" % [rr, k, r])
		# The host's record counted the real contract at its judging: one judged, made as the game settled it.
		var real_kind: StringName = &"stays" if rr[2] else &"home"
		var key := Contract.record_key(rr[0], real_kind, rr[1], B.depth_of(rr[0], 1))
		t.eq(r.get("record", {}), {key: [1 if str(r[String(real_kind)]) == "made" else 0, 1]}, "%s: the run's record holds exactly that one judged contract" % [rr])
		t.note("%s: %s" % [rr, r])

## With RB1 as the rooms have it, over several floors and however they end: the judge beside agrees with the game's own.
func test_judging_beside_agrees_while_he_lunges(t: T) -> void:
	var left := 0
	var floors: Array = [2, 3, 1] if t.quick else range(8)
	for n: int in floors:
		var r := B.trial("k3-pair:%d" % n, B.depth_of(&"clinic", 1), 2, B.MEASURED_TEMPER, false, true)
		t.check(not bool(r["mismatch"]), "floor %d: both judges agree: %s" % [n, r])
		if str(r["end"]) == "left":
			left += 1
			for k: StringName in B.PLAIN_KINDS:
				t.check(str(r.get(String(k), "")) in ["made", "lost"], "floor %d, %s settles: %s" % [n, k, r])
	t.check(left >= 2, "a crew leaves with the car on %d of %d" % [left, floors.size()])

func test_a_day_of_contracts_never_passes_the_cap(t: T) -> void:
	# The lead's check: pay 2 and 9 for 1, made 10, 30, 60 and 90 in 100, every offer at the largest stake: a day never
	# banks more than its cap (what the tapes bank and terminal.net_cap of it).
	for n: int in [1, 2, 4, 8]:
		for pay: int in [2, 9]:
			for rate: float in [0.1, 0.3, 0.6, 0.9]:
				var r := B.day_sim(n, pay, rate, true, 100 if t.quick else 600)
				t.check(int(r["high"]) <= int(r["cap"]), "crew %d, pays %d, made %d in 100: highest %d, cap %d" % [n, pay, roundi(rate * 100), r["high"], r["cap"]])
				t.check(float(r["offers"]) > 0.0, "crew %d: contracts are offered" % n)
				if n == 4:
					t.note("crew 4, pays %d, made %d in 100: none %d, every offer %.0f (x%.2f), low %d, high %d, cap %d" % [pay, roundi(rate * 100), r["none"], r["mean"], float(r["mean"]) / float(r["none"]), r["low"], r["high"], r["cap"]])

func test_flag_off_changes_nothing(t: T) -> void:
	# The game's rooms started with terminal=0 (SHIP-ON: on by default since 30 Nov): the run has no terminal, so no
	# record is kept or written.
	HostRules.test_off = ["terminal"] as Array[String]
	var made := B.room_run("k3-off", 2, 2)
	var rules: HostRules = made[0]
	var s: Run.RunState = made[1]
	t.check(not rules.terminal and s.terminal == null, "a room's run has no terminal (the flag is off)")
	var kept := {"home:clinic:2": [1, 2]}
	t.check(is_same(Contract.record_after(s, kept), kept), "with it off the room's record is left exactly as it was")
	# The same run stepped with the shipped data and with a measured simulated table in its place: identical.
	var keep := Contract._data
	var a := _digest(rules, s, 300)
	var full := keep.duplicate(true)
	full["rates"] = B.synthetic_table()
	Contract._data = full
	var b := _digest(rules, s, 300)
	Contract._data = keep
	t.eq(b, a, "300 ticks of a room's run are the same whatever the data says")
	# A solo game with a save (net/local_room.gd) and the terminal off writes no record file.
	var room := LocalRoom.new()
	room.open_local("k3-off-solo", "Tester", true)
	room.solo_profile_path = "user://k3-test/off/solo.gds"
	room.start_run()
	for i in 200:
		room.poll(i * 0.05)
	t.check(not room.rules.terminal, "the solo run has no terminal")
	t.check(not FileAccess.file_exists(room.record_path()), "no record file written (%s)" % room.record_path())
	HostRules.test_off = [] as Array[String]
	room.leave()
	# SHIP-ON: with no terminal=0 the game's rooms switch it on.
	var on_made := B.room_run("k3-on", 2, 2)
	t.check((on_made[0] as HostRules).terminal, "with no terminal=0 a room's run has the terminal")
	for f: String in ["user://k3-test/off/solo.gds"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

static func _digest(rules: HostRules, s0: Run.RunState, ticks: int) -> String:
	var s := s0
	var crew := B.make_crew(&"careful")
	var text := ""
	for i in ticks:
		var r := rules.step(s, B.inputs(crew, s, B.DT), B.DT)
		s = r.state
		text += "%s|%d|" % [s.phase, r.events.size()]
		for p in s.players:
			text += "%.4f,%.4f,%s;" % [p.body.x, p.body.z, p.status]
	return text.sha256_text()
