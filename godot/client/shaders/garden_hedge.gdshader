// WEAR3: the hedges of the third time the Arboretum comes (client/wear_garden.gd). A living hedge is drawn as ever. A dead
// one, which its brown corners tell, has dropped most of its leaves: bare stems, pale before the dark between them, with
// leaves hanging on in places. Over a hand's breadth it is as light as the leaves were, so that whoever stands before it
// is seen as well as before; from twelve metres on its picture is the one it had.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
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

// One layer of twigs: in every cell of a grid one short stick, bent at its middle, at an angle of its own. How much of a
// stick there is here, 0 to 1.
float twigs(vec2 p, float cell, float thick, float key) {
	float got = 0.0;
	vec2 g = p / cell;
	vec2 c = floor(g);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 id = c + vec2(float(x), float(y));
			vec2 mid = (id + vec2(gh(id + key), gh(id + key + 7.0))) * cell;
			float a = (gh(id + key + 13.0) - 0.5) * 2.7;
			vec2 d = p - mid;
			d = vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
			d.x -= abs(d.y) * (gh(id + key + 19.0) - 0.5) * 0.8;
			float w = thick * (1.0 - 0.55 * abs(d.y) / cell);
			got = max(got, (1.0 - smoothstep(w * 0.4, w, abs(d.x))) * step(abs(d.y), cell * 0.95));
		}
	}
	return got;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb * COLOR.rgb;
	if (COLOR.r > COLOR.g * 1.15) {
		vec3 n = normalize(wnorm);
		vec2 p = vec2(abs(n.x) > abs(n.z) ? wpos.z : wpos.x, wpos.y) + vec2(wear_at.x, 0.0);
		p = (floor(p * 72.0) + 0.5) / 72.0;
		float front = twigs(p, 0.30, 0.017, 3.0);
		float back = twigs(p + 5.0, 0.17, 0.011, 40.0);
		// Behind them the hedge's inside, too fine to see twig by twig.
		float tangle = 0.69 + 0.40 * gh(floor(p * 30.0));
		vec3 bare = COLOR.rgb * 0.36 * mix(mix(tangle, 1.15, back), 1.60, front);
		float leaves = smoothstep(0.52, 0.60, gn(p * 2.3 + 31.0) * 0.7 + gn(p * 8.0) * 0.3);
		float near = 1.0 - smoothstep(6.5, 12.5, -VERTEX.z);
		c = mix(c, bare, (1.0 - leaves) * near);
	}
	ALBEDO = c;
}
