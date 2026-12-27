shader_type spatial;
// Estela de un tajo: UV.x recorre el arco y UV.y va del interior (0) al filo (1).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform vec4 edge : source_color = vec4(1.0);
uniform float head = 0.0;      // hasta dónde llegó la espada (0..1 y algo más)
uniform float trail = 0.9;     // largo de la estela, en fracción del arco
uniform float fade = 1.0;
uniform bool reverse = false;

void fragment() {
	float x = reverse ? 1.0 - UV.x : UV.x;
	float behind = head - x;
	if (behind < 0.0 || behind > trail) {
		discard;
	}
	float tail = 1.0 - behind / trail;
	// La estela se afila: cerca de la cola solo queda el borde exterior.
	float inner = mix(0.85, 0.0, tail);
	if (UV.y < inner) {
		discard;
	}
	float rim = step(0.8, UV.y);
	float tip = 1.0 - smoothstep(0.0, 0.18, behind);
	ALBEDO = mix(color.rgb, edge.rgb, max(rim, tip * 0.7));
	float body = mix(0.2, 0.85, smoothstep(inner, 1.0, UV.y));
	ALPHA = clamp(mix(body, 1.0, rim) * (0.35 + 0.65 * tail) * fade * color.a, 0.0, 1.0);
}
