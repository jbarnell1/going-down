# The ways the whole evenings are played (tests/evening_bench.gd, tools/evening.gd). Proved:
#   1. a new crew plays a known evening to the very tick it was played to before there was a third way (asked for as it was then:
#      `breath` off);
#   2. the third way, the new crew that reads the bands it passes, goes only to a bed that somebody had before their eyes: near,
#      in the middle of the view, nothing between; and before the first refused call no band is read in any other way;
#   3. Second Wind comes into an evening as a purchase does, is used when its owner is winded and wants to run, once a floor.
#      With it a new player who runs dry in a run without reason (a lapse) falls back to a walk, and runs on after the gasp.
#      Kept for an escape it is not used while its owner earns. The trial of an escape is one evening up to its moment,
#      with Second Wind and without;
#   4. a live setting given to an evening from its first second on is in force and leaves the floor as it was laid;
#   5. the crew that shares the Clinic's work earns and reads bands at once, and no two of it go for one bed;
#   6. while the pay is open one friend at most is on the way to somebody who is down, and with `help` "all" several are. Until the
#      first down that changes nothing, and each down is written down with who reached them after how long.
# Breaks, by EVENING_BREAK: walls (beds are seen through walls and curtains): 2 goes red. breath (the bots' own tank, as before),
# saved (kept for nothing) and kept (never near enough): one of 3 each. both (nobody minds who is at a bed): 5. help (the nearest goes alone after all): 6.
extends RefCounted

const T = preload("res://tests/t.gd")
const Bench = preload("res://tests/evening_bench.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Beds = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Reach = preload("res://sim/dangers/reach.gd")
const Assignment = preload("res://sim/assignment.gd")
const HostRules = preload("res://net/host_rules.gd")

## An evening's first seconds need none of the home server's switches but these are read from the command line: as they come.
static func evening(seed: String, n: int, kind := "new") -> Bench.Evening:
	Bench.Passing.through_walls = OS.get_environment("EVENING_BREAK") == "walls"
	var g := Bench.Evening.new(seed, n, kind != "careful", true)
	g.eyes = kind == "passing"
	g.floors_most = 1
	# With the flag of RB1 off: these evenings were written down before the Orderly rushed and lunged, and ask how the bots play.
	if OS.get_environment("EVENING_BREAK") != "bursts":
		g.without = ["resident_bursts"]
	return g

static func close(g: Bench.Evening) -> void:
	g.quick.close()
	for b in g.bots:
		b.g = null
	g.bots.clear()
	Bench.Passing.through_walls = false

func _seen_there(s: Run.RunState, at: Move.Body, yaw: float, rec: Dictionary) -> String:
	if int(rec["level"]) != at.level:
		return "it is on the other storey"
	var why := "nothing of it is near"
	var eye := Vector3(at.x, at.y + 1.65, at.z)
	for part: Vector3 in [Vector3(0.0, 1.2, Bay.DEEP + 0.1), Vector3(Bay.HALF + 0.1, 1.2, 1.2), Vector3(-Bay.HALF - 0.1, 1.2, 1.2)]:
		var q := Beds.point_of(rec, part)
		if Vector2(q.x - at.x, q.z - at.z).length() > 7.01:
			continue
		var to := (q - eye) * Vector3(1, 0, 1)
		if rad_to_deg(Vector3(-sin(yaw), 0, -cos(yaw)).angle_to(to)) > 45.5:
			why = "it is beside or behind them"
		elif Reach.walled(s.plan, [], q, eye):
			why = "there is a wall between"
		else:
			return ""
	return why

func test_the_new_crew_plays_as_it_always_did(t: T) -> void:
	var g := evening("way-8", 1)
	g.breath = false   # As it was played when this was written down.
	g.begin()
	while float((g.row_now.get("more", {}) as Dictionary).get("refused_at", -1.0)) < 0.0 and g.now < 220.0 and g.step():
		pass
	t.check(not g.rows.is_empty(), "a floor was played")
	if not g.rows.is_empty():
		var r: Dictionary = g.rows[0]
		t.eq(r["place"], "clinic", "it is the first Clinic")
		t.eq("%.2f %.1f %d %d" % [r["pay"], r["more"]["refused_at"], r["refused"], r["caught"]], PLAYED, "the pay's second, the refused call's, and nobody caught")
		t.eq(r["more"]["passes"], {}, "and nobody looked out for beds")
	close(g)

## As a run without the home server's switches has it (the tests' engine is started without them).
const PLAYED := "150.55 156.2 1 0"

## With RB1 as the rooms have it: careful crews still earn the floor's pay, call the lift and leave with it. One crew may fail: on
## rb-0 one of four walks to somebody who is out and lies at his feet, again and again, while the others hold him with their eyes.
func test_careful_crews_play_a_floor_to_its_end_while_he_lunges(t: T) -> void:
	var done := 0
	var floors: Array = [["rb-0", 2], ["rb-1", 4], ["rb-1", 2]]
	if not t.quick:
		floors.append_array([["rb-2", 2], ["rb-3", 2], ["rb-0", 4], ["rb-2", 4]])
	for x: Array in floors:
		if done >= floors.size() - 1:
			break
		var g := evening(x[0], x[1], "careful")
		g.without.clear()
		g.begin()
		t.check(g.state().resident_bursts, "it is on")
		while g.ended == "" and g.now < 900.0 and g.step():
			pass
		var r: Dictionary = g.rows[0]
		done += 1 if float(r["pay"]) >= 0.0 and float(r["left"]) >= 0.0 else 0
		t.note("%s, %d of them: paid at %.0f s, left at %.0f s, %d caught" % [x[0], x[1], r["pay"], r["left"], r["caught"]])
		close(g)
	t.check(done >= floors.size() - 1, "%d crews left with their pay, %d of %d must" % [done, floors.size() - 1, floors.size()])

func test_a_band_is_read_only_by_somebody_who_saw_the_bed(t: T) -> void:
	var gone := 0
	var read := 0
	for seed: String in SEEDS:
		var g := evening(seed, 4, "passing")
		g.begin()
		var at := {}
		while g.now < 70.0:
			var s := g.state()
			var eyes := {}
			for b: Bench.Player in g.bots:
				eyes[b.id] = [g.row(b.id).body, b.yaw]
			var marks := _marks(s)
			var refused := int(g.row_now.get("refused", 0)) > 0
			if refused or not g.step():
				break
			for b: Bench.Player in g.bots:
				var bed: int = b.passing.bed if b.passing != null else -1
				if bed >= 0 and bed != int(at.get(b.id, -1)):
					gone += 1
					var why := _seen_there(s, eyes[b.id][0], eyes[b.id][1], _bed(s, bed))
					t.check(why == "", "%s: %s went to bed %d at second %.1f, but %s" % [seed, b.id, bed, g.now, why])
				if bed >= 0:
					at[b.id] = bed
			var after := _marks(g.state())
			for n: int in after:
				if after[n] != marks.get(n, 0):
					read += 1
					t.check(n in at.values(), "%s: bed %d was read and nobody had gone to it" % [seed, n])
		close(g)
	t.check(gone >= 2 and read >= 1, "beds were gone to (%d) and bands read (%d)" % [gone, read])

## Seeds in which the crew passes beds early.
const SEEDS: Array[String] = ["way-0"]

static func _bed(s: Run.RunState, plate: int) -> Dictionary:
	for b: Dictionary in Assignment.of_floor(s.dangers).get("beds", []):
		if int(b["n"][Beds.PLATE]) == plate:
			return b
	return {}

static func _marks(s: Run.RunState) -> Dictionary:
	var out := {}
	if s.dangers != null:
		for b: Dictionary in Assignment.of_floor(s.dangers).get("beds", []):
			out[int(b["n"][Beds.PLATE])] = int(b["n"][Beds.MARK])
	return out

func test_second_wind_is_bought_and_used_once_a_floor(t: T) -> void:
	var g := evening("ev-1", 2)
	g.wind = "one"
	g.begin()
	var s := g.state()
	t.eq((s.wallets["c1"] as Run.Upgrades.UpgradeState).owned, ["second_wind"], "the first player owns it")
	t.eq((s.wallets["c1"] as Run.Upgrades.UpgradeState).credits, 0, "and paid the share for it")
	t.check(not s.wallets.has("c2") or (s.wallets["c2"] as Run.Upgrades.UpgradeState).owned.is_empty(), "the second does not")
	g.step()
	while g.state().phase != &"away" and g.now < 60.0:
		g.step()
	var gasps: Array = g.row_now["more"]["gasps"]
	for id: String in ["c2", "c1", "c1"]:
		var hp: Bench.Host.HostPlayer = g.host()._players[id]
		var b := g.bot_of(id)
		hp.stamina = Bench.Stamina.Stamina.make(0.0, true, hp.stamina.tank)
		b.runs = true
		b.dry_since = g.now - 0.6
		g._breath(g.state(), b, hp)
		g.quick._step(g.now + 1.0)
		g._watch()
		g.now += 1.0
		if id == "c2":
			t.eq(gasps.size(), 0, "who does not own it stays winded")
		else:
			t.eq(gasps.size(), 1, "its owner has it once on this floor")
	t.check(gasps.size() == 1 and gasps[0]["id"] == "c1", "and it is written down")
	close(g)

func test_who_is_winded_walks_until_the_second_wind(t: T) -> void:
	var fast := {}
	for wind: String in ["", "one"]:
		var g := evening("way-8", 1)
		g.breath = OS.get_environment("EVENING_BREAK") != "breath"
		g.wind = wind
		g.begin()
		if OS.get_environment("EVENING_BREAK") == "breath":
			g.breath = false
		var went := 0.0
		var dry := -1.0
		while g.now < 160.0 and (dry < 0.0 or g.now < dry + 1.5):
			var at: Move.Body = g.row("c1").body
			if not g.step():
				break
			if dry < 0.0 and not g.row_now.is_empty() and not (g.row_now["more"]["winded"] as Array).is_empty():
				dry = g.now
			elif dry >= 0.0 and g.now > dry + 0.65 and (g.bots[0] as Bench.Player).runs:
				var to: Move.Body = g.row("c1").body
				went = maxf(went, Vector2(to.x - at.x, to.z - at.z).length() / Bench.DT)
		t.check(dry > 0.0, "somebody is winded while they want to run")
		fast[wind] = snappedf(went, 0.1)
		close(g)
	t.check(fast[""] > 0.0 and fast[""] <= 3.1, "winded they walk (%s m/s)" % fast[""])
	t.check(fast["one"] >= 4.0, "and with Second Wind they run on (%s m/s)" % fast["one"])

func test_kept_for_an_escape_it_is_not_used_while_earning(t: T) -> void:
	var g := evening("way-8", 1)
	g.wind = "one"
	g.wind_saved = 0.0 if OS.get_environment("EVENING_BREAK") == "saved" else 10.0
	g.begin()
	var winded := 0
	while g.now < 160.0 and g.step():
		winded = (g.row_now["more"]["winded"] as Array).size() if not g.row_now.is_empty() else 0
		if winded > 0 and g.host()._players["c1"].stamina.winded == false:
			break
	t.check(winded > 0, "its owner is winded while earning")
	t.eq((g.rows[0]["more"]["gasps"] as Array).size(), 0, "and does not press")
	# The same player, not earning: with him far off it stays kept, with him near and hunting it is used.
	var s := g.state()
	var hp: Bench.Host.HostPlayer = g.host()._players["c1"]
	var b := g.bot_of("c1")
	for off: float in [14.0, 6.0]:
		s.orderly = s.orderly.copy()
		s.orderly.mode = &"hunting"
		s.orderly.body = Move.Body.make(b.body.x + off, b.body.z, b.body.level, b.body.y)
		hp.stamina = Bench.Stamina.Stamina.make(0.0, true, hp.stamina.tank)
		hp.inv_pending = []
		b.runs = true
		b.dry_since = g.now - 0.6
		g._breath(s, b, hp)
		t.eq(hp.inv_pending.size() > 0, off < 10.0, "with him %.0f m off" % off)
	close(g)

func test_the_trial_of_an_escape_is_the_same_evening_up_to_its_moment(t: T) -> void:
	var at: Array = []
	var gasps: Array = []
	var fast: Array = []
	for wind: String in ["", "one"]:
		var g := evening("way-1", 2)
		g.from_floor = 5
		g.escape = 8.0
		g.wind = wind
		g.wind_saved = 3.0 if OS.get_environment("EVENING_BREAK") == "kept" else 12.0
		g.begin()
		var most := 0.0
		var from: Move.Body = null
		while g.now < 240.0 and g.step():
			var to: Move.Body = g.row("c1").body
			var since := g.now - float(g.rows[0]["opened"]) - float(g.rows[0]["more"].get("escape", {}).get("t", INF)) if not g.rows.is_empty() else -1.0
			if since > 0.7 and since < 2.0 and g.row("c1").status == &"ok":
				most = maxf(most, Vector2(to.x - from.x, to.z - from.z).length() / Bench.DT)
			from = to
		fast.append(snappedf(most, 0.1))
		t.eq(g.ended, "the escape is over", "it ends by itself")
		var m: Dictionary = g.rows[0]["more"]
		var e: Dictionary = m.get("escape", {})
		at.append([e.get("t"), e.get("gap"), e.get("x"), e.get("z")])
		gasps.append(m["gasps"])
		t.check((m["winded"] as Array).any(func(w: Array) -> bool: return w[1] == "c1" and absf(float(w[0]) - float(e.get("t", -9.0))) < 0.11), "the first player is winded there and wants to run")
		close(g)
	t.check(at[0] == at[1] and at[0][0] != null, "one moment for both: %s" % [at])
	t.check(fast[0] > 1.0 and fast[0] <= 3.1 and fast[1] >= 4.5, "winded they get away at a walk, and at a run with it: %s m/s" % [fast])
	t.eq((gasps[0] as Array).size(), 0, "nobody gasps without Second Wind")
	if t.eq((gasps[1] as Array).size(), 1, "its owner does once"):
		t.check(absf(float(gasps[1][0]["t"]) - float(at[1][0]) - 0.5) < 0.2, "half a second after")
		t.check(bool(gasps[1][0]["drew"]), "and the Groundskeeper within its hearing goes for that")

func test_who_share_the_work_do_both_at_once_and_mind_each_other(t: T) -> void:
	Bench.Sharer.minds_others = OS.get_environment("EVENING_BREAK") != "both"
	var g := evening("way-5", 4)
	g.share = true
	g.begin()
	var both := 0
	var earning := {}
	var read := 0
	while g.now < 135.0 and g.step():
		var s := g.state()
		if s.phase != &"away" or Run.quota_reached(s):
			continue
		var to: Array[String] = []
		for b: Bench.Player in g.bots:
			if not g.at_beds.has(b.id):
				earning[b.id] = true
			elif b.worker != null and b.worker.goal_key.begins_with("read") and int(_bed(s, b.worker.goal_key.trim_prefix("read").to_int())["n"][Beds.MARK]) == Beds.UNREAD and g.row(b.id).status == &"ok":
				t.check(not b.worker.goal_key in to, "second %.1f: two are for %s" % [g.now, b.worker.goal_key])
				to.append(b.worker.goal_key)
		both += 1 if to.size() == 2 else 0
		read = _marks(s).values().filter(func(m: int) -> bool: return m != Beds.UNREAD).size()
	t.check(both > 100, "two beds are gone for at once (%d ticks)" % both)
	t.check(read >= 1, "bands are read (%d) while the pay is open" % read)
	t.check(earning.has("c1") and earning.has("c2"), "and the first two earn")
	t.eq(int(g.rows[0]["refused"]), 0, "without a call at the lift")
	# Two who stand on one spot, with the nearest bed the same for both.
	var one := Bench.Sharer.new()
	var other := Bench.Sharer.new()
	var at := g.row("c3").body
	one.on_beds(g.state(), at, [], false, Bench.DT)
	other.on_beds(g.state(), at, [one.goal_key.trim_prefix("read").to_int()], false, Bench.DT)
	t.check(one.goal_key.begins_with("read") and other.goal_key.begins_with("read") and one.goal_key != other.goal_key, "side by side they go for two beds (%s, %s)" % [one.goal_key, other.goal_key])
	close(g)
	Bench.Sharer.minds_others = true

func test_who_goes_to_a_friend_who_is_down(t: T) -> void:
	Bench.Evening.only_nearest = OS.get_environment("EVENING_BREAK") == "help"
	var most := {}
	var first := {}
	for help: String in ["", "all"]:
		var g := evening(DOWN[0], 4)
		g.help = help
		g.begin()
		var at_once := 0
		while g.now < DOWN[1] and not _first_is_over(g) and g.step():
			at_once = maxi(at_once, g.aiding.size())
		var downs: Array = g.rows[0]["more"]["downs"]
		t.check(g.row_now["pay"] < 0.0, "the pay is still open")
		if t.check(not downs.is_empty(), "somebody goes down (%s)" % help):
			var d: Dictionary = downs[0]
			first[help] = [d["t"], d["id"], d["at"], d["others"].map(func(o: Array) -> float: return o[2])]
			most[help] = d["most"]
			t.check(float(d["reached"]) > float(d["t"]) and d["reached_by"] != "" and d["reached_by"] != d["id"], "a friend reaches them: %s" % [d])
			t.check(d["end"] == "up" and float(d["up"]) >= float(d["reached"]) + 2.9 and d["up_by"] != "", "and has them on their feet after holding F")
			t.check(at_once <= 1 if help == "" else at_once >= 2, "on their way by the way of after the pay: %d (%s)" % [at_once, help])
		close(g)
	Bench.Evening.only_nearest = false
	t.check(first.size() == 2 and first[""] == first["all"], "both are one evening up to the first down: %s" % [first])
	t.check(int(most.get("", 9)) == 1 and int(most.get("all", 0)) >= 2, "one goes, or everybody near: %s" % [most])

static func _first_is_over(g: Bench.Evening) -> bool:
	return not g.rows.is_empty() and not (g.rows[0]["more"]["downs"] as Array).is_empty() and g.rows[0]["more"]["downs"][0]["end"] != ""

## A seed in which somebody goes down early, with the others about, and the second by which they are up again.
const DOWN := ["way-6", 62.0]

func test_a_setting_is_in_force_and_the_floor_stays(t: T) -> void:
	var laid: Array = []
	var warm: Array = []
	for tune: Dictionary in [{}, {&"danger.signatures.warm": 3.0}]:
		var g := evening("ev-3", 1, "careful")
		g.from_floor = 3
		g.tune = tune
		g.tune_from = 1.0
		g.begin()
		while g.now < 3.0:
			g.step()
		var job := Assignment.of_floor(g.state().dangers)
		if t.eq(job.get("job", &""), &"signatures", "floor 3 is the Annex with its two desks"):
			laid.append(g.rows[0]["more"]["desk"]["at"])
			warm.append(float(job["two"]["n"][0]))
		close(g)
	t.eq(warm, [6.0, 3.0], "alone the second desk warms in 6 s, and in 3 s where that was asked for")
	t.check(laid.size() == 2 and laid[0] == laid[1] and not (laid[0] as Array).is_empty(), "the desks and the blotter stand where they stood: %s" % [laid])
