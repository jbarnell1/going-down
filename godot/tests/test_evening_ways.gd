# BENCH1: the ways the whole evenings are played (tests/evening_bench.gd, tools/evening.gd). Proved:
#   1. a new crew plays a known evening to the very tick it was played to before there was a third way;
#   2. the third way, the new crew that reads the bands it passes, goes only to a bed that somebody had before their eyes: near,
#      in the middle of the view, nothing between; and before the first refused call no band is read in any other way;
#   3. Second Wind comes into an evening as a purchase does, is used when its owner is winded and wants to run, once a floor;
#      With it a new player who runs dry in a run without reason (a lapse) falls back to a walk, and runs on after the gasp;
#   4. a live setting given to an evening from its first second on is in force and leaves the floor as it was laid.
# Breaks: EVENING_BREAK=walls (beds are seen through walls and curtains): 2 goes red. EVENING_BREAK=breath (the bots' own tank, as
# before): 3 goes red.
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
