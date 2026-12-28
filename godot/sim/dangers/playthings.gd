# The playthings (PZ5): several big old toys that stand against the walls of the Playroom's rooms and are the floor's main
# pay. Each has THREE STAGES; a finished stage stays finished and pays at once, and a stage half done stays as it was left,
# for anyone to go on with. All of them make a noise while they are worked, and the noise fills the Minder's own anger
# bar: so a count comes in the middle of it, the crew hides, and comes back to the same place. Not a danger: it rides on
# their base (sim/dangers.gd "extra"), on every Playroom ("every").
#
# ONE RECORD A TOY, the same for every player, from the floor's seed: x, z the middle of its foot at the wall, yaw facing
# out into the room (a player before it looks at its front). n[0] is its sort, n[1] the stages finished (0 to 3).
#   THE WIND-UP    n = [0, stages, how far this stage is wound (0 to 100), a hand is on the key (0 or 1)]
#     F kept down turns the key. A stage takes danger.playthings.stage seconds of it, all of them loud. Let go and it stays
#     wound as far as it is. More hands wind no faster. Whoever looks round with F down only pauses it.
#   THE MARBLE RUN n = [1, stages, its four turning pieces (two bits each, see piece), the stage's layout (0 to 15, see
#     right_way), where the last ball got to (0 to 3 the piece it fell out at, 4 the bell)]
#     F at a piece turns it a quarter, quietly. F at the lever drops the ball: it runs down the track as far as that is
#     joined, falls out there in sight with a clatter, or rings the bell, which ends the stage. Every piece of a new stage
#     stands wrong, and one way of each is right, so it can always be done and never is as it stands.
#   THE CHIMES     n = [2, stages, how many notes of the tune have been played back, how many it has]
#     F at the key plays the stage's tune (3, 4, then 5 notes), each bar lighting as it sounds; F at a bar plays it. The
#     tune played back in order ends the stage. After a wrong note the toy plays the tune once more by itself, the same tune.
#     MP1: a sixth number, 1, says that a wheel of it is missing (sim/dangers/track_gap.gd): the floor's required job stands in
#     for its first stage. Until that is done nothing here is worked at it, its wheels stand right, and then the stage pays.
# States: &"idle"; &"run" (a ball on its way down) and &"tune" (the chimes playing by themselves), whose times since the
# record's `since` are the host's (run_time, NOTE_GAP); &"done" (all three stages).
#
# WHAT IT COSTS. Every noise is a share of the Minder's bar (ask.work), blamed on who made it, and goes by the bar's own
# rule: it takes nothing in the calm after a count. WHILE A COUNT RUNS (k.counting: the counting aloud and the search, as
# long as the lights are out) no toy can be worked: each stays as it was left, a tune playing by itself stops, a hand that
# keeps F down waits. Only a ball already on its way still lands, and pays if it rings the bell. Nothing here is told
# where the Minder is.
#
# WHAT IT PAYS. A stage is a third of a toy, and a toy one part in `need` of the floor's quota: STAND says how many stand
# and how many of them fill the floor, by the size of the crew as they arrive.
#
# WHERE (place): against a plain wall in a room that is not the lobby, a ball pit or a party room, each in a zone of its
# own, the floor before it clear; in no doorway, stair, squeaker or hide and before none, nor beside one of them; with a
# hide NEAR to FAR cells away on foot and none nearer. Solid, like furniture, and the Minder walks round it (sim/seek.gd).
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Playroom = preload("res://sim/playroom.gd")
const Reach = preload("res://sim/dangers/reach.gd")

const WINDUP := 0
const MARBLE := 1
const CHIMES := 2
const STAGES := 3
## By the size of the crew: [up to so many, how many stand, how many of them fill the floor].
const STAND := [[1, 3, 2], [2, 4, 3], [4, 5, 4], [99, 7, 5]]

const WIND := 22.0
const STAGE := 9.0
const DROP := 26.0
const NOTE := 5.0
const WRONG := 12.0
const TUNE := 1.0

const STATES: Array[StringName] = [&"idle", &"run", &"tune", &"done"]

## Sizes (metres): wide, deep, tall; the back FACE off the wall line.
const FACE := 0.07
const SIZE := [Vector3(1.20, 1.30, 0.70), Vector3(1.40, 1.80, 0.30), Vector3(1.40, 1.00, 0.50)]
## What F works, by number, in the toy's own frame (x to the right of who stands before it, y over the ground, z out of the
## wall): the wind-up's key, the four turning pieces from the top down, the lever, the chimes' key, the four bars.
const KEY := 0
const PIECE := 1
const LEVER := 5
const LISTEN := 6
const BAR := 7
const THINGS := [
	Vector3(0.0, 0.75, 0.70),
	Vector3(-0.32, 1.55, 0.30), Vector3(0.32, 1.24, 0.30), Vector3(-0.32, 0.93, 0.30), Vector3(0.32, 0.62, 0.30),
	Vector3(0.66, 1.10, 0.30),
	Vector3(-0.60, 0.95, 0.28),
	Vector3(-0.32, 0.97, 0.28), Vector3(-0.04, 0.97, 0.28), Vector3(0.24, 0.97, 0.28), Vector3(0.52, 0.97, 0.28),
]
const REACH := 1.7
const VIEW_ACROSS := 24.0
const VIEW_UP := 65.0
const REACH_SLACK := 0.6
## F up, or not heard of (a lost packet), for less than SLACK is no pause; for LET_GO, and the hand is off the key.
const SLACK := 0.2
const LET_GO := 1.0

## The ball: its way to the first piece, and from each to the next (the last to the bell); a fall takes FALL.
const RUN_IN := 0.45
const RUN_STEP := 0.55
const FALL := 0.45
## The tune: the wait before it, between two notes; its length by stage.
const TUNE_IN := 0.35
## And before the one that follows a wrong note.
const AGAIN_IN := 0.9
const NOTE_GAP := 0.6
const NOTES := [3, 4, 5]
const BARS := 4

## The noise is made here before the toy: open floor, where whoever comes to it can stand.
const OUT := 1.3
## How far the player's own noise meter shows a loud noise and a quiet one (metres), and how often winding shows again.
const SHOWN := 16.0
const SHOWN_NOTE := 6.0
const SHOW_EVERY := 0.5

const NEAR := 2
const FAR := 7
## Off the floor's own dangers (a waking toy notices who is nearer than this), and between two toys.
const OFF_RECORDS := 5.0
const APART := 6.0
const NOT_IN: Array[StringName] = [&"lobby", &"party", &"ballpit"]

func kind_name() -> StringName:
	return &"playthings"

func states() -> Array[StringName]:
	return STATES

## [how many stand, how many fill the floor] for a crew of this size.
static func stand(crew: int) -> Array:
	for row: Array in STAND:
		if crew <= int(row[0]):
			return [row[1], row[2]]
	return [STAND[-1][1], STAND[-1][2]]

# --- placement --------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.plan == null or p.place != &"playroom" or p.plan.landing == null:
		return out
	var many := stand(p.crew)
	var spots := spots_in(p)
	_shuffle(spots, p.rng)
	# At least one of each sort, the rest by the seed.
	var sorts: Array = [WINDUP, MARBLE, CHIMES]
	while sorts.size() < int(many[0]):
		sorts.append(p.rng.int_in(0, 2))
	_shuffle(sorts, p.rng)
	var zones := {}
	var stood: Array[Dictionary] = []
	for s: Dictionary in spots:
		if stood.size() >= int(many[0]):
			break
		var at: Vector2 = s["at"]
		if zones.has(s["zone"]) or stood.any(func(o: Dictionary) -> bool:
				return int(o["level"]) == int(s["level"]) and (o["at"] as Vector2).distance_to(at) < APART):
			continue
		zones[s["zone"]] = true
		stood.append(s)
	if p.gap_job:
		_marble_first(p, stood, sorts)
	for i in stood.size():
		out.append(_record(p, int(sorts[i]), stood[i], int(many[1])))
	return out

## MP1: on a floor with the missing piece the toy nearest the lift is a marble run (it changes places with one), so that a crew
## who has never been there soon comes on the track with the gap. The floor has the same toys, in the same places.
static func _marble_first(p: Api.Place, stood: Array[Dictionary], sorts: Array) -> void:
	var near := -1
	var run := -1
	for i in stood.size():
		if near < 0 or p.lift_steps[stood[i]["cell"]] < p.lift_steps[stood[near]["cell"]]:
			near = i
		if int(sorts[i]) == MARBLE:
			run = i
	if near >= 0 and run >= 0 and int(sorts[near]) != MARBLE:
		sorts[run] = sorts[near]
		sorts[near] = MARBLE

static func _shuffle(a: Array, rng: Api.Rng) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.int_in(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp

static func _record(p: Api.Place, sort: int, s: Dictionary, need: int) -> Dictionary:
	var n: Vector2 = s["n"]
	var at: Vector2 = s["at"]
	var rec := {"x": at.x, "y": Move.feet_height(p.plan, int(s["level"]), at.x, at.y), "z": at.y, "level": int(s["level"]),
		"yaw": atan2(n.x, n.y), "state": &"idle", "n": [], "k": {"solid": false, "need": need, "by": ""}}
	var own: Dictionary = rec["k"]
	match sort:
		WINDUP:
			rec["n"] = [WINDUP, 0, 0, 0]
			own["wound"] = 0.0
			own["hands"] = {}
			own["shown"] = -1.0
		MARBLE:
			own["layouts"] = []
			own["starts"] = []
			for i in STAGES:
				var lay := p.rng.int_in(0, 15)
				while (own["layouts"] as Array).has(lay):
					lay = (lay + 1) % 16
				own["layouts"].append(lay)
				var ways := 0
				for j in 4:
					ways |= ((right_way(lay, j) + p.rng.int_in(1, 3)) % 4) << (2 * j)
				own["starts"].append(ways)
			rec["n"] = [MARBLE, 0, own["starts"][0], own["layouts"][0], 4]
		CHIMES:
			own["tunes"] = []
			for i in STAGES:
				own["tunes"].append(_tune(NOTES[i], p.rng))
			own["heard"] = 0
			own["wait"] = TUNE_IN
			rec["n"] = [CHIMES, 0, 0, NOTES[0]]
	return rec

## A tune of `long` bars: never the same bar twice running, so each note is seen to begin.
static func _tune(long: int, rng: Api.Rng) -> Array:
	var out: Array = [rng.int_in(0, BARS - 1)]
	while out.size() < long:
		out.append((int(out[-1]) + rng.int_in(1, BARS - 1)) % BARS)
	return out

## Every spot a toy may stand at: {level, zone, cell, at (its foot's middle on the wall's face), n (out of the wall)}, in cell
## order. `hides` in reach on foot are counted from the cell it stands in.
static func spots_in(p: Api.Place) -> Array:
	var out: Array = []
	var plan := p.plan
	var lay := Playroom.layout_of(plan)
	if lay == null:
		return out
	var w := plan.width
	var nc := w * plan.height
	var cs := float(plan.cell_size)
	var avoid := kept_cells(plan)
	var hides := Playroom.hides(plan, plan.seed)
	var fronts := {}
	for h in hides:
		fronts[h.level * nc + (h.front.y / Playroom.CM) * w + h.front.x / Playroom.CM] = true
	for room in plan.rooms:
		if NOT_IN.has(room.kind) or int(lay.room_zone[room.id]) < 0:
			continue
		for y in range(room.y, room.y + room.h):
			for x in range(room.x, room.x + room.w):
				var c := room.level * nc + y * w + x
				if avoid.has(c) or not Floor.is_walkable(plan, room.level, x, y) or p.lift_steps[c] < 0:
					continue
				for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
					if not _plain_wall(plan, room.level, x, y, d):
						continue
					# The cell before it: the same room, open, and no hide's.
					var f := Vector2i(x, y) - d
					if Floor.room_id_at(plan, room.level, f.x, f.y) != room.id or not Floor.can_step_xy(plan, room.level, x, y, room.level, f.x, f.y) \
							or fronts.has(room.level * nc + f.y * w + f.x):
						continue
					var n := -Vector2(d)
					var at := (Vector2(x, y) + Vector2(0.5, 0.5)) * cs - n * (cs * 0.5 - FACE)
					var mid := at + n * 0.35
					var stood := at + n * OUT
					if not p.clear(room.level, mid.x, mid.y, 0.7) or not p.clear(room.level, stood.x, stood.y, 0.3):
						continue
					if p.taken.any(func(r: Dictionary) -> bool: return int(r["level"]) == room.level and Vector2(float(r["x"]), float(r["z"])).distance_to(at) < OFF_RECORDS):
						continue
					out.append({"level": room.level, "zone": int(lay.room_zone[room.id]), "cell": c, "at": at, "n": n})
	var near := hide_steps(plan, fronts)
	return out.filter(func(s: Dictionary) -> bool: return near[s["cell"]] >= NEAR and near[s["cell"]] <= FAR)

## For every cell, how many cells on foot the nearest hide's front is away (-1: none can be reached).
static func hide_steps(plan: Floor.FloorPlan, fronts: Dictionary) -> PackedInt32Array:
	var adj := Floor.adjacency_of(plan)
	var dist := PackedInt32Array()
	dist.resize(plan.width * plan.height * 2)
	dist.fill(-1)
	var queue := PackedInt32Array()
	for f: int in fronts:
		dist[f] = 0
		queue.append(f)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for k in range(adj.start[c], adj.start[c + 1]):
			if dist[adj.list[k]] < 0:
				dist[adj.list[k]] = dist[c] + 1
				queue.append(adj.list[k])
	return dist

## A side of a cell with nothing but wall to it: no way through, no door.
static func _plain_wall(plan: Floor.FloorPlan, level: int, x: int, y: int, d: Vector2i) -> bool:
	return not Floor.can_step_xy(plan, level, x, y, level, x + d.x, y + d.y) and not Floor.has_door(plan, level, x, y, x + d.x, y + d.y)

## The cells no toy stands in: both cells of every door, the stairs with their foot and head, the squeakers, and the cells
## of every hide and of the floor before it.
static func kept_cells(plan: Floor.FloorPlan) -> Dictionary:
	var out := {}
	var w := plan.width
	var nc := w * plan.height
	for d in plan.doors:
		out[d.level * nc + d.ay * w + d.ax] = true
		out[d.level * nc + d.by * w + d.bx] = true
	for s in plan.stairs:
		for c in Floor.stair_cells(s):
			out[Floor.pos_index(plan, c)] = true
			out[nc + c.y * w + c.x] = true
		out[Floor.pos_index(plan, Floor.stair_bottom(s))] = true
		out[Floor.pos_index(plan, Floor.stair_top(s))] = true
	for k in Playroom.squeakers(plan, plan.seed):
		out[k] = true
	for h in Playroom.hides(plan, plan.seed):
		for v: Vector2i in [h.inside, h.front]:
			out[h.level * nc + (v.y / Playroom.CM) * w + v.x / Playroom.CM] = true
	return out

# --- the marble run's track ---------------------------------------------------------------------------

## Which way piece `j` (0 to 3) stands in a code of four: 0 to 3 quarter turns clockwise as a player sees it.
static func piece(code: int, j: int) -> int:
	return (code >> (2 * j)) & 3

## A piece is a disc with a bent channel that joins two neighbouring sides: unturned the top and the right, and with each
## quarter turn the next two clockwise. The ball comes to a piece from above or from the side the last one is on, and must
## leave it by the other of these: which of the two is the layout's bit. The first and the third piece stand left, the
## others right, so there is always just one way that joins them.
## Sides: 0 up, 1 right, 2 down, 3 left. Returns [in, out].
static func sides(layout: int, j: int) -> Array[int]:
	var across := 1 if j % 2 == 0 else 3
	var out: Array[int] = [0, across]
	if (layout >> j) & 1 == 1:
		out = [across, 2]
	return out

static func right_way(layout: int, j: int) -> int:
	var s := sides(layout, j)
	for way in 4:
		if s.has(way) and s.has((way + 1) % 4):
			return way
	return -1

## The code of a layout's four pieces all standing right.
static func solved(layout: int) -> int:
	var code := 0
	for j in 4:
		code |= right_way(layout, j) << (2 * j)
	return code

## Where a ball dropped now gets to: the first piece that is not right (0 to 3), or 4, the bell.
static func reaches(layout: int, code: int) -> int:
	for j in 4:
		if piece(code, j) != right_way(layout, j):
			return j
	return 4

## How long a ball that gets to `to` is on its way, to where it lands.
static func run_time(to: int) -> float:
	return RUN_IN + RUN_STEP * to + (FALL if to < 4 else 0.0)

# --- what F works -------------------------------------------------------------------------------------

## The things of this toy that can be worked, by number: all of them until it is done, whether or not they do any good now.
static func open_things(rec: Dictionary) -> Array[int]:
	var n: Array = rec["n"]
	if n.size() < 2 or int(n[1]) >= STAGES or gapped(rec):
		return []
	match int(n[0]):
		WINDUP:
			return [KEY]
		MARBLE:
			return [PIECE, PIECE + 1, PIECE + 2, PIECE + 3, LEVER]
	return [LISTEN, BAR, BAR + 1, BAR + 2, BAR + 3]

## MP1: whether one of this marble run's wheels is missing still.
static func gapped(rec: Dictionary) -> bool:
	return (rec["n"] as Array).size() > 5

## MP1: the record of the gap in this toy among the floor's, or {}: it stands exactly where the toy does.
static func gap_of(rec: Dictionary, records: Array) -> Dictionary:
	for r: Dictionary in records:
		if str(r["kind"]) == "track_gap" and int(r["level"]) == int(rec["level"]) and float(r["x"]) == float(rec["x"]) and float(r["z"]) == float(rec["z"]) \
				and str(r["state"]) in ["open", "run", "fitted", "last", "whole"]:
			return r
	return {}

static func thing_at(rec: Dictionary, i: int) -> Vector3:
	return Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"])) + Basis(Vector3.UP, float(rec["yaw"])) * (THINGS[i] as Vector3)

static func _before(rec: Dictionary, at: Vector3, from: Vector3) -> bool:
	return (Basis(Vector3.UP, float(rec["yaw"])).inverse() * (from - at)).z > 0.0

## The thing a player looking from `eye` would work, or -1: of those in reach and view and not behind a wall of `plan`
## (sim/dangers/reach.gd), the one nearest the middle of it. `held`: the one they had last frame, or -1.
static func aimed(rec: Dictionary, eye: Vector3, yaw: float, pitch: float, plan: Floor.FloorPlan, held := -1) -> int:
	var best := -1
	var best_off := INF
	for i in open_things(rec):
		var at := thing_at(rec, i)
		var d := at - eye
		if d.length() > REACH or not _before(rec, at, eye):
			continue
		var across := rad_to_deg(absf(angle_difference(yaw, atan2(-d.x, -d.z))))
		var up := rad_to_deg(absf(atan2(d.y, Vector2(d.x, d.z).length()) - pitch))
		if across > VIEW_ACROSS or up > VIEW_UP or Reach.walled(plan, [], at, eye, i == held):
			continue
		# The pieces stand over one another, so there up and down count as much as across.
		var off := Vector2(across, up if int(rec["n"][0]) == MARBLE else up / 3.0).length()
		if off < best_off:
			best = i
			best_off = off
	return best

## Whether the host takes an ask for thing `i` from this player: it is there, and they are up, before it, in reach
## (REACH_SLACK more than their screen asked) and about facing it, with no wall between.
static func may_work(rec: Dictionary, i: int, w: Api.Who, k: Api.Tick) -> bool:
	if not _by_it(rec, i, w):
		return false
	var at := thing_at(rec, i)
	if absf(angle_difference(w.yaw, atan2(-(at.x - w.body.x), -(at.z - w.body.z)))) > deg_to_rad(75.0):
		return false
	return _before(rec, at, Vector3(w.body.x, at.y, w.body.z)) and not Reach.refused(k, at, w.body)

## Whether they are up and in reach of thing `i`, wherever they look.
static func _by_it(rec: Dictionary, i: int, w: Api.Who) -> bool:
	if not open_things(rec).has(i) or not w.up or w.hidden or w.aboard or w.body == null or w.body.level != int(rec["level"]):
		return false
	var at := thing_at(rec, i)
	return Vector2(at.x - w.body.x, at.z - w.body.z).length() <= REACH + REACH_SLACK

# --- the rules ------------------------------------------------------------------------------------------

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	if not bool(own["solid"]):
		var b := box_of(rec)
		own["solid"] = ask.solid(rec, 0, int(rec["level"]), b.position.x, b.position.y, b.end.x, b.end.y)
		if int(rec["n"][0]) == MARBLE and not gap_of(rec, k.records).is_empty():
			rec["n"][2] = solved(int(rec["n"][3]))
			(rec["n"] as Array).append(1)
	if gapped(rec):
		var gap := gap_of(rec, k.records)
		if str(gap["state"]) == "whole":
			(rec["n"] as Array).resize(5)
			_stage(rec, str(gap["k"]["by"]), k, ask)
			_next_track(rec)
		return
	for w in k.players:
		if not k.counting and w.press >= 0 and may_work(rec, w.press, w, k):
			_press(rec, w, k, ask)
	match int(rec["n"][0]):
		WINDUP:
			_wind(rec, k, ask)
		MARBLE:
			_roll(rec, k, ask)
		CHIMES:
			_sound(rec, k, ask)

## The toy's foot on the ground (x and z).
static func box_of(rec: Dictionary) -> Rect2:
	var size: Vector3 = SIZE[int(rec["n"][0])]
	var n := Vector2(roundf(sin(float(rec["yaw"]))), roundf(cos(float(rec["yaw"]))))
	var half := Vector2(-n.y, n.x).abs() * size.x * 0.5
	var at := Vector2(float(rec["x"]), float(rec["z"]))
	return Rect2(at - half, Vector2.ZERO).expand(at + half + n * size.z).abs()

## The open floor before it, where its noise is heard from.
static func before(rec: Dictionary) -> Move.Body:
	var yaw := float(rec["yaw"])
	return Move.Body.make(float(rec["x"]) + sin(yaw) * OUT, float(rec["z"]) + cos(yaw) * OUT, int(rec["level"]), float(rec["y"]))

static func _num(k: Api.Tick, name: String, fallback: float) -> float:
	return Settings.f(k.tuning, StringName("danger.playthings." + name), fallback)

## A loud noise of `share` (in 100) of the bar by `by`.
static func _loud(rec: Dictionary, k: Api.Tick, ask: Api.Asks, by: String, share: float, shown := SHOWN) -> void:
	ask.work(rec, before(rec), by, share / 100.0, shown)

func _press(rec: Dictionary, w: Api.Who, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var n: Array = rec["n"]
	var state := StringName(rec["state"])
	if w.press == KEY:
		own["hands"][w.id] = k.t
	elif w.press == LEVER:
		if state == &"idle":
			n[4] = reaches(int(n[3]), int(n[2]))
			own["by"] = w.id
			ask.set_state(rec, &"run")
			ask.cue(rec, &"lever", before(rec))
	elif w.press < LEVER:
		# While the ball runs the pieces hold still: what it does is as they stood when it was dropped.
		if state == &"idle":
			var j := w.press - PIECE
			n[2] = (int(n[2]) & ~(3 << (2 * j))) | (((piece(int(n[2]), j) + 1) % 4) << (2 * j))
			ask.cue(rec, &"turn", before(rec))
	elif w.press == LISTEN:
		n[2] = 0
		_play_tune(rec, w.id, TUNE_IN, ask)
	else:
		_strike(rec, w.press - BAR, w.id, k, ask)

## The toy plays its stage's tune by itself, from its first note, after `wait`.
func _play_tune(rec: Dictionary, by: String, wait: float, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	own["heard"] = 0
	own["wait"] = wait
	own["by"] = by
	ask.set_state(rec, &"idle")
	ask.set_state(rec, &"tune")

## The hands on the wind-up's key: while one turns it, it winds. Looking away, a gap in what the host hears and a count
## only stop it; a hand is off the key when F has been up for LET_GO, or they went away.
func _wind(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var own: Dictionary = rec["k"]
	var n: Array = rec["n"]
	var by := ""
	for w in k.players:
		if own["hands"].has(w.id):
			if w.use:
				own["hands"][w.id] = k.t
			var gone := k.t - float(own["hands"][w.id])
			if not _by_it(rec, KEY, w) or gone > LET_GO + 1e-9:
				own["hands"].erase(w.id)
			elif by == "" and not k.counting and gone <= SLACK + 1e-9 and may_work(rec, KEY, w, k):
				by = w.id
	for id: String in (own["hands"] as Dictionary).keys():
		if k.who(id) == null:
			own["hands"].erase(id)
	n[3] = 0 if by == "" else 1
	if by == "":
		own["shown"] = -1.0
		return
	var long := _num(k, "stage", STAGE)
	own["wound"] = float(own["wound"]) + k.dt
	var again := k.t - float(own["shown"]) >= SHOW_EVERY - 1e-9
	if again:
		own["shown"] = k.t
	_loud(rec, k, ask, by, 100.0 * k.dt / _num(k, "wind", WIND), SHOWN if again else 0.0)
	if float(own["wound"]) >= long - 1e-9:
		own["wound"] = 0.0
		_stage(rec, by, k, ask)
		if int(n[1]) >= STAGES:
			own["hands"] = {}
			n[3] = 0
	n[2] = clampi(int(100.0 * float(own["wound"]) / long), 0, 99)

## The ball on its way: it lands with a clatter, or on the bell.
func _roll(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	if StringName(rec["state"]) != &"run" or k.t - float(rec["since"]) < run_time(int(n[4])) - 1e-9:
		return
	var by := str(rec["k"]["by"])
	ask.set_state(rec, &"idle")
	ask.cue(rec, &"bell" if int(n[4]) == 4 else &"clatter", before(rec))
	_loud(rec, k, ask, by, _num(k, "drop", DROP))
	if int(n[4]) == 4:
		_stage(rec, by, k, ask)
		_next_track(rec)

## The next stage's track, every wheel of it wrong.
static func _next_track(rec: Dictionary) -> void:
	var n: Array = rec["n"]
	if int(n[1]) < STAGES:
		n[2] = int(rec["k"]["starts"][int(n[1])])
		n[3] = int(rec["k"]["layouts"][int(n[1])])

## The tune playing by itself, a note at a time.
func _sound(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	if StringName(rec["state"]) != &"tune":
		return
	if k.counting:
		ask.set_state(rec, &"idle")
		return
	var own: Dictionary = rec["k"]
	var tune: Array = own["tunes"][int(rec["n"][1])]
	var i := int(own["heard"])
	if k.t - float(rec["since"]) < float(own["wait"]) + NOTE_GAP * i - 1e-9:
		return
	if i >= tune.size():
		ask.set_state(rec, &"idle")
		return
	own["heard"] = i + 1
	ask.cue(rec, StringName("note%d" % int(tune[i])), before(rec))
	ask.work(rec, before(rec), str(own["by"]), _num(k, "tune", TUNE) / 100.0, SHOWN_NOTE, 0.5)

## Bar `b` struck by a hand: the tune's next note, or not. It stops the tune if that is still playing.
func _strike(rec: Dictionary, b: int, by: String, k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	var tune: Array = rec["k"]["tunes"][int(n[1])]
	ask.set_state(rec, &"idle")
	ask.cue(rec, StringName("note%d" % b), before(rec))
	if int(tune[int(n[2])]) != b:
		n[2] = 0
		ask.cue(rec, &"wrong", before(rec))
		_loud(rec, k, ask, by, _num(k, "wrong", WRONG))
		_play_tune(rec, by, AGAIN_IN, ask)
		return
	ask.work(rec, before(rec), by, _num(k, "note", NOTE) / 100.0, SHOWN_NOTE, 0.5)
	n[2] = int(n[2]) + 1
	if int(n[2]) >= tune.size():
		n[2] = 0
		_stage(rec, by, k, ask)
		n[3] = NOTES[mini(int(n[1]), STAGES - 1)]

## A stage is finished: it pays, and the next begins, or the toy is done.
func _stage(rec: Dictionary, by: String, _k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	ask.earn(rec, by, int(rec["k"]["need"]) * STAGES, int(n[1]))
	n[1] = int(n[1]) + 1
	ask.cue(rec, &"stage" if int(n[1]) < STAGES else &"done", before(rec))
	if int(n[1]) >= STAGES:
		ask.set_state(rec, &"done")

## The test channel's `dangerstate`: done, or idle again from the first stage.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	if state == &"done":
		rec["n"][1] = STAGES
	elif state == &"idle" and not gapped(rec):
		rec["n"][1] = 0
		rec["n"][2] = int(rec["k"]["starts"][0]) if int(rec["n"][0]) == MARBLE else 0
		if int(rec["n"][0]) == MARBLE:
			rec["n"][3] = int(rec["k"]["layouts"][0])
			rec["n"][4] = 4
	else:
		return
	ask.set_state(rec, state)
