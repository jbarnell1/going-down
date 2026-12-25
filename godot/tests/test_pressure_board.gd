# DP1, the crew is told what the floors below demand (client/pressure_board.gd; the lift's day monitor,
# client/lift.gd show_pressures; net/host.gd pressure_block in the prison). Checked:
#   1. the lines of floors 1 to 21 at the shipped settings, never more than four, each one row on the sheet and the
#      monitor, every letter drawn, no word that tells how a resident works; none on floors 1 to 7;
#   2. with each number turned back its line is gone, and the crew's size decides the two lines about helping and staying
#      together;
#   3. what the lines say is what the run does: revivals given, how many must stay together, the near light, the Tenant's
#      minutes, asked of a run that is stepped;
#   4. the sheet in the drawn prison: only with lines, readable from 3 m, on free wall, no shadow, no lamp;
#   5. through the host: the evening before floor 8 the sheet is there on every screen, late joiner's too; the ride's
#      lines are among the sheet's; before floor 4 there is neither, nor with the pressures off;
#   6. the monitor gives way for the ride and the unloading only, then has the day's rows again;
#   7. the game's own scene on floor 8 shows them, and the old line in the corner is gone.
# Deliberate breaks used (each went red, then green when undone): see the report of DP1.
extends RefCounted

const T = preload("res://tests/t.gd")
const Board = preload("res://client/pressure_board.gd")
const Pressures = preload("res://tests/prop_pressures.gd")
const Rig = preload("res://tests/cycles_rig.gd")
const Client = preload("res://net/client.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const Run = preload("res://sim/run.gd")
const Entity = preload("res://sim/entity.gd")
const Places = preload("res://sim/places.gd")
const Prison = preload("res://sim/prison.gd")
const Settings = preload("res://sim/settings.gd")
const Move = preload("res://sim/move.gd")
const PrisonView = preload("res://client/prison_view.gd")
const Main = preload("res://client/main.gd")
const GameScene = preload("res://main.tscn")
const LiftLook = preload("res://tests/test_lift_look.gd")

## Words on no wall and no monitor: each would tell how something that lives below works.
const TELLS: Array[String] = ["LOOK", "LOOKS", "LOOKING", "WATCH", "WATCHING", "SEE", "SEEN", "EYE", "EYES", "STARE", "BLINK",
	"SIGHT", "QUIET", "QUIETLY", "HUSH", "HEAR", "HEARS", "HEARD", "NOISE", "SOUND", "SILENCE", "RUN", "RUNNING", "HIDE", "HIDING",
	"COUNT", "COUNTS", "LISTEN", "BEHIND", "TURN", "MOVE", "MOVES", "DARK", "FOLLOW", "FOLLOWS"]
const FOUR: Array[String] = ["one", "two", "three", "four"]

static func _deck() -> Array:
	return Pressures.game(8, true).deck

static func _lines(depth: int, crew: int, given: Dictionary = {}) -> Array:
	return Array(Board.lines([depth], _deck(), Settings.make(given) if not given.is_empty() else null, crew))

# --- 1 and 2. The words. ---

func test_the_lines_of_every_floor(t: T) -> void:
	var two := ["LESS LIGHT NEAR YOU", "2 REVIVALS A FLOOR"]
	var three := ["BRING YOUR OWN LIGHT", "1 REVIVAL A FLOOR"]
	for depth in range(1, 22):
		var local := 1 + (depth - 1) % 7
		var want: Array = []
		if depth >= 8:
			want = (two if depth < 15 else three).duplicate()
			if local <= 2:
				want.append("STAY IN THREES")
			if local <= 5:
				want.append("TENANT IN %d MINUTES" % (8 if depth < 15 else 6))
		var got := _lines(depth, 4)
		t.eq(got, want, "floor %d, a crew of four" % depth)
		t.check(got.size() <= Board.MAX_LINES, "floor %d: at most four lines" % depth)

## Asking what the floors below demand leaves the default deck alone (once it did not: every run made afterwards in the
## same process without a deck of its own was given the whole game's).
func test_asking_changes_nothing_for_later_runs(t: T) -> void:
	var before: Array[StringName] = [Places.CLINIC]
	for depth: int in [8, 15]:
		_lines(depth, 4)
	t.eq(Run.deck_of([]), before, "the default deck")
	t.eq(Run.RunState.new().deck, before, "a new run's deck")

func test_every_line_fits_and_tells_nothing(t: T) -> void:
	var seen := {Board.HEADING: true}
	for crew in range(1, 9):
		for depth: int in [8, 10, 13, 15]:
			for given: Dictionary in [{}, {&"pressure.watchers": 7.0, &"pressure.heals": 9.0, &"pressure.tenant_minutes": 9.0}, {&"pressure.watchers3": 5.0, &"pressure.near_light": 0.5}]:
				for l: String in _lines(depth, crew, given):
					seen[l] = true
	t.check(seen.size() >= 9, "different lines tried: %s" % str(seen.keys()))
	for l: String in seen:
		t.check(l.length() <= Board.COLS and l.length() <= Lift.DAY_COLS, "%s is one row on the sheet and on the monitor" % l)
		for ch in l:
			t.check(ch == " " or PixelFont.known(ch), "%s: the font has %s" % [l, ch])
		for word in l.split(" "):
			t.check(not TELLS.has(word), "%s: %s tells how something works" % [l, word])

func test_a_number_turned_back_takes_its_line_away(t: T) -> void:
	for depth: int in [8, 15]:
		var c := "" if depth == 8 else "3"
		var whole := _lines(depth, 4)
		var off := {0: ["pressure.near_light", 4.0], 1: ["pressure.heals", 0.0], 2: ["pressure.watchers", 2.0], 3: ["pressure.tenant_minutes", 0.0]}
		for i: int in off:
			var want := whole.duplicate()
			want.remove_at(i)
			t.eq(_lines(depth, 4, {StringName(str(off[i][0]) + c): off[i][1]}), want, "floor %d with %s turned back" % [depth, off[i][0]])
		t.eq(_lines(depth, 4, {StringName("pressure.quota" + c): 1.0}), whole, "floor %d: the quota has no line of its own" % depth)
	t.eq(_lines(8, 4, {&"pressure.near_light": 4.0, &"pressure.heals": 0.0, &"pressure.watchers": 2.0, &"pressure.tenant_minutes": 0.0}), [], "all turned back: nothing at all")
	# Sooner only when it is sooner than the floors above.
	t.check(not _lines(8, 4, {&"tenant.minutes": 8.0}).has("TENANT IN 8 MINUTES"), "eight minutes everywhere is not news")
	t.eq(Board.NEAR_LIGHT, Main.NEAR_LIGHT_REACH, "the near light without the pressure is the screen's own")

func test_the_crew_decides(t: T) -> void:
	t.eq(_lines(8, 1), ["LESS LIGHT NEAR YOU", "TENANT IN 8 MINUTES"], "alone: nobody to help up, nobody to stay with")
	for n: int in [2, 3]:
		t.eq(_lines(8, n), ["LESS LIGHT NEAR YOU", "2 REVIVALS A FLOOR", "TENANT IN 8 MINUTES"], "%d: no more are needed than before" % n)
	t.eq(Array(Board.lines([8], _deck(), null, 4, false)), ["LESS LIGHT NEAR YOU", "STAY IN THREES", "TENANT IN 8 MINUTES"], "nobody can be helped up: no such line")

# --- 3. The words against a run that is stepped. ---

## The number in the first of `lines` holding `word`, or -1; "THREES" is 3.
static func _said(lines: Array, word: String) -> int:
	for l: String in lines:
		if l.contains(word):
			for w in l.split(" "):
				if w.is_valid_int():
					return int(w)
				for k: int in Board.GROUPS:
					if Board.GROUPS[k] == w:
						return k
	return -1

func test_what_is_said_is_what_the_run_does(t: T) -> void:
	for depth: int in [1, 8, 10, 15]:
		var lines := _lines(depth, 4)
		# Revivals: help the same one up until it is refused, six times at most.
		var rs := Pressures._heal_floor(depth, 4)
		var s: Run.RunState = rs[1]
		var given := 0
		for k in 6:
			var out := Pressures._down_and_help(rs[0], s)
			s = out[0]
			if Pressures._count(out[1], "healed") == 0:
				break
			given += 1
		t.eq(_said(lines, "REVIVAL"), given if given < 6 else -1, "floor %d: revivals said and given (%d)" % [depth, given])
		# Staying together: what one tick of the hunt needs, against floor 1's.
		if Places.place_at("x", depth, _deck()) == Places.CLINIC:
			var need := Pressures._need(depth, 4, true)
			t.eq(_said(lines, "STAY IN"), need if need > Pressures._need(1, 4, true) else -1, "floor %d: %d must stay together" % [depth, need])
		# The Tenant: how long the run's own clock is.
		var secs := Pressures._tenant_len(depth, true)
		t.eq(_said(lines, "TENANT"), roundi(secs / 60.0) if secs < 600.0 else -1, "floor %d: the Tenant's clock is %.0f s" % [depth, secs])
		# The near light: what the host tells every screen to draw.
		var block: Variant = Host.pressure_block(Pressures.game(depth, true).prepare(Run.create_run("dp1-light", Pressures.ids_of(4))))
		var reach := float((block as Dictionary)["light"]) if block is Dictionary else Main.NEAR_LIGHT_REACH
		t.eq(lines.has("LESS LIGHT NEAR YOU"), reach > 0.0 and reach < Main.NEAR_LIGHT_REACH, "floor %d: less light (%.1f m)" % [depth, reach])
		t.eq(lines.has("BRING YOUR OWN LIGHT"), reach <= 0.0, "floor %d: none (%.1f m)" % [depth, reach])

# --- 4. The sheet in the prison. ---

static func _prison() -> Level:
	var lv := Level.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(lv)
	lv.build(PrisonView.plain_plan(true), "prison")
	return lv

func test_the_sheet_on_the_wall(t: T) -> void:
	var lv := _prison()
	var b: Board = lv.get_meta(&"pressure_board")
	t.check(not b.visible and b.get_child_count() == 0, "nothing is on the wall until there is something to say")
	var lamps := lv.find_children("*", "Light3D", true, false).size()
	var lines := PackedStringArray(_lines(15, 4))
	b.show_lines(lines)
	t.check(b.visible and b.shown == lines, "the sheet says the four lines")
	t.eq(b.get_child_count(), 2, "a sheet and its backing")
	for mi: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		t.eq(mi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % mi.name)
	t.eq(lv.find_children("*", "Light3D", true, false).size(), lamps, "no lamp is added")
	# Readable from 3 m on the picture the game draws (480 x 270, 70 degrees high): a letter of the font is 7 rows.
	var rows_per_m := 270.0 / (2.0 * 3.0 * tan(deg_to_rad(35.0)))
	t.check(7.0 * Board.PX_M * rows_per_m >= 7.0, "a letter is %.1f rows of the picture from 3 m" % (7.0 * Board.PX_M * rows_per_m))
	# On the hall's north wall, wholly on the plain wall between two doors, under what hangs overhead, over the floor.
	var half := b.paper.x * 0.5 + Board.BACKING_LAP
	var top := b.position.y + b.paper.y * 0.5 + Board.BACKING_LAP
	var low := b.position.y - b.paper.y * 0.5 - Board.BACKING_LAP
	t.check(top < 2.4 and low > 0.7, "from %.2f to %.2f m up" % [low, top])
	var mine := AABB(Vector3(b.position.x - half, low, b.position.z), Vector3(half * 2.0, top - low, Board.BACKING_T + 0.01))
	t.check(mine.size.z < 0.05, "flat on the wall, out of the way of anybody walking by")
	var others := 0
	for mi: MeshInstance3D in lv.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or b.is_ancestor_of(mi):
			continue
		var tr := lv.global_transform.affine_inverse() * mi.global_transform
		for si in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
				idx = arrays[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				idx = PackedInt32Array(range(v.size()))
			for k in range(0, idx.size() - 2, 3):
				var box := AABB(tr * v[idx[k]], Vector3.ZERO).expand(tr * v[idx[k + 1]]).expand(tr * v[idx[k + 2]])
				# What stands in front of the sheet, or comes out of the wall through it.
				if box.grow(0.001).intersects(mine) and box.end.z > mine.position.z + 0.002:
					others += 1
					if others < 4:
						t.note("%s at %s" % [mi.name, str(box)])
	t.eq(others, 0, "nothing else is drawn where the sheet hangs")
	b.show_lines(PackedStringArray())
	t.check(not b.visible and b.shown.is_empty(), "and it is taken down again")
	lv.free()

# --- 5. Through the host. ---

static func _rules(depth: int, on := true) -> HostRules:
	return Pressures.game(depth, on, ["resume_floors_", "clinic_once_", "car_waits_", "day_lock_"] as Array[String])

## A crew that has banked floor `depth` and is home for the evening.
static func _evening(t: T, depth: int, on := true) -> Rig.Crew:
	var crew := Rig.Crew.new("dp1-%d" % depth, _rules(depth, on), FOUR, true)
	for c in crew.clients:
		c.floor_deck = crew.rules.deck
	crew.tick_for(0.3)
	_bank(crew)
	t.check(crew.tick_for(60.0, func() -> bool: return crew.host.state.depth == 0), "home from floor %d" % depth)
	crew.tick_for(0.5)
	return crew

static func _bank(crew: Rig.Crew) -> void:
	var s := crew.host.state.copy()
	var events: Array[Dictionary] = []
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	Run._bank(s, players, FOUR, s.t, events)
	s.players = players
	crew.host.state = s

static func _on_board(c: Client) -> Array:
	return Array(Board.board_lines(c.latest, c.floor_deck, c.tuning))

static func _on_monitor(c: Client) -> Array:
	return Array(Board.ride_lines(c.latest, c.floor_deck, c.tuning))

func test_the_evening_the_morning_and_the_ride(t: T) -> void:
	# Floor 6 finished and floor 7 too, as the Reactor's lift does it: tomorrow is floor 8.
	var crew := Rig.Crew.new("dp1-evening", _rules(5), FOUR, false)
	for c in crew.clients:
		c.floor_deck = crew.rules.deck
	crew.tick_for(0.3)
	var s := crew.host.state.copy()
	s.deepest_done = 7
	s.cycles_done = 1
	crew.host.state = s
	_bank(crew)
	t.check(crew.tick_for(60.0, func() -> bool: return crew.host.state.depth == 0), "home")
	crew.tick_for(0.5)
	t.eq(Board.next_start(crew.clients[0].latest), 8, "tomorrow is floor 8")
	var want := _lines(8, 4)
	for c in crew.clients:
		t.eq(_on_board(c), want, "%s's sheet the evening before floor 8" % c.id)
		t.eq(_on_monitor(c), [], "%s's lift says nothing at home" % c.id)
	# Somebody who joins now has only the newest snapshot, and reads the same.
	var late := Client.new(crew.net.connect_peer("late"), "host", "late", crew.now)
	late.floor_deck = crew.rules.deck
	crew.clients.append(late)
	crew.bodies.append(Vector3.ZERO)
	crew.held.append(false)
	crew.tick_for(1.0)
	t.check(late.latest is Dictionary and _on_board(late) == want, "the late joiner's sheet: %s" % (str(_on_board(late)) if late.latest is Dictionary else "no snapshot"))
	# The host turns a number back: the line goes from every screen.
	crew.host.set_tuning({&"pressure.heals": 0.0}, 1)
	crew.tick_for(1.0)
	t.check(not _on_board(late).has("2 REVIVALS A FLOOR") and _on_board(crew.clients[0]) == _on_board(late), "revivals turned back: %s" % str(_on_board(late)))
	crew.host.set_tuning({}, 2)
	crew.tick_for(1.0)
	# The morning: the lift says the same until everybody is out.
	crew.to_bed()
	t.check(crew.tick_for(90.0, func() -> bool: return crew.host.state.depth >= 1), "the morning")
	t.eq(crew.host.state.depth, 8, "on floor 8")
	crew.tick_for(0.3)
	for c in crew.clients:
		t.eq(_on_monitor(c), want, "%s's lift on the morning of floor 8 (%s)" % [c.id, crew.host.state.phase])
		t.eq(_on_board(c), [], "%s: no sheet off the prison" % c.id)
	# Down from floor 8: the second Clinic is passed, so the car is going to floor 10.
	Rig.ride_down(crew.host)
	var r := crew.host.state.copy()
	r.timer = 3.0
	crew.host.state = r
	crew.tick_for(0.5)
	t.eq(str(crew.host.state.phase), "riding", "on the ride")
	for c in crew.clients:
		t.eq(_on_monitor(c), _lines(10, 4), "%s's lift on the way to floor 10" % c.id)
	crew.tick_for(10.0, func() -> bool: return crew.host.state.depth == 10)
	t.eq(crew.host.state.depth, 10, "the car stops there")

func test_the_ride_says_only_what_the_sheet_said(t: T) -> void:
	for from: int in [8, 10, 13, 15, 17]:
		var w := {"depth": 0, "pressure": {}, "downs": {}, "cycle": Places.cycle_of(from), "day": {"result": {"kind": "made", "next_start": from}},
			"players": [{"id": "a", "active": true}, {"id": "b", "active": true}, {"id": "c", "active": true}, {"id": "d", "active": true}]}
		var sheet := Array(Board.board_lines(w, _deck(), null))
		t.check(not sheet.is_empty() and sheet.size() <= Board.MAX_LINES, "before floor %d: %s" % [from, str(sheet)])
		for d in range(from, Places.cycle_start(Places.cycle_of(from))):
			var ride := w.duplicate()
			ride.merge({"depth": d - 1, "phase": "riding", "day": {"result": null}}, true)
			for l: String in Board.ride_lines(ride, _deck(), null):
				t.check(sheet.has(l), "floor %d: %s was on the sheet before floor %d" % [d, l, from])
	# After a game over the next descent is floor 1's, whatever cycle the crew was in.
	t.eq(Board.next_start({"cycle": 3, "day": {"result": {"kind": "game_over"}}}), 1, "a game over: floor 1")

func test_floors_one_to_seven_and_pressures_off_see_nothing(t: T) -> void:
	for on: bool in [true, false]:
		var crew := _evening(t, 3, on)
		t.check(not crew.host.world().has("pressure"), "before floor 4: the host sends nothing new (pressures %s)" % on)
		t.eq(_on_board(crew.clients[0]), [], "and no sheet")
		crew.to_bed()
		crew.tick_for(90.0, func() -> bool: return crew.host.state.depth >= 1)
		crew.tick_for(0.3)
		t.eq(_on_monitor(crew.clients[0]), [], "nor a word in the lift on floor %d" % crew.host.state.depth)
	# Off, on floor 8 and on the evening after it.
	var off := _evening(t, 8, false)
	t.check(not off.host.world().has("pressure"), "pressures off: nothing is sent in the prison either")
	t.eq(_on_board(off.clients[0]), [], "and no sheet")

# --- 6. The monitor. ---

func test_the_monitor_gives_way_and_comes_back(t: T) -> void:
	var lift := LiftLook._game_car()
	var rows := PackedStringArray(["DAY EARNED 10 OF 600", "BANK LOCKED"])
	lift.show_day(rows)
	var day := lift.day_lines()
	var before := lift._day_img.get_data()
	lift.show_pressures(PackedStringArray(_lines(8, 4)))
	t.eq(Array(lift.day_lines()), _lines(8, 4), "the lines stand alone on it")
	t.check(lift._day_img.get_data() != before, "and are painted")
	lift.show_day(PackedStringArray(["DAY EARNED 20 OF 600", "BANK LOCKED"]))
	t.eq(Array(lift.day_lines()), _lines(8, 4), "a new day row does not push them off")
	lift.show_day(rows)
	lift.show_pressures(PackedStringArray())
	t.eq(lift.day_lines(), day, "then the day's rows are back")
	t.check(lift._day_img.get_data() == before, "painted as they were")
	lift.free()
	# At boarding, where a choice is made, it is the day's again.
	var w := {"depth": 8, "phase": "", "pressure": {}, "downs": {}, "players": [{"id": "a", "active": true}]}
	var on: Array = []
	for phase: String in ["arriving", "unloading", "away", "returning", "boarding", "riding"]:
		w["phase"] = phase
		if not Board.ride_lines(w, _deck(), null).is_empty():
			on.append(phase)
	t.eq(on, ["arriving", "unloading", "riding"], "when the lift says them")
	w["day"] = {"result": {"kind": "made"}}
	t.check(Board.ride_lines(w, _deck(), null).is_empty(), "not on the ride up")

# --- 7. The game's own scene. ---

static func _frames(game: Node, n: int) -> void:
	for i in n:
		game._process(1.0 / 60.0)
		OS.delay_usec(4000)

func test_the_game_shows_them(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate() as Main
	game.automated = true
	(Engine.get_main_loop() as SceneTree).root.add_child(game)
	game.start.playtest_available = true
	_frames(game, 20)
	game._open_playtest()
	game.start.press("8")
	var said: Array = []
	var corner := ""
	for i in 240:
		_frames(game, 1)
		if game.lift != null and not game.lift.pressure_lines.is_empty():
			said = Array(game.lift.day_lines())
		corner += game.inv_view.message
	t.eq(said, _lines(8, 1), "alone on floor 8: the lift's monitor")
	t.check(not corner.contains("LESS STABLE"), "and no line in the corner")
	# Home, with the first cycle done: the sheet.
	var host: Variant = (game.link.rc as LocalRoom).host
	var s: Run.RunState = host.state.copy()
	var events: Array[Dictionary] = []
	var players: Array[Run.RunPlayer] = s.players.duplicate()
	Run._bank(s, players, [LocalRoom.ME] as Array[String], s.t, events)
	s.players = players
	s.timer = 0.0
	host.state = s
	for i in 900:
		_frames(game, 1)
		if game.level != null and game.level.has_meta(&"pressure_board") and (game.level.get_meta(&"pressure_board") as Board).visible:
			break
	var sheet: Board = game.level.get_meta(&"pressure_board") if game.level != null and game.level.has_meta(&"pressure_board") else null
	t.check(sheet != null and sheet.visible, "home from floor 8: the sheet is up (depth %d, %s)" % [host.state.depth, host.state.phase])
	if sheet != null:
		t.eq(Array(sheet.shown), Array(Board.board_lines(game.link.client().latest, game.link.client().floor_deck, game.link.client().tuning)), "with the lines of the floors below")
		t.check(sheet.shown.has("LESS LIGHT NEAR YOU"), "among them the light: %s" % str(sheet.shown))
	t.check(game.lift == null or game.lift.pressure_lines.is_empty(), "and the lift at home says nothing")
	game.free()
	Session.deck = original
