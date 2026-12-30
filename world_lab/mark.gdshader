shader_type spatial;
// Where the next blow comes down: a circle of pen strokes on the ground that closes until it lands. A flat square, 2 x 2.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;
#include "res://world_lab/ink.gdshaderinc"
uniform float k = 0.0; // 0 it begins .. 1 now

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) / 6.2831853;
	float n = texture(noise_tex, vec2(a * 3.0, r * 0.2)).r;
	float ring = 1.0 - cut(0.030 + 0.03 * n, abs(r - 0.92));
	float run = mix(0.90, 0.10, k);
	float closing = (1.0 - cut(0.05, abs(r - run))) * step(0.25, n);
	float rays = step(run, r) * step(r, 0.90) * step(0.80 - 0.25 * k, fract(a * 44.0 + 0.4 * n)) * step(0.30, texture(noise_tex, vec2(a * 9.0, 0.3)).g);
	if (max(max(ring, closing), rays) < 0.5) { discard; }
	ALBEDO = accent * 1.15;
}
