# The game's one way to play, alone or with friends: the network client. Playing alone is a room on
# this machine (net/local_room.gd: the server's own host code over in-memory pipes); playing together
# is net/room_client.gd over a WebSocket. Both are a RoomClient, and this file is the only client
# script that talks to it. The rules run in exactly one place: the host.
#
# Per frame (step), like the network README's example:
#   rc.poll -> move the player's own body with the rules (net/session.gd move_local, the stamina rules'
#   gait and speed, the instrument's walk cap: instant, the host checks it) -> rc.frame with the REAL
#   camera and fields of view -> one snapshot Dictionary for main.gd with the names the single-player
#   bridge used (phase, me, orderly, inst, tapes, events, plan, ...), built from the frame
#   (`f.orderly`, `f.visible`, `f.dark`: drawn exactly as given), `client.latest` and `client.events`.
# Everything rule-like here is read-only geometry the client needs to draw and to move its own body:
# whether a call button is in reach, which half of the car you stand on, the squeak's audibility from
# where the Orderly is DRAWN. The run itself is never stepped here.
#
# The Playroom (docs/floors/playarea.md sections 3, 4 and 9; sim/seek.gd): F at a hide's front (or in a
# hide) is a hide press (LocalFrame.hide, hide_fast with sprint held), W held in a hide is a peek. The
# body stays still while the rules hold it: getting in or out, inside, found, at the party table (the
# host places it there). Inside, the camera sits back in the hide, or leans to the gap at the hide's eye
# and turns only within the gap (`hideCam`). The snapshot carries the seek block, this player's row in
# it, the newest count event, the hide in reach; other players in hides are drawn in them (crouched,
# sunk to the hide's eye, side by side in a hide that holds several), and those at the party table sit.
#
# Down first, then out (sim/run.gd downs; T8a): down, the player's own body crawls at CRAWL_PACE (the
# rules' crawl, a little under) and nothing else they press counts; the eyes are on the floor
# (eye_height.gd). F held goes to the host for a player on their feet whenever the run has days or downs.
# The snapshot carries the host's downs block ("downs") for client/down_view.gd.
extends RefCounted

const RoomClient = preload("res://net/room_client.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Client = preload("res://net/client.gd")
const Session = preload("res://net/session.gd")
const Protocol = preload("res://net/protocol.gd")
const AirSound = preload("res://client/air_sound.gd")
const Pose = preload("res://net/pose.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Entity = preload("res://sim/entity.gd")
const Floor = preload("res://sim/floor.gd")
const Follow = preload("res://sim/follow.gd")
const Instr = preload("res://sim/instrument.gd")
const Landing = preload("res://sim/landing.gd")
const Move = preload("res://sim/move.gd")
const Sight = preload("res://sim/sight.gd")
const Stamina = preload("res://sim/stamina.gd")
const M = preload("res://sim/jsmath.gd")
const EyeHeight = preload("res://client/eye_height.gd")
const Leap = preload("res://sim/leap.gd")
const Settings = preload("res://sim/settings.gd")
const Day = preload("res://sim/day.gd")
const Prison = preload("res://sim/prison.gd")
const Places = preload("res://sim/places.gd")
const Pace = preload("res://client/build_ahead.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Orientation = preload("res://sim/orientation.gd")
const Playroom = preload("res://sim/playroom.gd")
const Seek = preload("res://sim/seek.gd")
const Hides = preload("res://sim/hides.gd")
const Furniture = preload("res://sim/furniture.gd")
const SearchView = preload("res://client/search_view.gd")
const WardHides = preload("res://client/ward/hides_view.gd")
const CallReach = preload("res://client/call_reach.gd")

const PLAYER_RADIUS := 0.3
## The eyes of a player lying on their bunk (whole centimetres: it goes to the host as the frame's eye).
const BED_EYE := 0.8
## The door-hold button inside the car, car-local v: where client/lift.gd draws it.
const HOLD_BUTTON_V := Lift.HOLD_BUTTON.x
## Where a spectator's camera stands until the host admits them (car-local u): the middle of the car.
const WATCH_U := Run.CAR_DEPTH / 2.0
## The Playroom. Sat back in a hide: the eyes this far down from the hide's eye, and this far back from
## the inside spot (away from the gap). At the party table: the eyes of a seated player.
const SAT_DROP := 0.12
const SAT_BACK := 0.3
const SEAT_EYE := 0.95
## Mask height in the sitting clip before lowering the model onto the child-size chair.
const CREW_SEAT_MASK := 1.15
## Seen from outside, a player in a hide is drawn crouched with the mask at the hide's eye, sunk to it
## (CREW_CROUCH_MASK: the crouched figure's mask, EyeHeight.CREEP); in the ball pit a little higher, so
## the head shows between the balls. Several in one hide sit SLOT_GAP apart.
const CREW_CROUCH_MASK := 1.13
const PIT_HEAD := 0.5
const SLOT_GAP := 0.55
## Peeking from the ball pit the camera is just over the balls' tops (the pit's eye, 0.3 m, is under them).
const PIT_PEEK_EYE := 0.47
## Sat back in the ball pit (T15m, owner: "should just lower your camera"): the eyes at the balls, so the
## room stays in view over them.
const PIT_SAT_EYE := 0.42
## Peeking: how far up or down the gap lets you look.
const PEEK_PITCH := 0.35
## After F for a hide, the body waits this long at most for the host's answer before it may move: until they are in it, or
## until the host has taken that press and they are not (WR6).
const HIDE_WAIT := 1.0
## A downed player crawls this fast (m/s): a little under the rules' crawl speed, so the run's body follows
## the screen's exactly (sim/run.gd CRAWL_SPEED).
const CRAWL_PACE := Run.CRAWL_SPEED * 0.95
const Station = preload("res://sim/station.gd")
## RN3: how long the "creep to crawl in" prompt stays after the crawl's mouth stopped a standing player (s).
const CRAWL_REFUSED_HOLD := 1.2

var rc: RoomClient
var local := false
## The player's own body (null until the host places it), their tank, gait and speed this frame.
var body: Move.Body = null
## WN1: the floor's own walk, in place of the floor plan's (client/ward/floor.gd walk: the Hanging Ward played as a
## normal level). Called with (body, dx, dz), returns the body after the step. Empty: the plan's walk, as always.
var walker := Callable()
## WC1: on the Hanging Ward with its call (net/host_rules.gd ward_call), the station's button (feet), set by client/main.gd
## each frame from the Ward's block; null everywhere else, where the call is at the car's doors.
var call_spot: Variant = null
var tank: Stamina.Stamina = Stamina.fresh_stamina()
## The nerve bar's carton (sim/nerve.gd): the host time my drink ends (-INF for none). No sprint until then, as the host.
var drink_until := -INF
var gait: StringName = &"walk"
## Seconds left on the crawl's "creep to crawl in" prompt (RN3); 0 when the mouth has not stopped you lately.
var crawl_refused := 0.0
var speed := 0.0
## The eyes' height above the feet this frame (eye_height.gd: standing, creeping, down, eased). The
## camera is drawn from it (snapshot `me.eye`, camera_point) and the client's frame carries the same
## number to the rules, so what counts as looking is what the screen shows.
var eye := EyeHeight.STAND
var _eye := EyeHeight.new()
## MOVE1, the hop (sim/leap.gd): seconds since this player's own hop began (INF on the ground), how far it lifts the
## eyes this frame (inside `eye`, so what counts as looking is still what the screen shows), and whether it landed
## this frame (main.gd plays the landing).
var hop_t := INF
var hop_rise := 0.0
var hop_landed := false
## MOVE1 stage 2: a fall seen on this screen: the drop (m), the seconds since it began, how long it takes to come down
## (free fall), so the eyes come down through it rather than in one frame; and whether it ended this frame (main.gd
## plays the landing).
var fall_drop := 0.0
var fall_t := INF
var fall_time := 0.0
var fall_landed := false
## MOVE2: the host's run has jumping and falling (its world's "leaps"; the live setting move.leaps decides the rest).
static func leaps_flag(cl: Variant) -> bool:
	return cl != null and cl.latest is Dictionary and (cl.latest as Dictionary).get("leaps") == true
## MOVE2: the lip of a fall the walk made this frame (client/ward/floor.gd fall_lip_new), sent once; null otherwise.
var fall_lip: Move.Body = null
## MOVE1: the clock (ms) each crewmate's hop began on this screen, from the snapshot that first had them "air".
var _air_from := {}
## The floor the player is on, and its dump (built once per floor).
var plan: Floor.FloorPlan = null
var car: Run.CarGeometry = null
var plan_dict: Dictionary = {}
var plan_depth := -1
## Milliseconds the last step took (poll, the player's move, the client's frame, the snapshot), and
## the newest frame.
var last_ms := 0.0
## LOAD1: this frame's milliseconds in the room's poll (alone: the rules run there).
var poll_ms := 0.0
var frame: Client.Frame = null
## Test hook: walking along the rules' own path.
var auto_status := "idle"
## Counts per run of what this screen showed (tests): frames on which it saw the Orderly on two frames
## running, and those of them on which the drawn pose changed (must stay 0).
var watched_pairs := 0
var watched_moves := 0
var _client: Client = null
var _ev_index := 0
var _em_index := 0
var _face_on_place := false
var _call_floors := 0
var _false_stop := false
var _auto: Follow.PathWalk = null
var _auto_stuck := 0.0
var _auto_pace := 0.0
var _auto_gait: StringName = &"walk"
var _orderly_tpl: Entity.OrderlyState = null
var _sight_ahead := AirSound.Ahead.new()
var _prev_seeing := false
var _prev_pose: Variant = null
## The bunk prompt's fill: seconds F has been held on a bunk (display only: the host decides), and
## whether F must be let go first (it was held when the player got up, as the rules want).
var _bed_hold := 0.0
var _bed_release := false
## The Playroom: the floor's hides and party-table seats (pure functions of the plan; [] elsewhere).
var hides: Array[Playroom.Hide] = []
var seats: Array[Playroom.Seat] = []
## Seconds left of waiting for the host after a hide press (the body stays still meanwhile).
var _hide_wait := 0.0
var _hide_wait_phase := ""
## WH1d: the Hanging Ward's walk model while the Ward is played as a level (client/ward/floor.gd model, set by
## client/main.gd with `walker`), for its homes' hides (client/ward/hides_view.gd); null everywhere else.
var ward_model: Object = null
var _ward_was_in := false

func _init(room: RoomClient, is_local: bool) -> void:
	rc = room
	local = is_local

## The NetClient of the run being played (null in the lobby).
func client() -> Client:
	return rc.client

func my_id() -> String:
	return str(rc.client.id) if rc.client != null and rc.client.id != null else rc.my_id

## Names by player id, from the room.
func names() -> Dictionary:
	var out := {}
	for p: Variant in rc.people:
		if p is Array and (p as Array).size() >= 2:
			out[str(p[0])] = str(p[1])
	return out

# --- the frame ------------------------------------------------------------------------------------

## One frame. `inp` as the bridge took it: dt, f, r, sprint, creep, yaw, pitch, hfov, vfov, raised,
## call, hold, pickUp, still, use (F held: on a prison bunk it lies you down; beside a downed crewmate it
## heals them). Down, the player crawls (f and r at CRAWL_PACE) and nothing else counts. Returns {} while there is
## no run (lobby, connecting, closed), {"waiting": true} until the run's welcome has come, else the
## snapshot (see the file header). With days the snapshot also has "day" (the host's day block),
## "hostNow" (the host clock as estimated here), "goingUp" (riding up to the prison) and "bed" (in bed,
## at a bunk, the hold prompt's fill 0..1, this player's bunk cell). With the down rule it has "downs"
## (the host's downs block: client/down_view.gd).
func step(now: float, inp: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	rc.poll(now)
	poll_ms = (Time.get_ticks_usec() - t0) / 1000.0
	var c := rc.client
	if c == null:
		_client = null
		last_ms = (Time.get_ticks_usec() - t0) / 1000.0
		return {}
	if c != _client:
		_new_run(c)
	if c.seed == null or c.latest == null:
		rc.frame(now, _idle_frame())
		last_ms = (Time.get_ticks_usec() - t0) / 1000.0
		return {"waiting": true}
	var latest: Dictionary = c.latest
	var phase := str(latest["phase"])
	# Solid furniture (FD7): the host says so in every world ("solid"); the body slides along the pieces.
	var furniture_code: Variant = latest.get("solid")
	var solid: bool = furniture_code != null
	var furniture_layout: bool = furniture_code == Protocol.SOLID_RESTORED
	_use_floor(str(c.seed), c.local_depth, furniture_layout, c.placed_deck(), c.garden_dense)
	warm_solids(solid, furniture_layout)
	var me_row: Variant = _row(latest, str(c.id))
	var status := str(me_row["status"]) if me_row != null else "ok"
	var dt := clampf(float(inp.get("dt", 0.0)), 0.0, 0.1)
	var still: bool = inp.get("still") == true
	var playing := c.playing and body != null and not still and phase != "ended" and status == "ok"
	# Down first, then out: a downed player crawls (the run follows their body at its crawl speed) and does
	# nothing else; F held goes to the host for everyone on their feet (held beside a downed crewmate, it
	# heals them).
	var downs_on: bool = latest.get("downs") != null
	var crawling := downs_on and c.playing and body != null and not still and phase != "ended" and status == "down"
	# The day loop: lying on your bunk you stay put (F gets you up: the host's call).
	var day: Variant = latest.get("day")
	var in_bed := day != null and int(latest["depth"]) == 0 and ((day as Dictionary)["inBed"] as Array).has(str(c.id))
	var in_yaw := float(inp.get("yaw", 0.0))
	var in_pitch := float(inp.get("pitch", 0.0))
	var want_raised: bool = playing and inp.get("raised") == true
	# The Playroom: this player's row in the seek block (null elsewhere), and whether the rules hold the
	# body (getting in or out of a hide, inside it, found, at the party table, down).
	var seek_row: Variant = seek_row_of(latest, str(c.id))
	var s_phase := str(seek_row["phase"]) if seek_row != null else "out"
	var s_status := str(seek_row["status"]) if seek_row != null else "ok"
	# WH1d: a Ward home's hide (the run flag ward_homes; client/ward/hides_view.gd): this player's [house, hide] from
	# the Ward block, [] when in none. In one, the body stays where it was, as in every floor's hides.
	var ward_hides := ward_model != null and seek_row == null and WardHides.on(latest)
	var ward_in: Array = WardHides.hidden_of(latest, str(c.id)) if ward_hides else []
	if ward_hides:
		s_phase = "inside" if not ward_in.is_empty() else "out"
	if _hide_wait > 0.0:
		_hide_wait -= clampf(float(inp.get("dt", 0.0)), 0.0, 0.1)
		if s_phase != _hide_wait_phase or (s_phase == "out" and c.hide_answered()):
			_hide_wait = 0.0
	var held_here := seek_row != null and (s_phase != "out" or s_status != "ok" or _hide_wait > 0.0) and not crawling
	if ward_hides and (not ward_in.is_empty() or _hide_wait > 0.0) and not crawling:
		held_here = true
	# Findables (FD10, client/search_view.gd): while the host has this player searching, the body is rooted.
	var searching := SearchView.searching_in(latest.get("find"), str(c.id))
	held_here = held_here or searching
	# DG0R3 (dangers base): held, stumbling or pinned by a danger (the world's "dangers" block; sim/dangers/effects.gd
	# block_holds), the body stays where the host holds it, from the snapshot that says so until the host's own until by
	# this screen's host clock, as the host drops the body of every input meanwhile; a pinned player does not crawl.
	var danger_held: bool = latest.get("dangers") != null and Run.DangerFx.block_holds(latest["dangers"], str(c.id), c.clock.host_time(rc._now))
	if danger_held:
		crawling = false
	# END DG0R3

	# 1. The player's own body (src/game/player.ts control), or the test's auto-walk.
	tank = c.correct_stamina(tank)
	var placed_yaw: Variant = null
	speed = 0.0
	var before := body
	if held_here:
		_auto = null
	if playing and _auto != null and not danger_held:
		var b0 := body
		if Follow.path_done(plan, _auto, body):
			_auto = null
			auto_status = "done"
		else:
			# With solid furniture the walk plans its way round the pieces (sim/follow.gd).
			body = Follow.step_path_walk(plan, _auto, b0, _auto_pace * dt, PLAYER_RADIUS, Run.solids_in(Session.walk_view(plan, phase, solid, furniture_layout, null, true)) if Session.engine_solid(latest) \
				else (Furniture.solids_of(plan, furniture_layout) if solid else null))
			var mx := body.x - b0.x
			var mz := body.z - b0.z
			if M.hypot2(mx, mz) > 1e-4:
				placed_yaw = M.atan2_js(-mx, -mz)
				_auto_stuck = 0.0
			else:
				_auto_stuck += dt
				if _auto_stuck > 3.0:
					_auto = null
					auto_status = "failed: stuck"
		gait = _auto_gait
		if Station.in_crawl(plan, body.level, body.x, body.z):
			gait = &"creep"   # RN3: a scripted walk through the crawl creeps there, as a player must
		speed = M.hypot2(body.x - b0.x, body.z - b0.z) / dt if dt > 0.0 else 0.0
	elif body != null:
		var free := ((playing and not in_bed and not held_here) or crawling) and not danger_held
		var fw := clampf(float(inp.get("f", 0.0)), -1.0, 1.0) if free else 0.0
		var rt := clampf(float(inp.get("r", 0.0)), -1.0, 1.0) if free else 0.0
		var moving := fw != 0.0 or rt != 0.0
		var cap := Instr.max_walk_speed(true, Stamina.WALK_SPEED) if want_raised else INF
		if c.clock.host_time(rc._now) < drink_until:
			cap = minf(cap, Stamina.WALK_SPEED)
		# RN3: under the gallery's cable trays a body creeps whatever is asked (sim/station.gd in_crawl).
		var tray := Station.in_crawl(plan, body.level, body.x, body.z)
		gait = Stamina.gait_for(tank, inp.get("sprint") == true and not crawling and not tray, inp.get("creep") == true or crawling or tray, moving, cap)
		if moving:
			var wl := M.hypot2(fw, rt)
			var nf := fw / maxf(1.0, wl)
			var nr := rt / maxf(1.0, wl)
			var sp := Stamina.speed_for(&"sprint", cap) if gait == &"sprint" else minf(cap, Stamina.speed_for(gait))
			if crawling:
				sp = CRAWL_PACE
			var sn := M.sin_js(in_yaw)
			var cs := M.cos_js(in_yaw)
			if walker.is_valid():
				# MOVE1 stage 2: the Ward's walk is told about creeping and the open edges (client/ward/floor.gd walk).
				var wo: Object = walker.get_object()
				if wo != null and "stumble_hold" in wo:
					# MOVE2: the screen's stumble holds as long as the host's move.stumble_time.
					wo.set("stumble_hold", Leap.stumble_time(c.tuning))
				body = walker.call(body, (-sn * nf + cs * nr) * sp * dt, (-cs * nf - sn * nr) * sp * dt, gait == &"creep" or crawling, Leap.on(leaps_flag(c), c.tuning))
				if wo != null and "fall_lip_new" in wo and wo.get("fall_lip_new") != null:
					# MOVE2: a fall this frame: its lip goes to the host just before the fall (net/client.gd).
					fall_lip = wo.get("fall_lip_new")
					wo.set("fall_lip_new", null)
			else:
				body = Session.move_local(plan, Session.walk_phase(plan, phase, latest.get("bellLeft"), body), body, (-sn * nf + cs * nr) * sp * dt, (-cs * nf - sn * nr) * sp * dt, PLAYER_RADIUS, solid, furniture_layout, latest.get("dangers"), Session.engine_solid(latest))
			# RN3: standing or sprinting, the crawl's mouth stops you (the host refuses the same step).
			var from: Move.Body = before
			if from != null and not Station.crawl_step_ok(plan, body.level, from.x, from.z, body.x, body.z, gait == &"creep"):
				body = from
				crawl_refused = CRAWL_REFUSED_HOLD
			speed = sp
	crawl_refused = maxf(0.0, crawl_refused - dt)
	if before != null and body != null and dt > 0.0:
		tank = Stamina.step_stamina(tank, gait, M.hypot2(body.x - before.x, body.z - before.z) / dt, dt)
	# The shop's speed juice (S2): the host holds this player's tank full while it lasts; so does this screen.
	if latest.get("shop") is Dictionary:
		for jr: Dictionary in (latest["shop"] as Dictionary)["timers"]:
			if str(jr["playerId"]) == str(c.id) and float(jr["juice"]) > c.clock.host_time(rc._now):
				tank = Stamina.Stamina.make(1.0, false, tank.tank)
	# MOVE1: the hop (sim/leap.gd), predicted by the host's own rule; the host has the hop's rows only with its flag on.
	var leaps_on := Leap.on(leaps_flag(c), c.tuning)
	var was_air := hop_t < Leap.time(c.tuning)
	hop_t += dt
	hop_landed = leaps_on and was_air and hop_t >= Leap.time(c.tuning)
	if not leaps_on or body == null:
		hop_t = INF
	elif inp.get("hop") == true and playing:
		var blocked := held_here or danger_held or in_bed or not ward_in.is_empty()
		if Leap.can_hop(tank, gait == &"creep" or inp.get("creep") == true, blocked, hop_t < Leap.time(c.tuning), c.tuning):
			tank = Leap.spend(tank, c.tuning)
			hop_t = 0.0
	hop_rise = Leap.eyes(hop_t, c.tuning) if leaps_on else 0.0
	# MOVE1 stage 2: a drop of more than a step under the feet this frame (a fall off an open edge) is seen falling.
	var was_falling := fall_t < fall_time
	fall_t += dt
	fall_landed = was_falling and fall_t >= fall_time
	if leaps_on and before != null and body != null and before.y - body.y > Leap.FALL_FROM and walker.is_valid():
		fall_drop = before.y - body.y
		fall_time = sqrt(2.0 * fall_drop / Leap.GRAVITY)
		fall_t = 0.0
	if fall_t < fall_time:
		var u := fall_t / fall_time
		hop_rise += fall_drop * (1.0 - u * u)
	# The eyes: standing, creeping or down (a spectator stands), eased; this frame's camera height.
	var want_eye := EyeHeight.target(status, String(gait)) if body != null else EyeHeight.STAND
	# The Playroom: found players stand rooted; at the party table they sit; in a hide the hide decides.
	var hide_cam := {}
	if seek_row != null and body != null:
		if s_status == "found":
			want_eye = EyeHeight.STAND
		elif s_status == "taken":
			want_eye = SEAT_EYE
		elif s_status == "ok" and s_phase == "inside":
			hide_cam = hide_camera(seek_row, latest, str(c.id), in_yaw, in_pitch, float(inp.get("f", 0.0)) > 0.0 or inp.get("peek") == true)
			if not hide_cam.is_empty():
				want_eye = EyeHeight.to_cm(float(hide_cam["y"]) - body.y)
				in_yaw = float(hide_cam["yaw"])
				in_pitch = float(hide_cam["pitch"])
	elif not ward_in.is_empty() and body != null and status == "ok":
		# WH1d: the camera at the hide's eye inside the furniture, looking out of its open side (nothing drawn over it).
		hide_cam = WardHides.camera(ward_model, int(ward_in[0]), int(ward_in[1]), in_yaw, in_pitch)
		if not hide_cam.is_empty() and not _ward_was_in:
			# Just got in: face straight out of the hide, as every floor turns you to a hide's gap.
			hide_cam["yaw"] = hide_cam["gapYaw"]
			hide_cam["pitch"] = 0.0
		if not hide_cam.is_empty():
			want_eye = EyeHeight.to_cm(float(hide_cam["y"]) - body.y)
			in_yaw = float(hide_cam["yaw"])
			in_pitch = float(hide_cam["pitch"])
	_ward_was_in = not hide_cam.is_empty() and hide_cam.get("ward", false) == true
	eye = _eye.update(BED_EYE if in_bed else want_eye, dt)
	# MOVE1: the hop lifts the eyes, to the centimetre the input carries (what counts as looking is what is drawn).
	# Never past what the wire carries for an eye (net/protocol.gd: 0 to 10 m), or the host takes nothing more from this player.
	# WR7: in a hide too, whose eyes may be under the feet of somebody who got in from a step or a stair.
	eye = Pose.q2(clampf(eye + hop_rise, 0.0, 9.0))
	# F held (the bunk; beside a downed crewmate, the heal): only sent when the run has days or downs.
	var use: bool = (day != null or downs_on) and (playing or danger_held) and inp.get("use") == true  # DG0R3: a pinned player's F (a kick) goes to the host
	var at_bunk := day != null and int(latest["depth"]) == 0 and body != null and Run.at_bunk(plan, body)
	if not use or in_bed:
		_bed_hold = 0.0
		_bed_release = use and in_bed
	if _bed_release and not use:
		_bed_release = false
	if use and at_bunk and not in_bed and not _bed_release:
		_bed_hold += dt
	elif not in_bed:
		_bed_hold = 0.0
	var depth_before := c.local_depth
	var day_before := c.day_index

	# 2. The client's frame: the real camera (drawn from this same eye), the intents.
	var cam_yaw: float = placed_yaw if placed_yaw != null else in_yaw
	var lf := Client.LocalFrame.new()
	lf.body = body if body != null else _watch_body()
	lf.eye = eye
	lf.yaw = cam_yaw
	lf.pitch = in_pitch
	lf.h_fov_deg = float(inp.get("hfov", 90.0))
	lf.v_fov_deg = float(inp.get("vfov", 70.0))
	lf.raised = want_raised
	if latest.get("flares") is Array:
		var host_now := c.clock.host_time(rc._now)
		for burst: Dictionary in latest["flares"]:
			if burst.blind == c.id and host_now < float(burst.blindUntil):
				lf.flare_blind = true
				break
	lf.hold_doors = playing and inp.get("hold") == true
	lf.gait = String(gait)
	lf.call = playing and inp.get("call") == true
	lf.pick_up = playing and inp.get("pickUp") == true
	lf.mark = playing and latest.get("annex") != null and inp.get("mark") == true
	if playing and latest.get("annex") != null:
		lf.peel = int(inp.get("peel", -1))
	lf.use = use
	var reel: Variant = (day as Dictionary).get("reel") if day is Dictionary else null
	if reel != null and inp.get("skipReelAt") == reel["started"] and not reel["skipped"]:
		lf.skip_reel_at = reel["started"]
	# ED1: the deal's answer, as client/main.gd keeps it (client/deal_view.gd), while there is something to answer.
	if inp.get("deal") is Array:
		lf.deal = inp["deal"]
	# VC1: how loud they are (client/mic.gd), on the floor or off it; the host reads it only with the run's voice on.
	lf.voice = clampi(int(inp.get("voice", 0)), 0, 15)
	lf.mic = inp.get("mic") == true
	lf.stamina = tank if body != null else null
	# MOVE1: in the air in this player's own hop (the host takes its rising edge as the hop).
	lf.hop = leaps_on and hop_t < Leap.time(c.tuning)
	lf.fall_lip = fall_lip
	fall_lip = null
	# The Playroom: F for a hide (into the one in reach, or out of the one you are in), quick and loud
	# with sprint held; W held inside is a peek. The body waits for the host's answer before it moves.
	# Off the Playroom (the Clinic and the Annex, sim/hiding.gd) the floor's hides are there before anyone
	# has hidden (the host sends the seek block from the first press on).
	var hides_here := not ward_hides and (seek_row != null or (not hides.is_empty() and status == "ok"))
	var near_hide := -1
	if hides_here and body != null and s_status == "ok" and s_phase == "out":
		near_hide = hide_in_reach(body)
	# WH1d: on the Ward, the home's hide F would get this player into (the rules' own pick), or [-1, -1].
	var ward_near := [-1, -1]
	if ward_hides and ward_in.is_empty() and body != null and status == "ok":
		ward_near = WardHides.near(ward_model, Vector3(body.x, body.y, body.z), latest)
	if c.playing and not still and phase != "ended" and s_status == "taken" and inp.get("hide") == true:
		lf.hide = true
	elif ward_hides and playing and inp.get("hide") == true and (not ward_in.is_empty() or int(ward_near[0]) >= 0):
		lf.hide = true
		lf.hide_fast = inp.get("hideFast") == true
		_hide_wait = HIDE_WAIT
		_hide_wait_phase = s_phase
	elif hides_here and playing and inp.get("hide") == true and s_status == "ok" and (s_phase == "inside" or near_hide >= 0):
		lf.hide = true
		lf.hide_fast = inp.get("hideFast") == true
		_hide_wait = HIDE_WAIT
		_hide_wait_phase = s_phase
	lf.peek = seek_row != null and s_status == "ok" and s_phase == "inside" and not hide_cam.is_empty() and bool(hide_cam["peek"])
	# Findables (FD10): F held to search (main.gd decides when F means a search), sprint with it. Never predicted.
	lf.search = playing and inp.get("search") == true
	lf.search_fast = lf.search and inp.get("searchFast") == true
	# The inventory (S1, client/inventory_view.gd): the slot asked for and one request; the host decides both.
	if c.playing and status == "ok":
		lf.inv_select = int(inp.get("invSel", -1))
		lf.inv_op = str(inp.get("invOp", ""))
		lf.inv_arg = inp.get("invArg")
	var f := rc.frame(now, lf)
	frame = f
	var placed: Variant = null
	if f.placed != null:
		body = f.placed
		placed = _body_plain(body)
		var moved_on := c.local_depth != depth_before or c.day_index != day_before
		_use_floor(str(c.seed), c.local_depth, c.latest.get("solid") == Protocol.SOLID_RESTORED, c.placed_deck(), c.garden_dense)
		if _face_on_place or (moved_on and Run.in_car(car, body)):
			# A new floor, a new day or home: in the car, face out of its doors. UX1: at the doorway itself (the spawn
			# spots stand a metre to the side, where straight out of the car is the wall beside the doors). `arrival`
			# lets main.gd keep a view the player turned during the ride.
			_face_on_place = false
			placed["yaw"] = door_yaw(car, body) if car != null and Run.in_car(car, body) else _want_dir(Landing.landing_facing(plan))
			placed["arrival"] = true
		elif moved_on and c.local_depth == 0:
			# Woken on your bunk (left behind, or a wipe): face the hall.
			placed["yaw"] = 0.0 if body.z > (Prison.HALL_ROW + 0.5) * Prison.CELL_SIZE else PI
		elif not moved_on and seek_row != null:
			# The Playroom: into a hide, face its gap; at the party table, face across it.
			var row: Variant = seek_row_of(c.latest, str(c.id))
			if row != null and str(row["status"]) == "taken" and int(row["seat"]) >= 0 and int(row["seat"]) < seats.size():
				placed["yaw"] = Seek.yaw_toward(float(Floor.dir_dx(seats[int(row["seat"])].facing)), float(Floor.dir_dy(seats[int(row["seat"])].facing)))
			elif row != null and str(row["phase"]) in ["entering", "inside"] and int(row["hide"]) >= 0 and int(row["hide"]) < hides.size():
				placed["yaw"] = gap_yaw(hides[int(row["hide"])])
		if _auto != null:
			auto_status = "interrupted"
		_auto = null
	# What this screen showed (the fairness rule, counted for the tests): two frames running with every eye
	# mark lit (with one watcher needed, every frame it is seen). The one movement a watched resident makes
	# (B6: bent over a downed player, "anyone looking sees it bend down too") is its bend's own clock, in
	# place: that is not a move (as tests/net_e2e_client.gd counts it). Nor is the push against a stare (RB1).
	var all_lit := f.seeing and f.eyes_all
	if all_lit and _prev_seeing and f.orderly != null and _prev_pose != null:
		watched_pairs += 1
		if not Pose.same_pose(f.orderly, _prev_pose) and not _bending_in_place(_prev_pose, f.orderly) and not f.shoved:
			watched_moves += 1
	_prev_seeing = all_lit
	_prev_pose = f.orderly

	# 3. What to draw and play.
	var snap := _snapshot(c, f, latest, me_row, phase, want_raised)
	snap["placed"] = placed
	snap["autoYaw"] = placed_yaw
	# The day loop, as the host has it (null in a run without days). Host-timed things (the bedtime count,
	# lights out, the morning) are shown against the host clock as this client estimates it.
	snap["day"] = day
	snap["hostNow"] = c.clock.host_time(rc._now)
	if latest.has("orientationStandees"):
		snap["orientationStandees"] = latest["orientationStandees"]
	snap["annexPad"] = c.mark_pad()
	if snap["annexPad"] != null:
		snap["annexMarks"] = c.marks()
		snap["annexNotes"] = c.notes()
	snap["goingUp"] = day != null and phase == "riding" and (day as Dictionary)["result"] != null
	var ids: Array[String] = []
	for p: Dictionary in latest["players"]:
		ids.append(str(p["id"]))
	var bunk := Day.bunk_of(ids, str(c.id))
	snap["bed"] = {"inBed": in_bed, "atBunk": at_bunk, "hold": clampf(_bed_hold / Run.BED_HOLD, 0.0, 1.0), "bunk": [bunk.x, bunk.y]}
	# The Playroom (null / {} / -1 elsewhere): the host's seek block, this player's row in it, the newest
	# count event (client.gd count_event: host times), the hide in reach, the camera in a hide.
	snap["seek"] = latest.get("seek")
	snap["mySeek"] = seek_row
	snap["countEvent"] = c.count_event() if seek_row != null else {}
	snap["nearHide"] = near_hide
	snap["nearHideKind"] = String(hides[near_hide].kind) if near_hide >= 0 and near_hide < hides.size() else ""
	snap["hideCam"] = hide_cam
	# WH1d: on the Ward with homes, the hide in reach (house * 64 + hide, as the block numbers them) and whether this
	# player is in one, for the prompt (client/hide_view.gd) and the F key (client/main.gd); absent elsewhere.
	if ward_hides:
		snap["nearHide"] = int(ward_near[0]) * 64 + int(ward_near[1]) if int(ward_near[0]) >= 0 else -1
		snap["nearHideKind"] = String(WardHides.kind_of(ward_model, int(ward_near[0]), int(ward_near[1]))) if int(ward_near[0]) >= 0 else ""
		snap["wardHide"] = {"in": not ward_in.is_empty(), "kind": str(hide_cam.get("kind", "")) if not ward_in.is_empty() else ""}
	# Down first, then out (null in a run without it): the host's downs block, as client.gd downs() and
	# spots() read it; its times are host times, counted against "hostNow" (client/down_view.gd).
	snap["downs"] = latest.get("downs")
	# LS1 (null in a run without it): the spotlight, the wipe's scene and the prison's standee (net/host.gd, Protocol).
	snap["stand"] = latest.get("stand")
	snap["wipe"] = latest.get("wipe")
	snap["standee"] = latest.get("standee")
	# Findables (FD10, null in a run without them): the host's find block (client.gd findables()).
	snap["find"] = latest.get("find")
	# The inventory (S1, null in a run without it): the host's inv block (client.gd inventory()).
	snap["inv"] = latest.get("inv")
	# The shop and the cabinet (S2, null in a run without them): the host's shop block (client.gd shop()).
	snap["shop"] = latest.get("shop")
	snap["skills"] = latest.get("skills")
	snap["wind"] = latest.get("wind")
	snap["shoes"] = latest.get("shoes")
	snap["flares"] = latest.get("flares")
	snap["lamps"] = latest.get("lamps")
	if latest.has("longBurn"):
		snap["longBurn"] = latest["longBurn"]
	if latest.has("porter"):
		snap["porter"] = latest["porter"]
	if latest.has("medic"):
		snap["medic"] = latest["medic"]
	if latest.has("steady"):
		snap["steady"] = latest["steady"]
	if latest.has("listener"):
		snap["listener"] = latest["listener"]
	if plan_dict.has("_new"):
		plan_dict.erase("_new")
		snap["plan"] = plan_dict
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return snap

## Adopt the already joined Ward client. Let its pending prison placement through,
## while leaving event audio already played by the review behind.
func continue_joined_run() -> void:
	var c := rc.client
	if c == null:
		return
	_new_run(c)
	_ev_index = c.events.size()
	_em_index = c.emotes.size()

func _new_run(c: Client) -> void:
	_client = c
	_ev_index = 0
	_em_index = 0
	body = null
	tank = Stamina.fresh_stamina()
	gait = &"walk"
	speed = 0.0
	_eye.reset()
	eye = _eye.eye
	_face_on_place = true
	_call_floors = 0
	_false_stop = false
	_auto = null
	auto_status = "idle"
	plan_depth = -1
	watched_pairs = 0
	watched_moves = 0
	_prev_seeing = false
	_prev_pose = null
	_bed_hold = 0.0
	_bed_release = false
	_hide_wait = 0.0
	_hide_wait_phase = ""
	_ward_was_in = false
	_auto_gait = &"walk"

func _use_floor(seed: String, depth: int, furniture_layout: bool, floor_deck: Array[StringName], garden_dense: bool) -> void:
	var p := Session.plan_for(seed, depth, floor_deck, garden_dense)
	if p == plan and depth == plan_depth and plan_dict.get("furnitureLayout", false) == furniture_layout:
		return
	plan = p
	car = Session.car_for(p)
	plan_depth = depth
	var made: bool = not next_floor.is_empty() and next_floor["plan"] == p and next_floor["depth"] == depth and next_floor["layout"] == furniture_layout
	plan_dict = next_floor["dict"] if made else PlanDump.dump(p, car, furniture_layout)
	if made:   # (else it is still to come: on leaving practice another floor is looked at first)
		next_floor = {}
	plan_dict["_new"] = true
	_orderly_tpl = Places.create_resident(p) if p.place == Orientation.PLACE else Entity.create_orderly(p)
	hides = []
	seats = []
	if p.place == Places.PLAYROOM:
		seats = Playroom.seats(p)
	# The floor's hides (sim/hides.gd): the Playroom's own list, the Clinic's and the Annex's; none at home.
	hides = Hides.hides_for(p, p.seed)

## SM2: the floor's solid furniture for this screen's own walk (Furniture.solids_of: a pure function of the plan and
## the layout, kept per plan) was worked out on the first step that needed it, the first step out of the car: on the
## Annex about 140 ms, one frozen frame. It is worked out here on the first frame of a new floor instead (behind the
## shut doors, beside the floor's build), with the arguments the walk passes (Run.solids_in), so the walk finds it
## kept. The same pieces either way: nothing about where the body goes changes.
var _solids_warm: Floor.FloorPlan = null
var _solids_warm_layout := false
func warm_solids(solid: bool, furniture_layout: bool) -> void:
	if not solid or plan == null or (plan == _solids_warm and furniture_layout == _solids_warm_layout):
		return
	_solids_warm = plan
	_solids_warm_layout = furniture_layout
	Furniture.solids_of(plan, furniture_layout)

## AV7V: what is solid on this floor now, as this screen's own walk has it (null for nothing).
func floor_solids() -> Move.Solids:
	if _client == null or not _client.latest is Dictionary or plan == null or (_client.latest as Dictionary).get("solid") == null:
		return null
	var latest: Dictionary = _client.latest
	var layout: bool = latest["solid"] == Protocol.SOLID_RESTORED
	if Session.engine_solid(latest):
		return Run.solids_in(Session.walk_view(plan, str(latest["phase"]), true, layout, null, true))
	return Furniture.solids_of(plan, layout)

## SPD3: what _use_floor works out for a floor, made while the crew still rides to it (client/main.gd _ahead_on_ride): its
## plan, kept by Session as every plan is, and what is kept with the plan, and its dump. Taken by _use_floor if it is that
## very floor; else it is made there as always. {plan, depth, layout, dict, hides} or empty.
var next_floor := {}
func make_next(seed: String, depth: int, solid: bool, furniture_layout: bool, floor_deck: Array[StringName], garden_dense: bool) -> void:
	next_floor = {}
	var on_deck := floor_deck if not floor_deck.is_empty() else Session.deck
	var garden: Floor.FloorPlan = null
	if Places.place_at(seed, depth, on_deck) == Places.ARBORETUM:
		for attempt: int in Arboretum.TRIES:   # one try after another, as Arboretum.generate_arboretum
			garden = Arboretum.one_try(seed, depth, attempt, garden_dense)
			if garden != null:
				break
			if Pace.due(): await Pace.next()
	var p := Session.plan_for(seed, depth, floor_deck, garden_dense, garden)
	if Pace.due(): await Pace.next()
	var edges: Array = []
	for level in 2:
		edges.append(PlanDump.edges_of(p, level))
		if Pace.due(): await Pace.next()
	var dict := PlanDump.dump(p, Session.car_for(p), furniture_layout, edges)
	if Pace.due(): await Pace.next()
	var its_hides := Hides.hides_for(p, p.seed)
	if Pace.due(): await Pace.next()
	if solid:
		Furniture.solids_of(p, furniture_layout)
	next_floor = {"plan": p, "depth": depth, "layout": furniture_layout, "dict": dict, "hides": its_hides}

func _idle_frame() -> Client.LocalFrame:
	var lf := Client.LocalFrame.new()
	lf.body = Move.Body.make(0.0, 0.0, 0, 0.0)
	return lf

## Where a spectator's camera stands: inside the car.
func _watch_body() -> Move.Body:
	return Run.car_body(car, WATCH_U, 0.0)

## The camera's body: the player's own, or the spectator's spot.
func view_body() -> Move.Body:
	if body != null:
		return body
	return _watch_body() if car != null else Move.Body.make(0.0, 0.0, 0, 0.0)

static func _row(latest: Dictionary, id: String) -> Variant:
	for p: Dictionary in latest["players"]:
		if p["id"] == id:
			return p
	return null

static func _want_dir(d: StringName) -> float:
	# yawForDir in src/game/player.ts
	match d:
		&"w":
			return PI / 2.0
		&"s":
			return PI
		&"e":
			return -PI / 2.0
	return 0.0

## UX1: the yaw that looks from `b` in the car out through the middle of its doorway, at a spot DOOR_LOOK_OUT metres
## past the doors on the landing (main.gd's yaw: forward is (-sin, -cos)).
const DOOR_LOOK_OUT := 1.5
static func door_yaw(c: Run.CarGeometry, b: Move.Body) -> float:
	var tx := c.door_x - c.in_x * DOOR_LOOK_OUT
	var tz := c.door_z - c.in_z * DOOR_LOOK_OUT
	return atan2(-(tx - b.x), -(tz - b.z))

static func _body_plain(b: Move.Body) -> Dictionary:
	return {"x": b.x, "z": b.z, "y": b.y, "level": b.level}

## Loudness of the instrument's ticking from what the snapshot carries (instrument.gd _set_ticking).
static func _loudness(open: float, tick_hz: float) -> float:
	if open > 0.0:
		var k := clampf((tick_hz - Instr.TICK_MIN_HZ) / (Instr.TICK_MAX_HZ - Instr.TICK_MIN_HZ), 0.0, 1.0)
		return Instr.LOUDNESS_MIN + (Instr.LOUDNESS_MAX - Instr.LOUDNESS_MIN) * k
	return Instr.LOUDNESS_REST if tick_hz > 0.0 else 0.0

func _snapshot(c: Client, f: Client.Frame, latest: Dictionary, me_row: Variant, phase: String, want_raised: bool) -> Dictionary:
	var vb := view_body()
	var mid := str(c.id)
	# Events, each once.
	var events: Array = []
	while _ev_index < c.events.size():
		var e: Dictionary = c.events[_ev_index]
		_ev_index += 1
		events.append(e)
		match str(e.get("type", "")):
			"secondWind":
				if str(e.playerId) == mid and int(e.depth) == c.local_depth and int(e.day) == c.day_index:
					tank = Stamina.Stamina.make(1.0, false, tank.tank)
			"itemUsed":
				if str(e.playerId) == mid and str(e.get("item", "")) == "juice":
					drink_until = float(e.get("until", -INF))
			"drank":
				# The carton drunk to the end fills the tank (net/host.gd does the same).
				if str(e.playerId) == mid:
					drink_until = -INF
					tank = Stamina.Stamina.make(1.0, false, tank.tank)
			"called":
				_call_floors = int(e.get("floorsAway", 0))
				_false_stop = false
			"falseStop":
				_false_stop = true
			"indicator", "carArrived":
				_false_stop = false
	var emotes: Array = []
	while _em_index < c.emotes.size():
		emotes.append(c.emotes[_em_index])
		_em_index += 1
	var b: Variant = latest["blink"]
	var blink_v: Variant = null
	var warn := false
	var blackout := false
	if b != null:
		var bd: Dictionary = b
		blink_v = {"at": bd["at"], "len": bd["len"], "warn": bd["warn"], "blackout": bd["blackout"], "announced": bd["announced"],
			"on": bd["endsAt"] != null, "endsAt": bd["endsAt"]}
		warn = bool(bd["announced"]) and bd["endsAt"] == null
		blackout = bd["endsAt"] != null and bool(bd["blackout"])
	var call_v: Variant = null
	if latest["floorsAway"] != null:
		call_v = {"floorsAway": latest["floorsAway"], "floors": maxi(_call_floors, int(latest["floorsAway"])), "falseStop": _false_stop}
	# The Orderly: exactly the frame's pose (held while seen), never drawn on a dark frame.
	var lo: Dictionary = latest["orderly"]
	var pose: Variant = f.orderly
	if pose != null and f.catch_active:
		pose = pose.duplicate()
		pose["catch_active"] = true
	var moving := float(lo["speed"]) > 0.0
	var squeak := {"gain": 0.0, "muffled": false}
	var ox := float(lo["x"])
	var oz := float(lo["z"])
	var olevel := int(lo["level"])
	if pose != null:
		var pd: Dictionary = pose
		ox = float(pd["x"])
		oz = float(pd["z"])
		olevel = int(pd["level"])
		# Its sound goes on under a lone watcher of two (not held on this screen); held, it cuts dead.
		if not f.held and moving and _orderly_tpl != null:
			var drawn := _orderly_tpl.copy()
			drawn.body = Pose.pose_body(pd)
			drawn.moving = true
			var a := AirSound.audibility(plan, drawn, vb, eye)
			squeak = {"gain": a.gain, "muffled": a.muffled, "ahead": a.muffled and _sight_ahead.look(plan, drawn, vb, eye)}
	var distance := M.hypot2(vb.x - ox, vb.z - oz)
	# The instrument and the tapes.
	var mem: Variant = c.me()
	var inst_v: Variant = null
	var tape_count := 0
	var tape_value := 0.0
	if mem != null:
		var md: Dictionary = mem
		var open := float(md["open"])
		var tick_hz := float(md["tickHz"])
		var feet: Variant = null
		if pose != null:
			var pd: Dictionary = pose
			feet = M.hypot3(vb.x - float(pd["x"]), vb.y - float(pd["y"]), vb.z - float(pd["z"]))
		inst_v = {"raised": want_raised, "hostRaised": md["raised"], "needle": md["needle"], "value": open, "rate": md["rate"], "tickHz": tick_hz,
			"loudness": _loudness(open, tick_hz), "distance": feet}
		var all: Array = [md["tape"]]
		all.append_array(md["carrying"])
		for t: Dictionary in all:
			if int(t["readings"]) > 0:
				tape_count += 1
			tape_value += float(t["total"])
	var floor_tapes: Array = []
	for ft: Dictionary in latest["floor"]:
		floor_tapes.append({"id": ft["id"], "at": _body_plain(ft["at"])})
	var bank := 0
	var down := 0
	for p: Dictionary in latest["players"]:
		if p["side"] == "bank":
			bank += 1
		elif p["side"] == "down":
			down += 1
	var in_car_now := Run.in_car(car, vb)
	var local_uv := Run.car_local(car, vb.x, vb.z)
	var standing: Variant = Run.car_side(car, vb)
	var others := _others(f, latest)
	return {
		"t": latest["ht"],
		"seed": str(c.seed),
		"depth": int(latest["depth"]),
		"localDepth": c.local_depth,
		"multiplier": Run.pay_multiplier_at(int(latest["depth"]), latest.get("economy") != null, c.tuning, int(latest.get("economy", 0)) == 2),
		"phase": phase,
		"timer": latest["timer"],
		"bellLeft": latest["bellLeft"],
		"holdLeft": latest["holdLeft"],
		"held": latest["held"],
		"call": call_v,
		"blink": blink_v,
		"dark": f.dark,
		"blackout": blackout,
		"warn": warn,
		"doorsOpen": Session.doors_open_in(phase),
		"playing": c.playing,
		"me": {
			"id": mid,
			"x": vb.x, "y": vb.y, "z": vb.z, "level": vb.level, "eye": eye,
			"status": str(me_row["status"]) if me_row != null else "ok",
			"aboard": in_car_now,
			"side": me_row["side"] if me_row != null else null,
			"standing": String(standing) if standing != null else null,
			"gait": String(gait),
			"crawlRefused": crawl_refused > 0.0,
			"speed": speed,
			"stamina": tank.level,
			"winded": tank.winded,
			"exertion": Stamina.exertion(tank),
			"canCall": _can_call(phase, vb, in_car_now) and not _ward_was_in,   # WR7: in a Ward hide F is the way out, always
			"nearHold": phase == "boarding" and in_car_now and M.hypot2(local_uv[0] - 0.3, local_uv[1] - HOLD_BUTTON_V) <= 0.75,
			"cell": Floor.pos_plain(Move.cell_of(plan, vb)),
		},
		"orderly": {
			"pose": (pose as Dictionary).duplicate() if pose != null else null,
			"visible": f.visible,
			"seeing": f.seeing,
			"held": f.held,
			"taken": f.taken,
			"mode": lo["mode"],
			"frozen": lo["frozen"],
			"moving": moving,
			"speed": lo["speed"],
			"x": ox,
			"z": oz,
			"level": olevel,
			"squeak": squeak,
			"distance": distance,
			# Two-watcher Stillness: the eye marks, and where the one watcher it walks at stands (the watched walk).
			"eyes": {"on": f.eyes_on, "need": f.eyes_need, "lit": f.eyes_lit, "all": f.eyes_all},
			"watchedAt": _watcher_at(f, vb),
		},
		"inst": inst_v,
		"tapes": {"count": tape_count, "value": tape_value},
		"floorTapes": floor_tapes,
		"votes": {"bank": bank, "down": down},
		"summary": latest["summary"],
		"events": events,
		"emotes": emotes,
		"others": others,
		"auto": auto_status,
	}

## MOVE1: how far crewmate `id` is drawn above their feet now (0 on the ground). `air`: the host has them in a hop.
func _air_rise(id: String, air: bool) -> float:
	var tuning: Settings.Values = _client.tuning if _client != null else null
	var now := Time.get_ticks_msec()
	if not _air_from.has(id):
		if not air:
			return 0.0
		_air_from[id] = now
	var since := float(now - int(_air_from[id])) / 1000.0
	if since >= Leap.time(tuning):
		# Landed on this screen; a new hop starts from the next "air" after the host's landing.
		if not air:
			_air_from.erase(id)
		return 0.0
	return Leap.rise(since, tuning)

## Two-watcher Stillness: the eye point of the one watcher it walks at ([x, y, z]), or null.
func _watcher_at(f: Client.Frame, vb: Move.Body) -> Variant:
	if f.watched_by == "":
		return null
	if f.watched_by == str(_client.id):
		return [vb.x, vb.y + eye, vb.z]
	for p: Dictionary in f.players:
		if str(p["id"]) == f.watched_by:
			var b: Move.Body = p["body"]
			return [b.x, b.y + 1.6, b.z]
	return null

## Everyone else, interpolated by the client: what to draw for each.
func _others(f: Client.Frame, latest: Dictionary) -> Array:
	var order := {}
	var i := 0
	for p: Dictionary in latest["players"]:
		order[p["id"]] = i
		i += 1
	var raised := {}
	for m: Dictionary in latest["crew"]:
		raised[m["id"]] = m["raised"]
	var helping := {}
	var downs: Variant = latest.get("downs")
	if downs != null:
		for down: Dictionary in downs["down"]:
			if str(down["healer"]) != "" and down["healFrom"] != null:
				helping[down["healer"]] = down["id"]
	var nm := names()
	var faces: Dictionary = rc.client.faces if rc.client != null else {}
	var out: Array = []
	for p: Dictionary in f.players:
		var id := str(p["id"])
		var b: Move.Body = p["body"]
		var o := {"id": id, "name": nm.get(id, id), "index": int(order.get(id, 0)), "x": b.x, "y": b.y, "z": b.z, "level": b.level,
			"yaw": p["yaw"], "pitch": p["pitch"], "gait": p["gait"], "status": p["status"], "active": p["active"],
			"raised": bool(raised.get(id, false)), "face": str(faces.get(id, ""))}
		# MOVE1: a crewmate in the air in a hop the host took is drawn rising and falling on the hop's own arc, from the
		# first snapshot that says so (sim/leap.gd rise), so the figure moves smoothly whatever the snapshot rate.
		var air_rise := _air_rise(id, p.get("air", false) == true)
		if air_rise > 0.0:
			o["y"] = b.y + air_rise
			o["air"] = air_rise
		_seek_figure(o, latest)
		# WH1d: a crewmate in a Ward home's hide is drawn in it.
		if ward_model != null:
			WardHides.place_figure(ward_model, latest, o)
		if helping.has(id) and str(o["status"]) == "ok" and not o.has("crewPose"):
			o["crewPose"] = "help"
			o["helpTarget"] = helping[id]
		out.append(o)
	return out

## The Playroom: how another player is drawn from their seek row. In a hide: crouched, facing out of
## the gap, sunk to the hide's eye, beside the others in it. At the party table: sitting, facing across
## it, in a paper hat. Found: standing where they were found. Down: downed (the run's "caught"). The
## row's facts ride along for the views and the tests (hide, seekPhase, seekStatus, seat, hat).
func _seek_figure(o: Dictionary, latest: Dictionary) -> void:
	var row: Variant = seek_row_of(latest, str(o["id"]))
	if row == null:
		return
	var st := str(row["status"])
	var ph := str(row["phase"])
	o["hide"] = int(row["hide"])
	o["seekPhase"] = ph
	o["seekStatus"] = st
	o["seat"] = int(row["seat"])
	o["hat"] = st == "taken"
	if st == "found" or st == "taken":
		o["status"] = "ok"
	if st == "taken":
		o["gait"] = "creep"
		var si := int(row["seat"])
		if si >= 0 and si < seats.size():
			var sf := seats[si].facing
			o["yaw"] = Seek.yaw_toward(float(Floor.dir_dx(sf)), float(Floor.dir_dy(sf)))
			o["crewPose"] = "sit"
			o["y"] = float(o["y"]) + SEAT_EYE - CREW_SEAT_MASK
	elif st == "ok" and ph == "inside" and int(row["hide"]) >= 0 and int(row["hide"]) < hides.size():
		var h := hides[int(row["hide"])]
		var off := slot_offset(h, latest, str(o["id"]))
		o["x"] = float(o["x"]) + off.x
		o["z"] = float(o["z"]) + off.y
		o["gait"] = "creep"
		o["yaw"] = gap_yaw(h)
		if h.kind == &"bed":
			o["crewPose"] = "prone"
		else:
			var mask := PIT_HEAD if h.kind == &"pit" else h.eye / 100.0
			o["y"] = float(o["y"]) + mask - CREW_CROUCH_MASK
	elif st == "ok" and ph != "out":
		o["gait"] = "creep"

## Every crewmate's face in the run's player order, this player's own included (FaceCodec text, ""
## for one who sent none): what the lift's monitor shows.
func crew_faces() -> Array[String]:
	var out: Array[String] = []
	var c := rc.client
	if c == null or c.latest == null:
		return out
	for p: Dictionary in c.latest["players"]:
		var id := str(p["id"])
		out.append(c.face if id == str(c.id) else str(c.faces.get(id, "")))
	return out

## The face one player drew (FaceCodec text, "" for none or unknown): this player's own, or the one the host passed on.
func face_of(id: String) -> String:
	var c := rc.client
	if c == null:
		return ""
	return c.face if id == str(c.id) else str(c.faces.get(id, ""))

# --- the Playroom ---------------------------------------------------------------------------------

## A player's row in the snapshot's seek block, or null (another floor, or not in it).
## Two drawn poses of the resident that differ only in the bend's clock (B6: bending over a downed player).
static func _bending_in_place(a: Dictionary, b: Dictionary) -> bool:
	return a["anim"] == "bend" and b["anim"] == "bend" and a["x"] == b["x"] and a["y"] == b["y"] 		and a["z"] == b["z"] and a["level"] == b["level"] and a["yaw"] == b["yaw"]

static func seek_row_of(latest: Variant, id: String) -> Variant:
	if not latest is Dictionary:
		return null
	var k: Variant = (latest as Dictionary).get("seek")
	if not k is Dictionary or not (k as Dictionary).has("players"):
		return null
	for p: Dictionary in k["players"]:
		if str(p["id"]) == id:
			return p
	return null

## The hide whose front is in reach of `b` (the rules' Seek.HIDE_REACH, a little inside it), or -1.
func hide_in_reach(b: Move.Body) -> int:
	var best := -1
	var best_d := Seek.HIDE_REACH - 0.05
	for h in hides:
		if h.level != b.level:
			continue
		var d := M.hypot2(h.front.x / 100.0 - b.x, h.front.y / 100.0 - b.z)
		if d <= best_d:
			best = h.id
			best_d = d
	return best

## MP1d: the spot before the hide each player sits in, by the host's newest word: id -> Vector3.
func hide_fronts() -> Dictionary:
	var out := {}
	for row: Dictionary in _seek_rows():
		if str(row["phase"]) == "inside" and int(row["hide"]) >= 0 and int(row["hide"]) < hides.size():
			var b := Seek.hide_front_body(plan, hides[int(row["hide"])])
			out[str(row["id"])] = Vector3(b.x, b.y, b.z)
	return out

## Whether hide `id` (-1: none) has room for one more, by the host's own count.
func hide_has_room(id: int) -> bool:
	if id < 0 or id >= hides.size():
		return false
	return _seek_rows().filter(func(row: Dictionary) -> bool: return int(row["hide"]) == id and str(row["phase"]) != "out").size() < hides[id].capacity

func _seek_rows() -> Array:
	var c: Client = client()
	var block: Variant = c.latest.get("seek") if c != null and c.latest is Dictionary else null
	return (block as Dictionary).get("players", []) if block is Dictionary else []

## The way a hide's gap faces, as a yaw (out of the hide into the room).
static func gap_yaw(h: Playroom.Hide) -> float:
	return Seek.yaw_toward(float(Floor.dir_dx(h.gap)), float(Floor.dir_dy(h.gap)))

## Where in a hide player `id` sits, side by side with the others in it (ordered by id, so every screen
## agrees): an offset from the inside spot across the gap. One-person hides: none.
static func slot_offset(h: Playroom.Hide, latest: Variant, id: String) -> Vector2:
	if h.capacity <= 1 or not latest is Dictionary or (latest as Dictionary).get("seek") == null:
		return Vector2.ZERO
	var ids: Array[String] = []
	for p: Dictionary in (latest as Dictionary)["seek"]["players"]:
		if int(p["hide"]) == h.id and str(p["phase"]) != "out":
			ids.append(str(p["id"]))
	ids.sort()
	var i := maxi(0, ids.find(id))
	var gx := float(Floor.dir_dx(h.gap))
	var gz := float(Floor.dir_dy(h.gap))
	if h.kind == &"pit":
		# Round the middle of the pit, the first towards the gap.
		var a := TAU * i / float(h.capacity)
		var fwd := Vector2(gx, gz) * cos(a) + Vector2(-gz, gx) * sin(a)
		return fwd * SLOT_GAP
	return Vector2(-gz, gx) * SLOT_GAP * (float(i) - (h.capacity - 1) * 0.5)

## The camera in a hide (playarea.md 4): sat back by default, low and back from the gap, looking out
## through the dark; peeking (W), at the hide's eye at the inside spot, turned only within the gap.
## Returns {x, y, z, yaw, pitch, peek, hide, kind, gapYaw, gapHalf} (yaw and pitch clamped).
func hide_camera(row: Dictionary, latest: Dictionary, id: String, want_yaw: float, want_pitch: float, peek: bool) -> Dictionary:
	var hid := int(row["hide"])
	if hid < 0 or hid >= hides.size() or plan == null:
		return {}
	var h := hides[hid]
	var ins := Seek.hide_inside_body(plan, h)
	var off := slot_offset(h, latest, id)
	var gy := gap_yaw(h)
	var half := deg_to_rad(float(h.gap_half))
	var yaw := want_yaw
	if half < PI - 1e-3:
		var rel := wrapf(want_yaw - gy, -PI, PI)
		yaw = gy + clampf(rel, -half, half)
	var pitch := clampf(want_pitch, -PEEK_PITCH, PEEK_PITCH)
	var gx := float(Floor.dir_dx(h.gap))
	var gz := float(Floor.dir_dy(h.gap))
	var eye := eye_local(h.kind, h.eye, peek)
	var x := ins.x + off.x + gx * eye.z
	var z := ins.z + off.y + gz * eye.z
	var y := ins.y + eye.y
	return {"x": x, "y": y, "z": z, "yaw": yaw, "pitch": pitch, "peek": peek, "hide": hid, "kind": String(h.kind), "gapYaw": gy, "gapHalf": half}

## How far back from the inside spot (away from the gap) the camera sits back, by kind: always inside the
## hide's own walls, which are all that frames the view (MH1b: nothing is drawn over the picture). In the
## pit not at all; a cabinet, a chest, a shed or a bench only as far as its back allows; a desk to its panel.
static func sat_back(kind: StringName) -> float:
	match kind:
		&"pit", &"log":
			return 0.0
		&"chest":
			return 0.1
		&"cabinet", &"shed", &"bench", &"under":
			return 0.12
		&"desk", &"den":
			return 0.2
	return SAT_BACK

## The camera in a hide's own frame, from its inside spot: y up, z towards the gap (negative: back from it).
## Peeking, at the hide's eye; sat back, lower (in the pit, down at the balls' tops) and sat_back(kind) back.
static func eye_local(kind: StringName, eye_cm: int, peek: bool) -> Vector3:
	var eye_h := PIT_PEEK_EYE if kind == &"pit" else eye_cm / 100.0
	if peek:
		return Vector3(0, eye_h, 0)
	return Vector3(0, PIT_SAT_EYE if kind == &"pit" else maxf(0.25, eye_h - SAT_DROP), -sat_back(kind))

## Where the camera is drawn from, for a snapshot's `me`: the feet raised by this frame's eye height.
## main.gd places the camera here; it is the eye point of the client's frame (what the rules are sent).
static func camera_point(me: Dictionary) -> Vector3:
	return Vector3(float(me["x"]), float(me["y"]) + float(me["eye"]), float(me["z"]))

## Whether a point can be seen from the camera through the floor's walls (the rules' own line of
## sight), and not hidden by the car's shut doors.
func can_see_point(from_body: Move.Body, to: Vector3, to_level: int, doors_open: bool) -> bool:
	if plan == null:
		return false
	var from := Sight.eye_point(from_body, eye)
	if not Sight.has_line_of_sight(plan, from, Sight.Point3.make(to.x, to.y, to.z, to_level)):
		return false
	if not doors_open:
		var tb := Move.Body.make(to.x, to.z, to_level, to.y)
		if Run.in_car(car, from_body) != Run.in_car(car, tb):
			return false
	return true

# --- test hooks -----------------------------------------------------------------------------------

## Alone only: put the player on a cell (the host trusts the local player's body).
func teleport(level: int, x: int, y: int) -> Dictionary:
	if not local or plan == null or body == null:
		return {"ok": false, "error": "teleport is for playing alone"}
	body = Move.body_at_cell(plan, Floor.Pos.make(level, x, y))
	_auto = null
	auto_status = "idle"
	rc.client.forget_orderly()
	return {"ok": true, "placed": _body_plain(body)}

## Alone only: put the player down (the host's "caught" status, which stands for being down until the
## downed-and-healed rules come) or back on their feet, with no catch played. For the camera checks.
func set_down(on: bool) -> Dictionary:
	if not local or (rc as LocalRoom).host == null:
		return {"ok": false, "error": "down is for playing alone"}
	for p in (rc as LocalRoom).host.state.players:
		if p.id == my_id():
			p.status = &"caught" if on else &"ok"
			return {"ok": true}
	return {"ok": false, "error": "not in the run"}

## Moves the player by (dx, dz) metres with the rules' own collision.
func nudge(dx: float, dz: float) -> Dictionary:
	if plan == null or body == null or rc.client == null or rc.client.latest == null:
		return {"ok": false}
	if not local and M.hypot2(dx, dz) > 0.7:
		return {"ok": false, "error": "too far for the server"}
	var furniture_code: Variant = (rc.client.latest as Dictionary).get("solid")
	body = Session.move_local(plan, rc.client.latest["phase"], body, dx, dz, PLAYER_RADIUS, furniture_code != null, furniture_code == Protocol.SOLID_RESTORED, (rc.client.latest as Dictionary).get("dangers"), Session.engine_solid(rc.client.latest))
	return {"ok": true, "body": _body_plain(body)}

## Walks along the rules' own path to a cell. With friends no faster than walking (the server checks),
## or creeping (`gait` creep: silent on the Playroom's squeaker tiles), or sprinting (`gait` sprint, for
## as long as the tank lasts).
func walk_to(level: int, x: int, y: int, pace: float, walk_gait: StringName = &"walk") -> Dictionary:
	if plan == null or body == null:
		return {"ok": false}
	var path := Floor.find_path(plan, Move.cell_of(plan, body), Floor.Pos.make(level, x, y))
	if path.is_empty():
		auto_status = "failed: no path"
		return {"ok": false}
	_auto = Follow.start_path_walk(path)
	_auto_stuck = 0.0
	_auto_gait = walk_gait
	var cap := Stamina.CREEP_SPEED * 0.95 if walk_gait == &"creep" else (Stamina.SPRINT_SPEED * 0.95 if walk_gait == &"sprint" else Stamina.WALK_SPEED * 0.95)
	_auto_pace = minf(pace, cap) if (not local or walk_gait == &"creep") else pace
	auto_status = "walking"
	return {"ok": true, "cells": path.size()}

func stop_walk() -> Dictionary:
	_auto = null
	auto_status = "idle"
	return {"ok": true}

## Alone only: the host's run as it stands (the old bridge's debug hook, in part).
func debug_info() -> Dictionary:
	if not local or (rc as LocalRoom).host == null:
		return {"error": "debug is for playing alone"}
	var h := (rc as LocalRoom).host
	var o := h.state.orderly
	return {"phase": String(h.state.phase), "t": h.state.t, "tick": h.tick, "orderly": {"x": o.body.x, "z": o.body.z, "level": o.body.level,
		"mode": String(o.mode), "speed": o.speed}, "softCatches": (rc as LocalRoom).rules.soft_catches,
		"emotesRelayed": h.emotes_relayed, "emotesDropped": h.emotes_dropped}

## Whether this player can press the call now: in reach of the car's doors, or of the Ward's station (call_spot), the
## car away (sim/run.gd _at_call, the host's own check, a little inside it).
func _can_call(phase: String, vb: Move.Body, in_car_now: bool) -> bool:
	if phase != "away" or body == null:
		return false
	if in_car_now and not (call_spot is Vector3):
		return false
	return CallReach.at_call(vb, car, call_spot, -CallReach.CLIENT_MARGIN)   # OD1: the HUD's odds ask the same
