extends "res://tests/test_base.gd"
## Opciones por defecto y menú: el menú principal (el modo y cuántos juegan,
## con sus tres estilos de prueba y su fondo 3D), las tarjetas de cada jugador
## (cada uno se une con su dispositivo y arma su surfista) y la pantalla de la
## partida de cada modo.

const FakeHub := preload("res://tests/net/fake_hub.gd")


func run() -> void:
	_check(
		defaults.jump_style == GameSettings.JumpStyle.WAVES,
		"por defecto el salto es de olas (saltito + pop)"
	)
	_check(
		defaults.wave_mode == GameSettings.WaveMode.SURGES,
		"por defecto las olas son grandes que aparecen solas"
	)
	_check(
		defaults.track_layout == TrackMap.index_of("tropical"),
		"por defecto el mapa es Tropical"
	)
	_test_glyphs()
	await _test_menu()
	await _test_narrow_panels()
	await _test_main_menu()
	await _test_home()
	await _test_match_setup()
	await _test_backdrop()


## Los textos del juego solo usan letras comunes (hasta Latin-1: tildes, ñ, ¡,
## º, ×...). Símbolos como ◀ ▶ ▲ ▼ ← no están en la letra del navegador y se
## ven como cajitas con el código.
func _test_glyphs() -> void:
	var bad: Array[String] = []
	var dirs := ["res://ui", "res://core", "res://world", "res://characters", "res://effects"]
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var lines := FileAccess.get_file_as_string(dir.path_join(f)).split("\n")
			for n in lines.size():
				var line := lines[n].strip_edges()
				if line.begins_with("#"):
					continue
				var in_str := false
				for ch in line:
					if ch == "\"":
						in_str = not in_str
					elif in_str and ch.unicode_at(0) > 0xFF:
						bad.append("%s:%d %s" % [f, n + 1, ch])
						break
	_check(bad.is_empty(), "los textos no usan símbolos que el navegador no tiene %s" % str(bad))


## Botón del mando `button` del dispositivo `device`.
func _pad(device: int, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := ev.duplicate() as InputEventJoypadButton
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _test_menu() -> void:
	print("Menú:")
	var saved_count := GameSettings.player_count
	var saved_characters := GameSettings.characters.duplicate()
	var saved_own := GameSettings.own_characters.duplicate(true)
	GameSettings.player_count = 1
	CharacterSelect.title_home = true
	CharacterSelect.home_choice = MainMenu.Home.SOLO
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	var started := [false]
	menu.start_requested.connect(func() -> void: started[0] = true)
	_set_action(&"p1_down", false)
	root.add_child(menu)
	await process_frame
	await process_frame
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME and menu.menu.home == MainMenu.Home.SOLO,
		"arranca en el inicio del menú, parado en Un jugador")
	await _key(KEY_SPACE)
	_check(menu.screen == "title" and not menu.choosing_count and menu.menu.mode == GameSettings.GameMode.RACE,
		"Un jugador: los modos, parado en Carrera")
	await _key(KEY_SPACE)
	_check(menu.choosing_count and menu.menu.step == MainMenu.Step.COUNT, "elegir Carrera pregunta cuántos juegan")
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(GameSettings.player_count == 3, "con ▶ sube la cantidad (%d)" % GameSettings.player_count)
	for i in 3:
		await _key(KEY_RIGHT)
	_check(GameSettings.player_count == 4, "hasta 4 jugadores")
	for i in 5:
		await _key(KEY_LEFT)
	_check(GameSettings.player_count == 1, "y como mínimo 1")
	await _key(KEY_RIGHT)
	await _key(KEY_SPACE)
	_check(menu.screen == "players" and menu.cards.size() == 2, "con 2 jugadores hay 2 tarjetas")
	_check(not menu.cards[0].joined() and not menu.cards[1].joined(), "las tarjetas empiezan libres")

	# Se une el teclado (J1) y un mando (J2).
	await _key(KEY_SPACE)
	_check(menu.cards[0].device == InputSetup.KEYBOARD, "ESPACIO une el teclado a la primera tarjeta")
	_check(menu._join(InputSetup.KEYBOARD) == null and not menu.cards[1].joined(), "el teclado es de una sola persona")
	await _pad(7, JOY_BUTTON_A)
	_check(menu.cards[1].device == 7, "el botón de abajo de un mando lo une a la siguiente")

	# Primero se elige un surfista ya armado (grilla); el propio no se pierde.
	var c1 := menu.cards[0]
	var c2 := menu.cards[1]
	_check(
		c1.step == PlayerCard.Step.ROSTER and c1.zone == PlayerCard.Zone.GRID and c1.look == 0,
		"al unirse ve la grilla de surfistas, parado en el suyo"
	)
	var own: Dictionary = GameSettings.own_character_for(0).duplicate(true)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(
		c1.look == 2 and c1.data().to_dict() == c1.look_data(2).to_dict() and c1.data().to_dict() != own,
		"con > se elige otro surfista de la grilla (%s)" % c1.look_name(c1.look)
	)
	await _key(KEY_DOWN)
	_check(c1.look == 2 + PlayerCard.GRID_COLS, "abajo pasa a la otra fila de la grilla (%d)" % c1.look)
	await _key(KEY_UP)
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_check(
		c1.look == 0 and c1.data().to_dict() == own and GameSettings.own_character_for(0) == own,
		"y al volver, su surfista sigue como estaba"
	)

	# Varios toques en el mismo cuadro: lo elegido cambia al instante, y el
	# panel y el surfista grande se rearman una sola vez (el surfista, en el
	# cuadro siguiente).
	await process_frame
	await process_frame
	var panels := c1.content_builds
	var surfers := c1.avatar_builds
	for i in 3:
		c1.move(Vector2i(1, 0))
	_check(c1.look == 3 and c1.data().to_dict() == c1.look_data(3).to_dict(), "lo elegido cambia en el momento")
	_check(c1.avatar_builds == surfers, "el surfista grande no frena el toque")
	await process_frame
	await process_frame
	_check(
		c1.content_builds == panels + 1 and c1.avatar_builds == surfers + 1,
		"tres toques seguidos rearman el panel y el surfista una sola vez (%d y %d)" % [c1.content_builds - panels, c1.avatar_builds - surfers]
	)
	_check(c1._avatar.data.to_dict() == c1.look_data(3).to_dict(), "y el surfista grande queda con lo último elegido")
	for i in 3:
		c1.move(Vector2i(-1, 0))
	await process_frame
	await process_frame
	_check(c1.look == 0 and c1.data().to_dict() == own, "de vuelta en el suyo")

	# ESPACIO baja a ¡LISTO!; al lado está PERSONALIZAR, que abre el creador.
	await _key(KEY_SPACE)
	_check(c1.zone == PlayerCard.Zone.BUTTONS and c1.button == 1, "ESPACIO en la grilla va al botón ¡LISTO!")
	await _key(KEY_LEFT)
	await _key(KEY_SPACE)
	_check(
		c1.step == PlayerCard.Step.EDIT and c1.zone == PlayerCard.Zone.ROWS and c1.row == 0,
		"PERSONALIZAR abre el creador en la primera fila"
	)
	var empty: Array[String] = []
	for i in PlayerCard.TABS.size():
		if c1.tab_rows().is_empty():
			empty.append(PlayerCard.TABS[c1.tab][0])
		for r in c1.tab_rows():
			if r[1] != "slider" and not CharacterData.FIELDS.has(r[2]):
				empty.append("%s: %s" % [PlayerCard.TABS[c1.tab][0], r[2]])
		await _key(KEY_E)
	_check(empty.is_empty() and c1.tab == 0, "E recorre las pestañas y todas tienen sus filas %s" % str(empty))

	# J1 (teclado) va al pelo y cambia el peinado; J2 (mando) cambia la tabla, a la vez.
	await _key(KEY_E)
	await _key(KEY_E)
	_check(PlayerCard.TABS[c1.tab][0] == "Pelo" and c1.row == 0, "con E se llega a la pestaña Pelo (%d)" % c1.tab)
	var hair := c1.data().get_option("hair")
	await _key(KEY_RIGHT)
	_check(c1.data().get_option("hair") != hair, "en la fila, > cambia el peinado")
	_check(
		c1.look == 0 and GameSettings.own_character_for(0) == c1.data().to_dict(),
		"lo que se cambia queda guardado como su surfista"
	)
	var hair_color := c1.data().get_option("hair_color")
	await _key(KEY_DOWN)
	await _key(KEY_RIGHT)
	_check(c1.row == 1 and c1.data().get_option("hair_color") != hair_color, "abajo pasa a la fila del color y > lo cambia")
	await _wait(0.6)
	_check(c1.zoom() > 0.9, "en el pelo, la cámara de la tarjeta se acerca a la cara")
	await _key(KEY_ESCAPE)
	_check(c1.step == PlayerCard.Step.ROSTER and c1.joined(), "ESC vuelve a los surfistas")
	var board1 := c1.data().get_option("board")
	await _pad(7, JOY_BUTTON_A)
	await _pad(7, JOY_BUTTON_DPAD_LEFT)
	await _pad(7, JOY_BUTTON_A)
	await _pad(7, JOY_BUTTON_LEFT_SHOULDER)
	_check(
		c2.step == PlayerCard.Step.EDIT and PlayerCard.TABS[c2.tab][0] == "Tabla",
		"con el mando: A, PERSONALIZAR y LB llega a la pestaña Tabla (%d)" % c2.tab
	)
	var board := c2.data().get_option("board")
	await _pad(7, JOY_BUTTON_DPAD_RIGHT)
	_check(c2.data().get_option("board") != board, "el mando de J2 cambia su tabla al mismo tiempo")
	_check(
		c1.data().get_option("board") == board1 and c1.step == PlayerCard.Step.ROSTER,
		"sin tocar la de J1"
	)
	# Cuerpo: barras.
	await _key(KEY_SPACE)
	await _key(KEY_LEFT)
	await _key(KEY_SPACE)
	_check(c1.step == PlayerCard.Step.EDIT and PlayerCard.TABS[c1.tab][0] == "Pelo", "el creador recuerda la pestaña")
	await _key(KEY_Q)
	await _key(KEY_Q)
	await _key(KEY_DOWN)
	var slider: Array = c1.tab_rows()[c1.row]
	_check(PlayerCard.TABS[c1.tab][0] == "Cuerpo" and slider[1] == "slider", "Q vuelve a Cuerpo, que tiene una barra (%s)" % slider[0])
	var w := c1.data().weight
	await _key(KEY_RIGHT if w < 1.0 else KEY_LEFT)
	_check(not is_equal_approx(c1.data().weight, w), "la barra de cuerpo se mueve con < >")
	await _key(KEY_UP)
	await _key(KEY_UP)
	_check(c1.zone == PlayerCard.Zone.TABS, "desde la primera fila, arriba sube a las pestañas")
	await _key(KEY_RIGHT)
	await _key(KEY_DOWN)
	_check(
		PlayerCard.TABS[c1.tab][0] == "Cara" and c1.zone == PlayerCard.Zone.ROWS and c1.row == 0,
		"ahí < > cambia de pestaña y abajo entra a sus filas"
	)
	var before := c1.data().to_dict()
	await _key(KEY_R)
	_check(c1.data().to_dict() == before, "ya no hay botón de personaje al azar (R no cambia nada)")

	# Listos: cuando todos están listos, sigue.
	await _key(KEY_ENTER)
	_check(c1.is_ready and menu.screen == "players", "ENTER: J1 listo (falta J2)")
	await _key(KEY_LEFT)
	_check(c1.data().to_dict() == before, "estando listo no se cambia nada")
	await _key(KEY_ESCAPE)
	_check(not c1.is_ready and c1.joined(), "ESC lo saca de listo (sin desunirlo)")
	await _key(KEY_ENTER)
	await _pad(7, JOY_BUTTON_B)
	_check(c2.step == PlayerCard.Step.ROSTER and c2.joined(), "B en el creador vuelve a los surfistas")
	await _pad(7, JOY_BUTTON_START)
	_check(menu.screen == "setup" and menu.setup.mode == GameSettings.GameMode.RACE,
		"con todos listos pasa a armar la carrera")
	_check(
		InputSetup.assigned_device(0) == InputSetup.KEYBOARD and InputSetup.assigned_device(1) == 7,
		"cada jugador queda con su dispositivo (J1 teclado, J2 mando)"
	)
	_check(
		InputSetup.device_for_player(1) == 7 and InputSetup.device_for_player(0) == -1,
		"el mando de J2 no maneja a J1"
	)
	var mode_before := GameSettings.wave_mode
	menu.set_wave_mode(1 - mode_before)
	_check(GameSettings.wave_mode != mode_before, "en la partida se elige el modo de olas")
	menu.set_wave_mode(mode_before)
	await _key(KEY_ESCAPE)
	_check(menu.screen == "players", "ESC vuelve a los personajes")
	_check(menu.cards[0].device == InputSetup.KEYBOARD and menu.cards[1].device == 7, "y siguen unidos")
	await _key(KEY_ENTER)
	await _pad(7, JOY_BUTTON_START)
	_check(menu.screen == "setup" and not started[0], "todavía no empieza")
	await _key(KEY_ENTER)
	_check(started[0] and menu.started_config.slots.size() >= 2, "ENTER en la partida: ¡a surfear!")
	menu.queue_free()
	await process_frame
	InputSetup.clear_assignments()
	GameSettings.player_count = saved_count
	GameSettings.characters = saved_characters
	GameSettings.own_characters = saved_own


## Con 3 y 4 jugadores los paneles son angostos y todo va más grande: nada se
## puede salir del ancho del panel, y las opciones se ven de a tres.
func _test_narrow_panels() -> void:
	print("Paneles angostos:")
	var saved_count := GameSettings.player_count
	var saved_characters := GameSettings.characters.duplicate()
	var saved_own := GameSettings.own_characters.duplicate(true)
	for count: int in [2, 3, 4]:
		GameSettings.player_count = count
		var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
		menu.auto_start = false
		root.add_child(menu)
		await process_frame
		menu.go_players()
		await process_frame
		menu._players_action(InputSetup.KEYBOARD, "accept")
		await process_frame
		await process_frame
		var c := menu.cards[0]
		var total := c.width * count + float(menu.cards[1].position.x - c.position.x - c.width) * (count - 1)
		_check(c.joined() and total <= 1280.0, "con %d jugadores los paneles entran en la pantalla (%.0f de 1280)" % [count, total])
		# Lo más ancho de cada cosa que puede mostrar el panel.
		var widest := c._content.get_combined_minimum_size().x
		var where := "grilla"
		c.accept()
		c.refresh_now()
		widest = maxf(widest, c._content.get_combined_minimum_size().x)
		c.back()
		c.open_editor()
		for t in PlayerCard.TABS.size():
			c.tab = t
			for zone: int in [PlayerCard.Zone.TABS, PlayerCard.Zone.BUTTONS]:
				c.zone = zone as PlayerCard.Zone
				c.refresh_now()
				var w := c._content.get_combined_minimum_size().x
				if w > widest:
					widest = w
					where = String(PlayerCard.TABS[t][0])
			c.zone = PlayerCard.Zone.ROWS
			for r in c.tab_rows().size():
				c.row = r
				c.refresh_now()
				var w := c._content.get_combined_minimum_size().x
				if w > widest:
					widest = w
					where = "%s, fila %d" % [PlayerCard.TABS[t][0], r]
		_check(widest <= c._cw + 0.5, "y nada se sale del ancho del panel (%.0f de %.0f, en %s)" % [widest, c._cw, where])
		# Las fotos del peinado: cinco con lugar, tres (más grandes) sin lugar.
		c.tab = 2
		c.row = 0
		c.refresh_now()
		var photos := c._scroll.find_children("*", "TextureRect", true, false).size()
		if count == 2:
			_check(c.wide and photos == 5, "con 2 jugadores el peinado muestra cinco fotos (%d)" % photos)
		else:
			_check(not c.wide and photos == 3, "con %d jugadores el peinado muestra tres fotos (%d)" % [count, photos])
			_check(c._strip_tile() > 64.0 and c._u > 1.0, "y más grandes que con 2 (%.0f)" % c._strip_tile())
		menu.queue_free()
		await process_frame
		InputSetup.clear_assignments()
	GameSettings.player_count = saved_count
	GameSettings.characters = saved_characters
	GameSettings.own_characters = saved_own


## El menú principal: el inicio (cuatro opciones), los seis modos de "Un
## jugador" (con el Tutorial) en una lista sobre el mar, y el recorrido de
## cada modo (los de una sola persona no preguntan cuántos juegan).
func _test_main_menu() -> void:
	print("Menú principal:")
	var saved := [GameSettings.player_count, GameSettings.game_mode]
	GameSettings.player_count = 3
	GameSettings.game_mode = GameSettings.GameMode.RACE
	CharacterSelect.title_home = true
	CharacterSelect.home_choice = MainMenu.Home.SOLO
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	await process_frame
	var main := menu.menu
	_check(main != null and main.step == MainMenu.Step.HOME
		and main.shown_rows() == ["UN JUGADOR", "MULTIJUGADOR", "AJUSTES", "PERSONALIZAR"],
		"abre en el inicio, con cuatro opciones (%s)" % str(main.shown_rows() if main else []))
	_check(main.find_child("StyleSwitch", true, false) == null and main.find_child("Cards", true, false) == null,
		"ya no están los menús de prueba ni su cartel")
	# El logo es un dibujo en vector (no pierde calidad en pantallas grandes),
	# arriba de la lista de modos.
	var logo := main.find_child("Logo", true, false) as TextureRect
	_check(logo != null and logo.texture is DPITexture, "arriba va el logo, en vector")
	if logo:
		_check(logo.size.x > 300.0 and logo.size.x <= MainMenu.LIST_WIDTH and logo.size.y > 120.0,
			"y entra en el ancho de la lista (%.0f x %.0f)" % [logo.size.x, logo.size.y])
		var first := main.find_child("List", true, false).get_child(2) as Control
		_check(logo.global_position.x == MainMenu.LIST_LEFT and logo.global_position.y >= 0.0
			and logo.global_position.y + logo.size.y <= first.global_position.y,
			"alineado con la lista y sin pisar los modos")
	var words: Array[String] = []
	for l in main.find_children("*", "Label", true, false):
		words.append((l as Label).text)
	_check("Q" in words and "E" in words and "girar" in words, "las ayudas dicen con qué se gira al surfista (%s)" % str(words))
	# Q / E giran al surfista del fondo: en el menú no cambian nada.
	await _key(KEY_E)
	await _key(KEY_Q)
	_check(menu.screen == "title" and menu.menu == main and main.step == MainMenu.Step.HOME and main.home == MainMenu.Home.SOLO,
		"Q y E no cambian el menú")
	# Un jugador: los modos de siempre, sin el Online (va en Multijugador).
	await _key(KEY_SPACE)
	_check(main.step == MainMenu.Step.MODES and main.shown_modes() == 6 and main.mode == GameSettings.GameMode.RACE,
		"Un jugador muestra los seis modos (con el Tutorial), parado en la carrera (%s)" % str(main.shown_rows()))
	_check(not "ONLINE" in main.shown_rows() and "UN JUGADOR" in _texts(main), "sin el Online, y arriba dice dónde está")
	# Los modos van en una lista: para arriba y para abajo.
	await _key(KEY_DOWN)
	_check(main.mode == GameSettings.GameMode.TIME_TRIAL, "abajo pasa al modo siguiente")
	await _key(KEY_RIGHT)
	_check(main.mode == GameSettings.GameMode.TIME_TRIAL, "de costado no cambia de modo")
	await _key(KEY_DOWN)
	await _key(KEY_UP)
	_check(main.mode == GameSettings.GameMode.TIME_TRIAL, "y arriba, al anterior")
	# Contrarreloj es de una sola persona: directo al surfista, con un panel.
	await _key(KEY_SPACE)
	_check(GameSettings.game_mode == GameSettings.GameMode.TIME_TRIAL and menu.screen == "players" and menu.cards.size() == 1,
		"la contrarreloj va directo al surfista, con un solo panel aunque antes jugaran 3")
	_check(GameSettings.player_count == 3, "sin tocar cuántos juegan en los otros modos")
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and not menu.choosing_count and menu.menu.mode == GameSettings.GameMode.TIME_TRIAL,
		"ESC vuelve a los modos, parado en el que estaba")
	# El sumo es de varios: pregunta cuántos juegan.
	main = menu.menu
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(GameSettings.game_mode == GameSettings.GameMode.SUMO and menu.choosing_count and menu.screen == "title",
		"el sumo pregunta cuántos juegan")
	await _key(KEY_LEFT)
	_check(GameSettings.player_count == 2, "izquierda y derecha cambian cuántos juegan")
	await _key(KEY_ESCAPE)
	_check(not menu.choosing_count and menu.screen == "title", "ESC vuelve a elegir el modo")
	await _key(KEY_SPACE)
	await _key(KEY_SPACE)
	_check(menu.screen == "players" and menu.cards.size() == 2, "y con 2 hay dos paneles")
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and menu.choosing_count, "de los surfistas se vuelve a cuántos juegan")
	# Con el mando, las ayudas nombran sus botones.
	await _pad(3, JOY_BUTTON_DPAD_RIGHT)
	var caps: Array[String] = []
	for l in menu.menu.find_children("*", "Label", true, false):
		caps.append((l as Label).text)
	_check("A" in caps and "B" in caps and not ("ESPACIO" in caps), "con un mando, las ayudas dicen A y B (%s)" % str(caps))
	await _key(KEY_ESCAPE)
	await _pad(3, JOY_BUTTON_DPAD_DOWN)
	caps.clear()
	for l in menu.menu.find_children("*", "Label", true, false):
		caps.append((l as Label).text)
	_check("PALANCA DER." in caps and not ("Q" in caps), "y que se gira con la palanca derecha (%s)" % str(caps))
	# De los modos, ESC vuelve al inicio (parado en Un jugador).
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME and menu.menu.home == MainMenu.Home.SOLO,
		"de los modos, ESC vuelve al inicio")
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME, "y en el inicio ESC no hace nada")
	menu.queue_free()
	await process_frame
	InputSetup.clear_assignments()
	GameSettings.player_count = saved[0]
	GameSettings.game_mode = saved[1]


## Los textos de todas las etiquetas de un nodo.
func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for l in node.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return out


## El inicio: Ajustes (el volumen, sin entrar a una partida), Multijugador
## (el Online) y Personalizar (el surfista del J1, sin partida).
func _test_home() -> void:
	print("Inicio del menú:")
	var saved := [GameSettings.music_volume, GameSettings.sfx_volume, GameSettings.game_mode,
		GameSettings.character_for(0).to_dict(), GameSettings.own_character_for(0).duplicate()]
	GameSettings.music_volume = 0.5
	GameSettings.sfx_volume = 1.0
	GameSettings.game_mode = GameSettings.GameMode.RACE
	CharacterSelect.title_home = true
	CharacterSelect.home_choice = MainMenu.Home.SOLO
	var hub := FakeHub.new()
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	menu.online_client = hub.client(root, "Ana")
	root.add_child(menu)
	await process_frame
	await process_frame
	# Ajustes: la música y los efectos, con izquierda y derecha.
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	_check(menu.menu.home == MainMenu.Home.SETTINGS and "El volumen" in str(_texts(menu.menu)),
		"abajo, abajo: Ajustes (y dice qué tiene)")
	await _key(KEY_SPACE)
	var main := menu.menu
	_check(main.step == MainMenu.Step.SETTINGS and main.shown_rows().size() == 3 and "AJUSTES" in _texts(main),
		"Ajustes: música, efectos y volver (%s)" % str(main.shown_rows()))
	var sliders := main.find_children("Slider", "HSlider", true, false)
	_check(sliders.size() == 2 and is_equal_approx((sliders[0] as HSlider).value, 0.5) and "50%" in _texts(main),
		"cada volumen con su barra y su porcentaje")
	await _key(KEY_LEFT)
	_check(is_equal_approx(GameSettings.music_volume, 0.4) and is_equal_approx((sliders[0] as HSlider).value, 0.4)
		and "40%" in _texts(main), "izquierda baja la música (%.2f)" % GameSettings.music_volume)
	await _key(KEY_DOWN)
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_check(is_equal_approx(GameSettings.sfx_volume, 0.8) and is_equal_approx(GameSettings.music_volume, 0.4),
		"abajo pasa a los efectos (%.2f)" % GameSettings.sfx_volume)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(is_equal_approx(GameSettings.sfx_volume, 1.0), "y no pasa del 100%")
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME and menu.menu.home == MainMenu.Home.SETTINGS,
		"ESC vuelve al inicio, parado en Ajustes")
	var cfg := ConfigFile.new()
	_check(cfg.load(GameSettings.PATH) == OK and is_equal_approx(float(cfg.get_value("audio", "music_volume", 0.0)), 0.4),
		"y el volumen queda guardado")
	# Multijugador: el Online (primero el nombre); al volver, al inicio.
	await _key(KEY_UP)
	await _key(KEY_SPACE)
	_check(menu.screen == "online" and menu.online.step == OnlineMenu.Step.NAME, "Multijugador abre el Online (el nombre)")
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME and menu.menu.home == MainMenu.Home.MULTI,
		"y al volver queda en el inicio, en Multijugador")
	# Personalizar: el surfista del J1, ya en el creador, sin partida.
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_SPACE)
	_check(menu.screen == "players" and menu.cards.size() == 1 and menu.cards[0].joined()
		and menu.cards[0].step == PlayerCard.Step.EDIT and "PERSONALIZÁ TU SURFISTA" in _texts(menu),
		"Personalizar abre el creador del J1")
	var before := GameSettings.character_for(0).to_dict()
	await _key(KEY_RIGHT)
	var after := GameSettings.character_for(0).to_dict()
	_check(after != before, "y se cambia el surfista")
	await _key(KEY_ENTER)
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME and menu.menu.home == MainMenu.Home.CUSTOMIZE,
		"con ENTER (listo) vuelve al inicio, en Personalizar")
	_check(GameSettings.character_for(0).to_dict() == after and GameSettings.own_character_for(0) == after,
		"con el surfista cambiado (es \"tu surfista\")")
	cfg = ConfigFile.new()
	cfg.load(GameSettings.PATH)
	_check(cfg.get_value("characters", "player_0", {}) == after, "y queda guardado")
	# ESC también termina: del creador a la grilla, y de ahí al inicio.
	await _key(KEY_SPACE)
	await _key(KEY_ESCAPE)
	_check(menu.screen == "players" and menu.cards[0].step == PlayerCard.Step.ROSTER, "ESC cierra el creador")
	await _key(KEY_ESCAPE)
	_check(menu.screen == "title" and menu.menu.step == MainMenu.Step.HOME, "y otro ESC vuelve al inicio")
	menu.queue_free()
	await process_frame
	hub.shutdown()
	InputSetup.clear_assignments()
	GameSettings.music_volume = saved[0]
	GameSettings.sfx_volume = saved[1]
	GameSettings.game_mode = saved[2]
	GameSettings.characters[0] = CharacterData.from_dict(saved[3])
	GameSettings.own_characters[0] = saved[4]
	GameSettings.save_settings()


## La pantalla de la partida: cada modo muestra solo lo suyo, las vueltas se
## eligen en la carrera, y hay foto de cada mapa.
func _test_match_setup() -> void:
	print("La partida de cada modo:")
	var saved := [GameSettings.player_count, GameSettings.game_mode, GameSettings.track_layout,
		GameSettings.race_laps, GameSettings.bot_count, GameSettings.weather, GameSettings.time_of_day]
	GameSettings.player_count = 2
	GameSettings.set_track_layout(TrackMap.index_of("tropical"))
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	# Qué pestañas y qué filas tiene cada modo.
	var want := {
		GameSettings.GameMode.RACE: [["Mapa", "Reglas", "Ambiente"], ["Vueltas", "Bots", "Dificultad", "Olas", "Clima", "Hora", "Música"]],
		GameSettings.GameMode.TIME_TRIAL: [["Mapa", "Ambiente"], ["Hora", "Música"]],
		GameSettings.GameMode.TRICKS: [["Mapa", "Reglas", "Ambiente"], ["Música", "Tiempo"]],
		GameSettings.GameMode.SUMO: [["Mapa", "Reglas", "Ambiente"], ["Bots", "Música", "Surfistas"]],
		GameSettings.GameMode.FREE: [["Mapa", "Ambiente"], ["Clima", "Hora", "Música"]],
	}
	var all_rows := ["Vueltas", "Bots", "Dificultad", "Olas", "Clima", "Hora", "Música", "Tiempo", "Surfistas"]
	for mode: int in want:
		menu.go_setup(mode)
		await process_frame
		var setup := menu.setup
		var has: Array[String] = []
		for title: String in all_rows:
			if not setup.find_row(title).is_empty():
				has.append(title)
		_check(setup.tab_names() == want[mode][0] and has == want[mode][1],
			"%s: pestañas %s y filas %s" % [GameSettings.MODE_NAMES[mode], str(setup.tab_names()), str(has)])
		_check(setup.get_combined_minimum_size().x <= 1280.0 and (setup.get_child(0) as Control).get_combined_minimum_size().x <= 1280.0,
			"%s entra en la pantalla" % GameSettings.MODE_NAMES[mode])
		# Cada pestaña se arma sin salirse del panel.
		for t in setup.tab_names().size():
			setup.tab = t
			for r in maxi(setup.tab_rows().size(), 1):
				setup.row = r
				setup.zone = MatchSetup.Zone.ROWS if not setup.tab_rows().is_empty() else MatchSetup.Zone.GRID
				setup.refresh_now()
				var need := setup._content.get_combined_minimum_size()
				_check(need.x <= setup._cw + 0.5 and need.y <= 560.0,
					"%s, %s (fila %d): entra en el panel (%.0f x %.0f)" % [GameSettings.MODE_NAMES[mode], setup.tab_names()[t], r, need.x, need.y])
	# Fotos: una de cada mapa, clima, hora y modo.
	var missing: Array[String] = []
	for m in TrackMap.all():
		if MenuPhotos.map(m.id) == null:
			missing.append(m.id)
	for m: Dictionary in SumoMaps.MAPS:
		if MenuPhotos.sumo_map(String(m.id)) == null:
			missing.append("sumo/" + String(m.id))
	for m: Dictionary in TrickMaps.MAPS:
		if MenuPhotos.trick_map(String(m.id)) == null:
			missing.append("trucos/" + String(m.id))
	for i in GameSettings.WEATHER_NAMES.size():
		if MenuPhotos.weather(i) == null:
			missing.append("clima %d" % i)
	for i in GameSettings.TIME_NAMES.size():
		if MenuPhotos.time(i) == null:
			missing.append("hora %d" % i)
	if MenuPhotos.open_sea() == null:
		missing.append("mar abierto")
	_check(missing.is_empty(), "hay foto de cada mapa, clima y hora (faltan: %s)" % str(missing))
	_check(MenuPhotos.map("un_mapa_que_no_existe") == null, "un mapa sin foto no rompe nada")

	# La carrera: moverse por la grilla elige el mapa, y la vista lo muestra.
	GameSettings.set_track_layout(TrackMap.index_of("tropical"))
	GameSettings.bot_count = 1
	menu.go_setup(GameSettings.GameMode.RACE)
	await process_frame
	var setup := menu.setup
	_check(setup.zone == MatchSetup.Zone.GRID and setup.tab == 0, "arranca en los mapas")
	var name_label := setup.find_child("MapName", true, false) as Label
	_check(name_label.text == "TROPICAL" and setup.find_child("Route", true, false) != null,
		"a la izquierda está el mapa elegido, con el dibujo de su recorrido")
	var blank := setup._map_picture({"name": "Nuevo", "photo": null, "map": TrackMap.for_layout(0)}, 10.0, 40.0)
	_check(blank.find_child("Route", true, false) != null and blank.find_child("Picture", true, false) == null,
		"un mapa sin foto muestra el dibujo de su recorrido")
	blank.free()
	await _key(KEY_LEFT)
	_check(GameSettings.track_layout == TrackMap.index_of("classic") and name_label.text == "ANILLO",
		"izquierda pasa al mapa de al lado y la vista cambia")
	await _key(KEY_DOWN)
	var below := GameSettings.track_layout
	# La fila de abajo empieza después de una fila entera (3 mapas por fila, o
	# 4 si hay más de 6).
	var cols := setup._grid_cols(TrackMap.count())
	_check(below == cols, "abajo pasa al mapa de la fila de abajo (%d, filas de %d)" % [below, cols])
	await _key(KEY_DOWN)
	_check(setup.zone == MatchSetup.Zone.BUTTONS and GameSettings.track_layout == below, "desde la última fila se baja a los botones")
	await _key(KEY_UP)
	await _key(KEY_UP)
	await _key(KEY_UP)
	_check(setup.zone == MatchSetup.Zone.TABS, "y desde la primera se sube a las pestañas")
	await _key(KEY_RIGHT)
	_check(setup.tab == 1 and setup.zone == MatchSetup.Zone.TABS, "ahí izquierda y derecha cambian de pestaña")
	await _key(KEY_DOWN)
	_check(setup.zone == MatchSetup.Zone.ROWS and setup.tab_rows()[setup.row].title == "Vueltas", "abajo entra a las reglas")

	# Las vueltas: las del mapa por defecto, de 1 a 30, y vuelven a las del
	# mapa al cambiar de mapa.
	GameSettings.set_track_layout(TrackMap.index_of("tropical"))
	setup.changed()
	var map_laps := GameSettings.laps_for(GameSettings.track_layout)
	_check(GameSettings.race_laps == 0 and GameSettings.race_laps_now() == map_laps and RaceConfig.from_settings().laps == map_laps,
		"por defecto la carrera tiene las vueltas del mapa (%d)" % map_laps)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	_check(GameSettings.race_laps_now() == map_laps + 2 and RaceConfig.from_settings().laps == map_laps + 2,
		"derecha suma vueltas (%d)" % GameSettings.race_laps_now())
	_check(RaceConfig.time_trial().laps == map_laps, "la contrarreloj sigue con las del mapa (los récords se comparan)")
	for i in 40:
		await _key(KEY_LEFT)
	_check(GameSettings.race_laps_now() == 1, "como mínimo 1 vuelta")
	for i in 40:
		setup.change(setup.find_row("Vueltas"), 1)
	_check(GameSettings.race_laps_now() == GameSettings.MAX_LAPS, "y como máximo %d" % GameSettings.MAX_LAPS)
	menu.set_track_layout(TrackMap.index_of("classic"))
	_check(GameSettings.race_laps == 0 and GameSettings.race_laps_now() == GameSettings.laps_for(GameSettings.track_layout),
		"al cambiar de mapa vuelven las vueltas de ese mapa")
	GameSettings.set_race_laps(GameSettings.laps_for(GameSettings.track_layout))
	_check(GameSettings.race_laps == 0, "elegir justo las del mapa es lo mismo que no elegir")
	# Los bots: una cantidad que no da la vuelta.
	await _key(KEY_DOWN)
	_check(setup.tab_rows()[setup.row].title == "Bots", "abajo pasa a los bots")
	for i in 12:
		await _key(KEY_RIGHT)
	_check(GameSettings.bot_count == GameSettings.max_bots_for(GameSettings.track_layout), "derecha sube hasta los que entran en el mapa")
	# El clima y la hora, con foto.
	await _key(KEY_E)
	_check(setup.tab_names()[setup.tab] == "Ambiente" and setup.zone == MatchSetup.Zone.ROWS, "E pasa a la pestaña siguiente")
	GameSettings.weather = GameSettings.Weather.SUNNY
	await _key(KEY_RIGHT)
	_check(GameSettings.weather == GameSettings.Weather.STORM, "derecha cambia el clima")
	var pictures := setup._content.find_children("Picture", "TextureRect", true, false).size()
	_check(pictures == GameSettings.WEATHER_NAMES.size(), "el clima se elige con fotos (%d)" % pictures)
	await _key(KEY_RIGHT)
	_check(GameSettings.weather == GameSettings.Weather.SUNNY, "y da la vuelta")
	_check("tormenta" in " ".join(setup.summary()) or "soleado" in " ".join(setup.summary()), "el resumen dice el clima (%s)" % str(setup.summary()))
	# A / ESPACIO sigue adelante hasta arrancar; B vuelve a los surfistas.
	var started := [false]
	menu.start_requested.connect(func() -> void: started[0] = true)
	await _key(KEY_SPACE)
	_check(setup.zone == MatchSetup.Zone.BUTTONS and setup.button == 1 and not started[0], "ESPACIO baja al botón de arrancar")
	await _key(KEY_LEFT)
	await _key(KEY_SPACE)
	_check(menu.screen == "players", "el botón Surfistas vuelve a los surfistas")
	menu.go_setup()
	await process_frame
	menu.setup.zone = MatchSetup.Zone.BUTTONS
	await _key(KEY_SPACE)
	_check(started[0] and menu.started_config.mode == RaceConfig.Mode.RACE, "y ¡A surfear! arranca la carrera")
	# Cada modo arranca lo suyo.
	var modes := {
		GameSettings.GameMode.TIME_TRIAL: RaceConfig.Mode.TIME_TRIAL,
		GameSettings.GameMode.TRICKS: RaceConfig.Mode.TRICKS,
		GameSettings.GameMode.SUMO: RaceConfig.Mode.SUMO,
		GameSettings.GameMode.FREE: RaceConfig.Mode.SANDBOX,
	}
	GameSettings.free_open_sea = true
	for mode: int in modes:
		menu.go_setup(mode)
		await process_frame
		await _key(KEY_ENTER)
		_check(menu.started_config.mode == modes[mode], "ENTER en %s arranca ese modo" % GameSettings.MODE_NAMES[mode])
	menu.queue_free()
	await process_frame
	InputSetup.clear_assignments()
	GameSettings.player_count = saved[0]
	GameSettings.game_mode = saved[1]
	GameSettings.set_track_layout(saved[2])
	GameSettings.race_laps = saved[3]
	GameSettings.bot_count = saved[4]
	GameSettings.weather = saved[5]
	GameSettings.time_of_day = saved[6]


## El fondo 3D del menú principal: el mar de verdad con el surfista del J1
## andando solo (dobla, derrapa, salta con trucos y no se cae), que se puede
## girar; apagado fuera del menú principal y afuera antes de abrir una partida.
func _test_backdrop() -> void:
	print("Fondo del menú:")
	var saved := [GameSettings.game_mode, GameSettings.player_count, Rider.trick_style]
	GameSettings.game_mode = GameSettings.GameMode.RACE
	GameSettings.player_count = 1
	CharacterSelect.backdrops = true
	CharacterSelect.title_home = true
	CharacterSelect.home_choice = MainMenu.Home.SOLO
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	CharacterSelect.backdrops = false
	var back := menu.backdrop
	_check(back != null and back.world == null, "el menú aparece antes que su fondo")
	for i in 8:
		await process_frame
	_check(back.built() and back.world != null and back.world.get_node_or_null("Water") is Water,
		"un par de cuadros después está el mar de verdad")
	var rider := back.rider
	var routine := back.routine
	_check(rider != null and routine != null and rider.get_node("Controller") == routine and not rider.is_human,
		"con un surfista de verdad, manejado por su rutina")
	_check(rider.visual.character.to_dict() == GameSettings.character_for(0).to_dict(), "que es el surfista del J1")
	_check(back.world.get_node_or_null("Session") == null and back.world.get_node_or_null("Views") == null
		and back.world.find_children("*", "Hud", true, false).is_empty(),
		"sin partida, sin HUD y sin vistas de jugadores")
	var signs := 0
	for label in back.world.find_children("*", "Label3D", true, false):
		if (label as Label3D).visible:
			signs += 1
	_check(signs == 0, "sin carteles (%d a la vista)" % signs)
	var audio := root.get_node("AudioManager")
	_check(not audio._in_race, "y el juego sigue en \"menú\" (el surfista no suena)")
	# La rutina: anda y, cada tanto, dobla fuerte, derrapa o salta con truco.
	routine.set_seed(7)
	var seen := {"jumps": 0, "tricks": 0, "drifts": 0, "falls": 0, "carve": 0.0, "far": 0.0, "slow": 99.0}
	rider.jumped.connect(func() -> void: seen.jumps += 1)
	rider.trick_landed.connect(func(_spins: int) -> void:
		if rider.last_landing_clean:
			seen.tricks += 1
	)
	rider.drift_started.connect(func(_side: int) -> void: seen.drifts += 1)
	rider.fell.connect(func() -> void: seen.falls += 1)
	for i in 26 * 6:
		await _wait(1.0 / 6.0)
		if routine.act == MenuSurfer.Act.CARVE:
			seen.carve = maxf(seen.carve, absf(rider.steer_amount))
		seen.far = maxf(seen.far, Vector2(rider.position.x, rider.position.z).length())
		seen.slow = minf(seen.slow, rider.speed)
	_check(routine.acts_done >= 4, "en 26 segundos hizo varias cosas (%d)" % routine.acts_done)
	_check(seen.jumps >= 1 and seen.tricks >= 1, "saltó y clavó trucos (%d saltos, %d clavados)" % [seen.jumps, seen.tricks])
	_check(seen.drifts >= 1, "derrapó (%d)" % seen.drifts)
	_check(seen.carve > 0.7, "y dobló fuerte, de las curvas que levantan agua (%.2f)" % seen.carve)
	_check(seen.falls == 0 and seen.slow > 3.0, "sin caerse ni quedarse parado (lo más lento: %.1f m/s)" % seen.slow)
	_check(seen.far < 400.0, "y sin irse lejos: da vueltas por el lugar (%.0f m)" % seen.far)
	var cam := back.world.get_node("MenuCamera") as Camera3D
	var gap := Vector2(cam.global_position.x - rider.position.x, cam.global_position.z - rider.position.z).length()
	_check(absf(gap - MenuBackdrop.DISTANCE) < 1.0, "la cámara lo acompaña de cerca (a %.1f m)" % gap)
	# Con cualquiera de los estilos de trucos cae parado.
	for style: Rider.TrickStyle in [Rider.TrickStyle.TERMINAR, Rider.TrickStyle.SOLTAR, Rider.TrickStyle.LIMPIO_JUSTO]:
		Rider.trick_style = style
		var before: int = seen.tricks
		var waited := 0.0
		while not routine._can_start(rider) and waited < 6.0:
			await _wait(0.1)
			waited += 0.1
		routine._start(MenuSurfer.Act.JUMP, rider)
		await _wait(2.6)
		_check(seen.tricks == before + 1 and seen.falls == 0 and not rider.is_fallen(),
			"clava el truco con los trucos en el estilo %d" % style)
	Rider.trick_style = saved[2]
	# Se lo puede girar: con Q / E...
	_check(is_zero_approx(back.turned()) and is_zero_approx(menu.turn_axis()), "sin tocar nada, no está girado")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_E
	press.keycode = KEY_E
	press.pressed = true
	Input.parse_input_event(press)
	menu._idle_time = 5.0
	for i in 6:
		await process_frame
	_check(is_equal_approx(menu.turn_axis(), 1.0) and back.turned() > 0.1, "manteniendo E gira (%.2f rad)" % back.turned())
	_check(menu._idle_time < 0.2, "y girarlo cuenta como tocar algo (la demo espera)")
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame
	# ...y arrastrando sobre el mar (no sobre la lista de modos).
	var turned := back.turned()
	menu._input(_mouse_button(Vector2(900.0, 300.0), true))
	menu._input(_mouse_motion(Vector2(950.0, 300.0), Vector2(50.0, 0.0)))
	_check(is_equal_approx(back.turned(), turned + 50.0 * CharacterSelect.DRAG_TURN), "arrastrando sobre el mar también (%.2f rad)" % back.turned())
	menu._input(_mouse_button(Vector2(950.0, 300.0), false))
	turned = back.turned()
	menu._input(_mouse_button(Vector2(200.0, 300.0), true))
	menu._input(_mouse_motion(Vector2(260.0, 300.0), Vector2(60.0, 0.0)))
	menu._input(_mouse_button(Vector2(260.0, 300.0), false))
	_check(is_equal_approx(back.turned(), turned), "arrastrando sobre la lista, no")
	await _wait(MenuBackdrop.TURN_HOLD + 4.5)
	_check(absf(back.turned()) < 0.02, "suelto, a los segundos vuelve solo a su lugar (%.3f rad)" % back.turned())
	# Las teclas siguen siendo del menú.
	await _key(KEY_DOWN)
	_check(menu.screen == "title" and menu.menu.home == MainMenu.Home.MULTI and is_instance_valid(rider),
		"las teclas siguen manejando el menú")
	# En los surfistas el fondo queda armado pero apagado.
	menu.go_players()
	await process_frame
	_check(not back.visible and back.world.process_mode == Node.PROCESS_MODE_DISABLED, "en las otras pantallas queda apagado (ni se dibuja ni avanza)")
	menu.go_title()
	await process_frame
	_check(back.visible and back.world.process_mode != Node.PROCESS_MODE_DISABLED, "y vuelve con el menú principal")
	_check(back.rider == rider, "con el mismo surfista, que sigue andando (no se rehace)")
	# Si el J1 cambia de surfista, el del fondo también (y sigue desde donde iba).
	var other := CharacterData.from_dict(GameSettings.character_for(0).to_dict())
	other.skin_index = 1 if other.skin_index != 1 else 2
	var where := rider.position
	back.set_surfer(other)
	_check(back.rider != null and back.rider != rider and back.rider.visual.character == other
		and back.rider.position.distance_to(where) < 0.5, "al cambiar de surfista se arma el nuevo en el mismo lugar")
	rider = back.rider
	# Al abrir una partida, se va.
	menu.start_race()
	_check(back.world == null and back.rider == null and not is_instance_valid(rider), "al abrir una partida el fondo se saca")
	_check(get_nodes_in_group("riders").is_empty(), "y no queda ningún surfista suelto")
	menu.queue_free()
	for i in 3:
		await process_frame
	GameSettings.game_mode = saved[0]
	GameSettings.player_count = saved[1]


func _mouse_button(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	ev.global_position = at
	return ev


func _mouse_motion(at: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	ev.relative = relative
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	return ev
