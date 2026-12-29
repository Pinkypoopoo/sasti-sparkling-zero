shader_type spatial;
// Pale fish just under the skin of the water: a leaf-shaped body that bends, a veil of a tail. They swim slow rounds and dart from every blow.
render_mode unshaded, blend_mix, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform, depth_draw_never;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
varying vec2 v_p;
varying vec3 v_w;
varying float v_id;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float t = clock;
	vec3 home = MODEL_MATRIX[3].xyz;
	vec3 lens = CAMERA_POSITION_WORLD;
	home.xz = lens.xz + mod(home.xz - lens.xz + 36.0, 72.0) - 36.0;
	float land_y = height_at(home.xz);
	home.y = -0.018;
	float here = 1.0 - step(-0.24, land_y);
	float r = 1.2 + 2.6 * c.x;
	float dir = c.y > 0.5 ? 1.0 : -1.0;
	float a = t * (0.35 + 0.35 * c.z) * dir + c.w * 6.28;
	vec3 at = home + vec3(cos(a) * r, 0.0, sin(a) * r * 0.7);
	vec3 hit = pushed(at.xz);
	at.xz += hit.xy * 3.4;
	vec2 go = normalize(vec2(-sin(a), cos(a) * 0.7) * dir + hit.xy * 1.5);
	vec2 side = vec2(-go.y, go.x);
	float size = (0.34 + 0.30 * c.z) * here;
	float s = VERTEX.z; // 1 = head
	float swing = sin(t * (5.0 + 14.0 * length(hit.xy)) + c.w * 20.0 + s * 2.4) * 0.16 * (1.0 - s) * 0.7;
	at.xz += (go * s + side * (VERTEX.x * 0.36 + swing)) * size;
	v_p = VERTEX.xz;
	v_id = c.w;
	v_w = at;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	float s = v_p.y;
	float x = abs(v_p.x);
	float body = 0.62 * sqrt(max(0.0, 1.0 - pow((s - 0.30) / 0.68, 2.0)));
	float tail = s < -0.30 ? (0.10 + 0.85 * smoothstep(-0.30, -1.0, s)) * (1.0 - 0.35 * step(0.93, -s)) : 0.0;
	float fin = 0.95 * step(abs(s - 0.32 + x * 0.35), 0.10) * step(0.3, x);
	float w = max(body, max(tail, fin));
	float a = 1.0 - cut(w, x);
	if (a < 0.02) {
		discard;
	}
	float t = 4.1 - 0.9 * step(0.5, h21(floor(v_p * vec2(2.5, 5.0)) + v_id * 9.0)) * step(x, body);
	t = mix(t, 1.4, cut(w - 0.16, x) * step(x, body + 0.01));
	ALBEDO = tone(mix(t, 3.8, air(v_w, length(VERTEX))));
	ALPHA = a * 0.72;
}
