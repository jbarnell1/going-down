// Wire glass (the Prison hub's doors and the bank's teller windows): a faint green-grey pane with a
// diamond wire mesh, lit like the rest of the room so it picks up the strip light's highlight.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.55, 0.66, 0.63, 0.14);
uniform vec4 wire_color : source_color = vec4(0.12, 0.13, 0.12, 0.45);
// Mesh pitch in metres, measured in world space so every pane matches.
uniform float pitch = 0.07;
// WEAR4: how far gone (client/wear_station.gd; 0: as it always was): a pane in two is starred, later nearly all and wider.
uniform float wear = 0.0;
uniform vec2 wear_at = vec2(0.0);

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

float gh(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// A star of cracks round one blow in each two-metre pane: how much of a crack is here. `px` is a pixel's width (m).
float cracked(vec2 at, float line, float px) {
	vec2 pane = vec2(floor(at.x * 0.5), floor(line * 0.5 + 0.5)) + wear_at;
	if (gh(pane) > 0.25 + wear * 0.32) {
		return 0.0;
	}
	at.y = mod(at.y, 3.2);
	vec2 mid = vec2(floor(at.x * 0.5) * 2.0 + 0.55 + 0.9 * gh(pane + 3.1), 1.35 + 0.5 * gh(pane + 7.7));
	vec2 d = at - mid;
	float r = length(d);
	float reach = (0.32 + 0.3 * gh(pane + 1.7)) * (0.7 + 0.4 * wear);
	if (r > reach * 1.25) {
		return 0.0;
	}
	// Spokes: each at its own angle and of its own length, a little crooked.
	float turn = atan(d.y, d.x) / TAU + 0.5 + 0.005 * sin(r * 13.0 + 6.0 * gh(pane + 5.0));
	const float SPOKES = 11.0;
	float k = floor(turn * SPOKES);
	float own = 0.2 + 0.6 * gh(pane + vec2(k, 13.0));
	float off = abs(fract(turn * SPOKES) - own) * TAU / SPOKES * r;
	float wide = max(0.0022, px * 0.5);
	float spoke = (1.0 - smoothstep(wide * 0.6, wide * 1.6, off)) * step(r, reach * (0.45 + 0.8 * gh(pane + vec2(k, 29.0))));
	// Two broken rings from spoke to spoke.
	float ring = 0.0;
	for (int i = 0; i < 2; i++) {
		float n = float(i);
		float at_r = reach * (0.2 + 0.27 * n) * (0.85 + 0.3 * gh(pane + vec2(k, 41.0 + n)));
		ring = max(ring, (1.0 - smoothstep(wide * 0.6, wide * 1.6, abs(r - at_r))) * step(0.4, gh(pane + vec2(k, 53.0 + n))));
	}
	float crushed = 1.0 - smoothstep(0.012, 0.03 + 0.012 * wear, r);
	return max(max(spoke, ring * 0.8), crushed) * min(1.0, 0.0044 / wide + 0.35);
}

void fragment() {
	float along = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	vec2 p = vec2(along, wpos.y) / pitch;
	vec2 q = vec2(p.x + p.y, p.x - p.y);
	float w = max(step(fract(q.x), 0.1), step(fract(q.y), 0.1));
	ALBEDO = mix(tint.rgb, wire_color.rgb, w);
	ALPHA = mix(tint.a, wire_color.a, w);
	ROUGHNESS = mix(0.12, 0.7, w);
	SPECULAR = 0.6;
	if (wear > 0.0) {
		float c = cracked(vec2(along, wpos.y), abs(wnorm.x) > 0.5 ? wpos.x : wpos.z, length(fwidth(wpos)));
		ALBEDO = mix(ALBEDO, vec3(0.70, 0.76, 0.73), c);
		ALPHA = mix(ALPHA, 0.5, c);
		ROUGHNESS = mix(ROUGHNESS, 0.5, c);
	}
}
