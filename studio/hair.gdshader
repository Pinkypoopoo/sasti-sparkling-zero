shader_type spatial;
// Silk: thousands of drawn hairs, each with its own shade; two lights run across them and flow as she moves.
// COLOR: r depth (0 inner layer, 1 top), g along the hair 0..1, b its own number, a 1 = a single fine hair, 0 = a lock
render_mode unshaded, cull_disabled;
uniform sampler2D strands : filter_linear_mipmap_anisotropic, repeat_enable; // r strand, g length, b wide shade
uniform vec3 key_dir = vec3(-0.45, 0.72, 0.53);
uniform vec3 back_dir = vec3(0.55, 0.45, -0.7);
uniform vec3 rim_col : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 deep_col : source_color = vec3(0.190, 0.198, 0.228);
uniform vec3 mid_col : source_color = vec3(0.535, 0.552, 0.590);
uniform vec3 silk_col : source_color = vec3(0.745, 0.765, 0.805);
uniform float gloss = 1.0;
uniform float rim = 1.0;
uniform float grain = 0.5;
uniform float own_eyes = 0.0;
varying vec3 wn;
varying vec3 wt;
varying vec3 wp;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wt = (MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(vec3 t, vec3 h, float push, vec3 n, float tight) { // light on a thread
	float d = dot(normalize(t + n * push), h);
	return pow(sqrt(max(1.0 - d * d, 0.0)), tight);
}

void fragment() {
	if (own_eyes > 0.5) {
		discard;
	}
	vec4 s = texture(strands, vec2(UV.x, UV.y * 0.7));
	float one = step(0.5, COLOR.a);
	if (one < 0.5 && COLOR.g > 0.80 + 0.20 * s.g) { // the ends run out hair by hair
		discard;
	}
	float id = mix(s.r, COLOR.b, one);
	vec3 n = normalize(wn);
	vec3 t = normalize(wt);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 k = normalize(key_dir);
	float lit = dot(n, k) * 0.5 + 0.5;
	float under = smoothstep(0.02, 0.22, COLOR.g + COLOR.r * 0.6);
	float tone = lit * 0.95 + (id - 0.5) * 0.30 + (s.b - 0.5) * 0.16 + (COLOR.r - 0.45) * 0.24;
	vec3 col = mix(deep_col, mid_col, smoothstep(0.18, 0.56, tone));
	col = mix(col, silk_col, smoothstep(0.50, 0.98, tone) * under);
	vec3 h = normalize(k + v);
	float a = band(t, h, 0.10 + (id - 0.5) * 0.34, n, 46.0);
	float b = band(t, h, -0.16 + (id - 0.5) * 0.50, n, 14.0);
	float face = smoothstep(0.30, 0.75, lit) * mix(0.35, 1.0, COLOR.r);
	col += vec3(0.34, 0.34, 0.34) * a * face * gloss * (0.25 + 0.95 * id);
	col += vec3(0.20, 0.195, 0.20) * b * face * gloss * (0.4 + 0.6 * id);
	col = mix(col, vec3(0.97, 0.98, 1.0), smoothstep(0.50, 0.62, a * face * (0.45 + 0.75 * id)) * 0.85 * gloss); // the drawn band of light: hard, broken hair by hair
	col *= 1.0 - 0.62 * smoothstep(0.26, 0.10, id) * (1.0 - 0.5 * face);
	float side = pow(1.0 - abs(dot(n, v)), 3.0) * (0.20 + 0.80 * max(dot(n, normalize(back_dir)), 0.0));
	col = mix(col, rim_col, smoothstep(0.30, 0.62, side * rim * (0.6 + 0.8 * id)) * 0.55);
	float speck = fract(sin(dot(floor(FRAGCOORD.xy * 0.75), vec2(12.9898, 78.233)) + floor(TIME * 12.0)) * 43758.5453) - 0.5;
	ALBEDO = min(col, vec3(1.0)) * (1.0 + speck * 0.10 * grain);
}
