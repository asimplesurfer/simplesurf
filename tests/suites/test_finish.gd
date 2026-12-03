extends "res://tests/test_base.gd"
## Al llegar a la meta: sin controles, desfile en fila por la pista (en el
## orden de llegada, separados), sin caerse ni molestar a los que siguen
## corriendo (chocan contra él, no lo atraviesan); la cámara da la vuelta para
## verlo festejar y el HUD deja solo el puesto. Al llegar todas las personas,
## los bots que faltan llegan con un tiempo calculado (no hay que esperarlos)
## y se ven los resultados con todos los tiempos.


func run() -> void:
	print("Final de carrera (desfile, cámara, HUD y tiempos):")
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	var config := RaceConfig.create(1, 3, 1)
	_main = load("res://main.tscn").instantiate()
	(_main.get_node("RaceManager") as RaceManager).config = config
	root.add_child(_main)
	await process_frame
	await process_frame
	_race = _main.get_node("RaceManager") as RaceManager
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_rider = _race.humans()[0]
	_course.hazards_enabled = false
	_race.skip_countdown()
	var bots := _race.racers.filter(func(r: Rider) -> bool: return not r.is_human)
	_check(bots.size() == 3, "carrera con 3 bots")
	await _wait(3.0)

	# La persona da la vuelta enseguida (los bots siguen lejos de la meta).
	var a := _race.progress_of(_rider)
	while not _race.finished(_rider):
		_teleport(_course.track.position_at(a))
		_rider.heading = _course.track.heading_at(a)
		await process_frame
		a += 0.1
	_check(_race.place_of(_rider) == 1 and _rider.parading and _rider.controls_locked,
		"al llegar no se juega más: desfila (sin controles)")

	# Llegaron todas las personas: los bots que faltan llegan con un tiempo
	# calculado, en el orden en que iban y después de la persona.
	_check(_race.state == RaceManager.State.FINISHED, "con todas las personas llegadas, termina la carrera")
	var ranking := _race.ranking()
	var times_ok := true
	var last := -1.0
	for r in ranking:
		if not _race.finish_times.has(r) or float(_race.finish_times[r]) <= last:
			times_ok = false
		else:
			last = float(_race.finish_times[r])
	_check(times_ok and ranking[0] == _rider, "todos tienen tiempo, en orden (los bots, calculados sin esperarlos)")
	_check(bots.all(func(r: Rider) -> bool: return r.parading), "los bots que faltaban también pasan al desfile")

	# Sin controles: aunque apriete, va adonde lo lleva el desfile.
	_set_action(&"p1_left", true)
	_set_action(&"p1_drift", true)
	await _wait(0.5)
	var off := Vector2(_rider.position.x - _rider.parade_to.x, _rider.position.z - _rider.parade_to.z).length()
	_check(off < 0.5 and _rider.drift_side == 0 and _state() == &"riding",
		"apretando no dobla ni derrapa: sigue el desfile (a %.2f m)" % off)
	_set_action(&"p1_left", false)
	_set_action(&"p1_drift", false)

	# Avanza solo por la pista, por un costado.
	var s0 := _course.track.angle_of(_rider.position)
	await _wait(2.0)
	var moved := wrapf(_course.track.angle_of(_rider.position) - s0, -PI, PI) / TAU * _course.track.length()
	var lat := _course.track.lateral_of(_rider.position)
	_check(moved > 10.0 and absf(lat) < _course.half_width, "avanza solo por la pista (%.0f m en 2 s, a %.1f m del medio)" % [moved, lat])

	# El HUD: solo el puesto.
	var hud: Hud = (_main.get_node("Views") as SplitScreen).huds[0]
	var shown: Array[String] = []
	for c in hud._root.get_children():
		if (c as CanvasItem).visible:
			shown.append(String(c.name))
	_check(shown.size() == 1 and hud._place_label.visible and hud._place_label.text == "1º",
		"en la pantalla queda solo el puesto (%s, %s)" % [hud._place_label.text, str(shown)])

	# La cámara: adelante, mirándolo festejar.
	var cam := (_main.get_node("Views") as SplitScreen).views[0].get_camera_3d()
	var to_cam := cam.global_position - _rider.global_position
	var body := _rider.global_position + Vector3.UP * ChaseCamera.CELEBRATE_LOOK
	var looks := (-cam.global_transform.basis.z).dot((body - cam.global_position).normalized())
	_check(to_cam.dot(_rider.forward()) > 2.0 and looks > 0.95,
		"la cámara queda adelante, mirándolo (%.1f m adelante, %.2f)" % [to_cam.dot(_rider.forward()), looks])

	# Nadie lo tira ni lo atraviesa: un bot que se le mete encima rebota.
	var bot: Rider = bots[0]
	bot.parading = false
	bot.race_finished = false
	await process_frame
	var fell := false
	var inside := false
	for i in 30:
		var p := _rider.position + _rider.forward() * -0.3
		bot.position = Vector3(p.x, _rider.position.y, p.z)
		bot.heading = _rider.heading
		bot.speed = 15.0
		await process_frame
		fell = fell or _rider.is_fallen()
		var d := Vector2(bot.position.x - _rider.position.x, bot.position.z - _rider.position.z).length()
		# (Se tocan: a lo sumo lo que avanza en un paso de física más cerca.)
		inside = inside or d < Rider.BUMP_RADIUS * 0.75
	_check(not fell and not inside and _rider.parading, "chocándolo no se cae ni se lo atraviesa")
	bot.fall()
	bot.state_machine.transition_to(&"riding")
	bot.parading = true
	bot.race_finished = true

	# El desfile: en el orden de llegada, separados.
	await _wait(25.0)
	var order := _race._finish_order
	var gaps: Array[String] = []
	var in_line := true
	var length := _course.track.length()
	for i in range(1, order.size()):
		var g := wrapf(float(_race._parade_s[order[i - 1]]) - float(_race._parade_s[order[i]]), -length * 0.5, length * 0.5)
		gaps.append("%.1f" % g)
		if absf(g - RaceManager.PARADE_GAP) > 2.0:
			in_line = false
	_check(in_line, "desfilan en fila, en el orden de llegada, a %.0f m uno de otro (%s)" % [RaceManager.PARADE_GAP, ", ".join(gaps)])
	_check(order.all(func(r: Rider) -> bool: return not r.is_fallen()), "ninguno del desfile se cae")

	# Los resultados, con todos los tiempos.
	var results := _main.get_node("Results") as ResultsPanel
	_check(results._panel.visible and not results._list.text.contains("--"),
		"se ven los resultados con el tiempo de todos")
	_main.queue_free()
	await process_frame
