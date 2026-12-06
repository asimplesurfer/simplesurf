extends "res://tests/test_base.gd"
## Modo libre: remar, olas regulables, tormenta en el momento, circuitos.


func run() -> void:
	# En el modo libre no hay avance automático: arranca sin nada apretado.
	_set_action(&"p1_down", false)
	await process_frame
	await _test_sandbox()


func _test_sandbox() -> void:
	print("Modo libre:")
	var saved_weather := GameSettings.weather
	var saved_players := GameSettings.player_count
	GameSettings.weather = GameSettings.Weather.SUNNY
	GameSettings.player_count = 1
	# Mar calmo para probar el remo (una ola al azar podría llevarlo).
	GameSettings.sandbox_wave_level = 0
	var m: Node = load("res://sandbox.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	var sb := m.get_node("Session") as Sandbox
	var world := m.get_node("World") as SandboxWorld
	var waves := m.get_node("WaveManager") as WaveManager
	var water := m.get_node("Water") as Water
	_check(sb.free_ride() and sb.config.mode == RaceConfig.Mode.SANDBOX, "es el modo libre")
	_check(sb.racers.size() == 1 and sb.humans().size() == 1, "sin bots: solo el jugador")
	# Arranca sin olas grandes (nivel 0): la escala se pone de una.
	waves.amplitude_scale = 0.0
	_check(get_nodes_in_group("island").is_empty(), "en mar abierto (sin islas)")
	_check(world.rings.size() >= 10 and world.geysers.size() >= 5, "con circuitos de práctica (círculos y géiseres)")
	var far := true
	for f in world.floaters:
		if Vector2(f.position.x, f.position.z).length() < 90.0:
			far = false
	_check(far, "los circuitos están lejos de la largada")
	var r := sb.racers[0]
	_rider = r
	await _wait(0.3)
	_check(r.state_machine.current_name == &"paddling" and r.speed < 0.2, "arranca quieto, acostado en la tabla")
	var body := (r.get_node("Visual") as RiderVisual)._body
	var phase_before: float = body._paddle_phase
	await _wait(2.0)
	_check(r.speed < 0.2, "sin aceleración automática: sin tocar nada no avanza")
	_check(is_equal_approx(body._paddle_phase, phase_before), "quieto no rema (los brazos descansan)")
	# Empuja el stick: rema, toma impulso y se para.
	_set_action(&"p1_up", true)
	await _wait(0.6)
	_check(r.state_machine.current_name == &"paddling" and r.speed > 0.3, "empujando, rema acostado")
	var anim := (r.get_node("Visual") as RiderVisual)._body.anim
	_check(anim == &"paddle", "con la animación de remar con los brazos (%s)" % anim)
	_check(body._paddle_phase > phase_before, "al avanzar rema")
	await _wait_until_state(&"riding", 5.0)
	_check(r.state_machine.current_name == &"riding", "con impulso se para en la tabla")
	await _wait(2.0)
	_check(r.speed > 7.0, "parado y empujando, va rápido (%.1f m/s)" % r.speed)
	# Suelta el stick: se frena y vuelve a remar.
	_set_action(&"p1_up", false)
	await _wait_until_state(&"paddling", 8.0)
	_check(r.state_machine.current_name == &"paddling", "al soltar se frena y se acuesta a remar")
	# Sin derrape.
	_set_action(&"p1_drift", true)
	await process_frame
	await process_frame
	_check(not r.input.drift, "no hay derrape en el modo libre")
	_set_action(&"p1_drift", false)

	# Olas: con el nivel al máximo son como en una carrera; con 0 no hay.
	for i in 6:
		await _press(&"p1_waves_up")
	_check(sb.wave_level == GameSettings.SANDBOX_WAVE_LEVELS, "las olas suben hasta el máximo")
	await _wait(4.0)
	_check(is_equal_approx(waves.amplitude_scale, 1.0), "al máximo, olas de la altura de una carrera")
	var max_amp := 0.0
	await _wait(6.0)
	for sw in water.swells:
		max_amp = maxf(max_amp, sw.max_amplitude)
	_check(max_amp > 0.0 and max_amp <= waves.amplitude_max + 0.01, "nunca más altas que en una carrera (%.1f m)" % max_amp)
	for i in 6:
		await _press(&"p1_waves_down")
	_check(sb.wave_level == 0, "y bajan hasta 0")
	await _wait(8.0)
	var big := 0
	for sw in water.swells:
		if sw.amplitude > 0.3:
			big += 1
	_check(big == 0, "con 0 no quedan olas grandes")
	await _press(&"p1_waves_up")
	_check(sb.wave_level == 1 and GameSettings.sandbox_wave_level == 1, "el nivel se recuerda")

	# Tormenta en el momento: se prende y se apaga dejando todo como estaba.
	var env_before := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := m.get_node("Sun") as DirectionalLight3D
	var sun_before := sun.light_energy
	var waves_before := water.waves
	var amp_before := waves.amplitude_max
	var color_before: Variant = water.shader_material().get_shader_parameter("deep_color")
	var vis := (sb.racers[0] as Rider).get_node("Visual") as RiderVisual
	var fx_before: Dictionary = water.fx_colors()
	await _press(&"p1_storm")
	_check(sb.storm_on() and sb.storm != null, "T prende la tormenta")
	await process_frame
	await process_frame
	var fx_storm: Dictionary = water.fx_colors()
	_check(
		(fx_storm.foam as Color).v < (fx_before.foam as Color).v and vis.water_colors() == fx_storm,
		"con tormenta el agua que levanta la tabla es más oscura (y la tabla la usa)"
	)
	_check(sb.storm.rain.size() == 1 and water.waves.max_height() > 1.4, "llueve y el mar se pica")
	await _press(&"p1_storm")
	await process_frame
	_check(not sb.storm_on(), "T la apaga")
	_check(
		(m.get_node("WorldEnvironment") as WorldEnvironment).environment == env_before
		and is_equal_approx(sun.light_energy, sun_before)
		and water.waves == waves_before
		and is_equal_approx(waves.amplitude_max, amp_before)
		and water.shader_material().get_shader_parameter("deep_color") == color_before
		and water.fx_colors() == fx_before,
		"y queda todo como estaba (cielo, luz, agua y olas)"
	)
	await process_frame
	_check(vis.water_colors() == fx_before, "el agua que levanta la tabla vuelve a la de antes")
	var cam := (m.get_node("Views") as SplitScreen).cameras[0]
	_check(cam.get_node_or_null("Rain") == null, "sin lluvia")

	# Un círculo de práctica da nitro.
	r.position = world.rings[0].position
	r.position.y = world.rings[0].position.y - 0.9
	r.reset_nitro()
	await process_frame
	await process_frame
	_check(r.nitro > 0.0, "pasar por un círculo de práctica da nitro")
	var as_node: Node = sb
	_check(
		as_node is GameSession and not as_node is RaceManager,
		"el modo libre no es una carrera (base común: GameSession)"
	)
	# Pausa (ESC / Start): frena el juego y deja bajar la música y los efectos.
	sb.toggle_pause()
	await process_frame
	var pause := sb.pause_menu
	_check(pause != null and pause.is_open() and root.get_tree().paused if pause else false, "ESC / Start abre la pausa y frena el juego")
	var saved_music := GameSettings.music_volume
	var saved_sfx := GameSettings.sfx_volume
	pause.music_slider.value = 50.0
	pause.sfx_slider.value = 0.0
	var mbus := AudioServer.get_bus_index("Music")
	var sbus := AudioServer.get_bus_index("SFX")
	_check(
		is_equal_approx(GameSettings.music_volume, 0.5) and absf(AudioServer.get_bus_volume_db(mbus) - linear_to_db(0.5)) < 0.1,
		"la música se baja sola (%.1f dB)" % AudioServer.get_bus_volume_db(mbus)
	)
	_check(AudioServer.is_bus_mute(sbus) and not AudioServer.is_bus_mute(mbus), "los efectos se apagan aparte de la música")
	var audio := root.get_node("AudioManager")
	_check(audio.player.bus == "Music" and audio.ocean.bus == "SFX", "la música y los efectos van cada uno a su volumen")
	# Fondo: el juego se ve atrás desenfocado y con luces (shader que lee la
	# pantalla); el foco se va de a poco y el panel queda encima, sin efecto.
	var backdrop := pause.backdrop
	var backdrop_mat := backdrop.material as ShaderMaterial
	_check(
		backdrop_mat != null and backdrop_mat.shader.code.contains("hint_screen_texture"),
		"el fondo de la pausa es el juego (en vivo) pasado por el desenfoque"
	)
	_check(pause.blur_amount() < 0.5, "el desenfoque arranca de a poco (%.2f)" % pause.blur_amount())
	for i in 45:
		await process_frame
	_check(
		is_equal_approx(pause.blur_amount(), 1.0) and is_equal_approx(float(backdrop_mat.get_shader_parameter("amount")), 1.0),
		"en medio segundo el fondo queda del todo desenfocado"
	)
	var game_views := (m.get_node("Views") as SplitScreen).views
	_check(
		not game_views.is_empty() and game_views.all(func(v: SubViewport) -> bool: return v.render_target_update_mode == SubViewport.UPDATE_DISABLED),
		"con la pausa abierta, el 3D no se vuelve a dibujar (en pausa no cambia)"
	)
	var panel_box := pause.get_node("Menu") as Control
	_check(
		panel_box.get_index() > backdrop.get_index() and panel_box.material == null and not backdrop.is_ancestor_of(panel_box),
		"el panel se dibuja encima del fondo, nítido"
	)
	# La opción elegida ("Continuar") va arriba de una tabla de surf, que se
	# desliza a la que se elija después; arriba / abajo dan la vuelta.
	var board_on := func(c: Control) -> bool:
		var area := pause.board.get_global_rect()
		return area.has_point(c.get_global_rect().get_center()) and area.size.y < 220.0
	var chosen := root.get_viewport().gui_get_focus_owner() as Control
	_check(chosen is Button and chosen.name == "Continuar" and board_on.call(chosen), "la tabla marca la opción elegida (Continuar)")
	var last := chosen.get_node(chosen.focus_neighbor_top) as Control
	_check(last is Button and last.name == "Volver al menú", "desde la primera opción, arriba lleva a la última")
	# Ajustes: ahí se cambia el volumen; ESC vuelve a la pausa (no la cierra).
	var settings_button := pause.get_node("Menu").find_child("Ajustes", true, false) as Button
	settings_button.pressed.emit()
	for i in 30:
		await process_frame
	_check(
		pause.music_slider.is_visible_in_tree() and pause.music_slider.has_focus() and board_on.call(pause.music_slider),
		"Ajustes muestra el volumen y la tabla pasa a la música"
	)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	_check(
		pause.is_open() and settings_button.has_focus() and not pause.music_slider.is_visible_in_tree(),
		"en Ajustes, ESC vuelve a la pausa (no la cierra)"
	)
	pause.close()
	await process_frame
	_check(not root.get_tree().paused, "al seguir, el juego sigue")
	_check(pause.visible and pause.blur_amount() > 0.0, "al cerrar, el desenfoque se va de a poco")
	_check(
		game_views.all(func(v: SubViewport) -> bool: return v.render_target_update_mode != SubViewport.UPDATE_DISABLED),
		"y el 3D se vuelve a dibujar enseguida"
	)
	for i in 30:
		await process_frame
	_check(not pause.visible and pause.blur_amount() == 0.0, "y después el fondo queda nítido (sin efecto)")
	# Con mando: A elige la opción marcada ("Continuar") y B vuelve al juego.
	sb.toggle_pause()
	await process_frame
	await process_frame
	var pad_a := InputEventJoypadButton.new()
	pad_a.button_index = JOY_BUTTON_A
	pad_a.pressed = true
	root.push_input(pad_a)
	await process_frame
	_check(not pause.is_open() and not root.get_tree().paused, "con el mando, A elige en la pausa (Continuar)")
	sb.toggle_pause()
	await process_frame
	await process_frame
	var pad_b := InputEventJoypadButton.new()
	pad_b.button_index = JOY_BUTTON_B
	pad_b.pressed = true
	root.push_input(pad_b)
	await process_frame
	_check(not pause.is_open(), "con el mando, B cierra la pausa")
	pause.close()
	GameSettings.music_volume = saved_music
	GameSettings.sfx_volume = saved_sfx
	audio.apply_volumes()
	# El agua tiene su color original (sin panel de ajustes).
	await process_frame
	_check(m.get_node_or_null("Views/TuningPanel") == null, "no hay panel de ajustes del agua (F9)")
	_check(water.shader_material().get_shader_parameter("deep_color") == WaterPalette.BASE.deep_color, "el agua tiene su color original (la base)")
	# Cámara: a 3 m; con turbo, a la misma distancia de siempre (8,3 m).
	var chase := (m.get_node("Views") as SplitScreen).cameras[0]
	var flat_dist := func() -> float:
		var d := chase._desired_position() - r.global_position
		return Vector2(d.x, d.z).length()
	chase._boost = 0.0
	var speed_saved := r.speed
	r.speed = 0.0
	_check(absf(flat_dist.call() - 4.5) < 0.01, "quieto, la cámara va a 4,5 m (%.2f m)" % flat_dist.call())
	r.speed = 8.0
	_check(absf(flat_dist.call() - 3.0) < 0.01, "andando, la cámara va a 3 m (%.2f m)" % flat_dist.call())
	chase._boost = 1.0
	_check(
		absf(flat_dist.call() - (ChaseCamera.TURBO_BASE + ChaseCamera.boost_pullback())) < 0.01,
		"con turbo se aleja a la distancia de siempre (%.2f m)" % flat_dist.call()
	)
	chase._boost = 0.0
	r.speed = speed_saved

	# Reiniciar: la escena nueva entra antes de que se borre la vieja, y todo
	# (surfista, olas, cámara) tiene que quedarse con el agua de la nueva.
	sb.restart()
	await _wait(0.5)
	var fresh: Node = root.get_child(root.get_child_count() - 1)
	var fresh_water := fresh.get_node("Water") as Water
	var fresh_rider := (fresh.get_node("Session") as Sandbox).racers[0]
	_check(
		fresh != m and is_instance_valid(fresh_rider.water) and fresh_rider.water == fresh_water,
		"al reiniciar, el surfista sigue el agua de la partida nueva (no la vieja)"
	)
	_check(
		absf(fresh_rider.position.y - fresh_water.height_at(fresh_rider.position.x, fresh_rider.position.z)) < 0.01,
		"y flota justo sobre las olas que se ven"
	)
	var fresh_cam := (fresh.get_node("Views") as SplitScreen).cameras[0]
	_check(fresh_cam._water == fresh_water and (fresh.get_node("WaveManager") as WaveManager)._water == fresh_water,
		"la cámara y las olas grandes también usan el agua nueva")
	m = fresh
	m.queue_free()
	await process_frame
	await process_frame
	for c in root.get_children():
		if c is CharacterSelect:
			c.queue_free()
	await process_frame
	GameSettings.weather = saved_weather
	GameSettings.player_count = saved_players
