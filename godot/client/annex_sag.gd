# TL1: the Annex's bad light. Each click of the Temp's stapler makes the light of the place it is in sag for a moment,
# yellow-green and lower, and come back. It is drawn by client/annex_shade.gdshader and client/annex_glow.gdshader in the
# materials the floor already has: no mesh, no lamp, no draw call.
#
# The light tells no more and no sooner than the sound. client/temp_view.gd hands over a click only once it is heard here,
# from the host's own click event; everything below comes from that click's host time and place and from the floor, so two
# screens at the same host time show the same, whatever their frame rate.
#
# WHERE: `field`, one dot for a cell and storey, holds how far the light sags at the cell's four corners (nw, ne, se, sw):
# most round the click, less and less from HOLD metres on, nothing REACH metres off. A cell whose middle has no open line to the click, or only one through a
# door, has none at any corner, so nothing shows past a wall, a door or its glass.
# A corner is shared only by the cells that lie open to each other round it: no step in open floor, nothing through a wall.
#
# WHEN: makes_dip() says which clicks make a dip, so that no two are nearer than GAP_S. It looks at the host times of the
# last few seconds' clicks and nothing else. Every client has the same events from the one it began with, so one that
# joined late agrees with the rest, and until it can know (`known`) it leaves the dip out. The sound never waits for this.
extends RefCounted

const Sight = preload("res://sim/sight.gd")
const Floor = preload("res://sim/floor.gd")

const SHADE := "res://client/annex_shade.gdshader"

## The light sags in full as far as HOLD from the click, and not at all from REACH on (m). Chosen on film.
const HOLD := 1.0
const REACH := 6.0
## How much of the light is gone at the deepest, by the click: red, green, blue. More of the blue, least of the green.
## The wall beside him then shows a little under six tenths of its brightness.
const TAKE := Vector3(0.64, 0.48, 0.84)
## A ceiling panel's: it shows nearly white.
const PANEL_TAKE := Vector3(0.68, 0.52, 0.86)
## The same two for the other renderers: they show the same loss of light as a much smaller one (measured on film).
const TAKE_FORWARD := Vector3(0.84, 0.71, 0.96)
const PANEL_TAKE_FORWARD := Vector3(0.84, 0.69, 0.95)
## A dip begins AFTER_S after its click: a sound needs that long from being asked for to the speakers, and the light must
## not be the first to tell. Then down fast, over FALL_S, and slowly back up by LENGTH_S: that is all but over when the next
## may begin (GAP_S), so in a chase the light round him is hardly back before it goes again, and never flashes.
const AFTER_S := 0.07
const FALL_S := 0.07
const LENGTH_S := 0.52
## No two dips begin nearer than this, by the host's clock.
const GAP_S := 0.5
## While clicks come faster than that the count starts again at every whole multiple of this host time.
const ROUND_S := 4.0
const EPS := 1e-6
## The height the open line is judged at, over the storey's floor.
const LINE_Y := 1.6

const S := 2.0
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
## The corners of a cell, in the field's order, and the two sides (into DIRS) that meet there.
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
const MEET: Array[Vector2i] = [Vector2i(3, 0), Vector2i(1, 0), Vector2i(1, 2), Vector2i(3, 2)]

var lv: Level
var field: Image
## How deep the dip is now, 0 to 1 (what the shaders have).
var amount := 0.0
## Every dip begun (tests): its host time.
var begun: Array[float] = []
var _plan: Floor.FloorPlan
var _panel: ShaderMaterial
var _not_mine: Array[ShaderMaterial] = []
var _mats: Array[ShaderMaterial] = []
var _seen := 0
var _tex: ImageTexture
var _from := -INF
var _length := LENGTH_S

## The sag of the floor `level` draws, or null on one that is not the Annex. `not_mine`: materials it leaves alone (the
## Temp's own: he stays as plain to see as ever).
static func begin(level: Level, plan: Floor.FloorPlan, not_mine: Array[ShaderMaterial]) -> RefCounted:
	if level == null or plan == null or not level.has_meta(&"annex"):
		return null
	var k := new()
	k.lv = level
	k._plan = plan
	k._not_mine = not_mine.duplicate()
	k._panel = (level.get_meta(&"annex") as RefCounted).get("mat_panel")
	k.field = Image.create(level.W * 2, level.H, false, Image.FORMAT_RGBA8)
	k.field.fill(Color(0, 0, 0, 0))
	k._tex = ImageTexture.create_from_image(k.field)
	return k

# --- when -----------------------------------------------------------------------------------------------------------

## Whether no click came in the GAP_S before click `i` of `times` (host times, oldest first), all being known from `known`.
static func alone(times: Array[float], i: int, known: float) -> bool:
	return times[i] - GAP_S >= known - EPS and (i == 0 or times[i] - times[i - 1] >= GAP_S - EPS)

## Whether click `i` makes a dip. One that comes alone always does. Of clicks nearer than GAP_S to each other every one
## does that is GAP_S after the last that did, counted from the start of its round of ROUND_S; in a round's last GAP_S
## none begins, so the next round can start without knowing this one.
static func makes_dip(times: Array[float], i: int, known: float) -> bool:
	if alone(times, i, known):
		return true
	var start := floorf((times[i] + EPS) / ROUND_S) * ROUND_S
	if start - 2.0 * GAP_S < known - EPS or times[i] >= start + ROUND_S - GAP_S - EPS:
		return false
	var j := i
	while j > 0 and times[j - 1] >= start - GAP_S - EPS:
		j -= 1
	var last := -INF
	for k in range(j, i + 1):
		if alone(times, k, known) or (times[k] >= start - EPS and times[k] - last >= GAP_S - EPS):
			last = times[k]
	return last == times[i]

## How deep a dip of `length` is `since` seconds after it began: no edge at either end.
static func depth(since: float, length := LENGTH_S) -> float:
	if since <= 0.0 or since >= length:
		return 0.0
	return smoothstep(0.0, FALL_S, since) * (1.0 - smoothstep(FALL_S, length, since))

## What a dip takes at its deepest under a renderer: of the surfaces' light, and of a ceiling panel's.
static func takes(method: String) -> Array[Vector3]:
	if method in ["forward_plus", "mobile"]:
		return [TAKE_FORWARD, PANEL_TAKE_FORWARD]
	return [TAKE, PANEL_TAKE]

# --- where ----------------------------------------------------------------------------------------------------------

## Whether a cell goes on into the next over a side, with no wall, door or rail between.
func _open(level: int, c: Vector2i, side: int) -> bool:
	var to := c + DIRS[side]
	if lv.kind(level, to.x, to.y) == "void":
		return false
	var d := DIRS[side]
	if d.x == 0:
		return str(lv.edges[level].horizontal[(c.y + (1 if d.y > 0 else 0)) * lv.W + c.x]) == "open"
	return str(lv.edges[level].vertical[c.y * (lv.W + 1) + c.x + (1 if d.x > 0 else 0)]) == "open"

## The cells round corner `n` of a cell that lie open to it there, itself among them.
func _round(level: int, c: Vector2i, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [c]
	var i := 0
	var post := c + CORNERS[n]
	while i < out.size():
		var at := out[i]
		i += 1
		for side in 4:
			var to := at + DIRS[side]
			if to.x >= post.x - 1 and to.x <= post.x and to.y >= post.y - 1 and to.y <= post.y and not to in out and _open(level, at, side):
				out.append(to)
	return out

## Whether the straight way from one spot to another goes over open sides only: a hall seen again past a room and its two
## doors is not the same light.
func _stays(from: Vector2, to: Vector2, level: int) -> bool:
	var a := from / S
	var way := to / S - a
	var at := Vector2i(a.floor())
	var end := Vector2i((to / S).floor())
	var turn := Vector2i(signi(end.x - at.x), signi(end.y - at.y))
	while at != end:
		# The next side it crosses, by how far along the way that is.
		var x := INF if at.x == end.x else (at.x + (1 if turn.x > 0 else 0) - a.x) / way.x
		var y := INF if at.y == end.y else (at.y + (1 if turn.y > 0 else 0) - a.y) / way.y
		var d := Vector2i(turn.x, 0) if x < y else Vector2i(0, turn.y)
		if not _open(level, at, DIRS.find(d)):
			return false
		at += d
	return true

## Fills the field for a click at `at` (its feet) on a storey.
func _spread(at: Vector3, level: int) -> void:
	field.fill(Color(0, 0, 0, 0))
	var from := Vector2(at.x, at.z)
	var home := Vector2i((from / S).floor())
	if lv.kind(level, home.x, home.y) == "void":
		return
	var eye := Sight.Point3.make(at.x, level * Level.LH + LINE_Y, at.z, level)
	var n := ceili(REACH / S)
	var lit := {}
	for y in range(home.y - n, home.y + n + 1):
		for x in range(home.x - n, home.x + n + 1):
			var c := Vector2i(x, y)
			if lv.kind(level, x, y) == "void":
				continue
			var mid := (Vector2(c) + Vector2.ONE * 0.5) * S
			if c == home or (_stays(from, mid, level) and Sight.has_line_of_sight(_plan, eye, Sight.Point3.make(mid.x, eye.y, mid.y, level))):
				lit[c] = true
	for c: Vector2i in lit:
		var k: Array[float] = []
		for i in 4:
			var all := _round(level, c, i).all(func(o: Vector2i) -> bool: return lit.has(o))
			var far := (from.distance_to(Vector2(c + CORNERS[i]) * S) - HOLD) / (REACH - HOLD)
			k.append(1.0 - smoothstep(0.0, 1.0, far) if all else 0.0)
		var dot := Color(k[0], k[1], k[2], k[3])
		field.set_pixel(level * lv.W + c.x, c.y, dot)
		# Where the lower storey is open above, its panels hang under the upper one's ceiling.
		if level == 0 and lv.kind(1, c.x, c.y) == "atriumOpen":
			field.set_pixel(lv.W + c.x, c.y, dot)

## How far the light sags at a spot, 0 to 1 of the dip: what the shaders work out from the field (tests).
func at_spot(p: Vector2, level: int) -> float:
	var c := Vector2i((p / S).floor())
	if c.x < 0 or c.y < 0 or c.x >= lv.W or c.y >= lv.H:
		return 0.0
	var k := field.get_pixel(level * lv.W + c.x, c.y)
	var f := p / S - Vector2(c)
	return lerpf(lerpf(k.r, k.g, f.x), lerpf(k.a, k.b, f.x), f.y)

# --- drawing --------------------------------------------------------------------------------------------------------

## A dip for a click that sounds at host time `t`, at `at` on a storey. `late`: how long after the host's own time for it
## that is; the dip is that much shorter, so it ends in time for the next all the same.
func dip(t: float, at: Vector3, level: int, late := 0.0) -> void:
	_from = t + AFTER_S
	_length = LENGTH_S - late
	begun.append(t)
	_spread(at, level)
	_tex.update(field)
	_take_on()

## The light at host time `now`. While the lamps are not simply on there is none, and the one that was on is over.
func show(now: float, lamps_on: bool) -> void:
	if not lamps_on:
		_from = -INF
	_tell(depth(now - _from, _length))

func clear() -> void:
	_from = -INF
	_tell(0.0)

func _tell(k: float) -> void:
	if k == amount:
		return
	amount = k
	for m in _mats:
		m.set_shader_parameter("sag", k)

## The floor's materials, and any made since the last dip.
func _take_on() -> void:
	var take := takes(RenderingServer.get_current_rendering_method())
	for i in range(_seen, lv.panels.size()):
		var m := (lv.panels[i] as Dictionary)["mat"] as ShaderMaterial
		if m == null or m in _not_mine or m in _mats:
			continue
		if m != _panel and m.get_shader_parameter("self_light") == null:
			continue   # not one of annex_shade.gdshader (or its variant with the breakers)
		m.set_shader_parameter("sag_field", _tex)
		m.set_shader_parameter("sag_size", Vector2(lv.W, lv.H))
		m.set_shader_parameter("sag_take", take[1] if m == _panel else take[0])
		_mats.append(m)
	_seen = lv.panels.size()
