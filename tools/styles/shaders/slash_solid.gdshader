shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Estela del tajo en colores planos (estilo píxel): recorte duro, sin transparencias.
uniform vec4 core : source_color = vec4(1.0, 0.97, 0.8, 1.0);
uniform vec4 tail : source_color = vec4(1.0, 0.45, 0.1, 1.0);

void fragment() {
	float body = UV.y - (1.0 - UV.x * 0.85);
	if (body < 0.0 || UV.x < 0.08) {
		discard;
	}
	ALBEDO = mix(tail.rgb, core.rgb, step(0.45, body * UV.x + UV.x * 0.3));
}
