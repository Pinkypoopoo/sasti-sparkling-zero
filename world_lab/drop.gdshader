shader_type spatial;
// One thrown drop: a pale tear that flies in a bow and stretches along its way. INSTANCE_CUSTOM: begin, life (s), size (m), its own number. COLOR rgb: speed / 60 + 0.5.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
varying vec2 v_p;
varying float v_far;

void vertex() {
	float t = clock - INSTANCE_CUSTOM.x;
	vec3 v0 = (COLOR.rgb - 0.5) * 60.0;
	vec3 at = MODEL_MATRIX[3].xyz + v0 * t + vec3(0.0, -4.9 * t * t, 0.0);
	vec3 v = v0 + vec3(0.0, -9.8 * t, 0.0);
	float alive = step(0.0, t) * step(t, INSTANCE_CUSTOM.y) * step(-0.1, at.y);
	float size = INSTANCE_CUSTOM.z * alive * (1.0 - 0.5 * t / INSTANCE_CUSTOM.y);
	vec3 p = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 go = (VIEW_MATRIX * vec4(v, 0.0)).xyz;
	vec2 along = normalize(go.xy + vec2(0.0001, 0.0));
	float long = 1.0 + min(length(go.xy) * 0.11, 3.2);
	vec2 q = VERTEX.xy * vec2(1.0, long) * size;
	p.xy += along * q.y + vec2(along.y, -along.x) * q.x;
	v_p = VERTEX.xy * 2.0;
	v_far = length(p);
	VERTEX = p;
}

void fragment() {
	float w = 0.78 * (1.0 - smoothstep(-0.2, 1.0, v_p.y)) * sqrt(max(1.0 - pow(min(v_p.y, 0.0), 2.0), 0.0)) + 0.10 * (1.0 - v_p.y);
	if (abs(v_p.x) > w) { discard; }
	ALBEDO = tone(v_p.x > w * 0.25 ? 3.7 : 4.95);
}
