shader_type canvas_item;
// Fondo de "Elegí tu surfista": el mar visto desde arriba, celeste claro
// arriba y más profundo abajo, con manchas de luz que se mueven despacio
// (como el sol en el agua baja).

uniform vec3 shallow : source_color = vec3(0.47, 0.82, 0.95);
uniform vec3 deep : source_color = vec3(0.12, 0.52, 0.8);
uniform vec3 glint : source_color = vec3(0.85, 0.97, 1.0);
// Ancho / alto de la pantalla (para que las manchas no se estiren).
uniform float aspect = 1.7778;

// Ondas cruzadas que se deforman entre sí: donde se suman queda la luz.
float sun_net(vec2 p, float t) {
	float a = sin(p.x * 3.1 + sin(p.y * 2.3 + t * 0.31) * 1.4 + t * 0.17);
	float b = sin(p.y * 4.3 + sin(p.x * 1.9 - t * 0.23) * 1.6 - t * 0.21);
	float c = sin((p.x + p.y) * 2.7 + sin(p.x * 1.3 + t * 0.19) * 1.2);
	return (a + b + c) / 3.0;
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y) * 2.6;
	float l = sun_net(p, TIME);
	vec3 col = mix(shallow, deep, smoothstep(0.0, 1.0, UV.y));
	// Manchas de luz (más arriba, donde el agua es clara) y zonas apenas más
	// oscuras entre ellas.
	col = mix(col, glint, smoothstep(0.3, 0.95, l) * 0.22 * (1.0 - UV.y * 0.55));
	col *= 1.0 - 0.05 * smoothstep(0.2, 0.9, -l);
	COLOR = vec4(col, 1.0);
}
