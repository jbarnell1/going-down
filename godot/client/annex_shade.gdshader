// The Annex's lit surfaces: walls, carpet, ceiling tiles, props, stairs, posters and signs. The light
// in the Annex is flat and even, so most of it is baked in (`self_light`), scaled by `energy`, which
// Level.update_lights sets like a ceiling panel's (1 as built, falling to 0 in a blink or the dark).
// The far distance fades into a pale yellow haze instead of the Clinic's dark fog: an office that goes
// on for ever. Vertex alpha below 1 makes a part glow (monitor screens, a copier's lamp).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float use_vcol = 0.0;
uniform float triplanar = 0.0;
uniform float scissor = 0.0;
uniform float self_light = 0.4;
uniform float energy = 1.0;
uniform vec4 haze : source_color = vec4(0.62, 0.6, 0.45, 1.0);
uniform float haze_density = 0.03;
// LA2: the carpet. Sampled smoothly (the nearest-texel look made long streaks on a floor seen at a slant), at
// `carpet_scale` repeats to a 2 m cell, mixed with itself turned a quarter at one repeat fewer.
uniform sampler2D carpet_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float carpet = 0.0;
uniform float carpet_scale = 4.0;
uniform float carpet_cross = 0.35;

// WEAR1, the Annex under the seventh floor (client/wear.gd; 0 leaves a material exactly as it was). No side of it is more
// worn than another and no spot is told from its place: a wall's paper is torn as COLOR.b says (a number from its room's
// shape, or from where it is in its hall; its top bit: the room is a mirror image; 0 beside and over a door, where it is
// whole), a ceiling is marked by the frame of its room (worn_tiles), and the carpet wears alike in every cell, the same
// from all four sides. `wear_part`: 1 a wall, 2 the carpet, 3 the ceiling, 4 the
// mesh the broken things are merged into (theirs are the triangles with a UV over 500: their middle on the floor, x and z, and 1000; a door frame has UVs too).
// `wear_clear`, `wear_storey`: boxes (x, z, x, z) on a storey where a danger stands: no broken thing is drawn there, and
// where 10 is added to the storey the surfaces are calm as well.
uniform float wear = 0.0;
uniform int wear_part = 0;
uniform vec4 wear_clear[24];
uniform float wear_storey[24];

// AV13: the shade even light leaves (client/annex_shade.gd, which sets all of this; part 0 is the picture as it was).
// 1 the floor, 2 the ceiling, 3 anything upright and the things standing about. All of it comes from what the cell is
// like (`shade_cells`: its four sides, its corners, its ways) and from the furniture's own footprints (`shade_things`).
uniform int shade_part = 0;
uniform sampler2D shade_cells : filter_nearest, repeat_disable, hint_default_black;
uniform sampler2D shade_things : filter_linear, repeat_disable, hint_default_white;
uniform sampler2D shade_tread : filter_linear, repeat_enable, hint_default_white;
uniform vec2 shade_size = vec2(1.0);
// How much of the light is gone right at it (x) and how far it reaches (y, metres).
uniform vec2 shade_floor_wall = vec2(0.0, 1.0);
uniform vec2 shade_ceiling_wall = vec2(0.0, 1.0);
uniform vec2 shade_corner = vec2(0.0, 1.0);
uniform vec2 shade_foot = vec2(0.0, 1.0);
uniform vec2 shade_top = vec2(0.0, 1.0);
// Under a piece, and on upright things beside one.
uniform float shade_under = 0.0;
uniform float shade_beside = 0.0;
// The trodden way: how much darker (x), half its width (y, metres), how soft its edge is (z), how much the carpet beside it is lighter (w).
uniform vec4 shade_way = vec4(0.0, 0.4, 0.3, 0.0);
// The carpet's own level: what the walls' foot takes is given back to the whole of it, so a hall is as light as it was.
uniform float shade_even = 1.0;
// The two small lamps of the desks: where each shines from, and how brightly it burns (0: out).
uniform vec4 desk_lamp[2];
// Which way out of its wall each desk looks (x, z), and how far the wall's middle lies behind its lamp: nothing beyond that is lit.
uniform vec3 desk_out[2];
uniform vec3 desk_tint[2];   // linear light, one a desk
uniform float desk_reach = 0.9;

// TL1: the light sagging for a moment where the resident is (client/annex_sag.gd, which sets all of this): how deep it is
// now (`sag`, 0 almost always: then the picture is what it was), what it takes of each colour at the deepest, and how far
// it goes at each cell's corners (nw, ne, se, sw). What glows by itself, and a desk's own lamp, are not in it.
uniform float sag = 0.0;
uniform vec3 sag_take = vec3(0.0);
uniform vec2 sag_size = vec2(1.0);
uniform sampler2D sag_field : filter_nearest, repeat_disable, hint_default_black;

varying vec3 wpos;
varying vec3 wnorm;

#ifdef BREAKERS
// PZ2: only on a floor with the breaker panel (client/dangers/breakers_cut.gd makes this variant and sets the boxes): the
// blocks whose lights are out, each its low and high corner (x, z, x, z; none when empty), on the storey between cut_y.
// Inside one, to the wall line exactly, this surface gives off nothing, takes no ambient light and none of the ceiling
// lamps' (they cast no shadows, so a corridor's would come through the walls). A ceiling lamp is known by its specular,
// which no other light has; carried lamps, flares and the near light still show everything.
uniform vec4 cut_box[4];
uniform vec2 cut_y;
uniform float ceiling_mark = 0.875;
// The near light (known the same way) is held to near_most at arm's length in there: these walls are pale, and one half a
// metre off would glare white in a dark room. From two metres on it is as everywhere.
uniform float near_mark = 0.4;
uniform float near_most = 0.8;
varying float cut;

float in_cut(vec3 p) {
	float k = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 b = cut_box[i];
		k = max(k, step(b.x, p.x) * step(b.y, p.z) * step(p.x, b.z) * step(p.z, b.w) * step(0.001, b.z - b.x));
	}
	return k * step(cut_y.x, p.y) * step(p.y, cut_y.y);
}
#endif

vec3 sag_left() {
	float storey = clamp(floor((wpos.y + wnorm.y * 0.05) / 3.2), 0.0, 1.0);
	// An upright face belongs to the cell it looks into.
	vec2 q = (wpos.xz + wnorm.xz * 0.03) * 0.5;
	vec2 cell = floor(q);
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= sag_size.x || cell.y >= sag_size.y) {
		return vec3(1.0);
	}
	vec4 k = texelFetch(sag_field, ivec2(cell) + ivec2(int(storey * sag_size.x), 0), 0);
	vec2 f = q - cell;
	float here = mix(mix(k.r, k.g, f.x), mix(k.a, k.b, f.x), f.y);
#ifdef BREAKERS
	here *= 1.0 - in_cut(wpos + wnorm * 0.01);
#endif
	return 1.0 - sag_take * sag * here;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (wear > 0.0 && wear_part == 4 && UV.x > 500.0) {
		vec2 mid = UV - 1000.0;
		for (int i = 0; i < 24; i++) {
			vec4 b = wear_clear[i];
			if (b.z > b.x && mid.x > b.x && mid.x < b.z && mid.y > b.y && mid.y < b.w && mod(wear_storey[i], 10.0) == floor(wpos.y / 3.2)) {
				VERTEX = vec3(0.0);
			}
		}
	}
}

float wh(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wh(i), wh(i + vec2(1.0, 0.0)), f.x), mix(wh(i + vec2(0.0, 1.0)), wh(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The same noise, repeating every `n` (a whole number).
float wr(vec2 p, float n, float s) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 j = mod(i, n) + s;
	vec2 k = mod(i + 1.0, n) + s;
	return mix(mix(wh(j), wh(vec2(k.x, j.y)), f.x), mix(wh(vec2(j.x, k.y)), wh(k), f.x), f.y);
}

// One cell's pattern, the same in every cell and after every quarter turn (0 to 1, its middle at a half).
float cell_wear(vec2 at, float s) {
	vec2 p = fract(at * 0.5);
	vec2 q = vec2(p.y, 1.0 - p.x);
	float a = wr(p * 5.0, 5.0, s) + wr(q * 5.0, 5.0, s) + wr((1.0 - p) * 5.0, 5.0, s) + wr((1.0 - q) * 5.0, 5.0, s);
	float b = wr(p * 13.0, 13.0, s + 20.0) + wr(q * 13.0, 13.0, s + 20.0) + wr((1.0 - p) * 13.0, 13.0, s + 20.0) + wr((1.0 - q) * 13.0, 13.0, s + 20.0);
	return clamp(0.5 + (a * 0.25 - 0.5) * 1.5 + (b * 0.25 - 0.5) * 0.7, 0.0, 1.0);
}

float wear_calm(vec3 p) {
	float k = 1.0;
	for (int i = 0; i < 24; i++) {
		// The calm boxes come first.
		if (wear_storey[i] < 10.0) {
			break;
		}
		vec4 b = wear_clear[i];
		if (wear_storey[i] - 10.0 == floor((p.y + 0.01 * wnorm.y) / 3.2)) {
			vec2 d = max(b.xy - p.xz, p.xz - b.zw);
			k = min(k, smoothstep(0.0, 0.5, max(d.x, d.y)));
		}
	}
	return k;
}

// Of the joints between two strips of paper: how many have opened (second visit, third), and how dark one is.
const vec2 SEAM_SHARE = vec2(0.2, 0.4);
const vec2 SEAM_DARK = vec2(0.11, 0.21);
// Half its width where it is widest (m).
const float SEAM_HALF = 0.008;

// The plaster behind the paper, and how much darker it is where the paint under the rail has flaked off it: a door's pale
// posts are told from the flakes.
const vec3 PLASTER = vec3(0.60, 0.54, 0.41);
const float FLAKE = 0.70;

vec3 worn_paper(vec3 c, vec2 uv, float code, float px) {
	float third = step(1.5, wear);
	float up = (1.0 - uv.y) * 3.2;
	// The panel's own frame: from the left as one faces the wall, turned about in a room that is a mirror image.
	float u = fract(uv.x);
	if (wnorm.z < -0.5 || wnorm.x > 0.5) {
		u = 1.0 - u;
	}
	float pick = code;
	if (code > 127.5) {
		pick = code - 128.0;
		u = 1.0 - u;
	}
	float strip = floor(u * 4.0);
	float su = fract(u * 4.0);
	vec2 id = vec2(pick * 1.7 + 3.0, strip * 5.3 + 11.0);
	vec2 p = vec2(u * 2.0 + pick * 7.0, up);
	vec3 plaster = PLASTER * (0.80 + 0.24 * wn(p * 6.0) + 0.16 * wn(p * 29.0));
	// Old paste in upright runs.
	plaster *= 0.90 + 0.2 * wn(vec2(p.x * 26.0, up * 1.5));
	// A joint here and there has opened, over a part of its height, its edge wandering. The wall's own joints stay as they
	// are. Three of a panel's four are inside it; the fourth is shared with the next panel and never opens.
	float above = step(0.98, up);
	float joint = floor(u * 4.0 + 0.5);
	vec2 jd = vec2(pick * 2.3 + 1.0, joint * 7.1 + 41.0);
	float open = step(wh(jd), mix(SEAM_SHARE.x, SEAM_SHARE.y, third) * 4.0 / 3.0) * step(0.5, joint) * step(joint, 3.5);
	float from = mix(1.0, 1.9, wh(jd + 3.0));
	float to = from + mix(0.5, 0.8, third) + mix(0.5, 0.9, third) * wh(jd + 5.0);
	float off = abs((u * 4.0 - joint) * 0.5 + (wn(vec2(up * 3.1, joint) + jd) - 0.5) * 0.022);
	float halfway = SEAM_HALF * (0.4 + 0.6 * wn(vec2(up * 6.0, 9.0) + jd)) * smoothstep(from, from + 0.25, up) * smoothstep(to, to - 0.25, up);
	// No wider for being far off: a line thinner than a dot of the picture only tints it.
	float seam = open * clamp((halfway + px * 0.5 - off) / px, 0.0, 1.0) * min(1.0, 2.0 * halfway / px);
	c *= 1.0 - seam * above * mix(SEAM_DARK.x, SEAM_DARK.y, third);
	// This sheet torn off from the top: how far down, ragged, further at one side.
	float luck = wh(id);
	float torn = step(luck, mix(0.42, 0.80, third));
	float lean = (wh(id + 7.0) - 0.5) * 0.9;
	// Few reach far down: at the height of a doorway the wall is mostly whole.
	float far = wh(id + 13.0);
	float down = mix(0.25, 0.40, third) + mix(0.65, 1.45, third) * far * far;
	down += lean * (su - 0.5) + (wn(vec2(su * 4.0, 1.0) + id) - 0.5) * 0.36 + (wn(vec2(su * 13.0, 5.0) + id) - 0.5) * 0.10;
	down = clamp(down, 0.05, 2.16) * torn;
	float edge = (3.2 - up) - down;
	float soft = 0.003 + px * 0.6;
	float bare = torn * (1.0 - smoothstep(-soft, soft, edge));
	// The torn edge: the paper's pale back, curling over, and under it the short hard shadow it throws on the paper.
	float curl = 0.036 + (wn(vec2(su * 9.0, 2.0) + id) - 0.5) * 0.04;
	float back = torn * (1.0 - bare) * (1.0 - smoothstep(-px * 0.5, px * 0.5, edge - curl));
	float shade = torn * clamp((0.006 + px * 0.5 - abs(edge - curl - 0.006)) / px, 0.0, 1.0) * min(1.0, 0.012 / px);
	if (third > 0.5) {
		// The plaster behind it gone in places, down to the laths.
		float f = wn(p * 1.9 + 31.0) * 0.55 + wn(p * 4.7 + 5.0) * 0.31 + wn(p * 15.0) * 0.14;
		float deep = smoothstep(0.60, 0.62 + px, f) * smoothstep(0.10, 0.18, -edge);
		float lath = up / 0.052;
		float gap = smoothstep(0.30, 0.42, abs(fract(lath) - 0.5));
		gap = mix(gap, 0.35, clamp(px / 0.02 - 0.6, 0.0, 1.0));
		vec3 wood = vec3(0.36, 0.27, 0.17) * (0.75 + 0.5 * wh(vec2(floor(lath), pick)));
		float rim = smoothstep(0.57, 0.60, f) * (1.0 - deep);
		plaster = mix(plaster * (1.0 + 0.18 * rim), mix(wood, vec3(0.07, 0.06, 0.05), gap), deep);
	}
	c = mix(c, plaster, bare);
	c *= 1.0 - 0.45 * shade;
	c = mix(c, vec3(0.80, 0.75, 0.62), back * 0.9);
	// Water from the ceiling down, none at the panel's two ends, so that no two panels disagree.
	float ran = sin(u * 3.14159) * (0.25 + 1.2 * wn(vec2(u * 5.0 + pick * 9.0, 3.0)) * mix(0.8, 1.7, third) * wh(vec2(pick, 77.0)));
	float wet = 1.0 - smoothstep(ran - 0.10, ran, 3.2 - up);
	float tide = 1.0 - smoothstep(0.012, 0.04 + px, abs(3.2 - up - ran + 0.04));
	c *= mix(vec3(1.0), vec3(0.80, 0.72, 0.52), wet * (0.45 + 0.35 * wn(vec2(p.x * 11.0, up * 0.7))));
	c *= 1.0 - tide * step(0.14, ran) * vec3(0.10, 0.13, 0.17);
	// The paint under the rail flaked.
	float low = wn(p * vec2(2.6, 4.0) + 90.0) * 0.5 + wn(p * vec2(7.0, 9.0) + 50.0) * 0.32 + wn(p * 26.0) * 0.18 + 0.12 * smoothstep(0.5, 0.15, up);
	float flake = (1.0 - above) * step(0.15, up) * smoothstep(0.0, 0.02 + px, low - mix(0.68, 0.60, third)) * smoothstep(0.93, 0.90, up);
	c = mix(c, plaster * FLAKE, flake);
	return c;
}

// Of the hung ceiling: over which height of the noise a pool begins, and how many tiles are soaked or gone (second visit,
// third).
const vec2 POOL = vec2(0.60, 0.535);
const vec2 FEW = vec2(0.022, 0.05);

// The hung ceiling. COLOR of a cell: r and g where it is in its room's own frame (cells), b how that frame lies here (1 to
// 8; 0 a cell with no marks): so rooms of one shape are marked alike, and a hall alike from both its ends.
vec3 worn_tiles(vec3 c, vec3 code, float px) {
	float third = step(1.5, wear);
	vec2 in_cell = fract(wpos.xz * 0.5) * 2.0;
	// The tiles as the ceiling's picture has them: 21 of a cell's 64 dots.
	vec2 tile = min(floor(in_cell / 0.65625), 2.0);
	vec2 g = abs(in_cell - (tile + 0.5) * 0.65625);
	float side = 0.328 - max(g.x, g.y);
	float rail = 1.0 - smoothstep(0.012, 0.022 + px, side);
	float way = floor(code.b * 255.0 + 0.5) - 1.0;
	if (way >= 0.0) {
		vec2 d = in_cell - 1.0;
		vec2 td = tile - 1.0;
		vec2 turn = vec2(mod(way, 2.0) > 0.5 ? -1.0 : 1.0, mod(floor(way * 0.5), 2.0) > 0.5 ? -1.0 : 1.0);
		if (way > 3.5) {
			d = d.yx;
			td = td.yx;
		}
		vec2 cell = floor(code.rg * 255.0 + 0.5);
		vec2 q = cell * 2.0 + 1.0 + d * turn;
		vec2 id = cell * 3.0 + td * turn;
		// Water has spread over the tiles in a few wide pools, with a brown rim where it dried. Some tiles are newer.
		float f = wn(q * 0.42) * 0.72 + wn(q * 1.7 + 17.0) * 0.20 + wn(q * 6.0 + 5.0) * 0.08;
		float edge = f - mix(POOL.x, POOL.y, third);
		float newer = step(wh(id + 0.5), 0.16);
		float pool = smoothstep(0.0, 0.03 + px * 0.3, edge) * (1.0 - newer);
		float rim = pool * (1.0 - smoothstep(0.02, 0.07, edge));
		c *= mix(vec3(1.0), vec3(0.80, 0.72, 0.57) * (0.86 + 0.22 * wh(id + 9.5)), pool);
		c *= mix(vec3(1.0), vec3(0.84, 0.76, 0.62), rim);
		// A few are soaked dark, and a few are gone. Never a cell's middle one: that one is a danger's to change.
		float lost = wh(id + 77.5);
		float few = mix(FEW.x, FEW.y, third) * step(0.5, abs(td.x) + abs(td.y));
		float within = smoothstep(0.012, 0.016 + px * 0.5, side);
		if (lost < few * 0.5) {
			c = mix(c, vec3(0.055, 0.048, 0.036) * (0.7 + 0.6 * wn(q * 9.0)), within);
		} else if (lost < few) {
			c *= mix(vec3(1.0), vec3(0.50, 0.42, 0.31) * (0.85 + 0.3 * wn(q * 7.0)), within);
		}
	}
	c = mix(c, c * vec3(0.70, 0.55, 0.40), rail * mix(0.4, 0.75, third) / (1.0 + px * 25.0));
	return c * mix(0.97, 0.90, third);
}

// How much light is left `d` metres from something that takes `by.x` of it over `by.y` metres.
float shade_near(float d, vec2 by) {
	float k = clamp(1.0 - d / by.y, 0.0, 1.0);
	return 1.0 - by.x * k * k;
}

// Half a wall's thickness, half a doorway's width.
const float WALL_HALF = 0.07;
const float DOOR_HALF = 0.55;
// A face of a wall, or what hangs flat on it, lies no farther than this from its line: a wall does not shade itself.
const float ON_WALL = 0.12;
// Over how many metres before the stairs the shade at a wall's foot runs out.
const float STAIRS_FADE = 0.9;

// What the walls round the cell take at `at` (metres from its low corner), over all its sides and corners.
float shade_walls(vec2 at, int sides, int corners, vec2 by, bool rails) {
	float k = 1.0;
	bool shut[4];
	for (int i = 0; i < 4; i++) {
		int side = (sides >> (2 * i)) & 3;
		shut[i] = side != 0;
		if (side == 0 || (side == 3 && !rails)) {
			continue;
		}
		float off = i == 0 ? at.y : (i == 1 ? 2.0 - at.x : (i == 2 ? 2.0 - at.y : at.x));
		float along = abs((i % 2 == 0 ? at.x : at.y) - 1.0);
		// Its own face; the cheek of a doorway, which lies inside the wall's thickness; the top of a low wall or a rail.
		vec2 out_of = i == 0 ? vec2(0.0, 1.0) : (i == 1 ? vec2(-1.0, 0.0) : (i == 2 ? vec2(0.0, -1.0) : vec2(1.0, 0.0)));
		if ((off < ON_WALL && dot(out_of, wnorm.xz) > 0.5) || (off < WALL_HALF - 0.005 && abs(wnorm.y) < 0.5) || (shade_part == 3 && off < ON_WALL && wnorm.y > 0.5)) {
			continue;
		}
		float d = max(off - WALL_HALF, 0.0);
		if (side == 2) {
			d = length(vec2(d, max(DOOR_HALF - along, 0.0)));
		}
		k *= shade_near(d, by);
	}
	// The end of a wall that stands in the cells beyond: nw, ne, se, sw.
	for (int i = 0; i < 4; i++) {
		if (((corners >> i) & 1) == 0 || shut[i] || shut[(i + 3) % 4]) {
			continue;
		}
		vec2 post = vec2(i == 1 || i == 2 ? 2.0 : 0.0, i > 1 ? 2.0 : 0.0);
		float d = length(at - post);
		// The end's own face again.
		if (shade_part == 3 && d < 0.15) {
			continue;
		}
		k *= shade_near(max(d - WALL_HALF, 0.0), by);
	}
	return k;
}

vec3 annex_shade(vec3 c) {
	float storey = clamp(floor((wpos.y + wnorm.y * 0.05) / 3.2), 0.0, 1.0);
	float up = wpos.y - storey * 3.2;
	bool flat_up = wnorm.y > 0.5;
	bool flat_down = wnorm.y < -0.5;
	// An upright face belongs to the cell it looks into.
	vec2 q = wpos.xz + wnorm.xz * 0.03;
	vec2 cell = floor(q * 0.5);
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= shade_size.x || cell.y >= shade_size.y) {
		return c;
	}
	ivec3 code = ivec3(texelFetch(shade_cells, ivec2(cell) + ivec2(int(storey * shade_size.x), 0), 0).rgb * 255.0 + 0.5);
	vec2 at = q - cell * 2.0;
	int corners = code.g & 15;
	vec2 beside = shade_part == 3 && !flat_up && !flat_down ? q + wnorm.xz * 0.07 : q;
	vec2 look = vec2((beside.x * 0.5 + storey * shade_size.x) / (2.0 * shade_size.x), beside.y * 0.5 / (2.0 * shade_size.y));
	if (shade_part == 1) {
		float k = shade_walls(at, code.r, corners, shade_floor_wall, true);
		k *= 1.0 - shade_under * (1.0 - texture(shade_things, look).r);
		k *= 1.0 - shade_under * 0.4 * (1.0 - texture(shade_things, look + vec2(0.0, 0.5)).r);
		// The way feet go: from the cell's middle to each side they leave by.
		vec2 m = at - 1.0;
		float far = 9.0;
		int ways = code.g >> 4;
		for (int i = 0; i < 4; i++) {
			if (((ways >> i) & 1) == 1) {
				vec2 dir = i == 0 ? vec2(0.0, -1.0) : (i == 1 ? vec2(1.0, 0.0) : (i == 2 ? vec2(0.0, 1.0) : vec2(-1.0, 0.0)));
				far = min(far, length(m - dir * clamp(dot(m, dir), 0.0, 1.0)));
			}
		}
		if (far < 8.0) {
			float tread = texture(shade_tread, at * 0.5).r - 0.5;
			float on = 1.0 - smoothstep(shade_way.y - shade_way.z * 0.5, shade_way.y + shade_way.z, far + tread * 0.34);
			k *= 1.0 - shade_way.x * on * (1.0 + tread * 0.5);
			k *= 1.0 + shade_way.w * smoothstep(shade_way.y, shade_way.y + 0.3, far) * (1.0 - smoothstep(0.7, 1.0, far));
		}
		return c * k * shade_even;
	}
	if (shade_part == 2) {
		return c * shade_walls(at, code.r, corners, shade_ceiling_wall, false);
	}
	if (up < 0.0 || up > 3.21) {
		return c;
	}
	float k = shade_walls(at, code.r, corners, shade_corner, up < 1.0);
	if (flat_up) {
		// The skirting's narrow top is as dark as its face; the top of a piece is not.
		return c * k * (up < 0.2 ? shade_near(up, shade_foot) : 1.0);
	}
	// Where the stairs begin the wall goes on with no floor at its foot: the shade runs out before it gets there.
	float on = 1.0;
	for (int i = 0; i < 4; i++) {
		if (((code.b >> (3 + i)) & 1) == 1) {
			float off = i == 0 ? at.y : (i == 1 ? 2.0 - at.x : (i == 2 ? 2.0 - at.y : at.x));
			on = min(on, smoothstep(0.0, STAIRS_FADE, off));
		}
	}
	if ((code.b & 1) == 1) {
		k *= mix(1.0, shade_near(up, shade_foot), on);
	}
	if ((code.b & 2) == 2) {
		k *= mix(1.0, shade_near(3.2 - up, shade_top), storey > 0.5 ? 1.0 : on);
	}
	if (flat_down) {
		return c * k * (up < 1.2 ? 1.0 - shade_under : 1.0);
	}
	float low = 1.0 - texture(shade_things, look).r;
	float tall = 1.0 - texture(shade_things, look + vec2(0.0, 0.5)).r;
	k *= 1.0 - shade_beside * low * (1.0 - smoothstep(0.35, 0.95, up));
	k *= 1.0 - shade_beside * tall * (1.0 - smoothstep(1.1, 1.75, up));
	return c * k;
}

void fragment() {
	vec2 uv = UV;
	if (triplanar > 0.5) {
		vec3 n = abs(wnorm);
		uv = n.y > 0.5 ? wpos.xz * 0.5 : (n.x > n.z ? wpos.zy * 0.5 : wpos.xy * 0.5);
	}
	vec4 t = texture(albedo_tex, uv) * tint;
	if (carpet > 0.5) {
		vec4 a = texture(carpet_tex, uv * carpet_scale);
		vec4 b = texture(carpet_tex, vec2(uv.y, -uv.x) * (carpet_scale - 1.0));
		t = mix(a, b, carpet_cross) * tint;
	}
	if (scissor > 0.0 && t.a < scissor) discard;
	vec3 c = t.rgb * mix(vec3(1.0), COLOR.rgb, use_vcol);
	if (wear > 0.0 && wear_part > 0 && wear_part < 4) {
		float px = max(length(dFdx(wpos)), length(dFdy(wpos)));
		float calm = wear_calm(wpos);
		vec3 worn = c;
		if (wear_part == 1) {
			if (abs(wnorm.y) < 0.5 && COLOR.b > 0.0) {
				worn = worn_paper(c, UV, floor(COLOR.b * 255.0 + 0.5), px);
			}
		} else if (wear_part == 2) {
			// Threadbare down to the pale jute, and trodden flat round it: never a darker patch.
			// All of it alike, in threads rather than in patches; the tiles' own joints a little open.
			float third = step(1.5, wear);
			float f = mix(0.5, cell_wear(wpos.xz, 3.0), 0.5);
			float thread = wn(wpos.xz * vec2(70.0, 24.0)) * 0.5 + wn(wpos.xz * vec2(24.0, 70.0)) * 0.5;
			thread = mix(thread, 0.5, clamp(px * 40.0 - 0.3, 0.0, 1.0));
			float bare = smoothstep(0.35, 0.95, f * 0.55 + thread * 0.45 + mix(0.02, 0.16, third));
			worn = mix(c, max(c, vec3(0.42, 0.35, 0.22)), bare * mix(0.7, 0.95, third));
			worn = mix(worn, vec3(dot(worn, vec3(0.33))) * vec3(1.06, 1.0, 0.86), mix(0.12, 0.34, third));
			vec2 g = abs(fract(wpos.xz * 2.0 + 0.5) - 0.5) * 0.5;
			float joint = 1.0 - smoothstep(0.004, 0.012 + px, min(g.x, g.y));
			worn *= 1.0 - joint * mix(0.16, 0.34, third) / (1.0 + px * 40.0);
		} else {
			worn = worn_tiles(c, COLOR.rgb, px);
		}
		c = mix(c, worn, calm);
	}
	float glow = use_vcol * (1.0 - COLOR.a);
	vec3 lamp = vec3(0.0);
	for (int i = 0; i < 2; i++) {
		if (desk_lamp[i].w > 0.0) {
			vec3 to = desk_lamp[i].xyz - wpos;
			float d = length(to);
			float near = clamp(1.0 - d / desk_reach, 0.0, 1.0) * step(dot(to.xz, desk_out[i].xy), desk_out[i].z);
			float turned = dot(wnorm, to / max(d, 0.001));
			lamp += c * desk_tint[i] * desk_lamp[i].w * near * near * step(0.0, turned) * (0.35 + 0.65 * turned);
		}
	}
	if (shade_part > 0 && glow < 0.02) {
		c = annex_shade(c);
	}
	if (sag > 0.0 && glow < 0.02) {
		c *= sag_left();
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
	EMISSION = c * (self_light + glow * 2.5) * energy + lamp;
	float d = length(VERTEX);
	FOG = vec4(haze.rgb * energy, 1.0 - exp(-d * haze_density));
#ifdef BREAKERS
	cut = in_cut(wpos + wnorm * 0.01);
	EMISSION *= 1.0 - cut;
	FOG.rgb *= 1.0 - cut;
	IRRADIANCE = vec4(0.0, 0.0, 0.0, 0.93 * cut);
#endif
}
#ifdef BREAKERS

void light() {
	float gone = cut * step(abs(SPECULAR_AMOUNT - ceiling_mark), 0.01);
	float near = cut * step(abs(SPECULAR_AMOUNT - near_mark), 0.01);
	float a = ATTENUATION * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	a /= sqrt(1.0 + near * a * a / (near_most * near_most));
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * a * (1.0 - gone);
}
#endif
