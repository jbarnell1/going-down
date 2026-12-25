// The Playroom's lit surfaces (client/playroom_view.gd): padded walls, mats, laminate walkways, the
// ceiling, the furniture and the Minder's body. The light is flat and too bright, so most of it is
// baked in (`self_light`), scaled by `energy`: 1 as built, 0 in count dark (the view sets it every
// frame from the light level and the count-dark flag). The far distance fades into a pale haze.
//
// `mode` says where the colour comes from:
//   0  the texture alone; COLOR.r is the walking distance from the lift (Level's surfaces), which
//      bleaches the colour further in;
//   1  the texture times the vertex colour (furniture and figures, bleached on the CPU); vertex alpha
//      below 1 makes a part glow;
//   2  padded walls: where the texture's alpha is 1 (the padded band) it is tinted by a palette colour
//      that changes every 2 m along the wall; bleached by COLOR.r;
//   3  floor mats: the texture tinted by a palette colour per 1 m square; bleached by COLOR.r.
//   5  the hand-made pieces (assets_src/blender/playroom/build_playroom.py): their own picture, its pale parts painted
//      with the piece's two colours where the vertex colour marks them (red 0: col_a, green 0: col_b). In a batch each
//      instance brings its own col_a (INSTANCE_CUSTOM, alpha 1). Bleached by corr_fixed.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform float mode = 1.0;
uniform sampler2D photo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float photo = 0.0;
uniform float photo_scale = 0.5;
uniform float corr_fixed = 0.0;
// Mode 4: the ready-made models' colour maps are darker than the floor's bleached paint; this lifts them to it.
uniform float photo_gain = 1.0;
// Mode 4 with photo_pal 1 (PT4: the slides are one family): the map's strongly coloured plastic takes the nearest of the
// floor's four faded colours, shaded by the map's own light and dark (its luminance over photo_ref, the map's mean,
// held between 0.35 and 1.3); the rest (rails, panels, grey) keeps its own colour scaled to photo_grey at the mean.
uniform float photo_pal = 0.0;
uniform float photo_ref = 0.1;
uniform float photo_grey = 0.3;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float detail_amt = 0.0;
uniform float detail_scale = 0.5;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float grime_amt = 0.0;
uniform float grime_scale = 0.25;
// 1: the dirt only at hand height and under the ceiling line of each 3.2 m storey (walls), the paint clean between.
uniform float grime_band = 0.0;
uniform float triplanar = 0.0;
uniform float scissor = 0.0;
uniform float self_light = 0.5;
uniform float energy = 1.0;
uniform float bleach = 0.7;
uniform vec4 haze : source_color = vec4(0.9, 0.9, 0.86, 1.0);
uniform float haze_density = 0.02;
uniform vec4 col_a : source_color = vec4(1.0);
uniform vec4 col_b : source_color = vec4(1.0);
uniform vec4 pal0 : source_color = vec4(0.82, 0.36, 0.32, 1.0);
uniform vec4 pal1 : source_color = vec4(0.92, 0.78, 0.36, 1.0);
uniform vec4 pal2 : source_color = vec4(0.36, 0.55, 0.8, 1.0);
uniform vec4 pal3 : source_color = vec4(0.45, 0.72, 0.45, 1.0);
// WEAR3, the Playroom under the seventh floor (client/wear_playroom.gd; 0 leaves a material exactly as it was): 1 worn, 2
// wrecked. `wear_part`: 1 a wall, 2 a mat, 3 a walkway, 4 the furniture's mesh, 5 the ceiling, 6 a mural, 7 a net, 8 the
// dressing on the walls, 9 a slide. `wear_at` moves the pattern by the floor's seed.
// `wear_clear`, `wear_storey`: boxes (x, z, x, z) on a storey where a danger stands: no broken thing is drawn there. A
// broken thing's vertices carry its middle on the floor plan in UV, 1000 added.
uniform float wear = 0.0;
uniform int wear_part = 0;
uniform vec2 wear_at = vec2(0.0);
uniform vec4 wear_clear[24];
uniform float wear_storey[24];
// The walkways' cells, storey under storey, `wear_deep` rows each: on which sides of one there is a wall (north 1, east 2,
// south 4, west 8, times sixteen).
uniform sampler2D wear_walls : filter_nearest, repeat_disable, hint_default_black;
uniform int wear_deep = 1;

varying vec3 wpos;
varying vec3 wnorm;
varying flat vec4 own_a;
varying vec3 opos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	own_a = INSTANCE_CUSTOM.a > 0.5 ? INSTANCE_CUSTOM : col_a;
	opos = VERTEX;
	if (wear > 0.0 && wear_part == 4 && UV.x > 500.0) {
		vec2 mid = UV - 1000.0;
		for (int i = 0; i < 24; i++) {
			vec4 b = wear_clear[i];
			if (b.z > b.x && mid.x > b.x && mid.x < b.z && mid.y > b.y && mid.y < b.w && wear_storey[i] == floor(wpos.y / 3.2)) {
				VERTEX = vec3(0.0, -100.0, 0.0);
			}
		}
	}
}

// --- WEAR3 ---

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

const vec3 FOAM = vec3(0.56, 0.37, 0.12);
const vec3 LINING = vec3(0.56, 0.52, 0.42);
const vec3 PLASTER = vec3(0.40, 0.36, 0.28);
const vec3 BOARD = vec3(0.19, 0.135, 0.085);
const vec3 PLY = vec3(0.32, 0.20, 0.095);

// A rip in a cover: `q` from its middle (x along it, m), `size` half its length and its width. The foam in it is dark
// under the upper lip; the lower lip has rolled over and shows its pale lining.
vec3 ripped(vec3 c, vec2 q, vec2 size, float seed, float px) {
	// It wanders, and is widest near one end, where it stops short; the other runs out to a point.
	q.y += (wn(vec2(q.x * 7.0, seed + 3.0)) - 0.5) * 0.09;
	float rag = (wn(vec2(q.x * 17.0, seed)) - 0.5) * 0.045 + (wn(q * 45.0 + seed) - 0.5) * 0.014;
	float run = clamp((q.x / size.x) * 0.5 + 0.5, 0.0, 1.0);
	float open = size.y * 1.35 * pow(run, 0.8) * smoothstep(1.0, 0.88, run + 0.10 * (wn(vec2(q.y * 30.0, seed + 7.0)) - 0.5));
	float d = abs(q.y) - open - rag * smoothstep(0.0, 0.03, open);
	float soft = 0.002 + px * 0.5;
	float in_ = (1.0 - smoothstep(-soft, soft, d)) * step(abs(q.x), size.x);
	float roll = (1.0 - smoothstep(0.012 - soft, 0.026 + soft, d)) * step(q.y, 0.0) * step(abs(q.x), size.x) * smoothstep(0.0, 0.02, open);
	vec3 foam = FOAM * (0.62 + 0.42 * wn(q * 32.0 + seed) + 0.22 * wn(q * 90.0));
	foam *= mix(0.42, 1.0, smoothstep(0.0, 0.055, open - q.y));
	c = mix(c, LINING, roll * 0.9);
	return mix(c, foam, in_);
}

vec2 turned(vec2 q, float a) {
	return vec2(cos(a) * q.x + sin(a) * q.y, cos(a) * q.y - sin(a) * q.x);
}

// Paint come off a wall in sheets. `p`: along the wall and up it, moved by the wall it is on. Third visit: the board's
// paper face gone too in the middle of the larger ones.
vec3 peeled(vec3 c, vec2 p, float up, float px) {
	float third = step(1.5, wear);
	float at = mix(0.620, 0.530, third) - 0.05 * smoothstep(2.3, 3.2, up);
	// Up to the height of a door the paint has held, so that a doorway stands out from the wall beside it as it did.
	at += 0.6 * (1.0 - smoothstep(2.0, 2.34, up));
	float big = wn(p * vec2(0.62, 0.75)) * 0.50 + wn(p * 1.9 + 11.0) * 0.28;
	float f = big + wn(p * 6.3 + 5.0) * 0.15 + wn(p * 21.0) * 0.07;
	float over = big + wn((p + vec2(0.0, 0.022)) * 6.3 + 5.0) * 0.15 + wn((p + vec2(0.0, 0.022)) * 21.0) * 0.07;
	float soft = 0.004 + px * 0.35;
	float bare = smoothstep(-soft, soft, f - at);
	vec3 under = PLASTER * (0.84 + 0.22 * wn(p * 7.0) + 0.12 * wn(p * 40.0));
	float deep = third * smoothstep(0.0, 0.006 + soft, f - at - 0.085 - 0.05 * wn(p * 3.3 + 40.0));
	under = mix(under, BOARD * (0.8 + 0.4 * wn(p * vec2(60.0, 5.0))), deep);
	// The shadow the paint above throws on what it has come off.
	under *= mix(0.62, 1.0, smoothstep(-0.004, 0.014 + soft, over - at));
	// Next to a bare patch the paint has lifted and catches the light.
	float lift = (1.0 - bare) * smoothstep(at - 0.030, at - 0.006, f);
	c *= 1.0 + 0.10 * lift;
	// Water has run down from the ceiling here and there.
	float ran = smoothstep(0.52, 0.66, wn(vec2(p.x * 0.9, 3.0))) * mix(0.55, 1.1, third) * (0.5 + 0.7 * wn(vec2(p.x * 6.0, 8.0)));
	float wet = smoothstep(0.0, 0.9, 1.0 - (3.2 - up) / max(ran, 0.001));
	c *= mix(vec3(1.0), vec3(0.72, 0.63, 0.45), wet * (0.35 + 0.5 * wn(p * vec2(17.0, 0.7))));
	return mix(c, under, bare);
}

// The padded band at a wall's foot, a pad a metre.
vec3 worn_pad(vec3 c, vec2 uv, float up, vec2 id, float px) {
	float third = step(1.5, wear);
	float u = fract(uv.x * 2.0);
	id += vec2(floor(uv.x * 2.0) * 1.37, 0.0);
	vec2 q = vec2(u - 0.5, up - 0.55);
	float luck = wh(id);
	c *= 1.0 - mix(0.05, 0.14, third) * wn(vec2(u, up) * 5.0 + id * 9.0);
	if (third > 0.5 && luck > 0.86) {
		// The cover pulled off it: the board, the foam left where the glue held, a ragged margin of vinyl.
		float edge = min(min(u, 1.0 - u), min(up - 0.02, 1.08 - up)) - 0.045 - 0.075 * wn(vec2(u, up) * 7.0 + id * 5.0) - 0.02 * wn(vec2(u, up) * 31.0);
		float in_ = smoothstep(-0.002 - px * 0.5, 0.002 + px * 0.5, edge);
		vec3 ply = PLY * (0.72 + 0.36 * wn(vec2(u * 3.0, up * 26.0) + id) + 0.15 * wn(vec2(u * 9.0, up * 90.0)));
		float held = wn(vec2(u, up) * 3.1 + id * 3.0) * 0.6 + wn(vec2(u, up) * 9.0 + id) * 0.3 + wn(vec2(u, up) * 33.0) * 0.1;
		vec3 foam = FOAM * (0.66 + 0.45 * wn(q * 34.0));
		ply = mix(ply * mix(0.6, 1.0, smoothstep(0.44, 0.50, 1.0 - held)), foam, smoothstep(0.50, 0.51 + px, held));
		ply *= mix(0.55, 1.0, smoothstep(0.0, 0.05, edge));
		return mix(mix(c, LINING, smoothstep(-0.018 - px, -0.012, edge) * 0.9), ply, in_);
	}
	if (luck < mix(0.17, 0.30, third)) {
		float a = (wh(id + 3.1) - 0.5) * 2.2;
		vec2 at = vec2(wh(id + 5.3) - 0.5, wh(id + 7.7) - 0.5) * vec2(0.30, 0.40);
		vec2 size = vec2(0.15 + 0.16 * wh(id + 9.9), mix(0.040, 0.062, third) + 0.035 * wh(id + 2.2));
		c = ripped(c, turned(q - at, a), size, wh(id + 1.7) * 90.0, px);
	}
	return c;
}

vec3 worn_wall(vec3 c, float pad, vec2 uv, float px) {
	vec3 a = abs(wnorm);
	if (a.y > 0.5) {
		return c;
	}
	float along = a.x > a.z ? wpos.z : wpos.x;
	float off = a.x > a.z ? wpos.x : wpos.z;
	float up = mod(wpos.y + 0.004, 3.2);
	float storey = floor((wpos.y + 0.004) / 3.2);
	float face = floor(off * 0.5 + 0.5) * 2.0 + step(0.0, wnorm.x + wnorm.z) + storey * 71.0 + step(a.x, a.z) * 37.0;
	vec3 paint = pad < 0.99 && up > 0.6 ? peeled(c, vec2(along, up) + wear_at + vec2(face * 7.31, 0.0), up, px) : c;
	vec3 vinyl = pad > 0.01 ? worn_pad(c, uv, up, vec2(face + 0.5, wear_at.x), px) : c;
	return mix(paint, vinyl, pad);
}

// Where a plank or a mat has gone: the shallow bed it lay on, grey screed with the ridges its glue was combed in, never
// darker than SCREED_LEAST of its paint, so that nobody takes it for a hole. `edge`: how far in from its rim, in metres.
const vec3 SCREED = vec3(0.40, 0.375, 0.33);
const float SCREED_LEAST = 0.80;

vec3 screed(vec2 p, float edge, float px) {
	vec2 q = p + 0.05 * vec2(wn(p * 3.0), wn(p * 3.0 + 9.0));
	float comb = abs(fract((q.x * 0.6 + q.y) * 28.0) - 0.5) * 2.0;
	float glue = smoothstep(0.42, 0.50, wn(p * 2.3 + 5.0) * 0.6 + wn(p * 8.0) * 0.4) / (1.0 + px * 60.0);
	vec3 c = SCREED * max(SCREED_LEAST, 0.90 + 0.18 * (wn(p * 11.0) - 0.5) + 0.14 * (wn(p * 47.0) - 0.5));
	c = mix(c, vec3(0.50, 0.43, 0.29), glue * smoothstep(0.45, 0.75, comb) * 0.75);
	// The broken rim, pale, and only a finger's breadth of shade under it.
	c *= mix(SCREED_LEAST, 1.0, smoothstep(0.004, 0.022 + px, edge));
	return mix(vec3(0.72, 0.65, 0.53), c, smoothstep(0.0, 0.006 + px * 0.5, edge));
}

// The mats, a pad a metre.
vec3 worn_mat(vec3 c, float px) {
	float third = step(1.5, wear);
	vec2 cell = floor(wpos.xz);
	vec2 u = fract(wpos.xz);
	vec2 id = cell * 1.13 + wear_at + floor(wpos.y / 3.2 + 0.1) * 31.0;
	float luck = wh(id);
	// Trodden: the colour gone from the middle of a pad, dirt in from the joints.
	float worn = wn(wpos.xz * 1.1 + wear_at) * 0.55 + wn(wpos.xz * 4.3) * 0.30 + wn(wpos.xz * 17.0) * 0.15;
	vec3 grey = vec3(dot(c, vec3(0.3, 0.59, 0.11))) * vec3(1.0, 0.92, 0.78);
	c = mix(c, grey, smoothstep(0.42, 0.62, worn) * mix(0.35, 0.60, third));
	c *= 1.0 - smoothstep(0.60, 0.42, worn) * mix(0.10, 0.22, third);
	if (third > 0.5 && luck > 0.93) {
		vec2 m = min(u, 1.0 - u);
		float edge = min(m.x, m.y) - 0.05 - 0.10 * wn(u * 6.0 + id * 5.0) - 0.03 * wn(u * 23.0) - 0.13 * smoothstep(0.42, 0.05, m.x + m.y);
		float in_ = smoothstep(-0.002 - px * 0.5, 0.002 + px * 0.5, edge);
		vec3 under = screed(wpos.xz, edge, px);
		float held = wn(u * 4.0 + id * 3.0) * 0.65 + wn(u * 14.0 + id) * 0.35;
		under = mix(under, FOAM * (0.75 + 0.35 * wn(u * 34.0)), smoothstep(0.62, 0.63 + px, held));
		return mix(c, under, in_);
	}
	if (luck < mix(0.09, 0.16, third)) {
		vec2 at = vec2(0.32) + 0.36 * vec2(wh(id + 5.3), wh(id + 7.7));
		vec2 size = vec2(0.14 + 0.15 * wh(id + 9.9), mix(0.034, 0.055, third) + 0.03 * wh(id + 2.2));
		c = ripped(c, turned(u - at, wh(id + 3.1) * 6.28), size, wh(id + 1.7) * 90.0, px);
	} else if (luck < mix(0.15, 0.28, third)) {
		// A joint that has come open along part of a side.
		vec2 q = wh(id + 4.4) < 0.5 ? vec2(u.y - 0.5, u.x - 0.035) : vec2(u.x - 0.5, 0.965 - u.y);
		c = ripped(c, q, vec2(0.30 + 0.17 * wh(id + 8.8), 0.030), wh(id + 1.7) * 90.0, px);
	}
	return c;
}

// How far it is to the nearest wall that stands on this walkway's cell; far where there is none.
float walled() {
	vec2 c = floor(wpos.xz * 0.5);
	vec2 f = wpos.xz - c * 2.0;
	int storey = int(floor(wpos.y / 3.2 + 0.1));
	int sides = int(texelFetch(wear_walls, ivec2(c) + ivec2(0, storey * wear_deep), 0).r * 255.0 / 16.0 + 0.5);
	float near = 9.0;
	if ((sides & 1) != 0) near = min(near, f.y);
	if ((sides & 2) != 0) near = min(near, 2.0 - f.x);
	if ((sides & 4) != 0) near = min(near, 2.0 - f.y);
	if ((sides & 8) != 0) near = min(near, f.x);
	return near;
}

// The walkways: planks a quarter of a metre wide and two long, as the picture under it has them.
vec3 worn_planks(vec3 c, float px) {
	float third = step(1.5, wear);
	float row = floor(wpos.z * 4.0);
	float shift = mod(mod(row, 8.0) * 23.0, 64.0) / 32.0;
	float end_ = floor((wpos.x - shift) * 0.5);
	vec2 q = vec2(fract((wpos.x - shift) * 0.5) * 2.0, fract(wpos.z * 4.0) * 0.25);
	vec2 id = vec2(row, end_ * 3.7) + wear_at + floor(wpos.y / 3.2 + 0.1) * 31.0;
	float luck = wh(id);
	// The print worn off where people walked, down to the grey fibre; more of it on some boards than on the next.
	float f = wn(wpos.xz * 0.8 + wear_at) * 0.45 + wn(wpos.xz * vec2(2.2, 9.0)) * 0.30 + wn(wpos.xz * vec2(9.0, 40.0)) * 0.13 + 0.16 * wh(id + 4.0);
	float at = mix(0.60, 0.50, third);
	float bare = smoothstep(at, at + 0.05 + px, f);
	c = mix(c, vec3(0.40, 0.335, 0.245) * (0.85 + 0.3 * wn(wpos.xz * vec2(12.0, 60.0))), bare * mix(0.7, 0.85, third));
	// Swollen ends and sides: a pale raised edge and the open joint.
	float near = min(min(q.x, 2.0 - q.x), min(q.y, 0.25 - q.y));
	float swell = step(luck, mix(0.25, 0.5, third));
	c *= 1.0 - swell * (1.0 - smoothstep(0.004, 0.010 + px, near)) * 0.45 / (1.0 + px * 40.0);
	if (luck > mix(0.93, 0.80, third)) {
		// Snapped, a piece of it gone, only along a wall, never where people walk: no straight side, no whole corner.
		float cut = 0.15 + 0.7 * wh(id + 6.0);
		vec2 ends = vec2(min(q.x - cut, 1.95 - q.x), min(q.y, 0.25 - q.y));
		float eaten = 0.035 * wn(wpos.xz * 9.0 + luck * 50.0) + 0.018 * wn(wpos.xz * 37.0);
		float edge = min(ends.x, ends.y) - eaten - 0.05 * smoothstep(0.16, 0.0, ends.x + ends.y);
		edge = min(edge, 0.43 + 0.05 * (wn(wpos.xz * 6.0) - 0.5) - walled());
		c = mix(c, screed(wpos.xz, edge, px), smoothstep(-0.002 - px * 0.5, 0.002 + px * 0.5, edge));
	}
	return c;
}

// The hung ceiling, tiles 0.6 m square.
vec3 worn_ceiling(vec3 c, float px) {
	float third = step(1.5, wear);
	vec2 g = wpos.xz / 0.6;
	vec2 cell = floor(g);
	vec2 u = fract(g);
	vec2 id = cell + wear_at + floor((wpos.y - 0.1) / 3.2) * 57.0;
	float side = min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y)) * 0.6;
	float luck = wh(id);
	// Where water has stood: a few wide stains, brown at the rim, that the newer tiles have not got.
	vec2 p = wpos.xz + wear_at;
	float f = wn(p * 0.50) * 0.66 + wn(p * 1.9 + 17.0) * 0.24 + wn(p * 7.0) * 0.10 - mix(0.635, 0.565, third);
	float old = step(0.22, wh(id + 0.5));
	float pool = smoothstep(0.0, 0.02 + px * 0.3, f) * old;
	c *= mix(vec3(1.0), vec3(0.80, 0.72, 0.56) * (0.88 + 0.20 * wh(id + 9.5)), pool);
	c *= mix(vec3(1.0), vec3(0.78, 0.68, 0.52), pool * (1.0 - smoothstep(0.012, 0.055, f)));
	float within = smoothstep(0.010, 0.014 + px * 0.5, side);
	float few = mix(0.016, 0.042, third);
	if (luck < few * 0.55) {
		// Gone: the dark, and one rail hanging across it.
		vec3 dark = vec3(0.030, 0.026, 0.021) * (0.7 + 0.8 * wn(p * 6.0));
		c = mix(c, dark, within);
	} else if (luck < few * 1.7) {
		// Soaked through and crumbling at one corner.
		c *= mix(vec3(1.0), vec3(0.56, 0.47, 0.34) * (0.85 + 0.3 * wn(p * 7.0)), within);
		float gone = u.x + u.y - 0.42 - 0.22 * wn(p * 9.0) - 0.4 * wh(id + 2.0);
		c = mix(c, vec3(0.032, 0.027, 0.022), within * (1.0 - smoothstep(-0.01 - px, 0.01, gone)));
	}
	return c * mix(0.97, 0.91, third);
}

// What dresses the walls: the padded band at shoulder height (1.16 to 1.96 m) ripped here and there, the paint above.
vec3 worn_dress(vec3 c, float px) {
	vec3 a = abs(wnorm);
	if (a.y > 0.5) {
		return c;
	}
	float third = step(1.5, wear);
	float up = mod(wpos.y, 3.2);
	if (up > 2.05) {
		return worn_wall(c, 0.0, vec2(0.0), px);
	}
	if (up < 1.17 || up > 1.95) {
		return c;
	}
	float along = a.x > a.z ? wpos.z : wpos.x;
	float off = a.x > a.z ? wpos.x : wpos.z;
	vec2 id = vec2(floor(along / 1.3) * 1.7 + floor(off * 0.5 + 0.5) * 9.1 + step(0.0, wnorm.x + wnorm.z), wear_at.y + floor(wpos.y / 3.2) * 13.0 + step(a.x, a.z) * 5.0);
	c *= 1.0 - mix(0.05, 0.14, third) * wn(vec2(along, up) * 5.0 + id);
	if (wh(id) < mix(0.24, 0.44, third)) {
		vec2 at = vec2(fract(along / 1.3) * 1.3 - 0.35 - 0.6 * wh(id + 5.0), up - 1.40 - 0.32 * wh(id + 7.0));
		c = ripped(c, turned(at, (wh(id + 3.0) - 0.5) * 2.0), vec2(0.13 + 0.15 * wh(id + 9.0), mix(0.036, 0.055, third) + 0.03 * wh(id + 2.0)), wh(id + 1.0) * 90.0, px);
	}
	return c;
}

// Whether a net has a hole here: one in some places, its cords cut in steps of the mesh.
bool holed() {
	float along = abs(wnorm.x) > abs(wnorm.z) ? wpos.z : wpos.x;
	float up = mod(wpos.y, 3.2);
	vec2 id = vec2(floor(along / 2.0), floor(wpos.y / 3.2) * 7.0 + 3.0) + wear_at;
	if (wh(id) > mix(0.45, 0.85, step(1.5, wear))) {
		return false;
	}
	vec2 knot = floor(vec2(along, up) * 10.0) / 10.0 + 0.05;
	vec2 q = knot - vec2((floor(along / 2.0) + 0.35 + 0.3 * wh(id + 2.0)) * 2.0, 1.85 + 0.6 * wh(id + 4.0));
	q.x += q.y * (wh(id + 6.0) - 0.5);
	return length(q * vec2(1.0, 0.72)) < (0.22 + 0.18 * wh(id + 8.0)) * (0.7 + 0.6 * wh(floor(vec2(along, up) * 10.0) + 0.3));
}

// A slide: scratched pale where it was slid on, and cracked.
vec3 worn_slide(vec3 c, float px) {
	float third = step(1.5, wear);
	float f = wn(opos.xz * 2.1 + opos.y * 1.3) * 0.5 + wn(opos.xz * 7.0 + opos.y * 5.0) * 0.3 + wn(opos.xz * vec2(30.0, 30.0) + opos.y * 23.0) * 0.2;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(l) * vec3(1.05, 1.0, 0.9) + 0.05, smoothstep(0.46, 0.66, f) * mix(0.35, 0.6, third));
	vec2 p = opos.xz * 2.3 + vec2(opos.y * 1.7, 3.0);
	float crack = abs(wn(p) - 0.5) + abs(wn(p * 3.1) - 0.5) * 0.12;
	float where = step(mix(0.62, 0.50, third), wn(p * 0.6 + 9.0));
	return c * (1.0 - where * 0.6 * (1.0 - smoothstep(0.004, 0.010 + px, crack)) / (1.0 + px * 30.0));
}

// The lip at a slide's foot, snapped off raggedly from one corner: how far inside what is left a point is (m; under 0 it
// is gone). Everywhere else on the slide a whole metre.
float slide_lip() {
	if (opos.y > 0.10 || opos.x > -0.70) {
		return 1.0;
	}
	float along = smoothstep(0.25, 0.62, (opos.z + 0.15) / 0.71);
	float bite = mix(0.075, 0.21, step(1.5, wear)) * along * (0.72 + 0.56 * wn(vec2(opos.z * 13.0, 3.0)));
	return opos.x + 1.03 - bite;
}

vec3 palette(float k) {
	float i = mod(k, 4.0);
	return i < 0.5 ? pal0.rgb : (i < 1.5 ? pal1.rgb : (i < 2.5 ? pal2.rgb : pal3.rgb));
}

vec3 pal_map(vec3 tl) {
	float l = dot(tl, vec3(0.2126, 0.7152, 0.0722));
	float mx = max(tl.r, max(tl.g, tl.b));
	float mn = min(tl.r, min(tl.g, tl.b));
	float sat = (mx - mn) / max(mx, 0.0001);
	vec3 ch = tl / max(tl.r + tl.g + tl.b, 0.0001);
	vec3 best = pal0.rgb;
	float bd = 1e9;
	for (int i = 0; i < 4; i++) {
		vec3 p = i == 0 ? pal0.rgb : (i == 1 ? pal1.rgb : (i == 2 ? pal2.rgb : pal3.rgb));
		vec3 d = ch - p / (p.r + p.g + p.b);
		float dd = dot(d, d);
		if (dd < bd) {
			bd = dd;
			best = p;
		}
	}
	vec3 own = tl / photo_ref * photo_grey;
	vec3 plastic = best * clamp(l / photo_ref, 0.35, 1.30);
	return mix(own, plastic, smoothstep(0.35, 0.60, sat));
}

void fragment() {
	vec2 uv = UV;
	if (triplanar > 0.5) {
		vec3 n = abs(wnorm);
		uv = n.y > 0.5 ? wpos.xz * 0.5 : (n.x > n.z ? wpos.zy * 0.5 : wpos.xy * 0.5);
	}
	vec3 an = abs(wnorm);
	vec2 wuv = an.y > 0.5 ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	vec4 t = texture(albedo_tex, uv);
	if (photo > 0.5) {
		t = texture(photo_tex, wuv * photo_scale);
	}
	if (mode > 3.5) {
		t = texture(photo_tex, UV);
		if (photo_pal > 0.5) {
			t.rgb = pal_map(t.rgb);
		}
		t.rgb *= photo_gain;
	}
	if (scissor > 0.0 && t.a < scissor) discard;
	if (mode > 4.5) {
		t.rgb *= COLOR.r < 0.5 ? own_a.rgb : (COLOR.g < 0.5 ? col_b.rgb : vec3(1.0));
	}
	vec3 c = t.rgb;
	float corr = 0.0;
	float glow = 0.0;
	if (mode < 0.5) {
		corr = COLOR.r;
	} else if (mode < 1.5) {
		c *= COLOR.rgb;
		glow = 1.0 - COLOR.a;
	} else if (mode < 2.5) {
		corr = COLOR.r;
		float k = floor((wpos.x + wpos.z) * 0.5 + 0.013);
		c = mix(c, c * palette(k), t.a);
	} else if (mode < 3.5) {
		corr = COLOR.r;
		vec2 q = floor(wpos.xz);
		c *= palette(q.x + 2.0 * q.y + floor(q.y * 0.5));
	} else {
		corr = corr_fixed;
	}
	if (detail_amt > 0.0) {
		c *= mix(1.0, texture(detail_tex, wuv * detail_scale).r * 2.0, detail_amt);
	}
	if (grime_amt > 0.0) {
		float ga = grime_amt;
		if (grime_band > 0.5) {
			float hy = mod(wpos.y + 0.01, 3.2);
			ga *= clamp(1.0 - smoothstep(0.5, 1.15, hy) + smoothstep(2.65, 3.15, hy), 0.0, 1.0);
		}
		c *= mix(vec3(1.0), texture(grime_tex, wuv * grime_scale).rgb * 2.0, ga);
	}
	float b = smoothstep(0.25, 1.0, corr) * bleach;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(l) * 0.8 + 0.16, b);
	if (wear > 0.0 && wear_part != 4) {
		float px = max(length(dFdx(wpos)), length(dFdy(wpos)));
		if (wear_part == 1) {
			c = worn_wall(c, t.a, uv, px);
		} else if (wear_part == 2) {
			c = worn_mat(c, px);
		} else if (wear_part == 3) {
			c = worn_planks(c, px);
		} else if (wear_part == 5) {
			c = worn_ceiling(c, px);
		} else if (wear_part == 6) {
			c = worn_wall(c, 0.0, uv, px);
		} else if (wear_part == 7) {
			if (holed()) discard;
		} else if (wear_part == 8) {
			c = worn_dress(c, px);
		} else {
			float lip = slide_lip();
			if (lip < 0.0) discard;
			c = mix(worn_slide(c, px), vec3(0.62, 0.58, 0.50), 1.0 - step(0.016, lip));
		}
	}
	ALBEDO = c;
	ROUGHNESS = 0.85;
	EMISSION = c * (self_light + glow * 2.5) * energy;
	float d = length(VERTEX);
	FOG = vec4(haze.rgb * energy, 1.0 - exp(-d * haze_density));
}
