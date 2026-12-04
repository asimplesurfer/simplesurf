extends RiderState
## Caído de la tabla. Hay que spamear un botón (cualquiera de los cuatro de la
## derecha) para recuperarse: una sola barra que se llena con una cantidad fija
## de pulsaciones y nunca baja.
##   - A la mitad se sube a la tabla y queda acostado (puede remar un poco).
##   - Llena, se para sobre la tabla y vuelve a `riding`.
## Las pulsaciones cuentan siempre (también mientras se sube a la tabla).
##
## Moviendo la palanca también se sube a la tabla (sin llenar la barra) y,
## acostado, rema con la palanca como en el modo libre: adelante avanza, a los
## costados gira, atrás frena. Soltándola se queda acostado. Pararse, solo con
## los botones.

## Cuánto hay que mover la palanca para que cuente (se sube a la tabla y rema).
const STICK_MOVE := 0.3
## Cuánto acelera remando con la palanca (m/s², igual que en el modo libre).
const PADDLE_ACCEL := 1.3
## Tirando la palanca hacia atrás frena así de más fuerte.
const PADDLE_BRAKE := 3.0

## Progreso total de la barra (0..1).
var meter: float = 0.0
## Tiempo que falta de la animación de subirse a la tabla.
var _climb_timer: float = 0.0


func enter(_previous: StringName) -> void:
	meter = 0.0
	_climb_timer = 0.0
	rider.reset_steer()
	rider.set_recovery_stage(Rider.RecoveryStage.IN_WATER)
	rider.fell.emit()
	rider.mash_progress_changed.emit(meter, rider.recovery_stage)


func update(delta: float, input: RiderInput) -> void:
	var stats := rider.stats
	# Moviendo la palanca (adelante o a los costados; atrás es frenar) se sube
	# a la tabla. La barra no avanza.
	var moving := absf(input.steer) > STICK_MOVE or input.paddle > STICK_MOVE
	if moving and rider.recovery_stage == Rider.RecoveryStage.IN_WATER:
		_climb()
	var prone := rider.recovery_stage == Rider.RecoveryStage.PRONE
	var climbing := _climb_timer > 0.0

	# Remando con la palanca (ya arriba de la tabla): acelera hasta la
	# velocidad de remar. Si no, frena: fuerte si viene rápido (se acaba de
	# caer), suave si está remando; más tirando hacia atrás.
	var push := maxf(input.paddle, 0.0) if prone and not climbing else 0.0
	var target := stats.paddle_max_speed * push
	if push > 0.0 and rider.speed < target:
		rider.speed = move_toward(rider.speed, target, PADDLE_ACCEL * delta)
	else:
		var drag := stats.water_drag if rider.speed > stats.paddle_max_speed else stats.paddle_drag
		if prone and input.paddle < -STICK_MOVE:
			drag *= PADDLE_BRAKE
		rider.speed = move_toward(rider.speed, target if push > 0.0 else 0.0, drag * delta)

	if prone:
		rider.apply_steer(input.steer, delta, stats.prone_turn_factor)
	else:
		rider.reset_steer()

	_climb_timer = maxf(_climb_timer - delta, 0.0)
	if input.mash_presses > 0:
		meter = minf(meter + stats.mash_fill_per_press * input.mash_presses, 1.0)
		rider.mash_pressed.emit()
		if prone:
			rider.speed = minf(
				rider.speed + stats.paddle_impulse * input.mash_presses, stats.paddle_max_speed
			)

	rider.move_forward(delta)
	rider.stick_to_water(delta, false)

	if not prone and meter >= 0.5:
		_climb()
		prone = true
	# Modo libre: ya arriba de la tabla, se pone a remar (no hace falta pararse).
	if rider.free_ride and prone and _climb_timer <= 0.0:
		state_machine.transition_to(&"paddling")
		return
	# Llena: se para (apenas termina de subirse, si todavía estaba en eso).
	if meter >= 1.0 and _climb_timer <= 0.0:
		state_machine.transition_to(&"riding")
		return
	rider.mash_progress_changed.emit(meter, rider.recovery_stage)


## Se sube a la tabla (con la animación) y queda acostado.
func _climb() -> void:
	rider.set_recovery_stage(Rider.RecoveryStage.PRONE)
	_climb_timer = rider.stats.climb_time
