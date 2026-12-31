# POL-C: a prompt for an action is never covered by a caption (client/hud.gd _subtitle_layout, prompt_band). Prompts keep
# their own band and never move for a caption; the caption keeps to the bottom band and, where it would reach up into
# the prompts, moves. Checked at every window size from the smallest (640 x 360), with every kind of prompt the HUD
# draws (the prompt and its hold bar, the call panel's line under it, the hide's line, the down lines and the heal bar)
# against the longest captions the voice can show: every recorded line, the Ward's and the Tenant's lines, each with a
# second line (the deal's reading under it, the day's three-line caption).
extends RefCounted

const T = preload("res://tests/t.gd")
const HudView = preload("res://client/hud.gd")
const AnnouncerScript = preload("res://client/announcer.gd")
const Deal = preload("res://sim/deal.gd")

const SIZES: Array[Vector2] = [Vector2(640, 360), Vector2(800, 450), Vector2(960, 540), Vector2(1280, 720), Vector2(1920, 1080)]
const PROMPTS := ["F  HIDE: WARDROBE    SHIFT+F  QUICK BUT LOUD", "HOLD F TO HELP  (2 HEALS LEFT ON THIS FLOOR)",
	"TAP F  HIDE    HOLD F  TAKE PIECE", "F  CALL", "F  PICK UP", "F  CLOSE DOOR", "HOLD F TO SLEEP", "HOLD F TO SLEEP. HANDS EMPTY BY MORNING"]

## The longest captions: the longest few lines of the manifest, the Ward's, the Tenant's, each alone and with a deal
## line or the day's two caption lines under it.
static func _captions() -> Array[String]:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voice/manifest.json"))
	var plain: Array[String] = []
	if m is Dictionary:
		for l: Dictionary in (m as Dictionary)["lines"]:
			plain.append(str(l["plain"]))
	for v: Variant in AnnouncerScript.WARD_LINES.values():
		plain.append(str(v))
	for mo: String in AnnouncerScript.TENANT_BEAT_LINES:
		for o: Array in AnnouncerScript.TENANT_BEAT_LINES[mo]:
			plain.append(str(o[1]).replace("{m}", "10"))
	for v: Variant in AnnouncerScript.TENANT_CAPTIONS.values():
		plain.append(str(v))
	plain.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var longest := plain.slice(0, 6)
	var seconds := ["", "\n" + Deal.read_line(&"express"), "\nDAY EARNED 1200 OF 1200\nBANK UNLOCKED. FLOOR QUOTA STILL NEEDED TO CALL."]
	var out: Array[String] = []
	for c: String in longest:
		for s: String in seconds:
			out.append(c + s)
	return out

## Every kind of prompt the HUD draws, set on `hud` (one set at a time).
static func _set_prompts(hud: Node, k: int, text: String) -> String:
	hud.prompt = ""
	hud.prompt_fill = -1.0
	hud.quota_line = ""
	hud.seek_note = ""
	hud.down_head = ""
	hud.down_line = ""
	hud.down_line2 = ""
	match k:
		0:
			hud.prompt = text
			return "prompt"
		1:
			hud.prompt = text
			hud.prompt_fill = 0.5
			return "prompt with its bar"
		2:
			hud.prompt = "F  CALL"
			hud.quota_line = "NOT YET: 400 OF 1160"
			return "call and its panel line"
		3:
			hud.seek_note = text
			return "hide line"
		4:
			hud.down_head = "DOWN"
			hud.down_line = "A CREWMATE CAN PULL YOU UP"
			hud.down_line2 = "BOT-1 IS PULLING YOU UP"
			return "down lines"
	return ""

func test_no_caption_covers_a_prompt_at_any_size(t: T) -> void:
	var hud: Node = HudView.new()
	var caps := _captions()
	var bad := 0
	var moved := 0
	var checked := 0
	for wh: Vector2 in SIZES:
		hud.size = wh
		for k in 5:
			for text: String in PROMPTS:
				var what := _set_prompts(hud, k, text)
				var band: Rect2 = hud.prompt_band()
				t.check(band.size.y > 0.0, "%s shows a band at %s" % [what, wh])
				for c: String in caps:
					hud.subtitle = c
					var sr: Rect2 = hud.subtitle_rect()
					checked += 1
					if sr.intersects(band) or sr.position.y < 0.0 or sr.end.y > wh.y or sr.position.x < 0.0 or sr.end.x > wh.x:
						bad += 1
						if bad <= 6:
							t.check(false, "at %dx%d the %s %s is covered by a %d-row caption %s" % [wh.x, wh.y, what, band, hud._subtitle_rows().size(), sr])
					if not bool(hud._subtitle_layout()["below"]):
						moved += 1
				if k >= 2:
					break   # the panel line, the hide line and the down lines do not depend on the prompt's words
	t.eq(bad, 0, "no caption covers a prompt (%d layouts checked)" % checked)
	t.note("%d of %d captions moved above the prompts" % [moved, checked])
	hud.free()

## Down: only the ring is in the middle, where the owner wants it; the words stand low, off whoever bends over you, and
## neither they nor a caption lie on the ring (under 720 lines a long caption has no other place).
func test_down_the_words_stand_low_and_the_ring_is_clear(t: T) -> void:
	var hud: Node = HudView.new()
	for wh: Vector2 in SIZES:
		hud.size = wh
		_set_prompts(hud, 4, "")
		hud.subtitle = ""
		var px: float = hud._scale()
		var r: float = (HudView.RING_RADIUS + HudView.RING_WIDTH) * px
		var ring := Rect2(wh * 0.5 - Vector2(r, r), Vector2(r, r) * 2.0)
		var top: float = hud._down_y(px) - 3.0 * px
		t.check(top >= ring.end.y and top >= wh.y * 0.65, "at %s the words begin at %.0f, the ring ends at %.0f" % [wh, top, ring.end.y])
		t.check(hud._down_y(px) + 26.0 * px < wh.y - 21.0 * px, "at %s the words end above the slots" % wh)
		for c: String in _captions():
			hud.subtitle = c
			t.check(wh.y < 720.0 or not hud.subtitle_rect().intersects(ring), "at %s no caption over the ring: %s" % [wh, c.left(24)])
	hud.free()

func test_the_prompt_never_moves_for_a_caption(t: T) -> void:
	var hud: Node = HudView.new()
	for wh: Vector2 in SIZES:
		hud.size = wh
		hud.prompt = "F  CALL"
		hud.quota_line = "NOT YET: 400 OF 1160"
		hud.subtitle = ""
		var band: Rect2 = hud.prompt_band()
		for c: String in _captions():
			hud.subtitle = c
			t.check(hud.prompt_band() == band, "at %s the prompts stay where they were with a caption up" % wh)
	hud.free()

func test_a_caption_with_no_prompt_keeps_its_place(t: T) -> void:
	var hud: Node = HudView.new()
	hud.size = Vector2(1280, 720)
	hud.subtitle = "Doors opening! Please collect your belongings, and anything else you find."
	var l: Dictionary = hud._subtitle_layout()
	var nat := clampf(floor(1280.0 * 0.92 / int(l["w"])), 1.0, 4.0)
	t.check(bool(l["below"]) and float(l["bottom"]) == 720.0 * 0.91 and float(l["sc"]) == nat, "no prompt: the caption at the bottom at its own size (%s)" % str(l))
	hud.free()

## The Arboretum's hide prompt (POL-A's pictures showed no prompt by a shed, a bench or a log under the caption): every
## place whose hides the rules run shows its hides' prompt, and every Arboretum hide has a name on it.
func test_every_place_with_hides_shows_their_prompt(t: T) -> void:
	const HideView = preload("res://client/hide_view.gd")
	const Run = preload("res://sim/run.gd")
	const Arboretum = preload("res://sim/arboretum.gd")
	const Hides = preload("res://sim/hides.gd")
	for sd: String in ["cap-1", "cap-2", "cap-3"]:
		var plan := Arboretum.generate_arboretum(sd, 5)
		var s := Run.RunState.new()
		s.plan = plan
		s.depth = 5
		t.check(Run.hides_here(s), "%s: the rules run its hides" % plan.place)
		t.check(HideView.HIDING_ONLY.has(String(plan.place)), "%s: so the screen shows their prompt" % plan.place)
		var hs := Hides.hides_for(plan, plan.seed)
		t.check(not hs.is_empty(), "%s %s has hides" % [plan.place, sd])
		for h in hs:
			t.check(HideView.KIND_NAMES.has(String(h.kind)), "%s: the %s hide has a name in its prompt" % [plan.place, h.kind])
