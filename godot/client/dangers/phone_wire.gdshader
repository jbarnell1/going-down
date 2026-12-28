// WA1: the wire of the Hanging Ward's telephone line (client/dangers/wrong_address_view.gd). Lit as any prop. While its leg is
// the live one, twitches run along it toward the next stop: UV.x is the metres along the leg, UV.y how loose the wire is there
// (0 on a knob, 1 half way between two).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float emit = 0.0;
// How far along the twitches are (metres), how far one follows the other, how high the wire jumps, and how bright it is there.
uniform float head = 0.0;
uniform float apart = 18.0;
uniform float jump = 0.0;
uniform float glint = 0.0;

varying float near_it;

void vertex() {
	float d = mod(UV.x - head + apart * 0.5, apart) - apart * 0.5;
	near_it = exp(-d * d * 2.2);
	VERTEX.y += jump * UV.y * near_it * sin(d * 9.0 + 1.2);
}

void fragment() {
	ALBEDO = albedo.rgb;
	EMISSION = albedo.rgb * (emit + glint * near_it);
}
