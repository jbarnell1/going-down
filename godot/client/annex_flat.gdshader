// DR3: the Annex's small flat dressing (client/annex_floor_dress.gd: the clocks at the T-junctions and the sprinkler
// heads). Lit as the Annex lights everything, by a flat amount of its own (`bright`, the panels' baked-in light) that
// falls with `energy` in a blink or the dark like every lit Annex surface, and the Annex's pale haze. Unshaded, so no
// lamp is paired with these meshes: each spans a quarter of a storey, and a lamp paired with it in one frame and not the next
// would make it flicker, which in the Annex is the resident's tell.
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D tex : source_color, filter_nearest_mipmap, hint_default_white;
uniform float bright = 0.75;
uniform float energy = 1.0;
uniform vec4 haze : source_color = vec4(0.62, 0.6, 0.45, 1.0);
uniform float haze_density = 0.03;

#ifdef BREAKERS
// PZ2 (see annex_shade.gdshader): in a block whose lights are out this gives off nothing.
uniform vec4 cut_box[4];
uniform vec2 cut_y;
varying vec3 wpos;

float in_cut(vec3 p) {
	float k = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 b = cut_box[i];
		k = max(k, step(b.x, p.x) * step(b.y, p.z) * step(p.x, b.z) * step(p.z, b.w) * step(0.001, b.z - b.x));
	}
	return k * step(cut_y.x, p.y) * step(p.y, cut_y.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
#endif

void fragment() {
	ALBEDO = texture(tex, UV).rgb * COLOR.rgb * bright * energy;
	float d = length(VERTEX);
	FOG = vec4(haze.rgb * min(energy, 1.0), 1.0 - exp(-d * haze_density));
#ifdef BREAKERS
	float lit = 1.0 - in_cut(wpos);
	ALBEDO *= lit;
	FOG.rgb *= lit;
#endif
}
