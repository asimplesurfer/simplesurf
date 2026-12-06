class_name Slipstream
extends RefCounted
## Rebufo: yendo por la estela de otro surfista (el recorrido que dejó sobre el
## agua, con sus curvas, mientras no se disolvió), la velocidad sube de a poco
## hasta RiderStats.slipstream_speed_mult. No hace falta ir justo detrás de él:
## vale aunque ya esté lejos, haya saltado o se haya caído; lo que cuenta es la
## estela. Al salir de ella el bonus se mantiene slipstream_hold_time segundos
## (para poder pasarlo por el costado sin quedar en la cortina de su derrape) y
## después se apaga.
##
## La estela es la misma que se ve (BoardTrail): dura slipstream_wake_time y se
## va abriendo con el tiempo. Se lleva aparte porque BoardTrail no se arma para
## los bots que nadie mira.

## Cada cuántos metros se guarda un punto de la estela.
const SAMPLE_DISTANCE := 1.0
## Hay que ir más o menos para el mismo lado que la estela (coseno del ángulo,
## ~60°): cruzarla de costado no cuenta.
const MIN_ALIGN := 0.5
## La estela sale de la cola de la tabla (como la que se ve).
const TAIL := 0.95
## Más que esto (m) desde el último punto en un paso: reapareció en otro lado.
const MAX_GAP := 5.0

var rider: Rider
## 0..1: cuánto rebufo tiene (1 = la velocidad por slipstream_speed_mult).
var amount: float = 0.0
## true si en este paso está adentro de la estela de alguien.
var in_wake: bool = false
## De quién es la estela por la que va (null si no va por ninguna).
var wake_of: Rider = null
## Segundos que le quedan al bonus después de salir de la estela (mientras,
## `amount` no baja).
var hold: float = 0.0
## Puntos de la estela, del más viejo al más nuevo: x, z del mundo, cuándo se
## guardó y 1 si empieza un tramo nuevo (después de un salto o una caída).
var _points: Array[Vector4] = []
## Lo que ocupan los puntos (para descartar rápido a los que están lejos).
var _bounds := Rect2()
## true si está dejando estela ahora (el último tramo llega hasta la tabla).
var _emitting: bool = false
var _time: float = 0.0


func _init(p_rider: Rider) -> void:
	rider = p_rider


## Un paso de física: guarda la estela propia y mira si va por la de otro.
func update(delta: float) -> void:
	_time += delta
	_record()
	if rider.is_fallen() or rider.in_tube():
		amount = 0.0
		hold = 0.0
		in_wake = false
		wake_of = null
		return
	wake_of = _someone_wake() if rider.grounded else null
	in_wake = wake_of != null
	var stats := rider.stats
	if in_wake:
		amount = minf(1.0, amount + delta / maxf(stats.slipstream_build_time, 0.01))
		hold = stats.slipstream_hold_time
	elif hold > 0.0:
		hold = maxf(0.0, hold - delta)
	else:
		amount = maxf(0.0, amount - delta / maxf(stats.slipstream_fade_time, 0.01))


## Multiplicador de la velocidad (1 sin rebufo).
func speed_mult() -> float:
	return 1.0 + (rider.stats.slipstream_speed_mult - 1.0) * amount


## Medio ancho de la estela (m) con esta edad (s): se va abriendo.
func half_width(age: float) -> float:
	return rider.stats.slipstream_half_width + rider.stats.slipstream_spread * age


## true si deja estela ahora: parado en la tabla, en el agua y con velocidad.
func _leaves_wake() -> bool:
	return (
		rider.grounded
		and not rider.is_fallen()
		and not rider.in_tube()
		and rider.recovery_stage == Rider.RecoveryStage.STANDING
		and rider.speed >= rider.stats.slipstream_min_speed
	)


func _tail() -> Vector2:
	var t := rider.position - rider.forward() * TAIL
	return Vector2(t.x, t.z)


func _record() -> void:
	var changed := false
	var lifetime := rider.stats.slipstream_wake_time
	while not _points.is_empty() and _time - _points[0].z > lifetime:
		_points.pop_front()
		changed = true
	if _leaves_wake():
		var p := _tail()
		var gap := INF if _points.is_empty() else p.distance_to(Vector2(_points[-1].x, _points[-1].y))
		if not _emitting or gap > MAX_GAP:
			# Empieza un tramo nuevo (no se une con lo de antes del salto o de
			# donde estaba si reapareció en otro lado).
			_points.append(Vector4(p.x, p.y, _time, 1.0))
			changed = true
		elif gap >= SAMPLE_DISTANCE:
			_points.append(Vector4(p.x, p.y, _time, 0.0))
			changed = true
		_emitting = true
	else:
		_emitting = false
	if changed:
		_update_bounds()


func _update_bounds() -> void:
	if _points.is_empty():
		_bounds = Rect2()
		return
	_bounds = Rect2(_points[0].x, _points[0].y, 0.0, 0.0)
	for q in _points:
		_bounds = _bounds.expand(Vector2(q.x, q.y))


func _someone_wake() -> Rider:
	var me := Vector2(rider.position.x, rider.position.z)
	var dir := Vector2(rider.forward().x, rider.forward().z)
	for node in rider.get_tree().get_nodes_in_group("riders"):
		var other := node as Rider
		# Solo los de la misma partida (en los tests puede haber varias abiertas).
		# Los del desfile (ya llegaron) no dan rebufo: no ayudan a los que corren.
		if other == null or other == rider or other.water != rider.water or other.slipstream == null or other.parading:
			continue
		if other.slipstream.covers(me, dir):
			return other
	return null


## true si el punto `p` (x, z del mundo), yendo hacia `dir`, está sobre esta
## estela (y va para el mismo lado que ella).
func covers(p: Vector2, dir: Vector2) -> bool:
	if _points.is_empty():
		return false
	var widest := half_width(rider.stats.slipstream_wake_time)
	var area := _bounds
	if _emitting:
		area = area.expand(_tail())
	if not area.grow(widest).has_point(p):
		return false
	# Tramo por tramo, del más viejo al más nuevo (los cortes no se unen).
	for i in range(1, _points.size()):
		if _points[i].w > 0.5:
			continue
		if _on_segment(p, dir, _points[i - 1], _points[i]):
			return true
	# El último tramo llega hasta la tabla, si sigue dejando estela.
	if _emitting:
		var tail := _tail()
		if _on_segment(p, dir, _points[-1], Vector4(tail.x, tail.y, _time, 0.0)):
			return true
	return false


## Tramo de `a` (más viejo) a `b`: lo cubre si está a menos del ancho que
## tiene la estela ahí y va para el mismo lado.
func _on_segment(p: Vector2, dir: Vector2, a: Vector4, b: Vector4) -> bool:
	var pa := Vector2(a.x, a.y)
	var seg := Vector2(b.x, b.y) - pa
	var len2 := seg.length_squared()
	if len2 < 0.000001:
		return false
	if dir.dot(seg) < MIN_ALIGN * sqrt(len2):
		return false
	var t := clampf((p - pa).dot(seg) / len2, 0.0, 1.0)
	var age := _time - lerpf(a.z, b.z, t)
	var half := half_width(age)
	return p.distance_squared_to(pa + seg * t) <= half * half


## Para los bots que la buscan: el punto de esta estela al que conviene
## apuntar desde `from` (x, z del mundo) yendo hacia `along`: el que queda
## más cerca de `dist` metros adelante, de los que todavía duran `min_life`
## segundos. Vector2(INF, INF) si no hay ninguno.
func aim_point(from: Vector2, along: Vector2, dist: float, min_life: float = 0.3) -> Vector2:
	var best := Vector2(INF, INF)
	var best_err := INF
	var lifetime := rider.stats.slipstream_wake_time
	var dir := along.normalized()
	for q in _points:
		if lifetime - (_time - q.z) < min_life:
			continue
		var p := Vector2(q.x, q.y)
		var rel := p - from
		if rel.dot(dir) < 3.0:
			continue
		var err := absf(rel.length() - dist)
		if err < best_err:
			best_err = err
			best = p
	return best
