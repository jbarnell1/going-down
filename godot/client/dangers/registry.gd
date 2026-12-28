# Dangers (DG0) on screen: every kind's view. A kind whose file does not exist yet is skipped. One line per kind,
# alphabetical; kinds never edit this list.
extends RefCounted

const VIEWS := {
	&"badge_doors": "res://client/dangers/badge_doors_view.gd",
	&"bed_count": "res://client/dangers/bed_count_view.gd",
	&"borrowed_light": "res://client/dangers/borrowed_light_view.gd",
	&"breakers": "res://client/dangers/breakers_view.gd",
	&"counterweight": "res://client/dangers/counterweight_view.gd",
	&"failing_lights": "res://client/dangers/failing_lights_view.gd",
	&"grabber": "res://client/dangers/grabber_view.gd",
	&"gusts": "res://client/dangers/gusts_view.gd",
	&"lens_lock": "res://client/dangers/lens_lock_view.gd",
	&"playthings": "res://client/dangers/playthings_view.gd",
	&"roost": "res://client/dangers/roost_view.gd",
	&"signatures": "res://client/dangers/signatures_view.gd",
	&"snare": "res://client/dangers/snare_view.gd",
	&"standpipes": "res://client/dangers/standpipes_view.gd",
	&"steam": "res://client/dangers/steam_view.gd",
	&"test_tile": "res://client/dangers/test_tile_view.gd",
	&"track_gap": "res://client/dangers/track_gap_view.gd",
	&"trapdoor": "res://client/dangers/trapdoor_view.gd",
	&"trunk_tags": "res://client/dangers/trunk_tags_view.gd",
	&"waking_toys": "res://client/dangers/waking_toys_view.gd",
	&"wrong_address": "res://client/dangers/wrong_address_view.gd",
}

static var _scripts := {}

## The view script of a kind, or null.
static func script_of(kind: StringName) -> Script:
	if _scripts.has(kind):
		return _scripts[kind]
	var s: Script = null
	if VIEWS.has(kind) and ResourceLoader.exists(String(VIEWS[kind])):
		s = load(String(VIEWS[kind]))
	_scripts[kind] = s
	return s

## SPD3: the names of the sounds a kind's view works out in its build (its static _sound(name) keeps each), for whoever
## has the time to have them worked out ahead (client/main.gd _ahead_dangers).
static func sounds_of(kind: StringName) -> Array:
	if kind == &"trapdoor":
		return ["hiss", "grit_loop"]
	var s := script_of(kind)
	return s.get_script_constant_map().get("KEYS", []) if s != null else []
