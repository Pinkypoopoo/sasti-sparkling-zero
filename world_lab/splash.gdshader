shader_type spatial;
// Water that is thrown up: a crown of tongues that shoots out of the surface, leans outward, thins at the top and tears into threads and holes while it falls.
// One ring of quads (spray.gd). INSTANCE_CUSTOM: when it began, how long it lives (s), how wide (m), how high (m). COLOR.a its own number, r how much it leans.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#include "res://world_lab/sea.gdshaderinc"
varying float v_t;
varying float v_seed;
varying float v_up;
varying vec3 v_w;
varying float v_tall;

void vertex() {
	float t = (clock - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	v_t = t;
	v_seed = COLOR.a * 17.0;
	float a = UV.x * 6.2831853;
	float n = textureLod(noise_tex, vec2(UV.x * 1.0, v_seed * 0.13), 0.0).r;
	float m = textureLod(noise_tex, vec2(UV.x * 3.0, v_seed * 0.29 + 0.4), 0.0).g;
	float own = 0.35 + 0.65 * n + 0.55 * m * m; // every tongue has its own height and time
	float k = clamp(t * (1.12 - 0.22 * n), 0.0, 1.0);
	float up = k < 0.30 ? 1.0 - pow(1.0 - k / 0.30, 2.6) : 1.0 - pow((k - 0.30) / 0.70, 1.9);
	float high = INSTANCE_CUSTOM.w * own * max(up, 0.0);
	float wide = INSTANCE_CUSTOM.z * (0.42 + 0.85 * sqrt(clamp(t, 0.0, 1.0)));
	float y = UV.y;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 out_way = vec2(cos(a), sin(a));
	at.xz += out_way * wide * (1.0 + COLOR.r * y * y * (0.5 + 0.9 * t) + 0.10 * (m - 0.5));
	at.y += high * y - 0.25 - 0.10 * INSTANCE_CUSTOM.w * step(y, 0.01);
	if (t < 0.0 || t > 1.0) { at = vec3(0.0, -90.0, 0.0); }
	v_up = y;
	v_tall = high;
	v_w = at;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, vec2(UV.x * 5.0 + v_seed, v_up * 0.55 - v_t * 0.55 + v_seed * 0.3)).b;
	float m = texture(noise_tex, vec2(UV.x * 11.0 + v_seed, v_up * 1.3 - v_t * 1.1)).r;
	float torn = v_up * (0.50 + 0.55 * v_t) + smoothstep(0.45, 1.0, v_t) * 0.55;
	float body = n * 0.62 + m * 0.38;
	if (body < torn * 0.86) { discard; }
	float d = length(VERTEX);
	float t = mix(4.95, 3.9, cut(torn * 0.86 + 0.34, body)); // pale at the torn edge, the thick water behind it darker
	t = mix(t, 2.7, cut(torn * 0.86 + 0.58, body) * (1.0 - v_up * 0.6));
	t = FRONT_FACING ? t : t - 0.7;
	ALBEDO = tone(mix(t, 3.9, air(v_w, d) * 0.7));
}
