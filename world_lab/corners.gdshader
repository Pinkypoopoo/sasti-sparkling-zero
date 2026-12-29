shader_type canvas_item;
// Dark corners and the heartbeat of a fighter who is nearly beaten, laid over the picture. target_finish.gdshader does the same to a copy of the picture;
// without the copy a phone saves a whole pass.
render_mode unshaded, blend_premul_alpha;
uniform float vignette = 0.22;
uniform float beat = 0.0;

void fragment() {
	float corner = length((UV - 0.5) * vec2(1.12, 1.0));
	float dark = vignette * smoothstep(0.35, 0.78, corner);
	float red = beat * smoothstep(0.30, 0.72, corner);
	COLOR = vec4(vec3(0.42, 0.0, 0.02) * 0.6 * red, 1.0 - (1.0 - dark) * (1.0 - red));
}
