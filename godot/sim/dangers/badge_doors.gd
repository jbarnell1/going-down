# The Annex's badge doors (DG2), a passive danger (sim/dangers.gd is the base, sim/dangers/kind.gd the interface).
#
# A few room doors on the Annex carry a magnetic lock: a grey steel frame, a leaf that slides out of the jamb, a
# reader beside the door and a lamp over it on both faces. The lock runs on its own cycle in host time, the same
# for every player (states, in order):
#   green     the lamp is green and the doorway is open.                          GREEN - WARN seconds
#   warn      the buzzer rises and the lamp blinks amber: it is about to shut.    WARN seconds (never under 1)
#   shutting  the leaf slides across. The doorway is already shut for walking and for sight (the base's
#             close_edge, which the base itself reopens at the time asked, so nothing is ever shut for longer
#             than danger.door_max).                                              SLIDE seconds
#   red       shut; the lamp is red.                                              RED - CHIRP seconds
#   chirp     still shut; the reader chirps twice: it is about to open.          CHIRP seconds
#   opening   the lock lets go and the leaf slides back. Open for walking.        SLIDE seconds
# then green again. It never shuts on a body: when the buzzer ends with anybody in the doorway band (a player on
# their feet, down or crawling, or the resident), it goes
#   held      open, the amber lamp blinking slowly and the leaf pressing out against the holder, a beep a second,
#             for as long as anybody stands in the band; once the band is clear it buzzes again (warn, HOLD_CLEAR
#             seconds, never under 1) and tries to shut. Held for the resident alone (nobody in the band) it is
#             open for a badge: n[7] is 1 and screens show steady green, with no push and no beep.
# The resident badges through: every shut is asked with the base's resident_passes, so the resident plans and walks
# as if the door were open (players, sight and screens still meet it shut); when it comes within BADGE metres (2) of
# a shut door, the door opens for it at once with the reader's accept beep (the leaf is out of its way by the time
# it reaches the doorway, BADGE matching the slide at its chase speed); it stays open (held) while the resident is
# that near or anyone is in the band, then buzzes and shuts. A door whose buzzer ends with the resident within
# BADGE plus what it walks in a slide is held instead, so a door never shuts on it or in its way. Its walking, speed
# and route never change, so it never waits at a door and never looks as if it cheated. A shut door still cuts its
# line of chase and a player's sight (the base's line block), exactly as a wall does.
#
# It never takes anyone down: the only asks it makes are close_edge, open_edge and set_state. It costs time
# (waiting for green, or the walk round) or a partner (a shut door blocks the line two players see each other by;
# the resident's 8 m company through walls is untouched).
#
# Where (place()): a room-to-corridor door of a walk-through room (two or more doors onto corridor cells, on
# different sides of the room), never the lobby's, never a side branch's (the copy suite and its stores), clear of
# every disc the base keeps clear (furniture with its margin, every hide and its front spot, the lift) but the
# doorway's own, by OWN_R round the doorway's middle, at most one per room, at least `from` metres of walking from the landing, `apart` metres from each other and from other
# kinds' records. And a door is taken only if, with it and every badge door already taken shut together, every
# cell that reached the landing still does: so with every badge door on the floor shut at once, everything can
# still be walked to. There is always a way round, and nobody can be shut in anywhere.
#
# Every number is a live setting (danger.badge_doors.*). The record's numbers (n) are what screens need:
# [ax, ay, bx, by, this state's length (s, -1 while held), slide, chirp, the cause: 1 when this opening or hold is
# the Temp's badge (nobody in the band), else 0].
# Screens draw the lamp, the leaf and the sounds from the state and since alone.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Lonely = preload("res://sim/lonely.gd")
const Fx = preload("res://sim/dangers/effects.gd")

## The live settings' ids; the constants beside them are the game's values (the rows' "today").
const S_GREEN := &"danger.badge_doors.green"
const S_WARN := &"danger.badge_doors.warn"
const S_SLIDE := &"danger.badge_doors.slide"
const S_RED := &"danger.badge_doors.red"
const S_CHIRP := &"danger.badge_doors.chirp"
const S_HOLD_CLEAR := &"danger.badge_doors.hold_clear"
const S_BADGE := &"danger.badge_doors.badge"
const S_COUNT := &"danger.badge_doors.count"
const S_FROM := &"danger.badge_doors.from"
const S_APART := &"danger.badge_doors.apart"
const S_PUSH := &"danger.badge_doors.push"
const GREEN := 5.0
const WARN := 1.5
const SLIDE := 0.5
const RED := 18.0
const CHIRP := 1.0
const HOLD_CLEAR := 1.0
const BADGE := 2.5
const COUNT := 4
const FROM := 12.0
const APART := 14.0
## How far the leaf puts back a player it finds in its way while shut (m; the base caps a push at 2).
const PUSH := 2.0
## The buzzer always comes at least this long before a shut, whatever is tuned (the "heard first" rule).
const WARN_MIN := 1.0
## The first lock of a floor lasts between FIRST_MIN and the red time (seeded per door, so doors are out of step).
const FIRST_MIN := 3.0
## The doorway band: the opening's half width along the wall, and how far either side of the wall line it reaches,
## each widened by the body's radius.
const BAND_HALF := 0.55
const BAND_ACROSS := 0.5
const PLAYER_R := 0.3
const RESIDENT_R := 0.35
## The base refuses a shut with any body this near the doorway's middle (sim/dangers.gd DOOR_CLEAR); a body this
## near counts as in the band, so a refused shut is always a body's hold, never a silent buzzer loop.
const CLEAR := 0.9
## The disc the doorway's middle must keep clear of every other keep_clear disc (half the opening's width).
const OWN_R := 0.55

const STATES: Array[StringName] = [&"red", &"chirp", &"opening", &"green", &"warn", &"shutting", &"held"]
## States in which the doorway is shut for walking and sight.
const SHUT_STATES: Array[StringName] = [&"shutting", &"red", &"chirp"]

func kind_name() -> StringName:
	return &"badge_doors"

func states() -> Array[StringName]:
	return STATES

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan: Floor.FloorPlan = p.plan
	if plan == null or plan.place != &"annex":
		return out
	var want := Settings.i(p.tuning, S_COUNT, COUNT)
	var from_steps := int(ceil(Settings.f(p.tuning, S_FROM, FROM) / float(plan.cell_size)))
	var apart := Settings.f(p.tuning, S_APART, APART)
	var red := red_of(p.tuning)
	var list := _shuffled(candidates(plan, p.lift_steps, from_steps), p.rng)
	var idx := Floor.index_of(plan)
	var w := plan.width
	var shut: Array[Floor.Door] = []
	var rooms_used := {}
	var base_reach := reach(plan, shut)
	for d: Floor.Door in list:
		if out.size() >= want:
			break
		var rid := _room_of(plan, idx, d)
		if rooms_used.has(rid):
			continue
		var mid := door_middle(plan, d)
		var far := true
		for r: Dictionary in out + p.taken:
			if int(r.level) == d.level and Vector2(float(r.x), float(r.z)).distance_to(mid) < apart:
				far = false
		if not far or not clear_but_own(p, d):
			continue
		var trial: Array[Floor.Door] = shut.duplicate()
		trial.append(d)
		if reach(plan, trial) != base_reach:
			continue
		shut.append(d)
		rooms_used[rid] = true
		var first := snappedf(FIRST_MIN + p.rng.next() * maxf(0.0, red - FIRST_MIN), 0.05)
		out.append({"x": mid.x, "y": d.level * Move.LEVEL_HEIGHT, "z": mid.y, "level": d.level,
			"yaw": atan2(float(d.bx - d.ax), float(d.by - d.ay)), "state": &"red",
			"n": [d.ax, d.ay, d.bx, d.by, first, slide_of(p.tuning), chirp_of(p.tuning), 0.0],
			"k": {"first": first, "until": -1.0, "near": -1.0}})
	return out

## The base's keep_clear test at the doorway's middle (radius OWN_R), leaving out the three discs the base keeps for
## this doorway itself (its middle and its two cells: a badge door IS that doorway).
static func clear_but_own(p: Api.Place, d: Floor.Door) -> bool:
	var cs := float(p.plan.cell_size)
	var mid := door_middle(p.plan, d)
	var own: Array[Vector2] = [mid, Vector2((d.ax + 0.5) * cs, (d.ay + 0.5) * cs), Vector2((d.bx + 0.5) * cs, (d.by + 0.5) * cs)]
	for c: Dictionary in p.keep_clear:
		if int(c["level"]) != d.level:
			continue
		var at := Vector2(float(c["x"]), float(c["z"]))
		var mine := false
		for o in own:
			if at.distance_to(o) < 0.001:
				mine = true
		if not mine and at.distance_to(mid) < float(c["r"]) + OWN_R:
			return false
	return true

## The room a candidate door belongs to (its non-corridor cell's room).
static func _room_of(plan: Floor.FloorPlan, idx: Floor.PlanIndex, d: Floor.Door) -> int:
	var ra: int = idx.room_at[d.level][d.ay * plan.width + d.ax]
	var rb: int = idx.room_at[d.level][d.by * plan.width + d.bx]
	return ra if ra >= 0 else rb

## Every door that may carry a lock, in the plan's door order (see the header).
static func candidates(plan: Floor.FloorPlan, lift_steps: PackedInt32Array, from_steps: int) -> Array[Floor.Door]:
	var out: Array[Floor.Door] = []
	var idx := Floor.index_of(plan)
	var w := plan.width
	var n := plan.width * plan.height
	# Each room's doors onto corridor cells, with the side of the room each is on.
	var sides := {}
	for d: Floor.Door in plan.doors:
		var c := _corridor_side(plan, d)
		if c.is_empty():
			continue
		var rid: int = idx.room_at[d.level][int(c[1].y) * w + int(c[1].x)]
		if rid < 0:
			continue
		var side: Vector2i = c[0] - c[1]
		if not sides.has(rid):
			sides[rid] = {}
		(sides[rid] as Dictionary)[side] = true
	for d: Floor.Door in plan.doors:
		var c := _corridor_side(plan, d)
		if c.is_empty():
			continue
		var rc: Vector2i = c[1]
		var rid: int = idx.room_at[d.level][rc.y * w + rc.x]
		if rid < 0:
			continue
		var room := plan.rooms[rid]
		if room.kind == &"lobby" or room.branch == &"side" or (sides[rid] as Dictionary).size() < 2:
			continue
		if lift_steps.size() != 2 * n:
			continue
		var sa := lift_steps[d.level * n + d.ay * w + d.ax]
		var sb := lift_steps[d.level * n + d.by * w + d.bx]
		if sa < from_steps or sb < from_steps:
			continue
		out.append(d)
	return out

## [corridor cell, room cell] of a room-to-corridor door, or [] for any other door.
static func _corridor_side(plan: Floor.FloorPlan, d: Floor.Door) -> Array:
	var ka := Floor.cell_at(plan, d.level, d.ax, d.ay)
	var kb := Floor.cell_at(plan, d.level, d.bx, d.by)
	if ka == Floor.CORRIDOR and kb == Floor.ROOM:
		return [Vector2i(d.ax, d.ay), Vector2i(d.bx, d.by)]
	if kb == Floor.CORRIDOR and ka == Floor.ROOM:
		return [Vector2i(d.bx, d.by), Vector2i(d.ax, d.ay)]
	return []

## The doorway's middle in world metres (x, z).
static func door_middle(plan: Floor.FloorPlan, d: Floor.Door) -> Vector2:
	var cs := float(plan.cell_size)
	return Vector2((d.ax + d.bx + 1) * 0.5 * cs, (d.ay + d.by + 1) * 0.5 * cs)

## Which positions reach the landing with the doors in `shut` closed (1 = reaches it), by Floor.pos_index. Steps
## are symmetric on a plan, so this is a flood from the landing.
static func reach(plan: Floor.FloorPlan, shut: Array[Floor.Door]) -> PackedByteArray:
	var n := plan.width * plan.height
	var total := 2 * n
	var blocked := {}
	for d in shut:
		var a := d.level * n + d.ay * plan.width + d.ax
		var b := d.level * n + d.by * plan.width + d.bx
		blocked[mini(a, b) * total + maxi(a, b)] = true
	var seen := PackedByteArray()
	seen.resize(total)
	if plan.landing == null or not Floor.is_walkable(plan, plan.landing.level, plan.landing.x, plan.landing.y):
		return seen
	var adj := Floor.adjacency_of(plan)
	var queue := PackedInt32Array()
	queue.resize(total)
	var first := Floor.pos_index(plan, plan.landing)
	queue[0] = first
	seen[first] = 1
	var head := 0
	var tail := 1
	while head < tail:
		var pi := queue[head]
		head += 1
		for k in range(adj.start[pi], adj.start[pi + 1]):
			var qi := adj.list[k]
			if seen[qi] == 1 or blocked.has(mini(pi, qi) * total + maxi(pi, qi)):
				continue
			seen[qi] = 1
			queue[tail] = qi
			tail += 1
	return seen

## Walking steps between a door's two cells with that door shut (the way round), -1 if there is none.
static func way_round(plan: Floor.FloorPlan, d: Floor.Door) -> int:
	var n := plan.width * plan.height
	var a := d.level * n + d.ay * plan.width + d.ax
	var b := d.level * n + d.by * plan.width + d.bx
	var adj := Floor.adjacency_of(plan)
	var dist := PackedInt32Array()
	dist.resize(2 * n)
	dist.fill(-1)
	var queue := PackedInt32Array()
	queue.resize(2 * n)
	queue[0] = a
	dist[a] = 0
	var head := 0
	var tail := 1
	while head < tail:
		var pi := queue[head]
		head += 1
		if pi == b:
			return dist[pi]
		for k in range(adj.start[pi], adj.start[pi + 1]):
			var qi := adj.list[k]
			if dist[qi] != -1 or (pi == a and qi == b) or (pi == b and qi == a):
				continue
			dist[qi] = dist[pi] + 1
			queue[tail] = qi
			tail += 1
	return -1

static func _shuffled(list: Array[Floor.Door], rng: Api.Rng) -> Array[Floor.Door]:
	var out: Array[Floor.Door] = list.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := int(floor(rng.next() * float(i + 1)))
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	return out

# --- the numbers ----------------------------------------------------------------------------------------

static func warn_of(tuning: Settings.Values) -> float:
	return maxf(WARN_MIN, Settings.f(tuning, S_WARN, WARN))

## Green includes its last `warn` seconds (the buzzer); the plain green part is never under half a second.
static func green_of(tuning: Settings.Values) -> float:
	return maxf(0.5, Settings.f(tuning, S_GREEN, GREEN) - warn_of(tuning))

static func slide_of(tuning: Settings.Values) -> float:
	return clampf(Settings.f(tuning, S_SLIDE, SLIDE), 0.1, 2.0)

static func chirp_of(tuning: Settings.Values) -> float:
	return clampf(Settings.f(tuning, S_CHIRP, CHIRP), 0.0, red_of(tuning) - 0.5)

static func hold_clear_of(tuning: Settings.Values) -> float:
	return maxf(WARN_MIN, Settings.f(tuning, S_HOLD_CLEAR, HOLD_CLEAR))

## A shut's length after the slide: never so long that slide and red together pass the base's own door_max.
static func red_of(tuning: Settings.Values) -> float:
	var door_max := Settings.f(tuning, &"danger.door_max", 30.0)
	return clampf(Settings.f(tuning, S_RED, RED), 1.0, door_max - clampf(Settings.f(tuning, S_SLIDE, SLIDE), 0.1, 2.0))

# --- the cycle ----------------------------------------------------------------------------------------

func _cells(rec: Dictionary) -> Array:
	var n: Array = rec["n"]
	return [int(n[0]), int(n[1]), int(n[2]), int(n[3])]

func _to(rec: Dictionary, ask: Api.Asks, state: StringName, length: float) -> void:
	var n: Array = rec["n"]
	n[4] = snappedf(length, 0.01) if length >= 0.0 else -1.0
	ask.set_state(rec, state)

## Whether a body at (x, z) of radius r is in the doorway band.
func _in_band(rec: Dictionary, level: int, x: float, z: float, r: float) -> bool:
	if level != int(rec["level"]):
		return false
	var c := _cells(rec)
	var dx := x - float(rec["x"])
	var dz := z - float(rec["z"])
	var along_x: bool = c[1] != c[3]
	var along := absf(dx) if along_x else absf(dz)
	var across := absf(dz) if along_x else absf(dx)
	return along <= BAND_HALF + r and across <= BAND_ACROSS + r

## Anybody in the band: every player still on the floor (on their feet, down or crawling; not out, not in the car),
## and the resident when the base lets this kind read it.
func band_taken(rec: Dictionary, k: Api.Tick) -> bool:
	for who in k.players:
		if who.out or who.aboard:
			continue
		if _in_band(rec, who.body.level, who.body.x, who.body.z, PLAYER_R) or _in_clear(rec, who.body):
			return true
	var res: Move.Body = k.resident()
	if res != null and (_in_band(rec, res.level, res.x, res.z, RESIDENT_R) or _in_clear(rec, res)):
		return true
	return false

## Within the base's refusal disc round the doorway's middle.
func _in_clear(rec: Dictionary, b: Move.Body) -> bool:
	return b != null and b.level == int(rec["level"]) and Vector2(b.x - float(rec["x"]), b.z - float(rec["z"])).length() < CLEAR + 0.0001

## The buzzer has run out: shut if the band is clear and the base agrees, else hold.
func _try_shut(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var slide := slide_of(k.tuning)
	var red := red_of(k.tuning)
	var kk: Dictionary = rec["k"]
	var c := _cells(rec)
	if not band_taken(rec, k) and ask.close_edge(rec, int(rec["level"]), c[0], c[1], c[2], c[3], k.t + slide + red, true):
		kk["until"] = k.t + slide + red
		_to(rec, ask, &"shutting", slide)
	else:
		_hold(rec, k, ask)

## Held open: n[7] says why, for screens (0 a body in the band, which the leaf presses against; 1 the Temp's badge
## alone, shown as a plain open door).
func _hold(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	n[7] = 0.0 if band_taken(rec, k) else 1.0
	_to(rec, ask, &"held", -1.0)

func _open(rec: Dictionary, k: Api.Tick, ask: Api.Asks, badged := false) -> void:
	var c := _cells(rec)
	ask.open_edge(rec, int(rec["level"]), c[0], c[1], c[2], c[3])
	var kk: Dictionary = rec["k"]
	kk["until"] = -2.0
	var n: Array = rec["n"]
	n[5] = slide_of(k.tuning)
	n[6] = chirp_of(k.tuning)
	n[7] = 1.0 if badged else 0.0
	_to(rec, ask, &"opening", slide_of(k.tuning))

## How near the resident opens a door (the live setting). The shut door never stands in its walk (resident_passes),
## so this is only when the leaf gets out of its way. (`cell_size` is kept for callers; unused.)
static func badge_of(tuning: Settings.Values, _cell_size: float) -> float:
	return Settings.f(tuning, S_BADGE, BADGE)

## Within this of the doorway when a buzzer ends, the resident is coming too close to shut on: the badge reach plus
## what it walks at its chase speed while the leaf slides.
static func guard_of(tuning: Settings.Values) -> float:
	return badge_of(tuning, 2.0) + Lonely.CHASE_SPEED * slide_of(tuning)

## The resident is within the badge reach of the doorway on its level (false when it cannot be read).
func _badging(rec: Dictionary, k: Api.Tick) -> bool:
	var res: Move.Body = k.resident()
	var kk: Dictionary = rec["k"]
	if res == null or res.level != int(rec["level"]):
		kk["near"] = -1.0
		return false
	var d := Vector2(res.x, res.z).distance_to(Vector2(float(rec["x"]), float(rec["z"])))
	kk["near"] = d
	var cs := float(k.plan.cell_size) if k.plan != null else 2.0
	return d <= badge_of(k.tuning, cs) + 0.0001

static func push_of(tuning: Settings.Values) -> float:
	return clampf(Settings.f(tuning, S_PUSH, PUSH), 0.5, 2.0)

## How far (m) a body at (x, z) stands from the wall line, signed (positive on cell b's side), and whether it is
## in the leaf's way: within the opening and overlapping the shut leaf (not merely standing against it).
func in_leaf(rec: Dictionary, level: int, x: float, z: float, r: float) -> bool:
	if level != int(rec["level"]):
		return false
	var c := _cells(rec)
	var along_x: bool = c[1] != c[3]
	var along := absf(x - float(rec["x"])) if along_x else absf(z - float(rec["z"]))
	var across := absf(z - float(rec["z"])) if along_x else absf(x - float(rec["x"]))
	return along <= BAND_HALF and across < Fx.DOOR_HALF + r - 0.02

## The way a body in the leaf's way is put back: away from the wall line on the side its middle is on (on the line
## itself, back to cell a's side), `push_of` metres. Walls and furniture hold it, as every push.
func back_of(rec: Dictionary, x: float, z: float, dist: float) -> Vector2:
	var c := _cells(rec)
	var along_x: bool = c[1] != c[3]
	var off := (z - float(rec["z"])) if along_x else (x - float(rec["x"]))
	var to_b := float(c[3] - c[1]) if along_x else float(c[2] - c[0])
	var side := signf(off) if absf(off) > 0.0001 else -to_b
	return Vector2(0.0, side * dist) if along_x else Vector2(side * dist, 0.0)

## While the doorway is shut, a player found in the leaf's way (only ever by network delay, or a sprint into the
## sliding leaf after the buzzer) is put back out of it the way they came, `push_of` metres. Never a down player.
func _put_back(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var dist := push_of(k.tuning)
	for who in k.players:
		if not who.up or who.out or who.aboard or who.pinned or who.hidden or who.body == null:
			continue
		if in_leaf(rec, who.body.level, who.body.x, who.body.z, PLAYER_R):
			var v := back_of(rec, who.body.x, who.body.z, dist)
			ask.push(rec, who.id, v.x, v.y)

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var kk: Dictionary = rec["k"]
	var state: StringName = rec["state"]
	var in_state := k.t - float(rec["since"])
	var n: Array = rec["n"]
	var length := float(n[4])
	var badge := _badging(rec, k)
	const E := 0.0001
	# Shut and staying shut this tick (not opening for the Temp or by its time): the leaf puts back whoever is in it.
	if SHUT_STATES.has(state) and not badge and float(kk.get("until", -1.0)) > k.t + E:
		_put_back(rec, k, ask)
	match state:
		&"red", &"chirp":
			var until := float(kk.get("until", -1.0))
			if until == -1.0:
				# The floor's first tick: the first shut, of a seeded length so the doors are out of step. If it
				# cannot shut (nobody should be there yet), the door starts open instead.
				var first := float(kk.get("first", FIRST_MIN))
				var c := _cells(rec)
				if not band_taken(rec, k) and not badge and ask.close_edge(rec, int(rec["level"]), c[0], c[1], c[2], c[3], k.t + first, true):
					kk["until"] = k.t + first
					_to(rec, ask, &"red", maxf(0.0, first - chirp_of(k.tuning)))
				else:
					_open(rec, k, ask)
			elif badge or k.t >= until - E:
				_open(rec, k, ask, badge)
				kk["badged"] = badge
			elif state == &"red" and k.t >= until - float(n[6]) - E:
				_to(rec, ask, &"chirp", until - k.t)
		&"shutting":
			if badge:
				_open(rec, k, ask, true)
				kk["badged"] = true
			elif in_state >= length - E:
				_to(rec, ask, &"red", maxf(0.0, float(kk["until"]) - k.t - chirp_of(k.tuning)))
		&"opening":
			if in_state >= length - E:
				if bool(kk.get("badged", false)):
					kk["badged"] = false
					_hold(rec, k, ask)
				else:
					_to(rec, ask, &"green", green_of(k.tuning))
		&"green":
			if in_state >= length - E:
				_to(rec, ask, &"warn", warn_of(k.tuning))
		&"warn":
			if in_state >= length - E:
				var near := float(kk.get("near", -1.0))
				if badge or (near >= 0.0 and near <= guard_of(k.tuning) + 0.0001):
					# The resident is at or coming to the doorway: it never shuts on it.
					_hold(rec, k, ask)
				else:
					_try_shut(rec, k, ask)
		&"held":
			var body := band_taken(rec, k)
			# The resident within the guard keeps it open as quietly as a badge does (no buzzer loop while it lingers).
			var near := float(kk.get("near", -1.0))
			var coming := near >= 0.0 and near <= guard_of(k.tuning) + 0.0001
			if not body and not badge and not coming:
				n[7] = 0.0
				_to(rec, ask, &"warn", hold_clear_of(k.tuning))
			else:
				n[7] = 0.0 if body else 1.0

## The test channel's forcing: the doorway follows the state asked for.
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	match state:
		&"shutting", &"red", &"chirp":
			_try_shut(rec, k, ask)
		&"opening", &"green":
			_open(rec, k, ask)
		&"warn":
			var c := _cells(rec)
			ask.open_edge(rec, int(rec["level"]), c[0], c[1], c[2], c[3])
			_to(rec, ask, &"warn", warn_of(k.tuning))
		_:
			_to(rec, ask, state, -1.0)
