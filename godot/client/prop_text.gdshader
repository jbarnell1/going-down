// TX2: prop.gdshader for a lit sheet with writing on it (the lift's paper notices, which are read from the side), its
// picture filtered as glow_text.gdshader's is and for the same reason.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;

void fragment() {
	ALBEDO = texture(tex, UV, -0.5).rgb;
}
