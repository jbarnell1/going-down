extends RefCounted
## AV12: the Clinic's own light and shade (client/clinic_shade.gd), looks only. One floor seed is lit the same on every
## screen; a few landmarks stand out and what lies between them is dimmer, but no spot is darker than the far side was;
## the corridors go lit pool, dark gap, lit pool, far from as dark as the lights-out, and the Orderly stands out in them as
## much as before;
## the register and the bed count's beds are lit, the beds all alike; one ceiling lamp throws shadows and no lamp, mesh
## or material pass is added; the lobby and the dark are as they were; and no other place changes.
## Round 3: no stamped stains on corridor walls, less of the walls' and the ceiling's own light in Forward+ alone, and made
## a piece at a time it is the same.

const T = preload("res://tests/t.gd")
const Run = preload("res://sim/run.gd")
const Clinic = preload("res://sim/clinic.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const AnnexPlan = preload("res://sim/annex.gd")
const Dangers = preload("res://sim/dangers.gd")
const BedCount = preload("res://sim/dangers/bed_count.gd")
const HostRules = preload("res://net/host_rules.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Shade = preload("res://client/clinic_shade.gd")
const Flush = preload("res://client/clinic_floor_dress.gd")
const ClinicDress = preload("res://client/clinic_dress.gd")
const L = preload("res://tests/clinic_light.gd")
const BuildAhead = preload("res://client/build_ahead.gd")

static func _built(fp: Variant, plain := false, shadows := true) -> Level:
	Shade.off = plain
	var level := Level.new()
	level.shadows = shadows
	level.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	Shade.off = false
	level.set_light_level(1.0)
	level.set_emergency(0.0)
	return level

static func _plans(t: T) -> Array:
	var out: Array = []
	for i in (2 if t.quick else 6):
		for sk: StringName in [Clinic.RING, Clinic.SPINE]:
			out.append(["av12-%d %s" % [i, sk], Clinic.generate_clinic("av12-%d" % i, 1 + i % 2, 0, 0, sk)])
	return out

## [the plan, what its screens are told of the dangers] of a Clinic with a bed count, everybody out of the car.
static func _with_beds(seed: String) -> Array:
	var r := HostRules.new(false, 1, [], false, false, true)
	r.dangers = Dangers.resolve(["bed_count"])
	var s := r.prepare(Run.create_run(seed, ["a", "b"]))
	for _i in 2:
		var ins: Array[Run.PlayerInput] = []
		for p in s.players:
			ins.append(Run.PlayerInput.make(p.id, Move.body_at_cell(s.plan, s.plan.landing), 1.65, 0.0, 0.0, 90.0, 70.0))
		s = r.step(s, ins, 0.05).state
	return [s.plan, Dangers.block(s)]

static func _beds(block: Variant) -> Array:
	var out: Array = []
	if block is Dictionary:
		for r: Variant in (block as Dictionary).get("r", []):
			if r is Dictionary and str(r.get("kind", "")) == "bed_count":
				out.append(r)
	return out

static func _picture(lv: Level) -> String:
	var k: Shade = Shade.of(lv)
	var lamps := PackedStringArray()
	for i in lv.main_lights.size():
		var l := lv.main_lights[i]
		lamps.append("%s %.5f %.5f %s" % [l.light_color, l.light_energy, lv._base_energy[i], l.shadow_enabled])
	return "%s %s %s %d" % [str(k._map).md5_text(), str(k._touch).md5_text(), str(lamps).md5_text(), k.shadow_lamp]

static func _best(lv: Level, level: int, x: float, z: float, h: float) -> float:
	var p := Vector3(x, level * Level.LH + h, z)
	var s := 0.0
	for n: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		s = maxf(s, L.lamp_light(lv, p, n, level == 0))
	return s

func test_the_same_floor_is_lit_the_same(t: T) -> void:
	for sd: String in ["av12-same", "alpha"]:
		var got := _with_beds(sd)
		var a := _built(got[0])
		var b := _built(got[0])
		t.eq(_picture(a), _picture(b), sd + ": two screens light the floor the same")
		Flush.keep_clear(a, got[1])
		Flush.keep_clear(b, got[1])
		t.eq(_picture(a), _picture(b), sd + ": and once the dangers are known")
		var other := _built(Clinic.generate_clinic(sd + "-other", 1))
		t.check(_picture(other) != _picture(a), sd + ": another floor is lit differently")
		a.free()
		b.free()
		other.free()

func test_one_lamp_throws_shadows_and_none_is_added(t: T) -> void:
	for f: Array in _plans(t):
		var on := _built(f[1])
		var was := _built(f[1], true)
		var low := _built(f[1], false, false)
		var k: Shade = Shade.of(on)
		var shadowed: Array[int] = []
		for i in on.main_lights.size():
			if on.main_lights[i].shadow_enabled:
				shadowed.append(i)
		t.check(shadowed == ([k.shadow_lamp] as Array[int]), "%s: one lamp throws shadows (%s, picked %d)" % [f[0], shadowed, k.shadow_lamp])
		for a in k.lamps:
			if int(a.i) == k.shadow_lamp:
				t.check(a.what == "ward" and bool(a.steady), "%s: it is a steady lamp at a ward's entrance (%s)" % [f[0], a.what])
		var some := 0
		for l in low.main_lights:
			some += int(l.shadow_enabled)
		t.eq(some, 0, "%s: none where the light setting has shadows off" % f[0])
		t.eq(on.main_lights.size(), was.main_lights.size(), "%s: as many lamps as before" % f[0])
		t.eq(on.get_child_count(), was.get_child_count(), "%s: nothing is added to the floor" % f[0])
		var same := true
		for i in on.get_child_count():
			var x := on.get_child(i) as MeshInstance3D
			var y := was.get_child(i) as MeshInstance3D
			if x != null and (y == null or x.mesh.get_surface_count() != y.mesh.get_surface_count() or x.get_aabb() != y.get_aabb() or x.cast_shadow != y.cast_shadow):
				same = false
		t.check(same, "%s: every mesh is where it was, with as many surfaces" % f[0])
		on.free()
		was.free()
		low.free()

## In the part of the floor between the lobby and the far side: more contrast between lit and dim than before, and no
## spot where a player walks darker than a dim spot of the far side already was.
func test_landmarks_stand_out_and_nowhere_is_black(t: T) -> void:
	for f: Array in _plans(t):
		var on := _built(f[1])
		var was := _built(f[1], true)
		var k: Shade = Shade.of(on)
		var far: Array[float] = []
		var least := INF
		var at := ""
		for level in 2:
			for y in on.H:
				for x in on.W:
					if not on.walkable(level, x, y):
						continue
					var c := on.cell_center(level, x, y)
					var tt := on.corruption(level, x, y)
					# What a wall here shows at 1.5 m: the lamps, the ambient and the wall's own light.
					var p := Vector3(c.x, level * Level.LH + 1.5, c.z)
					var amb := L.AMBIENT_ENERGY * L.lum(L.AMBIENT)
					if tt > 0.6:
						far.append(_best(was, level, c.x, c.z, 1.5) + amb + L.own_light(was.mat_wall, tt))
					if tt < 0.5:
						var here := k.here(p, Vector3.ZERO)
						var v := _best(on, level, c.x, c.z, 1.5) + amb + L.own_light(on.mat_wall, maxf(tt, here.y * Shade.LET_GO)) * here.x
						if v < least:
							least = v
							at = "%d %d,%d" % [level, x, y]
		far.sort()
		if far.size() > 20:
			var dim := far[far.size() / 10]
			t.check(least >= dim, "%s: the darkest spot of the good side (%s) %.3f, a dim one of the far side as it was %.3f" % [f[0], at, least, dim])
		var marks: Array[float] = []
		var rest: Array[float] = []
		for a in k.lamps:
			if float(a.t) > Shade.CLEAN_TO and float(a.t) < 0.5:
				(marks if a.what in ["ward", "station"] else rest).append(on._base_energy[int(a.i)])
		rest.sort()
		marks.sort()
		if not marks.is_empty() and rest.size() > 6:
			t.check(marks[0] >= rest[rest.size() / 4] * 1.5, "%s: the weakest landmark's lamp %.2f, a dim lamp %.2f" % [f[0], marks[0], rest[rest.size() / 4]])
		t.note("%s: darkest %.3f; landmarks %d" % [f[0], least, marks.size()])
		on.free()
		was.free()

## The corridors' pattern (round 2). Away from the lift neighbouring lamps are out in pairs, never more than two in a row in
## a line of lamps, with a strong lamp beyond both ends; the walls and the old panels there are dark with them.
func test_corridors_have_dark_gaps_between_strong_pools(t: T) -> void:
	var why := 0
	var all := 0
	for f: Array in _plans(t):
		var on := _built(f[1])
		var k: Shade = Shade.of(on)
		t.check(k.gaps.size() >= 1, "%s: %d gaps" % [f[0], k.gaps.size()])
		var lamp := {}
		for a in k.lamps:
			var c: Vector2i = a.cell
			lamp[[int(a.level), c]] = a
		var walls_ := INF
		var far: Array[float] = []
		var where := ""
		var panels := 0.0
		for g in k.gaps:
			all += 1
			why += int(str(g.why) != "")
			var level := int(g.level)
			var axis: Vector2i = g.axis
			var side := Vector2i(axis.y, axis.x)
			var name := "%s: the gap at %d %s" % [f[0], level, g.from]
			for lane in (2 if g.wide else 1):
				var from: Vector2i = g.from as Vector2i + side * lane
				# Along this line of lamps: how many are dark in a row, and the first live one beyond on either side.
				var row := 0
				for way: Vector2i in [axis, -axis]:
					var c := from if way == axis else from - axis
					while on.kind(level, c.x, c.y) == "corridor":
						if on._want_panel(level, c.x, c.y):
							var a: Dictionary = lamp.get([level, c], {})
							if not a.is_empty() and on._base_energy[int(a.i)] > float(a.built) * 0.3:
								t.check(on._base_energy[int(a.i)] >= float(a.built) * 0.99, "%s: the lamp beyond it at %s burns strong (%.2f of %.2f)" % [name, c, on._base_energy[int(a.i)], a.built])
								break
							row += 1
							if not a.is_empty():
								panels = maxf(panels, ((a.panel as ShaderMaterial).get_shader_parameter("color") as Color).v)
						c += way
				t.eq(row, 2, "%s: two lamps of the line are out" % name)
				# Its walls against the walls of the pools beside it, where both halves have one.
				for o: Vector2i in [side, -side]:
					var dark := 0.0
					for i: int in [1, 2]:
						var c := from + axis * i
						if L.edge(on, level, c.x, c.y, o) == "wall":
							dark = maxf(dark, L.wall_seen(on, {"lv": level, "x": c.x, "y": c.y, "o": o, "t": on.corruption(level, c.x, c.y)}, 1.5))
					for pool: Array in [[-3, -2, -1], [4, 5, 6]]:
						var bright := 0.0
						for i: int in pool:
							var c := from + axis * i
							if on.kind(level, c.x, c.y) == "corridor" and L.edge(on, level, c.x, c.y, o) == "wall":
								bright = maxf(bright, L.wall_seen(on, {"lv": level, "x": c.x, "y": c.y, "o": o, "t": on.corruption(level, c.x, c.y)}, 1.5))
						if dark <= 0.0 or bright <= 0.0:
							continue
						if on.corruption(level, from.x, from.y) >= 0.6:
							# The far side's walls never had light of their own: only its few lamps make the difference there.
							far.append(bright / dark)
						elif bright / dark < walls_:
							walls_ = bright / dark
							where = "%d %s, corruption %.2f" % [level, g.from, on.corruption(level, from.x, from.y)]
		t.check(walls_ >= 2.0, "%s: a pool's wall is at least %.2f times as bright as the gap's beside it" % [f[0], walls_])
		far.sort()
		var middle := far[far.size() / 2] if not far.is_empty() else 9.0
		t.check(middle >= 1.4, "%s: on the far side mostly %.2f times" % [f[0], middle])
		t.check(panels <= 0.2, "%s: the panels of its lamps look off (%.2f)" % [f[0], panels])
		t.note("%s: %d gaps, pool to gap at least %.2f at %s, on the far side mostly %.2f, at least %.2f" % [f[0], k.gaps.size(), walls_, where, middle, far[0] if not far.is_empty() else 9.0])
		on.free()
	t.check(why * 2 >= all, "%d of %d gaps are at a doorway, the stairs or a turn" % [why, all])

## Whoever looks along a long corridor sees more than one gap: in every line of lamps of 17 cells and more (away from the
## lift, where a gap may be) two of them, from 9 cells on one, and never many lit lamps in a row. Where the register, a hiding
## place, a wall somebody is seen against or lamps built dead leave no room it may miss that, in few corridors only.
func test_long_corridors_have_a_rhythm(t: T) -> void:
	var lines := 0
	var few := 0
	var none := 0
	var long_runs := 0
	var longest := 0
	var worst := PackedStringArray()
	for i in (6 if t.quick else 20):
		for sk: StringName in [Clinic.RING, Clinic.SPINE]:
			var on := _built(Clinic.generate_clinic("av12-l%d" % i, 1 + i % 3, 0, 0, sk))
			var burns := {}
			for a in (Shade.of(on) as Shade).lamps:
				if on._base_energy[int(a.i)] > float(a.built) * 0.3:
					burns[[int(a.level), a.cell]] = true
			for level in 2:
				for axis: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					for y in on.H:
						for x in on.W:
							var c := Vector2i(x, y)
							if not _corridor_on(on, level, c, Vector2i.ZERO) or _corridor_on(on, level, c, -axis):
								continue
							var cells := 0
							var gaps := 0
							var dark := 0
							var lit := 0
							var run := 0
							while true:
								if on.dist[on.pidx(level, c.x, c.y)] >= 8 and on.corruption(level, c.x, c.y) >= 0.2:
									cells += 1
									if on._want_panel(level, c.x, c.y):
										if burns.has([level, c]):
											dark = 0
											lit += 1
											run = maxi(run, lit)
										else:
											dark += 1
											lit = 0
											gaps += int(dark == 2)
								if not _corridor_on(on, level, c, axis):
									break
								c += axis
							if cells < 9:
								continue
							lines += 1
							longest = maxi(longest, run)
							long_runs += int(run > 4)
							if gaps < (2 if cells >= 17 else 1):
								few += 1
								none += int(gaps == 0)
								worst.append("l%d %s %d (%d,%d) %s: %d cells, %d" % [i, sk, level, x, y, axis, cells, gaps])
			on.free()
	t.check(lines > 60, "%d lines of lamps" % lines)
	t.check(few * 100 <= lines * FEW, "%d of %d have fewer gaps than their length asks for (%s)" % [few, lines, ", ".join(worst.slice(0, 6))])
	t.check(none * 100 <= lines * NONE, "%d of %d have none" % [none, lines])
	t.check(long_runs * 100 <= lines * LONG_RUNS, "%d of %d have more than four lit lamps in a row, the longest %d" % [long_runs, lines, longest])
	t.note("%d lines of lamps: %d short of gaps, %d without, %d with more than four lit in a row (longest %d)" % [lines, few, none, long_runs, longest])

## Percent of the corridors that may fall short.
const FEW := 20
const NONE := 5
const LONG_RUNS := 12

static func _corridor_on(on: Level, level: int, c: Vector2i, v: Vector2i) -> bool:
	var d := c + v
	if d.x < 0 or d.y < 0 or d.x >= on.W or d.y >= on.H or on.kind(level, c.x, c.y) != "corridor" or on.kind(level, d.x, d.y) != "corridor":
		return false
	return v == Vector2i.ZERO or not L.edge(on, level, c.x, c.y, v) in ["wall", "door"]

## No gap by the lift, at the register or a bed, or where one stands to get into a hiding place.
func test_no_gap_where_light_is_needed(t: T) -> void:
	var gaps := 0
	for i in (4 if t.quick else 12):
		var got := _with_beds("av12-b%d" % i)
		var on := _built(got[0])
		Flush.keep_clear(on, got[1])
		var k: Shade = Shade.of(on)
		# Few hiding places are in corridors: so every stretch that might have become a gap is looked at, not the chosen ones only.
		var all: Array[Dictionary] = []
		for w in k._corridors:
			all.append_array(w.could)
		for g in k.gaps:
			t.check(all.has(g), "av12-b%d: a gap is one of the stretches looked at" % i)
		for g in all:
			gaps += int(k.gaps.has(g))
			var level := int(g.level)
			for c: Vector2i in g.cells:
				var at := on.cell_center(level, c.x, c.y)
				var name := "av12-b%d: the gap at %d %s" % [i, level, c]
				t.check(on.dist[on.pidx(level, c.x, c.y)] >= 8 and on.corruption(level, c.x, c.y) >= 0.2, name + " is not by the lift")
				for h in on.hides:
					var to := Vector2(h.front) * 0.01
					if int(h.level) == level and on.kind(level, floori(to.x / Level.S), floori(to.y / Level.S)) == "corridor":
						t.check(to.distance_to(Vector2(at.x, at.z)) >= 3.9, name + " is not at a hiding place")
			if not k.gaps.has(g):
				continue
			for r: Dictionary in _beds(got[1]):
				for n: int in g.out:
					var c: Vector2i = k.lamps[n].cell
					t.check(int(r.level) != level or Vector2((c.x + 0.5) * Level.S - float(r.x), (c.y + 0.5) * Level.S - float(r.z)).length() >= 5.9, "av12-b%d: no lamp near the register or a bed is out" % i)
		on.free()
	t.check(gaps >= 4, "%d gaps checked" % gaps)

## The Orderly is a dark figure, seen by what is behind it: along a gap's corridor, from the eye of whoever it is after, 6, 10
## and 15 m off, in the gap and in the pools beside it, its outline stands out at least as much as before this pass.
## Whoever is chased runs in the Orderly's own line of lamps or in the one beside it. In its own line it stands out at
## least as much as before at every place. From the other line it is seen at a slant, against the gap's own side wall and
## past a doorway into a room, and both are darker than they were: there it may lose some, seldom (at most ACROSS percent
## of those views), and never more than a quarter. Measured on 12 floors: 1.5 percent, the least 0.77.
const ACROSS := 3
const ACROSS_LEAST := 0.75

func test_the_orderly_stands_out_as_much_as_before(t: T) -> void:
	var n := {"gap": 0, "pool": 0, "across": 0}
	var less := 0
	var least := INF
	for f: Array in _plans(t):
		var on := _built(f[1])
		var was := _built(f[1], true)
		var worst := INF
		var at := ""
		var k: Shade = Shade.of(on)
		for g in k.gaps:
			var axis := Vector2(g.axis as Vector2i)
			var over := Vector2(axis.y, axis.x)
			var level := int(g.level)
			for lanes: Array in ([[0, 0], [1, 1], [0, 1], [1, 0]] if g.wide else [[0, 0]]):
				for spot: float in [-2.0, 1.5, 5.0]:
					var p := (Vector2(g.from as Vector2i) + axis * spot + over * float(lanes[0]) + Vector2(0.5, 0.5)) * Level.S
					if on.kind(level, floori(p.x / Level.S), floori(p.y / Level.S)) != "corridor":
						continue
					for metres: float in [-15.0, -10.0, -6.0, 6.0, 10.0, 15.0]:
						var e := p + axis * metres + over * float(int(lanes[1]) - int(lanes[0])) * Level.S
						if not on.walkable(level, floori(e.x / Level.S), floori(e.y / Level.S)):
							continue
						var eye := Vector3(e.x, level * Level.LH, e.y)
						var figure := Vector3(p.x, level * Level.LH, p.y)
						# As the picture shows it, and as a ratio of the light itself: neither may be less.
						var share := INF
						for shown: bool in [true, false]:
							var before := L.outline(was, level, eye, figure, shown)
							if before > 0.0:
								share = minf(share, L.outline(on, level, eye, figure, shown) / before)
						if share == INF:
							continue   # a wall between them
						if lanes[0] != lanes[1]:
							n.across += 1
							less += int(share < 0.999)
							least = minf(least, share)
							continue
						n["gap" if spot == 1.5 else "pool"] += 1
						if share < worst:
							worst = share
							at = "%s at %d %s seen from %.0f m" % ["in the gap" if spot == 1.5 else "in a pool", level, p, metres]
		t.check(worst >= 0.999, "%s: where it stands out least against before (%s) it has %.3f of the contrast" % [f[0], at, worst])
		t.note("%s: least %.3f of before, %s" % [f[0], worst, at])
		on.free()
		was.free()
	t.check(n.gap >= 40 and n.pool >= 80 and n.across >= 80, "%d views of it in a gap, %d in a pool, %d from the other line" % [n.gap, n.pool, n.across])
	t.check(less * 100 <= int(n.across) * ACROSS and least >= ACROSS_LEAST, "from the other line %d of %d views show it less than before, the least %.3f" % [less, n.across, least])
	t.note("from the other line %d of %d views show it less than before, the least %.3f" % [less, n.across, least])

## The lights-out must still be a shock: the darkest spot of a gap has at least this many times the light it has with the
## lamps out and only the emergency lighting's ambient (client/main.gd: energy 0.05) left.
const LIT_TO_OUT := 3.0
## On the far side (corruption 0.6 on) the walls never had light of their own: between two lamps there it was the ambient
## alone before this pass as well, 0.12 to 0.05.
const LIT_TO_OUT_FAR := 2.4
const OUT_AMBIENT := 0.05

func test_a_gap_is_far_from_lights_out(t: T) -> void:
	for f: Array in _plans(t):
		var on := _built(f[1])
		var least := {"wall": INF, "floor": INF, "ceiling": INF, "far": INF}
		var k: Shade = Shade.of(on)
		var lit := {}
		for dark: bool in [false, true]:
			if dark:
				on.set_light_level(0.0)
				on.set_emergency(1.0)
				on.update_lights(0.1, Vector3.ZERO)
			for g in k.gaps:
				var level := int(g.level)
				for c: Vector2i in g.cells:
					var m := on.cell_center(level, c.x, c.y)
					var base := Vector3(m.x, level * Level.LH, m.z)
					var tt := on.corruption(level, c.x, c.y)
					var spots: Array = [["floor", on.mat_floor, base, Vector3.UP], ["ceiling", on.mat_ceiling, base + Vector3(0, Level.LH - 0.02, 0), Vector3.DOWN]]
					for o: Vector2i in L.STEPS:
						if L.edge(on, level, c.x, c.y, o) == "wall":
							var v := Vector3(o.x, 0, o.y)
							spots.append(["wall", on.mat_wall, base + v * (Level.S - Level.WALL_T) * 0.5 + Vector3(0, 1.5, 0), -v])
					for s: Array in spots:
						var key := [s[2], s[0]]
						var seen := L.seen(on, s[1], s[2], s[3], tt, level == 0)
						if not dark:
							lit[key] = seen
						else:
							# L.seen counts the ambient of the lamps' time: take the emergency's instead.
							seen -= L.albedo(s[1], maxf(tt, k.here(s[2], s[3]).y * Shade.LET_GO)) * (L.AMBIENT_ENERGY - OUT_AMBIENT) * L.lum(L.AMBIENT) * (k.touch_at(level, m.x, m.z) if s[0] == "floor" else 1.0)
							var what: String = "far" if tt >= 0.6 and s[0] != "ceiling" else s[0]
							least[what] = minf(least[what], float(lit[key]) / seen)
		t.check(minf(least.wall, least.floor) >= LIT_TO_OUT, "%s: a gap's wall has at least %.2f and its floor %.2f times their light with the lamps out" % [f[0], least.wall, least.floor])
		t.check(least.far >= LIT_TO_OUT_FAR, "%s: on the far side at least %.2f times" % [f[0], least.far])
		t.check(least.ceiling >= 1.2, "%s: and its ceiling %.2f times" % [f[0], least.ceiling])
		t.note("%s: wall %.2f, floor %.2f, ceiling %.2f, far side %.2f times lights-out" % [f[0], least.wall, least.floor, least.ceiling, least.far])
		on.free()

func test_the_register_and_the_beds_are_lit_and_all_beds_alike(t: T) -> void:
	var beds := 0
	var desks := 0
	for i in (3 if t.quick else 10):
		var got := _with_beds("av12-b%d" % i)
		var recs := _beds(got[1])
		if recs.is_empty():
			continue
		var on := _built(got[0])
		var was := _built(got[0], true)
		Flush.keep_clear(on, got[1])
		var k: Shade = Shade.of(on)
		for r: Dictionary in recs:
			var n := Vector2(sin(float(r.yaw)), cos(float(r.yaw)))
			var level := int(r.level)
			var reg := BedCount.is_register(r)
			var x := float(r.x) + n.x * (0.3 if reg else 1.0)
			var z := float(r.z) + n.y * (0.3 if reg else 1.0)
			var a := _best(on, level, x, z, 0.95)
			var b := _best(was, level, x, z, 0.95)
			t.check(a >= b * 0.9 - 0.002, "av12-b%d: the %s at %.0f,%.0f has %.3f of lamp light, %.3f before" % [i, "register" if reg else "bed", x, z, a, b])
			if reg:
				desks += 1
				t.check(k.here(Vector3(x, level * Level.LH + 1.0, z), Vector3.ZERO).y < 0.05, "av12-b%d: nothing is let go at the register" % i)
				t.check(k.touch_at(level, x + n.x * 1.0, z + n.y * 1.0) > 0.9, "av12-b%d: no shade where one stands to read" % i)
			else:
				beds += 1
		# Whoever lies in them, and whatever state they are in, the light is the same.
		var told: Dictionary = (got[1] as Dictionary).duplicate(true)
		for r: Dictionary in _beds(told):
			if not BedCount.is_register(r):
				r["state"] = "open"
				var nn: Array = r.n
				nn.reverse()
		var c := _built(got[0])
		Flush.keep_clear(c, told)
		t.eq(_picture(c), _picture(on), "av12-b%d: the light says nothing about who lies in a bed" % i)
		on.free()
		was.free()
		c.free()
	t.check(beds >= 5 and desks >= 1, "beds %d and registers %d checked" % [beds, desks])

## A lamp that something else has turned down since (the failing lights, the breakers) keeps what that made of it.
func test_a_lamp_changed_by_a_rule_is_left_alone(t: T) -> void:
	var got := _with_beds("av12-same")
	var lv := _built(got[0])
	var k: Shade = Shade.of(lv)
	for i in lv._base_energy.size():
		lv._base_energy[i] = 0.05
	Flush.keep_clear(lv, got[1])
	var kept := true
	for e: float in lv._base_energy:
		kept = kept and is_equal_approx(e, 0.05)
	t.check(not _beds(got[1]).is_empty() and k._told != "", "the beds were made known")
	t.check(kept, "no lamp's strength was given back")
	lv.free()

func test_the_lobby_and_the_dark_are_as_they_were(t: T) -> void:
	for f: Array in _plans(t):
		var on := _built(f[1])
		var was := _built(f[1], true)
		var k: Shade = Shade.of(on)
		var lobby := 0
		var same := true
		for a in k.lamps:
			if float(a.t) <= Shade.CLEAN:
				lobby += 1
				var i := int(a.i)
				same = same and is_equal_approx(on._base_energy[i], was._base_energy[i]) and on.main_lights[i].light_color.is_equal_approx(was.main_lights[i].light_color)
		t.check(lobby > 0 and same, "%s: the %d lamps by the lift are as they were" % [f[0], lobby])
		var c := on.cell_center(on.landing.x, on.landing.y, on.landing.z)
		var here := k.here(c + Vector3(0, 1.5, 0), Vector3.ZERO)
		t.check(absf(here.x - 1.0) < 0.02 and here.y < 0.01, "%s: the walls by the lift keep their light (%.2f) and nothing is let go (%.2f)" % [f[0], here.x, here.y])
		for lv: Level in [on, was]:
			lv.set_light_level(0.0)
			lv.update_lights(0.1, Vector3.ZERO)
		var out := true
		for l in on.main_lights:
			out = out and is_zero_approx(l.light_energy)
		t.check(out, "%s: with the lights out no lamp burns" % f[0])
		for m: Array in [[on.mat_wall, was.mat_wall, "walls"], [on.mat_ceiling, was.mat_ceiling, "ceiling"]]:
			t.eq((m[0] as ShaderMaterial).get_shader_parameter("self_light"), (m[1] as ShaderMaterial).get_shader_parameter("self_light"), "%s: in the dark the %s' own light is what it was" % [f[0], m[2]])
		var glow := 0.0
		for m: ShaderMaterial in [on.mat_wall, on.mat_floor]:
			glow = maxf(glow, float(m.get_shader_parameter("emit")))
		t.eq(glow, 0.0, "%s: and no floor or wall gives back light that is not there" % f[0])
		t.eq(float(on.mat_ceiling.get_shader_parameter("cs_dark")), Level.CEILING_DARK, "%s: and the map leaves that much of the ceiling's alone" % f[0])
		on.free()
		was.free()

## The Clinic's surfaces run the shared shaders with this floor's lines added; every line of the shared ones that the
## additions hang on is there once, and the result compiles (a shader that does not has no parameters).
func test_the_shaders_are_the_shared_ones_with_lines_added(t: T) -> void:
	for row: Array in [["surface", Shade.surface_shader(), Shade.SURFACE_AT, "cs_touch"], ["prop", Shade.prop_shader(), Shade.PROP_AT, "cs_map"]]:
		var shared := load("res://client/%s.gdshader" % row[0]) as Shader
		var code := shared.code.replace("\r\n", "\n")
		for a: Array in row[2]:
			t.eq(code.count(a[0]), 1, "%s.gdshader has the line '%s' once" % [row[0], str(a[0]).strip_edges()])
		var sh: Shader = row[1]
		t.check(sh != shared, "%s: the Clinic has its own copy" % row[0])
		t.check(not "cs_" in shared.code, "%s: the shared one is untouched" % row[0])
		var names := PackedStringArray()
		for u: Dictionary in sh.get_shader_uniform_list():
			names.append(str(u.name))
		t.check(names.has(row[3]) and names.has("cs_area"), "%s: it compiles, with its map (%s)" % [row[0], ", ".join(names)])
		for u: Dictionary in shared.get_shader_uniform_list():
			t.check(names.has(str(u.name)), "%s: it still has %s" % [row[0], u.name])
	var lv := _built(Clinic.generate_clinic("av12-0", 1))
	for m: ShaderMaterial in [lv.mat_wall, lv.mat_floor, lv.mat_ceiling]:
		t.check(m.shader == Shade.surface_shader() and m.get_shader_parameter("cs_map") is Texture2D and m.get_shader_parameter("cs_touch") is Texture2D, "a surface reads the maps")
		for u: String in ["wear", "wear_at", "wear_part", "wear_clear", "wear_storey"]:
			t.check(m.get_shader_parameter(u) == null, "a first visit's surface is told nothing of wear (%s)" % u)
	lv.free()
	var annex := Level.new()
	var fp := AnnexPlan.generate_annex("av12", 3)
	annex.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	t.check(Shade.of(annex) == null and (annex.mat_wall == null or annex.mat_wall.shader != Shade.surface_shader()), "no other place is touched")
	annex.free()

# --- round 3 ---

## No round marks on a corridor's walls: the shared shader's rust stamp (one drawing, the same head again and again) is
## left out there and only there, by a channel of the map that knows a corridor's surfaces from a room's.
func test_no_stamped_stains_on_corridor_walls(t: T) -> void:
	var code := Shade.surface_shader().code
	t.eq(code.count("texture(stain_tex"), 1, "the stamp is read in one place")
	t.check(code.contains("c = mix(c, c * st.rgb * 1.15, k * (1.0 - way));") and code.contains("float way = abs(wnorm.y) < 0.5 ? cs_way(wpos, wnorm) : 0.0;"), "and left out on a corridor's walls, not on floors and ceilings")
	for f: Array in _plans(t):
		var lv := _built(f[1])
		var img := (Shade.of(lv) as Shade).map_tex.get_image()
		var wrong := 0
		var seen := {"corridor": 0, "room": 0}
		for level in 2:
			for y in lv.H:
				for x in lv.W:
					var kind := lv.kind(level, x, y)
					if not lv.walkable(level, x, y) or not seen.has(kind):
						continue
					# What the shader reads for each of the cell's four walls, a third of a metre off it.
					for v: Vector2 in [Vector2(0.33, 1.0), Vector2(1.67, 1.0), Vector2(1.0, 0.33), Vector2(1.0, 1.67)]:
						var at := Vector2i(((Vector2(x, y) * Level.S + v) / Level.S * Shade.MAP).floor())
						wrong += int((img.get_pixel(at.x, at.y + level * lv.H * Shade.MAP).a > 0.5) != (kind == "corridor"))
						seen[kind] += 1
		t.check(wrong == 0 and seen.corridor > 200 and seen.room > 200, "%s: the map tells a corridor's walls from a room's (%d wrong of %s)" % [f[0], wrong, seen])
		lv.free()

## Forward+ alone shows less of the walls' and the ceiling's own light; Compatibility, which is what most screens run, none
## less. The ceiling gives up more than the walls (the Orderly is seen against those), and neither is put out.
func test_only_forward_plus_dims_the_own_light(t: T) -> void:
	for name: String in ["gl_compatibility", "mobile", "dummy", ""]:
		t.eq(Shade.own_share(name), Vector2.ONE, "'%s' shows all of it" % name)
	var share := Shade.own_share("forward_plus")
	t.eq(share, Vector2(Shade.FPLUS_WALLS, Shade.FPLUS_CEILING), "Forward+ goes by the two named shares")
	t.check(share.x < 1.0 and share.y < share.x and share.y > 0.2, "the ceiling gives up more than the walls, and is not put out (%s)" % share)
	# (tests/clinic_light.gd counts it so as well: only what a surface shows over its light in the dark is dimmed.)
	# The engine of the tests is not Forward+, so both shares are 1 on the floors below: which is told which is read off the code.
	var said: String = (Shade as GDScript).source_code
	t.check(said.contains('own_share(RenderingServer.get_current_rendering_method())') and said.contains('lv.mat_wall.set_shader_parameter("cs_own", share.x)') and said.contains('lv.mat_ceiling.set_shader_parameter("cs_own", share.y)') and said.contains('\t\t\tm.set_shader_parameter("cs_own", share.x)'), "the walls and the furniture are told the walls' share, the ceiling its own")
	t.check(Shade.surface_shader().code.contains("(min(self_light, cs_dark) * (1.0 - (1.0 - cs_night) * (1.0 - clamp((self_light - cs_dark) / cs_day, 0.0, 1.0))) + max(self_light - cs_dark, 0.0) * cs.x * cs_own)"), "what is left with the lamps out goes by a share of its own")
	for f: Array in _plans(t).slice(0, 2):
		var lv := _built(f[1])
		var now := Shade.own_share(RenderingServer.get_current_rendering_method())
		t.eq(lv.mat_wall.get_shader_parameter("cs_own"), now.x, "%s: the walls are told their share" % f[0])
		t.eq(lv.mat_ceiling.get_shader_parameter("cs_own"), now.y, "%s: and the ceiling" % f[0])
		t.check(lv.mat_floor.get_shader_parameter("cs_own") == null, "%s: the floor has none of its own" % f[0])
		# As Forward+ shows it: a pool's ceiling still well over a gap's, and lights out as dark as it was.
		var k: Shade = Shade.of(lv)
		var lit := {}
		for own: float in [1.0, share.y]:
			lv.mat_ceiling.set_shader_parameter("cs_own", own)
			for lamps_on: bool in [true, false]:
				lv.set_light_level(1.0 if lamps_on else 0.0)
				lv.set_emergency(0.0 if lamps_on else 1.0)
				lv.update_lights(0.1, Vector3.ZERO)
				for g: Dictionary in k.gaps.slice(0, 3):
					for what: String in ["gap", "pool"]:
						var c := Vector2(g.from as Vector2i) + Vector2(g.axis as Vector2i) * (1.5 if what == "gap" else -2.0) + Vector2(0.5, 0.5)
						var p := Vector3(c.x * Level.S, (int(g.level) + 1) * Level.LH, c.y * Level.S)
						var key := "%s %s %s" % [what, lamps_on, own == 1.0]
						var tt := lv.corruption(int(g.level), floori(c.x), floori(c.y))
						var seen := L.seen(lv, lv.mat_ceiling, p, Vector3.DOWN, tt, int(g.level) == 0)
						if not lamps_on:   # (the emergency's ambient, as in test_a_gap_is_far_from_lights_out)
							seen -= L.albedo(lv.mat_ceiling, maxf(tt, k.here(p, Vector3.DOWN).y * Shade.LET_GO)) * (L.AMBIENT_ENERGY - OUT_AMBIENT) * L.lum(L.AMBIENT)
						lit[key] = float(lit.get(key, 0.0)) + seen
		t.check(is_equal_approx(lit["gap false true"], lit["gap false false"]) and is_equal_approx(lit["pool false true"], lit["pool false false"]), "%s: with the lamps out the ceiling is as dark in both" % f[0])
		t.check(lit["pool true false"] < lit["pool true true"], "%s: with them on it is darker in Forward+" % f[0])
		t.check(minf(lit["pool true false"] / lit["pool false false"], lit["gap true false"] / lit["gap false false"]) >= 1.2, "%s: and still lighter than with the lamps out, in a gap too" % f[0])
		t.note("%s ceiling: pool %.3f, Forward+ %.3f, lamps out %.3f; gap %.3f, %.3f, %.3f" % [f[0], lit["pool true true"], lit["pool true false"], lit["pool false false"], lit["gap true true"], lit["gap true false"], lit["gap false false"]])
		lv.free()

static func _job(lv: Level, fp: Variant) -> BuildAhead:
	var plan := PlanDump.dump(fp, Run.car_geometry(fp))
	lv.shadows = true
	return BuildAhead.new([func() -> void: await lv.build(plan, fp.seed, fp)] as Array[Callable])

## This file's own work (choosing the gaps, the lamps, the map) stops often enough on the ride: no piece of it is long, and
## with a stop wherever it may stop the picture is the same.
func test_made_a_piece_at_a_time_it_is_the_same(t: T) -> void:
	for f: Array in _plans(t).slice(0, 4):
		var whole := _built(f[1])
		var longest := 1 << 30
		var where := ""
		var pieces := 0
		for run in 3:   # (the least of three: another program at work makes any piece long now and then)
			var lv := Level.new()
			var job := _job(lv, f[1])
			BuildAhead.trace = []
			while not job.work(1):
				pass
			var most := 0
			var at := ""
			var before := ""
			pieces = 0
			for e: Array in BuildAhead.trace:
				if before.begins_with("clinic_shade.gd") and str(e[1]).begins_with("clinic_shade.gd"):
					pieces += 1
					if int(e[0]) > most:
						most = int(e[0])
						at = "%s to %s" % [before, e[1]]
				before = str(e[1])
			BuildAhead.trace = null
			if most < longest:
				longest = most
				where = at
			lv.set_light_level(1.0)
			lv.set_emergency(0.0)
			t.eq(_picture(lv), _picture(whole), "%s: stopped wherever it may, the same light" % f[0])
			t.eq(str((Shade.of(lv) as Shade).gaps), str((Shade.of(whole) as Shade).gaps), "%s: and the same gaps" % f[0])
			lv.free()
		t.check(longest <= 5000 and pieces > 100, "%s: its longest piece %d us (%s), %d pieces" % [f[0], longest, where, pieces])
		t.note("%s: longest piece %d us (%s), %d pieces" % [f[0], longest, where, pieces])
		whole.free()

## The crew leaves, or another floor is begun, with this one half lit: no node is left of it, and the next is as ever.
func test_dropped_half_way_the_next_is_as_ever(t: T) -> void:
	var plans := _plans(t)
	var whole := _built(plans[1][1])
	var want := _picture(whole)
	whole.free()
	# Where in the building this file is at work: the stops at which it waits.
	var stops: Array[int] = []
	var lv := Level.new()
	var job := _job(lv, plans[0][1])
	BuildAhead.trace = []
	var n := 0
	while not job.work(1):
		n += 1
		if str(BuildAhead.trace[-1][1]).begins_with("clinic_shade.gd"):
			stops.append(n)
	BuildAhead.trace = null
	lv.free()
	job = null
	t.check(stops.size() > 100, "it waits %d times" % stops.size())
	var nodes := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for part in (6 if t.quick else 16):
		var stop := stops[mini(stops.size() - 1, part * stops.size() / (5 if t.quick else 15))]
		var gone := Level.new()
		var its := _job(gone, plans[0][1])
		for i in stop:
			its.work(1)
		# Another floor is made to its end while this one waits; then this one is dropped, as client/main.gd does.
		var next := Level.new()
		t.check(_job(next, plans[1][1]).finish(), "stop %d: the next floor is finished" % stop)
		next.set_light_level(1.0)
		next.set_emergency(0.0)
		t.eq(_picture(next), want, "stop %d: and lit as ever" % stop)
		next.free()
		its = null
		gone.free()
		t.eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), nodes, "stop %d: no node is left" % stop)

## The dangers are told a second time while the light for the first still waits: the last word counts.
func test_told_twice_the_last_word_counts(t: T) -> void:
	var got := _with_beds("av12-twice")
	var all: Dictionary = got[1]
	var few := all.duplicate(true)
	few.r = (few.r as Array).filter(func(r: Variant) -> bool: return not r is Dictionary or str(r.get("kind", "")) != "bed_count" or BedCount.is_register(r))
	t.check((few.r as Array).size() < (all.r as Array).size(), "the first word leaves the beds out")
	var once := _built(got[0])
	Shade.know(once, few)
	var first := _picture(once)
	Shade.know(once, all)
	var want := _picture(once)
	t.check(first != want, "the beds change the light")
	var checked := 0
	for stop: int in [1, 3, 20, 60, 120, 180]:
		var lv := _built(got[0])
		var a := BuildAhead.new([func() -> void: await Shade.know(lv, few)] as Array[Callable])
		for i in stop:
			a.work(1)
		checked += int(not a.done)
		var b := BuildAhead.new([func() -> void: await Shade.know(lv, all)] as Array[Callable])
		b.work(1)
		b.work(1)
		while not (a.work(1) and b.done):
			b.work(1)
		t.eq(_picture(lv), want, "stop %d: lit by the last word" % stop)
		lv.free()
	t.check(checked >= 3, "the first was still at work in %d of them" % checked)
	once.free()

## A dressing hung again on a standing floor (client/clinic_dress.gd and client/clinic_floor_dress.gd keep_clear, which stop
## between frames): a lower storey's mesh never stands there on the upper storey's layer, not even for a frame. The
## upstairs lamps would light it for that long, and Forward+ then reports each of them when the floor goes.
func test_hung_again_it_is_on_its_storey_from_the_first(t: T) -> void:
	var got := _with_beds("av12-twice")
	var lv := _built(got[0])
	var job := BuildAhead.new([func() -> void:
		await Flush.keep_clear(lv, got[1])
		await ClinicDress.keep_clear(lv, got[1])] as Array[Callable])
	var was := {}
	for c in lv.get_children():
		was[c.get_instance_id()] = true
	var wrong := {}
	var hung := {"_ldress": 0, "_lflush": 0}
	var over := false
	while not over:
		over = job.work(1)
		for c in lv.get_children():
			if c is MeshInstance3D and not was.has(c.get_instance_id()) and String(c.name).begins_with("0_"):
				if (c as MeshInstance3D).layers != Level.LOWER_LAYER:
					wrong[String(c.name)] = true
				elif over:
					for k: String in hung:
						hung[k] += int(String(c.name).ends_with(k))
	t.check(int(hung._ldress) > 0 and int(hung._lflush) > 0, "both were hung again (%s)" % hung)
	t.check(wrong.is_empty(), "on the lower storey's layer from the first (%s)" % [wrong.keys()])
	lv.free()

## In the blackout the ceiling falls in Forward+ too: what it keeps with the lamps out has a share of its own there. Not
## in Compatibility, where it always fell, and nothing of it with the lamps on, in either.
func test_only_forward_plus_dims_the_ceiling_in_the_dark(t: T) -> void:
	for name: String in ["gl_compatibility", "mobile", "dummy", ""]:
		t.eq(Shade.dark_share(name), 1.0, "'%s' shows all of it" % name)
	var share := Shade.dark_share("forward_plus")
	t.eq(share, Shade.FPLUS_CEILING_DARK, "Forward+ goes by the named share")
	# (On film the ceiling is still a pale plane at a half, and at nothing the room's edges are lost.)
	t.check(share >= 0.15 and share < 0.5, "a share that falls and still shows the room's edges: %.2f" % share)
	t.check((Shade as GDScript).source_code.contains('lv.mat_ceiling.set_shader_parameter("cs_night", dark_share(RenderingServer.get_current_rendering_method()))'), "and the ceiling is told it by the renderer's name")
	for f: Array in _plans(t).slice(0, 2):
		var lv := _built(f[1])
		var k: Shade = Shade.of(lv)
		t.eq(lv.mat_ceiling.get_shader_parameter("cs_night"), Shade.dark_share(RenderingServer.get_current_rendering_method()), "%s: the ceiling is told its share" % f[0])
		t.check(lv.mat_wall.get_shader_parameter("cs_night") == null and lv.mat_floor.get_shader_parameter("cs_night") == null, "%s: the walls and the floor are not" % f[0])
		lv.mat_ceiling.set_shader_parameter("cs_own", Shade.own_share("forward_plus").y)
		var lit := {}
		for shared: bool in [false, true]:
			lv.mat_ceiling.set_shader_parameter("cs_night", share if shared else 1.0)
			for pk: float in [1.0, 0.5, 0.0]:
				lv.set_light_level(pk)
				lv.set_emergency(1.0 if pk == 0.0 else 0.0)
				lv.update_lights(0.1, Vector3.ZERO)
				var sum := 0.0
				for g: Dictionary in k.gaps:
					for c: Vector2i in g.cells:
						var tt := lv.corruption(int(g.level), c.x, c.y)
						var p := Vector3((c.x + 0.5) * Level.S, (int(g.level) + 1) * Level.LH - 0.02, (c.y + 0.5) * Level.S)
						sum += L.seen(lv, lv.mat_ceiling, p, Vector3.DOWN, tt, int(g.level) == 0)
						if pk == 0.0:   # (the emergency's ambient, as in test_a_gap_is_far_from_lights_out)
							sum -= L.albedo(lv.mat_ceiling, maxf(tt, k.here(p, Vector3.DOWN).y * Shade.LET_GO)) * (L.AMBIENT_ENERGY - OUT_AMBIENT) * L.lum(L.AMBIENT)
				lit[[shared, pk]] = sum
		t.eq(lit[[true, 1.0]], lit[[false, 1.0]], "%s: with every lamp on nothing is taken" % f[0])
		t.check(lit[[true, 0.5]] < lit[[false, 0.5]] and lit[[true, 0.5]] > lit[[true, 0.0]] and lit[[true, 0.5]] < lit[[true, 1.0]], "%s: it comes in as the lamps go" % f[0])
		var fall: float = lit[[true, 0.0]] / lit[[true, 1.0]]
		t.check(fall <= 0.4, "%s: in the dark a gap's ceiling has %.2f of its light" % [f[0], fall])
		t.note("%s: a gap's ceiling in the dark has %.2f of its light, without the share %.2f" % [f[0], fall, lit[[false, 0.0]] / lit[[false, 1.0]]])
		lv.free()
