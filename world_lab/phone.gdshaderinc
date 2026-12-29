// The moonlight worked out beforehand (bake_shade.gd): no light, no second drawing of the stones for the shadows, one look into one picture instead.
uniform sampler2D shade_tex : repeat_disable, filter_linear; // r up to which height it is dark over this spot, g how far the next stone stands (0..4 m)
uniform vec3 light_way = vec3(-0.5014, 0.6217, -0.6017);

float shade_top(vec2 p) { return textureLod(shade_tex, p / 1024.0 + 0.5, 0.0).r * 52.0 - 2.0; }

// Who walks throws a drawn shadow: a long drop on the side away from the moon. 1 = in it.
float walker_shade(vec2 p, vec4 who[4]) {
	float most = 0.0;
	vec2 away = -normalize(light_way.xz);
	for (int i = 0; i < 2; i++) {
		if (who[i].w > 0.0) {
			if (distance(p, who[i].xz) > 6.0) { continue; }
			float high = max(who[i].y, 0.0);
			vec2 o = p - who[i].xz - away * high * 1.26;
			float along = clamp(dot(o, away) / 2.2, 0.0, 1.0);
			float d = length(o - away * along * 2.2);
			most = max(most, 1.0 - cut(mix(0.30, 0.38, sin(along * 3.1)) , d));
		}
	}
	return most;
}
