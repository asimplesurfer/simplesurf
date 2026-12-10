// La luz de una fogata en la nieve: un círculo cálido y suave que se suma a
// lo de abajo (sin luces de verdad: no pesa). Titila un poco con el fuego.
// Se pone sobre el cuadrado de la sombra del público (BeachCrowd "shadow").
// INSTANCE_CUSTOM.z: fase.
shader_type spatial;
// fog_disabled: si no, la niebla se suma y se ve un cuadrado pálido.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// 0 de día (no se ve), más al atardecer y de noche (ver PolarCrowd).
uniform float strength = 0.0;

varying float v_ph;

void vertex() {
	v_ph = INSTANCE_CUSTOM.z * 6.2831;
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float flick = 0.9 + 0.1 * sin(TIME * 8.0 + v_ph) * sin(TIME * 13.0 + v_ph * 1.7);
	ALBEDO = vec3(1.0, 0.5, 0.18) * pow(max(1.0 - r, 0.0), 1.8) * strength * flick;
}
