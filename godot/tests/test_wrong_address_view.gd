# WA1 on screen: the dead line, its exchanges and the houses' bells (client/dangers/wrong_address_view.gd). The rules and the line's
# way are tests/prop_wrong_address.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Rules = preload("res://sim/dangers/wrong_address.gd")
const Line = preload("res://sim/ward/phone_line.gd")
const Prop = preload("res://tests/prop_wrong_address.gd")
const View = preload("res://client/dangers/wrong_address_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const JobView = preload("res://client/job_view.gd")
const Assignment = preload("res://sim/assignment.gd")
const Announcer = preload("res://client/announcer.gd")
const Hud = preload("res://client/hud.gd")
const WardView = preload("res://client/ward/view.gd")
const WardFloor = preload("res://client/ward/floor.gd")
const QuotaView = preload("res://client/quota_view.gd")
const Sfx = preload("res://client/sfx.gd")
const Api = preload("res://sim/dangers/api.gd")
const Move = preload("res://sim/move.gd")
const Weight = preload("res://tests/test_counterweight_view.gd")

const SEED := "wa-1"

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

## The two records of SEED as they are sent: the first in state `a`, the second in `b`.
static func _recs(a := "lit", b := "dead", lit_at := 0.0, since := 0.0, before := 0.0) -> Array:
	var out: Array = []
	for r in Prop.place_on(Prop.ward_of(SEED), SEED):
		var c := Prop._plain(r)
		c["state"] = [a, b][out.size()]
		c["since"] = since
		c["n"][Rules.LIT_AT] = lit_at if out.size() == 1 else 0.0
		c["n"][Rules.BEFORE] = before
		out.append(c)
	return out

static func _base(recs: Array, ht := 0.0) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup({"ward": Prop.ward_of(SEED)})
	v.me = "a"
	v.update({"r": recs}, ht, null, 0.016)
	return v

static func _look(rec: Dictionary, out := 0.9, off := 0.0) -> Dictionary:
	var hub := Rules.hub_of(rec)
	var eye := Rules.point_of(rec, Vector3(off, 1.65, out))
	var d := hub - eye
	return {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}

static func _of(b: DangersView, i: int) -> View:
	for v: Variant in b._views.values():
		if v is View and (v as View).index == i:
			return v
	return null

static func _playing(v: Node) -> Array:
	return v.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(p: AudioStreamPlayer3D) -> bool: return not p.is_queued_for_deletion())

func test_what_f_says_and_does(t: T) -> void:
	var words := {}
	for row: Array in [[_recs(), 0, View.CRANK, Rules.FIRST], [_recs(), 1, View.DEAD, Rules.FIRST + 1], [_recs("done", "lit"), 0, "", -1],
			[_recs("done", "lit"), 1, View.CRANK, Rules.FIRST + 1], [_recs("done", "turning"), 1, View.CRANK, Rules.FIRST + 1], [_recs("done", "done"), 1, "", -1]]:
		var b := _base(row[0])
		b.look = _look(row[0][row[1]])
		b.update({"r": row[0]}, 1.0, null, 0.016)
		t.eq([b.press_prompt, b.press], [row[2], row[3]], "%s, exchange %d" % [row[0].map(func(r: Dictionary) -> String: return r["state"]), row[1]])
		words[b.press_prompt] = true
		b.look = _look(row[0][row[1]], 2.6)
		b.update({"r": row[0]}, 1.1, null, 0.016)
		t.eq(b.press, -1, "nor from too far off")
		b.free()
	words.erase("")
	t.eq(words.keys(), [View.CRANK, View.DEAD], "and no other word")

## F kept down asks again only at a crank that is lit and nobody turns, and only while it is looked at.
func test_when_f_asks_again(t: T) -> void:
	for row: Array in [["lit", "dead", 0, true], ["turning", "dead", 0, false], ["lit", "dead", 1, false], ["done", "lit", 0, false], ["done", "lit", 1, true]]:
		var recs := _recs(row[0], row[1])
		var b := _base(recs)
		b.look = _look(recs[row[2]])
		b.update({"r": recs}, 1.0, null, 0.016)
		t.eq(b.press_again, row[3], "%s, at exchange %d" % [row.slice(0, 2), row[2]])
		b.look = _look(recs[row[2]], 2.6)
		b.update({"r": recs}, 1.1, null, 0.016)
		t.eq(b.press_again, false, "and never from too far off")
		b.free()

func test_the_bar_is_what_has_been_cranked(t: T) -> void:
	var recs := _recs("turning", "dead", 0.0, 10.0, 1.0)
	var b := _base(recs, 10.0)
	b.look = _look(recs[0])
	var got: Array = []
	for ht: float in [10.0, 11.0, 12.0]:
		b.update({"r": recs}, ht, null, 0.016)
		got.append(snappedf(b.press_fill, 0.01))
	t.eq(got, [0.33, 0.67, 1.0], "it goes on from where the crew left it, whoever's hand is on it")
	b.free()

## The wire, and what it can be mistaken for: green on white knobs over the middle of things; and only the leg that waits moves.
func test_the_line_drawn(t: T) -> void:
	var recs := _recs()
	var b := _base(recs)
	var v := _of(b, 0)
	t.eq([v.legs.size(), v.wires.size(), v.boards.size()], [3, 3, Prop.ward_of(SEED).houses.size()], "three legs, and a board at every house")
	var knobs: MultiMeshInstance3D = v.find_child("Knobs", true, false)
	t.check(knobs != null and knobs.multimesh.instance_count > 40, "on knobs")
	for i in 3:
		var pts: Dictionary = View.course(v.legs[i], i)
		var off := 0.0
		for p: Vector3 in pts["pts"]:
			off = maxf(off, float(v.legs[i].nearest(p)[1]))
		t.check(off <= View.SAG + 0.02, "leg %d is drawn where it runs (%.2f m)" % [i, off])
		for k: Array in pts["knobs"]:
			t.check(float(v.legs[i].nearest(k[1])[1]) < 0.01, "and its knobs hold it")
	var moves := func() -> Array:
		return v.wires.map(func(m: ShaderMaterial) -> bool: return float(m.get_shader_parameter("jump")) > 0.0)
	t.eq(moves.call(), [true, false, false], "at first the leg to the first exchange twitches")
	for row: Array in [[_recs("done", "lit", 20.0), [false, true, false]], [_recs("done", "done", 20.0, 40.0), [false, false, true]]]:
		b.update({"r": row[0]}, 60.0, null, 0.016)
		t.eq(moves.call(), row[1], "%s: and then the next" % str(row[0].map(func(r: Dictionary) -> String: return r["state"])))
	var rope := Color(0.92, 0.78, 0.64)
	var far := Vector3(rope.r - View.WIRE_COLOUR.r, rope.g - View.WIRE_COLOUR.g, rope.b - View.WIRE_COLOUR.b).length()
	t.check(far > 0.4 and View.WIRE_COLOUR.g > View.WIRE_COLOUR.r * 1.5, "nothing like the ropes he climbs (%.2f)" % far)
	b.free()

## One bell rings, the one that waits; the lit lamps are those the line has come to.
func test_one_bell_rings(t: T) -> void:
	var w := Prop.ward_of(SEED)
	for row: Array in [[_recs(), -1, 1], [_recs("done", "lit", 20.0), 1, 2], [_recs("done", "done", 20.0, 40.0), 2, 3]]:
		var recs: Array = row[0]
		var b := _base(recs, 0.0)
		var v := _of(b, 0)
		var since := {-1: 0.0, 1: 20.0, 2: 40.0}[row[1]] as float
		var stops := [int(recs[0]["n"][Rules.HOUSE]), int(recs[1]["n"][Rules.HOUSE]), int(w.station_house)]
		var rang := {}
		var times := PackedFloat32Array()
		var ht := since
		var was := 0
		while ht < since + 30.0:
			b.update({"r": recs}, ht, null, 0.03)
			for id: int in v.boards:
				if absf((v.boards[id]["clapper"] as Node3D).rotation.z) > 0.01:
					rang[id] = true
			var now: int = _playing(v).filter(func(p: AudioStreamPlayer3D) -> bool: return p.stream == View.SND_RING).size()
			if now > was:
				times.append(ht - since)
			was = now
			ht += 0.03
		t.eq(rang.keys(), [] if row[1] < 0 else [stops[row[1]]], "%s: rings at the house it waits at alone" % str(recs.map(func(r: Dictionary) -> String: return r["state"])))
		var lit: Array = []
		for id: int in v.boards:
			if (v.boards[id]["halo"] as Node3D).visible:
				lit.append(id)
		lit.sort()
		var want := stops.slice(0, row[2])
		want.sort()
		t.eq(lit, want, "and the lamps it has come to are lit")
		if row[1] >= 0:
			t.check(times.size() >= 2 and absf(times[0] - (View.RING_FIRST if row[1] == 1 else Rules.BUTTON_FIRST)) < 0.05, "at once, and again (%s)" % str(times))
		b.free()

static func _bells(v: Node) -> Array:
	return _playing(v).filter(func(p: AudioStreamPlayer3D) -> bool: return p.stream == View.SND_RING and p.volume_db > -60.0)

## An exchange's bell is answered by the first hand on its crank: it is cut off, and it does not begin again under that hand or after it
## has let go. So what rings next is the next house, after a moment without any bell.
func test_an_answered_bell_is_silent(t: T) -> void:
	var recs := _recs("done", "lit", 20.0)
	var b := _base(recs, 20.0)
	var v := _of(b, 0)
	var own := _of(b, 1)
	var hand := 20.0 + View.RING_FIRST + Rules.RING + 0.3
	var through := hand + 40.0
	var after := 0
	var first := -1.0
	var at := Vector3.INF
	var ht := 20.0
	while ht < through + 4.0:
		var now := recs
		if ht >= through:
			now = _recs("done", "done", 20.0, through, Rules.CRANK)
		elif ht >= hand + 2.0:
			now = _recs("done", "lit", 20.0, 0.0, 2.0)
		elif ht >= hand:
			now = _recs("done", "turning", 20.0, hand)
		b.update({"r": now}, ht, null, 0.03)
		if ht > 20.0 + Rules.RING - 1.0 and ht < 20.0 + Rules.RING - 0.9:
			for p: AudioStreamPlayer3D in _bells(v):
				p.free()   # (no sound plays to its end here: that was the first ring)
		var on := _bells(v)
		if ht > hand - 0.1 and ht < hand:
			t.check(on.size() == 2, "(it is in the middle of a ring)")
		if ht > hand + 0.3 and ht < through:
			after += on.size() + int(absf(own.clapper.rotation.z) > 0.01)
		if first < 0.0 and ht >= through and not on.is_empty():
			first = ht - through
			at = (on[0] as AudioStreamPlayer3D).global_position
		ht += 0.03
	t.eq(after, 0, "no bell once a hand has been on the crank")
	t.check(first > 1.0 and first < 2.5, "a moment's silence, and the next one %.2f s after the crank is through" % first)
	var door: Vector3 = (v.boards[int(Prop.ward_of(SEED).station_house)]["node"] as Node3D).global_position
	t.check(at.distance_to(door) < 0.01, "and at the call button's house")
	b.free()

## The Ward's node as the bell reads it: its lift, and no sound of his.
class FakeLift:
	extends Node3D
	class FakeView:
		extends Node3D
		var shown_lift := {}
		var load_sound := AudioStreamPlayer3D.new()
		func _init() -> void:
			add_child(load_sound)
	var view := FakeView.new()
	func _init() -> void:
		add_child(view)

## The button's bell goes by time: as often as a telephone's, until the car is called or it gives up.
func test_the_buttons_bell_goes_on_until_the_car_is_called(t: T) -> void:
	var recs := _recs("done", "done", 20.0, 40.0)
	for called: float in [INF, 30.0]:
		var b := _base(recs, 40.0)
		var v := _of(b, 0)
		var lift := FakeLift.new()
		_tree().root.add_child(lift)
		(b._ctx as Dictionary)["ward_node"] = lift
		var times := PackedFloat32Array()
		var late := 0
		var was: Variant = null
		var ht := 40.0
		while ht < 150.0:
			lift.view.shown_lift = {"phase": "coming" if ht - 40.0 >= called else "away"}
			b.update({"r": recs}, ht, null, 0.03)
			var on := _bells(v)
			if not on.is_empty() and on[0] != was and not on[0].has_meta(&"seen"):
				for p: AudioStreamPlayer3D in on:
					p.set_meta(&"seen", true)
				times.append(ht - 40.0)
			if ht - 40.0 > called + 0.3:
				late += on.size()
			for p: AudioStreamPlayer3D in _playing(v):
				if p.stream == View.SND_RING and p.has_meta(&"seen") and ht - 40.0 > times[-1] + 2.6:
					p.free()   # (no sound plays to its end here)
			ht += 0.03
		if is_inf(called):
			t.eq(times.size(), floori(Rules.BUTTON_FOR / Rules.BUTTON_RING), "a ring every %.0f s" % Rules.BUTTON_RING)
			t.check(times[-1] < Rules.BUTTON_FIRST + Rules.BUTTON_FOR + 0.1, "and then it gives up (%.1f)" % times[-1])
		else:
			t.check(times.size() == 5 and late == 0, "none once the car is called (%s, %d)" % [times, late])
		(b._ctx as Dictionary).erase("ward_node")
		lift.free()
		b.free()

## A ring that is due while he is heard is not lost, nor is one he cuts short: it comes when he is quiet. One that has been heard
## does not come twice.
func test_a_ring_waits_for_him(t: T) -> void:
	var recs := _recs("done", "done", 20.0, 40.0)
	for row: Array in [[0.0, 3.0, [3.0]], [2.0, 4.0, [1.5, 4.0]], [2.9, 4.9, [1.5]]]:
		var b := _base(recs, 40.0)
		var v := _of(b, 0)
		var his := Weight.FakeWard.new()
		_tree().root.add_child(his)
		(b._ctx as Dictionary)["ward_node"] = his
		var began: Array = []
		var over := 0
		var ht := 40.0
		while ht < 46.0:
			var on: bool = ht - 40.0 >= float(row[0]) and ht - 40.0 < float(row[1])
			if on != his.view.load_sound.playing:
				if on:
					his.view.load_sound.play()
				else:
					his.view.load_sound.stop()
			var before := v.rang.size()
			b.update({"r": recs}, ht, null, 0.03)
			if v.rang.size() > before:
				began.append(ht - 40.0)
				over += int(on)
			ht += 0.03
		var want: Array = row[2]
		t.check(over == 0 and began.size() == want.size() and range(want.size()).all(func(k: int) -> bool: return absf(float(began[k]) - float(want[k])) < 0.1),
			"he is heard from %.1f to %.1f: it rings at %s, not %s" % [row[0], row[1], want, began])
		(b._ctx as Dictionary).erase("ward_node")
		his.free()
		b.free()

## Two screens, one of them come late: the same ring at the same moment.
func test_a_late_screen_rings_with_the_others(t: T) -> void:
	var recs := _recs("done", "lit", 20.0)
	var house := int(recs[1]["n"][Rules.HOUSE])
	var there := _base(recs, 20.0)
	var late: DangersView = null
	var swung := 0
	var ht := 20.0
	while ht < 66.0:
		there.update({"r": recs}, ht, null, 0.03)
		if ht > 31.0:
			if late == null:
				late = _base(recs, ht)
			late.update({"r": recs}, ht, null, 0.03)
			var a := (_of(there, 0).boards[house]["clapper"] as Node3D).rotation.z
			var b := (_of(late, 0).boards[house]["clapper"] as Node3D).rotation.z
			if not t.check(absf(a - b) < 0.001, "at %.2f one bell swings %.2f and the other %.2f" % [ht, a, b]):
				break
			swung += 1 if absf(b) > 0.1 else 0
		ht += 0.03
	t.check(swung > 20, "(it rang: %d)" % swung)
	there.free()
	late.free()

func test_the_twitch_ticks_beside_you_alone(t: T) -> void:
	var recs := _recs()
	var b := _base(recs)
	var v := _of(b, 0)
	var leg: Line.Leg = v.legs[0]
	var cam := Camera3D.new()
	_tree().root.add_child(cam)
	cam.make_current()
	for row: Array in [[leg.at(leg.length() * 0.5) + Vector3.DOWN * 0.6, true], [leg.at(leg.length() * 0.5) + Vector3(0, 16, 0), false]]:
		cam.global_position = row[0]
		var ticks := 0
		var near := true
		for k in 200:
			b.update({"r": recs}, 100.0 + k * 0.03, null, 0.03)
			for p: AudioStreamPlayer3D in _playing(v):
				if p.stream == View.SND_TICK and not p.has_meta(&"seen"):
					p.set_meta(&"seen", true)
					ticks += 1
					near = near and p.global_position.distance_to(cam.global_position) < View.TICK_NEAR + 0.1
		t.check((ticks > 2) == row[1] and near, "%d ticks %s" % [ticks, "under it" if row[1] else "far from it"])
	cam.free()
	b.free()

func test_it_steps_back_for_his_warning(t: T) -> void:
	var recs := _recs("done", "lit", 20.0)
	var b := _base(recs, 19.0)
	var v := _of(b, 0)
	var his := Weight.FakeWard.new()
	_tree().root.add_child(his)
	(b._ctx as Dictionary)["ward_node"] = his
	his.view.load_sound.play()
	b.update({"r": recs}, 20.0 + View.RING_FIRST + 0.05, null, 0.016)
	t.eq(_playing(v).filter(func(p: AudioStreamPlayer3D) -> bool: return p.stream == View.SND_RING).size(), 0, "no bell begins over his line")
	for path: String in ["res://client/dangers/wrong_address_view.gd", "res://client/dangers/phone_wire.gdshader"]:
		t.check(not FileAccess.get_file_as_string(path).contains("load(\"res://assets/sfx/playroom/net_flap"), "and none of ours is his sound")
	(b._ctx as Dictionary).erase("ward_node")
	his.free()
	b.free()

## From every place within the crank's reach where somebody can stand, with nothing solid between: the look on it has it under F (the
## line says so, and the host takes the hand), whatever door, winch or hide is in reach as well; the look away has not.
func test_from_everywhere_in_reach(t: T) -> void:
	var step := 0.1 if t.full else 0.2
	var all := 0
	var both := 0
	var wrong: Array = []
	var k := 0
	var wards := 0
	while wards < (60 if t.full else (3 if t.quick else 12)):
		var seed := "wa-ways-%d" % k
		k += 1
		var w := Prop.ward_of(seed)
		var recs := Prop.place_on(w, seed).map(func(r: Dictionary) -> Dictionary: return Prop._plain(r))
		if recs.is_empty():
			continue
		wards += 1
		recs[1]["state"] = "lit"
		var b := DangersView.new()
		_tree().root.add_child(b)
		b.setup({"ward": w})
		b.me = "a"
		b.update({"r": recs}, 0.0, null, 0.016)
		var tick := Api.Tick.new()
		tick.ward = w
		for i in 2:
			var v := _of(b, i)
			var hub := Rules.hub_of(recs[i])
			var n := int(Rules.REACH / step) + 1
			for x in range(-n, n + 1):
				for z in range(-n, n + 1):
					var at := Vector3(hub.x + step * x, float(recs[i]["y"]), hub.z + step * z)
					var eye := at + Vector3.UP * 1.65
					var d := hub - eye
					if d.length() > Rules.REACH or not w.walk_clear(at, at) or v.walled_off(hub, eye, false):
						continue
					all += 1
					both += int(Rules.Weight.door_near(w, at))
					var yaw := atan2(-d.x, -d.z)
					var pitch := atan2(d.y, Vector2(d.x, d.z).length())
					var who := Api.Who.new()
					who.up = true
					who.body = Move.Body.make(at.x, at.z, 0, at.y)
					who.yaw = yaw
					v._held = false
					var on := v.press_of(recs[i], {"at": eye, "yaw": yaw, "pitch": pitch, "level": 0})
					v._held = false
					var off := v.press_of(recs[i], {"at": eye, "yaw": yaw + PI, "pitch": pitch, "level": 0})
					if on != [View.CRANK, Rules.FIRST + i] or not off.is_empty() or not Rules.may_crank(recs[i], who, tick):
						wrong.append([seed, i, at])
		b.free()
	t.check(all > 100 * wards and both > 0, "(%d places in %d Wards, %d of them with a door, a winch or a hide in reach)" % [all, wards, both])
	t.eq(wrong.size(), 0, "of %d places %s" % [all, wrong.slice(0, 4)])

## His snap of a line is a click among the crank's own: the crank stands back for it at once, by enough, and comes back when it has been
## heard; what of his sounds does not carry to this ear changes nothing; and his own are as they were.
func test_the_crank_stands_back_for_him(t: T) -> void:
	var recs := _recs("turning", "dead", 0.0, 10.0)
	var b := _base(recs, 10.0)
	var v := _of(b, 0)
	var his := Weight.FakeWard.new()
	_tree().root.add_child(his)
	(b._ctx as Dictionary)["ward_node"] = his
	var ht := 10.0
	var run := func(secs: float) -> void:
		var end := ht + secs
		while ht < end - 1e-6:
			ht += 1.0 / 60.0
			b.update({"r": recs}, ht, null, 1.0 / 60.0)
	run.call(0.3)
	# As whoever cranks has it at the ear, 0.6 m from the hub: its level there, held at max_db.
	var at_ear := func() -> float: return minf(v._grind.volume_db + linear_to_db(v._grind.unit_size / 0.6), v._grind.max_db)
	var loud: float = at_ear.call()
	var line: AudioStreamPlayer3D = his.view.load_sound
	var was := [line.volume_db, line.max_db, line.unit_size, line.pitch_scale]
	line.play()
	run.call(0.06)
	t.check(at_ear.call() <= loud - 18.0, "within 0.06 s the crank is %.0f dB down at the ear" % (loud - at_ear.call()))
	t.check(line.playing and [line.volume_db, line.max_db, line.unit_size, line.pitch_scale] == was, "his own sound is as it was")
	line.stop()
	run.call(0.5)
	t.check(absf(at_ear.call() - loud) < 0.1, "and then it is back (%.1f)" % (at_ear.call() - loud))
	(b._ctx as Dictionary).erase("ward_node")
	his.free()
	b.free()

## What the Ward says of his sounds: each of them while it sounds, at an ear it carries to.
func test_the_ward_tells_of_every_sound_of_his(t: T) -> void:
	var w := Prop.ward_of(SEED)
	var view := WardView.new(hash(SEED) & 0x7fffffff, Vector3.ZERO, w.layout_wire())
	view.own_hud = false
	view.own_camera = false
	view.own_environment = false
	_tree().root.add_child(view)
	t.eq(view.his_sound(Vector3.ZERO), INF, "nothing at first")
	var at := Vector3(5, 0, 5)
	var row := {"type": "ward_weight", "at": 1.0, "surface": "house", "x": at.x, "y": at.y, "z": at.z}
	view.play_event(row)
	t.check(view.his_sound(at + Vector3(0, 0, 18)) < View.HIS_TELLS, "his weight on a line, eighteen metres off")
	t.eq(view.his_sound(at + Vector3(0, 0, 60)), INF, "not at sixty: nobody hears it there")
	view.load_sound.stop()
	t.eq(view.his_sound(at), INF, "nor when it is over")
	view.play_event({"type": "ward_door_rattle", "at": 1.0, "house": 1, "door": 0, "x": at.x, "y": at.y, "z": at.z})
	t.check(view.his_sound(at) < View.HIS_TELLS, "a door his hand rattles")
	view.free()

## Which house the button is in is where the wire leads: the HUD says it from the moment the last exchange is through, and the
## button has no light before. Whoever walks there first is told why it does nothing. Without the job all of it is as it was.
func test_the_house_is_named_only_once_connected(t: T) -> void:
	var g := Prop.game(0, ["a"], true, Prop.QUIET)
	var off := Prop.Game.new(g.host.state.seed, ["a"], false)
	var ward := g.ward()
	var words := WardView.house_words(str(ward.layout.houses[ward.station_house].style))
	var view := WardView.new(int(g.host.world()["ward"]["seed"]), Vector3.ZERO, ward.layout_wire())
	view.own_hud = false
	view.own_camera = false
	view.own_environment = false
	_tree().root.add_child(view)
	var said: Array = []
	view.say = func(cue: String, _who := "") -> void: said.append(cue)
	var shows := func(game: Prop.Game) -> Array:
		var world: Dictionary = game.host.world()
		var block: Dictionary = (world["ward"] as Dictionary).duplicate()
		block["lift"] = {"phase": str(game.host.state.phase), "floorsAway": null, "bellLeft": 0.0}
		view.line_dead = JobView.missing_in(world.get("dangers"))
		view.show_host(block, game.host.state.t, "a", [])
		return [view.hud.text, float(view.station_light.get_shader_parameter("energy")), WardFloor.lift_line(block, game.host.state.t, "a", view.line_dead)]
	var named := "THE LIFT'S CALL BUTTON IS IN THE %s" % words
	t.eq(shows.call(off), [named, 0.25, "CALL THE LIFT FROM THE FAR HOUSE"], "without the job the house is named from the first")
	for k in 2:
		t.eq(shows.call(g), ["", 0.03, ""], "%d connected: no house is named, and the button is dark" % k)
		if k == 0:
			# At the button all the same: its own words, and they name no house either.
			g.go("a", ward.station)
			g.tick(2)
			g.calls["a"] = true
			g.secs(0.4)
			var refused := g.events("callRefused")
			var panel := QuotaView.new()
			var sfx := Sfx.new()
			_tree().root.add_child(sfx)
			panel.on_events(refused, "a", sfx, 1000)
			var told := panel.update({"earned": 0, "needed": 100}, null, QuotaView.CALL_PROMPT, 1100, false, Assignment.of_floor(g.host.state.dangers))
			t.check(refused.size() == 1 and told.contains("THE CALL LINE IS DEAD."), "pressed there: it says why it does nothing (%s)" % told)
			t.check(not told.contains(words), "and not where it is")
			sfx.free()
		g.at("a", k)
		g.crank("a", k)
	t.eq(shows.call(g), [named, 0.25, "CALL THE LIFT FROM THE FAR HOUSE"], "with the last exchange through it is named, and its light is on")
	g.secs(20.0)
	t.eq((shows.call(g) as Array)[0], named, "and it stays")
	for cue: String in said:
		t.check(not str(Announcer.WARD_LINES.get(cue, "")).to_upper().contains(words), "no voice names it (%s)" % cue)
	for text: String in [JobView.LINE_ARRIVED, JobView.LINE_CALL, JobView.LINE_PAY, Assignment.WORDS[&"wrong_address"][0], Assignment.WORDS[&"wrong_address"][1], Assignment.WORDS[&"wrong_address"][2]]:
		for site: Dictionary in ward.layout.houses:
			t.check(not text.to_upper().contains(WardView.house_words(str(site.style))), "nor does \"%s\"" % text)
	view.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	var set_at := src.find("_ward_floor.line_dead = JobView.missing_in(latest.get(\"dangers\"))")
	t.check(set_at > 0 and src.find("_ward_floor.update(ward, host_now", set_at) > set_at, "the game asks the host's records, every frame, before the Ward is drawn")

func test_the_words(t: T) -> void:
	t.eq([View.CRANK, View.DEAD], ["HOLD F  CRANK", "THIS LINE IS DEAD"], "what F says")
	t.check(JobView.LINE_ARRIVED.split("\n").size() == 2, "two lines")
	for line: String in JobView.LINE_ARRIVED.split("\n"):
		t.check(line.length() <= Hud.BRIEF_COLS, "\"%s\" fits (%d)" % [line, line.length()])
	var job := Assignment.of(_recs())
	t.eq(JobView.rows_of(job).size(), 0, "no rows under its line")
	for word: String in ["rigger", "hear", "noise", "loud", "creature", "resident"]:
		for text: String in [JobView.LINE_ARRIVED, JobView.LINE_CALL, JobView.LINE_PAY, View.CRANK, View.DEAD]:
			t.check(not text.to_lower().contains(word), "\"%s\" says nothing of who hears it" % text)
