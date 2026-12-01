shader_type spatial;
// Columna de luz de un punto de control (CheckpointPiece): toda del mismo
// color (sin un borde más oscuro ni un centro más claro), fuerte abajo y se
// apaga hacia arriba, con un pulso que sube. Se ve solo la cara de adelante
// del tubo (una sola capa: pareja de borde a borde).
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.2);
uniform float strength = 0.35;
// Alto del tubo (m): el de la malla.
uniform float height = 40.0;

varying float rise;

void vertex() {
	// La malla va centrada: de -height/2 a height/2.
	rise = VERTEX.y / height + 0.5;
}

void fragment() {
	float t = clamp(rise, 0.0, 1.0);
	float fade = (1.0 - t) * smoothstep(0.0, 0.03, t);
	float pulse = 0.88 + 0.12 * sin(TIME * 2.5 - t * 14.0);
	ALBEDO = color;
	ALPHA = clamp(strength * fade * pulse, 0.0, 1.0);
}
