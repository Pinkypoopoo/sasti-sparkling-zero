shader_type spatial;
// The thing in the far water (flock.gd): its body slides along one long arch, out of the lake and back into it. A black shape against the mist, a few pale
// strokes where the moon runs down its back, a drawn line of foam where it goes through the surface.
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform float gone_by = 0.0;     // 0 not yet up, 1 all of it is down again
uniform float arch_m = 210.0;    // how wide the arch is
uniform float arch_high = 62.0;
varying vec3 v_w;
varying vec3 v_n;
varying float v_z;

void vertex() {
	float s = VERTEX.z + (gone_by * 2.0 - 1.0) * (arch_m * 0.5 + 95.0); // where on the arch this ring of the body is
	float u = s / (arch_m * 0.5);
	float y = arch_high * (1.0 - u * u) - 6.0;
	float slope = -2.0 * u * arch_high / (arch_m * 0.5);
	float c = 1.0 / sqrt(1.0 + slope * slope);
	vec3 p = vec3(VERTEX.x, y + VERTEX.y * c, s - VERTEX.y * slope * c);
	v_z = VERTEX.z;
	vec3 n = vec3(NORMAL.x, NORMAL.y * c + NORMAL.z * slope * c, NORMAL.z * c - NORMAL.y * slope * c);
	VERTEX = p;
	NORMAL = n;
	v_w = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	v_n = normalize(mat3(MODEL_MATRIX) * n);
}

void fragment() {
	if (v_w.y < -0.03) { discard; }
	float t = 0.6;
	vec2 q = vec2(v_z, atan(v_n.y, length(v_n.xz)) * 9.0);
	float k = texture(noise_tex, q * vec2(0.012, 0.05)).r;
	float back = cut(0.62, v_n.y + (k - 0.5) * 0.5);
	t = mix(t, 2.6, back * (0.35 + 0.65 * cut(0.4, abs(fract(q.y * 1.4 + k * 2.0) - 0.5) * 2.0)));
	t = mix(t, 4.9, 1.0 - cut(1.4 + k * 1.6, v_w.y));
	float a = air(v_w, length(VERTEX));
	ALBEDO = tone(mix(t, 3.0, a * 0.42));
}
