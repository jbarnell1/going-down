# Down first, then out, on screen (North Star B6; T8a's rules, T8c). Everything here is the host's: the
# downs block of the newest snapshot (net/client.gd downs() and spots(): who is down, the host time they
# went down and the host time they are out unless healed, who holds F beside them since when, and this
# floor's red spots), counted against the host clock as this screen estimates it (play_link.gd "hostNow").
# Nothing is predicted: the timer is `until - hostNow`, the heal's bar `(hostNow - healFrom) / HEAL_TIME` (the host's own `healFor` when it sends one).
#  - Down (your own status "down"): the timer big and red at the top, "DOWN  7", with a bar that drains
#    over the run's own down time (until - at), and two lines: what can happen ("A CREWMATE CAN HOLD F
#    BESIDE YOU", or with nobody left on their feet "NOBODY IS LEFT TO HELP YOU UP") and what you can do
#    ("CRAWL: W A S D"). While a crewmate holds F beside you: "BOB IS HELPING YOU UP" and their hold's bar.
#    The view is on the floor (eye_height.gd DOWN) and the body crawls (play_link.gd).
#  - A crewmate down within reach (the rules' HEAL_REACH, a little inside it, on your level), you on your
#    feet: the prompt "HOLD F TO HELP" with the hold's bar. The bar is the host's hold: it fills only while
#    the host has you as their healer and you are holding F, and empties when you let go or step out of
#    reach, as the rules do (they start the count again).
#  - Out (your own status "out", with the down rule on): the screen goes dark: "OUT", "YOU REJOIN WHEN THE
#    CAR NEXT MOVES". With a crewmate still in it, the screen looks through their eyes instead (DV1,
#    client/crew_watch.gd, standing in for F3's cameras), with these words in one line above the caption.
#  - The pressures (DF1, from floor 8): with heals counted, the prompt says how many the crew has left on the floor;
#    with none, "NO HEALS LEFT ON THIS FLOOR" for the helper and the downed (who can still crawl).
#  - Red spots: one stain on the floor where each player who went out lay, for everyone, this floor only.
extends RefCounted

const NOBODY := "NOBODY IS LEFT TO HELP YOU UP"
const Run = preload("res://sim/run.gd")

## A crewmate this close (metres, feet to feet, same level) can be helped: the rules' reach, a little
## inside it so the prompt never shows where the host would not count the hold.
const HELP_REACH := Run.HEAL_REACH - 0.05
## DF1: the words when the crew has no heals left on this floor.
const NO_HEALS := "NO HEALS LEFT ON THIS FLOOR"
## The out screen's words.
const OUT_LINES: Array = ["OUT", "", "YOU REJOIN WHEN THE CAR NEXT MOVES"]

## DF1: whether the host's pressure block says no help can start: no heals left, and `my` has no free Field Dressing
## help here (`downed`: nobody but `my` has one).
static func no_heals(pressure: Variant, my: String, downed := false) -> bool:
	if not pressure is Dictionary or int((pressure as Dictionary)["heals"]) != 0:
		return false
	var free: Array = (pressure as Dictionary)["free"]
	if downed:
		for id: Variant in free:
			if str(id) != my:
				return false
		return true
	return not free.has(my)

# The HUD's words and bars this frame (see hud.gd).
var head := ""
var left := -1.0
var line := ""
var line2 := ""
var heal := -1.0
var out := false
var out_lines: Array = []
## The helper's prompt ("" for none), its bar (0..1, -1 for none) and whom it is for.
var prompt := ""
var fill := -1.0
var target := ""
## Seconds left on your own timer (-1 when you are not down), as shown.
var seconds := -1.0
## The host reports the Annex drag even when both bodies are stationary.
var dragged := false
var drag_yaw: Variant = null
var _drag_at := -1.0
var _drag_rear: Variant = null
var _drag_manual := false
## The red spots drawn (keys: player id and host time), and their root in the world.
var _spots := {}
var _root: Node3D = null

func reset() -> void:
	_clear_drag()
	head = ""
	left = -1.0
	line = ""
	line2 = ""
	heal = -1.0
	out = false
	out_lines = []
	prompt = ""
	fill = -1.0
	target = ""
	seconds = -1.0
	_spots = {}
	_root = null

## This frame. `s` the snapshot (play_link.gd), `my` this player's id, `names` by id, `holding` F held.
## `pressure` (DF1): the host's "pressure" block ({light, heals, free}) from floor 8, else null. With heals counted the
## helper's prompt says how many are left, and with none left (and no free Field Dressing) why there is no help.
func update(s: Dictionary, my: String, names: Dictionary, holding: bool, place := "", pressure: Variant = null) -> void:
	head = ""
	left = -1.0
	line = ""
	line2 = ""
	heal = -1.0
	out = false
	out_lines = []
	prompt = ""
	fill = -1.0
	target = ""
	seconds = -1.0
	var block: Variant = s.get("downs")
	if not block is Dictionary:
		_clear_drag()
		return
	var downs: Array = (block as Dictionary)["down"]
	var hn := float(s.get("hostNow", 0.0))
	var me: Dictionary = s["me"]
	var status := str(me["status"])
	if status != "down":
		_clear_drag()
	if status == "out":
		out = true
		out_lines = OUT_LINES.duplicate()
		return
	if status == "down":
		var d: Variant = _row(downs, my)
		if d == null:
			_clear_drag()
			return
		var dd: Dictionary = d
		_step_drag(dd, place)
		var until := float(dd["until"])
		var span := maxf(0.001, until - float(dd["at"]))
		seconds = maxf(0.0, until - hn)
		head = "DOWN  %d" % ceili(seconds)
		left = clampf(seconds / span, 0.0, 1.0)
		var healer := str(dd["healer"])
		if healer != "" and dd["healFrom"] != null:
			line = "%s IS HELPING YOU UP" % _name(names, healer)
			heal = clampf((hn - float(dd["healFrom"])) / float(dd.get("healFor", Run.HEAL_TIME)), 0.0, 1.0)
		elif no_heals(pressure, my, true):
			line = NO_HEALS
		elif _anyone_standing(s):
			line = "A CREWMATE CAN HOLD F BESIDE YOU"
		else:
			line = NOBODY
		line2 = "BEING DRAGGED" if dragged else "CRAWL: W A S D"
		return
	if status != "ok":
		return
	# On your feet: a downed crewmate in reach, the nearest.
	var best := HELP_REACH
	var who: Dictionary = {}
	for o: Dictionary in s.get("others", []):
		if str(o["status"]) != "down" or int(o["level"]) != int(me["level"]):
			continue
		var dist := Vector2(float(o["x"]) - float(me["x"]), float(o["z"]) - float(me["z"])).length()
		if dist <= best:
			best = dist
			who = o
	if who.is_empty():
		return
	target = str(who["id"])
	var row: Variant = _row(downs, target)
	if row == null:
		return
	var rd: Dictionary = row
	var healer := str(rd["healer"])
	if healer != "" and healer != my:
		prompt = "%s IS HELPING" % _name(names, healer)
		return
	if no_heals(pressure, my):
		prompt = NO_HEALS
		return
	prompt = "HOLD F TO HELP"
	if pressure is Dictionary and int(pressure["heals"]) > 0:
		prompt = "HOLD F TO HELP  (%d LEFT)" % int(pressure["heals"])
	fill = 0.0
	if holding and healer == my and rd["healFrom"] != null:
		fill = clampf((hn - float(rd["healFrom"])) / float(rd.get("healFor", Run.HEAL_TIME)), 0.0, 1.0)

## AV7V: a downed player's clear view along the floor: the yaw (the camera's convention) with the most open floor ahead
## and none of `bodies` (the standing residents, x and z) in the picture where that can be had. `free` says whether a
## crawling body may be at a point (x, z). `from`: where the player lies.
const CLEAR_FAR := 6.0
const CLEAR_WAYS := 24
const CLEAR_PITCH := -0.04
static func clear_look(from: Vector2, bodies: Array[Vector2], free: Callable) -> float:
	var best := 0.0
	var top := -INF
	for k in CLEAR_WAYS:
		var a := TAU * k / CLEAR_WAYS
		var way := Vector2(-sin(a), -cos(a))
		var open := 0.0
		while open < CLEAR_FAR and bool(free.call(from + way * (open + 0.25))):
			open += 0.25
		var score := open
		for b in bodies:
			var to := b - from
			var d := to.length()
			var off := absf(way.angle_to(to)) if d > 0.01 else 0.0
			if d < 2.0:   # over the player: his legs and arms reach well past his middle
				score -= 9.0 * clampf(1.0 - (off - 1.4) / 0.5, 0.0, 1.0) - 0.4 * off
			elif d < 8.0:
				score -= 3.0 * (1.0 - d / 8.0) * clampf(1.0 - (off - 0.8) / 0.3, 0.0, 1.0)
		if score > top + 1e-6:
			top = score
			best = a
	return wrapf(best, -PI, PI)

func _clear_drag() -> void:
	dragged = false
	drag_yaw = null
	_drag_at = -1.0
	_drag_rear = null
	_drag_manual = false

func keep_drag_look() -> void:
	if _drag_at >= 0.0:
		_drag_manual = true
		drag_yaw = null

func _step_drag(down: Dictionary, place: String) -> void:
	var drag: Variant = down.get("drag")
	if place != "annex" or down.get("by") != "catch" or not drag is Dictionary:
		_clear_drag()
		return
	var at := float(down["at"])
	if _drag_at != at:
		_clear_drag()
		_drag_at = at
	dragged = true
	var rear: Variant = drag["rear"]
	if rear == null:
		return
	if _drag_rear == null or absf(angle_difference(float(_drag_rear), float(rear))) > PI / 3.0:
		_drag_rear = rear
		if not _drag_manual:
			drag_yaw = rear


static func _row(downs: Array, id: String) -> Variant:
	for d: Dictionary in downs:
		if str(d["id"]) == id:
			return d
	return null

static func _name(names: Dictionary, id: String) -> String:
	return str(names.get(id, id)).to_upper()

## Whether any crewmate is still on their feet (one who could come and help).
static func _anyone_standing(s: Dictionary) -> bool:
	for o: Dictionary in s.get("others", []):
		if str(o["status"]) == "ok":
			return true
	return false

# --- the red spots --------------------------------------------------------------------------------

## Draws this floor's red spots under `root` (a node in the world, rebuilt with each floor): one stain per
## spot in the host's list, added once, removed when the host no longer has it.
func show_spots(root: Node3D, spots: Array) -> void:
	if root != _root:
		_root = root
		_spots = {}
	if root == null:
		return
	var want := {}
	for sp: Dictionary in spots:
		var key := "%s@%s" % [str(sp["playerId"]), str(sp["t"])]
		want[key] = true
		if not _spots.has(key):
			var n := _stain(key)
			n.position = Vector3(float(sp["x"]), float(sp["y"]) + 0.012, float(sp["z"]))
			root.add_child(n)
			_spots[key] = n
	for key: String in _spots.keys():
		if not want.has(key):
			(_spots[key] as Node).queue_free()
			_spots.erase(key)

## A stain: a dark red pool and a few splashes round it, laid out from the key (the same on every screen).
static func _stain(key: String) -> Node3D:
	var n := Node3D.new()
	n.name = "RedSpot"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.01, 0.015)
	mat.roughness = 0.2
	mat.metallic_specular = 0.8
	# A little of its own light, so it reads in the dark and under the emergency lights.
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.02, 0.02)
	mat.emission_energy_multiplier = 0.2
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	# The pool: a few overlapping ovals, flattened and turned, so its edge is uneven.
	var blobs: Array = []
	for i in 4:
		var a := rng.randf() * TAU
		var r := 0.0 if i == 0 else rng.randf_range(0.12, 0.26)
		blobs.append([cos(a) * r, sin(a) * r, rng.randf_range(0.2, 0.34), rng.randf_range(0.55, 1.0), rng.randf() * PI])
	# Drops and a smear thrown out from it.
	for i in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.42, 0.85)
		blobs.append([cos(a) * r, sin(a) * r, rng.randf_range(0.025, 0.08), rng.randf_range(0.4, 1.0), a])
	for b: Array in blobs:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(b[2])
		cyl.bottom_radius = float(b[2])
		cyl.height = 0.004
		cyl.radial_segments = 18
		cyl.rings = 1
		mi.mesh = cyl
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(float(b[0]), 0.0, float(b[1]))
		mi.rotation = Vector3(0.0, float(b[4]), 0.0)
		mi.scale = Vector3(1.0, 1.0, float(b[3]))
		n.add_child(mi)
	return n

## The spots drawn on this screen: [[x, y, z], ...] (tests).
func spots_drawn() -> Array:
	var out_list: Array = []
	for key: String in _spots:
		var n: Node3D = _spots[key]
		if is_instance_valid(n):
			out_list.append([n.position.x, n.position.y, n.position.z])
	return out_list

func describe() -> Dictionary:
	return {"head": head, "left": left, "seconds": seconds, "line": line, "line2": line2, "heal": heal, "out": out, "outLines": out_lines,
		"prompt": prompt, "fill": fill, "target": target, "spots": spots_drawn(), "dragged": dragged}
