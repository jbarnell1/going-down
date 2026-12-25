// WEAR4: what has torn, slipped or let go on the Ward's houses (client/wear_ward.gd): each corner's own paint, with the
// grain of the photograph its alpha names laid over it. One mesh a house. A thing whose middle is in one of the
// `wear_clear` spheres is not drawn.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D board_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D iron_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// The middle (world) and how far; nothing where the last is 0.
uniform vec4 wear_clear[8];
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 middle = (MODEL_MATRIX * vec4(UV.x, UV2.x, UV.y, 1.0)).xyz;
	for (int i = 0; i < 8; i++) {
		if (wear_clear[i].w > 0.0 && distance(middle, wear_clear[i].xyz) < wear_clear[i].w + UV2.y) {
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	vec3 a = abs(world_normal);
	vec2 uv = a.y >= a.x && a.y >= a.z ? world_position.xz : (a.x >= a.z ? vec2(world_position.z, -world_position.y) : vec2(world_position.x, -world_position.y));
	vec3 col = COLOR.rgb;
	if (COLOR.a > 0.87) {
		col *= 0.45 + 0.85 * texture(board_tex, uv / 0.9).g;
	} else if (COLOR.a > 0.62) {
		col *= 0.40 + 1.10 * texture(plaster_tex, uv / 0.8).g;
	} else if (COLOR.a > 0.37) {
		col = mix(col, texture(iron_tex, uv / 0.7).rgb * 0.8, 0.45);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
