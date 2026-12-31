shader_type spatial;
// The scribe's look: two flat tones, warm grey woven like cloth on paper and deep black, and sparks of the script's light where black and grey meet.
render_mode unshaded, cull_disabled;
uniform int part = 0; // 0 cloth of hood and trousers, 1 skin, 2 eyes, 3 cape, 5 blade
uniform sampler2D gnarl : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ink : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform sampler2D chest : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_black; // r = inked muscles of the front, g = light in the cuts
uniform vec3 key_dir = vec3(-0.45, 0.72, 0.53);
uniform vec3 back_dir = vec3(0.55, 0.45, -0.7);
uniform vec3 black_col : source_color = vec3(0.030, 0.024, 0.026);
uniform vec3 grey_col : source_color = vec3(0.430, 0.386, 0.348);
uniform vec3 deep_col : source_color = vec3(0.225, 0.194, 0.172);
uniform vec3 ember : source_color = vec3(1.0, 0.44, 0.14);
uniform vec3 hot : source_color = vec3(1.0, 0.90, 0.74);
uniform float weave = 1.0;
uniform float embers = 1.0;
uniform float own_eyes = 0.0;
varying vec3 wn;
varying vec3 wp;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float cut(float x, float at, float soft) {
	float w = max(fwidth(x), soft);
	return smoothstep(at - w, at + w, x);
}

void fragment() {
	if (own_eyes > 0.5 && (part == 2 || part == 1 && COLOR.b > 0.5 || distance(CAMERA_POSITION_WORLD, wp) < 0.34)) {
		discard;
	}
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 k = normalize(key_dir);
	float lit = dot(n, k) * 0.5 + 0.5;
	float open = COLOR.r;
	float far = distance(CAMERA_POSITION_WORLD, wp);
	vec4 g = texture(gnarl, UV * 0.45, 1.0);
	float tone;
	float line = 0.0;
	if (part == 3) {
		float folds = sin(UV.x * 74.0 + 1.6 * sin(UV.y * 3.0 + UV.x * 9.0)) * 0.10;
		tone = lit * 0.9 + folds + 0.02;
		// long thin pen lines run down the cloth, each with a beginning and an end
		for (int i = 0; i < 2; i++) {
			float x = UV.x * (i == 0 ? 61.0 : 137.0) + 1.1 * sin(UV.y * 4.0 + UV.x * 13.0);
			float id = floor(x);
			float life = fract(sin(id * 91.7 + float(i) * 7.0) * 4375.85);
			float w = (i == 0 ? 0.11 : 0.09) * sin(3.1416 * clamp((UV.y - life * 0.55) / (0.25 + 0.4 * fract(life * 7.3)), 0.0, 1.0));
			float ax = abs(fract(x) - 0.5);
			line = max(line, (1.0 - smoothstep(w, w + max(fwidth(x), 0.02), ax)) * step(0.01, w));
		}
	} else if (part == 0) {
		tone = lit * (0.35 + 0.65 * open) + (COLOR.g - 0.5) * 0.45 + (g.b - 0.45) * 0.03 - COLOR.b * 1.5;
	} else {
		float cave = (COLOR.g - 0.5) * 2.0 * (1.0 - COLOR.b); // the cut between two muscles is black, their backs stand in the light
		tone = lit * (0.60 + 0.40 * open) * 0.66 + 0.215 + cave * 0.24;
	}
	float at = part == 1 ? 0.60 : 0.55;
	float on = cut(tone, at, 0.006);
	// the weave: fine rows of dots, as wide on the screen at any distance, thinner towards the light
	vec2 q = FRAGCOORD.xy / max(2.0, VIEWPORT_SIZE.y / 330.0);
	q = vec2(q.x + q.y, q.x - q.y) * 0.7071;
	float dots = (sin(q.x * 6.2832) * sin(q.y * 6.2832)) * 0.5 + 0.5;
	float bright = smoothstep(at, 0.98, tone);
	vec3 grey = mix(deep_col, grey_col, 0.40 + 0.60 * bright);
	grey *= 1.0 - weave * 0.50 * smoothstep(0.35, 0.75, dots) * (1.0 - 0.5 * bright);
	vec3 col = mix(black_col, grey, on * (1.0 - line));
	float cuts = 0.0;
	if (part == 1) {
		vec4 c = texture(chest, vec2(UV.x / 3.0 + 0.65, 0.0) / vec2(1.3, 1.0) + vec2(0.0, (1.56 - UV.y / 3.0) / 0.6)) * COLOR.a * (1.0 - COLOR.b);
		col = mix(col, black_col, c.r);
		cuts = c.g;
	}
	if (part == 1 && COLOR.b > 0.0) { // his face: nothing but the hood's night, only the eyes burn in it
		col = mix(col, black_col, step(0.02, COLOR.b));
	}
	if (part == 5) {
		float edge = cut(COLOR.g, 0.80, 0.03);
		col = mix(col, ember, edge);
		col = mix(col, hot, cut(COLOR.g, 0.90, 0.03));
	}
	if (part == 2) {
		float r = length((UV - 0.5) * vec2(1.0, 1.1));
		col = mix(black_col, ember * 1.3, 1.0 - smoothstep(0.26, 0.46, r));
		col = mix(col, hot * 1.8, 1.0 - cut(r, 0.27, 0.02));
		col = mix(col, black_col, 1.0 - cut(length((UV - 0.5) * vec2(2.4, 1.0)), 0.13, 0.02));
	} else if (part != 5) {
		// sparks sit along the border of the black, few and long, and breathe
		float near_edge = 1.0 - smoothstep(0.0, 0.035, abs(tone - at));
		float pick = texture(ink, UV * (part == 1 ? vec2(1.1, 0.7) : vec2(0.7, 0.45)) + 0.13).b;
		float beat = 0.5 + 0.5 * sin(TIME * 1.7 + wp.y * 9.0 + wp.x * 5.0);
		float s = near_edge * cut(pick, 0.70 + 0.05 * beat, 0.02) * embers * (part == 0 ? 1.0 : 0.0) * (1.0 - COLOR.b * step(0.5, float(part == 1)));
		col = mix(col, ember, cut(s, 0.30, 0.05));
		col = mix(col, hot, cut(s, 0.55, 0.05));
		col = mix(col, ember, smoothstep(0.15, 0.45, cuts));
		col = mix(col, hot * 1.2, smoothstep(0.55, 0.9, cuts) * (0.6 + 0.4 * beat));
		float up = pow(1.0 - max(dot(n, v), 0.0), 3.0) * (0.2 + 0.8 * max(dot(n, normalize(back_dir)), 0.0));
		col = mix(col, ember * 0.9, cut(up, 0.42, 0.03) * 0.85 * (1.0 - smoothstep(0.55, 0.8, n.y)) * (part == 3 ? smoothstep(0.08, 0.2, UV.y) : 1.0));
	}
	ALBEDO = col;
}
