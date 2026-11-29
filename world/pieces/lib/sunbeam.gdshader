// Haces de sol del techo de selva (ver JungleCanopyPiece): luz que se suma
// (no tapa nada), del color de cada vértice (se apaga abajo y arriba) por el
// de cada haz (cada uno con su brillo). Respiran despacio, cada uno a su
// ritmo: el viento mueve las hojas de arriba y la luz se aclara y se apaga.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

varying float v_pulse;

void vertex() {
	float ph = float(INSTANCE_ID) * 2.39;
	float slow = sin(TIME * (0.35 + 0.1 * fract(ph)) + ph);
	float gust = sin(TIME * (0.9 + 0.3 * fract(ph * 3.1)) + ph * 1.7);
	v_pulse = 0.78 + 0.16 * slow + 0.06 * gust;
}

void fragment() {
	ALBEDO = COLOR.rgb * v_pulse;
	ALPHA = COLOR.a;
}
