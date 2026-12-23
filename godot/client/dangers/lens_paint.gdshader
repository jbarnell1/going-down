// PZ1: a picture painted on a wall that only a lamp or a flare brings out (client/dangers/lens_lock_view.gd).
// One quad: a worn painted frame with a red pointer at each side, as round each window of the cabinet (so three frames in
// a row belong to three drums, and no word says so); a grey stain inside it that is the same whatever the picture is; and
// the picture itself, which is
// mixed in by `glow` alone: the light of the two nearest carried lamps and the nearest flare, handed over by the view
// and worked out here from where they are and where they point. No light of the scene (the room's lamps, the near light,
// the lift) is in it, so with no lamp and no flare on it the picture is not drawn at all: nothing on the quad depends on
// which picture it is. lens_lock_view.gd glow_at() is the same sum in GDScript, for the tests.
shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_disabled, shadows_disabled;

uniform sampler2D pic : filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform vec4 patch_colour : source_color = vec4(0.15, 0.17, 0.15, 0.62);
uniform vec4 paint_colour : source_color = vec4(0.70, 0.74, 0.58, 1.0);
uniform float dull = 0.09;
uniform vec4 frame_colour : source_color = vec4(0.36, 0.28, 0.15, 1.0);
uniform vec4 pointer_colour : source_color = vec4(0.42, 0.13, 0.10, 1.0);
uniform float slot = 0.0;
// A lamp: where it is and how far it reaches; the way it points and how strong it is (0: none).
uniform vec4 lamp_a = vec4(0.0);
uniform vec4 lamp_a_way = vec4(0.0);
uniform vec4 lamp_b = vec4(0.0);
uniform vec4 lamp_b_way = vec4(0.0);
// The cosines of a lamp's half angle and of where its full middle ends.
uniform vec2 cone = vec2(0.9135, 0.9781);
// A flare: where it is, how strong it is (0: none), and how far it reaches.
uniform vec4 flare = vec4(0.0);
uniform float flare_reach = 9.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float lamp_on(vec4 at, vec4 way) {
	if (way.w <= 0.0) {
		return 0.0;
	}
	vec3 d = wpos - at.xyz;
	float l = max(length(d), 0.001);
	return way.w * smoothstep(cone.x, cone.y, dot(d / l, way.xyz)) * (1.0 - smoothstep(at.w * 0.6, at.w, l));
}

float blob(vec2 p, vec2 c, vec2 r) {
	return 1.0 - smoothstep(0.2, 1.0, length((p - c) / r));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	return value(p) * 0.55 + value(p * 2.3 + 7.1) * 0.29 + value(p * 5.1 + 3.7) * 0.16;
}

void fragment() {
	float g = lamp_on(lamp_a, lamp_a_way) + lamp_on(lamp_b, lamp_b_way);
	if (flare.w > 0.0) {
		g += flare.w * (1.0 - smoothstep(flare_reach * 0.5, flare_reach, length(wpos - flare.xyz)));
	}
	g = clamp(g, 0.0, 1.0);
	vec2 p = UV * 2.0 - 1.0;
	vec2 w = p + vec2(slot * 5.3, 0.0);
	// The stain: soot and old varnish, thick in the middle, gone well before the frame, run down a little.
	float edge = length(p * vec2(1.0, 0.92)) + (cloud(w * 2.2) - 0.5) * 0.7;
	float ground = (1.0 - smoothstep(0.45, 0.98, edge)) * (0.65 + 0.35 * cloud(w * 5.0));
	// The frame and its pointers, chipped.
	float far = max(abs(p.x), abs(p.y));
	float chips = smoothstep(0.30, 0.44, cloud(w * 6.0));
	float frame = smoothstep(0.885, 0.900, far) * (1.0 - smoothstep(0.945, 0.960, far)) * chips;
	float tip = (abs(p.x) - 0.72) / 0.17;
	float pointer = step(0.0, tip) * step(tip, 1.0) * (1.0 - smoothstep(0.9, 1.0, abs(p.y) / max(0.10 * tip, 0.001))) * chips;
	float s = slot * 1.7;
	float smudge = max(blob(p, vec2(0.15 * sin(s), 0.1), vec2(0.75, 0.6)), 0.8 * blob(p, vec2(-0.2, -0.25 * cos(s)), vec2(0.55, 0.5)));
	float drawn = texture(pic, UV).a * (0.75 + 0.25 * smoothstep(0.22, 0.42, cloud(w * 7.0 + 2.0)));
	float ink = mix(smudge * dull, drawn, g);
	// Under a lamp the stain stays dark, whatever the picture is, so the paint stands out of the lit wall.
	vec3 c = mix(patch_colour.rgb * (1.0 - 0.6 * g), paint_colour.rgb, ink);
	c = mix(mix(c, frame_colour.rgb, frame), pointer_colour.rgb, pointer);
	ALBEDO = c;
	// Its own part, so the paint stands out of the lamp's pool and is there on a mesh that is short of lights.
	EMISSION = paint_colour.rgb * drawn * g * 0.22;
	ALPHA = max(max(ground * mix(patch_colour.a, 0.95, g), drawn * g), max(frame, pointer) * 0.85);
}
