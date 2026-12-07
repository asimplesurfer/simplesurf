extends "res://tests/test_base.gd"
## El HUD de carrera: la cuenta regresiva arriba (como el contador de trucos,
## contorno 8), sin los carteles del handicap ni del rebufo, el puesto grande,
## y el minimapa de hilos: la pista entera siempre a la vista, quieta (ni se
## mueve ni gira), con la flecha del jugador girando según su rumbo real, y
## sus 3 estilos (la J pasa al siguiente).


func run() -> void:
	print("HUD de carrera (cuenta regresiva, puesto y minimapa):")
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	TrackMinimap.style = TrackMinimap.Style.THREADS

	var config := RaceConfig.create(1, 3, 1)
	_main = load("res://main.tscn").instantiate()
	(_main.get_node("RaceManager") as RaceManager).config = config
	root.add_child(_main)
	await process_frame
	await process_frame
	_race = _main.get_node("RaceManager") as RaceManager
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_rider = _race.humans()[0]
	var hud: Hud = (_main.get_node("Views") as SplitScreen).huds[0]

	# La cuenta regresiva: arriba (donde va el contador de trucos), con
	# contorno 8; el cartel del centro no la muestra.
	await _wait(0.5)
	var cd := hud._countdown_label
	_check(_race.state == RaceManager.State.COUNTDOWN and cd.visible and cd.text == "3",
		"se ve la cuenta regresiva (%s)" % cd.text)
	_check(is_equal_approx(cd.offset_top, Hud.TRICK_BOX.position.y) and cd.anchor_top == 0.0,
		"la cuenta regresiva va arriba (%.0f px)" % cd.offset_top)
	_check(cd.get_theme_constant("outline_size") == Hud.HUD_OUTLINE,
		"la cuenta regresiva tiene contorno %d" % cd.get_theme_constant("outline_size"))
	_check(not hud._center_label.visible, "el cartel del centro no muestra la cuenta")
	await _wait_race()
	_check(hud._countdown_label.visible and hud._countdown_label.text == "¡YA!", "al largar dice ¡YA! (arriba)")
	await _wait(1.0)
	_check(not hud._countdown_label.visible, "después se va")

	# Sin los carteles del handicap (×1.3 al lado del nitro) ni del rebufo.
	_check(not "_nitro_label" in hud and not "_slip_label" in hud,
		"no hay cartel del multiplicador de nitro ni del rebufo")
	for c in _all_labels(hud._root):
		var t := (c as Label).text
		if t.begins_with("×") or t.begins_with("Rebufo"):
			_check(false, "un cartel muestra '%s'" % t)

	# El puesto: el doble de grande (128) y con contorno 8.
	var place := hud._place_label
	_check(place.visible and place.get_theme_font_size("font_size") == Hud.PLACE_FONT and Hud.PLACE_FONT == 128,
		"el puesto es grande (%d)" % place.get_theme_font_size("font_size"))
	_check(place.get_theme_constant("outline_size") == Hud.HUD_OUTLINE,
		"el puesto tiene contorno %d" % place.get_theme_constant("outline_size"))

	# El minimapa de hilos: se ve, con la pista entera adentro del control.
	var minimap := hud._root.find_child("Minimap", true, false) as TrackMinimap
	_check(minimap != null and minimap.visible and minimap.custom_minimum_size.x > 80.0,
		"se ve el minimapa (%s)" % (minimap.custom_minimum_size if minimap else Vector2.ZERO))
	if minimap == null:
		await _end()
		return
	_check(_whole_track_inside(minimap), "la pista entera entra en el minimapa")

	# Quieto: la proyección no se mueve con el jugador.
	var off := minimap._map_off
	var sc := minimap._map_scale
	await _wait(0.6)
	_check(minimap._map_off == off and minimap._map_scale == sc, "el mapa queda quieto (no sigue al jugador)")

	# La flecha del jugador gira según su rumbo real.
	var want := Vector2(-sin(_rider.heading), -cos(_rider.heading)).angle() + PI * 0.5
	_check(minimap._me_ready and absf(angle_difference(minimap._me_ang, want)) < 0.01,
		"tu flecha apunta según tu rumbo real (%.2f y %.2f)" % [minimap._me_ang, want])
	var inside := Rect2(Vector2.ZERO, minimap.custom_minimum_size).grow(1.0).has_point(minimap._me_px)
	_check(inside, "tu flecha está adentro del mapa (%s)" % minimap._me_px)

	# La J pasa al estilo siguiente (y vuelve al primero después del último).
	var shown := []
	for i in TrackMinimap.STYLES.size():
		shown.append(TrackMinimap.style)
		await _key(KEY_J)
		await process_frame
		_check(minimap._built_style == TrackMinimap.style
			and minimap.custom_minimum_size.x <= TrackMinimap.MAX_SIZE.x + 1.0
			and _whole_track_inside(minimap),
			"el minimapa '%s' se arma con la pista entera (%s)" % [TrackMinimap.STYLES[minimap._built_style], minimap.custom_minimum_size])
	_check(shown == range(TrackMinimap.STYLES.size()) and TrackMinimap.style == TrackMinimap.Style.THREADS,
		"con la J pasan los %d minimapas y vuelve al primero (%s)" % [TrackMinimap.STYLES.size(), str(shown)])
	_check(hud._message.visible and hud._message.text.begins_with("Minimapa 1/%d" % TrackMinimap.STYLES.size()),
		"al cambiar dice cuál es (%s)" % hud._message.text)
	await _end()


## Todos los puntos de los hilos (los bordes de la pista) entran en el control.
func _whole_track_inside(minimap: TrackMinimap) -> bool:
	var rect := Rect2(Vector2.ZERO, minimap.custom_minimum_size).grow(0.5)
	for line in minimap._edges_px + minimap._centers_px:
		for p in line:
			if not rect.has_point(p):
				return false
	return not minimap._edges_px.is_empty()


func _wait_race() -> void:
	var t := 0.0
	while _race.state == RaceManager.State.COUNTDOWN and t < 5.0:
		await process_frame
		t += get_process_delta_time()
	await process_frame


func _all_labels(node: Node) -> Array:
	var out := []
	for c in node.get_children():
		if c is Label and (c as Label).is_visible_in_tree():
			out.append(c)
		out.append_array(_all_labels(c))
	return out


func _end() -> void:
	TrackMinimap.style = TrackMinimap.Style.THREADS
	_main.queue_free()
	await process_frame
