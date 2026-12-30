// The ground of the whole country: one net of triangles that travels with the lens (world.gd, _net), fine near by, coarse far out. Where no blade is
// drawn any more the ground itself is the meadow: the same big shapes, the same gusts running over it, the red fields.
// LIGHT = for a phone: the same drawing with fewer looks into pictures.
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#include "res://world_lab/sea.gdshaderinc"
#ifdef LIGHT
#include "res://world_lab/phone.gdshaderinc"
#endif
uniform float grass_from = 88.0; // m from the lens where the last blades begin to go ...
uniform float grass_to = 118.0;  // ... and are gone
varying vec3 v_w;
varying vec3 c_dark;
varying vec3 c_lit;
varying float v_brush;
varying vec3 v_slope;
varying float v_gust;

void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float h = height_at(p);
	if (dot(UV, UV) > 0.0) { // on the seam to the coarser net it sits on the straight line between its neighbours, so there is no crack
		h = 0.5 * (height_at(p + UV) + height_at(p - UV));
	}
	VERTEX = over_edge(vec3(p.x, h, p.y), 1.6).xyz;
	v_w = VERTEX;
	float s = max(0.5, UV2.x);
	float gx = height_at(p + vec2(s, 0.0)) - height_at(p - vec2(s, 0.0));
	float gz = height_at(p + vec2(0.0, s)) - height_at(p - vec2(0.0, s));
	v_slope = normalize(vec3(-gx, 2.0 * s, -gz));
	v_gust = gust(p) * wind;
	NORMAL = normalize(mat3(VIEW_MATRIX) * v_slope);
	VERTEX = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

#ifndef LIGHT
// Round stones set in earth, worked out and not photographed: sharp from any distance. x = how far inside its stone, y = the stone's own number
vec2 cobble(vec2 p) {
	vec2 c = floor(p);
	float a = 9.0;
	float b = 9.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 q = c + vec2(float(i), float(j));
			vec2 o = q + 0.5 + (vec2(h21(q), h21(q + 17.0)) - 0.5) * 0.62 - p;
			float d = dot(o, o);
			if (d < a) { b = a; a = d; id = h21(q + 5.0); } else if (d < b) { b = d; }
		}
	}
	return vec2(sqrt(b) - sqrt(a), id);
}
#endif

void fragment() {
	float d = length(VERTEX);
	vec2 p = v_w.xz;
	float sunk = -0.03 - v_w.y; // m of water over it
	if (sunk > 3.0) { // down there it is only dark
		ALBEDO = vec3(0.0);
#ifndef LIGHT
		EMISSION = tone(0.25);
		c_lit = c_dark = tone(0.25);
#else
		ALBEDO = tone(0.25);
#endif
	} else {
	vec2 waver = sunk > 0.02 ? (swell(p, sunk, 1.0).yz + lean_of(rip_tex, rip_at, p)) * 1.6 : vec2(0.0);
	p += waver * min(sunk, 1.2); // the water bends what lies under it
	vec4 scar = scars(p);
	vec4 f = land(p, scar);
	vec4 fine = texture(noise_tex, p * 0.16);
	vec4 big = texture(noise_tex, p * 0.021);
	// earth under the grass: the tone of the meadow, darker, with flecks lying in the wind's way
	float mass = meadow(p);
	float t = mass - 0.75;
	vec2 lay = vec2(dot(p, wind_way), dot(p, vec2(-wind_way.y, wind_way.x)));
#ifndef LIGHT
	t = mix(t, t - 1.0, hatch(lay, 0.34 * cut(0.66, fine.r), 0.07, d));
	t = mix(t, t + 0.8, hatch(lay + 3.7, 0.16 * cut(0.62, fine.g), 0.09, d));
#else
	t -= 0.6 * cut(0.70, fine.r);
#endif
	// where the blades end the ground goes on as a meadow
	float far = smoothstep(grass_from, grass_to, d + (big.g - 0.5) * 24.0) * smoothstep(0.10, 0.40, f.g);
	float crest = 0.60 * cut(0.62, v_gust + (fine.r - 0.5) * 0.22);
	t = mix(t, mass - 0.10 - 0.55 * cut(0.62, fine.g) + crest, far);
	// old paving: big uneven flags in the nave, round stones on the roads outside; sunk joints, grass in them
	float paved = 0.0;
	if (f.b > 0.05) {
		vec2 rough = (texture(noise_tex, p * 0.33).rg - 0.5) * 0.06;
		float in_stone;
		float id_k;
		float gone;
#ifndef LIGHT
		if (dot(p, p) > 3000.0) {
			float grow = d > 26.0 ? 2.0 : 1.0; // far away every four stones are drawn as one
			vec2 s = cobble(p / (0.46 * grow) + rough * 4.0);
			in_stone = cut(0.13, s.x);
			id_k = s.y;
			gone = step(0.10, h11(s.y));
			in_stone = mix(in_stone, 0.86, smoothstep(40.0, 90.0, d));
		} else
#endif
		{
			vec2 q = p / vec2(2.3, 1.7);
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 id = floor(q);
			vec2 e = abs(fract(q) - 0.5);
			float joint = max(e.x * 2.3, e.y * 1.7 + 0.30) + rough.x;
			in_stone = 1.0 - cut(1.075, joint);
			id_k = h21(id);
			gone = step(0.34, h21(id * 1.7)); // some are missing
		}
		paved = cut(0.5, f.b + (fine.r - 0.5) * 0.35) * gone;
		float flag_t = 3.2 + floor(id_k * 3.0) * 0.32;
		flag_t = mix(flag_t, 2.2, cut(0.72, big.g * 0.5 + fine.r * 0.5));
#ifndef LIGHT
		float crack = 1.0 - cut(0.010, abs(texture(noise_tex, p * 0.10 + id_k * 5.0).g - 0.5));
		flag_t = mix(flag_t, 0.6, crack * step(0.55, id_k));
		flag_t = mix(flag_t, 1.0, hatch(p.yx + rough * 2.0, 0.20 * cut(0.80, fine.g), 0.06, d));
#endif
		t = mix(t, mix(0.25, flag_t, in_stone), paved);
	}
	// torn earth
	float torn = cut(0.45, scar.b + (fine.r - 0.5) * 0.5) * step(0.01, scar.b);
	t = mix(t, 0.7 + 0.9 * cut(0.55, fine.g), torn);
	// the shore: dark wet mud
	float mud = 1.0 - cut(0.0, v_w.y + 0.03 + (fine.r - 0.5) * 0.10);
	float floor_t = 1.25 + 0.55 * cut(0.50, big.r * 0.6 + fine.g * 0.4) + 0.75 * cut(0.70, fine.r); // silt, and stones in it
	floor_t = mix(floor_t, t * 0.75, paved * step(0.02, sunk));
	t = mix(t, mix(1.1, floor_t, smoothstep(0.03, 0.08, sunk)), mud);
	if (sunk > 0.05) { // the net of light that the waves throw on it
		vec2 q = p * 0.23 + waver * 0.5;
		float a1 = abs(texture(noise_tex, q + clock * vec2(0.013, 0.008)).r - 0.5);
		float a2 = abs(texture(noise_tex, q * 1.37 - clock * vec2(0.010, 0.014) + 0.3).r - 0.5);
		float net = min(a1, a2) - length(waver) * 0.10;
		t += 1.5 * (1.0 - cut(0.006 + 0.026 * big.b, net)) * smoothstep(0.05, 0.20, sunk) * (1.0 - smoothstep(20.0, 50.0, d));
	}
	float a = air(v_w, d);
	v_brush = (fine.r - 0.5) * 0.35;
	c_lit = tone(mix(t, 3.9, a));
	c_dark = tone(mix(max(0.0, t - 2.3), 3.1, a));
	float red = far * (1.0 - mud) * (1.0 - paved) * cut(0.62, f.a * 0.62 + fine.g * 0.42 + crest * 0.1);
	c_lit = mix(c_lit, mix(accent, tone(3.9), a * 0.72), red);
	c_dark = mix(c_dark, mix(accent * 0.34, tone(3.1), a * 0.72), red);
#ifndef LIGHT
	if (lamps > 0) {
		int i;
		float k = lamp_near(v_w, v_slope, i) + (fine.r - 0.5) * 0.10;
		c_lit = lamplit(c_lit, t, k, lamp_core[i], lamp_edge[i]);
		c_dark = lamplit(c_dark, t - 0.5, k, lamp_core[i], lamp_edge[i]);
	}
#endif
#ifdef LIGHT
	float sun = cut(0.0, v_w.y + 0.10 - shade_top(p + (fine.rg - 0.5) * 0.5)) * cut(0.16, dot(v_slope, light_way) + v_brush * 0.3) * (1.0 - walker_shade(p, feet));
	c_lit = mix(c_dark, c_lit, sun);
	if (lamps > 0) {
		int i;
		float k = lamp_near(v_w, v_slope, i) + (fine.r - 0.5) * 0.10;
		c_lit = lamplit(c_lit, t, k, lamp_core[i], lamp_edge[i]);
	}
	ALBEDO = c_lit;
#else
	ALBEDO = vec3(1.0);
	EMISSION = c_dark;
#endif
	}
}

#ifndef LIGHT
void light() {
	DIFFUSE_LIGHT += (c_lit - c_dark) * cut(0.5, ATTENUATION + v_brush * 0.5) * cut(0.16, dot(normalize(NORMAL), LIGHT) + v_brush * 0.3);
}
#endif
