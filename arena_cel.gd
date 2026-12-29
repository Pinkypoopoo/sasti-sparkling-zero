extends RefCounted

# F1.5: ONE shared cel ShaderMaterial per region, and the static batcher that lets
# a whole arena draw in a handful of calls. Same key light, shadow tint, hatching
# and fake VFX lights as the fighters; an inverted-hull ink outline as next_pass;
# reads fx_ink_invert. Unshaded, so arenas neither cast nor receive sun shadows.

const FxRigScript := preload("res://fx_rig.gd")
const ShaderSwap := preload("res://shader_swap.gd")

# Ink sketch (grain + construction lines). Compiled in only while the switch is on: a per-pixel hash behind a uniform `if`
# still costs GPU time on the phone (Redmi LOW bench: +4 ms with the switch off), so with it off the shader never contains it.
# C1: low-contrast obsidian floor (#16151C shadow, #211F2A lit). Compiled in only while `c1_floor` is on (a uniform if costs GPU).
const FLOOR_GLSL: String = """
	if (n.y > 0.7) {
		color = mix(vec3(0.0080, 0.0075, 0.0116), vec3(0.0152, 0.0137, 0.0232), clamp(dot(color, vec3(0.333)) * 1.6, 0.0, 1.0));
	}
"""

# C1 stage 4: occluder fade. Walls and pillars between the camera and the player dissolve in an ordered dither around the player's
# screen position (no snapping: the radius falls off smoothly). One shader covers every arena piece, so one switch does them all.
# Compiled in only while `c1_occlude` is on (a `discard` in the arena shader is not free on the phone).
const OCCLUDE_UNIFORM: String = """
uniform vec4 occ_focus = vec4(0.0); // xy player screen uv, z player view depth (m), w radius (viewport heights, 0 = off)
uniform float occ_max = 0.9;
"""

const OCCLUDE_FRAG: String = """
	if (occ_focus.w > 0.0 && OCC_NORMAL_TEST) {
		vec2 occ_d = (SCREEN_UV - occ_focus.xy) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float occ_fade = (1.0 - smoothstep(occ_focus.w * 0.55, occ_focus.w, length(occ_d))) * step(-VERTEX.z, occ_focus.z - 0.6);
		if (occ_fade * occ_max > fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
			discard;
		}
	}
"""

# LOW tier (Tab 8 perf_low_arena): the same picture for less. The colour maths that is constant over a flat face (desaturation,
# shadow tone with its pow(), key colour) runs per vertex; the pixel keeps the hard bands, the wall gradient, the ink edges,
# the floor tone and the fake lights. Left out: the half-tone hatch branch (LOW never shows it), the key-side edge lip with
# its derivatives (same), and the film grain of the beat grades. Compiled in, never a uniform branch.
const LOW_VARY: String = """
varying vec3 v_low_lit;   // base x key colour, before the wall gradient
varying vec4 v_low_shade; // flat shadow tone, w = how much of the wall gradient it follows (slope of ref_shade over brightness)
"""

const LOW_VERT: String = """
	{
		vec3 base = ref_desat(v_base) * npr_ref2.x;
		vec3 hue = anime_shadow_tint.rgb / max(max(anime_shadow_tint.r, anime_shadow_tint.g), max(anime_shadow_tint.b, 0.001));
		float l = dot(base, vec3(0.299, 0.587, 0.114));
		v_low_shade = vec4(ref_shade(base, max(base * mix(vec3(1.0), hue, 0.8) * 0.34, hue * 0.012)), mix(1.0, 1.32 * l / (0.7 + 0.6 * l), npr_ref.y));
		v_low_lit = base * anime_key_color.rgb;
	}
"""

const LOW_FRAG: String = """
	vec3 shade = v_low_shade.rgb;
	vec3 lit = v_low_lit;
	if (abs(n.y) < 0.3) {
		float g = mix(1.0 - arena_style.x, 1.0 + arena_style.x * 0.4, clamp(v_wpos.y / 14.0, 0.0, 1.0));
		lit *= g;
		shade *= 1.0 + (g - 1.0) * v_low_shade.w;
	}
	vec3 base = lit / max(anime_key_color.rgb, vec3(0.001));
	float ndl = dot(n, normalize(anime_key_dir));
	const float hatch = 0.5;
"""

# The beat grade without the grain (a sin() hash per pixel).
const LOW_GRADE: String = """
vec3 low_grade_view(vec3 lin, vec2 uv) {
	vec3 result = grade_apply(lin);
	if (grade_strength > 0.0) {
		float away = length((uv - 0.5) / vec2(0.54, 0.41));
		result = mix(result, grade_lo.rgb * grade_lo.rgb * 0.16, smoothstep(0.5, 1.0, away) * grade_vignette);
	}
	return result;
}
"""

const SKETCH_GLSL: String = """
	if (sketch_world.x > 0.0) {
		// Pencil tooth: a fixed grain in world space (no shimmer), darker pits and a few paper specks.
		float g = fract(sin(dot(floor(v_wpos * 52.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		color *= 1.0 - sketch_world.x * 0.18 * g;
		color += vec3(0.05) * sketch_world.x * step(0.965, g);
	}
	if (sketch_world.y > 0.0) {
		// Construction lines: a wobbly 2 m grid on floors, verticals and bands on walls, uneven weight, ink coloured.
		vec2 suv = abs(n.y) > 0.7 ? v_wpos.xz : vec2(v_wpos.x + v_wpos.z, v_wpos.y);
		float wob = sin(suv.y * 3.1 + suv.x * 1.7) * 0.05 + sin(suv.x * 7.3) * 0.02;
		vec2 cell = fract((suv + wob) * 0.5);
		float edge = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y));
		float w = 0.011 * (1.0 + 0.6 * sin(suv.x * 11.0 + suv.y * 5.0));
		color = mix(color, anime_outline_color.rgb, step(edge, w) * sketch_world.y * 0.75);
	}
"""

# Block S "Ink Comic" preset: a flat two-tone palette per surface class (floor / wall / pillar), world-space diagonal
# hatching inside shadows (no swim), hand-inked tile seams and sparse crack strokes on the floor. Compiled in only while
# Tab 8 `ink_comic` is on, like the sketch and the floor above.
const IC_GLSL: String = """
	{
		bool ic_lit = ndl >= 0.08 + grade_shadow_crush && v_kind > 0.6;
		bool ic_floor = n.y > 0.7;
		bool ic_pillar = abs(n.y) < 0.3 && (v_edge.z < 0.01 || min(v_edge.z, v_edge.w) < ic_shape.y);
		vec3 ic_l = ic_floor ? ic_floor_lit.rgb : (ic_pillar ? ic_pillar_col.rgb : ic_wall_lit.rgb);
		vec3 ic_s = ic_floor ? ic_floor_shade.rgb : (ic_pillar ? ic_pillar_col.rgb * ic_shape.z : ic_wall_shade.rgb);
		color = ic_lit ? ic_l : ic_s;
		vec2 ic_p = ic_floor ? v_wpos.xz : vec2(v_wpos.x + v_wpos.z, v_wpos.y);
		// Metres per pixel here (derivatives taken before any branch). Lines thinner than a pixel fade out
		// instead of breaking into dots and moire rings in the distance.
		float ic_fw = max(length(fwidth(ic_p)), 0.00001);
		float ic_h = fract(dot(ic_p, ic_dir) * ic_lines.x);
		float ic_hfade = clamp((1.0 / (ic_lines.x * ic_fw) - 4.0) / 4.0, 0.0, 1.0);
		if (!ic_lit) {
			color = mix(color, ic_ink_col.rgb, step(1.0 - ic_lines.y, ic_h) * ic_lines.w * ic_hfade);
		}
		if (ic_floor) {
			float ic_sfade = clamp(ic_lines.z / ic_fw, 0.0, 1.0);
			vec2 t = v_wpos.xz / ic_shape.x;
			vec2 cell = floor(t);
			vec2 f = fract(t);
			float rnd = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
			// Seams: drawn by hand, so the width wanders along the line and from tile to tile.
			float wob = sin(t.y * 9.1 + cell.x * 3.7) * 0.5 + sin(t.x * 5.3 + cell.y * 2.9) * 0.5;
			float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * ic_shape.x;
			color = mix(color, ic_ink_col.rgb, step(seam, max(ic_lines.z * (0.65 + 0.5 * rnd + 0.25 * wob), ic_fw * 0.6)) * ic_sfade);
			// Sparse crack strokes: one jagged tapered line across some tiles.
			float r2 = fract(sin(dot(cell, vec2(39.3468, 11.1353))) * 24634.6345);
			if (r2 < ic_shape.w) {
				float ang = r2 * 31.4;
				vec2 d = vec2(cos(ang), sin(ang));
				vec2 q = f - 0.5;
				float along = dot(q, d);
				float off = dot(q, vec2(-d.y, d.x)) + sin(along * 23.0 + r2 * 9.0) * 0.035 + sin(along * 57.0) * 0.012;
				float w = (0.004 + 0.02 * (0.34 - abs(along))) * step(abs(along), 0.34);
				float fw_t = ic_fw / ic_shape.x;
				color = mix(color, ic_ink_col.rgb, step(abs(off), max(w, fw_t * 0.5)) * clamp(w / fw_t, 0.0, 1.0) * step(0.0001, w));
			}
		}
	}
"""

# "Ink Comic v2" (Tab 8 `ink_v2`): solid black shadow shapes, broken diagonal strokes on the walls (lit ones too, thinner),
# a floor split by long inked cracks, wide uneven edges. Compiled in instead of the block above.
const IC2_GLSL: String = """
	// Solid black beside the lens (a block's inked edge is 30 cm wide, the foot of a dark wall 1 m high: a third of the screen when the
	// camera stands at it) gets a few light pen strokes. Only near, and they thin out with distance instead of fading.
	float ic2_pale = 0.0;
	vec3 ic2_pale_col = ic_wall_lit.rgb;
	{
		bool ic_floor = n.y > 0.7;
		bool ic_pillar = abs(n.y) < 0.3 && (v_edge.z < 0.01 || min(v_edge.z, v_edge.w) < ic_shape.y);
		vec2 ic_p = ic_floor ? v_wpos.xz : vec2(v_wpos.x + v_wpos.z, v_wpos.y);
		float ic_fw = max(length(fwidth(ic_p)), 0.00001);
		float brush = sin(ic_p.x * 1.9 + sin(ic_p.y * 1.3) * 1.7) * 0.6 + sin(ic_p.y * 3.7 + ic_p.x * 0.8) * 0.4;
		bool ic_lit = ndl >= 0.08 + grade_shadow_crush && v_kind > 0.6;
		vec3 ic_l = ic_floor ? ic_floor_lit.rgb : (ic_pillar ? ic_pillar_col.rgb : ic_wall_lit.rgb);
		vec3 ic_s = ic_floor ? ic_floor_shade.rgb : (ic_pillar ? ic_pillar_col.rgb * ic_shape.z : ic_wall_shade.rgb);
		color = ic_lit ? ic_l : ic_s;
		if (ic_floor) {
			// Cast shadows are black. Cracks: the borders between big bent cells, thick and thin along their length.
			if (ic2_depth.y > 0.0) {
				float out_m = distance(v_wpos.xz, ic2_pool) + brush * 1.3 + sin(ic_p.x * 0.7 + ic_p.y * 0.9) * 0.8;
				color = out_m < ic2_depth.x ? color : (out_m < ic2_depth.y ? ic2_floor_mid.rgb : ic_floor_shade.rgb);
			}
			color = v_kind < 0.6 ? ic_ink_col.rgb : color;
			vec2 q = ic_p / ic2_floor.x;
			// Straight pieces with corners, like broken stone: triangle waves, not sines.
			q += (abs(fract(q.yx * vec2(0.83, 0.71) + q * 0.19) - 0.5) - 0.25) * 0.75 + (abs(fract(q.yx * vec2(3.1, 3.7) + 0.3) - 0.5) - 0.25) * 0.16;
			vec2 cell = floor(q);
			vec2 f = fract(q);
			float r1 = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
			// Each cell is cut once, on one of its two diagonals; some borders are left out.
			float cut_d = r1 < 0.5 ? abs(f.x - f.y) : abs(f.x + f.y - 1.0);
			float side_x = min(f.x, 1.0 - f.x) + step(fract(r1 * 7.0), 0.35);
			float d = min(min(side_x, min(f.y, 1.0 - f.y)), cut_d * 0.7 + step(ic2_floor.z, fract(r1 * 13.0))) * ic2_floor.x;
			float w = ic2_floor.y * (0.65 + 0.35 * brush);
			color = mix(color, ic_ink_col.rgb, step(d, max(w, ic_fw * 0.5)) * clamp(w / ic_fw, 0.0, 1.0));
		} else {
			// Black climbs from the foot of every wall in shadow, with a brushed edge.
			float foot = step(v_wpos.y + brush * 0.5, ic_lit ? 0.0 : ic2_wall.x);
			color = mix(color, ic_ink_col.rgb, foot);
			// Diagonal strokes: each line is broken into dashes that taper at both ends.
			// Far walls get the same drawing in larger strokes (the pen does not get finer with distance).
			float dens = ic2_wall.y * exp2(-max(0.0, floor(log2(ic_fw * ic2_wall.y * 9.0) + 1.0)));
			float across = dot(ic_p, ic_dir) * dens;
			float id = floor(across);
			float r2 = fract(sin(id * 127.1) * 43758.5453);
			float along = fract(dot(ic_p, vec2(-ic_dir.y, ic_dir.x)) * 0.09 * dens + r2);
			float on = (ic_lit ? ic2_wall.z : ic2_wall.w) * (1.0 - smoothstep(ic2_depth.z * 0.6, ic2_depth.z * 1.2, length(VERTEX))) * smoothstep(0.0, 0.25, along) * (1.0 - smoothstep(0.45 + r2 * 0.3, 0.8, along));
			if (ic2_brush_m > 0.0) {
				// The painted brush: its brightness is its share of ink, so the same picture gives thin and thick strokes.
				float share = (ic_lit ? ic2_wall.z : ic2_wall.w) * 0.8 * (1.0 - smoothstep(ic2_depth.z * 0.6, ic2_depth.z * 1.2, length(VERTEX)));
				vec2 at = vec2(dot(ic_p, vec2(-ic_dir.y, ic_dir.x)), dot(ic_p, ic_dir)) * dens / (ic2_wall.y * ic2_brush_m);
				on = step(1.0 - share, texture(ic2_brush_tex, at).r) * step(0.001, share);
				color = mix(color, ic_ink_col.rgb, on);
			} else {
				color = mix(color, ic_ink_col.rgb, step(abs(fract(across) - 0.5) * 2.0, on));
			}
			float ic2_thin = ic2_light.x * (1.0 - smoothstep(ic2_light.y * 0.5, ic2_light.y, length(VERTEX)));
			float ic2_taper = smoothstep(0.05, 0.3, along) * (1.0 - smoothstep(0.35 + r2 * 0.25, 0.75, along));
			ic2_pale = step(0.001, ic2_thin * ic2_taper) * step(abs(fract(across) - 0.5) * 2.0, ic2_thin * ic2_taper) * step(fract(r2 * 7.3), 0.6);
			ic2_pale_col = ic_l;
			color = mix(color, ic2_pale_col, ic2_pale * foot);
		}
	}
"""

# Distance in two flat steps toward the colour of the air, like layers of paint; the step wanders a little so it is no ring.
const IC2_HAZE: String = """
	{
		float far_m = length(VERTEX) + sin(v_wpos.x * 0.31 + v_wpos.z * 0.27) * 2.5;
		color = mix(color, ic2_haze.rgb, (step(ic2_depth.z, far_m) + step(ic2_depth.z * 1.75, far_m)) * 0.5 * ic2_depth.w);
	}
"""

const CEL_CODE: String = """
shader_type spatial;
render_mode unshaded;

global uniform vec3 anime_key_dir;
global uniform vec4 anime_key_color;
global uniform vec4 anime_shadow_tint;
global uniform float fx_ink_invert;
global uniform vec4 anime_hatch;          // x density, yz direction
global uniform vec4 anime_outline_color;
global uniform vec4 arena_style;          // x wall gradient, y edge ink m, z edge rim m, w rim gain
global uniform float perf_cheap;          // 1: flat half-tone, no lit edge lip
#include "res://grade.gdshaderinc"
//FX_LIGHT_GLSL

// Smashed pieces collapse to nothing, so the merged mesh never has to be rebuilt.
uniform float piece_gone[64];
//OCCLUDE_UNIFORM
uniform float paint_off = 0.0;     // benchmark A/B only
uniform vec4 sketch_world = vec4(0.0); // ink sketch (off = 0): x paper grain, y sketch lines
uniform vec4 a5_world = vec4(0.0);  // x desaturate, z flat black shadow (A5 seinen palette; 0 = unchanged)
// Block S Ink Comic (used only by IC_GLSL, compiled in while the preset is on).
uniform vec4 ic_wall_lit : source_color = vec4(0.384, 0.271, 0.208, 1.0);
uniform vec4 ic_wall_shade : source_color = vec4(0.267, 0.176, 0.149, 1.0);
uniform vec4 ic_floor_lit : source_color = vec4(0.529, 0.443, 0.322, 1.0);
uniform vec4 ic_floor_shade : source_color = vec4(0.271, 0.235, 0.169, 1.0);
uniform vec4 ic_pillar_col : source_color = vec4(0.325, 0.278, 0.196, 1.0);
uniform vec4 ic_ink_col : source_color = vec4(0.043, 0.039, 0.047, 1.0);
uniform vec4 ic_lines = vec4(26.0, 0.22, 0.026, 0.6); // x hatch lines/m, y ink share, z seam width m, w hatch strength
uniform vec4 ic_shape = vec4(2.0, 2.6, 0.62, 0.35); // x tile m, y pillar width m, z pillar shadow, w crack share
uniform vec2 ic_dir = vec2(0.7071, 0.7071);
uniform vec4 ic2_floor = vec4(3.4, 0.05, 0.6, 0.0); // x crack cell m, y crack width m, z share of cells split again
uniform vec4 ic2_wall = vec4(1.1, 5.0, 0.16, 0.5); // x black foot m, y strokes per metre, z ink share lit, w ink share in shadow
uniform vec2 ic2_edge = vec2(2.2, 0.5); // x edge ink width x, y uneven
uniform vec4 ic2_floor_mid : source_color = vec4(0.271, 0.235, 0.169, 1.0);
uniform vec4 ic2_haze : source_color = vec4(0.267, 0.176, 0.149, 1.0);
uniform vec4 ic2_depth = vec4(0.0, 0.0, 9999.0, 0.0); // x light on the floor to here m, y half light to here m (0 = one even floor), z haze from here m, w haze strength
uniform vec2 ic2_pool = vec2(0.0); // where the light lies
uniform float ic2_ring = 0.0;      // the drawn horizon stands at this radius: the wall behind it is folded away
uniform sampler2D ic2_brush_tex : filter_linear_mipmap, repeat_enable, hint_default_black; // painted dry brush, see docs/LOOK_ROUNDS.md
uniform float ic2_brush_m = 0.0; // one picture covers this many metres (0 = the formula strokes)
uniform vec2 ic2_light = vec2(0.0, 4.0); // light strokes in solid black: x width share, y gone at this distance m
// Region 3 water: a see-through tint with drawn bands, painted by the floor itself.
uniform float water_on = 0.0;
uniform float water_wave = 0.12;
uniform float water_ripple = 1.0;
uniform vec3 water_player = vec3(0.0);
uniform vec3 water_boss = vec3(9999.0);
uniform vec4 water_trough : source_color = vec4(0.22, 0.26, 0.40, 1.0);
uniform vec4 water_mid : source_color = vec4(0.42, 0.50, 0.66, 1.0);
uniform vec4 water_crest : source_color = vec4(0.84, 0.90, 0.96, 1.0);
uniform float water_clear : hint_range(0.0, 1.0) = 0.14;
uniform float water_band : hint_range(0.0, 1.0) = 0.55;

// Per-mesh colour for pieces that are not batched; batched pieces bake it into COLOR.
instance uniform vec4 arena_tint : instance_index(0) = vec4(1.0);

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_base;
varying vec4 v_edge; // position on a box face (xy) and the face size (zw), metres
varying float v_kind;
//LOW_VARY

float contact_ring(vec2 w, vec2 c, float speed, float reach) {
	float d = length(w - c);
	float band = sin(d * 4.6 - TIME * speed * 4.2) * 0.5 + 0.5;
	return step(0.92, band) * smoothstep(reach, 0.0, d) * 0.35;
}

vec3 water_over(vec3 under, vec2 p) {
	float h = sin(p.x * 0.32 + sin(p.y * 0.21) * 1.7 + TIME * 1.35) * 0.62
		+ sin(p.y * 0.24 + sin(p.x * 0.17) * 1.3 - TIME * 0.95) * 0.38;
	float t = clamp(h * clamp(water_wave / 0.12, 0.0, 2.5) * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = water_trough.rgb;
	float ink = water_clear;
	// Crests are thin drawn lines, never filled bands.
	if (abs(t - 0.54) < min(0.0245, fwidth(t) * 1.2)) { col = water_mid.rgb; ink = water_band; }
	float dash = step(0.35, sin((p.x - p.y) * 0.9 + TIME * 0.4));
	if (abs(t - 0.82) < min(0.035, fwidth(t) * 1.5)) { col = mix(col, water_crest.rgb, dash); ink = mix(ink, water_band, dash); }
	float own = contact_ring(p, water_player.xz, 1.0, 2.2);
	float theirs = contact_ring(p, water_boss.xz, 0.7, 2.8);
	col += water_crest.rgb * (own * 0.22 + theirs * 0.16) * water_ripple;
	return mix(under, col, clamp(ink + (own + theirs) * water_ripple, 0.0, 0.8));
}

void vertex() {
	v_edge = CUSTOM0;
	v_kind = COLOR.a;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_base = COLOR.rgb * arena_tint.rgb;
//LOW_VERT
	if (ic2_ring > 0.0 && length(v_wpos.xz) > ic2_ring && (abs(v_wnrm.y) < 0.5 || v_wpos.y > 1.0)) {
		VERTEX = vec3(0.0);
	}
	int piece = clamp(int(UV2.y - 0.5), 0, 63);
	if (piece_gone[piece] > 0.5 || (paint_off > 0.5 && COLOR.a < 0.9)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 n = normalize(v_wnrm);
//OCCLUDE_FRAG
//LOW_FRAG{
	vec3 base = ref_desat(v_base) * npr_ref2.x;
	vec3 hue = anime_shadow_tint.rgb / max(max(anime_shadow_tint.r, anime_shadow_tint.g), max(anime_shadow_tint.b, 0.001));
	vec3 shade = ref_shade(base, max(base * mix(vec3(1.0), hue, 0.8) * 0.34, hue * 0.012));
	if (abs(n.y) < 0.3) {
		base *= mix(1.0 - arena_style.x, 1.0 + arena_style.x * 0.4, clamp(v_wpos.y / 14.0, 0.0, 1.0));
		shade = ref_shade(base, max(base * mix(vec3(1.0), hue, 0.8) * 0.34, hue * 0.012));
	}
	vec3 lit = base * anime_key_color.rgb;
	float ndl = dot(n, normalize(anime_key_dir));
	// Two hard bands, with screen-space ink hatching on the half-lit one.
	float hatch = 0.5;
	if (perf_cheap < 0.5) {
		hatch = anime_hatch.x > 0.0 ? step(0.0, sin(dot(FRAGCOORD.xy, anime_hatch.yz) * 1.13 * anime_hatch.x)) : 1.0;
	}
//LOW_FRAG}
	// A grade's crush makes the shadow shapes bigger.
	vec3 color = mix(shade, mix(shade, lit, hatch * 0.55), step(0.08 + grade_shadow_crush, ndl));
	color = mix(color, lit, step(0.34 + grade_shadow_crush * 1.5, ndl));
	// Painted cast shadow: hard edged, tinted, hatched.
	if (v_kind < 0.6) {
		color = mix(shade, lit, hatch * 0.18);
	}
	if (a5_world.z > 0.0) {
		color = mix(color, color * (1.0 - a5_world.z), 1.0 - step(0.08 + grade_shadow_crush, ndl));
	}
	if (a5_world.x > 0.0) {
		color = mix(color, vec3(dot(color, vec3(0.299, 0.587, 0.114))), a5_world.x);
	}
//FLOOR_GLSL
//SKETCH_GLSL
//IC_GLSL
	// Ink on big box edges, and a lighter lip on the edges that face the key.
	if (v_edge.z > 1.5 && v_edge.w > 1.5) {
		float da = min(v_edge.x, v_edge.z - v_edge.x);
		float db = min(v_edge.y, v_edge.w - v_edge.y);
		float d = min(da, db);
		float along = da < db ? v_edge.x : v_edge.y;
		float size = da < db ? v_edge.z : v_edge.w;
//LOW_LIP{
		vec3 grad = dFdx(VERTEX) * dFdx(along) + dFdy(VERTEX) * dFdy(along);
//LOW_LIP}
		if (d < IC_EDGE_W) {
			color = IC_EDGE_INK;
//IC2_EDGE_LIGHT
//LOW_LIP{
		} else if (perf_cheap < 0.5 && d < IC_EDGE_W + arena_style.z && dot(grad, grad) > 0.0 && !(n.y > 0.7 && FLOOR_ON)) {
			vec3 out_dir = normalize((INV_VIEW_MATRIX * vec4(grad, 0.0)).xyz) * (along < size * 0.5 ? -1.0 : 1.0);
			if (dot(out_dir, normalize(anime_key_dir)) > 0.25) {
				color = mix(color, lit * 1.8 + 0.04, min(1.0, arena_style.w * (1.0 + grade_rim_boost)));
			}
//LOW_LIP}
		}
	}
//IC2_HAZE
	// Arenas take only a faint tint: at full strength the two light bands paint
	// a disc over half the screen.
	color += fx_lights_total(v_wpos, n) * 0.18 * (base + 0.1);
	if (water_on > 0.5 && IC2_DRY n.y > 0.9 && v_wpos.y < 0.05) {
		color = water_over(color, v_wpos.xz);
	}
	float ink = step(dot(color, vec3(0.299, 0.587, 0.114)), 0.12);
	ALBEDO = GRADE_VIEW(mix(color, vec3(ink), fx_ink_invert));
}
"""

const OUTLINE_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_front;

global uniform float fx_ink_invert;
global uniform vec4 anime_outline_color;
#include "res://grade.gdshaderinc"
uniform float width_px = 3.0; // at 1080p
uniform float piece_gone[64];
uniform vec4 ic_ink_col : source_color = vec4(0.043, 0.039, 0.047, 1.0);
//OCCLUDE_UNIFORM

void vertex() {
	// Batched pieces carry the direction from their own centre, so hard-edged
	// boxes get a closed hull; single meshes fall back to the object centre.
	vec3 dir = UV2.y > 0.5 ? vec3(UV, UV2.x) : normalize(VERTEX);
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 view_dir = normalize(mat3(MODELVIEW_MATRIX) * dir);
	float per_px = max(-view_pos.z, 0.1) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * 1080.0);
	view_pos.xyz += view_dir * per_px * width_px * (1.0 + 0.6 * grade_strength);
	// Baked paint (shadows, patterns) is flat decal geometry: no hull.
	bool gone = piece_gone[clamp(int(UV2.y - 0.5), 0, 63)] > 0.5;
	POSITION = COLOR.a < 0.9 || gone ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * view_pos;
}

void fragment() {
//OCCLUDE_FRAG
	ALBEDO = GRADE_VIEW(mix(IC_EDGE_INK, vec3(1.0), fx_ink_invert));
}
"""

static var _cel: Shader = null
static var _outline: Shader = null
static var _materials: Dictionary = {}
static var _inks: Dictionary = {}
static var outlines_on: bool = true
static var sketch_on: bool = false
static var floor_on: bool = true
static var occlude_on: bool = true
static var ink_comic_on: bool = false
static var ink_v2_on: bool = false
static var low_on: bool = false

# The tier decides: LOW draws no ink hull over the arena at all (a second pass over the
# whole merged mesh), the other tiers keep it.
static func _cel_code() -> String:
	return _tier_code(CEL_CODE).replace("//FX_LIGHT_GLSL", FxRigScript.LIGHT_GLSL).replace("//FLOOR_GLSL", FLOOR_GLSL if floor_on else "").replace("FLOOR_ON", "true" if floor_on else "false").replace("//OCCLUDE_UNIFORM", OCCLUDE_UNIFORM if occlude_on else "").replace("//OCCLUDE_FRAG", OCCLUDE_FRAG.replace("OCC_NORMAL_TEST", "abs(n.y) < 0.7") if occlude_on else "").replace("//SKETCH_GLSL", SKETCH_GLSL if sketch_on else "").replace("IC2_DRY", "ic2_depth.y <= 0.0 &&" if ink_v2_on else "").replace("//IC2_HAZE", IC2_HAZE if ink_v2_on else "").replace("//IC2_EDGE_LIGHT", "\t\t\tcolor = mix(color, ic2_pale_col, ic2_pale);" if ink_v2_on else "").replace("//IC_GLSL", IC2_GLSL if ink_v2_on else (IC_GLSL if ink_comic_on else "")).replace("IC_EDGE_INK", _edge_ink()).replace("IC_EDGE_W", "(arena_style.y * ic2_edge.x * (1.0 + ic2_edge.y * sin(along * 2.3 + sin(along * 5.1))))" if ink_v2_on else "arena_style.y")

static func _edge_ink() -> String:
	return "ic_ink_col.rgb" if ink_comic_on or ink_v2_on else "anime_outline_color.rgb"

static func _outline_code() -> String:
	return OUTLINE_CODE.replace("IC_EDGE_INK", _edge_ink()).replace("//OCCLUDE_UNIFORM", OCCLUDE_UNIFORM if occlude_on else "").replace("//OCCLUDE_FRAG", OCCLUDE_FRAG.replace("OCC_NORMAL_TEST", "true") if occlude_on else "")

# Everything from "//<tag>{" to "//<tag>}" replaced by `with`.
static func _swap(code: String, tag: String, with: String) -> String:
	var parts: PackedStringArray = code.split("//%s{" % tag)
	var out: String = parts[0]
	for i in range(1, parts.size()):
		out += (with if i == 1 else "") + parts[i].get_slice("//%s}" % tag, 1)
	return out

static func _tier_code(code: String) -> String:
	if not low_on:
		return code
	code = _swap(_swap(code, "LOW_FRAG", LOW_FRAG), "LOW_LIP", "")
	code = code.replace("//LOW_VARY", LOW_VARY + LOW_GRADE).replace("//LOW_VERT", LOW_VERT)
	return code.replace("ALBEDO = GRADE_VIEW(", "ALBEDO = low_grade_view(").replace("vec3(ink), fx_ink_invert));", "vec3(ink), fx_ink_invert), FRAGCOORD.xy / VIEWPORT_SIZE);")

# The LOW tier's shader: recompiled once when it flips.
static func set_low(on: bool) -> void:
	if low_on == on:
		return
	low_on = on
	if _cel != null:
		ShaderSwap.write(_cel, _cel_code())

static func set_occlude(on: bool) -> void:
	if occlude_on == on:
		return
	occlude_on = on
	if _cel != null:
		ShaderSwap.write(_cel, _cel_code())
		ShaderSwap.write(_outline, _outline_code())

# Where the player is on screen this frame, pushed to every region's material and its ink pass. radius 0 = off.
static func set_occlude_focus(uv: Vector2, depth: float, radius: float, max_alpha: float) -> void:
	if not occlude_on:
		return
	var v := Vector4(uv.x, uv.y, depth, radius)
	for mat in _materials.values():
		(mat as ShaderMaterial).set_shader_parameter("occ_focus", v)
		(mat as ShaderMaterial).set_shader_parameter("occ_max", max_alpha)
	for ink in _inks.values():
		(ink as ShaderMaterial).set_shader_parameter("occ_focus", v)
		(ink as ShaderMaterial).set_shader_parameter("occ_max", max_alpha)

static func set_floor(on: bool) -> void:
	if floor_on == on:
		return
	floor_on = on
	if _cel != null:
		ShaderSwap.write(_cel, _cel_code())

# The ink sketch switch: recompiles the shared arena shader once when it flips (no cost per frame, none while off).
static func set_sketch(on: bool) -> void:
	if sketch_on == on:
		return
	sketch_on = on
	if _cel != null:
		ShaderSwap.write(_cel, _cel_code())

# The Ink Comic switch: recompiles the shared arena shader and its ink hull once when it flips.
static func set_ink_comic(on: bool, v2: bool = false) -> void:
	if ink_comic_on == on and ink_v2_on == v2:
		return
	ink_comic_on = on
	ink_v2_on = v2
	if _cel != null:
		ShaderSwap.write(_cel, _cel_code())
		ShaderSwap.write(_outline, _outline_code())

# Ink Comic values for one region's material and its hull (only read while the preset is compiled in).
static func set_ink_comic_values(region: int, values: Dictionary) -> void:
	var mat: ShaderMaterial = material(region)
	for key in values:
		mat.set_shader_parameter(key, values[key])
	if values.has("ic_ink_col"):
		(_inks[region] as ShaderMaterial).set_shader_parameter("ic_ink_col", values["ic_ink_col"])

static func set_outlines(on: bool) -> void:
	outlines_on = on
	for region in _materials:
		(_materials[region] as ShaderMaterial).next_pass = _inks[region] if on else null

# The one shared material of a region.
static func material(region: int) -> ShaderMaterial:
	if not _materials.has(region):
		if _cel == null:
			_cel = Shader.new()
			_cel.code = _cel_code()
			_outline = Shader.new()
			_outline.code = _outline_code()
		var mat := ShaderMaterial.new()
		mat.shader = _cel
		mat.resource_name = "ArenaCel_%d" % region
		var ink := ShaderMaterial.new()
		ink.shader = _outline
		mat.next_pass = ink if outlines_on else null
		_inks[region] = ink
		_materials[region] = mat
	return _materials[region]

# Colour a source mesh had before it moved onto the shared material, linear.
static func tint_of(mi: MeshInstance3D) -> Color:
	if mi.has_meta("arena_tint"):
		return mi.get_meta("arena_tint")
	var mat: Material = mi.material_override
	if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mat = mi.get_active_material(0)
	if mat is BaseMaterial3D:
		var base := mat as BaseMaterial3D
		var c: Color = base.emission if base.emission_enabled else base.albedo_color
		return c.srgb_to_linear()
	return Color(0.62, 0.6, 0.57).srgb_to_linear()

# Merges the collected records into one world-space mesh, one record per call so
# a bake can be spread over frames. The source meshes keep existing (physics,
# destruction and tests read them); the caller hides them.
class Merger extends RefCounted:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array() # x outline direction z, y 1 + smashable piece id
	var idx := PackedInt32Array()
	var edges := PackedFloat32Array()

	func add(rec: Dictionary) -> void:
		var mesh: Mesh = rec["mesh"]
		var xf: Transform3D = rec["xf"]
		var nrm_basis: Basis = xf.basis.inverse().transposed()
		var tint: Color = rec["tint"]
		var centre: Vector3 = xf * mesh.get_aabb().get_center()
		var tag: float = 1.0 + float(rec["piece"])
		for s in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var first: int = verts.size()
			for k in range(v.size()):
				var p: Vector3 = xf * v[k]
				var out: Vector3 = (p - centre).normalized()
				verts.append(p)
				norms.append((nrm_basis * n[k]).normalized() if k < n.size() else out)
				# Painted contact shading: stone darkens toward the ground.
				var ao: float = 1.0 if rec["no_ao"] else lerpf(0.68, 1.0, clampf(p.y / 4.0, 0.0, 1.0))
				cols.append(Color(tint.r * ao, tint.g * ao, tint.b * ao, 1.0))
				uvs.append(Vector2(out.x, out.y))
				uv2s.append(Vector2(out.z, tag))
				edges.append_array(_face_coords(mesh, xf, v[k], n[k] if k < n.size() else Vector3.ZERO))
			if i.is_empty():
				for k in range(v.size()):
					idx.append(first + k)
			else:
				for k in i:
					idx.append(first + k)

	func finish(paint: RefCounted = null) -> ArrayMesh:
		if paint != null:
			var first_paint: int = verts.size()
			verts.append_array(paint.verts)
			norms.append_array(paint.norms)
			cols.append_array(paint.cols)
			for k in range(paint.verts.size()):
				uvs.append(Vector2.ZERO)
				uv2s.append(Vector2(0.0, 1.0 + float(paint.ids[k])))
			var blank := PackedFloat32Array()
			blank.resize(paint.verts.size() * 4)
			edges.append_array(blank)
			for k in paint.idx:
				idx.append(first_paint + k)
		if verts.is_empty():
			return null
		var data: Array = []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = verts
		data[Mesh.ARRAY_NORMAL] = norms
		data[Mesh.ARRAY_COLOR] = cols
		data[Mesh.ARRAY_TEX_UV] = uvs
		data[Mesh.ARRAY_TEX_UV2] = uv2s
		data[Mesh.ARRAY_INDEX] = idx
		data[Mesh.ARRAY_CUSTOM0] = edges
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return mesh

	# Where a box vertex sits on its face, and that face's size, in metres. Zero
	# for anything that is not a flat box face: that switches edge ink off.
	static func _face_coords(mesh: Mesh, xf: Transform3D, v: Vector3, n: Vector3) -> PackedFloat32Array:
		var k: int = n.abs().max_axis_index()
		if not (mesh is BoxMesh) or absf(n[k]) < 0.999:
			return PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var u: int = (k + 1) % 3
		var w: int = (k + 2) % 3
		var box: AABB = mesh.get_aabb()
		var su: float = xf.basis[u].length()
		var sw: float = xf.basis[w].length()
		return PackedFloat32Array([(v[u] - box.position[u]) * su, (v[w] - box.position[w]) * sw, box.size[u] * su, box.size[w] * sw])

# Water drawn into the floor, on every region's material.
static func set_water(param: StringName, value: Variant) -> void:
	for region in range(3):
		material(region).set_shader_parameter(param, value)

static func make_batch_node(node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.top_level = true
	return mi
