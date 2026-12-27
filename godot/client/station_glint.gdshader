shader_type spatial;
// AV7V: a second, added pass over one of the Reactor's four as it crawls in the dark (client/station_crew_view.gd): the
// emergency lamp's light as a narrow line down one sleeve and hand, and nothing else of the figure or the room.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.62, 0.25);
uniform float strength = 0.0;
uniform vec3 elbow = vec3(0.0);     // world
uniform vec3 wrist = vec3(0.0, 0.0, 0.5);   // world
uniform vec3 tips = vec3(0.0, 0.0, 1.0);   // world: the fingers
uniform vec3 lamp = vec3(0.0, 3.0, 0.0);   // world
uniform float reach = 0.09;          // metres from the line elbow, wrist, tips
uniform float narrow = 16.0;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float off(vec3 p, vec3 a, vec3 b) {
	vec3 d = b - a;
	return distance(p, a + d * clamp(dot(p - a, d) / max(dot(d, d), 1e-5), 0.0, 1.0));
}

void fragment() {
	float arm = off(at, elbow, wrist);
	float hand = off(at, wrist, tips);
	vec3 along = arm < hand ? wrist - elbow : tips - wrist;
	float near = 1.0 - smoothstep(reach * 0.75, reach, min(arm, hand));
	// The lamp's highlight on a round arm: the way between the eye and the lamp, square to the arm.
	vec3 axis = normalize(along);
	vec3 h = normalize(normalize(CAMERA_POSITION_WORLD - at) + normalize(lamp - at));
	h = normalize(h - axis * dot(h, axis) * 0.85);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = color * strength * near * pow(max(dot(n, h), 0.0), narrow);
	ALPHA = 1.0;
}
