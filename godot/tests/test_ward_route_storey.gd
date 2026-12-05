# PLAY2: the test channel's route through the Ward (client/ward/route.gd, main.gd `wardroute`) ends on the goal's storey
# when it is given the goal's feet height. In tools/play_late.mjs (seed 183025961, the playthrough's layout) Ann walked
# from the winch switch of house 5 to the call button in house 2; the flat route ended right over the button a storey up
# (y 3.90 against 0.85), where no call is in reach, and the call check failed.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Route = preload("res://client/ward/route.gd")

const OPTIONS := {"version": 2, "spread": 1.1, "rise": 1.5, "lift_clear": true, "homes": 1, "stairs": 1}
## Ann's spot by the winch switch in the playthrough (0.59 m from switch 0 of house 5).
const WINCH := Vector3(-20.51, 1.445428, -3.72)

func test_the_route_to_the_call_button_ends_on_its_storey(t: T) -> void:
	var w := Ward.new(183025961, OPTIONS)
	w.phase = &"away"
	w.bridge_lowered = true
	var goal := Vector2(w.station.x, w.station.z)
	var flat := Route.find(w, WINCH, goal, 0.45, 40000)
	var level := Route.find(w, WINCH, goal, 0.45, 40000, 0, null, w.station.y)
	t.note("station %s (house %d); flat route ends %s, with the height %s" % [str(w.station), w.station_house,
		str(flat[-1]) if not flat.is_empty() else "none", str(level[-1]) if not level.is_empty() else "none"])
	t.check(not flat.is_empty() and absf((flat[-1] as Vector3).y - w.station.y) > Route.GOAL_RISE,
		"not vacuous: without the height the route from the winch ends on another storey over the button")
	t.check(not level.is_empty(), "with the height a route is found")
	if level.is_empty():
		return
	var end: Vector3 = level[-1]
	t.check(absf(end.y - w.station.y) <= Route.GOAL_RISE, "and it ends on the button's storey (%.2f m off)" % absf(end.y - w.station.y))
	t.check(Vector2(end.x, end.z).distance_to(goal) < 0.45, "within the radius of the button (%.2f m)" % Vector2(end.x, end.z).distance_to(goal))
	t.check(end.distance_to(w.station) <= 0.45 + Route.GOAL_RISE, "close enough in 3D to stand at it (%.2f m)" % end.distance_to(w.station))
