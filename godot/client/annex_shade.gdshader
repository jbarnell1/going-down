// The Annex's lit surfaces: walls, carpet, ceiling tiles, props, stairs, posters and signs. The light
// in the Annex is flat and even, so most of it is baked in (`self_light`), scaled by `energy`, which
// Level.update_lights sets like a ceiling panel's (1 as built, falling to 0 in a blink or the dark).
// The far distance fades into a pale yellow haze instead of the Clinic's dark fog: an office that goes
// on for ever. Vertex alpha below 1 makes a part glow (monitor screens, a copier's lamp).
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float use_vcol = 0.0;
uniform float triplanar = 0.0;
uniform float scissor = 0.0;
uniform float self_light = 0.4;
uniform float energy = 1.0;
uniform vec4 haze : source_color = vec4(0.62, 0.6, 0.45, 1.0);
uniform float haze_density = 0.03;
// LA2: the carpet. Sampled smoothly (the nearest-texel look made long streaks on a floor seen at a slant), at
// `carpet_scale` repeats to a 2 m cell, mixed with itself turned a quarter at one repeat fewer.
uniform sampler2D carpet_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float carpet = 0.0;
uniform float carpet_scale = 4.0;
uniform float carpet_cross = 0.35;

varying vec3 wpos;
varying vec3 wnorm;

#ifdef BREAKERS
// PZ2: only on a floor with the breaker panel (client/dangers/breakers_cut.gd makes this variant and sets the boxes): the
// blocks whose lights are out, each its low and high corner (x, z, x, z; none when empty), on the storey between cut_y.
// Inside one, to the wall line exactly, this surface gives off nothing, takes no ambient light and none of the ceiling
// lamps' (they cast no shadows, so a corridor's would come through the walls). A ceiling lamp is known by its specular,
// which no other light has; carried lamps, flares and the near light still show everything.
uniform vec4 cut_box[4];
uniform vec2 cut_y;
uniform float ceiling_mark = 0.875;
// The near light (known the same way) is held to near_most at arm's length in there: these walls are pale, and one half a
// metre off would glare white in a dark room. From two metres on it is as everywhere.
uniform float near_mark = 0.4;
uniform float near_most = 0.8;
varying float cut;

float in_cut(vec3 p) {
	float k = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 b = cut_box[i];
		k = max(k, step(b.x, p.x) * step(b.y, p.z) * step(p.x, b.z) * step(p.z, b.w) * step(0.001, b.z - b.x));
	}
	return k * step(cut_y.x, p.y) * step(p.y, cut_y.y);
}
#endif

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	if (triplanar > 0.5) {
		vec3 n = abs(wnorm);
		uv = n.y > 0.5 ? wpos.xz * 0.5 : (n.x > n.z ? wpos.zy * 0.5 : wpos.xy * 0.5);
	}
	vec4 t = texture(albedo_tex, uv) * tint;
	if (carpet > 0.5) {
		vec4 a = texture(carpet_tex, uv * carpet_scale);
		vec4 b = texture(carpet_tex, vec2(uv.y, -uv.x) * (carpet_scale - 1.0));
		t = mix(a, b, carpet_cross) * tint;
	}
	if (scissor > 0.0 && t.a < scissor) discard;
	vec3 c = t.rgb * mix(vec3(1.0), COLOR.rgb, use_vcol);
	float glow = use_vcol * (1.0 - COLOR.a);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	EMISSION = c * (self_light + glow * 2.5) * energy;
	float d = length(VERTEX);
	FOG = vec4(haze.rgb * energy, 1.0 - exp(-d * haze_density));
#ifdef BREAKERS
	cut = in_cut(wpos + wnorm * 0.01);
	EMISSION *= 1.0 - cut;
	FOG.rgb *= 1.0 - cut;
	IRRADIANCE = vec4(0.0, 0.0, 0.0, 0.93 * cut);
#endif
}
#ifdef BREAKERS

void light() {
	float gone = cut * step(abs(SPECULAR_AMOUNT - ceiling_mark), 0.01);
	float near = cut * step(abs(SPECULAR_AMOUNT - near_mark), 0.01);
	float a = ATTENUATION * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	a /= sqrt(1.0 + near * a * a / (near_most * near_most));
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * a * (1.0 - gone);
}
#endif
