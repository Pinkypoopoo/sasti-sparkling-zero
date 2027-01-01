shader_type spatial;
// One shader for everything a studio fighter wears. Unshaded on purpose: his light is laid by hand (key, back light), black falls first, white last.
// COLOR: r open to the light, g edge (0.5 flat, more = ridge), b free mark, a kind (0 armour / skin, 1 blade, 2 cloth, 3 hair, 4 eye).
render_mode unshaded, cull_back;
uniform int part = 0; // 0 armour, 1 skin, 2 eyes, 3 cloth, 4 hair, 5 blade
uniform sampler2D gnarl : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ink : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform sampler2D lids : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent; // what the drawn lids leave open of the eye
uniform vec3 key_dir = vec3(-0.45, 0.72, 0.53); // world, towards the light
uniform vec3 back_dir = vec3(0.55, 0.45, -0.7);
uniform vec3 black_col : source_color = vec3(0.045, 0.043, 0.052);
uniform vec3 dark_col : source_color = vec3(0.145, 0.143, 0.158);
uniform vec3 mid_col : source_color = vec3(0.36, 0.355, 0.375);
uniform vec3 light_col : source_color = vec3(0.90, 0.89, 0.86);
uniform vec3 rim_col : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 skin_lit : source_color = vec3(0.855, 0.800, 0.770);
uniform vec3 skin_mid : source_color = vec3(0.600, 0.530, 0.512);
uniform vec3 skin_dark : source_color = vec3(0.185, 0.160, 0.170);
uniform vec3 glow_col : source_color = vec3(1.0, 0.5, 0.2);
uniform vec3 eye_dark : source_color = vec3(0.13, 0.135, 0.15);
uniform vec3 eye_light : source_color = vec3(0.74, 0.76, 0.79);
uniform vec3 lip_col : source_color = vec3(0.66, 0.36, 0.38);
uniform float lip_own = 0.0; // 0 as drawn, 1 lip_col
uniform float relief = 1.0;
uniform float shine = 1.0;
uniform float rim = 1.0;
uniform float grain = 0.5;
uniform float own_eyes = 0.0; // seen out of his own head: nothing of it stands before the lens
varying vec3 wn;
varying vec3 wp;
varying vec3 wt;
varying vec3 wb;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float cut(float x, float at, float soft) { // a hard edge that never crawls
	float w = max(fwidth(x), soft);
	return smoothstep(at - w, at + w, x);
}

void fragment() {
	if (own_eyes > 0.5 && (part == 4 || part == 2 || part == 1 && COLOR.b > 0.5 || distance(CAMERA_POSITION_WORLD, wp) < 0.32)) {
		discard;
	}
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 k = normalize(key_dir);
	vec4 g = texture(gnarl, UV * 0.30, 2.0); // only the long folds of the metal, never its grain
	float open = COLOR.r;
	vec3 big = n;
	vec3 col;
	if (part == 0 || part == 5 || part == 3) {
		vec2 b = (g.rg * 2.0 - 1.0) * relief * (part == 3 ? 0.35 : 0.60);
		vec3 t = normalize(cross(abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0), n));
		vec3 bt = cross(n, t);
		n = normalize(n + t * b.x + bt * b.y);
	}
	float lit = dot(n, k) * 0.5 + 0.5;
	float up = 1.0 - max(dot(big, v), 0.0);
	float back = max(dot(big, normalize(back_dir)), 0.0);
	if (part == 0 || part == 5) {
		float ridge = clamp((COLOR.g - 0.5) * 2.0, -1.0, 1.0);
		float hollow = smoothstep(0.08, 0.50, g.b); // ink stands in the hollows
		// charcoal rubbed soft: the big form decides, the grain only breathes
		float form = dot(big, k) * 0.5 + 0.5;
		float tone = mix(form, lit, 0.45) * (0.35 + 0.65 * open) + (g.b - 0.45) * 0.10 + ridge * 0.10;
		col = mix(black_col, dark_col, smoothstep(0.22, 0.58, tone) * mix(0.70, 1.0, hollow));
		col = mix(col, mid_col, smoothstep(0.52, 0.92, tone) * 0.75);
		// wet lacquer: long thin streaks where an edge turns to the light, nothing on the flats
		vec3 h = normalize(k + v);
		vec3 h2 = normalize(normalize(back_dir) + v);
		float crest = smoothstep(0.42, 0.78, g.b) * (0.55 + 0.9 * max(ridge, 0.0));
		float wet = (pow(max(dot(n, h), 0.0), 26.0) * 1.35 + 1.1 * pow(max(dot(n, h2), 0.0), 30.0)) * shine * open;
		float streak = wet * (0.50 + crest);
		col = mix(col, mid_col * 1.15, smoothstep(0.10, 0.42, streak) * 0.75);
		col = mix(col, light_col, cut(streak, 0.52, 0.05));
		if (part == 5) {
			col = mix(col, mid_col * 1.2, cut(COLOR.g + g.b * 0.25, 0.86, 0.02) * step(0.3, lit));
		}
	} else if (part == 1) {
		if (COLOR.b > 0.0) { // a face is lit as it is drawn: one clean soft shade on the far side, nothing across the features
			vec3 front = normalize(vec3(v.x, 0.0, v.z));
			lit = mix(lit, dot(big, normalize(k * 0.95 + front * 0.62)) * 0.5 + 0.5, COLOR.b);
		}
		float tone = lit * open;
		vec4 paint = texture(face, UV2) * step(0.5, COLOR.b);
		float away = smoothstep(1.0, 4.5, distance(CAMERA_POSITION_WORLD, wp)); // seen small, lashes and brows are drawn with a thicker pen
		paint.a = min(paint.a * (1.0 + 1.3 * away), 1.0);
		paint.rgb *= 1.0 - 0.55 * away * smoothstep(0.62, 0.35, paint.g);
		vec2 mouth = abs(UV2 - vec2(0.5, 0.800)) / vec2(0.145, 0.052);
		paint.rgb = mix(paint.rgb, lip_col * paint.r / 0.66, lip_own * step(max(mouth.x, mouth.y), 1.0) * smoothstep(0.55, 0.85, paint.a));
		float hatch = 0.0;
		float body = 1.0 - COLOR.b; // a painted body, a cleanly cut face
		col = mix(skin_dark, skin_mid, mix(smoothstep(0.10, 0.42, tone), smoothstep(0.18, 0.52, tone + hatch * 0.5), body));
		col = mix(col, skin_lit, mix(smoothstep(0.50, 0.78, tone), smoothstep(0.44, 0.84, tone + hatch * 0.6), body) * (1.0 - COLOR.b) + smoothstep(0.40, 0.66, tone) * COLOR.b);
		col = mix(col, paint.rgb * mix(0.80, 1.0, smoothstep(0.60, 0.68, tone)), paint.a);
		col = mix(col, vec3(0.045, 0.009, 0.014), smoothstep(0.10, 0.25, COLOR.g) * step(0.5, COLOR.b)); // the inside of her mouth
	} else if (part == 2) {
		vec2 c = UV - 0.5; // white, a clear iris that is dark above and full of light below, two lights
		float r = length(c * vec2(1.0, 0.94));
		col = mix(vec3(0.95, 0.95, 0.96), vec3(0.66, 0.67, 0.72), cut(-c.y, 0.135, 0.01)); // the lid throws its shade
		vec3 ic = mix(eye_dark * 1.7, eye_light, smoothstep(-0.10, 0.17, c.y));
		ic *= 1.0 - 0.22 * (1.0 - cut(r, 0.150, 0.008)); // an inner ring, then rays
		ic += vec3(0.09, 0.10, 0.11) * smoothstep(0.35, 1.0, sin(atan(c.y, c.x) * 42.0)) * smoothstep(0.12, 0.16, r) * smoothstep(0.235, 0.20, r) * step(-0.02, c.y);
		ic = mix(ic, eye_dark * 0.30, cut(r, 0.232, 0.008)); // the dark outer ring
		ic = mix(ic, vec3(0.012, 0.014, 0.022), 1.0 - cut(length(c), 0.078, 0.008));
		col = mix(col, ic, 1.0 - cut(r, 0.272, 0.008));
		col = mix(col, vec3(1.0), 1.0 - cut(length((c - vec2(-0.165, 0.012)) * vec2(0.55, 1.0)), 0.040, 0.008));
		col = mix(col, vec3(0.95, 0.98, 1.0), (1.0 - cut(length((c - vec2(0.150, 0.130)) * vec2(0.8, 1.0)), 0.026, 0.008)) * 0.9);
		vec4 lid = texture(lids, vec2(UV2.x, (UV2.y - 0.24) / 0.22));
		col = mix(col, lid.rgb, lid.a);
	} else if (part == 3) {
		float tone = lit * 0.9 + sin(UV.x * 90.0 + UV.y * 5.0) * 0.07;
		float strip = UV.x * 11.0 + 0.10 * sin(UV.y * 7.0);
		float id = fract(sin(floor(strip) * 91.7) * 437.5);
		float mid = abs(fract(strip) - 0.5) * 2.0;
		float reach = 0.62 + 0.38 * id; // every strip ends in a point of its own
		if (UV.y > 0.30 && mid > 1.0 - pow(clamp((UV.y - 0.30) / (reach - 0.30), 0.0, 1.0), 1.7)) {
			discard;
		}
		col = mix(black_col, dark_col, smoothstep(0.35, 0.75, tone));
		col = mix(col, mid_col * 0.8, cut(tone, 0.80, 0.02));
	} else {
		// one smooth sheet: soft light over the whole fall, a few fine dark strokes, a band of gloss
		float strand = texture(ink, vec2(UV.x * 0.16 + COLOR.b, UV.y * 0.06)).b;
		float fine = texture(ink, vec2(UV.x * 0.42 + COLOR.b * 3.0, UV.y * 0.05)).b;
		float tone = lit * 0.80 + COLOR.r * 0.16 + (strand - 0.5) * 0.16 - smoothstep(0.55, 1.0, COLOR.g) * 0.14;
		col = mix(skin_dark * 1.2, skin_mid * 1.05, smoothstep(0.20, 0.50, tone));
		col = mix(col, light_col * 0.92, smoothstep(0.44, 0.68, tone));
		col *= 1.0 - 0.30 * cut(0.33 - fine, 0.0, 0.03) * (1.0 - 0.4 * smoothstep(0.5, 0.9, tone));
		float band = abs(COLOR.g - 0.17 - 0.012 * sin(COLOR.b * 40.0) - (fine - 0.5) * 0.05);
		col = mix(col, vec3(1.0, 0.995, 0.98), smoothstep(0.045, 0.0, band) * smoothstep(0.45, 0.7, tone) * 0.85);
	}
	// light from behind draws the shape out of the dark
	float edge_light = pow(up, part == 1 ? 3.4 : 2.4) * (0.25 + 0.75 * back) * mix(0.6, 1.0, open) * (part == 1 ? 1.0 - 0.40 * COLOR.b : 1.0);
	if (part != 2) {
		col = mix(col, rim_col, cut(edge_light * rim + 0.0, part == 4 ? 0.62 : 0.52, 0.03) * (part == 4 ? 0.5 : 0.85));
	}
	float speck = fract(sin(dot(floor(FRAGCOORD.xy * 0.75), vec2(12.9898, 78.233)) + floor(TIME * 12.0)) * 43758.5453) - 0.5;
	col *= 1.0 + speck * 0.16 * grain;
	ALBEDO = col;
}
