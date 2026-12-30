# WR5: two players press F at the same hide of the Hanging Ward's homes, and it has room for one. Whoever comes second is given
# the next hide in reach where the rules keep them in it, or else nothing at all: they are not put into a hide they are thrown
# out of in the same tick, and the Rigger hears nothing from a hide nobody got into. What a screen offers with nobody else there
# is always taken, and getting in fast is as loud as ever.
# Without the homes there are no hides and nothing changes.
# The rules on their own at every place beside every hide of whole Wards, then two real screens (client/play_link.gd with
# client/ward/hides_view.gd) against the real host, in both orders of the crew, at once and a tick apart, near and far off.
extends RefCounted

const T = preload("res://tests/t.gd")
const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const HidesView = preload("res://client/ward/hides_view.gd")
const HideView = preload("res://client/hide_view.gd")
const Ward = preload("res://sim/ward/state.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Move = preload("res://sim/move.gd")
const Transport = preload("res://net/transport.gd")

const DT := 0.05
const FRAME := 1.0 / 60.0
const GET_OUT := "F  GET OUT"

static func _ward(run_seed: String) -> Ward:
	var o := Layout.options(null, true)
	o["homes"] = 1
	o["stairs"] = 1
	var w := Ward.new(run_seed.hash(), o)
	w.crew_size = 4
	w.leave(0.0)
	return w

## Hide [house, hide] with nobody left out: as many in it as it holds, none of them a player of the test.
static func _full(w: Ward, house: int, hide: int) -> Dictionary:
	var rows := {}
	for n in int(w.houses[house].hides[hide].capacity):
		rows["in%d" % n] = {"house": house, "hide": hide, "heard": false}
	return rows

## What the rules pick for somebody at `feet` once hide [house, hide] is full: &"none", &"next" (another that keeps them) or
## &"far" (another too far off to).
static func _second(w: Ward, house: int, hide: int, feet: Vector3) -> StringName:
	w.hidden = _full(w, house, hide)
	var pick := w.hide_in_reach(feet)
	w.hidden = {}
	if int(pick[0]) < 0:
		return &"none"
	var spot := w.hide_feet_at(pick[0], pick[1])
	return &"next" if Vector2(feet.x - spot.x, feet.z - spot.z).length() <= Ward.HIDE_LEAVE else &"far"

## The places (feet), `grid` metres apart, where a body can stand and its screen offers hide [house, hide], nobody in any.
static func _offered(w: Ward, house: int, hide: int, grid: float) -> Array[Vector3]:
	var h := w.houses[house]
	var box: AABB = h.hides[hide].box
	var centre := box.get_center()
	var out: Array[Vector3] = []
	var n := ceili(1.4 / grid)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var q := h.to_world(Vector3(centre.x + ix * grid, box.position.y, centre.z + iz * grid))
			var y := w.footing.walking_height(Vector2(q.x, q.z), q.y, w.bridge_lowered)
			if not is_finite(y) or absf(y - q.y) > 0.3:
				continue
			q.y = y
			if HidesView.near(w, q, null) == [house, hide] and w.walk_clear(q, q):
				out.append(q)
	return out

## One tick of the rules with player p1 at `feet` pressing F fast: [the events' kinds of p1, the hide they are in after it ([] in
## none), whether he heard something].
static func _press(w: Ward, feet: Vector3, others: Dictionary, now: float) -> Array:
	w.hidden = others
	w.encounter = &"idle"
	w.resident_house = -1
	w._queued_house = -1
	w._step_at.clear()
	w._sprint_at.clear()
	w._last_pos.clear()
	w._stood.clear()
	w.arm = null
	var kinds: Array[StringName] = []
	for e in w.step(now, DT, 30.0, {"p1": {"position": feet, "hide": true, "hide_fast": true}}):
		if str(e.get("id", "")) == "p1":
			kinds.append(e.kind)
	var at: Array = [int(w.hidden.p1.house), int(w.hidden.p1.hide)] if w.hidden.has("p1") else []
	return [kinds, at, w.encounter != &"idle"]

func test_every_place_beside_every_hide(t: T) -> void:
	var n := {&"none": 0, &"next": 0, &"far": 0}
	var alone := 0
	for i in (3 if t.quick else 10):
		var w := _ward("wr5-%d" % i)
		var now := 1.0
		for house in w.houses.size():
			for hide in w.houses[house].hides.size():
				for feet in _offered(w, house, hide, 0.2):
					now += DT
					var what := "wr5-%d %d/%d at %s" % [i, house, hide, feet]
					var one := _press(w, feet, {}, now)
					alone += 1
					t.check(one[1] == [house, hide] and one[2] and one[0] == [&"hide_in"], "%s, nobody there: in it, heard: %s" % [what, one])
					var sort := _second(w, house, hide, feet)
					n[sort] += 1
					now += DT
					var two := _press(w, feet, _full(w, house, hide), now)
					if sort == &"next":
						t.check(not two[1].is_empty() and two[1] != [house, hide] and two[2] and two[0] == [&"hide_in"], "%s, full: in the next one, heard: %s" % [what, two])
					else:
						t.check(two[1].is_empty() and two[0].is_empty(), "%s, full, the next %s: not in any, nor in and out: %s" % [what, sort, two])
						t.check(not two[2], "%s, full, the next %s: he hears nothing" % [what, sort])
	t.note("places %d; with the hide full: no other %d, another that keeps them %d, another too far off %d" % [alone, n[&"none"], n[&"next"], n[&"far"]])
	t.check(n[&"none"] > 100 and n[&"next"] > 20 and n[&"far"] > 20, "every sort was met: %s" % [n])

## Without the homes (the run flag ward_homes off: today's houses, and the laid-out ones) there is no hide to get into, and F for
## one changes nothing: two Wards side by side, the same walk through every house, F pressed in one of them only.
func test_without_the_homes_the_key_changes_nothing(t: T) -> void:
	for options: Dictionary in [{}, Layout.options(null, true)]:
		for i in (2 if t.quick else 8):
			var with_key := Ward.new(("wr5-%d" % i).hash(), options)
			var plain := Ward.new(("wr5-%d" % i).hash(), options)
			var pressed := 0
			var moved := 0
			var rng := RandomNumberGenerator.new()
			rng.seed = i
			for w: Ward in [with_key, plain]:
				w.crew_size = 2
				w.leave(0.0)
				t.check(w.houses.all(func(h: Ward.House) -> bool: return h.hides.is_empty()), "%d: no house has a hide" % i)
			var now := 0.0
			var same := true
			for house in plain.houses.size():
				var h := plain.houses[house]
				var at := h.to_world(Vector3(h.floor_bounds.get_center().x, 0.0, h.floor_bounds.get_center().y))
				for k in 60:
					now += DT
					var to := plain.walk(at, Vector2.from_angle(rng.randf() * TAU) * 0.2, true)
					moved += int(to != at)
					at = to
					var row := {"position": at, "sprint": k % 20 < 5, "creep": k % 20 > 15}
					var press := {"hide": true, "hide_fast": k % 2 == 0} if k % 3 == 0 else {}
					pressed += int(not press.is_empty())
					var a := with_key.step(now, DT, 30.0, {"p1": row.merged(press), "p2": {"position": at}})
					var b := plain.step(now, DT, 30.0, {"p1": row, "p2": {"position": at}})
					same = same and var_to_str([a, with_key.snapshot(now), with_key._last_pos, with_key._stood, with_key._step_at, with_key._sprint_at, with_key._speeds]) \
						== var_to_str([b, plain.snapshot(now), plain._last_pos, plain._stood, plain._step_at, plain._sprint_at, plain._speeds])
			t.check(same and with_key.hidden.is_empty(), "%d: F for a hide changes nothing" % i)
			t.check(pressed > 100 and moved > 100, "%d: pressed %d times, %d steps walked" % [i, pressed, moved])

## Two screens and what their players' keys do (client/main.gd _game_input: F is a hide's where the last frame offered one).
class Rig extends WalkNet.Rig:
	## id -> [F pressed, SHIFT held] for the next frame.
	var keys := {}
	var snaps := {}
	## id -> what was on offer as F went out.
	var asked := {}

	func frame() -> void:
		now += FRAME
		net.now = now
		host.update(now)
		for s in screens:
			if s.floor != null:
				s.link.ward_model = s.floor.model
			var key: Array = keys.get(s.id, [false, false])
			var last: Dictionary = snaps.get(s.id, {})
			var hide: bool = key[0] and (int(last.get("nearHide", -1)) >= 0 or note(s.id) == GET_OUT)
			var before: int = s.link.client()._hides
			snaps[s.id] = s.link.step(now, {"dt": FRAME, "f": 0.0, "r": 0.0, "yaw": s.yaw, "pitch": 0.0, "use": false, "hfov": 90.0, "vfov": 70.0,
				"hide": hide, "hideFast": key[1]})
			if s.link.client()._hides > before:
				asked[s.id] = int(snaps[s.id].nearHide)
			_ward_frame(s)
		keys.clear()

	## The hide line on a player's screen.
	func note(id: String) -> String:
		return HideView.ward_note(snaps[id]) if snaps.has(id) else ""

## The lift gone and `ids` in the Ward; he hears no steps, only what comes from a hide.
static func _rig(run_seed: String, ids: Array[String], delay: float) -> Rig:
	var rig := Rig.new(run_seed, Transport.LinkConfig.make(delay), false, ids)
	rig.host.set_tuning({&"rigger.steps_reach": 0.0, &"rigger.door_heard": 0.0, &"rigger.open_heard": 0.0}, rig.host.tune_rev + 1)
	WalkNet._settle(rig, 1.0)
	for id in ids:
		_put(rig, id, rig.ward().lift_door() + Vector3(0.0, 0.0, 1.4))
	for i in 900:
		rig.frame()
		if rig.ward().phase == &"away":
			break
	return rig

static func _put(rig: WalkNet.Rig, id: String, feet: Vector3) -> void:
	rig.host.place_player(id, Move.Body.make(feet.x, feet.z, 0, feet.y))

## A hide for one and a place before it from where the next one is too far off: [house, hide, feet].
static func _case(w: Ward) -> Array:
	for house in w.houses.size():
		for hide in w.houses[house].hides.size():
			if int(w.houses[house].hides[hide].capacity) != 1:
				continue
			for feet in _offered(w, house, hide, 0.1):
				if _second(w, house, hide, feet) == &"far":
					return [house, hide, feet]
	return []

## Everybody out of every hide, in place, and their screens told so.
static func _again(rig: Rig, feet: Vector3, delay: float) -> void:
	rig.ward().hidden.clear()
	for s in rig.screens:
		_put(rig, s.id, feet)
	rig.asked.clear()
	# (A screen that waits for an answer holds its player still for up to a second.)
	WalkNet._settle(rig, 1.2 + 2.0 * delay)

func test_two_screens_one_place(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		var met := {"at once": 0, "a tick apart": 0}
		for i in (1 if t.quick else 3):
			var run_seed := "wr5-%d" % i
			var c := _case(_ward(run_seed))
			if not t.check(not c.is_empty(), "%s: a hide for one with the next one near" % run_seed):
				continue
			var feet: Vector3 = c[2]
			var offer: int = c[0] * 64 + c[1]
			for ids: Array[String] in [["ann", "bob"] as Array[String], ["bob", "ann"] as Array[String]]:
				for delay: float in [0.0, 0.12]:
					var rig := _rig(run_seed, ids, delay)
					var w := rig.ward()
					for gap: int in [0, 3]:
						# The first gets in quietly, the second in a hurry.
						var first := ids[0]
						var last := ids[1]
						_again(rig, feet, delay)
						var what := "%s %d/%d, %s before %s, %d ms, %d frames apart" % [run_seed, c[0], c[1], first, last, roundi(delay * 1000.0), gap]
						t.check(rig.note(first) == HideView.HIDE_PROMPT and rig.note(last) == HideView.HIDE_PROMPT, "%s: both are offered it" % what)
						t.eq(w.encounter, &"idle", "%s: quiet before it" % what)
						var logged := rig.host.event_log.size()
						for f in gap + 1:
							rig.keys = {}
							if f == 0:
								rig.keys[first] = [true, false]
							if f == gap:
								rig.keys[last] = [true, true]
							rig.frame()
						var told := false
						for f in ceili((2.0 * delay + 0.3) / FRAME):
							rig.frame()
							told = told or rig.note(last) == GET_OUT
						t.eq(rig.asked.get(first, -1), offer, "%s: the first asked for it" % what)
						if rig.asked.has(last):
							met["at once" if gap == 0 else "a tick apart"] += 1
							t.eq(rig.asked[last], offer, "%s: so did the second" % what)
						var theirs := []
						for le: Variant in rig.host.event_log.slice(logged):
							if str(le.e["type"]) in ["ward_hide_in", "ward_hide_out"]:
								theirs.append([str(le.e.type), str(le.e.id)])
						t.eq(theirs, [["ward_hide_in", first]], "%s: one of them got in, nobody out" % what)
						t.eq(w.hidden.keys(), [first], "%s: and is in it" % what)
						t.eq(w.encounter, &"idle", "%s: he heard nothing" % what)
						t.check(not told and rig.note(last) == "" and rig.note(first) == GET_OUT, "%s: the screens say so: %s, %s" % [what, rig.note(first), rig.note(last)])
					# The same place, the hide empty: in it, as loud as ever, and they stay.
					_again(rig, feet, delay)
					rig.keys = {ids[1]: [true, true]}
					rig.frame()
					WalkNet._settle(rig, 2.0 * delay + 0.3)
					t.check(w.hidden.has(ids[1]) and [int(w.hidden[ids[1]].house), int(w.hidden[ids[1]].hide)] == [c[0], c[1]] and bool(w.hidden[ids[1]].heard),
						"%s, %s alone: in it, and heard there: %s" % [run_seed, ids[1], w.hidden])
					t.check(w.encounter != &"idle" and rig.note(ids[1]) == GET_OUT, "%s, %s alone: he comes; the screen has them in it" % [run_seed, ids[1]])
					rig.close()
		t.note("races where both asked: %s" % [met])
		t.check(met["at once"] >= 4 and met["a tick apart"] >= 2, "both asked often enough: %s" % [met]))
