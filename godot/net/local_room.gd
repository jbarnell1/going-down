# Playing alone: the room a server runs, on this machine. The same host (net/host.gd stepping the rules
# through net/host_rules.gd, exactly as server/room.gd does) and the same NetClient (net/client.gd) the
# game uses with friends, joined by two in-memory pipes (net/transport.gd Pipe) instead of a WebSocket:
# no socket, no passphrase, no delay beyond one frame. The game talks to it exactly as it talks to a
# RoomClient (it is one: poll, start_run, frame, client, status, people, my_id).
#
# What differs from the server's room, all of it for one player on their own machine:
#  - The player's own body is trusted (net/host.gd `trusted`: no speed check), so the test hooks
#    (teleport, walk at any pace) work alone; with friends the server checks every body.
#  - A run starts at once when asked (no lobby, nobody to wait for), and the next run's seed is the
#    seed with "-1", "-2", ... appended (as the single-player game always did). Ready-up alone: the player
#    is the host, and set_ready(true) (the controls card's I'M READY) starts the run at once.
#  - `time_scale` runs the room's clock (host and client together) faster or slower: tests only.
#  - The day loop (sim/run.gd days: BANK rides up to the prison, bed starts the next day) is on in the
#    game and off in tests: `days` true or false says so; left null it follows the game's deck (on when
#    Session.deck is Places.FULL, as client/main.gd sets it; tests leave Clinic only).
#  - The floor quota (sim/run.gd quota: the call button does nothing until the crew has recorded enough on
#    the floor) is the same: `quota` true, false, or null to follow the game's deck. With the resident off
#    (`entity_on` false) it is always off (net/host_rules.gd): nothing could ever be recorded. The
#    scripted playthroughs start the game with `auto=1 quota=0` to turn it off (HostRules.quota_off_by_arg).
#    The day quota's lock (sim/run.gd day_lock, FD2) follows it: on with the quota (and days), off with it.
#  - Down first, then out (sim/run.gd downs: a catch puts the player down for ten seconds, then out) is the
#    same again: `downs` true, false, or null to follow the game's deck. Alone nobody can heal you: down,
#    then out, then (with nobody left standing) the wipe.
#  - Relocation (sim/run.gd relocation, sim/relocate.gd: the resident may leave where nobody can see it and
#    arrive where nobody can) is the same again: `relocation` true, false, or null to follow the game's deck.
#  - The owner's 17 Nov changes (sim/run.gd long_dark, paced, car_waits) are the same once more: `owner_0833`
#    true, false, or null to follow the game's deck. The game's client draws a Stillness resident in the dark
#    too (net/client.gd draw_in_dark), on the same switch.
#  - Lonely (sim/run.gd lonely, sim/lonely.gd: the Temp's own mechanic) is the same again: `lonely` true, false,
#    or null to follow the game's deck. Alone you are always lonely, and it chases slower than you walk.
#  - The tuned Playroom (sim/run.gd playroom_tuned, sim/seek.gd T15m: 30-45 s to hide, the anger bar, the
#    grab at 1 m) is the same again: `playroom_tuned` true, false, or null to follow the game's deck.
#  - Solid furniture (sim/run.gd furniture, sim/furniture.gd, FD7) is the same again: `furniture` true, false, or
#    null to follow the game's deck.
#  - Findables (sim/run.gd findables, sim/findables.gd, FD9) are the same again: `findables` true, false, or null to
#    follow the game's deck.
#  - The four-slot inventory (sim/run.gd inventory, sim/inventory.gd, S1) is the same again: `inventory` true, false,
#    or null to follow the game's deck.
#  - The shop and the cabinet (sim/run.gd shop, sim/shop.gd, S2) are the same again: `shop` true, false, or null to
#    follow the game's deck.
#  - Live settings (docs/floors/live-settings.md LS3): the room owns a desk exactly as the server's room does
#    (net/tuning_desk.gd), and the player is the host. The game gives it the file user://settings.json
#    (open_settings); under automation (auto=1) it has none, so no scripted playthrough reads a saved change.
extends "res://net/room_client.gd"

const Profiles = preload("res://net/profiles.gd")
const Contract = preload("res://sim/contract.gd")
const SaveSlip = preload("res://net/save_slip.gd")

const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Places = preload("res://sim/places.gd")
const TuningDesk = preload("res://net/tuning_desk.gd")
const CrewBot = preload("res://net/local_crew_bot.gd")
const TestSwitches = preload("res://net/test_switches.gd")
const Upgrades = preload("res://sim/upgrades.gd")
const Recreation = preload("res://sim/recreation.gd")
const Findables = preload("res://sim/findables.gd")

## The file playing alone keeps the host's changes in (client/main.gd passes it unless automated).
const SETTINGS_FILE := "user://settings.json"
const PROFILE_FILE := "user://saves/solo.gds"

## The local player's id in every run (events say "playerId": "me").
const ME := "me"
## A frame longer than this (seconds of real time) moves the room's clock only this far.
const MAX_STEP := 0.25
const BOT_NAMES := ["Ash", "Moss", "Flint"]

var host: Host = null
var rules: HostRules = null
var seed := "alpha"
var run_seed := ""
var _playtest_depth := -1
var _orientation_playtest := false
var orientation_campaign := false
var badge_search := false
var quick_fingers := false
var long_burn := false
var field_dressing := false
var steady_gaze := false
var throwing_arm := false
var runs := 0
var entity_on := true
var time_scale := 1.0
## The day loop: true, false, or null to follow the game's deck (see the header).
var days: Variant = null
## The floor quota: true, false, or null to follow the game's deck (see the header).
var quota: Variant = null
## Down first, then out: true, false, or null to follow the game's deck (see the header).
var downs: Variant = null
## Relocation: true, false, or null to follow the game's deck (see the header).
var relocation: Variant = null
## The owner's 17 Nov changes (the long dark, paced, the car waits): true, false, or null to follow the deck.
var owner_0833: Variant = null
## Lonely: true, false, or null to follow the game's deck (see the header).
var lonely: Variant = null
## The Playroom tuned from the owner's first play (T15m): true, false, or null to follow the deck.
var playroom_tuned: Variant = null
## Solid furniture (sim/run.gd furniture, FD7): true, false, or null to follow the game's deck.
var furniture: Variant = null
## Restored wall furniture (T20j): true, false, or null to follow the game's deck.
var furniture_layout: Variant = null
## Findables (sim/run.gd findables, FD9): true, false, or null to follow the game's deck.
var findables: Variant = null
## The four-slot inventory (sim/run.gd inventory, S1): true, false, or null to follow the game's deck.
var inventory: Variant = null
## The shop and the cabinet (sim/run.gd shop, S2): true, false, or null to follow the game's deck.
var shop: Variant = null
var deep_pockets: Variant = null
var second_wind: Variant = null
var soft_shoes: Variant = null
## Cost of the host's ticks on this machine (microseconds, summed), for the stats hook.
var host_us := 0
## SM2: the last floor plan whose searchable pieces were worked out ahead (warm_floor).
var _warmed_plan: Object = null
## Live settings: this room's desk (no file until open_settings gives it one).
var desk: TuningDesk = TuningDesk.new()
var solo_profile_path := ""
## K3: the lift contracts' record (only with the terminal on), kept beside the solo save by the same store: the file
## record_path() names, read as the run starts, written whenever a contract is judged; missing or broken: empty.
var contract_record: Dictionary = {}
var _record_read := false
var _solo_profile := {}
var _vt := 0.0
var _last_real := -1.0
var _host_pipe: Transport.Pipe = null
var _client_pipe: Transport.Pipe = null
var _bot_count := 0
var _bot_network: Transport.MemoryNetwork
var _crew_bots: Array[CrewBot] = []

## Opens the room (no run yet: start_run() starts one). `face`: the player's drawn face ("" for none).
func open_local(seed_: String, player_name: String, entity: bool, face: String = "", bot_count := 0) -> void:
	seed = seed_
	_name = player_name
	_face = face
	entity_on = entity
	_bot_count = clampi(bot_count, 0, BOT_NAMES.size())
	my_id = ME
	host_id = ME
	_update_local_people(false, false, false)
	status = "lobby"
	_take_tune(desk.message(ME))

## Live settings: the desk keeps its changes in `file` ("" for none), read now. The join line says what is changed.
func open_settings(file: String) -> void:
	desk = TuningDesk.new(file, func(text: String) -> void: print(text))
	_take_tune(desk.message(ME, {}, desk.join_line()))
	if host != null:
		desk.run_started()
		host.set_tuning(desk.in_force(), desk.rev)

## Ready-up alone (findables-and-day.md section 2): the same card, and READY starts the run at once.
## Watching the tape is not ready; un-readying with a run on changes nothing.
func set_ready(on: bool, tape: bool = false) -> void:
	my_ready = on
	my_tape = tape and not on
	_update_local_people(run_on, on, my_tape)
	if on and not run_on:
		start_run()

func _update_local_people(active: bool, ready: bool, tape: bool) -> void:
	people = [[ME, _name, ready, tape, active, _face]]
	if _playtest_depth < 0:
		for i in _bot_count:
			people.append(["bot-%d" % (i + 1), BOT_NAMES[i], true, false, active, ""])

## Whether the next run has the day loop.
func days_on() -> bool:
	if days != null:
		return bool(days)
	return Session.deck == Places.FULL

## Whether the next run has the floor quota (with the resident on).
func quota_on() -> bool:
	if quota != null:
		return bool(quota)
	if HostRules.quota_off_by_arg(true):
		return false
	return Session.deck == Places.FULL

## Whether the next run has down first, then out.
func downs_on() -> bool:
	if downs != null:
		return bool(downs)
	return Session.deck == Places.FULL

## Whether the next run has Lonely.
func lonely_on() -> bool:
	if lonely != null:
		return bool(lonely)
	return Session.deck == Places.FULL

## Whether the next run has relocation.
func relocation_on() -> bool:
	if relocation != null:
		return bool(relocation)
	return Session.deck == Places.FULL

## Whether the next run has the owner's 17 Nov changes (the long dark, paced, the car waits).
func owner_0833_on() -> bool:
	if owner_0833 != null:
		return bool(owner_0833)
	return Session.deck == Places.FULL

## Whether the next run has the tuned Playroom (sim/run.gd playroom_tuned, sim/seek.gd T15m).
func playroom_tuned_on() -> bool:
	if playroom_tuned != null:
		return bool(playroom_tuned)
	return Session.deck == Places.FULL

## Whether the next run has solid furniture (sim/run.gd furniture, FD7).
func furniture_on() -> bool:
	if furniture != null:
		return bool(furniture)
	return Session.deck == Places.FULL

func furniture_layout_on() -> bool:
	if furniture_layout != null:
		return bool(furniture_layout)
	return Session.deck == Places.FULL

## Whether the next run has findables (sim/run.gd findables, FD9).
func findables_on() -> bool:
	if findables != null:
		return bool(findables)
	return Session.deck == Places.FULL

## Whether the next run has the shop and the cabinet (sim/run.gd shop, S2).
func shop_on() -> bool:
	if shop != null:
		return bool(shop)
	return Session.deck == Places.FULL

## Whether the next run has the four-slot inventory (sim/run.gd inventory, S1).
func inventory_on() -> bool:
	if inventory != null:
		return bool(inventory)
	return Session.deck == Places.FULL

## PY4: the flare and the lamp in the next run, as a crew on the server has them (the owner, 26 Dec: "Yes, alone too"):
## the game's deck and its inventory, unless started with `flare=0` or `lamp=0`. The practice floor on its own and a
## floor picked to try stay as they were: only when started with `flare=1` or `lamp=1`.
func flare_on() -> bool:
	return HostRules.flare_on_by_arg() or (_tools_alone() and HostRules.flare_alone_by_arg())

func lamp_on() -> bool:
	return HostRules.lamp_on_by_arg() or (_tools_alone() and HostRules.lamp_alone_by_arg())

func _tools_alone() -> bool:
	return Session.deck == Places.FULL and inventory_on() and not _orientation_playtest and _playtest_depth < 0

## The room's clock: local seconds, scaled by time_scale.
func room_time() -> float:
	return _vt

## WN1: the Hanging Ward as a normal level in the next run (net/host_rules.gd ward_place), with the late floors.
## Tests set it false for FL1's scene swap; the command line's `ward_place=0` does the same.
var ward_place := true
## WC1: the Ward's lift called from its station and the web (net/host_rules.gd ward_call, ward_web), with the Ward as a
## normal level. Tests set them false; the command line's `ward_call=0` / `ward_web=0` do the same.
var ward_call := true
var ward_web := true
## WG1: the Ward laid out from the floor seed in the next run (net/host_rules.gd ward_layout), with the full deck's late
## floors. Tests set it false for today's Ward.
var ward_layout := true
## RR1: the crawling Rigger in the next run (net/host_rules.gd rigger_roam), with the full deck's late floors. Tests set
## it false for the clinging Rigger; the command line's `rigger_roam=0` does the same.
var rigger_roam := true

## Whether the next run has the late floors (FL1, net/host_rules.gd late_floors): the game's deck only.
func late_floors_on() -> bool:
	return Session.deck == Places.FULL

## The Reactor as a generated place (RN1, net/host_rules.gd reactor_place), with the late floors. On unless the game
## was started with `reactor_place=0` (the way back to the old overlay without a new build); tests may set it.
var reactor_place := HostRules.reactor_place_by_arg()

## Where a solo run keeps its recovered Reactor tape: the game's user data, one folder per run seed ("" keeps it in
## memory; tests may set it).
var late_archive_root := "user://reactor-campaigns"

## The folder a run keeps its recovered Reactor tape in, or "" (in memory, for this run only). T22c: the Host
## Playtest sandbox (the floor picker) always reuses the room's seed, so on disk one success would leave the tape
## gone from every later visit; it keeps the tape in memory instead, and each fresh visit finds it on its table.
## A solo campaign run keeps it on disk under its seed, as before.
func late_archive_path(run_seed_: String) -> String:
	if late_archive_root.is_empty() or _playtest_depth >= 0:
		return ""
	return late_archive_root.path_join(("solo:" + run_seed_).sha256_text())

## The fixed floors and any additional places available in the seeded deck; with the game's deck, the late floors
## too (place &"ward" at HostRules.WARD_DEPTH, &"reactor" at HostRules.REACTOR_DEPTH: overlays on that depth's plan),
## and the whole of cycle 2 (FL2: floors 8 to LAST_CYCLE_FLOOR, the same places again, harder).
const LAST_CYCLE_FLOOR := 2 * Places.CYCLE_FLOORS

static func playtest_destinations(seed_: String, deck: Array[StringName]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Array[StringName] = []
	for depth in range(Places.FIXED.size() + 128):
		var place := Places.place_at(seed_, depth, deck)
		if depth < Places.FIXED.size() or not seen.has(place):
			out.append({"depth": depth, "place": place})
			seen.append(place)
		if depth >= Places.FIXED.size() - 1 and deck.all(func(p: StringName) -> bool: return seen.has(p)):
			break
	if deck == Places.FULL:
		out.append({"depth": HostRules.WARD_DEPTH, "place": &"ward"})
		out.append({"depth": HostRules.REACTOR_DEPTH, "place": &"reactor"})
		for depth in range(Places.CYCLE_FLOORS + 1, LAST_CYCLE_FLOOR + 1):
			var local := depth - Places.CYCLE_FLOORS
			out.append({"depth": depth, "place": Places.FIXED[local] if local < Places.FIXED.size() else (&"ward" if local == HostRules.WARD_DEPTH else &"reactor")})
	return out

## Start a fresh sandbox run at a destination on this machine. Reopening the same floor uses the same seed.
## `carried`: the host's changed settings from the room it jumps from (TuningDesk.asked), kept in force here
## (in memory only: the sandbox writes no settings file).
func start_playtest(depth: int, carried: Dictionary = {}) -> bool:
	for destination in playtest_destinations(seed, Session.deck):
		if depth == int(destination["depth"]):
			_playtest_depth = depth
			_orientation_playtest = false
			days = true
			open_settings("")
			_carry_settings(carried)
			solo_profile_path = ""
			_solo_profile.clear()
			my_ready = true
			start_run()
			return true
	return false

## Explicit owner-only review entry. This does not register a campaign destination.
func start_reactor_review(review_seed: int, archive_path := "") -> bool:
	if not start_playtest(1): return false
	host.start_reactor_review(review_seed, true, archive_path)
	return true

## The safe practice route has its own run and does not load or save a campaign profile.
func start_orientation(carried: Dictionary = {}) -> void:
	_playtest_depth = 1
	_orientation_playtest = true
	open_settings("")
	_carry_settings(carried)
	solo_profile_path = ""
	_solo_profile.clear()
	my_ready = true
	start_run()

## The sandbox's desk takes the changes the host made in the room it jumped from (each checked again), so a
## jump never quietly puts a tuned value back. In force from the run's first tick (start_run: run_started).
func _carry_settings(carried: Dictionary) -> void:
	for id: Variant in carried:
		var sid := StringName(str(id))
		if TuningDesk.Settings.row(sid) != null and TuningDesk.Settings.check(sid, float(carried[id]), desk.asked) == &"":
			desk.asked[sid] = TuningDesk.Settings.snap(sid, float(carried[id]))
	if not desk.asked.is_empty():
		desk.rev += 1
		_take_tune(desk.message(ME))

func _prepare_playtest_prison(initial: Run.RunState) -> Run.RunState:
	var s := rules.prepare(initial)
	var events: Array[Dictionary] = []
	Run._arrive_home(s, s.players, s.t, events)
	return s

## A new run (the previous one, if any, is closed).
func start_run() -> void:
	_close_run()
	run_seed = seed if runs == 0 or _playtest_depth >= 0 else "%s-%d" % [seed, runs]
	runs += 1
	epoch += 1
	var o := owner_0833_on()
	# The day quota's lock goes with the floor quota (net/host_rules.gd turns it on only with days too).
	var q := quota_on()
	var depth := HostRules.start_depth_by_arg() if _playtest_depth < 0 else maxi(1, _playtest_depth)
	var deck := Places.deck_for_start_depth(depth, HostRules.garden_admission_by_arg()) if Session.deck == Places.FULL else Session.deck
	var induction := Session.deck == Places.FULL if deep_pockets == null else bool(deep_pockets)
	var nerve := Session.deck == Places.FULL if second_wind == null else bool(second_wind)
	var ear := Session.deck == Places.FULL if soft_shoes == null else bool(soft_shoes)
	rules = HostRules.new(entity_on, depth, deck, days_on(), q, downs_on(), false, relocation_on(), o, o, o, lonely_on(), playroom_tuned_on(), q, furniture_on(), findables_on(), inventory_on(), furniture_layout_on(), Session.deck == Places.FULL, shop_on(), Session.deck == Places.FULL, true, true, induction, nerve, ear, flare_on(), lamp_on(), badge_search, quick_fingers, long_burn, field_dressing, HostRules.doorway_shadow_on_by_arg() and Session.deck == Places.FULL and not _orientation_playtest, steady_gaze, throwing_arm,
		HostRules.nerve_passive_on_by_arg() and not _orientation_playtest,
		HostRules.annex_drag_on_by_arg() and not _orientation_playtest,
		playroom_tuned_on(), late_floors_on() and not _orientation_playtest, playroom_tuned_on(), Session.deck == Places.FULL, Session.deck == Places.FULL, late_floors_on() and not _orientation_playtest,
		late_floors_on() and not _orientation_playtest and not HostRules.ward_place_off_by_arg() and ward_place, reactor_place and late_floors_on() and not _orientation_playtest,
		late_floors_on() and not _orientation_playtest and HostRules.pressures_by_arg(),
		ward_call and late_floors_on() and not _orientation_playtest and Session.deck == Places.FULL and HostRules.ward_call_by_arg(),
		ward_web and late_floors_on() and not _orientation_playtest and Session.deck == Places.FULL and HostRules.ward_web_by_arg(),
		rigger_roam and late_floors_on() and not _orientation_playtest and Session.deck == Places.FULL and HostRules.rigger_roam_by_arg(),
		late_floors_on() and not _orientation_playtest and ward_layout,
		Session.deck == Places.FULL,
		playroom_tuned_on(), downs_on(), Session.deck == Places.FULL,
		Session.deck == Places.FULL and not _orientation_playtest,
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.deal_by_arg(),
		HostRules.split_on_by_arg() and Session.deck == Places.FULL and not _orientation_playtest,
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.economy_fix_by_arg(),
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.voice_by_arg(),
		late_floors_on() and not _orientation_playtest and ward_layout and HostRules.ward_lift_clear_by_arg(),
		late_floors_on() and not _orientation_playtest and ward_layout and (HostRules.ward_homes_by_arg() or TestSwitches.ward_homes),
		late_floors_on() and not _orientation_playtest and ward_layout and HostRules.ward_stairs_by_arg(),
		# DG0: the danger kinds (data/dangers.json "enabled", shipped empty, or the start argument dangers=).
		HostRules.dangers_by_arg() if Session.deck == Places.FULL and not _orientation_playtest else [],
		# RX3: the Reactor's seek fix, with the Reactor as a place (reactor_seek=0 switches it off).
		reactor_place and late_floors_on() and not _orientation_playtest and HostRules.reactor_seek_by_arg(),
		# PT4-LIFT: time to read the deal's card (deal_read=0 switches it off; only with the deal).
		HostRules.deal_read_by_arg(),
		# PT4: the Playroom's instrument, with the tuned Playroom (minder_instr=0 switches it off).
		playroom_tuned_on() and HostRules.minder_instr_by_arg(),
		# G1: the Recreation Room in the prison, with the full deck (recreation=0 switches it off; only with the day loop).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.recreation_by_arg(),
		# K1: the lift's terminal, only with the deal (terminal=0 switches it off).
		HostRules.terminal_by_arg(),
		# DOOR1: the bell soon after everyone is aboard (allaboard=0 switches it off).
		HostRules.all_aboard_by_arg(),
		# MOVE1: the hop's flag (leaps=0 switches it off); the live setting move.leaps (default 0) gates it again.
		HostRules.leaps_by_arg(),
		# T6C: the doors take time to close (doortime=0 switches it off).
		HostRules.door_time_by_arg(),
		# OC1: one Clinic floor per descent, with the full deck (clinic_once=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.clinic_once_by_arg(),
		# RC1: percentage stakes with the Recreation Room, the full deck (rec_pct=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.rec_pct_by_arg(),
		# RC1: each morning at the floor after the deepest finished, the full deck (resume_floors=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.resume_floors_by_arg(),
		# RC1: purchases into the buyer's cabinet, the full deck (shop_cabinet=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.shop_cabinet_by_arg(),
		# SK1: a second Clinic skeleton, the full deck (skeletons=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.skeletons_alone_by_arg(),
		# NF1: who has left the game is not counted, the full deck (gone_mark=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.gone_mark_by_arg(),
		# SK3: the Annex's second layout, the full deck (annex2=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.annex2_alone_by_arg(),
		# PY4: deeper always pays more, the full deck (deep_pay=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.deep_pay_by_arg(),
		# PY4: friends share the Annex's chase, the full deck (chase_share=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.chase_share_by_arg(),
		# BC1: required jobs, the Clinic's bed count, the full deck (assignments=0 switches them off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.assignments_by_arg(),
		# AV7C: the Rigger must be close before he grabs out of doors, the full deck (rigger_near=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.rigger_near_by_arg(),
		# NERVE3: Nerve comes back out of danger, wherever the bar is on (nerve_recovery=0 switches it off).
		HostRules.nerve_recovery_by_arg(),
		# DESK6: the Annex's second desk warms sooner for somebody alone, the full deck (solo_desk=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.solo_desk_by_arg(),
		# SN1: alone on the Annex being alone takes no Nerve, the full deck (solo_calm=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.solo_calm_by_arg(),
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.resident_bursts_by_arg(),
		# ALONE1: 10 s on the floor, not 30, where nobody can help, the full deck (alone_ring=0 switches it off).
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.alone_ring_by_arg(),
		Session.deck == Places.FULL and not _orientation_playtest and HostRules.garden_blackout_by_arg())
	# HS1: the hoist, wherever the Recreation Room is (hoist=0 takes it out).
	if HostRules.hoist_alone_by_arg():
		rules.add_hoist()
	# PZ2: the Annex's breakers, with the full deck (breakers=0 takes them out).
	if Session.deck == Places.FULL and not _orientation_playtest and HostRules.breakers_alone_by_arg():
		rules.add_breakers()
	# PZ3: the Arboretum's standpipes, with the full deck (standpipes=0 takes them out).
	if Session.deck == Places.FULL and not _orientation_playtest and HostRules.standpipes_alone_by_arg():
		rules.add_standpipes()
	# PZ4: the Hanging Ward's counterweight, with the full deck (counterweight=0 takes it out).
	if Session.deck == Places.FULL and not _orientation_playtest and HostRules.counterweight_alone_by_arg():
		rules.add_counterweight()
	# PZ5: the Playroom's playthings, with the full deck (playthings=0 takes them out).
	if Session.deck == Places.FULL and not _orientation_playtest and HostRules.playthings_alone_by_arg():
		rules.add_playthings()
	# RX4: the Reactor's stopped engine is solid, with the full deck (engine_solid=0 takes it out).
	if Session.deck == Places.FULL and not _orientation_playtest and HostRules.engine_solid_alone_by_arg():
		rules.add_engine_solid()
	# PAY2: what floors pay set right, with the full deck (fair_pay=0 takes it out).
	if Session.deck == Places.FULL and not _orientation_playtest and HostRules.fair_pay_alone_by_arg():
		rules.add_fair_pay()
	if _orientation_playtest:
		rules.enable_orientation()
	elif orientation_campaign and _playtest_depth < 0:
		rules.enable_orientation_prelude()
	# Method callables hold no reference to this object, so the pipes do not keep it alive.
	var roster: Array[String] = [ME]
	var host_link: Transport.Transport
	var human_link: Transport.Transport
	# DG0: a picked floor gets bots only when the room was opened with some (client/main.gd: the test channel only).
	# G1: the prison too (a second convict at a Recreation Room bay, for pictures), only with the room on.
	if _bot_count > 0 and (_playtest_depth < 0 or _playtest_depth > 0 or (_playtest_depth == 0 and HostRules.recreation_by_arg())):
		_bot_network = Transport.MemoryNetwork.new(run_seed)
		_bot_network.now = _vt
		host_link = _bot_network.connect_peer("host")
		human_link = _bot_network.connect_peer(ME)
		for i in _bot_count:
			var id := "bot-%d" % (i + 1)
			var peer := Client.new(_bot_network.connect_peer(id), "host", BOT_NAMES[i], _vt)
			_crew_bots.append(CrewBot.new(id, i, peer))
			roster.append(id)
	else:
		_host_pipe = Transport.Pipe.new("host", Callable(self, "_to_client"), Callable(self, "_to_client_all"))
		_client_pipe = Transport.Pipe.new(ME, Callable(self, "_from_client"), Callable(self, "_to_host"))
		host_link = _host_pipe
		human_link = _client_pipe
	if rules.terminal and not _record_read:
		_record_read = true
		contract_record = Contract.record_from_text(ProfileStore.read(record_path()))
	rules.terminal_record = contract_record
	var prepare := Callable(self, "_prepare_playtest_prison") if _playtest_depth == 0 else Callable(rules, "prepare")
	host = Host.new(host_link, run_seed, roster, _vt, prepare, Callable(rules, "step"), roster)
	if not solo_profile_path.is_empty():
		if _solo_profile.is_empty():
			var read := SaveSlip.read_local(ProfileStore.read(solo_profile_path))
			_solo_profile = read.fields if read.ok else SaveSlip.fresh(SaveSlip.new_player_number())
		host.state = Profiles.restore(host.state, ME, _solo_profile)
	# A trusted player gets no placement from the host at the start; send the start spot as one, as the
	# server's room does for its players, so the game takes its body from the same place either way.
	for p in host.state.players:
		if p.id in roster:
			host.place_player(p.id, p.body)
	if rules.late_floors:
		host.enable_late_floors(late_archive_path(run_seed))
	client = Client.new(human_link, "host", _name, _vt, Session.INTERP_DELAY, Session.INPUT_INTERVAL, _face)
	client.floor_deck = rules.deck
	client.garden_dense = host.state.garden_search
	client.orientation_prelude = host.state.orientation_resume != null
	orientation_paid = 0
	client.draw_in_dark = o
	for bot in _crew_bots:
		bot.peer.floor_deck = client.floor_deck
		bot.peer.garden_dense = client.garden_dense
		bot.peer.orientation_prelude = client.orientation_prelude
		bot.peer.draw_in_dark = o
	# Live settings: everything asked for is in force from the first tick.
	desk.run_started()
	host.on_tick = Callable(self, "_tune_tick")
	host.set_tuning(desk.in_force(), desk.rev)
	run_on = true
	status = "running"
	_update_local_people(true, my_ready, false)

func _to_client(to: String, data: String) -> void:
	if to == ME and _client_pipe != null:
		bytes_in += data.length()
		_client_pipe.push("host", data)

func _to_client_all(data: String) -> void:
	_to_client(ME, data)

func _from_client(_to: String, data: String) -> void:
	_to_host(data)

func _to_host(data: String) -> void:
	if _host_pipe != null:
		bytes_out += data.length()
		_host_pipe.push(ME, data)

func _close_run() -> void:
	if client != null and not client.ended:
		client.leave()
	for bot in _crew_bots:
		bot.peer.leave()
	if host != null:
		host.update(_vt)
		host.close()
	host = null
	client = null
	_crew_bots.clear()
	_bot_network = null
	run_on = false
	desk.run_ended()

func poll(now: float) -> void:
	if _last_real < 0.0:
		_last_real = now
	var dt := clampf(now - _last_real, 0.0, MAX_STEP) * maxf(0.0, time_scale)
	_vt += dt
	_last_real = now
	_now = _vt
	for note in desk.poll(now):
		_tune_apply(note)
	if host != null:
		var t0 := Time.get_ticks_usec()
		if _bot_network != null:
			_bot_network.now = _vt
			for bot in _crew_bots:
				# DG0R4 (test channel `standin` only): the Ward's walk model for a stand-in walking there.
				bot.stand_ward = host._ward_review if bot.stand_at != null and host._ward_review != null and host.ward_native() else null
				# RUN1: on the Ward every bot walks by the Ward's own model (net/local_crew_bot.gd ward).
				bot.ward = host._ward_review if host._ward_review != null and host.ward_native() else null
				bot.poll(host.state, _vt, dt, ME)
		host.update(_vt)
		warm_floor()
		host_us += Time.get_ticks_usec() - t0
	if client != null:
		client.receive(_vt)

## SM2: a floor's searchable pieces (Findables.spots_for: a pure function of the plan, the floor's seed and depth,
## kept per plan) are worked out the first time the rules fill the furniture, the tick the arrival doors open: on
## the Annex about 130 ms, one frozen frame as the crew steps out. Here, playing alone, they are worked out as soon
## as the host has the new plan (behind the shut doors, beside the floor's own build), with the very arguments the
## rules' first fill passes (Run._step_findables), so that fill finds them kept. Nothing the rules decide changes:
## the same function gives the same pieces; only when it runs moves. The dedicated server does not do this.
func warm_floor() -> void:
	if host == null:
		return
	var s: Run.RunState = host.state
	if s == null or s.plan == null or s.plan == _warmed_plan:
		return
	_warmed_plan = s.plan
	warm(s)

## SM2: warm_floor's work for one run state (tests/test_warm_floor.gd calls it on its own).
static func warm(s: Run.RunState) -> void:
	if Run.finds_here(s):
		Findables.spots_for(s.plan, s.plan.seed, s.depth, s.garden_search)

func frame(_now_real: float, local: Client.LocalFrame) -> Client.Frame:
	if client == null:
		return null
	return client.frame(_vt, local)

func leave() -> void:
	_close_run()
	status = "closed"
	close_code = 1000

## Test hook: moves the local player (the host takes a trusted body as it comes).
func place(body: Move.Body) -> void:
	if host != null:
		host.place_player(ME, body)

## RW1, test hook (client/main.gd `wardbring`, behind testport= only): a noise at `at` (feet), heard by the Ward at
## its next tick as a flare's burst is (net/host.gd test_ward_noise). Only this room, the player's own, has it: a
## network room has no such door. False with no Ward running.
func test_ward_noise(at: Vector3) -> bool:
	return host != null and host.test_ward_noise(at)

## DG0, test hooks (client/main.gd `dangerstate`, `standin`, behind testport= only): force danger record `id` into
## `state` at the next tick; stand the first crew bot still at `body` facing `yaw` (null: let it play again).
func test_danger_state(id: int, state: StringName) -> bool:
	return host != null and host.state != null and Host.Dangers.force_state(host.state, id, state)

## `walk`: the bot walks there from where it is at a walk (it is not put there). The stand-in's id, or "" when the
## room has no crew bot (start with bots=1).
func test_standin(body: Move.Body, yaw: float, walk := false) -> String:
	if _crew_bots.is_empty() or host == null:
		return ""
	var bot := _crew_bots[0]
	bot.stand_at = body
	bot.stand_yaw = yaw
	bot.stand_walk = walk
	# DG0R4: on the Hanging Ward the spot's feet are the Ward's footing (its walkway or floor), not the grid's.
	if body != null and host._ward_review != null and host.ward_native():
		var y: float = host._ward_review.footing.height_at(Vector2(body.x, body.z), host._ward_review.bridge_lowered)
		if is_finite(y):
			body = Move.Body.make(body.x, body.z, body.level, y)
		bot.stand_at = body
	if body == null:
		bot.stand_use = false
	elif not walk:
		host.place_player(bot.id, body)
	return bot.id

## DG0, test hook (`residentto`): stand the floor's resident at `body` (the Orderly or the Temp; on the Playroom the
## Minder, on the Arboretum the Groundskeeper). Its own rules carry on from there. False with no run.
## RUN1 (client/main.gd `crewfloor`, tools/play_run.mjs): each crew bot's id and its own client, read only.
func crew_peers() -> Dictionary:
	var out := {}
	for bot in _crew_bots:
		out[bot.id] = bot.peer
	return out

func test_resident_to(body: Move.Body) -> bool:
	if host == null or host.state == null:
		return false
	var s: Run.RunState = host.state
	if s.seek != null:
		var ss: Run.Seek.SeekState = (s.seek as Run.Seek.SeekState).copy()
		ss.minder = ss.minder.copy()
		ss.minder.body = body
		var ns := s.copy()
		ns.seek = ss
		host.state = ns
	elif s.garden != null:
		var g: Run.GardenFloor = (s.garden as Run.GardenFloor).copy()
		g.keeper = g.keeper.copy()
		g.keeper.body = body
		var ng := s.copy()
		ng.garden = g
		host.state = ng
	var o := host.state.orderly.copy()
	o.body = body
	host.replace_orderly(o)
	return true

## G1, test hook (client/main.gd `credits`, behind testport= only): the player's savings become `n` credits, so a look
## run's convict has something to stake in the Recreation Room. Only this room, the player's own, has it. False with no
## run.
func test_credits(n: int, who: String = ME) -> bool:
	if host == null or host.state == null or n < 0:
		return false
	var ns := host.state.copy()
	var wallets := ns.wallets.duplicate()
	var w: Variant = wallets.get(who)
	var fresh: Upgrades.UpgradeState = (w as Upgrades.UpgradeState).copy() if w != null else Upgrades.UpgradeState.make()
	fresh.credits = n
	wallets[who] = fresh
	ns.wallets = wallets
	host.state = ns
	return true

## T21b, TEST ONLY (client/main.gd `nerveset`, behind testport= only): the player's Nerve becomes `v`, and with
## `juice` a found carton goes into the first free slot, so a look run can picture the shaken state and the drink. Only
## this room, the player's own, has it. False with no run or with the nerve bar off.
func test_nerve(v: float, juice := false, who: String = ME) -> bool:
	if host == null or host.state == null or not Run.shows_nerve(host.state):
		return false
	var ns := host.state.copy()
	var r := ns.nerve_readings.duplicate()
	r[who] = clampf(v, 0.0, Run.Nerve.FULL)
	# NERVE3: a reading set by hand starts clear of nothing, like one after a fright.
	Run.nerve_struck(ns, who, float(r[who]) - Run.nerve_of(host.state, who))
	ns.nerve_readings = r
	if juice and ns.inventory:
		const Inventory = preload("res://sim/inventory.gd")
		var bags := ns.bags.duplicate()
		bags[who] = Inventory.add(Inventory.bag_of(ns.bags, who), "juice", 1, Run.inventory_limit(ns, who)).bag
		ns.bags = bags
	host.state = ns
	return true

## G2F, TEST ONLY (client/main.gd `recsecret`, behind testport= only): the house secret of this room, the player's
## own, becomes `secret`, so a look run can picture a chosen result (a secret found by a headless search). Answers what
## that search needs: {ok, night (the run's seed), day, next: {"<player>|<machine>": the next play number}}. A real
## room (net/host.gd, server/room.gd) has no such hook and never sends or logs its secret.
func test_rec_secret(secret: String) -> Dictionary:
	if host == null or host.state == null or host.state.recreation == null or secret.is_empty():
		return {"ok": false}
	var ns := host.state.copy()
	var r: Recreation.RecState = (ns.recreation as Recreation.RecState).copy()
	r.secret = secret
	ns.recreation = r
	host.state = ns
	var next := {}
	for key: String in r.counts:
		next[key] = int(r.counts[key]) + 1
	return {"ok": true, "night": ns.base_seed, "day": ns.day_index, "next": next}

## HS1, TEST ONLY (client/main.gd `hoistnext`, behind testport= only): the next haul of the hoist climbs or slips as
## asked, by giving the lowest riding play another seed, tried until its draw comes out so. {ok, notch (the haul's)}.
## Someone must have a stake down. A real room has no such hook.
func test_give(item: String) -> bool:
	if host == null or host.state == null or not host.state.inventory:
		return false
	const Bags = preload("res://sim/inventory.gd")
	var ns := host.state.copy()
	var id := ns.players[0].id
	var got := Bags.add(ns.bags.get(id, Bags.Bag.empty()), item, 1, 1)
	ns.bags[id] = got.bag
	host.state = ns
	return true

func test_hoist_next(climb: bool) -> Dictionary:
	if host == null or host.state == null or host.state.recreation == null:
		return {"ok": false}
	const Hoist = preload("res://sim/recreation/hoist.gd")
	var ns := host.state.copy()
	var r: Recreation.RecState = (ns.recreation as Recreation.RecState).copy()
	for p in r.plays:
		if StringName(p["machine"]) != &"hoist" or bool(p["done"]) or str(p["line"]) != "":
			continue
		var cfg := Recreation.cfg(&"hoist")
		var next := int((p["k"] as Dictionary).get("notch", 0)) + 1
		var row: Array = Hoist.notches(cfg)[next - 1]
		for i in 1000:
			var seed := "%s:look%d" % [str(p["seed"]), i]
			if (Recreation.Ask.draw("%s:%s" % [seed, Hoist._label(next)], 1, int(row[3])) > int(row[2])) == climb:
				p["seed"] = seed
				ns.recreation = r
				host.state = ns
				return {"ok": true, "notch": next}
	return {"ok": false}

## G1, test hook (`standin stake <n>`): the stand-in asks the host for a Recreation Room stake of n from where it
## stands (a second convict at a bay, for pictures). False with no stand-in.
func test_standin_stake(n: int, op := "stake") -> bool:
	if _crew_bots.is_empty() or _crew_bots[0].stand_at == null:
		return false
	_crew_bots[0].stand_op = op
	_crew_bots[0].stand_arg = n
	return true

## DG0, test hook (`standin use 0|1`): the stand-in holds F (or lets go). False with no stand-in.
func test_standin_use(on: bool) -> bool:
	if _crew_bots.is_empty() or _crew_bots[0].stand_at == null:
		return false
	_crew_bots[0].stand_use = on
	return true

# ---------------------------------------------------------------------------------------------
# Live settings: the player is the host, and the desk is this room's.

func is_host() -> bool:
	return true

func tune_set(id: StringName, value: float) -> bool:
	return _tune_result(desk.ask(id, value, _name, ME, _vt))

func tune_reset(id: StringName) -> bool:
	return _tune_result(desk.reset(id, _name, ME, _vt))

func tune_reset_all() -> bool:
	return _tune_result(desk.reset_all(_name, ME, _vt))

func _tune_result(res: Array) -> bool:
	if res[0] != &"":
		tune_refusals.append({"id": "", "why": String(res[0])})
		return true
	if not (res[1] as Dictionary).is_empty():
		_tune_apply(res[1])
	return true

func _tune_apply(note: Dictionary) -> void:
	_take_tune(desk.message(ME, note))
	if host != null:
		host.set_tuning(desk.in_force(), desk.rev, note)

## K3: where the solo record is kept: beside the solo save ("" with no save, so nothing is written).
func record_path() -> String:
	return "" if solo_profile_path.is_empty() else solo_profile_path.get_basename() + "-contracts.txt"

func _tune_tick(events: Array) -> void:
	var rec := Contract.record_after(host.state if host != null else null, contract_record)
	if rec != contract_record:
		contract_record = rec
		ProfileStore.store(record_path(), Contract.record_text(rec))
	if host != null and orientation_campaign:
		orientation_paid = host.state.orientation_paid
	if host != null and not solo_profile_path.is_empty():
		var changed := Profiles.changed(events)
		if changed.all or changed.ids.has(ME):
			var name_ := _name if SaveSlip._good_name(_name) else "player"
			_solo_profile = Profiles.collect(host.state, ME, _solo_profile, name_, changed.served)
			ProfileStore.store(solo_profile_path, SaveSlip.make(_solo_profile))
	if desk.on_events(events) and host != null:
		host.set_tuning(desk.in_force(), desk.rev)
		_take_tune(desk.message(ME))

func reactor_screening(operation: String, ticket := 0) -> bool:
	return host!=null and host.reactor_screening(ME,operation,ticket)
