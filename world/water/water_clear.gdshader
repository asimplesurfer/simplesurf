// El agua que deja ver la arena en la orilla (ver water_main.gdshaderinc: ahí
// está todo). Se dibuja con transparencia, después de lo sólido: por eso es un
// shader aparte del agua de siempre (ver WaterLooks).
shader_type spatial;
// cull_disabled: la cresta que se curva puede quedar "dada vuelta".
// depth_draw_always: aunque sea transparente tapa lo que tiene atrás.
render_mode specular_schlick_ggx, cull_disabled, depth_draw_always;

#define WATER_CLEAR
#include "res://world/water/water_main.gdshaderinc"
