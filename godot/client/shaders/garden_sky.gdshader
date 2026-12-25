// WEAR3: the painted sky of the deeper Arboretums failing (client/wear_garden.gd): client/glow.gdshader's picture, with the
// paint coming off its boards and, in the ceiling, boards gone from their frame. Bare board is as light as the paint it
// replaces, so that whatever stands before the sky stands out from it as it always did.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform sampler2D tex : source_color, filter_nearest, hint_default_white;
// 1 the second time the place comes, 2 the third; how large the sheet is (m); 1 for a wall, 0 for the ceiling.
uniform float wear = 0.0;
uniform vec2 sheet = vec2(68.0);
uniform float wall = 0.0;
uniform vec2 wear_at = vec2(0.0);

float gh(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float gn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(gh(i), gh(i + vec2(1.0, 0.0)), f.x), mix(gh(i + vec2(0.0, 1.0)), gh(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 lit = c * color.rgb * COLOR.rgb;
	if (wear > 0.0) {
		vec2 m = UV * sheet;
		// The boards under the paint: a quarter of a painted panel each way in the ceiling, whole panels on the walls.
		vec2 board = sheet / 8.0 * vec2(0.25, wall > 0.5 ? 1.0 : 0.25);
		vec2 id = floor(m / board);
		vec2 in_b = fract(m / board) * board;
		float chance = gh(id + wear_at);
		float third = step(1.5, wear);
		// Paint: gone from some boards in ragged sheets, from the joints inwards.
		float bad = smoothstep(mix(0.62, 0.36, third), 1.0, chance);
		vec2 to_joint = min(in_b, board - in_b);
		float joint = min(to_joint.x, to_joint.y);
		float rag = gn(m * 1.7 + wear_at) * 0.62 + gn(m * 5.3 + 7.0) * 0.38;
		float off = step(rag + min(joint, 1.0) * 0.30, bad * mix(0.62, 0.86, third));
		float light = dot(lit, vec3(0.2126, 0.7152, 0.0722));
		// Bare board: grey-brown, its boards' own grain and nail lines.
		float grain = 0.90 + 0.20 * gn(vec2(m.x * 1.1, m.y * 22.0));
		vec3 bare = vec3(1.26, 0.97, 0.56) * light * grain;
		float line = step(joint, 0.045);
		vec3 worn = mix(lit, bare, off);
		// A paler lip where the paint ends.
		float lip = step(rag + min(joint, 1.0) * 0.30, bad * mix(0.62, 0.86, third) + 0.028) - off;
		worn = mix(worn, lit * 1.35, lip);
		worn *= 1.0 - 0.72 * line * max(off, step(mix(0.75, 0.45, third), chance));
		// Panels gone, one in six and then one in three: the dark over the ceiling, the pale laths they were nailed to,
		// some broken, a ragged edge of the painted board left, and a strip of its lining hanging in from it.
		float gone = (1.0 - wall) * step(mix(0.84, 0.67, third), gh(id * 1.7 + wear_at + 31.0));
		vec2 l = in_b + vec2(0.05 * gn(m * 0.9), 0.0);
		float n_ = floor(l.x / 0.36);
		float cut = gh(id + vec2(n_, 5.0));
		float snapped = step(0.62, cut) * step(abs(in_b.y - board.y * (0.3 + 0.5 * cut)), 0.16 + 0.35 * gh(id + vec2(n_, 9.0)) + 0.05 * gn(m * 30.0));
		float lath = step(abs(l.x - (n_ + 0.5) * 0.36), 0.040) * (1.0 - snapped);
		float beam = step(abs(in_b.y - board.y * 0.5), 0.065);
		float edge = step(joint, 0.05 + 0.26 * gn(m * 2.6) * gn(m * 7.0 + 3.0) * 2.0);
		vec3 dark = mix(vec3(0.0012, 0.0013, 0.0016), vec3(0.105, 0.078, 0.046) * (0.75 + 0.5 * gn(m * vec2(30.0, 2.0))), max(lath, beam * 0.6));
		worn = mix(worn, mix(dark, bare * 1.5, edge), gone);
		lit = worn;
	}
	ALBEDO = lit * energy;
}
