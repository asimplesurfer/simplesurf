// Agujeros de luz del techo de selva (ver JungleCanopyPiece): por donde entra
// el sol. Es una máscara vista desde arriba, en el plano del agua: 1 en el
// medio de cada mancha de sol, bajando hasta 0 en su borde.
//
// - El agua (water.gdshader) la usa para aclararse ahí: la mancha está
//   pintada en el agua misma, así sigue las olas.
// - Las hojas y la madera de la selva (jungle_leaves/jungle_bark.gdshader)
//   no se dibujan donde la luz que baja hacia la mancha las atraviesa (un
//   tubo inclinado como viene el sol): el agujero queda justo arriba del haz,
//   y por ahí se ve el cielo.
//
// Los valores los pone JungleCanopyPiece (en el agua y en los materiales de
// JungleModels). Ancho 0 = sin agujeros (todos los demás mapas).

uniform sampler2D light_holes : filter_linear, repeat_disable;
// Esquina (x, z) y tamaño (ancho, largo) de la máscara, en metros.
uniform vec4 light_holes_rect = vec4(0.0);
// Cuánto se corre la luz en el plano por cada metro que baja (hacia dónde va
// el sol): un punto a altura y ilumina el agua en xz + slant * y.
uniform vec2 light_holes_slant = vec2(0.0);
// Abajo de esta altura no se corta nada (troncos, plantas de la orilla).
uniform float light_holes_from = 0.0;

// Cuánta luz cae en el punto `w` del mundo (0 a 1).
float light_hole_at(vec3 w) {
	if (light_holes_rect.z <= 0.0) {
		return 0.0;
	}
	vec2 uv = (w.xz + light_holes_slant * w.y - light_holes_rect.xy) / light_holes_rect.zw;
	if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return 0.0;
	}
	return texture(light_holes, uv).r;
}

// true si la luz que baja por un agujero pasa por `w` (ahí no van hojas). Al
// pie de las hojas el agujero es del ancho del haz; hacia arriba se abre un
// poco (como un claro), así desde el río, mirando de costado, se ve el cielo.
bool in_light_hole(vec3 w) {
	if (w.y <= light_holes_from) {
		return false;
	}
	float open = mix(0.5, 0.12, clamp((w.y - light_holes_from) / 9.0, 0.0, 1.0));
	return light_hole_at(w) > open;
}
