// The Annex's ceiling panels and its green emergency signs: unshaded, like glow.gdshader (same
// `color` and `energy` uniforms, so Level dims them the same way), but fading into the Annex's haze
// rather than the Clinic's dark fog. `haze` is black for the emergency signs.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform sampler2D tex : source_color, filter_nearest, hint_default_white;
uniform vec4 haze : source_color = vec4(0.62, 0.6, 0.45, 1.0);
uniform float haze_density = 0.03;

// TL1: a ceiling panel sags with the light round it (see annex_shade.gdshader).
uniform float sag = 0.0;
uniform vec3 sag_take = vec3(0.0);
uniform vec2 sag_size = vec2(1.0);
uniform sampler2D sag_field : filter_nearest, repeat_disable, hint_default_black;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 sag_left() {
	vec2 q = wpos.xz * 0.5;
	vec2 cell = floor(q);
	// It hangs under its storey's ceiling.
	float storey = clamp(floor((wpos.y - 0.1) / 3.2), 0.0, 1.0);
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= sag_size.x || cell.y >= sag_size.y) {
		return vec3(1.0);
	}
	vec4 k = texelFetch(sag_field, ivec2(cell) + ivec2(int(storey * sag_size.x), 0), 0);
	vec2 f = q - cell;
	return 1.0 - sag_take * sag * mix(mix(k.r, k.g, f.x), mix(k.a, k.b, f.x), f.y);
}

#ifdef BREAKERS
// PZ2 (see annex_shade.gdshader): a ceiling panel in a block whose lights are out is out. The emergency signs' own
// material has `only` at 1 while such a block is dark and the floor is not: then only the signs over that block's doors
// are drawn (those within a hand of its walls).
uniform vec4 cut_box[4];
uniform vec2 cut_y;
uniform float only = 0.0;

float in_cut(vec3 p, float grow) {
	float k = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 b = cut_box[i];
		k = max(k, step(b.x - grow, p.x) * step(b.y - grow, p.z) * step(p.x, b.z + grow) * step(p.z, b.w + grow) * step(0.001, b.z - b.x));
	}
	return k * step(cut_y.x, p.y) * step(p.y, cut_y.y);
}
#endif

void fragment() {
	ALBEDO = texture(tex, UV).rgb * color.rgb * COLOR.rgb * energy;
	if (sag > 0.0) {
		ALBEDO *= sag_left();
	}
	float d = length(VERTEX);
	FOG = vec4(haze.rgb * min(energy, 1.0), 1.0 - exp(-d * haze_density));
#ifdef BREAKERS
	if (only > 0.5) {
		if (in_cut(wpos, 0.3) < 0.5) discard;
	} else {
		float lit = 1.0 - in_cut(wpos, 0.0);
		ALBEDO *= lit;
		FOG.rgb *= lit;
	}
#endif
}
