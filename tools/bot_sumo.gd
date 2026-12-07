extends SceneTree
## Sumo de bots sin pantalla, para balancear el modo y sus bots (SumoBot):
## juega una partida entera y cuenta cuánto dura cada ronda, quién la gana y
## cómo salió cada uno.
##
##   godot --headless --path . --fixed-fps 60 --script res://tools/bot_sumo.gd -- \
##       mapa=0 bots=4 nivel=1 semilla=1
##
## mapa: su lugar en SumoMaps.MAPS. nivel: 0 Fácil .. 4 Imposible; 5 mezclados.

const FPS := 60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if root.get_node_or_null("AudioManager") == null:
		var audio: Node = load("res://autoload/audio_manager.gd").new()
		audio.name = "AudioManager"
		root.add_child(audio)
	var args := {"mapa": "0", "bots": "4", "nivel": "1", "semilla": "1"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	seed(int(args.semilla))
	GameSettings.load_settings()
	GameSettings.player_count = 0
	GameSettings.sumo_map = int(args.mapa)
	GameSettings.bot_level = int(args.nivel)
	var config := RaceConfig.create(0, int(args.bots), int(args.nivel))
	config.mode = RaceConfig.Mode.SUMO
	config.sumo_map = int(args.mapa)
	var main: Node = load("res://sumo.tscn").instantiate()
	var sumo := main.get_node("Session") as SumoMatch
	sumo.config = config
	root.add_child(main)
	await process_frame
	await process_frame
	# Las funciones de abajo copian las variables sueltas: lo que cambia va acá.
	var clock := {"frames": 0, "round_start": 0}
	var lengths: Array[float] = []
	var outs := {"empujado": 0, "caído": 0, "muerte súbita": 0}
	sumo.round_started.connect(func(_n: int) -> void: clock.round_start = clock.frames)
	sumo.rider_out.connect(func(r: Rider, by: Rider) -> void:
		var how := "muerte súbita" if sumo.sudden_death else ("caído" if r.recovery_stage != Rider.RecoveryStage.STANDING and by == null else "empujado")
		if by and not sumo.sudden_death:
			var hit: Array = sumo._hits.get(r, [null, 0.0, true])
			how = "empujado" if bool(hit[2]) else "caído"
		outs[how] += 1
		print("    %5.1f s  sale %s (%s)%s  radio %.1f" % [
			float(clock.frames - clock.round_start) / FPS - SumoMatch.COUNTDOWN_TIME, r.display_name, how,
			"  por %s" % by.display_name if by else "", sumo.radius])
	)
	sumo.round_ended.connect(func(w: Rider) -> void:
		var t := float(clock.frames - clock.round_start) / FPS - SumoMatch.COUNTDOWN_TIME
		lengths.append(t)
		print("  Ronda %d: %s en %.1f s%s" % [sumo.round_number, w.display_name if w else "nadie", t,
			"  (muerte súbita)" if sumo.sudden_death else ""])
	)
	var limit := 40 * 120 * FPS
	var began := Time.get_ticks_msec()
	while sumo.state != SumoMatch.State.MATCH_END and clock.frames < limit:
		await physics_frame
		clock.frames += 1
	var frames: int = clock.frames
	print("(%.0f s de juego en %.0f s)" % [float(frames) / FPS, (Time.get_ticks_msec() - began) / 1000.0])
	var total := 0.0
	var longest := 0.0
	for t in lengths:
		total += t
		longest = maxf(longest, t)
	print("Ganó %s. Rondas: %d, promedio %.1f s, la más larga %.1f s. Partida: %.0f s." % [
		sumo.winner.display_name if sumo.winner else "nadie", lengths.size(),
		total / maxf(lengths.size(), 1.0), longest, float(frames) / FPS])
	print("Cómo salieron: %s" % str(outs))
	for r in sumo.ranking():
		print("  %-22s %d" % [r.display_name, sumo.wins_of(r)])
	quit(0)
