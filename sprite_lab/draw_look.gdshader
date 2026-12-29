shader_type canvas_item;
// Turns the photograph of the hidden 3D body into a drawing: few flat tones, brush-shaped edges, uneven ink. Runs once per drawing, not once per frame.
render_mode unshaded, blend_disabled;

uniform vec2 px;                    // one pixel of the photograph
uniform float scale = 1.0;          // pixels of ink per unit: grows with the size of the fighter on the picture
uniform float seed = 0.0;           // another number for every drawing: the line lives
uniform float brush = 3.0;          // radius of the flat brush shapes, 0 = off
uniform float ink = 1.0;            // thickness of the outline
uniform float inner = 1.0;          // strength of the lines inside
uniform float boil = 0.7;           // how far a line wanders
uniform float tones = 0.75;         // 0 = the colours as they are, 1 = three flat tones
uniform vec3 ink_col : source_color = vec3(0.035, 0.008, 0.02);
// A blow bends the drawing: xy = where it lands (0..1), z = strength 0..1, w = radius.
uniform vec4 hit = vec4(0.5, 0.5, 0.0, 0.1);
uniform vec2 hit_push = vec2(1.0, 0.0);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 bend(vec2 uv) {
	if (hit.z <= 0.0) { return uv; }
	vec2 d = uv - hit.xy;
	float along = dot(d, hit_push);
	float across = dot(d, vec2(-hit_push.y, hit_push.x));
	float k = exp(-(along * along * 0.55 + across * across * 1.5) / (hit.w * hit.w));
	// what is struck is carried along with the fist; what lies beside it is pressed flat and spreads
	return uv - hit_push * hit.w * hit.z * 0.95 * k - vec2(-hit_push.y, hit_push.x) * across * hit.z * 0.45 * k;
}

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// Four quarters of a square; the calmest one gives the colour. Small scratches melt into flat shapes, borders stay sharp.
vec4 flat_brush(sampler2D tex, vec2 uv, float r) {
	vec3 best = vec3(0.0);
	float least = 1e9;
	for (int q = 0; q < 4; q++) {
		vec2 s = vec2(q % 2 == 0 ? -1.0 : 1.0, q < 2 ? -1.0 : 1.0);
		vec3 sum = vec3(0.0);
		float sq = 0.0;
		float n = 0.0;
		for (int y = 0; y < 4; y++) {
			for (int x = 0; x < 4; x++) {
				vec4 c = textureLod(tex, uv + vec2(float(x), float(y)) * s * r / 3.0 * px, 0.0);
				if (c.a < 0.5) { continue; }
				sum += c.rgb;
				sq += lum(c.rgb) * lum(c.rgb);
				n += 1.0;
			}
		}
		if (n < 1.0) { continue; }
		vec3 m = sum / n;
		float v = sq / n - lum(m) * lum(m) + (n < 9.0 ? 0.05 : 0.0);
		if (v < least) { least = v; best = m; }
	}
	return vec4(best, least < 1e8 ? 1.0 : 0.0);
}

void fragment() {
	vec2 at = UV / px / max(scale, 0.001);
	vec2 wander = vec2(noise(at * 0.055 + seed * 7.1), noise(at * 0.055 + 31.0 + seed * 3.7)) - 0.5;
	vec2 uv = bend(UV + wander * boil * 2.4 * scale * px);
	float a = textureLod(TEXTURE, uv, 0.0).a;

	// --- outline: thick below and where the noise presses the pen, thin toward the light
	float press = noise(at * 0.03 + 11.0 + seed * 1.3);
	float near = 0.0;
	for (int i = 0; i < 16; i++) {
		float w = float(i) * 0.39269908;
		vec2 dir = vec2(cos(w), sin(w));
		float wide = ink * scale * mix(0.7, 3.6, press * press) * (0.75 + 0.55 * clamp(-dir.y * 0.8 + dir.x * 0.4, -0.6, 1.0));
		near = max(near, textureLod(TEXTURE, uv + dir * wide * px, 0.0).a);
		near = max(near, textureLod(TEXTURE, uv + dir * wide * 0.5 * px, 0.0).a);
	}
	if (a < 0.5) {
		COLOR = vec4(ink_col, step(0.5, near));
	} else {
		vec3 raw = textureLod(TEXTURE, uv, 0.0).rgb;
		vec3 c = brush > 0.0 ? flat_brush(TEXTURE, uv, brush * scale).rgb : raw;
		float l = lum(c);
		// three tones with a hard, slightly wandering border
		float shake = (noise(at * 0.09 + seed) - 0.5) * 0.035;
		float lv = l + shake;
		float want = lv < 0.115 ? 0.03 : (lv < 0.30 ? 0.21 : (lv < 0.56 ? 0.46 : 0.76));
		vec3 tone = c * (want / max(l, 0.02));
		tone = mix(vec3(lum(tone)), tone, 1.12);
		c = mix(c, clamp(tone, 0.0, 1.0), tones);
		// --- lines inside: where a dark valley or a hard step runs through the drawing
		float w2 = scale * mix(0.8, 1.9, press);
		float ring = 0.0;
		float hole = 0.0;
		for (int i = 0; i < 8; i++) {
			float w = float(i) * 0.78539816;
			vec4 s = textureLod(TEXTURE, uv + vec2(cos(w), sin(w)) * w2 * 2.2 * px, 0.0);
			ring += lum(s.rgb) * s.a;
			hole += s.a;
		}
		ring /= max(hole, 1.0);
		float line = smoothstep(0.07, 0.13, ring - lum(raw));
		c = mix(c, ink_col, line * inner);
		COLOR = vec4(c, 1.0);
	}
}
