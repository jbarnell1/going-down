extends RefCounted
# NERVE3 on the screen (client/hud.gd): the arrow beside the bar and what Tab says of Nerve that comes back.
#   1. The arrow is drawn only while the bar itself shows, up or down as the host says, clear of the bar and inside the block's box.
#   2. Tab gives the wait, the limit alone, and that a friend or the lift gives more, in the room's own numbers; alone on the
#      Annex and on the Ward it promises nothing that does not happen there.
#   3. The block stays on the screen and clear of a caption, a prompt and the health bar at every size.
#   4. The wire: 14 values round trip; anything else is refused; the older 5 and 7 still read.
# Breaks proved red: see the report of NERVE3.

const T = preload("res://tests/t.gd")
const HudScript = preload("res://client/hud.gd")
const Run = preload("res://sim/run.gd")
const Settings = preload("res://sim/settings.gd")
const Protocol = preload("res://net/protocol.gd")
const Host = preload("res://net/host.gd")
const Transport = preload("res://net/transport.gd")

const SIZES: Array[Vector2] = [Vector2(640, 360), Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]

static func told(value: float, arrow := 0, tuning := {}) -> Array:
	var s := Run.create_run("nerve-view", ["A"] as Array[String])
	s.nerve_passive = true
	s = Run.with_nerve_recovery(s)
	if not tuning.is_empty():
		s = Run.with_tuning(s, tuning)
	s.nerve_readings = {"A": value}
	s.nerve_arrow = {"A": [arrow, 0.0]}
	return Run.nerve_view(s, "A")

func test_the_arrow_only_beside_a_bar_that_shows(t: T) -> void:
	var hud: Hud = HudScript.new()
	hud.size = Vector2(1280, 720)
	hud.nerve = told(47.0, 1)
	hud.plan(0)
	t.eq(hud.nerve_arrow_shown(), 1, "the bar has just come up: with its arrow")
	hud.plan(20000)
	t.eq(hud.nerve_arrow_shown(), 0, "the bar has faded: no arrow by itself")
	hud.display = true
	hud.plan(20001)
	t.eq(hud.nerve_arrow_shown(), 1, "on Tab: there")
	hud.display = false
	for arrow: int in [-1, 0, 1]:
		hud.nerve = told(12.0, arrow)
		hud.plan(40000)
		t.eq(hud.nerve_arrow_shown(), arrow, "shaken, the bar stays: %d as the host says" % arrow)
	t.check(hud.nerve_shaken(), "the longer block still says shaken")
	hud.nerve = [12.0, -3.0, -2.0, -1.0, 1.0, -15.0, 1.0]
	t.eq(hud.nerve_arrow_shown(), 0, "a room without it: none")
	t.check(hud.nerve_shaken(), "and shaken all the same")
	hud.free()

## The film of the Clinic: the bar was gone in the moment 24 became 25.
func test_the_bar_stays_two_seconds_after_shaken(t: T) -> void:
	for on: bool in [true, false]:
		var tag := "on" if on else "off"
		var block := func(v: float) -> Array: return told(v, 1) if on else told(v, 1).slice(0, 7)
		var hud: Hud = HudScript.new()
		hud.size = Vector2(1280, 720)
		hud.nerve = block.call(24.0)
		hud.plan(0)
		hud.plan(20000)
		t.eq(hud._a["nerve"], 1.0, "%s: shaken, the bar is up" % tag)
		hud.nerve = block.call(25.0)
		var words := hud.visible_lines(20000)
		t.check(not hud.nerve_shaken() and not " ".join(words).contains("SHAKEN"), "%s: at 25 the word is gone at once (%s)" % [tag, words])
		t.eq(words.has("NERVE 25/100"), on, "%s: the bar %s" % [tag, "stays" if on else "goes, as before"])
		t.eq(hud.nerve_arrow_shown(), 1 if on else 0, "%s: with its arrow" % tag)
		hud.plan(21900)
		t.eq(hud._a["nerve"], 1.0 if on else 0.0, "%s: 1.9 s later" % tag)
		if on:
			t.check(not hud.visible_lines(21900).has(HudScript.NERVE_COST), "and no hint with it")
		hud.plan(23100)
		t.eq(hud._a["nerve"], 0.0, "%s: after two seconds and the fade it is gone" % tag)
		# 25 again, and back under it within the two seconds.
		hud.nerve = block.call(24.0)
		hud.plan(40000)
		t.check(hud.nerve_hint() == HudScript.NERVE_COST, "%s: shaken anew: the hint" % tag)
		hud.plan(47000)
		t.eq(hud.nerve_hint(), "", "%s: which goes after its time" % tag)
		hud.nerve = block.call(25.0)
		hud.plan(47100)
		hud.nerve = block.call(24.9)
		var back := hud.visible_lines(48000)
		t.check(hud.nerve_shaken() and back.has("NERVE 24/100  SHAKEN"), "%s: under it again: the word is back at once (%s)" % [tag, back])
		t.eq(hud.nerve_hint(), "" if on else HudScript.NERVE_COST, "%s: the hint %s" % [tag, "does not come a second time" if on else "comes again, as before"])
		hud.plan(60000)
		t.eq(hud._a["nerve"], 1.0, "%s: and the bar stays while it lasts" % tag)
		hud.free()

func test_the_arrow_is_beside_the_bar_and_points_its_way(t: T) -> void:
	for sz in SIZES:
		var hud: Hud = HudScript.new()
		hud.size = sz
		hud.nerve = told(12.0, 1)
		hud.plan(0)
		var px := hud._scale()
		var box := hud.nerve_box(px)
		var at := box.position + Vector2(3, 2) * px
		var bar := Rect2(at + Vector2(0, 9) * px, Vector2(80, 3) * px)
		var up := hud.nerve_arrow_rows(at, px, 1)
		var down := hud.nerve_arrow_rows(at, px, -1)
		for r in up + down:
			t.check(box.encloses(r) and not r.intersects(bar), "%s: %s is in the block and off the bar" % [sz, r])
		t.check(up[0].size.x < up[3].size.x and up[0].position.y < up[3].position.y, "%s: up has its point on top" % sz)
		t.check(down[0].size.x > down[3].size.x, "%s: down has it below" % sz)
		hud.free()

func test_tab_says_how_it_comes_back_in_the_rooms_numbers(t: T) -> void:
	var hud: Hud = HudScript.new()
	hud.size = Vector2(1280, 720)
	hud.nerve = told(47.0)
	t.eq(hud.nerve_drawn_lines(), PackedStringArray(["NERVE 47/100"]), "without Tab the level only")
	hud.display = true
	t.eq(hud.nerve_drawn_lines(), PackedStringArray(["NERVE 47/100", "DARK -3/S RESIDENT -2/S APART -1/S SEE CATCH -15",
		"ALONE: 5 S CLEAR, MAX 60  BOARDING +5/S", "STAND STILL +1.5/S  SLOW IN LIGHT +0.5/S", "STILL BY A FRIEND +3/S, IN DANGER +1/S",
		"UNDER 25: SHORT SPRINT, SLOW SEARCH"]), "Tab with a friend about")
	hud.nerve_crew = false
	t.check(" ".join(hud.nerve_drawn_lines()).contains("STILL BY A FRIEND +3/S, IN DANGER +1/S"), "the only friend is down: resting by them counts, so it is said")
	hud.nerve_friend = false
	t.check(not " ".join(hud.nerve_drawn_lines()).contains("FRIEND"), "nobody there: no word of a friend")
	hud.nerve_alone = false
	var annex := " ".join(hud.nerve_drawn_lines())
	t.check(not annex.contains("ALONE:") and not annex.contains("SLOW IN LIGHT") and annex.contains("LIFT BOARDING +5/S"), "the Annex promises nothing alone but the lift: %s" % annex)
	hud.nerve_returns = false
	hud.nerve_crew = true
	hud.nerve_friend = true
	t.eq(hud.nerve_lines(), PackedStringArray(["NERVE 47/100", "DARK -3/S  RESIDENT -2/S", "APART -1/S  WITH CREW +1/S", "SEE A CATCH -15"]), "the Ward says what it said")
	hud.nerve_returns = true
	hud.nerve_alone = true
	hud.nerve = told(47.0, 0, {&"nerve.clear": 7.5, &"nerve.cap": 45.0, &"nerve.crew": 2.25})
	var tuned := " ".join(hud.nerve_drawn_lines())
	t.check(tuned.contains("ALONE: 7.5 S CLEAR, MAX 45") and tuned.contains("BY A FRIEND +2.25/S"), "the host's own numbers: %s" % tuned)
	hud.free()
	var src := FileAccess.get_file_as_string("res://client/main.gd")
	t.check(src.contains("hud.nerve_returns = not _on_native_ward()") and src.contains("hud.nerve_alone = not nerve_place in [Places.ANNEX, Places.ANNEX2]"), "the game says which floor it is")
	t.check(src.contains("hud.nerve_friend = crew_up or ") and src.contains("== \"down\")"), "and who is there to rest by")

func test_the_block_stays_on_the_screen_and_clear(t: T) -> void:
	# The longest numbers a host can set still fit the smallest screen.
	var wide: Hud = HudScript.new()
	wide.size = SIZES[0]
	wide.display = true
	wide.nerve = told(47.0, 1, {&"nerve.clear": 29.5, &"nerve.rest": 9.75, &"nerve.walk": 9.75, &"nerve.cap": 100.0, &"nerve.crew": 19.75, &"nerve.board": 19.75})
	wide.plan(0)
	t.check(Rect2(Vector2.ZERO, wide.size).encloses(wide.nerve_box(wide._scale())), "the longest numbers fit (%s)" % wide.nerve_box(wide._scale()))
	wide.free()
	for sz in SIZES:
		for value: float in [12.0, 47.0]:
			for health: float in [-1.0, 60.0]:
				for tab: bool in [false, true]:
					var hud: Hud = HudScript.new()
					hud.size = sz
					hud.nerve = told(value, 1)
					hud.health = health
					hud.display = tab
					hud.plan(0)
					var px := hud._scale()
					var tag := "%s, %.0f, health %.0f, Tab %s" % [sz, value, health, tab]
					t.check(Rect2(Vector2.ZERO, sz).encloses(hud.nerve_box(px)), "%s: on the screen (%s)" % [tag, hud.nerve_box(px)])
					hud.prompt = "HOLD F  TAKE THE MISSING PIECE"
					hud.subtitle = "WELCOME ABOARD! EVERY FLOOR YOU VISIT BRINGS YOUR FREEDOM A LITTLE CLOSER. STATISTICALLY."
					var box := hud.nerve_box(px)
					var pw := PixelFont.width(hud.prompt) * px
					var pr := Rect2((sz.x - pw) * 0.5, hud._prompt_y(px) - 3.0 * px, pw, 16.0 * px)
					t.check(Rect2(Vector2.ZERO, sz).encloses(box), "%s: with a caption and a prompt still on it (%s)" % [tag, box])
					# (The short block over a health bar at 640 x 360 gives way to the prompt and then meets the caption, with and
					# without this: ours is clear wherever that one is.)
					hud.nerve = told(value, 1).slice(0, 7)
					var old := hud.nerve_box(px)
					hud.nerve = told(value, 1)
					if not old.intersects(hud.subtitle_rect()) and not old.intersects(pr):
						t.check(not box.intersects(hud.subtitle_rect()) and not box.intersects(pr), "%s: clear of both (%s, %s, %s)" % [tag, box, hud.subtitle_rect(), pr])
					elif tab:
						t.check(false, "%s: on Tab today's block is clear" % tag)
					for l in hud.nerve_drawn_lines():
						t.check((PixelFont.width(l) + 6) * px <= box.size.x + 0.01, "%s: \"%s\" is inside" % [tag, l])
						for ch in l:
							t.check(PixelFont.known(ch) or PixelFont.known(ch.to_upper()), "\"%s\" can be drawn" % ch)
					hud.free()

func test_the_wire_takes_it_and_nothing_else(t: T) -> void:
	var s := Run.create_run("nerve-wire", ["A"] as Array[String])
	var net := Transport.MemoryNetwork.new("nerve-wire")
	var host := Host.new(Transport.MemoryTransport.new(net, "host"), "nerve-wire", ["A"] as Array[String], 0.0)
	host.state = s
	var send := func(block: Array) -> Variant:
		var w := host.world()
		w["nerve"] = block
		return Protocol.decode(Protocol.encode({"type": "welcome", "you": "A", "seed": "nerve-wire", "playing": true, "evFrom": 1, "world": w}))
	for arrow: int in [-1, 0, 1]:
		var block := told(72.125, arrow)
		var got: Variant = send.call(block)
		if t.check(got != null, "taken"):
			t.eq(got.world.nerve, block, "the arrow %d and the numbers survive" % arrow)
	var seven := told(20.0).slice(0, 7)
	t.eq(send.call(seven).world.nerve, seven, "a room without it")
	t.eq(send.call(seven.slice(0, 5)).world.nerve.size(), 5, "and the oldest")
	for bad: Array in [told(20.0).slice(0, 13), told(20.0).slice(0, 8), told(20.0) + [1.0]]:
		t.check(send.call(bad) == null, "%d values are refused" % bad.size())
	var far := told(20.0)
	far[7] = 2.0
	t.check(send.call(far) == null, "an arrow that is none is refused")
	far = told(20.0)
	far[9] = -1.0
	t.check(send.call(far) == null, "a gain below nothing is refused")
