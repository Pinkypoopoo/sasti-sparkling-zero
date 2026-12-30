shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
#include "res://sprite_lab/flesh.gdshaderinc"
// A fighter coloured the way a colour sheet for an animated film lists him: every material has one light colour and one shadow colour, both chosen, and
// nothing else. No texture, no gradient, no mirror. Shadows are few and large, folds and chest are drawn lines, metal takes one brush mark of light.
instance uniform vec4 hit_flash : instance_index(3);
instance uniform vec4 fighter_key : instance_index(11) = vec4(0.0);
instance uniform float fpp_near : instance_index(8) = 0.0;
global uniform vec3 anime_key_dir;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float kinds[48];
uniform vec4 lit_col[48];           // linear colour in the light; a = 1 when it is chosen, 0 = take it from the picture on the model
uniform vec4 dark_col[48];          // linear colour in the shadow; a = how readily the shadow comes (+ sooner)
uniform float cut = 0.10;
uniform float front = 0.55;
uniform float soft = 1.0;
uniform float ribbon = 0.13;        // the light from behind: how wide
uniform vec3 rim_col : source_color = vec3(1.0, 0.36, 0.14);
uniform float shine = 0.85;         // the drawn gleam on the breastplate
uniform float folds = 1.0;
uniform float hatch = 0.0;           // pen strokes where light turns into shadow: a drawn arena is hatched, so he is too (gear.gd paint)
uniform vec4 chest_at = vec4(0.0);  // his chest in the world, w = strength: a limb that is further from the lens falls into shadow, from any side
uniform float torso = 0.0;
uniform float drawn = 1.0;
uniform float head = 0.0;
uniform float own_hair = 0.0;
uniform float hair_flat = 0.0;       // his hair is drawn in tufts (hair.gd): what is left here is the dark between them
uniform vec3 skin_lit = vec3(0.861, 0.749, 0.522);
uniform vec3 skin_dark = vec3(0.518, 0.312, 0.293);
uniform vec3 skin_own = vec3(-1.0);
uniform vec4 tg_wound[6];              // gore.gd: where a blow opened him, in the rest pose, w = how wide (m)
uniform vec4 tg_blood = vec4(0.0);     // its colour, a = 1 when there is any
uniform float closed[6];               // how far each of them has healed (flesh.gd): 0 fresh .. 1 a scar
uniform int wounds = 0;                // how many of them count
const vec3 INK = vec3(0.006, 0.004, 0.009);
varying vec4 v_col;
varying flat float v_slot;            // one material a triangle: in between two numbers lie the colours of others
varying float v_hand;
varying vec3 v_rest;
varying float v_hang;               // the coat: gear.gd marks what hangs on its bones

void vertex() {
	v_col = COLOR;
	v_slot = UV2.x;
	v_hand = UV2.y;
	v_rest = CUSTOM0.xyz;
	v_hang = step(1.5, CUSTOM0.w);
	VERTEX += TANGENT * swell(CUSTOM0.xyz, UV2.x);
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * at;
	if (v_hang > 0.5) { // seen from outside the coat covers the leg that pushes against it (depth only)
		float over = 0.12 * smoothstep(0.05, 0.40, dot(normalize(mat3(MODELVIEW_MATRIX) * NORMAL), -normalize(at.xyz)));
		vec4 nearer = PROJECTION_MATRIX * vec4(at.xyz * (1.0 - over / max(length(at.xyz), 0.2)), 1.0);
		POSITION.z = nearer.z / nearer.w * POSITION.w;
	}
}

float hard(float x) { return clamp(x / max(fwidth(x) * soft, 0.0001) + 0.5, 0.0, 1.0); }
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
// One pen line: d = distance from its middle, w = half its width here, both in metres.
float pen(float d, float w) {
	float px = max(fwidth(d), 0.00001);
	return w <= 0.0 ? 0.0 : clamp((max(w, px * 0.35) - abs(d)) / px + 0.5, 0.0, 1.0) * clamp(w / px * 1.6, 0.0, 1.0);
}

// Chest and belly: x = ink, y = shadow shape.
vec2 anatomy(vec3 p) {
	if (p.z < 0.0 || p.y < 1.08 || p.y > 1.47) { return vec2(0.0); }
	float x = abs(p.x);
	float ink = 0.0;
	float dark = 0.0;
	float under = 1.318 + 3.4 * (x - 0.070) * (x - 0.070) + 0.002 * sin(x * 90.0);
	float span = smoothstep(0.010, 0.045, x) * (1.0 - smoothstep(0.112, 0.146, x));
	ink = max(ink, pen(p.y - under, 0.0040 * span * (0.45 + 0.75 * smoothstep(0.03, 0.10, x))));
	dark = max(dark, step(0.02, span) * step(p.y, under) * step(under - 0.030 * span, p.y));
	ink = max(ink, pen(p.x + 0.0015 * sin(p.y * 60.0), 0.0026 * smoothstep(1.455, 1.40, p.y) * smoothstep(1.300, 1.335, p.y)));
	return vec2(ink, dark);
}

vec2 ear(vec3 p) {
	vec2 q = vec2(-0.0195 - p.z, p.y - 1.642);
	if (abs(p.x) < 0.055 || dot(q, q) > 0.0016) { return vec2(0.0); }
	q = vec2(q.x * 0.966 + q.y * -0.259, q.x * 0.259 + q.y * 0.966);
	float a = atan(q.x, q.y);
	float r = length(q / vec2(0.0155, 0.0265));
	float d = (r - 1.0) * 0.019;
	float run = smoothstep(-0.9, -0.2, a) * (1.0 - smoothstep(2.5, 3.0, a));
	float ink = pen(d, 0.00085 * run * (0.6 + 0.6 * smoothstep(0.2, 1.4, a)));
	float d2 = (length((q - vec2(-0.0005, 0.0015)) / vec2(0.0112, 0.0190)) - 1.0) * 0.014;
	ink = max(ink, pen(d2, 0.00060 * smoothstep(-0.7, 0.1, a) * (1.0 - smoothstep(1.2, 1.9, a))));
	float shell = length((q - vec2(-0.0020, -0.0035)) / vec2(0.0062, 0.0088)) - 1.0 + 0.35 * step(0.0, q.y + 0.001) * step(q.x, -0.001);
	return vec2(ink, step(shell, 0.0));
}

// The coat falls in a few long folds from the belt: each one a wedge of shadow that opens towards the hem, with one pen line along its sharp side.
// Laid out round the body in the rest pose. x = ink, y = shadow.
vec2 fold(vec3 p) {
	float a = atan(p.x, p.z) / 6.2831853 + 0.5;
	float down = clamp((0.98 - p.y) / 0.80, 0.0, 1.0);
	float round_m = max(length(p.xz), 0.05) * 6.2831853;     // metres once round, here
	const float N = 13.0;
	float ink = 0.0;
	float dark = 0.0;
	float cell = floor(a * N);
	for (int j = 0; j < 3; j++) {
		float k = float(j) - 1.0;
		float id = mod(cell + k, N);
		float r = h1(id + 3.0);
		float at = (cell + k + 0.25 + 0.5 * r) / N;
		float bend = 0.006 * sin(down * 4.0 + r * 9.0);
		float d = (a - at - bend) * round_m;                  // metres to the sharp side of the fold
		float from = 0.05 + 0.40 * h1(id + 11.0);              // where it starts below the belt
		float open = smoothstep(from, 1.0, down);
		float wide = (0.022 + 0.050 * h1(id + 7.0)) * open * folds;
		dark = max(dark, step(0.001, open) * step(0.0, d) * step(d, wide));
		ink = max(ink, pen(d, 0.0034 * folds * smoothstep(from - 0.02, from + 0.12, down) * (1.0 - 0.6 * smoothstep(0.85, 1.0, down))));
	}
	return vec2(ink, dark);
}


// What a hard muscle draws on sleeve, trousers and skin: x = ink, y = shadow.
vec2 sinew(vec3 r) {
	float ink = 0.0;
	float dark = 0.0;
	if (on_arm(r)) {
		vec2 a = arm_at(r);
		float f = clamp(r.x < 0.0 ? flex.x : flex.y, 0.0, 1.2);
		float s = clamp((a.x - 0.22) / 0.72, 0.0, 1.0);
		float belly = sin(s * 3.14159);
		float under = (a.y - 1.45 - (0.45 + 0.55 * f) * belly) * 0.050;    // the lower edge of the biceps
		ink = pen(under, 0.0030 * f * belly);
		dark = step(0.0, under) * step(under, 0.020 * f * belly);
		float over = (a.y - 1.15 + 0.80 * belly) * 0.050;                  // where it slips under the shoulder
		ink = max(ink, pen(over, 0.0024 * f * belly * (1.0 - smoothstep(0.35, 0.60, s))));
		for (int i = 0; i < 3; i++) {                                      // the cloth is pinched in the bend of the elbow
			float k = float(i) - 1.0;
			float d = (a.x - 1.0 - 0.075 * k - 0.05 * k * abs(a.y - 1.3)) * 0.226;
			ink = max(ink, pen(d, 0.0026 * smoothstep(0.30, 0.80, f) * (1.0 - smoothstep(0.35, 0.95 - 0.15 * abs(k), abs(a.y - 1.3)))));
		}
	} else if (on_leg(r) && r.y > 0.60) {
		float a = leg_round(r);
		float f = clamp(r.x < 0.0 ? flex.z : flex.w, 0.0, 1.2);
		float s = clamp((0.93 - r.y) / 0.28, 0.0, 1.0);
		float d = (a - 0.75 + 0.95 * s * s) * 0.070;                       // the long line of the thigh, from the hip down to the knee
		ink = pen(d, 0.0032 * f * sin(s * 3.14159));
		dark = step(0.0, d) * step(d, 0.016 * f * sin(s * 3.14159));
		float drop = (a + 0.55 - 0.75 * sin(clamp((0.76 - r.y) / 0.13, 0.0, 1.0) * 3.14159) * 0.6) * 0.065; // the drop beside the knee
		ink = max(ink, pen(drop, 0.0026 * f * smoothstep(0.775, 0.73, r.y) * smoothstep(0.625, 0.66, r.y)));
	}
	return vec2(ink, dark);
}

// A cut that has healed: skin that grew together stands up as a ridge. It has a light side, a shadow beside it, and it pulls the skin into short creases.
// q: x across it, y along it, l = half its length. x = the light of the ridge, y = its shadow, z = ink.
vec3 healed(vec2 q, float l, float seed) {
	float s = q.y / l;
	if (abs(s) > 1.0) { return vec3(0.0); }
	float run = sqrt(max(1.0 - s * s, 0.0));
	float x = q.x + l * (0.10 * s * s + 0.022 * sin(s * 5.0 + seed));      // a little bent, as a blade leaves it
	float w = l * 0.085 * run * (0.85 + 0.25 * sin(s * 7.0 + seed * 2.0));
	float ridge = step(abs(x), w);
	float shade = step(w, x) * step(x, w * 1.9);
	float ink = pen(x - w, 0.0012 * smoothstep(0.35, 0.75, run));
	for (int i = 0; i < 3; i++) {                                          // where the stitches were: three short creases across it
		float at = (float(i) - 1.0) * 0.48 + 0.10 * (h1(float(i) + seed) - 0.5);
		float reach = w + l * (0.10 + 0.05 * h1(float(i) + seed * 3.0));
		ink = max(ink, pen((s - at) * l - x * 0.30, 0.0013 * step(w * 0.7, abs(x)) * (1.0 - smoothstep(reach * 0.6, reach, abs(x)))));
	}
	return vec3(ridge, shade, ink);
}

// Where the sleeve and the trousers have given way: > 0 = bare skin, in metres from the edge.
float bared(vec3 r) {
	if (torn <= 0.0) { return -1.0; }
	if (on_arm(r) && r.x < 0.0) {
		vec2 a = arm_at(r);
		vec2 q = vec2((a.x - 0.64) * 0.226, (a.y - 1.25) * 0.050);
		float round_at = atan(q.y, q.x);
		float edge = 1.0 - length(q / vec2(0.070, 0.062) / mix(0.55, 1.35, torn));
		float hole = edge * 0.055 - 0.014 * tri(round_at * 1.75) - 0.005 * tri(round_at * 4.3 + 0.3);
		float thread = abs(q.x + 0.030 - 0.35 * q.y) - 0.0055 * (1.0 + 0.4 * sin(q.y * 90.0));    // one strip still holds
		return min(hole, torn < 0.9 ? thread : 1.0);
	}
	if (on_leg(r) && r.x > 0.0 && r.y > 0.62) { // three rips over the thigh
		vec2 q = vec2((leg_round(r) - 0.45) * 0.072, r.y - 0.79);
		q = vec2(q.x * 0.82 + q.y * 0.57, q.y * 0.82 - q.x * 0.57);
		float hole = -1.0;
		for (int i = 0; i < 3; i++) {
			float k = float(i) - 1.0;
			float l = (0.075 - 0.018 * abs(k)) * mix(0.6, 1.1, torn);
			float s = (q.y - 0.012 * k) / l;
			hole = max(hole, 0.0125 * torn * (1.0 - s * s) * (1.0 - 0.25 * abs(k)) - abs(q.x - 0.031 * k) - 0.0025 * tri(q.y * 70.0 + k * 0.3));
		}
		return hole;
	}
	return -1.0;
}

// Seen from a wound: metres round the body and up (on an arm: towards the shoulder, because it hangs).
vec2 seen_from(vec3 r, vec3 w) {
	float here;
	float there;
	float rad;
	float up = r.y - w.y;
	if (on_arm(w)) {
		here = atan(r.z + 0.003, r.y - 1.457);
		there = atan(w.z + 0.003, w.y - 1.457);
		rad = 0.055;
		up = abs(w.x) - abs(r.x);
	} else {
		vec2 mid = w.y < 0.95 ? vec2(sign(w.x) * 0.066, 0.0) : vec2(0.0);
		here = atan(r.x - mid.x, r.z);
		there = atan(w.x - mid.x, w.z);
		rad = clamp(length(w.xz - mid), 0.06, 0.16);
	}
	float d = here - there;
	return vec2((d - 6.2831853 * floor(d / 6.2831853 + 0.5)) * rad, up);
}

// Where his hair begins on the skin of the head, in the rest pose: + = under the hair. A peak in front, corners, a sideburn, round the ear, the nape.
float scalp(vec3 p) {
	float a = atan(abs(p.x), p.z + 0.018);
	const float at[9] = float[9](0.0, 0.42, 0.80, 1.12, 1.36, 1.52, 1.95, 2.35, 3.15);
	const float y[9] = float[9](1.704, 1.722, 1.718, 1.700, 1.640, 1.682, 1.640, 1.580, 1.562);
	float line = y[8];
	for (int i = 0; i < 8; i++) {
		if (a >= at[i] && a < at[i + 1]) { line = mix(y[i], y[i + 1], (a - at[i]) / (at[i + 1] - at[i])); }
	}
	float saw = abs(fract(a * 6.5 + 0.2) - 0.5) * 2.0;
	return p.y - line - 0.010 * (saw - 0.5);
}

void fragment() {
	if (fpp_near != 0.0 && ((v_hand > 1.5 && v_hand < 2.5) || (v_hand > 2.5 && fpp_near > 0.0) || (v_hand < 0.5 && length(VERTEX) < abs(fpp_near)))) { discard; }
	int slot = clamp(int(v_slot + 0.5), 0, 47);
	int kind = int(kinds[slot] + 0.5);
	bool skin = kind == 8;
	bool hair = kind == 7;
	bool metal = v_col.b > 0.3 && !skin && !hair;
	vec3 c;
	if (!FRONT_FACING && v_hang < 0.5) {
		// The inside of sleeve, collar and cuff is one flat shadow. Nearly all of it lies hidden behind what one sees, yet a phone paid for every line on it.
		if (skin && head < 0.5 && v_rest.y > 1.40 && v_rest.y < 1.532 && length(v_rest.xz) < 0.14) { discard; }
		vec3 own = skin && head > 0.5 && skin_own.x >= 0.0 ? skin_own : texture(albedo_tex, UV).rgb;
		c = skin ? own * skin_dark : (lit_col[slot].a > 0.5 && !(hair && own_hair > 0.5) ? dark_col[slot].rgb :
			(own * mix(1.05, 1.7, clamp(1.0 - lum(own) * 6.0, 0.0, 1.0)) + vec3(0.008, 0.007, 0.014)) * vec3(0.30, 0.20, 0.32));
	} else {
		vec3 n = normalize(NORMAL);
		if (!FRONT_FACING) { n = -n; }
		vec3 v = normalize(VIEW);
		vec2 body = torso > 0.5 ? anatomy(v_rest) * drawn : vec2(0.0);
		bool hangs = v_hang > 0.5;
		float gone = rip(v_rest, v_hang);
		if (gone > 0.0) { discard; }
		bool cloth = !skin && !hair && !metal && (slot == 8 || hangs);
		float hole = slot == 8 ? bared(v_rest) : -1.0;               // the sleeve is open here
		float slit = -1.0;                                            // ... or a blow has cut it open
		vec4 cut_c = vec4(0.0);                                       // a cut in plate, flesh or skin: its colour lies over everything
		vec2 sore = vec2(1.0, 0.0);                                   // blood: metres to its edge, how fresh
		vec3 old = vec3(0.0);
		for (int i = 0; i < wounds; i++) {
			vec4 w = tg_wound[i];
			if (w.w <= 0.0 || distance(v_rest, w.xyz) > w.w * 3.2 || on_arm(w.xyz) != on_arm(v_rest)) { continue; }
			float dice = h1(floor(w.x * 311.0) + floor(w.y * 173.0) * 3.0);
			vec2 q = seen_from(v_rest, w.xyz);
			float lean = (0.35 + 0.65 * dice) * (dice > 0.5 ? 1.0 : -1.0);
			vec2 p = vec2(q.x * cos(lean) - q.y * sin(lean), q.y * cos(lean) + q.x * sin(lean)); // x across the cut, y along it
			float l = w.w * 0.85;
			float s = p.y / l;
			float open = max(1.0 - s * s, 0.0);
			float gash = l * 0.085 * open * (1.0 - closed[i]);
			if (metal) {                                              // plate is dented, not opened: a dark groove with one bright lip
				cut_c = mix(cut_c, vec4(INK, 1.0), pen(p.x, l * 0.040 * open));
				cut_c = mix(cut_c, vec4(vec3(0.80, 0.86, 0.84), 1.0), pen(p.x + l * 0.075, l * 0.022 * max(open - 0.25, 0.0)) * (1.0 - cut_c.a));
			} else {
				if (cloth && !hangs) { slit = max(slit, l * 0.24 * open - abs(p.x) - 0.0035 * tri(p.y * 60.0 + dice)); }
				vec3 h = healed(p, l * 0.92, dice * 9.0) * step(0.55, closed[i]);
				old = max(old, h);
				if (closed[i] < 0.55 && tg_blood.a > 0.0) { cut_c = mix(cut_c, vec4(tg_blood.rgb * 0.30, 1.0), step(abs(p.x), gash)); }
			}
			if (tg_blood.a > 0.0) {                                   // one spot with a few big lobes, and it runs down in three threads
				float round_at = atan(q.y, q.x);
				float blot = length(q * vec2(1.0, 0.85)) - w.w * (0.40 + 0.10 * sin(round_at * 3.0 + dice * 20.0) + 0.05 * sin(round_at * 5.0 + dice * 50.0));
				for (int k = 0; k < 3; k++) {
					float r1 = h1(dice * 71.0 + float(k));
					float x = q.x - w.w * (0.30 * (float(k) - 1.0) + 0.12 * (r1 - 0.5)) - 0.003 * sin(q.y * 45.0 + r1 * 6.0);
					float len = w.w * (0.75 + 1.10 * r1);
					float down = clamp(-q.y / len, 0.0, 1.0);
					float thick = w.w * mix(0.075, 0.035, down) + w.w * 0.030 * smoothstep(0.86, 0.95, down);
					blot = min(blot, q.y > 0.0 ? 1.0 : length(vec2(x, max(-q.y - len, 0.0))) - thick);
				}
				sore = blot < sore.x ? vec2(blot, 1.0 - closed[i]) : sore;
			}
		}
		hole = max(hole, slit);
		bool bare = hole > 0.0;
		if (bare) {
			skin = true;
			metal = false;
		}
		if (hangs) { body = fold(v_rest); }
		vec3 base = bare && skin_own.x >= 0.0 ? skin_own : texture(albedo_tex, UV).rgb;
		if (cloth && !hangs) { body = max(body, sinew(v_rest)); }
		bool by_ear = false;
		if (head > 0.5 && skin) {
			body = ear(v_rest) * drawn;
			by_ear = abs(v_rest.x) > 0.050 && length(v_rest.zy - vec2(-0.0195, 1.636)) < 0.046;
			if (skin_own.x >= 0.0) { base = skin_own; }
		}
		bool neck = skin && !bare && v_rest.y > 1.40 && v_rest.y < 1.532 && length(v_rest.xz) < 0.14; // under the chin it is always dark, and that hides where head and collar meet
		bool collar = v_rest.y > 1.40 && v_rest.y < 1.532 && length(v_rest.xz) < 0.14;
		if (neck && head < 0.5) { discard; }                         // slivers of skin on the coat's and sleeves' own meshes: the head brings the neck
		vec3 key_w = fighter_key.w > 0.5 ? normalize(fighter_key.xyz) : anime_key_dir;
		vec3 l = normalize((VIEW_MATRIX * vec4(key_w, 0.0)).xyz);
		vec3 face_l = normalize(l + vec3(0.0, 0.25, 1.1));
		l = normalize(l * vec3(1.0, 0.7, 0.5) + vec3(-0.10, 0.45, front));
		float nl = skin ? dot(n, face_l) - 0.30 : dot(n, l) - cut - dark_col[slot].a;
		if (chest_at.w > 0.0 && !hair) {
			float behind = (VIEW_MATRIX * vec4(chest_at.xyz, 1.0)).z - VERTEX.z;
			nl -= smoothstep(0.12, 0.42, behind) * chest_at.w * (skin ? 0.5 : 1.0);
		}
		float lit = hard(nl) * (1.0 - body.y) * (FRONT_FACING || hangs ? 1.0 : 0.0); // where the coat bends its lining comes through the cloth: from outside both are one
		if (neck || hair && hair_flat > 0.5) { lit = 0.0; }
		vec3 light_c;
		vec3 shade_c;
		if (skin) {
			light_c = base * skin_lit;
			shade_c = base * skin_dark;
		} else if (lit_col[slot].a > 0.5 && !(hair && own_hair > 0.5)) {
			light_c = lit_col[slot].rgb;
			shade_c = dark_col[slot].rgb;
		} else {
			float b = lum(base);
			light_c = base * mix(1.05, 1.7, clamp(1.0 - b * 6.0, 0.0, 1.0)) + vec3(0.008, 0.007, 0.014);
			shade_c = light_c * vec3(0.30, 0.20, 0.32);
		}
		c = mix(shade_c, light_c, lit);
		if (bare) {
			c = mix(c, shade_c * 0.80, step(hole, 0.0065) * lit);        // the cloth stands off and throws a shadow on him
			if (v_rest.x < 0.0 && on_arm(v_rest)) {                     // what he brought from older fights
				vec2 a = vec2((arm_at(v_rest).x - 0.60) * 0.226, (arm_at(v_rest).y - 1.20) * 0.050);
				old = max(old, healed(vec2(a.y * 0.88 + a.x * 0.47, a.x * 0.88 - a.y * 0.47), 0.046, 1.0));
				old = max(old, healed(vec2(a.y * 0.80 - a.x * 0.60 - 0.020, a.x * 0.80 + a.y * 0.60 - 0.012), 0.024, 4.0));
			}
		}
		if (skin) {
			c = mix(c, shade_c, old.y);
			c = mix(c, mix(shade_c * 1.45, min(light_c * 1.20 + vec3(0.05, 0.03, 0.03), vec3(1.0)), lit), old.x);
			c = mix(c, vec3(0.10, 0.022, 0.026), old.z);
		}
		if (hatch > 0.0 && !skin && !hair) { // laid down on the paper, not on the plate: slanting strokes that run out into the light
			vec2 q = VERTEX.xy - (VIEW_MATRIX * vec4(chest_at.xyz, 1.0)).xy;
			float y = (q.y * 0.80 + q.x * 0.60) / 0.017;
			float along = (q.x * 0.80 - q.y * 0.60) / 0.017;
			float id = floor(y + 0.10 * sin(along * 0.55));
			y += 0.10 * sin(along * 0.55);
			float edge = 0.05 + 0.24 * h1(id + 2.0);                 // how far into the light this stroke runs
			float w = clamp(1.0 - nl / edge, 0.0, 1.0) * 0.62;
			float px = max(fwidth(y) * 2.0, 0.0001);
			float stroke = clamp((w - abs(fract(y) - 0.5) * 2.0) / px + 0.5, 0.0, 1.0) * step(0.001, w) * (1.0 - smoothstep(0.5, 1.1, px));
			c = mix(c, shade_c, stroke * hatch * lit);
		}
		vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX))); // the plate as it stands, not as it is shaded
		float turned = 1.0 - abs(dot(flat_n, v));
		if (torso > 0.5 && slot == 9 && v_rest.z > 0.0) { // the gleam on the breastplate: two slanting strokes, always at the same place
			float along = v_rest.y - 1.385 + v_rest.x * 0.55;
			float across = v_rest.x + 0.085 - (v_rest.y - 1.385) * 0.45;
			float g = max(step(abs(across), 0.012 * (1.0 - smoothstep(0.02, 0.036, abs(along)))), step(abs(across - 0.026), 0.004 * (1.0 - smoothstep(0.012, 0.028, abs(along + 0.006)))));
			c = mix(c, vec3(0.93, 0.90, 0.90), g * lit * shine);
		}
		if (hair) { // one band of light round the crown, as a comb would leave it
			float band = dot(n, normalize(vec3(-0.35, 0.80, 0.50))) + 0.03 * sin(v_rest.x * 260.0 + v_rest.z * 210.0);
			c = mix(c, light_c * 3.2 + vec3(0.030, 0.022, 0.040), hard(band - 0.965) * lit);
		}
		c = mix(c, skin ? vec3(0.030, 0.008, 0.012) : INK, body.x);
		// The light from behind: one thin ribbon on the shadow side.
		float away = 1.0 - clamp(dot(n, v), 0.0, 1.0);
		float side = dot(n, normalize(vec3(l.x > 0.0 ? -0.80 : 0.80, 0.30, -0.45)));
		float rim = hard(away - (1.0 - ribbon)) * step(0.55, turned) * (skin || slot == 11 ? 0.0 : 1.0) * hard(side - 0.45) * (by_ear || hangs || collar ? 0.0 : 1.0) * (FRONT_FACING ? 1.0 : 0.0);
		c = mix(c, rim_col * (metal ? 1.0 : 0.62), rim * (1.0 - lit));
		c = mix(c, INK, max(pen(hole, slot == 8 ? 0.0022 : 0.0), pen(gone, hangs ? 0.0026 : 0.0)));
		if (sore.y > 0.0 && !hair) {                                 // as it closes, the spot shrinks and dries
			float edge = sore.x + (1.0 - sore.y) * 0.05;
			vec3 red = tg_blood.rgb * mix(0.42, 1.0, lit) * mix(0.45, 1.0, sore.y);
			c = mix(c, red, hard(-edge));
			c = mix(c, tg_blood.rgb * 0.22, pen(edge, 0.0013));
		}
		c = mix(c, cut_c.rgb, cut_c.a);
	}
	if (hit_flash.a > 1.5) {
		c = vec3(step(0.3, lum(c)));
	} else if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	if (skin && head > 0.5 && hair_flat > 0.5 && scalp(v_rest) > 0.0) { c = dark_col[4].rgb; }
	ALBEDO = GRADE_VIEW(c);
}
