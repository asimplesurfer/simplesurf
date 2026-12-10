extends "res://tests/test_base.gd"
## Contrarreloj: solo J1, el mismo mar en cada intento, mejores tiempos y
## fantasma.


func run() -> void:
	print("Contrarreloj:")
	# No pisar los récords guardados de quien juega.
	var saved: Variant = null
	if FileAccess.file_exists(TimeTrial.SAVE_PATH):
		saved = TimeTrial.load_data()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE_PATH))
	var saved_players := GameSettings.player_count
	GameSettings.player_count = 1

	var config := RaceConfig.time_trial()
	_check(config.slots.size() == 1 and config.slots[0].kind == RacerSlot.Kind.HUMAN, "solo J1, sin bots")
	# Primer intento: con un personaje; lo termina enseguida.
	var first_char := GameSettings.character_for(0).to_dict()
	var c := GameSettings.character_for(0)
	c.hair_index = 14
	c.hat_index = 9
	var run1 := await _run_trial(3.0)
	var waves1: Dictionary = run1[1]
	var entry := TimeTrial.records_of(TrackMap.for_layout(config.layout))
	_check((entry.get("top", []) as Array).size() == 1, "guarda el tiempo")
	_check(entry.has("ghost") and int(entry.ghost.character.hair) == 14, "guarda el fantasma con el personaje que hizo el récord")
	# Segundo intento con otro personaje: el fantasma sigue siendo el del récord.
	c.hair_index = 2
	c.hat_index = 0
	var run2 := await _run_trial(3.0, true)
	var waves2: Dictionary = run2[1]
	_check(waves1.size() >= 1 and waves1 == waves2, "el mar es el mismo en cada intento (%d olas)" % waves1.size())
	_check(run2[2], "aparece el fantasma, se mueve y no choca con nadie")
	_check(run2[3] == 14, "el fantasma tiene el personaje del récord, aunque se haya cambiado")
	_check(run2[4], "el HUD muestra el tiempo y el récord")
	var top := TimeTrial.top_times(config.layout)
	_check(top.size() == 2 and float(top[0].time) <= float(top[1].time), "los mejores tiempos quedan ordenados")
	# R (o Select) reinicia en cualquier momento: otro intento enseguida.
	var m: Node = load("res://main.tscn").instantiate()
	for child in m.get_children():
		if child is GameSession:
			(child as GameSession).config = RaceConfig.time_trial()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	await _wait(0.5)
	var count_before := root.get_child_count()
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_R
	ev.pressed = true
	race._unhandled_input(ev)
	await process_frame
	await process_frame
	var fresh: Node = root.get_child(root.get_child_count() - 1)
	_check(fresh != m and fresh.get_node_or_null("RaceManager") != null and not is_instance_valid(m) or (fresh != m and m.is_queued_for_deletion()),
		"R reinicia la contrarreloj en plena carrera")
	if is_instance_valid(fresh) and fresh != m:
		fresh.queue_free()
	if is_instance_valid(m):
		m.queue_free()
	await process_frame
	# El menú tiene el modo.
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	menu.start_time_trial()
	_check(menu.started_config != null and menu.started_config.is_time_trial(), "el menú arranca la contrarreloj")
	menu.queue_free()
	await process_frame

	await _test_sea_and_ghost()
	await _test_sea_leaves_slowly()
	await _test_sea_splits()
	_test_sea()
	_test_identity()
	_test_shape()
	_test_settings()

	# Volver a dejar todo como estaba.
	GameSettings.characters[0] = CharacterData.from_dict(first_char)
	GameSettings.player_count = saved_players
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE_PATH))
	if saved is Dictionary and not (saved as Dictionary).is_empty():
		TimeTrial.save_data(saved)


## Un intento de `seconds` segundos, terminado a la fuerza. Devuelve
## [tiempo, el mar al final (ver _sea_now), fantasma ok, pelo del fantasma, hud ok].
func _run_trial(seconds: float, check_ghost: bool = false) -> Array:
	var m: Node = load("res://main.tscn").instantiate()
	for child in m.get_children():
		if child is GameSession:
			(child as GameSession).config = RaceConfig.time_trial()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	_set_action(&"p1_down", false)
	race.skip_countdown()
	var waves := {}
	var ghost_ok := false
	var start_pos := Vector3.ZERO
	var t := 0.0
	# A mitad de camino, la diferencia con el récord (la misma carrera: casi 0).
	var mid_gap := NAN
	while t < seconds:
		await process_frame
		t += 1.0 / 60.0
		if check_ghost and race.time_trial.ghost and start_pos == Vector3.ZERO and race.time_trial.ghost.is_inside_tree():
			start_pos = race.time_trial.ghost.position
		if check_ghost and is_nan(mid_gap) and t > 1.5:
			mid_gap = race.time_trial.gap()
	waves = _sea_now(m)
	var hair := -1
	var hud_ok := false
	if check_ghost:
		var g := race.time_trial.ghost
		ghost_ok = g != null and not g.is_in_group("riders") and g.position.distance_to(start_pos) > 5.0
		if g:
			hair = (g.get_node("Visual") as RiderVisual).character.hair_index
		var hud := (m.get_node("Views") as SplitScreen).huds[0]
		# El récord, chico arriba de nuestro reloj (sin decir "Récord"), en
		# verde o rojo según vayamos mejor o peor.
		var rec: Label = hud._record_label
		var col: Color = rec.get_theme_color("font_color")
		hud_ok = (
			hud._place_label.text.begins_with("0:0") and rec.visible and rec.text.begins_with("0:0")
			and not hud._lap_label.text.contains("Récord")
			and (col == hud.AHEAD_COLOR or col == hud.BEHIND_COLOR or col == Color.WHITE)
			and not is_nan(mid_gap) and absf(mid_gap) < 0.6
		)
	race._finish(race.racers[0])
	await process_frame
	var time: float = race.finish_times.get(race.racers[0], 0.0)
	m.queue_free()
	await process_frame
	await process_frame
	return [time, waves, ghost_ok, hair, hud_ok]


## Las olas del mar que dejan de estar entre las más cercanas no se borran de
## golpe (de atrás también se ven: "Mirar atrás", la vuelta en Ida y vuelta):
## se van achicando. El corredor va saltando por la pista y cada tanto se da
## vuelta (cambia cuáles son las más cercanas), y ninguna ola que se veía
## desaparece de un paso al otro.
func _test_sea_leaves_slowly() -> void:
	var m: Node = load("res://main.tscn").instantiate()
	for child in m.get_children():
		if child is GameSession:
			(child as GameSession).config = RaceConfig.time_trial()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	var wm := m.get_node("WaveManager") as WaveManager
	var water := m.get_node("Water") as Water
	var track := (m.get_node("Course") as Course).track
	var rider := race.racers[0]
	var at := RaceManager.START_ANGLE
	var shown := {}
	var left := {}
	var popped := 0
	for i in int(14.0 * 60.0):
		if i % 30 == 0:
			at += 45.0 / track.length() * TAU
			var p := track.position_at(at)
			rider.position = Vector3(p.x, water.height_at(p.x, p.z), p.z)
			rider.heading = track.heading_at(at) + (PI if (i / 120) % 2 == 1 else 0.0)
			rider.rotation.y = rider.heading
			rider.vertical_speed = 0.0
		await process_frame
		for sw in shown:
			if not water.swells.has(sw) and float(shown[sw]) > 0.15:
				popped += 1
		shown.clear()
		for sw in water.swells:
			shown[sw] = sw.amplitude
		for sw in wm._sea_leaving.values():
			left[sw] = true
	_check(left.size() >= 3 and popped == 0,
		"las olas del mar que salen se van achicando, ninguna se borra de golpe (salieron %d; de golpe, %d)" % [left.size(), popped])
	m.queue_free()
	await process_frame


## Las olas del mar también se parten contra los arcos (como las de las
## carreras: la parte que choca se deshace y siguen dos olas, una a cada
## costado). Dónde y cuándo, según el reloj (igual en todos los intentos: lo
## revisa _test_sea_and_ghost, que compara también los cortes).
func _test_sea_splits() -> void:
	var saved_layout := GameSettings.track_layout
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var m: Node = load("res://main.tscn").instantiate()
	for child in m.get_children():
		if child is GameSession:
			(child as GameSession).config = RaceConfig.time_trial()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	var water := m.get_node("Water") as Water
	var course := m.get_node("Course") as Course
	var track := course.track
	var rider := race.racers[0]
	rider.process_mode = Node.PROCESS_MODE_DISABLED
	# Cerca del primer arco (de los que parten las olas), antes de llegar.
	var arch: NitroRing = course._breaker_rings[0] if not course._breaker_rings.is_empty() else null
	var found := false
	var mid := 0.0
	var beside := 0.0
	if arch:
		var a := track.angle_of(arch.position) - 20.0 / track.length() * TAU
		var p := track.position_at(a)
		rider.position = Vector3(p.x, water.height_at(p.x, p.z), p.z)
		rider.heading = track.heading_at(a)
		var at := Vector2(arch.position.x, arch.position.z)
		var target := arch.solid_half_width() - Water.BREAK_INSIDE
		for i in int(40.0 * 60.0):
			await process_frame
			for sw in water.swells:
				if sw.has_hit(0) and sw.gaps.y >= target - 0.01 and sw.local_coords(at).x < -5.0 and sw.amplitude > 1.5:
					var gw := sw.gaps.x
					mid = sw.amplitude * sw._cross(gw)
					var side := gw + signf(-gw if absf(gw) > 0.1 else 1.0) * (target + Swell.GAP_EDGE + 1.0)
					beside = sw.amplitude * sw._cross(side) / sw.amplitude
					found = true
			if found:
				break
	_check(found and mid < 0.05 and beside > 0.9,
		"las olas del mar también se parten contra los arcos (en el medio queda %.2f m; al costado, entera: %.2f)" % [mid, beside])
	race._finish(rider)
	await process_frame
	m.queue_free()
	await process_frame
	GameSettings.track_layout = saved_layout


## Las olas del mar que están en el agua: id -> [centro, edad, vida, cortes] (redondeados).
func _sea_now(m: Node) -> Dictionary:
	var wm := m.get_node("WaveManager") as WaveManager
	var out := {}
	for id in wm._sea_swells:
		var sw: Swell = wm._sea_swells[id]
		out[id] = [snappedf(sw.center.x, 0.01), snappedf(sw.center.y, 0.01), snappedf(sw.age, 0.01), snappedf(sw.lifetime, 0.01),
			snappedf(sw.gaps.x, 0.01), snappedf(sw.gaps.y, 0.01), snappedf(sw.gaps.z, 0.01), snappedf(sw.gaps.w, 0.01)]
	return out


## Lo que preguntaba quien juega: si el fantasma va adelante, ¿salta olas que
## están? Un récord a toda velocidad y otro intento frenando (el fantasma se
## adelanta): el mar es el mismo (las olas no esperan al corredor) y, cada vez
## que el fantasma iba por el agua en su récord, ahora va justo sobre el agua,
## también arriba de las olas.
func _test_sea_and_ghost() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE_PATH))
	var fast := await _run_sea_trial(SEA_SECONDS, false)
	var slow := await _run_sea_trial(SEA_SECONDS, true)
	var a: Dictionary = fast.sea
	var b: Dictionary = slow.sea
	var common := 0
	var same := true
	for id in a:
		if b.has(id):
			common += 1
			same = same and a[id] == b[id]
	_check(common >= 2 and same,
		"el mar es el mismo aunque se vaya a otra velocidad: las olas no esperan al corredor (%d en común)" % common)
	_check(float(slow.lead) > 15.0, "frenando, el fantasma va adelante (%.0f m)" % float(slow.lead))
	_check(float(slow.wave) > 1.5 and float(slow.err) < 0.35,
		"el fantasma adelante va sobre el agua, también sobre las olas (ola de %.1f m; se separa %.2f m)" % [float(slow.wave), float(slow.err)])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE_PATH))


## Cuánto dura cada intento de _test_sea_and_ghost (s): que el fantasma pase
## por varias olas.
const SEA_SECONDS := 8.0


## Un intento para _test_sea_and_ghost (frenando o no). Devuelve el mar al
## final (sea), cuánto se separó del agua el fantasma andando sobre ella (err,
## m), la ola más alta que tuvo debajo (wave, m) y cuánto adelante quedó
## (lead, m).
func _run_sea_trial(seconds: float, brake: bool) -> Dictionary:
	var m: Node = load("res://main.tscn").instantiate()
	for child in m.get_children():
		if child is GameSession:
			(child as GameSession).config = RaceConfig.time_trial()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	var water := m.get_node("Water") as Water
	_set_action(&"p1_down", brake)
	race.skip_countdown()
	var err := 0.0
	var wave := 0.0
	var t := 0.0
	while t < seconds:
		await process_frame
		t += 1.0 / 60.0
		var g := race.time_trial.ghost
		if g == null or not g.is_inside_tree() or not g.grounded or race.race_time < 0.3:
			continue
		err = maxf(err, absf(g.position.y - water.height_at(g.position.x, g.position.z)))
		wave = maxf(wave, water.swell_height_at(g.position.x, g.position.z))
	_set_action(&"p1_down", false)
	var lead := 0.0
	var ghost := race.time_trial.ghost
	if ghost and ghost.is_inside_tree():
		lead = ghost.position.distance_to(race.racers[0].position)
	var out := {"sea": _sea_now(m), "err": err, "wave": wave, "lead": lead}
	race._finish(race.racers[0])
	await process_frame
	m.queue_free()
	await process_frame
	await process_frame
	return out


## El mar sin el juego andando: siempre el mismo, en series que crecen, los
## vecinos se turnan, en la largada no pasa ninguna ola por debajo y nunca se
## pasa mucho rato sin una ola adelante (en ningún mapa, a ninguna velocidad).
func _test_sea() -> void:
	var tropical := TrackMap.all()[TrackMap.index_of("tropical")]
	var a := FixedSea.build(tropical.id, 1378.0, 10.0)
	var b := FixedSea.build(tropical.id, 1378.0, 10.0)
	_check(a.slots.size() > 10 and a.slots == b.slots, "el mar de un mapa es siempre el mismo")
	var big := 0
	var total_amp := 0.0
	var alternate := a.slots.size() % 2 == 0
	for i in a.slots.size():
		total_amp += float(a.slots[i][1])
		if float(a.slots[i][1]) >= FixedSea.LAST_AMP.x:
			big += 1
		var next: Array = a.slots[(i + 1) % a.slots.size()]
		alternate = alternate and is_equal_approx(absf(float(next[6]) - float(a.slots[i][6])), FixedSea.CYCLE * 0.5)
	var avg := total_amp / a.slots.size()
	_check(avg > 4.0 and big >= 8, "las olas son grandes (promedio %.1f m, %d de las grandes)" % [avg, big])
	_check(alternate, "las olas vecinas se turnan (nacen medio ciclo corridas)")
	var worst := 0.0
	var worst_map := ""
	var start_wave := 0.0
	for map in TrackMap.all():
		var lap := map.make_track().length()
		var start := wrapf(RaceManager.START_ANGLE, 0.0, TAU) / TAU * lap
		var sea := FixedSea.build(map.id, lap, start)
		# La altura de las olas en la largada, durante la cuenta (sin contar
		# cuánto crecieron: a lo sumo esto).
		var t := -3.0
		while t <= 0.0:
			var h := 0.0
			for w in sea.waves_at(t):
				var slot: Array = sea.slots[w[3]]
				var d := sea.ahead_of(start, w[1], lap * 0.5)
				h += float(slot[1]) * exp(-pow(d / (float(slot[1]) * float(slot[3])), 2.0))
			start_wave = maxf(start_wave, h)
			t += 0.05
		var speeds: Array[Callable] = [
			func(_t: float) -> float: return 9.0,
			func(_t: float) -> float: return 13.0,
			func(_t: float) -> float: return 17.0,
			# Cambiando: turbo, frenadas...
			func(tt: float) -> float: return [9.0, 13.0, 17.0, 11.0, 15.0][int(tt / 2.0) % 5],
		]
		for speed in speeds:
			var gap := _longest_without_wave(sea, start, lap * map.laps, speed)
			if gap > worst:
				worst = gap
				worst_map = map.id
	_check(start_wave < 0.1, "en la cuenta regresiva no pasa ninguna ola por la largada (%.2f m)" % start_wave)
	_check(worst <= 3.5, "nunca más de 3,5 s sin una ola adelante (lo peor: %.1f s, en %s)" % [worst, worst_map])


## Lo más que pasa (s) sin una ola adelante (de 10 a 95 m, como
## WaveManager.has_wave_ahead, y que le queden al menos 3 s) alguien que larga
## en `start` y va a `speed` (función del reloj) por `total` metros.
func _longest_without_wave(sea: FixedSea, start: float, total: float, speed: Callable) -> float:
	var dt := 0.1
	var x := 0.0
	var t := 0.0
	var gap := 0.0
	var worst := 0.0
	while x < total:
		var ahead := false
		var at := fposmod(start + x, sea.lap_m)
		for w in sea.waves_at(t):
			var rel := sea.ahead_of(at, w[1], 30.0)
			if rel > 10.0 and rel < 95.0 and sea.life_left(w) > 3.0:
				ahead = true
				break
		gap = 0.0 if ahead else gap + dt
		worst = maxf(worst, gap)
		x += float(speed.call(t)) * dt
		t += dt
	return worst


func _record(time: float) -> Dictionary:
	return {"time": time, "date": "", "character": {}}


## Los récords van por nombre de mapa, con su número como salvavidas.
func _test_identity() -> void:
	var maps := TrackMap.all()
	var tropical := maps[TrackMap.index_of("tropical")]
	# Formato de antes: por lugar en la lista. Pasa al mapa de ese lugar.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE_PATH))
	TimeTrial.save_data({str(TrackMap.index_of("tropical")): {"top": [_record(90.0)], "ghost": {"time": 90.0}}})
	var data := TimeTrial.load_data()
	_check(int(data.get("format", 0)) == TimeTrial.SAVE_FORMAT and (data.maps as Dictionary).has("tropical"),
		"los récords del formato de antes pasan al mapa por su nombre")
	var migrated: Dictionary = data.maps.tropical.versions[0]
	_check(float(migrated.top[0].time) == 90.0 and migrated.has("ghost"), "y quedan guardados (con su fantasma)")
	_check(TimeTrial.records_of(tropical).is_empty(),
		"pero hechos con las olas de antes de las series, quedan archivados (no se comparan)")
	# Los que siguen hacen de cuenta que son de las olas de ahora.
	migrated["waves"] = WaveManager.FIXED_VERSION
	_check(int(TimeTrial._read().get("format", 0)) == TimeTrial.SAVE_FORMAT, "el archivo queda guardado en el formato nuevo")
	# Reordenar: el mapa se encuentra por nombre y el número se actualiza.
	data.maps.tropical.order = 77
	_check(not TimeTrial._version(data, tropical, false).is_empty() and int(data.maps.tropical.order) == tropical.order,
		"si el mapa cambió de número, sus récords se encuentran por el nombre y el número se actualiza")
	# Renombrar el archivo: se encuentra por el número y pasa al nombre nuevo.
	data.maps["tropical_viejo"] = data.maps.tropical
	data.maps.erase("tropical")
	var v := TimeTrial._version(data, tropical, false)
	_check(not v.is_empty() and (data.maps as Dictionary).has("tropical") and not (data.maps as Dictionary).has("tropical_viejo"),
		"si el mapa cambió de nombre, sus récords se encuentran por el número y pasan al nombre nuevo")
	# Un mapa borrado con otro número: sus récords quedan guardados, nadie los adopta.
	data.maps["borrado"] = {"order": 999, "versions": [{"shape": {}, "top": [_record(10.0)]}]}
	TimeTrial._version(data, tropical, false)
	_check((data.maps as Dictionary).has("borrado"), "los récords de un mapa que ya no está quedan guardados")
	# El número de un mapa que existe nunca se adopta (cada uno tiene los suyos).
	var other := maps[TrackMap.index_of("classic")]
	data.maps["otro"] = {"order": other.order, "versions": []}
	data.maps.erase("classic")
	var mine := TimeTrial._map_entry(data, tropical, false)
	_check(not mine.is_empty() and (data.maps as Dictionary).has("otro"), "no se adoptan récords con el número de otro mapa")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE_PATH))


## La huella: un récord vale solo en la pista donde se hizo.
func _test_shape() -> void:
	var tropical := TrackMap.all()[TrackMap.index_of("tropical")]
	var shape := tropical.track_shape()
	_check(TrackMap.same_shape(shape, shape), "una pista es igual a sí misma")
	# Un retoque chiquito (un punto movido 1 m) sigue siendo la misma pista.
	var nudged := TrackMap.from_dict(tropical.to_dict())
	nudged.path[3] += Vector2(1.0, 0.0)
	_check(TrackMap.same_shape(shape, nudged.track_shape()), "mover un punto 1 m no cambia la pista para los récords")
	var moved := TrackMap.from_dict(tropical.to_dict())
	moved.path[3] += Vector2(40.0, 25.0)
	_check(not TrackMap.same_shape(shape, moved.track_shape()), "cambiar el recorrido sí")
	var laps := TrackMap.from_dict(tropical.to_dict())
	laps.laps += 1
	_check(not TrackMap.same_shape(shape, laps.track_shape()), "cambiar las vueltas también")
	var wide := TrackMap.from_dict(tropical.to_dict())
	wide.half_width += 4.0
	_check(not TrackMap.same_shape(shape, wide.track_shape()), "y cambiar el ancho")
	var rocks := TrackMap.from_dict(tropical.to_dict())
	rocks.rock_count += 5
	rocks.ring_count += 5
	_check(TrackMap.same_shape(shape, rocks.track_shape()), "las rocas y los aros no cuentan")
	# Pista cambiada: los récords viejos quedan archivados; si vuelve, vuelven.
	moved.id = tropical.id
	moved.order = tropical.order
	var data := {"format": TimeTrial.SAVE_FORMAT, "maps": {}}
	TimeTrial._version(data, tropical, true)["top"] = [_record(80.0)]
	_check(TimeTrial._version(data, moved, false).is_empty(), "con la pista cambiada no aparecen los récords viejos")
	TimeTrial._version(data, moved, true)["top"] = [_record(95.0)]
	_check((data.maps.tropical.versions as Array).size() == 2, "los viejos quedan archivados, no se borran")
	_check(float(TimeTrial._version(data, tropical, false).top[0].time) == 80.0, "si la pista vuelve a ser la de antes, vuelven sus récords")
	# El anillo también tiene huella.
	var ring := TrackMap.all()[TrackMap.index_of("classic")]
	_check(TrackMap.same_shape(ring.track_shape(), ring.track_shape()) and not TrackMap.same_shape(ring.track_shape(), shape),
		"el anillo tiene su propia huella")


## El mapa elegido se guarda por nombre y número.
func _test_settings() -> void:
	var saved := GameSettings.track_layout
	# No pisar la configuración de quien juega (ni la que miran otros tests).
	var saved_file := FileAccess.get_file_as_string(GameSettings.PATH) if FileAccess.file_exists(GameSettings.PATH) else ""
	var tropical := TrackMap.all()[TrackMap.index_of("tropical")]
	_check(TrackMap.find("tropical", 999) == TrackMap.index_of("tropical"), "un mapa se encuentra por su nombre")
	_check(TrackMap.find("no_existe", tropical.order) == TrackMap.index_of("tropical"), "o por su número si el nombre ya no está")
	_check(TrackMap.find("no_existe", 999) == TrackMap.default_index(), "si no está ninguno, el mapa por defecto")
	GameSettings.track_layout = TrackMap.index_of("tropical")
	GameSettings.save_settings()
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.PATH)
	_check(cfg.get_value("gameplay", "map", "") == "tropical" and int(cfg.get_value("gameplay", "map_order", -1)) == tropical.order
		and not cfg.has_section_key("gameplay", "track_layout"),
		"la configuración guarda el mapa por nombre y número")
	GameSettings.track_layout = saved
	if saved_file.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	else:
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		f.store_string(saved_file)
		f.close()
