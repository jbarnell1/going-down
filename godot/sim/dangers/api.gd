# Dangers (DG0): what a kind is handed. Place (once per floor), Tick and Who (every host tick, read-only) and Asks
# (the only ways a danger touches the game). The rules of each ask are sim/dangers.gd's; this file only carries
# them, so a kind never loads the run. See .local's contract for the full list (kept in the repository's words in
# sim/dangers.gd's header).
extends RefCounted

const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Rng = preload("res://sim/rng.gd")
const Settings = preload("res://sim/settings.gd")

## Placement, once per floor.
class Place:
	extends RefCounted
	## The floor plan (null on the Hanging Ward), the Ward's rules object (sim/ward/state.gd) on the Ward only.
	var plan: Floor.FloorPlan = null
	var ward: Variant = null
	var place: StringName = &""
	var depth: int = 0
	var floor_seed: String = ""
	var tuning: Settings.Values = null
	## The lift's car (sim/run.gd CarGeometry), null on the Ward.
	var car: RefCounted = null
	## This kind's own generator: floor_seed + ":danger:" + kind.
	var rng: Rng = null
	## Walking steps from the landing cell per cell index (Floor.distances_from), -1 where unreachable.
	var lift_steps: PackedInt32Array = PackedInt32Array()
	## Discs {x, z, level, r} nothing may be placed on (see clear()).
	var keep_clear: Array[Dictionary] = []
	## Records already placed on this floor by other kinds.
	var taken: Array[Dictionary] = []
	## PZ1: the floor's furniture as the run has it (sim/furniture.gd pieces_for); the Clinic's and the Annex's only.
	var pieces: Array = []
	var hides: Array = []
	## PZ2: whether a flare can be given in this run (else a carton).
	var flares := false
	## PZ5: how many players the floor's quota is set for.
	var crew := 1
	## MP1: whether the Playroom's required job is laid after this (sim/dangers/track_gap.gd).
	var gap_job := false
	## DESK6: whether the Annex's second desk warms sooner for a crew of one (sim/dangers/signatures.gd).
	var solo_desk := false

	## Whether a disc of radius r at (level, x, z) touches none of keep_clear.
	func clear(level: int, x: float, z: float, r: float) -> bool:
		if _discs_of != keep_clear.size():
			_discs = {}
			_discs_of = keep_clear.size()
			for c: Dictionary in keep_clear:
				var on: PackedFloat64Array = _discs.get(int(c["level"]), PackedFloat64Array())
				on.append_array(PackedFloat64Array([float(c["x"]), float(c["z"]), float(c["r"])]))
				_discs[int(c["level"])] = on
		if not _discs.has(level):
			return true
		var discs: PackedFloat64Array = _discs[level]
		for i in range(0, discs.size(), 3):
			var dx := x - discs[i]
			var dz := z - discs[i + 1]
			var reach := r + discs[i + 2]
			if dx * dx + dz * dz < reach * reach:
				return false
		return true

	## clear()'s discs, by level: x, z, r of each; and how many there were when they were laid out.
	var _discs := {}
	var _discs_of := -1

## One player as a kind sees them this tick.
class Who:
	extends RefCounted
	var id: String = ""
	var body: Move.Body = null
	var yaw: float = 0.0
	## The cell under them (null on the Ward).
	var cell: Floor.Pos = null
	## &"still", &"creep", &"walk", &"sprint" (still: did not move this tick).
	var speed: StringName = &"still"
	## The input's gait this tick, moving or not (&"creep" crouched, &"walk", &"sprint"): a crouched player standing
	## still reads &"creep" here and &"still" in `speed`.
	var gait: StringName = &"walk"
	## &"stand", or &"crawl" while down.
	var stance: StringName = &"stand"
	## On their feet with an input (status ok), out of nothing.
	var up := false
	var down := false
	var out := false
	var hidden := false
	## MP1d: hidden: the spot before the hide they sit in, where its opening is reached from (null when they are not).
	var front: Move.Body = null
	var pinned := false
	var aboard := false
	## F held this tick (read-only; the kind decides what it means, e.g. a pinned player kicking).
	var use := false
	## PZ1: the thing they pressed F at this tick (the inventory request "lock"'s number), -1 for none.
	var press := -1
	var held_until := -1.0
	var blind_until := -1.0

## What a kind may read each tick.
class Tick:
	extends RefCounted
	var t: float = 0.0
	var dt: float = 0.05
	var phase: StringName = &""
	var place: StringName = &""
	var depth: int = 0
	var plan: Floor.FloorPlan = null
	var ward: Variant = null
	var tuning: Settings.Values = null
	## Seconds since this floor's doors opened (-1 before).
	var floor_t: float = -1.0
	## PZ5: whether a count runs in the Playroom, the counting aloud and the search: as long as the lights are out.
	var counting := false
	## DESK6: as Place's: how many players the floor's quota is set for now, and whether the run has the piece.
	var crew := 1
	var solo_desk := false
	var players: Array[Who] = []
	## This tick's run events (read-only).
	var events: Array[Dictionary] = []
	## BC1: the floor's records as they stand now (those already stepped this tick as they were left). Read-only.
	var records: Array[Dictionary] = []
	var _lit: Callable = Callable()
	var _shut: Callable = Callable()
	var _resident: Move.Body = null
	var _reader := false

	## False inside a danger dark region or while the lift's blink or blackout darkens the floor.
	func lit(level: int, x: float, z: float) -> bool:
		return _lit.call(level, x, z) if _lit.is_valid() else true

	## WALL1: the doors shut now by dangers (close_edge): [level, ax, ay, bx, by, ...]. Read-only.
	func shut_doors() -> Array:
		return _shut.call() if _shut.is_valid() else []

	## The resident's feet: null unless this kind is one of sim/dangers.gd RESIDENT_READERS.
	func resident() -> Move.Body:
		return _resident if _reader else null

	func who(id: String) -> Who:
		for w in players:
			if w.id == id:
				return w
		return null

## The asks. Each returns whether it was accepted; it takes effect at once (records step in id order).
class Asks:
	extends RefCounted
	var _do: Callable
	var t: float = 0.0

	func set_state(rec: Dictionary, state: StringName) -> bool:
		if StringName(rec.get("state", &"")) != state:
			rec["state"] = state
			rec["since"] = t
		return true

	## `cause` (DG0R3): the player who set it off when `by` is left "" on purpose (heard as the place's own noise). Only
	## that player's own noise meter reads it (client/own_noise.gd); the rules and the residents never do.
	func noise(rec: Dictionary, at: Move.Body, loud: float, by: String = "", cause: String = "") -> bool:
		return _do.call(&"noise", rec, [at, loud, by, cause])

	## Dark from host time `from` (-1: now; at most 5 s ahead, so every screen darkens on time) until `until`.
	func dark(rec: Dictionary, level: int, x0: float, z0: float, x1: float, z1: float, until: float, from: float = -1.0) -> bool:
		return _do.call(&"dark", rec, [level, x0, z0, x1, z1, until, from])

	## PZ2: every dark region of this record is over now.
	func end_dark(rec: Dictionary) -> bool:
		return _do.call(&"end_dark", rec, [])

	## `resident_passes` (DG0R3): the floor's resident plans and walks as if this door were open (the kind opens it as
	## the resident comes, e.g. badge_doors); players, sight and screens still meet it shut.
	func close_edge(rec: Dictionary, level: int, ax: int, ay: int, bx: int, by: int, until: float, resident_passes := false) -> bool:
		return _do.call(&"close_edge", rec, [level, ax, ay, bx, by, until, resident_passes])

	func open_edge(rec: Dictionary, level: int, ax: int, ay: int, bx: int, by: int) -> bool:
		return _do.call(&"open_edge", rec, [level, ax, ay, bx, by])

	func solid(rec: Dictionary, key: int, level: int, x0: float, z0: float, x1: float, z1: float) -> bool:
		return _do.call(&"solid", rec, [key, level, x0, z0, x1, z1])

	func unsolid(rec: Dictionary, key: int) -> bool:
		return _do.call(&"unsolid", rec, [key])

	func stumble(rec: Dictionary, id: String, secs: float, loud: float) -> bool:
		return _do.call(&"stumble", rec, [id, secs, loud])

	func hold(rec: Dictionary, id: String, secs: float) -> bool:
		return _do.call(&"hold", rec, [id, secs])

	func blind(rec: Dictionary, id: String, secs: float) -> bool:
		return _do.call(&"blind", rec, [id, secs])

	func push(rec: Dictionary, id: String, dx: float, dz: float) -> bool:
		return _do.call(&"push", rec, [id, dx, dz])

	func hang(rec: Dictionary, id: String, at: Move.Body, stand: Move.Body) -> bool:
		return _do.call(&"pin", rec, [id, &"hang", at, stand])

	## Hangs on an edge for `secs` (the kind's own live setting); pulled up they stand at `stand`; not in time, out
	## by the run's own rule with body, tape and red spot at `fall`.
	func ledge(rec: Dictionary, id: String, at: Move.Body, stand: Move.Body, secs: float, fall: Move.Body) -> bool:
		return _do.call(&"pin", rec, [id, &"ledge", at, stand, secs, fall])

	func send_out(rec: Dictionary, id: String) -> bool:
		return _do.call(&"send_out", rec, [id])

	func prompt(rec: Dictionary, text: String, reach: float) -> bool:
		return _do.call(&"prompt", rec, [text, reach])

	func cue(rec: Dictionary, cue_name: StringName, at: Move.Body) -> bool:
		return _do.call(&"cue", rec, [cue_name, at])

	## PZ1: `drawers` drawers' worth of found credits to player `id`, by the rule of a searched drawer.
	func found(rec: Dictionary, id: String, drawers: float) -> bool:
		return _do.call(&"found", rec, [id, drawers])

	## PZ1: a juice carton to player `id`; false (and it stays) when their hands are full.
	func carton(rec: Dictionary, id: String) -> bool:
		return _do.call(&"carton", rec, [id])

	## PZ2: a flare to player `id`; false (and it stays) when their hands are full or the run has no flares.
	func flare(rec: Dictionary, id: String) -> bool:
		return _do.call(&"flare", rec, [id])

	## DG0R4, the Playroom only (refused elsewhere): a lure at `at` for the Minder. Heard during a count's search (never
	## in the 6 s or the time to hide, never outside a count) when the Minder is within `reach` metres on its level: it
	## walks there as it walks to a player's spot (sim/seek.gd goal &"spot"), makes its sweep there, then searches on.
	## It gives the lure up after `secs`, or when the count ends. It finds and takes only by its own rule.
	func lure(rec: Dictionary, at: Move.Body, reach: float, secs: float) -> bool:
		return _do.call(&"lure", rec, [at, reach, secs])

	## PZ5, the Playroom only: working this record made a noise: player `by` fills `amount` (0 to 1) of the Minder's bar, by
	## its own rule of when that counts. `loud`: how loud it is (0 to 1); `shown`: metres on their own meter (0: not now).
	func work(rec: Dictionary, at: Move.Body, by: String, amount: float, shown: float, loud := 1.0) -> bool:
		return _do.call(&"work", rec, [at, by, amount, shown, loud])

	## PZ5: the `of`th part of the floor's quota, for part `which` of this record, to player `id`.
	func earn(rec: Dictionary, id: String, of: int, which: int) -> bool:
		return _do.call(&"earn", rec, [id, of, which])

	## BC1: nothing is seen through this box until unscreen (a drawn curtain). It stops nobody's walk: that is solid().
	func screen(rec: Dictionary, key: int, level: int, x0: float, z0: float, x1: float, z1: float) -> bool:
		return _do.call(&"screen", rec, [key, level, x0, z0, x1, z1])

	func unscreen(rec: Dictionary, key: int) -> bool:
		return _do.call(&"unscreen", rec, [key])

	## BC1: `amount` of player `id`'s health, by the Playroom's rule for it (sim/seek.gd): at 0 they go down where they
	## stand, as there. Refused for anyone not on their feet on the floor. One blow never takes somebody whole to 0.
	func hurt(rec: Dictionary, id: String, amount: float) -> bool:
		return _do.call(&"hurt", rec, [id, amount])

	## BC1: `amount` of player `id`'s nerve (sim/nerve.gd), where the run shows it.
	func startle(rec: Dictionary, id: String, amount: float) -> bool:
		return _do.call(&"startle", rec, [id, amount])
