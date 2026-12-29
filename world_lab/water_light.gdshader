shader_type spatial;
// The lake for a phone. It asks nothing of the finished picture (that would make the phone draw everything into memory and read it back): the drawn city and
// the moon are mirrored by looking them up, the stones near by as dark upright strokes, foam comes from the height of the land and the plan of the stones.
render_mode unshaded, fog_disabled, shadows_disabled;
#define LIGHT
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#include "res://world_lab/phone.gdshaderinc"
uniform sampler2D city_near : repeat_enable, filter_linear_mipmap;
uniform sampler2D city_mid : repeat_enable, filter_linear_mipmap;
uniform float mirror = 1.0;
uniform float ripples = 1.0;
uniform vec4 holes[6];
uniform vec3 moon_way = vec3(-0.3, 0.45, -0.85);
varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = length(VERTEX);
	vec2 p = v_w.xz;
	float bed = height_at(p);
	bool pool = v_w.y < -0.0315; // the water of one crater on its way up, a small sheet of its own; the big sheet has a hole there as long
	bool inside = false;
	for (int i = 0; i < 6; i++) {
		inside = inside || (holes[i].z > 0.0 && distance(p, holes[i].xy) < holes[i].z);
	}
	if (inside != pool || (pool && bed > v_w.y)) { discard; }
	if (bed > 0.05 && d < 300.0) { discard; }
	float t = clock;
	vec3 ray = normalize(v_w - CAMERA_POSITION_WORLD);
	vec4 n1 = texture(noise_tex, p * vec2(0.030, 0.085) + vec2(t * 0.010, t * 0.016));
	vec4 n2 = texture(noise_tex, p * vec2(0.11, 0.30) - vec2(t * 0.021, t * 0.010));
	vec3 dir = reflect(ray, normalize(vec3((n1.r - 0.5) * 0.10 + (n2.r - 0.5) * 0.05, 1.0, (n1.g - 0.5) * 0.05)));
	dir.y = abs(dir.y) + 0.004;
	float slope = dir.y / length(dir.xz);
	float az = atan(dir.x, -dir.z) / 6.2831853;
	float t_c = mix(1.1, 3.1, smoothstep(0.0, 0.30, 0.34 - dir.y));
	float lod = 1.0 + 2.0 * n1.b;
	float v = textureLod(city_mid, vec2(az, 1.0 - (slope + 0.045) / 0.805), lod).r * step(slope, 0.76);
	t_c = mix(t_c, mix((v - 0.1) * 5.5, 2.55, 0.55) * 0.86, step(0.30, v));
	v = textureLod(city_near, vec2(az, 1.0 - (slope + 0.045) / 0.805), lod).r * step(slope, 0.76);
	t_c = mix(t_c, mix((v - 0.1) * 5.5, 2.35, 0.40) * 0.80, step(0.30, v));
	// a stone between here and the sky: is the air dark a little way along the mirrored ray?
	vec4 there = textureLod(shade_tex, (p + normalize(dir.xz) * 3.0) / 1024.0 + 0.5, 0.0);
	t_c = mix(t_c, 0.6, step(there.g, 0.02) * 0.8);
	float moon_k = dot(normalize(dir), normalize(moon_way));
	t_c = mix(t_c, 4.8, cut(0.9889, moon_k + (n2.g - 0.5) * 0.006));
	float dark = 1.0 - cut(0.0, 0.02 - shade_top(p));
	t_c = mix(t_c, t_c * 0.72, dark);
	// pale strokes, the road of light
	float y = p.y / 0.42 + n1.g * 3.0 + sin(p.x * 0.35 + t * 1.3) * 0.25;
	float wide = 0.13 * ripples * cut(0.60, n1.b * 0.55 + n2.r * 0.45) * (1.0 - smoothstep(20.0, 90.0, d));
	float aa = fwidth(y) * 2.0;
	t_c = mix(t_c, 4.2, (1.0 - smoothstep(wide - aa, wide + aa, abs(fract(y) - 0.5) * 2.0)) * 0.8);
	float road = pow(max(normalize(normalize(moon_way) - ray).y, 0.0), 260.0);
	t_c = mix(t_c, 4.9, cut(1.0 - road * 0.62, n2.r * 0.55 + n1.b * 0.45));
	// foam along the shore and round the stones
	float stone_m = textureLod(shade_tex, p / 1024.0 + 0.5, 0.0).g * 4.0;
	float gap = min(v_w.y + 0.03 - bed, max(stone_m - 0.25, 0.0) * 0.30);
	float walk = 0.045 + 0.016 * sin(t * 1.5 + p.x * 0.8 + p.y * 0.6) + (n2.r - 0.5) * 0.04;
	t_c = mix(t_c, 4.7, clamp((1.0 - cut(walk, gap)) + (1.0 - cut(0.012, abs(gap - walk * 2.2))) * step(0.45, n2.g), 0.0, 1.0) * step(d, 260.0));
	for (int i = 0; i < 2; i++) { // rings from every foot in the water
		if (feet[i].w > 0.0 && feet[i].y < 0.6) {
			float r = length(p - feet[i].xz) + (n2.r - 0.5) * 0.12;
			for (int k = 0; k < 2; k++) {
				float age = fract(t * 0.55 + float(k) * 0.5);
				t_c = mix(t_c, 4.6, (1.0 - cut(0.035 * (1.0 - age) + 0.004, abs(r - 0.35 - age * 1.9))) * step(age * 0.8, n2.g + 0.25));
			}
		}
	}
	for (int i = 0; i < blows; i++) { // and one big one from every blow
		vec4 h = blow_how[i];
		if (h.z > 0.0 && h.x < 2.2 && h.w < 0.5) {
			float r = length(p - blow_line[i].xy) + (n1.r - 0.5) * 0.7;
			t_c = mix(t_c, 4.8, (1.0 - cut(0.16 * h.z * max(0.0, 1.0 - h.x / 2.2), abs(r - h.x * 14.0))) * step(r, h.y * 1.6) * step(0.25, n2.g));
		}
	}
	float a = air(v_w, d);
	ALBEDO = tone(mix(t_c, 3.9, a * mix(0.45, 1.0, smoothstep(120.0, 420.0, d))));
}
