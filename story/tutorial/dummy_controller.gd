class_name DummyController
extends AIController
## El muñeco de pruebas del tutorial (ver TutorialDirector): va despacio y
## derecho, sin saltar ni hacer nada, al lado del carril de quien aprende (un
## poco corrido, para que se vea y no lo tape su surfista; cuando lo pasa, le
## queda atrás, al alcance del derrape). Está para que lo tiren derrapando.
## Caído, se levanta despacito.

## Qué tan rápido va (Rider.pace).
const PACE := 0.5
## Apretadas por segundo para levantarse (lento: es un muñeco).
const MASH_RATE := 3.0

## Cuyo carril sigue (null: el medio de la pista).
var follow: Rider
## Cuánto tarda en ir al carril de `follow` (s): no lo persigue al instante.
var follow_lag: float = 1.2
## Cuánto corrido del carril de `follow` (m), hacia el medio de la pista.
var beside: float = 2.5

var _lane: float = 0.0


## El carril que quiere, con quien aprende en `lateral`: `beside` m más
## hacia el medio de la pista.
func lane_for(lateral: float) -> float:
	return lateral - signf(lateral) * beside if absf(lateral) > 0.5 else lateral + beside


## Empieza en el carril `lateral` (al aparecer).
func place(lateral: float) -> void:
	_lane = lateral


func get_input(delta: float) -> RiderInput:
	var input := RiderInput.new()
	if rider == null or course == null or rider.controls_locked:
		return input
	_track = course.track
	if rider.is_fallen():
		_mash_rate = MASH_RATE
		_mash_timer -= delta
		if _mash_timer <= 0.0:
			_mash_timer = 1.0 / MASH_RATE
			input.mash_presses = 1
		_paddle_on(input)
		return input
	rider.pace = PACE
	var here := _track.locate(rider.position)
	if follow:
		var want := lane_for(_track.lateral_of(follow.position))
		_lane = lerpf(_lane, want, 1.0 - exp(-delta / maxf(follow_lag, 0.05)))
	var hw := _track.half_width - 2.5
	input.steer = _steer_towards(here.x, here.y, clampf(_lane, -hw, hw))
	input.throttle = 1.0
	return input
