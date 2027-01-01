# AV7C: out of doors the Rigger must come close before he can grab somebody (sim/ward/roam.gd `near`; the run flag
# rigger_near). The owner, 27 Dec: "Yes, he must come close first". Proved here:
#   1. Off unless asked, and off he rears and takes from his lair as before; in the game's rooms; the last parameter.
#   2. Over seeds and walkways, today's layout and the game's: he rears and takes only out of his lair, with his shoulder
#      within rigger.reach_near of them and nothing solid between, by an independent measure of the line; every rear is
#      after they could see him, never sooner than eight seconds after he first reached them (two if they stood still),
#      and the arm comes the whole rigger.reach_pause after it.
#   3. One standing still far away is come to, not taken from his lair.
#   4. Getting out of reach while he rears: not taken; the chase goes on and the next rear has its whole pause.
#   5. A deck between is no reach, however near; where no surface brings him within reach he gives up, nobody taken.
#   6. Where they look changes nothing; a crewmate beside him is not taken for one far off; one who leaves, boards or is
#      taken otherwise ends the chase.
#   7. Indoors nothing changes.
#   8. The snapshot carries his reach through the wire, only with the flag on.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Roam = preload("res://sim/ward/roam.gd")
const G = preload("res://sim/ward/rigger_graph.gd")
const House = preload("res://sim/ward/house.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Settings = preload("res://sim/settings.gd")
const Grab = preload("res://tests/test_rigger_grab.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Run = preload("res://sim/run.gd")
const Wire = preload("res://net/ward_wire.gd")
const Transport = preload("res://net/transport.gd")
const DT := 0.05
const SEEDS := [12, 8143, 101, 2026, 77, 5]

static func _ward(seed_value: int, near := true, given := {}, game := false) -> Ward:
	var w := Ward.new(seed_value, Layout.options(null, true).merged({"homes": 1, "stairs": 1}) if game else {})
	w.crew_size = 4
	w.tuning = Settings.make(given) if not given.is_empty() else null
	w.enable_roam()
	w.roam.near = near
	w.leave(0.0)
	return w

## His shoulder to their chest (m), measured here, not by the rules.
static func _far(w: Ward, feet: Vector3) -> float:
	return (w.roam.at + Basis(w.roam.turn) * Vector3(0.2, 2.6, 2.4)).distance_to(feet + Vector3.UP * 1.25)

## Whether a house, a deck, a walkway or the lift stands on the line between, sampled every 3 cm to 0.35 m from them.
static func _something_between(w: Ward, feet: Vector3) -> bool:
	var g: G = w.roam.g
	var a: Vector3 = w.roam.at + Basis(w.roam.turn) * Vector3(0.2, 2.6, 2.4)
	var b := feet + Vector3.UP * 1.25
	var length := a.distance_to(b)
	for i in ceili(maxf(0.0, length - 0.35) / 0.03):
		var p := a.lerp(b, i * 0.03 / length)
		for k in g.ob_o.size():
			if g.ob_what[k][0] != "line" and p.distance_to(g.ob_o[k]) <= g.ob_r[k] and g.box_distance(k, p) < -0.01:
				if g.ob_what[k][0] in ["span", "joint"] and w.layout.bridges[int(g.ob_what[k][1])].kind == "winch" and not w.bridge_lowered:
					continue
				return true
	return false

## A chase after "prey", standing where `at` (seconds into it) says; `others` more rows. Every rear and contact as a row:
## what the independent measure says of him then.
static func _chase(w: Ward, from: float, seconds: float, at: Callable, others := {}) -> Dictionary:
	var now := from
	var out := {"rears": [], "contacts": [], "close": -1.0, "close_at": [], "gave": -1.0, "end": from, "cues": []}
	w.caught.clear()
	w.roam.start_chase("prey", now, [] as Array[Dictionary])
	while now < from + seconds:
		now += DT
		var feet: Vector3 = at.call(now - from)
		var crew := {"prey": {"position": feet, "sprint": false}}
		crew.merge(others)
		var evs := w.step(now, DT, 30.0, crew)
		if out.close < 0.0 and w.roam.out() and _far(w, feet) <= Settings.f(w.tuning, &"rigger.reach_near", 7.4) + 1e-4 and not _something_between(w, feet):
			out.close = now - from
		for e: Dictionary in evs:
			if e.kind in [&"rear", &"contact"]:
				var row := {"t": now - from, "far": _far(w, feet), "between": _something_between(w, feet), "out": w.roam.out(), "id": str(e.id), "reach_at": float(e.get("reach_at", -1.0)) - from}
				(out.rears if e.kind == &"rear" else out.contacts).append(row)
		out.end = now
		if not (out.contacts as Array).is_empty():
			break
		if w.encounter == &"lingering":
			out.gave = now - from
			break
	return out

static func _place(w: Ward) -> void:
	w.roam.from_node = w.roam.g.lair
	w.roam.to_node = -1
	w.roam.path = PackedInt32Array()
	w.roam.trip = &""
	w.roam.at = w.roam.g.pos[w.roam.g.lair]
	w.roam.turn = w.roam.g.rot[w.roam.g.lair]
	w.encounter = &"idle"
	w._last_pos.clear()

static func _middle(w: Ward, b: int) -> Vector3:
	var path: Array = w.layout.bridges[b].path
	return Grab._along(path, Grab._length(path) * 0.5)

# ---------------------------------------------------------------------------------------------

func test_off_unless_asked_and_off_as_before(t: T) -> void:
	var names: Array[String] = []
	for m: Dictionary in (HostRules as Script).get_script_method_list():
		if m.name == "_init":
			for a: Dictionary in m.args:
				names.append(str(a.name))
	t.eq(names[-5], "rigger_near_", "before RB1, the last parameter but NERVE3's nerve_recovery_ and DESK6's solo_desk_")
	t.eq(names[-6], "assignments_", "after BC1's")
	t.check(not HostRules.new(true, 1).rigger_near and not HostRules.new(true, 1).rigger_roam, "HostRules: off unless asked")
	var args: Array = [true, 1]
	for n: String in names.slice(2):
		args.append([] if n in ["deck_", "dangers_"] else n in ["late_floors_", "rigger_roam_", "rigger_near_"])
	t.check((HostRules.new.callv(args) as HostRules).rigger_near, "on with the crawling Rigger")
	args[names.find("rigger_roam_")] = false
	t.check(not (HostRules.new.callv(args) as HostRules).rigger_near, "never without him")
	t.check(HostRules.rigger_near_by_arg(), "the game's rooms ask for it unless started with rigger_near=0")
	HostRules.test_off = ["rigger_near"]
	t.check(not HostRules.rigger_near_by_arg(), "and then do not")
	HostRules.test_off = []
	for path: String in ["res://net/local_room.gd", "res://server/room.gd"]:
		t.check(FileAccess.get_file_as_string(path).contains("HostRules.rigger_near_by_arg()"), "%s asks for it" % path)
	# Off, he takes one who stands still from his lair, 3.5 s after the first cue, as before.
	var w := _ward(12, false)
	var r := _chase(w, 0.0, 20.0, func(_k: float) -> Vector3: return _middle(w, 2))
	t.check(r.contacts.size() == 1 and absf(float(r.contacts[0].t) - 3.55) < 0.11 and not r.contacts[0].out, "off: taken from his lair (%s)" % str(r.contacts))
	t.check(not w.snapshot(1.0).rigger.has("near"), "off: the snapshot is as it was")
	t.eq(Run.RunState.new().rigger_near, false, "a run is without it")
	t.check(Run.with_rigger_near(Run.RunState.new()).rigger_near and Run.with_rigger_near(Run.RunState.new()).copy().rigger_near, "with_rigger_near turns it on, and it is kept")

func test_the_host_gives_it_to_the_ward(t: T) -> void:
	for on: bool in [false, true]:
		var names: Array[String] = ["one"]
		var net := Transport.MemoryNetwork.new("av7c", Transport.LinkConfig.make(0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
		var rules := HostRules.new(false, 1, [])
		rules.rigger_roam = true
		rules.rigger_near = on
		var host := Host.new(net.connect_peer("host"), "av7c", names, 0.0, Callable(rules, "prepare"), Callable(rules, "step"), names)
		host.start_ward_review(8143)
		t.eq(host._ward_review.roam.near, on, "the Ward's Rigger has it as the rules say (%s)" % on)
		var s: Dictionary = host._ward_review.snapshot(1.0)
		var back := Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(s))))
		t.check(not back.is_empty() and back.rigger.has("near") == on, "through the wire (%s)" % str(back.get("rigger")))
		if on:
			t.check(is_equal_approx(back.rigger.near, 7.4), "his reach")
			var raw := Wire.encode(s)
			for bad: Variant in ["7", -1.0, NAN, 1000.0]:
				raw[-1].rigger[8] = bad
				t.check(Wire.decode(raw).is_empty(), "nothing else is taken there (%s)" % str(bad))

func test_only_close_with_nothing_between(t: T) -> void:
	var chases := 0
	var taken := 0
	var most := 0.0
	var soonest := INF
	var wrong: Array[String] = []
	for game: bool in [false, true]:
		for seed_value: int in SEEDS.slice(0, 1 if t.quick else SEEDS.size()):
			var w := _ward(seed_value, true, {}, game)
			var now := 0.0
			for b in (w.layout.bridges as Array).size():
				var path: Array = w.layout.bridges[b].path
				var length := Grab._length(path)
				# To and fro at a walk (never still), as tests/test_rigger_grab.gd _chase.
				var r := _chase(w, now, 60.0, func(k: float) -> Vector3: return Grab._along(path, length * 0.5 + sin(k * 1.6 / (length * 0.3)) * length * 0.3))
				now = float(r.end) + 1.0
				chases += 1
				var what := "seed %d%s walkway %d" % [seed_value, " (the game's)" if game else "", b]
				for row: Dictionary in r.rears + r.contacts:
					if not row.out or float(row.far) > 7.4 + 1e-3 or row.between:
						wrong.append("%s: %s" % [what, row])
					most = maxf(most, float(row.far))
				for row: Dictionary in r.rears:
					# (A turn back at the end of the walk is a moment's stillness, never two seconds.)
					soonest = minf(soonest, float(row.t) - float(r.close))
					if absf(float(row.reach_at) - float(row.t) - 1.5) > 1e-3:
						wrong.append("%s: a rear of %.2f s" % [what, float(row.reach_at) - float(row.t)])
				if not r.contacts.is_empty():
					taken += 1
					if absf(float(r.contacts[0].t) - float(r.rears[-1].reach_at)) > DT + 1e-3:
						wrong.append("%s: taken %.2f s after the pause" % [what, float(r.contacts[0].t) - float(r.rears[-1].reach_at)])
	t.check(wrong.is_empty(), "every rear and every grab out of his lair, within 7.4 m, nothing between, after the whole pause: %s" % str(wrong.slice(0, 4)))
	t.check(taken * 3 >= chases and taken > 0, "and he does take those who only walk to and fro (%d of %d)" % [taken, chases])
	t.check(soonest >= 8.0 - DT - 1e-3, "never a rear sooner than eight seconds after he first reached them (soonest %.2f)" % soonest)
	t.note("%d chases, %d taken, at most %.2f m from his shoulder, a rear at least %.2f s after he was first within reach" % [chases, taken, most, soonest])

func test_one_standing_far_off_is_come_to(t: T) -> void:
	var first := INF
	var least := INF
	var n := 0
	var got := 0
	for seed_value: int in SEEDS.slice(0, 2 if t.quick else SEEDS.size()):
		var w := _ward(seed_value)
		var now := 0.0
		for b in mini(3 if t.quick else 9, (w.layout.bridges as Array).size()):
			_place(w)
			if w.layout.bridges[b].kind == "winch":
				continue
			var feet := _middle(w, b)
			var r := _chase(w, now, 60.0, func(_k: float) -> Vector3: return feet)
			now = float(r.end) + 1.0
			n += 1
			got += 1 if not r.contacts.is_empty() else 0
			for row: Dictionary in r.contacts:
				first = minf(first, float(row.t))
				t.check(row.out and float(row.far) <= 7.4 + 1e-3 and not row.between, "seed %d walkway %d: taken from close by (%s)" % [seed_value, b, row])
			for row: Dictionary in r.rears:
				least = minf(least, float(row.t) - float(r.close))
	t.check(got * 10 >= n * 8, "standing still does not save them (%d of %d taken)" % [got, n])
	t.check(least >= Roam.CHASE_STILL - DT - 1e-3, "two seconds of stillness count from when he is within reach (least %.2f)" % least)
	t.check(first > 5.0, "he has to come from his lair first (soonest %.2f s)" % first)
	t.note("%d standing on walkways, %d taken, the soonest %.2f s after the first cue, a rear %.2f s or more after he reached them" % [n, got, first, least])

func test_out_of_reach_in_time_and_he_goes_on(t: T) -> void:
	var tried := 0
	var again := 0
	for seed_value: int in SEEDS.slice(0, 2 if t.quick else SEEDS.size()):
		var w := _ward(seed_value)
		var now := 0.0
		for b in (w.layout.bridges as Array).size():
			if w.layout.bridges[b].kind == "winch":
				continue
			_place(w)
			var path: Array = w.layout.bridges[b].path
			var length := Grab._length(path)
			var feet := _middle(w, b)
			var far_end := Grab._along(path, 0.0)
			# He rears at them; a quarter of a second before the arm they are at the walkway's end, 0.3 s after it back again.
			var seen := {"reach": INF, "caught": false, "chasing": false, "next": -1.0, "next_reach": -1.0, "own": 0.0}
			w.caught.clear()
			w.roam.start_chase("prey", now, [] as Array[Dictionary])
			var from := now
			var escaped := false
			while now < from + 60.0:
				now += DT
				var gone := now > float(seen.reach) - 0.25 and now < float(seen.reach) + 0.3
				var at := feet
				if gone:
					at = far_end if far_end.distance_to(w.roam.at) > Grab._along(path, length).distance_to(w.roam.at) else Grab._along(path, length)
				var evs := w.step(now, DT, 30.0, {"prey": {"position": at, "sprint": false}})
				for e: Dictionary in evs:
					if e.kind == &"rear" and seen.reach == INF:
						seen.reach = float(e.reach_at)
					elif e.kind == &"rear":
						seen.next = now
						seen.next_reach = float(e.reach_at)
					elif e.kind == &"contact":
						seen.caught = true
				if seen.reach < INF and w.encounter != &"rearing" and not escaped:
					escaped = true
					if w.roam.can_reach(at):
						break
					tried += 1
					t.check(not seen.caught and not w.caught.has("prey"), "seed %d walkway %d: out of his reach, not taken" % [seed_value, b])
					t.check(w.encounter == &"chasing" and w.roam.chase_id == "prey", "and he goes on after them (%s)" % w.encounter)
					t.check(w.snapshot(now).rigger.chase == "prey" and float(w.snapshot(now).rigger.reachAt) < 0.0, "with no grab under way")
				if seen.next >= 0.0 or seen.caught:
					break
			if seen.next >= 0.0:
				again += 1
				t.check(absf(float(seen.next_reach) - float(seen.next) - Roam.REACH_PAUSE) < 1e-3, "the next rear has its whole pause")
				t.check(float(seen.next) >= float(seen.reach) + Roam.ARM_BACK - DT, "after he has drawn his arm back")
			now += 1.0
	t.check(tried >= (3 if t.quick else 10) and again > 0, "got away %d times, reared at again %d times" % [tried, again])

func test_a_deck_between_is_no_reach(t: T) -> void:
	var under := 0
	for seed_value: int in SEEDS.slice(0, 2):
		var w := _ward(seed_value)
		var g: G = w.roam.g
		g.whole()
		for i in g.pos.size():
			if g.kind[i] != G.UNDER or not g.joined(i) or g.bridge_of[i] < 0:
				continue
			w.roam.from_node = i
			w.roam.to_node = -1
			w.roam.at = g.pos[i]
			w.roam.turn = g.rot[i]
			var feet := g.pos[i]
			feet.y = w.footing.height_at(Vector2(feet.x, feet.z), true)
			if not is_finite(feet.y) or feet.y < g.pos[i].y or _far(w, feet) > 7.4:
				continue
			under += 1
			if _something_between(w, feet) and w.roam.can_reach(feet):
				t.check(false, "seed %d pose %d: he reaches through the boards" % [seed_value, i])
		# In his lair never, however near.
		w.roam.from_node = g.lair
		w.roam.at = g.pos[g.lair]
		w.roam.turn = g.rot[g.lair]
		t.check(not w.roam.can_reach(w.roam.at + Basis(w.roam.turn) * G.SHOULDER), "in his lair he reaches nobody")
	t.check(under > 5, "he was right under a walkway %d times" % under)

## A place out of doors no pose of his reaches (keeping the gap): he comes, waits, and gives up; nobody is taken.
func test_he_gives_up_where_he_cannot_reach(t: T) -> void:
	var found := 0
	for seed_value: int in [12, 101, 77]:
		var w := _ward(seed_value, true, {&"rigger.chase_give_up": 20.0})
		var spot := _unreached(w)
		if not spot.is_finite():
			continue
		found += 1
		var r := _chase(w, 0.0, 90.0, func(_k: float) -> Vector3: return spot)
		t.check(r.rears.is_empty() and r.contacts.is_empty(), "seed %d: never reared at or taken at %s" % [seed_value, spot])
		t.check(absf(float(r.gave) - 20.0) < 0.2, "he gives up after GIVES UP A CHASE AFTER (%.2f s)" % r.gave)
		t.check(w.encounter == &"lingering" and w.roam.chase_id == "" and w.roam.at.distance_to(spot) < 25.0, "and stays there as after a search (%.1f m off)" % w.roam.at.distance_to(spot))
		var home := float(r.end)
		while home < float(r.end) + 90.0 and w.encounter != &"idle":
			home += DT
			w.step(home, DT, 30.0, {"prey": {"position": spot, "creep": true}})
		t.check(w.encounter == &"idle" and not w.roam.out(), "then goes home (%s)" % w.encounter)
		if t.quick:
			break
	t.check(found > 0, "such a place was found")

static func _unreached(w: Ward) -> Vector3:
	var g: G = w.roam.g
	g.whole()
	for site: Dictionary in w.layout.houses:
		var half := Vector2(float(site.w), float(site.d)) * 0.5 + Vector2.ONE * 0.8
		for k in 40:
			var turn := TAU * k / 40.0
			var p := Vector2(float(site.x), float(site.y)) + Vector2(clampf(cos(turn) * 20.0, -half.x, half.x), clampf(sin(turn) * 20.0, -half.y, half.y))
			var feet := Vector3(p.x, w.footing.height_at(p, false), p.y)
			if not is_finite(feet.y) or not w.walk_clear(feet, feet) or w.in_lift(feet) or w.roam.house_holding(feet) >= 0:
				continue
			var torso := feet + Vector3.UP * 1.25
			var among := g.between(torso, 7.4, false)
			var any := false
			# On his way he may pass within reach for a moment: one with nothing near a pose, by a margin.
			for i in g.pos.size():
				if g.pos[i].distance_to(torso) < 12.0 and g.joined(i) and is_finite(g.arm_way(g.pos[i], g.rot[i], torso, 7.4, among)):
					any = any or g.pos[i].distance_to(torso) >= 5.5
			if not any:
				return feet
	return Vector3.INF

func test_looking_away_and_others_change_nothing(t: T) -> void:
	var ends: Array[String] = []
	for looks: float in [0.0, PI]:
		var w := _ward(12)
		var feet := _middle(w, 1)
		var log := PackedStringArray()
		w.roam.start_chase("prey", 0.0, [] as Array[Dictionary])
		for k in 500:
			var evs := w.step((k + 1) * DT, DT, 30.0, {"prey": {"position": feet, "yaw": looks, "pitch": looks * 0.2}})
			log.append(JSON.stringify([w.snapshot((k + 1) * DT), evs]))
		t.check(w.caught.has("prey"), "taken")
		ends.append("|".join(log))
	t.check(ends[0] == ends[1], "tick by tick the same, whichever way they look")
	# One he does not chase stands within his reach the whole time; the one he chases is far off.
	var w := _ward(12, true, {&"rigger.chase_top": 1.0, &"rigger.crawl_speed": 0.5, &"rigger.chase_gain": 0.0})
	var g: G = w.roam.g
	g.whole()
	var best := -1
	var bystander := _middle(w, 1)
	for i in g.pos.size():
		if g.joined(i) and g.kind[i] != G.LAIR and g.pos[i].distance_to(bystander + Vector3.UP * 1.25) >= 6.0 and is_finite(g.arm_way(g.pos[i], g.rot[i], bystander + Vector3.UP * 1.25, 7.4, g.between(bystander + Vector3.UP * 1.25, 7.4, false))):
			best = i
			break
	if t.check(best >= 0, "a place to reach the bystander from"):
		w.roam.from_node = best
		w.roam.at = g.pos[best]
		w.roam.turn = g.rot[best]
		w.encounter = &"lingering"
		var prey := bystander
		for b in (w.layout.bridges as Array).size():
			if w.layout.bridges[b].kind != "winch" and _middle(w, b).distance_to(bystander) > prey.distance_to(bystander):
				prey = _middle(w, b)
		t.check(w.roam.can_reach(bystander) and not w.roam.can_reach(prey), "one within reach, one %.0f m off" % prey.distance_to(bystander))
		var r := _chase(w, 0.0, 10.0, func(_k: float) -> Vector3: return prey, {"friend": {"position": bystander, "sprint": false}})
		t.check(r.rears.is_empty() and w.caught.is_empty(), "he rears at neither: not at the one near him, nor for the one far off")

func test_the_chase_ends_with_its_prey(t: T) -> void:
	for how: String in ["gone", "aboard", "inactive", "caught"]:
		for when: StringName in [&"chasing", &"rearing"]:
			var w := _ward(12)
			var feet := _middle(w, 1)
			w.roam.start_chase("prey", 0.0, [] as Array[Dictionary])
			var now := 0.0
			var ended := false
			var took := false
			while now < 40.0 and not (ended and now > 38.0):
				now += DT
				ended = ended or w.encounter == when and now > 2.0
				var row := {"position": feet, "active": not (ended and how == "inactive"), "aboard": ended and how == "aboard"}
				if ended and how == "caught" and not w.caught.has("prey"):
					w.caught.append("prey")
				var evs := w.step(now, DT, 30.0, {} if ended and how == "gone" else {"prey": row})
				for e: Dictionary in evs:
					took = took or e.kind == &"contact"
				if ended and w.encounter == &"lingering":
					break
			t.check(ended and not took and w.encounter == &"lingering" and w.roam.chase_id == "", "%s while %s: the chase ends, nobody taken (%s)" % [how, when, w.encounter])

func test_indoors_as_before(t: T) -> void:
	for game: bool in [false, true]:
		var logs: Array[String] = []
		for near: bool in [false, true]:
			var w := _ward(8143, near, {}, game)
			var h := 2
			var o: Dictionary = w.houses[h].openings()[0]
			var probe: Vector3 = w.houses[h].probes_for(o)[w.houses[h].reachable_areas(o)[0]]
			var feet := w.houses[h].to_world(Vector3(probe.x, 0.0, probe.z))
			var log := PackedStringArray()
			for k in 700:
				var evs := w.step((k + 1) * DT, DT, 30.0, {"one": {"position": feet, "sprint": k < 60}})
				var snap := w.snapshot((k + 1) * DT)
				(snap.rigger as Dictionary).erase("near")
				log.append(JSON.stringify([snap, evs]))
			logs.append("|".join(log))
			t.check(w.caught.has("one") or w.encounter != &"idle", "he came to the house")
		t.check(logs[0] == logs[1], "a house is hunted tick by tick as without it (%s)" % ("the game's homes" if game else "today's"))

## tests/prop_settings.gd test_rigger_near_numbers.
static func settings_proof(t: T) -> void:
	# One place of his, his shoulder between 5 and 7.4 m from them with nothing between: within reach as the row says.
	var feet := Vector3.ZERO
	for metres: float in [7.4, 5.0]:
		var w := _ward(12, true, {&"rigger.reach_near": metres})
		feet = _middle(w, 1)
		var g: G = w.roam.g
		g.whole()
		var torso := feet + Vector3.UP * 1.25
		var found := false
		for i in g.pos.size():
			if g.kind[i] == G.LAIR or not g.joined(i) or g.pos[i].distance_to(torso) > 11.0:
				continue
			w.roam.from_node = i
			w.roam.at = g.pos[i]
			w.roam.turn = g.rot[i]
			if _far(w, feet) > 5.5 and _far(w, feet) < 7.0 and not _something_between(w, feet):
				found = true
				break
		t.check(found and w.roam.can_reach(feet) == (metres > 7.0), "rigger.reach_near %.1f: %s from %.1f m" % [metres, "reaches" if metres > 7.0 else "does not reach", _far(w, feet)])
		t.eq(float(w.snapshot(1.0).rigger.near), metres, "and every screen is told")
	# Three metres is nearer than his body may come to most places: he follows, then gives up.
	var gave := []
	for secs: float in [10.0, 20.0]:
		var wg := _ward(12, true, {&"rigger.reach_near": 3.0, &"rigger.chase_gap": 15.0, &"rigger.chase_give_up": secs})
		gave.append(float(_chase(wg, 0.0, 60.0, func(_k: float) -> Vector3: return feet).gave))
	t.check(absf(gave[0] - 10.0) < 0.2 and absf(gave[1] - 20.0) < 0.2, "rigger.chase_give_up: he gives up after it (%s)" % str(gave))
