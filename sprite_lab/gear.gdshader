shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
// The "3D that reads as a drawing" way: big shadow shapes from smoothed normals (gear.gd), one hard border, a shadow colour of its own for every material,
// hard blocks of light on metal, a rim fixed to the view. Every border is worked out per pixel, so it stays crisp at any distance; no texture is enlarged but the base colours.
instance uniform vec4 hit_flash : instance_index(3);
instance uniform vec4 fighter_key : instance_index(11) = vec4(0.0);
instance uniform float fpp_near : instance_index(8) = 0.0;
global uniform vec3 anime_key_dir;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float kinds[48];
uniform vec3 key_col : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 rim_col : source_color = vec3(1.0, 0.42, 0.20);
uniform float cut = 0.12;           // where the shadow begins
uniform float bias = 0.25;          // how much the painted threshold of a vertex (COLOR.r) moves it
uniform float deep = 0.62;          // how far below the border the black shapes begin
uniform float front = 0.75;         // how much of the light comes from the lens' side
uniform float rim_from = 0.70;       // the smaller, the wider the ribbon of light on plates
uniform float sheen = 0.62;
uniform float shine = 0.92;         // how small the hard light on metal is
uniform vec3 bounce_col : source_color = vec3(0.75, 0.12, 0.08);
uniform float soft = 1.0;           // pixels of softness of a border
uniform vec4 chest_at = vec4(0.0); // his chest in the world, w = strength: a limb that is further from the lens than it falls into shadow, from any side
varying vec4 v_col;
varying float v_slot;
varying float v_hand;               // 0 body, 1 bare hand, 2 cuff, 3 torso: what the game hides in first person
varying vec3 v_obj;
varying vec3 v_rest;                // place in the rest pose before the build: drawn shapes are laid out here, in metres
uniform float torso = 0.0;          // 1 = this mesh carries the drawn chest and belly
uniform float drawn = 1.0;          // weight of those lines
uniform vec3 skin_lit = vec3(0.861, 0.749, 0.522);  // what light and shadow make of skin; gear.gd reads both from the drawn face, so cheek, ear and hand are one person
uniform vec3 skin_dark = vec3(0.518, 0.312, 0.293);
uniform float own_hair = 0.0;       // 1 = the hair keeps the colour it has, 0 = it is drawn black
uniform vec4 tg_wound[6];           // gore.gd: where a blow drew blood, in the rest pose, w = how wide (m)
uniform vec4 tg_blood = vec4(0.0);  // its colour, a = 1 when there is any
uniform vec3 skin_own = vec3(-1.0);  // the drawn face's own skin: ears and neck take it, whatever is painted on them
uniform float head = 0.0;           // 1 = this mesh carries the ears

void vertex() {
	v_col = COLOR;
	v_slot = UV2.x;
	v_hand = UV2.y;
	v_obj = VERTEX;
	v_rest = CUSTOM0.xyz;
}

float hard(float x) { return clamp(x / max(fwidth(x) * soft, 0.0001) + 0.5, 0.0, 1.0); }
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// One pen line: d = distance from its middle, w = half its width here, both in metres. Worked out per pixel, so it is as sharp at 20 cm as at 20 m.
float pen(float d, float w) {
	float px = max(fwidth(d), 0.00001);
	return w <= 0.0 ? 0.0 : clamp((max(w, px * 0.35) - abs(d)) / px + 0.5, 0.0, 1.0) * clamp(w / px * 1.6, 0.0, 1.0);
}

// Chest and belly as they are drawn: x = ink, y = shadow shape.
vec2 anatomy(vec3 p) {
	if (p.z < 0.0 || p.y < 1.08 || p.y > 1.47) { return vec2(0.0); }
	float x = abs(p.x);
	float ink = 0.0;
	float dark = 0.0;
	float under = 1.318 + 3.4 * (x - 0.070) * (x - 0.070) + 0.002 * sin(x * 90.0);
	float span = smoothstep(0.010, 0.045, x) * (1.0 - smoothstep(0.112, 0.146, x));
	ink = max(ink, pen(p.y - under, 0.0036 * span * (0.45 + 0.75 * smoothstep(0.03, 0.10, x))));
	dark = max(dark, step(0.02, span) * step(p.y, under) * step(under - 0.026 * span, p.y));
	ink = max(ink, pen(p.x + 0.0015 * sin(p.y * 60.0), 0.0026 * smoothstep(1.455, 1.40, p.y) * smoothstep(1.300, 1.335, p.y)));
	// the belly: a middle line, one on each side, short strokes between the rows
	ink = max(ink, pen(p.x + 0.001 * sin(p.y * 80.0), 0.0019 * smoothstep(1.295, 1.270, p.y) * smoothstep(1.095, 1.140, p.y)));
	float flank = 0.071 - 0.10 * (1.29 - p.y) + 0.0030 * sin(p.y * 105.0);
	float down = smoothstep(1.300, 1.255, p.y) * smoothstep(1.095, 1.150, p.y);
	ink = max(ink, pen(x - flank, 0.0027 * down));
	dark = max(dark, step(0.05, down) * step(flank, x) * step(x, flank + 0.017 * down));
	for (int i = 0; i < 2; i++) {
		float row = (i == 0 ? 1.234 : 1.178) - 0.10 * x + 0.9 * x * x * 6.0;
		ink = max(ink, pen(p.y - row, 0.0021 * smoothstep(0.004, 0.020, x) * (1.0 - smoothstep(0.040, 0.064, x))));
	}
	return vec2(ink, dark);
}

// An ear is three strokes and one dark hollow: the rim (open towards the cheek), the fold inside it, the shell. x = ink, y = shadow.
vec2 ear(vec3 p) {
	vec2 q = vec2(-0.0195 - p.z, p.y - 1.642);          // x to the back of the head, y up, metres
	if (abs(p.x) < 0.055 || dot(q, q) > 0.0016) { return vec2(0.0); }
	q = vec2(q.x * 0.966 + q.y * -0.259, q.x * 0.259 + q.y * 0.966); // it leans back
	float a = atan(q.x, q.y);                            // 0 = top, + = back, down to the lobe
	float r = length(q / vec2(0.0155, 0.0265));
	float d = (r - 1.0) * 0.019;
	float run = smoothstep(-0.9, -0.2, a) * (1.0 - smoothstep(2.5, 3.0, a));
	float ink = pen(d, 0.00085 * run * (0.6 + 0.6 * smoothstep(0.2, 1.4, a)));
	float d2 = (length((q - vec2(-0.0005, 0.0015)) / vec2(0.0112, 0.0190)) - 1.0) * 0.014;
	ink = max(ink, pen(d2, 0.00060 * smoothstep(-0.7, 0.1, a) * (1.0 - smoothstep(1.2, 1.9, a))));
	float shell = length((q - vec2(-0.0020, -0.0035)) / vec2(0.0062, 0.0088)) - 1.0 + 0.35 * step(0.0, q.y + 0.001) * step(q.x, -0.001);
	return vec2(ink, step(shell, 0.0));
}

void fragment() {
	if (fpp_near != 0.0 && ((v_hand > 1.5 && v_hand < 2.5) || (v_hand > 2.5 && fpp_near > 0.0) || (v_hand < 0.5 && length(VERTEX) < abs(fpp_near)))) { discard; }
	int slot = clamp(int(v_slot + 0.5), 0, 47);
	int kind = int(kinds[slot] + 0.5);
	bool skin = kind == 8;
	bool hair = kind == 7;
	bool metal = v_col.b > 0.3 && !skin && !hair;
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) { n = -n; }
	vec3 v = normalize(VIEW);
	vec2 body = torso > 0.5 ? anatomy(v_rest) * drawn : vec2(0.0);
	bool by_ear = false;
	if (head > 0.5 && skin) {
		body = ear(v_rest) * drawn;
		by_ear = abs(v_rest.x) > 0.050 && length(v_rest.zy - vec2(-0.0195, 1.636)) < 0.046;
		if (skin_own.x >= 0.0) { base = skin_own; }
	}
	vec3 key_w = fighter_key.w > 0.5 ? normalize(fighter_key.xyz) : anime_key_dir;
	vec3 l = normalize((VIEW_MATRIX * vec4(key_w, 0.0)).xyz);
	vec3 face_l = normalize(l + vec3(0.0, 0.25, 1.1));
	l = normalize(l * vec3(1.0, 0.7, 0.5) + vec3(-0.15, 0.55, front));
	float nl = skin ? dot(n, face_l) - 0.30 : dot(n, l) - cut - (0.5 - v_col.r) * bias;
	if (chest_at.w > 0.0 && !hair) {
		float behind = (VIEW_MATRIX * vec4(chest_at.xyz, 1.0)).z - VERTEX.z; // metres behind the chest
		nl -= smoothstep(0.12, 0.42, behind) * chest_at.w * (skin ? 0.5 : 1.0);
	}
	float lit = hard(nl) * (1.0 - body.y) * (FRONT_FACING ? 1.0 : 0.0);
	float black = 1.0 - hard(nl + deep);
	float b = lum(base);
	vec3 light_c;
	vec3 shade_c;
	if (skin) {
		light_c = base * skin_lit;
		shade_c = base * skin_dark;
	} else if (hair) {
		light_c = min(base, vec3(0.030, 0.022, 0.034)) + vec3(0.030, 0.020, 0.036);
		shade_c = vec3(0.007, 0.005, 0.010);
		light_c = mix(light_c, base * key_col * 1.15, own_hair);
		shade_c = mix(shade_c, base * vec3(0.34, 0.25, 0.34), own_hair);
		// one ring of light round the skull, cut into points
		float ring = dot(n, normalize(vec3(-0.25, 0.80, 0.52)));
		float tooth = abs(fract(v_obj.x * 34.0 + v_obj.z * 11.0) - 0.5) * 0.10;
		light_c = mix(light_c, mix(vec3(0.20, 0.14, 0.22), min(base * 1.9 + 0.12, vec3(1.0)), own_hair), hard(ring - 0.84 - tooth) * (1.0 - hard(ring - 0.93)));
	} else if (metal) {
		vec3 steel = mix(vec3(b), base, 0.8) * 0.62 + vec3(0.055, 0.045, 0.050);
		light_c = steel * key_col * 1.35;
		shade_c = steel * vec3(0.30, 0.20, 0.27);
		// as metal is drawn: one hard light, a mid ground, and the arena's colour thrown back from below
		vec3 r = reflect(-v, n);
		float up = dot(r, normalize(vec3(-0.35, 0.82, 0.45)));
		light_c = mix(light_c * vec3(0.66, 0.58, 0.64), light_c, hard(up - 0.12));
		light_c = mix(light_c, vec3(1.0, 0.95, 0.88) * 1.1, hard(up - shine));
		shade_c = mix(shade_c, bounce_col * 0.30 + shade_c, hard(-r.y - 0.55));
	} else {
		float worn = clamp(1.0 - b * 6.0, 0.0, 1.0); // black cloth is drawn as dark blue-violet in the light and as ink in the shadow
		light_c = base * mix(1.05, 1.9, worn) * key_col + vec3(0.010, 0.008, 0.016) * worn;
		light_c = mix(light_c, light_c * 1.55 + vec3(0.016, 0.012, 0.024), hard(nl - sheen) * worn); // tight cloth over a muscle takes a second, smaller light
		shade_c = base * mix(vec3(0.42, 0.26, 0.34), vec3(0.30, 0.22, 0.30), worn);
	}
	vec3 c = mix(shade_c, light_c, lit);
	c = mix(c, shade_c * (skin ? 0.55 : 0.18), black * (skin ? 0.7 : 1.0));
	// the rim: from behind on the shadow side, one clean ribbon
	float away = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float side = dot(n, normalize(vec3(l.x > 0.0 ? -0.80 : 0.80, 0.30, -0.45)));
	float rim = hard(away - (metal || hair ? rim_from : 0.66)) * hard(side - 0.45) * (metal || hair || (skin && !by_ear) ? 1.0 : 0.0);
	c = mix(c, vec3(0.016, 0.006, 0.012), body.x);
	if (tg_blood.a > 0.0) { // the same stains as in the look of today: torn edge, threads that run down, spray around it
		float wet = 0.0;
		float dice = fract(sin(dot(floor(v_rest * 46.0), vec3(12.99, 78.23, 37.72))) * 43758.55);
		vec3 spot = fract(v_rest * 46.0) - 0.5 - (fract(vec3(dice * 91.7, dice * 57.3, dice * 23.9)) - 0.5) * 0.5;
		float drop = 0.62 * (dice - 0.55) - length(spot * vec3(1.0, 0.6, 1.0));
		float torn = sin(v_rest.x * 61.0 + sin(v_rest.y * 43.0) * 2.0) * sin(v_rest.y * 37.0 + v_rest.z * 71.0) * 0.30 + sin(v_rest.x * 139.0 + v_rest.z * 97.0) * 0.12;
		for (int i = 0; i < 6; i++) {
			vec3 off = v_rest - tg_wound[i].xyz;
			off.y *= off.y < 0.0 ? 0.42 + 0.5 * abs(sin(v_rest.x * 83.0 + v_rest.z * 59.0)) : 1.15;
			float far = length(off) / max(tg_wound[i].w, 0.0001);
			wet = max(wet, max(step(far, 0.80 + torn), step(far, 1.6) * step(0.0, drop)));
		}
		c = mix(c, tg_blood.rgb * mix(0.42, 1.0, lit), wet);
	}
	c = mix(c, rim_col * (skin ? 0.9 : 1.25), rim * (hair ? 0.35 : 0.9));
	if (hit_flash.a > 1.5) {
		c = vec3(step(0.3, lum(c)));
	} else if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(c);
}
