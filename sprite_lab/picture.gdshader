shader_type spatial;
// The flat picture in the arena. It writes depth like a solid thing, so the TARGET sheet (outline light, wet floor, air) treats it as the fighter.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_opaque;
uniform sampler2D tex : source_color, filter_linear, repeat_disable;
uniform sampler2DArray baked : source_color, filter_linear, repeat_disable;
uniform float layer = -1.0;         // >= 0: a baked picture instead of a live one
uniform float gain = 2.0;           // the photograph is taken at half brightness, so highlights are not cut off

void fragment() {
	vec4 c = layer < 0.0 ? textureLod(tex, UV, 0.0) : textureLod(baked, vec3(UV, layer), 0.0);
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb * gain;
}
