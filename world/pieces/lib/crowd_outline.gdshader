// Contorno negro del público (como el de los personajes): la malla un poco
// más grande, de atrás, con el mismo movimiento. Fino (grueso tapaba a la
// gente); de lejos se ensancha un poco para que siga viéndose como una línea
// (si no, parece que no tuvieran contorno). El flash de las cámaras no lleva
// contorno.
shader_type spatial;
render_mode unshaded, cull_front;

#include "res://world/pieces/lib/crowd_motion.gdshaderinc"

uniform float width = 0.011;
// Cuánto se ensancha por metro de distancia a la cámara, y el máximo.
uniform float width_per_m = 0.00045;
uniform float max_width = 0.035;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float flash;
	crowd_pose(v, n, UV, INSTANCE_CUSTOM, origin, MODEL_MATRIX, TIME, flash);
	float far = distance(origin, (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	VERTEX = v + n * min(width + far * width_per_m, max_width);
	if (int(UV.x + 0.5) / 8 == 3) {
		VERTEX = head_pos;
	}
}

void fragment() {
	ALBEDO = vec3(0.0);
}
