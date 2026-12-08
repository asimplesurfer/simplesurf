extends "res://tests/test_base.gd"
## Modo sumo (SumoMatch): el corral y su soga, los choques de pelea, las
## rondas, la muerte súbita, los dos mapas, los bots (SumoBot) y el menú.

var _m: Node
var _sumo: SumoMatch
var _world: SumoWorld
## Lo que fue avisando la partida: [quién salió, quién lo sacó], el que ganó
## cada ronda (null: nadie) y el que ganó la partida.
var _outs: Array = []
var _rounds: Array = []
var _ended: Array = []
var _shrinks: int = 0


func run() -> void:
	print("Modo sumo:")
	var saved := [GameSettings.player_count, GameSettings.sumo_map, GameSettings.sumo_riders, GameSettings.bot_level]
	# Nadie aprieta nada: los surfistas avanzan solos.
	_set_action(&"p1_down", false)
	await process_frame

	_test_config()
	await _test_start()
	await _test_rope()
	await _test_rounds()
	await _test_bumps()
	await _test_corral()
	await _test_islet()
	await _test_bots()
	await _test_menu()

	await _close()
	GameSettings.player_count = saved[0]
	GameSettings.sumo_map = saved[1]
	GameSettings.sumo_riders = saved[2]
	GameSettings.bot_level = saved[3]


# ---------------------------------------------------------------- ayudas

## Abre el modo sumo con `people` personas y los bots que falten hasta `total`
## (people = 0: solo bots), en el mapa `map`, en la cuenta regresiva.
func _open(people: int, total: int, map: int = 0, level: int = 1) -> void:
	await _close()
	GameSettings.player_count = maxi(people, 1)
	GameSettings.sumo_map = map
	GameSettings.bot_level = level
	var config: RaceConfig
	if people == 0:
		config = RaceConfig.create(0, total, level)
		config.mode = RaceConfig.Mode.SUMO
		config.sumo_map = map
	else:
		config = RaceConfig.sumo(total)
	_m = load("res://sumo.tscn").instantiate()
	(_m.get_node("Session") as GameSession).config = config
	root.add_child(_m)
	await process_frame
	await process_frame
	_sumo = _m.get_node("Session") as SumoMatch
	_world = _m.get_node("World") as SumoWorld
	_water = _m.get_node("Water") as Water
	_rider = _sumo.racers[0]
	_outs.clear()
	_rounds.clear()
	_ended.clear()
	_shrinks = 0
	_sumo.rider_out.connect(func(r: Rider, by: Rider) -> void: _outs.append([r, by]))
	_sumo.round_ended.connect(func(w: Rider) -> void: _rounds.append(w))
	_sumo.match_ended.connect(func(w: Rider) -> void: _ended.append(w))
	_sumo.corral_shrinking.connect(func() -> void: _shrinks += 1)


func _close() -> void:
	if _m:
		_m.queue_free()
		_m = null
		_rider = null
		await process_frame
		await process_frame


## Termina la cuenta regresiva y deja a todos quietos cerca del centro, sin
## manejar (cada prueba mueve a los que le hacen falta).
func _fight() -> void:
	_sumo.skip_countdown()
	_park(_sumo.racers)
	await process_frame


## Deja a `riders` quietos y sin manejar, en ronda cerca del centro.
func _park(riders: Array) -> void:
	_sumo._fight_time = 0.0
	var base := (_sumo.rock.radius + 5.0) if _sumo.rock else 5.0
	for i in riders.size():
		var r: Rider = riders[i]
		var a := TAU * float(i) / maxf(riders.size(), 1.0) + 0.4
		var at := Vector3(cos(a), 0.0, sin(a)) * base
		_put(r, at, at * 2.0)
		r.controls_locked = true


## Deja a `r` parado sobre la tabla en `at`, mirando hacia `to` y a `speed`.
func _put(r: Rider, at: Vector3, to: Vector3, speed: float = 0.0) -> void:
	var d := to - at
	_sumo._place(r, at, atan2(-d.x, -d.z))
	r.set_recovery_stage(Rider.RecoveryStage.STANDING)
	r.speed = speed


## Hasta dónde se puede llegar ahora (m desde el centro): ahí está la soga.
func _limit() -> float:
	return _sumo.radius - SumoMatch.EDGE_MARGIN


func _from_center(r: Rider) -> float:
	return Vector2(r.position.x, r.position.z).length()


## Saca a `r` del corral como en el juego: `by` lo acaba de chocar y llega a
## la soga resbalando (por el lado `out`).
func _throw_out(r: Rider, by: Rider, out: Vector3) -> void:
	_put(r, out * (_limit() - 2.0), out * 100.0)
	_sumo._on_hit(r, by, true)
	r.shove = out * 9.0


func _hud(i: int) -> Hud:
	return (_m.get_node("Views") as SplitScreen).huds[i]


# ---------------------------------------------------------------- pruebas

func _test_config() -> void:
	var names := SumoMaps.names()
	_check(names.size() == 2 and names[0] == "Mar abierto" and names[1] == "El islote",
		"el sumo tiene dos mapas: Mar abierto y El islote")
	GameSettings.player_count = 1
	var one := RaceConfig.sumo(1)
	_check(one.mode == RaceConfig.Mode.SUMO and one.slots.size() == 2, "con una persona sola, por lo menos un bot (2 en el corral)")
	_check(RaceConfig.sumo(20).slots.size() == 8, "como mucho 8 en el corral")
	_check(one.sumo_wins == 3, "gana la partida el primero que gana 3 rondas")
	GameSettings.player_count = 4
	var four := RaceConfig.sumo(2)
	var people := 0
	for slot in four.slots:
		if slot.kind == RacerSlot.Kind.HUMAN:
			people += 1
	_check(four.slots.size() == 4 and people == 4, "nunca menos surfistas que personas (4 personas: 4)")
	GameSettings.player_count = 2
	var mixed := RaceConfig.sumo(8)
	people = 0
	for slot in mixed.slots:
		if slot.kind == RacerSlot.Kind.HUMAN:
			people += 1
	_check(mixed.slots.size() == 8 and people == 2, "2 personas y 8 en el corral: 6 bots")
	GameSettings.player_count = 1
	# Las opciones del sumo se guardan.
	var was := [GameSettings.sumo_map, GameSettings.sumo_riders]
	GameSettings.sumo_map = 1
	GameSettings.sumo_riders = 6
	GameSettings.save_settings()
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.PATH)
	_check(int(cfg.get_value("sumo", "map", -1)) == 1 and int(cfg.get_value("sumo", "riders", -1)) == 6,
		"el mapa y cuántos surfistas se guardan")
	GameSettings.sumo_map = was[0]
	GameSettings.sumo_riders = was[1]
	GameSettings.save_settings()
	GameSettings.player_count = 1
	# El bot de carrera sigue siendo el de siempre: el del sumo es otro.
	var plain := GameSession.new()
	var bot := plain._make_bot(RaceConfig.create(0, 1, 1).slots[0])
	_check(bot is AIController, "fuera del sumo los bots son los de carrera")
	bot.free()
	plain.free()


func _test_start() -> void:
	await _open(1, 4)
	_check(_sumo.racers.size() == 4 and _sumo.humans().size() == 1, "1 persona y 3 bots en el corral")
	var sumo_bots := 0
	var race_bots := 0
	var inside := true
	var inward := true
	var one_charge := true
	var locked := true
	for r in _sumo.racers:
		var c := r.get_node("Controller")
		if c is SumoBot:
			sumo_bots += 1
		if c is AIController:
			race_bots += 1
		if _sumo.room_at(r.position) < 3.0:
			inside = false
		if r.forward().dot(-r.position.normalized()) < 0.3:
			inward = false
		if r.turbo_charges() != 1:
			one_charge = false
		if not r.controls_locked or not r.sumo_bumps:
			locked = false
	_check(sumo_bots == 3 and race_bots == 0, "los bots del sumo son SumoBot, no el bot de carrera (%d y %d)" % [sumo_bots, race_bots])
	_check(_sumo.state == SumoMatch.State.COUNTDOWN and locked, "arranca con cuenta regresiva y todos quietos")
	_check(inside and inward, "salen en ronda adentro del corral, mirando hacia adentro")
	_check(one_charge, "cada uno empieza la ronda con una carga de turbo")
	_check(_world.buoy_count >= 8 and _world.float_count >= _world.buoy_count, "el corral tiene sus boyas y su corchera (%d y %d)" % [_world.buoy_count, _world.float_count])
	var boats_out := _world.boats.size() == SumoWorld.BOATS
	for boat in _world.boats:
		if Vector2(boat.position.x, boat.position.z).length() < _sumo.start_radius + 6.0:
			boats_out = false
	_check(boats_out, "los botes con público quedan afuera del corral")
	_check(not (_m.get_node("WaveManager") as WaveManager).enabled, "sin olas grandes")
	await _wait(0.2)
	_check(_hud(0)._lap_label.text.contains("RONDA 1") and _hud(0)._lap_label.text.contains("QUEDAN 4"),
		"el HUD dice la ronda y cuántos quedan (%s)" % _hud(0)._lap_label.text.replace("\n", " / "))
	_sumo.skip_countdown()
	var free := true
	for r in _sumo.racers:
		if r.controls_locked:
			free = false
	_check(_sumo.state == SumoMatch.State.FIGHT and free, "terminada la cuenta, a pelear")


## La soga: solo, rebota; empujado o caído, afuera.
func _test_rope() -> void:
	await _open(3, 3)
	await _fight()
	var p1 := _sumo.racers[0]
	var p2 := _sumo.racers[1]
	var p3 := _sumo.racers[2]
	var x := Vector3.RIGHT
	var z := Vector3.BACK
	# Solo y a fondo contra la soga.
	_put(p1, x * (_limit() - 8.0), x * 100.0, 13.0)
	p1.controls_locked = false
	var least := INF
	for i in int(4.0 * FPS):
		await process_frame
		least = minf(least, _sumo.room_at(p1.position))
	_check(_sumo.is_alive(p1) and least > -0.05 and least < 0.5, "yendo solo contra la soga, rebota: no sale (llegó a %.2f m)" % least)
	_check(p1.speed > 6.0 and not p1.is_fallen(), "y no se traba ni se cae: sigue andando pegado al borde (%.1f m/s)" % p1.speed)
	_park([p1])
	# Resbalando, pero sin que nadie lo haya chocado.
	_put(p3, -z * (_limit() - 2.0), -z * 100.0)
	p3.shove = -z * 9.0
	await _wait(0.8)
	_check(_sumo.is_alive(p3) and _sumo.room_at(p3.position) > -0.05, "resbalando sin que lo hayan chocado, la soga lo frena")
	# Lo chocaron hace rato.
	_put(p3, -z * (_limit() - 2.0), -z * 100.0)
	_sumo._hits[p3] = [p1, _sumo._time - SumoMatch.PUSH_WINDOW - 0.5, true]
	p3.shove = -z * 9.0
	await _wait(0.8)
	_check(_sumo.is_alive(p3), "con un choque viejo tampoco sale")
	# Lo chocaron recién, pero llega a la soga casi sin empuje.
	_put(p3, -z * (_limit() - 2.5), -z * 100.0)
	_sumo._on_hit(p3, p1, true)
	p3.shove = -z * 6.0
	await _wait(1.2)
	_check(_sumo.is_alive(p3) and _sumo.room_at(p3.position) < 0.3, "empujado despacito llega a la soga y no sale")
	_check(_outs.is_empty(), "hasta acá nadie quedó afuera")
	# Empujado en serio: afuera.
	_sumo._fight_time = 0.0
	_throw_out(p2, p1, z)
	await _wait(0.7)
	_check(not _sumo.is_alive(p2) and p2.sidelined and p2.is_fallen(), "empujado contra la soga: queda afuera de la ronda, en el agua")
	_check(_from_center(p2) > _sumo.radius, "del otro lado de las boyas (a %.1f m del centro, radio %.1f)" % [_from_center(p2), _sumo.radius])
	_check(_outs.size() == 1 and _outs[0][0] == p2 and _outs[0][1] == p1, "y se le anota al que lo chocó")
	await _wait(0.2)
	_check(_hud(1)._lap_label.text.contains("AFUERA") and _hud(0)._lap_label.text.contains("QUEDAN 2"),
		"su HUD le avisa que está afuera, y a los demás, que quedan 2")
	var overview := _m.get_node("Overview") as SumoOverview
	_check(overview.watching(p2) and not overview.watching(p1), "su pantalla pasa a la vista general del corral")
	# Caído (lo volteó un derrape) que llega a la soga: afuera.
	_sumo._fight_time = 0.0
	_put(p3, -z * (_limit() - 0.4), -z * 100.0)
	p1.drift_hit.emit(p3)
	p3.fall()
	p3.shove = -z * 3.0
	await _wait(0.8)
	_check(not _sumo.is_alive(p3) and _outs.size() == 2 and _outs[1][1] == p1, "caído que llega a la soga: afuera (y se le anota al que lo volteó)")
	_check(_rounds.size() == 1 and _rounds[0] == p1 and _sumo.wins_of(p1) == 1, "el último que queda adentro gana la ronda")
	_check(_sumo.state == SumoMatch.State.ROUND_END and p1.race_finished, "y festeja")


## Varias rondas, el empate y el final de la partida.
func _test_rounds() -> void:
	# (Sigue la partida de _test_rope: terminó la ronda 1, la ganó p1.)
	var p1 := _sumo.racers[0]
	var p2 := _sumo.racers[1]
	var p3 := _sumo.racers[2]
	var z := Vector3.BACK
	var overview := _m.get_node("Overview") as SumoOverview
	await _wait(SumoMatch.ROUND_END_TIME + 0.3)
	var back := true
	for r in _sumo.racers:
		if r.sidelined or r.is_fallen() or not _sumo.is_alive(r) or _sumo.room_at(r.position) < 3.0 or r.race_finished:
			back = false
	_check(_sumo.round_number == 2 and _sumo.state == SumoMatch.State.COUNTDOWN, "después viene la ronda 2, con su cuenta regresiva")
	_check(back, "con todos de vuelta adentro, parados")
	_check(not overview.watching(p2), "y cada uno con su cámara de siempre")
	_check(is_equal_approx(_sumo.radius, _sumo.start_radius), "el corral vuelve a su tamaño")
	# Los dos últimos salen a la vez: nadie gana.
	await _fight()
	_throw_out(p3, p1, Vector3.RIGHT)
	await _wait(0.7)
	_throw_out(p1, p2, z)
	_throw_out(p2, p1, -z)
	await _wait(0.7)
	_check(_rounds.size() == 2 and _rounds[1] == null, "si los últimos salen a la vez, nadie gana la ronda")
	_check(_sumo.wins_of(p1) == 1 and _sumo.wins_of(p2) == 0 and _sumo.wins_of(p3) == 0, "y no se le anota a nadie")
	await _wait(SumoMatch.ROUND_END_TIME + 0.3)
	_check(_sumo.round_number == 3 and _sumo.alive.size() == 3, "se juega otra")
	# El que llega a 3 rondas gana la partida.
	_sumo.wins[p1] = 2
	await _fight()
	_throw_out(p2, p1, z)
	_throw_out(p3, p1, -z)
	await _wait(0.7)
	_check(_sumo.winner == p1 and _ended.is_empty(), "con la tercera ronda ganada, es el ganador (se muestra la ronda primero)")
	await _wait(SumoMatch.ROUND_END_TIME + 0.3)
	_check(_sumo.state == SumoMatch.State.MATCH_END and _ended.size() == 1 and _ended[0] == p1, "y ahí termina la partida")
	_check((_m.get_node("Results") as SumoResults).is_open(), "con el cartel de resultados")
	_check(_sumo.ranking()[0] == p1, "primero en la tabla, el que más rondas ganó")
	await _wait(1.0)
	_check(_sumo.state == SumoMatch.State.MATCH_END and _sumo.round_number == 3, "no arranca otra ronda sola")


## Lanza a `hitter` de costado contra `victim` (quieto en el centro, caído si
## `down`) y devuelve el empujón más grande que recibió cada uno: [al que
## chocan, el que choca].
func _ram(hitter: Rider, victim: Rider, down: bool) -> Array:
	_sumo._fight_time = 0.0
	_put(victim, Vector3.ZERO, Vector3.RIGHT)
	if down:
		victim.fall()
	_put(hitter, Vector3.BACK * 5.0, Vector3.ZERO, 13.0)
	var peak := [0.0, 0.0]
	var after := 0
	for i in int(0.8 * FPS):
		await process_frame
		peak[0] = maxf(peak[0], victim.shove.length())
		peak[1] = maxf(peak[1], hitter.shove.length())
		# Ya se chocaron: se corta ahí (si no, el empujado llega hasta la soga).
		if peak[0] > 0.5 or peak[1] > 0.5:
			after += 1
			if after > 3:
				break
	_put(victim, Vector3.ZERO, Vector3.RIGHT)
	_put(hitter, Vector3.BACK * 5.0, Vector3.ZERO)
	return peak


## Los choques de pelea: al caído también se lo empuja, y de frente se reparte.
func _test_bumps() -> void:
	await _open(3, 3)
	await _fight()
	var p1 := _sumo.racers[0]
	var p2 := _sumo.racers[1]
	var p3 := _sumo.racers[2]
	_put(p3, Vector3(-12.0, 0.0, -12.0), Vector3.ZERO)
	var standing: Array = await _ram(p1, p2, false)
	_check(standing[0] > 8.0 and standing[1] < standing[0] * 0.3,
		"de costado: el que choca empuja y casi no retrocede (%.1f y %.1f m/s)" % [standing[0], standing[1]])
	var fallen: Array = await _ram(p1, p2, true)
	_check(fallen[0] > standing[0] * 1.2, "al caído también se lo choca, y sale más lejos (%.1f contra %.1f m/s)" % [fallen[0], standing[0]])
	# Como en la carrera (sin choques de pelea): al caído no se lo toca.
	p1.sumo_bumps = false
	p2.sumo_bumps = false
	var race: Array = await _ram(p1, p2, true)
	_check(race[0] < 0.01, "fuera del sumo, al caído no se lo empuja")
	p1.sumo_bumps = true
	p2.sumo_bumps = true
	# Al que ya quedó afuera de la ronda no se lo choca más.
	p2.sidelined = true
	var ghost: Array = await _ram(p1, p2, false)
	_check(ghost[0] < 0.01 and ghost[1] < 0.01, "al que ya salió no se lo choca más")
	p2.sidelined = false
	# De frente, los dos a fondo: se reparte.
	_sumo._fight_time = 0.0
	_put(p1, Vector3.BACK * 6.0, Vector3.ZERO, 13.0)
	_put(p2, Vector3.FORWARD * 6.0, Vector3.ZERO, 13.0)
	var a := 0.0
	var b := 0.0
	for i in int(0.8 * FPS):
		await process_frame
		a = maxf(a, p1.shove.dot(Vector3.BACK))
		b = maxf(b, p2.shove.dot(Vector3.FORWARD))
	_check(a > 5.0 and b > 5.0 and a < b * 1.6 and b < a * 1.6, "de frente los dos salen despedidos parecido (%.1f y %.1f m/s)" % [a, b])
	_check(a < 16.0 and b < 16.0, "y ninguno se lleva el empujón entero")
	_check(not p1.is_fallen() and not p2.is_fallen(), "chocar no tira a nadie de la tabla")
	# El turbo se recarga solo.
	_park([p1, p2, p3])
	p1.reset_nitro()
	await _wait(SumoMatch.TURBO_REFILL_TIME + 0.3)
	_check(p1.turbo_charges() >= 1, "el turbo se recarga solo (una carga cada %d s)" % int(SumoMatch.TURBO_REFILL_TIME))


## El corral se achica y, al final, la muerte súbita lo cierra del todo.
func _test_corral() -> void:
	await _open(2, 2)
	await _fight()
	var p1 := _sumo.racers[0]
	var p2 := _sumo.racers[1]
	_check(_sumo.longest_round() < 45.0, "una ronda dura como mucho %.0f s" % _sumo.longest_round())
	await _wait(1.0)
	_check(is_equal_approx(_sumo.radius, _sumo.start_radius) and _shrinks == 0, "al principio el corral no se achica")
	_sumo._fight_time = SumoMatch.SHRINK_START
	await _wait(1.0)
	_check(_sumo.radius < _sumo.start_radius - 0.2 and _shrinks == 1, "a los %d s se empieza a achicar" % int(SumoMatch.SHRINK_START))
	_check(is_equal_approx(_world.radius, _sumo.radius), "las boyas se cierran con él")
	_sumo.radius = _sumo.min_radius() + 0.05
	await _wait(0.5)
	_check(is_equal_approx(_sumo.radius, _sumo.min_radius()) and not _sumo.sudden_death, "hasta su tamaño mínimo (%.0f m)" % _sumo.min_radius())
	_check(_sumo.is_alive(p1) and _sumo.is_alive(p2), "los que están adentro siguen adentro")
	_sumo._min_time = SumoMatch.SUDDEN_DEATH_AFTER
	await _wait(0.1)
	_check(_sumo.sudden_death and _world._danger, "si nadie gana, llega la muerte súbita (la corchera se pone roja)")
	await _wait(1.0)
	_check(_sumo.radius < _sumo.min_radius() - 0.5, "y el corral se sigue cerrando")
	# En muerte súbita la soga ya no rebota.
	_put(p1, Vector3.RIGHT * maxf(_limit() - 3.0, 0.5), Vector3.RIGHT * 100.0, 13.0)
	p1.controls_locked = false
	await _wait(1.0)
	_check(not _sumo.is_alive(p1) and _rounds.size() == 1 and _rounds[0] == p2, "en muerte súbita, tocar la soga es quedar afuera")
	# Y si nadie la toca, se cierra hasta que no queda lugar: la ronda termina.
	await _wait(SumoMatch.ROUND_END_TIME + 0.3)
	await _fight()
	_put(p1, Vector3.RIGHT * 1.5, Vector3.RIGHT * 100.0)
	_put(p2, Vector3.LEFT * 2.5, Vector3.LEFT * 100.0)
	_sumo.radius = _sumo.min_radius()
	_sumo._min_time = SumoMatch.SUDDEN_DEATH_AFTER
	var closing := (_sumo.min_radius() - _sumo.final_radius()) / SumoMatch.SUDDEN_SHRINK_SPEED
	var t := 0.0
	while _sumo.state == SumoMatch.State.FIGHT and t < closing + 2.0:
		await process_frame
		t += 1.0 / FPS
	_check(_sumo.state != SumoMatch.State.FIGHT and t <= closing + 0.5, "quietos en el medio, el corral los alcanza: toda ronda termina (%.1f s)" % t)
	_check(_rounds.size() == 2 and _rounds[1] == p1, "y gana el que estaba más cerca del centro")
	_check(_sumo.radius >= _sumo.final_radius() - 0.001, "el corral no se da vuelta")


## El islote: la roca del medio.
func _test_islet() -> void:
	await _open(1, 4, 1)
	var rock := _sumo.rock
	_check(rock != null and _world.get_node_or_null("IsletPalm") != null, "El islote tiene su roca en el medio (con su palmera)")
	if rock == null:
		return
	var clear := true
	for r in _sumo.racers:
		if _from_center(r) < rock.radius + 3.0 or _sumo.room_at(r.position) < 3.0:
			clear = false
	_check(clear, "se sale entre la roca y la soga")
	_check(_sumo.min_radius() >= rock.radius + 5.0, "el corral no se achica hasta la roca (%.1f m, la roca %.1f)" % [_sumo.min_radius(), rock.radius])
	_check(_sumo.start_radius > SumoMaps.start_radius(4, SumoMaps.map_for(0)), "y es más grande que el de Mar abierto")
	await _fight()
	var p1 := _sumo.racers[0]
	_put(p1, Vector3.BACK * (rock.radius + 7.0), Vector3.ZERO, 13.0)
	p1.controls_locked = false
	await _wait(1.5)
	_check(p1.is_fallen() and _sumo.is_alive(p1), "chocar la roca te tira de la tabla (pero seguís adentro)")
	_check(_from_center(p1) > rock.radius + 0.4, "y quedás al lado, no adentro")
	p1.controls_locked = true
	p1.shove = -p1.position.normalized() * 8.0
	await _wait(1.0)
	_check(_from_center(p1) > rock.radius + 0.4, "caído, tampoco se la atraviesa")


## Los bots (SumoBot): juegan una ronda entera solos.
func _test_bots() -> void:
	await _open(0, 4, 0, 2)
	var all_sumo := true
	for r in _sumo.racers:
		if not (r.get_node("Controller") is SumoBot):
			all_sumo = false
	_check(all_sumo and _sumo.racers.size() == 4, "cuatro bots de sumo")
	_sumo.skip_countdown()
	# Uno se cae: se levanta solo (los demás, quietos).
	var bot := _sumo.racers[0]
	_park(_sumo.racers.slice(1))
	_put(bot, Vector3.ZERO, Vector3.RIGHT)
	bot.fall()
	var up := -1.0
	for i in int(6.0 * FPS):
		await process_frame
		if not bot.is_fallen():
			up = i / float(FPS)
			break
	_check(up > 0.0, "un bot caído se levanta solo (%.1f s)" % up)
	# Una ronda entera.
	var hits := [0]
	for r in _sumo.racers:
		r.controls_locked = false
		r.bumped_other.connect(func(_v: Rider) -> void: hits[0] += 1)
		r.drift_hit.connect(func(_v: Rider) -> void: hits[0] += 1)
	_sumo._fight_time = 0.0
	var doing := {}
	var t := 0.0
	var most := _sumo.longest_round() + 2.0
	while _sumo.state == SumoMatch.State.FIGHT and t < most:
		await process_frame
		t += 1.0 / FPS
		for r in _sumo.racers:
			doing[(r.get_node("Controller") as SumoBot).doing] = true
	_check(_sumo.state != SumoMatch.State.FIGHT and _sumo.alive.size() <= 1, "los bots terminan la ronda solos (%.1f s)" % t)
	_check(_outs.size() >= 3 and _rounds.size() == 1, "sale uno por uno hasta que queda el ganador (%d salieron)" % _outs.size())
	_check(hits[0] > 0, "se chocan o se voltean (%d veces)" % hits[0])
	_check(doing.has("attack"), "van a buscar a los demás (hicieron: %s)" % str(doing.keys()))


func _test_menu() -> void:
	await _close()
	GameSettings.player_count = 1
	GameSettings.sumo_riders = 5
	var menu := CharacterSelect.new()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	var saved_mode := GameSettings.game_mode
	_check("Sumo" in GameSettings.MODE_NAMES, "el sumo es uno de los modos del menú principal")
	menu.choose_mode(GameSettings.GameMode.SUMO)
	_check(menu.screen == "title" and menu.choosing_count, "al elegirlo pregunta cuántos juegan")
	menu.go_sumo()
	await process_frame
	_check(menu.screen == "setup" and menu.setup.mode == GameSettings.GameMode.SUMO, "Modo sumo abre su pantalla")
	var labels: Array = menu.setup.map_names()
	var counts: Array = menu.setup.find_row("Surfistas").names
	_check("Mar abierto" in labels and "El islote" in labels and "2 surfistas" in counts and "8 surfistas" in counts,
		"se elige el mapa y cuántos surfistas, de 2 a 8 (%s, %s)" % [str(labels), str(counts)])
	_check(menu.setup.find_row("Vueltas").is_empty() and menu.setup.find_row("Clima").is_empty(),
		"y no ofrece lo que el sumo no usa (vueltas, clima)")
	var asked := [false]
	menu.sumo_requested.connect(func() -> void: asked[0] = true)
	menu.start_sumo()
	_check(asked[0] and menu.started_config.mode == RaceConfig.Mode.SUMO, "¡A pelear! arranca el modo sumo")
	_check(menu.started_config.slots.size() == 5, "con los surfistas elegidos (1 persona y 4 bots)")
	GameSettings.game_mode = saved_mode
	menu.queue_free()
	await process_frame
