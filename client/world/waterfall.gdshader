// Lámina de una cascada: franjas de agua y espuma que bajan, con la pincelada del juego.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform vec3 water : source_color;
uniform vec3 deep : source_color;
uniform vec3 foam : source_color;

void fragment() {
	float streak = texture(brush, vec2(UV.x * 3.0, UV.y * 0.6 - TIME * 0.9)).r;
	float fine = texture(brush, vec2(UV.x * 6.0 + 0.3, UV.y * 1.3 - TIME * 1.5)).r;
	vec3 color = mix(deep, water, step(0.42, streak));
	color = mix(color, foam, max(step(0.66, fine), step(0.86 + (fine - 0.5) * 0.3, UV.y)));
	// Bordes rotos a los lados.
	if (abs(UV.x - 0.5) > 0.44 + (streak - 0.5) * 0.14 - 0.12 * (1.0 - smoothstep(0.0, 0.3, UV.y)) || UV.y < (fine - 0.35) * 0.12) {
		discard;
	}
	ALBEDO = color;
}
