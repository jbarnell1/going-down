extends RefCounted
## PN1 (owner, 11 Dec: a note opened again was cut off, unlike when it was found in the drawer):
##   1. every note, page and Annex sticky in the data fits its card, with the line under it, at 960x540, 1280x720 and
##      1920x1080;
##   2. while the notes read tonight or a note opened from them is up, the Esc menu is not drawn (its opaque card is on
##      a layer above the HUD, where the reader draws), as for the host's panel and the brightness card;
##   3. Esc puts the note or the list down; opened from the menu, the menu is back.

const T = preload("res://tests/t.gd")
const NoteReader = preload("res://client/note_reader.gd")
const EscMenu = preload("res://client/esc_menu.gd")
const Findables = preload("res://sim/findables.gd")

const SIZES: Array[Vector2] = [Vector2(960, 540), Vector2(1280, 720), Vector2(1920, 1080)]

static func _every_note() -> Array[String]:
	var ids: Array[String] = []
	for key: String in ["poems", "pages"]:
		for e: Dictionary in Findables.data().get(key, []):
			ids.append(str(e["id"]))
	return ids

func test_every_note_fits_its_card(t: T) -> void:
	var ids := _every_note()
	t.check(ids.size() >= 20, "the data has its notes and pages (%d)" % ids.size())
	for sz in SIZES:
		var screen := Rect2(Vector2.ZERO, sz)
		var worst := 0.0
		for id in ids:
			var g := NoteReader.card_layout(sz, id)
			t.check(not (g["lines"] as PackedStringArray).is_empty(), "%s has lines" % id)
			var r := NoteReader.card_rect(sz, id)
			worst = maxf(worst, r.end.y)
			t.check(screen.encloses(r), "%s: %s's card and its foot line %s are on the screen" % [sz, id, r])
			var card: Rect2 = g["card"]
			var px: float = g["px"]
			var rows := (g["lines"] as PackedStringArray).size() + (g["attribution"] as PackedStringArray).size()
			t.check(card.size.y >= (rows * 11 + 26) * px - 0.01, "%s: %s's card is tall enough for all %d rows" % [sz, id, rows])
			for l in g["lines"] as PackedStringArray:
				t.check((8 + PixelFont.width(l)) * px <= card.size.x, "%s: %s's line \"%s\" is inside the paper" % [sz, id, l])
		t.note("%s: the lowest foot line ends at %.0f of %.0f" % [sz, worst, sz.y])
	# The Annex's stickies, filled with a long name and number.
	var notes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/annex_notes.json"))
	for tpl: Dictionary in notes.get("templates", []):
		var text := str(tpl["text"])
		for slot: String in (tpl.get("slots", {}) as Dictionary).keys():
			text = text.replace("{%s}" % slot, "WWWWWWWWWWWW" if slot != "n" else "999")
		for sz in SIZES:
			var r := NoteReader.card_rect(sz, "annex-%d" % int(tpl["id"]), text)
			t.check(Rect2(Vector2.ZERO, sz).encloses(r), "%s: sticky %d fits (%s)" % [sz, int(tpl["id"]), r])

func test_the_menu_is_not_drawn_while_the_reader_is_open(t: T) -> void:
	var nr: Control = NoteReader.new()
	t.check(not nr.is_open(), "nothing up at first")
	nr.list_on = true
	t.check(nr.is_open(), "the list counts as open")
	t.check(not EscMenu.drawn_over(true, false, nr.is_open()), "the list up: the menu is not drawn")
	nr.list_on = false
	nr.open("P2")
	t.check(nr.is_open() and not EscMenu.drawn_over(true, false, nr.is_open()), "a note up: the menu is not drawn")
	nr.close()
	t.check(EscMenu.drawn_over(true, false, nr.is_open()), "the note put down: the menu is drawn again")
	nr.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("var reading := note_reader != null and note_reader.is_open()"), "main.gd asks the reader")
	t.check(src.contains("bright_card.is_open() or (mic != null and mic.calib_open) or reading)"), "main.gd hides the menu while reading")
	t.check(src.contains("not bright_card.is_open() and not reading:\n\t\tesc_menu.open_menu()"), "the menu keeps its page while hidden for a note")

func test_escape_puts_the_note_down(t: T) -> void:
	var nr: Control = NoteReader.new()
	t.check(not nr.escape(), "nothing up: Esc is not the reader's")
	nr.open("A1")
	t.check(nr.escape() and not nr.is_open(), "a note up: Esc puts it down")
	nr.list_on = true
	t.check(nr.escape() and not nr.is_open(), "the list up: Esc closes it")
	nr.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	var at := src.find("if k.physical_keycode == KEY_ESCAPE and note_reader.escape() and hud.menu_on:")
	t.check(at > 0, "main.gd: Esc goes to the reader first, and stops there when the menu is up")
	t.check(at < src.find("if k.physical_keycode == KEY_ESCAPE:\n\t\t\tInput.mouse_mode = Input.MOUSE_MODE_VISIBLE"), "before the Esc that opens the menu")
