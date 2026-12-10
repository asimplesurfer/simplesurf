shader_type spatial;
// La estela de un animal que salta (un delfín, un pingüino): rocío blanco que
// lo sigue por el arco de su salto. Solo atrás del animal: fuerte pegado a la
// cola y se va apagando; el resto del arco no se ve. El largo lo corta
// RingJumpLook para que nunca atraviese a otro animal.
// UV.x: dónde está a lo largo del salto (0 sale del agua, 1 entra).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Dónde está el animal (en UV.x del arco) y para qué lado va (1: de 0 a 1).
uniform float head = -10.0;
uniform float forward = 1.0;
// Largo de la estela (en UV.x), desde el animal hacia atrás.
uniform float tail_len = 0.45;
uniform vec3 color : source_color = vec3(0.93, 0.98, 1.0);

void fragment() {
	float u = UV.x;
	float behind = (head - u) * forward;
	float trail = 0.0;
	if (tail_len > 0.01 && behind >= 0.0 && behind < tail_len) {
		trail = pow(1.0 - behind / tail_len, 1.3);
	}
	// Granitos de rocío que corren a lo largo.
	vec2 cell = floor(vec2(u * 90.0 - TIME * 3.0, UV.y * 6.0));
	float grain = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float a = trail * (0.75 + 0.25 * grain);
	// Bordes suaves (es un tubo: de costado se ve más fino) y se apaga en las
	// puntas, donde entra al agua.
	a *= pow(abs(dot(NORMAL, VIEW)), 0.6);
	a *= smoothstep(0.0, 0.07, u) * smoothstep(1.0, 0.93, u);
	ALBEDO = color;
	ALPHA = clamp(a, 0.0, 1.0);
}
