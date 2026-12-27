# The arrows of the crew that was here before (AX1; sim/former_marks.gd says where they lie), drawn as the crew's marks are
# (client/marks_view.gd): the same figure, size and glow. They are older: a grey nobody's marks have, scuffed, a corner gone.
# Where a mark has its player's initial they have a stamp: one bar for desk ONE, two for desk TWO, a drop for the blotter
# (the same signs stand on the signs there, client/dangers/signatures_view.gd). The bars go across the tail: whoever comes to
# a turn sees the arrow from its side, and a bar along it would be a thread from there.
#
# They are not among the marks the host sends: nothing here can be peeled, counted or heard.
extends Node3D

const Floor = preload("res://sim/floor.gd")
const Furniture = preload("res://sim/furniture.gd")
const Former = preload("res://sim/former_marks.gd")
const MarksView = preload("res://client/marks_view.gd")
const Level = preload("res://client/level.gd")

const INK := Color("#918c82")
const WORN := Color("#6f6a61")
const STAMP := Color("#7d1a10")
## The stamps on the paper (64 by 64, its point up): the bars on the tail, the drop on the head, so both have room.
const STAMPS := {
	Former.ONE: [Rect2i(23, 40, 19, 9)],
	Former.TWO: [Rect2i(23, 36, 19, 6), Rect2i(23, 47, 19, 6)],
	Former.BLOT: [Rect2i(31, 13, 3, 3), Rect2i(29, 16, 7, 3), Rect2i(27, 19, 11, 3), Rect2i(25, 22, 15, 6), Rect2i(27, 28, 11, 2), Rect2i(29, 30, 7, 2)],
}
## The same on a sign on the wall, round its middle.
const SIGNS := {
	Former.ONE: [Rect2i(-1, -4, 2, 8)],
	Former.TWO: [Rect2i(-4, -4, 2, 8), Rect2i(2, -4, 2, 8)],
	Former.BLOT: [Rect2i(-1, -4, 2, 2), Rect2i(-2, -2, 4, 2), Rect2i(-3, 0, 6, 2), Rect2i(-4, 2, 8, 1), Rect2i(-3, 3, 6, 1)],
}
## Under a crew's own mark laid on the same spot.
const LOWER := 0.006

## What lies here: Former.arrows' rows, and their pictures in the same order.
var rows: Array[Dictionary] = []
var papers: Array[MeshInstance3D] = []

func lay(plan: Floor.FloorPlan, records: Array, pieces: Array) -> void:
	rows = Former.arrows(plan, records, pieces)
	for row in rows:
		var mi := MeshInstance3D.new()
		mi.name = "Former%d" % papers.size()
		var q := QuadMesh.new()
		q.size = Vector2(0.76, 0.76)
		mi.mesh = q
		mi.material_override = paper(row["signs"], papers.size())
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = MarksView._placement(plan, row)
		mi.position.y -= LOWER
		add_child(mi)
		papers.append(mi)

static func pieces_of(level: Variant, plan: Floor.FloorPlan) -> Array:
	return (level as Level).pieces if level is Level else Furniture.pieces_for(plan)

## The arrow of client/marks_view.gd _paper, worn; `nth` wears each its own way.
static func paper(signs: Array, nth: int) -> StandardMaterial3D:
	var mat := MarksView._paper(INK, "")
	var img := (mat.albedo_texture as ImageTexture).get_image()
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + nth
	for _k in 16:   # scuffs
		var at := Vector2i(rng.randi_range(14, 48), rng.randi_range(12, 54))
		for x in rng.randi_range(3, 9):
			if img.get_pixelv(at + Vector2i(x, x / 3)) == INK:
				img.set_pixelv(at + Vector2i(x, x / 3), WORN)
	# A corner of its tail is gone.
	var side := 1 if rng.randf() < 0.5 else -1
	for y in 7:
		for x in 7 - y:
			img.set_pixel(32 + side * (9 - x), 57 - y, Color.TRANSPARENT)
	for what: String in signs:
		for r: Rect2i in STAMPS[what]:
			img.fill_rect(r, STAMP)
	mat.albedo_texture = ImageTexture.create_from_image(img)
	return mat
