# What a dropped connection does to everybody else, on the home server's own room with real sockets
# (tests/drop_net.gd):
#   - players who left keep their rows in the run, so a full crew and many of them must still fit in every message;
#   - nothing the game itself sends ever gets its player thrown out;
#   - a stalled network that comes back within the door's patience keeps its seat, and a flood still loses it.
# Run alone: npm run godot:test -- prop_drop_net
extends RefCounted

const T = preload("res://tests/t.gd")
const DropNet = preload("res://tests/drop_net.gd")
const RoomClient = preload("res://net/room_client.gd")
const Client = preload("res://net/client.gd")
const Protocol = preload("res://net/protocol.gd")
const WsServer = preload("res://net/ws_server.gd")
const Shop = preload("res://sim/shop.gd")
const Inventory = preload("res://sim/inventory.gd")
const Faces = preload("res://tests/prop_face_net.gd")
const SkillsView = preload("res://client/skills_view.gd")
const Review = preload("res://net/reactor_review.gd")
const Station = preload("res://sim/station.gd")
const SR = preload("res://sim/station_floor.gd")
const Move = preload("res://sim/move.gd")

## A client that notes every kind of message it sends: "m|x" to the room, "n|x" to the run, "t|".
class Teller extends RoomClient:
	var said := {}

	func _queue(text: String) -> void:
		if text.begins_with("m|"):
			said["m|" + str((JSON.parse_string(text.substr(2)) as Dictionary).get("t", ""))] = true
		elif text.begins_with("t|"):
			said["t|"] = true
		else:
			var m: Variant = Protocol.decode(text.substr(text.find("|") + 1))
			said["n|" + (str(m["type"]) if m != null else "?")] = true
		super(text)

## A client whose network stalls: what it sends waits in its own machine, and goes out together when the network is back.
class Stall extends RoomClient:
	var stalled := false

	func _flush(now: float) -> void:
		if not stalled:
			super(now)

## Every kind of message the game's own scripts can send, read from the scripts: what a client says to the run is a
## "type" in net/client.gd, what it says to the room a "t" on a line that sends one ("m|").
static func _kinds_in_the_game() -> Array[String]:
	var out: Array[String] = []
	var wire := FileAccess.get_file_as_string("res://net/protocol.gd")
	wire = wire.substr(wire.find("static func encode("))
	wire = wire.substr(0, wire.find("\nstatic func ", 10))
	var run_kind := RegEx.create_from_string('"type"\\s*:\\s*"(\\w+)"')
	for m in run_kind.search_all(FileAccess.get_file_as_string("res://net/client.gd")):
		# Its own notes to itself are no messages: a message is a kind the protocol can write.
		if wire.contains('\n\t\t"%s":\n' % m.get_string(1)) and not out.has("n|" + m.get_string(1)):
			out.append("n|" + m.get_string(1))
	var room_kind := RegEx.create_from_string('"t"\\s*:\\s*"(\\w+)"')
	for m in room_kind.search_all(FileAccess.get_file_as_string("res://net/room_client.gd")):
		if not out.has("m|" + m.get_string(1)):
			out.append("m|" + m.get_string(1))
	for dir: String in ["res://client", "res://client/ward", "res://client/dangers", "res://client/recreation"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			for line in FileAccess.get_file_as_string(dir.path_join(f)).split("\n"):
				if line.contains('"m|"'):
					for m in room_kind.search_all(line):
						if not out.has("m|" + m.get_string(1)):
							out.append("m|" + m.get_string(1))
	return out

## `n` players in a run that starts on floor `depth` (0: the prison, as the host's START ON does), or [] on failure.
static func _crew(t: T, net: DropNet.Net, n: int, tag: String, depth := 1) -> Array[RoomClient]:
	var out: Array[RoomClient] = []
	for i in n:
		out.append(net.join(DropNet.NAMES[i]))
		if not DropNet.in_lobby(t, net, out[i], "%s: %s" % [tag, DropNet.NAMES[i]]):
			return []
	if depth > 0:
		net.room.first_depth = depth
	else:
		net.room.start_on = 0
	for rc in out:
		rc.set_ready(true)
	net.run(0.3)
	net.room._begin(net.now)
	var on := func() -> bool:
		for rc in out:
			if rc.client == null or not rc.client.playing or rc.client.latest == null:
				return false
		return true
	return out if t.check(net.run(8.0, on), "%s: all %d are in the run" % [tag, n]) else [] as Array[RoomClient]

## From floor 8 a held resident takes three pairs of eyes, one more than before: with four or more on their feet every
## screen must still read what the room sends.
func test_the_picture_goes_on_from_floor_eight(t: T) -> void:
	for n: int in [3, 4]:
		for depth: int in [8]:
			var tag := "%d on floor %d" % [n, depth]
			var net := DropNet.Net.new("drop-deep", false)
			var crew := _crew(t, net, n, tag, depth)
			if not crew.is_empty():
				var most := 0
				for k in 8:
					var before := int(crew[0].client.latest["tick"])
					net.run(0.3)
					most = maxi(most, net.room.host.state.orderly.need)
					t.check(int(crew[0].client.latest["tick"]) > before, "%s: the picture goes on (%d pairs of eyes needed)" % [tag, net.room.host.state.orderly.need])
				t.check(n < 4 or depth != 8 or most == 3, "%s: the room did ask for three (%d)" % [tag, most])
			net.stop()

## The Reactor's tape at home, watched by somebody who did not ride up with it (left on a floor, let in at home, or the
## line down as the car came): every screen goes on, and all of them know the film runs. Who goes away in the middle
## of it leaves nothing behind that a later Reactor would trip over.
func test_the_film_may_be_watched_by_one_who_did_not_ride_up(t: T) -> void:
	var net := DropNet.Net.new("drop-film", false)
	var crew := _crew(t, net, 3, "the film", 0)
	if not crew.is_empty():
		var host := net.room.host
		var riders := {}
		for rp in host.state.players:
			if rp.id != crew[2].my_id:
				riders[rp.id] = rp
		t.eq(riders.size(), 2, "two rode up, the third did not")
		host._station_archive = Review.Archive.new("")
		host._station_archive.bank()
		host._station_home = Review.native_snapshot(SR.make(Station.generate_station("drop-film", 7)), riders, null)
		host._station_home_plan = null
		net.run(0.5)
		for rc in crew:
			t.check(rc.client.latest.has("reactor"), "every screen has the tape at home")
		host._place(crew[2].my_id, Move.Body.make(Review.STATION_POSITION.x, Review.STATION_POSITION.z, 0, 0.0), 0, host.state)
		net.run(0.3)
		var before := []
		for rc in crew:
			before.append(int(rc.client.latest["tick"]))
		crew[2].reactor_screening("watch")
		net.run(0.8)
		t.check(host._station_archive.tickets.has(crew[2].my_id), "the third starts the film")
		for i in crew.size():
			t.check(int(crew[i].client.latest["tick"]) > int(before[i]) + 5, "%s's picture goes on" % DropNet.NAMES[i])
			t.check((crew[i].client.latest["reactor"]["archive"]["playing"] as Dictionary).has(crew[2].my_id), "and %s's screen knows who watches" % DropNet.NAMES[i])
		host._leave(crew[2].my_id)
		t.check(host._station_archive.tickets.is_empty(), "gone in the middle of it: nobody is watching any more")
	net.stop()

## Everything the game can send, sent through the real room: nobody is thrown out for any of it. A kind of message
## added to the game and not said here fails the test, and so does one the room was not told of.
func test_nothing_the_game_sends_gets_its_player_thrown_out(t: T) -> void:
	var net := DropNet.Net.new("drop-kinds")
	var ann := Teller.new()
	net.join("Ann", DropNet.folder("kinds"), ann)
	var bob := net.join("Bob")
	DropNet.in_lobby(t, net, ann, "Ann")
	DropNet.in_lobby(t, net, bob, "Bob")
	net.run(1.0)
	ann.set_face(Faces.noise_face("one"))
	ann.set_player_name("Annabel The Longest Name There Could Be")
	ann.set_ready(false, true)
	ann.start_run()
	ann.set_start_on(3)
	ann.set_start_on(-1)
	ann.end_run()
	ann.tune_set(&"orderly.speed", 3.6)
	ann.tune_reset(&"orderly.speed")
	ann.tune_reset_all()
	ann.send_telemetry({"type": "telemetry", "kind": "log", "body": "a line"})
	net.run(0.5)
	ann.set_ready(true)
	bob.set_ready(true)
	net.run(0.3)
	net.room._begin(net.now)
	if not t.check(net.run(5.0, func() -> bool: return ann.client != null and ann.client.playing and ann.client.latest != null), "they are in the run (%s, code %d %s, ready %s, claims %s, log %s)" % [ann.status, ann.close_code, ann.close_reason, net.room.ready, net.room.claims, net.log_lines]):
		net.stop()
		return
	var still := func(what: String) -> void:
		net.run(0.2)
		t.check(ann.status == "running" and net.room.people.has(ann.my_id), "after %s she is still in (code %d, %s)" % [what, ann.close_code, ann.close_reason])
	ann.client.struggle_press()
	still.call("E in the web")
	for e: String in Protocol.EMOTES:
		ann.client.emote(e)
		still.call("the emote " + e)
	ann.client.change_face(Faces.noise_face("two"), net.now)
	still.call("a new face")
	ann.reactor_screening("skip", 1)
	still.call("the film's skip")
	ann.end_run()
	ann.move_to(2)
	still.call("the host's move")
	# Every request an input can carry, with the largest number the game gives it.
	var most := {"give": bob.my_id, "take": 40, "stash": Inventory.SLOTS - 1, "fetch": Shop.CAB_MAX - 1, "buy": Shop.ITEMS.size() - 1,
		"skill": SkillsView.BUY_ARGS.max(), "lamp": 1, "stake": Protocol.REC_STAKE_MAX, "act": Protocol.REC_ACT_MAX, "lock": 15}
	for op: String in Protocol.INV_OPS:
		var once := [true]
		net.doing[ann] = func(lf: Client.LocalFrame) -> void:
			lf.mic = true
			lf.voice = 15
			lf.hide = once[0]
			lf.mark = once[0]
			lf.call = once[0]
			lf.pick_up = once[0]
			lf.search = true
			lf.search_fast = true
			lf.use = true
			lf.peek = true
			lf.hop = true
			lf.yaw = 500.0
			lf.deal = [1, 2, "x", 1, 1, 1, 2, 3, bob.my_id]
			lf.inv_select = 3
			if once[0]:
				lf.inv_op = op
				lf.inv_arg = most.get(op, 0)
				once[0] = false
		still.call("the request '%s'" % op)
	net.doing.erase(ann)
	# Back in the room, a run on or not, the client's own sign of life.
	net.room._end_run()
	net.run(3.0)
	t.check(ann.status == "lobby", "back in the lobby she is still in (code %d, %s)" % [ann.close_code, ann.close_reason])
	t.eq(int(net.ws.refused["protocol"]), 0, "nobody was thrown out for a message")
	var left := net.room.people.size()
	net.room._begin(net.now)
	ann.set_ready(true)
	net.run(0.3)
	net.room._begin(net.now)
	net.run(2.0)
	ann.leave()
	net.run(0.3)
	t.eq(net.room.people.size(), left - 1, "leaving is leaving")
	var kinds := _kinds_in_the_game()
	t.check(kinds.size() >= 17 and kinds.has("n|struggle") and kinds.has("n|input") and kinds.has("m|profile"), "the kinds were read from the game's scripts (%s)" % [kinds])
	for kind in kinds:
		t.check(ann.said.has(kind), "the game can send '%s', and this test has sent one through the room" % kind)
	t.check(not ann.said.has("n|?"), "everything she sent the run reads")
	t.eq(int(net.ws.refused["protocol"]), 0, "nobody was thrown out for a message, to the end")
	net.stop()

## The door allows 20 seconds of silence. All that a client said in that time comes at once when its network is back,
## and that is not a flood.
func test_a_stalled_network_that_comes_back_keeps_its_seat(t: T) -> void:
	for secs: float in [8.0, 19.0]:
		var tag := "%.0f s of stall" % secs
		var net := DropNet.Net.new("drop-stall")
		var ann := Stall.new()
		net.join("Ann", "", ann)
		var bob := net.join("Bob")
		if not DropNet.in_lobby(t, net, ann, "Ann") or not DropNet.in_lobby(t, net, bob, "Bob"):
			net.stop()
			continue
		ann.set_ready(true)
		bob.set_ready(true)
		net.run(0.3)
		net.room._begin(net.now)
		net.run(1.0)
		ann.stalled = true
		net.run(secs)
		var waiting := ann._out.size()
		t.check(waiting > int(secs) * 15, "%s: %d messages are waiting" % [tag, waiting])
		ann.stalled = false
		net.run(1.5)
		t.check(ann.status == "running" and net.room.in_run(ann.my_id), "%s: she keeps her seat and her place in the run (code %d %s)" % [tag, ann.close_code, ann.close_reason])
		var hp: Variant = net.room.host._players.get(ann.my_id)
		t.check(hp != null and int(hp.last_seq) >= ann.client._seq - 5, "%s: and the room follows her again (%s of %d)" % [tag, str(hp.last_seq) if hp != null else "-", ann.client._seq])
		# Sending far more than the game does, on and on, still ends it.
		var gone := net.run(10.0, func() -> bool:
			for k in 4 if ann._ws.get_ready_state() == WebSocketPeer.STATE_OPEN else 0:
				ann._ws.send_text("m|{\"t\":\"ping\"}")
			return not net.room.people.has(ann.my_id))
		t.check(gone and int(net.ws.refused["flood"]) == 1, "%s: a flood still loses the seat" % tag)
		net.stop()

## And none of it is lost on the way in: 450 messages the size of an input, all there at the server's next look.
func test_all_that_waited_in_a_stall_arrives(t: T) -> void:
	var ws := WsServer.new(DropNet.SECRET, false, func(_l: String) -> void: pass)
	ws.listen(0, "127.0.0.1")
	var peer := WebSocketPeer.new()
	peer.outbound_buffer_size = 1 << 18
	peer.connect_to_url("ws://127.0.0.1:%d" % ws._tcp.get_local_port())
	var now := 0.0
	var got := 0
	var in_order := true
	var sent := false
	for k in 600:
		now += 0.02
		peer.poll()
		ws.poll(now)
		for e in ws.events:
			if e["kind"] == "message":
				in_order = in_order and str(e["data"]).begins_with("%d " % got)
				got += 1
		ws.events.clear()
		if peer.get_ready_state() == WebSocketPeer.STATE_OPEN and not sent:
			if k == 0 or ws.players() == 0:
				if ws.pending() > 0 and not peer.has_meta("hello"):
					peer.set_meta("hello", true)
					peer.send_text(JSON.stringify(["hello", 1, DropNet.SECRET, "Ann", preload("res://net/build_info.gd").id()]))
			else:
				sent = true
				for i in 450:
					peer.send_text("%d %s" % [i, "x".repeat(230)])
				peer.poll()
				# The whole of it lies there before the server looks again.
				OS.delay_msec(100)
		OS.delay_msec(1)
	t.check(sent, "the messages were sent")
	t.check(in_order and got == 450, "all 450 arrived, in order (%d, still in: %d)" % [got, ws.players()])
	peer.close()
	ws.stop()

## A whole crew pressing JOIN in the same moment, as after a restart of the server; and the eighth coming back at once
## after their network died, while the door still holds their old seat.
func test_eight_at_the_door_at_once_all_get_in(t: T) -> void:
	var net := DropNet.Net.new("drop-door")
	for i in 8:
		net.join(DropNet.NAMES[i])
	# All eight are at the door before the server looks up.
	for k in 20:
		for rc in net.clients:
			rc._ws.poll()
		OS.delay_msec(5)
	var all_in := func() -> bool:
		return net.clients.all(func(rc: RoomClient) -> bool: return rc.status == "lobby")
	t.check(net.run(5.0, all_in), "all eight are in (%s)" % [net.clients.map(func(rc: RoomClient) -> String: return "%s %d" % [rc.status, rc.close_code])])
	var ninth := net.join("Ivy")
	net.run(3.0)
	t.check(ninth.status == "closed" and ninth.close_code == WsServer.CLOSE_FULL, "a ninth is told the room is full (%s %d)" % [ninth.status, ninth.close_code])
	t.eq(net.room.people.size(), 8, "and nobody lost a seat to them")
	var hal: RoomClient = net.clients[7]
	for after: float in [6.0, 0.3]:
		net.silent[hal] = true
		net.run(after)
		var back := net.join("Hal")
		net.run(8.0, func() -> bool: return back.status == "lobby")
		t.check(back.status == "lobby", "the eighth, back after %.1f s, gets in (%s %d)" % [after, back.status, back.close_code])
		t.check(net.room.people.size() == 8 and not net.room.people.has(hal.my_id), "in the place of the dead connection")
		hal = back
	net.stop()

## Somebody whose network has died is sent to until their seat is given up. When their queue is full the door says so
## (`last_sent`) and nothing breaks: an engine error in here would fail the test.
func test_a_full_queue_is_a_message_not_sent(t: T) -> void:
	var net := DropNet.Net.new("drop-full")
	var ann := net.join("Ann")
	net.run(5.0, func() -> bool: return ann.status == "lobby")
	net.silent[ann] = true
	var line := "m|" + "x".repeat(2000)
	var kept := 0
	while kept < 5000:
		net.ws.send(ann.my_id, line)
		if not net.ws.last_sent:
			break
		kept += 1
	t.check(kept > 200 and kept < 5000, "the queue holds %d long messages, and then says it is full" % kept)
	net.stop()

## A door whose messages to one player do not go out for a while (their connection is stalled and its queue full).
class Stuck extends WsServer:
	var stuck := false
	var lines: Array[String] = []

	func _init() -> void:
		super._init("x", true, func(_l: String) -> void: pass)

	func send(_id: String, text: String) -> void:
		last_sent = not stuck
		if not stuck and text.contains('"profile"') and text.contains("GDS1"):
			lines.append(str((JSON.parse_string(text.substr(2)) as Dictionary).get("line", "")))

func test_a_save_line_that_did_not_go_out_is_sent_again(t: T) -> void:
	var ws := Stuck.new()
	var room := preload("res://server/room.gd").new(ws, func(_l: String) -> void: pass)
	room.enable_stamped_profiles(DropNet.key())
	room.fixed_seed = "drop-line"
	ws.events.append({"kind": "joined", "id": "a", "name": "Ann"})
	ws.events.append({"kind": "message", "id": "a", "data": 'm|{"t":"profile","line":""}'})
	room.update(0.0)
	room.ready = {"a": 0.0}
	room._begin(0.0)
	ws.stuck = true
	room._checkpoint_profiles([{"type": "lightsOut"}])
	t.eq(ws.lines.size(), 0, "the line did not go out")
	room._checkpoint_profiles([])
	ws.stuck = false
	room._checkpoint_profiles([])
	t.eq(ws.lines.size(), 1, "it goes out as soon as it can")
	room._checkpoint_profiles([])
	room._checkpoint_profiles([{"type": "lightsOut"}])
	t.eq(ws.lines.size(), 1, "once")
	room._end_run()

func test_a_full_crew_and_many_who_left_fit_in_every_message(t: T) -> void:
	for depth: int in [1, 6, 7, 8, 0]:
		var tag := "floor %d" % depth
		var net := DropNet.Net.new("drop-rows", false)
		var crew := _crew(t, net, 8, tag, depth)
		if crew.is_empty():
			net.stop()
			continue
		var host := net.room.host
		var gone := 0
		for want: int in [0, 1, 32]:
			while gone < want:
				# As the room does it: somebody joins, is let in at a stop, and their connection goes.
				var id := "g%d" % gone
				gone += 1
				host._join(id, "", "Gone")
				host.admit_only = null
				host.state = host._admit(host.state)
				host._leave(id)
			var before := []
			for rc in crew:
				before.append(int(rc.client.latest["tick"]))
			net.run(0.6)
			t.eq(host.state.players.size(), 8 + want, "%s: %d rows for people who left" % [tag, want])
			for full: bool in [false, true]:
				var text := Protocol.encode({"type": "welcome", "you": crew[0].my_id, "seed": host.seed, "playing": true, "evFrom": 1, "world": host.world(full)})
				t.check(Protocol.decode(text) != null, "%s, %d gone: the world reads on a screen" % [tag, want])
			for i in crew.size():
				t.check(int(crew[i].client.latest["tick"]) > int(before[i]) + 5, "%s, %d gone: %s's picture goes on" % [tag, want, DropNet.NAMES[i]])
		if host._ward_review != null:
			# Everybody the Ward can name at once, and the car gone without most of them.
			var ward := host._ward_review
			ward.web = true
			for p in host.state.players:
				ward.left_behind.append(p.id)
				ward.caught.append(p.id)
				ward.hidden[p.id] = {"house": 0, "hide": 0, "heard": false}
				ward.webbed[p.id] = {"point": 0, "caughtAt": 1.0, "hangAt": 2.0, "said": false}
				ward.cuts[p.id] = {"id": p.id, "from": 1.0, "done": 2.0}
				ward.struggles[p.id] = {"from": 1.0, "until": 2.0, "fill": 0.0, "need": 5}
			var text := Protocol.encode({"type": "welcome", "you": crew[0].my_id, "seed": host.seed, "playing": true, "evFrom": 1, "world": host.world(true)})
			t.check(Protocol.decode(text) != null, "%s: and with every one of them named by the Ward" % tag)
		else:
			t.check(depth != 6, "%s is the Ward" % tag)
		net.room.host._players.clear()
		net.room._end_run()
		net.stop()
