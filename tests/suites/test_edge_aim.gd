extends "res://tests/test_base.gd"
## El rebote contra las boyas te endereza, a lo largo de la línea de boyas,
## para el lado que más te acerca a tu próximo control por la pista (ponderado
## con hacia dónde mirás). En Ida y vuelta (se sale hacia el fondo), ya pasado
## el control de la punta:
## a mitad del giro te deja volviendo (no hacia el fondo); un roce yendo
## derecho hacia la punta no te da vuelta; en la curva del fondo te lleva para
## el lado al que mirás. Antes del control, te sigue mandando hacia él.
## En Ocho asimétrico, yendo al control 5 después del cruce: contra las boyas
## de la "V" que queda abajo del cruce, y en la pasada que no es (la que va al
## control 1), te manda hacia el cruce (no a dar la vuelta por el otro lado).

## Centro del carril (x) en Ida y vuelta.
const LANE_X := 28.11


func run() -> void:
	print("Rebote contra las boyas (hacia el próximo control):")
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	await _ida_y_vuelta()
	await _ocho()
	GameSettings.load_settings()


func _start(map: String) -> void:
	GameSettings.track_layout = TrackMap.index_of(map)
	_main = load("res://main.tscn").instantiate()
	(_main.get_node("RaceManager") as RaceManager).config = RaceConfig.create(1, 0, 1)
	root.add_child(_main)
	await process_frame
	await process_frame
	_race = _main.get_node("RaceManager") as RaceManager
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_rider = _race.humans()[0]
	_course.hazards_enabled = false
	_race.skip_countdown()
	_set_action(&"p1_down", false)
	await _wait(0.3)


func _ida_y_vuelta() -> void:
	await _start("ida_y_vuelta")
	var lim := _course.half_width - Course.EDGE_MARGIN - 0.1

	# Ida (la carrera sale hacia el fondo), antes del control 1, el de la punta
	# de abajo: girando para volver, te sigue mandando a buscarlo.
	var a := await _walk(_race.progress_of(_rider), func() -> bool: return _rider.position.z < -195.0)
	var go := await _touch(Vector2(LANE_X - lim, -200.0), Vector2(-0.98, 0.2))
	_check(go.y < -0.5, "antes del control de la punta, te manda a buscarlo (%.2f, %.2f)" % [go.x, go.y])

	# Pasado el control 1 (el de la punta de abajo).
	a = await _walk(a, func() -> bool: return _race.next_checkpoint(_rider) == 2)
	go = await _touch(Vector2(LANE_X - lim, -214.0), Vector2(-0.98, 0.2))
	_check(go.y > 0.5, "a mitad del giro por la izquierda: te deja volviendo (%.2f, %.2f)" % [go.x, go.y])
	go = await _touch(Vector2(LANE_X + lim, -214.0), Vector2(0.98, 0.2))
	_check(go.y > 0.5, "a mitad del giro por la derecha: te deja volviendo (%.2f, %.2f)" % [go.x, go.y])
	go = await _touch(Vector2(LANE_X - lim, -221.0), Vector2(-0.15, -0.99))
	_check(go.y < -0.5, "un roce yendo derecho a la punta no te da vuelta (%.2f, %.2f)" % [go.x, go.y])
	# La curva del fondo (medio círculo de las boyas).
	var tip := (_course.track as PathTrack).shuttle_tips[1]
	var bottom := tip + Vector2(0.0, -1.0) * lim
	if (_course.track as PathTrack).shuttle_tips[0].y < tip.y:
		tip = (_course.track as PathTrack).shuttle_tips[0]
		bottom = tip + Vector2(0.0, -1.0) * lim
	go = await _touch(bottom + Vector2(-1.0, 0.0), Vector2(-0.3, -0.95))
	_check(go.x < -0.3, "en la curva del fondo, mirando a la izquierda: te lleva por la izquierda (%.2f, %.2f)" % [go.x, go.y])
	go = await _touch(bottom + Vector2(1.0, 0.0), Vector2(0.3, -0.95))
	_check(go.x > 0.3, "en la curva del fondo, mirando a la derecha: te lleva por la derecha (%.2f, %.2f)" % [go.x, go.y])

	# Punta de arriba: pasado el control 2, yendo hacia la punta (+z).
	a = await _walk(a, func() -> bool:
		return _race.next_checkpoint(_rider) == 3 and _rider.position.z > 34.0)
	go = await _touch(Vector2(LANE_X - lim, 38.0), Vector2(-0.98, -0.2))
	_check(go.y < -0.5, "punta de arriba, a mitad del giro: te deja volviendo (%.2f, %.2f)" % [go.x, go.y])

	_main.queue_free()
	await process_frame


func _ocho() -> void:
	await _start("ocho_asimetrico")
	var lim := _course.half_width - Course.EDGE_MARGIN - 0.1
	await _walk(_race.progress_of(_rider), func() -> bool:
		return _race.next_checkpoint(_rider) == 5 and _rider.position.z < -4.0)
	# Abajo del cruce, en la "V" entre la pasada que va al control 5 (hacia el
	# sudoeste) y la que va al control 1 (viene del sudeste), contra las boyas
	# de esa otra pasada, yendo hacia el sur (como en el registro).
	var go := await _touch(Vector2(3.0, -12.0), Vector2(0.3, -0.95))
	_check(go.x < -0.3, "en la V abajo del cruce, yendo al sur: no te manda al sudeste (%.2f, %.2f)" % [go.x, go.y])
	go = await _touch(Vector2(4.0, -13.0), Vector2(0.6, -0.8))
	_check(go.x < -0.3, "en la V, yendo al sudeste: no te manda al sudeste (%.2f, %.2f)" % [go.x, go.y])
	# En la pasada que no es (la que va al control 1), contra sus boyas.
	var g := _course.track.locate_route(Vector3(14.9, 0.0, -12.95))
	var e1 := _course.track.position_at(g.x, lim)
	var e2 := _course.track.position_at(g.x, -lim)
	var ne := Vector2(e1.x, e1.z) if e1.x > e2.x else Vector2(e2.x, e2.z)
	var sw := Vector2(e2.x, e2.z) if e1.x > e2.x else Vector2(e1.x, e1.z)
	go = await _touch(ne, Vector2(0.9, -0.2))
	_check(go.x < -0.3 and go.y > 0.3, "en la otra pasada, contra las boyas: te manda hacia el cruce (%.2f, %.2f)" % [go.x, go.y])
	go = await _touch(sw, Vector2(0.2, -0.9))
	_check(go.x < -0.3 and go.y > 0.3, "en la otra pasada, del otro lado: te manda hacia el cruce (%.2f, %.2f)" % [go.x, go.y])
	var p := Vector2(14.9, -12.95)
	var aim := _race.aim_for(_rider, Vector3(p.x, 0.0, p.y))
	var d := _course.aim_dir(aim)
	_check(d.x < -0.3 and d.y > 0.3, "en la otra pasada, el sentido de la carrera va hacia el cruce (%.2f, %.2f)" % [d.x, d.y])
	_main.queue_free()
	await process_frame


## Lo lleva por la pista (desde el ángulo `a`) hasta que `done` dé true.
## Devuelve el ángulo donde quedó.
func _walk(a: float, done: Callable) -> float:
	var steps := 0
	while not done.call() and steps < 3000:
		_teleport(_course.track.position_at(a))
		_rider.heading = _course.track.heading_at(a)
		_rider.speed = 12.0
		await process_frame
		a += 0.01
		steps += 1
	return a


## Lo pone en `at`, yendo hacia `toward` (contra las boyas), y devuelve hacia
## dónde quedó yendo después del toque.
func _touch(at: Vector2, toward: Vector2) -> Vector2:
	_rider.remove_meta("on_edge") if _rider.has_meta("on_edge") else null
	_teleport(Vector3(at.x, 0.0, at.y))
	var d := toward.normalized()
	_rider.heading = atan2(-d.x, -d.y)
	_rider.speed = 15.0
	for i in 3:
		await process_frame
	var f := _rider.forward()
	return Vector2(f.x, f.z)
