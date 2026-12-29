# WA1: F at the Hanging Ward's call button. The button stands half a metre to two metres behind its room's inner door, so in every
# house both are in reach together in the doorway and a step inside. F used to do both at once there (the call was sent and the door
# shut) under a line that said the door alone. Proved in the real game scene (client/main.gd, headless, played alone, F through its own
# input): whatever the line under the crosshair says is what F does, and nothing else:
#   the look on the button: "CALL", the call is asked for once, and the door stays as it is, also while F is held;
#   the look elsewhere (or a wall or the shut door between): "CLOSE DOOR" or "OPEN DOOR", the door is worked, and no call.
#   And at an exchange (F at its crank, held) the same: the look on the crank and a door in reach, "HOLD F  CRANK", it is cranked
#   through and no door moves; the look elsewhere, the door's.
# EV1: by a hide and a door both in reach the same: the look on the furniture, the hide's line, into it and no door moves; in it, the
#   way out and no door's line; the look elsewhere, the door's line, the door is worked and nobody hides.
extends RefCounted

const T = preload("res://tests/t.gd")
const Game = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const QuotaView = preload("res://client/quota_view.gd")
const WardView = preload("res://client/ward/view.gd")
const WardHides = preload("res://client/ward/hides_view.gd")
const HideView = preload("res://client/hide_view.gd")
const HostRules = preload("res://net/host_rules.gd")
const Rules = preload("res://sim/dangers/wrong_address.gd")
const WrongView = preload("res://client/dangers/wrong_address_view.gd")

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

## The real game on the Ward, alone, the lift gone; null (and it is said) when it does not come to that.
static func _on_the_ward(t: T) -> Game:
	var game := GameScene.instantiate() as Game
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	game.start.show_screen("playtest")
	game._select_playtest(str(HostRules.WARD_DEPTH))
	if not t.check(game.link != null and game.link.rc is LocalRoom, "the Ward was picked (%s)" % game.start.error):
		game.free()
		return null
	game._test_port = 1   # (for its `wardat` alone: no port is opened)
	var lr := game.link.rc as LocalRoom
	for _k in 80:
		_frames(game, 0.25)
		if str(lr.host.state.phase) == "away" and game._ward_floor != null and game._ward_floor.call_spot() is Vector3:
			break
		if str(lr.host.state.phase) == "unloading" and game._ward_floor != null:
			var out: Vector3 = lr.host._ward_review.lift_door() + Vector3(0, 0, 1.6)
			game._ward_test_command(PackedStringArray(["wardat", str(out.x), str(out.y), str(out.z)]))
	if not t.check(str(lr.host.state.phase) == "away", "on the Ward, the lift gone (%s)" % lr.host.state.phase):
		game.free()
		return null
	return game

static func _exchange(lr: LocalRoom) -> String:
	return str(Rules.parts_of(lr.host.state.dangers.records)[0]["state"])

static func _cranked(lr: LocalRoom) -> float:
	return float(Rules.parts_of(lr.host.state.dangers.records)[0]["n"][Rules.BEFORE])

## Every door of the Ward as the host has it: the front doors, then the inner ones.
static func _doors(ward: Variant) -> Array:
	return [ward.requested_doors.duplicate(), ward.houses.map(func(h: Variant) -> Array: return Array(h.inner_open))]

func test_f_at_the_crank_is_the_cranks(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	var game := _on_the_ward(t)
	if game != null:
		var lr := game.link.rc as LocalRoom
		var ward: Variant = lr.host._ward_review
		var rec: Dictionary = Rules.parts_of(lr.host.state.dangers.records)[0]
		var hub := Rules.hub_of(rec)
		var spot := Vector3.INF
		for i in 400:
			var at := Vector3(hub.x + 0.15 * float(i % 20 - 10), float(rec["y"]), hub.z + 0.15 * float(i / 20 - 10))
			var eye := at + Vector3.UP * 1.65
			var door: Array = ward._inner_door_near(at)
			if eye.distance_to(hub) < Rules.REACH - 0.1 and ward.walk_clear(at, at) and ward._walls_clear(at + Vector3.UP, Vector3(hub.x, at.y + 1.0, hub.z)) and int(ward.hide_in_reach(at)[0]) < 0 \
					and (int(door[0]) >= 0 or Rules.Weight.door_near(ward, at)):
				spot = at
				break
		if t.check(spot.is_finite(), "somebody can stand with the crank and a door both in reach"):
			game._ward_test_command(PackedStringArray(["wardat", str(spot.x), str(spot.y), str(spot.z)]))
			_frames(game, 0.4)
			_look(game, hub)
			_frames(game, 0.3)
			t.eq(game.hud.prompt, WrongView.CRANK, "the look on the crank: the line says so")
			# F gone down with the look elsewhere is the door's, and stays so: a look at the crank under it turns nothing.
			var before := _doors(ward)
			_look(game, game.cam.global_position * 2.0 - hub)
			_frames(game, 0.3)
			_f(game, true)
			_frames(game, 0.3)
			_look(game, hub)
			_frames(game, 1.2)
			t.eq([game.hud.prompt, _exchange(lr), _cranked(lr), _doors(ward) != before], [WrongView.CRANK, "lit", 0.0, true], "F from the door, then a look at the crank: the door was worked, the crank stands")
			_f(game, false)
			_frames(game, 0.3)
			var was := _doors(ward)
			_f(game, true)
			# A look behind on the way: it stops; the look back goes on, F still down and not pressed again.
			for _k in 40:
				_frames(game, 0.1)
				if _exchange(lr) == "turning":
					break
			_look(game, game.cam.global_position * 2.0 - hub)
			_frames(game, 0.5)
			t.eq([_exchange(lr), _doors(ward) == was], ["lit", true], "a look behind: nobody turns it, and F does not go over to the door")
			_look(game, hub)
			for _k in 60:
				_frames(game, 0.2)
				if _exchange(lr) == "done":
					break
			_f(game, false)
			_frames(game, 0.3)
			t.eq([_exchange(lr), _doors(ward) == was], ["done", true], "F held to the end: it is through, and no door has moved")
			_look(game, game.cam.global_position * 2.0 - hub)
			_frames(game, 0.3)
			t.check(game.hud.prompt in ["F   CLOSE DOOR", "F   OPEN DOOR"], "the look elsewhere: the door's line (%s)" % game.hud.prompt)
		Input.action_release("use")
		game.free()
	Session.deck = deck

## Where somebody stands with a hide and an inner door both in reach, no crank and no button: [the place, the hide's middle, house, door].
static func _by_a_hide(ward: Variant, call_at: Vector3, crank: Vector3) -> Array:
	for i: int in ward.houses.size():
		var h: Variant = ward.houses[i]
		for d: int in h.inner_doors.size():
			var door: Vector3 = h.to_world(h.inner_doors[d].at)
			for k in 120:
				var at := door + Vector3(0.85 - 0.1 * float(k / 24), 0, 0).rotated(Vector3.UP, TAU * float(k % 24) / 24.0)
				if at.distance_to(call_at) < 3.5 or at.distance_to(crank) < 3.5 or not ward.walk_clear(at, at) or ward._inner_door_near(at) != [i, d]:
					continue
				var pick: Array = WardHides.near(ward, at, null)
				if int(pick[0]) != i:
					continue
				var middle: Vector3 = h.to_world((h.hides[int(pick[1])].box as AABB).get_center())
				# (Never on the edge of the door's reach. The door is not behind the furniture: a look away from the one is not on the other.)
				if ward._walls_clear(at + Vector3.UP, Vector3(middle.x, at.y + 1.0, middle.z)) and Vector2(middle.x - at.x, middle.z - at.z).length() > 0.3:
					return [at, middle, i, d]
	return []

func test_f_by_a_hide_and_a_door(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	var game := _on_the_ward(t)
	if game != null:
		var lr := game.link.rc as LocalRoom
		var ward: Variant = lr.host._ward_review
		var spot := _by_a_hide(ward, ward.station, Rules.hub_of(Rules.parts_of(lr.host.state.dangers.records)[0]))
		if t.check(not spot.is_empty(), "somebody can stand with a hide and a door both in reach"):
			var at: Vector3 = spot[0]
			var hide: Vector3 = spot[1]
			game._ward_test_command(PackedStringArray(["wardat", str(at.x), str(at.y), str(at.z)]))
			_frames(game, 0.4)
			_look(game, hide)
			_frames(game, 0.3)
			var was := _doors(ward)
			t.eq([game.hud.prompt, game.hud.seek_note], ["", HideView.HIDE_PROMPT], "the look on the furniture: the hide's line")
			_f(game, true)
			_frames(game, 0.6)
			_f(game, false)
			_frames(game, 0.4)
			t.eq([ward.hidden.size(), _doors(ward) == was], [1, true], "F: in it, and no door has moved")
			t.eq([game.hud.prompt, game.hud.seek_note], ["", "F  GET OUT"], "in it: the way out, and no door's line")
			_f(game, true)
			_frames(game, 0.6)
			_f(game, false)
			_frames(game, 0.4)
			t.eq([ward.hidden.size(), _doors(ward) == was], [0, true], "F again: out, and no door has moved")
			game._ward_test_command(PackedStringArray(["wardat", str(at.x), str(at.y), str(at.z)]))
			_frames(game, 0.4)
			_look(game, game.cam.global_position * 2.0 - Vector3(hide.x, game.cam.global_position.y, hide.z))
			_frames(game, 0.3)
			t.check(game.hud.prompt in ["F   CLOSE DOOR", "F   OPEN DOOR"], "the look elsewhere: the door's line (%s)" % game.hud.prompt)
			_f(game, true)
			_frames(game, 0.6)
			_f(game, false)
			_frames(game, 0.4)
			t.eq([ward.hidden.size(), _doors(ward) != was], [0, true], "F: the door is worked, and nobody hides")
		Input.action_release("use")
		game.free()
	Session.deck = deck

func test_f_is_what_the_line_says(t: T) -> void:
	var deck := Session.deck
	Session.deck = Places.FULL
	var game := _on_the_ward(t)
	if game != null:
		var lr := game.link.rc as LocalRoom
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
