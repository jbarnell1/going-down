// AW1: one photographed map (godot/assets/ward/surfaces/) laid in world metres on a box's faces, the picture `tile`
// metres across wherever the box is, so every surface of one kind shows it at one real-world size.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness_value = 0.9;
uniform float metal = 0.0;
// WEAR4: how long the homes have hung (client/wear_ward.gd), set only on what is the houses' alone: 0 the picture as it
// always was, 1 and 2 the second and third time a crew comes here. `wear_kind`: 1 slates, 2 painted boards, 3 pots.
uniform float wear = 0.0;
uniform float wear_kind = 0.0;
uniform vec2 wear_at = vec2(0.0);
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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

// Slates gone in falls along their own courses, the felt and the battens showing; moss in the hollows; some slipped.
vec3 worn_slates(vec3 c, vec2 uv, float px) {
	float third = step(1.5, wear);
	vec2 at = uv / tile;
	vec2 p = uv + wear_at;
	float row = floor(at.y * 26.0);
	float col = floor(at.x * 34.0 + 0.5 * mod(row, 2.0));
	vec2 id = vec2(mod(col, 211.0), mod(row, 97.0)) + wear_at;
	vec2 mid = vec2(col / 34.0, (row + 0.5) / 26.0) * tile + wear_at;
	float f = wn(mid * 0.62) * 0.62 + wn(mid * 1.9 + 21.0) * 0.24 + wh(id) * 0.14;
	float gone = step(mix(0.655, 0.55, third), f);
	float in_row = fract(at.y * 26.0);
	float batten = smoothstep(0.52, 0.60, in_row) * smoothstep(0.98, 0.90, in_row);
	vec3 under = mix(vec3(0.030, 0.029, 0.030), vec3(0.34, 0.26, 0.18) * (0.7 + 0.5 * wh(vec2(row, 7.0))), mix(batten, 0.35, clamp(px / 0.05 - 0.4, 0.0, 1.0)));
	float slipped = step(1.0 - mix(0.05, 0.13, third), wh(id + 31.0));
	c *= mix(1.0, 1.65, slipped);
	c = mix(c, under, gone);
	float moss = wn(p * 0.9 + 60.0) * 0.55 + wn(p * 4.1) * 0.28 + wn(p * 15.0) * 0.17 - mix(0.64, 0.575, third);
	return mix(c, vec3(0.075, 0.088, 0.048) * (0.6 + 0.8 * wn(p * 27.0)), smoothstep(0.0, 0.08, moss) * (1.0 - gone) * 0.85);
}

// Paint flaked off a board down to grey wood, along its length.
vec3 worn_trim(vec3 c, float grain, vec3 at, float px) {
	float third = step(1.5, wear);
	vec3 p = at + vec3(wear_at.x, 0.0, wear_at.y);
	float f = wn(vec2((p.x + p.z) * 3.1, p.y * 5.0)) * 0.5 + wn(vec2((p.x + p.z) * 11.0, p.y * 14.0 + p.x * 3.0)) * 0.32 + wn(vec2((p.x - p.z) * 34.0, p.y * 30.0)) * 0.18;
	float bare = smoothstep(0.0, 0.03 + px, f - mix(0.60, 0.50, third));
	c *= mix(1.0, 0.86, third);
	return mix(c, grain * vec3(0.23, 0.19, 0.15), bare * 0.9);
}

void fragment() {
	vec3 a = abs(world_normal);
	vec2 uv = a.y >= a.x && a.y >= a.z ? world_position.xz : (a.x >= a.z ? vec2(world_position.z, -world_position.y) : vec2(world_position.x, -world_position.y));
	vec3 col = texture(albedo_tex, uv / tile).rgb * tint;
	if (wear > 0.0) {
		float px = max(length(dFdx(world_position)), length(dFdy(world_position)));
		if (wear_kind < 1.5) {
			col = a.y > 0.5 ? worn_slates(col, uv, px) : col;
		} else {
			col = worn_trim(col, texture(albedo_tex, uv / tile).g, world_position, px);
		}
	}
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	METALLIC = metal;
}
