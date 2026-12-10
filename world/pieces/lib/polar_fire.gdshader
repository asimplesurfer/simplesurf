// Llamas de las fogatas del público polar: colores planos, sin luz (brillan
// solas: al atardecer y de noche se ven encendidas), que titilan y se mecen.
// Sin contorno (es una cosa del mapa).
// UV2.x: 0 llama de afuera (naranja), 0.5 la del medio, 1 la de adentro
// (amarilla). UV.y: qué tan arriba está el vértice en su llama (0 en la
// base, 1 en la punta: la punta es lo que más se mueve).
// INSTANCE_CUSTOM.z: fase (así las fogatas no titilan juntas).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Qué tan encendidas se ven: de día un poco menos (el sol las lava).
uniform float bright = 1.0;

varying float v_part;

void vertex() {
	float ph = INSTANCE_CUSTOM.z * 6.2831;
	float k = UV.y;
	float flick = 0.86 + 0.12 * sin(TIME * 9.0 + ph + VERTEX.x * 9.0) + 0.06 * sin(TIME * 21.0 + ph * 2.0);
	VERTEX.y *= mix(1.0, flick, k);
	VERTEX.x += sin(TIME * 6.0 + ph + VERTEX.z * 6.0) * 0.07 * k;
	VERTEX.z += cos(TIME * 5.0 + ph * 1.3 + VERTEX.x * 6.0) * 0.05 * k;
	v_part = UV2.x;
}

void fragment() {
	// Los colores van tal cual (como los focos de las guirnaldas): pasados a
	// lineal quedaban rojo oscuro.
	vec3 col = v_part > 0.75 ? vec3(1.0, 0.94, 0.58) : (v_part > 0.25 ? vec3(1.0, 0.7, 0.16) : vec3(1.0, 0.44, 0.08));
	ALBEDO = col * bright;
}
