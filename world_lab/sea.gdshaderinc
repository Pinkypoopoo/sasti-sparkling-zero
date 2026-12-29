// The shape of the water: long swell that runs with the wind (worked out), and what somebody does to it (ripples.gd, two pictures: a fine one round the lens and a
// wide, slow one for whatever is as large as a dragon). Water, dragon, foam and everything that swims read the same shape. Needs field.gdshaderinc.
uniform sampler2D rip_tex : repeat_disable, filter_linear;
uniform vec4 rip_at = vec4(0.0, 0.0, 48.0, 0.0);
uniform sampler2D tide_tex : repeat_disable, filter_linear;
uniform vec4 tide_at = vec4(0.0, 0.0, 384.0, 0.0);
uniform float sea = 1.0;       // slider: how high the swell goes

vec4 rip(vec2 p) {
	if (rip_at.w < 0.5) { return vec4(0.0); }
	vec2 u = (p - rip_at.xy) / rip_at.z;
	return max(abs(u.x), abs(u.y)) < 0.495 ? textureLod(rip_tex, u + 0.5, 0.0) : vec4(0.0);
}
vec4 tide(vec2 p) {
	if (tide_at.w < 0.5) { return vec4(0.0); }
	vec2 u = (p - tide_at.xy) / tide_at.z;
	return max(abs(u.x), abs(u.y)) < 0.495 ? textureLod(tide_tex, u + 0.5, 0.0) : vec4(0.0);
}
vec2 lean_of(sampler2D tex, vec4 at, vec2 p) { // how much the worked-out water leans here
	if (at.w < 0.5) { return vec2(0.0); }
	vec2 u = (p - at.xy) / at.z;
	if (max(abs(u.x), abs(u.y)) > 0.49) { return vec2(0.0); }
	float e = 1.0 / 256.0;
	u += 0.5;
	return vec2(textureLod(tex, u + vec2(e, 0.0), 0.0).r - textureLod(tex, u - vec2(e, 0.0), 0.0).r, textureLod(tex, u + vec2(0.0, e), 0.0).r - textureLod(tex, u - vec2(0.0, e), 0.0).r) / (2.0 * e * at.z);
}
// Five long waves, each its own way and as fast as its length allows. x = height (m), yz = lean. `fine` = the shortest that may be seen (m), so none flickers.
vec3 swell(vec2 p, float depth, float fine) {
	float amp = sea * smoothstep(0.02, 1.1, depth);
	if (amp <= 0.0) { return vec3(0.0); }
	vec2 w = wind_way;
	vec2 s = vec2(-w.y, w.x);
	vec2 bent = p + (textureLod(noise_tex, p * 0.0065, 0.0).rg - 0.5) * 7.0;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float l = i == 0 ? 12.7 : (i == 1 ? 7.1 : (i == 2 ? 4.3 : (i == 3 ? 2.5 : 1.45)));
		float side = i == 0 ? 0.25 : (i == 1 ? -0.55 : (i == 2 ? 0.95 : (i == 3 ? -1.2 : 0.45)));
		float show = smoothstep(fine, fine * 2.4, l);
		if (show <= 0.0) { continue; }
		float k = 6.2831853 / l;
		vec2 go = normalize(w + s * side) * k;
		float a = dot(go, bent) - sqrt(9.81 * k) * 0.62 * clock + float(i) * 1.7;
		float high = 0.0052 * l * show;
		sum += vec3(sin(a) * high, go * cos(a) * high);
	}
	return sum * amp;
}
