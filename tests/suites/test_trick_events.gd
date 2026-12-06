extends "res://tests/test_base.gd"
## Modo trucos: los eventos (TrickEvents) que dan la chance de un trucazo: el
## crucero, la ballena y la ola monstruo.

var _m: Node
var _session: TrickAttack
var _events: TrickEvents
var _hud: Hud


func run() -> void:
	print("Eventos del modo trucos:")
	# No pisar los récords de quien juega.
	var saved := ""
	if FileAccess.file_exists(TrickAttack.SAVE_PATH):
		saved = FileAccess.get_file_as_string(TrickAttack.SAVE_PATH)
	_set_action(&"p1_down", false)
	await process_frame

	await _test_schedule()
	await _test_ship()
	await _test_whale()
	await _test_monster()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TrickAttack.SAVE_PATH))
	if saved != "":
		var f := FileAccess.open(TrickAttack.SAVE_PATH, FileAccess.WRITE)
		f.store_string(saved)


## Abre el modo trucos ya jugando, sin olas y sin que los eventos arranquen
## solos, con el surfista parado y andando lejos de la isla.
func _open(seconds: int = 300) -> void:
	if _m:
		_m.queue_free()
		await process_frame
	var config := RaceConfig.tricks()
	config.trick_seconds = seconds
	_m = load("res://tricks.tscn").instantiate()
	(_m.get_node("Session") as GameSession).config = config
	root.add_child(_m)
	await process_frame
	await process_frame
	_water = _m.get_node("Water") as Water
	_session = _m.get_node("Session") as TrickAttack
	_events = _session.events
	_rider = _session.racers[0]
	_hud = (_m.get_node("Views") as SplitScreen).huds[0]
	(_m.get_node("WaveManager") as WaveManager).enabled = false
	_session._lip_timer = 1e9
	_session.start()
	_events.enabled = false
	await _wait(0.2)
	_water.clear_swells()
	_stand_at(Vector3(0.0, 0.0, 420.0), PI)
	await process_frame


func _close() -> void:
	if _m:
		_m.queue_free()
		_m = null
	_rider = null
	await process_frame


## Deja al surfista parado en la tabla y andando en `at`, con rumbo `heading`.
func _stand_at(at: Vector3, heading: float) -> void:
	_rider.set_recovery_stage(Rider.RecoveryStage.STANDING)
	_rider.state_machine.transition_to(&"riding")
	_rider.position = Vector3(at.x, _water.height_at(at.x, at.z), at.z)
	_rider.heading = heading
	_rider.rotation.y = heading
	_rider.speed = _rider.stats.max_speed
	_rider.vertical_speed = 0.0
	_rider.grounded = true
	_rider._has_prev = false


func _flat(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


## Cuándo llegan, en qué orden, de a uno, y nunca por la isla.
func _test_schedule() -> void:
	await _open()
	_check(_events != null and not _events.active() and _events.count == 0, "al empezar la partida todavía no pasa nada")
	_check(TrickEvents.ORDER.size() >= 3 and TrickEvents.ORDER[0] == &"ship", "hay por lo menos tres eventos y el primero es el crucero")
	for k in TrickEvents.ORDER:
		_check(TrickEvents.ANNOUNCE.has(k) and TrickEvents.LABELS.has(k), "el evento '%s' tiene su aviso y su nombre" % k)
	var started: Array[StringName] = []
	_events.event_started.connect(func(k: StringName, _text: String) -> void: started.append(k))
	var ended: Array[StringName] = []
	_events.event_ended.connect(func(k: StringName) -> void: ended.append(k))
	var audio := root.get_node("AudioManager")
	audio.recent_sfx.clear()
	_events.enabled = true
	_events._timer = 0.1
	await _wait(0.3)
	_check(started == [&"ship"] and _events.current is CruiseShip and _events.kind == &"ship", "a los pocos segundos pasa un crucero")
	_check(_hud._center_label.visible and _hud._center_label.text.contains("crucero"), "el HUD lo avisa (%s)" % _hud._center_label.text.replace("\n", " / "))
	_check(_events.label() == "Crucero" and _events.pointer_target(_rider) != null, "y una flecha dice dónde está")
	_check(audio.recent_sfx.has("horn"), "suena la bocina del barco")
	_check(not _events.start_event(&"whale") and _events.current is CruiseShip, "de a un evento por vez")
	(_events.current as CruiseShip).travelled = CruiseShip.TRAVEL - 0.5
	await _wait(0.3)
	_check(ended == [&"ship"] and not _events.active(), "cuando termina de pasar, se va")
	_check(_events._timer >= TrickEvents.GAP.x and _events._timer <= TrickEvents.GAP.y, "y el próximo llega un rato después (%.0f s)" % _events._timer)
	_check(_events.pointer_target(_rider) == null, "sin evento no hay flecha")
	_events._timer = 0.05
	await _wait(0.2)
	_check(_events.current is Whale and _events.kind == &"whale", "después viene la ballena")
	_check(audio.recent_sfx.has("whale"), "con su canto")
	_events.stop_current()
	await process_frame
	_events._timer = 0.05
	await _wait(0.2)
	_check(_events.monster != null and _events.kind == &"monster", "y después la ola monstruo")
	_events.stop_current()
	await process_frame
	_check(not _events.active() and _events.count == 3, "cada uno termina antes del siguiente")
	_events._timer = 0.05
	await _wait(0.2)
	_check(_events.current is CruiseShip, "y la ronda vuelve a empezar")
	_events.stop_current()
	await process_frame
	await process_frame
	var kept := 0
	for s in _water.swells:
		if s.keep:
			kept += 1
	_check(kept == 0, "al irse cada uno, sus olas se desvanecen")
	await _wait(6.0)
	_check(_water.swells.is_empty(), "y no queda ninguna")
	# Con poco tiempo de partida ya no arranca ninguno.
	_session.time_left = TrickEvents.MIN_LEFT - 1.0
	_events._timer = 0.05
	await _wait(0.3)
	_check(not _events.active(), "con poco tiempo de partida ya no arranca ninguno")
	_session.time_left = 200.0
	# Cerca de la isla: nunca pasan por arriba de la isla.
	var world := _m.get_node("World") as TrickWorld
	var edge := world.island_radius + TrickWorld.WOBBLE
	var clear := true
	var tries := 0
	for a: float in [0.0, 1.3, 2.6, 3.9, 5.2]:
		var out := Vector2.RIGHT.rotated(a)
		# A 40 m de la costa, mirando hacia la isla.
		_stand_at(_flat(out * (edge + 40.0)), atan2(out.x, out.y))
		_rider.speed = 0.0
		await process_frame
		for k in TrickEvents.ORDER:
			if not _events.start_event(k):
				continue
			tries += 1
			var from := Vector2.ZERO
			var to := Vector2.ZERO
			if k == &"ship":
				var ship := _events.current as CruiseShip
				from = Vector2(ship.position.x, ship.position.z)
				to = from + ship.course_dir * CruiseShip.TRAVEL
			elif k == &"whale":
				var whale := _events.current as Whale
				from = Vector2(whale.position.x, whale.position.z)
				to = from + whale.course_dir * Whale.SPEED * (Whale.SWIM_TIME + Whale.DIVE_TIME)
			else:
				from = _events.monster.center
				to = from + _events.monster.direction * TrickEvents.MONSTER_SPEED * TrickEvents.MONSTER_LIFE
			var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, from, to)
			if near.length() < edge + 15.0:
				clear = false
				print("        %s pasa a %.0f m del centro (isla: %.0f)" % [k, near.length(), edge])
			_events.stop_current()
			await process_frame
			await process_frame
			_water.clear_swells()
	_check(tries >= 10 and clear, "saliendo de al lado de la isla, ninguno pasa por arriba de la isla (%d probados)" % tries)
	await _close()


## El crucero: la estela lanza por arriba del barco, saltarlo es un trucazo y
## tocarlo es chocar.
func _test_ship() -> void:
	await _open()
	_check(_events.start_event(&"ship"), "el crucero arranca")
	var ship := _events.current as CruiseShip
	var wakes: Array[Swell] = []
	for s in _water.swells:
		if s.launch_mult > 1.0:
			wakes.append(s)
	_check(wakes.size() == 2 and wakes[0].no_tricks and wakes[1].no_tricks and wakes[0].keep,
		"lleva una estela a cada lado, que lanza mucho más alto (y no da tubo ni borde)")
	_check(CruiseShip.WAKE_AMP < CruiseShip.DECK * 0.7, "la estela es más baja que el casco (no lo tapa)")
	_check(CruiseShip.height_at(Vector2.ZERO) >= CruiseShip.HOUSE_TOP and CruiseShip.height_at(Vector2(0.0, CruiseShip.LENGTH * 0.5 - 4.0)) == CruiseShip.DECK,
		"el barco es más alto en el medio (los pisos y las chimeneas) que en la proa")
	_check(CruiseShip.height_at(Vector2(CruiseShip.BEAM, 0.0)) == 0.0 and CruiseShip.height_at(Vector2(0.0, CruiseShip.LENGTH)) == 0.0,
		"y afuera del casco no hay barco")
	var p0 := ship.position
	await _wait(3.0)
	var moved := Vector2(ship.position.x - p0.x, ship.position.z - p0.z)
	_check(absf(moved.length() - CruiseShip.SPEED * 3.0) < 1.5 and moved.normalized().dot(ship.course_dir) > 0.99, "avanza derecho (%.1f m en 3 s)" % moved.length())
	_check(wakes[0].amplitude > CruiseShip.WAKE_AMP * 0.9, "con la estela ya levantada")
	var mid := Vector2(ship.position.x, ship.position.z)
	var side := Vector2(-ship.course_dir.y, ship.course_dir.x)
	var crest := wakes[0].center + wakes[0].direction * wakes[0].crest_u()
	_check(absf(absf((crest - mid).dot(side)) - CruiseShip.WAKE_OFF) < 4.0, "que va al costado del barco, acompañándolo")
	# El salto: de costado, derecho a la estela y rápido.
	var jumped: Array[int] = []
	ship.jumped.connect(func(_r: Rider, gained: int) -> void: jumped.append(gained))
	var crashed: Array[Rider] = []
	ship.crashed.connect(func(r: Rider) -> void: crashed.append(r))
	var trucazos := []
	_session.trucazo.connect(func(_r: Rider, kind: StringName, text: String, gained: int) -> void: trucazos.append([kind, text, gained]))
	var photos := _hud._paparazzi.photos
	var from := mid + ship.course_dir * 9.0 + side * 58.0
	_stand_at(_flat(from), atan2(side.x, side.y))
	var top := 0.0
	var over := false
	for i in FPS * 10:
		await process_frame
		top = maxf(top, _rider.position.y)
		if CruiseShip.height_at(ship.local_of(_rider.position)) > 0.0:
			over = true
		if not jumped.is_empty() or _rider.is_fallen():
			break
	_check(top > CruiseShip.FUNNEL_TOP + 3.0, "la estela lo lanza bien por arriba del barco (%.1f m; las chimeneas: %.1f)" % [top, CruiseShip.FUNNEL_TOP])
	_check(over and crashed.is_empty(), "pasa por arriba de la cubierta sin tocarla")
	_check(jumped.size() == 1 and jumped[0] == CruiseShip.POINTS and _session.score_of(_rider) >= CruiseShip.POINTS,
		"saltarlo de lado a lado y caer bien es un trucazo: %d puntos" % _session.score_of(_rider))
	_check(trucazos.size() == 1 and trucazos[0][0] == &"ship" and String(trucazos[0][1]).contains("crucero"), "con su cartel")
	_check(_session.combo_of(_rider).links.has(&"ship"), "y cuenta en el combo")
	_check(_hud._center_label.text.contains("crucero") and _hud._paparazzi.photos > photos, "el HUD lo festeja, con fotos")
	# Otra vez (del otro lado): vale menos.
	await _wait(0.5)
	mid = Vector2(ship.position.x, ship.position.z)
	from = mid + ship.course_dir * 9.0 - side * 58.0
	_stand_at(_flat(from), atan2(-side.x, -side.y))
	for i in FPS * 10:
		await process_frame
		if jumped.size() > 1 or _rider.is_fallen():
			break
	_check(jumped.size() == 2 and int(ship.jumps.get(_rider, 0)) == 2, "se puede saltar otra vez, desde el otro lado")
	_check(trucazos.size() == 2 and String(trucazos[1][1]).contains("Otra vez") and jumped[1] < CruiseShip.POINTS * _session.combo_of(_rider).mult,
		"pero repetirlo vale menos (%d)" % (jumped[1] if jumped.size() > 1 else 0))
	# Chocarlo: de costado, por el agua.
	await _wait(0.5)
	var before := _session.score_of(_rider)
	mid = Vector2(ship.position.x, ship.position.z)
	_stand_at(_flat(mid + side * (CruiseShip.BEAM * 0.5 + 5.0)), atan2(side.x, side.y))
	await _wait(1.0)
	_check(crashed.size() == 1 and _rider.is_fallen(), "tocarlo de costado es chocar: al agua")
	_check(CruiseShip.height_at(ship.local_of(_rider.position)) == 0.0, "y queda afuera del casco")
	_check(_session.score_of(_rider) == before and jumped.size() == 2, "chocar no suma nada")
	# Caer sobre la cubierta también es chocar.
	await _wait(0.2)
	mid = Vector2(ship.position.x, ship.position.z)
	_stand_at(_flat(mid + ship.course_dir * 6.0), atan2(side.x, side.y))
	_rider.position.y = CruiseShip.HOUSE_TOP + 0.2
	_rider.state_machine.transition_to(&"airborne")
	_rider.grounded = false
	_rider.vertical_speed = -4.0
	_rider.speed = 0.0
	await _wait(0.4)
	_check(crashed.size() == 2 and _rider.is_fallen() and CruiseShip.height_at(ship.local_of(_rider.position)) == 0.0,
		"caer sobre la cubierta también es chocar")
	await _close()


## La ballena: subirse al lomo es un truco exótico de equilibrio; si aguanta,
## el chorro lo lanza por los aires; al irse da un coletazo con su ola.
func _test_whale() -> void:
	await _open()
	_check(ExoticTrick.points_per_sec(ExoticTrick.Kind.WHALE) > ExoticTrick.points_per_sec(ExoticTrick.Kind.TUBE), "surfear la ballena suma más por segundo que un tubo")
	_check(not ExoticTrick.CORE.has(ExoticTrick.Kind.WHALE), "pero no hace falta para el COMBO MAXIMO (no siempre hay ballena)")
	_check(_events.start_event(&"whale"), "la ballena arranca")
	var whale := _events.current as Whale
	_check(whale.stage == Whale.Stage.RISING and whale.surfaced() < 0.2 and whale.position.y < -3.0, "sale de abajo del agua")
	_check(whale.mount_problem(_rider) != "", "todavía no se puede subir")
	await _wait(Whale.RISE_TIME + 0.3)
	var sea := _water.height_at(whale.position.x, whale.position.z)
	_check(whale.stage == Whale.Stage.SWIMMING and whale.back_point().y > sea + 1.0, "y nada con el lomo afuera del agua (%.1f m)" % (whale.back_point().y - sea))
	var p0 := whale.position
	await _wait(1.0)
	var moved := Vector2(whale.position.x - p0.x, whale.position.z - p0.z)
	_check(absf(moved.length() - Whale.SPEED) < 1.0 and moved.normalized().dot(whale.course_dir) > 0.99, "derecho y despacio (%.1f m/s)" % moved.length())
	_check(_events.label() == "Ballena" and _events.pointer_target(_rider) != null, "la flecha del HUD la señala")
	# Caer sobre el lomo (de un salto con un truco ya soltado): la surfea.
	var mounted: Array[Rider] = []
	whale.mounted.connect(func(r: Rider) -> void: mounted.append(r))
	var spouted: Array[Rider] = []
	whale.spouted.connect(func(r: Rider) -> void: spouted.append(r))
	var slaps := []
	whale.slapped.connect(func(w: Swell) -> void: slaps.append(w))
	_rider.position = whale.back_point() + Vector3.UP * 1.0
	_rider.heading = whale.rotation.y
	_rider.state_machine.transition_to(&"airborne")
	_rider.grounded = false
	_rider.can_trick = true
	_rider.vertical_speed = -3.0
	await _wait(0.3)
	_check(_rider.on_whale() and _state() == &"whale" and _rider.exotic == ExoticTrick.Kind.WHALE, "cayendo sobre el lomo, la surfea: un truco exótico")
	_check(mounted == [_rider] and whale.rider_on == _rider, "la ballena lo lleva")
	_check(_hud._lip_meter.visible and not _hud._event_pointer.visible, "el HUD muestra la barra de equilibrio (y ya no la flecha)")
	var st := _rider.state_machine.current
	var before := _session.score_of(_rider)
	p0 = whale.position
	for i in FPS:
		st.set("balance", 0.0)
		await process_frame
	moved = Vector2(whale.position.x - p0.x, whale.position.z - p0.z)
	var piled := _session.score_of(_rider) - before
	var rate := ExoticTrick.points_per_sec(ExoticTrick.Kind.WHALE)
	_check(_rider.position.distance_to(whale.back_point()) < 1.5, "va parado en el lomo")
	_check(absf(moved.length() - Whale.RIDE_SPEED) < 1.0, "y con él arriba la ballena acelera (%.1f m/s)" % moved.length())
	_check(absf(piled - rate) < rate * 0.2, "va sumando puntos (%d en 1 s)" % piled)
	_check(_session.in_action(_rider), "y el combo no se le vence mientras tanto")
	# Se sacude: sin corregir, el equilibrio se va.
	st.set("balance", 0.0)
	var worst := 0.0
	for i in FPS * 2:
		await process_frame
		if not _rider.on_whale():
			break
		worst = maxf(worst, absf(_rider.lip_balance))
	_check(worst > 0.1, "la ballena se sacude: hay que corregir el equilibrio (%.2f)" % worst)
	# Perder el equilibrio: al agua, al costado; se queda con lo que juntó.
	if _rider.on_whale():
		st.set("balance", 0.99)
		st.set("_push", 1.0)
		st.set("_push_target", 1.0)
		await _wait(0.3)
	before = _session.score_of(_rider)
	_check(_rider.is_fallen() and not _rider.on_whale() and _rider.exotic == ExoticTrick.Kind.NONE, "si pierde el equilibrio se cae al agua")
	_check(not Whale.on_back(whale.local_of(_rider.position)), "al costado de la ballena")
	_check(before > 0, "y se queda con lo que juntó (%d)" % before)
	_check(whale.mount_problem(_rider) != "", "a la misma ballena no se sube dos veces")
	# Después de llevar a alguien se va: se zambulle y da el coletazo.
	await _wait(Whale.AFTER_RIDE + 0.3)
	_check(whale.stage == Whale.Stage.DIVING, "después de llevar a alguien se va: se zambulle")
	await _wait(Whale.DIVE_TIME * Whale.DIVE_TIP)
	var tail := whale._tail.global_position.y - _water.height_at(whale.position.x, whale.position.z)
	_check(tail > 2.0, "con la cola parada afuera del agua (%.1f m)" % tail)
	await _wait(Whale.DIVE_TIME * (Whale.SLAP_AT - Whale.DIVE_TIP) + 0.2)
	var wave: Swell = slaps[0] if not slaps.is_empty() else null
	_check(slaps.size() == 1 and wave != null and wave.max_amplitude == Whale.WAVE_AMP and _water.swells.has(wave),
		"y da un coletazo que levanta una ola gigante")
	_check(wave != null and wave.direction.dot(whale.course_dir) > 0.99 and not wave.no_tricks, "que sale hacia adelante y sirve para todo (tubo, borde, saltos)")
	await _wait(Whale.DIVE_TIME * (1.0 - Whale.SLAP_AT) + 0.3)
	_check(not _events.active() and wave != null and _water.swells.has(wave), "la ballena se va y la ola queda")
	# Otra ballena: llegando parado, y aguantando hasta el final.
	_water.clear_swells()
	_stand_at(Vector3(0.0, 0.0, 420.0), PI)
	await process_frame
	_check(_events.start_event(&"whale"), "otra ballena")
	whale = _events.current as Whale
	whale.spouted.connect(func(r: Rider) -> void: spouted.append(r))
	await _wait(Whale.RISE_TIME + 0.2)
	_stand_at(whale.back_point(), whale.rotation.y)
	_rider.position.y = whale.back_point().y
	await _wait(0.1)
	_check(_rider.on_whale(), "también se sube llegando parado al lomo")
	before = _session.score_of(_rider)
	st = _rider.state_machine.current
	for i in FPS * int(Whale.RIDE_TIME + 2.0):
		if not _rider.on_whale():
			break
		st.set("balance", 0.0)
		st.set("_push", 0.0)
		st.set("_push_target", 0.0)
		await process_frame
	var gained := _session.score_of(_rider) - before
	_check(spouted == [_rider] and _state() == &"airborne" and _rider.vertical_speed > 20.0 and _rider.can_trick,
		"si aguanta hasta el final, el chorro lo lanza por los aires, listo para trucos (%.0f m/s)" % _rider.vertical_speed)
	_check(gained > rate * Whale.RIDE_TIME * 1.5, "con un bonus grande por completarlo (%d en total)" % gained)
	_check(_session.combo_of(_rider).links.has(&"whale"), "y cuenta en el combo")
	_check(whale._column.visible or whale._spout_time > 0.0, "se ve el chorro")
	var top := _rider.position.y
	for i in FPS * 6:
		await process_frame
		top = maxf(top, _rider.position.y)
		if _rider.grounded:
			break
	_check(top > 20.0, "altísimo (%.0f m)" % top)
	# Otra más: bajarse saltando (A) da menos bonus.
	_events.stop_current()
	await process_frame
	_water.clear_swells()
	_stand_at(Vector3(0.0, 0.0, 420.0), PI)
	await process_frame
	_events.start_event(&"whale")
	whale = _events.current as Whale
	await _wait(Whale.RISE_TIME + 0.2)
	_stand_at(whale.back_point(), whale.rotation.y)
	_rider.position.y = whale.back_point().y
	await _wait(0.1)
	st = _rider.state_machine.current
	for i in FPS:
		st.set("balance", 0.0)
		await process_frame
	var full_bonus := _session.exotic_bonus_now(_rider)
	before = _session.score_of(_rider)
	_set_action(&"p1_a", true)
	await process_frame
	await process_frame
	_set_action(&"p1_a", false)
	await process_frame
	var jump_gain := _session.score_of(_rider) - before
	_check(_state() == &"airborne" and not _rider.on_whale() and _rider.can_trick, "se puede bajar saltando (A): sale por el aire, listo para trucos")
	_check(full_bonus > 0 and jump_gain > 0 and jump_gain < full_bonus * _session.combo_of(_rider).mult, "con menos bonus que llegando al final (%d)" % jump_gain)
	await _close()


## La ola monstruo: despegar desde su cresta y caer bien es un trucazo.
func _test_monster() -> void:
	await _open()
	_check(_events.start_event(&"monster"), "la ola monstruo arranca")
	var w := _events.monster
	_check(w != null and _water.swells.has(w) and w.max_amplitude == TrickEvents.MONSTER_AMP and w.no_tricks,
		"una ola de %d m (sin tubo ni borde)" % int(TrickEvents.MONSTER_AMP))
	var to_rider := Vector2(_rider.position.x, _rider.position.z) - w.center
	_check(w.direction.dot(to_rider.normalized()) > 0.8 and to_rider.length() > 60.0, "nace lejos y viene hacia el surfista")
	_check(_events.label() == "Ola monstruo", "la flecha del HUD la señala")
	_rider.speed = 0.0
	_stand_at(Vector3(900.0, 0.0, 900.0), 0.0)
	await _wait(5.0)
	_check(w.amplitude > TrickEvents.MONSTER_AMP * 0.9, "crece hasta su altura (%.1f m)" % w.amplitude)
	var trucazos := []
	_session.trucazo.connect(func(_r: Rider, kind: StringName, _text: String, gained: int) -> void: trucazos.append([kind, gained]))
	# Lejos de la cresta, un salto cualquiera no cuenta.
	_check(not _events.on_monster(_rider), "lejos de la ola no cuenta")
	# Parado en la cresta y despega.
	var crest := w.center + w.direction * w.crest_u()
	_stand_at(_flat(crest), atan2(-w.direction.x, -w.direction.y))
	await process_frame
	crest = w.center + w.direction * w.crest_u()
	_stand_at(_flat(crest), atan2(-w.direction.x, -w.direction.y))
	await process_frame
	_check(_events.on_monster(_rider), "arriba de la cresta (%.1f m)" % _rider.position.y)
	_rider.state_machine.transition_to(&"airborne")
	_rider.vertical_speed = 12.0
	_rider.grounded = false
	_rider.can_trick = true
	for i in FPS * 8:
		await process_frame
		if not trucazos.is_empty() or _rider.is_fallen():
			break
	_check(trucazos.size() == 1 and trucazos[0][0] == &"monster" and trucazos[0][1] == TrickEvents.MONSTER_POINTS,
		"despegar desde la cresta y caer bien: trucazo (%d puntos)" % _session.score_of(_rider))
	_check(_session.combo_of(_rider).links.has(&"monster"), "y cuenta en el combo")
	_check(_events.pointer_target(_rider) == null, "ya la domó: no hay más flecha")
	# Una sola vez por ola.
	await _wait(0.3)
	crest = w.center + w.direction * w.crest_u()
	_stand_at(_flat(crest), atan2(-w.direction.x, -w.direction.y))
	await process_frame
	await process_frame
	_rider.state_machine.transition_to(&"airborne")
	_rider.vertical_speed = 12.0
	_rider.grounded = false
	_rider.can_trick = true
	for i in FPS * 8:
		await process_frame
		if _rider.grounded or _rider.is_fallen():
			break
	await _wait(0.2)
	_check(trucazos.size() == 1, "una sola vez por ola")
	# Se termina sola.
	var ended: Array[StringName] = []
	_events.event_ended.connect(func(k: StringName) -> void: ended.append(k))
	w.age = w.lifetime + 10.0
	await _wait(0.5)
	_check(ended == [&"monster"] and _events.monster == null and not _events.active(), "cuando la ola se termina, se termina el evento")
	await _close()
