# MOVE1 stage 2: falls off the Hanging Ward's open edges with the host (net/host.gd fall_pending, sim/ward/state.gd fell),
# through the game's own player path (client/play_link.gd, client/ward/floor.gd) over in-memory links, as
# tests/prop_ward_walk_net.gd walks. With move.leaps 1:
#   1. creeping sideways at a walkway's edge holds the walker at the lip, on the host and the screen;
#   2. walking off it is a fall into the web: the host takes it, the Rigger hears it, the walker is caught and hung as
#      his catch hangs a player, and the screen and the host agree on where they are; the other screen sees it;
#   3. the same with delay on both links;
#   4. with move.leaps 0 the same walk is held at the edge, as before;
#   5. the host's own (trusted) player falls the same way.
# MOVE2: a fall into the web hangs at once and is marked a fall (no bundle carried in his hand, no roar of his); a fall
# made while turning, with 200 ms each way, is taken without a single refused input; a claim the walker could not have
# made is refused and the screen is put back at once, for the host's own player too.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const Run = preload("res://sim/run.gd")
const Transport = preload("res://net/transport.gd")
const Ward = preload("res://sim/ward/state.gd")
const Footing = preload("res://sim/ward/footing.gd")
const Host = preload("res://net/host.gd")
const Move = preload("res://sim/move.gd")
const Protocol = preload("res://net/protocol.gd")
const Main = preload("res://client/main.gd")

const DT := 1.0 / 60.0

static func frame(rig: WalkNet.Rig, creep: bool) -> void:
	rig.now += DT
	rig.net.now = rig.now
	rig.host.update(rig.now)
	for s in rig.screens:
		s.link.step(rig.now, {"dt": DT, "f": s.f, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "use": s.use, "creep": creep and s.id == "ann", "hfov": 90.0, "vfov": 70.0})
		rig._ward_frame(s)

## The walkway span whose middle is nearest the lift (not the drawbridge), its middle's feet and the way off its side.
static func near_span(w: Ward) -> Array:
	var best: Array = []
	var bd := INF
	for span: Dictionary in w.footing.spans:
		if span.shortcut:
			continue
		var a: Vector3 = span.from
		var b: Vector3 = span.to
		var mid := a.lerp(b, 0.5)
		var d := mid.distance_to(w.lift_door())
		var y := w.footing.walking_height(Vector2(mid.x, mid.z), mid.y, false)
		if d < bd and is_finite(y):
			var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
			var off := Vector2(-dir.y, dir.x)
			# The side that falls (nothing within a step below a metre out).
			for sg: float in [1.0, -1.0]:
				var p := Vector2(mid.x, mid.z) + off * sg * 1.2
				if not is_finite(w.footing.height_at(p, false)):
					bd = d
					best = [Vector3(mid.x, y, mid.z), off * sg]
					break
	return best

static func scenario(t: T, run_seed: String, config: Transport.LinkConfig, leaps: float, trusted := false, turn := 0.0) -> void:
	var rig := WalkNet.Rig.new(run_seed, config)
	# The host's own player (playing alone, or the host's seat) is trusted: its falls are taken the same way.
	if trusted:
		rig.host._trusted = {"ann": true}
	rig.host.state = Run.with_tuning(rig.host.state, {&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0,
		&"rigger.open_heard": 0.0, &"move.leaps": leaps, &"move.stumble_time": 0.8})
	rig.host.set_tuning({&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0, &"move.leaps": leaps, &"move.stumble_time": 0.8}, 1)
	WalkNet._settle(rig, 1.0)
	var ann := rig.screens[0]
	var bob := rig.screens[1]
	var w := rig.ward()
	var tag := "%s leaps %d%s%s" % [run_seed, int(leaps), " trusted" if trusted else "", " turning" if turn != 0.0 else ""]
	if not t.check(w != null and ann.floor != null and ann.link.body != null, "%s: on the Ward" % tag):
		rig.close()
		return
	var spot := near_span(w)
	if not t.check(not spot.is_empty(), "%s: a walkway with a drop beside it" % tag):
		rig.close()
		return
	var path := WalkNet.route(WalkNet.Rig.model(ann), WalkNet.Rig.feet(ann), [spot[0]] as Array[Vector3], 0.15)
	if not t.check(path.size() > 3 and WalkNet.walk(rig, ann, path, func() -> void: pass) > 0, "%s: walked to the walkway" % tag):
		rig.close()
		return
	WalkNet._settle(rig, 0.5)
	var on_deck := WalkNet.Rig.feet(ann)
	# MOVE2 (S6): the screen's stumble holds as long as the host's move.stumble_time says.
	t.check(absf(ann.floor.stumble_hold - 0.8) < 1e-6, "%s: the screen's stumble hold is the host's setting (%.2f s)" % [tag, ann.floor.stumble_hold])
	var side: Vector2 = spot[1]
	ann.yaw = atan2(-side.x, -side.y)
	# 1. Creeping sideways: held at the lip.
	ann.f = 1.0
	for i in 90:
		frame(rig, true)
	ann.f = 0.0
	for i in 30:
		frame(rig, true)
	var lip := WalkNet.Rig.feet(ann)
	t.check(absf(lip.y - on_deck.y) < 0.05 and not w.webbed.has("ann"), "%s: creeping off the side holds at the lip (%.2f m down)" % [tag, on_deck.y - lip.y])
	t.check(rig.host_body("ann").distance_to(lip) < 0.05, "%s: and the host has them there" % tag)
	# 2. Walking off (MOVE2: turning as they go, when `turn`: from half a radian one way, swinging through the other).
	ann.f = 1.0
	var clamped0 := rig.host.stats.clamped_inputs
	var places0 := int(rig.host._players["ann"].place["seq"]) if rig.host._players["ann"].place != null else 0
	if turn != 0.0:
		ann.yaw += 0.5 * signf(turn)
	for i in (120 if turn != 0.0 else 60):
		if turn != 0.0:
			ann.yaw -= turn * DT
		frame(rig, false)
		if w.webbed.has("ann"):
			break
	ann.f = 0.0
	var fell := false
	for le in rig.host.event_log:
		if str(le.e["type"]) == "ward_fell" and str(le.e.get("id", "")) == "ann":
			fell = true
	if leaps < 0.5:
		t.check(not fell and absf(WalkNet.Rig.feet(ann).y - on_deck.y) < 0.05, "%s: switched off, walking off the side is held on the deck as before" % tag)
		rig.close()
		return
	t.check(fell, "%s: the host took a fall" % tag)
	# MOVE2: the screen sent the lip it stepped off from, on the deck, just before the fall.
	var lip_sent: Move.Body = ann.link.client().last_lip_sent
	t.check(lip_sent != null and absf(lip_sent.y - on_deck.y) < 0.05, "%s: the screen sent its lip first (%s)" % [tag, str(lip_sent)])
	# MOVE2: no input of the walk off was refused, and the host did not have to put them anywhere else.
	t.eq(rig.host.stats.clamped_inputs - clamped0, 0, "%s: no input of the walk off refused" % tag)
	var places1 := int(rig.host._players["ann"].place["seq"]) if rig.host._players["ann"].place != null else 0
	t.check(places1 - places0 <= 1, "%s: placed only where they hang (%d placements)" % [tag, places1 - places0])
	# MOVE2: hung at once, marked a fall: nothing carried in his hand, no roar of his on any screen.
	var web_row: Dictionary = w.webbed.get("ann", {})
	t.check(web_row.get("fall", false) == true and absf(float(web_row.get("hangAt", -1.0)) - float(web_row.get("caughtAt", -2.0))) < 1e-6,
		"%s: a fall hangs at once, marked a fall (caught %.2f, hung %.2f)" % [tag, float(web_row.get("caughtAt", -1.0)), float(web_row.get("hangAt", -1.0))])
	var wire_row: Variant = ((w.extras().get("web", {}) as Dictionary).get("ann"))
	t.check(wire_row is Dictionary and (wire_row as Dictionary).get("fall", false) == true, "%s: the screens are told it was a fall" % tag)
	var roars := 0
	var caught_seen := 0
	for le in rig.host.event_log:
		if str(le.e["type"]) == "caught" and str(le.e.get("playerId", "")) == "ann":
			caught_seen += 1
			if Main.caught_roar(le.e):
				roars += 1
	t.check(caught_seen == 1 and roars == 0, "%s: caught once, and no screen plays his roar for it (%d caught, %d roars)" % [tag, caught_seen, roars])
	for i in ceili(3.5 / DT):
		frame(rig, false)
	var hung := w.hung("ann", rig.host.state.t)
	t.check(w.webbed.has("ann") and hung, "%s: into the web, hung as his catch hangs a player" % tag)
	var hp := Run._player_in(rig.host.state.players, "ann")
	t.check(hp != null and hp.status == &"caught", "%s: the run has them caught (%s)" % [tag, hp.status if hp != null else "?"])
	WalkNet._settle(rig, 0.6)
	t.check(rig.host_body("ann").distance_to(WalkNet.Rig.feet(ann)) <= 0.05, "%s: the screen and the host agree where they hang (%.3f m)" % [tag, rig.host_body("ann").distance_to(WalkNet.Rig.feet(ann))])
	var seen: Variant = null
	for row: Dictionary in WalkNet.Rig.latest(bob).players:
		if str(row.id) == "ann":
			seen = row
	t.check(seen != null and str(seen.status) == "caught", "%s: the other screen sees them caught" % tag)
	var heard := false
	for le in rig.host.event_log:
		if str(le.e["type"]) in ["ward_line_loaded", "ward_heard", "ward_chase", "ward_hear"]:
			heard = true
	t.note("%s: Rigger events after the fall: %s" % [tag, str(heard)])
	rig.close()

func test_falls_with_the_host(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		scenario(t, "late-5", Transport.LinkConfig.make(0.0), 1.0)
		scenario(t, "wn3-a", Transport.LinkConfig.make(0.09, 0.02), 1.0)
		scenario(t, "late-5", Transport.LinkConfig.make(0.0), 0.0)
		scenario(t, "wn3-b", Transport.LinkConfig.make(0.0), 1.0, true))

## MOVE2: falls made while turning, with 200 ms each way and without, for a networked player and the host's own.
func test_turning_falls_are_taken(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		scenario(t, "late-5", Transport.LinkConfig.make(0.2, 0.03), 1.0, false, 1.4)
		scenario(t, "wn3-a", Transport.LinkConfig.make(0.0), 1.0, false, -1.4)
		scenario(t, "wn3-b", Transport.LinkConfig.make(0.2), 1.0, true, 1.4))

## MOVE2: a fall the walker could not have made (a landing far out past the edge, not one step off the feet the host
## has) is refused, and the host puts the screen back at once where it has them, for a networked player and its own.
func test_a_dishonest_fall_is_put_back_at_once(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		for trusted: bool in [false, true]:
			var rig := WalkNet.Rig.new("late-5", Transport.LinkConfig.make(0.0))
			if trusted:
				rig.host._trusted = {"ann": true}
			rig.host.set_tuning({&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0, &"move.leaps": 1.0}, 1)
			WalkNet._settle(rig, 1.0)
			var ann := rig.screens[0]
			var w := rig.ward()
			var spot := near_span(w)
			var path := WalkNet.route(WalkNet.Rig.model(ann), WalkNet.Rig.feet(ann), [spot[0]] as Array[Vector3], 0.15)
			WalkNet.walk(rig, ann, path, func() -> void: pass)
			WalkNet._settle(rig, 0.5)
			var hp: Host.HostPlayer = rig.host._players["ann"]
			var held := rig.host_body("ann")
			var side: Vector2 = spot[1]
			var out := Vector2(held.x, held.z) + side * 1.6
			var m: Dictionary = Protocol.decode(ann.link.client().last_input)
			m["seq"] = int(hp.last_seq) + 1
			m["placeAck"] = int(hp.place["seq"]) if hp.place != null else 0
			m["body"] = Move.Body.make(out.x, out.y, 0, held.y - Ward.WEB_DROP)
			var seq0 := int(m["placeAck"])
			rig.host._on_input(hp, m, rig.now)
			var tag := "trusted" if trusted else "networked"
			t.check(rig.host_body("ann").distance_to(held) < 0.02 and hp.fall_pending.is_empty(), "%s: a fall it could not have made is refused (held %s)" % [tag, str(rig.host_body("ann"))])
			t.check(hp.place != null and int(hp.place["seq"]) == seq0 + 1, "%s: and the host puts the screen back at once" % tag)
			WalkNet._settle(rig, 0.3)
			t.check(not w.webbed.has("ann") and WalkNet.Rig.feet(ann).distance_to(held) < 0.05, "%s: the screen stands where the host has them" % tag)
			rig.close())

## A short fall and a storey's fall inside the lift's house (put on the host as a fall it took): a stumble holds the
## body a moment; down is the down every floor has, healed by a crewmate holding F beside them.
func test_stumble_and_down_on_the_ward(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var rig := WalkNet.Rig.new("late-5", Transport.LinkConfig.make(0.0))
		var tune := {&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0, &"move.leaps": 1.0}
		rig.host.set_tuning(tune, 1)
		WalkNet._settle(rig, 1.0)
		var w := rig.ward()
		var ann := rig.screens[0]
		var bob := rig.screens[1]
		t.check(rig.host.state.downs, "the Ward's run has the down rule")
		# A floor spot just out of the lift (in its house), a walker's, not aboard.
		var g := w.lift_door() + Vector3(0.0, 0.0, 1.5)
		g.y = w.footing.walking_height(Vector2(g.x, g.z), g.y, false)
		t.check(is_finite(g.y) and w.walk_clear(g, g), "a spot a walker stands on")
		var gb := Move.Body.make(g.x, g.z, 0, g.y)
		rig.host.place_player("ann", gb)
		rig.host.place_player("bob", Move.Body.make(g.x + 0.6, g.z, 0, g.y))
		WalkNet._settle(rig, 0.5)
		# The stumble.
		var hp: Host.HostPlayer = rig.host._players["ann"]
		hp.fall_pending = [g + Vector3(0, 1.0, 0), g]
		WalkNet._settle(rig, 0.1)
		var t0 := rig.host.state.t
		t.check(hp.stumble_until > t0 and hp.stumble_until <= t0 + 0.6, "1 m: a stumble, held half a second")
		var down0 := Run._player_in(rig.host.state.players, "ann").status
		t.eq(down0, &"ok", "a stumble is not down")
		WalkNet._settle(rig, 1.0)
		# The storey.
		hp.fall_pending = [g + Vector3(0, 2.5, 0), g]
		WalkNet._settle(rig, 0.2)
		var p := Run._player_in(rig.host.state.players, "ann")
		t.eq(p.status, &"down", "2.5 m: down where they land")
		var d: Variant = rig.host.state.down.get("ann")
		t.check(d != null and String(d.by) == "fall", "down by a fall, on the usual clock (until %.1f)" % (d.until if d != null else -1.0))
		var seen := ""
		for row: Dictionary in WalkNet.Rig.latest(ann).players:
			if str(row.id) == "ann":
				seen = str(row.status)
		t.eq(seen, "down", "their own screen has them down (the down screen)")
		# Bob heals them: F held beside them.
		bob.use = true
		WalkNet._settle(rig, Run.HEAL_TIME + 0.8)
		bob.use = false
		WalkNet._settle(rig, 0.3)
		t.eq(Run._player_in(rig.host.state.players, "ann").status, &"ok", "a crewmate's heal stands them up")
		rig.close())
