// The dragon of the deep (beast_mesh.gd, beast.gd). Its body is bent along 64 points here, its jaw opens here, its hair and fins drift here. Skin of scales that lie
// over each other, plates on the belly, torn skin between long thorns; the moon draws one side of it, ink the other, and water runs off where it rises.
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#include "res://world_lab/sea.gdshaderinc"
uniform vec3 way[64];             // where its middle runs, in metres of the world
uniform vec3 lift[64];            // which way its back looks there
uniform float bends = 0.0;        // 1 = the body, 0 = the head
uniform float gape = 0.0;         // how far the jaw is open, rad
uniform float snarl = 0.0;        // the upper lip goes up over the teeth, the nose wrinkles
uniform float frown = 0.0;        // the brow comes down over the eyes
uniform float lids = 0.0;         // 0 wide open, 1 shut
uniform float lick = 0.0;         // the tongue: 0 lies flat, 1 arches up
uniform float slit = 0.5;         // how narrow its eyes are, 0..1
uniform float anger = 0.0;        // its eyes take the strong colour of the place
uniform float soak = 1.0;         // 1 = it has just come out of the water .. 0 = it has run off
uniform vec3 dry_round = vec3(92.0, -338.0, 22.6); // the round of stone (map.gd): no foam and no wet edge there
uniform float loose_k = 1.0;
uniform vec3 moon_way = vec3(-0.3, 0.45, -0.85);
varying vec3 v_w;
varying vec3 v_n;
varying vec3 v_o;

float bell(float x) { return exp(-x * x); }

void vertex() {
	float loose = COLOR.a;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (bends > 0.5) {
		float f = clamp(v.z, 0.0, 62.999);
		int i = int(f);
		float k = f - float(i);
		vec3 a = way[max(i - 1, 0)];
		vec3 b = way[i];
		vec3 c = way[i + 1];
		vec3 d = way[min(i + 2, 63)];
		vec3 p = 0.5 * (2.0 * b + (c - a) * k + (2.0 * a - 5.0 * b + 4.0 * c - d) * k * k + (3.0 * b - a - 3.0 * c + d) * k * k * k);
		vec3 go = normalize((c - a) + 2.0 * (2.0 * a - 5.0 * b + 4.0 * c - d) * k + 3.0 * (3.0 * b - a - 3.0 * c + d) * k * k);
		p += go * (v.z - f) * 3.75;
		vec3 up = normalize(mix(lift[i], lift[i + 1], k));
		vec3 right = normalize(cross(up, go));
		up = cross(go, right);
		// fins row slowly and let the air have their ends
		v.y += loose * sin(clock * 1.5 - v.z * 0.45 + abs(v.x) * 0.10) * 3.2 * loose_k * step(1.0, abs(v.x));
		v.x += loose * sin(clock * 2.1 - v.z * 0.60 - v.y * 0.15) * 1.5 * loose_k * step(abs(v.x), 1.0);
		v_o = vec3(v.xy, v.z * 3.75);
		VERTEX = p + right * v.x + up * v.y;
		NORMAL = normalize(right * n.x + up * n.y + go * n.z);
	} else {
		if (UV2.x < 0.5 && COLOR.a < 0.01) { // what moves on the skull itself
			float over = smoothstep(-0.5, 1.5, v.y);
			float brow = bell((v.z + 10.9) / 2.4) * smoothstep(1.2, 2.4, abs(v.x)) * smoothstep(2.0, 3.4, v.y);
			v.y -= brow * (0.95 * frown - 0.35 * (1.0 - frown) * (1.0 - lids));
			v.x -= sign(v.x) * brow * 0.30 * frown;
			float lip = smoothstep(-13.0, -18.0, v.z) * (1.0 - over) * smoothstep(0.6, 1.4, abs(v.x) + smoothstep(-24.0, -26.0, v.z) * 2.0);
			v.y += lip * snarl * 0.75;
			float nose = bell((v.z + 21.5) / 2.6) * over;
			v.y += nose * snarl * (0.45 + 0.28 * sin(v.z * 4.2));
			float nostril = bell((v.z + 24.4) / 1.1) * step(0.8, abs(v.x));
			v.x += sign(v.x) * nostril * 0.28 * (snarl + 0.35 * sin(clock * 1.3));
		}
		if (UV2.x > 0.01) {
			vec3 hinge = vec3(0.0, -2.6, -3.4);
			if (UV2.y > 49.5 && UV2.y < 50.5 && UV2.x > 0.99) { // the tongue
				float far = smoothstep(-7.0, -20.0, v.z);
				v.y += lick * (2.4 * sin(far * 2.6) - 0.6 * far) + 0.22 * sin(clock * 2.3 + v.z * 0.45) * far;
				v.x += 0.30 * far * sin(clock * 1.7 + v.z * 0.3);
			}
			float a = gape * UV2.x * smoothstep(-2.0, -8.0, v.z);
			v -= hinge;
			v.yz = vec2(v.y * cos(a) + v.z * sin(a), v.z * cos(a) - v.y * sin(a));
			n.yz = vec2(n.y * cos(a) + n.z * sin(a), n.z * cos(a) - n.y * sin(a));
			v += hinge;
		}
		float id = UV2.y;
		float t = clock * (1.1 + 0.3 * h11(id)) + id;
		v.x += loose * loose_k * (sin(t - COLOR.b * 3.6) * 3.0 + sin(t * 1.9 - COLOR.b * 6.0) * 0.9);
		v.y += loose * loose_k * (cos(t * 0.8 - COLOR.b * 3.0) * 2.4 + 0.8);
		v_o = v;
		VERTEX = v;
		NORMAL = n;
	}
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	float top = -0.03; // how high the water stands here
	if (v_w.y < 3.0) { top += swell(v_w.xz, 5.0, 2.2).x + tide(v_w.xz).r; }
#ifdef UNDER
	float under = top - v_w.y;
	if (under < 0.0 || under > 9.0) { discard; }
#else
	if (v_w.y < top - PEEP) { discard; }
#endif
	float d = length(VERTEX);
	vec3 see = normalize(v_w - CAMERA_POSITION_WORLD);
	vec3 n = normalize(v_n);
	if (dot(n, see) > 0.0) { n = -n; }
	float what = COLOR.g;
	float base = COLOR.r * 5.0;
	vec4 grit = texture(noise_tex, UV * vec2(3.0, 0.055));
	float lit = 0.0;    // tone on the side of the moon
	float dark = 0.0;   // and on the other
	float px = max(fwidth(UV.y), 0.0001);
	bool skin = what < 0.08;
	if (skin) {
		vec2 q = bends > 0.5 ? vec2(UV.x * 30.0, UV.y) : UV * vec2(1.25, 1.7);
		float round_us = bends > 0.5 ? abs(UV.x - 0.5) * 2.0 : 0.0; // 0 back, 1 belly
		px = max(length(fwidth(q)) * 0.7, 0.0001);
		float show = 1.0 - smoothstep(0.22, 0.60, px);
		bool belly = round_us > 0.74;
		float line;
		float keel;
		float id;
		float shade_k;
		if (belly) { // broad plates across
			float r = UV.y * 0.62 + 0.35 * cos((round_us - 1.0) * 5.0);
			float f = fract(r);
			id = floor(r);
			px *= 0.62;
			line = 1.0 - smoothstep(0.05, 0.05 + px, min(f, 1.0 - f));
			keel = smoothstep(0.80 - px, 0.80, f) * (1.0 - line);
			shade_k = 1.0 - smoothstep(0.18, 0.18 + px, f);
			line = max(line, 1.0 - smoothstep(0.004, 0.012 + px * 0.2, abs(round_us - 0.75)));
		} else { // scales: each lies over the next row and ends in a bow
			float row = floor(q.y);
			vec2 c = vec2(fract(q.x + 0.5 * mod(row, 2.0)) - 0.5, fract(q.y));
			float cell = floor(q.x + 0.5 * mod(row, 2.0));
			float end = 1.0 - 0.62 * pow(abs(c.x) * 2.0, 1.8) - c.y; // > 0 on this scale, < 0 the one below
			id = end > 0.0 ? cell * 7.0 + row * 13.0 : floor(q.x + 0.5 * mod(row + 1.0, 2.0)) * 7.0 + (row + 1.0) * 13.0;
			line = 1.0 - smoothstep(0.05, 0.05 + px, abs(end));
			shade_k = (1.0 - step(0.0, end)) * smoothstep(-0.34, -0.10, end);
			keel = (1.0 - smoothstep(0.045, 0.045 + px, abs(c.x))) * step(0.12, c.y) * step(0.12, end);
			keel = max(keel, (1.0 - smoothstep(0.05, 0.06 + px, abs(end - 0.13))) * step(0.0, end) * step(c.x, 0.05));
		}
		float own = h11(id);
		float band = cut(0.56, grit.r * 0.8 + 0.2 * grit.g) * (1.0 - round_us); // dark saddles over the back, like a snake's
		lit = (belly ? 4.1 : 3.35) + (own - 0.5) * 0.8 - 1.1 * band;
		dark = (belly ? 1.35 : 0.75) + (own - 0.5) * 0.5 - 0.35 * band;
		lit = mix(lit, lit - 1.0, shade_k * show);
		dark = mix(dark, 0.15, shade_k * show);
		lit = mix(lit, 4.8, keel * show);
		dark = mix(dark, 1.9, keel * show * 0.85);
		lit = mix(lit, 0.45, line * show);
		dark = mix(dark, 0.0, line * show);
		float scar = 1.0 - cut(0.010, abs(texture(noise_tex, UV * vec2(1.0, 0.021) + 0.31).g - 0.5));
		lit = mix(lit, 0.6, scar * 0.8);
		dark = mix(dark, 2.0, scar * 0.6);
	} else if (what < 0.45) { // skin between thorns: rays, veins, holes at the edge, the moon shining through
		float out_k = COLOR.b;
		float tear = texture(noise_tex, vec2(UV.x * 0.13 + UV2.y * 0.37, UV.y * 0.028 + UV2.y * 0.11)).r;
		if (out_k > 0.55 && tear > 1.18 - 0.42 * out_k) { discard; }
		float edge = min(UV.x, 1.0 - UV.x);
		float w = max(fwidth(UV.x), 0.0001);
		float vein = 1.0 - smoothstep(0.05, 0.05 + w, abs(fract(UV.x * 4.0 + UV.y * 0.10 + tear * 0.6) - 0.5));
		vein *= 1.0 - smoothstep(0.08, 0.20, w);
		float through = cut(0.30, dot(see, normalize(moon_way)) + (tear - 0.5) * 0.4);
		lit = 2.7 + 0.9 * out_k + through * 0.8;
		dark = 1.0 + 0.6 * out_k + through * 1.6;
		float ink = max(vein * 0.7, max(1.0 - smoothstep(0.035, 0.035 + w, edge), cut(0.955, out_k)));
		lit = mix(lit, 0.8, ink);
		dark = mix(dark, 0.2, ink);
	} else if (what < 0.65) { // horn and teeth: rings, a pale tip
		float ring = 1.0 - smoothstep(0.09, 0.09 + fwidth(UV.y) * 2.0, abs(fract(UV.y * 1.15 + grit.g * 0.3) - 0.5));
		ring *= (1.0 - smoothstep(0.15, 0.40, fwidth(UV.y))) * step(base, 4.0);
		lit = mix(base + 0.9 * COLOR.b, 1.9 + COLOR.b, ring);
		dark = mix(base * 0.36 + 1.4 * COLOR.b, 0.3, ring);
	} else if (what < 0.82) { // the eye: a slit in a burning ring
		float gap = abs(UV.x * 0.9 + UV.y * 0.25) * 3.4 + UV.y * UV.y * 0.8;
		lit = mix(0.0, 5.0, cut(mix(0.62, 0.20, slit), gap));
		lit = mix(lit, 3.9, cut(0.86, fract(atan(UV.y, UV.x) * 3.2 + length(UV) * 2.0)) * step(0.5, lit));
		lit = mix(lit, 0.0, cut(0.90, length(UV)));
		lit = mix(lit, 3.4, cut(0.62, length(UV)) * (1.0 - cut(0.90, length(UV))));
		// the lids: the upper one comes far down, the lower one a little up; a wet line on the edge
		float upper = UV.y + 0.28 * UV.x * UV.x - (0.92 - 1.30 * lids - 0.42 * frown);
		float lower = -UV.y + 0.22 * UV.x * UV.x - (0.88 - 0.50 * lids - 0.10 * snarl);
		float lid = max(upper, lower);
		float fold = 1.0 - cut(0.035, abs(fract(max(upper, 0.0) * 2.6) - 0.5));
		lit = mix(lit, mix(2.9, 0.6, fold), cut(0.0, lid));
		lit = mix(lit, 0.0, 1.0 - cut(0.055, abs(lid)));
		dark = lit;
	} else if (what < 0.95) {
		float fold = abs(fract(UV.y * 0.9) - 0.5) * 2.0;
		lit = base + 0.9 * cut(0.75, fold);
		dark = lit * 0.6;
	} else { // hair
		float strand = cut(0.55, abs(fract(UV.x * 1.5 + 0.2 * sin(COLOR.b * 9.0)) - 0.5) * 2.0) * (1.0 - smoothstep(0.3, 0.8, fwidth(UV.x)));
		lit = base + 1.5 - 1.1 * strand;
		dark = base * 0.5 + 0.7 * strand * step(1.5, base);
	}
	float nl = dot(n, normalize(moon_way)) + (grit.b - 0.5) * 0.22;
	float t = mix(dark, mix(mix(dark, lit, 0.45), lit, cut(0.30, nl)), cut(0.02, nl));
	if (what > 0.65 && what < 0.82) { t = lit; }
	// the pen goes round it, and on the side away from the moon a pale rim divides it from the night
	float facing = abs(dot(n, see));
	if (skin) {
		t = mix(t, 3.7, (1.0 - cut(0.30, facing + (grit.g - 0.5) * 0.12)) * step(nl, 0.1));
		t = mix(t, 0.0, 1.0 - cut(0.10, facing));
	}
	// water runs off it where it has just come up
	float high = v_w.y + (grit.r - 0.5) * 6.0;
	if (what < 0.45) {
		// single runnels that break off, never whole lines: they would make a net with the edges of the scales
		vec2 rn = vec2((v_w.x + v_w.z) * 0.31, v_w.y * 0.05 + clock * 0.13);
		float run = texture(noise_tex, rn).b;
		float gap = texture(noise_tex, vec2(rn.x * 0.8 + 0.37, v_w.y * 0.16 + clock * 0.30)).r;
		float runs = cut(0.83 - 0.12 * soak + 0.010 * max(high, 0.0), run) * cut(0.46, gap);
		t = mix(t, 4.4, runs * step(high, 24.0) * step(0.02, soak));
	}
	float lake = step(dry_round.z, distance(v_w.xz, dry_round.xy));
	t = mix(t, 5.0, lake * step(-0.25, v_w.y - top) * (1.0 - cut(0.25 + 1.1 * texture(noise_tex, vec2(v_w.x + v_w.z, v_w.y * 0.3) * 0.07 + clock * 0.05).r, v_w.y - top))); // foam where it goes through the surface
	float wet = lake * (1.0 - cut(2.2 + 2.0 * grit.r, v_w.y - top)) * step(top, v_w.y); // and dark and shining right above it
	if (what < 0.45) { t = mix(t, t * 0.62, wet * step(t, 4.5)); }
	#ifdef UNDER
	t = mix(t, 1.4, 0.55 + 0.25 * step(0.5, fract(under * 0.4)));
#endif
	float a = air(v_w, d);
	vec3 col = tone(mix(t, 3.0, a * 0.40));
	if (what > 0.65 && what < 0.82) { col = mix(tone(t), t > 2.5 ? mix(accent * 1.25, accent * 0.5 + 0.5, step(4.5, t) * 0.35) : tone(t), anger); }
	ALBEDO = col;
#ifdef UNDER
	float glass = 0.05 + 0.95 * pow(1.0 - clamp(-see.y, 0.0, 1.0), 3.2);
	ALPHA = (1.0 - glass) * exp(-under * 0.42) * 0.92;
#endif
}
