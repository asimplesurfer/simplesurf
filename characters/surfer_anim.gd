class_name SurferAnim
extends RefCounted
## Poses del surfista (las partes del modelo de SurferKit), en el espacio del
## personaje: +Z = el pecho (para donde mira el cuerpo), Y arriba, X a lo largo
## de la tabla con la punta hacia -X (el pie de adelante es el izquierdo).
## Parado sobre la tabla el cuerpo queda de costado (postura de surf); en el
## agua, nadando o festejando, de frente.
##
## pose() devuelve, para cada parte, cuánto se corre (pos) y cuánto gira (rot,
## en radianes, ángulos de Euler) desde su lugar en el modelo, y lo mismo para
## todo el cuerpo ("root", girando sobre los pies).
##
## Estado (Dictionary): anim, t (tiempo de la animación), time, steer (-1..1),
## charge (0..1), drift_side, effort (0..1), speed (0..1), vy (velocidad
## vertical), land (0..1, recién aterrizó), pop (0..1, recién despegó), turbo,
## shake (0..1, se está secando la cara después de un chapuzón), look (giro
## de la cabeza hacia un rival, + = hacia las puntas), cheer (0..1, festeja),
## talk (0..1, está hablando: la cabeza acompaña cada sílaba).

const PARTS := [
	"Head", "Torso", "ShortsHips", "SleeveL", "SleeveR", "ThighL", "ThighR", "ShinL", "ShinR",
	"FootL", "FootR", "HandL", "HandR",
]
## Lugar de cada parte en el modelo (para calcular hacia dónde llevar las manos).
const BASE := {
	"Head": Vector3(-0.12, 2.06, 0.06),
	"Torso": Vector3(0.0, 1.18, 0.0),
	"ShortsHips": Vector3(0.0, 0.82, 0.0),
	"HandL": Vector3(-1.1, 1.42, 0.5),
	"HandR": Vector3(0.82, 1.02, -0.1),
	"FootL": Vector3(-0.48, 0.06, 0.07),
	"FootR": Vector3(0.46, 0.06, 0.07),
}
## Hacia dónde mira la cara (la cabeza del modelo está girada hacia la punta).
const FACE_DIR := Vector3(-0.773, 0.022, 0.552)
## Cadera: punto sobre el que se dobla el torso.
const WAIST := Vector3(0.0, 1.0, 0.0)

## Animaciones de pie sobre la tabla (cuerpo de costado).
const STANCE := [
	&"idle", &"ride", &"air", &"trick", &"drift", &"duck", &"pop_up",
	&"hands_down", &"pommel", &"superman", &"tube", &"balance", &"lip",
]


static func is_stance(anim: StringName) -> bool:
	return anim in STANCE


static func pose(s: Dictionary) -> Dictionary:
	var p := {}
	for part in PARTS:
		p[part] = {"pos": Vector3.ZERO, "rot": Vector3.ZERO}
	p["root"] = {"pos": Vector3.ZERO, "rot": Vector3.ZERO}
	match s.anim:
		&"ride":
			_ride(p, s)
		&"drift":
			_drift(p, s)
		&"air":
			_air(p, s, false)
		&"trick":
			_air(p, s, true)
		&"duck":
			_duck(p, s)
		&"tube":
			_tube(p, s)
		&"lip":
			_lip(p, s)
		&"pop_up":
			_pop_up(p, s)
		&"flail":
			_flail(p, s)
		&"balance":
			_balance(p, s)
		&"tread":
			_tread(p, s)
		&"climb":
			_climb(p, s)
		&"paddle":
			_paddle(p, s)
		&"celebrate":
			_celebrate(p, s)
		&"hands_down":
			_hands_down(p, s)
		&"pommel":
			_pommel(p, s)
		&"superman":
			_superman(p, s)
		_:
			_idle(p, s)
	# Mira al rival que tiene cerca (o hacia donde gira).
	if is_stance(s.anim):
		_turn(p, "Head", Vector3(0.0, clampf(s.get("look", 0.0), -1.0, 1.0) * 0.8, 0.0))
	# Festejo (clavó un truco, tiró a alguien): puño arriba.
	if is_stance(s.anim) and s.get("cheer", 0.0) > 0.0:
		var c: float = s.cheer
		var env := sin(clampf(c, 0.0, 1.0) * PI)
		_reach(p, "HandR", Vector3(0.65, 2.55 + sin(s.time * 14.0) * 0.12, 0.25) + p["Torso"].pos, env)
		_turn(p, "Head", Vector3(-0.25 * env, 0.0, 0.0))
	# Hablando (los diálogos): la cabeza sube y baja con cada sílaba, y se
	# ladea un poco.
	var talk: float = s.get("talk", 0.0)
	if talk > 0.0:
		var tt: float = s.time
		_turn(p, "Head", Vector3(-0.16 * talk, 0.1 * sin(tt * 2.3) * talk, 0.07 * sin(tt * 1.7) * talk))
		_move(p, "Head", Vector3(0.0, 0.02 * talk, 0.0))
	# Después del chapuzón: sacude la cabeza y se pasa la mano por los ojos.
	if is_stance(s.anim) and s.get("shake", 0.0) > 0.0:
		_shake_off(p, s)
	# Recién aterrizado: amortigua flexionando fuerte (aunque la animación cambie).
	if is_stance(s.anim) and s.land > 0.0:
		_crouch(p, s.land * 0.7)
		_move(p, "HandL", Vector3(0.0, -0.2, 0.1) * s.land)
		_move(p, "HandR", Vector3(0.0, -0.2, 0.1) * s.land)
	return p


# ---------------------------------------------------------------- de pie

## Parado tranquilo (menú): respira y mira alrededor.
static func _idle(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	_crouch(p, 0.12 + sin(t * 1.8) * 0.03)
	_turn(p, "Head", Vector3(0.0, sin(t * 0.7) * 0.25, 0.0))
	_move(p, "HandL", Vector3(0.0, sin(t * 2.0) * 0.05, 0.0))
	_move(p, "HandR", Vector3(0.0, sin(t * 2.0 + 1.2) * 0.05, 0.0))


## Andando: rodillas flexionadas que suben y bajan con la tabla (más con
## velocidad), el brazo de adelante apuntando a la punta y el de atrás bajo.
## En la curva el cuerpo se inclina hacia adentro y los hombros giran.
static func _ride(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	var speed: float = s.speed
	var steer: float = s.steer
	var bob := sin(t * (5.0 + speed * 4.0)) * (0.07 + speed * 0.06)
	var c: float = 0.45 + speed * 0.25 + bob + absf(steer) * 0.2 + s.charge * 0.55
	# Subiendo una ola: "bombea" (se comprime).
	if s.vy > 1.0:
		c += clampf(s.vy * 0.06, 0.0, 0.3)
	if s.turbo:
		c += 0.3
	c -= s.pop * 0.6
	_crouch(p, c)
	# Inclinado hacia adelante, más en la curva (hacia las puntas o los
	# talones), con los hombros girando hacia adentro.
	_bend(p, Vector3(0.22 + steer * 0.45 + s.charge * 0.3, steer * 0.35, 0.3 if s.turbo else 0.0))
	_turn(p, "Head", Vector3(0.0, -steer * 0.25, 0.0))
	if s.turbo:
		# Turbo: aerodinámico, los dos brazos atrás.
		_reach(p, "HandL", Vector3(0.35, 1.05, -0.3), 0.9)
		_reach(p, "HandR", Vector3(1.05, 0.9, -0.35), 0.9)
	else:
		# Brazo de adelante estirado hacia la punta; el de atrás abierto hacia
		# la cola. En la curva barren hacia adentro.
		var front := Vector3(-1.25, 1.5 + bob * 0.8 + steer * 0.15, 0.3 + steer * 0.45)
		var back := Vector3(1.05, 1.05 - bob * 0.5 - steer * 0.15, -0.1 - steer * 0.35)
		_reach(p, "HandL", front + p["Torso"].pos, 0.85)
		_reach(p, "HandR", back + p["Torso"].pos, 0.85)
	# Al despegar, los brazos se disparan hacia arriba.
	if s.pop > 0.0:
		_move(p, "HandL", Vector3(0.0, 0.8, 0.0) * s.pop)
		_move(p, "HandR", Vector3(0.0, 0.9, 0.0) * s.pop)


## Derrape: muy agachado, echado hacia los talones, con la mano de atrás
## rozando el agua y la de adelante arriba.
static func _drift(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	_crouch(p, 0.75 + sin(t * 9.0) * 0.03)
	_bend(p, Vector3(-0.45, 0.25, 0.0))
	_reach(p, "HandR", Vector3(0.55, 0.12, -0.55), 1.0)
	_reach(p, "HandL", Vector3(-0.75, 1.85, 0.25), 0.9)
	_turn(p, "Head", Vector3(0.15, 0.0, 0.0))


## En el aire. Subiendo: piernas recogidas y brazos arriba. Bajando: se estira
## para el aterrizaje con los brazos abiertos. En el truco: bien recogido y
## agarrando la tabla con la mano de atrás.
static func _air(p: Dictionary, s: Dictionary, trick: bool) -> void:
	var t: float = s.time
	var up := clampf(0.5 + s.vy * 0.12, 0.0, 1.0)
	var tuck := lerpf(0.2, 1.0, up)
	if trick:
		tuck = 1.1
	_crouch(p, tuck)
	_bend(p, Vector3(0.2 * up + (0.3 if trick else 0.0), 0.0, 0.0))
	var wiggle := sin(t * 8.0) * 0.08
	if trick:
		# Grab: la mano de atrás agarra el borde de la tabla, la otra arriba.
		_reach(p, "HandR", Vector3(0.15, 0.35, 0.5), 1.0)
		_reach(p, "HandL", Vector3(-1.0, 2.1 + wiggle, 0.25), 1.0)
		_turn(p, "Head", Vector3(0.3, 0.0, 0.0))
	elif up > 0.5:
		# Subiendo: brazos bien arriba.
		var w := (up - 0.5) * 2.0
		_reach(p, "HandL", Vector3(-0.8, 2.45 + wiggle, 0.25), w)
		_reach(p, "HandR", Vector3(0.8, 2.35 - wiggle, 0.15), w)
	else:
		# Bajando: brazos bien abiertos para el equilibrio, mira el agua y
		# estira las piernas para el aterrizaje.
		var down := 1.0 - up * 2.0
		_reach(p, "HandL", Vector3(-1.35, 1.75 + wiggle, 0.25), down)
		_reach(p, "HandR", Vector3(1.3, 1.65 - wiggle, 0.0), down)
		_turn(p, "Head", Vector3(0.35 * down, 0.0, 0.0))


## Adentro del tubo: bien agachado y compacto (el labio pasa por arriba), la
## mano de la pared rozando el agua y la otra adelante para el equilibrio.
## drift_side: de qué lado está la pared (+1 del lado del pecho, -1 de la espalda).
## Con steer se balancea hacia un lado y el otro.
static func _tube(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	var side: float = 1.0 if s.drift_side >= 0 else -1.0
	var steer: float = s.steer
	var wobble := sin(t * 7.0) * 0.04
	_crouch(p, 0.95 + wobble + absf(steer) * 0.1)
	_bend(p, Vector3(0.35 + steer * 0.25 * side, steer * 0.2, 0.0))
	# Mano de la pared: abajo y hacia la pared, como acariciando el agua.
	var hand := Vector3(0.25, 0.45 + wobble, 0.85 * side)
	var front := Vector3(-1.15, 1.35 - wobble, 0.15 - 0.25 * side)
	if side > 0.0:
		_reach(p, "HandR", hand + p["Torso"].pos, 1.0)
		_reach(p, "HandL", front + p["Torso"].pos, 0.9)
	else:
		_reach(p, "HandL", hand + p["Torso"].pos, 1.0)
		_reach(p, "HandR", Vector3(1.0, 1.25, 0.2) + p["Torso"].pos, 0.9)
	# Mira hacia la salida (la punta).
	_turn(p, "Head", Vector3(0.1, 0.35, 0.0))


## En el borde de una ola de borde (modo trucos): bien agachado, el cuerpo
## volcado hacia la cara de la ola, la mano de ese lado arrastrándose por el
## agua (levanta el rocío) y el otro brazo tirado arriba y atrás, abierto. Se
## balancea con el equilibrio (steer) y el brazo de arriba hace fuerza para
## no caerse. drift_side: de qué lado está la cara de la ola (+1 del lado del
## pecho, -1 de la espalda).
static func _lip(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	var side: float = 1.0 if s.drift_side >= 0 else -1.0
	var steer: float = s.steer
	var pulse := sin(t * 6.5)
	var shake := sin(t * 23.0) * 0.03
	_crouch(p, 1.1 + pulse * 0.05 + absf(steer) * 0.12)
	# Bien volcado hacia la cara de la ola y hacia adelante; se balancea con steer.
	_bend(p, Vector3(0.35 + steer * 0.15, steer * 0.25, 0.55 * side + steer * 0.2))
	# La mano de la cara: abajo, cerca del agua, rozándola hacia atrás.
	var drag: Vector3 = Vector3(0.35 + pulse * 0.1, 0.3 + shake, 0.8 * side) + p["Torso"].pos
	# La otra: arriba y un poco atrás, cerca del cuerpo (sube cuanto más se
	# desequilibra).
	var up: Vector3 = Vector3(0.55 - steer * 0.2, 2.15 + absf(steer) * 0.25 - pulse * 0.06, -0.4 * side) + p["Torso"].pos
	if side > 0.0:
		_reach(p, "HandR", drag, 1.0)
		_reach(p, "HandL", up, 1.0)
	else:
		_reach(p, "HandL", drag, 1.0)
		_reach(p, "HandR", up, 1.0)
	# Mira hacia adelante, por la cresta.
	_turn(p, "Head", Vector3(0.2, 0.3, -0.1 * side))


## Atravesando una ola: agachado y con los brazos tapándose la cabeza.
static func _duck(p: Dictionary, _s: Dictionary) -> void:
	_crouch(p, 0.9)
	_bend(p, Vector3(0.5, 0.0, 0.0))
	_reach(p, "HandL", Vector3(-0.25, 1.95, 0.4), 1.0)
	_reach(p, "HandR", Vector3(0.1, 1.95, 0.45), 1.0)
	_turn(p, "Head", Vector3(0.45, 0.0, 0.0))


## Se para de un salto: empuja con las manos y queda en la postura.
static func _pop_up(p: Dictionary, s: Dictionary) -> void:
	var k := clampf(s.t / float(s.get("pop_time", 0.3)), 0.0, 1.0)
	# Primero empuja con las manos contra la tabla (al lado del pecho); después
	# las suelta y abre los brazos para equilibrarse mientras se termina de parar.
	var press := 1.0 - smoothstep(0.35, 0.7, k)
	var balance := smoothstep(0.4, 0.8, k) * (1.0 - smoothstep(0.85, 1.0, k))
	_crouch(p, lerpf(1.0, 0.25, smoothstep(0.2, 1.0, k)))
	_reach(p, "HandL", Vector3(-0.42, 0.55, 0.4), press)
	_reach(p, "HandR", Vector3(0.42, 0.55, 0.4), press)
	_reach(p, "HandL", Vector3(-0.85, 1.25, 0.15), balance)
	_reach(p, "HandR", Vector3(0.85, 1.25, -0.1), balance)


## Se seca la cara: primero sacude la cabeza de lado a lado (como un perro) y
## después se pasa la mano por los ojos. `shake` va de 1 a 0 en ~1 s.
static func _shake_off(p: Dictionary, s: Dictionary) -> void:
	var k: float = 1.0 - s.shake
	var t: float = s.time
	# Sacudón (primera mitad), con el cuerpo acompañando un poco.
	if k < 0.55:
		var env := sin(k / 0.55 * PI)
		_turn(p, "Head", Vector3(0.1 * env, sin(t * 32.0) * 0.6 * env, sin(t * 32.0 + 1.0) * 0.2 * env))
		_turn(p, "Torso", Vector3(0.0, sin(t * 32.0 + 0.5) * 0.12 * env, 0.0))
	# Mano por los ojos (segunda mitad): pasa por delante de la cara.
	if k > 0.4:
		var w := sin(clampf((k - 0.4) / 0.6, 0.0, 1.0) * PI)
		var head: Vector3 = BASE["Head"] + p["Head"].pos
		var slide := lerpf(0.25, -0.3, clampf((k - 0.4) / 0.6, 0.0, 1.0))
		var eyes := head + FACE_DIR * 0.62 + Vector3(slide * 0.55, 0.08, slide * -0.4)
		_reach(p, "HandL", eyes, w)


# ---------------------------------------------------------------- en el agua

## Recién caído: manotea por encima de la cabeza, patalea y sacude la cabeza.
static func _flail(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.t
	var f: float = 13.0 + s.effort * 6.0
	_reach(p, "HandL", Vector3(-0.55 + sin(t * f) * 0.35, 2.85 + sin(t * f * 1.3) * 0.35, 0.3), 1.0)
	_reach(p, "HandR", Vector3(0.55 + sin(t * f + 2.0) * 0.35, 2.85 + sin(t * f * 1.3 + 1.0) * 0.35, 0.3), 1.0)
	_turn(p, "Head", Vector3(-0.25, sin(t * 9.0) * 0.5, sin(t * 7.0) * 0.25))
	_kick(p, t * 14.0, 0.22)
	_turn(p, "Torso", Vector3(0.0, sin(t * 6.0) * 0.25, 0.0))


## Desequilibrado (cortó un truco a la mitad o aterrizó justo): agachado,
## se va hacia las puntas y hacia los talones, y los brazos abiertos dan
## vueltas como molinos para no caerse.
static func _balance(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	var sway := sin(t * 10.0)
	_crouch(p, 0.65 + sin(t * 7.0) * 0.1)
	_bend(p, Vector3(0.15 + sway * 0.3, 0.0, 0.0))
	var f := 13.0
	_reach(p, "HandL", Vector3(-1.3, 1.85 + sin(t * f) * 0.5, 0.2 + cos(t * f) * 0.45) + p["Torso"].pos, 1.0)
	_reach(p, "HandR", Vector3(1.25, 1.8 + sin(t * f + 2.2) * 0.5, 0.0 + cos(t * f + 2.2) * 0.45) + p["Torso"].pos, 1.0)
	_turn(p, "Head", Vector3(-0.15 + sway * 0.15, sin(t * 5.0) * 0.25, 0.0))


## Flotando: brazada de pecho a la altura del agua (las manos abren hacia los
## costados y vuelven al pecho), patada de bicicleta y la cabeza que sube y baja.
static func _tread(p: Dictionary, s: Dictionary) -> void:
	var ph: float = s.time * (3.0 + s.effort * 5.0)
	var sweep := (sin(ph) + 1.0) * 0.5
	for side in [-1.0, 1.0]:
		var hand := "HandL" if side < 0.0 else "HandR"
		var target := Vector3(side * (0.3 + 0.75 * sweep), 1.78 + cos(ph) * 0.1, 0.65 - 0.45 * sweep)
		_reach(p, hand, target, 1.0)
	_move(p, "Head", Vector3(0.0, 0.08 + sin(ph) * 0.06, 0.0))
	_turn(p, "Head", Vector3(-0.2, sin(ph * 0.5) * 0.15, 0.0))
	_kick(p, s.time * (6.0 + s.effort * 8.0), 0.18)


## Se sube a la tabla: estira los brazos hacia adelante y tira, pataleando.
static func _climb(p: Dictionary, s: Dictionary) -> void:
	var k := clampf(s.t / 0.45, 0.0, 1.0)
	var reach := sin(k * PI)
	_reach(p, "HandL", Vector3(-0.35, 1.9, 0.6 + 0.3 * reach), 1.0)
	_reach(p, "HandR", Vector3(0.35, 1.9, 0.6 + 0.3 * reach), 1.0)
	_bend(p, Vector3(0.4 * reach, 0.0, 0.0))
	_kick(p, s.t * 16.0, 0.22)


## Acostado sobre la tabla remando: crol, cada brazo hace un círculo grande
## (adelante por arriba, tira por el agua hacia atrás), el cuerpo rola con la
## brazada, el pecho levantado mirando al frente y las piernas patean.
## Quieto (sin esfuerzo) no rema: los brazos descansan a los costados.
## (Acostado boca abajo, en el espacio del personaje: +Y es hacia adelante y
## +Z hacia el agua.)
static func _paddle(p: Dictionary, s: Dictionary) -> void:
	# Fase propia del remo (Avatar la avanza según el esfuerzo).
	var ph: float = s.get("paddle_phase", s.time * 3.0)
	# Brazadas más amplias cuanto más esfuerzo (más velocidad).
	var amp := smoothstep(0.0, 0.6, float(s.effort))
	for i in 2:
		var hand := "HandL" if i == 0 else "HandR"
		var side := -1.0 if i == 0 else 1.0
		var a := ph + PI * i
		# Tira por el agua (+Z) de adelante (+Y) hacia atrás y vuelve adelante
		# por arriba (-Z), como un crol (al revés parecía que remaba para atrás).
		var stroke := Vector3(side * 0.66, 1.65 + cos(a) * 0.85, sin(a) * 0.55 + 0.2)
		# Descansando: a los costados de la tabla, un poco adelante.
		var rest := Vector3(side * 0.62, 1.35, 0.25)
		_reach(p, hand, rest.lerp(stroke, amp), 1.0)
	# Pecho arriba y la cabeza mirando al frente (no a la tabla).
	_turn(p, "Torso", Vector3(-0.28, sin(ph) * 0.25 * amp, 0.0))
	_turn(p, "Head", Vector3(-1.5, sin(ph) * 0.1 * amp, 0.0))
	_kick(p, ph * 1.6, 0.04 + 0.1 * amp)


## Truco "giro de cabeza": los brazos por encima de la cabeza y abiertos a lo
## largo de la tabla (dado vuelta, quedan apoyados en la tabla a los costados
## de la cabeza). Piernas juntas y estiradas hacia arriba.
static func _hands_down(p: Dictionary, s: Dictionary) -> void:
	var w := sin(float(s.time) * 6.0) * 0.04
	_reach(p, "HandL", Vector3(-0.95, 2.85 + w, 0.2), 1.0)
	_reach(p, "HandR", Vector3(0.85, 2.85 - w, 0.2), 1.0)
	_move(p, "FootL", Vector3(0.3, 0.0, 0.0))
	_move(p, "FootR", Vector3(-0.3, 0.0, 0.0))


## Truco "molino": las manos adelante del pecho, apoyadas en la tabla, y las
## piernas abiertas en V barriendo en círculos (como un molino de break).
static func _pommel(p: Dictionary, s: Dictionary) -> void:
	_reach(p, "HandL", Vector3(-0.32, 1.1, 1.05), 1.0)
	_reach(p, "HandR", Vector3(0.32, 1.1, 1.05), 1.0)
	_turn(p, "Head", Vector3(0.35, 0.0, 0.0))
	var t := float(s.time) * 9.0
	for i in 2:
		var side := "L" if i == 0 else "R"
		var out := -1.0 if i == 0 else 1.0
		var ph := t + PI * i
		# Abiertas en V y cada una dibuja un círculo, a contratiempo.
		var sweep := Vector3(out * (0.35 + 0.15 * cos(ph)), 0.12 * sin(ph), 0.45 * sin(ph))
		_move(p, "Foot" + side, sweep)
		_move(p, "Shin" + side, sweep * 0.7)
		_move(p, "Thigh" + side, sweep * 0.35)


## Truco "superman": los dos brazos estirados por encima de la cabeza (agarran
## la tabla) y el cuerpo derecho, piernas juntas.
static func _superman(p: Dictionary, s: Dictionary) -> void:
	_reach(p, "HandL", Vector3(-0.3, 2.75, 0.25), 1.0)
	_reach(p, "HandR", Vector3(0.3, 2.75, 0.25), 1.0)
	_move(p, "FootL", Vector3(0.25, 0.0, 0.0))
	_move(p, "FootR", Vector3(-0.25, 0.0, 0.0))
	_turn(p, "Head", Vector3(-0.3, 0.0, 0.0))


## Festeja: salta con los brazos arriba.
static func _celebrate(p: Dictionary, s: Dictionary) -> void:
	var t: float = s.time
	var hop := absf(sin(t * 6.0))
	p["root"].pos += Vector3(0.0, hop * 0.25, 0.0)
	_crouch(p, (1.0 - hop) * 0.3)
	_reach(p, "HandL", Vector3(-0.45, 2.75 + sin(t * 12.0) * 0.08, 0.15), 1.0)
	_reach(p, "HandR", Vector3(0.45, 2.75 + sin(t * 12.0 + 2.0) * 0.08, 0.15), 1.0)
	_turn(p, "Head", Vector3(-0.25, 0.0, sin(t * 6.0) * 0.15))


# ---------------------------------------------------------------- piezas

static func _move(p: Dictionary, part: String, v: Vector3) -> void:
	p[part].pos += v


static func _turn(p: Dictionary, part: String, r: Vector3) -> void:
	p[part].rot += r


## Lleva una mano hacia `target` (en el espacio del personaje), con peso w.
static func _reach(p: Dictionary, hand: String, target: Vector3, w: float) -> void:
	var base: Vector3 = BASE[hand]
	var cur: Vector3 = base + p[hand].pos
	p[hand].pos += (target - cur) * clampf(w, 0.0, 1.0)


## Flexiona las rodillas: baja la cadera y todo lo de arriba; las rodillas van
## hacia adelante (puntas) y un poco abiertas; los pies quedan en la tabla.
static func _crouch(p: Dictionary, c: float) -> void:
	var drop := 0.42 * c
	for part in ["Head", "Torso", "HandL", "HandR"]:
		_move(p, part, Vector3(0.0, -drop, 0.0))
	_move(p, "ShortsHips", Vector3(0.0, -drop * 0.92, -0.04 * c))
	for side in ["L", "R"]:
		var out := -1.0 if side == "L" else 1.0
		_move(p, "Sleeve" + side, Vector3(out * 0.05 * c, -drop * 0.7, 0.1 * c))
		_move(p, "Thigh" + side, Vector3(out * 0.05 * c, -drop * 0.7, 0.12 * c))
		_move(p, "Shin" + side, Vector3(out * 0.03 * c, -drop * 0.3, 0.12 * c))
	# El torso se va un poco hacia adelante al agacharse.
	_turn(p, "Torso", Vector3(0.18 * c, 0.0, 0.0))


## Dobla el torso desde la cintura (rot: x = hacia el pecho, y = girar los
## hombros, z = hacia la punta): mueve la cabeza y las manos con él.
static func _bend(p: Dictionary, rot: Vector3) -> void:
	var b := Basis.from_euler(rot)
	_turn(p, "Torso", rot)
	_turn(p, "Head", rot * 0.6)
	for part in ["Head", "HandL", "HandR"]:
		var base: Vector3 = BASE[part] + p[part].pos
		var rel := base - WAIST
		p[part].pos += (b * rel) - rel


## Patada alternada (pies y canillas hacia adelante y atrás).
static func _kick(p: Dictionary, phase: float, amount: float) -> void:
	var k := sin(phase) * amount
	_move(p, "FootL", Vector3(0.0, 0.0, k))
	_move(p, "FootR", Vector3(0.0, 0.0, -k))
	_move(p, "ShinL", Vector3(0.0, 0.0, k * 0.6))
	_move(p, "ShinR", Vector3(0.0, 0.0, -k * 0.6))
