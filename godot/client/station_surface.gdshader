// The Reactor's walls, floors and ceilings (client/station_view.gd): CC0 photo maps (godot/assets/reactor,
// SOURCES.md there) laid in world metres, so every wall, floor and ceiling in the station repeats at the same
// real-world scale whatever its cell. A slow world-space variation breaks the repeat. Walls with `dado` carry
// old green paint up to that height, a dark painted line on top and grime at the foot. COLOR.r is how corrupt
// this spot is (0 near the lift, 1 farthest) and COLOR.g a per-face random number, as surface.gdshader.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D paint_tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform sampler2D stain_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float stain_amount = 1.0;
uniform float self_light = 0.0;
// Metres of wall, floor or ceiling one copy of the map covers.
uniform float tile_m = 2.4;
uniform float paint_tile_m = 2.0;
// Height of the painted dado above each floor (0: plain concrete) and the storey height.
uniform float dado = 0.0;
uniform float storey = 3.2;
// LA8: the side rooms' walls and ceilings topped up to what a lit room reads as, where the battens' downward cones
// miss (client/station_view.gd _side_fill). fill_tex holds one texel per cell of the lower storey (red the walls' share,
// green the ceiling's, 0 for none: only the side rooms have any); `fill` is how much of it shows now (0 with the power
// cut, down with the lights in a blink). Walls take it from fill_from up to its full at fill_to, so the skirting, the
// floor and whatever lies on it are as they were; down-facing faces (the ceiling) take all of it; floors none.
uniform sampler2D fill_tex : filter_nearest, repeat_disable, hint_default_black;
uniform vec2 fill_area = vec2(1.0);
uniform float fill = 0.0;
uniform float fill_from = 0.6;
uniform float fill_to = 2.0;
// WEAR4: how long the station has stood (client/wear_station.gd): 0 as on a first visit, the picture as it always was; 1
// the second time a crew comes here, 2 the third. `wear_at` whole numbers from the floor's seed. `wear_calm`: spheres
// (the middle and how far) in which all is as it was, round what has to be read or worked there.
uniform float wear = 0.0;
uniform vec2 wear_at = vec2(0.0);
uniform vec4 wear_calm[16];

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float broken(vec2 p) {
	return vnoise(p * 0.62) * 0.50 + vnoise(p * 1.9 + 31.0) * 0.27 + vnoise(p * 6.0 + 5.0) * 0.15 + vnoise(p * 19.0 + 9.0) * 0.08;
}

// Concrete come off down to its steel: the bed rough and darker, its broken edge pale below and in shadow above, bars
// across it, rust run down from them. `up` 1 on a wall, 0 on a ceiling (no way is down there).
vec3 spalled(vec3 c, vec3 grain, vec2 p, float at, float up, float px) {
	float f = broken(p) - at;
	float edge = 0.012 + px;
	float hole = smoothstep(0.0, edge, f);
	float over = smoothstep(0.0, edge, broken(p + vec2(0.0, 0.045 * up)) - at);
	float lip = (1.0 - hole) * smoothstep(0.0, edge, broken(p + vec2(0.0, 0.035)) - at);
	float stones = vnoise(p * 34.0) * 0.6 + vnoise(p * 61.0) * 0.4;
	vec3 bed = grain * mix(vec3(0.42, 0.39, 0.34), vec3(0.88, 0.84, 0.76), stones);
	// The bars, a foot apart one way and two the other, each a little out of line and eaten through in places.
	vec2 bend = vec2(vnoise(vec2(p.y * 1.3, 4.0)), vnoise(vec2(p.x * 1.3, 8.0))) * 0.05;
	vec2 bar = abs(fract((p + bend) / vec2(0.31, 0.56)) - 0.5) * vec2(0.31, 0.56);
	float deep = smoothstep(0.035, 0.075, f);
	float w = 0.0095;
	float steel = max(clamp((w + px * 0.5 - bar.x) / px, 0.0, 1.0), clamp((w + px * 0.5 - bar.y) / px, 0.0, 1.0)) * min(1.0, 2.0 * w / px);
	steel *= deep * smoothstep(0.24, 0.32, vnoise(p * 3.7 + 70.0));
	bed = mix(bed * mix(0.62, 1.0, over), vec3(0.30, 0.135, 0.065) * (0.6 + 0.8 * stones), steel);
	// What the bars have wept: down the wall from the hole.
	float wept = 0.0;
	for (int i = 1; i <= 2; i++) {
		vec2 q = vec2(p.x + (vnoise(p * vec2(5.0, 1.0)) - 0.5) * 0.05, p.y + 0.28 * float(i));
		wept = max(wept, smoothstep(0.02, 0.08, broken(q) - at) * (1.25 - 0.4 * float(i)));
	}
	wept *= up * smoothstep(0.42, 0.62, vnoise(vec2(p.x * 11.0, 3.0)));
	c = mix(c, c * vec3(0.80, 0.52, 0.34), wept * 0.75);
	c = mix(c, bed, hole);
	return mix(c, grain * vec3(1.18, 1.14, 1.05), lip * 0.6 * up);
}

vec3 worn(vec3 c, vec3 grain, vec2 p, vec3 n, float hy, float t, float px) {
	float third = step(1.5, wear);
	float side = floor(dot(wpos, n) * 0.5 + 0.5);
	vec2 q = p + wear_at + vec2(side * 7.3, side * 3.1);
	if (n.y > 0.5) {
		// The floor: hairline cracks with the slab's own colour gone round them, and where water has stood and dried. Never
		// strong: whatever lies there is read as before.
		float wet = vnoise(q * 0.45 + 9.0) * 0.7 + vnoise(q * 1.8) * 0.3;
		c *= mix(vec3(1.0), vec3(0.76, 0.75, 0.70), smoothstep(mix(0.52, 0.42, third), mix(0.78, 0.68, third), wet));
		float a = abs(vnoise(q * 0.8 + 40.0) + 0.35 * vnoise(q * 3.1) - 0.67);
		float crack = clamp((0.006 + 0.004 * third + px * 0.35 - a * 0.55) / px, 0.0, 1.0) * min(1.0, 0.012 / px);
		return c * (1.0 - crack * mix(0.35, 0.55, third) * smoothstep(0.45, 0.6, vnoise(q * 0.3 + 5.0)));
	}
	if (n.y < -0.5) {
		c = spalled(c, grain, q, mix(0.665, 0.575, third), 0.0, px);
		float w = vnoise(q * 0.5 + 60.0) * 0.72 + vnoise(q * 1.9 + 17.0) * 0.2 + vnoise(q * 6.0) * 0.08 - mix(0.60, 0.51, third);
		return c * mix(vec3(1.0), vec3(0.72, 0.66, 0.54), smoothstep(0.0, 0.03, w) * (1.0 - 0.4 * smoothstep(0.04, 0.10, w)));
	}
	if (dado > 0.0 && hy < dado + 0.04) {
		// The old green paint let go of the wall in sheets: bare concrete, a pale edge above each, a thin shadow under it.
		float rise = 0.10 * smoothstep(0.7, 0.05, hy);
		float at = mix(0.60, 0.485, third) - rise;
		float f = broken(q * 1.25 + 50.0) - at;
		float off = smoothstep(0.0, 0.010 + px, f);
		float under = (1.0 - off) * smoothstep(0.0, 0.010 + px, broken((q - vec2(0.0, 0.018)) * 1.25 + 50.0) - at);
		c = mix(c, grain * mix(0.60, 0.92, smoothstep(0.0, 0.5, hy)) * (0.9 + 0.2 * vnoise(q * 9.0)), off);
		c = mix(c, c * 1.5 + 0.03, under * 0.5);
	}
	c = mix(c, spalled(c, grain, q, mix(0.66, 0.565, third) - 0.03 * smoothstep(2.2, 3.1, hy), 1.0, px), smoothstep(0.02, 0.10, hy));
	// Water down from the slab over it, leaving lime.
	float ran = max(0.0, vnoise(vec2(q.x * 0.8, side + 40.0)) - mix(0.50, 0.36, third)) * mix(3.0, 4.2, third) * (0.4 + vnoise(vec2(q.x * 4.6, side + 3.0)));
	float fell = storey - hy;
	float wet = step(0.03, ran) * (1.0 - smoothstep(ran * 0.6, ran, fell));
	c *= mix(vec3(1.0), vec3(0.66, 0.64, 0.56), wet * (0.35 + 0.5 * vnoise(vec2(q.x * 9.0, hy * 0.6))));
	float lime = wet * smoothstep(0.62, 0.80, vnoise(vec2(q.x * 15.0, side + 21.0)));
	c = mix(c, vec3(0.50, 0.49, 0.43) * (0.7 + 0.5 * vnoise(q * 16.0)), lime * mix(0.35, 0.6, third));
	// What grows here has got into the walls, from the floor up and more the further in: thin roots, never a mass.
	float in_ = smoothstep(0.15, 0.6, t) * mix(0.55, 1.0, third);
	vec2 g = q + vec2(vnoise(q * 1.7), vnoise(q * 1.7 + 9.0)) * 0.5;
	float r1 = abs(vnoise(g * vec2(2.2, 0.8)) - 0.5);
	float r2 = abs(vnoise(g * vec2(5.1, 2.0) + 30.0) - 0.5);
	float reach = in_ * smoothstep(mix(1.2, 2.3, third), 0.1, hy + vnoise(q * 0.7) * 1.2);
	float root = max(clamp((0.050 - r1) / (0.020 + px), 0.0, 1.0), clamp((0.040 - r2) / (0.020 + px), 0.0, 1.0) * 0.7) * smoothstep(0.1, 0.5, reach);
	return mix(c, vec3(0.155, 0.062, 0.052) * (0.7 + 0.7 * vnoise(q * 23.0)), root * 0.85);
}

void fragment() {
	vec3 n = normalize(wnorm);
	bool level_face = abs(n.y) > 0.5;
	// Floor and ceiling: x and z. Walls: along the wall and up.
	vec2 p = level_face ? wpos.xz : vec2(abs(n.x) > abs(n.z) ? wpos.z : wpos.x, wpos.y);
	vec3 base = texture(albedo_tex, p / tile_m * vec2(1.0, -1.0)).rgb;
	float big = vnoise(p * 0.23 + 3.1) * 0.6 + vnoise(p * 0.71 + 9.7) * 0.4;
	base *= 0.86 + 0.28 * big;
	vec3 bare = base;
	if (!level_face && dado > 0.0) {
		float hy = mod(wpos.y + 0.001, storey);
		if (hy < dado) {
			vec3 paint = texture(paint_tex, p / paint_tile_m * vec2(1.0, -1.0)).rgb;
			base = paint * (0.9 + 0.2 * big);
		}
		float line = step(dado, hy) * step(hy, dado + 0.04);
		base = mix(base, vec3(0.09, 0.15, 0.11), line);
		base *= mix(0.62, 1.0, smoothstep(0.0, 0.5, hy));
	}
	float t = COLOR.r;
	if (wear > 0.0) {
		float calm = 1.0;
		for (int i = 0; i < 16; i++) {
			if (wear_calm[i].w > 0.0) {
				calm = min(calm, smoothstep(0.65, 1.0, distance(wpos, wear_calm[i].xyz) / wear_calm[i].w));
			}
		}
		float px = max(length(dFdx(wpos)), length(dFdy(wpos)));
		base = mix(base, worn(base, bare, p, n, mod(wpos.y + 0.001, storey), t, px), calm);
	}
	float dirt = smoothstep(0.2, 0.85, t);
	vec3 c = mix(base, base * vec3(0.74, 0.70, 0.52), dirt);
	vec2 sp = level_face ? wpos.xz : vec2(wpos.x + wpos.z, wpos.y);
	vec2 cell = floor(sp / 1.7);
	float pick = hash(cell + COLOR.g);
	vec4 st = texture(stain_tex, fract(sp / 1.7));
	float k = step(1.0 - smoothstep(0.45, 1.0, t) * 0.45, pick) * st.a * stain_amount;
	c = mix(c, c * st.rgb * 1.15, k);
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	EMISSION = c * self_light * (1.0 - dirt * 0.85);
	if (fill > 0.0 && wpos.y < storey && n.y < 0.5) {
		// The cell this face looks into: a wall's face sits a few centimetres inside its own cell.
		vec2 q = level_face ? wpos.xz : wpos.xz + n.xz * 0.3;
		vec2 mt = texture(fill_tex, q / fill_area).rg;
		float m = level_face ? mt.y : mt.x;
		float up = level_face ? 1.0 : smoothstep(fill_from, fill_to, mod(wpos.y + 0.001, storey));
		EMISSION += c * fill * m * up;
	}
}
