#include "res://world_lab/ink.gdshaderinc"
uniform float width_m = 0.030;  // real width near the lens
uniform float px_min = 0.9;     // at 1080 lines
uniform float px_max = 6.5;
uniform float line_gain = 1.0;  // slider
varying vec3 v_w;
uniform float ink_tone = 0.0;

#ifdef MERGED // many things in one mesh (yard.gd): which side and whether it is a crease stand in UV
#define SIDE UV.x
#define CREASE UV.y
#else
#define SIDE CUSTOM0.w
#define CREASE CUSTOM1.w
#endif

#ifdef LIGHT
varying float v_t;
#endif

void vertex() {
	vec3 a = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 b = (MODELVIEW_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
#ifdef MERGED
	mat3 turn = mat3(MODELVIEW_MATRIX);
#else
	mat3 turn = transpose(inverse(mat3(MODELVIEW_MATRIX)));
#endif
	vec3 na = turn * CUSTOM1.xyz;
	vec3 nb = turn * CUSTOM2.xyz;
	float fa = dot(na, -a);
	float fb = dot(nb, -a);
	bool outline = fa * fb <= 0.0;
	bool crease = CREASE > 0.5;
	bool gone = !outline && (!crease || (fa < 0.0 && fb < 0.0)) || a.z > -0.06 || b.z > -0.06;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float thin = mix(1.0, 0.85 * (1.0 - smoothstep(13.0, 28.0, -a.z)), hush);
	if (gone || thin < 0.01) {
		POSITION = vec4(0.0, 0.0, -10.0, 1.0);
	} else {
		float press = textureLod(noise_tex, v_w.xz * 0.21 + v_w.yy * vec2(0.17, 0.29), 0.0).g;
		float px = width_m * PROJECTION_MATRIX[1][1] * 540.0 / -a.z;
		px = clamp(px, px_min, px_max) * line_gain * mix(0.30, 1.55, press) * (outline ? 1.45 : 0.85) * thin;
		vec4 ca = PROJECTION_MATRIX * vec4(a * 0.9965 , 1.0);
		vec4 cb = PROJECTION_MATRIX * vec4(b * 0.9965, 1.0);
		vec2 way = cb.xy / cb.w - ca.xy / ca.w;
		way.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
		way = normalize(way + vec2(0.000001, 0.0));
		vec2 off = vec2(-way.y, way.x) * SIDE - way * 0.35; // SIDE: which side, seen from this end
		off.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
		ca.xy += off * px / 1080.0 * ca.w;
		POSITION = ca;
#ifdef LIGHT
		v_t = mix(ink_tone, 3.1, clamp(0.62 * smoothstep(mist_from, mist_to, -a.z) + 0.30 * smoothstep(150.0, 760.0, -a.z), 0.0, 1.0) * mist);
#endif
	}
}

void fragment() {
#ifdef LIGHT
	ALBEDO = tone(v_t);
#else
	float d = length(VERTEX);
	ALBEDO = tone(mix(ink_tone, 3.1, air(v_w, d)));
#endif
}
