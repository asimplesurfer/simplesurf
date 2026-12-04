extends "res://tests/test_base.gd"
## El HUD de carrera: la cuenta regresiva arriba (como el contador de trucos,
## contorno 8), sin los carteles del handicap ni del rebufo, el puesto grande,
## y el minimapa maqueta: sus 10 estilos (la J pasa al siguiente), solo las
## islas de al lado de la pista y el agua con los colores del agua del juego
## (cambian con el clima).


func run() -> void:
	print("HUD de carrera (cuenta regresiva, puesto y minimapa):")
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	TrackMinimap.style = TrackMinimap.Style.CLASSIC
	_check_water_colors()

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
	_check(place.get_global_rect().end.y <= hud._root.size.y and place.get_global_rect().end.x <= hud._root.size.x + 1.0,
		"el puesto entra en la pantalla (%s)" % place.get_global_rect())

	# El minimapa: se ve, con las islas de al lado de la pista nada más.
	var minimap := hud._root.find_child("Minimap", true, false) as TrackMinimap
	_check(minimap != null and minimap.visible and minimap.size.x > 100.0,
		"se ve el minimapa (%s)" % (minimap.size if minimap else Vector2.ZERO))
	if minimap == null:
		await _end()
		return
	var grounds := _course.registered("ground").size()
	var reach := _course.half_width + TrackMinimap.LAND_NEAR
	var far := 0
	for land in minimap._lands:
		var near := false
		for p in land[0] as PackedVector2Array:
			if absf(_course.track.lateral_of(Vector3(p.x, 0.0, p.y))) <= reach:
				near = true
				break
		if not near and not land[1]:
			far += 1
	_check(far == 0, "el minimapa no dibuja islas lejanas (%d islas en el mapa, %d dibujadas)" % [grounds, minimap._lands.size()])

	# La J pasa al estilo siguiente (y vuelve al primero después del último).
	var shown := []
	for i in TrackMinimap.STYLES.size():
		shown.append(TrackMinimap.style)
		await _key(KEY_J)
		await process_frame
		_check(minimap._built_style == TrackMinimap.style and minimap.custom_minimum_size.y > 50.0
			and minimap.custom_minimum_size.x <= TrackMinimap.MAX_SIZE.x,
			"el minimapa '%s' se arma (%s)" % [TrackMinimap.STYLES[minimap._built_style], minimap.custom_minimum_size])
	_check(shown == range(TrackMinimap.STYLES.size()) and TrackMinimap.style == TrackMinimap.Style.CLASSIC,
		"con la J pasan los 10 minimapas y vuelve al primero (%s)" % str(shown))
	_check(hud._message.visible and hud._message.text.begins_with("Minimapa 1/10"),
		"al cambiar dice cuál es (%s)" % hud._message.text)

	# El agua de la maqueta sigue a la del juego (acá, el atardecer).
	var mat := _water.shader_material()
	WaterPalette.apply_to_water(mat, WaterPalette.SUNSET)
	await _wait(TrackMinimap.WATER_REFRESH + 0.2)
	var spray: Color = mat.get_shader_parameter("spray_color")
	_check((minimap._water.far as Color).is_equal_approx(spray)
		and minimap._water == TrackMinimap.water_colors(WaterPalette.colors(WaterPalette.SUNSET)),
		"el agua del minimapa toma los colores del atardecer")
	WaterPalette.apply_to_water(mat, WaterPalette.DAY)
	await _end()


## Los colores del agua de la maqueta salen de WaterPalette (no están fijos).
func _check_water_colors() -> void:
	var day := WaterPalette.colors(WaterPalette.DAY)
	var cols := TrackMinimap.water_colors(day)
	_check((cols.far as Color).is_equal_approx(day.spray_color) and (cols.foam as Color).is_equal_approx(day.foam_color),
		"el agua del minimapa sale de los colores del agua (spray y espuma)")
	var near: Color = cols.near
	var shallow: Color = day.shallow_color
	_check(is_equal_approx(near.b, minf(shallow.b * TrackMinimap.WATER_NEAR_GAIN, 1.0)),
		"lo cercano es el agua poco profunda, más clara")
	var changed := true
	for climate in [WaterPalette.SUNSET, WaterPalette.NIGHT, WaterPalette.STORM]:
		var other := TrackMinimap.water_colors(WaterPalette.colors(climate))
		var differs := not (other.far as Color).is_equal_approx(cols.far) or not (other.near as Color).is_equal_approx(cols.near)
		changed = changed and differs
	_check(changed, "con otro clima el agua del minimapa cambia")
	var river := TrackMinimap.water_colors(WaterPalette.colors(WaterPalette.DAY, WaterPalette.RIVER))
	_check(not (river.near as Color).is_equal_approx(cols.near), "en el río, el agua del minimapa es la del río")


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
	TrackMinimap.style = TrackMinimap.Style.CLASSIC
	_main.queue_free()
	await process_frame
