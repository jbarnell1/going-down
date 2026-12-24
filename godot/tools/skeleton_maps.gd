# SK1: a top-down picture (one SVG, both storeys side by side) of some Clinic floors on each skeleton, straight from
# the rules' plan. No window.
#   godot --headless --path godot --script res://tools/skeleton_maps.gd -- out=<file.svg> [depth=1] [seeds=a,b,c]
extends SceneTree

const Clinic = preload("res://sim/clinic.gd")
const Floor = preload("res://sim/floor.gd")
const Hides = preload("res://sim/hides.gd")

const C := 9.0
const FILL := {"corridor": "#d9d3c3", "ward": "#8fb3c9", "exam": "#a9c6b0", "station": "#d8a657", "closet": "#b6a2c4", "atrium": "#e6e0a8", "lobby": "#e08f7a"}

func _init() -> void:
	var out := ""
	var depth := 1
	var seeds := PackedStringArray(["seed-0", "seed-1", "seed-2"])
	for a in OS.get_cmdline_user_args():
		match a.get_slice("=", 0):
			"out": out = a.get_slice("=", 1)
			"depth": depth = int(a.get_slice("=", 1))
			"seeds": seeds = a.get_slice("=", 1).split(",")
	if out == "":
		print("out=<file.svg> is needed")
		quit(1)
		return
	var size := Clinic.clinic_size(depth)
	var w := maxi(size.x, size.y) * C
	var col := 2.0 * w + 60.0
	var row := w + 56.0
	var body := PackedStringArray()
	for k in 2:
		var kind: StringName = [Clinic.RING, Clinic.SPINE][k]
		body.append("<text x='%.0f' y='30' font-size='22' font-weight='bold'>%s</text>" % [20.0 + k * col, "Today" if k == 0 else "New: the two streets"])
		for i in seeds.size():
			var p := Clinic.generate_clinic(seeds[i], depth, 0, 0, kind)
			for level in 2:
				_draw(body, p, level, 20.0 + k * col + level * (w + 10.0), 66.0 + i * row)
	var legend := "lift: red block. stair: striped arrow cells. H: hide. X: where the resident starts. White gaps: doors. Pale hatching upstairs: open down to the atrium."
	var full := Vector2(2.0 * col + 20.0, 66.0 + seeds.size() * row + 30.0)
	body.append("<text x='20' y='%.0f' font-size='15'>%s</text>" % [full.y - 14.0, legend])
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		print("cannot write ", out)
		quit(1)
		return
	f.store_string("<svg xmlns='http://www.w3.org/2000/svg' width='%.0f' height='%.0f' viewBox='0 0 %.0f %.0f' font-family='sans-serif'><rect width='100%%' height='100%%' fill='#ffffff'/>%s</svg>\n" % [full.x, full.y, full.x, full.y, "\n".join(body)])
	f.close()
	print("wrote ", out)
	quit(0)

func _draw(body: PackedStringArray, p: Floor.FloorPlan, level: int, ox: float, oy: float) -> void:
	body.append("<text x='%.0f' y='%.0f' font-size='13'>%s, floor %d, %s</text>" % [ox, oy - 6.0, p.seed, p.depth, "upstairs" if level == 1 else "downstairs"])
	body.append("<rect x='%.1f' y='%.1f' width='%.1f' height='%.1f' fill='#3a3a40'/>" % [ox, oy, p.width * C, p.height * C])
	for y in p.height:
		for x in p.width:
			var c := Floor.cell_at(p, level, x, y)
			var fill := ""
			match c:
				Floor.ROOM:
					fill = str(FILL.get(String(p.rooms[Floor.room_id_at(p, level, x, y)].kind), "#cccccc"))
				Floor.CORRIDOR:
					fill = FILL["corridor"]
				Floor.STAIR:
					fill = "#6f6f78" if (x + y) % 2 == 0 else "#a0a0a8"
				Floor.LANDING:
					fill = "#c0392b"
				Floor.ATRIUM_OPEN:
					fill = "#4d4c40" if (x + y) % 2 == 0 else "#57564a"
				_:
					if Floor.is_walkable(p, level, x, y):
						fill = FILL["corridor"]
			if fill != "":
				body.append("<rect x='%.1f' y='%.1f' width='%.1f' height='%.1f' fill='%s'/>" % [ox + x * C, oy + y * C, C + 0.3, C + 0.3, fill])
	# Walls round the rooms, then the doors as gaps in them.
	for r in p.rooms:
		if r.level == level:
			body.append("<rect x='%.1f' y='%.1f' width='%.1f' height='%.1f' fill='none' stroke='#22222a' stroke-width='1.6'/>" % [ox + r.x * C, oy + r.y * C, r.w * C, r.h * C])
	for d in p.doors:
		if d.level != level:
			continue
		var x := ox + maxi(d.ax, d.bx) * C
		var y := oy + maxi(d.ay, d.by) * C
		if d.ax != d.bx:
			body.append("<line x1='%.1f' y1='%.1f' x2='%.1f' y2='%.1f' stroke='#ffffff' stroke-width='3.4'/>" % [x, y + 1.2, x, y + C - 1.2])
		else:
			body.append("<line x1='%.1f' y1='%.1f' x2='%.1f' y2='%.1f' stroke='#ffffff' stroke-width='3.4'/>" % [x + 1.2, y, x + C - 1.2, y])
	for h in Hides.hides_for(p, p.seed):
		if h.level == level:
			body.append("<text x='%.1f' y='%.1f' font-size='7' text-anchor='middle'>H</text>" % [ox + h.inside.x / 200.0 * C, oy + h.inside.y / 200.0 * C + 2.5])
	if p.entity_start.level == level:
		body.append("<text x='%.1f' y='%.1f' font-size='13' font-weight='bold' fill='#b00020' text-anchor='middle'>X</text>" % [ox + (p.entity_start.x + 0.5) * C, oy + (p.entity_start.y + 0.5) * C + 4.5])
