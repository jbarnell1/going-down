# SPD1: a floor's hiding places, a resident's way round shut badge doors and a player's message are worked out in less time,
# and must come to exactly what they came to before.
#   1. The hides and the furniture of 240 floors are those the slower code made (digests of what it made, kept here).
#   2. The hides kept on a plan are that plan's and that seed's: a copy with other doors has its own, and what a caller does
#      to its list is its own business.
#   3. The boxes a resident walks round, kept from step to step, are at every change of a door, of a danger's solids, of the
#      plan and of the floor's furniture those made anew.
#   4. Whole runs on floors with badge doors send the same bytes with everything kept as with everything made anew each step.
#   5. A message is read once: what the room read is what the host uses; one that is refused is refused as before.
extends RefCounted

const T = preload("res://tests/t.gd")
const Texts = preload("res://tests/host_texts.gd")
const Room = preload("res://server/room.gd")
const Protocol = preload("res://net/protocol.gd")
const WsServer = preload("res://net/ws_server.gd")
const Session = preload("res://net/session.gd")
const Clinic = preload("res://sim/clinic.gd")
const Annex = preload("res://sim/annex.gd")
const Floor = preload("res://sim/floor.gd")
const Move = preload("res://sim/move.gd")
const Run = preload("res://sim/run.gd")
const Rng = preload("res://sim/rng.gd")
const Hides = preload("res://sim/hides.gd")
const Playroom = preload("res://sim/playroom.gd")
const Furniture = preload("res://sim/furniture.gd")
const Dangers = preload("res://sim/dangers.gd")
const DangerFx = preload("res://sim/dangers/effects.gd")

# --- 1. the same hides ----------------------------------------------------------------------------------------

## Five seeds at depths 1, 2, 3 and 5 to a digest, made by the code before SPD1. Never made again from newer code.
const BEFORE := {
	"clinic": ["960669a1b205fec9dea1", "e5bbe7bb7bd7928f2ac2", "7b6ed7b429638ea18977"],
	"spine": ["af6e801e1cdbb83386f6", "8109f2b2a1db24cbe8dc", "ea056095670cb067b8fa"],
	"annex": ["31b6c054e18db7f4da85", "efc6af17dd307ac9204e", "a16848d420f2071e5b2b"],
	"wings": ["e90eda7b22c29685a9e9", "2752565b14f130222077", "8295ca983b0eade127e1"],
}

static func _plan(what: String, seed: String, depth: int) -> Floor.FloorPlan:
	match what:
		"clinic":
			return Clinic.generate_clinic(seed, depth)
		"spine":
			return Clinic.generate_clinic(seed, depth, 0, 0, Clinic.SPINE)
		"annex":
			return Annex.generate_annex(seed, depth)
	return Annex.generate_annex(seed, depth, Annex.WINGS)

func test_the_hides_are_what_they_were(t: T) -> void:
	var floors := 0
	for what: String in BEFORE:
		for block in (1 if t.quick else 3):
			var text := ""
			for depth: int in [1, 2, 3, 5]:
				for i in range(block * 5, block * 5 + 5):
					var plan := _plan(what, "hide-%d" % i, depth)
					var list := Hides.hides_for(plan)
					text += "%d/%d %s %d %s\n" % [i, depth, Hides.hash_of(list), list.size(), Furniture.hash_of(Furniture.pieces_for(plan))]
					floors += 1
			t.eq(text.sha256_text().substr(0, 20), BEFORE[what][block], "%s, seeds %d to %d: every hide in its order, and the furniture" % [what, block * 5, block * 5 + 4])
	t.note("%d floors" % floors)

# --- 2. what is kept on a plan ---------------------------------------------------------------------------------

func test_a_plan_keeps_its_own_hides(t: T) -> void:
	for what: String in ["clinic", "annex"]:
		var plan := _plan(what, "kept-1", 3)
		var first := Hides.hides_for(plan)
		var was := Hides.hash_of(first)
		t.check(not first.is_empty() and is_same(Hides.hides_for(plan)[0], first[0]), "%s: asked again, the same hides" % what)
		first.clear()
		t.eq(Hides.hash_of(Hides.hides_for(plan)), was, "%s: a caller's list is the caller's" % what)
		if what == "clinic":
			t.check(Hides.hash_of(Hides.hides_for(plan, "kept-2")) != was, "another seed on the same plan has its own")
			t.eq(Hides.hash_of(Hides.hides_for(plan, "kept-2")), Hides.hash_of(Hides._clinic(plan.copy(), "kept-2")), "and they are that seed's")
			t.eq(Hides.hash_of(Hides.hides_for(plan)), was, "and the first seed's stand")
		# A floor with one door less, copied from one whose hides and shapes are known already.
		var other := 0
		for d: Floor.Door in plan.doors.slice(0, 12):
			var less := plan.copy()
			less.doors.erase(d)
			var fresh := less.copy()
			t.check(less._hides.is_empty() and less._shapes.is_empty(), "%s: a copy has nothing kept" % what)
			var got := Hides.hash_of(Hides.hides_for(less))
			t.eq(got, Hides.hash_of(Hides._clinic(fresh, fresh.seed) if what == "clinic" else Hides._annex(fresh)), "%s: a door less, the hides of that floor" % what)
			other += int(got != was)
		t.check(other > 0, "(%s: a door makes a difference)" % what)

# --- 3. a resident's boxes --------------------------------------------------------------------------------------

## The walk model as it was made every step, box by box.
static func _anew(d: DangerFx.DangerFloor, plan: Floor.FloorPlan, base: Move.Solids, for_resident: bool) -> Move.Solids:
	var s := Move.Solids.new()
	s.cell_size = float(plan.cell_size)
	if base != null:
		for level in 2:
			var b: PackedFloat64Array = base.boxes[level]
			for i in b.size() / 4:
				s.add(level, b[i * 4], b[i * 4 + 1], b[i * 4 + 2], b[i * 4 + 3])
	for e: Array in d.doors:
		if for_resident and e.size() > 7 and bool(e[7]):
			continue
		var box := DangerFx.edge_box(float(plan.cell_size), int(e[1]), int(e[2]), int(e[3]), int(e[4]))
		s.add(int(e[0]), box[0], box[1], box[2], box[3])
	var keys: Array = d.solids.keys()
	keys.sort()
	for key: String in keys:
		var r: Array = d.solids[key]
		s.add(int(r[0]), float(r[1]), float(r[2]), float(r[3]), float(r[4]))
	return s

static func _alike(a: Move.Solids, b: Move.Solids) -> bool:
	return a.cell_size == b.cell_size and a.boxes == b.boxes and a.near == b.near

func test_a_residents_boxes_follow_every_change(t: T) -> void:
	var plan := _plan("annex", "boxes-1", 3)
	var base := Furniture.solids_of(plan)
	var stood := _anew(DangerFx.DangerFloor.new(), plan, base, true)
	var rows: Array = []
	for d: Floor.Door in plan.doors.slice(0, 4):
		rows.append([d.level, d.ax, d.ay, d.bx, d.by, 20.0, 0])
	var passes: Array = (rows[0] as Array) + [true]
	var plan2 := _plan("annex", "boxes-2", 3)
	var d := DangerFx.DangerFloor.new()
	var look := func(what: String, p: Floor.FloorPlan, b: Move.Solids) -> void:
		var got := DangerFx.resident_solids_with(d, p, b)
		t.check(_alike(got, _anew(d, p, b, true)), "%s: the resident's boxes" % what)
		t.check(is_same(DangerFx.resident_solids_with(d, p, b), got), "%s: and kept while nothing changes" % what)
		t.check(_alike(DangerFx.solids_with(d, p, b), _anew(d, p, b, false)), "%s: the players' boxes" % what)
		t.check(is_same(DangerFx.resident_solids_with(d.copy(), p, b), got), "%s: and by the next step's copy" % what)
	var doors := func(list: Array) -> void:
		d.doors = list
		d.dirty()
	doors.call([passes])
	look.call("a door it may pass", plan, base)
	doors.call([passes, rows[1]])
	look.call("and one it may not", plan, base)
	doors.call([passes, rows[2]])
	look.call("another in place of that", plan, base)
	doors.call([passes, rows[1], rows[2]])
	look.call("both", plan, base)
	d.solids = {"3:0": [0, 4.0, 4.0, 5.0, 5.5]}
	d.dirty()
	look.call("a danger's own box", plan, base)
	d.solids["3:0"] = [0, 6.0, 4.0, 7.0, 5.5]
	d.dirty()
	look.call("moved, in the same list", plan, base)
	look.call("the next floor", plan2, Furniture.solids_of(plan2))
	doors.call([passes])
	look.call("the doors open again", plan, base)
	look.call("a floor with no furniture", plan, null)
	t.check(_alike(base, stood), "the floor's own boxes stand as they were")

# --- 4. whole runs ---------------------------------------------------------------------------------------------

## Seeds whose third floor has badge doors, as sim/dangers.gd draws them.
static func door_seeds(n: int) -> Array[String]:
	var kinds: Array[StringName] = []
	for k in Dangers.data_enabled():
		if (Dangers.info(k).get("places", []) as Array).has("annex") and not Dangers.is_extra(k):
			kinds.append(k)
	var out: Array[String] = []
	var i := 0
	while out.size() < n:
		var seed := "door-%d" % i
		i += 1
		if kinds[int(floor(Rng.make_rng(Run.day_seed(seed, 0) + ":3:danger:pick").next() * kinds.size()))] == &"badge_doors":
			out.append(seed)
	return out

static func _forget(s: Run.RunState) -> void:
	s.dangers._solid_cache = null
	s.dangers._resident_from = []
	s.plan._hides.clear()
	s.plan._shapes.clear()

## Everything the host sends in `steps` steps, step by step, and the boxes the players and the resident walk round then;
## `anew`: with nothing kept from one step to the next.
static func _sent(seed: String, crew: int, steps: int, anew: bool, seen: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var g := Texts.Crew.new(seed, crew, 3)
	# The Hanging Ward's graph is built by the clock, a piece a step: out of the way first.
	g.host()._advance_roam_build(true)
	for _i in steps:
		if anew:
			_forget(g.host().state)
		g.step()
		if g.host() == null:
			break
		if anew:
			_forget(g.host().state)
		var ids: Array = g.door.snaps.keys()
		ids.sort()
		var text := ""
		for id: String in ids:
			text += id + str(g.door.snaps[id])
		for boxes: Move.Solids in [Run.solids_in(g.host().state), Run._resident_solids(g.host().state)]:
			text += str(boxes.boxes.hash()) if boxes != null else "none"
		out.append(text.sha256_text())
		for r: Dictionary in g.host().state.dangers.records:
			if r["kind"] == &"badge_doors":
				seen[r["state"]] = int(seen.get(r["state"], 0)) + 1
	g.close()
	return out

func test_whole_runs_among_badge_doors_are_the_same(t: T) -> void:
	var deck := Session.deck
	var seen := {}
	var runs := 0
	for seed in door_seeds(1 if t.quick else (40 if t.full else 6)):
		for crew: int in ([4] if t.quick else ([1, 4, 8] if t.full else [[1, 4, 8][runs % 3]])):
			runs += 1
			var kept := _sent(seed, crew, 520, false, seen)
			var anew := _sent(seed, crew, 520, true, seen)
			t.check(kept.size() > 400, "%s with %d: a whole run (%d steps)" % [seed, crew, kept.size()])
			for i in maxi(kept.size(), anew.size()):
				if i >= kept.size() or i >= anew.size() or kept[i] != anew[i]:
					t.check(false, "%s with %d: other bytes from step %d on" % [seed, crew, i])
					break
	for state: StringName in [&"red", &"chirp", &"opening", &"green", &"warn", &"shutting"]:
		t.check(seen.has(state), "(no door was ever %s: %s)" % [state, seen])
	t.note("%d runs, door states by step: %s" % [runs, seen])
	Session.deck = deck

# --- 5. a message is read once ---------------------------------------------------------------------------------

class Kicking extends Texts.Door:
	var kicks: Array = []
	func kick(id: String, code: int, reason: String) -> void:
		kicks.append([id, code, reason])

func test_a_message_is_read_once_and_refused_as_before(t: T) -> void:
	var deck := Session.deck
	var g := Texts.Crew.new("read-once", 2, 1)
	for _i in 5:
		g.step()
	var door := Kicking.new()
	g.room._ws = door
	var body := g.host().state.players[0].body
	var input := {"type": "input", "seq": 900, "ct": g.now, "body": body, "eye": 1.6, "yaw": 0.25, "pitch": -0.1, "hFovDeg": 90.0, "vFovDeg": 60.0,
		"raised": true, "holdDoors": false, "seeing": false, "gait": "walk", "use": true, "calls": 0, "pickUps": 0, "ackEvent": 0, "ackHt": 1.0,
		"renderTime": 0.9, "placeAck": 0, "seen": []}
	# What is taken: once in the host's hands, as it was sent, read.
	for m: Dictionary in [input, {"type": "ping", "ct": 1.5}, {"type": "join", "name": "P1", "ct": 0.5}, {"type": "leave"}, {"type": "emote", "emote": "wave"}]:
		var text := Protocol.encode(m)
		var read: Variant = Protocol.decode(text)
		g.room._on_message("c1", "n%d|%s" % [g.room.epoch, text], g.now)
		var got := g.room._transport.receive()
		t.check(read is Dictionary and door.kicks.is_empty() and got.size() == 1, "%s: taken once (%s)" % [m["type"], door.kicks])
		if got.size() == 1:
			t.eq(var_to_str(_plain(got[0]["read"])), var_to_str(_plain(read)), "%s: what the room read" % m["type"])
			t.eq([got[0]["from"], got[0]["data"]], ["c1", text], "%s: and what was sent" % m["type"])
	# And the host does not read it again: what it does comes from what was read.
	var hp: Texts.Host.HostPlayer = g.host()._players["c1"]
	var told := input.duplicate()
	told["seq"] = hp.last_seq + 7
	g.host()._on_message("c1", "not a message", g.now, Protocol.decode(Protocol.encode(told)))
	t.eq(hp.last_seq, int(told["seq"]), "the host takes what was read")
	g.host()._on_message("c1", "not a message", g.now)
	told["seq"] = hp.last_seq + 7
	g.host()._on_message("c1", Protocol.encode(told), g.now)
	t.eq(hp.last_seq, int(told["seq"]), "and reads for itself where nobody has (a game at home)")
	# What is refused: once, with the same words, and nothing of it reaches the host.
	var good := Protocol.encode(input)
	var e := g.room.epoch
	for row: Array in [["nonsense", "n%d|nonsense" % e], ["nothing in it", "n%d|" % e], ["cut short", "n%d|%s" % [e, good.left(good.length() - 3)]], ["another version", "n%d|%s" % [e, good.replace("[%d," % Protocol.PROTOCOL_VERSION, "[%d," % (Protocol.PROTOCOL_VERSION + 1))]],
			["a pong, which only the host sends", "n%d|%s" % [e, Protocol.encode({"type": "pong", "ct": 1.0, "hr": 1.0, "st": 1.0})]], ["no epoch", "n|%s" % good], ["no letter", good], ["no list", "n%d|{\"a\":1}" % e]]:
		door.kicks = []
		g.room._on_message("c1", row[1], g.now)
		t.eq(door.kicks, [["c1", WsServer.CLOSE_PROTOCOL, "bad message"]], "%s: refused once" % row[0])
		t.eq(g.room._transport.receive().size(), 0, "%s: and the host never has it" % row[0])
	door.kicks = []
	g.room._on_message("c1", "n%d|nonsense" % (e + 1), g.now)
	g.room._on_message("c1", "t|a line", g.now)
	t.eq([door.kicks, g.room._transport.receive().size()], [[], 0], "a late one of another run and a log line: let go by")
	g.close()
	Session.deck = deck

## A read message with its bodies as numbers, to compare.
static func _plain(v: Variant) -> Variant:
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			out[k] = _plain(v[k])
		return out
	if v is Array:
		return (v as Array).map(_plain)
	if v is Move.Body:
		return [v.x, v.y, v.z, v.level]
	return v
