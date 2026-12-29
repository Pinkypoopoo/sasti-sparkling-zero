shader_type spatial;
// The drowned part of the nave. A dark sheet that mirrors what stands over it in broken upright strokes, pale pen lines for the ripples, a drawn line of
// foam where it meets stone or shore, rings from feet and blows. Mirror: the picture itself (screen), marched along the reflected ray.
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_opaque;
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float mirror = 1.0;     // slider: 0 = only a flat tone, 1 = all steps
uniform float ripples = 1.0;
uniform vec4 holes[6];           // craters that the ground water has not filled yet: centre, reach, how high it stands by now (m)
uniform vec3 moon_way = vec3(-0.3, 0.45, -0.85);
varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float metres(vec2 uv, vec2 lin) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	return d <= 0.0000001 ? 99999.0 : lin.y / (d + lin.x);
}

void fragment() {
	float d = length(VERTEX);
	vec2 p = v_w.xz;
	bool pool = v_w.y < -0.0315; // the water of one crater on its way up, a small sheet of its own; the big sheet has a hole there as long
	bool inside = false;
	for (int i = 0; i < 6; i++) {
		inside = inside || (holes[i].z > 0.0 && distance(p, holes[i].xy) < holes[i].z);
	}
	if (inside != pool || (pool && height_at(p) > v_w.y)) { discard; }
	vec2 lin = vec2(PROJECTION_MATRIX[2][2], PROJECTION_MATRIX[3][2]);
	float t = clock;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(v_w - cam);
	float flat_k = clamp(1.0 - abs(ray.y), 0.0, 1.0);
	// the surface in bands across the line of sight: a reflection drawn with a flat brush
	vec4 n1 = texture(noise_tex, p * vec2(0.030, 0.085) + vec2(t * 0.010, t * 0.016));
	vec4 n2 = texture(noise_tex, p * vec2(0.11, 0.30) - vec2(t * 0.021, t * 0.010));
	vec3 hit = pushed(p);
	float stir = clamp(length(hit.xy) + hit.z, 0.0, 1.0);
	vec3 nrm = normalize(vec3((n1.r - 0.5) * 0.10 + (n2.r - 0.5) * 0.05 + hit.x * 0.25, 1.0, (n1.g - 0.5) * 0.05 + hit.y * 0.25));
	vec3 dir = reflect(ray, nrm);
	dir.y = abs(dir.y) + 0.004;
	vec3 col = tone(mix(1.1, 3.1, smoothstep(0.0, 0.30, 0.34 - dir.y)));
	float edge_far = 0.0;
	if (mirror > 0.0) {
		vec3 at = VERTEX;
		vec3 go = (VIEW_MATRIX * vec4(dir, 0.0)).xyz;
		float reach = 0.35;
		vec2 last = SCREEN_UV;
		float ok = 0.0;
		int steps = int(mix(10.0, 34.0, mirror));
		for (int i = 0; i < steps; i++) {
			at += go * reach;
			reach *= mix(1.45, 1.20, mirror);
			float want = -at.z;
			if (want <= 0.0) { break; }
			vec2 su = (vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * at.xy + vec2(PROJECTION_MATRIX[2][0], PROJECTION_MATRIX[2][1]) * at.z) / want * 0.5 + 0.5;
			if (su.x < 0.0 || su.x > 1.0 || su.y > 1.0 || su.y < 0.0) { break; }
			last = su;
			ok = 1.0;
			float have = metres(su, lin);
			if (have < want && want - have < reach * 1.7) { break; }
		}
		vec2 rim = smoothstep(vec2(0.0), vec2(0.06), last) * smoothstep(vec2(0.0), vec2(0.04), 1.0 - last);
		vec3 seen = textureLod(screen_tex, last, 0.0).rgb;
		float k = ok * rim.x * mix(0.35, 0.86, flat_k * flat_k);
		col = mix(col, mix(seen * vec3(0.70, 0.88, 0.86), pal[1], 0.16), k);
	}
	// what lies under it shows only right before one's feet
	float depth_here = metres(SCREEN_UV, lin) + VERTEX.z; // metres of water along the ray
	float under = 1.0 - smoothstep(0.0, 0.9, depth_here * max(-ray.y, 0.08));
	col = mix(col, pal[1], 0.35 * under);
	// pale strokes lying on the water, longer and closer with distance; they fade in pairs like the hatching
	float lines = hatch(vec2(p.x * 0.6 + n1.r * 1.5, p.y + sin(p.x * 0.35 + t * 1.3) * 0.10 + n1.g * 0.8), 0.10 * ripples * cut(0.66, n1.b * 0.55 + n2.r * 0.45), 0.30, d * 0.6);
	col = mix(col, tone(4.2), lines * 0.9);
	// the road of light under the great moon
	vec3 half_way = normalize(normalize(moon_way) - ray);
	float road = pow(max(half_way.y, 0.0), 260.0);
	float glint = cut(1.0 - road * 0.62, n2.r * 0.55 + n1.b * 0.45);
	col = mix(col, tone(4.9), glint);
	// foam: two drawn lines that walk in and out along everything that stands in the water
	float gap = depth_here * max(-ray.y, 0.10);
	float walk = 0.028 + 0.016 * sin(t * 1.5 + p.x * 0.8 + p.y * 0.6) + (n2.r - 0.5) * 0.04;
	float steep = (abs(dFdx(gap)) + abs(dFdy(gap))) / max(length(dFdx(p)) + length(dFdy(p)), 0.0001);
	float line_in = step(gap / max(steep, 0.0005), 0.55); // on flat land the foam stays a line at the shore, not a white sheet
	// a reed is too thin to carry foam: only where the thing goes on to the side as well
	vec2 aside = vec2(max(0.12 / max(d, 0.5) * PROJECTION_MATRIX[0][0] * 0.5, 1.6 / VIEWPORT_SIZE.x), 0.0);
	float thin = step(0.30, metres(SCREEN_UV + aside, lin) + VERTEX.z - depth_here) + step(0.30, metres(SCREEN_UV - aside, lin) + VERTEX.z - depth_here);
	line_in *= step(thin, 0.5);
	float foam = line_in * (1.0 - cut(walk, gap)) + line_in * (1.0 - cut(0.018, abs(gap - walk * 2.6))) * step(0.45, n2.g);
	col = mix(col, tone(4.7), clamp(foam, 0.0, 1.0) * step(gap, 0.6));
	// rings: from every foot in the water, and one big one from every blow
	for (int i = 0; i < 4; i++) {
		if (feet[i].w > 0.0 && feet[i].y < 0.6) {
			float r = length((p - feet[i].xz) * vec2(1.0, 1.0)) + (n2.r - 0.5) * 0.12;
			for (int k = 0; k < 3; k++) {
				float age = fract(t * 0.55 + float(k) / 3.0);
				float ring = 0.35 + age * 1.9;
				float wide = 0.035 * (1.0 - age) + 0.004;
				col = mix(col, tone(4.6), (1.0 - cut(wide, abs(r - ring))) * step(age * 0.8, n2.g + 0.25));
			}
		}
	}
	for (int i = 0; i < 10; i++) {
		vec4 h = blow_how[i];
		if (h.z > 0.0 && h.x < 2.2 && h.w < 0.5) {
			float r = length(p - blow_line[i].xy) + (n1.r - 0.5) * 0.7;
			for (int k = 0; k < 3; k++) {
				float ring = max(h.x - float(k) * 0.16, 0.0) * 14.0;
				float wide = 0.16 * h.z * max(0.0, 1.0 - h.x / 2.2) * (1.0 - 0.25 * float(k));
				col = mix(col, tone(4.8), (1.0 - cut(wide, abs(r - ring))) * step(0.01, ring) * step(r, h.y * 1.6) * step(0.25, n2.g));
			}
		}
	}
	float a = air(v_w, d);
	col = mix(col, tone(3.9), a * mix(0.45, 1.0, smoothstep(120.0, 420.0, d)));
	ALBEDO = col;
	stir = 0.0;
	edge_far = 0.0;
}
