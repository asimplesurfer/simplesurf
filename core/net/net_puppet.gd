class_name NetPuppet
extends RefCounted
## Online: un surfista que maneja otra compu. Acá no se simula: se lo pone
## donde dice esa compu (ver NetRace), un poco en el pasado (DELAY) para
## tener siempre dos fotos entre las que ir de a poco. Si las fotos se
## atrasan, sigue derecho un ratito (EXTRAPOLATE) y espera.
##
## Cada foto (ver `snapshot`) es un Array: [lugar, x, y, z, rumbo, velocidad,
## velocidad vertical, banderas, estado, etapa de caída, lado del derrape,
## giro, truco: ángulo, tiempos hechos, trucos del salto, carga del salto].

## Cuánto en el pasado se muestra (s).
const DELAY := 0.12
## Lo más que se sigue derecho sin fotos nuevas (s).
const EXTRAPOLATE := 0.25
## Fotos que se guardan.
const KEEP := 24
## Si la otra compu se trabó (o la pestaña quedó atrás) más que esto (s), se
## vuelve a medir la diferencia de relojes.
const RESYNC := 0.5
## Entre un pedido de derribo y el siguiente (s): la otra compu tarda un
## poco en contestar que ya se cayó.
const HIT_COOLDOWN := 0.6

const FLAG_GROUNDED := 1
const FLAG_TURBO := 2
const FLAG_FINISHED := 4

## Qué hacer cuando acá alguien lo tira (lo resuelve la compu que lo maneja).
var on_hit: Callable
## Se fue (la otra compu se desconectó): queda quieto y escondido.
var gone: bool = false

## Las fotos: [hora de la otra compu, foto].
var _samples: Array = []
## Hora de esta compu menos hora de la otra (la menor vista: la de la foto
## que menos tardó en llegar).
var _offset: float = 0.0
var _has_offset := false
var _last_hit: float = -10.0


## La hora para el online (s): avanza con la física, igual en todas las compus.
static func now() -> float:
	return float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)


## La foto de un surfista (de esta compu) para mandar.
static func snapshot(index: int, r: Rider) -> Array:
	var flags := 0
	if r.grounded:
		flags |= FLAG_GROUNDED
	if r.turbo_active:
		flags |= FLAG_TURBO
	if r.race_finished:
		flags |= FLAG_FINISHED
	return [
		index, snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.position.z, 0.01),
		snappedf(r.heading, 0.001), snappedf(r.speed, 0.01), snappedf(r.vertical_speed, 0.01), flags,
		String(r.state_machine.current_name), int(r.recovery_stage), r.drift_side,
		snappedf(r.steer_amount, 0.01), snappedf(r.trick_angle, 0.001), r.trick_units_done,
		r.trick_kinds.duplicate(), snappedf(r.jump_charge, 0.01),
	]


## Llegó una foto: `sent` es la hora de la otra compu cuando la mandó.
func push(sent: float, snap: Array) -> void:
	if snap.size() < 16:
		return
	var seen := now() - sent
	if not _has_offset or seen < _offset or seen > _offset + RESYNC:
		_offset = seen
		_has_offset = true
	else:
		# Sube de a poco (si la conexión se puso más lenta, se acomoda).
		_offset += 0.001
	if not _samples.is_empty() and sent <= float(_samples[-1][0]):
		return
	_samples.append([sent, snap])
	if _samples.size() > KEEP:
		_samples.pop_front()


## Lo pone donde corresponde ahora (lo llama el Rider en vez de simularse).
func step(r: Rider) -> void:
	r.shove = Vector3.ZERO
	r.controls_locked = true
	r.input = RiderInput.new()
	if gone or _samples.is_empty():
		return
	var at := now() - _offset - DELAY
	var a: Array = _samples[0]
	var b: Array = _samples[0]
	for i in _samples.size():
		b = _samples[i]
		if float(b[0]) >= at:
			break
		a = b
	var sa: Array = a[1]
	var sb: Array = b[1]
	var pos_a := Vector3(float(sa[1]), float(sa[2]), float(sa[3]))
	var pos_b := Vector3(float(sb[1]), float(sb[2]), float(sb[3]))
	var pos := pos_b
	var heading := float(sb[4])
	var steer := float(sb[11])
	var use := sb
	if float(b[0]) < at:
		# Sin fotos nuevas: sigue derecho un ratito.
		var ahead := minf(at - float(b[0]), EXTRAPOLATE)
		var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
		pos = pos_b + fwd * float(sb[5]) * ahead
		pos.y = pos_b.y + float(sb[6]) * ahead
	elif a != b:
		var f := clampf((at - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
		pos = pos_a.lerp(pos_b, f)
		heading = lerp_angle(float(sa[4]), float(sb[4]), f)
		steer = lerpf(float(sa[11]), float(sb[11]), f)
		use = sa if f < 0.5 else sb
	_apply(r, pos, heading, steer, use)


func _apply(r: Rider, pos: Vector3, heading: float, steer: float, s: Array) -> void:
	var was_grounded := r.grounded
	var was_state := r.state_machine.current_name
	r.position = pos
	r.heading = heading
	r.rotation.y = heading
	r.steer_amount = steer
	r.speed = float(s[5])
	r.vertical_speed = float(s[6])
	var flags := int(s[7])
	r.grounded = flags & FLAG_GROUNDED != 0
	r.turbo_active = flags & FLAG_TURBO != 0
	r.drift_side = int(s[10])
	r.trick_angle = float(s[12])
	r.trick_units_done = int(s[13])
	var kinds: Array[int] = []
	if s[14] is Array:
		for k: Variant in s[14]:
			kinds.append(clampi(int(k), 0, Rider.Trick.size() - 1))
	r.trick_kinds = kinds
	r.jump_charge = float(s[15])
	if r.grounded and r.water:
		r.water_normal = r.water.normal_at(pos.x, pos.z)
	r.state_machine.show_state(StringName(str(s[8])))
	r.set_recovery_stage(clampi(int(s[9]), 0, Rider.RecoveryStage.size() - 1) as Rider.RecoveryStage)
	# Los sonidos y los efectos que salen de las señales.
	var state := r.state_machine.current_name
	if state == &"fallen" and was_state != &"fallen":
		r.fell.emit()
	if was_grounded and not r.grounded:
		r.jumped.emit()
	elif not was_grounded and r.grounded:
		r.landed.emit()


## Acá lo tiró alguien (un derrape): se le avisa a la compu que lo maneja.
func request_fall() -> void:
	var t := now()
	if t - _last_hit < HIT_COOLDOWN:
		return
	_last_hit = t
	if on_hit.is_valid():
		on_hit.call()


## Cuántas fotos tiene (para los tests).
func sample_count() -> int:
	return _samples.size()
