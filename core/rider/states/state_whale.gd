extends RiderState
## Surfeando sobre el lomo de la ballena (modo trucos; ver Whale y
## ExoticTrick.Kind.WHALE). La ballena lo lleva: acelera y se sacude, y él
## corrige con el stick (izquierda / derecha) para no caerse, como en el borde
## de una ola. Cada vez se sacude más fuerte y más seguido.
##
## Si aguanta hasta el final (Whale.RIDE_TIME), la ballena lo lanza por los
## aires con su chorro: altísimo y listo para trucos (el combo sigue). Si el
## equilibrio llega a un extremo, se cae al agua, al costado.
##
## Se puede bajar antes saltando (A): sale por el aire, listo para trucos; el
## bonus es menor (JUMP_QUALITY).
##
## El HUD muestra la misma barra de equilibrio que en el borde (usa
## Rider.lip_balance, lip_danger y lip_time_left).

## Al subirse, un ratito sin sacudones (para acomodarse).
const SETTLE_TIME := 0.9
## Sacudón de la ballena (cuánto corre el equilibrio por segundo): al
## principio suave, al final fuerte.
const PUSH_START := 0.3
const PUSH_END := 1.05
## Inestable: cuanto más corrido, más se corre solo. También crece.
const UNSTABLE_START := 0.25
const UNSTABLE_END := 0.9
## Cuánto corrige el stick al máximo (por segundo).
const CONTROL := 2.1
## Cada cuánto cambia el sacudón (s).
const PUSH_TIME_START := Vector2(0.8, 1.3)
const PUSH_TIME_END := Vector2(0.28, 0.55)
## Saltar del lomo (A): recién después de JUMP_AFTER s, con JUMP_UP m/s hacia
## arriba y esta parte del bonus de completarlo.
const JUMP_AFTER := 0.45
const JUMP_UP := 10.5
const JUMP_QUALITY := 0.5

var whale: Whale
## Equilibrio: 0 en el medio; en -1 o 1 se cae.
var balance: float = 0.0
var ride_time: float = 0.0
var _push: float = 0.0
var _push_target: float = 0.0
var _push_timer: float = 0.0
var _rng := RandomNumberGenerator.new()
var _grace := ExoticGrace.new()


func enter(_previous: StringName) -> void:
	whale = rider.mount as Whale
	_rng.randomize()
	ride_time = 0.0
	balance = 0.0
	_grace.start(rider.input.steer if rider.input else 0.0)
	_push = 0.0
	_push_target = 0.0
	_push_timer = SETTLE_TIME
	rider.set_recovery_stage(Rider.RecoveryStage.STANDING)
	rider.grounded = true
	rider.vertical_speed = 0.0
	rider.shove = Vector3.ZERO
	rider.turbo_time = 0.0
	rider.drift_side = 0
	rider.reset_steer()
	rider.lip_balance = 0.0
	rider.lip_danger = 0.0
	rider.lip_time_left = Whale.RIDE_TIME
	rider.start_exotic(ExoticTrick.Kind.WHALE)
	if whale:
		_place()


func exit() -> void:
	# Si salió de otra forma (reinicio, otra cosa lo sacó): como caerse.
	rider.finish_exotic(false)
	if whale and is_instance_valid(whale):
		whale.dismount(rider)
	whale = null
	rider.mount = null
	rider.lip_balance = 0.0
	rider.lip_danger = 0.0
	rider.lip_time_left = 0.0


## Progreso (0 al subirse .. 1 cuando lo lanza).
func progress() -> float:
	return clampf(ride_time / Whale.RIDE_TIME, 0.0, 1.0)


func update(delta: float, input: RiderInput) -> void:
	if whale == null or not is_instance_valid(whale) or whale.stage != Whale.Stage.SWIMMING:
		state_machine.transition_to(&"riding")
		return
	ride_time += delta
	rider.lip_time_left = maxf(Whale.RIDE_TIME - ride_time, 0.0)
	rider.update_exotic(progress())
	_update_balance(delta, input)
	rider.speed = Whale.RIDE_SPEED
	_place()
	if absf(balance) >= 1.0:
		_wipe_out()
		return
	if ride_time >= Whale.RIDE_TIME:
		_launch()
		return
	if input.jump_pressed and ride_time >= JUMP_AFTER:
		_jump_off()


func _update_balance(delta: float, input: RiderInput) -> void:
	var k := smoothstep(0.0, 1.0, progress())
	_push_timer -= delta
	if _push_timer <= 0.0:
		_push_timer = _rng.randf_range(lerpf(PUSH_TIME_START.x, PUSH_TIME_END.x, k),
			lerpf(PUSH_TIME_START.y, PUSH_TIME_END.y, k))
		var dir := -1.0 if _rng.randf() < 0.5 else 1.0
		_push_target = dir * _rng.randf_range(0.5, 1.0)
	_push = move_toward(_push, _push_target, delta * 3.0)
	var steer := _grace.steer(input.steer, delta)
	var vel := _push * lerpf(PUSH_START, PUSH_END, k) + balance * lerpf(UNSTABLE_START, UNSTABLE_END, k) \
			+ steer * CONTROL
	balance = _grace.clamp_balance(clampf(balance + vel * delta, -1.0, 1.0))
	rider.lip_balance = balance
	rider.lip_danger = smoothstep(0.5, 0.95, absf(balance))
	# Se ladea según el equilibrio (lo visual).
	rider.steer_amount = balance * 0.8


## Parado en el lomo, mirando hacia donde nada la ballena.
func _place() -> void:
	var p := whale.back_point()
	# Con el equilibrio se corre un poco hacia el costado del lomo.
	var side := whale.global_transform.basis.x.normalized()
	rider.position = p + side * balance * 0.9
	rider.heading = whale.rotation.y
	rider.rotation.y = rider.heading
	rider.water_normal = Vector3.UP
	rider.grounded = true
	rider.vertical_speed = 0.0


## Perdió el equilibrio: al agua, al costado de la ballena. Se queda con lo
## que juntó.
func _wipe_out() -> void:
	var w := whale
	var side := w.global_transform.basis.x.normalized() * (signf(balance) if balance != 0.0 else 1.0)
	var p := rider.position + side * (Whale.BACK_HALF + 2.0)
	rider.position = Vector3(p.x, rider.water.height_at(p.x, p.z) if rider.water else 0.0, p.z)
	rider.speed = minf(rider.speed, 3.0)
	rider.finish_exotic(false)
	rider.fall()


## Aguantó hasta el final: el chorro lo lanza por los aires.
func _launch() -> void:
	var w := whale
	rider.finish_exotic(true)
	w.spout(rider)
	_into_air(Whale.SPOUT_UP)
	rider.geyser_launched.emit()


## Saltó del lomo (A): cuenta como completado, con menos bonus.
func _jump_off() -> void:
	rider.exotic_quality = JUMP_QUALITY
	rider.finish_exotic(true)
	_into_air(JUMP_UP)
	rider.jumped.emit()


func _into_air(up: float) -> void:
	rider.speed = maxf(rider.speed, rider.stats.max_speed)
	rider.position.y += 0.2
	rider.vertical_speed = up
	rider.grounded = false
	rider.can_trick = true
	rider.did_pop = true
	rider.wave_air_time = -1.0
	state_machine.transition_to(&"airborne")
