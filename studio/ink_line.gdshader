shader_type spatial;
// The pen: a hull turned inside out, as wide as on paper, a little uneven.
render_mode unshaded, cull_front, shadows_disabled;
uniform float px = 1.05;
uniform float behind = 0.0; // metres it stands back: loose hair gets one outline, not one for every lock
uniform vec3 line_col : source_color = vec3(0.008, 0.008, 0.012);

uniform float own_eyes = 0.0;
varying float far;

void vertex() {
	vec4 e = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 c = PROJECTION_MATRIX * e;
	vec2 d = (PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xy;
	float live = 0.75 + 0.45 * sin(VERTEX.y * 37.0 + VERTEX.x * 29.0);
	float wide = clamp(3.4 / max(c.w, 0.3), 0.45, 1.6) * px * live * VIEWPORT_SIZE.y / 900.0;
	c.xy += normalize(d * VIEWPORT_SIZE + 1e-6) / VIEWPORT_SIZE * 2.0 * wide * c.w;
	c.z -= 0.00004 * c.w;
	vec4 deep = PROJECTION_MATRIX * vec4(e.xyz + normalize(e.xyz) * behind, 1.0);
	c.z = deep.z / deep.w * c.w;
	POSITION = c;
	far = c.w;
}

void fragment() {
	if (own_eyes > 0.5 && far < 0.34) {
		discard;
	}
	ALBEDO = line_col;
}
