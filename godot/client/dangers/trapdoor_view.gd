# Dangers (DG8) on screen: the trapdoor (sim/dangers/trapdoor.gd). One patch of upper floor that looks and sounds
# wrong, drawn just over the level's own floor and, from below, just under its ceiling. The level's meshes are never
# changed: the hole is this view's (an unlit black inset with broken edges standing proud; from below, a broken
# patch with a flap and loose ends hanging). It decides nothing and has no collision (the hole is solid in the rules).
#   The Clinic: an old service hatch with lino laid over it long ago, a radiator's tide rings, the lino split along
#     the hatch's square and a brass lifting ring showing; below, a brown water stain and a drip.
#   The Annex: one carpet tile a shade darker, its corner lifted on a grey access panel with a cable showing and a
#     note stuck on it; below, one ceiling tile sagging and darker.
#   The Playroom: a soft mat split with the netting showing, tied off with a cross of yellow glow tape (it glows in
#     the count's dark like the mat lines); below, the deck's net bulging into the room with balls caught in it.
# Sounds are made here from arithmetic, except the Clinic's own drip, the Playroom's own net flap and the crew's own
# winded breath, which are the game's files. Every state sound starts at the record's `since` (host time), so every
# screen hears the same moment.
extends "res://client/dangers/kind_view.gd"

const LH := 3.2
const RATE := 22050
const DRIP := "res://assets/sfx/clinic/drip.ogg"
const NET_FLAP := "res://assets/sfx/playroom/net_flap.ogg"
const BREATH := "res://assets/sfx/player/breath_winded.ogg"
## The floors' own baked light (client/level.gd floors none, client/annex_view.gd 0.34 x 1.2, client/playroom_view.gd
## SELF_FLOOR), so the patch sits in its floor's light.
const SELF_LIGHT := {"clinic": 0.05, "annex": 0.41, "playroom": 0.46}
## The Annex: the tile's dark cover (about 15 to 20% under the carpet at 8 m) and the folded corner's hessian backing
## (a mid brown, glowing at half the floor's own light so it never reads as white paper).
const ANNEX_TILE_DARK := 0.4
const ANNEX_BACKING := Color(0.28, 0.24, 0.17)
const ANNEX_CARPET_TINT := Color(0.5, 0.42, 0.27)
## Each made sound's loudness in its stream (dBFS, kind_view.gd measure()), inside its category's band (kind_view.gd
## BANDS): the draught is a room tone (V-10), the rest are effects (V-6), the soft creak at the band's quiet end.
const LOUD := {"hiss": -26.0, "creak_soft": -24.0, "net_creak": -24.0, "crack": -21.0, "give": -20.0, "rip": -20.0,
	"sag": -21.0, "pull": -23.0, "fall": -20.5, "grit_loop": -26.0}
## Once cracked the draught is this much louder (dB), and grit trickles through it (grit_loop), so a crewmate who never
## heard the crack still hears that this patch is worse. A sound only: nothing a resident hears.
const CRACKED_LOUDER := 3.0
## Each cue's trim under the voice's level (dB, at most 0) and how far it carries (m): the crack across a room or two,
## giving way across a wing, never the whole floor.
const CUE_TRIM := {"creak_soft": -4.0, "crack": 0.0, "give": 0.0, "sag": 0.0, "pull": -2.0, "fall": 0.0}
const CUE_FAR := {"creak_soft": 6.0, "crack": 14.0, "give": 24.0, "sag": 18.0, "pull": 8.0, "fall": 20.0}
## How far inside the hole's edge a hanging figure's feet are (its chest against the lip).
const HANG_IN := 0.16
## The note on the Annex's panel: the company's words, never what it does.
const NOTE := "PANEL\nREPORTED.\nTICKET\nOPEN."

## The patch over the floor: marks only (a see-through overlay), so the level's own floor (its texture, tiles, light
## and wear) shows through everywhere except where the patch is stained, split, sagging or cracked.
const PANEL_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back, blend_mix, depth_draw_never;
uniform int mode = 0;
uniform float sag = 0.0;
uniform float light_k = 1.0;
uniform float self_light = 0.3;
uniform float seed = 0.0;
uniform vec4 haze : source_color = vec4(0.0);
uniform float haze_density = 0.0;
// The Annex tile: how much darker than the carpet round it (a cover of the dark tone).
uniform float tile_dark = 0.28;
const float TIDE_COVER = 0.2;
// The cracks: how many, where they start (a little off the middle), and for each its own direction, length and how
// far from the start it begins (so they never read as an even star of legs round a body).
uniform int cracks = 4;
uniform vec2 crack_from = vec2(0.0);
uniform float crack_len[7];
uniform float crack_ang[7];
uniform float crack_start[7];
// A branch leaves another crack (crack_parent: its index, or -1 for one from the start point) this far along it.
uniform float crack_parent[7];
uniform float crack_at[7];
// Where the dark gap opens along the panel's edge when it drops (a share of the patch from its middle).
uniform float gap_at = 0.445;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Lays a mark of colour `nc` and cover `na` over what is there (premultiplied).
// A crack's bend at a point: two scales of its own noise, growing over its first 0.12 from where it begins.
float crack_warp(int i, vec2 uvp, float rr) {
	vec2 o = vec2(float(i) * 3.7, float(i) * 1.9);
	return ((vnoise(uvp * 4.0 + o) - 0.5) * 0.45 + (vnoise(uvp * 15.0 + o) - 0.5) * 0.3) * smoothstep(0.0, 0.12, rr);
}
void over(inout vec3 c, inout float a, vec3 nc, float na) {
	c = c * (1.0 - na) + nc * na;
	a = a + na * (1.0 - a);
}
void fragment() {
	vec2 uv = UV;
	vec2 q = uv - 0.5;
	float r = length(q);
	float n = vnoise(uv * 9.0);
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (mode == 0) {
		// Where a radiator leaked for years: a brown stain with darker tide lines, off to one side.
		vec2 sc = uv - vec2(0.62, 0.4);
		float d = length(sc * vec2(1.0, 1.2)) + (n - 0.5) * 0.07;
		over(c, a, vec3(0.3, 0.2, 0.09), smoothstep(0.55, 0.12, d) * 0.5);
		// Its tide lines: soft brown edges, never the darkest tone (the cracks own that).
		float tide = smoothstep(0.40, 0.48, abs(fract(d * 6.0) - 0.5)) * step(d, 0.55) * step(0.06, d);
		over(c, a, vec3(0.3, 0.19, 0.08), tide * TIDE_COVER);
		// The lino has sunk into an old hatch the size of the whole cell (the rules take a body whose centre is anywhere
		// in the cell, so the mark is the cell): a shallow dish, its far half in shade; round all four sides a pale,
		// broken rim where the lino has lifted and split (light on the dark floor, nothing glows); the hatch's edge
		// itself a hairline of dark gap at the cell's edge. A sunken square with a pale torn rim, learnt at one look.
		float box = max(abs(q.x), abs(q.y));
		float inside = smoothstep(0.455, 0.435, box);
		over(c, a, vec3(0.05, 0.045, 0.035), inside * (0.25 + 0.2 * smoothstep(-0.4, 0.4, -q.y)));
		float rim = smoothstep(0.425, 0.44, box) * smoothstep(0.482, 0.47, box);
		float broken_rim = step(0.32, vnoise(uv * vec2(17.0, 17.0) + 3.0));
		over(c, a, vec3(0.84, 0.82, 0.72), rim * broken_rim * 0.68);
		float sq = abs(box - 0.488);
		over(c, a, vec3(0.08, 0.07, 0.05), smoothstep(0.02, 0.0, sq) * 0.45);
		over(c, a, vec3(0.02, 0.018, 0.015), smoothstep(0.008, 0.002, sq) * (0.7 + 0.3 * step(0.4, vnoise(uv * 13.0))));
	} else if (mode == 1) {
		// One carpet tile a shade darker and damper than its neighbours, blotched where it has been wet, its seam
		// opened in places (soft and broken, not a drawn box: the Annex carpet is otherwise seamless).
		float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
		over(c, a, vec3(0.07, 0.065, 0.05), tile_dark + vnoise(uv * 5.0) * 0.08);
		over(c, a, vec3(0.1, 0.09, 0.06), smoothstep(0.62, 0.78, vnoise(uv * 4.0 + 7.0)) * 0.3);
		over(c, a, vec3(0.03), smoothstep(0.016, 0.004, edge) * 0.45 * smoothstep(0.25, 0.55, vnoise(uv * 11.0)));
	} else {
		// The mat split across, the netting under the deck showing through the tear.
		float tear = abs((uv.y - 0.5) - (uv.x - 0.5) * 0.35 + (vnoise(uv * vec2(19.0, 7.0)) - 0.5) * 0.07);
		float open = smoothstep(0.065, 0.045, tear) * smoothstep(0.44, 0.3, r);
		over(c, a, vec3(0.05), smoothstep(0.11, 0.06, tear) * smoothstep(0.48, 0.3, r) * 0.3);
		vec2 g = fract(uv * 24.0);
		float cord = step(min(g.x, g.y), 0.13);
		over(c, a, mix(vec3(0.02), vec3(0.52, 0.52, 0.5), cord), open);
	}
	// Cracked: the middle sags (a darker dip) and cracks run out from it, each a dark gap with pale chipped edges
	// (the torn top layer showing), widest at the middle.
	over(c, a, vec3(0.03), sag * (1.0 - smoothstep(0.05, 0.48, r)) * 0.6);
	// The panel has dropped a little in its frame: along most of its edge a dark gap opens, the torn lino (or the
	// tile's seam) lifting pale beside it. Then the cracks: a split right across it, bent where it passes the start
	// point, and one shorter branch off it; each jagged (two scales of its own noise), wide where it begins (about
	// 9 cm) and narrowing to a hairline at its end.
	float bx = max(abs(q.x), abs(q.y));
	float side_t = abs(q.x) > abs(q.y) ? q.y + (q.x > 0.0 ? 3.0 : 7.0) : q.x + (q.y > 0.0 ? 5.0 : 1.0);
	float gap_open = step(0.38, vnoise(vec2(side_t * 5.0, 1.7)));
	float gap = smoothstep(gap_at - 0.012, gap_at - 0.007, bx) * smoothstep(gap_at + 0.012, gap_at + 0.007, bx) * gap_open;
	float lip = smoothstep(gap_at - 0.03, gap_at - 0.015, bx) * smoothstep(gap_at - 0.006, gap_at - 0.011, bx) * gap_open;
	over(c, a, vec3(0.78, 0.75, 0.66), lip * sag * 0.5);
	over(c, a, vec3(0.01), gap * sag * 0.95);
	float crack = 0.0;
	float chip = 0.0;
	for (int i = 0; i < 7; i++) {
		if (i >= cracks) {
			break;
		}
		// Where this one begins: the start point, or (a branch) a point along its parent as the parent is drawn there.
		vec2 org = crack_from;
		int k = int(crack_parent[i]);
		if (k >= 0 && k < 7) {
			vec2 p0 = crack_from + crack_at[i] * vec2(cos(crack_ang[k]), sin(crack_ang[k]));
			float wk = crack_warp(k, p0 + 0.5, crack_at[i]);
			org = crack_from + crack_at[i] * vec2(cos(crack_ang[k] + wk), sin(crack_ang[k] + wk));
		}
		vec2 p = q - org;
		float rr = length(p);
		float pa = atan(p.y, p.x);
		float clen = crack_len[i];
		float along = rr / clen;
		if (along > 1.0 || rr < crack_start[i]) {
			continue;
		}
		float w = crack_warp(i, uv, rr);
		float da = mod(pa - crack_ang[i] - w + PI, TAU) - PI;
		if (abs(da) > 1.4) {
			continue;
		}
		float dist = abs(sin(da)) * rr;
		float half_w = mix(0.022, 0.005, along);
		float fade = 1.0 - smoothstep(0.9, 1.0, along);
		crack = max(crack, smoothstep(half_w + 0.003, half_w, dist) * fade);
		chip = max(chip, smoothstep(half_w + 0.016, half_w + 0.005, dist) * fade);
	}
	float inside_rim = step(max(abs(q.x), abs(q.y)), 0.455) * sag;
	over(c, a, vec3(0.8, 0.77, 0.68), chip * (1.0 - crack) * inside_rim * 0.55);
	over(c, a, vec3(0.012), crack * inside_rim * 0.97);
	vec3 col = a > 0.0001 ? c / a : vec3(0.0);
	ALBEDO = col;
	ALPHA = a;
	EMISSION = col * self_light * light_k;
	// The floor's own haze (the Annex and the Playroom), so the patch fades into the distance as its floor does.
	FOG = vec4(haze.rgb * light_k, (1.0 - exp(-length(VERTEX) * haze_density)) * haze.a);
}
"""

## Under the ceiling below: a stain or a darker sag before; after, a ragged black hole. Alpha-blended, faces down.
const UNDER_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, blend_mix, depth_draw_always;
uniform int mode = 0;
uniform float broken = 0.0;
uniform float light_k = 1.0;
uniform float self_light = 0.3;
uniform float seed = 0.0;
// The Annex: the middle ceiling tile of the cell (its centre and half its side, in the patch's 0..1 units).
uniform vec2 tile_c = vec2(0.0);
uniform float tile_half = 0.164;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 q = UV - 0.5;
	float r = length(q);
	float n = vnoise(UV * 8.0) * 0.6 + vnoise(UV * 23.0) * 0.4;
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (broken > 0.5) {
		// A ragged hole into the dark above, its edge torn and stained.
		float edge = max(abs(q.x), abs(q.y)) + (n - 0.5) * 0.14;
		float hole = smoothstep(0.43, 0.4, edge);
		float rim = smoothstep(0.5, 0.42, edge) * (1.0 - hole);
		c = mix(vec3(0.16, 0.13, 0.1), vec3(0.0), hole);
		a = max(hole, rim * 0.75);
		// Writes depth where it draws (so the ceiling's own stickers, drawn after, never show over the hole) and
		// nowhere else.
		if (a < 0.02) {
			discard;
		}
		ALBEDO = c;
		EMISSION = vec3(0.0);
		ALPHA = a;
	} else {
		if (mode == 0) {
			// A brown water stain with a darker tide line.
			float d = r + (n - 0.5) * 0.18;
			a = smoothstep(0.46, 0.2, d) * 0.55 + smoothstep(0.03, 0.0, abs(d - 0.4)) * 0.35;
			c = vec3(0.42, 0.3, 0.16);
		} else if (mode == 1) {
			// One ceiling tile darker, damp in the middle: exactly the tile of the ceiling's own grid over the cell's middle.
			vec2 qt = q - tile_c;
			float e = max(abs(qt.x), abs(qt.y));
			a = smoothstep(tile_half + 0.006, tile_half - 0.006, e) * (0.35 + smoothstep(tile_half, 0.0, length(qt)) * 0.3);
			c = vec3(0.3, 0.29, 0.22);
		} else {
			a = smoothstep(0.45, 0.25, r) * 0.25;
			c = vec3(0.2, 0.2, 0.2);
		}
		if (a < 0.02) {
			discard;
		}
		ALBEDO = c;
		EMISSION = c * self_light * light_k;
		ALPHA = a;
	}
}
"""

## The hole from above: black and unlit, its edge torn as the ceiling's hole below is (the same kind of noise), with a
## thin dark band of torn floor round it. The rules' solid is the whole cell; the tear sits at most a few cm inside it.
const HOLE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;
uniform float seed = 0.0;
uniform vec4 rim_color : source_color = vec4(0.16, 0.13, 0.1, 1.0);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 q = UV - 0.5;
	float n = vnoise(UV * 8.0) * 0.6 + vnoise(UV * 23.0) * 0.4;
	float edge = max(abs(q.x), abs(q.y)) + (n - 0.5) * 0.07;
	float hole = step(edge, 0.455);
	float rim = step(edge, 0.49) * (1.0 - hole);
	if (hole + rim < 0.5) {
		discard;
	}
	ALBEDO = mix(rim_color.rgb, vec3(0.0), hole);
}
"""

static var _sounds := {}
static var _shaders := {}

var _place := "clinic"
var _side := 2.0
var _rng := RandomNumberGenerator.new()
var _panel_mat: ShaderMaterial
var _under_mat: ShaderMaterial
var _glow_mats: Array[StandardMaterial3D] = []
var _lit_mats: Array[StandardMaterial3D] = []
## What stands on the floor before it gives (the ring, the lifted corner, the tape) and what is there after.
var _before: Node3D
var _after: Node3D
var _under_before: Node3D
var _under_after: Node3D
var _hole: MeshInstance3D
var _hiss: AudioStreamPlayer3D
var _below: AudioStreamPlayer3D
## Grit trickling through a cracked patch (a loop, paused unless cracked).
var _grit_loop: AudioStreamPlayer3D
var _breath: AudioStreamPlayer
var _light := 1.0
var _state := ""
var _panel_node: MeshInstance3D
var _under_node: MeshInstance3D
var _gone := false
## Hanging players: id -> their hanging figure, id -> its hands' height over its feet.
var _figures := {}
var _hands_y := {}
## Chips and grit shown while cracked (the Clinic and the Playroom).
var _chips_node: Node3D = null
## The level (ctx.level), and the fittings hanging just under the ceiling below the patch that are hidden while it is
## broken (a ceiling lamp's panel would otherwise be drawn inside the black of the hole).
var _level_node: Node = null
var _fittings_hidden: Array[GeometryInstance3D] = []
## The record's numbers as of this frame (a pull under way lifts its hanging figure).
var _pull_n: Array = []

func build(rec: Dictionary, ctx: Dictionary) -> void:
	_place = str(ctx.get("place", "clinic"))
	_level_node = ctx.get("level") as Node
	var plan: Variant = ctx.get("plan")
	if plan != null and plan.get("cell_size") != null:
		_side = float(plan.cell_size)
	_rng.seed = hash("%s:trapdoor:%d" % [str(ctx.get("floor_seed", "")), int(rec["id"])])
	var seed_f := float(_rng.randi() % 1000) / 37.0
	# The panel, 8 mm over the floor.
	_panel_mat = ShaderMaterial.new()
	_panel_mat.shader = _shader("panel", PANEL_SHADER)
	_panel_mat.set_shader_parameter("mode", 0 if _place == "clinic" else (1 if _place == "annex" else 2))
	_panel_mat.set_shader_parameter("self_light", float(SELF_LIGHT.get(_place, 0.3)))
	_panel_mat.set_shader_parameter("seed", seed_f)
	_panel_mat.set_shader_parameter("tile_dark", ANNEX_TILE_DARK)
	_panel_mat.set_shader_parameter("gap_at", 0.478 if _place == "annex" else 0.445)
	var cr := crack_pattern(str(ctx.get("floor_seed", "")), int(rec["id"]))
	_panel_mat.set_shader_parameter("cracks", (cr["len"] as Array).size())
	_panel_mat.set_shader_parameter("crack_from", cr["from"])
	for key: String in ["len", "ang", "start", "parent", "at"]:
		var vals := PackedFloat32Array(cr[key])
		vals.resize(7)
		_panel_mat.set_shader_parameter("crack_" + key, vals)
	if _place == "annex" or _place == "playroom":
		var view: GDScript = load("res://client/annex_view.gd" if _place == "annex" else "res://client/playroom_view.gd")
		var consts := view.get_script_constant_map()
		_panel_mat.set_shader_parameter("haze", consts["HAZE"])
		_panel_mat.set_shader_parameter("haze_density", float(consts["HAZE_DENSITY"]))
	var panel := _plane(Vector2(_side, _side), _panel_mat)
	panel.position.y = 0.008
	add_child(panel)
	_panel_node = panel
	# The hole: pure black, unlit, filling the square just over the panel (shown once it gives).
	var black := ShaderMaterial.new()
	black.shader = _shader("hole", HOLE_SHADER)
	black.set_shader_parameter("seed", seed_f + 3.0)
	_hole = _plane(Vector2(_side, _side), black)
	_hole.position.y = 0.012
	add_child(_hole)
	# Under the ceiling below, 12 mm down, facing down.
	_under_mat = ShaderMaterial.new()
	_under_mat.shader = _shader("under", UNDER_SHADER)
	_under_mat.set_shader_parameter("mode", 0 if _place == "clinic" else (1 if _place == "annex" else 2))
	_under_mat.set_shader_parameter("self_light", float(SELF_LIGHT.get(_place, 0.3)) + 0.2)
	_under_mat.set_shader_parameter("seed", seed_f)
	var under := _plane(Vector2(_side, _side), _under_mat)
	under.position.y = -0.012
	under.rotation.x = PI
	add_child(under)
	_under_node = under
	_before = Node3D.new()
	_after = Node3D.new()
	_under_before = Node3D.new()
	_under_after = Node3D.new()
	for n: Node3D in [_before, _after, _under_before, _under_after]:
		add_child(n)
	match _place:
		"clinic":
			_build_clinic()
		"annex":
			_build_annex()
		_:
			_build_playroom()
	_build_sound(rec)
	_show(rec, -1.0)

## The cracks once it has cracked, from the floor seed and the record (the same on every screen), so the pattern reads
## as a split floor and never as an even star of legs round a body:
##  - "from": where they start, a little off the middle (0.06 to 0.1 of the patch);
##  - "ang": three directions: a split right across (two arms, bent off straight by 0.15 to 0.35 rad), the whole turned
##    at random, and a branch leaving one of the arms at a shallow angle (0.45 to 0.7 rad off it);
##  - "parent", "at": the branch leaves that arm 0.16 to 0.26 along it, never from the split's middle third (so it
##    never reads as a figure's limbs from a body, or as a letter's strokes from one point);
##  - "len": the split's arms 0.38 to 0.42 of the patch, the branch 0.30 to 0.33 from where it leaves;
##  - "start": how far from the start point each begins (0 to 0.05), so they do not all meet in one hub.
## Its own generator: no other draw of the view moves.
## The Annex's suspended ceiling (client/annex_view.gd ceiling_tex: a 64-pixel tile to a cell, its grid lines every 21
## pixels from the cell's corner): the middle tile of a cell of side `side`, as (its centre's offset from the cell's
## middle along x and z, its side).
static func annex_ceiling_tile(side: float) -> Vector2:
	var tile := side * 21.0 / 64.0
	return Vector2(1.5 * tile - side * 0.5, tile)

static func crack_pattern(floor_seed: String, id: int) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = hash("%s:trapdoor:%d:cracks" % [floor_seed, id])
	var turn := g.randf() * TAU
	var bend := g.randf_range(0.15, 0.35) * (1.0 if g.randf() < 0.5 else -1.0)
	var parent := g.randi_range(0, 1)
	var arm0 := wrapf(turn, -PI, PI)
	var arm1 := wrapf(turn + PI + bend, -PI, PI)
	var off := g.randf_range(0.45, 0.7) * (1.0 if g.randf() < 0.5 else -1.0)
	var ang: Array[float] = [arm0, arm1, wrapf((arm0 if parent == 0 else arm1) + off, -PI, PI)]
	var lens: Array[float] = [g.randf_range(0.38, 0.42), g.randf_range(0.38, 0.42), g.randf_range(0.30, 0.33)]
	var at := g.randf_range(0.16, 0.26)
	var fa := g.randf() * TAU
	var fr := g.randf_range(0.06, 0.1)
	return {"from": Vector2(cos(fa), sin(fa)) * fr, "ang": ang, "len": lens, "start": [0.0, 0.0, 0.0] as Array[float],
		"parent": [-1.0, -1.0, float(parent)] as Array[float], "at": [0.0, 0.0, at] as Array[float]}

## The camera's lurch for this record's hold or stumble on the local player (asked for by the base where it has the
## hook; ignored where it does not): the floor dipping under the one who cracked it (a hold), or groaning under the
## last one up (a stumble). Vector2(roll, dip) in degrees.
func lurch(e: Dictionary) -> Vector2:
	match str(e.get("type", "")):
		"dangerHold":
			return Vector2(0.8, 2.5)
		"dangerStumble":
			return Vector2(1.5, 3.0)
	return Vector2.ZERO

func changed(rec: Dictionary, _before_rec: Dictionary, ht: float) -> void:
	_show(rec, ht)

func frame(rec: Dictionary, ht: float, delta: float) -> void:
	var on := lit(global_position + Vector3(0, 0.4, 0))
	_light = move_toward(_light, 1.0 if on else 0.0, delta * 4.0)
	_panel_mat.set_shader_parameter("light_k", _light)
	_under_mat.set_shader_parameter("light_k", _light)
	for m in _lit_mats:
		m.emission_energy_multiplier = float(m.get_meta(&"glow", 0.25)) * _light
	# The glow tape glows brighter as the room goes dark, as the mat lines do.
	for m in _glow_mats:
		m.emission_energy_multiplier = 0.9 + (1.0 - _light) * 1.4
	_ear(rec, ht)
	_pull_n = rec.get("n", [])
	_grip(ht)
	# Each storey sees only its own side of the patch (the floor between them does not hide everything on every
	# floor's shading, the Playroom's deck least of all).
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var below := cam != null and cam.global_position.y < global_position.y - 0.05
	_panel_node.visible = not below
	_hole.visible = _gone and not below
	_before.visible = not _gone and not below
	_after.visible = _gone and not below
	if _chips_node != null:
		_chips_node.visible = _state == "cracked" and not below
	_under_node.visible = below or cam == null
	_under_before.visible = not _gone and (below or cam == null)
	_under_after.visible = _gone and (below or cam == null)

## The crew's own figure (client/crew_view.gd, the same model, skin, number and drawn face as the player's), held in a
## hanging pose: standing still with both arms swung forward over the lip, forearms on the floor, so from above it is
## head, shoulders and arms out of the black hole, and from below the legs dangle through the broken ceiling. Its
## local +z is the way it faces (out of the hole). Returns the figure and how high its hands are over its feet.
func _hanger(id: String) -> CrewView:
	var cv := CrewView.new()
	cv.name = "Hanging_%s" % id
	add_child(cv)
	_pose(cv, true)
	_dress(cv, id)
	return cv

## Holds the hanging figure still: arms swung forward over the lip (`over`), or hanging at its sides. A camera on
## the floor below sees only what is under the ceiling, and the arms lying on the floor beyond the lip would show
## there through the ceiling's plane, so from below the figure is drawn arms down (only its legs show anyway).
static func _pose(cv: CrewView, over: bool) -> void:
	cv.debug_pose("idle", 0.0)
	cv.set_meta(&"over", over)
	var legs: Array = []
	for b: String in ["LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"]:
		var bi := cv.skel.find_bone(b)
		legs.append([bi, cv.skel.get_bone_pose_rotation(bi) if bi >= 0 else Quaternion()])
	cv.set_meta(&"legs", legs)
	if not over:
		return
	var sk := cv.skel
	for side: String in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var ai := sk.find_bone(side + "Arm")
		var fi := sk.find_bone(side + "ForeArm")
		var hi := sk.find_bone(side + "Hand")
		if ai < 0 or fi < 0 or hi < 0:
			continue
		# Elbows on the floor at the lip: each upper arm forward, out and down from the shoulder in the hole.
		_aim(sk, ai, ARM_UP_DIR * Vector3(s, 1, 1))
		# Forearms flat on the floor beyond it, angled in along the lip toward each other, as arms are folded on a ledge.
		_aim(sk, fi, ARM_FORE_DIR * Vector3(s, 1, 1))
		# Hands flat, palm down (the hand's own z is its palm's side, facing the thigh when the arms hang).
		var g := sk.get_bone_global_pose(hi)
		var y := (ARM_FORE_DIR * Vector3(s, 1, 1)).normalized()
		var z := Vector3.DOWN
		var x := y.cross(z).normalized()
		var sc := g.basis.get_scale()
		sk.set_bone_global_pose(hi, Transform3D(Basis(x * sc.x, y * sc.y, z * sc.z), g.origin))

## The hanging figure's arms, in the figure's own frame (+z out of the hole, +x its left; a right arm mirrors x): the
## upper arm forward, out and down from the shoulder; the forearm flat, forward and in along the lip.
const ARM_UP_DIR := Vector3(0.45, -0.5, 0.75)
const ARM_FORE_DIR := Vector3(-0.7, 0.0, 0.7)
## How far the hanging figure rises as a friend's pull fills (metres), the chest coming over the lip.
const PULL_RISE := 0.35

## Turns bone `bi` (skeleton space) so it points along `dir`, its children following.
static func _aim(sk: Skeleton3D, bi: int, dir: Vector3) -> void:
	var g := sk.get_bone_global_pose(bi)
	var q := Quaternion(g.basis.y.normalized(), dir.normalized())
	sk.set_bone_global_pose(bi, Transform3D(Basis(q) * g.basis, g.origin))

## How far the hanging figure of the pin at (`px`, `pz`) has risen at host time `ht`: a friend's pull under way
## (the record's n[3..6]: when it began and ends, whose pinned body) lifts it toward PULL_RISE as the bar fills.
static func pull_rise(n: Array, px: float, pz: float, ht: float) -> float:
	if n.size() < 7 or float(n[3]) < 0.0 or absf(float(n[5]) - px) > 0.05 or absf(float(n[6]) - pz) > 0.05:
		return 0.0
	var span := maxf(float(n[4]) - float(n[3]), 0.01)
	return PULL_RISE * clampf((ht - float(n[3])) / span, 0.0, 1.0)

## Dresses a hanging figure as the player is dressed on this screen (client/others_view.gd: skin, headwear and patch
## number from their index, their drawn face).
func _dress(cv: CrewView, id: String) -> void:
	var other := _crew_figure(id)
	var ov := other.get_parent() as OthersView if other != null else null
	var fig: Dictionary = ov.figures.get(id, {}) if ov != null else {}
	var index := maxi(0, int(fig.get("index", 0)))
	cv.set_skin(index % 4)
	cv.set_headwear(OthersView.HEADWEAR[index % 3])
	cv.set_number(index + 1)
	var face := str(fig.get("face", ""))
	if face != "":
		cv.set_face(FaceCodec.decode(face))

## The figure the game draws for player `id` (client/others_view.gd names it Crew_<id>), or null.
func _crew_figure(id: String) -> CrewView:
	if not is_inside_tree():
		return null
	var n := get_tree().root.find_child("Crew_%s" % id, true, false)
	return n as CrewView

## This view draws a player on the lip itself (hanging at the edge), so the base hides the game's own lying figure of
## them while they are pinned here, on every screen, and draws it again when the pin ends.
func draws_pinned(pin: Array) -> bool:
	return str(pin[1]) == "ledge"

func _exit_tree() -> void:
	_hide_fittings(false)

## Hides (or shows again) the level's own small fittings hung under the ceiling below the patch (a ceiling lamp's
## panel, a sticker): once the patch is broken, the ceiling there is a black hole, and a lamp panel drawn inside it
## read as a lit skylight. Only meshes: the level's lights keep their own rule.
func _hide_fittings(hide: bool) -> void:
	if not hide:
		for g in _fittings_hidden:
			if is_instance_valid(g):
				g.visible = true
		_fittings_hidden.clear()
		return
	if not _fittings_hidden.is_empty() or _level_node == null or not is_inside_tree():
		return
	for g in fittings_under(_level_node, self, _side * 0.5):
		if g.visible:
			g.visible = false
			_fittings_hidden.append(g)

## The level's meshes hanging just under the ceiling below `view`'s patch: any part of one over the hole's black (the
## square of half-side 0.86 `half` round the view, where the torn edge begins), its top under the view's floor by at
## most 0.35 m (never on the floor itself), small: under 1.6 m across and 0.4 m deep.
## Never the view's own nodes.
static func fittings_under(root: Node, view: Node3D, half: float) -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	var stack: Array[Node] = [root]
	var floor_y := view.global_position.y
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == view:
			continue
		for c in n.get_children():
			stack.append(c)
		var g := n as MeshInstance3D
		if g == null or g.mesh == null:
			continue
		var box := g.global_transform * g.get_aabb()
		var top := box.position.y + box.size.y
		var inner := half * 0.86
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for corner in 4:
			var p := view.to_local(Vector3(box.position.x + (box.size.x if corner & 1 else 0.0), box.position.y, box.position.z + (box.size.z if corner & 2 else 0.0)))
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
		if lo.x >= inner or hi.x <= -inner or lo.y >= inner or hi.y <= -inner:
			continue
		if top > floor_y - 0.002 or top < floor_y - 0.35:
			continue
		if maxf(box.size.x, box.size.z) > 1.6 or box.size.y > 0.4:
			continue
		found.append(g)
	return found

## The hanging figure of each player on the lip here (the base draws no hanging figure), placed at the edge they hang
## from, chest to the lip, hands on the floor beyond it; never drawn on the hanging player's own screen (their camera
## is at its head).
func _grip(ht: float) -> void:
	var pins: Array = []
	if base != null:
		var block: Variant = base.get("block")
		if block is Dictionary:
			pins = (block as Dictionary).get("pins", [])
	var h := _side * 0.5
	var now := {}
	for p: Array in pins:
		if str(p[1]) != "ledge":
			continue
		var local := to_local(Vector3(float(p[2]), float(p[3]), float(p[4])))
		if absf(local.x) > h + 0.3 or absf(local.z) > h + 0.3:
			continue
		var id := str(p[0])
		now[id] = true
		# The edge they hang from: the nearest of the four.
		var out := Vector3(signf(local.x), 0, 0) if absf(local.x) > absf(local.z) else Vector3(0, 0, signf(local.z))
		var along := Vector3(out.z, 0, -out.x)
		var edge := out * h + along * clampf(local.x * along.x + local.z * along.z, -h + 0.4, h - 0.4)
		var fig: CrewView = _figures.get(id)
		if fig == null:
			fig = _hanger(id)
			_figures[id] = fig
			_hands_y[id] = _hand_height(fig)
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var from_below := cam != null and cam.global_position.y < global_position.y - 0.05
		if bool(fig.get_meta(&"over", true)) == from_below:
			_pose(fig, not from_below)
		fig.visible = id != my_id()
		# Hands resting on the floor beyond the lip; a slow strained sway (host time: the same on every screen).
		var sway := sin(ht * 1.7 + float(hash(id) % 7)) * 0.035
		fig.position = edge - out * HANG_IN + Vector3(0, 0.06 - float(_hands_y[id]) + pull_rise(_pull_n, float(p[2]), float(p[4]), ht), 0)
		fig.rotation = Vector3(0, atan2(out.x, out.z), 0)
		fig.rotate_object_local(Vector3(0, 0, 1), sway)
		_kick(fig, ht + float(hash(id) % 5))
	for id: String in _figures.keys():
		if not now.has(id):
			(_figures[id] as Node).queue_free()
			_figures.erase(id)
			_hands_y.erase(id)

## The hanging legs kick for a foothold: thighs swinging out of step, knees bending, by host time (the same on every
## screen).
static func _kick(cv: CrewView, ht: float) -> void:
	var legs: Array = cv.get_meta(&"legs", [])
	for i in legs.size():
		var row: Array = legs[i]
		var bi := int(row[0])
		if bi < 0:
			continue
		var phase := ht * 3.1 + (PI if i % 2 == 1 else 0.0)
		var amount := sin(phase) * (0.32 if i < 2 else 0.0) + (maxf(0.0, sin(phase + 0.9)) * 0.45 if i >= 2 else 0.0)
		cv.skel.set_bone_pose_rotation(bi, (row[1] as Quaternion) * Quaternion(Vector3.RIGHT, amount))

## How high a posed figure's hands are over its feet (metres).
static func _hand_height(cv: CrewView) -> float:
	var sk := cv.skel
	var hi := sk.find_bone("LeftHand")
	if hi < 0:
		return 1.35
	return (cv.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(hi).origin)).y

func event(e: Dictionary, ht: float) -> void:
	if str(e.get("type", "")) == "dangerPinned":
		return
	if str(e.get("type", "")) != "dangerCue":
		return
	var at := Vector3(float(e.get("x", global_position.x)), float(e.get("y", global_position.y)), float(e.get("z", global_position.z)))
	var late := maxf(0.0, ht - float(e.get("t", ht)))
	var cue := str(e.get("cue", ""))
	var s := cue_stream(cue, _place)
	if s == null or late > s.get_length():
		return
	var p := play_cue(s, at + Vector3(0, 0.1, 0), &"effect", float(CUE_TRIM.get(cue, 0.0)), late)
	p.max_distance = float(CUE_FAR.get(cue, 12.0))
	# The Playroom's net gives with the floor's own net flap under the rip.
	if _place == "playroom" and (cue == "crack" or cue == "give"):
		var flap := play_cue(load(NET_FLAP), at, &"effect", 0.0 if cue == "give" else -3.0, late)
		flap.max_distance = float(CUE_FAR.get(cue, 12.0))

# --- state ---------------------------------------------------------------------------------------

func _show(rec: Dictionary, ht: float) -> void:
	var st := str(rec["state"])
	var n: Array = rec.get("n", [])
	var gone := st == "open" or st == "hole"
	_panel_mat.set_shader_parameter("sag", 1.0 if st == "cracked" else (0.0 if not gone else 1.0))
	_hole.visible = gone
	_before.visible = not gone
	_after.visible = gone
	_under_before.visible = not gone
	_under_after.visible = gone
	_under_mat.set_shader_parameter("broken", 1.0 if gone else 0.0)
	_gone = gone
	_hide_fittings(gone)
	if _chips_node != null:
		_chips_node.visible = st == "cracked"
	if _hiss != null:
		_hiss.max_distance = float(n[2]) if n.size() > 2 else 8.0
		# The open hole breathes deeper and fuller.
		_hiss.pitch_scale = 0.78 if gone else 1.0
		_loop_db(_hiss, Sfx.BASE_DB + (0.0 if gone else (-3.0 + CRACKED_LOUDER if st == "cracked" else -3.0)))
	if _grit_loop != null:
		_grit_loop.stream_paused = st != "cracked"
		# Silent too, not only paused (a paused player can still be heard starting on some screens).
		_loop_db(_grit_loop, Sfx.BASE_DB if st == "cracked" else -80.0)
	_state = st

## Sets a loop's level as the base's wall check will keep it (the base re-applies each loop's level, muffled or clear,
## a few times a second from what it was given at the start; this changes what it was given).
func _loop_db(p: AudioStreamPlayer3D, db: float) -> void:
	for row: Array in _wall_loops:
		if row[0] == p:
			row[1] = db
	p.volume_db = db + (linear_to_db(MUFFLED_GAIN) if bool(p.get_meta(&"muffled", false)) else 0.0)

## Which storey the listener is on decides the upper and lower sounds; a hanging player hears their own breath.
func _ear(_rec: Dictionary, ht: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var below := cam != null and cam.global_position.y < global_position.y - 0.2
	if _hiss != null:
		_hiss.stream_paused = below and _state != "open" and _state != "hole"
	if _grit_loop != null:
		_grit_loop.stream_paused = below or _state != "cracked"
	if _below != null:
		_below.stream_paused = not below or _state == "open" or _state == "hole"
	var me := my_id()
	var pin: Variant = base.call("pin_of", me) if base != null and me != "" else null
	var hanging := pin is Array and str(pin[1]) == "ledge" and Vector2(float(pin[2]) - global_position.x, float(pin[4]) - global_position.z).length() < _side
	if hanging and _breath == null:
		_breath = AudioStreamPlayer.new()
		var s: AudioStream = load(BREATH)
		_breath.stream = s
		_breath.bus = &"Effects"
		_breath.volume_db = Sfx.BASE_DB - 2.0
		_breath.pitch_scale = 1.12
		add_child(_breath)
		_breath.play()
	elif not hanging and _breath != null:
		_breath.queue_free()
		_breath = null

## The draught at the patch (a room tone, heard within the record's reach) and, for the floor below, the Clinic's own
## drip or a quieter draught. Both loop from host time 0, so every screen is at the same moment of them.
func _build_sound(rec: Dictionary, ht: float = 0.0) -> void:
	var n: Array = rec.get("n", [])
	_hiss = play_loop(_sound("hiss"), global_position + Vector3(0, 0.15, 0), &"room", -3.0, maxf(ht, 0.0))
	_hiss.unit_size = 1.6
	_hiss.max_distance = float(n[2]) if n.size() > 2 else 8.0
	_grit_loop = play_loop(_sound("grit_loop"), global_position + Vector3(0, 0.05, 0), &"room", 0.0, maxf(ht, 0.0))
	_grit_loop.unit_size = 1.4
	_grit_loop.max_distance = float(n[2]) if n.size() > 2 else 8.0
	_grit_loop.stream_paused = true
	var drip := _place == "clinic"
	_below = play_loop(load(DRIP) if drip else _sound("hiss"), global_position + Vector3(0, -0.6, 0), &"room", -2.0 if drip else -10.0, maxf(ht, 0.0))
	if not drip:
		_below.pitch_scale = 0.85
	_below.unit_size = 1.4
	_below.max_distance = 7.0

# --- the Clinic ----------------------------------------------------------------------------------

func _build_clinic() -> void:
	var brass := _mat(Color(0.62, 0.46, 0.2), 0.7, 0.35)
	_lit_mats.append(brass)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	# The hatch's lifting ring, big enough to catch the light (a brass pull in a flush plate), never glowing.
	torus.inner_radius = 0.09
	torus.outer_radius = 0.125
	torus.rings = 20
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = brass
	ring.position = Vector3(-_side * 0.26, 0.014, _side * 0.3)
	ring.scale = Vector3(1, 0.4, 1)
	_before.add_child(ring)
	var plate := _box(Vector3(0.3, 0.006, 0.14), brass)
	plate.position = Vector3(-_side * 0.26, 0.011, _side * 0.3 - 0.13)
	_before.add_child(plate)
	# The lino's split edge lifting along the hatch line at the cell's edge: pale torn strips, lighter than the floor.
	var lino := _mat(Color(0.82, 0.8, 0.7), 0.0, 0.9)
	for i in 6:
		var w := _rng.randf_range(0.25, 0.55)
		var lip := _box(Vector3(w, 0.006, 0.05), lino)
		var s := i % 2
		var sign := -1.0 if i % 4 >= 2 else 1.0
		var e := _side * 0.47
		lip.position = Vector3(_rng.randf_range(-0.6, 0.6) if s == 0 else sign * e, 0.016, sign * e if s == 0 else _rng.randf_range(-0.6, 0.6))
		lip.rotation.y = 0.0 if s == 0 else PI * 0.5
		lip.rotation.x = 0.08 * sign if s == 0 else 0.0
		lip.rotation.z = 0.0 if s == 0 else -0.08 * sign
		_before.add_child(lip)
	_chips([lino], 9)
	# Open: splintered boards and torn lino standing proud round the rim.
	var wood := _mat(Color(0.42, 0.3, 0.18), 0.0, 0.85)
	var raw := _mat(Color(0.72, 0.6, 0.42), 0.0, 0.85)
	_rim(_after, [wood, raw, lino], 0.035)
	# Below: the water stain (the ceiling overlay) before; after, splinters, a hanging lath and a flap.
	_hanging(_under_after, [wood, raw], 7, 0.45)
	# A piece of the ceiling board, still hinged on the hole's edge, hanging down from it (ceiling-coloured).
	var hinge := Node3D.new()
	hinge.position = Vector3(0.1, -0.015, -_side * 0.43)
	hinge.rotation.x = 1.15
	_under_after.add_child(hinge)
	var flap := _box(Vector3(_side * 0.45, 0.012, _side * 0.28), _mat(Color(0.72, 0.71, 0.66), 0.0, 1.0))
	flap.position = Vector3(0, 0, _side * 0.14)
	hinge.add_child(flap)

# --- the Annex -----------------------------------------------------------------------------------

func _build_annex() -> void:
	var carpet := _mat(Color(0.5, 0.42, 0.3), 0.0, 1.0)
	_lit_mats.append(carpet)
	var steel := _mat(Color(0.5, 0.52, 0.52), 0.6, 0.45)
	_lit_mats.append(steel)
	var black := _mat(Color(0.04, 0.04, 0.04), 0.1, 0.6)
	# The lifted corner: a triangle of carpet tile curling up off a grey access panel's corner, a cable in the gap.
	var corner := Node3D.new()
	corner.position = Vector3(_side * 0.5, 0.008, _side * 0.5)
	_before.add_child(corner)
	# Under it, the raised floor's grey access panel shows, its corner and edge lips, one dark slot by the corner.
	var bare := _box(Vector3(0.44, 0.003, 0.44), _mat(Color(0.58, 0.58, 0.55), 0.3, 0.6))
	bare.position = Vector3(-0.2, 0.002, -0.2)
	corner.add_child(bare)
	var edge := _box(Vector3(0.5, 0.025, 0.04), steel)
	edge.position = Vector3(-0.25, 0.006, -0.02)
	corner.add_child(edge)
	var edge2 := _box(Vector3(0.04, 0.025, 0.5), steel)
	edge2.position = Vector3(-0.02, 0.006, -0.25)
	corner.add_child(edge2)
	var gap := _box(Vector3(0.12, 0.004, 0.12), black)
	gap.position = Vector3(-0.08, 0.004, -0.08)
	corner.add_child(gap)
	# The tile's corner folded up along a diagonal hinge: the carpet's own top (its floor's texture and tone), the
	# pale backing underneath catching the light, curling up 14 cm at the tip.
	corner.add_child(_lifted_corner())
	var cable := _cable(Vector3(-0.12, 0.0, -0.12), Vector3(-0.42, 0.02, -0.3), 0.012, black)
	corner.add_child(cable)
	# The note, stuck on the tile, read from above.
	# A sheet taped flat on the tile, its letters big enough to read standing beside it.
	var note := _box(Vector3(0.3, 0.002, 0.27), _mat(Color(0.93, 0.91, 0.84), 0.0, 1.0))
	note.position = Vector3(-_side * 0.15, 0.012, -_side * 0.18)
	note.rotation.y = 0.2
	_before.add_child(note)
	var words := Label3D.new()
	words.text = NOTE
	words.font_size = 48
	words.pixel_size = 0.001
	words.modulate = Color(0.12, 0.12, 0.2)
	words.outline_size = 0
	words.shaded = true
	words.double_sided = false
	words.rotation = Vector3(-PI * 0.5, 0.2, 0)
	words.position = Vector3(-_side * 0.15, 0.0145, -_side * 0.18)
	_before.add_child(words)
	# Open: snapped panel edges and the cable dangling into the dark.
	var board := _mat(Color(0.36, 0.34, 0.3), 0.0, 0.9)
	_rim(_after, [steel, board, carpet], 0.03)
	var drop := _cable(Vector3(_side * 0.3, 0.03, -_side * 0.45), Vector3(_side * 0.18, -0.6, -_side * 0.3), 0.012, black)
	_after.add_child(drop)
	# Below: one ceiling tile sagging; after, the tile hanging by an edge and the cable down through.
	var ct := annex_ceiling_tile(_side)
	var tile := _box(Vector3(ct.y - 0.03, 0.012, ct.y - 0.03), _mat(Color(0.6, 0.58, 0.5), 0.0, 1.0, 0.75))
	tile.position = Vector3(ct.x, -0.04, ct.x)
	_under_mat.set_shader_parameter("tile_c", Vector2(ct.x, -ct.x) / _side)
	_under_mat.set_shader_parameter("tile_half", ct.y * 0.5 / _side)
	tile.rotation.x = 0.05
	_under_before.add_child(tile)
	var hang := _box(Vector3(ct.y - 0.03, 0.012, ct.y - 0.03), _mat(Color(0.62, 0.6, 0.53), 0.0, 1.0, 0.75))
	hang.position = Vector3(0.0, -0.27, _side * 0.25 - 0.1)
	hang.rotation.x = 1.0
	_under_after.add_child(hang)
	_under_after.add_child(_cable(Vector3(-0.2, -0.01, 0.1), Vector3(-0.1, -0.85, 0.25), 0.012, black))
	_hanging(_under_after, [board, steel], 4, 0.25)

## A carpet tile's corner (local origin at the tile corner, the tile toward -x and -z) folded up along the diagonal
## hinge 0.5 m in: the top in the Annex floor's own carpet (the same texture and scale), the underside its pale
## backing, a little thickness at the edge so it reads as a tile, not a sheet.
func _lifted_corner() -> Node3D:
	var n := Node3D.new()
	var h0 := Vector3(-0.5, 0.0, 0.0)
	var h1 := Vector3(0.0, 0.0, -0.5)
	var tip := Vector3(-0.05, 0.14, -0.05)
	var top := StandardMaterial3D.new()
	top.albedo_texture = preload("res://client/annex_view.gd").carpet_tex()
	top.uv1_scale = Vector3(1, 1, 1)
	top.roughness = 1.0
	top.emission_enabled = true
	top.emission_texture = top.albedo_texture
	# The carpet texture is pale (the floor tints it in its own shader): tinted here to the carpet's brown, so the folded
	# top never reads as white paper.
	top.albedo_color = ANNEX_CARPET_TINT
	top.emission = ANNEX_CARPET_TINT
	top.set_meta(&"carpet_top", true)
	top.emission_energy_multiplier = float(SELF_LIGHT.get(_place, 0.3))
	top.set_meta(&"glow", float(SELF_LIGHT.get(_place, 0.3)))
	_lit_mats.append(top)
	# On a real floor the folded top is drawn with the Annex floor's own material (its shader tints the carpet and
	# follows the room's light), so it is exactly the carpet round it; the tinted stand-in above is only for a view
	# built without the floor (tests).
	var floor_mat: Material = null
	if _level_node != null and _level_node.has_meta("annex"):
		var ann: Variant = _level_node.get_meta("annex")
		var fm: Variant = ann.get("mat_floor") if ann is Object else null
		if fm is Material:
			floor_mat = fm
	var back := _mat(ANNEX_BACKING, 0.0, 1.0, float(SELF_LIGHT.get(_place, 0.3)) * 0.5)
	back.set_meta(&"backing", true)
	top.cull_mode = BaseMaterial3D.CULL_DISABLED
	back.cull_mode = BaseMaterial3D.CULL_DISABLED
	for face in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lift := Vector3(0, 0.006, 0) if face == 0 else Vector3.ZERO
		var pts: Array = [h0 + lift, h1 + lift, tip + lift] if face == 0 else [h1, h0, tip]
		# The carpet's UVs as the floor lays them (2 repeats a metre, by world position before it lifted).
		var flat: Array = [h0, h1, Vector3(0, 0, 0)] if face == 0 else [h1, h0, Vector3(0, 0, 0)]
		var nrm := (h1 - h0).cross(tip - h0).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		for i in 3:
			st.set_normal(nrm if face == 0 else -nrm)
			var fv: Vector3 = flat[i]
			st.set_uv(Vector2(fv.x, fv.z) * (0.5 if face == 0 and floor_mat != null else 2.0))
			st.add_vertex(pts[i])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = (floor_mat if floor_mat != null else top) if face == 0 else back
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	# The cut edges: thin strips along the two outer sides of the lifted triangle.
	for e: Array in [[h0, tip], [h1, tip]]:
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		var strip := _cable(a + Vector3(0, 0.003, 0), b + Vector3(0, 0.003, 0), 0.006, back)
		n.add_child(strip)
	return n

# --- the Playroom --------------------------------------------------------------------------------

func _build_playroom() -> void:
	var tape := StandardMaterial3D.new()
	tape.albedo_color = Color(0.95, 0.85, 0.1)
	tape.emission_enabled = true
	tape.emission = Color(0.95, 0.82, 0.1)
	tape.emission_energy_multiplier = 0.9
	_glow_mats.append(tape)
	# Taped off as a play centre would: the cell's four edges (the rules take a body whose centre is anywhere in the
	# cell, so the tape marks the cell) and a cross corner to corner, the ends a little frayed.
	for a: float in [PI * 0.25, -PI * 0.25]:
		var strip := _box(Vector3(_side * 1.38, 0.004, 0.07), tape)
		strip.position.y = 0.014
		strip.rotation.y = a
		_before.add_child(strip)
	for side in 4:
		var holder := Node3D.new()
		holder.rotation.y = float(side) * PI * 0.5
		_before.add_child(holder)
		var edge := _box(Vector3(_side - 0.04, 0.004, 0.07), tape)
		edge.position = Vector3(0, 0.013, _side * 0.5 - 0.04)
		holder.add_child(edge)
		var fray := _box(Vector3(0.09, 0.003, 0.035), tape)
		fray.position = Vector3(_side * 0.5 - 0.02, 0.012, _side * 0.5 - 0.1)
		fray.rotation.y = 0.6
		holder.add_child(fray)
	_chips([_mat(Color(0.86, 0.82, 0.66), 0.0, 1.0)], 7)
	# Open: torn mat flaps and the tape's ends standing up round the rim, net cords across the dark.
	var mat := _mat(Color(0.5, 0.6, 0.78), 0.0, 0.9)
	_lit_mats.append(mat)
	var foam := _mat(Color(0.82, 0.78, 0.6), 0.0, 1.0)
	_rim(_after, [mat, foam, tape], 0.05)
	var cord := _mat(Color(0.58, 0.58, 0.55), 0.0, 1.0)
	for i in 4:
		var a := Vector3(_rng.randf_range(-0.9, 0.9), 0.02, -_side * 0.48)
		var b := Vector3(_rng.randf_range(-0.9, 0.9), 0.0, _side * 0.48)
		if i % 2 == 1:
			a = Vector3(-_side * 0.48, 0.02, _rng.randf_range(-0.9, 0.9))
			b = Vector3(_side * 0.48, 0.0, _rng.randf_range(-0.9, 0.9))
		var mid := (a + b) * 0.5 + Vector3(0, -0.0, 0)
		_after.add_child(_cable(a, mid + Vector3(0, 0.0, 0), 0.008, cord))
	# Below: the net bulging into the room with three balls caught in it; after, torn net hanging.
	var net := StandardMaterial3D.new()
	net.albedo_texture = preload("res://client/playroom_view.gd").net_tex()
	net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	net.alpha_scissor_threshold = 0.5
	net.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Laid on by world position (not the dome's own UVs, which would ring it like a web): a square mesh as the
	# deck's own net is.
	net.uv1_triplanar = true
	net.uv1_world_triplanar = true
	net.uv1_scale = Vector3(3.0, 3.0, 3.0)
	net.albedo_color = Color(0.85, 0.85, 0.82)
	net.emission_enabled = true
	net.emission = Color(0.5, 0.5, 0.48)
	var bulge := _dome(_side * 0.36, 0.22, net)
	bulge.position.y = -0.012
	_under_before.add_child(bulge)
	var pal: Array[Color] = [Color(0.82, 0.36, 0.32), Color(0.92, 0.78, 0.36), Color(0.36, 0.55, 0.8)]
	for i in 3:
		var ball := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.04
		sph.height = 0.08
		sph.radial_segments = 10
		sph.rings = 6
		ball.mesh = sph
		var bm := _mat(pal[i], 0.0, 0.4)
		_lit_mats.append(bm)
		ball.material_override = bm
		ball.position = Vector3(-0.1 + 0.1 * i, -0.26 + absf(i - 1.0) * 0.05, 0.05 * (i - 1))
		_under_before.add_child(ball)
	for i in 8:
		var top := Vector3(_rng.randf_range(-0.85, 0.85), -0.012, _rng.randf_range(-0.85, 0.85))
		if absf(top.x) < 0.6 and absf(top.z) < 0.6:
			top.x = signf(top.x + 0.01) * 0.75
		_under_after.add_child(_cable(top, top + Vector3(_rng.randf_range(-0.1, 0.1), -_rng.randf_range(0.25, 0.7), _rng.randf_range(-0.1, 0.1)), 0.006, cord))

# --- shapes --------------------------------------------------------------------------------------

## Broken pieces standing proud round the hole's rim, tilted down into it.
## Once it has cracked: small chips of the top layer (lino, foam) kicked up along the cracks and grit round the
## middle, lying on the floor (shown only while cracked).
func _chips(mats: Array[StandardMaterial3D], count: int) -> void:
	if _chips_node == null:
		_chips_node = Node3D.new()
		_chips_node.visible = false
		add_child(_chips_node)
	for i in count:
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(0.08, _side * 0.4)
		var chip := _box(Vector3(_rng.randf_range(0.03, 0.08), 0.008, _rng.randf_range(0.02, 0.05)), mats[i % mats.size()])
		chip.position = Vector3(cos(ang) * dist, 0.016, sin(ang) * dist)
		chip.rotation = Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))
		_chips_node.add_child(chip)
	var grit := _mat(Color(0.35, 0.31, 0.25), 0.0, 1.0)
	for i in 14:
		var g := _box(Vector3(0.012, 0.006, 0.012), grit)
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(0.0, 0.35)
		g.position = Vector3(cos(ang) * dist, 0.014, sin(ang) * dist)
		_chips_node.add_child(g)

## Broken pieces at the hole's rim: six to eight, in two or three clusters where the floor tore worst (some leaning
## in over the dark, some lying peeled back flat on the floor), not spaced evenly round it.
func _rim(into: Node3D, mats: Array[StandardMaterial3D], thick: float) -> void:
	var h := _side * 0.5
	var clusters := 2 + _rng.randi_range(0, 1)
	var first := _rng.randi_range(0, 3)
	for ci in clusters:
		var side := (first + ci * (1 + _rng.randi_range(0, 1))) % 4
		var centre := _rng.randf_range(-h + 0.35, h - 0.35)
		var count := 2 + _rng.randi_range(0, 1)
		for i in count:
			var along := clampf(centre + _rng.randf_range(-0.3, 0.3), -h + 0.1, h - 0.1)
			var long := _rng.randf_range(0.14, 0.36)
			var piece := _box(Vector3(_rng.randf_range(0.05, 0.16), thick * _rng.randf_range(0.4, 1.0), long), mats[_rng.randi_range(0, mats.size() - 1)])
			var holder := Node3D.new()
			holder.rotation.y = float(side) * PI * 0.5
			into.add_child(holder)
			holder.add_child(piece)
			if i == count - 1 and _rng.randf() < 0.6:
				# Peeled back: lying on the floor beyond the edge, lifted a little at the torn end.
				piece.position = Vector3(along, 0.015, h + long * 0.45)
				piece.rotation = Vector3(-0.08, _rng.randf_range(-0.5, 0.5), 0.0)
			else:
				# From the edge (z = h) leaning in over the dark, some up, most hanging down.
				piece.position = Vector3(along, 0.02, h - long * 0.42)
				piece.rotation = Vector3(_rng.randf_range(-0.55, 0.35), _rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.2, 0.2))

## Splinters and ends hanging down from the ceiling's broken patch.
func _hanging(into: Node3D, mats: Array[StandardMaterial3D], count: int, reach: float) -> void:
	for i in count:
		var side := i % 4
		var h := _side * 0.42
		var along := _rng.randf_range(-h, h)
		var at := Vector3(along, -0.02, h) if side == 0 else (Vector3(along, -0.02, -h) if side == 1 else (Vector3(h, -0.02, along) if side == 2 else Vector3(-h, -0.02, along)))
		var long := _rng.randf_range(0.12, reach)
		var piece := _box(Vector3(_rng.randf_range(0.03, 0.09), 0.012, long), mats[_rng.randi_range(0, mats.size() - 1)])
		var holder := Node3D.new()
		holder.position = at
		holder.rotation.y = atan2(-at.x, -at.z)
		holder.rotation.x = _rng.randf_range(0.9, 1.45)
		into.add_child(holder)
		holder.add_child(piece)
		piece.position = Vector3(0, 0, long * 0.5)

func _plane(size: Vector2, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _box(size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A thin cord or cable from a to b (local).
func _cable(a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = maxf(0.01, a.distance_to(b))
	cm.radial_segments = 5
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), (a + b) * 0.5)
	return mi

## A shallow dome hanging down (a bulge under the ceiling).
func _dome(r: float, depth: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.is_hemisphere = true
	sm.radial_segments = 16
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.x = PI
	mi.scale = Vector3(1, depth / r, 1)
	return mi

## A plain material lit as its floor is: its own glow is the floor's (SELF_LIGHT) unless given.
func _mat(c: Color, metal: float, rough: float, glow := -1.0) -> StandardMaterial3D:
	if glow < 0.0:
		glow = float(SELF_LIGHT.get(_place, 0.3))
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = glow
	m.set_meta(&"glow", glow)
	if not _lit_mats.has(m):
		_lit_mats.append(m)
	return m

static func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	return _shaders[key]

# --- sounds, from arithmetic ---------------------------------------------------------------------

## The cue's sound on this place (null for an unknown cue). Made once and kept.
static func cue_stream(cue: String, place: String) -> AudioStream:
	match cue:
		"creak_soft":
			return _sound("net_creak" if place == "playroom" else "creak_soft")
		"crack":
			return _sound("crack")
		"give":
			return _sound("rip" if place == "playroom" else "give")
		"sag":
			return _sound("sag")
		"pull":
			return _sound("pull")
		"fall":
			return _sound("fall")
	return null

static func _sound(name: String) -> AudioStreamWAV:
	if _sounds.has(name):
		return _sounds[name]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("trapdoor:" + name)
	var buf: PackedFloat32Array
	var loop := false
	match name:
		"hiss":
			buf = _hiss_buf(rng)
			loop = true
		"grit_loop":
			buf = _grit_loop_buf(rng)
			loop = true
		"creak_soft":
			buf = _creak(rng, 0.45, 1.0, 26.0, 60.0, 0.5)
		"net_creak":
			buf = _creak(rng, 0.5, 0.55, 18.0, 34.0, 0.4)
		"crack":
			buf = _crack_buf(rng)
		"give":
			buf = _give_buf(rng)
		"rip":
			buf = _rip_buf(rng)
		"sag":
			buf = _mix(_creak(rng, 1.3, 0.42, 14.0, 30.0, 1.0), _thump(rng, 0.6, 55.0, 0.8), 1.0)
		"pull":
			buf = _mix(_scrape(rng, 0.55), _thump(rng, 0.35, 80.0, 0.6), 0.5)
		"fall":
			buf = _mix(_whoosh(rng, 0.5), _thump(rng, 0.7, 48.0, 1.0), 0.5)
		_:
			return null
	var w := _wav(buf, loop, float(LOUD.get(name, -22.0)), 0.6 if name == "crack" else 0.8)
	_sounds[name] = w
	return w

## Scaled so its loudness (kind_view.gd measure(): the RMS of the samples above -50 dBFS) is `target` dBFS, with a
## soft limit keeping every sample under -1.9 dBFS (no clipping); a few passes, since the limit lowers the loudness.
static func _wav(buf0: PackedFloat32Array, loop: bool, target: float, lim := 0.8) -> AudioStreamWAV:

	var g := 1.0
	var buf := PackedFloat32Array()
	buf.resize(buf0.size())
	for _pass in 6:
		for i in buf0.size():
			var x := buf0[i] * g
			buf[i] = signf(x) * lim * tanh(absf(x) / lim)
		var floor_lin := pow(10.0, -50.0 / 20.0)
		var sum := 0.0
		var cnt := 0
		for v in buf:
			if absf(v) >= floor_lin:
				sum += v * v
				cnt += 1
		var loud := 10.0 * log(sum / cnt) / log(10.0) if cnt > 0 else -90.0
		g *= pow(10.0, (target - loud) / 20.0)
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w

## b added into a starting `at` seconds in (the result as long as needed).
static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, at: float) -> PackedFloat32Array:
	var off := int(at * RATE)
	var out := a.duplicate()
	if out.size() < off + b.size():
		out.resize(off + b.size())
	for i in b.size():
		out[off + i] += b[i]
	return out

## A draught breathing up through seams: soft filtered noise swelling slowly, a low hollow whistle riding on it and
## grit ticking down now and then. Four seconds that loop without a seam (the swell's period is the loop).
static func _hiss_buf(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var secs := 4.0
	var n := int(secs * RATE)
	var fade := int(0.25 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	var bp1 := 0.0
	var bp2 := 0.0
	var f := 2.0 * sin(PI * 340.0 / RATE)
	for i in raw.size():
		var t := float(i) / RATE
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.18 * (white - lp)
		lp2 += 0.05 * (white - lp2)
		# A resonant band (state-variable filter) round 340 Hz: the hollow under the floor.
		bp1 += f * (white - bp1 - 0.06 * bp2) * 0.0 + f * bp2
		bp2 += f * (white - bp1 - 0.04 * bp2)
		# A steady draught (a slow, shallow swell, never a breath) with its hollow tone well over the hiss.
		var swell := 0.9 + 0.1 * sin(TAU * t / secs)
		var v := (lp - lp2) * 0.9 * swell + bp2 * 0.11 * (0.92 + 0.08 * sin(TAU * t / secs + 1.3))
		raw[i] = v
	# Grit: a few short dry ticks, low-passed (no raw full-band clicks).
	for k in 9:
		var at := int(rng.randf_range(0.1, secs - 0.1) * RATE)
		var amp := rng.randf_range(0.25, 0.6)
		var tl := 0.0
		for j in int(0.006 * RATE):
			tl += 0.35 * (rng.randf_range(-1.0, 1.0) - tl)
			if at + j < raw.size():
				raw[at + j] += tl * amp * 1.8 * exp(-float(j) / (0.0012 * RATE))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = raw[i]
	for i in fade:
		var k := float(i) / float(fade)
		out[i] = raw[i] * k + raw[n + i] * (1.0 - k)
	return out

## Wood under weight: stick-slip pulses (their rate sliding from `r0` to `r1` per second and back) ringing three
## resonances. `pitch` scales the wood; `amp` the level.
static func _creak(rng: RandomNumberGenerator, secs: float, pitch: float, r0: float, r1: float, amp: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var freqs: Array[float] = [430.0 * pitch, 960.0 * pitch, 2150.0 * pitch]
	var damp: Array[float] = [0.9965, 0.993, 0.985]
	var y1: Array[float] = [0.0, 0.0, 0.0]
	var y2: Array[float] = [0.0, 0.0, 0.0]
	var next := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := t / secs
		var x := 0.0
		if t >= next:
			var rate := lerpf(r0, r1, sin(PI * u))
			next = t + (1.0 / rate) * rng.randf_range(0.8, 1.2)
			x = rng.randf_range(0.6, 1.0) * sin(PI * u)
		var v := 0.0
		for k in 3:
			var w := TAU * freqs[k] / RATE
			var y := 2.0 * damp[k] * cos(w) * y1[k] - damp[k] * damp[k] * y2[k] + x
			y2[k] = y1[k]
			y1[k] = y
			v += y * (1.0 / (k + 1.0))
		out[i] = v * amp * 0.02
	return out

## A low thud: a falling sine and a burst of dull noise.
static func _thump(rng: RandomNumberGenerator, secs: float, hz: float, amp: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * hz * (1.0 - 0.45 * minf(1.0, t / 0.15)) / RATE
		lp += 0.08 * (rng.randf_range(-1.0, 1.0) - lp)
		out[i] = (sin(ph) * exp(-t * 9.0) + lp * 2.5 * exp(-t * 22.0)) * amp
	return out

## Splinter ticks and grit pouring.
static func _grit(rng: RandomNumberGenerator, secs: float, ticks: int, amp: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.3 * (rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * 0.25 * amp * exp(-t * 2.5) * minf(1.0, t * 20.0)
	for k in ticks:
		var at := int(rng.randf_range(0.0, secs * 0.6) * RATE)
		var a := rng.randf_range(0.3, 1.0) * amp
		# Each splinter tick low-passed as the grit bed is (no raw full-band clicks to overshoot between samples).
		var tl := 0.0
		for j in int(0.008 * RATE):
			tl += 0.35 * (rng.randf_range(-1.0, 1.0) - tl)
			if at + j < n:
				out[at + j] += tl * a * 1.8 * exp(-float(j) / (0.0015 * RATE))
	return out

## Grit trickling down through a cracked patch: a faint pour and a few dry ticks over a 4 s loop.
static func _grit_loop_buf(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var secs := 4.0
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.25 * (rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * 0.12 * (0.7 + 0.3 * sin(TAU * t / secs * 2.0 + 0.7))
	for k in 7:
		var at := int(rng.randf_range(0.05, secs - 0.1) * RATE)
		var a := rng.randf_range(0.35, 0.8)
		var tl := 0.0
		for j in int(0.008 * RATE):
			tl += 0.35 * (rng.randf_range(-1.0, 1.0) - tl)
			if at + j < n:
				out[at + j] += tl * a * 1.6 * exp(-float(j) / (0.0015 * RATE))
	return out

## The first walk across: a long loud creak, splinters, grit pouring down for a second.
static func _crack_buf(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var c := _creak(rng, 1.1, 0.8, 18.0, 70.0, 1.2)
	var snap := _grit(rng, 1.4, 14, 0.9)
	return _mix(c, snap, 0.55)

## It gives way: a crack, boards going, a hinge bang and debris.
static func _give_buf(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(0.12 * RATE)
	var snap := PackedFloat32Array()
	snap.resize(n)
	for i in n:
		var t := float(i) / RATE
		snap[i] = rng.randf_range(-1.0, 1.0) * exp(-t * 40.0) * 1.4
	var bang := PackedFloat32Array()
	bang.resize(int(0.9 * RATE))
	for i in bang.size():
		var t := float(i) / RATE
		bang[i] = (sin(TAU * 182.0 * t) * 0.6 + sin(TAU * 471.0 * t + 0.4) * 0.35 + sin(TAU * 1130.0 * t + 1.1) * 0.2) * exp(-t * 7.0)
	var out := _mix(snap, _creak(rng, 0.35, 0.7, 60.0, 110.0, 1.5), 0.02)
	out = _mix(out, _thump(rng, 0.7, 60.0, 1.2), 0.05)
	out = _mix(out, bang, 0.18)
	return _mix(out, _grit(rng, 1.6, 22, 1.0), 0.1)

## The Playroom gives: foam and fabric tearing, then the net's own flap (played beside it).
static func _rip_buf(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(0.7 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var gate := 1.0
	for i in n:
		var t := float(i) / RATE
		if i % 90 == 0:
			gate = rng.randf_range(0.2, 1.0)
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.45 * (white - lp)
		out[i] = (white - lp) * gate * minf(1.0, t * 30.0) * exp(-t * 2.2)
	return _mix(out, _thump(rng, 0.5, 70.0, 0.7), 0.3)

## Knees and hands dragging over the edge.
static func _scrape(rng: RandomNumberGenerator, secs: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.12 * (rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * sin(PI * t / secs) * (0.7 + 0.3 * sin(TAU * 9.0 * t))
	return out

## Falling air, rising then cut off.
static func _whoosh(rng: RandomNumberGenerator, secs: float) -> PackedFloat32Array:
	var n := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var a := 0.04 + 0.3 * t / secs
		lp += a * (rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * pow(t / secs, 1.5) * 0.8
	return out
