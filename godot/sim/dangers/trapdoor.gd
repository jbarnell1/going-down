# Dangers (DG8): the trapdoor, an active danger on the upper storey of the Clinic and the Annex (the Playroom is left
# out for now: its soft-play dressing can stand on the patch; the view keeps its Playroom looks, unreached).
# One 2 m cell of upper floor is rotten: a draught breathes up through it (the screens play it within hiss_r).
# A strike is an up player stepping onto it at a walk or a sprint (once per step on), or a second up player standing
# on it while another is (each time the count on it rises above one). Creeping onto it alone is never a strike.
#   intact  -> the first strike: cracked, a loud crack (a noise blamed on the striker). Nobody falls.
#   cracked -> the strike that brings the count to `strikes`: it opens under everyone standing on it. Each one hangs on
#              the edge they stepped on from (ask.ledge, the run's own down, `lip` seconds); a crewmate holding F beside
#              them pulls them up (the run's own heal); nobody does and they drop to the floor below, out by the run's
#              own rule with their tape there. The cell becomes solid for the rest of the floor.
#              Refused (it would leave nobody of the crew up): it holds, with a groan, a stumble and a loud noise, and
#              the strike does not count. So a lone player never falls.
#   open    -> while somebody hangs. When nobody does: hole.
#   hole    -> solid, nothing more.
# Placed from the kind's own generator on an upper room cell with no doorway on its edges, a walkable cell under it,
# away from stairs, the lift and everything the base keeps clear, and never where its loss would cut a room or the
# floor in two. Everything a screen shows comes from the record's state, `since` and `n` = [strikes so far, players
# hanging, hiss reach (m), and while open: the pull under way (host time it began, host time it ends; -1 none), and
# the x, z of the one being pulled (their pinned body, so a screen knows which hanging figure rises)].
extends "res://sim/dangers/kind.gd"

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Settings = preload("res://sim/settings.gd")
const Furniture = preload("res://sim/furniture.gd")

## Live settings' fallbacks (the rows' "today" in sim/settings.gd).
const COUNT := 1
const MIN_STEPS := 6
const STRIKES := 2
## The fewest strikes a host may set: at 1 there would be no crack before it gives way.
const STRIKES_MIN := 2
const HISS_R := 8.0
const CRACK_LOUD := 6.0
const OPEN_LOUD := 14.0
const LIP := 10.0
## Seconds after it cracks in which further steps only make it creak (the crew walking close behind the one who
## cracked it hear it and get off); never under GRACE_MIN.
const CRACK_GRACE := 1.5
const GRACE_MIN := 1.0
## The lip is never shorter than the pull (heal.time) plus this, so a friend always has time to reach them.
const LIP_OVER_PULL := 2.0
## Further players hanging from the same edge hang this far apart along it (metres), in turn: 0, +, -.
const HANG_APART := 0.55
## A pulled-up player stands this far to one side of straight back from where they hung, clear of the friend who
## pulled them (who stands straight back, in reach).
const STAND_ASIDE := 0.75
const FAILSAFE_HOLD := 1.0
## The one who cracks it is held this long as the floor dips under them (their screen dips with it, where the base
## eases a lurch): the free lesson felt as well as heard.
const CRACK_HOLD := 0.3

## Room kinds of the upper storey a trapdoor may lie in (wards and exam rooms, the Annex's cubicles and meeting
## rooms, the Playroom's netted decks). Never an atrium, lobby, closet, store, crawl den or nook.
const ROOMS: Array[StringName] = [&"ward", &"exam", &"cubicles", &"meeting", &"deck"]
## Disc kept clear round the cell's middle (metres): no doorway approach, hide, prompt spot, quota thing or mark.
const CLEAR_R := 1.6
## Disc kept clear round the landing spot on the floor below (metres).
const FALL_CLEAR_R := 1.2
## Least distance from another kind's record, and between two trapdoors (metres).
const SPACING := 6.0
## No trapdoor within this many cells (either way) of a stair's top end.
const STAIR_GAP := 2
## The Clinic only: in the nearer part of the upper storey (walking distance from the lift under this share of the
## way from its nearest to its farthest upper cell), the cleaner, better-lit end of a storey that is all far from
## the lift (the dressing's own measure would leave no upper cell at all on most floors).
const CLEAN_SHARE := 0.5
## Where a hanging player is held: their body this far inside the cell's edge (in the hole, chest to the lip), feet
## this far under the upper floor, so that a downed player's eye (client/eye_height.gd DOWN, 0.45 m) is just over the
## floor: their own camera looks out across the floor from the lip. (The hanging figure others see is the kind's view's.)
const AT_IN := 0.2
const HANG_DROP := 0.3
## Where a pulled-up player stands: this far back from the edge, on the upper floor.
const STAND_BACK := 0.6
## Standing on a cracked panel creaks this often (seconds).
const CREAK_EVERY := 2.0
## The players' body radius (net/session.gd), for settling the fall spot clear of furniture.
const BODY_R := 0.3
## The solid's key (ask.solid).
const SOLID_KEY := 1

## Unit steps out of a cell, by side: 0 north (z-), 1 east (x+), 2 south (z+), 3 west (x-).
const SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

func kind_name() -> StringName:
	return &"trapdoor"

func states() -> Array[StringName]:
	return [&"intact", &"cracked", &"open", &"hole"]

# ---------------------------------------------------------------------------------------------
# Placement.

func place(p: Api.Place) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if p.plan == null or not (p.place in [&"clinic", &"annex"]):
		return out
	var want := Settings.i(p.tuning, &"danger.trapdoor.count", COUNT)
	if want <= 0:
		return out
	var cands := candidates(p)
	if cands.is_empty() and p.place == &"clinic":
		# A Clinic whose nearer upper end has no room for one: anywhere upstairs that passes the rest.
		cands = candidates(p, 2.0)
	# The generator orders the candidates; the expensive checks run only until enough are found.
	for i in range(cands.size() - 1, 0, -1):
		var j := p.rng.int_in(0, i)
		var t: Vector2i = cands[i]
		cands[i] = cands[j]
		cands[j] = t
	var plan := p.plan
	var cs := float(plan.cell_size)
	var solids := Furniture.solids_of(plan, true)
	for c: Vector2i in cands:
		if out.size() >= want:
			break
		var cx := (c.x + 0.5) * cs
		var cz := (c.y + 0.5) * cs
		var near := false
		for r: Dictionary in out:
			if Vector2(cx - float(r["x"]), cz - float(r["z"])).length() < SPACING:
				near = true
		if near or not keeps_joined(plan, c, p.lift_steps):
			continue
		var fall := Move.settle(plan, solids, Move.body_at_cell(plan, Floor.Pos.make(0, c.x, c.y)), BODY_R)
		out.append({"x": cx, "y": Move.LEVEL_HEIGHT, "z": cz, "level": 1, "yaw": float(p.rng.int_in(0, 3)) * PI * 0.5,
			"n": [0, 0, Settings.f(p.tuning, &"danger.trapdoor.hiss_r", HISS_R)],
			"k": {"cell": [c.x, c.y], "fall": [fall.x, fall.z, fall.y], "on": {}, "side": {}, "lip": {}, "creak": -INF}})
	return out

## Every upper cell that passes the cheap checks, in cell order (y, then x). The connectivity check is keeps_joined.
static func candidates(p: Api.Place, share: float = CLEAN_SHARE) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var plan := p.plan
	var cs := float(plan.cell_size)
	var min_steps := Settings.i(p.tuning, &"danger.trapdoor.min_steps", MIN_STEPS)
	var n := plan.width * plan.height
	# The upper storey's own walking reach from the lift (nearest and farthest reachable upper cell).
	var near1 := -1
	var far1 := -1
	for i in range(n, mini(2 * n, p.lift_steps.size())):
		var st := p.lift_steps[i]
		if st >= 0:
			near1 = st if near1 < 0 else mini(near1, st)
			far1 = maxi(far1, st)
	var tops: Array[Floor.Pos] = []
	for st in plan.stairs:
		tops.append(Floor.stair_top(st))
	var solids := Furniture.solids_of(plan, true)
	for y in plan.height:
		for x in plan.width:
			if Floor.cell_at(plan, 1, x, y) != Floor.ROOM:
				continue
			var rid := Floor.room_id_at(plan, 1, x, y)
			if rid < 0 or not (plan.rooms[rid].kind in ROOMS):
				continue
			var below := Floor.cell_at(plan, 0, x, y)
			if below != Floor.ROOM and below != Floor.CORRIDOR:
				continue
			var steps := p.lift_steps[n + y * plan.width + x] if p.lift_steps.size() > n + y * plan.width + x else -1
			if steps < min_steps:
				continue
			if plan.place == &"clinic" and float(steps - near1) >= share * float(maxi(1, far1 - near1)):
				continue
			var ok := true
			var same := 0
			for d in SIDES:
				if Floor.has_door(plan, 1, x, y, x + d.x, y + d.y):
					ok = false
				elif Floor.room_id_at(plan, 1, x + d.x, y + d.y) == rid and Floor.can_step_xy(plan, 1, x, y, 1, x + d.x, y + d.y):
					same += 1
			# On the way across a room: at least three sides open onto it (not a corner nobody crosses).
			if not ok or same < 3:
				continue
			for t in tops:
				if absi(t.x - x) <= STAIR_GAP and absi(t.y - y) <= STAIR_GAP:
					ok = false
			if not ok:
				continue
			var cx := (x + 0.5) * cs
			var cz := (y + 0.5) * cs
			if not p.clear(1, cx, cz, CLEAR_R):
				continue
			# Where a player who drops lands: never on a hide, its prompt or a doorway of the floor below.
			if not p.clear(0, cx, cz, FALL_CLEAR_R):
				continue
			for r: Dictionary in p.taken:
				if Vector2(cx - float(r["x"]), cz - float(r["z"])).length() < SPACING:
					ok = false
			if not ok or not _bare(solids, 1, x * cs, y * cs, cs):
				continue
			out.append(Vector2i(x, y))
	return out

## No solid furniture over the cell (the panel is the whole cell, walked straight across).
static func _bare(solids: Move.Solids, level: int, x0: float, z0: float, cs: float) -> bool:
	if solids == null:
		return true
	var b: PackedFloat64Array = solids.boxes[level]
	var i := 0
	while i + 3 < b.size():
		if b[i] < x0 + cs - 0.05 and b[i + 2] > x0 + 0.05 and b[i + 1] < z0 + cs - 0.05 and b[i + 3] > z0 + 0.05:
			return false
		i += 4
	return true

## Whether taking cell `c` (upper storey) out of the walk leaves its room in one piece and every cell that was
## reachable from the lift still reachable (the hole is solid, so this is exactly the floor with it open).
static func keeps_joined(plan: Floor.FloorPlan, c: Vector2i, lift_steps: PackedInt32Array) -> bool:
	var n := plan.width * plan.height
	var gone := n + c.y * plan.width + c.x
	var adj := Floor.adjacency_of(plan)
	var start_i := Floor.pos_index(plan, plan.landing)
	var seen := PackedByteArray()
	seen.resize(n * 2)
	var queue := PackedInt32Array([start_i])
	seen[start_i] = 1
	seen[gone] = 1
	var head := 0
	while head < queue.size():
		var pi := queue[head]
		head += 1
		for k in range(adj.start[pi], adj.start[pi + 1]):
			var q := adj.list[k]
			if seen[q] == 0:
				seen[q] = 1
				queue.append(q)
	for i in lift_steps.size():
		if i != gone and lift_steps[i] >= 0 and seen[i] == 0:
			return false
	# The room itself, walked inside its own cells.
	var rid := Floor.room_id_at(plan, 1, c.x, c.y)
	var room := plan.rooms[rid]
	var cells := 0
	var first := Vector2i(-1, -1)
	for y in range(room.y, room.y + room.h):
		for x in range(room.x, room.x + room.w):
			if Vector2i(x, y) != c and Floor.room_id_at(plan, 1, x, y) == rid and Floor.is_walkable(plan, 1, x, y):
				cells += 1
				if first.x < 0:
					first = Vector2i(x, y)
	if cells == 0:
		return false
	var mine := {first: true}
	var q2: Array[Vector2i] = [first]
	while not q2.is_empty():
		var at: Vector2i = q2.pop_back()
		for d in SIDES:
			var nb := at + d
			if nb == c or mine.has(nb) or Floor.room_id_at(plan, 1, nb.x, nb.y) != rid:
				continue
			if Floor.can_step_xy(plan, 1, at.x, at.y, 1, nb.x, nb.y):
				mine[nb] = true
				q2.append(nb)
	return mine.size() == cells

# ---------------------------------------------------------------------------------------------
# Every tick.

func step(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var st := StringName(rec["state"])
	var n: Array = rec["n"]
	n[2] = Settings.f(k.tuning, &"danger.trapdoor.hiss_r", HISS_R)
	if st == &"hole":
		return
	var kk: Dictionary = rec["k"]
	if st == &"open":
		_step_open(rec, k, ask)
		return
	# Who stands on it now, and who just stepped on.
	var inside: Array[Api.Who] = []
	var entered: Array[Api.Who] = []
	var before: Dictionary = kk["on"]
	var now_on := {}
	for w in k.players:
		if not w.up or w.pinned or w.aboard or not on_panel(rec, w.body, _half(k)):
			continue
		inside.append(w)
		now_on[w.id] = true
		if not before.has(w.id):
			entered.append(w)
			kk["side"][w.id] = _side_in(rec, k, w.body)
	for id: Variant in kk["side"].keys():
		if not now_on.has(id):
			kk["side"].erase(id)
	kk["on"] = now_on
	var by := ""
	var soft := false
	for w in entered:
		if w.speed == &"walk" or w.speed == &"sprint":
			if by == "":
				by = w.id
		else:
			soft = true
	# Weight: a second body on it while another stands there.
	if inside.size() > 1 and inside.size() > before.size():
		if by == "":
			by = entered[0].id if not entered.is_empty() else inside[0].id
	# Just cracked: the next steps only creak, for a grace, so a crew close behind hears the crack and gets off.
	if by != "" and st == &"cracked" and k.t - float(rec["since"]) < grace(k) - 1e-9:
		by = ""
		soft = true
	if by == "":
		if soft:
			ask.cue(rec, &"creak_soft", _centre(rec))
			kk["creak"] = k.t
		elif st == &"cracked" and not inside.is_empty() and k.t - float(kk["creak"]) >= CREAK_EVERY - 1e-9:
			ask.cue(rec, &"creak_soft", _centre(rec))
			kk["creak"] = k.t
		return
	var need := strikes_needed(k)
	var count := int(n[0]) + 1
	if count < need:
		n[0] = count
		ask.set_state(rec, &"cracked")
		ask.cue(rec, &"crack", _centre(rec))
		ask.noise(rec, _centre(rec), Settings.f(k.tuning, &"danger.trapdoor.crack_loud", CRACK_LOUD), by)
		var dip := minf(Settings.f(k.tuning, &"danger.trapdoor.crack_hold", CRACK_HOLD), Settings.f(k.tuning, &"danger.hold_max", 3.0))
		if dip > 0.0:
			ask.hold(rec, by, dip)
		kk["creak"] = k.t
		return
	_open(rec, k, ask, inside, by)

## It gives way under everyone on it, in the run's player order; a refused hang (the last of the crew up) holds.
func _open(rec: Dictionary, k: Api.Tick, ask: Api.Asks, inside: Array[Api.Who], by: String) -> void:
	var kk: Dictionary = rec["k"]
	var n: Array = rec["n"]
	var lip_s := lip_secs(k.tuning)
	var loud := Settings.f(k.tuning, &"danger.trapdoor.open_loud", OPEN_LOUD)
	var hold := minf(Settings.f(k.tuning, &"danger.trapdoor.failsafe_hold", FAILSAFE_HOLD), Settings.f(k.tuning, &"danger.hold_max", 3.0))
	var fall := fall_body(rec)
	var hung := {}
	var held: Array[Api.Who] = []
	var solids := Furniture.solids_of(k.plan, true) if k.plan != null else null
	var per_side := {}
	for w in inside:
		var side := int(kk["side"].get(w.id, _side_in(rec, k, w.body)))
		# Two from the same edge hang apart along it; pulled up, each stands back from the edge and to one side of
		# where a friend pulling them stands, clear of any furniture there.
		var nth := int(per_side.get(side, 0))
		per_side[side] = nth + 1
		var along := 0.0 if nth == 0 else (HANG_APART if nth % 2 == 1 else -HANG_APART) * floorf(float(nth + 1) * 0.5)
		var sb := stand_body(rec, side, _half(k), along + (STAND_ASIDE if along >= 0.0 else -STAND_ASIDE))
		if solids != null:
			sb = Move.settle(k.plan, solids, sb, BODY_R)
		if ask.ledge(rec, w.id, at_body(rec, side, _half(k), along), sb, lip_s, fall):
			hung[w.id] = [sb.x, sb.z]
		else:
			held.append(w)
	if hung.is_empty():
		# It holds: a groan and a thump, a stumble and a loud noise. The strike does not count.
		for w in held:
			ask.stumble(rec, w.id, hold, loud)
		ask.cue(rec, &"sag", _centre(rec))
		kk["creak"] = k.t
		return
	# Anyone it could not take (the last of the crew up) is put back off the hole and stumbles.
	for w in held:
		var side := int(kk["side"].get(w.id, _side_in(rec, k, w.body)))
		var sb := stand_body(rec, side, _half(k))
		if solids != null:
			sb = Move.settle(k.plan, solids, sb, BODY_R)
		ask.push(rec, w.id, sb.x - w.body.x, sb.z - w.body.z)
		ask.stumble(rec, w.id, hold, 0.0)
	var h := _half(k)
	ask.solid(rec, SOLID_KEY, 1, float(rec["x"]) - h, float(rec["z"]) - h, float(rec["x"]) + h, float(rec["z"]) + h)
	ask.cue(rec, &"give", _centre(rec))
	ask.noise(rec, _centre(rec), loud, by)
	n[0] = strikes_needed(k)
	n[1] = hung.size()
	_no_pull(n)
	kk["pulling"] = ""
	kk["lip"] = hung
	kk["on"] = {}
	ask.set_state(rec, &"open")

## While somebody hangs: a pull (back on their feet) or a fall (out) for each, then the hole.
func _step_open(rec: Dictionary, k: Api.Tick, ask: Api.Asks) -> void:
	var kk: Dictionary = rec["k"]
	var lip: Dictionary = kk["lip"]
	# The hang is the run's from the next tick on.
	if k.t - float(rec["since"]) < k.dt * 1.5:
		return
	_pull_seen(rec, k)
	for id: Variant in lip.keys():
		var w := k.who(str(id))
		if w != null and w.pinned:
			continue
		if w != null and w.out:
			ask.cue(rec, &"fall", fall_body(rec))
		elif w != null:
			var sb: Array = lip[id]
			ask.cue(rec, &"pull", Move.Body.make(float(sb[0]), float(sb[1]), 1, Move.LEVEL_HEIGHT))
		lip.erase(id)
	rec["n"][1] = lip.size()
	if lip.is_empty():
		ask.set_state(rec, &"hole")

## A pull of someone on the lip (the run's own heal: "healStart" with its host times, "healStop", "healed", "out"):
## written into n[3..6] so every screen can lift that hanging figure as the friend's bar fills.
func _pull_seen(rec: Dictionary, k: Api.Tick) -> void:
	var kk: Dictionary = rec["k"]
	var n: Array = rec["n"]
	if n.size() < 7:
		_no_pull(n)
	var lip: Dictionary = kk["lip"]
	for e: Dictionary in k.events:
		var ty := str(e.get("type", ""))
		if ty == "healStart" and lip.has(str(e.get("target", ""))):
			var w := k.who(str(e["target"]))
			if w == null:
				continue
			kk["pulling"] = str(e["target"])
			n[3] = float(e.get("from", k.t))
			n[4] = float(e.get("done", k.t))
			n[5] = w.body.x
			n[6] = w.body.z
		elif (ty == "healStop" and str(e.get("target", "")) == str(kk.get("pulling", ""))) or ((ty == "healed" or ty == "out") and str(e.get("playerId", "")) == str(kk.get("pulling", ""))):
			kk["pulling"] = ""
			_no_pull(n)

static func _no_pull(n: Array) -> void:
	while n.size() < 7:
		n.append(0.0)
	n[3] = -1.0
	n[4] = -1.0
	n[5] = 0.0
	n[6] = 0.0

## The test channel: put it in a state at once (a forced open with nobody on it is a hole).
func force(rec: Dictionary, state: StringName, k: Api.Tick, ask: Api.Asks) -> void:
	var n: Array = rec["n"]
	var need := strikes_needed(k)
	var h := _half(k)
	match state:
		&"intact":
			ask.unsolid(rec, SOLID_KEY)
			n[0] = 0
		&"cracked":
			ask.unsolid(rec, SOLID_KEY)
			n[0] = mini(1, need - 1) if need > 1 else 0
			ask.cue(rec, &"crack", _centre(rec))
		&"open", &"hole":
			ask.solid(rec, SOLID_KEY, 1, float(rec["x"]) - h, float(rec["z"]) - h, float(rec["x"]) + h, float(rec["z"]) + h)
			n[0] = need
			ask.cue(rec, &"give", _centre(rec))
		_:
			return
	rec["k"]["on"] = {}
	ask.set_state(rec, state)

# ---------------------------------------------------------------------------------------------
# Geometry (shared with the tests).

## Half the panel's side: the whole cell.
static func _half(k: Api.Tick) -> float:
	return float(k.plan.cell_size) * 0.5 if k != null and k.plan != null else 1.0

## Whether a body's centre is on the panel (same storey).
static func on_panel(rec: Dictionary, b: Move.Body, half: float = 1.0) -> bool:
	return b != null and b.level == int(rec["level"]) and absf(b.x - float(rec["x"])) < half and absf(b.z - float(rec["z"])) < half

## The side a body on the panel came in by: the nearest edge that opens onto the room.
static func _side_in(rec: Dictionary, k: Api.Tick, b: Move.Body) -> int:
	var dx := b.x - float(rec["x"])
	var dz := b.z - float(rec["z"])
	var order: Array[int] = [0, 1, 2, 3]
	var score: Array[float] = [-dz, dx, dz, -dx]
	order.sort_custom(func(a: int, c: int) -> bool: return score[a] > score[c] or (score[a] == score[c] and a < c))
	var cell: Array = rec["k"].get("cell", [])
	for s in order:
		if k == null or k.plan == null or cell.size() < 2:
			return s
		var d := SIDES[s]
		if Floor.can_step_xy(k.plan, 1, int(cell[0]), int(cell[1]), 1, int(cell[0]) + d.x, int(cell[1]) + d.y):
			return s
	return order[0]

## Where a player hangs: at the edge they came in by, just inside it, feet under the upper floor; `along` metres along
## the edge (a second hanger on the same edge).
static func at_body(rec: Dictionary, side: int, half: float = 1.0, along: float = 0.0) -> Move.Body:
	var d := SIDES[side]
	return Move.Body.make(float(rec["x"]) + d.x * (half - AT_IN) - d.y * along, float(rec["z"]) + d.y * (half - AT_IN) + d.x * along, 1, Move.LEVEL_HEIGHT - HANG_DROP)

## Where a pulled-up player stands: a step back from that edge on the upper floor, `aside` metres along it.
static func stand_body(rec: Dictionary, side: int, half: float = 1.0, aside: float = 0.0) -> Move.Body:
	var d := SIDES[side]
	return Move.Body.make(float(rec["x"]) + d.x * (half + STAND_BACK) - d.y * aside, float(rec["z"]) + d.y * (half + STAND_BACK) + d.x * aside, 1, Move.LEVEL_HEIGHT)

## The strikes it takes to give way (the live setting, never under STRIKES_MIN).
static func strikes_needed(k: Api.Tick) -> int:
	return maxi(STRIKES_MIN, Settings.i(k.tuning, &"danger.trapdoor.strikes", STRIKES))

## The crack's grace (the live setting, never under GRACE_MIN).
static func grace(k: Api.Tick) -> float:
	return maxf(GRACE_MIN, Settings.f(k.tuning, &"danger.trapdoor.crack_grace", CRACK_GRACE))

## How long a player hangs (the live setting, never under the pull's own time plus LIP_OVER_PULL).
static func lip_secs(tuning: Variant) -> float:
	return maxf(Settings.f(tuning, &"danger.trapdoor.lip", LIP), Settings.f(tuning, &"heal.time", 3.0) + LIP_OVER_PULL)

## Where a player who was not pulled up lands: the cell below, clear of furniture.
static func fall_body(rec: Dictionary) -> Move.Body:
	var f: Array = rec["k"].get("fall", [float(rec["x"]), float(rec["z"]), 0.0])
	return Move.Body.make(float(f[0]), float(f[1]), 0, float(f[2]))

static func _centre(rec: Dictionary) -> Move.Body:
	return Move.Body.make(float(rec["x"]), float(rec["z"]), int(rec["level"]), float(rec["y"]))
