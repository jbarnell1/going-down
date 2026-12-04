# MOVE2: the host never refuses an honest fall off a Hanging Ward walkway. Sixty seeded Wards, six walks off every
# walkway span (half of them straight, half turning at a random rate), each walked by the screen's own walk
# (client/ward/floor.gd walk, a frame at a time, an input every third frame). At the fall the screen sends its lip
# (floor.gd fall_lip_new) and then the fall; the host takes the lip by its usual walk rule (net/host.gd ward_reach) and
# checks the fall from it (sim/ward/state.gd fall_from). Every fall is taken, and the host's landing is the screen's
# (the same outcome, within the wire's tolerance). A lip out over the drop, or a landing that is not one step off the
# lip, is refused.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Footing = preload("res://sim/ward/footing.gd")
const Host = preload("res://net/host.gd")
const Move = preload("res://sim/move.gd")
const WardFloor = preload("res://client/ward/floor.gd")
const WardRoute = preload("res://client/ward/route.gd")

const SEEDS := 60
const TRIES := 6

static func _v(b: Move.Body) -> Vector3:
	return Vector3(b.x, b.y, b.z)

static func _q(v: Vector3) -> Vector3:
	return Vector3(snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01))

func test_every_honest_fall_is_taken(t: T) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var falls := 0
	var refused := 0
	var turning := 0
	var disagree := 0
	var liars := 0
	var liars_taken := 0
	var first_bad := ""
	var first_liar := ""
	var screen := WardFloor.new()
	for k in SEEDS:
		var w := Ward.new(5000 + k * 101, {"stairs": 1})
		w.open_edges = true
		screen.model = w
		for span: Dictionary in w.footing.spans:
			if span.shortcut:
				continue
			var a: Vector3 = span.from
			var b: Vector3 = span.to
			for trial in TRIES:
				var p := a.lerp(b, rng.randf_range(0.1, 0.9))
				var y := w.footing.walking_height(Vector2(p.x, p.z), p.y, false)
				if not is_finite(y):
					continue
				var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
				var side := Vector2(-dir.y, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)
				var straight := trial % 2 == 0
				var ang := atan2(side.y, side.x) + (0.0 if straight else rng.randf_range(-1.2, 1.2))
				var turn := 0.0 if straight else rng.randf_range(-3.0, 3.0)
				var speed := 3.0 if rng.randf() < 0.6 else 5.0
				var body := Move.Body.make(snappedf(p.x, 0.01), snappedf(p.z, 0.01), 0, y)
				var held := _q(_v(body))
				screen.fall_lip_new = null
				for f in 120:
					var dt := 1.0 / 60.0
					ang += turn * dt
					var m := Vector2(cos(ang), sin(ang)) * speed * dt
					var next := screen.walk(body, m.x, m.y, false, true)
					if next.y < body.y - Footing.MAX_STEP_UP:
						falls += 1
						if not straight:
							turning += 1
						var claim := _v(next)
						var taken := false
						var lip := _v(screen.fall_lip_new) if screen.fall_lip_new != null else held
						screen.fall_lip_new = null
						if Host.ward_reach(w, held, lip):
							var land := w.fall_from(lip, claim)
							if land.is_finite():
								taken = true
								if Vector2(land.x - claim.x, land.z - claim.z).length() > 0.12 or w.fall_outcome(lip.y, land) != screen.fall_outcome:
									disagree += 1
						if not taken:
							refused += 1
							if first_bad == "":
								first_bad = "seed %d held %s lip %s fall to %s" % [5000 + k * 101, str(held), str(lip), str(claim)]
						# Liars: a landing 0.8 m farther out than one step off the lip, and a lip out over the drop.
						var out := Vector2(claim.x - lip.x, claim.z - lip.z).normalized()
						liars += 1
						var far := w.fall_from(lip, claim + Vector3(out.x, 0.0, out.y) * 0.8)
						if far.is_finite():
							liars_taken += 1
							if first_liar == "":
								first_liar = "far: lip %s claim %s took %s" % [str(lip), str(claim + Vector3(out.x, 0.0, out.y) * 0.8), str(far)]
						# (only where that really is over the drop: no walker stands there)
						var air := _q(Vector3(claim.x, lip.y, claim.z) + Vector3(out.x, 0.0, out.y) * 0.5)
						if not w.walk_clear(air, air):
							liars += 1
						if not w.walk_clear(air, air) and Host.ward_reach(w, held, air):
							liars_taken += 1
							if first_liar == "":
								first_liar = "air: held %s at %s" % [str(held), str(_q(Vector3(claim.x, lip.y, claim.z) + Vector3(out.x, 0.0, out.y) * 0.5))]
						break
					body = next
					if f % 3 == 2:
						held = _q(_v(body))
	screen.free()
	t.note("falls %d (turning %d), refused %d, landings that disagree %d, false claims %d taken %d" % [falls, turning, refused, disagree, liars, liars_taken])
	t.check(falls > 1500 and turning > 700, "thousands of falls walked (%d, %d turning)" % [falls, turning])
	t.eq(refused, 0, "no honest fall refused (first: %s)" % first_bad)
	t.eq(disagree, 0, "the host's landing is the screen's")
	t.check(liars > 1000, "false claims tried (%d)" % liars)
	t.eq(liars_taken, 0, "no false claim taken (first: %s)" % first_liar)

## With the edges shut (move.leaps 0) the walk is what it was: the lip is the end, and nothing is a fall.
func test_shut_edges_walk_as_before(t: T) -> void:
	var w := Ward.new(5000, {"stairs": 1})
	var moved := 0
	for span: Dictionary in w.footing.spans:
		var a: Vector3 = span.from
		var y := w.footing.walking_height(Vector2(a.x, a.z), a.y, false)
		if not is_finite(y):
			continue
		var at := Vector3(a.x, y, a.z)
		for d in 16:
			var m := Vector2.from_angle(d * PI / 8.0) * 0.4
			var both := w.walk_lip(at, m)
			if both[0] != both[1] or both[0] != w.walk(at, m) or w.fall_from(at, both[0] + Vector3(0, -3.0, 0)).is_finite():
				moved += 1
	t.eq(moved, 0, "shut: walk_lip is walk, and no fall is taken")

## MOVE2: with the edges open, a scripted walker's way (client/ward/route.gd, the test channel's wardroute and the
## scripted playthroughs) never takes a fall: every step of it drops at most a step's height.
func test_routes_never_take_a_fall(t: T) -> void:
	var routes := 0
	var drops := 0
	for k in 3:
		var w := Ward.new(5000 + k * 101, {"stairs": 1})
		w.open_edges = true
		var start := w.lift_door() + Vector3(0.0, 0.0, 1.5)
		start.y = w.footing.walking_height(Vector2(start.x, start.z), start.y, false)
		for p: Dictionary in w.hang_points:
			var goal: Vector3 = p.at
			var way: Array = WardRoute.find(w, start, Vector2(goal.x, goal.z), 0.45, 40000)
			if way.is_empty():
				continue
			routes += 1
			var prev := start
			for q: Vector3 in way:
				if q.y < prev.y - Footing.MAX_STEP_UP - 0.05:
					drops += 1
				prev = q
	t.check(routes >= 6, "routes found (%d)" % routes)
	t.eq(drops, 0, "no step of a route is a fall")
