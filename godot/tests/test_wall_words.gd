extends RefCounted
## TX1: the walls stay quiet. Every place is built as the game draws it (near and far, two seeds; the Prison with and
## without its Recreation Room; the lift's kiosk), every word painted, printed, cut out or stencilled in it is read back
## (tests/wall_words.gd), and only what is on the short lists below may be there, at most so many times. The dangers'
## notices are short and say what they say, or are pictures; and no word anywhere tells how a resident works, but for
## the odds the Playroom prints before one hides.
## To put a new word on a wall, it has to be added here, in the open.

const T = preload("res://tests/t.gd")
const WallWords = preload("res://tests/wall_words.gd")
const PlanDump = preload("res://client/plan_dump.gd")
const Run = preload("res://sim/run.gd")
const Clinic = preload("res://sim/clinic.gd")
const Annex = preload("res://sim/annex.gd")
const Playroom = preload("res://sim/playroom.gd")
const Arboretum = preload("res://sim/arboretum.gd")
const Station = preload("res://sim/station.gd")
const PrisonView = preload("res://client/prison_view.gd")
const WardFloor = preload("res://client/ward/floor.gd")
const TerminalKiosk = preload("res://client/terminal_kiosk.gd")
const PixelFont = preload("res://client/pixel_font.gd")

const SEEDS: Array[String] = ["alpha", "beta"]

## What may be written in each place: a text, or the start of one ending in * -> how many of them at most. Bare numbers
## (doors, cells, houses) are not words and are not counted.
const ALLOWED := {
	# The hanging number of each ward, a face each way.
	"clinic": {"WARD *": 24},
	# The junctions' boards: the building's own directions.
	"annex": {"LIFT": 130, "EXIT": 200},
	# The odds over each hiding place; one slogan, one notice and the exits.
	"playroom": {"HIDING PLACES HERE *": 200, "EXIT": 4, "SOCKS MUST BE WORN": 1, "PLAY NICELY": 1},
	"arboretum": {},
	# The plate beside each door out of the hall, and the fuse's.
	"reactor": {"STORES": 3, "LOCKERS": 2, "SHIFT OFFICE": 2, "PUMP ROOM": 2, "CABLE CRAWL": 1, "CONTROL GALLERY": 1, "SWITCH ROOM": 1,
		"SERVICE FUSE": 1},
	# The houses' names.
	"ward": {"ATTIC WORKSHOP": 1, "BANK": 1, "BOARDERS' FLAT": 1, "DOWN": 1, "HOIST ROWHOUSE": 1, "LAMPKEEPER'S COTTAGE": 1,
		"LAUNDRY MAISONETTE": 1, "PARLOUR COTTAGE": 1, "UNDERBRIDGE BEDSITS": 1, "WEAVERS' TERRACE": 1},
	# What each counter and board is.
	"prison": {"BANK": 1, "SHOP": 1, "SKILLS": 1, "REPORT": 1, "TODAY": 1, "YOUR FACE": 1, "REMISSION TABLE": 1, "CLOSED TONIGHT": 4},
	"prison with the Recreation Room": {"BANK": 1, "SHOP": 1, "SKILLS": 1, "REPORT": 1, "TODAY": 1, "YOUR FACE": 1, "REMISSION TABLE": 1,
		"CLOSED TONIGHT": 4, "REC ROOM": 2},
	"the lift's kiosk": {"SELF ASSESSMENT": 1},
}

## Words that would tell how a resident works.
const TELLS: Array[String] = ["LOOK", "LOOKS", "LOOKING", "WATCH", "WATCHING", "SEE", "SEEN", "EYE", "EYES", "STARE", "BLINK", "SIGHT", "QUIET",
	"QUIETLY", "HUSH", "HEAR", "HEARS", "HEARD", "NOISE", "SOUND", "SILENCE", "RUN", "RUNNING", "HIDE", "HIDING", "COUNT", "COUNTS", "LISTEN",
	"BEHIND", "TURN", "MOVE", "MOVES", "DARK", "FOLLOW", "FOLLOWS"]
## The one exception: chances are printed before they are taken.
const ODDS := "HIDING PLACES HERE *"

static func _level(fp: Variant) -> Node:
	var lv := Level.new()
	lv.build(PlanDump.dump(fp, Run.car_geometry(fp)), fp.seed, fp)
	return lv

static func _prison(rec: bool) -> Node:
	var lv := Level.new()
	lv.build(PrisonView.plain_plan(rec), "prison")
	return lv

static func _fits(text: String, pattern: String) -> bool:
	return text.begins_with(pattern.trim_suffix("*")) if pattern.ends_with("*") else text == pattern

## Whether `text` holds a word that tells how a resident works.
static func _tells(text: String) -> bool:
	for w in text.to_upper().replace(".", " ").replace(",", " ").split(" ", false):
		if w in TELLS:
			return true
	return false

## What is wrong with the writing under `root` in `place`: a line for each text that may not be there, or not so often.
static func _wrong(root: Node, place: String) -> PackedStringArray:
	var allowed: Dictionary = ALLOWED[place]
	var count := {}
	var strange := {}
	for p in WallWords.pieces(root):
		var text := str(p.text)
		if WallWords.words_of(text).is_empty():
			continue
		var pattern := ""
		for a: String in allowed:
			if _fits(text, a):
				pattern = a
		if pattern == "":
			strange[text] = int(strange.get(text, 0)) + 1
		else:
			count[pattern] = int(count.get(pattern, 0)) + 1
			if pattern != ODDS and _tells(text):
				strange[text] = int(strange.get(text, 0)) + 1
	var out := PackedStringArray()
	for text: String in strange:
		out.append("%s (%d times)" % [text, strange[text]])
	for a: String in count:
		if int(count[a]) > int(allowed[a]):
			out.append("%s %d times, at most %d" % [a, count[a], allowed[a]])
	return out

static func _check(t: T, place: String, name: String, root: Node) -> void:
	var wrong := _wrong(root, place)
	t.check(wrong.is_empty(), "%s: on its walls: %s" % [name, "; ".join(wrong.slice(0, 6))])
	var words := 0
	var seen := WallWords.pieces(root)
	for p in seen:
		words += WallWords.words_of(str(p.text)).size()
	t.note("%s: %d pieces of writing, %d words" % [name, seen.size(), words])
	t.check((ALLOWED[place] as Dictionary).is_empty() or words > 0, "%s: what may be there is read (%d words)" % [name, words])
	root.free()

func test_the_clinic(t: T) -> void:
	for sd: String in (SEEDS.slice(0, 1) if t.quick else SEEDS):
		for depth: int in [1, 8]:
			_check(t, "clinic", "the Clinic %s/%d" % [sd, depth], _level(Clinic.generate_clinic(sd, depth)))
			_check(t, "clinic", "the Clinic's second layout %s/%d" % [sd, depth], _level(Clinic.generate_clinic(sd, depth, 0, 0, Clinic.SPINE)))

func test_the_annex(t: T) -> void:
	for sd: String in (SEEDS.slice(0, 1) if t.quick else SEEDS):
		for depth: int in [3, 10]:
			_check(t, "annex", "the Annex %s/%d" % [sd, depth], _level(Annex.generate_annex(sd, depth)))

func test_the_playroom(t: T) -> void:
	for sd: String in (SEEDS.slice(0, 1) if t.quick else SEEDS):
		for depth: int in [4, 11]:
			_check(t, "playroom", "the Playroom %s/%d" % [sd, depth], _level(Playroom.generate_playroom(sd, depth)))

func test_the_arboretum(t: T) -> void:
	for sd: String in (SEEDS.slice(0, 1) if t.quick else SEEDS):
		for depth: int in [5, 12]:
			_check(t, "arboretum", "the Arboretum %s/%d" % [sd, depth], _level(Arboretum.generate_arboretum(sd, depth)))

func test_the_reactor(t: T) -> void:
	for sd: String in (SEEDS.slice(0, 1) if t.quick else SEEDS):
		for depth: int in [7, 14]:
			_check(t, "reactor", "the Reactor %s/%d" % [sd, depth], _level(Station.generate_station(sd, depth)))

func test_the_ward(t: T) -> void:
	for sd: String in (SEEDS.slice(0, 1) if t.quick else SEEDS):
		var w := WardFloor.new()
		w.setup(hash(sd) & 0x7fffffff, ResourceLoader.exists(WardFloor.View.RIGGER_PATH), 0, [])
		# It builds itself once it is in the tree.
		(Engine.get_main_loop() as SceneTree).root.add_child(w)
		_check(t, "ward", "the Ward %s" % sd, w)

func test_the_prison_and_the_kiosk(t: T) -> void:
	_check(t, "prison", "the Prison", _prison(false))
	_check(t, "prison with the Recreation Room", "the Prison with the Recreation Room", _prison(true))
	var ki := TerminalKiosk.new()
	ki.build()
	# Its glass is redrawn in place, which the headless engine does not hand back from the texture: read the picture.
	t.eq(WallWords.read(ki._screen_img), "", "with nothing to offer the kiosk's glass says nothing")
	_check(t, "the lift's kiosk", "the kiosk with nothing to offer", ki)

## The dangers that still say something say it in a few large words, and nothing else.
func test_the_dangers_notices_are_short(t: T) -> void:
	var Failing := load("res://client/dangers/failing_lights_view.gd") as GDScript
	var Badge := load("res://client/dangers/badge_doors_view.gd") as GDScript
	var Toys := load("res://client/dangers/waking_toys_view.gd") as GDScript
	var Gusts := load("res://client/dangers/gusts_view.gd") as GDScript
	var Roost := load("res://client/dangers/roost_view.gd") as GDScript
	var said := {
		"the failing lights": WallWords.read(Failing.call(&"notice_image")),
		"the badge doors": WallWords.read((Badge.call(&"notice_tex") as Texture2D).get_image()),
		"the sleeping toys": WallWords.read((Toys.call(&"note_texture") as Texture2D).get_image()),
		"the gusts": str(Gusts.get_script_constant_map()["SIGN_TEXT"]).replace("\n", " "),
		"the roost": WallWords.read(Roost.call(&"sleeping_bird")),
	}
	t.eq(said, {"the failing lights": "DO NOT DWELL HERE", "the badge doors": "ONE AT A TIME", "the sleeping toys": "PLEASE TIPTOE",
		"the gusts": "IN A DRAUGHT, STAND STILL OR STOOP.", "the roost": ""}, "what the dangers' signs say")
	for name: String in said:
		t.check(not _tells(str(said[name])), "%s: the sign tells nothing of a resident (%s)" % [name, said[name]])

## The reader reads: words in a picture at each size, on a mesh as often as it is shown, on a label and in a view's
## list; and a word nobody listed is caught.
func test_a_new_word_would_be_caught(t: T) -> void:
	for scale: Vector2i in WallWords.SCALES:
		var img := Image.create(120 * scale.x, 24 * scale.y, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.9, 0.9, 0.8))
		PixelFont.blit(img, "KEEP LEFT", Vector2i(5, 3), Color(0.1, 0.1, 0.1), scale)
		t.eq(WallWords.read(img), "KEEP LEFT", "read at %s" % str(scale))
	var lv := _level(Arboretum.generate_arboretum("alpha", 5))
	t.eq(_wrong(lv, "arboretum").size(), 0, "nothing is written in the Arboretum")
	var sheet := Image.create(80, 16, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)
	PixelFont.blit(sheet, "KEEP LEFT", Vector2i(5, 4), Color.BLACK)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = QuadMesh.new()
		mi.material_override = Level.prop_material(Color.WHITE, ImageTexture.create_from_image(sheet))
		lv.add_child(mi)
	var label := Label3D.new()
	label.text = "MIND\nYOUR HEAD"
	lv.add_child(label)
	t.eq(Array(_wrong(lv, "arboretum")), ["KEEP LEFT (2 times)", "MIND YOUR HEAD (1 times)"], "two sheets and a label hung there are caught")
	lv.free()
	t.check(_tells("Please be QUIET.") and not _tells("PLEASE TIPTOE."), "a word that tells is known")
