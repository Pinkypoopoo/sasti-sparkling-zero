shader_type spatial;
// (light version for a phone: two banks of clouds, fewer craters)
// The night, painted on a dome that travels with the lens: flat steps of air, clouds cut with a knife and lit from the moon's side, inked underneath,
// pen-prick stars, and exactly two moons. They are whole and quiet here; `turn` (0..1) is kept for the hour that changes them.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#define LIGHT
#include "res://world_lab/ink.gdshaderinc"
uniform vec3 moon_a = vec3(-0.242, 0.358, -0.902);  // the great one, warm paper
uniform vec3 moon_b = vec3(0.33, 0.50, -0.80);   // the small one, colder
uniform float size_a = 0.150;                    // radius, radians
uniform float size_b = 0.062;
uniform float clouds = 1.0;
uniform float clock = 0.0;
uniform int kind = 0;            // 0 the living country, 1 the Planet of Light, 2 the Planet of Dark
uniform vec2 air_way = vec2(3.55, 2.75); // tone of the air at the horizon, and how much darker it is overhead
uniform vec3 home[3];            // the colours of the living country: from the other worlds it hangs in the sky as a small disc
varying vec3 v_d;

// The noise seen very large: softened between its points, or a cloud's edge would show the corners of the picture it comes from.
vec4 soft(vec2 uv, float level) {
	vec2 n = vec2(256.0 / exp2(level));
	vec2 p = uv * n + 0.5;
	vec2 i = floor(p);
	vec2 f = p - i;
	p = i + f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return textureLod(noise_tex, (p - 0.5) / n, level);
}

void vertex() {
	v_d = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 50.0, 1.0);
	POSITION.z = POSITION.w * 0.0000001; // behind everything
}

// p = place on the disc, -1..1
vec3 moon(vec2 p, float px, float seed, float paper, out float inside) {
	float r = length(p);
	inside = 1.0 - smoothstep(1.0 - px, 1.0 + px, r);
	vec3 ball = vec3(p, sqrt(max(0.0, 1.0 - r * r)));
	vec2 q = ball.xy * (1.0 + 0.35 * (1.0 - ball.z)) * 0.16 + seed;
	float sea = texture(noise_tex, q).r * 0.75 + texture(noise_tex, q * 3.1).g * 0.25;
	float t = paper;
	t -= 0.55 * smoothstep(0.60 - px * 0.8, 0.60 + px * 0.8, sea);
	t -= 0.55 * smoothstep(0.80 - px * 0.8, 0.80 + px * 0.8, sea);
	// craters: a short stroke on the side away from the light, a pale one facing it; flattened toward the limb like everything on a ball
	for (int i = 0; i < 6; i++) {
		float k = h11(float(i) * 7.9 + seed);
		float an = 6.2832 * h11(float(i) + seed * 9.0);
		vec2 c = vec2(cos(an), sin(an)) * sqrt(h11(float(i) * 3.7 + seed * 5.0)) * 0.86;
		float cr = 0.022 + 0.085 * k * k;
		vec2 o = p - c;
		vec2 rad = normalize(c + 0.0001);
		float squeeze = sqrt(max(0.10, 1.0 - dot(c, c)));
		o += rad * dot(o, rad) * (1.0 / squeeze - 1.0);
		float side = dot(normalize(o + 0.0001), normalize(vec2(0.7, -0.6)));
		float ring = abs(length(o) - cr);
		float w = cr * 0.20 * smoothstep(0.05, 0.95, side);
		float w2 = cr * 0.13 * smoothstep(0.25, 0.95, -side);
		t = mix(t, 2.1, (1.0 - smoothstep(w - px * 0.5, w + px * 0.5, ring)) * step(0.001, w));
		t = mix(t, 5.0, (1.0 - smoothstep(w2 - px * 0.5, w2 + px * 0.5, ring)) * step(0.001, w2));
	}
	// strokes along the shaded limb
	float limb = smoothstep(0.35, 1.0, dot(p, normalize(vec2(0.65, -0.75))));
	float y = (p.x * 0.75 + p.y * 0.65) * 26.0 + sin(p.x * 5.0 + p.y * 3.0) * 0.35;
	float s = abs(fract(y) - 0.5) * 2.0;
	t = mix(t, 1.7, (1.0 - smoothstep(limb * 0.85 - px * 26.0, limb * 0.85 + px * 26.0, s)) * step(0.05, limb));
	return tone(t);
}

// The sun of the Planet of Light: a blank disc, rings round it drawn with a compass, rays drawn with a ruler. And the eclipse that never ends over the Planet
// of Dark: a hole, a thin warm rim, threads of light. p = place, 1 = the rim of the disc. -> tone, how much of it
vec2 great(vec2 p, float px) {
	float r = length(p);
	float an = atan(p.y, p.x) / 6.2831853;
	if (kind == 1) {
		vec2 c = vec2(5.0, 1.0 - smoothstep(1.0 - px, 1.0 + px, r));
		for (int i = 0; i < 4; i++) {
			float at = float[](1.16, 1.42, 1.86, 2.52)[i];
			c.y = max(c.y, 1.0 - smoothstep(float[](0.030, 0.016, 0.034, 0.016)[i], float[](0.030, 0.016, 0.034, 0.016)[i] + px, abs(r - at)));
		}
		float n = floor(an * 48.0 + 0.5);
		float off = abs(an * 48.0 - n) / 48.0 * 6.2831853 * r;
		float even = mod(n, 2.0);
		float ray = (1.0 - smoothstep(0.016, 0.016 + px, off)) * step(1.86, r) * step(r, mix(2.52, 3.3, even));
		c.y = max(c.y, ray);
		return c;
	}
	vec2 q = vec2(an * 6.0, 0.37);
	float n = texture(noise_tex, vec2(abs(an + 0.07) * 4.0, 0.2)).r * 0.45 + texture(noise_tex, vec2(abs(an - 0.11) * 13.0, 0.7)).g * 0.55;
	float far = 1.05 + 1.9 * pow(max(n - 0.38, 0.0) * 1.9, 2.0) + 0.02 * sin(clock * 0.7 + an * 40.0);
	float rim = (1.0 - smoothstep(far - px, far + px, r));
	float hole = 1.0 - smoothstep(1.0 - px, 1.0 + px, r);
	return vec2(mix(r < 1.05 ? 5.0 : 4.3, 0.0, hole), max(rim, hole));
}

void fragment() {
	vec3 d = normalize(v_d);
	float h = d.y;
	float az = atan(d.x, -d.z);
	float px = fwidth(h) + 0.00001;
	vec3 ma = normalize(moon_a);
	vec3 mb = normalize(moon_b);
	float near_a = dot(d, ma);
	// steps of air, torn along their edges, paler toward the horizon and round the great moon
	vec2 sheet = vec2(az * 1.2732, h * 1.6);          // a whole number of repeats round the circle
	float n = texture(noise_tex, sheet * vec2(0.25, 1.9)).r;
	float glow = 0.80 * exp((near_a - 1.0) * 7.0);
	float v = air_way.x - air_way.y * pow(clamp(h, 0.0, 1.0), 0.52) + glow * (kind == 2 ? 0.5 : 1.5) + (n - 0.5) * 0.30;
	float steps = v * 3.0;
	float fw = max(fwidth(steps), 0.0001);
	float f = fract(steps);
	vec3 col = tone((floor(steps) + smoothstep(1.0 - min(fw * 1.5, 0.5), 1.0, f)) / 3.0);
	// stars
	if (h > 0.30 && near_a < 0.90) {
	vec3 g = d * 70.0;
	vec3 cell = floor(g);
	float pick = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float star = length(fract(g) - 0.5);
	col = mix(col, tone(4.6), (1.0 - smoothstep(0.05, 0.05 + 70.0 * px, star)) * step(0.962, pick) * smoothstep(0.30, 0.6, h) * step(near_a, 0.90) * (kind == 1 ? 0.0 : 1.0));
	}
	// the moons
	float in_a = 0.0;
	float in_b = 0.0;
	if (kind > 0) {
		if (near_a > 0.86) {
			vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), ma));
			vec2 q = vec2(-dot(d, side), dot(d, cross(ma, side))) / sin(size_a);
			vec2 g2 = great(q, max(fwidth(q.x), fwidth(q.y)));
			col = mix(col, tone(g2.x), g2.y);
		}
		if (dot(d, mb) > 0.97) { // the living country, seen from here
			vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), mb));
			vec2 q = vec2(-dot(d, side), dot(d, cross(mb, side))) / sin(size_b);
			float r = length(q);
			float w = max(fwidth(q.x), fwidth(q.y));
			float seas = texture(noise_tex, q * 0.12 + 0.3).r * 0.7 + texture(noise_tex, q * 0.4).g * 0.3;
			vec3 c = mix(home[0], home[1], cut(0.52, seas));
			c = mix(c, home[2], cut(0.68, seas));
			c = mix(home[0] * 0.4, c, cut(0.10, dot(vec3(q, sqrt(max(0.0, 1.0 - r * r))), normalize(vec3(-0.6, 0.5, 0.7))) + (seas - 0.5) * 0.2));
			col = mix(col, c, 1.0 - smoothstep(1.0 - w, 1.0 + w, r));
		}
	}
	vec3 xa = normalize(cross(vec3(0.0, 1.0, 0.0), ma));
	vec3 xb = normalize(cross(vec3(0.0, 1.0, 0.0), mb));
	vec2 pa = vec2(-dot(d, xa), dot(d, cross(ma, xa))) / sin(size_a);
	vec2 pb = vec2(-dot(d, xb), dot(d, cross(mb, xb))) / sin(size_b);
	float px_a = fwidth(pa.x) + fwidth(pa.y);
	float px_b = fwidth(pb.x) + fwidth(pb.y);
	if (kind == 0 && near_a > 0.976) {
		float ra = length(pa);
		vec3 c = vec3(0.0);
		if (ra < 1.06) { c = moon(pa, px_a, 0.13, 4.95, in_a); }
		float halo = (1.0 - cut(0.012, abs(ra - 1.20))) * step(0.35, n) + (1.0 - cut(0.007, abs(ra - 1.34))) * step(0.55, n);
		col = mix(col, tone(4.4), clamp(halo, 0.0, 1.0) * 0.7);
		col = mix(col, c, in_a);
	}
	if (kind == 0 && dot(d, mb) > 0.9976) {
		vec3 c = moon(pb, px_b, 0.57, 4.35, in_b);
		col = mix(col, c, in_b);
	}
	// clouds: long torn banks. Three flat tones each: lit rim toward the great moon, body, inked belly
	float t = clock * 0.0016;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float band = smoothstep(0.02, 0.12, h) * (1.0 - smoothstep(0.22 + 0.13 * fi, 0.40 + 0.16 * fi, h));
		if (band * clouds < 0.55) { continue; } // no cloud can stand here
		vec2 uv = vec2(az * 0.31831 * (2.0 + fi) + t * (1.0 + fi * 0.6) + fi * 0.31, (h - 0.06 - 0.10 * fi) * (1.5 + 0.5 * fi));
		float a = soft(uv * vec2(0.5, 1.0), 3.0).r;
		float b = soft(uv * vec2(1.0, 2.6), 3.0).g;
		float shape = a * 0.80 + b * 0.20;
		float cover = shape * band * clouds * (1.0 - 0.13 * smoothstep(0.955, 0.99, near_a)); // the great moon stays free
		float in_cloud = cut(0.56 + 0.03 * fi, cover);
		if (in_cloud > 0.0) {
			vec2 to = vec2(dot(ma, normalize(vec3(-d.z, 0.0, d.x))), ma.y - h);
			to = normalize(to * vec2(-1.0, 1.0) + 0.0001) * 0.030;
			vec2 uv2 = uv + to * vec2(-1.0, 1.6);
			float shape2 = soft(uv2 * vec2(0.5, 1.0), 3.0).r * 0.80 + soft(uv2 * vec2(1.0, 2.6), 3.0).g * 0.20;
			float lit = cut(0.030, shape - shape2 + 0.05 * (0.62 - cover));
			float belly = cut(0.10, shape2 - shape + 0.03);
			float tc = 2.55 - 0.35 * fi;
			tc = mix(tc, 1.35 - 0.2 * fi, belly);
			tc = mix(tc, mix(3.3, 4.0, smoothstep(0.55, 0.95, near_a)) - 0.2 * fi, lit);
			float line = 1.0 - cut(0.006, abs(cover - (0.566 + 0.03 * fi)));
			tc = mix(tc, 0.7, line * 0.8 * (1.0 - lit));
			tc = mix(tc, 3.5, 1.0 - smoothstep(0.03, 0.16, h));
			col = mix(col, tone(tc), in_cloud);
		}
	}
	ALBEDO = col;
}
