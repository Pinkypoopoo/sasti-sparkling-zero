shader_type spatial;
// Torn dark cloth: skirt, sash, the web of rags over her legs.
// COLOR: r open to the light, g along to the hem 0..1, b how torn into holes, a 1 = hangs free (its hem ends in strips)
render_mode unshaded, cull_disabled;
uniform sampler2D cloth : filter_linear_mipmap_anisotropic, repeat_enable; // r inside a tear, g creases, b fray
uniform vec3 key_dir = vec3(-0.45, 0.72, 0.53);
uniform vec3 back_dir = vec3(0.55, 0.45, -0.7);
uniform vec3 rim_col : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 deep_col : source_color = vec3(0.016, 0.0155, 0.018);
uniform vec3 mid_col : source_color = vec3(0.125, 0.121, 0.127);
uniform vec3 top_col : source_color = vec3(0.27, 0.262, 0.265);
uniform float rim = 1.0;
uniform float grain = 0.5;
uniform float own_eyes = 0.0;
varying vec3 wn;
varying vec3 wp;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (own_eyes > 0.5 && distance(CAMERA_POSITION_WORLD, wp) < 0.32) {
		discard;
	}
	vec4 c = texture(cloth, UV);
	float hem = 1.0;
	if (COLOR.a > 0.5) {
		float strip = UV.x * 9.0 + 0.35 * sin(UV.y * 9.0) + (c.g - 0.5) * 0.4;
		float id = fract(sin(floor(strip) * 91.7) * 437.5);
		float mid = abs(fract(strip) - 0.5) * 2.0;
		float from = 0.40 + 0.35 * fract(id * 7.0);
		float reach = 0.70 + 0.30 * id;
		float cut = pow(clamp((COLOR.g - from) / (reach - from), 0.0, 1.0), 1.5);
		hem = 1.0 - cut - mid + (c.b - 0.5) * 0.35;
		if (COLOR.g > from && hem < 0.0) {
			discard;
		}
		hem = COLOR.g > from ? hem : 1.0;
	}
	float hole = c.r - (1.0 - COLOR.b); // grows out of nothing where the cloth is worn through
	if (hole > (c.b - 0.5) * 0.10) {
		discard;
	}
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), v) + vec3(1e-5, 0.0, 0.0));
	n = normalize(n + (c.g - 0.5) * 0.4 * right);
	float lit = dot(n, normalize(key_dir)) * 0.5 + 0.5;
	float tone = lit * mix(0.35, 1.0, COLOR.r) + (c.g - 0.5) * 0.30;
	vec3 col = mix(deep_col, mid_col, smoothstep(0.24, 0.56, tone));
	col = mix(col, top_col, smoothstep(0.56, 0.90, tone) * 0.9);
	float lip = max(smoothstep(-0.16, -0.03, hole) * step(0.02, COLOR.b), smoothstep(0.20, 0.04, hem)); // a torn edge curls up and takes the light
	col = mix(col, top_col * 1.7, lip * smoothstep(0.42, 0.75, lit) * 0.75);
	if (!FRONT_FACING) {
		col *= 0.45;
	}
	float side = pow(1.0 - abs(dot(n, v)), 3.0) * (0.15 + 0.85 * max(dot(n, normalize(back_dir)), 0.0));
	col = mix(col, rim_col * 0.8, smoothstep(0.42, 0.60, side * rim) * 0.55);
	float speck = fract(sin(dot(floor(FRAGCOORD.xy * 0.75), vec2(12.9898, 78.233)) + floor(TIME * 12.0)) * 43758.5453) - 0.5;
	ALBEDO = col * (1.0 + speck * 0.14 * grain);
}
