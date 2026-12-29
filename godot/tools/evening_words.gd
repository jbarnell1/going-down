# EV1: everything written on the screen and said by the voice on one run through all the floors with every required job, played alone in
# the real game scene (client/main.gd, headless, no window, no sound) by the bot of tests/evening_bench.gd. The clock is the
# game's own film clock, moved on by hand, so an evening takes minutes.
#
#   godot --headless --path godot --script res://tools/evening_words.gd -- <the home server's switches> [seed=words] [floors=7]
#       [minutes=60] [out=C:/.../words.jsonl] [safe=1] [start=7: that floor first, by the room's floor picker]
#
# safe=1: the player is put back on their feet when caught, so that the run gets to the last floor (what is written and said at
# the catch is still in the list); see _help. out: one line for each text: {from, to, place, depth, phase, what, text}; numbers in a text do
# not make a new one (a clock running down is one text). what: the part of the screen, or "voice" (the caption, with its moment).
extends SceneTree

const Bench = preload("res://tests/evening_bench.gd")
const Whole = Bench.Whole
const Host = Bench.Host
const Run = Bench.Run
const Places = Bench.Places
const Session = Bench.Session
const Entity = Bench.Entity
const GameScene = preload("res://main.tscn")
const DT := 0.05

class Words extends Bench.Evening:
	var game: Node = null
	var safe := false
	var open := {}
	var texts: Array[Dictionary] = []
	var _said := 0
	var _took := 0.0
	var _help_key := ""
	var _since := 0.0
	var _paid_at := 0.0
	var _door_at := 0.0
	var out := ""
	var _down_at := 0.0
	var _digits := RegEx.create_from_string("[0-9][0-9.,:]*")

	func begin() -> void:
		Session.deck = Places.FULL
		game = GameScene.instantiate()
		game.automated = true
		(Engine.get_main_loop() as SceneTree).root.add_child(game)
		game.set_process(false)
		game.seed = seed
		game.announcer.fake = true
		game.announcer.fake_beats = true
		game._film_fps = 20.0
		game._film_t = 1.0
		game._film_from = 0.0
		game.t_move = [0.0, 0.0, false, false]
		game._play_alone()
		if from_floor > 0:
			game.link.rc.start_playtest(from_floor)
		else:
			game.link.rc.set_ready(true)
		for _i in 400:
			_frame()
			if host() != null:
				break
		bots.append(Bench.Player.new(self, Bench.Link.new(), "me", 0))

	func host() -> Host:
		return game.link.rc.host if game.link != null else null

	func _frame() -> void:
		game._film_t += DT
		game.announcer.clock_ms = game._ticks()
		game._frame(DT)

	func step() -> bool:
		now += DT
		ticks += 1
		var s := state()
		_screens(s)
		Bench.CB._solids = Run.solids_in(s) if ward() == null and s.phase != &"riding" else null
		Bench.CB._open = Run.doors_open(s)
		var b: Bench.Player = bots[0]
		var p := row("me")
		var paying := s.phase in [&"unloading", &"away"] and not Run.at_home(s) and s.station == null and not Run.quota_reached(s)
		game.t_use = false
		game.t_hold = false
		game.t_raise = false
		game.t_peek = null
		if paying and p.status == &"ok" and ward() != null:
			_pay_ward(s)
		elif paying and p.status == &"ok":
			_pay(s)
		else:
			_send_bot(s, b, p, b.think())
		_frame()
		if safe and row("me").status == &"down" and now - _down_at > 12.0:
			# Long enough to read what is written; then as at the end of a friend's help (sim/run.gd _step_downs), but by the lift, and the Temp stands off for a minute.
			var st := state().copy()
			st.down = st.down.duplicate()
			st.down.erase("me")
			for k in st.players.size():
				if st.players[k].id == "me":
					var q := st.players[k].copy()
					q.status = &"ok"
					q.side = null
					st.players[k] = q
					Run._seek_heal(st, q)
			if st.orderly != null and st.orderly.mode == &"bending":
				st.orderly = Entity.stand_off(st.orderly, 60.0)
			if st.orderly2 != null and st.orderly2.mode == &"bending":
				st.orderly2 = Entity.stand_off(st.orderly2, 60.0)
			if ward() == null and not Run.at_home(st):
				var by := Run.car_body(st.car, -1.2, 0.0)
				by.level = st.car.level
				host()._place("me", by, st.depth, st)
				game.link.body = by
				b.body = by
				for q in st.players:
					q.body = by
			host().state = st
		if row("me").status == &"ok":
			_down_at = now
		if safe:
			_help(state())
		_watch()
		_read()
		if show_every > 0.0 and now >= watch_from and fmod(now, show_every) < DT and not Run.at_home(state()):
			_trace(state())
		return ended == ""

	## safe=1: no floor holds the run up. After 4 minutes the pay is brought to a point below the need (the bot records the rest, so
	## that what is written then is written), 90 s later to the whole of it; 5 minutes after the pay the job is signed off, and after 12 s of open doors the bot is put into the car. Each help is printed.
	func _help(s: Run.RunState) -> void:
		if s.phase != &"boarding":
			_door_at = now
		elif now - _door_at > 12.0 and not Run.at_home(s) and not Run.in_car(s.car, row("me").body):
			# Nobody is left on the floor.
			var seat := Run.car_body(s.car, 0.8, 0.0)
			seat.level = s.car.level
			host()._place("me", seat, s.depth, s)
			game.link.body = seat
			bots[0].body = seat
			note("HELPED: into the car on floor %d" % s.depth)
			_door_at = now
		var key := "%d/%d" % [s.day_index, s.depth]
		if key != _help_key or s.phase != &"away":
			_help_key = key
			_since = now
			return
		if not Run.quota_reached(s):
			if now - _since > 330.0:
				var full := s.copy()
				full.floor_earned = full.floor_needed
				host().state = full
				note("HELPED: the last point on floor %d" % s.depth)
			elif now - _since > 240.0 and s.floor_earned < s.floor_needed - 1.5:
				var st := s.copy()
				st.floor_earned = st.floor_needed - 1.0
				host().state = st
				note("HELPED: pay on floor %d" % s.depth)
			_paid_at = now
		elif Run.job_missing(s) and now - _paid_at > 300.0:
			Bench.Worker.sign_off(s)
			note("HELPED: job on floor %d" % s.depth)
			_paid_at = now

	func _send_bot(s: Run.RunState, b: Bench.Player, p: Run.RunPlayer, inp: Dictionary) -> void:
		var hp: Host.HostPlayer = host()._players["me"]
		if hp.body == null:
			return
		var i := Run.PlayerInput.make("me", _walked(s, b, p, hp), 1.65, b.yaw, b.pitch, 90.0, 70.0)
		i.raised = b.raised
		i.hold_doors = inp.get("hold") == true
		i.use = inp.get("use") == true
		i.peek = inp.get("peek") == true
		i.call = inp.get("call") == true and p.status == &"ok"
		i.hide_use = inp.get("hide") == true
		i.hide_fast = inp.get("hideFast") == true
		i.emote_sound = whistle.get("me", false)
		whistle["me"] = false
		i.gait = b.gait
		_hand_in(b, i, false)
		# A press can be lost among the game's own; the workers press once and keep the key down: let go and press again.
		if b.worker != null and b.worker.use:
			for r: Dictionary in s.dangers.records if s.dangers != null else []:
				if str(r["k"].get("hold")).contains('"me"'):
					_took = now
			if now - _took > 1.0:
				_took = now
				b.worker.use = false
		else:
			_took = now
		if inp.has("invOp"):
			hp.inv_pending = [StringName(str(inp["invOp"])), inp.get("invArg")]

	## Where the bot stands and looks goes to the game's own link; the keys straight to the host, as the link would send them.
	func _hand_in(b: Bench.Player, i: Run.PlayerInput, _shout: bool) -> void:
		var hp: Host.HostPlayer = host()._players["me"]
		b.body = i.body
		b.yaw = i.yaw
		b.pitch = i.pitch
		if not b.held():
			game.link.body = i.body
		game.yaw = i.yaw
		game.pitch = i.pitch
		game.t_raise = i.raised == true
		game.t_use = i.use == true
		game.t_hold = i.hold_doors == true
		game.t_peek = i.peek == true
		hp.call_pending = i.call == true
		hp.hide_pending = i.hide_use == true
		hp.hide_fast = i.hide_fast == true
		hp.emote_pending = i.emote_sound == true

	## What is on the screen now, part by part.
	func _read() -> void:
		var hud: Node = game.hud
		var on := {}
		for row_text: String in hud.visible_lines(game._ticks()):
			if row_text != "" and row_text != "PLAY >" and row_text != "SP":
				_put(on, "corner", row_text)
		_put(on, "cross", hud.prompt)
		if hud.prompt == "":
			_put(on, "cross", hud.seek_note)
		for part: String in ["big_note", "center_note", "count_text", "party_note", "note", "watch_note", "stand_line", "down_head", "down_line", "down_line2"]:
			_put(on, part, str(hud.get(part)))
		if hud.out_on:
			for l: Variant in hud.out_lines:
				_put(on, "out", str(l["text"]) if l is Dictionary else str(l))
		for l: Dictionary in hud.end_lines:
			_put(on, "end", str(l["text"]))
		if game.lift != null:
			_put(on, "lift", str(game.lift.quota_text))
			for l: Variant in game.lift.notice_lines:
				_put(on, "lift notice", str(l))
		_put(on, "voice", str(hud.subtitle))
		var s := state()
		for key: String in on:
			if not open.has(key):
				open[key] = {"from": snappedf(now, 0.1), "to": 0.0, "place": String(place()), "depth": s.depth, "day": s.day_index, "phase": String(s.phase), "what": on[key][0], "text": on[key][1]}
				texts.append(open[key])
			open[key]["to"] = snappedf(now, 0.1)
		for key: String in open.keys():
			if not on.has(key):
				open.erase(key)
		while _said < game.announcer.history.size():
			var h: Dictionary = game.announcer.history[_said]
			_said += 1
			texts.append({"from": snappedf(now, 0.1), "to": snappedf(now, 0.1), "place": String(place()), "depth": s.depth, "day": s.day_index, "phase": String(s.phase), "what": "moment", "text": "%s (%s)" % [h.id, h.moment]})

	func _put(on: Dictionary, part: String, text: String) -> void:
		if text.strip_edges() != "":
			on[part + ":" + _digits.sub(text, "#", true)] = [part, text]

	func save() -> void:
		if out == "":
			return
		var f := FileAccess.open(out, FileAccess.WRITE)
		for l in texts:
			f.store_line(JSON.stringify(l))
		f.close()

	func play_all() -> void:
		while step():
			if ticks % 6000 == 0:
				save()
				print("  %.0f s, day %d floor %d %s" % [now, state().day_index, state().depth, state().phase])
		game.free()
		for b in bots:
			b.g = null
		bots.clear()

func _initialize() -> void:
	# The scene's _ready runs only once the tree is running.
	await process_frame
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv := x.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := Words.new(str(a.get("seed", "words")), 1, false, true)
	g.floors_most = int(a.get("floors", "7"))
	g.minutes = float(a.get("minutes", "60"))
	g.safe = a.has("safe")
	g.from_floor = int(a.get("start", "-1"))
	g.out = str(a.get("out", ""))
	g.verbose = true
	g.show_every = float(a.get("trace", "0"))
	g.watch_from = float(a.get("trace_from", "0"))
	g.begin()
	g.play_all()
	print("%d floors, %.1f min, %s, %d texts" % [g.rows.size(), g.on_floors / 60.0, g.ended, g.texts.size()])
	for r in g.rows:
		print("   ", JSON.stringify(r))
	g.save()
	quit(0)
