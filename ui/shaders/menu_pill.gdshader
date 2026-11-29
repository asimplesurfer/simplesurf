shader_type canvas_item;
// Píldora de vidrio que marca la opción elegida del menú de pausa: adentro un
// vidrio claro (lila a la izquierda, durazno a la derecha), un borde fino y
// brillante, y un resplandor suave alrededor que respira despacio.
//
// Se dibuja en un rectángulo más grande que la píldora (`glow` de cada lado)
// para que el resplandor tenga lugar.

// Tamaño del rectángulo (con el margen del resplandor), en píxeles del menú.
uniform vec2 rect_size = vec2(400.0, 112.0);
// Margen de cada lado para el resplandor.
uniform float glow = 26.0;
// Para aparecer y desaparecer.
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// Color del lado izquierdo y del derecho (el vidrio, el borde y el brillo).
uniform vec3 cool : source_color = vec3(0.80, 0.72, 1.0);
uniform vec3 warm : source_color = vec3(1.0, 0.85, 0.55);

// Distancia (con signo) a un rectángulo de esquinas redondeadas.
float round_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// `top` encima de `under` (colores comunes, sin premultiplicar).
vec4 over(vec4 under, vec4 top) {
	float a = top.a + under.a * (1.0 - top.a);
	vec3 rgb = (top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / max(a, 1e-4);
	return vec4(rgb, a);
}

void fragment() {
	vec2 p = (UV - 0.5) * rect_size;
	vec2 half_size = max(rect_size * 0.5 - glow, vec2(1.0));
	float d = round_box(p, half_size, half_size.y);
	float aa = max(fwidth(d), 1e-3);
	// 0 en la punta izquierda, 1 en la derecha; 1 arriba, 0 abajo.
	float x = clamp(p.x / half_size.x * 0.5 + 0.5, 0.0, 1.0);
	float top = clamp(0.5 - p.y / half_size.y * 0.5, 0.0, 1.0);
	vec3 tone = mix(cool, warm, smoothstep(0.08, 0.92, x));
	// Las puntas brillan más que el medio (como en un tubo de luz).
	float ends = pow(abs(x - 0.5) * 2.0, 3.0);
	float breathe = 0.88 + 0.12 * sin(TIME * 1.8);

	// Resplandor de afuera: uno ancho y suave y otro corto pegado al borde.
	float outside = max(d, 0.0);
	float halo = (exp(-outside / 13.0) * 0.55 + exp(-outside / 3.5) * 0.4) * (0.75 + 0.5 * ends) * breathe;
	// Se apaga del todo antes del borde del rectángulo (no se ve la caja).
	halo *= 1.0 - smoothstep(glow * 0.45, glow * 0.95, outside);
	vec4 col = vec4(tone, clamp(halo, 0.0, 1.0) * smoothstep(-aa, aa, d));

	// Vidrio: más claro arriba y contra el borde (luz que entra por el canto).
	float inside = clamp(0.5 - d / aa, 0.0, 1.0);
	float rim = exp(min(d, 0.0) / 7.0);
	vec3 glass = mix(tone, vec3(1.0), 0.45 + 0.3 * top);
	float glass_a = 0.28 + 0.12 * top + 0.22 * rim;
	col = over(col, vec4(glass, glass_a * inside));

	// Borde fino, casi blanco, que toma el color de cada lado.
	float ring = 1.0 - smoothstep(0.45, 0.45 + aa, abs(d + 0.6));
	vec3 edge = mix(tone, vec3(1.0), 0.5 + 0.3 * top);
	col = over(col, vec4(edge, ring * (0.85 + 0.15 * ends)));

	COLOR = vec4(col.rgb, col.a * alpha);
}
