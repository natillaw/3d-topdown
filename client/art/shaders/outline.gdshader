shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

// Contorno de los personajes (casco invertido). Grosor en píxeles de una pantalla de 720 de alto.
uniform vec4 color : source_color = vec4(0.18, 0.08, 0.11, 1.0);
uniform float width = 1.5;
// El casco se aleja un poco de la cámara: así no sale raya donde una pieza pisa a otra
// (nariz sobre la cara, peto sobre el cuerpo), solo donde hay un salto de profundidad.
uniform float depth_bias = 0.03;

void vertex() {
	if (CUSTOM2.a > 7.5) {  // rasgos de la cara: sin contorno
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		// TANGENT lleva la normal soldada (la misma en las aristas), ya deformada por los huesos.
		vec3 n = normalize(mat3(MODELVIEW_MATRIX) * TANGENT);
		float px = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * 720.0);
		if (PROJECTION_MATRIX[3][3] == 0.0) {
			px *= -view.z;  // cámara con perspectiva
		}
		view.xy += n.xy / max(length(n.xy), 0.0001) * smoothstep(0.0, 0.25, length(n.xy)) * width * px;
		view.z -= depth_bias;
		POSITION = PROJECTION_MATRIX * view;
	}
}

void fragment() {
	ALBEDO = color.rgb;
}
