// Copo de nieve de la nevada (uno por partícula; ver Storm.snow): un puntito
// blando que mira a la cámara, apenas estirado hacia donde lo lleva el
// viento, y que se bambolea mientras vuela (cada copo a su ritmo). Aparece y
// se va de a poco, y los que pasan pegados a la cámara se apagan (si no,
// taparían la vista con manchones).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Hacia dónde los lleva el viento (para estirarlos apenas en esa dirección).
uniform vec3 fall_dir = vec3(0.8, -0.5, 0.3);
// Tamaño del copo (m) y cuánto más largo que ancho se ve.
uniform float flake_size = 0.08;
uniform float stretch = 1.4;
// Cuánto se aparta de su camino al bambolearse (m).
uniform float sway = 0.16;
uniform vec4 tint : source_color = vec4(0.97, 0.98, 1.0, 0.92);

varying float v_fade;

void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[1].xyz);
	float ph = float(INSTANCE_ID) * 1.618;
	center += vec3(sin(TIME * 2.3 + ph), cos(TIME * 1.7 + ph * 1.3) * 0.6, cos(TIME * 2.9 + ph * 0.7)) * sway;
	vec3 to_cam = CAMERA_POSITION_WORLD - center;
	float dist = length(to_cam);
	to_cam /= max(dist, 0.001);
	vec3 side = normalize(cross(normalize(fall_dir), to_cam));
	vec3 along = cross(to_cam, side);
	vec3 wp = center + (side * VERTEX.x + along * VERTEX.y * stretch) * flake_size * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	// INSTANCE_CUSTOM.y: la vida de la partícula, de 0 a 1.
	float life = INSTANCE_CUSTOM.y;
	v_fade = smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.8, 1.0, life)) * smoothstep(1.0, 3.0, dist);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (1.0 - smoothstep(0.3, 1.0, d)) * v_fade;
}
