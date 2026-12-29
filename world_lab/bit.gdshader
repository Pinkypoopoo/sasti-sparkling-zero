shader_type spatial;
// Blades torn out by a blow: they fly, tumble, come down and stay on the ground until the round ends. All of it is worked out from the moment they left.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
varying float v_tone;
varying vec3 v_w;

void vertex() {
	float t = clock - INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.w;
	vec3 from = MODEL_MATRIX[3].xyz;
	vec3 vel = COLOR.rgb;
	float drag = 1.7;
	float s = (1.0 - exp(-t * drag)) / drag;
	vec3 at = from + vel * s;
	at.y += -4.2 * t * t * 0.5 - 1.2 * (t - s);
	at.xz += wind_way * wind * 0.9 * (t - s);
	float ground = INSTANCE_CUSTOM.z + 0.03;
	float rest = step(at.y, ground);
	if (at.y < ground) { // it lies where it came down
		float td = 0.45 + max(vel.y, 0.0) * 0.16;
		float sd = (1.0 - exp(-td * drag)) / drag;
		at = from + vel * sd;
		at.xz += wind_way * wind * 0.9 * (td - sd);
		at.y = ground;
	}
	float a = seed * 40.0 + (1.0 - rest) * t * (9.0 + 12.0 * seed);
	float b = seed * 17.0 + (1.0 - rest) * t * 7.0;
	vec3 go = rest > 0.5 ? vec3(cos(seed * 40.0), 0.05, sin(seed * 40.0)) : normalize(vec3(cos(a) * cos(b), sin(b), sin(a) * cos(b)));
	vec3 side = normalize(cross(go, normalize(CAMERA_POSITION_WORLD - at)));
	float size = INSTANCE_CUSTOM.y * step(0.0, t) * step(INSTANCE_CUSTOM.x, 90000.0) * step(-90.0, INSTANCE_CUSTOM.x);
	size *= smoothstep(0.7, 2.2, distance(CAMERA_POSITION_WORLD, at)); // none right before the eye
	at += go * VERTEX.y * size * 0.5 + side * VERTEX.x * size * 0.07 * (1.0 - 0.8 * VERTEX.y);
	v_tone = COLOR.a - rest * 0.6;
	v_w = at;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	ALBEDO = tone(mix(v_tone, 3.9, air(v_w, length(VERTEX))));
}
