# POL-C: arriving on the Hanging Ward, the camera faces out of the lift's doors as on every other floor (client/main.gd
# ward_arrival_yaw, called from _ward_frame when the host places the player). The reviewers' picture faced the car's back
# wall under "STEP OUT OF THE LIFT". Checked on several Wards: from anywhere on the car's floor the view looks at the
# doorway, and straight ahead leads out of the car; a player placed anywhere else is not turned.
extends RefCounted

const T = preload("res://tests/t.gd")
const Ward = preload("res://sim/ward/state.gd")
const Game = preload("res://client/main.gd")

func test_the_ward_arrival_faces_the_doors(t: T) -> void:
	for sd: int in [1, 7, 183025962, "late-2".hash(), "polb-a".hash()]:
		var w := Ward.new(sd)
		var door := w.lift_door()
		for spot: Vector3 in [Vector3(0.0, 0.0, -1.5), Vector3(-0.4, 0.0, -2.5), Vector3(0.4, 0.0, -0.6)]:
			var feet := door + spot
			t.check(w.in_lift(feet), "seed %d: %s is in the car" % [sd, spot])
			var yaw: Variant = Game.ward_arrival_yaw(w, feet)
			t.check(yaw != null, "seed %d: placed in the car, the view is turned" % sd)
			if yaw == null:
				continue
			var fwd := Vector3(-sin(float(yaw)), 0.0, -cos(float(yaw)))
			var to_door := Vector3(door.x - feet.x, 0.0, door.z - feet.z)
			t.check(fwd.dot(to_door) > 0.0 and absf(fwd.x) < 1e-6, "seed %d from %s: it looks straight out at the doorway (%s)" % [sd, spot, fwd])
			# Straight ahead, a step past the doorway, is out of the car and out of its mouth.
			var ahead := feet + fwd * (absf(spot.z) + 0.6)
			t.check(not w.in_lift(ahead) and w.clear_of_lift(ahead), "seed %d: straight ahead leads out of the car" % sd)
		t.check(Game.ward_arrival_yaw(w, door + Vector3(0.0, 0.0, 3.0)) == null, "seed %d: placed outside the car, no turn" % sd)
	t.check(Game.ward_arrival_yaw(null, Vector3.ZERO) == null, "no Ward: no turn")
