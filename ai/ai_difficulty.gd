class_name AIDifficulty
extends Resource
## Qué tan bien juega un bot. Se balancea sin tocar código.

@export var display_name: String = "Normal"
## Acelerador máximo (1 = a fondo).
@export_range(0.0, 1.0) var max_throttle: float = 0.95
## Cada cuánto vuelve a decidir (s). Más alto = reacciona más tarde.
@export var think_interval: float = 0.15
## Ruido en el volante (0 = perfecto).
@export var steer_noise: float = 0.15
## Probabilidad de ir a buscar el próximo círculo de velocidad.
@export_range(0.0, 1.0) var ring_seek: float = 0.6
## Probabilidad de equivocarse en un truco (mantener de más y caerse).
@export_range(0.0, 1.0) var trick_fail_chance: float = 0.2
## Probabilidad (por segundo) de saltar para hacer un truco en una recta.
@export var trick_jump_rate: float = 0.15
## Modo olas: probabilidad de hacer el pop al subir una ola.
@export_range(0.0, 1.0) var pop_skill: float = 0.6
## Modo olas: probabilidad de ir a buscar una ola grande que tiene adelante.
@export_range(0.0, 1.0) var wave_seek: float = 0.6
## Probabilidad de derrapar cuando tiene a un rival justo detrás.
@export_range(0.0, 1.0) var aggression: float = 0.4
## Si usa el turbo.
@export var uses_turbo: bool = true
## Cuánto nitro junta antes de usar el turbo.
@export_range(0.0, 1.0) var turbo_threshold: float = 0.6
## Hasta cuánto giro usa el turbo (bajo = solo en recta; alto = también en curvas,
## o sea, lo desperdicia).
@export_range(0.0, 1.0) var turbo_steer_limit: float = 0.35
## Distancia a la que ve las rocas (m).
@export var look_ahead: float = 26.0
## Pulsaciones por segundo al spamear para levantarse. Escala con la dificultad;
## el más rápido (Difícil) es el 75 % de lo que spameaban antes todos (10/s).
## Cada caída sale entre MASH_SPREAD y 100 % de esto, así no se paran todos igual.
@export var mash_rate: float = 6.0
## Línea de carrera: 0 = sigue su camino; 1 = corta siempre por adentro de las
## curvas (el camino más corto), como un experto.
@export_range(0.0, 1.0) var line_skill: float = 0.0
## Cuánto se sale de su línea (m) para ir a buscar una ola o un aro. Los
## mejores no se desvían: las olas les llegan solas a la línea.
@export var detour: float = 40.0
## Cuánto se sale de su línea (m) para ir a buscar un aro (si es más que
## `detour`). Un aro da nitro y un sprint: vale la pena desviarse.
@export var ring_detour: float = 0.0
## Tira el turbo apenas tiene una carga (sobre todo en el aire), sin guardar.
## Así juegan los que mejor juegan: turbo casi todo el tiempo.
@export var eager_turbo: bool = false
## Elige por dónde cruzar cada ola grande (el punto alto más cercano a su
## línea, si el desvío vale el salto). Si no, solo se desvía `detour` metros.
@export var reads_waves: bool = false
## Mantiene el truco apretado lo más posible (el nitro se carga solo
## mientras se aprieta): con trucos SOLTAR, hasta el último momento seguro
## antes de tocar el agua; con TERMINAR, hasta que termina el truco.
@export var holds_to_trick_end: bool = false
## Margen (s) que deja antes de tocar el agua (con trucos SOLTAR, entre
## soltar y tocar el agua; con TERMINAR, para terminar la vuelta).
## Menos margen = más vueltas (y más nitro), con más riesgo.
@export var trick_margin: float = 0.12
## Cuánto acelera mientras esquiva una roca de cerca (1 = no afloja).
@export_range(0.0, 1.0) var rock_throttle: float = 0.6
## Usa el turbo donde rinde: andando todo el tiempo en el agua (y al salir de
## la ola, que sale el doble de alto); en el aire solo justo antes de caer o
## si el nitro de los trucos se pasaría del tope.
@export var saves_turbo_for_waves: bool = false
## Probabilidad de salirse del cono del derrape del rival de adelante (para que
## no lo tire).
@export_range(0.0, 1.0) var evade_skill: float = 0.0
## Metros extra (más allá del alcance del derrape) a los que ya ve que el de
## adelante ocupa su línea y se va a una paralela (no ir en fila: el de
## adelante te tira con un derrape).
@export var shadow_look: float = 0.0
## Metros que deja hasta el borde de la pista (los mejores van más pegados:
## la línea más corta es más corta).
@export var edge_margin: float = 3.0
## Espacio extra (m) que deja al esquivar rocas.
@export var rock_margin: float = 0.0
## Calcula el aterrizaje con el agua de adelante (no la de abajo): no lo
## agarra una ola a mitad de una vuelta de truco.
@export var reads_landing: bool = false
## En la largada sigue unos segundos derecho por su carril (ver
## AIController.START_LANE_TIME) en vez de cerrarse enseguida a la línea: si
## no, todos se juntan en la misma línea, se chocan entre ellos y quedan en
## fila detrás de la persona (fácil de tirar a todos con un derrape).
@export var keeps_start_lane: bool = true
## Con bifurcaciones (ver RouteNetwork): elige una vuelta cualquiera entre las
## que son hasta este tanto más largas que la mejor (0 = siempre la mejor).
@export var route_tolerance: float = 0.1
## Rebufo: probabilidad de ir a buscar la estela de un rival que tiene
## adelante (se decide una vez por rival).
@export_range(0.0, 1.0) var wake_seek: float = 0.2
## Cuánto se sale de su línea (m) para ir por la estela.
@export var wake_detour: float = 2.0
## Rebufo que junta antes de abrirse para pasar al de adelante (en los
## registros, con 0,6 o más lo pasaban 3 de cada 4 veces). Más cerca que el
## alcance de su derrape se abre igual.
@export_range(0.0, 1.0) var pass_amount: float = 0.6
## En los cruces, cambia de camino para ir detrás de un rival (y tomar su
## estela) si el camino de él es a lo sumo estos metros más largo que el suyo.
## 0 = no lo hace.
@export var wake_route_value: float = 0.0
## Final de carrera: en la última vuelta, si va por la estela de un rival a
## menos de FINAL_WAKE_FROM metros de la meta, se queda ahí (aunque ya tenga
## rebufo para pasarlo) hasta estos metros de la meta, y recién ahí ataca.
## 0 = no lo hace (pasa apenas junta rebufo).
@export var final_wake_hold: float = 0.0
## Segundos de margen para abrirse antes de entrar en el alcance del derrape
## del de adelante, según lo rápido que se le acerca (en las simulaciones,
## salir de la estela a menos de 8 m terminaba en derrape casi la mitad de
## las veces).
@export var pull_out_time: float = 0.0

const MASH_SPREAD := 0.8

const NAMES := ["Fácil", "Normal", "Difícil", "Profesional", "Imposible"]
## Elegido en el menú después de los niveles: los bots con dificultades
## repartidas (ver mixed_levels).
const MIXED := 5
const MIXED_NAME := "Mezclados"


## Dificultades repartidas para `count` bots, para que haya de todo un poco:
## de Fácil a Imposible, parejas (con 5 o más, salen todas), en orden al azar.
static func mixed_levels(count: int, rng: RandomNumberGenerator) -> Array[int]:
	var out: Array[int] = []
	var top := NAMES.size() - 1
	for i in count:
		out.append(roundi(float(i) * top / maxf(count - 1, 1)) if count > 1 else 2)
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func preset(level: int) -> AIDifficulty:
	var d := AIDifficulty.new()
	match clampi(level, 0, NAMES.size() - 1):
		0:
			d.display_name = "Fácil"
			d.max_throttle = 0.82
			d.keeps_start_lane = false
			d.think_interval = 0.3
			d.steer_noise = 0.3
			d.ring_seek = 0.3
			d.trick_fail_chance = 0.45
			d.trick_jump_rate = 0.08
			d.aggression = 0.1
			# Usa el turbo tarde (con la barra casi llena) y mal (también en curvas).
			d.uses_turbo = true
			d.turbo_threshold = 0.9
			d.turbo_steer_limit = 0.9
			d.look_ahead = 18.0
			d.pop_skill = 0.25
			d.wave_seek = 0.3
			d.mash_rate = 4.5
			d.route_tolerance = 0.3
			d.wake_seek = 0.0
			d.wake_detour = 0.0
		1:
			d.display_name = "Normal"
		2:
			d.display_name = "Difícil"
			d.max_throttle = 1.0
			d.think_interval = 0.08
			d.steer_noise = 0.05
			d.ring_seek = 0.95
			d.trick_fail_chance = 0.05
			d.trick_jump_rate = 0.25
			d.aggression = 0.85
			d.turbo_threshold = 0.35
			d.look_ahead = 32.0
			d.pop_skill = 0.9
			d.wave_seek = 0.9
			d.mash_rate = 7.5
			d.route_tolerance = 0.05
			d.wake_seek = 0.5
			d.wake_detour = 5.0
		3:
			# Muy bueno, pero no perfecto: casi no se equivoca, va a los aros y a
			# casi todas las olas, y a veces corta por adentro o esquiva el
			# derrape del de adelante. Calcula el aterrizaje con el agua de abajo
			# (alguna ola lo agarra a mitad de un truco).
			d.display_name = "Profesional"
			d.max_throttle = 1.0
			d.think_interval = 0.06
			d.steer_noise = 0.03
			d.ring_seek = 0.92
			d.trick_fail_chance = 0.03
			d.trick_jump_rate = 0.3
			d.aggression = 0.9
			d.turbo_threshold = 0.34
			d.turbo_steer_limit = 0.3
			d.look_ahead = 36.0
			d.pop_skill = 0.93
			d.wave_seek = 0.9
			d.mash_rate = 8.5
			d.line_skill = 0.75
			d.detour = 9.0
			d.ring_detour = 12.0
			d.eager_turbo = true
			d.trick_margin = 0.11
			d.rock_throttle = 0.7
			d.evade_skill = 0.75
			d.shadow_look = 6.0
			d.rock_margin = 0.6
			d.route_tolerance = 0.015
			d.wake_seek = 0.85
			d.wake_detour = 12.0
			d.wake_route_value = 15.0
			d.pull_out_time = 1.0
		4:
			# Lo mejor que se puede jugar, sin ninguna ventaja: la línea más corta
			# siempre, trucos al límite, turbo guardado para salir volando de
			# las olas, ni un error y se para lo más rápido posible.
			d.display_name = "Imposible"
			d.max_throttle = 1.0
			d.think_interval = 0.03
			d.steer_noise = 0.0
			d.ring_seek = 1.0
			d.trick_fail_chance = 0.0
			d.trick_jump_rate = 0.45
			d.aggression = 0.55
			d.turbo_threshold = 0.34
			d.turbo_steer_limit = 0.25
			d.look_ahead = 45.0
			d.pop_skill = 1.0
			d.wave_seek = 1.0
			d.mash_rate = 10.0
			d.line_skill = 1.0
			d.detour = 3.0
			d.ring_detour = 16.0
			d.eager_turbo = true
			d.trick_margin = 0.1
			d.rock_throttle = 0.9
			d.saves_turbo_for_waves = true
			d.evade_skill = 1.0
			d.shadow_look = 8.0
			d.rock_margin = 1.0
			d.edge_margin = 3.0
			d.reads_landing = true
			d.holds_to_trick_end = true
			d.reads_waves = true
			# Siempre la mejor vuelta; la estela, siempre que la tenga a mano
			# (aunque se aparte bastante de su línea: casi siempre conviene).
			d.route_tolerance = 0.0
			d.wake_seek = 1.0
			d.wake_detour = 20.0
			d.wake_route_value = 25.0
			d.pull_out_time = 1.0
	return d
