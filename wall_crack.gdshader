shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Spiderweb crater on the wall a fighter was slammed into. INSTANCE_CUSTOM:
// r = fade, g = seed.

#include "res://grade.gdshaderinc"

uniform vec3 ink : source_color = vec3(0.015, 0.012, 0.022);
uniform vec3 lip : source_color = vec3(0.8, 0.78, 0.74);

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
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float turns = atan(p.y, p.x) / TAU + 0.5;
	float spokes = 11.0;
	// Uneven wedges, so the spokes do not look like a wheel.
	float uneven = turns + 0.022 * sin(turns * TAU * 3.0 + seed * 20.0) + 0.012 * sin(turns * TAU * 7.0 + seed * 41.0);
	float wedge = floor(uneven * spokes);
	// Each spoke wanders a little as it runs out.
	float bend = (hash(wedge + seed * 17.0) - 0.5) * 0.35 + 0.06 * sin(r * 17.0 + wedge * 3.0 + seed * 9.0);
	float across = abs(fract(uneven * spokes) - 0.5 - bend) * r / spokes * TAU;
	float reach = 0.35 + 0.65 * hash(wedge * 3.1 + seed * 5.0);
	float line_w = 0.028 * (1.0 - r) + 0.006;
	float spoke = step(across, line_w) * step(r, reach);
	// A broken-concrete lip beside each line, so it reads on a dark wall too.
	float spoke_lip = step(across, line_w + 0.01) * step(r, reach);
	// Two broken rings, straight between the spokes.
	float ring = 0.0;
	float ring_lip = 0.0;
	for (int i = 1; i < 3; i++) {
		// Each segment slants from one radius to another.
		float at = float(i) * 0.24 + mix(-0.08, 0.1, hash(wedge + float(i) * 11.0 + seed)) + (fract(uneven * spokes) - 0.5) * (hash(wedge * 5.0 + float(i)) - 0.5) * 0.2;
		float kept = step(0.55, hash(wedge * 7.0 + float(i) + seed));
		ring = max(ring, step(abs(r - at), 0.014) * kept);
		ring_lip = max(ring_lip, step(abs(r - at), 0.022) * kept);
	}
	float hole = step(r, 0.13 + 0.05 * hash(floor(turns * 24.0) + seed));
	float mask = max(max(spoke, ring), hole);
	float edge = step(r, 0.19 + 0.05 * hash(floor(turns * 24.0) + seed));
	float pale = max(max(spoke_lip, ring_lip), edge) * (1.0 - mask);
	ALBEDO = grade_apply(mix(ink, lip, pale));
	ALPHA = max(mask, pale) * fade;
}
