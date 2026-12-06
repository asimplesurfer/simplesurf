shader_type spatial;
render_mode unshaded, cull_back;
// Pelo modelado con Blender (ver HairModels). Colores planos, como los demás
// detalles del personaje, elegidos por el color de cada vértice:
// R = sombra, G = moño o gomita, B = línea, G y B juntos = tinta negra.
// Con `outline` es el contorno (casco invertido): todo negro.
//
// Movimiento (pesos en la UV): u = cuánto sigue al pecho en vez de a la
// cabeza (así el pelo largo no se mete en el cuerpo cuando la cabeza gira) y
// v = cuánto se balancea con el resorte del pelo.

// Los colores van como los del resto de los detalles (color por vértice, sin
// pasar de sRGB a lineal), así el pelo es del mismo color que las cejas.
uniform vec3 main_color = vec3(0.13);
uniform vec3 shade_color = vec3(0.09);
uniform vec3 tie_color = vec3(1.0, 0.31, 0.55);
uniform vec3 line_color = vec3(0.06);
uniform bool outline = false;
// Cómo se movió el pecho respecto de la cabeza desde la pose de reposo (en el
// espacio de la cabeza): un giro (cuaternión) y un corrimiento.
uniform vec4 body_rot = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec3 body_move = vec3(0.0);
// Resorte del pelo: cuánto se va para atrás y de costado (radianes), girando
// en la coronilla.
uniform vec2 sway = vec2(0.0);
uniform vec3 pivot = vec3(0.0, 0.42, -0.05);
// Centro del torso y hacia dónde mira el pecho, en el espacio de la cabeza
// (el cuerpo está girado respecto de la cara; ver tools/models/hair_parts).
// Lo que cae sobre el pecho no se va para atrás (se metería en el cuerpo).
const vec3 TORSO_CENTER = vec3(-0.058, 0.0, -0.138);
const vec3 TORSO_FRONT = vec3(0.59, 0.0, 0.807);

vec3 rotate_q(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void vertex() {
	vec3 rest = VERTEX;
	// Balanceo: se gira (no se mezclan posiciones), así el pelo no se achica.
	// Lo de adelante se va soltando de a poco (en mucho espacio): con un
	// cambio brusco, el pelo se abre y se ve la cara de adentro (una raya).
	float low = 1.0 - smoothstep(-0.6, -0.25, rest.y);
	float front = low * smoothstep(-0.35, 0.25, dot(rest - TORSO_CENTER, TORSO_FRONT));
	float back_a = sway.x * UV.y * (1.0 - front);
	float side_a = sway.y * UV.y;
	vec3 d = rest - pivot;
	float c = cos(side_a);
	float s = sin(side_a);
	d = vec3(c * d.x - s * d.y, s * d.x + c * d.y, d.z);
	c = cos(back_a);
	s = sin(back_a);
	d = vec3(d.x, c * d.y - s * d.z, s * d.y + c * d.z);
	// Lo de abajo sigue al pecho: una parte del giro y del corrimiento.
	vec4 q = normalize(mix(vec4(0.0, 0.0, 0.0, 1.0), body_rot, UV.x));
	VERTEX = rotate_q(q, pivot + d) + body_move * UV.x;
}

void fragment() {
	vec3 c = main_color;
	if (outline) {
		c = vec3(0.0);
	} else {
		if (COLOR.r > 0.5) {
			c = shade_color;
		}
		if (COLOR.g > 0.5) {
			c = tie_color;
		}
		if (COLOR.b > 0.5) {
			c = line_color;
		}
		if (COLOR.g > 0.5 && COLOR.b > 0.5) {
			c = vec3(0.0);
		}
	}
	ALBEDO = c;
}
