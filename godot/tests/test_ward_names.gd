# POL-B: on the Hanging Ward the HUD names the house that holds the lift's call button ("THE LIFT'S CALL BUTTON IS IN
# THE ATTIC WORKSHOP", client/ward/view.gd called_line and house_words), and nothing on any house said which house it
# was: from the walkways the fronts were dark slabs with only their doorways lit. Each house front now carries its name
# on a board over the door hood (client/ward/skin.gd name_board). Checked on the Ward as played (the generated layout,
# the stairs' bodies, the homes off), every house, several seeds:
#   1. each house shows exactly the words the HUD uses for it;
#   2. the letters are big enough to read from across a gap (at least 0.3 m to the em) and fit on their board;
#   3. the board sits on the outside of the front wall, over the hood and under the storey above, clear of the
#      doorway, inside the house's width, and its words face out of the house;
#   4. the board is part of the skin (textured, and inside the skin's keep-clear checks in test_ward_skin.gd).
# Looks only: no rule, body or sight line reads the board.
extends RefCounted

const T = preload("res://tests/t.gd")
const View = preload("res://client/ward/view.gd")
const Layout = preload("res://sim/ward/layout.gd")
const House = preload("res://sim/ward/house.gd")
const WardSkin = preload("res://client/ward/skin.gd")
const Openings = preload("res://tests/test_ward_openings.gd")

static func seeds(t: T) -> Array[int]:
	var out: Array[int] = [441280502, 8143]
	if t.size_key() != "quick":
		out.append_array([23, 190057, 4059166054, 77001])
	return out

static func _labels(root: Node) -> Array[Label3D]:
	var out: Array[Label3D] = []
	for n: Node in root.find_children("HouseName", "Label3D", true, false):
		out.append(n as Label3D)
	return out

func test_every_house_front_shows_the_name_the_hud_uses(t: T) -> void:
	for seed_value: int in seeds(t):
		var view := Openings._view(seed_value)
		var sites: Array = view.walk_model.layout.houses
		t.check(view.houses.size() == 8, "seed %d: eight houses drawn (%d)" % [seed_value, view.houses.size()])
		for h in view.houses.size():
			var root: Node3D = view.houses[h].root
			var labels := _labels(root)
			var want := View.house_words(str(sites[h].style))
			t.check(labels.size() == 1, "seed %d house %d: one name on the front (%d)" % [seed_value, h, labels.size()])
			if labels.size() != 1:
				continue
			t.eq(labels[0].text, want, "seed %d house %d: the front says what the HUD calls it" % [seed_value, h])
		view.free()

func test_the_name_reads_from_across_the_gap_and_faces_out(t: T) -> void:
	for seed_value: int in seeds(t):
		var view := Openings._view(seed_value)
		for h in view.houses.size():
			var root: Node3D = view.houses[h].root
			var fixture: House = view.houses[h].fixture
			var labels := _labels(root)
			if labels.size() != 1:
				t.check(false, "seed %d house %d: no name" % [seed_value, h])
				continue
			var label := labels[0]
			var letter := label.pixel_size * float(label.font_size)
			t.check(letter >= 0.3, "seed %d house %d: letters %.2f m to the em, readable across a gap" % [seed_value, h, letter])
			var drawn := ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
			t.check(label.is_visible_in_tree() and not label.shaded, "seed %d house %d: the name is drawn self-lit like the house number" % [seed_value, h])
			var board := label.get_parent().get_node_or_null("NameBoard") as MeshInstance3D
			t.check(board != null and board.is_in_group(WardSkin.GROUP), "seed %d house %d: the board is part of the skin" % [seed_value, h])
			if board == null:
				continue
			var box := board.mesh.get_aabb()
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			for corner in 8:
				var c := box.position + box.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1)
				var p := fixture.to_local(board.global_transform * c)
				lo = lo.min(p)
				hi = hi.max(p)
			var half := fixture.floor_bounds.size.x * 0.5
			t.check(drawn <= hi.x - lo.x, "seed %d house %d: the words (%.2f m) fit on the board (%.2f m)" % [seed_value, h, drawn, hi.x - lo.x])
			t.check(lo.y >= 2.5 and hi.y <= 2.98, "seed %d house %d: the board is over the hood and under the storey above (y %.2f to %.2f)" % [seed_value, h, lo.y, hi.y])
			t.check(lo.y >= House.OPENING_HEIGHT + 0.3, "seed %d house %d: clear of the doorway" % [seed_value, h])
			t.check(hi.z <= -House.WALL_THICKNESS * 0.5 + 0.001 and lo.z > -0.2, "seed %d house %d: on the outside face of the front wall (z %.3f to %.3f)" % [seed_value, h, lo.z, hi.z])
			t.check(lo.x >= -half and hi.x <= half, "seed %d house %d: within the front's width" % [seed_value, h])
			var at := fixture.to_local(label.global_position)
			t.check(at.z < lo.z + 0.001, "seed %d house %d: the words are in front of the board" % [seed_value, h])
			# A Label3D reads from its +Z side; out of the house is the house's -z.
			var reads_toward := label.global_transform.basis.z.normalized()
			var outward := (fixture.to_world(Vector3(0, 0, -1)) - fixture.to_world(Vector3.ZERO)).normalized()
			t.check(reads_toward.dot(outward) > 0.99, "seed %d house %d: the words face out of the house (%.2f)" % [seed_value, h, reads_toward.dot(outward)])
		view.free()

# POL4: the names a player reads on the HUD and on the boards: the possessive styles keep their apostrophe (they read as
# a typo beside "THE LIFT'S"), every style reads as plain words, and the board's words are the HUD's.
func test_house_names_read_as_words(t: T) -> void:
	var want := {"lampkeepers_cottage": "LAMPKEEPER'S COTTAGE", "weavers_terrace": "WEAVERS' TERRACE", "boarders_flat": "BOARDERS' FLAT",
		"attic_workshop": "ATTIC WORKSHOP", "underbridge_bedsits": "UNDERBRIDGE BEDSITS"}
	for style: String in want:
		t.eq(View.house_words(style), want[style], "%s reads as %s" % [style, want[style]])
	for row: Array in Layout.STYLES:
		var words := View.house_words(str(row[0]))
		t.check(not words.contains("_") and words == words.to_upper(), "%s: plain capital words (%s)" % [row[0], words])
		t.eq(WardSkin.house_words(str(row[0])), words, "%s: the board says what the HUD says" % row[0])
