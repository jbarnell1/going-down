# MP1, the missing piece on screen (client/dangers/track_gap_view.gd, and what the marble run draws of it).
#   1. The words at each thing, nothing in a count but TAKE, nothing through a wall; the bar.
#   2. The gap: no wheel there, the socket and the chute; the ball runs, falls into the mouth and is gone; with the wheel
#      back it runs through. The flap jumps when it comes and calms. The elbow where the host has it.
#   3. The sounds: they ship; a ball is heard from the gap to the flap, each knock once, also by a screen that comes late.
extends RefCounted

const T = preload("res://tests/t.gd")
const Prop = preload("res://tests/prop_track_gap.gd")
const Rules = preload("res://sim/dangers/track_gap.gd")
const Toys = preload("res://sim/dangers/playthings.gd")
const View = preload("res://client/dangers/track_gap_view.gd")
const ToyView = preload("res://client/dangers/playthings_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const Dangers = preload("res://sim/dangers.gd")

const Assignment = preload("res://sim/assignment.gd")
const JobView = preload("res://client/job_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Way = preload("res://client/dangers/way_heard.gd")
const Hud = preload("res://client/hud.gd")
const PixelFont = preload("res://client/pixel_font.gd")
const Lift = preload("res://client/lift.gd")
const HideView = preload("res://client/hide_view.gd")
const Beds = preload("res://tests/test_bed_count_view.gd")

const Settings = preload("res://sim/settings.gd")

const EYE := 1.65

static func _show(rig: Prop.Rig, me := "p0") -> DangersView:
	var v := DangersView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.setup({"plan": rig.s.plan})
	v.me = me
	_update(v, rig, 0.0)
	return v

static func _update(v: DangersView, rig: Prop.Rig, delta := 0.05) -> void:
	v.update(Dangers.block(rig.s), rig.s.t, null, delta)

static func _of(v: DangersView, rec: Dictionary) -> Node3D:
	return v._views[int(rec["id"])]

static func _look(rig: Prop.Rig, thing: int) -> Dictionary:
	rig.stand("p0", thing)
	var b: Array = rig.at["p0"]
	var to := Rules.aim_point(rig.job()["elbow"] if thing == Rules.TAKE else rig.job()["gap"], thing)
	var d := to - Vector3(b[0].x, b[0].y + EYE, b[0].z)
	return {"at": Vector3(b[0].x, b[0].y + EYE, b[0].z), "yaw": b[1], "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": b[0].level}

func test_the_words_and_the_bar(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	var j := rig.job()
	var gap: View = _of(v, j["gap"])
	var elbow: View = _of(v, j["elbow"])
	t.eq(gap.press_of(j["gap"], _look(rig, Rules.BALL)), ["HOLD F  SEND A BALL", Rules.BALL], "at the lever")
	t.eq(gap.press_fill_of(j["gap"], true), 0.0, "the bar begins empty")
	v.ht += Rules.PUSH * 0.5
	t.check(absf(gap.press_fill_of(j["gap"], true) - 0.5) < 0.01, "and fills with the hold")
	t.eq(gap.press_fill_of(j["gap"], false), 0.0, "let go: empty")
	t.eq(elbow.press_of(j["elbow"], _look(rig, Rules.TAKE)), ["F  TAKE", Rules.TAKE], "at the flap's tray")
	t.eq(_of(v, j["flap"]).press_of(j["flap"], _look(rig, Rules.TAKE)), [], "(once)")
	v.counting = true
	t.eq(gap.press_of(j["gap"], _look(rig, Rules.BALL)), [], "in a count no ball")
	t.eq(elbow.press_of(j["elbow"], _look(rig, Rules.TAKE)).size(), 2, "but the elbow")
	v.counting = false
	var toy: ToyView = _of(v, rig.toy())
	for thing: int in [Rules.BALL, Rules.FIT]:
		t.eq(toy.press_of(rig.toy(), _look(rig, thing)), [], "the toy itself offers nothing")
	rig.take("p0")
	_update(v, rig)
	j = rig.job()
	t.eq(gap.press_of(j["gap"], _look(rig, Rules.FIT)), ["HOLD F  FIT", Rules.FIT], "with the elbow, at the gap")
	v.me = "p9"
	t.eq(gap.press_of(j["gap"], _look(rig, Rules.FIT)), [], "whoever has not got it is offered nothing there")
	v.free()

func test_nothing_is_offered_through_a_wall(t: T) -> void:
	var offered := 0
	var would := 0
	for i in 6 if t.quick else 40:
		var rig := Prop.Rig.new("mp1-wall-%d" % i, 1)
		if rig.job().is_empty():
			continue
		var v := _show(rig)
		for b: Array in Prop.behind_walls(rig):
			var parts: Dictionary = b[4]
			var rec: Dictionary = parts["elbow"] if b[3] == Rules.TAKE else parts["gap"]
			var eye := Vector3(b[0].x, b[0].y + EYE, b[0].z)
			if Rules.aimed(parts, "p0", eye, b[0].level, b[1], b[2]) != b[3]:
				continue
			would += 1
			v.block = {"r": parts.values()}
			offered += _of(v, rec).press_of(rec, {"at": eye, "yaw": b[1], "pitch": b[2], "level": b[0].level}).size()
		v.free()
	t.eq(offered, 0, "F offers nothing from behind a wall or from the other storey")
	t.check(would > 0, "(and it would, but for the walls: %d)" % would)

func test_the_track_with_its_gap(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	var toy: ToyView = _of(v, rig.toy())
	var gap: View = _of(v, rig.job()["gap"])
	t.check(toy.lost != null and not toy.lost.visible and toy.pieces[Rules.WHEEL] == toy.lost and gap.shell.visible, "no wheel in the socket")
	t.eq([0, 1, 3].filter(func(i: int) -> bool: return not toy.pieces[i].visible).size(), 0, "the other three are there")
	var shell := gap.shell.global_position
	t.check(shell.distance_to(toy.lost.global_position) < 0.01, "the socket is where the wheel goes")
	rig.ball("p0")
	var since := float(rig.job()["gap"]["since"])
	var seen: Array = []
	while rig.s.t < since + Rules.ARRIVED - 0.1:
		rig.tick()
		_update(v, rig)
		if toy.ball.visible:
			seen.append(toy.ball.position)
	t.check(seen.size() >= 25 and (seen[0] as Vector3).y > 1.4, "the ball is seen from the top (%d pictures)" % seen.size())
	var last: Vector3 = seen[-1]
	var mouth := Vector3(Toys.THINGS[Toys.PIECE + Rules.WHEEL].x, Toys.THINGS[Toys.PIECE + Rules.WHEEL].y + ToyView.CHUTE_Y, last.z)
	t.check(last.distance_to(mouth) < 0.12, "down to the chute's mouth (%.2f off)" % last.distance_to(mouth))
	t.check(not toy.ball.visible, "and then it is in there")
	t.eq(int(gap.said.get("knock", 0)), View.KNOCKS, "each knock on the way is heard once")
	var flap: View = _of(v, rig.job()["flap"])
	t.eq([flap.door.rotation.x, flap.fallen.visible], [0.0, false], "the flap hangs")
	var most := 0.0
	for _k in 40:
		rig.tick()
		_update(v, rig)
		most = maxf(most, absf(flap.door.rotation.x))
	t.check(rad_to_deg(most) > 45.0 and flap.fallen.visible, "it jumps open (%.0f degrees), and the ball lies there" % rad_to_deg(most))
	t.check(toy.ball.visible and toy.ball.position.y > 1.7, "another ball waits at the top")
	rig.take("p0")
	rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
	_update(v, rig)
	t.check(toy.lost.visible and not gap.shell.visible, "fitted: the wheel is there and the socket is not")
	t.check(absf(angle_difference(toy.lost.rotation.z, ToyView.piece_angle(Toys.piece(int(rig.toy()["n"][2]), Rules.WHEEL)))) < 0.01, "and stands right")
	rig.ball("p0")
	var lowest := INF
	while rig.state("gap") == "last":
		rig.tick()
		_update(v, rig)
		lowest = minf(lowest, toy.ball.position.distance_to(Vector3(ToyView.BELL.x, ToyView.BELL.y, toy.ball.position.z)))
	t.check(lowest < 0.05, "the ball runs to the bell")
	rig.tick(4)
	_update(v, rig)
	t.eq(_lamps_lit(toy), 1, "a lamp is lit, as for any stage")
	# Whoever comes now sees the yellow wheel in its place.
	var late := _show(rig, "p7")
	var there: ToyView = _of(late, rig.toy())
	t.check(there.lost != null and there.lost.visible and not (_of(late, rig.job()["gap"]) as View).shell.visible, "also on a screen that comes late")
	late.free()
	v.free()

static func _lamps_lit(v: ToyView) -> int:
	return v.lamps.filter(func(l: MeshInstance3D) -> bool: return (l.material_override as ShaderMaterial).get_shader_parameter("color") == ToyView.LAMP_ON).size()

func test_the_elbow_is_where_the_host_has_it(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 2)
	rig.out_of_car()
	var v := _show(rig, "p1")
	var elbow: View = _of(v, rig.job()["elbow"])
	t.check(elbow.visible and elbow.global_position.distance_to(Rules.aim_point(rig.job()["elbow"], Rules.TAKE)) < 0.06, "in the tray, where F takes it")
	rig.take("p0")
	_update(v, rig)
	t.check(not elbow.visible, "carried by nobody this screen sees: not drawn")
	var body := Node3D.new()
	v.add_child(body)
	body.global_position = Vector3(5, 0, 5)
	if "figures" in v:
		v.set("figures", {"p0": {"view": body}})
		_update(v, rig)
		t.check(elbow.visible and elbow.held_by == "p0" and elbow.global_position.distance_to(Vector3(5, 1.1, 5)) < 0.6, "in a friend's hands")
	rig.s.players.remove_at(0)
	rig.tick(3)
	_update(v, rig)
	var e: Dictionary = rig.job()["elbow"]
	t.check(rig.state("elbow") == "lying" and elbow.visible and elbow.global_position.distance_to(Vector3(e["x"], e["y"], e["z"])) < 0.1, "on the floor where they left it")
	v.free()

func test_the_clap(t: T) -> void:
	t.eq(View.door_angle(0.0), 0.0, "shut")
	for call_ in 4:
		var at := call_ * View.CLAP_EVERY
		t.check(View.door_angle(at + 0.13) > 45.0, "clap %d: it flies up" % call_)
		t.check(View.door_angle(at + View.CLAP[1]) < 1.0 and View.door_angle(at + 0.6) < 10.0, "and is shut at the second part")
	# From the host's time alone: a screen that comes in the middle hears the rest and no more.
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	rig.ball("p0")
	rig.tick(roundi((Rules.ARRIVED + 3.0) / 0.05))
	t.eq(rig.state("flap"), "swing", "(it claps)")
	var v := _show(rig)
	var flap: View = _of(v, rig.job()["flap"])
	t.eq(int(flap.said.get("crack", 0)) + int(flap.said.get("thump", 0)), 0, "what was before is not heard again")
	for _k in roundi(3.0 * View.CLAP_EVERY / 0.05):
		rig.tick()
		_update(v, rig)
	t.eq([flap.said.get("crack", 0), flap.said.get("thump", 0)], [3, 3], "every %s s, in two parts" % View.CLAP_EVERY)
	# A new ball is a new clap at once.
	rig.ball("p0")
	var since := float(rig.job()["flap"]["since"])
	while float(rig.job()["flap"]["since"]) == since:
		rig.tick()
		_update(v, rig)
	var had: int = flap.said["thump"]
	for _k in 10:
		rig.tick()
		_update(v, rig)
	t.eq(int(flap.said["thump"]), had + 1, "as the next ball comes out")
	rig.take("p0")
	rig.tick(2)
	_update(v, rig)
	had = flap.said["crack"]
	for _k in roundi(2.0 * View.CLAP_EVERY / 0.05):
		rig.tick()
		_update(v, rig)
	t.eq([int(flap.said["crack"]), flap.door.rotation.x], [had, 0.0], "not one more once the piece is taken")
	v.free()

## The clap is no bounce: a lull before it, its own recordings, and heard where the ball was sent from.
func test_the_clap_stands_out_and_carries(t: T) -> void:
	var last := 0.0
	while View._knock_of(last) < View.KNOCKS - 1:
		last += 0.01
	t.check(Rules.ARRIVED - last >= 0.9 and Rules.ARRIVED - last <= 1.5, "%.2f s of nothing after the last knock" % (Rules.ARRIVED - last))
	for part: String in ["crack", "thump"]:
		t.check(View.SAYS.keys().all(func(k: String) -> bool: return k == part or View.SAYS[k][0] != View.SAYS[part][0]), "%s is no other sound of the track" % part)
		# (From the longest way it is the crack that carries; the low part falls off sooner.)
		t.check(View.level_of(part, Prop.Worker.HEARS) >= (-8.0 if part == "crack" else -12.0), "%s at the end of %.0f m: %.1f dB" % [part, Prop.Worker.HEARS, View.level_of(part, Prop.Worker.HEARS)])
		t.check(View.level_of(part, 2.0) >= -0.5, "at the box as it was")
	# On the way it grows, and from far more of it is the bright part, which says where to, than the low.
	var grows := func(part: String) -> float: return View.level_of(part, 8.0) - View.level_of(part, 40.0)
	t.check(grows.call("thump") >= 5.0 and grows.call("crack") >= 2.0 and grows.call("thump") - grows.call("crack") >= 2.0, "louder along the way: the crack %.1f dB, the thump %.1f" % [grows.call("crack"), grows.call("thump")])
	t.check(View.level_of("rattle", Prop.Worker.GAP_HEARD) >= -8.0, "the open gap at the end of %.0f m: %.1f dB" % [Prop.Worker.GAP_HEARD, View.level_of("rattle", Prop.Worker.GAP_HEARD)])
	t.check(View.level_of("rattle", 2.0) <= -3.0, "and no louder beside it")
	t.eq([Prop.Worker.CLAP_EVERY, Prop.Worker.RATTLE_EVERY], [View.CLAP_EVERY, View.RATTLE_EVERY], "the walker of prop_track_gap hears them as often")

## From the track, and from every opening the sound itself calls to: it is heard from a way that leads to the flap, and somebody who
## comes along hears at once on which side. LEAD dB is what a sound TURN degrees aside has to have more in the nearer ear.
const LEAD := 4.0
const TURN := 30.0
func test_it_calls_the_way_there(t: T) -> void:
	var least := INF
	var first := INF
	var legs := 0
	var aside := 0
	for i in 12 if t.quick else 40:
		var rig := Prop.Rig.new("mp1-foot-%d" % i, 1)
		if rig.job().is_empty():
			continue
		var plan := rig.s.plan
		var f: Dictionary = rig.job()["flap"]
		var at := Rules.point_of(f, Vector3(0, 1.2, 0.3))
		var left := Floor.distances_from(plan, Way._cell(plan, at))
		var b := Prop.Worker._stand(rig.job()["gap"], Rules.BALL)
		var ear := Vector3(b.x, b.y + Way.EAR, b.z)
		var yaw := float(rig.job()["gap"]["yaw"])   # (facing the track)
		var leg := 0
		var far := 20.0
		var gone := yaw
		while not Way._sees(plan, ear, at) and leg < 30:
			var from := Way.heard(plan, ear, at)
			var there := atan2(-(from.x - ear.x), -(from.z - ear.z))
			var side := angle_difference(yaw, there)
			var lead := Way.lead(ear, yaw, from, View.PAN)
			if absf(sin(side)) >= sin(deg_to_rad(TURN)):
				least = minf(least, absf(lead))
				first = minf(first, absf(lead)) if leg == 0 else first
				aside += 1
				t.check(absf(lead) >= LEAD and (lead > 0.0) == (sin(side) > 0.0), "floor %d, opening %d, %.0f degrees aside: %.1f dB to that side" % [i, leg, rad_to_deg(side), lead])
			# Whoever looks round has it in the one ear facing one way, and in the other facing the other.
			t.check(Way.lead(ear, there - PI / 2.0, from, View.PAN) >= 10.0 and Way.lead(ear, there + PI / 2.0, from, View.PAN) <= -10.0, "floor %d, opening %d: turned aside it is in one ear" % [i, leg])
			var was := left[Floor.pos_index(plan, Way._cell(plan, ear))]
			t.check(range(2, 21).any(func(m: int) -> bool:
				var to_ := Prop.Worker.opening(plan, ear, there, m)
				return to_ != null and left[Floor.pos_index(plan, to_)] < was), "floor %d, opening %d: that way it gets nearer on foot" % [i, leg])
			far = Prop.Worker.reach_after(far, gone, there)
			gone = there
			var to := Prop.Worker.opening(plan, ear, there, far)
			if not t.check(to != null, "floor %d, opening %d: there is a way" % [i, leg]):
				break
			var nb := Move.body_at_cell(plan, to)
			ear = Vector3(nb.x, nb.y + Way.EAR, nb.z)
			yaw = there
			leg += 1
		legs = maxi(legs, leg)
		t.check(Way._sees(plan, ear, at) and Way.heard(plan, ear, at) == at, "floor %d: then it is heard from the box itself" % i)
	t.note("%d openings aside; the least lead %.1f dB, %.1f at the track; %d openings at the most" % [aside, least, first, legs])

## And what the game plays is played from there, as loud as that way is long.
func test_its_sounds_are_played_from_that_way(t: T) -> void:
	var rig := Prop.Rig.new("mp1-foot-0", 1)
	rig.out_of_car()
	var v := _show(rig)
	var flap: View = _of(v, rig.job()["flap"])
	var at := Rules.point_of(rig.job()["flap"], Vector3(0, 1.2, 0.3))
	var b := Prop.Worker._stand(rig.job()["gap"], Rules.BALL)
	var ear := Vector3(b.x, b.y + Way.EAR, b.z)
	var from := Way.heard(rig.s.plan, ear, at)
	t.check(from.distance_to(at) > 5.0, "(from the track it is heard from another side)")
	for what: String in ["crack", "thump", "rattle", "knock"]:
		flap._say(what, at, 1.0, ear)
		var p: AudioStreamPlayer3D = flap._players.back()[0]
		t.check(p.global_position.distance_to(from) < 0.01, "%s: from the first opening on the way" % what)
		t.check(is_equal_approx(p.panning_strength, View.PAN), "%s: clearly to one side" % what)
		if what != "knock":
			t.eq(p.attenuation_model, AudioStreamPlayer3D.ATTENUATION_DISABLED, "%s: by the way alone" % what)
			t.check(absf(p.volume_db - View.level_of(what, ear.distance_to(from))) < 0.01, "%s: as loud as the way is long" % what)
	v.free()

func test_the_lists_and_the_panel(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	var job := Assignment.of(Dangers.block(rig.s)["r"])
	t.eq(JobView.rows_of(job, 1.0), PackedStringArray(), "no list: its line says it")
	t.eq(QuotaView.panel_text({"needed": 100, "earned": 100}, job), "PAY MET. TRACK NOT DONE.", "the panel")
	for q: Dictionary in [{"earned": 0, "needed": 580}, {"earned": 1200, "needed": 1200}]:
		var at := Lift.quota_layout(QuotaView.panel_text(q, job))
		t.check(at.size() == 2 and at.all(func(r: Array) -> bool: return (r[2] as Vector2i).y == Lift.QUOTA_TALL), "two rows, both drawn tall: %s" % str(at))
	var low := 0
	for line: Array in Lift.quota_layout("12000 MORE TO RECORD. MISSING PIECE NOT DONE."):
		t.check(PixelFont.width(str(line[0])) * (line[2] as Vector2i).x <= Lift.QUOTA_PX.x, "\"%s\" fits the panel's width" % line[0])
	for line: Array in Lift.quota_layout("12000 MORE TO RECORD. MISSING PIECE NOT DONE."):
		low = maxi(low, (line[1] as Vector2i).y + 7 * (line[2] as Vector2i).y)
	t.check(low <= Lift.QUOTA_PX.y, "the longest refusal fits (%d of %d)" % [low, Lift.QUOTA_PX.y])
	for said: Array in JobView.SAID.values():
		var rows := str(said[0]).split("\n")
		t.check(rows.size() == 2 and rows[0].length() <= Hud.BRIEF_COLS and rows[1].length() <= Hud.BRIEF_COLS, "told in two rows: %s" % str(rows))
	t.eq(JobView.health_shown(job, {"health": 40.0}, "ok"), -1.0, "the Playroom's own health bar is left alone")
	# Told once each: on arrival, and when it is done.
	var hud := Hud.new()
	var say := Beds.Say.new()
	var jv := JobView.new()
	for phase: String in ["arriving", "unloading", "away", "away"]:
		jv.update(Dangers.block(rig.s), "0/4", phase, false, hud, say)
	t.eq(say.said, [JobView.PIECE_ARRIVED], "told once")
	t.eq(hud.job_line, "PIECE MISSING", "beside the pay")
	Prop.Worker.sign_off(rig.s)
	for _k in 2:
		jv.update(Dangers.block(rig.s), "0/4", "away", true, hud, say)
	t.eq(say.said.slice(1), ["VOICE " + JobView.PIECE_CALL], "and once when it is done")
	hud.free()

## PO2: for somebody in a hide the clap and the open gap's rattle stand far back while the Minder searches, and for nobody else and at no other time.
func test_the_clap_steps_back_for_whoever_hides_from_the_search(t: T) -> void:
	var count := HideView.new()
	count.name = "HideView"
	(Engine.get_main_loop() as SceneTree).root.add_child(count)
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	var flap: View = _of(v, rig.job()["flap"])
	var gap: View = _of(v, rig.job()["gap"])
	var at := Rules.point_of(rig.job()["flap"], Vector3(0, 1.2, 0.3))
	var loud := func(phase: String, hidden: bool, secs: float) -> float:
		count.count_phase = phase
		v.counting = phase in ["hide", "seek"]
		v.searching = phase == "seek"
		v.hidden = hidden
		for _k in roundi(secs / 0.05):
			_update(v, rig)
		flap._say("crack", at, 1.0, at + Vector3(0, 0, 6.0))
		gap._say("rattle", at, 1.0, at + Vector3(0, 0, 6.0))
		return (flap._players.back()[0] as AudioStreamPlayer3D).volume_db
	var rattle := func() -> float: return (gap._players.back()[0] as AudioStreamPlayer3D).volume_db
	var plain: float = loud.call("", false, 2.0)
	t.check(absf(plain - View.level_of("crack", 6.0)) < 0.01, "(no count: as loud as the way is long)")
	var others: float = loud.call("seek", false, 2.0)
	var rattled: float = rattle.call()
	t.check(absf(plain - others - View.Toy.DUCK_SEARCH_DB) < 0.01, "a search, on their feet: %.1f dB back, as every toy" % (plain - others))
	var mine: float = loud.call("seek", true, 1.0)
	t.check(others - mine >= 12.0, "in a hide: %.1f dB further back within a second" % (others - mine))
	t.check(rattled - float(rattle.call()) >= 12.0, "the open gap's rattle as far: %.1f dB" % (rattled - float(rattle.call())))
	# One already sounding steps back with it.
	count.count_phase = "over"
	v.searching = false
	for _k in 20:
		_update(v, rig)
	var p: AudioStreamPlayer3D = flap._players.back()[0]
	t.check(absf(p.volume_db - plain) < 0.01, "the search over: back within a second")
	t.check(absf(float(rattle.call()) - rattled - View.Toy.DUCK_SEARCH_DB) < 0.01, "and the rattle")
	t.check(absf(float(loud.call("seek", true, 1.0)) - mine) < 0.01, "(back again)")
	t.check(absf(float(loud.call("seek", false, 1.0)) - others) < 0.01, "out of the hide: back within a second")
	t.check(absf(float(loud.call("hide", true, 2.0)) - float(loud.call("hide", false, 2.0))) < 0.01, "before the search: in a hide as on their feet")
	t.check(absf(float(loud.call("", true, 2.0)) - plain) < 0.01, "no count: in a hide as on their feet")
	v.free()
	count.free()

func test_the_open_gap_is_heard(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	var gap: View = _of(v, rig.job()["gap"])
	for _k in roundi(3.0 * View.RATTLE_EVERY / 0.05):
		rig.tick()
		_update(v, rig)
	t.eq(int(gap.said.get("rattle", 0)), 3 * View.RATTLE_TICKS.size(), "a wheel ticks every %s s" % View.RATTLE_EVERY)
	rig.take("p0")
	rig.hold("p0", Rules.FIT, Rules.SET + 0.2)
	_update(v, rig)
	var had := int(gap.said["rattle"])
	for _k in roundi(2.0 * View.RATTLE_EVERY / 0.05):
		rig.tick()
		_update(v, rig)
	t.eq(int(gap.said["rattle"]), had, "and no more once the wheel is back")
	v.free()

## MP1c: the piece on the floor calls as the open gap does, and then the gap does not; before a hide with somebody in it, it is quiet;
## and the box it came from calls nobody any more, not by its flap nor by a ball in the pipes.
func test_the_piece_on_the_floor_calls(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 2)
	rig.out_of_car()
	rig.take("p0")
	rig.s.players.remove_at(0)
	rig.tick(3)
	t.eq(rig.state("elbow"), "lying", "(dropped)")
	var v := _show(rig, "p1")
	var gap: View = _of(v, rig.job()["gap"])
	var elbow: View = _of(v, rig.job()["elbow"])
	var flap: View = _of(v, rig.job()["flap"])
	var run := func(hushed: bool) -> Array:
		var had := [int(gap.said.get("rattle", 0)), int(elbow.said.get("lies", 0))]
		for _k in roundi(2.0 * View.RATTLE_EVERY / 0.05):
			rig.tick()
			if hushed:
				rig.job()["elbow"]["n"][0] = Rules.HUSHED
			_update(v, rig)
		return [int(gap.said.get("rattle", 0)) - had[0], int(elbow.said.get("lies", 0)) - had[1]]
	var each := 2 * View.RATTLE_TICKS.size()
	t.eq(run.call(false), [0, each], "it rattles from the floor every %s s, and the gap waits" % View.RATTLE_EVERY)
	t.eq(run.call(true), [each, 0], "quiet before a hide with somebody in it, and then the gap calls")
	var e: Dictionary = rig.job()["elbow"]
	t.check(elbow._at().distance_to(Vector3(e["x"], e["y"], e["z"])) < 0.5, "from where it lies")
	# The gap's own sound, no louder near by; only its reach is longer.
	t.check(range(0, 46).all(func(far: int) -> bool: return is_equal_approx(View.level_of("lies", far), View.level_of("rattle", far))) and View.SAYS["lies"][0] == View.SAYS["rattle"][0], "as loud as the gap's as far as that is heard")
	t.check(View.level_of("lies", Prop.Worker.LIES_HEARD) >= -12.0 and View.level_of("rattle", Prop.Worker.LIES_HEARD) < -30.0, "and at the end of %.0f m: %.1f dB" % [Prop.Worker.LIES_HEARD, View.level_of("lies", Prop.Worker.LIES_HEARD)])
	# From every cell: from the first opening on the way. Under it (or over it), where the way is long, louder than that and dull.
	var plan := rig.s.plan
	var at := elbow._at()
	var said := {"way": 0, "floor": 0}
	for c in range(0, plan.width * plan.height * 2, 23):
		@warning_ignore("integer_division")
		var cell := Floor.Pos.make(c / (plan.width * plan.height), c % plan.width, c % (plan.width * plan.height) / plan.width)
		if not Floor.is_walkable(plan, cell.level, cell.x, cell.y):
			continue
		var body := Move.body_at_cell(plan, cell)
		var ear := Vector3(body.x, body.y + EYE, body.z)
		var from := Way.heard(plan, ear, at)
		elbow._say("lies", at, 1.0, ear)
		var p: AudioStreamPlayer3D = elbow._players.back()[0]
		var way := ear.distance_to(from)
		var near := ear.distance_to(at) + Way.SLAB
		var by_floor := (ear.y >= Move.LEVEL_HEIGHT) != (at.y >= Move.LEVEL_HEIGHT) and near < way
		said["floor" if by_floor else "way"] += 1
		if p.global_position.distance_to(from) >= 0.01 or absf(p.volume_db - View.level_of("lies", near if by_floor else way)) >= 0.01 or (p.attenuation_filter_db < -20.0) != by_floor:
			t.check(false, "%s: from %s, %.1f dB, %.0f dB dull" % [str(ear), str(p.global_position), p.volume_db, p.attenuation_filter_db])
	t.check(said["floor"] > 20 and said["way"] > 20, "from the opening on the way there, as loud as that is long; through the floor dull, and louder (%s)" % str(said))
	# Whoever stands over it hears the Minder first: it steps back from further off than a toy does.
	v.resident = {"x": e["x"] + 13.0, "y": e["y"], "z": e["z"]}
	for _k in 20:
		_update(v, rig)
	t.check(elbow.quiet >= 19.0, "the Minder 13 m off: %.0f dB back" % elbow.quiet)
	v.resident = null
	for _k in 20:
		_update(v, rig)
	t.eq(elbow.quiet, 0.0, "(and he is gone)")
	v.counting = true
	v.searching = true
	for _k in 40:
		_update(v, rig)
	var plain := elbow.quiet
	v.hidden = true
	for _k in 40:
		_update(v, rig)
	t.check(elbow.quiet - plain >= 12.0, "%.0f dB back for a listener in a hide" % (elbow.quiet - plain))
	v.counting = false
	v.searching = false
	v.hidden = false
	rig.ball("p1")
	for _k in roundi((Rules.ARRIVED + 2.0 * View.CLAP_EVERY) / 0.05):
		rig.tick()
		_update(v, rig)
	t.eq([gap.said.get("fall", 0), gap.said.get("knock", 0), flap.said.get("crack", 0), flap.said.get("thump", 0)], [gap.said.get("fall", 0), 0, 0, 0], "a ball leads nobody to the empty box")
	rig.take("p1")
	_update(v, rig)
	t.eq((run.call(false) as Array)[1], 0, "in a hand it is quiet")
	v.free()

## BL1c: F that did not go down there fills no bar: brought along by a look, or the one that took the piece, now at the gap. Looked
## away from a friend's hands and back, the host is asked again and the bar begins with that.
func test_a_bar_has_a_press_behind_it(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	var on := func(look: Dictionary, secs: float) -> Array:
		v.look = look
		_update(v, rig)
		v.update(Dangers.block(rig.s), v.ht + secs, null, 0.05)
		return [v.press, snappedf(v.press_fill, 0.01), v.press_again and v.here]
	v.look = {}
	_update(v, rig)
	v.f_told = true
	v.holding = true
	v.went_down()
	t.eq(on.call(_look(rig, Rules.BALL), Rules.PUSH), [Rules.BALL, 0.0, false], "F from elsewhere at the lever")
	v.holding = false
	on.call(_look(rig, Rules.BALL), 0.0)
	v.holding = true
	v.went_down()
	t.eq(on.call(_look(rig, Rules.BALL), Rules.PUSH * 0.5), [Rules.BALL, 0.5, false], "F at the lever")
	v.holding = false
	on.call(_look(rig, Rules.TAKE), 0.0)
	v.holding = true
	v.went_down()
	rig.take("p0")
	t.eq(on.call(_look(rig, Rules.FIT), Rules.SET), [Rules.FIT, 0.0, false], "the F that took it does not fit it")
	v.holding = false
	on.call(_look(rig, Rules.FIT), 0.0)
	v.holding = true
	v.went_down()
	on.call(_look(rig, Rules.FIT), 0.3)
	# A glance aside is none; longer, and it is asked for anew.
	v.look = {}
	v.update(Dangers.block(rig.s), v.ht + 0.1, null, 0.05)
	v.look = _look(rig, Rules.FIT)
	v.update(Dangers.block(rig.s), v.ht + 0.1, null, 0.05)
	t.eq([v.here, v.press_again], [true, false], "a glance aside")
	v.look = {}
	v.update(Dangers.block(rig.s), v.ht + 0.1, null, 0.05)
	v.update(Dangers.block(rig.s), v.ht + 0.4, null, 0.05)
	v.look = _look(rig, Rules.FIT)
	v.update(Dangers.block(rig.s), v.ht + 0.1, null, 0.05)
	t.eq([v.here, v.press_again, v.press_fill], [true, true, 0.0], "longer: it is asked for again")
	v.update(Dangers.block(rig.s), v.ht + 1.0, null, 0.05)
	t.eq(v.press_fill, 0.0, "no bar before that")
	v.asked()
	v.update(Dangers.block(rig.s), v.ht + 0.01, null, 0.05)
	v.update(Dangers.block(rig.s), v.ht + Rules.SET * 0.5, null, 0.05)
	t.check(absf(v.press_fill - 0.5) < 0.01 and not v.press_again, "and with it the bar (%.2f)" % v.press_fill)
	v.free()

## MP1c: what F says at a friend who carries it, its bar, and what goes first.
func test_from_a_friends_hands(t: T) -> void:
	var rig := Prop.Rig.new("mp1-hand", 2)
	rig.out_of_car()
	rig.take("p0")
	Prop._before(rig, "p1", "p0", 1.2)
	var v := _show(rig, "p1")
	var body := Node3D.new()
	v.add_child(body)
	var o: Move.Body = rig.at["p0"][0]
	body.global_position = Vector3(o.x, o.y, o.z)
	v.figures = {"p0": {"view": body}}
	var b: Array = rig.at["p1"]
	var look := func(turn: float, off := 0.0) -> Dictionary:
		var out := Vector2(b[0].x - o.x, b[0].z - o.z).normalized() * off
		return {"at": Vector3(b[0].x + out.x, b[0].y + EYE, b[0].z + out.y), "yaw": b[1] + turn, "pitch": -0.2, "level": b[0].level}
	v.look = look.call(0.0)
	_update(v, rig)
	t.eq([v.press_prompt, v.press], [View.HAND, Rules.HAND], "at arm's length")
	t.check(View.HAND.length() <= 24, "one short line")
	v.holding = true
	_update(v, rig)
	v.ht += Rules.HAND_FOR * 0.5
	var elbow: View = _of(v, rig.job()["elbow"])
	t.check(absf(elbow.press_fill_of(rig.job()["elbow"], true) - 0.5) < 0.01, "the bar fills with the hold")
	v.holding = false
	v.counting = true
	_update(v, rig)
	t.eq(v.press, Rules.HAND, "in a count too")
	v.at_hide = true
	_update(v, rig)
	t.eq(v.press, -1, "but before a hide F hides")
	v.counting = false
	_update(v, rig)
	t.eq(v.press, Rules.HAND, "(with no count it is the piece)")
	t.check(not v.tap_hides, "a full hide: F is the piece's alone")
	v.room_here = true
	_update(v, rig)
	t.eq([v.press_prompt, v.press, v.tap_hides], [View.HIDE_OR_HAND, Rules.HAND, true], "one with room: a tap hides, and the line says both")
	v.room_here = false
	v.at_hide = false
	for row: Array in [[look.call(PI), "looking away"], [look.call(0.0, 0.6), "too far"], [{}, "while they can work nothing"]]:
		v.look = row[0]
		_update(v, rig)
		t.eq(v.press, -1, "not %s" % row[1])
	v.look = look.call(0.0)
	v.me = "p0"
	_update(v, rig)
	t.check(v.press != Rules.HAND, "nor from oneself")
	v.free()
	# Helping up and cutting down go before it, giving a thing after it.
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	var order := [main.find("prompt = down_view.prompt"), main.find("prompt = dangers_view.press_prompt"), main.find("elif inv_view.f_op == \"give\"")]
	t.check(order[0] >= 0 and order[0] < order[1] and order[1] < order[2], "helping, then the piece, then giving: %s" % str(order))

## MP1d: the friend sits in a hide with it: F held where one gets in takes it out; in a count F there is the hide's.
func test_out_of_a_friends_hide(t: T) -> void:
	var rig := Prop.Rig.new("mp1-hand", 2, {}, true)
	rig.out_of_car()
	rig.take("p0")
	var kinds := {}
	for h in Prop.Playroom.hides(rig.s.plan, rig.s.plan.seed):
		if kinds.has(h.kind):
			continue
		kinds[h.kind] = true
		Prop._at_hide(rig, "p0", h)
		rig.tick(2)
		Prop._climb(rig, "p0")
		if not t.check(rig.sp("p0").phase == &"inside", "(in the %s)" % h.kind):
			continue
		var v := _show(rig, "p1")
		var body := Node3D.new()
		v.add_child(body)
		var o: Move.Body = rig.at["p0"][0]
		body.global_position = Vector3(o.x, o.y, o.z)
		v.figures = {"p0": {"view": body}}
		var f := Prop.Seek.hide_front_body(rig.s.plan, h)
		v.fronts = {"p0": Vector3(f.x, f.y, f.z)}
		var got: Array = []
		for row: Array in [[0.0, 0.0, false, false], [0.0, 0.0, true, false], [0.0, 0.0, true, true], [0.0, PI, true, false], [1.4, 0.0, false, false], [1.05, 0.0, false, false]]:
			Prop._at_hide(rig, "p1", h, row[0])
			var b: Array = rig.at["p1"]
			v.look = {"at": Vector3(b[0].x, b[0].y + EYE, b[0].z), "yaw": b[1] + row[1], "pitch": -0.4, "level": b[0].level}
			v.at_hide = row[2]
			v.room_here = row[2] and h.capacity > 1
			v.counting = row[3]
			_update(v, rig)
			got.append(v.press_prompt)
			if got.size() == 1:   # and creeping, as one does on this floor
				v.look["at"] += Vector3(0, 1.13 - EYE, 0)
				_update(v, rig)
				t.eq(v.press_prompt, got[0], "%s: creeping too" % h.kind)
		t.eq(got, [View.HAND, View.HIDE_OR_HAND if h.capacity > 1 else View.HAND, "", "", "", View.HAND], "%s: before it, with F for the hide too, in a count, looking away, too far, a step back" % h.kind)
		v.free()
		Prop._climb(rig, "p0")
	t.check(kinds.size() >= 5, "every kind of hide (%s)" % str(kinds.keys()))
	t.eq([View.HIDE_OR_HAND, View.HAND], ["TAP F  HIDE    HOLD F  TAKE PIECE", "HOLD F  TAKE PIECE"], "a tap is said only where there is one")
	var hud := Hud.new()
	hud.size = Vector2(640, 360)
	var wide := float(PixelFont.width(View.HIDE_OR_HAND)) * float(hud._scale())
	t.check(wide + 8.0 * float(hud._scale()) <= 640.0, "one row in the smallest window (%.0f of 640 px)" % wide)
	hud.free()

## S1: in a count F before a hide is the hide's, also with the piece lying there.
func test_in_a_count_the_hide_goes_first(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	v.look = _look(rig, Rules.TAKE)
	var got: Array = []
	for row: Array in [[false, false], [false, true], [true, false], [true, true]]:
		v.counting = row[0]
		v.at_hide = row[1]
		_update(v, rig)
		got.append(v.press)
	t.eq(got, [Rules.TAKE, Rules.TAKE, Rules.TAKE, -1], "no count, by a hide, a count, both")
	v.free()

## S2: the bar is full when the host is satisfied, whatever its live setting.
func test_the_bar_follows_the_hosts_setting(t: T) -> void:
	var rig := Prop.Rig.new("mp1-view", 1)
	rig.out_of_car()
	var v := _show(rig)
	var gap: View = _of(v, rig.job()["gap"])
	for row: Array in [[Rules.BALL, Rules.S_PUSH, 4.0], [Rules.FIT, Rules.S_SET, 6.0]]:
		if row[0] == Rules.FIT:
			rig.take("p0")
			_update(v, rig)
		v.tuning = Settings.make({row[1]: row[2]})
		t.eq(gap.press_of(rig.job()["gap"], _look(rig, row[0]))[1], row[0], "(at thing %d)" % row[0])
		gap.press_fill_of(rig.job()["gap"], true)
		v.ht += float(row[2]) * 0.5
		t.check(absf(gap.press_fill_of(rig.job()["gap"], true) - 0.5) < 0.01, "%s at %s s: half full after half of it" % [row[1], row[2]])
		gap.press_fill_of(rig.job()["gap"], false)
	v.free()

func test_every_sound_is_there(t: T) -> void:
	for cue: String in View.SAYS:
		var row: Array = View.SAYS[cue]
		t.check(ResourceLoader.exists("res://assets/sfx/" + str(row[0])), "%s: %s ships" % [cue, row[0]])
		t.check(float(row[2]) <= 0.0 and float(row[2]) >= -18.0, "%s: its trim only lowers" % cue)
	for what: String in ["elbow", "gap", "flap", "flap_door"]:
		t.check(ResourceLoader.exists(View.MINE + what + ".glb"), "%s.glb ships" % what)
	# The knocks go along the way, from the gap to the flap.
	var way := PackedVector3Array([Vector3(0, 1, 0), Vector3(10, 1, 0), Vector3(10, 1, 10), Vector3(20, 1, 10)])
	var near := -1.0
	for k in View.KNOCKS:
		var at := View.knock_at(way, k)
		t.check(at.x + at.z > near and Vector2(at.x - 10.0, at.z).length() < 15.0, "knock %d is nearer the flap" % k)
		near = at.x + at.z
