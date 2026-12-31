// AV14: prop_text.gdshader for the bed count's written sheets (client/dangers/bed_count_view.gd): the paper keeps a light of
// its own while the lamps burn, so what a job needs is read on a dark wall. `emit` follows the lamps (level.gd
// lit_furniture) and is 0 with them out.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float emit = 0.0;

void fragment() {
	vec3 c = texture(tex, UV, -0.5).rgb;
	ALBEDO = c;
	EMISSION = c * emit;
}
