class_name Slipstream
extends RefCounted
## Rebufo: yendo en la estela de otro surfista (detrás de él, por donde pasó),
## la velocidad máxima va subiendo de a poco hasta RiderStats.slipstream_speed_mult.
## Al salir de la estela el bonus se mantiene slipstream_hold_time segundos,
## para poder pasarlo por el costado sin quedar en la cortina de su derrape, y
## después se apaga.
##
## La estela que cuenta es la de la lógica, no la que se dibuja (BoardTrail no
## se arma para los bots que nadie mira): los últimos metros por donde pasó el
## surfista apoyado en el agua. Sigue las curvas: el que va detrás lo sigue
## aunque doble.

## Cada cuántos metros se guarda un punto de la estela.
const SAMPLE_DISTANCE := 1.0
## Un punto dura esto como mucho (s): si el de adelante frena, su estela se acorta.
const MAX_AGE := 2.0
## Hay que ir más o menos para el mismo lado que la estela (coseno del ángulo):
## cruzarla de costado no cuenta.
const MIN_ALIGN := 0.6
## Pegado a la cola del de adelante (a menos de esto, m) no cuenta: es ir a la par.
const MIN_BEHIND := 1.5

var rider: Rider
## 0..1: cuánto rebufo tiene (1 = la velocidad máxima por slipstream_speed_mult).
var amount: float = 0.0
## true si en este paso está adentro de la estela de alguien.
var in_wake: bool = false
## Segundos que le quedan al bonus después de salir de la estela (mientras,
## `amount` no baja).
var hold: float = 0.0
## Puntos de la estela, del más viejo al más nuevo: x, z del mundo y cuándo se
## guardó. Al saltar o caerse se corta (se vacía).
var _points: Array[Vector3] = []
var _time: float = 0.0


func _init(p_rider: Rider) -> void:
	rider = p_rider


## Un paso de física: guarda la estela propia y mira si va en la de otro.
func update(delta: float) -> void:
	_time += delta
	_record()
	if rider.is_fallen() or rider.in_tube():
		reset()
		return
	in_wake = rider.grounded and _in_someone_wake()
	var stats := rider.stats
	if in_wake:
		amount = minf(1.0, amount + delta / maxf(stats.slipstream_build_time, 0.01))
		hold = stats.slipstream_hold_time
	elif hold > 0.0:
		hold = maxf(0.0, hold - delta)
	else:
		amount = maxf(0.0, amount - delta / maxf(stats.slipstream_fade_time, 0.01))


func reset() -> void:
	amount = 0.0
	hold = 0.0
	in_wake = false


## Multiplicador de la velocidad máxima (1 sin rebufo).
func speed_mult() -> float:
	return 1.0 + (rider.stats.slipstream_speed_mult - 1.0) * amount


## true si deja estela ahora: parado en la tabla, en el agua y con velocidad.
func _leaves_wake() -> bool:
	return (
		rider.grounded
		and not rider.is_fallen()
		and not rider.in_tube()
		and rider.recovery_stage == Rider.RecoveryStage.STANDING
		and rider.speed >= rider.stats.slipstream_min_speed
	)


func _record() -> void:
	if not _leaves_wake():
		_points.clear()
		return
	var p := Vector2(rider.position.x, rider.position.z)
	if _points.is_empty() or p.distance_to(Vector2(_points[-1].x, _points[-1].y)) >= SAMPLE_DISTANCE:
		_points.append(Vector3(p.x, p.y, _time))
	while not _points.is_empty() and _time - _points[0].z > MAX_AGE:
		_points.pop_front()
	# Que no pase del largo de la estela (medido desde el surfista).
	var length := 0.0
	var a := p
	for i in range(_points.size() - 1, -1, -1):
		var b := Vector2(_points[i].x, _points[i].y)
		length += a.distance_to(b)
		if length > rider.stats.slipstream_length:
			_points = _points.slice(i)
			break
		a = b


func _in_someone_wake() -> bool:
	var me := Vector2(rider.position.x, rider.position.z)
	var dir := Vector2(rider.forward().x, rider.forward().z)
	for node in rider.get_tree().get_nodes_in_group("riders"):
		var other := node as Rider
		# Solo los de la misma partida (en los tests puede haber varias abiertas).
		if other == null or other == rider or other.water != rider.water or other.slipstream == null:
			continue
		if other.slipstream.covers(me, dir):
			return true
	return false


## true si el punto `p` (x, z del mundo), yendo hacia `dir`, está adentro de
## esta estela.
func covers(p: Vector2, dir: Vector2) -> bool:
	if _points.is_empty() or not _leaves_wake():
		return false
	var stats := rider.stats
	var head := Vector2(rider.position.x, rider.position.z)
	var reach := stats.slipstream_length + stats.slipstream_half_width
	if p.distance_squared_to(head) > reach * reach:
		return false
	var half2 := stats.slipstream_half_width * stats.slipstream_half_width
	# Del surfista hacia atrás, tramo por tramo.
	var a := head
	var behind := 0.0
	for i in range(_points.size() - 1, -1, -1):
		var b := Vector2(_points[i].x, _points[i].y)
		var seg := a - b
		var seg_len := seg.length()
		if seg_len > 0.001:
			var t := clampf((p - b).dot(seg) / (seg_len * seg_len), 0.0, 1.0)
			var along := behind + (1.0 - t) * seg_len
			if (
				along >= MIN_BEHIND
				and p.distance_squared_to(b + seg * t) <= half2
				and dir.dot(seg / seg_len) >= MIN_ALIGN
			):
				return true
		behind += seg_len
		a = b
	return false
