shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/bell.gdshaderinc"
varying vec3 c_dark;
varying vec3 c_lit;
varying float v_strokes;
varying float v_brush;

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
	bool within = dot(normalize(v_o.xz + 0.0001), v_on.xz) < -0.05 && v_o.y < r * 1.17;
	vec4 b = within ? vec4(0.0) : bronze(d, big, fine);
	float old = cut(0.5, b.z);
	float lit = mix(3.55, 4.35, old) - 0.5 * cut(0.66, fine.r * 0.5 + big.r * 0.5);
	lit = mix(lit, 0.5, max(cut(0.30, b.y), b.w));
	lit = mix(lit, 5.0, cut(0.30, b.x));
	float dark = mix(0.35, 1.05, old * cut(0.40, fine.b));
	dark = mix(dark, 0.0, max(cut(0.30, b.y), b.w));
	dark = mix(dark, 2.35, cut(0.30, b.x));
	vec3 see = normalize(v_w - CAMERA_POSITION_WORLD);
	float rim = within ? 0.0 : cut(0.80, 1.0 + dot(see, normalize(v_n)) + (fine.r - 0.5) * 0.10) * cut(-0.25, v_n.y);
	dark = mix(dark, 3.3, rim);
	if (within) {
		lit = 2.0;
		dark = 0.15 + 0.9 * hatch(vec2(v_o.y, a * r), 0.25, 0.10, d) * step(v_o.y, r * 0.5);
	}
	v_strokes = hatch(vec2(uv.y * 0.8 + uv.x * 0.6, uv.x * 0.8 - uv.y * 0.6), 0.55, 0.075, d);
	v_brush = (big.r - 0.5) * 0.24 + (fine.b - 0.5) * 0.16;
	float ar = air(v_w, d);
	c_dark = tone(mix(dark, 3.1, ar));
	c_lit = tone(mix(lit, 3.95, ar));
	if (lamps > 0) {
		int i;
		float k = lamp_near(v_w, normalize(v_n), i) + (fine.r - 0.5) * 0.12;
		c_lit = lamplit(c_lit, lit, k, lamp_core[i], lamp_edge[i]);
		c_dark = lamplit(c_dark, lit * 0.9, k, lamp_core[i], lamp_edge[i]);
	}
	ALBEDO = vec3(1.0);
	EMISSION = c_dark;
}

void light() {
	float nl = dot(normalize(NORMAL), LIGHT) + v_brush;
	float sun = cut(0.5, ATTENUATION + v_brush * 0.4);
	DIFFUSE_LIGHT += (c_lit - c_dark) * max(cut(0.30, nl) * sun, cut(0.02, nl) * sun * (1.0 - v_strokes) * 0.62);
}
