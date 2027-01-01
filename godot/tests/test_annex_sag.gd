# TL1: the Annex's light sags with the Temp's stapler (client/annex_sag.gd, client/temp_view.gd host_clicks), and the click
# itself comes from the host:
#   1. WHEN: which clicks make a dip follows from their host times alone; no two within half a second; one who joined late
#      agrees with the rest as soon as it can know; a chase still dips more than once a second;
#   2. a real host and real clients at 30, 60 and 144 frames a second, one of them joining late, alone and as a crew, on
#      both layouts: every click at the host's time, once, and at one host time the same light on every screen;
#   3. WHERE, on both layouts: only in the open space the click is in, with an open line, near it, without a step in open
#      floor; nothing on a panel, a wall or a floor past a wall, a door or its glass;
#   4. never out of the click's hearing, nor before a floor's first staple sounds;
#   5. clicks that come late in a bunch: no burst; the lamps out: no dip, and none left when they come back;
#   6. a look that holds him: steady within a dip's length, and the drawn hand does not move;
#   7. false sights, other residents and other events never move the light; with him gone the floor is as it was built.
extends RefCounted

const T = preload("res://tests/t.gd")
const Sag = preload("res://client/annex_sag.gd")
const View = preload("res://client/temp_view.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")
const Floor = preload("res://sim/floor.gd")
const Sight = preload("res://sim/sight.gd")
const Places = preload("res://sim/places.gd")
const Transport = preload("res://net/transport.gd")
const Host = preload("res://net/host.gd")
const Client = preload("res://net/client.gd")
const Session = preload("res://net/session.gd")
const HostRules = preload("res://net/host_rules.gd")

const S := 2.0
## The clicks a late joiner of the made-up runs has at least: at 0.3 s each they reach well past the time it needs to agree.
const AFTER := 30
const GLOW_CODE := "res://client/annex_glow.gdshader"

static func _level_of(fp: Floor.FloorPlan) -> Level:
	var level := Level.new()
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return level

static func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root

static func _dips(times: Array[float], from: int, known: float) -> Array[float]:
	var out: Array[float] = []
	for i in range(from, times.size()):
		if Sag.makes_dip(times, i, known):
			out.append(times[i])
	return out

# --- 1. when --------------------------------------------------------------------------------------------------------

func test_which_clicks_dip_follows_from_their_host_times(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var near := INF
	var joined := 0
	var wrong := 0
	var missed := 0
	var least := 1 << 30
	for run in (40 if t.quick else 200):
		var times: Array[float] = []
		var at := rng.randf_range(0.0, 9.0)
		# A slow run is played on until there are enough clicks to join at and enough after it: at a minute some have only 13.
		while at < 60.0 or times.size() < 2 * AFTER:
			# Paces from a creep to the fastest chase, and stands between them, on the host's ticks.
			var gap := [0.30, 0.35, 0.45, 0.60, 0.95, 4.0][rng.randi() % 6] as float
			for k in rng.randi_range(1, 14):
				at = snappedf(at + gap + 0.05 * rng.randi_range(0, 1), 0.05)
				times.append(at)
		var all := _dips(times, 0, -INF)
		for i in range(1, all.size()):
			near = minf(near, all[i] - all[i - 1])
		# Whoever joins with click `first` knows every click from there on, and none before.
		var first := rng.randi_range(1, times.size() - AFTER)
		var late := _dips(times.slice(first), 0, times[first])
		var from := times[first] + Sag.ROUND_S + 2.0 * Sag.GAP_S
		for x in late:
			wrong += 0 if x in all else 1
		var theirs := all.filter(func(x: float) -> bool: return x > from)
		missed += theirs.filter(func(x: float) -> bool: return not x in late).size()
		least = mini(least, theirs.size())
		joined += late.size()
	t.check(near >= Sag.GAP_S - 1e-6, "never two dips within half a second (nearest %.3f s)" % near)
	t.check(wrong == 0 and joined > 400, "one who joined late never has a dip the others have not (%d of %d)" % [wrong, joined])
	t.check(missed == 0, "and after %.0f s has them all (%d missed)" % [Sag.ROUND_S + 2.0 * Sag.GAP_S, missed])
	t.check(least >= 5, "in every run there were dips left to compare by then (at least %d)" % least)
	# He chases: a click every 0.3 s. Counting every other click from one's own first would swap the two halves.
	var chase: Array[float] = []
	for i in 200:
		chase.append(snappedf(100.0 + i * 0.3077, 0.05))
	var dips := _dips(chase, 0, -INF)
	var rate := dips.size() / (chase[-1] - chase[0])
	var pause := chase[-1] - (dips[-1] if not dips.is_empty() else chase[0])
	for i in range(1, dips.size()):
		pause = maxf(pause, dips[i] - dips[i - 1])
	t.check(rate > 1.2 and rate <= 2.0 and pause < 1.5, "in a chase %.2f dips a second, to its end (longest pause %.2f s)" % [rate, pause])
	for off in 6:
		var part := _dips(chase.slice(off), 60, chase[off])
		t.eq(part, dips.filter(func(x: float) -> bool: return x >= chase[off + 60]), "joined %d clicks later: the same dips" % off)
	var deepest := 0.0
	var step := 0.0
	for i in 400:
		var d := Sag.depth(i * 0.001)
		deepest = maxf(deepest, d)
		step = maxf(step, absf(Sag.depth((i + 1) * 0.001) - d))
	t.check(deepest > 0.999 and step < 0.025 and Sag.depth(0.0) == 0.0 and Sag.depth(Sag.LENGTH_S) == 0.0, "one dip: down and back without an edge (%.4f in a thousandth of a second)" % step)
	var back := Sag.FALL_S
	while Sag.depth(back) > 0.5:
		back += 0.001
	t.check(back > Sag.FALL_S * 3.5 and Sag.LENGTH_S - Sag.FALL_S >= 0.45, "it falls fast and comes back slowly (half back after %.2f s)" % (back - Sag.FALL_S))
	var short := Sag.LENGTH_S - View.FIRST_LEAD
	t.check(short > Sag.FALL_S * 4.0 and Sag.depth(short - 0.001, short) < 0.001 and Sag.depth(short, short) == 0.0, "a floor's first is as much shorter as it is late")
	t.check(Sag.depth(Sag.GAP_S) < 0.02 and Sag.LENGTH_S < Sag.GAP_S + 0.03 and View.CLICK_STALE_S < View.CLICK_STEP / 3.9, "a dip is over before the next begins, and two clicks cannot be owed at once")

## The game itself hands the host's clicks over, before the pose of the same frame: without that line he makes no sound.
func test_the_game_hands_the_clicks_over(t: T) -> void:
	var main := FileAccess.get_file_as_string("res://client/main.gd")
	var clicks := main.find(".host_clicks(link.client())")
	var pose := main.find("orderly.call(&\"show_pose\"")
	t.check(clicks >= 0 and pose > clicks and pose - clicks < 300, "main.gd: the clicks, then the pose (%d, %d)" % [clicks, pose])

# --- 2. a real host -------------------------------------------------------------------------------------------------

## Plays `secs` seconds of a floor with him awake, and what each client heard and showed.
func _play(seed: String, crew: int, deck: Array[StringName], secs: float) -> Dictionary:
	var keep := Session.deck
	Session.deck = deck
	var net := Transport.MemoryNetwork.new(seed + ":net")
	var ids: Array[String] = []
	for i in crew:
		ids.append("p%d" % i)
	var rules := HostRules.new(true, 3, deck)
	rules.lonely = true
	var prep := func(s: Run.RunState) -> Run.RunState:
		var o := rules.prepare(s).copy()
		var steps := Floor.distances_from(o.plan, o.plan.landing)
		var ps: Array[Run.RunPlayer] = []
		for i in o.players.size():
			var pl := o.players[i].copy()
			for j in steps.size():
				var p := Floor.pos_from_index(o.plan, j)
				if steps[j] == 9 + 4 * i and p.level == o.plan.landing.level:
					pl.body = Move.body_at_cell(o.plan, p)
					break
			pl.aboard = false
			ps.append(pl)
		o.players = ps
		o.phase = &"away"
		var e := o.orderly.copy()
		e.mode = &"hunting"
		o.orderly = e
		return o
	var host := Host.new(net.connect_peer("host"), seed, ids, 0.0, prep, rules.step)
	var level := _level_of(host.state.plan)
	var ms: Array[Dictionary] = []
	for row: Array in [["p0", 60.0, 0.0, 0.01], ["p1", 30.0, 0.0, 0.09], ["p2", 144.0, 0.0, 0.04], ["late", 48.0, 12.3, 0.03]]:
		if row[0] == "late" or row[0] in ids:
			ms.append({"id": row[0], "fps": row[1], "from": row[2], "lag": row[3], "client": null, "view": null, "next": 0.0, "body": null,
				"heard": [], "light": [], "fields": {}})
	var g := 0.0
	while g < secs:
		var next := host.next_tick_at()
		for m in ms:
			next = minf(next, maxf(m["next"], m["from"]))
		var d: Variant = net.next_delivery()
		if d != null:
			next = minf(next, d)
		g = maxf(g, next)
		net.now = g
		host.update(g)
		for m in ms:
			if g < m["from"]:
				continue
			if m["client"] == null:
				var peer := net.connect_peer(m["id"])
				for pair: Array in [["host", m["id"]], [m["id"], "host"]]:
					net.set_link(pair[0], pair[1], Transport.LinkConfig.make(m["lag"], 0.02, 0.0, 0.0, 0.0, 0.0))
				m["client"] = Client.new(peer, "host", m["id"], g)
				var v := View.new()
				v.set_floor(host.state.plan, level)
				_root().add_child(v)
				m["view"] = v
			var c: Client = m["client"]
			c.receive(g)
			if m["next"] > g + 1e-9:
				continue
			m["next"] = g + 1.0 / float(m["fps"])
			var lf := Client.LocalFrame.new()
			lf.body = m["body"] if m["body"] != null else host.state.players[0].body
			lf.eye = 1.65
			lf.pitch = 1.4
			lf.h_fov_deg = 90.0
			lf.v_fov_deg = 70.0
			var f := c.frame(g, lf)
			if f.render_time < 0.0:
				continue
			if f.placed != null:
				m["body"] = f.placed
			var v2: TempView = m["view"]
			var had := v2.clicks.size()
			var dipped := v2._sag.begun.size()
			v2.host_clicks(c)
			v2.show_pose(f.orderly, false)
			for k in v2.clicks.size() - had:
				m["heard"].append(f.render_time)
			if v2._sag.begun.size() > dipped:
				m["fields"][v2._sag.begun[-1]] = v2._sag.field.get_data()
			m["light"].append([f.render_time, v2._sag.amount])
	var said: Array[float] = []
	for e: Variant in host.event_log:
		if e.e.get("type") == "click":
			said.append(float(e.e["t"]))
	for m in ms:
		m["begun"] = (m["view"] as TempView)._sag.begun.duplicate()
		m["view"].free()
		m.erase("view")
		m["last"] = m["light"][-1][0]
		m["client"] = null
	level.free()
	Session.deck = keep
	return {"said": said, "ms": ms, "place": str(host.state.plan.place), "layout": str(host.state.plan.skeleton) if host.state.plan.get("skeleton") != null else ""}

func test_every_screen_hears_and_shows_the_hosts_click(t: T) -> void:
	var both := Places.with_annex2(Places.FULL)
	var layouts := {}
	for row: Array in [["tl1-a", 3, Places.FULL], ["tl1-b", 1, Places.FULL], ["tl1-c", 3, both], ["tl1-d", 1, both], ["tl1-e", 3, both]]:
		var got := _play(row[0], row[1], row[2], 24.0 if t.quick else 60.0)
		var said: Array[float] = got["said"]
		var name := "%s, %d in the crew" % [row[0], row[1]]
		layouts[got["layout"]] = true
		t.check(got["place"] == "annex" and said.size() >= 5, "%s: the Annex, and he clicks (%d)" % [name, said.size()])
		var a: Dictionary = got["ms"][0]
		var dips := _dips(said, 0, -INF)
		for m: Dictionary in got["ms"]:
			var who := "%s, %s at %.0f frames" % [name, m["id"], m["fps"]]
			var due := said.filter(func(x: float) -> bool: return x <= m["last"] and x > m["light"][0][0])
			t.eq(m["heard"].size(), due.size(), who + ": every click once")
			var worst := 0.0
			for i in mini(due.size(), m["heard"].size()):
				worst = maxf(worst, absf(m["heard"][i] - due[i]))
			t.check(worst <= 1.0 / m["fps"] + 0.012, "%s: at the host's own time, to a frame (%.3f s)" % [who, worst])
			# The same light at the same host time: what the host's clicks say it must be, to the frame drawn.
			var knows: float = -INF if m["id"] != "late" else m["light"][0][0] + Sag.ROUND_S + 2.0 * Sag.GAP_S + 4.0
			var off := 0.0
			var seen := 0.0
			for x: Array in m["light"]:
				if x[0] < knows:
					continue
				var want := 0.0
				for b in dips:
					want = maxf(want, Sag.depth(x[0] - b - Sag.AFTER_S))
				off = maxf(off, absf(want - x[1]))
				seen = maxf(seen, x[1])
			t.check(off < 1e-3, "%s: at every host time it drew, the light every other screen has then (off by %.4f)" % [who, off])
			t.check(seen > 0.5 or dips.filter(func(x: float) -> bool: return x > knows and x < m["last"] - 0.3).is_empty(), who + ": and it does sag")
			for b: float in m["fields"]:
				if a["fields"].has(b):
					t.check(m["fields"][b] == a["fields"][b], "%s: the dip of %.2f s lies where it does for the first" % [who, b])
				t.check(b in dips, "%s: no dip of its own (%.2f s)" % [who, b])
	t.check(layouts.size() == 2, "both layouts were played (%s)" % [layouts.keys()])

# --- 3. where -------------------------------------------------------------------------------------------------------

## Whether nothing but open floor lies on the straight way between two spots of a storey: looked at every centimetre, and
## in the rules' own plan.
static func _clear(fp: Floor.FloorPlan, lv: Level, level: int, a: Vector2, b: Vector2) -> bool:
	var annex: RefCounted = lv.get_meta(&"annex")
	var n := ceili(a.distance_to(b) * 100.0)
	var at := Vector2i((a / S).floor())
	for i in range(1, n + 1):
		var c := Vector2i((a.lerp(b, float(i) / n) / S).floor())
		if c != at and (c - at).length_squared() == 1 and str(annex.call("edge_kind", level, at.x, at.y, c - at)) != "open":
			return false
		at = c
	return Sight.has_line_of_sight(fp, Sight.Point3.make(a.x, level * 3.2 + 1.6, a.y, level), Sight.Point3.make(b.x, level * 3.2 + 1.6, b.y, level))

func test_the_light_sags_only_where_the_click_has_an_open_line(t: T) -> void:
	for kind: StringName in [AnnexPlan.LATTICE, AnnexPlan.WINGS]:
		for sd: String in (["av13-a"] if t.quick else ["av13-a", "beta", "gamma"]):
			var fp := AnnexPlan.generate_annex(sd, 3, kind)
			var lv := _level_of(fp)
			var none: Array[ShaderMaterial] = []
			var sag: Sag = Sag.begin(lv, fp, none)
			var name := "%s %s" % [sd, kind]
			var spots: Array = []
			for level in 2:
				for y in lv.H:
					for x in lv.W:
						if lv.walkable(level, x, y) and lv.kind(level, x, y) != "stair" and (x * 7 + y * 3 + level) % 5 == 0:
							spots.append([level, Vector2(x + 0.3, y + 0.65) * S])
			var past := 0
			var far := 0
			var steps := 0
			var leak := 0
			var over := 1.0
			var lit_panels := 0
			var most := 0
			var glass := 0
			for sp: Array in spots:
				var level: int = sp[0]
				var from: Vector2 = sp[1]
				sag._spread(Vector3(from.x, 0, from.y), level)
				var home := Vector2i((from / S).floor())
				over = minf(over, sag.at_spot(from, level))
				for y in range(home.y - 4, home.y + 5):
					for x in range(home.x - 4, home.x + 5):
						var c := Vector2i(x, y)
						var mid := (Vector2(c) + Vector2(0.5, 0.5)) * S
						var top := 0.0
						for q: Vector2 in [Vector2(0.02, 0.02), Vector2(0.98, 0.02), Vector2(0.98, 0.98), Vector2(0.02, 0.98), Vector2(0.5, 0.5)]:
							var p := (Vector2(c) + q) * S
							var k := sag.at_spot(p, level)
							top = maxf(top, k)
							if k > 0.05 and p.distance_to(from) > Sag.REACH + 0.8:
								far += 1
						if top <= 0.0:
							continue
						if c != home and not _clear(fp, lv, level, from, mid):
							past += 1
							continue
						# Over an open side it goes on without a step.
						for side in 2:
							var d := Vector2i(1, 0) if side == 0 else Vector2i(0, 1)
							if not sag._open(level, c, 1 + side):
								glass += 1
								continue
							for u: float in [0.1, 0.5, 0.9]:
								var on := (Vector2(c + d) + Vector2(d.y, d.x) * u) * S
								if absf(sag.at_spot(on - Vector2(d) * 0.001, level) - sag.at_spot(on + Vector2(d) * 0.001, level)) > 0.012:
									steps += 1
				# The panels: none whose middle has no open line, not at its nearest edge either.
				var n := 0
				for ps: Array in (lv.get_meta(&"annex") as RefCounted).get("panel_spots"):
					var at: Vector3 = ps[1]
					var pc := Vector2(at.x, at.z)
					if int(ps[0]) != level or pc.distance_to(from) > 9.0:
						continue
					var half := Vector2(0.6, 0.3) if ps[2] else Vector2(0.3, 0.6)
					var top2 := 0.0
					for q: Vector2 in [Vector2.ZERO, half, -half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
						top2 = maxf(top2, sag.at_spot(pc + q, level))
					if top2 > 0.05:
						n += 1
						var under := false
						for q: Vector2 in [half, -half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
							var cell := Vector2i(((pc + q) / S).floor())
							under = under or cell == home or _clear(fp, lv, level, from, (Vector2(cell) + Vector2(0.5, 0.5)) * S)
						if not under:
							leak += 1
				lit_panels += n
				most = maxi(most, n)
			t.eq([past, leak], [0, 0], "%s: nothing past a wall or a door, on no floor and no panel (%d places)" % [name, spots.size()])
			t.eq(far, 0, name + ": nothing further off than its reach")
			t.eq(steps, 0, name + ": no step in open floor")
			t.check(over > 0.25 and lit_panels >= spots.size() and most <= 16, "%s: where he clicks the light does sag (least %.2f), %.1f panels at a click, %d at most" % [name, over, float(lit_panels) / spots.size(), most])
			t.check(glass > 100, "%s: many walls and doors stood beside it (%d)" % [name, glass])
			lv.free()

# --- 4 to 7. a floor and a made-up host -----------------------------------------------------------------------------

## A client whose host is this test: `say` a click, `at` a host time.
class Told:
	var c: Client
	var v: TempView
	var lv: Level
	var at: Vector2
	var clock := 1.0

	func _init(level: Level, plan: Object, where: Vector2) -> void:
		var net := Transport.MemoryNetwork.new("told")
		c = Client.new(net.connect_peer("me"), "host", "me", 0.0)
		lv = level
		at = where
		v = View.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(v)
		v.set_floor(plan, level)

	func pose(ht: float) -> Dictionary:
		return {"x": at.x, "y": 0.0, "z": at.y, "level": 0, "yaw": 0.0, "anim": "idle", "animTime": ht}

	func say(t: float, type := "click") -> void:
		c.events.append({"type": type, "t": t, "why": "walk"})

	func frame(ht: float, dark := false, held := false) -> void:
		var snaps: Array[Dictionary] = []
		for k in range(-12, 4):
			var when := snappedf(ht + k * 0.05, 0.05)
			snaps.append({"ht": when, "depth": 3, "tick": roundi(when * 20.0), "orderly": pose(when)})
		c._snaps = snaps
		var f := Client.Frame.new()
		f.render_time = ht
		f.depth = 3
		f.dark = dark
		c.last_frame = f
		clock = clock if held else ht
		v.host_clicks(c)
		v.show_pose(pose(clock), true)

	## The light over `secs` seconds from `ht` on, frame by frame.
	func run(ht: float, secs: float, dark := false) -> Array[float]:
		var out: Array[float] = []
		for i in roundi(secs * 60.0):
			frame(ht + i / 60.0, dark)
			out.append(v._sag.amount)
		return out

static func _told(sd := "av13-a") -> Told:
	var fp := AnnexPlan.generate_annex(sd, 3)
	var lv := _level_of(fp)
	var at := Vector2.ZERO
	for i in lv.W * lv.H:
		var c := Vector2i(i % lv.W, i / lv.W)
		if lv.kind(0, c.x, c.y) == "corridor" and lv.kind(0, c.x + 1, c.y) == "corridor" and lv.kind(0, c.x + 2, c.y) == "corridor":
			at = (Vector2(c) + Vector2(0.5, 0.5)) * S
			break
	return Told.new(lv, fp, at)

static func _sagging(lv: Level) -> Array:
	var out: Array = []
	for p: Dictionary in lv.panels:
		var k: Variant = (p["mat"] as ShaderMaterial).get_shader_parameter("sag")
		if k != null and float(k) != 0.0:
			out.append(p["mat"])
	return out

func test_the_light_is_never_ahead_of_the_sound(t: T) -> void:
	var o := _told()
	var cam := Camera3D.new()
	_root().add_child(cam)
	cam.make_current()
	var hand := (o.v.find_child("temp_stapler", true, false) as Node3D)
	o.frame(1.0)
	var src := hand.global_position
	# A floor's first staple waits for the hum: so does its light.
	cam.position = src + Vector3(0, 0, 10.0)
	o.say(2.0)
	o.frame(2.01)
	t.check(o.v._staple_in > 0.0 and not o.v._player.playing, "the first staple of a floor waits for the hum")
	var dark_at := -1.0
	var lit_at := INF
	for i in 60:
		o.frame(2.01 + i / 60.0)
		if dark_at < 0.0 and o.v._sag.amount > 0.0:
			dark_at = 2.01 + i / 60.0
		if o.v._sag.amount > 0.0:
			lit_at = 2.01 + (i + 1) / 60.0
	t.check(dark_at >= 2.0 + View.FIRST_LEAD + Sag.AFTER_S and dark_at < 2.0 + View.FIRST_LEAD + Sag.AFTER_S + 0.04, "its light is not before it (%.3f s after the click)" % (dark_at - 2.0))
	t.check(lit_at <= 2.0 + Sag.AFTER_S + Sag.LENGTH_S + 0.017, "and is back no later than any other's (%.3f s)" % (lit_at - 2.0))
	for i in 60:
		o.v._process(1.0 / 60.0)
	# The next: heard at 29 m, and not at 31.
	var got := []
	for metres: float in [29.0, 31.0, 5.0]:
		cam.position = src + Vector3(0, 0, metres)
		var ht := 4.0 + got.size() * 2.0
		o.say(ht)
		var light := o.run(ht, 0.6)
		got.append([metres, float(o.v.clicks[-1]["gain"]) > 0.0, light.max() > 0.5])
	t.eq(got, [[29.0, true, true], [31.0, false, false], [5.0, true, true]], "out of the click's hearing no screen shows it")
	cam.free()
	o.v.free()
	o.lv.free()

func test_a_late_bunch_and_the_lamps_out(t: T) -> void:
	var o := _told()
	o.frame(1.0)
	# Nothing came for 1.5 s, then everything at once: one click may still sound, the older ones are gone.
	for k in 5:
		o.say(2.0 + 0.31 * k)
	var had := o.v.clicks.size()
	o.frame(3.4)
	t.eq(o.v.clicks.size() - had, 1, "a bunch that comes at once is one click, not a burst")
	t.check(o.v._sag.begun.size() <= 1, "and at most one dip")
	o.run(3.4, 1.0)
	had = o.v.clicks.size()
	o.say(4.5)
	o.frame(4.5 + View.CLICK_STALE_S + 0.02)
	t.eq([o.v.clicks.size() - had, o.v._sag.begun.back() == 4.5], [0, false], "one learnt too late is neither heard nor seen")
	# The lamps go out in the middle of a dip.
	o.say(6.0)
	var before := o.run(6.0, 0.15)
	t.check(before.max() > 0.5, "a dip under way")
	var sounds := o.v.clicks.size()
	o.say(6.5)
	t.eq(o.run(6.15, 0.97, true).max(), 0.0, "the lamps out: none, from the first frame")
	t.eq(o.v.clicks.size(), sounds + 1, "he is heard in the dark as ever")
	o.say(7.09)
	o.run(7.12, 0.02, true)
	t.eq(o.run(7.14, 0.5).max(), 0.0, "none is left over when they come back")
	o.say(8.0)
	t.check(o.run(8.0, 0.3).max() > 0.9, "the next click's is there again")
	# The same by what the floor's lamps do: a blink's warning, a dimmed floor, the emergency lights.
	for how: Array in [[0.6, 0.0], [0.0, 0.0], [1.0, 0.5]]:
		var ht := 10.0 + o.v.clicks.size()
		o.lv.set_light_level(how[0])
		o.lv.set_emergency(how[1])
		o.say(ht)
		t.eq(o.run(ht, 0.5).max(), 0.0, "lamps at %.1f, emergency at %.1f: none" % how)
		o.lv.set_light_level(1.0)
		o.lv.set_emergency(0.0)
		t.eq(o.run(ht + 0.5, 0.3).max(), 0.0, "and none after")
	o.v.free()
	o.lv.free()

func test_held_he_and_the_light_are_still(t: T) -> void:
	var o := _told()
	o.frame(1.0)
	o.say(2.0)
	o.frame(2.0)
	o.frame(2.05)
	var drawn := o.v.drawn_signature()
	var amounts: Array[float] = []
	# The look holds him from here on; the host says one more click that was already on its way.
	o.say(2.1)
	var had := o.v.clicks.size()
	for i in 60:
		o.frame(2.05 + i / 60.0, false, true)
		amounts.append(o.v._sag.amount)
		if o.v.drawn_signature() != drawn:
			t.check(false, "the held hand moved on frame %d" % i)
			break
	t.eq(o.v.clicks.size() - had, 1, "a click the host said is heard also then")
	t.check(amounts.max() > 0.5 and amounts.slice(ceili((Sag.AFTER_S + Sag.LENGTH_S) * 60.0)).max() == 0.0, "within a dip's length the light is steady")
	# The hand closes on the host's click and on nothing else.
	o.frame(5.0)
	var open := (o.v._skel.get_bone_pose_rotation(int(o.v._bones["RightHand"])))
	o.v.free()
	var p := _told()
	p.frame(4.9)
	p.say(4.95)
	p.frame(4.95)
	p.frame(5.0)
	t.check(not (p.v._skel.get_bone_pose_rotation(int(p.v._bones["RightHand"]))).is_equal_approx(open), "the hand closes on the click")
	p.v.free()
	p.lv.free()
	o.lv.free()

func test_nothing_else_moves_the_light(t: T) -> void:
	var o := _told()
	var built := _sagging(o.lv).size()
	t.eq(built, 0, "as the floor is built nothing sags")
	o.frame(1.0)
	for type: String in ["firstSeen", "startedHunting", "caught", "step", "squeak", "note", "splitSeen"]:
		o.say(2.0, type)
	t.eq([o.run(2.0, 0.6).max(), o.v.clicks.size()], [0.0, 0], "no other event does")
	# A false sight: the figure of client/split_view.gd is given the plan and no floor to dim.
	var ghost := View.new()
	_root().add_child(ghost)
	ghost.set_floor(o.v._plan, null)
	ghost.show_pose(o.pose(3.0), true)
	ghost._click("walk", Vector3(o.at.x, 1, o.at.y))
	t.check(ghost._sag == null and _sagging(o.lv).is_empty(), "a false one does not")
	ghost.free()
	var split := FileAccess.get_file_as_string("res://client/split_view.gd")
	t.check(split.contains("set_floor(plan, null)") and not split.contains("host_clicks"), "nor can it")
	for f: String in ["orderly_view", "minder_view", "groundskeeper_view", "split_view", "caught_scene", "wipe_scene"]:
		t.check(not FileAccess.get_file_as_string("res://client/%s.gd" % f).contains("annex_sag"), f + " has no hand on it")
	# He himself stays as plain to see; what is lit by the panels sags, and after it all is as it was.
	o.say(4.0)
	o.run(4.0, 0.15)
	var now := _sagging(o.lv)
	var annex: RefCounted = o.lv.get_meta(&"annex")
	for m: String in ["mat_wall", "mat_floor", "mat_ceiling", "mat_props", "mat_panel"]:
		t.check(annex.get(m) in now, m + " sags")
	for m: ShaderMaterial in o.v._body_mats + ([o.v._paper_mat] as Array[ShaderMaterial]):
		t.check(not m in now, "he does not")
	o.run(4.15, 0.5)
	t.eq(_sagging(o.lv).size(), 0, "after it nothing does")
	# Gone from the picture in the middle of one.
	o.say(6.0)
	o.run(6.0, 0.15)
	o.v.show_pose(null, false)
	t.eq(_sagging(o.lv).size(), 0, "he is not there: no dip stays")
	o.say(8.0)
	o.run(8.0, 0.15)
	o.v._last_us -= 1000000
	o.v._process(0.01)
	t.eq(_sagging(o.lv).size(), 0, "nor when nobody draws him any more")
	o.say(10.0)
	o.run(10.0, 0.15)
	o.v.reset()
	t.eq(_sagging(o.lv).size(), 0, "nor over a new start")
	o.v.free()
	o.lv.free()
	# At 0 the shaders do what they did: the sag is behind its own question, once in each.
	for f: String in [Sag.SHADE, GLOW_CODE]:
		var code := FileAccess.get_file_as_string(f)
		t.eq([code.count("sag_left()"), code.count("if (sag > 0.0"), code.contains("uniform float sag = 0.0;")], [2, 1, true], f.get_file() + ": nothing is asked of a floor without one")
	for method: String in ["gl_compatibility", "forward_plus", "mobile"]:
		for take: Vector3 in Sag.takes(method):
			var left := (Vector3.ONE - take).dot(Vector3(0.2126, 0.7152, 0.0722))
			t.check(left > (0.4 if method == "gl_compatibility" else 0.23) and take.y < take.x - 0.1 and take.x < take.z, "%s: lower and yellow-green, never dark (%.2f of the light left)" % [method, left])
	t.eq([Sag.takes("gl_compatibility"), Sag.takes("forward_plus")], [[Sag.TAKE, Sag.PANEL_TAKE], [Sag.TAKE_FORWARD, Sag.PANEL_TAKE_FORWARD]], "each renderer its own")
