// WEAR3: the trees' bark in the deeper Arboretums (client/wear_garden.gd): off some trunks in long strips, down to the pale
// wood, with moss up their feet. `wear`: 1 the second time the place comes, 2 the third.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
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

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float third = step(1.5, wear);
	vec3 c = texture(tex, UV).rgb * COLOR.rgb;
	// One tree is worse than the next: what they stand on tells them apart, wide enough that a trunk is one of them.
	float tree = gn(wpos.xz * 0.37 + wear_at);
	float round_ = wpos.x * 0.8 + wpos.z * 1.1;
	float f = gn(vec2(round_ * 5.0, wpos.y * 1.25) + wear_at) * 0.58 + gn(vec2(round_ * 13.0, wpos.y * 3.6)) * 0.27 + gn(vec2(round_ * 40.0, wpos.y * 11.0)) * 0.15;
	// The second time about one tree in three has lost its bark, the third time most.
	float line = mix(mix(0.90, 0.46, smoothstep(0.575, 0.595, tree)), 0.60 - smoothstep(0.22, 0.60, tree) * 0.28, third);
	float off = smoothstep(line, line + 0.012, f);
	float lip = smoothstep(line - 0.03, line - 0.005, f) * (1.0 - off);
	vec3 wood = vec3(0.48, 0.345, 0.205) * (0.72 + 0.36 * gn(vec2(round_ * 60.0, wpos.y * 2.0)) + 0.2 * gn(wpos.xy * vec2(9.0, 14.0)));
	wood *= mix(0.55, 1.0, smoothstep(line, line + 0.04, f));
	c = mix(c * (1.0 + 0.3 * lip), wood, off);
	float foot = (1.0 - smoothstep(0.15, mix(0.7, 1.4, third), wpos.y)) * 0.40 + gn(vec2(round_ * 7.0, wpos.y * 6.0) + 50.0) * 0.5 + gn(vec2(round_ * 30.0, wpos.y * 26.0)) * 0.2;
	vec3 moss = mix(vec3(0.07, 0.115, 0.02), vec3(0.19, 0.27, 0.05), gn(vec2(round_ * 34.0, wpos.y * 30.0)));
	c = mix(c, moss, smoothstep(0.0, 0.03, foot - mix(0.70, 0.62, third)));
	ALBEDO = c;
}
