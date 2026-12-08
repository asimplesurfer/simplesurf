extends "res://tests/test_base.gd"
## Caído en el agua:
##   - Un arco chocado te deja pasándolo hacia donde vas en la carrera (en Ida
##     y vuelta, de ida y de vuelta): no te trabás contra la palanca del arco.
##   - Las rocas y los arcos son sólidos: caído (o acostado en la tabla) no se
##     los atraviesa; se resbala por el borde.
##   - Moviendo la palanca se sube a la tabla (sin llenar la barra) y rema; al
##     soltarla queda acostado. Pararse, solo con los botones.
##   - Los cuatro botones de la derecha del mando llenan la barra.
##   - Los bots caídos se suben a la tabla y reman hacia adelante.


func run() -> void:
	print("Caído en el agua (arcos, obstáculos sólidos, remar, botones):")
	_test_buttons()
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	GameSettings.track_layout = TrackMap.index_of("ida_y_vuelta")
	_main = load("res://main.tscn").instantiate()
	(_main.get_node("RaceManager") as RaceManager).config = RaceConfig.create(1, 1, 1)
	# Sin olas grandes: salen al azar y una que pasa por el arco justo cuando
	# se lo choca levanta al surfista por arriba de la palanca (en el CI falló
	# así una vez). Acá se prueba el caído, no las olas.
	(_main.get_node("WaveManager") as WaveManager).enabled = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_race = _main.get_node("RaceManager") as RaceManager
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_rider = _race.humans()[0]
	_race.skip_countdown()
	# (El que corre los tests deja "atrás" apretado.)
	_set_action(&"p1_down", false)
	await _wait(0.5)

	await _test_paddle()
	await _test_rings_both_ways()
	await _test_solid_rock()
	await _test_solid_ring()
	await _test_bot_paddles()
	_set_action(&"p1_up", false)
	_main.queue_free()
	await process_frame
	GameSettings.load_settings()


## Los cuatro de la derecha (en todos los tipos de mando) llenan la barra.
func _test_buttons() -> void:
	var roles: Array = InputSetup.BUTTON_ROLES["mash"]
	var ok := roles.size() == 4
	for layout in InputSetup.PAD_BUTTONS:
		var buttons := {}
		for role in roles:
			buttons[InputSetup.PAD_BUTTONS[layout][role]] = true
		ok = ok and buttons.size() == 4 and not buttons.has(-1)
	_check(ok, "los cuatro botones de la derecha sirven para levantarse (%s)" % ", ".join(roles))
	var keys: Array = InputSetup.KEYBOARD_KEYS["mash"]
	_check(keys.has(KEY_SPACE) and keys.has(KEY_J) and keys.has(KEY_E), "en el teclado: Espacio, J y E")


## Palanca: se sube y rema sin llenar la barra; suelta, queda acostado.
func _test_paddle() -> void:
	_rider.fall()
	await process_frame
	var p0 := _rider.position
	_set_action(&"p1_up", true)
	await _wait(1.5)
	var meter: float = _rider.state_machine.current.meter
	var moved := Vector2(_rider.position.x - p0.x, _rider.position.z - p0.z).length()
	_check(_rider.is_fallen() and _rider.recovery_stage == Rider.RecoveryStage.PRONE and meter == 0.0,
		"moviendo la palanca se sube a la tabla, sin llenar la barra (%.2f)" % meter)
	_check(moved > 1.0, "acostado, rema con la palanca (%.1f m)" % moved)
	_set_action(&"p1_up", false)
	await _wait(3.0)
	_check(_rider.is_fallen() and _rider.recovery_stage == Rider.RecoveryStage.PRONE and _rider.speed < 0.3,
		"soltando la palanca se frena y queda acostado (%.1f m/s)" % _rider.speed)
	var h0 := _rider.heading
	_set_action(&"p1_left", true)
	await _wait(0.6)
	_set_action(&"p1_left", false)
	_check(absf(wrapf(_rider.heading - h0, -PI, PI)) > 0.1 and _rider.is_fallen(), "a los costados gira, sin pararse")
	for i in 12:
		if not _rider.is_fallen():
			break
		await _press(&"p1_mash")
	await _wait(0.6)
	_check(not _rider.is_fallen(), "con los botones se para")


## En Ida y vuelta cada arco se pasa de ida y de vuelta. Chocarlo por la
## palanca te deja pasándolo hacia donde vas, y después no lo vuelve a chocar.
func _test_rings_both_ways() -> void:
	var ring: NitroRing = _course.rings[0]
	var track := _course.track
	var a := _race.progress_of(_rider)
	for pass_k in 2:
		# Avanza por la pista (pasando por los controles) hasta antes del arco.
		# (Sin obstáculos mientras lo lleva: no lo tira una roca en el camino.)
		_course.hazards_enabled = false
		var steps := 0
		while _flat(track.position_at(a), ring.position) > 8.0 and steps < 2000:
			_teleport(track.position_at(a))
			_rider.heading = track.heading_at(a)
			await process_frame
			a += 0.02
			steps += 1
		# Hacia dónde va la carrera ahí y de qué lado está la palanca del arco.
		var t := track.tangent_at(a)
		var dir := Vector2(t.x, t.z).normalized()
		var side := Vector2(-dir.y, dir.x)
		var off := 0.0
		for i in 80:
			var o := i * 0.1
			var q := Vector2(ring.position.x, ring.position.z) + side * o
			if (ring.look as RingLook).is_hitting_at(Vector3(q.x, 0.0, q.y)):
				off = o
				break
		for i in 14:
			if not _rider.is_fallen():
				break
			await _press(&"p1_mash")
		_course.hazards_enabled = true
		var start := Vector2(ring.position.x, ring.position.z) + side * off - dir * 3.0
		_teleport(Vector3(start.x, 0.0, start.y))
		_rider.heading = atan2(-dir.x, -dir.y)
		_rider.speed = 10.0
		var fell := false
		for i in 60:
			await process_frame
			if _rider.is_fallen():
				fell = true
				break
		var past := Vector2(_rider.position.x - ring.position.x, _rider.position.z - ring.position.z).dot(dir)
		var name := "de ida" if pass_k == 0 else "de vuelta"
		_check(fell and past > ring.solid_half_depth(),
			"%s: chocando la palanca del arco te deja pasándolo (%.1f m adelante)" % [name, past])
		for i in 14:
			if not _rider.is_fallen():
				break
			await _press(&"p1_mash")
		await _wait(1.5)
		var again := Vector2(_rider.position.x - ring.position.x, _rider.position.z - ring.position.z).dot(dir)
		_check(not _rider.is_fallen() and again > past, "%s: se para y sigue, sin volver a chocarlo" % name)
		# Sigue hasta la otra pasada (más allá de la punta).
		a += 0.6


## Caído (y remando acostado) contra una roca: no la atraviesa, resbala.
func _test_solid_rock() -> void:
	var rock: Rock = null
	for r in _course.rocks:
		if r.visible and not r.is_covered(_water):
			rock = r
			break
	if rock == null:
		_check(false, "hay una roca a la vista")
		return
	var c := Vector2(rock.position.x, rock.position.z)
	var closest := await _push_into(c, rock.radius + 3.0,
		func() -> float: return rock.radius + 0.45 - _flat(_rider.position, rock.position))
	_check(closest.x < 0.15, "caído, la roca no se atraviesa (se mete %.2f m)" % closest.x)
	_check(closest.y > 0.5, "contra la roca, resbala por el borde (%.1f m)" % closest.y)


## Lo mismo contra la palanca de un arco.
func _test_solid_ring() -> void:
	var ring: NitroRing = _course.rings[1]
	var look := ring.look as RingLook
	var at := Vector2(ring.position.x, ring.position.z)
	# La palanca: el punto del arco más cerca del centro que se choca.
	var pillar := at
	for i in 80:
		var bx := ring.global_transform.basis.x
		var p := at + Vector2(bx.x, bx.z).normalized() * (i * 0.1)
		if look.is_hitting_at(Vector3(p.x, 0.1, p.y)):
			pillar = p
			break
	var closest := await _push_into(pillar, 3.0,
		func() -> float: return _flat(_rider.position, ring.free_position_near(_rider.position)))
	_check(closest.x < 0.15, "caído, la palanca del arco no se atraviesa (se mete %.2f m)" % closest.x)


## Lo tira a `dist` de `target`, mirando hacia ahí (un poco de costado), y rema
## 3 s contra eso. Vector2(lo más que se metió, cuánto se movió de costado).
func _push_into(target: Vector2, dist: float, depth: Callable) -> Vector2:
	var away := Vector2(_rider.position.x - target.x, _rider.position.z - target.y)
	if away.length() < 0.1:
		away = Vector2.RIGHT
	away = away.normalized().rotated(0.3)
	var p := target + away * dist
	_teleport(Vector3(p.x, 0.0, p.y))
	var go := (-away).rotated(0.35)
	_rider.heading = atan2(-go.x, -go.y)
	_rider.speed = 0.0
	_rider.fall()
	await process_frame
	_set_action(&"p1_up", true)
	var deepest := 0.0
	for i in 180:
		await process_frame
		deepest = maxf(deepest, depth.call())
	_set_action(&"p1_up", false)
	var end := Vector2(_rider.position.x, _rider.position.z) - target
	var slid := absf(end.dot(away.orthogonal()))
	for i in 14:
		if not _rider.is_fallen():
			break
		await _press(&"p1_mash")
	return Vector2(deepest, slid)


## Un bot caído se sube a la tabla y rema hacia donde va la carrera.
func _test_bot_paddles() -> void:
	var bot: Rider = _race.racers.filter(func(r: Rider) -> bool: return not r.is_human)[0]
	await _wait(2.0)
	bot.fall()
	await process_frame
	# Quieto y medio de costado a la carrera: tiene que enderezarse y remar.
	var go := _course.aim_dir(_course.aim_for(bot, bot.position))
	bot.speed = 0.0
	bot.heading = atan2(-go.x, -go.y) + PI * 0.25
	var p0 := bot.position
	var prone := false
	var ahead := 0.0
	var facing := 0.0
	var frames := 0
	for i in 150:
		await process_frame
		if not bot.is_fallen():
			break
		frames += 1
		prone = prone or bot.recovery_stage == Rider.RecoveryStage.PRONE
		ahead = Vector2(bot.position.x - p0.x, bot.position.z - p0.z).dot(go)
		facing = bot.forward().x * go.x + bot.forward().z * go.y
	_check(prone, "un bot caído se sube a la tabla")
	_check(ahead > 0.2 and facing > 0.8,
		"y rema hacia adelante, todavía caído (%.1f m en %.1f s, mirando %.2f)" % [ahead, frames / float(FPS), facing])


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
