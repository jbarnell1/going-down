# DESK6 (the run flag solo_desk; sim/dangers/signatures.gd warm_here): on an Annex floor that begins with a crew of one the
# second desk of the two signatures is warm after 6 s, not 12.
#   1. One player 6 s, two and four 12 s, and what their screens are sent and write is the host's own number.
#   2. The desks, the blotter, the strip's time and every other thing of the floor are what they are without the flag.
#   3. It is told once a floor: whoever joins or leaves later changes nothing, and the next floor tells it anew; whoever waited
#      at the stop counts there (net/host.gd _admit).
#   4. The host's settings hold; alone it never takes longer than a crew's.
#   5. Off: nothing is read or written. The rooms ask for it unless started with solo_desk=0.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const Rules = preload("res://sim/dangers/signatures.gd")
const Assignment = preload("res://sim/assignment.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Protocol = preload("res://net/protocol.gd")
const JobView = preload("res://client/job_view.gd")
const DeskView = preload("res://client/dangers/signatures_view.gd")
const Prop = preload("res://tests/prop_signatures.gd")
const PropCarton = preload("res://tests/prop_nerve_carton.gd")

const DT := 0.05
const FOUR: Array[String] = ["a", "b", "c", "d"]

static func _rig(seed: String, crew: int, tuning := {}, on := true, depth := 1, kinds: Array = []) -> Prop.Rig:
	return Prop.Rig.new(seed, FOUR.slice(0, crew) as Array[String], depth, tuning, false, kinds, on)

## The seconds from the tick desk TWO begins to warm to the tick it is warm, with "a" standing at it; `each` is called every tick.
static func _warms(rig: Prop.Rig, each := Callable()) -> float:
	rig.by("a", "two")
	for _k in 900:
		rig.tick()
		if each.is_valid():
			each.call()
		if rig.job()["two"]["state"] == &"warm":
			break
	var on := -1.0
	var warm := -1.0
	for e in rig.events:
		if e["type"] == "dangerCue" and str(e["kind"]) == Rules.KIND:
			on = e["t"] if str(e["cue"]) == "on" else on
			warm = e["t"] if str(e["cue"]) == "warm" else warm
	return snappedf(warm - on, 0.01)

static func _needs(rig: Prop.Rig) -> float:
	return float(rig.job()["two"]["n"][0])

## The job as a screen has it: through the wire and back.
static func _sent(s: Run.RunState) -> Dictionary:
	var text := JSON.stringify(Protocol.enc_dangers(Dangers.block(s)))
	return Assignment.of(Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(text))["r"])

# --- 1 ---------------------------------------------------------------------------------------------------------------

func test_one_waits_six_seconds_and_a_crew_twelve(t: T) -> void:
	for crew: int in [1, 2, 4]:
		var want := Rules.WARM_ALONE if crew == 1 else Rules.WARM
		var rig := _rig("dk-secs", crew)
		for id: String in FOUR.slice(1, crew):
			rig.away(id)
		t.eq(_needs(rig), want, "%d: the desk says how long" % crew)
		t.check(absf(_warms(rig) - want) <= 0.051, "%d: and is warm after %s s (%.2f)" % [crew, want, _warms(rig)])
	t.eq([Rules.WARM_ALONE, Rules.WARM, Rules.STAMP], [6.0, 12.0, 1.5], "six, twelve, and the stamp as it was")

func test_the_whole_job(t: T) -> void:
	for crew: int in [1, 2]:
		var rig := _rig("dk-job", crew)
		if crew == 2:
			rig.away("b")
		rig.signed_by("a")
		rig.hold("a", "blot", Rules.WET)
		rig.tick(30)
		rig.hold("a", "blot", Rules.WET)
		var want := Rules.WARM_ALONE if crew == 1 else Rules.WARM
		rig.by("a", "two")
		rig.tick(roundi(want / DT) + 2)
		rig.hold("a", "two", Rules.STAMP * 0.6)
		t.eq(rig.form()["state"], &"carried", "%d: a stamp still takes its time" % crew)
		rig.hold("a", "two", Rules.STAMP)
		t.eq(rig.form()["state"], &"filed", "%d: filed" % crew)

func test_every_screen_says_the_time_that_holds(t: T) -> void:
	for crew: int in [1, 2]:
		var want := Rules.WARM_ALONE if crew == 1 else Rules.WARM
		var rig := _rig("dk-screen", crew)
		if crew == 2:
			rig.away("b")
		rig.signed_by("a")
		t.eq(JobView.strip_rows(_sent(rig.s), rig.s.t)[1], "DESK 2 COLD. NEEDS %d S" % want, "%d: the line before" % crew)
		var off := [0.0, 0]
		_warms(rig, func() -> void:
			var two: Dictionary = _sent(rig.s)["two"]
			var host: Dictionary = rig.job()["two"]
			var gone := rig.s.t - float(host["since"])
			if str(host["state"]) == "warming":
				off[1] += 1
				off[0] = maxf(off[0], absf(DeskView.warmth_of(two, rig.s.t) - gone / want))
				var row := JobView.strip_rows(_sent(rig.s), rig.s.t)[1]
				if absf(want - gone - roundf(want - gone)) > 0.01 and row != "DESK 2 WARM IN %d S" % ceili(want - gone):
					off[0] = 9.0)
		t.check(off[1] >= roundi(want / DT) - 2 and off[0] < 0.002, "%d: bar and line go with the host's clock over %d ticks (off by %.4f)" % [crew, off[1], off[0]])
		t.eq(JobView.strip_rows(_sent(rig.s), rig.s.t)[1], "DESK 2 WARM", "%d: and it is warm on both" % crew)

# --- 2 ---------------------------------------------------------------------------------------------------------------

## Every record of the floor but what the flag may change: desk TWO's time and whether it was begun alone.
static func _floor_of(rig: Prop.Rig) -> String:
	var out: Array = []
	for r: Dictionary in (rig.s.dangers as DangerFx.DangerFloor).records:
		var c := r.duplicate(true)
		if str(c["kind"]) == Rules.KIND and Rules.part_of(c) == "two":
			c["n"] = []
			c["k"].erase("alone")
		out.append(c)
	return var_to_str([out, (rig.s.dangers as DangerFx.DangerFloor).solids])

func test_places_and_the_strip_are_as_without_it(t: T) -> void:
	var seeds := 16 if t.quick else 120
	var differ: Array[String] = []
	var had := 0
	var short_way := 0
	for i in seeds:
		var kinds: Array = ["all", "breakers"] if i % 2 == 0 else []
		for crew: int in [1, 4 if i % 3 == 0 else 2]:
			var off := _rig("dk-lay-%d" % i, crew, {}, false, 1 + i % 5, kinds)
			var on := _rig("dk-lay-%d" % i, crew, {}, true, 1 + i % 5, kinds)
			if _floor_of(on) != _floor_of(off):
				differ.append("%d with %d" % [i, crew])
			if on.job().is_empty():
				continue
			had += 1
			if _needs(off) != Rules.WARM or _needs(on) != (Rules.WARM_ALONE if crew == 1 else Rules.WARM):
				differ.append("%d with %d: %s and %s s" % [i, crew, _needs(off), _needs(on)])
			if crew == 1:
				var total := float(on.form()["n"][Rules.TOTAL])
				short_way += 1 if total - float(on.form()["k"]["way"]) / 3.0 >= Rules.WARM_ALONE else 0
	t.eq(differ, [] as Array[String], "%d floors, alone and in a crew: every place, the strip and every box the same" % seeds)
	t.check(had >= seeds * 19 / 10, "the job was on nearly all (%d of %d)" % [had, seeds * 2])
	t.note("%d floors with the job, half of them alone; at a walk the straight way would do for one alone on %d of those" % [had, short_way])

# --- 3 ---------------------------------------------------------------------------------------------------------------

static func _joins(rig: Prop.Rig, id: String) -> void:
	rig.s = rig.s.copy()
	var rp: Run.RunPlayer = rig.s.players[0].copy()
	rp.id = id
	var list: Array[Run.RunPlayer] = rig.s.players.duplicate()
	list.append(rp)
	rig.s.players = list
	rig.away(id)

static func _leaves(rig: Prop.Rig, id: String) -> void:
	rig.s = Run.with_gone(rig.s, id)
	rig.gone[id] = true

func test_nobody_who_joins_or_leaves_moves_it(t: T) -> void:
	for crew: int in [1, 2]:
		var want := Rules.WARM_ALONE if crew == 1 else Rules.WARM
		for when: String in ["before", "warming"]:
			var rig := _rig("dk-move", crew)
			rig.s = Run.with_gone_mark(rig.s)
			if crew == 2:
				rig.away("b")
			for _k in 200:
				rig.tick()
				if rig.s.phase != &"arriving":
					break
			rig.tick(3)
			var change := func() -> void:
				if crew == 1:
					_joins(rig, "b")
				else:
					_leaves(rig, "b")
			if when == "before":
				change.call()
				rig.tick(20)
			var jumps := [0, 0.0, 0]
			var got := _warms(rig, func() -> void:
				jumps[2] += 1
				if when == "warming" and jumps[2] == 60:
					change.call()
				var full := DeskView.warmth_of(rig.job()["two"], rig.s.t)
				if _needs(rig) != want or full < float(jumps[1]) or full - float(jumps[1]) > DT / want + 0.001:
					jumps[0] += 1
				jumps[1] = full)
			t.eq(Run.quota_crew(rig.s.players), 3 - crew, "%s: %s" % [when, "a friend is there" if crew == 1 else "one is left"])
			t.check(jumps[0] == 0 and absf(got - want) <= 0.051, "%s, begun by %d: %s s to the end and no jump (%.2f s, %d jumps)" % [when, crew, want, got, jumps[0]])

## The real host with real links: a friend who comes in the middle of the floor waits and is let in at the next stop.
class Session:
	var rules: HostRules
	var net: Transport.MemoryNetwork
	var host: Host
	var clients := {}
	var g := 0.0

	func _init(seed: String, who: Array[String]) -> void:
		rules = Prop._rules(true)
		rules.solo_desk = true
		rules.gone_mark = true
		net = Transport.MemoryNetwork.new(seed)
		host = Host.new(net.connect_peer("host"), seed, who, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
		for id in who:
			comes(id)

	func comes(id: String) -> void:
		var tr := net.connect_peer(id)
		for pair: Array in [["host", id], [id, "host"]]:
			net.set_link(pair[0], pair[1], Transport.LinkConfig.make(0.1))
		clients[id] = Client.new(tr, "host", id, g)
		clients[id].floor_deck = rules.deck

	func goes(id: String) -> void:
		host._leave(id)
		clients.erase(id)

	func run(secs: float, until := Callable()) -> bool:
		for _k in roundi(secs / DT):
			g += DT
			net.now = g
			host.update(g)
			for id: String in clients:
				var c: Client = clients[id]
				c.receive(g)
				var lf := Client.LocalFrame.new()
				lf.body = Move.Body.make(0.0, 0.0, 0, 0.0)
				for p in host.state.players:
					if p.id == id:
						lf.body = p.body
				c.frame(g, lf)
			if until.is_valid() and until.call():
				return true
		return false

	func down() -> bool:
		var s := host.state.copy()
		var players: Array[Run.RunPlayer] = []
		var aboard := {}
		for p in s.players:
			var np := p.copy()
			np.aboard = not np.gone
			if np.aboard:
				aboard[np.id] = true
				np.body = Run.car_body(s.car, 1.0, 0.0)
			players.append(np)
		s.players = players
		var ev: Array[Dictionary] = []
		Run._ride_down(s, players, aboard, s.t, ev)
		s.players = players
		host.state = s
		var depth := s.depth
		return run(90.0, func() -> bool: return host.state.depth == depth + 1 and host.state.phase != &"riding")

	## What the host's desk takes, and what each screen was sent.
	func says() -> Array:
		var out: Array = [float(Assignment.of_floor(host.state.dangers)["two"]["n"][0])]
		for id: String in clients:
			out.append(float(Assignment.of(((clients[id] as Client).latest["dangers"] as Dictionary)["r"])["two"]["n"][0]))
		return out

func test_the_next_floor_tells_it_anew_with_a_real_host(t: T) -> void:
	var ses := Session.new("dk-net", ["p0"] as Array[String])
	var open := func() -> bool: return ses.host.state.phase == &"unloading"
	ses.run(20.0, open)
	ses.run(1.0)
	t.eq([ses.host.state.plan.place, ses.says()], [&"annex", [6.0, 6.0]], "alone, on the host and on the screen")
	ses.comes("p1")
	ses.run(3.0)
	t.eq([Run.quota_crew(ses.host.state.players), ses.says()], [1, [6.0, 6.0, 6.0]], "a friend comes and waits: the same on their screen")
	if not t.check(ses.down(), "the car is down"):
		return
	ses.run(20.0, open)
	ses.run(1.0)
	t.eq([Run.quota_crew(ses.host.state.players), ses.says()], [2, [12.0, 12.0, 12.0]], "let in at the stop, they count on that floor")
	ses.goes("p1")
	ses.run(3.0)
	t.eq([Run.quota_crew(ses.host.state.players), ses.says()], [1, [12.0, 12.0]], "gone in the middle of it: nothing changes")
	if not t.check(ses.down(), "the car is down again"):
		return
	ses.run(20.0, open)
	ses.run(1.0)
	t.eq(ses.says(), [6.0, 6.0], "and the floor after that one begins alone")

# --- 4 ---------------------------------------------------------------------------------------------------------------

func test_the_hosts_own_settings(t: T) -> void:
	var warm := String(Rules.S_WARM)
	var alone := String(Rules.S_WARM_ALONE)
	for row: Array in [[{}, 6.0, 12.0], [{warm: 20.0}, 6.0, 20.0], [{warm: 4.0}, 4.0, 4.0], [{alone: 9.0}, 9.0, 12.0], [{alone: 20.0}, 12.0, 12.0],
			[{warm: 20.0, alone: 15.0}, 15.0, 20.0], [{alone: 0.0}, 0.0, 12.0]]:
		for crew: int in [1, 2]:
			var rig := _rig("dk-tuned", crew, row[0])
			t.eq(_needs(rig), row[crew], "%s with %d" % [row[0], crew])
			if crew == 1 and float(row[1]) >= 1.0:
				t.check(absf(_warms(rig) - float(row[1])) <= 0.051, "%s alone: and it is warm then" % [row[0]])
	# In the middle of a floor a changed number holds at once, as the general one always did; who began the floor does not change.
	var rig := _rig("dk-tuned", 1)
	rig.tick(60)
	rig.s = Run.with_tuning(rig.s, {alone: 8.0})
	rig.tick()
	t.eq(_needs(rig), 8.0, "changed on the floor")
	rig.s = Run.with_tuning(rig.s, {alone: 8.0, warm: 5.0})
	rig.tick()
	t.eq(_needs(rig), 5.0, "and never longer than a crew's")

# --- 5 ---------------------------------------------------------------------------------------------------------------

func test_the_flag(t: T) -> void:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m.name == "_init":
			for a: Dictionary in m.args:
				names.append(str(a.name))
	t.eq([names[-3], names[-4]], ["solo_desk_", "nerve_recovery_"], "after NERVE3's, before SN1's solo_calm_")
	t.check(not HostRules.new(true, 1).solo_desk and not Run.create_run("dk-off", ["a"] as Array[String]).solo_desk, "off unless asked")
	var args: Array = [true, 1]
	for n: String in names.slice(2):
		args.append([] if n in ["deck_", "dangers_"] else n in ["assignments_", "solo_desk_"])
	var rules: HostRules = HostRules.new.callv(args)
	t.check(rules.solo_desk and rules.prepare(Run.create_run("dk-on", ["a"] as Array[String])).solo_desk, "on with the jobs")
	args[names.find("assignments_")] = false
	rules = HostRules.new.callv(args)
	t.check(not rules.solo_desk and not rules.prepare(Run.create_run("dk-on", ["a"] as Array[String])).solo_desk, "never without them")
	for off: bool in [false, true]:
		var without: Array[String] = []
		if off:
			without.append("solo_desk")
		HostRules.test_off = without
		var made := PropCarton._room_with("dk-room", {})
		var asked := HostRules.solo_desk_by_arg()
		HostRules.test_off = [] as Array[String]
		t.eq([asked, (made[0] as HostRules).solo_desk, (made[1] as Run.RunState).solo_desk], [not off, not off, not off], "a server room started %s" % ("with solo_desk=0" if off else "as usual"))
	for path: String in ["res://net/local_room.gd", "res://server/room.gd"]:
		t.check(FileAccess.get_file_as_string(path).contains("HostRules.solo_desk_by_arg(),"), "%s asks for it" % path)

func test_off_nothing_is_read_or_written(t: T) -> void:
	var got: Array[String] = []
	for tuning: Dictionary in [{}, {String(Rules.S_WARM_ALONE): 1.0}]:
		var rig := _rig("dk-was", 1, tuning, false)
		t.check(not (rig.job()["two"]["k"] as Dictionary).has("alone"), "no word of it in the record")
		var line := PackedStringArray()
		var secs := _warms(rig, func() -> void: line.append(var_to_str([(rig.s.dangers as DangerFx.DangerFloor).records, Protocol.enc_dangers(Dangers.block(rig.s))])))
		t.check(absf(secs - Rules.WARM) <= 0.051, "alone it takes twelve as before (%.2f)" % secs)
		got.append("\n".join(line))
	t.check(got[0] == got[1], "and the new number is never read")
