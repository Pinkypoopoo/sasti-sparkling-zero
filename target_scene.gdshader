shader_type spatial;
// TARGET tier only (target_look.gd). One screen-wide sheet drawn after everything solid and before every effect: what needs depth.
// The dark floor mirrors the glowing backdrop and the fighters, the air between the layers takes the colour of the light, and light falls in shafts.
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float mirror = 0.6;                       // 0 = off
uniform float haze = 0.5;
uniform float shafts = 0.5;
uniform vec3 haze_col : source_color = vec3(0.45, 0.05, 0.06);
uniform vec3 shaft_col : source_color = vec3(1.0, 0.35, 0.2);
uniform vec3 light_dir = vec3(0.3, 0.35, -0.9);   // toward the backdrop's light, world
uniform float haze_from = 6.0;
uniform float haze_to = 95.0;
uniform float part = 0.0;                         // how far the arena steps back behind the fighters
uniform vec4 edge_col : source_color = vec4(1.0, 0.62, 0.48, 1.0); // the thin light on a fighter's outline, a = how strong
uniform float edge_px = 2.0;                       // its width at 1080 lines
uniform vec4 pool_col : source_color = vec4(0.45, 0.10, 0.08, 1.0); // the light on the floor round him, a = how strong
uniform vec4 stand[2];                            // where each fighter stands, world; w 1 = there
uniform vec4 who[2];                              // each fighter on the screen: middle (0..1), half his height, metres from the lens; w 0 = not there

varying mat4 v_to_world;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 view_at(vec2 uv, float depth, mat4 inv_proj) {
	vec4 p = inv_proj * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return p.xyz / p.w;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float d = texture(depth_tex, uv).r;
	vec3 col = textureLod(screen_tex, uv, 0.0).rgb;
	bool sky = d <= 0.000001;
	vec3 vp = view_at(uv, max(d, 0.000001), INV_PROJECTION_MATRIX);
	vec3 wp = (INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dist = sky ? 9999.0 : length(vp);
	vec2 lin = vec2(PROJECTION_MATRIX[2][2], PROJECTION_MATRIX[3][2]); // metres before the lens = lin.y / (depth + lin.x)

	// --- the floor as a dark wet mirror
	if (mirror > 0.0 && !sky && wp.y < 0.12 && cam.y > wp.y) {
		vec3 wn = normalize(cross(dFdy(wp), dFdx(wp)));
		if (abs(wn.y) > 0.85) {
			vec3 ray = normalize(wp - cam);
			// Broken by the stone: long upright streaks, not a clean mirror.
			vec2 cell = floor(wp.xz * vec2(2.2, 2.2));
			float rough = 0.012 + 0.02 * hash(cell);
			vec3 mn = normalize(vec3((hash(floor(wp.xz * 9.0)) - 0.5) * rough, 1.0, (hash(floor(wp.zx * 9.0) + 7.0) - 0.5) * rough));
			vec3 dir = reflect(ray, mn);
			vec3 hit = vec3(0.0);
			float found = 0.0;
			float reach = 0.25;
			vec3 at = vp; // in the lens' own space: one small product a step instead of three matrices
			vec3 go = (VIEW_MATRIX * vec4(dir, 0.0)).xyz;
			vec2 last_uv = uv;
			for (int i = 0; i < 40; i++) {
				at += go * reach;
				reach *= 1.17;
				float want = -at.z;
				if (want <= 0.0) { break; }
				vec2 su = (vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * at.xy + vec2(PROJECTION_MATRIX[2][0], PROJECTION_MATRIX[2][1]) * at.z) / want * 0.5 + 0.5;
				if (su.x < 0.0 || su.x > 1.0 || su.y > 1.0 || su.y < 0.0) { break; }
				last_uv = su;
				float sd = textureLod(depth_tex, su, 0.0).r;
				float have = sd <= 0.000001 ? 99999.0 : lin.y / (sd + lin.x);
				if (have < want && want - have < reach * 1.6) {
					found = 1.0;
					break;
				}
			}
			float far_k = length(at - vp);
			float lod = clamp(log2(1.0 + far_k * 0.35) * 1.15, 0.0, 5.0);
			hit = textureLod(screen_tex, last_uv, lod).rgb;
			vec2 rim = smoothstep(vec2(0.0), vec2(0.08), last_uv) * smoothstep(vec2(0.0), vec2(0.08), 1.0 - last_uv);
			float edge = found > 0.5 ? min(1.0, rim.x) : rim.x * 0.9;
			float graze = pow(1.0 - clamp(-ray.y, 0.0, 1.0), 2.2);
			col = col * (1.0 - 0.35 * mirror) + hit * edge * mirror * mix(0.18, 0.95, graze);
		}
	}

	// --- the air: thicker with distance and near the ground, in the colour of the light
	if (haze > 0.0) {
		float far_k = sky ? 0.0 : smoothstep(haze_from, haze_to, dist);
		float low = exp(-max(wp.y, 0.0) * 0.10);
		float roll = 0.75 + 0.25 * sin(wp.x * 0.11 + TIME * 0.12) * sin(wp.z * 0.09 - TIME * 0.08);
		float k = sky ? 0.12 : clamp(far_k * (0.35 + 0.65 * low) * roll, 0.0, 1.0);
		col = mix(col, haze_col, k * haze);
	}

	// --- shafts from the light behind the towers, cut by everything that stands before it
	if (shafts > 0.0) {
		vec4 lc = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(light_dir, 0.0)).xyz * 100.0, 1.0);
		vec2 lu = lc.xy / max(lc.w, 0.0001) * 0.5 + 0.5;
		float away = length((lu - uv) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0));
		if (lc.w > 0.0 && away < 1.7) {
			float far_depth = lin.y / 60.0 - lin.x; // what is farther than 60 m lets the light through
			vec2 stride = (lu - uv) / 32.0;
			vec2 su = uv + stride * hash(FRAGCOORD.xy);
			float sum = 0.0;
			float fade = 1.0;
			for (int i = 0; i < 32; i++) {
				vec2 q = clamp(su, vec2(0.0), vec2(1.0));
				if (textureLod(depth_tex, q, 0.0).r <= far_depth) {
					vec3 s = textureLod(screen_tex, q, 1.0).rgb;
					sum += smoothstep(0.22, 0.85, max(s.r, max(s.g, s.b))) * fade;
				}
				fade *= 0.955;
				su += stride;
			}
			col += shaft_col * (sum / 32.0) * shafts * smoothstep(1.7, 0.0, away);
		}
	}
	// --- a lighter floor round each fighter, so dark cloth has something to stand before
	bool ground = !sky && wp.y < 0.12;
	if (pool_col.a > 0.0 && ground) {
		for (int i = 0; i < 2; i++) {
			if (stand[i].w > 0.0) {
				vec2 off = wp.xz - stand[i].xz;
				vec2 away = normalize(stand[i].xz - cam.xz + vec2(0.0001));
				off -= away * 0.9; // more of it behind him than before him
				float k = 1.0 - smoothstep(0.5, 3.4, length(off));
				k *= 0.88 + 0.12 * step(0.5, fract(length(off) * 1.6)); // painted in rings, not a soft lamp
				col = col * (1.0 + 0.55 * k * pool_col.a) + pool_col.rgb * k * pool_col.a * 0.34;
			}
		}
	}

	// --- the fighters stand free: right behind them the arena is calmer and darker, whatever colour it has
	if (part > 0.0) {
		float calm = 0.0;
		float body = 0.0; // a fighter himself, also the one who stands behind the other
		for (int i = 0; i < 2; i++) {
			if (who[i].w > 0.0) {
				float r = length((uv - who[i].xy) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 0.88)) / max(who[i].z, 0.02);
				body = max(body, step(r, 1.35) * step(abs(dist - who[i].w), 1.1));
				calm = max(calm, (1.0 - smoothstep(0.75, 1.9, r)) * smoothstep(0.9, 2.6, dist - who[i].w));
			}
		}
		calm *= (1.0 - body) * part * (ground ? 0.0 : 1.0); // never the floor: black on black hid his legs
		col = mix(col, mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 0.7) * 0.36, calm);
	}
	// --- a thin line of light on every outline of a fighter: legs, the edge of the coat, an arm before the body. Taken from the depth, so it is there
	// whatever the surface under it is; most on what is dark, most from above and from the left, where the light of the arenas comes from.
	if (edge_col.a > 0.0 && !sky) {
		bool his = false;
		for (int i = 0; i < 2; i++) {
			if (who[i].w > 0.0) {
				vec2 q = (uv - who[i].xy) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 0.8);
				his = his || (length(q) < who[i].z * 1.6 && abs(dist - who[i].w) < 1.25 && wp.y > 0.03);
			}
		}
		if (his) {
			vec2 px = vec2(edge_px / 1080.0) * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0);
			float own = -vp.z;
			vec4 there;
			there.x = textureLod(depth_tex, uv + vec2(-px.x, -px.y * 0.45), 0.0).r;
			there.y = textureLod(depth_tex, uv + vec2(px.x, -px.y * 0.45), 0.0).r;
			there.z = textureLod(depth_tex, uv + vec2(0.0, -px.y), 0.0).r;
			there.w = textureLod(depth_tex, uv + vec2(px.x * 0.5, px.y), 0.0).r;
			vec4 gap = smoothstep(vec4(0.10), vec4(0.26), lin.y / (max(there, vec4(0.000001)) + lin.x) - own);
			float light = max(max(gap.x, gap.z), max(gap.y * 0.75, gap.w * 0.30));
			float dark = 1.0 - smoothstep(0.10, 0.55, dot(col, vec3(0.299, 0.587, 0.114)));
			col = mix(col, max(col, edge_col.rgb), light * edge_col.a * (0.30 + 0.70 * dark));
		}
	}
	ALBEDO = col;
}
