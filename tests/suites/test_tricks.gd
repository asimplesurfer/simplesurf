extends "res://tests/test_base.gd"
## Modo trucos: isla en el medio, sin nitro, puntos por trucos, reloj para
## abajo, récords y menú.


func run() -> void:
	print("Modo trucos:")
	# No pisar los récords de quien juega.
	var saved := ""
	if FileAccess.file_exists(TrickAttack.SAVE_PATH):
		saved = FileAccess.get_file_as_string(TrickAttack.SAVE_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TrickAttack.SAVE_PATH))
	var saved_time := GameSettings.trick_time
	var saved_map := GameSettings.trick_map
	_set_action(&"p1_down", false)
	await process_frame

	_test_rules()
	await _test_match()
	await _test_exotic()
	await _test_combos()
	await _test_overtime()
	await _test_launches()
	await _test_waves_and_lip()
	await _test_lip_near_island()
	await _test_tube()
	await _test_tube_grace()
	await _test_record()
	await _test_menu()

	GameSettings.trick_time = saved_time
	GameSettings.trick_map = saved_map
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TrickAttack.SAVE_PATH))
	if saved != "":
		var f := FileAccess.open(TrickAttack.SAVE_PATH, FileAccess.WRITE)
		f.store_string(saved)


func _test_rules() -> void:
	_check(GameSettings.TRICK_TIMES[1] == 120, "por defecto la partida dura 2 minutos")
	GameSettings.trick_time = 1
	var config := RaceConfig.tricks()
	_check(config.mode == RaceConfig.Mode.TRICKS and config.trick_seconds == 120, "la configuración es del modo trucos, con el tiempo elegido")
	_check(config.slots.size() == 1 and config.slots[0].kind == RacerSlot.Kind.HUMAN, "por ahora, J1 solo (sin bots)")
	# Más combo vale más que proporcional.
	var p1 := TrickAttack.points_for(1, true)
	var p2 := TrickAttack.points_for(2, true)
	var p5 := TrickAttack.points_for(5, true)
	_check(p1 == 100 and p2 == 300 and p5 == 1500, "puntos: ×1 = 100, ×2 = 300, ×5 = 1500 (%d, %d, %d)" % [p1, p2, p5])
	_check(p2 > 2 * p1 and p5 > 5 * p1, "un combo vale más que los trucos sueltos")
	_check(TrickAttack.points_for(3, false) < TrickAttack.points_for(3, true), "caer justo da menos puntos que caer limpio")
	_check(TrickAttack.points_for(0, true) == 0, "sin trucos, sin puntos")
	_check(TrickAttack.format_score(12400) == "12.400" and TrickAttack.format_score(950) == "950", "puntos con separador de miles")
	_check(TrickAttack.format_clock(120.0) == "2:00" and TrickAttack.format_clock(65.3) == "1:06" and TrickAttack.format_clock(0.0) == "0:00",
		"el reloj en minutos y segundos")
	# El bonus de un truco exótico depende de cómo fue: lo juntado y lo que duró.
	var lip_rate := ExoticTrick.points_per_sec(ExoticTrick.Kind.LIP)
	var b3 := ExoticTrick.bonus_for(ExoticTrick.Kind.LIP, lip_rate * 3.0, 3.0)
	var b12 := ExoticTrick.bonus_for(ExoticTrick.Kind.LIP, lip_rate * 12.0, 12.0)
	_check(b3 > 0 and b12 > b3 * 6, "completar un borde de 12 s da mucho más bonus que uno de 3 s (%d contra %d)" % [b12, b3])
	_check(ExoticTrick.bonus_for(ExoticTrick.Kind.TUBE, 0.0, 0.0) == 0, "sin juntar nada, no hay bonus")
	_check(ExoticTrick.bonus_for(ExoticTrick.Kind.LIP, 1000.0, 6.0, 0.5) < ExoticTrick.bonus_for(ExoticTrick.Kind.LIP, 1000.0, 6.0),
		"salir antes (saltando del borde) da menos bonus que llegar al final")
	# Combos: cada truco encadenado sube el multiplicador; variar suma más.
	var c := TrickCombo.new()
	_check(not c.active() and c.mult == 1.0, "sin trucos no hay combo")
	c.add(TrickCombo.AIR)
	_check(c.active() and not c.chained() and c.mult == 1.0, "el primer truco todavía no multiplica")
	c.add(&"lip")
	_check(c.chained() and c.mult == 2.0, "otro truco distinto atrás: ×2")
	c.add(TrickCombo.AIR)
	_check(c.mult == 3.0, "y otro distinto: ×3")
	c.add(TrickCombo.AIR)
	_check(c.mult == 3.5, "repetir el mismo suma menos (×3,5)")
	_check(TrickCombo.mult_text(3.0) == "×3" and TrickCombo.mult_text(3.5) == "×3,5", "el multiplicador se muestra ×3 o ×3,5")
	_check(c.chain_text() == "Aire + Borde + Aire + Aire", "la cadena se muestra con los nombres (%s)" % c.chain_text())
	for k in 40:
		c.add(&"lip" if k % 2 == 0 else TrickCombo.AIR)
	_check(c.mult == TrickCombo.MAX_MULT, "el multiplicador tiene tope (×%d)" % int(TrickCombo.MAX_MULT))
	# COMBO MAXIMO: trucos en el aire y todos los exóticos de siempre,
	# completados (los que haya: se agregan en ExoticTrick.CORE).
	var need := ExoticTrick.core_links()
	_check(need.size() == ExoticTrick.CORE.size() and need.has(&"lip") and need.has(&"tube"), "el COMBO MAXIMO pide todos los exóticos de siempre (%s)" % str(need))
	var mx := TrickCombo.new()
	mx.add(TrickCombo.AIR)
	mx.complete(TrickCombo.AIR)
	var early := false
	for k in need:
		if mx.maximo_ready():
			early = true
		mx.add(k)
		if mx.maximo_ready():
			early = true
		mx.complete(k)
	_check(not early and mx.maximo_ready(), "recién con todos completados (empezar uno no alcanza)")
	var no_air := TrickCombo.new()
	for k in need:
		no_air.add(k)
		no_air.complete(k)
	_check(not no_air.maximo_ready() and no_air.missing_for_maximo() == ["Aire"], "sin trucos en el aire no es COMBO MAXIMO (falta: %s)" % str(no_air.missing_for_maximo()))
	mx.maximo = true
	_check(not mx.maximo_ready(), "se cobra una sola vez por combo")
	# Récords: los mejores 3, por mapa y duración.
	_check(TrickAttack.save_score("isla", 120, 500) == 0, "el primer puntaje es récord")
	_check(TrickAttack.save_score("isla", 120, 900) == 0, "uno mejor pasa a ser el récord")
	_check(TrickAttack.save_score("isla", 120, 700) == 1, "uno intermedio queda 2º")
	_check(TrickAttack.save_score("isla", 120, 100) == -1, "con 3 mejores, uno peor no entra")
	_check(TrickAttack.top_scores("isla", 120) == [900, 700, 500], "los mejores quedan ordenados")
	_check(TrickAttack.top_scores("isla", 60).is_empty(), "cada duración tiene sus propios récords")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TrickAttack.SAVE_PATH))


func _test_match() -> void:
	var config := RaceConfig.tricks()
	config.trick_seconds = 6
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var world := m.get_node("World") as TrickWorld
	_check(session != null and world != null, "abre la escena del modo trucos")
	_check(get_nodes_in_group("island").size() == 1 and world.island_radius > 20.0, "hay una isla en el medio")
	_check(world.covers(0.0, 0.0) and not world.covers(world.island_radius + 10.0, 0.0), "la isla está en el centro y alrededor es mar")
	var r := session.racers[0]
	_rider = r
	_water = m.get_node("Water") as Water
	_check(session.racers.size() == 1 and r.is_human, "J1 solo")
	_check(not world.covers(r.position.x, r.position.z), "arranca en el agua")
	_check(not r.free_ride, "avanza solo, como en una carrera")
	# La salida: desde la playa de la isla, acostado en la tabla, mirando al mar.
	var from_shore := Vector2(r.position.x, r.position.z).length() - world.island_radius
	_check(from_shore > 0.0 and from_shore < 15.0, "sale desde la orilla de la isla (a %.1f m)" % from_shore)
	var outward := Vector2(r.position.x, r.position.z).normalized()
	_check(Vector2(r.forward().x, r.forward().z).dot(outward) > 0.95, "mirando hacia afuera, con la isla detrás")
	_check(r.state_machine.current_name == &"paddling" and r.recovery_stage == Rider.RecoveryStage.PRONE, "acostado sobre la tabla (%s)" % r.state_machine.current_name)
	_check(world.island_radius >= 80.0, "la isla es grande (%.0f m de radio)" % world.island_radius)
	var crowd := 0
	for node in get_nodes_in_group("trick_crowd"):
		crowd += (node as MultiMeshInstance3D).multimesh.instance_count
	_check(crowd >= 400, "con mucho público (%d personas)" % crowd)
	var hud := (m.get_node("Views") as SplitScreen).huds[0]
	_check(hud._tricks_box.visible and not hud._nitro_box.visible, "el HUD muestra reloj y puntos, sin nitro")
	_check(hud._wave_map.visible, "abajo a la izquierda, el minimapa de las olas")
	var vp: Vector2 = hud._wave_map.get_viewport_rect().size
	var map_rect: Rect2 = hud._wave_map.get_global_rect()
	_check(map_rect.position.x < vp.x * 0.25 and map_rect.end.y > vp.y * 0.75, "el minimapa está abajo a la izquierda (%s)" % str(map_rect))
	# Gira con la cámara: lo de adelante, arriba; lo de la derecha, a la derecha.
	var ahead := WaveMinimap.map_offset(Vector2(0.0, -10.0), Vector2.ZERO, Vector2(0.0, -1.0))
	var right := WaveMinimap.map_offset(Vector2(10.0, 0.0), Vector2.ZERO, Vector2(0.0, -1.0))
	var turned := WaveMinimap.map_offset(Vector2(10.0, 0.0), Vector2.ZERO, Vector2(1.0, 0.0))
	_check(ahead.is_equal_approx(Vector2(0.0, -10.0)) and right.is_equal_approx(Vector2(10.0, 0.0)) and turned.is_equal_approx(Vector2(0.0, -10.0)),
		"el minimapa gira con la cámara: adelante queda arriba (%s, %s, %s)" % [ahead, right, turned])

	# Cuenta regresiva: quieto y el reloj no corre.
	_check(session.state == TrickAttack.State.COUNTDOWN and r.controls_locked, "arranca con cuenta regresiva")
	await _wait(0.5)
	_check(hud._countdown_label.visible and hud._countdown_label.text == "3", "se ve la cuenta regresiva (%s)" % hud._countdown_label.text)
	await _wait(0.5)
	_check(is_equal_approx(session.time_left, 6.0), "durante la cuenta el reloj no corre")
	await _wait(1.5)
	var out_now := Vector2(r.position.x, r.position.z).length() - world.island_radius
	_check(r.speed > 1.0 and out_now > from_shore + 1.0 and r.recovery_stage == Rider.RecoveryStage.PRONE,
		"durante la cuenta va remando hacia afuera, acostado (%.1f m/s)" % r.speed)
	var cam0 := (m.get_node("Views") as SplitScreen).cameras[0]
	var cam_out := Vector2(cam0.global_position.x, cam0.global_position.z).length() - Vector2(r.position.x, r.position.z).length()
	_check(r.intro_view > 0.0 and r.intro_view < 1.0, "mientras, la cámara va girando desde adelante hasta quedar detrás")
	await _wait(0.8)
	_check(session.state == TrickAttack.State.PLAYING and not r.controls_locked, "después de la cuenta se juega")
	await _wait(1.0)
	_check(r.state_machine.current_name == &"riding" and r.recovery_stage == Rider.RecoveryStage.STANDING, "con el ya, se para en la tabla (%s)" % r.state_machine.current_name)
	_check(r.intro_view == 0.0, "y la cámara queda detrás, como siempre")
	_check(session.time_left < 5.5 and session.time_left > 4.0, "el reloj cuenta para abajo (%.1f)" % session.time_left)
	_check(hud._clock_label.text == TrickAttack.format_clock(session.time_left), "el HUD muestra el reloj")

	# Sin nitro: los trucos no cargan y el turbo no sale.
	r.add_nitro(0.6)
	_check(r.nitro == 0.0, "los trucos no cargan nitro")
	await _press(&"p1_b")
	_check(not r.turbo_active and r.turbo_time <= 0.0, "no hay turbo")
	# La motivación sí.
	r.trigger_motivation()
	_check(r.motivation_timer > 0.0, "la motivación sigue (derrapar y tirar al de atrás)")

	# Puntos: limpio todo, justo la mitad, caerse nada.
	r.last_landing_clean = true
	r.motivation_timer = 0.0
	r.trick_landed.emit(3)
	_check(session.score_of(r) == 600, "un ×3 limpio suma 600 (%d)" % session.score_of(r))
	_check(r.motivation_timer > 0.0, "completar un truco da motivación")
	# (Sin encadenar: el combo se prueba aparte.)
	session._end_combo(r)
	r.last_landing_clean = false
	r.trick_landed.emit(2)
	_check(session.score_of(r) == 750, "un ×2 justo suma la mitad (%d)" % session.score_of(r))
	r.trick_failed.emit()
	_check(session.score_of(r) == 750, "caerse no suma")
	await process_frame
	_check(hud._score_label.text == "750 pts", "el HUD muestra los puntos (%s)" % hud._score_label.text)

	# La isla se choca: subirse a la arena tira al surfista afuera, en el agua.
	_teleport(Vector3(world.island_radius - 0.5, r.position.y, 0.0))
	await _wait(0.1)
	_check(r.is_fallen() and not world.covers(r.position.x, r.position.z), "subirse a la isla lo tira al agua, afuera")

	# Se termina el tiempo: quietos, resultados y récord.
	await _wait(session.time_left + 0.3)
	_check(session.state == TrickAttack.State.FINISHED and r.controls_locked, "al terminar el tiempo se frena todo")
	_check(session.time_left == 0.0 and hud._clock_label.text == "0:00", "el reloj queda en 0:00")
	var results := m.get_node("Results") as TrickResults
	_check(results._panel.visible, "aparecen los resultados")
	_check(results._list.text.contains("750"), "con el puntaje")
	_check(TrickAttack.top_scores("isla", 6) == [750], "se guarda el récord del mapa con ese tiempo")
	r.last_landing_clean = true
	r.trick_landed.emit(5)
	_check(session.score_of(r) == 750, "después del tiempo no suma más")
	m.queue_free()
	await process_frame


## Olas de tamaños mezclados alrededor (no hacia el surfista), sin techo en
## los saltos (y la cámara lo sigue) y la ola de borde.
func _test_waves_and_lip() -> void:
	# Tamaños: chicas 4-5 m (ya más altas que las de antes), medianas 6-8, gigantes 10-13.
	_check(WaveManager.trick_amplitude(0.1, 0.0) >= 4.0 and WaveManager.trick_amplitude(0.1, 1.0) <= 5.0, "olas chicas de 4 a 5 m")
	_check(WaveManager.trick_amplitude(0.7, 0.5) >= 6.0 and WaveManager.trick_amplitude(0.7, 0.5) <= 8.0, "olas medianas de 6 a 8 m")
	_check(WaveManager.trick_amplitude(0.95, 1.0) >= 12.0, "olas gigantes de hasta 13 m")
	var config := RaceConfig.tricks()
	config.trick_seconds = 300
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	var water := m.get_node("Water") as Water
	_water = water
	var r := session.racers[0]
	_rider = r
	session._lip_timer = 1e9
	_go(session)
	_check(waves.trick_mode and is_equal_approx(waves.amplitude_scale, 1.0), "las olas son las del modo trucos")
	# Que salgan varias y mirar tamaños y direcciones.
	await _wait(12.0)
	var away := false
	for sw in water.swells:
		var to_rider := Vector2(r.position.x, r.position.z) - sw.center
		if sw.direction.dot(to_rider.normalized()) < 0.0:
			away = true
	_check(water.swells.size() >= 3, "salen varias olas a la vez (%d)" % water.swells.size())
	# Los tamaños se sortean: además de las que hay, se arman varias más (sin
	# agregarlas) para no depender de la suerte.
	var tiers := {}
	for sw in water.swells:
		tiers[0 if sw.max_amplitude < 5.5 else (1 if sw.max_amplitude < 9.0 else 2)] = true
	var near_extra := 0
	for k in 40:
		var extra := waves._make_trick_swell()
		if extra:
			tiers[0 if extra.max_amplitude < 5.5 else (1 if extra.max_amplitude < 9.0 else 2)] = true
			if extra.center.distance_to(Vector2(r.position.x, r.position.z)) < WaveManager.TRICK_SPAWN_DISTANCE.y + 40.0:
				near_extra += 1
			# (Las direcciones también se sortean: con estas no depende de la suerte.)
			var to_r := Vector2(r.position.x, r.position.z) - extra.center
			if extra.direction.dot(to_r.normalized()) < 0.0:
				away = true
	_check(tiers.size() >= 2, "salen de distintos tamaños mezclados (%s)" % str(tiers.keys()))
	var smallest := 99.0
	for sw in water.swells:
		smallest = minf(smallest, sw.max_amplitude)
	_check(smallest >= 4.0, "ni las más chicas bajan de 4 m (%.1f)" % smallest)
	_check(away, "no todas vienen hacia el surfista")
	var near := 0
	for sw in water.swells:
		if sw.center.distance_to(Vector2(r.position.x, r.position.z)) < WaveManager.TRICK_SPAWN_DISTANCE.y + 40.0:
			near += 1
	# Las que ya estaban se pudieron alejar (o él de ellas) en estos 12 s: se
	# cuentan también las que se acaban de armar, que nacen alrededor de donde
	# está ahora (así no depende de la suerte).
	near += near_extra
	_check(near >= 2, "las olas aparecen cerca del surfista (%d cerca)" % near)
	_check(not r.air_ceiling, "sin techo invisible en los saltos")

	# Lo que se siente es lo que se ve: con una ola de 12 m rompiendo (el labio
	# corre la cresta muchos metros hacia adelante), la altura de la física es
	# la del agua dibujada.
	var big := Swell.new()
	big.match_drawn = true
	big.center = Vector2(r.position.x + 300.0, r.position.z)
	big.direction = Vector2.RIGHT
	big.max_amplitude = 12.0
	big.width = 12.0 * 1.8
	big.half_length = 40.0
	big.lifetime = 100.0
	big.age = 50.0
	big.update(0.0)
	# La superficie dibujada de arriba: cada punto de la loma corrido hacia
	# adelante (como en el shader), y en cada franja de 0,5 m lo más alto.
	var top_h := {}
	for k in 3000:
		var u0 := -big.width * 4.0 + k * big.width * 8.0 / 3000.0
		var n := exp(-pow(u0 / big.width, 2.0))
		var x := u0 + big.lean() * n * n * n
		var bin := int(floor(x / 0.5))
		if big.amplitude * n > float((top_h.get(bin, [0.0, -1.0]) as Array)[1]):
			top_h[bin] = [x, big.amplitude * n]
	var worst := 0.0
	var worst_plain := 0.0
	for bin in top_h:
		var pick: Array = top_h[bin]
		var at: Vector2 = big.center + big.direction * float(pick[0])
		worst = maxf(worst, absf(big.height_at(at) - float(pick[1])))
		big.match_drawn = false
		worst_plain = maxf(worst_plain, absf(big.height_at(at) - float(pick[1])))
		big.match_drawn = true
	_check(worst < 0.25, "la ola que se siente es la que se ve (diferencia: %.2f m; sin esto: %.1f m)" % [worst, worst_plain])
	# (Si justo no hay lugar libre no sale ninguna: se prueba varias veces.)
	var sample: Swell = null
	for k in 40:
		sample = waves._make_trick_swell()
		if sample:
			break
	_check(sample != null and sample.match_drawn, "todas las olas del modo trucos son así")

	# Sin techo: un salto muy fuerte sube mucho más que el techo de carrera, y
	# la cámara lo sigue siempre.
	water.clear_swells()
	waves.enabled = false
	await _wait(0.5)
	r.vertical_speed = 26.0
	r.grounded = false
	r.state_machine.transition_to(&"airborne")
	var cam := (m.get_node("Views") as SplitScreen).cameras[0]
	var top := 0.0
	var always_seen := true
	for i in 200:
		await process_frame
		top = maxf(top, r.position.y - water.height_at(r.position.x, r.position.z))
		if not cam.is_position_in_frustum(r.global_position + Vector3.UP * 0.8):
			always_seen = false
		if r.grounded:
			break
	# Sin freno, la altura es la de la parábola (v² / 2g): con techo no pasaría
	# de air_max_height.
	var free_top := 26.0 * 26.0 / (2.0 * r.stats.gravity)
	_check(top > free_top * 0.85 and top > r.stats.air_max_height * 2.0, "sube sin techo (%.0f m; sin freno: %.0f)" % [top, free_top])
	_check(always_seen, "la cámara lo tiene en cuadro todo el salto")
	_rider = r
	await _wait_until_state(&"riding", 6.0)

	# Toda ola alta (de LIP_MIN_HEIGHT m o más) se engancha si se llega a su
	# cresta desde atrás; las chicas no (esas lanzan).
	var vis := r.get_node("Visual") as RiderVisual
	var hud := (m.get_node("Views") as SplitScreen).huds[0]
	var audio := root.get_node_or_null("AudioManager")
	var lip_rate := ExoticTrick.points_per_sec(ExoticTrick.Kind.LIP)
	var tall := _tall_wave(r, 8.0)
	await _wait(0.2)
	# De frente contra la ola (subiendo la cara para saltar): no engancha.
	_place_on(tall, 3.0, 0.0)
	r.heading = atan2(tall.direction.x, tall.direction.y)
	_check(not session.try_catch_lip(r, tall), "de frente no engancha (ahí se salta)")
	# De costado por la cara, tocando la espuma de arriba: engancha.
	_place_on(tall, 3.0, 0.0)
	var along_dir := Vector2(-tall.direction.y, tall.direction.x)
	r.heading = atan2(-along_dir.x, -along_dir.y)
	_check(session.try_catch_lip(r, tall), "de costado por la cara, tocando la espuma, engancha")
	await _wait(0.2)
	r.state_machine.transition_to(&"riding")
	r.lip_wave = null
	tall = _tall_wave(r, 8.0)
	await _wait(0.2)
	var limit := tall.half_length - tall.edge - 2.0
	# Que no pase sin querer: cruzando la ola desde atrás no engancha (lo lanza
	# por arriba, como siempre), ni andando por la cresta más abajo.
	_place_on(tall, -1.0, -(limit - 3.0))
	_check(not session.try_catch_lip(r, tall), "cruzando la ola desde atrás no engancha (%s)" % session.lip_check(r, tall))
	_place_along(tall, -tall.width * 0.6, -(limit - 3.0), 1.0)
	_check(not session.try_catch_lip(r, tall), "andando a lo largo pero más abajo de la cresta, tampoco (%s)" % session.lip_check(r, tall))
	# Acostado (recién sale, o subiéndose a la tabla) tampoco.
	_place_along(tall, -1.0, -(limit - 3.0), 1.0)
	r.set_recovery_stage(Rider.RecoveryStage.PRONE)
	_check(not session.try_catch_lip(r, tall), "acostado no engancha")
	r.set_recovery_stage(Rider.RecoveryStage.STANDING)
	# Cayendo de un salto justo sobre la cresta engancha venga como venga, y los
	# trucos del salto cuentan: el borde sigue el combo.
	session._end_combo(r)
	var air_before := session.score_of(r)
	_place_on(tall, -1.0, 0.0)
	r.state_machine.transition_to(&"airborne")
	r.position.y += 1.0
	r.grounded = false
	r.can_trick = true
	r.vertical_speed = -4.0
	r.trick_scored = 2
	r.trick_units_done = 2
	_check(session.try_catch_lip(r, tall), "cayendo de un salto sobre la cresta, engancha (%s)" % session.lip_check(r, tall))
	_check(session.score_of(r) - air_before == TrickAttack.points_for(2, true), "y los trucos del salto cuentan (%d)" % (session.score_of(r) - air_before))
	_check(session.combo_of(r).links == [TrickCombo.AIR, &"lip"] and session.combo_of(r).mult == 2.0, "el borde sigue el combo del salto: ×2 (%s)" % str(session.combo_of(r).links))
	await _wait(1.0)
	var piled2 := session.score_of(r) - air_before - TrickAttack.points_for(2, true)
	_check(piled2 > lip_rate * 1.7 and piled2 < lip_rate * 2.3, "y da más puntos por venir de otro truco (%d en 1 s, el doble)" % piled2)
	# Saltar (A) saca del minijuego: sale por el aire, listo para trucos, con
	# un bonus menor que el de llegar al final, y el combo sigue.
	var bonus_now := session.exotic_bonus_now(r)
	var before_jump := session.score_of(r)
	await _press(&"p1_a")
	_check(not r.on_lip() and r.state_machine.current_name == &"airborne" and r.can_trick and r.vertical_speed > 3.0, "saltando (A) sale del borde por el aire (%s)" % r.state_machine.current_name)
	var jump_bonus := session.score_of(r) - before_jump
	_check(jump_bonus > 0 and jump_bonus < bonus_now * 2 * 0.8, "con un bonus menor que el de completarlo (%d; completo: %d)" % [jump_bonus, bonus_now * 2])
	_check(session.combo_of(r).active() and session.combo_of(r).mult == 2.0, "y el combo sigue")
	_check(tall.lip_used and not tall.keep, "esa ola ya no engancha de nuevo")
	r.last_landing_clean = true
	r.trick_landed.emit(1)
	_check(session.combo_of(r).mult == 3.0 and session.combo_of(r).chain_text() == "Aire + Borde + Aire", "con trucos al salir del borde: ×3 (%s)" % session.combo_of(r).chain_text())
	await _wait_until_state(&"riding", 6.0)
	session._end_combo(r)
	# Andando a lo largo de la cresta, arriba de todo: lo engancha sola.
	tall = _tall_wave(r, 8.0)
	await _wait(0.2)
	limit = tall.half_length - tall.edge - 2.0
	_place_along(tall, -1.0, -(limit - 3.0), 1.0)
	await _wait(0.1)
	_check(r.on_lip() and r.state_machine.current_name == &"lip", "andando a lo largo de la cresta, arriba de todo, lo engancha sola")
	var expected := r.lip_time_left
	_check(expected > 8.0, "dura lo que le queda de cresta por recorrer (%.1f s)" % expected)
	var start_w := tall.local_coords(Vector2(r.position.x, r.position.z)).y
	await _wait(1.0)
	_check(r.position.y > 6.0, "va arriba, en el borde (%.1f m)" % r.position.y)
	_check(absf(tall.local_coords(Vector2(r.position.x, r.position.z)).y - start_w) > 8.0, "lo lleva a lo largo de la cresta")
	_check(r.drift_side != 0, "con la tabla de costado, raspando")
	_check(vis._body.anim == &"lip", "con la pose del borde (%s)" % vis._body.anim)
	_check(absf(vis._drift_yaw) > 0.3, "la tabla va en diagonal (%.2f rad)" % vis._drift_yaw)
	var fwd := r.forward()
	var along := Vector2(fwd.x, fwd.z).dot(Vector2(-tall.direction.y, tall.direction.x))
	_check(absf(along) > 0.99, "mira derecho a lo largo de la cresta")
	_check(hud._lip_meter.visible, "el HUD muestra la barra de equilibrio")
	# Mantiene el equilibrio con el stick hasta el final de la cresta. A mitad
	# de camino la cámara está dando la vuelta y la música subió.
	var before := session.score_of(r)
	var clock := session.time_left + 1.1
	var t := 0.0
	var cam_around := false
	var music_up := false
	while r.on_lip() and t < 20.0:
		var b := r.lip_balance
		_set_action(&"p1_left", b > 0.05)
		_set_action(&"p1_right", b < -0.05)
		await get_tree().physics_frame
		t = clock - session.time_left
		if r.lip_progress > 0.4 and r.lip_progress < 0.6:
			var cd := r.global_position - cam.global_position
			if Vector2(cd.x, cd.z).normalized().dot(Vector2(r.forward().x, r.forward().z)) < 0.0:
				cam_around = true
			if audio and float(audio.get("target_db")) > -4.0:
				music_up = true
	_set_action(&"p1_left", false)
	_set_action(&"p1_right", false)
	_check(absf(t - expected) < 0.6, "termina al llegar a la punta de la cresta (%.1f s; esperado %.1f)" % [t, expected])
	_check(not r.is_fallen(), "aguantando el equilibrio no se cae")
	_check(cam_around, "mientras tanto la cámara da la vuelta alrededor")
	_check(music_up, "y la música sube")
	var gained := session.score_of(r) - before
	var piled_all := lip_rate * t
	_check(gained >= piled_all * 2.2 and gained >= 3500, "puntos por recorrerla y un bonus acorde a lo que duró (%d; recorriéndola juntó %d)" % [gained, piled_all])
	_check(r.motivation_timer > 0.0 and not r.grounded, "al completarla sale disparado, con motivación")
	await _wait(0.3)
	var cd2 := r.global_position - cam.global_position
	_check(Vector2(cd2.x, cd2.z).normalized().dot(Vector2(r.forward().x, r.forward().z)) > 0.8, "al soltarlo, la cámara ya volvió detrás")

	# Todas las olas enganchan: también una chica.
	await _wait_until_state(&"riding", 8.0)
	var small_w := _tall_wave(r, 4.5)
	await _wait(0.2)
	_place_along(small_w, -0.5, 0.0, 1.0)
	_check(session.try_catch_lip(r, small_w), "una ola chica también engancha (%s)" % session.lip_check(r, small_w))
	await _wait(0.2)
	r.state_machine.transition_to(&"riding")
	r.lip_wave = null

	# Otra alta: sin tocar el stick se cae, pero se queda con lo que hizo.
	await _wait_until_state(&"riding", 8.0)
	await _wait(1.0)
	var other := _tall_wave(r, 9.0)
	await _wait(0.2)
	# Engancha con el stick apretado (venía doblando): el primer segundo no se
	# cae (período de gracia).
	session._end_combo(r)
	_set_action(&"p1_left", true)
	_place_along(other, -1.0, -(other.half_length - other.edge - 5.0), 1.0)
	r.reset_steer()
	await _wait(0.1)
	_check(r.on_lip(), "engancha otra (%s)" % session.lip_check(r, other))
	before = session.score_of(r)
	var grace_worst := 0.0
	var t_grace := 0.0
	while t_grace < ExoticGrace.TIME - 0.15 and r.on_lip():
		await get_tree().physics_frame
		t_grace += 1.0 / 60.0
		grace_worst = maxf(grace_worst, absf(r.lip_balance))
	_check(r.on_lip() and grace_worst <= ExoticGrace.LIMIT + 0.001,
		"con el stick apretado desde antes, el primer segundo no se cae (equilibrio hasta %.2f)" % grace_worst)
	_set_action(&"p1_left", false)
	var t_fall := t_grace + 0.1
	while not r.is_fallen() and t_fall < 12.0:
		await get_tree().physics_frame
		t_fall += 1.0 / 60.0
	_check(r.is_fallen(), "sin corregir con el stick pierde el equilibrio y se cae")
	var kept_lip := session.score_of(r) - before
	_check(kept_lip > 0 and kept_lip <= lip_rate * t_fall + 5.0, "se queda con los puntos que hizo, sin bonus (%d en %.1f s)" % [kept_lip, t_fall])
	_check(not session.combo_of(r).active(), "y al caerse se corta el combo")
	_check(not other.keep and other.lip_used, "cada ola se usa una sola vez")

	# La ola de borde especial (apagada por ahora: LIP_SPECIAL_WAVES) sigue
	# andando: rocío en la cresta y flecha en pantalla.
	await _wait_until_state(&"riding", 8.0)
	var nl := waves.spawn_lip_wave(Vector2(r.position.x, r.position.z))
	_check(nl != null and nl.lip and nl.half_length > 60.0, "la ola de borde especial: larga")
	session.lip_wave = nl
	var spray := session.add_lip_spray(nl) if nl else null
	await _wait(3.5)
	if spray and nl:
		var on_top := nl.local_coords(Vector2(spray.global_position.x, spray.global_position.z))
		_check(spray._particles.emitting and absf(on_top.y) < 1.0 and spray.global_position.y > nl.amplitude * 0.8,
			"con rocío que sale de la cresta, de punta a punta")
		var from_wave := r.global_position - Vector3(nl.center.x, 0.0, nl.center.y)
		r.heading = atan2(-from_wave.x, -from_wave.z)
		await _wait(1.0)
		_check(hud._lip_pointer.visible, "si no se la ve, una flecha apunta hacia ella")
	m.queue_free()
	await process_frame


## Trucos exóticos (el borde, el tubo): la misma lógica para todos.
func _test_exotic() -> void:
	var config := RaceConfig.tricks()
	config.trick_seconds = 300
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var r := session.racers[0]
	session._lip_timer = 1e9
	_go(session)
	var audio := root.get_node_or_null("AudioManager")
	for kind in [ExoticTrick.Kind.LIP, ExoticTrick.Kind.TUBE]:
		var nm := ExoticTrick.display_name(kind)
		session._end_combo(r)
		r.motivation_timer = 0.0
		var before := session.score_of(r)
		r.start_exotic(kind)
		r.update_exotic(0.8)
		await _wait(1.0)
		var piled := session.score_of(r) - before
		_check(absf(piled - ExoticTrick.points_per_sec(kind)) < ExoticTrick.points_per_sec(kind) * 0.1,
			"%s: junta puntos mientras se hace (%d en 1 s)" % [nm, piled])
		if audio:
			_check(float(audio.get("target_db")) > -4.0, "%s: la música sube" % nm)
		var expect_bonus := ExoticTrick.bonus_for(kind, ExoticTrick.points_per_sec(kind), 1.0)
		_check(absi(session.exotic_bonus_now(r) - expect_bonus) <= expect_bonus * 0.1, "%s: el bonus va creciendo con lo juntado (%d)" % [nm, session.exotic_bonus_now(r)])
		r.finish_exotic(true)
		var got_bonus := session.score_of(r) - before - piled
		_check(got_bonus > 0 and absi(got_bonus - expect_bonus) <= expect_bonus * 0.1, "%s: al terminarlo, el bonus según lo juntado (%d)" % [nm, got_bonus])
		_check(r.motivation_timer > 0.0, "%s: al salir, motivación" % nm)
		# Cayéndose: se queda con lo juntado, sin bonus ni motivación.
		session._end_combo(r)
		r.motivation_timer = 0.0
		before = session.score_of(r)
		r.start_exotic(kind)
		await _wait(0.5)
		r.finish_exotic(false)
		session._end_combo(r)
		r.motivation_timer = 0.0
		var kept := session.score_of(r) - before
		_check(kept > 0 and kept <= ExoticTrick.points_per_sec(kind) * 0.6, "%s: al caerse se queda con lo juntado, sin bonus (%d)" % [nm, kept])
		_check(r.motivation_timer == 0.0 and r.exotic == ExoticTrick.Kind.NONE, "%s: sin motivación" % nm)
	m.queue_free()
	await process_frame


## Las olas lanzan según su tamaño (una chica, poco; una gigante, mucho) y
## también pasándolas por arriba desde atrás.
func _test_launches() -> void:
	var config := RaceConfig.tricks()
	config.trick_seconds = 300
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	_water = m.get_node("Water") as Water
	var r := session.racers[0]
	_rider = r
	session._lip_timer = 1e9
	waves.enabled = false
	_go(session)
	_check(r.wave_sized_launch, "en el modo trucos las olas lanzan según su tamaño")
	var small := await _launch_apex(r, 4.5, false)
	var big := await _launch_apex(r, 12.0, false)
	_check(small > 0.5 and small < 4.5, "una ola chica (4,5 m) de frente levanta poco (%.1f m)" % small)
	_check(big > small * 2.0, "una gigante (12 m) levanta mucho más (%.1f m)" % big)
	var back_small := await _launch_apex(r, 4.5, true)
	var back_big := await _launch_apex(r, 12.0, true)
	_check(back_small > 0.8, "pasando una ola chica por arriba desde atrás, sale volando (%.1f m)" % back_small)
	_check(back_big > back_small * 1.8, "desde atrás, la gigante también levanta más (%.1f m)" % back_big)

	# Dos olas que se cruzan: lo que se siente sigue siendo lo que se ve (el
	# dibujo suma los labios de las dos).
	_water.clear_swells()
	var c := Vector2(900.0, -400.0)
	var dirs := [Vector2.RIGHT, Vector2(0.3, 1.0).normalized()]
	for k in 2:
		var cw := Swell.new()
		cw.match_drawn = true
		cw.max_amplitude = 9.0 - k * 2.0
		cw.width = cw.max_amplitude * 1.8
		cw.half_length = 50.0
		cw.lifetime = 100.0
		cw.grow_time = 0.1
		cw.age = 0.1
		cw.direction = dirs[k]
		cw.center = c + Vector2(k * 4.0, -k * 3.0)
		cw.update(0.0)
		_water.add_swell(cw)
	var worst := 0.0
	var worst_plain := 0.0
	var step := _water.grid_step()
	for i in 24:
		for j in 24:
			var gp := c + Vector2((i - 12) * 2.0, (j - 12) * 2.0)
			gp = Vector2((floorf(gp.x / step) + 0.5) * step, (floorf(gp.y / step) + 0.5) * step)
			var v := _water.drawn_vertex(gp)
			var drawn_h := v.y - _water.waves.height_at(gp.x, gp.y, _water.time)
			var here := Vector2(v.x, v.z)
			worst = maxf(worst, absf(_water.swell_height_at(here.x, here.y) - drawn_h))
			var plain := 0.0
			for sw in _water.swells:
				plain += sw.height_at(here)
			worst_plain = maxf(worst_plain, absf(plain - drawn_h))
	_check(worst < 0.3, "con dos olas cruzándose, lo que se siente es lo que se ve (%.2f m; sumando cada una aparte: %.1f m)" % [worst, worst_plain])
	# Chocan: en vez de sumarse en una masa enorme, las dos se disuelven de a
	# poco (no de golpe).
	var crossed: Array = _water.swells.duplicate()
	waves._dissolve_collisions()
	var fading := true
	for sw in crossed:
		if sw.lifetime - sw.age > WaveManager.COLLIDE_FADE + 0.01 or sw.lifetime - sw.age < 1.0:
			fading = false
	_check(crossed.size() == 2 and fading, "al chocar, las dos olas se empiezan a disolver (en unos segundos)")
	var lonely := Swell.new()
	lonely.max_amplitude = 6.0
	lonely.width = 10.0
	lonely.half_length = 30.0
	lonely.lifetime = 100.0
	lonely.age = 1.0
	lonely.center = c + Vector2(400.0, 0.0)
	lonely.update(0.0)
	_check(not WaveManager.crests_touch(crossed[0], lonely), "una ola lejos no cuenta como choque")

	# Concentración: yendo derecho un par de segundos (para cualquier lado, sin
	# ninguna ola adelante), la velocidad sube; girando, se corta.
	_water.clear_swells()
	waves.enabled = false
	var fbase := Vector2(-900.0, 600.0)
	r.position = Vector3(fbase.x, _water.height_at(fbase.x, fbase.y), fbase.y)
	r.set_recovery_stage(Rider.RecoveryStage.STANDING)
	r.state_machine.transition_to(&"riding")
	r.heading = 0.0
	r.speed = r.stats.max_speed
	session._end_combo(r)
	r.motivation_timer = 0.0
	_set_action(&"p1_right", true)
	await _wait(1.5)
	_check(r.focus == 0.0, "girando, sin concentración")
	_set_action(&"p1_right", false)
	_check(_water.swells.is_empty(), "sin ninguna ola cerca")
	await _wait(0.8)
	_check(r.focus == 0.0, "durante el primer segundo, todavía no")
	await _wait(2.0)
	_check(r.focus > 0.2 and r.focus < 0.7 and r.speed > r.stats.max_speed * 1.15, "después sube de a poco (×%.2f)" % (r.speed / r.stats.max_speed))
	var hud := (m.get_node("Views") as SplitScreen).huds[0]
	var cam := (m.get_node("Views") as SplitScreen).cameras[0]
	_check(hud._lines > 0.1, "aparecen las rayas de velocidad")
	_check(cam._boost > 0.1, "la cámara se va alejando")
	_check(hud._focus_label.visible and hud._focus_label.text.begins_with("Concentrado ") and hud._focus_label.text.ends_with("%"),
		"el HUD muestra la concentración con porcentaje (%s)" % hud._focus_label.text)
	# Con tolerancia (antes de ×1,5): girar apenas no la corta.
	var before_f := r.focus
	r.reset_steer()
	_set_action(&"p1_right", true)
	await _wait(0.05)
	_set_action(&"p1_right", false)
	await _wait(0.4)
	_check(r.focus >= before_f, "antes de ×1,5, girar apenas no la corta (%.2f)" % r.focus)
	await _wait(3.0)
	_check(r.focus > 0.95 and r.speed > r.stats.max_speed * 1.85, "llega al doble de velocidad (×%.2f)" % (r.speed / r.stats.max_speed))
	_check(cam._boost > 0.9 and hud._lines > 0.9, "con la cámara y las rayas al máximo")
	# Desde ×1,5, sin tolerancia: girar apenas ya la corta (de a poco).
	_set_action(&"p1_right", true)
	await _wait(0.15)
	_set_action(&"p1_right", false)
	await _wait(0.2)
	_check(r.focus < 1.0 and r.focus > 0.3, "pasado ×1,5, girar aunque sea un poco la corta, de a poco (%.2f)" % r.focus)
	_water.clear_swells()
	_water.clear_swells()
	m.queue_free()
	await process_frame


## Surfea una ola de `amp` metros, de frente (viene hacia él) o desde atrás
## (va para el mismo lado, más lenta). Devuelve cuánto subió desde donde
## despegó (0 si no despegó).
func _launch_apex(r: Rider, amp: float, from_behind: bool) -> float:
	_water.clear_swells()
	var base := Vector2(600.0 + randf() * 50.0, 300.0)
	r.position = Vector3(base.x, _water.height_at(base.x, base.y), base.y)
	r.set_recovery_stage(Rider.RecoveryStage.STANDING)
	r.state_machine.transition_to(&"riding")
	r.heading = 0.0
	r.vertical_speed = 0.0
	r.speed = r.stats.max_speed
	var fwd := Vector2(r.forward().x, r.forward().z)
	var sw := Swell.new()
	sw.match_drawn = true
	sw.max_amplitude = amp
	sw.width = amp * 1.8
	sw.half_length = 40.0
	sw.lifetime = 60.0
	sw.grow_time = 0.1
	sw.age = 0.1
	if from_behind:
		sw.center = base + fwd * (amp * 1.8 * 2.5)
		sw.direction = fwd
		sw.speed = 3.0
	else:
		sw.center = base + fwd * (amp * 1.8 * 3.0 + 10.0)
		sw.direction = -fwd
		sw.speed = 4.0
	sw.update(0.0)
	# Para medir el salto: esta ya se usó para el borde (si no, la engancha).
	sw.lip_used = true
	_water.add_swell(sw)
	var top := 0.0
	var flew := false
	var takeoff := 0.0
	for i in 600:
		var y_before := r.position.y
		await get_tree().physics_frame
		if not r.grounded:
			if not flew:
				takeoff = y_before
			flew = true
			top = maxf(top, r.position.y - takeoff)
		elif flew:
			break
	_water.clear_swells()
	return top


## Las olas gigantes no rompen solas: pasando de costado por debajo del labio,
## la ola rompe en tubo ahí mismo (como un pico, para los dos lados) y arranca
## el minijuego del tubo, que suma muchos puntos.
func _test_tube() -> void:
	var config := RaceConfig.tricks()
	config.trick_seconds = 300
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	_water = m.get_node("Water") as Water
	var r := session.racers[0]
	_rider = r
	session._lip_timer = 1e9
	waves.enabled = false
	_go(session)
	await _wait(0.2)
	_water.clear_swells()
	var mid := _make_swell(Vector2(500.0, 500.0), 5.0)
	mid.age = 5.0
	mid.update(0.0)
	_check(not session.ready_for_tube(mid), "una ola chica no rompe en tubo")
	var medium := _make_swell(Vector2(200.0, 500.0), 7.0)
	medium.age = 5.0
	medium.update(0.0)
	_check(session.ready_for_tube(medium), "una mediana sí (%.0f m)" % medium.max_amplitude)
	_water.swells.erase(medium)
	var giant := _make_swell(Vector2(500.0, -500.0), 11.0)
	giant.half_length = 55.0
	giant.age = 0.5
	giant.update(0.0)
	_check(not session.ready_for_tube(giant), "una gigante que todavía crece, todavía no")
	_check(WaveMinimap.shows(giant) and not WaveMinimap.shows(mid), "el minimapa muestra las que pueden ser tubo (no las chicas)")
	giant.age = 4.0
	giant.update(0.0)
	_check(session.ready_for_tube(giant), "una gigante ya crecida puede romper en tubo")
	# Al formarse, la cara de adelante se retira (baja): el labio sale de la
	# cresta, el agua no sube desde abajo.
	var probe := _make_swell(Vector2(900.0, 900.0), 11.0)
	probe.age = 4.0
	probe.update(0.0)
	probe.peel_w = 10.0
	probe.peel_dir = 1.0
	probe.barrel_len = TrickAttack.BARREL_LEN
	var rises := 0.0
	for du in [3.0, 6.0, 9.0]:
		var prev := INF
		for i in 21:
			probe.curl = maxf(i * 0.05, 0.0001)
			var hs := probe.tube_heights(probe.crest_u() + du, 0.0)
			# La superficie de abajo (la cara o el piso) a esa distancia de la cresta.
			if prev < INF:
				rises = maxf(rises, hs[0] - prev)
			prev = hs[0]
	_check(rises < 0.1, "al formarse el tubo, la cara de adelante solo baja (sube %.2f m)" % rises)
	# Adelante de la rotura, a la altura del que va adentro: abierto (el ojo).
	probe.curl = 1.0
	var line_u := TrickAttack.BarrelState.LINE * probe.max_amplitude
	var eye_ok := true
	for ahead_m in [Swell.BARREL_THROAT - 2.0, Swell.BARREL_THROAT + 2.0, Swell.BARREL_SHOULDER_HOLD]:
		var hs := probe.tube_heights(line_u, probe.peel_w + ahead_m)
		if hs.size() != 1 or hs[0] > probe.max_amplitude * 0.3:
			eye_ok = false
	_check(eye_ok, "adelante de la rotura la ola queda abierta: desde adentro se ve la salida")
	_water.swells.erase(probe)
	# Lejos de la ola: no rompe sola.
	r.position = Vector3(400.0, _water.height_at(400.0, -470.0), -470.0)
	r.controls_locked = true
	await _wait(1.0)
	_check(session.barrel_wave == null and giant.curl == 0.0, "la gigante no rompe sola en tubo")
	# Dónde engancha: por la cara de adelante, abajo, andando a lo largo.
	var perp := Vector2(-giant.direction.y, giant.direction.x)
	var face := func(du: float, w: float) -> Vector2:
		return giant.center + giant.direction * (giant.crest_u() + du) + perp * w
	var put := func(p: Vector2, f: Vector2) -> void:
		r.position = Vector3(p.x, _water.height_at(p.x, p.y), p.y)
		r.heading = atan2(-f.x, -f.y)
		r.rotation.y = r.heading
	r.controls_locked = false
	r.set_recovery_stage(Rider.RecoveryStage.STANDING)
	r.grounded = true
	put.call(face.call(6.0, -20.0), perp)
	_check(session.tube_side(r, giant) == 1.0, "de costado por debajo del labio, engancha (hacia donde va)")
	put.call(face.call(6.0, -20.0), -perp)
	_check(session.tube_side(r, giant) == -1.0, "para el otro lado, rompe para el otro lado")
	put.call(face.call(6.0, -20.0), -giant.direction)
	_check(session.tube_side(r, giant) == 0.0, "de frente contra la ola no (ahí salta)")
	put.call(face.call(0.5, -20.0), perp)
	_check(session.tube_side(r, giant) == 0.0, "arriba, en la cresta, no (eso es la ola de borde)")
	put.call(face.call(-8.0, -20.0), perp)
	_check(session.tube_side(r, giant) == 0.0, "detrás de la ola no")
	put.call(face.call(giant.width * 0.7, -20.0), perp)
	_check(session.tube_side(r, giant) == 0.0, "lejos por delante de la ola no (no está debajo del labio)")
	put.call(face.call(6.0, giant.half_length - 20.0), perp)
	_check(session.tube_side(r, giant) == 0.0, "casi en la punta no (no queda ola para el tubo)")
	# Pasa de costado por debajo del labio: rompe ahí y queda adentro.
	var w0 := -20.0
	put.call(face.call(6.0, w0), perp)
	r.state_machine.transition_to(&"riding")
	var before := session.score_of(r)
	var start_p := r.position
	for i in 10:
		await get_tree().physics_frame
		if r.in_tube():
			break
	_check(session.barrel_wave == giant and giant.curl > 0.0, "pasando de costado por debajo, la gigante rompe en tubo")
	_check(r.in_tube() and r.state_machine.current_name == &"barrel", "y arranca el minijuego del tubo")
	_check(r.exotic == ExoticTrick.Kind.TUBE, "es el truco exótico del tubo")
	_check(giant.peel_dir == 1.0, "rompe hacia donde va el surfista")
	var lead := (giant.peel_from - w0) * giant.peel_dir
	_check(lead > 3.0 and lead < 10.0, "el labio se tira justo delante de él (%.1f m)" % lead)
	_check(r.position.distance_to(start_p) < 2.0, "entra sin saltar de lugar (%.1f m)" % r.position.distance_to(start_p))
	# Rompe como un pico: atrás no se cae de golpe; después, para los dos lados.
	var back0 := giant.barrel_at(giant.peel_from - giant.peel_dir * 30.0)
	_check(back0.y == 0.0, "detrás de donde empezó, la ola no se cae de golpe")
	var c0 := giant.center
	var p0 := giant.peel_w
	var grown0 := giant.grown
	var back_end0 := giant.center - perp * giant.peel_dir * giant.half_length
	var y_jump := 0.0
	var last_y := r.position.y
	var formed_at := -1.0
	# Cuánto dura el tubo armado (desde que lo tapa hasta el tramo final).
	var covered_for := 0.0
	for i in int((TrickAttack.BARREL_START + 0.3) * 60.0):
		_hold_tube_balance(r)
		if r.in_tube() and r.state_machine.current.call("covered"):
			covered_for += 1.0 / 60.0
		await get_tree().physics_frame
		y_jump = maxf(y_jump, absf(r.position.y - last_y))
		last_y = r.position.y
		if formed_at < 0.0 and giant.curl >= 0.9:
			formed_at = i / 60.0
	_check(y_jump < 0.6, "mientras el labio se cierra encima, no salta (%.2f m por cuadro)" % y_jump)
	_check(formed_at > 1.5, "el tubo se forma despacio, no de golpe (%.1f s)" % formed_at)
	_check(r.in_tube(), "mientras se forma sigue adentro (sin caerse)")
	_check(giant.center.distance_to(c0) > 2.0, "la ola sigue avanzando (no se queda quieta)")
	# (Si la ola se alargó, lo que va a lo ancho se corrió la mitad: ver
	# Swell.extend_front.)
	var ran := (giant.peel_w - p0) * giant.peel_dir + (giant.grown - grown0) * 0.5
	_check(ran > 12.0, "el punto de rotura corre por la cresta (%.1f m)" % ran)
	# A lo largo de la cresta: hombro entero adelante, tubo detrás.
	var ahead := giant.barrel_at(giant.peel_w + giant.peel_dir * (Swell.BARREL_THROAT + 4.0))
	var inside_b := giant.barrel_at(giant.peel_w - giant.peel_dir * 8.0)
	var mirror_b := giant.barrel_at(2.0 * giant.peel_from - (giant.peel_w - giant.peel_dir * 8.0))
	_check(ahead.x == 0.0 and ahead.y == 0.0, "adelante de la rotura, el hombro (la ola entera)")
	_check(inside_b.x > 0.95 and inside_b.y == 0.0, "detrás, el tubo abierto")
	_check(mirror_b.x > 0.95 and mirror_b.y == 0.0, "del otro lado del pico, lo mismo (rompe para los dos lados)")
	# El piso de adentro se siente donde se dibuja (con el mar de fondo del
	# punto de la malla que lo forma, que viene de más adelante en la cara).
	var rp := Vector2(r.position.x, r.position.z)
	var ruw := giant.local_coords(rp)
	var u0 := giant.tube_floor_source(ruw.x, ruw.y)
	var dv := _water.drawn_vertex(giant.center + giant.direction * u0 + perp * ruw.y)
	_check(not is_nan(u0) and Vector2(dv.x, dv.z).distance_to(rp) < 0.3 and absf(dv.y - _water.floor_height_at(rp.x, rp.y)) < 0.05,
		"el piso del tubo se siente donde se dibuja (%.2f vs %.2f)" % [dv.y, _water.floor_height_at(rp.x, rp.y)])
	_check(absf(r.position.y - _water.floor_height_at(rp.x, rp.y)) < 0.05, "y el surfista va sobre ese piso (no hundido)")
	# Adentro del tubo hay piso y techo: lo que se siente es lo que se ve.
	var w_in := giant.peel_w - giant.peel_dir * 8.0
	var hs := giant.tube_heights(1.45 * giant.max_amplitude, w_in)
	_check(hs.size() >= 3 and hs[hs.size() - 1] - hs[0] > giant.max_amplitude * 0.5,
		"adentro hay piso y techo (%s)" % str(Array(hs).map(func(v: float) -> float: return snappedf(v, 0.1))))
	# El espacio de adentro es el que se ve: con el equilibrio al máximo hacia
	# la pared, queda pegado a la pared dibujada.
	var st0 := r.state_machine.current
	var w_r := giant.local_coords(Vector2(r.position.x, r.position.z)).y
	var band0 := giant.tube_band(w_r)
	var bal0: float = st0.get("balance")
	st0.set("balance", 1.0)
	var u_wall: float = st0.call("line_u")
	st0.set("balance", -1.0)
	var u_open: float = st0.call("line_u")
	st0.set("balance", bal0)
	var margin := TrickAttack.BarrelState.BODY_MARGIN
	_check(absf(u_wall - (band0.x + margin)) < 0.6 and absf(u_open - (band0.y - margin)) < 0.6,
		"con el equilibrio al máximo toca la pared que se ve (o queda bajo la punta del labio)")
	var hs_wall := giant.tube_heights(band0.x - 0.8, w_r)
	var floor_top := giant.max_amplitude * Swell.TUBE_FLOOR_Y + 1.0
	_check(hs_wall.size() < 3 or hs_wall[1] - hs_wall[0] < 2.0 or hs_wall[0] > floor_top,
		"y más allá de ese borde ya no hay lugar (la pared)")
	var width0 := band0.y - band0.x
	# Mantiene el equilibrio hasta que sale por la punta.
	var exited := [false]
	r.tube_exited.connect(func(ok: bool) -> void: exited[0] = ok, CONNECT_ONE_SHOT)
	var guard := 0
	var low := true
	var late_width := -1.0
	var moved := 0.0
	var last := r.position
	var rushed := false
	while r.in_tube() and guard < 60 * 20:
		if r.position.y - _water.waves.height_at(r.position.x, r.position.z, _water.time) > giant.max_amplitude * 0.45:
			low = false
		_hold_tube_balance(r)
		var st_now := r.state_machine.current
		if st_now.has_method("rushing") and st_now.call("rushing"):
			rushed = true
		elif not rushed and st_now.has_method("covered") and st_now.call("covered"):
			covered_for += 1.0 / 60.0
		await get_tree().physics_frame
		if r.in_tube() and r.state_machine.current.has_method("progress") and float(r.state_machine.current.call("progress")) > 0.8:
			var wr := giant.local_coords(Vector2(r.position.x, r.position.z)).y
			late_width = (giant.tube_band(wr).y - giant.tube_band(wr).x) if late_width < 0.0 else late_width
		moved += r.position.distance_to(last)
		last = r.position
		guard += 1
	_set_action(&"p1_right", false)
	_set_action(&"p1_left", false)
	_check(exited[0] and not r.is_fallen(), "aguantando el equilibrio, sale por la punta")
	_check(covered_for > TrickAttack.TUBE_RIDE - 0.3,
		"el tubo armado dura (%.1f s tapado antes del tramo final)" % covered_for)
	var back_end := giant.center - perp * giant.peel_dir * giant.half_length
	_check(giant.grown > 5.0 and absf((back_end - back_end0).dot(perp)) < 0.01,
		"si no quedaba ola, se alargó hacia adelante (%.0f m) y la otra punta quedó donde estaba" % giant.grown)
	_check(late_width > 0.0 and late_width < width0 * 0.8,
		"mientras más dura adentro, más se cierra el tubo (%.1f m al entrar, %.1f m al final)" % [width0, late_width])
	var motivated_now := r.motivation_timer > 0.0
	var along_exit := absf(r.forward().dot(Vector3(perp.x, 0.0, perp.y)))
	var away := r.forward().dot(Vector3(giant.direction.x, 0.0, giant.direction.y)) * r.speed
	_check(along_exit > cos(0.7), "sale para adelante por el ojo (no en diagonal por la cortina del labio)")
	_check(away > giant.speed, "y se aleja de la ola más rápido de lo que ella avanza (%.1f m/s; la ola %.1f)" % [away, giant.speed])
	var punched := [0]
	r.wave_punched.connect(func() -> void: punched[0] += 1)
	var launched := false
	for i in 90:
		await get_tree().physics_frame
		if r.state_machine.current_name == &"airborne":
			launched = true
	_check(punched[0] == 0 and not launched, "y no atraviesa agua ni la ola lo lanza al aire al salir")
	_check(low, "adentro va por el piso, debajo del labio (no arriba)")
	_check(moved > 30.0, "adentro va con la rotura, a lo largo de la ola (%.0f m)" % moved)
	var gained := session.score_of(r) - before
	_check(gained >= 6000, "suma muchos puntos (%d)" % gained)
	_check(motivated_now, "sale con motivación")
	var behind := giant.barrel_at(giant.peel_w - giant.peel_dir * (giant.barrel_len + Swell.BARREL_COLLAPSE + 2.0))
	_check(behind.y > 0.95, "más atrás del tubo, la ola ya se cayó")
	# Cuando la rotura llega a la otra punta, la ola se deshace.
	await _wait((Swell.BARREL_THROAT + 20.0) / TrickAttack.PEEL_SPEED)
	_check(session.barrel_wave == null and giant.lifetime - giant.age <= TrickAttack.TUBE_FADE + 0.1, "al terminar de romper, la ola se deshace")
	m.queue_free()
	await process_frame


## Tubo con el stick apretado desde antes: mientras el tubo se forma y el
## primer segundo tapado no se cae; si sigue apretando hacia la pared, el
## labio lo tapa y la ola lo escupe afuera (no queda debajo del labio).
func _test_tube_grace() -> void:
	var config := RaceConfig.tricks()
	config.trick_seconds = 300
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	_water = m.get_node("Water") as Water
	var r := session.racers[0]
	_rider = r
	session._lip_timer = 1e9
	waves.enabled = false
	_go(session)
	await _wait(0.2)
	_water.clear_swells()
	var giant := _make_swell(Vector2(500.0, -500.0), 11.0)
	giant.half_length = 70.0
	giant.age = 4.0
	giant.update(0.0)
	var perp := Vector2(-giant.direction.y, giant.direction.x)
	var p := giant.center + giant.direction * (giant.crest_u() + 6.0) + perp * -45.0
	# Hacia qué lado queda la pared (para apretar hacia ella).
	var right := Vector2(cos(atan2(-perp.x, -perp.y)), -sin(atan2(-perp.x, -perp.y)))
	var toward_wall := &"p1_right" if right.dot(-giant.direction) >= 0.0 else &"p1_left"
	_set_action(toward_wall, true)
	r.position = Vector3(p.x, _water.height_at(p.x, p.y), p.y)
	r.heading = atan2(-perp.x, -perp.y)
	r.rotation.y = r.heading
	r.set_recovery_stage(Rider.RecoveryStage.STANDING)
	r.grounded = true
	r.state_machine.transition_to(&"riding")
	for i in 10:
		await get_tree().physics_frame
		if r.in_tube():
			break
	_check(r.in_tube(), "entra al tubo con el stick apretado")
	# Mientras el tubo se forma encima no se puede caer (todavía no ve para
	# dónde moverse); la ola igual lo empuja.
	var t := 0.0
	var grace_worst := 0.0
	var st := r.state_machine.current
	var moves := false
	while r.in_tube() and not st.call("covered") and t < 6.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		grace_worst = maxf(grace_worst, absf(r.tube_balance))
		moves = moves or absf(r.tube_balance) > 0.05
	_check(r.in_tube() and st.call("covered") and t > 1.5 and grace_worst <= ExoticGrace.LIMIT + 0.001 and moves,
		"hasta que el tubo lo tapa no se cae (%.1f s; equilibrio hasta %.2f, pero se mueve)" % [t, grace_worst])
	# Ya tapado: un segundo más para acomodar el stick.
	t = 0.0
	while r.in_tube() and t < ExoticGrace.TIME - 0.1:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		grace_worst = maxf(grace_worst, absf(r.tube_balance))
	_check(r.in_tube() and grace_worst <= ExoticGrace.LIMIT + 0.001,
		"y después, el primer segundo tapado tampoco, aunque deje el stick apretado (equilibrio hasta %.2f)" % grace_worst)
	var wiped := [false, false]
	r.tube_wiped_out.connect(func(lip: bool) -> void: wiped[0] = true; wiped[1] = lip, CONNECT_ONE_SHOT)
	t = 0.0
	while r.in_tube() and t < 4.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_set_action(toward_wall, false)
	_check(wiped[0] and wiped[1], "si sigue apretando hacia la pared, el labio lo tapa")
	_check(not _water.under_roof(r.position.x, r.position.z, r.position.y),
		"y queda afuera del tubo (no debajo del labio)")
	var out_u := giant.local_coords(Vector2(r.position.x, r.position.z)).x
	_check(out_u < giant.crest_u() - giant.width, "sale a flote atrás de la ola, que sigue de largo (%.0f m atrás de la cresta)" % (giant.crest_u() - out_u))
	# El bug: al levantarse aparecía otra vez adentro del tubo y jugaba el
	# minijuego de nuevo. Ahora ese tubo ya no lo vuelve a agarrar, ni aunque
	# se pare justo adentro.
	await _mash_until_standing(12.0, 8.0)
	_check(not r.is_fallen() and not r.in_tube(), "se levanta afuera del tubo")
	var again := false
	if session.barrel_wave == giant:
		var pocket := giant.center + giant.direction * (giant.max_amplitude * 1.6) + perp * (giant.peel_w + giant.peel_dir * -7.0)
		r.position = Vector3(pocket.x, _water.floor_height_at(pocket.x, pocket.y), pocket.y)
		r.heading = atan2(-perp.x * giant.peel_dir, -perp.y * giant.peel_dir)
		for i in 30:
			await get_tree().physics_frame
			again = again or r.in_tube()
	_check(not again and r.last_barrel_wave == giant, "y no vuelve a jugar el mismo tubo, ni metiéndose adentro")
	m.queue_free()
	await process_frame


## Registro: Tab marca un momento (con por qué no hizo tubo la ola más cerca)
## y L lo descarga, con las marcas y lo de antes y después de cada una.
func _test_record() -> void:
	var config := RaceConfig.tricks()
	config.trick_seconds = 300
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	_water = m.get_node("Water") as Water
	var r := session.racers[0]
	_rider = r
	session._lip_timer = 1e9
	waves.enabled = false
	_go(session)
	await _wait(0.3)
	_water.clear_swells()
	var giant := _make_swell(Vector2(r.position.x + 200.0, r.position.z), 9.0)
	giant.age = 4.0
	giant.update(0.0)
	# Enfrente de la ola, arriba de la cara y de frente: ahí no engancha.
	var p := giant.center + giant.direction * (giant.crest_u() + 1.5)
	r.position = Vector3(p.x, _water.height_at(p.x, p.y), p.y)
	r.heading = atan2(giant.direction.x, giant.direction.y)
	r.controls_locked = true
	await _wait(0.5)
	_check(session.recorder != null and session.recorder.mark_count() == 0, "el modo trucos tiene registro")
	await _key(KEY_TAB)
	_check(session.recorder.mark_count() == 1, "Tab marca un momento")
	var hud := (m.get_node("Views") as SplitScreen).huds[0]
	_check(hud._report_label.visible and hud._report_label.text.begins_with("Marca 1"), "el HUD avisa la marca (%s)" % hud._report_label.text.replace("\n", " / "))
	var mark: Dictionary = session.recorder._marks[0]
	_check(str(mark.tube).begins_with("ola de 9.0 m") and not str(mark.tube).ends_with(": engancha"), "la marca dice por qué no hizo tubo (%s)" % mark.tube)
	_check(not (mark.before as Array).is_empty() and (mark.swells as Array).size() == 1 and mark.swells[0].has("tube_check"),
		"guarda lo de antes y las olas con el chequeo del tubo")
	_check(mark.rider.has("position") and mark.camera.has("forward") and mark.water.has("floor"), "y el surfista, la cámara y el agua")
	await _wait(TrickRecorder.MARK_AFTER + 0.3)
	_check((mark.after as Array).size() == int(TrickRecorder.MARK_AFTER * 60.0), "y lo de después (%d cuadros)" % (mark.after as Array).size())
	await _key(KEY_L)
	var name := session.recorder.file_name()
	var path := "user://registros/" + name
	_check(FileAccess.file_exists(path), "L descarga el registro (%s)" % name)
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	_check(data is Dictionary and data.mode == "trucos" and (data.marks as Array).size() == 1 and not (data.samples as Array).is_empty(),
		"con las marcas y todo lo que pasó")
	_check(hud._report_label.text.begins_with("Registro descargado"), "el HUD avisa dónde quedó")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	m.queue_free()
	await process_frame


## Adentro del tubo: corrige el equilibrio con el stick (hacia el medio).
func _hold_tube_balance(r: Rider) -> void:
	var st := r.state_machine.current
	var wall: float = float(st.call("wall_on_right_sign")) if st.has_method("wall_on_right_sign") else 1.0
	var want := -signf(r.tube_balance) * wall if absf(r.tube_balance) > 0.05 else 0.0
	_set_action(&"p1_right", want > 0.0)
	_set_action(&"p1_left", want < 0.0)


## Una ola del modo trucos ya crecida (quieta, que dura).
func _make_swell(at: Vector2, amp: float) -> Swell:
	var sw := Swell.new()
	sw.match_drawn = true
	sw.max_amplitude = amp
	sw.width = amp * 1.8
	sw.half_length = 45.0
	sw.lifetime = 200.0
	sw.grow_time = 1.0
	sw.age = 1.0
	sw.speed = 3.0
	sw.direction = Vector2.RIGHT
	sw.center = at
	sw.update(0.0)
	_water.add_swell(sw)
	return sw


## Una ola alta del modo trucos, ya crecida, a un costado del surfista (lejos
## de la isla), larga y que dura (para recorrerla).
func _tall_wave(r: Rider, amp: float) -> Swell:
	_water.clear_swells()
	var base := Vector2(r.position.x, r.position.z)
	if base.length() < 200.0:
		base = base.normalized() * 260.0 if base.length() > 1.0 else Vector2(260.0, 0.0)
	var sw := Swell.new()
	sw.match_drawn = true
	sw.max_amplitude = amp
	sw.width = amp * 1.8
	sw.half_length = 70.0
	sw.lifetime = 120.0
	sw.grow_time = 0.1
	sw.age = 0.1
	sw.speed = 4.0
	sw.direction = Vector2.RIGHT.rotated(randf() * TAU)
	sw.center = base
	sw.update(0.0)
	_water.add_swell(sw)
	# Lejos, atrás de la ola (que no lo enganche antes de tiempo).
	var away: Vector2 = base - sw.direction * (sw.width * 5.0)
	r.position = Vector3(away.x, _water.height_at(away.x, away.y), away.y)
	r.heading = atan2(sw.direction.x, sw.direction.y)
	return sw


## Arranca la partida ya (sin esperar la cuenta regresiva) y deja al surfista
## como queda después de la salida: parado en la tabla y andando. Sin los
## eventos (el crucero, la ballena), que se prueban aparte.
func _go(session: TrickAttack) -> void:
	session.start()
	if session.events:
		session.events.enabled = false
	for r in session.racers:
		r.set_recovery_stage(Rider.RecoveryStage.STANDING)
		r.state_machine.transition_to(&"riding")
		r.speed = r.stats.max_speed


## Cerca de la isla el agua apaga las olas grandes: el borde termina antes de
## llegar ahí (antes seguía "surfeando" una ola que ya no estaba, y lo tiraba).
func _test_lip_near_island() -> void:
	var m: Node = await _open_tricks(300)
	var session := m.get_node("Session") as TrickAttack
	var world := m.get_node("World") as TrickWorld
	var r := session.racers[0]
	(m.get_node("WaveManager") as WaveManager).enabled = false
	session._lip_timer = 1e9
	_go(session)
	await _wait(0.2)
	_water.clear_swells()
	# Una ola quieta al costado de la isla, con la cresta apuntando a la isla.
	var edge := world.island_radius + TrickWorld.WOBBLE
	var sw := Swell.new()
	sw.match_drawn = true
	sw.max_amplitude = 8.0
	sw.width = 8.0 * 1.8
	sw.half_length = 110.0
	sw.lifetime = 200.0
	sw.grow_time = 0.1
	sw.age = 0.1
	sw.speed = 0.0
	sw.direction = Vector2(0.0, 1.0)
	sw.center = Vector2(edge + 100.0, 0.0)
	sw.update(0.0)
	_water.add_swell(sw)
	await _wait(0.2)
	# (A lo largo de la cresta, hacia la isla.)
	var perp := Vector2(-sw.direction.y, sw.direction.x)
	_check(_water.land_fade(sw.center) >= 0.999 and _water.land_fade(sw.center + perp * 100.0) < 0.5,
		"cerca de la isla el agua apaga las olas grandes")
	var lip := TrickAttack.LipState
	var free_t: float = lip.ride_time_for(sw, 0.0, 1.0)
	var land_t: float = lip.ride_time_for(sw, 0.0, 1.0, _water)
	var open_t: float = lip.ride_time_for(sw, 0.0, -1.0, _water)
	_check(land_t < free_t - 1.0 and absf(open_t - free_t) < 0.01,
		"el borde hacia la isla dura menos: hasta donde la ola se apaga (%.1f s contra %.1f)" % [land_t, free_t])
	# Lo recorre hacia la isla, aguantando el equilibrio.
	_place_on(sw, 0.5, 0.0)
	r.heading = atan2(-perp.x, -perp.y)
	r.rotation.y = r.heading
	var done: Array[bool] = []
	r.exotic_finished.connect(func(_kind: ExoticTrick.Kind, success: bool) -> void: done.append(success))
	session._catch_lip(r, sw)
	await process_frame
	var st := r.state_machine.current
	_check(r.on_lip() and float(st.get("side")) == 1.0, "engancha el borde yendo hacia la isla")
	var lowest := 1.0
	for i in FPS * 30:
		if not r.on_lip():
			break
		st.set("balance", 0.0)
		st.set("_push", 0.0)
		st.set("_push_target", 0.0)
		lowest = minf(lowest, _water.swell_height_at(r.position.x, r.position.z) / sw.amplitude)
		await process_frame
	_check(lowest > 0.8, "mientras dura, la ola sigue entera abajo de la tabla (%.2f de su altura)" % lowest)
	_check(done == [true] and not r.is_fallen(), "y termina bien (completado), no tirándolo")
	var out := Vector2(r.position.x, r.position.z)
	_check(_water.land_fade(out) >= lip.LAND_OUT and out.length() > edge + 15.0, "sale antes de la isla (a %.0f m de la orilla)" % (out.length() - edge))
	# Y un tubo o un borde nuevo no empiezan en una ola que va hacia la isla.
	_water.clear_swells()
	var toward := _make_swell(Vector2(edge + 60.0, 0.0), 8.0)
	toward.direction = Vector2.LEFT
	toward.speed = 4.0
	_check(session.heads_to_land(toward, TrickAttack.LAND_LOOK_AHEAD) and session.tube_wave_problem(toward) != "",
		"una ola que va hacia la isla no da tubo (%s)" % session.tube_wave_problem(toward))
	m.queue_free()
	await process_frame


## Pone al surfista sobre la ola `s` (como _place_on) pero andando a lo largo
## de la cresta, hacia `side` (+1 / -1).
func _place_along(s: Swell, u: float, w: float, side: float) -> void:
	_place_on(s, u, w)
	var d := Vector2(-s.direction.y, s.direction.x) * side
	_rider.heading = atan2(-d.x, -d.y)
	_rider.rotation.y = _rider.heading


## Abre la escena del modo trucos con `seconds` de partida. Devuelve el nodo.
func _open_tricks(seconds: int) -> Node:
	var config := RaceConfig.tricks()
	config.trick_seconds = seconds
	var m: Node = load("res://tricks.tscn").instantiate()
	(m.get_node("Session") as GameSession).config = config
	root.add_child(m)
	await process_frame
	await process_frame
	_water = m.get_node("Water") as Water
	_rider = (m.get_node("Session") as TrickAttack).racers[0]
	return m


## Pone al surfista en el aire, en un salto de los que dejan hacer trucos.
func _into_the_air(r: Rider, up: float) -> void:
	r.state_machine.transition_to(&"airborne")
	r.vertical_speed = up
	r.grounded = false
	r.can_trick = true


## Combos en la partida: los trucos encadenados multiplican lo que se suma, el
## HUD lo muestra arriba, la motivación dura lo que el combo y el COMBO MAXIMO.
func _test_combos() -> void:
	var m: Node = await _open_tricks(300)
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	var r := session.racers[0]
	var hud := (m.get_node("Views") as SplitScreen).huds[0]
	session._lip_timer = 1e9
	waves.enabled = false
	_go(session)
	await _wait(0.2)
	_water.clear_swells()
	_teleport(Vector3(500.0, 0.0, 500.0))
	var ended := []
	session.combo_ended.connect(func(_r: Rider, points: int, mult: float, links: int) -> void: ended.append([points, mult, links]))
	var maximos := []
	session.combo_maximo.connect(func(_r: Rider, bonus: int) -> void: maximos.append(bonus))
	# Un truco suelto: lo de siempre, y el HUD todavía no dice COMBO.
	r.last_landing_clean = true
	r.trick_landed.emit(3)
	await process_frame
	_check(session.score_of(r) == 600 and session.combo_of(r).mult == 1.0, "un truco suelto vale lo de siempre (%d)" % session.score_of(r))
	_check(not hud._combo_box.visible, "con un solo truco el HUD todavía no dice COMBO")
	# Un borde atrás del salto: ×2 en lo que junta y en el bonus.
	var rate := ExoticTrick.points_per_sec(ExoticTrick.Kind.LIP)
	var before := session.score_of(r)
	r.start_exotic(ExoticTrick.Kind.LIP)
	await _wait(1.0)
	var piled := session.score_of(r) - before
	_check(session.combo_of(r).mult == 2.0 and absf(piled - rate * 2.0) < rate * 0.2, "un borde atrás del salto junta el doble (%d en 1 s)" % piled)
	_check(hud._combo_box.visible and hud._combo_label.text == "COMBO ×2", "arriba aparece el cartel de COMBO (%s)" % hud._combo_label.text)
	_check(hud._combo_chain.text == "Aire + Borde", "con los trucos de la cadena (%s)" % hud._combo_chain.text)
	var bonus1 := session.exotic_bonus_now(r)
	before = session.score_of(r)
	r.finish_exotic(true)
	_check(bonus1 > 0 and session.score_of(r) - before == bonus1 * 2, "y el bonus también se multiplica (%d)" % (session.score_of(r) - before))
	# Trucos en el aire al salir del borde: ×3.
	before = session.score_of(r)
	r.trick_landed.emit(1)
	await process_frame
	_check(session.combo_of(r).mult == 3.0 and session.score_of(r) - before == 300, "trucos en el aire al salir del borde: ×3 (%d)" % (session.score_of(r) - before))
	_check(hud._combo_label.text == "COMBO ×3", "el HUD lo va mostrando (%s)" % hud._combo_label.text)
	_check(hud._paparazzi.level > 0.0, "con mucho combo aparecen los aficionados y las fotos")
	# La motivación dura lo que el combo: llegar rápido a la próxima ola es
	# parte del combo.
	await _wait(r.stats.motivation_time + 1.0)
	_check(session.combo_of(r).active() and r.motivation_timer > 0.0, "mientras el combo vive sigue motivado (más que el %.1f s de siempre)" % r.stats.motivation_time)
	# En el aire, en un salto de verdad, el tiempo del combo espera.
	var left := session.combo_of(r).time_left
	_into_the_air(r, 14.0)
	await _wait(1.0)
	_check(session.in_action(r) and absf(session.combo_of(r).time_left - left) < 0.1, "en el aire el tiempo del combo espera (%.1f s)" % session.combo_of(r).time_left)
	await _wait_until_state(&"riding", 4.0)
	_check(ended.is_empty(), "caer sin trucos no lo corta")
	# Sin otro truco a tiempo, se corta (y con él la motivación).
	await _wait(TrickCombo.WINDOW + 0.3)
	_check(not session.combo_of(r).active() and ended.size() == 1 and ended[0][1] == 3.0 and ended[0][2] == 3, "si no llega otro truco a tiempo, el combo se corta (%s)" % str(ended))
	_check(r.motivation_timer <= 0.05, "y se le va la motivación")
	await process_frame
	_check(not hud._combo_box.visible, "el cartel de COMBO se va")
	var best := session.best_combo_of(r)
	_check(float(best.get("mult", 0.0)) == 3.0 and str(best.get("chain", "")) == "Aire + Borde + Aire", "queda anotado el mejor combo de la partida (%s)" % str(best))
	# Caerse lo corta.
	r.trick_landed.emit(1)
	r.start_exotic(ExoticTrick.Kind.LIP)
	_check(session.combo_of(r).chained(), "otro combo")
	r.finish_exotic(false)
	r.fall()
	_check(not session.combo_of(r).active() and ended.size() == 2, "caerse corta el combo")
	await _mash_until_standing(12.0, 8.0)
	# COMBO MAXIMO: trucos en el aire y todos los exóticos de siempre.
	var before_max := session.score_of(r)
	r.last_landing_clean = true
	r.trick_landed.emit(1)
	r.start_exotic(ExoticTrick.Kind.LIP)
	r.finish_exotic(true)
	_check(maximos.is_empty(), "con trucos en el aire y un solo exótico todavía no")
	r.start_exotic(ExoticTrick.Kind.TUBE)
	_check(maximos.is_empty(), "ni al empezar el que falta")
	r.finish_exotic(true)
	_check(maximos == [TrickCombo.MAXIMO_BONUS], "al completar todos en la misma cadena: COMBO MAXIMO (%s)" % str(maximos))
	_check(session.score_of(r) - before_max >= TrickCombo.MAXIMO_BONUS + 100 and TrickCombo.MAXIMO_BONUS >= 20000, "que da muchísimos puntos (%d)" % (session.score_of(r) - before_max))
	await process_frame
	_check(hud._maximo_label.visible and hud._maximo_label.text.contains("COMBO MÁXIMO"), "con su cartel (%s)" % hud._maximo_label.text)
	_check(hud._paparazzi.level >= 1.0, "y el público enloquecido")
	# Los aficionados de la pantalla son la misma gente del público del juego
	# (los modelos de BeachCrowd), no dibujos aparte.
	var fans: Paparazzi = hud._paparazzi
	var crowd := fans.models_used()
	_check(crowd.size() >= 6 and crowd.all(func(k: String) -> bool: return BeachCrowd.is_person(k) and BeachCrowd.models().has(k)),
		"los aficionados de la pantalla son la gente del público del juego (%s)" % str(crowd))
	await _wait(1.6)
	var up := fans.fans_up()
	_check(up.size() >= 6 and fans.fans_up(true).size() >= 1 and fans.fans_up(true).size() < up.size(),
		"asoman muchos, algunos con cámara de fotos (%d, %d fotógrafos)" % [up.size(), fans.fans_up(true).size()])
	_check(fans.visible and fans._view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "y se dibujan")
	var free_m := fans.clear_left / fans.size.y * Paparazzi.SCREEN_M
	_check(fans.clear_left > 0.0 and up.all(func(f: Dictionary) -> bool: return f.pos.x > free_m), "sin tapar el minimapa (%.1f m libres)" % free_m)
	var s := fans.strip()
	_check(up.all(func(f: Dictionary) -> bool:
		var head: Vector2 = fans._on_screen(fans._fan_xf(f) * Vector3(0.0, 1.7, 0.0))
		return s.has_point(head) and head.y > fans.size.y * 0.62),
		"todos abajo de la pantalla, sin tapar al surfista")
	_check(up.any(func(f: Dictionary) -> bool: return not f.photo and absf(float(f.yaw)) > PI * 0.5)
		and fans.fans_up(true).all(func(f: Dictionary) -> bool: return fans.turned(f) == 0.0),
		"miran al surfista (hacia adentro de la pantalla); los fotógrafos no se dan vuelta")
	r.start_exotic(ExoticTrick.Kind.LIP)
	r.finish_exotic(true)
	_check(maximos.size() == 1, "una sola vez por combo")
	m.queue_free()
	await process_frame


## Tiempo extra: cuando el reloj llega a cero, el que está en medio de algo
## que suma (en el aire, en un borde, en un tubo) lo termina; después queda
## quieto como todos.
func _test_overtime() -> void:
	var m: Node = await _open_tricks(5)
	var session := m.get_node("Session") as TrickAttack
	var waves := m.get_node("WaveManager") as WaveManager
	var r := session.racers[0]
	var hud := (m.get_node("Views") as SplitScreen).huds[0]
	waves.enabled = false
	_go(session)
	await _wait(0.2)
	_water.clear_swells()
	_teleport(Vector3(500.0, 0.0, 500.0))
	session.time_left = 0.5
	_into_the_air(r, 18.0)
	await _wait(0.8)
	_check(session.state == TrickAttack.State.OVERTIME and session.time_left == 0.0, "el reloj llega a cero en medio de un salto: tiempo extra")
	_check(not r.controls_locked and session.in_overtime(r), "el que está en el aire sigue jugando")
	_check(hud._clock_label.text == "0:00" and hud._overtime_label.visible, "el HUD avisa el tiempo extra (%s)" % hud._overtime_label.text)
	var results := m.get_node("Results") as TrickResults
	_check(not results._panel.visible, "todavía no aparecen los resultados")
	var before := session.score_of(r)
	r.last_landing_clean = true
	r.trick_landed.emit(2)
	_check(session.score_of(r) - before == 300, "y lo que hace todavía suma")
	await _wait_until_state(&"riding", 4.0)
	await _wait(0.1)
	_check(session.state == TrickAttack.State.FINISHED and r.controls_locked, "cuando termina el salto, se terminó: queda quieto")
	before = session.score_of(r)
	r.trick_landed.emit(2)
	_check(session.score_of(r) == before, "y ya no suma más")
	_check(results._panel.visible and not hud._overtime_label.visible, "ahí aparecen los resultados")
	m.queue_free()
	await process_frame
	# En un truco exótico (un borde, un tubo): lo mismo, hasta que lo termina.
	m = await _open_tricks(5)
	session = m.get_node("Session") as TrickAttack
	r = session.racers[0]
	(m.get_node("WaveManager") as WaveManager).enabled = false
	_go(session)
	await _wait(0.2)
	_water.clear_swells()
	_teleport(Vector3(500.0, 0.0, 500.0))
	session.time_left = 0.3
	r.start_exotic(ExoticTrick.Kind.TUBE)
	await _wait(0.5)
	before = session.score_of(r)
	await _wait(1.0)
	_check(session.state == TrickAttack.State.OVERTIME and session.score_of(r) > before, "en un tubo cuando se termina el tiempo: lo sigue y sigue sumando")
	before = session.score_of(r)
	r.finish_exotic(true)
	_check(session.score_of(r) > before, "con su bonus al completarlo")
	await _wait(0.1)
	_check(session.state == TrickAttack.State.FINISHED and r.controls_locked, "y ahí se termina")
	m.queue_free()
	await process_frame


## Pone al surfista sobre la ola `s`: `u` metros hacia adelante de la cresta
## (negativo: atrás) y `w` a lo largo, apoyado en el agua y yendo con la ola.
func _place_on(s: Swell, u: float, w: float) -> void:
	var p := s.center + s.direction * (s.crest_u() + u) + Vector2(-s.direction.y, s.direction.x) * w
	_rider.position = Vector3(p.x, _water.height_at(p.x, p.y), p.y)
	_rider.vertical_speed = 0.0
	_rider.heading = atan2(-s.direction.x, -s.direction.y)


func _test_menu() -> void:
	var menu := CharacterSelect.new()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	var saved_mode := GameSettings.game_mode
	var saved_count := GameSettings.player_count
	_check("Trucos" in GameSettings.MODE_NAMES, "los trucos son uno de los modos del menú principal")
	GameSettings.player_count = 3
	menu.choose_mode(GameSettings.GameMode.TRICKS)
	await process_frame
	_check(menu.screen == "players" and menu.cards.size() == 1,
		"es de una sola persona: al elegirlo va directo al surfista, sin preguntar cuántos juegan")
	GameSettings.player_count = saved_count
	menu.go_tricks()
	await process_frame
	_check(menu.screen == "setup" and menu.setup.mode == GameSettings.GameMode.TRICKS, "Modo trucos abre su pantalla")
	var labels: Array = menu.setup.map_names()
	var times: Array = menu.setup.find_row("Tiempo").names
	_check("Isla" in labels and "2 minutos" in times, "se elige el mapa y el tiempo (%s, %s)" % [str(labels), str(times)])
	var asked := [false]
	menu.tricks_requested.connect(func() -> void: asked[0] = true)
	menu.start_tricks()
	_check(asked[0] and menu.started_config.mode == RaceConfig.Mode.TRICKS, "¡A surfear! arranca el modo trucos")
	GameSettings.game_mode = saved_mode
	menu.queue_free()
	await process_frame
