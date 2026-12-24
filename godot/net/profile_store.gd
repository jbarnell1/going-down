# Client-only save files. Staging and replacing in one directory preserves the previous save on error.
extends RefCounted

const Save = preload("res://net/save_slip.gd")
const DEFAULT_DIR := "user://saves"
## The one copy kept beside a save: the save that was in the file before the newest one.
const BACKUP := ".bak"

static func remote_path(root: String, url: String) -> String:
	if root.is_empty():
		return ""
	return root.path_join(url.trim_suffix("/").sha256_text() + ".gds")

## The save at `path`, or, when that one does not read, the one it replaced (`path` + BACKUP). A file that is no
## player's save (the solo contract record) is given back as it is. `stamped`: only a line with its stamp will do.
static func read(path: String, stamped := false) -> String:
	var line := _raw(path)
	if path.is_empty() or readable(line, stamped):
		return line
	var kept := _raw(path + BACKUP)
	return kept if readable(kept, stamped) else line

## Whether `line` has the shape of a save this game can read (the stamp itself only the server can check).
static func readable(line: String, stamped := false) -> bool:
	if not line.begins_with(Save.VERSION + "|"):
		return false
	var cut := line.rfind("|")
	if line.length() - cut - 1 == Save.STAMP_HEX:
		return Save.read_local(line.substr(0, cut)).ok
	return not stamped and Save.read_local(line).ok

static func _raw(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > Save.MAX_SEALED:
		return ""
	return file.get_as_text()

static func store(path: String, line: String) -> bool:
	if path.is_empty() or line.is_empty() or line.to_utf8_buffer().size() > Save.MAX_SEALED:
		return false
	var abs := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(abs.get_base_dir()) != OK:
		return false
	_keep(abs, line)
	return _write_whole(abs, line)

## Before `line` goes over the file at `abs`, the save in it becomes the one kept copy. A file that does not read never
## takes a good copy's place. A save that another player's number is written over stays the kept one from then on,
## however often the new number is written: it is the only thing left of that player.
static func _keep(abs: String, line: String) -> void:
	var stamped := readable(line, true)
	var old := _raw(abs)
	if old == line or not readable(old, stamped):
		return
	var kept := _raw(abs + BACKUP)
	if readable(kept, stamped) and kept.get_slice("|", 1) != old.get_slice("|", 1):
		return
	_write_whole(abs + BACKUP, old)

static func _write_whole(abs: String, line: String) -> bool:
	var pending := "%s.%d.tmp" % [abs, OS.get_process_id()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(line)
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK or DirAccess.rename_absolute(pending, abs) != OK:
		DirAccess.remove_absolute(pending)
		return false
	return true
