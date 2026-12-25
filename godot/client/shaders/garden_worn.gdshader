// WEAR3: a landmark's model on the deeper Arboretums (client/wear_garden.gd): client/prop.gdshader's picture and light, and
// over it what the years have done. `kind`: 0 stone, 1 the shed row, 2 the lodge, 3 the aviary, 4 the rose arch, 5 the
// bandstand. Boards are off the sheds and tiles off the roofs, down to the pale wood; bricks and chips of stone are out;
// moss and ivy come up from the ground. Above `moss_top` stone, iron and the arch's crown stay as they were, by which a
// landmark is known from afar. `wear`: 1 the second time the place comes, 2 the third.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform float wear = 0.0;
uniform float moss_top = 1.2;
uniform vec2 wear_at = vec2(0.0);
uniform int kind = 0;
// Where the model stands, and the cosine and sine of its turn.
uniform vec3 origin = vec3(0.0);
uniform vec2 turn = vec2(1.0, 0.0);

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

vec3 unturned(vec3 v) {
	return vec3(v.x * turn.x - v.z * turn.y, v.y, v.x * turn.y + v.z * turn.x);
}

// Where a point of the model has got to: the sheds' doors hang from one hinge, their ridges sag, the lodge's roof too.
vec3 fallen(vec3 m, float w) {
	float third = step(1.5, w);
	if (kind == 1) {
		float mx = m.x < 0.0 ? -0.5 : 0.5;
		if (m.z > 0.955 && m.z < 1.060 && abs(m.x - mx) < 0.3150 && m.y > 0.03 && m.y < 1.797 && !(m.x < 0.0 && abs(m.y - 1.02) < 0.32 && m.z > 1.024)) {
			float s = m.x < 0.0 ? 1.0 : -1.0;
			vec2 hinge = vec2(mx + 0.30 * s, 1.50);
			float a = s * mix(0.055, 0.125, third);
			vec2 d = m.xy - hinge;
			m.xy = hinge + vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
			m.z += 0.02 * abs(d.x);
		} else if (m.y > 1.95) {
			m.y -= mix(0.045, 0.13, third) * (1.0 - smoothstep(0.0, 1.05, abs(m.z + 0.15))) * smoothstep(1.95, 2.25, m.y);
		}
	} else if (kind == 2 && m.y > 2.5) {
		m.y -= mix(0.04, 0.11, third) * smoothstep(2.5, 3.0, m.y) * (1.0 - smoothstep(0.0, 1.0, abs(m.z)));
	} else if (kind == 5 && m.y > 2.75) {
		m.x += mix(0.03, 0.10, third) * smoothstep(2.75, 4.7, m.y);
	}
	return m;
}

void vertex() {
	if (wear > 0.0) {
		VERTEX = fallen(VERTEX, wear);
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

const vec3 RAW = vec3(0.50, 0.355, 0.205);

// Boards laid along a wall, `high` each: some gone, down to the studs and the pale inner boards. a: gone (1) or not.
vec4 boards_off(vec2 p, float side, float high, float line) {
	float course = floor(p.y / high);
	float y = p.y - course * high;
	float shift = gh(vec2(course, side)) * 0.6;
	float seg = floor((p.x + shift) / 0.62);
	float u = p.x + shift - seg * 0.62;
	float luck = gn(vec2(seg * 0.8, course * 0.42) + side * 17.0 + wear_at) * 0.62 + gh(vec2(seg, course) + side * 3.0 + wear_at) * 0.38;
	if (luck < line) {
		return vec4(0.0);
	}
	// The end it broke off at, white and splintered.
	float tooth = 0.015 + 0.055 * gn(vec2(p.y * 70.0, seg * 3.0 + course));
	if (gh(vec2(seg, course) + 5.0) < 0.75 && u < tooth) {
		return vec4(RAW * 1.45, 1.0);
	}
	float stud = step(abs(fract(p.x / 0.40 + 0.21) - 0.5), 0.095);
	float grain = 0.76 + 0.44 * gn(vec2(p.x * 3.0, p.y * 60.0));
	vec3 c = mix(RAW * 0.62 * grain, RAW * 1.12 * (0.8 + 0.4 * gn(vec2(p.x * 60.0, p.y * 3.0))), stud);
	c *= mix(0.25, 1.0, smoothstep(0.0, 0.012, abs(fract(p.y / 0.19) - 0.5) * 0.19 + stud));
	// The shadow of the board above.
	c *= mix(1.0, 0.35, smoothstep(high - 0.030, high - 0.012, y));
	return vec4(c, 1.0);
}

// Tiles or felt gone from a roof: battens, and the dark between them.
vec4 roof_off(vec2 p, float side, float line) {
	float f = gn(p * vec2(1.7, 2.3) + side * 11.0 + wear_at) * 0.66 + gh(floor(p / vec2(0.20, 0.10)) + side * 7.0) * 0.34;
	if (f < line) {
		return vec4(0.0);
	}
	float batten = step(abs(fract(p.y / 0.125) - 0.5), 0.29);
	float rafter = step(abs(fract(p.x / 0.46) - 0.5), 0.09);
	vec3 c = mix(vec3(0.085, 0.060, 0.038), RAW * (0.80 + 0.45 * gn(vec2(p.x * 2.5, p.y * 50.0))), max(batten, rafter * 0.7));
	return vec4(c, 1.0);
}

void fragment() {
	vec3 raw = texture(tex, UV).rgb;
	vec3 c = raw * albedo.rgb;
	if (wear > 0.0) {
		float third = step(1.5, wear);
		vec3 n = normalize(unturned(wnorm));
		vec3 m = unturned(wpos - origin);
		vec2 flat_ = length(n.xz) > 0.05 ? normalize(vec2(-n.z, n.x)) : vec2(1.0, 0.0);
		vec2 p = vec2(dot(m.xz, flat_), m.y);
		float side = floor(atan(n.z, n.x + 0.0001) * 1.2732 + 8.5);
		float brown = step(raw.b * 1.45, raw.r) * step(raw.g * 1.12, raw.r) * step(0.02, raw.r);
		vec4 off = vec4(0.0);
		if (kind == 1 && n.y < 0.45 && m.y > 0.03 && m.y < 2.5) {
			off = boards_off(p - vec2(0.0, 0.03), side, 0.158, mix(0.60, 0.49, third)) * brown;
		} else if ((kind == 1 && m.y > 1.95) || (kind == 2 && m.y > 2.2 && raw.r < raw.b * 1.35) || (kind == 5 && m.y > 2.55)) {
			if (n.y > 0.35 && n.y < 0.985) {
				off = roof_off(p, side, mix(0.60, 0.50, third));
			}
		} else if (kind == 2 && abs(n.y) < 0.3 && raw.r > raw.g * 1.55) {
			// Bricks out in patches, the old mortar bed behind them.
			vec2 b = p / vec2(0.215, 0.075);
			b.x += 0.5 * mod(floor(b.y), 2.0);
			float f = gn(p * 1.5 + side * 5.0 + wear_at) * 0.68 + gh(floor(b) + side) * 0.32;
			float hold = min(fract(b.x) * 0.215, fract(b.y) * 0.075);
			off = vec4(vec3(0.50, 0.42, 0.31) * (0.62 + 0.5 * gn(p * 22.0)) * mix(1.25, 0.8, step(0.010, hold)), step(mix(0.60, 0.50, third), f));
		}
		c = mix(c, off.rgb, off.a);
		float low = 1.0 - smoothstep(moss_top * 0.45, moss_top, m.y);
		float up = smoothstep(0.35, 0.75, n.y);
		vec2 q = mix(p, m.xz, step(0.6, abs(n.y)));
		if (kind == 0 || kind == 3 || kind == 4 || kind == 5) {
			// Chips and flakes gone, fresh and pale in stone, bare wood in the arch's white paint, and cracks.
			float f = gn(q * 6.0 + wear_at) * 0.6 + gn(q * 17.0 + 3.0) * 0.4;
			vec3 under = kind == 4 ? vec3(0.30, 0.19, 0.10) : (kind == 3 ? vec3(0.30, 0.115, 0.035) : vec3(0.52, 0.46, 0.37));
			c = mix(c, under * (0.7 + 0.6 * gn(q * 40.0)), low * smoothstep(0.0, 0.03, f - (kind == 4 ? mix(0.54, 0.44, third) : mix(0.62, 0.54, third))));
			float crack = abs(gn(q * 2.6 + wear_at + 20.0) + 0.12 * gn(q * 13.0) - 0.56);
			c *= mix(0.30, 1.0, max(1.0 - low, smoothstep(0.008, 0.022, crack)));
		}
		// Moss, bright: on ledges and roofs first, and up from the ground.
		float roof = (kind == 1 || kind == 2) ? step(1.95, m.y) * step(0.35, n.y) : 0.0;
		float spot = gn(q * 3.1 + 40.0) * 0.50 + gn(q * 9.7 + 17.0) * 0.32 + gn(q * 31.0) * 0.18;
		float want = max(low * (mix(0.36, 0.52, third) + 0.20 * up), roof * mix(0.36, 0.45, third));
		float moss = smoothstep(0.0, 0.035, want - spot) * (1.0 - off.a);
		c = mix(c, mix(vec3(0.075, 0.120, 0.020), vec3(0.24, 0.33, 0.065), gn(q * 37.0) * 0.6 + gn(q * 15.0) * 0.4), moss);
		// Ivy: runners from the ground, each leaf by itself.
		float climb = gn(vec2(q.x * 2.4 + side * 3.0, 7.0) + wear_at) * mix(1.1, 1.75, third) * moss_top - 0.15;
		if (m.y < climb && m.y < moss_top * 1.25 && n.y < 0.6) {
			// Two layers of leaves, each turned and set its own way, so that they lie in no rows.
			float leaf = 0.0;
			vec3 green = vec3(0.0);
			for (int i = 0; i < 2; i++) {
				vec2 g = q * (11.0 - 2.5 * float(i)) + float(i) * vec2(0.37, 0.61);
				vec2 id = floor(g) + float(i) * 41.0 + side * 9.0;
				float h = gh(id);
				float a = (gh(id + 5.0) - 0.5) * 2.4;
				vec2 u = fract(g) - 0.5 - 0.22 * (vec2(gh(id + 11.0), gh(id + 17.0)) - 0.5);
				u = vec2(u.x * cos(a) - u.y * sin(a), u.x * sin(a) + u.y * cos(a));
				float in_ = step(abs(u.x) * 1.15 + abs(u.y + 0.06) * 1.25, 0.44) * step(h, 0.72);
				green = mix(green, mix(vec3(0.065, 0.115, 0.030), vec3(0.20, 0.29, 0.080), gh(id + 23.0)) * mix(0.6, 1.1, smoothstep(0.0, 0.06, abs(u.x))), in_);
				leaf = max(leaf, in_);
			}
			c = mix(c * 0.7, green, leaf);
		}
	}
	ALBEDO = c;
}
