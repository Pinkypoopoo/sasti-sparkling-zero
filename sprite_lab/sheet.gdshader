shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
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
uniform vec4 tg_wound[6];
uniform vec4 tg_blood = vec4(0.0);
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
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) { n = -n; }
	vec3 v = normalize(VIEW);
	vec2 body = torso > 0.5 ? anatomy(v_rest) * drawn : vec2(0.0);
	bool hangs = v_hang > 0.5;
	if (hangs) { body = fold(v_rest); }
	vec3 base = texture(albedo_tex, UV).rgb;
	bool by_ear = false;
	if (head > 0.5 && skin) {
		body = ear(v_rest) * drawn;
		by_ear = abs(v_rest.x) > 0.050 && length(v_rest.zy - vec2(-0.0195, 1.636)) < 0.046;
		if (skin_own.x >= 0.0) { base = skin_own; }
	}
	bool neck = skin && v_rest.y > 1.40 && v_rest.y < 1.532 && length(v_rest.xz) < 0.14; // under the chin it is always dark, and that hides where head and collar meet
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
	float lit = hard(nl) * (1.0 - body.y) * (FRONT_FACING ? 1.0 : 0.0);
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
	vec3 c = mix(shade_c, light_c, lit);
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
	if (tg_blood.a > 0.0) {
		float wet = 0.0;
		float dice = fract(sin(dot(floor(v_rest * 46.0), vec3(12.99, 78.23, 37.72))) * 43758.55);
		vec3 spot = fract(v_rest * 46.0) - 0.5 - (fract(vec3(dice * 91.7, dice * 57.3, dice * 23.9)) - 0.5) * 0.5;
		float drop = 0.62 * (dice - 0.55) - length(spot * vec3(1.0, 0.6, 1.0));
		float torn = sin(v_rest.x * 61.0 + sin(v_rest.y * 43.0) * 2.0) * sin(v_rest.y * 37.0 + v_rest.z * 71.0) * 0.30 + sin(v_rest.x * 139.0 + v_rest.z * 97.0) * 0.12;
		for (int i = 0; i < 6; i++) {
			vec3 off = v_rest - tg_wound[i].xyz;
			off.y *= off.y < 0.0 ? 0.42 + 0.5 * abs(sin(v_rest.x * 83.0 + v_rest.z * 59.0)) : 1.15;
			float far = length(off) / max(tg_wound[i].w, 0.0001);
			wet = max(wet, max(step(far, 0.80 + torn), step(far, 1.6) * step(0.0, drop)));
		}
		c = mix(c, tg_blood.rgb * mix(0.42, 1.0, lit), wet);
	}
	if (hit_flash.a > 1.5) {
		c = vec3(step(0.3, lum(c)));
	} else if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	if (skin && head > 0.5 && hair_flat > 0.5 && scalp(v_rest) > 0.0) { c = dark_col[4].rgb; }
	ALBEDO = GRADE_VIEW(c);
}
