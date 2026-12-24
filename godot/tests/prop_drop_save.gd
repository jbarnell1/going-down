# A dropped connection never costs a player their save.
#   - Someone whose network died comes back while the room still holds their old seat: they get their own save back,
#     the old seat is closed, and what the room writes next is their save and not an empty one.
#   - The same save twice at once, both alive (two windows, a copied file): the second plays as a guest, whose
#     progress is never written over the file; the first is not disturbed.
#   - The client keeps the file it replaces, whole, and goes back to it when the newer one does not read.
# Real sockets, the real room, saves and a key made here. Run alone: npm run godot:test -- prop_drop_save
extends RefCounted

const T = preload("res://tests/t.gd")
const DropNet = preload("res://tests/drop_net.gd")
const RoomClient = preload("res://net/room_client.gd")
const ProfileStore = preload("res://net/profile_store.gd")
const Save = preload("res://net/save_slip.gd")

const NUMBER := "00000000000000a1"

## Starts the run with everyone in `who` and has the room write every save, as lights out does.
static func _begin_and_write(net: DropNet.Net, who: Array[RoomClient]) -> void:
	for rc in who:
		rc.set_ready(true)
	net.run(0.3)
	net.room._begin(net.now)
	net.run(1.0)
	net.room._checkpoint_profiles([{"type": "lightsOut"}])
	net.run(0.5)

func test_coming_back_while_the_old_seat_is_still_held_keeps_the_save(t: T) -> void:
	for silence: float in [0.3, 2.5, 12.0]:
		var tag := "back after %.1f s" % silence
		var net := DropNet.Net.new("drop-save")
		var dir := DropNet.folder("back")
		DropNet.give_save(net, dir, NUMBER, 250)
		var old := net.join("Ann", dir)
		if not DropNet.in_lobby(t, net, old, tag + ": Ann"):
			net.stop()
			continue
		net.run(1.5)
		net.silent[old] = true
		net.run(silence)
		var back := net.join("Ann", dir)
		DropNet.in_lobby(t, net, back, tag + ": Ann again")
		net.run(3.0)
		t.check(not net.room.people.has(old.my_id), "%s: the seat of the dead connection is closed" % tag)
		_begin_and_write(net, [back])
		t.check(net.room.in_run(back.my_id), "%s: she is in the run" % tag)
		t.eq(int(net.room.host.state.wallets[back.my_id].credits) if net.room.host != null and net.room.host.state.wallets.has(back.my_id) else -1, 250, "%s: with her own credits" % tag)
		var file := DropNet.saved(net, dir)
		t.eq(str(file.get("player", "")), NUMBER, "%s: the file is still her own save" % tag)
		t.eq(int(file.get("credits", -1)), 250, "%s: with her credits in it" % tag)
		net.stop()

func test_the_same_save_in_two_live_windows_makes_the_second_a_guest(t: T) -> void:
	for in_run: bool in [false, true]:
		var tag := "the first is %s" % ("in a run" if in_run else "in the lobby")
		var net := DropNet.Net.new("drop-guest")
		var dir := DropNet.folder("two")
		DropNet.give_save(net, dir, NUMBER, 250)
		var first := net.join("Ann", dir)
		if not DropNet.in_lobby(t, net, first, tag + ": the first window"):
			net.stop()
			continue
		if in_run:
			first.set_ready(true)
			net.run(0.3)
			net.room._begin(net.now)
			net.run(1.0)
		# At every point of the first window's own rhythm of sending.
		for i in 4:
			net.run(0.45)
			var second := net.join("Ann", dir)
			DropNet.in_lobby(t, net, second, tag + ": the second window")
			net.run(2.5)
			t.check(first.status != "closed" and net.room.people.has(first.my_id), "%s: the first window is not disturbed" % tag)
			t.check(second.status != "closed", "%s: the second may play" % tag)
			if i < 3:
				second.leave()
				net.run(0.3)
				continue
			if in_run:
				second.set_ready(true)
				net.run(0.2)
				net.room.host.state = net.room.host._admit(net.room.host.state)
				t.check(net.room.in_run(second.my_id), "%s: the second is let into the run" % tag)
				net.room._checkpoint_profiles([{"type": "lightsOut"}])
				net.run(0.5)
			else:
				_begin_and_write(net, [first, second])
			t.eq(int(net.room.host.state.wallets[first.my_id].credits), 250, "%s: the first has the credits" % tag)
			t.eq(int(net.room.host.state.wallets[second.my_id].credits), 0, "%s: the second has a fresh start, not a copy" % tag)
			t.check(second.guest and not first.guest, "%s: the second knows it is a guest" % tag)
			t.eq(str(DropNet.saved(net, dir).get("player", "")), NUMBER, "%s: the guest's save is not written over the file" % tag)
			t.eq(int(DropNet.saved(net, dir).get("credits", -1)), 250, "%s: which holds what it held" % tag)
			# The guest earns: still nothing is written.
			net.room.host.state.wallets[second.my_id].credits = 77
			net.room._checkpoint_profiles([{"type": "lightsOut"}])
			net.run(0.5)
			t.eq(int(DropNet.saved(net, dir).get("credits", -1)), 250, "%s: nor what the guest earns later" % tag)
		net.stop()

func test_the_file_it_replaces_is_kept_and_used_when_the_newer_does_not_read(t: T) -> void:
	var path := DropNet.folder("backup").path_join("save.gds")
	var bak := path + ".bak"
	var fields := Save.fresh(NUMBER)
	var lines: Array[String] = []
	for credits: int in [100, 200, 300]:
		fields.credits = credits
		lines.append(Save.seal(fields, DropNet.key()))
	for line in lines:
		t.check(ProfileStore.store(path, line), "a save is written")
	t.eq(ProfileStore.read(path, true), lines[2], "the newest is read")
	t.eq(FileAccess.get_file_as_string(bak), lines[1], "the one it replaced is kept beside it")
	ProfileStore.store(path, lines[2])
	t.eq(FileAccess.get_file_as_string(bak), lines[1], "writing the same line again does not push the older one out")
	for broken: String in ["", "GDS1|0000", lines[2].left(lines[2].length() - 70), "\u0001\u0002junk"]:
		_put(path, broken)
		t.eq(ProfileStore.read(path, true), lines[1], "a newest file holding '%s' is passed over for the kept one" % broken.left(12))
	_put(path, "GDS1|broken")
	t.check(ProfileStore.store(path, lines[2]), "a new save goes over a broken file")
	t.eq(FileAccess.get_file_as_string(bak), lines[1], "and the broken file never takes the good copy's place")
	# Another player's number over this one (the room could not open the stamp): the first save stays the kept one.
	var other := Save.fresh("00000000000000b2")
	for credits: int in [0, 10, 20]:
		other.credits = credits
		ProfileStore.store(path, Save.seal(other, DropNet.key()))
	t.eq(FileAccess.get_file_as_string(bak), lines[2], "a save replaced by another player's stays kept, however often that one is written")
	t.eq(DirAccess.get_files_at(path.get_base_dir()).size(), 2, "one file and one kept copy, nothing half written")
	# The solo game's save, which has no stamp, is kept the same way.
	var solo := DropNet.folder("backup-solo").path_join("solo.txt")
	fields.credits = 5
	var a := Save.make(fields)
	fields.credits = 6
	var b := Save.make(fields)
	ProfileStore.store(solo, a)
	ProfileStore.store(solo, b)
	_put(solo, "GDS1|bro")
	t.eq(ProfileStore.read(solo), a, "the solo save too")

static func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

## A save as the game wrote it before any of this (its whole line, stamp and all, kept here so that a change of the
## text or of the stamp shows): it opens, it is what the room gives back, and it is written back the same.
func test_a_save_from_todays_game_still_opens(t: T) -> void:
	var line := "GDS1|00000000000000a1|416e6e|731|deep_pockets,soft_shoes|9||speed:1,0,0,0,0,0,0,0|6458820e2ca7ed63bacdb5304528b0df228903fafea5ec759de82e50044b7484"
	var net := DropNet.Net.new("drop-today")
	var dir := DropNet.folder("today")
	var path := DropNet.save_path(net, dir)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_put(path, line)
	var ann := net.join("Ann", dir)
	DropNet.in_lobby(t, net, ann, "Ann")
	_begin_and_write(net, [ann])
	var wallet: Variant = net.room.host.state.wallets.get(ann.my_id)
	t.eq(int(wallet.credits) if wallet != null else -1, 731, "her credits are in the run")
	t.check(wallet != null and wallet.owned.has("deep_pockets") and wallet.owned.has("soft_shoes"), "and her training")
	t.eq(FileAccess.get_file_as_string(path), line, "and the room writes back the very same line")
	net.stop()
