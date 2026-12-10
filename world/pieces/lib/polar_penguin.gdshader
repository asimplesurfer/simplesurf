// Pingüinos del público de los mapas de hielo (las mallas de PenguinModels):
// los mismos colores de la paleta y la misma luz de dibujo que
// PenguinModels.material(), sin contorno (son animales del mapa), pero se
// mueven como la gente (ver crowd_motion.gdshaderinc): miran al surfista más
// cercano y dan saltitos cuando pasa alguien cerca.
// INSTANCE_CUSTOM:
//   x: qué hace: 0 mira y salta, 0.5 camina en fila (se bambolea de una pata
//      a la otra), 1 quieto (los de panza).
//   z: fase (para que no se muevan todos juntos).
//   w: ganas (cuánto saltan).
shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform sampler2D palette : source_color, filter_nearest;

#include "res://world/pieces/lib/crowd_motion.gdshaderinc"

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	if (c.x < 0.75) {
		float phase = c.z * 6.2831;
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		if (c.x > 0.25) {
			// En fila: se bambolea de una pata a la otra (gira apenas
			// alrededor de los pies) y sube y baja un poquito.
			float step_t = TIME * 5.5 + phase;
			float rock = sin(step_t) * 0.12;
			float cr = cos(rock);
			float sr = sin(rock);
			v.xy = vec2(v.x * cr - v.y * sr, v.x * sr + v.y * cr);
			n.xy = vec2(n.x * cr - n.y * sr, n.x * sr + n.y * cr);
			v.y += abs(sin(step_t)) * 0.035;
		} else {
			vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
			vec3 look;
			float excite = crowd_excite(origin, look);
			float e = clamp(excite, 0.0, 1.0);
			float hype = clamp(excite - 1.0, 0.0, 1.0);
			// Mirar al surfista más cercano. El frente del modelo es -Z
			// (como `look_at`), al revés que la gente.
			if (turn_max > 0.0 && dot(look.xy, look.xy) > 1e-6) {
				vec2 f = -normalize(MODEL_MATRIX[2].xz);
				vec2 r = -normalize(MODEL_MATRIX[0].xz);
				float a = clamp(atan(dot(look.xy, r), dot(look.xy, f)), -turn_max, turn_max)
					* smoothstep(170.0, 90.0, look.z);
				float ca = cos(a);
				float sa = sin(a);
				v.xz = vec2(v.x * ca + v.z * sa, -v.x * sa + v.z * ca);
				n.xz = vec2(n.x * ca + n.z * sa, -n.x * sa + n.z * ca);
			}
			// Tranquilos se mecen apenas; cuando pasa alguien, saltitos (los
			// que tienen más ganas, más alto; con un truco, todos).
			v.x += sin(TIME * 1.7 + phase) * 0.02 * v.y;
			float jumper = max(smoothstep(0.1, 0.5, c.w) * e, hype);
			float hop = fract(TIME * (1.7 + c.w * 0.9) + c.z * 3.7);
			float air = clamp(hop / 0.5, 0.0, 1.0);
			v.y += 4.0 * air * (1.0 - air) * (0.1 + 0.12 * c.w + 0.06 * hype) * jumper;
		}
		VERTEX = v;
		NORMAL = n;
	}
}

void fragment() {
	ALBEDO = texture(palette, UV).rgb;
	ROUGHNESS = 0.8;
}
