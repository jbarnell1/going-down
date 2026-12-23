# The Recreation Room's machine views (G1; the lead's machine contract, section 1). One line per machine, fixed now. A
# view whose file does not exist is skipped: its bay keeps the OUT OF ORDER card.
extends RefCounted

const VIEWS := {
	&"payroll": "res://client/recreation/payroll_view.gd",
	&"twenty_one": "res://client/recreation/twenty_one_view.gd",
	&"wheel": "res://client/recreation/wheel_view.gd",
	&"hoist": "res://client/recreation/hoist_view.gd",
	&"coin": "res://client/recreation/coin_view.gd",
}

## A new view for machine `name`, or null when it has no file.
static func make(name: StringName) -> Node3D:
	var path: String = VIEWS.get(name, "")
	if path == "" or not ResourceLoader.exists(path):
		return null
	var script: Script = load(path)
	return script.new() if script != null else null
