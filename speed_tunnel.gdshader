shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Speed streaks: a tube around the view axis. Only thin, stepped lines near the
// screen edges are opaque; the far end (screen centre) is always empty.

#include "res://grade.gdshaderinc"

uniform float intensity = 0.0;
uniform float lines = 56.0;
uniform float width_k = 0.5;   // C1: thinner, tapered streaks
uniform float margin = 0.18;   // C1: only the outer 18% of the screen
uniform vec3 ink : source_color = vec3(0.93, 0.91, 0.86);

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void fragment() {
	float slot = floor(UV.x * lines);
	float h = hash(slot + floor(TIME * 12.0) * 7.0);
	float across = abs(fract(UV.x * lines) - 0.5) * 2.0;
	float along = fract(UV.y * 3.0 - TIME * 6.0 + h * 3.0);
	float taper = smoothstep(0.0, 0.5, along) * (1.0 - smoothstep(0.55, 1.0, along));
	float streak = step(across, (h - 0.6) * 1.1 * width_k * (0.4 + 0.6 * taper)) * taper;
	// UV.y runs 0 (far) to 0.5 (beside the lens) on a cylinder's side.
	ALBEDO = GRADE_VIEW(ink);
	ALPHA = streak * intensity * smoothstep(0.4 - margin * 0.9, 0.4, UV.y);
}
