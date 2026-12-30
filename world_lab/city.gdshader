shader_type spatial;
// One ring of the drawn city (bake_city.gd), a cylinder far outside. The picture holds tones; the colour, the mist at its feet and the haze are given here.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform sampler2D city : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float low = -0.045;
uniform float high = 0.76;
uniform float haze = 0.4;        // how far this ring has already gone into the air
uniform float haze_tone = 3.3;
uniform float foot = 0.10;       // slope up to which mist covers it
uniform float clock = 0.0;
uniform float order = 1.0;
varying vec3 v_p;
varying float v_foot;

void vertex() {
	v_p = VERTEX; // unit cylinder: x z on the circle, y = slope
	vec4 at = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	at.z = at.w * order * 0.0000002; // behind everything one can walk to, wherever the lens ends; the nearer picture before the farther one
	POSITION = at;
	v_foot = max(CAMERA_POSITION_WORLD.y - 2.0, 0.0) / length(MODEL_MATRIX[0].xyz); // where the horizon stands on it
}

void fragment() {
	float az = atan(v_p.x, -v_p.z) / 6.2831853;
	vec2 uv = vec2(az, 1.0 - (v_p.y - low) / (high - low));
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	float v = textureGrad(city, uv, dx, dy).r;
	if (v < 0.05 || v_p.y > high || v_p.y < low) {
		discard;
	}
	float t = clamp((v - 0.1) / 0.9, 0.0, 1.0) * 5.0;
	float n = texture(noise_tex, vec2(az * 6.0 + clock * 0.0010, v_p.y * 2.0)).b;
	float m = 1.0 - smoothstep(0.0, foot, v_p.y - v_foot - (n - 0.5) * foot * 0.55);
	float k = clamp(haze + (1.0 - haze) * floor(m * 5.0 + 0.5) / 5.0, 0.0, 1.0);
	ALBEDO = tone(mix(mix(t * 0.92, haze_tone, 0.35 * hush), haze_tone + 1.0 * floor(m * 5.0 + 0.5) / 5.0, k));
}
