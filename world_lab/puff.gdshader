shader_type spatial;
// Dust and spray as a draughtsman does it: a heap of round lobes with an ink line below and a pale cap, growing fast, then eaten away from inside. No soft edge.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
uniform float step_fps = 24.0;
varying float v_t;
varying float v_seed;
varying float v_tone;
varying vec3 v_w;

void vertex() {
	float t = floor((clock - INSTANCE_CUSTOM.x) * step_fps) / step_fps;
	float life = INSTANCE_CUSTOM.y;
	v_t = t / life;
	v_seed = INSTANCE_CUSTOM.w;
	v_tone = COLOR.a;
	float slow = (1.0 - exp(-t * 3.2)) / 3.2;
	vec3 at = MODEL_MATRIX[3].xyz + COLOR.rgb * slow + vec3(0.0, v_tone > 4.6 ? -5.5 * t * t : 0.25 * t, 0.0);
	float size = INSTANCE_CUSTOM.z * (0.45 + 1.5 * (1.0 - exp(-t * 4.5)));
	if (v_t < 0.0 || v_t > 1.0) { size = 0.0; }
	// dust never stands in the way: it is small close to the lens, and it parts between the lens and whoever fights
	vec3 lens = CAMERA_POSITION_WORLD;
	size *= smoothstep(1.5, 7.0, distance(at, lens));
	for (int i = 0; i < 2; i++) {
		vec2 way = feet[i].xz - lens.xz;
		float len = max(length(way), 0.01);
		float along = dot(at.xz - lens.xz, way) / (len * len);
		float beside = length(at.xz - lens.xz - way * along);
		float open_k = feet[i].w * step(0.0, along) * (1.0 - smoothstep(1.0, 1.12, along));
		size *= mix(1.0, smoothstep(0.2, 2.6, beside) * 0.8 + 0.2, open_k);
	}
	v_w = at;
	vec3 p = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	p.xy += VERTEX.xy * size;
	VERTEX = p;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float d = 9.0;
	float cap = 9.0;
	for (int i = 0; i < 7; i++) {
		float a = 6.2832 * (float(i) + h11(float(i) + v_seed * 31.0) * 0.7) / 7.0;
		float r = 0.24 + 0.20 * h11(float(i) * 2.3 + v_seed * 17.0);
		vec2 c = vec2(cos(a), sin(a) * 0.72) * (0.34 + 0.14 * v_t);
		d = min(d, length(p - c) - r);
		cap = min(cap, length(p - c - vec2(-0.07, 0.10)) - r * 0.86);
	}
	d = min(d, length(p) - 0.36);
	float n = texture(noise_tex, p * 0.16 + v_seed).r * 0.6 + texture(noise_tex, p * 0.23 + v_seed * 3.0).g * 0.4;
	float eaten = smoothstep(0.42, 1.0, v_t);
	if (d > 0.0 || n < eaten * 1.02) {
		discard;
	}
	float t = mix(v_tone - 1.1, v_tone, 1.0 - cut(0.0, cap));
	t = mix(t, 0.4, cut(-0.030, d) * step(p.y, 0.25 + n * 0.3) * step(v_tone, 4.6));
	t = mix(t, 0.8, (1.0 - cut(eaten * 1.02 + 0.045, n)) * step(0.03, eaten) * step(v_tone, 4.6));
	ALBEDO = tone(mix(t, 3.6, air(v_w, length(VERTEX))));
}
