class_name MenuSurfer
extends BaseController
## El que maneja al surfista del fondo del menú principal (ver MenuBackdrop):
## una rutina que va variando sola. Anda doblando suave a un lado y al otro y,
## cada tanto, hace algo: una curva cerrada que levanta agua, un derrape
## rozando el agua con la mano o un salto con truco (si lo clava, festeja).
##
## Es un controlador como el de los bots: le dice al Rider qué "aprieta" con un
## RiderInput. Para saltar lo lanza (Rider.launch), así el salto sale igual
## tenga como tenga puesto el salto el jugador.

enum Act { CRUISE, CARVE, DRIFT, JUMP }

## Andando: cuánto dobla a cada lado (0..1) y qué tan seguido (rad/s).
const WEAVE := 0.42
const WEAVE_RATE := 1.15
## Un poco siempre para el mismo lado: el recorrido se cierra en un círculo
## grande. Y si igual se aleja más de HOME_RADIUS (m) de donde arrancó, ese
## poco es el doble y hacia allá: así no se va nunca del lugar.
const DRIFT_HOME := 0.1
const HOME_RADIUS := 160.0
## Segundos andando entre una cosa y la otra.
const REST := Vector2(2.2, 3.8)
## La curva cerrada y el derrape: cuánto duran (s) y cuánto doblan.
const CARVE_TIME := Vector2(0.9, 1.3)
const DRIFT_TIME := Vector2(1.0, 1.4)
const DRIFT_STEER := 0.75
## El salto: cuánto se agacha antes (s) y el margen de aire que le sobra al
## truco (s).
const CROUCH_TIME := 0.32
const AIR_MARGIN := 0.24
## Trucos del salto: los de uno o dos tiempos (los largos piden un salto muy
## alto para un menú).
const MAX_UNITS := 2
## Para hacer algo tiene que venir andando por lo menos a esta velocidad (m/s).
const READY_SPEED := 9.0
## Caído (no debería pasar): cada cuánto "aprieta" para levantarse (s).
const MASH_EVERY := 0.11

## Lo que está haciendo.
var act: Act = Act.CRUISE
## Cuántas cosas hizo ya (cada salto, curva o derrape suma una).
var acts_done: int = 0
## El truco del último salto (-1: todavía ninguno).
var last_trick: int = -1
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
## Segundos que le quedan a lo de ahora (andando: hasta la próxima cosa).
var _left: float = 1.6
var _side: float = 1.0
## Las cosas que faltan de esta vuelta (se hacen todas antes de repetir) y la
## última que hizo.
var _queue: Array[int] = []
var _last_act: int = -1
var _in_air: bool = false
var _units: int = 1
var _mash: float = 0.0


func _init() -> void:
	_rng.randomize()


## La misma rutina siempre (para los tests y las capturas).
func set_seed(value: int) -> void:
	_rng.seed = value
	_queue.clear()


func get_input(delta: float) -> RiderInput:
	var input := RiderInput.new()
	var rider := get_parent() as Rider
	if rider == null:
		return input
	_time += delta
	input.throttle = 1.0
	if rider.is_fallen():
		_rest()
		_mash -= delta
		if _mash <= 0.0:
			_mash = MASH_EVERY
			input.mash_presses = 1
		return input
	var home := DRIFT_HOME
	if Vector2(rider.position.x, rider.position.z).length() > HOME_RADIUS:
		# El punto de partida queda a la derecha: dobla a la derecha (y al revés).
		home = DRIFT_HOME * 2.0 * signf(-rider.position.dot(rider.right()))
	var weave := sin(_time * WEAVE_RATE) * WEAVE + home
	match act:
		Act.CRUISE:
			input.steer = weave
			_left -= delta
			if _left <= 0.0 and _can_start(rider):
				_start(_next_act(), rider)
		Act.CARVE:
			input.steer = _side
			_left -= delta
			if _left <= 0.0:
				_rest()
		Act.DRIFT:
			input.steer = _side * DRIFT_STEER
			input.drift = true
			_left -= delta
			if _left <= 0.0 or rider.speed < rider.stats.drift_end_speed + 1.0:
				_rest()
		Act.JUMP:
			_jump(rider, input, delta, weave)
	return input


## Lo que sigue: de a vueltas con las cosas mezcladas (el salto, dos veces por
## vuelta). Al empezar una vuelta no arranca con lo último de la anterior.
func _next_act() -> Act:
	if _queue.is_empty():
		_queue = [Act.JUMP, Act.CARVE, Act.DRIFT, Act.JUMP]
		for i in range(_queue.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var held := _queue[i]
			_queue[i] = _queue[j]
			_queue[j] = held
		if _queue.back() == _last_act and _queue.size() > 1:
			_queue.push_front(_queue.pop_back())
	var next := _queue.pop_back() as Act
	_last_act = next
	return next


func _can_start(rider: Rider) -> bool:
	return (
		rider.grounded
		and rider.state_machine.current_name == &"riding"
		and rider.recovery_stage == Rider.RecoveryStage.STANDING
		and rider.speed >= READY_SPEED
	)


func _start(next: Act, rider: Rider) -> void:
	act = next
	acts_done += 1
	# Dobla para donde ya venía doblando (no pega un volantazo en contra).
	_side = 1.0 if rider.steer_amount >= 0.0 else -1.0
	match act:
		Act.CARVE:
			_left = _rng.randf_range(CARVE_TIME.x, CARVE_TIME.y)
		Act.DRIFT:
			_left = _rng.randf_range(DRIFT_TIME.x, DRIFT_TIME.y)
		Act.JUMP:
			_left = CROUCH_TIME
			_in_air = false


## Vuelve a andar tranquilo un rato.
func _rest() -> void:
	if act == Act.CRUISE:
		return
	act = Act.CRUISE
	_left = _rng.randf_range(REST.x, REST.y)


## El salto: se agacha, despega y hace un truco entero; lo suelta a tiempo para
## caer parado.
func _jump(rider: Rider, input: RiderInput, delta: float, weave: float) -> void:
	input.steer = weave * 0.4
	if not _in_air:
		_left -= delta
		rider.jump_charge = clampf(1.0 - _left / CROUCH_TIME, 0.0, 1.0) * 0.85
		if _left > 0.0:
			return
		if not _can_start(rider):
			# Justo lo levantó una ola o perdió velocidad: otra vez será.
			rider.jump_charge = 0.0
			_rest()
			return
		var kinds: Array[int] = []
		for k in Rider.TRICK_UNITS.size():
			if Rider.TRICK_UNITS[k] <= MAX_UNITS and k != last_trick:
				kinds.append(k)
		last_trick = kinds[_rng.randi_range(0, kinds.size() - 1)]
		_units = Rider.TRICK_UNITS[last_trick]
		var stats := rider.stats
		var air := _units * TAU / stats.trick_spin_speed + stats.trick_hold_delay + AIR_MARGIN
		rider.launch(stats.gravity * air * 0.5)
		# (Al entrar al aire se borran los trucos: el elegido va después.)
		rider.trick_kinds.assign([last_trick])
		_in_air = true
		return
	if rider.state_machine.current_name != &"airborne":
		_rest()
		return
	input.trick = rider.trick_units_now() < _release_at()


## En qué momento del truco (en tiempos) suelta, según cómo estén puestos los
## trucos (ver Rider.trick_style): que cuente entero y caiga limpio.
func _release_at() -> float:
	if not Rider.release_tricks():
		# TERMINAR: suelta por la mitad y el truco se termina solo.
		return _units - 0.5
	if Rider.sloppy_landings():
		# LIMPIO_JUSTO: un pelito antes del tiempo cuenta como hecho.
		return _units - 0.04
	# SOLTAR: recién con el tiempo completo.
	return _units + 0.001
