# The downloaded Windows game starts itself again once, with the engine's own search for game controllers switched off.
# That search stops the picture for about 55 ms every 2.75 s, on every floor (tools/perf_floors.mjs), and the engine reads
# the switch only while it starts, so the game cannot set it for itself. Its other ways of finding a controller stay on.
# An autoload: the engine makes it before it loads the main scene, so the first start ends within moments, with nothing
# loaded. Everything else is left alone: the browser, the server, a run from source, a run without a window and scripted
# runs, whose tools hold on to the process they started. If the second start cannot be made, this one simply goes on.
extends Node

const SWITCH := "SDL_JOYSTICK_HIDAPI"
## Set for the second start, so that there is never a third, whatever becomes of the switch.
const MARK := "GOING_DOWN_SECOND_START"
## What a scripted run has among its arguments (client/main.gd).
const SCRIPTED: Array[String] = ["auto=1", "testport=", "scene=", "server"]

func _init() -> void:
	if not wanted(OS.has_feature("windows") and OS.has_feature("template") and not OS.has_feature("server"),
			DisplayServer.get_name() == "headless", OS.get_cmdline_user_args(), OS.get_environment(SWITCH), OS.get_environment(MARK)):
		return
	OS.set_environment(SWITCH, "0")
	OS.set_environment(MARK, "1")
	if OS.create_process(OS.get_executable_path(), arguments(OS.get_cmdline_args(), OS.get_cmdline_user_args())) > 0:
		OS.kill(OS.get_process_id())

## Whether this start is to be followed by a second one.
static func wanted(downloaded: bool, headless: bool, user_args: PackedStringArray, the_switch: String, mark: String) -> bool:
	if not downloaded or headless or not the_switch.is_empty() or not mark.is_empty():
		return false
	for raw in user_args:
		var arg := raw.trim_prefix("--")
		for s in SCRIPTED:
			if arg == s or (s.ends_with("=") and arg.begins_with(s)):
				return false
	return true

## The second start is given what the first was given.
static func arguments(engine: PackedStringArray, user: PackedStringArray) -> PackedStringArray:
	var out := engine.duplicate()
	if not user.is_empty():
		out.append("--")
		out.append_array(user)
	return out
