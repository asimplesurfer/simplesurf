extends "res://tests/test_base.gd"
## El editor de mapas dentro del juego (MapEditor): probar un mapa que no está
## en el juego, tal como lo manda el editor, y volver al editor con ESC.


func run() -> void:
	print("Editor de mapas dentro del juego:")
	var maps_before := TrackMap.count()
	var layout_before := GameSettings.track_layout
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/maps/tropical.json"))

	# Los mapas del juego pasan la revisión que se hace antes de probar.
	var bad_builtin: Array[String] = []
	for m in TrackMap.all():
		if not m.track_problems().is_empty():
			bad_builtin.append(m.id)
	_check(bad_builtin.is_empty(), "los mapas del juego pasan la revisión de la pista %s" % str(bad_builtin))

	# Un mapa roto no arranca y dice qué tiene.
	var errors := MapEditor.test("esto no es un mapa", false)
	_check(not errors.is_empty() and get_tree().current_scene == null, "un mapa que no se puede leer no arranca")
	var blocked := source.duplicate(true)
	var at: Vector3 = TrackMap.from_dict(source).make_track().position_at(1.0)
	(blocked.pieces as Array).append({"type": "tropical_island", "shape": [
		[at.x - 30.0, at.z - 30.0], [at.x + 30.0, at.z - 30.0], [at.x + 30.0, at.z + 30.0], [at.x - 30.0, at.z + 30.0]]})
	errors = MapEditor.test(JSON.stringify(blocked), false)
	_check(errors.size() > 0 and "tapa la pista" in errors[0] and get_tree().current_scene == null,
		"con una isla arriba de la pista no arranca y avisa (%s)" % str(errors))

	# Con bots: los del menú (uno por lo menos), sin pasarse de los del mapa.
	var probe := TrackMap.from_dict(source)
	GameSettings.bot_count = 0
	var with_bots := RaceConfig.map_test(probe, true)
	GameSettings.bot_count = TrackMap.MAX_BOTS
	var many := RaceConfig.map_test(probe, true)
	_check(with_bots.slots.size() == 2 and many.slots.size() == 1 + probe.max_bots,
		"con bots corre J1 y los bots del menú, de 1 a los que entran en el mapa (%d y %d)" % [with_bots.slots.size(), many.slots.size()])

	# Un mapa cambiado (otro nombre, una vuelta), solo.
	var edited := source.duplicate(true)
	edited["id"] = "mapa_de_prueba"
	edited["name"] = "Mapa de prueba"
	edited["laps"] = 1
	errors = MapEditor.test(JSON.stringify(edited), false)
	for i in 4:
		await process_frame
	_main = get_tree().current_scene
	_race = _main.get_node_or_null("RaceManager") as RaceManager if _main else null
	_course = _main.get_node_or_null("Course") as Course if _main else null
	_check(errors.is_empty() and _race != null and _course != null, "un mapa bien armado arranca una carrera %s" % str(errors))
	if _race == null or _course == null:
		return
	_check(_course.map.id == "mapa_de_prueba" and _race.config.laps == 1,
		"la carrera es en el mapa que mandó el editor (%s, %d vuelta)" % [_course.map.id, _race.config.laps])
	_check(_race.racers.size() == 1 and _race.racers[0].is_human, "probando solo corre J1 y nadie más (%d)" % _race.racers.size())
	_check(TrackMap.count() == maps_before and GameSettings.track_layout == layout_before,
		"probar no suma el mapa al juego ni cambia el mapa elegido")
	_check(_race.time_trial == null, "probar no toca los récords de contrarreloj")

	# La pausa (ENTER) ofrece volver al editor.
	await _key(KEY_ENTER)
	for i in 3:
		await process_frame
	var pause := _race.pause_menu
	_check(pause != null and pause.is_open(), "en la prueba, ENTER abre la pausa")
	if pause:
		var names: Array[String] = []
		for b in pause.find_children("*", "Button", true, false):
			names.append(String(b.name))
		_check(names.has("Volver al editor") and not names.has("Volver al menú"), "la pausa ofrece volver al editor %s" % str(names))
		pause.close()
		for i in 30:
			await process_frame

	# R: otra vez, en el mismo mapa.
	await _key(KEY_R)
	for i in 4:
		await process_frame
	_main = get_tree().current_scene
	_course = _main.get_node_or_null("Course") as Course if _main else null
	_check(_course != null and _course.map.id == "mapa_de_prueba", "R reinicia la prueba en el mismo mapa")

	# ESC: de vuelta al editor (atrás queda el menú).
	await _key(KEY_ESCAPE)
	for i in 4:
		await process_frame
	var menu := get_tree().current_scene as CharacterSelect
	_check(menu != null, "ESC en la prueba vuelve al editor (con el menú atrás)")
	_check(menu != null and menu.get_node_or_null("EditorButton") == null, "fuera de la web el menú no muestra el editor")
	get_tree().paused = false
	if menu:
		get_tree().current_scene = null
		menu.queue_free()
		await process_frame

	# El botón del menú (en la web).
	MapEditor.force_available = true
	var web_menu := CharacterSelect.new()
	web_menu.auto_start = false
	root.add_child(web_menu)
	await process_frame
	var button := web_menu.get_node_or_null("EditorButton")
	_check(button != null, "en la web el menú principal tiene el botón del editor de mapas")
	web_menu.go_players()
	await process_frame
	_check(web_menu.get_node_or_null("EditorButton") == null, "el botón del editor está solo en el menú principal")
	MapEditor.force_available = false
	MapEditor.is_open = false
	get_tree().paused = false
	web_menu.queue_free()
	await process_frame
