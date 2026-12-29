shader_type spatial;
// What the dragon does to the water. Lying: rings and torn foam round the place where its body goes through the surface. Standing: water that falls from it.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform float clock = 0.0;
varying vec4 v_c;
varying vec3 v_w;

void vertex() {
	v_c = INSTANCE_CUSTOM; // x how strong, y a number of its own, z 1 = it stands, w = height in metres
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = length(VERTEX);
	float k = 0.0;
	float t = 4.8;
	if (v_c.z > 0.5) {
		vec2 p = UV - vec2(0.5, 0.0); // y 0 on top
		float n = texture(noise_tex, vec2(UV.x * 0.9 + v_c.y, UV.y * v_c.w * 0.010 - clock * 0.42 + v_c.y * 3.0)).b;
		float thin = texture(noise_tex, vec2(UV.x * 2.6 + v_c.y, UV.y * v_c.w * 0.012 - clock * 0.42)).r;
		k = cut(1.02 - 0.55 * v_c.x + 0.55 * abs(p.x) * 2.0 + 0.20 * UV.y, n * 0.7 + thin * 0.3 + 0.22);
		t = 4.2 + 0.7 * step(0.55, thin);
	} else {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float a = atan(p.y, p.x);
		vec4 n = texture(noise_tex, p * 0.42 + v_c.y + vec2(clock * 0.02, 0.0));
		vec4 m = texture(noise_tex, p * 1.3 - v_c.y);
		float core = 0.40 * v_c.x + (n.r - 0.5) * 0.22 + (m.g - 0.5) * 0.12;
		k = 1.0 - cut(core, r);
		k *= 1.0 - 0.9 * cut(0.62, m.r) * cut(core * 0.55, r);
		for (int i = 0; i < 4; i++) {
			float age = fract(clock * 0.16 + float(i) * 0.25 + v_c.y);
			float ring = 0.34 + age * 0.62;
			float w = 0.020 * (1.0 - age) * v_c.x;
			k = max(k, (1.0 - cut(w, abs(r + (n.g - 0.5) * 0.07 - ring))) * step(age * 0.9, m.b + 0.15));
		}
	}
	if (k < 0.5) { discard; }
	ALBEDO = tone(mix(t, 3.6, air(v_w, d) * 0.5));
}
