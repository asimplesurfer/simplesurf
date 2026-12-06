// Tela de la meta: la bandera a cuadros que cruza la pista (atada de los dos
// postes: cae un poco en el medio y flamea) y los banderines de arriba de los
// postes (atados de un lado: flamean más en la punta). Las dos caras.
// UV.x: de una punta a la otra (0..1); UV.y: de arriba (0) a abajo (1).
shader_type spatial;
render_mode diffuse_toon, cull_disabled;

// Ancho de la tela (m): para que las olas de la tela no dependan del tamaño.
uniform float width = 40.0;
// 1: atada de las dos puntas (la bandera); 0: solo de la izquierda (banderín).
uniform float pin_both = 1.0;
// Cuánto cae en el medio y cuánto flamea (m).
uniform float sag = 0.45;
uniform float sway = 0.2;
// Cuadros (columnas y filas); con checker = 0, un color liso.
uniform float columns = 50.0;
uniform float rows = 3.0;
uniform float checker = 1.0;
uniform vec3 solid : source_color = vec3(0.94, 0.32, 0.28);

float hold(float u) {
	return mix(u, 4.0 * u * (1.0 - u), pin_both);
}

void vertex() {
	float u = UV.x;
	float h = hold(u);
	// Olas de tela: unas 2 por cada 10 m, que corren hacia un costado.
	float k = width * 1.2;
	float phase = u * k - TIME * 2.4 + UV.y * 1.3;
	VERTEX.y -= sag * 4.0 * u * (1.0 - u) * pin_both;
	VERTEX.z += sway * h * sin(phase);
	// La normal sigue a las olas (si no, la luz queda plana).
	float dz = sway * h * cos(phase) * k / width;
	NORMAL = normalize(vec3(-dz, 0.0, 1.0));
}

void fragment() {
	vec2 c = floor(vec2(UV.x * columns, UV.y * rows));
	float square = mod(c.x + c.y, 2.0);
	vec3 checks = mix(vec3(0.07), vec3(0.96), square);
	ALBEDO = mix(solid, checks, checker);
	ROUGHNESS = 0.9;
}
