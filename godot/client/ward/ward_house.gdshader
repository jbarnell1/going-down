// AW1: every house wall, slab and partition of the Hanging Ward (client/ward/skin.gd house_box), one material at one
// world scale. The mesh tells each face what it is:
//   COLOR.r  1 outside (brick), 0 inside;
//   COLOR.b  the variant: outside, the house's finish (sooted, red, limewashed, black); inside, the room's (its floor's
//            stain, its dado colour, plaster or wallpaper above);
//   UV2.x    height: outside, above the house's floor (the damp plinth); inside, above the storey's floor (skirting,
//            dado, rail, the cornice's soot).
// Up faces inside are floors, down faces ceilings (whitewashed boards), the rest walls.
shader_type spatial;

uniform sampler2D brick_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D board_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paper_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brick_tile = 1.0;
uniform float plaster_tile = 1.0;
uniform float floor_tile = 2.0;
uniform float board_tile = 2.0;
uniform float paper_tile = 1.0;
uniform float wood_tile = 1.0;
// The second wallpaper: an old rose gone dirty and faded toward brown-grey (it read as a strong pink).
const vec3 WARD_PAPER_ROSE = vec3(0.50, 0.44, 0.41);
// WEAR4: how long these homes have hung (client/wear_ward.gd): 0 as on a first visit, the picture as it always was; 1 the
// second time a crew comes here, 2 the third. `wear_at` whole numbers from the floor's seed. `wear_calm`: spheres (the
// middle and how far) in which a wall stays whole, round what has to be read there.
uniform float wear = 0.0;
uniform vec2 wear_at = vec2(0.0);
uniform vec4 wear_calm[8];
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 pick(int k, vec3 a, vec3 b, vec3 c, vec3 d) {
	return k == 0 ? a : (k == 1 ? b : (k == 2 ? c : d));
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

// How far plaster has let go at `p` (metres on the wall): broad falls with a broken edge.
float loose(vec2 p) {
	return wn(p * 0.85) * 0.50 + wn(p * 2.3 + 31.0) * 0.27 + wn(p * 7.0 + 5.0) * 0.15 + wn(p * 21.0 + 9.0) * 0.08;
}

// What is behind the plaster: laths nailed across (`kind` 0) or the house's brick. `p` metres on the wall, up the second.
vec3 behind(vec2 p, vec2 uv, float kind, float px) {
	if (kind > 0.5) {
		return texture(brick_tex, uv / brick_tile).rgb * vec3(1.05, 0.92, 0.84);
	}
	float at = p.y / 0.056 + 0.35 * wn(vec2(p.x * 0.9, floor(p.y / 0.056) * 3.7));
	float gap = smoothstep(0.30, 0.40, abs(fract(at) - 0.5));
	gap = mix(gap, 0.35, clamp(px / 0.022 - 0.5, 0.0, 1.0));
	vec3 wood = vec3(0.34, 0.255, 0.17) * (0.72 + 0.5 * wh(vec2(floor(at), 3.0))) * (0.8 + 0.4 * wn(vec2(p.x * 5.0, floor(at))));
	return mix(wood, vec3(0.045, 0.04, 0.035), gap);
}

// A room's wall. `c` as it was, `skin` the plaster under its paper and paint, `h` over the storey's floor. `side` and
// `storey` tell this wall from the next: they only move the marks, so a hair's difference in them shows nowhere.
vec3 worn_wall(vec3 c, float grain, int variant, float h, vec2 uv, float side, float storey, float px) {
	float third = step(1.5, wear);
	float q = side * 2.7 + storey * 1.3;
	vec2 p = vec2(uv.x + side * 1.7 + wear_at.x, h + side * 0.9 + storey * 0.7 + wear_at.y);
	vec3 skin = grain * vec3(0.70, 0.65, 0.55) * (0.86 + 0.28 * wn(p * 5.0));
	float back_kind = variant == 0 || variant == 3 ? 0.0 : 1.0;
	float up = step(0.97, h);
	if (variant % 2 == 1) {
		// Paper, hung in sheets of two of its stripes. A sheet has come away from the top, ragged, further at one side.
		float s = uv.x * 1.5;
		float strip = floor(s) + wear_at.x;
		float su = fract(s);
		float torn = step(wn(vec2(strip, q)), mix(0.44, 0.82, third));
		float far = wn(vec2(strip + 211.0, q));
		float down = mix(0.12, 0.30, third) + mix(1.0, 2.5, third) * far * far * far;
		down += (wn(vec2(strip + 97.0, q)) - 0.5) * 0.9 * (su - 0.5) + (wn(vec2(s * 4.0, q + 1.0)) - 0.5) * 0.34 + (wn(vec2(s * 13.0, q + 5.0)) - 0.5) * 0.10;
		down = clamp(down, 0.03, 1.55) * torn;
		float edge = (2.91 - h) - down;
		float soft = 0.003 + px * 0.6;
		float bare = torn * (1.0 - smoothstep(-soft, soft, edge));
		float curl = 0.034 + (wn(vec2(s * 9.0, q + 2.0)) - 0.5) * 0.05;
		float pale = torn * (1.0 - bare) * (1.0 - smoothstep(-px * 0.5, px * 0.5, edge - curl));
		float shade = torn * clamp((0.007 + px * 0.5 - abs(edge - curl - 0.007)) / px, 0.0, 1.0) * min(1.0, 0.014 / px);
		// Behind it the plaster, streaked with old paste, and that gone here and there too.
		vec3 wall = skin * vec3(0.76, 0.78, 0.80) * (0.88 + 0.24 * wn(vec2(p.x * 26.0, h * 1.5)));
		float f = loose(p);
		float deep = smoothstep(0.0, 0.012 + px, f - mix(0.66, 0.565, third)) * smoothstep(0.06, 0.16, -edge);
		float over = smoothstep(0.0, 0.012 + px, loose(p + vec2(0.0, 0.035)) - mix(0.66, 0.565, third));
		wall = mix(wall, behind(p, uv, back_kind, px) * mix(0.45, 1.0, over), deep);
		c = mix(c, wall, bare * up);
		c *= 1.0 - 0.45 * shade * up;
		c = mix(c, grain * vec3(0.90, 0.85, 0.72), pale * 0.9 * up);
	} else {
		// Bare plaster has blown and come off in falls. Light comes from above: the hole's upper edge throws a shadow into it,
		// its lower edge is a pale broken lip.
		float at = mix(0.625, 0.545, third) - 0.05 * smoothstep(1.9, 2.8, h);
		float f = loose(p) - at;
		float hole = smoothstep(0.0, 0.010 + px, f) * up;
		float over = smoothstep(0.0, 0.010 + px, loose(p + vec2(0.0, 0.040)) - at);
		float lip = (1.0 - hole) * smoothstep(0.0, 0.010 + px, loose(p + vec2(0.0, 0.028)) - at);
		c = mix(c, behind(p, uv, back_kind, px) * mix(0.42, 1.0, over), hole);
		// Round a fall the plaster has lost its colour and stands loose.
		float near = smoothstep(-0.07, 0.0, f) * (1.0 - hole) * up;
		c = mix(c, skin * 1.05, near * 0.55);
		c = mix(c, grain * vec3(0.98, 0.94, 0.84), lip * 0.55 * up);
	}
	// The paint under the rail has flaked off the plaster, most where the damp comes up.
	float low = wn(p * vec2(2.4, 3.4) + 90.0) * 0.50 + wn(p * vec2(7.0, 9.0) + 50.0) * 0.32 + wn(p * 25.0) * 0.18 + 0.14 * smoothstep(0.6, 0.17, h);
	float flake = step(0.17, h) * smoothstep(0.92, 0.89, h) * smoothstep(0.0, 0.02 + px, low - mix(0.67, 0.58, third));
	c = mix(c, skin * 0.62, flake);
	// Water has run down from the ceiling and dried with a brown edge.
	float ran = max(0.0, wn(vec2(p.x * 0.9, q + 40.0)) - mix(0.52, 0.38, third)) * mix(2.6, 3.4, third) * (0.45 + 0.9 * wn(vec2(p.x * 5.0, q + 3.0)));
	float fell = 2.91 - h;
	float wet = step(0.02, ran) * (1.0 - smoothstep(ran - 0.12, ran, fell));
	float tide = step(0.12, ran) * (1.0 - smoothstep(0.012, 0.04 + px, abs(fell - ran + 0.04)));
	c *= mix(vec3(1.0), vec3(0.72, 0.62, 0.45), wet * (0.45 + 0.4 * wn(vec2(p.x * 11.0, h * 0.8))));
	c *= 1.0 - tide * vec3(0.12, 0.15, 0.20);
	return c;
}

// A ceiling's boards: the whitewash gone from some of them, over part of their length, and brown pools where water stood.
vec3 worn_ceiling(vec3 c, float board, vec2 at, float level, float px) {
	float third = step(1.5, wear);
	vec2 p = at + wear_at + level * 0.7;
	float plank = floor((at.x / board_tile - 0.061) * 9.0) + wear_at.x;
	float f = wn(p * 0.7) * 0.5 + wn(vec2(plank * 7.3, p.y * 1.6)) * 0.36 + wn(vec2(plank * 3.1 + p.x * 14.0, p.y * 9.0)) * 0.14;
	float bare = smoothstep(0.0, 0.05 + px, f - mix(0.60, 0.50, third));
	c = mix(c, board * board * vec3(0.44, 0.33, 0.23), bare * 0.85);
	float w = wn(p * 0.55 + 60.0) * 0.72 + wn(p * 2.1 + 17.0) * 0.20 + wn(p * 7.0 + 5.0) * 0.08 - mix(0.60, 0.52, third);
	float pool = smoothstep(0.0, 0.03 + px * 0.3, w);
	c *= mix(vec3(1.0), vec3(0.72, 0.62, 0.46), pool * 0.8);
	c *= mix(vec3(1.0), vec3(0.78, 0.68, 0.52), pool * (1.0 - smoothstep(0.015, 0.06, w)));
	return c;
}

// The brick outside: whole bricks gone pale where their faces have come off, limewash with most of it down, salt in runs
// under the eaves and the sills, and moss from the foot up.
vec3 worn_brick(vec3 c, vec3 brick, vec2 uv, float side, float h, int finish, float px) {
	float third = step(1.5, wear);
	vec2 p = uv * vec2(1.0, -1.0) + vec2(side * 1.7 + wear_at.x, side * 0.9 + wear_at.y);
	float red = smoothstep(0.02, 0.08, brick.r - brick.b);
	float row = floor(uv.y / brick_tile * 14.0);
	float cell = floor(uv.x / brick_tile * 4.6 + wh(vec2(mod(row, 97.0), 5.0)));
	float field = wn(p * 0.55 + 7.0) * 0.55 + wn(p * 1.9) * 0.20 + wh(vec2(mod(cell, 211.0), mod(row, 97.0))) * 0.25;
	float spall = smoothstep(0.0, 0.02, field - mix(0.695, 0.575, third)) * red;
	vec3 clay = vec3(0.285, 0.172, 0.125) * (0.7 + 0.5 * wn(p * 19.0));
	if (finish == 2) {
		// Under the wash: what is left of it hangs on in islands.
		float f = loose(p * 1.1) - mix(0.60, 0.47, third);
		c = mix(c, brick * vec3(0.95, 0.82, 0.74), smoothstep(0.0, 0.015 + px, f) * 0.9);
	} else {
		// A few bricks are out altogether, their beds dark.
		float out_ = step(0.985 - 0.07 * third, wh(vec2(mod(cell, 211.0) + 13.0, mod(row, 97.0) + 3.0))) * step(0.50, field);
		clay = mix(clay, vec3(0.025, 0.02, 0.018), out_);
		spall = max(spall, out_ * red);
	}
	c = mix(c, clay, spall * 0.85);
	float salt = smoothstep(0.50, 0.85, wn(vec2(p.x * 3.1, p.y * 0.45)) * 0.6 + wn(p * 0.8 + 50.0) * 0.5) * mix(0.14, 0.30, third);
	c = mix(c, vec3(0.26, 0.255, 0.23) * (0.7 + 0.5 * wn(p * 13.0)), salt);
	float moss = wn(p * 1.3 + 80.0) * 0.5 + wn(p * 5.0 + 20.0) * 0.3 + wn(p * 17.0) * 0.2 + 0.30 * smoothstep(1.5, 0.1, h);
	moss = smoothstep(0.0, 0.16, moss - mix(0.72, 0.58, third));
	c = mix(c, vec3(0.095, 0.115, 0.055) * (0.6 + 0.8 * wn(p * 31.0)), moss * 0.8);
	return c;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 p = world_position;
	vec2 wall_uv = abs(n.x) > abs(n.z) ? vec2(p.z, -p.y) : vec2(p.x, -p.y);
	int variant = clamp(int(floor(COLOR.b * 4.0)), 0, 3);
	float h = UV2.x;
	vec3 col;
	float px = 0.0;
	float calm = 1.0;
	if (wear > 0.0) {
		px = max(length(dFdx(p)), length(dFdy(p)));
		for (int i = 0; i < 8; i++) {
			if (wear_calm[i].w > 0.0) {
				calm = min(calm, smoothstep(0.65, 1.0, distance(p, wear_calm[i].xyz) / wear_calm[i].w));
			}
		}
	}
	if (COLOR.r > 0.5) {
		vec2 uv = abs(n.y) > 0.5 ? p.xz : wall_uv;
		vec3 brick = texture(brick_tex, uv / brick_tile).rgb;
		float lime = texture(plaster_tex, uv / (plaster_tile * 1.7)).r;
		col = brick * pick(variant, vec3(0.62, 0.55, 0.52), vec3(0.82, 0.72, 0.66), vec3(0.8, 0.76, 0.72), vec3(0.42, 0.40, 0.40));
		if (variant == 2) {
			// Limewash, flaking where the plaster map is dark: the brick shows through.
			col = mix(col, vec3(0.46, 0.45, 0.41) * (0.5 + lime), 0.62 * smoothstep(0.3, 0.6, lime));
		}
		if (wear > 0.0 && abs(n.y) < 0.5) {
			col = mix(col, worn_brick(col, brick, wall_uv, dot(p, n), h, variant, px), calm);
		}
		col *= mix(0.55, 1.0, smoothstep(0.05, 0.5, h));
	} else if (n.y > 0.5) {
		vec2 uv = variant % 2 == 0 ? p.xz : p.zx;
		float grain = texture(floor_tex, uv / floor_tile).r;
		col = grain * pick(variant, vec3(0.62, 0.44, 0.30), vec3(0.36, 0.26, 0.19), vec3(0.50, 0.52, 0.44), vec3(0.58, 0.34, 0.25));
	} else if (n.y < -0.5) {
		float board = texture(board_tex, p.xz / board_tile).r;
		col = board * vec3(0.78, 0.74, 0.66);
		if (wear > 0.0) {
			col = mix(col, worn_ceiling(col, board, p.xz, p.y, px), calm);
		}
	} else {
		float plaster = texture(plaster_tex, wall_uv / plaster_tile).r;
		vec3 upper = plaster * pick(variant, vec3(0.86, 0.80, 0.68), vec3(0.66, 0.74, 0.62), vec3(0.88, 0.74, 0.50), vec3(0.64, 0.68, 0.76));
		if (variant % 2 == 1) {
			// Wallpaper: a faded stripe with a small figure, the paper's own grime over it.
			float grime = texture(paper_tex, wall_uv / paper_tile).r;
			float stripe = smoothstep(0.42, 0.5, fract(wall_uv.x * 3.0)) * (1.0 - smoothstep(0.92, 1.0, fract(wall_uv.x * 3.0)));
			vec2 cell = fract(wall_uv * vec2(3.0, 2.5)) - vec2(0.2, 0.5);
			float figure = 1.0 - smoothstep(0.06, 0.1, length(cell * vec2(1.0, 1.5)));
			vec3 ground = pick(variant, vec3(0.0), vec3(0.62, 0.58, 0.42), vec3(0.0), WARD_PAPER_ROSE);
			upper = ground * (0.6 + 0.6 * grime) * mix(0.88, 1.0, stripe) * mix(1.0, 0.88, figure);
		}
		vec3 dado = plaster * pick(variant, vec3(0.24, 0.34, 0.27), vec3(0.42, 0.18, 0.15), vec3(0.34, 0.25, 0.18), vec3(0.20, 0.24, 0.32));
		vec3 wood = texture(wood_tex, wall_uv / wood_tile).rgb * 0.55;
		col = h < 0.92 ? dado : upper;
		if (h > 0.9 && h < 0.97) {
			col = wood * (h > 0.955 ? 0.7 : 1.0);
		}
		if (h < 0.17) {
			col = wood * (h > 0.15 ? 0.6 : 0.8);
		}
		if (wear > 0.0) {
			col = mix(col, worn_wall(col, plaster, variant, h, wall_uv, dot(p, n), p.y - h, px), calm);
		}
		// Soot under the ceiling and a little lamp-black at the cornice.
		col *= mix(1.0, 0.72, smoothstep(2.35, 2.95, h));
		if (h > 2.86 && h < 2.91) {
			col *= 0.7;
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
