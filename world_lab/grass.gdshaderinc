// Every blade is a drawn shape: a flat tone, a dark foot, an ink edge on one side. Vertex data: VERTEX = foot of the blade in its tuft, NORMAL = its
// broad side, UV = (across -1..1, along 0..1), UV2 = (its own number 0..1, how it leans).
// LIGHT = for a phone: everything is decided at the corners of the blade, nothing per pixel, and nothing is asked of the air while it is quiet.
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#ifdef LIGHT
#include "res://world_lab/phone.gdshaderinc"
#endif
uniform float height = 0.62;         // m, the tallest
uniform float blade_w = 0.030;       // m, half a blade
uniform float far_from = 10.0;       // this ring begins ...
uniform float far_to = 40.0;         // ... and ends here (m from the lens); at both ends the blades shrink away one after another
uniform float near_from = 0.0;
uniform float near_to = 0.0;
uniform float edge_ink = 1.0;
uniform float step_fps = 12.0;
uniform float thin = 1.0;            // slider: share of the tufts that are drawn
varying float v_mass;
varying float v_id;
varying float v_gust;
varying float v_px;                  // half a blade in pixels
varying vec3 v_w;
varying float v_h;
varying vec3 c_dark;
varying vec3 c_lit;
varying float v_lamp;
varying vec3 v_core;
varying vec3 v_edge;
varying float v_red;

void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 lens = CAMERA_POSITION_WORLD;
	float id = fract(UV2.x + h21(floor(foot.xz * 3.0)));
	vec4 scar = scars(foot.xz);
	vec4 f = land(foot.xz, scar);
	float dist = length(foot - lens);
	float keep = step(fract(id * 7.31), thin);
	float shrink = clamp((far_to - dist) / max(far_to - far_from, 0.01) * 3.0 - id * 2.0, 0.0, 1.0);
	shrink *= near_to > 0.0 ? clamp((dist - near_from) / (near_to - near_from) * 3.0 - id * 2.0, 0.0, 1.0) : 1.0;
	float grow = f.g * mix(0.55, 1.15, id) * mix(0.75, 1.2, textureLod(noise_tex, foot.xz * 0.045, 0.0).r) * keep * shrink;
	grow *= 1.0 - f.b * 0.80;
	float cut_here = smoothstep(0.35, 0.65, scar.g + (id - 0.5) * 0.3);
	grow *= mix(1.0, 0.22, cut_here) * (1.0 - smoothstep(0.3, 0.7, scar.b));
	float h = height * grow;
	float s = UV.y;
	float t = floor(clock * step_fps + id * 0.999) / step_fps;
	float g = gust(foot.xz) * wind;
	vec3 hit = pushed(foot.xz);
	float sway = sin(t * (2.2 + id * 1.6) + foot.x * 0.35 + foot.z * 0.27 + id * 6.0);
	vec2 lean = vec2(cos(UV2.y), sin(UV2.y)) * (0.22 + 0.25 * id);
	lean += wind_way * (0.10 * wind + g * 0.95 + sway * (0.05 + 0.13 * g + 0.04 * wind));
	lean += hit.xy * 1.1;
	float bent = length(lean);
	lean *= min(1.0, 1.25 / max(bent, 0.001));
	float down = min(bent, 1.25);
	vec3 side = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 look = normalize(vec3(lens.x - foot.x, 0.0, lens.z - foot.z) + 0.0001);
	vec3 flat_side = vec3(look.z, 0.0, -look.x);
	side = normalize(mix(side, flat_side * sign(dot(side, flat_side) + 0.0001), 0.55)); // never quite edge-on
	float per_px = 2.0 * dist / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = max(blade_w * mix(0.7, 1.2, fract(id * 3.7)), per_px * 0.85);
	float taper = mix(1.0 - pow(s, 1.7), 1.0 - 0.35 * s, cut_here);
	vec3 at = foot;
	at.y = f.r + (foot.y - f.r) * 0.0;
	at.xz += lean * h * s * s;
	at.y += h * s * (1.0 - 0.38 * down * s) * (1.0 - 0.80 * hit.z) - 0.02;
	at += side * UV.x * w * taper * step(0.001, h);
	v_w = at;
	v_id = id;
	v_gust = g;
	v_mass = meadow(foot.xz);
	v_red = step(1.0 - 0.34 * f.a, id) * step(0.30, f.a);
	v_px = w * taper / per_px;
	v_h = h;
#ifndef LIGHT
	int near_lamp;
	v_lamp = lamp_near(at, vec3(0.0, 1.0, 0.0), near_lamp) + (id - 0.5) * 0.10;
	v_core = lamp_core[near_lamp];
	v_edge = lamp_edge[near_lamp];
#endif
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
#ifdef LIGHT
	float lt = v_mass + (id > 0.90 ? 0.8 : (id < 0.16 ? -1.0 : (id < 0.42 ? -0.4 : 0.0))) * (1.0 - smoothstep(5.0, 22.0, dist) * 0.7);
	lt = min(lt + 0.6 * step(0.62, g + (id - 0.5) * 0.22), 4.35);
	float la = 0.70 * smoothstep(mist_from, mist_to, dist) * mist;
	c_lit = tone(mix(lt, 3.9, la));
	c_dark = tone(mix(max(0.15, lt - 2.25), 3.1, la));
	c_lit = mix(c_lit, accent, v_red);
	c_dark = mix(c_dark, accent * 0.34, v_red);
	float open_sky = step(shade_top(foot.xz), at.y + 0.05);
	c_lit = mix(c_dark, c_lit, open_sky);
	c_dark = mix(tone(mix(max(lt - mix(2.6, 1.2, open_sky), 0.1), 3.6, la)), c_dark, v_red); // the foot of the blade
	if (lamps > 0) {
		int which;
		float lk = lamp_near(at, vec3(0.0, 1.0, 0.0), which) + (id - 0.5) * 0.10;
		vec3 outer = mix(c_lit, lamp_edge[which] * 0.8, step(0.12, lk));
		c_lit = mix(outer, lamp_core[which], step(0.44, lk));
	}
#endif
}

void fragment() {
#ifdef LIGHT
	ALBEDO = mix(c_dark, c_lit, cut(0.30, UV.y));
#else
	float d = length(VERTEX);
	float s = UV.y;
	float near = 1.0 - smoothstep(5.0, 22.0, d);
	float t = v_mass;
	// inside the mass: a few blades drawn dark, a few pale; far away only the big shapes are left
	t += (v_id > 0.90 ? 0.95 : (v_id < 0.16 ? -1.25 : (v_id < 0.42 ? -0.45 : 0.0))) * mix(0.22, 1.0, near);
	float foot = mix(0.16, 0.34, fract(v_id * 5.3));
	t = mix(t - mix(0.7, 1.55, near), t, cut(foot, s));
	t += 0.6 * cut(0.72, s) * step(0.45, fract(v_id * 9.1)) * smoothstep(0.14, 0.34, v_h) * mix(0.25, 1.0, near);
	t += 0.60 * cut(0.62, v_gust + (v_id - 0.5) * 0.22) * cut(0.35, s);                  // the front of a gust turns their pale side up
	t = min(t, 4.35);                                                                    // never paper white: that belongs to the fighters
	float edge = (1.0 - UV.x) * v_px;                              // pixels to the right-hand edge
	float pen = clamp(v_px * 0.34, 0.0, 2.4) * edge_ink;
	t = mix(t, 0.35, (1.0 - smoothstep(pen - 0.6, pen + 0.6, edge)) * step(2.2, v_px) * near);
	float a = air(v_w, d);
	c_lit = tone(mix(t, 3.9, a));
	c_dark = tone(mix(max(0.15, t - 2.25), 3.1, a));
	float red = v_red * cut(0.66, s);
	c_lit = mix(c_lit, mix(accent, tone(3.9), a * 0.72), red);
	c_dark = mix(c_dark, mix(accent * 0.34, tone(3.1), a * 0.72), red);
	if (lamps > 0) {
		c_lit = lamplit(c_lit, t, v_lamp, v_core, v_edge);
		c_dark = lamplit(c_dark, t - 0.6, v_lamp, v_core, v_edge);
	}
	ALBEDO = vec3(1.0);
	EMISSION = c_dark;
#endif
}

#ifndef LIGHT
void light() {
	DIFFUSE_LIGHT += (c_lit - c_dark) * step(0.5, ATTENUATION);
}
#endif
