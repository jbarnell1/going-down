// PZ1: the little hand lamp painted over the two-view lock's three pictures (client/dangers/lens_lock_view.gd): old ochre
// paint like the frames', chipped, lit by whatever lights the wall, and always there.
shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_disabled, shadows_disabled;

uniform sampler2D pic : filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform vec4 colour : source_color = vec4(0.36, 0.28, 0.15, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	ALBEDO = colour.rgb;
	ALPHA = texture(pic, UV).a * 0.9 * smoothstep(0.12, 0.34, value(UV * 11.0) * 0.6 + value(UV * 27.0) * 0.4);
}
