shader_type canvas_item;

// Acabado sobre la imagen ya hecha: color y viñeta.
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform float vignette = 0.0;

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(vec3(lum), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	c *= 1.0 - vignette * smoothstep(0.35, 0.85, distance(UV, vec2(0.5)));
	COLOR = vec4(c, 1.0);
}
