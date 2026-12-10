// Cielo tropical (estilo Hawái), todo procedural:
// degradé turquesa, brillo cálido en el horizonte, sol con halo, nubes tipo
// cúmulo de dos tonos (estilo toon, como los personajes) que se mueven
// despacio, e islas volcánicas en el horizonte.
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.36, 0.62, 0.92);
uniform vec3 sky_color : source_color = vec3(0.58, 0.82, 0.98);
// Igual al color de la niebla del Environment, para que no se note el borde.
#include "res://world/sky/horizon.gdshaderinc"
uniform vec3 glow_color : source_color = vec3(1.0, 0.8, 0.74);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.88);
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_shade : source_color = vec3(0.84, 0.84, 0.98);
uniform vec3 cloud_warm : source_color = vec3(1.0, 0.9, 0.86);
uniform vec3 island_color : source_color = vec3(0.42, 0.68, 0.66);
uniform vec3 island_far_color : source_color = vec3(0.7, 0.8, 0.88);
uniform vec3 ocean_color : source_color = vec3(0.4, 0.72, 0.84);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_speed = 0.008;
// Rayo a lo lejos (tormenta): azimut, semilla del zigzag y brillo (0 = no hay).
uniform float bolt_az = 0.0;
uniform float bolt_seed = 0.0;
uniform float bolt_strength = 0.0;
uniform vec3 bolt_color : source_color = vec3(0.92, 0.95, 1.0);
// Noche: estrellas (0 = de día) y luna en lugar de sol (disco frío, con
// sombra de cuarto creciente y sin halo cálido).
uniform float stars = 0.0;
uniform float moon = 0.0;
// Bajo un techo de selva (ver JungleCanopyPiece): de lejos no hay horizonte,
// solo selva que se pierde en la bruma. El cielo de abajo (hasta forest_top
// de altura, que es lo que se ve entre los troncos) se va a forest_color; el
// de arriba (el que se ve por los agujeros de las hojas) queda como es.
uniform float forest = 0.0;
uniform vec3 forest_color : source_color = vec3(0.1, 0.15, 0.1);
uniform float forest_top = 0.7;
// Mapas de hielo (ver PolarSky). polar: 1 = las siluetas lejanas son montañas
// nevadas y témpanos (las dibuja el anillo: world/sky/horizon.gd), con
// island_color en las caras en sombra e island_snow_color en las que dan al
// sol. El cielo solo guarda estos dos valores: el que los usa es Horizon.
uniform float polar = 0.0;
uniform vec3 island_snow_color : source_color = vec3(0.95, 0.97, 1.0);
// Aurora (de noche en los mapas de hielo): cuánto se ve (0 = no hay), el
// verde de abajo de las cortinas y el violeta en que se pierden arriba.
uniform float aurora = 0.0;
uniform vec3 aurora_color : source_color = vec3(0.2, 1.0, 0.58);
uniform vec3 aurora_top_color : source_color = vec3(0.62, 0.3, 0.95);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return v;
}

// Corrimiento (en azimut) del zigzag del rayo a la altura y.
float bolt_jag(float y, float seed) {
	float k = y * 16.0;
	float i = floor(k);
	float a = hash(vec2(i, seed)) - 0.5;
	float b = hash(vec2(i + 1.0, seed)) - 0.5;
	return mix(a, b, fract(k)) * 0.06;
}

// Distancia angular entre dos azimuts.
float az_dist(float a, float b) {
	return abs(mod(a - b + 3.14159265, 6.28318531) - 3.14159265);
}

// Un volcán: cono redondeado centrado en el azimut c, de ancho w y alto h.
float volcano(float az, float c, float w, float h) {
	float d = abs(mod(az - c + 3.14159265, 6.28318531) - 3.14159265) / w;
	return h * pow(max(1.0 - d * d, 0.0), 1.6);
}

// Una cortina de la aurora: una lámina parada sobre una línea que serpentea
// (a `dist` hacia `dir`, medido en alturas del borde de abajo de la aurora),
// que va de la altura 1 a la AURORA_TOP. Visto desde arriba, el rayo de la
// mirada es una recta que se aleja: se recorre en unos pocos tramos la franja
// donde puede estar la cortina y, donde la cruza, se mira a qué altura va el
// rayo ahí (eso dice el color: verde abajo, violeta arriba). Así los pliegues
// se tapan unos a otros y los que se ven de canto brillan más, como en una
// aurora de verdad. Los tramos dependen solo de hacia qué lado se mira (no de
// la altura): por eso los bordes salen parejos, sin dientes.
// (TIME solo se puede leer en sky(): por eso viaja como `time`.)
const float AURORA_TOP = 3.6;
const int AURORA_STEPS = 8;
// Cuánto se aparta la línea de la cortina de su recta (los pliegues).
const float AURORA_REACH = 3.3;

float curtain_line(vec2 p, vec2 dir, float dist, float phase, float time) {
	float u = dot(p, vec2(-dir.y, dir.x));
	float v = dot(p, dir) - dist;
	float slow = time * 0.06;
	return v - 2.0 * sin(u * 0.2 + phase + slow) - 0.75 * sin(u * 0.5 - phase * 1.7 - slow * 1.6);
}

vec3 curtain(vec3 d, vec2 dir, float dist, float phase, float time) {
	float flat_len = max(length(d.xz), 0.0001);
	vec2 dn = d.xz / flat_len;
	// De costado (ahí ya se terminó) o detrás de quien mira: nada.
	float facing = dot(dn, dir);
	if (facing <= 0.45) {
		return vec3(0.0);
	}
	// Cuánto sube el rayo por cada metro que se aleja.
	float rise = d.y / flat_len;
	vec2 along = vec2(-dir.y, dir.x);
	// Medio ancho de la lámina.
	float w = 0.4;
	float r0 = (dist - AURORA_REACH) / facing;
	float dr = 2.0 * AURORA_REACH / facing / float(AURORA_STEPS);
	float fa = curtain_line(dn * r0, dir, dist, phase, time);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < AURORA_STEPS; i++) {
		float rb = r0 + dr * float(i + 1);
		float fb = curtain_line(dn * rb, dir, dist, phase, time);
		float lo = max(min(fa, fb), -w);
		float hi = min(max(fa, fb), w);
		if (hi > lo) {
			float den = fb - fa;
			// Dónde la cruza (el medio de lo que queda adentro de la lámina) y
			// a qué altura va el rayo ahí: 0 = el borde de abajo, 1 = arriba.
			float mid = abs(den) > 0.0001 ? clamp((0.5 * (lo + hi) - fa) / den, 0.0, 1.0) : 0.5;
			float rc = rb - dr * (1.0 - mid);
			float s = (rc * rise - 1.0) / (AURORA_TOP - 1.0);
			if (s > -0.15 && s < 1.0) {
				// Cuánta lámina atraviesa: 1 si la cruza de frente, más si la
				// roza de canto.
				float k = min((hi - lo + 0.0001) / (abs(den) + 0.0001) * dr / (2.0 * w), 2.2);
				// Dónde, a lo largo de la cortina: los rayos (rayas finas que
				// suben), los tramos más fuertes y más flojos y el borde de
				// abajo (que no es parejo) van con ella.
				float u = dot(dn * rc, along);
				float rays = smoothstep(0.15, 0.85, noise(vec2(u * 2.4 + time * 0.22, phase * 3.0)));
				float n = noise(vec2(u * 0.14 - time * 0.02, phase * 5.0 + 9.0));
				float gaps = smoothstep(0.25, 0.6, n);
				s -= 0.08 + 0.08 * sin(n * 19.0 + phase);
				// De canto se miran muchos rayos a la vez: se promedian.
				rays = mix(rays, 0.6, clamp(k - 1.0, 0.0, 1.0));
				// Se termina a los costados (no da toda la vuelta).
				float ends = 1.0 - smoothstep(8.0, 15.0, abs(u));
				// De abajo (borde nítido, verde fuerte) hacia arriba (se apaga,
				// violeta).
				float body = smoothstep(0.0, 0.05, s) * pow(max(1.0 - s, 0.0), 1.3);
				vec3 c = mix(aurora_color, aurora_top_color, smoothstep(0.22, 0.8, s)) * (1.0 + 0.5 * s);
				sum += c * k * body * (0.3 + 0.7 * mix(rays, 1.0, s * 0.4)) * (0.2 + 0.8 * gaps) * ends;
			}
		}
		fa = fb;
	}
	// Hacia el costado se apaga de a poco (si no, se corta en una raya).
	return sum * smoothstep(0.45, 0.62, facing);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 sd = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(0.3, 0.6, 0.5));

	// Degradé: horizonte claro -> celeste -> turquesa profundo arriba.
	float t = max(y, 0.0);
	vec3 col = mix(horizon_color, sky_color, smoothstep(0.0, 0.22, t));
	col = mix(col, zenith_color, smoothstep(0.22, 0.95, t));

	// Brillo cálido en el horizonte, más fuerte del lado del sol.
	vec2 dxz = d.xz / max(length(d.xz), 0.0001);
	vec2 sxz = sd.xz / max(length(sd.xz), 0.0001);
	float toward_sun = max(dot(dxz, sxz), 0.0);
	float glow = exp(-t * 10.0) * (0.25 + 0.75 * toward_sun * toward_sun);
	col = mix(col, glow_color, glow * 0.4);

	// Estrellas: puntitos que titilan, más arriba más (la bruma tapa las bajas).
	if (stars > 0.0 && y > 0.0) {
		vec2 g = vec2(atan(d.x, d.z) * 95.0, asin(clamp(y, 0.0, 1.0)) * 95.0);
		vec2 cell = floor(g);
		float h = hash(cell);
		if (h > 0.985) {
			vec2 at = cell + 0.5 + (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.6;
			float dist = length(g - at);
			float tw = 0.65 + 0.35 * sin(TIME * (1.5 + h * 4.0) + h * 40.0);
			float size = 0.12 + 0.18 * hash(cell + 11.0);
			col += vec3(0.9, 0.93, 1.0) * stars * tw * smoothstep(size, 0.0, dist) * smoothstep(0.02, 0.25, y);
		}
	}

	// Aurora: tres cortinas a distintos lados, detrás de las nubes y de la
	// bruma del horizonte.
	if (aurora > 0.0 && y > 0.0) {
		vec3 a = curtain(d, vec2(0.0, -1.0), 8.5, 0.0, TIME);
		a += curtain(d, vec2(0.85, 0.53), 10.5, 2.3, TIME) * 0.85;
		a += curtain(d, vec2(-0.91, 0.42), 9.5, 4.1, TIME) * 0.9;
		col += a * aurora * smoothstep(0.0, 0.06, y);
	}

	// Sol: halo suave (de noche, la luna: halo frío y chico).
	float sdot = max(dot(d, sd), 0.0);
	col += sun_color * (pow(sdot, 90.0) * 0.6 + pow(sdot, 10.0) * 0.12) * (1.0 - 0.6 * moon);

	// Nubes: proyectadas sobre un "techo" plano, más chicas hacia el horizonte.
	if (y > 0.0) {
		vec2 uv = d.xz / (y + 0.15);
		uv += TIME * cloud_speed * vec2(1.0, 0.35) * 10.0;
		vec2 p = uv * 0.9;
		float n = fbm(p);
		float lim = 1.0 - cloud_coverage;
		float density = smoothstep(lim, lim + 0.06, n);
		// Lado iluminado: comparar con la nube corrida hacia el sol.
		float n_sun = fbm(p + sxz * 0.18);
		float lit = step(n_sun, n + 0.015);
		vec3 c = mix(cloud_shade, cloud_color, lit);
		// Borde cálido del lado del sol.
		c = mix(c, cloud_warm, toward_sun * lit * 0.25);
		// Se desvanecen bajando al horizonte (bruma).
		float fade = smoothstep(0.0, 0.18, y);
		c = mix(horizon_color, c, 0.35 + 0.65 * fade);
		col = mix(col, c, density * smoothstep(0.0, 0.04, y));
	}

	// Disco del sol (encima de las nubes, como en un dibujo). La luna, con una
	// sombra de cuarto creciente (un disco corrido que la tapa).
	float disc = smoothstep(0.9991, 0.9995, sdot);
	if (moon > 0.0) {
		vec3 side = normalize(cross(sd, vec3(0.0, 1.0, 0.0)));
		float bite = smoothstep(0.9991, 0.9995, max(dot(d, normalize(sd + side * 0.022)), 0.0));
		disc *= 1.0 - bite * 0.85 * moon;
	}
	col = mix(col, sun_color * 1.25, disc);

	float az = atan(d.x, d.z);

	// Rayo: zigzag del horizonte hasta las nubes, con una rama, y resplandor.
	if (bolt_strength > 0.0 && y > -0.02) {
		float top = 0.42 + hash(vec2(bolt_seed, 3.0)) * 0.15;
		float off = bolt_jag(y, bolt_seed);
		float core = 0.0;
		if (y < top) {
			core = 1.0 - smoothstep(0.0035, 0.0065, az_dist(az, bolt_az + off));
			// Rama: sale a media altura y se abre hacia un costado.
			float y0 = top * (0.45 + 0.25 * hash(vec2(bolt_seed, 7.0)));
			float side = hash(vec2(bolt_seed, 9.0)) > 0.5 ? 1.0 : -1.0;
			if (y < y0 && y > y0 - 0.13) {
				float boff = off + (y0 - y) * 0.35 * side + bolt_jag(y * 2.2, bolt_seed + 5.0) * 0.7;
				core = max(core, 0.8 * (1.0 - smoothstep(0.002, 0.0042, az_dist(az, bolt_az + boff))));
			}
		}
		float halo = exp(-pow(az_dist(az, bolt_az) / 0.22, 2.0)) * smoothstep(0.75, 0.0, y);
		col += bolt_color * halo * 0.35 * bolt_strength;
		col = mix(col, bolt_color, core * bolt_strength);
	}

	// Las islas lejanas ya no se pintan acá: las hace el anillo de siluetas
	// (world/sky/horizon.gd), que queda apoyado sobre el agua desde cualquier
	// altura.

	// Debajo del horizonte (solo se ve si algo no tapa el agua): el mismo
	// color del horizonte que la bruma del agua, así no hay costura.
	if (y < 0.0) {
		col = horizon_at(d.xz);
	}
	if (forest > 0.0) {
		col = mix(col, forest_color, forest * (1.0 - smoothstep(forest_top * 0.3, forest_top, y)));
	}

	COLOR = col;
}
