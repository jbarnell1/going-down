# PZ4, the counterweight's live settings (sim/settings.gd danger.counterweight.*), each shown to do what its row says. The
# rules are tests/prop_counterweight.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Settings = preload("res://sim/settings.gd")
const Rules = preload("res://sim/dangers/counterweight.gd")
const Prop = preload("res://tests/prop_counterweight.gd")

func test_the_games_own_numbers(t: T) -> void:
	for row: Array in [[Rules.S_HOLD, Rules.HOLD], [Rules.S_THUD, Rules.THUD_LOUD], [Rules.S_CREAK, Rules.CREAK_LOUD], [Rules.S_PAY, Rules.PAY], [Rules.S_MIN, Rules.WALK_MIN], [Rules.S_MAX, Rules.WALK_MAX]]:
		t.eq(Settings.today(row[0]), row[1], "%s: the row says what the rules use" % row[0])

func test_setting_counterweight_hold(t: T) -> void:
	for hold: float in [10.0, 80.0]:
		var sim := Prop.Sim.new("pz4-1", ["a"], {String(Rules.S_HOLD): hold})
		sim.throw("a")
		var thrown := float((sim.rec["n"] as Array)[6])
		sim.away("a")
		while Rules.bags_on(sim.rec) > 0 and sim.t < thrown + 130.0:
			sim.tick()
		t.check(absf(sim.t - Prop.DT - thrown - hold) < Prop.DT + 1e-6, "a bag stays on as long as it is set to (%.0f s, %.2f)" % [hold, sim.t - Prop.DT - thrown])

static func _loud(sim: Prop.Sim) -> Array:
	return sim.said(&"noise").map(func(n: Array) -> float: return n[2][1])

func test_setting_counterweight_thud_loud(t: T) -> void:
	for loud: float in [25.0, 0.0]:
		var sim := Prop.Sim.new("pz4-1", ["a"], {String(Rules.S_THUD): loud})
		sim.throw("a")
		sim.away("a")
		sim.secs(Rules.HOLD + 1.0)
		t.eq(_loud(sim).filter(func(l: float) -> bool: return l > 0.0), [25.0, 25.0] if loud > 0.0 else [], "a bag landing and the bags sliding back carry as far as they are set to (%s)" % loud)

func test_setting_counterweight_creak_loud(t: T) -> void:
	for loud: float in [30.0, 0.0]:
		var sim := Prop.Sim.new("pz4-1", ["a"], {String(Rules.S_CREAK): loud})
		sim.on_plate("a")
		sim.secs(2.0)
		sim.away("a")
		sim.secs(2.0)
		t.eq(_loud(sim).filter(func(l: float) -> bool: return l > 0.0), [30.0, 30.0] if loud > 0.0 else [], "a step on and a step off carry as far as they are set to (%s)" % loud)

func test_setting_counterweight_pay(t: T) -> void:
	for drawers: float in [1.0, 6.0]:
		var sim := Prop.Sim.new("pz4-1", ["a", "b"], {String(Rules.S_PAY): drawers})
		sim.throw("a")
		sim.throw("a")
		sim.secs(2.5)
		sim.at_load("b")
		sim.press("b", Rules.TAKE)
		sim.tick()
		t.eq(sim.said(&"found").map(func(a: Array) -> float: return a[2][1]), [drawers], "%s drawers' worth is asked for" % drawers)

## The walk between the ends of the counterweight of Ward `i`, as the placement reckons it (seconds), or -1 for none.
static func _walk(i: int, given: Dictionary) -> float:
	var ward := Prop.ward_of("pz4-%d" % i)
	var recs := Prop.place_on(ward, "pz4-%d" % i, Settings.make(given))
	if recs.is_empty():
		return -1.0
	var rec := recs[0]
	var a: int = rec["k"]["houses"][0]
	var b: int = rec["k"]["houses"][1]
	var far: float = Rules.outdoor_ways(ward)[a][b]
	for e: Array in [[a, Vector3(rec["x"], rec["y"], rec["z"])], [b, Rules.under_of(rec)]]:
		var home: Prop.House = ward.houses[e[0]]
		var at := home.to_local(e[1])
		far += Rules.indoor_way(home, home.area_at(at + Vector3.UP * 1.25), Vector2(at.x, at.z))
	return far / Rules.PACE

func _walks(t: T, given: Dictionary) -> Array:
	var out: Array = range(20 if t.quick else 40).map(func(i: int) -> float: return _walk(i, given)).filter(func(s: float) -> bool: return s >= 0.0)
	t.check(out.size() >= 4, "(%d Wards have one)" % out.size())
	return out

func test_setting_counterweight_walk_min(t: T) -> void:
	var near := _walks(t, {String(Rules.S_MIN): 4.0})
	var far := _walks(t, {String(Rules.S_MIN): 17.0})
	t.check(far.min() >= 17.0 - 0.1, "none nearer than it is set to (%.1f s)" % far.min())
	t.check(near.min() < 17.0, "(there are nearer ones: %.1f s)" % near.min())

func test_setting_counterweight_walk_max(t: T) -> void:
	var near := _walks(t, {String(Rules.S_MAX): 11.0})
	var far := _walks(t, {String(Rules.S_MAX): 40.0})
	t.check(near.max() <= 11.0 + 0.1, "none farther than it is set to (%.1f s)" % near.max())
	t.check(far.max() > 11.0, "(there are farther ones: %.1f s)" % far.max())
