// Walls, floors and ceilings. COLOR.r is how corrupt this spot is (0 near the lift, 1 farthest),
// COLOR.g a per-face random number. Clean: the texture as painted. Corrupt: grime, a sick yellow
// cast, and rust stains blotched in from a world-space projection.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D stain_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float stain_amount = 1.0;
uniform float self_light = 0.0;
uniform float tile_wear = 0.0;
// LA1, the Clinic's ceiling (0 leaves a material as it was): `whiten` pulls the texture toward clean pale tiles near
// the lift, fading out with the corruption; `grid_m` draws a suspended ceiling's grid of that pitch (metres) on a
// level face; `self_dirt` is how much of the self light the corruption takes away.
uniform float whiten = 0.0;
uniform float grid_m = 0.0;
uniform float self_dirt = 0.85;
// LA3, the Clinic's walls (0 leaves a material as it was): each 2 m panel of paint (one repeat of the texture) is
// mirrored or not by a hash of where it is, so the scratches stop lining up in a row (a mirrored panel still meets its
// neighbours seamlessly), and a second kind of mark is mixed in: short scuffs at trolley and shoulder height, a few
// near the lift and more with the walk from it.
uniform float wall_vary = 0.0;

// WEAR1, the floors under the seventh (client/wear.gd; 0 leaves a material exactly as it was): the paint gone from the
// walls in patches down to the plaster (2: down to the laths), water run down from the ceiling, a worn floor with
// chipped corners, dark joints. Little near the lift, more with the walk from it. `wear_at`: where on the pattern this
// floor begins. A triangle whose COLOR.a is under a half is one of the broken things merged into this mesh: its colour
// is COLOR.rgb, its corruption COLOR.a over 0.45, UV its middle on the floor (x, z). `wear_clear`, `wear_storey`: boxes
// (x, z, x, z) on a storey where a danger stands: no broken thing is drawn there, and where 10 is added to the storey
// the surfaces are calm as well, so its own marks are read.
uniform float wear = 0.0;
uniform vec2 wear_at = vec2(0.0);
uniform vec4 wear_clear[24];
uniform float wear_storey[24];

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (wear > 0.0 && COLOR.a < 0.5) {
		for (int i = 0; i < 24; i++) {
			vec4 b = wear_clear[i];
			if (b.z > b.x && UV.x > b.x && UV.x < b.z && UV.y > b.y && UV.y < b.w && mod(wear_storey[i], 10.0) == floor(wpos.y / 3.2)) {
				VERTEX = vec3(0.0);
			}
		}
	}
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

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

float wf(vec2 p) {
	return wn(p) * 0.52 + wn(p * 2.3 + 17.0) * 0.26 + wn(p * 6.1 + 41.0) * 0.14 + wn(p * 17.0 + 5.0) * 0.08;
}

// How worn this spot is, 0 to 1: `t` its corruption.
float wear_here(float t) {
	float grow = smoothstep(0.05, 0.8, t);
	return wear < 1.5 ? mix(0.18, 0.62, grow) : mix(0.45, 1.0, grow);
}

// 0 in the middle of a calm box, 1 from half a metre outside it.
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

vec3 worn_wall(vec3 c, vec3 grime, float a, float px) {
	float up = mod(wpos.y, 3.2);
	float side = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	float line = floor(dot(wpos.xz, abs(wnorm.xz)) * 0.5 + 0.5);
	vec2 p = vec2(side + line * 13.7 + (wnorm.x + wnorm.z) * 5.3, up + floor(wpos.y / 3.2) * 11.0) + wear_at;
	// Water, from the ceiling down: how far it ran, a stained field with a tide line at its foot, runs in it.
	float ran = a * (0.15 + 2.6 * pow(wn(vec2(p.x * 0.9, 3.7)), 2.2)) + 0.16 * a * (wn(vec2(p.x * 7.0, 9.1)) - 0.5);
	float from_top = 3.2 - up;
	float wet = 1.0 - smoothstep(ran - 0.12, ran, from_top);
	float runs = 0.55 + 0.45 * wn(vec2(p.x * 11.0, up * 0.7));
	float tide = 1.0 - smoothstep(0.015, 0.05 + px, abs(from_top - ran + 0.05));
	tide *= step(0.12, ran);
	// Paint gone, down to the plaster: a ragged edge, the paint curling pale along it, a shadow under its upper lip.
	float bias = 0.10 * smoothstep(2.1, 3.1, up) + 0.07 * smoothstep(0.7, 0.05, up) + 0.05 * wet;
	float f = wf(p * vec2(1.25, 1.05)) + bias;
	float f_up = wf((p + vec2(0.0, 0.035)) * vec2(1.25, 1.05)) + bias;
	float at = mix(0.86, 0.56, a);
	float soft = 0.012 + px * 0.6;
	float gone = smoothstep(at, at + soft, f);
	float gone_up = smoothstep(at, at + soft, f_up);
	float curl = smoothstep(at - 0.03, at - 0.004, f) * (1.0 - gone);
	vec3 plaster = vec3(0.50, 0.48, 0.41) * (0.80 + 0.22 * wn(p * 6.0) + 0.18 * wn(p * 31.0)) * grime;
	c = mix(c, c * 1.22 + 0.03, curl * 0.7);
	c = mix(c, plaster, gone);
	if (wear > 1.5) {
		// The plaster gone too, down to the laths and the gaps between them: no darker than it must be, so that a
		// figure before it is still seen.
		float deep_at = at + 0.075;
		float deep = smoothstep(deep_at, deep_at + soft, f);
		float deep_up = smoothstep(deep_at, deep_at + soft, f_up);
		float lath = up / 0.052;
		float gap = smoothstep(0.30, 0.42, abs(fract(lath) - 0.5));
		gap = mix(gap, 0.35, clamp(px / 0.02 - 0.6, 0.0, 1.0));
		vec3 wood = vec3(0.42, 0.33, 0.22) * (0.75 + 0.5 * wh(vec2(floor(lath), floor(p.x * 0.8)))) * grime;
		c = mix(c, mix(wood, vec3(0.11, 0.095, 0.075), gap), deep);
		c *= 1.0 - 0.55 * deep * (1.0 - deep_up);
	}
	c *= 1.0 - 0.5 * gone * (1.0 - gone_up);
	c *= mix(vec3(1.0), vec3(0.74, 0.66, 0.47), wet * runs * (0.45 + 0.4 * a));
	c *= 1.0 - tide * vec3(0.28, 0.36, 0.48) * (0.5 + 0.5 * a);
	if (wear > 1.5) {
		// Mould under the ceiling, only on the most worn floors.
		float mould = a * smoothstep(0.52, 0.66, wf(p * 2.1 + 70.0) + 0.16 * smoothstep(1.3, 0.0, from_top) - 0.06);
		c *= 1.0 - mould * wet * vec3(0.62, 0.55, 0.62);
	}
	return c;
}

vec3 worn_floor(vec3 c, vec3 grime, float a, float px) {
	vec2 p = wpos.xz + wear_at;
	vec2 tile = wpos.xz * 2.0;
	vec2 q = fract(tile);
	// Joints open and dark, all alike.
	vec2 e = min(q, 1.0 - q) * 0.5;
	float joint = 1.0 - smoothstep(0.005, 0.014 + px, min(e.x, e.y));
	c *= 1.0 - joint * 0.42 * a / (1.0 + px * 60.0);
	// The pattern walked off, down to the pale backing: never darker than the floor beside it.
	float f = wf(p * 0.75);
	float at = mix(0.80, 0.50, a);
	float bare = smoothstep(at, at + 0.02 + px, f);
	// Its broken edge: a thin shadow just outside the bare part.
	float lip = smoothstep(at - 0.02, at - 0.004, f) * (1.0 - bare);
	vec3 backing = vec3(0.66, 0.66, 0.62) * (0.84 + 0.2 * wn(p * 7.0) + 0.12 * wn(p * 40.0)) * grime;
	c = mix(c, max(backing, c * 0.95), bare * (0.75 + 0.25 * wn(p * 3.0)));
	c *= 1.0 - 0.45 * lip * a;
	// Corners broken off: small pale triangles, a thin shadow along the break. One corner of four at a crossing.
	vec2 cross_ = floor(tile + 0.5);
	vec2 off = (tile - cross_) * 0.5;
	float pick = wh(cross_ + 5.0);
	vec2 way = vec2(wh(cross_ + 31.0) > 0.5 ? 1.0 : -1.0, wh(cross_ + 47.0) > 0.5 ? 1.0 : -1.0);
	float size = pick < a * 0.6 ? 0.08 + 0.16 * wh(cross_ + 9.0) : 0.0;
	if (size > 0.0 && off.x * way.x > 0.0 && off.y * way.y > 0.0) {
		float l = abs(off.x) + abs(off.y) + (wn(p * 22.0) - 0.5) * 0.03;
		float chip = 1.0 - smoothstep(size - 0.006, size + px, l);
		float rim = chip * smoothstep(size - 0.03 - px, size - 0.01, l);
		c = mix(c, vec3(0.68, 0.64, 0.55) * grime, chip);
		c *= 1.0 - 0.5 * rim;
	}
	// A tile risen at one side: a little light across it.
	float risen = step(wh(floor(tile) + 61.0), a * 0.35);
	c *= 1.0 + risen * 0.16 * (q.x - 0.5) * (wh(floor(tile) + 71.0) > 0.5 ? 1.0 : -1.0);
	return c;
}

vec3 worn_ceiling(vec3 c, float a, float px) {
	vec2 p = wpos.xz + wear_at + 53.0;
	// Grey bloom over many tiles at once. Never a brown ring and never one tile alone: those are a danger's.
	float f = wf(p * 0.6);
	float bloom = smoothstep(mix(0.74, 0.44, a), mix(0.86, 0.60, a), f);
	c *= mix(vec3(1.0), vec3(0.50, 0.52, 0.49), bloom * (0.6 + 0.4 * wn(p * 5.0)));
	// The rails rusted, the tiles bowed between them.
	vec2 g = abs(fract(wpos.xz / max(grid_m, 0.1) + 0.5) - 0.5) * max(grid_m, 0.1);
	float rail = 1.0 - smoothstep(0.012, 0.026 + px, min(g.x, g.y));
	c = mix(c, c * vec3(0.55, 0.40, 0.28), rail * a * (0.35 + 0.65 * wn(p * 2.7)) / (1.0 + px * 25.0));
	float bow = smoothstep(0.0, 0.25, min(g.x, g.y));
	c *= 1.0 - 0.22 * a * bow * wh(floor(wpos.xz / max(grid_m, 0.1)) + 3.0);
	return c;
}

void fragment() {
	vec2 uv = UV;
	float t = COLOR.r;
	float dirt = smoothstep(0.2, 0.85, t);
	float scuff = 0.0;
	if (wall_vary > 0.0 && abs(wnorm.y) < 0.5) {
		float panel = floor(uv.x);
		vec2 pid = vec2(panel, floor(dot(wpos.xz, abs(wnorm.xz)) * 0.5 + 0.5));
		if (hash(pid + 3.7) > 0.5) {
			uv.x = panel + 1.0 - fract(uv.x);
		}
		float along = fract(UV.x) * 2.0;
		float up = mod(wpos.y, 3.2);
		for (int k = 0; k < 3; k++) {
			float fk = float(k);
			float pick = hash(pid + vec2(11.3 + fk * 7.1, 5.9));
			if (pick > 0.35 + 0.55 * dirt) {
				continue;
			}
			vec2 c = vec2(0.2 + 1.6 * hash(pid + vec2(fk, 1.3)), mix(0.3, 0.95, hash(pid + vec2(fk, 2.9))));
			if (hash(pid + vec2(fk, 4.4)) > 0.6) {
				c.y = 1.4 + 0.3 * hash(pid + vec2(fk, 6.6));
			}
			float len = 0.12 + 0.3 * hash(pid + vec2(fk, 8.8));
			float slope = (hash(pid + vec2(fk, 9.9)) - 0.5) * 0.25;
			vec2 d = vec2(along, up) - c;
			float across = abs(d.y - d.x * slope);
			float body = (1.0 - smoothstep(0.004, 0.012, across)) * (1.0 - smoothstep(len * 0.4, len * 0.5, abs(d.x)));
			scuff = max(scuff, body * (0.45 + 0.3 * dirt));
		}
	}
	// The unmirrored uv's slopes pick the mip level, so a mirrored panel's edge never shows a seam.
	vec3 base = textureGrad(albedo_tex, uv, dFdx(UV), dFdy(UV)).rgb;
	base *= 1.0 - 0.5 * scuff;
	if (whiten > 0.0) {
		float lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
		vec3 clean = vec3(0.9, 0.92, 0.93) * (0.82 + 0.18 * lum / 0.6);
		base = mix(base, clean, whiten * (1.0 - smoothstep(0.1, 0.7, t)));
	}
	vec3 grimy = base * vec3(0.74, 0.70, 0.52);
	vec3 c = mix(base, grimy, dirt);
	if (grid_m > 0.0 && abs(wnorm.y) > 0.5) {
		vec2 g = abs(fract(wpos.xz / grid_m + 0.5) - 0.5) * grid_m;
		float bar = 1.0 - smoothstep(0.008, 0.016, min(g.x, g.y));
		c = mix(c, c * vec3(0.62, 0.62, 0.6), bar);
	}
	// Stains: wall plane coordinates (along the wall, height) or floor coordinates.
	vec2 sp = abs(wnorm.y) > 0.5 ? wpos.xz : vec2(wpos.x + wpos.z, wpos.y);
	vec2 cell = floor(sp / 1.7);
	float pick = hash(cell + COLOR.g);
	vec2 suv = fract(sp / 1.7);
	vec4 st = texture(stain_tex, suv);
	float k = step(1.0 - smoothstep(0.45, 1.0, t) * 0.45, pick) * st.a * stain_amount;
	c = mix(c, c * st.rgb * 1.15, k);
	float roughness = 0.85;
	float piece = 0.0;
	if (tile_wear > 0.0) {
		// The four 50 cm ceramic tiles across the texture. Lock wear to the tile,
		// with more visible heel scuffs and worn glaze further from the lift.
		vec2 tile = wpos.xz * 2.0;
		vec2 id = floor(tile);
		float grade = tile_wear * smoothstep(0.12, 0.82, t);
		float choice = hash(id + vec2(1.8, 3.3));
		vec2 centre = vec2(0.24, 0.33) + vec2(choice, hash(id + 19.3)) * 0.38;
		float angle = hash(id + 71.2) * 6.283185;
		vec2 along = vec2(cos(angle), sin(angle));
		vec2 off = fract(tile) - centre;
		vec2 scuff = vec2(dot(off, along), dot(off, vec2(-along.y, along.x)));
		float rubbed = 1.0 - smoothstep(0.38, 1.0, length(scuff / vec2(0.27, 0.075)));
		float drag = 1.0 - smoothstep(0.0, 0.026, abs(scuff.y + scuff.x * scuff.x * 1.3));
		drag *= 1.0 - smoothstep(0.10, 0.25, abs(scuff.x + 0.035));
		float heel = (rubbed * 0.13 + drag * 0.28) * step(0.32, choice) * grade;
		c *= (1.0 - heel) * (1.0 + (choice - 0.5) * (0.035 + grade * 0.12));
		roughness = mix(0.65, 0.94, clamp(grade * 0.65 + heel, 0.0, 1.0));
	}
	if (wear > 0.0) {
		float px = max(length(dFdx(wpos)), length(dFdy(wpos)));
		if (COLOR.a < 0.5) {
			// One of the broken things merged into this mesh.
			t = COLOR.a / 0.45;
			dirt = smoothstep(0.2, 0.85, t);
			c = COLOR.rgb * mix(vec3(1.0), vec3(0.80, 0.74, 0.58), dirt);
			roughness = 0.95;
			// It keeps a little of the mesh's own light on the dark side, or it would be a black shape there.
			piece = 0.3;
		} else {
			float a = wear_here(t) * wear_calm(wpos);
			vec3 grime = mix(vec3(1.0), vec3(0.84, 0.78, 0.62), dirt);
			if (abs(wnorm.y) < 0.5) {
				c = worn_wall(c, grime, a, px);
			} else if (wnorm.y > 0.0) {
				c = worn_floor(c, grime, a, px);
			} else {
				c = worn_ceiling(c, a, px);
			}
			roughness = mix(roughness, 0.95, a);
		}
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	EMISSION = c * self_light * max(1.0 - dirt * self_dirt, piece);
}
