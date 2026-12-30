shader_type canvas_item;
// The skin of the water as numbers, one step further: every cell is pulled toward its neighbours, so rings run out, cross each other and are thrown back by stone
// and shore. r height (m), g how fast it rises (m/s), b foam 0..1, a 1 = water, 0 = stone or land. ripples.gd draws it into one of two pictures in turn.
render_mode unshaded, blend_disabled;
uniform sampler2D before : filter_nearest, repeat_disable;
uniform sampler2D field_tex : repeat_disable, filter_linear;
uniform sampler2D shade_tex : repeat_disable, filter_linear;
uniform float field_m = 1024.0;
uniform float has_shade = 0.0;
uniform int cells = 256;
uniform float side_m = 48.0;
uniform vec2 mid = vec2(0.0);
uniform vec2 moved = vec2(0.0);   // cells the window went on since the last picture
uniform float dt = 0.016;
uniform float speed = 3.2;        // m/s
uniform float calm = 0.55;        // share that is lost in a second
uniform float foam_s = 2.6;       // s a fleck of foam lives
uniform int drops = 0;
uniform vec4 drop_at[16];         // x, z, reach (m), push (m/s a second)
uniform vec4 drop_to[16];         // the other end of its way, foam it makes a second

vec4 cell(ivec2 c, vec4 own) {
	if (c.x < 0 || c.y < 0 || c.x >= cells || c.y >= cells) { return vec4(0.0, 0.0, 0.0, 1.0); }
	vec4 s = texelFetch(before, c, 0);
	return s.a > 0.5 ? s : own; // a wall: the wave is thrown back
}

void fragment() {
	ivec2 here = ivec2(UV * float(cells));
	ivec2 c = here + ivec2(moved);
	vec2 p = mid + (UV - 0.5) * side_m;
	vec4 s = vec4(0.0);
	if (c.x >= 0 && c.y >= 0 && c.x < cells && c.y < cells) { s = texelFetch(before, c, 0); }
	vec4 l = cell(c + ivec2(-1, 0), s);
	vec4 r = cell(c + ivec2(1, 0), s);
	vec4 u = cell(c + ivec2(0, -1), s);
	vec4 d = cell(c + ivec2(0, 1), s);
	float dx = side_m / float(cells);
	float bend = (l.r + r.r + u.r + d.r - 4.0 * s.r) / (dx * dx);
	float bed = textureLod(field_tex, p / field_m + 0.5, 0.0).r;
	float slow = mix(0.45, 1.0, smoothstep(0.0, 0.7, -bed)); // over shallow ground a wave goes more slowly and turns to the shore
	float v = s.g + bend * speed * speed * slow * slow * dt;
	v += (l.g + r.g + u.g + d.g - 4.0 * s.g) * 0.018; // what is finer than the net would only crackle
	float foam = s.b;
	for (int i = 0; i < drops; i++) {
		vec2 a = drop_at[i].xy;
		vec2 ab = drop_to[i].xy - a;
		vec2 o = p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
		float k = dot(o, o) / (drop_at[i].z * drop_at[i].z);
		if (k < 6.0) {
			v += drop_at[i].w * dt * (exp(-k) - 0.42 * exp(-k * 0.42)); // pressed down in the middle, up round it: no water is made
			foam += drop_to[i].z * dt * exp(-k * 0.8);
		}
	}
	v *= exp(-calm * dt);
	float h = (s.r + v * dt) * exp(-0.12 * dt);
	vec2 rim = min(UV, 1.0 - UV) * float(cells);
	float edge = smoothstep(0.0, 14.0, min(rim.x, rim.y));
	h *= mix(0.86, 1.0, edge);
	v *= mix(0.86, 1.0, edge);
	foam = mix(foam, (l.b + r.b + u.b + d.b) * 0.25, 0.06);
	foam = clamp(foam * exp(-dt / foam_s) + clamp(abs(v) - 1.1, 0.0, 3.0) * dt * 1.6, 0.0, 1.0);
	float wet = step(bed, 0.02);
	if (has_shade > 0.5) { wet *= step(0.03, textureLod(shade_tex, p / 1024.0 + 0.5, 0.0).g); }
	COLOR = vec4(clamp(h, -4.0, 4.0) * wet, clamp(v, -12.0, 12.0) * wet, foam * wet, wet);
}
