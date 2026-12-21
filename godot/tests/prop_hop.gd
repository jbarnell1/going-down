# MOVE1, stage 1: the hop (sim/leap.gd; net/host.gd _step_hop; client/play_link.gd; the run flag leaps, the last
# parameter of net/host_rules.gd, and the live setting move.leaps, default 1 since MOVE2). Checked here:
#   1. the flag: off by default, the last parameter, asked for by the game's rooms (leaps=0 switches it off);
#   2. off, nothing changes: the same scripted play (walking, sprinting, Space pressed again and again) gives the very
#      same bodies, eyes, tank, host events and worlds with the flag off and move.leaps 1, with the flag on and
#      move.leaps 0, and with no Space pressed at all;
#   3. on: Space lifts the eyes on the hop's arc (the eye sent is the eye drawn), costs move.hop_cost of the tank on
#      the host and on the screen alike, and lands once, move.hop_time later, as a "landed" noise as loud as a sprint
#      step; a winded player, a creeping one or one already in the air does not hop;
#   4. no speed gain and no perch: over seeded walks on every place's first floors, the feet with Space pressed
#      along the way are, frame for frame, the feet of the same walk without it; the host's speed check is the same;
#   5. every listener hears a landing as it hears a sprint step: the Minder, the Groundskeeper, the four, the Rigger;
#   6. the wire: two screens over a delayed link agree with the host on where the hopper is after the landing, and
#      the other screen sees the hopper in the air.
extends RefCounted

const T = preload("res://tests/t.gd")
const Leap = preload("res://sim/leap.gd")
const Run = preload("res://sim/run.gd")
const Stamina = preload("res://sim/stamina.gd")
const Settings = preload("res://sim/settings.gd")
const Noises = preload("res://sim/noise.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const HostRules = preload("res://net/host_rules.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Protocol = preload("res://net/protocol.gd")
const PlayLink = preload("res://client/play_link.gd")
const Main = preload("res://client/main.gd")
const LocalRoom = preload("res://net/local_room.gd")
const StationRules = preload("res://sim/station_floor.gd")
const WardState = preload("res://sim/ward/state.gd")
const WardRigger = preload("res://tests/test_ward_rigger.gd")

const DT := 1.0 / 60.0

static func init_args() -> Array:
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m["name"] == "_init":
			var args: Array = m["args"]
			# RC1 added rec_pct_, resume_floors_ and shop_cabinet_ after clinic_once_ (tests/test_rc1_flags.gd checks
			# that tail): the list as it stood, up to OC1's clinic_once_.
			var cut := args.size()
			for k in args.size():
				if str((args[k] as Dictionary)["name"]) == "clinic_once_":
					cut = k + 1
			args = args.slice(0, cut)
			return [args.size(), str((args[args.size() - 1] as Dictionary)["name"])]
	return [0, ""]

# ---------------------------------------------------------------------------------------------
# 1. The flag.

func test_flag_off_by_default_and_asked_for_by_the_rooms(t: T) -> void:
	t.check(not HostRules.new(true, 1).leaps, "HostRules: off unless asked")
	t.check(not Run.create_run("move1", ["a"] as Array[String]).leaps, "a run made as before: off")
	var a := init_args()
	t.eq(a[1], "clinic_once_", "in HostRules._init's parameters up to clinic_once_ (RC1's flags follow it: test_rc1_flags), clinic_once_ is last, T6C's door_time_ before it and leaps_ before that")
	var args: Array = [true, 1, Places.FULL]
	while args.size() < int(a[0]) - 3:
		args.append(false)
	args.append(true)
	args.append(false)
	args.append(false)
	var rules: HostRules = Callable(HostRules, "new").callv(args)
	var s := rules.prepare(Run.create_run("move1", ["a"] as Array[String], Places.FULL))
	t.check(rules.leaps and s.leaps, "passed by position, the last but two: the prepared run has it")
	t.check(not s.door_time, "and only it: the doors' closing time stays off")
	t.check(s.copy().leaps, "copy() keeps it")
	t.check(HostRules.leaps_by_arg(), "no leaps=0 on this command line: the rooms ask for it")
	HostRules.test_off = ["leaps"] as Array[String]
	t.check(not HostRules.leaps_by_arg(), "leaps=0: off")
	HostRules.test_off = [] as Array[String]
	for f: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		var src := FileAccess.get_file_as_string(f)
		var at := src.find("HostRules.leaps_by_arg()")
		t.check(at > 0 and at > src.find("HostRules.all_aboard_by_arg()"), "%s passes it, after all aboard" % f)
	# MOVE2 (the owner, 4 Dec: "turn on jumping"): the live setting is on by default; the host's desk can set it to 0.
	t.check(Leap.on(true, null), "with the flag, on by default (move.leaps 1)")
	t.check(not Leap.on(true, Settings.make({&"move.leaps": 0.0})), "move.leaps 0 at the host's desk: off")
	t.check(not Leap.on(false, null), "without the flag (leaps=0): off whatever the setting")

# ---------------------------------------------------------------------------------------------
# Playing alone through the game's own path (client/play_link.gd over net/local_room.gd), headless.

class Play:
	var link: PlayLink
	var clock := 0.0
	var bodies: Array[String] = []
	var eyes: Array[float] = []
	var tanks: Array[float] = []
	var worlds: Array[String] = []

	func host() -> Host:
		return (link.rc as LocalRoom).host

## A room alone on `seed`, the player placed; `leaps`: the run flag (false: as if started with leaps=0); `tune`: the
## live settings put in force once placed ({} for none).
static func start(seed: String, leaps: bool, tune: Dictionary) -> Play:
	if not leaps:
		HostRules.test_off = ["leaps"] as Array[String]
	var lr := LocalRoom.new()
	lr.open_local(seed, "T", false)
	lr.start_run()
	HostRules.test_off = [] as Array[String]
	var p := Play.new()
	p.link = PlayLink.new(lr, true)
	for i in 600:
		p.clock += DT
		var s := p.link.step(p.clock, _inp({}))
		if s.has("me") and p.link.body != null:
			break
	if not tune.is_empty():
		p.host().set_tuning(tune, 1)
	return p

static func _inp(want: Dictionary) -> Dictionary:
	var d := {"dt": DT, "f": 0.0, "r": 0.0, "sprint": false, "creep": false, "yaw": 0.0, "pitch": 0.0, "hfov": 90.0, "vfov": 70.0}
	d.merge(want, true)
	return d

## Plays `frames` frames of a scripted walk: forward with a slow turn, a sprint now and then, Space every `hop_every`
## frames (0: never). Records the feet, the eyes, the tank and (once a tick) the host's world without its tune block.
static func script(p: Play, frames: int, hop_every: int, seed_turn: float = 0.7) -> void:
	for i in frames:
		p.clock += DT
		var want := {"f": 1.0, "yaw": seed_turn * sin(float(i) / 90.0), "sprint": (i / 120) % 3 == 1,
			"hop": hop_every > 0 and i % hop_every == hop_every - 1}
		var s := p.link.step(p.clock, _inp(want))
		if not s.has("me"):
			continue
		var b := p.link.body
		p.bodies.append("%s,%s,%s,%d" % [b.x, b.y, b.z, b.level])
		p.eyes.append(p.link.eye)
		p.tanks.append(p.link.tank.level)
		if i % 3 == 0:
			var w := p.host().world()
			w.erase("tune")
			p.worlds.append(Protocol.world_json(w))

static func event_types(h: Host) -> Array[String]:
	var out: Array[String] = []
	for le in h.event_log:
		var ty := str(le.e["type"])
		if ty != "tuned":
			out.append(ty)
	return out

# ---------------------------------------------------------------------------------------------
# 2. Off, nothing changes.

## MOVE2: Space hops only where no card or bay has the key, and Space as a reel appears is a hop, not a vote.
func test_space_is_not_a_hop_behind_a_card(t: T) -> void:
	t.check(Main.space_hops(false, false, false, false, false), "Space hops on the floor")
	t.check(not Main.space_hops(true, false, false, false, false) and not Main.space_hops(false, true, false, false, false), "not in the Esc menu or the wheel")
	t.check(not Main.space_hops(false, false, true, false, false), "not behind the lift terminal's contract card")
	t.check(not Main.space_hops(false, false, false, true, false), "not behind the deal card")
	t.check(not Main.space_hops(false, false, false, false, true), "not at a Recreation Room bay")
	t.check(Main.space_votes(0, false) and Main.space_votes(50, false), "hops off: Space votes at once, as before")
	t.check(not Main.space_votes(0, true) and not Main.space_votes(Main.REEL_SPACE_GRACE_MS - 1, true), "hops on: Space as the reel appears is not a vote")
	t.check(Main.space_votes(Main.REEL_SPACE_GRACE_MS, true), "hops on: Space votes once the reel has been up a moment")

## MOVE2: the run's flag rides in the world ("leaps"), only when on, so a screen predicts hops and open edges only on a
## host that has them (the live setting's default is 1 now; a leaps=0 room must not look on to its screens).
func test_the_flag_rides_in_the_world(t: T) -> void:
	var ids: Array[String] = ["a"]
	var net := Transport.MemoryNetwork.new("move2-leaps-wire")
	var host := Host.new(net.connect_peer("host"), "move2-leaps-wire", ids, 0.0)
	var off := host.world()
	t.check(not off.has("leaps"), "flag off: no leaps in the world")
	var before: Array = Protocol.enc_world(off)
	host.state = Run.with_leaps(host.state)
	var on := host.world()
	t.check(on.get("leaps") == true, "flag on: the world says so")
	var wire: Variant = JSON.parse_string(JSON.stringify(Protocol.enc_world(on)))
	var back := Protocol.dec_world(Protocol._V.new(), wire)
	t.check(back.get("leaps") == true, "and it survives the wire")
	var back_off := Protocol.dec_world(Protocol._V.new(), JSON.parse_string(JSON.stringify(before)))
	t.check(not back_off.has("leaps"), "off: absent on the far side too")
	t.check(not Leap.on(back_off.get("leaps") == true, null) and Leap.on(back.get("leaps") == true, null), "a screen's Leap.on follows the host's flag")

func test_off_nothing_changes(t: T) -> void:
	var frames := 600
	# MOVE2: move.leaps is 1 by default now, so "off" is the host's desk at 0 or a room without the flag (leaps=0); each
	# is compared with the same room and no Space at all (a flag-on world says "leaps", a flag-off one does not).
	var bases := {}
	for flag: bool in [true, false]:
		var b := start("move1-off", flag, {&"move.leaps": 0.0} if flag else {})
		script(b, frames, 0)
		bases[flag] = b
	var runs := {
		"flag on, move.leaps 0, Space pressed": [true, {&"move.leaps": 0.0}],
		"flag off, move.leaps 1, Space pressed": [false, {&"move.leaps": 1.0}],
		"flag off, no tuning (on by default), Space pressed": [false, {}],
	}
	for tag: String in runs:
		var base: Play = bases[bool(runs[tag][0])]
		var p := start("move1-off", bool(runs[tag][0]), runs[tag][1])
		script(p, frames, 25)
		t.check(p.bodies.size() > 500, "%s: not vacuous (%d frames)" % [tag, p.bodies.size()])
		t.check(p.bodies == base.bodies, "%s: the feet, frame for frame, as with no Space at all" % tag)
		t.check(p.eyes == base.eyes, "%s: the eyes, frame for frame" % tag)
		t.check(p.tanks == base.tanks, "%s: the tank, frame for frame" % tag)
		t.check(p.worlds == base.worlds, "%s: the host's worlds, tick for tick" % tag)
		t.check(event_types(p.host()) == event_types(base.host()), "%s: the same events" % tag)
		t.check(not event_types(p.host()).has("hopped"), "%s: no hop ever" % tag)

# ---------------------------------------------------------------------------------------------
# 3. On.

func test_a_hop_rises_costs_and_lands_loudly(t: T) -> void:
	var p := start("move1-on", true, {&"move.leaps": 1.0})
	var h := p.host()
	# Stand still a moment, then Space once.
	for i in 30:
		p.clock += DT
		p.link.step(p.clock, _inp({}))
	var tank0 := p.link.tank.level
	var host0 := h.stamina_of("me").level
	var peak := 0.0
	var air_frames := 0
	var bad_sent := 0
	var landed_at := -1
	var heard_meter := false
	var host_low := 1.0
	for i in 90:
		p.clock += DT
		var s := p.link.step(p.clock, _inp({"hop": i == 0}))
		peak = maxf(peak, p.link.hop_rise)
		host_low = minf(host_low, h.stamina_of("me").level)
		if p.link.hop_rise > 0.0:
			air_frames += 1
		if p.link.hop_landed and landed_at < 0:
			landed_at = i
		var c := p.link.client()
		if c.last_input_frame == c.stats.frames:
			var m: Variant = Protocol.decode(c.last_input)
			if not (m is Dictionary) or float((m as Dictionary)["eye"]) != p.link.eye:
				bad_sent += 1
		for e: Dictionary in s.get("events", []):
			if str(e["type"]) == "landed" and str(e["playerId"]) == "me":
				heard_meter = absf(float(e["loud"]) - Noises.SPRINT) < 1e-9
	t.check(absf(peak - Leap.HOP_HEIGHT) < 0.02, "the eyes rise %.2f m at the top (the hop's 0.45)" % peak)
	t.check(air_frames >= 26 and air_frames <= 31, "in the air about half a second (%d frames at 60)" % air_frames)
	t.check(landed_at >= 28 and landed_at <= 32, "landed on this screen after half a second (frame %d)" % landed_at)
	t.eq(bad_sent, 0, "inputs whose eye is not the eye drawn, through the hop")
	var types := event_types(h)
	t.eq(types.count("hopped"), 1, "the host took one hop")
	t.eq(types.count("landed"), 1, "and it landed once")
	t.check(heard_meter, "the landing came to the screen as loud as a sprint step (%.0f m)" % Noises.SPRINT)
	# Standing still refills the tank (at the resting rate) right after: the cost shows as its lowest.
	t.check(absf(host0 - Leap.HOP_COST / 100.0 - host_low) < 0.03, "the host's tank paid the hop (%.3f, lowest %.3f)" % [host0, host_low])
	t.check(absf(p.link.tank.level - h.stamina_of("me").level) < 0.03, "the screen's tank agrees with the host's (%.3f, %.3f)" % [p.link.tank.level, h.stamina_of("me").level])
	t.check(tank0 > 0.99, "it started full")

func test_who_cannot_hop(t: T) -> void:
	var tuning := Settings.make({&"move.leaps": 1.0})
	var full := Stamina.fresh_stamina()
	t.check(Leap.can_hop(full, false, false, false, tuning), "on their feet with a full tank: yes")
	t.check(not Leap.can_hop(full, true, false, false, tuning), "creeping: no")
	t.check(not Leap.can_hop(full, false, true, false, tuning), "in a hide, down or held: no")
	t.check(not Leap.can_hop(full, false, false, true, tuning), "already in the air: no")
	t.check(not Leap.can_hop(Stamina.Stamina.make(0.9, true), false, false, false, tuning), "winded: no")
	t.check(not Leap.can_hop(Stamina.Stamina.make(0.1, false), false, false, false, tuning), "less in the tank than the cost: no")
	var last := Leap.spend(Stamina.Stamina.make(0.15, false), tuning)
	t.check(last.level == 0.0 and last.winded, "the last of the tank on a hop leaves you winded")
	# On the host: Space again and again while creeping, and from a winded tank, takes no hop.
	var p := start("move1-cannot", true, {&"move.leaps": 1.0})
	for i in 120:
		p.clock += DT
		p.link.step(p.clock, _inp({"creep": true, "hop": i % 10 == 0}))
	t.check(not event_types(p.host()).has("hopped"), "creeping, Space twelve times: no hop on the host")
	t.eq(p.link.hop_rise, 0.0, "nor on the screen")
	# Hop until the tank is too low, then keep pressing: the hops stop.
	var hops := 0
	for i in 400:
		p.clock += DT
		p.link.step(p.clock, _inp({"hop": i % 32 == 0, "sprint": true, "f": 1.0}))
	hops = event_types(p.host()).count("hopped")
	t.check(hops >= 3 and hops < 13, "sprinting and hopping, the tank runs out and the hops stop (%d of 13 presses)" % hops)

# ---------------------------------------------------------------------------------------------
# 4. No speed gain and no perch.

func test_no_speed_gain_and_no_perch(t: T) -> void:
	var walks := 0
	var same := 0
	var hopped := 0
	for k in 6:
		var seed := "move1-walk-%d" % k
		var base := start(seed, true, {&"move.leaps": 1.0})
		script(base, 420, 0, 0.4 + 0.3 * k)
		var p := start(seed, true, {&"move.leaps": 1.0})
		script(p, 420, 37, 0.4 + 0.3 * k)
		walks += 1
		hopped += event_types(p.host()).count("hopped")
		if p.bodies == base.bodies:
			same += 1
	t.check(hopped > 6 * 3, "not vacuous: hops taken on the walks (%d)" % hopped)
	t.eq(same, walks, "walks whose feet, with Space pressed along the way, are frame for frame those without it")
	# The host's speed check is the walk's: a hop adds no allowance (net/host.gd _step_gait), so a body claimed faster
	# than a sprint is refused in the air as on the ground.
	var src := FileAccess.get_file_as_string("res://net/host.gd")
	var from := src.find("func _step_gait")
	var gait_fn := src.substr(from, src.find("
func ", from + 10) - from)
	t.check(gait_fn.contains("allowance"), "not vacuous: the host's speed check is in _step_gait")
	t.check(not gait_fn.contains("Leap") and not gait_fn.contains("hop_until") and not gait_fn.contains("hop_ask"), "the host's allowance knows nothing of hops")

# ---------------------------------------------------------------------------------------------
# 5. Every listener hears a landing as a sprint step.

func test_listeners_hear_a_landing_as_a_sprint_step(t: T) -> void:
	var n := Noises.landing("a", Move.Body.make(10.0, 10.0, 0, 0.0))
	t.eq(n.r, Noises.SPRINT, "the Groundskeeper's noise for a landing is a sprint's radius")
	var tuned := Settings.make({&"noise.sprint": 9.0})
	t.eq(Noises.landing("a", Move.Body.make(0.0, 0.0, 0, 0.0), tuned).r, 9.0, "and follows noise.sprint")
	# The four (the Reactor): a landing standing still is heard as far as a sprint.
	var src := FileAccess.get_file_as_string("res://sim/station_floor.gd")
	t.check(src.contains("(moving and c.gait == &\"sprint\" or c.landing)"), "the four hear a landing within reactor.hear_sprint")
	var seek_src := FileAccess.get_file_as_string("res://sim/seek.gd")
	t.check(seek_src.contains("if inp.gait == &\"sprint\" or inp.landing:"), "the Minder notes a landing as a sprint")
	# The Rigger: a landing on a gallery loads that house's line, as a sprint there does; standing there quietly does not.
	for row: Array in [["land", true], ["quiet", false]]:
		var w := WardRigger._ward()
		var h := WardRigger._door_house(w)
		var gallery := w.houses[h].to_world(Vector3(0, 0.15, -0.8))
		var key: String = row[0]
		var evs := WardRigger._run(w, 0.0, 0.05, func(_n: float) -> Dictionary: return {"p1": {"position": gallery, key: true}})
		t.eq(WardRigger._kinds(evs, &"line_loaded").size(), 1 if row[1] else 0, "the Rigger and a %s on a gallery" % ("landing" if row[1] else "player standing quietly"))
	# The Rigger: a "land" row is heard as a sprint step is, at once.
	var ward_src := FileAccess.get_file_as_string("res://sim/ward/state.gd")
	t.check(ward_src.contains("if member.get(\"land\", false) or member.get(\"sprint\", false)"), "the Rigger hears a landing as a sprint step")
	var run_src := FileAccess.get_file_as_string("res://sim/run.gd")
	t.check(run_src.contains("heard_things.append(Noises.landing(p.id, p.body, s.tuning))"), "the Groundskeeper hears it where it lands")
	t.check(run_src.contains("si.landing = i.landing") and run_src.contains("sc.landing = inp != null and inp.landing"), "the run hands the landing to the Minder and the four")

# ---------------------------------------------------------------------------------------------
# 6. The wire: two screens, a delayed link.

func test_two_screens_agree_after_a_hop(t: T) -> void:
	var seed := "move1-net"
	var ids: Array[String] = ["a", "b"]
	var net := Transport.MemoryNetwork.new("%s:net" % seed)
	var args: Array = [true, 1, [] as Array]
	var a0 := init_args()
	# leaps_ is the last but two (T6C's door_time_ and OC1's clinic_once_ follow it, left off here).
	while args.size() < int(a0[0]) - 3:
		args.append(false)
	args.append(true)
	args.append(false)
	args.append(false)
	var rules: HostRules = Callable(HostRules, "new").callv(args)
	var host := Host.new(net.connect_peer("host"), seed, ids, 0.0, Callable(rules, "prepare"), Callable(rules, "step"))
	host.set_tuning({&"move.leaps": 1.0}, 1)
	var clients: Array[Client] = []
	for id in ids:
		var tr := net.connect_peer(id)
		for pair: Array in [["host", id], [id, "host"]]:
			net.set_link(pair[0], pair[1], Transport.LinkConfig.make(0.09, 0.02))
		clients.append(Client.new(tr, "host", id, 0.0))
	var bodies: Array = [null, null]
	var hop_t := [INF, INF]
	var g := 0.0
	var b_saw_air := false
	var b_heard := false
	var tanks: Array = [Stamina.fresh_stamina(), Stamina.fresh_stamina()]
	for step in 60 * 8:
		g += DT
		net.now = g
		host.update(g)
		for i in 2:
			var c := clients[i]
			c.receive(g)
			var lf := Client.LocalFrame.new()
			lf.body = bodies[i] if bodies[i] != null else Move.Body.make(0.0, 0.0, 0, 0.0)
			lf.eye = 1.65
			tanks[i] = c.correct_stamina(tanks[i])
			lf.stamina = tanks[i]
			# Player a hops at 4 s (as client/play_link.gd does: the flag while in the air, the tank paid at once).
			if i == 0 and step == 240 and c.tuning != null and Leap.can_hop(tanks[i], false, false, false, c.tuning):
				hop_t[0] = 0.0
				tanks[i] = Leap.spend(tanks[i], c.tuning)
			hop_t[i] += DT
			lf.hop = hop_t[i] < Leap.time(c.tuning)
			var f := c.frame(g, lf)
			if f.placed != null:
				bodies[i] = f.placed
			if i == 1 and c.latest != null:
				for p: Dictionary in c.latest["players"]:
					if str(p["id"]) == "a" and p.get("air", false) == true:
						b_saw_air = true
				for e: Dictionary in c.events:
					if str(e.get("type", "")) == "landed" and str(e.get("playerId", "")) == "a":
						b_heard = true
	t.check(hop_t[0] < 100.0, "player a hopped on their screen")
	t.check(event_types(host).count("hopped") == 1 and event_types(host).count("landed") == 1, "the host took the hop and landed it once")
	t.check(b_saw_air, "player b's screen had player a in the air")
	t.check(b_heard, "player b's screen got the landing")
	var ha := Run._player_in(host.state.players, "a")
	t.check(ha != null and bodies[0] != null and ha.body.same(bodies[0]), "after the landing the host has player a where their screen has them")
	t.check(absf(host.stamina_of("a").level - (tanks[0] as Stamina.Stamina).level) < 0.03, "and the tanks agree (%.3f, %.3f)" % [host.stamina_of("a").level, (tanks[0] as Stamina.Stamina).level])
