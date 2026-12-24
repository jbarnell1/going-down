# Who has left the game, and who left and came back, in every count the run makes (sim/run.gd with_gone_mark, the
# parameter gone_mark of net/host_rules.gd). The home server's room over real sockets (tests/drop_net.gd):
#   - the day quota, the floor quota (the Hanging Ward's too) and the Rigger's arm are for the players who are there;
#   - somebody who dropped and came back has one share of a bank, not two; somebody who left has theirs still, and it
#     is in their save as soon as they are back in the room;
#   - the lift's contract EVERYONE HOME is not lost because of a player who left on an earlier floor;
#   - a room where nobody is in the run any more is back in the lobby, and no day goes by for who is waiting there;
#   - leaving while hung in the web, dragged, seated at the party table or with a key held down stops nobody else;
#   - two purchases in one step are paid twice or refused;
#   - eight play on through a drop and a return: no picture stops, no save is lost, the quotas and shares are right.
# With the flag off nothing is marked and every count is what it was.
# Run alone: npm run godot:test -- prop_gone
extends RefCounted

const T = preload("res://tests/t.gd")
const DropNet = preload("res://tests/drop_net.gd")
const RoomClient = preload("res://net/room_client.gd")
const HostRules = preload("res://net/host_rules.gd")
const Run = preload("res://sim/run.gd")
const Day = preload("res://sim/day.gd")
const Contract = preload("res://sim/contract.gd")
const Seek = preload("res://sim/seek.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Client = preload("res://net/client.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Prison = preload("res://sim/prison.gd")
const Shop = preload("res://sim/shop.gd")
const Inventory = preload("res://sim/inventory.gd")
const Drop = preload("res://tests/prop_drop_net.gd")
const Terminal = preload("res://tests/prop_terminal.gd")
const PropDeal = preload("res://tests/prop_deal.gd")

const DT := 1.0 / 20.0

## `n` players with a save of 100 credits each, begun together. {clients, dirs}.
static func crew(t: T, net: DropNet.Net, n: int, who := "gone", on := -1) -> Dictionary:
	var out := {"clients": [], "dirs": []}
	for i in n:
		var dir := DropNet.folder("%s-%d" % [who, i])
		DropNet.give_save(net, dir, "%016x" % (0xb1 + i), 100, DropNet.NAMES[i])
		out.dirs.append(dir)
		out.clients.append(net.join(DropNet.NAMES[i], dir))
	for rc: RoomClient in out.clients:
		DropNet.in_lobby(t, net, rc, rc._name)
	net.run(1.0)
	for rc: RoomClient in out.clients:
		rc.set_ready(true)
	net.run(0.3)
	# The host's START ON, as chosen on the Ready-up screen.
	net.room.start_on = on
	net.room._begin(net.now)
	net.run(0.5)
	t.eq(net.room.host.state.players.size() if net.room.host != null else 0, n, "%d are in the run" % n)
	return out

## Lets `rc`, waiting in the room, into the run: the lift is at a landing with its doors shut.
static func let_in(t: T, net: DropNet.Net, rc: RoomClient, what: String) -> void:
	rc.set_ready(true)
	net.run(0.5)
	var s := net.room.host.state.copy()
	s.phase = &"arriving"
	s.timer = 1.0
	net.room.host.state = s
	t.check(net.run(3.0, func() -> bool: return net.room.in_run(rc.my_id)), "%s: in the run again" % what)

## `rc` stops dead, and its player is back in the room with the same folder a few seconds later.
static func drop_and_return(t: T, net: DropNet.Net, rc: RoomClient, dir: String) -> RoomClient:
	net.silent[rc] = true
	net.run(1.0)
	var back := net.join(rc._name, dir)
	t.check(net.run(9.0, func() -> bool: return back.status in ["lobby", "running"] and not net.room.people.has(rc.my_id) and net.room.claims.is_empty()), "%s is back in the room" % rc._name)
	return back

## The crew banks `total`: the day is settled as the lift's BANK does it.
static func bank(net: DropNet.Net, total: int) -> void:
	var s := net.room.host.state.copy()
	var events: Array[Dictionary] = []
	s.day_earned = 1e6
	Run._settle_day(s, s.t, total, events, false)
	net.room.host.state = s
	net.room._checkpoint_profiles(events)
	net.run(0.5)

## How many players the next morning's quota would be for.
static func morning_crew(net: DropNet.Net) -> int:
	var s := net.room.host.state.copy()
	s.bed = null
	var events: Array[Dictionary] = []
	Run._morning(s, s.players.duplicate(), s.t, events)
	return s.day_state.crew_size

func test_the_days_quota_and_the_shares(t: T) -> void:
	var net := DropNet.Net.new("gone-days")
	var c := crew(t, net, 4)
	var dee := drop_and_return(t, net, c.clients[3], c.dirs[3])
	let_in(t, net, dee, "Dee")
	var s := net.room.host.state
	t.eq(s.players.size(), 5, "her old row is still there")
	t.eq(Run.quota_crew(s.players), 4, "the floor quota is that of four")
	t.eq(morning_crew(net), 4, "the next day's quota is that of four")
	t.check(not s.wallets.has((c.clients[3] as RoomClient).my_id), "her old row has no second purse that a missed day could take from")
	bank(net, 1000)
	for i in 4:
		t.eq(DropNet.saved(net, c.dirs[i]).get("credits"), 350, "%s has a quarter of the bank in the save" % DropNet.NAMES[i])
	t.eq(net.room.host.state.wallets[dee.my_id].credits, 350, "and Dee in her purse")
	# Cy goes home.
	(c.clients[2] as RoomClient).leave()
	net.run(0.3)
	t.eq(Run.quota_crew(net.room.host.state.players), 3, "Cy left: the floor quota is that of three")
	t.eq(morning_crew(net), 3, "and so is the next day's")
	bank(net, 1000)
	t.eq(DropNet.saved(net, c.dirs[0]).get("credits"), 600, "Ann has her quarter of the next bank")
	t.eq(DropNet.saved(net, c.dirs[2]).get("credits"), 350, "Cy's file is on his own PC, and he is not here")
	var cy := net.join("Cy", c.dirs[2])
	DropNet.in_lobby(t, net, cy, "Cy")
	net.run(0.5)
	t.eq(DropNet.saved(net, c.dirs[2]).get("credits"), 600, "his share is in his save as soon as he is back in the room")
	bank(net, 1000)
	t.eq(DropNet.saved(net, c.dirs[2]).get("credits"), 850, "and the next one, while he waits for the lift")
	let_in(t, net, cy, "Cy")
	t.eq(net.room.host.state.wallets[cy.my_id].credits, 850, "he has it in the run")
	bank(net, 1000)
	for i in 4:
		t.eq(DropNet.saved(net, c.dirs[i]).get("credits"), 1100, "%s: four players, four shares" % DropNet.NAMES[i])
	net.stop()

func test_the_wards_quota_and_its_hunter(t: T) -> void:
	var net := DropNet.Net.new("gone-ward")
	var c := crew(t, net, 3, "gone", 6)
	net.run(4.0)
	var s := net.room.host.state
	if not t.check(net.room.host._ward_review != null, "they are on the Hanging Ward"):
		net.stop()
		return
	var for_n := func(n: int) -> int:
		return Run.floor_quota(s.depth, n, s.quota_tuning, Run.pressure_quota_mult(s, s.quota_tuning), s.economy_fix)
	t.check(s.phase != &"arriving" and s.floor_needed == for_n.call(3) and s.floor_needed > for_n.call(2), "the quota is that of three (%d)" % s.floor_needed)
	(c.clients[2] as RoomClient).leave()
	net.run(0.5)
	t.eq(net.room.host.state.floor_needed, for_n.call(2), "one leaves: it is that of two")
	t.eq(net.room.host._ward_review.crew_size, 2, "and the hunter's arm is for two")
	(c.clients[1] as RoomClient).leave()
	net.run(0.5)
	t.eq(net.room.host.state.floor_needed, for_n.call(1), "another leaves: that of one")
	t.eq(net.room.host._ward_review.crew_size, 1, "and his arm is the slower one a lone player gets")
	net.stop()

## Offered and taken on a real ride, p2 having left the game on the floor before.
func test_everyone_home_with_a_player_gone(t: T) -> void:
	var seed := Terminal.seed_offering(&"home", 1, 3)
	if not t.check(seed != "", "a seed offers EVERYONE HOME"):
		return
	for early: bool in [true, false]:
		var tag := "left on the floor before" if early else "left as the lift stood at the next floor, doors shut"
		var s0 := Run.with_gone_mark(Terminal.at_floor(seed, 1, 3))
		if early:
			s0 = left(s0, "p2")
		var s: Run.RunState = PropDeal.ride(s0)[0]
		var o := Terminal.offer_of(s)
		if not t.check(o != null and o.kind == &"home", "%s: the lift offers it" % tag):
			continue
		var take := {}
		for id: String in ["p0", "p1", "p2"]:
			take[id] = Terminal.ans(0, 0, o.seq, Contract.TAKE, 1)
		s = Terminal.ride_for(s, 120.0, take)[0]
		var live := Terminal.term(s).live
		if not t.check(live != null and live.status == &"holding", "%s: it is on as the car arrives" % tag):
			continue
		t.eq(live.crew.has("p2"), not early, "%s: whose contract it is" % tag)
		# The host marks them on the next tick, as it does on every arrival (net/host.gd).
		s = left(s, "p2")
		var here := func(st: Run.RunState) -> Array[Run.PlayerInput]:
			return PropDeal.still(st).filter(func(i: Run.PlayerInput) -> bool: return i.id != "p2")
		for k in 200:
			s = Run.step_run(s, here.call(s), DT).state
		var l2 := Terminal.term(s).live if Terminal.term(s).live != null else Terminal.term(s).last
		t.eq(l2.status, &"holding" if early else &"void", "%s: the doors are open and it is not lost (%s)" % [tag, l2.why])

## What the host does with a player who left (net/host.gd _leave and the step after it).
static func left(s0: Run.RunState, id: String) -> Run.RunState:
	var s := Run.with_gone(s0, id).copy()
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		if p.id == id and p.status == &"ok":
			np.status = &"leftBehind"
			np.side = null
		players.append(np)
	s.players = players
	return s

func test_a_run_with_nobody_left_in_it_is_over(t: T) -> void:
	for dies: bool in [false, true]:
		var tag := "the only player's network dies" if dies else "the only player leaves"
		var net := DropNet.Net.new("gone-empty")
		var c := crew(t, net, 1)
		var bob_dir := DropNet.folder("gone-bob")
		DropNet.give_save(net, bob_dir, "00000000000000c1", 40, "Bob")
		var bob := net.join("Bob", bob_dir)
		DropNet.in_lobby(t, net, bob, "Bob")
		net.run(0.5)
		var ann: RoomClient = c.clients[0]
		var ann_row := ann.my_id
		if dies:
			net.silent[ann] = true
			net.run(22.0, func() -> bool: return not net.room.people.has(ann_row))
		else:
			ann.leave()
		t.check(net.run(1.0, func() -> bool: return not net.room.running()), "%s: the room is back in the lobby within a second" % tag)
		t.check(not net.log_lines.any(func(l: String) -> bool: return l.contains("day 2") or l.contains("wiped")), "%s: and no day was missed" % tag)
		t.eq(DropNet.saved(net, c.dirs[0]).get("credits"), 100, "%s: her save is as it was" % tag)
		bob.set_ready(true)
		net.run(0.3)
		net.room._begin(net.now)
		net.run(0.5)
		t.check(net.room.in_run(bob.my_id), "%s: Bob can begin his own" % tag)
		net.stop()

## One player leaves in the middle of something the rules do with them; the other plays on.
func test_leaving_in_the_middle_of_something(t: T) -> void:
	for how: String in ["web", "drag", "table", "heal"]:
		var net := DropNet.Net.new("gone-mid-" + how)
		var c := crew(t, net, 3, "gone-" + how, {"web": 6, "drag": 3, "table": 4, "heal": 1}[how])
		net.run(6.0)
		var room := net.room
		var ann: RoomClient = c.clients[0]
		var bob: RoomClient = c.clients[1]
		var s := room.host.state.copy()
		var leaver := ann
		match how:
			"web":
				var ward: Variant = room.host._ward_review
				var row := _player(s, ann.my_id)
				ward.web_catch(ann.my_id, Vector3(row.body.x, row.body.y, row.body.z), s.t, {})
				_status(s, ann.my_id, &"caught")
			"drag", "heal":
				var players: Array[Run.RunPlayer] = s.players.duplicate()
				var evs: Array[Dictionary] = []
				Run._go_down(s, players, 0, s.t, &"fall", evs)
				s.players = players
				if how == "drag":
					s.orderly = s.orderly.copy()
					s.orderly.mode = &"bending"
					s.orderly.bend_target = ann.my_id
					var d: Variant = s.down[ann.my_id]
					d.drag_goal = Run._copy_room_goal(s, _player(s, ann.my_id).body)
				else:
					# Bob holds F beside her, and it is he who leaves.
					leaver = bob
					net.doing[bob] = func(lf: Variant) -> void: lf.use = true
			"table":
				_status(s, ann.my_id, &"caught")
				if s.seek != null:
					var sk := (s.seek as Seek.SeekState).copy()
					var no: Array[Dictionary] = []
					for k in sk.players.size():
						if sk.players[k].id == ann.my_id:
							sk.players[k] = sk.players[k].copy()
							Seek._take(sk, sk.players[k], s.t, no)
					s.seek = sk
		room.host.state = s
		net.run(0.6)
		leaver.leave()
		net.run(1.0)
		var tick0: int = room.host.tick
		net.run(14.0)
		var tag := "leaving (%s)" % how
		t.check(room.host != null and room.host.tick - tick0 > 250, "%s: the run goes on" % tag)
		if room.host == null:
			net.stop()
			continue
		s = room.host.state
		t.check(s.phase != &"ended" and s.day_index == 1 and s.summary == null, "%s: nobody lost the day by it (%s)" % [tag, s.phase])
		var cy: RoomClient = c.clients[2]
		t.check(cy.status == "running" and cy.close_code == 0, "%s: the others are in it" % tag)
		if how == "drag":
			t.check(not Run.annex_dragging(s, ann.my_id), "%s: nobody is dragged any more" % tag)
		if how == "heal":
			t.check(_player(s, ann.my_id).status != &"ok", "%s: a heal nobody is holding for does not finish" % tag)
		# Everybody who is there gets in: that is everyone aboard.
		var inputs := {}
		var rows: Array[Run.RunPlayer] = []
		for p in s.players:
			var np := p.copy()
			if not p.gone:
				np.status = &"ok"
				np.aboard = true
				inputs[p.id] = Run.PlayerInput.new()
			rows.append(np)
		t.check(Run.everyone_aboard(rows, inputs), "%s: with the others in the lift, everyone is aboard" % tag)
		net.stop()

static func _player(s: Run.RunState, id: String) -> Run.RunPlayer:
	for p in s.players:
		if p.id == id:
			return p
	return null

static func _status(s: Run.RunState, id: String, status: StringName) -> void:
	var players: Array[Run.RunPlayer] = []
	for p in s.players:
		var np := p.copy()
		if p.id == id:
			np.status = status
		players.append(np)
	s.players = players

func test_flag_off_marks_nobody(t: T) -> void:
	t.check(not HostRules.new(true, 1).gone_mark, "HostRules: off unless asked")
	var s0 := Run.create_run("gone-off", ["a", "b"] as Array[String])
	t.check(not s0.gone_mark and Run.with_gone(s0, "a") == s0 and Run.with_returned(s0, "a") == s0, "a run without it marks nobody")
	var on := Run.with_gone(Run.with_gone_mark(s0), "a")
	t.check(on.copy().players[0].gone and not on.copy().players[1].gone and not s0.players[0].gone, "with it, the one who left, and copies keep it")
	HostRules.test_off = ["gone_mark"] as Array[String]
	var net := DropNet.Net.new("gone-off")
	var c := crew(t, net, 3, "gone", 6)
	net.run(4.0)
	var needed := net.room.host.state.floor_needed
	(c.clients[2] as RoomClient).leave()
	net.run(0.5)
	var s := net.room.host.state
	t.check(not s.players.any(func(p: Run.RunPlayer) -> bool: return p.gone), "switched off in a room, nobody is marked")
	t.eq(s.floor_needed, needed, "and the Ward's quota is what it was before")
	t.eq(net.room.host._ward_review.crew_size, 3, "and its crew")
	t.eq(morning_crew(net), 3, "and the next day's")
	net.stop()
	HostRules.test_off = [] as Array[String]

## Bob and Cy buy in the same step; and Ann's network holds two purchases back and delivers them together.
func test_two_purchases_in_one_step(t: T) -> void:
	var net := DropNet.Net.new("gone-buy")
	var ann := Drop.Stall.new()
	net.join("Ann", "", ann)
	var others: Array[RoomClient] = [net.join("Bob"), net.join("Cy")]
	for rc in net.clients:
		DropNet.in_lobby(t, net, rc, rc._name)
		rc.set_ready(true)
	net.run(0.3)
	net.room.start_on = 0
	net.room._begin(net.now)
	net.run(4.0)
	var host := net.room.host
	var s := host.state.copy()
	var cell := Prison.WINDOWS[Prison.SHOP_WINDOWS[0] - 1]
	var at := Move.body_at_cell(s.plan, Floor.Pos.make(0, cell.x, cell.y))
	s.wallets = s.wallets.duplicate()
	for p in s.players:
		s.wallets[p.id] = Upgrades.UpgradeState.make(5000)
		p.body = at
		host._place(p.id, at, s.depth, s)
	host.state = s
	net.run(0.5)
	var item := Shop.ITEMS.find("glow")
	var press := func(rc: RoomClient) -> void:
		net.doing[rc] = func(lf: Client.LocalFrame) -> void:
			lf.inv_op = "buy"
			lf.inv_arg = item
			net.doing.erase(rc)
	press.call(others[0])
	press.call(others[1])
	net.run(0.5)
	ann.stalled = true
	press.call(ann)
	net.run(0.2)
	press.call(ann)
	net.run(0.2)
	ann.stalled = false
	net.run(0.5)
	var price := Shop.price(host.state.tuning, "glow")
	for rc in net.clients:
		var paid := 5000 - int(host.state.wallets[rc.my_id].credits)
		var has := 0
		for slot: Array in Shop.cabinet_of((host.state.shop_state as Shop.ShopState).cabinets, rc.my_id):
			has += int(slot[1]) if slot[0] == "glow" else 0
		var bag: Variant = host.state.bags.get(rc.my_id)
		for k in Inventory.SLOTS:
			has += bag.count(k) if bag != null and bag.item(k) == "glow" else 0
		t.check(has >= 1 and paid == has * price, "%s: %d bought, %d paid at %d each" % [rc._name, has, paid, price])
	net.stop()

## The whole of it as on a game night: eight, one whose network dies on the way, a minute of play, the bank, the night.
func test_eight_play_on_through_a_drop(t: T) -> void:
	var net := DropNet.Net.new("gone-eight")
	var c := crew(t, net, 8)
	var eve: RoomClient = drop_and_return(t, net, c.clients[4], c.dirs[4])
	var here: Array[RoomClient] = []
	here.assign(c.clients)
	here[4] = eve
	let_in(t, net, eve, "Eve")
	t.eq(net.room.host.state.players.size(), 9, "nine rows")
	if not t.check(net.run(5.0, func() -> bool: return here.all(func(rc: RoomClient) -> bool: return rc.client != null and rc.client.latest != null)), "all eight have a picture"):
		net.stop()
		return
	# A minute of play (quick: 20 s): every picture goes on, all the time.
	for part in (2 if t.quick else 6):
		var before := here.map(func(rc: RoomClient) -> int: return int(rc.client.latest["tick"]))
		net.run(10.0)
		for i in 8:
			var rc := here[i]
			t.check(rc.status == "running" and rc.client != null and int(rc.client.latest["tick"]) > int(before[i]) + 180, "%s, %d s in: the picture goes on (%s %d)" % [rc._name, part * 10 + 10, rc.status, rc.close_code])
	var s := net.room.host.state
	if not t.check(s.phase != &"ended" and s.day_index == 1, "the run is on its first day"):
		net.stop()
		return
	t.eq(s.day_state.crew_size, 8, "the day's quota is that of eight")
	t.eq(Run.quota_crew(s.players), 8, "and the floor's")
	# Home with 1600 credits: the lift's own BANK.
	s = s.copy()
	s.day_earned = 1e6
	var players: Array[Run.RunPlayer] = []
	var aboard: Array[String] = []
	for p in s.players:
		var np := p.copy()
		if not p.gone:
			np.status = &"ok"
			np.aboard = true
			np.body = Run.car_body(s.car, 1.0, 0.0)
			aboard.append(p.id)
		players.append(np)
	s.players = players
	s.down = {}
	s = Terminal.pay(s, aboard[0], 1600.0)
	var events: Array[Dictionary] = []
	Run._bank(s, players, aboard, s.t, events)
	s.players = players
	net.room.host.state = s
	net.room._checkpoint_profiles(events)
	net.run(0.5)
	var paid: Dictionary = {}
	for e: Dictionary in events:
		if e["type"] == "dayEnded":
			paid = e["result"]["shares"]
	t.eq(paid.size(), 8, "eight shares, for nine rows")
	t.check(paid.has(eve.my_id) and not paid.has((c.clients[4] as RoomClient).my_id), "Eve's is hers, once")
	var total := 0
	for i in 8:
		var got := int(DropNet.saved(net, c.dirs[i]).get("credits", 0)) - 100
		total += got
		t.eq(got, int(paid.get(here[i].my_id, -1)), "%s has the share in the save (%d)" % [here[i]._name, got])
		t.eq(DropNet.saved(net, c.dirs[i]).get("player"), "%016x" % (0xb1 + i), "%s still has the same save" % here[i]._name)
	t.check(total >= 1600, "the shares add up to the bank (%d)" % total)
	# Home, to bed (everybody holds F at a bunk) and the next morning.
	t.check(net.run(60.0, func() -> bool: return Run.at_home(net.room.host.state) and net.room.host.state.phase == &"away" or net.room.host.state.phase == &"unloading" and Run.at_home(net.room.host.state)), "they are home (%s)" % net.room.host.state.phase)
	net.run(1.0)
	s = net.room.host.state.copy()
	t.eq(s.bed.crew.size(), 8, "the bed count is of eight")
	for p in s.players:
		if not p.gone:
			p.body = Run.bunk_body(s.plan, aboard, p.id)
			net.room.host._place(p.id, p.body, s.depth, s)
	net.room.host.state = s
	for rc in here:
		net.doing[rc] = func(lf: Client.LocalFrame) -> void: lf.use = net.room.host.state.lights_out_t < 0.0 and not net.room.host.state.bed.in_bed.has(rc.my_id) if net.room.host.state.bed != null else false
	t.check(net.run(60.0, func() -> bool: return net.room.host.state.day_index == 2), "the next day begins (%s, in bed %s)" % [net.room.host.state.phase, net.room.host.state.bed.in_bed if net.room.host.state.bed != null else "-"])
	net.doing.clear()
	net.run(3.0)
	s = net.room.host.state
	t.eq(s.day_state.crew_size, 8, "day two's quota is that of eight")
	for i in 8:
		t.check(here[i].status == "running", "%s is in day two (%s %d)" % [here[i]._name, here[i].status, here[i].close_code])
		t.eq(int(DropNet.saved(net, c.dirs[i]).get("credits", 0)), int(s.wallets[here[i].my_id].credits), "%s: the save is what the run says" % here[i]._name)
	net.stop()
