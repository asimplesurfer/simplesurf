// Sombra redonda y suave debajo de cada cosa del público (gente, sillas,
// sombrillas): así quedan apoyados en la arena y no parecen flotar.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float strength = 0.32;
// Color de la sombra: marrón en la arena; azulado en la nieve (PolarCrowd).
uniform vec3 tint = vec3(0.12, 0.09, 0.05);

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = tint;
	ALPHA = strength * (1.0 - smoothstep(0.35, 1.0, r));
}
