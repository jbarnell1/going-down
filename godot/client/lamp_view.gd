extends Control

const Lamp = preload("res://sim/lamp.gd")
const AMBER := Color("#ffd27a")
const PALE := Color("#f4f4ec")
## LK1: the beam drawn as a torch, not a sticker: a bright centre falling off smoothly to nothing at the cone's edge
## (SpotLight3D.spot_angle_attenuation: measured on this renderer, values above 1 soften the rim and below 1 harden it
## into a flat disc; 3 gave the torch's falloff in the prison practice room), a gentle fall with distance so
## a wall an arm's length away does not clip to white (spot_attenuation, the inverse-power exponent: below 1 is
## gentler than the physical square), a warm-white tint, and an energy that is plainly useful in the Arboretum's dark
## and only a warm pool in a lit room. Its reach and width are the rules' lamp (sim/lamp.gd), and it casts no shadow
## (LT1). The faint wider spill is the soft outer part of the same cone: a second light per carried lamp would cost
## a light slot on every mesh it meets (tests/test_light_pairs.gd keeps four for carried lamps) and frame time.
const BEAM_COLOR := Color(1.0, 0.87, 0.68)
const BEAM_ENERGY := 2.0
const BEAM_DECAY := 0.4
const BEAM_SOFT := 3.0
const BEAM_SPECULAR := 0.35

## LAMP1: how quickly another player's beam closes on the newest host row (seconds; the rows come 20 times a second,
## the screen draws every frame), and how far a row may move between updates before the beam jumps there instead of
## sweeping (a teleport, a floor change, a crewmate's lamp coming on).
const OTHERS_EASE := 0.06
const SNAP_METRES := 2.5

## The lit beams, by player id (what the game and the tools read). LAMP1: each carrier's light is one node kept for the
## floor (`_nodes`), shown and hidden; a key press never creates or frees one.
var beams := {}
var own := {}
var _nodes := {}
var _level: Node3D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

## Every drawn frame. `rows`: the host's lamp rows (whether each lamp is on, its charge and reach stay the host's).
## LAMP1: `own_eye` ({"at": Vector3, "yaw", "pitch"}: this screen's own eye point and aim, the same formula the rules
## use, sim/lamp.gd) poses this player's beam every frame from this machine, never waiting for a row; empty, the row
## poses it. Other players' beams ease toward their newest row over `dt`.
func update(level: Node3D, rows: Variant, my_id: String, own_eye: Dictionary = {}, dt := 0.0) -> void:
	if _level != level:
		for id: String in _nodes:
			if is_instance_valid(_nodes[id]):
				(_nodes[id] as Node).queue_free()
		_nodes.clear()
		beams.clear()
		_level = level
	own = {}
	var lit := {}
	if rows is Array:
		for row: Dictionary in rows:
			var id := str(row.playerId)
			if id == my_id:
				own = row
			if not row.on:
				continue
			lit[id] = true
			var beam: SpotLight3D = _nodes.get(id)
			if not is_instance_valid(beam):
				beam = make_beam()
				level.add_child(beam)
				_nodes[id] = beam
			var was_shown := beam.visible and beams.has(id)
			beam.visible = true
			beams[id] = beam
			beam.spot_range = float(row.range)
			if id == my_id and not own_eye.is_empty():
				beam.position = own_eye["at"]
				beam.rotation = Vector3(float(own_eye["pitch"]), float(own_eye["yaw"]), 0.0)
				continue
			var at := Vector3(float(row.x), float(row.y), float(row.z))
			var aim := Vector3(float(row.pitch), float(row.yaw), 0.0)
			if not was_shown or id == my_id or dt <= 0.0 or beam.position.distance_to(at) > SNAP_METRES:
				beam.position = at
				beam.rotation = aim
				continue
			var k := 1.0 - exp(-dt / OTHERS_EASE)
			beam.position = beam.position.lerp(at, k)
			beam.rotation = Vector3(lerp_angle(beam.rotation.x, aim.x, k), lerp_angle(beam.rotation.y, aim.y, k), 0.0)
	for id: String in beams.keys():
		if not lit.has(id):
			beams.erase(id)
	for id: String in _nodes:
		if not lit.has(id) and is_instance_valid(_nodes[id]):
			(_nodes[id] as Node3D).visible = false
	queue_redraw()

## One carried lamp's light, as every carrier's is drawn.
static func make_beam() -> SpotLight3D:
	var beam := SpotLight3D.new()
	beam.name = "CarriedLamp"
	beam.spot_angle = Lamp.HALF_DEG
	beam.spot_range = Lamp.REACH
	beam.light_color = BEAM_COLOR
	beam.light_energy = BEAM_ENERGY
	beam.spot_attenuation = BEAM_DECAY
	beam.spot_angle_attenuation = BEAM_SOFT
	beam.light_specular = BEAM_SPECULAR
	# LT1: no shadow. The beam moves every frame, so a shadowed one drew its shadow map
	# again every frame, and its texels crawled over the walls (the shimmer the owner saw).
	beam.shadow_enabled = false
	return beam

func _draw() -> void:
	if own.is_empty():
		return
	var px := maxf(1.0, floorf(size.y / 300.0))
	var time := ceili(float(own.charge))
	var word := "ON" if own.on else "OFF"
	var line := "L  LAMP %s  %d SEC" % [word, time] if time > 0 else "LAMP EMPTY"
	PixelFont.draw_shadowed(self, line, Vector2(10, size.y - 16.0 * px), px, AMBER if own.on else PALE)
