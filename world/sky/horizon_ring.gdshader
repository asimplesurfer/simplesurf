// Siluetas del anillo de islas lejanas: sin luz, del color de la isla del
// cielo arriba y fundidas con el horizonte abajo (bruma), así parecen islas
// lejanas apoyadas sobre el mar.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://world/sky/horizon.gdshaderinc"
uniform vec3 island_color : source_color = vec3(0.42, 0.68, 0.66);
// El mar lejano con bruma (el mismo que el agua a esa distancia): la base de
// cada isla se funde con él, no con el blanco del horizonte.
uniform vec3 far_sea_color : source_color = vec3(0.4, 0.72, 0.84);

// Mapas de hielo (ver PolarSky): la nieve de las caras que dan al sol
// (island_color es entonces el tono de las caras en sombra).
uniform vec3 snow_color : source_color = vec3(0.95, 0.97, 1.0);

varying float v_far;
varying float v_up;
varying vec3 v_world;
// Anillo polar: para qué lado mira la cara (0 = el anillo de siempre) y
// cuánta nieve tiene.
varying flat float v_side;
varying flat float v_tone;

void vertex() {
	// COLOR.r: 0 = la fila de adelante (más cerca y nítida), 1 = la de atrás.
	// COLOR.g: 0 abajo, 1 arriba de la silueta.
	v_far = COLOR.r;
	v_up = COLOR.g;
	v_side = COLOR.b;
	v_tone = COLOR.a;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 h = horizon_at(v_world.xz - CAMERA_POSITION_WORLD.xz);
	vec3 top = mix(island_color, island_color * 1.25, v_up);
	float haze = mix(0.38, 0.7, v_far);
	if (v_side > 0.1) {
		// Cara de hielo, de nieve o de roca: al sol o en sombra según para
		// dónde mira (izquierda, de frente o derecha, vista desde la cámara).
		vec2 r = normalize(v_world.xz - CAMERA_POSITION_WORLD.xz);
		vec2 n = normalize(vec2(-r.y, r.x) * (v_side - 0.5) * 4.0 - r * 0.55);
		float lit = smoothstep(-0.15, 0.3, dot(n, normalize(sun_flat)));
		// Las de frente son paredes de témpano o de barrera: el hielo es claro
		// aunque no le dé el sol, más azul abajo, y arriba lleva su capa de nieve.
		float front = 1.0 - abs(v_side - 0.5) * 4.0;
		lit = max(lit, 0.5 * front);
		// v_tone: cuánta nieve tiene (poca = roca: más oscura y casi no brilla).
		top = mix(island_color * mix(0.78, 1.0, v_tone), mix(island_color, snow_color, v_tone), lit);
		top = mix(top, mix(top, island_color, 0.45), (1.0 - v_up) * front);
		top = mix(top, snow_color, smoothstep(0.76, 0.8, v_up) * front * 0.85);
		// El aire polar es más limpio: menos bruma que en el trópico.
		haze = mix(0.2, 0.46, v_far);
	}
	// Las de atrás, más metidas en la bruma del horizonte.
	vec3 col = mix(top, h, haze);
	// Abajo, la base se funde con el mar lejano (el mismo color que el agua ahí).
	vec3 sea = mix(far_sea_color, h, 0.45);
	col = mix(col, sea, (1.0 - smoothstep(0.0, 0.3, v_up)) * 0.7);
	ALBEDO = col;
}
