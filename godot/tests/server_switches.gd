# What the home server is started with, read from the script that starts it (server/run-on-host.sh), so that no test keeps a
# list of its own that a newly switched-on part is missing from.
extends RefCounted

const Dangers = preload("res://sim/dangers.gd")
const SCRIPT := "res://server/run-on-host.sh"

## Every part switched on by name ("hoist=1"), in the script's order. The flare and the lamp are among them.
static func all() -> Array[String]:
	return read(FileAccess.get_file_as_string(SCRIPT))

static func read(text: String) -> Array[String]:
	var out: Array[String] = []
	for line in text.split("\n"):
		var at := line.find(" going-down-server ")
		if at < 0 or line.strip_edges().begins_with("#"):
			continue
		for word in line.substr(at).split(" ", false):
			if word.ends_with("=1"):
				out.append(word.trim_suffix("=1"))
	return out

## Those of them that are kinds of sim/dangers.gd.
static func dangers() -> Array[String]:
	var out: Array[String] = []
	for name in all():
		if Dangers.exists(StringName(name)):
			out.append(name)
	return out
