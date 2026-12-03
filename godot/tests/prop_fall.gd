# MOVE1, stage 2 (UNFINISHED: the Ward's walk model only; not yet wired to a screen or to the host). Open edges on the
# Hanging Ward (sim/ward/state.gd open_edges, walk(..., careful), fall_outcome). Checked here over seeded Wards:
#   1. off, a walker stepping sideways off every walkway's middle is held on the deck, as before;
#   2. on and creeping, the same: creep holds you at the lip;
#   3. on and walking, the walker falls: the walk ends lower than a step, either on a surface a walker stands on there
#      (the feet where the footing says) or in the depths; and every fall has exactly one outcome by its height.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Footing = preload("res://sim/ward/footing.gd")

const SEEDS := 24

func test_walking_off_a_walkway(t: T) -> void:
	var tried := 0
	var held_off := 0
	var held_creep := 0
	var fell := 0
	var honest := 0
	var outcomes := {&"stumble": 0, &"down": 0, &"web": 0}
	for k in SEEDS:
		var w := Ward.new(7001 + k * 37)
		for span: Dictionary in w.footing.spans:
			if span.shortcut:
				continue
			var a: Vector3 = span.from
			var b: Vector3 = span.to
			var mid := a.lerp(b, 0.5)
			var dir := Vector2(b.x - a.x, b.z - a.z).normalized()
			var side := Vector2(-dir.y, dir.x)
			var y := w.footing.walking_height(Vector2(mid.x, mid.z), mid.y, false)
			if not is_finite(y):
				continue
			var start := Vector3(mid.x, y, mid.z)
			for sg: float in [1.0, -1.0]:
				var motion := side * sg * 1.2
				tried += 1
				w.open_edges = false
				var off := w.walk(start, motion)
				if absf(off.y - start.y) <= Footing.MAX_STEP_UP:
					held_off += 1
				w.open_edges = true
				var creep := w.walk(start, motion, true)
				if creep == off:
					held_creep += 1
				var on := w.walk(start, motion)
				w.open_edges = false
				if on.y < start.y - Footing.MAX_STEP_UP:
					fell += 1
					var o := w.fall_outcome(start.y, on)
					outcomes[o] = int(outcomes[o]) + 1
					var stands := not is_finite(w.footing.height_at(Vector2(on.x, on.z), false)) or absf(w.footing.height_at(Vector2(on.x, on.z), false) - on.y) < 1e-6
					if stands:
						honest += 1
	t.note("%d steps off walkways on %d Wards: fell %d (%s)" % [tried, SEEDS, fell, str(outcomes)])
	t.check(tried > SEEDS * 4, "not vacuous: steps tried (%d)" % tried)
	t.eq(held_off, tried, "edges closed: every step off is held on the deck")
	t.eq(held_creep, tried, "edges open but creeping: held at the lip, exactly as closed")
	t.check(fell > tried / 2, "edges open and walking: most steps off a walkway's middle fall (%d of %d)" % [fell, tried])
	t.eq(honest, fell, "every fall ends on a standing surface or in the depths")
	t.eq(int(outcomes[&"stumble"]) + int(outcomes[&"down"]) + int(outcomes[&"web"]), fell, "every fall has exactly one outcome")

func test_fall_outcomes_by_height(t: T) -> void:
	var w := Ward.new(7001)
	# A point on the lift's house floor (a standing surface), and one far out over nothing.
	var h: Dictionary = w.layout.houses[0]
	var on := Vector3(float(h.x), float(h.z), float(h.y))
	var y0 := on.y
	t.eq(w.fall_outcome(y0 + 1.0, on), &"stumble", "1 m onto a floor: a stumble")
	t.eq(w.fall_outcome(y0 + 2.0, on), &"down", "2 m onto a floor: down")
	t.eq(w.fall_outcome(y0 + 4.5, on), &"web", "4.5 m: the web")
	t.eq(w.fall_outcome(y0 + 1.0, Vector3(9999.0, y0, 9999.0)), &"web", "over nothing: the web")

func test_the_rigger_hears_a_fall(t: T) -> void:
	var heard := 0
	var tried := 0
	for k in 8:
		var w := Ward.new(7001 + k * 37)
		w.web = true
		w.phase = &"away"
		var span: Dictionary = w.footing.spans[0]
		var a: Vector3 = span.from
		var at := a + Vector3(0.0, -Ward.WEB_DROP, 0.0)
		var events: Array[Dictionary] = []
		var o := w.fell("p1", a, at, 10.0, events)
		tried += 1
		var kinds: Array[String] = []
		for e in events:
			kinds.append(str(e["kind"]))
		if kinds.size() > 2 or (kinds.size() == 2 and not kinds.has("contact")):
			heard += 1
		t.check(kinds[0] == "fell", "seed %d: the fall is told first (%s)" % [k, str(kinds)])
		if o == &"web":
			t.check(w.webbed.has("p1") and w.caught.has("p1") and kinds.has("contact"), "seed %d: into the web as his catch takes a player" % k)
	t.eq(heard, tried, "every fall out on a walkway brings a noise the Rigger hears")

## Inside the houses (their stairs solid, as the game's rooms have them): random walks on every storey with the edges
## open. Every fall is one of the three, ends where a walker stands (or in the web), and the short ones exist.
func test_falls_inside_houses(t: T) -> void:
	var outcomes := {&"stumble": 0, &"down": 0, &"web": 0}
	var bad := 0
	var walks := 0
	for k in 10:
		var w := Ward.new(9100 + k * 13, {"stairs": 1})
		w.open_edges = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 9100 + k
		for house in w.houses:
			var origin := house.to_world(Vector3.ZERO)
			for n in 60:
				var b := house.floor_bounds
				var lx := rng.randf_range(b.position.x, b.end.x)
				var lz := rng.randf_range(b.position.y, b.end.y)
				for support: float in house.locally_supported(Vector3(lx, 0.0, lz)):
					var p := house.to_world(Vector3(lx, support, lz))
					var y := w.footing.walking_height(Vector2(p.x, p.z), p.y, false)
					if not is_finite(y) or absf(y - p.y) > 0.01 or not w.walk_clear(Vector3(p.x, y, p.z), Vector3(p.x, y, p.z)):
						continue
					var start := Vector3(p.x, y, p.z)
					var ang := rng.randf() * TAU
					var end := w.walk(start, Vector2(cos(ang), sin(ang)) * 1.5)
					walks += 1
					if end.y < start.y - Footing.MAX_STEP_UP:
						var o := w.fall_outcome(start.y, end)
						outcomes[o] = int(outcomes[o]) + 1
						var h := w.footing.walking_height(Vector2(end.x, end.z), end.y, false)
						if o != &"web" and not (is_finite(h) and absf(h - end.y) < 0.01 and w.walk_clear(end, end)):
							bad += 1
	t.note("%d walks inside houses: falls %s" % [walks, str(outcomes)])
	t.check(walks > 300, "not vacuous: walks (%d)" % walks)
	t.check(int(outcomes[&"stumble"]) + int(outcomes[&"down"]) > 0, "short falls exist inside houses (%s)" % str(outcomes))
	t.eq(bad, 0, "every stumble or down ends where a walker stands")
