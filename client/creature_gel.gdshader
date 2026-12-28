shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_opaque, shadows_disabled;

// Gelatina del limo. Sin luces de la escena: el color es el mismo mire hacia donde mire y no se quema.
// La luz va fijada a la pantalla (arriba a la izquierda), así el brillo no se mueve con el bicho.
uniform vec4 tint : source_color;
uniform vec4 deep : source_color;
uniform vec4 edge : source_color;

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 light = normalize(vec3(-0.45, 0.6, 0.66));
	float lit = dot(n, light);
	vec3 color = mix(deep.rgb, tint.rgb, smoothstep(-0.1, 0.75, lit));
	float rim = 1.0 - smoothstep(0.22, 0.5, facing);  // borde oscuro: hace de contorno sobre la hierba
	color = mix(color, edge.rgb, rim);
	float spot = smoothstep(0.955, 0.975, dot(n, light));
	ALBEDO = mix(color, vec3(0.92, 0.98, 1.0), spot);
	ALPHA = max(max(mix(0.72, 0.88, 1.0 - facing), rim), spot);
}
