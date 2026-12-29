shader_type spatial;
// Pale moths over the grass. Each keeps to its own place and is thrown up and away by whatever pushes the air there, then finds its way back.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
varying vec2 v_p;
varying vec3 v_w;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float t = clock;
	vec3 home = MODEL_MATRIX[3].xyz;
	vec3 lens = CAMERA_POSITION_WORLD;
	home.xz = lens.xz + mod(home.xz - lens.xz + 30.0, 60.0) - 30.0;
	float land_y = height_at(home.xz);
	home.y = land_y;
	float here = step(-0.02, land_y);
	vec3 hit = pushed(home.xz);
	vec3 at = home;
	at.x += sin(t * (0.5 + c.x * 0.4) + c.y * 40.0) * 1.3 + sin(t * 1.9 + c.z * 20.0) * 0.35;
	at.z += cos(t * (0.4 + c.y * 0.4) + c.x * 40.0) * 1.3 + cos(t * 2.3 + c.x * 20.0) * 0.35;
	at.y += 0.35 + 1.1 * c.z * c.z + 0.22 * sin(t * 2.1 + c.w * 30.0);
	at.xz += hit.xy * 2.4;
	at.y += length(hit) * 1.7;
	at.xz += wind_way * gust(home.xz) * wind * 1.2;
	float flap = sin(t * 34.0 + c.w * 9.0) * 0.95;
	float a = c.x * 6.28 + sin(t * 0.8 + c.y * 10.0) * 1.6;
	vec3 go = vec3(sin(a), 0.25, cos(a));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), go));
	float size = (0.020 + 0.022 * c.y) * here;
	vec3 wing = side * VERTEX.x * cos(flap) + vec3(0.0, 1.0, 0.0) * abs(VERTEX.x) * sin(flap);
	at += (wing * 1.25 + go * VERTEX.z * 0.8) * size;
	v_p = VERTEX.xz;
	v_w = at;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(abs(v_p.x), v_p.y);
	float up = length((p - vec2(0.52, 0.30)) * vec2(1.0, 1.25)) - 0.46;
	float low = length((p - vec2(0.38, -0.42)) * vec2(1.1, 1.0)) - 0.34;
	float body = max(p.x - 0.09, abs(p.y) - 0.6);
	if (min(min(up, low), body) > 0.0) {
		discard;
	}
	float t = body < 0.0 ? 0.6 : 4.95 - 1.6 * step(abs(length(p - vec2(0.55, 0.32)) - 0.12), 0.05);
	ALBEDO = tone(mix(t, 4.0, air(v_w, length(VERTEX)) * 0.6));
}
