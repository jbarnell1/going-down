# What a crew can own by floor 6, in the hands of the bots of tests/evening_bench.gd, and what they are exposed to with it and
# without it (tools/evening.gd outfit=own, watch=1). Not a test file. It measures: nothing here changes a rule or a number.
#
# THE OUTFITS (OUTFITS), one for each crew size, on the strong side. `has` is what each player has earned before the day on which
# floor 6 is reached: the second best careful crew's share in the 36 whole evenings of 29 December 2026 (jobs on). Everything is bought at the prison's
# own windows by the game's own step (_buy), out of a wallet with just that in it; what does not go through there stops the run.
# The two old badges for the one trade skill are given: the bots search nothing. The furniture of floors 1, 3 and 5 holds two
# or three for a whole crew (counted on 24 seeds), so one trade skill for the crew and never two. What was bought lies in the
# hands as the floor begins, as if fetched from the cabinet that morning. One slot stays free for the flare everybody is issued.
#
# WHEN THEY USE IT, the same for every way of playing where nothing else is said:
#   second wind   winded, still wanting to run, and the resident after them within CHASED metres: half a second later. Always.
#   speed juice   as he is after them within JUICE_AT metres, their tank is nearly empty or they are winded, they want to run, and
#                 Second Wind is not to be had. (Never in the Arboretum: a run is heard there at every step.)
#                 On the Reactor the bots (sim/bot.gd station_mind) ask for no run while they are winded, so there both count as wanted
#                 whenever they are winded and walk on with one of the four after them (_station).
#   flashbulb     on the Clinic, the Orderly after them within FLASH_AT metres on their storey in plain view and the lights out: they stand,
#                 face him, and hold it for as long as it lasts. Somebody new does it in the light too, where they would run.
#   salts         at a friend who is down, instead of the slow help, when the resident is within SALTS_AT metres of them.
#   toy           In the Arboretum by whoever does the ring test. He stands at a trunk they want: thrown (Throwing Arm) or
#                 set down where he hears it, off from the trunk, instead of the whistle. The careful ones with Throwing Arm also throw one as their blow at a trunk has
#                 fallen, into his way and off from themselves, where it can rattle beside him before he is there.
#                 On the Ward by whoever cranks: on the way there, by another house than the exchange's, when he is not at anything; with
#                 Throwing Arm also from the exchange itself; and they crank only once it has rattled.
#                 Never in the Playroom (it counts as their own noise) and not where nothing hears it (Clinic, Annex, Reactor).
#   steady gaze   on the Clinic, once the pay is made, whoever owns it leaves the beds to the others, goes to where they have him in view within
#                 GAZE_AT metres, stands still and holds him with the lamp for as long as the lamp lasts, until the lift is called.
# Soft Shoes, Deep Pockets and Long Burn need no pressing. Not used: glow sticks and markers (the bots see in the dark and know the
# ways), Quick Fingers (they search nothing), and the flare (issued free to everybody, so it is in no one's account).
#
# WHAT IS WATCHED (row "kit", for each of the stages pay, job and lift of a floor): see _stage_row. "After somebody" and "how far" is
# the floor's own resident's: danger().
extends RefCounted

const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Stamina = preload("res://sim/stamina.gd")
const Inventory = preload("res://sim/inventory.gd")
const Shop = preload("res://sim/shop.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Cones = preload("res://sim/garden_cones.gd")
const Sight = preload("res://sim/sight.gd")
const Hearing = preload("res://sim/hearing.gd")
const Assignment = preload("res://sim/assignment.gd")
const Trunk = preload("res://tests/trunk_worker.gd")
const Profiles = preload("res://net/profiles.gd")
const Save = preload("res://net/save_slip.gd")

const CHASED := 10.0
const JUICE_AT := 6.0
const FLASH_AT := 5.0
const FLASH_NEW := 4.0
const SALTS_AT := 12.0
const GAZE_AT := 9.0
const DT := 0.05
## The skill windows' numbers (sim/run.gd _skill_transaction).
const NODE := {"deep_pockets": 0, "second_wind": 2, "soft_shoes": 4, "long_burn": 6, "quick_fingers": 5, "field_dressing": 7, "steady_gaze": 8, "throwing_arm": 9}
const OUTFITS := {
	1: {"has": 4470, "each": [
		{"skills": ["deep_pockets", "second_wind", "soft_shoes", "long_burn", "throwing_arm"], "items": {"speed": 3, "toy": 3, "flash": 3}}]},
	2: {"has": 2916, "each": [
		{"skills": ["deep_pockets", "second_wind", "soft_shoes", "throwing_arm"], "items": {"speed": 2, "toy": 3, "flash": 3}},
		{"skills": ["deep_pockets", "second_wind", "soft_shoes"], "items": {"speed": 2, "salts": 2, "flash": 3}}]},
	4: {"has": 1391, "each": [
		{"skills": ["second_wind", "soft_shoes"], "items": {"toy": 1}},
		{"skills": ["second_wind", "soft_shoes"], "items": {"salts": 1}},
		{"skills": ["second_wind", "soft_shoes"], "items": {"speed": 1}},
		{"skills": ["second_wind", "long_burn", "steady_gaze"], "items": {"flash": 1}}]},
}
## For the breaks of tests/test_evening_kit.gd only.
static var test_break := ""
## Something bought that stays in the hand on the Ward ("toy"): what the outfit is worth without it (tools/evening.gd unused).
static var unused := ""

var g: Variant
var owns := false
## Per player: what was spent and what is left ({id: {has, spent, left, badges, skills, items}}).
var account := {}
var _asks := {}
var _toy := {}
var _blows := {}
var _flash_until := {}
var _tried := {}
var _dry := {}
var _filled := {}
var _place := ""
var _place_t := 0.0

func _init(game: Variant) -> void:
	g = game

# ---------------------------------------------------------------------------------------------
# Buying.

static var _bought := {}

## [the slips to join with, the account rows], for a crew of `n`: bought once in a process.
static func _buy(n: int) -> Array:
	if _bought.has(n):
		return _bought[n]
	var cabinet: GDScript = load("res://tests/prop_cabinet.gd")
	var shopping: GDScript = load("res://tests/prop_shop.gd")
	var o: Dictionary = OUTFITS[n]
	var ids: Array[String] = cabinet.ids_of(n)
	var purse := {}
	var badges := {}
	for i in n:
		purse[ids[i]] = int(o["has"])
		if (o["each"][i]["skills"] as Array).any(func(k: String) -> bool: return not Upgrades.trade_node(k).is_empty()):
			badges[ids[i]] = [["badge", 1], ["badge", 1]]
	var home: Run.RunState = shopping.with_credits(cabinet.with_bags(cabinet.home_run("evening-kit", ids), badges), purse)
	home = Run.with_shop_cabinet(Run.with_long_burn(Run.with_soft_shoes(Run.with_second_wind(Run.with_deep_pockets(home)))))
	home = Run.with_throwing_arm(Run.with_steady_gaze(home))
	var slips: Array = []
	var rows: Array = []
	for i in n:
		var id := ids[i]
		var mine: Dictionary = o["each"][i]
		var orders: Array = []
		for k: String in mine["skills"]:
			orders.append([3, ["skill", NODE[k]]])
		for k: String in mine["items"]:
			for _j in int(mine["items"][k]):
				orders.append([1, ["buy", Shop.ITEMS.find(k)]])
		if test_break == "price":
			orders.append([1, ["buy", Shop.ITEMS.find("flash")]])
		for r: Array in orders:
			var step: Run.RunStep = cabinet.tick(home, {id: shopping.window(home, int(r[0]))}, {id: r[1]})
			var no := step.events.filter(func(e: Dictionary) -> bool: return str(e["type"]) == "invRefused")
			assert(no.is_empty(), "the outfit cannot be bought: %s %s" % [r, no])
			home = step.state
		var w: Upgrades.UpgradeState = home.wallets[id]
		var slip := Profiles.collect(home, id, Save.fresh("%016x" % (i + 1)), "P", false)
		slip["player"] = "%016x" % (hash("kit%d" % i) + 1)
		slips.append(slip)
		rows.append({"has": int(o["has"]), "spent": int(o["has"]) - w.credits, "left": w.credits, "badges": 2 if badges.has(id) else 0, "skills": w.owned.duplicate(), "items": mine["items"].duplicate()})
	_bought[n] = [slips, rows]
	return _bought[n]

## The run with the crew's outfit in their saves and in their hands.
func equip(s0: Run.RunState, ids: Array[String]) -> Run.RunState:
	owns = true
	var got := _buy(ids.size())
	var key := PackedByteArray()
	key.resize(32)
	var saves := Profiles.new(key)
	var s := s0
	var bags := {}
	for i in ids.size():
		var id := ids[i]
		saves.join(id, id, Save.seal(got[0][i], key))
		s = saves.apply_for(s, id, id)
		account[id] = (got[1][i] as Dictionary).duplicate(true)
		# Out of the cabinet into the hands, as "fetch" does it.
		var shop: Shop.ShopState = (s.shop_state as Shop.ShopState).copy()
		var bag := Inventory.Bag.empty()
		for slot: Array in Shop.cabinet_of(shop.cabinets, id):
			if int(slot[1]) > 0:
				var put := Inventory.add(bag, str(slot[0]), int(slot[1]), Run.inventory_limit(s, id))
				assert(put.left == 0, "the hands are full")
				bag = put.bag
		bags[id] = bag
		var cabs: Dictionary = shop.cabinets.duplicate()
		cabs[id] = Shop.empty_cabinet()
		shop.cabinets = cabs
		s = s.copy()
		s.shop_state = shop
	var all := s.bags.duplicate()
	all.merge(bags, true)
	s.bags = all
	return s

func has(s: Run.RunState, id: String, item: String) -> int:
	var b := Inventory.bag_of(s.bags, id)
	for k in Inventory.SLOTS:
		if b.item(k) == item and b.count(k) > 0:
			return k
	return -1

func owned(s: Run.RunState, id: String, node: String) -> bool:
	var w: Upgrades.UpgradeState = s.wallets.get(id)
	return w != null and w.owned.has(node)

# ---------------------------------------------------------------------------------------------
# The danger.

## [how far the floor's own resident is from this player (INF: not on this storey), whether it is after this player now].
func danger(s: Run.RunState, p: Run.RunPlayer) -> Array:
	var at := Vector2(p.body.x, p.body.z)
	var w: Variant = g.ward()
	if w != null:
		var chest := Vector3(p.body.x, p.body.y + 1.25, p.body.z)
		var off := INF
		if w.encounter != &"idle":
			for q: Vector3 in w.posed_limb(s.t):
				off = minf(off, q.distance_to(chest))
		if w.roam != null and w.roam.out():
			off = minf(off, w.roam.at.distance_to(chest))
			if w.roam.trip == &"chase" and w.roam.chase_id == p.id:
				return [off, true]
		return [off, w.encounter in [&"climbing", &"searching"] and w.roam != null and w.roam.house_holding(Vector3(p.body.x, p.body.y, p.body.z)) == w.resident_house]
	if s.station != null:
		var off := INF
		var after := false
		for b: Variant in s.station.bodies:
			if b.phase != "still":
				off = minf(off, Vector2(b.body.x, b.body.z).distance_to(at))
				after = after or b.mode == "hunt" and b.target == p.id or b.victim == p.id
		return [off, after]
	if s.seek != null:
		var m: Variant = s.seek.minder
		return [Vector2(m.body.x, m.body.z).distance_to(at), m.victim == p.id and m.mode in [&"run", &"catch", &"grab", &"drag"]]
	if s.garden != null:
		var k: Variant = s.garden.keeper
		var off := Vector2(k.body.x, k.body.z).distance_to(at)
		return [off, k.mode in [&"tilt", &"coming", &"lean"] and (k.lean_id == p.id or k.target != null and (k.target.by == p.id or Vector2(k.target.x, k.target.z).distance_to(at) < 4.0))]
	var o := Run.nearest_orderly(s, p.body)
	if o == null or o.body == null or o.body.level != p.body.level:
		return [INF, false]
	var gap := Vector2(o.body.x, o.body.z).distance_to(at)
	if s.lonely and s.plan.place == &"annex":
		return [gap, o.mode == &"windUp" and str(o.wind_up_target) == p.id or o.lonely_phase == &"chase" and str(o.lonely_target) == p.id]
	return [gap, o.mode == &"windUp" and str(o.wind_up_target) == p.id or o.mode == &"hunting" and str(o.target_id) == p.id]

# ---------------------------------------------------------------------------------------------
# Using it.

func _ask(b: Variant, op: StringName, arg: Variant, slot := -1) -> void:
	_asks[b.id] = [op, arg, slot]

## After the tick's input went to the host: the key pressed with it, unless the bot pressed one of its own.
func press(b: Variant, hp: Variant) -> void:
	if not _asks.has(b.id):
		return
	var a: Array = _asks[b.id]
	_asks.erase(b.id)
	if hp.inv_pending.is_empty():
		if int(a[2]) >= 0:
			hp.inv_sel = int(a[2])
		hp.inv_pending = [a[0], a[1]]

## Winded with him after them (tests/evening_bench.gd _breath has counted it).
func wind(s: Run.RunState, b: Variant, hp: Variant) -> void:
	if not owns or b.dry_since < 0.0 or g.now - b.dry_since < 0.5 or not hp.inv_pending.is_empty() or not Run.can_second_wind(s, b.id):
		return
	var d := danger(s, g.row(b.id))
	if bool(d[1]) and float(d[0]) <= CHASED or test_break == "far":
		hp.inv_pending = [&"skill", 3]

func _busy(s: Run.RunState, b: Variant, p: Run.RunPlayer) -> bool:
	return not owns or p.status != &"ok" or p.aboard or s.phase in [&"arriving", &"unloading", &"riding"] or Run.at_home(s) or b.held()

func _wants_juice(s: Run.RunState, b: Variant, hp: Variant, d: Array, running: bool) -> bool:
	return running and s.garden == null and bool(d[1]) and float(d[0]) <= JUICE_AT and (hp.stamina.winded or hp.stamina.level < 0.15) and not Run.can_second_wind(s, b.id) \
		and not (s.shop_state as Shop.ShopState).juiced.has(b.id) and has(s, b.id, "speed") >= 0

func _dark(s: Run.RunState) -> bool:
	return s.blink != null and s.blink.ends_at != null

## The way to face him if this is the moment for a flashbulb or one is burning; else INF.
func _flash(s: Run.RunState, b: Variant, p: Run.RunPlayer, d: Array) -> float:
	if s.plan.place != &"clinic" or s.orderly == null:
		return INF
	var him: Move.Body = Run.nearest_orderly(s, p.body).body
	var yaw := atan2(-(him.x - p.body.x), -(him.z - p.body.z))
	if s.t < float(_flash_until.get(b.id, -INF)):
		return yaw if him.level == p.body.level else INF
	var most := FLASH_AT if _dark(s) else (FLASH_NEW if g.fresh else -1.0)
	if test_break == "far":
		most = INF
	if float(d[0]) > most or not bool(d[1]) or has(s, b.id, "flash") < 0 or s.t < float(_tried.get(b.id, -INF)):
		return INF
	if not Sight.has_line_of_sight(s.plan, Sight.eye_point(p.body, 1.65), Sight.Point3.make(him.x, him.y + 1.4, him.z, him.level)):
		return INF
	_ask(b, &"use", 0, has(s, b.id, "flash"))
	_tried[b.id] = s.t + 0.5
	_flash_until[b.id] = s.t + (2.0 if owned(s, b.id, "long_burn") else 1.0)
	return yaw

func _salts(s: Run.RunState, b: Variant, p: Run.RunPlayer) -> Run.RunPlayer:
	if has(s, b.id, "salts") < 0 or s.t < float(_tried.get(b.id, -INF)) or g.ward() != null:
		return null
	for q in s.players:
		if q.status == &"down" and q.body.level == p.body.level and Vector2(q.body.x - p.body.x, q.body.z - p.body.z).length() <= Run.HEAL_REACH - 0.2 \
				and float(danger(s, q)[0]) <= SALTS_AT:
			_tried[b.id] = s.t + 0.5
			return q
	return null

## For a bot of whole_runs.gd, before its step is walked.
func steer(s: Run.RunState, b: Variant, p: Run.RunPlayer, inp: Dictionary) -> void:
	if owns and str(inp.get("invOp", "")) in ["use", "drop", "throw"]:
		inp.erase("invOp")   # (whole_runs.gd has ways of its own with what it finds: a flashbulb against the Temp.)
	if _busy(s, b, p):
		return
	var hp: Variant = g.host()._players[b.id]
	var d := danger(s, p)
	var yaw := _flash(s, b, p, d)
	if yaw != INF:
		b.want = Vector2.ZERO
		b.yaw = yaw
		b.pitch = 0.0
		return
	if inp.get("use") == true:
		var friend := _salts(s, b, p)
		if friend != null:
			b.want = Vector2.ZERO
			b.yaw = atan2(-(friend.body.x - p.body.x), -(friend.body.z - p.body.z))
			b.pitch = -0.6
			inp.erase("use")
			_ask(b, &"use", 0, has(s, b.id, "salts"))
			return
	if _wants_juice(s, b, hp, d, b.gait == &"sprint" and b.want.length() > 1e-5):
		_ask(b, &"use", 0, has(s, b.id, "speed"))
	elif s.station != null:
		_station(s, b, hp, d)
	elif s.garden != null:
		_garden(s, b, p, inp)
	elif g.ward() != null:
		_ward(s, b, p, inp)
	elif s.plan.place == &"clinic" and owned(s, b.id, "steady_gaze"):
		_gaze(s, b, p, inp, d)

## The Reactor's bots keep a tank of their own and stop asking for a run as it is empty: Second Wind, else juice, is pressed half a second after
## the host has them winded with one of the four after them. From the first of either on their tank is the host's.
func _station(s: Run.RunState, b: Variant, hp: Variant, d: Array) -> void:
	if not owns or test_break == "reactor":
		return
	if _filled.has(b.id):
		g._mind.stamina[b.id] = hp.stamina
	if not hp.stamina.winded or not bool(d[1]) or float(d[0]) > CHASED or b.want.length() <= 1e-5:
		_dry.erase(b.id)
		return
	if not _dry.has(b.id):
		_dry[b.id] = s.t
	if s.t - float(_dry[b.id]) < 0.5 or s.t < float(_tried.get(b.id, -INF)):
		return
	if Run.can_second_wind(s, b.id):
		_ask(b, &"skill", 3)
	elif float(d[0]) <= JUICE_AT and not (s.shop_state as Shop.ShopState).juiced.has(b.id) and has(s, b.id, "speed") >= 0:
		_ask(b, &"use", 0, has(s, b.id, "speed"))
	else:
		return
	_filled[b.id] = true
	_tried[b.id] = s.t + 0.5

## For one who earns (tests/floor_pay.gd): `i` is changed, `mind` goes back with it.
func steer_pay(s: Run.RunState, b: Variant, p: Run.RunPlayer, i: Run.PlayerInput, mind: Variant, from: Move.Body) -> void:
	if test_break == "play" and g.now > 20.0 and g.now < 21.0:
		i.body = from
	if _busy(s, b, p):
		return
	var hp: Variant = g.host()._players[b.id]
	var d := danger(s, p)
	var yaw := _flash(s, b, p, d)
	var friend := _salts(s, b, p) if yaw == INF and i.use == true else null
	if friend != null:
		yaw = atan2(-(friend.body.x - p.body.x), -(friend.body.z - p.body.z))
		i.use = false
		_ask(b, &"use", 0, has(s, b.id, "salts"))
	if yaw != INF:
		mind.body = from
		mind.yaw = yaw
		mind.pitch = -0.6 if friend != null else 0.0
		i.body = from
		i.yaw = yaw
		i.pitch = mind.pitch
		i.gait = &"walk"
		i.raised = false
		return
	# (Whoever earns goes at a walk while winded: moving with him this near behind them is wanting to run.)
	if hp.stamina.winded and bool(d[1]) and float(d[0]) <= JUICE_AT and s.garden == null and i.body != from and i.gait != &"creep":
		b.runs = true
	if _wants_juice(s, b, hp, d, i.gait == &"sprint" or b.runs):
		_ask(b, &"use", 0, has(s, b.id, "speed"))

## Where a toy thrown from `p` this way comes down.
func _lands(s: Run.RunState, p: Run.RunPlayer, yaw: float) -> Move.Body:
	return Cones.landing(s.plan, Run.solids_in(s), p.body, yaw, 0.0, Shop.TOY_THROW_RANGE)

## A throw he hears (within `heard` of him) that comes down furthest from `off`: [yaw, landing], or [].
func _best_throw(s: Run.RunState, p: Run.RunPlayer, him: Vector2, off: Vector2, heard: float) -> Array:
	var best := []
	var worth := 5.0   # At least this far off from there.
	var here := Vector2(p.body.x, p.body.z)
	for n in 48:
		var yaw := TAU * n / 48.0
		var at := _lands(s, p, yaw)
		var to := Vector2(at.x, at.z)
		# Not beside themselves, and nobody wants him to pass them on the way.
		if to.distance_to(him) > heard or to.distance_to(here) < 6.0 or Geometry2D.get_closest_point_to_segment(here, him, to).distance_to(here) < 4.5:
			continue
		if to.distance_to(off) > worth:
			worth = to.distance_to(off)
			best = [yaw, at]
	return best

## A throw into his way as he comes to the blow: it comes down as far as can be from who threw it, and as it rattles he will be near enough
## to hear it and nearer to it than to the trunk. They judge his way rightly: it is walked ahead here by his own walk. As good as can be.
func _way_throw(s: Run.RunState, p: Run.RunPlayer, k: Variant) -> Array:
	var here := Vector2(p.body.x, p.body.z)
	var to := Vector2(k.target.x, k.target.z)
	var ahead: Array[Vector2] = []
	var walks: Hearing.Keeper = k.copy()
	if walks.mode == &"tilt":
		walks.path = []
		walks.path_goal = -1
		walks.straight = false
	for tick in ceili((Shop.TOY_WAIT + 1.0) / DT):
		if walks.mode == &"coming" or tick * DT >= float(k.left):
			walks.mode = &"coming"
			Hearing._walk(s.plan, walks, Hearing.coming_speed(s.tuning, _dark(s)) * DT, DT)
		ahead.append(Vector2(walks.body.x, walks.body.z))
	var best := []
	var worth := 5.0
	for n in 48:
		for down: float in [0.0, 0.75, 1.05, 1.25]:   # (Up or down is a shorter throw.)
			var at := Cones.landing(s.plan, Run.solids_in(s), p.body, TAU * n / 48.0, -down, Shop.TOY_THROW_RANGE)
			var spot := Vector2(at.x, at.z)
			var rattles := maxf(0.12, spot.distance_to(here) / Cones.SPEED) + Shop.TOY_WAIT
			var then := ahead[mini(floori(rattles / DT), ahead.size() - 1)]
			if then.distance_to(to) < 1.0 or spot.distance_to(then) > 7.0 or spot.distance_to(then) > then.distance_to(to) - 1.0:
				continue
			if spot.distance_to(here) > worth:
				worth = spot.distance_to(here)
				best = [TAU * n / 48.0, at, -down]
	return best

func _garden(s: Run.RunState, b: Variant, p: Run.RunPlayer, inp: Dictionary) -> void:
	if not b.worker is Trunk or s.phase != &"away" or not Run.job_missing(s) or b._lead(s) != b.id:
		return
	var w: Trunk = b.worker
	var here := Vector2(p.body.x, p.body.z)
	var k: Variant = s.garden.keeper
	var him := Vector2(k.body.x, k.body.z)
	var mine: Dictionary = _toy.get(b.id, {})
	if not mine.is_empty():
		if s.t < float(mine["until"]):
			# Waiting for the toy: at the trunk, or where they threw from.
			b.want = Vector2.ZERO
			b.gait = &"creep"
			inp.erase("use")
			inp.erase("invOp")
			w.use = false
			g.whistle[b.id] = false
			return
		_toy.erase(b.id)
		_tried[b.id] = s.t + 6.0
	var arm := owned(s, b.id, "throwing_arm")
	var blow: Array = _blows.get(b.id, [w, 0, -INF])   # [whose work, blows so far, when the last fell]
	if blow[0] != w or w.strikes > int(blow[1]):
		blow = [w, w.strikes, s.t if w.strikes > 0 else -INF]
	_blows[b.id] = blow
	if arm and test_break != "blind" and not g.fresh and s.t - float(blow[2]) < 1.0 and has(s, b.id, "toy") >= 0 and k.mode in [&"tilt", &"coming"]:
		var throw := _way_throw(s, p, k)
		if not throw.is_empty():
			_throw(s, b, throw, -Shop.TOY_WAIT)   # Thrown on the move: they are off from the trunk at once.
			blow[2] = -INF
		return
	if s.t < float(_tried.get(b.id, -INF)) or has(s, b.id, "toy") < 0 or k.mode != &"listening":
		return
	if w._doing == "lures him":
		var throw := _best_throw(s, p, him, him, 7.0) if arm else []
		# (Off from him is off from the trunk he stands at.)
		if not throw.is_empty():
			_throw(s, b, throw, Shop.TOY_WAIT + 1.5)
		elif not arm and him.distance_to(here) <= 7.0 and him.distance_to(here) >= 4.5:
			_ask(b, &"use", 0, has(s, b.id, "toy"))
			_toy[b.id] = {"until": s.t + 0.1}
		return

func _throw(s: Run.RunState, b: Variant, throw: Array, wait: float) -> void:
	b.yaw = throw[0]
	b.pitch = float(throw[2]) if throw.size() > 2 and s.garden != null else 0.0
	var at: Move.Body = throw[1]
	var far := Vector2(at.x - b.body.x, at.z - b.body.z).length()
	_ask(b, &"throw", null, has(s, b.id, "toy"))
	_toy[b.id] = {"until": s.t + maxf(0.12, far / Cones.SPEED) + wait}

func _ward(s: Run.RunState, b: Variant, p: Run.RunPlayer, inp: Dictionary) -> void:
	var w: Variant = g.ward()
	var line := Assignment.of_floor(s.dangers) if s.assignments else {}
	if s.phase != &"away" or line.get("job") != &"wrong_address" or bool(line["done"]) or not Run.quota_reached(s) or b.k != g.first_up() or w.hidden.has(b.id):
		return
	var mine: Dictionary = _toy.get(b.id, {})
	var ex: Dictionary = line["exchanges"][int(line["part"])]
	var to := Vector2(ex["x"], ex["z"])
	var here := Vector2(p.body.x, p.body.z)
	if not mine.is_empty():
		if s.t < float(mine["until"]):
			# On to the exchange, but no crank before it has rattled.
			if here.distance_to(to) < 2.0:
				inp.erase("use")
				inp.erase("invOp")
			return
		_toy.erase(b.id)
		_tried[b.id] = s.t + 20.0
	if unused == "toy" or s.t < float(_tried.get(b.id, -INF)) or has(s, b.id, "toy") < 0 or not w.encounter in [&"idle", &"lingering", &"returning"] or str(ex["state"]) != "lit":
		return
	var off: int = int(ex["n"][1])
	var at_it := here.distance_to(to) < 2.0
	if at_it and owned(s, b.id, "throwing_arm"):
		var best := []
		for n in 48:
			var yaw := TAU * n / 48.0
			var at := _lands(s, p, yaw)
			var house := _house_near(w, Vector3(at.x, at.y, at.z))
			var far := Vector2(at.x, at.z).distance_to(here)
			if house != off and far >= 5.0 and (best.is_empty() or far > float(best[2])):
				best = [yaw, at, far]
		if not best.is_empty():
			_throw(s, b, best, Shop.TOY_WAIT + 0.2)
			b.want = Vector2.ZERO
			inp.erase("use")
			inp.erase("invOp")
			return
	var gap := here.distance_to(to)
	if not at_it and gap >= 6.0 and gap <= 25.0 and _house_near(w, Vector3(p.body.x, p.body.y, p.body.z)) != off:
		_ask(b, &"use", 0, has(s, b.id, "toy"))
		_toy[b.id] = {"until": s.t + Shop.TOY_WAIT + 0.2}

## The house a noise there is taken for (sim/ward/state.gd _hear_point).
func _house_near(w: Variant, at: Vector3) -> int:
	for i: int in w.houses.size():
		if w._room_at(w.houses[i], at) != &"":
			return i
	var best := -1
	var near := INF
	for i: int in w.houses.size():
		var site: Dictionary = w.layout.houses[i]
		var off: float = (Vector2(absf(at.x - float(site.x)), absf(at.z - float(site.y))) - Vector2(float(site.w), float(site.d)) * 0.5 - Vector2.ONE * w.Layout.GALLERY).max(Vector2.ZERO).length()
		if off < near:
			near = off
			best = i
	return best

func _gaze(s: Run.RunState, b: Variant, p: Run.RunPlayer, inp: Dictionary, d: Array) -> void:
	var lamp := Run.lamp_of(s, b.id)
	var on := bool(lamp.get("on", false))
	var at_it: bool = s.phase == &"away" and Run.quota_reached(s) and Run.job_missing(s) and inp.get("use") != true and float(lamp.get("charge", 1.0)) > 0.0 and not s.players.any(func(q: Run.RunPlayer) -> bool: return q.status == &"down")
	var him: Move.Body = Run.nearest_orderly(s, p.body).body if s.orderly != null else null
	if at_it and him != null and s.orderly.mode in [&"hunting", &"windUp"]:
		if him.level == p.body.level and float(d[0]) <= GAZE_AT and Sight.has_line_of_sight(s.plan, Sight.eye_point(p.body, 1.65), Sight.Point3.make(him.x, him.y + 1.4, him.z, him.level)):
			b.want = Vector2.ZERO
			b.yaw = atan2(-(him.x - p.body.x), -(him.z - p.body.z))
			b.pitch = 0.0
			if not on:
				_ask(b, &"lamp", 1)
			return
		if him.level == p.body.level:
			b.gait = &"walk"
			b.reach(s, him.x, him.z, him.level, GAZE_AT - 1.0)
	if on:
		_ask(b, &"lamp", 0)

# ---------------------------------------------------------------------------------------------
# Watching.

## Seconds of a stage: in all; with him after somebody on their feet within CHASED metres; with him within 3, 6 and 10 m of somebody on
## their feet; the nearest he came; held by looks (the Clinic); and the same for whoever has the job in hand.
static func _stage_row() -> Dictionary:
	return {"secs": 0.0, "hunted": 0.0, "in3": 0.0, "in6": 0.0, "in10": 0.0, "nearest": 999.0, "held": 0.0,
		"hand": {"secs": 0.0, "hunted": 0.0, "in3": 0.0, "in6": 0.0, "in10": 0.0, "nearest": 999.0}}

static func fresh_row() -> Dictionary:
	return {"pay": _stage_row(), "job": _stage_row(), "lift": _stage_row(), "chases": [], "uses": [], "refused": [], "drawn": [], "strikes": []}

func _add(to: Dictionary, near: float, hunted: bool) -> void:
	to["secs"] = snappedf(float(to["secs"]) + DT, 0.01)
	if hunted:
		to["hunted"] = snappedf(float(to["hunted"]) + DT, 0.01)
	for m: Array in [["in3", 3.0], ["in6", 6.0], ["in10", 10.0]]:
		if near <= float(m[1]):
			to[m[0]] = snappedf(float(to[m[0]]) + DT, 0.01)
	to["nearest"] = snappedf(minf(float(to["nearest"]), near), 0.01)

func _hand(s: Run.RunState) -> String:
	return g.bots[0]._lead(s)

func watch(s: Run.RunState, r: Dictionary) -> void:
	if not r.has("kit"):
		r["kit"] = fresh_row()
		if owns:
			r["kit"]["account"] = account
	var k: Dictionary = r["kit"]
	var at := snappedf(s.t - float(r["opened"]), 0.01)
	var st: Dictionary = k[g._stage()]
	var near := INF
	var hunted := false
	var hand := _hand(s)
	for p in s.players:
		if p.status != &"ok" or p.aboard:
			continue
		var d := danger(s, p)
		var after := bool(d[1]) and float(d[0]) <= CHASED
		near = minf(near, float(d[0]))
		hunted = hunted or after
		if p.id == hand:
			_add(st["hand"], float(d[0]), after)
		_chase(k, p.id, at, after, float(d[0]))
	_add(st, near, hunted)
	if s.plan.place == &"clinic" and s.orderly != null and s.orderly.held:
		st["held"] = snappedf(float(st["held"]) + DT, 0.01)
	# Whether a toy drew him: he goes for it, or was sent to a house, within half a second of its rattle.
	for u: Dictionary in k["uses"]:
		if u["item"] == "toy" and at >= float(u.get("rattles", INF)) and at <= float(u["rattles"]) + 0.5 and not u["drew"]:
			u["drew"] = s.garden != null and s.garden.keeper.target != null and s.garden.keeper.target.kind == &"toy" or g.ward() != null and k["drawn"].any(func(x: Array) -> bool: return str(x[1]).begins_with("house") and float(x[0]) >= float(u["rattles"]) - 0.06)
			if u["drew"]:
				u["then"] = snappedf(float(danger(s, g.row(str(u["id"])))[0]), 0.1)
				g.note("the toy of %s draws him, %.1f m off them" % [u["id"], u["then"]])
		if at - float(u["t"]) <= 10.0:
			var p: Run.RunPlayer = g.row(str(u["id"]))
			var d := danger(s, p) if p != null and p.status == &"ok" else [INF, false]
			if is_finite(float(d[0])):
				u["nearest"] = snappedf(minf(float(u["nearest"]), float(d[0])), 0.1)
				u["after"] = snappedf(float(d[0]), 0.1)

## He is after somebody within CHASED metres: one chase, until it has been over for three seconds.
func _chase(k: Dictionary, id: String, at: float, after: bool, off: float) -> void:
	var on := {}
	for c: Dictionary in k["chases"]:
		if c["id"] == id and c["end"] == "":
			on = c
	if on.is_empty():
		if after:
			k["chases"].append({"t": at, "id": id, "stage": g._stage(), "from": snappedf(off, 0.1), "nearest": snappedf(off, 0.1), "last": at, "end": ""})
		return
	on["nearest"] = snappedf(minf(float(on["nearest"]), off), 0.1)
	if after:
		on["last"] = at
	elif at - float(on["last"]) > 3.0:
		on["end"] = "over"

func event(s: Run.RunState, r: Dictionary, e: Dictionary) -> void:
	if not r.has("kit"):
		return
	var k: Dictionary = r["kit"]
	var at := snappedf(s.t - float(r["opened"]), 0.01)
	var id := str(e.get("playerId", e.get("id", "")))
	match str(e.get("type", "")):
		"itemUsed", "secondWind", "lampSwitched":
			if str(e["type"]) == "lampSwitched" and e.get("on") != true:
				return
			var p: Run.RunPlayer = g.row(id)
			var d := danger(s, p)
			var what := str(e.get("item", "second_wind" if str(e["type"]) == "secondWind" else "steady_gaze"))
			var u := {"t": at, "id": id, "item": what, "stage": g._stage(), "gap": snappedf(float(d[0]), 0.1) if is_finite(float(d[0])) else -1.0, "hunted": d[1], "nearest": 999.0, "after": -1.0, "caught": -1.0}
			if e.get("at") is Move.Body:
				u["at"] = [snappedf(e["at"].x, 0.1), snappedf(e["at"].z, 0.1)]
			if what == "toy":
				u["drew"] = false
			k["uses"].append(u)
			g.note("%s uses %s, he is %.1f m off%s" % [id, what, u["gap"], " and after them" if d[1] else ""])
		"invRefused":
			if owns and str(e.get("op")) in ["use", "throw", "skill"]:
				k["refused"].append([at, id, str(e.get("op")), str(e.get("why"))])
		"keeperTilt":
			k["drawn"].append([at, str(e.get("kind")), str(e.get("by")), g._stage()])
			g.note("the Groundskeeper hears %s of %s" % [e.get("kind"), e.get("by")])
		"ward_line_loaded", "ward_warning":
			k["drawn"].append([at, "house %d" % int(e.get("house", -1)), "", g._stage()])
			g.note("the Rigger goes to house %d" % int(e.get("house", -1)))
		"noise":
			if str(e.get("source", "")) == "toy":
				k["drawn"].append([at, "(a toy rattles)", str(e.get("by")), g._stage()])
				for u: Dictionary in k["uses"]:
					if u["item"] == "toy" and u["id"] == str(e.get("by")) and not u.has("rattles"):
						u["rattles"] = at
						break
				g.note("a toy rattles at %.1f,%.1f" % [e["x"], e["z"]])
		"downed", "taken", "ward_hung":
			for c: Dictionary in k["chases"]:
				if c["id"] == id and c["end"] == "":
					c["end"] = "caught"
			for u: Dictionary in k["uses"]:
				if u["id"] == id and at - float(u["t"]) <= 30.0 and float(u["caught"]) < 0.0:
					u["caught"] = snappedf(at - float(u["t"]), 0.1)
