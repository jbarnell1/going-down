# The Prison hub: the fixed floor plan the crew returns to after BANK (docs/floors/prison.md, section 4).
# Rules data only. The plan is hand-laid and the same on every call: no seed, no random draws.
#
# One level (level 0; level 1 is all void). A grid of 2 m cells, 16 wide by 14 tall. Facing east out of
# the lift, from the top (north) of the map:
#
#   row 7      five cells, 2 wide and 1 deep, doors onto the hall at x = 4, 6, 8, 10, 12 (bunk numbers 1..5)
#   row 8      the hall: ten corridor cells (20 m), x = 4..13, mugshot wall at its east end
#   row 9..11  the bank room (x = 4..7, first door on the right of the hall), then three more cells,
#              2 wide and 1 deep, doors at x = 8, 10, 12 (bunk numbers 6..8)
#   row 12     behind the bank counter, x = 4..7: the tellers' side, void (no one walks there; the
#              look draws it behind the glass)
#   x = 3      the lift lobby, one cell, the landing; its door opens east onto the hall
#   x = 1..2   the lift shaft zone (see SHAFT_ZONE), rows 7..9, kept void on both levels
#
# The cells are one cell (2 m) deep so the bunk, along each cell's back wall, is in the door cell: the
# farthest bunk is then 20 m of walking from the lift. Three deep put it at 24 m.
#
# Room kinds are the ones floor.gd's text map already knows: the lobby is &"lobby", the bank room is
# &"ward", each cell is &"closet". Every room is branch &"main"; nothing here is a side branch.
# FloorPlan has no "none" for the entity: entity_start is set to the landing (the same value the
# clinic falls back to), because hash_plan reads it. No entity is ever spawned from it in the hub.
extends RefCounted

const Floor = preload("res://sim/floor.gd")

const PLACE := &"prison"
const CELL_SIZE := 2
const WIDTH := 16
const HEIGHT := 14

## The lift lobby cell, and the hall that leads away from it.
const LANDING_CELL := Vector2i(3, 8)
const HALL_ROW := 8
const HALL_X0 := 4
const HALL_X1 := 13

## The shaft zone reserved for the lift (owner decision V9: the car is 4 m by 4 m). It lies directly west
## of the landing, behind the lobby's west wall, and is void on both levels. The car is centred on the
## landing cell's wall (run.gd car_geometry: the door, and so the line between BANK and DOWN, is in the
## middle of the landing cell), so its 4 m width covers the landing's row and half of each row beside it:
## the zone is 2 cells deep and 3 along the wall. Rect2i position and size, in cells: x 1..2, y 7..9.
const SHAFT_ZONE := Rect2i(1, 7, 2, 3)

## The bank room: x 4..7, y 9..11, door on the hall at (5, 8) / (5, 9). Its south wall is the counter.
const BANK_ROOM := Rect2i(4, 9, 4, 3)
const BANK_DOOR_X := 5
## The tellers' side of the counter, behind the glass: void, not walkable, drawn by the look only.
const TELLER_SIDE := Rect2i(4, 12, 4, 1)
## The way a player at a window faces: south, across the counter, toward the tellers' side.
const COUNTER_FACING := Vector2i(0, 1)

## The four teller windows: the cell you stand on to face each one, numbered 1..4 left to right as you
## face the counter. Facing south your left is east, so window 1 is the east end. The glass is the
## room's south wall (between rows 11 and 12).
const WINDOWS: Array[Vector2i] = [Vector2i(7, 11), Vector2i(6, 11), Vector2i(5, 11), Vector2i(4, 11)]
## What each teller window sells (owner, 17 November): windows 1-2 are the SHOP (one-day items: flares,
## batteries, spare tape, extra marks), windows 3-4 the SKILL TREE (the permanent upgrades). Numbers as
## in WINDOWS (1 is the first).
const SHOP_WINDOWS: Array[int] = [1, 2]
const SKILLS_WINDOWS: Array[int] = [3, 4]
## The face kiosk (owner, 17 November: "a kiosk in the prison that can enable players to change their
## faces, separate from the shop and skill tree"): the stand cell in the hall in front of it, between
## cell 3 (north) and cell 6 (south), on the way from the lift to the farthest bunks. The kiosk stands
## against the hall's wall on the KIOSK_FACING side (the wall of cell 3, beside its door), and stands
## KIOSK_DEPTH_M out from that wall. It is drawn only: no rule collides with it.
const KIOSK := Vector2i(9, 8)
const KIOSK_FACING := Vector2i(0, -1)
const KIOSK_DEPTH_M := 0.4
## The report board: the stand cell in front of it, on the bank room's east wall.
const REPORT_BOARD := Vector2i(7, 9)
## The day board, beside the lift doors, and the mugshot wall at the hall's far end: both stand cells.
const DAY_BOARD := Vector2i(4, 8)
const MUGSHOT_WALL := Vector2i(13, 8)

## Cells in bunk order 1..8: the door-side x of each, and which side of the hall.
## North cells are row 7, south cells row 9: one row deep, so the door cell is also the back row.
const CELL_DOOR_X_NORTH: Array[int] = [4, 6, 8, 10, 12]
const CELL_DOOR_X_SOUTH: Array[int] = [8, 10, 12]
const NORTH_ROWS := Vector2i(7, 1)  # first row, depth
const SOUTH_ROWS := Vector2i(9, 1)

## The longest walk from the lift to any bunk, in metres (the design: quick, bunks close to the lift).
const MAX_BUNK_WALK_M := 20

## G1, the Recreation Room (only with the run flag recreation: prison_plan(true); the deck carries Places.RECREATION).
## The hall runs one cell further east (x = REC_DOOR_X), and the room's door is on the right of that cell, after the
## bank room and the three cells: the room is x 14..19, rows 9..12 (12 m by 8 m), so the plan is REC_WIDTH wide. Every
## bunk, window, board and the kiosk are where they always are. Its three bays stand against the room's south wall,
## numbered 1..3 west to east: REC_BAY_X_M is each bay's middle (metres), REC_BAY_FRONT_Z_M the line of their fronts.
const REC_WIDTH := 20
const REC_ROOM := Rect2i(14, 9, 6, 4)
const REC_DOOR_X := 14
const REC_BAY_X_M: Array[float] = [30.0, 34.0, 38.0]
const REC_BAY_FRONT_Z_M := 24.4
## A bay's footprint (metres): its width along the wall and its depth into the room. Machines build inside it.
const REC_BAY_W_M := 3.2
const REC_BAY_D_M := 1.6
## HS1: the fourth bay, on the room's east wall and facing west, there only when a machine is switched on for it
## (sim/recreation.gd with_recreation). Its front line is REC_EAST_W_M along the wall about REC_EAST_Z_M: narrower than
## the others, so that nobody who plays at bay 3 is nearer to this one.
const REC_EAST_BAY := 3
const REC_EAST_FRONT_X_M := 38.4
const REC_EAST_Z_M := 20.6
const REC_EAST_W_M := 2.4

static func _carve(cells: Array, x: int, y: int, w: int, h: int, k: StringName, width: int = WIDTH) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			cells[yy * width + xx] = k

static func _room(rooms: Array[Floor.Room], kind: StringName, x: int, y: int, w: int, h: int) -> Floor.Room:
	var r := Floor.Room.new()
	r.id = rooms.size()
	r.level = 0
	r.kind = kind
	r.x = x
	r.y = y
	r.w = w
	r.h = h
	r.branch = &"main"
	rooms.append(r)
	return r

## Where each bunk is, in bunk order 1..8 (index 0 is bunk 1): the cell the bunk is drawn in, against
## the cell's back wall (the wall facing its door) in the door's column, where a player stands to climb
## in. The day rules (bed count, wake position) and the look (client/prison_view.gd) both use these.
static func bunk_positions() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in CELL_DOOR_X_NORTH:
		out.append(Vector2i(x, NORTH_ROWS.x))
	for x in CELL_DOOR_X_SOUTH:
		out.append(Vector2i(x, SOUTH_ROWS.x + SOUTH_ROWS.y - 1))
	return out

## The four teller window stand cells, numbered left to right as the player faces the counter.
static func window_positions() -> Array[Vector2i]:
	return WINDOWS.duplicate()

## The face kiosk's stand cell (see KIOSK).
static func kiosk_position() -> Vector2i:
	return KIOSK

## What a player standing on `cell` can use with F: &"shop" or &"skills" at a teller window, &"kiosk"
## at the face kiosk, &"" anywhere else.
static func station_at(cell: Vector2i) -> StringName:
	if cell == KIOSK:
		return &"kiosk"
	var i := WINDOWS.find(cell)
	if i < 0:
		return &""
	if SHOP_WINDOWS.has(i + 1):
		return &"shop"
	if SKILLS_WINDOWS.has(i + 1):
		return &"skills"
	return &""

## G1: whether cell `c` is in the Recreation Room (only meaningful on prison_plan(true)).
static func in_rec_room(c: Vector2i) -> bool:
	return REC_ROOM.has_point(c)

## G1: the front middle of bay `i` (0..2) on the floor, in metres (x, z).
static func rec_bay_front(i: int) -> Vector2:
	if i == REC_EAST_BAY:
		return Vector2(REC_EAST_FRONT_X_M, REC_EAST_Z_M)
	return Vector2(REC_BAY_X_M[i], REC_BAY_FRONT_Z_M)

## HS1: the way bay `i` faces, out into the room (x, z).
static func rec_bay_facing(i: int) -> Vector2:
	return Vector2(-1, 0) if i == REC_EAST_BAY else Vector2(0, -1)

## G1: how far (m, flat) the point (x, z) is from bay `i`'s front line (the bay's whole width, not its middle), so a
## crowd can stand along it.
static func rec_bay_front_dist(i: int, x: float, z: float) -> float:
	if i == REC_EAST_BAY:
		var nz := clampf(z, REC_EAST_Z_M - REC_EAST_W_M * 0.5, REC_EAST_Z_M + REC_EAST_W_M * 0.5)
		return Vector2(x, z).distance_to(Vector2(REC_EAST_FRONT_X_M, nz))
	var half := REC_BAY_W_M * 0.5
	var nx := clampf(x, REC_BAY_X_M[i] - half, REC_BAY_X_M[i] + half)
	return Vector2(x, z).distance_to(Vector2(nx, REC_BAY_FRONT_Z_M))

## The hand-laid plan. Same every call. `recreation` (G1, the run flag; Places.RECREATION in the deck): the hall one
## cell longer and the Recreation Room off it. Without it, the plan is exactly the one recorded.
static func prison_plan(recreation: bool = false) -> Floor.FloorPlan:
	var width := REC_WIDTH if recreation else WIDTH
	var cells: Array[Array] = [[], []]
	for level in 2:
		var c: Array = []
		c.resize(width * HEIGHT)
		c.fill(Floor.VOID)
		cells[level] = c
	var rooms: Array[Floor.Room] = []
	var doors: Array[Floor.Door] = []
	var l0: Array = cells[0]

	# The hall.
	_carve(l0, HALL_X0, HALL_ROW, HALL_X1 - HALL_X0 + 1, 1, Floor.CORRIDOR, width)

	# The lift lobby: one cell, the landing. Door east onto the hall.
	_room(rooms, &"lobby", LANDING_CELL.x, LANDING_CELL.y, 1, 1)
	_carve(l0, LANDING_CELL.x, LANDING_CELL.y, 1, 1, Floor.ROOM, width)
	l0[LANDING_CELL.y * width + LANDING_CELL.x] = Floor.LANDING
	doors.append(Floor.Door.make(0, HALL_X0, HALL_ROW, LANDING_CELL.x, LANDING_CELL.y))

	# The bank room, the first door on the right of the hall.
	_room(rooms, &"ward", BANK_ROOM.position.x, BANK_ROOM.position.y, BANK_ROOM.size.x, BANK_ROOM.size.y)
	_carve(l0, BANK_ROOM.position.x, BANK_ROOM.position.y, BANK_ROOM.size.x, BANK_ROOM.size.y, Floor.ROOM, width)
	doors.append(Floor.Door.make(0, BANK_DOOR_X, HALL_ROW, BANK_DOOR_X, BANK_ROOM.position.y))

	# The cell block: five cells on the left of the hall, three on the right beyond the bank room.
	for x in CELL_DOOR_X_NORTH:
		_room(rooms, &"closet", x, NORTH_ROWS.x, 2, NORTH_ROWS.y)
		_carve(l0, x, NORTH_ROWS.x, 2, NORTH_ROWS.y, Floor.ROOM, width)
		doors.append(Floor.Door.make(0, x, HALL_ROW, x, NORTH_ROWS.x + NORTH_ROWS.y - 1))
	for x in CELL_DOOR_X_SOUTH:
		_room(rooms, &"closet", x, SOUTH_ROWS.x, 2, SOUTH_ROWS.y)
		_carve(l0, x, SOUTH_ROWS.x, 2, SOUTH_ROWS.y, Floor.ROOM, width)
		doors.append(Floor.Door.make(0, x, HALL_ROW, x, SOUTH_ROWS.x))

	# G1: the hall's one more cell, and the Recreation Room on its right (the last room, so every other id is kept).
	if recreation:
		_carve(l0, REC_DOOR_X, HALL_ROW, 1, 1, Floor.CORRIDOR, width)
		_room(rooms, &"rec", REC_ROOM.position.x, REC_ROOM.position.y, REC_ROOM.size.x, REC_ROOM.size.y)
		_carve(l0, REC_ROOM.position.x, REC_ROOM.position.y, REC_ROOM.size.x, REC_ROOM.size.y, Floor.ROOM, width)
		doors.append(Floor.Door.make(0, REC_DOOR_X, HALL_ROW, REC_DOOR_X, REC_ROOM.position.y))

	var plan := Floor.FloorPlan.new()
	plan.place = PLACE
	plan.seed = "prison"
	plan.depth = 0
	plan.width = width
	plan.height = HEIGHT
	plan.cell_size = CELL_SIZE
	plan.cells = cells
	plan.rooms = rooms
	plan.doors = doors
	plan.stairs = []
	plan.landing = Floor.Pos.make(0, LANDING_CELL.x, LANDING_CELL.y)
	plan.entity_start = plan.landing
	plan.sightlines = []
	return plan
