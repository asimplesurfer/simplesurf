extends "res://tests/test_base.gd"
## Modo libre dentro de un mapa: eligiendo un mapa (y no el mar abierto), el
## modo libre lo abre para recorrerlo (sin carrera), con olas, tormenta y boyas
## que se pueden atravesar (F).


func run() -> void:
	await _test_menu_choice()
	await _test_explore()


func _test_menu_choice() -> void:
	print("Modo libre desde el menú:")
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	var saved_sea := GameSettings.free_open_sea
	var saved_mode := GameSettings.game_mode
	GameSettings.free_open_sea = false
	menu.start_sandbox()
	_check(menu.started_config.mode == RaceConfig.Mode.EXPLORE, "modo libre en un mapa: dentro del mapa elegido")
	_check(menu.started_config.layout == GameSettings.track_layout, "en el mapa del menú")
	GameSettings.free_open_sea = true
	menu.start_sandbox()
	_check(menu.started_config.mode == RaceConfig.Mode.SANDBOX, "modo libre en el mar abierto: el de siempre")
	# Elegir un mapa en la lista deja exactamente ese (antes pasaba al siguiente).
	var saved_layout := GameSettings.track_layout
	for want in [TrackMap.count() - 1, 0, mini(2, TrackMap.count() - 1)]:
		GameSettings.track_layout = TrackMap.index_of("tropical")
		menu.set_track_layout(want)
		_check(GameSettings.track_layout == want, "elegir el mapa %d en el menú deja ese mapa" % want)
	# La pantalla del modo libre: el mar abierto y todos los mapas; moverse
	# por la grilla elige.
	GameSettings.track_layout = TrackMap.index_of("tropical")
	menu.go_setup(GameSettings.GameMode.FREE)
	await process_frame
	var setup := menu.setup
	_check(setup.map_names().size() == TrackMap.count() + 1 and setup.map_names()[0] == "Mar abierto",
		"en el modo libre se elige el mar abierto o cualquier mapa (%s)" % str(setup.map_names()))
	_check(setup.zone == MatchSetup.Zone.GRID and GameSettings.free_open_sea, "arranca parado en el mar abierto")
	setup.move(Vector2i(1, 0))
	_check(not GameSettings.free_open_sea and GameSettings.track_layout == 0, "moverse a un mapa lo elige")
	setup.start()
	_check(menu.started_config.mode == RaceConfig.Mode.EXPLORE and menu.started_config.layout == 0,
		"y el modo libre se juega adentro de ese mapa")
	setup.move(Vector2i(-1, 0))
	setup.start()
	_check(GameSettings.free_open_sea and menu.started_config.mode == RaceConfig.Mode.SANDBOX,
		"de vuelta en el mar abierto, se juega ahí")
	# La carrera: el mapa con el cursor es el que se juega; pasar por otras
	# filas no cambia nada.
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var level := GameSettings.bot_level
	var waves := GameSettings.wave_mode
	menu.go_setup(GameSettings.GameMode.RACE)
	await process_frame
	setup = menu.setup
	setup.shift_tab(1)
	for i in 3:
		setup.move(Vector2i(0, 1))
	for i in 2:
		setup.move(Vector2i(0, -1))
	_check(GameSettings.bot_level == level and GameSettings.wave_mode == waves and setup.zone == MatchSetup.Zone.ROWS,
		"pasar por las filas no cambia lo elegido ahí")
	setup.shift_tab(-1)
	_check(setup.zone == MatchSetup.Zone.GRID and GameSettings.track_layout == 1,
		"al volver a los mapas, el cursor está en el mapa elegido")
	setup.move(Vector2i(1, 0))
	menu.start_race()
	_check(GameSettings.track_layout == 2 and menu.started_config.layout == 2, "mover el cursor a otro mapa lo elige y se juega ese")
	GameSettings.track_layout = saved_layout
	GameSettings.bot_level = level
	GameSettings.free_open_sea = saved_sea
	GameSettings.game_mode = saved_mode
	menu.queue_free()
	await process_frame


func _test_explore() -> void:
	print("Explorar un mapa:")
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var config := RaceConfig.explore()
	var m: Node = load("res://main.tscn").instantiate()
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	root.add_child(m)
	await process_frame
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var explore := race.get_node_or_null("Explore") as ExploreMode
	_check(config.slots.size() == GameSettings.player_count and explore != null, "solo las personas, sin bots")
	_check(race.state == RaceManager.State.RACING, "arranca sin cuenta regresiva")
	_check(race.free_ride() and race.racers[0].free_ride, "se maneja como en el modo libre")
	_check(course.get_node_or_null("Markers") != null and course.bounds_enabled, "el mapa está normal, con sus boyas")
	# F: las boyas se pueden atravesar (y otra vez F, vuelven a frenar).
	var r: Rider = race.racers[0]
	var outside := course.track.position_at(1.0, course.half_width + 12.0)
	_tap_f()
	await process_frame
	r.position = Vector3(outside.x, r.position.y, outside.z)
	await process_frame
	await process_frame
	var lat := absf(course.track.lateral_of(r.position))
	_check(explore.buoys_open and lat > course.half_width + 5.0, "con F se puede pasar las boyas (%.0f m del centro)" % lat)
	_tap_f()
	await process_frame
	r.position = Vector3(outside.x, r.position.y, outside.z)
	await process_frame
	await process_frame
	lat = absf(course.track.lateral_of(r.position))
	_check(not explore.buoys_open and lat < course.half_width, "otra vez F: las boyas vuelven a frenar")
	# Volar (con F): ESPACIO sube, soltando se queda, SHIFT baja hasta el agua.
	_tap_f()
	await process_frame
	r.position = Vector3(course.track.position_at(0.5).x, r.position.y, course.track.position_at(0.5).z)
	_phys_key(KEY_SPACE, true)
	for i in 90:
		await process_frame
	_phys_key(KEY_SPACE, false)
	var up := r.position.y
	_check(explore.is_flying(r) and up > 12.0, "con F, manteniendo ESPACIO se vuela para arriba (%.0f m)" % up)
	for i in 60:
		await process_frame
	_check(absf(r.position.y - up) < 0.5 and not r.is_fallen(), "soltando, se queda en el aire")
	_phys_key(KEY_SHIFT, true)
	for i in 150:
		await process_frame
	_phys_key(KEY_SHIFT, false)
	for i in 90:
		await process_frame
	_check(not explore.is_flying(r) and r.position.y < 3.0, "manteniendo SHIFT baja hasta el agua y vuelve a surfear")
	_tap_f()
	await process_frame
	# Olas: X sube, Z baja.
	var before := explore.wave_level
	explore.set_wave_level(before - 1)
	_check(explore.wave_level == maxi(before - 1, 0) and GameSettings.sandbox_wave_level == explore.wave_level, "las olas se pueden bajar y subir")
	explore.set_wave_level(before)
	explore.set_storm(true)
	_check(course.storm != null, "se puede prender la tormenta")
	explore.set_storm(false)
	await process_frame
	_check(course.storm == null, "y apagarla")
	# Coma (mantener): el contador de trucos sube solo (para ver la fuente y los colores).
	var hud: Hud = null
	for h in m.find_children("*", "Hud", true, false):
		hud = h
	var label: Label = hud._trick_label if hud else null
	_phys_key(KEY_COMMA, true)
	for i in int(Hud.PREVIEW_STEP * 60.0 * 2.5):
		await process_frame
	var shown := label != null and label.visible and label.text == "×3"
	_phys_key(KEY_COMMA, false)
	await process_frame
	await process_frame
	_check(shown and not label.visible, "manteniendo la coma se ve el contador de trucos subiendo (x3) y al soltarla se va")
	# Nunca termina.
	_check(config.laps >= 99, "no hay final")
	m.queue_free()
	await process_frame
	GameSettings.track_layout = TrackMap.index_of("classic")


func _phys_key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _tap_f() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F
	ev.keycode = KEY_F
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
