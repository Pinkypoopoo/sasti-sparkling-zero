shader_type spatial;
// The ink lines that run out of a heavy blow (target_scene.gdshader draws them over the finished picture; that picture has to be copied for it, which a phone
// pays for dearly). Here they lie before everything, only round a fighter they go behind him, so they never cross the two and nothing is copied.
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
uniform float ink_rush = 0.0;     // 0..1
uniform vec2 impact_at = vec2(0.5);
uniform vec3 impact_col : source_color = vec3(0.9, 0.08, 0.05);
uniform float impact_seed = 0.0;
uniform vec4 who[2];              // each fighter on the screen: middle (0..1), half his height, metres from the lens; w 0 = not there
uniform float floor_y = 0.0;
varying vec3 v_ray;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	vec4 at = INV_PROJECTION_MATRIX * vec4(VERTEX.xy, 1.0, 1.0);
	v_ray = mat3(INV_VIEW_MATRIX) * (at.xyz / -at.z); // 1 m deep
}

float h1(float n) {
	return fract(sin(n * 91.345 + impact_seed) * 47453.5453);
}
float wedges(float a, float r, float count, float from, float wide) {
	float cell = a * count;
	float id = mod(floor(cell), count);
	float start = from + 0.42 * h1(id);
	float half_w = wide * (0.25 + 0.75 * h1(id + 40.0)) * smoothstep(start, start + 0.75, r);
	return step(start, r) * step(abs(fract(cell) - 0.5 + 0.5 * (h1(id + 80.0) - 0.5) * 0.5), half_w);
}

void fragment() {
	vec2 out_of = (SCREEN_UV - impact_at) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	float ring = length(out_of);
	float open = mix(0.62, 0.20, ink_rush);
	if (ring < open) { discard; }
	float deep = 0.3;
	for (int i = 0; i < 2; i++) {
		vec2 q = (SCREEN_UV - who[i].xy) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 0.8);
		if (who[i].w > 0.0 && length(q) < who[i].z * 1.9) {
			float ground = v_ray.y < -0.001 ? (floor_y - CAMERA_POSITION_WORLD.y) / v_ray.y - 0.5 : 9999.0;
			deep = max(deep, min(who[i].w + 1.4, ground));
		}
	}
	vec4 z = PROJECTION_MATRIX * vec4(0.0, 0.0, -deep, 1.0);
	DEPTH = z.z / z.w;
	float a = atan(out_of.y, out_of.x) / 6.283185 + 0.5;
	float ink = max(wedges(a, ring, 46.0, open, 0.42 * ink_rush), wedges(a + 0.017, ring, 97.0, open + 0.10, 0.34 * ink_rush));
	float red = wedges(a + 0.4, ring, 53.0, open, 0.20 * ink_rush) * (1.0 - ink);
	float white = wedges(a + 0.7, ring, 41.0, open + 0.04, 0.13 * ink_rush);
	ALBEDO = mix(mix(vec3(0.006, 0.003, 0.004), impact_col, red), vec3(1.0, 0.95, 0.88), white);
	ALPHA = max(max(ink, red), white);
}
