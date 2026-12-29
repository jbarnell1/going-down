# The wrong address on screen (WA1; the rules are sim/dangers/wrong_address.gd, the line's way sim/ward/phone_line.gd). A view for
# each of the two exchanges; the first one's draws the whole line and the houses' bell boards too.
#
# Everything follows from the host's records and the layout, in host time, so every screen has the same twitch, the same lamp and
# the same ring at the same moment, whoever joins late too.
#
# WHAT IT SAYS WITHOUT WORDS.
#   The wire: one green wire on fat white porcelain knobs, along the houses' walls and over the middle of the walkways, with dead
#   black cables slack beside it. On the leg that waits to be connected twitches run along it, always toward the next stop, and
#   each knob they pass ticks: whoever stands under it sees and hears which way to go. The Rigger's lines are the pale ropes at a
#   house's corners and along a deck's sides, and what they do when he comes is another sound: none of this looks or sounds so.
#   The boards: every house but the lift's has two bells and a lamp beside its front door, dead and dark, their wire cut. Only
#   those the line has come to are lit, and only the one it waits at rings.
#   The exchange: its lamp is on once it can be cranked; the crank stands where the crew has turned it to.
#
# Words: HOLD F  CRANK (its bar is how far the crank has been turned by anybody), and THIS LINE IS DEAD at the second while the
# first is not connected. The look on the crank has it under F, also with a door in reach (client/ward/view.gd f_taken).
# Sounds (assets_src/sfx/dangers/wrong_address.py): tick, crank, ring. All of them stand back while the Rigger's own warning sounds.
extends "res://client/dangers/kind_view.gd"

const Rules = preload("res://sim/dangers/wrong_address.gd")
const Line = preload("res://sim/ward/phone_line.gd")
const House = preload("res://sim/ward/house.gd")
const Level = preload("res://client/level.gd")
const Batch = preload("res://client/model_batch.gd")
const WIRE_SHADER := preload("res://client/dangers/phone_wire.gdshader")

const DIR := "res://assets/props/wrong_address/"
const CRANK := "HOLD F  CRANK"
const DEAD := "THIS LINE IS DEAD"

const WIRE_COLOUR := Color("#4f9c80")
const CABLE_COLOUR := Color("#1d1f20")
const WIRE_THICK := 0.013
const CABLE_THICK := 0.010
const WIRE_EMIT := 0.10
const KNOB_EMIT := 0.20
const KNOB_SIZE := 1.15
const KNOB_EVERY := 0.95
## How finely the wire is made (metres), and how far it hangs through between two knobs and over a walkway.
const STEP := 0.16
const SLACK := 0.015
const SAG := 0.10
## The dead cables: [out of the wall beyond the wire, below it, how far they hang through between knobs, and over a walkway].
const CABLES: Array = [[-0.05, 0.035, 0.05, 0.17], [0.03, 0.06, 0.10, 0.23], [-0.02, 0.09, 0.15, 0.14]]
## The twitches run this fast (m/s), this far apart (m), and move the wire so far (m).
const RUN := 6.0
const APART := 18.0
const JUMP := 0.075
const GLINT := 0.9
## A knob ticks when a twitch passes it this near the ear (m); not every knob.
const TICK_NEAR := 10.0
const TICK_EVERY := 2

const LAMP := Color(1.0, 0.80, 0.42)
const LAMP_OFF := 0.05
const LAMP_ON := 2.2
const HALO := 0.42
const EXCHANGE_LAMP := Vector3(0, 1.735, 0.052)
const EXCHANGE_CLAPPER := Vector3(0, 1.605, 0.058)
const BOARD_LAMP := Vector3(0, 0.112, 0.048)
const BOARD_CLAPPER := Vector3(0, -0.075, 0.050)
const BOARD_TOP := 0.17

## A ring: how long after its lamp came on the exchange's first one comes, how long the bells swing, how far out of doors it is told.
const RING_FIRST := 0.4
const RING_LONG := 1.55
## A ring the Rigger has cut off sooner than this has told nobody anything: it comes again when he is quiet.
const RING_TELLS := 1.2
const SND_RING := preload("res://assets/sfx/dangers/wrong_address/ring.ogg")
const SND_CRANK := preload("res://assets/sfx/dangers/wrong_address/crank.ogg")
const SND_TICK := preload("res://assets/sfx/dangers/wrong_address/tick.ogg")
## [unit size, how far heard (m)].
const FAR := [9.0, 60.0]
const IN_THE_HOUSE := [3.0, 14.0]
const NEAR := [2.2, 14.0]
const CRANK_FAR := [5.0, 34.0]
## WA1b: the Rigger's snap of a line is a click among the crank's own, and it is the only thing that tells of him before he can be
## seen. So from the frame one of his sounds begins, for as long as it says anything (HIS_TELLS seconds of it), the crank stands back by
## HUSH_DB, and what else would click or ring here with it. His own sounds are not touched. (The one who cranks has the hub at their
## ear, where max_db is what holds the crank's loudness: it goes down as well, or only a third of the step would be heard.)
const HUSH_DB := -20.0
const HUSH_DOWN := 400.0
const HUSH_UP := 50.0
const HIS_TELLS := 0.7
## One turn of the crank is one turn of its sound.
const TURN := 0.75

var index := 0
var crank: Node3D = null
var clapper: Node3D = null
var lamp: ShaderMaterial = null
var halo: MeshInstance3D = null
var _grind: AudioStreamPlayer3D = null
var _held := false
var _hush := 0.0

## The line (the first exchange's view only).
var legs: Array[Line.Leg] = []
var wires: Array[ShaderMaterial] = []
## Per leg: [metres along, where (world)] of each knob, in order.
var knobs: Array = []
## By house: {"node", "clapper", "lamp", "halo", "stop": which stop of the line it is, -1 for none}.
var boards := {}
var live := 0
## The ring of the bell that waits: which one (stop and number), when it began on this screen, and whether it was put off for him.
var _told := Vector2i(-1, -1)
var _began := -1.0
var _put_off := Vector2i(-1, -1)
var _sounded := Vector2i(-1, -1)
## For the test channel: [stop, how long after its lamp came on (s)] of each ring this screen has played.
var rang: Array = []
var _rings: Array[AudioStreamPlayer3D] = []
var _head := -1.0

func build(rec: Dictionary, ctx: Dictionary) -> void:
	index = int(rec["n"][Rules.INDEX])
	add_child(_piece("exchange"))
	crank = _piece("crank")
	crank.position = Rules.HUB
	add_child(crank)
	clapper = _piece("clapper")
	clapper.position = EXCHANGE_CLAPPER
	add_child(clapper)
	var lit_ := _lamp(self, EXCHANGE_LAMP, 0.024)
	lamp = lit_[0]
	halo = lit_[1]
	if index == 0 and ctx.get("ward") != null:
		_build_line(rec, ctx["ward"])
	frame(rec, float(base.get("ht")) if base != null else 0.0, 0.0)

func _piece(what: String, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = what.capitalize()
	var made: Array = Batch.model(DIR + what + ".glb")
	mi.mesh = made[0]
	mi.material_override = Level.prop_material(Color.WHITE, made[1], false, 0.0, emit)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A lamp's glass and the soft light round it when it is on: [the glass's material, the light].
func _lamp(parent: Node3D, at: Vector3, r: float) -> Array:
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	var ball := SphereMesh.new()
	ball.radius = r
	ball.height = r * 2.0
	ball.radial_segments = 14
	ball.rings = 7
	glass.mesh = ball
	glass.position = at
	var m := Level.glow_material(LAMP, LAMP_OFF)
	glass.material_override = m
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)
	var soft := MeshInstance3D.new()
	soft.name = "Light"
	var q := QuadMesh.new()
	q.size = Vector2(HALO, HALO)
	soft.mesh = q
	soft.position = at + Vector3(0, 0, r + 0.02)
	soft.material_override = _halo()
	soft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	soft.visible = false
	parent.add_child(soft)
	return [m, soft]

static var _halo_made: StandardMaterial3D = null
static func _halo() -> StandardMaterial3D:
	if _halo_made != null:
		return _halo_made
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.30), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = LAMP
	_halo_made = m
	return m

# --- the line --------------------------------------------------------------------------------------------------

func _build_line(rec: Dictionary, ward: Variant) -> void:
	var records: Array = (base.get("block") as Dictionary).get("r", []) if base != null else []
	var parts := Rules.parts_of(records)
	if parts.is_empty():
		return
	legs = Rules.legs(ward, parts)
	var line := Node3D.new()
	line.name = "Line"
	line.top_level = true
	add_child(line)
	line.global_transform = Transform3D.IDENTITY
	var stand: Array[Transform3D] = []
	var cables := SurfaceTool.new()
	cables.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in legs.size():
		var made := course(legs[i], i)
		knobs.append(made["knobs"].map(func(k: Array) -> Array: return [k[0], k[1]]))
		for k: Array in made["knobs"]:
			stand.append(k[2])
		var m := ShaderMaterial.new()
		m.shader = WIRE_SHADER
		m.set_shader_parameter("albedo", WIRE_COLOUR)
		m.set_shader_parameter("emit", WIRE_EMIT)
		m.set_shader_parameter("apart", APART)
		wires.append(m)
		var wire := MeshInstance3D.new()
		wire.name = "Wire%d" % i
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tube(st, made["pts"], made["along"], made["loose"], WIRE_THICK)
		wire.mesh = st.commit()
		wire.material_override = m
		wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.add_child(wire)
		for c: Array in CABLES:
			for run: PackedVector3Array in _slack(legs[i], i, c):
				_tube(cables, run, PackedFloat32Array(), PackedFloat32Array(), CABLE_THICK)
	_build_boards(line, cables, ward, [int(parts[0]["n"][Rules.HOUSE]), int(parts[1]["n"][Rules.HOUSE]), int(ward.station_house)])
	var dead := MeshInstance3D.new()
	dead.name = "Cables"
	dead.mesh = cables.commit()
	dead.material_override = Level.prop_material(CABLE_COLOUR)
	dead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.add_child(dead)
	var knob: Array = Batch.model(DIR + "knob.glb")
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = knob[0]
	many.instance_count = stand.size()
	for i in stand.size():
		many.set_instance_transform(i, stand[i])
	var all := MultiMeshInstance3D.new()
	all.name = "Knobs"
	all.multimesh = many
	all.material_override = Level.prop_material(Color.WHITE, knob[1], false, 0.0, KNOB_EMIT)
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	all.set_meta(&"places", stand)
	line.add_child(all)

## A leg as it is drawn: {"pts", "along", "loose": the wire's middle points, the metres of the leg each is at and how loose it is
## there; "knobs": [metres along, where the wire lies on it, its own place]}. Pure.
static func course(leg: Line.Leg, lane: int) -> Dictionary:
	var pts := PackedVector3Array([leg.pts[0]])
	var along := PackedFloat32Array([0.0])
	var loose := PackedFloat32Array([0.0])
	var on: Array = []
	for i in leg.kinds.size():
		var a := leg.pts[i]
		var b := leg.pts[i + 1]
		var far := a.distance_to(b)
		var kind := leg.kinds[i]
		var hung := SAG if kind == Line.SPAN else SLACK
		# Where it is held along this stretch (metres): on a wall by knobs, else by its two ends.
		var held := PackedFloat32Array([0.0])
		if (kind == Line.OUT or kind == Line.IN) and leg.outs[i] != Vector3.ZERO and far > 0.3:
			var n := maxi(1, ceili((far - 0.24) / KNOB_EVERY))
			for k in n + 1:
				var s := 0.12 + (far - 0.24) * float(k) / float(n)
				held.append(s)
				var out: Vector3 = leg.outs[i]
				var off := (Line.OFF if kind == Line.OUT else Line.IN_OFF) + Line.LANE * float(lane)
				var q := a.lerp(b, s / far)
				on.append([leg.along[i] + s, q, Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)) * Basis.from_scale(Vector3(KNOB_SIZE, KNOB_SIZE, off / 0.12)), q - out * off)])
		held.append(far)
		for h in range(1, held.size()):
			var from := held[h - 1]
			var to := held[h]
			var steps := maxi(1, ceili((to - from) / STEP))
			for k in range(1, steps + 1):
				var u := float(k) / float(steps)
				var s := lerpf(from, to, u)
				var slack := 4.0 * u * (1.0 - u)
				var long := clampf((to - from) / KNOB_EVERY, 0.0, 1.0)
				pts.append(a.lerp(b, s / far) + Vector3.DOWN * hung * slack * long)
				along.append(leg.along[i] + s)
				loose.append(slack * long if kind != Line.DROP else 0.0)
	return {"pts": pts, "along": along, "loose": loose, "knobs": on}

## A dead cable beside a leg: a run for each stretch on a wall or over a walkway.
static func _slack(leg: Line.Leg, lane: int, c: Array) -> Array:
	var runs: Array = []
	if lane > 0:
		return runs   # one bundle, beside the first of the wires
	for i in leg.kinds.size():
		var kind := leg.kinds[i]
		if kind == Line.DROP or kind == Line.IN or leg.pts[i].distance_to(leg.pts[i + 1]) < 0.5:
			continue
		var a := leg.pts[i]
		var b := leg.pts[i + 1]
		var out := leg.outs[i] if kind != Line.SPAN else Vector3.UP.cross(b - a).normalized()
		var far := a.distance_to(b)
		var n := 1 if kind == Line.SPAN else maxi(1, roundi(far / (KNOB_EVERY * 2.0)))
		var run := PackedVector3Array()
		for k in n * 8 + 1:
			var u := float(k) / float(n * 8)
			var v := fmod(u * float(n), 1.0)
			run.append(a.lerp(b, u) + out * float(c[0]) * (2.0 if kind == Line.SPAN else 1.0) + Vector3.DOWN * (float(c[1]) + 4.0 * v * (1.0 - v) * float(c[3] if kind == Line.SPAN else c[2])))
		runs.append(run)
	return runs

## A four-sided tube along points.
static func _tube(st: SurfaceTool, pts: PackedVector3Array, along: PackedFloat32Array, loose: PackedFloat32Array, r: float) -> void:
	var rings: Array = []
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := d.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
		var up := side.cross(d).normalized()
		rings.append([side, up, -side, -up])
	for i in range(1, pts.size()):
		for k in 4:
			var quad := [[i - 1, k], [i, k], [i, (k + 1) % 4], [i - 1, k], [i, (k + 1) % 4], [i - 1, (k + 1) % 4]]
			for q: Array in quad:
				var n: Vector3 = rings[q[0]][q[1]]
				st.set_normal(n)
				st.set_uv(Vector2(along[q[0]] if not along.is_empty() else 0.0, loose[q[0]] if not loose.is_empty() else 0.0))
				st.add_vertex(pts[q[0]] + n * r)

## A bell board beside every front door, and the wire down to it: whole where the line goes, cut everywhere else.
func _build_boards(line: Node3D, cables: SurfaceTool, ward: Variant, stops: Array) -> void:
	for id: int in ward.houses.size():
		var house: House = ward.houses[id]
		var p := Line.board_of(house)
		var at := house.to_world(Vector3(p.x, Line.BOARD_UP, p.y))
		var way := (house.to_world(Vector3(p.x, 0, p.y - 1.0)) - house.to_world(Vector3(p.x, 0, p.y))).normalized()
		var node := Node3D.new()
		node.name = "Board%d" % id
		line.add_child(node)
		node.global_transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), at)
		node.add_child(_piece("board"))
		var swing := _piece("clapper")
		swing.position = BOARD_CLAPPER
		node.add_child(swing)
		var lit_ := _lamp(node, BOARD_LAMP, 0.030)
		boards[id] = {"node": node, "clapper": swing, "lamp": lit_[0], "halo": lit_[1], "stop": stops.find(id)}
		var top := node.global_transform * Vector3(0, BOARD_TOP, 0.03)
		if stops.has(id):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tube(st, PackedVector3Array([top, node.global_transform * Vector3(0, Line.HIGH - Line.BOARD_UP, Line.OFF)]), PackedFloat32Array(), PackedFloat32Array(), WIRE_THICK)
			var mi := MeshInstance3D.new()
			mi.name = "Lead"
			mi.mesh = st.commit()
			mi.material_override = Level.prop_material(WIRE_COLOUR, null, false, 0.0, WIRE_EMIT)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			line.add_child(mi)
		elif id != 0:
			# Its wire was cut: a black end curls down from the board.
			var run := PackedVector3Array()
			for q: Vector3 in [Vector3(0.07, -0.16, 0.03), Vector3(0.09, -0.26, 0.05), Vector3(0.07, -0.36, 0.07), Vector3(0.10, -0.42, 0.10)]:
				run.append(node.global_transform * q)
			_tube(cables, run, PackedFloat32Array(), PackedFloat32Array(), CABLE_THICK)

# --- the host's news ---------------------------------------------------------------------------------------------------

func _parts() -> Array[Dictionary]:
	return Rules.parts_of((base.get("block") as Dictionary).get("r", []) if base != null else [])

## When stop `i` of the line (0 and 1 the exchanges, 2 the call button) came on by host time, or -1 while it is dead.
static func lit_since(parts: Array, i: int) -> float:
	if parts.is_empty() or i >= parts.size():
		return float(parts[-1]["since"]) if not parts.is_empty() and str(parts[-1]["state"]) == "done" else -1.0
	return float(parts[i]["n"][Rules.LIT_AT]) if str(parts[i]["state"]) != "dead" else -1.0

## The newest ring of stop `i`'s bell that is due by host time `t`: [its number, how many seconds ago], or [-1, -1] for none: before
## the first, at an exchange somebody has had a hand on, and at the button when it has given up.
static func rung(parts: Array, i: int, t: float) -> Array:
	var since := lit_since(parts, i)
	var button := i >= parts.size()
	var s := t - since - (Rules.BUTTON_FIRST if button else RING_FIRST)
	var every := Rules.BUTTON_RING if button else Rules.RING
	if since < 0.0 or s < 0.0 or not rings_at(i) or handled(parts, i) or (button and floorf(s / every) * every >= Rules.BUTTON_FOR):
		return [-1, -1.0]
	return [floori(s / every), fmod(s, every)]

## Whether a hand is or was on the crank of stop `i`: its bell has been answered.
static func handled(parts: Array, i: int) -> bool:
	return i < parts.size() and (str(parts[i]["state"]) in ["turning", "done"] or float(parts[i]["n"][Rules.BEFORE]) > 0.0)

## How far into its ring that bell is on this screen, or -1 between two. A ring due while the Rigger is heard waits until he is not,
## and one he cuts short comes again then.
func _bell(parts: Array, i: int, t: float) -> float:
	var due := rung(parts, i, t)
	if int(due[0]) < 0:
		return -1.0
	var one := Vector2i(i, due[0])
	if _told != one:
		if _he_is_heard():
			_put_off = one
			return -1.0
		_told = one
		_began = t if _put_off == one else t - float(due[1])
	elif t - _began < RING_TELLS and _he_is_heard():
		_put_off = one
		_told = Vector2i(-1, -1)
		_sounded = _told
		return -1.0
	return t - _began

## The first exchange's bell keeps still: its wire is the crew's to find. It is the others that answer.
static func rings_at(stop: int) -> bool:
	return stop > 0

func event(e: Dictionary, _ht: float) -> void:
	if str(e.get("type", "")) == "dangerCue" and str(e["cue"]) == "through":
		var through := _play(SND_TICK, _hub(), NEAR, 0.0)
		if _he_tells():
			through.volume_db += HUSH_DB
			through.max_db += HUSH_DB

func _hub() -> Vector3:
	return (global_transform if is_inside_tree() else transform) * Rules.HUB

func _play(stream: AudioStream, at: Vector3, reach: Array, trim: float, from := 0.0) -> AudioStreamPlayer3D:
	var p := play_cue(stream, at, &"effect", trim, from)
	p.unit_size = reach[0]
	p.max_distance = reach[1]
	return p

## Whether the Ward's own warning (client/ward/view.gd, his line loading) is sounding on this screen.
func _he_is_heard() -> bool:
	return is_finite(_his_sound())

## How far into it the newest of his sounds that carries to this ear is (s), or INF.
func _his_sound() -> float:
	var node: Variant = _ward_node()
	if node == null:
		return INF
	if node.view.has_method(&"his_sound"):
		return node.view.his_sound(_wall_ear())
	var line: AudioStreamPlayer3D = node.view.load_sound
	return line.get_playback_position() if line.playing else INF

func _he_tells() -> bool:
	return _his_sound() < HIS_TELLS

func _ward_node() -> Variant:
	var ctx: Variant = base.get("_ctx") if base != null else null
	var node: Variant = (ctx as Dictionary).get("ward_node") if ctx is Dictionary else null
	return node if node != null and is_instance_valid(node) and node.get("view") != null else null

## Whether the car was called already: the button's bell has nothing more to say.
func _called() -> bool:
	var node: Variant = _ward_node()
	var lift: Variant = node.view.get("shown_lift") if node != null else null
	return lift is Dictionary and not str((lift as Dictionary).get("phase", "away")) in ["", "arriving", "unloading", "away"]

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	var state := str(rec["state"])
	var on := state != "dead"
	lamp.set_shader_parameter("energy", LAMP_ON if on else LAMP_OFF)
	halo.visible = on
	var far := Rules.cranked(rec, ht)
	crank.rotation.z = -TAU * far / TURN
	_grinds(state == "turning" and far < float(rec["n"][Rules.TOTAL]), delta)
	var parts := _parts()
	var waits := Rules.done_of(parts)
	if index == 0 and not legs.is_empty():
		_line(parts, waits, ht, delta)
	elif index > 0:
		_swing(clapper, _bell(parts, index, ht) if waits == index else -1.0)

## The generator growls while the crank goes round.
func _grinds(turning: bool, delta: float) -> void:
	if turning and _grind == null:
		var loop := SND_CRANK.duplicate() as AudioStreamOggVorbis
		loop.loop = true
		_grind = play_loop(loop, _hub(), &"effect")
		_grind.unit_size = CRANK_FAR[0]
		_grind.max_distance = CRANK_FAR[1]
		_hush = HUSH_DB if _he_tells() else 0.0
		_grind.volume_db += _hush
		_grind.max_db += _hush
	if _grind != null:
		var was := _hush
		_hush = maxf(HUSH_DB, _hush - HUSH_DOWN * delta) if _he_tells() else minf(0.0, _hush + HUSH_UP * delta)
		_grind.volume_db += _hush - was
		_grind.max_db += _hush - was
	if not turning and _grind != null:
		_grind.volume_db -= 120.0 * delta
		if _grind.volume_db < -60.0:
			_grind.queue_free()
			_grind = null

static func _swing(node: Node3D, ring: float) -> void:
	node.rotation.z = 0.42 * sin(ring * TAU * 10.0) if ring >= 0.0 and ring < RING_LONG and not (ring > 0.62 and ring < 0.85) else 0.0

func _line(parts: Array[Dictionary], waits: int, ht: float, delta: float) -> void:
	live = waits if waits < legs.size() - 1 or not _called() else -1
	var head := fposmod(ht * RUN, APART)
	for i in wires.size():
		wires[i].set_shader_parameter("jump", JUMP if i == live else 0.0)
		wires[i].set_shader_parameter("glint", GLINT if i == live else 0.0)
		wires[i].set_shader_parameter("head", head)
	for id: int in boards:
		var b: Dictionary = boards[id]
		var stop := int(b["stop"])
		var since := lit_since(parts, stop) if stop >= 0 else -1.0
		(b["lamp"] as ShaderMaterial).set_shader_parameter("energy", LAMP_ON if since >= 0.0 else LAMP_OFF)
		(b["halo"] as Node3D).visible = since >= 0.0
		var ring := _bell(parts, stop, ht) if stop == live and stop >= 0 else -1.0
		_swing(b["clapper"], ring)
		if stop == live and ring >= 0.0:
			_ring(b, stop, ring, ht - since)
	var quiet := _he_is_heard()
	for i in range(_rings.size() - 1, -1, -1):
		if not is_instance_valid(_rings[i]) or _rings[i].is_queued_for_deletion():
			_rings.remove_at(i)
		elif live != int(_rings[i].get_meta(&"stop")) or handled(parts, live):
			# Answered: cut off, before the crank under that hand can be taken for what rings.
			_rings[i].volume_db -= 300.0 * delta
		elif quiet:
			_rings[i].volume_db -= 300.0 * delta
	_ticks(ht, quiet)

## The bell that waits, once a ring: at the house's door for the whole Ward, and at the thing itself for whoever is indoors.
func _ring(b: Dictionary, stop: int, ring: float, lit_for: float) -> void:
	if _sounded == _told:
		return
	_sounded = _told
	if ring > 0.8:
		return
	rang.append([stop, snappedf(lit_for, 0.01)])
	_rings.append(_play(SND_RING, (b["node"] as Node3D).global_position, FAR, 0.0, ring))
	_rings.append(_play(SND_RING, legs[stop].pts[-1], IN_THE_HOUSE, -3.0, ring))
	for p: AudioStreamPlayer3D in _rings.slice(-2):
		p.set_meta(&"stop", stop)

## The twitch on the knobs nearest the ear.
func _ticks(ht: float, quiet: bool) -> void:
	var ear := _wall_ear()
	var now := ht * RUN
	var was := _head
	_head = now
	if live < 0 or quiet or not ear.is_finite() or was < 0.0 or now <= was or now - was > 2.0:
		return
	var on: Array = knobs[live]
	for i in range(0, on.size(), TICK_EVERY):
		var at := float(on[i][0])
		# Whether a twitch went over this knob since the last frame.
		if floorf((now - at) / APART) > floorf((was - at) / APART) and (on[i][1] as Vector3).distance_to(ear) < TICK_NEAR:
			_play(SND_TICK, on[i][1], NEAR, 0.0).pitch_scale = 0.94 + 0.03 * float(i % 5)

## What the test channel is told (`dangers`): where the line runs, each leg every metre, and where F is held (tools/address_job.mjs).
func told() -> Dictionary:
	var out := {}
	if base != null and base._recs.has(rec_id):
		out["stand"] = _plain(Rules.point_of(base._recs[rec_id], Vector3(0, 0, Rules.STAND)))
		out["hub"] = _plain(Rules.hub_of(base._recs[rec_id]))
	if index == 0 and not legs.is_empty():
		out["rang"] = rang
		out["line"] = legs.map(func(l: Line.Leg) -> Array: return range(0, ceili(l.length()) + 1).map(func(k: int) -> Array: return _plain(l.at(minf(float(k), l.length())))))
		out["live"] = live
	return out

static func _plain(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]

# --- the aim -----------------------------------------------------------------------------------------------------------

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var state := str(rec["state"])
	var held := _held
	_held = false
	if look.is_empty() or state == "done" or not Rules.looked_at(rec, look["at"], float(look["yaw"]), float(look["pitch"])) \
			or absf((look["at"] as Vector3).y - House.STAND_EYE - float(rec["y"])) > 1.2 or walled_off(Rules.hub_of(rec), look["at"], held):
		return []
	_held = true
	return [DEAD if state == "dead" else CRANK, Rules.FIRST + index]

## Whoever keeps F down on a crank that nobody turns turns it: a friend had it in hand and let go, or they looked away for a moment.
func press_again_of(rec: Dictionary) -> bool:
	return str(rec["state"]) == "lit"

## How far the crank has been turned, whoever turned it: it stays there.
func press_fill_of(rec: Dictionary, _holding: bool) -> float:
	return -1.0 if str(rec["state"]) == "dead" else Rules.cranked(rec, float(base.get("ht"))) / maxf(0.1, float(rec["n"][Rules.TOTAL]))
