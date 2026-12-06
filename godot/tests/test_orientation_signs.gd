## T12: the training floor's signs and standees as a first-time player meets them.
##  - Every sign is a drawn picture plus at most three words (the 2 Dec text cuts), and the signs between them teach
##    movement, the lamp, the flare and the instrument with the game's real keys as keycaps.
##  - Signs on one wall never overlap, and hang clear above a popped standee's head.
##  - Both standees pop up with their printed front to the walkway; the one that falls lands flat on its back,
##    face up, along the walkway and clear of the wall.
extends RefCounted

const T = preload("res://tests/t.gd")
const Orientation = preload("res://sim/orientation.gd")
const OrientationView = preload("res://client/orientation_view.gd")

## The game's keys for what the signs teach (client/main.gd: KEY_L lamp, KEY_E instrument, KEY_F use, slot 1 the
## course's flare, W A S D walking).
const KEYS := {&"move": ["W", "A", "S", "D"], &"lamp": ["L"], &"instrument": ["E"], &"flare": ["1"], &"bank": ["F"]}

func _dressed() -> Node3D:
	var room := Node3D.new()
	OrientationView.dress(room, true)
	return room

static func _keycaps(sign: Node3D) -> Array[String]:
	var out: Array[String] = []
	for label: Node in sign.find_children("*", "Label3D", true, false):
		if label.has_meta(&"keycap"):
			out.append(str(label.get_meta(&"keycap")))
	return out

func test_every_sign_is_a_picture_and_at_most_three_words(t: T) -> void:
	var room := _dressed()
	var signs: Array = room.get_meta(&"orientation_signs", [])
	t.check(signs.size() >= 5, "the route has its signs (%d)" % signs.size())
	var taught := {}
	for sign: Node3D in signs:
		var teaches: StringName = sign.get_meta(&"teaches")
		taught[teaches] = true
		var words: Label3D = sign.get_meta(&"words")
		var count := words.text.split(" ", false).size()
		t.check(count >= 1 and count <= OrientationView.SIGN_WORDS, "%s sign has %d words: %s" % [teaches, count, words.text])
		t.check(not "\n" in words.text and not ":" in words.text, "%s sign is one short line, not instructions" % teaches)
		var pieces := sign.find_children("*", "MeshInstance3D", true, false).size()
		t.check(pieces >= 4, "%s sign carries a drawn picture (%d pieces)" % [teaches, pieces])
		var labels := sign.find_children("*", "Label3D", true, false).size()
		t.eq(labels, 1 + _keycaps(sign).size(), "%s sign prints nothing but its words and its keycaps" % teaches)
		if KEYS.has(teaches):
			t.eq(_keycaps(sign), KEYS[teaches], "%s sign shows the real keys" % teaches)
	for lesson: StringName in [&"move", &"lamp", &"flare", &"instrument"]:
		t.check(taught.has(lesson), "a sign teaches the %s" % lesson)
	var mouse := {}
	for sign: Node3D in signs:
		mouse[sign.get_meta(&"teaches")] = int(sign.get_meta(&"mouse", 0))
	t.eq(mouse.get(&"instrument"), 1, "the instrument sign lights the right mouse button (hold to record)")
	t.eq(mouse.get(&"flare"), -1, "the flare sign lights the left mouse button (throw)")
	room.free()

func test_signs_stay_on_their_walls_clear_of_each_other_and_the_standees(t: T) -> void:
	var room := _dressed()
	var signs: Array = room.get_meta(&"orientation_signs", [])
	var centre := (Orientation.CENTRE + 0.5) * Orientation.CELL
	var first_row := float(Orientation.CELL)
	var landing := float(Orientation.LANDING_ROW * Orientation.CELL)
	var half := OrientationView.WALL_SIGN.x * 0.5
	# A popped standee's head: its tray top plus the board's own height.
	var standee_top := 0.13 + 1.43 + 0.065
	var spans := {-1: [], 1: []}
	for sign: Node3D in signs:
		var p := sign.position
		var side := signf(p.x - centre)
		if absf(p.x - centre) < 0.1:
			continue
		var facing := sign.basis.z
		t.check(facing.dot(Vector3(-side, 0, 0)) > 0.99, "%s sign faces into the corridor" % sign.get_meta(&"teaches"))
		t.check(p.z - half >= first_row and p.z + half <= landing, "%s sign hangs inside the taped corridor" % sign.get_meta(&"teaches"))
		t.check(p.y - OrientationView.WALL_SIGN.y * 0.5 > standee_top, "%s sign clears a standee's head" % sign.get_meta(&"teaches"))
		for other: float in spans[int(side)]:
			t.check(absf(other - p.z) >= 2.0 * half + 0.1, "%s sign keeps clear of its neighbour" % sign.get_meta(&"teaches"))
		spans[int(side)].append(p.z)
	room.free()

func test_standees_pop_face_on_and_the_fallen_one_lies_flat_inside_the_corridor(t: T) -> void:
	var room := _dressed()
	var props: Array = room.get_meta(&"orientation_standees")
	var centre := (Orientation.CENTRE + 0.5) * Orientation.CELL
	var half_width := 1.5 * Orientation.CELL
	# The first board, upright, and the second mid-pop: both show their printed front to the walkway.
	OrientationView.show_standees(room, [1.0, 4.6], 5.0)
	for id in props.size():
		var card: Node3D = props[id]["card"]
		var base := card.get_parent() as Node3D
		var toward := Vector3(signf(centre - base.position.x), 0, 0)
		var front := (base.basis * card.basis).z
		t.check(card.visible and front.dot(toward) > 0.99, "standee %d shows its printed front to the walkway" % id)
	OrientationView.show_standees(room, [1.0, 1.0], 5.0)
	var fallen: Node3D = props[1]["card"]
	var tray := fallen.get_parent() as Node3D
	var turn := tray.basis * fallen.basis
	t.check(turn.z.y > 0.99, "the fallen board lies face up")
	t.check(absf(turn.y.z) > 0.99, "it lies along the walkway, not across it")
	var low := INF
	var high := -INF
	var wall_gap := INF
	for mesh: Node in fallen.find_children("*", "MeshInstance3D", true, false):
		var m := mesh as MeshInstance3D
		var box := m.get_aabb()
		for i in 8:
			var at := tray.transform * (fallen.transform * (m.transform * box.get_endpoint(i)))
			low = minf(low, at.y)
			high = maxf(high, at.y)
			wall_gap = minf(wall_gap, half_width - absf(at.x - centre))
	t.check(low > -0.03 and low < 0.08, "the fallen board rests on the floor (lowest %.3f m)" % low)
	t.check(high < 0.3, "the fallen board lies down (highest %.3f m)" % high)
	t.check(wall_gap > 0.0, "no part of it goes into the wall (closest %.3f m)" % wall_gap)
	room.free()
