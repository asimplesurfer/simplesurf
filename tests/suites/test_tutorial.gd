extends "res://tests/test_base.gd"
## El tutorial: los personajes de la historia (Viejo Lobo y el muñeco), los
## subtítulos con cara y voz (DialogueBox), el menú (Tutorial en Un jugador y
## la primera vez), empezar o saltear, las lecciones en orden (a velocidad
## rápida: cada una se cumple con lo que pide o pasa por tiempo), el maestro
## adelante de quien aprende, y la vuelta final de verdad.

var _director: TutorialDirector
var _started: Array[StringName] = []


func run() -> void:
	print("Tutorial (Viejo Lobo, diálogos, lecciones, saltear):")
	_cast()
	await _dialogue()
	_menu()
	await _intro_and_skip()
	await _lessons()
	TutorialDirector.auto_start = false
	TutorialDirector.time_scale = 1.0
	GameSettings.tutorial_done = false


func _cast() -> void:
	for who in [Cast.VIEJO_LOBO, Cast.DUMMY]:
		var c := Cast.character(who)
		var ok := true
		for field in CharacterData.FIELDS:
			var options: Array = CharacterData.FIELDS[field][1]
			var i := int(c.get(CharacterData.FIELDS[field][0]))
			if i < 0 or i >= options.size():
				ok = false
		_check(ok, "%s: todas sus piezas existen" % Cast.display_name(who))
		_check(not Cast.display_name(who) in CharacterData.PRESET_NAMES, "%s no es un estilo del creador" % Cast.display_name(who))
	var lobo := Cast.character(Cast.VIEJO_LOBO)
	_check(lobo.option_name("hair") == "Melena de leyenda" and lobo.option_name("extra") == "Barba de leyenda"
		and lobo.option_name("hat") == "Sombrero viejo" and lobo.option_name("top") == "Camisa hawaiana"
		and lobo.option_name("board_design") == "Madera vieja",
		"el Viejo Lobo lleva las piezas de la leyenda (melena, barba, sombrero, camisa, tabla)")
	_check(Cast.pitch(Cast.VIEJO_LOBO) < 1.0 and Cast.pitch(Cast.DUMMY) > 1.0, "el maestro habla grave y el muñeco agudo")


func _dialogue() -> void:
	var holder := Control.new()
	holder.size = Vector2(1280.0, 720.0)
	root.add_child(holder)
	var box := DialogueBox.new()
	holder.add_child(box)
	await process_frame
	var done: Array[Dictionary] = []
	box.line_done.connect(func(line: Dictionary) -> void: done.append(line))
	box.say(Cast.VIEJO_LOBO, "Tocá [jump] y *ya*.")
	box.say(Cast.DUMMY, "¡Hola!")
	await process_frame
	await process_frame
	var glyphs := box.find_children("*", "ControlGlyph", true, false)
	_check(box.current.get("who") == Cast.VIEJO_LOBO and glyphs.size() == 1, "la línea muestra quién habla y el ícono del botón adentro del texto")
	_check(DialogueBox.plain_text("Tocá [jump] y *ya*.") == "Tocá # y ya.", "sin marcas, el ícono cuenta como una letra")
	await _wait(0.12)
	_check(not box.typed() and box.syllables > 0, "aparece letra por letra, con su voz (%d sílabas)" % box.syllables)
	var portrait := box.find_children("*", "SpeakerPortrait", true, false)
	var view: SubViewport = (portrait[0] as Node).get_node("Face") as SubViewport if not portrait.is_empty() else null
	_check(view != null and view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "se ve la cara de quien habla (en vivo)")
	box.pad = false
	_check((glyphs[0] as ControlGlyph).pad == false, "con teclado, el ícono pasa a ser la tecla")
	await _wait(2.8)
	_check(done.size() >= 1 and box.current.get("who", &"") == Cast.DUMMY, "la línea se va sola y sigue la que esperaba")
	box.say_now(Cast.VIEJO_LOBO, "¡Ahora!")
	_check(box.current.get("text") == "¡Ahora!" and box.queue.is_empty(), "una línea urgente reemplaza lo que se decía")
	await _wait(4.0)
	_check(not box.busy() and not box.visible, "sin nada que decir, los subtítulos se van")
	_check(view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "y la cara deja de dibujarse")
	holder.queue_free()
	await process_frame


func _menu() -> void:
	_check(GameSettings.GameMode.TUTORIAL in MainMenu.PLAY_MODES, "Un jugador tiene el Tutorial")
	_check(GameSettings.MODE_NAMES.size() == GameSettings.MODE_TEXTS.size()
		and GameSettings.MODE_TEXTS.size() == GameSettings.MODE_SOLO.size(), "cada modo tiene nombre, texto y si es de uno")
	var before := GameSettings.game_mode
	var menu := CharacterSelect.new()
	menu.auto_start = false
	root.add_child(menu)
	menu.choose_mode(GameSettings.GameMode.TUTORIAL)
	var c := menu.started_config
	_check(c != null and c.is_tutorial() and c.layout == TrackMap.index_of("tropical"), "elegir Tutorial larga el tutorial en Tropical")
	_check(c != null and c.slots.size() == 2 and c.slots[1].cast == Cast.VIEJO_LOBO, "con el Viejo Lobo")
	_check(GameSettings.game_mode == before, "el tutorial no queda como el modo elegido del menú")
	menu.queue_free()
	GameSettings.tutorial_done = false
	_check(CharacterSelect.wants_tutorial(), "sin haberlo hecho, el juego abre el tutorial la primera vez")
	TutorialDirector.mark_done()
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.PATH)
	_check(not CharacterSelect.wants_tutorial() and bool(cfg.get_value("progress", "tutorial_done", false)),
		"hecho (o salteado), queda guardado y no vuelve a abrirse solo")
	GameSettings.tutorial_done = false


func _open() -> void:
	GameSession.launch(get_tree(), "res://main.tscn", RaceConfig.tutorial())
	for i in 4:
		await process_frame
	_main = get_tree().current_scene
	_race = _main.get_node("RaceManager") as RaceManager
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_rider = _race.humans()[0]
	_director = _race.tutorial
	_started.clear()
	_director.lesson_started.connect(func(id: StringName) -> void: _started.append(id))


func _hud() -> Hud:
	return _director.hud


func _intro_and_skip() -> void:
	TutorialDirector.auto_start = false
	await _open()
	_check(_director != null and _director.coach != null and _director.coach.display_name == "Viejo Lobo",
		"el tutorial corre con el Viejo Lobo")
	_check(_director.coach.controller is CoachController, "el maestro no es un bot de los de siempre")
	await _wait(2.0)
	_check(_race.state == RaceManager.State.COUNTDOWN and is_equal_approx(_race.clock(), -3.0),
		"antes de tocar no larga (la cuenta espera)")
	var prompt := _main.find_children("*", "TutorialStartPrompt", true, false)
	_check(prompt.size() == 1, "abajo: tocar para empezar, mantener para saltear")
	_check(_director.dialogue != null and _director.dialogue.current.get("who") == Cast.VIEJO_LOBO, "el Viejo Lobo saluda")
	_check(_hud().race_info == false and not _hud()._top_left.visible and not _hud()._place_label.visible
		and _director.learned.is_empty(), "sin mapa, vuelta ni puesto, y la guía de controles vacía")
	await _press(&"p1_a")
	await _wait(3.6)
	_check(_race.state == RaceManager.State.RACING, "un toque empieza (cuenta y largada)")
	await _wait(1.0)
	_check(_director.lesson == &"steer" and &"steer" in _director.learned, "la primera lección: doblar (y la guía la muestra)")
	# La pausa ofrece saltearlo.
	_race.toggle_pause()
	await process_frame
	var names: Array[String] = []
	for b in _race.pause_menu.find_children("*", "Button", true, false):
		names.append(String(b.name))
	_check(names.has("Saltear tutorial") and not names.has("Volver al menú"), "la pausa ofrece saltear el tutorial %s" % str(names))
	_race.pause_menu.close()
	for i in 30:
		await process_frame

	# Otra vez, y esta vez mantener: saltea (queda hecho y vuelve al menú).
	GameSettings.tutorial_done = false
	await _open()
	await _wait(0.5)
	await _hold(&"p1_a", 1.5)
	for i in 4:
		await process_frame
	var menu := get_tree().current_scene as CharacterSelect
	_check(menu != null and GameSettings.tutorial_done, "mantener el botón saltea el tutorial y vuelve al menú")
	get_tree().paused = false
	if menu:
		get_tree().current_scene = null
		menu.queue_free()
		await process_frame
	GameSettings.tutorial_done = false


## Todas las lecciones, rápido: algunas se cumplen haciendo lo que piden (las
## señales de quien aprende), las demás pasan por tiempo. Nada se traba.
func _lessons() -> void:
	TutorialDirector.auto_start = true
	TutorialDirector.time_scale = 1.0
	await _open()
	_race.skip_countdown()
	await _wait(4.0)
	_check(_rider.speed > 5.0, "la tabla avanza sola (%.1f m/s)" % _rider.speed)
	var gap := _director.coach_ai.gap_to_student()
	_check(gap > 0.0 and gap < 45.0, "el maestro va adelante de quien aprende (%.1f m)" % gap)

	# El maestro, si queda muy atrás, aparece adelante saltando del agua.
	var warps := _director.coach_ai.warps
	var a := _course.track.angle_of(_rider.position) + 100.0 / _course.track.radius
	_teleport(_course.track.position_at(a))
	_rider.heading = _course.track.heading_at(a)
	_race.match_progress(_rider, _director.coach)
	for i in 120:
		if _director.coach_ai.warps > warps:
			break
		await process_frame
	await _wait(0.2)
	_check(_director.coach_ai.warps > warps and _director.coach_ai.gap_to_student() > 0.0,
		"si queda muy atrás, el maestro aparece adelante (%.1f m)" % _director.coach_ai.gap_to_student())

	await _until_lesson(&"rings", 20.0)
	for i in 3:
		_rider.ring_collected.emit()
	_check(&"rings" in _director.passed, "pasar por tres aros cumple la lección de los aros")

	await _until_lesson(&"pop", 20.0)
	await _wait(0.3)
	_check(_director.coach_ai.pops and _water.swells.size() > 0, "para el pop, viene una ola (y el maestro lo muestra)")
	_check(_director.learned.has(&"jump"), "la guía suma saltar")

	await _until_lesson(&"tricks", 20.0)
	_rider.last_landing_clean = true
	_rider.trick_landed.emit(1)
	_rider.trick_landed.emit(2)
	_check(&"tricks" in _director.passed and _director.waves.enabled, "dos trucos limpios cumplen la lección (y ya vienen olas solas)")

	await _until_lesson(&"turbo", 20.0)
	await process_frame
	_check(_rider.turbo_charges() >= 1, "si no tiene nitro, el maestro le presta una carga")
	_rider.fire_turbo()
	_check(&"turbo" in _director.passed and &"turbo" in _director.learned, "usar el turbo cumple la lección")

	await _until_lesson(&"drift", 30.0)
	await _wait(0.2)
	var dummy := _director.dummy
	_check(dummy != null and dummy.controller is DummyController and not dummy in _race.racers,
		"aparece el muñeco de pruebas (no corre: no está en las posiciones)")
	_check(dummy != null and dummy.display_name == "Muñeco de pruebas", "se llama Muñeco de pruebas")
	await _wait(1.5)
	if dummy:
		var track := _course.track
		var ahead := wrapf(track.angle_of(dummy.position) - track.angle_of(_rider.position), -PI, PI) * track.radius
		var apart := absf(track.lateral_of(dummy.position) - track.lateral_of(_rider.position))
		_check(ahead > 3.0 and ahead < 40.0 and apart > 1.5,
			"el muñeco va adelante y un poco al costado, a la vista (%.1f m adelante, %.1f m al costado)" % [ahead, apart])
	if dummy:
		_rider.drift_hit.emit(dummy)
	_check(&"drift" in _director.passed and &"drift" in _director.learned, "tirarlo derrapando cumple la lección")

	await _until_lesson(&"race_info", 40.0)
	await _wait(0.1)
	_check(_hud().race_info and _hud()._top_left.visible and _hud().lap_text == "PRÁCTICA",
		"el puesto y el mapa aparecen (la vuelta dice PRÁCTICA)")
	await _until_lesson(&"final", 20.0)
	var expected: Array[StringName] = TutorialScript.ORDER
	_check(_started == expected, "las lecciones van en orden, sin saltear ninguna %s" % str(_started))
	var all_learned := ControlGlyph.ACTIONS.keys().all(func(a: StringName) -> bool: return a in _director.learned)
	_check(all_learned, "al final la guía tiene todos los controles %s" % str(_director.learned))

	await _final_lap()


## La vuelta final: arranca al cruzar la meta y el maestro corre de verdad.
func _final_lap() -> void:
	var a := _race.progress_of(_rider)
	for i in 400:
		if _race.state == RaceManager.State.FINISHED or _director.over:
			break
		_teleport(_course.track.position_at(a))
		_rider.heading = _course.track.heading_at(a)
		await process_frame
		a += 0.08
		if _race.config.laps < TutorialDirector.PRACTICE_LAPS:
			break
	await process_frame
	await process_frame
	_check(_race.config.laps < TutorialDirector.PRACTICE_LAPS and _director.coach_ai.mode == CoachController.Mode.RACE,
		"al cruzar la meta empieza la carrera de verdad (una vuelta; el maestro corre)")
	_check(_hud().lap_text == "VUELTA FINAL", "arriba dice VUELTA FINAL")
	for i in 600:
		if _director.over:
			break
		_teleport(_course.track.position_at(a))
		_rider.heading = _course.track.heading_at(a)
		await process_frame
		a += 0.08
	_check(_director.over and GameSettings.tutorial_done, "al llegar, el tutorial queda hecho")
	_check(_director.dialogue.busy(), "y el maestro dice algo según cómo salió")
	await _wait(5.0)
	var panel := _main.get_node("Results") as ResultsPanel
	_check(not panel._panel.visible, "sin la tabla de resultados de las carreras (habla el maestro)")
	_director._end_time = TutorialDirector.END_WAIT + 1.0
	_director.dialogue.clear()
	for i in 6:
		await process_frame
	var menu := get_tree().current_scene as CharacterSelect
	_check(menu != null, "después vuelve al menú")
	get_tree().paused = false
	if menu:
		get_tree().current_scene = null
		menu.queue_free()
		await process_frame


## Pasa rápido por las lecciones de antes (por tiempo) hasta `id`, y ahí
## vuelve a la velocidad de siempre (para hacer lo que pide).
func _until_lesson(id: StringName, max_seconds: float) -> void:
	TutorialDirector.time_scale = 0.03
	for i in int(max_seconds * FPS):
		if _director.lesson == id:
			TutorialDirector.time_scale = 1.0
			return
		await process_frame
	TutorialDirector.time_scale = 1.0
	_check(false, "llega a la lección %s (está en %s)" % [id, _director.lesson])
