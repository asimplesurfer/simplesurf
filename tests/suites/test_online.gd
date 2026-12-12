extends "res://tests/test_base.gd"
## Online (ver ONLINE.md): con un servidor de mentira (tests/net/fake_hub.gd)
## que hace lo mismo que el de verdad. Las salas (armar, unirse con el código,
## la lista, salir), el menú Online y una carrera entre dos "compus" en el
## mismo juego: la largada juntos, verse el uno al otro, tirarse y llegar.

const FakeHub := preload("res://tests/net/fake_hub.gd")


func run() -> void:
	await _test_rooms()
	await _test_menu()
	await _test_config()
	await _test_race()
	await _test_left()


## Espera a que las compus de mentira se manden todo (unos cuadros).
func _settle(frames: int = 4) -> void:
	for i in frames:
		await process_frame


func _two(hub: RefCounted, a_name: String = "Ana", b_name: String = "Beto") -> Array[OnlineClient]:
	var a: OnlineClient = hub.client(root, a_name)
	var b: OnlineClient = hub.client(root, b_name)
	a.go_online()
	b.go_online()
	await _settle()
	return [a, b]


func _test_rooms() -> void:
	print("Online: salas:")
	var hub := FakeHub.new()
	var ab := await _two(hub)
	var a := ab[0]
	var b := ab[1]
	_check(a.is_online() and b.is_online() and a.my_id != b.my_id and a.my_id > 0, "las dos compus se conectan, cada una con su número")
	var no_server := OnlineClient.new()
	root.add_child(no_server)
	_check(OnlineConfig.SERVER == "" or OnlineConfig.available(), "sin servidor puesto, el juego sabe que no hay")
	if not OnlineConfig.available():
		_check(not no_server.go_online() and no_server.last_error == "no_server", "sin servidor no se conecta y avisa por qué")
		_check("ONLINE.md" in OnlineClient.error_text("no_server"), "y el aviso dice dónde está explicado")
	no_server.queue_free()
	a.host_room(true, 4, {"map": "tropical", "map_name": "Tropical"}, {"c": {}})
	await _settle()
	_check(a.in_room() and a.is_host() and a.room_code().length() == 4, "armar una partida da un código de 4 números (%s)" % a.room_code())
	var listed := []
	b.rooms_listed.connect(func(rooms: Array) -> void: listed.assign(rooms))
	b.list_rooms()
	await _settle()
	_check(listed.size() == 1 and str(listed[0].host) == "Ana" and int(listed[0].people) == 1,
		"la partida abierta aparece en la lista, con quién la armó (%s)" % str(listed))
	var errors := []
	b.failed.connect(func(what: String) -> void: errors.append(what))
	b.join_room("0000", {})
	await _settle()
	_check(errors == ["no_room"] and not b.in_room(), "un código que no existe avisa que no hay partida")
	b.join_room(a.room_code(), {"c": {"hair": 2}})
	await _settle()
	_check(b.in_room() and a.members().size() == 2 and b.members().size() == 2 and a.room == b.room,
		"con el código se une, y los dos ven la misma sala")
	_check(a.member_name(b.my_id) == "Beto" and int(a.member(b.my_id).data.c.hair) == 2,
		"la sala tiene el nombre y el surfista de cada uno")
	var got := []
	a.message.connect(func(from: int, d: Dictionary) -> void: got.append([from, d]))
	b.send_to(a.my_id, {"k": "hola"})
	await _settle()
	_check(got.size() == 1 and int(got[0][0]) == b.my_id and str(got[0][1].k) == "hola", "los mensajes llegan a quien van")
	var closed := []
	b.room_closed.connect(func(why: String) -> void: closed.append(why))
	a.leave_room()
	await _settle()
	_check(not b.in_room() and closed == ["host_left"], "si se va quien la armó, la sala se cierra para todos")
	_check(OnlineClient.clean_name("  Ana   ★ la  ") == "Ana la" and OnlineClient.clean_name("") == "Surfista"
		and OnlineClient.clean_name("x".repeat(30)).length() == OnlineClient.NAME_MAX,
		"los nombres quedan con letras de la fuente, sin espacios de más y cortos")
	a.queue_free()
	b.queue_free()
	hub.shutdown()
	await process_frame


func _test_menu() -> void:
	print("Online: menú:")
	var saved := [GameSettings.game_mode, GameSettings.online_name, GameSettings.track_layout, GameSettings.bot_count,
		GameSettings.online_open]
	var hub := FakeHub.new()
	var a: OnlineClient = hub.client(root, "Ana")
	CharacterSelect.title_home = true
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	menu.online_client = a
	root.add_child(menu)
	await process_frame
	await process_frame
	_check("MULTIJUGADOR" in menu.menu.shown_rows(), "en el inicio está Multijugador")
	menu.choose_home(MainMenu.Home.MULTI)
	await process_frame
	_check(menu.screen == "online" and menu.online.step == OnlineMenu.Step.NAME,
		"al elegir Online, primero pide el nombre")
	var edit := menu.online.find_child("NameEdit", true, false) as LineEdit
	_check(edit != null, "hay dónde escribirlo")
	if edit == null:
		menu.queue_free()
		return
	edit.text = "Ana la Brava"
	await _key(KEY_ENTER)
	_check(GameSettings.online_name == "Ana la Brava", "ENTER guarda el nombre")
	_check(menu.screen == "players" and menu.cards.size() == 1, "y sigue a elegir el surfista (uno solo)")
	await _key(KEY_SPACE)
	await _key(KEY_ENTER)
	await _settle()
	_check(menu.screen == "online" and menu.online.step == OnlineMenu.Step.LOBBY and a.is_online(),
		"con el surfista elegido, a la lista de partidas (y ya conectado)")
	# Otra compu arma una partida abierta: aparece en la lista.
	var b: OnlineClient = hub.client(root, "Beto")
	b.go_online()
	await _settle()
	b.host_room(true, 4, OnlineMenu.room_info(), {"c": {}})
	await _wait(OnlineMenu.LIST_EVERY + 0.2)
	_check(menu.online.rooms.size() == 1, "la lista muestra la partida abierta de otra compu")
	b.leave_room()
	await _wait(OnlineMenu.LIST_EVERY + 0.2)
	_check(menu.online.rooms.is_empty(), "y deja de mostrarla cuando se cierra")
	# Unirse con un código que no existe: avisa.
	menu.online.column = 0
	menu.online.option = 0
	menu.online.move(Vector2i(0, 1))
	menu.online.accept()
	await process_frame
	_check(menu.online.step == OnlineMenu.Step.CODE, "Unirse con código pide el código")
	for k in [KEY_1, KEY_2, KEY_3, KEY_4]:
		await _key(k)
	_check(menu.online.code_text() == "1234", "se escriben los 4 números (%s)" % menu.online.code_text())
	await _key(KEY_BACKSPACE)
	await _key(KEY_9)
	_check(menu.online.code_text() == "1239", "BORRAR borra el último")
	await _key(KEY_ENTER)
	await _settle()
	_check(menu.online.step == OnlineMenu.Step.CODE and "No hay" in menu.online.notice,
		"un código que no existe: sigue ahí y avisa (%s)" % menu.online.notice)
	await _key(KEY_ESCAPE)
	_check(menu.online.step == OnlineMenu.Step.LOBBY, "ESC vuelve a la lista")
	# Crear partida: la pantalla de la partida, modo Online.
	menu.online.column = 0
	menu.online.option = 0
	menu.online.accept()
	await process_frame
	_check(menu.screen == "setup" and menu.setup.mode == GameSettings.GameMode.ONLINE, "Crear partida abre la pantalla de la partida")
	var has: Array[String] = []
	for title: String in ["Vueltas", "Bots", "Dificultad", "Olas", "Partida", "Clima", "Hora", "Música"]:
		if not menu.setup.find_row(title).is_empty():
			has.append(title)
	_check(menu.setup.tab_names() == ["Mapa", "Reglas", "Ambiente"]
		and has == ["Vueltas", "Bots", "Dificultad", "Partida", "Clima", "Hora", "Música"],
		"con mapa, vueltas, bots, si es abierta o privada y el ambiente (%s)" % str(has))
	GameSettings.online_open = false
	GameSettings.bot_count = 1
	menu.setup.start()
	await _settle()
	_check(menu.screen == "online" and menu.online.step == OnlineMenu.Step.ROOM and a.in_room() and a.is_host(),
		"Crear partida arma la sala")
	_check(not bool(a.room.open) and int(a.room.max) == RaceConfig.online_capacity(GameSettings.track_layout),
		"privada, y entran los que entran en el mapa (%d)" % int(a.room.max))
	var code := menu.online.find_child("Code", true, false) as Label
	_check(code != null and code.text == a.room_code(), "la sala muestra el código grande")
	# Se une otra compu (con su propio menú).
	b.join_room(a.room_code(), {"c": GameSettings.character_for(0).to_dict()})
	await _settle()
	_check(a.members().size() == 2 and menu.online.find_child("Buttons", true, false) != null, "se une la otra compu y se ve en la sala")
	var menu_b: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu_b.auto_start = false
	menu_b.online_client = b
	CharacterSelect.open_online = true
	root.add_child(menu_b)
	await _settle()
	_check(menu_b.screen == "online" and menu_b.online.step == OnlineMenu.Step.ROOM,
		"la otra compu, al volver al menú, va derecho a la sala")
	var started := [false, false]
	menu.start_requested.connect(func() -> void: started[0] = true)
	menu_b.start_requested.connect(func() -> void: started[1] = true)
	menu.online.start()
	await _settle()
	_check(started[0] and started[1], "quien armó la partida la larga, y arranca en las dos compus")
	var ca := menu.started_config
	var cb := menu_b.started_config
	_check(ca != null and cb != null and ca.online and cb.online and ca.slots.size() == cb.slots.size()
		and ca.layout == cb.layout and ca.laps == cb.laps, "las dos con la misma carrera")
	if ca and cb:
		_check(ca.my_id == a.my_id and cb.my_id == b.my_id and ca.host_id == a.my_id and cb.host_id == a.my_id,
			"cada una sabe cuál es y quién la armó")
		_check(bool(a.room.started), "la sala queda en carrera (no se puede entrar)")
	menu.queue_free()
	menu_b.queue_free()
	a.queue_free()
	b.queue_free()
	hub.shutdown()
	await process_frame
	GameSettings.game_mode = saved[0]
	GameSettings.online_name = saved[1]
	GameSettings.set_track_layout(saved[2])
	GameSettings.bot_count = saved[3]
	GameSettings.online_open = saved[4]
	GameSettings.save_settings()
	InputSetup.clear_assignments()


func _test_config() -> void:
	print("Online: la carrera que viaja:")
	var saved := [GameSettings.bot_count, GameSettings.track_layout]
	GameSettings.set_track_layout(TrackMap.default_index())
	GameSettings.bot_count = 2
	var c1 := CharacterData.new()
	c1.apply_preset(1)
	var members := [
		{"id": 7, "name": "Ana", "data": {"c": c1.to_dict()}},
		{"id": 9, "name": "Beto", "data": {"c": {"hair": 9999, "skin": -4}}},
	]
	var host := RaceConfig.online_race(members, 7)
	var humans := host.slots.filter(func(s: RacerSlot) -> bool: return s.kind == RacerSlot.Kind.HUMAN)
	var bots := host.slots.filter(func(s: RacerSlot) -> bool: return s.kind == RacerSlot.Kind.BOT)
	_check(humans.size() == 2 and bots.size() == mini(2, RaceConfig.online_capacity(host.layout) - 2),
		"las personas de la sala y los bots que entran")
	_check(host.slots[0].net_owner == 7 and host.slots[0].player_index == 0 and host.slots[1].net_owner == 9
		and host.slots[1].player_index == -1 and bots.all(func(s: RacerSlot) -> bool: return s.net_owner == 7),
		"cada uno con su compu (los bots, la de quien la armó)")
	_check(host.slots[0].character.to_dict() == c1.to_dict(), "cada persona con su surfista")
	var hair_options: Array = CharacterData.FIELDS["hair"][1]
	_check(host.slots[1].character.get_option("hair") < hair_options.size(), "un surfista con opciones que no existen no rompe nada")
	var net := JSON.parse_string(JSON.stringify(host.to_net())) as Dictionary
	var guest := RaceConfig.from_net(net, 9)
	_check(guest != null and guest.slots.size() == host.slots.size() and guest.layout == host.layout
		and guest.laps == host.laps and guest.weather == host.weather and guest.host_id == 7,
		"la otra compu arma la misma carrera")
	if guest:
		var same := true
		for i in guest.slots.size():
			var x := host.slots[i]
			var y := guest.slots[i]
			same = same and x.kind == y.kind and x.display_name == y.display_name and x.net_owner == y.net_owner \
				and x.character.to_dict() == y.character.to_dict()
		_check(same, "con los mismos surfistas, nombres y compus")
		_check(guest.slots[1].player_index == 0 and guest.slots[0].player_index == -1 and guest.is_remote(guest.slots[0])
			and not guest.is_remote(guest.slots[1]), "y desde ahí, el suyo es el de esa compu")
	net["map"] = "un mapa que no existe"
	_check(RaceConfig.from_net(net, 9) == null, "si el mapa no está en este juego (otra versión), no arranca")
	GameSettings.bot_count = saved[0]
	GameSettings.set_track_layout(saved[1])


## Dos compus en el mismo juego: una armó la partida (Ana, con un bot) y la
## otra (Beto) se unió. Devuelve [escena de Ana, de Beto, cliente A, cliente B].
func _race_pair(hub: RefCounted, bots: int) -> Array:
	var ab := await _two(hub)
	var a := ab[0]
	var b := ab[1]
	a.host_room(false, 4, {}, {"c": CharacterData.default_for_player(0).to_dict()})
	await _settle()
	b.join_room(a.room_code(), {"c": CharacterData.default_for_player(1).to_dict()})
	await _settle()
	var saved := GameSettings.bot_count
	GameSettings.bot_count = bots
	var host_cfg := RaceConfig.online_race(a.members(), a.my_id)
	GameSettings.bot_count = saved
	var guest_cfg := RaceConfig.from_net(JSON.parse_string(JSON.stringify(host_cfg.to_net())), b.my_id)
	host_cfg.net_client = a
	guest_cfg.net_client = b
	var scenes := []
	for cfg: RaceConfig in [host_cfg, guest_cfg]:
		var scene: Node = load("res://main.tscn").instantiate()
		(scene.get_node("RaceManager") as RaceManager).config = cfg
		root.add_child(scene)
		scenes.append(scene)
	await process_frame
	return [scenes[0], scenes[1], a, b]


func _test_race() -> void:
	print("Online: carrera entre dos compus:")
	var hub := FakeHub.new()
	var pair := await _race_pair(hub, 1)
	var race_a := (pair[0] as Node).get_node("RaceManager") as RaceManager
	var race_b := (pair[1] as Node).get_node("RaceManager") as RaceManager
	_check(race_a.net != null and race_b.net != null and race_a.racers.size() == 3 and race_b.racers.size() == 3,
		"las dos carreras son online, con 2 personas y 1 bot")
	var ana_a := race_a.racers[0]
	var beto_a := race_a.racers[1]
	var bot_a := race_a.racers[2]
	var ana_b := race_b.racers[0]
	var beto_b := race_b.racers[1]
	var bot_b := race_b.racers[2]
	_check(ana_a.net == null and ana_a.is_human and beto_a.net != null and beto_a.remote_person and not beto_a.is_human
		and bot_a.net == null and bot_b.net != null and ana_b.net != null and beto_b.net == null and beto_b.is_human,
		"en cada compu, el suyo se maneja ahí y los demás se ven (los bots, en la de Ana)")
	_check(race_a.humans().size() == 1 and race_b.humans().size() == 1, "una pantalla por compu")
	_check(beto_a.find_child("NameTag", false, false) != null and bot_a.find_child("NameTag", false, false) == null,
		"arriba de la otra persona se ve su nombre")
	var waves := (pair[0] as Node).get_node("WaveManager") as WaveManager
	_check(waves.fixed_waves, "el mar es el de la contrarreloj (las mismas olas en todas las compus)")
	await _settle(10)
	_check(race_a.net.started and race_b.net.started, "cuando cargaron las dos, se da la largada en las dos")
	_check(race_a.state == RaceManager.State.COUNTDOWN and race_b.state == RaceManager.State.COUNTDOWN, "y empieza la cuenta")
	await _wait(race_a.countdown_time + 0.3)
	_check(race_a.state == RaceManager.State.RACING and race_b.state == RaceManager.State.RACING
		and absf(race_a.race_time - race_b.race_time) < 0.2, "largan juntas (%.2f y %.2f s)" % [race_a.race_time, race_b.race_time])
	await _wait(2.0)
	var gap_ana := ana_a.global_position.distance_to(ana_b.global_position)
	var gap_bot := bot_a.global_position.distance_to(bot_b.global_position)
	_check(bot_a.speed > 3.0 and gap_bot < 4.0, "la otra compu ve al bot casi donde está (%.1f m, a %.1f m/s)" % [gap_bot, bot_a.speed])
	_check(ana_b.net.sample_count() > 10 and gap_ana < 4.0, "y a la persona también (%.1f m)" % gap_ana)
	# Beto tira a Ana (un derrape en la compu de Beto): la tira la compu de Ana.
	await _wait_grounded(ana_a, 3.0)
	ana_b.fall()
	await _settle(4)
	_check(ana_a.is_fallen(), "si en una compu tiran al de otra, se cae en la suya")
	await _wait(0.4)
	_check(ana_b.is_fallen(), "y la otra compu lo ve caído")
	# Llegadas: cada compu avisa la de los suyos, con su tiempo.
	race_a._finish(ana_a)
	await _settle()
	_check(race_b.finished(ana_b) and is_equal_approx(float(race_b.finish_times[ana_b]), float(race_a.finish_times[ana_a])),
		"la llegada de Ana se ve en la otra compu, con el mismo tiempo")
	_check(race_a.state == RaceManager.State.RACING, "la carrera espera a la otra persona")
	race_b._finish(beto_b)
	await _settle()
	_check(race_a.state == RaceManager.State.FINISHED and race_b.state == RaceManager.State.FINISHED,
		"llegaron las dos personas: termina en las dos compus")
	await _settle()
	var names_a := race_a.ranking().map(func(r: Rider) -> String: return r.display_name)
	var names_b := race_b.ranking().map(func(r: Rider) -> String: return r.display_name)
	_check(names_a == names_b and race_b.finished(bot_b), "los mismos resultados en las dos (%s / %s)" % [str(names_a), str(names_b)])
	# La pausa es de todos: la pone Beto y se pausa en las dos compus (en la
	# de Ana dice quién la puso); la saca cualquiera (acá Ana) y sigue en las dos.
	race_b.toggle_pause()
	await _settle()
	_check(root.get_tree().paused and race_b.pause_menu.is_open() and race_a.pause_menu != null and race_a.pause_menu.is_open(),
		"online, la pausa de uno pausa a todos")
	var by_a := race_a.pause_menu.find_child("PausedBy", true, false) as Label if race_a.pause_menu else null
	var by_b := race_b.pause_menu.find_child("PausedBy", true, false) as Label
	_check(by_a != null and by_a.visible and by_a.text == "Pausa puesta por Beto" and not by_b.visible,
		"y a la otra le dice quién la puso (%s)" % (by_a.text if by_a else "-"))
	_check(race_a.net.paused_by == race_a.net.peers().filter(func(p: int) -> bool: return p != race_a.net.my_id)[0],
		"(y sabe que fue la otra compu)")
	race_a.toggle_pause()
	await _settle()
	_check(not root.get_tree().paused and not race_a.pause_menu.is_open() and not race_b.pause_menu.is_open(),
		"la saca cualquiera (Ana) y sigue en las dos")
	_check(race_a.net.paused_by == 0 and race_b.net.paused_by == 0, "y ya nadie la tiene puesta")
	# Si se va quien la puso, se saca sola.
	race_b.toggle_pause()
	await _settle()
	_check(race_a.pause_menu.is_open(), "(Beto la pone de nuevo)")
	race_b.net._on_left(race_b.net.my_id)
	race_a.net._on_left(race_b.net.my_id)
	await _settle()
	_check(not race_a.pause_menu.is_open(), "si se va quien la puso, se saca")
	if race_b.pause_menu.is_open():
		race_b.pause_menu.close(false)
	await _settle()
	for scene: Node in [pair[0], pair[1]]:
		scene.queue_free()
	(pair[2] as Node).queue_free()
	(pair[3] as Node).queue_free()
	hub.shutdown()
	await _settle()


func _wait_grounded(r: Rider, seconds: float) -> void:
	for i in int(seconds * FPS):
		if r.grounded and not r.is_fallen():
			return
		await process_frame


## Se va una compu en plena carrera: sus surfistas desaparecen y no se la espera.
func _test_left() -> void:
	print("Online: se va alguien:")
	var hub := FakeHub.new()
	var pair := await _race_pair(hub, 0)
	var race_a := (pair[0] as Node).get_node("RaceManager") as RaceManager
	var race_b := (pair[1] as Node).get_node("RaceManager") as RaceManager
	await _settle(10)
	race_a.skip_countdown()
	race_b.skip_countdown()
	await _wait(0.5)
	var beto_a := race_a.racers[1]
	race_a._finish(race_a.racers[0])
	await _settle()
	_check(race_a.state == RaceManager.State.RACING, "con Beto corriendo, la carrera lo espera")
	var b := pair[3] as OnlineClient
	var closed := []
	b.room_closed.connect(func(why: String) -> void: closed.append(why))
	b.link.call("drop")
	await _settle()
	_check(beto_a.net.gone and not beto_a.visible and beto_a.sidelined, "se cortó la compu de Beto: su surfista desaparece")
	_check(race_a.state == RaceManager.State.FINISHED, "y la carrera ya no lo espera")
	_check(closed == ["offline"] and race_b.net.closed, "en la compu de Beto se avisa que se cortó")
	for scene: Node in [pair[0], pair[1]]:
		scene.queue_free()
	(pair[2] as Node).queue_free()
	(pair[3] as Node).queue_free()
	hub.shutdown()
	await _settle()
