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
// The eye opening at a place of it: x = the upper lid, y = the lower one.
vec2 lids_at(float ax) {
	float t = clamp((ax - lid_x.x) / (lid_x.y - lid_x.x), 0.0, 1.0) * 7.0;
	vec4 near = clamp(vec4(t, t - 1.0, t - 2.0, t - 3.0), vec4(0.0), vec4(1.0));
	vec3 far = clamp(vec3(t - 4.0, t - 5.0, t - 6.0), vec3(0.0), vec3(1.0));
	float top = lid_top[0] + dot(near, vec4(lid_top[1] - lid_top[0], lid_top[2] - lid_top[1], lid_top[3] - lid_top[2], lid_top[4] - lid_top[3])) + dot(far, vec3(lid_top[5] - lid_top[4], lid_top[6] - lid_top[5], lid_top[7] - lid_top[6]));
	float low = lid_low[0] + dot(near, vec4(lid_low[1] - lid_low[0], lid_low[2] - lid_low[1], lid_low[3] - lid_low[2], lid_low[4] - lid_low[3])) + dot(far, vec3(lid_low[5] - lid_low[4], lid_low[6] - lid_low[5], lid_low[7] - lid_low[6]));
	return vec2(top, low);
}

// How open an eye is at a place of it: 0 the lower lid, 1 the drawn upper one. Slant: + = the inner end is pulled down (anger), - = the outer (grief).
float upper_lid(bool his_left, float px_out) {
	return clamp((his_left ? v[8] : v[9]) + (his_left ? v[10] : v[11]) * clamp(px_out / 1.8, -1.0, 1.0), 0.0, 1.35);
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
		VERTEX.y -= UV2.y * (1.0 - min(upper_lid(v_feat < 11.5, mix(-1.9, 2.1, UV.x)), 1.22)) * 0.95;
		if (v[46] > 0.5) {
			VERTEX -= (vec4(normalize(cross(face_left, face_up)), 0.0) * MODEL_MATRIX).xyz * 0.05; // a comic face has no lashes
		}
	}
}

// ---- every pen stroke of the face ----------------------------------------------------------------------------------------------------------
// One list and one place that draws. Written out one by one, some forty strokes make a shader so long that the driver of an older phone (Adreno 618) gives up
// on it ("PSEUDOIMUL32 must not be seen here") and he has no face there. For the same reason nothing here is read from v[] with an index that is worked out.
// 0..5 the comic faces, 6..14 mouth, chin and wings of the nose, 15..22 bridge of the nose and the eyes, 23..29 the forehead, 30..SCAR_END the old cut, from 41 on
// blood. A place of the face only asks for the strokes that can reach it: run.x of them from "first" on, then run.y of the cut, then run.z of blood.
const int SCAR_END = 34;
vec4 pens(vec2 p, float px, int first, ivec3 run, float fine, float lit_side, vec4 hook, out float low) { // x lines, y the pale edge of the cut, z the corners of the mouth, w blood
	vec4 got = vec4(0.0);
	low = 0.0;
	bool his_left = p.x > 0.0;
	float s = his_left ? 1.0 : -1.0;
	float ln = lines * fine;
	float e_line = his_left ? v[24] : v[25];
	float bag = v[44];
	float laugh = smoothstep(0.35, 1.0, his_left ? v[18] : v[19]); // crow's feet of a real grin
	float fr = v[38];
	float in_y = 0.55 + (his_left ? v[0] : v[1]) * 0.6;
	float cl = his_left ? v[22] : v[23];
	float jaw = v[30] * (1.0 - v[31]);
	vec2 corner = vec2(2.12 * v[36] + (his_left ? v[16] : v[17]), MOUTH_Y + (his_left ? v[14] : v[15]));
	vec2 split = vec2(-2.12 * v[36] - v[17], MOUTH_Y + v[15]);
	float off = -lit_side * 0.30;
	for (int i = 0; i < run.x + run.y + run.z; i++) {
		int k = i < run.x ? first + i : (i < run.x + run.y ? 30 + i - run.x : 41 + i - run.x - run.y);
		vec2 at = vec2(abs(p.x), p.y); // most of them stand on both sides
		vec2 a = vec2(0.0);
		vec2 c = vec2(0.0);
		vec2 b = vec2(0.0);
		float w = 0.0;
		vec2 ends = vec2(0.2);
		float seed = 0.0;
		vec4 into = vec4(1.0, 0.0, 0.0, 0.0);
		float deep = 0.0;
		switch (k) {
			case 0: at = p; a = vec2(-0.7, -6.7); c = vec2(0.0, -6.45); b = vec2(0.7, -6.8); w = 0.16; ends = vec2(0.8); break; // two dots
			case 1: a = vec2(1.9, 2.5); c = vec2(2.8, 3.0); b = vec2(3.9, 2.8); w = 0.20; ends = vec2(0.7, 0.5); break;
			case 2: a = vec2(1.7, 3.0); c = vec2(2.8, 3.6); b = vec2(4.2, 3.2); w = 0.17; ends = vec2(0.7, 0.5); break; // the blank stare
			case 3: a = vec2(4.6, 1.1); c = vec2(3.2, 0.7); b = vec2(1.7, 0.1); w = 0.26; ends = vec2(0.8); break; // the huge shout
			case 4: a = vec2(4.6, -0.95); c = vec2(3.2, -0.45); b = vec2(1.7, 0.1); w = 0.26; ends = vec2(0.8); break;
			case 5: a = vec2(1.2, 1.7); c = vec2(2.8, 2.6); b = vec2(4.8, 3.2); w = 0.42; ends = vec2(0.9, 0.3); break;
			case 6: // the corners of the mouth: a short hook, down for a frown, up for a grin
			case 7: {
				float d = k == 6 ? 1.0 : -1.0;
				float turn = clamp((k == 6 ? hook.z : hook.w) * 0.55 - 0.10, -0.32, 0.34);
				vec2 end = k == 6 ? hook.xz : hook.yw;
				at = vec2(p.x, p.y - MOUTH_Y);
				a = end - vec2(d * 0.10, 0.0);
				c = end + vec2(d * 0.12, turn * 0.3);
				b = end + vec2(d * 0.24, turn);
				w = 0.15 * lines;
				ends = vec2(1.0, 0.25);
				into = vec4(0.0, 0.0, 1.0, 0.0);
				break;
			}
			case 8: a = vec2(1.42, -4.05); c = vec2(corner.x + 0.55, -5.0 + 0.3 * (corner.y - MOUTH_Y)); b = vec2(corner.x + 0.62, corner.y + 0.10); w = 0.100 * ln * cl; ends = vec2(0.25, 0.10); seed = 23.0 + s; break; // from the wing of the nose round the mouth
			case 9: a = vec2(4.9, -4.3); c = vec2(4.55, -5.6); b = vec2(3.95, -6.9); w = 0.052 * ln * (0.55 + 0.45 * cl); ends = vec2(0.1); seed = 29.0 + s; break; // the hollow of a lean cheek
			case 10: at = p; a = vec2(-0.85, MOUTH_Y - jaw - 1.12); c = vec2(0.0, MOUTH_Y - jaw - 1.34); b = vec2(0.95, MOUTH_Y - jaw - 1.10); w = 0.085 * lines; seed = 31.0; break; // under the lower lip, the chin
			case 11: at = p; a = vec2(-0.32, -9.05 - jaw); c = vec2(0.0, -8.85 - jaw); b = vec2(0.40, -9.02 - jaw); w = 0.05 * ln; break;
			case 12: a = vec2(1.02, -3.30); c = vec2(1.36, -3.72); b = vec2(1.02, -4.22); w = 0.085 * ln; ends = vec2(0.1, 0.5); break;
			case 13: a = vec2(0.36, -4.34); c = vec2(0.62, -4.16); b = vec2(0.98, -4.30); w = 0.165 * lines * mix(0.7, 1.0, fine); ends = vec2(0.35, 0.5); break;
			case 14: at = p; a = vec2(-0.24, -4.42); c = vec2(0.0, -4.54); b = vec2(0.26, -4.42); w = 0.06 * ln; break;
			case 15: at.x = p.x * -lit_side; a = vec2(0.62, 0.40); c = vec2(0.40, -1.1); b = vec2(0.66, -2.35); w = 0.055 * ln; ends = vec2(0.9, 0.1); seed = 21.0; break; // the nose: one side of the ridge, the wings, the nostrils
			case 16: // wrinkled when he bares his teeth
			case 17:
			case 18: {
				float n = float(k) - 16.0;
				float y0 = 0.15 - 0.55 * n;
				a = vec2(0.18 + 0.08 * n, y0 - 0.12);
				c = vec2(0.62, y0 + 0.14);
				b = vec2(1.02 + 0.12 * n, y0 - 0.22);
				w = 0.065 * ln * clamp(v[39] * 1.6 - 0.3 * n, 0.0, 1.2);
				ends = vec2(0.15, 0.2);
				break;
			}
			case 19: a = vec2(1.75, -0.92); c = vec2(2.7, -1.42 - 0.10 * bag); b = vec2(3.9, -1.30); w = 0.072 * ln * max(e_line, bag); ends = vec2(0.2, 0.15); seed = 7.0 + s; break; // under the eye
			case 20: a = vec2(2.0, -1.38); c = vec2(2.8, -1.86 - 0.18 * bag); b = vec2(3.6, -1.74); w = 0.052 * ln * max(e_line - 0.35, bag); ends = vec2(0.2, 0.1); seed = 9.0 + s; break;
			case 21: a = vec2(5.35, 0.10); c = vec2(5.75, -0.05); b = vec2(6.0, -0.40); w = 0.060 * ln * laugh; ends = vec2(0.6, 0.1); break;
			case 22: a = vec2(5.30, 0.35); c = vec2(5.75, 0.45); b = vec2(6.05, 0.35); w = 0.055 * ln * laugh; ends = vec2(0.6, 0.1); break;
			case 23: a = vec2(0.52, in_y); c = vec2(0.66, in_y + 0.75); b = vec2(0.40, in_y + 1.55); w = 0.105 * ln * fr; ends = vec2(0.25, 0.2); break; // between the brows, on the forehead
			case 24: a = vec2(0.98, in_y + 0.75); c = vec2(1.10, in_y + 1.35); b = vec2(0.86, in_y + 2.0); w = 0.070 * ln * smoothstep(0.55, 1.2, fr); seed = 13.0; break;
			case 25: at = p; a = vec2(-0.16, in_y - 0.15); c = vec2(-0.05, in_y + 0.4); b = vec2(-0.20, in_y + 0.95); w = 0.06 * ln * smoothstep(0.8, 1.4, fr); break;
			case 26: at = p; a = vec2(5.0, 1.9); c = vec2(4.55, 2.9); b = vec2(5.05, 3.7); w = 0.085 * ln * v[43]; ends = vec2(0.4, 0.3); break; // a vein at the temple
			case 27: at = p; a = vec2(4.75, 2.8); c = vec2(4.2, 3.2); b = vec2(4.15, 3.9); w = 0.070 * ln * v[43]; ends = vec2(0.5, 0.2); break;
			case 28: at = p; a = vec2(-2.7, 4.05); c = vec2(-0.6, 4.65); b = vec2(2.4, 4.20); w = 0.060 * ln * v[40]; ends = vec2(0.15); seed = 17.0; break;
			case 29: at = p; a = vec2(-1.9, 4.95); c = vec2(0.4, 5.45); b = vec2(2.7, 5.05); w = 0.050 * ln * v[40]; ends = vec2(0.15); seed = 19.0; break;
			// the old cut: a pale raised edge, a thin line on the side the light does not reach
			case 30: at = p; a = vec2(-2.55, 4.0); c = vec2(-3.30, 2.55); b = vec2(-4.0, 1.35); w = 0.34; ends = vec2(0.4, 0.6); into = vec4(0.0, 1.0, 0.0, 0.0); break;
			case 31: at = p; a = vec2(-4.75, -0.75); c = vec2(-4.75, -2.3); b = vec2(-3.55, -4.15); w = 0.34; ends = vec2(0.6, 0.3); into = vec4(0.0, 1.0, 0.0, 0.0); break;
			case 32: at = p; a = vec2(-2.60, 4.0); c = vec2(-3.36, 2.55); b = vec2(-4.06, 1.35); w = 0.085 * lines; ends = vec2(0.3, 0.6); seed = 3.0; break;
			case 33: at = p; a = vec2(-4.81, -0.75); c = vec2(-4.81, -2.3); b = vec2(-3.60, -4.15); w = 0.085 * lines; ends = vec2(0.6, 0.2); seed = 5.0; break;
			// Blood runs from the nose over the lip, out of the corner of the mouth to the chin, out of a brow past the eye; wide at first, then a thread and a drop.
			case 41: at = p; a = vec2(0.58, -4.30); c = vec2(0.95, -5.2); b = vec2(mix(0.8, 1.0, bleed.x), mix(-5.0, -6.75, bleed.x)); w = 0.62 * bleed.x; ends = vec2(1.0, 0.45); break;
			case 42: at = p; a = vec2(-0.55, -4.32); c = vec2(-0.75, -4.9); b = vec2(-0.66, mix(-4.6, -5.9, bleed.x)); w = 0.40 * bleed.x; ends = vec2(1.0, 0.3); break;
			case 43: at = p; a = split + vec2(0.25, 0.0); c = split + vec2(-0.45, -1.1); b = split + vec2(-0.10, mix(-0.9, -3.4, bleed.y)); w = 0.50 * bleed.y; ends = vec2(0.8, 0.5); break;
			case 44: at = p; a = vec2(-0.9, MOUTH_Y - 0.10); c = vec2(0.1, MOUTH_Y - 0.32); b = vec2(1.1, MOUTH_Y - 0.08); w = 0.34 * bleed.y; ends = vec2(0.5, 0.4); break; // the split lip
			case 45: // the cut in the brow, left and right
			case 46: at.x = k == 45 ? p.x : -p.x; a = vec2(3.1, 2.75); c = vec2(4.0, 3.0); b = vec2(4.9, 2.55); w = 0.62 * (k == 45 ? bleed.z : bleed.w); ends = vec2(0.4, 0.5); break;
			case 47:
			case 48: at.x = k == 47 ? p.x : -p.x; a = vec2(4.6, 2.7); c = vec2(5.7, 0.9); b = vec2(5.35, mix(1.2, -4.4, k == 47 ? bleed.z : bleed.w)); w = 0.66 * (k == 47 ? bleed.z : bleed.w); ends = vec2(0.9, 0.35); break;
			case 49:
			case 50: at.x = k == 49 ? p.x : -p.x; a = vec2(3.7, 2.6); c = vec2(3.5, 1.9); b = vec2(3.65, mix(2.3, 0.7, k == 49 ? bleed.z : bleed.w)); w = 0.36 * (k == 49 ? bleed.z : bleed.w); ends = vec2(0.9, 0.3); break;
			default: break;
		}
		if (k > 40) {
			into = vec4(0.0, 0.0, 0.0, 1.0);
		}
		float one = stroke(at, a, c, b, w, ends.x, ends.y, seed, px);
		got = max(got, one * into);
		low = max(low, one * deep);
	}
	return got;
}

// ---- comic faces: a few simple shapes over the same head ---------------------------------------------------------------------------------
vec4 comic(vec2 p, float px, int kind, float line) { // line = the pen strokes
	vec2 e = vec2(abs(p.x) - 3.0, p.y - 0.1);
	float white = 0.0;
	if (kind == 1) { // two dots, a small flat mouth
		line = max(line, cov(0.60 - length(e * vec2(1.15, 0.80)), px));
	} else if (kind == 2) { // the blank stare
		float r = length(e * vec2(0.86, 1.0));
		white = cov(0.90 - r, px);
		line = max(line, max(cov(0.08 - abs(r - 0.90), px), cov(0.13 - r, px)));
		vec2 m = vec2(p.x, p.y + 7.0);
		line = max(line, cov(0.08 - abs(length(m * vec2(1.0, 0.8)) - 0.42), px));
	} // the huge shout: eyes shut to two arrows
	return vec4(mix(vec3(0.96, 0.93, 0.88), ink.rgb, line), max(line, white));
}

vec3 eyeball(vec2 p, bool his_left, float up, float px, vec3 lid_col) {
	float s = his_left ? 1.0 : -1.0;
	float hi = upper_lid(his_left, p.x);
	float lo = (his_left ? v[12] : v[13]) * 0.42 * (1.0 - 0.25 * p.x * p.x / 3.2);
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
vec4 mouth(vec2 p, float px, float fine, float hooks) { // hooks = the strokes in its corners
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
	float sneer = mix(v[21], v[20], smoothstep(-0.35, 0.35, p.x)) * (1.0 - smoothstep(0.45, 1.0, uu)) * smoothstep(0.0, 0.5, uu);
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
	line = max(line, hooks);
	return vec4(mix(c, ink.rgb, line), max(line, hole));
}

// ---- everything on the sheet ------------------------------------------------------------------------------------------------------------------
void sheet(vec2 p, float px, float lit_side, float view_side, float view_low, float fine, vec4 pen, float low, vec4 m, inout float shade, out vec4 drawn) {
	float ax = abs(p.x);
	bool his_left = p.x > 0.0;
	float ln = lines * fine;
	vec2 lids = lids_at(ax);
	float brow_a = his_left ? v[0] : v[1];
	float brow_b = his_left ? v[2] : v[3];
	float brow_w = his_left ? v[6] : v[7];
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
	float brow_mid = mix(0.62 + brow_a, 2.35 + brow_b, smoothstep(1.0, 5.6, ax));
	float in_eye = step(lid_x.x - 0.45, ax) * step(ax, lid_x.y + 0.45);
	float hollow = cov(brow_mid + 0.1 - p.y, px) * cov(p.y - lids.x + 0.25, px) * in_eye * cov(5.3 - ax - max(p.y - 1.1, 0.0) * 0.5, px);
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
	shade = mix(shade, 1.0, low * (1.0 - pen.y)); // a healed cut stands up (sprite_lab/flesh.gd)
	float line = pen.x;

	// brows: a wedge with torn upper edge; the right one keeps the gap the cut left
	float t = clamp((ax - 0.95) / 5.0, 0.0, 1.0);
	float by = mix(0.92 + brow_a, 2.34 + brow_b, t) + (0.34 + (his_left ? v[4] : v[5])) * 4.0 * t * (1.0 - t);
	float thick = brow_w * mix(0.34, 0.43, smoothstep(0.0, 0.18, t)) * mix(1.0, 0.10, smoothstep(0.30, 1.0, t));
	float place = ax * 2.3 + (p.y - by) * 1.1;
	float hairs = brow_w * fine * ((abs(fract(place) - 0.5) * 2.0 - 0.5) * 0.10 * hash1(floor(place)) + (abs(fract(place * 2.7 + 0.3) - 0.5) - 0.25) * 0.05);
	float brow = cov(thick + hairs - (p.y - by), px) * cov(thick * 0.86 - (by - p.y), px) * cov(ax - 0.92 - (p.y - by) * 0.35, px) * cov(5.95 - ax, px);
	if (p.x < 0.0) {
		brow *= cov(abs(ax - 3.72 + (p.y - 1.8) * 0.45) - 0.17, px);
	}
	line = max(line, brow);

	// eyes: the fold over the lid, two short creases under it, bags when he is worn out
	float px_out = ax - 3.3;
	float open_here = clamp(upper_lid(his_left, px_out), 0.0, 1.25);
	float fold_y = mix(lids.y, lids.x, open_here) + 0.30 + 0.12 * sin(clamp((ax - 1.6) / 3.4, 0.0, 1.0) * PI);
	line = max(line, cov(0.036 * ln * smoothstep(1.8, 2.6, ax) * (1.0 - smoothstep(4.6, 5.5, ax)) * smoothstep(0.02, 0.06, abs(ax - 2.95)) - abs(p.y - fold_y), px) * step(1.9, ax) * step(ax, 5.4));
	// the lower lid: a thin edge that thickens outward, and leaves the paper once
	float low_y = lids.y - 0.035;
	line = max(line, cov((0.030 + 0.055 * smoothstep(2.6, 4.8, ax)) * lines * smoothstep(0.02, 0.09, abs(ax - 2.55)) - abs(p.y - low_y), px) * step(lid_x.x + 0.15, ax) * step(ax, lid_x.y + 0.05));
	drawn = vec4(ink.rgb, line);
	if (pen.y > 0.0 && line < 0.99) {
		drawn = vec4(mix(skin.rgb * 1.25 + 0.03, ink.rgb, line), max(pen.y * mix(1.0, 0.45, shade), line));
	}
	if (v[42] > 0.0) { // a drop of sweat
		vec2 d = vec2(p.x + 5.0, p.y - 2.1 + v[48] * 3.2);
		float r = length(vec2(d.x, d.y * (d.y > 0.0 ? 0.55 : 1.0)));
		float drop = cov(0.30 * v[42] - r, px);
		drawn = mix(drawn, vec4(mix(ink.rgb, vec3(0.92, 0.95, 1.0), cov(0.22 * v[42] - r, px)), 1.0), drop);
	}
	drawn = mix(drawn, vec4(m.rgb, 1.0), m.a);
	drawn = mix(drawn, vec4(blood * mix(1.0, 0.45, shade), 1.0), pen.w * (1.0 - 0.75 * line));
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
	bool ball = v_feat < 10.5;
	bool paper = v_feat > 12.5;
	bool his_left = ball ? v_feat > 9.5 : UV.x > 0.5;
	int kind = int(v[46] + 0.5); // a comic face, 0 = none
	vec2 p = (UV - vec2(0.5)) * (ball ? 10.0 : 40.0);
	p.y -= ball ? 0.0 : v_up * v[45]; // the jaw has carried this point down
	float px = max(ball ? fwidth(p.y) : max(fwidth(p.y), fwidth(p.x)), 0.002);
	vec3 light_w = normalize((INV_VIEW_MATRIX * vec4(l2, 0.0)).xyz);
	vec3 eye_w = normalize(INV_VIEW_MATRIX[3].xyz - NODE_POSITION_WORLD - vec3(0.0, 1.6, 0.0));
	float lit_side = dot(face_left, light_w) > 0.0 ? 1.0 : -1.0;
	float view_side = dot(face_left, eye_w);
	float view_low = smoothstep(0.10, 0.40, -dot(face_up, eye_w));
	float fine = kind > 0 ? 0.0 : (1.0 - smoothstep(line_far * 0.45, line_far, px)) * min(lines, 1.0);
	int first = 0;
	ivec3 run = ivec3(0);
	if (kind > 0 && (ball || paper)) {
		first = kind == 1 ? 0 : (kind == 2 ? 2 : 3);
		run.x = kind == 1 ? 2 : (kind == 2 ? 1 : (ball ? 3 : 5));
	} else if (paper) {
		float near = 0.2 * max(lines, 1.0) + 2.5 * px;
		first = p.y > 0.45 + near ? 23 : (p.y > near - 3.30 ? 15 : 6);
		int end = p.y < -2.35 - near ? 15 : (p.y < min(0.40 + (p.x > 0.0 ? v[0] : v[1]) * 0.6, 1.8) - near ? 23 : 30);
		run = ivec3(max(end - first, 0), p.x < -2.0 ? SCAR_END - 30 : 0, dot(bleed, vec4(1.0)) > 0.0 ? 10 : 0);
	}
	vec2 at = kind > 0 && ball ? vec2((his_left ? 1.0 : -1.0) * (p.x + 3.3), p.y + 0.03) : p; // a comic eye is one drawing on the whole face
	float wide = 2.12 * v[36];
	float low;
	vec4 pen = pens(at, px, first, run, fine, lit_side, vec4(v[37] + wide + v[16], v[37] - wide - v[17], v[14], v[15]), low);
	vec4 m = vec4(0.0);
	if (paper && (kind == 0 || kind > 2)) {
		m = mouth(p, px, fine, pen.z);
	}
	if (kind > 0 && (ball || paper)) {
		vec4 k = comic(at, px, kind, pen.x);
		if (ball) {
			shade = 0.0;
		} else { // no brow, no lid: nothing there throws a shadow
			shade *= max(smoothstep(3.0, 3.6, length(vec2((abs(p.x) - 3.0) * 0.8, p.y - 0.4))), smoothstep(-0.9, -1.5, p.y));
		}
		c = mix(mix(lit, dark, shade), k.rgb, k.a);
		c = mix(c, m.rgb, m.a);
	} else if (ball) {
		c = eyeball(p, his_left, v_up, px, mix(lit, dark, 0.6));
	} else if (paper) {
		vec4 d;
		sheet(p, px, lit_side, view_side, view_low, fine, pen, low, m, shade, d);
		c = mix(mix(lit, dark, shade), d.rgb * mix(vec3(1.0), tg_key.rgb, step(0.2, d.r)), d.a);
	}
	if (hit_flash.a > 1.5) {
		c = vec3(step(0.3, dot(c, vec3(0.299, 0.587, 0.114))));
	} else if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(c);
}
