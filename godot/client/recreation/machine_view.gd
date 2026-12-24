# The class every Recreation Room machine view extends (G1; the lead's machine contract, section 6). A Node3D the base
# (client/recreation/rec_view.gd) hangs at its bay: the origin on the floor at the middle of the bay's back wall, -Z
# into the room, inside a box Prison.REC_BAY_W_M wide, REC_BAY_D_M deep and 2.6 m high. It draws the SAME object on
# every screen from the host's block and decides nothing: it animates only towards a play's `line` already in the
# block, landing at the play's `reveal` on the host clock. It never prints its own plate: the base prints every
# machine's odds on the bay's one plate (client/prison_view.gd print_plate) and keeps clear of it. Staking is the base's
# too ("F  STAKE 5 CREDITS", E for the next printed stake); prompt and request are asked only while the player has a
# play open at this bay.
extends Node3D

const Recreation = preload("res://sim/recreation.gd")

const ModelBatch = preload("res://client/model_batch.gd")
## MD8: the hand-made pieces of the payroll, the card table and the wheel (assets_src/blender/recreation/
## build_recreation.py). Their fronts look along -Z once they are turned half round, as `stand` turns them.
const PIECES := "res://assets/props/recreation/%s.glb"
const HALF_TURN := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))

## The bay's number (0..2; 3 the east wall's) and machine name, set by the base before build().
var bay := -1
var machine_name: StringName = &""

## Stands the hand-made piece `piece` with its origin at `at` in `parent` (this view for none), its front towards -Z.
func stand(piece: String, at: Vector3, parent: Node3D = null, name_ := "") -> MeshInstance3D:
	var made := ModelBatch.model(PIECES % piece)
	var mi := MeshInstance3D.new()
	mi.mesh = made[0]
	mi.material_override = Level.prop_material(Color.WHITE, made[1])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(HALF_TURN, at)
	if name_ != "":
		mi.name = name_
	(parent if parent != null else self).add_child(mi)
	return mi

## Once, when the bay first has this machine. `ctx`: {"plate": Dictionary, "lines": Array[String], "cfg": Dictionary}.
func build(_bay_rec: Array, _ctx: Dictionary) -> void:
	pass

## The bay's record or one of its plays changed (a new snapshot). `plays`: this bay's rows of the block.
func changed(_bay_rec: Array, _plays: Array, _ht: float) -> void:
	pass

## Every frame, with the host time now.
func frame(_bay_rec: Array, _plays: Array, _ht: float, _delta: float) -> void:
	pass

## recDecided, recSettled, recCue for this bay.
func event(_e: Dictionary, _ht: float) -> void:
	pass

## The bottom-centre prompt while player `me` has a play open at this bay ("" for none), in the game's pattern:
## "F  HIT    E  STAND    HOLD F  DOUBLE".
func prompt(_me: String, _plays: Array) -> String:
	return ""

## A key press during the player's open play -> ["act", code] | [] (nothing to send). Keys: &"use" (F), &"alt" (E),
## &"hold" (F held RecView.HOLD_SECONDS).
func request(_key: StringName, _me: String, _plays: Array) -> Array:
	return []

## True when this machine has a HOLD F act: the HUD then fills the prompt's bar while F is down.
func uses_hold() -> bool:
	return false
