shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
// The drawn face of the TARGET tier's own head (tools/roster/head_varkhen.py). Features in UV2.x: 9 / 10 eyeball at his right / left, 11 / 12 upper lash
// left / right, 13 the sheet: one thin skin over the whole front of the face on which brows, lines, mouth and shadow shapes are drawn, in centimetres of the
// head's own frame (x his left, y up from the line of the eyes). What an expression changes comes in v[] (target_face.gd PARAMS), left and right apart.
//FX_LIGHT_GLSL
global uniform vec3 anime_key_dir;
global uniform vec4 npr_strive;
instance uniform vec4 hit_flash : instance_index(3);
instance uniform float fpp_near : instance_index(8) = 0.0;
instance uniform vec4 fighter_key : instance_index(11) = vec4(0.0);
uniform float v[50];
uniform float lid_top[8];              // the eye opening of this head: y (cm) at 8 places from lid_x.x to lid_x.y outward
uniform float lid_low[8];
uniform vec2 lid_x = vec2(1.6, 5.0);
uniform vec4 iris_col : source_color = vec4(0.8, 0.2, 0.08, 1.0);
uniform vec4 iris_dark : source_color = vec4(0.2, 0.03, 0.02, 1.0);
uniform vec4 ball_white : source_color = vec4(0.9, 0.86, 0.8, 1.0);
uniform vec4 skin : source_color = vec4(0.8, 0.64, 0.56, 1.0);
uniform vec4 ink : source_color = vec4(0.05, 0.03, 0.03, 1.0);
uniform float eye_glow = 0.5;
uniform float lines = 1.0;             // thickness of all lines
uniform float line_far = 0.075;        // cm of face per pixel at which the fine lines are gone
uniform float shadow_shapes = 1.0;
// the look's own light on skin, the same numbers the body's shader gets
uniform vec4 ic_skin_tint : source_color = vec4(1.0);
uniform vec4 ic2_tone = vec4(0.62, 0.52, 0.42, 0.22);
uniform vec4 ic2_earth : source_color = vec4(0.82, 0.72, 0.58, 1.0);
uniform float ic2_front = 1.1;
uniform vec4 tg_key : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform vec4 tg_shade : source_color = vec4(0.62, 0.40, 0.46, 1.0);
uniform vec4 tg_light = vec4(1.25, 2.0, 0.34, 0.0);
uniform vec3 face_left = vec3(1.0, 0.0, 0.0);  // the head's own axes in the world: one light side and one angle of view for the whole face
uniform vec3 face_up = vec3(0.0, 1.0, 0.0);
uniform float skin_shade = 1.45;       // his skin's shadow stays skin (the same factor stands in the body's shader)
uniform vec4 bleed = vec4(0.0);        // gore.gd: how much from the nose, the mouth, his left brow, his right one
uniform vec3 blood = vec3(0.40, 0.006, 0.022);
varying float v_feat;
varying float v_up;

const float MOUTH_Y = -6.88;

float cov(float d, float px) { // 1 inside, one soft pixel
	return clamp(d / px + 0.5, 0.0, 1.0);
}
float pair(int i, float x) { // left for x > 0, right for x < 0, a soft change over the middle
	return mix(v[i + 1], v[i], smoothstep(-0.35, 0.35, x));
}
float hash1(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}
// One pen stroke from a to b, bent through c: thin start, belly, thin end, sometimes a small break where the pen left the paper.
float stroke(vec2 p, vec2 a, vec2 c, vec2 b, float w, float head, float tail, float seed, float px) {
	vec2 lo = min(min(a, b), c) - vec2(w + px * 2.0);
	vec2 hi = max(max(a, b), c) + vec2(w + px * 2.0);
	if (w <= 0.0 || p.x < lo.x || p.y < lo.y || p.x > hi.x || p.y > hi.y) {
		return 0.0;
	}
	float best = 99.0;
	float at = 0.0;
	vec2 from = a;
	for (int i = 1; i <= 7; i++) {
		float t = float(i) / 7.0;
		vec2 to = mix(mix(a, c, t), mix(c, b, t), t);
		vec2 d = to - from;
		float k = clamp(dot(p - from, d) / max(dot(d, d), 0.000001), 0.0, 1.0);
		float l = length(p - from - d * k);
		if (l < best) {
			best = l;
			at = (float(i) - 1.0 + k) / 7.0;
		}
		from = to;
	}
	float half_w = w * 0.5 * mix(head, 1.0, smoothstep(0.0, 0.35, at)) * mix(1.0, tail, smoothstep(0.55, 1.0, at));
	if (seed > 0.0) {
		half_w *= smoothstep(0.008, 0.03, abs(at - 0.25 - 0.5 * hash1(seed)));
	}
	return cov(half_w - best, px) * step(px * 0.12, half_w + 0.0001);
}
float lid_at(bool top, float ax) {
	float t = clamp((ax - lid_x.x) / (lid_x.y - lid_x.x), 0.0, 1.0) * 7.0;
	int i = int(min(t, 6.0));
	return top ? mix(lid_top[i], lid_top[i + 1], t - float(i)) : mix(lid_low[i], lid_low[i + 1], t - float(i));
}

// How open an eye is at a place of it: 0 the lower lid, 1 the drawn upper one. Slant: + = the inner end is pulled down (anger), - = the outer (grief).
float upper_lid(int side, float px_out) {
	return clamp(v[8 + side] + v[10 + side] * clamp(px_out / 1.8, -1.0, 1.0), 0.0, 1.35);
}

void vertex() {
	v_feat = UV2.x;
	v_up = UV2.y;
	if (v_feat > 12.5 && v[46] > 0.5) { // the drawn sheet lies clear of the corners of the real eyes under it
		VERTEX += (vec4(normalize(cross(face_left, face_up)), 0.0) * MODEL_MATRIX).xyz * 0.003;
	}
	if (v_feat > 8.5 && v_feat < 10.5 && v[46] > 0.5) {
		// A comic eye is one drawing on the face: it lies over the lids, not behind them. Straight ahead, or the curved ball would spread it.
		VERTEX += (vec4(normalize(cross(face_left, face_up)), 0.0) * MODEL_MATRIX).xyz * 0.007;
	}
	if (v_feat > 10.5 && v_feat < 12.5) {
		int side = v_feat < 11.5 ? 0 : 1;
		VERTEX.y -= UV2.y * (1.0 - min(upper_lid(side, mix(-1.9, 2.1, UV.x)), 1.22)) * 0.95;
		if (v[46] > 0.5) {
			VERTEX -= (vec4(normalize(cross(face_left, face_up)), 0.0) * MODEL_MATRIX).xyz * 0.05; // a comic face has no lashes
		}
	}
}

// ---- comic faces: a few simple shapes over the same head ---------------------------------------------------------------------------------
vec4 comic(vec2 p, float px, int kind) {
	vec2 e = vec2(abs(p.x) - 3.0, p.y - 0.1);
	vec2 q = vec2(abs(p.x), p.y);
	float line = 0.0;
	float white = 0.0;
	if (kind == 1) { // two dots, a small flat mouth
		line = cov(0.60 - length(e * vec2(1.15, 0.80)), px);
		line = max(line, stroke(p, vec2(-0.7, -6.7), vec2(0.0, -6.45), vec2(0.7, -6.8), 0.16, 0.8, 0.8, 0.0, px));
		line = max(line, stroke(q, vec2(1.9, 2.5), vec2(2.8, 3.0), vec2(3.9, 2.8), 0.20, 0.7, 0.5, 0.0, px));
	} else if (kind == 2) { // the blank stare
		float r = length(e * vec2(0.86, 1.0));
		white = cov(0.90 - r, px);
		line = max(cov(0.08 - abs(r - 0.90), px), cov(0.13 - r, px));
		vec2 m = vec2(p.x, p.y + 7.0);
		line = max(line, cov(0.08 - abs(length(m * vec2(1.0, 0.8)) - 0.42), px));
		line = max(line, stroke(q, vec2(1.7, 3.0), vec2(2.8, 3.6), vec2(4.2, 3.2), 0.17, 0.7, 0.5, 0.0, px));
	} else { // the huge shout: eyes shut to two arrows
		line = max(stroke(q, vec2(4.6, 1.1), vec2(3.2, 0.7), vec2(1.7, 0.1), 0.26, 0.8, 0.8, 0.0, px), stroke(q, vec2(4.6, -0.95), vec2(3.2, -0.45), vec2(1.7, 0.1), 0.26, 0.8, 0.8, 0.0, px));
		line = max(line, stroke(q, vec2(1.2, 1.7), vec2(2.8, 2.6), vec2(4.8, 3.2), 0.42, 0.9, 0.3, 0.0, px));
	}
	return vec4(mix(vec3(0.96, 0.93, 0.88), ink.rgb, line), max(line, white));
}

vec3 eyeball(vec2 p, int side, float up, float px, vec3 lid_col) {
	float s = side == 0 ? 1.0 : -1.0;
	if (v[46] > 0.5) {
		vec4 k = comic(vec2(s * (p.x + 3.3), p.y + 0.03), px, int(v[46] + 0.5));
		return mix(lid_col, k.rgb, k.a);
	}
	float hi = upper_lid(side, p.x);
	float lo = v[12 + side] * 0.42 * (1.0 - 0.25 * p.x * p.x / 3.2);
	float fu = max(fwidth(up), 0.0005);
	float r0 = 0.47 * v[26];
	vec2 centre = vec2(0.02, 0.05) + vec2(v[28] * s, v[29]) * vec2(0.62, 0.26);
	centre.y -= (1.0 - clamp(hi, 0.0, 1.0)) * 0.16;
	vec2 q = p - centre;
	float r = length(q);
	vec3 c = ball_white.rgb;
	c = mix(c, c * vec3(0.52, 0.45, 0.50), cov(up - min(hi, 1.0) + 0.24, fu));           // the shadow of the heavy lid
	vec3 ic = mix(iris_col.rgb, iris_dark.rgb, cov(q.y - r0 * 0.05, px));                  // dark above, burning below
	ic = mix(ic, ink.rgb, max(cov(r - r0 * 0.80, px), cov(r0 * 0.36 * v[27] - r, px)));
	ic *= 1.0 + eye_glow * v[49] * step(0.08, ic.r - ic.b);
	c = mix(c, ic, cov(r0 - r, px));
	vec2 h = (q - vec2(-s * r0 * 0.42, r0 * 0.40)) / vec2(0.13, 0.085);                    // one sharp spark
	h.x += h.y * 0.5 * s;
	c = mix(c, vec3(1.35), cov(1.0 - abs(h.x) - abs(h.y), px / 0.10));
	// lids that come down or up are skin with an inked edge
	float shut = max(cov(up - hi, fu) * step(hi, 0.985), cov(lo - up, fu) * step(0.02, lo));
	c = mix(c, lid_col, shut);
	c = mix(c, ink.rgb, cov(0.085 * lines - abs(up - hi - 0.05), fu) * step(hi, 0.985));
	c = mix(c, ink.rgb, cov(0.045 * lines - abs(up - lo), fu) * step(0.02, lo));
	return c;
}

// ---- the mouth -------------------------------------------------------------------------------------------------------------------------------
// Two lines between two corners that go where they like. rgb + coverage.
vec4 mouth(vec2 p, float px, float fine) {
	float w = 2.12 * v[36];
	float xl = v[37] + w + v[16];
	float xr = v[37] - w - v[17];
	float u = (p.x - (xl + xr) * 0.5) / max((xl - xr) * 0.5, 0.1);
	float au = abs(u);
	if (au > 1.25) {
		return vec4(0.0);
	}
	float uu = min(au, 1.0);
	float y = p.y - MOUTH_Y;
	float open = v[30];
	float mid = mix(v[15], v[14], clamp(u * 0.5 + 0.5, 0.0, 1.0)) * pow(uu, 1.7) + 0.07 * (1.0 - uu * uu) - 0.10 * (1.0 - smoothstep(0.0, 0.16, au)) * step(open, 0.4);
	float sneer = pair(20, p.x) * (1.0 - smoothstep(0.45, 1.0, uu)) * smoothstep(0.0, 0.5, uu);
	float hi = mid + open * v[31] * pow(1.0 - uu * uu, 0.48) + sneer * 0.42 * step(0.05, open);
	float lo = mid - open * (1.0 - v[31]) * pow(max(1.0 - pow(uu, 2.5), 0.0), 0.72);
	float in_x = step(au, 1.0);
	float gap = hi - lo;
	vec3 c = vec3(0.045, 0.010, 0.016);
	float hole = cov(hi - y, px) * cov(y - lo, px) * in_x * step(0.05, open);
	if (hole > 0.0) {
		// tongue, low in the dark, with its groove
		vec2 t = vec2(u * 1.55 - 0.05, (y - lo - gap * 0.10) / max(gap * 0.62 * v[35], 0.01));
		float tongue = step(0.02, v[35]) * cov(1.0 - dot(t, t), 0.10);
		c = mix(c, vec3(0.42, 0.085, 0.085) * (0.62 + 0.38 * step(0.45, 1.0 - length(t - vec2(0.05, -0.1)))), tongue);
		c = mix(c, vec3(0.16, 0.02, 0.03), tongue * cov(0.035 - abs(t.x), 0.05) * fine);
		vec3 bone = vec3(0.86, 0.80, 0.70);
		float bite = mid + open * (v[31] - 0.5) * 0.7;
		float canine = 0.10 * (1.0 - smoothstep(0.0, 0.12, abs(uu - 0.50)));
		float place = u * 8.5;
		float cell = abs(fract(place) - 0.5);
		// the upper row hangs from the lip, the lower one stands on it; clenched they meet
		float hang = mix(min(0.66 * v[32] + canine * v[32], gap * 0.44), hi - bite, v[34]) * (1.0 - 0.30 * uu * uu);
		float stand = mix(min(0.52 * v[33] + canine * 0.4 * v[33], gap * 0.36), bite - lo, v[34]) * (1.0 - 0.35 * uu * uu);
		float edge = 0.035 * (1.0 - v[34]) * (1.0 - smoothstep(0.28, 0.5, cell)) - 0.03 * (1.0 - v[34]);
		float up_t = cov(y - (hi - hang) + edge, px) * step(0.03, v[32]) * step(uu, 0.93);
		float low_t = cov(lo + stand + edge - y, px) * step(0.03, v[33]) * step(uu, 0.88);
		float ridge = cov(cell - 0.452, 0.03) * mix(0.5, 1.0, fine);
		vec3 up_c = mix(bone, bone * vec3(0.52, 0.44, 0.45), cov(y - (hi - hang * 0.42), px));
		up_c = mix(up_c, ink.rgb, ridge * (0.55 + 0.45 * v[34]) * step(y, hi - hang * (0.55 - 0.55 * v[34])));
		vec3 low_c = mix(bone * 0.80, bone * vec3(0.50, 0.43, 0.44), cov(lo + stand * 0.35 - y, px));
		low_c = mix(low_c, ink.rgb, ridge * (0.5 + 0.5 * v[34]) * step(lo + stand * (0.5 - 0.5 * v[34]), y));
		c = mix(c, low_c, low_t);
		c = mix(c, up_c, up_t);
		c = mix(c, ink.rgb, v[34] * cov(0.035 * lines - abs(y - bite), px) * step(uu, 0.93));
	}
	// the lines: hair-thin in the middle, heavy in the corners
	float heavy = smoothstep(0.45, 1.0, uu);
	float wide = lines * mix(0.055, 0.21, heavy) * in_x;
	float rest = 1.0 - (1.0 - smoothstep(0.02, 0.06, abs(u - 0.31))) * step(open, 0.05); // the pen lifts once along a closed mouth
	float line = cov(wide * rest - abs(y - hi), px);
	line = max(line, cov(lines * mix(0.035, 0.17, heavy) * in_x - abs(y - lo), px) * step(0.05, open));
	// the corners themselves: a short hook, down for a frown, up for a grin
	for (int s = 0; s < 2; s++) {
		vec2 at = vec2(s == 0 ? xl : xr, v[14 + s]);
		float d = s == 0 ? 1.0 : -1.0;
		float turn = clamp(v[14 + s] * 0.55 - 0.10, -0.32, 0.34);
		line = max(line, stroke(vec2(p.x, y), at - vec2(d * 0.10, 0.0), at + vec2(d * 0.12, turn * 0.3), at + vec2(d * 0.24, turn), 0.15 * lines, 1.0, 0.25, 0.0, px));
	}
	return vec4(mix(c, ink.rgb, line), max(line, hole));
}

// Blood runs from the nose over the lip, out of the corner of the mouth to the chin, out of a brow past the eye; wide at first, then a thread and a drop.
float runs(vec2 p, float px) {
	float red = 0.0;
	if (bleed.x > 0.0) {
		red = max(red, stroke(p, vec2(0.58, -4.30), vec2(0.95, -5.2), vec2(mix(0.8, 1.0, bleed.x), mix(-5.0, -6.75, bleed.x)), 0.62 * bleed.x, 1.0, 0.45, 0.0, px));
		red = max(red, stroke(p, vec2(-0.55, -4.32), vec2(-0.75, -4.9), vec2(-0.66, mix(-4.6, -5.9, bleed.x)), 0.40 * bleed.x, 1.0, 0.3, 0.0, px));
	}
	if (bleed.y > 0.0) {
		vec2 from = vec2(-2.12 * v[36] - v[17], MOUTH_Y + v[15]);
		red = max(red, stroke(p, from + vec2(0.25, 0.0), from + vec2(-0.45, -1.1), from + vec2(-0.10, mix(-0.9, -3.4, bleed.y)), 0.50 * bleed.y, 0.8, 0.5, 0.0, px));
		red = max(red, stroke(p, vec2(-0.9, MOUTH_Y - 0.10), vec2(0.1, MOUTH_Y - 0.32), vec2(1.1, MOUTH_Y - 0.08), 0.34 * bleed.y, 0.5, 0.4, 0.0, px)); // the split lip
	}
	for (int i = 0; i < 2; i++) {
		float much = i == 0 ? bleed.z : bleed.w;
		if (much > 0.0) {
			vec2 q = vec2(i == 0 ? p.x : -p.x, p.y);
			red = max(red, stroke(q, vec2(3.1, 2.75), vec2(4.0, 3.0), vec2(4.9, 2.55), 0.62 * much, 0.4, 0.5, 0.0, px)); // the cut in the brow
			red = max(red, stroke(q, vec2(4.6, 2.7), vec2(5.7, 0.9), vec2(5.35, mix(1.2, -4.4, much)), 0.66 * much, 0.9, 0.35, 0.0, px));
			red = max(red, stroke(q, vec2(3.7, 2.6), vec2(3.5, 1.9), vec2(3.65, mix(2.3, 0.7, much)), 0.36 * much, 0.9, 0.3, 0.0, px));
		}
	}
	return red;
}

// ---- everything on the sheet ------------------------------------------------------------------------------------------------------------------
void sheet(vec2 p, float px, float lit_side, float view_side, float view_low, inout float shade, out vec4 drawn) {
	float ax = abs(p.x);
	float s = p.x > 0.0 ? 1.0 : -1.0;
	int side = p.x > 0.0 ? 0 : 1;
	vec2 q = vec2(ax, p.y);
	float fine = (1.0 - smoothstep(line_far * 0.45, line_far, px)) * min(lines, 1.0);
	float ln = lines * fine;
	float dark = 0.0;
	drawn = vec4(ink.rgb, 0.0);

	// Shadow shapes. The hair throws its points on the forehead; the more he is lost to it, the lower they reach.
	float depth = v[41];
	float base_y = mix(4.5, -0.2, depth);
	float points = 0.0;
	points = max(points, 1.0 - abs(p.x + 4.4) / 0.95);
	points = max(points, (1.0 - abs(p.x + 2.0 + (4.0 - p.y) * 0.10) / 0.80) * 1.25);
	points = max(points, (1.0 - abs(p.x + 0.2) / 0.60) * 0.7);
	points = max(points, (1.0 - abs(p.x - 1.8 - (4.0 - p.y) * 0.14) / 0.95) * 1.5);
	points = max(points, 1.0 - abs(p.x - 4.1) / 1.0);
	float fringe = cov(p.y - (base_y - mix(1.9, 0.8, depth) * points), px);
	float cheekbone = cov(p.y - (0.4 - 1.55 * smoothstep(1.0, 4.6, ax)), px) * step(1.0, ax) * step(0.55, depth);
	dark = max(dark, max(fringe, cheekbone));
	// the hollow under the brow, the side of the nose that has no light, under the nose, under the lip
	float brow_mid = mix(0.62 + v[0 + side], 2.35 + v[2 + side], smoothstep(1.0, 5.6, ax));
	float in_eye = step(lid_x.x - 0.45, ax) * step(ax, lid_x.y + 0.45);
	float hollow = cov(brow_mid + 0.1 - p.y, px) * cov(p.y - lid_at(true, ax) + 0.25, px) * in_eye * cov(5.3 - ax - max(p.y - 1.1, 0.0) * 0.5, px);
	dark = max(dark, hollow);
	float away = p.x * -lit_side;                                                        // > 0 on the side without light
	float wing = 0.24 + 0.66 * (1.0 - smoothstep(-3.6, -1.4, p.y));
	float nose = cov(away - mix(0.22, 0.10, smoothstep(-3.0, 0.0, p.y)), px) * cov(wing + 0.35 * abs(view_side) - away, px) * cov(p.y + 4.05, px) * cov(-0.9 - p.y + away * 0.8 + 1.6 * depth, px);
	dark = max(dark, nose);
	float under = cov(-3.98 - 0.10 * ax - p.y, px) * cov(p.y + mix(4.55, 4.95, view_low) + ax * 0.42, px) * cov(1.05 - ax, px);
	dark = max(dark, under);
	float jaw = v[30] * (1.0 - v[31]);
	float lip = cov(MOUTH_Y - jaw - 0.62 - 0.12 * ax * ax - p.y, px) * cov(p.y - MOUTH_Y + jaw + 1.02, px) * cov(1.15 - ax, px);
	dark = max(dark, lip);
	// seen from the side the plane of the cheek breaks along one line, seen from below the jaw goes dark
	float cheek_line = 5.2 - 0.30 * (p.y + 2.0) - 0.05 * (p.y + 2.0) * (p.y + 2.0);
	dark = max(dark, cov(away - cheek_line + 1.5 * smoothstep(0.35, 0.9, abs(view_side)), px) * cov(-0.6 - p.y, px));
	dark = max(dark, view_low * cov(-9.15 + 0.35 * ax - p.y, px));
	shade = mix(shade, 1.0, dark * shadow_shapes);
	// the light keeps the ridge and the tip of the nose
	float ridge = cov(0.36 - abs(p.x - lit_side * 0.20) - 0.10 * smoothstep(-1.0, 1.2, p.y), px) * cov(p.y + 3.55, px) * cov(1.0 - p.y, px);
	shade *= 1.0 - ridge * shadow_shapes * (1.0 - 0.7 * step(0.8, depth));

	// the old cut: a pale raised edge, a thin line on the side the light does not reach
	float pale = 0.0;
	float line = 0.0;
	if (p.x < -2.0) {
		float a = stroke(p, vec2(-2.55, 4.0), vec2(-3.30, 2.55), vec2(-4.0, 1.35), 0.34, 0.4, 0.6, 0.0, px);
		float b = stroke(p, vec2(-4.75, -0.75), vec2(-4.75, -2.3), vec2(-3.55, -4.15), 0.34, 0.6, 0.3, 0.0, px);
		pale = max(a, b);
		line = max(stroke(p, vec2(-2.60, 4.0), vec2(-3.36, 2.55), vec2(-4.06, 1.35), 0.085 * lines, 0.3, 0.6, 3.0, px), stroke(p, vec2(-4.81, -0.75), vec2(-4.81, -2.3), vec2(-3.60, -4.15), 0.085 * lines, 0.6, 0.2, 5.0, px));
	}

	// brows: a wedge with torn upper edge; the right one keeps the gap the cut left
	float t = clamp((ax - 0.95) / 5.0, 0.0, 1.0);
	float by = mix(0.92 + v[0 + side], 2.34 + v[2 + side], t) + (0.34 + v[4 + side]) * 4.0 * t * (1.0 - t);
	float thick = v[6 + side] * mix(0.34, 0.43, smoothstep(0.0, 0.18, t)) * mix(1.0, 0.10, smoothstep(0.30, 1.0, t));
	float place = ax * 2.3 + (p.y - by) * 1.1;
	float hairs = v[6 + side] * fine * ((abs(fract(place) - 0.5) * 2.0 - 0.5) * 0.10 * hash1(floor(place)) + (abs(fract(place * 2.7 + 0.3) - 0.5) - 0.25) * 0.05);
	float brow = cov(thick + hairs - (p.y - by), px) * cov(thick * 0.86 - (by - p.y), px) * cov(ax - 0.92 - (p.y - by) * 0.35, px) * cov(5.95 - ax, px);
	if (p.x < 0.0) {
		brow *= cov(abs(ax - 3.72 + (p.y - 1.8) * 0.45) - 0.17, px);
	}
	line = max(line, brow);

	// eyes: the fold over the lid, two short creases under it, bags when he is worn out
	float px_out = ax - 3.3;
	float open_here = clamp(upper_lid(side, px_out), 0.0, 1.25);
	float fold_y = mix(lid_at(false, ax), lid_at(true, ax), open_here) + 0.30 + 0.12 * sin(clamp((ax - 1.6) / 3.4, 0.0, 1.0) * PI);
	line = max(line, cov(0.036 * ln * smoothstep(1.8, 2.6, ax) * (1.0 - smoothstep(4.6, 5.5, ax)) * smoothstep(0.02, 0.06, abs(ax - 2.95)) - abs(p.y - fold_y), px) * step(1.9, ax) * step(ax, 5.4));
	// the lower lid: a thin edge that thickens outward, and leaves the paper once
	float low_y = lid_at(false, ax) - 0.035;
	line = max(line, cov((0.030 + 0.055 * smoothstep(2.6, 4.8, ax)) * lines * smoothstep(0.02, 0.09, abs(ax - 2.55)) - abs(p.y - low_y), px) * step(lid_x.x + 0.15, ax) * step(ax, lid_x.y + 0.05));
	float e_line = v[24 + side];
	float bag = v[44];
	line = max(line, stroke(q, vec2(1.75, -0.92), vec2(2.7, -1.42 - 0.10 * bag), vec2(3.9, -1.30), 0.072 * ln * max(e_line, bag), 0.2, 0.15, 7.0 + s, px));
	line = max(line, stroke(q, vec2(2.0, -1.38), vec2(2.8, -1.86 - 0.18 * bag), vec2(3.6, -1.74), 0.052 * ln * max(e_line - 0.35, bag), 0.2, 0.1, 9.0 + s, px));
	float laugh = smoothstep(0.35, 1.0, v[18 + side]); // crow's feet of a real grin
	line = max(line, stroke(q, vec2(5.35, 0.10), vec2(5.75, -0.05), vec2(6.0, -0.40), 0.060 * ln * laugh, 0.6, 0.1, 0.0, px));
	line = max(line, stroke(q, vec2(5.30, 0.35), vec2(5.75, 0.45), vec2(6.05, 0.35), 0.055 * ln * laugh, 0.6, 0.1, 0.0, px));

	// between the brows, on the forehead
	float fr = v[38];
	float in_y = 0.55 + v[0 + side] * 0.6;
	line = max(line, stroke(q, vec2(0.52, in_y), vec2(0.66, in_y + 0.75), vec2(0.40, in_y + 1.55), 0.105 * ln * fr, 0.25, 0.2, 0.0, px));
	line = max(line, stroke(q, vec2(0.98, in_y + 0.75), vec2(1.10, in_y + 1.35), vec2(0.86, in_y + 2.0), 0.070 * ln * smoothstep(0.55, 1.2, fr), 0.2, 0.2, 13.0, px));
	line = max(line, stroke(p, vec2(-0.16, in_y - 0.15), vec2(-0.05, in_y + 0.4), vec2(-0.20, in_y + 0.95), 0.06 * ln * smoothstep(0.8, 1.4, fr), 0.2, 0.2, 0.0, px));
	line = max(line, stroke(p, vec2(-2.7, 4.05), vec2(-0.6, 4.65), vec2(2.4, 4.20), 0.060 * ln * v[40], 0.15, 0.15, 17.0, px));
	line = max(line, stroke(p, vec2(-1.9, 4.95), vec2(0.4, 5.45), vec2(2.7, 5.05), 0.050 * ln * v[40], 0.15, 0.15, 19.0, px));

	// the nose: one side of the ridge, the wings, the nostrils; wrinkled when he bares his teeth
	line = max(line, stroke(vec2(p.x * -lit_side, p.y), vec2(0.62, 0.40), vec2(0.40, -1.1), vec2(0.66, -2.35), 0.055 * ln, 0.9, 0.1, 21.0, px));
	line = max(line, stroke(q, vec2(1.02, -3.30), vec2(1.36, -3.72), vec2(1.02, -4.22), 0.085 * ln, 0.1, 0.5, 0.0, px));
	line = max(line, stroke(q, vec2(0.36, -4.34), vec2(0.62, -4.16), vec2(0.98, -4.30), 0.165 * lines * mix(0.7, 1.0, fine), 0.35, 0.5, 0.0, px));
	line = max(line, stroke(p, vec2(-0.24, -4.42), vec2(0.0, -4.54), vec2(0.26, -4.42), 0.06 * ln, 0.2, 0.2, 0.0, px));
	for (int i = 0; i < 3; i++) {
		float y0 = 0.15 - 0.55 * float(i);
		line = max(line, stroke(q, vec2(0.18 + 0.08 * float(i), y0 - 0.12), vec2(0.62, y0 + 0.14), vec2(1.02 + 0.12 * float(i), y0 - 0.22), 0.065 * ln * clamp(v[39] * 1.6 - 0.3 * float(i), 0.0, 1.2), 0.15, 0.2, 0.0, px));
	}

	// from the wing of the nose round the mouth, and the hollow of a lean cheek
	float cl = v[22 + side];
	vec2 corner = vec2(2.12 * v[36] + v[16 + side], MOUTH_Y + v[14 + side]);
	line = max(line, stroke(q, vec2(1.42, -4.05), vec2(corner.x + 0.55, -5.0 + 0.3 * v[14 + side]), vec2(corner.x + 0.62, corner.y + 0.10), 0.100 * ln * cl, 0.25, 0.10, 23.0 + s, px));
	line = max(line, stroke(q, vec2(4.9, -4.3), vec2(4.55, -5.6), vec2(3.95, -6.9), 0.052 * ln * (0.55 + 0.45 * cl), 0.1, 0.1, 29.0 + s, px));
	// under the lower lip, the chin
	line = max(line, stroke(p, vec2(-0.85, MOUTH_Y - jaw - 1.12), vec2(0.0, MOUTH_Y - jaw - 1.34), vec2(0.95, MOUTH_Y - jaw - 1.10), 0.085 * lines, 0.2, 0.2, 31.0, px));
	line = max(line, stroke(p, vec2(-0.32, -9.05 - jaw), vec2(0.0, -8.85 - jaw), vec2(0.40, -9.02 - jaw), 0.05 * ln, 0.2, 0.2, 0.0, px));

	// a vein at the temple, a drop of sweat
	line = max(line, stroke(p, vec2(5.0, 1.9), vec2(4.55, 2.9), vec2(5.05, 3.7), 0.085 * ln * v[43], 0.4, 0.3, 0.0, px));
	line = max(line, stroke(p, vec2(4.75, 2.8), vec2(4.2, 3.2), vec2(4.15, 3.9), 0.070 * ln * v[43], 0.5, 0.2, 0.0, px));
	drawn = vec4(ink.rgb, line);
	if (pale > 0.0 && line < 0.99) {
		drawn = vec4(mix(skin.rgb * 1.25 + 0.03, ink.rgb, line), max(pale * mix(1.0, 0.45, shade), line));
	}
	if (v[42] > 0.0) {
		vec2 d = vec2(p.x + 5.0, p.y - 2.1 + v[48] * 3.2);
		float r = length(vec2(d.x, d.y * (d.y > 0.0 ? 0.55 : 1.0)));
		float drop = cov(0.30 * v[42] - r, px);
		drawn = mix(drawn, vec4(mix(ink.rgb, vec3(0.92, 0.95, 1.0), cov(0.22 * v[42] - r, px)), 1.0), drop);
	}
	vec4 m = mouth(p, px, fine);
	drawn = mix(drawn, vec4(m.rgb, 1.0), m.a);
	if (dot(bleed, vec4(1.0)) > 0.0) {
		float red = runs(p, px);
		drawn = mix(drawn, vec4(blood * mix(1.0, 0.45, shade), 1.0), red * (1.0 - 0.75 * line));
	}
}

// The skin's two tones: the same sums as the body's shader (character_body_3d.gd IC2_FRAG and TARGET_FRAG).
void tones(out vec3 lit, out vec3 dark, vec3 fx) {
	vec3 b = ref_desat(skin.rgb) * ic_skin_tint.rgb;
	float l = dot(b, vec3(0.299, 0.587, 0.114));
	b = mix(b, ic2_earth.rgb / dot(ic2_earth.rgb, vec3(0.299, 0.587, 0.114)) * l, ic2_tone.x * 0.4);
	vec3 g = vec3(1.0) + fx * 1.5;
	lit = (b * g + fx * 0.035) * tg_key.rgb * 0.92;
	dark = (b * mix(ic2_tone.y, 1.0, 0.25) * g + fx * 0.035) * tg_shade.rgb * skin_shade;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 key_w = fighter_key.w > 0.5 ? normalize(fighter_key.xyz) : anime_key_dir;
	vec3 l = normalize((VIEW_MATRIX * vec4(key_w, 0.0)).xyz);
	vec3 l2 = normalize(l + vec3(0.0, 0.25, ic2_front));
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 fx = min(fx_lights_total(wp, wn), vec3(1.2));
	vec3 lit;
	vec3 dark;
	tones(lit, dark, fx);
	float cut = npr_strive.x + grade_shadow_crush * 1.5 + ic2_tone.w + tg_light.w;
	float shade = 1.0 - smoothstep(-0.012, 0.012, dot(n, l2) - cut);
	vec3 c = ink.rgb;
	if (v_feat < 10.5) {
		vec2 p = (UV - vec2(0.5)) * 10.0;
		c = eyeball(p, v_feat > 9.5 ? 0 : 1, v_up, max(fwidth(p.y), 0.002), v[46] > 0.5 ? lit : mix(lit, dark, 0.6));
	} else if (v_feat > 12.5) {
		vec2 p = (UV - vec2(0.5)) * 40.0;
		p.y -= v_up * v[45]; // the jaw has carried this point down
		float px = max(max(fwidth(p.y), fwidth(p.x)), 0.002);
		vec3 light_w = normalize((INV_VIEW_MATRIX * vec4(l2, 0.0)).xyz);
		vec3 eye_w = normalize(INV_VIEW_MATRIX[3].xyz - NODE_POSITION_WORLD - vec3(0.0, 1.6, 0.0));
		float lit_side = dot(face_left, light_w) > 0.0 ? 1.0 : -1.0;
		float view_side = dot(face_left, eye_w);
		float view_low = smoothstep(0.10, 0.40, -dot(face_up, eye_w));
		if (v[46] > 0.5) {
			vec4 k = comic(p, px, int(v[46] + 0.5));
			shade *= max(smoothstep(3.0, 3.6, length(vec2((abs(p.x) - 3.0) * 0.8, p.y - 0.4))), smoothstep(-0.9, -1.5, p.y)); // no brow, no lid: nothing there throws a shadow
			c = mix(mix(lit, dark, shade), k.rgb, k.a);
			if (v[46] > 2.5) {
				vec4 m = mouth(p, px, 0.0);
				c = mix(c, m.rgb, m.a);
			}
		} else {
			vec4 d;
			sheet(p, px, lit_side, view_side, view_low, shade, d);
			c = mix(mix(lit, dark, shade), d.rgb * mix(vec3(1.0), tg_key.rgb, step(0.2, d.r)), d.a);
		}
	}
	if (hit_flash.a > 1.5) {
		c = vec3(step(0.3, dot(c, vec3(0.299, 0.587, 0.114))));
	} else if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(c);
}
