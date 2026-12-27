shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;

// Se dibuja a baja resolución: contorno de 1 px, aristas claras, paleta limitada y trama ordenada.
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_map : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec3 palette[96];
uniform int palette_size = 0;
uniform float dither = 0.05;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_projection) {
	vec4 v = inv_projection * vec4(uv * 2.0 - 1.0, texture(depth_map, uv).r, 1.0);
	return -v.z / v.w;
}

float bayer(ivec2 p) {
	int m[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
	return (float(m[(p.x % 4) + (p.y % 4) * 4]) + 0.5) / 16.0 - 0.5;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 c = pow(texture(screen, SCREEN_UV).rgb, vec3(1.0 / 2.2));
	{
		float d = linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
		vec3 n = texture(normal_map, SCREEN_UV).rgb * 2.0 - 1.0;
		vec2 offs[4] = {vec2(1, 0), vec2(-1, 0), vec2(0, 1), vec2(0, -1)};
		float nearer = 0.0;
		float crease = 0.0;
		vec3 ink = c;
		for (int i = 0; i < 4; i++) {
			vec2 uv = SCREEN_UV + offs[i] * px;
			float dn = linear_depth(uv, INV_PROJECTION_MATRIX);
			// Segunda derivada: así las superficies inclinadas no cuentan como borde.
			float opposite = linear_depth(SCREEN_UV - offs[i] * px, INV_PROJECTION_MATRIX);
			float jump = d - dn;
			if (jump > 0.22 && jump - (opposite - d) > 0.18) {
				nearer = 1.0;
				ink = pow(texture(screen, uv).rgb, vec3(1.0 / 2.2));
			}
			vec3 nn = texture(normal_map, uv).rgb * 2.0 - 1.0;
			if (abs(jump) < 0.12 && dot(n, nn) < 0.55 && (i == 1 || i == 3)) {
				crease = 1.0;
			}
		}
		if (nearer > 0.0) {
			c = ink * vec3(0.27, 0.23, 0.36);
		} else if (crease > 0.0) {
			c = c * 1.22 + vec3(0.03, 0.025, 0.0);
		}
	}
	float t = bayer(ivec2(FRAGCOORD.xy)) * dither;
	vec3 wanted = c + vec3(t);
	float best = 1e9;
	vec3 pick = c;
	for (int i = 0; i < palette_size; i++) {
		vec3 diff = (palette[i] - wanted) * vec3(0.9, 1.2, 0.8);
		float dist = dot(diff, diff);
		if (dist < best) {
			best = dist;
			pick = palette[i];
		}
	}
	c = pick;
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(2.2));
}
