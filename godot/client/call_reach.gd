# OD1: where the lift's call can be pressed, asked one way by everything on the screen. The host's own question is
# Run._at_call (sim/run.gd): within CALL_REACH of the car's doors on the car's level, or, on the Hanging Ward with its
# call (WC1), within CALL_REACH of the station's button and WARD_CALL_RISE of its height. at_call is that question
# with a slack added to the reach: Run.EPS asks exactly what the host asks (tests/prop_call_odds.gd proves the two
# agree on every floor), and -CLIENT_MARGIN asks it a little inside, so the "press to call" prompt never shows where
# the host would refuse the press (client/play_link.gd _can_call).
# North Star: "Odds are printed before a chance is taken." TX2: the odds of losing an upgrade are on the car's own fixed
# monitor (client/lift.gd LossOddsMonitor), where BANK and DOWN are chosen, and once only: the screen lists them
# (odds_on_hud, client/main.gd _show_day_lock) just in the Hanging Ward's car, which has no monitor.
extends RefCounted

const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const M = preload("res://sim/jsmath.gd")

## The screen's prompt is asked this far inside the host's reach (metres).
const CLIENT_MARGIN := 0.05

## Whether `b` is at the call button: `spot` is the Ward's station (Vector3, feet) or null for the car's doors.
static func at_call(b: Move.Body, car: Run.CarGeometry, spot: Variant, slack: float) -> bool:
	if spot is Vector3:
		var v: Vector3 = spot
		return M.hypot2(b.x - v.x, b.z - v.z) <= Run.CALL_REACH + slack and absf(b.y - v.y) <= Run.WARD_CALL_RISE
	return M.hypot2(b.x - car.door_x, b.z - car.door_z) <= Run.CALL_REACH + slack and b.level == car.level

## TX2: whether a player stands at the car's call panel (client/lift.gd), outside the car and in reach of its button, so
## that the screen does not say again what the panel says. Never on the Hanging Ward (`on_ward`): no panel is there.
## `s` the frame's snapshot (client/play_link.gd step), `car` the floor plan's car.
static func at_panel(s: Dictionary, car: Run.CarGeometry, on_ward: bool) -> bool:
	var me: Dictionary = s.get("me", {})
	if on_ward or car == null or me.is_empty() or str(me["status"]) != "ok" or bool(me["aboard"]):
		return false
	return at_call(Move.Body.make(float(me["x"]), float(me["z"]), int(me["level"]), float(me.get("y", 0.0))), car, null, Run.EPS)

## Whether the HUD shows the loss-odds rows: only on the Hanging Ward (`on_ward`), to a player on their feet whom the
## host has aboard its car (`latest` the host's newest world: the car there is the Ward's, not the floor plan's that the
## screen's own "aboard" measures).
static func odds_on_hud(s: Dictionary, latest: Variant, on_ward: bool) -> bool:
	var me: Dictionary = s.get("me", {})
	return on_ward and not me.is_empty() and bool(s.get("playing", false)) and str(me["status"]) == "ok" and host_aboard(latest, str(me.get("id", "")))

## Whether the host's newest world has player `id` aboard.
static func host_aboard(latest: Variant, id: String) -> bool:
	if not latest is Dictionary:
		return false
	for p: Variant in (latest as Dictionary).get("players", []):
		if p is Dictionary and str((p as Dictionary).get("id", "")) == id:
			return bool((p as Dictionary).get("aboard", false))
	return false
