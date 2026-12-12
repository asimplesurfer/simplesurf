shader_type canvas_item;
// La cara de quien habla (ver SpeakerPortrait): redonda, sobre un fondo de
// cielo al atardecer, con un aro del color de su nombre.

uniform vec4 ring_color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform vec4 back_top : source_color = vec4(0.36, 0.62, 0.86, 1.0);
uniform vec4 back_bottom : source_color = vec4(0.98, 0.72, 0.45, 1.0);
// 0..1: aparece (crece desde el centro).
uniform float reveal = 1.0;

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	vec4 face = texture(TEXTURE, UV);
	vec3 back = mix(back_top.rgb, back_bottom.rgb, smoothstep(0.1, 1.0, UV.y));
	vec3 col = mix(back, face.rgb, face.a);
	float ring = smoothstep(0.84, 0.865, r);
	col = mix(col, ring_color.rgb, ring);
	// Un filo oscuro afuera del aro (se lee sobre el agua clara).
	col = mix(col, vec3(0.03, 0.05, 0.08), smoothstep(0.95, 0.975, r));
	float edge = reveal * 1.0;
	float alpha = 1.0 - smoothstep(edge - 0.03, edge, r);
	COLOR = vec4(col, alpha);
}
