# Dangers (DG7): the ceiling grabber, an active danger on the Clinic, the Annex and the Reactor's turbine hall.
#
# A cream enamel lamp hanging too low on too long a cord, over the middle of a room, its bulb buzzing and its reel
# clicking. It acts only on a player who comes into its pool of light (danger.grabber.trigger_r, flat, same level):
#  - armed: walking or sprinting into the pool wakes it at once; standing or creeping in it wakes it only after
#    danger.grabber.linger seconds there (a creep straight across is shorter), counted per player, reset on leaving.
#    Two on one tick: the nearest (ties: the run's player order). Waking cues "whirr".
#  - waking: danger.grabber.tell seconds later, a target still up within danger.grabber.reach is hung by the base's
#    own down rule (ask.hang: down by "danger", feet danger.grabber.hang_feet above the floor, standing again on the
#    floor under the lamp when a crewmate's heal cuts them down) and the lamp holds. A target who backed out of reach
#    (the bait) makes it lunge at nothing ("whoosh", half the miss noise) and it is spent. When the base refuses the
#    hang (it would leave nobody of the crew on their feet) it misses on purpose: a flash (ask.blind), a loud noise at
#    the target and a "clang", then spent. So it never takes the last player standing and never wipes a crew.
#  - holding: it takes nobody else. The hung player holding F kicks (a rattle of the shade every
#    danger.grabber.kick_gap seconds, the first at once): a call to the crew, heard by players only. It makes no noise
#    the floor's resident hears: on the Reactor a kick's noise drew the four onto the friend walking over to cut. Cut down ("healed"): "snap",
#    a noise of danger.grabber.cut_loud blamed on the cutter, and the lamp is dead for the floor. Not cut in time
#    ("out" by the run's own down timer, or the car leaving): "let_go", spent.
#  - spent: danger.grabber.rearm seconds (the bulb low), then armed again with the reel's "rearm". dead: lies on the
#    floor until the next floor.
# Everything from the floor's seed through the kind's own generator; no other randomness. Record n: [seconds for one
# slow turn on the cord, hum reach (m), armed: host time the longest stay in the pool began or -1 (the screens let the
# bulb stutter as it nears danger.grabber.linger) / holding: last kick's host time or -1, aim x, aim z (metres from the
# lamp to the target: at the wake, then where they were when it took them, so the screens draw the reel pulling them
# in from there), holding: the target's facing at the take (yaw, radians: every screen starts the cord's slow turn from it), the pool's radius (danger.grabber.trigger_r, so the drawn pool
# is the tuned one), host time a crewmate began cutting them down or -1].
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")

## Live settings' game values (sim/settings.gd rows danger.grabber.*).
const COUNT := 1
const MIN_STEPS := 8
const TRIGGER_R := 1.0
const LINGER := 3.0
const TELL := 0.6
const REACH := 2.4
const REARM := 6.0
const HUM_R := 10.0
const HANG_FEET := 0.45
const TURN_S := 20.0
const KICK_LOUD := 8.0
const KICK_GAP := 1.5
const CUT_LOUD := 12.0
const MISS_LOUD := 3.0
const MISS_BLIND := 1.0
## Placement: at least this far from another kind's record or another grabber (metres), and this many cells
## (Chebyshev) from every doorway cell of its room.
const SPACING := 8.0
const DOOR_CELLS := 2
## The Reactor: never this near (metres, flat) to where one of the four lies at the start (the plan's bodies), so no
## sleeper lies in the pool and nobody takes the pool for a downed crewmate, or a sleeper for the lamp's work.
const BODY_CLEAR := 3.5
const KICK_PROMPT := "KICK: HOLD F"
const KICKING_PROMPT := "KICKING"
const HEADING_STEP := 0.08
const EPS := 1e-9

func kind_name() -> StringName:
	return &"grabber"

func states() -> Array[StringName]:
	return [&"armed", &"waking", &"holding", &"spent", &"dead"]

static func _f(tuning: Settings.Values, name: String, fallback: float) -> float:
	return Settings.f(tuning, StringName("danger.grabber." + name), fallback)

# ---------------------------------------------------------------------------------------------
# Placement.

## Every cell a lamp may hang over, in level, row, column order (see the header and candidate_ok()).
static func candidates(p: Api.Place) -> Array[Floor.Pos]:
	var out: Array[Floor.Pos] = []
	var plan := p.plan
	if plan == null:
		return out
	var min_steps := Settings.i(p.tuning, &"danger.grabber.min_steps", MIN_STEPS)
	var reach := _f(p.tuning, "reach", REACH)
	var hall := -1
	if plan.place == &"reactor":
		var rooms: Dictionary = plan.station.get("rooms", {})
		hall = int(rooms.get("hall", -2))
	var doors := _door_cells(plan)
	var cs := float(plan.cell_size)
	for level in 2:
		for y in plan.height:
			for x in plan.width:
				var pos := Floor.Pos.make(level, x, y)
				if not candidate_ok(plan, pos, doors, hall):
					continue
				var steps := p.lift_steps[Floor.pos_index(plan, pos)] if Floor.pos_index(plan, pos) < p.lift_steps.size() else -1
				if steps < min_steps:
					continue
				if not p.clear(level, (x + 0.5) * cs, (y + 0.5) * cs, reach):
					continue
				if hall >= 0 and not clear_of_sleepers(plan, (x + 0.5) * cs, (y + 0.5) * cs):
					continue
				out.append(pos)
	return out

## A room cell whose eight neighbours are cells of the same room, DOOR_CELLS from its room's doorway cells, not in a
## closet; on the Reactor only the turbine hall, off its centre column (the lift-to-rotor sightline).
static func candidate_ok(plan: Floor.FloorPlan, pos: Floor.Pos, doors: Dictionary, hall: int) -> bool:
	var level := pos.level
	if Floor.cell_at(plan, level, pos.x, pos.y) != Floor.ROOM:
		return false
	var room := Floor.room_id_at(plan, level, pos.x, pos.y)
	if room < 0:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if Floor.cell_at(plan, level, pos.x + dx, pos.y + dy) != Floor.ROOM or Floor.room_id_at(plan, level, pos.x + dx, pos.y + dy) != room:
				return false
	var r := _room(plan, room)
	if r == null or r.kind == &"closet" or r.kind == &"crawl":
		return false
	if plan.place == &"reactor":
		if room != hall or pos.x == plan.landing.x:
			return false
	for c: Vector3i in doors.get(room, []):
		if c.x == level and maxi(absi(c.y - pos.x), absi(c.z - pos.y)) < DOOR_CELLS:
			return false
	return true

## Whether a point is BODY_CLEAR from every place the Reactor's four lie at the start.
static func clear_of_sleepers(plan: Floor.FloorPlan, x: float, z: float) -> bool:
	for d: Dictionary in plan.station.get("bodies", []):
		var at: Vector3 = d["at"]
		if Vector2(at.x - x, at.z - z).length() < BODY_CLEAR - EPS:
			return false
	return true

static func _room(plan: Floor.FloorPlan, id: int) -> Floor.Room:
	for r in plan.rooms:
		if r.id == id:
			return r
	return null

## Room id -> its doorway cells, each Vector3i(level, x, y).
static func _door_cells(plan: Floor.FloorPlan) -> Dictionary:
	var out := {}
	for d in plan.doors:
		for c: Vector2i in [Vector2i(d.ax, d.ay), Vector2i(d.bx, d.by)]:
			var room := Floor.room_id_at(plan, d.level, c.x, c.y)
			if room < 0:
				continue
			if not out.has(room):
				out[room] = []
			(out[room] as Array).append(Vector3i(d.level, c.x, c.y))
	return out

## The ceiling over a cell, metres above its floor: two storeys under an atrium's opening.
static func ceiling_over(plan: Floor.FloorPlan, pos: Floor.Pos) -> float:
	if pos.level == 0 and Floor.cell_at(plan, 1, pos.x, pos.y) == Floor.ATRIUM_OPEN:
		return 2.0 * Move.LEVEL_HEIGHT
	return Move.LEVEL_HEIGHT

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.plan == null:
		return out
	var want := Settings.i(p.tuning, &"danger.grabber.count", COUNT)
	if want <= 0:
		return out
	var pool := candidates(p)
	var hum := _f(p.tuning, "hum_r", HUM_R)
	while out.size() < want and not pool.is_empty():
		var i := int(floor(p.rng.next() * float(pool.size())))
		var pos: Floor.Pos = pool[i]
		pool.remove_at(i)
		var at := Move.body_at_cell(p.plan, pos)
		if not _spaced(at, p.taken) or not _spaced(at, out):
			continue
		out.append({"x": at.x, "y": at.y, "z": at.z, "level": at.level, "yaw": 0.0,
			"n": [_f(p.tuning, "turn_s", TURN_S), hum, -1.0, 0.0, 0.0, 0.0, _f(p.tuning, "trigger_r", TRIGGER_R), -1.0],
			"k": {"linger": {}, "target": "", "kick": -1.0, "use": false}})
	return out

static func _spaced(at: Move.Body, list: Array) -> bool:
	for r: Dictionary in list:
		if int(r.get("level", 0)) == at.level and Vector2(float(r["x"]) - at.x, float(r["z"]) - at.z).length() < SPACING - EPS:
			return false
	return true

# ---------------------------------------------------------------------------------------------
# The step.

static func _flat(rec: Dictionary, b: Move.Body) -> float:
	if b == null or b.level != int(rec["level"]):
		return INF
	return Vector2(b.x - float(rec["x"]), b.z - float(rec["z"])).length()

static func point(rec: Dictionary, up := 0.0) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]) + up)

## Whether a player is one the lamp may wake on: on their feet, out of the car and any hide, not held by a danger.
static func _fair_game(w: Api.Who) -> bool:
	return w.up and not w.aboard and not w.pinned and not w.hidden

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	if n.size() < 8:
		n.resize(8)
	n[0] = _f(k.tuning, "turn_s", TURN_S)
	n[1] = _f(k.tuning, "hum_r", HUM_R)
	n[6] = _f(k.tuning, "trigger_r", TRIGGER_R)
	match StringName(rec["state"]):
		&"armed":
			_armed(rec, k, ask)
		&"waking":
			_waking(rec, k, ask)
		&"holding":
			_holding(rec, k, ask)
		&"spent":
			if k.t - float(rec["since"]) >= _f(k.tuning, "rearm", REARM) - EPS:
				_rest(rec)
				ask.set_state(rec, &"armed")
				# The reel winds the cord back up: heard, so a crew using the bait knows the window has shut.
				ask.cue(rec, &"rearm", point(rec, 2.9))

static func _rest(rec: Dictionary) -> void:
	rec["n"][2] = -1.0
	rec["n"][7] = -1.0
	rec["k"]["target"] = ""
	rec["k"]["linger"] = {}
	rec["k"]["use"] = false
	rec["k"].erase("last")
	rec["k"].erase("heading")

func _armed(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var trigger := _f(k.tuning, "trigger_r", TRIGGER_R)
	var linger_s := _f(k.tuning, "linger", LINGER)
	var linger: Dictionary = (rec["k"]["linger"] as Dictionary).duplicate()
	var keep := {}
	var best := -1
	var best_d := INF
	var longest := 0.0
	for i in k.players.size():
		var w := k.players[i]
		if not _fair_game(w):
			continue
		var d := _flat(rec, w.body)
		if d >= trigger - EPS:
			continue
		var wakes := false
		if w.speed == &"walk" or w.speed == &"sprint":
			wakes = true
		else:
			var had := float(linger.get(w.id, 0.0)) + k.dt
			keep[w.id] = had
			longest = maxf(longest, had)
			wakes = had >= linger_s - EPS
		if wakes and d < best_d - EPS:
			best = i
			best_d = d
	rec["k"]["linger"] = keep
	var n: Array = rec["n"]
	# The longest stay: when it began (host time, stable while they stay), so every screen counts it down alike.
	var began := snappedf(k.t - longest + k.dt, 0.001) if longest > 0.0 else -1.0
	if best < 0:
		if absf(float(n[2]) - began) > 0.01:
			n[2] = began
		return
	var w := k.players[best]
	rec["k"]["target"] = w.id
	rec["k"]["linger"] = {}
	rec["k"]["last"] = Vector2(w.body.x, w.body.z)
	rec["k"].erase("heading")
	n[2] = -1.0
	n[3] = w.body.x - float(rec["x"])
	n[4] = w.body.z - float(rec["z"])
	ask.set_state(rec, &"waking")
	ask.cue(rec, &"whirr", point(rec, 2.6))

## The way the target faced as it took them (yaw, the game's convention): the way they were walking when they were
## moving (as every screen draws a walking crewmate), else the way they looked.
static func facing_at_take(rec: Dictionary, w: Api.Who) -> float:
	_track_heading(rec, w)
	var h: Variant = rec["k"].get("heading")
	return float(h) if h != null else wrapf(w.yaw, -PI, PI)

## The way the target is walking: each time their body has moved HEADING_STEP from the last place noted, the heading of
## that step (inputs need not arrive every tick, so single ticks may show no movement).
static func _track_heading(rec: Dictionary, w: Api.Who) -> void:
	if w == null or w.body == null:
		return
	var at := Vector2(w.body.x, w.body.z)
	var last: Variant = rec["k"].get("last")
	if not last is Vector2:
		rec["k"]["last"] = at
		return
	var d := at - (last as Vector2)
	if d.length() >= HEADING_STEP:
		rec["k"]["heading"] = wrapf(atan2(-d.x, -d.y), -PI, PI)
		rec["k"]["last"] = at

func _waking(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if k.t - float(rec["since"]) < _f(k.tuning, "tell", TELL) - EPS:
		_track_heading(rec, k.who(str(rec["k"].get("target", ""))))
		return
	var id := str(rec["k"].get("target", ""))
	var w := k.who(id)
	var loud := _f(k.tuning, "miss_loud", MISS_LOUD)
	if w == null or not _fair_game(w) or _flat(rec, w.body) > _f(k.tuning, "reach", REACH) + EPS:
		# Out of reach (or no longer on their feet): it lunges at nothing.
		ask.cue(rec, &"whoosh", point(rec, 1.6))
		ask.noise(rec, point(rec), loud * 0.5, id if w != null else "")
		_rest(rec)
		ask.set_state(rec, &"spent")
		return
	var at := point(rec, _f(k.tuning, "hang_feet", HANG_FEET))
	if ask.hang(rec, id, at, point(rec)):
		rec["k"]["kick"] = -1.0
		rec["k"]["use"] = false
		rec["n"][2] = -1.0
		# Where they were when it took them: the screens draw the reel pulling them in from there to the pin.
		rec["n"][3] = w.body.x - float(rec["x"])
		rec["n"][4] = w.body.z - float(rec["z"])
		rec["n"][5] = facing_at_take(rec, w)
		ask.set_state(rec, &"holding")
		ask.cue(rec, &"clasp", point(rec, 2.0))
		return
	# Refused: the last of the crew on their feet. A miss on purpose: a flash, a clang, a noise; spent.
	ask.blind(rec, id, minf(_f(k.tuning, "miss_blind", MISS_BLIND), Settings.f(k.tuning, &"danger.hold_max", 3.0)))
	ask.noise(rec, w.body, loud, id)
	ask.cue(rec, &"clang", point(rec, 1.9))
	_rest(rec)
	ask.set_state(rec, &"spent")

func _holding(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var id := str(rec["k"].get("target", ""))
	for e: Dictionary in k.events:
		var ty := str(e.get("type", ""))
		# A crewmate starting or stopping the cut (the run's own heal hold): n[7] is when it started, -1 when nobody cuts.
		if (ty == "healStart" or ty == "healStop") and str(e.get("target", "")) == id:
			rec["n"][7] = float(e.get("from", k.t)) if ty == "healStart" else -1.0
			continue
		if str(e.get("playerId", "")) != id:
			continue
		match ty:
			"healed":
				ask.cue(rec, &"snap", point(rec, 2.6))
				ask.noise(rec, point(rec), _f(k.tuning, "cut_loud", CUT_LOUD), str(e.get("by", "")))
				ask.set_state(rec, &"dead")
				return
			"out":
				ask.cue(rec, &"let_go", point(rec, 1.0))
				_rest(rec)
				ask.set_state(rec, &"spent")
				return
	var w := k.who(id)
	if w == null or not (w.pinned or w.down):
		# Gone some other way (left the game): let go.
		_rest(rec)
		ask.set_state(rec, &"spent")
		return
	# The kick: a call for help while F is held, the first at the press, then every kick_gap. The hung player's down
	# screen says so on its second line (a negative reach: the base shows it to the pinned player of this record).
	var kick_loud := _f(k.tuning, "kick_loud", KICK_LOUD)
	if kick_loud <= 0.0:
		return
	# Never while a crewmate is cutting them down (no line, no kick): it would be a button that does nothing.
	if float(rec["n"][7]) >= 0.0:
		rec["k"]["use"] = false
		return
	ask.prompt(rec, KICKING_PROMPT if w.use else KICK_PROMPT, -1.0)
	rec["k"]["use"] = w.use
	if not w.use:
		return
	var last := float(rec["k"].get("kick", -1.0))
	if last >= 0.0 and k.t - last < _f(k.tuning, "kick_gap", KICK_GAP) - EPS:
		return
	rec["k"]["kick"] = k.t
	rec["n"][2] = k.t
	ask.cue(rec, &"kick", point(rec, 2.4))

## The test channel: forcing "waking" picks the nearest up player as the target, "holding" is not forced (it needs
## the base's hang), anything else is set as asked.
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	match state:
		&"waking":
			var best := -1
			var best_d := INF
			for i in k.players.size():
				var w := k.players[i]
				var d := _flat(rec, w.body)
				if _fair_game(w) and d < best_d:
					best = i
					best_d = d
			if best < 0:
				return
			var w := k.players[best]
			rec["k"]["target"] = w.id
			rec["n"][2] = -1.0
			rec["n"][3] = w.body.x - float(rec["x"])
			rec["n"][4] = w.body.z - float(rec["z"])
			ask.set_state(rec, &"waking")
			ask.cue(rec, &"whirr", point(rec, 2.3))
		&"holding":
			pass
		_:
			if state == &"armed" or state == &"spent":
				_rest(rec)
			ask.set_state(rec, state)
