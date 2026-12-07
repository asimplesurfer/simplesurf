class_name CharacterSelect
extends Control
## Menú del juego, en tres pantallas:
## 1. Título: JUGAR. Al apretarlo pasa a JUGADORES ◀ 1 ▶ (de 1 a 4).
## 2. "Elegí tu surfista": un panel por jugador (PlayerCard). Cada persona se
##    une apretando A / ESPACIO con su mando o el teclado (el teclado es de una
##    sola persona), elige un surfista de la grilla (el suyo o uno armado) y,
##    si quiere, lo personaliza; todos a la vez. Cuando todos están listos,
##    sigue.
## 3. "Armá la partida": bots, dificultad, olas, mapa, clima. De ahí arranca la
##    carrera (o el modo libre). Cada jugador juega con el dispositivo con el
##    que se unió.
## 4. Modo trucos (desde "Armá la partida"): elegir el mapa y el tiempo.
## 5. Modo sumo (desde "Armá la partida"): elegir el mapa, cuántos surfistas
##    hay en el corral (las personas más los bots que falten) y la dificultad.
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
const YELLOW := Palette.BUTTER
const PANEL_BG := Palette.UI_PANEL
const IDLE_DEMO_TIME := 10.0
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
## Pantalla actual: "title", "players", "setup", "tricks" o "sumo".
var screen: String = "title"
## En el título: false = botón JUGAR, true = elegir cuántos juegan.
var choosing_count: bool = false
## Paneles de los jugadores (pantalla "players").
var cards: Array[PlayerCard] = []
## Dispositivo de cada jugador que ya se unió (para volver a los paneles).
var _joined: Dictionary = {}
var _idle_time: float = 0.0
## Alguien ya usó el juego (teclado, mouse o mando): la demo no vuelve a
## arrancar sola mientras siga abierto.
static var someone_played: bool = false
var _demo_label: Label
var _thumbs: ThumbRenderer
var _count_label: Label
## Stick ya movido (hay que soltarlo para el próximo paso): "device:eje" -> true.
var _stick_armed: Dictionary = {}
## Fila de opciones que tiene el foco (null: el foco está en otro lado).
var _focus_row: Control = null
## La pantalla de la partida: dónde están las filas y la de los bots (se
## rearma al cambiar de mapa, ver set_track_layout).
var _setup_box: Control = null
var _bots_row_node: Control = null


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
	_build()
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.menu_opened()


## Arma la pantalla actual desde cero.
func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	cards.clear()
	_count_label = null
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Palette.UI_SKY
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if screen == "players":
		# El mar, con manchas de luz que se mueven.
		var sea := ShaderMaterial.new()
		sea.shader = SEA_SHADER
		bg.material = sea
	_thumbs = ThumbRenderer.new()
	add_child(_thumbs)
	match screen:
		"title":
			_build_title()
		"players":
			_build_players()
		"tricks":
			_build_tricks()
		"sumo":
			_build_sumo()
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


# ---------------------------------------------------------------- título

func _build_title() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 26)
	center.add_child(box)
	box.add_child(_label("SimpleSurf", 72, YELLOW))
	if not choosing_count:
		var play := _button("JUGAR", 44)
		play.custom_minimum_size = Vector2(320.0, 96.0)
		play.pressed.connect(func() -> void: _title_accept())
		box.add_child(play)
		box.add_child(_label("ESPACIO / A", 18, Color.WHITE))
		return
	box.add_child(_label("Jugadores", 34, Color.WHITE))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	var less := _button("<", 44)
	less.custom_minimum_size = Vector2(90.0, 90.0)
	less.focus_mode = Control.FOCUS_NONE
	less.pressed.connect(func() -> void: change_player_count(-1))
	row.add_child(less)
	_count_label = _label(str(GameSettings.player_count), 64, YELLOW)
	_count_label.custom_minimum_size = Vector2(90.0, 0.0)
	row.add_child(_count_label)
	var more := _button(">", 44)
	more.custom_minimum_size = Vector2(90.0, 90.0)
	more.focus_mode = Control.FOCUS_NONE
	more.pressed.connect(func() -> void: change_player_count(1))
	row.add_child(more)
	var go := _button("¡Vamos!", 30)
	go.custom_minimum_size = Vector2(260.0, 70.0)
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(go_players)
	box.add_child(go)
	box.add_child(_label("Izquierda / derecha: cuántos juegan · ESPACIO / A seguir · ESC / B volver", 18, Color.WHITE))


func _title_accept() -> void:
	if not choosing_count:
		choosing_count = true
		_build()
	else:
		go_players()


func change_player_count(step: int) -> void:
	GameSettings.player_count = clampi(GameSettings.player_count + step, 1, InputSetup.MAX_PLAYERS)
	if _count_label:
		_count_label.text = str(GameSettings.player_count)


# ---------------------------------------------------------------- jugadores

func _build_players() -> void:
	var count := GameSettings.player_count
	var tight := count >= TIGHT_FROM
	var root := _root_box(tight)
	var title := _soft_label("ELEGÍ TU SURFISTA" if count == 1 else "ELIJAN SUS SURFISTAS", 26 if tight else 38)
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
	var assignment := {}
	for card in cards:
		assignment[card.index] = card.device
	InputSetup.assign_devices(assignment)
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
				_joined.erase(card.index)
				card.leave()
				_sync_cards()


# ---------------------------------------------------------------- partida

func _build_setup() -> void:
	var root := _root_box()
	root.add_child(_label("Armá la partida", 40, YELLOW))
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	root.add_child(_panel(box))
	_setup_box = box
	var first := _bots_row(box)
	var levels: Array = AIDifficulty.NAMES.duplicate()
	levels.append(AIDifficulty.MIXED_NAME)
	_setup_row(box, "Dificultad", levels, GameSettings.bot_level,
		func(i: int) -> void: GameSettings.bot_level = i)
	_setup_row(box, "Olas", _capitalized(GameSettings.WAVE_MODE_NAMES), GameSettings.wave_mode, set_wave_mode)
	_setup_row(box, "Mapa", _capitalized(GameSettings.track_layout_names()), GameSettings.track_layout,
		set_track_layout)
	_setup_row(box, "Clima", _capitalized(GameSettings.WEATHER_NAMES), GameSettings.weather,
		func(i: int) -> void: GameSettings.weather = i as GameSettings.Weather)
	_setup_row(box, "Hora", _capitalized(GameSettings.TIME_NAMES), GameSettings.time_of_day,
		func(i: int) -> void: GameSettings.time_of_day = i as GameSettings.TimeOfDay)
	_setup_row(box, "Música", GameSettings.music_names(), GameSettings.music_choice, set_music)
	# La ayuda va en su propio renglón: con los botones de todos los modos, al
	# lado ya no entra en la pantalla.
	root.add_child(_label("ESPACIO / A: elegir · ENTER / Start: ¡a surfear! · ESC: volver", 16, Color.WHITE))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	root.add_child(bar)
	var back := _button("Personajes", 22)
	back.custom_minimum_size = Vector2(170.0, 48.0)
	back.pressed.connect(go_players)
	bar.add_child(back)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	var free := _button("Modo libre", 22)
	free.custom_minimum_size = Vector2(170.0, 48.0)
	free.pressed.connect(start_sandbox)
	bar.add_child(free)
	var tricks := _button("Modo trucos", 22)
	tricks.custom_minimum_size = Vector2(170.0, 48.0)
	tricks.pressed.connect(go_tricks)
	bar.add_child(tricks)
	var sumo := _button("Modo sumo", 22)
	sumo.custom_minimum_size = Vector2(170.0, 48.0)
	sumo.pressed.connect(go_sumo)
	bar.add_child(sumo)
	var trial := _button("Contrarreloj", 22)
	trial.custom_minimum_size = Vector2(170.0, 48.0)
	trial.pressed.connect(start_time_trial)
	bar.add_child(trial)
	var go := _button("¡A surfear!", 28)
	go.custom_minimum_size = Vector2(220.0, 52.0)
	go.pressed.connect(start_race)
	bar.add_child(go)
	for b in bar.get_children():
		if b is Button:
			(b as Button).focus_entered.connect(func() -> void: _focus_row = null)
	_focus_row = null
	first.grab_focus.call_deferred()


## Modo trucos: el mapa y cuánto dura; abajo, el récord de esa combinación.
func _build_tricks() -> void:
	var root := _root_box()
	root.add_child(_label("Modo trucos", 40, YELLOW))
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	root.add_child(_panel(box))
	box.add_child(_label("Hacé la mayor cantidad de puntos con trucos antes de que se termine el tiempo.\n"
		+ "Más combo, más puntos. Si caés justo sumás la mitad; si te caés, los perdés.", 20, Color.WHITE))
	var first := _setup_row(box, "Mapa", TrickWorld.map_names(), GameSettings.trick_map,
		func(i: int) -> void:
			GameSettings.trick_map = i
			_update_trick_record()
	)
	_setup_row(box, "Tiempo", GameSettings.TRICK_TIME_NAMES, GameSettings.trick_time,
		func(i: int) -> void:
			GameSettings.trick_time = i
			_update_trick_record()
	)
	_trick_record = _label("", 24, YELLOW)
	_trick_record.name = "TrickRecord"
	box.add_child(_trick_record)
	_update_trick_record()
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	root.add_child(bar)
	var back := _button("Volver", 22)
	back.custom_minimum_size = Vector2(170.0, 48.0)
	back.pressed.connect(go_setup)
	bar.add_child(back)
	var hint := _label("ESPACIO / A: elegir · ENTER / Start: ¡a surfear! · ESC: volver", 16, Color.WHITE)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(hint)
	var go := _button("¡A surfear!", 28)
	go.custom_minimum_size = Vector2(220.0, 52.0)
	go.pressed.connect(start_tricks)
	bar.add_child(go)
	for b in bar.get_children():
		if b is Button:
			(b as Button).focus_entered.connect(func() -> void: _focus_row = null)
	_focus_row = null
	first.grab_focus.call_deferred()


## Modo sumo: el mapa, cuántos surfistas hay en el corral (las personas más
## los bots que hagan falta para llegar) y la dificultad de los bots.
func _build_sumo() -> void:
	var root := _root_box()
	root.add_child(_label("Modo sumo", 40, YELLOW))
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	root.add_child(_panel(box))
	box.add_child(_label("Sacá a los demás del corral: el último que queda adentro gana la ronda.\n"
		+ "Chocalos para empujarlos, o voltealos con el derrape y rematalos. El primero que gana %d rondas, gana."
		% SumoMaps.WINS, 20, Color.WHITE))
	var first := _setup_row(box, "Mapa", SumoMaps.names(), GameSettings.sumo_map,
		func(i: int) -> void: GameSettings.sumo_map = i)
	# De 2 a 8 en el corral, nunca menos que las personas que juegan.
	var least := maxi(SumoMaps.MIN_RIDERS, GameSettings.player_count)
	GameSettings.sumo_riders = clampi(GameSettings.sumo_riders, least, SumoMaps.MAX_RIDERS)
	var counts := []
	for n in range(least, SumoMaps.MAX_RIDERS + 1):
		counts.append(str(n))
	_setup_row(box, "Surfistas", counts, GameSettings.sumo_riders - least,
		func(i: int) -> void: GameSettings.sumo_riders = least + i, 104.0)
	var levels: Array = AIDifficulty.NAMES.duplicate()
	levels.append(AIDifficulty.MIXED_NAME)
	_setup_row(box, "Bots", levels, GameSettings.bot_level,
		func(i: int) -> void: GameSettings.bot_level = i)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	root.add_child(bar)
	var back := _button("Volver", 22)
	back.custom_minimum_size = Vector2(170.0, 48.0)
	back.pressed.connect(go_setup)
	bar.add_child(back)
	var hint := _label("ESPACIO / A: elegir · ENTER / Start: ¡a pelear! · ESC: volver", 16, Color.WHITE)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(hint)
	var go := _button("¡A pelear!", 28)
	go.custom_minimum_size = Vector2(220.0, 52.0)
	go.pressed.connect(start_sumo)
	bar.add_child(go)
	for b in bar.get_children():
		if b is Button:
			(b as Button).focus_entered.connect(func() -> void: _focus_row = null)
	_focus_row = null
	first.grab_focus.call_deferred()


## Récord del mapa y tiempo elegidos (pantalla del modo trucos).
var _trick_record: Label


func _update_trick_record() -> void:
	if _trick_record == null or not is_instance_valid(_trick_record):
		return
	var top := TrickAttack.top_scores(String(TrickWorld.map_for(GameSettings.trick_map).id), GameSettings.trick_seconds())
	_trick_record.text = "Récord: %s pts" % TrickAttack.format_score(int(top[0])) if not top.is_empty() else "Todavía no hay récord"


func _capitalized(names: Array) -> Array:
	var out := []
	for n in names:
		var t := String(n)
		out.append(t.substr(0, 1).to_upper() + t.substr(1))
	return out


## Una fila de opciones en cuadrados; devuelve el primer botón.
func _setup_row(parent: Control, title: String, names: Array, selected: int, on_pick: Callable, tile_width: float = 150.0) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := _label(title, 22, YELLOW)
	l.custom_minimum_size.x = 150.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	var buttons: Array[Button] = []
	var pick := func(index: int) -> void:
		if buttons[index].get_meta("selected", false):
			return
		on_pick.call(index)
		for k in buttons.size():
			if is_instance_valid(buttons[k]):
				_style_tile(buttons[k], k == index)
		GameSettings.save_settings()
	for i in names.size():
		var b := _button(names[i], 18)
		b.custom_minimum_size = Vector2(tile_width, 54.0)
		_style_tile(b, i == selected)
		var index := i
		b.pressed.connect(func() -> void:
			pick.call(index)
			_focus_row = row
		)
		# Con flechas o mando, lo que tiene el foco es lo elegido: moverse de
		# costado dentro de la fila ya elige; al llegar desde otra fila, el foco
		# cae en la opción elegida (no cambia nada al pasar por arriba).
		b.focus_entered.connect(func() -> void:
			if _focus_row == row:
				pick.call(index)
				return
			_focus_row = row
			for k in buttons.size():
				if k != index and buttons[k].get_meta("selected", false):
					buttons[k].grab_focus.call_deferred()
		)
		row.add_child(b)
		buttons.append(b)
	return buttons[maxi(selected, 0)] if selected < buttons.size() else buttons[0]


## Música: una canción en bucle o aleatoria (suena enseguida, para escucharla).
func set_music(choice: int) -> void:
	GameSettings.music_choice = choice
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.set_music(choice)


func set_wave_mode(mode: int) -> void:
	if GameSettings.wave_mode != mode:
		GameSettings.toggle_wave_mode()


## El mapa elegido en la lista (exactamente ese, no el siguiente).
func set_track_layout(layout: int) -> void:
	GameSettings.set_track_layout(layout)
	# Cada mapa admite su cantidad de bots: la fila se rearma (y si había más
	# de los que entran, quedan los que entran).
	if _setup_box and is_instance_valid(_setup_box) and _bots_row_node and is_instance_valid(_bots_row_node):
		var at := _bots_row_node.get_index()
		_bots_row_node.queue_free()
		_setup_box.remove_child(_bots_row_node)
		_bots_row(_setup_box)
		_setup_box.move_child(_bots_row_node, at)


## La fila "Bots": de ninguno hasta los que admite el mapa elegido (ver
## TrackMap.max_bots). Con muchos, los botones son más angostos.
func _bots_row(box: Control) -> Button:
	var most := GameSettings.max_bots_for(GameSettings.track_layout)
	GameSettings.bot_count = mini(GameSettings.bot_count, most)
	var names := ["Sin bots"]
	for i in range(1, most + 1):
		names.append("1 bot" if i == 1 else "%d bots" % i)
	var first := _setup_row(box, "Bots", names, GameSettings.bot_count,
		func(i: int) -> void: GameSettings.bot_count = i, 150.0 if names.size() <= 5 else 104.0)
	_bots_row_node = first.get_parent()
	return first


# ---------------------------------------------------------------- flujo

func go_title() -> void:
	screen = "title"
	choosing_count = true
	_joined.clear()
	InputSetup.clear_assignments()
	_build()


func go_players() -> void:
	GameSettings.save_settings()
	screen = "players"
	# Si cambió la cantidad, se sueltan los que sobran.
	for i in _joined.keys():
		if i >= GameSettings.player_count:
			_joined.erase(i)
	_build()


func go_setup() -> void:
	GameSettings.save_settings()
	screen = "setup"
	_build()


func go_tricks() -> void:
	GameSettings.save_settings()
	screen = "tricks"
	_build()


func go_sumo() -> void:
	GameSettings.save_settings()
	screen = "sumo"
	_build()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	InputSetup.refresh_player_devices()


func start_race() -> void:
	GameSettings.save_settings()
	_launch(RACE_SCENE, RaceConfig.from_settings(), start_requested)


## Modo libre. Con 0 bots: dentro del mapa elegido (para recorrerlo con
## calma, ver ExploreMode). Con bots: mar abierto para practicar.
func start_sandbox() -> void:
	GameSettings.save_settings()
	if GameSettings.bot_count == 0:
		_launch(RACE_SCENE, RaceConfig.explore(), sandbox_requested)
	else:
		_launch(SANDBOX_SCENE, RaceConfig.sandbox(), sandbox_requested)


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


func _start_demo() -> void:
	_idle_time = -1e9
	_launch(RACE_SCENE, RaceConfig.demo(), start_requested)


## Arma la partida y la abre (la configuración viaja con la escena: nada
## global). En los tests (auto_start = false) solo la deja en `started_config`.
func _launch(scene_path: String, config: RaceConfig, done: Signal) -> void:
	started_config = config
	done.emit()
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
	elif event is InputEventMouseMotion and not is_touch(event) and (event as InputEventMouseMotion).relative.length() > 2.0:
		someone_played = true
	if screen == "setup":
		_setup_input(event)
		return
	if screen == "tricks":
		_tricks_input(event)
		return
	if screen == "sumo":
		_sumo_input(event)
		return
	var read := _read(event)
	if read.is_empty():
		return
	get_viewport().set_input_as_handled()
	var device: int = read[0]
	var action: String = read[1]
	if screen == "title":
		match action:
			"accept", "start":
				_title_accept()
			"back":
				if choosing_count:
					choosing_count = false
					_build()
			"left":
				if choosing_count:
					change_player_count(-1)
			"right":
				if choosing_count:
					change_player_count(1)
	else:
		_players_action(device, action)


## Armá la partida: ENTER / Start arranca; ESC / B vuelve a los personajes. El
## resto lo manejan los botones (foco con flechas / stick).
func _setup_input(event: InputEvent) -> void:
	var read := _read(event)
	if read.is_empty():
		return
	match read[1]:
		"start":
			get_viewport().set_input_as_handled()
			start_race()
		"back":
			get_viewport().set_input_as_handled()
			go_players()


## Modo trucos: ENTER / Start arranca; ESC / B vuelve a "Armá la partida".
func _tricks_input(event: InputEvent) -> void:
	var read := _read(event)
	if read.is_empty():
		return
	match read[1]:
		"start":
			get_viewport().set_input_as_handled()
			start_tricks()
		"back":
			get_viewport().set_input_as_handled()
			go_setup()


## Modo sumo: ENTER / Start arranca; ESC / B vuelve a "Armá la partida".
func _sumo_input(event: InputEvent) -> void:
	var read := _read(event)
	if read.is_empty():
		return
	match read[1]:
		"start":
			get_viewport().set_input_as_handled()
			start_sumo()
		"back":
			get_viewport().set_input_as_handled()
			go_setup()


## true si el evento viene de tocar la pantalla (o el mouse que imita el toque).
static func is_touch(event: InputEvent) -> bool:
	return event is InputEventScreenTouch or event is InputEventScreenDrag \
		or (event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION)


func _process(delta: float) -> void:
	if someone_played:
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


func _panel(content: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(16)
	style.set_border_width_all(3)
	style.border_color = Color.BLACK
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = content.size_flags_horizontal
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(content)
	return panel


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font_size)
	_style_tile(b, false)
	return b


## Estilo de un cuadrado: elegido = borde amarillo grueso; con el foco (mando
## o teclado encima) = borde blanco.
func _style_tile(b: Button, selected: bool) -> void:
	b.set_meta("selected", selected)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Palette.UI_TILE if state != "hover" else Palette.UI_TILE_HOVER
		if selected or state == "pressed":
			sb.bg_color = Palette.UI_TILE_ON
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(5 if selected else 2)
		sb.border_color = YELLOW if selected else Palette.UI_INK
		if state == "focus":
			sb.bg_color = Color(0, 0, 0, 0)
			sb.set_border_width_all(4)
			sb.border_color = Color.WHITE
			sb.expand_margin_left = 3.0
			sb.expand_margin_right = 3.0
			sb.expand_margin_top = 3.0
			sb.expand_margin_bottom = 3.0
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)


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
