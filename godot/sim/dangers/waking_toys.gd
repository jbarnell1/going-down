# Toys that wake (DG3, the Playroom only; passive). Sleepy battery toys sitting on the play floor against a wall.
#
# The rules, exactly (every number a live setting, danger.waking_toys.*):
#   asleep   nobody near. Silent; its eyes are shut (a faint glow in the slits, seen in the dark).
#   aware    while anyone on their feet and out of a hide is within `notice` (4.5 m, same level, straight line). It
#            snores. Costs nothing: it is the warning.
#   waking   starts on the tick a player on their feet, out of a hide, within `trigger` (1.5 m, same level, on the toy's
#            side of every wall), moved at a walk or a sprint. That player is a waker; anyone who does the same while it
#            wakes is a waker too. It yawns for `wake` (1.5 s).
#   then     if every waker was still or creeping for the whole last `freeze` (0.7 s) of the yawn, it mumbles and goes
#            back to asleep (the cue &"mumble"). Otherwise:
#   singing  for `song` (4 s). At its first tick, ONE noise of `loud` metres at the toy (30 m: as far as its song is
#            heard), blamed on the first waker still walking inside the freeze window (never on one who froze): on
#            this floor one lump of the Minder's anger (the floor's own minder.anger_noise), as any other noise.
#            If the song starts in a count's search, the Minder hears it as a lure too (the base's ask.lure, when the
#            base has it): within `loud` of the toy on its level it walks there at its search speed and sweeps, by its
#            own rule, giving up after `lure` (20 s). In the 6 s, the time to hide and outside a count it is not heard.
#   spent    for `rest` (20 s): it cannot wake. Then asleep.
# Only players wake toys, never the Minder or another toy; a creep never wakes one; a downed crawler, anyone in a hide,
# in the car or pinned is not counted. It never takes anyone down, holds or moves anyone, and is not solid: the only
# thing it can cost is noise.
#
# Records, one per toy: n = [colourway 0..2, wakers 0..8, sign 0/1 (the company's printed note on the wall behind the
# floor's first toy, when it sits in a room)]; k = {cx, cy, wakers: [ids], moved: {id: host time of their
# last walking or sprinting tick while it woke}, forced: bool}. Screens draw from state, since and n only.
#
# Placement, from this kind's own generator only, up to `count` toys (fewer when fewer fit):
#   - room toys against a wall of a toddler corner, den, deck, nook or cloakroom, 0.3 m off the wall at a cell's
#     middle, facing into the room; walkway toys on walkway cells at least half the farthest walking distance from the
#     landing, on a segment with no squeaker;
#   - never in the lobby or within `from` (in 100 of the farthest walk) of the landing; never with the trigger circle
#     touching a door's cell on either side, a stair (its cells, its foot, its head and stub), a junction, or any of the
#     base's keep-clear discs (the lift, every doorway's approach, every hide's spots, the party table and its seats);
#     never on or beside a squeaker; at least `apart` metres from every other toy and other kinds' records;
#   - never with its cell's middle (where the Minder sweeps when a song lures it) within `minder.instr_reach` (4 m) of a
#     hide's inside spot, so a song never brings the Minder's search right up to a hide on demand;
#   - the quiet way: the walkway segments with no squeaker and no toy still make one walkway with no bridge (the
#     Playroom's own rule for squeakers), and inside a room the cells outside every squeaker and trigger circle still
#     join every door of the room. Creeping passes anywhere anyway.
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Playroom = preload("res://sim/playroom.gd")
const Annex = preload("res://sim/annex.gd")

const ASLEEP := &"asleep"
const AWARE := &"aware"
const WAKING := &"waking"
const SINGING := &"singing"
const SPENT := &"spent"

# The live settings' today values (sim/settings.gd rows danger.waking_toys.*).
const NOTICE := 4.5
const TRIGGER := 1.5
const WAKE := 1.5
const FREEZE := 0.7
const SONG := 4.0
const REST := 20.0
const LOUD := 30.0
const COUNT := 10
const APART := 6.0
const FROM := 30.0
const LURE := 20.0
## The yawn is never shorter than this (the sound comes a full second before any cost), and the freeze always leaves
## this much of the yawn to hear before it starts.
const WAKE_MIN := 1.0
const FREEZE_GAP := 0.3

const ROOMS: Array[StringName] = [&"toddler", &"den", &"deck", &"nook", &"cloak"]
## How far off the wall's line a room toy sits (m): 0.3 m off the wall at the cell's middle.
const OFF_WALL := 0.3
const COLOURWAYS := 3
## The toy's own footprint against the base's keep-clear discs (m).
const CLEAR_R := 0.5
const EPS := 1e-6
## The fallback for the floor's minder.instr_reach (m): how near a hide a search counts as close (read by name).
const HIDE_REACH := 4.0

func kind_name() -> StringName:
	return &"waking_toys"

func states() -> Array[StringName]:
	return [ASLEEP, AWARE, WAKING, SINGING, SPENT]

static func setting(tuning: Settings.Values, name: String, fallback: float) -> float:
	return Settings.f(tuning, StringName("danger.waking_toys." + name), fallback)

## How near a hide's inside spot a lured search may not end: the floor's own minder.instr_reach, read by name.
static func hide_reach(tuning: Settings.Values) -> float:
	return Settings.f(tuning, &"minder.instr_reach", HIDE_REACH)

## The yawn's length and the freeze, held to their floors (the yawn at least WAKE_MIN; the freeze inside the yawn).
static func wake_time(tuning: Settings.Values) -> float:
	return maxf(setting(tuning, "wake", WAKE), WAKE_MIN)

static func freeze_time(tuning: Settings.Values) -> float:
	return clampf(setting(tuning, "freeze", FREEZE), 0.0, wake_time(tuning) - FREEZE_GAP)

# --- placement -------------------------------------------------------------------------------------------------------

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan := p.plan
	if plan == null or p.place != &"playroom" or plan.landing == null:
		return out
	var lay := Playroom.layout_of(plan)
	if lay == null:
		return out
	var want := roundi(setting(p.tuning, "count", COUNT))
	var trigger := setting(p.tuning, "trigger", TRIGGER)
	var apart := setting(p.tuning, "apart", APART)
	var from := setting(p.tuning, "from", FROM)
	if want <= 0:
		return out
	var w := plan.width
	var nc := w * plan.height
	var far := 0
	for d in p.lift_steps:
		far = maxi(far, d)
	# Cells a trigger circle may not touch: doors' cells, stairs (cells, foot, head and stub), junctions.
	var avoid := {}
	for d in plan.doors:
		avoid[d.level * nc + d.ay * w + d.ax] = true
		avoid[d.level * nc + d.by * w + d.bx] = true
	for s in plan.stairs:
		for c in Floor.stair_cells(s):
			avoid[Floor.pos_index(plan, c)] = true
		avoid[Floor.pos_index(plan, Floor.stair_bottom(s))] = true
		var top := Floor.stair_top(s)
		for i in 3:
			var tx := top.x + Floor.dir_dx(s.dir) * i
			var ty := top.y + Floor.dir_dy(s.dir) * i
			if Floor.in_bounds(plan, tx, ty):
				avoid[nc + ty * w + tx] = true
	var lat := lay.lat
	for level in 2:
		for j in lat.n + 1:
			for i in lat.n + 1:
				avoid[level * nc + (lat.y0 + Playroom.PITCH * j) * w + lat.x0 + Playroom.PITCH * i] = true
	var hide_spots: Array[Vector3] = []
	var insides: Array[Vector3] = []
	for h in Playroom.hides(plan, plan.seed):
		insides.append(Vector3(h.inside.x / 100.0, h.level, h.inside.y / 100.0))
		hide_spots.append(Vector3(h.inside.x / 100.0, h.level, h.inside.y / 100.0))
		hide_spots.append(Vector3(h.front.x / 100.0, h.level, h.front.y / 100.0))
	for st in Playroom.seats(plan):
		hide_spots.append(Vector3(st.at.x / 100.0, st.level, st.at.y / 100.0))
	var squeak := {}
	# The squeakers the game uses (sim/seek.gd: from the plan's own seed).
	for k in Playroom.squeakers(plan, plan.seed):
		squeak[k] = true
	# Walkway segments: which cell is on which, and which are quiet (no squeaker).
	var seg_of := {}
	var quiet: Array[PackedByteArray] = [lay.present[0].duplicate(), lay.present[1].duplicate()]
	for level in 2:
		for s in lat.count:
			if lay.present[level][s] == 0:
				continue
			for cell in lat.cells(s):
				var k := level * nc + cell.y * w + cell.x
				seg_of[k] = s
				if squeak.has(k):
					quiet[level][s] = 0
	# Candidates: [pos_index, x, z, yaw], in cell order, then a seeded shuffle.
	var cand: Array = []
	var walk_cand: Array = []
	for level in 2:
		for y in plan.height:
			for x in w:
				if not Floor.is_walkable(plan, level, x, y):
					continue
				var idx := level * nc + y * w + x
				if idx >= p.lift_steps.size() or p.lift_steps[idx] < 0 or float(p.lift_steps[idx]) * 100.0 < from * float(far):
					continue
				if avoid.has(idx) or _squeak_near(plan, squeak, level, x, y):
					continue
				var rid := Floor.room_id_at(plan, level, x, y)
				var walls := _walls(plan, level, x, y)
				if rid >= 0:
					if not ROOMS.has(plan.rooms[rid].kind) or walls.is_empty():
						continue
				elif not seg_of.has(idx) or p.lift_steps[idx] * 2 < far:
					continue
				for d: Vector2i in walls if not walls.is_empty() else [Vector2i.ZERO]:
					var off := float(plan.cell_size) * 0.5 - OFF_WALL
					var px := (x + 0.5) * plan.cell_size + d.x * off
					var pz := (y + 0.5) * plan.cell_size + d.y * off
					# Facing away from the wall, into the room (yaw 0 faces -z).
					var yaw := atan2(float(d.x), float(d.y)) if d != Vector2i.ZERO else 0.0
					(cand if rid >= 0 else walk_cand).append([idx, px, pz, yaw])
	# Seeded shuffles; walkway toys are tried first, up to a third of the count, then room toys, then any walkway
	# toys left (so most toys gather in the rooms, and some lie on the walkways).
	var rng := p.rng
	_shuffle(walk_cand, rng)
	_shuffle(cand, rng)
	var walk_cap := want / 3
	var order: Array = walk_cand.duplicate()
	order.append_array(cand)
	order.append_array(walk_cand)
	var walk_placed := 0
	var covered := {}  # pos_index -> true: room cells inside a placed toy's trigger circle
	var signed := false
	for oi in order.size():
		var c: Array = order[oi]
		if out.size() >= want:
			break
		var idx: int = c[0]
		var on_walk := Floor.room_id_at(plan, int(idx / nc), (idx % nc) % w, (idx % nc) / w) < 0
		# The first pass over the walkway stops at its share; the last pass takes what is left.
		if on_walk and oi < walk_cand.size() and walk_placed >= walk_cap:
			continue
		var pos := Floor.pos_from_index(plan, idx)
		var x: float = c[1]
		var z: float = c[2]
		# The toy itself off every keep-clear disc; its trigger circle off every hide's spots (and, below, off every
		# door's cells, stair and junction).
		if not p.clear(pos.level, x, z, CLEAR_R) or _near_hide(hide_spots, pos.level, x, z, trigger):
			continue
		# Where a lured Minder sweeps (the toy's cell middle) stays out of a hide's close-search reach.
		if _near_hide(insides, pos.level, (pos.x + 0.5) * plan.cell_size, (pos.y + 0.5) * plan.cell_size, hide_reach(p.tuning)):
			continue
		if _too_close(out, pos.level, x, z, apart) or _too_close(p.taken, pos.level, x, z, apart):
			continue
		var touch := touched(plan, pos.level, x, z, trigger)
		var bad := false
		for k in touch:
			if avoid.has(k):
				bad = true
				break
		if bad:
			continue
		var rid := Floor.room_id_at(plan, pos.level, pos.x, pos.y)
		if rid >= 0:
			var room := plan.rooms[rid]
			var trial := covered.duplicate()
			for k in touch:
				if Floor.room_id_at(plan, pos.level, k % w, (k % nc) / w) == rid:
					trial[k] = true
			if not _room_doors_joined(plan, room, trial, squeak):
				continue
			covered = trial
		else:
			var s: int = seg_of[idx]
			if quiet[pos.level][s] == 0:
				continue
			var tq := quiet[pos.level].duplicate()
			tq[s] = 0
			if not Annex._sound(lat, tq, true):
				continue
			quiet[pos.level] = tq
		var colour := rng.int_in(0, COLOURWAYS - 1)
		out.append({"x": x, "y": Move.feet_height(plan, pos.level, x, z), "z": z, "level": pos.level, "yaw": float(c[3]),
			"state": ASLEEP, "n": [colour, 0, 1 if rid >= 0 and not signed else 0], "k": {"cx": pos.x, "cy": pos.y, "wakers": [], "moved": {}, "forced": false}})
		signed = signed or rid >= 0
		if rid < 0:
			walk_placed += 1
	return out

## A seeded shuffle in place (Fisher-Yates, from this kind's generator).
static func _shuffle(a: Array, rng: Api.Rng) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.int_in(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp

## The walled sides of a cell (no step and no door that way), in N, E, S, W order.
static func _walls(plan: Floor.FloorPlan, level: int, x: int, y: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if not Floor.can_step_xy(plan, level, x, y, level, x + d.x, y + d.y) \
				and not Floor.has_door(plan, level, x, y, x + d.x, y + d.y):
			out.append(d)
	return out

## The cells (pos_index) of `level` whose square a circle of radius r at (x, z) touches.
static func touched(plan: Floor.FloorPlan, level: int, x: float, z: float, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var s := float(plan.cell_size)
	var nc := plan.width * plan.height
	for cy in range(int(floor((z - r) / s)), int(floor((z + r) / s)) + 1):
		for cx in range(int(floor((x - r) / s)), int(floor((x + r) / s)) + 1):
			if not Floor.in_bounds(plan, cx, cy):
				continue
			var nx := clampf(x, cx * s, (cx + 1) * s)
			var nz := clampf(z, cy * s, (cy + 1) * s)
			if (nx - x) * (nx - x) + (nz - z) * (nz - z) < r * r:
				out.append(level * nc + cy * plan.width + cx)
	return out

## Whether a squeaker tile is on this cell or any of the eight around it.
static func _squeak_near(plan: Floor.FloorPlan, squeak: Dictionary, level: int, x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if Floor.in_bounds(plan, x + dx, y + dy) and squeak.has(level * plan.width * plan.height + (y + dy) * plan.width + x + dx):
				return true
	return false

## Whether a hide's inside or front spot (or a party-table seat) is within r.
static func _near_hide(spots: Array[Vector3], level: int, x: float, z: float, r: float) -> bool:
	for sp in spots:
		if int(sp.y) == level and Vector2(sp.x - x, sp.z - z).length() < r:
			return true
	return false

static func _too_close(recs: Array[Dictionary], level: int, x: float, z: float, gap: float) -> bool:
	for r in recs:
		if int(r["level"]) != level:
			continue
		var dx := x - float(r["x"])
		var dz := z - float(r["z"])
		if dx * dx + dz * dz < gap * gap:
			return true
	return false

## Whether a room's cells outside `loud` (pos_index -> true) and its squeakers still join every door's cell in the room.
static func _room_doors_joined(plan: Floor.FloorPlan, room: Floor.Room, loud: Dictionary, squeak: Dictionary) -> bool:
	var w := plan.width
	var base := room.level * w * plan.height
	var doors: Array[int] = []
	for d in plan.doors:
		if d.level != room.level:
			continue
		for c: Vector2i in [Vector2i(d.ax, d.ay), Vector2i(d.bx, d.by)]:
			if c.x >= room.x and c.y >= room.y and c.x < room.x + room.w and c.y < room.y + room.h:
				doors.append(base + c.y * w + c.x)
	if doors.is_empty():
		return true
	var seen := {doors[0]: true}
	var stack: Array[int] = [doors[0]]
	while not stack.is_empty():
		var i: int = stack.pop_back()
		var x := (i - base) % w
		var y := (i - base) / w
		for st in Floor.STEPS:
			var nx: int = x + st.x
			var ny: int = y + st.y
			if nx < room.x or ny < room.y or nx >= room.x + room.w or ny >= room.y + room.h:
				continue
			var ni := base + ny * w + nx
			if seen.has(ni) or loud.has(ni) or squeak.has(ni) or not Floor.can_step_xy(plan, room.level, x, y, room.level, nx, ny):
				continue
			seen[ni] = true
			stack.append(ni)
	for d in doors:
		if not seen.has(d):
			return false
	return true

# --- each tick ---------------------------------------------------------------------------------------------------------

## Whether a player counts at all: on their feet, out of every hide, off the car, not pinned.
static func counts(w: Api.Who) -> bool:
	return w.up and not w.hidden and not w.aboard and not w.pinned and w.body != null

## A walk or a sprint this tick (a creep or standing still never wakes a toy).
static func moving(w: Api.Who) -> bool:
	return w.speed == &"walk" or w.speed == &"sprint"

## Whether a player standing in cell (px, py) is on the toy's side of every wall: the toy's own cell, a cell a walker
## steps to from it, or a diagonal cell reached by two such steps.
static func same_side(plan: Floor.FloorPlan, level: int, cx: int, cy: int, px: int, py: int) -> bool:
	if plan == null:
		return true
	var dx := px - cx
	var dy := py - cy
	if dx == 0 and dy == 0:
		return true
	if absi(dx) > 1 or absi(dy) > 1:
		return false
	if absi(dx) + absi(dy) == 1:
		return Floor.can_step_xy(plan, level, cx, cy, level, px, py)
	return (Floor.can_step_xy(plan, level, cx, cy, level, cx + dx, cy) and Floor.can_step_xy(plan, level, cx + dx, cy, level, px, py)) \
		or (Floor.can_step_xy(plan, level, cx, cy, level, cx, cy + dy) and Floor.can_step_xy(plan, level, cx, cy + dy, level, px, py))

## Whether this player, this tick, is close enough and moving to wake the toy.
static func wakes(rec: Dictionary, w: Api.Who, plan: Floor.FloorPlan, trigger: float) -> bool:
	if not counts(w) or not moving(w) or w.body.level != int(rec["level"]):
		return false
	if Vector2(w.body.x - float(rec["x"]), w.body.z - float(rec["z"])).length() > trigger:
		return false
	var kk: Dictionary = rec["k"]
	return w.cell == null or same_side(plan, int(rec["level"]), int(kk["cx"]), int(kk["cy"]), w.cell.x, w.cell.y)

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var state := StringName(rec["state"])
	var since := float(rec["since"])
	var tun := k.tuning
	var kk: Dictionary = rec["k"]
	var n: Array = rec["n"]
	var trigger := setting(tun, "trigger", TRIGGER)
	match state:
		WAKING:
			var wakers: Array = kk["wakers"]
			var moved: Dictionary = kk["moved"]
			for w in k.players:
				if wakes(rec, w, k.plan, trigger) and not wakers.has(w.id):
					wakers.append(w.id)
				if wakers.has(w.id) and counts(w) and moving(w):
					moved[w.id] = k.t
			n[1] = wakers.size()
			if k.t - since < wake_time(tun) - EPS:
				return
			var end := since + wake_time(tun)
			var sing := bool(kk.get("forced", false))
			for id: String in wakers:
				if moved.has(id) and float(moved[id]) > end - freeze_time(tun) + EPS:
					sing = true
			if sing:
				ask.set_state(rec, SINGING)
				ask.noise(rec, _body(rec), setting(tun, "loud", LOUD), blame(kk, end - freeze_time(tun)))
				# The gift: a song in a count's search draws the Minder to look here (the base decides when it is heard).
				if ask.has_method(&"lure"):
					ask.call(&"lure", rec, _body(rec), setting(tun, "loud", LOUD), setting(tun, "lure", LURE))
			else:
				ask.cue(rec, &"mumble", _body(rec))
				_sleep(rec, n, kk)
				ask.set_state(rec, ASLEEP)
			return
		SINGING:
			if k.t - since >= setting(tun, "song", SONG) - EPS:
				ask.set_state(rec, SPENT)
			return
		SPENT:
			if k.t - since >= setting(tun, "rest", REST) - EPS:
				_sleep(rec, n, kk)
				ask.set_state(rec, ASLEEP)
			return
	# Asleep or aware: does anyone wake it, and is anyone near?
	var notice := setting(tun, "notice", NOTICE)
	var near := false
	var wakers2: Array = []
	for w in k.players:
		if not counts(w) or w.body.level != int(rec["level"]):
			continue
		if Vector2(w.body.x - float(rec["x"]), w.body.z - float(rec["z"])).length() <= notice:
			near = true
		if wakes(rec, w, k.plan, trigger):
			wakers2.append(w.id)
	if not wakers2.is_empty():
		kk["wakers"] = wakers2
		var moved2 := {}
		for id: String in wakers2:
			moved2[id] = k.t
		kk["moved"] = moved2
		kk["forced"] = false
		n[1] = wakers2.size()
		ask.set_state(rec, WAKING)
		return
	ask.set_state(rec, AWARE if near else ASLEEP)

## Who the song is blamed on: the first waker, in waking order, who was still walking or sprinting inside the freeze
## window (after `from`, host time): never a waker who froze in time. Only a forced song with nobody moving falls
## back to the first waker (or nobody: the base then names the nearest player on their feet).
static func blame(kk: Dictionary, from: float) -> String:
	var wakers: Array = kk["wakers"]
	var moved: Dictionary = kk["moved"]
	for id: String in wakers:
		if moved.has(id) and float(moved[id]) > from + EPS:
			return id
	return String(wakers[0]) if not wakers.is_empty() else ""

static func _sleep(rec: Dictionary, n: Array, kk: Dictionary) -> void:
	kk["wakers"] = []
	kk["moved"] = {}
	kk["forced"] = false
	n[1] = 0

## The test channel: `waking` starts a yawn that ends asleep unless a waker keeps moving; `singing` starts a yawn that
## always ends in the song (so the song's noise is always the rules', blamed on nobody: the base gives it to the nearest
## player on their feet). The rest are set as asked.
func force(rec: Dictionary, state: StringName, _k: Api.Tick, ask: Api.Asks) -> void:
	var kk: Dictionary = rec["k"]
	var n: Array = rec["n"]
	if state == SINGING or state == WAKING:
		_sleep(rec, n, kk)
		kk["forced"] = state == SINGING
		if StringName(rec["state"]) == WAKING:
			ask.set_state(rec, ASLEEP)
		ask.set_state(rec, WAKING)
		return
	if state == ASLEEP or state == SPENT or state == AWARE:
		_sleep(rec, n, kk)
	ask.set_state(rec, state)

static func _body(rec: Dictionary) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))
