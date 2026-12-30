shader_type spatial;
// Reeds, ferns, bell flowers, thistles, brambles, ivy (plants.gd): flat tone, ink on the edge, a drawn vein; bent by the same wind and the same blows as the grass.
// One mesh holds all plants of a square of 16 m. CUSTOM0 = where in the square this one is rooted, which kind it is, its own number; the land decides here
// whether it grows on that spot at all (reeds at the edge of the water, bell flowers in the red places, ...). Kind 0 = ivy: it hangs on a pillar.
// The light version for a phone: colour and shade are decided at the corners, only the vein is drawn per pixel.
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled, skip_vertex_transform;
#define LIGHT
#include "res://world_lab/ink.gdshaderinc"
#include "res://world_lab/field.gdshaderinc"
#include "res://world_lab/phone.gdshaderinc"
uniform float step_fps = 12.0;
uniform float edge_ink = 1.0;
uniform float still = 0.0;    // 1 = grows on something that does not move (ivy)
uniform float see_from = 0.0;
uniform float share = 1.0;     // slider
uniform float see_to = 70.0;
varying float v_px;
varying float v_g;
varying vec3 v_w;
varying vec4 v_c;
varying float v_vein;
varying vec3 c_dark;
varying vec3 c_lit;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(CUSTOM0.x, 0.0, CUSTOM0.y, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float grows = 1.0;
	int kind = int(CUSTOM0.z + 0.5);
	float own = CUSTOM0.w;
	float up = max(at.y - root.y, 0.0);
	vec4 scar = scars(root.xz);
	if (kind > 0) {
		vec4 f = land(root.xz, scar);
		float n = textureLod(noise_tex, root.xz * 0.021 + float(kind) * 0.37, 0.0).r;
		if (kind == 1) { grows = step(own, 1.3 * smoothstep(-0.36, -0.16, f.r) * (1.0 - smoothstep(-0.02, 0.07, f.r)) * smoothstep(0.30, 0.55, n)); }
		else if (kind == 2) { grows = step(own, 0.55 * f.g * smoothstep(0.55, 0.75, n)); }
		else if (kind == 3) { grows = step(own, max(smoothstep(0.25, 0.8, f.a), 0.6 * smoothstep(0.72, 0.80, n) * step(0.3, f.g))); }
		else if (kind == 4) { grows = step(own, 0.8 * smoothstep(0.66, 0.80, n) * step(0.45, f.g)); }
		else { grows = step(own, 0.7 * smoothstep(0.70, 0.84, n) * step(0.35, f.g)); }
		if (kind > 1) { grows *= step(-0.01, f.r) * step(f.b, 0.35); }
		root.y = f.r;
		at.y += f.r - 0.02 - MODEL_MATRIX[3].y;
	}
	float away = distance(root, CAMERA_POSITION_WORLD) + own * 5.0;
	grows *= step(see_from, away) * step(away, see_to) * step(fract(own * 7.7), share);
	at = mix(root, at, grows);
	float t = floor(clock * step_fps + h21(root.xz)) / step_fps;
	float g = gust(root.xz) * wind;
	float soft = COLOR.b;
	vec3 hit = pushed(root.xz) * (1.0 - still);
	vec2 lean = wind_way * (0.06 * wind + 0.40 * g) + wind_way.yx * vec2(1.0, -1.0) * sin(t * 2.6 + root.x + at.y * 1.5 + COLOR.a * 5.0) * (0.03 + 0.08 * g);
	lean = lean * soft * mix(1.0, 0.35, still) + hit.xy * 0.75;
	float k = up * min(up, 1.6) * 0.8;
	at.xz += lean * mix(k, 0.10, still);
	at.y -= up * min(length(lean) * 0.35 + hit.z * 0.6, 0.85) * (1.0 - still);
	float gone = max(smoothstep(0.4, 0.6, scar.g) * 0.72, smoothstep(0.3, 0.6, scar.b)) * (1.0 - still);
	at = mix(at, vec3(at.x, root.y + up * 0.1, at.z), gone);
	v_w = at;
	v_c = COLOR;
	v_g = g;
	v_vein = UV2.y;
	float dist = length(at - CAMERA_POSITION_WORLD);
	v_px = UV2.x * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / max(dist, 0.05) * length(MODEL_MATRIX[1].xyz);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mix(vec3(0.0, 1.0, 0.0), normalize(mat3(MODEL_MATRIX) * NORMAL), 0.4 + 0.4 * still));
	float lt = COLOR.r * 5.0 + 0.7 * step(0.5, g) * step(0.25, COLOR.b);
	float la = 0.70 * smoothstep(mist_from, mist_to, dist) * mist;
	vec3 lit_c = mix(tone(mix(lt, 3.9, la)), accent, COLOR.g);
	vec3 dark_c = mix(tone(mix(max(0.1, lt - 2.1), 3.1, la)), accent * 0.34, COLOR.g);
	c_lit = mix(dark_c, lit_c, step(shade_top(root.xz), at.y));
	c_dark = c_lit * 0.72;
}

void fragment() {
	float half_side = step(0.0, UV.x) * step(0.5, v_vein);
	float edge = (1.0 - abs(UV.x)) * v_px;
	float ink = (1.0 - smoothstep(0.6, 1.8, edge)) * smoothstep(3.0, 6.0, v_px);
	ALBEDO = mix(mix(c_lit, c_dark, half_side), tone(0.0), ink * 0.8);
}
