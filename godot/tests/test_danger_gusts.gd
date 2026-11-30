# DG5: the Hanging Ward's gusts (sim/dangers/gusts.gd, client/dangers/gusts_view.gd). The rules, checked on the Ward
# as the game lays it out (sim/ward/layout.gd options at today's settings), with and without the homes:
#   - the same seed and lift time give the same weather, twice and in a fresh process;
#   - heard first: every sway comes the rise (never under 1.5 s) after it starts, and nobody stumbles before the
#     sway's grace is over;
#   - only a player walking or running on a walkway's deck in the sway stumbles, once per gust; still, slow, creeping,
#     on a gallery, in a house, on the lift's ramp, hidden, hung, down or aboard, never;
#   - a gust moves nobody and strands nobody: a bot walks every walkway of hundreds of Wards (with and without the
#     homes) end to end through a sway, is held once where it stumbled, walks on and arrives, its feet on a deck
#     every tick;
#   - no rise while the lift is boarding or called and coming;
#   - a stumble is never longer than a second under the stillness after which a chasing Rigger rears;
#   - the kind only ever asks for a stumble and its cue (never a push, a hang, an out);
#   - through the base (net/host.gd on the Ward): with the kind off nothing changes; a stumble's bang reaches the
#     Rigger (his line loads); a still crew's Rigger is the same with gusts on and off, the crawling Rigger too (a
#     gust never moves him);
#   - the sounds sit in the game's mix (kind_view.gd measure/in_band), the sign's words fit its plate, nobody walks
#     into a lantern, and the grit blows only while the wind does;
#   - every number is a live setting (one test_setting_ method per row).
extends RefCounted

const T = preload("res://tests/t.gd")
const Api = preload("res://sim/dangers/api.gd")
const Gusts = preload("res://sim/dangers/gusts.gd")
const GustsView = preload("res://client/dangers/gusts_view.gd")
const Ward = preload("res://sim/ward/state.gd")
const Layout = preload("res://sim/ward/layout.gd")
const Footing = preload("res://sim/ward/footing.gd")
const Roam = preload("res://sim/ward/roam.gd")
const Move = preload("res://sim/move.gd")
const Rng = preload("res://sim/rng.gd")
const Settings = preload("res://sim/settings.gd")

const DT := 0.05
const SEEDS_QUICK: Array[int] = [8143, 26, 183025965]

## One Ward and the kind's one record, stepped by hand as the base steps it (a copy each tick, the asks recorded).
class Sim:
	var ward: Ward
	var kind := Gusts.new()
	var rec: Dictionary
	var t := 0.0
	var tuning: Settings.Values = null
	var asks: Array = []
	var states: Array = []
	var run_phase := &"away"

	func _init(seed_value: int, given := {}, homes := false) -> void:
		var opts := Layout.options(null)
		if homes:
			opts["homes"] = 1
		ward = Ward.new(seed_value, opts)
		ward.phase = &"unloading"
		tuning = Settings.make(given) if not given.is_empty() else null
		var p := Api.Place.new()
		p.ward = ward
		p.place = &"ward"
		p.depth = 6
		p.floor_seed = str(seed_value)
		p.tuning = tuning
		p.rng = Rng.make_rng(str(seed_value) + ":danger:gusts")
		var recs := kind.place(p)
		rec = recs[0]
		rec["id"] = 0
		rec["kind"] = &"gusts"
		rec["since"] = 0.0

	func tick(players: Array[Api.Who]) -> void:
		var k := Api.Tick.new()
		k.t = t
		k.dt = DT
		k.phase = run_phase
		k.place = &"ward"
		k.depth = 6
		k.ward = ward
		k.tuning = tuning
		k.players = players
		var ask := Api.Asks.new()
		ask.t = t
		ask._do = func(op: StringName, _r: Dictionary, a: Array) -> bool:
			asks.append([t, op, a])
			return true
		var copy: Dictionary = rec.duplicate(true)
		var before := StringName(copy["state"])
		kind.step(copy, k, ask)
		rec = copy
		if StringName(rec["state"]) != before:
			states.append([t, StringName(rec["state"])])
		t += DT

	func force(state: StringName) -> void:
		var k := Api.Tick.new()
		k.t = t
		k.ward = ward
		k.tuning = tuning
		var ask := Api.Asks.new()
		ask.t = t
		ask._do = func(_op: StringName, _r: Dictionary, _a: Array) -> bool: return true
		var copy: Dictionary = rec.duplicate(true)
		kind.force(copy, state, k, ask)
		rec = copy
		states.append([t, state])

	func stumbles() -> Array:
		var out: Array = []
		for a: Array in asks:
			if a[1] == &"stumble":
				out.append(a)
		return out

static func who(id: String, at: Vector3, up := true, gait := &"walk") -> Api.Who:
	var w := Api.Who.new()
	w.id = id
	w.body = Move.Body.make(at.x, at.z, 0, at.y)
	w.up = up
	w.speed = gait
	w.gait = gait
	return w

## The fixed walkways of a Ward, as [from, to] deck points (feet).
static func fixed_spans(ward: Ward) -> Array:
	var out: Array = []
	for edge: Dictionary in ward.layout.bridges:
		if edge.kind == "winch":
			continue
		var path: Array = edge.path
		for i in range(1, path.size()):
			out.append([Footing.path_point(path[i - 1]), Footing.path_point(path[i])])
	return out

## A walker pacing up and down the middle half of a span at a walk.
static func pacing(span: Array, t: float, speed := 3.0) -> Vector3:
	var a: Vector3 = span[0]
	var b: Vector3 = span[1]
	var length := a.distance_to(b)
	var run := length * 0.5
	var s := fmod(t * speed, 2.0 * run)
	var along := length * 0.25 + (s if s < run else 2.0 * run - s)
	return a.lerp(b, along / length)

## A gallery spot of house i: its corner, clear of every dock (docks are at the middle of a side).
static func gallery(ward: Ward, i: int, wobble: float) -> Vector3:
	var site: Dictionary = ward.layout.houses[i]
	return Vector3(float(site.x) + float(site.w) * 0.5 + 0.8 + wobble, float(site.z) + 0.15, float(site.y) + float(site.d) * 0.5 + 0.8)

## Runs a Sim for `secs` with the lift away from the first tick, players from `crowd(t) -> Array[Who]`.
static func run_for(sim: Sim, secs: float, crowd: Callable) -> void:
	sim.ward.phase = &"away"
	for i in ceili(secs / DT):
		var players: Array[Api.Who] = []
		players.assign(crowd.call(sim.t))
		sim.tick(players)

func _seeds(t: T, many: int) -> Array[int]:
	if t.quick:
		return SEEDS_QUICK
	var out: Array[int] = SEEDS_QUICK.duplicate()
	for s in range(1, many):
		out.append(1000 + s * 7919)
	return out

# --- sameness ---------------------------------------------------------------------------------------

## The weather of a seed as text: every state change and the schedule's numbers, for 900 s with one walker.
static func weather(seed_value: int) -> String:
	var sim := Sim.new(seed_value)
	var span: Array = fixed_spans(sim.ward)[0]
	run_for(sim, 900.0, func(at: float) -> Array: return [who("a", pacing(span, at))])
	var parts: Array[String] = []
	for s: Array in sim.states:
		parts.append("%.2f:%s" % [float(s[0]), String(s[1])])
	for a: Array in sim.stumbles():
		parts.append("S%.2f" % float(a[0]))
	parts.append(JSON.stringify(sim.rec["n"]))
	return ",".join(parts).sha256_text().substr(0, 16)

func test_gusts_same_seed_same_weather(t: T) -> void:
	var lines: Array[String] = []
	for s in SEEDS_QUICK:
		var w := weather(s)
		t.eq(weather(s), w, "seed %d: the same weather twice here" % s)
		lines.append("%d %s" % [s, w])
	t.check(weather(SEEDS_QUICK[0]) != weather(SEEDS_QUICK[1]), "two seeds, two schedules")
	# And in a fresh process: a small script written for the run prints the same lines.
	var path := "user://gusts_weather.gd"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("extends SceneTree\nconst G = preload(\"res://tests/test_danger_gusts.gd\")\nfunc _init() -> void:\n\tfor a: String in OS.get_cmdline_user_args():\n\t\tprint(\"GUST %s %s\" % [a, G.weather(int(a))])\n\tquit()\n")
	f.close()
	var args: Array[String] = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", ProjectSettings.globalize_path(path), "--"]
	for s in SEEDS_QUICK:
		args.append(str(s))
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	t.check(code == 0, "a fresh process ran the weather (exit %d)" % code)
	var text := "".join(out)
	for line in lines:
		t.check(text.contains("GUST " + line), "a fresh process has the same weather: %s" % line)

# --- heard first ------------------------------------------------------------------------------------

func test_gusts_heard_first(t: T) -> void:
	var gusts := 0
	for s in _seeds(t, 40):
		var sim := Sim.new(s)
		var spans := fixed_spans(sim.ward)
		run_for(sim, 700.0, func(at: float) -> Array:
			var out: Array = []
			for i in mini(4, spans.size()):
				out.append(who("p%d" % i, pacing(spans[i], at + i * 0.7)))
			return out)
		var rise_at := -1.0
		var sway_at := -1.0
		var first := true
		for st: Array in sim.states:
			match StringName(st[1]):
				&"rising":
					rise_at = float(st[0])
					if first:
						t.check(rise_at >= Gusts.FIRST_MIN - DT, "seed %d: the first rise only after the crew is out (%.2f)" % [s, rise_at])
						first = false
				&"swaying":
					sway_at = float(st[0])
					gusts += 1
					t.check(rise_at >= 0.0 and sway_at - rise_at >= Gusts.RISE - DT - 1e-6 and sway_at - rise_at >= 1.5, "seed %d: a sway %.2f s after its rise" % [s, sway_at - rise_at])
		for a: Array in sim.stumbles():
			var at := float(a[0])
			var ok := false
			for st: Array in sim.states:
				if StringName(st[1]) == &"swaying" and at >= float(st[0]) + Gusts.GRACE - 1e-6 and at <= float(st[0]) + Gusts.SWAY + 1e-6:
					ok = true
			t.check(ok, "seed %d: a stumble at %.2f only in a sway, after its grace" % [s, at])
	t.check(gusts >= 8, "gusts came (%d)" % gusts)
	# The rise is never under 1.5 s whatever a host sets.
	t.check(Gusts.rise_secs(Settings.make({&"danger.gusts.rise": 0.0})) >= 1.5, "a rise set to 0 still lasts 1.5 s")

# --- who stumbles -----------------------------------------------------------------------------------

func test_gusts_only_movers_on_walkways_stumble_once(t: T) -> void:
	for s in _seeds(t, 30):
		for homes: bool in [false, true]:
			var sim := Sim.new(s, {}, homes)
			var spans := fixed_spans(sim.ward)
			var span: Array = spans[0]
			var still_at := pacing(span, 0.4)
			var site: Dictionary = sim.ward.layout.houses[1]
			var inside := Vector3(float(site.x) + 0.3, float(site.z), float(site.y) + 0.2)
			var ramp := sim.ward.lift_door() + Vector3(0.0, -0.15, -1.5)
			var crowd := func(at: float) -> Array:
				var out: Array = []
				out.append(who("walker", pacing(span, at)))
				out.append(who("still", still_at))
				out.append(who("creepslow", pacing(spans[mini(1, spans.size() - 1)], at, 0.45)))
				out.append(who("creeper", pacing(spans[mini(2, spans.size() - 1)], at, 1.2), true, &"creep"))
				out.append(who("gallery", gallery(sim.ward, 2, 0.5 * sin(at * 3.0))))
				out.append(who("inside", inside + Vector3(0.4 * sin(at * 3.0), 0, 0)))
				out.append(who("ramp", ramp + Vector3(0, 0, 0.6 * sin(at * 3.0))))
				var hidden := who("hidden", pacing(span, at + 1.0))
				hidden.hidden = true
				out.append(hidden)
				var down := who("down", pacing(span, at + 2.0), false)
				down.down = true
				out.append(down)
				var aboard := who("aboard", pacing(span, at + 1.5))
				aboard.aboard = true
				out.append(aboard)
				var hung := who("hung", pacing(span, at + 2.5))
				out.append(hung)
				return out
			sim.ward.caught.append("hung")
			run_for(sim, 400.0, crowd)
			var sways := 0
			for st: Array in sim.states:
				if StringName(st[1]) == &"swaying":
					sways += 1
			var by := {}
			for a: Array in sim.stumbles():
				var id := str((a[2] as Array)[0])
				by[id] = int(by.get(id, 0)) + 1
			var label := "seed %d%s" % [s, " homes" if homes else ""]
			t.eq(int(by.get("walker", 0)), sways, "%s: the walker on a walkway stumbles once a gust" % label)
			for id: String in ["still", "creepslow", "creeper", "gallery", "inside", "ramp", "hidden", "down", "aboard", "hung"]:
				t.eq(int(by.get(id, 0)), 0, "%s: %s never stumbles" % [label, id])
			t.check(sways >= 4, "%s: gusts came (%d)" % [label, sways])

## The drawbridge sways only while lowered; a gallery spot right at a dock is not a walkway.
func test_gusts_walkway_edges(t: T) -> void:
	for s in SEEDS_QUICK:
		var ward := Ward.new(s, Layout.options(null))
		for edge: Dictionary in ward.layout.bridges:
			var path: Array = edge.path
			var a := Footing.path_point(path[0])
			var b := Footing.path_point(path[1])
			var dir := (b - a).normalized()
			var mid := a.lerp(b, 0.5)
			ward.bridge_lowered = false
			t.eq(Gusts.on_walkway(ward, mid), edge.kind != "winch", "seed %d: mid-span counts (the drawbridge only lowered)" % s)
			ward.bridge_lowered = true
			t.check(Gusts.on_walkway(ward, mid), "seed %d: the lowered drawbridge sways" % s)
			t.check(not Gusts.on_walkway(ward, a - dir * 0.3), "seed %d: the gallery at a dock does not" % s)
			t.check(not Gusts.on_walkway(ward, mid + Vector3.UP * 3.0), "seed %d: high above the deck does not" % s)

# --- nobody moved, nobody stranded ------------------------------------------------------------------

func test_gusts_never_strand_or_throw_off(t: T) -> void:
	var walked := 0
	var n := 0
	for s in _seeds(t, 200):
		n += 1
		var sim := Sim.new(s, {&"danger.gusts.sway": 120.0}, n % 2 == 0)
		var ward := sim.ward
		ward.phase = &"away"
		ward.bridge_lowered = true
		var b := 0
		for edge: Dictionary in ward.layout.bridges:
			b += 1
			var path: Array = edge.path
			var points: Array[Vector3] = []
			for raw: Array in path:
				points.append(Footing.path_point(raw))
			var start := points[0] - (points[1] - points[0]).normalized() * 0.5
			var finish := points[-1] + (points[-1] - points[-2]).normalized() * 0.5
			points.append(finish)
			var feet := Vector3(start.x, ward.footing.walking_height(Vector2(start.x, start.z), points[0].y, true), start.z)
			if not t.check(is_finite(feet.y), "seed %d walkway %d: the bot starts on a gallery" % [s, b]):
				continue
			sim.asks.clear()
			sim.force(&"swaying")
			var target := 0
			var held_until := -1.0
			var held_at := Vector3.INF
			var arrived := false
			var id := "bot"
			for step in 400:
				var players: Array[Api.Who] = [who(id, feet)]
				var n_before := sim.stumbles().size()
				sim.tick(players)
				if sim.stumbles().size() > n_before:
					held_until = sim.t + Gusts.hold_secs(sim.tuning)
					held_at = feet
				if sim.t < held_until:
					t.check(feet == held_at, "seed %d walkway %d: held where it stumbled" % [s, b])
					continue
				var goal := points[target]
				var flat := Vector2(goal.x - feet.x, goal.z - feet.z)
				if flat.length() < 0.2:
					target += 1
					if target >= points.size():
						arrived = true
						break
					continue
				feet = ward.walk(feet, flat.limit_length(3.0 * DT))
				t.check(is_finite(ward.footing.height_at(Vector2(feet.x, feet.z), true)), "seed %d walkway %d: feet on a surface" % [s, b])
				if StringName(sim.rec["state"]) != &"swaying":
					sim.force(&"swaying")
			t.check(arrived, "seed %d walkway %d: the bot arrives" % [s, b])
			t.eq(sim.stumbles().size(), 1, "seed %d walkway %d: one stumble on the way" % [s, b])
			for a: Array in sim.asks:
				t.check(a[1] == &"stumble" or a[1] == &"cue", "seed %d: the kind asks only for a stumble and its cue (%s)" % [s, a[1]])
			walked += 1
	t.check(walked >= (9 if t.quick else 1200), "walkways walked (%d)" % walked)

# --- the grace ---------------------------------------------------------------------------------------

## A walker on the middle of a walkway at `speed`, through a sway forced at 1 s, stopping `stop_at` seconds into it
## (INF: never). Returns the stumbles asked.
static func _stopper(seed_value: int, speed: float, stop_at: float, gait := &"walk") -> int:
	var sim := Sim.new(seed_value)
	sim.ward.phase = &"away"
	# The longest fixed span, from near one end, for a little over a second: the mover stays on its deck.
	var span: Array = []
	for sp: Array in fixed_spans(sim.ward):
		if span.is_empty() or (sp[0] as Vector3).distance_to(sp[1]) > (span[0] as Vector3).distance_to(span[1]):
			span = sp
	var a: Vector3 = (span[0] as Vector3).lerp(span[1], 0.05)
	var dir: Vector3 = ((span[1] as Vector3) - (span[0] as Vector3)).normalized()
	var sway_at := 0.2
	var forced := false
	var stopped := Vector3.INF
	while sim.t < sway_at + 1.0:
		if not forced and sim.t >= sway_at - 1e-6:
			sim.force(&"swaying")
			sim.rec["since"] = sim.t
			forced = true
		var at := a + dir * speed * maxf(0.0, sim.t - 0.05)
		if forced and sim.t - sway_at >= stop_at - 1e-6:
			if not stopped.is_finite():
				stopped = at
			at = stopped
		sim.tick([who("p", at, true, gait)] as Array[Api.Who])
	return sim.stumbles().size()

func test_gusts_stopping_within_the_grace_never_stumbles(t: T) -> void:
	for s in SEEDS_QUICK:
		for speed: float in [3.0, 5.0]:
			t.eq(_stopper(s, speed, 0.25), 0, "seed %d: a %.0f m/s mover who stops 0.25 s into the sway never stumbles" % [s, speed])
			t.eq(_stopper(s, speed, 0.0), 0, "seed %d: nor one who stops as it starts (%.0f m/s)" % [s, speed])
			t.eq(_stopper(s, speed, INF), 1, "seed %d: one still moving past the grace stumbles once (%.0f m/s)" % [s, speed])
	t.check(Gusts.GRACE >= 0.45 - 1e-6, "today's grace is at least 0.45 s")

func test_gusts_hold_kept_under_the_riggers_reach(t: T) -> void:
	t.check(Gusts.hold_secs(Settings.make({&"rigger.reach_pause": 0.5, &"danger.gusts.stumble_hold": 1.0})) <= 1e-6, "his pause at 0.5 s: no hold at all")
	t.check(absf(Gusts.hold_secs(Settings.make({&"rigger.reach_pause": 1.0, &"danger.gusts.stumble_hold": 1.0})) - 0.5) < 1e-6, "his pause at 1.0 s: the hold is 0.5 s")
	t.check(absf(Gusts.hold_secs(null) - Gusts.STUMBLE_HOLD) < 1e-6, "today: the setting's own hold")

func test_gusts_no_stumble_when_the_ward_cannot_hear(t: T) -> void:
	for phase: StringName in [&"departed", &"unloading", &"coming"]:
		var sim := Sim.new(8143)
		var span: Array = fixed_spans(sim.ward)[0]
		sim.ward.phase = &"away"
		sim.force(&"swaying")
		sim.ward.phase = phase
		for i in 40:
			sim.tick([who("p", pacing(span, sim.t))] as Array[Api.Who])
		t.eq(sim.stumbles().size(), 0, "the Ward %s: a sway still running trips nobody" % phase)
	var sim2 := Sim.new(8143)
	var span2: Array = fixed_spans(sim2.ward)[0]
	sim2.ward.phase = &"boarding"
	sim2.force(&"swaying")
	for i in 40:
		sim2.tick([who("p", pacing(span2, sim2.t))] as Array[Api.Who])
	t.eq(sim2.stumbles().size(), 1, "boarding (his hearing still open): a mover stumbles")

# --- the lift ---------------------------------------------------------------------------------------

func test_gusts_no_rise_while_boarding_or_called(t: T) -> void:
	for s in SEEDS_QUICK:
		for phase: Array in [[&"boarding", &"boarding"], [&"away", &"coming"], [&"boarding", &"away"]]:
			var sim := Sim.new(s)
			sim.ward.phase = &"away"
			# Out of the car: the schedule starts.
			sim.tick([] as Array[Api.Who])
			sim.ward.phase = phase[0]
			sim.run_phase = phase[1]
			for i in ceili(400.0 / DT):
				sim.tick([] as Array[Api.Who])
			t.eq(sim.states.size(), 0, "seed %d: no rise with the ward %s and the run %s" % [s, phase[0], phase[1]])
		# A gust already rising finishes when the lift is called.
		var sim2 := Sim.new(s)
		sim2.ward.phase = &"away"
		while sim2.states.is_empty() and sim2.t < 200.0:
			sim2.tick([] as Array[Api.Who])
		sim2.run_phase = &"coming"
		for i in ceili(10.0 / DT):
			sim2.tick([] as Array[Api.Who])
		var names: Array = []
		for st: Array in sim2.states:
			names.append(String(st[1]))
		t.eq(names, ["rising", "swaying", "calm"], "seed %d: a rise under way finishes after the call" % s)

# --- the Rigger's stillness, and what the kind may ask ------------------------------------------------

func test_gusts_hold_under_chase_stillness(t: T) -> void:
	t.check(Gusts.HOLD_CAP <= Roam.CHASE_STILL - 1.0 + 1e-6, "the cap is a second under the chase's stillness")
	t.check(Gusts.hold_secs(Settings.make({&"danger.gusts.stumble_hold": 1.5})) <= Roam.CHASE_STILL - 1.0 + 1e-6, "a hold set to 1.5 s is held to the cap")
	t.check(Gusts.hold_secs(null) <= Roam.CHASE_STILL - 1.0 + 1e-6, "today's hold is under the cap")
	for row: Settings.Setting in Settings.list():
		if row.id == &"danger.gusts.stumble_hold":
			t.check(row.hi <= Roam.CHASE_STILL - 1.0 + 1e-6 and row.today <= row.hi, "the row's top is under the cap (%.2f)" % row.hi)

# --- the view ---------------------------------------------------------------------------------------

func test_gusts_view_strength_and_sounds(t: T) -> void:
	t.eq(GustsView.strength(&"calm", 99.0, 2.5, 3.0), 0.0, "calm is still")
	t.check(GustsView.strength(&"rising", 0.2, 2.5, 3.0) < GustsView.strength(&"rising", 2.4, 2.5, 3.0), "the rise grows")
	t.check(GustsView.strength(&"rising", 0.3, 2.5, 3.0) >= 0.35, "a third of a second into the rise it already blows (%.2f)" % GustsView.strength(&"rising", 0.3, 2.5, 3.0))
	t.check(GustsView.strength(&"swaying", 1.0, 2.5, 3.0) > GustsView.strength(&"rising", 2.4, 2.5, 3.0), "the sway is the widest")
	t.check(GustsView.strength(&"swaying", 2.95, 2.5, 3.0) < GustsView.strength(&"swaying", 1.0, 2.5, 3.0), "the sway dies away")
	var wind := GustsView.wind(2.5, 3.0)
	t.check(absf(wind.get_length() - (2.5 + 3.0 + GustsView.TAIL)) < 0.01, "one wind stream: rise, sway and tail")
	# The rise climbs, and is heard from its first half second (at most 12 dB under its last).
	var early := _rms(wind, 0.0, 0.5)
	var late := _rms(wind, 2.0, 2.5)
	t.check(late > early * 1.5 and late < early * 4.0, "the rise climbs, heard from the start (%.1f dB under its end)" % (20.0 * log(late / early) / log(10.0)))
	# The sway does not ease off as it starts (that would teach "go" at the worst moment): its first second is within a
	# few dB of the rise's crest, and it comes in without a step.
	var sway_rms := _rms(wind, 2.5, 3.5)
	t.note("the sway's first second against the rise's crest: %.1f dB" % (20.0 * log(sway_rms / late) / log(10.0)))
	t.check(sway_rms > late * db_to_linear(-2.0) and sway_rms < late * db_to_linear(3.0), "the sway's first second is %.1f dB against the rise's crest (no lull)" % (20.0 * log(sway_rms / late) / log(10.0)))
	var worst_step := 1.0
	for k in 30:
		var a0 := _rms(wind, 2.2 + k * 0.02, 2.22 + k * 0.02)
		var a1 := _rms(wind, 2.22 + k * 0.02, 2.24 + k * 0.02)
		worst_step = maxf(worst_step, maxf(a1 / maxf(a0, 1e-6), a0 / maxf(a1, 1e-6)))
	t.check(worst_step < 2.0, "the rise crossfades into the sway, no step (worst 20 ms jump %.1f dB)" % (20.0 * log(worst_step) / log(10.0)))
	# The roar is low: in the sway, 1.6 to 6.4 kHz at least 10 dB under 200 to 400 Hz (the Rigger's creak lives up there).
	var low := _band_db(wind, 3.0, 5.0, 200.0, 400.0)
	var high := _band_db(wind, 3.0, 5.0, 1600.0, 6400.0)
	t.note("the sway's bands: 200-400 Hz %.1f dB, 400-800 %.1f, 800-1600 %.1f, 1600-6400 %.1f" % [low, _band_db(wind, 3.0, 5.0, 400.0, 800.0), _band_db(wind, 3.0, 5.0, 800.0, 1600.0), high])
	t.check(high <= low - 10.0, "the roar is a roar, not a hiss (1.6-6.4 kHz %.1f dB against 200-400 Hz %.1f dB)" % [high, low])
	# The Rigger's creak band stays clear in the sway (his crack peaks about -20 dB there).
	var creak_band := _band_db_steep(wind, 2.5, 5.5, 1600.0, 3200.0)
	t.note("the sway's 1.6-3.2 kHz band (the creak's): %.1f dB" % creak_band)
	t.check(creak_band <= -45.0, "the creak's band stays clear in the sway (%.1f dB)" % creak_band)
	var muff := GustsView.muffled(2.5, 3.0)
	t.check(GustsView.measure(muff)["clipped"] == 0 and _band_db(muff, 3.0, 5.0, 800.0, 1600.0) < _band_db(wind, 3.0, 5.0, 800.0, 1600.0) - 1.0 and _band_db(muff, 3.0, 5.0, 1600.0, 6400.0) < high, "indoors the wind is duller still (800-1600 Hz %.1f against %.1f dB)" % [_band_db(muff, 3.0, 5.0, 800.0, 1600.0), _band_db(wind, 3.0, 5.0, 800.0, 1600.0)])
	var walk := GustsView.walkway(2.5, 3.0)
	t.check(_rms(walk, 2.5, 4.5) > _rms(walk, 0.0, 1.2) * 3.0, "a walkway knocks softly in the rise and rattles in the sway")
	t.check(_rms(walk, 0.6, 2.5) > 0.0005, "a walkway is heard in the rise, before the sway (%.4f)" % _rms(walk, 0.6, 2.5))
	for pair: Array in [["wind", wind, GustsView.WIND_CAT], ["walkway", walk, GustsView.WALKWAY_CAT], ["bang", GustsView.stumble(), GustsView.BANG_CAT], ["own", GustsView.own_stumble(), GustsView.OWN_CAT]]:
		var m: Dictionary = GustsView.measure(pair[1])
		t.check(GustsView.in_band(m, pair[2]), "the %s: no clipping, peak %.1f dBFS (at most -1), loudness %.1f in the %s band %s" % [pair[0], m["peak_db"], m["loud_db"], pair[2], str(GustsView.BANDS[pair[2]])])
	t.eq(JSON.stringify(Array(GustsView.wind(2.5, 3.0).data.slice(0, 400))), JSON.stringify(Array(wind.data.slice(0, 400))), "the wind is the same every time")
	# The walkway's knocks have a wooden body (200 to 500 Hz) and its clicks stay out of the creak's band.
	var wb := _band_db(walk, 2.5, 5.0, 200.0, 500.0)
	var wh := _band_db(walk, 2.5, 5.0, 1600.0, 3200.0)
	t.check(wb > wh, "a walkway's boards have a body (200-500 Hz %.1f dB over 1.6-3.2 kHz %.1f dB)" % [wb, wh])
	# The bang carries on small speakers: under half its energy below 100 Hz, its crack kept under the creak's band.
	var bang := GustsView.stumble()
	var all := _rms(bang, 0.0, 0.6)
	var below := db_to_linear(_band_db(bang, 0.0, 0.6, 30.0, 100.0))
	var share := (below * below) / maxf(all * all, 1e-12)
	t.note("the bang: %.0f%% of its energy under 100 Hz, 700-2500 Hz %.1f dB, 2.5-6 kHz %.1f dB" % [share * 100.0, _band_db(bang, 0.0, 0.6, 700.0, 2500.0), _band_db(bang, 0.0, 0.6, 2500.0, 6000.0)])
	t.check(share < 0.45, "the bang is not all below what small speakers play (%.0f%% under 100 Hz)" % (share * 100.0))

## The same through three such band-passes in series (18 dB an octave outside the band, so a loud low roar does not
## leak into a quiet high band's figure).
static func _band_db_steep(w: AudioStreamWAV, a: float, b: float, lo: float, hi: float) -> float:
	var rate := float(w.mix_rate)
	var f0 := sqrt(lo * hi)
	var q := f0 / (hi - lo)
	var w0 := TAU * f0 / rate
	var alpha := sin(w0) / (2.0 * q)
	var a0 := 1.0 + alpha
	var b0 := alpha / a0
	var b2 := -alpha / a0
	var a1 := -2.0 * cos(w0) / a0
	var a2 := (1.0 - alpha) / a0
	var st := [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
	var sum := 0.0
	var n := 0
	var count := w.data.size() / 2
	for i in mini(int(b * rate), count):
		var y := float(w.data.decode_s16(i * 2)) / 32768.0
		for z: Array in st:
			var x := y
			y = b0 * x + b2 * float(z[1]) - a1 * float(z[2]) - a2 * float(z[3])
			z[1] = z[0]
			z[0] = x
			z[3] = z[2]
			z[2] = y
		if i >= int(a * rate):
			sum += y * y
			n += 1
	return 10.0 * log(maxf(sum / maxi(1, n), 1e-12)) / log(10.0)

## A band's level (dB of its RMS) between seconds a and b, through a band-pass (RBJ biquad) from lo to hi Hz.
static func _band_db(w: AudioStreamWAV, a: float, b: float, lo: float, hi: float) -> float:
	var rate := float(w.mix_rate)
	var f0 := sqrt(lo * hi)
	var q := f0 / (hi - lo)
	var w0 := TAU * f0 / rate
	var alpha := sin(w0) / (2.0 * q)
	var a0 := 1.0 + alpha
	var b0 := alpha / a0
	var b2 := -alpha / a0
	var a1 := -2.0 * cos(w0) / a0
	var a2 := (1.0 - alpha) / a0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var sum := 0.0
	var n := 0
	var count := w.data.size() / 2
	for i in mini(int(b * rate), count):
		var x := float(w.data.decode_s16(i * 2)) / 32768.0
		var y := b0 * x + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		if i >= int(a * rate):
			sum += y * y
			n += 1
	return 10.0 * log(maxf(sum / maxi(1, n), 1e-12)) / log(10.0)

## The view built on a Ward: a lantern over every walkway, rags along the ropes, the sign, no light of its own; the
## lanterns hang still in a calm and swing in a sway by host time alone; the wind starts part way in for a late screen.
func test_gusts_view_builds_and_swings(t: T) -> void:
	for homes: bool in [false, true]:
		var opts := Layout.options(null)
		if homes:
			opts["homes"] = 1
		var ward := Ward.new(8143, opts)
		var view: Node3D = GustsView.new()
		var root := (Engine.get_main_loop() as SceneTree).root
		root.add_child(view)
		var rec := {"id": 0, "kind": "gusts", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "calm", "since": 0.0, "n": [40.0, 2.5, 3.0, 0, 1.0]}
		view.call("build", rec, {"ward": ward, "place": "ward"})
		var lanterns: Array = view.get("_lanterns")
		var rags: Array = view.get("_rags")
		t.eq(lanterns.size(), ward.layout.bridges.size(), "one lantern a walkway")
		t.check(rags.size() >= ward.layout.bridges.size() * 2, "rags along the ropes (%d)" % rags.size())
		var sign: Vector3 = view.get("sign_at")
		t.check(view.find_child("GustSign", true, false) != null and sign.is_finite(), "the sign over the first walkway out of the parlour")
		var under := sign - Vector3.UP * GustsView.SIGN_HEIGHT
		t.check(Gusts.on_walkway(ward, under) and absf(under.y - ward.footing.walking_height(Vector2(under.x, under.z), under.y, false)) < 0.05, "it hangs above head height over that walkway's deck (%s)" % str(sign))
		var words: Vector2 = view.get("sign_words")
		t.check(words.x > 0.3 and words.x <= GustsView.SIGN_SIZE.x * 0.9 and words.y <= GustsView.SIGN_SIZE.y * 0.9, "the sign's words fit its plate (%s on %s)" % [str(words), str(GustsView.SIGN_SIZE)])
		t.check(sign.y - GustsView.SIGN_SIZE.y * 0.5 - under.y >= 2.0, "the plate's foot is over head height (%.2f m above the deck)" % (sign.y - GustsView.SIGN_SIZE.y * 0.5 - under.y))
		# (the drawbridge's lantern hangs over its deck lowered)
		ward.bridge_lowered = true
		for l: Dictionary in lanterns:
			var glass: Vector3 = l.at
			var deck: Vector3 = l.deck
			t.check(Gusts.on_walkway(ward, deck) and glass.y - 0.2 - deck.y >= 2.1, "nobody walks into a lantern: its foot %.2f m over the deck" % (glass.y - 0.2 - deck.y))
		t.eq(view.find_children("*", "Light3D", true, false).size(), 0, "no light of its own")
		var grit: Array = view.get("_grit")
		t.eq(grit.size(), ward.layout.bridges.size(), "grit for every walkway")
		view.call("frame", rec, 30.0, 0.016)
		var grit_calm := ((grit[0] as Dictionary).node as Node3D).visible
		_rag_faces(t, rags, "in a calm")
		var calm_turn := absf(((lanterns[0] as Dictionary).pivot as Node3D).rotation.z)
		var sway := rec.duplicate(true)
		sway["state"] = "swaying"
		sway["since"] = 29.0
		var widest := 0.0
		for k in 20:
			view.call("frame", sway, 29.0 + k * 0.1, 0.1)
			widest = maxf(widest, absf(((lanterns[0] as Dictionary).pivot as Node3D).rotation.z))
		t.check(not grit_calm and ((grit[0] as Dictionary).node as Node3D).visible, "grit blows in the sway and not in a calm")
		# Each rag shows its face, not its edge, to someone looking along its walkway: at rest and in the sway.
		_rag_faces(t, rags, "in the sway")
		# A screen whose snapshot still says "rising" after the rise's length draws the sway by host time (scheduled()).
		var stale := rec.duplicate(true)
		stale["state"] = "rising"
		stale["since"] = 29.0 - 2.5
		var widest_stale := 0.0
		for k in 20:
			view.call("frame", stale, 29.0 + k * 0.1, 0.1)
			widest_stale = maxf(widest_stale, absf(((lanterns[0] as Dictionary).pivot as Node3D).rotation.z))
		t.check(absf(widest_stale - widest) < 1e-4, "a rise past its length is drawn as the sway (%.2f and %.2f deg)" % [rad_to_deg(widest_stale), rad_to_deg(widest)])
		t.check(calm_turn < deg_to_rad(2.0) and widest > deg_to_rad(6.0) and widest <= deg_to_rad(GustsView.LANTERN_DEG + 1.3), "still in a calm (%.1f deg), swinging in the sway (%.1f deg)" % [rad_to_deg(calm_turn), rad_to_deg(widest)])
		var late := rec.duplicate(true)
		late["state"] = "swaying"
		late["since"] = 50.0
		view.set("played", [])
		view.call("changed", late, rec, 51.0)
		var played: Array = view.get("played")
		t.check(played.size() == 2 and played[0][0] == "wind" and absf(float(played[0][1]) - 3.5) < 0.01 and played[1][0] == "walkway" and absf(float(played[1][1]) - 3.5) < 0.01, "a screen that missed the rise starts the wind and the walkways part way in (%s)" % str(played))
		# In the rise, every walkway's own sound starts with the wind, from where the walkway is.
		view.set("played", [])
		var rising := rec.duplicate(true)
		rising["state"] = "rising"
		rising["since"] = 60.0
		view.call("changed", rising, rec, 60.2)
		played = view.get("played")
		var sounds: Array = view.get("_walkway_sounds")
		t.check(played.size() == 2 and played[1][0] == "walkway" and absf(float(played[1][1]) - 0.2) < 0.01 and sounds.size() == ward.layout.bridges.size(), "the walkways are heard from the rise's start (%s)" % str(played))
		for p: AudioStreamPlayer3D in sounds:
			t.check(p.bus == &"Effects" and is_equal_approx(p.volume_db, Sfx.BASE_DB) and p.max_db <= 0.0, "a walkway's sound plays at the mix's level")
		view.queue_free()

## Every rag's face (its strips' normal, the pivot's z axis) turned at least RAG_FACE off its rope, so it shows along
## the walkway; and it still hangs from (or lifts about) its own rope.
const RAG_FACE := 0.4
static func _rag_faces(t: T, rags: Array, when: String) -> void:
	var edge_on := 0
	var worst := 1.0
	for r: Dictionary in rags:
		var bz: Vector3 = ((r.node as Node3D).global_transform.basis.z).normalized()
		var d := absf(bz.dot((r.dir as Vector3).normalized()))
		worst = minf(worst, d)
		if d < RAG_FACE:
			edge_on += 1
	t.check(not rags.is_empty() and edge_on == 0, "%s every rag shows its face along its walkway (%d edge-on of %d, least |normal . walkway| %.2f)" % [when, edge_on, rags.size(), worst])

## The drawbridge's dressing and sound only while it is lowered; the wind and walkways muffled for an ear inside a
## house; ducked while the Rigger's creak or a door rattle plays; the stumbler hears the bang once; no two walkways in
## lockstep.
func test_gusts_view_bridge_room_and_duck(t: T) -> void:
	var ward := Ward.new(8143, Layout.options(null))
	var view: Node3D = GustsView.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(view)
	var rec := {"id": 0, "kind": "gusts", "x": 0.0, "y": 0.0, "z": 0.0, "level": 0, "yaw": 0.0, "state": "calm", "since": 0.0, "n": [40.0, 2.5, 3.0, 1, 1.0]}
	view.call("build", rec, {"ward": ward, "place": "ward"})
	var winch := int(view.get("_winch"))
	var groups: Array = view.get("_groups")
	t.check(winch >= 0 and groups.size() == ward.layout.bridges.size(), "every walkway's dressing under its own node, the drawbridge's known (%d)" % winch)
	# Raised (every Ward starts so): hidden, silent.
	ward.bridge_lowered = false
	var rising := rec.duplicate(true)
	rising["state"] = "rising"
	rising["since"] = 10.0
	view.call("changed", rising, rec, 10.1)
	view.call("frame", rising, 10.2, 0.016)
	var sounding: Array = view.get("sounding")
	t.check(not (groups[winch] as Node3D).visible and not sounding.has(winch) and sounding.size() == groups.size() - 1, "the raised drawbridge: no lantern, no rags, no dust, no sound (%s)" % str(sounding))
	ward.bridge_lowered = true
	view.call("frame", rising, 10.3, 0.016)
	view.call("changed", rising, rec, 10.3)
	sounding = view.get("sounding")
	t.check((groups[winch] as Node3D).visible and sounding.has(winch), "lowered: dressed and heard")
	# No two walkways in lockstep.
	var pitches := {}
	for p: AudioStreamPlayer3D in view.get("_walkway_sounds"):
		pitches[snappedf(p.pitch_scale, 0.001)] = true
	t.check(pitches.size() >= 3, "the walkways are a touch apart in pitch (%d values)" % pitches.size())
	# Indoors: the wind swapped for its muffled copy, the walkways muffled, at the base's values.
	var house: Variant = ward.houses[0]
	var inside: Vector3 = house.to_world(Vector3(house.areas[&"entry"].x, 0.0, house.areas[&"entry"].z))
	t.check(GustsView.inside_house(ward, inside), "the parlour's entry is inside a house")
	var mid: Vector3 = (fixed_spans(ward)[0][0] as Vector3).lerp(fixed_spans(ward)[0][1], 0.5)
	t.check(not GustsView.inside_house(ward, mid), "a walkway's middle is not")
	view.set("ear_override", inside)
	view.set("_room_next", -INF)
	view.call("frame", rising, 11.0, 0.016)
	var wind_p: AudioStreamPlayer = view.get("_wind")
	var wind_m: AudioStreamPlayer = view.get("_wind_muffled")
	var w0: AudioStreamPlayer3D = (view.get("_walkway_sounds") as Array)[0]
	t.check(bool(view.get("indoors")) and wind_p.volume_db <= -60.0 and absf(wind_m.volume_db - (Sfx.BASE_DB + linear_to_db(GustsView.MUFFLED_GAIN))) < 0.01 and is_equal_approx(w0.attenuation_filter_cutoff_hz, GustsView.MUFFLED_CUTOFF_HZ), "indoors: the wind and walkways muffled (%.1f, %.1f dB)" % [wind_p.volume_db, wind_m.volume_db])
	view.set("ear_override", mid)
	view.set("_room_next", -INF)
	view.call("frame", rising, 11.5, 0.016)
	t.check(not bool(view.get("indoors")) and absf(wind_p.volume_db - Sfx.BASE_DB) < 0.01 and wind_m.volume_db <= -60.0, "out of doors: the clear wind")
	# The duck: while the Ward view's creak (its load_sound) or a door rattle plays.
	var fake := Node.new()
	root.add_child(fake)
	var rattle := AudioStreamPlayer3D.new()
	rattle.name = "DoorRattle"
	rattle.stream = GustsView.stumble()
	fake.add_child(rattle)
	rattle.play()
	t.check(GustsView.resident_sound_playing(fake) == rattle.playing, "a door rattle playing is heard as one (%s)" % rattle.playing)
	view.set("duck_until", -INF)
	view.call("apply_levels", 12.0)
	var clear := wind_p.volume_db
	view.set("duck_until", 12.0 + GustsView.DUCK_HOLD)
	# Eased in over DUCK_RAMP by host time: part way after 0.1 s, all the way by 0.35 s; no step of more than 2.5 dB in
	# 0.05 s either way.
	var steps: Array[float] = [clear]
	var at := 12.0
	while at < 12.0 + GustsView.DUCK_HOLD + 0.6:
		at += 0.05
		view.call("apply_levels", at)
		steps.append(wind_p.volume_db)
	var worst := 0.0
	for k in range(1, steps.size()):
		worst = maxf(worst, absf(steps[k] - steps[k - 1]))
	var part: float = steps[2]
	var full: float = steps[7]
	t.check(part < clear - 1.0 and part > clear + GustsView.DUCK_DB + 1.0, "the duck eases in (%.1f dB after 0.1 s)" % (part - clear))
	t.check(absf(full - (clear + GustsView.DUCK_DB)) < 0.01, "ducked under his creak by 0.35 s (%.1f to %.1f dB)" % [clear, full])
	t.check(worst <= 2.5, "no hard step in or out (largest %.1f dB in 0.05 s)" % worst)
	t.check(absf(steps[-1] - clear) < 0.01, "and back after")
	rattle.stop()
	fake.queue_free()
	# The stumbler hears the bang once (in their own ears), a bystander at their feet.
	var cue := {"type": "dangerCue", "cue": "gust_stumble", "x": mid.x, "y": mid.y, "z": mid.z}
	view.set("ear_override", mid)
	view.set("played", [])
	view.call("event", cue, 13.0)
	var played: Array = view.get("played")
	t.check(not played.is_empty() and played[-1][0] == "bang skipped", "the stumbler's own screen does not play the bang at their feet as well (%s)" % str(played))
	view.set("ear_override", mid + Vector3(6.0, 0, 0))
	view.call("event", cue, 13.0)
	played = view.get("played")
	t.check(played[-1][0] == "bang", "a bystander hears it at the stumbler's feet")
	# The stumble asks a lurch of the stumbler's own camera (a roll and a dip forward, within the base's 6 degrees).
	var lurch: Vector2 = view.call("lurch", {"type": "dangerStumble", "playerId": "me"})
	t.check(lurch.x >= 2.0 and lurch.y >= 2.0 and lurch.x <= 6.0 and lurch.y <= 6.0, "a stumble lurches the camera (%s)" % str(lurch))
	t.eq(view.call("lurch", cue), Vector2.ZERO, "nothing else does")
	view.queue_free()

static func _rms(w: AudioStreamWAV, a: float, b: float) -> float:
	var s := 0.0
	var n := 0
	for i in range(int(a * w.mix_rate), mini(int(b * w.mix_rate), w.data.size() / 2)):
		var v := float(w.data.decode_s16(i * 2)) / 32768.0
		s += v * v
		n += 1
	return sqrt(s / maxi(1, n))

static func _peak(w: AudioStreamWAV) -> float:
	var top := 0
	for i in w.data.size() / 2:
		top = maxi(top, absi(w.data.decode_s16(i * 2)))
	return top / 32768.0

# --- live settings: each row measured ----------------------------------------------------------------

## When the n-th state change happens (or -1), with one walker, for a tuning.
static func _nth(given: Dictionary, state: StringName, nth := 0, secs := 300.0, seed_value := 8143) -> float:
	var sim := Sim.new(seed_value, given)
	var span: Array = fixed_spans(sim.ward)[0]
	run_for(sim, secs, func(at: float) -> Array: return [who("a", pacing(span, at))])
	var seen := 0
	for st: Array in sim.states:
		if StringName(st[1]) == state:
			if seen == nth:
				return float(st[0])
			seen += 1
	return -1.0

static func _count_stumbles(given: Dictionary, crowd: Callable, secs := 300.0) -> int:
	var sim := Sim.new(8143, given)
	var span: Array = fixed_spans(sim.ward)[0]
	run_for(sim, secs, func(at: float) -> Array: return crowd.call(span, at))
	return sim.stumbles().size()

func test_setting_gusts_rise(t: T) -> void:
	var a := _nth({}, &"swaying") - _nth({}, &"rising")
	var b := _nth({&"danger.gusts.rise": 4.0}, &"swaying") - _nth({&"danger.gusts.rise": 4.0}, &"rising")
	t.check(absf(a - 2.5) < 0.06 and absf(b - 4.0) < 0.06, "the rise lasts the setting (%.2f, %.2f)" % [a, b])

func test_setting_gusts_sway(t: T) -> void:
	var a := _nth({}, &"calm") - _nth({}, &"swaying")
	var b := _nth({&"danger.gusts.sway": 5.0}, &"calm") - _nth({&"danger.gusts.sway": 5.0}, &"swaying")
	t.check(absf(a - 3.0) < 0.06 and absf(b - 5.0) < 0.06, "the sway lasts the setting (%.2f, %.2f)" % [a, b])

func test_setting_gusts_first_min(t: T) -> void:
	var b := _nth({&"danger.gusts.first_min": 100.0, &"danger.gusts.first_max": 100.0}, &"rising")
	t.check(absf(b - 100.0) < 0.06, "the first rise comes at first_min when the window is closed (%.2f)" % b)

func test_setting_gusts_first_max(t: T) -> void:
	var a := _nth({&"danger.gusts.first_min": 0.0, &"danger.gusts.first_max": 0.0}, &"rising")
	var b := _nth({&"danger.gusts.first_min": 0.0, &"danger.gusts.first_max": 200.0}, &"rising")
	t.check(a < 0.1 and b > a + 1.0, "a later first_max puts the first rise later (%.2f, %.2f)" % [a, b])

func test_setting_gusts_gap_min(t: T) -> void:
	var g := {&"danger.gusts.gap_min": 90.0, &"danger.gusts.gap_max": 90.0}
	var gap := _nth(g, &"rising", 1, 400.0) - _nth(g, &"calm", 0, 400.0)
	t.check(absf(gap - 90.0) < 0.06, "the next rise comes gap_min after the sway when the window is closed (%.2f)" % gap)

func test_setting_gusts_gap_max(t: T) -> void:
	var a := _nth({&"danger.gusts.gap_min": 20.0, &"danger.gusts.gap_max": 20.0}, &"rising", 1) - _nth({&"danger.gusts.gap_min": 20.0, &"danger.gusts.gap_max": 20.0}, &"calm")
	var g := {&"danger.gusts.gap_min": 20.0, &"danger.gusts.gap_max": 200.0}
	var b := _nth(g, &"rising", 1, 600.0) - _nth(g, &"calm", 0, 600.0)
	t.check(absf(a - 20.0) < 0.06 and b > 20.5, "a wider gap_max spreads the gaps (%.2f, %.2f)" % [a, b])

func test_setting_gusts_hold_speed(t: T) -> void:
	var slow := func(span: Array, at: float) -> Array: return [who("a", pacing(span, at, 1.0))]
	t.check(_count_stumbles({}, slow) > 0, "a 1 m/s walker stumbles at today's 0.6 m/s")
	t.eq(_count_stumbles({&"danger.gusts.hold_speed": 1.2}, slow), 0, "not when the hold speed is 1.2 m/s")

func test_setting_gusts_stumble_hold(t: T) -> void:
	t.check(absf(Gusts.hold_secs(Settings.make({&"danger.gusts.stumble_hold": 0.4})) - 0.4) < 1e-6, "the hold is the setting")
	var sim := Sim.new(8143, {&"danger.gusts.stumble_hold": 0.4})
	var span: Array = fixed_spans(sim.ward)[0]
	run_for(sim, 120.0, func(at: float) -> Array: return [who("a", pacing(span, at))])
	var held: Array = sim.stumbles()
	t.check(not held.is_empty() and absf(float((held[0][2] as Array)[1]) - 0.4) < 1e-6, "the stumble asks for the setting's hold")

func test_setting_gusts_grace(t: T) -> void:
	var g := {&"danger.gusts.grace": 0.6}
	var sim := Sim.new(8143, g)
	var span: Array = fixed_spans(sim.ward)[0]
	run_for(sim, 120.0, func(at: float) -> Array: return [who("a", pacing(span, at))])
	var sway := -1.0
	for st: Array in sim.states:
		if StringName(st[1]) == &"swaying":
			sway = float(st[0])
			break
	var first: Array = sim.stumbles()
	t.check(sway >= 0.0 and not first.is_empty() and float(first[0][0]) >= sway + 0.6 - 1e-6 and float(first[0][0]) < sway + 0.7, "the first stumble waits the grace (%.2f after the sway)" % (float(first[0][0]) - sway if not first.is_empty() else -1.0))

func test_setting_gusts_on(t: T) -> void:
	t.check(_nth({}, &"rising") > 0.0, "gusts come today")
	t.eq(_nth({&"danger.gusts.on": 0.0}, &"rising"), -1.0, "none with gusts off")

func test_setting_gusts_creep_safe(t: T) -> void:
	var creep := func(span: Array, at: float) -> Array: return [who("a", pacing(span, at, 1.2), true, &"creep")]
	t.eq(_count_stumbles({}, creep), 0, "a creep across a sway never stumbles today")
	t.check(_count_stumbles({&"danger.gusts.creep_safe": 0.0}, creep) > 0, "with creep_safe 0 a creep stumbles like a walk")

func test_setting_gusts_loud(t: T) -> void:
	var sim := Sim.new(8143, {&"danger.gusts.loud": 33.0})
	var span: Array = fixed_spans(sim.ward)[0]
	run_for(sim, 120.0, func(at: float) -> Array: return [who("a", pacing(span, at))])
	var held: Array = sim.stumbles()
	t.check(not held.is_empty() and absf(float((held[0][2] as Array)[2]) - 33.0) < 1e-6, "the stumble's bang carries the setting's reach")
	var sim2 := Sim.new(8143)
	run_for(sim2, 120.0, func(at: float) -> Array: return [who("a", pacing(span, at))])
	t.check(not sim2.stumbles().is_empty() and absf(float((sim2.stumbles()[0][2] as Array)[2]) - Gusts.LOUD) < 1e-6, "today's reach")

# --- through the base, on the Ward as the host runs it --------------------------------------------------

const Host = preload("res://net/host.gd")
const HostRules = preload("res://net/host_rules.gd")
const Client = preload("res://net/client.gd")
const Transport = preload("res://net/transport.gd")
const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const Bot = preload("res://sim/bot.gd")
const Dangers = preload("res://sim/dangers.gd")

## The real Host on the Ward (its review start, the game's layout) with one trusted player placed each frame by
## `mover(now) -> Vector3`, the Rigger as the clock-lift Ward has him (no call, no web, no crawl).
class Rig:
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var client: Client
	var now := 0.0
	var mover: Callable
	var bodies: Array = []

	func _init(kinds: Array, seed_value: int, tuning: Dictionary, mover_: Callable, roam := false) -> void:
		mover = mover_
		net = Transport.MemoryNetwork.new("gusts", Transport.LinkConfig.make(0.02, 0.06, 0.0, 0.0, 0.0, 0.0))
		rules = HostRules.new(true, 1, [], true, true)
		rules.ward_layout = true
		# The game's crawling Rigger (net/host_rules.gd rigger_roam), when asked.
		rules.rigger_roam = roam
		rules.dangers = Dangers.resolve(kinds)
		var names: Array[String] = ["one"]
		host = Host.new(net.connect_peer("host"), "gusts", names, now, Callable(rules, "prepare"), Callable(rules, "step"), names)
		client = Client.new(net.connect_peer("one"), "host", "one", now)
		if not tuning.is_empty():
			host.state = Run.with_tuning(host.state, tuning)
		host.start_ward_review(seed_value)

	func ward() -> Ward:
		return host._ward_review

	func tick_for(seconds: float) -> void:
		for frame in ceili(seconds / 0.025 - 1e-6):
			now += 0.025
			net.now = now
			client.receive(now)
			var at: Vector3 = mover.call(now)
			var local := Client.LocalFrame.new()
			local.body = Move.Body.make(at.x, at.z, 0, at.y)
			client.frame(now, local)
			host.update(now)
			for p in host.state.players:
				if p.id == "one":
					bodies.append([now, Vector3(p.body.x, p.body.y, p.body.z)])

	func events(type: String) -> Array:
		var out := []
		for row in host.event_log:
			var e: Dictionary = JSON.parse_string(row.text)
			if str(e.get("type", "")) == type:
				out.append(e)
		return out

	## The Rigger's side of the Ward, as text.
	func rigger_line() -> String:
		var w := ward()
		var line := "%s %d %s %.3f %s" % [String(w.encounter), w.resident_house, String(w.phase), w.encounter_at, str(w.caught)]
		if w.roam != null:
			line += " roam %.4f %.4f %.4f %s %s" % [w.roam.at.x, w.roam.at.y, w.roam.at.z, String(w.roam.trip), w.roam.chase_id]
		return line

static func _ward_span(seed_value: int) -> Array:
	var w := Ward.new(seed_value, Layout.options(null))
	return fixed_spans(w)[0]

func test_gusts_stumble_heard_by_the_rigger_and_held(t: T) -> void:
	var seed_value := 8143
	var span := _ward_span(seed_value)
	# Walks are not heard here (rigger.steps_reach 0), so the only noise is the gust's stumble.
	var tuning := {&"rigger.steps_reach": 0.0, &"danger.gusts.first_min": 5.0, &"danger.gusts.first_max": 5.0}
	var rig := Rig.new(["gusts"], seed_value, tuning, func(at: float) -> Vector3: return pacing(span, at, 2.5))
	var stumbled := false
	var spent := 0.0
	while spent < 40.0 and not stumbled:
		rig.tick_for(0.1)
		spent += 0.1
		stumbled = not rig.events("dangerStumble").is_empty()
	if not t.check(stumbled, "a walker on a walkway stumbles in the first gust"):
		return
	var e: Dictionary = rig.events("dangerStumble")[0]
	t.eq(str(e.get("playerId", "")), "one", "the stumble is the walker's")
	var ts := float(e.get("t", 0.0))
	rig.tick_for(2.5)
	var loads := rig.events("ward_line_loaded")
	t.check(not loads.is_empty() and float(loads[0].get("t", 0.0)) >= ts - 1e-6 and float(loads[0].get("t", 0.0)) <= ts + 0.15, "the Rigger's line loads at the bang (%s)" % str(loads.slice(0, 1)))
	var cues := rig.events("dangerCue")
	t.check(not cues.is_empty() and str(cues[0].get("cue", "")) == "gust_stumble", "the bang's cue goes to every screen")
	# Held where it stumbled for the hold, then walking again.
	var held: Array = []
	var after: Array = []
	for row: Array in rig.bodies:
		var at := float(row[0])
		if at > ts + 0.1 and at < ts + Gusts.STUMBLE_HOLD - 0.1:
			held.append(row[1])
		elif at > ts + Gusts.STUMBLE_HOLD + 0.3:
			after.append(row[1])
	var still := true
	for v: Vector3 in held:
		still = still and v.distance_to(held[0]) < 1e-3
	t.check(held.size() > 10 and still, "held still for the hold (%d frames)" % held.size())
	t.check(after.size() > 4 and (after[-1] as Vector3).distance_to(after[0]) > 0.3, "and walking again after it")
	for p in rig.host.state.players:
		t.eq(String(p.status), "ok", "the stumble takes nobody down")

func test_gusts_still_crew_rigger_unchanged_and_off_is_off(t: T) -> void:
	var seed_value := 26
	var span := _ward_span(seed_value)
	var secs := 70.0 if t.quick else 140.0
	var mid: Vector3 = (span[0] as Vector3).lerp(span[1], 0.5)
	for roam: bool in [false, true]:
		_still_crew(t, seed_value, mid, secs, roam)

func _still_crew(t: T, seed_value: int, mid: Vector3, secs: float, roam: bool) -> void:
	var lines := {}
	var swayed := false
	var moved := false
	for kinds: Array in [[], ["gusts"]]:
		var rig := Rig.new(kinds, seed_value, {}, func(_at: float) -> Vector3: return mid, roam)
		var start := rig.ward().roam.at if roam and rig.ward().roam != null else Vector3.ZERO
		var trace: Array[String] = []
		for k in roundi(secs / 0.5):
			if roam and k % 40 == 10:
				# The same noise at a far house in both runs, every 20 s, so the crawling Rigger goes about while the
				# gusts blow (a still crew gives him nothing to hear).
				var site: Dictionary = rig.ward().layout.houses[(k / 40) % rig.ward().layout.houses.size()]
				rig.ward().hear_at(Vector3(float(site.x), float(site.z), float(site.y)), rig.now)
			rig.tick_for(0.5)
			var line := rig.rigger_line() + " |"
			for p in rig.host.state.players:
				line += " %s %.4f %.4f %.4f %s" % [p.id, p.body.x, p.body.y, p.body.z, p.status]
			trace.append(line)
			if not kinds.is_empty() and rig.host.state.dangers != null:
				for r: Dictionary in rig.host.state.dangers.records:
					swayed = swayed or StringName(r["state"]) == &"swaying"
		lines[kinds.size()] = trace
		if roam:
			t.check(rig.ward().roam != null, "the crawling Rigger is on")
			moved = moved or (rig.ward().roam != null and rig.ward().roam.at.distance_to(start) > 1.0)
		if kinds.is_empty():
			t.check(rig.host.state.dangers == null, "off: the run has no dangers")
		else:
			t.check(rig.events("dangerStumble").is_empty(), "a still crew never stumbles")
	t.check(swayed, "the gusts blew while the crew stood still")
	var first := -1
	for k in (lines[0] as Array).size():
		if lines[0][k] != lines[1][k]:
			first = k
			break
	t.check(first < 0, "a still crew%s: the Rigger and the crew the same with gusts on and off (first difference at %d)" % [" (the crawling Rigger)" if roam else "", first])
	if roam:
		t.check(moved, "the crawling Rigger went about his rounds meanwhile")

## On every other floor the kind places nothing: a run with it enabled is the run without it, tick for tick.
func test_gusts_nothing_off_the_ward(t: T) -> void:
	var secs := 20.0 if t.quick else 60.0
	for seed: String in ["dg5-off-1", "dg5-off-2"]:
		var off := _bot_run(seed, [], secs)
		var on := _bot_run(seed, ["gusts"], secs)
		var first := -1
		for k in off.size():
			if off[k] != on[k]:
				first = k
				break
		t.check(first < 0, "%s: identical with gusts enabled off the Ward (first difference at tick %d)" % [seed, first])

static func _bot_run(seed: String, kinds: Array, secs: float) -> PackedStringArray:
	var ids: Array[String] = ["a", "b"]
	var rules := HostRules.new(true, 1, Places.FULL, false, false, true)
	rules.dangers = Dangers.resolve(kinds)
	var s := rules.prepare(Run.create_run(seed, ids, Places.FULL))
	var bots: Array = []
	for n in ids.size():
		bots.append(Bot.create_bot(s.plan, ids[n], "%s:bots" % seed, 0.3 + 0.3 * n))
	var out := PackedStringArray()
	for _k in roundi(secs / DT):
		var ins: Array[Run.PlayerInput] = []
		for n in ids.size():
			var p := s.players[n]
			var b: Bot.Bot = bots[n]
			if p.status == &"ok":
				Bot.step_bot(s.plan, b, DT, s.orderly.body)
				ins.append(Run.PlayerInput.make(p.id, b.body, 1.65, b.yaw, b.pitch, Bot.BOT_HFOV_DEG, Bot.BOT_VFOV_DEG))
		var r := rules.step(s, ins, DT)
		s = r.state
		var line := "%.3f %s" % [s.t, s.phase]
		for p in s.players:
			line += " %s %s %.4f,%.4f" % [p.id, p.status, p.body.x, p.body.z]
		for e in r.events:
			line += " " + str(e.get("type", ""))
		line += " R%d" % (s.dangers.records.size() if s.dangers != null else 0)
		out.append(line)
	return out

# --- a real client and host on the Ward (as tests/test_dangers_net.gd and tests/prop_ward_walk_net.gd) ---------

const WalkNet = preload("res://tests/prop_ward_walk_net.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Session = preload("res://net/session.gd")
const RoomClient = preload("res://net/room_client.gd")
const PlayLink = preload("res://client/play_link.gd")
const WardFloor = preload("res://client/ward/floor.gd")
const Main = preload("res://client/main.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")
const NET_DT := 1.0 / 60.0

class Seat extends RoomClient:
	func _init(c: Client, id: String) -> void:
		client = c
		my_id = id
		status = "running"
		run_on = true
	func poll(now_: float) -> void:
		_now = now_
		client.receive(now_)
	func frame(now_: float, local: Client.LocalFrame) -> Client.Frame:
		return client.frame(now_, local)

class NetScreen:
	var id := ""
	var link: PlayLink
	var floor: WardFloor = null
	var f := 0.0
	var yaw := 0.0
	var sprint := false

## The Ward as the full-deck room plays it on floor 6 (the crawling Rigger on), with gusts enabled, two networked
## screens walking by the main game's own player path and the Ward's walker (prop_ward_walk_net.gd's Rig, with the
## dangers set before the host is made).
class NetRig:
	var net: Transport.MemoryNetwork
	var host: Host
	var rules: HostRules
	var screens: Array[NetScreen] = []
	var now := 0.0
	var host_step := 0.0
	var _last := Vector3.INF

	func _init(run_seed: String, config: Transport.LinkConfig, tuning: Dictionary) -> void:
		var lr := LocalRoom.new()
		lr.open_local(run_seed, "Tester", true)
		lr.late_archive_root = ""
		lr.ward_place = true
		lr.start_playtest(HostRules.WARD_DEPTH)
		rules = lr.rules
		lr.leave()
		rules.dangers = Dangers.resolve(["gusts"])
		net = Transport.MemoryNetwork.new(run_seed, config)
		var roster: Array[String] = ["ann", "bob"]
		host = Host.new(net.connect_peer("host"), run_seed, roster, now, Callable(rules, "prepare"), Callable(rules, "step"), [])
		for p in host.state.players:
			host.place_player(p.id, p.body)
		host.enable_late_floors("")
		host.state = Run.with_tuning(host.state, tuning)
		for id in roster:
			var c := Client.new(net.connect_peer(id), "host", id, now, Session.INTERP_DELAY, Session.INPUT_INTERVAL)
			c.floor_deck = rules.deck
			c.garden_dense = host.state.garden_search
			c.draw_in_dark = true
			var s := NetScreen.new()
			s.id = id
			s.link = PlayLink.new(Seat.new(c, id), false)
			screens.append(s)

	func ward() -> Ward:
		return host._ward_review

	func frame() -> void:
		now += NET_DT
		net.now = now
		host.update(now)
		for s in screens:
			s.link.step(now, {"dt": NET_DT, "f": s.f, "r": 0.0, "sprint": s.sprint, "yaw": s.yaw, "pitch": 0.0, "use": false, "hfov": 90.0, "vfov": 70.0})
			_ward_frame(s)
		var hb := host_body("ann")
		if _last.is_finite() and hb.is_finite():
			host_step = maxf(host_step, hb.distance_to(_last))
		_last = hb

	func _ward_frame(s: NetScreen) -> void:
		var c := s.link.client()
		var latest: Variant = c.latest if c != null else null
		if not Main.ward_native_on(latest):
			return
		var block: Dictionary = latest["ward"]
		if s.floor == null:
			s.floor = WardFloor.new()
			s.floor.setup(int(block["seed"]), false, c.events.size(), block.get("layout"))
			s.link.walker = s.floor.walk
		var at := Vector3(s.link.body.x, s.link.body.y, s.link.body.z) if s.link.body != null else Vector3.ZERO
		s.floor.update(block, c.clock.host_time(now), s.link.my_id(), at, latest["players"], c.events, {})
		for row: Dictionary in latest["players"]:
			if str(row["id"]) == s.link.my_id() and s.link.body != null:
				s.link.body = s.floor.reconcile(s.link.body, row["body"], c._seq, c._host_tank_seq, s.link.frame != null and s.link.frame.placed != null)
				break

	func host_body(id: String) -> Vector3:
		var b: Move.Body = host._players[id].body
		return Vector3(b.x, b.y, b.z) if b != null else Vector3.INF

	func feet(s: NetScreen) -> Vector3:
		return Vector3(s.link.body.x, s.link.body.y, s.link.body.z) if s.link.body != null else Vector3.INF

	func close() -> void:
		for s in screens:
			if s.floor != null:
				s.floor.free()
				s.floor = null

## Walks screen `s` along `path` (W held, yaw to each waypoint); `each` after every frame. False if not there in time.
static func _net_walk(rig: NetRig, s: NetScreen, path: Array[Vector3], each: Callable, max_frames := 2400) -> bool:
	var k := 0
	var frames := 0
	while k < path.size() and frames < max_frames:
		var at := rig.feet(s)
		var d := Vector2(path[k].x - at.x, path[k].z - at.z)
		if d.length() < 0.15:
			k += 1
			continue
		s.yaw = atan2(-d.x, -d.y)
		s.f = 1.0
		rig.frame()
		frames += 1
		each.call()
	s.f = 0.0
	return k >= path.size()

## A walker sprinting up and down the walkway nearest the lift through a gust: their own screen stands where the host
## holds them for the stumble and moves on from there with no jump; and if the crawling Rigger catches them, his rear
## reached their screen first, and he caught them where their own screen had them.
static func _net_stumble(t: T, delay: float) -> void:
	var tag := "%d ms each way" % roundi(delay * 1000.0)
	var tuning := {&"danger.gusts.first_min": 4.0, &"danger.gusts.first_max": 4.0, &"danger.gusts.gap_min": 20.0, &"danger.gusts.gap_max": 20.0}
	var rig := NetRig.new("dg5-net", Transport.LinkConfig.make(delay), tuning)
	for i in ceili(1.0 / NET_DT):
		rig.frame()
	var ann := rig.screens[0]
	var bob := rig.screens[1]
	var w := rig.ward()
	if not t.check(w != null and ann.floor != null and bob.floor != null and ann.link.body != null and rig.host.state.dangers != null, "%s: the Ward with gusts is on for a networked client" % tag):
		rig.close()
		return
	# The walkway whose end is nearest the lift's door.
	var door := w.lift_door()
	var best: Array = []
	for span: Array in fixed_spans(w):
		if best.is_empty() or minf((span[0] as Vector3).distance_to(door), (span[1] as Vector3).distance_to(door)) < minf((best[0] as Vector3).distance_to(door), (best[1] as Vector3).distance_to(door)):
			best = span
	var near: Vector3 = best[0] if (best[0] as Vector3).distance_to(door) < (best[1] as Vector3).distance_to(door) else best[1]
	var far: Vector3 = best[1] if near == best[0] else best[0]
	var a: Vector3 = near.lerp(far, 0.2)
	var b: Vector3 = near.lerp(far, 0.8)
	# Bob steps out too, so the lift leaves them on the floor and the weather starts.
	_net_walk(rig, bob, WalkNet.route(bob.floor.model, rig.feet(bob), [door + Vector3(-0.4, 0, 2.0)] as Array[Vector3]), func() -> void: pass)
	if not t.check(_net_walk(rig, ann, WalkNet.route(ann.floor.model, rig.feet(ann), [a] as Array[Vector3]), func() -> void: pass), "%s: ann walks onto the walkway" % tag):
		rig.close()
		return
	var rec := {"until": INF, "held": false, "worst": 0.0, "frames": 0, "release": Vector3.INF, "jump": 0.0, "prev": Vector3.INF,
		"after": 0.0, "pull": 0.0, "hjump": 0.0, "hprev": Vector3.INF, "rear_seen": -1.0, "caught": -1.0, "caught_gap": 0.0, "seen": 0, "logs": rig.host.event_log.size()}
	var c := ann.link.client()
	rec.seen = c.events.size()
	# The friend's side (bob, on the gallery by the lift): the weather his screen is told, the bang and the stumble
	# events it gets, and where his screen draws ann, by the host time it draws.
	var friend := {"ts": INF, "cue": Vector3.INF, "host_cue": Vector3.INF, "drawn": [], "weather": {"host": [], "ann": [], "bob": []}}
	var bc := bob.link.client()
	var weather := func(list: Array, block: Variant) -> void:
		var rows: Array = (block as Dictionary).get("r", []) if block is Dictionary else []
		for r: Dictionary in rows:
			if str(r.get("kind", "")) != "gusts":
				continue
			var key := "%s@%.3f" % [str(r["state"]), float(r["since"])]
			if list.is_empty() or list[-1] != key:
				list.append(key)
	var each := func() -> void:
		var hn := c.clock.host_time(rig.now)
		var me := rig.feet(ann)
		if is_inf(float(rec.until)):
			for i in range(int(rec.logs), rig.host.event_log.size()):
				var e: Dictionary = JSON.parse_string(rig.host.event_log[i].text)
				if str(e.get("type", "")) == "dangerStumble" and str(e.get("playerId", "")) == "ann":
					rec.until = float(e.get("until", INF))
					friend.ts = float(e.get("t", INF))
				elif str(e.get("type", "")) == "dangerCue" and str(e.get("cue", "")) == "gust_stumble":
					friend.host_cue = Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0)))
			rec.logs = rig.host.event_log.size()
		# The weather: the host's record, and what each screen was told.
		if rig.host.state.dangers != null:
			for r: Dictionary in rig.host.state.dangers.records:
				var key := "%s@%.3f" % [String(r["state"]), float(r["since"])]
				var hl: Array = friend.weather.host
				if hl.is_empty() or hl[-1] != key:
					hl.append(key)
		weather.call(friend.weather.ann, (c.latest as Dictionary).get("dangers") if c.latest is Dictionary else null)
		weather.call(friend.weather.bob, (bc.latest as Dictionary).get("dangers") if bc.latest is Dictionary else null)
		var bf: Client.Frame = bob.link.frame
		if bf != null and float(rec.caught) < 0.0:
			for row: Dictionary in bf.players:
				if str(row.get("id", "")) == "ann" and row.get("body") is Move.Body:
					var ab: Move.Body = row["body"]
					(friend.drawn as Array).append([bf.render_time, Vector3(ab.x, ab.y, ab.z)])
		var block: Variant = (c.latest as Dictionary).get("dangers") if c.latest is Dictionary else null
		var first_held := false
		if DangerFx.block_holds(block, "ann", hn):
			first_held = not bool(rec.held)
			rec.held = true
			rec.frames = int(rec.frames) + 1
			rec.worst = maxf(float(rec.worst), me.distance_to(rig.host_body("ann")))
		elif bool(rec.held):
			if not (rec.release as Vector3).is_finite():
				rec.release = me
			rec.after = maxf(float(rec.after), me.distance_to(rec.release))
		# Until a catch (the web carries a caught player off, as it always does).
		var hb := rig.host_body("ann")
		if first_held and (rec.prev as Vector3).is_finite():
			# The base's pull back to the held spot when the screen learns of the hold (BASE-ROUND3: at most a snapshot
			# trip's worth of the player's own pace).
			rec.pull = me.distance_to(rec.prev)
		elif (rec.prev as Vector3).is_finite() and float(rec.caught) < 0.0 and not (w.webbed.has("ann") or w.caught.has("ann")):
			rec.jump = maxf(float(rec.jump), me.distance_to(rec.prev))
			rec.hjump = maxf(float(rec.hjump), hb.distance_to(rec.hprev))
		rec.prev = me
		rec.hprev = hb
		for i in range(int(rec.seen), c.events.size()):
			var e: Dictionary = c.events[i]
			if str(e.get("type", "")) == "ward_rear" and str(e.get("id", "")) == "ann" and float(rec.rear_seen) < 0.0:
				rec.rear_seen = hn
		rec.seen = c.events.size()
		if float(rec.caught) < 0.0 and (w.webbed.has("ann") or w.caught.has("ann")):
			rec.caught = rig.host.state.t
			rec.caught_gap = me.distance_to(rig.host_body("ann"))
	# Sprint up and down the walkway until a catch or 60 s of host time.
	var leg := 0
	ann.sprint = true
	# (Kept sprinting after the stumble: three loud steps out of doors start the crawling Rigger's chase, so a catch can
	# come, and the test sees whether his rear reached the sprinter's screen first.)
	while rig.host.state.t < 60.0 and float(rec.caught) < 0.0:
		_net_walk(rig, ann, [b if leg % 2 == 0 else a] as Array[Vector3], each, 600)
		leg += 1
	ann.sprint = false
	t.check(is_finite(float(rec.until)), "%s: a sprinter on the walkway stumbled in the gust" % tag)
	t.check(int(rec.frames) > 10, "%s: their screen is told of the hold (%d frames held)" % [tag, int(rec.frames)])
	t.check(float(rec.worst) <= 0.03, "%s: while held, their own screen stands where the host holds them (at most %.3f m off)" % [tag, float(rec.worst)])
	t.check(float(rec.jump) <= 0.6, "%s: their screen never jumps, through the hold and at its end (largest move between frames %.2f m)" % [tag, float(rec.jump)])
	t.check(float(rec.pull) <= 0.3 + 5.5 * (2.0 * delay + 0.1), "%s: pulled back to the held spot by at most a snapshot trip of a sprint (%.2f m)" % [tag, float(rec.pull)])
	t.check(float(rec.hjump) <= 0.5, "%s: the host's body never jumps (largest move between frames %.2f m)" % [tag, float(rec.hjump)])
	t.check(float(rec.after) > 1.0 or float(rec.caught) >= 0.0, "%s: after it, they move on (%.2f m)" % [tag, float(rec.after)])
	if float(rec.caught) >= 0.0:
		t.check(float(rec.rear_seen) >= 0.0 and float(rec.rear_seen) <= float(rec.caught) - 0.5, "%s: the Rigger's rear reached their screen before his catch (rear seen %.2f, caught %.2f)" % [tag, float(rec.rear_seen), float(rec.caught)])
		t.note("%s: the crawling Rigger reared (seen on the sprinter's screen at %.2f) and caught them at %.2f" % [tag, float(rec.rear_seen), float(rec.caught)])
		t.check(float(rec.caught_gap) <= 1.2, "%s: caught where their own screen had them (%.2f m off)" % [tag, float(rec.caught_gap)])
	else:
		t.note("%s: the Rigger made no catch on the sprinter in this run" % tag)
	_friend_saw(t, tag, friend, bc, float(rec.until))
	rig.close()

## What the friend's screen (bob, on the gallery) got of ann's stumble and of the weather.
static func _friend_saw(t: T, tag: String, friend: Dictionary, bc: Client, until: float) -> void:
	# The same weather on both screens as on the host: every state and the host time it began, in the host's order.
	var host: Array = friend.weather.host
	var at := -1
	var in_order := true
	for key: String in friend.weather.bob:
		var k := host.find(key)
		in_order = in_order and k > at
		at = maxi(at, k)
	var n := mini((friend.weather.ann as Array).size(), (friend.weather.bob as Array).size())
	t.check(n >= 3 and in_order and (friend.weather.ann as Array).slice(0, n) == (friend.weather.bob as Array).slice(0, n), "%s: both screens are told the same gusts as the host, state and start time (%s)" % [tag, str((friend.weather.bob as Array).slice(0, 4))])
	# The bang and the stumble reach the friend's screen, the bang from where the host made it.
	var cue := Vector3.INF
	var stumble_until := INF
	for e: Dictionary in bc.events:
		if str(e.get("type", "")) == "dangerCue" and str(e.get("cue", "")) == "gust_stumble" and not cue.is_finite():
			cue = Vector3(float(e.get("x", 0.0)), float(e.get("y", 0.0)), float(e.get("z", 0.0)))
		elif str(e.get("type", "")) == "dangerStumble" and str(e.get("playerId", "")) == "ann" and is_inf(stumble_until):
			stumble_until = float(e.get("until", INF))
	var host_cue: Vector3 = friend.host_cue
	t.check(cue.is_finite() and host_cue.is_finite() and cue.distance_to(host_cue) < 1e-3, "%s: the friend's screen gets the bang at ann's feet (%s, host %s)" % [tag, str(cue), str(host_cue)])
	t.check(is_finite(stumble_until) and absf(stumble_until - until) < 1e-3, "%s: and the stumble, with the host's end (%.3f)" % [tag, stumble_until])
	# Drawn on the friend's screen, ann moves before the stumble and stands still through the hold (today's length), by the host time
	# the friend's screen draws (so the stop comes with the bang, one delay late on both).
	var ts := float(friend.ts)
	var before: Array = []
	var held: Array = []
	for row: Array in friend.drawn:
		var rt := float(row[0])
		if rt >= ts - 0.6 and rt <= ts - 0.1:
			before.append(row[1])
		elif rt >= ts + 0.1 and rt <= ts + Gusts.STUMBLE_HOLD - 0.1:
			held.append(row[1])
	var spread := 0.0
	for v: Vector3 in held:
		spread = maxf(spread, v.distance_to(held[0]))
	var moved := (before[-1] as Vector3).distance_to(before[0]) if before.size() > 1 else 0.0
	t.check(before.size() > 5 and moved > 1.0, "%s: the friend sees ann running before it (%.2f m in half a second)" % [tag, moved])
	t.check(held.size() > 10 and spread <= 0.03, "%s: and stopped dead through the hold (%d frames, at most %.3f m)" % [tag, held.size(), spread])

func test_gusts_stumble_held_on_their_own_screen(t: T) -> void:
	WalkNet._with_deck(func() -> void:
		_net_stumble(t, 0.0)
		_net_stumble(t, 0.2))
