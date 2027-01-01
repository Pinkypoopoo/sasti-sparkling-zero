shader_type spatial;
// The sky she brings along: deep still blue, and behind it great grey clouds painted wet, lit from the upper left, with bright torn rims.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap; // r how much is there, b its light (tools/studio/clouds.py)
uniform vec3 high : source_color = vec3(0.022, 0.165, 0.235);
uniform vec3 low : source_color = vec3(0.060, 0.300, 0.385);
uniform vec3 shade : source_color = vec3(0.215, 0.220, 0.228);
uniform vec3 cloud : source_color = vec3(0.440, 0.442, 0.440);
uniform vec3 bright : source_color = vec3(0.830, 0.822, 0.805);
uniform float clock = 0.0;
varying vec3 v_d;

void vertex() {
	v_d = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 50.0, 1.0);
	POSITION.z = POSITION.w * 0.0000001;
}

void fragment() {
	vec3 d = normalize(v_d);
	float az = atan(d.x, -d.z) / 6.2831853 + 0.5;
	float h = asin(clamp(d.y, -1.0, 1.0)) / 1.5708;
	float fine = texture(noise_tex, vec2(az * 24.0, h * 6.0)).g - 0.5;
	vec3 col = mix(low, high, smoothstep(0.0, 0.55, h)) * (1.0 + fine * 0.04);
	vec2 p = vec2(az * 2.0 + clock * 0.0008, 1.0 - clamp(h, 0.002, 0.998));
	vec4 c4 = textureLod(clouds, p, 0.0);
	float t = c4.b;
	vec3 c = mix(shade, cloud, smoothstep(0.05, 0.48, t));
	c = mix(c, bright, smoothstep(0.50, 0.90, t));
	col = mix(col, c, c4.r);
	col = mix(col, cloud * 0.86, (1.0 - smoothstep(-0.02, 0.10, h)) * 0.75); // haze over the ground
	ALBEDO = col;
}
