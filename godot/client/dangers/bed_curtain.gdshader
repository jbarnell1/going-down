// The bed count's curtain (client/dangers/bed_count_view.gd). One mesh of flat columns and rows does for every bay: the
// cloth is hung here, along the rail round the bed, so that drawing it back is one number (`open`, 0 round the bed to 1
// gathered at the wall) and costs nothing to build again. UV.x is how far along its half of the rail a column hangs
// (0 at the wall, 1 at the middle of the foot), UV.y how far down; UV2.x is the half, -1 or 1.
// Lit and lifted as client/prop.gdshader is, so it is as dim as the room it hangs in.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform vec4 albedo : source_color = vec4(0.62, 0.69, 0.64, 1.0);
uniform float emit = 0.0;
uniform float open = 0.0;
uniform float seed = 0.0;
uniform float side = 0.60;
uniform float deep = 2.14;
uniform float top = 2.24;
uniform float hem = 0.28;
/** Folds on a half, how deep they are drawn and gathered (m), and what length of rail the gathered cloth takes. */
uniform float pleats = 17.0;
uniform float fold_drawn = 0.024;
uniform float fold_shut = 0.075;
uniform float gathered = 0.30;

varying float shade;
varying vec2 cloth;

// The rail: along the side from the wall, round the corner, to the middle of the foot. xz, and the way out of the bay in zw.
vec4 rail(float s) {
	float r = 0.12;
	float a = deep - r;
	float b = a + r * 1.5708;
	if (s < a) return vec4(side, s, 1.0, 0.0);
	if (s < b) {
		float t = (s - a) / r;
		return vec4(side - r + cos(t) * r, a + sin(t) * r, cos(t), sin(t));
	}
	return vec4(side - r - (s - b), deep, 0.0, 1.0);
}

vec3 hang(vec2 uv) {
	float whole = deep - 0.12 + 0.18850 + side - 0.12;
	float s = 0.02 + uv.x * mix(whole - 0.018, gathered, open);
	vec4 p = rail(s);
	float low = 0.55 + 0.45 * smoothstep(0.0, 0.35, uv.y);
	float phase = uv.x * pleats * 6.28318 + seed + 0.5 * sin(uv.x * 23.0 + seed * 3.0) + uv.y * 0.5 * sin(uv.x * 9.0 + seed);
	float f = sin(phase) + 0.25 * sin(phase * 2.0 + 1.3);
	vec2 at = p.xy + p.zw * f * mix(fold_drawn, fold_shut, open) * low;
	// The lower half swings a little out of true, and the hem is not cut straight.
	at += p.zw * 0.012 * uv.y * sin(uv.x * 11.0 + seed * 2.0);
	return vec3(at.x, mix(top, hem + 0.012 * sin(phase * 0.5), uv.y), at.y);
}

void vertex() {
	vec3 p = hang(UV);
	vec3 u = hang(UV + vec2(0.002, 0.0)) - p;
	vec3 v = hang(UV + vec2(0.0, 0.01)) - p;
	vec3 n = normalize(cross(u, v));
	float phase = UV.x * pleats * 6.28318 + seed + 0.5 * sin(UV.x * 23.0 + seed * 3.0) + UV.y * 0.5 * sin(UV.x * 9.0 + seed);
	shade = 0.72 + 0.28 * sin(phase);
	cloth = vec2(UV.x * 2.75, UV.y * 1.96);
	VERTEX = vec3(p.x * UV2.x, p.y, p.z);
	NORMAL = vec3(n.x * UV2.x, n.y, n.z);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1)) + seed) * 43758.5453); }
float soft(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float grime = soft(cloth * vec2(3.0, 1.2)) * 0.6 + soft(cloth * vec2(9.0, 5.0)) * 0.4;
	float low = smoothstep(1.1, 1.96, cloth.y);
	vec3 c = albedo.rgb * shade * (0.86 + 0.14 * soft(cloth * vec2(60.0, 34.0)));
	c = mix(c, albedo.rgb * vec3(0.52, 0.45, 0.36), smoothstep(0.52, 0.86, grime + low * 0.28) * 0.55);
	// The seams: the heading tape and the hem.
	c *= 1.0 - 0.18 * step(cloth.y, 0.07) - 0.15 * step(1.90, cloth.y);
	ALBEDO = c;
	EMISSION = c * emit;
}
