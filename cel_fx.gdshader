shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// B5 cel effect: hard two-band core with an ink rim, animated on 12 FPS steps.
// F3 extends this; keep new shapes as uniforms here.

uniform vec3 core_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 edge_color : source_color = vec3(0.85, 0.15, 0.2);
uniform vec3 ink_color : source_color = vec3(0.02, 0.01, 0.03);
uniform float wobble = 0.12;
uniform float step_fps = 12.0;
// 1 = only the rim is drawn, so a big shell never fills the screen.
uniform float hollow = 0.0;
#include "res://grade.gdshaderinc"

void vertex() {
	float frame = floor(TIME * step_fps);
	float n = sin(dot(VERTEX, vec3(11.0, 17.0, 13.0)) + frame * 2.3);
	VERTEX *= 1.0 + n * wobble;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	if (hollow > 0.5 && facing > 0.45) {
		discard;
	}
	vec3 col = facing > 0.72 ? core_color : edge_color;
	ALBEDO = grade_apply(facing < 0.34 ? ink_color : col);
}
