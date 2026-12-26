# Records the Orderly's trolley headless through the game's own sound code and buses, for tools/trolley_mix.mjs:
#   old|new_open|wall_1|8|20   so many metres behind you, in the clear or through a wall, 30 s of rolling (the Entity bus);
#                              old: the two loops as they were before the trolley was made quiet
#   hum                        the Clinic's own hum, which it has to be told from
#   approach                   20 s of one real approach on a real floor, up to where it could first be seen and on to you,
#                              with the hum and its breath (the Master bus)
# Usage: godot --headless --path godot -s res://tools/trolley_mix.gd -- <out folder>
extends SceneTree

const Sfx = preload("res://client/sfx.gd")
const AirSound = preload("res://client/air_sound.gd")
const Plans = preload("res://tests/plans.gd")
const Entity = preload("res://sim/entity.gd")
const Move = preload("res://sim/move.gd")

const SECS := 30.0
const APPROACH_S := 20.0
const EYE := 1.6

var out := ""
var world: Node3D
var cam: Camera3D
var sfx: Sfx
var cap: AudioEffectCapture
var rate := 44100.0
var marks := {}

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	rate = AudioServer.get_mix_rate()
	world = Node3D.new()
	root.add_child(world)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0.0, EYE, 0.0)
	cam.make_current()
	sfx = Sfx.new()
	world.add_child(sfx)
	sfx.setup(world)
	_run.call_deferred()

func _listen(bus: String) -> int:
	cap = AudioEffectCapture.new()
	cap.buffer_length = 2.0
	var i := AudioServer.get_bus_index(bus)
	AudioServer.add_bus_effect(i, cap)
	return i

func _record(name: String, bus: String, secs: float, frame: Callable) -> void:
	var i := _listen(bus)
	await process_frame
	cap.clear_buffer()
	var data := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	while data.size() < int(secs * rate) * 2:
		var now := Time.get_ticks_usec()
		frame.call((now - last) / 1e6)
		last = now
		await process_frame
		for v in cap.get_buffer(cap.get_frames_available()):
			data.append(v.x)
			data.append(v.y)
	AudioServer.remove_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1)
	var f := FileAccess.open(out.path_join(name + ".f32"), FileAccess.WRITE)
	f.store_buffer(data.slice(0, int(secs * rate) * 2).to_byte_array())
	f.close()
	for p: AudioStreamPlayer3D in [sfx.squeak, sfx.roll, sfx.orderly_breath]:
		p.stop()
	await create_timer(0.3).timeout

func _run() -> void:
	Engine.max_fps = 60
	await create_timer(0.5).timeout
	await _record("hum", "Ambience", 6.0, func(_d: float) -> void: sfx.set_hum(1.0))
	sfx.hum.stop()
	var squeak := (load("res://assets/sfx/orderly/trolley_squeak.ogg") as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	var roll := (load("res://assets/sfx/orderly/trolley_roll.ogg") as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	squeak.loop = true
	roll.loop = true
	for wall: bool in [false, true]:
		for d: float in [1.0, 8.0, 20.0]:
			var pose := {"x": 0.0, "y": 0.0, "z": sqrt(maxf(0.0, d * d - 1.2 * 1.2)), "anim": "walk"}
			var g := pow(1.0 - d / Entity.HEAR_RANGE, 2.0) * (Entity.MUFFLED_GAIN if wall else 1.0)
			var name := "%s_%d" % ["wall" if wall else "open", int(d)]
			var players: Array[AudioStreamPlayer3D] = []
			AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("Trolley"), 0, wall)
			for k in 2:
				var p := AudioStreamPlayer3D.new()
				p.stream = [squeak, roll][k]
				p.bus = &"Trolley"
				p.max_db = 0.0
				p.max_distance = 40.0
				p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
				p.attenuation_filter_db = 0.0
				p.volume_db = Sfx.BASE_DB + Sfx.trolley_db(g, wall) - 4.0 * k
				world.add_child(p)
				p.position = Vector3(0.0, 0.4, float(pose.z))
				p.play()
				players.append(p)
			await _record("old_" + name, "Entity", SECS, func(_d: float) -> void: pass)
			for p in players:
				p.free()
			sfx.wheels.reset("trolley-mix", 1, 0)
			await _record("new_" + name, "Entity", SECS, func(dt: float) -> void:
				sfx.update(dt, {"gain": g, "muffled": wall}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, Entity.HUNT_SPEED))
	await _approach()
	var j := FileAccess.open(out.path_join("marks.json"), FileAccess.WRITE)
	j.store_string(JSON.stringify({"rate": rate, "marks": marks}))
	j.close()
	quit(0)

## One approach as the rules walk it, the last APPROACH_S of it, the crew member at the lift with their back to it.
func _approach() -> void:
	var p := Plans.plan("trolley-mix", 2)
	var me := Move.body_at_cell(p, p.landing)
	var st := Entity.create_orderly(p)
	st.mode = &"hunting"
	var look := AirSound.Ahead.new()
	var way: Array = []
	for i in int(120.0 * 60.0):
		st = Entity.step_entity(p, st, [Entity.PlayerView.make("me", me, EYE, atan2(st.body.x - me.x, st.body.z - me.z), 0.0, 90.0, 60.0, true)] as Array[Entity.PlayerView], 1.0 / 60.0).state
		var a := AirSound.audibility(p, st, me, EYE)
		way.append({"x": st.body.x, "y": st.body.y, "z": st.body.z, "v": st.speed, "g": a.gain, "m": a.muffled, "ahead": a.muffled and look.look(p, st, me, EYE)})
		if st.mode != &"hunting" or not st.moving and i > 600:
			break
	way = way.slice(maxi(0, way.size() - int(APPROACH_S * 60.0)))
	var off := Vector3(me.x, me.y + EYE, me.z)
	world.position = Vector3.ZERO
	cam.position = off
	var last: Dictionary = way[-1]
	cam.rotation.y = atan2(float(last.x) - me.x, float(last.z) - me.z)
	sfx.wheels.reset("trolley-mix", 2, 0)
	sfx._clinic = true
	var log: Array = []
	var clock := [0.0]
	await _record("approach", "Master", APPROACH_S, func(dt: float) -> void:
		clock[0] += dt
		var i := int(clock[0] * 60.0)
		var f: Dictionary = way[mini(i, way.size() - 1)]
		var moving := i < way.size()
		var pose := {"x": f.x, "y": f.y, "z": f.z, "anim": "walk"}
		var c := sfx.wheels.cues
		sfx.set_hum(1.0)
		sfx.update(dt, {"gain": float(f.g) if moving else 0.0, "muffled": f.m, "ahead": f.ahead}, pose, 0.0, 0.0, 0.0, false, 0.0, Vector3.ZERO, f.v)
		sfx._orderly(dt, {"pose": pose, "mode": "hunting", "moving": moving, "distance": Vector2(float(f.x) - me.x, float(f.z) - me.z).length()})
		log.append([clock[0], f.g, f.m, Vector3(f.x, f.y + 0.4, f.z).distance_to(off), sfx.wheels.cues > c, moving]))
	marks["approach"] = log
