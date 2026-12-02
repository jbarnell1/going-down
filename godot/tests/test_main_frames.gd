# POL2: the real game screen (client/main.gd in main.tscn) runs for real frames with a run in progress on every
# kind of floor the solo sandbox offers, walking, and raises no engine or script error. A per-frame error in main.gd
# slipped past every test once (each test built its piece alone); the runner (tests/run_tests.gd ErrorCounter) fails a
# test on any error logged while it runs, so this test only has to drive the frames and prove a run was on screen.
extends RefCounted

const T = preload("res://tests/t.gd")
const Game = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")

static func _frames(game: Node, n: int) -> void:
	for i in n:
		game._process(1.0 / 60.0)
		OS.delay_usec(4000)

static func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)

## Every sandbox floor (one of each place), from the title through the lift onto the floor, for a few seconds of frames
## with the player walking and turning.
## Break: a line in main.gd's _process that errors every frame (e.g. `var _b: int = [][1]`).
func test_the_game_screen_runs_real_frames_on_every_floor(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var tree := Engine.get_main_loop() as SceneTree
	var places := {}
	var picks: Array = []
	for d: Dictionary in LocalRoom.playtest_destinations("frames", Session.deck):
		var place := str(d["place"])
		if not places.has(place):
			places[place] = true
			picks.append(int(d["depth"]))
	t.check(picks.size() >= 5, "floors to try: %s" % str(picks))
	for depth: int in picks:
		var game := GameScene.instantiate() as Game
		game.automated = true
		tree.root.add_child(game)
		game.start.playtest_available = true
		_frames(game, 20)
		game._open_playtest()
		game.start.press(str(depth))
		_frames(game, 60)
		var ok := game.mode == "game" and not game.snap.is_empty() and game.level != null
		t.check(ok, "floor %d: a run is on screen (mode %s)" % [depth, game.mode])
		if ok:
			# Out of the car and about: walk, turn, walk.
			_key(KEY_W, true)
			_frames(game, 45)
			game.yaw += 1.4
			_frames(game, 30)
			_key(KEY_W, false)
			_key(KEY_SHIFT, true)
			_key(KEY_W, true)
			_frames(game, 30)
			_key(KEY_W, false)
			_key(KEY_SHIFT, false)
			_frames(game, 15)
			t.check(int(game.snap.get("depth", -1)) == depth or game.snap.has("depth"), "floor %d: still in the run" % depth)
		game.free()
	Session.deck = original
