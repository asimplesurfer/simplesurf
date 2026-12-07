extends SceneTree
## Capturas de "Elegí tu surfista" (elegir surfista y personalizarlo), para
## revisarlo a ojo con 1, 2, 3 y 4 jugadores.
##
## Uso (con pantalla, o con xvfb-run):
##   godot --path . --rendering-driver opengl3 --script res://tools/shot_select.gd -- carpeta [video]
## Deja en la carpeta sel_<jugadores>_<qué>.png: sin unirse, la grilla de
## surfistas, cada pestaña del creador, listo, y varios jugadores a la vez
## (cada uno en algo distinto).
##
## Con "video" (y --fixed-fps 30), guarda cuadro por cuadro un recorrido con
## un jugador: se une, pasa por los surfistas, personaliza y queda listo.
##   ffmpeg -framerate 30 -i carpeta/cuadro_%04d.png -pix_fmt yuv420p sel.mp4

var out := "user://"
var _frame := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	# El menú guarda lo que se elige: al terminar, las opciones guardadas
	# vuelven a como estaban (si no, después fallan los tests de "por defecto").
	var had := FileAccess.file_exists(GameSettings.PATH)
	var backup := FileAccess.get_file_as_bytes(GameSettings.PATH) if had else PackedByteArray()
	if args.size() > 1 and args[1] == "video":
		await _video()
	else:
		for count in [1, 2, 3, 4]:
			await _shots(count)
	if had:
		FileAccess.open(GameSettings.PATH, FileAccess.WRITE).store_buffer(backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	quit()


func _open(count: int) -> CharacterSelect:
	CharacterSelect.someone_played = true
	CharacterSelect.backdrops = false
	GameSettings.game_mode = GameSettings.GameMode.RACE
	GameSettings.player_count = count
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await _frames(3)
	menu.go_players()
	await _frames(3)
	return menu


func _shots(count: int) -> void:
	var menu := await _open(count)
	await _shot(menu, "sel_%d_0_libre" % count)
	menu._players_action(InputSetup.KEYBOARD, "accept")
	for pad in count - 1:
		menu._players_action(pad, "accept")
	await _shot(menu, "sel_%d_1_surfistas" % count)
	var c := menu.cards[0]
	if count == 1:
		c.move(Vector2i(1, 0))
		c.move(Vector2i(1, 0))
		await _shot(menu, "sel_1_2_otro_surfista")
		c.accept()
		await _shot(menu, "sel_1_3_en_listo")
		c.move(Vector2i(-1, 0))
		c.accept()
		for t in PlayerCard.TABS.size():
			await _shot(menu, "sel_1_4_%s" % String(PlayerCard.TABS[t][0]).to_lower())
			if t == 1:
				c.move(Vector2i(0, 1))
				c.move(Vector2i(0, 1))
				c.move(Vector2i(1, 0))
				await _shot(menu, "sel_1_4_cara_boca")
			if t == 3:
				# La ropa con todas sus filas: lycra, bikini abajo y estampado.
				c.data().top_index = CharacterData.LYCRA
				c.data().bottom_index = CharacterData.BIKINI
				c.move(Vector2i(0, 1))
				c.move(Vector2i(0, 1))
				c.move(Vector2i(0, 1))
				c.move(Vector2i(1, 0))
				await _shot(menu, "sel_1_4_ropa_completa")
			c.shift_tab(1)
		c.move(Vector2i(0, -1))
		await _shot(menu, "sel_1_5_en_pestanias")
		c.toggle_ready()
		await _shot(menu, "sel_1_6_listo")
	else:
		# Cada uno en algo distinto.
		c.accept()
		c.move(Vector2i(-1, 0))
		c.accept()
		c.shift_tab(1)
		c.move(Vector2i(0, 1))
		menu.cards[1].move(Vector2i(1, 0))
		menu.cards[1].move(Vector2i(0, 1))
		if count >= 3:
			menu.cards[2].move(Vector2i(1, 0))
			menu.cards[2].move(Vector2i(1, 0))
			menu.cards[2].toggle_ready()
		if count >= 4:
			menu.cards[2].back()
			menu.cards[2].open_editor()
			menu.cards[2].tab = 3
			menu.cards[2].data().top_index = CharacterData.LYCRA
			menu.cards[2].data().bottom_index = CharacterData.BIKINI
			menu.cards[2].data().shorts_pattern_index = 3
			menu.cards[2].row = 7
			menu.cards[2].refresh()
			menu.cards[3].accept()
			menu.cards[3].accept()
		await _shot(menu, "sel_%d_2_mezcla" % count)
		c.shift_tab(4)
		menu.cards[1].open_editor()
		menu.cards[1].shift_tab(2)
		await _shot(menu, "sel_%d_3_tabla_y_pelo" % count)
		if count >= 3:
			# En los paneles angostos, lo más ancho que marca la tabla (no tiene
			# que salirse del panel) y una barra.
			c.close_editor()
			c.accept()
			c.move(Vector2i(-1, 0))
			var c2 := menu.cards[1]
			c2.tab = 4
			c2.zone = PlayerCard.Zone.TABS
			c2.refresh()
			for i in range(2, count):
				var other := menu.cards[i]
				if other.is_ready:
					other.toggle_ready()
				other.open_editor()
				if i == 2:
					other.tab = 0
					other.row = 1
				else:
					other.zone = PlayerCard.Zone.BUTTONS
					other.button = 0
				other.refresh()
			await _shot(menu, "sel_%d_4_cursores" % count)
	menu.queue_free()
	await _frames(3)


func _video() -> void:
	var menu := await _open(1)
	var c := menu.cards[0]
	var plan := [
		[20, func() -> void: menu._players_action(InputSetup.KEYBOARD, "accept")],
		[25, func() -> void: c.move(Vector2i(1, 0))],
		[25, func() -> void: c.move(Vector2i(1, 0))],
		[25, func() -> void: c.move(Vector2i(0, 1))],
		[25, func() -> void: c.accept()],
		[25, func() -> void: c.move(Vector2i(-1, 0))],
		[25, func() -> void: c.accept()],
		[25, func() -> void: c.move(Vector2i(0, 1))],
		[20, func() -> void: c.move(Vector2i(1, 0))],
		[25, func() -> void: c.move(Vector2i(0, 1))],
		[25, func() -> void: c.shift_tab(1)],
		[20, func() -> void: c.move(Vector2i(1, 0))],
		[20, func() -> void: c.move(Vector2i(0, 1))],
		[20, func() -> void: c.move(Vector2i(1, 0))],
		[30, func() -> void: c.shift_tab(4)],
		[25, func() -> void: c.move(Vector2i(0, 1))],
		[25, func() -> void: c.move(Vector2i(1, 0))],
		[30, func() -> void: c.toggle_ready()],
		[40, func() -> void: pass],
	]
	for item in plan:
		(item[1] as Callable).call()
		for i in int(item[0]):
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("cuadro_%04d.png" % _frame))
			_frame += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Espera a que estén todas las fotos y la tabla en su lugar, y captura.
func _shot(menu: CharacterSelect, shot_name: String) -> void:
	await _frames(4)
	var waited := 0
	while menu._thumbs.pending() > 0 and waited < 600:
		await process_frame
		waited += 1
	await _frames(45)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(shot_name + ".png"))
	print("captura: ", shot_name)
