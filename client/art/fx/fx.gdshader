shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Todos los efectos pintados: una sola malla plana (o la cinta de la estela) y un solo material.
// La forma se dibuja aquí; los bordes se rompen con la textura de pinceladas.
uniform sampler2D brush_tex : filter_linear_mipmap, repeat_enable;

instance uniform vec4 core_color = vec4(1.0);  // colores en lineal
instance uniform vec4 mid_color = vec4(1.0);
instance uniform vec4 edge_color = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 data = vec4(0.0);        // x forma, y avance 0..1, z argumento, w semilla

varying float size;  // radio del aviso en metros

const float TAU_F = 6.28318531;

float brush_at(vec2 uv) {
	return texture(brush_tex, uv).r - 0.5;
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void vertex() {
	size = length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	int shape = int(data.x + 0.5);
	float t = data.y;
	float arg = data.z;
	float seed = data.w;
	vec2 p = UV * 2.0 - 1.0;   // -1..1
	p.y = -p.y;                // +y = adelante (suelo) o arriba (de cara a la cámara)
	float r = length(p);
	float a = atan(p.x, p.y);  // 0 = adelante
	float n = brush_at(p * 0.55 + vec2(seed, seed * 1.7));
	float fine = brush_at(p * 1.7 + vec2(seed * 3.1, seed));
	float fade = 1.0 - smoothstep(0.6, 1.0, t);
	float body = -1.0;  // distancia "hacia dentro": >0 se pinta
	float heat = 0.0;   // 0 borde, 0.5 medio, 1 núcleo
	float alpha = 1.0;

	if (shape == 0) {          // tajo: media luna que barre
		float half_arc = arg * 0.5;
		float sweep = smoothstep(0.0, 0.35, t);
		float along = (a + half_arc) / max(arg, 0.001);      // 0..1 de un extremo al otro
		float tail = smoothstep(0.3, 1.0, t);
		float visible_part = min(along - tail * 0.9, sweep * 1.05 - along);
		float taper = sin(clamp(along, 0.0, 1.0) * 3.14159) * 0.8 + 0.2;
		float width = 0.42 * taper * smoothstep(0.0, 0.5, along + 0.15);
		float strokes = brush_at(vec2(along * 0.35, r * 2.4) + seed);
		body = min(min(r - (0.96 - width) + strokes * 0.16, 0.96 - r + fine * 0.05), visible_part * 0.6 + strokes * 0.12);
		if (arg >= TAU_F - 0.01) {
			body = min(r - 0.62 + strokes * 0.25, 0.96 - r + fine * 0.06) - tail * 0.2;
		}
		heat = smoothstep(0.96 - width, 0.93, r + strokes * 0.2) * (0.35 + 0.65 * smoothstep(0.0, 1.0, along));
	} else if (shape == 1) {   // estela de la espada: UV.x = antigüedad, UV.y = base a punta
		float strokes = brush_at(vec2(UV.x * 0.8, UV.y * 2.6) + seed);
		body = min(UV.y - 0.12 - UV.x * 0.75 + strokes * 0.5, 0.98 - UV.y + fine * 0.05);
		heat = smoothstep(0.35, 0.95, UV.y + strokes * 0.3) * (1.0 - UV.x);
		fade = 1.0;
	} else if (shape == 2) {   // impacto: estrella de pinceladas
		float grow = 1.0 - pow(1.0 - min(t * 3.0, 1.0), 3.0);
		float spikes = pow(abs(sin(a * 4.0 + seed * 9.0)), 3.0) * 0.55 + pow(abs(sin(a * 7.0 + seed * 4.0)), 8.0) * 0.3;
		float reach = grow * (0.32 + spikes + n * 0.35);
		body = reach - r - smoothstep(0.4, 1.0, t) * (0.35 + fine * 0.3);
		heat = 1.0 - smoothstep(0.1, max(reach, 0.01) * 0.85, r);
	} else if (shape == 3) {   // polvo: nubecilla
		float puff = 0.35 + 0.55 * sqrt(t);
		body = puff - r + n * 0.55 + fine * 0.25 - smoothstep(0.45, 1.0, t) * 0.5;
		heat = smoothstep(-0.4, 0.6, p.y + n) * 0.7;
		alpha = 0.85;
	} else if (shape == 4) {   // grietas en el suelo
		float grow = min(t * 8.0, 1.0);
		float crack = -1.0;
		for (int i = 0; i < 7; i++) {
			float angle = (float(i) + brush_at(vec2(float(i) * 0.13, seed)) * 0.9) * TAU_F / 7.0;
			vec2 dir = vec2(sin(angle), cos(angle));
			vec2 side = vec2(dir.y, -dir.x);
			vec2 knee = dir * 0.45 + side * brush_at(vec2(seed, float(i) * 0.29)) * 0.45;
			float d = min(segment(p, vec2(0.0), knee * grow), segment(p, knee * grow, dir * 0.93 * grow));
			crack = max(crack, 0.055 * (1.0 - smoothstep(0.1, 0.95, r)) + 0.012 - d + fine * 0.02);
		}
		body = max(crack, 0.16 * grow - r + n * 0.12);
		heat = (1.0 - smoothstep(0.0, 0.5, r)) * (1.0 - smoothstep(0.1, 0.45, t));
		fade = 1.0 - smoothstep(0.75, 1.0, t);
	} else if (shape == 5) {   // onda: anillo que crece
		float grow = 1.0 - pow(1.0 - t, 3.0);
		float outer = 0.15 + 0.8 * grow;
		float width = 0.2 * (1.0 - t) + 0.03;
		float strokes = brush_at(vec2(a / TAU_F * 3.0, r * 1.5) + seed);
		body = min(outer + fine * 0.07 - r, r - (outer - width) + strokes * 0.2);
		heat = smoothstep(outer - width, outer - 0.02, r);
	} else if (shape == 6) {   // aura: llamaradas que suben (de cara a la cámara)
		float rise = arg;       // segundos
		float column = brush_at(vec2(p.x * 1.6 + seed, (p.y - rise * 1.5) * 0.35));
		float flame = brush_at(vec2(p.x * 3.3, (p.y - rise * 2.4) * 0.8) + seed);
		float height = (p.y + 1.0) * 0.5;
		float side = 0.62 - height * 0.25 + flame * 0.35;
		// Dos cortinas a los lados: el personaje queda despejado en el centro.
		body = min(side - abs(p.x), abs(p.x) - 0.3 - column * 0.5 + height * 0.1);
		body = min(body, 0.55 + column * 1.3 - height);
		heat = (1.0 - height) * 0.8 + flame * 0.5;
		fade = min(t * 8.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, t));
		alpha = 0.9 * smoothstep(0.0, 0.12, height);
	} else if (shape == 7) {   // mancha de sangre
		float grow = min(t * 10.0, 1.0);
		float blot = (0.3 + n * 0.6 + pow(abs(sin(a * 3.0 + seed * 7.0)), 6.0) * 0.25) * grow - r;
		for (int i = 0; i < 6; i++) {
			float angle = float(i) * 1.9 + seed * 11.0;
			vec2 c = vec2(sin(angle), cos(angle)) * (0.55 + 0.3 * fract(seed * 13.0 + float(i) * 0.37)) * grow;
			blot = max(blot, 0.05 + 0.06 * fract(float(i) * 0.61 + seed) - length(p - c) + fine * 0.05);
		}
		body = blot;
		heat = smoothstep(0.0, 0.2, blot) * 0.5 + max(n, 0.0) * 0.4;
		fade = 1.0 - smoothstep(0.7, 1.0, t);
		alpha = 0.92;
	} else if (shape == 8) {   // bloqueo: escudo hexagonal
		vec2 q = abs(p);
		float hex = max(q.x * 0.866 + q.y * 0.5, q.y);
		float grow = 0.55 + 0.4 * (1.0 - pow(1.0 - min(t * 4.0, 1.0), 3.0));
		float rim = min(grow + fine * 0.06 - hex, hex - (grow - 0.17) + n * 0.12);
		float inner = min(grow - 0.3 - hex + n * 0.3, 0.3 - t);
		body = max(rim, inner);
		heat = rim > 0.0 ? smoothstep(grow - 0.17, grow - 0.04, hex) : 0.35;
		alpha = rim > 0.0 ? 1.0 : 0.6;
	} else if (shape == 9) {   // parry: cruz de cuatro puntas y anillo
		float grow = 1.0 - pow(1.0 - min(t * 4.0, 1.0), 3.0);
		vec2 q = abs(p);
		float star = 0.95 * grow - (pow(q.x, 0.5) + pow(q.y, 0.5)) * (1.0 + t * 0.8) * 0.82 + n * 0.14;
		float ring_r = 0.25 + 0.65 * grow;
		float ring = min(ring_r + fine * 0.05 - r, r - ring_r + 0.1 * (1.0 - t) + n * 0.08);
		body = max(star * 0.6, ring);
		heat = star > 0.0 ? 1.0 - smoothstep(0.1, 0.6, r) * 0.6 : 0.45;
	} else if (shape == 10) {  // enemigo abierto: cuatro puntas que aprietan
		float pulse = 0.5 + 0.5 * sin(arg * 7.0);
		float best = -1.0;
		for (int i = 0; i < 4; i++) {
			float angle = float(i) * TAU_F / 4.0 + TAU_F / 8.0;
			vec2 dir = vec2(sin(angle), cos(angle));
			float along = dot(p, dir) - 0.34 - pulse * 0.1;
			float side = abs(dot(p, vec2(dir.y, -dir.x)));
			best = max(best, min(min(along, 0.55 - along), along * 0.75 + 0.02 - side) + fine * 0.035);
		}
		body = best;
		heat = smoothstep(0.02, 0.12, best);
		fade = min(t * 20.0, 1.0) * (1.0 - smoothstep(0.92, 1.0, t));
	} else if (shape >= 11 && shape <= 13) {  // aviso en el suelo: 11 círculo, 12 cono, 13 línea
		float inside;
		float progress;
		if (shape == 11) {
			inside = 0.97 - r;
			progress = r;
		} else if (shape == 12) {
			inside = min(0.97 - r, (arg * 0.5 - abs(a)) * r);
			progress = r;
		} else {
			inside = min(1.0 - abs(p.x), 1.0 - abs(p.y)) * max(arg, 0.3);
			progress = (p.y + 1.0) * 0.5;
		}
		// El borde va en proporción al radio: en un aviso enorme (una andanada) se afina para no pasar de ~15 cm.
		float thin = shape == 13 ? 1.0 : min(1.0, 2.0 / max(size, 0.01));
		inside += fine * 0.04 * thin;
		float border = min(inside, (0.075 + n * 0.05) * thin - inside);
		float filled = min(inside, t - progress + n * 0.12);
		body = max(border, inside);
		heat = border > 0.0 ? 0.55 : 0.0;
		alpha = border > 0.0 ? 0.95 : (filled > 0.0 ? 0.55 : 0.25);
		fade = 1.0;
	} else if (shape == 14) {  // gota, chispa o esquirla (alargada en x)
		body = 1.0 - length(p * vec2(1.0, 1.15)) + fine * 0.6 - t * t * 0.6;
		heat = smoothstep(0.2, 0.8, body);
	} else if (shape == 15) {  // estocada: punta larga hacia delante
		float grow = 1.0 - pow(1.0 - min(t * 4.0, 1.0), 3.0);
		float along = (p.y + 1.0) * 0.5;
		float strokes = brush_at(vec2(p.x * 1.8, along * 0.4) + seed);
		float width = 0.8 * (1.0 - along / max(grow, 0.01)) * smoothstep(0.0, 0.45, along) + 0.02;
		body = min(width - abs(p.x) + strokes * 0.3, grow - along);
		body = min(body, along - smoothstep(0.35, 1.0, t) + strokes * 0.2);
		heat = 1.0 - smoothstep(0.0, max(width, 0.02), abs(p.x));
	}

	float aa = max(fwidth(body), 0.004);
	float mask = smoothstep(-aa, aa, body);
	if (mask * fade <= 0.01) {
		discard;
	}
	// Tres tonos planos con borde roto, como a brocha; el filo oscuro separa del fondo.
	float h = heat + n * 0.35 + fine * 0.2;
	vec3 color = mix(edge_color.rgb, mid_color.rgb, smoothstep(0.18, 0.3, h));
	color = mix(color, core_color.rgb, smoothstep(0.62, 0.72, h));
	if (shape != 11 && shape != 12 && shape != 13) {
		color = mix(edge_color.rgb, color, smoothstep(0.0, 0.035, body));
	}
	color *= 1.0 + fine * 0.22;
	ALBEDO = color;
	ALPHA = mask * fade * alpha;
}
