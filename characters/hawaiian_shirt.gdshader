// Camisa hawaiana abierta (ver HawaiianShirt): tela de un color con flores
// grandes (de cinco pétalos, del segundo color) y hojas, un poco desteñida
// (está gastada). COLOR.r = la cara de adentro de la tela (más oscura). Con
// `outline` es el contorno (casco invertido): todo negro.
//
// Flamea: UV.x = qué tan abajo está (el ruedo se suelta, el pecho no), UV.y =
// qué tan cerca de la abertura; `wind` = viento aparente en el espacio del
// torso (largo de 0 a 1). Los paños de adelante se abren como puertas (más el
// del lado hacia donde va el viento) y aletean; lo demás se va un poco con el
// viento. Nunca se mete en el cuerpo: lo que empujaría hacia adentro se
// descarta y la tela se separa un poco hacia afuera.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 base_color : source_color = vec3(0.12, 0.45, 0.7);
uniform vec3 flower_color : source_color = vec3(1.0);
uniform bool outline = false;
uniform vec3 wind = vec3(0.0);

void vertex() {
	float low = UV.x;
	float near = UV.y;
	float s = min(length(wind), 1.0);
	if (low > 0.0 && s > 0.001) {
		vec3 radial = normalize(vec3(VERTEX.x, 0.0, VERTEX.z) + vec3(0.0, 0.0, 0.0001));
		vec3 wdir = wind / max(length(wind), 0.0001);
		float wave = sin(TIME * 11.0 + VERTEX.y * 15.0 + UV2.x * 8.0);
		float flutter = 0.75 + 0.25 * wave;
		vec3 d = wind * 0.1;
		float into = dot(d, radial);
		if (into < 0.0) {
			d -= radial * into;
		}
		d *= 0.2 + 0.8 * near;
		float side = sign(VERTEX.x);
		float lee = max(dot(wdir, vec3(side, 0.0, 0.0)), 0.0);
		d += vec3(side, 0.0, -0.35) * near * s * (0.07 + 0.16 * lee) * flutter;
		d += radial * s * (0.02 + 0.015 * wave);
		d.y += 0.012 * s * wave;
		VERTEX += d * low;
	}
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// Distancia aproximada a una flor de `petals` pétalos de radio r (< 0 adentro).
float flower(vec2 q, float r, float petals) {
	float a = atan(q.y, q.x);
	return length(q) - r * (0.55 + 0.45 * abs(cos(a * petals * 0.5)));
}

mat2 rot(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

vec3 print_at(vec2 uv) {
	vec3 col = base_color;
	vec3 leaf = mix(base_color, vec3(0.1, 0.46, 0.28), 0.7);
	vec3 line = base_color * 0.55;
	// Hojas: grandes, en una grilla corrida (debajo de las flores).
	vec2 lc = uv / 0.15 + vec2(0.5);
	vec2 lh = hash2(floor(lc));
	vec2 lq = rot(lh.x * 6.28) * (fract(lc) - 0.5 + (lh - 0.5) * 0.15);
	float ld = length(lq * vec2(1.0, 2.5)) - 0.36;
	if (ld < 0.0) {
		col = leaf;
		if (ld > -0.035 || (abs(lq.y) < 0.016 && abs(lq.x) < 0.3)) {
			col = mix(leaf, vec3(0.03, 0.2, 0.1), 0.45);
		}
	}
	// Flores: una por celda, corrida y girada al azar.
	vec2 c = uv / 0.15;
	vec2 h = hash2(floor(c) + 7.0);
	vec2 q = rot(h.y * 6.28) * (fract(c) - (0.38 + h * 0.24));
	float r = 0.3 + 0.07 * h.x;
	float fd = flower(q, r, 5.0);
	if (fd < 0.0) {
		col = flower_color;
		if (fd > -0.03) {
			col = mix(flower_color, line, 0.5);
		}
		if (length(q) < r * 0.3) {
			col = mix(flower_color, vec3(0.78, 0.1, 0.22), 0.65);
		}
		// Pistilo amarillo, hacia un costado.
		vec2 sq = q - vec2(r * 0.42, 0.0);
		if (length(sq) < 0.05) {
			col = vec3(1.0, 0.84, 0.25);
		} else if (abs(q.y) < 0.012 && q.x > 0.0 && q.x < r * 0.42) {
			col = vec3(1.0, 0.84, 0.25);
		}
	}
	return col;
}

void fragment() {
	vec3 col;
	if (outline) {
		col = vec3(0.0);
	} else if (COLOR.r > 0.5) {
		col = base_color * 0.6;
	} else {
		col = print_at(UV2);
		// Gastada: un poco desteñida.
		float grey = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(grey), 0.12);
		col = mix(col, vec3(1.0), 0.04);
	}
	ALBEDO = col;
}
