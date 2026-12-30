shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// The flames of the awakened fighter: drawn tongues that stand up from the floor round him. Only the far side is drawn (cull_front), so they are always
// behind him and never hide him.
#include "res://grade.gdshaderinc"
uniform vec3 core : source_color = vec3(1.0, 0.86, 0.36);
uniform vec3 edge : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 ink : source_color = vec3(0.10, 0.01, 0.01);
uniform float height_m = 2.3;
varying float up;

void vertex() {
	up = VERTEX.y / height_m + 0.5;
}

// How far inside a tongue this point is (under 0 = beside it).
float tongue(float round_him, float count, float beat) {
	float at = round_him * count;
	float one = mod(floor(at), count);
	float tall = 0.30 + 0.50 * fract(sin(one * 12.99 + beat * 7.13) * 437.6);
	float rest = 1.0 - up / tall;
	float aside = fract(at) - 0.5 + 0.22 * sin(up * 9.0 - beat * 1.7 + one) * up;
	return 0.58 * pow(max(rest, 0.0), 0.7) - abs(aside) - (rest < 0.0 ? 1.0 : 0.0);
}

void fragment() {
	float beat = floor(mod(TIME, 60.0) * 12.0);
	float in_it = max(tongue(UV.x, 12.0, beat), tongue(UV.x + 0.045, 8.0, floor(beat * 0.5) + 3.0));
	if (in_it < 0.0) {
		discard;
	}
	ALBEDO = GRADE_VIEW(in_it < 0.035 ? ink : (in_it < 0.17 ? edge : core));
}
