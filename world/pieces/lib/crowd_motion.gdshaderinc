// Movimiento del público (lo comparten el cuerpo y el contorno, así el
// contorno acompaña). c = INSTANCE_CUSTOM (ver crowd.gdshader).
// UV.x es un número entero que junta tres datos (ver BeachCrowd._vertex):
//   UV.x % 4: qué se mueve: 1 mano izquierda, 2 mano derecha, 3 bandera.
//   (UV.x / 4) % 2: 1 si es de la cintura para arriba (gira con la mirada
//     aunque la persona esté sentada).
//   UV.x / 8: algo que no todos llevan (ver crowd_shown): 1 anteojos de sol,
//     2 collar de flores, 3 flash de la cámara, 4 pelo (los pelados no),
//     5 rodete, 6 colita.
// UV.y: cuánto se mueve.
//
// La gente está tranquila (manos abajo, un vaivén) y se entusiasma cuando un
// surfista pasa cerca: levanta las manos, las agita y salta. Si el que pasa
// está haciendo un truco, más. En la tribuna además hacen "la ola". Todos
// miran (giran el cuerpo, o la cabeza si están sentados) al surfista más
// cercano.

// Cuánto salta el cuerpo entero (0 = sentados, cosas quietas).
uniform float jump = 0.0;
// Surfistas: xyz = posición, w = ganas que despierta (1 pasando, 2 con truco).
// Los pone CrowdDirector en cada cuadro.
uniform vec4 riders[8];
uniform int rider_count = 0;
// Cuánto bajan las manos al estar tranquilos (x: hacia adentro, y: abajo).
uniform vec2 hand_rest = vec2(0.15, 1.1);
// La ola de la tribuna: xy = dirección a lo largo de la tribuna, z = fuerza.
uniform vec3 ola = vec3(0.0);
// Todo el público enloquecido, esté donde esté el surfista (modo trucos: un
// combo grande o un trucazo): 0 nada, 1 alentando, 2 con todo.
uniform float fever = 0.0;
// Mirar al surfista más cercano: cuánto puede girar como mucho (rad; 0 = no
// gira), alrededor de qué eje vertical (xz en el modelo) y si gira entera
// (parados) o solo de la cintura para arriba (sentados).
uniform float turn_max = 0.0;
uniform vec2 turn_pivot = vec2(0.0);
uniform float turn_all = 0.0;
// Centro de la cabeza (en el modelo): ahí se esconde lo que alguien no lleva.
uniform vec3 head_pos = vec3(0.0, 1.8, 0.0);

// Un número al azar fijo de cada persona (0..1), distinto para cada `k`.
float crowd_hash(vec4 c, float k) {
	return fract(sin(dot(c.xyz, vec3(12.9898, 78.233, 45.164)) + k * 17.31) * 43758.5453);
}

// 0 = tranquilo, 1 = alentando, más de 1 = con todo. `look`: hacia dónde
// queda el surfista más cercano (xy, en el mundo) y a qué distancia (z).
float crowd_excite(vec3 origin, out vec3 look) {
	float e = 0.0;
	float best = 1e9;
	for (int i = 0; i < 8; i++) {
		if (i >= rider_count) {
			break;
		}
		float d = distance(origin.xz, riders[i].xz);
		best = min(best, d);
		e = max(e, smoothstep(60.0, 16.0, d) * riders[i].w);
	}
	e = max(e, fever);
	// Dirección: un promedio que pesa mucho más al más cercano (si dos pasan
	// casi a la par, la mirada pasa de uno al otro sin saltar).
	vec2 sum = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		if (i >= rider_count) {
			break;
		}
		vec2 d = riders[i].xz - origin.xz;
		float l = max(length(d), 0.01);
		sum += d / l * exp(-(l - best) / 8.0);
	}
	look = vec3(sum, best);
	if (ola.z > 0.0) {
		float along = dot(origin.xz, ola.xy);
		e = max(e, ola.z * smoothstep(0.75, 1.0, sin(TIME * 1.4 - along * 0.35)));
	}
	return e;
}

// Cuánto gira (rad) para mirar al surfista más cercano. `model`: la matriz de
// la persona (su +Z es para donde mira sin girar).
float crowd_turn(vec3 look, mat4 model) {
	if (turn_max <= 0.0 || dot(look.xy, look.xy) < 1e-6) {
		return 0.0;
	}
	vec2 f = normalize(model[2].xz);
	vec2 r = normalize(model[0].xz);
	float a = atan(dot(look.xy, r), dot(look.xy, f));
	// Si están todos muy lejos, vuelve de a poco a mirar la pista.
	return clamp(a, -turn_max, turn_max) * smoothstep(170.0, 90.0, look.z);
}

// true si esta persona lleva la pieza `opt` (y el flash, si está saltando
// justo ahora: `flash` = 1).
bool crowd_shown(int opt, vec4 c, float e, float time, out float flash) {
	flash = 0.0;
	if (opt == 1) {
		return crowd_hash(c, 1.0) < 0.3;
	}
	if (opt == 2) {
		return crowd_hash(c, 2.0) < 0.2;
	}
	if (opt == 3) {
		// Cada fotógrafo saca una foto cada tanto mientras pasa alguien.
		float t = fract(time * (0.5 + 0.55 * crowd_hash(c, 3.0)) + crowd_hash(c, 4.0));
		flash = step(t, 0.07) * step(0.3, e);
		return flash > 0.5;
	}
	if (opt == 4) {
		return crowd_hash(c, 5.0) > 0.28;
	}
	if (opt == 5) {
		return crowd_hash(c, 6.0) < 0.5;
	}
	if (opt == 6) {
		return crowd_hash(c, 6.0) >= 0.5;
	}
	return true;
}

// Mueve un vértice (y su normal): lo que no lleva, las manos, la bandera,
// el giro para mirar y el salto. `flash` = 1 si es el flash encendido.
void crowd_pose(inout vec3 v, inout vec3 n, vec2 uv, vec4 c, vec3 origin, mat4 model, float time,
		out float flash) {
	vec3 look;
	float excite = crowd_excite(origin, look);
	float e = clamp(excite, 0.0, 1.0);
	float hype = clamp(excite - 1.0, 0.0, 1.0);
	int code = int(uv.x + 0.5);
	int move = code % 4;
	bool upper = (code / 4) % 2 == 1;
	int opt = code / 8;
	flash = 0.0;
	if (opt > 0 && !crowd_shown(opt, c, e, time, flash)) {
		// No lo lleva: queda chiquito adentro de la cabeza (no se ve).
		v = head_pos;
		return;
	}
	// Dos ritmos fijos (tranquilo y alentando) que se mezclan: si el ritmo
	// dependiera de las ganas, que cambian todo el tiempo, multiplicado por el
	// reloj daría saltos de fase (manos que tiemblan y se agitan raro).
	float phase = c.z * 6.2831;
	float t_calm = time * (1.4 + c.w * 0.8) + phase;
	float t_cheer = time * (3.2 + c.w * 1.6) + phase;
	// Manos: tranquilos, abajo al costado del cuerpo; alentando, arriba y
	// agitándolas (subiendo y abriéndose).
	if (move == 1 || move == 2) {
		float side = move == 2 ? 1.0 : -1.0;
		float rest = 1.0 - e;
		v.x -= side * hand_rest.x * rest * uv.y;
		v.y -= hand_rest.y * rest * uv.y;
		float wave = mix(sin(t_calm * 2.0 + side * 1.3), sin(t_cheer * 2.0 + side * 1.3), e);
		v.x += side * wave * (0.02 + 0.1 * e) * uv.y;
		v.y += (wave * 0.5 + 0.5) * (0.02 + 0.12 * e + 0.08 * hype) * uv.y;
	}
	// Banderas: flamean con el viento.
	if (move == 3) {
		v.z += sin(time * 7.0 + c.z * 6.2831 + uv.y * 3.0) * 0.12 * uv.y;
	}
	// Mirar al surfista más cercano.
	if (turn_all > 0.5 || upper) {
		float a = crowd_turn(look, model);
		float ca = cos(a);
		float sa = sin(a);
		vec2 p = v.xz - turn_pivot;
		v.xz = turn_pivot + vec2(p.x * ca + p.y * sa, -p.x * sa + p.y * ca);
		n.xz = vec2(n.x * ca + n.z * sa, -n.x * sa + n.z * ca);
	}
	// Saltos de festejo (los que están parados): cuando pasa alguien cerca
	// salta la mayoría (los que tienen más ganas, más alto); con un truco,
	// todos. Los más entusiastas saltan de vez en cuando aunque no pase nadie.
	float jumper = max(smoothstep(0.15, 0.55, c.w) * e, hype);
	float eager = step(0.78, c.w) * smoothstep(0.6, 0.9, sin(time * 0.45 + phase * 3.0));
	jumper = max(jumper, eager * 0.8);
	float hop = fract(time * (1.2 + c.w * 0.6) + c.z * 3.7);
	float air = clamp(hop / 0.6, 0.0, 1.0);
	v.y += jump * 4.0 * air * (1.0 - air) * (0.4 + 0.4 * c.w + 0.15 * hype) * jumper;
}
