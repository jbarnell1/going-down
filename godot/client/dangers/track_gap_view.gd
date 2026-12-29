# The missing piece on screen (MP1; the rules are sim/dangers/track_gap.gd). A view for the gap, one for the flap and one for
# the elbow, wherever it is: in the flap's tray, in somebody's hand, on the floor. The track itself, its ball, its lever and
# the wheel once it is fitted are the toy's own (client/dangers/playthings_view.gd).
#
# WHAT IT SAYS WITHOUT WORDS. What belongs together is one yellow: the rim of the empty socket, the mouth of the chute under
# it, the pipe over the flap, the flap, and the lost wheel in its tray. A ball that falls is heard all its way: into the
# chute and knock by knock along the way it takes. Then a moment of nothing, and the flap: a clap in two parts, a crack and a
# lower thump, like nothing else on the floor. It claps again every CLAP_EVERY s, in its place, until the wheel is taken, loud
# enough for the whole floor and through walls (its thump is what a wall lets through), quieter in a count and with the Minder
# near (_hush). And a track with a gap is never quite still: a wheel ticks now and then, near enough to be found by. The wheel
# itself does the same where somebody left it on the floor, and then it alone: one thing calls at a time (_calls).
#
# WHERE TO. With nothing between, each of these is heard from where it is. Behind walls and floors it is heard from the first
# opening on the way there (client/dangers/way_heard.gd), clearly to one side, and louder the shorter that way is.
#
# Everything goes by the host's states and times: the flap's swing, the ball's knocks and the claps are where they are on
# every screen, also on one that comes late. Sounds: recordings the game already has. The models are
# assets_src/blender/missing_piece's (assets/props/missing_piece), lit as the toys are.
extends "res://client/dangers/playthings_view.gd"

const Gap = preload("res://sim/dangers/track_gap.gd")
const Way = preload("res://client/dangers/way_heard.gd")
const Batch = preload("res://client/model_batch.gd")

const MINE := "res://assets/props/missing_piece/"
const PUSH := "HOLD F  SEND A BALL"
const TAKE := "F  TAKE"
const FIT := "HOLD F  FIT"
const HAND := "HOLD F  TAKE PIECE"
## MP1d: where the hide before them has room: F tapped still hides (client/main.gd press_lock).
const HIDE_OR_HAND := "TAP F  HIDE    HOLD F  TAKE PIECE"

## [file, category, trim, pitch, unit size, how far heard (m)]; for the clap and the rattle,
## which have to be followed (CALLS), the dB each metre of the way takes off and how far it is before more is taken.
const SAYS := {
	"push": ["recreation/payroll/lever.wav", &"effect", 0.0, 1.0, 3.0, 20.0],
	"fall": [OWN + "clatter.ogg", &"effect", 0.0, 0.85, LOUD[0], 34.0],
	"knock": [OWN + "tick.ogg", &"effect", 0.0, 0.62, 12.0, 90.0],
	"crack": ["shop/stamp_2.ogg", &"effect", 0.0, 1.2, 0.08, 70.0],
	"thump": ["dangers/bed_count/stamp.ogg", &"effect", 0.0, 0.75, 0.16, 70.0],
	"rattle": [OWN + "tick.ogg", &"effect", -3.0, 1.3, 0.11, 45.0],
	"lies": [OWN + "tick.ogg", &"effect", -3.0, 1.3, 0.11, 70.0],
	"take": ["search/handoff.ogg", &"item", 0.0, 1.0, 1.5, 8.0],
	"drop": ["search/drop_1.ogg", &"item", 0.0, 1.0, 1.5, 12.0],
	"lay": ["search/drop_1.ogg", &"item", -10.0, 1.0, 1.5, 5.0],
	"fit": ["recreation/payroll/stop.wav", &"effect", 0.0, 0.8, 3.0, 16.0],
	"bell": [OWN + "bell.ogg", &"effect", 0.0, 1.0, 4.0, 26.0],
}
const CALLS: Array[String] = ["crack", "thump", "rattle", "lies"]
const BEYOND := 1.0   # dB a metre past that
## The engine pans every sound at half strength (project setting): one at 25 degrees is 2 dB louder in the nearer ear, which
## nobody turns for. These are panned nearly whole.
const PAN := 1.7
## How much of the bright part a wall and the way take off at the most (dB; the engine's own is 24): it is the bright part
## that says where to.
const DULL := -6.0
## MP1c: and what comes straight through a floor loses (Way.through): nearly all of it.
const DULL_FLOOR := -24.0
const DULL_HZ := 1300.0
## MP1c: the wheel on the floor steps back for the Minder from further off than a toy does (m), and further (dB): whoever stands
## over it hears him, also his hands and feet, which are not loud.
const LIES_QUIET_NEAR := 20.0
const LIES_QUIET_DB := 20.0
## The knocks between the chute and the flap, and the seconds between them (the last leaves a lull before the flap); the rattle at
## the open gap.
const KNOCKS := 8
const KNOCK_STEP := 0.355
const RATTLE_EVERY := 6.0
const RATTLE_TICKS: Array[float] = [0.0, 0.16, 0.42]
## The flap: its hinge on the box; how often it claps and when in each its parts are heard; how far it flies up for the ball and
## for each clap after it (degrees); and the silent sway between, how far, how long a swing and how fast it calms.
const HINGE := Vector3(0.0, 1.345, 0.200)
const CLAP_EVERY := 7.0
const CLAP: Array[float] = [0.0, 0.26]
const JUMP_TO := 82.0
const LIFT_TO := 55.0
const SWAY := 9.0
const SWAY_TIME := 1.3
const SWAY_CALMS := 2.0
## PO2: how much further back (dB) the clap and the open gap's rattle stand for somebody who sits in a hide while the Minder searches: they listen for him.
## For them alone, and it comes and goes with _hush, in a third of a second.
const HIDDEN_DB := 14.0
const DOOR_BALL := Vector3(0.12, 0.83, 0.19)
## The elbow in its tray, in its carrier's own hand from their camera, in a friend's hands from their feet, on the floor.
const IN_TRAY := Vector3(0.0, 0.925, 0.165)
const IN_HAND := Vector3(-0.24, -0.17, -0.44)
const HAND_SCALE := 0.62
const HELD_OUT := Vector3(0.0, 1.16, -0.34)

var part := ""
var shell: MeshInstance3D = null
var door: MeshInstance3D = null
var fallen: MeshInstance3D = null
var held_by := ""
## Tests: how many of each sound were begun.
var said := {}
var _to := Vector3.INF
var _way := PackedVector3Array()
var _knocked := -1
var _clapped := -1
var _rattled := -1
var _hand_on := -1.0

func build(rec: Dictionary, ctx: Dictionary) -> void:
	plan = ctx.get("plan")
	part = Gap.part_of(rec)
	var lv: Variant = ctx.get("level")
	if lv is Node and is_instance_valid(lv):
		if (lv as Node).has_meta(&"playroom"):
			_pv = (lv as Node).get_meta(&"playroom")
			if part == "flap":
				clear_wall(_pv, lv, rec)
		if (lv as Node).has_method(&"corruption_at"):
			_corr = float((lv as Node).call(&"corruption_at", Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))))
	match part:
		"gap":
			shell = _mine("gap")
			var at: Vector3 = Rules.THINGS[Rules.PIECE + Gap.WHEEL]
			shell.position = Vector3(at.x, at.y, RAIL_Z)
		"flap":
			shell = _mine("flap")
			door = _mine("flap_door")
			door.position = HINGE
			add_child(door)
			fallen = _shown("Fallen", _coloured("ball", func(s: SurfaceTool) -> void: _ball(s, Vector3.ZERO, BALL_R, PlayroomView.RED * 1.1)), _lit(null))
			fallen.position = DOOR_BALL
			fallen.visible = false
			add_child(fallen)
		"elbow":
			shell = _mine("elbow")
	add_child(shell)
	# What was over before this screen came is not heard again.
	var ht := float(base.get("ht")) if base != null else float(rec["since"])
	var age := ht - float(rec["since"])
	_knocked = _knock_of(age)
	_clapped = _clap_of(age)
	_rattled = _rattle_of(ht)
	frame(rec, ht, 0.0)

func _mine(what: String) -> MeshInstance3D:
	var made: Array = Batch.model(MINE + what + ".glb")
	return _shown(what.to_pascal_case(), made[0], _lit(made[1]))

## The floor's big soft-play pieces before the flap are left out, as before a toy.
static func clear_wall(pv: Object, lv: Node, rec: Dictionary) -> void:
	var yaw := float(rec["yaw"])
	var out := Vector2(sin(yaw), cos(yaw))
	var at := Vector2(float(rec["x"]), float(rec["z"]))
	var side := Vector2(out.y, -out.x) * 0.35
	var own := Rect2(at + side, Vector2.ZERO).expand(at - side).expand(at + out * 1.8)
	var list: Array = pv.get("pieces")
	for i in list.size():
		var p: Dictionary = list[i]
		if int(p["level"]) == int(rec["level"]) and (p["cells"] as Array).any(func(c: Vector2i) -> bool:
				return Rect2(Vector2(c) * PlayroomView.S, Vector2.ONE * PlayroomView.S).intersects(own)):
			var n := lv.get_node_or_null("Piece_%s_%d" % [p["kind"], i])
			if n != null:
				(n as Node3D).visible = false

func _parts() -> Dictionary:
	return Gap.parts_of((base.get("block") as Dictionary).get("r", [])) if base != null else {}

# --- sounds -----------------------------------------------------------------------------------------------------

func _at() -> Vector3:
	var up := Vector3(0, 1.2, 0.3)
	if part == "gap":
		up = Rules.THINGS[Rules.PIECE + Gap.WHEEL]
	elif part == "elbow":
		return global_position + Vector3(0, 0.3, 0) if is_inside_tree() else position
	return (global_transform if is_inside_tree() else transform) * up

func _say(what: String, at: Vector3, pitch := 1.0, ear := _wall_ear()) -> void:
	var row: Array = (SAYS[what] as Array).duplicate()
	row[3] = float(row[3]) * pitch
	var p := play_cue(stream(row[0]), at, row[1], row[2])
	_place(p, row)
	if what in CALLS or what == "knock":
		_from_the_way(p, what, at, ear)
	said[what] = int(said.get(what, 0)) + 1

func _from_the_way(p: AudioStreamPlayer3D, what: String, at: Vector3, ear: Vector3) -> void:
	var from := Way.heard(plan, ear, at)
	p.global_position = from
	p.panning_strength = PAN
	p.attenuation_filter_db = DULL
	if what in CALLS and ear.is_finite():
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.max_distance = 0.0
		var far := ear.distance_to(from)
		if what == "lies" and Way.through(ear, at) < far:
			far = Way.through(ear, at)
			p.attenuation_filter_db = DULL_FLOOR
			p.attenuation_filter_cutoff_hz = DULL_HZ
		p.volume_db = level_of(what, far) - quiet

## How loud a call is at the end of so many metres of way (dB).
static func level_of(what: String, far: float) -> float:
	var row: Array = SAYS[what]
	return float(row[2]) - float(row[4]) * far - BEYOND * maxf(0.0, far - float(row[5]))

func event(e: Dictionary, _ht: float) -> void:
	if str(e.get("type", "")) == "dangerCue" and SAYS.has(str(e["cue"])):
		_say(str(e["cue"]), Vector3(float(e["x"]), float(e["y"]) + 0.3, float(e["z"])) if part == "elbow" and e.has("x") else _at())

## Which knock on the way a ball sent `age` seconds ago has had (-1 none), and where it is.
static func _knock_of(age: float) -> int:
	return clampi(floori((age - Gap.FALLEN) / KNOCK_STEP) - 1, -1, KNOCKS - 1)

## (The pipes go over the way on foot; straight only where there is none.)
static func knock_at(way: PackedVector3Array, k: int) -> Vector3:
	var u := float(k + 1) / (KNOCKS + 1) * (way.size() - 1)
	var i := mini(floori(u), way.size() - 2)
	return way[i].lerp(way[i + 1], u - i) + Vector3.UP * 0.25

func _pipes(from: Vector3, to: Vector3) -> PackedVector3Array:
	var way := Way.way(plan, from, to) if plan != null else PackedVector3Array()
	return way if way.size() > 1 else PackedVector3Array([from, to])

## MP1c: whether this part rattles now: the wheel where it lies on the floor (sim/dangers/track_gap.gd calls), else the open gap.
func _calls(rec: Dictionary) -> bool:
	if part == "elbow":
		return Gap.calls(rec)
	var elbow: Dictionary = _parts().get("elbow", {})
	return str(rec["state"]) == "open" and (elbow.is_empty() or not Gap.calls(elbow))

func _rattles(rec: Dictionary, ht: float) -> void:
	var r := _rattle_of(ht)
	if r != _rattled:
		_rattled = r
		if _calls(rec):
			_say("lies" if part == "elbow" else "rattle", _at(), 1.0 + 0.08 * (r % RATTLE_TICKS.size()))

static func _rattle_of(ht: float) -> int:
	return floori(ht / RATTLE_EVERY) * RATTLE_TICKS.size() + RATTLE_TICKS.filter(func(at: float) -> bool: return at <= fposmod(ht, RATTLE_EVERY)).size()

# --- the flap ------------------------------------------------------------------------------------------------------

## How far out it hangs (degrees) so long after a ball came through: it flies up at the crack and is shut at the thump, sways
## a little, and does it again.
static func door_angle(age: float) -> float:
	if age < 0.0:
		return 0.0
	var u := fposmod(age, CLAP_EVERY)
	if u < CLAP[1]:
		return (JUMP_TO if age < CLAP_EVERY else LIFT_TO) * sin(PI * u / CLAP[1])
	return SWAY * exp(-(u - CLAP[1]) / SWAY_CALMS) * absf(sin(PI * (u - CLAP[1]) / SWAY_TIME))

## How many parts of claps there were by then.
static func _clap_of(age: float) -> int:
	return 0 if age < 0.0 else floori(age / CLAP_EVERY) * CLAP.size() + CLAP.filter(func(at: float) -> bool: return at <= fposmod(age, CLAP_EVERY)).size()

func _near_quiet(resident: Variant) -> float:
	return quiet_for(_at(), resident, LIES_QUIET_NEAR) * LIES_QUIET_DB / QUIET_DB if part == "elbow" else super(resident)

## PO2: (see HIDDEN_DB.)
func _count_quiet() -> float:
	var searched: bool = base != null and base.get("hidden") == true and base.get("searching") == true
	return super() + (HIDDEN_DB if searched else 0.0)

# --- every frame ------------------------------------------------------------------------------------------------------

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	if _pv == null:
		var on := 1.0 if lit(_at()) else 0.0
		for m in _mats:
			m.set_shader_parameter("energy", on)
	var age := ht - float(rec["since"])
	match part:
		"gap":
			_frame_gap(rec, ht, age)
		"flap":
			var swings := str(rec["state"]) == "swing"
			door.rotation.x = -deg_to_rad(door_angle(age) if swings else 0.0)
			fallen.visible = fallen.visible or swings
			if not swings or _clap_of(age) < _clapped:   # (still, or a new ball's)
				_clapped = 0
			if swings and _clap_of(age) > _clapped:
				_clapped = _clap_of(age)
				_say("crack" if _clapped % 2 == 1 else "thump", _at())
		"elbow":
			_place_elbow(rec)
			_rattles(rec, ht)
	_hush(delta)

func _frame_gap(rec: Dictionary, ht: float, age: float) -> void:
	var state := str(rec["state"])
	shell.visible = state in ["open", "run"]
	if state == "run":
		var k := _knock_of(age)
		if k > _knocked:
			_knocked = k
			var parts := _parts()
			var flap: Dictionary = parts.get("flap", {})
			# (An empty box calls nobody: then the ball is gone with the chute.)
			if not flap.is_empty() and str(parts["elbow"]["state"]) == "home":
				if _way.is_empty():
					_way = _pipes(_at(), Gap.point_of(flap, Vector3(0, 1.2, 0.3)))
				_say("knock", knock_at(_way, k), 1.0 + 0.06 * (k * 5 % 4))
	else:
		_knocked = -1
	_rattles(rec, ht)

func _place_elbow(rec: Dictionary) -> void:
	held_by = ""
	visible = str(rec["state"]) != "set"
	var turn := Basis(Vector3.UP, float(rec["yaw"]))
	var at := Vector3(float(rec["x"]), float(rec["y"]), float(rec["z"]))
	match str(rec["state"]):
		"home":
			transform = Transform3D(turn * Basis(Vector3.RIGHT, deg_to_rad(-12.0)) * Basis(Vector3.BACK, 0.5), at + turn * IN_TRAY)
		"lying":
			transform = Transform3D(Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, deg_to_rad(-90.0)), at + Vector3(0, 0.065, 0))
		"carried":
			_in_hands(rec)

## The friend who carries it ("" for none), and their figure, or null.
func _carrier(rec: Dictionary) -> String:
	var figures: Variant = base.get("figures") if base != null else null
	if figures is Dictionary:
		for id: String in figures:
			if Gap.carried_by(rec, id) and figures[id].get("view") is Node3D:
				return id
	return ""

func _friend(rec: Dictionary) -> Node3D:
	var id := _carrier(rec)
	return null if id == "" else (base.get("figures") as Dictionary)[id]["view"]

func _in_hands(rec: Dictionary) -> void:
	var me := str(base.get("me")) if base != null else ""
	if Gap.carried_by(rec, me):
		held_by = me
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		visible = cam != null
		if cam != null:
			global_transform = cam.global_transform * Transform3D((Basis(Vector3.UP, 0.45) * Basis(Vector3.RIGHT, -0.35) * Basis(Vector3.BACK, 0.4)).scaled(Vector3.ONE * HAND_SCALE), IN_HAND)
		return
	var friend := _friend(rec)
	visible = friend != null and friend.visible
	if visible:
		held_by = _carrier(rec)
		# Held up before the chest, its face to whoever they come towards.
		global_transform = friend.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, PI), HELD_OUT)

# --- the aim ----------------------------------------------------------------------------------------------------------

func press_of(rec: Dictionary, look: Dictionary) -> Array:
	var thing := -1
	if part != "flap" and not look.is_empty() and base != null:
		var parts := _parts()
		var friend: Node3D = _friend(parts["elbow"]) if not parts.is_empty() else null
		var front: Variant = (base.get("fronts") as Dictionary).get(_carrier(parts["elbow"])) if friend != null else null
		thing = Gap.aimed(parts, str(base.get("me")), look["at"], int(look["level"]), float(look["yaw"]), float(look["pitch"]), friend.global_position if friend != null else null, front)
		if thing >= 0:
			var piece := thing in [Gap.TAKE, Gap.HAND]
			var at: Vector3 = (front if front is Vector3 else friend.global_position) + Gap.HANDS if thing == Gap.HAND else Gap.aim_point(rec, thing) + Vector3(0, 0.2, 0)
			# (In a count F before a hide is the hide's, whatever lies there and whoever sits in it.)
			if piece != (part == "elbow") or base.get("counting") == true and (not piece or base.get("at_hide") == true) or walled_off(at, look["at"], aimed_at == thing):
				thing = -1
	if thing != aimed_at:
		aimed_at = thing
		_hand_on = -1.0
		(shell.material_override as ShaderMaterial).set_shader_parameter("self_light", AIMED if thing in [Gap.TAKE, Gap.FIT, Gap.HAND] else PLAIN)
	if thing == Gap.HAND and base.get("at_hide") == true and base.get("room_here") == true and base.get("counting") != true:
		base.set("tap_hides", true)
		return [HIDE_OR_HAND, thing]
	return [] if thing < 0 else [{Gap.BALL: PUSH, Gap.FIT: FIT, Gap.TAKE: TAKE, Gap.HAND: HAND}[thing], thing]

func bar_from_press() -> bool:
	return true

func press_fill_of(_rec: Dictionary, holding: bool) -> float:
	if aimed_at not in [Gap.BALL, Gap.FIT, Gap.HAND]:
		return -1.0
	if not holding:
		_hand_on = -1.0
		return 0.0
	var ht := float(base.get("ht"))
	if _hand_on < 0.0:
		_hand_on = ht
	return clampf((ht - _hand_on) / (Gap.HAND_FOR if aimed_at == Gap.HAND else host_number(Gap.S_SET, Gap.SET) if aimed_at == Gap.FIT else host_number(Gap.S_PUSH, Gap.PUSH)), 0.0, 1.0)
