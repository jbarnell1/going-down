# PY4, the lamp and the flares for who plays alone (net/local_room.gd flare_on, lamp_on). The owner, 26 Dec, asked
# whether you should get them when you play alone: "Yes, alone too". Proved here:
#   1. On with the game's deck; `flare=0`, `lamp=0`, another deck, the practice floor and a floor picked to try: as before.
#   2. The real room for one player: the lamp's key lights it while the instrument is up, a flare comes into the hands on
#      the floor, is thrown, is used up, and stops the Clinic's Orderly, by the same rules as a crew's on the server.
#   3. The residents that see light or hear noise answer one player's lamp and flare.
extends RefCounted

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Flare = preload("res://sim/flare.gd")
const Inventory = preload("res://sim/inventory.gd")
const Places = preload("res://sim/places.gd")
const Client = preload("res://net/client.gd")
const HostRules = preload("res://net/host_rules.gd")
const Session = preload("res://net/session.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Cabinet = preload("res://tests/prop_cabinet.gd")

class Rig:
	var room: LocalRoom
	var now := 0.0
	var body: Move.Body
	var yaw := 0.0
	var raised := false

	func _init(seed_: String) -> void:
		room = LocalRoom.new()
		room.open_local(seed_, "Tester", true)
		room.start_run()
		body = room.host.state.players[0].body

	func tick(op := "", arg: Variant = null, sel := -1) -> Client.Frame:
		now += 0.05
		var lf := Client.LocalFrame.new()
		lf.body = body
		lf.eye = 1.65
		lf.yaw = yaw
		lf.raised = raised
		lf.inv_op = op
		lf.inv_arg = arg
		lf.inv_select = sel
		var f := room.frame(now, lf)
		room.poll(now)
		return f

	func events(type: String) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for le in room.host.event_log:
			if str(le.e.get("type", "")) == type:
				out.append(le.e)
		return out

	func flare_slot() -> int:
		var bag := Inventory.bag_of(room.host.state.bags, LocalRoom.ME)
		for k in Inventory.SLOTS:
			if bag.item(k) == Flare.ITEM:
				return k
		return -1

func test_who_plays_alone_has_them(t: T) -> void:
	var saved := Session.deck
	for row: Array in [["the game", Places.FULL, "", "run", true, true], ["flare=0", Places.FULL, "flare", "run", false, true],
			["lamp=0", Places.FULL, "lamp", "run", true, false], ["the first deck", Places.CLINIC_ONLY, "", "run", false, false],
			["practice", Places.FULL, "", "practice", false, false], ["a floor picked to try", Places.FULL, "", "pick", false, false],
			["no inventory", Places.FULL, "", "bare", false, false]]:
		Session.deck = row[1]
		var off: Array[String] = []
		if row[2] != "":
			off.append(row[2])
		HostRules.test_off = off
		var room := LocalRoom.new()
		room.open_local("py4-tools", "ANA", false)
		match row[3]:
			"practice": room.start_orientation()
			"pick": room.start_playtest(1)
			"bare":
				room.inventory = false
				room.start_run()
			_: room.start_run()
		HostRules.test_off = [] as Array[String]
		t.eq([room.rules.flare, room.rules.lamp], [row[4], row[5]], "%s: flare, lamp" % row[0])
		var s := room.host.state
		t.eq([s.flare, s.lamp], [row[4], row[5]], "%s: and so has the run" % row[0])
		room.leave()
	Session.deck = saved

func test_one_player_uses_both(t: T) -> void:
	var saved := Session.deck
	Session.deck = Places.FULL
	var rig := Rig.new("py4-alone")
	for _k in 40:
		rig.tick()
	var s := rig.room.host.state
	t.eq([s.players.size(), s.depth, String(s.plan.place)], [1, 1, "clinic"], "one player on floor 1")
	t.eq(rig.flare_slot(), 0, "a flare came into the hands")
	# Out on the floor, two metres before the Orderly, the instrument up, the lamp lit.
	var o := s.orderly.body
	for d: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]:
		var at := Move.Body.make(o.x + d.x * 2.4, o.z + d.y * 2.4, o.level, o.y)
		if Flare.clear(s.plan, at, o):
			rig.body = at
			rig.yaw = atan2(d.x, d.y)
	rig.room.place(rig.body)
	rig.raised = true
	rig.tick("lamp", 1)
	for _k in 6:
		rig.tick()
	s = rig.room.host.state
	t.check(bool(Run.lamp_of(s, LocalRoom.ME).get("on", false)) and s.crew.members[0].instrument.raised, "the lamp burns while the instrument is up")
	var shown: Dictionary = rig.room.client.latest
	t.check((shown.get("lamps", []) as Array).size() == 1 and bool(shown["lamps"][0].on), "the screen draws it, and names its key")
	rig.tick("use", null, rig.flare_slot())
	for _k in 6:
		rig.tick()
	var used := rig.events("flareUsed")
	if t.check(used.size() == 1, "the flare is thrown (%d)" % used.size()):
		t.check(bool(used[0].stunned), "and stops the Orderly")
	s = rig.room.host.state
	t.check(Run.flare_stunned(s, s.t) and s.orderly.frozen, "it stands still")
	t.eq(rig.flare_slot(), -1, "and the flare is used up")
	t.eq(s.players[0].status, &"ok", "the player is on their feet")
	rig.room.leave()
	Session.deck = saved

## What the rest answer to, for a crew of one: the garden's to a flare's noise, the Playroom's to the lamp (prop_lamp).
func test_a_flare_alone_is_heard_in_the_garden(t: T) -> void:
	var heard: Array = []
	for thrown: bool in [false, true]:
		var s := HostRules.new(true, 5, Places.FULL).prepare(Run.create_run("py4-garden", ["a"]))
		s = Run.with_flare(s)
		if not t.eq(String(s.plan.place), "arboretum", "floor 5 is the garden"):
			return
		s.phase = &"away"
		Run._sync_garden(s)
		var k := s.garden.keeper.body
		var at := Move.Body.make(k.x + 12.0, k.z, k.level, k.y)
		for d: Vector2 in [Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12)]:
			var b := Move.Body.make(k.x + d.x, k.z + d.y, k.level, k.y)
			var moved := Move.move_with_collision(s.plan, b, 0.01, 0.0, 0.08, null)
			if absf(moved.x - b.x) < 0.05 and absf(moved.z - b.z) < 0.05:
				at = b
		var i := Cabinet.inp("a", at)
		var r := Run.step_run(s, [i] as Array[Run.PlayerInput], Cabinet.DT)
		if thrown:
			i.inv_op = &"use"
		r = Run.step_run(r.state, [i] as Array[Run.PlayerInput], Cabinet.DT)
		if thrown:
			t.eq(Cabinet.of_type(r.events, "flareUsed").size(), 1, "one player throws it")
		i.inv_op = &""
		for _k in 20:
			r = Run.step_run(r.state, [i] as Array[Run.PlayerInput], Cabinet.DT)
		heard.append(String(r.state.garden.keeper.mode))
	t.check(heard[0] != heard[1], "the Groundskeeper answers the noise: %s without, %s with it" % heard)
