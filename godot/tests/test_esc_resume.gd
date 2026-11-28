# PT4-ESC: RESUME on the Esc menu gives the game back (the owner's playtest of 27 Nov: "Clicking resume on the esc
# menu doesn't bring back the game, you get stuck in esc."). The fault: the menu's card stayed painted over the
# game after it closed. A canvas item keeps the last picture it drew until it is drawn again, and nothing redrew the
# menu once it was no longer shown (client/esc_menu.gd `shown`). Proved here:
#   1. the menu alone: showing it shows the node, and no longer showing it hides the node, so no old card stays on
#      screen whatever was drawn last;
#   2. the real game scene (client/main.gd, headless, played alone with the mouse handled as a player's): in the run,
#      while down, while out, and in the prison, the menu opened with Esc, every settings tab visited, then left by a
#      click on RESUME, by Enter on RESUME and by Esc again: each time the card is gone from the screen (the node
#      hidden), the game's menu flag is off, the walking keys move the player again, and the mouse is asked for again.
extends RefCounted

const T = preload("res://tests/t.gd")
const Game = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const EscMenu = preload("res://client/esc_menu.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const SettingsTabs = preload("res://client/settings_tabs.gd")

func test_the_card_leaves_the_screen_when_the_menu_closes(t: T) -> void:
	var m: Control = EscMenu.new()
	m.shown = true
	t.check(m.visible, "shown: the card is on screen")
	m.shown = false
	t.check(not m.visible, "no longer shown: the card is off the screen (its last picture with it)")
	m.shown = true
	t.check(m.visible, "shown again: back on screen")
	m.free()

static func _game() -> Game:
	var game := GameScene.instantiate() as Game
	game.automated = true   # before _ready: no saved face, hints, tape, brightness or settings file
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	return game

static func _key(game: Game, code: Key) -> void:
	for pressed: bool in [true, false]:
		var k := InputEventKey.new()
		k.pressed = pressed
		k.keycode = code
		k.physical_keycode = code
		game._input(k)

static func _click(game: Game, at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	game._input(mv)
	for pressed: bool in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.position = at
		game._input(mb)

static func _frames(game: Game, n := 3) -> void:
	for i in n:
		game._process(0.016)

## The player's status set on the host (as the test channel's `down` does), then frames until the screen has it.
static func _set_status(game: Game, status: StringName) -> String:
	var lr := game.link.rc as LocalRoom
	for p in lr.host.state.players:
		if p.id == game.link.my_id():
			p.status = status
	for i in 120:
		game._process(0.016)
		if str(game.snap.get("me", {}).get("status", "")) == str(status):
			break
		OS.delay_msec(10)
	return str(game.snap.get("me", {}).get("status", ""))

## Esc opens the menu; SETTINGS and every tab (Q and E) visited; Esc back to the top. True when the menu showed.
static func _open_and_visit(t: T, game: Game, tag: String) -> void:
	_key(game, KEY_ESCAPE)
	_frames(game)
	var m := game.esc_menu
	t.check(m.shown and m.visible and game.hud.menu_on and game._esc_menu, "%s: Esc opens the menu" % tag)
	t.check(game._esc_menu_shown(), "%s: the walking keys are the menu's while it shows" % tag)
	m.sel = (m.describe()["rows"] as Array).find("settings")
	_key(game, KEY_ENTER)
	var seen: Array = []
	for i in SettingsTabs.TABS.size():
		seen.append(m.tab_id())
		_key(game, KEY_E)
		_frames(game, 1)
	t.eq(seen, Array(SettingsTabs.TABS), "%s: every settings tab visited" % tag)
	_key(game, KEY_ESCAPE)
	_frames(game, 1)
	t.check(m.page == "top" and m.shown, "%s: Esc from the tabs is the menu's top again" % tag)

## After a way out: the card is off the screen, the menu flags are off, the keys walk the player again.
static func _check_back(t: T, game: Game, tag: String) -> void:
	_frames(game)
	var m := game.esc_menu
	t.check(not m.shown and not m.visible, "%s: the card is gone from the screen (shown %s, on screen %s)" % [tag, m.shown, m.visible])
	t.check(not game.hud.menu_on and not game._esc_menu and not game.t_menu, "%s: the game's menu is off" % tag)
	Input.action_press("forward")
	var inp: Dictionary = game._game_input(0.016)
	Input.action_release("forward")
	t.eq(float(inp["f"]), 1.0, "%s: W walks the player again" % tag)
	t.eq(Game.esc_resume_mode(game.automated, Input.MOUSE_MODE_VISIBLE), Input.MOUSE_MODE_CAPTURED, "%s: the mouse is taken again" % tag)

static func _every_way_out(t: T, game: Game, where: String) -> void:
	# A click on RESUME (the mouse over it first, as a player's would be).
	_open_and_visit(t, game, "%s, click" % where)
	var rects: Array = game.esc_menu.layout(game.esc_menu.size)["rows"]
	_click(game, (rects[0] as Rect2).get_center())
	_check_back(t, game, "%s: a click on RESUME" % where)
	# Enter on RESUME.
	_open_and_visit(t, game, "%s, enter" % where)
	game.esc_menu.sel = 0
	_key(game, KEY_ENTER)
	_check_back(t, game, "%s: Enter on RESUME" % where)
	# Esc again at the top.
	_open_and_visit(t, game, "%s, esc" % where)
	_key(game, KEY_ESCAPE)
	_check_back(t, game, "%s: Esc at the top" % where)

func test_every_way_out_gives_the_game_back(t: T) -> void:
	var original_deck := Session.deck
	var game := _game()
	game._play_alone()
	t.check(game.mode == "game" and game.link != null, "played alone: in the run")
	# From here the menu and the mouse work as a player's do (automation keeps the mouse free and the menu up).
	game.automated = false
	_frames(game, 6)
	var snap: Dictionary = game.snap
	_every_way_out(t, game, "in the run (depth %d, %s)" % [int(snap.get("depth", -1)), str(snap.get("phase", "?"))])
	t.eq(_set_status(game, &"down"), "down", "the player is down")
	_every_way_out(t, game, "while down")
	t.eq(_set_status(game, &"out"), "out", "the player is out")
	_every_way_out(t, game, "while out")
	_set_status(game, &"ok")
	# The prison: the floor picker's depth 0 (the sandbox), the same menu over it.
	game.automated = true
	_key(game, KEY_F6)
	game.start.press("0")
	game.automated = false
	_frames(game, 6)
	t.check(game.mode == "game" and int(game.snap.get("depth", -1)) == 0, "in the prison (depth %d)" % int(game.snap.get("depth", -1)))
	_every_way_out(t, game, "in the prison")
	game.automated = true
	game.link = null
	game.free()
	Session.deck = original_deck
