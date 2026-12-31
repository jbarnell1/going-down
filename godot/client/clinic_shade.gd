# AV12: the Clinic's own light and shade (looks only). The lamps the level built were all alike and the walls glowed the
# same everywhere, so the floor read flat. Here a few places are lit on purpose and what lies between them is let go:
#  - LANDMARKS keep a strong lamp: the lift's lobby (as it was), the nurses' station and the bed register (cool), each
#    ward's entrance, the middle of the atrium, and one warm lamp in every room where the bed count's beds stand. All of
#    a room's beds share that one lamp, so it says nothing about who lies in them.
#  - Between them the lamps burn low in stretches a few cells long, and there the building is let go as well: the grime,
#    stains and damp the far side always had, in patches, also in the good part of the floor.
#  - CORRIDORS, away from the lift, go lit pool, dark gap, lit pool: neighbouring lamps out in pairs, walls and ceiling dark
#    with them, at doorways, stairs and turns where the lamps allow. Whoever crosses a gap is an outline against the light
#    beyond; seen flat along the corridor its waxed floor and painted walls give a little of that light back.
#  - The walls', the ceiling's and the furniture's own light (level.gd wall_lit, ceiling_lit) follows the lamps near them.
#  - One lamp, at a ward's entrance, throws shadows, soft where the renderer can: an existing ceiling lamp, always the
#    same one, never picked again as the player walks (level.gd LT1 says why that matters).
#  - Shade where things touch the floor: under beds and furniture and along the walls.
#
# Nothing here is a rule: the rules know no light but the lights out, so no spot on a player's way is darker than the
# far side already was (tests/test_clinic_shade.gd), no lamp is added or taken, and with the lamps out the floor is
# as dark as before. The shade on the floor is soft and hugs what throws it: a dark patch out in the open would pass for a
# danger's mark. A worn tile is pale, never dark, for the same reason.
#
# All of it follows from the plan, the furniture, the lamps the level built and hashes of the floor's seed, so every
# screen draws the same; the level's own random stream is never drawn from. Two small pictures of the floor plan carry
# it to the shaders (no mesh, no draw more): `cs_map`, MAP texels a cell, the lower storey above the upper one: red how
# strong the lamps are there, green how far the place is let go, blue a corridor's gap; `cs_touch`, TOUCH texels a cell: the shade on the floor.
extends RefCounted

const Pace = preload("res://client/build_ahead.gd")
const BedCount = preload("res://sim/dangers/bed_count.gd")
const BedBay = preload("res://sim/dangers/bed_bay.gd")

const S := 2.0
const LH := 3.2
const MAP := 2
const TOUCH := 8
## A lamp's share of its strength as built: at a landmark, in a dim stretch, and the least a lamp keeps.
const LANDMARK := 1.35
const REGISTER := 2.0
const BED_LAMP := 2.6
const DIM := 0.42
## Beside a landmark (within BESIDE cells) a lamp keeps at most this, so the landmark stands out.
const BESIDE := 2.6
const BESIDE_K := 0.5
## No lamp this near (m) to the bed count's register or one of its beds is turned down.
const KEPT := 6.0
## From here on (corruption) the lamps are few and weak already: the dim stretches ease off to FAR_DIM.
const FAR := 0.6
const FAR_DIM := 0.85
## The lobby stays the clean bright hospital: nothing is changed below CLEAN, all of it from CLEAN_TO on.
const CLEAN := 0.10
const CLEAN_TO := 0.20
## How long the lit and the dim stretches are (cells).
const STRETCH := 3.4
## The darkest part of a dim stretch is let go as well: wholly under GONE_ALL of the pattern's 0 to 1, not over GONE_NONE.
const GONE_ALL := 0.22
const GONE_NONE := 0.40
## How far (m) a lamp lifts the walls' own light, and what they keep with no lamp near.
const REACH := 5.0
const LEFT := 0.34
## A corridor is where one is chased, and the Orderly is a dark figure: against a dim wall its outline and the trolley's
## were lost (filmed 30 Dec). So outside the gaps a corridor's lamps keep at least WAY_DIM and its walls WAY_LEFT of their
## own light; the ruin shows in the gaps only, WAY_GONE of it.
const WAY_DIM := 0.40
## The corridors' pattern (round 2): GAPs, stretches of GAP_CELLS cells whose lamps are out, two in a row in each line of
## lamps, between POOLs whose lamps burn strong. So whoever crosses a gap is an outline against the light behind it.
## Levels are not final: change them here only.
const GAP_CELLS := 4
const GAP_LAMP := 0.14    # a lamp in a gap, as a share of its strength as built: out but for a glimmer in the tube
const GAP_PANEL := 0.15   # how bright its panel looks: like the panels the level built dead
const GAP_WALL := 0.20    # what the walls and the ceiling in a gap keep of their own light
## In a gap the waxed floor and the glossy walls give back a little of the light beyond, seen flat along them and not from
## near by: so legs and trolley stay an outline, and so does whoever stands before a second gap farther on.
## It goes out with the lamps (level.gd lit_furniture sets `emit` with the walls' light).
const GAP_GLEAM := 0.46   # the floor
const WALL_GLEAM := 0.42  # the painted walls
const TOP_GLEAM := 0.55   # the ceiling, of the light on the floor beyond: he is taller than the eye, his head is seen against it
const TOP_FLAT := 6.0     # only some way off, where it is seen nearly edge on; none in a gap itself
const FLOOR_FLAT := 5.0   # how fast that fades as one looks less flat along the floor
const WALL_FLAT := 4.0    # and along the walls: slower, for whoever looks from one side of the corridor to the other
const POOL_GLEAM := 0.5   # the share of it in the pools beside the gap
const POOL_LAMP := 1.1    # a lamp that ends a gap
const POOL_FAR := 0.4     # and so much more far from the lift, where the walls have little light of their own
const POOL_BARE := 0.7    # but no stronger than built where a corridor ends beyond this corruption
const POOL_WALL := 1.3    # and the walls' own light round it, at least
const POOL_CELLS := 3     # a pool is at least this long, from gap to gap
const POOL_LONG := 4      # and as little longer than this as the corridor allows (_rhythm)
const POOL_REACH := 3     # cells from a gap's end within which its strong lamps are
const POOL_LINE := 2      # cells the corridor runs straight on past a gap, both ways: the light one is seen against
const SIDE_FROM := 2      # from so many cells beyond a gap on, one sees past the corridor's open corners as well
const REASON := 6.0       # how much a gap at a doorway, the stairs or a turn is worth against an even rhythm
const GAP_FROM_LIFT := 8  # no gap within this many cells' walk of the lift
const GAP_FROM_HIDE := 4.0   # m from the front of a hiding place in a corridor
const WAY_ROOM := 0.80    # a room's lamp right by a corridor
const WAY_NEAR := 0.6     # a lamp two cells off a corridor
const WAY_LEFT := 0.90    # the walls' own light in a corridor, outside the gaps
const WAY_GONE := 0.45    # how much of the ruin shows in a gap
## AV14: how dark the whole floor is, on top of the pattern above and in both renderers: the share that is left of the light
## walls, ceiling and furniture have of their own, and of the lamps, by the lift (NEAR) and from the middle of the floor on
## (DEEP); in between it goes by the corruption, MIDDLE_FROM to MIDDLE_TO. Change the floor's darkness here only.
const MIDDLE_FROM := 0.10
const MIDDLE_TO := 0.42
const OWN_NEAR := 0.22
const OWN_DEEP := 0.07
const CEILING := 0.80       # the ceiling's, as a share of the walls'
const LAMPS_NEAR := 0.65
const LAMPS_DEEP := 0.22
const LAMPS_FAR := 0.90     # on the far side, where the level built them few and weak already
## The lamps that end a gap and those at the wards' entrances, and the walls round a gap's ends: the few pools that stay.
const POOLS := 1.05
const POOL_OWN := 0.12
const THING := 0.75         # the furniture's own light, at least (the pale beds; it fades with the corruption as it did)
## The walls a gap's corridor ends in keep more: against them one sees who stands in the way.
const END_OWN := 0.50
## How wide the lamps throw (degrees from straight down, Level.LAMP_ANGLE as built): narrower, so that they light the floor
## and the foot of the walls and leave the walls above and the stretch to the next lamp alone.
const CONE_NEAR := 60.0
const CONE_DEEP := 50.0
const CONE_POOL := 67.0      # the lamps that end a gap: the walls behind whoever stands in it are lit
const CONE_SOFT := 1.0
## Light behind whoever stands in the deep part: here and there one of the lamps that hang there anyway burns strong and as
## wide as it was built, so that it lights the walls round it and a dark figure before them is an outline. Which ones is
## drawn from the floor's seed: in a corridor after BACK_LEAST to BACK_MOST lamps since the last, never by a rule one could
## learn, and in a room. From this corruption on; nearer the lift the walls carry an outline by themselves.
const BACK_FROM := 0.34    # in a corridor
const BACK_IN := 0.22      # in a room
const BACK_LEAST := 2
const BACK_MOST := 4
const BACK := 1.0         # its strength (the level built the lamps by the lift about 0.9, the far ones about 0.45)
const BACK_ROOM := 0.85   # and in a room
const BACK_AREA := 10     # one in a room for each so many of its cells, one at least
## In that part the waxed floor gives back this much (as GAP_GLEAM) of the light beyond: one sees it from a few
## metres off only, flat along the floor, and legs and trolley before it.
const DEEP_GLEAM := 0.6
## With the lamps out the ceiling keeps this share of what it has left then (Level.CEILING_DARK).
const CEILING_NIGHT := 0.08
## And the emergency lamps burn this much of what they did: darker lit, darker out.
const EMERGENCY := 0.36
## The light each player has round them in the dark (client/main.gd near_light_gain) is this much of what it is elsewhere:
## enough to see one's hands and the next wall by. With the lamps on it is out anyway.
const NEAR_LIGHT := 0.6
## `cs_map` red holds 0 to this.
const MOST := 2.0
## A let-go place reads as if it were this far from the lift (corruption).
const LET_GO := 0.66
const COOL := Color(0.80, 0.93, 1.0)
const WARM := Color(1.0, 0.83, 0.58)
## The shade under a thing, and how far it runs out from it (m).
const UNDER := 0.38
const OUT := 0.42
const BY_WALL := 0.66
## Forward+ shows the light walls and ceiling have of their own much paler than Compatibility does. There, and only there
## (own_share), they keep this share of it with the lamps on.
const FPLUS_WALLS := 0.50
const FPLUS_CEILING := 0.40
const FPLUS_LAMPS := 0.65    # and the lamps this share
const FPLUS_GLEAM := 0.30    # and what waxed floors and glossy walls give back, which turned white there
## And the ceiling keeps this share of what it has left with the lamps out (Level.CEILING_DARK), Forward+ only as well
## (dark_share): there it hardly fell in the blackout. It comes in as the lamps go; with them on it does nothing.
const FPLUS_CEILING_DARK := 0.03
## The shadow lamp's size (m, Forward+ only: how soft its shadows get with distance).
const LAMP_SIZE := 0.22

const _SURFACE_HEAD := """
uniform sampler2D cs_map : filter_linear, repeat_disable, hint_default_white;
uniform sampler2D cs_touch : filter_linear, repeat_disable, hint_default_white;
uniform vec2 cs_area = vec2(1.0);
uniform float cs_dark = 0.0;
uniform float cs_own = 1.0;
uniform float cs_night = 1.0;
uniform float cs_day = 1.0;
uniform float cs_gleam = 0.0;
uniform vec2 cs_flat = vec2(%.1f, %.1f);
uniform float emit = 0.0;
""" % [FLOOR_FLAT, WALL_FLAT]

const _HERE := """
// x: the lamps' strength here (1 as built), y: how far the place is let go. Read a little off the surface, on its own side.
vec2 cs_here(vec3 p, vec3 n) {
	float storey = clamp(floor((p.y + n.y * 0.05) / 3.2), 0.0, 1.0);
	vec2 at = clamp((p.xz + n.xz * 0.33) / cs_area, 0.0, 1.0);
	vec2 v = texture(cs_map, vec2(at.x, (at.y + storey) * 0.5)).rg;
	// Its edge is ragged, never a straight line across a corridor.
	float edge = 4.0 * v.y * (1.0 - v.y);
	if (edge > 0.02) {
		vec3 q = p * 1.9;
		v.y = clamp(v.y + 0.38 * edge * (sin(q.x * 1.3 + q.y * 2.1 + 1.7 * sin(q.z * 0.9)) * sin(q.z * 1.1 - q.y * 1.4 + 1.3 * sin(q.x * 0.7 + 2.0))), 0.0, 1.0);
	}
	return vec2(v.x * %.2f, v.y);
}
""" % MOST

## Furniture keeps THING of its own light at least, so beds and trolleys stand off the dark walls behind them; not in a gap.
const _THING := """
float cs_thing(vec3 p) {
	float storey = clamp(floor((p.y + 0.05) / 3.2), 0.0, 1.0);
	float gap = smoothstep(0.7, 0.95, texture(cs_map, vec2(clamp(p.x / cs_area.x, 0.0, 1.0), (clamp(p.z / cs_area.y, 0.0, 1.0) + storey) * 0.5)).b);
	return max(cs_here(p, vec3(0.0, 1.0, 0.0)).x, %.2f * (1.0 - gap));
}
""" % THING

const _SURFACE_BODY := """
float cs_shade(vec3 p) {
	float storey = clamp(floor((p.y + 0.05) / 3.2), 0.0, 1.0);
	return texture(cs_touch, vec2(p.x / cs_area.x, (clamp(p.z / cs_area.y, 0.0, 1.0) + storey) * 0.5)).r;
}

// The waxed floor of a corridor's gap, seen flat along it: the light beyond, broken up a little by the wear. Its glossy
// painted walls do the same.
vec3 cs_shine(vec3 p, vec3 n, float up) {
	float storey = clamp(floor((p.y + 0.05) / 3.2), 0.0, 1.0);
	vec2 at = clamp((p.xz + n.xz * 0.33) / cs_area, 0.0, 1.0);
	float here = texture(cs_map, vec2(at.x, (at.y + storey) * 0.5)).b;
	if (n.y < -0.5) {
		return vec3(0.90, 1.02, 1.05) * cs_gleam * emit * here * (1.0 - smoothstep(0.7, 0.95, here)) * pow(1.0 - clamp(up, 0.0, 1.0), %.1f);
	}
	float flat_ = pow(1.0 - clamp(up, 0.0, 1.0), n.y > 0.5 ? cs_flat.x : cs_flat.y);
	return vec3(0.90, 1.02, 1.05) * cs_gleam * emit * here * flat_ * (0.75 + 0.5 * wn((p.xz + p.y) * 1.3));
}

// 1 on a corridor's own surfaces, 0 on a room's.
float cs_way(vec3 p, vec3 n) {
	float storey = clamp(floor((p.y + n.y * 0.05) / 3.2), 0.0, 1.0);
	vec2 at = clamp((p.xz + n.xz * 0.33) / cs_area, 0.0, 1.0);
	return step(0.5, texture(cs_map, vec2(at.x, (at.y + storey) * 0.5)).a);
}

// What the years did here. `t` how corrupt the spot reads, `gone` how far it is let go, `way` whether in a corridor.
vec3 cs_worn(vec3 c, float t, float gone, float way) {
	float px = max(length(dFdx(wpos)), length(dFdy(wpos)));
	if (wnorm.y > 0.5) {
		float touch = cs_shade(wpos);
		if (tile_wear > 0.0 && wear <= 0.0) {
			// Here and there a cluster of tiles with corners knocked off and bites out of their edges: pale screed, a faint
			// shadow at the break. More along the walls, where trolleys ran. The joints and all other tiles stay as they are.
			float a = clamp(smoothstep(0.16, 0.6, t) + (1.0 - touch) * 0.6 * smoothstep(0.1, 0.3, t), 0.0, 1.0);
			float cluster = smoothstep(0.80 - 0.26 * a, 0.92 - 0.26 * a, wn(wpos.xz * 0.6 + 23.0));
			float broken = 0.0;
			float lip = 0.0;
			if (cluster > 0.0) {
				vec2 tile = wpos.xz * 2.0;
				float rough = (wn(wpos.xz * 24.0) - 0.5) * 0.03;
				// A corner off one tile of the four that meet.
				vec2 corner = floor(tile + 0.5);
				vec2 off = (tile - corner) * 0.5;
				vec2 way = vec2(wh(corner + 31.0) > 0.5 ? 1.0 : -1.0, wh(corner + 47.0) > 0.5 ? 1.0 : -1.0);
				float in_ = 1.0;
				if (wh(corner + 5.0) < 0.65 * cluster && off.x * way.x > 0.0 && off.y * way.y > 0.0) {
					in_ = (abs(off.x) * (0.7 + 0.6 * wh(corner + 3.0)) + abs(off.y)) - (0.10 + 0.16 * wh(corner + 9.0)) + rough;
				}
				// A bite out of an edge.
				vec2 id = floor(tile);
				vec2 q = fract(tile);
				if (wh(id + 61.0) < 0.6 * cluster) {
					float where = 0.25 + 0.5 * wh(id + 71.0);
					vec2 at = wh(id + 81.0) > 0.5 ? vec2(where, 0.0) : vec2(0.0, where);
					in_ = min(in_, length((q - at) * 0.5) - (0.05 + 0.07 * wh(id + 91.0)) + rough);
				}
				broken = 1.0 - smoothstep(0.0, 0.006 + px, in_);
				lip = broken * smoothstep(-0.03 - px, 0.0, in_);
			}
			vec3 screed = vec3(0.60, 0.57, 0.49) * (0.82 + 0.3 * wn(wpos.xz * 26.0));
			c = mix(c, max(screed, c), broken * 0.9);
			c *= 1.0 - 0.28 * lip;
		}
		return c * touch;
	}
	if (wnorm.y < -0.5) {
		// Damp over many tiles at once (one ringed tile alone is a danger's mark).
		return c * mix(vec3(1.0), vec3(0.72, 0.67, 0.55), gone * smoothstep(0.35, 0.7, wf(wpos.xz * 0.7 + 31.0)));
	}
	float up = mod(wpos.y, 3.2);
	// The wall's foot, everywhere; dirt climbs it where the place is let go.
	c *= mix(0.62, 1.0, smoothstep(0.0, 0.22, up));
	if (gone > 0.02 && wear <= 0.0) {
		float side = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
		vec2 p = vec2(side + floor(dot(wpos.xz, abs(wnorm.xz)) * 0.5 + 0.5) * 13.7 + (wnorm.x + wnorm.z) * 5.3, up + floor(wpos.y / 3.2) * 11.0);
		// Water from the ceiling down, a tide line at its foot.
		float from_top = 3.2 - up;
		float ran = gone * (0.25 + 2.7 * pow(wn(vec2(p.x * 1.1, 3.7)), 1.6)) + 0.12 * (wn(vec2(p.x * 7.0, 9.1)) - 0.5);
		float soft = 0.25;
		if (way > 0.5) {
			// In a corridor one looks flat along it, and a smooth front reads as a disc: there it hangs in uneven tongues and
			// thin runs, with an edge that frays.
			ran = gone * (0.12 + 1.5 * wn(vec2(p.x * 1.7, 3.7)) * wn(vec2(p.x * 0.6, 21.0)) + 0.9 * pow(wn(vec2(p.x * 5.3, 13.0)), 2.0) + 1.1 * pow(wn(vec2(p.x * 15.0, 9.1)), 4.0));
			ran += 0.22 * gone * (wf(p * vec2(4.0, 1.6) + 7.0) - 0.5);
			soft = 0.10 + 0.5 * gone * wn(vec2(p.x * 2.9, 33.0));
		}
		float wet = 1.0 - smoothstep(ran - soft, ran, from_top);
		float tide = (1.0 - smoothstep(0.0, 0.14 + px, abs(from_top - ran + 0.12))) * smoothstep(0.1, 0.4, ran);
		// The paint off in patches, down to the plaster.
		float f = wf(p * vec2(0.95, 0.8)) + 0.08 * wet + 0.06 * smoothstep(0.7, 0.05, up);
		float at = mix(0.88, 0.60, gone);
		float bare = smoothstep(at, at + 0.03 + px, f);
		c = mix(c, vec3(0.46, 0.43, 0.36) * (0.78 + 0.35 * wn(p * 9.0)), bare);
		c *= mix(vec3(1.0), vec3(0.70, 0.61, 0.45), wet * (0.55 + 0.45 * wn(vec2(p.x * 10.0, up * 0.7))) * 0.9);
		c *= 1.0 - tide * vec3(0.14, 0.18, 0.24);
		c *= 1.0 - gone * 0.4 * smoothstep(0.55, 0.0, up + 0.35 * wn(vec2(p.x * 3.0, 1.0)));
	}
	return c;
}
""" % TOP_FLAT

## Where the additions go into the shared shaders' own text: [what is there, what stands there instead]. Were a line gone
## from the shared shader, the floor would keep that shader as it is (spliced, and tests/test_clinic_shade.gd).
const SURFACE_AT: Array = [
	["\nvoid fragment() {", "\n%s\nvoid fragment() {"],
	["\tfloat t = COLOR.r;\n", "\tvec2 cs = cs_here(wpos, wnorm);\n\tfloat way = abs(wnorm.y) < 0.5 ? cs_way(wpos, wnorm) : 0.0;\n\tfloat t = max(COLOR.r, cs.y * %.2f);\n" % LET_GO],
	["\tc = mix(c, c * st.rgb * 1.15, k);\n", "\tc = mix(c, c * st.rgb * 1.15, k * (1.0 - way));\n"],
	["\tALBEDO = c;\n", "\tif (wear <= 0.0 || COLOR.a >= 0.5) {\n\t\tc = cs_worn(c, t, cs.y, way);\n\t}\n\tALBEDO = c;\n"],
	["\tEMISSION = c * self_light * max(1.0 - dirt * self_dirt, piece);", "\tEMISSION = c * (min(self_light, cs_dark) * mix(cs_night, cs.x * cs_own, clamp((self_light - cs_dark) / cs_day, 0.0, 1.0)) + max(self_light - cs_dark, 0.0) * cs.x * cs_own) * max(1.0 - dirt * self_dirt, piece);\n\tif (cs_gleam > 0.0) {\n\t\tEMISSION += cs_shine(wpos, wnorm, abs(dot(normalize(NORMAL), normalize(VIEW))));\n\t}"],
]
const PROP_AT: Array = [
	["\nvoid fragment() {", "\n%s\nvoid fragment() {"],
	["\tEMISSION = c * emit;\n", "\tEMISSION = c * emit * cs_own * cs_thing(wpos);\n"],
]

## Tests and before-and-after pictures only: leaves the Clinic as the level built it.
static var off := false
static var _made := {}

var lv: Level
var _seed := 0
## Per storey and cell (level * W * H + y * W + x): the lit stretches (0 dim, 1 lit) and how far the place is let go.
var lit := PackedFloat32Array()
var _gone := PackedFloat32Array()   # per texel of the map
var _amount := PackedFloat32Array()
## Per cell with a lamp's fitting: the cells its light reaches (_seen_from).
var _reach := {}
## The lamps: {i, level, cell, t, region, steady, panel, built (its strength as built), col, k (its share now), what}.
var lamps: Array[Dictionary] = []
## The lamp that throws shadows (index into the level's lamps), -1 for none.
var shadow_lamp := -1
## The corridors' gaps (_pick_gaps): {level, axis, from, wide, cells, why, out, strong (numbers in `lamps`)}.
var gaps: Array[Dictionary] = []
var _corridors: Array[Dictionary] = []
var _touch := PackedByteArray()
var _map := PackedByteArray()
var map_tex: ImageTexture = null
var touch_tex: ImageTexture = null
var _set := PackedFloat32Array()
var _told := ""
var _lit := false
## Counted up by every know(): work begun for an older one stops at its next pause.
var _turn := 0
## Where nothing is let go: [level, x, z, radius].
var _kept: Array = []

# --- the shaders ---------------------------------------------------------------------------------------------------

## A shared shader with this file's lines in it, made once; the shared one itself if a line it hangs on is not there.
static func spliced(path: String, head: String, at: Array) -> Shader:
	if _made.has(path):
		return _made[path]
	var from := Level._shader(path)
	var code := from.code.replace("\r\n", "\n")
	for a: Array in at:
		if code.count(a[0]) != 1:
			push_warning("clinic_shade: %s has no longer one line '%s'" % [path, str(a[0]).strip_edges()])
			_made[path] = from
			return from
		code = code.replace(a[0], (a[1] as String).replace("%s", head))
	var sh := Shader.new()
	sh.code = code
	_made[path] = sh
	return sh

static func surface_shader() -> Shader:
	return spliced("res://client/surface.gdshader", _SURFACE_HEAD + _HERE + _SURFACE_BODY, SURFACE_AT)

static func prop_shader() -> Shader:
	return spliced("res://client/prop.gdshader", "uniform sampler2D cs_map : filter_linear, repeat_disable, hint_default_white;\nuniform vec2 cs_area = vec2(1.0);\nuniform float cs_own = 1.0;\n" + _HERE + _THING, PROP_AT)

# --- in order ------------------------------------------------------------------------------------------------------

static func of(level: Variant) -> RefCounted:
	return level.get_meta(&"clinic_shade") if level is Level and (level as Level).has_meta(&"clinic_shade") else null

## Before the lamps are built (client/clinic_dress.gd build, which may stop between frames): what the plan and the
## furniture say.
static func prepare(level: Level) -> void:
	if off or str(level.plan.get("place", "clinic")) != "clinic" or of(level) != null:
		return
	var k := new()
	k.lv = level
	k._seed = hash("%s:%s:shade" % [str(level.plan.get("seed", "")), str(level.plan.get("depth", 0))])
	await k._stretches()
	if Pace.due(): await Pace.next()
	await k._touches()
	if Pace.due(): await Pace.next()
	await k._stretches_of_way()
	level.set_meta(&"clinic_shade", k)

## Once the lamps stand (client/clinic_floor_dress.gd build): each lamp's share, the one that throws shadows, the map,
## and the materials that read it. Once a floor. It may stop between frames: nothing of the level is drawn before it stands.
static func light(level: Level) -> void:
	var k: RefCounted = of(level)
	if k == null or bool(k._lit):
		return
	k._lit = true
	k._index_lamps()
	if Pace.due(): await Pace.next()
	await k._landmarks([], [])
	await k._apply()
	await k._bake()
	if Pace.due(): await Pace.next()
	surface_shader()   # (put together once a session)
	if Pace.due(): await Pace.next()
	prop_shader()
	if Pace.due(): await Pace.next()
	await k._materials()
	if Pace.due(): await Pace.next()

## The bed count is known (client/clinic_floor_dress.gd keep_clear, with the doors still shut): its register and its beds
## are landmarks, and they stand on the floor.
static func know(level: Variant, block: Variant) -> void:
	var k: RefCounted = of(level)
	if k == null or k.map_tex == null or not block is Dictionary:
		return
	var beds: Array = []
	var desks: Array = []
	for r: Variant in (block as Dictionary).get("r", []):
		if r is Dictionary and str(r.get("kind", "")) == "bed_count":
			(desks if BedCount.is_register(r) else beds).append([clampi(int(r["level"]), 0, 1), float(r["x"]), float(r["z"]), float(r["yaw"])])
	var sig := str([beds, desks])
	if (beds.is_empty() and desks.is_empty()) or sig == str(k._told):
		return
	k._told = sig
	# Told again while this one waits: that one starts from the plan as well and does all of it, and this one stops there.
	k._turn += 1
	var turn := int(k._turn)
	for b: Array in beds:
		var box := BedBay.box(b[1], b[2], b[3])
		k._press(int(b[0]), Rect2(box[0], box[1], box[2] - box[0], box[3] - box[1]).grow(-0.08), UNDER)
	for d: Array in desks:
		var n := Vector2(roundf(sin(d[3])), roundf(cos(d[3])))
		var c := Vector2(d[1], d[2]) + n * BedCount.DESK_DEEP * 0.5
		k._press(int(d[0]), Rect2(c, Vector2.ZERO).grow(BedCount.DESK_DEEP * 0.5), UNDER)
	for part: Callable in [k._landmarks.bind(beds, desks), k._apply, k._bake]:
		if Pace.due(): await Pace.next()
		if turn == int(k._turn):
			await part.call()
	if turn == int(k._turn):
		k.touch_tex.update(k._touch_image())

# --- the plan's part -----------------------------------------------------------------------------------------------

func _rand(a: int, b: int, salt: int) -> float:
	var x := (_seed ^ (a * 73856093) ^ (b * 19349663) ^ (salt * 83492791)) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (((x >> 16) ^ x) * 0x45d9f3b) & 0xFFFFFFFF
	x = (x >> 16) ^ x
	return float(x & 0xFFFFFF) / float(0x1000000)

func _noise(x: float, y: float, salt: int) -> float:
	var xi := floori(x)
	var yi := floori(y)
	var fx := smoothstep(0.0, 1.0, x - xi)
	var fy := smoothstep(0.0, 1.0, y - yi)
	return lerpf(lerpf(_rand(xi, yi, salt), _rand(xi + 1, yi, salt), fx), lerpf(_rand(xi, yi + 1, salt), _rand(xi + 1, yi + 1, salt), fx), fy)

## What is left of a thing at corruption t that has the share `near` by the lift and `deep` from the middle on.
static func dimmed(near: float, deep: float, t: float) -> float:
	return lerpf(near, deep, smoothstep(MIDDLE_FROM, MIDDLE_TO, t))

## How far this file goes at corruption t: not at all in the lobby.
static func amount(t: float) -> float:
	return smoothstep(CLEAN, CLEAN_TO, t)

# --- the corridors' gaps and pools ---------------------------------------------------------------------------------

func _way(level: int, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < lv.W and c.y < lv.H and lv.kind(level, c.x, c.y) == "corridor"

func _goes(level: int, c: Vector2i, v: Vector2i) -> bool:
	return _way(level, c) and _way(level, c + v) and not _edge(level, c.x, c.y, v) in ["wall", "door"]

## The corridors, each a straight line of cells one or two wide: {level, axis, cells (how many of them a gap could be in),
## could: the stretches of GAP_CELLS cells a gap could be}. A stretch: {level, axis, from, wide, cells, why, i (where along
## the line), lamps (where lamps hang in it), next (where the first ones beyond it hang, in each line of lamps), by (all
## within POOL_REACH), round (the cells no gap of another corridor may touch), ends, line, chance}. All of it by the plan alone.
func _stretches_of_way() -> void:
	var lines := {}
	var hides: Array = []
	for h in lv.hides:
		var front := Vector2(h.front) * 0.01
		if _way(int(h.level), Vector2i(floori(front.x / S), floori(front.y / S))):
			hides.append([int(h.level), front])
	for level in 2:
		for y in lv.H:
			if Pace.due(): await Pace.next()
			for x in lv.W:
				for axis: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					var from := Vector2i(x, y)
					if not _way(level, from) or not _runs(level, from, axis, GAP_CELLS):
						continue
					var side := Vector2i(axis.y, axis.x)
					var wide := _beside(level, from, axis, side)
					if _beside(level, from, axis, -side) or (wide and _beside(level, from + side, axis, side)):
						continue   # its other half starts it, or it is a hall
					var first := from
					while _goes(level, first, -axis):
						first -= axis
					var key := [level, axis, first]
					if not lines.has(key):
						var n := 0
						var c := first
						while true:
							n += int(_may_be_dark(level, c))
							if not _goes(level, c, axis):
								break
							c += axis
						lines[key] = {"level": level, "axis": axis, "first": first, "cells": n, "could": [] as Array[Dictionary]}
					var g := {"level": level, "axis": axis, "from": from, "wide": wide, "i": (from - first).x + (from - first).y}
					var cells: Array[Vector2i] = []
					for i in GAP_CELLS:
						cells.append(from + axis * i)
						if wide:
							cells.append(from + axis * i + side)
					g["cells"] = cells
					if _clear(g, hides):
						(lines[key].could as Array).append(g)
					if Pace.due(): await Pace.next()
	_corridors.clear()
	for key: Array in lines:
		_corridors.append(lines[key])
	_corridors.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		return p.cells > q.cells if p.cells != q.cells else str([p.level, p.axis, p.first]) < str([q.level, q.axis, q.first]))
	# What a figure in any of them is seen against at its ends stays light: no gap of another corridor goes there.
	var seen := {}
	for w in _corridors:
		for g: Dictionary in w.could:
			if Pace.due(): await Pace.next()
			g["ends"] = _ends_of(g)
			for c: Vector2i in g.ends:
				seen[lv.pidx(int(g.level), c.x, c.y)] = true
	for w in _corridors:
		if Pace.due(): await Pace.next()
		w.could = (w.could as Array[Dictionary]).filter(func(g: Dictionary) -> bool:
			return not (g.cells as Array).any(func(c: Vector2i) -> bool: return seen.has(lv.pidx(int(g.level), c.x, c.y))))
		for g: Dictionary in w.could:
			if Pace.due(): await Pace.next()
			_measure(g)

func _may_be_dark(level: int, c: Vector2i) -> bool:
	return lv.dist[lv.pidx(level, c.x, c.y)] >= GAP_FROM_LIFT and lv.corruption(level, c.x, c.y) >= CLEAN_TO

## Not by the lift nor in front of a hiding place, and the corridor runs on past both ends.
func _clear(g: Dictionary, hides: Array) -> bool:
	var level := int(g.level)
	for c: Vector2i in g.cells:
		if not _may_be_dark(level, c):
			return false
		for h: Array in hides:
			if int(h[0]) == level and (h[1] as Vector2).distance_to((Vector2(c) + Vector2(0.5, 0.5)) * S) < GAP_FROM_HIDE:
				return false
	var axis: Vector2i = g.axis
	var from: Vector2i = g.from
	return _runs(level, from, -axis, POOL_LINE + 1) and _runs(level, from + axis * (GAP_CELLS - 1), axis, POOL_LINE + 1)

func _measure(g: Dictionary) -> void:
	var level := int(g.level)
	var axis: Vector2i = g.axis
	var side := Vector2i(axis.y, axis.x)
	var cells: Array[Vector2i] = g.cells
	g["why"] = _reason(level, cells, axis)
	g["chance"] = _rand((g.from as Vector2i).x + level * 97, (g.from as Vector2i).y, 11 + axis.x)
	g["line"] = _line(g, 99)
	var hang: Array[int] = []
	for c in cells:
		if lv._want_panel(level, c.x, c.y):
			hang.append(lv.pidx(level, c.x, c.y))
	g["lamps"] = hang
	var next: Array[int] = []
	for lane in (2 if g.wide else 1):
		for v: Vector2i in [axis, -axis]:
			var c: Vector2i = g.from as Vector2i + side * lane + (axis * GAP_CELLS if v == axis else -axis)
			while _way(level, c):
				if lv._want_panel(level, c.x, c.y):
					next.append(lv.pidx(level, c.x, c.y))
					break
				if not _goes(level, c, v):
					break
				c += v
	g["next"] = next
	var by: Array[int] = []
	var round_: Array[int] = []
	for c in _around(level, cells, [] as Array[Vector2i], POOL_REACH):
		var id := lv.pidx(level, c.x, c.y)
		round_.append(id)
		if not cells.has(c) and lv._want_panel(level, c.x, c.y):
			by.append(id)
	g["by"] = by
	g["round"] = round_

func _runs(level: int, from: Vector2i, axis: Vector2i, n: int) -> bool:
	for i in n - 1:
		if not _goes(level, from + axis * i, axis):
			return false
	return true

func _beside(level: int, from: Vector2i, axis: Vector2i, side: Vector2i) -> bool:
	for i in GAP_CELLS:
		if not _goes(level, from + axis * i, side):
			return false
	return _runs(level, from + side, axis, GAP_CELLS)

## Why one would hesitate there: a doorway, the stairs or a way off to the side; "" for none.
func _reason(level: int, cells: Array[Vector2i], axis: Vector2i) -> String:
	var side := Vector2i(axis.y, axis.x)
	for c in cells:
		for v: Vector2i in [side, -side]:
			var o := c + v
			if o.x < 0 or o.y < 0 or o.x >= lv.W or o.y >= lv.H or cells.has(o):
				continue
			var e := _edge(level, c.x, c.y, v)
			if e == "door":
				return "door"
			if e != "wall" and lv.kind(level, o.x, o.y) == "stair":
				return "stairs"
			if e != "wall" and _way(level, o):
				return "turn"
	return ""

## The corridor cells within `most` steps of `start`, not through `shut`.
func _around(level: int, start: Array[Vector2i], shut: Array[Vector2i], most: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = start.duplicate()
	var from := 0
	for ring in most:
		var to := out.size()
		for n in range(from, to):
			for v: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p := out[n] + v
				if _goes(level, out[n], v) and not out.has(p) and not shut.has(p):
					out.append(p)
		from = to
	return out

## Picks the gaps, corridor by corridor, the longest first: as even a rhythm of gaps and pools as its lamps allow. In a gap
## no lamp of `keep` hangs (the shadow lamp, the register's and the beds'); the first lamps beyond it both ways burn. One
## or both of its own may be built dead: then only the walls and the ceiling have to follow.
func _pick_gaps(keep: Dictionary) -> void:
	var turn := _turn
	gaps.clear()
	var at := {}   # where a corridor's lamp hangs -> its number in `lamps`
	for n in lamps.size():
		if int(lamps[n].region) == -2:
			var c: Vector2i = lamps[n].cell
			at[lv.pidx(int(lamps[n].level), c.x, c.y)] = n
	var used := {}
	for w in _corridors:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var could: Array[Dictionary] = []
		for g: Dictionary in w.could:
			var out: Array[int] = []
			for id: int in g.lamps:
				if at.has(id):
					out.append(at[id])
			if out.any(func(n: int) -> bool: return keep.has(n)):
				continue
			if not (g.next as Array).all(func(id: int) -> bool: return at.has(id)):
				continue   # built dead: more would make too long a row
			if (g.cells as Array).any(func(c: Vector2i) -> bool: return used.has(lv.pidx(int(g.level), c.x, c.y))):
				continue
			g["out"] = out
			could.append(g)
		for g in _rhythm(could):
			var strong: Array[int] = []
			for id: int in g.by:
				if at.has(id):
					strong.append(at[id])
			g["strong"] = strong
			g["first"] = (g.next as Array).map(func(id: int) -> int: return at[id])
			for id: int in g.round:
				used[id] = true
			gaps.append(g)

## Of the stretches `could` of one corridor (in order along it) those that leave the least long lit runs.
func _rhythm(could: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if could.is_empty():
		return out
	var cost := PackedFloat32Array()
	var before := PackedInt32Array()
	var lo := int(could[0].i)
	var hi := int(could[-1].i) + GAP_CELLS
	for j in could.size():
		var i := int(could[j].i)
		var least := _too_long(i - lo)
		var p := -1
		for q in j:
			var run := i - int(could[q].i) - GAP_CELLS
			if run >= POOL_CELLS and cost[q] + _too_long(run) < least:
				least = cost[q] + _too_long(run)
				p = q
		cost.append(least - (REASON if str(could[j].why) != "" else 0.0) - 2.0 * float(could[j].chance))
		before.append(p)
	var last := 0
	var best := INF
	for j in could.size():
		var c := cost[j] + _too_long(hi - int(could[j].i) - GAP_CELLS)
		if c < best:
			best = c
			last = j
	while last >= 0:
		out.push_front(could[last])
		last = before[last]
	return out

func _too_long(run: int) -> float:
	return 2.0 * pow(maxf(0.0, run - POOL_LONG), 2.0)

## What one sees at the ends of a stretch's corridor, both ways, in both halves of a wide one, through open doorways and
## past a corner on either side: the last cells, and the cells of rooms on the way there.
func _ends_of(g: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var level := int(g.level)
	var axis: Vector2i = g.axis
	var over := Vector2i(axis.y, axis.x)
	for v: Vector2i in [axis, -axis]:
		var line := _line(g, 99, [v] as Array[Vector2i])
		var from: Vector2i = g.from as Vector2i + (axis * (GAP_CELLS - 1) if v == axis else Vector2i.ZERO)
		for c in line:
			if lv.kind(level, c.x, c.y) == "room" and not out.has(c):
				out.append(c)
			var shut := _shut(level, c, v)
			if shut and not out.has(c):
				out.append(c)
			if absi((c - from).x + (c - from).y) < SIDE_FROM:
				continue
			for o: Vector2i in [over, -over]:
				var q := c + o
				if _shut(level, c, o) or line.has(q):
					continue
				if not shut or _edge(level, c.x, c.y, o) == "door":
					for _i in 6:
						# (Another corridor running along beside it is no wall one is seen against.)
						if not out.has(q) and (lv.kind(level, q.x, q.y) == "room" or _shut(level, q, v)):
							out.append(q)
						if _shut(level, q, v):
							break
						q += v
					continue
				while not _shut(level, q, v):
					q += v
					if lv.kind(level, q.x, q.y) == "room" and not out.has(q):
						out.append(q)
				if not out.has(q):
					out.append(q)
	return out

func _shut(level: int, c: Vector2i, v: Vector2i) -> bool:
	return not lv.walkable(level, c.x + v.x, c.y + v.y) or _edge(level, c.x, c.y, v) == "wall"

## The cells in line with a stretch, up to `most` beyond it both ways, in both halves of a wide one.
func _line(g: Dictionary, most: int, ways: Array[Vector2i] = [g.axis, -(g.axis as Vector2i)]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var axis: Vector2i = g.axis
	for first: Vector2i in ([g.from, g.from as Vector2i + Vector2i(axis.y, axis.x)] if g.wide else [g.from]):
		for v in ways:
			var c := first + (axis * (GAP_CELLS - 1) if v == axis else Vector2i.ZERO)
			out.append(c)
			for i in most:
				if _shut(int(g.level), c, v):
					break
				c += v
				out.append(c)
	return out

func in_gap(level: int, c: Vector2i) -> bool:
	for g in gaps:
		if int(g.level) == level and (g.cells as Array).has(c):
			return true
	return false

func _stretches() -> void:
	lit.resize(2 * lv.W * lv.H)
	_amount.resize(2 * lv.W * lv.H)
	_gone.resize(2 * lv.W * lv.H * MAP * MAP)
	for level in 2:
		for y in lv.H:
			if Pace.due(): await Pace.next()
			for x in lv.W:
				var id := lv.pidx(level, x, y)
				if lv.kind(level, x, y) == "void" or lv.dist[id] < 0:
					continue
				var t := lv.corruption(level, x, y)
				_amount[id] = amount(t)
				var v := _noise(x / STRETCH, y / STRETCH, level)
				lit[id] = smoothstep(0.40, 0.60, v)
				for ty in MAP:
					for tx in MAP:
						var u := _noise((x + (tx + 0.5) / MAP - 0.5) / STRETCH, (y + (ty + 0.5) / MAP - 0.5) / STRETCH, level)
						_gone[((level * lv.H + y) * MAP + ty) * lv.W * MAP + x * MAP + tx] = (1.0 - smoothstep(GONE_ALL, GONE_NONE, u)) * _amount[id]
				if lv._want_panel(level, x, y):
					_reach[id] = _seen_from(level, Vector2i(x, y))

func _touches() -> void:
	_touch.resize(lv.W * TOUCH * lv.H * TOUCH * 2)
	_touch.fill(255)
	var level_of := {}
	for pc in lv.pieces:
		level_of[pc.id] = pc.level
	for d: Dictionary in lv.furniture_drawn:
		if Pace.due(): await Pace.next()
		if level_of.has(d.piece):
			_press(int(level_of[d.piece]), d.rect, UNDER)
	for level in 2:
		for y in lv.H:
			if Pace.due(): await Pace.next()
			for x in lv.W:
				if not lv.walkable(level, x, y):
					continue
				var vert: Array = lv.edges[level].vertical
				var hor: Array = lv.edges[level].horizontal
				var c := Rect2(x * S, y * S, S, S)
				if vert[y * (lv.W + 1) + x] == "wall": _press(level, Rect2(c.position.x, c.position.y, 0.07, S), BY_WALL, c)
				if vert[y * (lv.W + 1) + x + 1] == "wall": _press(level, Rect2(c.end.x - 0.07, c.position.y, 0.07, S), BY_WALL, c)
				if hor[y * lv.W + x] == "wall": _press(level, Rect2(c.position.x, c.position.y, S, 0.07), BY_WALL, c)
				if hor[(y + 1) * lv.W + x] == "wall": _press(level, Rect2(c.position.x, c.end.y - 0.07, S, 0.07), BY_WALL, c)

## Shade on the floor of `level` under `r` (m), `deep` of the light left, easing out over OUT; only inside `within`.
func _press(level: int, r: Rect2, deep: float, within := Rect2()) -> void:
	var w := lv.W * TOUCH
	var h := lv.H * TOUCH
	var a := r.grow(OUT)
	if within.size.x > 0.0:
		a = a.intersection(within)
	var m := S / TOUCH
	for ty in range(maxi(0, floori(a.position.y / m)), mini(h, ceili(a.end.y / m))):
		var z := (ty + 0.5) * m
		var dz := maxf(0.0, maxf(r.position.y - z, z - r.end.y))
		for tx in range(maxi(0, floori(a.position.x / m)), mini(w, ceili(a.end.x / m))):
			var x := (tx + 0.5) * m
			var dx := maxf(0.0, maxf(r.position.x - x, x - r.end.x))
			var v := int(255.0 * lerpf(deep, 1.0, smoothstep(0.0, 1.0, minf(1.0, sqrt(dx * dx + dz * dz) / OUT))))
			var i := (level * h + ty) * w + tx
			if v < _touch[i]:
				_touch[i] = v

# --- the lamps -----------------------------------------------------------------------------------------------------

func _region(level: int, x: int, y: int) -> int:
	return int(lv.room_at[level][y * lv.W + x]) if lv.kind(level, x, y) == "room" else -2

func _index_lamps() -> void:
	var tired := {}
	for f: Dictionary in lv.flickers:
		tired[int(f.i)] = true
	var i := 0
	for p in lv.panels.size():
		if bool(lv.panels[p].dead):
			continue
		var l := lv.main_lights[i]
		var cell := Vector2i(floori(l.position.x / S), floori(l.position.z / S))
		# A lamp over an opening hangs under the upper ceiling and lights the lower floor.
		var up := l.position.y > LH + 0.1
		var level := 1 if up and not lv.kind(1, cell.x, cell.y) in ["atriumOpen", "stair"] else 0
		lamps.append({"i": i, "level": level, "cell": cell, "t": lv.corruption(level, cell.x, cell.y), "region": _region(level, cell.x, cell.y),
			"steady": not tired.has(i), "panel": lv.panels[p].mat, "built": lv._base_energy[i], "col": l.light_color, "k": 1.0, "what": ""})
		i += 1
	_set = PackedFloat32Array(lv._base_energy)

## The steady lamp of `region` nearest (x, z) on `level`, or with `any` one that flickers; -1 for none within `most` metres.
func _nearest(level: int, region: int, x: float, z: float, most: float, any := false) -> int:
	var best := -1
	var d := most
	for n in lamps.size():
		var a := lamps[n]
		if int(a.level) != level or int(a.region) != region or not (any or bool(a.steady)):
			continue
		var c: Vector2i = a.cell
		var e := Vector2((c.x + 0.5) * S - x, (c.y + 0.5) * S - z).length()
		if e < d - 0.001:
			d = e
			best = n
	return best

func _landmarks(beds: Array, desks: Array) -> void:
	var turn := _turn
	_kept.clear()
	for a in lamps:
		var c: Vector2i = a.cell
		var low := lerpf(DIM, FAR_DIM, smoothstep(FAR - 0.15, FAR + 0.1, float(a.t)))
		a.k = lerpf(1.0, lerpf(low, 1.0, lit[lv.pidx(int(a.level), c.x, c.y)]), amount(float(a.t)))
		a.what = ""
	var marks: Array = []   # [lamp, share, what]
	var entrances: Array = []
	for r: Dictionary in lv.plan.rooms:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var level := int(r.level)
		var mid := Vector2(int(r.x) + int(r.w) * 0.5, int(r.y) + int(r.h) * 0.5) * S
		match str(r.kind):
			"station":
				marks.append([_nearest(level, int(r.id), mid.x, mid.y, 12.0), LANDMARK, "station"])
				_kept.append([level, mid.x, mid.y, 3.0])
			"atrium":
				for n in lamps.size():
					if int(lamps[n].level) == level and int(lamps[n].region) == int(r.id):
						var c: Vector2i = lamps[n].cell
						if (Vector2(c.x + 0.5, c.y + 0.5) * S).distance_to(mid) < 5.0:
							marks.append([n, 1.1, "hall"])
			"ward":
				var door := _way_in(r)
				if door.is_empty():
					continue
				var n := _nearest(level, -2, door[0], door[1], 3.7)
				if n >= 0:
					marks.append([n, LANDMARK, "ward"])
					entrances.append([absf(float(lamps[n].t) - 0.3) + (10.0 if level == 1 else 0.0), n])
	for d: Array in desks:
		marks.append([_by(d, 9.0), REGISTER, "register"])
		_kept.append([int(d[0]), d[1], d[2], 3.2])
	for b: Array in beds:
		marks.append([_by(b, 9.0), BED_LAMP, "beds"])
	# Where a register or a bed stands no lamp nearby is turned down, one that flickers neither.
	var near := {}
	for r: Array in beds + desks:
		for n in lamps.size():
			var c: Vector2i = lamps[n].cell
			if int(lamps[n].level) == int(r[0]) and Vector2((c.x + 0.5) * S - float(r[1]), (c.y + 0.5) * S - float(r[2])).length() < KEPT:
				near[n] = true
	var taken := {}
	for m: Array in marks:
		if int(m[0]) >= 0:
			taken[int(m[0])] = m
	for n in lamps.size():
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var a := lamps[n]
		if taken.has(n):
			a.k = lerpf(1.0, taken[n][1], amount(float(a.t))) if str(taken[n][2]) != "beds" else float(taken[n][1])
			a.what = taken[n][2]
			var c0: Vector2i = a.cell
			_kept.append([int(a.level), (c0.x + 0.5) * S, (c0.y + 0.5) * S, 2.2])
			continue
		for o: int in taken:
			var b := lamps[o]
			if str(b.what if str(b.what) != "" else taken[o][2]) != "hall" and int(b.level) == int(a.level) and Vector2(b.cell as Vector2i).distance_to(Vector2(a.cell as Vector2i)) < BESIDE:
				a.k = minf(float(a.k), lerpf(1.0, BESIDE_K, amount(float(a.t))))
		if near.has(n):
			a.k = maxf(float(a.k), 1.0)
		elif _by_way(int(a.level), a.cell, 1):
			a.k = maxf(float(a.k), WAY_DIM if int(a.region) == -2 else WAY_ROOM)
		elif _by_way(int(a.level), a.cell, 2):
			a.k = maxf(float(a.k), WAY_NEAR)
	if shadow_lamp < 0 and not entrances.is_empty():
		entrances.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0] if p[0] != q[0] else p[1] < q[1])
		shadow_lamp = int(lamps[entrances[0][1]].i)
	# A ward's entrance may lie in a gap: a dark doorway is a reason to hesitate. The one with the shadows does not.
	var keep := near.duplicate()
	for n: int in taken:
		if str(taken[n][2]) != "ward" or int(lamps[n].i) == shadow_lamp:
			keep[n] = true
	await _pick_gaps(keep)
	if turn != _turn: return
	for g in gaps:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		# Where the corridor ends far from the lift its end wall has no light of its own: a stronger lamp would only light the
		# figure, not what it is seen against.
		var bare := (g.ends as Array).any(func(c: Vector2i) -> bool: return lv.corruption(int(g.level), c.x, c.y) > POOL_BARE)
		for n: int in g.strong:
			var t := float(lamps[n].t)
			# A ward's entrance that ends a gap keeps its landmark's strength, but for a bare end.
			if str(lamps[n].what) in ["", "ward"] or (bare and str(lamps[n].what) == "pool"):
				lamps[n].k = 1.0 if bare else lerpf(1.0, POOL_LAMP, amount(t)) + POOL_FAR * smoothstep(0.5, 0.8, t)
				if str(lamps[n].what) == "ward":
					lamps[n].k = maxf(float(lamps[n].k), 1.0 if bare else LANDMARK)
				else:
					lamps[n].what = "pool"
		for n: int in g.out:
			lamps[n].k = GAP_LAMP
			lamps[n].what = "gap"
	# Of the strong lamps round a gap only the first beyond it stay so: a pool at each end, and shade again behind it.
	var first := {}
	for g in gaps:
		for n: int in g.first:
			first[n] = true
	var back := await _backs(near)
	if turn != _turn: return
	for n in lamps.size():
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var a := lamps[n]
		a["wide"] = near.has(n) or str(a.what) in ["station", "register", "beds"] or back.has(n)
		a["first"] = str(a.what) == "pool" and first.has(n)
		if back.has(n):
			a.what = "back"
			a.k = maxf(1.0, float(back[n]) / maxf(0.05, float(a.built)))
			continue
		if str(a.what) == "ward" or (str(a.what) == "pool" and first.has(n)):
			a.k = float(a.k) * POOLS
		elif str(a.what) in ["", "hall", "pool"] and not near.has(n):
			a.k = float(a.k) * lerpf(dimmed(LAMPS_NEAR, LAMPS_DEEP, float(a.t)), LAMPS_FAR, smoothstep(FAR - 0.05, FAR + 0.15, float(a.t)))

## The lamps that light what somebody is seen against (BACK): number in `lamps` -> its strength.
func _backs(near: Dictionary) -> Dictionary:
	var turn := _turn
	var out := {}
	var at := {}
	var rooms := {}
	for n in lamps.size():
		if Pace.due():
			await Pace.next()
			if turn != _turn: return out
		var a := lamps[n]
		if near.has(n) or not str(a.what) in ["", "pool"] or float(a.t) < (BACK_FROM if int(a.region) == -2 else BACK_IN):
			continue
		var c: Vector2i = a.cell
		at[lv.pidx(int(a.level), c.x, c.y)] = n
		if int(a.region) != -2 and str(a.what) == "":
			var id := int(a.level) * 1000 + int(a.region)
			if not rooms.has(id):
				rooms[id] = [] as Array[int]
			(rooms[id] as Array[int]).append(n)
	for w in _corridors:
		var level := int(w.level)
		var axis: Vector2i = w.axis
		var c: Vector2i = w.first
		var wait := _wait(level, c, axis)
		if Pace.due():
			await Pace.next()
			if turn != _turn: return out
		while true:
			for v: Vector2i in [Vector2i.ZERO, Vector2i(axis.y, axis.x)]:
				var id := lv.pidx(level, c.x + v.x, c.y + v.y) if v == Vector2i.ZERO or _goes(level, c, v) else -1
				if at.has(id):
					wait -= 1
					if wait <= 0:
						out[at[id]] = BACK
						wait = _wait(level, c + v, axis)
			if not _goes(level, c, axis):
				break
			c += axis
	for id: int in rooms:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return out
		var of: Array[int] = rooms[id]
		var cells := (lv.room_at[id / 1000] as Array).count(id % 1000)
		for i in maxi(1, roundi(float(cells) / BACK_AREA)):
			if of.is_empty():
				break
			var c: Vector2i = lamps[of[0]].cell
			var n := of[mini(of.size() - 1, int(_rand(c.x, c.y, 71 + i) * of.size()))]
			of.erase(n)
			out[n] = BACK_ROOM
	return out

func _wait(level: int, c: Vector2i, axis: Vector2i) -> int:
	return BACK_LEAST + int(_rand(c.x + level * 97, c.y, 53 + axis.x) * (BACK_MOST - BACK_LEAST + 0.999))

## In a corridor or within `cells` of one: without shadows a lamp lights through the wall as well.
func _by_way(level: int, c: Vector2i, cells: int) -> bool:
	for y in range(maxi(0, c.y - cells), mini(lv.H, c.y + cells + 1)):
		for x in range(maxi(0, c.x - cells), mini(lv.W, c.x + cells + 1)):
			if lv.kind(level, x, y) == "corridor":
				return true
	return false

## The lamp of the room a thing on a wall stands in, by its foot.
func _by(r: Array, most: float) -> int:
	var x := float(r[1]) + sin(float(r[3])) * 1.6
	var z := float(r[2]) + cos(float(r[3])) * 1.6
	var region := _region(int(r[0]), floori(x / S), floori(z / S))
	var steady := _nearest(int(r[0]), region, x, z, most)
	return steady if steady >= 0 else _nearest(int(r[0]), region, x, z, most, true)   # (far off a room may have none but one that flickers)

## The doorway of a room nearest the lift, from a corridor: [x, z] on the corridor's side; empty for none.
func _way_in(r: Dictionary) -> Array:
	var level := int(r.level)
	var best := 1 << 30
	var out: Array = []
	for d: Dictionary in lv.plan.doors:
		if int(d.level) != level:
			continue
		for ends: Array in [[int(d.ax), int(d.ay), int(d.bx), int(d.by)], [int(d.bx), int(d.by), int(d.ax), int(d.ay)]]:
			if _region(level, ends[0], ends[1]) != int(r.id) or lv.kind(level, ends[2], ends[3]) != "corridor":
				continue
			var far := lv.dist[lv.pidx(level, ends[2], ends[3])]
			if far >= 0 and far < best:
				best = far
				out = [(int(ends[2]) + 0.5) * S, (int(ends[3]) + 0.5) * S]
	return out

## Gives the lamps their shares. A lamp somebody else has changed since (the failing lights, the breakers) is left alone.
func _apply() -> void:
	var turn := _turn
	var lamps_ := lamp_share(RenderingServer.get_current_rendering_method())
	for a in lamps:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var i := int(a.i)
		var l := lv.main_lights[i]
		if not is_instance_valid(l) or not is_equal_approx(lv._base_energy[i], _set[i]):
			continue
		var e := float(a.built) * float(a.k) * lamps_
		lv._base_energy[i] = e
		_set[i] = e
		l.light_energy = e * lv._level
		var col: Color = a.col
		var far := amount(float(a.t))
		if a.what in ["station", "register"]:
			col = col.lerp(COOL, 0.7 * far)
		elif a.what == "beds":
			col = WARM
		l.light_color = col
		if l is SpotLight3D:
			(l as SpotLight3D).spot_angle = Level.LAMP_ANGLE if bool(a.wide) else CONE_POOL if bool(a.first) else dimmed(CONE_NEAR, CONE_DEEP, float(a.t))
			(l as SpotLight3D).spot_angle_attenuation = CONE_SOFT
		var glow := clampf(float(a.k), 0.0, 1.0) if a.what != "gap" else GAP_PANEL
		(a.panel as ShaderMaterial).set_shader_parameter("color", col * Color(glow, glow, glow) if glow < 1.0 else col)
		if i == shadow_lamp and lv.shadows and l is SpotLight3D and not l.shadow_enabled:
			l.shadow_enabled = true
			l.light_size = LAMP_SIZE
			l.shadow_blur = 1.4

# --- the map -------------------------------------------------------------------------------------------------------

func _edge(level: int, x: int, y: int, v: Vector2i) -> String:
	var vert: Array = lv.edges[level].vertical
	var hor: Array = lv.edges[level].horizontal
	if v.y < 0: return hor[y * lv.W + x]
	if v.y > 0: return hor[(y + 1) * lv.W + x]
	if v.x < 0: return vert[y * (lv.W + 1) + x]
	return vert[y * (lv.W + 1) + x + 1]

## The cells a lamp's light reaches on foot within two steps, through no wall.
func _seen_from(level: int, c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [c]
	var from := 0
	for ring in 2:
		var to := out.size()
		for n in range(from, to):
			var q := out[n]
			for v: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p := q + v
				if p.x < 0 or p.y < 0 or p.x >= lv.W or p.y >= lv.H or out.has(p) or _edge(level, q.x, q.y, v) in ["wall", "door"]:
					continue
				out.append(p)
		from = to
	return out

## The map the shaders read, a place at a time.
func _bake() -> void:
	var turn := _turn
	var w := lv.W * MAP
	var h := lv.H * MAP
	var sum := PackedFloat32Array()
	sum.resize(w * h * 2)
	sum.fill(LEFT)
	var m := S / MAP
	for a in lamps:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var level := int(a.level)
		var at := lv.main_lights[int(a.i)].position if is_instance_valid(lv.main_lights[int(a.i)]) else Vector3(-99, 0, -99)
		var k := float(a.k) * (0.85 if bool(a.steady) else 0.6)
		var from: Vector2i = a.cell
		for c: Vector2i in _reach.get(lv.pidx(level, from.x, from.y), [from]):
			for ty in MAP:
				for tx in MAP:
					var dx := (c.x * MAP + tx + 0.5) * m - at.x
					var dz := (c.y * MAP + ty + 0.5) * m - at.z
					var f := 1.0 - sqrt(dx * dx + dz * dz) / REACH
					if f > 0.0:
						sum[(level * h + c.y * MAP + ty) * w + c.x * MAP + tx] += k * f * f
	_map.resize(w * h * 2 * 4)
	_map.fill(int(0.5 / MOST * 255.0))
	var dark := {}
	var strong := {}
	var ends := {}
	var waxed := {}
	for g in gaps:
		if Pace.due():
			await Pace.next()
			if turn != _turn: return
		var level := int(g.level)
		for c: Vector2i in g.cells:
			dark[lv.pidx(level, c.x, c.y)] = true
		for c in _around(level, g.cells as Array[Vector2i], [] as Array[Vector2i], POOL_REACH):
			strong[lv.pidx(level, c.x, c.y)] = true
		for c: Vector2i in g.line:
			waxed[lv.pidx(level, c.x, c.y)] = true
		var over := Vector2i((g.axis as Vector2i).y, (g.axis as Vector2i).x)
		for c: Vector2i in g.ends:
			for v: Vector2i in [Vector2i.ZERO, over, -over]:
				if v == Vector2i.ZERO or not _edge(level, c.x, c.y, v) in ["wall", "door"]:
					ends[lv.pidx(level, c.x + v.x, c.y + v.y)] = true
	for level in 2:
		var near: Array = _kept.filter(func(q: Array) -> bool: return int(q[0]) == level)
		for y in lv.H:
			if Pace.due():
				await Pace.next()
				if turn != _turn: return
			for x in lv.W:
				var id := lv.pidx(level, x, y)
				if lv.dist[id] < 0:
					for ty in MAP:
						for tx in MAP:
							for n in 3:
								_map[((level * h + y * MAP + ty) * w + x * MAP + tx) * 4 + 1 + n] = 0
					continue
				var part := _amount[id]
				var way := lv.kind(level, x, y) == "corridor"
				# The wall a corridor with a gap ends in keeps its light as well, also through a doorway.
				var least := POOL_WALL if ends.has(id) else (WAY_LEFT if way else 0.0)
				var base := 0.0
				if dark.has(id):
					least = 0.0
					base = GAP_WALL - LEFT
				elif strong.has(id):
					least = POOL_WALL
				var own := dimmed(OWN_NEAR, END_OWN if ends.has(id) else (POOL_OWN if strong.has(id) else OWN_DEEP), lv.corruption(level, x, y))
				var shine_ := int(255.0 * DEEP_GLEAM * smoothstep(CLEAN_TO, BACK_FROM, lv.corruption(level, x, y)))
				# On the bright side by the lift the walls stay as the level built them; one a figure is seen against is lifted less.
				if least > 1.0:
					least = lerpf(WAY_LEFT if ends.has(id) else 1.0, least, smoothstep(CLEAN_TO - 0.05, CLEAN_TO + 0.05, lv.corruption(level, x, y)))
				for ty in MAP:
					for tx in MAP:
						var i := (level * h + y * MAP + ty) * w + x * MAP + tx
						var g := _gone[i]
						if way or ends.has(id):
							g = WAY_GONE * part if dark.has(id) else 0.0
						if g > 0.0:
							var at := Vector2((x * MAP + tx + 0.5) * m, (y * MAP + ty + 0.5) * m)
							for q: Array in near:
								g *= smoothstep(float(q[3]) * 0.6, float(q[3]), at.distance_to(Vector2(q[1], q[2])))
						# The lobby's walls keep all of their light, as they were.
						_map[i * 4] = int(clampf(lerpf(1.0, maxf(sum[i] + base, least), part) * own / MOST, 0.0, 1.0) * 255.0)
						_map[i * 4 + 1] = int(g * 255.0)
						_map[i * 4 + 2] = 255 if dark.has(id) else (maxi(shine_, int(POOL_GLEAM * 255.0)) if strong.has(id) or waxed.has(id) else shine_)
						_map[i * 4 + 3] = 255 if way else 0
	var img := Image.create_from_data(w, h * 2, false, Image.FORMAT_RGBA8, _map)
	if map_tex == null:
		map_tex = ImageTexture.create_from_image(img)
	else:
		map_tex.update(img)

func _touch_image() -> Image:
	return Image.create_from_data(lv.W * TOUCH, lv.H * TOUCH * 2, false, Image.FORMAT_R8, _touch)

## The share of the walls' (x) and the ceiling's (y) own light the renderer of this name shows. The furniture goes with the walls.
static func own_share(renderer: String) -> Vector2:
	return Vector2(FPLUS_WALLS, FPLUS_CEILING * CEILING) if renderer == "forward_plus" else Vector2(1.0, CEILING)

## The share of the lamps' light in the renderer of this name.
static func lamp_share(renderer: String) -> float:
	return FPLUS_LAMPS if renderer == "forward_plus" else 1.0

## The share of the gleam (GAP_GLEAM, WALL_GLEAM) in the renderer of this name.
static func gleam_share(renderer: String) -> float:
	return FPLUS_GLEAM if renderer == "forward_plus" else 1.0

## The share the renderer of this name shows of the light the ceiling keeps with the lamps out.
static func dark_share(renderer: String) -> float:
	return FPLUS_CEILING_DARK if renderer == "forward_plus" else CEILING_NIGHT

func _materials() -> void:
	touch_tex = ImageTexture.create_from_image(_touch_image())
	if Pace.due(): await Pace.next()
	var area := Vector2(lv.W, lv.H) * S
	for m: ShaderMaterial in [lv.mat_wall, lv.mat_floor, lv.mat_ceiling]:
		if Pace.due(): await Pace.next()
		m.shader = surface_shader()
		m.set_shader_parameter("cs_map", map_tex)
		m.set_shader_parameter("cs_touch", touch_tex)
		m.set_shader_parameter("cs_area", area)
	lv.mat_ceiling.set_shader_parameter("cs_dark", Level.CEILING_DARK)
	for o in lv.emergency_lights:
		o.light_color = o.light_color * EMERGENCY
	lv.set_meta(&"near_light_gain", NEAR_LIGHT)
	var share := own_share(RenderingServer.get_current_rendering_method())
	lv.mat_wall.set_shader_parameter("cs_own", share.x)
	lv.mat_ceiling.set_shader_parameter("cs_own", share.y)
	lv.mat_ceiling.set_shader_parameter("cs_night", dark_share(RenderingServer.get_current_rendering_method()))
	# (A hair under the whole way up, so that with every lamp on nothing at all is taken.)
	lv.mat_ceiling.set_shader_parameter("cs_day", maxf(0.01, (lv.ceiling_lit - Level.CEILING_DARK) * 0.99))
	for a: Array in [[lv.mat_floor, GAP_GLEAM], [lv.mat_wall, WALL_GLEAM], [lv.mat_ceiling, TOP_GLEAM]]:
		(a[0] as ShaderMaterial).set_shader_parameter("cs_gleam", float(a[1]) / Level.WALL_LIT * gleam_share(RenderingServer.get_current_rendering_method()))
		(a[0] as ShaderMaterial).set_shader_parameter("emit", lv.wall_self_light(lv._level, lv._emergency))
		lv.lit_furniture.append([a[0], 1.0])
	var plain := Level._shader("res://client/prop.gdshader")
	for lf: Array in lv.lit_furniture:
		if Pace.due(): await Pace.next()
		var m: ShaderMaterial = lf[0]
		if m.shader == plain:
			m.shader = prop_shader()
			m.set_shader_parameter("cs_map", map_tex)
			m.set_shader_parameter("cs_area", area)
			m.set_shader_parameter("cs_own", share.x)

# --- what it comes to (tests) --------------------------------------------------------------------------------------

## The lamps' strength (x) and how far a place is let go (y) by the map at a point off a surface facing `n`, as the shader
## reads them.
func here(p: Vector3, n: Vector3) -> Vector2:
	var all := _read(p, n)
	return Vector2(all.x * MOST, all.y)

## How much a gap's floor or wall facing `n` gives back at p, seen by an eye from which it lies in direction `dir` (cs_shine).
func shine(p: Vector3, n: Vector3, dir: Vector3, lit_share: float) -> float:
	var flat_ := 1.0 - absf(dir.dot(n))
	if n.y < -0.5:
		var b := _read(p, Vector3.DOWN).z
		return TOP_GLEAM * pow(flat_, TOP_FLAT) * lit_share * b * (1.0 - smoothstep(0.7, 0.95, b))
	return (GAP_GLEAM * pow(flat_, FLOOR_FLAT) if n.y > 0.5 else WALL_GLEAM * pow(flat_, WALL_FLAT)) * lit_share * _read(p, n if n.y < 0.5 else Vector3.UP).z

func _read(p: Vector3, n: Vector3) -> Vector3:
	var storey := clampi(floori((p.y + n.y * 0.05) / LH), 0, 1)
	var w := lv.W * MAP
	var h := lv.H * MAP
	var u := clampf((p.x + n.x * 0.33) / (lv.W * S), 0.0, 1.0) * w - 0.5
	var v := (clampf((p.z + n.z * 0.33) / (lv.H * S), 0.0, 1.0) + storey) * h - 0.5
	var xi := floori(u)
	var yi := floori(v)
	var out := Vector3.ZERO
	for dy in 2:
		for dx in 2:
			var i := clampi(yi + dy, 0, h * 2 - 1) * w + clampi(xi + dx, 0, w - 1)
			out += Vector3(_map[i * 4], _map[i * 4 + 1], _map[i * 4 + 2]) / 255.0 * (u - xi if dx == 1 else 1.0 - u + xi) * (v - yi if dy == 1 else 1.0 - v + yi)
	return out

## The share of the light the shade on the floor leaves at (x, z).
func touch_at(level: int, x: float, z: float) -> float:
	var w := lv.W * TOUCH
	var h := lv.H * TOUCH
	return _touch[(level * h + clampi(floori(z / S * TOUCH), 0, h - 1)) * w + clampi(floori(x / S * TOUCH), 0, w - 1)] / 255.0
