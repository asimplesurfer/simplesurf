shader_type canvas_item;
// Tabla de surf (una shortboard) vista desde arriba, acostada con la punta a
// la derecha: marca la opción elegida del menú de pausa y del menú de
// personajes.
//
// Cubierta blanca con brillo de resina, cantos de color con un filete
// amarillo, el grip oscuro con ranuras en la cola y una sombra suave abajo: se ve como un objeto que flota
// encima del fondo, no como un recuadro.
//
// Se dibuja en un rectángulo más grande que la tabla (`pad` de cada lado) para
// que la sombra tenga lugar.

// Tamaño del rectángulo (con el margen), en píxeles del menú.
uniform vec2 rect_size = vec2(480.0, 140.0);
uniform float pad = 22.0;
uniform vec3 deck : source_color = vec3(0.98, 0.965, 0.93);
uniform vec3 rail_color : source_color = vec3(0.13, 0.62, 0.76);
uniform vec3 pinline : source_color = vec3(1.0, 0.84, 0.4);
uniform vec3 grip : source_color = vec3(0.15, 0.16, 0.24);
uniform vec3 shadow_color : source_color = vec3(0.08, 0.05, 0.16);
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// Tamaño de los detalles (sombra, filete, ranuras del grip): 1 = la tabla
// grande de la pausa; menos para tablas más chicas.
uniform float detail = 1.0;

// Ancho de la tabla (fracción del máximo) a lo largo: u = -1 en la cola,
// 1 en la punta. La punta se afina hasta terminar en punta; la cola queda
// ancha (cola cuadrada, "squash").
float profile(float u) {
	if (u >= 0.0) {
		return pow(max(1.0 - pow(u, 1.9), 0.0), 0.72);
	}
	return 1.0 - 0.42 * pow(-u, 2.4);
}

// Distancia (con signo, aproximada) al borde de la tabla de largo 2L y ancho
// máximo 2W. Las esquinas de la cola van redondeadas.
float board_sdf(vec2 p, float L, float W) {
	float u = clamp(p.x / L, -1.0, 1.0);
	float e = 0.002;
	float slope = W * (profile(clamp(u + e, -1.0, 1.0)) - profile(clamp(u - e, -1.0, 1.0))) / (2.0 * e * L);
	float side = (abs(p.y) - W * profile(u)) / sqrt(1.0 + slope * slope);
	side = max(side, p.x - L);
	float tail = -p.x - L;
	float r = W * 0.28;
	vec2 q = vec2(side, tail) + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// `top` encima de `under` (colores comunes, sin premultiplicar).
vec4 over(vec4 under, vec4 top) {
	float a = top.a + under.a * (1.0 - top.a);
	vec3 rgb = (top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / max(a, 1e-4);
	return vec4(rgb, a);
}

void fragment() {
	vec2 p = (UV - 0.5) * rect_size;
	float L = max(rect_size.x * 0.5 - pad, 1.0);
	float W = max(rect_size.y * 0.5 - pad, 1.0);
	float d = board_sdf(p, L, W);
	float aa = max(fwidth(d), 1e-3);
	float u = p.x / L;
	// -1 en el canto de arriba, 1 en el de abajo (a cualquier altura).
	float v = p.y / max(W * profile(clamp(u, -1.0, 1.0)), 1.0);

	// Sombra suave, corrida hacia abajo: la tabla flota sobre el fondo.
	float ds = board_sdf(p - vec2(0.0, 9.0 * detail), L, W);
	vec4 col = vec4(shadow_color, (1.0 - smoothstep(-8.0 * detail, 16.0 * detail, ds)) * 0.42);

	// Cubierta: con volumen (más oscura hacia el canto de abajo).
	vec3 c = deck * (1.0 - 0.1 * smoothstep(0.15, 1.0, v));

	// Grip en la cola: goma oscura con ranuras a lo largo, el frente curvo y
	// la "patada" (una barra más alta) atrás de todo. Va entre los cantos.
	float band = W * 0.13;
	float pad_front = -L * 0.77 + W * 0.12 * (1.0 - pow(p.y / W, 2.0));
	float inset = band + 3.0 * detail;
	float on_pad = (1.0 - smoothstep(pad_front - aa, pad_front + aa, p.x)) * (1.0 - smoothstep(-inset - aa, -inset + aa, d));
	float groove = smoothstep(0.55, 1.0, 0.5 + 0.5 * cos(p.y * 6.2832 / (5.0 * detail)));
	vec3 rubber = mix(grip, grip * 1.9, groove * 0.5);
	float kick = 1.0 - smoothstep(-L * 0.93 - aa, -L * 0.93 + aa, p.x);
	rubber = mix(rubber, grip * 2.3, kick * 0.6);
	c = mix(c, rubber, on_pad);

	// Brillo de la resina: una franja blanda arriba, a lo largo, y un reflejo
	// más chico y fuerte cerca de la punta.
	float gloss = exp(-pow((v + 0.5) / 0.17, 2.0));
	gloss *= smoothstep(-0.75, -0.25, u) * (1.0 - smoothstep(0.3, 0.8, u));
	gloss += exp(-pow((v + 0.35) / 0.12, 2.0) - pow((u - 0.55) / 0.08, 2.0)) * 0.8;
	c = mix(c, vec3(1.0), clamp(gloss, 0.0, 1.0) * 0.6 * (1.0 - on_pad));

	// Cantos de color (como resina teñida): más oscuros contra el borde y se
	// aclaran hacia adentro; un filete amarillo los separa de la cubierta.
	float rail = smoothstep(-band - aa * 0.5, -band + aa * 0.5, d);
	vec3 rail_shade = mix(rail_color * 1.25, rail_color * 0.8, smoothstep(-band, 0.0, d));
	rail_shade = mix(rail_shade, vec3(1.0), clamp(gloss, 0.0, 1.0) * 0.4);
	c = mix(c, rail_shade, rail);
	float pin = 1.0 - smoothstep(0.7 * detail, 0.7 * detail + aa, abs(d + band + 2.5 * detail));
	c = mix(c, pinline, pin * (1.0 - on_pad));
	// Borde: apenas más oscuro que el canto, para que se recorte del fondo.
	float edge = 1.6 * detail;
	c = mix(c, rail_color * 0.5, smoothstep(-edge - aa * 0.5, -edge + aa * 0.5, d));

	float inside = clamp(0.5 - d / aa, 0.0, 1.0);
	col = over(col, vec4(c, inside));
	COLOR = vec4(col.rgb, col.a * alpha);
}
