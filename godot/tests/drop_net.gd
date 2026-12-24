# The home server's own room (server/room.gd) behind its real door (net/ws_server.gd) with real sockets and real
# clients (net/room_client.gd), for tests of dropped connections: a client in `silent` stops dead, as a PC does
# whose network died (nothing is sent, no goodbye), and the saves are stamped with a key made here.
# Not a test file. The port is one the system hands out, so no two runs can meet on it.
extends RefCounted

const T = preload("res://tests/t.gd")
const Client = preload("res://net/client.gd")
const Room = preload("res://server/room.gd")
const RoomClient = preload("res://net/room_client.gd")
const WsServer = preload("res://net/ws_server.gd")
const ProfileStore = preload("res://net/profile_store.gd")
const Save = preload("res://net/save_slip.gd")
const Run = preload("res://sim/run.gd")
const Move = preload("res://sim/move.gd")

const SECRET := "drop-net-test-passphrase"
const NAMES: Array[String] = ["Ann", "Bob", "Cy", "Dee", "Eve", "Fay", "Gus", "Hal", "Ivy", "Jon"]
## Every test's saves go under here, in the engine's own user folder; never a player's.
const SAVES := "user://drop-net-test"

static func key() -> PackedByteArray:
	return Net.stamp_key()

## Empties the test's save folder for `who` and returns it.
static func folder(who: String) -> String:
	var dir := SAVES.path_join(who)
	var abs := ProjectSettings.globalize_path(dir)
	if DirAccess.dir_exists_absolute(abs):
		for f in DirAccess.get_files_at(abs):
			DirAccess.remove_absolute(abs.path_join(f))
	return dir

class Net:
	var ws: WsServer
	var room: Room
	var now := 0.0
	var port := 0
	var clients: Array[RoomClient] = []
	## Clients that have stopped dead.
	var silent := {}
	## What a client does this frame: {client: Callable(LocalFrame)}.
	var doing := {}
	var log_lines: Array[String] = []

	## The stamp's key: made up here.
	static func stamp_key() -> PackedByteArray:
		var out := PackedByteArray()
		for i in 32:
			out.append(i * 5 + 3)
		return out

	func _init(seed: String, saves := true) -> void:
		var say := func(l: String) -> void: log_lines.append(l)
		ws = WsServer.new(SECRET, false, say)
		ws.listen(0, "127.0.0.1")
		port = ws._tcp.get_local_port()
		room = Room.new(ws, say)
		# As the home server does it (server/server.gd): everything a normal room has.
		room.configure_campaign_trades({})
		room.fixed_seed = seed
		if saves:
			room.enable_stamped_profiles(stamp_key())

	func url() -> String:
		return "ws://127.0.0.1:%d" % port

	## A client with its saves in `dir` ("" for none).
	func join(name: String, dir := "", rc := RoomClient.new()) -> RoomClient:
		rc.profile_directory = dir
		rc.connect_to(url(), SECRET, name)
		clients.append(rc)
		return rc

	func run(secs: float, until: Callable = Callable()) -> bool:
		var end := now + secs
		while now < end:
			now += 0.02
			ws.poll(now)
			room.update(now)
			for rc: RoomClient in clients:
				if silent.has(rc) or rc.status == "closed":
					continue
				rc.poll(now)
				if rc.client != null and rc.status == "running":
					rc.frame(now, frame_of(rc))
			if until.is_valid() and until.call():
				return true
			OS.delay_msec(1)
		return false

	func frame_of(rc: RoomClient) -> Client.LocalFrame:
		var lf := Client.LocalFrame.new()
		var hp: Variant = room.host._players.get(rc.my_id) if room.host != null else null
		lf.body = hp.body if hp != null and hp.body != null else Move.Body.make(0.0, 9.3, 0, 0.0)
		if doing.has(rc):
			doing[rc].call(lf)
		return lf

	func stop() -> void:
		for rc: RoomClient in clients:
			if rc.status != "closed":
				rc.leave()
		silent.clear()
		run(0.1)
		ws.stop()

## Where a client keeps its save for this server.
static func save_path(net: Net, dir: String) -> String:
	return ProfileStore.remote_path(dir, net.url())

## Puts a stamped save of `credits` on `dir`'s disk, as the game stores one, and returns its line.
static func give_save(net: Net, dir: String, number: String, credits: int, name := "Ann") -> String:
	var fields := Save.fresh(number)
	fields.name = name
	fields.credits = credits
	fields.days = 6
	var line := Save.seal(fields, key())
	ProfileStore.store(save_path(net, dir), line)
	return line

## The save on `dir`'s disk, opened ({} when it does not open).
static func saved(net: Net, dir: String) -> Dictionary:
	return Save.open(FileAccess.get_file_as_string(save_path(net, dir)), key()).fields

static func in_lobby(t: T, net: Net, rc: RoomClient, what: String) -> bool:
	return t.check(net.run(5.0, func() -> bool: return rc.status == "lobby" or rc.status == "running"), "%s is in the room" % what)
