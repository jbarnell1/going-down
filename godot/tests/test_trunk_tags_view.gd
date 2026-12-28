# RT1 on screen: a tagged trunk's gauge, hammer and tag, the old crew's paint (client/dangers/trunk_tags_view.gd) and the job's words
# (client/job_view.gd, client/quota_view.gd). The rules are tests/prop_trunk_tags.gd's.
extends RefCounted

const T = preload("res://tests/t.gd")
const Rules = preload("res://sim/dangers/trunk_tags.gd")
const Blazes = preload("res://sim/blazes.gd")
const Assignment = preload("res://sim/assignment.gd")
const View = preload("res://client/dangers/trunk_tags_view.gd")
const DangersView = preload("res://client/dangers/dangers_view.gd")
const Dangers = preload("res://sim/dangers.gd")
const JobView = preload("res://client/job_view.gd")
const QuotaView = preload("res://client/quota_view.gd")
const Hud = preload("res://client/hud.gd")
const Protocol = preload("res://net/protocol.gd")
const GameScene = preload("res://main.tscn")
const Session = preload("res://net/session.gd")
const Places = preload("res://sim/places.gd")
const Move = preload("res://sim/move.gd")
const LocalRoom = preload("res://net/local_room.gd")
const Frames = preload("res://tests/test_main_frames.gd")
const Prop = preload("res://tests/prop_trunk_tags.gd")

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

static func _rec(number: int, state := "quiet", swing := Rules.NONE, since := 0.0) -> Dictionary:
	return {"id": number, "kind": "trunk_tags", "x": 10.0 + 20.0 * number, "y": 0.0, "z": 20.0, "level": 0, "yaw": 0.0, "state": state, "since": since, "n": [number, swing]}

static func _base(recs: Array, ht := 0.0, ctx := {}) -> DangersView:
	var v := DangersView.new()
	_tree().root.add_child(v)
	v.setup(ctx)
	v.me = "a"
	v.update({"r": recs}, ht, null, 0.0)
	return v

static func _prompt(b: DangersView, recs: Array, i: int, ht: float, back := 1.0) -> Array:
	var at := Rules.point_of(recs[i], Rules.GAUGE)
	var eye := Vector3(at.x, 1.65, at.z + back)
	var d := at - eye
	b.look = {"at": eye, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "level": 0}
	b.update({"r": recs}, ht, null, 0.0)
	return [b.press_prompt, b.press]

static func _view(b: DangersView, id: int) -> View:
	return (b.get("_views") as Dictionary)[id]

func test_the_words_at_a_trunk(t: T) -> void:
	for row: Array in [["quiet", Rules.NONE, View.STRIKE], ["struck", Rules.NONE, View.WAIT], ["read", 30, View.HANG], ["read", 88, View.HANG]]:
		var recs := [_rec(1), _rec(2, row[0], row[1]), _rec(3)]
		var b := _base(recs, 20.0)
		t.eq(_prompt(b, recs, 1, 20.0), [row[2], Rules.FIRST + 1], "%s: what stands there, whatever its needle showed" % row[0])
		t.eq(_prompt(b, recs, 1, 20.0, 2.4)[0], "", "nothing from farther off")
		b.free()
	var over := [_rec(1), _rec(2, "read", 30), _rec(3, "hung", 88)]
	var b2 := _base(over, 20.0)
	t.eq([_prompt(b2, over, 0, 20.0)[0], _prompt(b2, over, 1, 20.0)[0], _prompt(b2, over, 2, 20.0)[0]], ["", "", ""], "nothing any more once the tag hangs")
	b2.free()

func test_the_needle_and_the_pointer(t: T) -> void:
	t.check(View.turn_of(0.0) > View.turn_of(Rules.SOUND.y) and View.turn_of(Rules.SOUND.y) > View.turn_of(Rules.MARKED) and View.turn_of(Rules.MARKED) > View.turn_of(Rules.HOLLOW.x), "from the left to the right")
	for swing: int in [Rules.SOUND.x, Rules.SOUND.y, Rules.HOLLOW.x, Rules.HOLLOW.y]:
		var recs := [_rec(1, "read", swing, 100.0), _rec(2, "struck", Rules.NONE, 100.0), _rec(3)]
		var b := _base(recs, 100.0)
		var most := 0.0
		for k in 60:
			b.update({"r": recs}, 100.0 + k * 0.05, null, 0.05)
			most = maxf(most, _view(b, 1).needle_at)
		t.check(absf(most - swing) < 2.0 and _view(b, 1).needle_at == 0.0, "%d: the needle goes there and falls back (%.1f)" % [swing, most])
		t.eq(_view(b, 1).pointer_at, float(swing), "%d: the pointer stays where it was pushed" % swing)
		t.check(is_equal_approx(_view(b, 1).pointer.rotation.z, View.turn_of(swing)), "%d: and is drawn there" % swing)
		t.check(_view(b, 2).needle_at < Rules.SOUND.x and _view(b, 2).pointer_at < Rules.SOUND.x, "a struck one only shivers")
		b.free()
	# Late, or once the tag hangs: the pointer is where it was.
	var late := [_rec(1, "read", 90, 3.0), _rec(2, "hung", 85, 3.0), _rec(3)]
	var b3 := _base(late, 500.0)
	t.eq([_view(b3, 1).pointer_at, _view(b3, 2).pointer_at, _view(b3, 3).pointer_at], [90.0, 85.0, 0.0], "whoever comes late reads the same")
	t.eq([_view(b3, 1).tag.visible, _view(b3, 2).tag.visible], [false, true], "the tag hangs where it was hung")
	_view(b3, 1).event({"type": "dangerCue", "cue": "fall", "x": 0.0, "z": 0.0}, 500.0)
	b3.update({"r": late}, 500.6, null, 0.1)
	t.check(_view(b3, 1).tag.visible and _view(b3, 1).tag.position.y < 0.1, "one that did not hold lies at its foot")
	b3.update({"r": late}, 504.0, null, 0.1)
	t.check(not _view(b3, 1).tag.visible, "and is soon gone")
	b3.free()

## Which part is which is told by shape: with every colour gone the two are still two.
func test_the_dial_is_read_by_shape(t: T) -> void:
	var img := View.dial_picture().get_image()
	var dark := func(swing: float, from: float, to: float) -> float:
		var n := 0
		var all := 0
		for k in 40:
			var r := lerpf(from, to, k / 39.0)
			for j in 9:
				var v := Vector2.UP.rotated(-View.turn_of(swing + j - 4.0)) * r * View.DIAL_PX
				var at := Vector2(img.get_width() * 0.5, (View.DIAL.y - View.FOOT) * View.DIAL_PX) + v
				all += 1
				n += 1 if img.get_pixelv(Vector2i(at)).get_luminance() < 0.45 else 0
		return float(n) / all
	t.check(dark.call(30.0, 0.100, 0.150) < 0.25, "the sound part is a thin line (%.2f)" % dark.call(30.0, 0.100, 0.150))
	t.check(dark.call(85.0, 0.100, 0.150) > 0.45, "the marked part a broad dark field (%.2f)" % dark.call(85.0, 0.100, 0.150))
	var level := func(swing: float, r: float) -> float:
		return img.get_pixelv(Vector2i(Vector2(img.get_width() * 0.5, (View.DIAL.y - View.FOOT) * View.DIAL_PX) + Vector2.UP.rotated(-View.turn_of(swing)) * r * View.DIAL_PX)).get_luminance()
	t.check(level.call(Rules.MARKED * 0.5, 0.070) < 0.2 and level.call((Rules.MARKED + 100.0) * 0.5, 0.062) > 0.6, "a full dot, and an empty ring")

func test_the_old_paint_is_the_same_on_every_screen(t: T) -> void:
	for i in 3 if t.quick else 20:
		var s := Prop._floor("rt1-%d" % i)
		if Prop._trunks(s).is_empty():
			continue
		var sent: Dictionary = Protocol.dec_dangers(Protocol._V.new(), JSON.parse_string(JSON.stringify(Protocol.enc_dangers(Dangers.block(s)))))
		var b := _base(sent["r"], 0.0, {"plan": s.plan})
		var first: Dictionary = Prop._trunks(s)[0]
		var v := _view(b, int(first["id"]))
		var ours := Rules.marks(s.plan, s.dangers.records)
		t.check(v.marks.size() > 4 and v.marks.size() == ours.size(), "%d: every mark (%d of %d)" % [i, v.marks.size(), ours.size()])
		var off := 0
		var wrong := 0
		for k in mini(ours.size(), v.marks.size()):
			off += 0 if absf(ours[k]["x"] - v.marks[k]["x"]) + absf(ours[k]["z"] - v.marks[k]["z"]) < 0.01 and ours[k]["ahead"] == v.marks[k]["ahead"] else 1
			for row: Array in [["ahead", "to"], ["behind", "back"]]:
				if int(v.marks[k][row[0]]) > 0:
					var xf := View.arrow_at(Vector3(v.marks[k]["x"], 0, v.marks[k]["z"]), v.marks[k][row[1]], 0.12, 1.0)
					var points := Vector2(xf.basis.y.x, xf.basis.y.z).normalized()
					wrong += 0 if points.distance_to(v.marks[k][row[1]]) < 0.01 and xf.basis.determinant() > 0.0 and xf.basis.z.y > 0.0 else 1
		t.eq([off, wrong], [0, 0], "%d: where the host has them, each board pointing on" % i)
		t.eq(b.told(int(first["id"])).get("marks", []).size(), ours.size(), "a playthrough is told of them")
		t.check(_view(b, int(Prop._trunks(s)[1]["id"])).marks.is_empty(), "laid once")
		b.free()

func test_the_crews_list_and_the_words(t: T) -> void:
	for text: String in [JobView.RING_ARRIVED, JobView.RING_CALL, JobView.RING_PAY]:
		for line in text.split("\n"):
			t.check(line.length() <= (Hud.BRIEF_COLS if text == JobView.RING_ARRIVED else 64), "short enough: \"%s\"" % line)
	t.check(JobView.RING_ARRIVED.count("\n") == 1, "two rows")
	# The list says what was struck and never what it showed: the same words for a hollow one and a sound one.
	var said: Array = []
	for swing: int in [30, 90]:
		var recs := [_rec(1, "read", swing), _rec(2), _rec(3, "struck")]
		var job := Assignment.of(recs)
		said.append(str([Assignment.line(job), Assignment.open_text(job), Assignment.refusal(job), JobView.rows_of(job)]))
	t.eq(said[0], said[1], "one list whatever the gauges showed")
	for word: String in ["HOLLOW", "SOUND"]:
		t.check(not said[0].to_upper().contains(word), "nor is it named")

## Every sound is one the game has, and none is the Groundskeeper's or the pipes'.
func test_the_sounds_are_other_things_than_his(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://client/dangers/trunk_tags_view.gd")
	for path: String in ["sfx/arboretum/", "sfx/dangers/standpipes/", "sfx/orderly/"]:
		t.check(not src.contains(path), "none of %s" % path)

func test_the_whole_job_in_the_real_game(t: T) -> void:
	var original := Session.deck
	Session.deck = Places.FULL
	var game := GameScene.instantiate()
	game.automated = true
	_tree().root.add_child(game)
	game.start.playtest_available = true
	Frames._frames(game, 20)
	game._open_playtest()
	for d: Dictionary in LocalRoom.playtest_destinations(game.seed, Session.deck):
		if d["place"] == &"arboretum":
			game.start.press(str(int(d["depth"])))
			break
	var trunks := func() -> Array:
		var c: Variant = game.link.client() if game.link != null else null
		return Rules.parts_of(((c.latest as Dictionary).get("dangers", {}) as Dictionary).get("r", [])) if c != null and c.latest is Dictionary and (c.latest as Dictionary).get("dangers") is Dictionary else []
	for i in 60:
		Frames._frames(game, 30)
		if game.dangers_view != null and not (trunks.call() as Array).is_empty() and str(game.snap.get("phase", "")) not in ["arriving", "riding"]:
			break
	t.eq((trunks.call() as Array).size(), 3, "the job on the first garden")
	if (trunks.call() as Array).size() == 3:
		var marks: Array = game.dangers_view.told(int(trunks.call()[0]["id"])).get("marks", [])
		t.check(marks.size() > 4, "the old paint is in the wood (%d)" % marks.size())
		var stand := func(i: int) -> void:
			var rec: Dictionary = trunks.call()[i]
			var at := Rules.point_of(rec, Vector3(0, 0, 1.1))
			game.link.body = Move.Body.make(at.x, at.z, 0, 0.0)
			game.link.rc.place(game.link.body)
			var d := Rules.point_of(rec, Rules.GAUGE) - (at + Vector3(0, 1.65, 0))
			game.yaw = atan2(-d.x, -d.z)
			game.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		# F held at trunk `i` under the words `words` until its state is `then`.
		var hold := func(i: int, words: String, then: String) -> bool:
			var from := float(game.snap.get("hostNow", 0.0))
			var ok := false
			while float(game.snap.get("hostNow", 0.0)) - from < 6.0 and not ok:
				stand.call(i)
				Frames._frames(game, 3)
				if game.hud.prompt == words and game.t_use != true:
					game.t_use = true
					t.check(game.press_lock(), "%d: F is this trunk's" % i)
				ok = str(trunks.call()[i]["state"]) == then
			game.t_use = null
			return ok
		# Nobody is after them here: what he makes of a strike is tests/prop_trunk_tags.gd's.
		t.check(game.link.rc.tune_set(Rules.S_LOUD, 0.0), "(a strike he does not hear)")
		var found := -1
		var waited := 0
		for i in 3:
			t.check(hold.call(i, View.STRIKE, "struck"), "%d: the host hears a strike" % i)
			# By the host's clock, not by frames: that one runs in real time, and quick frames are over before the return comes.
			var struck_at := float(game.snap.get("hostNow", 0.0))
			while str(trunks.call()[i]["state"]) != "read" and float(game.snap.get("hostNow", 0.0)) - struck_at < Rules.DELAY + 4.0:
				stand.call(i)
				Frames._frames(game, 10)
				waited += 10
			t.note("%d: the return after %.1f s and %d frames" % [i, float(game.snap.get("hostNow", 0.0)) - struck_at, waited])
			waited = 0
			Frames._frames(game, 40)
			t.eq(str(trunks.call()[i]["state"]), "read", "%d: it has answered" % i)
			var v: Node = (game.dangers_view.get("_views") as Dictionary)[int(trunks.call()[i]["id"])]
			if float(v.get("pointer_at")) >= Rules.MARKED:
				found = i
				break
		t.check(found >= 0, "one pointer stands in the marked part")
		if found >= 0:
			t.check(hold.call(found, View.HANG, "hung"), "the tag holds there")
			Frames._frames(game, 40)
			t.check(game.hud.job_line == "RING TEST DONE", "and the list says so (%s)" % game.hud.job_line)
	game.free()
	Session.deck = original
