shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// "Pintado a mano": el único material de superficie del juego. ArtKit pone los parámetros.
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 albedo2 : source_color = vec4(1.0);  // suelo: camino; agua: fondo
uniform vec4 albedo3 : source_color = vec4(1.0);  // suelo: manchas claras; agua: espuma
uniform int kind = 0;                             // 0 normal, 1 suelo, 2 agua
uniform int brush_space = 0;                      // 0 mundo, 1 reposo horneado (con huesos), 2 objeto
uniform bool ground_mask = true;                  // suelo: COLOR.r = camino, COLOR.g = orilla
uniform vec3 light_tint = vec3(1.22, 1.06, 0.8);
uniform vec3 shade_tint = vec3(0.3, 0.37, 0.66);
uniform float rim = 0.0;
uniform vec3 rim_color = vec3(1.0, 0.72, 0.4);
uniform float spec = 0.0;
uniform float spec_power = 30.0;
uniform float spec_hard = 0.0;
uniform float sheen = 0.0;       // reflejo falso del metal
uniform float emission = 0.0;
uniform float ground_grad = 0.0;
uniform float top_light = 0.0;
uniform float brush = 0.0;
uniform float patches = 0.0;
uniform float water_speed = 1.0;
uniform bool vertex_paint = false;  // personajes fundidos: color y clase de cada vértice en CUSTOM2
uniform float skin_brush = 0.035;
uniform float skin_scale = 0.38;
uniform float skin_jitter = 0.1;
uniform float metal_brush = 0.06;
uniform float metal_scale = 0.4;
uniform float metal_jitter = 0.14;
uniform float shadow_floor = 0.55;
uniform bool world_paint = false;   // escenario fundido: color y clase de cada vértice en CUSTOM2
uniform float night = 0.0;          // 1 = noche: ventanas y faroles encendidos
uniform vec4 albedo4 : source_color = vec4(1.0);  // suelo: empedrado (COLOR.b)
uniform vec4 reveal = vec4(0.0);    // escenario: hueco (xyz = héroe, w = radio) en lo que lo tape
uniform vec3 reveal_dir = vec3(0.0, 1.0, 0.0);  // hacia la cámara
uniform vec4 reveal_more[8];      // más huecos (enemigos a la vista); w = 0, sin usar
uniform float dapple = 0.0;      // sombra moteada de hojas sobre el escenario (0 = sin ella)
// Horneadas (ArtKit): ruido (r fino x32, g x96, b mezcla) y empedrado (r centro, g junta, b tono).
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D brush_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

// La pincelada va pegada a la superficie: posición y normal que no cambian al moverse.
varying vec3 brush_pos;
varying vec3 brush_normal;
varying vec3 world_pos;
varying vec3 world_normal;
varying float stroke;
varying float leaf_shade;
varying vec3 paint_color;
varying flat float paint_kind;
// Parámetros que usa light(); fragment() los rellena.
varying float l_rim;
varying float l_spec;
varying float l_spec_power;
varying float l_spec_hard;
varying vec3 l_shade;
varying float l_jitter;  // cuánto rompen las pinceladas el paso de luz a sombra
varying float l_floor;   // cuánto queda de luz dentro de una sombra proyectada
varying float origin_y;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	origin_y = brush_space == 1 ? MODEL_MATRIX[3].y : 0.0;
	paint_color = CUSTOM2.rgb;
	paint_kind = world_paint ? CUSTOM2.a : mod(CUSTOM2.a, 8.0);
	if (brush_space == 1) {
		brush_pos = CUSTOM0.xyz;
		brush_normal = CUSTOM1.xyz;
	} else if (brush_space == 2) {
		brush_pos = VERTEX;
		brush_normal = NORMAL;
	} else {
		brush_pos = world_pos;
		brush_normal = world_normal;
	}
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float triplanar(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	return texture(brush_tex, p.zy).r * w.x + texture(brush_tex, p.xz).r * w.y + texture(brush_tex, p.xy).r * w.z;
}

// Borde duro pero suavizado a lo ancho de un píxel, para que no titile al mover la cámara.
float edge_step(float threshold, float value) {
	float w = max(fwidth(value) * 0.7, 0.0001);
	return smoothstep(threshold - w, threshold + w, value);
}

// Cuánto hueco hace en este punto lo que hay que ver en `who` (xyz) con radio w.
float hole_at(vec4 who) {
	vec3 d = world_pos - who.xyz;
	float along = dot(d, reveal_dir);
	return along > 0.55 ? 1.0 - smoothstep(who.w * 0.6, who.w, length(d - reveal_dir * along)) : 0.0;
}


void fragment() {
	// Ventana punteada en árboles, tejados y muros que queden delante del héroe o de un enemigo (no en sus sombras).
	if (world_paint && reveal.w > 0.0 && !IN_SHADOW_PASS && world_pos.y > 0.45) {
		float hole = hole_at(reveal);
		for (int i = 0; i < 8; i++) {
			if (reveal_more[i].w > 0.0) {
				hole = max(hole, hole_at(reveal_more[i]));
			}
		}
		if (hole > 0.0) {
			ivec2 px = ivec2(mod(FRAGCOORD.xy, 2.0));
			float dither = (float(px.x * 2 + px.y * 3 - px.x * px.y * 4) + 0.5) / 4.0;
			if (hole * 0.8 > dither) {
				discard;
			}
		}
	}
	vec3 color = albedo.rgb;
	float f_brush = brush;
	float f_grad = ground_grad;
	float f_top = top_light;
	float f_sheen = sheen;
	float f_emission = emission;
	float stroke_scale = 1.0;
	l_rim = rim;
	l_spec = spec;
	l_spec_power = spec_power;
	l_spec_hard = spec_hard;
	l_shade = shade_tint;
	l_jitter = 0.7;
	l_floor = 0.0;
	int k = 0;  // personajes: 0 pelo/tela/cuero, 1 piel, 2 metal, 3 cara, 4 ojos
	if (world_paint) {
		color = paint_color;
		int w = int(paint_kind + 0.5);  // 0 normal, 1 metal, 2 brillo, 3 planta, 4 flor, 5 ventana
		if (w == 1) {
			f_brush = 0.3;
			f_sheen = 0.3;
			l_spec = 0.35;
			l_spec_power = 24.0;
		} else if (w == 2 || w == 5) {
			f_brush = 0.0;
			f_grad = 0.0;
			f_emission = w == 2 ? 0.9 + night * 0.5 : 0.15 + night * 1.0;
		} else if (w == 3 || w == 4) {
			f_brush = 0.23;
			f_grad = 0.0;
			l_rim = 0.0;
			l_shade = mix(shade_tint, light_tint, 0.3);
			f_emission = w == 4 ? 0.1 : 0.0;
		}
	}
	if (vertex_paint) {
		color = paint_color;
		k = int(paint_kind + 0.5);
		l_floor = shadow_floor;
		// Piel y metal se ven de cerca: degradado limpio, pinceladas grandes y suaves.
		if (k == 2) {
			f_brush = metal_brush;
			f_grad = 0.0;
			f_top = 0.0;
			f_sheen = 0.16;
			l_spec = 0.14;
			l_spec_power = 55.0;
			l_spec_hard = 0.5;
			l_jitter = metal_jitter;
			stroke_scale = metal_scale;
			// La sombra del metal va a un gris azulado de acero, no a azul vivo.
			l_shade = vec3(0.34, 0.38, 0.52);
		} else if (k != 0) {
			f_brush = skin_brush;
			f_grad = 0.0;
			f_top = 0.3;
			l_jitter = skin_jitter;
			stroke_scale = skin_scale;
			l_shade = vec3(0.46, 0.4, 0.58);
		}
		if (k >= 3) {
			f_top = 0.0;
			l_rim = 0.0;
			l_shade = mix(l_shade, light_tint, 0.3);
			f_emission = k == 4 ? 0.16 : 0.0;
		}
	}
	if (kind == 1) {
		float n1 = texture(noise_tex, world_pos.xz * (0.9 / 32.0)).r;
		vec2 fine_noise = texture(noise_tex, world_pos.xz * (4.0 / 32.0)).rg;
		float n2 = fine_noise.r;
		if (patches > 0.0) {
			color = mix(color, albedo3.rgb, smoothstep(0.55, 0.62, n1 * 0.75 + n2 * 0.25) * patches);
		}
		if (ground_mask) {
			float ragged = (n2 - 0.5) * 0.55 + (fine_noise.g - 0.5) * 0.25;
			color = mix(color, albedo2.rgb, smoothstep(0.46, 0.54, COLOR.r + ragged));
			color = mix(color, albedo2.rgb * 0.62, smoothstep(0.46, 0.54, COLOR.g + ragged * 0.6));
			float paved = smoothstep(0.46, 0.54, COLOR.b + ragged * 0.35);
			if (paved > 0.001) {
				vec3 stone = texture(cobble_tex, (world_pos.xz * 2.1 + (n2 - 0.5) * 0.25) / 16.0).rgb;
				vec3 top = albedo4.rgb * (0.86 + 0.24 * stone.b) * mix(1.0, 0.9, smoothstep(0.25, 0.6, stone.r));
				float joint = 1.0 - smoothstep(0.04, 0.13, stone.g);
				color = mix(color, mix(top, albedo4.rgb * 0.55, joint * 0.75), paved);
			}
		}
	} else if (kind == 2) {
		float edge = COLOR.r;
		float n2 = noise(world_pos.xz * 4.0);
		color = mix(albedo2.rgb, color, smoothstep(0.25, 0.85, edge));
		vec2 along = vec2(world_pos.x * 1.5 + world_pos.z * 1.5, world_pos.x * 5.0 - world_pos.z * 5.0) * 0.8;
		float flow = noise(along - vec2(TIME * water_speed * 0.9, 0.0));
		float foam = max(edge_step(0.93, edge + (n2 - 0.5) * 0.2), edge_step(0.82, flow) * edge_step(0.62, n2) * 0.7);
		color = mix(color, albedo3.rgb, foam);
	}
	stroke = 0.5;
	if (f_brush > 0.0) {
		float fine;
		if (brush_space == 0) {  // escenario: solo el plano dominante (un tercio de las lecturas)
			vec3 side = abs(brush_normal);
			vec2 uv = side.y > 0.6 ? brush_pos.xz : (side.x > side.z ? brush_pos.zy : brush_pos.xy);
			stroke = texture(brush_tex, uv * 0.85).r;
			fine = texture(brush_tex, uv * 2.7 + vec2(0.37)).r;
		} else {
			stroke = triplanar(brush_pos * 0.85 * stroke_scale, brush_normal);
			fine = triplanar(brush_pos * 2.7 * stroke_scale + vec3(0.37), brush_normal);
		}
		float s = (stroke - 0.5) * 1.3 + (fine - 0.5) * 0.7;
		color *= 1.0 + s * f_brush;
		color = mix(color, color * mix(vec3(0.82, 0.95, 1.2), vec3(1.2, 1.04, 0.78), stroke), f_brush);
	}
	// En los personajes la altura se mide desde sus pies, para que no cambien al saltar o subirse.
	float height = world_pos.y - origin_y;
	color *= 1.0 - f_grad * (1.0 - smoothstep(-0.1, 1.7, height));
	if (k == 2) {  // metal: un degradado limpio de arriba abajo
		color *= mix(0.72, 0.96, smoothstep(-0.45, 0.75, world_normal.y));
	} else if (k == 1 || k == 3) {  // piel: cálida arriba, algo más fría por debajo
		color *= mix(vec3(0.9, 0.9, 1.02), vec3(1.0), smoothstep(-0.6, 0.2, world_normal.y));
	}
	color += color * f_top * smoothstep(0.35, 0.95, world_normal.y);
	if (f_sheen > 0.0) {
		float up = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y;
		color *= 1.0 + (smoothstep(-0.5, 0.7, up) * 2.0 - 1.0) * f_sheen;
	}
	leaf_shade = 0.0;
	if (dapple > 0.0) {
		// Proyectada desde el sol, para que siga igual por suelo, rocas y paredes; se mece despacio.
		vec2 p = world_pos.xz + world_pos.y * vec2(0.27, -0.98) + vec2(sin(TIME * 0.35), cos(TIME * 0.27)) * 0.12;
		float leaves = texture(noise_tex, p * (0.75 / 32.0)).b + (stroke - 0.5) * 0.12;
		leaf_shade = smoothstep(0.5, 0.62, leaves) * dapple;
		color *= 1.0 + (1.0 - smoothstep(0.3, 0.42, leaves)) * dapple * 0.18;  // claros de sol
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
	EMISSION = color * f_emission;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// LIGHT_COLOR ya trae color × energía × PI: de día es blanco (1,1,1) y de noche tiñe todo.
	vec3 sun = LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float k = smoothstep(-0.15, 0.85, ndl + (stroke - 0.5) * l_jitter) * (1.0 - leaf_shade)
				* mix(l_floor, 1.0, l_floor > 0.0 ? smoothstep(0.0, 1.0, ATTENUATION) : ATTENUATION);
		DIFFUSE_LIGHT += mix(l_shade, light_tint, k) * sun;
		if (l_spec > 0.0) {
			float h = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), l_spec_power);
			h = mix(h, smoothstep(0.45, 0.55, h), l_spec_hard);
			SPECULAR_LIGHT += light_tint * sun * h * l_spec * step(0.5, ATTENUATION);
		}
		if (l_rim > 0.0) {
			float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
			SPECULAR_LIGHT += rim_color * sun * f * l_rim * clamp(ndl + 0.6, 0.0, 1.0);
		}
	} else {
		DIFFUSE_LIGHT += sun * ATTENUATION * clamp(ndl * 0.7 + 0.3, 0.0, 1.0);
	}
}
