# WA1: F at the Hanging Ward's call button. The button stands half a metre to two metres behind its room's inner door, so in every
# house both are in reach together in the doorway and a step inside. F used to do both at once there (the call was sent and the door
# shut) under a line that said the door alone. Proved in the real game scene (client/main.gd, headless, played alone, F through its own
# input): whatever the line under the crosshair says is what F does, and nothing else:
#   the look on the button: "CALL", the call is asked for once, and the door stays as it is, also while F is held;
#   the look elsewhere (or a wall or the shut door between): "CLOSE DOOR" or "OPEN DOOR", the door is worked, and no call.
extends RefCounted

const T = preload("res://tests/t.gd")
const Game = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const QuotaView = preload("res://client/quota_view.gd")
const WardView = preload("res://client/ward/view.gd")
const HostRules = preload("res://net/host_rules.gd")

static func _frames(game: Game, secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		game._process(0.016)
		OS.delay_msec(8)

static func _f(game: Game, down: bool) -> void:
	if down:
		Input.action_press("use")
	else:
		Input.action_release("use")
	var k := InputEventKey.new()
	k.pressed = down
	k.keycode = KEY_F
	k.physical_keycode = KEY_F
	game._input(k)

static func _look(game: Game, at: Vector3) -> void:
	var to := at - game.cam.global_position
	game.yaw = atan2(-to.x, -to.z)
	game.pitch = atan2(to.y, Vector2(to.x, to.z).length())

func test_f_is_what_the_line_says(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate() as Game
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	game.start.show_screen("playtest")
	game._select_playtest(str(HostRules.WARD_DEPTH))
	if not t.check(game.link != null and game.link.rc is LocalRoom, "the Ward was picked (%s)" % game.start.error):
		game.free()
		return
	game._test_port = 1   # (for its `wardat` alone: no port is opened)
	var lr := game.link.rc as LocalRoom
	for _k in 80:
		_frames(game, 0.25)
		if str(lr.host.state.phase) == "away" and game._ward_floor != null and game._ward_floor.call_spot() is Vector3:
			break
		if str(lr.host.state.phase) == "unloading" and game._ward_floor != null:
			var out: Vector3 = lr.host._ward_review.lift_door() + Vector3(0, 0, 1.6)
			game._ward_test_command(PackedStringArray(["wardat", str(out.x), str(out.y), str(out.z)]))
	if t.check(str(lr.host.state.phase) == "away", "on the Ward, the lift gone (%s)" % lr.host.state.phase):
		var ward: Variant = lr.host._ward_review
		var button: Vector3 = ward.station
		var h: Variant = ward.houses[ward.station_house]
		var door := Vector3.INF
		var k := -1
		for i: int in h.inner_doors.size():
			var at: Vector3 = h.to_world(h.inner_doors[i].at)
			if absf(at.y - button.y) < 0.6 and at.distance_to(button) < door.distance_to(button):
				door = at
				k = i
		var into := (Vector3(button.x, door.y, button.z) - door).normalized()
		var worked := false
		for row: Array in [["before the door", _place(ward, button, door, into, true)], ["by the door", _place(ward, button, door, into, false)], ["in the doorway", door], ["a step inside", door + into * minf(0.7, door.distance_to(button) - 0.4)]]:
			for on: bool in [true, false]:
				var at: Vector3 = row[1]
				if not at.is_finite() or (on and row[0] == "by the door"):
					continue
				game._ward_test_command(PackedStringArray(["wardat", str(at.x), str(at.y), str(at.z)]))
				_frames(game, 0.4)
				var goal := button + Vector3.UP * WardView.BUTTON.y
				_look(game, goal if on else game.cam.global_position * 2.0 - goal)
				_frames(game, 0.3)
				var said: String = game.hud.prompt
				var was: int = h.inner_open[k]
				var asked: int = _calls(game)
				_f(game, true)
				_frames(game, 0.5)
				_f(game, false)
				_frames(game, 0.3)
				var got: Array = [said, _calls(game) - asked, int(h.inner_open[k] != was)]
				var tag := "%s, the look %s the button" % [row[0], "on" if on else "away from"]
				if on:
					t.eq(got, [QuotaView.CALL_PROMPT, 1, 0], "%s: F is the button's" % tag)
				else:
					t.check(said in ["F   CLOSE DOOR", "F   OPEN DOOR"] and got[1] == 0, "%s: F is the door's (%s)" % [tag, got])
					# (A door does not shut on whoever stands in it.)
					if row[0] == "by the door":
						worked = got[2] == 1
		t.check(worked, "and by the door it is worked")
	Input.action_release("use")
	game.free()
	Session.deck = deck

## A place where the door and the button are both in reach and no hide is (its F comes first): with the button in sight and before the
## door for `seen`, else anywhere clear of the door's leaf, where it shuts.
static func _place(ward: Variant, button: Vector3, door: Vector3, into: Vector3, seen: bool) -> Vector3:
	for out: float in [0.85, 0.75, 0.65]:
		for k in 24:
			var at := door - into.rotated(Vector3.UP, TAU * k / 24.0) * out
			if ward.walk_clear(at, at) and Vector2(at.x - button.x, at.z - button.z).length() < 2.0 and int(ward.hide_in_reach(at)[0]) < 0 \
					and (not seen or ((at - door).dot(into) < 0.0 and ward._walls_clear(at, button))):
				return at
	return Vector3.INF

static func _calls(game: Game) -> int:
	return game.link.client().events.filter(func(e: Dictionary) -> bool: return str(e.get("type", "")) in ["callRefused", "called"]).size()
