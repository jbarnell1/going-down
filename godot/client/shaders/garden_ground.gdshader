// WEAR3: the ground of the deeper Arboretums (client/wear_garden.gd). `part`: 1 the path, 2 the lawn, 3 the leaf litter.
// The path's stones have gone in places, down to a bed of cracked clay, and moss and grass come up between the rest; the
// lawn has browned and worn through to the earth; dead leaves have drifted against the hedges and over the edges. What
// lies where is as it was: most of a path is still its pale stones, most of a lawn still green, for the ground tells how
// loud a step on it is. `wear`: 1 the second time the place comes, 2 the third.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform sampler2D soft_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
// The garden's cells, what each is made of (sim/noise.gd) over 8: nought is a hedge or a building.
uniform sampler2D cells : filter_nearest, repeat_disable, hint_default_black;
uniform int part = 1;
uniform float wear = 1.0;
uniform vec2 wear_at = vec2(0.0);

varying vec3 wpos;
varying vec3 wnorm;

float gh(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float gn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(gh(i), gh(i + vec2(1.0, 0.0)), f.x), mix(gh(i + vec2(0.0, 1.0)), gh(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How much paler the stones of the path are that have worked loose.
const float BLEACHED = 1.28;
// From how near to how far from the path the ground beside it comes to its full wear, the second time and the third.
const vec2 BESIDE_2 = vec2(0.7, 1.5);
const vec2 BESIDE_3 = vec2(0.55, 1.3);

int cell_at(vec2 c) {
	return int(texelFetch(cells, ivec2(clamp(c, vec2(0.0), vec2(33.0))), 0).r * 255.0 / 24.0 + 0.5);
}

// How far it is, in metres, to the nearest side of this cell behind which the ground is another (x), there is none (y),
// twigs lie (z; nought among them), or a path runs (w).
vec4 sides(vec2 p) {
	vec2 c = floor(p * 0.5);
	vec2 f = p - c * 2.0;
	int own = cell_at(c);
	vec4 near = vec4(9.0, 9.0, own == 4 ? 0.0 : 9.0, 9.0);
	for (int i = 0; i < 4; i++) {
		vec2 d = i == 0 ? vec2(1.0, 0.0) : (i == 1 ? vec2(-1.0, 0.0) : (i == 2 ? vec2(0.0, 1.0) : vec2(0.0, -1.0)));
		int other = cell_at(c + d);
		float far = i == 0 ? 2.0 - f.x : (i == 1 ? f.x : (i == 2 ? 2.0 - f.y : f.y));
		if (other == 4) {
			near.z = min(near.z, far);
		}
		if (other == 3) {
			near.w = min(near.w, far);
		}
		if (other == 0) {
			near.y = min(near.y, far);
		} else if ((other == 3) != (own == 3) || (other == 1) != (own == 1)) {
			near.x = min(near.x, far);
		}
	}
	return near;
}

// Dead leaves, each a hand long, thick to the amount asked: rgb and whether there is one here.
vec4 leaves(vec2 p, float thick) {
	vec4 got = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * 9.0 + float(i) * vec2(0.43, 0.71);
		vec2 id = floor(q) + float(i) * 53.0;
		float a = gh(id + 3.0) * 6.28;
		vec2 u = fract(q) - 0.5;
		u = vec2(u.x * cos(a) + u.y * sin(a), u.y * cos(a) - u.x * sin(a));
		float in_ = step(abs(u.x) * 1.0 + abs(u.y) * 1.9, 0.46) * step(gh(id + 9.0), thick);
		float h = gh(id + 21.0);
		vec3 c = mix(vec3(0.42, 0.20, 0.055), h < 0.4 ? vec3(0.52, 0.36, 0.12) : vec3(0.27, 0.115, 0.045), step(0.4, abs(h - 0.4) + 0.2));
		c *= (0.8 + 0.4 * gh(id + 31.0)) * mix(0.6, 1.0, smoothstep(0.0, 0.06, abs(u.y)));
		got = mix(got, vec4(c, 1.0), in_);
	}
	return got;
}

// How far it is to the crack between two dried plates, in cells.
float plates(vec2 p) {
	vec2 c = floor(p);
	float one = 9.0;
	float two = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = c + vec2(float(x), float(y));
			float d = distance(p, id + 0.15 + 0.7 * vec2(gh(id + 2.0), gh(id + 8.0)));
			if (d < one) {
				two = one;
				one = d;
			} else {
				two = min(two, d);
			}
		}
	}
	return two - one;
}

vec3 earth(vec2 p, vec3 tone) {
	vec3 c = tone * (0.66 + 0.36 * gn(p * 5.0) + 0.32 * gn(p * 23.0));
	float dried = smoothstep(0.40, 0.60, gn(p * 0.9 + 77.0));
	return c * mix(1.0, mix(0.50, 1.0, smoothstep(0.02, 0.10, plates(p * 4.5 + 0.35 * gn(p * 9.0)))), dried);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float third = step(1.5, wear);
	vec2 p = wpos.xz;
	vec2 at = p + wear_at;
	vec3 c = (part == 3 ? texture(soft_tex, UV).rgb : texture(tex, UV).rgb) * COLOR.rgb;
	vec4 side = sides(p);
	// A twig fall is known by its pale sticks on dark litter: under it and round it the ground stays whole and bare of leaves.
	float calm = smoothstep(0.1, 0.7, side.z);
	// The path is the pale line people walk by: its middle keeps its stones, and the ground beside it grows no paler.
	float edge = 1.0 - smoothstep(0.22, 0.35, min(side.x, side.y) - 0.10 * (gn(at * 3.3) - 0.5));
	vec2 reach = mix(BESIDE_2, BESIDE_3, third);
	float beside = smoothstep(reach.x, reach.y, side.w);
	float rough = gn(at * 7.3) * 0.65 + gn(at * 19.0) * 0.35;
	float drift = 0.0;
	if (part == 1) {
		// In patches the stones have worked loose and lie another way, bleached, with a dark joint round the patch.
		float loose = gn(at * 1.3 + 90.0) * 0.65 + gn(at * 4.7) * 0.35 - mix(0.53, 0.43, third);
		vec3 moved = texture(tex, UV + vec2(0.37, 0.61)).rgb * COLOR.rgb;
		c = mix(c * mix(1.06, 1.15, third), moved * BLEACHED, step(0.0, loose));
		c *= mix(0.45, 1.0, smoothstep(0.0, 0.012, abs(loose)));
		float f = gn(at * 0.62) * 0.55 + gn(at * 1.9 + 8.0) * 0.28 + rough * 0.17;
		float line = mix(0.500, 0.440, third);
		float gone = edge * smoothstep(line, line + 0.012, f);
		float lum = dot(c, vec3(0.30, 0.59, 0.11));
		// Moss in the joints, and over the stones only along the edges.
		float g = gn(at * 1.15 + 60.0) * 0.5 + gn(at * 4.1 + 20.0) * 0.28 + rough * 0.22;
		float joint = 1.0 - smoothstep(0.03, mix(0.10, 0.19, edge), lum);
		vec3 moss = mix(vec3(0.075, 0.125, 0.022), vec3(0.23, 0.34, 0.065), gn(at * 27.0) * gn(at * 11.0 + 5.0) * 1.9);
		c = mix(c, moss, joint * smoothstep(0.36, 0.52, g));
		c = mix(c, moss, edge * smoothstep(0.0, 0.02, g - mix(0.500, 0.430, third)));
		// Where the stones have gone: a rim of loose ones, the clay sunk under it, a stone left here and there.
		vec3 clay = earth(at, vec3(0.215, 0.190, 0.160)) * mix(0.45, 1.0, smoothstep(line, line + 0.05, f));
		float grit = step(0.66, gh(floor(at * 34.0)));
		clay = mix(clay, vec3(0.50, 0.475, 0.43) * (0.6 + 0.6 * gh(floor(at * 34.0) + 4.0)), grit * 0.8);
		float left_ = step(0.62, gn(at * 9.0 + 70.0) * 0.6 + gn(at * 21.0) * 0.4);
		c *= 1.0 + 0.35 * edge * smoothstep(line - 0.03, line, f);
		c = mix(c, clay, gone * (1.0 - left_));
		drift = smoothstep(0.40, 0.0, side.y) * mix(0.55, 1.0, third) + smoothstep(0.30, 0.0, side.x) * mix(0.30, 0.65, third);
	} else if (part == 2) {
		float f = gn(at * 0.55 + 30.0) * 0.55 + gn(at * 1.7 + 4.0) * 0.27 + rough * 0.18;
		float lum = dot(c, vec3(0.30, 0.59, 0.11));
		// Nobody mows: what lives has grown long, in light tufts.
		float tuft = smoothstep(0.42, 0.62, gn(at * 2.7 + 50.0) * 0.55 + gn(at * vec2(24.0, 9.0)) * 0.45 + 0.08 * third);
		c = mix(c, vec3(0.20, 0.31, 0.070) * (0.55 + 0.8 * gn(at * vec2(37.0, 14.0) + 5.0)), tuft * mix(0.80, 0.90, third) * mix(0.35, 1.0, beside));
		float dry = smoothstep(mix(0.595, 0.45, third), mix(0.625, 0.48, third), f);
		c = mix(c, lum * vec3(3.0, 2.1, 0.80) * (0.8 + 0.5 * gn(at * vec2(31.0, 9.0))), dry * mix(0.75, 0.9, third) * mix(0.25, 1.0, beside));
		float bare = calm * beside * smoothstep(0.0, 0.012, f - mix(0.655, 0.600, third));
		c = mix(c, earth(at, vec3(0.36, 0.265, 0.155)), bare);
		drift = smoothstep(0.75, 0.0, side.y) * mix(0.6, 1.0, third) + smoothstep(0.45, 0.0, side.x) * mix(0.25, 0.6, third);
	} else {
		// Washed out: the litter gone from the roots and the dry earth.
		float f = gn(at * 0.7 + 90.0) * 0.55 + gn(at * 2.1 + 14.0) * 0.27 + rough * 0.18;
		float bare = calm * beside * smoothstep(0.0, 0.015, f - mix(0.515, 0.500, third));
		vec3 dry = earth(at, vec3(0.53, 0.350, 0.215));
		float root = 1.0 - smoothstep(0.012, 0.030, abs(gn(at * 0.9 + 7.0) - 0.5) + 0.02 * rough);
		dry = mix(dry, vec3(0.50, 0.36, 0.22) * (0.7 + 0.5 * gn(at * 30.0)), root);
		c = mix(c, dry, bare);
		drift = 0.34 + 0.08 * third + smoothstep(0.75, 0.0, side.y) * mix(0.5, 0.9, third) + smoothstep(0.30, 0.0, side.x) * mix(0.2, 0.45, third);
	}
	vec4 leaf = leaves(p, calm * mix(part == 1 ? 1.0 : 0.6, 1.0, beside) * drift * smoothstep(0.32, 0.62, gn(at * 0.8 + 11.0) * 0.6 + rough * 0.4 + 0.12 * third));
	ALBEDO = mix(c, leaf.rgb, leaf.a);
}
