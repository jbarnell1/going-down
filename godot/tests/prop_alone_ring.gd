# ALONE1 (sim/run.gd down_alone, with_alone_ring; the live setting down.ring_alone): who plays alone lies on the floor for ten
# seconds before they are out, because nobody can help. The owner, 1 Jan: "10 seconds when nobody can help".
#   1. Alone: out 10 s after going down, whatever put them down, and the Orderly stays bent over them for all of it.
#   2. With a crew it is 30 s: a friend who is up, out, without a connection, left behind or out of the game changes nothing.
#   3. Nothing a lone player owns gets them up, Second Wind neither, whether it is used here or not: so it is ten for them too.
#   4. The host can tune it, and it is never longer than the crew's. What is stamped as they go down holds.
#   5. The ring on the screen is the host's own time.
#   6. Off: 30 s, and the new number is never read. The rooms ask for it unless started with alone_ring=0. Practice is as it was.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Day = preload("res://sim/day.gd")
const Inventory = preload("res://sim/inventory.gd")
const Stamina = preload("res://sim/stamina.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Transport = preload("res://net/transport.gd")
const DownView = preload("res://client/down_view.gd")
const Ring = preload("res://tests/prop_down_ring.gd")
const PropCarton = preload("res://tests/prop_nerve_carton.gd")
const PropWind = preload("res://tests/prop_second_wind.gd")

const DT := 0.05
## The owner's two numbers, restated.
const ALONE := 10.0
const CREW := 30.0
const KEY := &"down.ring_alone"

static func _run(seed: String, n := 1, on := true) -> Run.RunState:
	var ids: Array[String] = []
	for i in n:
		ids.append("p%d" % i)
	var s := Run.with_down_ring(Run.create_run(seed, ids, [], false, false, true))
	return Run.with_alone_ring(s) if on else s

## Player 0 caught by the Orderly and left there, in the run's own steps.
func _lies(t: T, want: float, given: Dictionary, on: bool, friend: String, what: String) -> void:
	var hits := 0
	for i in (2 if t.quick else 6):
		var got := Ring.down_and_out("dr1-down-%d" % i, true, given, on, friend)
		if got[0] < 0.0:
			continue
		hits += 1
		t.check(absf(got[1] - got[0] - want) < 1e-6, "%s, %d: %.2f s on the floor (want %.0f)" % [what, i, got[1] - got[0], want])
		t.check(got[2] >= got[1] - 1e-6 and got[2] < got[1] + DT + 1e-6, "%s, %d: out at %.2f, as told (%.2f)" % [what, i, got[2], got[1]])
		t.check(got[4] > 0.0 and got[3] >= got[4] - 1.0, "%s, %d: he stays bent over them (%d of %d ticks)" % [what, i, int(got[3]), int(got[4])])
	t.check(hits > 0, "%s: somebody was caught" % what)

# --- 1, 2 ------------------------------------------------------------------------------------------------------------

func test_alone_ten_seconds(t: T) -> void:
	_lies(t, ALONE, {}, true, "", "alone")
	for by: StringName in [&"catch", &"health", &"danger", &"fall"]:
		var s := _run("al-by")
		var events: Array[Dictionary] = []
		Run._go_down(s, s.players, 0, 5.0, by, events)
		t.eq([(s.down["p0"] as Run.Downed).until, events[0]["until"]], [5.0 + ALONE, 5.0 + ALONE], "down by %s" % by)

func test_a_crew_keeps_its_thirty(t: T) -> void:
	for friend: String in ["ok", "down", "out", "away", "left behind", "gone"]:
		_lies(t, CREW, {}, true, friend, "the friend is %s" % friend)

func test_who_is_alone(t: T) -> void:
	t.check(Run.down_alone(_run("al-who")), "one player")
	t.check(not Run.down_alone(_run("al-who", 2)), "two")
	# One is left of the crew that came down this morning; the next morning begins with one.
	var s := _run("al-who")
	s.day_state = Day.morning(Day.start_night(), 2)
	t.eq([Run.down_alone(s), Run.down_time(s)], [false, CREW], "left over from a crew of two")
	s.day_state = Day.morning(s.day_state, 1)
	t.eq([Run.down_alone(s), Run.down_time(s)], [true, ALONE], "the morning after")
	# Somebody comes in at the next stop: a crew from then on.
	s = _run("al-who")
	s.day_state = Day.morning(Day.start_night(), 1)
	s.players.append(_run("al-who", 2).players[1])
	t.check(not Run.down_alone(s), "a friend has come in")

# --- 3 ---------------------------------------------------------------------------------------------------------------

## A host with one player on a floor below, who owns Second Wind and holds smelling salts and a carton, winded.
static func _rig(spent: bool) -> Array:
	var net := Transport.MemoryNetwork.new("al-wind")
	var host := Host.new(net.connect_peer("host"), "al-wind", ["p0"] as Array[String], 0.0)
	var s := Run.with_alone_ring(Run.with_down_ring(Run.with_downs(host.state)))
	s = Run.with_second_wind(Run.with_shop(Run.with_inventory(s)))
	s.phase = &"away"
	s.orderly.held = true
	var wallet := Upgrades.UpgradeState.new()
	wallet.owned = ["second_wind"] as Array[String]
	s.wallets = {"p0": wallet}
	s.bags = {"p0": Inventory.add(Inventory.add(Inventory.Bag.empty(), "salts", 1, 1).bag, "juice", 1, 1).bag}
	if spent:
		s = Run.spend_second_wind(s, "p0")
	host.state = s
	var p: Host.HostPlayer = host._players["p0"]
	PropWind._ready(p)
	p.stamina = Stamina.Stamina.make(0.0, true)
	return [host, p, net]

func test_nothing_they_own_gets_them_up(t: T) -> void:
	for spent: bool in [false, true]:
		var rig := _rig(spent)
		var host: Host = rig[0]
		var p: Host.HostPlayer = rig[1]
		var what := "Second Wind %s" % ("used here" if spent else "not used yet")
		t.eq(Run.can_second_wind(host.state, "p0"), not spent, what)
		var events: Array[Dictionary] = []
		var s := host.state.copy()
		Run._go_down(s, s.players, 0, s.t, &"health", events)
		host.state = s
		var until: float = events[0]["until"]
		t.check(absf(until - s.t - ALONE) < 1e-6, "%s: ten seconds (%.2f)" % [what, until - s.t])
		# Everything is pressed again and again, and F is held.
		var k := 0
		while host.state.t < until - 2.0 * Host.TICK:
			p.stamina = Stamina.Stamina.make(0.0, true)
			p.inv_pending = [&"skill", 3] if k % 3 == 0 else [&"use", 0]
			p.inv_sel = k % 2
			p.input["use"] = true
			k += 1
			host._step(host.state.t + Host.TICK)
			if host.state.players[0].status != &"down":
				break
		t.check(k > 150 and host.state.players[0].status == &"down", "%s: still down after %d presses (%s)" % [what, k, host.state.players[0].status])
		t.eq([PropWind._gasps(host), Run.can_second_wind(host.state, "p0")], [0, not spent], "%s: and none of it is used up" % what)
		for _i in 4:
			host._step(host.state.t + Host.TICK)
		t.check(host.state.players[0].status != &"down", "%s: then they are out" % what)
		host.close()

# --- 4 ---------------------------------------------------------------------------------------------------------------

## tests/prop_settings.gd calls this too.
func controls(t: T) -> void:
	_lies(t, 20.0, {KEY: 20.0}, true, "", "set to 20")
	_lies(t, 8.0, {&"down.ring": 8.0}, true, "", "a crew's set to 8, lower than it")
	_lies(t, 8.0, {&"down.ring": 8.0, KEY: 20.0}, true, "", "a crew's 8, alone 20")
	_lies(t, CREW, {KEY: 5.0}, true, "ok", "a crew does not read it")

func test_the_setting(t: T) -> void:
	controls(t)
	# Somebody lying there keeps what they were told: a changed number, and a friend who comes in, change nothing.
	for given: Dictionary in [{KEY: 60.0}, {&"down.ring": 5.0}]:
		var s := _run("al-stamp")
		s.phase = &"away"
		s.orderly.held = true
		var at := s.t
		Run._go_down(s, s.players, 0, at, &"health", [] as Array[Dictionary])
		s = Run.with_tuning(s, given)
		s.players.append(_run("al-stamp", 2).players[1])
		while s.players[0].status == &"down" and s.t < at + 70.0:
			var ins: Array[Run.PlayerInput] = [Run.PlayerInput.make("p0", s.players[0].body, 0.4, 0.0, 0.0, 90.0, 70.0)]
			s = Run.step_run(s, ins, DT).state
		t.check(absf(s.t - at - ALONE) <= DT + 1e-6, "%s meanwhile: out after %.2f s, as told" % [given, s.t - at])

# --- 5 ---------------------------------------------------------------------------------------------------------------

## The room for playing alone, started: the ring this screen draws from the host's words, over the whole time.
func test_the_ring_is_the_hosts_time(t: T) -> void:
	var saved: Array[StringName] = Session.deck
	Session.deck = Places.FULL
	var room := LocalRoom.new()
	room.open_local("al-ring", "ANA", false)
	room.start_run()
	var s := room.host.state.copy()
	var id := s.players[0].id
	var events: Array[Dictionary] = []
	Run._go_down(s, s.players, 0, s.t, &"health", events)
	room.host.state = s
	var v := DownView.new()
	var last := 2.0
	for k in 21:
		var now := s.t + 0.5 * k
		v.update({"hostNow": now, "downs": Host.downs_block(room.host.state), "me": {"status": "down", "level": 0}, "others": []}, id, {id: "ANA"}, false)
		t.check(absf(v.left - (1.0 - k / 20.0)) < 1e-6 and absf(v.seconds - (ALONE - 0.5 * k)) < 1e-6 and v.left < last, "%.1f s in: %.3f of the ring, %.1f s" % [0.5 * k, v.left, v.seconds])
		last = v.left
	t.eq(v.line, DownView.NOBODY, "and the line under it says nobody is left")
	room.leave()
	Session.deck = saved

# --- 6 ---------------------------------------------------------------------------------------------------------------

func test_off_nothing_changes(t: T) -> void:
	_lies(t, CREW, {}, false, "", "off, alone")
	_lies(t, CREW, {KEY: 5.0}, false, "", "off, the new number is not read")
	var s := _run("al-off", 1, false)
	t.check(not s.alone_ring and not Run.down_alone(s), "off by default")
	var old := Run.with_alone_ring(Run.create_run("al-off", ["p0"] as Array[String], [], false, false, true))
	t.eq(Run.down_time(Run.with_tuning(old, {KEY: 5.0})), Run.DOWN_TIME, "nothing without the ring's own rule")
	# Practice is a run of its own that never had the down rule. The day after it has the flag.
	var practice := Run.with_orientation(_run("al-off"), true)
	t.eq([practice.downs, practice.alone_ring, practice.orientation_resume.alone_ring], [false, false, true], "practice is as it was")

func test_the_flag(t: T) -> void:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m.name == "_init":
			for a: Dictionary in m.args:
				names.append(str(a.name))
	t.eq(names[-2], "alone_ring_", "agreed HostRules position before AG1")
	t.check(not HostRules.new(true, 1).alone_ring, "off unless asked")
	for with_ring: bool in [true, false]:
		var args: Array = [true, 1]
		for n: String in names.slice(2):
			args.append([] if n in ["deck_", "dangers_"] else n in ["downs_", "alone_ring_"] or (n == "down_ring_" and with_ring))
		var rules: HostRules = HostRules.new.callv(args)
		var s := rules.prepare(Run.create_run("al-on", ["p0"] as Array[String]))
		t.eq([rules.alone_ring, s.alone_ring, s.copy().alone_ring], [with_ring, with_ring, with_ring], "with the ring's own rule %s, and a copied run keeps it" % with_ring)
	var saved: Array[StringName] = Session.deck
	for off: bool in [false, true]:
		var without: Array[String] = []
		if off:
			without.append("alone_ring")
		HostRules.test_off = without
		var how := "with alone_ring=0" if off else "as usual"
		var made := PropCarton._room_with("al-room", {})
		t.eq([(made[0] as HostRules).alone_ring, (made[1] as Run.RunState).alone_ring], [not off, not off], "a server room started %s" % how)
		for full: bool in [true, false]:
			Session.deck = Places.FULL if full else ([Places.CLINIC] as Array[StringName])
			var room := LocalRoom.new()
			room.open_local("al-alone", "ANA", false)
			room.start_run()
			t.eq(room.host.state.alone_ring, full and not off, "alone, %s, %s" % ["the full deck" if full else "one floor's deck", how])
			room.leave()
		HostRules.test_off = [] as Array[String]
	Session.deck = saved
