# RISE1: how the Reactor's four go from one clip to the next (client/crew_rise.gd over client/station_crew_view.gd), and how
# far off and to which side their crawling is heard. The host is the real one (sim/station_floor.gd, its own ticks); its
# blocks come over a line with a delay and lost messages and are drawn at 24 frames a second, as a film has them, the way
# net/client.gd picks the two to draw between. What is measured is the skeleton as drawn, after everything on it.
extends RefCounted

const T = preload("res://tests/t.gd")
const Crew = preload("res://client/station_crew_view.gd")
const Rise = preload("res://client/crew_rise.gd")
const Way = preload("res://client/dangers/way_heard.gd")
const SR = preload("res://sim/station_floor.gd")
const Station = preload("res://sim/station.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Session = preload("res://net/session.gd")
const StationTest = preload("res://tests/test_station_view.gd")

const FRAME := 1.0 / 24.0
const JOINTS: Array[String] = ["Hips", "Spine2", "Head", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase", "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
## A head this high is a body that has got up: crawling it is 0.3 to 0.5 m, running 1.16 to 1.29 m.
const UP := 1.0

## Where every joint is in the world once all that changes the skeleton has run.
class Probe extends SkeletonModifier3D:
	var at := {}
	func _process_modification() -> void:
		var sk := get_skeleton()
		for b: String in JOINTS:
			at[b] = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin

class Screen:
	var crew: Node3D
	var probes: Array[Probe] = []
	func _init(clips: bool) -> void:
		var keep := Crew.zombie_motion
		Crew.zombie_motion = clips
		crew = Crew.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(crew)
		Crew.zombie_motion = keep
		crew._cue_at = 0.0
		crew.frame_dt = FRAME
		for v: CrewView in crew.figures:
			var p := Probe.new()
			v.skel.add_child(p)
			probes.append(p)
	func show(a: Variant, b: Variant, k: float) -> void:
		crew.show_blocks(a, b, k)
		for v: CrewView in crew.figures:
			v.skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	func joints(i: int) -> Dictionary:
		return probes[i].at.duplicate()

static func _pose(at: Vector3, yaw: float, phase: String, clock: float) -> Array:
	return [at.x, at.y, at.z, yaw, 0.0, phase, clock]

## The furthest any joint goes from one frame to the next in the running clip itself, the body going at `speed`: the most
## that may be seen of any way from one clip to the next.
static func _limit(clips: bool, speed: float) -> float:   # (and 3 mm: the frames fall elsewhere in the clip)
	var s := Screen.new(clips)
	var most := 0.0
	var was := {}
	var at := Vector3(10, 0, 10)
	for f in 24 * 20:
		at += Vector3(0, 0, -speed * FRAME)
		var b := {"crew": [_pose(at, 0.0, "zombie_run", fposmod(f * FRAME * SR.RUN_CLIP_RATE, 0.8))]}
		s.show(b, b, 1.0)
		var now := s.joints(0)
		if f > 24:
			for j: String in JOINTS:
				most = maxf(most, (now[j] as Vector3).distance_to(was[j]))
		was = now
	s.crew.free()
	return most + 0.003

## The host's ticks: [host seconds, the four's poses, whom it let one catch]. `player` says where the one player stands
## (given the floor and the seconds since the first stood up, -1 before).
static func _host(seed_name: String, seconds: float, player: Callable, given := {}) -> Dictionary:
	var plan := Station.generate_station(seed_name, 7)
	var st := SR.make(plan)
	st.seek_fix = true
	st.engine_solid = true
	var tuning := Settings.make(given)
	st.power = SR.Power.EMERGENCY
	st.hold_left = 0.0
	var ticks: Array = []
	var stood := -1.0
	var caught := -1.0
	var by := -1
	var t := 0.0
	var events: Array[Dictionary] = []
	while t < seconds:
		t += Session.TICK
		var me: Move.Body = player.call(st, t - stood if stood >= 0.0 else -1.0)
		var got := SR.step(st, [SR.Crew.make("p0", me, &"ok" if caught < 0.0 else &"down", &"walk", false, true)] as Array[SR.Crew], t, Session.TICK, tuning, events)
		if stood < 0.0 and st.bodies[0].phase in ["zombie_run", "zombie_walk"]:
			stood = t
		if caught < 0.0 and not got.is_empty():
			caught = t
			for i in 4:
				by = i if st.bodies[i].feeding == "p0" else by
		ticks.append([t, SR.seat_poses(st, tuning)])
	return {"ticks": ticks, "stood": stood, "caught": caught, "by": by, "plan": plan}

## Those ticks on a screen `delay` seconds away; `lost` says which ticks never come. {frames: [{t (host time drawn), at, joints, state}]}
## of figure `who`.
static func _drawn(host: Dictionary, clips: bool, delay: float, lost: Callable, who := 0, from := 0.0) -> Array:
	var s := Screen.new(clips)
	var out: Array = []
	var ticks: Array = host["ticks"]
	var plan: Object = host["plan"]
	s.crew.set_bodies(plan.station["bodies"])
	var now: float = from
	var end: float = ticks[ticks.size() - 1][0]
	while now < end:
		now += FRAME
		var rt := now - delay - Session.INTERP_DELAY
		var a: Variant = null
		var b: Variant = null
		for k in ticks.size():
			var ht: float = ticks[k][0]
			if ht + delay > now or ht < from or (lost.is_valid() and bool(lost.call(ht))):
				continue
			if ht <= rt or a == null:
				a = ticks[k]
			elif b == null:
				b = ticks[k]
		if a == null:
			continue
		if b == null:
			b = a
		var k := clampf((rt - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0) if b != a else 0.0
		s.show({"crew": a[1]}, {"crew": b[1]}, k)
		var pa: Array = a[1][who]
		var pb: Array = b[1][who]
		out.append({"t": rt, "now": now, "at": (s.crew.figures[who] as Node3D).global_position, "joints": s.joints(who), "state": s.crew.states[who],
			"host": Vector3(lerpf(pa[0], pb[0], k), 0.0, lerpf(pa[2], pb[2], k))})
	s.crew.free()
	return out

## The furthest a joint went between two frames: [metres, which, when]. What the host's own place jumped by after lost
## messages (more than a body can run) is left out.
static func _worst(frames: Array) -> Array:
	var most := [0.0, "", 0.0]
	for f in range(1, frames.size()):
		var gone: Vector3 = frames[f]["at"] - frames[f - 1]["at"]
		var pace: float = {"lying": 0.0, "crawling": SR.CRAWL_SPEED, "searching": SR.SEARCH_SPEED, "pursuing": SR.LUNGE_SPEED}[frames[f]["state"]]
		var over := gone - gone.limit_length(pace * FRAME * 1.2)
		for j: String in JOINTS:
			var d: float = ((frames[f]["joints"][j] as Vector3) - frames[f - 1]["joints"][j] - over).length()
			if d > float(most[0]):
				most = [d, j, frames[f]["t"]]
	return most

static func _beside(st: SR.StationFloor, since: float) -> Move.Body:
	var b := st.bodies[0].body
	if since >= 0.0:
		return Move.Body.make(b.x, b.z, 0, 0.0)   # right where it gets up
	return Move.Body.make(b.x + 0.4, b.z, 0, 0.0)

static func _far(st: SR.StationFloor, _since: float) -> Move.Body:
	var lift: Vector3 = st.plan.station["plinth"]
	return Move.Body.make(lift.x, lift.z, 0, 0.0)

const LINES := [["a good line", 0.0, 0.0], ["200 ms", 0.2, 0.0], ["200 ms, four in a row lost each second", 0.2, 0.2]]

static func _lost(each: float, shift: float) -> Callable:
	return func(ht: float) -> bool: return fposmod(ht + shift, 1.0) < each + 1e-6

func test_no_joint_goes_further_in_a_frame_than_in_the_run(t: T) -> void:
	for clips: bool in [true, false]:
		var run := _limit(clips, SR.RUN_SPEED)
		var lunge := _limit(clips, SR.LUNGE_SPEED)
		t.note("the run (%s clips): %.3f m a frame at most, %.3f in a lunge" % ["downloaded" if clips else "own", run, lunge])
		for row: Array in [["somebody stands by it", _beside, lunge], ["nobody near", _far, run]]:
			for seed_i in (1 if t.quick else 4):
				var host := _host("rise-%d" % seed_i, 11.0, row[1])
				for line: Array in LINES:
					for shift: float in ([0.0] if float(line[2]) == 0.0 else ([0.1, 0.5] if t.quick else [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9])):
						var frames := _drawn(host, clips, line[1], _lost(line[2], shift) if float(line[2]) > 0.0 else Callable(), int(host["by"]) if int(host["by"]) >= 0 else 0)
						var w := _worst(frames)
						var seen := {}
						for f: Dictionary in frames:
							seen[f["state"]] = true
						t.check(seen.has("lying") and seen.has("crawling") and (seen.has("pursuing") or seen.has("searching")), "%s: all of it was seen (%s)" % [row[0], seen.keys()])
						t.check(float(w[0]) <= float(row[2]), "%s, seed %d, %s +%.1f, %s clips: %s went %.3f m in a frame at %.2f s (the run: %.3f)" % [
							row[0], seed_i, line[0], shift, clips, w[1], w[0], w[2], row[2]])
						for f: Dictionary in frames:
							if (f["at"] as Vector3).distance_to(f["host"]) > 0.001:
								t.check(false, "%s: drawn %.3f m from the host's place" % [row[0], (f["at"] as Vector3).distance_to(f["host"])])
								break

# Whoever is caught as soon as the rules can is caught by a body that has got up: on the frame the catch comes to the screen.
func test_it_is_up_before_the_host_can_let_it_catch(t: T) -> void:
	var soonest := INF
	var lowest := INF
	for seed_i in (2 if t.quick else 8):
		var host := _host("rise-%d" % seed_i, 9.0, _beside)
		if not t.check(float(host["caught"]) > 0.0, "somebody who stands where it gets up is caught"):
			continue
		var i := int(host["by"])
		var stands := INF
		for k: Array in host["ticks"]:
			if str(k[1][i][5]) == "zombie_run":
				stands = float(k[0])
				break
		soonest = minf(soonest, float(host["caught"]) - stands)
		for clips: bool in [true, false]:
			for line: Array in LINES.slice(0, 2):
				var last := {}
				for f: Dictionary in _drawn(host, clips, line[1], Callable(), i):
					if float(f["now"]) >= float(host["caught"]) + float(line[1]):
						last = f
						break
				var head: float = last["joints"]["Head"].y
				t.check(head >= UP, "seed %d, %s, %s clips: caught %.2f s after it stood up, its head at %.2f m" % [seed_i, line[0], clips, float(host["caught"]) - stands, head])
			# And with 200 ms and a fifth of a second lost each second.
			var least := INF
			for shift: float in [0.0, 0.2, 0.4, 0.6, 0.8]:
				for f: Dictionary in _drawn(host, clips, 0.2, _lost(0.2, shift), i):
					if float(f["now"]) >= float(host["caught"]) + 0.2:
						least = minf(least, f["joints"]["Head"].y)
						break
			lowest = minf(lowest, least)
			t.check(least >= UP, "seed %d, messages lost: its head at %.2f m" % [seed_i, least])
	t.note("with messages lost the lowest head at a catch is %.2f m" % lowest)
	t.check(soonest >= 0.4 - 1e-6 and soonest < 0.46, "the soonest catch is 0.40 s after it stands (%.2f)" % soonest)

## One figure sent from one phase to another at frame 0, on a straight way: its frames, from half a second before.
static func _switch(clips: bool, from: String, to: String, clock: float, speed: float, turn := 0.0, frames := 40) -> Array:
	var s := Screen.new(clips)
	var pace := {"still": 0.0, "zombie_crawl": SR.CRAWL_SPEED, "zombie_run": speed, "zombie_walk": SR.SEARCH_SPEED}
	var rate := {"still": 0.0, "zombie_crawl": 1.0, "zombie_run": SR.RUN_CLIP_RATE, "zombie_walk": SR.RUN_CLIP_RATE * SR.SEARCH_SPEED / SR.RUN_SPEED}
	var at := Vector3(10, 0, 10)
	var yaw := 0.3
	var out: Array = []
	for f in range(-12, frames):
		var phase := from if f < 0 else to
		if f == 0:
			clock = 0.0
			yaw += turn
		clock = fposmod(clock + float(rate[phase]) * FRAME, 5.13 if phase == "zombie_crawl" else 0.8)
		at += Vector3(-sin(yaw), 0, -cos(yaw)) * float(pace[phase]) * FRAME
		var b := {"crew": [_pose(at, yaw, phase, clock)]}
		s.show(b, b, 1.0)
		out.append({"t": f * FRAME, "at": at, "joints": s.joints(0), "state": s.crew.states[0]})
	s.crew.free()
	return out

func test_every_switch_is_a_way_and_not_a_cut(t: T) -> void:
	for clips: bool in [true, false]:
		var run := _limit(clips, SR.RUN_SPEED)
		var lunge := _limit(clips, SR.LUNGE_SPEED)
		for row: Array in [["still", "zombie_crawl"], ["zombie_crawl", "zombie_run"], ["zombie_crawl", "zombie_walk"], ["zombie_run", "zombie_walk"],
				["zombie_walk", "zombie_run"], ["zombie_run", "zombie_crawl"], ["zombie_walk", "zombie_crawl"], ["zombie_run", "still"]]:
			for turn: float in [0.0, 0.8, -0.8]:
				for clock: float in ([4.2] if t.quick else ([0.0, 1.0, 2.0, 3.0, 4.1, 4.2, 4.3, 5.0] if str(row[0]) == "zombie_crawl" else [0.0, 0.15, 0.3, 0.45, 0.6, 0.75])):
					var frames := _switch(clips, row[0], row[1], fposmod(clock, 0.8) if str(row[0]) != "zombie_crawl" else clock, SR.RUN_SPEED, turn)
					# (The facing is the host's: between clips on its feet and down to the floor a figure turns with it as it always did.)
					if turn != 0.0 and str(row[0]) in ["zombie_run", "zombie_walk"]:
						continue
					var w := _worst(frames)
					# (The host stands one up when it has crawled 4.2 s. A host who tunes that has it up from anywhere in the crawl: no
					# further than in the lunge.)
					var most := run if str(row[0]) != "zombie_crawl" or absf(clock - SR.CRAWL_TIME) < 0.15 else lunge
					t.check(float(w[0]) <= most, "%s to %s at %.1f, turned %.1f, %s clips: %s went %.3f m in a frame, %.2f s in (the run: %.3f)" % [row[0], row[1], clock, turn, clips, w[1], w[0], w[2], most])
					var least := INF
					var which := ""
					for f: Dictionary in frames:
						for j: String in JOINTS:
							if (f["joints"][j] as Vector3).y < least:
								least = (f["joints"][j] as Vector3).y
								which = "%s %.2f s in" % [j, f["t"]]
					t.check(least >= -0.035, "%s to %s, %s clips: nothing goes through the floor (%.3f m, %s)" % [row[0], row[1], clips, least, which])

# What bears weight does not slide: a palm while the body goes past it, the first foot while the body goes over it.
func test_palms_and_the_first_foot_hold_the_floor(t: T) -> void:
	for clips: bool in [true, false]:
		for to: String in ["zombie_run", "zombie_walk"]:
			var frames := _switch(clips, "zombie_crawl", to, 4.2, SR.RUN_SPEED)
			var foot := 0
			var slid := 0.0
			var palms: Array[float] = [0.0, 0.0]
			var came := 0.0
			for f in range(1, frames.size()):
				var at: float = frames[f]["t"] + FRAME
				var d := func(j: String) -> float:
					var v: Vector3 = frames[f]["joints"][j] - frames[f - 1]["joints"][j]
					return Vector2(v.x, v.z).length()
				if at > Rise.STEP_BY + FRAME and at <= Rise.PUSH_TO + 0.01:
					foot += 1
					slid += float(d.call("RightToeBase"))
					came += Vector2(frames[f]["at"].x - frames[f - 1]["at"].x, frames[f]["at"].z - frames[f - 1]["at"].z).length()
				if at > FRAME and at < 0.1:
					palms[0] = maxf(palms[0], float(d.call("LeftHand")))
					palms[1] = maxf(palms[1], float(d.call("RightHand")))
			t.check(foot >= 2 and slid <= 0.05, "%s, %s clips: the first foot stays while the body goes %.2f m (it slid %.3f m)" % [to, clips, came, slid])
			var palm := minf(palms[0], palms[1])   # (one may have been in the air in the crawl)
			# (In the rig's own crawl it goes on its forearms with the shoulders high: there the arm is at its end at once.)
			t.check(not clips or palm <= 0.06, "%s, %s clips: a palm stays (%.3f m in a frame)" % [to, clips, palm])
			var heights: Array[float] = []
			for f in range(12, 24):
				heights.append(frames[f]["joints"]["Head"].y)
			t.note("%s, %s clips: the head, frame by frame: %s" % [to, "downloaded" if clips else "own", heights.map(func(h: float) -> String: return "%.2f" % h)])
			for f in range(13, 21):
				t.check(frames[f]["joints"]["Head"].y >= frames[f - 1]["joints"]["Head"].y - 0.005, "%s: it only goes up" % to)

# It stays over somebody it has put down, still in the running clip and on one spot; whoever comes late sees them as they are.
func test_over_a_victim_and_for_a_late_joiner(t: T) -> void:
	var host := _host("rise-0", 14.0, _beside)
	var i := int(host["by"])
	var frames := _drawn(host, true, 0.2, Callable(), i)
	var after := frames.filter(func(f: Dictionary) -> bool: return float(f["t"]) > float(host["caught"]) + 1.0)
	t.check(after.size() > 24 and after.all(func(f: Dictionary) -> bool: return float(f["joints"]["Head"].y) >= UP), "over its victim it stands")
	var from := float(host["caught"]) + 1.0
	var late := _drawn(host, true, 0.2, Callable(), i, from)
	t.check(float(late[0]["joints"]["Head"].y) >= UP, "a late joiner sees at once who is up (%.2f m)" % float(late[0]["joints"]["Head"].y))
	t.check(late.all(func(f: Dictionary) -> bool: return float(f["joints"]["Head"].y) >= UP), "and it is up from there on")
	var w := _worst(late.slice(1))
	t.check(float(w[0]) <= _limit(true, SR.LUNGE_SPEED), "with nothing that snaps after it (%s %.3f m)" % [w[1], w[0]])

# --- their crawling, heard ------------------------------------------------------------------------------------------

## As it was: the engine's fall from 2 m, nothing at 14 m.
static func _was_db(d: float) -> float:
	return 20.0 * log(2.0 / d) / log(10.0) + 20.0 * log(maxf(1e-4, 1.0 - d / 14.0)) / log(10.0)

func test_the_crawl_carries_twenty_metres(t: T) -> void:
	for d: float in [0.3, 0.7, 1.0, 2.0, 3.0]:
		t.check(absf(Crew.drag_db(d) - _was_db(d)) < 0.01, "at %.1f m it is as loud as it was (%.1f dB)" % [d, Crew.drag_db(d)])
	var last := INF
	for k in 100:
		var db := Crew.drag_db(0.25 * (k + 1))
		t.check(db <= last + 1e-6, "never louder further off (%.2f m)" % (0.25 * (k + 1)))
		last = db
	t.check(Crew.drag_db(20.0) >= _was_db(7.0) - 0.5, "20 m off it is what it was at 7 m (%.1f dB, then %.1f)" % [Crew.drag_db(20.0), _was_db(7.0)])
	t.check(Crew.drag_db(22.0) <= -60.0, "and it is gone at 22 m")

func test_its_side_is_clear(t: T) -> void:
	var ear := Vector3(10, 1.65, 10)
	for yaw: float in [0.0, 1.1, -2.4]:
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
		for d: float in [2.0, 5.0, 11.0, 19.0]:
			for deg: float in [10.0, 30.0, 60.0, 90.0, 150.0]:
				for hand: float in [1.0, -1.0]:
					var to := (ahead * cos(deg_to_rad(deg)) + right * hand * sin(deg_to_rad(deg))) * d
					var put := Crew.aside(ear, right, ear + to + Vector3(0, -1.15, 0))
					var lead := -hand * Way.lead(ear, yaw, put, Crew.DRAG_PAN)
					var plain := -hand * Way.lead(ear, yaw, ear + to, 1.0)
					t.check(lead >= plain, "%.0f degrees aside at %.0f m: %.1f dB between the ears, it was %.1f" % [deg, d, lead, plain])
					if deg == 30.0:
						t.check(lead >= 5.5, "30 degrees aside at %.0f m: the side is clear (%.1f dB)" % [d, lead])
					t.check(absf(Vector2(put.x - ear.x, put.z - ear.z).length() - d) < 0.01, "as far off")
					t.check((put - ear).dot(ahead) * to.dot(ahead) >= -1e-3, "and in front or behind as it is")

func test_a_wall_makes_it_quieter_and_never_silent(t: T) -> void:
	var walled := 0
	for seed_i in (2 if t.quick else 8):
		var fp := Station.generate_station("rise-ear-%d" % seed_i, 7)
		var level := StationTest._level(fp)
		var crew: Node3D = StationTest._view(level).get("crew")
		for i in 4:
			var at: Vector3 = fp.station["bodies"][i]["at"] + Vector3(0, 0.5, 0)
			for cy in fp.height:
				for cx in fp.width:
					if (cx * 7 + cy * 3 + i) % 11 != 0 or not Way.Floor.is_walkable(fp, 0, cx, cy):
						continue
					var ear := Vector3(Station.wc(cx), 1.65, Station.wc(cy))
					var d := Vector2(at.x - ear.x, at.z - ear.z).length()
					if d > Crew.DRAG_FAR or d < 0.5:
						continue
					crew.hear(i, ear, Vector3.RIGHT, at, true)
					var got: Dictionary = crew._drags[i]
					var open := Way._sees(fp, ear, at)
					t.check(bool(got["seen"]) == open, "a wall is a wall")
					if open:
						t.check(absf(float(got["db"]) - Crew.drag_db(d)) < 0.01, "with nothing between it is as far as it is")
						continue
					walled += 1
					t.check(float(got["db"]) <= Crew.drag_db(d) - 3.0 or float(got["db"]) <= Crew.WALL_LEAST_DB + 0.01, "behind a wall it is quieter (%.1f dB, open %.1f)" % [got["db"], Crew.drag_db(d)])
					t.check(float(got["db"]) >= Crew.WALL_LEAST_DB - 0.01, "and not silent %.0f m off (%.1f dB)" % [d, got["db"]])
					t.check(float(got["db"]) >= -24.0, "never more than 7 dB under one in the open 20 m off (%.1f dB)" % float(got["db"]))
					var from := Way.heard(fp, ear, at)
					t.check(Vector2((got["to"] as Vector3).x, (got["to"] as Vector3).z).distance_to(Vector2(from.x - ear.x, from.z - ear.z)) < 0.01, "from the first opening on the way")
		level.free()
	t.check(walled > 20, "walls were between often enough (%d)" % walled)

func test_four_at_once_are_no_carpet(t: T) -> void:
	var s := Screen.new(true)
	var cam := Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 1.65, 0)
	var one := db_to_linear(Crew.drag_db(3.0)) ** 2
	for d: float in [2.0, 5.0, 7.0, 10.0, 15.0, 20.0]:
		var poses: Array = []
		for i in 4:
			var a := 0.6 * i - 0.9
			poses.append(_pose(Vector3(sin(a), 0, -cos(a)) * (d + 0.1 * i), 0.0, "zombie_crawl", 1.0))
		s.crew.frame_dt = 0.0
		for again in 2:
			s.show({"crew": poses}, {"crew": poses}, 1.0)
		var all := 0.0
		for i in 4:
			all += db_to_linear(float(s.crew._drags[i]["db"])) ** 2
			t.check(s.crew._crawl[i].playing, "each is heard")
			t.check(absf(s.crew._crawl[i].volume_db - minf(3.0, Sfx.BASE_DB + float(s.crew._drags[i]["db"]))) < 0.01, "as loud as is worked out")
		t.check(absf(float(s.crew._drags[0]["db"]) - Crew.drag_db(d)) < 0.01, "the nearest at %.0f m is as loud as alone" % d)
		if d >= 5.0:
			t.check(all <= one, "four at %.0f m are together %.1f dB: no louder than one at 3 m" % [d, 10.0 * log(all) / log(10.0)])
	cam.free()
	s.crew.free()
