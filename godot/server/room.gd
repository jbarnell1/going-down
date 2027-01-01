# The one room the home server runs: a lobby (the Ready-up screen) until everyone in it is ready, then a
# run (the authoritative NetHost of net/host.gd, stepping the rules through net/host_rules.gd exactly as the
# game does), then back to the lobby a few seconds after the run banks or is wiped (or at once if everyone
# has gone).
#
# Ready-up (docs/floors/findables-and-day.md section 2, FD5). Each player readies once they have read the
# controls card. The host is the first person in the room (`host_id`); when the host leaves, the next in
# arrival order is the host. When everyone in the room is ready a COUNT-second count runs (`start_at`);
# anyone un-readying, or a new arrival, stops it, and the run starts for every ready player on the same
# update. The host alone may start without the stragglers ("start"), once the host is ready and
# WITHOUT_AFTER seconds have passed since the host readied; anyone else's "start", or the host's before
# then, is ignored. Players still reading stay in the lobby and join as late joiners: the host (net/host.gd
# admit_only) admits only those who are ready, at the next stop.
#
# On the wire (text WebSocket messages, after the hello that ws_server.gd checks):
#   server -> client  m|{"t":"you","id":"c3"}                                       once, after the hello
#                     m|{"t":"lobby","epoch":E,"running":true|false,"people":[[id,name,ready,tape,inRun,face],...],
#                        "host":id,"startAt":S|-1,"withoutAt":S|-1,"now":S,"depth":D|-1}
#                                                                                   on every change and every 2 s:
#                                                                                   ready (bool), tape (watching the
#                                                                                   orientation tape), inRun (in the run
#                                                                                   now), face ("" for none); the host's
#                                                                                   id; when the count ends, when the
#                                                                                   host may start without the others
#                                                                                   and the room's clock (seconds); the
#                                                                                   run's floor (-1 with no run)
#                     n<E>|<protocol text>                                           the run's messages (net/protocol.gd),
#                                                                                   including the other players' drawn faces ("F")
#   client -> server  m|{"t":"ready","on":true|false[,"tape":true]}   ready or not (tape: not ready, watching the tape)
#                     m|{"t":"face","face":"..."}   the drawn face shown on the Ready-up list (not valid: ignored)
#                     m|{"t":"start"}        the host's START WITHOUT (see above; ignored otherwise)
#                     m|{"t":"name","name":"..."}
#                     m|{"t":"ping"}         keeps a lobby connection alive (any message does)
#                     m|{"t":"tune",...}     live settings: the host's change (see the block at the end; the
#                                            server answers with "tune" to everyone or "tuneNo" to the sender)
#                     m|{"t":"startOn","depth":D}   HP1: the host's START ON (the lobby's floor picker; see the
#                                            block at the end: D is -1 for the normal start or one of
#                                            start_on_destinations(); refused with "startOnNo" to the sender)
#                     m|{"t":"endRun"}       HP1b: the host ends a host-playtest run for everyone (the block
#                                            at the end; refused with "endRunNo" to the sender)
#                     m|{"t":"moveTo","depth":D}   PT4-HOST: the host sends the crew to floor D now, during a run
#                                            (the block at the end; refused with "moveToNo" to the sender)
#                     n<E>|<protocol text>   input, join, leave, ping, emote or face change ("C") of run E
#                                            (the host passes emotes on to the others, rate limited; a
#                                            join may carry the player's drawn face, which the host passes
#                                            on once and nothing logs; a face change is passed on the same
#                                            way, at most one per player every Host.FACE_GAP seconds, and
#                                            a "C" whose face is not valid is ignored, not kicked; a client
#                                            may not send "F"); anything else, or a
#                                            message that does not decode exactly (net/protocol.gd
#                                            decode validates every field), closes the connection.
# A client's run messages are passed to the host as coming from that connection's own id, so it can
# only ever speak for its own player.
#
# The run has the day loop (`days`, on unless a test turns it off: sim/run.gd): BANK rides up to the
# prison and bed starts the next day, so the run does not end on a bank or a wipe; the room goes back to
# the lobby when everyone has gone. A run without days ends as before.
#
# The run has the floor quota (`quota`, on unless a test turns it off: sim/run.gd, North Star C9): the
# call button does nothing until the crew has recorded enough on the floor. A server started with the
# argument `quota=0` has none (test-only: tools/play_net.mjs passes it; HostRules.quota_off_by_arg). With the
# quota comes the day quota's lock (sim/run.gd day_lock, FD2): BANK is refused until the crew has earned the
# day's quota; `quota=0` turns it off too.
#
# The run has down first, then out (`downs`, on unless a test turns it off: sim/run.gd, North Star B6): a
# catch puts the player down for ten seconds, a crewmate holding F beside them for three puts them back up,
# and otherwise they are out until the car next rides down.
#
# The run has two-watcher Stillness (`watchers`, on unless a test turns it off: sim/run.gd two_watchers;
# T19a): from three up players on the floor it takes two of them looking to hold a Stillness resident. A
# server started with the argument `watchers=0` holds it with one look at any crew size (test-only:
# tools/net_local.mjs passes it so its three scripted players keep testing the one-watcher hold over real
# connections; the two-watcher hold over the network is proved by tests/prop_watchers.gd).
#
# The run has relocation (`relocation`, on unless a test turns it off: sim/run.gd, sim/relocate.gd; T19e): a
# resident may leave where nobody can see it and arrive where nobody can, near a player, heard as it arrives.
#
# The run has Lonely (`lonely`, on unless a test turns it off: sim/run.gd, sim/lonely.gd; T19c): the Annex's
# Temp goes only for a player who is alone, and breaks off the moment they are not.
# The run has the tuned Playroom (`playroom_tuned`, on unless a test turns it off: sim/run.gd, sim/seek.gd T15m):
# 30-45 s to hide, the anger bar, and the Minder grabs anyone within 1 m outside a count.
# The run has solid furniture (`furniture`, on unless a test turns it off: sim/run.gd, sim/furniture.gd; FD7):
# players slide along the Clinic's and the Annex's pieces instead of walking through them.
# The run has findables (`findables`, on unless a test turns it off: sim/run.gd, sim/findables.gd; FD9): the
# Clinic's and the Annex's drawers, gurneys, lockers, copiers and boxes can be searched for credits, notes, juice.
# The run has the four-slot inventory (`inventory`, on unless a test turns it off: sim/run.gd, sim/inventory.gd; S1).
# The run has the shop and the cabinet (`shop`, on unless a test turns it off: sim/run.gd, sim/shop.gd; S2).
extends RefCounted

const Upgrades = preload("res://sim/upgrades.gd")
const Profiles = preload("res://net/profiles.gd")
const Recreation = preload("res://sim/recreation.gd")
const Contract = preload("res://sim/contract.gd")

const Run = preload("res://sim/run.gd")
const Protocol = preload("res://net/protocol.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Places = preload("res://sim/places.gd")
const WsServer = preload("res://net/ws_server.gd")
const TuningDesk = preload("res://net/tuning_desk.gd")
const LocalRoom = preload("res://net/local_room.gd")

## Seconds after a bank or a wipe before the room goes back to the lobby.
const END_LINGER := 10.0
const LOBBY_EVERY := 2.0
## The run messages (net/protocol.gd types) a client may send; anything else closes the connection.
## A new kind of message in net/client.gd belongs here too (tests/prop_drop_net.gd sends every one of them).
const ACCEPTED: Array[String] = ["input", "join", "leave", "ping", "emote", "setFace", "struggle"]
## Ready-up (see the header): the count once everyone is ready, and how long after readying the host may
## start without the others (seconds).
const COUNT := 5.0
const WITHOUT_AFTER := 30.0
## Coming back with a save somebody in the room is playing with (_claim_save): that seat is given up once nothing has
## arrived from it for SEAT_SILENT seconds; it is somebody alive if anything arrives later than CLAIM_GRACE seconds
## after the newcomer's save (what was still on its way does not count).
const SEAT_SILENT := 2.0
const CLAIM_GRACE := 0.25

## What NetHost talks through: the room pushes what arrives, sends go out framed with the run's epoch.
class RoomTransport extends Transport.Transport:
	var _room: WeakRef
	var _inbox: Array[Dictionary] = []
	var _events: Array[Dictionary] = []

	func _init(room: Object) -> void:
		_room = weakref(room)
		self_id = "host"

	## `read`: what Protocol.decode made of `data`, so that the host does not read it a second time (net/host.gd update).
	func push(from: String, data: String, read: Dictionary) -> void:
		_inbox.append({"from": from, "data": data, "read": read})

	func push_peer(e: Dictionary) -> void:
		_events.append(e)

	func send(to: String, data: String) -> void:
		var r: Object = _room.get_ref()
		if r != null:
			r.call("send_run", to, data)

	func receive() -> Array[Dictionary]:
		var out := _inbox
		_inbox = []
		return out

	func peer_events() -> Array[Dictionary]:
		var out := _events
		_events = []
		return out

var epoch := 0
var host: Host = null
var rules: HostRules = null
var people := {}  # id -> name, in arrival order
## Ready-up (see the header). The host: the first in the room ("" when it is empty).
var host_id := ""
## id -> room time they readied (absent: not ready); ids watching the orientation tape; drawn faces.
var ready := {}
var watching := {}
var faces := {}
## When the count ends (room time), or -1 with no count running.
var start_at := -1.0
## How many times update() has run (tests tell one server update from the next by it).
var updates := 0
## Seed of the next run ("" draws one at random); tests set it.
var fixed_seed := ""
## The floor the next run starts on (1, the game's; server.gd's test argument depth=N sets it).
var first_depth := 1
## Explicit safe practice room. Ordinary rooms keep the existing campaign sequence.
var orientation_review := false
var orientation_campaign := false
var badge_search := false
var quick_fingers := false
var long_burn := false
var field_dressing := false
var steady_gaze := false
var throwing_arm := false
var nerve_passive := true
var ward_review := false
## The day loop in the next run (the game's; tests may turn it off).
var days := true
## The floor quota in the next run (the game's; tests may turn it off): the call button does nothing
## until the crew has recorded enough on the floor (sim/run.gd quota).
var quota := true
## Down first, then out in the next run (the game's; tests may turn it off: sim/run.gd downs).
var downs := true
## Two-watcher Stillness in the next run (the game's; tests may turn it off: sim/run.gd two_watchers):
## from three up players it takes two watchers to hold a Stillness resident.
var watchers := true
## Relocation in the next run (the game's; tests may turn it off: sim/run.gd relocation, sim/relocate.gd).
var relocation := true
## The owner's 17 Nov changes in the next run (the game's; tests may turn them off): the long dark, paced (a
## bigger tank, faster residents) and the car waits (sim/run.gd long_dark, paced, car_waits).
var long_dark := true
var paced := true
var car_waits := true
## Lonely in the next run (the game's; tests may turn it off: sim/run.gd lonely, sim/lonely.gd).
var lonely := true
## The Playroom tuned from the owner's first play in the next run (the game's; tests may turn it off: sim/run.gd
## playroom_tuned, sim/seek.gd T15m).
var playroom_tuned := true
## Solid furniture in the next run (the game's; tests may turn it off: sim/run.gd furniture, FD7).
var furniture := true
## Restored wall furniture in the next run (T20j).
var reactor_review := false
var reactor_archive_path := ""
## The late floors in the next run (FL1, net/host_rules.gd late_floors: the Hanging Ward at floor 6, the Reactor at 7;
## the game's; `late_floors=0` or tests turn it off). Never in a review or practice room.
var late_floors := true
## Cycles in the next run (FL2, net/host_rules.gd cycles: the Ward's lift rides down to the Reactor, the Reactor's
## return settles the day, and once it is done the days start at floor 8). Only with the late floors; the game's;
## `cycles=0` or tests turn it off.
var cycles := true
## DF1: the pressures of floor 8 and deeper (net/host_rules.gd pressures), with cycles; `pressures=0` or tests turn it off.
var pressures := true
## WN1: the Hanging Ward as a normal level (net/host_rules.gd ward_place), with the late floors; `ward_place=0` falls
## back to the scene swap.
var ward_place := true
## WG1: the Ward laid out from the floor seed (net/host_rules.gd ward_layout), with the late floors; `ward_layout=0` or
## tests turn it off (today's Ward for every seed).
var ward_layout := true
## The Reactor as a generated place in the next run (RN1, net/host_rules.gd reactor_place: floor 7 is the station, drawn
## by the main game, with no scene swap). Only with the late floors; the game's; `reactor_place=0` falls back to the
## old overlay without a new build.
var reactor_place := true
## Where a normal room keeps each run's recovered Reactor tape (server/server.gd sets the game's user data folder;
## "" keeps it in memory, as tests do). One folder per run seed (late_archive_path).
var late_archive_root := ""
var furniture_layout := true
## Findables in the next run (the game's; tests may turn it off: sim/run.gd findables, sim/findables.gd, FD9).
var findables := true
## The four-slot inventory in the next run (the game's; tests may turn it off: sim/run.gd inventory, S1).
var inventory := true
## The shop and the cabinet in the next run (the game's; tests may turn it off: sim/run.gd shop, S2).
var shop := true
var deep_pockets := true
var second_wind := true
var soft_shoes := true
## The nightly tapes on the ride up (T24).
var nightly_reels := true
## Tick cost, for the log: total and worst microseconds, and ticks.
var tick_us := 0
var tick_max_us := 0
var ticks := 0
var _ws: WsServer
var _transport: RoomTransport = null
var _ended_at := -1.0
var _last_lobby := -INF
var _dirty := false
var _log: Callable
var _day_logged := 1
## Live settings (LS2): the room's desk (server/server.gd gives it the settings file; none by default).
var desk: TuningDesk
var _tune_host := ""
var profiles: Profiles
## Newcomers whose save is in use by a seat not yet known to be alive or dead: id -> {"line", "at"} (_claim_save).
var claims := {}
## Players whose newest save line could not be handed to their connection: {id: true} (_checkpoint_profiles).
var unsent := {}
## K3: the lift contracts' record (sim/contract.gd record_key -> [made, judged]), only with the terminal on. Kept by
## this room in memory, like the players' profiles: the server writes no file (net/save_slip.gd: the players keep
## their own stamped saves), so a server restart starts the record again from nothing.
var contract_record: Dictionary = {}
## HP1: the host's START ON (see the block at the end): the floor the next run starts on as a host playtest, or
## -1 for the normal start. And whether the run on now was started that way (no profiles, no prelude).
var start_on := -1
var playtest_run := false
## PT4-HOST: the host may move the crew to another floor during a run (the block at the end); `host_move=0` (a
## start argument) switches it off, and every "moveTo" is then refused.
var host_move := true

func configure_campaign_trades(args: Dictionary) -> void:
	badge_search = args.get("badge_search", "1") == "1"
	long_burn = args.get("long_burn", "1") == "1"
	field_dressing = args.get("field_dressing", "1") == "1"
	steady_gaze = args.get("steady_gaze", "1") == "1"
	throwing_arm = args.get("throwing_arm", "1") == "1"
	nerve_passive = args.get("nerve_passive", "1") == "1"
	late_floors = args.get("late_floors", "1") == "1"
	cycles = args.get("cycles", "1") == "1"
	ward_place = args.get("ward_place", "1") == "1"
	ward_layout = args.get("ward_layout", "1") == "1"
	reactor_place = args.get("reactor_place", "1") == "1"
	quick_fingers = args.get("quick_fingers", "1") == "1"
	host_move = args.get("host_move", "1") == "1"

func _init(ws: WsServer, log: Callable) -> void:
	_ws = ws
	_log = log
	desk = TuningDesk.new("", log)

func enable_stamped_profiles(key: PackedByteArray) -> void:
	profiles = Profiles.new(key)

func running() -> bool:
	return host != null

## The recovered-tape folder of a normal run with seed `run_seed` ("" without a root).
func late_archive_path(run_seed: String) -> String:
	if late_archive_root.is_empty():
		return ""
	return late_archive_root.path_join(("run:" + run_seed).sha256_text())

func send_run(to: String, data: String) -> void:
	_ws.send(to, "n%d|%s" % [epoch, data])

## Whether player `id` is in the current run (a late joiner waiting for a stop is not).
func in_run(id: String) -> bool:
	if host == null:
		return false
	var hp: Variant = host._players.get(id)
	return hp != null and bool(hp.in_run) and not bool(hp.left)

func _lobby_text(now: float) -> String:
	var list: Array = []
	for id: String in people:
		var row := [id, people[id], ready.has(id), watching.has(id), in_run(id), faces.get(id, "")]
		if quick_fingers or field_dressing or steady_gaze or throwing_arm:
			var trade := _player_trade(id)
			if not trade.is_empty():
				row.append(trade)
		list.append(row)
	var without := -1.0
	if host_id != "" and ready.has(host_id) and host == null:
		without = float(ready[host_id]) + WITHOUT_AFTER
	var lobby := {"t": "lobby", "epoch": epoch, "running": running(), "people": list, "host": host_id,
		"startAt": start_at, "withoutAt": without, "now": now, "depth": host.state.depth if host != null else -1,
		"garden": host != null and host.state.deck.has(Places.ARBORETUM)}
	if host != null and host.state.garden_search:
		lobby["gardenDense"] = true
	# Cycles (FL2): the run's deck repeats its floors in sevens; the client draws its floors with the same deck.
	if host != null and rules != null and Places.cycles_in(rules.deck):
		lobby["cycles"] = true
	# RN1: the run's deck has the Reactor at floor 7; the client draws its floors with the same deck.
	if host != null and rules != null and rules.reactor_place:
		lobby["reactorPlace"] = true
	# G1: the run's deck lays the prison with the Recreation Room; the client draws its floors with the same deck.
	if host != null and rules != null and rules.recreation:
		lobby["recreation"] = true
	# SK1: the run's deck draws the Clinic's skeletons; the client draws its floors with the same deck.
	if host != null and rules != null and rules.with_skeletons:
		lobby["skeletons"] = true
	# SK3: the run's deck draws the Annex's layouts; likewise.
	if host != null and rules != null and rules.with_annex2:
		lobby["annex2"] = true
	if orientation_review:
		lobby["orientation"] = true
	if host != null and host.state.orientation_resume != null:
		lobby["orientationPrelude"] = true
	if host != null and host.state.orientation_paid > 0:
		lobby["orientationPaid"] = host.state.orientation_paid
	# HP1: only while the host has chosen a floor (the normal start sends nothing new).
	if start_on >= 0:
		lobby["startOn"] = start_on
	# HP1b: the run on is a host playtest (the host's Esc menu offers END RUN only then).
	if host != null and playtest_run:
		lobby["playtest"] = true
	return "m|" + JSON.stringify(lobby)

func _player_trade(id: String) -> String:
	if host != null:
		var wallet: Upgrades.UpgradeState = host.state.wallets.get(id)
		if wallet != null:
			return Upgrades.trade_of(wallet.owned)
	if profiles != null:
		return profiles.trade_of(id)
	return ""

## The players a run starting now takes: the ready ones, in arrival order.
func _start_roster() -> Array[String]:
	var roster: Array[String] = []
	for id: String in people:
		if ready.has(id) and not claims.has(id):
			roster.append(id)
	return roster

## The host: the first in arrival order (people keeps it).
func _pick_host() -> void:
	var first := ""
	for id: String in people:
		first = id
		break
	if first != host_id:
		host_id = first
		# HP1: a new host (or an empty room) starts from the normal start again.
		start_on = -1
		_dirty = true

## Ready-up between runs: everyone ready runs the count; it stops the moment that is no longer so.
func _ready_up(now: float) -> void:
	if host != null:
		start_at = -1.0
		# Late joiners: only the ready ones are admitted at the next stop (net/host.gd _admit).
		var ok := {}
		for id: String in ready:
			if not claims.has(id):
				ok[id] = true
		host.admit_only = ok
		return
	var all_ready := not people.is_empty()
	for id: String in people:
		if not ready.has(id):
			all_ready = false
			break
	if not all_ready:
		if start_at >= 0.0:
			start_at = -1.0
			_dirty = true
		return
	if start_at < 0.0:
		start_at = now + COUNT
		_dirty = true
	elif now >= start_at:
		_begin(now)

## Starts the run with the ready players; their ready flags are spent (after it, everyone readies again).
func _begin(now: float) -> void:
	_start(now)
	start_at = -1.0
	if host == null:
		return
	for id: String in host._players:
		ready.erase(id)
	_dirty = true

## Handles the door's events and runs the host. `now`: seconds.
func update(now: float) -> void:
	updates += 1
	_settle_claims(now)
	for e in _ws.events:
		match String(e["kind"]):
			"joined":
				people[e["id"]] = e["name"]
				var welcome := {"t": "you", "id": e["id"]}
				if profiles != null:
					welcome["profile"] = true
				_ws.send(e["id"], "m|" + JSON.stringify(welcome))
				# A new arrival stops the count (it starts again once they are ready too).
				start_at = -1.0
				_tune_joined(e["id"])
				_dirty = true
			"left":
				_left(e["id"])
			"message":
				_on_message(e["id"], e["data"], now)
	_ws.events.clear()
	_pick_host()
	_ready_up(now)
	_tune_update(now)
	# Nobody in the room is in the run any more: it is over now, before the next tick finds the crew lost and
	# somebody who is only waiting in the room has a day go by.
	if host != null and not people.keys().any(in_run):
		_end_run()
	if host != null:
		var tick0 := host.tick
		var t0 := Time.get_ticks_usec()
		host.update(now)
		var dt := Time.get_ticks_usec() - t0
		var n := host.tick - tick0
		if n > 0:
			ticks += n
			tick_us += dt
			tick_max_us = maxi(tick_max_us, dt / n)
		if host.state.days and host.state.day_index != _day_logged:
			_day_logged = host.state.day_index
			_log.call("run %d: day %d begins (day %d of this run)" % [epoch, host.state.day_state.day, host.state.day_index])
		if host.state.phase == &"ended" and _ended_at < 0.0:
			_ended_at = now
			var s := host.state.summary
			_log.call("run %d ended: %s, depth %d, total %.2f" % [epoch, "wiped" if s != null and s.wiped else "banked", host.state.depth, s.total if s != null else 0.0])
		if (_ended_at >= 0.0 and now - _ended_at >= END_LINGER) or people.is_empty():
			_end_run()
	if _dirty or now - _last_lobby >= LOBBY_EVERY:
		_dirty = false
		_last_lobby = now
		var text := _lobby_text(now)
		for id: String in people:
			_ws.send(id, text)

## A player's connection is gone (twice for one player does nothing more).
func _left(id: String) -> void:
	claims.erase(id)
	unsent.erase(id)
	if profiles != null:
		profiles.leave(id)
	people.erase(id)
	ready.erase(id)
	watching.erase(id)
	faces.erase(id)
	if _transport != null:
		_transport.push_peer({"kind": "left", "peer": id})
	_dirty = true

## Player `id` sent their save. Theirs at once, unless somebody in the room is playing with that very save. That is
## either their own old seat, whose network died without a goodbye and which the door still holds, or the same file in
## a second window. The old seat's silence tells the two apart: a silent one is closed and the save is the newcomer's;
## one that is alive keeps it, and the newcomer is a guest (net/profiles.gd guests). Until that is known, a second or
## two, the newcomer waits: they are let into no run (_ready_up, _start_roster).
func _claim_save(id: String, line: String, now: float) -> void:
	if profiles.active.has(id) or claims.has(id):
		return
	claims[id] = {"line": line, "at": now}
	_settle_claim(id, now)

func _settle_claims(now: float) -> void:
	for id: String in claims.keys():
		_settle_claim(id, now)

func _settle_claim(id: String, now: float) -> void:
	if not claims.has(id):
		return
	var line: String = claims[id]["line"]
	var old := profiles.holder(line)
	if old != "":
		var heard := _ws.last_heard(old)
		if heard > float(claims[id]["at"]) + CLAIM_GRACE:
			_ws.send(id, "m|" + JSON.stringify({"t": "guest"}))
			_log.call("%s has the save %s is playing with: a guest" % [id, old])
		elif now - heard >= SEAT_SILENT:
			_log.call("%s is back: the silent seat %s is closed" % [id, old])
			_ws.kick(old, WsServer.CLOSE_IDLE, "your game joined again")
			_left(old)
		else:
			return
	claims.erase(id)
	profiles.join(id, str(people[id]), line)
	_send_owed(id)
	_dirty = true

## What the save of a player waiting in the room got while they were away (net/profiles.gd owed).
func _send_owed(id: String) -> void:
	var line := profiles.owed_line(id)
	if line.is_empty():
		return
	_ws.send(id, "m|" + JSON.stringify({"t": "profile", "line": line}))
	if not _ws.last_sent:
		profiles.not_sent(id)

func _end_run() -> void:
	_log.call("run %d over, back to the lobby" % epoch)
	# G1: the run can end the frame the last convicts leave, before a tick has closed their plays: close every open
	# Recreation Room play now (each machine's lights-out rule, then paid or refunded) and hand the results to the saves,
	# before anything is cleared.
	if host != null and host.state != null and host.state.recreation != null and profiles != null and not playtest_run:
		var closing: Array[Dictionary] = []
		var st := host.state.copy()
		Recreation.lights_out_now(st, st.t, closing)
		if not closing.is_empty():
			host.state = st
			_checkpoint_profiles(closing)
	host.close()
	host = null
	if profiles != null:
		profiles.applied.clear()
		profiles.gone.clear()
	desk.run_ended()
	rules = null
	_transport = null
	_ended_at = -1.0
	# Back on the Ready-up screen: everyone readies again (a late joiner never admitted too).
	ready.clear()
	start_at = -1.0
	_dirty = true

## A run with the ready players (_start_roster). Called by the count and by the host's START WITHOUT.
func _start(now: float) -> void:
	var roster := _start_roster()
	if host != null or roster.is_empty():
		return
	epoch += 1
	var seed := fixed_seed
	if seed.is_empty():
		seed = Crypto.new().generate_random_bytes(6).hex_encode()
	# The game's deck: the third floor down is the Annex, the fourth the Playroom (sim/places.gd).
	var q := quota and not HostRules.quota_off_by_arg(false)
	# HP1: the host's START ON starts this run as a playtest on that floor, as the solo sandbox does
	# (net/local_room.gd start_playtest): the floor's own deck; the prison (0) arrives home first.
	playtest_run = start_on >= 0 and start_on_destinations().has(start_on)
	var depth := maxi(1, start_on) if playtest_run else first_depth
	# The day quota's lock goes with the floor quota (net/host_rules.gd): quota=0 turns both off.
	rules = HostRules.new(not (ward_review or reactor_review), depth, Places.deck_for_start_depth(depth, HostRules.garden_admission_by_arg()), days, q, downs, watchers and not HostRules.watchers_off_by_arg(), relocation, long_dark, paced, car_waits, lonely, playroom_tuned, q, furniture, findables, inventory, furniture_layout, true, shop, nightly_reels, true, true, deep_pockets and not (ward_review or reactor_review), second_wind, soft_shoes, HostRules.flare_on_by_arg() and not (ward_review or reactor_review), HostRules.lamp_on_by_arg() and not (ward_review or reactor_review), badge_search and not (ward_review or reactor_review), quick_fingers and not (ward_review or reactor_review), long_burn and not (ward_review or reactor_review), field_dressing and not (ward_review or reactor_review), HostRules.doorway_shadow_on_by_arg() and not (ward_review or reactor_review or orientation_review), steady_gaze and not (ward_review or reactor_review or orientation_review), throwing_arm and not (ward_review or reactor_review or orientation_review),
		nerve_passive and not (ward_review or reactor_review or orientation_review),
		HostRules.annex_drag_on_by_arg() and not (ward_review or reactor_review or orientation_review),
		playroom_tuned, late_floors and not (ward_review or reactor_review or orientation_review), playroom_tuned, true, not (ward_review or reactor_review or orientation_review), cycles and late_floors and not (ward_review or reactor_review or orientation_review),
		ward_place and late_floors and not (ward_review or reactor_review or orientation_review), reactor_place and late_floors and not (ward_review or reactor_review or orientation_review),
		cycles and late_floors and not (ward_review or reactor_review or orientation_review) and pressures and HostRules.pressures_by_arg(),
		late_floors and not (ward_review or reactor_review or orientation_review) and HostRules.ward_call_by_arg(),
		late_floors and not (ward_review or reactor_review or orientation_review) and HostRules.ward_web_by_arg(),
		late_floors and not (reactor_review or orientation_review) and HostRules.rigger_roam_by_arg(),
		ward_layout and late_floors and not (ward_review or reactor_review or orientation_review),
		not (ward_review or reactor_review or orientation_review),
		playroom_tuned, downs, true,
		not (ward_review or reactor_review or orientation_review),
		not (ward_review or reactor_review or orientation_review) and HostRules.deal_by_arg(),
		HostRules.split_on_by_arg() and not (ward_review or reactor_review or orientation_review),
		not (ward_review or reactor_review or orientation_review) and HostRules.economy_fix_by_arg(),
		not (ward_review or reactor_review or orientation_review) and HostRules.voice_by_arg(),
		ward_layout and late_floors and not (ward_review or reactor_review or orientation_review) and HostRules.ward_lift_clear_by_arg(),
		ward_layout and late_floors and not (ward_review or reactor_review or orientation_review) and HostRules.ward_homes_by_arg(),
		ward_layout and late_floors and not (ward_review or reactor_review or orientation_review) and HostRules.ward_stairs_by_arg(),
		# DG0: the danger kinds (data/dangers.json "enabled", shipped empty, or the start argument dangers=).
		HostRules.dangers_by_arg() if not (ward_review or reactor_review or orientation_review) else [],
		# RX3: the Reactor's seek fix, with the Reactor as a place (reactor_seek=0 switches it off).
		reactor_place and late_floors and not (ward_review or reactor_review or orientation_review) and HostRules.reactor_seek_by_arg(),
		# PT4-LIFT: time to read the deal's card (deal_read=0 switches it off; only with the deal).
		HostRules.deal_read_by_arg(),
		# PT4: the Playroom's instrument, with the tuned Playroom (minder_instr=0 switches it off).
		playroom_tuned and HostRules.minder_instr_by_arg(),
		# G1: the Recreation Room in the prison (recreation=0 switches it off; only with the day loop).
		not (ward_review or reactor_review or orientation_review) and HostRules.recreation_by_arg(),
		# K1: the lift's terminal, only with the deal (terminal=0 switches it off).
		HostRules.terminal_by_arg(),
		# DOOR1: the bell soon after everyone is aboard (allaboard=0 switches it off).
		HostRules.all_aboard_by_arg(),
		# MOVE1: the hop's flag (leaps=0 switches it off); the live setting move.leaps (default 0) gates it again.
		HostRules.leaps_by_arg(),
		# T6C: the doors take time to close (doortime=0 switches it off).
		HostRules.door_time_by_arg(),
		# OC1: one Clinic floor per descent (clinic_once=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.clinic_once_by_arg(),
		# RC1: percentage stakes with the Recreation Room (rec_pct=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.rec_pct_by_arg(),
		# RC1: each morning at the floor after the deepest finished (resume_floors=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.resume_floors_by_arg(),
		# RC1: purchases into the buyer's cabinet (shop_cabinet=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.shop_cabinet_by_arg(),
		# SK1: a second Clinic skeleton (off unless started with skeletons=1).
		not (ward_review or reactor_review or orientation_review) and HostRules.skeletons_by_arg(),
		# NF1: who has left the game is not counted (gone_mark=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.gone_mark_by_arg(),
		# SK3: the Annex's second layout (off unless started with annex2=1).
		not (ward_review or reactor_review or orientation_review) and HostRules.annex2_by_arg(),
		# PY4: deeper always pays more (deep_pay=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.deep_pay_by_arg(),
		# PY4: friends share the Annex's chase (chase_share=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.chase_share_by_arg(),
		# BC1: required jobs, the Clinic's bed count (assignments=0 switches them off).
		not (ward_review or reactor_review or orientation_review) and HostRules.assignments_by_arg(),
		# AV7C: the Rigger must be close before he grabs out of doors (rigger_near=0 switches it off).
		not (reactor_review or orientation_review) and HostRules.rigger_near_by_arg(),
		# NERVE3: Nerve comes back out of danger, wherever the bar is on (nerve_recovery=0 switches it off).
		HostRules.nerve_recovery_by_arg(),
		# DESK6: the Annex's second desk warms sooner for somebody alone (solo_desk=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.solo_desk_by_arg(),
		# SN1: alone on the Annex being alone takes no Nerve (solo_calm=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.solo_calm_by_arg(),
		not (ward_review or reactor_review or orientation_review) and HostRules.resident_bursts_by_arg(),
		# ALONE1: 10 s on the floor, not 30, where nobody can help (alone_ring=0 switches it off).
		not (ward_review or reactor_review or orientation_review) and HostRules.alone_ring_by_arg(),
		not (ward_review or reactor_review or orientation_review) and HostRules.garden_blackout_by_arg())
	# RX4: the Reactor's stopped engine is solid when started with engine_solid=1 (the home server is).
	if not (ward_review or reactor_review or orientation_review) and HostRules.engine_solid_by_arg():
		rules.add_engine_solid()
	# PAY2: what floors pay set right when started with fair_pay=1.
	if not (ward_review or reactor_review or orientation_review) and HostRules.fair_pay_by_arg():
		rules.add_fair_pay()
	if orientation_review:
		rules.enable_orientation()
	elif orientation_campaign and not playtest_run:
		rules.enable_orientation_prelude()
	_transport = RoomTransport.new(self)
	_day_logged = 1
	# K3: the run starts from the record kept so far (used only with the terminal on).
	rules.terminal_record = contract_record
	var prepare := Callable(self, "_prepare_playtest_prison") if playtest_run and start_on == 0 else Callable(rules, "prepare")
	host = Host.new(_transport, seed, roster, now, prepare, Callable(rules, "step"))
	# HP1: a playtest run neither reads nor writes anyone's campaign profile (credits, upgrades, day).
	if profiles != null and not orientation_review and not playtest_run:
		for id in roster:
			host.state = profiles.apply_for(host.state, id, str(people[id]))
	if ward_review:
		host.start_ward_review(seed.hash(), true)
	elif reactor_review:
		host.start_reactor_review(seed.hash(), true, reactor_archive_path)
	elif rules.late_floors:
		# HP1: a playtest keeps the Reactor's tape in memory, as the solo sandbox does.
		host.enable_late_floors("" if playtest_run else late_archive_path(seed))
	# Live settings: everything asked for is in force from the first tick.
	desk.run_started()
	host.on_tick = Callable(self, "_tune_tick")
	host.set_tuning(desk.in_force(), desk.rev)
	_dirty = true
	if playtest_run:
		_log.call("run %d started with %d players: a host playtest on floor %d" % [epoch, roster.size(), start_on])
	else:
		_log.call("run %d started with %d players" % [epoch, roster.size()])

## START WITHOUT: from the host only, ready for WITHOUT_AFTER seconds, with no run on. Otherwise ignored.
func _start_without(id: String, now: float) -> bool:
	if host != null or id != host_id or not ready.has(id) or now - float(ready[id]) < WITHOUT_AFTER:
		return false
	_log.call("the host started without %d still reading" % (people.size() - _start_roster().size()))
	_begin(now)
	return true

func _on_message(id: String, data: String, now: float) -> void:
	# A client's log line ("t|", net/room_client.gd send_telemetry). The home server's night log takes these
	# out before the room sees them (server/night_log.gd pump); a server without one (the test servers in
	# tools/) just lets them go by. It is never a reason to drop a player.
	if data.begins_with("t|"):
		return
	if data.begins_with("m|"):
		var p: Variant = JSON.parse_string(data.substr(2))
		if not p is Dictionary or not (p as Dictionary).get("t") is String:
			_ws.kick(id, WsServer.CLOSE_PROTOCOL, "bad message")
			return
		match String(p["t"]):
			"startOn":
				_on_start_on(id, p)
			"endRun":
				_on_end_run(id)
			"moveTo":
				_on_move_to(id, p)
			"rxFilm":
				if (reactor_review or (rules != null and rules.late_floors)) and host!=null and p.get("epoch")==epoch and p.get("op") in ["watch","skip","end"] and (p.get("ticket") is float or p.get("ticket") is int):
					host.reactor_screening(id,p.op,int(p.ticket))
			"profile":
				var line: Variant = p.get("line")
				if profiles != null and people.has(id) and line is String:
					_claim_save(id, line, now)
			"start":
				_start_without(id, now)
			"ready":
				var on: bool = p.get("on") == true
				if on and not ready.has(id):
					ready[id] = now
				elif not on and ready.has(id):
					ready.erase(id)
				if not on and p.get("tape") == true:
					watching[id] = true
				else:
					watching.erase(id)
				_dirty = true
			"face":
				var f := Protocol.valid_face(p.get("face"))
				if f != "" and faces.get(id, "") != f:
					faces[id] = f
					_dirty = true
			"name":
				if p.get("name") is String:
					people[id] = WsServer._clean_name(p["name"])
					_dirty = true
			"ping":
				pass
			"tune":
				_on_tune(id, p, now)
			_:
				_ws.kick(id, WsServer.CLOSE_PROTOCOL, "bad message")
		return
	if data.begins_with("n"):
		var bar := data.find("|")
		var e := data.substr(1, bar - 1)
		if bar < 2 or not e.is_valid_int():
			_ws.kick(id, WsServer.CLOSE_PROTOCOL, "bad message")
			return
		if int(e) != epoch or _transport == null:
			return  # a late message of a finished run
		var text := data.substr(bar + 1)
		var m: Variant = Protocol.decode(text)
		if m == null or not (String(m["type"]) in ACCEPTED):
			_ws.kick(id, WsServer.CLOSE_PROTOCOL, "bad message")
			return
		_transport.push(id, text, m)
		return
	_ws.kick(id, WsServer.CLOSE_PROTOCOL, "bad message")

# =============================================================================================
# Live settings (docs/floors/live-settings.md LS2): the host, the desk, the room messages.
#   client -> server  m|{"t":"tune","id":"orderly.speed","v":3.6}    the host asks for a value
#                     m|{"t":"tune","id":"orderly.speed","reset":true}   one back to the game's
#                     m|{"t":"tune","reset":"all"}                    every one back
#   server -> client  m|{"t":"tune","rev":R,"host":id,"set":{...},"file":bool,"saved":"...","force":{...}?,
#                        "line":"..."?,"note":{...}?}   to everyone on every change (the line is the notice), to a
#                                                       joiner as they arrive, and to everyone when the host changes
#                     m|{"t":"tuneNo","id":"...","why":"host"|"id"|"range"|"pair"|"busy"}   to the sender alone
# A refused change changes nothing and never closes the connection; a "tune" that is not a Dictionary does (as
# any m| message).

# ---- WHO THE HOST IS: the one place the room decides it. ------------------------------------------------
# The room's one host is `host_id` (the ready-up screen's, FD5: the first arrival still in the room, passed
# on in arrival order by _pick_host). Everything below asks only this function. `host_id` is picked once an
# update's events are all read, so within that update (a first arrival, or the host having just left) this
# answers with the same rule _pick_host will apply: the first arrival still present.
func _settings_host_id() -> String:
	if host_id != "" and people.has(host_id):
		return host_id
	for id: String in people:
		return id
	return ""
# ---- end of who the host is -----------------------------------------------------------------------------

func _tune_name(id: String) -> String:
	return str(people.get(id, "THE HOST"))

func _tune_send_all(m: Dictionary) -> void:
	var text := "m|" + JSON.stringify(m)
	for id: String in people:
		_ws.send(id, text)

func _tune_joined(id: String) -> void:
	_tune_host = _settings_host_id()
	_ws.send(id, "m|" + JSON.stringify(desk.message(_tune_host, {}, desk.join_line())))

## Every frame: the host passed on (everyone is told), and the file looked at for a hand edit.
func _tune_update(now: float) -> void:
	var h := _settings_host_id()
	if h != _tune_host:
		_tune_host = h
		if h != "":
			_log.call("settings: the host is now %s" % h)
		_tune_send_all(desk.message(h))
	for note in desk.poll(now):
		_log.call("settings: " + str(note["line"]).to_lower())
		_tune_send_all(desk.message(h, note))
		if host != null:
			host.set_tuning(desk.in_force(), desk.rev, note)

## After every tick of the run: the car leaving lets the waiting `floor` values in, lights out the `day` ones.
func _tune_tick(events: Array) -> void:
	_checkpoint_profiles(events)
	contract_record = Contract.record_after(host.state if host != null else null, contract_record)
	if desk.on_events(events) and host != null:
		host.set_tuning(desk.in_force(), desk.rev)
		_tune_send_all(desk.message(_tune_host))

func _checkpoint_profiles(events: Array) -> void:
	if host == null or profiles == null or playtest_run:
		return
	var changed := Profiles.changed(events)
	for id: String in people:
		if not in_run(id):
			continue
		host.state = profiles.apply_for(host.state, id, str(people[id]))
		if not changed.all and not changed.ids.has(id) and not unsent.has(id):
			continue
		var line := profiles.checkpoint(host.state, id, str(people[id]), changed.served)
		if not line.is_empty():
			_ws.send(id, "m|" + JSON.stringify({"t": "profile", "line": line}))
		# A stalled connection may refuse it: then it is tried again every tick until it is out.
		unsent.erase(id)
		if not line.is_empty() and not _ws.last_sent:
			unsent[id] = true
			profiles.not_sent(id)
	# G1: a Recreation Room play of a player who has left, settled after the leave, still reaches their save.
	profiles.settle_gone(host.state, events)
	if not profiles.owed.is_empty():
		for id: String in people:
			_send_owed(id)

func _tune_refuse(id: String, setting: String, why: String) -> void:
	_ws.send(id, "m|" + JSON.stringify({"t": "tuneNo", "id": setting, "why": why}))

func _on_tune(id: String, p: Dictionary, now: float) -> void:
	var setting := str(p.get("id", "")) if p.get("id") is String else ""
	if id != _settings_host_id():
		_tune_refuse(id, setting, "host")
		return
	var res: Array
	if p.get("reset") is String and p["reset"] == "all":
		res = desk.reset_all(_tune_name(id), id, now)
	elif setting.is_empty():
		_tune_refuse(id, setting, "id")
		return
	elif p.get("reset") is bool and p["reset"]:
		res = desk.reset(StringName(setting), _tune_name(id), id, now)
	else:
		res = desk.ask(StringName(setting), p.get("v"), _tune_name(id), id, now)
	if res[0] != &"":
		_tune_refuse(id, setting, String(res[0]))
		return
	var note: Dictionary = res[1]
	if note.is_empty():
		return
	_log.call("settings: " + str(note["line"]).to_lower())
	_tune_send_all(desk.message(_tune_host, note))
	if host != null:
		host.set_tuning(desk.in_force(), desk.rev, note)

# =============================================================================================
# HP1: the host's START ON, the floor picker of a shared room's Ready-up screen.
#   client -> server  m|{"t":"startOn","depth":D}   D: -1, the normal start, or one of start_on_destinations()
#   server -> client  the lobby's "startOn":D while a floor is chosen (absent for the normal start), and
#                     m|{"t":"startOnNo","depth":D,"why":"host"|"depth"|"running"|"room"}   to the sender alone
# The choice is the room's: it applies to the next run started, and goes back to the normal start when the host
# changes or the room empties (_pick_host). A run started from it is a host playtest (playtest_run), as the solo
# sandbox's (net/local_room.gd start_playtest): it starts on that floor with that floor's deck and everything a
# normal run of this room has there (the late floors' Ward and Reactor), no orientation prelude, no profile read
# or written (each player starts with nothing; their own campaign stays as it was), the Reactor's tape kept in
# memory. A refused choice changes nothing and never closes the connection.

## The floors START ON offers: the solo picker's (net/local_room.gd playtest_destinations) for the game's deck,
## without the late floors when this room has none. None in a review or practice room.
func start_on_destinations() -> Array[int]:
	var out: Array[int] = []
	if ward_review or reactor_review or orientation_review:
		return out
	for d: Dictionary in LocalRoom.playtest_destinations(fixed_seed, Places.FULL):
		var depth := int(d["depth"])
		if depth >= HostRules.WARD_DEPTH and not late_floors:
			continue
		if not out.has(depth):
			out.append(depth)
	return out

func _on_start_on(id: String, p: Dictionary) -> void:
	# A whole number only (JSON numbers arrive as floats): 2.5 is not floor 2.
	var raw: Variant = p.get("depth")
	var depth := int(raw) if (raw is int or (raw is float and is_equal_approx(float(raw), roundf(float(raw))) and absf(float(raw)) < 1000.0)) else -2
	var why := ""
	if id != _settings_host_id():
		why = "host"
	elif host != null:
		why = "running"
	elif ward_review or reactor_review or orientation_review:
		why = "room"
	elif depth != -1 and not start_on_destinations().has(depth):
		why = "depth"
	if why != "":
		_ws.send(id, "m|" + JSON.stringify({"t": "startOnNo", "depth": depth, "why": why}))
		return
	if depth != start_on:
		start_on = depth
		# A changed floor stops the count, so nobody rides down somewhere they did not see first.
		start_at = -1.0
		_dirty = true
		_log.call("the host chose %s" % ("the normal start" if depth < 0 else "floor %d for a playtest" % depth))

# HP1b: the host's END RUN of a host-playtest run.
#   client -> server  m|{"t":"endRun"}
#   server -> client  m|{"t":"endRunNo","why":"host"|"none"|"campaign"}   to the sender alone
# Only the host, only while a run is on, and only a host-playtest run (playtest_run): a campaign run is never ended
# for everyone, so nobody's progress is lost. It takes the room's own way back to the lobby (_end_run, the same as a
# finished run's or an emptied room's); the START ON choice stays, so the host can start again or pick another floor.
func _on_end_run(id: String) -> void:
	var why := ""
	if id != _settings_host_id():
		why = "host"
	elif host == null:
		why = "none"
	elif not playtest_run:
		why = "campaign"
	if why != "":
		_ws.send(id, "m|" + JSON.stringify({"t": "endRunNo", "why": why}))
		return
	_log.call("the host ended the playtest run %d" % epoch)
	_end_run()

# PT4-HOST: the host moves the crew to another floor during a run, campaign or playtest alike.
#   client -> server  m|{"t":"moveTo","depth":D}   D: one of move_destinations()
#   server -> client  m|{"t":"moveToNo","depth":D,"why":"host"|"off"|"none"|"room"|"depth"|"here"|"ended"|"practice"}
#                     to the sender alone; a move taken is seen by everyone as the run's "hostMoved" event.
# Only the host, only while a run is on, never in a review or practice room. The host's move (net/host.gd move_crew,
# sim/host_move.gd) is made after the next tick: the car collects everyone, downed and out players included, and the
# crew arrives on the chosen floor with what it carries; the floor's tapes on the ground are lost with it, the day goes
# on, and it is never a wipe. A refused move changes nothing and never closes the connection.

## The floors a host may move the crew to: START ON's, without the prison (a day ends by the car's own BANK).
func move_destinations() -> Array[int]:
	var out: Array[int] = []
	for d in start_on_destinations():
		if d >= 1:
			out.append(d)
	return out

func _on_move_to(id: String, p: Dictionary) -> void:
	var raw: Variant = p.get("depth")
	var depth := int(raw) if (raw is int or (raw is float and is_equal_approx(float(raw), roundf(float(raw))) and absf(float(raw)) < 1000.0)) else -2
	var why := ""
	if id != _settings_host_id():
		why = "host"
	elif not host_move:
		why = "off"
	elif host == null:
		why = "none"
	elif ward_review or reactor_review or orientation_review:
		why = "room"
	elif not move_destinations().has(depth):
		why = "depth"
	else:
		why = host.move_crew(depth, _tune_name(id))
	if why != "":
		_ws.send(id, "m|" + JSON.stringify({"t": "moveToNo", "depth": depth, "why": why}))
		return
	_log.call("the host moves the crew from floor %d to floor %d (run %d)" % [host.state.depth, depth, epoch])

func _prepare_playtest_prison(initial: Run.RunState) -> Run.RunState:
	var s := rules.prepare(initial)
	var events: Array[Dictionary] = []
	Run._arrive_home(s, s.players, s.t, events)
	return s
