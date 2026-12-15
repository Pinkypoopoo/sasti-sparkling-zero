shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Ink blood: floor splats (ragged pool with droplets around it) and, with
// solid = 1, the flying drops. INSTANCE_CUSTOM: r = fade, g = seed.

#include "res://grade.gdshaderinc"

uniform vec3 blood : source_color = vec3(0.02, 0.012, 0.03);
uniform float solid = 0.0;

varying float fade;
varying float seed;

float hash(float n) {
	return fract(sin(n * 78.233) * 43758.5453);
}

void vertex() {
	fade = INSTANCE_CUSTOM.r;
	seed = INSTANCE_CUSTOM.g;
}

void fragment() {
	float mask = 1.0;
	if (solid < 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float turns = (atan(p.y, p.x) / TAU + 0.5) * 13.0;
		// A lumpy pool: the edge radius is eased between random points.
		float a = hash(floor(turns) + seed * 31.0);
		float b = hash(mod(floor(turns) + 1.0, 13.0) + seed * 31.0);
		float edge = 0.38 + 0.3 * mix(a, b, smoothstep(0.0, 1.0, fract(turns)));
		float drop_r = 0.82 + 0.14 * hash(floor(turns) * 5.0 + seed);
		float drop = step(length(vec2(abs(fract(turns) - 0.5) * r * 0.48, r - drop_r)), 0.07 * hash(floor(turns) + seed * 3.0));
		mask = max(step(r, edge), drop);
	}
	ALBEDO = grade_apply(blood);
	ALPHA = mask * fade * 0.94;
}
