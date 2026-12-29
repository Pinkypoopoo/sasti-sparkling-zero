shader_type spatial;
// Old stone and iron for a phone: the same drawing as stone.gdshader with a third of the looks into pictures, and the moonlight taken from shade.res.
render_mode unshaded, fog_disabled, shadows_disabled;
#define LIGHT
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/phone.gdshaderinc"
uniform float lit_tone = 4.1;
uniform float dark_tone = 0.35;
uniform float hatch_m = 0.055;
uniform float moss = 0.5;
uniform float back_light = 1.0;
uniform vec2 block = vec2(1.7, 0.78);
uniform float courses = 1.0;
uniform float wet_y = -99.0;
uniform float moves = 0.0; // 1 = an animal or a piece that flies: it carries no shade of its own place
varying vec3 v_w;
varying vec3 v_n;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	float d = length(VERTEX);
	vec3 n = normalize(v_n);
	vec3 a = abs(n);
	vec2 uv = a.y > a.x && a.y > a.z ? v_w.xz : (a.x > a.z ? v_w.zy : v_w.xy);
	vec4 big = texture(noise_tex, uv * 0.045);
	vec4 fine = texture(noise_tex, uv * 0.31);
	float lit = lit_tone - 0.45 * cut(0.62, big.r * 0.7 + fine.r * 0.3);
	float top = cut(0.62, n.y + (fine.r - 0.5) * 0.5);
	lit = mix(lit, 3.0, top * cut(1.0 - moss, big.g * 0.6 + fine.g * 0.4 + 0.12));
	float crack = 1.0 - cut(0.010, abs(big.g - 0.5) + 0.20 * step(0.55, big.b));
	lit = mix(lit, 0.4, crack);
	lit = mix(lit, 1.2, 1.0 - cut(wet_y + 0.12 * (fine.r - 0.5), v_w.y));
	// pen strokes: every second one goes when they come too close together
	float lod = max(log2(max(d, 0.5) * 0.16), 0.0);
	float y = (uv.y * 0.80 - uv.x * 0.60) / (hatch_m * exp2(floor(lod))) + (big.b - 0.5) * 2.0;
	float w = 0.62 * mix(1.0, 1.0 - fract(lod), mod(floor(y), 2.0)) * smoothstep(0.10, 0.55, fine.g);
	float aa = fwidth(y) * 2.0;
	float stroke = 1.0 - smoothstep(w - aa, w + aa, abs(fract(y) - 0.5) * 2.0);
	float brush = (big.r - 0.5) * 0.30 + (fine.b - 0.5) * 0.22;
	float ar = air(v_w, d);
	float seam = courses > 0.0 ? joints(uv, block, d) * step(0.34, big.b) * courses : 0.0;
	float back = cut(0.34, dot(n, vec3(0.50, -0.38, 0.62)) + brush * 1.4) * back_light;
	vec3 dark = tone(mix(dark_tone + max(back * 0.55, seam * 1.05), 3.1, ar));
	vec3 light_c = tone(mix(mix(lit, 1.3, seam * 0.85), 3.95, ar));
	float nl = dot(n, light_way) + brush;
	float open_sky = mix(cut(0.0, v_w.y - shade_top(v_w.xz + n.xz * 0.75) + brush * 0.8), 1.0, moves);
	float part = cut(0.02, nl) * (1.0 - stroke);
	vec3 col = mix(dark, light_c, max(cut(0.30, nl), part * 0.62) * open_sky);
	if (lamps > 0) {
		int i;
		float k = lamp_near(v_w, n, i) + (fine.r - 0.5) * 0.12;
		col = lamplit(col, mix(dark_tone, mix(3.9, 0.3, max(crack, 0.85 * stroke * cut(0.45, big.r))), step(0.05, lit_tone)), k, lamp_core[i], lamp_edge[i]);
	}
	ALBEDO = col;
}
