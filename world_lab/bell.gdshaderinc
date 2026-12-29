// The bells: old bronze gone green, cast all round with a procession of hooded ones under pointed arches, two bands of a writing nobody reads any more and
// leaves on the shoulder. The relief is worked out here as heights and shaded with two pen lines, so it stays sharp from any distance. Object space: the mouth
// is at 0, the axis is y, `r` the radius (kit.gd bell).
uniform float r = 9.0;
varying vec3 v_w;
varying vec3 v_n;
varying vec3 v_o;
varying vec3 v_on;

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 e = b - a;
	return length(p - a - e * clamp(dot(p - a, e) / dot(e, e), 0.0, 1.0));
}

// One letter: stem, bars, rings and hooks thrown together by its number. p from -1 to 1.
float letter(vec2 p, float id) {
	vec4 k = fract(sin(id * vec4(12.99, 78.23, 37.72, 93.99)) * 43758.5);
	float stem = k.x < 0.5 ? -0.45 : 0.35;
	float d = seg(p, vec2(stem, -0.85), vec2(stem, 0.85));
	d = min(d, k.y < 0.35 ? seg(p, vec2(-0.5, 0.80), vec2(0.5, 0.55)) : (k.y < 0.7 ? abs(length(p - vec2(-0.05, 0.38)) - 0.34) : seg(p, vec2(stem, 0.1), vec2(-stem, 0.8))));
	d = min(d, k.z < 0.35 ? seg(p, vec2(stem, -0.1), vec2(-stem, -0.75)) : (k.z < 0.7 ? abs(length(p - vec2(0.05, -0.42)) - 0.30) : seg(p, vec2(-0.55, -0.8), vec2(0.55, -0.8))));
	d = min(d, k.w < 0.4 ? seg(p, vec2(-0.55, 0.0), vec2(0.55, 0.05)) : length(p - vec2(-stem, k.w < 0.7 ? 0.0 : -0.05)) - 0.05);
	return d;
}

// Height of the relief. a = turn 0..1, h = height in radii, soft = one pixel in radii
float relief(float a, float h, float soft) {
	float up = 0.0;
	for (int i = 0; i < 7; i++) { // the rounds of the profile
		float at = float[](0.150, 0.215, 0.515, 0.640, 0.905, 1.030, 1.085)[i];
		up = max(up, 1.0 - smoothstep(0.008, 0.014 + soft, abs(h - at)));
	}
	if (h > 0.225 && h < 0.505) { // the procession
		float n = 22.0;
		float id = floor(a * n);
		vec2 p = vec2((fract(a * n) - 0.5) * 0.235, h - 0.235);
		float k = 0.055;
		float w = 0.095;
		float d = p.y > 0.135 ? length(vec2(abs(p.x) + k, p.y - 0.135)) - (k + w) : abs(p.x) - w;
		up = max(up, 1.0 - smoothstep(0.007, 0.011 + soft, abs(d)));
		if (d < 0.0) {
			float x = abs(p.x);
			float robe = max(x - mix(0.062, 0.026, smoothstep(0.0, 0.135, p.y)), p.y - 0.140);
			float hood = length((p - vec2(0.0, 0.152)) * vec2(1.15, 0.85)) - 0.027;
			float body = min(robe, hood);
			float who = 0.85 * (1.0 - smoothstep(-soft, 0.003 + soft, body));
			who *= 1.0 - 0.6 * (1.0 - smoothstep(0.004, 0.006 + soft, abs(abs(x - 0.012) - 0.016 * (1.0 - p.y * 4.0)))) * step(p.y, 0.12); // folds
			who *= 1.0 - (1.0 - smoothstep(0.010, 0.012 + soft, length((p - vec2(0.0, 0.147)) * vec2(1.3, 0.9)))); // no face
			up = max(up, who);
			if (mod(id, 3.0) < 1.0) { up = max(up, 1.0 - smoothstep(0.003, 0.005 + soft, min(seg(p, vec2(0.0, 0.008), vec2(0.0, 0.118)), seg(p, vec2(-0.020, 0.094), vec2(0.020, 0.094))))); }
			if (mod(id, 3.0) > 1.5) { up = max(up, 1.0 - smoothstep(0.003, 0.005 + soft, abs(length(p - vec2(0.0, 0.155)) - 0.047))); }
		} else if (p.y > 0.13) { // between the arches a closed eye
			vec2 q = vec2(abs(fract(a * n + 0.5) - 0.5) * 0.235, p.y - 0.232);
			up = max(up, 0.8 * (1.0 - smoothstep(0.003, 0.005 + soft, abs(length(q - vec2(0.0, 0.028)) - 0.034)) ) * step(q.y, 0.012));
		}
	}
	for (int b = 0; b < 2; b++) { // the writing
		float lo = b == 0 ? 0.530 : 0.925;
		float hi = b == 0 ? 0.625 : 1.015;
		if (h > lo && h < hi) {
			float n = b == 0 ? 54.0 : 46.0;
			vec2 p = vec2((fract(a * n) - 0.5) * 2.5, ((h - lo) / (hi - lo) - 0.5) * 2.6);
			float s = soft / (hi - lo) * 2.6;
			up = max(up, 1.0 - smoothstep(0.10, 0.16 + s, letter(p, floor(a * n) + 71.0 * float(b))));
		}
	}
	if (h > 1.095) { // leaves on the shoulder
		float n = 18.0;
		vec2 p = vec2((fract(a * n) - 0.5), (h - 1.10) / 0.17);
		float leaf = abs(p.x) - 0.40 * sqrt(clamp(1.0 - p.y, 0.0, 1.0));
		up = max(up, 0.8 * (1.0 - smoothstep(-0.05, 0.02 + soft * 4.0, leaf)) * (1.0 - 0.8 * (1.0 - smoothstep(0.03, 0.05 + soft * 5.0, abs(p.x)))));
	}
	return up;
}

// -> x: 1 where the relief catches the moon, y: 1 where it throws ink, z: how old and green, w: crack
vec4 bronze(float dist, vec4 big, vec4 fine) {
	vec3 o = v_o / r;
	float a = atan(o.z, o.x) / 6.2831853 + 0.5;
	float h = o.y;
	float px = dist * 0.0012 / r;
	float show = 1.0 - smoothstep(0.012, 0.030, px);
	float here = 0.0;
	float next = 0.0;
	if (show > 0.0) {
		here = relief(a, h, px);
		next = relief(fract(a + 0.0019 + px * 0.10), h + 0.0085 + px * 0.6, px); // toward the moon, up and to the left
	}
	float green = smoothstep(0.35, 0.62, texture(noise_tex, vec2(a * 6.0, h * 0.30)).r * 0.62 + big.g * 0.38 + 0.10 * (1.0 - here) - 0.10 * h);
	float tear = abs(a - 0.6607 - (texture(noise_tex, vec2(h * 0.55, 0.3)).r - 0.5) * 0.085) * 5.6; // the crack that runs up from the broken lip
	float w = 0.020 * (1.0 - h / 0.98);
	float crack = h < 0.98 ? 1.0 - smoothstep(w, w + px, tear) : 0.0;
	return vec4(clamp(here - next, 0.0, 1.0) * show, clamp(next - here, 0.0, 1.0) * show, green, crack);
}
