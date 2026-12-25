# DP1: what the floors below demand, told before the crew goes down. The rules are sim/run.gd's "Pressures"; this file
# only says, in at most MAX_LINES short lines, which of them are in force on the floors asked about and not on floors 1
# to 7. Two places print the same lines:
#   - the Company's sheet on the hall's wall in the prison (the node this file is), across from the bank room's door, only
#     on an evening whose next descent starts on floor 8 or deeper: what holds on any floor from there to the cycle's end;
#   - the lift's day monitor (client/lift.gd show_pressures), on the ride down and until the car has let everyone out:
#     what holds on the floor the car is going to.
# Every number is asked of the run's own functions with the live settings in force, so a pressure the host has turned
# back is not there, and nothing is there in cycle 1 or without the pressures (then the host sends no "pressure" block).
# Everything is worked out from the newest snapshot, so a player who joins late reads what the others read.
# No line says how a resident works, or why. The quota has no line: its number is on the screens already.
extends Node3D

const Run = preload("res://sim/run.gd")
const Places = preload("res://sim/places.gd")
const Entity = preload("res://sim/entity.gd")
const Settings = preload("res://sim/settings.gd")
const Prison = preload("res://sim/prison.gd")
const HostRules = preload("res://net/host_rules.gd")

const MAX_LINES := 4
## The longest line there can be: the sheet is this wide, and the lift's monitor is wider (Lift.DAY_COLS).
const COLS := 20
## The near light's reach without the pressure (client/main.gd NEAR_LIGHT_REACH; tests/test_pressure_board.gd holds them
## together).
const NEAR_LIGHT := 4.0
## A crew this big or smaller has nobody to help anybody up.
const ALONE := 1
const GROUPS := {3: "THREES", 4: "FOURS", 5: "FIVES", 6: "SIXES", 7: "SEVENS"}
## The floors of a cycle with a clock of their own instead of the Tenant's start here (the Hanging Ward, the Reactor).
const OWN_CLOCK_FROM := 6

# --- the words ----------------------------------------------------------------------------------------------------------

## The lines for `depths` together: each pressure once, at its hardest there, against what floor 7 and up have. `crew`
## the players going down; `downs` whether anyone can be helped up at all.
static func lines(depths: Array, deck: Array, tuning: Settings.Values, crew: int, downs := true) -> PackedStringArray:
	var s := Run.RunState.new()
	s.pressures = true
	# Its own list: a new state's deck is the shared default itself, and writing into that changes every later run's.
	s.deck = Run.deck_of(deck)
	s.tuning = tuning
	s.downs = downs
	var plain_minutes := Settings.i(tuning, &"tenant.minutes", HostRules.TENANT_MINUTES)
	var plain_need := Entity.watch_need(crew)
	var light := NEAR_LIGHT
	var heals := 0
	var need := plain_need
	var minutes := plain_minutes
	for d: int in depths:
		s.depth = d
		if Run.pressure_cycle(s) < 2:
			continue
		var local := Places.local_depth(d, deck)
		light = minf(light, Run.pressure_near_light(s))
		var limit := Run.pressure_heal_limit(s)
		if crew > ALONE and limit > 0:
			heals = limit if heals == 0 else mini(heals, limit)
		if local < Places.FIXED.size() and Places.resident_in(Places.FIXED[local], true).stillness:
			need = maxi(need, Run.pressure_watch_need(s, crew, plain_need))
		if local < OWN_CLOCK_FROM:
			minutes = mini(minutes, Run.pressure_tenant_minutes(s, plain_minutes))
	var out := PackedStringArray()
	if light <= 0.0:
		out.append("BRING YOUR OWN LIGHT")
	elif light < NEAR_LIGHT:
		out.append("LESS LIGHT NEAR YOU")
	if heals > 0:
		out.append("%d REVIVAL%s A FLOOR" % [heals, "" if heals == 1 else "S"])
	if need > plain_need:
		out.append("STAY IN %s" % GROUPS[need])
	if minutes < plain_minutes:
		out.append("TENANT IN %d MINUTES" % minutes)
	return out

## How many go down, from a snapshot: everyone in the run but those the car left behind.
static func crew_of(latest: Dictionary) -> int:
	var n := 0
	for p: Dictionary in latest.get("players", []):
		if bool(p.get("active", true)) and str(p.get("status", "")) != "leftBehind":
			n += 1
	return n

## The floor the next descent starts on, from a snapshot taken in the prison: the settled day's own, else the start of
## the cycle the crew is in.
static func next_start(latest: Dictionary) -> int:
	var day: Variant = latest.get("day")
	var result: Variant = (day as Dictionary).get("result") if day is Dictionary else null
	if result is Dictionary:
		if (result as Dictionary).has("next_start"):
			return int((result as Dictionary)["next_start"])
		if str((result as Dictionary).get("kind", "")) == "game_over":
			return 1
	return Places.cycle_start(int(latest.get("cycle", 1)) - 1)

## The sheet's lines for a snapshot: [] off the prison and before a descent that starts above floor 8.
static func board_lines(latest: Variant, deck: Array, tuning: Settings.Values) -> PackedStringArray:
	if not latest is Dictionary:
		return PackedStringArray()
	var w: Dictionary = latest
	if w.get("pressure") == null or int(w.get("depth", -1)) != 0:
		return PackedStringArray()
	var from := next_start(w)
	return lines(range(from, Places.cycle_start(Places.cycle_of(from))), deck, tuning, crew_of(w), w.has("downs"))

## The monitor's lines for a snapshot: riding down, the next floor's; from the arrival until the car has let everyone
## out, this floor's; else [].
static func ride_lines(latest: Variant, deck: Array, tuning: Settings.Values) -> PackedStringArray:
	if not latest is Dictionary:
		return PackedStringArray()
	var w: Dictionary = latest
	var depth := int(w.get("depth", 0))
	if w.get("pressure") == null or depth < 1:
		return PackedStringArray()
	match str(w.get("phase", "")):
		"riding":
			# With the day settled the car is on its way up.
			if w.get("day") is Dictionary and (w["day"] as Dictionary).get("result") != null:
				return PackedStringArray()
			# The host's own next floor where it is not the one below (Protocol "next").
			depth = int(w["next"]) if w.get("next") != null else depth + 1
		"arriving", "unloading":
			pass
		_:
			return PackedStringArray()
	return lines([depth], deck, tuning, crew_of(w), w.has("downs"))

# --- the sheet ------------------------------------------------------------------------------------------------------------

const HEADING := "BELOW"
## The hall's cell whose north wall it hangs on: across from the bank room's door, so everyone coming away from the shop
## faces it, and everyone going between the lift and the bunks passes it. Between cells 1 and 2's doors.
const CELL := Vector2i(Prison.BANK_DOOR_X, Prison.HALL_ROW)
const MIDDLE_Y := 1.6
## A font pixel on the wall (m): a capital is 11 cm tall, 7 rows of the 480 x 270 picture from 3 m.
const PX_M := 0.016
const PAD := 6
const HEAD_SCALE := 2
const HEAD_GAP := 7
const LINE := 11
const PAPER := Color(0.93, 0.9, 0.8)
const INK := Color(0.12, 0.12, 0.13)
const HEAD_INK := Color(0.55, 0.1, 0.07)
const BACKING := Color(0.22, 0.25, 0.26)
const BACKING_LAP := 0.03
const BACKING_T := 0.02

## What the sheet says now ([]: it is not there).
var shown := PackedStringArray()
## How big the paper is (m).
var paper := Vector2.ZERO
var _sheet: MeshInstance3D
var _back: MeshInstance3D

## Makes the (empty, hidden) sheet of a prison drawn by `lv`; client/main.gd finds it as the level's "pressure_board".
static func hang(lv: Level) -> Node3D:
	var b: Node3D = (load("res://client/pressure_board.gd") as GDScript).new()
	b.name = "PressureBoard"
	b.visible = false
	var c := lv.cell_center(0, CELL.x, CELL.y)
	b.position = Vector3(c.x, MIDDLE_Y, c.z - Level.S * 0.5 + Level.WALL_T * 0.5)
	lv.add_child(b)
	lv.set_meta(&"pressure_board", b)
	return b

## Prints `text` on the sheet; [] takes it down. Called every frame: painted again only when the words change.
func show_lines(text: PackedStringArray) -> void:
	if text == shown:
		return
	shown = text.duplicate()
	visible = not text.is_empty()
	if text.is_empty():
		return
	if _sheet == null:
		_back = _part("PressureBack", BoxMesh.new())
		_back.material_override = Level.prop_material(BACKING)
		_sheet = _part("PressureSheet", QuadMesh.new())
	var img := picture(text)
	paper = Vector2(img.get_size()) * PX_M
	(_back.mesh as BoxMesh).size = Vector3(paper.x + BACKING_LAP * 2.0, paper.y + BACKING_LAP * 2.0, BACKING_T)
	_back.position.z = BACKING_T * 0.5
	(_sheet.mesh as QuadMesh).size = paper
	_sheet.position.z = BACKING_T + 0.003
	img.generate_mipmaps()
	_sheet.material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(img), false, 0.0, 0.12)

func _part(part_name: String, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## The printed sheet, one texel a font pixel.
static func picture(text: PackedStringArray) -> Image:
	var head_h := 7 * HEAD_SCALE
	var img := Image.create(COLS * 6 - 1 + PAD * 2, PAD * 2 + head_h + HEAD_GAP + text.size() * LINE - (LINE - 7), false, Image.FORMAT_RGBA8)
	img.fill(PAPER)
	PixelFont.blit(img, HEADING, Vector2i(PAD, PAD), HEAD_INK, Vector2i(HEAD_SCALE, HEAD_SCALE))
	for i in text.size():
		PixelFont.blit(img, text[i], Vector2i(PAD, PAD + head_h + HEAD_GAP + i * LINE), INK)
	return img
