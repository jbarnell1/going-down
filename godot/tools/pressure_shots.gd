# Pictures of what the crew is told before the floors from 8 down (client/pressure_board.gd): the Company's sheet in the
# prison's hall from 3 m and from the bank room's door, and the lift's day monitor on the way to that floor, at the
# game's own picture size (480 x 270), enlarged three times. Never captures the mouse.
#   "$GODOT" --path godot --script res://tools/pressure_shots.gd -- shots=DIR floor=8 crew=4
# floor=15 for the third time round, crew=1 for somebody alone. With --headless it checks the lines and saves nothing.
extends SceneTree

const Board = preload("res://client/pressure_board.gd")
const PrisonView = preload("res://client/prison_view.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Places = preload("res://sim/places.gd")
const Run = preload("res://sim/run.gd")
const Clinic = preload("res://sim/clinic.gd")

var shots := "user://pressure_shots"
var floor_n := 8
var crew := 4
var view: SubViewport
var cam: Camera3D
var env: Environment

func _initialize() -> void:
	for raw in OS.get_cmdline_user_args():
		if raw.begins_with("shots="):
			shots = raw.substr(6)
		elif raw.begins_with("floor="):
			floor_n = int(raw.substr(6))
		elif raw.begins_with("crew="):
			crew = int(raw.substr(5))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots) if shots.begins_with("user://") else shots)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_main.call_deferred()

func _main() -> void:
	view = SubViewport.new()
	view.size = Vector2i(480, 270)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	view.add_child(we)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.05
	view.add_child(cam)
	cam.current = true
	var deck := Places.with_cycles(Places.FULL)
	var sheet := Board.lines(range(floor_n, Places.cycle_start(Places.cycle_of(floor_n))), deck, null, crew)
	var ride := Board.lines([floor_n], deck, null, crew)
	print("sheet: ", sheet)
	print("lift:  ", ride)
	var lv := Level.new()
	view.add_child(lv)
	lv.build(PrisonView.plain_plan(true), "prison")
	lv.set_light_level(1.0)
	lv.set_emergency(0.0)
	var b: Board = lv.get_meta(&"pressure_board")
	b.show_lines(sheet)
	var at := b.global_position
	await _shot(lv, Vector3(at.x, 1.65, at.z + 1.6), at, "sheet_near")
	await _shot(lv, Vector3(at.x, 1.65, at.z + 3.0), at, "sheet_3m")
	await _shot(lv, Vector3(at.x - 4.0, 1.65, at.z + 1.2), at + Vector3(0, -0.1, 0), "sheet_from_the_hall")
	lv.free()
	var lift := Lift.new()
	view.add_child(lift)
	lift.build(PlanDump.car_plain(Run.car_geometry(Clinic.generate_clinic("pressure-shots", floor_n))))
	lift.set_doors(false, true)
	lift.show_day(PackedStringArray(["DAY EARNED 1200 OF 7200", "BANK LOCKED"]))
	lift.show_pressures(ride)
	lift.update(0.1)
	env.ambient_light_color = Color(0.45, 0.47, 0.45)
	var mon := lift.day_point()
	var out := lift.global_transform.basis.z.normalized()
	await _shot(null, Vector3(mon.x, lift.global_position.y + 1.65, mon.z) + out * 2.4, mon, "lift_monitor")
	quit(0)

func _shot(lv: Level, from: Vector3, to: Vector3, name: String) -> void:
	cam.position = from
	cam.look_at(to, Vector3.UP)
	for _i in 12:
		if lv != null:
			lv.update_lights(1.0 / 30.0, from)
			env.ambient_light_color = lv.ambient_color(0.0)
		await process_frame
	if DisplayServer.get_name() == "headless":
		print("%s: camera at %s (no picture without a window)" % [name, str(from)])
		return
	var img := view.get_texture().get_image()
	img.resize(1440, 810, Image.INTERPOLATE_NEAREST)
	var path := shots.path_join("pressure_%d_%s.png" % [floor_n, name])
	if img.save_png(path) == OK:
		print("wrote ", ProjectSettings.globalize_path(path) if path.begins_with("user://") else path)
	else:
		printerr("could not write ", path)
