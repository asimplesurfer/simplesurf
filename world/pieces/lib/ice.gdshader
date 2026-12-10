// Hielo y nieve de los mapas polares (glaciares, témpanos, bloques, arcos,
// rampas; ver IceLook). El color sale de cada vértice; su alfa dice qué es:
// 1 = hielo (brilla y deja pasar un poco la luz), 0 = nieve (mate).
// Caras planas (las mallas ya vienen facetadas) con luz de dibujo en tres
// tonos. Sin contorno (regla de los mapas) y sin transparencia (pesa poco).
shader_type spatial;

// La luz que el hielo deja pasar: tiñe las caras que quedan en sombra.
uniform vec3 inner_color : source_color = vec3(0.2, 0.62, 0.82);
uniform float inner_light = 0.34;
// La nieve en sombra: el azul del cielo que devuelve.
uniform vec3 snow_shadow : source_color = vec3(0.62, 0.76, 1.0);
uniform float snow_light = 0.3;
// Borde claro al mirar el hielo de refilón.
uniform float rim = 0.16;
// Cuánto del sol directo toma: el hielo y la nieve son muy claros, y con toda
// la luz quedarían blancos lisos (sin caras).
uniform float sun = 0.62;
// Destello del sol en las caras de hielo que lo reflejan justo a la cámara.
uniform float shine = 0.3;

varying float icy;

void fragment() {
	icy = COLOR.a;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), f * rim * icy);
	ROUGHNESS = mix(0.95, 0.35, icy);
	SPECULAR = mix(0.05, 0.5, icy);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Hielo: tres tonos (sombra, media luz y luz plena), como cristal.
	float hard = smoothstep(0.0, 0.06, ndl) * 0.6 + smoothstep(0.52, 0.6, ndl) * 0.3;
	// Nieve: luz suave y exagerada, así cada loma se ve aunque sea casi chata.
	float soft = clamp((ndl - 0.35) * 1.7, 0.0, 1.0) * 0.82;
	float lit = mix(soft, hard, icy);
	// La luz que atraviesa el hielo llega también a las caras en sombra (por
	// eso no lleva la sombra: ATTENUATION), y la nieve en sombra devuelve la
	// luz del cielo: azulada. Las dos toman cuánta luz hay, no su color: así
	// al atardecer el sol entibia las caras que ilumina y la sombra sigue fría.
	float amount = dot(LIGHT_COLOR, vec3(0.333)) / PI;
	vec3 through = mix(snow_shadow * snow_light, inner_color * inner_light, icy) * (1.0 - lit);
	DIFFUSE_LIGHT += vec3(lit) * sun * ATTENUATION * LIGHT_COLOR / PI + through * amount;
	// Destello del sol en el hielo (no en la nieve).
	vec3 h = normalize(VIEW + LIGHT);
	float spec = smoothstep(0.965, 0.985, dot(NORMAL, h)) * icy * shine;
	SPECULAR_LIGHT += spec * ATTENUATION * LIGHT_COLOR / PI;
}
