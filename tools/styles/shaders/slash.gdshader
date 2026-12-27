shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_opaque;

// Estela del tajo (variante con transparencia). UV.x = avance del arco, UV.y = borde exterior.
uniform vec4 core : source_color = vec4(1.0, 0.97, 0.8, 1.0);
uniform vec4 tail : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform float strength = 1.6;

void fragment() {
	ALBEDO = mix(tail.rgb, core.rgb, smoothstep(0.45, 0.9, UV.y) * smoothstep(0.2, 0.9, UV.x)) * strength;
	ALPHA = smoothstep(0.0, 0.7, UV.x) * smoothstep(0.0, 0.75, UV.y);
}
