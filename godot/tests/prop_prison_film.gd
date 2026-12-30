# RF1: the Reactor's film, once a crew has carried it home, can be watched in the prison on every later visit of the
# same run, whatever brought them home: another banked floor, a wipe, a game over. The deck's block used to be dropped
# with the first change of floor. Checked with the home server's own room (tests/drop_net.gd), real clients, and the
# prison's deck itself (client/reactor_station.gd) on the first one's screen: what stands there, what it says, what E does.
#  - Without the tape an empty deck says so, on the visit straight after the Reactor only, and plays nothing.
#  - Not in a new run, not from too far away, and never a block of it on another floor.
#  - A film still running as the crew leaves is over: for the host, on the screen, and on the next visit.
extends RefCounted

const T = preload("res://tests/t.gd")
const DropNet = preload("res://tests/drop_net.gd")
const RoomClient = preload("res://net/room_client.gd")
const Host = preload("res://net/host.gd")
const Review = preload("res://net/reactor_review.gd")
const Archive = preload("res://sim/reactor_archive.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const SR = preload("res://sim/station_floor.gd")
const Deck = preload("res://client/reactor_station.gd")

const MISSED := "Cassette left below. It can be recovered on a later visit."
const STORED := "Cassette stored. Play it now or leave it here."
const REWOUND := "Cassette rewound. No full viewing recorded."
const PLAYING := "Playing recovered cassette."
const LOGGED := "Full playback logged for your crew. Cassette ready to replay."

## What the deck asks of the game round it (client/main.gd), over one real client.
class Screen extends Node:
	class Link:
		var rc: RoomClient
		func client() -> Variant:
			return rc.client
		func my_id() -> String:
			return rc.my_id
	var link: Variant = Link.new()
	var level: Node3D
	var snap := {}
	var _esc_menu := false
	var _depth := -99

	## The floor this client's newest world is on: a new one each time it changes, as the game builds them.
	func follow(body: Variant) -> void:
		var latest: Variant = link.rc.client.latest if link != null and link.rc.client != null else null
		if latest == null:
			return
		if int(latest["depth"]) != _depth:
			_depth = int(latest["depth"])
			if level != null:
				level.free()
			level = Node3D.new()
			if _depth == 0:
				level.set_meta(&"prison", true)
			add_child(level)
		snap = {"me": {"x": body.x, "z": body.z}} if body != null else {}

var t: T
var net: DropNet.Net
var crew: Array[RoomClient] = []
var use := {}
var call_now := {}
var game: Screen
var deck: Deck
## Floors a block was seen on that are neither the prison nor a Reactor.
var strays := {}

# ---------------------------------------------------------------------------------------------
# The evening's steps.

func _host() -> Host:
	return net.room.host

func _tick() -> void:
	var h := _host()
	if h == null:
		return
	_hurry(h.state)
	for rc in crew:
		var w: Variant = rc.client.latest if rc.client != null else null
		if w is Dictionary and w.has("reactor") and int(w["depth"]) != 0 and int(w["depth"]) % Places.CYCLE_FLOORS != 0:
			strays[int(w["depth"])] = true
	if game != null:
		game.follow(h._players[crew[0].my_id].body if h._players.has(crew[0].my_id) else null)
		deck._process(0.02)

## The waits made short: the ride, the car's way here, its bell, the night. What happens at their ends is the game's.
func _hurry(s: Run.RunState) -> void:
	if s.phase == &"riding":
		s.timer = minf(s.timer, 0.3)
	elif s.phase == &"coming" and s.call != null:
		s.call.next_at = minf(s.call.next_at, s.t)
		if s.call.stop_until != null:
			s.call.stop_until = minf(s.call.stop_until, s.t)
	elif s.phase == &"boarding":
		s.bell_left = minf(s.bell_left, 1.0)
	if s.lights_out_t >= 0.0:
		s.lights_out_t = minf(s.lights_out_t, s.t - Run.Day.LIGHTS_OUT_SECONDS)
	if s.shop_state != null and s.shop_state.wake_until >= 0.0:
		s.shop_state.wake_until = minf(s.shop_state.wake_until, s.t + 0.3)

func _run(secs: float, ok: Callable = Callable()) -> bool:
	return net.run(secs, func() -> bool:
		_tick()
		return ok.is_valid() and bool(ok.call()))

func _wait(secs: float, ok: Callable, what: String) -> bool:
	return t.check(_run(secs, ok), "%s (floor %d, %s)" % [what, _host().state.depth, _host().state.phase])

func _open(seed: String, first: int) -> bool:
	net = DropNet.Net.new(seed, false)
	net.room.quota = false
	net.room.first_depth = first
	crew = []
	_join("Ann")
	_join("Bob")
	return _begin()

func _begin() -> bool:
	for rc in crew:
		rc.set_ready(true)
	net.run(0.3)
	net.room._begin(net.now)
	return _wait(10.0, func() -> bool: return crew.all(func(rc: RoomClient) -> bool:
		return rc.client != null and rc.client.playing and rc.client.latest != null), "the run is on")

func _join(who: String) -> RoomClient:
	var rc := net.join(who)
	net.run(5.0, func() -> bool: return rc.status == "lobby" or rc.status == "running")
	net.doing[rc] = func(lf: Variant) -> void:
		lf.use = use.get(rc.my_id, false)
		lf.call = call_now.get(rc.my_id, false)
	crew.append(rc)
	return rc

func _look() -> void:
	game = Screen.new()
	game.link.rc = crew[0]
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	deck = Deck.new()
	game.add_child(deck)
	_run(0.1)

func _close() -> void:
	if game != null:
		game.free()
	game = null
	deck = null
	net.stop()
	# The clients' callables hold this test, which holds them.
	net.doing.clear()
	crew.clear()

func _put(rc: RoomClient, b: Move.Body) -> void:
	_host()._place(rc.my_id, b, _host().state.depth, _host().state)

func _home() -> bool:
	return _host().state.depth == 0 and _host().state.plan.place == Places.PRISON and _host().state.phase != &"riding"

## Ann takes the tape off its table; the power is back.
func _take_the_tape() -> bool:
	var sf: SR.StationFloor = _host().state.station
	_put(crew[0], Move.Body.make(sf.tape.x, sf.tape.z, 0, 0.0))
	_run(0.3)
	use[crew[0].my_id] = true
	_run(0.4)
	use.clear()
	return t.eq((_host().state.station as SR.StationFloor).cassette_holder, crew[0].my_id, "Ann has the tape")

## The car called, everyone in it, up to the prison.
func _bank() -> bool:
	if _host().state.station != null:
		(_host().state.station as SR.StationFloor).power = SR.Power.RESTORED
		(_host().state.station as SR.StationFloor).restored_at = _host().state.t
	for i in crew.size():
		_put(crew[i], Run.car_body(_host().state.car, -1.0, -0.8 + 0.8 * i))
	if not _wait(30.0, func() -> bool: return _host().state.phase == &"away", "the car leaves them there"):
		return false
	_host().state.floor_needed = 0
	_host().state.assignments = false
	call_now[crew[0].my_id] = true
	_run(3.0, func() -> bool: return _host().state.phase != &"away")
	call_now.clear()
	if not _wait(60.0, func() -> bool: return _host().state.phase == &"boarding", "the car is back"):
		return false
	for i in crew.size():
		_put(crew[i], Run.car_body(_host().state.car, 2.0 + i * 0.5, -1.0))
	return _wait(90.0, _home, "home by the car") and _settle()

func _wipe() -> bool:
	_run(0.5)
	for i in _host().state.players.size():
		var p: Run.RunPlayer = _host().state.players[i].copy()
		p.status = &"out"
		_host().state.players[i] = p
	return _wait(60.0, _home, "home by a wipe") and _settle()

func _settle() -> bool:
	return _run(0.6) or true

func _sleep() -> bool:
	var ids: Array[String] = []
	for p in _host().state.players:
		ids.append(p.id)
	for rc in crew:
		_put(rc, Run.bunk_body(_host().state.plan, ids, rc.my_id))
	_run(0.2)
	for rc in crew:
		use[rc.my_id] = true
	var ok := _wait(60.0, func() -> bool: return _host().state.depth != 0, "the morning")
	use.clear()
	return ok

func _misses(n: int) -> void:
	var d: Run.Day.DayState = _host().state.day_state.copy()
	d.misses = n
	_host().state.day_state = d

# ---------------------------------------------------------------------------------------------
# The deck.

func _at_deck(rc: RoomClient, off := 0.8) -> void:
	_put(rc, Move.Body.make(Review.STATION_POSITION.x, Review.STATION_POSITION.z + off, 0, 0.0))
	_run(0.3)

func _ticket(rc: RoomClient) -> int:
	var a := _host()._station_archive
	return int(a.tickets[rc.my_id].ticket) if a != null and a.tickets.has(rc.my_id) else 0

func _ask(rc: RoomClient, op: String, ticket := 0) -> void:
	rc.reactor_screening(op, ticket)
	_run(0.3)

func _press_e() -> void:
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_E
	k.physical_keycode = KEY_E
	deck._input(k)
	_run(0.4)

## Everybody's screen in this prison has the deck, with nobody watching; too far away is refused, each one near it is
## taken, and can stop it.
func _works(tag: String) -> void:
	for i in crew.size():
		var rc := crew[i]
		var w: Dictionary = rc.client.latest
		if not t.check(w.has("reactor"), "%s: %s's screen has the deck" % [tag, DropNet.NAMES[i]]):
			continue
		t.check(w["reactor"]["lift"] and w["reactor"]["archive"]["recovered"], "%s: with the film in it" % tag)
		t.eq((w["reactor"]["archive"]["playing"] as Dictionary).size(), 0, "%s: nobody watches unasked" % tag)
		_at_deck(rc, 2.2)
		_ask(rc, "watch")
		t.eq(_ticket(rc), 0, "%s: too far away is refused" % tag)
		_at_deck(rc)
		_ask(rc, "watch")
		if t.check(_ticket(rc) != 0, "%s: %s may watch" % [tag, DropNet.NAMES[i]]):
			for o in crew:
				t.check((o.client.latest["reactor"]["archive"]["playing"] as Dictionary).has(rc.my_id), "%s: every screen knows who watches" % tag)
			_ask(rc, "skip", _ticket(rc))
			t.eq(_ticket(rc), 0, "%s: and stop it" % tag)
		_at_deck(rc, 2.2)

## Ann at the deck: it stands there, E opens it, it says `words` and offers `button`.
func _says(tag: String, words: String, button: String) -> void:
	t.check(is_instance_valid(deck.station) and deck.station.get_parent() == game.level, "%s: the deck stands in the prison" % tag)
	_at_deck(crew[0])
	t.eq(deck.prompt_line(), "E  USE PRISON CASSETTE DECK", "%s: its prompt" % tag)
	t.eq(deck.hint.text, "", "%s: and no second line beside it" % tag)
	t.check(not deck.open and not deck.screen.video.is_playing(), "%s: it waits to be asked" % tag)
	_press_e()
	t.check(deck.open, "%s: E opens it" % tag)
	t.eq(deck.screen.status.text, words, "%s: what it says" % tag)
	t.eq(deck.screen.button.text, button, "%s: what E does" % tag)

## Straight after a Reactor left without its tape: everybody's screen has the deck, empty; it says so, and nobody can
## play anything.
func _missed(tag: String) -> void:
	for i in crew.size():
		var rc := crew[i]
		var w: Dictionary = rc.client.latest
		if not t.check(w.has("reactor"), "%s: %s's screen has the deck" % [tag, DropNet.NAMES[i]]):
			continue
		t.check(w["reactor"]["lift"] and not w["reactor"]["archive"]["recovered"], "%s: with no film in it" % tag)
		_at_deck(rc)
		_ask(rc, "watch")
		t.eq(_ticket(rc), 0, "%s: %s's watch is refused" % [tag, DropNet.NAMES[i]])
	_at_deck(crew[0], 2.2)
	t.eq(deck.hint.text, "", "%s: from further off no line claims a cassette" % tag)
	_says(tag, MISSED, "Play tape  [E]")
	t.check(deck.screen.button.disabled, "%s: its button is off" % tag)
	_press_e()
	t.check(_ticket(crew[0]) == 0 and not deck.playing() and deck.screen.status.text == MISSED, "%s: E plays nothing" % tag)
	_at_deck(crew[0], 2.2)

func _none(tag: String) -> void:
	for i in crew.size():
		t.check(not crew[i].client.latest.has("reactor"), "%s: no deck on %s's screen" % [tag, DropNet.NAMES[i]])
	_at_deck(crew[0])
	if deck != null:
		t.check(not deck.nearby and not deck.hint.visible and not is_instance_valid(deck.station), "%s: none stands there" % tag)
	_ask(crew[0], "watch")
	t.eq(_ticket(crew[0]), 0, "%s: nothing to watch" % tag)

# ---------------------------------------------------------------------------------------------

func test_the_film_can_be_watched_on_every_visit(t_: T) -> void:
	t = t_
	if _open("film-again", 7) and _take_the_tape():
		_look()
		_ask(crew[0], "watch")
		t.eq(_ticket(crew[0]), 0, "on the Reactor's floor there is nothing to watch")
		_evening()
	t.eq(strays.keys(), [], "no other floor ever had a block of it")
	_close()

func _evening() -> void:
	_misses(0)
	if not _bank():
		return
	_works("first visit")
	_says("first visit", STORED, "Play tape  [E]")
	_press_e()
	t.eq(deck.screen.status.text, PLAYING, "first visit: E plays it")
	t.check(deck.playing() and _ticket(crew[0]) != 0, "first visit: and the host knows")
	_press_e()
	t.eq(_ticket(crew[0]), 0, "first visit: E again skips")
	t.eq(deck.screen.status.text, REWOUND, "first visit: after a skip")
	_press_e()
	var left := _ticket(crew[0])
	t.check(left != 0 and deck.playing(), "first visit: and it plays again after the skip")

	# The host sends them all to floor 8 out of the middle of it: nobody has walked away from the deck.
	crew[0].move_to(8)
	if not _wait(10.0, func() -> bool: return _host().state.depth == 8, "on floor 8"):
		return
	_run(0.5)
	t.eq(_host()._station_archive.tickets.size(), 0, "left in the middle: nobody watches any more")
	t.check(not deck.open and not deck.screen.video.is_playing() and deck.screen.ticket == 0, "left in the middle: the film is off, its sound too")
	_ask(crew[0], "end", left)
	_ask(crew[0], "watch")
	t.eq(_ticket(crew[0]), 0, "on floor 8 there is nothing to watch")
	if not _bank():
		return
	t.eq(_ticket(crew[0]), 0, "second visit: it has not begun by itself")
	_ask(crew[0], "end", left)
	t.check(not _host()._station_archive.discovered, "second visit: the abandoned playing counts for nothing")
	_join("Cy")
	if not _wait(10.0, func() -> bool: return crew[2].client != null and crew[2].client.latest != null, "Cy is let in"):
		return
	_run(0.5)
	_works("second visit, one who joined late too")
	_says("second visit", STORED, "Play tape  [E]")

	# The whole of it, watched by the one who joined.
	_at_deck(crew[2])
	_ask(crew[2], "watch")
	var whole := _ticket(crew[2])
	_ask(crew[2], "end", whole)
	t.check(not _host()._station_archive.discovered, "a film just begun is not a full viewing")
	(_host()._station_archive.tickets[crew[2].my_id] as Dictionary)["at"] = _host().state.t - Archive.FILM_SECONDS + 1.0
	_run(1.0)
	_ask(crew[2], "end", whole)
	t.check(_host()._station_archive.discovered and _ticket(crew[2]) == 0, "at its end it is one")
	t.eq(deck.screen.status.text, LOGGED, "and Ann's open deck says so")
	if not _sleep() or not _wipe():
		return
	_works("after a wipe")
	_says("after a wipe", LOGGED, "Replay tape  [E]")
	# Again to its end, on Ann's own deck this time.
	_press_e()
	t.eq(deck.screen.status.text, PLAYING, "after a wipe: E plays it again")
	if t.check(_ticket(crew[0]) != 0, "after a wipe: the host knows"):
		(_host()._station_archive.tickets[crew[0].my_id] as Dictionary)["at"] = _host().state.t - Archive.FILM_SECONDS
		deck.screen.natural_end()
		_run(0.4)
		t.eq(_ticket(crew[0]), 0, "after a wipe: at its end it is over")
		t.eq(deck.screen.status.text, LOGGED, "after a wipe: and may be played once more")

	# A second Reactor, the tape already home, and nobody comes back from it.
	crew[0].move_to(14)
	if not _wait(10.0, func() -> bool: return _host().state.depth == 14 and _host().state.station != null, "on floor 14"):
		return
	_run(0.5)
	t.check(not crew[0].client.latest["reactor"]["lift"], "the second Reactor is itself, not the old one")
	t.check(not deck.nearby and not deck.hint.visible, "and has no deck")
	_misses(2)
	if not _wipe():
		return
	t.eq(str((_host().state.day_result as Dictionary).get("kind", "")), "game_over", "the third missed day is the game over")
	_works("game over by a wipe")
	_says("game over by a wipe", LOGGED, "Replay tape  [E]")
	if not _sleep():
		return
	t.eq(_host().state.depth, 1, "the campaign starts again at floor 1")
	if not _wipe():
		return
	_works("the same run after its game over")

	# A new run, in the same room, with the same people.
	net.room._end_run()
	net.room.fixed_seed = "film-another"
	if not _begin():
		return
	if not _wipe():
		return
	_none("a new run")

func _go(depth: int) -> bool:
	crew[0].move_to(depth)
	var ok := _wait(10.0, func() -> bool: return _host().state.depth == depth, "on floor %d" % depth)
	_run(0.5)
	return ok

## Home from the Reactor without the tape: the empty deck says so on that one visit; a later Reactor's tape mends it.
func test_without_the_tape_the_deck_says_so_once(t_: T) -> void:
	t = t_
	if _open("film-none", 1):
		_look()
		_left_below()
	t.eq(strays.keys(), [], "no other floor ever had a block of it")
	_close()

func _left_below() -> void:
	if not _wipe():
		return
	_none("before any Reactor")
	if not _go(7) or not _bank():
		return
	_missed("home without the tape")
	_join("Cy")
	if not _wait(10.0, func() -> bool: return crew[2].client != null and crew[2].client.latest != null, "Cy is let in"):
		return
	_run(0.5)
	_missed("home without the tape, one who joined late too")
	if not _go(2) or not _wipe():
		return
	_none("after another trip")
	if not _go(14) or not _wipe():
		return
	_none("nobody came back from a Reactor, the tape still there")
	if not _go(7) or not _take_the_tape() or not _bank():
		return
	_works("the tape brought home later")
	_says("the tape brought home later", STORED, "Play tape  [E]")
	_press_e()
	t.eq(deck.screen.status.text, PLAYING, "the tape brought home later: E plays it")

## The other way to a game over: a third short day, with the film in hand.
func test_a_game_over_brought_home_with_the_film(t_: T) -> void:
	t = t_
	if _open("film-short", 7) and _take_the_tape():
		_look()
		_misses(2)
		if _bank():
			t.eq(str((_host().state.day_result as Dictionary).get("kind", "")), "game_over", "a third short day is the game over")
			_works("game over by a short day")
			if _sleep() and _wipe():
				_works("the visit after it")
	_close()
