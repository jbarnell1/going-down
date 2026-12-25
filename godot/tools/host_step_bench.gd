# The host's step alone, with pretend players (tests/host_texts.gd): how long it takes by floor and crew, and how long it
# would take with the messages written the old way, measured on the same step of the same run, one after the other.
#
#   godot --headless --path godot --script res://tools/host_step_bench.gd -- flare=1 lamp=1 lens_lock=1 hoist=1 breakers=1
#       standpipes=1 playthings=1 skeletons=1 annex2=1 engine_solid=1 counterweight=1 floors=3,5,7,8,0 crews=1,4,8 seconds=6
#   (the switches are the home server's: server/run-on-host.sh)
#
# floors   the floor a run starts on (0 the prison); seconds of play for each floor and crew; seed; from: the first seconds
#          of a run left out of the averages (they are in "worst single steps")
# settled=1  the Ward's climbing graph, which the host builds a slice a step in a run's first minute, is built before the clock
#          starts: what a step costs from the second minute on
# Every step's messages are also compared with the old way's: a difference is printed and the exit code is 1.
extends SceneTree

const Texts = preload("res://tests/host_texts.gd")

func _initialize() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv := x.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var steps := int(float(a.get("seconds", "6")) * 20.0)
	var skip := int(float(a.get("from", "1")) * 20.0)
	var bad := 0
	var all_old := 0
	var all_new := 0
	print("ms a step: average / the worst tenth's average / the worst one. OLD is the same steps with the messages written the old way.")
	for f in str(a.get("floors", "3,5,7,8,0")).split(","):
		for c in str(a.get("crews", "1,4,8")).split(","):
			var g := Texts.Crew.new(str(a.get("seed", "bench")), int(c), int(f))
			if a.has("settled"):
				g.host()._advance_roam_build(true)
				# SPD2: today's graph, then the next day's.
				g.host()._prebuild_roam()
				g.host()._advance_roam_build(true)
			var now: Array[int] = []
			var old: Array[int] = []
			var send: Array[int] = []
			var send0: Array[int] = []
			var worst: Array = []
			var chars := 0
			for i in steps + skip:
				var before := g.host().tick
				# The players' own talking is not the host's: it is made before the clock starts.
				g.now += Texts.DT
				for p in g.players:
					g._speak(p)
				var t0 := Time.get_ticks_usec()
				g.room.update(g.now)
				var us := Time.get_ticks_usec() - t0
				if g.host() == null:
					break
				if g.host().tick != before + 1:
					continue
				var o0 := 0
				var o1 := 0
				var texts := {}
				# In turns, so that neither is always the one that finds the memory warm.
				if i % 2 == 0:
					o1 = g.send_again()[1]
				t0 = Time.get_ticks_usec()
				texts = Texts.old_send(g.host(), g.host().host_time(g.now))
				o0 = Time.get_ticks_usec() - t0
				if i % 2 == 1:
					o1 = g.send_again()[1]
				for id: String in texts:
					chars = maxi(chars, str(texts[id]).length())
					if g.door.snaps.get(id, "") != texts[id]:
						bad += 1
						if bad <= 5:
							print("NOT THE SAME: floor %s crew %s step %d player %s" % [f, c, i, id])
				var was := us - o1 + o0
				worst.append([us, was, "%.1f s, %s" % [g.host().state.t, g.host().state.phase], o1])
				if i < skip:
					continue
				now.append(us)
				old.append(was)
				send.append(o1)
				send0.append(o0)
			worst.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var w := PackedStringArray()
			for r: Array in worst.slice(0, 3):
				w.append("%.0f (old %.0f; writing %.0f) at %s" % [r[0] / 1000.0, r[1] / 1000.0, r[3] / 1000.0, r[2]])
			all_old += _sum(old)
			all_new += _sum(now)
			print("floor %s crew %s: OLD %s   NOW %s   = %.0f %%   (writing the messages: %.2f, now %.2f; %d characters)" % [f, c, _line(old), _line(now),
				100.0 * _sum(now) / maxi(1, _sum(old)), _sum(send0) / 1000.0 / send0.size(), _sum(send) / 1000.0 / send.size(), chars])
			print("    worst single steps: ", "; ".join(w))
			g.close()
	print("host step bench: now %.0f %% of the old, %d texts differ" % [100.0 * all_new / maxi(1, all_old), bad])
	quit(0 if bad == 0 else 1)

func _sum(v: Array[int]) -> int:
	return v.reduce(func(x: int, y: int) -> int: return x + y, 0)

func _line(v: Array[int]) -> String:
	var s: Array[int] = v.duplicate()
	s.sort()
	var tenth: Array[int] = s.slice(s.size() - maxi(1, s.size() / 10))
	return "%.1f / %.1f / %.0f" % [_sum(s) / 1000.0 / s.size(), _sum(tenth) / 1000.0 / tenth.size(), s[-1] / 1000.0]
