# NEAR1: the last metres of a run on the Reactor are heard as somebody coming nearer (client/station_crew_view.gd near_db,
# _near_step). What is worked out is the level at the ear as the engine has it for a step player (client/sfx.gd: inverse
# distance from 3 m, nothing at 30, never over the file's own level); the last test adds up the files' own samples.
extends RefCounted

const T = preload("res://tests/t.gd")
const Crew = preload("res://client/station_crew_view.gd")
const Way = preload("res://client/dangers/way_heard.gd")
const Station = preload("res://sim/station.gd")
const StationTest = preload("res://tests/test_station_view.gd")
const LEVER := "res://assets/sfx/recreation/payroll/lever.wav"

const EYE := 1.65
const WAS_DB := -6.0

## Takes the steps the four ask for in place of the sound code.
class Ear extends Node:
	var steps: Array = []
	func step_at(pos: Vector3, gain_db: float) -> void:
		steps.append([pos, gain_db])

class Place:
	var crew: Node3D
	var cam: Camera3D
	var ear := Ear.new()
	func _init() -> void:
		var root := (Engine.get_main_loop() as SceneTree).root
		crew = Crew.new()
		root.add_child(crew)
		crew._cue_at = 0.0
		crew.sfx = ear
		cam = Camera3D.new()
		root.add_child(cam)
		cam.current = true
		cam.global_position = Vector3(0, EYE, 0)
	## One step of figure i at `at`: [where it sounds from, gain].
	func step(i: int, at: Vector3, state := "pursuing") -> Array:
		ear.steps.clear()
		crew.states[i] = state
		crew._last[i] = at
		crew._steps[i] = 0.0
		crew._sound(i, state, 1.0, at)
		return ear.steps[0] if not ear.steps.is_empty() else []
	func drop() -> void:
		cam.free()
		crew.free()
		ear.free()

static func _db(x: float) -> float:
	return 20.0 * log(maxf(x, 1e-6)) / log(10.0)

## The level at the ear of a step from `put` at `gain`, over its file.
static func _level(put: Vector3, gain: float) -> float:
	var d := put.distance_to(Vector3(0, EYE, 0))
	return minf(0.0, Sfx.BASE_DB + gain + _db(3.0 / d)) + _db(1.0 - d / 30.0)

static func _at(d: float, deg: float) -> Vector3:
	return Vector3(sin(deg_to_rad(deg)), 0, -cos(deg_to_rad(deg))) * d

func test_it_grows_over_the_last_metres_and_not_before(t: T) -> void:
	var p := Place.new()
	var now := {}
	var was := {}
	for k in range(1, 281):
		var d := 0.1 * k
		var at := _at(d, 40.0)
		var got := p.step(0, at)
		now[k] = _level(got[0], got[1])
		was[k] = _level(at + Vector3(0, 0.05, 0), WAS_DB)
		if d >= 6.0:
			t.check(is_equal_approx(float(got[1]), WAS_DB) and (got[0] as Vector3).is_equal_approx(at + Vector3(0, 0.05, 0)), "%.1f m off it is as it was (%s)" % [d, got])
		t.check(float(now[k]) >= float(was[k]) - 1e-3, "never quieter than it was (%.1f m)" % d)
		if k > 5:   # (within half a metre it is beside the ear: the same to a quarter of a dB)
			t.check(float(now[k]) <= float(now[k - 1]) + 1e-3, "nearer is never quieter (%.1f m: %.2f dB, %.2f at %.1f m)" % [d, now[k], now[k - 1], d - 0.1])
			t.check(float(now[k - 1]) - float(now[k]) <= 1.0, "and it grows smoothly (%.1f m)" % d)
	t.note("dB at the ear over the file, before and now: " + ", ".join([80, 60, 45, 30, 20, 15, 10].map(func(k: int) -> String: return "%.1f m %.1f %.1f" % [0.1 * k, was[k], now[k]])))
	t.check(float(was[60]) - float(was[30]) > -7.0, "it was 6 dB from 6 m to 3")
	t.check(float(now[30]) - float(now[60]) >= 15.0, "from 6 m to 3 m it grows by 15 dB or more (%.1f)" % (float(now[30]) - float(now[60])))
	t.check(float(now[45]) - float(now[60]) >= 5.0 and float(now[30]) - float(now[45]) >= 5.0, "5 dB or more of it on either side of 4.5 m (%.1f, %.1f)" % [float(now[45]) - float(now[60]), float(now[30]) - float(now[45])])
	t.check(float(now[10]) - float(now[30]) >= 1.5, "and on to the ear (%.1f)" % (float(now[10]) - float(now[30])))
	p.drop()

func test_only_who_runs(t: T) -> void:
	var p := Place.new()
	for d: float in [1.0, 2.5, 4.0, 7.0]:
		for state: String in ["searching", "standing", "crawling", "lying"]:
			t.check(p.step(0, _at(d, 40.0), state).is_empty(), "%s, %.1f m off: no loud step" % [state, d])
			t.check(is_equal_approx(p.crew._breath[0].volume_db, Sfx.BASE_DB), "%s: the breath is as it was" % state)
			if state == "crawling":
				var fall := _db(2.0 / d) + _db(1.0 - d / 14.0) if d <= 3.0 else Crew.drag_db(d)
				t.check(absf(p.crew._crawl[0].volume_db - minf(3.0, Sfx.BASE_DB + fall)) < 0.01, "the drag %.1f m off is as it was (%.2f dB)" % [d, p.crew._crawl[0].volume_db])
				var side: float = p.crew._crawl[0].global_position.x / d
				t.check(absf(side - lerpf(sin(deg_to_rad(40.0)), pow(sin(deg_to_rad(40.0)), 0.7), smoothstep(0.3, 1.5, d))) < 0.01, "and from where it was (%.3f)" % side)
	p.drop()

func test_of_two_the_nearer_is_the_louder(t: T) -> void:
	var p := Place.new()
	for row: Array in [[1.5, 1.5], [1.9, 3.1], [2.9, 3.0], [4.0, 5.5]]:
		p.step(1, _at(row[1], -60.0))
		var a := p.step(0, _at(row[0], 30.0))
		var b := p.step(1, _at(row[1], -60.0))
		t.check(absf(float(a[1]) - (WAS_DB + Crew.near_db(row[0]))) < 1e-3, "the nearest has it whole (%s)" % [row])
		t.check(absf(float(b[1]) - (WAS_DB + maxf(0.0, Crew.near_db(row[1]) - 3.0))) < 1e-3, "the other 3 dB less, and never less than it had (%s: %.2f)" % [row, b[1]])
	# One that no longer runs is not counted.
	p.crew.states[0] = "searching"
	t.check(absf(float(p.step(1, _at(3.0, -60.0))[1]) - (WAS_DB + Crew.near_db(3.0))) < 1e-3, "beside one that searches the runner has it whole")
	p.drop()

func test_its_side_can_be_told(t: T) -> void:
	var p := Place.new()
	for yaw: float in [0.0, 1.1, -2.4]:
		p.cam.rotation = Vector3(-0.3, yaw, 0)
		for d: float in [1.6, 2.0, 3.0]:
			for deg: float in [10.0, 30.0, 45.0, 90.0, 150.0]:
				for hand: float in [1.0, -1.0]:
					var at := _at(d, hand * deg - rad_to_deg(yaw))
					var put: Vector3 = p.step(0, at)[0]
					var lead := -hand * Way.lead(p.cam.global_position, yaw, put, 1.0)
					var plain := -hand * Way.lead(p.cam.global_position, yaw, at, 1.0)
					t.check(lead >= plain - 1e-3, "%.0f degrees aside at %.1f m: %.1f dB between the ears, it was %.1f" % [deg, d, lead, plain])
					if deg == 30.0:
						t.check(lead >= 3.8, "30 degrees aside at %.1f m: the side is told (%.1f dB, it was %.1f)" % [d, lead, plain])
					t.check(absf(Vector2(put.x, put.z).length() - d) < 0.01, "as far off as it is")
	p.drop()

func test_behind_a_wall_the_way_counts(t: T) -> void:
	var round_about := 0
	var open := 0
	var cam := Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(cam)
	cam.current = true
	for seed_i in (2 if t.quick else 6):
		var fp := Station.generate_station("near-%d" % seed_i, 7)
		var level := StationTest._level(fp)
		var crew: Node3D = StationTest._view(level).get("crew")
		cam.current = true
		for cy in fp.height:
			for cx in fp.width:
				if (cx * 5 + cy * 3) % 7 != 0 or not Way.Floor.is_walkable(fp, 0, cx, cy):
					continue
				for off: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 0)]:
					if not Way.Floor.is_walkable(fp, 0, cx + off.x, cy + off.y):
						continue
					var at := Vector3(Station.wc(cx), 0.05, Station.wc(cy))
					cam.global_position = Vector3(Station.wc(cx + off.x), EYE, Station.wc(cy + off.y))
					var straight := Vector2(at.x - cam.global_position.x, at.z - cam.global_position.z).length()
					var got: Dictionary = crew._near_step(0, at)
					var from := Way.heard(fp, cam.global_position, at + Vector3(0, 1, 0))
					var way := Vector2(from.x - cam.global_position.x, from.z - cam.global_position.z).length()
					if Way._sees(fp, cam.global_position, at + Vector3(0, 1, 0)):
						open += 1
						t.check(absf(float(got["more"]) - Crew.near_db(straight)) < 1e-3, "in the open it is as near as it is")
					elif way >= 6.0:
						round_about += 1
						t.check(absf(float(got["more"])) < 1e-3, "%.1f m off through a wall and %.1f m to walk: as it was (%.1f dB more)" % [straight, way, got["more"]])
		level.free()
	cam.free()
	t.check(open > 20 and round_about > 5, "both were seen often enough (%d open, %d behind a wall)" % [open, round_about])

## `path`'s samples, the first `secs` of it.
static func _samples(path: String, secs: float) -> PackedVector2Array:
	var play := (load(path) as AudioStream).instantiate_playback()
	play.start(0.0)
	return play.mix_audio(1.0, int(secs * AudioServer.get_mix_rate()))

## The same after the engine's distance filter: a shelf from 5 kHz up, 24 dB down for one that is not heard at all and flat for
## one at its file's own level (`level`, before what the 30 metres take).
static func _dulled(of: PackedVector2Array, level: float) -> PackedVector2Array:
	var g := db_to_linear(-24.0 * (1.0 - minf(1.0, db_to_linear(level))))
	var w := TAU * 5000.0 / AudioServer.get_mix_rate()
	var c := cos(w)
	var s := sqrt(g) * sin(w)
	var n := (g + 1.0) - (g - 1.0) * c + s
	var b0 := g * ((g + 1.0) + (g - 1.0) * c + s) / n
	var b1 := -2.0 * g * ((g - 1.0) + (g + 1.0) * c) / n
	var b2 := g * ((g + 1.0) + (g - 1.0) * c - s) / n
	var a1 := 2.0 * ((g - 1.0) - (g + 1.0) * c) / n
	var a2 := ((g + 1.0) - (g - 1.0) * c - s) / n
	var out := PackedVector2Array()
	var x1 := Vector2.ZERO
	var x2 := Vector2.ZERO
	var y1 := Vector2.ZERO
	var y2 := Vector2.ZERO
	for x in of:
		var y := x * b0 + x1 * b1 + x2 * b2 - y1 * a1 - y2 * a2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out.append(y)
	return out

## How far the engine turns a sound at `put` down for the left and the right ear, both sides of its pan for two speakers.
static func _ears(put: Vector3, level: float) -> Vector2:
	var lead := Way.lead(Vector3(0, EYE, 0), 0.0, put, 1.0)
	var left := 1.0 / (1.0 + db_to_linear(-lead) ** 2)
	return Vector2(sqrt(left), sqrt(1.0 - left)) * db_to_linear(level)

# Two that run in beside somebody whose lever goes over: every take of the step with every other, begun with the lever and up to
# 0.4 s after it (its clack is loudest a third of a second in).
func test_two_and_a_lever_stay_under_the_limiter(t: T) -> void:
	var p := Place.new()
	p.step(1, _at(1.5, -45.0))
	var a := p.step(0, _at(1.5, 45.0))
	var b := p.step(1, _at(1.5, -45.0))
	p.drop()
	var ga := _ears(a[0], _level(a[0], a[1]))
	var gb := _ears(b[0], _level(b[0], b[1]))
	var at := Vector3(0, 1.0, -0.8)   # an effect's player: 3 m, nothing at 20, never over its file (client/dangers/kind_view.gd)
	var far := at.distance_to(Vector3(0, EYE, 0))
	var gl := _ears(at, minf(0.0, Sfx.BASE_DB + _db(3.0 / far)) + _db(1.0 - far / 20.0))
	var takes: Array[PackedVector2Array] = []
	var others: Array[PackedVector2Array] = []
	for k in 4:
		var file := _samples("res://assets/sfx/player/step_%d.ogg" % (k + 1), 0.2)
		takes.append(_dulled(file, _level(a[0], a[1])))
		others.append(_dulled(file, _level(b[0], b[1])))
	var lever := _samples(LEVER, 0.65)
	var rate := AudioServer.get_mix_rate()
	var one := 0.0
	var clunk := 0.0
	for v in lever:
		clunk = maxf(clunk, maxf(absf(v.x * gl.x), absf(v.y * gl.y)))
	var over := 0
	var all := 0
	var most := 0.0
	for x in 4:
		for v in takes[x]:
			one = maxf(one, maxf(absf(v.x * ga.x), absf(v.y * ga.y)))
		for y in 4:
			for late: float in ([0.3, 0.35] if t.quick else [0.0, 0.1, 0.2, 0.25, 0.3, 0.32, 0.34, 0.36, 0.38, 0.4]):
				var from := int(late * rate)
				var peak := 0.0
				for n in takes[x].size():
					var sum := takes[x][n] * ga + others[y][n] * gb + lever[n + from] * gl
					peak = maxf(peak, maxf(absf(sum.x), absf(sum.y)))
				most = maxf(most, peak)
				all += 1
				over += int(_db(peak) > Sfx.MASTER_CEILING)
	t.note("into the limiter at most: the lever %.1f dBFS, a step 1.5 m off %.1f, two and the lever %.1f (%d of %d over)" % [_db(clunk), _db(one), _db(most), over, all])
	t.check(_db(clunk) > -12.0 and _db(one) > -12.0, "there was something to add up")
	t.check(over == 0, "two running steps and a lever stay under the limiter's %.1f dBFS (%.1f)" % [Sfx.MASTER_CEILING, _db(most)])
