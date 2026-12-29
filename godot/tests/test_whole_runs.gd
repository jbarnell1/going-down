# Whole runs, small (tests/whole_runs.gd plays and checks; tools/whole_runs.gd plays hundreds): games begun as a player
# begins them, alone and as a crew, with bots that walk, search, record, ride home and spend, and the checks that go
# with every tick of it. Nothing here makes a run by hand.
extends RefCounted

const T = preload("res://tests/t.gd")
const Whole = preload("res://tests/whole_runs.gd")
const HostRules = preload("res://net/host_rules.gd")
const JsJson = preload("res://net/jsjson.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Session = preload("res://net/session.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Ward = preload("res://sim/ward/state.gd")

## What the home server starts with (net/host_rules.gd test_on).
const Switches = preload("res://tests/server_switches.gd")

func _game(seed: String, n: int, practice: bool) -> Whole.Game:
	var g := Whole.Game.new(seed, n, practice)
	g.begin()
	return g

func _said(g: Whole.Game) -> String:
	var out: Array[String] = []
	for f in g.faults:
		out.append(Whole.Game.fault_line(f))
	return "; ".join(out)

func _with_switches(play: Callable) -> void:
	var deck := Session.deck
	var on: Array[String] = HostRules.test_on.duplicate()
	for sw in Switches.all():
		if not HostRules.test_on.has(sw):
			HostRules.test_on.append(sw)
	play.call()
	HostRules.test_on.assign(on)
	Session.deck = deck

func test_a_game_alone_begins_inside_the_lift_of_the_floor_on_the_screen(t: T) -> void:
	_with_switches(func() -> void:
		var second := 0
		for i in 8:
			var g := _game("begin-%d" % i, 1, false)
			g.play(1, 3.2, true)
			t.eq(_said(g), "", "a game alone on seed begin-%d" % i)
			second += int(g.state().plan.skeleton != &"")
			g._close()
		t.check(second > 0 and second < 8, "both of the Clinic's layouts were begun on (the second on %d of 8)" % second)
		# Through the practice floor, as a new player goes.
		var p := _game("begin-0", 1, true)
		p.play(1, 24.0)
		t.eq(_said(p), "", "a game alone through the practice floor")
		t.check(p.floors.has("orientation") and p.floors.has("clinic"), "it played the practice floor and rode on: %s" % p.floors))

func test_a_crew_begins_together_on_one_floor(t: T) -> void:
	_with_switches(func() -> void:
		for i in 2:
			var g := _game("crew-%d" % i, 4 if i == 0 else 2, false)
			g.play(1, 9.0, true)
			t.eq(_said(g), "", "a crew on seed crew-%d" % i)
			t.check(g.floors.has("clinic"), "the crew came to the Clinic: %s" % g.floors)
			if i == 1:
				# A message of the host that the screen's decoder refuses is said at once, with the part it is.
				var line := g.bots[0].link.rc as Whole.Line
				var parsed := JsJson.parse(line.newest_text)
				var msg: Array = parsed.value
				(msg[3] as Array)[17] = [-1, 400]
				line.inbox = ["n%d|%s" % [line._epoch_joined, JsJson.stringify(msg)]]
				line.poll(g.now)
				_sees(t, g, "refused", "for its quota: [-1,400]", func() -> void: g._check_heard(g.state()))
			g._close())

func test_the_same_seed_gives_the_same_game(t: T) -> void:
	_with_switches(func() -> void:
		var a := _game("twice", 2, false)
		a.play(1, 12.0)
		var b := _game("twice", 2, false)
		b.play(1, 12.0)
		t.check(a.ticks == b.ticks and a.digest == b.digest, "the second pass of a seed went as the first (%d ticks and %d)" % [a.ticks, b.ticks])
		var c := _game("another", 2, false)
		c.play(1, 9.0)
		t.check(c.digest != a.digest, "another seed gives another game"))

## Every check of tests/whole_runs.gd is shown a game with that one thing wrong in it, and says so.
func test_every_check_sees_what_it_is_for(t: T) -> void:
	_with_switches(func() -> void:
		var g := _game("begin-0", 1, false)
		g.play(1, 6.0, true)
		t.eq(_said(g), "", "the game is sound before anything is spoiled")
		var s := g.state()
		var me: Run.RunPlayer = s.players[0]
		# A stretch of open floor well away from the lift.
		var ground := Whole.Ground.of(s)
		var stood := me.body
		for id in ground.star.get_point_ids():
			var at := ground.star.get_point_position(id)
			if at.y == 0.0 and Vector2(at.x - s.car.door_x, at.z - s.car.door_z).length() > 6.0:
				stood = Move.Body.make(at.x, at.z, 0, Move.feet_height(s.plan, 0, at.x, at.z))
				break
		var bot: Whole.Bot = g.bots[0]
		# In a piece of furniture, in a wall, under the floor, off the map.
		var boxes: PackedFloat64Array = Run.solids_in(s).boxes[0]
		me.body = Move.Body.make((boxes[0] + boxes[2]) / 2.0, (boxes[1] + boxes[3]) / 2.0, 0, 0.0)
		_sees(t, g, "body", "is inside", func() -> void: _ten(g, func() -> void: g._check_bodies(s)))
		me.body = Move.Body.make(stood.x, stood.z, stood.level, stood.y - 0.5)
		_sees(t, g, "body", "is not on the floor", func() -> void: _ten(g, func() -> void: g._check_bodies(s)))
		me.body = Move.Body.make(-3.0, 4.0, 0, 0.0)
		_sees(t, g, "body", "is off the map", func() -> void: _ten(g, func() -> void: g._check_bodies(s)))
		# A floor begun outside the lift.
		_sees(t, g, "lift", "outside the lift", func() -> void: g._check_arrival(s))
		me.body = stood
		# A screen that built another floor than the host's.
		var kept := s.plan
		s.plan = Places.generate("another seed", s.depth, s.deck)
		_sees(t, g, "screens", "is not the host's", func() -> void: g._check_screens(s))
		s.plan = kept
		# Money from nowhere, and a number that is none.
		s.wallets = {"me": Upgrades.UpgradeState.make(50)}
		g._check_numbers(s)
		s.wallets = {"me": Upgrades.UpgradeState.make(57)}
		_sees(t, g, "money", "adds up to", func() -> void: g._check_numbers(s))
		var earned := s.floor_earned
		s.floor_earned = NAN
		_sees(t, g, "numbers", "not a number", func() -> void: g._check_numbers(s))
		s.floor_earned = earned
		# A machine that pays what its plate does not print.
		g._stakes[9] = 100
		_sees(t, g, "odds", "its plate prints", func() -> void: g._check_pay({"machine": "wheel", "play": 9, "line": _first_line(&"wheel"), "pay": 12345}))
		# A thing out of reach.
		g._reach_queue.append(["a hide", 0.5, 0.5, 0, 0.6])
		_sees(t, g, "reach", "cannot be reached", func() -> void: g._step_reach(s))
		# A walker who gets nowhere.
		bot.body = me.body
		_sees(t, g, "stuck", "has not moved", func() -> void:
			for _i in 420:
				bot.want = Vector2(0.1, 0.0)
				bot._goal = Vector3(me.body.x + 5.0, 0, me.body.z)
				bot._watch_stuck(s, &"ok"))
		# A screen on which nothing comes any more, while the host goes on.
		_sees(t, g, "silent", "has taken nothing from the host", func() -> void:
			g._check_heard(s)
			g.now += 5.5
			g._check_heard(s))
		# Nobody left and nothing happens; a lift that never comes.
		me.status = &"out"
		_sees(t, g, "wipe", "nobody has been on their feet", func() -> void:
			g._check_life(s)
			g.now += 13.0
			g._check_life(s))
		me.status = &"ok"
		s.phase = &"coming"
		_sees(t, g, "phase", "the lift has been coming", func() -> void:
			g.now += 300.0
			g._check_life(s))
		g._close())

func _first_line(machine: StringName) -> String:
	for l: Dictionary in preload("res://sim/recreation.gd").plate_of(machine).get("lines", []):
		if l.get("pays") != null:
			return str(l.get("id", ""))
	return ""

func _ten(g: Whole.Game, what: Callable) -> void:
	g._bad.clear()
	for _i in 10:
		what.call()

func _sees(t: T, g: Whole.Game, kind: String, words: String, spoil: Callable) -> void:
	var before := g.faults.size()
	spoil.call()
	var found := false
	for i in range(before, g.faults.size()):
		found = found or (g.faults[i].kind == kind and str(g.faults[i].text).contains(words))
	t.check(found, "the %s check sees it (%s)" % [kind, words])

## A Ward with a friend in the web, and a bot that only notes where it wants to go.
class WebGame extends Whole.Game:
	var w: Ward = null
	func ward() -> Ward:
		return w

class WebBot extends Whole.Bot:
	var asked := Vector3.INF
	func _ward_go(to: Vector3, _d := 0.5) -> bool:
		asked = to
		return false

func test_the_way_to_a_friend_in_the_web_ends_on_the_ground_under_it(t: T) -> void:
	var g := WebGame.new("web", 2, false)
	g.w = Ward.new(183025961, {"version": 2, "spread": 1.1, "rise": 1.5, "lift_clear": true, "homes": 1, "stairs": 1})
	g.w.phase = &"away"
	g.w.webbed["c2"] = {"point": 0, "caughtAt": 0.0, "hangAt": 0.0, "said": false}
	var under: Vector3 = g.w.hang_points[0].at
	var b := WebBot.new(g, null, "c1", 0)
	b.ward = Whole.WardWalk.new(1, [])
	b.ward.model = g.w
	# A little more than the route's GOAL_RISE above the ground there, as on an exchange's step.
	b.body = Move.Body.make(under.x + 12.0, under.z, 0, under.y + Whole.WardRoute.GOAL_RISE + 0.003)
	var s := Run.RunState.new()
	s.phase = &"away"
	b._ward(s, {})
	t.check(b.asked != Vector3.INF, "not vacuous: it sets out for the friend")
	t.check(Vector2(b.asked.x - under.x, b.asked.z - under.z).length() < 0.01 and absf(b.asked.y - under.y) < 0.01,
		"to the ground under the web, not to its own height there: asked %s, the ground %s, itself %.3f up" % [b.asked, under, b.body.y])
	b.g = null
