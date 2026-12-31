# The ride-up reel's closing line on day 1 states the run's real numbers: how many went down and how many came
# up. A solo wipe sends the car up empty ("ONE WENT DOWN. NONE CAME UP."); a full crew home reads as it always did.
# Client text only (client/night_reel_view.gd, sim/night_reels.gd). No recorded voice says this line.
extends RefCounted

const T = preload("res://tests/t.gd")
const Reels = preload("res://sim/night_reels.gd")
const ReelView = preload("res://client/night_reel_view.gd")
const Hud = preload("res://client/hud.gd")
const LiftLook = preload("res://tests/test_lift_look.gd")

static func _row(id: String, status: String, aboard: bool, active: bool = true) -> Dictionary:
	return {"id": id, "status": status, "aboard": aboard, "active": active}

## The caption on the reel's last shot for `players`.
static func _closing(players: Array) -> String:
	var reel := {"day": 1, "started": 0.0, "crew": players.size(), "votes": [], "skipped": false}
	var view := ReelView.new()
	view.present(ReelView.with_counts(reel, players), 1000.0, "p1", null)
	var line := view.caption()
	view.free()
	return line

func test_solo_wipe(t: T) -> void:
	t.eq(_closing([_row("p1", "out", false)]), "CREW 7. DAY 1. ONE WENT DOWN. NONE CAME UP.", "a solo wipe: one down, none up")

func test_four_of_four(t: T) -> void:
	var all: Array = []
	for i in 4:
		all.append(_row("p%d" % i, "ok", true))
	t.eq(_closing(all), "CREW 7. DAY 1. FOUR WENT DOWN. FOUR CAME UP.", "four of four reads as before")
	t.eq(Reels.SHOTS[0][-1][2], "CREW 7. DAY 1. FOUR WENT DOWN. FOUR CAME UP.", "the stored line is unchanged")

func test_three_of_four(t: T) -> void:
	var rows := [_row("p0", "ok", true), _row("p1", "ok", true), _row("p2", "ok", true), _row("p3", "out", false)]
	t.eq(_closing(rows), "CREW 7. DAY 1. FOUR WENT DOWN. THREE CAME UP.", "three of four")

func test_watchers_and_words(t: T) -> void:
	var rows := [_row("p0", "ok", true), _row("w", "ok", false, false)]
	t.eq(_closing(rows), "CREW 7. DAY 1. ONE WENT DOWN. ONE CAME UP.", "a watcher did not go down")
	t.eq(Reels.day_one_line(8, 8), "CREW 7. DAY 1. EIGHT WENT DOWN. EIGHT CAME UP.", "eight")

## Under the picture the last line stands whole from its first beat, while the monitor types it out; the other shots say the
## same in both. It fits at the smallest window and at 1280 x 720, clear of the skip line, on a backing that hides the
## terminal behind it. Breaks: subtitle() returning caption(); 0.45 for subtitle_solid; `subtitle_solid = true` out of main.gd.
func test_the_caption_stands_whole_on_a_solid_backing(t: T) -> void:
	for day: int in [1, 2, 3]:
		var shots: Array = Reels.SHOTS[day - 1]
		var at := 0.0
		var view := ReelView.new()
		var reel := {"day": day, "started": 0.0, "crew": 4, "went": 4, "came": 4, "votes": [], "skipped": false}
		for k: int in shots.size():
			view.present(reel, at + 0.05, "p1", null)
			t.eq(view.subtitle(), str(shots[k][2]), "day %d shot %d: whole at once" % [day, k])
			if k == shots.size() - 1:
				t.check(view.caption().length() < 5, "day %d: the monitor still types it (%d letters)" % [day, view.caption().length()])
			else:
				t.eq(view.caption(), view.subtitle(), "day %d shot %d: the same on the monitor" % [day, k])
			for at_size: Vector2 in [Vector2(640, 360), Vector2(1280, 720)]:
				var hud := Hud.new()
				hud.size = at_size
				hud.subtitle = view.subtitle()
				hud.skip_line = view.status_text
				var box := hud.subtitle_rect()
				t.check(Rect2(Vector2.ZERO, at_size).encloses(box), "day %d shot %d at %s: on the screen" % [day, k, at_size])
				t.check(not box.intersects(hud.skip_rect()), "day %d shot %d at %s: clear of the skip line" % [day, k, at_size])
				hud.free()
			at += float(shots[k][0])
		view.free()
	var glass := Hud.new()
	t.eq(glass.subtitle_backing(), Color(0, 0, 0, 0.45), "every other caption keeps its backing")
	glass.subtitle_solid = true
	t.eq(glass.subtitle_backing().a, 1.0, "the film's is solid")
	glass.free()
	var hud_src := FileAccess.get_file_as_string("res://client/hud.gd").replace("\r", "")
	t.check(hud_src.contains("Vector2(w, h) * sc), subtitle_backing())"), "and it is the one that is drawn")
	var src := FileAccess.get_file_as_string("res://client/main.gd").replace("\r", "")
	var off := src.find("hud.subtitle_solid = false")
	var reel_at := src.find("hud.subtitle = view.subtitle()")
	var on := src.find("hud.subtitle_solid = true")
	t.check(off > 0 and off < reel_at and reel_at < on and on - reel_at < 700, "set anew every frame, solid only with a film")

## The day board under the film stands dark while it runs, whatever is put on it meanwhile, and reads as before (the newest
## rows) after its end, a skip, or a ride cut short. Breaks: `_set_day_dark(active)` out of lift.gd show_reel; its `if day_dark`.
func test_the_board_under_the_film_goes_dark_and_comes_back(t: T) -> void:
	var lift := LiftLook._game_car()
	var rows := PackedStringArray(["DAY EARNED 10 OF 600", "BANK LOCKED", "A LONG THIRD ROW THAT WANDERS ACROSS THE BOARD FOR AS LONG AS IT LIKES"])
	var after := PackedStringArray(["DAY EARNED 600 OF 600", "BANK OPEN"])
	lift.show_day(after)
	var lit_after := lift._day_img.get_data()
	lift.show_day(rows)
	var lit := lift._day_img.get_data()
	var none := Image.create(lift._day_img.get_width(), lift._day_img.get_height(), false, Image.FORMAT_RGB8)
	none.fill(lift.MON_BG)
	var dark := none.get_data()
	t.check(lit != dark and lit_after != lit, "both boards say something")
	var reel := {"day": 2, "started": 10.0, "crew": 1, "votes": [], "skipped": false}
	var skipped := reel.duplicate()
	skipped["skipped"] = true
	for how: Array in [["its end", null], ["a skip", skipped], ["a ride cut short", null]]:
		lift.show_reel(null, 9.0, "p1", null)
		lift.show_day(rows)
		t.check(lift._day_img.get_data() != dark, "%s: lit before the film" % how[0])
		lift.show_reel(reel, 11.0, "p1", null)
		t.check(lift._day_img.get_data() == dark, "%s: dark with the film" % how[0])
		for _k in 40:
			lift.update(0.1)
			lift.show_reel(reel, 12.0, "p1", null)
		t.check(lift._day_img.get_data() == dark, "%s: a wandering row does not light it" % how[0])
		lift.show_day(after)
		t.check(lift._day_img.get_data() == dark, "%s: nor do new rows" % how[0])
		lift.show_reel(how[1], 13.0, "p1", null)
		t.check(lift._day_img.get_data() == lit_after, "%s: then the newest rows stand there" % how[0])
	lift.free()
