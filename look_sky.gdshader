shader_type sky;
// Anime sky: gradient, two-tone painted cloud bands and a stylised sun. No
// textures and no TIME, so the radiance map is only redrawn when a look changes.

uniform vec3 sky_top : source_color = vec3(0.1, 0.1, 0.2);
uniform vec3 sky_horizon : source_color = vec3(0.6, 0.4, 0.4);
uniform vec3 sky_ground : source_color = vec3(0.1, 0.1, 0.1);
uniform vec3 cloud_color : source_color = vec3(0.9, 0.7, 0.6);
uniform float cloud_amount = 0.5;
uniform vec3 sun_color : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 sun_dir = vec3(0.5, 0.6, 0.6);
uniform float a5_paint = 0.0; // painted far ridge, moon ring and ink stars (0 = off)

global uniform float perf_cheap; // 1: one cloud band instead of three
#include "res://grade.gdshaderinc"

float band(float az, float h, float height, float thickness, float k, float phase) {
	// Integer frequencies around the horizon, so there is no seam.
	float edge = sin(az * k + phase) * 0.5 + sin(az * (k * 2.0 + 1.0) + phase * 2.3) * 0.3 + sin(az * (k * 5.0) - phase) * 0.2;
	float body = thickness * smoothstep(-0.35, 0.5, edge);
	return step(height - body * 0.35, h) * step(h, height + body);
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float az = atan(d.x, d.z);
	vec3 col = h > 0.0 ? mix(sky_horizon, sky_top, pow(h, 0.55)) : mix(sky_horizon, sky_ground, smoothstep(0.0, 0.2, -h));
	float low = band(az, h, 0.09, 0.05, 3.0, 0.7);
	if (perf_cheap < 0.5) {
		low = max(low, band(az, h, 0.21, 0.045, 4.0, 2.9));
		col = mix(col, mix(cloud_color, sky_top, 0.45), band(az, h, 0.38, 0.035, 2.0, 4.4) * cloud_amount);
	}
	col = mix(col, cloud_color, low * cloud_amount);
	float s = dot(d, normalize(sun_dir));
	col = mix(col, sun_color, step(0.9985, s));
	col = mix(col, sun_color, (step(0.9968, s) - step(0.9976, s)) * 0.8);
	col += sun_color * step(0.99, s) * 0.08;
	if (a5_paint > 0.0) {
		// Far ridge: one flat silhouette, the farthest of the three depth layers.
		float ridge = 0.03 + 0.028 * sin(az * 3.0 + 1.3) + 0.016 * sin(az * 7.0 + 0.4) + 0.008 * sin(az * 17.0);
		vec3 ridge_col = mix(sky_ground, sky_horizon, 0.12) * 0.55;
		float on_ridge = step(h, ridge) * step(-0.03, h);
		// Moon: a hard disc with a thin ring, opposite the sun.
		vec3 moon_dir = normalize(vec3(-sun_dir.x, abs(sun_dir.y) * 0.6 + 0.25, -sun_dir.z));
		float m = dot(d, moon_dir);
		vec3 moon = mix(cloud_color, vec3(1.0), 0.5);
		col = mix(col, moon, step(0.9993, m) * a5_paint);
		col = mix(col, moon, (step(0.9984, m) - step(0.9987, m)) * 0.7 * a5_paint);
		// Ink stars: sparse hard dots in the upper sky.
		vec3 g = floor(d * 90.0);
		float sparkle = step(0.9965, fract(sin(dot(g, vec3(12.9898, 78.233, 37.719))) * 43758.5453)) * smoothstep(0.35, 0.7, h);
		col = mix(col, vec3(1.0), sparkle * 0.7 * a5_paint);
		col = mix(col, ridge_col, on_ridge * a5_paint);
	}
	COLOR = grade_apply(col);
}
