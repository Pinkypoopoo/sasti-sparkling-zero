shader_type canvas_item;
// Ink that closes from the rim of the picture when somebody walks through a gate, with one line in the light of the world he comes to.
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 pal2[6];
uniform float k = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float an = atan(p.y, p.x) / 6.2831853;
	float n = texture(noise_tex, vec2(an * 3.0, k * 0.15)).r * 0.65 + texture(noise_tex, vec2(an * 11.0, 0.3 + k * 0.1)).g * 0.35;
	float r = length(p) * (1.0 + (n - 0.5) * 0.55);
	float edge = (1.0 - k) * 1.35 - 0.12;
	float px = fwidth(r) + 0.0001;
	float ink = smoothstep(edge - px, edge + px, r);
	float line = smoothstep(edge - 0.035 - px, edge - 0.035 + px, r);
	COLOR = vec4(mix(pal2[5], pal2[0], ink), k <= 0.0 ? 0.0 : line);
}
