extends SceneTree
## Capturas del menú principal (sus tres estilos y el paso de "cuántos
## juegan") y de la pantalla de la partida de cada modo (cada pestaña), para
## revisarlos a ojo.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_menu.gd -- carpeta [qué]
## `qué`: principal, partida (sin nada: todo; varios separados por comas).
## Deja en la carpeta menu_<estilo>_<qué>.png y partida_<modo>_<pestaña>.png.

var out := "user://"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var only := (args[1] if args.size() > 1 else "").split(",", false)
	if root.get_node_or_null("AudioManager") == null:
		var audio: Node = load("res://autoload/audio_manager.gd").new()
		audio.name = "AudioManager"
		root.add_child(audio)
	# El menú guarda lo que se elige: al terminar, las opciones guardadas
	# vuelven a como estaban (si no, después fallan los tests de "por defecto").
	var had := FileAccess.file_exists(GameSettings.PATH)
	var backup := FileAccess.get_file_as_bytes(GameSettings.PATH) if had else PackedByteArray()
	GameSettings.load_settings()
	CharacterSelect.someone_played = true
	if only.is_empty() or only.has("principal"):
		await _main_menus()
	if only.is_empty() or only.has("partida"):
		await _setups()
	if had:
		FileAccess.open(GameSettings.PATH, FileAccess.WRITE).store_buffer(backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	quit()


func _open() -> CharacterSelect:
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await _frames(3)
	return menu


## Los tres menús principales: los modos (con otro modo marcado en cada uno)
## y el paso de cuántos juegan.
func _main_menus() -> void:
	var names := ["a_mar", "b_partida", "c_tarjetas"]
	for style in names.size():
		GameSettings.menu_style = style
		GameSettings.game_mode = GameSettings.GameMode.RACE
		GameSettings.player_count = 2
		var menu := await _open()
		await _backdrop_ready(menu)
		await _shot("menu_%s_1_modos" % names[style])
		menu.menu.move(Vector2i(0, 1) if style < 2 else Vector2i(1, 0))
		menu.menu.move(Vector2i(0, 1) if style < 2 else Vector2i(1, 0))
		menu.menu.move(Vector2i(0, 1) if style < 2 else Vector2i(1, 0))
		await _shot("menu_%s_2_sumo" % names[style])
		menu.menu.accept()
		await _shot("menu_%s_3_cuantos" % names[style])
		menu.queue_free()
		await _frames(3)


## Espera a que el fondo 3D esté armado y haya aparecido del todo.
func _backdrop_ready(menu: CharacterSelect) -> void:
	if menu.backdrop == null:
		return
	var waited := 0
	while not (menu.backdrop.built() and menu.backdrop.world != null) and waited < 2000:
		await process_frame
		waited += 1
	var clock := 0.0
	while clock < 1.5:
		await process_frame
		clock += root.get_process_delta_time()
	# La carrera de fondo: que el grupo ya esté andando.
	if menu.backdrop.kind == MenuBackdrop.Kind.MATCH:
		clock = 0.0
		while clock < 6.0:
			await process_frame
			clock += root.get_process_delta_time()


## La pantalla de la partida de cada modo: cada pestaña, y algunas filas.
func _setups() -> void:
	GameSettings.player_count = 2
	GameSettings.track_layout = TrackMap.find("tropical")
	GameSettings.race_laps = 0
	GameSettings.free_open_sea = true
	var menu := await _open()
	for mode in GameSettings.MODE_NAMES.size():
		menu.go_setup(mode)
		await _frames(3)
		var tag := String(MenuPhotos.MODES[mode])
		var setup := menu.setup
		for t in setup.tab_names().size():
			setup.tab = t
			setup.row = 0
			setup.zone = MatchSetup.Zone.GRID if t == 0 else MatchSetup.Zone.ROWS
			setup.refresh()
			await _shot("partida_%s_%d_%s" % [tag, t, String(setup.tab_names()[t]).to_lower()])
			var rows := setup.tab_rows()
			for r in range(1, rows.size()):
				setup.row = r
				setup.refresh()
				await _shot("partida_%s_%d_%s_%d" % [tag, t, String(setup.tab_names()[t]).to_lower(), r])
		if mode == GameSettings.GameMode.RACE:
			# Otro mapa, de noche y con tormenta; el cursor en las pestañas y
			# en los botones.
			menu.set_track_layout(TrackMap.find("ocho"))
			GameSettings.time_of_day = GameSettings.TimeOfDay.NIGHT
			GameSettings.weather = GameSettings.Weather.STORM
			setup.tab = 0
			setup.zone = MatchSetup.Zone.TABS
			setup.refresh()
			await _shot("partida_race_3_noche_pestanias")
			setup.zone = MatchSetup.Zone.BUTTONS
			setup.button = 1
			setup.refresh()
			await _shot("partida_race_4_botones")
			GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
			GameSettings.weather = GameSettings.Weather.SUNNY
			menu.set_track_layout(TrackMap.find("tropical"))
		if mode == GameSettings.GameMode.FREE:
			setup.tab = 0
			setup.zone = MatchSetup.Zone.GRID
			setup.move(Vector2i(1, 0))
			setup.move(Vector2i(0, 1))
			await _shot("partida_free_3_en_un_mapa")
	menu.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Espera a que la tabla llegue a su lugar y captura.
func _shot(shot_name: String) -> void:
	await _frames(4)
	var clock := 0.0
	var frames := 0
	while clock < 0.8 or frames < 12:
		await process_frame
		clock += root.get_process_delta_time()
		frames += 1
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(shot_name + ".png"))
	print("captura: ", shot_name)
