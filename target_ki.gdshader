shader_type spatial;
// TARGET tier only (target_ki.gd): every drawn shape of a ki blast, one per quad, picked by `kind`. Hard edges, a white core brighter than white (the
// glow picks it up), the colour of the element, ink outside. Nothing is lit, everything is redrawn on the clock of the drawings.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
#include "res://grade.gdshaderinc"
uniform int kind = 0;             // 0 ball in the hand, 1 comet, 2 glow on the floor, 3 shockwave on the floor, 4 burst, 5 smoke, 6 spark, 7 arc
uniform vec3 a_w = vec3(0.0);     // 0, 4, 5: middle; 1, 6: tail
uniform vec3 b_w = vec3(0.0);     // 1, 6: head
uniform float size = 1.0;         // metres: radius, or half width of a comet
uniform float age = 0.0;          // 0 .. 1 of its life
uniform float power = 0.0;        // 0 .. 1 how charged
uniform float seed = 0.0;
uniform vec3 core : source_color = vec3(1.0, 0.9, 0.6);
uniform vec3 edge : source_color = vec3(0.95, 0.25, 0.05);
uniform vec3 ink : source_color = vec3(0.012, 0.006, 0.01);
varying vec2 p;

float h1(float n) { return fract(sin(n * 91.345 + seed * 7.13) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h1(i), h1(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float n2(vec2 q) {
	vec2 i = floor(q); vec2 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i.x + i.y * 57.0), h1(i.x + 1.0 + i.y * 57.0), f.x), mix(h1(i.x + (i.y + 1.0) * 57.0), h1(i.x + 1.0 + (i.y + 1.0) * 57.0), f.x), f.y);
}

void vertex() {
	p = UV * 2.0 - 1.0;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world;
	if (kind == 1 || kind == 6) {
		vec3 axis = b_w - a_w;
		vec3 side = normalize(cross(axis + vec3(0.0001), CAMERA_POSITION_WORLD - b_w));
		vec3 along = normalize(axis + vec3(0.0, 0.00001, 0.0));
		world = mix(a_w, b_w + along * size * 1.4, UV.x) + side * p.y * size * 1.6;
	} else if (kind == 2 || kind == 3) {
		world = a_w + vec3(p.x, 0.0, p.y) * size;
	} else if (kind == 7) {
		world = VERTEX;
	} else {
		world = a_w + (right * p.x - up * p.y) * size;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec3 c = vec3(0.0);
	float a = 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	vec3 white = mix(core, vec3(1.0), 0.75) * 2.6;
	if (kind == 0) {
		// A core that breathes, flames that lick outward, and strokes of light that run INTO it.
		float tooth = (ang + PI) / TAU * 19.0;
		float lick = h1(floor(tooth)) * (1.0 - fract(tooth)) * 1.25 + 0.12 * n1(ang * 9.0 + 9.0); // torn points that turn one way, no petals
		float body = 0.24 + 0.10 * power;
		float flame = body * (1.28 + 0.95 * lick);
		float slot = floor((ang + PI) / TAU * 26.0);
		float run = fract(h1(slot) - TIME * (0.9 + 0.8 * h1(slot + 5.0)) * -1.0);
		float at = mix(1.0, body, run);
		float thin = abs(fract((ang + PI) / TAU * 26.0) - 0.5) * r * 0.24;
		bool stroke = h1(slot + 11.0) < 0.35 + 0.6 * power && r > at && r < at + 0.16 * (1.0 - run * 0.5) && thin < 0.012 && r > flame;
		if (r < body * 0.72) { c = white; }
		else if (r < body) { c = core * 1.8; }
		else if (r < flame * 0.86) { c = edge * 1.7; }
		else if (r < flame) { c = ink; }
		else if (stroke) { c = core * 1.6; }
		else { discard; }
	} else if (kind == 1) {
		// Along: 0 the end of the tail, 1 the nose. A round nose, spikes torn backward, a second skin of ink.
		float long_m = max(length(b_w - a_w), 0.1) + size * 1.4;
		float x = UV.x;
		float nose = (1.0 - x) * long_m / size;                     // in half widths behind the nose
		float y = abs(p.y) * 1.6;
		float side = p.y > 0.0 ? 1.0 : 0.0;
		float hull = nose < 1.0 ? sqrt(max(1.0 - (1.0 - nose) * (1.0 - nose), 0.0)) : pow(clamp(x / max(1.0 - size / long_m, 0.1), 0.0, 1.0), 0.7);
		float cell = nose * 1.15;
		float jag = fract(cell);
		float spike = step(0.9, nose) * (1.0 - jag) * h1(floor(cell) + side * 17.0);
		float outer = hull * (0.62 + 0.75 * spike);
		float mid = hull * (0.50 + 0.38 * spike);
		float inner = hull * mix(0.16, 0.42, smoothstep(0.3, 1.0, x)) * (0.85 + 0.3 * n1(nose * 3.0));
		if (y > outer) { discard; }
		c = y < inner ? white : (y < mix(inner, mid, 0.45) ? core * 1.7 : (y < mid ? edge * 1.8 : ink));
	} else if (kind == 2) {
		float cracks = step(0.86, n1(ang * 6.0 + r * 2.0)) * step(r, 0.9);
		float glow = pow(max(1.0 - r, 0.0), 2.2);
		c = mix(edge, core, glow) * (1.0 + cracks);
		a = clamp(glow * (0.35 + 0.65 * power) + cracks * glow * 0.8, 0.0, 0.95) * (1.0 - age);
	} else if (kind == 3) {
		float at = mix(0.15, 0.96, 1.0 - pow(1.0 - age, 2.6));
		float w = 0.13 * (1.0 - age) * (0.6 + 0.8 * n1(ang * 11.0)) + 0.006;
		float o = abs(r - at);
		if (o > w * 1.7) { discard; }
		c = o < w * 0.45 ? white : (o < w ? edge * 1.7 : ink);
	} else if (kind == 4) {
		// Uneven points, long and short; it opens at once and is eaten from the middle.
		float cell = (ang + PI) / TAU * 17.0;
		float f = abs(fract(cell) - 0.5) * 2.0;
		float reach = mix(0.45, 1.0, h1(floor(cell))) * (1.0 - pow(1.0 - min(age * 4.0, 1.0), 2.0));
		float star = mix(reach, 0.30, pow(f, 0.55));
		float eaten = smoothstep(0.25, 1.0, age) * 0.9;
		if (r > star || r < eaten * star * 1.02) { discard; }
		float t = r / star;
		c = t < 0.55 ? white * 0.55 : (t < 0.74 ? core * 1.8 : (t < 0.90 ? edge * 1.8 : ink));
	} else if (kind == 5) {
		// Three round billows; the light comes from below, then it is eaten away in patches.
		float d = min(length(p - vec2(-0.30, 0.10)) - 0.48, min(length(p - vec2(0.30, 0.16)) - 0.44, length(p - vec2(0.02, -0.26)) - 0.50));
		d += (n2(p * 5.0 + seed) - 0.5) * 0.16;
		if (d > 0.0 || n2(p * 3.4 + seed * 3.0) < age * 1.25 - 0.25) { discard; }
		c = d > -0.05 ? ink : (p.y > 0.28 - age * 0.5 && age < 0.5 ? edge * 0.55 : (p.x + p.y * -0.6 < -0.1 ? vec3(0.095, 0.062, 0.066) : vec3(0.042, 0.026, 0.032)));
	} else if (kind == 6) {
		if (abs(p.y) * 1.6 > UV.x * (1.0 - UV.x * 0.4)) { discard; }
		c = mix(edge * 2.0, white, UV.x) * (1.0 - age * 0.5);
	} else {
		c = abs(UV.y - 0.5) < 0.26 ? white : edge * 2.0;
	}
	ALBEDO = GRADE_VIEW(c);
	ALPHA = a;
}
