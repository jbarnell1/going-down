# What a crew owns by floor 6, in the bots' hands (tests/evening_kit.gd, tools/evening.gd outfit=own). Proved:
#   1. without the option an evening is played to the byte as it was before there was one: the numbers here were written down with the bench of
#      before (tick by tick: where everybody and the resident stand), and watching what the crew is exposed to changes nothing of it either;
#   2. every outfit is bought at the prison's windows by the game's own step, costs what the prices say, and is not more than was earned;
#      it is owned and in the hands as the floor begins, with a slot left for the flare;
#   3. Second Wind is pressed by whoever is winded with him after them, and not otherwise; the flashbulb is used in the dark with him near and
#      in view, and they face him; the salts at a friend who is down;
#   4. a toy thrown as a blow falls in the Arboretum draws him off, and he is watched as he is;
#   5. on the Reactor, where the bots stop asking for a run as they are winded, Second Wind is pressed all the same with one of the four after
#      them, and their tank is full again with the host's.
# Breaks, by KIT_BREAK: play (watching presses a key): 1 goes red. price (one thing more than was earned): 2. far (Second Wind and the
# flashbulb however far off he is): 3. blind (a toy is never thrown): 4. reactor (nothing is pressed there): 5.
extends RefCounted

const T = preload("res://tests/t.gd")
const Bench = preload("res://tests/evening_bench.gd")
const Kit = preload("res://tests/evening_kit.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Shop = preload("res://sim/shop.gd")
const Inventory = preload("res://sim/inventory.gd")

static func evening(seed: String, n: int, floor_: int, kind := "careful") -> Bench.Evening:
	Kit.test_break = OS.get_environment("KIT_BREAK")
	var g := Bench.Evening.new(seed, n, kind != "careful", true)
	g.floors_most = 1
	g.from_floor = floor_
	return g

static func close(g: Bench.Evening) -> void:
	g.quick.close()
	for b in g.bots:
		b.g = null
	g.bots.clear()
	Kit.test_break = ""

## Where everybody and the resident were, ten times a second, as one number.
static func track(g: Bench.Evening, seconds: float) -> int:
	var sum := 17
	g.begin()
	while g.now < seconds and g.step():
		if g.ticks % 2 != 0:
			continue
		var s := g.state()
		for p in s.players:
			sum = hash([sum, p.id, p.status, p.body.x, p.body.z, p.body.level])
		var him := Run.nearest_orderly(s, s.players[0].body)
		if him != null and him.body != null:
			sum = hash([sum, him.mode, him.body.x, him.body.z])
		sum = hash([sum, floori(s.floor_earned)])
	return sum

## With the flag of RB1 off, which came after these tracks were written down.
func test_without_it_nothing_is_changed(t: T) -> void:
	for x: Array in WAS:
		var g := evening(x[0], x[1], x[2], x[3])
		g.without = ["resident_bursts"]
		t.eq(track(g, 40.0), x[4], "%s, crew %d, floor %d, %s: as before there was an outfit" % [x[0], x[1], x[2], x[3]])
		t.check(not g.rows.is_empty() and not g.rows[0].has("kit"), "and nothing of it is written down")
		close(g)
		g = evening(x[0], x[1], x[2], x[3])
		g.without = ["resident_bursts"]
		g.watching = true
		t.eq(track(g, 40.0), x[4], "nor does watching change a step")
		t.check(g.rows[0].has("kit") and float(g.rows[0]["kit"]["pay"]["secs"]) > 25.0, "and what they are exposed to is written down")
		close(g)

## [seed, crew, floor, way, the track], with the engine's switches as the tests have them. Written down by orig_track.gd on commit 426e2b7.
const WAS := [["kit-0", 1, 5, "careful", 1246297964], ["kit-1", 2, 3, "new", 2173653145], ["kit-2", 4, 1, "new", 3864210493]]

## With RB1 as the rooms have it an evening is still the same twice over, and watching it changes no step.
func test_the_same_twice_while_he_lunges(t: T) -> void:
	for x: Array in WAS.slice(2) if t.quick else WAS:
		var sums := []
		for watching: bool in [false, true]:
			var g := evening(x[0], x[1], x[2], x[3])
			g.watching = watching
			sums.append(track(g, 40.0))
			t.check(g.state().resident_bursts, "it is on")
			close(g)
		t.eq(sums[1], sums[0], "%s: the same evening" % x[0])

func test_what_they_own_is_bought(t: T) -> void:
	var price := {"speed": 150, "toy": 150, "flash": 120, "salts": 180}
	for n: int in [1, 2, 4]:
		var g := evening("kit-0", n, 1)
		g.outfit = "own"
		g.begin()
		var s := g.state()
		var trades := 0
		for i in n:
			var id := "c%d" % (i + 1)
			var mine: Dictionary = Kit.OUTFITS[n]["each"][i]
			var a: Dictionary = g.kit.account[id]
			var cost := 0
			for k: String in mine["skills"]:
				cost += Shop.SHARE if Kit.NODE[k] in [0, 2, 4, 6] else 0
				trades += 0 if Kit.NODE[k] in [0, 2, 4, 6] else 1
				t.check(g.kit.owned(s, id, k), "crew %d: %s owns %s" % [n, id, k])
			var bag := Inventory.bag_of(s.bags, id)
			for k: String in mine["items"]:
				cost += int(price[k]) * int(mine["items"][k])
				t.eq(int(bag.totals().get(k, 0)), int(mine["items"][k]), "crew %d: %s has so many of %s in hand" % [n, id, k])
			t.eq(a["spent"], cost, "crew %d: %s paid what the prices say" % [n, id])
			t.eq(int(a["spent"]) + int(a["left"]), int(a["has"]), "out of what they had")
			t.check(cost <= int(Kit.OUTFITS[n]["has"]), "and that was enough")
			t.check(range(Inventory.SLOTS).any(func(k: int) -> bool: return bag.count(k) == 0), "a slot is free for the flare")
			t.eq((s.wallets[id] as Run.Upgrades.UpgradeState).credits, a["left"], "the rest is in the wallet")
		t.eq(trades, 1, "one trade skill for the crew: there are badges for one")
		close(g)

func _set_him(s: Run.RunState, at: Move.Body, off: float, target: String) -> void:
	s.orderly = s.orderly.copy()
	s.orderly.mode = &"hunting"
	s.orderly.target_id = target
	s.orderly.body = Move.Body.make(at.x + off, at.z, at.level, at.y)

func test_they_press_only_when_it_is_time(t: T) -> void:
	var g := evening("kit-0", 2, 1)
	g.outfit = "own"
	g.begin()
	while g.state().phase != &"away" and g.now < 60.0:
		g.step()
	for _k in 200:
		g.step()
	var s := g.state()
	var hp: Bench.Host.HostPlayer = g.host()._players["c1"]
	var b := g.bot_of("c1")
	var p := g.row("c1")
	for off: float in [14.0, 3.0]:
		_set_him(s, p.body, off, "c1")
		hp.stamina = Bench.Stamina.Stamina.make(0.0, true, hp.stamina.tank)
		hp.inv_pending = []
		b.runs = true
		b.dry_since = g.now - 0.6
		g._breath(s, b, hp)
		t.eq(hp.inv_pending.size() > 0, off <= Kit.CHASED, "winded with him %.0f m off" % off)
	_set_him(s, p.body, 3.0, "c2")
	hp.inv_pending = []
	g._breath(s, b, hp)
	t.eq(hp.inv_pending, [], "not when he is after somebody else")
	# The flashbulb: only in the dark (the careful), near, in view.
	var plain := s.plan
	for dark: bool in [false, true]:
		for off: float in [9.0, 1.5]:
			_set_him(s, p.body, off, "c1")
			s.blink = Run.BlinkState.new()
			s.blink.ends_at = s.t + 5.0 if dark else null
			g.kit._asks.clear()
			g.kit._tried.clear()
			g.kit._flash_until.clear()
			var way := g.kit._flash(s, b, p, g.kit.danger(s, p))
			t.eq(way != INF and g.kit._asks.has("c1"), dark and off < 5.0, "a flashbulb, dark %s, %.1f m off" % [dark, off])
			if way != INF:
				t.check(absf(angle_difference(way, -PI / 2.0)) < 0.01, "and they face him")
	s.blink = null
	t.check(plain == s.plan, "(one floor)")
	# The salts: c2 has them, c1 is down beside them, and he is near.
	var q := g.row("c2")
	q.body = Move.Body.make(p.body.x + 1.0, p.body.z, p.body.level, p.body.y)
	p.status = &"down"
	for off: float in [30.0, 6.0]:
		_set_him(s, p.body, off, "c2")
		g.kit._tried.clear()
		t.eq(g.kit._salts(s, g.bot_of("c2"), q) != null, off < 12.0, "salts with him %.0f m off" % off)
	close(g)

func test_a_toy_into_his_way_draws_him(t: T) -> void:
	var g := evening(DRAWN[0], 1, 5)
	g.outfit = "own"
	g.begin()
	var used := []
	while g.now < DRAWN[1] and g.step():
		if g.rows.is_empty() or not g.rows[0].has("kit"):
			continue
		used = (g.rows[0]["kit"]["uses"] as Array).filter(func(u: Dictionary) -> bool: return u["item"] == "toy")
		if not used.is_empty() and used[0]["drew"]:
			break
	if t.check(not used.is_empty(), "a toy is thrown"):
		t.eq(used[0]["stage"], "job", "at the job")
		t.check(used[0]["drew"] == true, "and he goes for it: %s" % [used[0]])
		t.check(g.state().garden.keeper.target.kind == &"toy", "(the Groundskeeper's own target)")
	close(g)

## A seed whose first blow is heard, and a second by which that toy has rattled.
const DRAWN := ["ev-0", 115.0]

func test_on_the_reactor_second_wind_is_pressed_too(t: T) -> void:
	var g := evening("ev-6", 2, 14, "new")
	g.outfit = "own"
	g.begin()
	var used := []
	while g.now < 150.0 and used.is_empty() and g.step():
		if not g.rows.is_empty() and g.rows[0].has("kit"):
			used = g.rows[0]["kit"]["uses"].filter(func(u: Dictionary) -> bool: return u["item"] == "second_wind")
	t.eq(used.size(), 1, "Second Wind is used on the Reactor")
	if not used.is_empty():
		t.check(used[0]["hunted"] and float(used[0]["gap"]) <= Kit.CHASED, "with one of the four after them and near")
		for _k in 4:
			g.step()
		t.check(not g._mind.stamina[used[0]["id"]].winded, "and they can run again")
	close(g)
