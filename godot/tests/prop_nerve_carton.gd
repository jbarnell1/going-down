extends RefCounted
# T21b: the nerve bar's open pieces, each with the bar's run flag (nerve_passive) on and off.
#   1. A found carton is drunk from the hand only while the bar is on: it takes Nerve.DRINK_SECONDS, then gives
#      Nerve.JUICE (up to FULL), once. With the bar off it is refused exactly as before and nothing changes.
#   2. The host: no sprint while drinking; the drink's end fills the tank and ends being winded.
#   3. The Playroom: the drink gives Nerve.JUICE_HEALTH health back.
#   4. In a blink or the blackout a catch is witnessed when any crewmate's lamp lights the victim, not only your own;
#      a beam that does not reach the victim does not count.
#   5. Through the network with 200 ms each way, a watcher's private reading drops 15 once for one catch and the
#      Shaken flag arrives on the watcher's screen only.
# Breaks proved red: see the report of T21b.

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Shop = preload("res://sim/shop.gd")
const Inventory = preload("res://sim/inventory.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Stamina = preload("res://sim/stamina.gd")
const Seek = preload("res://sim/seek.gd")
const Entity = preload("res://sim/entity.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Transport = preload("res://net/transport.gd")
const Protocol = preload("res://net/protocol.gd")
const PropCabinet = preload("res://tests/prop_cabinet.gd")
const PropShop = preload("res://tests/prop_shop.gd")
const PropShaken = preload("res://tests/prop_shaken.gd")

const Nerve = preload("res://sim/nerve.gd")

static func carton_run(seed: String, nerve: bool, start: float, depth := 1) -> Run.RunState:
	var s := PropShop.floor_run(seed, PropCabinet.ids_of(2), depth).copy()
	s.nerve_passive = nerve
	if nerve:
		s.nerve_readings = {"p0": start, "p1": 60.0}
	return PropShop.holding(s, "p0", "juice")

## Steps the run `secs` with nobody asking anything; returns [state, events].
static func idle(s0: Run.RunState, secs: float) -> Array:
	var s := s0
	var all: Array = []
	for _k in roundi(secs / PropCabinet.DT):
		var r := PropCabinet.tick(s, {})
		s = r.state
		all.append_array(r.events)
	return [s, all]

func test_carton_takes_a_second_then_gives_fifty_once(t: T) -> void:
	for start: float in [10.0, 70.0]:
		var s := carton_run("carton-%d" % int(start), true, start)
		var used := PropCabinet.tick(s, {}, {"p0": ["use", 0]})
		var still := PropCabinet.tick(s, {})
		var u := PropCabinet.of_type(used.events, "itemUsed")
		if not t.check(u.size() == 1 and str(u[0]["item"]) == "juice", "the carton is taken from the hand to drink (%s)" % str(used.events)):
			continue
		t.check(is_equal_approx(float(u[0]["until"]), used.state.t + Nerve.DRINK_SECONDS), "the drink lasts DRINK_SECONDS")
		t.check(Inventory.bag_of(used.state.bags, "p0").is_empty(), "the carton is gone from the hand")
		t.check(Shop.drinking_now(used.state.shop_state, "p0", used.state.t), "drinking now")
		var a: Run.RunState = used.state
		var b: Run.RunState = still.state
		var drank: Array[Dictionary] = []
		var before := 0.0
		for _k in 30:
			before = Run.nerve_of(a, "p0") - Run.nerve_of(b, "p0")
			var ra := PropCabinet.tick(a, {})
			b = PropCabinet.tick(b, {}).state
			a = ra.state
			drank = PropCabinet.of_type(ra.events, "drank")
			if not drank.is_empty():
				break
		if not t.check(drank.size() == 1, "one drank event"):
			continue
		t.check(absf(float(drank[0]["t"]) - float(u[0]["until"])) <= PropCabinet.DT + 1e-6, "it ends DRINK_SECONDS after it starts")
		t.check(absf(before) < 1e-6, "nothing is given while it is being drunk (diff %.4f)" % before)
		var got := Run.nerve_of(a, "p0") - Run.nerve_of(b, "p0")
		var want := minf(Nerve.JUICE, Nerve.FULL - Run.nerve_of(b, "p0"))
		t.check(absf(got - want) < 1e-6, "from %d: +%.3f against an undrunk twin (want %.3f)" % [int(start), got, want])
		t.check(Run.nerve_of(a, "p0") <= Nerve.FULL, "never above FULL")
		t.eq(Run.nerve_of(a, "p1"), Run.nerve_of(b, "p1"), "the crewmate's reading is untouched")
		var after := idle(a, 2.0)
		t.eq(PropCabinet.of_type(after[1], "drank").size(), 0, "given once only")

func test_bar_off_carton_is_refused_as_before(t: T) -> void:
	var s := carton_run("carton-off", false, 0.0)
	var r := PropCabinet.tick(s, {}, {"p0": ["use", 0]})
	var w := PropCabinet.of_type(r.events, "invRefused")
	t.check(w.size() == 1 and str(w[0]["why"]) == "unusable", "refused, unusable (%s)" % str(w))
	t.eq(Inventory.bag_of(r.state.bags, "p0").totals(), {"juice": 1}, "the carton stays in the hand")
	t.check((r.state.shop_state as Shop.ShopState).drinking.is_empty(), "no drink starts")
	t.check(r.state.nerve_readings.is_empty(), "no reading exists")
	var later := idle(r.state, 2.0)
	t.eq(PropCabinet.of_type(later[1], "drank").size(), 0, "nothing is drunk")

func test_host_no_sprint_while_drinking_then_a_full_tank(t: T) -> void:
	var ids := PropCabinet.ids_of(1)
	for drinking: bool in [true, false]:
		var net := Transport.MemoryNetwork.new("carton-host")
		var rules := HostRules.new(false, 1, Places.FULL, false, false, false, false, false, false, false, false, false, false, false, false, false, true, false, false, true)
		var host := Host.new(net.connect_peer("host"), "carton-host", ids, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
		var st := host.state.copy()
		st.nerve_passive = true
		var sh := (st.shop_state as Shop.ShopState).copy()
		sh.drinking = {"p0": st.t + 5.0} if drinking else {}
		st.shop_state = sh
		host.state = st
		var hp := Host.HostPlayer.new()
		hp.id = "p0"
		hp.stamina = Stamina.fresh_stamina(Run.sprint_seconds(st))
		var b: Move.Body = st.players[0].body
		hp.claim = b
		hp.last_ct = 0.0
		var nb := Move.Body.make(b.x + 0.3, b.z, b.level, b.y)
		host._step_gait(hp, {"ct": 0.05, "body": nb, "gait": "sprint", "raised": false})
		t.eq(hp.gait, "walk" if drinking else "sprint", "asked to sprint while drinking %s" % drinking)
	# The drink's end on the host: a winded tank comes back full.
	var net2 := Transport.MemoryNetwork.new("carton-host2")
	var rules2 := HostRules.new(false, 1, Places.FULL, false, false, false, false, false, false, false, false, false, false, false, false, false, true, false, false, true)
	var host2 := Host.new(net2.connect_peer("host"), "carton-host2", ids, 0.0, Callable(rules2, "prepare"), Callable(rules2, "step"))
	var hp2 := Host.HostPlayer.new()
	hp2.id = "p0"
	hp2.stamina = Stamina.Stamina.make(0.0, true, 5.0)
	host2._players["p0"] = hp2
	host2._drank("p0")
	t.check(hp2.stamina.level == 1.0 and not hp2.stamina.winded, "drank: full and not winded (%.2f %s)" % [hp2.stamina.level, hp2.stamina.winded])

func test_playroom_carton_gives_forty_health(t: T) -> void:
	var s := Run.create_run("carton-playroom", ["A", "B"], [Places.PLAYROOM])
	s.nerve_passive = true
	Run._sync_seek(s)
	var sp := Seek.player_of(s.seek, "A")
	if not t.check(sp != null, "the Playroom knows the player"):
		return
	sp.health = 30.0
	Run._seek_juice(s, "A")
	t.eq(Seek.player_of(s.seek, "A").health, 30.0 + Nerve.JUICE_HEALTH, "+40 health")
	Run._seek_juice(s, "A")
	Run._seek_juice(s, "A")
	t.eq(Seek.player_of(s.seek, "A").health, Seek.HEALTH_MAX, "never above the most")

## A blackout run with three players: A watches, B is caught, C holds the only lit lamp.
static func _blackout(seed: String) -> Run.RunState:
	var s := Run.create_run(seed, ["A", "B", "C"])
	s.nerve_passive = true
	s.phase = &"away"
	s.seek_off = true
	return s

func test_any_crewmates_lamp_counts_in_the_dark(t: T) -> void:
	var s := _blackout("carton-lamp")
	var pair := PropShaken._pair(s, false)
	if not t.check(pair.size() == 2, "an open line on the seeded plan"):
		return
	var ok := false
	s.players[0].body = pair[0]
	s.players[1].body = pair[1]
	s.players[2].body = pair[0]
	for p in s.players:
		p.aboard = false
	var yaw := Entity.yaw_toward(pair[1].x - pair[0].x, pair[1].z - pair[0].z)
	var ia := Run.PlayerInput.make("A", pair[0], 1.65, yaw, 0.0, 90.0, 70.0)
	var ib := Run.PlayerInput.make("B", pair[1], 1.65, yaw, 0.0, 90.0, 70.0)
	var ic := Run.PlayerInput.make("C", pair[0], 1.65, yaw, 0.0, 90.0, 70.0)
	var away := Run.PlayerInput.make("C", pair[0], 1.65, yaw + PI, 0.0, 90.0, 70.0)
	_set_lamps(s, {"A": false, "B": false, "C": true})
	if not _force_dark(s):
		t.check(false, "could not make the floor blink for the test")
		return
	t.check(Run.blinking(s), "the floor is dark")
	ok = Run._catch_in_view(s, s.players[0], ia, s.players[1], {"A": ia, "B": ib, "C": ic})
	t.check(ok, "my lamp is off, a crewmate's lamp lights the catch: it counts")
	t.check(not Run._catch_in_view(s, s.players[0], ia, s.players[1], {"A": ia, "B": ib, "C": away}), "the crewmate's beam points away: it does not count")
	_set_lamps(s, {"A": false, "B": false, "C": false})
	t.check(not Run._catch_in_view(s, s.players[0], ia, s.players[1], {"A": ia, "B": ib, "C": ic}), "no lamp lit: it does not count")
	_set_lamps(s, {"A": true, "B": false, "C": false})
	t.check(Run._catch_in_view(s, s.players[0], ia, s.players[1], {"A": ia, "B": ib, "C": ic}), "my own lamp still counts")
	# The whole step: A's reading drops 15 once under C's lamp.
	_set_lamps(s, {"A": false, "B": false, "C": true})
	s.nerve_readings = {"A": 50.0, "B": 50.0, "C": 50.0}
	var after := s.copy()
	Run._step_nerve(s, after, {"A": ia, "B": ib, "C": ic}, 0.0, [{"type": "caught", "t": s.t, "playerId": "B"}])
	t.eq(Run.nerve_of(after, "A"), 50.0 - Nerve.WITNESSED_CATCH, "the watcher loses 15 under a crewmate's lamp")

static func _set_lamps(s: Run.RunState, on: Dictionary) -> void:
	var lamps := s.lamps.duplicate(true)
	for id: String in on:
		var row: Dictionary = (lamps.get(id, {}) as Dictionary).duplicate()
		row["on"] = on[id]
		lamps[id] = row
	s.lamps = lamps

## Makes the run's floor dark (the blackout) for the test, the way the rules read it.
static func _force_dark(s: Run.RunState) -> bool:
	s.blink = Run.BlinkState.new()
	s.blink.announced = true
	s.blink.at = s.t
	s.blink.len = 30.0
	s.blink.ends_at = s.t + 30.0
	return Run.blinking(s)

func test_private_reading_and_shaken_reach_only_the_owner_with_200ms(t: T) -> void:
	const Harness = preload("res://tests/net_harness.gd")
	const Hud = preload("res://client/hud.gd")
	var cfg := Harness.zero()
	cfg.delay_min = 0.2
	cfg.delay_max = 0.2
	var h := Harness.new("nerve-200ms", 1, cfg)
	for pair: Array in [["host", "p0"], ["p0", "host"]]:
		h.net.set_link(pair[0], pair[1], Transport.LinkConfig.make(0.2))
	h.run(3.0)
	var st := h.host.state.copy()
	st.nerve_passive = true
	st.nerve_readings = {"p0": 20.0, "p1": 80.0}
	h.host.state = st
	if not t.check(Run.shows_nerve(h.host.state), "the bar shows on this floor"):
		return
	var c0: Variant = h.machines[0].client
	var c1: Variant = h.machines[1].client
	h.run(3.0 + 0.15)
	var early: Variant = c0.latest.get("nerve") if c0.latest is Dictionary else null
	t.check(early == null, "200 ms away: the screen has not been told yet (%s)" % str(early))
	h.run(3.0 + 0.6)
	var n0: Variant = c0.latest.get("nerve")
	var n1: Variant = c1.latest.get("nerve")
	if not t.check(n0 is Array and n1 is Array, "each screen has its own reading (%s, %s)" % [str(n0), str(n1)]):
		return
	t.check(float(n0[0]) < Nerve.SHAKEN_BELOW and float(n0[6]) == 1.0, "p0 is shaken on p0's screen (%s)" % str(n0))
	t.check(float(n1[0]) > 70.0 and float(n1[6]) == 0.0, "p1 is calm on p1's screen and never sees p0's reading (%s)" % str(n1))
	var hud := Hud.new()
	hud.nerve = n0
	var lines := hud.visible_lines(40000)
	t.check(lines.has(Hud.NERVE_HINT) and hud.nerve_shaken(), "the shaken screen says what steadies you (%s)" % str(lines))
	hud.nerve = n1
	t.check(not hud.visible_lines(40000).has(Hud.NERVE_HINT), "a calm screen has no hint")
	hud.free()

func test_bar_and_hint_stay_clear_of_a_long_caption(t: T) -> void:
	const Hud = preload("res://client/hud.gd")
	for sz: Vector2 in [Vector2(640, 360), Vector2(1280, 720), Vector2(1920, 1080)]:
		var hud := Hud.new()
		hud.size = sz
		hud.nerve = [18.0, -3.0, -2.0, -1.0, 1.0, -15.0, 1.0]
		hud.subtitle = "OFF WE GO! THE CAR CANNOT WAIT ON AN OCCUPIED FLOOR. YOU UNDERSTAND. AND MIND THE DOORS ON YOUR WAY OUT."
		var px := hud._scale()
		var box := hud.nerve_box(px)
		t.check(not box.intersects(hud.subtitle_rect()), "%s: the shaken block %s is clear of the caption %s" % [sz, box, hud.subtitle_rect()])
		t.check(box.position.y >= 0.0 and box.position.x >= 0.0, "%s: still on the screen" % sz)
		hud.subtitle = ""
		t.check(hud.nerve_box(px).position.y >= box.position.y, "%s: without a caption it sits at its own place" % sz)
		hud.free()

func test_carton_in_hand_says_how_to_drink_and_fits(t: T) -> void:
	const InvView = preload("res://client/inventory_view.gd")
	for sz: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var v := InvView.new()
		v.size = sz
		v.demo_slots = [["juice", 1], ["", 0], ["", 0], ["", 0]]
		v.demo_sel = 0
		v.can_drink = false
		t.check(not v.held_line().contains("DRINK"), "%s: bar off: no drink key" % sz)
		v.can_drink = true
		t.check(v.held_line().ends_with("CLICK: DRINK"), "%s: bar on: the key to drink (%s)" % [sz, v.held_line()])
		t.check(v.held_line_end() <= sz.x, "%s: the line ends on the screen (%.0f)" % [sz, v.held_line_end()])
		v.free()
