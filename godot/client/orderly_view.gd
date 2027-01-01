# The Orderly on screen: the model (assets/entities/orderly.glb, from Blender) posed every frame
# exactly as the frame says to draw it: feet position, facing, clip and clip time. In the dark it is
# drawn as it is, with nothing added (net/client.gd draw_in_dark, T20a): the dark lighting hides it.
# Like src/render/entityView.ts: walking clips run on the distance walked (so a creep is a slow stride),
# the reach is stretched over the wind-up. It casts shadows and stands on the floor. Bent
# over a downed player (pose "bend") it folds down over them, arms out, its head working (_show_bend).
#
# The watched walk (two-watcher Stillness, docs/floors/traits-and-hiding.md section 1; T19a): while it needs
# two watchers and has one, set_watched gives that watcher's eye point (null otherwise), and its walk has its
# head locked on them and only its right hand on the trolley, the left hanging at its side. Only while it
# walks, and never while it is held (the frame gives no watcher then), so a held figure is drawn exactly the
# same on every frame, except the optional RB1 upper-body flinch.
class_name OrderlyView
extends Node3D

const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Move = preload("res://sim/move.gd")
const Entity = preload("res://sim/entity.gd")
const Walls = preload("res://sim/walls.gd")
const NetClient = preload("res://net/client.gd")
const OrderlyBent = preload("res://client/orderly_bent.gd")
const HeadRoom = preload("res://client/head_room.gd")
const TrolleySound = preload("res://client/trolley_sound.gd")
const TROLLEY = preload("res://assets/props/orderly_trolley.glb")
## Covers the cart's horizontal corners and a margin for the drawn wall thickness.
const TROLLEY_RADIUS := 0.48
const TROLLEY_PUSH := 0.84
const TROLLEY_PARK := 1.52
var floor_plan: Floor.FloorPlan

const WALK_RATE := 1.7          # src/render/entityView.ts
const WIND_UP_TIME := 0.6       # src/sim/entity.ts (the reach clip is drawn out over it)
const HUNT_SPEED := 3.7         # src/sim/entity.ts (stride clock)
## The bend over a downed player: seconds to fold down, and how often the head works down and up.
const BEND_IN := 0.8
const CHEW_HZ := 1.4
## OH1: his head goes down over them as it always did, to the bottom of the second time, and no nod comes after it: from
## then on what he does is client/orderly_bent.gd's.
const CHEW_UNTIL := 1.5 / CHEW_HZ
const DANCE_AFTER := BEND_IN + 0.35  # let the full bend read before starting the optional gag
const DANCE_BLEND := 0.45
## The second model (figures=new) folds its spine this much further over a downed player (measured: its head
## then comes as low over the face as today's does).
const BEND_GAIN_V2 := 1.2
const BEND_KNEE_V2 := 1.25
const ROAR_BONES := ["spine", "spine1", "spine2", "neck", "head"]
## OH1: how far each of ROAR_BONES folds forward (radians, on top of the fold) with his head down along the floor, and with
## the mask at somebody who lies right under him, or a way off.
const DOWN_FOLD: Array[float] = [0.30, -0.30, -0.30, -0.40, -0.30]
const UNDER_FOLD: Array[float] = [-0.90, -0.20, 0.30, 0.25, -1.10]
const OFF_FOLD: Array[float] = [0.35, -0.50, -0.60, -0.70, -0.60]
## And as long as they lie right under him he hangs above them, whatever he does: there is no room for his head lower down.
const OVER_FOLD: Array[float] = [-0.95, -0.15, 0.20, 0.10, -0.35]
## How near is right under him and how far a way off (m). Where his eyes are then, how far down his face looks by itself,
## and how high the eyes are that he looks into.
const UNDER_OFF := Vector2(0.62, 1.5)
const LOOK_FROM := Vector2(0.72, 0.52)
const LOOK_DOWN := Vector2(1.25, 0.62)
const LOOK_AT_Y := 0.45
## How near his own middle somebody on the floor may lie as he kneels over them, how far back he gives way for it at most, and
## how near a wall; a longer leg needs more (m).
const KNEEL_M := 0.70
const KNEEL_M_OLD := 0.80
const KNEEL_BACK := 0.9
const KNEEL_WALL := 0.4
const KNEEL_WAYS: Array[float] = [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2]
## Up to here they are within his arms' length, from the second distance on not at all (m); and where his hands are then, in
## his own space: to a side, up, ahead.
const SPARE_M := Vector2(1.25, 1.6)
const SPARED := Vector3(0.38, 0.5, -0.08)
## How far his knees go apart over them (radians).
const KNEES_OVER := 0.8
## How far neck and head go together at most to close what is left between his face and their eyes (radians).
const FACE_MAX := 1.0
## How far round to a side they begin to give less, and from where nothing (radians).
const FACE_SIDE := Vector2(0.9, 1.2)
## A back this long stretches out all the way (m), and by so much less for every metre more.
const BACK_LONG := 0.70
const BACK_CURL := 1.4
## His face hangs this far round to his left by itself, and this is the furthest it turns to a side (radians).
const LOOK_ASKEW := 0.12
const LOOK_SIDE_MAX := 1.45
## How far his back comes up as he turns his head in his lap, and his knees part as it goes down or round, so that his head has room between (radians).
const LAP_RISE := 0.35
const KNEES_APART := 0.42
## The most his back turns with the head to a side (radians).
const LOOK_BACK_TURN := 0.55
## Coming up from it, by the host's clock (s).
const BEND_EASE := 0.45
## The watched walk: how far the head may turn from the body (radians), shared neck / head; the left
## upper arm's twist (radians about its own length) that swings the bent forearm down off the trolley
## handle to hang by its hip (measured on the model: the hand drops from the handle to hip height).
const WATCH_TURN_MAX := 1.4
const WATCH_NECK_SHARE := 0.4
const WATCH_ARM_DROP := 1.15

## OWALL1: his head hangs further out in front of him than he keeps from a wall. Where there is no room for it he draws it in:
## the neck comes up, the back with it, and the face stays as it was. Only his figure: where he is and what he may do know
## nothing of it. It follows from where he stands and how he is posed, and from the last few frames while he moves. Held still
## he keeps still; who joins just then sees him as he would stand there, which can be a little further out or in.
## The middle of the head in the head bone's own axes, for either figure (m).
const HEAD_MID := Vector3(-0.02, 0.205, 0.0)
const HEAD_MID_OLD := Vector3(0.0, 0.155, 0.046)
## From the middle of a wall to the middle of his head: the head, half a wall and a little air (m). Coming nearer than the
## second he begins to draw it in, and has done so at the first.
const HEAD_ROOM := 0.29
const DRAWS_IN := Vector2(0.24, 0.60)
## No wall further off than this matters to his head, however far he throws it out (m).
const HEAD_FAR := 1.7
const DRAW_BONES: Array[String] = ["spine", "spine1", "spine2", "neck", "head", "upperarm.L"]
const DRAW_SHARE: Array[float] = [0.20, 0.18, 0.18, 0.44]
## The most all of it turns together (radians).
const DRAW_MAX := 1.8
## How much further to its side his head goes for being drawn in.
const DRAW_SIDE := 0.8
## Under a lintel his knees give by so much for each metre the middle of his head came up past this height (radians, m).
const DRAW_KNEES := 1.0
const UNDER_LINTEL := 1.78
## Round the end of a wall at a run there would be no more than three frames for it: while he goes, strains or throws himself
## he turns in and out no faster than the first (radians a second), and begins for where he will be after the second (s).
## Stopped by a look he stays as he is then: nothing of it is left to creep or to jump.
const DRAW_PACE := 12.0
const DRAW_AHEAD := 0.25

## OWALL2: from walking to ducking and back he goes over on his way to the door, within so many metres of where the rules have
## him duck (sim/entity.gd near_door): now the one, now the other, by his stride. It follows from where he is: held on the way
## he stays half ducked. Where he is headed through the door he begins so much sooner than where he only goes past it.
const DUCKS_IN := Vector2(0.25, 0.40)
const DUCKS_SOONER := 0.5
## And no faster than this (the whole way, so many times a second).
const DUCKS_PACE := 12.0
const DUCKS_ALONG := Walls.DOOR_WIDTH / 2.0 + Entity.ORDERLY_RADIUS
## And from standing to walking and back in so many seconds.
const STANDS_IN := Vector2(0.16, 0.32)
## From the wrist to the ends of his claws, and from the middle of a wall to the middle of them (m).
const HAND_LONG := 0.52
const HAND_ROOM := 0.15
## He gives way from so far off (m), and no faster than this (radians a second).
const HAND_SOFT := 0.25
const HAND_PACE := 14.0
## Where the arm that hangs has no room before him it folds: the forearm goes up as far as the first, the hand hangs from it as
## far as the second (radians from level).
const ARM_FOLDS := Vector2(1.48, -1.40)

var model: Node3D
var ap: AnimationPlayer
var skel: Skeleton3D = null
## How far into the bend it is drawn now (0..1; tests).
var bend := 0.0
var bellydance_on_catch: bool = false
var _bent := false
var _dancing := false
var clips := []
var drawn := {}
## The one watcher's eye point it walks at (world [x, y, z] or Vector3), or null.
var watched_at: Variant = null
var _stride := 0.0
var _last := Vector3.INF
var _skel: Skeleton3D = null
var _twist := {}  # bone index -> [the rotation set, the change made]
var _strain := 0.0
var _shove := 0.0
var _strained := 0.0  # how far he had braced when the push began (0: it came out of nothing)
var _push := Vector2(1.0, 0.5)
var _stumble_rest: Array[Transform3D] = []
## This frame he is drawn straining, and which way and how far (-1 to 1, the host's: the same on every screen).
var straining := false
var _pull := 1.0
## The host's time this frame draws (seconds; below 0: not told, nothing then runs by the clock).
var _at := -1.0
## The bones as last drawn in a brace or a push, and from when on they ease into the ordinary pose.
var _eased: Array[Transform3D] = []
var _ease_from := -1.0
var _eased_at := Vector3.ZERO
var _knelt := Vector3.ZERO
var _knelt_for := Vector2.INF
var _knelt_at := Vector2.INF
const EASE := 0.3
## The longest back, spine to head at rest, that takes the whole angles of a brace and a push. A longer one throws the head
## farther with the same angle, so it bows by less (_short).
const WHOLE_BACK := 0.7
var _short := 1.0
## What he does over somebody he caught, and whether what he eases out of is that bend, and where he stood in it.
var bent_over := OrderlyBent.new()
## How far his head is drawn in now (m; tests), and the walls about him. What it turns the clip sets anew each time.
var drawn_in := 0.0
var _head_room := HeadRoom.new()
var _near_wall := INF
## What he had turned for it last, towards where (radians, in his own axes), and when.
var _turned_in := Vector2.ZERO
var _turned_at := -1.0
## Where he was then, x, yaw and z, and whether he strained or threw himself.
var _turned_by := Vector3.ZERO
var _strove := false
var _held := false
## How long since he was drawn last, for what may not jump (s): 0 while he is held still, below it all is as it belongs at once.
var _lag := -1.0
## How far he is over into ducking and into standing (0 to 1), and when he was last drawn doing any of it.
var ducks := 0.0
var stands := 0.0
var _stands_at := -1.0
var _stood := Vector3.INF
var _thrown := false
var _idle_at := 0.0
## How far he is into ducking by the nearest door, and -1 where there is none near.
var _by_door := -1.0
## How far the left arm is folded (NAN), and how each hand is turned at the wrist (null: it was not that way last time).
var _arm_in := NAN
var _hand_in := {".L": null, ".R": null}
var _host: NetClient = null
var _up_from := Vector3.INF
var trolley: Node3D
var _squeak_wheel: Node3D
var _grip_left: Node3D
var _grip_right: Node3D
var _trolley_solids: Move.Solids

## Today's model and the second one, made from the Meshy figure (assets_src/blender/orderly/build_orderly_v2.py):
## the same bone names, skirt bones, clip names and clip lengths, the same height and feet. The second is drawn
## unless the game was started with `figures=old` (client/figures.gd), or its file is missing.
const MODEL := "res://assets/entities/orderly.glb"
const MODEL_V2 := "res://assets/entities/orderly_v2.glb"
## Tests: "new" or "old" overrides the shared choice (Figures); "" follows it.
static var figures_override := ""
## This view draws the second model.
var figure_v2 := false
## WEAR5: how far gone it looks now (set_wear).
var wear := 0

## Whether this run draws the new resident figures (client/figures.gd).
static func new_figures() -> bool:
	if figures_override != "":
		return figures_override == "new"
	return Figures.use_new()

func _ready() -> void:
	figure_v2 = new_figures() and ResourceLoader.exists(MODEL_V2)
	var ps: PackedScene = load(MODEL_V2 if figure_v2 else MODEL)
	model = ps.instantiate()
	add_child(model)
	ap = model.find_child("AnimationPlayer", true, false)
	if ap:
		clips = Array(ap.get_animation_list())
		for n: String in clips:
			# Import quirk: every clip comes in non-looping.
			if n not in ["reach", "mixamo_reach", "mixamo_roar", "bellydance"]:
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		skel = sks[0] as Skeleton3D
		_short = minf(1.0, WHOLE_BACK / skel.get_bone_global_rest(skel.find_bone("spine")).origin.distance_to(skel.get_bone_global_rest(skel.find_bone("head")).origin))
	_skel = sks[0] if not sks.is_empty() else null
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	trolley = TROLLEY.instantiate()
	trolley.name = "Trolley"
	add_child(trolley)
	_squeak_wheel = trolley.find_child("SqueakWheel", true, false)
	_grip_left = trolley.find_child("GripLeft", true, false)
	_grip_right = trolley.find_child("GripRight", true, false)
	visible = false

func reset() -> void:
	_restore_stumble()
	_eased.clear()
	_ease_from = -1.0
	_up_from = Vector3.INF
	bent_over.since = -INF
	straining = false
	_strain = 0.0
	_shove = 0.0
	_strained = 0.0
	_clear_bend()
	_twist.clear()
	_stride = 0.0
	_last = Vector3.INF
	drawn = {}
	watched_at = null
	_turned_at = -1.0
	_stands_at = -1.0
	_arm_in = NAN
	_hand_in = {".L": null, ".R": null}
	visible = false

func set_floor(plan: Floor.FloorPlan, pieces: Array[Furniture.Piece]) -> void:
	floor_plan = plan
	_trolley_solids = Furniture.solids_from(plan, pieces) if plan != null else null
	set_wear(ResidentWear.enter(plan))
	if plan != null:
		wheels.reset(plan.seed, plan.depth, 1)

## WEAR5: how far gone it looks (client/resident_wear.gd: 0 as it always was, 1, 2), by the floor's depth alone.
func set_wear(step: int) -> void:
	if step == wear or skel == null or not figure_v2:
		return
	var body := model.find_child("Orderly", true, false) as MeshInstance3D
	if body == null or not ResidentWear.has("orderly"):
		return
	wear = step
	var parts := ResidentWear.hang("orderly", skel, body, step)
	if parts == null:
		body.set_surface_override_material(0, null)
	else:
		var base := body.mesh.surface_get_material(0)
		body.set_surface_override_material(0, ResidentWear.cut_material(base, ResidentWear.body_texture("orderly", step)))
		parts.set_surface_override_material(0, ResidentWear.cut_material(base, load(ResidentWear.paint_path("orderly")) as Texture2D))
	if second_look:
		_tint_second()

## The watched walk: the one watcher's eye point ([x, y, z]), or null for none. Call before show_pose.
func set_watched(at: Variant) -> void:
	if at is Array and (at as Array).size() == 3:
		watched_at = Vector3(float(at[0]), float(at[1]), float(at[2]))
	elif at is Vector3:
		watched_at = at
	else:
		watched_at = null

## RB1: while a held hunt strains against the watchers, pose the upper body from the
## host's shared strain envelope. The feet, root and trolley follow their ordinary pose.
## `pull` and `at`: the host's too (Struggle.pull, and the time of the world that is drawn).
func set_held_hunt_strain(strain: float, held: bool, frozen: bool, mode: String, pull := 1.0, at := -1.0) -> void:
	_strain = clampf(strain, 0.0, 1.0) if held and frozen and mode == "hunting" else 0.0
	if pull != 0.0:
		_pull = clampf(pull, -1.0, 1.0)
	_held = held
	_at = at

## OH1: the client whose snapshots say whom he caught and where they lie, and which row of them is his.
func set_host(client: NetClient, row := "orderly") -> void:
	_host = client
	bent_over.row = row

## Progress through the host's push, sent independently for each Orderly, and what that push is: [metres, seconds].
func set_shove(progress: float, mode: String, push := Vector2(1.0, 0.5)) -> void:
	_shove = clampf(progress, 0.0, 1.0) if mode == "hunting" else 0.0
	_push = push

func _restore_stumble() -> void:
	for i in _stumble_rest.size():
		skel.set_bone_pose(i, _stumble_rest[i])
	_stumble_rest.clear()
	drawn_in = 0.0

## A short lurch with a leading brace and a trailing catch-up step. As its root moves forward,
## a planted foot moves backwards relative to the body, keeping it near the same floor mark.
## The foot targets are solved through the normal bone lengths, with no extra root movement.
func _stumble(clearance: float) -> void:
	if _shove <= 0.0 or _shove >= 1.0 or skel == null:
		return
	for i in skel.get_bone_count():
		_stumble_rest.append(skel.get_bone_pose(i))
	var targets: Array[Transform3D] = []
	for side: String in [".R", ".L"]:
		targets.append(skel.get_bone_global_pose(skel.find_bone("foot" + side)))
	# How hard he throws himself follows from how far and how fast he really goes; a twitch is quick to come, slow to go.
	var metres := _push.x
	var fast := metres / maxf(_push.y, 0.05)
	var hard := clampf(0.35 + 0.35 * metres + 0.15 * fast, 0.35, 1.35) if metres > 0.0 else clampf(0.6 / maxf(_push.y, 0.05), 0.6, 1.4)
	var lean := sin(PI * (_shove if metres > 0.0 else pow(_shove, 0.6))) * hard
	var hips := skel.find_bone("hips")
	skel.set_bone_pose_position(hips, skel.get_bone_pose_position(hips) - Vector3.UP * (0.12 * lean * (1.0 if metres > 0.0 else 0.3)))
	_rotate_bone("spine", Vector3.RIGHT, 0.27 * lean * (1.0 - 0.5 * clearance) * _short)
	_rotate_bone("spine2", Vector3.RIGHT, 0.13 * lean * (1.0 - 0.5 * clearance) * _short)
	# What he strained in the last moment before it goes over into the lurch instead of springing back.
	_haul(_strained * (1.0 - smoothstep(0.0, 0.5, _shove)), clearance)
	if metres <= 0.0:
		# One shoulder goes first, this way or that.
		_rotate_bone("spine2", Vector3.UP, 0.3 * lean * (1.0 if int(_push.y * 1000.0) % 2 == 0 else -1.0))
	for i in 2:
		_brace_foot(".R" if i == 0 else ".L", _footfall(i, targets[i], metres))

## Where a foot stands in the push, seen from the body: two steps carry him up to a metre, one more for each half metre
## beyond. A foot on the floor stays where it is in the room while the body goes on over it; a twitch lifts none.
func _footfall(foot: int, from: Transform3D, metres: float) -> Transform3D:
	var at := from
	var steps := maxi(2, ceili(metres / 0.5 - 0.001)) if metres > 0.0 else 0
	var stands := 0.0
	var lift := 0.0
	for k in steps:
		if k % 2 != foot:
			continue
		var begins := float(k) / steps if steps > 2 else 0.42 * k
		var ends := float(k + 1) / steps if steps > 2 else (0.42 if k == 0 else 1.0)
		var lands := minf(1.0, float(k + 1) / (steps - 1))
		var w := clampf((_shove - begins) / (ends - begins), 0.0, 1.0)
		stands = lerpf(stands, lands, smoothstep(0.0, 1.0, w))
		lift += sin(PI * w) * 0.17 * clampf(metres / 0.6, 0.35, 1.0)
	at.origin.z += metres * (stands - smoothstep(0.0, 1.0, _shove))
	at.origin.y += lift
	return at

func _brace_foot(side: String, target: Transform3D) -> void:
	var hip := skel.get_bone_global_pose(skel.find_bone("thigh" + side)).origin
	var knee := skel.get_bone_global_pose(skel.find_bone("shin" + side)).origin
	var foot_index := skel.find_bone("foot" + side)
	var ankle := skel.get_bone_global_pose(foot_index).origin
	var wish := target.origin - hip
	var axis := wish.normalized()
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(ankle)
	var reach := clampf(wish.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var pole := Vector3.FORWARD.slide(axis).normalized()
	# The model faces +Z, so the knees flex forwards from the hips.
	var desired_knee := axis * along - pole * sqrt(maxf(0.0, upper * upper - along * along))
	_aim_limb("thigh" + side, "shin" + side, desired_knee, 1.0)
	knee = skel.get_bone_global_pose(skel.find_bone("shin" + side)).origin
	_aim_limb("shin" + side, "foot" + side, hip + axis * reach - knee, 1.0)
	var posed := skel.get_bone_global_pose(foot_index)
	posed.basis = target.basis
	skel.set_bone_global_pose(foot_index, posed)

func _flinch(clearance: float) -> void:
	if _strain <= 0.0 or skel == null:
		return
	for i in skel.get_bone_count():
		_stumble_rest.append(skel.get_bone_pose(i))
	straining = true
	_haul(_strain, clearance)

## He strains against what holds him, `w` of it: the back heaves over to one side and forward, the shoulders come up round the
## neck, one before the other, the head is wrung down past the shoulder in front, and it all shudders. Nothing below the hips moves.
func _haul(w: float, clearance: float) -> void:
	if w <= 0.0:
		return
	var way := signf(_pull)
	var far := w * absf(_pull) * (1.0 - 0.35 * clearance)
	if _at >= 0.0:
		# By the host's clock, not by frames: every screen draws the same shudder.
		far *= 1.0 + 0.07 * sin(_at * 5.3) + 0.045 * sin(_at * 23.0) + 0.03 * sin(_at * 37.0 + 1.0)
	var bow := far * pow(_short, 1.5)
	_rotate_bone("spine", Vector3.BACK, -0.22 * way * far)
	_rotate_bone("spine", Vector3.RIGHT, 0.32 * bow)
	_rotate_bone("spine1", Vector3.BACK, -0.22 * way * far)
	_rotate_bone("spine2", Vector3.RIGHT, 0.06 * bow)
	_rotate_bone("spine2", Vector3.UP, 0.14 * way * far)
	_rotate_bone("clavicle.L", Vector3.BACK, (0.70 * _short + 0.30 * way) * far)
	_rotate_bone("clavicle.R", Vector3.BACK, -(0.70 * _short - 0.30 * way) * far)
	_rotate_bone("neck", Vector3.RIGHT, 0.05 * far)
	_rotate_bone("head", Vector3.BACK, -0.45 * way * far)
	_rotate_bone("head", Vector3.RIGHT, 0.28 * far)

## Whatever ends a brace or a push before its time, he does not snap back: he eases, by the host's clock.
func _ease_out(anim: String) -> void:
	var bent := anim == "bend" and _bent and not _dancing
	if skel == null or not (bent or anim in ["idle", "walk", "duck"]) or _at < 0.0 or (_up_from != Vector3.INF and not bent and _up_from.distance_to(position) > 1.0):
		_eased.clear()
		_ease_from = -1.0
		_up_from = Vector3.INF
		return
	if bent or _strain > 0.0 or _shove > 0.0:
		_up_from = position if bent else Vector3.INF
		_eased_at = model.position
		_eased.clear()
		_ease_from = -1.0
		for i in skel.get_bone_count():
			_eased.append(skel.get_bone_pose(i))
		return
	if _eased.is_empty():
		return
	if _ease_from < 0.0:
		_ease_from = _at
	var done := (_at - _ease_from) / (BEND_EASE if _up_from != Vector3.INF else EASE)
	if done >= 1.0 or done < 0.0:
		_eased.clear()
		_ease_from = -1.0
		_up_from = Vector3.INF
		return
	for i in _eased.size():
		_stumble_rest.append(skel.get_bone_pose(i))
	if _up_from != Vector3.INF:
		model.position = _eased_at.lerp(model.position, smoothstep(0.0, 1.0, done))
	for i in _eased.size():
		skel.set_bone_pose(i, _eased[i].interpolate_with(skel.get_bone_pose(i), smoothstep(0.0, 1.0, done)))

## Optional catch_active distinguishes an active catch from a held bend after release.
func show_pose(pose: Variant, show: bool) -> void:
	if _shove <= 0.0:
		_strained = _strain
	_restore_stumble()
	straining = false
	_show_pose(pose, show)
	if pose != null and show:
		_ease_out(str(pose.anim))
	else:
		_eased.clear()
		_up_from = Vector3.INF
	_pin_lengths()

## Below the hips a bone only turns: its offset from its parent and its scale are the model's own. Hand
## aiming writes global poses through the scaled Mixamo parents, and while the figure stood still the same
## frame was posed again and again, so the error compounded and the arm and fingers grew as you watched
## (the owner's playtest, 19 Nov). The hips keep their pose: the clips move them and the feet are planted on them.
func _pin_lengths() -> void:
	if skel == null:
		return
	for i in skel.get_bone_count():
		if skel.get_bone_parent(i) < 0 or skel.get_bone_name(i) == "hips":
			continue
		var rest := skel.get_bone_rest(i)
		skel.set_bone_pose_position(i, rest.origin)
		skel.set_bone_pose_scale(i, rest.basis.get_scale())

func _show_pose(pose: Variant, show: bool) -> void:
	if pose == null:
		_clear_bend()
		visible = false
		return
	var p := Vector3(float(pose.x), float(pose.y), float(pose.z))
	if _last != Vector3.INF:
		var d := Vector2(p.x - _last.x, p.z - _last.z).length()
		if d < 1.0 and _shove <= 0.0: # RB1: a push is no walk, his steps in it are _stumble's
			_stride += d / HUNT_SPEED
	_last = p
	position = p
	rotation = Vector3(0, float(pose.yaw) + PI, 0)
	var level := int(pose.get("level", 0))
	var anim: String = pose.anim
	var t := float(pose.animTime)
	_place_trolley(p, level, anim, t)
	visible = show
	if not show:
		return
	drawn = pose
	model.position = Vector3.ZERO
	var clearance := _wall_pose(p, level)
	if anim == "walk" or anim == "duck":
		t = _stride
	if not ap:
		return
	if anim == "bend":
		var catch_active := bool(pose.get("catch_active", false))
		_show_bend(t, catch_active, level)
		# Keep the reaching elbows clear until the fold brings them in beside the victim.
		_tuck_arms(clearance.y * (1.0 - smoothstep(BEND_IN * 0.6, BEND_IN, t)))
		if catch_active and bellydance_on_catch and t > DANCE_AFTER and ap.has_animation("bellydance"):
			_show_dance(t - DANCE_AFTER)
		return
	_clear_bend()
	var clip := _clip_for(anim if ap.has_animation(anim) else "idle")
	if not ap.has_animation(clip):
		return
	if anim in ["idle", "walk", "duck"]:
		_go_over(anim, t)
	else:
		stands = 1.0
		_stands_at = -1.0
		var dur := ap.get_animation(clip).length
		_seek(clip, clampf(t / WIND_UP_TIME, 0.0, 1.0) * dur if anim == "reach" else (fmod(t, dur) if dur > 0.0 else t))
	_watched_walk(1.0 - stands)
	if clearance.x > 0.0:
		_fold_knees(0.87 * clearance.x)
	_tuck_arms(clearance.y)
	if anim in ["idle", "walk", "duck"] and skel != null:
		if not bool(pose.get("catch_active", false)):
			if _shove > 0.0:
				_stumble(clearance.y)
			else:
				_flinch(clearance.y)
		_draw_in(level, 1.0, clearance.x)
		var elbow := Vector3(0, -1, -0.55)
		_aim_hand(".R", skel.to_local(_grip_right.global_position), elbow, 1.0)
		_spare_claws(level, ".R")
		# The arm that hung comes up and takes hold too while he strains.
		var grips := 1.0 if watched_at == null else maxf(stands, smoothstep(0.0, 1.0, _hold()))
		_fold_arm(level, grips < 1.0)
		if grips > 0.0:
			_aim_hand(".L", skel.to_local(_grip_left.global_position), elbow, grips)
			_spare_claws(level, ".L")
		else:
			_hand_in[".L"] = null
		for side: String in [".L", ".R"]:
			_close_fingers(side, 0.6 * _hold())
	elif anim == "reach":
		# The bend over whoever he catches begins where the reach ends, and has its own way with walls.
		_draw_in(level, 1.0 - smoothstep(0.5 * WIND_UP_TIME, WIND_UP_TIME, t), clearance.x)

## OWALL2: walking, ducking and standing, each as far as it is in him now. A change of clip is no change of him in one frame.
func _go_over(anim: String, t: float) -> void:
	var since := _at - _stands_at if _at >= 0.0 and _stands_at >= 0.0 else -1.0
	# Whom a look holds keeps to how he was when it fell on him, also where he strains and throws himself from there.
	_thrown = _held and (_thrown or _strain > 0.0 or _shove > 0.0)
	var down := _by_door if _by_door >= 0.0 else float(anim == "duck")
	if since < 0.0:
		# Nothing is known of how he came here: as the rules say, where his place does not go with it.
		ducks = float(anim == "duck") if down >= 1.0 or down <= 0.0 else down
	elif _held and (_thrown or _stood.is_equal_approx(position)):
		pass
	elif since >= 0.25:
		ducks = down
	else:
		ducks = move_toward(ducks, down, DUCKS_PACE * since)
	_stood = position
	var wants := float(anim == "idle")
	if since < 0.0 or (since >= 0.25 and not _held):
		stands = wants
	elif not _held:
		stands = move_toward(stands, wants, since / lerpf(STANDS_IN.x, STANDS_IN.y, 0.5 + 0.5 * sin(_stride * 7.0)))
	_stands_at = _at
	if anim == "idle":
		_idle_at = t
	var whole := 0.0
	var was: Array[Quaternion] = []
	var hips := skel.find_bone("hips") if skel != null else -1
	var hung := Vector3.ZERO
	for part: Array in [["walk", _stride * WALK_RATE, (1.0 - stands) * (1.0 - ducks)], ["duck", _stride, (1.0 - stands) * ducks], ["idle", _idle_at, stands]]:
		var much: float = part[2]
		if much < 0.001:
			continue
		if whole > 0.0:
			was.clear()
			for i in skel.get_bone_count():
				was.append(skel.get_bone_pose_rotation(i))
			hung = skel.get_bone_pose_position(hips)
		var clip := _clip_for(part[0] if ap.has_animation(part[0]) else "idle")
		var dur := ap.get_animation(clip).length
		_seek(clip, fmod(part[1], dur) if dur > 0.0 else 0.0)
		if whole > 0.0:
			much /= whole + much
			for i in was.size():
				skel.set_bone_pose_rotation(i, was[i].slerp(skel.get_bone_pose_rotation(i), much))
			skel.set_bone_pose_position(hips, hung.lerp(skel.get_bone_pose_position(hips), much))
		whole += part[2]

## How much room there is from `from` the way `flat` goes, both in the skeleton's own axes (m).
func _room_ahead(level: int, from: Vector3, flat: Vector2) -> float:
	var to_world := skel.global_transform
	var at := to_world * from
	var way := to_world.basis * Vector3(flat.x, 0.0, flat.y)
	return _head_room.ahead(floor_plan, level, Vector2(position.x, position.z), Vector2(at.x, at.z), Vector2(way.x, way.z).normalized(), HAND_ROOM)

## A hand on the trolley keeps its hold, and turns up or down at the wrist where its claws would be in a wall.
func _spare_claws(level: int, side: String) -> void:
	if floor_plan == null or _near_wall > HEAD_FAR:
		_hand_in[side] = null
		return
	var hand := skel.get_bone_global_pose(skel.find_bone("hand" + side))
	var claws := hand.basis.y.normalized() * HAND_LONG
	var flat := Vector2(claws.x, claws.z)
	var far := flat.length()
	var turn := 0.0
	if far > 0.05:
		var room := _room_ahead(level, hand.origin, flat / far)
		var up := atan2(claws.y, far)
		turn = (acos(clampf(room / HAND_LONG, 0.0, 1.0)) * (1.0 if up >= 0.0 else -1.0) - up) * (1.0 - smoothstep(far, far + HAND_SOFT, room))
	var to := Quaternion(Vector3(-claws.z, 0.0, claws.x).normalized(), turn) if absf(turn) > 0.001 else Quaternion.IDENTITY
	if _lag >= 0.0 and _hand_in[side] != null:
		var was: Quaternion = _hand_in[side]
		var off := was.angle_to(to)
		if off > HAND_PACE * _lag:
			to = was.slerp(to, HAND_PACE * _lag / off)
	_hand_in[side] = to
	if to.get_angle() > 0.001:
		_rotate_bone("hand" + side, to.get_axis().normalized(), to.get_angle())

## The arm that hangs before him folds where there is no room for it.
func _fold_arm(level: int, free: bool) -> void:
	if not free or floor_plan == null or _near_wall > HEAD_FAR:
		_arm_in = NAN
		return
	var elbow := skel.get_bone_global_pose(skel.find_bone("forearm.L")).origin
	var hand := skel.get_bone_global_pose(skel.find_bone("hand.L"))
	var fore := hand.origin - elbow
	var claws := hand.basis.y.normalized() * HAND_LONG
	var flat := Vector2(fore.x + claws.x, fore.z + claws.z)
	var far := flat.length()
	var folds := 0.0
	if far > 0.05:
		flat /= far
		var long := fore.length()
		var up := Vector2(asin(clampf(fore.y / long, -1.0, 1.0)), asin(clampf(claws.y / HAND_LONG, -1.0, 1.0)))
		var room := _room_ahead(level, elbow, flat)
		if room < far + HAND_SOFT:
			# As little as it takes.
			var last := far
			for step in range(1, 9):
				var w := step / 8.0
				var now := long * cos(lerpf(up.x, ARM_FOLDS.x, w)) + HAND_LONG * cos(lerpf(up.y, ARM_FOLDS.y, w))
				folds = w
				if now <= room:
					folds = w - 0.125 * clampf((room - now) / maxf(last - now, 0.001), 0.0, 1.0)
					break
				last = now
			folds *= 1.0 - smoothstep(far, far + HAND_SOFT, room)
	if _lag >= 0.0 and not is_nan(_arm_in):
		folds = move_toward(_arm_in, folds, HAND_PACE / (ARM_FOLDS.x - ARM_FOLDS.y) * _lag)
	_arm_in = folds
	if folds < 0.001:
		return
	var axis := Vector3(-flat.y, 0.0, flat.x)
	var lift := (ARM_FOLDS.x - asin(clampf(fore.normalized().y, -1.0, 1.0))) * folds
	var droop := (ARM_FOLDS.y - asin(clampf(claws.y / HAND_LONG, -1.0, 1.0))) * folds
	_rotate_bone("forearm.L", axis, lift)
	_rotate_bone("hand.L", axis, droop - lift)

## Draws his head in, `weight` of it, as far as the walls about him ask for. `lintel`: how much of him is at a doorway.
func _draw_in(level: int, weight: float, lintel: float) -> void:
	_lag = -1.0
	if floor_plan == null or skel == null or _near_wall > HEAD_FAR or weight <= 0.0:
		_turned_at = -1.0
		return
	var to_world := skel.global_transform
	var poses: Array[Transform3D] = []
	for bone in DRAW_BONES:
		poses.append(skel.get_bone_global_pose(skel.find_bone(bone)))
	var middle: Vector3 = poses[4].origin + poses[4].basis.orthonormalized() * (HEAD_MID if figure_v2 else HEAD_MID_OLD)
	var out := Vector2(middle.x, middle.z)
	var far := out.length()
	if far < 0.05:
		return
	var at := to_world.origin
	var head := to_world * middle
	var on := Vector2(at.x, at.z)
	var there := Vector2(head.x, head.z)
	# Since he was drawn last: how long, and how far he has gone. Held, neither straining nor throwing himself, he is still.
	var since := _at - _turned_at if _at >= 0.0 and _turned_at >= 0.0 else -1.0
	var gone := Vector2(position.x - _turned_by.x, position.z - _turned_by.z)
	var round_by := wrapf(rotation.y - _turned_by.y, -PI, PI)
	var strives := _strain > 0.0 or _shove > 0.0
	var still := _held and not strives and gone.length() < 0.001 and absf(round_by) < 0.001
	# However long this player's picture hung: whoever is held stays as he is.
	var goes_on := since >= 0.0 and (since < 0.25 or still)
	_lag = (0.0 if still else since) if goes_on else -1.0
	out = _in_by(out, _head_room.between(floor_plan, level, on, there))
	if goes_on and since > 0.0 and not still and not strives:
		# On his way: for where he will be in a moment too, whichever asks for more.
		var ahead := gone.limit_length(8.0 * since) * (DRAW_AHEAD / since)
		var turned := clampf(round_by / since, -6.0, 6.0) * DRAW_AHEAD
		var then := _in_by(Vector2(middle.x, middle.z), _head_room.between(floor_plan, level, on + ahead, on + ahead + (there - on).rotated(-turned), on))
		if then.length_squared() > out.length_squared():
			out = then
	out *= weight
	var wanted := out.length()
	# What he turns for that, and towards where: each part reaches out so far (x) and up (y) in the upright plane of it.
	var turn := Vector2.ZERO
	if wanted >= 0.001:
		out /= wanted
		var parts: Array[Vector2] = []
		for j in 4:
			var part := poses[j + 1].origin - poses[j].origin
			parts.append(Vector2(part.x * out.x + part.z * out.y, part.y))
		var so_far := 0.0
		for _step in 4:
			var comes := 0.0
			var more := 0.0
			var turned := 0.0
			for j in 4:
				turned += DRAW_SHARE[j]
				var c := cos(so_far * turned)
				var s := sin(so_far * turned)
				comes += parts[j].x * (1.0 - c) + parts[j].y * s
				more += turned * (parts[j].x * s + parts[j].y * c)
			so_far = clampf(so_far + (wanted - comes) / maxf(more, 0.15), 0.0, DRAW_MAX)
		turn = out * so_far
	# What comes after a strain or a throw is eased out of that whole pose (_ease_out), so it begins as it should be.
	if goes_on and (strives or not _strove):
		turn = _turned_in if still else _turned_in.move_toward(turn, DRAW_PACE * since)
	_strove = strives
	_turned_by = Vector3(position.x, rotation.y, position.z)
	_turned_in = turn
	_turned_at = _at
	var angle := turn.length()
	if angle < 0.001:
		return
	out = turn / angle
	var axis := Vector3(-out.y, 0.0, out.x)
	var above := skel.get_bone_global_pose(skel.get_bone_parent(skel.find_bone(DRAW_BONES[0]))).basis.get_rotation_quaternion()
	var arm := skel.find_bone(DRAW_BONES[5])
	var shoulder := skel.get_bone_global_pose(skel.get_bone_parent(arm)).basis.get_rotation_quaternion()
	var rises := 0.0
	var turns := 0.0
	for j in 5:
		var i := skel.find_bone(DRAW_BONES[j])
		var was := skel.get_bone_pose_rotation(i)
		# The head turns back by all the others did: his face keeps to whom it was at.
		skel.set_bone_pose_rotation(i, Quaternion(above.inverse() * axis, angle * (DRAW_SHARE[j] if j < 4 else -1.0)) * was)
		above = poses[j].basis.get_rotation_quaternion()
		if j < 4:
			var part := poses[j + 1].origin - poses[j].origin
			turns += angle * DRAW_SHARE[j]
			rises += (part.x * out.x + part.z * out.y) * sin(turns) - part.y * (1.0 - cos(turns))
			drawn_in += (part.x * out.x + part.z * out.y) * (1.0 - cos(turns)) + part.y * sin(turns)
	drawn_in = maxf(0.001, drawn_in)
	# An arm that hangs goes on hanging: it does not swing out because his back comes up.
	var hung := skel.get_bone_pose_rotation(arm)
	skel.set_bone_pose_rotation(arm, Quaternion(shoulder.inverse() * axis, angle * (DRAW_SHARE[3] - 1.0)) * hung)
	if lintel > 0.0:
		# Who ducks already has the room, and knees that are bent double go no further.
		rises = minf(rises, middle.y + rises - UNDER_LINTEL)
		if rises > 0.0:
			_fold_knees(rises * DRAW_KNEES * lintel)

## By how much his head (`out`: where it is over him, m) has to come in for that `room` (HeadRoom.between), and towards where.
func _in_by(out: Vector2, room: Vector2) -> Vector2:
	# All the way in, his head is as near above him as he himself is clear of every wall: to that side where it is, and a
	# little more so, for a brace shows by the side it goes to.
	var far := out.length()
	var near := minf(far, maxf(0.0, room.x - HEAD_ROOM))
	var side := atan2(out.x, out.y)
	side = clampf(side * (1.0 + DRAW_SIDE * smoothstep(0.0, 0.15, far - near)), minf(side, -1.3), maxf(side, 1.3))
	return (out - Vector2(sin(side), cos(side)) * near) * (1.0 - smoothstep(DRAWS_IN.x, DRAWS_IN.y, room.y))

## How much of the brace is in him now, the part that goes over into a push too.
func _hold() -> float:
	if _shove > 0.0:
		return _strained * (1.0 - smoothstep(0.0, 0.5, _shove))
	return _strain

## The fingers of one hand close. They are one bone in one skeleton; in another each has its own.
func _close_fingers(side: String, angle: float) -> void:
	if angle <= 0.0:
		return
	for bone: String in ["fingers", "index1", "middle1", "ring1"]:
		if skel.find_bone(bone + side) >= 0:
			_rotate_bone(bone + side, Vector3.RIGHT, angle)

## The cart is cosmetic. Fit it through the same walls without changing the
## resident's authoritative position, radius, sight or catch. On release it
## rolls clear ahead of the reach and stays parked through the bend.
func _place_trolley(at: Vector3, level: int, anim: String, time: float) -> void:
	var release := 1.0 if anim == "bend" else (smoothstep(0.0, WIND_UP_TIME, time) if anim == "reach" else 0.0)
	if _up_from != Vector3.INF and anim != "bend" and _up_from.distance_to(at) <= 1.0:
		# It comes back to his hands as he comes up to it.
		release = maxf(release, 1.0 - (smoothstep(0.0, BEND_EASE, _at - _ease_from) if _ease_from >= 0.0 else 0.0))
	var offset := transform.basis.z * lerpf(TROLLEY_PUSH, TROLLEY_PARK, release)
	if floor_plan == null:
		trolley.position = Vector3(0, 0, offset.length())
	else:
		var from := Move.Body.make(at.x, at.z, level, at.y)
		var cart := Move.move_with_collision(floor_plan, from, offset.x, offset.z, TROLLEY_RADIUS, _trolley_solids)
		trolley.global_position = Vector3(cart.x, cart.y, cart.z)

## RB1: how loud the instruments jump on the trolley in a push (dB). On film from 4 m a rattle 11 dB lower was lost in the hum
## of the corridor.
static func push_db(push: Vector2) -> float:
	return clampf(-3.0 + 3.0 * push.x / maxf(push.y, 0.05), -3.0, 8.0)

## Even while the pose is outside the player's view, audio follows its wheel.
func trolley_squeak_at() -> Vector3:
	return _squeak_wheel.global_position

## The x component folds the knees beneath a lintel. The y component brings
## the elbows inside the jamb or wall. Only the child mesh shifts; the host
## position, sight checks and navigation root keep their original coordinates.
func _wall_pose(p: Vector3, level: int) -> Vector2:
	var near_door := 0.0
	var near_wall := 0.0
	var opening := 0.0
	_by_door = -1.0
	if floor_plan != null:
		var soon := lerpf(DUCKS_IN.x, DUCKS_IN.y, 0.5 + 0.5 * sin(_stride * 5.0))
		var wall_distance := Move.wall_clearance(floor_plan, level, p.x, p.z)
		_near_wall = wall_distance
		near_wall = 1.0 - smoothstep(0.55, 1.25, wall_distance)
		for door in floor_plan.doors:
			if door.level != level:
				continue
			var centre := Vector2(door.ax + door.bx + 1, door.ay + door.by + 1) * (0.5 * floor_plan.cell_size)
			var delta := Vector2(p.x, p.z) - centre
			var across := absf(delta.x if door.ax == door.bx else delta.y)
			# Two cells beside each other in x have their wall, and the door in it, along z.
			var to := delta.abs() if door.ay == door.by else Vector2(absf(delta.y), absf(delta.x))
			var off := Vector2(maxf(0.0, to.x - Entity.DUCK_DISTANCE), maxf(0.0, to.y - DUCKS_ALONG)).length()
			if off < 1.0:
				var through := sin(rotation.y) if door.ay == door.by else cos(rotation.y)
				_by_door = maxf(_by_door, maxf(0.0, 1.0 - off / (soon + DUCKS_SOONER * through * through)))
			var proximity := 1.0 - smoothstep(1.15, 1.90, delta.length())
			near_door = maxf(near_door, proximity * (1.0 - smoothstep(0.55, 1.2, across)))
			opening = maxf(opening, proximity * (1.0 - smoothstep(0.26, 0.62, across)))
		var clearance_radius := lerpf(0.65, 0.49, opening)
		if wall_distance < clearance_radius:
			var clear := Move._push_out(floor_plan, level, p.x, p.z, clearance_radius, p.x, p.z)
			model.position = transform.basis.inverse() * Vector3(clear[0] - p.x, 0, clear[1] - p.z)
	return Vector2(near_door, maxf(near_wall, near_door))

func _clip_for(anim: String) -> String:
	var mixed := "mixamo_" + anim
	return mixed if ap.has_animation(mixed) else anim

func _seek(clip: String, t: float) -> void:
	if ap.current_animation != clip:
		ap.play(clip)
	ap.seek(t, true, true)

func _clear_bend() -> void:
	if _bent and skel != null:
		skel.reset_bone_poses()
		ap.stop()
	_bent = false
	bend = 0.0

## Tests: everything about how the figure is drawn that could make it stand out in the dark (T20a: drawn
## as it is, nothing added: no glow, no outline). Per mesh its overrides, overlay, transparency and shadow;
## per surface material whether it glows (emission), ignores the lights (unshaded) or draws a second pass
## (an outline); and any light under the figure. `sig` is all of it in one string: a tools/playthrough.mjs
## check compares it lit and dark, and wants no glow, unshaded surface, outline pass, overlay or light.
func look() -> Dictionary:
	var parts: Array[String] = []
	var glow := 0
	var unshaded := 0
	var passes := 0
	var overlays := 0
	var meshes := 0
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		if mi.material_overlay != null:
			overlays += 1
		parts.append("%s o%s v%s t%.3f s%d" % [mi.name, str(mi.material_override), str(mi.material_overlay), mi.transparency, mi.cast_shadow])
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			parts.append("  %d %s" % [i, str(m)])
			while m != null:
				if m is BaseMaterial3D:
					var bm := m as BaseMaterial3D
					if bm.emission_enabled:
						glow += 1
					if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
						unshaded += 1
					parts.append("    e%s %s u%d" % [bm.emission_enabled, str(bm.emission), bm.shading_mode])
				if m.next_pass != null:
					passes += 1
				m = m.next_pass
	var lights := find_children("*", "Light3D", true, false).size()
	return {"meshes": meshes, "glow": glow, "unshaded": unshaded, "passes": passes, "overlays": overlays, "lights": lights,
		"sig": "\n".join(parts).sha256_text().substr(0, 16)}

## Bent over a downed player (sim/entity.gd "bending", pose "bend"; North Star B6: "bends down to your
## face as if it is eating you"). The model has no bend clip: the reach held at its end (the arms out), the
## spine folded forward over BEND_IN seconds of the pose's clock, the neck and head working down on them as it folds
## (the eating). What he does from then on is drawn from the host's own clock (client/orderly_bent.gd: nothing of it is a
## beat), so every screen draws the same bend at the same time.
func _show_bend(t: float, catch_active: bool, level := 0) -> void:
	var reach := _clip_for("reach")
	if skel == null or not ap.has_animation(reach):
		return
	skel.reset_bone_poses()
	var roar_rotations: Array[Quaternion] = []
	var roar_weight := sin(PI * t / BEND_IN) if catch_active and t > 0.0 and t < BEND_IN else 0.0
	if roar_weight > 0.0 and ap.has_animation("mixamo_roar"):
		_seek("mixamo_roar", t / BEND_IN * ap.get_animation("mixamo_roar").length)
		for bone: String in ROAR_BONES:
			var i := skel.find_bone(bone)
			var rest := skel.get_bone_rest(i).basis.get_rotation_quaternion()
			roar_rotations.append(rest.inverse() * skel.get_bone_pose_rotation(i))
		skel.reset_bone_poses()
	_seek(reach, ap.get_animation(reach).length)
	var k := clampf(t / BEND_IN, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	_dancing = catch_active and bellydance_on_catch and ap.has_animation("bellydance")
	var chew := 0.5 - 0.5 * cos((t if _dancing else minf(t, CHEW_UNTIL)) * TAU * CHEW_HZ)
	var angles := [0.34, 0.36, 0.30 + 0.06 * chew, 0.22 + 0.12 * chew, 0.10 + 0.22 * chew]
	# The second model's body is shorter on longer legs: it folds further to bring its face as low.
	var gain := BEND_GAIN_V2 if figure_v2 else 1.0
	for j in ROAR_BONES.size():
		var i := skel.find_bone(ROAR_BONES[j])
		# Positive about the bone's own x folds it forward (the model faces +z; its bones run up y).
		var q := skel.get_bone_pose_rotation(i) * Quaternion(Vector3.RIGHT, float(angles[j]) * e * gain)
		if not roar_rotations.is_empty():
			q *= Quaternion.IDENTITY.slerp(roar_rotations[j], roar_weight * 0.55)
		skel.set_bone_pose_rotation(i, q)
	_rotate_bone("spine", Vector3.RIGHT, 0.55 * e * gain)
	_fold_knees((BEND_KNEE_V2 if figure_v2 else 1.00) * e)
	_brace_hand(".L", e)
	_brace_hand(".R", e)
	bend = e
	if not _dancing:
		_step_bent(t)
		if t > OrderlyBent.START_S or bent_over.lies > 0.0:
			_kneel_clear(level)
			# Where his hands stay, before his back and shoulders move.
			var left := _spare_hand(".L")
			var right := _spare_hand(".R")
			_pose_bent()
			_keep_hand(".L", left)
			_keep_hand(".R", right)
	_bent = true

## What he does now, from the host's own time and snapshots.
func _step_bent(t: float) -> void:
	var f: NetClient.Frame = _host.last_frame if _host != null else null
	var two := _host._bracket(_at) if f != null else []
	var now := {}
	var snaps := []
	if not two.is_empty() and int(two[0]["depth"]) == f.depth:
		now = two[0]
		snaps = _host._snaps.filter(func(s: Dictionary) -> bool: return int(s["depth"]) == f.depth)
	bent_over.follow(str(floor_plan.seed) if floor_plan != null else "", t, _at, now, snaps, floor_plan)

## Whoever he caught may have fallen under his knees, or ran right into him: he kneels down just so far back from there that no
## knee and no hem of his is at their eyes. Only the figure; his place by the rules stays, and he stays where he knelt.
func _kneel_clear(level: int) -> void:
	if bent_over.fell == Vector2.INF:
		_knelt_for = Vector2.INF
		return
	if _knelt_for != bent_over.fell or _knelt_at != Vector2(position.x, position.z):
		_knelt_for = bent_over.fell
		_knelt_at = Vector2(position.x, position.z)
		_knelt = _kneel_place(level, _knelt_for - Vector2(model.position.x, model.position.z))
	model.position += _knelt * bend

## Straight back if there is room, else back to a side.
func _kneel_place(level: int, they: Vector2) -> Vector3:
	var best := Vector3.ZERO
	var most := they.length()
	var clear := KNEEL_M if figure_v2 else KNEEL_M_OLD
	if most >= clear:
		return best
	var whole := smoothstep(-0.4, -0.15, they.y)
	for way: float in KNEEL_WAYS:
		var along := Vector2(sin(way), -cos(way))
		var off := they.dot(along)
		var far := minf(off + sqrt(clear * clear - they.length_squared() + off * off), KNEEL_BACK) * whole
		far = _room(level, Vector3(along.x, 0.0, along.y), far)
		var left := they.distance_to(along * far)
		if left > most + 0.02:
			most = left
			best = Vector3(along.x, 0.0, along.y) * far
	return best

## How far from where he is drawn, up to `far`, the floor is clear of walls that way (m).
func _room(level: int, along: Vector3, far: float) -> float:
	if floor_plan == null:
		return far
	var got := 0.0
	while got < far:
		var next := minf(got + 0.05, far)
		var at := global_transform * (model.position + along * next)
		if Move.wall_clearance(floor_plan, level, at.x, at.z) < KNEEL_WALL:
			break
		got = next
	return got

## His hands do not stay about somebody who lies that near: whoever crawls off to a side would have his arm in their eyes. They
## come back to his lap as he bends, and out again once they have got away, by all the places they lay in lately.
func _spare_hand(side: String) -> Transform3D:
	var was := skel.get_bone_global_pose(skel.find_bone("hand" + side))
	var give := 0.0
	for lay: Array in bent_over.lately:
		give += (1.0 - smoothstep(SPARE_M.x, SPARE_M.y, (lay[0] as Vector2).length())) * float(lay[1])
	return Transform3D(was.basis, was.origin.lerp(Vector3(signf(was.origin.x) * SPARED.x, SPARED.y, SPARED.z), give * bend))

## Lays it over the folded pose. Every bone's fold first, then the turns to a side, then the tilts, each from the back up to
## the head: so a turn to a side is that far round, whatever the fold.
func _pose_bent() -> void:
	var w := bent_over.to_player
	var h := bent_over.head * (1.0 - w)
	var over := bent_over.close * (1.0 - w) * bend
	var held := minf(over, 1.0)
	h = Vector4(h.x * (1.0 - 0.85 * held), h.y * (1.0 - 0.4 * held), h.z * (1.0 - 0.3 * held), h.w)
	var lift := bent_over.breath * lerpf(1.0, 0.5, w)
	var shake := bent_over.shoulders
	var there := bent_over.there - Vector2(model.position.x, model.position.z)
	var far := there.length()
	var off := smoothstep(UNDER_OFF.x, UNDER_OFF.y, far)
	var out := minf(off, 1.0 - BACK_CURL * maxf(0.0, _back_length() - BACK_LONG))
	var fold: Array[float] = []
	for j in ROAR_BONES.size():
		fold.append(DOWN_FOLD[j] * h.x + OVER_FOLD[j] * over + lerpf(UNDER_FOLD[j], OFF_FOLD[j], out) * w)
	# His back goes up with the breath, and his head stays where it is.
	# A turn of the head while it hangs in his lap takes it up out of there.
	fold[0] -= 0.07 * lift + LAP_RISE * minf(1.0, 0.8 * absf(h.y) + absf(h.z)) * (1.0 - h.x)
	fold[1] -= 0.16 * lift
	fold[2] -= 0.10 * lift
	fold[3] += 0.25 * lift + 0.3 * h.w
	fold[4] += 0.08 * lift + 0.7 * h.w
	var side := 0.0
	# Right beneath him they have no side; it comes with the first hand's breadth away.
	var beside := smoothstep(OrderlyBent.UNDER_M, OrderlyBent.UNDER_M + 0.2, far)
	if w > 0.0 and far > OrderlyBent.UNDER_M:
		side = atan2(there.x, there.y)
		side = lerp_angle(side, atan2(there.x - 0.3 * sin(side), maxf(0.1, there.y - LOOK_FROM.x)), off)
		side = clampf(side - LOOK_ASKEW, -LOOK_SIDE_MAX, LOOK_SIDE_MAX) * w * beside
		# Up from where his face hangs to where they lie; right under him it hangs over them as it is.
		var up := (lerpf(LOOK_DOWN.x, LOOK_DOWN.y, off) - atan2(LOOK_FROM.y - LOOK_AT_Y, maxf(0.15, far - LOOK_FROM.x))) * off
		fold[3] -= 0.4 * up * w
		fold[4] -= 0.6 * up * w
	var back := clampf(side * 0.5, -LOOK_BACK_TURN, LOOK_BACK_TURN)
	var turn: Array[float] = [back * 0.3, back * 0.35 + 0.20 * h.y, back * 0.35 + 0.30 * h.y + 0.10 * shake.y, (side - back) * 0.45 + 0.15 * h.y, (side - back) * 0.55 + 0.20 * h.y - 0.07 * shake.y]
	var leans := bent_over.lean * bent_over.risen * held
	var tilt: Array[float] = [-0.5 * leans, -0.5 * leans, 0.10 * h.z + 0.12 * shake.z, 0.45 * h.z + 0.55 * h.y, 0.65 * h.z - 0.10 * shake.z]
	for row: Array in [[Vector3.RIGHT, fold], [Vector3.UP, turn], [Vector3.BACK, tilt]]:
		for j in ROAR_BONES.size():
			if row[1][j] != 0.0:
				_rotate_bone(ROAR_BONES[j], row[0], row[1][j])
	if w > 0.0:
		_face_them(Vector3(there.x, LOOK_AT_Y, there.y), w * w * beside)
	var parted := smoothstep(0.0, 0.35, h.x + w)
	for side_of: Array in [[".L", 1.0], [".R", -1.0]]:
		var apart := parted * (KNEES_APART + 0.35 * maxf(0.0, (h.y + 0.3 * h.z + 0.4 * back) * float(side_of[1])))
		# Not the knee on whose side they lie: it would come round to them.
		var over_knee := minf(1.0, bent_over.close) * (1.0 - smoothstep(0.05, 0.18, (_knelt_for.x - model.position.x) * float(side_of[1])))
		_part_knee(str(side_of[0]), -float(side_of[1]) * maxf(apart, KNEES_OVER * over_knee * bend))
		var up := 0.10 * lift + 0.34 * shake.x + 0.16 * shake.z * float(side_of[1])
		if up != 0.0:
			_rotate_bone("clavicle" + str(side_of[0]), Vector3.BACK, up * float(side_of[1]))

## From the small of his back to his head, as the figure is built (m). One with a longer back stays further curled when he
## looks a way off: his trolley stands close ahead.
func _back_length() -> float:
	return skel.get_bone_global_rest(skel.find_bone("spine")).origin.distance_to(skel.get_bone_global_rest(skel.find_bone("head")).origin)

## The rest of the way round to them, measured on the head itself: so the face meets their eyes whatever the figure's bones are.
func _face_them(eyes: Vector3, weight: float) -> void:
	var head := skel.find_bone("head")
	var turned := skel.get_bone_global_pose(head).basis.orthonormalized() * skel.get_bone_global_rest(head).basis.orthonormalized().inverse()
	var face := turned * Vector3.BACK
	var middle := skel.get_bone_global_pose(head).origin + 0.1 * (face + turned * Vector3.UP)
	var want := (eyes - middle).normalized()
	var axis := face.cross(want)
	if axis.length() < 0.001:
		return
	axis = axis.normalized()
	# Far round to a side his chin is at his shoulder already: there his neck gives no more.
	# And whoever is at his very face, or behind it, has no side he could be sure of.
	var left := face.angle_to(want)
	weight *= smoothstep(0.12, 0.3, middle.distance_to(eyes)) * (1.0 - smoothstep(1.4, 2.4, left))
	var angle := minf(left, FACE_MAX) * weight * (1.0 - smoothstep(FACE_SIDE.x, FACE_SIDE.y, absf(atan2(eyes.x, eyes.z))))
	_rotate_bone("neck", axis, angle * 0.35)
	_rotate_bone("head", axis, angle * 0.65)

## A knee goes out to its side round the line from the hip to the ankle: the foot stays as it stands.
func _part_knee(side: String, angle: float) -> void:
	var hip := skel.get_bone_global_pose(skel.find_bone("thigh" + side)).origin
	var foot := skel.get_bone_global_pose(skel.find_bone("foot" + side))
	_rotate_bone("thigh" + side, (foot.origin - hip).normalized(), angle)
	var now := skel.find_bone("foot" + side)
	skel.set_bone_global_pose(now, Transform3D(foot.basis, skel.get_bone_global_pose(now).origin))
	skel.set_bone_pose_scale(now, skel.get_bone_rest(now).basis.get_scale())

## Fold the thighs towards the chest and the shins back under them. Compensate at
## the hips for the change in ankle height so the feet keep the clip's floor contact.
func _fold_knees(angle: float) -> void:
	var lowest := INF
	for side: String in [".L", ".R"]:
		var foot := skel.find_bone("foot" + side)
		lowest = minf(lowest, skel.get_bone_global_pose(foot).origin.y)
	for side: String in [".L", ".R"]:
		_rotate_bone("skirt.F" + side, Vector3.RIGHT, -angle)
		_rotate_bone("skirt.B" + side, Vector3.RIGHT, angle)
		_rotate_bone("thigh" + side, Vector3.RIGHT, -angle)
		_rotate_bone("shin" + side, Vector3.RIGHT, 2.0 * angle)
		_rotate_bone("foot" + side, Vector3.RIGHT, -angle)
	var feet_y := minf(skel.get_bone_global_pose(skel.find_bone("foot.L")).origin.y,
		skel.get_bone_global_pose(skel.find_bone("foot.R")).origin.y)
	var hips := skel.find_bone("hips")
	skel.set_bone_pose_position(hips, skel.get_bone_pose_position(hips) + Vector3.UP * (lowest - feet_y))

func _rotate_bone(bone: String, axis: Vector3, angle: float) -> void:
	var index := skel.find_bone(bone)
	var pose := skel.get_bone_global_pose(index)
	pose.basis = Basis(axis, angle) * pose.basis
	skel.set_bone_global_pose(index, pose)
	# Writing a global pose through the scaled Mixamo parents leaves a little scale in the local pose,
	# and the clips do not key scale, so it compounded every frame: the arm and fingers grew without
	# end (the owner's playtest, 19 Nov). Only a rotation is meant here; keep the bone's rest scale.
	skel.set_bone_pose_scale(index, skel.get_bone_rest(index).basis.get_scale())

## Brace the hands to either side of the prone face. Solve the two bones using
## their lengths in the approved reach, blending from that reach as the knees fold.
func _brace_hand(side: String, weight: float) -> void:
	if weight <= 0.0:
		return
	var shoulder := skel.get_bone_global_pose(skel.find_bone("upperarm" + side)).origin
	_aim_hand(side, Vector3(shoulder.x, 0.46, 0.76), Vector3(0, 0.65, -1), weight)

## OH1: whatever his back does, that hand stays where it was, and lies as it lay.
func _keep_hand(side: String, was: Transform3D) -> void:
	_aim_hand(side, was.origin, Vector3(0, 0.65, -1), 1.0)
	var hand := skel.find_bone("hand" + side)
	skel.set_bone_global_pose(hand, Transform3D(was.basis, skel.get_bone_global_pose(hand).origin))
	skel.set_bone_pose_scale(hand, skel.get_bone_rest(hand).basis.get_scale())

func _aim_hand(side: String, target: Vector3, elbow_hint: Vector3, weight: float) -> void:
	var shoulder := skel.get_bone_global_pose(skel.find_bone("upperarm" + side)).origin
	var elbow := skel.get_bone_global_pose(skel.find_bone("forearm" + side)).origin
	var wrist := skel.get_bone_global_pose(skel.find_bone("hand" + side)).origin
	var axis := (target - shoulder).normalized()
	var upper := shoulder.distance_to(elbow)
	var lower := elbow.distance_to(wrist)
	var reach := clampf(shoulder.distance_to(target), absf(upper-lower)+0.001, upper+lower-0.001)
	var along := (upper*upper - lower*lower + reach*reach) / (2.0*reach)
	var pole := elbow_hint.slide(axis).normalized()
	var desired_elbow := axis * along + pole * sqrt(maxf(0.0, upper*upper-along*along))
	_aim_limb("upperarm" + side, "forearm" + side, desired_elbow, weight)
	elbow = skel.get_bone_global_pose(skel.find_bone("forearm" + side)).origin
	_aim_limb("forearm" + side, "hand" + side, target-elbow, weight)

## Draw elbows in near a jamb, with the clip's original arm lengths.
func _tuck_arms(weight: float) -> void:
	if weight <= 0.0:
		return
	for side: String in [".L", ".R"]:
		_aim_limb("upperarm" + side, "forearm" + side, Vector3(0, -0.95, -0.20), weight)
		_aim_limb("forearm" + side, "hand" + side, Vector3(0, 0.12, 0.99), weight)

func _aim_limb(parent: String, child: String, direction: Vector3, weight: float) -> void:
	var a := skel.get_bone_global_pose(skel.find_bone(parent)).origin
	var b := skel.get_bone_global_pose(skel.find_bone(child)).origin
	var turn := Quaternion((b-a).normalized(), direction.normalized())
	var angle := turn.get_angle()
	if angle > 0.00001:
		# Extracting the axis from a small turn can lose precision near the identity.
		var axis := turn.get_axis().normalized()
		if not axis.is_zero_approx():
			_rotate_bone(parent, axis, angle * weight)

## The shared catch clock advances the dance. Blend up from the already completed bend.
func _show_dance(t: float) -> void:
	if skel == null:
		return
	var folded: Array[Transform3D] = []
	for i in skel.get_bone_count():
		folded.append(skel.get_bone_pose(i))
	skel.reset_bone_poses()
	_seek("bellydance", minf(t, ap.get_animation("bellydance").length))
	var blend := smoothstep(0.0, DANCE_BLEND, t)
	for i in skel.get_bone_count():
		skel.set_bone_pose(i, folded[i].interpolate_with(skel.get_bone_pose(i), blend))

## The watched walk on top of the clip just posed: the head turned to the watcher, the left arm down. With
## no watcher (or not walking) every bone is as the clip left it.
func _watched_walk(walking: float) -> void:
	if _skel == null:
		return
	var on := walking > 0.0 and watched_at is Vector3
	var turn := 0.0
	if on:
		# Its own frame (it stands straight in the world: a SubViewport child).
		var local := transform.affine_inverse() * (watched_at as Vector3)
		turn = clampf(atan2(local.x, local.z), -WATCH_TURN_MAX, WATCH_TURN_MAX) * walking
	# The second model's neck is one bone (Mixamo's): it takes the neck's share itself.
	_twist_bone("neck1" if _skel.find_bone("neck1") >= 0 else "neck", Vector3.UP, turn * WATCH_NECK_SHARE)
	_twist_bone("head", Vector3.UP, turn * (1.0 - WATCH_NECK_SHARE))
	_twist_bone("upperarm.L", Vector3.UP, WATCH_ARM_DROP * walking if on else 0.0)

## Turns one bone by `angle` about its own `axis`, on top of what the clip set this frame (a bone the
## clip does not key would otherwise keep last frame's turn: that is taken off first).
func _twist_bone(bone_name: String, axis: Vector3, angle: float) -> void:
	var b := _skel.find_bone(bone_name)
	if b < 0:
		return
	var cur := _skel.get_bone_pose_rotation(b)
	if _twist.has(b) and cur.is_equal_approx(_twist[b][0]):
		cur = cur * (_twist[b][1] as Quaternion).inverse()
	var delta := Quaternion(axis, angle) if absf(angle) > 1e-6 else Quaternion.IDENTITY
	var out := cur * delta
	_skel.set_bone_pose_rotation(b, out)
	_twist[b] = [out, delta]

# --- A second Orderly's own sounds (T9b) ------------------------------------------------------------------
# The first Orderly's sounds are client/sfx.gd's. A second Orderly (sim/run.gd second_orderly) carries its own
# here, on the Entity bus, from the same recordings and on the same curves (Sfx's): the trolley's squeaks and roll,
# with the same timing (trolley_sound.gd) but never in step with the first one's,
# from the rules' audibility (only while it moves unseen; through a wall duller and MUFFLED_DB louder, by its own
# low-pass rather than the Trolley bus the first one switches), its slow breath and its throat rattle only on the
# listener's storey and near (breath_db), never while it is held, and the quick breath as a wind-up starts.

var _voice_on := false
## When its wheels sound (main.gd pairs it with the first Orderly's).
var wheels := TrolleySound.new()
var _v_wheel: AudioStreamPlayer3D
var _v_roll: AudioStreamPlayer3D
var _v_breath: AudioStreamPlayer3D
var _v_rattle: AudioStreamPlayer3D
var _v_quick: AudioStreamPlayer3D
var _v_rattle_in := 10.0
var _v_prev_mode := ""
var _v_rng := RandomNumberGenerator.new()

func _voice_player(path: String, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var file := Sfx.DIR + path + ".ogg"
	if ResourceLoader.exists(file):
		var st := load(file) as AudioStreamOggVorbis
		if st != null:
			st.loop = loop
			p.stream = st
	p.bus = "Entity"
	p.max_db = 0.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	add_child(p)
	return p

func _voice_loop(p: AudioStreamPlayer3D, on: bool, db: float) -> void:
	if p.stream == null:
		return
	if on:
		p.volume_db = db
		if not p.playing:
			p.play()
	elif p.playing:
		p.stop()

## Whether the voice's loops are playing now (tests): [the wheels' roll, breath].
func voice_playing() -> Array:
	return [_v_roll != null and _v_roll.playing, _v_breath != null and _v_breath.playing]

## The players of its voice that a listener may hear now (client/main.gd filmsees): the roll only in a cue.
func voices_heard() -> Array:
	return [_v_wheel, _v_breath, _v_rattle, _v_quick] + ([_v_roll] if wheels.level > 0.0 else []) if _voice_on else []

## Per frame, for a second Orderly only. `o`: {pose (as drawn, or null), held (frozen or seen on this screen), taken,
## mode, moving, speed, squeak {gain, muffled, ahead}}; `ear`: the camera. An empty `o` silences it.
func voice(delta: float, o: Dictionary, ear: Vector3) -> void:
	if not _voice_on:
		_voice_on = true
		_v_wheel = _voice_player("", false)
		_v_roll = _voice_player("", false)
		wheels.dress(_v_roll, _v_wheel, Sfx.DIR)
		_v_breath = _voice_player("orderly/breath_slow", true)
		_v_rattle = _voice_player("orderly/rattle", false)
		_v_quick = _voice_player("orderly/breath_quick", false)
	var pose: Variant = o.get("pose")
	if pose == null:
		wheels.step(delta, false, 0.0, 0.0, false, false)
		wheels.sound(_v_roll, _v_wheel, false, 0.0)
		_voice_loop(_v_breath, false, 0.0)
		_v_prev_mode = ""
		return
	var pd: Dictionary = pose
	var feet := Vector3(float(pd["x"]), float(pd["y"]), float(pd["z"]))
	var held := bool(o.get("held", false)) or bool(o.get("taken", false))
	var sq: Dictionary = o.get("squeak", {})
	var g := clampf(float(sq.get("gain", 0.0)), 0.0, 1.0)
	var rolling := g > 0.0 and not held
	var speed := float(o.get("speed", Sfx.HUNT_SPEED))
	wheels.step(delta, rolling, g, speed, not (rolling and bool(sq.get("muffled", false))), bool(sq.get("ahead", false)))
	# HEAR1: its own one creak while it stands, as the first one's (client/sfx.gd update).
	var creaks := wheels.stand(delta, sq, rolling)
	var muffled := rolling and bool(sq.get("muffled", false)) or not rolling and (creaks or wheels.creaking) and wheels.creak_wall
	var at: Vector3 = trolley_squeak_at() if _squeak_wheel != null and trolley != null and trolley.visible else feet + Vector3(0.0, 0.4, 0.0)
	_v_wheel.global_position = at
	if creaks:
		wheels.creak(_v_wheel, Sfx.BASE_DB + Sfx.trolley_db(float(sq["stand"]["gain"]), muffled))
	_v_roll.global_position = at
	var cut := 1500.0 if muffled else 20500.0
	# The creak is one thin sound: this player's filter, made for the roll beside it, would take all of it. As dull as the
	# first one's is by the Trolley bus.
	_v_wheel.attenuation_filter_cutoff_hz = 2600.0 if muffled and wheels.creaking else cut
	_v_wheel.attenuation_filter_db = -8.0 if wheels.creaking else -24.0
	_v_roll.attenuation_filter_cutoff_hz = cut
	var pitch := clampf(0.75 + 0.25 * speed / Sfx.HUNT_SPEED, 0.8, 1.05)
	if not wheels.creaking:
		_v_wheel.pitch_scale = pitch
	_v_roll.pitch_scale = pitch
	wheels.sound(_v_roll, _v_wheel, rolling, Sfx.BASE_DB + Sfx.trolley_db(wheels.gain_now(g), muffled), muffled)
	# Breath and rattle: on the listener's storey only, near, never while held.
	var head := feet + Vector3(0.0, 2.2, 0.0)
	var same_storey := Sfx.storey_of_eye(ear.y) == Sfx.storey_of_feet(feet.y)
	var d := ear.distance_to(head)
	var bdb := Sfx.breath_db(d, wheels.duck) if same_storey else Sfx.SILENT_DB - 1.0
	_v_breath.global_position = head
	_v_breath.attenuation_filter_cutoff_hz = Sfx._far_cutoff(d)
	_voice_loop(_v_breath, not held and bdb > Sfx.SILENT_DB, Sfx.BASE_DB + bdb)
	var mode := str(o.get("mode", ""))
	if mode == "windUp" and _v_prev_mode != "windUp" and not held and _v_quick.stream != null:
		_v_quick.global_position = head
		_v_quick.volume_db = Sfx.BASE_DB
		_v_quick.play()
	_v_prev_mode = mode
	if not held and same_storey and d < Sfx.RATTLE_FAR and _v_rattle.stream != null:
		_v_rattle_in -= delta
		if _v_rattle_in <= 0.0:
			var rdb := Sfx.breath_db(d, wheels.duck, "rattle")
			if rdb > Sfx.SILENT_DB:
				_v_rattle.global_position = head
				_v_rattle.volume_db = Sfx.BASE_DB + rdb
				_v_rattle.play()
			_v_rattle_in = _v_rng.randf_range(Sfx.RATTLE_EVERY.x, Sfx.RATTLE_EVERY.y)

# --- A second Orderly's look (T9b) ------------------------------------------------------------------------
# The owner (19 Nov): "the second resident should look slightly different (same skeleton is fine, but features
# darker/lighter, different colors, etc)". Same model, skeleton and clips; only its own copy of the material, with
# its own copy of the atlas (sim-free, never the shared resource, the .glb or the Blender source): the gown's
# patches of the atlas (assets_src/blender/orderly/build_orderly.py REG: gown, gown_top, gown_in, the torn strips,
# holes and dirty edges) multiplied by SECOND_GOWN, darker and browner, a dirtier gown; the skin's patches (skin,
# skin_lo, skin_hi, bruise, skin_dk and the sewn lids' socket) turned SECOND_SKIN_GREY of the way to their own grey
# and then SECOND_SKIN_PALE of the way to SECOND_SKIN_TO, paler and greyer. The mask and its printed face, the cap,
# the band, the ink, the tie and the nails stay exactly as they are. Alpha is never touched (the torn cloth keeps its
# holes). The tinted atlas is made once per run of the game and shared by every second view.

const SECOND_GOWN := Color(0.55, 0.5, 0.42)
const SECOND_SKIN_GREY := 0.6
const SECOND_SKIN_PALE := 0.3
const SECOND_SKIN_TO := Color(0.86, 0.86, 0.84)
## The patches, as Godot's UV rectangles [u0, v0, u1, v1] (v down: Blender's v flipped by the glTF export).
const SECOND_GOWN_UV: Array = [[0.5, 0.0, 1.0, 0.5], [0.75, 0.5, 1.0, 0.625], [0.375, 0.75, 0.875, 1.0],
	[0.0, 0.75, 0.25, 0.875], [0.875, 0.875, 1.0, 1.0]]
const SECOND_SKIN_UV: Array = [[0.0, 0.5, 0.25, 0.75], [0.25, 0.5, 0.5, 0.75], [0.875, 0.75, 1.0, 0.875]]

static var _second_atlas: Texture2D = null
static var _second_from: Texture2D = null
## This view wears the second Orderly's look (use_second_look).
var second_look := false

## The second Orderly's look on this view only (see above). Call once it is in the tree.
func use_second_look() -> void:
	second_look = true
	if model != null:
		_tint_second()

func _tint_second() -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var base := mi.get_active_material(i) as StandardMaterial3D
			if base == null:
				continue
			var m := base.duplicate() as StandardMaterial3D
			m.resource_name = base.resource_name + "_second"
			if figure_v2:
				# The Meshy texture has no atlas patches to tint: the whole figure darker and browner instead.
				m.albedo_color = base.albedo_color * SECOND_GOWN.lerp(Color.WHITE, 0.35)
				mi.set_surface_override_material(i, m)
				continue
			var tex := second_atlas(base.albedo_texture)
			if tex != null:
				m.albedo_texture = tex
			else:
				m.albedo_color = base.albedo_color * SECOND_GOWN
			mi.set_surface_override_material(i, m)

## The atlas `from` with the second Orderly's tint (see above), made once; null when its pixels cannot be read.
static func second_atlas(from: Texture2D) -> Texture2D:
	if from == null:
		return null
	if _second_atlas != null and _second_from == from:
		return _second_atlas
	var img := from.get_image()
	if img == null:
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for r: Array in SECOND_GOWN_UV:
		for y in range(int(r[1] * h), int(r[3] * h)):
			for x in range(int(r[0] * w), int(r[2] * w)):
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c.r * SECOND_GOWN.r, c.g * SECOND_GOWN.g, c.b * SECOND_GOWN.b, c.a))
	for r: Array in SECOND_SKIN_UV:
		for y in range(int(r[1] * h), int(r[3] * h)):
			for x in range(int(r[0] * w), int(r[2] * w)):
				var c := img.get_pixel(x, y)
				var g := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				var grey := Color(c.r, c.g, c.b).lerp(Color(g, g, g), SECOND_SKIN_GREY).lerp(SECOND_SKIN_TO, SECOND_SKIN_PALE)
				img.set_pixel(x, y, Color(grey.r, grey.g, grey.b, c.a))
	img.generate_mipmaps()
	_second_atlas = ImageTexture.create_from_image(img)
	_second_from = from
	return _second_atlas
