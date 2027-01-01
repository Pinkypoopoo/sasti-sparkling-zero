shader_type spatial;
// Forged metal, bone and leather. What the metal mirrors is painted on a ball (steel_ball.png, made by tools/studio/steel.py); scratches, pits and hammer marks bend it.
// COLOR: r open to the light, g worn edge, b how pale, a what it is (0 iron, 0.25 blade, 0.5 its ground edge, 0.75 leather, 1 bone)
render_mode unshaded, cull_back;
uniform sampler2D ball : filter_linear_mipmap, repeat_disable;
uniform sampler2D marks : filter_linear_mipmap_anisotropic, repeat_enable; // rg slope, b wear, a scratch
uniform vec3 key_dir = vec3(-0.45, 0.72, 0.53);
uniform vec3 back_dir = vec3(0.55, 0.45, -0.7);
uniform vec3 rim_col : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 worn_col : source_color = vec3(0.80, 0.80, 0.79);
uniform vec3 bone_col : source_color = vec3(0.40, 0.385, 0.37);
uniform float bright = 0.72;
uniform float dents = 1.0;
uniform float rim = 1.0;
uniform float grain = 0.5;
uniform float own_eyes = 0.0;
varying vec3 wn;
varying vec3 wp;

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (own_eyes > 0.5 && distance(CAMERA_POSITION_WORLD, wp) < 0.32) {
		discard;
	}
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float open = COLOR.r;
	float pale = COLOR.b;
	int kind = int(COLOR.a * 4.0 + 0.5);
	vec4 m = texture(marks, UV * 0.9, 0.7);
	vec3 t = normalize(cross(abs(n.y) > 0.92 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0), n));
	vec2 b = (m.rg * 2.0 - 1.0) * dents * (kind == 0 ? 0.60 : (kind < 3 ? 0.22 : 0.40));
	vec3 nb = normalize(n + t * b.x + cross(n, t) * b.y);
	// the ball is looked at from the lens, level with the ground
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), v) + vec3(1e-5, 0.0, 0.0));
	vec3 up = cross(v, right);
	vec2 at = vec2(dot(nb, right), -dot(nb, up)) * 0.485 + 0.5;
	vec3 mirror = textureLod(ball, at, kind == 0 ? 1.0 : (kind < 3 ? 1.5 : 5.0)).rgb;
	mirror *= mirror * 1.15 + 0.12; // the picture is kept for the eye; black stays black
	float lit = dot(n, normalize(key_dir)) * 0.5 + 0.5;
	float worn = COLOR.g * (0.55 + 0.9 * m.b);
	vec3 col;
	if (kind == 0) { // worn iron: dull and rough on the flats, polished only where it is rubbed, at rims, keels and scratches
		// drawn steel: black, blue grey and a hard white streak with a grey border, as in the drawing; battle marks only where it is rubbed
		float sheen = dot(textureLod(ball, at, 3.2).rgb, vec3(0.333));
		float soft = max(fwidth(sheen), 0.012);
		float tone = sheen * (0.55 + 0.75 * lit) + (m.b - 0.5) * 0.05;
		col = mix(vec3(0.010, 0.011, 0.015), vec3(0.045, 0.050, 0.063), smoothstep(0.22 - soft, 0.22 + soft, tone));
		col = mix(col, vec3(0.125, 0.136, 0.160), smoothstep(0.36 - soft, 0.36 + soft, tone));
		col = mix(col, vec3(0.34, 0.37, 0.42), smoothstep(0.50 - soft, 0.50 + soft, tone));
		col = mix(col, vec3(0.90, 0.93, 0.97), smoothstep(0.58 - soft, 0.58 + soft, tone));
		col *= mix(0.25, 1.0, open) * (bright + 0.28);
		col += worn_col * m.a * smoothstep(0.40, 0.80, lit) * 0.22 * open;
		float e = smoothstep(0.50, 0.66, worn) * smoothstep(0.22, 0.66, lit) * open;
		col = mix(col, worn_col * mix(0.30, 0.95, smoothstep(0.50, 0.82, lit)), e * 0.85);
		col = mix(col, bone_col * 0.35 * (0.3 + lit), pale * 0.35);
	} else if (kind < 3) { // the blade: pale worn steel, black streaks of old forge skin along it, a bright ground edge
		float streak = texture(marks, vec2(UV.x * 1.1, UV.y * 0.055)).b;
		float skin_ = smoothstep(0.44, 0.62, streak + (m.b - 0.5) * 0.16 + (kind == 2 ? -0.40 : 0.02));
		vec3 bare = mirror * 1.1 + vec3(0.215, 0.215, 0.212) * (0.15 + 1.0 * lit);
		col = mix(bare, mirror * 0.8 + 0.012, skin_ * 0.88) * mix(0.35, 1.0, open);
		col += m.a * 0.16 * lit;
		col = mix(col, vec3(0.93, 0.94, 0.95), smoothstep(0.62, 0.95, worn) * smoothstep(0.35, 0.75, lit) * 0.75);
	} else if (kind == 3) {
		col = mix(vec3(0.012, 0.011, 0.012), vec3(0.085, 0.080, 0.078), smoothstep(0.30, 0.85, lit * open + b.y * 0.3)) + mirror * 0.10 * open;
	} else {
		float soft = dot(normalize(n + nb * 0.6), normalize(key_dir)) * 0.5 + 0.5;
		float tone = soft * mix(0.10, 1.0, open * open) + (m.b - 0.5) * 0.14;
		col = bone_col * mix(0.05, 0.30, smoothstep(0.12, 0.45, tone));
		col = mix(col, bone_col * 0.95, smoothstep(0.42, 0.80, tone));
		col += mirror * 0.45 * open * open;
		col = mix(col, vec3(0.86, 0.85, 0.83), smoothstep(0.34, 0.60, worn) * smoothstep(0.50, 0.74, lit) * 0.8 * open);
	}
	float side = 1.0 - max(dot(n, v), 0.0);
	float edge_light = pow(side, 2.6) * (0.20 + 0.80 * max(dot(n, normalize(back_dir)), 0.0)) * mix(0.5, 1.0, open);
	float w = max(fwidth(edge_light), 0.03);
	col = mix(col, rim_col, smoothstep(0.50 - w, 0.50 + w, edge_light * rim) * 0.80);
	float speck = fract(sin(dot(floor(FRAGCOORD.xy * 0.75), vec2(12.9898, 78.233)) + floor(TIME * 12.0)) * 43758.5453) - 0.5;
	ALBEDO = col * (1.0 + speck * 0.12 * grain);
}
