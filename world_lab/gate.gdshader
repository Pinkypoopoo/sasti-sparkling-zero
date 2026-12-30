shader_type spatial;
// What stands in the ring: another world, looked at through a window. No second camera: its sky, its sun and its city are worked out from the way one looks,
// in its own colours. Toward the stone it tears into ink.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D city : repeat_enable, filter_linear_mipmap;
uniform sampler2D city_back : repeat_enable, filter_linear_mipmap;
uniform vec3 pal2[6];
uniform vec3 disc_way = vec3(0.0, 0.3, -0.95);
uniform float disc = 0.12;
uniform int kind = 1;            // whose disc: 0 a moon, 1 the ringed sun, 2 the eclipse
uniform vec2 air_way = vec2(3.55, 2.75);
uniform float turn = 0.0;
uniform float hush = 0.0;         // as in ink.gdshaderinc; its rim stays hard
uniform vec3 mid = vec3(0.0);     // of the ring, in the world
uniform float clock = 0.0;
varying vec3 v_w;

vec3 tone(float t) {
	t = clamp(t, 0.0, 5.0);
	int i = int(floor(t));
	return mix(pal2[i], pal2[min(i + 1, 5)], t - float(i));
}
float cut(float edge, float v) {
	float w = max(fwidth(v), 0.00001) * 0.75;
	return smoothstep(edge - w, edge + w, v);
}

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (UV.y > 5.0) { // the line in the sky: strokes that climb
		float up = UV.y - 10.0;
		float n = texture(noise_tex, vec2(UV.x * 0.3 + 0.5, up * 0.012 - clock * 0.10)).r;
		float wide = 0.45 * (1.0 - 0.75 * smoothstep(20.0, 230.0, up)) * (0.55 + 0.9 * n);
		if (abs(UV.x) > wide || n < 0.30 + 0.35 * smoothstep(90.0, 235.0, up)) { discard; }
		ALBEDO = tone(abs(UV.x) < wide * 0.5 ? 5.0 : 4.2);
	} else {
		vec3 d = normalize(v_w - CAMERA_POSITION_WORLD);
		if (!FRONT_FACING) { d.xz = -d.xz; } // from behind one looks the same way in
		vec3 to_mid = mid - CAMERA_POSITION_WORLD; // from far away it gathers more of the other world than a plain hole would show
		float gone = length(to_mid);
		vec3 ax = to_mid / max(gone, 0.01) * (FRONT_FACING ? vec3(1.0) : vec3(-1.0, 1.0, -1.0));
		ax.y = max(ax.y, 0.0);
		d = normalize(mix(d, ax + vec3(0.0, 0.12, 0.0) + (d - ax) * 5.0, smoothstep(7.0, 45.0, gone)));
		float r = length(UV);
		float an = atan(UV.y, UV.x);
		vec2 q = UV * 0.35;
		float n = texture(noise_tex, vec2(an * 0.6366, r * 0.5 - clock * 0.05)).r;
		float ring = sin(r * 26.0 - clock * 2.4 + n * 4.0) * smoothstep(0.35, 1.0, r); // rings run in from the rim, as in water
		d = normalize(d + vec3(ring * 0.030 * UV.x, ring * 0.030 * UV.y, 0.0));
		float c = cos(turn);
		float s = sin(turn);
		vec3 o = vec3(d.x * c - d.z * s, d.y, d.x * s + d.z * c); // turned so that "into the ring" is -z over there
		float flat_l = max(length(o.xz), 0.001);
		float h = o.y / flat_l;
		float az = atan(o.x, -o.z) / 6.2831853;
		float na = texture(noise_tex, vec2(az * 2.0, h * 2.4)).r;
		float t = air_way.x - air_way.y * pow(clamp(o.y, 0.0, 1.0), 0.52) + (na - 0.5) * 0.3;
		t = floor(t * 3.0 + 0.5) / 3.0;
		vec3 a = normalize(disc_way);
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), a));
		if (dot(o, a) > 0.8) {
			vec2 p = vec2(-dot(o, side), dot(o, cross(a, side))) / sin(disc);
			float k = length(p);
			if (kind == 1) {
				t = mix(t, 5.0, max(1.0 - cut(1.0, k), max(1.0 - cut(0.04, abs(k - 1.4)), 1.0 - cut(0.03, abs(k - 2.2)))));
			} else if (kind == 2) {
				t = mix(t, 5.0, 1.0 - cut(1.10 + 0.9 * max(texture(noise_tex, vec2(abs(atan(p.y, p.x)) * 0.5, 0.2)).r - 0.5, 0.0), k));
				t = mix(t, 0.0, 1.0 - cut(1.0, k));
			} else {
				t = mix(t, 5.0, 1.0 - cut(1.0, k));
			}
		}
		vec2 uv = vec2(az, 1.0 - (h + 0.045) / 0.805);
		if (h < 0.76) {
			float lod = log2(max(fwidth(h) * float(textureSize(city, 0).y) / 0.805, 1.0)) + 0.3;
			float v = textureLod(city_back, uv, lod + 0.4).r;
			t = mix(t, mix((v - 0.1) * 5.5, air_way.x, 0.62), step(0.20, v));
			v = textureLod(city, uv, lod).r;
			t = mix(t, mix((v - 0.1) * 5.5, air_way.x * 0.9, 0.34), step(0.20, v));
		}
		float down = -h * 9.0; // its ground
		float g = air_way.x * 0.95 - 1.0 * cut(0.55, texture(noise_tex, vec2(o.x, o.z) / max(-o.y, 0.02) * 0.05).r) - 0.6 * smoothstep(0.0, 4.0, down);
		t = mix(t, g, step(h, 0.0));
		t = mix(t, 4.6, (1.0 - cut(0.20, abs(ring + 0.55))) * smoothstep(0.55, 1.0, r) * 0.8);
		t = mix(clamp(t, 0.0, 5.0), 2.75, 0.42 * hush);
		// the torn rim: first a pale line, then ink
		float torn = r + (n - 0.5) * 0.16;
		t = mix(t, 5.0, cut(0.90, torn));
		t = mix(t, 0.0, cut(0.955, torn));
		ALBEDO = tone(t);
	}
}
