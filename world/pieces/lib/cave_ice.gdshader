// Adentro de una cueva de hielo (ver CaveBuilder): las paredes, el techo y
// lo que cuelga. La luz ya viene pintada en cada cara al armar la cueva (la
// que entra por las bocas, la que pasa por el hielo fino y la del agua que
// brilla), así que acá no se calcula luz: es barato y se ve igual en todas
// las compus. Sin contorno (regla de los mapas).
//
// COLOR.rgb: la cara iluminada de día (lineal). UV.x: cuánto la tiñe el
// agua (`glow`), que brilla igual de noche.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

// 1 de día; menos al atardecer y de noche (por las bocas y el hielo entra
// menos luz).
uniform float day = 1.0;
// La luz del agua de la cueva.
uniform vec3 glow : source_color = vec3(0.44, 0.88, 1.0);
// Lo lejos se pierde en este azul oscuro (en una cueva lo lejos se ve más
// oscuro, no más claro como afuera con la niebla).
uniform vec3 haze : source_color = vec3(0.04, 0.14, 0.32);
uniform float haze_far = 85.0;

void fragment() {
	vec3 c = COLOR.rgb * day + glow * UV.x;
	float k = 1.0 - exp(-length(VERTEX) / haze_far);
	ALBEDO = mix(c, haze, k * 0.75);
}
