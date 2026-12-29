shader_type spatial;
// Water that falls from the dragon, in standing sheets. INSTANCE_CUSTOM: how strong, a number of its own, -, height in metres.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform float clock = 0.0;
varying vec4 v_c;
varying vec3 v_w;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = length(VERTEX);
	float k = 0.0;
	float t = 4.8;
	vec2 p = UV - vec2(0.5, 0.0); // y 0 on top
	float n = texture(noise_tex, vec2(UV.x * 0.9 + v_c.y, UV.y * v_c.w * 0.010 - clock * 0.42 + v_c.y * 3.0)).b;
	float thin = texture(noise_tex, vec2(UV.x * 2.6 + v_c.y, UV.y * v_c.w * 0.012 - clock * 0.42)).r;
	k = cut(1.02 - 0.55 * v_c.x + 0.55 * abs(p.x) * 2.0 + 0.20 * UV.y, n * 0.7 + thin * 0.3 + 0.22);
	t = 4.2 + 0.7 * step(0.55, thin);
	if (k < 0.5) { discard; }
	ALBEDO = tone(mix(t, 3.6, air(v_w, d) * 0.5));
}
