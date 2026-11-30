# The template machine's view (G1, tests and pictures only: rec_bays=coin): a steel stand with a coin on a spindle and
# a heads mark. The coin spins from the stake and lands on the host's line at the reveal (heads: the mark up). Its odds
# are on the bay's plate, printed by the base. Copy it to start a machine view.
extends "res://client/recreation/machine_view.gd"

var coin: MeshInstance3D
## The coin stands on edge facing the room: heads shows its mark to the player (-Z), tails its plain face.
var _face_up := -PI * 0.5
## The host time of the last frame: a play whose reveal is still ahead of it is in the air.
var _ht := 0.0

func build(_bay_rec: Array, _ctx: Dictionary) -> void:
	var stand := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 1.1, 0.6)
	stand.mesh = bm
	stand.position = Vector3(0, 0.55, -0.4)
	stand.material_override = Level.prop_material(Color(0.44, 0.48, 0.49))
	add_child(stand)
	coin = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.22
	cm.height = 0.03
	coin.mesh = cm
	coin.material_override = Level.prop_material(Color(0.86, 0.66, 0.3))
	coin.position = Vector3(0, 1.45, -0.4)
	add_child(coin)
	# Heads is marked: a dark stamp on one face, so a landed coin shows which way it fell.
	var mark := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 0.1
	mm.bottom_radius = 0.1
	mm.height = 0.005
	mark.mesh = mm
	mark.material_override = Level.prop_material(Color(0.25, 0.18, 0.08))
	mark.position = Vector3(0, 0.017, 0)
	coin.add_child(mark)


func frame(_bay_rec: Array, plays: Array, ht: float, _delta: float) -> void:
	_ht = ht
	if coin == null:
		return
	var spin := false
	for p: Array in plays:
		if ht < float(p[10]) or str(p[8]) == "":
			spin = true
		elif str(p[8]) != "":
			_face_up = -PI * 0.5 if str(p[8]) == "heads" else PI * 0.5
	coin.rotation = Vector3(fmod(ht * 12.0, TAU) if spin else _face_up, 0, 0)

func prompt(me: String, plays: Array) -> String:
	for p: Array in plays:
		if str(p[1]) == me and (float(p[10]) < 0.0 or _ht < float(p[10])):
			return "FLIPPING"
	return ""

func request(_key: StringName, _me: String, _plays: Array) -> Array:
	return []
