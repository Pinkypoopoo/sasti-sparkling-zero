shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
varying vec3 v_w;
varying vec3 c_dark;
varying vec3 c_lit;
varying float v_brush;
varying vec3 v_slope;

void vertex() {
	vec2 uv = field_uv(VERTEX.xz);
	VERTEX.y = textureLod(field_tex, uv, 0.0).r;
	v_w = VERTEX;
	float s = 0.5;
	float gx = textureLod(field_tex, uv + vec2(s, 0.0) / field_m, 0.0).r - textureLod(field_tex, uv - vec2(s, 0.0) / field_m, 0.0).r;
	float gz = textureLod(field_tex, uv + vec2(0.0, s) / field_m, 0.0).r - textureLod(field_tex, uv - vec2(0.0, s) / field_m, 0.0).r;
	NORMAL = normalize(vec3(-gx, 2.0 * s, -gz));
	v_slope = NORMAL;
}

void fragment() {
	float d = length(VERTEX);
	vec2 p = v_w.xz;
	vec4 f = texture(field_tex, field_uv(p));
	vec4 scar = texture(scar_tex, field_uv(p));
	vec4 fine = texture(noise_tex, p * 0.16);
	vec4 big = texture(noise_tex, p * 0.021);
	// earth under the grass: the tone of the meadow, darker, with flecks lying in the wind's way
	float t = meadow(p) - 0.75;
	vec2 lay = vec2(dot(p, wind_way), dot(p, vec2(-wind_way.y, wind_way.x)));
	t = mix(t, t - 1.0, hatch(lay, 0.34 * cut(0.66, fine.r), 0.07, d));
	t = mix(t, t + 0.8, hatch(lay + 3.7, 0.16 * cut(0.62, fine.g), 0.09, d));
	// old paving: big uneven flags, sunk joints, grass in them
	vec2 q = p / vec2(2.3, 1.7);
	q.x += 0.5 * mod(floor(q.y), 2.0);
	vec2 id = floor(q);
	vec2 e = abs(fract(q) - 0.5);
	vec2 rough = (texture(noise_tex, p * 0.33).rg - 0.5) * 0.06;
	float joint = max(e.x * 2.3, e.y * 1.7 + 0.30) + rough.x;
	float in_flag = 1.0 - cut(1.075, joint);
	float gone = step(0.34, h21(id * 1.7)); // some flags are missing
	float paved = cut(0.5, f.b + (fine.r - 0.5) * 0.35) * gone;
	float flag_t = 3.2 + floor(h21(id) * 3.0) * 0.32;
	flag_t = mix(flag_t, 2.2, cut(0.72, big.g * 0.5 + fine.r * 0.5));
	float crack = 1.0 - cut(0.010, abs(texture(noise_tex, p * 0.10 + h21(id) * 5.0).g - 0.5));
	flag_t = mix(flag_t, 0.6, crack * step(0.45, h21(id + 4.0)));
	flag_t = mix(flag_t, 1.0, hatch(p.yx + rough * 2.0, 0.20 * cut(0.80, fine.g), 0.06, d));
	t = mix(t, mix(0.25, flag_t, in_flag), paved);
	// torn earth
	float torn = cut(0.45, scar.g + (fine.r - 0.5) * 0.5);
	t = mix(t, 0.7 + 0.9 * cut(0.55, fine.g), torn);
	// the shore: dark wet mud
	float mud = 1.0 - cut(0.0, v_w.y + 0.03 + (fine.r - 0.5) * 0.10);
	t = mix(t, 1.1, mud);
	float a = air(v_w, d);
	v_brush = (fine.r - 0.5) * 0.35;
	c_lit = tone(mix(t, 3.9, a));
	c_dark = tone(mix(max(0.0, t - 2.3), 3.1, a));
	if (lamps > 0) {
		int i;
		float k = lamp_near(v_w, v_slope, i) + (fine.r - 0.5) * 0.10;
		c_lit = lamplit(c_lit, t, k, lamp_core[i], lamp_edge[i]);
		c_dark = lamplit(c_dark, t - 0.5, k, lamp_core[i], lamp_edge[i]);
	}
	ALBEDO = vec3(1.0);
	EMISSION = c_dark;
}

void light() {
	DIFFUSE_LIGHT += (c_lit - c_dark) * cut(0.5, ATTENUATION + v_brush * 0.5) * cut(0.16, dot(normalize(NORMAL), LIGHT) + v_brush * 0.3);
}
