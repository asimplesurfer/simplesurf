// El agua (ver water_main.gdshaderinc: ahí está todo).
shader_type spatial;
// cull_disabled: la cresta que se curva puede quedar "dada vuelta".
render_mode specular_schlick_ggx, cull_disabled;

#include "res://world/water/water_main.gdshaderinc"
