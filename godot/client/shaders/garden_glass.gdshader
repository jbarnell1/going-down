// WEAR3: the greenhouse's panes in the deeper Arboretums (client/wear_garden.gd): client/shaders/arboretum_glass.gdshader's
// glass, with green grown up it from below, cracks, and pieces out of it. `wear`: 1 the second time the place comes, 2 the
// third.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D grime_mask : filter_linear_mipmap, repeat_enable;
uniform float wear = 1.0;
uniform vec2 wear_at = vec2(0.0);

varying vec3 wpos;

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

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float third = step(1.5, wear);
	float grime = texture(grime_mask, UV).r;
	vec3 c = COLOR.rgb * mix(0.9, 1.15, grime);
	float a = COLOR.a * mix(0.82, 1.85, grime);
	vec2 p = vec2(wpos.x + wpos.z, wpos.y) + wear_at;
	// Out of a pane: a piece with straight edges.
	vec2 g = p * 1.7;
	float piece = gh(floor(g + vec2(0.35, 0.2) * g.yx) + 3.0);
	if (piece < mix(0.12, 0.30, third)) {
		discard;
	}
	float crack = min(abs(gn(p * 1.9) - 0.5), abs(gn(p * 2.7 + 30.0) - 0.5));
	float line = 1.0 - smoothstep(0.004, 0.014, crack);
	float green = smoothstep(0.0, 0.08, gn(p * 3.0) * 0.6 + gn(p * 11.0) * 0.4 + (1.35 - wpos.y) * 0.45 - mix(0.62, 0.48, third));
	c = mix(c, vec3(0.13, 0.19, 0.05), green * 0.85);
	a = mix(a, 0.72, green * 0.8);
	ALBEDO = mix(c, vec3(0.75), line * 0.7);
	ALPHA = clamp(mix(a, 0.75, line * 0.7), 0.0, 1.0);
	ROUGHNESS = mix(mix(0.12, 0.75, grime), 1.0, green);
	SPECULAR = 0.075;
	EMISSION = vec3(0.01, 0.014, 0.012);
}
