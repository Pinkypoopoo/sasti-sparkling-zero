shader_type spatial;
// The flat drawings of the hand signs (sign_fx.gd): one quad each, picked by `kind`. Ink with one hot edge, hard shapes, nothing lit.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
#include "res://grade.gdshaderinc"
uniform int kind = 0;             // 0 the wave on the floor, 1 the sign between his hands, 2 the black on the floor, 3 the black flame along a blade, 4 where the hand will fall
uniform vec3 a_w = vec3(0.0);     // the middle; 3: the grip
uniform vec3 b_w = vec3(0.0);     // 3: the tip
uniform float size = 1.0;
uniform float age = 0.0;          // 0 .. 1
uniform float beat = 0.0;         // changes with every drawing, 12 in a second
uniform int pick = 0;             // 1: which sign
uniform vec3 hot : source_color = vec3(0.86, 0.10, 0.09);
uniform vec3 bone : source_color = vec3(0.93, 0.89, 0.80);
uniform vec3 ink : source_color = vec3(0.012, 0.008, 0.014);
varying vec2 p;

float h1(float n) { return fract(sin(n * 91.345 + 3.17) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h1(i), h1(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float round1(float ang, float many, float s) { // noise that closes round a circle
	float x = (ang + PI) / TAU * many; float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(h1(mod(i, many) + s), h1(mod(i + 1.0, many) + s), f);
}
float line(vec2 q, vec2 a, vec2 b, float w0, float w1) { // a brush stroke: thick where it starts
	vec2 d = b - a; float t = clamp(dot(q - a, d) / dot(d, d), 0.0, 1.0);
	return length(q - a - d * t) - mix(w0, w1, t);
}
float arc(vec2 q, vec2 m, float r, float from, float to, float w) {
	vec2 d = q - m; float ang = mod(atan(d.y, d.x) - from, TAU);
	float t = clamp(ang / (to - from), 0.0, 1.0);
	if (ang > to - from) { t = ang - (to - from) < TAU - ang ? 1.0 : 0.0; }
	vec2 e = m + vec2(cos(from + t * (to - from)), sin(from + t * (to - from))) * r;
	return length(q - e) - w * (1.0 - 0.75 * t);
}
// Up is +y. No letter of any alphabet: each shows the way the two hands went.
float drawn(vec2 q, int which) {
	float d = 9.0;
	if (which == 0) { // RISE: two horns out of one line
		d = min(arc(q, vec2(-0.62, 0.42), 0.55, -PI * 0.45, PI * 0.12, 0.10), arc(vec2(-q.x, q.y), vec2(-0.62, 0.42), 0.55, -PI * 0.45, PI * 0.12, 0.10));
		d = min(d, line(q, vec2(-0.55, -0.38), vec2(0.6, -0.42), 0.09, 0.02));
		d = min(d, line(q, vec2(0.0, -0.02), vec2(0.02, 0.62), 0.085, 0.01));
	} else if (which == 1) { // ROOT: three roots under a bar
		d = line(q, vec2(-0.62, 0.40), vec2(0.62, 0.44), 0.11, 0.05);
		d = min(d, line(q, vec2(0.0, 0.4), vec2(-0.03, -0.72), 0.10, 0.01));
		d = min(d, line(q, vec2(-0.22, 0.4), vec2(-0.55, -0.42), 0.08, 0.01));
		d = min(d, line(q, vec2(0.24, 0.4), vec2(0.56, -0.36), 0.08, 0.01));
	} else if (which == 2) { // OPEN: two bows that turn their backs to each other
		d = min(arc(q, vec2(-0.86, 0.0), 0.52, -PI * 0.38, PI * 0.38, 0.12), arc(vec2(-q.x, -q.y), vec2(-0.86, 0.0), 0.52, -PI * 0.38, PI * 0.38, 0.12));
		d = min(d, length(q) - 0.09);
	} else if (which == 3) { // CLOSE: a shut eye
		d = min(arc(q, vec2(0.0, -0.42), 0.80, PI * 0.2, PI * 0.8, 0.10), arc(vec2(q.x, -q.y), vec2(0.0, -0.42), 0.80, PI * 0.2, PI * 0.8, 0.10));
		d = min(d, line(q, vec2(-0.30, 0.02), vec2(0.34, 0.0), 0.07, 0.015));
	} else { // TURN: two hooks round nothing
		d = min(arc(q, vec2(0.0), 0.56, PI * 0.12, PI * 0.95, 0.13), arc(-q, vec2(0.0), 0.56, PI * 0.12, PI * 0.95, 0.13));
	}
	return d;
}

void vertex() {
	p = UV * 2.0 - 1.0;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 world;
	if (kind == 1) {
		world = a_w + (right * p.x - up * p.y) * size;
	} else if (kind == 3) {
		vec3 way = b_w - a_w;
		vec3 along = normalize(way + vec3(0.0, 0.00001, 0.0));
		vec3 side = normalize(cross(way + vec3(0.0001), CAMERA_POSITION_WORLD - b_w));
		world = mix(a_w - along * size * 0.4, b_w + along * size * 1.6, UV.x) + side * p.y * size;
	} else {
		world = a_w + vec3(p.x, 0.0, p.y) * size;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec3 c = ink;
	float a = 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	if (kind == 0) { // splashed outward: torn points at the front, the hot line behind them, the floor white where it has just been
		float front = 0.18 + 0.78 * sqrt(age);
		float torn = front + 0.10 * (round1(ang, 26.0, 1.0) - 0.5) + 0.05 * (round1(ang, 71.0, 7.0) - 0.5);
		float back = front - 0.34 * (1.0 - age) - 0.06 * round1(ang, 33.0, 3.0);
		float dash = round1(ang, 120.0, 11.0);
		if (r > torn || r < back - 0.16 * dash) { discard; }
		if (r > torn - 0.022) { c = bone * 1.3; }
		else if (r < back) { if (dash < 0.55) { discard; } c = ink; }
		else if (r < back + 0.03 && age < 0.8) { c = hot * 1.8; }
		a = step(age, 0.97);
	} else if (kind == 1) {
		vec2 q = vec2(p.x, -p.y) * 1.15;
		q += 0.025 * (vec2(n1(q.y * 9.0 + beat), n1(q.x * 9.0 + beat + 40.0)) - 0.5) * 2.0;
		float d = drawn(q, pick);
		float shown = smoothstep(0.0, 0.18, age);
		float gone = smoothstep(0.55, 1.0, age);
		d += (1.0 - shown) * 0.12 + gone * 0.16 * (0.4 + n1(q.x * 14.0 + q.y * 23.0));
		if (d < 0.0) { c = age < 0.25 ? bone * 2.4 : mix(bone * 1.5, hot * 2.0, gone); }
		else if (d < 0.05) { c = ink; }
		else if (d < 0.085) { c = hot * 1.5; }
		else { discard; }
	} else if (kind == 2) { // the pool: arms that run out, slow rings
		float edge_r = age * (0.70 + 0.26 * round1(ang, 9.0, 5.0) + 0.10 * round1(ang, 23.0, 2.0));
		if (r > edge_r) { discard; }
		float ring = abs(fract(r * 4.0 - beat * 0.035) - 0.5);
		if (r > edge_r - 0.028) { c = hot * 1.5; }
		else if (ring < 0.035 && round1(ang, 14.0, floor(r * 4.0) * 5.0 + 9.0) > 0.52) { c = hot * 0.5; }
	} else if (kind == 3) { // tongues that lean back from the tip, no two alike, and flecks that have come off
		float s = abs(p.y);
		float hand = p.y > 0.0 ? 31.0 : 0.0;
		float x = UV.x * 11.0 - s * 3.4;
		float n = n1(x + hand + beat * 0.55) * 0.66 + n1(x * 2.6 + hand - beat * 0.83) * 0.34;
		float ends = smoothstep(0.02, 0.22, UV.x) * smoothstep(1.0, 0.80, UV.x + s * 0.1);
		float high = (0.12 + 1.25 * n * n) * ends * age;
		float fleck = n1(x * 3.1 + hand + beat * 0.55) * n1(s * 9.0 - beat * 0.9 + floor(x * 2.0));
		bool loose = s > high + 0.05 && s < high + 0.42 && fleck > 0.70 && ends > 0.6;
		if ((s > high && !loose) || (s < 0.09 && UV.x < 0.74)) { discard; }
		if (loose) { c = hot * 1.7; }
		else if (s > high - 0.055 - 0.05 * n) { c = mix(hot * 2.0, bone * 1.6, step(0.74, n)); }
	} else { // the warning: a ring that tightens until the hand is there
		float at = mix(1.0, 0.42, age);
		float w = 0.035 + 0.03 * round1(ang, 17.0, floor(beat));
		bool star = abs(fract((ang + PI) / TAU * 8.0) - 0.5) < 0.04 + 0.10 * (1.0 - r) && r < at && r > at * 0.62;
		if (abs(r - at) < w || star) { c = hot * 2.0; }
		else if (abs(r - at) < w + 0.035) { c = ink; }
		else { discard; }
	}
	ALBEDO = GRADE_VIEW(c);
	ALPHA = a;
}
