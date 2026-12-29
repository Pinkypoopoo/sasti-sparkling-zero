shader_type spatial;
// Birds (bird_mesh.gd). The wing beats in two joints: the arm swings from the shoulder, the hand comes after it from the wrist and folds in on the way up, as a real
// one does; the free fingers bend with the air. INSTANCE_CUSTOM: x = phase of the beat, y = how hard it beats (0 = it glides), z = 1 spread .. 0 drawn in, w = bank.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://world_lab/ink.gdshaderinc"
uniform vec3 moon_way = vec3(-0.3, 0.45, -0.85);
uniform vec3 disc_way = vec3(-0.25, 0.292, -0.923); // where the great moon stands in the picture
uniform float arm_swing = 0.62;
uniform float hand_swing = 0.55;
uniform vec3 shoulder = vec3(0.045, 0.055, 0.075);
varying vec3 v_w;
varying vec3 v_n;
varying float v_out;

vec2 turned(vec2 p, float a) { return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)); }

void vertex() {
	float s = UV2.x;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (abs(s) > 0.5) {
		float ph = INSTANCE_CUSTOM.x;
		float hard = INSTANCE_CUSTOM.y;
		float open = INSTANCE_CUSTOM.z;
		vec3 q = vec3((v.x - shoulder.x * s) * s, v.y - shoulder.y, v.z - shoulder.z); // seen as if every wing were the right one
		vec3 m = vec3(n.x * s, n.yz);
		float rise = max(cos(ph), 0.0) * hard;                    // it goes up now
		float a = 0.10 + hard * arm_swing * sin(ph);
		float b = -0.10 * (1.0 - hard) + hard * hand_swing * sin(ph - 1.05) - rise * 0.30; // the hand, seen from the arm
		float back = rise * 0.42 + (1.0 - open) * 1.15;           // the hand folds back
		float wr = UV2.y;
		if (q.x > wr) {
			vec3 h = q - vec3(wr, 0.0, 0.0);
			float free = clamp(h.x / 0.4, 0.0, 1.0);
			h.y += free * free * (0.05 - 0.09 * hard * cos(ph)) ;   // fingers bend up when they press down
			h.xz = turned(h.xz, -back);
			m.xz = turned(m.xz, -back);
			h.xy = turned(h.xy, b);
			m.xy = turned(m.xy, b);
			q = h + vec3(wr, 0.0, 0.0);
		}
		q.xz = turned(q.xz, -(1.0 - open) * 0.7 - rise * 0.10);
		q.x *= mix(0.45, 1.0, open);
		q.xy = turned(q.xy, a);
		m.xy = turned(m.xy, a);
		v = vec3(q.x * s + shoulder.x * s, q.y + shoulder.y, q.z + shoulder.z);
		n = vec3(m.x * s, m.yz);
	} else if (INSTANCE_CUSTOM.z > 0.5) {
		v.y -= INSTANCE_CUSTOM.y * 0.10 * sin(INSTANCE_CUSTOM.x) * 0.35; // the body answers the beat
	}
	VERTEX = v;
	v_out = COLOR.b;
	v_w = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	v_n = mat3(MODEL_MATRIX) * n;
}

void fragment() {
	float d = length(VERTEX);
	vec3 n = normalize(v_n);
	vec3 see = normalize((INV_VIEW_MATRIX * vec4(-normalize(VERTEX), 0.0)).xyz);
	if (dot(n, see) < 0.0) { n = -n; }
	float base = COLOR.r * 5.0;
	float pale = step(2.5, base);
	float nl = dot(n, normalize(moon_way));
	float t = base;
	// a white bird has a lit side and a cool one; through its spread feathers the moon still shines
	float lit = cut(0.08, nl);
	float through = COLOR.g * cut(0.25, -nl) * 0.75;
	t = mix(t, mix(base * 0.74, base, max(lit, through)), pale);
	// a black one shines on its back
	t += (1.0 - pale) * cut(0.62, nl) * 1.5 * step(base, 1.2);
	// the pen: shaft and edge of each feather, as long as they are wider than a pixel
	float fine = 1.0 - smoothstep(0.10, 0.45, fwidth(UV.x));
	float shaft = (1.0 - cut(0.07, abs(UV.x))) * step(UV.y, 0.93);
	float rim = cut(0.84, abs(UV.x)) + cut(0.955, UV.y);
	float barbs = (1.0 - cut(0.16, abs(fract((UV.y * 9.0 - abs(UV.x) * 1.4)) - 0.5) * 2.0)) * step(0.35, fract(UV.y * 3.7 + base));
	float pen = COLOR.g * fine * max(max(shaft, rim) , barbs * 0.45);
	t = mix(t, mix(1.9, 1.2, pale), clamp(pen, 0.0, 1.0));
	// before the great moon every bird is a black shape
	t = mix(t, t * 0.22, cut(0.962, dot(-see, normalize(disc_way))) * smoothstep(12.0, 30.0, d));
	float a = air(v_w, d);
	ALBEDO = tone(mix(t, 3.6, a * 0.55));
}
