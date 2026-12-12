class_name CharacterSelect
extends Control
## Menú del juego, en tres pantallas:
## 1. Menú principal (MainMenu, sobre el fondo 3D de MenuBackdrop): el inicio
##    (Un jugador, Multijugador, Ajustes y Personalizar); en "Un jugador" se
##    elige el modo (carrera, contrarreloj, trucos, sumo o libre) y, en los
##    modos de más de una persona, cuántos juegan (de 1 a 4).
## 2. "Elegí tu surfista": un panel por jugador (PlayerCard). Cada persona se
##    une apretando A / ESPACIO con su mando o el teclado (el teclado es de una
##    sola persona), elige un surfista de la grilla (el suyo o uno armado) y,
##    si quiere, lo personaliza; todos a la vez. Cuando todos están listos,
##    sigue.
## 3. La partida del modo elegido (MatchSetup): el mapa, las reglas y el
##    ambiente, solo lo que ese modo usa. De ahí arranca. Cada jugador juega
##    con el dispositivo con el que se unió.
## El modo Online (Multijugador) tiene además su pantalla (OnlineMenu,
## "online"): primero el nombre, después el surfista y ahí la lista de
## partidas y la sala; la partida que se arma va en MatchSetup.
## "Personalizar" abre la pantalla 2 solo para el J1, ya en el creador, y al
## terminar vuelve al inicio (sin partida).
## Sin tocar nada 10 s arranca la demo (carrera de bots). Apenas alguien usa
## el juego (teclado, mouse o mando) la demo ya no arranca sola.

signal start_requested
## Eligió el modo libre (mar abierto).
signal sandbox_requested
## Eligió el modo trucos.
signal tricks_requested
## Eligió el modo sumo.
signal sumo_requested
## La configuración de la última partida que se abrió desde este menú.
var started_config: RaceConfig

const RACE_SCENE := "res://main.tscn"
const SANDBOX_SCENE := "res://sandbox.tscn"
const TRICKS_SCENE := "res://tricks.tscn"
const SUMO_SCENE := "res://sumo.tscn"
const IDLE_DEMO_TIME := 10.0
## Girar al surfista del menú principal: desde cuánto cuenta la palanca
## derecha y cuántos radianes gira por cada píxel que se arrastra.
const TURN_DEADZONE := 0.25
const DRAG_TURN := 0.008
const SEA_SHADER := preload("res://ui/shaders/menu_sea.gdshader")
## Ancho de la pantalla (menos los márgenes) y espacio entre los paneles de
## los jugadores.
const PLAYERS_WIDTH := 1240.0
const PLAYERS_GAP := 12.0
## Con 3 y 4 jugadores cada panel tiene poco lugar: los márgenes de la
## pantalla y el título van más chicos para que los paneles sean lo más
## grandes posible.
const TIGHT_FROM := 3
const TIGHT_MARGIN := 12.0
const TIGHT_GAP := 10.0

## Pestañas del creador (ver PlayerCard.TABS): nombre -> filas. Cada fila es
## [título, tipo, campo, encuadre de la foto]. Tipos: "option" (opciones con
## foto), "color" (paleta) y "slider" (barra).
const CATEGORIES := {
	"Cuerpo": [
		["Piel", "color", "skin", 0],
		["Físico", "slider", "weight", 0],
		["Silueta", "option", "build", ThumbRenderer.Frame.BODY],
		["Cabeza", "option", "head", ThumbRenderer.Frame.HEAD],
	],
	"Cara": [
		["Ojos", "option", "eyes", ThumbRenderer.Frame.FACE],
		["Nariz", "option", "nose", ThumbRenderer.Frame.FACE],
		["Boca", "option", "mouth", ThumbRenderer.Frame.FACE],
		["Bigote y cejas", "option", "extra", ThumbRenderer.Frame.FACE],
		["Orejas", "option", "ears", ThumbRenderer.Frame.HEAD],
	],
	"Pelo": [
		["Peinado", "option", "hair", ThumbRenderer.Frame.HEAD],
		["Color", "color", "hair_color", 0],
	],
	"Accesorios": [
		["Sombrero", "option", "hat", ThumbRenderer.Frame.HAT],
		["Color", "color", "hat_color", 0],
		["Anteojos", "option", "glasses", ThumbRenderer.Frame.FACE],
		["Collar", "option", "neck", ThumbRenderer.Frame.CHEST],
		["Pulseras", "option", "wrists", ThumbRenderer.Frame.BODY],
	],
	# Las filas de color van abajo de lo que pintan (y un poco corridas, ver
	# PlayerCard.SUB_ROWS).
	"Ropa": [
		["Arriba", "option", "top", ThumbRenderer.Frame.CHEST],
		["Color", "color", "top_color", 0],
		["Franja", "color", "top_color2", 0],
		["Abajo", "option", "bottom", ThumbRenderer.Frame.HIPS],
		["Color", "color", "shorts", 0],
		["Estampado", "option", "shorts_pattern", ThumbRenderer.Frame.HIPS],
		["Color", "color", "shorts_pattern_color", 0],
		["Segundo color", "color", "shorts_pattern_color2", 0],
		["Ribete", "color", "trim_color", 0],
	],
	"Tabla": [
		["Color", "color", "board", 0],
		["Diseño", "option", "board_design", ThumbRenderer.Frame.BOARD],
		["Color", "color", "board_design_color", 0],
		["Segundo color", "color", "board_design_color2", 0],
	],
}
## Colores de cada lista (para las paletas).
const COLOR_LISTS := {
	"skin": CharacterData.SKIN_COLORS,
	"hair_color": CharacterData.HAIR_COLORS,
	"shorts": CharacterData.SHORTS_COLORS,
	"board": CharacterData.BOARD_COLORS,
	"hat_color": CharacterData.ACCENT_COLORS,
	"top_color": CharacterData.ACCENT_COLORS,
	"top_color2": CharacterData.ACCENT_COLORS,
	"trim_color": CharacterData.ACCENT_COLORS,
	"shorts_pattern_color": CharacterData.ACCENT_COLORS,
	"shorts_pattern_color2": CharacterData.ACCENT_COLORS,
	"board_design_color": CharacterData.ACCENT_COLORS,
	"board_design_color2": CharacterData.ACCENT_COLORS,
}
const SLIDER_ENDS := {
	"weight": ["Musculoso", "Panzón"],
}

## Si es false, no cambia de escena al empezar (para tests); solo emite la señal.
var auto_start: bool = true
## Pantalla actual: "title", "players", "setup" u "online".
var screen: String = "title"
## El menú Online (pantalla "online").
var online: OnlineMenu
## Paso del menú Online que se muestra al armar su pantalla.
var online_step: OnlineMenu.Step = OnlineMenu.Step.NAME
## La conexión del online (la de todo el juego; en los tests, otra).
var online_client: OnlineClient
## Al abrir el menú, ir derecho al Online (se vuelve de una carrera online o
## se salió de una): a la sala si sigue en una, si no a la lista.
static var open_online: bool = false
## En el título: false = se elige el modo, true = cuántos juegan.
var choosing_count: bool = false
## El título abre en el inicio (true) o en los modos de "Un jugador" (false:
## se vuelve de una partida o de elegir el surfista de un modo). Queda de una
## vez a la otra, así al volver de una partida se sigue en los modos.
static var title_home: bool = true
## La opción del inicio que tiene el cursor (MainMenu.Home).
static var home_choice: int = MainMenu.Home.SOLO
## "Personalizar": la pantalla del surfista es solo para editarlo (el J1,
## sin partida); al terminar se vuelve al inicio.
var customizing: bool = false
## El último dispositivo que tocó el menú principal (con ese se personaliza).
var _last_device: int = InputSetup.KEYBOARD
## Paneles de los jugadores (pantalla "players").
var cards: Array[PlayerCard] = []
## El menú principal (pantalla "title") y la pantalla de la partida ("setup").
var menu: MainMenu
var setup: MatchSetup
## El fondo 3D del menú principal (null si `backdrops` está apagado).
var backdrop: MenuBackdrop
## Si es false, el menú principal no arma su fondo 3D (para los tests, que
## abren muchos menús: lo prende solo el que prueba el fondo).
static var backdrops: bool = true
## Dispositivo de cada jugador que ya se unió (para volver a los paneles).
var _joined: Dictionary = {}
var _idle_time: float = 0.0
## Alguien ya usó el juego (teclado, mouse o mando): la demo no vuelve a
## arrancar sola mientras siga abierto.
static var someone_played: bool = false
## La primera vez que se abre el juego (sin el tutorial hecho), el menú lo
## abre solo. Se mira una sola vez por partida del juego (los tests lo apagan).
static var first_run: bool = true
var _demo_label: Label
var _thumbs: ThumbRenderer
## Stick ya movido (hay que soltarlo para el próximo paso): "device:eje" -> true.
var _stick_armed: Dictionary = {}
## El fondo de las pantallas sin fondo 3D (y lo que se ve mientras se arma).
var _bg: ColorRect
## Lo último que se tocó fue un mando (las ayudas nombran sus botones).
var _pad: bool = false
## Se está arrastrando sobre el mar del menú principal (gira al surfista).
var _dragging: bool = false


func _ready() -> void:
	GameSettings.load_settings()
	for i in InputSetup.MAX_PLAYERS:
		InputSetup.ensure_player_actions(i)
	# En el menú cada uno se une con su dispositivo; hasta entonces se reparte solo.
	InputSetup.clear_assignments()
	InputSetup.apply_player_count(GameSettings.player_count)
	# En el navegador el mando "aparece" recién al tocar un botón (a veces ya en
	# el menú): se reasignan los mandos apenas se conecta o desconecta uno.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# El mar dibujado, con manchas de luz que se mueven.
	_bg = ColorRect.new()
	_bg.name = "Sea"
	_bg.color = Palette.UI_SKY
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sea := ShaderMaterial.new()
	sea.shader = SEA_SHADER
	_bg.material = sea
	add_child(_bg)
	if backdrops:
		backdrop = MenuBackdrop.new()
		backdrop.name = "Backdrop"
		add_child(backdrop)
	if open_online:
		open_online = false
		GameSettings.game_mode = GameSettings.GameMode.ONLINE
		screen = "online"
		var client := _online_client()
		online_step = OnlineMenu.Step.ROOM if client.in_room() else OnlineMenu.Step.LOBBY
		# Quien armó la partida vuelve a la sala: se puede entrar de nuevo.
		if client.is_host():
			client.update_room({"started": false})
	_build()
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.menu_opened()
	# El editor de mapas se abre solo si se viene de probar un mapa.
	var editor := MapEditor.menu_ready()
	# La primera vez que se entra al juego: derecho al tutorial (se puede
	# saltear manteniendo el botón). Solo si el menú es la escena del juego
	# (no en los tests ni en las herramientas que lo abren) y no se abre el
	# editor de mapas (entrando con ?editor).
	if first_run:
		first_run = false
		if wants_tutorial() and not editor and get_tree().current_scene == self:
			start_tutorial.call_deferred()


## Arma la pantalla actual desde cero (el fondo queda).
func _build() -> void:
	for child in get_children():
		if child == _bg or child == backdrop:
			continue
		remove_child(child)
		child.queue_free()
	cards.clear()
	menu = null
	setup = null
	online = null
	_dragging = false
	_thumbs = ThumbRenderer.new()
	add_child(_thumbs)
	match screen:
		"title":
			_build_title()
		"players":
			_build_players()
		"online":
			_build_online()
		_:
			_build_setup()
	_demo_label = _label("", 16, Palette.UI_SOFT_TEXT)
	_demo_label.position = Vector2(20.0, 4.0)
	# Número de build, arriba a la derecha (para saber si ya está lo último).
	var build := _label(BuildInfo.label(), 16, Palette.UI_SOFT_TEXT)
	build.name = "BuildLabel"
	build.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	build.offset_left = -160.0
	build.offset_right = -12.0
	build.offset_top = 4.0
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(build)
	add_child(_demo_label)
	_sync_backdrop()


# ---------------------------------------------------------------- título

func _build_title() -> void:
	menu = MainMenu.new()
	menu.name = "MainMenu"
	menu.mode = GameSettings.game_mode
	menu.home = home_choice
	if choosing_count:
		menu.step = MainMenu.Step.COUNT
	elif title_home or not menu.mode in MainMenu.PLAY_MODES:
		menu.step = MainMenu.Step.HOME
	else:
		menu.step = MainMenu.Step.MODES
	menu.pad = _pad
	menu.mode_chosen.connect(choose_mode)
	menu.count_chosen.connect(go_players)
	menu.home_chosen.connect(choose_home)
	menu.step_changed.connect(_title_step_changed)
	add_child(menu)
	# El editor de mapas (solo en la web; ver MapEditor): abajo a la derecha.
	if MapEditor.available():
		var editor := MenuKit.hints([["M", "EDITOR DE MAPAS"]], 18)
		editor.name = "EditorButton"
		editor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		editor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		editor.grow_vertical = Control.GROW_DIRECTION_BEGIN
		editor.offset_right = -20.0
		editor.offset_bottom = -16.0
		MenuKit.clickable(editor, MapEditor.open)
		add_child(editor)


## El fondo 3D acompaña al menú principal: el mar, con el surfista del J1
## andando. En las otras pantallas queda armado pero apagado.
func _sync_backdrop() -> void:
	if backdrop == null:
		return
	if screen != "title" or menu == null:
		backdrop.set_active(false)
		return
	backdrop.set_active(true)
	backdrop.set_surfer(GameSettings.character_for(0))
	backdrop.open()


## Hacia dónde se está girando al surfista del fondo: Q / E, o la palanca
## derecha de cualquier mando (-1 a 1; 0 si no se toca nada).
func turn_axis() -> float:
	var axis := 0.0
	if Input.is_physical_key_pressed(KEY_E):
		axis += 1.0
	if Input.is_physical_key_pressed(KEY_Q):
		axis -= 1.0
	for device in Input.get_connected_joypads():
		var stick := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
		if absf(stick) > TURN_DEADZONE and absf(stick) > absf(axis):
			axis = stick
	return axis


## Se eligió el modo: los de una sola persona pasan directo al surfista; en
## los demás falta decir cuántos juegan.
func choose_mode(mode: int) -> void:
	# El tutorial arranca derecho (con el surfista de J1), sin quedar como el
	# modo elegido del menú.
	if mode == GameSettings.GameMode.TUTORIAL:
		start_tutorial()
		return
	GameSettings.game_mode = clampi(mode, 0, GameSettings.MODE_NAMES.size() - 1) as GameSettings.GameMode
	GameSettings.save_settings()
	# Online: primero el nombre.
	if GameSettings.game_mode == GameSettings.GameMode.ONLINE:
		go_online(OnlineMenu.Step.NAME)
		return
	if GameSettings.mode_is_solo():
		go_players()
		return
	choosing_count = true
	if menu:
		menu.set_mode(GameSettings.game_mode)
		menu.set_step(MainMenu.Step.COUNT)


func _title_accept() -> void:
	if menu:
		menu.accept()


## Del inicio, lo que lleva a otra pantalla: Multijugador (el Online) o
## Personalizar.
func choose_home(option: int) -> void:
	home_choice = option
	match option:
		MainMenu.Home.MULTI:
			choose_mode(GameSettings.GameMode.ONLINE)
		MainMenu.Home.CUSTOMIZE:
			go_customize()


## El menú principal cambió de paso: se recuerda para la próxima vez.
func _title_step_changed() -> void:
	if menu == null:
		return
	choosing_count = menu.step == MainMenu.Step.COUNT
	title_home = menu.step == MainMenu.Step.HOME or menu.step == MainMenu.Step.SETTINGS
	home_choice = menu.home


## "Personalizar": el surfista del J1 (con el dispositivo que lo eligió), ya
## en el creador. Con "¡Listo!" o volviendo, queda guardado y se vuelve al
## inicio.
func go_customize(device: int = -1) -> void:
	customizing = true
	screen = "players"
	_joined.clear()
	_joined[0] = device if device >= 0 else _last_device
	_build()
	if not cards.is_empty():
		cards[0].open_editor()


func change_player_count(step: int) -> void:
	GameSettings.player_count = clampi(GameSettings.player_count + step, 1, InputSetup.MAX_PLAYERS)
	if menu:
		menu.refresh()


# ---------------------------------------------------------------- jugadores

func _build_players() -> void:
	var count := 1 if customizing else GameSettings.people()
	var tight := count >= TIGHT_FROM
	var root := _root_box(tight)
	var words := "ELEGÍ TU SURFISTA" if count == 1 else "ELIJAN SUS SURFISTAS"
	if customizing:
		words = "PERSONALIZÁ TU SURFISTA"
	var title := _soft_label(words, 26 if tight else 38)
	title.custom_minimum_size.y = 30.0 if tight else 50.0
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(title)
	var gap := TIGHT_GAP if tight else PLAYERS_GAP
	var across := 1280.0 - TIGHT_MARGIN * 2.0 if tight else PLAYERS_WIDTH
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(gap))
	root.add_child(row)
	for i in count:
		var card := PlayerCard.new()
		card.index = i
		card.thumbs = _thumbs
		# Con 1 o 2 jugadores el surfista va al costado; con más, arriba.
		card.solo = count == 1
		card.wide = count <= 2
		card.width = floorf((across - gap * (count - 1)) / count)
		row.add_child(card)
		cards.append(card)
		card.ready_changed.connect(_check_all_ready)
		card.join_clicked.connect(func() -> void: _join(InputSetup.KEYBOARD))
		if _joined.has(i):
			card.join(_joined[i])
	_sync_cards()
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 30.0 if tight else 40.0
	bar.add_theme_constant_override("separation", 16)
	root.add_child(bar)
	var back := HBoxContainer.new()
	back.name = "Back"
	back.add_theme_constant_override("separation", 8)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.custom_minimum_size.x = 150.0
	var arrow := MenuIcon.new()
	arrow.kind = MenuIcon.Kind.BACK
	arrow.custom_minimum_size = Vector2(20.0, 20.0)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.add_child(arrow)
	back.add_child(_soft_label("VOLVER", 18 if tight else 20))
	back.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			go_title()
	)
	bar.add_child(back)
	var hint := _soft_label("" if count == 1 else "Cuando todos estén listos, sigue", 16)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.modulate.a = 0.9
	bar.add_child(hint)
	# Para que el aviso quede centrado en la pantalla.
	var balance := Control.new()
	balance.custom_minimum_size.x = 150.0
	bar.add_child(balance)


## Avisa a los paneles si el teclado ya está tomado (para el cartel de unirse).
func _sync_cards() -> void:
	var taken := card_of(InputSetup.KEYBOARD) != null
	for card in cards:
		if card.keyboard_taken != taken:
			card.keyboard_taken = taken
			if not card.joined():
				card.refresh()


## Une el dispositivo a la primera tarjeta libre. Devuelve la tarjeta (o null).
func _join(device: int) -> PlayerCard:
	if card_of(device):
		return null
	for card in cards:
		if not card.joined():
			card.join(device)
			_joined[card.index] = device
			_sync_cards()
			return card
	return null


## Tarjeta que maneja el dispositivo (o null).
func card_of(device: int) -> PlayerCard:
	for card in cards:
		if card.device == device:
			return card
	return null


func _check_all_ready() -> void:
	for card in cards:
		if not card.joined() or not card.is_ready:
			return
	# Personalizar: listo, al inicio (queda guardado).
	if customizing:
		go_title()
		return
	var assignment := {}
	for card in cards:
		assignment[card.index] = card.device
	InputSetup.assign_devices(assignment)
	# Online: con el surfista elegido, a la lista de partidas.
	if GameSettings.game_mode == GameSettings.GameMode.ONLINE:
		go_online(OnlineMenu.Step.LOBBY)
		return
	go_setup()


## Lo que tocó un dispositivo en la pantalla de jugadores.
func _players_action(device: int, action: String) -> void:
	var card := card_of(device)
	if card == null:
		if action in ["accept", "start"]:
			_join(device)
		elif action == "back" and _joined.is_empty():
			go_title()
		return
	match action:
		"left":
			card.move(Vector2i(-1, 0))
		"right":
			card.move(Vector2i(1, 0))
		"up":
			card.move(Vector2i(0, -1))
		"down":
			card.move(Vector2i(0, 1))
		"accept":
			card.accept()
		"start":
			card.toggle_ready()
		"tab_prev":
			card.shift_tab(-1)
		"tab_next":
			card.shift_tab(1)
		"export":
			card.export_character()
		"back":
			if not card.back():
				# Personalizar: volver desde la grilla de surfistas es terminar.
				if customizing:
					go_title()
					return
				_joined.erase(card.index)
				card.leave()
				_sync_cards()


# ---------------------------------------------------------------- partida

func _build_setup() -> void:
	setup = MatchSetup.new()
	setup.name = "MatchSetup"
	setup.mode = GameSettings.game_mode
	setup.pad = _pad
	setup.start_requested.connect(start)
	if setup.mode == GameSettings.GameMode.ONLINE:
		# Online: se vuelve a la lista (o a la sala, si ya está en una).
		var client := _online_client()
		setup.in_room = client.in_room() and client.is_host()
		setup.back_requested.connect(func() -> void:
			go_online(OnlineMenu.Step.ROOM if setup.in_room else OnlineMenu.Step.LOBBY))
	else:
		setup.back_requested.connect(go_players)
	add_child(setup)


# ---------------------------------------------------------------- online

## La conexión del online (la de todo el juego, salvo que un test ponga otra).
func _online_client() -> OnlineClient:
	if online_client == null:
		online_client = OnlineClient.shared(get_tree())
	return online_client


func _build_online() -> void:
	online = OnlineMenu.new()
	online.name = "OnlineMenu"
	online.client = _online_client()
	online.pad = _pad
	online.step = online_step
	online.name_done.connect(_online_name_done)
	online.back_requested.connect(_online_back)
	online.setup_requested.connect(func() -> void: go_setup(GameSettings.GameMode.ONLINE))
	online.race_started.connect(start_online)
	add_child(online)
	online.set_step(online_step)


## El menú Online en el paso `step`.
func go_online(step: OnlineMenu.Step) -> void:
	GameSettings.game_mode = GameSettings.GameMode.ONLINE
	GameSettings.save_settings()
	online_step = step
	screen = "online"
	_build()


## Ya escribió su nombre: a elegir el surfista (o, si ya lo eligió, a la lista).
func _online_name_done() -> void:
	if _joined.is_empty():
		go_players()
	else:
		go_online(OnlineMenu.Step.LOBBY)


## Volver desde el nombre (al menú principal) o desde la lista (al surfista).
func _online_back() -> void:
	if online and online.step == OnlineMenu.Step.LOBBY:
		go_players()
	else:
		go_title()


## Online: la carrera que largó quien armó la partida (esta compu o otra).
func start_online(config: RaceConfig) -> void:
	config.net_client = _online_client()
	_launch(RACE_SCENE, config, start_requested)


## Música: una canción en bucle o aleatoria (suena enseguida, para escucharla).
func set_music(choice: int) -> void:
	GameSettings.music_choice = choice
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.set_music(choice)
	_setup_changed()


func set_wave_mode(mode: int) -> void:
	if GameSettings.wave_mode != mode:
		GameSettings.toggle_wave_mode()
	_setup_changed()


## El mapa elegido en la lista (exactamente ese, no el siguiente). Cada mapa
## admite su cantidad de bots: si había más de los que entran, quedan los que
## entran.
func set_track_layout(layout: int) -> void:
	GameSettings.set_track_layout(layout)
	GameSettings.bot_count = mini(GameSettings.bot_count, GameSettings.max_bots_for(GameSettings.track_layout))
	_setup_changed()


## Algo de la partida cambió por fuera de su pantalla: que lo muestre.
func _setup_changed() -> void:
	if setup:
		setup.changed()
		setup.refresh()


# ---------------------------------------------------------------- flujo

## Vuelve al menú principal: del Online y de Personalizar, al inicio; si no, a
## elegir cuántos juegan si el modo lo pide, o a los modos.
func go_title() -> void:
	# Del online se sale del todo (de la sala y del servidor).
	if online_client or get_tree().root.has_node("Online"):
		var client := _online_client()
		client.leave_room()
		client.go_offline()
	if customizing:
		customizing = false
		GameSettings.save_settings()
		title_home = true
		home_choice = MainMenu.Home.CUSTOMIZE
		choosing_count = false
	elif GameSettings.game_mode == GameSettings.GameMode.ONLINE:
		title_home = true
		home_choice = MainMenu.Home.MULTI
		choosing_count = false
	else:
		title_home = false
		choosing_count = not GameSettings.mode_is_solo()
	screen = "title"
	_joined.clear()
	InputSetup.clear_assignments()
	_build()


func go_players() -> void:
	GameSettings.save_settings()
	screen = "players"
	# Si cambió la cantidad, se sueltan los que sobran.
	for i in _joined.keys():
		if i >= GameSettings.people():
			_joined.erase(i)
	_build()


## La partida del modo elegido (`mode`: de ese otro modo).
func go_setup(mode: int = -1) -> void:
	if mode >= 0:
		GameSettings.game_mode = mode as GameSettings.GameMode
	GameSettings.save_settings()
	screen = "setup"
	_build()


func go_tricks() -> void:
	go_setup(GameSettings.GameMode.TRICKS)


func go_sumo() -> void:
	go_setup(GameSettings.GameMode.SUMO)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	InputSetup.refresh_player_devices()


## Arranca la partida del modo elegido.
func start() -> void:
	match GameSettings.game_mode:
		GameSettings.GameMode.ONLINE:
			# Online, la pantalla de la partida arma la sala (o la cambia).
			go_online(OnlineMenu.Step.ROOM)
			online.host_or_update()
		GameSettings.GameMode.RACE:
			start_race()
		GameSettings.GameMode.TIME_TRIAL:
			start_time_trial()
		GameSettings.GameMode.TRICKS:
			start_tricks()
		GameSettings.GameMode.SUMO:
			start_sumo()
		_:
			start_sandbox()


func start_race() -> void:
	GameSettings.save_settings()
	_launch(RACE_SCENE, RaceConfig.from_settings(), start_requested)


## Modo libre: en el mar abierto, para practicar, o dentro del mapa elegido,
## para recorrerlo con calma (ver ExploreMode).
func start_sandbox() -> void:
	GameSettings.save_settings()
	if GameSettings.free_open_sea:
		_launch(SANDBOX_SCENE, RaceConfig.sandbox(), sandbox_requested)
	else:
		_launch(RACE_SCENE, RaceConfig.explore(), sandbox_requested)


## Modo trucos: J1 solo, puntos por trucos contra reloj (ver TrickAttack).
func start_tricks() -> void:
	GameSettings.save_settings()
	_launch(TRICKS_SCENE, RaceConfig.tricks(), tricks_requested)


## Modo sumo: las personas y los bots que falten, en el corral (ver SumoMatch).
func start_sumo() -> void:
	GameSettings.save_settings()
	_launch(SUMO_SCENE, RaceConfig.sumo(), sumo_requested)


## Contrarreloj: J1 solo contra su mejor tiempo (el fantasma), mismas olas.
func start_time_trial() -> void:
	GameSettings.save_settings()
	_launch(RACE_SCENE, RaceConfig.time_trial(), start_requested)


## true si al entrar al juego hay que abrir el tutorial (no se hizo ni se
## salteó nunca).
static func wants_tutorial() -> bool:
	GameSettings.load_settings()
	return not GameSettings.tutorial_done


## El tutorial: J1 en Tropical con el Viejo Lobo (ver TutorialDirector).
func start_tutorial() -> void:
	_launch(RACE_SCENE, RaceConfig.tutorial(), start_requested)


func _start_demo() -> void:
	_idle_time = -1e9
	_launch(RACE_SCENE, RaceConfig.demo(), start_requested)


## Arma la partida y la abre (la configuración viaja con la escena: nada
## global). En los tests (auto_start = false) solo la deja en `started_config`.
func _launch(scene_path: String, config: RaceConfig, done: Signal) -> void:
	started_config = config
	done.emit()
	# El fondo del menú no convive con la partida.
	if backdrop:
		backdrop.clear()
	if auto_start:
		# Desde el menú, preparando los shaders durante la cuenta regresiva.
		GameSession.launch(get_tree(), scene_path, config, null, true)


# ---------------------------------------------------------------- entrada

## Traduce un evento a (dispositivo, acción): acción = left/right/up/down,
## accept, back, start, tab_prev / tab_next (pestañas del creador) o export.
## Devuelve [] si no es nada de eso.
func _read(event: InputEvent) -> Array:
	var key := event as InputEventKey
	if key and key.pressed:
		var dir := ""
		match key.physical_keycode:
			KEY_LEFT, KEY_A:
				dir = "left"
			KEY_RIGHT, KEY_D:
				dir = "right"
			KEY_UP, KEY_W:
				dir = "up"
			KEY_DOWN, KEY_S:
				dir = "down"
		if dir != "":
			return [InputSetup.KEYBOARD, dir]
		if key.echo:
			return []
		match key.physical_keycode:
			KEY_SPACE, KEY_J:
				return [InputSetup.KEYBOARD, "accept"]
			KEY_ENTER, KEY_KP_ENTER:
				return [InputSetup.KEYBOARD, "start"]
			KEY_ESCAPE, KEY_BACKSPACE:
				return [InputSetup.KEYBOARD, "back"]
			KEY_C:
				return [InputSetup.KEYBOARD, "export"]
			KEY_Q:
				return [InputSetup.KEYBOARD, "tab_prev"]
			KEY_E:
				return [InputSetup.KEYBOARD, "tab_next"]
		return []
	var jb := event as InputEventJoypadButton
	if jb and jb.pressed:
		match jb.button_index:
			JOY_BUTTON_DPAD_LEFT:
				return [jb.device, "left"]
			JOY_BUTTON_DPAD_RIGHT:
				return [jb.device, "right"]
			JOY_BUTTON_DPAD_UP:
				return [jb.device, "up"]
			JOY_BUTTON_DPAD_DOWN:
				return [jb.device, "down"]
			JOY_BUTTON_BACK:
				return [jb.device, "export"]
		var buttons: Dictionary = InputSetup.PAD_BUTTONS[InputSetup.detect_pad_layout(jb.device)]
		for role in buttons:
			if buttons[role] == jb.button_index:
				match role:
					"bottom":
						return [jb.device, "accept"]
					"right":
						return [jb.device, "back"]
					"start":
						return [jb.device, "start"]
					"lb":
						return [jb.device, "tab_prev"]
					"rb":
						return [jb.device, "tab_next"]
		return []
	var jm := event as InputEventJoypadMotion
	if jm and (jm.axis == JOY_AXIS_LEFT_X or jm.axis == JOY_AXIS_LEFT_Y):
		var id := "%d:%d" % [jm.device, jm.axis]
		if absf(jm.axis_value) < 0.3:
			_stick_armed.erase(id)
			return []
		if absf(jm.axis_value) < 0.6 or _stick_armed.has(id):
			return []
		_stick_armed[id] = true
		if jm.axis == JOY_AXIS_LEFT_X:
			return [jm.device, "left" if jm.axis_value < 0.0 else "right"]
		return [jm.device, "up" if jm.axis_value < 0.0 else "down"]
	return []


func _input(event: InputEvent) -> void:
	# Cualquier cosa que toque el jugador reinicia la espera de la demo.
	var moved := event is InputEventJoypadMotion and absf(event.axis_value) > 0.5
	if GameSession.is_any_press(event) or moved or event is InputEventMouseButton:
		_idle_time = 0.0
		# El toque de celular no cuenta (la demo sigue para mostrar el juego).
		if not is_touch(event):
			someone_played = true
		_note_device(event is InputEventJoypadButton or event is InputEventJoypadMotion)
	elif event is InputEventMouseMotion and not is_touch(event) and (event as InputEventMouseMotion).relative.length() > 2.0:
		someone_played = true
	_drag_backdrop(event)
	# M: el editor de mapas (en el menú principal, donde está su botón).
	var typed := event as InputEventKey
	if typed and typed.pressed and not typed.echo and typed.physical_keycode == KEY_M \
			and screen == "title" and MapEditor.available():
		get_viewport().set_input_as_handled()
		MapEditor.open()
		return
	# En el menú Online se escribe (el nombre y el código).
	if typed and screen == "online" and online:
		match online.key_input(typed):
			OnlineMenu.KeyUse.USED:
				get_viewport().set_input_as_handled()
				return
			OnlineMenu.KeyUse.TYPING:
				return
	var read := _read(event)
	if read.is_empty():
		return
	get_viewport().set_input_as_handled()
	var device: int = read[0]
	var action: String = read[1]
	match screen:
		"title":
			_last_device = device
			_title_action(action)
		"players":
			_players_action(device, action)
		"online":
			_online_action(action)
		_:
			_setup_action(action)


## En el menú principal, arrastrando sobre el mar (a la derecha de la lista)
## se gira al surfista del fondo.
func _drag_backdrop(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = (
			button.pressed and screen == "title" and menu != null and backdrop != null
			and button.position.x > menu.list_right()
		)
	var motion := event as InputEventMouseMotion
	if motion and _dragging and backdrop and screen == "title":
		backdrop.turn(motion.relative.x * DRAG_TURN)
		_idle_time = 0.0


## Las ayudas de los menús nombran las teclas o los botones del mando, según
## lo último que se usó.
func _note_device(is_pad: bool) -> void:
	if is_pad == _pad:
		return
	_pad = is_pad
	if menu:
		menu.set_pad(_pad)
	if online:
		online.pad = _pad
		online.refresh()
	if setup:
		setup.pad = _pad
		setup.refresh()


## Lo que se tocó en el menú principal.
func _title_action(action: String) -> void:
	if menu == null:
		return
	match action:
		"left":
			menu.move(Vector2i(-1, 0))
		"right":
			menu.move(Vector2i(1, 0))
		"up":
			menu.move(Vector2i(0, -1))
		"down":
			menu.move(Vector2i(0, 1))
		"accept", "start":
			menu.accept()
		"back":
			if choosing_count:
				choosing_count = false
				menu.set_step(MainMenu.Step.MODES)
			else:
				menu.back()


## Lo que se tocó en el menú Online.
func _online_action(action: String) -> void:
	if online == null:
		return
	match action:
		"left":
			online.move(Vector2i(-1, 0))
		"right":
			online.move(Vector2i(1, 0))
		"up":
			online.move(Vector2i(0, -1))
		"down":
			online.move(Vector2i(0, 1))
		"accept":
			online.accept()
		"start":
			online.start()
		"back":
			online.back()


## Lo que se tocó en la pantalla de la partida (la maneja cualquiera).
func _setup_action(action: String) -> void:
	if setup == null:
		return
	match action:
		"left":
			setup.move(Vector2i(-1, 0))
		"right":
			setup.move(Vector2i(1, 0))
		"up":
			setup.move(Vector2i(0, -1))
		"down":
			setup.move(Vector2i(0, 1))
		"accept":
			setup.accept()
		"start":
			setup.start()
		"back":
			setup.back()
		"tab_prev":
			setup.shift_tab(-1)
		"tab_next":
			setup.shift_tab(1)


## true si el evento viene de tocar la pantalla (o el mouse que imita el toque).
static func is_touch(event: InputEvent) -> bool:
	return event is InputEventScreenTouch or event is InputEventScreenDrag \
		or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION)


func _process(delta: float) -> void:
	# Con el fondo 3D a la vista, el mar dibujado de atrás no hace falta.
	_bg.visible = backdrop == null or not backdrop.covering()
	# Girar al surfista del fondo cuenta como tocar algo (la demo espera).
	if screen == "title" and backdrop:
		var axis := turn_axis()
		if axis != 0.0:
			backdrop.spin(axis, delta)
			_idle_time = 0.0
	# En el online (esperando en la sala, por ejemplo) la demo no arranca.
	if someone_played or screen == "online":
		if _demo_label:
			_demo_label.text = ""
		return
	_idle_time += delta
	var left := IDLE_DEMO_TIME - _idle_time
	if _demo_label:
		_demo_label.text = "Demo en %d s" % ceili(left) if left < 6.0 else ""
	if left <= 0.0:
		_start_demo()
		return


# ---------------------------------------------------------------- piezas de UI

## La caja de la pantalla. `tight`: con márgenes finos (ver TIGHT_FROM).
func _root_box(tight: bool = false) -> VBoxContainer:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = TIGHT_MARGIN if tight else 20.0
	root.offset_right = -TIGHT_MARGIN if tight else -20.0
	root.offset_top = 4.0 if tight else 10.0
	root.offset_bottom = -6.0 if tight else -12.0
	root.add_theme_constant_override("separation", 6 if tight else 10)
	add_child(root)
	return root


## Texto blanco con una sombra suave, sin contorno (como la pausa).
func _soft_label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.08, 0.25, 0.5))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(2, font_size / 12))
	l.add_theme_constant_override("shadow_outline_size", maxi(3, font_size / 6))
	return l


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, font_size / 5))
	return l
