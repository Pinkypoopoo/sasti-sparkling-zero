shader_type spatial;
// TARGET tier only (target_look.gd). The way of a dash, drawn over the whole picture: strokes that stand in the air along the real direction, so they rush
// past the lens on the way forward, are pulled inward on the way back, sweep across on the way to a side, and everything between comes by itself.
// Every pixel's line of sight is split into the angle round the direction (which stroke) and the place along it (where on the stroke).
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 way = vec3(0.0, 0.0, -1.0);  // direction of the dash in the camera's axes
uniform float run = 0.0;                  // metres covered so far
uniform float amount = 0.0;               // 1 while it lasts, down to 0 after it
uniform vec4 who = vec4(0.5, 0.5, 0.1, 0.25); // the fighter on the screen: middle, half width, half height
uniform float seed = 0.0;
uniform vec3 hot : source_color = vec3(1.0, 0.30, 0.05);
uniform vec3 white : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 ink : source_color = vec3(0.012, 0.008, 0.012);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float h2(vec2 p) {
	return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453);
}

// One layer of strokes. slots: how many round the whole circle, thick: share of a slot. Returns colour + 1 where a stroke is.
vec4 strokes(float phi, float cot_t, float sin_t, vec3 ray, float scene_z, bool near_him, float slots, float thick, float pitch, float share, float layer) {
	float at = phi / TAU * slots;
	float best = 0.0;
	vec3 col = vec3(0.0);
	for (float o = -1.0; o < 1.5; o += 1.0) {
		float k = floor(at) + o;
		float id = mod(k, slots) + layer * 100.0;
		float rho = mix(1.4, 5.5, h2(vec2(id, 1.0)));
		float s = rho * cot_t + run;
		float cell = floor(s / pitch + h2(vec2(id, 2.0)));
		float f = fract(s / pitch + h2(vec2(id, 2.0)));
		float r = h2(vec2(id, cell));
		float r2 = h2(vec2(id + 0.5, cell));
		if (r > share) { continue; }
		float len = mix(0.45, 0.95, r2);
		if (f > len) { continue; }
		float t = f / len;                                       // 0 the front tip, 1 the tail
		float w = thick * mix(0.35, 1.0, h2(vec2(cell, id))) * min(1.0, t * 5.0) * pow(1.0 - t, 0.45);
		w *= 0.95 + 0.05 * sin(s * 2.1 + id);
		w *= 1.0 - 0.45 * step(0.80, h2(vec2(floor(s * 1.7), id))) * step(0.35, t); // torn toward the tail
		w *= amount;
		float off = abs(at - (k + 0.5 + (h2(vec2(id, 3.0)) - 0.5) * 0.6));
		float far = rho / max(sin_t, 0.03);
		if (off > w * 0.5 || abs(cot_t) > mix(1.6, 3.4, r2) || far * -ray.z > scene_z) { continue; }
		if (near_him && far < 6.5) { continue; }                  // he stays free
		if (far < best || best == 0.0) {
			best = far;
			float c = h2(vec2(cell + 7.0, id));
			col = layer > 0.5 ? (c > 0.35 ? white : ink) : (c > 0.62 ? hot : (c > 0.42 ? white : ink));
			if (layer < 0.5 && off > w * 0.36 && c > 0.42) { col = ink; } // an ink edge round the bright ones
		}
	}
	return vec4(col, step(0.0001, best));
}

void fragment() {
	if (amount <= 0.001) {
		discard;
	}
	vec2 ndc = SCREEN_UV * 2.0 - 1.0;
	vec4 p = INV_PROJECTION_MATRIX * vec4(ndc, 0.5, 1.0);
	vec3 ray = normalize(p.xyz / p.w);
	ray *= -sign(ray.z);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(ndc, max(d, 0.0000001), 1.0);
	float scene_z = -sp.z / sp.w;
	vec3 dir = normalize(way);
	vec3 up = abs(dir.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 a = normalize(cross(dir, up));
	vec3 b = cross(a, dir);
	float cos_t = dot(ray, dir);
	float sin_t = sqrt(max(1.0 - cos_t * cos_t, 0.0001));
	float cot_t = cos_t / sin_t;
	float phi = atan(dot(ray, a), dot(ray, b)) + PI;
	vec2 him = (SCREEN_UV - who.xy) / who.zw;
	bool near_him = dot(him, him) < 1.0;
	vec4 c = strokes(phi, cot_t, sin_t, ray, scene_z, near_him, 36.0, 1.0, 15.0, 0.74, 0.0);
	vec4 thin = strokes(phi, cot_t, sin_t, ray, scene_z, near_him, 190.0, 0.34, 24.0, 0.40, 1.0);
	if (c.a < 0.5) {
		c = thin;
	}
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
	ALPHA = 1.0;
}
