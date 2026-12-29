# Dangers (DG0): the shared base every danger plugs into. Pure rules, no drawing, no network.
#
# Off unless asked: a run made without dangers has RunState.dangers == null and nothing here ever runs
# (net/host_rules.gd dangers, the last parameter; data/dangers.json "enabled", which ships empty; the start argument
# dangers=<kind,kind|all|0>). With kinds enabled, net/host_rules.gd step() calls step() after the run's tick (and
# net/host.gd on the Hanging Ward, after the Ward's), on the tick's own new state. It writes `dangers` and, through
# the asks, the players' statuses, bodies and the run's down list, always by the run's own rules.
#
# A floor's dangers: as the crew reaches a floor (never the prison, a ride, Practice), the enabled kinds whose data
# line lists the floor's place are drawn by this file's own generator (floor seed + ":danger:pick"), at most
# danger.per_floor of them (danger.per_floor_deep from floor danger.deep_from), and each places its records with its
# own generator (floor seed + ":danger:" + kind). Every tick each record steps in id order. A kind changes the game
# only through the asks (sim/dangers/api.gd Asks):
#  - noise: heard by the floor's resident on the next run tick exactly as its own noises (sim/run.gd: the
#    Groundskeeper's heard noises, the Minder's lumps of anger, the Reactor's point noises; net/host.gd: the Rigger's
#    loud noise). The Orderly and the Temp never hunt by sound.
#  - dark: a rectangle where a Stillness resident is unseen, as in a blink (sim/run.gd _step_stillness).
#  - close_edge / open_edge: a door between two cells shut for walking (a box in Run.solids_in, host and screens) and
#    sight (Stillness views, the Temp's company line), never within 0.9 m of anyone, never longer than
#    danger.door_max: the base reopens it at its time, so nobody is ever sealed in.
#  - solid / unsolid: a kind's own box in the walk model.
#  - stumble / hold / blind / push: a player held where they stand, blinded, or moved by the walk model.
#  - hang / ledge / send_out (active kinds only, never on the Ward): the run's own down ("downed" by "danger") with
#    the body pinned; a crewmate's heal is the cut down or the pull up; the down timer's "out" is the run's own. Each
#    is refused when it would leave the crew nobody up (on their feet, not pinned, not in the car).
#  - prompt and cue: what screens show and play.
#  - found / carton (PZ1): credits into the asking player's found credits and a juice carton into their bag, both by
#    the run's own rules for a searched drawer.
#  - end_dark / flare (PZ2): a record's own dark ends now; a flare into the asking player's bag, as a find goes in.
#    danger.dark_max is for the dangers: a kind that is not one keeps the time it asks for.
#
# PZ1, a kind that is not a danger (data/dangers.json "extra": true; today lens_lock, the two-view lock, breakers, standpipes and counterweight): it rides on this
# base for its place, its records, its wire and its noises, but it is never one of the floor's dangers. It is not drawn
# with them, does not count to danger.per_floor, is not in `all`, and is placed after them, so with it on every danger
# is the danger it was, id for id. A run gets it once ("once" in sim/dangers/effects.gd): on the first floor of its
# places where place() finds a spot; a game over begins a new run for this ("needs_lamp": only in a run with carried
# lamps, lamp=1). Off (the shipped list has none) unless
# asked by name: dangers=lens_lock, or lens_lock=1 (PZ2: breakers=1; PZ3: standpipes=1; PZ4: counterweight=1) beside whatever dangers are on.
#
# BC1, the bed count (sim/dangers/bed_count.gd), an extra on every Clinic floor of a run with required jobs
# (sim/assignment.gd; net/host_rules.gd assignments adds the kind, nothing else does), and three asks of its own: screen
# (a box nobody sees through), hurt (the Playroom's health) and startle (nerve).
#
# AX1, the two signatures (sim/dangers/signatures.gd), is the Annex's job in the same way, with no ask of its own.
#
# MP1, the missing piece (sim/dangers/track_gap.gd), is the Playroom's job in the same way, with no ask of its own: a gap in one
# of the playthings' marble runs, so it is placed and stepped after them (its name sorts after theirs).
#
# RT1, the ring test (sim/dangers/trunk_tags.gd), is the Arboretum's job in the same way, with no ask of its own. Its name comes after
# every other kind of its place, so it is placed after everything else of its floor.
#
# WA1, the wrong address (sim/dangers/wrong_address.gd), is the Hanging Ward's job in the same way, with no ask of its own. Its
# name is the last of all, so it is placed after everything else of its floor.
#
# BL1, borrowed light (sim/dangers/borrowed_light.gd), is the Reactor's from the second visit on, with no ask of its own either.
#
# PZ5, the Playroom's playthings (sim/dangers/playthings.gd), an extra on EVERY floor of its place ("every": true), and
# two asks of its own: work (its noise: so much of the Minder's anger, blamed on who made it) and earn (a share of the
# floor's quota, onto the floor's amount, the day's and the tape of who earned it). Nobody works one while a count runs
# (Api.Tick counting). In a run with this kind on, what
# `found` pays (the locked chests of the other places) counts toward the floor's amount too.
extends RefCounted

const Run = preload("res://sim/run.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Rng = preload("res://sim/rng.gd")
const Settings = preload("res://sim/settings.gd")
const Places = preload("res://sim/places.gd")
const Furniture = preload("res://sim/furniture.gd")
const Hides = preload("res://sim/hides.gd")
const Api = preload("res://sim/dangers/api.gd")
const Effects = preload("res://sim/dangers/effects.gd")
const DangerFloor = Effects.DangerFloor

## Every kind: name -> its rules file. A kind whose file does not exist yet is skipped. One line per kind,
## alphabetical; kinds never edit this list.
const KINDS := {
	&"badge_doors": "res://sim/dangers/badge_doors.gd",
	&"bed_count": "res://sim/dangers/bed_count.gd",
	&"borrowed_light": "res://sim/dangers/borrowed_light.gd",
	&"breakers": "res://sim/dangers/breakers.gd",
	&"counterweight": "res://sim/dangers/counterweight.gd",
	&"failing_lights": "res://sim/dangers/failing_lights.gd",
	&"grabber": "res://sim/dangers/grabber.gd",
	&"gusts": "res://sim/dangers/gusts.gd",
	&"lens_lock": "res://sim/dangers/lens_lock.gd",
	&"playthings": "res://sim/dangers/playthings.gd",
	&"roost": "res://sim/dangers/roost.gd",
	&"signatures": "res://sim/dangers/signatures.gd",
	&"snare": "res://sim/dangers/snare.gd",
	&"standpipes": "res://sim/dangers/standpipes.gd",
	&"steam": "res://sim/dangers/steam.gd",
	&"test_tile": "res://sim/dangers/test_tile.gd",
	&"track_gap": "res://sim/dangers/track_gap.gd",
	&"trapdoor": "res://sim/dangers/trapdoor.gd",
	&"trunk_tags": "res://sim/dangers/trunk_tags.gd",
	&"waking_toys": "res://sim/dangers/waking_toys.gd",
	&"wrong_address": "res://sim/dangers/wrong_address.gd",
}
## Kinds allowed to read the resident's feet (Api.Tick.resident(): its level, x and z). badge_doors: a door never shuts
## on the Temp, and the lead ruled it may see where the Temp stands to time its doors.
const RESIDENT_READERS: Array[StringName] = [&"badge_doors"]
const DATA_PATH := "res://data/dangers.json"

## Base live settings' game values (sim/settings.gd rows danger.*).
const PER_FLOOR := 1
## SHIP-ON: one kind a floor at every depth until two kinds are proved safe together (a host may raise it).
const PER_FLOOR_DEEP := 1
const DEEP_FROM := 8
const DOOR_MAX := 30.0
const HOLD_MAX := 3.0
const DARK_MAX := 10.0
## How far ahead a dark region may be announced (seconds).
const DARK_LEAD := 5.0
## Nobody within this of a doorway's middle when it shuts (metres).
const DOOR_CLEAR := 0.9
## The most a push moves a player (metres).
const PUSH_MAX := 2.0
const PLAYER_RADIUS := 0.3
## PZ1: the "piece" number of a found reading that came from a record (no furniture list is this long).
const FOUND_PIECE := 100000
## PZ5: people at work at once fill the Minder's bar as the loudest of them does, not all together: of the noise made in a
## spell of so many seconds only the one who made the most counts. Whoever works alone fills it with all of theirs.
const WORK_SPELL := 8.0
const EPS := 1e-9

static var _data: Dictionary = {}
static var _instances: Dictionary = {}

## data/dangers.json, read once: {"enabled": [...], "kinds": {kind: {places, active, test_only}}}.
static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data

## The data line of a kind ({} when none).
static func info(kind: StringName) -> Dictionary:
	var kinds: Dictionary = data().get("kinds", {})
	return kinds.get(String(kind), {})

## Whether the kind's rules file exists in this build.
static func exists(kind: StringName) -> bool:
	return KINDS.has(kind) and ResourceLoader.exists(String(KINDS[kind]))

## The kind's instance (one per kind), or null.
static func kind_of(kind: StringName) -> RefCounted:
	if _instances.has(kind):
		return _instances[kind]
	if not exists(kind):
		return null
	var script: Script = load(String(KINDS[kind]))
	var inst: RefCounted = script.new()
	_instances[kind] = inst
	return inst

## Sorts kind names alphabetically. Godot's own sort() orders StringNames by where they sit in memory, which changes
## from one start of the engine to the next and between machines, so a floor's dangers drawn from the seed would too
## (CI49: the same seed drew the badge doors on one run and the trapdoor on the next).
static func sort_names(names: Array) -> void:
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))

## PZ1: whether a kind is not a danger but rides on this base (see the header).
static func is_extra(kind: StringName) -> bool:
	return bool(info(kind).get("extra", false))

## Every kind `all` turns on: those with a file, not test_only and not extra, alphabetical.
static func all_kinds() -> Array[StringName]:
	var out: Array[StringName] = []
	var names: Array = KINDS.keys()
	sort_names(names)
	for k: StringName in names:
		if exists(k) and not bool(info(k).get("test_only", false)) and not is_extra(k):
			out.append(k)
	return out

## A list of names as asked (strings or names, "all", "0"), kept to kinds with a file, sorted, unique.
static func resolve(asked: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for raw: Variant in asked:
		var name := StringName(str(raw).strip_edges())
		if name == &"all":
			for k in all_kinds():
				if not out.has(k):
					out.append(k)
		elif name != &"" and name != &"0" and exists(name) and not out.has(name):
			out.append(name)
	sort_names(out)
	return out

## The enabled list from data/dangers.json (ships empty).
static func data_enabled() -> Array[StringName]:
	return resolve(data().get("enabled", []))

## The run with these kinds on (unchanged with none).
static func with_dangers(s0: Run.RunState, kinds: Array) -> Run.RunState:
	var list := resolve(kinds)
	if list.is_empty():
		return s0
	var s := s0.copy()
	var d := DangerFloor.new()
	d.kinds = list
	s.dangers = d
	return s

static func _f(s: Run.RunState, id: StringName, fallback: float) -> float:
	return Settings.f(s.tuning, id, fallback)

# ---------------------------------------------------------------------------------------------
# The step.

## The floor the dangers belong to, or "" (the prison, a ride, Practice, an ended run).
static func floor_key(s: Run.RunState, ward: Variant) -> String:
	if s.plan == null or s.orientation or s.depth < 1 or Run.at_home(s) or s.phase == &"riding" or s.phase == &"ended":
		return ""
	return "%d:%d:%d" % [s.day_index, s.depth, 1 if ward != null else 0]

## The place a kind's data line names for this floor.
static func place_of(s: Run.RunState, ward: Variant) -> StringName:
	return &"ward" if ward != null else s.plan.place

class Ctx:
	extends RefCounted
	var s: Run.RunState
	var d: DangerFloor
	var players: Array[Run.RunPlayer]
	var events: Array[Dictionary]
	var t: float
	var ward: Variant
	var kind: StringName
	var changed_players := false
	## DG0R4: the ids that sent an input this tick (id -> true), or null (a test's own Ctx: everyone counts as playing).
	var inputs: Variant = null

## One step after the run's tick (see the header). Mutates `s` (a state this tick made: dangers, players, down,
## spots) and appends to `events`. `ward`: the Hanging Ward's rules object when stepped by net/host.gd there.
static func step(s: Run.RunState, inputs: Array[Run.PlayerInput], dt: float, events: Array[Dictionary], ward: Variant = null) -> void:
	if s.dangers == null:
		return
	var d := (s.dangers as DangerFloor).copy()
	var t := s.t
	# The noises of the last step were heard by this tick's run.
	d.heard = []
	d.lures = []
	d.works = []
	d.prompts = []
	var c := Ctx.new()
	c.s = s
	c.d = d
	c.players = s.players.duplicate()
	c.events = events
	c.t = t
	c.ward = ward
	# DG0R4: who is actually playing this tick (a player who dropped off sends no input).
	var sent := {}
	for i in inputs:
		sent[i.id] = true
	c.inputs = sent
	# Pins first: healed, out or gone players come down off their pin onto its stand spot.
	_settle_pins(c)
	var key := floor_key(s, ward)
	if key != d.floor_key:
		_new_floor(c, key)
	for e in events:
		if e["type"] == "doorsOpened" and str(e.get("reason", "")) == "arrival":
			d.opened_at = t
	_expire(c)
	if not d.records.is_empty():
		var k := _tick(c, inputs, dt)
		var ask := Api.Asks.new()
		ask.t = t
		var records: Array[Dictionary] = []
		k.records = d.records.duplicate()
		for r0 in d.records:
			var rec: Dictionary = r0.duplicate(true)
			var kind := kind_of(StringName(rec["kind"]))
			if kind == null:
				records.append(rec)
				continue
			c.kind = StringName(rec["kind"])
			k._reader = RESIDENT_READERS.has(c.kind)
			ask._do = _doer(c)
			if d.forced.has(int(rec["id"])):
				kind.force(rec, StringName(d.forced[int(rec["id"])]), k, ask)
			else:
				kind.step(rec, k, ask)
			k.records[records.size()] = rec
			records.append(rec)
		d.records = records
		d.forced = {}
	# Where each player stood this tick (a kind's "still").
	var last := {}
	for p in c.players:
		last[p.id] = p.body
	d.last = last
	s.dangers = d
	if c.changed_players:
		s.players = c.players

static func _doer(c: Ctx) -> Callable:
	return func(op: StringName, rec: Dictionary, args: Array) -> bool:
		return _ask(c, op, rec, args)

## A new floor: everything of the last one goes, and the kinds drawn for this one place their records.
static func _new_floor(c: Ctx, key: String) -> void:
	var d := c.d
	d.floor_key = key
	d.records = []
	d.dark = []
	d.doors = []
	d.solids = {}
	d.screens = {}
	d.fx = {}
	d.pins = {}
	d.opened_at = -1.0
	d.dirty()
	if key == "":
		return
	var s := c.s
	var l := draw(s, c.ward, d)
	if l == null:
		return
	for k in l.chosen:
		var placed := _laid_ahead(k, _asked(l, k, d.records))
		if l.extras.has(k) and not placed.is_empty():
			var once := d.once.duplicate()
			once[String(k)] = [key, s.day_index, _day_number(s)]
			d.once = once
		for r in placed:
			d.records.append(_record_of(r, k, d.next_id, c.t))
			d.next_id += 1

## The kinds drawn for a floor and what they are given to place by (SPD2: apart from _new_floor, so that sim/ahead.gd can go
## through it before the crew is there).
class Laying:
	extends RefCounted
	var s: Run.RunState
	var ward: Variant = null
	var chosen: Array[StringName] = []
	var extras: Array[StringName] = []
	var floor_seed := ""
	var clear: Array[Dictionary] = []
	var steps := PackedInt32Array()
	## lay_ahead: how many kinds are done, and their records.
	var done := 0
	var records: Array[Dictionary] = []

## The draw for the floor `s` is on, or null when no kind can stand there. `d0`: its dangers (null: the run's own).
static func draw(s: Run.RunState, ward: Variant, d0: DangerFloor = null) -> Laying:
	var d := d0 if d0 != null else s.dangers as DangerFloor
	var key := floor_key(s, ward)
	if key == "":
		return null
	var place := place_of(s, ward)
	var candidates: Array[StringName] = []
	var extras: Array[StringName] = []
	for k in d.kinds:
		var places: Array = info(k).get("places", [])
		if places.has(String(place)) and kind_of(k) != null:
			if ward != null and bool(info(k).get("active", false)):
				continue
			if is_extra(k):
				if _may_place_extra(s, d, k, key):
					extras.append(k)
				continue
			candidates.append(k)
	if candidates.is_empty() and extras.is_empty():
		return null
	var floor_seed := Run.day_seed(s.seed, s.day_index) + ":%d" % s.depth
	var want := Settings.i(s.tuning, &"danger.per_floor_deep", PER_FLOOR_DEEP) if s.depth >= Settings.i(s.tuning, &"danger.deep_from", DEEP_FROM) \
		else Settings.i(s.tuning, &"danger.per_floor", PER_FLOOR)
	var pick := Rng.make_rng(floor_seed + ":danger:pick")
	var chosen: Array[StringName] = []
	var pool := candidates.duplicate()
	while chosen.size() < want and not pool.is_empty():
		var i := int(floor(pick.next() * float(pool.size())))
		chosen.append(pool[i])
		pool.remove_at(i)
	sort_names(chosen)
	chosen.append_array(extras)
	var l := Laying.new()
	l.s = s
	l.ward = ward
	l.chosen = chosen
	l.extras = extras
	l.floor_seed = floor_seed
	l.clear = keep_clear_of(s, ward)
	if s.plan != null and ward == null:
		l.steps = Floor.distances_from(s.plan, s.plan.landing)
	return l

## What kind `k` is given to place by, after `records`.
static func _asked(l: Laying, k: StringName, records: Array[Dictionary]) -> Api.Place:
	var s := l.s
	var p := Api.Place.new()
	p.plan = s.plan if l.ward == null else null
	p.ward = l.ward
	p.place = place_of(s, l.ward)
	p.depth = s.depth
	p.floor_seed = l.floor_seed
	p.tuning = s.tuning
	p.car = s.car if l.ward == null else null
	p.rng = Rng.make_rng(l.floor_seed + ":danger:" + String(k))
	p.lift_steps = l.steps
	p.keep_clear = l.clear
	p.taken = records.duplicate()
	if l.extras.has(k):
		p.pieces = _floor_pieces(s)
		p.hides = _floor_hides(s)
		p.flares = _flares(s)
		p.crew = Run.quota_crew(s.players)
		p.gap_job = l.extras.has(&"track_gap")
		p.solo_desk = s.solo_desk
	return p

## A placed record as the floor keeps it.
static func _record_of(r: Dictionary, k: StringName, id: int, t: float) -> Dictionary:
	var rec := r.duplicate(true)
	rec["id"] = id
	rec["kind"] = k
	rec["since"] = t
	if not rec.has("state"):
		rec["state"] = kind_of(k).states()[0]
	for f: String in ["x", "y", "z", "yaw"]:
		rec[f] = float(rec.get(f, 0.0))
	rec["level"] = int(rec.get("level", 0))
	if not rec.has("n"):
		rec["n"] = []
	if not rec.has("k"):
		rec["k"] = {}
	return rec

## SPD2: what kinds have placed on a floor nobody is on yet (sim/ahead.gd): [kind, what it was given, its records].
const AHEAD_MOST := 8
static var _ahead: Array = []

## The next kind of `l` places, ahead; false when all have.
static func lay_ahead(l: Laying) -> bool:
	if l.done >= l.chosen.size():
		return false
	var k := l.chosen[l.done]
	l.done += 1
	var p := _asked(l, k, l.records)
	var placed: Array[Dictionary] = kind_of(k).place(p)
	_ahead.append([k, p, placed])
	if _ahead.size() > AHEAD_MOST:
		_ahead.pop_front()
	for r in placed:
		l.records.append(_record_of(r, k, 0, 0.0))
	return true

## What kind `k` places by `p`: what it placed ahead when it was given the very same, else it places now.
static func _laid_ahead(k: StringName, p: Api.Place) -> Array[Dictionary]:
	for i in _ahead.size():
		if _ahead[i][0] == k and _same_place(_ahead[i][1], p):
			return _ahead.pop_at(i)[2]
	return kind_of(k).place(p)

## Whether two askings are the same: every field of Api.Place but the generator, which is made from the floor's seed and the
## kind. The records before it are compared without their numbers and times, which no kind places by.
static func _same_place(a: Api.Place, b: Api.Place) -> bool:
	return is_same(a.plan, b.plan) and is_same(a.ward, b.ward) and a.place == b.place and a.depth == b.depth and a.floor_seed == b.floor_seed \
		and is_same(a.tuning, b.tuning) and is_same(a.car, b.car) and a.flares == b.flares and a.crew == b.crew and a.gap_job == b.gap_job and a.solo_desk == b.solo_desk and a.lift_steps == b.lift_steps \
		and a.keep_clear == b.keep_clear and a.pieces == b.pieces and a.hides == b.hides and _bare(a.taken) == _bare(b.taken)

static func _bare(records: Array[Dictionary]) -> Array:
	return records.map(func(r: Dictionary) -> Dictionary:
		var out := r.duplicate()
		out.erase("id")
		out.erase("since")
		return out)

## The floor's furniture, made once a floor (it is slow to make).
static var _pieces_of: Array = [null, false, []]
static func _floor_pieces(s: Run.RunState) -> Array[Furniture.Piece]:
	if s.plan == null or (s.plan.place != Places.CLINIC and s.plan.place != Places.ANNEX):
		return []
	if not (is_same(_pieces_of[0], s.plan) and _pieces_of[1] == s.furniture_layout):
		_pieces_of = [s.plan, s.furniture_layout, Furniture.pieces_for(s.plan, s.plan.seed, s.plan.depth, s.furniture_layout)]
	return _pieces_of[2]

static var _hides_of: Array = [null, []]
static func _floor_hides(s: Run.RunState) -> Array[Furniture.Playroom.Hide]:
	if not is_same(_hides_of[0], s.plan):
		_hides_of = [s.plan, Hides.hides_for(s.plan)]
	return _hides_of[1]

static func _day_number(s: Run.RunState) -> int:
	return s.day_state.day if s.days and s.day_state != null else 1

## Whether this run may get extra kind `k` on floor `key`: it has what the kind needs, and it has had none, or had it on this very floor (a host
## who moves the crew back to it), or a game over since began the days again (a later day with a number no higher).
static func _may_place_extra(s: Run.RunState, d: DangerFloor, k: StringName, key: String) -> bool:
	# Its paint is read by a carried lamp: a run whose players have none (the lamp is a start argument of the room) has no
	# lock, rather than one nobody can read.
	if bool(info(k).get("needs_lamp", false)) and not s.lamp:
		return false
	if bool(info(k).get("every", false)) or not d.once.has(String(k)):
		return true
	var had: Array = d.once[String(k)]
	return str(had[0]) == key or (s.day_index > int(had[1]) and _day_number(s) <= int(had[2]))

## The discs nothing may be placed on: the lift and landing, both sides of every doorway, every hide, every piece of
## furniture (findables and hides among them), the Playroom's table, the Reactor's cabinet.
static func keep_clear_of(s: Run.RunState, ward: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ward != null or s.plan == null:
		return out
	var plan := s.plan
	var cs := float(plan.cell_size)
	out.append({"x": (plan.landing.x + 0.5) * cs, "z": (plan.landing.y + 0.5) * cs, "level": plan.landing.level, "r": 4.0})
	if s.car != null:
		var r := s.car.rect
		out.append({"x": (r.x0 + r.x1) * 0.5, "z": (r.z0 + r.z1) * 0.5, "level": s.car.level, "r": maxf(r.x1 - r.x0, r.z1 - r.z0)})
	for door in plan.doors:
		out.append({"x": (door.ax + door.bx + 1) * 0.5 * cs, "z": (door.ay + door.by + 1) * 0.5 * cs, "level": door.level, "r": 1.4})
		out.append({"x": (door.ax + 0.5) * cs, "z": (door.ay + 0.5) * cs, "level": door.level, "r": 0.8})
		out.append({"x": (door.bx + 0.5) * cs, "z": (door.by + 0.5) * cs, "level": door.level, "r": 0.8})
	if plan.place != Places.REACTOR:
		for h in _floor_hides(s):
			out.append({"x": h.inside.x / 100.0, "z": h.inside.y / 100.0, "level": h.level, "r": 1.2})
			out.append({"x": h.front.x / 100.0, "z": h.front.y / 100.0, "level": h.level, "r": 1.0})
	if plan.place == Places.CLINIC or plan.place == Places.ANNEX:
		for piece in _floor_pieces(s):
			out.append({"x": piece.x / 100.0, "z": piece.y / 100.0, "level": piece.level, "r": maxf(piece.w, piece.d) / 200.0 + 0.6})
	for key: String in plan.station:
		var v: Variant = plan.station[key]
		if v is Vector3:
			out.append({"x": (v as Vector3).x, "z": (v as Vector3).z, "level": 0, "r": 2.0})
	return out

## Pins end when the player is no longer down (healed, out, or the car left them): they come down onto the stand
## spot. An "out" this tick moves its red spot there too.
static func _settle_pins(c: Ctx) -> void:
	var d := c.d
	if d.pins.is_empty():
		return
	var pins := d.pins.duplicate()
	var ids: Array = pins.keys()
	ids.sort()
	for id: String in ids:
		var k := _index_of(c.players, id)
		var pin: Dictionary = pins[id]
		if k >= 0 and c.players[k].status == &"down":
			continue
		pins.erase(id)
		if k < 0:
			continue
		# Healed: onto the stand spot; out (or left by the car): where they fall (a ledge's fall spot; a hang's stand).
		var stand: Move.Body = pin["stand"] if c.players[k].status == &"ok" else pin.get("fall", pin["stand"])
		var np := c.players[k].copy()
		np.body = stand
		c.players[k] = np
		c.changed_players = true
		var spots: Array[Dictionary] = c.s.spots.duplicate()
		for i in spots.size():
			if str(spots[i]["playerId"]) == id:
				var sp := spots[i].duplicate()
				sp["x"] = Run._cm(stand.x)
				sp["z"] = Run._cm(stand.z)
				sp["y"] = Run._cm(stand.y)
				sp["level"] = stand.level
				spots[i] = sp
		c.s.spots = spots
		c.events.append({"type": "dangerUnpinned", "t": c.t, "id": int(pin["rec"]), "playerId": id, "at": stand,
			"why": "healed" if np.status == &"ok" else String(np.status)})
	d.pins = pins

## Dark regions, closed doors and player effects whose time is over.
static func _expire(c: Ctx) -> void:
	var d := c.d
	var t := c.t
	var dark: Array = []
	for r: Array in d.dark:
		if t < float(r[5]) - EPS:
			dark.append(r)
	d.dark = dark
	var doors: Array = []
	for e: Array in d.doors:
		if t < float(e[5]) - EPS:
			doors.append(e)
		else:
			c.events.append({"type": "dangerDoor", "t": t, "id": int(e[6]), "level": int(e[0]), "ax": int(e[1]), "ay": int(e[2]),
				"bx": int(e[3]), "by": int(e[4]), "open": true})
	if doors.size() != d.doors.size():
		d.doors = doors
		d.dirty()
	var fx := {}
	for id: String in d.fx:
		if t < float(d.fx[id]["until"]) - EPS:
			fx[id] = d.fx[id]
	d.fx = fx

static func _index_of(players: Array[Run.RunPlayer], id: String) -> int:
	for i in players.size():
		if players[i].id == id:
			return i
	return -1

## What every kind may read this tick.
static func _tick(c: Ctx, inputs: Array[Run.PlayerInput], dt: float) -> Api.Tick:
	var s := c.s
	var d := c.d
	var k := Api.Tick.new()
	k.t = c.t
	k.dt = dt
	k.phase = s.phase
	k.place = place_of(s, c.ward)
	k.depth = s.depth
	k.plan = s.plan if c.ward == null else null
	k.ward = c.ward
	k.tuning = s.tuning
	k.floor_t = c.t - d.opened_at if d.opened_at >= 0.0 else -1.0
	k.events = c.events
	k.counting = s.seek != null and s.seek.counting
	k.solo_desk = s.solo_desk
	k.crew = Run.quota_crew(c.players)
	# Its feet only (level, x, z; y kept so the body is whole), never its mode, target or anything else.
	k._resident = Move.Body.make(s.orderly.body.x, s.orderly.body.z, s.orderly.body.level, s.orderly.body.y) if s.orderly != null and s.orderly.body != null else null
	var blink := Run.blinking(s)
	k._lit = func(level: int, x: float, z: float) -> bool:
		return not blink and not Effects.dark_at(d, level, x, z, c.t)
	k._shut = func() -> Array: return d.doors
	var input_of := {}
	for i in inputs:
		input_of[i.id] = i
	var last: Dictionary = d.last
	for p in c.players:
		var w := Api.Who.new()
		w.id = p.id
		w.body = p.body
		var inp: Run.PlayerInput = input_of.get(p.id)
		w.yaw = inp.yaw if inp != null else 0.0
		w.use = inp != null and inp.use
		if inp != null and inp.inv_op == &"lock" and inp.inv_arg != null:
			w.press = int(inp.inv_arg)
		if k.plan != null and p.body != null:
			w.cell = Move.cell_of(k.plan, p.body)
		var before: Move.Body = last.get(p.id)
		var moved := before != null and p.body != null and (before.level != p.body.level or absf(before.x - p.body.x) > 1e-6 or absf(before.z - p.body.z) > 1e-6)
		w.gait = inp.gait if inp != null else &"walk"
		w.speed = w.gait if moved else &"still"
		w.down = p.status == &"down"
		w.stance = &"crawl" if w.down else &"stand"
		w.out = p.status == &"out" or p.status == &"caught" or p.status == &"leftBehind"
		w.pinned = d.pins.has(p.id)
		w.aboard = p.aboard
		w.up = p.status == &"ok" and inp != null and not w.pinned
		w.front = _hidden_at(s, p.id)
		w.hidden = w.front != null
		var fm: Variant = d.fx.get(p.id + "|move")
		if fm is Dictionary:
			w.held_until = float(fm["until"])
		var fb: Variant = d.fx.get(p.id + "|blind")
		if fb is Dictionary:
			w.blind_until = float(fb["until"])
		k.players.append(w)
	return k

## The spot before the hide `id` sits in, or null.
static func _hidden_at(s: Run.RunState, id: String) -> Move.Body:
	if s.hiding != null:
		var h: Run.Hiding.HidePlayer = Run.Hiding.player_of(s.hiding, id)
		if h != null and h.phase == &"inside":
			return Run.Hiding.front_body(s.hiding, Run.Hiding.hide_of(s.hiding, h.hide))
	if s.seek != null:
		var sp: Run.Seek.SeekPlayer = Run.Seek.player_of(s.seek, id)
		if sp != null and sp.phase == &"inside":
			return Run.Seek.hide_front_body(s.seek.floor.plan, s.seek.floor.hide_by_id[sp.hide])
	return null

## Up players other than `except`: on their feet with nothing holding them, out of the car, and (DG0R4) sending input
## this tick, as Api.Who.up: a player who has dropped off is not someone who can come and help.
static func up_count(c: Ctx, except: String) -> int:
	var n := 0
	for p in c.players:
		if p.id != except and p.status == &"ok" and not p.aboard and not c.d.pins.has(p.id) \
				and (c.inputs == null or (c.inputs as Dictionary).has(p.id)):
			n += 1
	return n

# ---------------------------------------------------------------------------------------------
# The asks.

static func _ask(c: Ctx, op: StringName, rec: Dictionary, a: Array) -> bool:
	var s := c.s
	var d := c.d
	var t := c.t
	var rid := int(rec["id"])
	match op:
		&"noise":
			var at: Move.Body = a[0]
			var loud := float(a[1])
			if at == null or loud <= 0.0:
				return false
			d.heard.append([at.x, at.y, at.z, at.level, loud, str(a[2])])
			c.events.append({"type": "dangerNoise", "t": t, "id": rid, "kind": String(c.kind), "x": at.x, "y": at.y, "z": at.z,
				"level": at.level, "loud": loud, "by": str(a[2])})
			# DG0R3: the meter-only cause, on the event alone (never in `heard`), and only when given.
			if a.size() > 3 and str(a[3]) != "":
				c.events[c.events.size() - 1]["cause"] = str(a[3])
			return true
		&"dark":
			# From `from` (now, or announced up to DARK_LEAD ahead, so every screen darkens on time), until `until`.
			var from := clampf(float(a[6]) if a.size() > 6 and float(a[6]) >= 0.0 else t, t, t + DARK_LEAD)
			var until := float(a[5]) if is_extra(c.kind) else minf(float(a[5]), from + _f(s, &"danger.dark_max", DARK_MAX))
			if until <= from:
				return false
			var row := [int(a[0]), minf(a[1], a[3]), minf(a[2], a[4]), maxf(a[1], a[3]), maxf(a[2], a[4]), until, rid, from]
			var dark: Array = []
			for r: Array in d.dark:
				if not (int(r[6]) == rid and r.slice(0, 5) == row.slice(0, 5)):
					dark.append(r)
			dark.append(row)
			d.dark = dark
			return true
		&"end_dark":
			var kept := d.dark.filter(func(r: Array) -> bool: return int(r[6]) != rid)
			if kept.size() == d.dark.size():
				return false
			d.dark = kept
			return true
		&"close_edge":
			return _close_edge(c, rid, int(a[0]), int(a[1]), int(a[2]), int(a[3]), int(a[4]), float(a[5]), a.size() > 6 and bool(a[6]))
		&"open_edge":
			var doors: Array = []
			var found := false
			for e: Array in d.doors:
				if int(e[0]) == int(a[0]) and _same_edge(e, int(a[1]), int(a[2]), int(a[3]), int(a[4])):
					found = true
				else:
					doors.append(e)
			if not found:
				return false
			d.doors = doors
			d.dirty()
			c.events.append({"type": "dangerDoor", "t": t, "id": rid, "level": int(a[0]), "ax": int(a[1]), "ay": int(a[2]),
				"bx": int(a[3]), "by": int(a[4]), "open": true})
			return true
		&"solid":
			if c.ward != null:
				return false
			var solids := d.solids.duplicate()
			solids["%d:%d" % [rid, int(a[0])]] = [int(a[1]), minf(a[2], a[4]), minf(a[3], a[5]), maxf(a[2], a[4]), maxf(a[3], a[5])]
			d.solids = solids
			d.dirty()
			return true
		&"unsolid":
			var key := "%d:%d" % [rid, int(a[0])]
			if not d.solids.has(key):
				return false
			var solids := d.solids.duplicate()
			solids.erase(key)
			d.solids = solids
			d.dirty()
			return true
		&"screen":
			if c.ward != null:
				return false
			var screens := d.screens.duplicate()
			screens["%d:%d" % [rid, int(a[0])]] = [int(a[1]), minf(a[2], a[4]), minf(a[3], a[5]), maxf(a[2], a[4]), maxf(a[3], a[5])]
			d.screens = screens
			return true
		&"unscreen":
			var key := "%d:%d" % [rid, int(a[0])]
			if not d.screens.has(key):
				return false
			var screens := d.screens.duplicate()
			screens.erase(key)
			d.screens = screens
			return true
		&"hurt":
			# BC1: the Playroom's health (sim/run.gd health_of): 0 is down by it, as there.
			var id := str(a[0])
			var k := _index_of(c.players, id)
			var amount := float(a[1])
			if k < 0 or c.players[k].status != &"ok" or c.players[k].aboard or d.pins.has(id) or amount <= 0.0:
				return false
			var had := Run.health_of(s, id)
			var left := maxf(0.0, had - amount)
			if left <= 0.0 and (had >= Run.Seek.HEALTH_MAX or not s.downs):
				left = 1.0
			var health := s.health.duplicate()
			health[id] = left
			s.health = health
			Run.nerve_struck(s, id, 0.0)
			c.events.append({"type": "dangerHurt", "t": t, "id": rid, "playerId": id, "amount": had - left, "left": left, "at": c.players[k].body})
			if left <= 0.0:
				Run._go_down(s, c.players, k, t, &"health", c.events)
				c.changed_players = true
			return true
		&"startle":
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if k < 0 or c.players[k].status != &"ok" or not Run.shows_nerve(s):
				return false
			var nerve := s.nerve_readings.duplicate()
			nerve[id] = maxf(0.0, Run.nerve_of(s, id) - float(a[1]))
			Run.nerve_struck(s, id, float(nerve[id]) - Run.nerve_of(s, id))
			s.nerve_readings = nerve
			c.events.append({"type": "dangerStartle", "t": t, "id": rid, "playerId": id, "amount": float(a[1])})
			return true
		&"stumble", &"hold":
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if k < 0 or c.players[k].status != &"ok" or c.players[k].aboard or d.pins.has(id):
				return false
			var secs := clampf(float(a[1]), 0.0, _f(s, &"danger.hold_max", HOLD_MAX))
			if secs <= 0.0:
				return false
			var body := c.players[k].body
			var fx := d.fx.duplicate()
			fx[id + "|move"] = {"kind": op, "until": t + secs, "body": body}
			d.fx = fx
			c.events.append({"type": "dangerStumble" if op == &"stumble" else "dangerHold", "t": t, "id": rid, "playerId": id,
				"until": t + secs, "at": body})
			if op == &"stumble":
				_ask(c, &"noise", rec, [body, float(a[2]), id])
			return true
		&"blind":
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if k < 0 or c.players[k].status != &"ok":
				return false
			var secs := clampf(float(a[1]), 0.0, _f(s, &"danger.hold_max", HOLD_MAX))
			if secs <= 0.0:
				return false
			var fx := d.fx.duplicate()
			fx[id + "|blind"] = {"kind": &"blind", "until": t + secs, "body": null}
			d.fx = fx
			c.events.append({"type": "dangerBlind", "t": t, "id": rid, "playerId": id, "until": t + secs})
			return true
		&"push":
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if k < 0 or c.players[k].status != &"ok" or c.players[k].aboard or d.pins.has(id) or c.ward != null:
				return false
			var v := Vector2(float(a[1]), float(a[2])).limit_length(PUSH_MAX)
			var np := c.players[k].copy()
			var probe := s.copy()
			probe.dangers = d
			np.body = Run.move_in_run(probe, np.body, v.x, v.y, PLAYER_RADIUS)
			c.players[k] = np
			c.changed_players = true
			c.events.append({"type": "dangerPush", "t": t, "id": rid, "playerId": id, "at": np.body})
			return true
		&"pin":
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if not _active_ok(c, id, k):
				return false
			var at: Move.Body = a[2]
			var stand: Move.Body = a[3]
			if at == null or stand == null:
				return false
			var np := c.players[k].copy()
			np.body = at
			c.players[k] = np
			# A ledge: its own timer (secs) and the spot it falls to when nobody pulls them up in time.
			var ledge := StringName(a[1]) == &"ledge"
			var fall: Move.Body = a[5] if ledge and a.size() > 5 and a[5] != null else stand
			var secs := float(a[4]) if ledge and a.size() > 4 else -1.0
			if ledge and secs <= 0.0:
				return false
			var pins := d.pins.duplicate()
			pins[id] = {"style": StringName(a[1]), "at": at, "stand": stand, "fall": fall, "rec": rid}
			d.pins = pins
			var fx := d.fx.duplicate()
			fx.erase(id + "|move")
			fx.erase(id + "|blind")
			d.fx = fx
			c.events.append({"type": "dangerPinned", "t": t, "id": rid, "playerId": id, "style": String(a[1]), "at": at, "stand": stand,
				"fall": fall, "until": t + secs if ledge else t + Run.down_time(s)})
			Run._go_down(s, c.players, k, t, &"danger", c.events)
			if ledge:
				var down := s.down.duplicate()
				var dd: Run.Downed = (down[id] as Run.Downed).copy()
				dd.until = t + secs
				down[id] = dd
				s.down = down
				c.events[c.events.size() - 1]["until"] = dd.until
			c.changed_players = true
			return true
		&"send_out":
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if not _active_ok(c, id, k):
				return false
			Run._go_down(s, c.players, k, t, &"danger", c.events)
			# Out by the run's own rule on its next tick (the tape drops and the red spot is left there).
			var down := s.down.duplicate()
			var dd: Run.Downed = (down[id] as Run.Downed).copy()
			dd.until = t
			down[id] = dd
			s.down = down
			c.changed_players = true
			c.events.append({"type": "dangerOut", "t": t, "id": rid, "playerId": id})
			return true
		&"prompt":
			d.prompts.append([rid, str(a[0]), float(a[1])])
			return true
		&"lure":
			# DG0R4: the Minder's lure, the Playroom only (sim/seek.gd FloorInput.lures, read on the next run tick).
			var at: Move.Body = a[0]
			if at == null or c.ward != null or s.seek == null or float(a[1]) <= 0.0 or float(a[2]) <= 0.0:
				return false
			d.lures.append([at.x, at.z, at.level, float(a[1]), float(a[2])])
			return true
		&"cue":
			var at: Move.Body = a[1]
			if at == null:
				return false
			c.events.append({"type": "dangerCue", "t": t, "id": rid, "kind": String(c.kind), "cue": String(a[0]),
				"x": at.x, "y": at.y, "z": at.z, "level": at.level})
			return true
		&"found":
			# PZ1: `a[1]` drawers' worth of credits, by the run's own rule for a drawer's (never the floor quota).
			var k := _index_of(c.players, str(a[0]))
			if k < 0 or c.players[k].status != &"ok":
				return false
			var credits := roundi(float(a[1]) * drawer_worth(s))
			if credits <= 0:
				return false
			Run._add_found(s, str(a[0]), credits, FOUND_PIECE + rid, t)
			c.events.append({"type": "dangerFound", "t": t, "id": rid, "playerId": str(a[0]), "credits": credits})
			if d.kinds.has(&"playthings"):
				# PAY2: where the drawers hold more than the amount goes by, the same part of the amount as ever.
				_to_floor(s, str(a[0]), roundi(float(credits) * Run.fair_share(s, c.players)))
			return true
		&"work":
			# PZ5: [at, by, how much of the bar (0 to 1), how far their own meter shows it (m, 0: not now), how loud (0 to 1)].
			var at: Move.Body = a[0]
			if at == null or c.ward != null or s.seek == null:
				return false
			var made: Dictionary = {} if t - float(d.spell[0]) >= WORK_SPELL - EPS else (d.spell[1] as Dictionary).duplicate()
			var most := 0.0 if made.is_empty() else float(d.spell[2])
			made[str(a[1])] = float(made.get(str(a[1]), 0.0)) + float(a[2])
			var now := maxf(most, float(made[str(a[1])]))
			d.spell = [t if made.size() == 1 and most == 0.0 else float(d.spell[0]), made, now]
			d.works.append([str(a[1]), now - most, float(a[4])])
			if float(a[3]) > 0.0:
				c.events.append({"type": "dangerNoise", "t": t, "id": rid, "kind": String(c.kind), "x": at.x, "y": at.y, "z": at.z,
					"level": at.level, "loud": float(a[3]), "by": str(a[1])})
			return true
		&"earn":
			# PZ5: [player id, one part in so many of the floor's quota, which part of this record's]. The parts are rounded
			# up, so that many of them always fill it. Someone who is no longer up earns it for the floor and the day alone.
			var credits := ceili(float(s.floor_needed if s.quota and s.floor_needed > 0 else Run.find_base(s, c.players)) / maxf(1.0, float(a[1])))
			if credits <= 0:
				return false
			var k := _index_of(c.players, str(a[0]))
			if k >= 0 and c.players[k].status == &"ok":
				Run._add_found(s, str(a[0]), credits, FOUND_PIECE + rid * 10 + int(a[2]), t)
			elif s.day_lock:
				s.day_earned += float(credits)
			_to_floor(s, str(a[0]), credits)
			c.events.append({"type": "dangerFound", "t": t, "id": rid, "playerId": str(a[0]), "credits": credits})
			return true
		&"carton":
			# PZ1: one juice carton, as a search finds it. A full bag leaves it where it is (and says so as a pickup would).
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if k < 0 or c.players[k].status != &"ok":
				return false
			var item := String(Run.Findables.JUICE)
			if s.inventory:
				var added := Run.Inventory.add(Run.Inventory.bag_of(s.bags, id), item, 1, Run.inventory_limit(s, id))
				if added.added <= 0:
					c.events.append({"type": "invRefused", "t": t, "playerId": id, "op": "take", "why": "full"})
					return false
				var bags := s.bags.duplicate()
				bags[id] = added.bag
				s.bags = bags
			else:
				var items := s.items.duplicate()
				var mine: Dictionary = (items.get(id, {}) as Dictionary).duplicate()
				mine[item] = int(mine.get(item, 0)) + 1
				items[id] = mine
				s.items = items
			c.events.append({"type": "dangerCarton", "t": t, "id": rid, "playerId": id})
			return true
		&"flare":
			# PZ2: one flare, as any find goes into a bag. A full bag leaves it where it is.
			var id := str(a[0])
			var k := _index_of(c.players, id)
			if k < 0 or c.players[k].status != &"ok" or not _flares(s):
				return false
			var added := Run.Inventory.add(Run.Inventory.bag_of(s.bags, id), Run.Flare.ITEM, 1, Run.inventory_limit(s, id))
			if added.added <= 0:
				c.events.append({"type": "invRefused", "t": t, "playerId": id, "op": "take", "why": "full"})
				return false
			var bags := s.bags.duplicate()
			bags[id] = added.bag
			s.bags = bags
			c.events.append({"type": "dangerFlare", "t": t, "id": rid, "playerId": id})
			return true
	return false

## PZ5: credits onto the floor's amount, as a reading's are (sim/run.gd says the quota is met on its next tick).
static func _to_floor(s: Run.RunState, id: String, credits: int) -> void:
	if not s.quota:
		return
	s.floor_earned += float(credits)
	var by := s.floor_by.duplicate()
	by[id] = float(by.get(id, 0.0)) + float(credits)
	s.floor_by = by

## PZ2: whether this run's players carry flares, so one can be given.
static func _flares(s: Run.RunState) -> bool:
	return s.flare and s.inventory

## PZ1: what one drawer with credits holds on this floor, on average (sim/findables.gd's fill); with no findables, the
## same share of the floor's quota.
static func drawer_worth(s: Run.RunState) -> float:
	if s.find != null:
		var fill: Run.Findables.Fill = (s.find as Run.Findables.FindFloor).fill
		if fill != null and fill.credit_pieces > 0:
			return float(fill.credits) / float(fill.credit_pieces)
	return maxf(1.0, 0.03 * float(s.floor_needed) / Run.fair_share(s, s.players))

## Whether an active ask may take player `id` (index k): an active kind, not on the Ward, the down rule on, the
## player up, and someone else still up after.
static func _active_ok(c: Ctx, id: String, k: int) -> bool:
	if k < 0 or c.ward != null or not c.s.downs or not bool(info(c.kind).get("active", false)):
		return false
	var p := c.players[k]
	if p.status != &"ok" or p.aboard or c.d.pins.has(id):
		return false
	return up_count(c, id) >= 1

static func _same_edge(e: Array, ax: int, ay: int, bx: int, by: int) -> bool:
	return (int(e[1]) == ax and int(e[2]) == ay and int(e[3]) == bx and int(e[4]) == by) \
		or (int(e[1]) == bx and int(e[2]) == by and int(e[3]) == ax and int(e[4]) == ay)

static func _close_edge(c: Ctx, rid: int, level: int, ax: int, ay: int, bx: int, by: int, until0: float, passes := false) -> bool:
	var s := c.s
	var d := c.d
	var t := c.t
	if c.ward != null or s.plan == null or absi(ax - bx) + absi(ay - by) != 1 or not Floor.has_door(s.plan, level, ax, ay, bx, by):
		return false
	if until0 <= t or until0 > t + _f(s, &"danger.door_max", DOOR_MAX) + EPS:
		return false
	var cs := float(s.plan.cell_size)
	var mx := (ax + bx + 1) * 0.5 * cs
	var mz := (ay + by + 1) * 0.5 * cs
	for p in c.players:
		if p.body != null and p.body.level == level and Vector2(p.body.x - mx, p.body.z - mz).length() < DOOR_CLEAR + EPS:
			return false
	for o: Variant in [s.orderly, s.orderly2]:
		if o != null and o.body != null and o.body.level == level and Vector2(o.body.x - mx, o.body.z - mz).length() < DOOR_CLEAR + EPS:
			return false
	var doors: Array = []
	for e: Array in d.doors:
		if not (int(e[0]) == level and _same_edge(e, ax, ay, bx, by)):
			doors.append(e)
	var was := doors.size() != d.doors.size()
	var row: Array = [level, ax, ay, bx, by, until0, rid]
	if passes:
		row.append(true)
	doors.append(row)
	d.doors = doors
	d.dirty()
	if not was:
		c.events.append({"type": "dangerDoor", "t": t, "id": rid, "level": level, "ax": ax, "ay": ay, "bx": bx, "by": by, "open": false, "until": until0})
	return true

# ---------------------------------------------------------------------------------------------
# The Hanging Ward (net/host.gd): noises heard by the Rigger.

## The noises the last step made, as [Vector3 at, loud], for net/host.gd to hand the Rigger (Ward.hear_loud).
static func heard_on_ward(s: Run.RunState) -> Array:
	var out: Array = []
	if s.dangers == null:
		return out
	for h: Array in (s.dangers as DangerFloor).heard:
		out.append([Vector3(float(h[0]), float(h[1]), float(h[2])), float(h[4])])
	return out

# ---------------------------------------------------------------------------------------------
# The snapshot (net/host.gd world, Protocol "dg").

## The world's "dangers" block, or null (no dangers in the run, or nothing on this floor).
static func block(s: Run.RunState) -> Variant:
	if s.dangers == null:
		return null
	var d: DangerFloor = s.dangers
	if not d.showing() and d.prompts.is_empty():
		return null
	var r: Array = []
	for rec in d.records:
		r.append({"id": int(rec["id"]), "kind": String(rec["kind"]), "x": float(rec["x"]), "y": float(rec["y"]), "z": float(rec["z"]),
			"level": int(rec["level"]), "yaw": float(rec["yaw"]), "state": String(rec["state"]), "since": float(rec["since"]),
			"n": (rec["n"] as Array).duplicate()})
	var dark: Array = []
	for x: Array in d.dark:
		dark.append([x[0], x[1], x[2], x[3], x[4], x[5], x[7]])
	var doors: Array = []
	for e: Array in d.doors:
		doors.append(e.slice(0, 6))
	var solids: Array = []
	var keys: Array = d.solids.keys()
	keys.sort()
	for key: String in keys:
		solids.append((d.solids[key] as Array).duplicate())
	var fx: Array = []
	var ids: Array = d.fx.keys()
	ids.sort()
	for id: String in ids:
		fx.append([id.get_slice("|", 0), String(d.fx[id]["kind"]), float(d.fx[id]["until"])])
	var pins: Array = []
	ids = d.pins.keys()
	ids.sort()
	for id: String in ids:
		var at: Move.Body = d.pins[id]["at"]
		pins.append([id, String(d.pins[id]["style"]), at.x, at.y, at.z, int(d.pins[id]["rec"])])
	return {"r": r, "dark": dark, "doors": doors, "solids": solids, "fx": fx, "pins": pins, "prompts": d.prompts.duplicate(true)}

## Test channel: force record `id` into `state` at the next step. False when there is no such record or state.
static func force_state(s: Run.RunState, id: int, state: StringName) -> bool:
	if s.dangers == null:
		return false
	var d: DangerFloor = s.dangers
	for rec in d.records:
		if int(rec["id"]) == id:
			var kind := kind_of(StringName(rec["kind"]))
			if kind == null or not kind.states().has(state):
				return false
			var forced := d.forced.duplicate()
			forced[id] = state
			d.forced = forced
			return true
	return false
