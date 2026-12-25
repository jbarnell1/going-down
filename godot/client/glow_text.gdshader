// TX2: glow.gdshader for a screen with writing on it (the lift's day and odds monitors, the bank room's report board).
// The world is drawn at 480x270 and a letter's dot is about one of those pixels: read with the nearest texel, whole
// strokes fell between two pixels. Its picture is printed fine and shrunk by mipmaps (client/pixel_font.gd sharp).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;

void fragment() {
	ALBEDO = texture(tex, UV, -0.5).rgb * color.rgb * COLOR.rgb * energy;
}
