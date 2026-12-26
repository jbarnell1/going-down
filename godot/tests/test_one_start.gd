# net/one_start.gd: the downloaded Windows game starts itself again once, and nothing else ever does.
extends RefCounted

const T = preload("res://tests/t.gd")
const OneStart = preload("res://net/one_start.gd")

func test_a_friend_who_opens_the_game_gets_one_second_start(t: T) -> void:
	t.check(OneStart.wanted(true, false, [], "", ""), "the first start is followed by a second")
	t.check(not OneStart.wanted(true, false, [], "0", "1"), "the second is not followed by a third")
	t.check(not OneStart.wanted(true, false, [], "", "1"), "nor when the switch was lost on the way")
	t.check(not OneStart.wanted(true, false, [], "1", ""), "whoever has set the switch keeps their own choice")
	t.check(OneStart.wanted(true, false, ["quality=low", "name=auto"], "", ""), "with ordinary arguments too")

func test_nothing_else_starts_twice(t: T) -> void:
	t.check(not OneStart.wanted(false, false, [], "", ""), "not the browser, the server or a run from source")
	t.check(not OneStart.wanted(true, true, [], "", ""), "not a run without a window")
	for a: String in ["auto=1", "--auto=1", "testport=4460", "scene=tape", "server"]:
		t.check(not OneStart.wanted(true, false, ["seed=x", a], "", ""), "not a scripted run (%s)" % a)

func test_the_second_start_is_given_what_the_first_was(t: T) -> void:
	t.eq(OneStart.arguments(["--resolution", "1280x720"], ["quality=low", "seed=a b"]),
		PackedStringArray(["--resolution", "1280x720", "--", "quality=low", "seed=a b"]), "every argument, in its place")
	t.eq(OneStart.arguments([], []), PackedStringArray(), "none when there was none")

## Before everything else, so that nothing is loaded twice, and from a folder that the server has too (its build leaves
## client/ out, and an autoload that is missing is an error there).
func test_it_comes_first(t: T) -> void:
	var cfg := ConfigFile.new()
	t.eq(cfg.load("res://project.godot"), OK, "the project's settings are read")
	var first := cfg.get_section_keys("autoload")[0] if cfg.has_section("autoload") else ""
	t.eq(str(cfg.get_value("autoload", first, "")).trim_prefix("*"), "res://net/one_start.gd", "the first thing the engine makes")
