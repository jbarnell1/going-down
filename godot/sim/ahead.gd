# SPD2: the next floor, made before the crew is there. Arriving at a floor used to do all of it in the one tick the car
# stops: the plan, its walls, its hiding places, the furniture's boxes and what each danger places, and nobody heard from
# the host for as long as it took. All of it follows from the seed and what the run already knows on the ride, so the host
# (net/host.gd _lay_ahead) does it a piece a tick while the car is still moving and its doors are shut.
#
# Nothing here decides anything. Each piece is the very function the arrival calls, and what it makes is either kept by the
# plan it belongs to or handed over once: the plan by Run._floor_for, to whoever asks for the same floor of the same seed;
# a danger's records by Dangers._laid_ahead, only if every single thing the kind is given is what it was given here. A
# guess that turns out wrong (the host moves the crew, a setting changes, somebody leaves on the ride) is thrown away and
# the arrival works that part out itself, as it always did.
extends RefCounted

const Run = preload("res://sim/run.gd")
const Dangers = preload("res://sim/dangers.gd")
const Floor = preload("res://sim/floor.gd")
const Walls = preload("res://sim/walls.gd")
const Hides = preload("res://sim/hides.gd")
const Playroom = preload("res://sim/playroom.gd")
const Findables = preload("res://sim/findables.gd")
const Ward = preload("res://sim/ward/state.gd")

## The run as it will stand on that floor, as far as it is known; its plan is null until the first piece is done.
var s: Run.RunState
## The Ward over that floor, or null; and what it is made from (its seed and its options), or [].
var ward: Ward = null
var _ward_of: Array = []
var _garden := false
var _next := 0
var _laying: Dangers.Laying = null

## `run`: the run now. `first_of`: the day whose first floor it is, or 0 for the next floor of today's ride. `ward_of`: the
## seed and the options of the Ward that floor will be, or [].
func _init(run: Run.RunState, depth: int, first_of: int, ward_of: Array) -> void:
	s = run.copy()
	s.plan = null
	s.depth = depth
	s.phase = &"arriving"
	_garden = s.garden_search
	if first_of > 0:
		s.day_index = first_of
		s.seed = Run.day_seed(s.base_seed, first_of)
		_garden = s.garden_search and s.resume_floors
	_ward_of = ward_of

## The next piece; false once there is nothing left.
func piece() -> bool:
	_next += 1
	match _next:
		1:
			var f := Run.make_ahead(s.seed, s.depth, s.deck, _garden)
			s.plan = f.plan
			s.car = f.car
		2:
			Floor.adjacency_of(s.plan)
			Walls.west_edge(s.plan, 0, 0, 0)
		3:
			Hides.hides_for(s.plan)
		4:
			if s.plan.place == &"playroom":
				Playroom.squeakers(s.plan)
		5:
			Run._floor_solids(s)
		6:
			if Run.finds_here(s):
				Findables.spots_for(s.plan, s.plan.seed, s.depth, s.garden_search)
		7:
			_laying = Dangers.draw(s, null) if s.dangers != null else null
		8:
			if _laying != null and Dangers.lay_ahead(_laying):
				_next -= 1
		9:
			if not _ward_of.is_empty():
				ward = Ward.new(_ward_of[0], _ward_of[1])
		10:
			_laying = Dangers.draw(s, ward) if s.dangers != null and ward != null else null
		11:
			if _laying != null and Dangers.lay_ahead(_laying):
				_next -= 1
		_:
			return false
	return true

## The Ward made here, if it is the one asked for; handed over once.
func take_ward(ward_seed: int, options: Dictionary) -> Ward:
	if ward == null or _ward_of != [ward_seed, options]:
		return null
	var w := ward
	ward = null
	return w
