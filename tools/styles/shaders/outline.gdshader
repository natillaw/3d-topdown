shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

// Casco invertido con grosor en píxeles, igual a cualquier distancia o zoom.
uniform vec4 color : source_color = vec4(0.1, 0.05, 0.08, 1.0);
uniform float width = 1.5;

void vertex() {
	float per_pixel = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	// CUSTOM1 = normal soldada en reposo; en mallas con huesos se compensa con la animada.
	vec3 dir = normalize(CUSTOM1.xyz * 0.35 + NORMAL);
	VERTEX += dir * width * per_pixel;
}

void fragment() {
	ALBEDO = color.rgb;
}
