shader_type canvas_item;

// Viñeta mezclada encima: no copia la pantalla (el contraste y la saturación van en el Environment).
uniform float vignette = 0.28;

void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, vignette * smoothstep(0.35, 0.85, distance(SCREEN_UV, vec2(0.5))));
}
