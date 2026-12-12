class_name CoachController
extends AIController
## El Viejo Lobo, el maestro del tutorial (ver TutorialDirector). No corre como
## los bots: va un poco adelante de quien aprende (acelera o frena para
## quedarse ahí, ver Rider.pace), por el carril que le pide el director, y
## hace lo que está enseñando cuando se lo piden (zigzaguear, pasar por los
## aros, el pop, un truco, el turbo, caer rápido, derrapar). El botón que
## aprieta queda en `pressing` (el director lo dibuja arriba de su cabeza).
## Si quedó muy atrás, aparece de nuevo adelante saltando del agua.
## En la vuelta final corre de verdad: el bot de siempre (Mode.RACE).

enum Mode { LEAD, RACE }

## Cuánto tiempo se ve el botón que apretó (s).
const PRESS_SHOW := 0.7
## Más atrás que esto (m) de quien aprende, aparece de nuevo adelante.
const WARP_BEHIND := 45.0
## Adónde aparece (m adelante de quien aprende).
const WARP_AHEAD := 24.0
## Con qué fuerza sale del agua al aparecer (m/s para arriba).
const WARP_LAUNCH := 7.5
## Cuánto más rápido (m/s) va por cada metro que le falta para su lugar.
const PACE_PULL := 0.45
const PACE_MIN := 0.25
const PACE_MAX := 1.45

var mode: Mode = Mode.LEAD
## A quién le enseña.
var student: Rider
## Cuántos metros delante (negativo: detrás) de quien aprende quiere ir.
var gap: float = 14.0
## Carril fijo (m desde el medio de la pista); NAN: al lado del de quien
## aprende, a `side` m (0: justo adelante).
var lane: float = NAN
var side: float = 5.0
## Lo que muestra con el carril: &"zigzag" (dobla a los dos lados) o
## &"rings" (pasa por los aros de adelante). Vacío: nada.
var demo: StringName = &""
## Hace el pop en las olas, trucos en el aire, caer rápido, y turbo justo antes
## de cada ola (todo lo prende el director a medida que lo enseña).
var pops: bool = false
var tricks: bool = false
var dives: bool = false
var turbo_on_waves: bool = false
## Hasta qué ritmo puede ir (para dejarse pasar: ver la lección del rebufo).
var pace_cap: float = PACE_MAX
## El botón que está apretando (&"" = ninguno; ver ControlGlyph).
var pressing: StringName = &""
## Cuántas veces apareció de nuevo adelante (para los tests).
var warps: int = 0

var _press_time: float = 0.0
var _turbo_now: bool = false
var _drift_left: float = 0.0
var _t: float = 0.0
var _side_sign: float = 1.0
var _dove: bool = false


## Tira el turbo ya (si no tiene nitro, se lo carga: es el maestro).
func turbo_now() -> void:
	_turbo_now = true


## Derrapa `seconds` segundos.
func drift_for(seconds: float) -> void:
	_drift_left = seconds


## Corre de verdad (la vuelta final): el bot de siempre.
func start_racing() -> void:
	mode = Mode.RACE
	demo = &""
	rider.pace = 1.0
	_routes_picked = false


## Metros que va delante (negativo: detrás) de quien aprende, por la pista.
func gap_to_student() -> float:
	if race == null or student == null or course == null:
		return 0.0
	return (race.progress_of(rider) - race.progress_of(student)) * course.track.radius


func get_input(delta: float) -> RiderInput:
	if mode == Mode.RACE or student == null:
		return super(delta)
	var input := RiderInput.new()
	if rider == null or course == null or rider.controls_locked:
		return input
	_t += delta
	_track = course.track
	_press_time = maxf(_press_time - delta, 0.0)
	if _press_time <= 0.0:
		pressing = &""
	var state := rider.state_machine.current_name
	if state == &"fallen":
		rider.pace = 1.0
		return _mash(delta, input)
	_mash_rate = 0.0
	_keep_pace(delta)
	if gap_to_student() < -WARP_BEHIND and rider.grounded and not student.is_fallen():
		warp_ahead(WARP_AHEAD)
	var here := _locate_me(_track)
	input.steer = _steer_towards(here.x, here.y, _want_lane(here.x, here.y))
	input.throttle = 1.0
	if state == &"airborne":
		_coach_air(input)
	else:
		_dove = false
		_coach_water(delta, input)
	_was_airborne = state == &"airborne"
	return input


## Va a la velocidad de quien aprende, más lo que le falta (o le sobra) para
## quedar a `gap` m: si quien aprende se cae, casi se para a esperarlo.
func _keep_pace(delta: float) -> void:
	var top := rider.stats.max_speed
	var err := gap - gap_to_student()
	var want := student.speed + err * PACE_PULL
	if student.is_fallen():
		want = minf(want, top * 0.3)
	var pace := clampf(want / maxf(top, 1.0), PACE_MIN, minf(PACE_MAX, pace_cap))
	rider.pace = move_toward(rider.pace, pace, delta * 1.5)


## El carril que quiere: el fijo, o al costado de quien aprende (del lado que
## haya lugar), más lo que esté mostrando.
func _want_lane(angle: float, lateral: float) -> float:
	var hw := _track.half_width - 2.5
	var l := lane
	if is_nan(l):
		var s_lat := _track.lateral_of(student.position)
		# Se cambia de lado solo si del suyo ya no entra (sin ir y venir).
		if absf(s_lat + side * _side_sign) > hw:
			_side_sign = -_side_sign
		l = s_lat + side * _side_sign
	match demo:
		&"zigzag":
			l += sin(_t * 1.7) * 7.0
		&"rings":
			var ring := _next_ring(angle)
			if ring:
				l = _track.lateral_of(ring.position)
	l = _dodge_rocks(angle, lateral, l)
	return clampf(l, -hw, hw)


## Si hay una roca en el camino, la esquiva por el lado más cercano.
func _dodge_rocks(angle: float, lateral: float, target: float) -> float:
	for rock in course.rocks:
		if not rock.visible:
			continue
		var ahead := _arc_ahead(angle, _track.angle_of(rock.position), lateral)
		if ahead <= -2.0 or ahead > 30.0:
			continue
		var rock_lat := _track.lateral_of(rock.position)
		var clearance := rock.radius + 3.5
		if absf(target - rock_lat) < clearance:
			return rock_lat - clearance if target < rock_lat else rock_lat + clearance
	return target


func _coach_water(delta: float, input: RiderInput) -> void:
	# El pop, justo antes de la cresta.
	if pops and GameSettings.jump_style == GameSettings.JumpStyle.WAVES:
		if rider.pop_ready() and not _pop_tried:
			_pop_tried = true
			input.jump_pressed = true
			input.mash_presses = 1
			_press(&"jump")
		elif rider.vertical_speed < 0.5:
			_pop_tried = false
	# Turbo justo antes de la ola (subiéndola): sale volando el doble.
	var climbing := rider.on_big_wave(0.8) and rider.vertical_speed > 0.5
	if (turbo_on_waves and climbing and rider.turbo_time <= 0.0) or _turbo_now:
		_turbo_now = false
		if rider.turbo_charges() < 1:
			rider.add_nitro(Rider.TURBO_CHARGE)
		input.turbo_pressed = true
		_press(&"turbo")
	if _drift_left > 0.0:
		_drift_left -= delta
		input.drift = true
		_press(&"drift")


func _coach_air(input: RiderInput) -> void:
	# Pop tardío (apenas lo lanzó la ola todavía vale).
	if pops and rider.pop_ready() and not _pop_tried:
		_pop_tried = true
		input.jump_pressed = true
		_press(&"jump")
	if tricks and rider.can_trick:
		var full_turn := TAU / rider.stats.trick_spin_speed
		_air_trick_clean(input, _time_to_land(), full_turn)
		if input.trick:
			_press(&"jump", 0.15)
	# Caer rápido: ya bajando y sin truco en curso.
	if dives and rider.vertical_speed < 0.0 and rider.trick_angle <= 0.0 and not input.trick:
		input.dive = true
		if not _dove:
			_dove = true
		_press(&"dive", 0.15)


func _press(act: StringName, seconds: float = PRESS_SHOW) -> void:
	pressing = act
	_press_time = maxf(_press_time, seconds)


## Aparece `dist` m adelante de quien aprende, saltando del agua (como si lo
## hubiera lanzado una ola), a su velocidad.
func warp_ahead(dist: float) -> void:
	var track := course.track
	var loc := track.locate(student.position)
	var a := loc.x + dist / maxf(track.radius, 10.0)
	var hw := track.half_width - 3.0
	var lat := clampf(loc.y + side * _side_sign, -hw, hw)
	var p := track.position_at(a, lat)
	rider.position = p
	if rider.water:
		rider.position.y = rider.water_height()
	rider.heading = track.heading_at(a)
	rider.rotation.y = rider.heading
	rider.speed = maxf(student.speed, rider.stats.max_speed * 0.6)
	rider.launch(WARP_LAUNCH)
	if race:
		race.match_progress(rider, student)
	warps += 1
	var audio := rider.get_node_or_null("/root/AudioManager")
	if audio:
		audio.play_for(rider, "splash")
