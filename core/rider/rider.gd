class_name Rider
extends Node3D
## El surfista. Guarda posición, rumbo, velocidad y nitro, y delega el
## comportamiento en la máquina de estados (riding, drifting, airborne, fallen).
## No sabe quién lo controla: pide un RiderInput a su Controller cada frame.
##
## Por ahora se mueve libre sobre el plano (x, z). Cuando exista la isla,
## esto pasa a coordenadas de pista (progress + lateral) con TrackSpace.

signal fell
signal stood_up
signal mash_pressed
signal mash_progress_changed(value: float, stage: RecoveryStage)
signal recovery_stage_changed(stage: RecoveryStage)
signal jumped
signal landed
signal trick_landed(spins: int)
signal trick_failed
## Trucos LIMPIO_JUSTO: soltó A; queda desequilibrado `recover` segundos (0
## si soltó justo al completar un tiempo: limpio).
signal trick_cut(recover: float)
## Completó un tiempo de truco (subió el contador a `spins`): el "cling". Con
## LIMPIO_JUSTO, es el momento de soltar limpio.
signal trick_tick(spins: int)
## Trucos LIMPIO_JUSTO: aterrizó todavía desequilibrado (no se cae, pero
## pierde velocidad y parte del nitro; tambalea).
signal sloppy_landed
signal nitro_changed(value: float, max_value: float)
signal drift_started(side: int)
signal drift_ended
signal drift_hit(victim: Rider)
## Otro surfista lo chocó (strength: 0..1, sale despedido hacia `direction`).
signal bumped(direction: Vector3, strength: float)
## Chocó a otro surfista.
signal bumped_other(victim: Rider)
## Cayó al agua desde un salto alto (strength 0..1): sacudón y salpicón.
signal hard_landed(strength: float)
signal motivation_started
## Atravesó una ola que estaba rompiendo (para la animación, el chapuzón y la cámara).
signal wave_punched
signal turbo_fired
## Apretó turbo y no salió (ya hay una ráfaga en curso, o no tiene carga).
signal turbo_blocked
signal popped
signal ring_collected
signal crashed
## Un géiser lo lanzó al aire.
signal geyser_launched
## Cayó arriba de un arco y rebotó (ver arch_bounce).
signal arch_bounced
## Cambió la cantidad de vueltas del truco en curso (en el aire).
signal live_spins_changed(spins: int)
## Entró a un tubo (ver TubeWave).
signal tube_entered
## Salió del tubo: success = llegó al final (sale con turbo); si no, se cayó.
signal tube_exited(success: bool)
## Se cayó adentro del tubo: lip = lo tapó el labio (si no, lo escupió la espuma).
signal tube_wiped_out(lip: bool)
## Empezó un truco exótico (ver ExoticTrick: el borde, el tubo...).
signal exotic_started(kind: ExoticTrick.Kind)
## Terminó un truco exótico: success = lo completó (bonus y motivación).
signal exotic_finished(kind: ExoticTrick.Kind, success: bool)
## Modo trucos: lo enganchó una ola de borde (ver el estado `lip`).
signal lip_entered
## Salió de la ola de borde: success = aguantó hasta que se disolvió.
signal lip_exited(success: bool)

## En qué punto de la recuperación está: en el agua, acostado sobre la tabla o parado.
enum RecoveryStage { IN_WATER, PRONE, STANDING }

const NITRO_MAX := 1.0
## La barra de nitro tiene 3 cargas: cada toque de turbo gasta una.
const TURBO_CHARGES := 3
const TURBO_CHARGE := NITRO_MAX / TURBO_CHARGES

@export var player_index: int = 0
@export var stats: RiderStats
## Nombre que se muestra (J1, J2, Bot...).
@export var display_name: String = "J1"
## true si lo controla una persona (los bots no cuentan para el volumen épico, etc.).
@export var is_human: bool = true
## Online: lo maneja otra compu (acá solo se lo pone donde ella dice; ver
## NetPuppet). null = se simula acá.
var net: NetPuppet = null
## Online: es una persona que juega en otra compu (no tiene pantalla acá, pero
## la carrera la espera como a las de acá).
var remote_person: bool = false

## Rumbo en radianes (rotación alrededor de Y). 0 = mirando hacia -Z.
var heading: float = 0.0
## Posición y rumbo del paso de física anterior: lo visual (personaje y cámara)
## se dibuja entre ese paso y el actual, así se mueve parejo aunque los cuadros
## por segundo no coincidan con los pasos de física (si no, va a tirones).
var _prev_pos: Vector3
var _prev_heading: float = 0.0
var _has_prev: bool = false
## Más que esto entre dos pasos es un salto a propósito (reaparecer): sin mezcla.
const RENDER_SNAP_DISTANCE := 4.0
var speed: float = 0.0
var vertical_speed: float = 0.0
## true si está apoyado en el agua (no en el aire).
var grounded: bool = true
## Giro aplicado este frame (-1..1), para que la parte visual se incline.
var steer_amount: float = 0.0
var recovery_stage: RecoveryStage = RecoveryStage.STANDING
var water_normal: Vector3 = Vector3.UP
var nitro: float = 0.0
## false en el modo trucos: no se junta nitro (los trucos dan puntos) y no hay
## turbo. La motivación sí.
var nitro_enabled: bool = true
## false en el modo trucos: sin "aire fino" (el techo invisible que frena la
## subida en los saltos muy altos).
var air_ceiling: bool = true
## true en el modo trucos: la ola lanza según su tamaño (las chicas te levantan
## poco, las gigantes mucho), y también si se la pasa por arriba desde atrás.
var wave_sized_launch: bool = false
## Modo trucos: la altura del salto (sobre el agua) es hasta esta parte de la
## altura de la ola (con un mínimo), según lo rápido que se la agarra.
const LAUNCH_HEIGHT_PER_WAVE := 0.85
const LAUNCH_MIN_HEIGHT := 1.2
## Modo trucos: al pasar la cresta desde atrás, salta esta parte de la altura
## de la ola (a toda velocidad; más lento, menos). Hace falta ir al menos a
## BACK_LAUNCH_SPEED m/s.
const BACK_LAUNCH_HEIGHT := 0.5
const BACK_LAUNCH_SPEED := 6.0
## Modo trucos: a esta velocidad de subida (m/s) se agarra la ola "de lleno"
## (sale todo lo que da su tamaño); más despacio, menos (hasta la mitad).
const FULL_LAUNCH_CLIMB := 9.0
## Modo trucos: viene subiendo una ola grande (para saltar al pasar la cresta).
var _climbing_wave: bool = false
## La ola de borde que lo lleva (null si no está en ninguna; ver el estado `lip`).
var lip_wave: Swell = null
## En la ola de borde: equilibrio (-1..1), peligro de caerse (0..1) y
## segundos que le quedan a la ola (para el HUD).
var lip_balance: float = 0.0
var lip_danger: float = 0.0
var lip_time_left: float = 0.0
## En la ola: cuánto recorrió de lo que puede durar (0..1; para la cámara y la
## música).
var lip_progress: float = 0.0
## Modo trucos: la ola que rompe en tubo y lo lleva adentro (ver el estado
## `barrel`; null si no está en ninguna).
var barrel_wave: Swell = null
## El último tubo (modo trucos) en el que estuvo: en ese no vuelve a entrar.
var last_barrel_wave: Swell = null
## Cómo terminó el truco exótico (1 = hasta el final; menos si salió antes,
## por ejemplo saltando del borde): achica el bonus (ver ExoticTrick.bonus_for).
## Lo pone el estado justo antes de finish_exotic.
var exotic_quality: float = 1.0
## Modo trucos, la salida: mientras es mayor que 0 rema solo, acostado, con
## esa fuerza (0..1) aunque no tenga el control, y no se para (ver el estado
## `paddling` y TrickAttack.PADDLE_OUT).
var paddle_out: float = 0.0
## Modo trucos, la salida: 1 = la cámara lo mira de frente (con la isla
## atrás); baja a 0 y la cámara queda detrás, como siempre (ver ChaseCamera).
var intro_view: float = 0.0
## Lo que hay debajo cuando va montado en algo que no es agua (el lomo de la
## ballena): null si no.
var mount: Node3D = null
## Algo sólido que flota y se surfea por arriba (una rampa: ver RampPiece),
## mientras lo tiene debajo: su superficie es el piso cuando queda más alta
## que el agua (ver water_height). Lo pone y lo saca la pieza; null si no hay.
## Tiene deck_height(p: Vector3) -> float (-INF donde no está) y
## deck_normal(p: Vector3, fallback: Vector3) -> Vector3.
var deck: Object = null
## El truco exótico que está haciendo (ExoticTrick.Kind.NONE si ninguno) y
## cuánto lleva (0..1: para la música; ver ExoticTrick).
var exotic: ExoticTrick.Kind = ExoticTrick.Kind.NONE
var exotic_progress: float = 0.0
## Modo trucos, "concentración": yendo derecho hacia una ola un rato, la
## velocidad va subiendo (0..1: cuánto; ver TrickAttack). La máxima sube hasta
## FOCUS_SPEED_MULT.
var focus: float = 0.0
const FOCUS_SPEED_MULT := 2.0
## Carga del salto (0..1) mientras se mantiene ESPACIO en el agua.
var jump_charge: float = 0.0
## Avance del truco en curso (radianes): cada TAU es un "tiempo" de truco
## (TAU / trick_spin_speed segundos). El contador (x1, x2...) y el nitro van
## por tiempo: los trucos largos suman más.
var trick_angle: float = 0.0
## Trucos en el aire: cortos (1 tiempo), medianos (2) y largos (3).
## (Pensados para leerse desde la cámara, que va detrás.)
enum Trick {
	SPIN, KICKFLIP, TRE_FLIP, VARIAL,
	HELICOPTER, BARREL_ROLL, SPIN_FLIP, OVERBOARD,
	HEADSPIN, WINDMILL,
	BACKFLIP, SUPERMAN,
}
## Nombre de cada truco (para el visor de trucos, tecla G).
const TRICK_NAMES: Array[String] = [
	"Giro de tabla", "Kickflip", "360 flip", "Varial",
	"Helicóptero", "Vuelta de costado", "Giro con flip", "Fuera de la tabla",
	"Giro de cabeza", "Molino",
	"Mortal hacia atrás", "Superman",
]
## Velocidad del juego mientras se mira un truco con el visor (cámara lenta).
const TRICK_PREVIEW_TIME_SCALE := 0.35
## Visor de trucos: salta solo y hace este truco, en cámara lenta.
var trick_preview: bool = false
signal trick_preview_started(trick_name: String, index: int, total: int)
## Cómo funcionan los trucos en el aire. Hay dos estilos para probar y
## elegir; se cambia acá (`trick_style`) y listo:
##  1 = TERMINAR: al soltar A, el truco en curso se termina a velocidad normal
##      y cuenta entero; si toca el agua antes de terminarlo, se cae.
##  2 = SOLTAR: al soltar A cuenta lo completado (lo que muestra el contador)
##      y la tabla vuelve rápido a su lugar sin poder tirarlo; solo se cae si
##      toca el agua con A apretada. Bajando salen trucos más cortos.
##  3 = LIMPIO_JUSTO: como SOLTAR (cuenta lo completado y solo te caés si
##      tocás el agua con A apretada), pero al soltar el truco se corta en el
##      acto: si iba por la mitad, queda desequilibrado un momento. Si se
##      acomoda antes de tocar el agua: aterrizaje limpio (todo el premio).
##      Si no: aterrizaje justo (pierde velocidad y parte del nitro).
enum TrickStyle { TERMINAR = 1, SOLTAR = 2, LIMPIO_JUSTO = 3 }
static var trick_style: TrickStyle = TrickStyle.LIMPIO_JUSTO
## El último aterrizaje con trucos fue limpio (con LIMPIO_JUSTO puede ser justo).
var last_landing_clean: bool = true
## Cuántos tiempos dura cada truco.
const TRICK_UNITS: Array[int] = [1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 2, 2]
## Trucos del salto actual, en orden (se eligen al empezar cada uno).
var trick_kinds: Array[int] = []
## Ya eligió su primer truco de la partida.
var _did_first_trick: bool = false
## Primeros trucos que ya eligieron los demás surfistas (para no repetirlos).
static var _first_tricks_taken: Array[int] = []
## Tiempos de truco ya completos en este salto (lo lleva el estado del aire).
var trick_units_done: int = 0
## Tiempos de truco que ya cuentan en este salto: los completos de las veces
## que soltó A (lo que quedaba a medias al soltar no cuenta).
var trick_scored: int = 0
## Tiempos de truco (trick_units_now) cuando empezó a mantener A esta vez.
var trick_hold_start: float = 0.0
## Soltó A con un truco a medias: la tabla vuelve rápido a su lugar (solo se
## ve; ya no cuenta ni puede tirarlo al agua).
var trick_releasing: bool = false
## Trucos LIMPIO_JUSTO: segundos que le faltan para acomodarse después de
## cortar un truco a la mitad (mientras, no puede empezar otro).
var trick_recover: float = 0.0
## Apretando abajo en el aire: cae más rápido (ver update_air). Lo pone el
## estado del aire.
var diving: bool = false
## Lado del derrape: -1 izquierda, 1 derecha, 0 sin derrapar.
var drift_side: int = 0
## Entrada del frame actual (la leen los estados al entrar).
var input: RiderInput = RiderInput.new()
## Si es true, el Rider ignora los controles (cuenta regresiva, por ejemplo).
var controls_locked: bool = false
## Tiempo que le queda al mini sprint automático (motivación).
var motivation_timer: float = 0.0
## Empujón de un choque (m/s, de costado): lo desvía y se va apagando.
var shove := Vector3.ZERO
## Choques recientes con cada surfista (para no contar el mismo dos veces).
var _bump_cooldown: Dictionary = {}
## Distancia entre dos surfistas para que se choquen (m).
const BUMP_RADIUS := 1.1
## Del empujón: cuánto se lleva el chocado y cuánto el que choca (casi nada).
## Contra uno del desfile, el que corre rebota con esto (ver _bump_riders).
const PARADE_BOUNCE := 0.6
const BUMP_VICTIM := 1.15
const BUMP_HITTER := 0.12
## Tabla a menos de esto (m) del agua: todavía la está tocando (sin trucos).
const BODY_IN_WATER := 0.12
## Paso (s) con que se sigue el vuelo para prever el choque con el agua.
const LAND_PREDICT_STEP := 0.04
## Desde esta velocidad de caída (m/s) el aterrizaje es "fuerte".
const HARD_LAND_SPEED := 11.0
## El empujón se apaga a este ritmo (m/s²).
const SHOVE_DECEL := 7.0
## Cuánto gira (rad) el chocado hacia donde lo empujan, con un choque fuerte.
const BUMP_TURN := 0.5
## Al decidir quién choca a quién: cuánto pesa estar doblando hacia el otro
## (además de hacia dónde apunta).
const BUMP_STEER_WEIGHT := 0.35
## Modo sumo (ver SumoMatch): los choques son de pelea. Al caído también se lo
## choca (y sale despedido más lejos: FALLEN_SHOVE), y un choque de frente,
## parejo, empuja a los dos (ver _clash_pair) en vez de mandar a volar a uno
## solo. En los demás modos queda en false: todo como siempre.
var sumo_bumps: bool = false
## Modo sumo: al caído, el empujón le llega multiplicado por esto.
const FALLEN_SHOVE := 1.4
## Modo sumo: si la diferencia entre cuánto apunta uno al otro (ver _aim_at)
## es menor que esto, el choque es parejo y el empujón se reparte.
const CLASH_BAND := 0.6
## Modo sumo: velocidad de choque máxima que cuenta para el empujón (m/s). Un
## choque de frente a fondo llega a 26; sin tope, saldrían los dos del corral.
const CLASH_MAX_CLOSING := 18.0
## Modo sumo: ya está afuera de la ronda. No choca con nadie ni lo tira un
## derrape (queda en el agua, mirando, hasta la ronda siguiente).
var sidelined: bool = false
## true mientras el turbo está empujando (para efectos visuales).
var turbo_active: bool = false
## true cuando ya cruzó la meta (festeja).
var race_finished: bool = false
## Desfile: ya llegó y lo lleva la carrera por la pista, en fila con los demás
## que llegaron (RaceManager pone adónde va cada paso: parade_to, parade_heading
## y parade_speed). Sin controles: no se cae, no salta, no derrapa, no tira a
## nadie ni da rebufo. Los que siguen corriendo chocan contra él como contra
## algo firme (no se lo atraviesa, pero tampoco los empuja).
var parading: bool = false
var parade_to := Vector3.ZERO
var parade_heading: float = 0.0
var parade_speed: float = 0.0
## En el desfile, si quedó en el aire, baja al agua a esta velocidad (m/s).
const PARADE_SETTLE_SPEED := 8.0
## Modo olas: tiempo que queda del A apretado subiendo la ola (para el pop).
var pop_buffer: float = 0.0
## Tiempo desde que una ola lo lanzó (-1 si no fue una ola).
var wave_air_time: float = -1.0
## Velocidad hacia arriba con la que lo lanzó la ola (para el pop tardío).
var launch_speed: float = 0.0
## Si ya hizo el pop en este salto.
var did_pop: bool = false
## Si en este salto se puede hacer truco (en el saltito no: no daría el tiempo).
var can_trick: bool = true
## Handicap (0..1): cuánto ayuda el juego por ir atrás. Lo calcula RaceManager.
var catchup: float = 0.0
## Ritmo (1 = normal): el maestro del tutorial lo usa para ir justo delante
## de quien aprende, ni muy lejos ni muy cerca (ver CoachController).
var pace: float = 1.0
## Rebufo: en la estela de otro sube la velocidad máxima (ver Slipstream). Lo
## prende RaceManager en las carreras (en el modo libre y en el de trucos, no).
var slipstream_enabled: bool = false
var slipstream: Slipstream
var water: Water
## Modo libre: sin aceleración automática; quieto o lento, rema acostado.
var free_ride: bool = false
## El combo más grande que aterrizó en la carrera (para los resultados).
var best_combo: int = 0
## Vueltas del truco en curso (para el contador del HUD); 0 si no está girando.
var live_spins: int = 0:
	set(value):
		if value != live_spins:
			live_spins = value
			live_spins_changed.emit(value)

## Tiempo que le queda a la ráfaga de turbo en curso (s).
var turbo_time: float = 0.0
## Para no repetir el "atravesar la ola" seguido.
var _punch_cooldown: float = 0.0
## Apretó A fuera de tiempo en esta ola: ya no hay pop hasta la próxima.
var pop_locked: bool = false
## Tiene una pantalla propia que lo sigue (jugador, o bot en la demo).
var has_view: bool = false
## Para repartir entre cuadros el chequeo de los bots sin pantalla.
var _punch_tick: int = 0
## Bots sin pantalla: el chapuzón se revisa cada tantos cuadros (solo se ve
## de lejos en la pantalla de otro).
const PUNCH_CHECK_EVERY_NO_VIEW := 6
## Con pantalla propia, cada tantos cuadros (es la cuenta más cara del juego:
## revisa la malla del agua tal como se dibuja; a 30 por segundo no se nota).
const PUNCH_CHECK_EVERY_VIEW := 2
## Bots sin pantalla: si no hay ninguna persona a esta distancia, ni se revisa
## (nadie ve el chapuzón).
const PUNCH_SEEN_DISTANCE := 60.0
## Tiempo mínimo entre dos chapuzones (s).
const PUNCH_MIN_GAP := 0.3
## La cara estaba adentro de una ola el frame anterior.
var _face_in_wave: bool = false
## El tubo en el que está (null si no está en ninguno).
var tube: TubeWave = null
## Equilibrio adentro del tubo (-1..1; ver el estado `tube`) y cuánto peligro
## hay de caerse (0..1, para el aviso del HUD).
var tube_balance: float = 0.0
var tube_danger: float = 0.0
var _steer_smoothed: float = 0.0

@onready var controller: BaseController = $Controller
@onready var state_machine: RiderStateMachine = $StateMachine
@onready var visual: RiderVisual = $Visual


func _ready() -> void:
	add_to_group("riders")
	if stats == null:
		stats = RiderStats.new()
	slipstream = Slipstream.new(self)
	water = GameSession.find_in_scene(self, "water") as Water
	heading = rotation.y
	position.y = water_height()
	# Remar acostado (modo libre).
	var paddling := RiderState.new()
	paddling.set_script(preload("res://core/rider/states/state_paddling.gd"))
	paddling.name = "Paddling"
	state_machine.add_child(paddling)
	# En el borde de una ola de borde (modo trucos).
	var lip := RiderState.new()
	lip.set_script(preload("res://core/rider/states/state_lip.gd"))
	lip.name = "Lip"
	state_machine.add_child(lip)
	# Adentro del tubo de una ola que rompe (modo trucos; ver Swell.peel_w).
	var barreling := RiderState.new()
	barreling.set_script(preload("res://core/rider/states/state_barrel.gd"))
	barreling.name = "Barrel"
	state_machine.add_child(barreling)
	# Sobre el lomo de la ballena (modo trucos; ver Whale).
	var whaling := RiderState.new()
	whaling.set_script(preload("res://core/rider/states/state_whale.gd"))
	whaling.name = "Whale"
	state_machine.add_child(whaling)
	# Adentro de un tubo (ver TubeWave).
	var tubing := RiderState.new()
	tubing.set_script(preload("res://core/rider/states/state_tube.gd"))
	tubing.name = "Tube"
	state_machine.add_child(tubing)
	visual.setup(self)
	state_machine.setup(self)
	var sounds := RiderAudio.new()
	sounds.name = "Audio"
	add_child(sounds)
	sounds.setup(self)


func _physics_process(delta: float) -> void:
	# La física va en pasos fijos (1/60 s, ver project.godot): la misma altura,
	# velocidad y distancia con cualquier cantidad de FPS. Lo visual (animación,
	# cámara, HUD) se dibuja en _process y solo lee este estado.
	_prev_pos = position
	_prev_heading = heading
	_has_prev = true
	if net:
		net.step(self)
		return
	if parading:
		_parade_step(delta)
		return
	input = controller.get_input(delta)
	if controls_locked:
		input = RiderInput.new()
	motivation_timer = maxf(0.0, motivation_timer - delta)
	arch_grace = maxf(0.0, arch_grace - delta)
	if pop_buffer > 0.0:
		pop_buffer = maxf(0.0, pop_buffer - delta)
		# Apretó y la ola no lo lanzó a tiempo: se le pasó el momento.
		if pop_buffer <= 0.0 and grounded:
			pop_locked = true
	# Fuera de las olas grandes se vuelve a poder (para la próxima ola).
	if grounded and pop_locked and not on_big_wave(0.1):
		pop_locked = false
	_punch_cooldown = maxf(0.0, _punch_cooldown - delta)
	# Handicap: nitro de a poco.
	if catchup > 0.0 and not controls_locked:
		add_nitro(stats.catchup_nitro_trickle * catchup * delta)
	_top_up_first_charge(delta)
	# Turbo en ráfagas: cada toque dispara una (mantener no hace nada).
	turbo_time = maxf(0.0, turbo_time - delta)
	if input.turbo_pressed and nitro_enabled and not is_fallen() and not in_tube() and not fire_turbo():
		turbo_blocked.emit()
	if wave_air_time >= 0.0:
		wave_air_time += delta
	turbo_active = false
	state_machine.update(delta, input)
	if slipstream_enabled:
		slipstream.update(delta)
	_bump_riders()
	if shove != Vector3.ZERO:
		position += shove * delta
		shove = shove.move_toward(Vector3.ZERO, SHOVE_DECEL * delta)
	rotation.y = heading
	_check_wave_punch()


## Un paso del desfile: va adonde lo lleva la carrera, sobre el agua, parado
## en la tabla (festeja; ver RiderVisual).
func _parade_step(delta: float) -> void:
	input = RiderInput.new()
	controls_locked = true
	slipstream_enabled = false
	if state_machine.current_name != &"riding":
		state_machine.transition_to(&"riding")
	drift_side = 0
	turbo_active = false
	turbo_time = 0.0
	motivation_timer = 0.0
	shove = Vector3.ZERO
	steer_amount = 0.0
	speed = parade_speed
	position.x = parade_to.x
	position.z = parade_to.z
	heading = parade_heading
	var h := water_height()
	if position.y > h + 0.05:
		# Llegó en el aire: baja al agua sin caerse.
		position.y = move_toward(position.y, h, PARADE_SETTLE_SPEED * delta)
		vertical_speed = 0.0
		grounded = position.y <= h + 0.05
	else:
		stick_to_water(delta, false)
	_bump_riders()
	rotation.y = heading


## Elige el próximo truco del salto: al azar entre los que duran como mucho
## `max_units` tiempos (los que llegan a terminarse antes de caer), nunca el
## mismo que el anterior. Devuelve false si no entra ninguno.
## Estilos SOLTAR y LIMPIO_JUSTO: bajando, deja afuera los que ocupan todo el aire que queda:
## así en el final del salto salen cortos, que se terminan y suman, en vez de uno
## largo que queda a medias al soltar.
func choose_next_trick(max_units: int) -> bool:
	if release_tricks() and vertical_speed < 0.0 and max_units > 1:
		max_units -= 1
	var options: Array[int] = []
	var last: int = trick_kinds[-1] if not trick_kinds.is_empty() else -1
	for k in Trick.size():
		if TRICK_UNITS[k] <= max_units and k != last:
			options.append(k)
	if options.is_empty():
		return false
	if not _did_first_trick:
		# El primer truco de cada surfista es distinto del primero de los demás
		# (si no, en la largada saltan todos juntos y pueden hacer el mismo).
		var fresh := options.filter(func(k: int) -> bool: return not k in _first_tricks_taken)
		if fresh.is_empty():
			_first_tricks_taken.clear()
		else:
			options.assign(fresh)
	var pick: int = options[randi() % options.size()]
	if not _did_first_trick:
		_did_first_trick = true
		_first_tricks_taken.append(pick)
	trick_kinds.append(pick)
	return true


## Tiempos de truco hechos en este salto, contando el que está en curso.
func trick_units_now() -> float:
	return trick_units_done + trick_angle / TAU


## Trucos LIMPIO_JUSTO: dónde está respecto del tiempo de truco más cercano
## (en tiempos): negativo antes de completarlo, positivo después (-0.5..0.5).
func trick_beat_offset() -> float:
	var u := trick_units_now()
	return u - roundf(u)


## Trucos LIMPIO_JUSTO: soltar A ahora es limpio (está en la ventana de un
## tiempo: un poco antes o un poco después de completarlo).
func release_is_clean() -> bool:
	var off := trick_beat_offset()
	return off >= -stats.trick_cut_early_units and off <= stats.trick_cut_clean_units


## Truco que cubre el tiempo `u` del salto: [índice, tiempo de inicio, largo].
## Índice -1 si todavía no se eligió ninguno para ese momento.
func trick_at(u: float) -> Array:
	var start := 0
	for i in trick_kinds.size():
		var units: int = TRICK_UNITS[trick_kinds[i]]
		if u < start + units - 0.0001:
			return [i, start, units]
		start += units
	return [-1, start, 0]


## Visor de trucos: salta bien alto y hace el truco `kind` solo, en cámara
## lenta, para mirarlo con calma. Al aterrizar todo vuelve a la normalidad.
func preview_trick(kind: int) -> void:
	if is_fallen():
		return
	var unit_time := TAU / stats.trick_spin_speed
	# Aire suficiente para el truco y un margen (sin el freno del aire fino).
	var air := TRICK_UNITS[kind] * unit_time + stats.trick_hold_delay + 0.5
	position.y = water_height() + 0.3
	vertical_speed = stats.gravity * air * 0.5
	grounded = false
	can_trick = true
	did_pop = false
	wave_air_time = -1.0
	# Primero el estado (al salir de uno se apaga el visor), después el visor.
	state_machine.transition_to(&"airborne")
	trick_preview = true
	trick_kinds.assign([kind])
	trick_units_done = 0
	Engine.time_scale = TRICK_PREVIEW_TIME_SCALE
	trick_preview_started.emit(TRICK_NAMES[kind], kind, Trick.size())


## Termina el visor de trucos (al aterrizar o caerse).
func end_trick_preview() -> void:
	if trick_preview:
		trick_preview = false
		Engine.time_scale = 1.0


## Truco en curso (-1 si no está haciendo ninguno).
func current_trick() -> int:
	if trick_angle <= 0.0:
		return -1
	var t := trick_at(trick_units_now())
	return trick_kinds[t[0]] if t[0] >= 0 else -1


## Cuánto va del truco en curso (0..1).
func current_trick_phase() -> float:
	var u := trick_units_now()
	var t := trick_at(u)
	if t[0] < 0:
		return 0.0
	return clampf((u - float(t[1])) / float(t[2]), 0.0, 1.0)


## trick_angle en el que termina el truco en curso (el giro se completa hasta ahí).
func trick_end_angle() -> float:
	var t := trick_at(trick_units_now())
	if t[0] < 0:
		return ceilf(trick_angle / TAU - 0.001) * TAU
	return float(t[1] + t[2] - trick_units_done) * TAU


## Choques entre surfistas: si dos se tocan, el que va hacia el otro lo empuja
## (más fuerte cuanto más rápido lo choca) y casi no se desvía. El chocado sale
## despedido hacia el otro lado y gira para ese lado (su cámara también), pero
## no se cae. Cada par lo resuelve uno solo de los dos (el de id más chico).
func _bump_riders() -> void:
	for k in _bump_cooldown.keys():
		_bump_cooldown[k] = float(_bump_cooldown[k]) - get_physics_process_delta_time()
		if _bump_cooldown[k] <= 0.0:
			_bump_cooldown.erase(k)
	# Adentro del tubo no se choca (van todos a la misma velocidad). Caído
	# tampoco, salvo en el modo sumo (ver sumo_bumps).
	var down := is_fallen()
	if sidelined or in_tube() or (down and not sumo_bumps):
		return
	for node in get_tree().get_nodes_in_group("riders"):
		var other := node as Rider
		if other == null or other == self or other.sidelined or other.in_tube() or other.get_instance_id() < get_instance_id():
			continue
		var other_down := other.is_fallen()
		if other_down and (down or not other.sumo_bumps):
			continue
		# Solo los de la misma partida (en los tests puede haber varias abiertas).
		if other.water != water:
			continue
		var rel := other.position - position
		if absf(rel.y) > 1.6:
			continue
		rel.y = 0.0
		var dist := rel.length()
		if dist >= BUMP_RADIUS or dist < 0.001:
			continue
		var n := rel / dist
		var overlap := BUMP_RADIUS - dist
		# Contra uno del desfile: es firme (no se mueve ni sale empujado) y el
		# que corre rebota un poco, nada más.
		if parading or other.parading:
			if parading and other.parading:
				continue
			var racer := other if parading else self
			var away := n if parading else -n
			racer.position += away * overlap
			var closing_p := (racer.forward() * racer.speed + racer.shove).dot(-away)
			if closing_p > 0.6 and not racer._bump_cooldown.has(self if parading else other):
				racer._bump_cooldown[self if parading else other] = 0.45
				racer.shove += away * closing_p * PARADE_BOUNCE
			continue
		# Se separan (sin quedar uno adentro del otro).
		position -= n * overlap * 0.5
		other.position += n * overlap * 0.5
		var va := forward() * speed + shove
		var vb := other.forward() * other.speed + other.shove
		var closing := (va - vb).dot(n)
		if closing < 0.6 or _bump_cooldown.has(other) or other._bump_cooldown.has(self):
			continue
		_bump_cooldown[other] = 0.45
		# Choca el que se mueve contra el otro (hacia dónde apunta y si dobla
		# hacia él), aunque vaya más lento: el otro sale empujado y gira.
		var a_in := _aim_at(n)
		var b_in := other._aim_at(-n)
		if sumo_bumps:
			# Al caído lo choca el que está parado, siempre.
			if down:
				_shove_pair(other, self, -n, minf(closing, CLASH_MAX_CLOSING))
			elif other_down:
				_shove_pair(self, other, n, minf(closing, CLASH_MAX_CLOSING))
			else:
				_clash_pair(self, other, n, minf(closing, CLASH_MAX_CLOSING), a_in - b_in)
		elif a_in >= b_in:
			_shove_pair(self, other, n, closing)
		else:
			_shove_pair(other, self, -n, closing)


## Cuánto va en contra de lo que está en la dirección `n` (de él hacia el
## otro): hacia dónde apunta (sin importar la velocidad) más si está doblando
## hacia ese lado.
func _aim_at(n: Vector3) -> float:
	var toward := forward().dot(n)
	var steer_toward := steer_amount * signf(n.dot(right()))
	return toward + BUMP_STEER_WEIGHT * steer_toward


static func _shove_pair(hitter: Rider, victim: Rider, n: Vector3, closing: float) -> void:
	var fallen_mult := FALLEN_SHOVE if victim.sumo_bumps and victim.is_fallen() else 1.0
	victim.shove += n * closing * BUMP_VICTIM * fallen_mult
	hitter.shove -= n * closing * BUMP_HITTER
	# El chocado gira hacia donde sale despedido (si lo chocan de la derecha,
	# hacia la izquierda).
	var strength := clampf(closing / 10.0, 0.0, 1.0)
	var side := signf(n.dot(victim.right()))
	victim.heading -= side * BUMP_TURN * strength
	victim.bumped.emit(n, strength)
	hitter.bumped_other.emit(victim)


## Modo sumo: choque entre dos parados. `lead` es cuánto más apunta `a` a `b`
## que `b` a `a` (ver _aim_at). Si uno le apunta claramente al otro (de costado,
## de atrás), es como siempre: el otro se lleva todo el empujón. Si van los dos
## de frente, parejo, el empujón se reparte y salen los dos para atrás.
static func _clash_pair(a: Rider, b: Rider, n: Vector3, closing: float, lead: float) -> void:
	# 1: `a` choca a `b`. 0: `b` choca a `a`. En el medio, se reparte.
	var k := clampf(0.5 + lead / (2.0 * CLASH_BAND), 0.0, 1.0)
	var strength := clampf(closing / 10.0, 0.0, 1.0)
	var to_b := lerpf(BUMP_HITTER, BUMP_VICTIM, k)
	var to_a := lerpf(BUMP_HITTER, BUMP_VICTIM, 1.0 - k)
	b.shove += n * closing * to_b
	a.shove -= n * closing * to_a
	b.heading -= signf(n.dot(b.right())) * BUMP_TURN * strength * k
	a.heading -= signf((-n).dot(a.right())) * BUMP_TURN * strength * (1.0 - k)
	if k >= 0.5:
		b.bumped.emit(n, strength * k)
		a.bumped_other.emit(b)
	if k <= 0.5:
		a.bumped.emit(-n, strength * (1.0 - k))
		b.bumped_other.emit(a)


## Transform con que se dibuja: entre el paso de física anterior y el actual
## (según cuánto del próximo paso ya pasó). Lo usan el personaje y la cámara.
func render_transform() -> Transform3D:
	if not _has_prev or not is_physics_processing() or _prev_pos.distance_to(position) > RENDER_SNAP_DISTANCE:
		return global_transform
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var local := Transform3D(
		Basis(Vector3.UP, lerp_angle(_prev_heading, heading, f)), _prev_pos.lerp(position, f)
	)
	var parent := get_parent() as Node3D
	return parent.global_transform * local if parent else local


## Hacia dónde mira lo que se dibuja (ver render_transform).
func render_forward() -> Vector3:
	return -render_transform().basis.z


func forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func right() -> Vector3:
	return Vector3(cos(heading), 0.0, -sin(heading))


func move_forward(delta: float) -> void:
	position += forward() * speed * delta


## Gira con algo de inercia; cuesta más girar a poca velocidad.
func apply_steer(amount: float, delta: float, factor: float = 1.0) -> void:
	_steer_smoothed = move_toward(_steer_smoothed, amount, stats.steer_response * delta)
	steer_amount = _steer_smoothed * factor
	var speed_factor := clampf(0.35 + speed / stats.max_speed, 0.35, 1.0)
	heading -= _steer_smoothed * stats.turn_speed * factor * speed_factor * delta


func reset_steer() -> void:
	_steer_smoothed = 0.0
	steer_amount = 0.0


## Steer suavizado actual (-1..1).
func current_steer() -> float:
	return _steer_smoothed


## Acelera / frena según el acelerador. El turbo (si hay nitro) y la
## motivación suben la velocidad máxima; el rebufo multiplica lo que dé eso
## (con turbo también).
func apply_throttle(throttle: float, delta: float, turbo: bool = false) -> void:
	var top := stats.max_speed * speed_mult()
	var target := top * maxf(throttle, 0.0)
	var rate := stats.acceleration
	if motivation_timer > 0.0:
		target = maxf(target, top * stats.motivation_speed_mult)
		rate *= 2.0
	if focus > 0.0 and throttle > 0.0:
		target = maxf(target, top * lerpf(1.0, FOCUS_SPEED_MULT, focus))
		# Que llegue: sube con la concentración, no con la aceleración de siempre.
		rate = maxf(rate, stats.acceleration * 2.0)
	if turbo_request(turbo):
		turbo_active = true
		target = maxf(target, top * stats.turbo_speed_mult)
		rate = stats.acceleration * stats.turbo_accel_mult
	target *= slipstream_mult()
	if speed > target:
		rate = stats.brake_decel if throttle < -0.1 else stats.coast_decel
	speed = move_toward(speed, target, rate * delta)


## true mientras hay una ráfaga de turbo en curso.
func turbo_request(_pressed: bool = false) -> bool:
	return turbo_time > 0.0


## Cargas de turbo completas que tiene (0..3).
func turbo_charges() -> int:
	return int(floor((nitro + 0.0001) / TURBO_CHARGE))


## Dispara una ráfaga de turbo si tiene una carga. Mientras dura una ráfaga no
## se puede disparar otra (no gasta cargas de más). Devuelve true si salió.
func fire_turbo() -> bool:
	if turbo_charges() < 1 or turbo_time > 0.0:
		return false
	add_nitro(-TURBO_CHARGE)
	turbo_time = stats.turbo_burst_time
	turbo_fired.emit()
	return true


## Mini sprint automático tras pasar por un círculo o tirar a alguien.
## Truco exótico (ver ExoticTrick): lo llama el estado que lo hace, al
## empezar, en cada paso (con cuánto lleva) y al terminar.
func start_exotic(kind: ExoticTrick.Kind) -> void:
	exotic = kind
	exotic_progress = 0.0
	exotic_quality = 1.0
	exotic_started.emit(kind)


func update_exotic(progress: float) -> void:
	exotic_progress = clampf(progress, 0.0, 1.0)


## Al completarlo: motivación (sale disparado). Si se cayó, nada (se queda con
## lo que juntó).
func finish_exotic(success: bool) -> void:
	var kind := exotic
	if kind == ExoticTrick.Kind.NONE:
		return
	exotic = ExoticTrick.Kind.NONE
	exotic_progress = 0.0
	if success:
		trigger_motivation()
	exotic_finished.emit(kind, success)


func trigger_motivation() -> void:
	if motivation_timer <= 0.0:
		motivation_started.emit()
	motivation_timer = stats.motivation_time


## Un géiser explota abajo: sale volando hacia arriba (puede hacer trucos).
func geyser_launch(speed: float) -> void:
	if net or is_fallen() or not grounded:
		return
	position.y += 0.2
	vertical_speed = maxf(vertical_speed, speed)
	grounded = false
	can_trick = true
	did_pop = false
	wave_air_time = 0.0
	state_machine.transition_to(&"airborne")
	geyser_launched.emit()


## Cayó arriba de un arco: rebota hacia adelante y arriba, con motivación (en
## vez de caerse). Queda a `top_y` (justo arriba de lo que tocó), sube
## ARCH_BOUNCE_HEIGHT m, va al menos a su velocidad máxima y, si no venía hacia
## `dir` (el sentido de la carrera, en el plano), se endereza para ese lado.
## Por ARCH_BOUNCE_GRACE s no choca los arcos (va pasándolo).
func arch_bounce(top_y: float, dir: Vector2) -> void:
	if net:
		return
	position.y = maxf(position.y, top_y)
	vertical_speed = maxf(vertical_speed, sqrt(2.0 * stats.gravity * ARCH_BOUNCE_HEIGHT))
	grounded = false
	var f := forward()
	if dir.length() > 0.1 and Vector2(f.x, f.z).normalized().dot(dir.normalized()) < ARCH_BOUNCE_KEEP:
		heading = atan2(-dir.x, -dir.y)
	speed = maxf(speed, stats.max_speed)
	arch_grace = ARCH_BOUNCE_GRACE
	trigger_motivation()
	arch_bounced.emit()


## Cuánto sube (m) al rebotar arriba de un arco, cuánto rato (s) después no
## choca los arcos, y hasta qué ángulo (coseno) con el sentido de la carrera
## sigue para donde iba.
const ARCH_BOUNCE_HEIGHT := 2.5
const ARCH_BOUNCE_GRACE := 0.5
const ARCH_BOUNCE_KEEP := 0.5
## Mientras es más que 0, no choca los arcos (ver arch_bounce).
var arch_grace: float = 0.0


## Choque (roca, isla): se cae y queda en `safe_position`, fuera del obstáculo.
func crash(safe_position: Vector3) -> void:
	if net:
		return
	position.x = safe_position.x
	position.z = safe_position.z
	speed = minf(speed, 3.0)
	crashed.emit()
	if not is_fallen():
		fall()


func water_height() -> float:
	if water == null:
		return 0.0
	# (Con una ola cerrada en tubo, la superficie de abajo del surfista: el
	# piso si está adentro, el techo si va por arriba.)
	var h := water.height_below(position.x, position.z, position.y)
	# Sobre algo que flota (una rampa), su superficie si es más alta.
	if deck != null:
		h = maxf(h, deck.deck_height(position))
	return h


## Pega al Rider a la superficie. Devuelve true si la ola lo lanzó al aire:
## pasa cuando la superficie "se cae" más rápido que la gravedad (al pasar la
## cresta con velocidad). Cuanto más rápido sube, más alto sale.
func stick_to_water(delta: float, allow_launch: bool = true) -> bool:
	var h := water_height()
	# Con el techo de un tubo encima no se sale volando (se iría al techo).
	if allow_launch and water and water.under_roof(position.x, position.z, h):
		allow_launch = false
	var ballistic_y := position.y + vertical_speed * delta - 0.5 * stats.gravity * delta * delta
	# Solo las olas grandes lanzan; las olitas de fondo son decorado.
	if (
		allow_launch
		and vertical_speed > stats.min_launch_speed
		and ballistic_y > h
		and on_big_wave(0.3)
		# Modo trucos: solo arriba, en la cresta (no a mitad de subida por las
		# olitas de fondo: se despegaba con un saltito antes de llegar).
		and (not wave_sized_launch or _near_crest())
	):
		position.y = ballistic_y
		var boost := stats.wave_launch_boost * jump_mult()
		if turbo_active:
			boost *= stats.turbo_launch_mult
		vertical_speed = (vertical_speed - stats.gravity * delta) * boost
		if wave_sized_launch:
			# Según el tamaño de la ola (y lo rápido que se la agarró): las chicas
			# levantan poco, las gigantes mucho.
			var full := clampf(vertical_speed / FULL_LAUNCH_CLIMB, 0.5, 1.0)
			vertical_speed = _launch_speed_for(LAUNCH_HEIGHT_PER_WAVE * full)
		elif water:
			# Una ola achicada ahí (partida por un arco, apagándose cerca de uno o
			# de la costa, naciendo o yéndose) levanta en proporción: a la mitad
			# de su altura, la mitad de alto. Entera, igual que siempre.
			vertical_speed *= sqrt(water.swell_fullness_at(position.x, position.z))
		_launched()
		return true
	var follow := clampf((h - position.y) / delta, -30.0, 30.0)
	# Modo trucos: venía subiendo una ola grande (por ejemplo la parte de atrás,
	# que sube despacio y no lanza) y pasa la cresta (el agua empieza a bajar):
	# sale volando por arriba.
	if wave_sized_launch:
		var big := on_big_wave(2.0)
		if not big or not grounded:
			_climbing_wave = false
		elif follow > 0.5:
			_climbing_wave = true
		elif _climbing_wave and follow <= 0.0 and allow_launch and speed >= BACK_LAUNCH_SPEED and _near_crest():
			_climbing_wave = false
			var k := clampf(speed / maxf(stats.max_speed, 0.1), 0.4, 1.0)
			vertical_speed = _launch_speed_for(BACK_LAUNCH_HEIGHT * k)
			_launched()
			return true
	vertical_speed = follow
	position.y = h
	grounded = true
	if water:
		water_normal = water.normal_at(position.x, position.z)
	if deck != null:
		water_normal = deck.deck_normal(position, water_normal)
	return false


## true si está cerca de lo más alto de una ola grande (no a mitad de subida,
## donde las olitas de fondo pueden hacer bajar el agua un instante).
func _near_crest() -> bool:
	if water == null:
		return false
	var p := Vector2(position.x, position.z)
	var here := water.swell_height_at(position.x, position.z)
	for sw in water.swells:
		if sw.height_at(p) > 0.0 and here >= sw.amplitude * 0.8:
			return true
	return false


## Velocidad hacia arriba para subir `part` veces la altura de la ola que hay
## acá (sin el freno del aire fino: v² = 2·g·altura).
func _launch_speed_for(part: float) -> float:
	var wave_h := water.swell_height_at(position.x, position.z) if water else 0.0
	return sqrt(2.0 * stats.gravity * maxf(wave_h * part, LAUNCH_MIN_HEIGHT) * _launch_mult())


## Si está sobre una ola que lanza más que las demás (Swell.launch_mult: la
## estela del crucero, la ola de la ballena), cuántas veces más alto.
func _launch_mult() -> float:
	if water == null:
		return 1.0
	var p := Vector2(position.x, position.z)
	var best := 1.0
	for sw in water.swells:
		if sw.launch_mult != 1.0 and sw.height_at(p) > sw.amplitude * 0.5:
			best = maxf(best, sw.launch_mult)
	return best


## Lo lanzó una ola: queda en el aire, listo para trucos (y el pop, si lo apretó).
func _launched() -> void:
	launch_speed = vertical_speed
	jump_charge = 0.0
	grounded = false
	wave_air_time = 0.0
	did_pop = false
	can_trick = true
	if pop_buffer > 0.0:
		do_pop()


## Salta con la fuerza que indica jump_charge (0 = toque, 1 = cargado al máximo).
## En el modo "tocar para saltar" la altura es fija.
func jump() -> void:
	var jump_speed := lerpf(stats.jump_speed_min, stats.jump_speed_max, jump_charge)
	if GameSettings.jump_mode == GameSettings.JumpMode.TAP:
		jump_speed = stats.jump_speed_tap
	vertical_speed = maxf(vertical_speed, 0.0) + jump_speed * jump_mult()
	jump_charge = 0.0
	grounded = false
	can_trick = true
	jumped.emit()


## Despega con esa velocidad hacia arriba (m/s) sin pasar por el botón de
## salto: así no depende de cómo tenga puesto el salto el jugador. Puede hacer
## trucos. (Lo usa el surfista del menú principal: ver MenuSurfer.)
func launch(up_speed: float) -> void:
	vertical_speed = up_speed
	jump_charge = 0.0
	grounded = false
	can_trick = true
	did_pop = false
	wave_air_time = -1.0
	jumped.emit()
	state_machine.transition_to(&"airborne")


## "Atraviesa la ola" (animación y chapuzón) cuando la cara del modelo entra al
## agua de una ola grande tal como se dibuja (no los pies ni el cuerpo), de pie
## o en el aire. Caído o nadando no cuenta.
func _check_wave_punch() -> void:
	if water == null or visual == null:
		return
	_punch_tick += 1
	var every := PUNCH_CHECK_EVERY_VIEW if has_view else PUNCH_CHECK_EVERY_NO_VIEW
	if (_punch_tick + get_instance_id()) % every != 0:
		return
	if not has_view and not _someone_watching():
		_face_in_wave = false
		return
	# Solo atravesando una ola grande de pie o en el aire: caerse al agua o
	# nadar no cuenta (aunque la cabeza se moje).
	if is_fallen() or in_tube():
		_face_in_wave = false
		return
	var face := visual.face_position()
	# Primero lo barato (¿hay una ola grande cerca?); lo caro solo si hay.
	var inside := water.big_wave_near(face) and water.face_in_wave(face)
	# En el hueco de un tubo (con el labio encima y el piso abajo) no está
	# adentro del agua, aunque tenga agua arriba.
	if inside and water.under_roof(face.x, face.z, face.y) and face.y > water.floor_height_at(face.x, face.z):
		inside = false
	# Cada vez que la cara entra al agua (un mínimo de tiempo entre una y otra
	# para que el borde de la superficie no lo dispare a cada cuadro).
	if inside and not _face_in_wave and _punch_cooldown <= 0.0:
		_punch_cooldown = PUNCH_MIN_GAP
		wave_punched.emit()
	_face_in_wave = inside


## true si algún surfista con pantalla propia está cerca (para ver este).
func _someone_watching() -> bool:
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r and r.has_view and r.position.distance_squared_to(position) < PUNCH_SEEN_DISTANCE * PUNCH_SEEN_DISTANCE:
			return true
	return false


## Modo olas: true en el momento justo para el pop (subiendo una ola grande o
## apenas la ola lo lanzó). El HUD muestra el botón.
func pop_ready() -> bool:
	if GameSettings.jump_style != GameSettings.JumpStyle.WAVES or did_pop or is_fallen() or pop_locked:
		return false
	if grounded:
		return (
			on_big_wave(0.8)
			and vertical_speed > stats.pop_min_climb + 1.0
			and pop_buffer <= 0.0
			and crest_soon()
		)
	return wave_air_time >= 0.0 and wave_air_time < stats.pop_coyote


## true si está sobre una ola grande (o la ola constante) de al menos esa altura.
func on_big_wave(min_height: float) -> bool:
	return water != null and water.swell_height_at(position.x, position.z) > min_height


## true si la cresta llega dentro de la ventana del pop: un poco más adelante
## la ola ya casi no sube (o baja).
func crest_soon() -> bool:
	if water == null:
		return false
	var ahead := position + forward() * speed * stats.pop_window
	var rise := water.height_at(ahead.x, ahead.z) - water_height()
	return rise < vertical_speed * stats.pop_window * 0.5


## Segundos hasta tocar el agua si sigue cayendo así (estimado, agua quieta).
func time_to_land() -> float:
	var above := maxf(position.y - water_height(), 0.0)
	var g := stats.gravity
	var v := vertical_speed
	if diving and v > -stats.dive_max_speed:
		# Cayendo rápido: primero acelera más (gravedad + dive_accel) hasta
		# dive_max_speed; después, solo la gravedad.
		var a := g + stats.dive_accel
		var t1 := (v + stats.dive_max_speed) / a
		var left := above + v * t1 - 0.5 * a * t1 * t1
		if left <= 0.0:
			return (v + sqrt(v * v + 2.0 * a * above)) / a
		var vm := stats.dive_max_speed
		return t1 + (-vm + sqrt(vm * vm + 2.0 * g * left)) / g
	return (v + sqrt(v * v + 2.0 * g * above)) / g


## Segundos hasta tocar el agua mirando el agua de verdad: sigue el vuelo
## (velocidad y caída de ahora) contra el agua que se mueve (las olas avanzan:
## una que sube adelante o viene detrás lo alcanza antes). Como mucho `max_t`.
## 0 si ya está tocando el agua.
func time_to_land_ahead(max_t: float = 3.0) -> float:
	if water == null:
		return time_to_land()
	if position.y - water_height() < BODY_IN_WATER:
		return 0.0
	var dt := LAND_PREDICT_STEP
	var y := position.y
	var vy := vertical_speed
	var f := forward() * speed
	var t := 0.0
	while t < max_t:
		t += dt
		vy = _air_fall(vy, dt)
		y += vy * dt
		var p := position + f * t
		if y <= water.height_ahead(p.x, p.z, t) + BODY_IN_WATER:
			return t
	return max_t


## Modo olas: saltito en agua plana (no alcanza para un truco).
func hop() -> void:
	# Siempre igual de alto (no suma lo que sube la olita de abajo).
	vertical_speed = stats.hop_speed * jump_mult()
	grounded = false
	wave_air_time = -1.0
	did_pop = false
	can_trick = false
	jumped.emit()


## Modo olas: A apretado en una ola grande. Cuenta solo si la cresta está por
## llegar (o recién lo lanzó); si es antes de tiempo, se pierde el pop de esta ola.
func try_pop_press() -> void:
	if pop_locked or did_pop:
		return
	if grounded:
		if crest_soon() and vertical_speed > stats.pop_min_climb:
			pop_buffer = stats.pop_window
		else:
			pop_locked = true
	elif wave_air_time >= 0.0 and wave_air_time < stats.pop_coyote:
		do_pop()
	else:
		pop_locked = true


## Modo olas: apretar A en la ola hace salir mucho más alto.
func do_pop() -> void:
	if did_pop or pop_locked:
		return
	did_pop = true
	pop_buffer = 0.0
	if grounded or wave_air_time < 0.0:
		vertical_speed = pop_speed(maxf(vertical_speed, 0.0))
	else:
		# Pop tardío (coyote time): sale igual que si lo hubiera hecho justo al
		# despegar; solo descuenta lo que ya frenó la gravedad desde entonces.
		var lost := launch_speed - vertical_speed
		vertical_speed = pop_speed(maxf(launch_speed, 0.0)) - lost
	popped.emit()


## Velocidad hacia arriba con pop, saliendo de la ola a `speed`. En los saltos
## que ya son enormes (con turbo) el pop suma menos, hasta un 75 %.
func pop_speed(speed: float) -> float:
	var gain := speed * (stats.pop_mult - 1.0) + stats.pop_extra
	var big := smoothstep(stats.pop_big_from, stats.pop_big_to, speed)
	return speed + gain * lerpf(1.0, stats.pop_big_scale, big)


## Mueve en el aire. Devuelve true cuando toca el agua.
func update_air(delta: float) -> bool:
	vertical_speed = _air_fall(vertical_speed, delta)
	position.y += vertical_speed * delta
	var h := water_height()
	# Toca el agua al bajar. En el saltito, también si una ola lo alcanza
	# desde abajo (así entra a la ola normal, sin trucos raros).
	if position.y <= h and (vertical_speed <= 0.0 or not can_trick):
		position.y = h
		grounded = true
		wave_air_time = -1.0
		pop_locked = false
		var impact := -vertical_speed
		landed.emit()
		if impact > HARD_LAND_SPEED:
			hard_landed.emit(clampf((impact - HARD_LAND_SPEED) / 12.0, 0.15, 1.0))
		return true
	return false


## Velocidad vertical después de `delta` en el aire: la gravedad y, si está
## apretando abajo, la caída rápida.
func _air_fall(vy: float, delta: float) -> float:
	vy -= stats.gravity * delta
	if diving and vy > -stats.dive_max_speed:
		vy = maxf(vy - stats.dive_accel * delta, -stats.dive_max_speed)
	return vy


## Multiplicador del nitro que se gana por el handicap.
func nitro_gain_mult() -> float:
	return 1.0 + catchup * (stats.catchup_nitro_mult - 1.0)


## Multiplicador de la velocidad máxima por el handicap (y el ritmo, ver `pace`).
func speed_mult() -> float:
	return (1.0 + catchup * stats.catchup_speed_bonus) * pace


## Multiplicador de la velocidad por el rebufo (1 sin rebufo): se aplica a lo
## que lleve (con turbo, motivación o sin nada).
func slipstream_mult() -> float:
	return slipstream.speed_mult() if slipstream_enabled and slipstream else 1.0


## Tolerancia del handicap al caer de un truco. Estilos SOLTAR y LIMPIO_JUSTO:
## segundos antes de tocar el agua en los que el juego suelta el truco solo
## (con LIMPIO_JUSTO, también lo que le puede faltar para acomodarse).
## Estilo TERMINAR: radianes que le pueden faltar al giro para que igual cuente.
func trick_grace() -> float:
	if release_tricks():
		return catchup * stats.catchup_trick_grace
	return catchup * stats.catchup_trick_grace_angle


## Al soltar cuenta lo completado (estilos SOLTAR y LIMPIO_JUSTO; si no, TERMINAR).
static func release_tricks() -> bool:
	return trick_style != TrickStyle.TERMINAR


## Hay aterrizaje limpio y justo (estilo LIMPIO_JUSTO).
static func sloppy_landings() -> bool:
	return trick_style == TrickStyle.LIMPIO_JUSTO


## Multiplicador de la altura de los saltos por el handicap.
func jump_mult() -> float:
	return 1.0 + catchup * stats.catchup_jump_bonus


## Suma nitro. Lo que se gana se multiplica por el handicap (lo que se gasta no).
func add_nitro(amount: float) -> void:
	if not nitro_enabled and amount > 0.0:
		return
	if amount > 0.0:
		amount *= nitro_gain_mult()
	nitro = clampf(nitro + amount, 0.0, NITRO_MAX)
	nitro_changed.emit(nitro, NITRO_MAX)


## La primera barra de nitro, pasada cierta parte, se termina de llenar sola
## (solo la primera, y ahí queda): quedarse a nada de poder usar el turbo frustra.
func _top_up_first_charge(delta: float) -> void:
	if controls_locked or is_fallen():
		return
	if nitro >= TURBO_CHARGE * stats.first_charge_autofill and nitro < TURBO_CHARGE:
		nitro = minf(nitro + TURBO_CHARGE * stats.first_charge_fill_rate * delta, TURBO_CHARGE)
		nitro_changed.emit(nitro, NITRO_MAX)


func reset_nitro() -> void:
	nitro = 0.0
	nitro_changed.emit(nitro, NITRO_MAX)


func fall() -> void:
	# Online: si lo maneja otra compu, que lo tire ella (ver NetRace).
	if net:
		net.request_fall()
		return
	shove = Vector3.ZERO
	state_machine.transition_to(&"fallen")


func is_fallen() -> bool:
	return state_machine.current_name == &"fallen"


## true mientras está adentro de un tubo.
## true mientras lo lleva una ola de borde.
func on_lip() -> bool:
	return lip_wave != null


## true mientras surfea sobre el lomo de la ballena (modo trucos; ver Whale).
func on_whale() -> bool:
	return mount != null and state_machine.current_name == &"whale"


## true adentro de un tubo: el de carrera (TubeWave) o el de una ola que rompe
## (modo trucos, estado `barrel`).
func in_tube() -> bool:
	return state_machine.current_name == &"tube" or state_machine.current_name == &"barrel"


## Entra al tubo (lo llama TubeWave cuando pasa por la boca).
func enter_tube(wave: TubeWave) -> void:
	tube = wave
	state_machine.transition_to(&"tube")
	tube_entered.emit()


func set_recovery_stage(stage: RecoveryStage) -> void:
	if stage == recovery_stage:
		return
	recovery_stage = stage
	recovery_stage_changed.emit(stage)
