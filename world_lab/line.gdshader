shader_type spatial;
// Every edge of a drawn mesh, as a pen line. One quad per edge, turned to the lens here: creases always show, the round ones only while they are the
// outline. Width is counted in pixels and breathes with pen pressure, so it is ink from any distance.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, ambient_light_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform float width_m = 0.030;  // real width near the lens
uniform float px_min = 0.9;     // at 1080 lines
uniform float px_max = 6.5;
uniform float line_gain = 1.0;  // slider
varying vec3 v_w;
uniform float ink_tone = 0.0;

void vertex() {
	vec3 a = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 b = (MODELVIEW_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	mat3 turn = transpose(inverse(mat3(MODELVIEW_MATRIX)));
	vec3 na = turn * CUSTOM1.xyz;
	vec3 nb = turn * CUSTOM2.xyz;
	float fa = dot(na, -a);
	float fb = dot(nb, -a);
	bool outline = fa * fb <= 0.0;
	bool crease = CUSTOM1.w > 0.5;
	bool gone = !outline && (!crease || (fa < 0.0 && fb < 0.0)) || a.z > -0.06 || b.z > -0.06;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (gone) {
		POSITION = vec4(0.0, 0.0, -10.0, 1.0);
	} else {
		float press = textureLod(noise_tex, v_w.xz * 0.21 + v_w.yy * vec2(0.17, 0.29), 0.0).g;
		float px = width_m * PROJECTION_MATRIX[1][1] * 540.0 / -a.z;
		px = clamp(px, px_min, px_max) * line_gain * mix(0.30, 1.55, press) * (outline ? 1.45 : 0.85);
		vec4 ca = PROJECTION_MATRIX * vec4(a * 0.9965 , 1.0);
		vec4 cb = PROJECTION_MATRIX * vec4(b * 0.9965, 1.0);
		vec2 way = cb.xy / cb.w - ca.xy / ca.w;
		way.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
		way = normalize(way + vec2(0.000001, 0.0));
		vec2 off = vec2(-way.y, way.x) * CUSTOM0.w - way * 0.35; // CUSTOM0.w: which side, seen from this end
		off.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
		ca.xy += off * px / 1080.0 * ca.w;
		POSITION = ca;
	}
}

void fragment() {
	float d = length(VERTEX);
	ALBEDO = tone(mix(ink_tone, 3.1, air(v_w, d)));
}
