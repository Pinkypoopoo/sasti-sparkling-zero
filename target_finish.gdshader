shader_type canvas_item;
// TARGET tier only (target_look.gd). The film finish over the 3D picture and under the HUD: one main colour, glow round bright edges, grain, dark
// corners, a rush toward the point of a heavy hit, a heartbeat at low health.
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float grade = 0.6;       // 0 = off
uniform vec3 lo : source_color = vec3(0.035, 0.012, 0.022);
uniform vec3 mid : source_color = vec3(0.62, 0.10, 0.09);
uniform vec3 hi : source_color = vec3(1.0, 0.86, 0.72);
uniform float mid_at = 0.38;
uniform float keep = 0.6;        // how much of its own colour a strongly coloured spot keeps
uniform float contrast = 0.18;
uniform float halo = 0.35;       // soft light that spills over dark edges
uniform float grain = 0.05;
uniform float vignette = 0.45;
uniform float rush = 0.0;        // 0..1 blur toward `rush_at`
uniform vec2 rush_at = vec2(0.5);
uniform float beat = 0.0;        // 0..1 low-health heartbeat
uniform float flash = 0.0;       // seconds left of the one white-and-black picture of a strong blast
uniform int impact = 0;           // > 0: the drawing of a heavy hit stands: its three colours are left alone
uniform float clock = 0.0;       // steps 12 times a second

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb;
	if (rush > 0.001 && impact == 0) {
		vec2 dir = (rush_at - uv) * 0.085 * rush;
		float away = smoothstep(0.24, 0.62, length((rush_at - uv) * vec2(1.0, 0.8)));
		vec3 sum = c;
		if (away > 0.001) { // the middle stays sharp and costs nothing; what is blurred is read from the half-size picture
			float scatter = hash(floor(uv / SCREEN_PIXEL_SIZE)); // grain instead of eight ghosts
			for (int i = 1; i < 8; i++) {
				sum += textureLod(screen_tex, uv + dir * ((float(i) - scatter) / 7.0) * away, min(1.0, away * 3.0)).rgb;
			}
			c = sum / 8.0;
		}
	}
	if (halo > 0.0 && impact == 0) {
		vec3 soft = textureLod(screen_tex, uv, 4.0).rgb * 0.5 + textureLod(screen_tex, uv, 5.5).rgb * 0.5;
		c = 1.0 - (1.0 - c) * (1.0 - soft * soft * halo);
	}
	if (grade > 0.0 && impact == 0) {
		float l = dot(c, vec3(0.299, 0.587, 0.114));
		float t = clamp((l - mid_at) * (1.0 + contrast) + mid_at, 0.0, 1.0);
		vec3 ramp = t < mid_at ? mix(lo, mid, smoothstep(0.0, mid_at, t)) : mix(mid, hi, (t - mid_at) / (1.0 - mid_at));
		float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
		ramp = mix(ramp, c, keep * smoothstep(0.42, 0.72, sat));
		c = mix(c, ramp, grade);
	}
	if (flash > 0.0 && impact == 0) { // white where it was dark, ink where it was light
		c = mix(vec3(1.0, 0.97, 0.92), vec3(0.01, 0.005, 0.008), step(0.27, dot(c, vec3(0.299, 0.587, 0.114))));
	}
	float corner = length((uv - 0.5) * vec2(1.12, 1.0));
	c *= 1.0 - (impact > 0 ? 0.0 : vignette) * smoothstep(0.35, 0.78, corner);
	c = mix(c, vec3(0.42, 0.0, 0.02) * (0.4 + c), beat * smoothstep(0.30, 0.72, corner));
	if (grain > 0.0) {
		vec2 g = floor(uv / SCREEN_PIXEL_SIZE / 1.6);
		float n = hash(g + mod(clock, 61.0) * 137.0) + hash(g + 71.0 + mod(clock, 53.0) * 211.0) - 1.0;
		c += n * grain * (1.0 - 0.6 * dot(c, vec3(0.333)));
	}
	COLOR = vec4(max(c, vec3(0.0)), 1.0);
}
