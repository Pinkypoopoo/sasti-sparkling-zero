// The drawing hand of the arena. Everything here is computed, not painted into pictures, so a line has the same sharp edge from 20 cm and from 200 m.
// All surfaces speak in TONES: 0 ink, 1 deep, 2 shade, 3 main, 4 light, 5 paper. Seven colours in all; changing them repaints the whole arena.
uniform vec3 pal[6] : source_color;
uniform vec3 accent : source_color = vec3(0.80, 0.16, 0.10);
#ifdef LIGHT // a phone looks once, not up to four times along the ground
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
#else
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic; // r coarse, g fine, b streaks, a white; each with an even spread
#endif
// 1 = the softer world: its tones lie closer together, strokes and joints go sooner, so whoever fights in it stands out. 0 = the heavy ink of before.
uniform float hush = 0.0;
uniform float keep_lit = 0.0;       // 1 = what is lit up keeps its full light all the same (the lamps of the Planet of Dark)
uniform float mist = 1.0;       // 0 = clear air
uniform float mist_from = 26.0;
uniform float mist_to = 210.0;

float h11(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
float h21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

// A hard edge that is one pixel wide at any distance.
float cut(float edge, float v) {
	float w = max(fwidth(v), 0.00001) * 0.75;
	return smoothstep(edge - w, edge + w, v);
}
vec3 tone(float t) {
	t = clamp(t, 0.0, 5.0);
	t = mix(t, 2.75, 0.42 * hush * (1.0 - keep_lit * smoothstep(4.2, 4.8, t)));
	int i = int(floor(t));
	return mix(pal[i], pal[min(i + 1, 5)], t - float(i));
}

// Pen strokes along uv.x. `ink` 0..1 = how much of the paper they cover, `step_m` = metres between two at arm's length. Seen from farther away every
// second one thins out and is gone, so the page keeps the same grey instead of flickering.
float hatch(vec2 uv, float ink, float step_m, float dist) {
	float lod = max(log2(max(dist, 0.5) * 0.16), 0.0);
	float period = step_m * exp2(floor(lod));
	float f = fract(lod);
	vec4 n = texture(noise_tex, uv * vec2(0.10, 0.035) / period * 0.05); // the hand shakes as much as the pen is wide, far away too
	float y = uv.y / period + (n.r - 0.5) * 1.3;
	float id = floor(y);
	float odd = mod(id, 2.0);
	float along = texture(noise_tex, vec2(uv.x / period * 0.022 + h11(id) * 7.0, h11(id + 9.0))).g;
	float w = ink * mix(1.0, 1.0 - f, odd) * smoothstep(0.02, 0.45, along * 0.9 + ink * 0.55 - 0.12);
	float d = abs(fract(y) - 0.5) * 2.0;
	float a = fwidth(y) * 2.0;
	return (1.0 - smoothstep(w - a, w + a, d)) * mix(1.0, 0.45 * (1.0 - smoothstep(9.0, 24.0, dist)), hush);
}

// Courses of cut stone: thin joints, many of them worn away, that end before they come too close together. p = metres on the wall, p.y upward.
float joints(vec2 p, vec2 block, float dist) {
	float px = dist * 0.0011;
	float show = (1.0 - smoothstep(block.y * 0.05, block.y * 0.13, px)) * mix(1.0, 0.7 * (1.0 - smoothstep(12.0, 28.0, dist)), hush);
	if (show <= 0.0) { return 0.0; }
	float row = p.y / block.y;
	float r = floor(row);
	float x = p.x / block.x + h11(r) * 3.0;
	float up = fract(row);
	float along = fract(x);
	float lying = (0.5 - abs(up - 0.5)) * block.y;
	float standing = (0.5 - abs(along - 0.5)) * block.x;
	float has_l = step(0.34, h21(vec2(floor(x * 1.7), floor(row + 0.5))));
	float has_s = step(0.42, h21(vec2(floor(x + 0.5) + 0.5, r)));
	float w = max(0.011, px * 0.62);
	return show * max((1.0 - smoothstep(w, w + px, lying)) * has_l, (1.0 - smoothstep(w, w + px, standing)) * has_s);
}

// Air as cut paper: a few flat steps with a torn edge, never a soft fog. Near by it thickens as fast as it always did; a kilometre away it still lets the
// great things through, and it lies low: what is tall stands out of it.
float air(vec3 world, float dist) {
#ifdef LIGHT
	if (dist < mist_from) { return 0.0; } // the air begins there
#endif
	float low = exp(-max(world.y, 0.0) * 0.045);
	float k = 0.62 * smoothstep(mist_from, mist_to, dist) + mix(0.16, 0.38, low) * smoothstep(150.0, 760.0, dist);
	k *= mist * (1.0 + 0.45 * exp(-max(world.y, 0.0) * 0.14));
	float n = texture(noise_tex, vec2(world.x + world.z, world.y * 2.6) * 0.0035).r;
	float s = clamp(k, 0.0, 1.0) * 6.0 + (n - 0.5) * 0.9;
	return clamp((floor(s) + cut(0.5, fract(s))) / 6.0, 0.0, 1.0);
}

// The light of a blast: it repaints what stands near it in its own two colours, with a hard, torn border. Drawn light, no falloff.
uniform int lamps = 0;
uniform vec4 lamp[4];                    // place, reach (m)
uniform vec3 lamp_core[4] : source_color;
uniform vec3 lamp_edge[4] : source_color;

float lamp_near(vec3 w, vec3 n, out int which) {
	float most = 0.0;
	which = 0;
	for (int i = 0; i < lamps; i++) {
		vec3 to = lamp[i].xyz - w;
		float d = length(to) + 0.001;
		float k = (1.0 - d / max(lamp[i].w, 0.01)) * (0.62 + 0.38 * dot(n, to / d));
		if (k > most) { most = k; which = i; }
	}
	return most;
}
// t = the tone the thing would have without it; ink stays ink.
vec3 lamplit(vec3 base, float t, float k, vec3 core, vec3 edge) {
	float v = clamp(t, 0.0, 5.0) / 5.0;
	vec3 outer = edge * mix(0.10, 1.05, v);
	vec3 inner = mix(edge * 0.35, core, smoothstep(0.15, 0.75, v));
	vec3 far = mix(base, outer, smoothstep(0.42, 0.62, v)); // at the border only the pale side of things catches it
	return mix(base, mix(far, inner, cut(0.44, k)), cut(0.12, k));
}
