// Muscles that swell and clothes that give (flesh.gd). Everything is laid out on the body in its rest pose: arms out along x, front +z, his left = -x.
// Shared by the colours (sheet.gdshader) and the pens (sheet_ink.gdshader): both have to swell and tear at the same places.
uniform vec4 flex = vec4(0.0);       // biceps left, right, thigh left, right: 0 loose .. 1 as hard as it gets (a little more while it springs)
uniform float strain = 0.0;          // how hard the whole man works
uniform float torn = 0.0;            // his clothes: 0 whole .. 1 what is left after a long fight

bool on_arm(vec3 r) { return abs(r.x) > 0.13 && r.y > 1.33; }
bool on_leg(vec3 r) { return r.y < 0.98 && r.y > 0.12; }
// Along the arm: 0 shoulder, 1 elbow, 2 wrist. Round it: 0 above, + to the front, in radians.
vec2 arm_at(vec3 r) { return vec2((abs(r.x) - 0.136) / 0.226, atan(r.z + 0.003, r.y - 1.457)); }
// Round the leg: 0 in front, + outwards.
float leg_round(vec3 r) {
	float mid = mix(0.045, 0.073, smoothstep(0.40, 1.00, r.y));
	return atan(abs(r.x) - mid, r.z + 0.004);
}
float hill(float x) { return exp(-x * x * 1.4); }

float swell(vec3 r, float slot) {    // metres outwards
	bool cloth = slot > 7.5 && slot < 8.5 || slot < 2.5 || slot > 10.5 && slot < 11.5;
	if (!cloth) { return 0.0; }
	if (on_arm(r)) {
		vec2 a = arm_at(r);
		float f = r.x < 0.0 ? flex.x : flex.y;
		float front = 0.5 + 0.5 * cos(a.y - 1.35);
		return hill((a.x - 0.58) / 0.30) * (0.024 * f * front * front + 0.012 * strain * (1.0 - clamp(f, 0.0, 1.0)) * (1.0 - front)) + 0.008 * strain * hill((a.x - 1.35) / 0.30);
	}
	if (on_leg(r)) {
		float f = r.x < 0.0 ? flex.z : flex.w;
		float front = 0.5 + 0.5 * cos(leg_round(r) - 0.3);
		return 0.020 * f * front * hill((r.y - 0.76) / 0.13) + 0.012 * f * (1.0 - front) * hill((r.y - 0.44) / 0.09);
	}
	return 0.0;
}

float tri(float x) { return abs(fract(x) - 0.5) * 2.0; }
// The coat's hem is ripped upwards in a few long wedges. > 0 = nothing left here, in metres.
float rip(vec3 r, float hang) {
	if (torn <= 0.0 || hang < 0.5 || r.y > 0.86) { return -1.0; }
	float a = atan(r.x, r.z);
	const vec3 at[5] = vec3[5](vec3(0.62, 0.40, 0.0), vec3(-1.05, 0.52, 0.25), vec3(2.05, 0.60, 0.0), vec3(-2.45, 0.46, 0.25), vec3(2.95, 0.36, 0.55)); // where, how high, from which wear on
	float best = -1.0;
	for (int i = 0; i < 5; i++) {
		float much = clamp((torn - at[i].z) / 0.45, 0.0, 1.0);
		if (much <= 0.0) { continue; }
		float top = 0.20 + at[i].y * mix(0.45, 1.0, much);
		float up = clamp((top - r.y) / (top - 0.18), 0.0, 1.0);
		float d = a - at[i].x - 0.10 * up * sin(at[i].x * 7.0);
		d = (d - 6.2831853 * floor(d / 6.2831853 + 0.5)) * max(length(r.xz), 0.05);
		float w = 0.050 * much * pow(up, 0.75) + 0.007 * (tri(r.y * 13.0 + at[i].x) - 0.4) * step(0.02, up);
		best = max(best, r.y < top ? w - abs(d) : -1.0);
	}
	return best;
}
