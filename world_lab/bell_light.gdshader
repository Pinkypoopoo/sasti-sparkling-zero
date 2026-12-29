shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
#define LIGHT
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/phone.gdshaderinc"
#include "res://world_lab/bell.gdshaderinc"

void vertex() {
	v_o = VERTEX;
	v_on = NORMAL;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float d = length(VERTEX);
	float a = atan(v_o.z, v_o.x);
	vec2 uv = vec2(a * r * 0.8, v_o.y);
	vec4 big = texture(noise_tex, uv * 0.045);
	vec4 fine = texture(noise_tex, uv * 0.31);
	vec3 n = normalize(v_n);
	bool within = dot(normalize(v_o.xz + 0.0001), v_on.xz) < -0.05 && v_o.y < r * 1.17;
	vec4 b = within ? vec4(0.0) : bronze(d, big, fine);
	float old = cut(0.5, b.z);
	float lit = mix(3.55, 4.35, old) - 0.5 * cut(0.66, fine.r * 0.5 + big.r * 0.5);
	lit = mix(mix(lit, 0.5, max(cut(0.30, b.y), b.w)), 5.0, cut(0.30, b.x));
	float dark = mix(0.35, 1.05, old * cut(0.40, fine.b));
	dark = mix(mix(dark, 0.0, max(cut(0.30, b.y), b.w)), 2.35, cut(0.30, b.x));
	vec3 see = normalize(v_w - CAMERA_POSITION_WORLD);
	dark = mix(dark, 3.3, within ? 0.0 : cut(0.80, 1.0 + dot(see, n) + (fine.r - 0.5) * 0.10) * cut(-0.25, n.y));
	if (within) {
		lit = 2.0;
		dark = 0.15;
	}
	float brush = (big.r - 0.5) * 0.24 + (fine.b - 0.5) * 0.16;
	float nl = dot(n, light_way) + brush;
	float t = mix(dark, lit, within ? 0.0 : max(cut(0.30, nl), 0.45 * cut(0.02, nl)));
	float ar = air(v_w, d);
	vec3 col = tone(mix(t, mix(3.1, 3.95, step(0.3, nl)), ar));
	if (lamps > 0) {
		int i;
		float k = lamp_near(v_w, n, i) + (fine.r - 0.5) * 0.12;
		col = lamplit(col, lit * 0.95, k, lamp_core[i], lamp_edge[i]);
	}
	ALBEDO = col;
}
