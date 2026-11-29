// Hojas de la selva (JungleModels): la textura de hojas por el color de cada
// tarjeta, recortada (sin transparencias: pesa poco), de las dos caras, con
// el sombreado de dibujo de todo el juego. Bajo un techo de selva no se
// dibujan donde pasa la luz de un agujero (ver light_holes.gdshaderinc).
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

#include "res://world/pieces/lib/light_holes.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap;
// El tinte de las hojas (para mapas con hojas de otro color; ver JungleModels).
uniform vec3 tint : source_color = vec3(1.0);
uniform float alpha_scissor = 0.4;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (in_light_hole(v_world)) {
		discard;
	}
	vec4 t = texture(leaf_texture, UV);
	ALBEDO = tint * t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 1.0;
}
