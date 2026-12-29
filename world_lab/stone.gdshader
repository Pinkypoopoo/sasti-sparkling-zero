shader_type spatial;
// Old stone and iron, inked: flat paper where the moon falls, solid black where it does not, pen strokes between the two.
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform float lit_tone = 4.1;
uniform float half_tone = 2.7;
uniform float dark_tone = 0.35;
uniform float hatch_m = 0.055;
uniform float moss = 0.5;
uniform float back_light = 1.0;   // a second tone on the black side; 0 for fur
uniform vec2 block = vec2(1.7, 0.78); // size of the cut stones it is built of
uniform float courses = 1.0;       // 0 = one piece: iron, statues, rock
uniform float grain = 1.0;         // size of the patches and cracks: far things are drawn with a bigger brush
uniform float round_light = 0.0;   // bake_city.gd: 1 = every building is lit from the left of whoever looks at it from the field
uniform float wet_y = -99.0;      // below this it is dark and wet
uniform int wounds_on = 0;        // places where something hit the wall (world.gd chip): middle, reach
uniform vec4 wounds[8];
varying vec3 v_w;
varying vec3 v_n;
varying vec3 v_o;
varying vec3 c_dark;
varying vec3 c_lit;
varying float v_strokes;
varying float v_brush;
varying float v_air;
varying flat vec3 v_l;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(transpose(inverse(mat3(MODEL_MATRIX))) * NORMAL);
	v_o = VERTEX;
	vec2 out_way = normalize(MODEL_MATRIX[3].xz + vec2(0.0001));
	v_l = normalize(vec3(out_way.y * 0.86 - out_way.x * 0.10, 0.52, -out_way.x * 0.86 - out_way.y * 0.10));
}

void fragment() {
	float d = length(VERTEX);
	vec3 a = abs(v_n);
	vec2 uv = a.y > a.x && a.y > a.z ? v_w.xz : (a.x > a.z ? v_w.zy : v_w.xy); // strokes lie across, u runs along
	vec2 slant = vec2(uv.x * 0.80 + uv.y * 0.60, uv.y * 0.80 - uv.x * 0.60);
	vec4 big = texture(noise_tex, uv * 0.045 / grain);
	vec4 fine = texture(noise_tex, uv * 0.31 / grain);
	// stone in patches of two flat tones, a few chips and long cracks
	float patch_k = cut(0.62, big.r * 0.7 + fine.r * 0.3);
	float lit = lit_tone - 0.45 * patch_k;
	float top = cut(0.62, v_n.y + (fine.r - 0.5) * 0.5);
	float green = top * cut(1.0 - moss, big.g * 0.6 + fine.g * 0.4 + 0.12);
	lit = mix(lit, 3.0, green);
	float crack_w = abs(texture(noise_tex, uv * 0.055 / grain + 0.37).r - 0.5) + 0.20 * step(0.55, big.b);
	float crack = 1.0 - cut(0.0065, crack_w);
	float chip = hatch(slant, 0.30, hatch_m * 1.2, d) * cut(0.80, fine.r * 0.5 + big.g * 0.5);
	lit = mix(lit, 0.4, max(crack, chip));
	float hurt_k = 0.0; // the same wound drawn on the black side: pale edges on ink
	for (int i = 0; i < wounds_on; i++) {
		vec3 off = v_w - wounds[i].xyz;
		float far = length(off) / max(wounds[i].w, 0.01);
		if (far < 1.0) { // a pit of split facets, and cracks that run out of it
			vec2 q = a.y > a.x && a.y > a.z ? off.xz : (a.x > a.z ? off.zy : off.xy);
			float turn = atan(q.y, q.x) * 1.4324 + (big.g - 0.5) * 2.6;
			float ray = abs(fract(turn) - 0.5) * far * (1.0 + 0.6 * sin(floor(turn) * 7.3));
			float edge = far + (fine.r - 0.5) * 0.35;
			float facet = fract(floor(turn) * 0.618 + floor(far * 5.0 + big.b * 2.0) * 0.37);
			lit = mix(lit, facet > 0.5 ? 4.9 : 2.2, 1.0 - cut(0.36, edge));
			crack = max(crack, max(1.0 - cut(0.035 * (1.0 - far), ray), (1.0 - cut(0.03, abs(edge - 0.36))) ));
			crack = max(crack, (1.0 - cut(0.36, edge)) * step(0.82, facet));
			lit = mix(lit, 0.2, crack);
			hurt_k = max(hurt_k, max((1.0 - cut(0.36, edge)) * (facet > 0.5 ? 1.9 : (facet > 0.25 ? 1.0 : 0.0)), 1.6 * crack * step(0.36, edge)));
		}
	}
	float wet = 1.0 - cut(wet_y + 0.12 * (fine.r - 0.5), v_w.y);
	lit = mix(lit, 1.2, wet);
	v_strokes = hatch(slant, 0.62, hatch_m, d);
	v_brush = (big.r - 0.5) * 0.30 + (fine.b - 0.5) * 0.22;
	v_air = air(v_w, d);
	// the black side is not empty: the pale field throws light back on what faces it, and the joints of the stones stay readable
	float seam = courses > 0.0 ? joints(uv, block * grain, d) * cut(0.30, big.b) * courses : 0.0;
	float back = cut(0.34, dot(v_n, vec3(0.50, -0.38, 0.62)) + v_brush * 1.4) * back_light;
	// fur is never one flat shape: a lighter back and a dark belly, even in shadow
	float fur = (1.0 - back_light) * (cut(0.42, v_n.y + v_brush * 0.8) * 0.9 - cut(0.30, -v_n.y + v_brush * 0.8) * 1.3);
	c_dark = tone(mix(dark_tone + max(max(back * 0.55, seam * 1.05), hurt_k) + fur, 3.1, v_air));
	c_lit = tone(mix(mix(lit, 1.3, seam * 0.85), 3.95, v_air));
	if (lamps > 0) { // the black side of a pillar catches it, strokes and cracks stay ink
		int i;
		float k = lamp_near(v_w, normalize(v_n), i) + (fine.r - 0.5) * 0.12;
		float t = mix(3.9, 0.3, max(max(crack, chip), 0.85 * v_strokes * cut(0.45, big.r)));
		t = mix(dark_tone, t, step(0.05, lit_tone));
		c_lit = lamplit(c_lit, t, k, lamp_core[i], lamp_edge[i]);
		c_dark = lamplit(c_dark, t, k, lamp_core[i], lamp_edge[i]);
	}
	ALBEDO = vec3(1.0);
	EMISSION = c_dark;
	if (round_light > 0.5) {
		float nl = dot(normalize(v_n), v_l) + v_brush;
		EMISSION = mix(c_dark, c_lit, max(cut(0.30, nl), cut(-0.05, nl) * (1.0 - v_strokes) * 0.75));
		ALBEDO = vec3(0.0);
	}
}

void light() {
	float nl = dot(normalize(NORMAL), LIGHT) + v_brush;
	float sun = cut(0.5, ATTENUATION + v_brush * 0.4);
	float full = cut(0.30, nl) * sun;
	float part = cut(0.02, nl) * sun * (1.0 - v_strokes);
	DIFFUSE_LIGHT += (c_lit - c_dark) * max(full, part * 0.62);
}
