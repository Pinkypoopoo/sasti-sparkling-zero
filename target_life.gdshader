shader_type spatial;
// TARGET tier only (target_life.gd): what lives in the Gothic Eclipse. Flat cut-outs like the drawn horizon they stand before, moved here, without a line
// of script a frame. kind: 0 clouds, 1 birds, 2 chains with lanterns, 3 banners, 4 figures in the arches, 5 dust thrown up by a heavy blow.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://grade.gdshaderinc"

uniform int kind = 0;
uniform vec4 tone : source_color = vec4(0.2, 0.05, 0.06, 1.0);
uniform vec4 deep : source_color = vec4(0.05, 0.02, 0.03, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.35, 0.15, 1.0);
uniform float wind = 1.0;
uniform float stir = 0.0;                 // 1 right after a heavy blow, then fading
uniform vec4 blow = vec4(0.0, 0.0, 0.0, 9.0); // where it was, and how long ago

varying vec4 v_own; // random numbers of this one
varying float v_fold;
varying float v_long;

float beat(float t, float per_s) {
	return floor(t * per_s) / per_s; // drawn, not computed: it moves in steps
}

void vertex() {
	v_own = INSTANCE_CUSTOM;
	v_fold = 0.0;
	v_long = 1.0;
	if (kind == 0) {
		float turn = (v_own.x + TIME * 0.0011 * wind * (0.5 + v_own.w)) * TAU;
		vec3 out_w = vec3(sin(turn), 0.0, -cos(turn));
		vec3 along = vec3(cos(turn), 0.0, sin(turn));
		VERTEX = out_w * (176.0 + 30.0 * v_own.w) + along * VERTEX.x * mix(70.0, 130.0, v_own.y) + vec3(0.0, mix(78.0, 132.0, v_own.z) + VERTEX.y * mix(26.0, 46.0, v_own.y), 0.0);
	} else if (kind == 1) {
		float t = beat(TIME, 24.0);
		float flock = floor(v_own.x * 3.0);
		float fear = stir * (0.6 + 0.8 * v_own.z);
		float a = t * (0.16 + 0.05 * v_own.y) * (mod(flock, 2.0) < 0.5 ? 1.0 : -1.0) + v_own.y * 1.5 + flock * 2.1;
		vec3 mid = vec3(sin(flock * 2.3 + 0.5), 0.0, -cos(flock * 2.3 + 0.5)) * 52.0;
		float r = 26.0 + 13.0 * v_own.z + 14.0 * fear;
		vec3 way = vec3(-sin(a), 0.0, cos(a)) * (mod(flock, 2.0) < 0.5 ? 1.0 : -1.0);
		vec3 at = mid + vec3(cos(a), 0.0, sin(a)) * r + vec3(0.0, 33.0 + 9.0 * v_own.w + 2.5 * sin(t * 0.7 + v_own.w * 20.0) + 10.0 * fear, 0.0);
		float flap = sin(t * (9.0 + 4.0 * v_own.w + 9.0 * fear) + v_own.z * 40.0) * (0.35 + 0.65 * step(0.0, sin(t * 0.9 + v_own.y * 30.0) + fear));
		vec3 side = cross(vec3(0.0, 1.0, 0.0), way);
		VERTEX = at + (side * VERTEX.x + way * VERTEX.z + vec3(0.0, 1.0, 0.0) * abs(VERTEX.x) * flap) * 1.25;
	} else if (kind == 2) {
		v_long = mix(4.0, 9.0, v_own.x);
		float down = 1.0 - UV.y;
		float t = beat(TIME, 24.0);
		float swing = sin(t * (1.5 - 0.6 * v_own.x) + v_own.y * TAU) * (0.035 + 0.02 * wind + 0.16 * stir);
		VERTEX.x += swing * pow(down, 1.35) * v_long;
		VERTEX.y = -down * v_long * (1.0 - 0.5 * swing * swing);
	} else if (kind == 3) {
		float down = 1.0 - UV.y;
		float t = beat(TIME, 24.0);
		float at = down * 5.2 - t * (1.7 + 0.5 * wind) + v_own.y * TAU + UV.x * 1.3;
		float amp = (0.10 + 0.16 * wind + 0.5 * stir) * down;
		VERTEX.z += sin(at) * amp + 0.35 * sin(t * 0.6 + v_own.x * 9.0) * wind * down * down;
		VERTEX.x += cos(at * 0.7) * 0.10 * down;
		v_fold = cos(at + UV.x * 1.9);
	} else if (kind == 4) {
		// They stand and wander in their arch, and step back from whoever comes near.
		vec3 here = MODEL_MATRIX[3].xyz;
		float near = smoothstep(16.0, 26.0, distance(here.xz, CAMERA_POSITION_WORLD.xz));
		float t = beat(TIME, 8.0);
		float path = sin(t * (0.10 + 0.08 * v_own.x) + v_own.y * TAU);
		VERTEX.x = VERTEX.x * (cos(t * (0.10 + 0.08 * v_own.x) + v_own.y * TAU) > 0.0 ? 1.0 : -1.0) + path * 2.1;
		VERTEX.y = VERTEX.y * near + 0.04 * abs(sin(t * 3.0 + v_own.z * 9.0)) * near;
		v_fold = near;
	} else {
		float t = blow.w;
		float a = v_own.x * TAU;
		float far = (1.0 - exp(-t * 3.2)) * mix(3.0, 8.5, v_own.y);
		float rise = v_own.z * 0.7 * (1.0 - exp(-t * 2.0));
		float grown = mix(0.22, 0.75, v_own.w) * smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.5, 1.15, t));
		vec3 at = blow.xyz + vec3(cos(a), 0.0, sin(a)) * far + vec3(0.0, 0.12 + rise, 0.0);
		grown *= smoothstep(4.0, 7.0, distance(at, CAMERA_POSITION_WORLD)); // never a puff before the lens
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		VERTEX = at + right * VERTEX.x * grown + vec3(0.0, 1.0, 0.0) * VERTEX.y * grown;
	}
}

void fragment() {
	vec3 col = tone.rgb;
	vec2 p = UV * 2.0 - 1.0; // -1 .. 1, y down
	if (kind == 0) {
		// A heap of round tufts on a torn flat foot, lit from below by the fires of the town.
		float env = 1.0 - pow(abs(p.x), 2.4);
		float top = -1.0;
		for (int i = 0; i < 9; i++) {
			float f = float(i);
			float cx = -0.82 + f * 0.205 + 0.09 * sin(f * 4.1 + v_own.w * 30.0);
			float rad = (0.16 + 0.15 * abs(sin(f * 2.3 + v_own.z * 20.0))) * (0.55 + 0.45 * env);
			float dx = (p.x - cx) / rad;
			if (abs(dx) < 1.0) { top = max(top, sqrt(1.0 - dx * dx) * rad * 2.1 + 0.62 * (1.0 - cx * cx) * (0.6 + 0.4 * sin(f * 3.7 + v_own.x * 40.0)) - 0.30); }
		}
		float foot = -0.34 - 0.10 * step(0.25, sin(p.x * 17.0 + v_own.w * 50.0)) * env;
		float up = -p.y;
		if (up > top || up < foot || abs(p.x) > 0.97) { discard; }
		col = up > top - 0.10 ? mix(tone.rgb, glow.rgb, 0.22) : (up < foot + 0.16 + 0.07 * sin(p.x * 11.0 + v_own.y * 9.0) ? mix(tone.rgb, glow.rgb, 0.45) : (up < top - 0.34 ? deep.rgb : tone.rgb));
	} else if (kind == 1) {
		col = deep.rgb;
	} else if (kind == 2) {
		float m = (1.0 - UV.y) * v_long; // metres from the hook
		float lamp = m - (v_long - 0.95);
		if (lamp > 0.0) { // a lantern: a cage with light in it
			float half_w = lamp < 0.22 ? lamp * 3.4 : 0.80 - 0.16 * step(0.86, lamp);
			if (abs(p.x) > half_w) { discard; }
			bool glass = lamp > 0.26 && lamp < 0.82 && abs(p.x) < 0.62 && abs(abs(p.x) - 0.05) > 0.07;
			float flick = 0.86 + 0.14 * sin(floor(TIME * 12.0) * 2.4 + v_own.z * 50.0);
			col = glass ? glow.rgb * 1.5 * flick : deep.rgb;
		} else {
			float link = fract(m / 0.34);
			bool flat_on = fract(m / 0.68) < 0.5;
			float w = flat_on ? 0.34 * sqrt(max(0.0, 1.0 - pow(link * 2.0 - 1.0, 2.0))) : 0.10;
			float hole = flat_on ? w - 0.15 : 0.0;
			if (abs(p.x) > w || abs(p.x) < hole) { discard; }
			col = deep.rgb;
		}
	} else if (kind == 3) {
		float down = 1.0 - UV.y;
		float teeth = 0.86 + 0.10 * abs(fract(UV.x * 3.5 + v_own.z) * 2.0 - 1.0) + 0.04 * sin(UV.x * 31.0 + v_own.x * 40.0);
		if (down > teeth) { discard; }
		col = v_fold > 0.35 ? tone.rgb : (v_fold > -0.45 ? mix(tone.rgb, deep.rgb, 0.55) : deep.rgb);
		// The sign of the arena: a black sun with its burning edge.
		vec2 c = vec2(p.x, (down - 0.38) * 5.0);
		float r = length(c);
		if (r < 0.62) { col = r > 0.47 && c.x + c.y * 0.4 > -0.35 ? glow.rgb * (v_fold > -0.45 ? 0.95 : 0.5) : deep.rgb; }
		if (abs(p.x) > 0.86 && down < teeth - 0.03) { col = mix(col, glow.rgb, 0.35); }
	} else if (kind == 4) {
		float down = UV.y;
		float body = 0.17 + 0.50 * smoothstep(0.16, 1.0, down) + 0.05 * sin(down * 17.0 + v_own.w * 9.0) * down;
		float head = length(vec2(p.x * 0.52, (down - 0.10) * 1.9)) - 0.135; // a hood
		float staff = v_own.x > 0.5 ? abs(p.x - 0.72) - 0.045 : 1.0;
		if ((down < 0.17 || abs(p.x) > body) && head > 0.0 && staff > 0.0 || v_fold < 0.02) { discard; }
		col = deep.rgb;
	} else {
		float r = length(p * vec2(1.0, 1.15)) + 0.12 * sin(atan(p.y, p.x) * 5.0 + v_own.x * 40.0);
		if (r > 0.92) { discard; }
		col = p.y + p.x * 0.3 < -0.15 ? tone.rgb : mix(tone.rgb, deep.rgb, 0.6);
	}
	ALBEDO = GRADE_VIEW(col);
}
