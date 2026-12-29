shader_type spatial;
render_mode cull_front, unshaded;
#include "res://grade.gdshaderinc"
#include "res://sprite_lab/flesh.gdshaderinc"
// The pen. Two shells of the same mesh: `outer` = 1 lies half a metre behind him, so only the edge of the whole figure (and of a limb far before the body)
// gets the thick line; `outer` = 0 lies close and draws the thin lines inside. Both are as wide as a pen on the figure, so he keeps his look near and far.
instance uniform vec4 hit_flash : instance_index(3);
uniform float outer = 0.0;
uniform float wide = 0.0028;        // metres on the figure
uniform float least = 1.5;          // pixels at 1080p
uniform float most = 7.0;
uniform float back = 0.012;         // metres behind him
uniform float living = 0.55;        // how much the line swells and thins
uniform vec3 ink : source_color = vec3(0.045, 0.028, 0.055);
uniform float hull_cull = 0.4;
uniform float hair_flat = 0.0;      // no thin lines on pressed hair
uniform float head = 0.0;           // 1 = the head: its neck ends inside the collar and gets no line there
varying float v_away;
varying vec3 v_rest;
varying float v_hang;

void vertex() {
	v_rest = CUSTOM0.xyz;
	v_hang = step(1.5, CUSTOM0.w);
	VERTEX += TANGENT * swell(CUSTOM0.xyz, UV2.x);
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * TANGENT);
	v_away = dot(n, normalize(-at.xyz));
	vec4 clip = PROJECTION_MATRIX * at;
	vec4 behind = PROJECTION_MATRIX * vec4(at.xyz + normalize(at.xyz) * (v_hang > 0.5 ? max(back, 0.060) : back), 1.0); // the coat has a lining: its line must not come through the cloth
	vec2 way = n.xy * sign(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1])); // the picture may be upside down here
	float len = length(n.xy);
	if (len > 0.0001) {
		float per_m = abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5 / max(clip.w, 0.05);
		float k = VIEWPORT_SIZE.y / 1080.0;
		vec3 r = CUSTOM0.xyz;
		float swell = 0.5 + 0.5 * sin(r.y * 23.0 + sin(r.x * 31.0 + r.z * 27.0) * 2.0);
		float w = clamp(wide * per_m, least * k, most * k);
		w *= mix(1.0, mix(0.25, 1.35, swell), living);
		w *= mix(1.0, 1.0 + 0.7 * clamp(dot(n.xy / len, vec2(0.55, -0.83)), 0.0, 1.0), outer); // heavier below and on the side away from the light
		w *= mix(clamp(COLOR.g, 0.0, 1.0), 1.0, outer * 0.7);
		w *= head > 0.5 ? smoothstep(1.500, 1.520, r.y) : 1.0;
		w *= hair_flat > 0.5 && outer < 0.5 && UV2.x > 3.5 && UV2.x < 7.5 ? 0.0 : 1.0;
		clip.xy += way / len * w * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	clip.z = behind.z / behind.w * clip.w;
	POSITION = clip;
}

void fragment() {
	if (v_away < -hull_cull || rip(v_rest, v_hang) > 0.0) { discard; }
	ALBEDO = GRADE_VIEW(mix(ink, hit_flash.rgb, hit_flash.a > 0.001 && hit_flash.a < 1.5 ? hit_flash.a : 0.0));
}
