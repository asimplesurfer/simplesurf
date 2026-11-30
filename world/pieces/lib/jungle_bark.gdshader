// Madera de la selva (troncos, ramas, lianas) y el relleno de las copas
// (JungleModels): el color de cada vértice, con el sombreado de dibujo de todo
// el juego (como ToonMaterial). Bajo un techo de selva no se dibuja donde
// pasa la luz de un agujero (ver light_holes.gdshaderinc).
shader_type spatial;
render_mode diffuse_toon, specular_toon;

#include "res://world/pieces/lib/light_holes.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (in_light_hole(v_world)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
}
