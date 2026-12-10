// Público de la playa (gente, sillas, sombrillas, banderas, la tribuna y los
// botes): todo con MultiMesh y este shader. Cada instancia trae en
// INSTANCE_CUSTOM:
//   x: color propio. En la gente, qué remera tiene (de shirt_colors) y de qué
//      estilo (lisa, a rayas, con lunares o sin remera); en las cosas, el tono.
//   y: tono de piel (de skin_tones) y, en la gente, el color del short.
//   z: fase (para que no se muevan todos juntos; también elige el pelo)
//   w: ganas (cuánto salta y qué tan rápido agita los brazos)
// UV2.x dice qué parte es cada vértice (y UV2.y, el color fijo):
//   0 = color fijo (de fixed_colors), 0.25 = piel, 0.5 = color propio (la
//   remera), 0.625 = flores (de un color vivo al azar), 0.75 = segundo color
//   (short, gorra), 0.875 = pelo (de la lista), 1 = blanco que acompaña
//   (rayas).
// UV.x marca lo que se mueve (ver crowd_motion.gdshaderinc).
// Con `winter` (el público de los mapas de hielo, ver PolarCrowd) nadie anda
// sin remera: la mayoría lleva campera inflable (con costuras), algunos con
// una franja de otro color en el pecho y otros con un buzo de copos de nieve.
shader_type spatial;
// Sin brillo: los ojos son puntos negros lisos (el brillo los hacía parecer
// pupilas con iris).
render_mode diffuse_toon, specular_disabled, cull_disabled;

// Saturación del color propio y del segundo color de las cosas de la playa.
uniform float own_saturation = 0.5;
uniform float accent_saturation = 0.45;
// 1 en la gente: la remera y el short salen de las listas (más variados y
// vivos que un tono pastel).
uniform float people = 0.0;
// Colores fijos (BeachCrowd.FIXED_COLORS); UV2.y dice cuál.
uniform vec3 fixed_colors[16];
// Tonos de piel y de pelo (BeachCrowd.SKIN_TONES y HAIR_TONES: los últimos dos
// pelos son teñidos, y salen pocas veces).
uniform vec3 skin_tones[8];
uniform vec3 hair_tones[10];
// Remeras y shorts de la gente (BeachCrowd.SHIRT_COLORS y SHORTS_COLORS).
uniform vec3 shirt_colors[16];
uniform vec3 shorts_colors[8];
// 1 en el público abrigado de los mapas de hielo (ver arriba).
uniform float winter = 0.0;

varying vec3 v_col;
// Dibujo de la remera: 0 lisa, 1 rayas, 2 lunares (con v_col2), 3 campera
// inflable, 4 campera inflable con una franja en el pecho (de v_col2), y
// dónde está cada punto en la persona (para que el dibujo no se corra al
// saltar).
varying vec3 v_col2;
varying vec3 v_local;
varying float v_pattern;
varying float v_flash;

vec3 hsv(float h, float s, float v) {
	vec3 k = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return v * mix(vec3(1.0), k, s);
}

#include "res://world/pieces/lib/crowd_motion.gdshaderinc"

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float part = UV2.x;
	vec3 col = fixed_colors[clamp(int(UV2.y + 0.5), 0, 15)];
	vec3 col2 = vec3(0.97);
	float pattern = 0.0;
	vec3 skin = skin_tones[clamp(int(c.y * 8.0), 0, 7)];
	if (part > 0.15 && part < 0.35) {
		col = skin;
	} else if (part > 0.85 && part < 0.92) {
		float h = fract(c.z * 13.7 + c.y * 3.1);
		int k = h < 0.94 ? clamp(int(h / 0.94 * 8.0), 0, 7) : (h < 0.97 ? 8 : 9);
		col = hair_tones[k];
	} else if (part > 0.4 && part < 0.6) {
		if (people > 0.5) {
			float s = c.x * 16.0;
			col = shirt_colors[clamp(int(s), 0, 15)];
			float style = fract(s);
			if (winter > 0.5) {
				pattern = style > 0.82 ? 2.0 : (style > 0.56 ? 4.0 : 3.0);
				col2 = shirt_colors[clamp(int(fract(s * 3.7 + 0.5) * 16.0), 0, 15)];
				if (pattern < 2.5 || distance(col, col2) < 0.25) {
					col2 = vec3(0.97);
				}
			} else if (style > 0.9) {
				// Sin remera.
				col = skin;
			} else if (style > 0.74) {
				pattern = 2.0;
			} else if (style > 0.52) {
				pattern = 1.0;
				// Rayas blancas; en una remera clara, de otro color de la lista.
				if (dot(col, vec3(0.3, 0.59, 0.11)) > 0.62) {
					col2 = shirt_colors[clamp(int(fract(s * 3.7) * 16.0), 0, 15)];
				}
			}
		} else {
			col = hsv(c.x, own_saturation, 0.95);
		}
	} else if (part > 0.6 && part < 0.65) {
		col = hsv(fract(c.z * 5.3 + c.x * 2.1), 0.75, 1.0);
	} else if (part > 0.65 && part < 0.85) {
		if (people > 0.5) {
			col = shorts_colors[clamp(int(fract(c.y * 8.0) * 8.0), 0, 7)];
		} else {
			col = hsv(fract(c.x * 7.31 + 0.37), accent_saturation, 0.78);
		}
	} else if (part > 0.95) {
		col = vec3(0.97);
	}
	v_col = pow(col, vec3(2.2));
	v_col2 = pow(col2, vec3(2.2));
	v_pattern = pattern;
	v_local = VERTEX;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float flash;
	crowd_pose(v, n, UV, c, origin, MODEL_MATRIX, TIME, flash);
	VERTEX = v;
	NORMAL = n;
	v_flash = flash;
}

void fragment() {
	vec3 col = v_col;
	if (v_pattern > 2.5) {
		// Campera inflable: costuras horizontales un poco más oscuras y, en
		// algunas, una franja en el pecho (a la altura de la cabeza menos un
		// tanto, así sirve parado y sentado).
		col *= mix(1.0, 0.74, step(0.86, fract(v_local.y * 5.2)));
		if (v_pattern > 3.5) {
			col = mix(col, v_col2, step(abs(v_local.y - head_pos.y + 0.6), 0.075));
		}
	} else if (v_pattern > 1.5) {
		vec2 q = fract(vec2(v_local.x + v_local.z, v_local.y) * 5.5) - 0.5;
		col = mix(col, v_col2, step(length(q), 0.2));
	} else if (v_pattern > 0.5) {
		col = mix(col, v_col2, step(0.5, fract(v_local.y * 6.5)));
	}
	ALBEDO = col;
	if (v_flash > 0.5) {
		ALBEDO = vec3(1.0);
		EMISSION = vec3(4.0, 4.0, 3.6);
	}
}
