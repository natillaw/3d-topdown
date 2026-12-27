shader_type canvas_item;

// Acabado de color sobre la imagen 3D ya dibujada: contraste, saturación y viñeta.
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float saturation = 1.05;
uniform float contrast = 1.05;
uniform float vignette = 0.28;

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(vec3(lum), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	c *= 1.0 - vignette * smoothstep(0.35, 0.85, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(c, 1.0);
}
