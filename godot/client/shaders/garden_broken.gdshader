// WEAR3: the broken things of the deeper Arboretums (client/wear_garden.gd), in the paint of their own corners, lit as the
// garden's models are (client/prop.gdshader). A leaf and a strip of lining are one face thick: both sides are drawn.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Round the floor's dangers nothing is drawn: a thing's UV is its middle on the plan, plus 1000.
uniform vec4 wear_clear[24];
uniform float wear_storey[24];

void vertex() {
	vec2 mid = UV - 1000.0;
	for (int i = 0; i < 24; i++) {
		if (mid.x > wear_clear[i].x && mid.x < wear_clear[i].z && mid.y > wear_clear[i].y && mid.y < wear_clear[i].w && wear_storey[i] < 0.5) {
			VERTEX = vec3(0.0, -50.0, 0.0);
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
