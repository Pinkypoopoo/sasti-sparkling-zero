shader_type spatial;
// The light of a lamp on the ground: two flat steps with a torn edge, laid over whatever is there.
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_draw_never;
#include "res://world_lab/ink.gdshaderinc"
uniform vec3 row = vec3(8.4, 112.0, 12.0); // the lamps stand in two rows: x, first z, metres from one to the next
varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 foot = vec2(sign(v_w.x) * row.x, row.y - round((row.y - v_w.z) / row.z) * row.z);
	vec4 n = texture(noise_tex, v_w.xz * 0.09);
	float r = length(v_w.xz - foot) + (n.r - 0.5) * 1.5;
	float k = (1.0 - cut(1.55, r)) * 0.42 + (1.0 - cut(2.75, r)) * 0.24;
	ALBEDO = tone(5.0);
	ALPHA = k * (1.0 - air(v_w, length(VERTEX)));
}
