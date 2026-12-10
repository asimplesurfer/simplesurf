extends SceneTree
## Prueba el online contra un servidor de verdad (ver ONLINE.md): dos "compus"
## en el mismo juego se conectan por WebSocket, una arma una partida, la otra
## se une con el código y corren una carrera (largada juntas, se ven, una
## tira a la otra, llegan). Termina en "ONLINE OK" si anduvo todo.
##
## Con el servidor en la compu (en server/: npm install y npm run dev):
##   godot --headless --path . --script res://tools/online_check.gd -- --online-server=ws://127.0.0.1:8787/ws
## Contra el publicado:
##   godot --headless --path . --script res://tools/online_check.gd -- --online-server=wss://simplesurf-online.TU-SUBDOMINIO.workers.dev/ws

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, what: String) -> void:
	print(("  OK    " if cond else "  FALLA ") + what)
	if not cond:
		_fails.append(what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func _run() -> void:
	if root.get_node_or_null("AudioManager") == null:
		var audio: Node = load("res://autoload/audio_manager.gd").new()
		audio.name = "AudioManager"
		root.add_child(audio)
	GameSettings.load_settings()
	var url := OnlineConfig.server_url()
	print("Servidor: %s" % (url if url != "" else "(ninguno)"))
	if url == "":
		print("Falta --online-server=ws://...  (ver ONLINE.md)")
		quit(1)
		return
	var a := OnlineClient.new()
	a.name = "A"
	a.player_name = "Ana"
	var b := OnlineClient.new()
	b.name = "B"
	b.player_name = "Beto"
	root.add_child(a)
	root.add_child(b)
	a.go_online(url)
	b.go_online(url)
	_ok(await _until(func() -> bool: return a.is_online() and b.is_online(), 10.0), "las dos compus se conectan")
	if not _fails.is_empty():
		_end()
		return
	a.host_room(true, 4, OnlineMenu.room_info(), {"c": CharacterData.default_for_player(0).to_dict()})
	_ok(await _until(func() -> bool: return a.in_room(), 5.0), "Ana arma una partida (código %s)" % a.room_code())
	var listed := []
	b.rooms_listed.connect(func(rooms: Array) -> void: listed.assign(rooms))
	b.list_rooms()
	await _until(func() -> bool: return not listed.is_empty(), 5.0)
	var seen := listed.any(func(r: Dictionary) -> bool: return str(r.get("code", "")) == a.room_code())
	_ok(seen, "Beto la ve en la lista de partidas abiertas")
	b.join_room(a.room_code(), {"c": CharacterData.default_for_player(1).to_dict()})
	_ok(await _until(func() -> bool: return a.members().size() == 2 and b.in_room(), 5.0), "Beto se une con el código")
	# La carrera: Ana la larga (con un bot) y le manda la configuración a Beto.
	GameSettings.bot_count = 1
	var host_cfg := RaceConfig.online_race(a.members(), a.my_id)
	var got := []
	b.message.connect(func(_from: int, d: Dictionary) -> void:
		if str(d.get("k", "")) == "start":
			got.append(d))
	a.update_room({"started": true})
	a.send_all({"k": "start", "cfg": host_cfg.to_net()})
	_ok(await _until(func() -> bool: return not got.is_empty(), 5.0), "a Beto le llega la carrera")
	if not _fails.is_empty():
		_end()
		return
	var guest_cfg := RaceConfig.from_net(got[0].cfg, b.my_id)
	host_cfg.net_client = a
	guest_cfg.net_client = b
	var races: Array[RaceManager] = []
	for cfg: RaceConfig in [host_cfg, guest_cfg]:
		var scene: Node = load("res://main.tscn").instantiate()
		var race := scene.get_node("RaceManager") as RaceManager
		race.config = cfg
		root.add_child(scene)
		races.append(race)
	var ra := races[0]
	var rb := races[1]
	_ok(await _until(func() -> bool: return ra.net.started and rb.net.started, 10.0), "largan las dos")
	var both_racing := func() -> bool:
		return ra.state == RaceManager.State.RACING and rb.state == RaceManager.State.RACING
	_ok(await _until(both_racing, 6.0), "y termina la cuenta en las dos")
	await _until(func() -> bool: return false, 3.0)
	var bot_gap := ra.racers[2].global_position.distance_to(rb.racers[2].global_position)
	var ana_gap := ra.racers[0].global_position.distance_to(rb.racers[0].global_position)
	_ok(ra.racers[2].speed > 3.0 and bot_gap < 5.0, "Beto ve al bot de Ana casi donde está (%.1f m)" % bot_gap)
	_ok(ana_gap < 5.0, "y a Ana (%.1f m)" % ana_gap)
	await _until(func() -> bool: return ra.racers[0].grounded and not ra.racers[0].is_fallen(), 3.0)
	rb.racers[0].fall()
	_ok(await _until(func() -> bool: return ra.racers[0].is_fallen(), 3.0), "Beto tira a Ana y se cae en la compu de Ana")
	_ok(await _until(func() -> bool: return rb.racers[0].is_fallen(), 3.0), "y Beto la ve caída")
	ra._finish(ra.racers[0])
	_ok(await _until(func() -> bool: return rb.finished(rb.racers[0]), 3.0), "la llegada de Ana se ve en la compu de Beto")
	rb._finish(rb.racers[1])
	var both_done := func() -> bool:
		return ra.state == RaceManager.State.FINISHED and rb.state == RaceManager.State.FINISHED and rb.finished(rb.racers[2])
	_ok(await _until(both_done, 3.0), "termina en las dos (con el bot)")
	var na := ra.ranking().map(func(r: Rider) -> String: return r.display_name)
	var nb := rb.ranking().map(func(r: Rider) -> String: return r.display_name)
	_ok(na == nb, "los mismos resultados (%s / %s)" % [str(na), str(nb)])
	b.go_offline()
	_ok(await _until(func() -> bool: return a.members().size() == 1, 5.0), "si Beto se desconecta, Ana se entera")
	_end()


func _end() -> void:
	print("ONLINE OK" if _fails.is_empty() else "ONLINE FALLÓ (%d)" % _fails.size())
	quit(0 if _fails.is_empty() else 1)
