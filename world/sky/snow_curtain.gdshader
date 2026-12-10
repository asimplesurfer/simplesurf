// Cortina de nieve de la nevada (ver Storm.snow): un cilindro alrededor de la
// cámara con copos que vuelan con el viento. Dos cortinas a distinta distancia
// (y los copos 3D de cerca) dan profundidad; la niebla apaga los de lejos.
//
// El cilindro se divide en celdas y en cada una pasan copos: cada uno aparece,
// hace un tramo corto hacia donde sopla el viento en ese lado del cilindro
// (bajando), y se apaga. No son rayas que bajan como la lluvia: son puntitos
// que cruzan.
// rain_time va de 0 a 1 y vuelve a 0 sin salto (cada copo pasa una cantidad
// entera de veces por segundo), así nunca hay números grandes que rompan el
// dibujo después de mucho rato. (Se llama igual que en la cortina de lluvia:
// Storm le pasa el mismo reloj a las dos.)
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float rain_time = 0.0;
uniform float columns = 56.0;
uniform float rows = 24.0;
// Radio del copo, en celdas.
uniform float flake = 0.034;
// El viento visto desde arriba (x, z del mundo): para qué lado cruzan.
uniform vec2 wind = vec2(0.94, 0.35);
uniform vec4 tint : source_color = vec4(0.95, 0.97, 1.0, 0.7);

float h(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 g = vec2(UV.x * columns, UV.y * rows);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	// Cuánto del viento va "a lo largo" del cilindro de este lado (de frente
	// al viento los copos casi no cruzan: vienen o se van).
	float th = UV.x * 6.2831853;
	float lateral = wind.x * cos(th) - wind.y * sin(th);
	vec2 travel = vec2(lateral * 0.5, 0.42);
	float a = 0.0;
	for (int k = 0; k < 2; k++) {
		float seed = cell.x * 7.31 + cell.y * 13.7 + float(k) * 31.7;
		// Pasadas por segundo (entero: el reloj vuelve a 0 sin salto).
		float speed = 2.0 + floor(h(seed) * 2.0);
		float t = h(seed + 1.3) + rain_time * speed;
		float pass = floor(t);
		float p = t - pass;
		// Cada pasada, por otro lugar de la celda.
		float ps = seed + mod(pass, speed) * 5.17;
		vec2 c = vec2(h(ps + 2.1), h(ps + 4.7)) * 0.5 + 0.25 + travel * (p - 0.5);
		float d = length(f - c);
		a += (1.0 - smoothstep(flake * 0.4, flake, d)) * sin(p * 3.14159265);
	}
	a *= tint.a;
	// Se apaga arriba y abajo (no se ven los bordes del cilindro).
	a *= smoothstep(0.0, 0.2, UV.y) * (1.0 - smoothstep(0.7, 0.95, UV.y));
	ALBEDO = tint.rgb;
	ALPHA = clamp(a, 0.0, 1.0);
}
