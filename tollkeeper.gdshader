shader_type spatial;
// The Tollkeeper and the ink fang (tollkeeper.gd, sign_fx.gd): solid shapes in two flat tones, a hard line of light on one side, ink everywhere else.
// Whatever is under the floor is not there: that is how they come up and go down.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"
uniform int part = 0;             // 0 cloth, 1 the bell, 2 arms and claws, 3 the fang, 4 the coal in the bell
uniform float floor_y = 0.0;
uniform float beat = 0.0;         // 12 drawings in a second
uniform float anger = 0.0;        // the crack and the coal
uniform vec3 moon = vec3(-0.45, 0.55, 0.70);
uniform vec3 hot : source_color = vec3(0.86, 0.10, 0.09);
uniform vec3 bone : source_color = vec3(0.80, 0.76, 0.68);
uniform vec3 iron : source_color = vec3(0.30, 0.28, 0.33);
uniform vec3 ink : source_color = vec3(0.012, 0.008, 0.014);
varying vec3 v_w;
varying vec3 v_n;
varying vec3 v_o;

float h1(float n) { return fract(sin(n * 91.345 + 3.17) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); return mix(h1(i), h1(i + 1.0), f * f * (3.0 - 2.0 * f)); }

void vertex() {
	v_o = VERTEX;
	float loose = COLOR.r;
	float t = beat * 0.33;
	VERTEX.x += loose * (sin(t + VERTEX.y * 2.3 + UV.x * 12.0) * 0.10 + sin(t * 0.7 + UV.x * 31.0) * 0.05);
	VERTEX.z += loose * (cos(t * 0.8 + VERTEX.y * 1.9 + UV.x * 19.0) * 0.12);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	if (v_w.y < floor_y) { discard; }
	vec3 look = normalize(CAMERA_POSITION_WORLD - v_w);
	vec3 n = normalize(v_n);
	bool inside = dot(n, look) < 0.0;
	if (inside) { n = -n; }
	float lit = dot(n, normalize(moon));
	float graze = dot(n, look);
	float u = UV.x;
	float v = UV.y;
	vec3 c = ink;
	if (part == 4) {
		c = mix(hot, vec3(1.0, 0.72, 0.42), smoothstep(0.55, 0.95, graze)) * (2.2 + 1.8 * anger);
	} else {
		vec3 light = part == 0 ? iron : (part == 1 ? bone * 0.62 : (part == 2 ? bone * 0.80 : iron * 1.4));
		float wob = 0.10 * (n1(u * 30.0 + v * 6.0) - 0.5);
		if (part == 0) { // hanging folds: long black wedges that get wider as they run down, a thin light on the edge of each, and the hem in shreds
			float many = 17.0;
			float along = u * many + 0.35 * n1(v * 4.0 + 3.0) + 0.5 * n1(u * 5.0);
			float id = mod(floor(along), many);
			float f = fract(along);
			float black = 0.30 + 0.40 * v * (0.6 + 0.8 * h1(id));
			if (v > 0.80 && n1(u * 90.0 + 5.0) * 0.55 + h1(id + 3.0) * 0.45 > 1.0 - (v - 0.80) * 3.6) { discard; }
			bool worn = n1(u * 60.0 + floor(v * 26.0) * 7.0) > 0.86;
			c = f < black ? ink : (lit + wob > 0.12 ? light : light * 0.36);
			if (f > black && f < black + 0.05 && lit > -0.25 && v > 0.10 + 0.25 * h1(id + 7.0)) { c = bone * (lit > 0.12 ? 0.62 : 0.30); }
			if (worn && f > black) { c = ink; }
		} else if (lit + wob > 0.28) { c = light; }
		else if (part != 3 && lit + wob > -0.10) { c = light * 0.34; }
		if (part == 1) { // bands of the casting, dents, streaks of rust and the crack
			float band = min(min(abs(v - 0.20), abs(v - 0.27)), abs(v - 0.80));
			if (band < 0.010) { c = ink; }
			if (lit > 0.05 && lit < 0.5 && fract(v * 46.0 + n1(u * 20.0)) < 0.30 && n1(u * 44.0 + 9.0) > 0.42) { c = ink; }
			float way = 0.25 + 0.035 * (abs(fract(v * 3.1) - 0.5) * 4.0 - 1.0) + 0.02 * (n1(v * 19.0) - 0.5);
			float gap = (0.004 + 0.022 * v) * smoothstep(0.18, 0.34, v);
			float off = abs(u - way);
			if (off < gap) { c = hot * (1.3 + 2.2 * anger); }
			else if (off < gap + 0.010) { c = ink; }
		} else if (part == 2) { // dry skin over bone: short cuts across
			if (fract(v * 17.0 + 0.6 * n1(u * 9.0)) < 0.16 && lit < 0.75) { c = ink; }
		} else if (part == 3) {
			if (fract(u * 5.0 + v * 1.5) < 0.12) { c = ink; }
		}
		if (inside && part != 2) { c = ink;
			if (part == 1) { // the throat of the bell: rings of red that get narrower towards the dark
				float ring = fract(v * 9.0 + 0.10 * n1(u * 26.0 + beat * 0.2));
				if (v > 0.30 && ring < (v - 0.30) * (0.55 + 0.35 * anger)) { c = hot * (0.22 + 0.75 * v * v + 0.8 * anger); }
			} }
		else {
			if (graze < 0.30) { c = ink; }
			if (graze < 0.20 && lit > -0.15) { c = part == 0 ? bone * 0.9 : bone * 1.3; }
			if (graze < 0.24 && lit < -0.45) { c = hot * 1.1; } // the other side: the colour it burns with
		}
	}
	float at = v_w.y - floor_y;
	if (at < 0.05 + 0.05 * n1(v_w.x * 9.0 + v_w.z * 7.0 + beat)) { c = hot * 1.4; }
	ALBEDO = GRADE_VIEW(c);
}
