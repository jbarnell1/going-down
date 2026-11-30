# PT4-HOST: the host sends the whole crew to another floor during a run (server/room.gd "moveTo", net/host.gd
# move_crew). Only ever called when a host asks; a run nobody moves never reaches this file, so nothing else changes.
#
# What a move does (the rules a host's move keeps; every choice is the game's existing rule for the case):
#  - The car collects everyone at once. Everyone in the run stands in the car on the chosen floor, on their feet:
#    a downed player is up again, an out or caught one is back, and whoever the car left out today comes along too.
#    A player who has left the game is marked out of the run again by the host on the next tick, as on any arrival.
#  - Leaving the floor is leaving it by the car (sim/run.gd _ride_down): readings still open close as the doors shut
#    (as at a BANK), every tape a player holds goes with them, and tapes lying on the floor are lost with the floor.
#  - The new floor is a normal arrival: its own plan from the day's seed and the depth (identical for every player),
#    its resident where it starts, its own quota, nobody down, the doors about to open. The day goes on: what the
#    crew has earned today still counts, and nothing is banked or wiped. A move is never a wipe and never counts as one.
#  - From the prison, or the car riding up to it, the night ends now: the crew arrives home if it was still riding,
#    the morning comes (sim/run.gd _morning) and the car takes the crew to the chosen floor instead of the first.
#  - A move to a floor of a later cycle counts the cycles before it as done (as a run started there does), never fewer.
#  - During the campaign's practice stop (the orientation prelude), the practice ends as its own car ends it and
#    the paid run begins (sim/run.gd _leave_orientation); the crew then arrives on the chosen floor.
# Refused (refusal): an ended run, a practice room on its own (no paid run after it), the prison itself (depth 0) or
# a floor below 1, and the floor the crew is already on (nothing to do; while riding the crew is on no floor, so any
# floor is fine).
extends RefCounted

const Run = preload("res://sim/run.gd")
const Dangers = preload("res://sim/dangers.gd")

## Why a move to `depth` is refused now, or "" when it is allowed.
static func refusal(s: Run.RunState, depth: int) -> String:
	if s == null or s.phase == &"ended":
		return "ended"
	if s.orientation and s.orientation_resume == null:
		return "practice"
	if depth < 1:
		return "depth"
	if depth == s.depth and s.phase != &"riding" and not Run.at_home(s):
		return "here"
	return ""

## The run after the move to `depth` at time `t` (a copy; `s0` is not changed). Appends what happened to `events`,
## last a "hostMoved" {from, depth, by}. `by`: the host's name, for the line every screen shows.
static func apply(s0: Run.RunState, depth: int, t: float, events: Array[Dictionary], by := "") -> Run.RunState:
	var s := s0.copy()
	var from := s.depth
	if s.terminal != null:
		# K1 (the judge's round two, MUST 1): a live contract, and an offer still open or taken, is void (nothing staked
		# is lost, nothing paid) and the halt ends, so no contract is ever judged on a floor it was not taken for.
		s.terminal = Run.Contract.moved(s.terminal, t, events)
	if s.orientation_resume != null:
		# The campaign's practice stop: it ends as its own car would end it (sim/run.gd _leave_orientation), with
		# everyone aboard, and the paid run begins on its first floor; from there the move goes on as from any floor.
		var crew_up: Array[Run.RunPlayer] = []
		for p in s.players:
			var np := p.copy()
			np.status = &"ok"
			crew_up.append(np)
		s = Run._leave_orientation(s, crew_up, t, events)
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	if s.phase == &"riding" and s.going_up:
		# Riding up: the day is already settled (the BANK or the wipe did it); the crew arrives home first.
		Run._arrive_home(s, players, t, events)
	var morning := Run.at_home(s)
	if morning:
		_end_night(s, players, t, events)
		Run._morning(s, players, t, events)
	else:
		_leave_floor(s, players, t, events)
	if morning and s.depth == depth:
		# The morning's car is already on the chosen floor (its first).
		s.players = players
	else:
		_arrive(s, players, depth, t, events)
	if Run.cycles_on(s):
		s.cycles_done = maxi(s.cycles_done, Run.Places.cycle_of(depth) - 1)
	events.append({"type": "hostMoved", "t": t, "from": from, "depth": depth, "by": by})
	return s

## The night cut short: what lights out and waking in the cells would have done (sim/run.gd _step_bed, _wake_in_cells).
static func _end_night(s: Run.RunState, players: Array[Run.RunPlayer], t: float, events: Array[Dictionary]) -> void:
	if s.deep_pockets and s.lights_out_t < 0.0:
		for id: String in s.wallets.keys():
			Run._settle_training(s, id, t, events)
	if s.shop and s.shop_state != null:
		if (s.shop_state as Run.Shop.ShopState).wake_until < 0.0:
			Run._wake_in_cells(s, players, t, events)
		var sh := (s.shop_state as Run.Shop.ShopState).copy()
		sh.wake_until = -1.0
		s.shop_state = sh

## Leaving a floor by the car with everyone aboard (sim/run.gd _ride_down, bank_reactor).
static func _leave_floor(s: Run.RunState, players: Array[Run.RunPlayer], t: float, events: Array[Dictionary]) -> void:
	# Readings still open close as the doors shut, as at the bell's BANK.
	var crew := s.crew
	for p in players:
		crew = Run.Instr.set_raised(crew, p.id, false)
	var crew_players: Array[Run.Instr.CrewPlayer] = []
	for p in players:
		crew_players.append(Run.Instr.CrewPlayer.make(p.id, p.body, p.status == &"ok" and not s.left_out.has(p.id)))
	var flush := s.copy()
	flush.crew = crew
	var no_entities: Array[Run.Instr.EntityTick] = []
	for _k in 20:
		var out := Run._crew_tick(flush, crew_players, no_entities, 0.1)
		flush.crew = out.crew
		for e in out.events:
			events.append(Run._with_t(e, t))
			if s.day_lock and e["type"] == "readingClosed":
				s.day_earned += float(e["value"])
	s.crew = flush.crew
	# Tapes lying on the floor are lost with it.
	if not s.crew.floor.is_empty():
		var lost: Array[Run.TapeLib.Tape] = []
		var lost_ids: Array = []
		for f in s.crew.floor:
			lost.append(f.tape)
			lost_ids.append(f.tape.id)
		events.append({"type": "floorTapesLost", "t": t, "tapes": lost_ids, "lostValue": Run.TapeLib.tape_value(lost)})
		var nc := s.crew.copy()
		nc.floor = []
		s.crew = nc
	# Everyone is collected: nobody is left down, out or left behind.
	s.down = {}
	if not s.left_out.is_empty():
		s.left_out = {}

## Arriving on floor `depth` with everyone in the car (sim/run.gd step_run, "Arriving on the next floor").
static func _arrive(s: Run.RunState, players: Array[Run.RunPlayer], depth: int, t: float, events: Array[Dictionary]) -> void:
	var f := Run._floor_for(s.seed, depth, s.deck, s.garden_search)
	var bodies := {}
	for i in players.size():
		var np := players[i].copy()
		np.body = Run._car_slot(f.car, i)
		np.status = &"ok"
		np.aboard = true
		np.side = null
		players[i] = np
		bodies[np.id] = np.body
	s.depth = depth
	s.plan = f.plan
	s.car = f.car
	s.orderly = Run._settled_resident(s, f.orderly)
	s.entity_id = f.entity_id
	if s.second_orderly:
		Run._spawn_second(s)
	Run._fix_starts(s)
	var nc := s.crew.copy()
	nc.members = []
	for m in s.crew.members:
		var nm := m.copy()
		nm.body = bodies.get(m.id, m.body)
		nm.active = true
		nc.members.append(nm)
	s.crew = nc
	s.phase = &"arriving"
	s.timer = Run.ARRIVE_DOOR_DELAY
	s.going_up = false
	s.empty_for = 0.0
	s.call = null
	s.blink = null
	s.lure = false
	s.held = false
	s.bell_left = 0.0
	s.hold_left = 0.0
	s.summary = null
	if not s.left_out.is_empty():
		s.left_out = {}
	Run._new_quota_floor(s, players)
	Run._new_down_floor(s)
	if s.dangers != null:
		# The dangers of the last floor (and anyone pinned by one) go with it; the next tick places this floor's.
		var c := Dangers.Ctx.new()
		c.s = s
		c.d = (s.dangers as Dangers.DangerFloor).copy()
		c.players = players
		c.events = events
		c.t = t
		Dangers._new_floor(c, "")
		s.dangers = c.d
	events.append({"type": "rodeDown", "t": t, "depth": depth, "bodies": bodies, "host": true})
	if s.deal != null:
		# ED1: an open card is passed; one taken on the ride holds on the floor the crew arrives on.
		s.deal = Run.Deal.arrive(s.deal, depth, s.day_index, t, events)
		if Run.Deal.holds(s.deal, &"express_awake", depth, s.day_index):
			Run._deal_wake(s, t, events)
	s.players = players
	Run._sync_seek(s)
	Run._sync_hiding(s)
	Run._sync_annex(s)
	Run._sync_garden(s)
	Run._sync_station(s)
