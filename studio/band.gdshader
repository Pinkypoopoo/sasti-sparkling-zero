shader_type spatial;
// A ribbon of burning script: black paper, two trembling lines of light, signs of our own alphabet that run along it, sparks that fall off. UV.x = metres, UV.y = across.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_opaque;
uniform sampler2D glyphs : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 ember : source_color = vec3(1.0, 0.42, 0.12);
uniform vec3 hot : source_color = vec3(1.0, 0.88, 0.68);
uniform float wide = 0.13;  // m of the paper itself; the mesh is twice as wide, for the glow
uniform float run = 0.10;   // m/s the script moves
uniform float long = 6.0;
uniform float power = 1.0;

void fragment() {
	float y = (UV.y - 0.5) * 2.0;           // -1..1 over the mesh
	float x = UV.x;
	float n = texture(noise_tex, vec2(x * 0.9, TIME * 0.12)).r - 0.5;
	float n2 = texture(noise_tex, vec2(x * 3.7, TIME * 0.35 + 0.4)).g - 0.5;
	float end = smoothstep(0.0, 0.5, x) * smoothstep(0.0, 0.9, long - x);   // runs out in a point
	float half_w = 0.5 * mix(0.05, 1.0, end) + (n * 0.05 + n2 * 0.055);
	float d = abs(y) - half_w;
	float px = fwidth(y);
	float paper = 1.0 - smoothstep(-px, px, d);
	float line = 1.0 - smoothstep(0.016 + 0.010 * n2, 0.026 + 0.010 * n2 + px * 1.2, abs(d + 0.030));
	float glow = exp(-abs(d) * 17.0) * 0.36;
	// signs
	float cell = wide * 0.54;
	float sx = (x + TIME * run) / cell;
	float id = floor(sx);
	float pick = floor(fract(sin(id * 127.1) * 43758.5) * 32.0);
	vec2 c = vec2(fract(sx), clamp((y / max(half_w * 0.74, 0.02)) * 0.5 + 0.5, 0.0, 1.0));
	vec2 uv = (vec2(mod(pick, 16.0), floor(pick / 16.0)) + clamp(vec2(c.x, 1.0 - c.y), 0.02, 0.98)) / vec2(16.0, 2.0);
	vec2 s = textureGrad(glyphs, uv, dFdx(vec2(sx / 16.0, c.y * 0.5)), dFdy(vec2(sx / 16.0, c.y * 0.5))).rg;
	float in_row = step(abs(y), half_w * 0.74) * smoothstep(0.35, 0.8, end);
	float sign_ = smoothstep(0.35, 0.60, s.r) * in_row;
	float halo = s.g * in_row * 0.35;
	// sparks beside it
	vec2 sp = vec2(x * 26.0, y * 7.0 + TIME * 0.6 * sign(y));
	float pickp = fract(sin(dot(floor(sp), vec2(12.98, 78.2))) * 43758.5);
	float spark = step(0.965, pickp) * (1.0 - smoothstep(0.10, 0.28, length(fract(sp) - 0.5))) * (1.0 - smoothstep(0.02, 0.45, d)) * step(0.0, d);
	float light = max(line, sign_);
	vec3 col = mix(vec3(0.012, 0.008, 0.008), ember, clamp(max(halo, glow * paper), 0.0, 1.0));
	col = mix(col, ember * 1.2, light);
	col = mix(col, hot * 1.35, smoothstep(0.55, 1.0, max(line * (0.8 + n2), sign_ * smoothstep(0.55, 0.9, s.r))));
	col = mix(col, hot, spark);
	ALBEDO = mix(ember, col, max(paper, max(line, spark))) * power;
	ALPHA = clamp(max(max(paper * 0.93, line), max(glow * (1.0 - smoothstep(0.55, 1.0, abs(y))), spark)), 0.0, 1.0);
}
