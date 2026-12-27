// The bed count's patient, bed and band (client/dangers/bed_count_view.gd): client/prop.gdshader's surface with a little
// light from beside the bed, so that a hand on the rail and the eyes are seen in the darkest room. It lights this one bed
// and nothing round it, as far as `side_reach`, and it is the same in every bay whose curtain is drawn back.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
/** The band's writing instead of `tex`, filtered as client/prop_text.gdshader's is. */
uniform sampler2D words : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float written = 0.0;
uniform float emit = 0.0;
/** Where the light is (world), how strong (0: the curtain is drawn), how far it goes and its colour. */
uniform vec3 side_at = vec3(0.0);
uniform float side_on = 0.0;
uniform float side_reach = 1.7;
uniform vec3 side_colour : source_color = vec3(1.0, 0.95, 0.87);

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 c = written > 0.5 ? texture(words, UV, -0.5).rgb : texture(tex, UV).rgb * albedo.rgb;
	vec3 to = side_at - wpos;
	float d = length(to);
	float near = clamp(1.0 - d / side_reach, 0.0, 1.0);
	ALBEDO = c;
	EMISSION = c * emit + c * side_colour * side_on * near * near * max(0.0, dot(normalize(wnorm), to / max(d, 0.001)));
}
