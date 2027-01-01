# EV1: whole evenings, floor after floor from the first, to see what the required jobs do to them. Not a test file: the bench behind
# tools/evening.gd. A run is made by the game's own room (server/room.gd _start) and stepped by the game's own host (net/host.gd): the
# lift, the days, the Ward, the Reactor, the prison and every switch of the home server are the real ones. No screen and no wire: each
# player's input is handed to the host as if it had just come (class Quick), which is what makes hundreds of floors possible.
#
# THE BOTS. Who earns the floor's pay plays tests/floor_pay.gd's ways, see WAY (sim/ward/bots.gd on the Ward, sim/bot.gd's crews in the
# Reactor); the job is worked by tests/bed_worker.gd and its kin; everything else (the lift, the bunk, running away, picking a friend up)
# is tests/whole_runs.gd's Bot. They earn the pay first and do the job after it, all together: nobody splits up, so the job's time is
# all added. Nobody buys, gambles, opens drawers or works a puzzle.
#   careful  knows the floor and its rule: goes straight to each thing. In the Arboretum one does the ring test and the others wait by
#            the lift; whoever the Groundskeeper stands by stays still or creeps off. On the Ward they earn from the homes' hides
#            (floor_pay.gd `hide`), get out only when the Rigger is not about, and creep from there and to a friend in the web.
#   new      never saw the floor, and is not quiet. The same way of earning, but:
#            - the first 20 to 60 s of every floor they only look about, and every 35 to 55 s each of them has a lapse of 6 to 10 s:
#              walks off somewhere, runs somewhere, or stands and looks round, and in a third of them shouts;
#            - they run from a resident only at 1.6 m, look at the Orderly less, sprint for the lift (whole_runs.gd `careless`), but do
#              pick each other up;
#            - after the pay they go to the lift, call it, and are refused; only then they look for the job;
#            - the missing piece and the ring test are done by the bots who have to find them by eye and ear (tests/piece_worker.gd
#              `searches`, tests/trunk_worker.gd); on the other floors they walk about for 15 to 45 s before every new place the job
#              sends them to (what tests of single jobs measured for finding the next place);
#            - alone on the Annex they do lead the Temp round, as the careful do, but only from 2.5 m on: the job cannot be done otherwise;
#            - on the Ward they try the first 150 s in the open, then from the hides, and get out while he still lingers; the first
#              60 s they walk to a friend in the web. In the Reactor they are the "careless" crew of sim/bot.gd, the careful its
#              "sensible" one, until three minutes in the dark with the fuse known: then they go straight for the cabinet.
#   passing  the new crew with one thing more (`eyes`, class Passing): on the Clinic, until its first call is refused, whoever has a
#            patient's bay in clear view near them goes and reads the band. Their mistakes and their luck are the new crew's.
#   sharing  the new crew with its work shared out on the Clinic (`share`, class Sharer): the first two earn, the others do the beds
#            meanwhile. One of these finds the register, then they split the beds. They know of a band only what the job's list shows on
#            every screen, and look as long for every place as the new crew does. Who is done with the beds earns too; the earners
#            still go to the lift, are refused, and then help with what beds are left.
# With `wind` ("one": the first player, "all") players own Second Wind, bought at the prison's window and brought along in their save
# (_wind_bought), and press sprint again half a second after they are winded and still want to run; with `wind_saved` they keep it for
# an escape: not while they earn, and only with the resident after somebody within so many metres. With `tune` live settings are
# in force as if the host had set them before the start, so that the floor is laid by them; with `tune_from` only from that second on,
# on the floor as it is without them.
# Who goes to a friend who is down (`help`). As it always was (""): while the pay is open only the nearest on their feet, on the same
# storey, and not with the resident within 6 m of the friend; the earners walk there and their lapses come first, whoever is at the
# beds runs and has none. Once the pay is made everybody within 45 m runs there, from either storey, unless he is within 4 m.
# "stock": whoever is at the beds helps as the earners do, step for step. "all": the way of after the pay holds from the start, for
# everybody; the earners' lapses still come first. Every down is written down with who reached them, when, and what kept the others.
# With `escape` an evening is only the way to one moment, a trial and no evening: the resident is after somebody and comes within so
# many metres of the first player. There their tank is emptied and they run from him for ESCAPE_FOR seconds; ESCAPE_SEEN seconds after the
# moment the run ends. With and without Second Wind everything is the same up to there.
# With `outfit` "own" the crew owns and uses what one can own by floor 6; with it or with `watching` a floor's row has "kit": what the
# crew was exposed to, stage by stage, and every use of what they own (tests/evening_kit.gd says all of it).
# What only these runs ask about is kept apart, in a floor's row under "more".
# Two things the bots are given: a bot that floor_pay.gd put up against a hide's furniture is set beside it once (_ward), and nobody
# is lost: they know the floor's ways. So real strangers are slower than `new`.
# A run ends after `floors` floors, after `minutes` on floors, at the third miss, or when one floor takes 25 minutes (stuck).
extends RefCounted

const Hearing = preload("res://sim/hearing.gd")
const Whole = preload("res://tests/whole_runs.gd")
const FP = preload("res://tests/floor_pay.gd")
const CB = preload("res://tests/contract_bench.gd")
const WB = preload("res://sim/ward/bots.gd")
const Worker = preload("res://tests/bed_worker.gd")
const Piece = preload("res://tests/piece_worker.gd")
const Trunk = preload("res://tests/trunk_worker.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Room = preload("res://server/room.gd")
const WsServer = preload("res://net/ws_server.gd")
const Transport = preload("res://net/transport.gd")
const Client = preload("res://net/client.gd")
const RoomClient = preload("res://net/room_client.gd")
const PlayLink = preload("res://client/play_link.gd")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Entity = preload("res://sim/entity.gd")
const Hides = preload("res://sim/hides.gd")
const Stamina = preload("res://sim/stamina.gd")
const Instr = preload("res://sim/instrument.gd")
const Assignment = preload("res://sim/assignment.gd")
const CallLine = preload("res://sim/dangers/wrong_address.gd")
const Deal = preload("res://sim/deal.gd")
const Contract = preload("res://sim/contract.gd")
const Ward = preload("res://sim/ward/state.gd")
const Bot0 = preload("res://sim/bot.gd")
const Rng = preload("res://sim/rng.gd")
const Sight = preload("res://sim/sight.gd")
const Beds = preload("res://sim/dangers/bed_count.gd")
const Bay = preload("res://sim/dangers/bed_bay.gd")
const Sign = preload("res://sim/dangers/signatures.gd")
const Effects = preload("res://sim/dangers/effects.gd")
const Profiles = preload("res://net/profiles.gd")
const Save = preload("res://net/save_slip.gd")
const Shop = preload("res://sim/shop.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Kit = preload("res://tests/evening_kit.gd")

const DT := 0.05
## tests/floor_pay.gd's way on each floor, where it is not the careful one. In the Playroom sitting back and in the Arboretum 5 m from
## the noise hardly ever earn the floor's pay with the instrument alone (1 play of 8 and 0 of 8 in 15 minutes), so everybody
## who gets on learns to lean and to stand at 3 m.
const WAY := {"playroom": "bold", "arboretum": "bold"}   # (The Ward: "hide", see _pay_ward.)
## A floor that takes longer than this ends the run as stuck.
const STUCK_FLOOR := 1500.0

## The game's host, telling nobody.
class Quick extends Host:
	func _send_snapshots(_ht: float) -> void:
		pass

	func _record() -> void:
		pass

## What a bot of tests/whole_runs.gd reads of its screen.
class Link extends PlayLink:
	func _init() -> void:
		super(RoomClient.new(), true)
		rc.client = Client.new(Transport.Transport.new(), "h", "x", 0.0)

## Who reads the bands of the beds they pass: sees a bay (nothing of the plan is asked), goes there, draws the curtain, holds the band.
class Passing extends Worker:
	## A bay is noticed this near, in the middle of the view this wide to each side, with neither a wall nor a drawn curtain before it.
	const SEES := 7.0
	const VIEW := 45.0
	## While the pay is open nobody goes to a bed with him nearer than where they earn it (tests/floor_pay.gd READ_FAR), and
	## they leave it when he comes as near as they turn round for; with the pay made, not with him this near.
	const HIM_PAY := 7.0
	const HIM_LEAVE := 3.0
	const PATIENCE := 20.0
	## For the break of tests/test_evening_ways.gd only.
	static var through_walls := false
	var bed := -1
	var since := 0.0
	var next_look := 0.0
	var let_be := {}
	var him_pay := HIM_PAY
	var sight := SEES
	## Every unread bed they had in clear view, wherever he was: bed -> [second of the run, how far he was (-1: another storey)].
	var viewed := {}
	## Every bed gone to: [second of the run, bed, how it ended, seconds].
	var went: Array = []

	static func sees(s: Run.RunState, at: Move.Body, facing: float, rec: Dictionary, beds: Array, how_far := SEES) -> bool:
		if int(rec["level"]) != at.level:
			return false
		for part: Vector3 in [Vector3(0.0, 1.2, Bay.DEEP + 0.1), Vector3(Bay.HALF + 0.1, 1.2, 1.2), Vector3(-Bay.HALF - 0.1, 1.2, 1.2)]:
			var q := Beds.point_of(rec, part)
			var d := Vector2(q.x - at.x, q.z - at.z)
			if d.length() > how_far or absf(angle_difference(facing, atan2(-d.x, -d.y))) > deg_to_rad(VIEW):
				continue
			if through_walls:
				return true
			if not Sight.has_line_of_sight(s.plan, Sight.eye_point(at, 1.65), Sight.Point3.make(q.x, q.y, q.z, at.level)):
				continue
			var hid := false
			for b: Dictionary in beds:
				hid = hid or int(b["level"]) == at.level and str(b["state"]) == Bay.DRAWN and Effects._segment_hits_box(at.x, at.z, q.x, q.z, Bay.box(float(b["x"]), float(b["z"]), float(b["yaw"])))
			if not hid:
				return true
		return false

	func _leave(s: Run.RunState, how: String) -> void:
		went.append([snappedf(since, 0.1), bed, how, snappedf(s.t - since, 0.1)])
		let_be[bed] = s.t + PATIENCE
		bed = -1

	## This tick's step to a band or at it, from `from`; false: nothing of the kind to do. `gap`: how far he is; `taken`: beds others are at.
	func pass_by(s: Run.RunState, from: Move.Body, facing: float, gap: float, taken: Array, dt: float) -> bool:
		body = from
		press = -1
		var held := use
		use = false
		var job := Assignment.of_floor(s.dangers)
		if job.get("job", &"") != &"bed_count" or bool(job["done"]):
			return false
		var beds: Array = job["beds"]
		var rec := {}
		for b: Dictionary in beds:
			if int(b["n"][Beds.PLATE]) == bed:
				rec = b
		if not rec.is_empty():
			if int(rec["n"][Beds.MARK]) != Beds.UNREAD:
				_leave(s, "read")
			elif gap < HIM_LEAVE and not Run.quota_reached(s):
				_leave(s, "he came")
			elif s.t - since > PATIENCE:
				_leave(s, "gave up")
		if bed < 0:
			if s.t < next_look:
				return false
			next_look = s.t + 0.2
			for b: Dictionary in beds:
				var plate := int(b["n"][Beds.PLATE])
				if not viewed.has(plate) and int(b["n"][Beds.MARK]) == Beds.UNREAD and sees(s, from, facing, b, beds, sight):
					viewed[plate] = [snappedf(s.t, 0.1), snappedf(gap, 0.1) if is_finite(gap) else -1.0]
			# Two bands with one number are known: there is nothing more to read.
			if gap < (HIM_LEAVE if Run.quota_reached(s) else him_pay) or not Worker.false_bed(beds).is_empty() or s.blink != null and s.blink.ends_at != null:
				return false
			var near := INF
			for b: Dictionary in beds:
				var n := int(b["n"][Beds.PLATE])
				var d := Vector2(float(b["x"]) - from.x, float(b["z"]) - from.z).length()
				if d < near and int(b["n"][Beds.MARK]) == Beds.UNREAD and not n in taken and s.t >= float(let_be.get(n, -INF)) and sees(s, from, facing, b, beds, sight):
					near = d
					rec = b
			if near == INF:
				return false
			bed = int(rec["n"][Beds.PLATE])
			since = s.t
			walk = null
		if str(rec["state"]) in ["stir", "rise"]:
			_face(Beds.wrist_of(rec))
		elif _go(s, Worker.reading_spot(rec, from_foot), "read%d" % bed, dt):
			_face(Beds.wrist_of(rec))
			if str(rec["state"]) == Bay.DRAWN:
				press = Beds.thing_of(rec)
			else:
				_hold(Beds.thing_of(rec), held)
		return true

## Who does the beds with others: as Worker does them, but leaves a bed that somebody else is at or on the way to.
class Sharer extends Worker:
	## Goes for the next bed not in `taken` (plates), or, with `voids`, for the false one once the list shows it. False: nothing here
	## for this one. For the break of tests/test_evening_ways.gd nobody minds the others.
	static var minds_others := true

	func on_beds(s: Run.RunState, from: Move.Body, taken: Array, voids: bool, dt: float) -> bool:
		body = from
		press = -1
		var held := use
		use = false
		var job := Assignment.of_floor(s.dangers)
		var reg: Dictionary = job["register"]
		var beds: Array = job["beds"]
		var target := false_bed(beds)
		var next := {}
		var least := INF
		for b: Dictionary in beds:
			if str(b["state"]) in ["stir", "rise"] and Vector2(b["x"] - from.x, b["z"] - from.z).length() < 4.0 and int(b["level"]) == from.level:
				_face(Beds.wrist_of(b))
				return true
			if int(b["n"][Beds.MARK]) != Beds.UNREAD or minds_others and int(b["n"][Beds.PLATE]) in taken:
				continue
			var d := far_to(b, from)
			if goal_key == "read%d" % int(b["n"][Beds.PLATE]):
				d = -1.0
			if d < least:
				least = d
				next = b
		if not target.is_empty():
			if not voids or int(target["n"][Beds.MARK]) != Beds.BAND_READ:
				return false
			if _go(s, spot(target, 0.0, Bay.DEEP + 0.6), "void%d" % int(target["n"][Beds.PLATE]), dt):
				_face(Beds.aim_point(target, Beds.thing_of(target, true)))
				if str(reg["state"]) != "jam":
					_hold(Beds.thing_of(target, true), held)
			return true
		if next.is_empty():
			return false
		if _go(s, reading_spot(next, from_foot), "read%d" % int(next["n"][Beds.PLATE]), dt):
			_face(Beds.wrist_of(next))
			if str(next["state"]) == Bay.DRAWN:
				press = Beds.thing_of(next)
			else:
				_hold(Beds.thing_of(next), held)
		return true

	## (As Worker counts a way: another storey as sixty metres.)
	static func far_to(b: Dictionary, from: Move.Body) -> float:
		return Vector2(b["x"] - from.x, b["z"] - from.z).length() + (0.0 if int(b["level"]) == from.level else 60.0) + 0.1 * int(b["n"][Beds.PLATE])

class Player extends Whole.Bot:
	var worker: Worker = null
	var passing: Passing = null
	var passing_on := ""
	## Whether they want to run this tick; since when they are winded and do; whether this want of breath is counted.
	var runs := false
	var dry_since := -1.0
	var dry_counted := false
	var chance_counted := false
	var was_at_beds := false
	var look_until := -1.0
	var look_goal := ""
	var refused := ""
	## Where the last new place of the job was looked for.
	var scout: Bot0.Bot = null

	func _init(game: Whole.Game, l: PlayLink, id_: String, k_: int) -> void:
		super(game, l, id_, k_)
		every = 1
		dt = DT
		careless = (game as Evening).fresh

	func _watch_stuck(_s: Run.RunState, _status: StringName) -> void:
		pass

	func _fiddle(_s: Run.RunState, _gap: float, _inp: Dictionary) -> void:
		pass

	func _plan_errands(_s: Run.RunState) -> void:
		_errands = []

	func _record(s: Run.RunState, _res: Entity.OrderlyState, _gap: float, inp: Dictionary) -> void:
		if (g as Evening).at_beds.has(id) and not Run.quota_reached(s):
			was_at_beds = true
			_shared(s, inp)

	## The wait for the car where the resident is held by a look (the Clinic): sim/bot.gd's own waiting players. The
	## careful ones run from it in the dark and come back ("flee"), the new ones stand before the door ("stay").
	var waiter: Bot0.WaitBot = null
	var wait_key := ""

	func _floor_play(s: Run.RunState, me: Run.RunPlayer, inp: Dictionary, res: Entity.OrderlyState, gap: float) -> void:
		if s.phase == &"boarding" and s.seek == null:
			var row: Variant = PlayLink.seek_row_of(link.client().latest, id)
			if row != null and str(row["phase"]) != "out":
				# The car is here: out of the hide first.
				if str(row["phase"]) == "inside" and g.now >= _press_at:
					_press_at = g.now + 1.2
					inp["hide"] = true
				return
		var solo_annex: bool = s.plan.place == &"annex" and g.n == 1
		if solo_annex and s.phase == &"boarding" and res != null and (gap > 3.0 or _far_to(s.car, body) + 1.0 < _far_to(s.car, res.body) or Run.in_car(s.car, body)):
			# The doors are open: in at a run, unless the Temp stands between.
			gait = &"sprint"
			_board(s, s.car, inp)
			return
		if (s.phase == &"away" or s.phase == &"coming" and s.plan.place == &"annex" or s.phase == &"boarding" and solo_annex and not near(s.car.door_x, s.car.door_z, 3.0)) and Run.quota_reached(s) and s.seek == null and res != null and _flee(s, res, gap, inp):
			return   # (whole_runs.gd runs from nothing after 200 s on a floor.)
		if not s.phase in [&"coming", &"boarding"] or res == null or s.plan.place != &"clinic":
			super(s, me, inp, res, gap)
			return
		var dark: bool = s.blink != null and s.blink.ends_at != null
		if not dark and _heal(s, inp):
			return
		if wait_key != _floor:
			wait_key = _floor
			waiter = Bot0.create_wait_bot(s, id, k, &"stay" if careless else &"flee")
			# From where they stand to the landing first.
			waiter.mode = &"return"
		waiter.body = body
		Bot0.step_wait_bot(s, waiter, dt)
		want = Vector2(waiter.body.x - body.x, waiter.body.z - body.z)
		gait = waiter.gait
		yaw = waiter.yaw
		pitch = waiter.pitch
		if not careless and s.phase == &"boarding" and Run.in_car(s.car, body) and g.now - g._phase_at < 40.0:
			for q in s.players:
				if q.status == &"ok" and not Run.in_car(s.car, q.body):
					inp["hold"] = true

	## The Orderly stands while somebody looks at it, so nobody who knows that runs from it: past it and on, the eyes on it. Only who
	## has their hands on something of the job backs off, and then not again for 20 s. The new ones run as whole_runs.gd has it, but
	## not twice within 8 s: they would go back and forth before it for ever.
	var backed := -INF
	var _past := false
	var _led := -INF
	var _round_until := -INF
	var hid_at := Vector2.INF
	var _way_still := 0.0
	var _was_at := Vector2.INF

	## Somewhere further from it than here without passing it (bot.gd flee_goal finds nothing with it this close), or null.
	func _beyond(plan: Floor.FloorPlan, from: Move.Body) -> Floor.Pos:
		var mine := Floor.distances_from(plan, Move.cell_of(plan, body))
		var its := Floor.distances_from(plan, Move.cell_of(plan, from))
		var best := -1
		for i in mine.size():
			if mine[i] >= 2 and mine[i] <= 10 and its[i] > mine[i] and (best < 0 or its[i] - 0.25 * mine[i] > its[best] - 0.25 * mine[best]):
				best = i
		return Bot0.flee_goal(plan, body, from, true) if best < 0 else Floor.pos_from_index(plan, best)

	static func _far_to(car: Variant, at: Variant) -> float:
		return Vector2(car.door_x - at.x, car.door_z - at.z).length()

	func _flee(s: Run.RunState, res: Entity.OrderlyState, gap: float, inp: Dictionary) -> bool:
		if s.plan.place == &"clinic":
			if s.t < backed and s.t >= _panic_until:
				return false
			if not careless and s.t >= _panic_until and not (gap < 3.0 and worker != null and worker.use):
				return false
			var was := _panic_until
			var on := super(s, res, gap, inp)
			if _panic_until > was:
				backed = _panic_until + (8.0 if careless else 20.0)
			return on
		if (careless or s.phase in [&"coming", &"boarding"]) and not (s.plan.place == &"annex" and (g.n == 1 or not careless)):
			return super(s, res, gap, inp)
		if s.plan.place == &"annex":
			# The Temp goes only for whoever is alone: to the nearest friend, or, alone on the floor, off at a walk (it is slower).
			var hunted: bool = res.mode == &"windUp" or res.lonely_phase == &"chase" and res.lonely_target != null and str(res.lonely_target) == id
			if not hunted and s.t >= _panic_until:
				return false
			var friend: Run.RunPlayer = null
			for q in s.players:
				if q.id != id and q.status == &"ok" and q.body.level == body.level and (friend == null or _far(q.body) < _far(friend.body)):
					friend = q
			if friend != null:
				reach(s, friend.body.x, friend.body.z, friend.body.level, 1.0)
				return true
			# At a run until there is room to work in again: the second desk of the two signatures wants 13.5 s on the spot, so for that
			# the Temp (2.6 m/s, always coming) is led round until its way to them is long enough; 60 s at most.
			var way := float(Floor.distances_from(s.plan, Move.cell_of(s.plan, res.body))[Floor.pos_index(s.plan, Move.cell_of(s.plan, body))]) * s.plan.cell_size
			var job := Assignment.of_floor(s.dangers) if s.assignments else {}
			var room := 11.0
			if job.get("job") == &"signatures" and int(job["part"]) == 1 and s.phase == &"away":
				# (Made for the 12 s the desk takes to warm; a desk that warms sooner wants less room, if they go by that.)
				room = 38.0 if (g as Evening).lead_as_12 else 38.0 - 2.6 * (12.0 - float(job["two"]["n"][0]))
			if hunted and not _past and gap < (2.5 if careless else 4.0):
				_past = true
				_led = s.t
			if _past and (way >= room or s.t - _led > 60.0 and gap > 6.0):
				_past = false
				_panic_until = -INF
			if _past and s.t >= _panic_until - 2.0:
				_panic_until = s.t + 4.0
				_panic_goal = Bot0.flee_goal(s.plan, body, res.body, false)
				if _panic_goal == null:
					_panic_goal = Bot0.flee_goal(s.plan, body, res.body, true)
			if s.t < _panic_until and _panic_goal != null:
				gait = &"sprint"
				return go(s, _panic_goal)
			return false
		if s.plan.place == &"arboretum":
			# It goes by its ears: still while it leans close by, off the place it comes to at a creep, never at a run. Whoever does the
			# ring test has their own way with it (tests/trunk_worker.gd).
			var keeper: Variant = s.garden.keeper if s.garden != null else null
			if keeper == null or worker is Trunk and Run.job_missing(s) and _lead(s) == id:
				return false
			if gap < 5.0 and keeper.mode in [&"lean", &"beat", &"tilt"]:
				want = Vector2.ZERO
				return true
			if keeper.mode == &"coming" and keeper.target != null and s.t >= _panic_until:
				var to := Move.Body.make(keeper.target.x, keeper.target.z, body.level, body.y)
				if _far(to) < 5.0:
					_panic_until = s.t + 5.0
					_panic_goal = _beyond(s.plan, to)
			elif gap < 5.0 and s.t >= _panic_until:
				_panic_until = s.t + 5.0   # He stands: off from him before anything else, never past him.
				_panic_goal = _beyond(s.plan, res.body)
			if s.t < _panic_until:
				if _panic_goal == null or not go(s, _panic_goal):
					want = Vector2.ZERO
				gait = &"creep"
				return true
			if gap < 12.0:
				gait = &"creep"
			return false
		return super(s, res, gap, inp)

	func _far(b: Move.Body) -> float:
		return Vector2(b.x - body.x, b.z - body.z).length()

	func _watch(s: Run.RunState, res: Entity.OrderlyState, gap: float) -> void:
		if careless or s.plan.place != &"clinic":
			super(s, res, gap)
		elif gap < 20.0:
			aim(res.body.x, res.body.z, res.body.y + 1.6)

	## (whole_runs.gd looks only within 9 m.)
	func _rooms(s: Run.RunState, me: Run.RunPlayer, inp: Dictionary) -> void:
		if (g as Evening).escaping == id:
			gait = &"sprint"   # (Before the way is asked for: a step is as long as the gait has it.)
			if _panic_goal == null or s.t >= _panic_until or not go(s, _panic_goal):
				_panic_until = s.t + 4.0
				_panic_goal = Bot0.flee_goal(s.plan, body, threat(s).body, true)
				if _panic_goal != null:
					go(s, _panic_goal)
			return
		super(s, me, inp)
		var res := threat(s)
		if not careless and s.plan.place == &"clinic" and res != null and res.body != null and res.body.level == body.level and not inp.has("invOp") and inp.get("use", false) != true:
			_watch(s, res, Vector2(res.body.x - body.x, res.body.z - body.z).length())

	## Everybody picks a friend up, the new ones too.
	func _heal(s: Run.RunState, inp: Dictionary) -> bool:
		if (g as Evening).help != "all" and (g as Evening).at_beds.has(id) and not Run.quota_reached(s) and FP._hurt_of(s, g.row(id)) == null:
			return false   # While the pay is open the nearest goes, as among those who earn.
		var was := careless
		careless = false
		var on := super(s, inp)
		careless = was
		return on

	func _ride(s: Run.RunState, _inp: Dictionary) -> void:
		var ev := g as Evening
		if g.place() != &"prison" and s.car != null and g.ward() == null and Run.in_car(s.car, body):
			var to := Run.car_body(s.car, 0.8 + 0.6 * float(k / 2 % 4) / 2.0, -0.5 + float(k % 2))
			if not near(to.x, to.z, 0.1):
				straight(to.x, to.z)
		# No card and no contract is taken: the evenings with and without jobs are to differ in the jobs alone.
		var a: Array = [0, 0, "", 0, 0, 0, 0, 0, ""]
		if s.deal != null and (s.deal as Deal.DealState).offer != null:
			a[0] = (s.deal as Deal.DealState).offer.seq
			a[1] = Deal.PASS
		if s.terminal != null and (s.terminal as Contract.TerminalState).offer != null:
			a[5] = (s.terminal as Contract.TerminalState).offer.seq
			a[6] = Contract.PASS
			a[8] = id
		if a[0] != 0 or a[5] != 0:
			_inp["deal"] = a
		if ev.reel_at >= 0.0:
			_inp["skipReelAt"] = ev.reel_at

	func _at_home(s: Run.RunState, inp: Dictionary) -> void:
		var waking: bool = s.shop_state != null and s.shop_state.wake_until >= 0.0
		_home_key = "%d" % s.day_index + ("w" if waking else "")
		if waking:
			_home.clear()
		elif _home.is_empty() or str(_home[0].kind) != "bed":
			_home.assign([{"kind": "bed"}])
		super(s, inp)

	## Whoever is new walks about before each new place of the job. True while at it.
	func _looks(s: Run.RunState, goal: String) -> bool:
		if not careless:
			return false
		if goal != look_goal:
			look_goal = goal
			look_until = s.t + rng.randf_range(15.0, 45.0)
			scout = null
		if s.t >= look_until:
			return false
		var ev := g as Evening
		if ev.ward() != null:
			return true
		if scout == null:
			scout = Bot0.create_bot(s.plan, id, "%s/%s/%s" % [g.seed, goal, id], -1.0, false, Move.cell_of(s.plan, body))
		scout.body = body
		Bot0.step_bot(s.plan, scout, dt, null, Stamina.WALK_SPEED, CB._solids)
		want = Vector2(scout.body.x - body.x, scout.body.z - body.z)
		yaw = scout.yaw
		pitch = scout.pitch
		return true

	## The bed count shared out (`share`): the register's finder first, then everybody who is at the beds a bed of their own.
	func _shared(s: Run.RunState, inp: Dictionary) -> void:
		var ev := g as Evening
		var job := Assignment.of_floor(s.dangers)
		var crew: Array[Player] = []
		for own: bool in [true, false]:   # Whose work it was from the start come first: they have looked for longest.
			for b: Player in g.bots:
				if ev.helps(b) and (b.k >= 2) == own and g.row(b.id).status == &"ok":
					crew.append(b)
		if not ev.helps(self):
			# The pay is made: to the lift, as the new ones do, where the call is refused.
			var first := true
			for b: Player in g.bots:
				if b.k < k and not ev.helps(b) and g.row(b.id).status == &"ok":
					first = false
			var spot := Run.car_body(s.car, -0.7 - 0.5 * float(k / 3), 0.4 * float(k % 3 - 1))
			if reach(s, spot.x, spot.z, s.car.level, 0.4) and first and s.phase == &"away" and Run._at_call(body, s.car, {}):
				inp["call"] = true
				ev.shared_refused = _floor
			return
		if worker == null or ev.worker_floor.get(id, "") != _floor:
			ev.worker_floor[id] = _floor
			worker = Sharer.new()
			worker.me = id
			worker.steps_back = not careless
			worker.from_foot = k % 2 == 0
			look_goal = "first"
			look_until = float(ev.first_look(s, id)["until"])   # They look about at the start, like everybody.
			scout = null
		if careless and look_goal != "" and _looks(s, look_goal):
			return
		var on := false
		if str(job["register"]["state"]) == "closed":
			if crew[0] != self:
				_along(s, crew[0])
				return
			on = worker.step(s, body, dt)
		else:
			var taken: Array[int] = []
			for b in crew:
				if b != self and b.worker is Sharer and ev.worker_floor.get(b.id, "") == _floor and b.worker.goal_key.begins_with("read"):
					taken.append(b.worker.goal_key.trim_prefix("read").to_int())
			on = (worker as Sharer).on_beds(s, body, taken, ev.voider == id, dt)
		if not on:
			for b in crew:
				if b != self:
					_along(s, b)
					return
			return
		if careless and worker.goal_key != look_goal and _looks(s, worker.goal_key):
			return
		want = Vector2(worker.body.x - body.x, worker.body.z - body.z)
		_goal = Vector3(worker.body.x, body.level, worker.body.z)
		yaw = worker.yaw
		pitch = -0.3
		inp["use"] = worker.use
		if worker.press >= 0:
			inp["invOp"] = "lock"
			inp["invArg"] = worker.press

	func _along(s: Run.RunState, b: Player) -> void:
		var at := g.row(b.id).body
		if at.level != body.level or not near(at.x, at.z, 3.0 + float(k)):
			reach(s, at.x, at.z, at.level, 2.0)

	func _lead(s: Run.RunState) -> String:
		for p in s.players:
			if p.status == &"ok":
				return Worker.on_job(s, p.id)
		return Worker.on_job(s, "")

	func _job(s: Run.RunState, inp: Dictionary) -> void:
		var ev := g as Evening
		if ev.share and s.plan.place == &"clinic":
			_shared(s, inp)
			return
		if ev.eyes and ev.passes(s, self, body, yaw):
			want = Vector2(passing.body.x - body.x, passing.body.z - body.z)
			_goal = Vector3(passing.body.x, body.level, passing.body.z)
			yaw = passing.yaw
			pitch = -0.3
			inp["use"] = passing.use
			if passing.press >= 0:
				inp["invOp"] = "lock"
				inp["invArg"] = passing.press
			return
		var first := _lead(s)
		var lead := g.row(first)
		if lead != null and first != id:
			if not careless and s.plan.place == &"arboretum":
				# Who does not strike keeps still, by the lift.
				var by := Run.car_body(s.car, -1.6 - 0.8 * float(k / 3), 0.8 * float(k % 3 - 1))
				reach(s, by.x, by.z, s.car.level, 0.5)
				return
			if lead.body.level != body.level or not near(lead.body.x, lead.body.z, 3.0 + float(k)):
				reach(s, lead.body.x, lead.body.z, lead.body.level, 2.0)
			return
		if careless and refused != _floor:
			# To the lift first, and the call is refused.
			var spot := Run.car_body(s.car, -0.7, 0.0)
			if reach(s, spot.x, spot.z, s.car.level, 0.4) and s.phase == &"away" and Run._at_call(body, s.car, {}):
				inp["call"] = true
				refused = _floor
			return
		var job := Assignment.of_floor(s.dangers)
		var kind: StringName = job["job"]
		if worker == null or ev.worker_floor.get(id, "") != _floor:
			ev.worker_floor[id] = _floor
			look_goal = ""
			if careless and kind == &"track_gap":
				var w := Piece.new()
				w.searches = true
				w.rng = Rng.make_rng("%s/%s" % [g.seed, _floor])
				worker = w
			elif kind == &"trunk_tags":
				var w := Trunk.new()
				w.begin(s)
				if not careless:
					w.tags = {1: true, 2: true, 3: true}   # It knows the way.
				worker = w
			else:
				worker = Worker.new()
			worker.me = id
			worker.steps_back = not careless
			worker.from_foot = k % 2 == 0
		if careless and not kind in [&"track_gap", &"trunk_tags"] and look_goal != "" and _looks(s, look_goal):
			return
		if g.n == 1 and not careless and kind == &"signatures" and link.tank != null:
			worker.pace = Stamina.SPRINT_SPEED if not link.tank.winded and link.tank.level > 0.3 else Stamina.WALK_SPEED
			gait = &"sprint" if worker.pace > Stamina.WALK_SPEED else &"walk"
		var on := false
		if worker is Piece:
			on = (worker as Piece).fit(s, body, dt)
		elif worker is Trunk and s.t < _round_until and worker.ways.size() > 0:
			# (It walks by the middles of cells; where something solid stands on one, round it by the way everybody else goes.)
			var to := (worker as Trunk).wood.mid(worker.ways[worker.ways.size() - 1])
			if worker.gait == &"creep":
				gait = &"creep"
			if reach(s, to.x, to.y, body.level, 0.3):
				_round_until = -INF
			return
		elif worker is Trunk:
			if _way_still > 1.0:
				_way_still = 0.0
				_round_until = s.t + 6.0
			on = (worker as Trunk).go_on(s, body, dt)
			var here := Vector2(body.x, body.z)
			_way_still = _way_still + dt if here.distance_to(_was_at) < 0.01 and here.distance_to(Vector2(worker.body.x, worker.body.z)) > 0.02 else 0.0
			_was_at = here
			gait = (worker as Trunk).gait
			ev.whistle[id] = (worker as Trunk).whistle
		else:
			on = worker.step(s, body, dt)
		if not on:
			return
		if careless and not kind in [&"track_gap", &"trunk_tags"] and worker.goal_key != look_goal and _looks(s, worker.goal_key):
			return
		want = Vector2(worker.body.x - body.x, worker.body.z - body.z)
		_goal = Vector3(worker.body.x, body.level, worker.body.z)
		yaw = worker.yaw
		pitch = -0.3
		inp["use"] = worker.use
		if worker.press >= 0:
			inp["invOp"] = "lock"
			inp["invArg"] = worker.press

	## The way is searched to within 0.4 m; the last step to a crank is straight on.
	## Never more than MOST_SPOTS are searched (2 ms each; a way found takes about 400), and after none was found not again for 20 s.
	const MOST_SPOTS := 4000
	## His body is solid and may hang over the only walkway (seed ev-0, crew 4, second 2479). He stays as long as he hears a step
	## there: off at a creep, and still until he is home.
	const OFF_HIM := 8.0
	var _barred := false
	func _wait_for_him(w: Ward) -> void:
		var at := Vector3(body.x, body.y, body.z)
		if not w.roam.out() and w.encounter == &"idle":
			_barred = false
			_route.clear()
			_route_t = g.now
			return
		gait = &"creep"
		var best := at.distance_to(w.roam.at)
		if best >= OFF_HIM:
			return
		for i in 16:
			var to := w.walk(at, Vector2.from_angle(TAU * i / 16.0) * 0.6, true)
			if to.distance_to(w.roam.at) > best + 0.05:
				best = to.distance_to(w.roam.at)
				want = Vector2(to.x - at.x, to.z - at.z).limit_length(Stamina.CREEP_SPEED * dt)
	func _ward_go(to: Vector3, d := 0.5) -> bool:
		if not near(to.x, to.z, d) and (_route_goal.distance_to(to) > 0.3 or (_route.is_empty() and g.now >= _route_t)) and g.route_free():
			_route = Whole.WardRoute.find(ward.model, Vector3(body.x, body.y, body.z), Vector2(to.x, to.z), 0.4, MOST_SPOTS, 0, null, to.y)
			_route_goal = to
			_route_t = g.now + 4.0
			if _route.is_empty():
				_route_t = g.now + 20.0
				(g as Evening).no_way += 1
				_barred = g.ward().roam != null and g.ward().roam.out()
				g.note("%s finds no way on the Ward from (%.2f %.2f %.2f) to (%.2f %.2f %.2f)" % [id, body.x, body.y, body.z, to.x, to.y, to.z])
		if super(to, d):
			return true
		if _route.is_empty() and near(to.x, to.z, 0.6) and absf(to.y - body.y) < 1.0:
			straight(to.x, to.z)
		return false

	func _ward(s: Run.RunState, inp: Dictionary) -> void:
		var w := g.ward()
		if w.hidden.has(id):
			# Out of the hide the pay was earned in, once he is gone.
			if (w.encounter in [&"idle", &"returning"] or careless and w.encounter == &"lingering") and g.now >= _press_at:
				_press_at = g.now + 1.0
				inp["hide"] = true
				hid_at = Vector2(body.x, body.z)
				gait = &"creep"   # (Getting out at a walk is heard as a step: sim/ward/state.gd, the body jumps from the hide's spot to theirs.)
			return
		if hid_at != Vector2.INF and not w.walk_clear(Vector3(body.x, body.y, body.z), Vector3(body.x, body.y, body.z)):
			# floor_pay.gd puts them up against the furniture itself: to the nearest spot where the way goes on.
			for i in 160:
				var by := Vector3(body.x, body.y, body.z) + Vector3(0.1 + 0.1 * float(i / 16), 0.0, 0.0).rotated(Vector3.UP, TAU * float(i % 16) / 16.0)
				if w.walk_clear(by, by) and w._walls_clear(Vector3(body.x, body.y + 1.6, body.z), by + Vector3.UP * 1.6):
					g.host()._place(id, Move.Body.make(by.x, by.z, 0, by.y), s.depth, s)
					_route.clear()
					gait = &"creep"
					return
		if hid_at != Vector2.INF:
			# He is not far: at a creep until well out of there (a walk under his house is heard).
			if hid_at.distance_to(Vector2(body.x, body.z)) > (4.0 if careless else 10.0) or s.phase != &"away":
				hid_at = Vector2.INF
			else:
				gait = &"creep"
		if _barred and ward != null and s.phase == &"away" and not w.webbed.has(id):
			_wait_for_him(w)
			return
		_barred = false
		if not careless and ward != null and s.phase == &"away" and not w.webbed.is_empty() and not w.webbed.has(id) and not w.encounter in [&"idle", &"returning"]:
			# A friend is in the web and he is still about: wait well away from him. (whole_runs.gd sets out for the friend while he is
			# more than 9 m off and for the exchange while he is not: on that line it turned round every tick, seed ev-0, second 2395.)
			var arm := w.posed_limb(s.t)
			var off := INF
			for q in arm:
				off = minf(off, q.distance_to(Vector3(body.x, body.y + 1.25, body.z)))
			if off > 6.0:
				return
		if careless and ward != null and Run.quota_reached(s) and Run.job_missing(s) and w.webbed.is_empty() and k == g.first_up() and s.phase == &"away":
			var line := Assignment.of_floor(s.dangers)
			if line.get("job") == &"wrong_address" and _looks(s, "exchange%d" % int(line["part"])):
				return
		super(s, inp)

# ---------------------------------------------------------------------------------------------

class Evening extends Whole.Game:
	var fresh := false
	var jobs := true
	## The new crew that reads the bands it passes; who owns Second Wind ("", "one", "all"); live settings, and from when.
	var eyes := false
	var wind := ""
	var tune := {}
	## Switches of the rules this evening is played without, by the names of their arguments (HostRules.test_off).
	var without: Array[String] = []
	var tune_from := 0.0
	var _tuned := [{}, 0]
	## Alone on the Annex: the Temp is led round for as much room as a desk that warms in 12 s wants, whatever this one takes.
	var lead_as_12 := false
	## A run to hold the others against: the first player stands still for so many seconds, 20 s after the doors open, and nothing
	## else is changed. How often that alone turns a floor's end says how much a turned end says elsewhere.
	var nudge := 0.0
	## While they earn the pay the bots have a tank of their own (tests/floor_pay.gd), and in a lapse it is stepped twice a tick, once
	## walking and once running: they ran on at full speed though the host had them winded. True: they go by the host's tank. False
	## only to play an evening of before 29 December 2026 again as it was (`wind` always goes by the host's).
	var breath := true
	## The Clinic's work shared out: who is at the beds this tick (_share_out), who goes to void, the floor whose call was refused.
	var share := false
	var at_beds := {}
	var voider := ""
	var shared_refused := ""
	## Who goes to a friend who is down while the pay is open: "", "stock" or "all" (see the top); who of the earners is at that this tick
	## by the way of after the pay; the clocks of the lapses of whoever is at the beds, with "stock".
	var help := ""
	var aiding := {}
	var slips := RandomNumberGenerator.new()
	## For the break of tests/test_evening_ways.gd only: "all" sends the nearest alone.
	static var only_nearest := false
	## The trial of an escape: how near the resident comes before it begins (0: none), and who is at it now.
	var escape := 0.0
	var escaping := ""
	const ESCAPE_FOR := 8.0
	const ESCAPE_SEEN := 30.0
	## Second Wind kept for an escape: used only by whoever does not earn, with the resident after somebody this near (0: at once).
	var wind_saved := 0.0
	## A chance for that is written down for everybody, owner or not, within this many metres.
	const CHANCE := 10.0
	## The passing crew goes to a bed only with him further off than this while the pay is open.
	var him_off := Passing.HIM_PAY
	## How far off it notices a bay.
	var bed_sight := Passing.SEES
	var _owners: Array[String] = []
	## What the crew owns ("", "own"), and whether what they are exposed to is written down without it (tests/evening_kit.gd).
	var outfit := ""
	var watching := false
	var kit: Kit = null
	var quick: Quick = null
	var rules: HostRules = null
	var floors_most := 7
	## For a look at one floor: the lobby's floor picker.
	var from_floor := -1
	var minutes := 90.0
	var worker_floor := {}
	var whistle := {}
	var reel_at := -1.0
	## A row for every floor played (row_()), and for every day ended.
	var rows: Array[Dictionary] = []
	var day_rows: Array[Dictionary] = []
	## Seconds on floors: riding and the prison are not counted.
	var on_floors := 0.0
	var row_now: Dictionary = {}
	var pay_crew: FP.Crew = null
	var ward_bots := {}
	var ward_plan := {}
	var ward_seen: Ward = null
	var hung_at := {}
	var ward_rng := RandomNumberGenerator.new()
	var lapse := {}
	var cuts := RandomNumberGenerator.new()
	var _quiet_from := 0.0
	var _dark_from := INF
	var _mark := ""
	var _earned := 0.0
	var _tick_event := false
	var said := Callable()
	## Prints where everybody is each so many seconds.
	var show_every := 0.0
	## For the watchdog of tools/evening.gd, which reads them from a second thread: what the tick is at (PARTS), whose turn it is,
	## and since when it runs (the bots' part and the host's part each from their own beginning). An evening that takes longer than real_minutes on the clock on the wall ends as stuck.
	const PARTS: Array[String] = ["between", "screens", "pay", "a bot thinks", "a bot sends", "the host's step", "the roam graph before the floor", "the roam graph's part", "the next floor", "the floor's layout", "the watch"]
	## Per place: the host's longest tick in ms, which tick that was, and how many took more than 50 ms.
	var host_worst := {}
	## Searches on the Ward that found no way.
	var no_way := 0
	var at_part := 0
	var at_bot := 0
	var tick_from := 0
	var real_minutes := 10.0
	var _real_from := Time.get_ticks_msec()

	func _init(seed_: String, n_: int, fresh_: bool, jobs_: bool) -> void:
		super(seed_, n_, false)
		fresh = fresh_
		jobs = jobs_
		cuts.seed = hash("%s/%d/lapses" % [seed_, n_])
		slips.seed = hash("%s/%d/slips" % [seed_, n_])

	func begin() -> void:
		Session.deck = Places.FULL
		var say := func(_l: String) -> void: pass
		var r := Room.new(WsServer.new("ev1", false, say), say)
		r.fixed_seed = seed
		r.configure_campaign_trades({})
		r.start_on = from_floor
		var ids: Array[String] = []
		for i in n:
			var id := "c%d" % (i + 1)
			ids.append(id)
			r.people[id] = "P%d" % (i + 1)
			r.ready[id] = 0.0
		HostRules.test_off.assign(without + ([] as Array[String] if jobs else ["assignments"] as Array[String]))
		r._start(0.0)
		rules = r.rules
		var tuning := r.desk.in_force()
		var rev := r.desk.rev
		r.host.close()
		quick = Quick.new(Transport.Transport.new(), seed, ids, 0.0, Callable(rules, "prepare"), Callable(rules, "step"), ids)
		breath = breath or wind != ""
		if wind != "":
			_owners.assign(ids if wind == "all" else [ids[0]])
			quick.state = _wind_bought(quick.state, _owners)
		if outfit != "" or watching:
			kit = Kit.new(self)
		if outfit != "":
			quick.state = kit.equip(quick.state, ids)
		quick.enable_late_floors("")
		_tuned = [tuning, rev]
		quick.set_tuning(tuning.merged(tune, true) if tune_from <= 0.0 else tuning, rev)
		HostRules.test_off.clear()
		if quick.state.recreation != null:
			quick.state.recreation.secret = "whole"
		for i in n:
			var hp: Host.HostPlayer = quick._players[ids[i]]
			hp.connected = true
			hp.joined = true
			hp.name = "P%d" % (i + 1)
			bots.append(Player.new(self, Link.new(), ids[i], i))

	## Second Wind the way a player comes by it: one share in the wallet, the purchase at the prison's window made by the game's own
	## step, kept in their stamped save, and the save handed in as the run starts (server/room.gd _start).
	static var _slip := {}
	static func _wind_bought(s0: Run.RunState, owners: Array[String]) -> Run.RunState:
		if _slip.is_empty():
			var cabinet: GDScript = load("res://tests/prop_cabinet.gd")
			var shopping: GDScript = load("res://tests/prop_shop.gd")
			var home: Run.RunState = cabinet.home_run("evening-wind", cabinet.ids_of(1))
			home = Run.with_second_wind(Run.with_deep_pockets(shopping.with_credits(home, {"p0": Shop.SHARE})))
			home = cabinet.tick(home, {"p0": shopping.window(home, 3)}, {"p0": ["skill", 2]}).state
			_slip = Profiles.collect(home, "p0", Save.fresh("0123456789abcdef"), "P", false)
		var key := PackedByteArray()
		key.resize(32)
		var saves := Profiles.new(key)
		var s := s0
		for id in owners:
			var mine := _slip.duplicate(true)
			mine["player"] = "%016x" % (id.hash() + 1)
			saves.join(id, id, Save.seal(mine, key))
			s = saves.apply_for(s, id, id)
			var got: Upgrades.UpgradeState = s.wallets.get(id)
			assert(got != null and got.owned == (["second_wind"] as Array[String]) and got.credits == 0, "Second Wind was not bought")
		return s

	func host() -> Host:
		return quick

	## Whether this one reads a band they pass; `b.passing` has the step.
	func passes(s: Run.RunState, b: Player, from: Move.Body, facing: float) -> bool:
		if not eyes or s.phase != &"away" or s.plan.place != &"clinic" or row_now.is_empty() or int(row_now["refused"]) > 0:
			return false
		if b.passing == null or b.passing_on != _floor_key:
			b.passing = Passing.new()
			b.passing_on = _floor_key
			b.passing.from_foot = b.k % 2 == 0
			b.passing.him_pay = him_off
			b.passing.sight = bed_sight
			row_now["more"]["passes"][b.id] = b.passing.went
			row_now["more"]["viewed"][b.id] = b.passing.viewed
		var him := Run.nearest_orderly(s, from)
		var gap := Vector2(him.body.x - from.x, him.body.z - from.z).length() if him != null and him.body.level == from.level else INF
		return b.passing.pass_by(s, from, facing, gap, bots.filter(func(o: Player) -> bool: return o != b and o.passing != null).map(func(o: Player) -> int: return o.passing.bed), DT)

	## Winded and still wanting to run: counted once for each want of breath, and whoever owns Second Wind presses sprint again.
	func _breath(s: Run.RunState, b: Player, hp: Host.HostPlayer, earns := false) -> void:
		if not hp.stamina.winded:
			b.dry_counted = false
			b.chance_counted = false
		if not hp.stamina.winded or not b.runs or row_now.is_empty():
			b.dry_since = -1.0
			return
		if b.dry_since < 0.0:
			b.dry_since = now
		if not b.dry_counted:
			b.dry_counted = true
			row_now["more"]["winded"].append([snappedf(s.t - float(row_now["opened"]), 0.1), b.id])
		var his := _hunter(s, b.body) if not earns and b.body != null else -1.0
		if his >= 0.0 and his <= CHANCE and not b.chance_counted:
			b.chance_counted = true
			row_now["more"]["chances"].append([snappedf(s.t - float(row_now["opened"]), 0.1), b.id, his, _stage()])
		if wind_saved > 0.0 and (his < 0.0 or his > wind_saved):
			return
		if _owners.has(b.id) and now - b.dry_since >= 0.5 and hp.inv_pending.is_empty() and Run.can_second_wind(s, b.id):
			hp.inv_pending = [&"skill", 3]   # (client/main.gd: sprint pressed again while winded)
		if kit != null:
			kit.wind(s, b, hp)

	## How far off a resident is who is after somebody, on this storey; else -1.
	func _hunter(s: Run.RunState, at: Move.Body) -> float:
		var after := false
		var o := Run.nearest_orderly(s, at)
		if s.garden != null:
			after = s.garden.keeper.mode in [&"tilt", &"coming"]
		elif o != null:
			after = o.mode in [&"hunting", &"windUp"]
		return _him(s, at) if after else -1.0

	func _stage() -> String:
		return "pay" if float(row_now["pay"]) < 0.0 else ("lift" if float(row_now["called"]) >= 0.0 else "job")

	## Whether this one does the beds, now or as soon as the resident and their friends let them.
	func helps(b: Player) -> bool:
		return b.k >= 2 or shared_refused == b._floor or int(row_now.get("refused", 0)) > 0

	## Who is at the beds while the pay is open; and once the list shows the false one, who voids it: the nearer. The rest earn.
	func _share_out(s: Run.RunState) -> void:
		at_beds.clear()
		if not share or s.phase != &"away" or s.plan.place != &"clinic" or not s.assignments or not Run.job_missing(s):
			return
		var wrong := Worker.false_bed(Assignment.of_floor(s.dangers).get("beds", []))
		var able := bots.filter(func(b: Player) -> bool: return helps(b) and row(b.id).status == &"ok")
		if wrong.is_empty():
			voider = ""
		elif able.all(func(b: Player) -> bool: return b.id != voider):
			var least := INF
			for b: Player in able:
				var d := Sharer.far_to(wrong, row(b.id).body)
				if d < least:
					least = d
					voider = b.id
		for b: Player in bots:
			if helps(b) and (wrong.is_empty() or b.id == voider):
				at_beds[b.id] = true
		if help != "stock" or Run.quota_reached(s):
			return
		for b: Player in bots:
			var p := row(b.id)
			if not at_beds.has(b.id) or p.status != &"ok":
				continue
			var l := first_look(s, b.id)
			if s.t >= float(l["next"]):   # (Their lapses go by like the earners', and show only while a friend waits.)
				l["first"] = false
				l["kind"] = slips.randi_range(0, 2)
				l["until"] = s.t + slips.randf_range(6.0, 10.0)
				l["next"] = float(l["until"]) + slips.randf_range(35.0, 55.0)
				l["shout"] = -1.0
				l["to"] = null
				b.scout = null
			if FP._hurt_of(s, p) != null:
				at_beds.erase(b.id)
				_start_anew(b.id)

	## Whoever comes back among the earners from something else looks for their way anew.
	func _start_anew(id: String) -> void:
		if pay_crew != null and pay_crew.minds.has(id) and not _was_earning.has(id):
			var mind: FP.P = pay_crew.minds[id]
			mind.walk = null
			mind.route = null
			mind.repath_at = 0.0
	var _was_earning := {}

	## Whom somebody would go to by the way of after the pay (tests/whole_runs.gd _heal), and how far that is; else [null, INF].
	func _friend_down(s: Run.RunState, p: Run.RunPlayer) -> Array:
		var best: Run.RunPlayer = null
		var least := 45.0
		for q in s.players:
			if q.id == p.id or q.status != &"down" or (q.body.level != p.body.level and s.plan.place != &"clinic") or _he_is_by(s, q, 4.0):
				continue
			var d := Vector2(q.body.x - p.body.x, q.body.z - p.body.z).length()
			if d < least:
				best = q
				least = d
		return [best, least if best != null else INF]

	func _he_is_by(s: Run.RunState, q: Run.RunPlayer, off: float) -> bool:
		var his := Run.nearest_orderly(s, q.body)
		return his != null and his.body != null and his.body.level == q.body.level and Vector2(his.body.x - q.body.x, his.body.z - q.body.z).length() < off

	func in_lapse(s: Run.RunState, id: String) -> bool:
		var l := first_look(s, id)
		return s.t < float(l["until"]) or s.t >= float(l["next"])

	## With `help` "all": who of the earners goes to a friend this tick instead of earning.
	func _go_and_help(s: Run.RunState) -> void:
		var were := aiding
		aiding = {}
		if help == "all" and ward() == null and s.phase == &"away" and not Run.quota_reached(s):
			for b: Player in bots:
				var p := row(b.id)
				if p.status != &"ok" or at_beds.has(b.id) or b.id == escaping or b.held():
					continue
				var to := _friend_down(s, p)
				if to[0] == null or only_nearest and FP._hurt_of(s, p) == null:
					continue
				var there: bool = (to[0] as Run.RunPlayer).body.level == p.body.level and float(to[1]) <= Run.HEAL_REACH - 0.25
				if there or not fresh or not in_lapse(s, b.id):
					aiding[b.id] = true
		for id: String in were:
			if not aiding.has(id):
				_was_earning.erase(id)
				_start_anew(id)

	func _escape(s: Run.RunState) -> void:
		if escape <= 0.0 or row_now.is_empty() or float(row_now["opened"]) < 0.0:
			return
		var e: Dictionary = row_now["more"].get_or_add("escape", {})
		var at := s.t - float(row_now["opened"])
		var b: Player = bots[0]
		var p := row(b.id)
		var hp: Host.HostPlayer = host()._players[b.id]
		if e.is_empty():
			var his := _hunter(s, p.body)
			if s.phase == &"away" and at >= 20.0 and p.status == &"ok" and not b.held() and his <= escape and his > escape - 2.0:
				escaping = b.id
				b._panic_goal = null
				hp.stamina = Stamina.Stamina.make(0.0, true, hp.stamina.tank)
				e.merge({"t": snappedf(at, 0.01), "gap": his, "nearest": his, "x": p.body.x, "z": p.body.z, "stage": _stage()})
			return
		var since := at - float(e["t"])
		if escaping != "" and (p.status != &"ok" or since > ESCAPE_FOR):
			escaping = ""
			if pay_crew != null and pay_crew.minds.has(b.id):
				var mind: FP.P = pay_crew.minds[b.id]
				mind.walk = null
				mind.route = null
				mind.repath_at = 0.0
		var now_off := _him(s, p.body)
		if p.status == &"ok" and now_off >= 0.0 and since <= ESCAPE_FOR:
			e["nearest"] = minf(float(e["nearest"]), now_off)
			e["end"] = now_off
		if s.garden != null and since <= 3.0 and s.garden.keeper.target != null and s.garden.keeper.target.by == b.id:
			e["heard"] = true
		if since > ESCAPE_SEEN and ended == "":
			ended = "the escape is over"

	## The inputs of those who earn, as FP.inputs makes them for a whole crew.
	func _earners(s: Run.RunState) -> Array[Run.PlayerInput]:
		var out: Array[Run.PlayerInput] = []
		CB._solids = Run.solids_in(s)
		CB._open = Run.doors_open(s)
		pay_crew.look = pay_crew.look_next
		pay_crew.look_next = false
		var enough := FP._enough(s)
		for k in s.players.size():
			var p := s.players[k]
			if p.status != &"ok" or at_beds.has(p.id) or aiding.has(p.id):
				continue
			var m := FP._mind(pay_crew, s, p, k)
			var inp := Run.PlayerInput.make(p.id, m.body, Bot0.BOT_EYE, m.yaw, m.pitch, Bot0.BOT_HFOV_DEG, Bot0.BOT_VFOV_DEG)
			inp.raised = false
			var gait := FP._decide(pay_crew, s, p, m, inp, DT)
			if enough:
				inp.raised = false
			inp.body = m.body
			inp.yaw = m.yaw
			inp.pitch = m.pitch
			inp.gait = gait
			out.append(inp)
		return out

	func station_input(id: String) -> Run.PlayerInput:
		if _mind == null:
			_mind = Bot0.station_mind(&"careless" if fresh else &"sensible")
		# The careful crew's patience: after three minutes in the dark with the fuse known they go straight for it (alone the
		# sensible one circles with the fuse in hand for as long as the four search between them and the cabinet).
		var st: Variant = state().station
		if st == null or st.power != Bot0.SR.Power.EMERGENCY or not _mind.fuse_known:
			_dark_from = now
			if st == null and not fresh:
				_mind.k = Bot0.STATION_SKILLS[&"sensible"]
		elif not fresh and now - _dark_from > 180.0:
			_mind.k = Bot0.STATION_SKILLS[&"careless"]
		return super(id)

	## Home as soon as the day may be banked and two floors are done.
	func wants_bank(s: Run.RunState) -> bool:
		return not Run.day_locked(s) and int(_day_floors.get(s.day_index, {}).size()) >= 2

	# --- one tick -----------------------------------------------------------------------------------------------------

	func step() -> bool:
		now += DT
		ticks += 1
		var s := state()
		var t0 := Time.get_ticks_usec()
		tick_from = t0
		at_part = 1
		_screens(s)
		at_part = 2
		CB._solids = Run.solids_in(s) if ward() == null and not s.phase in [&"riding"] else null
		CB._open = Run.doors_open(s)
		var paying := s.phase in [&"unloading", &"away"] and not Run.at_home(s) and s.station == null and not Run.quota_reached(s)
		_share_out(s)
		_go_and_help(s)
		if help != "":
			_was_earning.clear()
			for b: Player in bots:
				if not at_beds.has(b.id) and not aiding.has(b.id):
					_was_earning[b.id] = true
		_escape(s)
		if paying and ward() != null:
			_pay_ward(s)
		elif paying:
			_pay(s)
		for b: Player in bots:
			var p := row(b.id)
			if p == null or (paying and p.status == &"ok" and not at_beds.has(b.id) and not aiding.has(b.id) and b.id != escaping):
				continue
			at_bot = b.k
			at_part = 3
			var inp := b.think()
			at_part = 4
			_send_bot(s, b, p, inp)
		var t1 := Time.get_ticks_usec()
		tick_from = t1
		at_part = 5
		if tune_from > 0.0 and now >= tune_from and not tune.is_empty() and quick.tune_rev == int(_tuned[1]):
			quick.set_tuning((_tuned[0] as Dictionary).merged(tune, true), int(_tuned[1]) + 1)
		quick._step(now)
		at_part = 6
		quick._prebuild_roam()
		at_part = 7
		quick._advance_roam_build()
		at_part = 8
		quick._lay_ahead()
		at_part = 9
		quick._lay_out_floor()
		at_part = 10
		var t2 := Time.get_ticks_usec()
		if tap != null:
			for r in tap.take():
				fault("log", r, r.left(90))
		if show_every > 0.0 and now >= watch_from and fmod(now, show_every) < DT and not Run.at_home(state()):
			_trace(state())
		_watch()
		cost[0] += t1 - t0
		cost[2] += t2 - t1
		cost[3] += Time.get_ticks_usec() - t2
		var worst: Array = host_worst.get(String(place()), [0.0, 0, 0])
		if t2 - t1 > float(worst[0]) * 1000.0:
			worst[0] = snappedf((t2 - t1) / 1000.0, 0.1)
			worst[1] = ticks
		if t2 - t1 > 50000:
			worst[2] += 1
		host_worst[String(place())] = worst
		if keep_times:
			Whole.Game._tally(tick_us, String(place()), t2 - t0)
		at_part = 0
		if ended == "" and Time.get_ticks_msec() - _real_from > real_minutes * 60000.0:
			ended = "stuck"
			note("stuck: more than %d minutes on the clock, %.0f s played" % [int(real_minutes), now])
		return ended == ""

	## Where it is, for a line of the watchdog.
	func where() -> String:
		var s := state()
		var who := ", ".join(s.players.map(func(p: Variant) -> String: return "%s %s (%.2f %.2f %.2f level %d)" % [p.id, p.status, p.body.x, p.body.y, p.body.z, p.body.level]))
		return "floor %d %s, phase %s, tick %d, second %.2f, in: %s%s; %s; the pay %s, the job %s" % [s.depth, place(), s.phase, ticks, now, PARTS[at_part], " (c%d)" % (at_bot + 1) if at_part in [3, 4] else "",
			who, "done" if Run.quota_reached(s) else "open", "open" if Run.job_missing(s) else "done"]

	## What the bots of whole_runs.gd read of their screens: only what they read.
	func _screens(s: Run.RunState) -> void:
		var seek: Variant = Host.seek_block(s)
		var row_list: Array = []
		for p in s.players:
			row_list.append({"id": p.id, "status": String(p.status), "body": p.body})
		reel_at = -1.0
		if s.reel_day > 0 and not s.reel_skipped:
			reel_at = float(Host.Protocol.q3(s.reel_started))
		for b in bots:
			var hp: Host.HostPlayer = host()._players[b.id]
			if b.link.plan != s.plan:
				b.link.plan = s.plan
				b.link.hides = Hides.hides_for(s.plan, s.plan.seed)
			b.link.car = s.car
			b.link.body = hp.body
			b.link.tank = hp.stamina
			b.link.client().latest = {"depth": s.depth, "phase": String(s.phase), "players": row_list, "seek": seek}
			b.link.client().id = b.id
			var w := ward()
			if w == null:
				b.ward = null
			elif b.ward == null or b.ward.model != w:
				# The screen's walk, on the host's own model.
				b.ward = Whole.WardWalk.new(1, [])
				b.ward.model = w

	func _message(b: Whole.Bot, at: Move.Body, gait: StringName) -> Dictionary:
		var hp: Host.HostPlayer = host()._players[b.id]
		var s := state()
		return {"type": "input", "seq": hp.last_seq + 1, "ct": now, "body": at, "eye": 1.0 if gait == &"creep" else 1.65, "yaw": b.yaw, "pitch": b.pitch, "hFovDeg": 90.0, "vFovDeg": 70.0,
			"raised": false, "holdDoors": false, "seeing": false, "gait": String(gait), "calls": hp.calls, "pickUps": 0, "ackEvent": host().event_log.size(),
			"ackHt": s.t + DT, "renderTime": s.t + DT, "placeAck": int(hp.place["seq"]) if hp.place != null else 0, "seen": []}

	func _trace(s: Run.RunState) -> void:
		for p in s.players:
			var o := Run.nearest_orderly(s, p.body)
			var b: Player = bot_of(p.id)
			note("  %s %s %.1f,%.1f/%d yaw %.2f | %s %s at %.1f,%.1f/%d gap %.1f to him %.2f | pay %.0f/%d job %s %s" % [p.id, p.status, p.body.x, p.body.z, p.body.level, b.yaw, s.entity_id, o.mode if o != null else &"-",
				o.body.x if o != null else 0.0, o.body.z if o != null else 0.0, o.body.level if o != null else 0, Vector2(o.body.x - p.body.x, o.body.z - p.body.z).length() if o != null else 0.0,
				atan2(-(o.body.x - p.body.x), -(o.body.z - p.body.z)) if o != null else 0.0, s.floor_earned, s.floor_needed, Assignment.of_floor(s.dangers).get("part", "-"), b.worker.goal_key if b.worker != null else "-"])
			if s.station != null:
				note("  %s station: power %s holder %s fuse %.1f,%.1f known %s bodies %s" % [p.id, s.station.power, s.station.holder, s.station.fuse.x, s.station.fuse.z,
					_mind.fuse_known if _mind != null else "-", s.station.bodies.map(func(x: Variant) -> String: return "%s %.0f,%.0f" % [x.phase, x.body.x, x.body.z])])
			if b.worker is Trunk:
				note("  %s ring: %s tags %s reads %s" % [p.id, (b.worker as Trunk)._doing, (b.worker as Trunk).tags.keys(), b.worker.reads])
			if ward() != null and Run.job_missing(s):
				note("  %s ward: %s%s house %d, exchanges %s" % [p.id, "HID " if ward().hidden.has(p.id) else "", ward().encounter, ward().resident_house, (Assignment.of_floor(s.dangers).get("exchanges", []) as Array).map(func(e: Dictionary) -> String: return "%s in %d at %.1f,%.1f" % [e["state"], int(e["n"][1]), e["x"], e["z"]])])

	func bot_of(id: String) -> Player:
		for b in bots:
			if b.id == id:
				return b
		return null

	## Its step walked by the floor's own walk.
	func _walked(s: Run.RunState, b: Player, p: Run.RunPlayer, hp: Host.HostPlayer) -> Move.Body:
		var at := hp.body
		var want := b.want
		if p.status == &"ok" or p.status == &"down":
			if want.length() > 1e-5 and not b.held() and not _abed(s, b.id):
				var g := Stamina.gait_for(hp.stamina, b.gait == &"sprint", b.gait == &"creep" or p.status == &"down", true, Instr.max_walk_speed(b.raised, INF))
				var most := (PlayLink.CRAWL_PACE if p.status == &"down" else Stamina.speed_for(g)) * DT
				if b.raised:
					most = minf(most, Instr.max_walk_speed(true, Stamina.WALK_SPEED) * DT)
				want = want.limit_length(most)
				if b.ward != null and ward() != null:
					at = b.ward.walk(at, want.x, want.y, b.gait == &"creep")
				else:
					at = CB._move(s, at, want.x, want.y)
		return at

	## The keys a bot of whole_runs.gd pressed.
	func _send_bot(s: Run.RunState, b: Player, p: Run.RunPlayer, inp: Dictionary) -> void:
		var hp: Host.HostPlayer = host()._players[b.id]
		if hp.body == null:
			return
		if kit != null:
			kit.steer(s, b, p, inp)
		var m := _message(b, _walked(s, b, p, hp), b.gait)
		m["raised"] = b.raised
		m["holdDoors"] = inp.get("hold") == true
		m["use"] = inp.get("use") == true
		m["peek"] = inp.get("peek") == true
		if inp.has("skipReelAt"):
			m["skipReelAt"] = inp["skipReelAt"]
		if inp.has("deal"):
			m["deal"] = inp["deal"]
		quick._on_input(hp, m, now)
		hp.call_pending = inp.get("call") == true and p.status == &"ok"
		hp.hide_pending = inp.get("hide") == true
		hp.hide_fast = inp.get("hideFast") == true
		if whistle.get(b.id, false):
			hp.emote_pending = true
			whistle[b.id] = false
		if inp.has("invOp"):
			hp.inv_pending = [StringName(str(inp["invOp"])), inp.get("invArg")]
		if kit != null:
			kit.press(b, hp)
		b.runs = p.status == &"ok" and b.gait == &"sprint" and b.want.length() > 1e-5
		_breath(s, b, hp)

	func _abed(s: Run.RunState, id: String) -> bool:
		return s.bed != null and s.bed.in_bed.has(id)

	# --- earning the pay ----------------------------------------------------------------------------------------------

	func _pay(s: Run.RunState) -> void:
		if pay_crew == null:
			pay_crew = FP.Crew.new()
			pay_crew.way = str(WAY.get(String(s.plan.place), "careful"))
			pay_crew.place = String(s.plan.place)
			pay_crew.n = n
			pay_crew.rng.seed = hash("%s/%d/%d" % [seed, n, s.depth])
		var was := {}
		for p in s.players:
			was[p.id] = p.body
			if breath and pay_crew.minds.has(p.id):
				(pay_crew.minds[p.id] as FP.P).stamina = host()._players[p.id].stamina
		for i in _earners(s) if share or help != "" else FP.inputs(pay_crew, s, DT):
			var b: Player = bot_of(i.id)
			var p := row(i.id)
			if p.status != &"ok" or i.id == escaping:
				continue
			var shout := false
			b.runs = false
			if breath:
				(pay_crew.minds[b.id] as FP.P).stamina = host()._players[b.id].stamina
			if fresh:
				shout = _lapses(s, b, i, was[i.id])
			if b.k == 0 and s.phase == &"away" and s.t - float(row_now.get("opened", s.t)) >= 20.0 and s.t - float(row_now.get("opened", s.t)) < 20.0 + nudge:
				i.body = was[i.id]
				(pay_crew.minds[b.id] as FP.P).body = i.body
				i.gait = &"walk"
			var ask := _reads(s, b, i, was[i.id]) if eyes else -1
			if s.plan.place == &"arboretum" and s.garden != null:
				# floor_pay.gd creeps off from him in a straight line; against the lift's wall it stands for ever. Then the way round.
				var at := Vector2(p.body.x, p.body.z)
				var him: Hearing.Keeper = s.garden.keeper
				b._way_still = b._way_still + DT if at.distance_to(b._was_at) < 0.005 and him.mode == &"listening" and Vector2(him.body.x - at.x, him.body.z - at.y).length() < 13.0 else 0.0
				b._was_at = at
				if b._way_still > 4.0:
					b._round_until = s.t + 40.0
				if Vector2(him.body.x - at.x, him.body.z - at.y).length() > 14.0:
					b._round_until = -INF
				if s.t < b._round_until and him.mode == &"listening":
					b.body = p.body
					b.gait = &"creep"
					b.want = Vector2.ZERO
					if s.t >= b._panic_until:
						b._panic_until = s.t + 4.0
						b._panic_goal = b._beyond(s.plan, him.body)
					if b._panic_goal != null and b.go(s, b._panic_goal):
						i.body = _walked(s, b, p, host()._players[p.id])
						i.gait = &"creep"
						i.raised = false
			if kit != null:
				kit.steer_pay(s, b, p, i, pay_crew.minds[b.id], was[i.id])
			_hand_in(b, i, shout)
			var hp: Host.HostPlayer = host()._players[p.id]
			if ask >= 0:
				hp.inv_pending = [&"lock", ask]
			if kit != null:
				kit.press(b, hp)
			_breath(s, b, hp, true)

	## A band read while the floor's pay is open: not in a lapse (looking about at the start of a floor is none), and not by whoever
	## is to pick a friend up. The thing F asks for, or -1.
	func _reads(s: Run.RunState, b: Player, i: Run.PlayerInput, from: Move.Body) -> int:
		var l: Dictionary = lapse.get(b.id, {})
		if s.phase != &"away" or b.held() or i.use == true or s.t < float(l.get("until", 0.0)) and not l.get("first", false) or FP._hurt_of(s, row(b.id)) != null:
			return -1
		var mind: FP.P = pay_crew.minds[b.id]
		var was_at := b.passing != null and b.passing.bed >= 0
		if not passes(s, b, from, b.yaw):
			if was_at:
				mind.walk = null
				mind.route = null
				mind.repath_at = 0.0
			return -1
		mind.body = b.passing.body
		mind.yaw = b.passing.yaw
		i.body = mind.body
		i.yaw = mind.yaw
		i.pitch = -0.3
		i.gait = &"walk"
		i.raised = false
		i.hide_use = false
		i.emote_sound = false
		i.use = b.passing.use
		return b.passing.press

	func _hand_in(b: Player, i: Run.PlayerInput, shout: bool) -> void:
		var hp: Host.HostPlayer = host()._players[b.id]
		b.body = i.body
		b.yaw = i.yaw
		b.pitch = i.pitch
		var m := _message(b, i.body, i.gait)
		m["raised"] = i.raised == true
		m["holdDoors"] = i.hold_doors == true
		m["use"] = i.use == true
		m["peek"] = i.peek == true
		m["search"] = i.search == true
		quick._on_input(hp, m, now)
		hp.call_pending = i.call == true
		hp.hide_pending = i.hide_use == true
		hp.hide_fast = i.hide_fast == true
		hp.emote_pending = i.emote_sound == true
		hp.voice_level = 13 if shout else 0

	## Somebody new's lapses on this floor; the first is the look about as they come.
	func first_look(s: Run.RunState, id: String) -> Dictionary:
		var l: Dictionary = lapse.get(id, {})
		if l.get("floor", "") != _floor_key:
			l = {"floor": _floor_key, "kind": 0, "until": s.t + cuts.randf_range(20.0, 60.0), "next": 0.0, "first": true}
			l["next"] = float(l["until"]) + cuts.randf_range(35.0, 55.0)
			lapse[id] = l
		return l

	## Somebody new: looks about at the start of a floor, and now and then does something else than what earns. True while shouting.
	func _lapses(s: Run.RunState, b: Player, i: Run.PlayerInput, from: Move.Body) -> bool:
		if s.phase != &"away" or b.held() or i.use == true:
			return false
		var l := first_look(s, b.id)
		if share and b.was_at_beds:
			b.was_at_beds = false
			if help != "stock":
				l["next"] = s.t + cuts.randf_range(35.0, 55.0)   # Back from the beds: not every lapse missed meanwhile at once.
			b.scout = null
		if s.t >= float(l["next"]):
			l["first"] = false
			l["kind"] = cuts.randi_range(0, 2)
			l["until"] = s.t + cuts.randf_range(6.0, 10.0)
			l["next"] = float(l["until"]) + cuts.randf_range(35.0, 55.0)
			l["shout"] = s.t + 1.0 if cuts.randf() < 1.0 / 3.0 else -1.0
			b.scout = null
			l["to"] = null
		if s.t >= float(l["until"]):
			return false
		var mind: FP.P = pay_crew.minds[b.id]
		mind.body = from
		i.raised = false
		i.hide_use = false
		i.emote_sound = false
		i.gait = &"walk"
		match int(l["kind"]):
			0:
				if b.scout == null:
					b.scout = Bot0.create_bot(s.plan, b.id, "%s/%s/%s/%.0f" % [seed, _floor_key, b.id, s.t], -1.0, false, Move.cell_of(s.plan, from))
				b.scout.body = from
				Bot0.step_bot(s.plan, b.scout, DT, null, Stamina.WALK_SPEED, CB._solids)
				mind.body = b.scout.body
				mind.yaw = b.scout.yaw
			1:
				if l["to"] == null:
					var far := Floor.distances_from(s.plan, Move.cell_of(s.plan, from))
					var able: Array[int] = []
					for c in far.size():
						if far[c] >= 6 and far[c] <= 20:
							able.append(c)
					l["to"] = Floor.pos_from_index(s.plan, able[cuts.randi_range(0, able.size() - 1)]) if not able.is_empty() else Move.cell_of(s.plan, from)
					mind.walk = null
					mind.repath_at = 0.0
				var g := FP._fast(mind)
				b.runs = CB._walk_to(s, mind, l["to"], DT, Stamina.speed_for(g))
				mind.stamina = Stamina.step_stamina(mind.stamina, g, Stamina.speed_for(g), DT)
				i.gait = g
			2:
				mind.yaw += 1.5 * DT
				i.raised = true
		i.body = mind.body
		i.yaw = mind.yaw
		return s.t < float(l.get("shout", -1.0))

	## The Ward: tests/floor_pay.gd play_ward's crew on this host's Ward.
	func _pay_ward(s: Run.RunState) -> void:
		var w := ward()
		var gr := ward_graph()
		if ward_seen != w:
			ward_seen = w
			ward_bots.clear()
			ward_plan = {"spots": {}, "house": -1, "stage": &"", "lurer": "", "hunts": 0, "since": 0.0, "apart": false}
			ward_rng.seed = hash("%s/%d/%d" % [seed, n, s.depth])
		var list: Array[WB.Bot] = []
		for p in s.players:
			if not ward_bots.has(p.id):
				var nb := WB.Bot.new()
				nb.id = p.id
				nb.skill = &"careless" if fresh else &"sensible"
				nb.pos = Vector3(p.body.x, p.body.y, p.body.z)
				ward_bots[p.id] = nb
			list.append(ward_bots[p.id])
		var t := s.t + DT
		if w.webbed.is_empty():
			hung_at.clear()
		elif not hung_at.has(w):
			hung_at[w] = t
		var limb := w.posed_limb(t)
		var hand: Variant = limb[limb.size() - 1] if w.encounter == &"searching" and limb.size() > 1 else null
		var res := {"earned": s.floor_earned, "needed": s.floor_needed, "seed": 1}
		for b in list:
			var p := row(b.id)
			var mine: Player = bot_of(b.id)
			b.use = false
			var was := b.caught
			b.caught = p.status != &"ok" or w.webbed.has(b.id)
			if b.caught:
				b.raised = false
				b.path.clear()
				if p.status == &"ok":
					var still := Run.PlayerInput.make(b.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0)
					still.use = fmod(now, 0.5) < 0.25
					_hand_in(mine, still, false)
				continue
			if was or Vector3(p.body.x, p.body.y, p.body.z).distance_to(b.pos) > 0.5:
				b.pos = Vector3(p.body.x, p.body.y, p.body.z)
				b.path.clear()
				b.fled = false
			var from := b.pos
			var cutting := false
			var inp := Run.PlayerInput.make(b.id, p.body, 1.65, 0.0, 0.0, 90.0, 70.0)
			# From the homes' hiding places, as the pay asks (floor_pay.gd "hide"); the new ones play in the open for the first 150 s.
			var hides: bool = not fresh or s.t - float(row_now.get("opened", s.t)) > 150.0
			if s.phase == &"unloading" and w.in_lift(b.pos):
				if b.path.is_empty():
					WB._go(b, gr, w, gr.rooms[0][&"entry"])
				b.gait = &"walk"
			else:
				cutting = FP._cut(b, list, w, gr, t)
				if cutting and not b.use and (not fresh or t - float(hung_at.get(ward_seen, t)) > 60.0):
					# floor_pay.gd walks there, and he hears it and is back, over and over: at a creep (the new ones after a minute of that).
					b.gait = &"creep"
					if b.path.is_empty():
						b.pos = from.move_toward(from + (b.pos - from) * 10.0, Stamina.CREEP_SPEED * DT)
				if not cutting and hides:
					FP._ward_hide(b, list, w, gr, limb, t, ward_plan, inp)
				elif not cutting:
					WB._think(b, list, w, gr, ward_rng, t, DT, limb, hand, 600.0, false, false, ward_plan, res, n)
			if not hides and not w.webbed.is_empty() and w.encounter == &"lingering":
				b.path.clear()   # Not a step towards the friend in the web before he is gone: he hears it and is back at once.
				b.pos = from
			else:
				WB._move(b, w, gr, DT)
			inp.body = Move.Body.make(b.pos.x, b.pos.z, 0, b.pos.y)
			inp.raised = b.raised and not cutting and not FP._enough(s)
			inp.use = b.use
			inp.gait = b.gait if from.distance_to(b.pos) > 1e-6 else &"creep"
			_hand_in(mine, inp, false)

	# --- what happened ------------------------------------------------------------------------------------------------

	func _new_row(s: Run.RunState) -> void:
		row_now = {"day": s.day_index, "depth": s.depth, "place": String(place()), "opened": -1.0, "pay": -1.0, "job": "", "job_done": -1.0, "called": -1.0, "left": -1.0,
			"needed": 0, "earned": 0.0, "caught": 0, "healed": 0, "out": 0, "behind": 0, "job_caught": 0, "refused": 0, "at_lift": 0.0, "nerve": [], "quiet": 0.0, "quiet_at": 0.0, "quiet_in": "", "secs": 0.0, "parts": [],
			"more": {"refused_at": -1.0, "read_then": 0, "passes": {}, "viewed": {}, "caught": [], "downs": [], "wiped_at": -1.0, "winded": [], "gasps": [], "chances": [], "desk": {"held": 0.0, "tries": 0, "warm": 0, "caught": 0, "at": []}}}
		rows.append(row_now)
		_quiet_from = s.t
		_mark = ""
		_earned = 0.0
		pay_crew = null

	func _watch() -> void:
		var s := state()
		var key := "%d/%d" % [s.day_index, s.depth]
		if key != _floor_key:
			_floor_key = key
			_floor_at = now
			if not Run.at_home(s):
				_new_row(s)
				if not _day_floors.has(s.day_index):
					_day_floors[s.day_index] = {}
				_day_floors[s.day_index][s.depth] = true
			else:
				row_now = {}
		if s.phase != _phase:
			note("phase %s -> %s" % [_phase, s.phase])
			_phase = s.phase
			_phase_at = now
			_quiet_from = s.t
		_events(s)
		_downs(s)
		if s.garden != null:
			_keeper_was = [String(s.garden.keeper.mode), s.garden.keeper.target.by if s.garden.keeper.target != null else ""]
		if ended != "":
			return
		if s.phase == &"ended":
			ended = "the run ended"
		if row_now.is_empty() or Run.at_home(s):
			_after(s)
			return
		var r := row_now
		if s.phase == &"arriving":
			return
		if float(r["opened"]) < 0.0:
			r["opened"] = s.t
			r["place"] = String(place())
			_floor_at = now
			_quiet_from = s.t
		if s.phase == &"riding":
			if float(r["left"]) < 0.0:
				r["left"] = s.t
				r["secs"] = s.t - float(r["opened"])
				if s.going_up:
					r["up"] = true
			if floors_most == 1:
				_after(s)   # (One floor alone ends as its lift leaves, up or down; longer evenings are counted at home, as they always were.)
			return
		on_floors += DT
		r["secs"] = s.t - float(r["opened"])
		r["needed"] = s.floor_needed
		r["earned"] = s.floor_earned
		r["nerve"] = s.players.filter(func(p: Run.RunPlayer) -> bool: return p.status == &"ok").map(func(p: Run.RunPlayer) -> int: return roundi(Run.nerve_of(s, p.id)))
		if float(r["pay"]) < 0.0 and Run.quota_reached(s):
			r["pay"] = s.t
		var job := Assignment.of_floor(s.dangers) if s.assignments else {}
		if not job.is_empty():
			r["job"] = String(job["job"])
			if (r["parts"] as Array).is_empty() or int(r["parts"][-1][0]) != int(job["part"]):
				(r["parts"] as Array).append([int(job["part"]), snappedf(s.t - float(r["opened"]), 0.1)])
			if bool(job["done"]) and float(r["job_done"]) < 0.0:
				r["job_done"] = s.t
			if job["job"] == &"signatures":
				_desk(s, r, job["two"], job)
		for g: Dictionary in r["more"]["gasps"]:
			if s.t - float(r["opened"]) - float(g["t"]) <= 10.0:
				var by := row(str(g["id"]))
				g["after"] = _him(s, by.body) if by != null else -1.0
				g["nearest"] = minf(float(g["nearest"]), float(g["after"])) if float(g["after"]) >= 0.0 else g["nearest"]
		if s.phase in [&"coming", &"boarding"] and float(r["called"]) < 0.0:
			r["called"] = s.t
		if float(r["pay"]) >= 0.0 and Run.job_missing(s) and ward() == null:
			for p in s.players:
				if p.status == &"ok" and p.body.level == s.car.level and Vector2(p.body.x - s.car.door_x, p.body.z - s.car.door_z).length() < 4.0:
					r["at_lift"] += DT
					break
		_quiet(s, r)
		if kit != null:
			kit.watch(s, r)
		if float(r["secs"]) > STUCK_FLOOR:
			ended = "stuck on floor %d" % s.depth
		_after(s)

	## The longest time in which nothing went on: no pay, nothing of the job, nobody of the floor within hearing of anybody on their
	## feet, nobody caught or picked up, the lift not moving.
	func _quiet(s: Run.RunState, r: Dictionary) -> void:
		var mark := "%d" % floori(s.floor_earned)
		if s.dangers != null and s.assignments:
			for rec: Dictionary in s.dangers.records:
				if StringName(rec["kind"]) in Assignment.JOBS:
					mark += "|" + str(rec["state"])
		var on := mark != _mark or _tick_event
		_mark = mark
		_tick_event = false
		if not on and ward() != null:
			on = ward().encounter != &"idle"
		elif not on and s.station == null:
			var hear := 16.0 if s.plan.place == Places.ARBORETUM else 20.0
			for p in s.players:
				if p.status == &"ok" and not on:
					var o := Run.nearest_orderly(s, p.body)
					on = o != null and o.body != null and o.body.level == p.body.level and Vector2(o.body.x - p.body.x, o.body.z - p.body.z).length() < hear
		if on:
			_quiet_from = s.t
		elif s.t - _quiet_from > float(r["quiet"]):
			r["quiet"] = s.t - _quiet_from
			r["quiet_at"] = _quiet_from - float(r["opened"])
			r["quiet_in"] = "pay" if float(r["pay"]) < 0.0 else ("job" if Run.job_missing(s) else "lift")

	## How far the resident is, in metres; -1 on another storey.
	func _him(s: Run.RunState, at: Move.Body) -> float:
		var o := Run.nearest_orderly(s, at)
		return snappedf(Vector2(o.body.x - at.x, o.body.z - at.z).length(), 0.1) if o != null and o.body.level == at.level else -1.0

	## Desk TWO: the seconds somebody holds it, how often it was begun, how often it got warm.
	var _two_was := ""
	func _desk(s: Run.RunState, r: Dictionary, two: Dictionary, job: Dictionary) -> void:
		var d: Dictionary = r["more"]["desk"]
		if (d["at"] as Array).is_empty():
			for rec: Dictionary in [job["one"], two, job["blot"]]:
				(d["at"] as Array).append_array([snappedf(rec["x"], 0.01), snappedf(rec["z"], 0.01), int(rec["level"])])
		var state := str(two["state"])
		if s.phase == &"away" and not bool(job["done"]):
			if state != "cold":
				d["held"] += DT
			if state == "warming" and _two_was != "warming":
				d["tries"] += 1
			if state == "warm" and _two_was != "warm":
				d["warm"] += 1
		_two_was = state

	## Where and when somebody was caught, for "more".
	func _caught(s: Run.RunState, e: Dictionary) -> void:
		var m: Dictionary = row_now["more"]
		var id := str(e.get("playerId", e.get("id", "")))
		var p := row(id)
		var b := bot_of(id)
		var stage := _stage()
		m["caught"].append([snappedf(s.t - float(row_now["opened"]), 0.1), id, str(e.get("type")), stage, "at a band" if b != null and b.passing != null and b.passing.bed >= 0 else ""])
		var job := Assignment.of_floor(s.dangers) if s.assignments else {}
		if p != null and job.has("two") and p.body.level == int(job["two"]["level"]) and Vector2(p.body.x - job["two"]["x"], p.body.z - job["two"]["z"]).length() < 2.5:
			m["desk"]["caught"] += 1

	## A down as it begins: when, who, where (storey last), how far he is, what did it, the stage, and the others: [who, status, how far
	## (-1: another storey), what they are at].
	func _down_begins(s: Run.RunState, e: Dictionary) -> void:
		var id := str(e.get("playerId", e.get("id", "")))
		var p := row(id)
		if p == null:
			return
		var others: Array = []
		for q in s.players:
			if q.id != id:
				others.append([q.id, String(q.status), snappedf(Vector2(q.body.x - p.body.x, q.body.z - p.body.z).length(), 0.1) if q.body.level == p.body.level else -1.0,
					"beds" if at_beds.has(q.id) else ("helping" if aiding.has(q.id) else ("earning" if not Run.quota_reached(s) else "job or lift"))])
		row_now["more"]["downs"].append({"t": snappedf(s.t - float(row_now["opened"]), 0.1), "id": id, "at": [snappedf(p.body.x, 0.1), snappedf(p.body.z, 0.1), p.body.level], "him": _him(s, p.body), "by": str(e.get("by", e.get("cause", ""))),
			"stage": _stage(), "others": others, "reached": -1.0, "reached_by": "", "up": -1.0, "up_by": "", "end": "", "ended": -1.0, "most": 0, "kept": {}})

	func _down_ends(s: Run.RunState, id: String, how: String, by := "") -> void:
		for d: Dictionary in row_now["more"]["downs"]:
			if d["id"] == id and d["end"] == "":
				d["end"] = how
				d["ended"] = snappedf(s.t - float(row_now["opened"]), 0.1)
				if how == "up":
					d["up"] = d["ended"]
					d["up_by"] = by

	## While somebody lies there: when the first friend is within reach, the most who were on their way or there at once, and as long as nobody
	## is there, what keeps them: nobody on their feet, him, the storey, too far, a lapse; or "way": somebody is coming.
	func _downs(s: Run.RunState) -> void:
		if row_now.is_empty():
			return
		for d: Dictionary in row_now["more"]["downs"]:
			var p := row(str(d["id"]))
			if d["end"] != "" or p == null or p.status != &"down":
				continue
			var way_after := help == "all" or Run.quota_reached(s)
			var up := s.players.filter(func(q: Run.RunPlayer) -> bool: return q.status == &"ok")
			var why := ""
			var coming := 0
			for q: Run.RunPlayer in up:
				var off := Vector2(q.body.x - p.body.x, q.body.z - p.body.z).length()
				if q.body.level == p.body.level and off <= Run.HEAL_REACH:
					why = "there"
					if float(d["reached"]) < 0.0:
						d["reached"] = snappedf(s.t - float(row_now["opened"]), 0.1)
						d["reached_by"] = q.id
				var goes: Variant = _friend_down(s, q)[0] if way_after else (_friend_down(s, q)[0] if at_beds.has(q.id) and FP._hurt_of(s, q) != null else FP._hurt_of(s, q))
				if goes != null and (goes as Run.RunPlayer).id == p.id and not (_lapses_hold(s, q.id)):
					coming += 1
			d["most"] = maxi(int(d["most"]), coming)
			if why == "there":
				continue
			if up.is_empty():
				why = "nobody"
			elif _he_is_by(s, p, 4.0 if way_after else 6.0):
				why = "him"
			elif coming > 0:
				why = "way"
			elif not way_after and not up.any(func(q: Run.RunPlayer) -> bool: return q.body.level == p.body.level):
				why = "storey"
			elif up.any(func(q: Run.RunPlayer) -> bool: return _lapses_hold(s, q.id)):
				why = "lapse"
			else:
				why = "other"
			d["kept"][why] = snappedf(float(d["kept"].get(why, 0.0)) + DT, 0.01)

	func _lapses_hold(s: Run.RunState, id: String) -> bool:
		return fresh and s.phase == &"away" and not Run.quota_reached(s) and not at_beds.has(id) and in_lapse(s, id)

	## The Groundskeeper before this tick: [mode, whose noise he was after]; and whether it is a gasp he goes for now.
	var _keeper_was: Array = []
	func _drawn(s: Run.RunState, id: String) -> bool:
		var to: Variant = s.garden.keeper.target if s.garden != null else null
		return to != null and to.by == id and to.kind == &"emote"

	func _events(s: Run.RunState) -> void:
		while _ev < host().event_log.size():
			var e: Dictionary = host().event_log[_ev].e
			_ev += 1
			var type := str(e.get("type", ""))
			if said.is_valid():
				said.call(self, e)
			if kit != null and not row_now.is_empty():
				kit.event(s, row_now, e)
			match type:
				"downed", "taken", "ward_hung", "dangerDown":
					note("%s %s %s" % [type, str(e.get("playerId", e.get("id", ""))), str(e.get("cause", e.get("why", "")))])
					_tick_event = true
					if not row_now.is_empty() and type != "dangerDown":
						row_now["caught"] += 1
						_caught(s, e)
						_down_begins(s, e)
						if float(row_now["pay"]) >= 0.0 and float(row_now["called"]) < 0.0:
							row_now["job_caught"] += 1
				"healed", "ward_cut", "tableFreed":
					_tick_event = true
					if not row_now.is_empty():
						row_now["healed"] += 1
						_down_ends(s, str(e.get("playerId", e.get("id", ""))), "up", str(e.get("by", "")))
				"out":
					note("out %s" % str(e.get("playerId", "")))
					if not row_now.is_empty():
						row_now["out"] += 1
						_down_ends(s, str(e.get("playerId", "")), "out")
				"leftBehind":
					note("left behind %s" % str(e.get("playerId", "")))
					if not row_now.is_empty():
						row_now["behind"] += 1
				"secondWind":
					var by := bot_of(str(e["playerId"]))
					if not row_now.is_empty() and by != null:
						var his := _him(s, by.body if by.body != null else row(by.id).body)
						row_now["more"]["gasps"].append({"t": snappedf(s.t - float(row_now["opened"]), 0.1), "id": by.id, "gap": his, "nearest": his if his >= 0.0 else 999.0, "after": his,
							"mode": String(Run.nearest_orderly(s, row(by.id).body).mode), "stage": _stage(), "was": _keeper_was, "drew": _drawn(s, by.id)})
					if by != null and pay_crew != null and pay_crew.minds.has(by.id):
						# (client/play_link.gd: the screen's own tank is full again too.)
						var mind: FP.P = pay_crew.minds[by.id]
						mind.stamina = Stamina.Stamina.make(1.0, false, mind.stamina.tank)
				"callRefused":
					if not row_now.is_empty():
						if int(row_now["refused"]) == 0:
							row_now["more"]["refused_at"] = snappedf(s.t - float(row_now["opened"]), 0.1)
							row_now["more"]["read_then"] = int((Assignment.of_floor(s.dangers) if s.assignments else {}).get("part", 0))
						row_now["refused"] += 1
				"wiped":
					wipes += 1
					if not row_now.is_empty():
						row_now["wiped"] = true
						row_now["more"]["wiped_at"] = snappedf(s.t - float(row_now["opened"]), 0.1)
				"dayEnded":
					var q: Variant = e.get("result")
					if q is Dictionary:
						day_rows.append({"day": q.get("day"), "made": str(q.get("kind")) == "made", "quota": q.get("quota"), "earned": q.get("earned"), "banked": q.get("banked"), "wiped": q.get("wiped"), "outcome": q.get("kind")})
						days_done += 1
						note("day ended %s" % [day_rows[-1]])
						if str(q.get("kind")) == "game_over":
							ended = "third miss"

	func _after(s: Run.RunState) -> void:
		if ended != "":
			return
		var done_floors := rows.filter(func(r: Dictionary) -> bool: return float(r["left"]) >= 0.0).size()
		if done_floors >= floors_most and (s.phase == &"riding" or Run.at_home(s)):
			ended = "%d floors" % floors_most
		elif on_floors > minutes * 60.0:
			ended = "%d minutes" % int(minutes)

	func play_all() -> void:
		while step():
			pass
		quick.close()
		for b in bots:
			b.g = null
		bots.clear()
