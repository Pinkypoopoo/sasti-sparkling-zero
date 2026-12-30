shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// The shell that bursts off him as he awakens: its rim only, and only the far half of it (cull_front), so he stands before it.
#include "res://grade.gdshaderinc"
uniform vec3 core_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 edge_color : source_color = vec3(1.0, 0.32, 0.02);
uniform vec3 ink_color : source_color = vec3(0.02, 0.01, 0.03);
uniform float wobble = 0.09;
uniform float left = 1.0; // 1 at the start .. 0: the rim gets thinner until it is gone

void vertex() {
	VERTEX *= 1.0 + wobble * sin(dot(VERTEX, vec3(11.0, 17.0, 13.0)) + floor(TIME * 12.0) * 2.3);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = 0.44 * left;
	if (facing > rim) {
		discard;
	}
	ALBEDO = GRADE_VIEW(facing > rim * 0.86 ? ink_color : (facing > rim * 0.5 ? edge_color : core_color));
}
