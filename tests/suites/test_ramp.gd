extends "res://tests/test_base.gd"
## La rampa (pieza "ramp"): se sube por la parte baja, lanza por la punta y
## da lo de un aro de nitro; flota con el agua; atrás y a los costados altos
## es un bloque que se choca; los bots la usan.


func run() -> void:
	_test_piece()
	await _test_ride()
	await _test_bots()


## La pieza sola (sin carrera): el mapa, el editor, los modelos.
func _test_piece() -> void:
	print("Rampa, la pieza:")
	var errors := PackedStringArray()
	var map := TrackMap.load_file(TEST_MAPS + "prueba_rampa.json", errors)
	_check(map != null and errors.is_empty(), "un mapa puede tener rampas (%s)" % "; ".join(errors))
	var ramps := map.make_pieces().filter(func(p: MapPiece) -> bool: return p is RampPiece)
	_check(ramps.size() == 4, "las rampas del mapa están (%d)" % ramps.size())
	_check(map.track_problems().is_empty(), "una rampa sobre la pista no la tapa (se pasa por arriba): %s" % "; ".join(map.track_problems()))
	var entry := MapPiece.create({"type": "ramp", "x": 0, "z": 0}).editor_entry()
	_check(entry.name == "Rampa" and entry.place == "point", "en el editor se pone con un clic")
	var rows := {}
	for row in entry.params:
		rows[row[0]] = row
	_check(rows.has("size") and rows["size"][2] == "level" and rows["size"][4].size() == RampPiece.SIZES.size(),
		"el tamaño se elige por nombre (chica, normal, grande)")
	_check(rows.has("reverse") and rows["reverse"][2] == "bool", "y se la puede dar vuelta con una casilla")
	var bad := PackedStringArray()
	MapPiece.create({"type": "ramp", "x": 0, "z": 0, "size": 7}, bad)
	_check(not bad.is_empty(), "un tamaño que no existe es un error del mapa")
	# Fuera de la pista, el mapa avisa.
	var off := TrackMap.from_dict({"id": "x", "ring_radius": 82, "half_width": 20,
		"pieces": [{"type": "ramp", "x": 0, "z": -60}]})
	_check(off.track_problems().size() == 1 and off.track_problems()[0].contains("rampa"),
		"una rampa que se sale de la pista se avisa")
	# El aspecto sale del ambiente; hoy todos usan el de hielo.
	_check(RampLook.look_for(WaterPalette.ICE) == "ice" and RampLook.look_for(WaterPalette.SEA) == RampLook.DEFAULT,
		"el aspecto sale del ambiente del mapa (los que no tienen uno propio usan el de hielo)")
	# Cada modelo tiene la pista donde el juego lleva al surfista.
	for level in RampPiece.SIZES.size():
		var mesh := IceModels.mesh("ramp_%d" % level)
		var size: Dictionary = RampPiece.SIZES[level]
		var worst := 0.0
		for i in 9:
			var t := 0.08 + 0.105 * i
			var half: float = float(size.half_width) * lerpf(RampPiece.ENTRY_FLARE, 1.0, t)
			for side: float in [-0.85, -0.4, 0.0, 0.4, 0.85]:
				var y := _mesh_top(mesh, side * half, (0.5 - t) * float(size.length))
				worst = maxf(worst, absf(y - RampPiece.deck_local(level, t)))
		_check(worst < 0.04, "el modelo %d tiene la pista donde va el surfista (diferencia máxima %.3f m)" % [level, worst])
		_check(mesh.surface_get_material(0) == IceLook.material(), "y es de hielo (sin contorno)")


## Lo más alto del modelo en (x, z): un rayo hacia abajo contra sus triángulos.
func _mesh_top(mesh: Mesh, x: float, z: float) -> float:
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var best := -INF
	var n := index.size() if not index.is_empty() else verts.size()
	for k in range(0, n, 3):
		var a := verts[index[k] if not index.is_empty() else k]
		var b := verts[index[k + 1] if not index.is_empty() else k + 1]
		var c := verts[index[k + 2] if not index.is_empty() else k + 2]
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, 50.0, z), Vector3.DOWN, a, b, c)
		if hit is Vector3:
			best = maxf(best, (hit as Vector3).y)
	return best


## Una carrera en el mapa de prueba, con una persona sola.
func _start(bots: Array = []) -> void:
	var config := RaceConfig.create(1 if bots.is_empty() else 0, 0, 1)
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for level: int in bots:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	_main = _main_on("prueba_rampa")
	_race = _main.get_node("RaceManager") as RaceManager
	_race.config = config
	_race.catchup_enabled = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_race.skip_countdown()


## Pone al surfista a `back` m antes de la entrada de la rampa (o, con `side`,
## corrido al costado), mirando hacia `dir` y a toda velocidad.
func _put(ramp: RampPiece, along: float, side: float, dir: Vector2) -> void:
	var fwd := ramp.direction()
	var p := Vector2(ramp.x, ramp.z) + fwd * along + Vector2(-fwd.y, fwd.x) * side
	_rider.deck = null
	if _rider.is_fallen() or not _rider.grounded:
		_rider.state_machine.transition_to(&"riding")
	_rider.grounded = true
	_teleport(Vector3(p.x, 0.0, p.y))
	_rider.heading = atan2(-dir.x, -dir.y)
	_rider.speed = _rider.stats.max_speed
	_rider.shove = Vector3.ZERO
	_rider.reset_nitro()
	_rider.motivation_timer = 0.0


func _test_ride() -> void:
	print("Rampa, usarla:")
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	await _start()
	(_main.get_node("WaveManager") as WaveManager).enabled = false
	_water.clear_swells()
	_rider = _race.humans()[0]
	# (El que corre los tests deja "atrás" apretado: frenaría en la subida.)
	_set_action(&"p1_down", false)
	var ramps := _course.registered("ramp")
	_check(ramps.size() == 4, "las rampas se anotan en la pista (los bots y las rocas las tienen en cuenta)")
	var ramp := ramps[0] as RampPiece
	var fwd := ramp.direction()
	var half_len := ramp.length() * 0.5
	# Mira hacia donde va la carrera en ese lugar.
	var loc := _course.track.locate_route(ramp.center())
	var race_dir := _course.aim_dir(Vector4(loc.x, loc.y, loc.z, 1.0))
	_check(fwd.dot(race_dir) > 0.99, "mira sola hacia donde va la carrera")
	# Las rocas del mapa no caen encima, ni en la entrada, ni donde se cae.
	var clear := true
	for rock in _course.rocks:
		for r in ramps:
			if (r as RampPiece).keeps_clear(rock.position, 6.0):
				clear = false
	_check(clear and not _course.rocks.is_empty(), "las rocas del mapa no caen en la rampa ni en su entrada ni donde se cae")

	# Entrando por la parte baja: sube pegado al hielo, cobra una vez y sale volando.
	_put(ramp, -half_len - 9.0, 0.0, fwd)
	var motivated := [0]
	var rings := [0]
	_rider.motivation_started.connect(func() -> void: motivated[0] += 1)
	_rider.ring_collected.connect(func() -> void: rings[0] += 1)
	var rewards_before := ramp._rewards
	var launches_before := ramp._launches
	var worst_gap := 0.0
	var climbed := 0.0
	var top := -INF
	var flew := false
	var could_trick := false
	var landed := false
	var nitro_after := 0.0
	for i in int(5.0 * FPS):
		await process_frame
		var local := ramp.to_local(_rider.position)
		if _rider.grounded and _rider.deck == ramp and absf(local.y) < half_len - 1.0 and local.y > -half_len * 0.4:
			# Arriba de la rampa: los pies en la superficie que se dibuja.
			worst_gap = maxf(worst_gap, absf(_rider.position.y - ramp.deck_height(_rider.position)))
			climbed = maxf(climbed, _rider.position.y - _water_height_here())
		if _state() == &"airborne":
			if not flew:
				nitro_after = _rider.nitro
			flew = true
			could_trick = could_trick or _rider.can_trick
			top = maxf(top, _rider.position.y - _water_height_here())
		elif flew:
			landed = true
			break
	_check(worst_gap < 0.03, "sube con la tabla apoyada en el hielo: ni hundida ni flotando (%.3f m)" % worst_gap)
	_check(climbed > ramp.lip_height() * 0.6, "lo levanta (%.1f m sobre el agua antes de la punta)" % climbed)
	_check(flew and ramp._launches == launches_before + 1, "en la punta sale volando")
	_check(top > ramp.lip_height() + 1.5, "bien más alto que la punta (%.1f m; la punta está a %.1f)" % [top, ramp.lip_height()])
	_check(could_trick, "y puede hacer trucos, como en cualquier salto")
	_check(ramp._rewards == rewards_before + 1 and rings[0] == 1 and motivated[0] == 1,
		"da nitro y motivación una sola vez por pasada (%d)" % (ramp._rewards - rewards_before))
	_check(nitro_after >= _rider.stats.ring_nitro * 0.99, "el nitro de un aro (%.2f)" % nitro_after)
	_check(landed and not _rider.is_fallen() and _rider.deck == null, "cae al agua parado y sigue")
	var past := ramp.to_local(_rider.position).y
	_check(past > half_len + 6.0, "cae bien pasada la rampa (%.0f m después de la punta)" % (past - half_len))

	# Más despacio, más bajo: llegando lento a la punta el salto es más chico.
	_put(ramp, half_len - 2.5, 0.0, fwd)
	_rider.position.y = ramp.deck_point(1.0 - 2.5 / ramp.length()).y
	_rider.speed = 4.0
	var top_slow := -INF
	var flew_slow := false
	for i in int(5.0 * FPS):
		await process_frame
		if _state() == &"airborne":
			flew_slow = true
			top_slow = maxf(top_slow, _rider.position.y - _water_height_here())
		elif flew_slow:
			break
	_check(flew_slow and top_slow < top - 1.0 and not _rider.is_fallen(),
		"llegando despacio el salto es más bajo (%.1f m contra %.1f)" % [top_slow, top])
	await _wait(0.5)

	# El tamaño: la grande levanta bien más que la chica.
	var tops := {}
	for k: int in [1, 2]:
		var other := ramps[k] as RampPiece
		_put(other, -other.length() * 0.5 - 9.0, 0.0, other.direction())
		var best := -INF
		var up := false
		for i in int(5.0 * FPS):
			await process_frame
			if _state() == &"airborne":
				up = true
				best = maxf(best, _rider.position.y - _water_height_here())
			elif up:
				break
		tops[other.size] = best
		await _wait(0.3)
	_check(tops[2] > tops[0] + 2.0 and top > tops[0] and tops[2] > top,
		"la grande da un salto bien más alto que la chica (%.1f / %.1f / %.1f m)" % [tops[0], top, tops[2]])

	# Por atrás (de frente a la pared): se cae y queda al costado, fuera del bloque.
	_put(ramp, half_len + 9.0, 0.0, -fwd)
	var fell := false
	for i in int(2.0 * FPS):
		await process_frame
		if _rider.is_fallen():
			fell = true
			break
	var after := ramp.to_local(_rider.position)
	_check(fell, "chocarla por atrás tira de la tabla")
	_check(not ramp._in_block(after) and absf(after.x) > ramp.half_width_at(1.0) + RampPiece.SHOULDER,
		"y deja al costado, fuera del bloque (a %.1f m del medio)" % absf(after.x))
	var facing := Vector2(_rider.forward().x, _rider.forward().z)
	_check(facing.dot(race_dir) > 0.9, "mirando hacia donde sigue la carrera")
	await _mash_until_standing(12.0, 6.0)
	var again := false
	for i in int(2.0 * FPS):
		await process_frame
		again = again or _rider.is_fallen()
	_check(not again and ramp.to_local(_rider.position).y > after.y + 8.0, "al levantarse sigue de largo: no la vuelve a chocar")

	# De costado: por la parte baja se sube; por la alta es pared.
	_put(ramp, -half_len * 0.75, ramp.entry_half_width() + 4.0, -Vector2(-fwd.y, fwd.x))
	var got_on := false
	var fell_low := false
	for i in int(1.5 * FPS):
		await process_frame
		got_on = got_on or _rider.deck == ramp
		fell_low = fell_low or _rider.is_fallen()
	_check(got_on and not fell_low, "de costado por la parte baja se sube sin caerse")
	_put(ramp, half_len * 0.6, ramp.entry_half_width() + 5.0, -Vector2(-fwd.y, fwd.x))
	var fell_high := false
	for i in int(1.5 * FPS):
		await process_frame
		fell_high = fell_high or _rider.is_fallen()
	_check(fell_high, "de costado por la parte alta se choca")
	await _mash_until_standing(12.0, 6.0)

	# Flota: con una ola grande pasando por abajo sube con ella, y el agua
	# nunca tapa la mitad de arriba (de donde se sale volando; la de abajo va
	# al ras y una ola la moja). Y se dibuja donde está.
	_put(ramp, -half_len - 40.0, 12.0, fwd)
	var normal := await _swell_under(ramp, 3.0, 5.5)
	_check(normal.rose > 0.5, "sube con la ola que le pasa por abajo (%.1f m)" % normal.rose)
	_check(normal.under < 0.03, "el agua nunca tapa la mitad de arriba (lo más que la pasó: %.2f m)" % normal.under)
	_check(normal.step < RampPiece.STEP * 0.6, "y la entrada sigue al ras del agua: se puede subir igual (escalón de %.2f m)" % normal.step)
	_check(normal.drawn_off < 0.01, "se dibuja justo donde lleva al surfista (%.3f m)" % normal.drawn_off)
	# La ola más grande de una carrera (4 m) y una gigante del modo trucos.
	var biggest := await _swell_under(ramp, 4.0, 7.0)
	_check(biggest.under < 0.03 and biggest.step < RampPiece.STEP * 0.6,
		"con la ola más grande de una carrera, igual (agua %.2f m, escalón %.2f m)" % [biggest.under, biggest.step])
	var giant := await _swell_under(ramp, 10.0, 18.0)
	_check(giant.under < 0.03, "y con una gigante del modo trucos la punta sigue afuera (agua %.2f m)" % giant.under)

	# Con los choques apagados (como las rocas) no hace nada.
	_course.hazards_enabled = false
	_put(ramp, -half_len - 6.0, 0.0, fwd)
	var touched := false
	for i in int(1.5 * FPS):
		await process_frame
		touched = touched or _rider.deck == ramp or _state() == &"airborne"
	_check(not touched, "con los obstáculos apagados no hace nada")
	_course.hazards_enabled = true
	_set_action(&"p1_down", true)
	_main.queue_free()
	_rider = null
	await _wait(0.1)


## Pasa una ola grande (de la punta a la entrada) por abajo de la rampa y
## mide: cuánto subió, lo más que el agua tapó la mitad de arriba de la
## pista, el escalón más alto de la entrada sobre el agua y cuánto se corrió
## el dibujo de donde dice el juego.
func _swell_under(ramp: RampPiece, amp: float, width: float) -> Dictionary:
	_water.clear_swells()
	await _wait(0.2)
	var fwd := ramp.direction()
	var half_len := ramp.length() * 0.5
	var swell := Swell.new()
	swell.center = Vector2(ramp.x, ramp.z) + fwd * (half_len + width * 2.5)
	swell.direction = -fwd
	swell.speed = 5.0
	swell.max_amplitude = amp
	swell.amplitude = amp
	swell.width = width
	swell.half_length = 30.0
	swell.lifetime = 100.0
	swell.grow_time = 0.01
	_water.add_swell(swell)
	var calm_y := ramp.center().y
	var out := {"rose": 0.0, "under": 0.0, "step": 0.0, "drawn_off": 0.0}
	for i in int((ramp.length() + width * 5.0) / swell.speed * FPS):
		await process_frame
		out.rose = maxf(out.rose, ramp.center().y - calm_y)
		var front := ramp.deck_point(0.0)
		out.step = maxf(out.step, front.y - _water.height_at(front.x, front.z))
		for k in 6:
			var t := RampPiece.DRY_FROM + (1.0 - RampPiece.DRY_FROM) * k / 5.0
			for side: float in [-0.9, 0.0, 0.9]:
				var p := ramp.deck_point(t, side * ramp.half_width_at(t))
				out.under = maxf(out.under, _water.height_at(p.x, p.z) - p.y)
		var lip_drawn: Vector3 = ramp._node.global_transform * Vector3(0.0, RampPiece.deck_local(ramp.size, 1.0), -half_len)
		out.drawn_off = maxf(out.drawn_off, lip_drawn.distance_to(ramp.deck_point(1.0)))
	_water.clear_swells()
	return out


## Una carrera de bots en un mapa con rampas: la terminan, las usan y casi
## no las chocan.
func _test_bots() -> void:
	print("Rampa, los bots:")
	await _start([1, 2, 4])
	var ramps := _course.registered("ramp")
	var crashes := [0]
	for r in _race.racers:
		r.crashed.connect(func() -> void:
			for item in ramps:
				var ramp := item as RampPiece
				var local := ramp.to_local(r.position)
				if absf(local.x) < ramp.solid_half_width() + 4.0 and absf(local.y) < ramp.solid_half_depth() + 4.0:
					crashes[0] += 1)
	var frames := 0
	while _race.state != RaceManager.State.FINISHED and frames < 150 * FPS:
		await process_frame
		frames += 1
	var done := 0
	for r in _race.racers:
		done += 1 if _race.finished(r) else 0
	_check(done == _race.racers.size(), "los bots terminan la vuelta (%d de %d, en %.0f s)" % [done, _race.racers.size(), frames / float(FPS)])
	var launches := 0
	for item in ramps:
		launches += (item as RampPiece)._launches
	_check(launches >= 6, "los bots usan las rampas (%d saltos de %d posibles)" % [launches, ramps.size() * _race.racers.size()])
	_check(crashes[0] <= 2, "y casi no las chocan (%d choques)" % crashes[0])
	_main.queue_free()
	await _wait(0.1)
