shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// Un solo material para todas las superficies; cada estilo cambia los parámetros.
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 albedo2 : source_color = vec4(1.0);  // camino, agua profunda
uniform vec4 albedo3 : source_color = vec4(1.0);  // orilla, manchas claras, espuma
uniform int kind = 0;                             // 0 normal, 1 suelo, 2 agua
uniform int band_mode = 0;                        // 0 continuo, 1 cel, 2 pintado
uniform vec3 light_tint = vec3(1.1, 1.05, 0.95);
uniform vec3 shade_tint = vec3(0.4, 0.42, 0.55);
uniform float wrap = 0.0;
uniform float rim = 0.0;
uniform vec3 rim_color = vec3(1.0, 0.9, 0.7);
uniform float spec = 0.0;
uniform float spec_power = 30.0;
uniform float spec_hard = 0.0;
uniform float sheen = 0.0;       // reflejo falso del metal
uniform float emission = 0.0;
uniform float ground_grad = 0.0;
uniform float top_light = 0.0;
uniform float brush = 0.0;
uniform float patches = 0.0;
uniform float facets = 0.0;      // suelo y agua en triángulos de tono distinto
uniform float ragged_edge = 1.0; // 0 = bordes de camino limpios
uniform float foam_amount = 1.0;
uniform sampler2D brush_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 rest_pos;
varying vec3 world_pos;
varying vec3 world_normal;
varying float stroke;

void vertex() {
	rest_pos = CUSTOM0.xyz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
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

// Valor al azar por triángulo de una rejilla sesgada de 1,1 m.
float facet(vec2 p) {
	vec2 s = vec2(p.x + p.y * 0.577, p.y * 1.155) / 1.1;
	s += (vec2(noise(s * 0.7), noise(s * 0.7 + 7.0)) - 0.5) * 0.5;
	vec2 f = fract(s);
	return hash(floor(s) + vec2(f.x > f.y ? 0.37 : 0.0));
}

float triplanar(sampler2D tex, vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	return texture(tex, p.zy).r * w.x + texture(tex, p.xz).r * w.y + texture(tex, p.xy).r * w.z;
}

void fragment() {
	vec3 color = albedo.rgb;
	float n1 = noise(world_pos.xz * 0.9);
	float n2 = noise(world_pos.xz * 4.0);
	if (kind == 1) {
		if (patches > 0.0) {
			color = mix(color, albedo3.rgb, smoothstep(0.55, 0.62, n1 * 0.75 + n2 * 0.25) * patches);
		}
		float ragged = ((n2 - 0.5) * 0.55 + (noise(world_pos.xz * 11.0) - 0.5) * 0.25) * ragged_edge;
		color = mix(color, albedo2.rgb, smoothstep(0.46, 0.54, COLOR.r + ragged));
		color = mix(color, albedo2.rgb * 0.62, smoothstep(0.46, 0.54, COLOR.g + ragged * 0.6));
	} else if (kind == 2) {
		float edge = COLOR.r;
		color = mix(albedo2.rgb, color, smoothstep(0.25, 0.85, edge));
		float flow = noise(vec2(world_pos.x * 1.5 + world_pos.z * 1.5, world_pos.x * 5.0 - world_pos.z * 5.0) * 0.8);
		float foam = max(step(0.93, edge + (n2 - 0.5) * 0.2), step(0.82, flow) * step(0.62, n2) * 0.7);
		color = mix(color, albedo3.rgb, foam * foam_amount);
	}
	if (facets > 0.0 && kind != 0) {
		color *= 1.0 + (facet(world_pos.xz) - 0.5) * facets;
	}
	stroke = 0.5;
	if (brush > 0.0) {
		stroke = triplanar(brush_tex, rest_pos * 0.85, world_normal);
		float fine = triplanar(brush_tex, rest_pos * 2.7 + vec3(0.37), world_normal);
		float s = (stroke - 0.5) * 1.3 + (fine - 0.5) * 0.7;
		color *= 1.0 + s * brush;
		color = mix(color, color * mix(vec3(0.82, 0.95, 1.2), vec3(1.2, 1.04, 0.78), stroke), brush);
	}
	color *= 1.0 - ground_grad * (1.0 - smoothstep(-0.1, 1.7, world_pos.y)) * (kind == 0 ? 1.0 : 0.0);
	color += color * top_light * smoothstep(0.35, 0.95, world_normal.y) * (kind == 0 ? 1.0 : 0.0);
	if (sheen > 0.0) {
		vec3 r = reflect(-VIEW, NORMAL);
		float up = (INV_VIEW_MATRIX * vec4(r, 0.0)).y;
		float band = band_mode == 1 ? step(0.25, up) - step(up, -0.25) : smoothstep(-0.5, 0.7, up) * 2.0 - 1.0;
		color *= 1.0 + band * sheen;
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
	EMISSION = color * emission;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float k;
		if (band_mode == 1) {
			float v = ndl * smoothstep(0.35, 0.65, ATTENUATION);
			float soft = max(fwidth(v), 0.01);
			k = smoothstep(0.08 - soft, 0.08 + soft, v) * 0.72 + smoothstep(0.66 - soft, 0.66 + soft, v) * 0.28;
		} else if (band_mode == 2) {
			k = smoothstep(-0.15, 0.85, ndl + (stroke - 0.5) * 0.7) * mix(0.0, 1.0, ATTENUATION);
		} else {
			k = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0) * ATTENUATION;
		}
		DIFFUSE_LIGHT += mix(shade_tint, light_tint, k);
		if (spec > 0.0) {
			float h = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), spec_power);
			h = mix(h, smoothstep(0.45, 0.55, h), spec_hard);
			SPECULAR_LIGHT += light_tint * h * spec * step(0.5, ATTENUATION);
		}
		if (rim > 0.0) {
			float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			f = band_mode == 1 ? smoothstep(0.62, 0.68, f) : pow(f, 3.0);
			SPECULAR_LIGHT += rim_color * f * rim * clamp(ndl + 0.6, 0.0, 1.0);
		}
	} else {
		float d = band_mode == 1 ? step(0.1, ndl) : clamp(ndl * 0.7 + 0.3, 0.0, 1.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * d;
	}
}
