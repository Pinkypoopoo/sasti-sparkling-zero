// The lake. Its surface is a net that rises and sinks (sea.gdshaderinc). One looks into it where one looks down, and sees the sky, the city, the moon and whoever
// stands in it where one looks across; how deep it is decides how much of the ground still shows. All of it in flat tones with a hard edge.
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#include "res://world_lab/sea.gdshaderinc"
#ifdef LIGHT
#include "res://world_lab/phone.gdshaderinc"
uniform sampler2D city_near : repeat_enable, filter_linear_mipmap;
uniform sampler2D city_mid : repeat_enable, filter_linear_mipmap;
#else
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
#endif
uniform float mirror = 1.0;     // slider: 0 = only a flat tone, 1 = all steps
uniform float ripples = 1.0;
uniform vec4 holes[6];          // craters that the ground water has not filled yet: centre, reach, how high it stands by now (m)
uniform vec3 moon_way = vec3(-0.3, 0.45, -0.85);
uniform int neck = 0;           // what of the dragon stands over the water: balls along it
uniform vec4 neck_at[10];
varying vec3 v_w;
varying float v_up;
varying float v_fall; // m this point has fallen over the edge of the country

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bool pool = w.y < -0.0315;
	float cell = UV2.x * 2.0; // m between two points of the net here
	float high = 0.0;
	if (!pool) {
		float depth = -0.03 - height_at(w.xz);
		high = swell(w.xz, depth, cell * 2.2).x + tide(w.xz).r * smoothstep(0.0, 0.8, depth);
		if (dot(UV, UV) > 0.0) { // on the seam to the coarser net: the straight line between its neighbours
			float a = -0.03 - height_at(w.xz + UV);
			float b = -0.03 - height_at(w.xz - UV);
			high = 0.5 * (swell(w.xz + UV, a, cell * 4.4).x + tide(w.xz + UV).r * smoothstep(0.0, 0.8, a) + swell(w.xz - UV, b, cell * 4.4).x + tide(w.xz - UV).r * smoothstep(0.0, 0.8, b));
		}
	}
	w.y += high;
	v_up = high;
	vec4 over = over_edge(w, 3.4);
	w = over.xyz;
	v_fall = over.w;
	v_w = w;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

#ifndef LIGHT
float metres(vec2 uv, vec2 lin) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	return d <= 0.0000001 ? 99999.0 : lin.y / (d + lin.x);
}
#endif

// Somebody who stands in it: his dark picture hangs under him, broken by every wave.
float stands(vec2 p, vec3 dir) {
	float dark = 0.0;
	float flat_l = max(length(dir.xz), 0.001);
	vec2 go = dir.xz / flat_l;
	for (int i = 0; i < 2; i++) {
		if (feet[i].w <= 0.0 || feet[i].y > 6.0) { continue; }
		vec2 o = feet[i].xz - p;
		float along = dot(o, go);
		if (along < 0.0 || along > 14.0) { continue; }
		float aside = abs(o.x * go.y - o.y * go.x);
		float y = dir.y / flat_l * along - max(feet[i].y, -0.03) ;
		float wide = y < 0.95 ? 0.20 + 0.10 * step(0.4, y) : (y < 1.5 ? 0.34 : 0.17);
		dark = max(dark, (1.0 - cut(wide, aside)) * step(-0.1, y) * step(y, 1.95));
	}
	for (int i = 0; i < neck; i++) {
		vec3 o = neck_at[i].xyz - vec3(p.x, 0.0, p.y);
		float along = dot(o, dir);
		if (along > 0.0) { dark = max(dark, 1.0 - cut(neck_at[i].w, length(o - dir * along))); }
	}
	return dark;
}

// The sea goes over the edge: long torn strips that fall, white where they break, and far below nothing but mist.
float falls(float d) {
	float along = atan(v_w.x, v_w.z) * EDGE;
	float a = textureLod(noise_tex, vec2(along * 0.05504, v_fall * 0.0055 - clock * 0.15), clamp(log2(d * 0.031), 0.0, 7.0)).r;
	float b = textureLod(noise_tex, vec2(along * 0.31031, v_fall * 0.017 - clock * 0.40), clamp(log2(d * 0.17), 0.0, 7.0)).g;
	float t = 1.25 + 0.9 * cut(0.50, a);
	t = mix(t, 3.3, cut(0.57, b * 0.65 + a * 0.35));
	t = mix(t, 4.8, cut(0.50 + 0.35 * smoothstep(0.5, 9.0, v_fall) - 0.10 * smoothstep(20.0, 60.0, v_fall), b * 0.55 + a * 0.45));
	float k = smoothstep(5.0, 95.0, v_fall + (a - 0.5) * 40.0);
	return mix(t, 3.35, floor(k * 6.0 + 0.5) / 6.0);
}

void fragment() {
	float d = length(VERTEX);
	if (v_fall > 0.25) {
		ALBEDO = tone(falls(d));
#ifdef LIGHT
		ALPHA = 1.0;
#endif
	} else {
	vec2 p = v_w.xz;
	float bed = height_at(p);
	bool pool = v_w.y - v_up < -0.0315; // the water of one crater on its way up, a small sheet of its own; the big sheet has a hole there as long
	bool inside = false;
	for (int i = 0; i < 6; i++) { inside = inside || (holes[i].z > 0.0 && distance(p, holes[i].xy) < holes[i].z); }
	if (inside != pool || (pool && bed > v_w.y)) { discard; }
	float depth = v_w.y - bed;
	if (depth < -0.06 && d < 300.0) { discard; }
	float t = clock;
	vec3 ray = normalize(v_w - CAMERA_POSITION_WORLD);
	vec4 n1 = texture(noise_tex, p * vec2(0.030, 0.052) + wind_way * t * -0.011);
	vec4 n2 = texture(noise_tex, p * vec2(0.115, 0.165) - wind_way.yx * t * 0.019);
	float px = max(fwidth(p.x), fwidth(p.y));
	vec3 sw = swell(p, max(depth, 0.0), px * 2.0);
	vec4 r = rip(p);
	vec4 big = tide(p);
	vec2 stirred = lean_of(rip_tex, rip_at, p) + lean_of(tide_tex, tide_at, p);
	float breeze = 0.35 + 1.1 * gust(p) * wind; // where a gust touches it, it goes rough
	vec2 slope = sw.yz * 1.25 + stirred + (vec2(n2.r, n2.g) - 0.5) * 0.085 * breeze * ripples * smoothstep(0.0, 0.3, depth) / (1.0 + d * 0.012);
	vec3 nrm = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 dir = reflect(ray, nrm);
	dir = normalize(vec3(dir.x, abs(dir.y) + 0.004, dir.z));
	float face_on = clamp(dot(-ray, nrm), 0.0, 1.0);
	float glass = 0.05 + 0.95 * pow(1.0 - face_on, 3.2); // how much of it is mirror
	glass = mix(glass, floor(glass * 6.0 + n1.r) / 6.0, 0.55); // in steps, like everything here

	// what hangs in the mirror
	float t_c = mix(1.1, 3.1, smoothstep(0.0, 0.30, 0.34 - dir.y));
#ifdef LIGHT
	float hill = dir.y / max(length(dir.xz), 0.001);
	float az = atan(dir.x, -dir.z) / 6.2831853;
	float lod = 1.0 + 2.0 * n1.b + clamp(log2(d * 0.03), 0.0, 3.0);
	if (mirror > 0.0) {
		float v = textureLod(city_mid, vec2(az, 1.0 - (hill + 0.045) / 0.805), lod).r * step(hill, 0.76);
		t_c = mix(t_c, mix((v - 0.1) * 5.5, 2.55, 0.55) * 0.86, step(0.30, v));
		v = textureLod(city_near, vec2(az, 1.0 - (hill + 0.045) / 0.805), lod).r * step(hill, 0.76);
		t_c = mix(t_c, mix((v - 0.1) * 5.5, 2.35, 0.40) * 0.80, step(0.30, v));
	}
	vec4 there = textureLod(shade_tex, (p + normalize(dir.xz) * 3.0) / 1024.0 + 0.5, 0.0); // a stone between here and the sky
	t_c = mix(t_c, 0.6, step(there.g, 0.02) * 0.8);
#endif
	vec2 calmer = slope * 0.42 + (vec2(n1.g, n2.b) - 0.5) * vec2(0.05, 0.16) * ripples; // the moon stays in one piece, only its edge is torn
	vec3 to_moon = reflect(ray, normalize(vec3(-calmer.x, 1.0, -calmer.y)));
	float moon_k = dot(to_moon, normalize(moon_way));
	t_c = mix(t_c, 4.9, cut(0.9889, moon_k));
	vec3 seen = tone(t_c);
#ifndef LIGHT
	vec2 lin = vec2(PROJECTION_MATRIX[2][2], PROJECTION_MATRIX[3][2]);
	if (mirror > 0.0) {
		vec3 at = VERTEX;
		vec3 go = (VIEW_MATRIX * vec4(dir, 0.0)).xyz;
		float reach = 0.35;
		vec2 last = SCREEN_UV;
		float ok = 0.0;
		int steps = int(mix(10.0, 34.0, mirror));
		for (int i = 0; i < steps; i++) {
			at += go * reach;
			reach *= mix(1.45, 1.20, mirror);
			float want = -at.z;
			if (want <= 0.0) { break; }
			vec2 su = (vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * at.xy + vec2(PROJECTION_MATRIX[2][0], PROJECTION_MATRIX[2][1]) * at.z) / want * 0.5 + 0.5;
			if (su.x < 0.0 || su.x > 1.0 || su.y > 1.0 || su.y < 0.0) { break; }
			last = su;
			ok = 1.0;
			float have = metres(su, lin);
			if (have < want && want - have < reach * 1.7) { break; }
		}
		vec2 rim = smoothstep(vec2(0.0), vec2(0.06), last);
		vec2 rim2 = smoothstep(vec2(0.0), vec2(0.06), 1.0 - last);
		seen = mix(seen, textureLod(screen_tex, last, 0.0).rgb * vec3(0.78, 0.92, 0.90), ok * rim.x * rim2.x * 0.92);
	}
#else
	t_c = mix(t_c, 0.45, stands(p, dir) * (0.9 - 0.4 * n2.g));
	t_c *= 1.0 - 0.22 * (1.0 - cut(0.0, 0.02 - shade_top(p)));
#endif
	// what lies in it: the ground fades out step by step, below that it is only dark
	float path = max(depth, 0.0) / max(-ray.y, 0.16);
	float clear = exp(-path * 0.42);
	clear = mix(clear, (floor(clear * 5.0) + cut(0.5, fract(clear * 5.0) + (n2.g - 0.5) * 0.5)) / 5.0, 0.75);
	float moonward = dot(slope, normalize(moon_way.xz));
	float t_w = mix(0.35, 2.05, smoothstep(0.0, 0.75, clear)); // the water itself
	t_w += 0.9 * cut(0.075, moonward * -1.0 + (n2.r - 0.5) * 0.03) * (1.0 - smoothstep(30.0, 110.0, d)); // light goes through the back of a wave

	// a stroke of the pen along every crest that turns to the moon, another in the trough
	float near_k = 1.0 - smoothstep(24.0, 90.0, d);
	float stroke = cut(0.058, moonward + (n1.g - 0.5) * 0.045) * step(moonward, 0.092 + 0.05 * n2.g) * ripples * near_k;
	float swirl = length(stirred);
	float front = swirl * step(0.0, dot(stirred, -ray.xz)) + (n2.g - 0.5) * 0.035; // a ring that comes: its side is lighter, a thin line runs along its edge
	float side_k = cut(0.075, front);
	stroke = max(stroke, side_k * (1.0 - cut(0.098 + 0.03 * n1.g, front)));
	t_w = mix(t_w, 2.35, side_k * 0.75);
	vec3 col = tone(t_w);
	clear *= 1.0 - 0.6 * side_k;
	float road = pow(max(normalize(normalize(moon_way) - ray).y, 0.0), 260.0);
	float glint = cut(1.0 - road * 0.62, mix(n2.r, n1.r, smoothstep(18.0, 55.0, d)) * 0.55 + n1.b * 0.45 + moonward * 0.9);

	// foam: along the shore and the stones it walks in and out with the swell; where somebody tore the water open it lies as lace and goes slowly
	float walk = 0.050 + 0.018 * sin(t * 1.5 + p.x * 0.8 + p.y * 0.6) + (n2.r - 0.5) * 0.045;
#ifdef LIGHT
	float stone_m = textureLod(shade_tex, p / 1024.0 + 0.5, 0.0).g * 4.0;
	float gap = min(depth, max(stone_m - 0.25, 0.0) * 0.30);
	float foam = (1.0 - cut(walk, gap)) + (1.0 - cut(0.012, abs(gap - walk * 2.4))) * step(0.45, n2.g);
#else
	float gap = min(depth, (metres(SCREEN_UV, lin) + VERTEX.z) * max(-ray.y, 0.10));
	float steep = (abs(dFdx(gap)) + abs(dFdy(gap))) / max(px, 0.0001);
	float line_in = step(gap / max(steep, 0.0005), 0.55); // on flat land the foam stays a line at the shore, not a white sheet
	vec2 aside = vec2(max(0.12 / max(d, 0.5) * PROJECTION_MATRIX[0][0] * 0.5, 1.6 / VIEWPORT_SIZE.x), 0.0);
	float here = metres(SCREEN_UV, lin);
	line_in *= step(step(0.30, metres(SCREEN_UV + aside, lin) - here) + step(0.30, metres(SCREEN_UV - aside, lin) - here), 0.5); // a reed is too thin to carry foam
	float foam = line_in * ((1.0 - cut(walk, gap)) + (1.0 - cut(0.018, abs(gap - walk * 2.6))) * step(0.45, n2.g)) * step(gap, 0.6);
#endif
	foam *= step(d, 260.0);
	float torn = max(r.b, big.b);
	if (torn > 0.02) {
		vec2 q = p * (r.b > big.b ? 0.42 : 0.10) + slope * 0.4;
		float lace = abs(texture(noise_tex, q).g - 0.5) * 2.0;
		float lace2 = abs(texture(noise_tex, q * 2.3 + 0.4).r - 0.5) * 2.0;
		float blur = smoothstep(0.10, 0.55, px * (r.b > big.b ? 0.42 : 0.10) * 4.0); // from afar the lace runs together: then only what is really white stays white
		lace = mix(lace, 0.55, blur);
		lace2 = mix(lace2, 0.55, blur);
		foam = max(foam, 1.0 - cut(torn * 1.05 - 0.06, min(lace, lace2 + 0.12) + 0.25 * lace2));
	}
	for (int i = 0; i < 2; i++) { // a thin collar where somebody stands in it
		if (feet[i].w > 0.0 && feet[i].y < -0.05) {
			float c = length(p - feet[i].xz) + (n2.r - 0.5) * 0.10;
			foam = max(foam, (1.0 - cut(0.030, abs(c - 0.40 - 0.04 * sin(t * 3.0)))) * step(0.35, n2.g + 0.2));
		}
	}
	foam = clamp(foam, 0.0, 1.0);

	float a = air(v_w, d);
	float mist_k = a * mix(0.45, 1.0, smoothstep(120.0, 420.0, d));
#ifdef LIGHT
	float through = (1.0 - glass) * clear * (1.0 - smoothstep(70.0, 130.0, d)); // so much of the ground still comes up through it
	float t_all = (t_c * glass + t_w * max(1.0 - glass - through, 0.0)) / max(1.0 - through, 0.02);
	float cover = max(max(stroke * 0.85, glint), foam);
	t_all = mix(t_all, 4.3, stroke * 0.8);
	t_all = mix(t_all, 4.9, max(glint, foam));
	through *= 1.0 - cover;
	ALBEDO = tone(mix(t_all, 3.9, mist_k)); // all of it mixed as tones, the mist too, so it never leaves the seven colours and never turns brown
	ALPHA = 1.0 - through * (1.0 - mist_k);
#else
	vec2 bent = SCREEN_UV + (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xy * vec2(1.0, -1.0) * 0.22 * min(depth, 0.8) / max(d * 0.35, 1.0);
	if (metres(bent, lin) < -VERTEX.z) { bent = SCREEN_UV; } // that would be something before the water
	vec3 ground = textureLod(screen_tex, bent, 0.0).rgb;
	float path2 = min(path, max(metres(bent, lin) + VERTEX.z, 0.0) * 1.3); // legs and stones in it are nearer than the ground
	float clear2 = path2 < path ? exp(-path2 * 0.42) : clear;
	vec3 all = mix(mix(col, ground * mix(vec3(0.62, 0.86, 0.86), vec3(1.0), clear2), clear2), seen, glass);
	all = mix(all, tone(4.3), stroke * 0.8);
	all = mix(all, tone(4.9), max(glint, foam));
	ALBEDO = mix(all, tone(mix(1.9, 3.9, mist_k)), mist_k);
#endif
	}
}
