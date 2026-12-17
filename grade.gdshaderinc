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
global uniform float grade_vignette; // dark screen edges
global uniform float grade_grain;    // film grain amount
global uniform float grade_seed;     // changes 12 times a second

// Reference look (dark seinen): x saturation, y how flat the shadow is (0 = old tinted shadow, 1 = one flat tone),
// z shadow tone value, w how blue it leans. npr_ref2: x arena brightness, y light-shaft strength, z fold strength, w fold threshold.
global uniform vec4 npr_ref;
global uniform vec4 npr_ref2;

// Desaturates everything except colours that are already strongly saturated (the fighter's one hot accent).
vec3 ref_desat(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float s = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
	return mix(mix(vec3(l), c, npr_ref.x), c, smoothstep(0.45, 0.7, s));
}

// One flat, near-black, slightly blue shadow shape instead of a tinted copy of the albedo.
vec3 ref_shade(vec3 base, vec3 shade) {
	float l = dot(base, vec3(0.299, 0.587, 0.114));
	// The slider is the value as seen on screen, so it goes through the display gamma.
	vec3 tone = pow(vec3(npr_ref.z) * vec3(1.0 - npr_ref.w * 0.5, 1.0 - npr_ref.w * 0.2, 1.0 + npr_ref.w) * (0.7 + 0.6 * clamp(l, 0.0, 1.0)), vec3(2.2));
	return mix(shade, tone, npr_ref.y);
}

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

// The same grade plus the dark screen edges and the film grain, for everything drawn
// in the scene. They are computed here, per pixel, because a separate full-screen
// draw costs a pass of its own on a phone GPU. GRADE_VIEW needs FRAGCOORD, so it
// only works inside fragment().
vec3 grade_view(vec3 lin, vec2 uv) {
	vec3 result = grade_apply(lin);
	if (grade_strength > 0.0) {
		float away = length((uv - 0.5) / vec2(0.54, 0.41));
		result = mix(result, grade_lo.rgb * grade_lo.rgb * 0.16, smoothstep(0.5, 1.0, away) * grade_vignette);
		if (grade_grain > 0.0) {
			float n = fract(sin(dot(floor(uv * vec2(480.0, 270.0)) + grade_seed, vec2(12.9898, 78.233))) * 43758.5453);
			result = max(result + (n - 0.5) * grade_grain * 0.12, vec3(0.0));
		}
	}
	return result;
}

#define GRADE_VIEW(c) grade_view((c), FRAGCOORD.xy / VIEWPORT_SIZE)

// Additive effects: black must stay black, so only their light is recoloured.
vec3 grade_glow(vec3 lin) {
	return mix(lin, grade_hi.rgb * grade_hi.rgb * max(lin.r, max(lin.g, lin.b)), grade_strength * 0.85);
}
