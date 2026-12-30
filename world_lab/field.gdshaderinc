// The meadow: what grows where (field_tex), the wind, and what the fight does to it. Ground, grass, plants, water and animals all read this one file, so
// a gust or a blow crosses all of them together.
uniform sampler2D field_tex : repeat_disable, filter_linear; // the whole country: r height (m), g how high grass grows 0..1.4, b old paving 0..1, a red flowers 0..1
uniform sampler2D scar_tex : repeat_disable, filter_linear;  // the damage round the lens: r ground raised or sunk (m), g cut grass, b torn earth, a paving gone; stays until the round ends
uniform float field_m = 1024.0;
uniform float scar_m = 192.0;
uniform vec2 scar_at = vec2(0.0);
uniform int blows = 10;       // how many of the ten are still felt
uniform int walkers = 4;
uniform vec4 blow_line[10];   // from.xz, to.xz of everything that pushed the air lately (a blow is a point, a dash a line)
uniform vec4 blow_how[10];    // age s, reach m, strength, 0 = outward ring / 1 = wake along the line
uniform vec4 feet[4];         // who stands where: world position, w = reach (0 = nobody)
uniform float wind = 1.0;
uniform vec2 wind_way = vec2(0.80, 0.60);
uniform float clock = 0.0;    // seconds, set by world.gd (so a freeze freezes the grass as well)

vec4 scars(vec2 p) {
	vec2 u = (p - scar_at) / scar_m;
	return max(abs(u.x), abs(u.y)) < 0.497 ? textureLod(scar_tex, u + 0.5, 0.0) : vec4(0.0);
}
vec4 land(vec2 p, vec4 scar) { // the land as it is now
	vec4 f = textureLod(field_tex, p / field_m + 0.5, 0.0);
	f.r += scar.r;
	f.b *= 1.0 - scar.a;
	return f;
}
const float EDGE = 480.0;        // m from the middle: there the country ends (map.gd RADIUS) and the sea falls into the abyss
// Everything beyond the edge is bent down: x = how far the fall stands out from the rock (m), and how deep a point has fallen is in w.
vec4 over_edge(vec3 w, float out_m) {
	float x = length(w.xz) - EDGE;
	if (x <= 0.0) { return vec4(w, 0.0); }
	float fall = min(x * x / (x + 2.5), 300.0);
	return vec4(normalize(w.xz) * (EDGE + out_m * (1.0 - exp(-x / (out_m * 1.6)))), w.y - fall, fall).xzyw;
}
float height_at(vec2 p) { return textureLod(field_tex, p / field_m + 0.5, 0.0).r + scars(p).r; }

// 0..1, long fronts that run over the field.
float gust(vec2 p) {
	vec2 along = vec2(dot(p, wind_way), dot(p, vec2(-wind_way.y, wind_way.x)));
	float a = textureLod(noise_tex, vec2(along.x * 0.0085 - clock * 0.060, along.y * 0.0030 + clock * 0.004), 0.0).r;
	float b = textureLod(noise_tex, vec2(along.x * 0.021 - clock * 0.125, along.y * 0.0075), 0.0).r;
	return smoothstep(0.52, 0.95, a * 0.68 + b * 0.32);
}

// Where the fight pushes a point of the field: xz = way and how far, z = how flat it is pressed (0..1).
vec3 pushed(vec2 p) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < blows; i++) {
		vec4 h = blow_how[i];
		if (h.z > 0.0 && h.x < 2.6) {
			vec2 a = blow_line[i].xy;
			vec2 ab = blow_line[i].zw - a;
			float len = dot(ab, ab);
			float t = len > 0.01 ? clamp(dot(p - a, ab) / len, 0.0, 1.0) : 0.0;
			vec2 off = p - (a + ab * t);
			float d = length(off) + 0.001;
			vec2 out_way = off / d;
			if (h.w < 0.5) { // a ring that runs outward, whips the blades down and lets them swing back twice
				float front = h.x * 26.0;
				float since = h.x - d / 26.0;
				float k = h.z * (1.0 - smoothstep(h.y * 0.45, h.y, d));
				float swing = since < 0.0 ? 0.0 : exp(-since * 2.6) * cos(since * 9.0) * smoothstep(0.0, 0.05, since);
				sum.xy += out_way * swing * k * 1.5;
				sum.z += max(swing, 0.0) * k * 0.8 + (1.0 - smoothstep(0.0, h.y * 0.22, d)) * exp(-h.x * 0.9) * h.z;
				front = 0.0;
			} else { // the wake: pressed along the line, thrown to both sides, then up again
				float since = h.x + (1.0 - t) * -0.06;
				float k = h.z * (1.0 - smoothstep(h.y * 0.25, h.y, d));
				float swing = since < 0.0 ? 0.0 : exp(-since * 2.2) * cos(since * 7.5);
				sum.xy += (normalize(ab + 0.0001) * 0.95 + out_way * 0.75) * swing * k;
				sum.z += max(swing, 0.0) * k * 0.55;
			}
		}
	}
	for (int i = 0; i < walkers; i++) {
		if (feet[i].w > 0.0) {
			vec2 off = p - feet[i].xz;
			float d = length(off) + 0.001;
			float k = (1.0 - smoothstep(feet[i].w * 0.35, feet[i].w, d)) * (1.0 - smoothstep(0.4, 1.4, feet[i].y));
			sum.xy += off / d * k * 0.9;
			sum.z += k * 0.55;
		}
	}
	sum.z = clamp(sum.z, 0.0, 1.0);
	return sum;
}

// The big flat shapes of the meadow, the same for the ground and for every blade that stands on it: 2 shade, 3 main, 3.6 light
float meadow(vec2 p) {
	float a = textureLod(noise_tex, p * 0.0125 + 0.2, 0.0).r;
	float b = textureLod(noise_tex, p * 0.055, 0.0).g;
	float n = a * 0.72 + b * 0.28;
	return n > 0.66 ? 3.45 : (n > 0.34 ? 2.95 : 2.15);
}
