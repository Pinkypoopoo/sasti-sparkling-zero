shader_type spatial;
// The dragon's water: a hard jet from its throat to the stone. A tube one wide and one long (z 0 = its mouth), pale strands that run along it, torn at the rim.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform float clock = 0.0;
uniform float long_m = 30.0;
uniform float power = 1.0;
varying vec3 v_w;

void vertex() {
	float a = UV.x * 6.2831853;
	float z = UV.y;
	float n = textureLod(noise_tex, vec2(UV.x * 2.0, z * long_m * 0.03 - clock * 2.6), 0.0).g;
	float r = (0.35 + 0.75 * z + 0.55 * (n - 0.35) * (0.4 + z)) * power * (0.94 + 0.06 * sin(clock * 47.0));
	VERTEX = vec3(cos(a) * r, sin(a) * r, z * long_m);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 u = vec2(UV.x * 3.0, UV.y * long_m * 0.022 - clock * 2.4);
	float n = texture(noise_tex, u).b;
	float m = texture(noise_tex, u * vec2(3.0, 1.7) + 0.3).r;
	float hole = 0.22 + 0.30 * UV.y + 0.6 * (1.0 - power);
	if (n * 0.65 + m * 0.35 < hole) { discard; }
	float t = n > 0.72 ? 3.3 : (m > 0.80 ? 2.3 : 4.95);
	ALBEDO = tone(FRONT_FACING ? t : t - 1.0);
}
