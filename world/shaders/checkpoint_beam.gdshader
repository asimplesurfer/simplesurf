shader_type spatial;
// Columna de luz de un punto de control (CheckpointPiece): toda del mismo
// color (sin un borde más oscuro ni un centro más claro), fuerte abajo y se
// apaga hacia arriba, con un pulso que sube. Pegada a la cámara, transparente. Se ve solo la cara de adelante
// del tubo (una sola capa: pareja de borde a borde).
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.2);
uniform float strength = 0.35;
// Alto del tubo (m): el de la malla.
uniform float height = 40.0;
// Cerca de la cámara se vuelve transparente (m: del todo transparente a esta
// distancia y del todo visible a esta otra): al pasar el control la cámara
// pasa pegada a la luz y la tapaba entera.
uniform float near_clear = 3.0;
uniform float near_full = 14.0;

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
	float near = smoothstep(near_clear, near_full, length(VERTEX));
	ALPHA = clamp(strength * fade * pulse * near, 0.0, 1.0);
}
