# AG1. The quota can be reached deep in the garden, long before anyone calls.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Hearing = preload("res://tests/prop_hearing.gd")
const Trunks = preload("res://tests/prop_trunk_tags.gd")
const Tags = preload("res://sim/dangers/trunk_tags.gd")
const Cycles = preload("res://tests/prop_cycles.gd")
const HostRules = preload("res://net/host_rules.gd")
const Harness = preload("res://tests/net_harness.gd")
const Protocol = preload("res://net/protocol.gd")
const Garden = preload("res://client/arboretum_view.gd")
const Hints = preload("res://tests/prop_hints.gd")
const DT := 0.05

static func garden(seed_text: String, enabled := true) -> Run.RunState:
	var s := Hearing.garden_run(["p0"] as Array[String], {"p0": Hearing.at(20, 20)}, Hearing.at(60, 60), true, Hearing.field(seed_text))
	s = Run.with_quota(s)
	s.floor_earned = s.floor_needed
	return Run.with_garden_blackout(s) if enabled else s

static func tick(s: Run.RunState, call := false) -> Run.RunStep:
	var p := s.players[0]
	var i := Hearing.input(p.id, p.body, &"creep")
	if call:
		i.body = Hearing.at(s.car.door_x, s.car.door_z)
		i.call = true
	return Run.step_run(s, Hearing.one(i), DT)

func test_only_real_floor_pay(t: T) -> void:
	var old := garden("off", false)
	t.check(not old.garden_blackout and tick(old).state.blink == null, "old runs retain call timing")
	var s := garden("pay")
	s.day_earned = 100000
	s.floor_earned -= 0.01
	s = tick(s).state
	t.check(not s.quota_met and s.blink == null, "day pay and partial floor credits do not trip it")
	s.floor_earned = s.floor_needed
	var r := tick(s)
	t.check(r.state.quota_met and r.state.blink != null and r.state.blink.announced and not Run.blacked_out(r.state), "warning on quota tick")
	t.eq(Hearing.events_of(r.events, "blinkSoon").size(), 1, "one audible warning")
	t.eq(r.state.phase, &"away", "no automatic lift")
	s = garden("free")
	s.quota = false
	t.check(tick(s).state.blink == null, "quota disabled")
	s = Run.with_garden_blackout(Run.create_run("clinic", ["p0"] as Array[String], [], false, true))
	s.floor_earned = s.floor_needed
	s = tick(s).state
	t.check(s.quota_met and s.blink == null, "same pay in the Clinic leaves the lamps alone")

func test_live_crew_reading(t: T) -> void:
	var bodies := {"a": Hearing.at(14, 36), "b": Hearing.at(14, 40)}
	var s := Hearing.garden_run(["a", "b"] as Array[String], bodies, Hearing.at(27, 39))
	s = Run.with_garden_blackout(Run.with_quota(s))
	s.floor_earned = s.floor_needed - 1.0
	for k in 440:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			if p.status == &"ok":
				var i := Hearing.input(p.id, bodies[p.id], &"creep", p.id == "b")
				i.emote_sound = p.id == "a" and k == 60
				ins.append(i)
		var r := Run.step_run(s, ins, DT)
		s = r.state
		if s.quota_met:
			t.check(not Hearing.events_of(r.events, "readingClosed").is_empty(), "real recording pays on this tick")
			t.check(Hearing.events_of(r.events, "blinkSoon").size() == 1 and s.phase == &"away", "crew still out when it flickers")
			return
	t.check(false, "the second player never finished a paying recording")

func test_clock_and_lift(t: T) -> void:
	var times := {}
	for n in 12:
		var seed_text := "cut-%d" % n
		var s := tick(garden(seed_text)).state
		if s.blink == null:
			t.check(false, "missing warning")
			return
		var b := s.blink
		var wait := b.at - s.t
		t.check(wait >= 10.0 and wait <= 15.0, "10 to 15 seconds")
		t.eq(tick(garden(seed_text)).state.blink.at, b.at, "same seed repeats")
		times[wait] = true
		if n > 1:
			continue
		var count := 0
		for k in range(1, roundi(wait / DT) + 1):
			var r := tick(s, n == 0 and k == 1)
			count += Hearing.events_of(r.events, "blinkStart").size()
			s = r.state
			t.check(s.blink != null and s.blink.at == b.at and Run.blacked_out(s) == (k == roundi(wait / DT)), "no early outage, restart or delay")
		t.eq(count, 1, "one cut")
		if n == 1:
			for k in 400:
				s = tick(s).state
			t.check(s.phase == &"away" and Run.blacked_out(s), "still dark twenty seconds later with no call")
			s = tick(s, true).state
		t.check(s.phase == &"coming" and Run.blacked_out(s), "call works without relighting")
		for k in 2000:
			var r := tick(s)
			s = r.state
			if s.phase == &"boarding":
				t.eq(Hearing.events_of(r.events, "blinkEnd").size(), 1, "lights return with the car")
				break
			if not Run.blacked_out(s):
				t.check(false, "dark through the wait")
				break
		t.check(s.phase == &"boarding" and s.blink == null, "no outage left on arrival")
	t.check(times.size() >= 4, "the wait varies by floor seed")

func test_ring_test_still_required(t: T) -> void:
	var rig := Trunks.Rig.new("rt-words", ["a"] as Array[String])
	rig.s = Run.with_garden_blackout(Run.with_quota(rig.s))
	rig.s.phase = &"away"
	rig.s.players[0].aboard = false
	rig.s.floor_earned = rig.s.floor_needed
	rig.tick(305)
	t.check(Run.blacked_out(rig.s) and Run.job_missing(rig.s), "lights fail with the Ring Test still open")
	var r := tick(rig.s, true)
	t.check(r.state.phase == &"away" and Hearing.events_of(r.events, "callRefused").size() == 1, "pay never bypasses the job")
	rig.s = r.state
	var n := rig.hollow()
	rig.strike("a", n)
	rig.tick(roundi(Tags.DELAY / DT))
	rig.hold("a", n, Tags.HANG)
	t.check(not Run.job_missing(rig.s) and Run.blacked_out(rig.s), "the crew can finish the job in the dark")
	t.eq(tick(rig.s, true).state.phase, &"coming", "then the car comes")

func test_wire_and_cues(t: T) -> void:
	var h := Harness.new("ag1", 1, Harness.zero())
	var s := tick(garden("net")).state
	if s.blink == null:
		t.check(false, "missing warning on host")
		return
	h.host.state.blink = s.blink
	var c := Protocol._V.new()
	var warn := Protocol.dec_world(c, Protocol.enc_world(h.host.world()))
	t.check(not c.bad and warn.blink.announced and warn.blink.endsAt == null, "warning on wire")
	var b := s.blink
	t.check(Garden.failing_light(b.warn, b.warn) < 0.8 and Garden.failing_light(b.warn, b.warn - 0.7) > 0.9, "immediate dip and recovery")
	t.check(Garden.failing_light(b.warn, 0.2) < 0.45, "lamps fading before cut")
	var events: Array[Dictionary] = []
	Run._step_blink(s, b.at, events)
	h.host.state.blink = s.blink
	var dark := Protocol.dec_world(c, Protocol.enc_world(h.host.world()))
	t.check(not c.bad and dark.blink.endsAt != null, "active outage on wire")
	for m in h.machines:
		var client := m.client
		if m == h.machines[0]:
			client.latest = warn
			client._learn_blink(warn)
			t.check(not client._is_dark(0.0, [])[0], "lit during warning")
		client.latest = dark
		client._learn_blink(dark)
		t.check(client._is_dark(b.at + 120.0, [])[0], "late join and ongoing client stay dark")
		client.latest = {"blink": null, "ht": b.at + 121.0}
		client._learn_blink(client.latest)
		client._learn_blink(dark)
		t.check(not client._is_dark(b.at + 121.0, [])[0], "old packets cannot restart the blackout")
	var pa := Hints.new()._make("garden")
	pa.on_events(events)
	t.check(pa.blackout_on and pa.request_log.is_empty(), "no announcement that the car is coming")
	pa.on_events([{"type": "blinkStart", "blackout": true, "len": 12.0}])
	t.check(not pa.request_log.is_empty(), "ordinary blackout still has its line")
	pa.free()

func test_near_footing_only(t: T) -> void:
	var view := Garden.new()
	var lamp := OmniLight3D.new()
	lamp.omni_range = 4.0
	lamp.light_energy = 1.8
	var eye := Vector3(24, 1.65, 36)
	view.show_footing(false, eye, lamp)
	t.check(view._footing == null, "no extra lamp before the outage")
	view.show_footing(true, eye, lamp)
	var pool := view._footing
	t.check(pool.visible and not pool.shadow_enabled and pool.light_cull_mask == Garden.FOOTING_LAYER, "only the ground receives the pool")
	t.check(pool.omni_range >= 3.0 and pool.omni_range < 4.0 and pool.light_energy > lamp.light_energy, "short diffuse light reaches the next steps")
	for mat: String in ["moss", "litter", "gravel", "stick"]:
		t.check(Garden.is_footing(mat), "read the surface before touching " + mat)
	for mat: String in ["brick", "leaf", "bark", "thicket", "glass"]:
		t.check(not Garden.is_footing(mat), "no spill on " + mat)
	lamp.omni_range = 2.5
	lamp.light_energy = 0.3
	view.show_footing(true, eye + Vector3.RIGHT, lamp)
	t.check(pool == view._footing and pool.position.x == 25 and pool.omni_range <= 2.5 and pool.light_energy < 0.5, "moves with the player and honors pressure and flicker")
	lamp.visible = false
	view.show_footing(true, eye, lamp)
	t.check(not pool.visible, "dead lamps stay dead")
	lamp.visible = true
	view.show_footing(true, eye, lamp)
	view.show_footing(false, eye, lamp)
	t.check(not pool.visible, "no spill after the doors open")
	view.free()
	lamp.free()

func test_room_switch(t: T) -> void:
	t.check(not HostRules.new(true, 5).garden_blackout, "old hosts default off")
	var rules := Cycles.rules_with(5, ["quota_", "garden_blackout_"] as Array[String])
	var s := rules.prepare(Run.create_run("room", ["p0"] as Array[String], rules.deck))
	t.check(s.copy().garden_blackout and s.quota, "real host flag reaches the run")
	for path: String in ["res://server/room.gd", "res://net/local_room.gd"]:
		t.check(FileAccess.get_file_as_string(path).contains("HostRules.garden_blackout_by_arg()"), "room opts in")
