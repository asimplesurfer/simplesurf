extends SceneTree
## Capturas del menú principal (el inicio, los modos, el paso de "cuántos
## juegan", los ajustes, personalizar y lo
## que va haciendo el surfista del fondo) y de la pantalla de la partida de
## cada modo (cada pestaña), para revisarlos a ojo.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --fixed-fps 60 --script res://tools/shot_menu.gd -- carpeta [qué]
## `qué`: principal, rutina, partida (sin nada: todo; varios separados por
## comas). Deja en la carpeta menu_<qué>.png, rutina_<vista>_<momento>.png y
## partida_<modo>_<pestaña>.png.
## "rutina" sigue al surfista del fondo hasta que hizo de todo (la curva
## cerrada, el derrape y el salto con truco) desde tres lados: como se ve en
## el menú, de costado y de atrás.

## El nombre de cada modo en los archivos.
const MODE_TAGS := ["race", "time_trial", "tricks", "sumo", "free"]
## Las vistas de la rutina: cuánto se gira al surfista (radianes).
const ROUTINE_VIEWS := {"frente": 0.0, "costado": 1.0, "atras": 2.5}
## La rutina se sigue como mucho este tiempo de juego (s).
const ROUTINE_TIME := 60.0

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
		await _main_menu()
	if only.is_empty() or only.has("rutina"):
		for view: String in ROUTINE_VIEWS:
			await _routine(view, ROUTINE_VIEWS[view])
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


## El menú principal: el inicio, los modos (con otro modo marcado), el paso de
## cuántos juegan, los ajustes y personalizar.
func _main_menu() -> void:
	GameSettings.game_mode = GameSettings.GameMode.RACE
	GameSettings.player_count = 2
	CharacterSelect.title_home = true
	CharacterSelect.home_choice = MainMenu.Home.SOLO
	var menu := await _open()
	await _backdrop_ready(menu)
	await _shot("menu_0_inicio")
	menu.menu.move(Vector2i(0, 3))
	await _shot("menu_0b_personalizar")
	menu.menu.move(Vector2i(0, -1))
	menu.menu.accept()
	await _shot("menu_0c_ajustes")
	menu.menu.move(Vector2i(-1, 0))
	menu.menu.move(Vector2i(0, 1))
	await _shot("menu_0d_ajustes_efectos")
	menu.menu.move(Vector2i(1, 0))
	menu.menu.back()
	menu.menu.set_home(MainMenu.Home.CUSTOMIZE)
	menu.menu.accept()
	await _frames(20)
	await _shot("menu_0e_personalizar_creador")
	menu.go_title()
	await _frames(3)
	menu.menu.set_home(MainMenu.Home.SOLO)
	menu.menu.accept()
	await _shot("menu_1_modos")
	for i in 3:
		menu.menu.move(Vector2i(0, 1))
	await _shot("menu_2_sumo")
	menu.menu.accept()
	await _shot("menu_3_cuantos")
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


## Sigue al surfista del fondo y captura cada cosa que hace: andando, en la
## curva cerrada, en el derrape y en el salto (agachado, en el aire y recién
## caído). `turned`: cuánto se lo gira (0: como se ve en el menú).
## Entre una captura y la otra el juego avanza sin dibujarse (si no, con el
## dibujo por software tardaría una eternidad).
func _routine(view: String, turned: float) -> void:
	GameSettings.game_mode = GameSettings.GameMode.RACE
	var menu := await _open()
	await _backdrop_ready(menu)
	var back := menu.backdrop
	back.routine.set_seed(11)
	back.turn(turned)
	var done := {}
	var last_act := -1
	var act_time := 0.0
	var air_time := -1.0
	var land_time := -1.0
	var clock := 0.0
	var step := 1.0 / 60.0
	RenderingServer.render_loop_enabled = false
	while clock < ROUTINE_TIME and done.size() < 9:
		await process_frame
		clock += step
		# Girado a mano: que no vuelva solo a su lugar.
		back.turn(0.0)
		var routine := back.routine
		var rider := back.rider
		if routine.act != last_act:
			last_act = routine.act
			act_time = 0.0
		act_time += step
		var in_air := rider.state_machine.current_name == &"airborne"
		if in_air:
			air_time = maxf(air_time, 0.0) + step
			land_time = -1.0
		elif air_time >= 0.0:
			air_time = -1.0
			land_time = 0.0
		elif land_time >= 0.0:
			land_time += step
		var what := ""
		if routine.act == MenuSurfer.Act.CRUISE and act_time >= 1.2 and land_time < 0.0:
			what = "1_andando"
		elif routine.act == MenuSurfer.Act.CARVE and act_time >= 0.6:
			what = "2_curva"
		elif routine.act == MenuSurfer.Act.DRIFT and act_time >= 0.6:
			what = "3_derrape"
		elif routine.act == MenuSurfer.Act.JUMP and not in_air and act_time >= 0.26 and air_time < 0.0:
			what = "4_salto_agachado"
		elif in_air and air_time >= 0.5:
			what = "7_salto_bajando"
		elif in_air and air_time >= 0.3:
			what = "6_salto_truco"
		elif in_air and air_time >= 0.1:
			what = "5_salto_despega"
		elif land_time >= 0.5:
			what = "9_festejo"
		elif land_time >= 0.12:
			what = "8_salto_cae"
		if what != "" and not done.has(what):
			done[what] = true
			RenderingServer.render_loop_enabled = true
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("rutina_%s_%s.png" % [view, what]))
			print("captura: rutina_%s_%s (a los %.1f s)" % [view, what, clock])
			RenderingServer.render_loop_enabled = false
			clock += step
	RenderingServer.render_loop_enabled = true
	menu.queue_free()
	await _frames(3)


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
		var tag := String(MODE_TAGS[mode])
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
