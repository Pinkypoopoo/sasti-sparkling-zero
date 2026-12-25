shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://grade.gdshaderinc"
// Eyes, lashes, brows and mouth of the TARGET tier's own head (tools/roster/head_varkhen.py): the ball lies behind real lids, the lash is a shape of
// its own that comes down with them. Features in UV2.x: 9 / 10 right / left eyeball, 11 upper lash, 12 brow, 13 mouth; UV = 0.5 + (outward, up) m / 0.1.
instance uniform vec4 hit_flash : instance_index(3);
instance uniform float fpp_near : instance_index(8) = 0.0;
instance uniform vec4 expr : instance_index(10) = vec4(1.0, 0.0, 1.0, 0.0); // x eye opening, y brow shift, z mouth opening, w grin
instance uniform vec4 look : instance_index(13) = vec4(0.0);
uniform vec4 iris_col : source_color = vec4(0.8, 0.2, 0.08, 1.0);
uniform vec4 iris_dark : source_color = vec4(0.2, 0.03, 0.02, 1.0);
uniform vec4 ball_white : source_color = vec4(0.9, 0.86, 0.8, 1.0);
uniform vec4 lid : source_color = vec4(0.4, 0.28, 0.26, 1.0);
uniform vec4 ink : source_color = vec4(0.05, 0.03, 0.03, 1.0);
uniform vec4 iris_shape = vec4(0.0058, 0.0019, -0.0006, 0.0004); // radius, pupil, place in the opening (x outward, y up)
uniform vec4 mouth_shape = vec4(0.0215, 0.0022, 0.0016, 0.0085);  // half width, frown, line width, opening at value 2
uniform float eye_glow = 0.5;
varying float v_feat;
varying float v_up;

float ink_edge(float d, float px) {
	return clamp(d / px + 0.5, 0.0, 1.0);
}

void vertex() {
	v_feat = UV2.x;
	v_up = UV2.y;
	if (v_feat > 10.5 && v_feat < 11.5) {
		VERTEX.y -= UV2.y * (1.0 - clamp(expr.x, 0.0, 1.15)) * 0.92;
	} else if (v_feat > 11.5 && v_feat < 12.5) {
		VERTEX.y += expr.y * 0.45;
	}
}

vec3 eyeball(vec2 p, float side, float up, float px) {
	float open = clamp(expr.x, 0.0, 1.0);
	vec2 centre = iris_shape.zw + vec2(look.x * side, look.y) * look.z * 0.5;
	centre.y -= (1.0 - open) * 0.002;
	vec2 q = p - centre;
	float r = length(q);
	vec3 c = ball_white.rgb;
	c = mix(c, c * vec3(0.50, 0.42, 0.46), ink_edge(up - open + 0.26, fwidth(up)));                       // the lid's shadow on the ball
	vec3 ic = mix(iris_col.rgb, iris_dark.rgb, ink_edge(q.y - iris_shape.x * 0.12, px));                  // dark above, burning below
	ic = mix(ic, iris_col.rgb * 1.5 + 0.06, ink_edge(iris_shape.x * 0.62 - r, px) * ink_edge(r - iris_shape.x * 0.46, px) * ink_edge(-q.y, px));
	ic = mix(ic, ink.rgb, max(ink_edge(r - iris_shape.x * 0.84, px), ink_edge(iris_shape.y - r, px)));
	ic *= 1.0 + eye_glow * step(0.08, ic.r - ic.b);
	c = mix(c, ic, ink_edge(iris_shape.x - r, px));
	vec2 h = (q - vec2(-side * 0.0019, 0.0021)) / vec2(0.0012, 0.0016);                                   // one hard spark, always on the same side
	c = mix(c, vec3(1.0), ink_edge(1.0 - length(h), px / 0.0013));
	return mix(c, lid.rgb, ink_edge(up - open - 0.02, fwidth(up)) * step(open, 0.97));
}

vec4 mouth(vec2 p, float value, float grin, float px) {
	float u = p.x / mouth_shape.x;
	float au = abs(u);
	float bend = mix(-mouth_shape.y, mouth_shape.y * 1.6, grin);
	float line = bend * u * u + 0.0004 * sin(u * 6.2);
	float gap = max(value - 1.0, 0.0) * mouth_shape.w * max(1.0 - u * u, 0.0);
	float hi = line + gap * 0.35;
	float lo = line - gap * 0.65;
	float w = mouth_shape.z * mix(1.0, 0.4, smoothstep(0.15, 1.0, au)) * step(au, 1.0);
	float drawn = max(ink_edge(w * 0.5 - abs(p.y - hi), px), ink_edge(w * 0.5 - abs(p.y - lo), px)) * step(au, 1.0);
	float hole = ink_edge(hi - p.y, px) * ink_edge(p.y - lo, px) * step(0.0002, gap) * step(au, 1.0);
	float teeth = step(lo + (hi - lo) * 0.45, p.y);
	vec3 c = mix(vec3(0.10, 0.02, 0.025), vec3(0.74, 0.68, 0.60), teeth);
	return vec4(mix(c, ink.rgb, drawn), max(drawn, hole));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 0.1;
	float px = max(fwidth(p.y), 0.00002);
	vec3 c = ink.rgb;
	if (v_feat < 10.5) {
		c = eyeball(p, v_feat > 9.5 ? 1.0 : -1.0, v_up, px);
	} else if (v_feat > 12.5) {
		vec4 m = mouth(p, expr.z, expr.w, px);
		if (m.a < 0.5) {
			discard;
		}
		c = m.rgb;
	}
	if (hit_flash.a > 0.001) {
		c = mix(c, hit_flash.rgb, hit_flash.a);
	}
	ALBEDO = GRADE_VIEW(c);
}
