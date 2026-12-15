// Beat grade: the one colour treatment every shader of ours ends with. The values
// are global, so a hard cut to another beat costs nothing per material. Set by
// fight_director.gd; grade.gd repeats this math for engine materials.

global uniform float grade_strength;
global uniform float grade_mono;
global uniform float grade_contrast;
global uniform float grade_shadow_crush;
global uniform float grade_rim_boost;
global uniform vec4 grade_tint;  // rgb multiply, a: how much strong accents keep their colour
global uniform vec4 grade_lo;    // shadow colour
global uniform vec4 grade_mid;   // mid colour, a: the brightness it sits at
global uniform vec4 grade_hi;    // highlight colour, a: the brightness it sits at
global uniform vec4 grade_rim;

// Graded as the screen shows it (gamma 2 stands in for sRGB).
vec3 grade_apply(vec3 lin) {
	vec3 result = lin;
	if (grade_strength > 0.0) {
		vec3 c = sqrt(max(lin, vec3(0.0)));
		float l = dot(c, vec3(0.299, 0.587, 0.114));
		float t = clamp((l - grade_shadow_crush) / max(1.0 - grade_shadow_crush, 0.01), 0.0, 1.0);
		t = clamp((t - grade_mid.a) * (1.0 + grade_contrast) + grade_mid.a, 0.0, 1.0);
		vec3 ramp = t < grade_mid.a
			? mix(grade_lo.rgb, grade_mid.rgb, t / max(grade_mid.a, 0.01))
			: mix(grade_mid.rgb, grade_hi.rgb, clamp((t - grade_mid.a) / max(grade_hi.a - grade_mid.a, 0.01), 0.0, 1.0));
		ramp = mix(ramp, vec3(t), grade_mono) * grade_tint.rgb;
		float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
		ramp = mix(ramp, c, grade_tint.a * smoothstep(0.35, 0.6, sat));
		vec3 graded = mix(c, ramp, grade_strength);
		result = graded * graded;
	}
	return result;
}

// Additive effects: black must stay black, so only their light is recoloured.
vec3 grade_glow(vec3 lin) {
	return mix(lin, grade_hi.rgb * grade_hi.rgb * max(lin.r, max(lin.g, lin.b)), grade_strength * 0.85);
}
