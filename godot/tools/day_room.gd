# play_day's room (tools/play_day.mjs, through tools/day_server.gd): the home server's own room (server/room.gd,
# with days, the floor quota and the day quota's lock on as in the game), its resident parked for good so the
# check can play a day without being caught, and the crew's recording done by the check's hand (`earn`).
# Tests only.
#  - earn(n): as if the crew had recorded n credits here: the day's earned rises by n (sim/run.gd day_earned),
#    and this floor's quota is met (so the call works), as readings closing would make them.
#  - tape(n): as if the first player's instrument had closed a reading worth n credits onto their tape: the crew's
#    unbanked pay rises by n (the lift terminal's stakes are shares of it; K2's look). Nothing else changes.
#  - tune(id, v): the live setting `id` at `v` in the host's run from now on (K2's look: a shorter car call, so the
#    pictures of a second ride fit one window run). Nothing else changes.
#  - record(made, judged): the company's record of every contract on every place, crew band and cycle set to
#    `made` of `judged` (K2F's look: a picture of "COMPANY RECORD: MADE 7 OF 12."; 0 0 is no record). Kept by the
#    room for the next run and put into the run under way, so the next offer prints it. Nothing else changes.
#  - moveto(d): as if the host had chosen floor d on MOVE THE CREW (server/room.gd moveTo; K2L's look: the car after a
#    host's move during the terminal's halt). The room's own refusals apply. Nothing else changes.
#  - info(): the host's phase, tick, day block (net/host.gd day_block) and players.
#  - day_at(k): the host's day block at tick k, as it was then (not ok once the host has dropped that tick, or
#    for the tick earn() rewrote after its snapshot had gone out).
extends "res://server/room.gd"

const Day = preload("res://sim/day.gd")
const Instr = preload("res://sim/instrument.gd")
const TapeLib = preload("res://sim/tape.gd")
const Settings = preload("res://sim/settings.gd")

## Ticks whose stored state earn() rewrote after their snapshot had gone out: day_at() says so.
var acted := {}

func update(now: float) -> void:
	super.update(now)
	if host == null:
		return
	var o := host.state.orderly
	if not (o.mode == &"dormant" and is_inf(o.dormant_left)):
		var p := o.copy()
		p.mode = &"dormant"
		p.dormant_left = INF
		p.wind_up_target = null
		p.bend_target = null
		p.target_id = null
		p.path = []
		p.moving = false
		p.speed = 0.0
		host.replace_orderly(p)

func earn(n: float) -> Dictionary:
	if host == null:
		return {"ok": false, "error": "no run"}
	acted[host.tick] = true
	host.act(func(rs: Run.RunState) -> Run.RunStep:
		var x := rs.copy()
		x.day_earned += n
		if x.quota:
			x.floor_earned = maxf(x.floor_earned, float(x.floor_needed))
		var out := Run.RunStep.new()
		out.state = x
		return out)
	return {"ok": true, "earned": floori(host.state.day_earned), "quota": Run.day_quota_now(host.state), "lock": host.state.day_lock}

func tape(n: float) -> Dictionary:
	if host == null:
		return {"ok": false, "error": "no run"}
	acted[host.tick] = true
	host.act(func(rs: Run.RunState) -> Run.RunStep:
		var x := rs.copy()
		var c: Instr.CrewState = x.crew.copy()
		var m: Instr.CrewMember = c.members[0].copy()
		var r := TapeLib.Reading.new()
		r.id = "test-%d" % c.next_reading
		c.next_reading += 1
		r.player_id = m.id
		r.entity_id = "test"
		r.trait_name = &"stillness"
		r.value = n
		r.closed_at = x.t
		m.tape = TapeLib.add_reading(m.tape, r)
		c.members[0] = m
		x.crew = c
		var out := Run.RunStep.new()
		out.state = x
		return out)
	return {"ok": true, "pot": Run.terminal_pot(host.state) if host.state.terminal != null else -1}

func tune(id: String, v: float) -> Dictionary:
	if host == null or not Settings.has(StringName(id)):
		return {"ok": false, "error": "no run or no such setting"}
	acted[host.tick] = true
	host.act(func(rs: Run.RunState) -> Run.RunStep:
		var x := rs.copy()
		var given := {}
		if x.tuning != null:
			given = x.tuning.values.duplicate()
		given[StringName(id)] = v
		x.tuning = Settings.make(given)
		var out := Run.RunStep.new()
		out.state = x
		return out)
	return {"ok": true, id: v}

## A record with every contract kind on every place, crew band and cycle at `made` of `judged` (empty for 0 judged).
static func even_record(made: int, judged: int) -> Dictionary:
	var out := {}
	if judged <= 0:
		return out
	for place: StringName in Contract.PLACES:
		for k: StringName in Contract.KINDS:
			for n: int in [1, 2, 3, 5]:
				for depth: int in [2, 9, 16]:
					out[Contract.record_key(place, k, n, depth)] = [clampi(made, 0, judged), judged]
	return out

func record(made: int, judged: int) -> Dictionary:
	var rec := even_record(made, judged)
	contract_record = rec
	if host != null and host.state.terminal != null:
		acted[host.tick] = true
		host.act(func(rs: Run.RunState) -> Run.RunStep:
			var x := rs.copy()
			var ts: Contract.TerminalState = x.terminal.copy()
			ts.record = rec
			x.terminal = ts
			var out := Run.RunStep.new()
			out.state = x
			return out)
	return {"ok": true, "keys": rec.size(), "run": host != null}

func info() -> Dictionary:
	if host == null:
		return {"run": false}
	var st := host.state
	var players: Array = []
	for p in st.players:
		players.append({"id": p.id, "name": str(people.get(p.id, "")), "status": String(p.status), "aboard": p.aboard, "side": String(p.side) if p.side != null else ""})
	# OC1's look: where the floor's Orderlies stand ([x, z, level], the second null when there is none).
	var o1: Variant = [st.orderly.body.x, st.orderly.body.z, st.orderly.body.level] if st.orderly != null and st.orderly.body != null else null
	var o2: Variant = [st.orderly2.body.x, st.orderly2.body.z, st.orderly2.body.level] if st.orderly2 != null and st.orderly2.body != null else null
	return {"run": true, "phase": String(st.phase), "depth": st.depth, "tick": host.tick, "lock": st.day_lock,
		"day": Protocol.plain(Host.day_block(st)) if st.days else null, "players": players, "dayIndex": st.day_index,
		"place": String(st.plan.place) if st.plan != null else "", "o1": o1, "o2": o2}

func day_at(k: int) -> Dictionary:
	if host == null:
		return {"ok": false}
	if acted.has(k):
		return {"ok": false, "tick": k, "acted": true}
	var hs := host.state_at(k)
	if hs == null or not hs.days:
		return {"ok": false, "tick": k}
	return {"ok": true, "tick": k, "day": Protocol.plain(Host.day_block(hs))}

func moveto(d: int) -> Dictionary:
	if host == null:
		return {"ok": false, "error": "no run"}
	if not host_move or not move_destinations().has(d):
		return {"ok": false, "error": "refused", "to": move_destinations()}
	var why: String = host.move_crew(d, _tune_name(_settings_host_id()))
	return {"ok": why == "", "why": why}
