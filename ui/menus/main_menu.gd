class_name MainMenu
extends Control
## El menú principal, en una lista a la izquierda, encima del fondo 3D
## (MenuBackdrop: el mar con el surfista del J1 andando a la derecha). Pasos:
##   HOME: el inicio, con cuatro opciones: Un jugador, Multijugador (el
##         Online), Ajustes y Personalizar (el surfista, sin entrar a una
##         partida).
##   MODES: los modos de "Un jugador" (carrera, contrarreloj, trucos, sumo,
##         libre y el tutorial) y, en los de más de una persona,
##   COUNT: cuántos juegan.
##   SETTINGS: los ajustes (volumen de la música y de los efectos).
## Lo maneja CharacterSelect, que le pasa lo que toca el jugador (move,
## accept, back).

signal mode_chosen(mode: int)
signal count_chosen
## Se eligió una opción del inicio que lleva a otra pantalla (Multijugador o
## Personalizar; las otras dos se ven acá mismo).
signal home_chosen(option: int)
## Cambió el paso (CharacterSelect lo recuerda para la próxima vez).
signal step_changed

enum Step { HOME, MODES, COUNT, SETTINGS }
## Las opciones del inicio.
enum Home { SOLO, MULTI, SETTINGS, CUSTOMIZE }
const HOME_NAMES := ["Un jugador", "Multijugador", "Ajustes", "Personalizar"]
const HOME_TEXTS := [
	"Carrera, contrarreloj, trucos, sumo, libre y el tutorial (solo o de a varios en la misma compu).",
	"Online: corré contra gente de otras compus.",
	"El volumen de la música y de los efectos.",
	"Cambiá a tu surfista sin entrar a una partida.",
]
## Los modos de "Un jugador": todos menos el Online (que va en Multijugador).
const PLAY_MODES := [
	GameSettings.GameMode.RACE, GameSettings.GameMode.TIME_TRIAL, GameSettings.GameMode.TRICKS,
	GameSettings.GameMode.SUMO, GameSettings.GameMode.FREE, GameSettings.GameMode.TUTORIAL,
]
## Las filas de los ajustes: la música, los efectos y "Volver".
const SETTING_NAMES := ["Música", "Efectos", "Volver"]
const SETTINGS_BACK := 2
## Ancho de la columna de los nombres de los ajustes (las barras van después).
const SETTING_LABEL_WIDTH := 170.0
## Cuánto cambia el volumen con cada toque (de 0 a 1).
const VOLUME_STEP := 0.1

## La lista: dónde empieza y cuánto mide de ancho, y hasta dónde llega la
## sombra que la deja leer sobre el agua.
const LIST_LEFT := 76.0
const LIST_WIDTH := 400.0
const SHADE_WIDTH := 720.0
## El logo (assets/menu/logo.svg, importado como DPITexture: un vector que el
## motor vuelve a dibujar a la resolución de la pantalla).
const LOGO: Texture2D = preload("res://assets/menu/logo.svg")

var step: Step = Step.HOME
## La opción del inicio que tiene el cursor (Home).
var home: int = Home.SOLO
## El modo que tiene el cursor (un GameMode de PLAY_MODES).
var mode: int = 0
## La fila de los ajustes que tiene el cursor.
var setting: int = 0
## true: las ayudas nombran los botones del mando (si no, las teclas).
var pad: bool = false

var _cursor: BoardCursor
var _rows: Array[Label] = []
var _desc: Label
var _count_tiles: Array[PanelContainer] = []
## Las barras de volumen de los ajustes (música y efectos) y su porcentaje.
var _sliders: Array[HSlider] = []
var _percents: Array[Label] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	refresh()


# ---------------------------------------------------------------- acciones

## Mueve el cursor: por la lista (arriba y abajo); de costado cambia cuántos
## juegan o el volumen.
func move(dir: Vector2i) -> void:
	match step:
		Step.COUNT:
			if dir.x != 0:
				set_count(GameSettings.player_count + dir.x)
		Step.HOME:
			if dir.y != 0:
				set_home(posmod(home + dir.y, HOME_NAMES.size()))
		Step.MODES:
			if dir.y != 0:
				set_mode(PLAY_MODES[posmod(_mode_row() + dir.y, PLAY_MODES.size())])
		Step.SETTINGS:
			if dir.y != 0:
				set_setting(posmod(setting + dir.y, SETTING_NAMES.size()))
			elif dir.x != 0 and setting != SETTINGS_BACK:
				set_volume(setting, volume(setting) + dir.x * VOLUME_STEP)


func accept() -> void:
	_tick(1.0)
	match step:
		Step.COUNT:
			count_chosen.emit()
		Step.MODES:
			mode_chosen.emit(mode)
		Step.HOME:
			match home:
				Home.SOLO:
					open_modes()
				Home.SETTINGS:
					setting = 0
					set_step(Step.SETTINGS)
				_:
					home_chosen.emit(home)
		Step.SETTINGS:
			# En una barra pasa a la fila de abajo; en "Volver", vuelve.
			if setting == SETTINGS_BACK:
				back()
			else:
				set_setting(setting + 1)


## Vuelve un paso (de los modos o de los ajustes al inicio). Devuelve false
## si ya está en el inicio. (De cuántos juegan a los modos vuelve
## CharacterSelect.)
func back() -> bool:
	match step:
		Step.MODES:
			home = Home.SOLO
			set_step(Step.HOME)
			return true
		Step.SETTINGS:
			GameSettings.save_settings()
			home = Home.SETTINGS
			set_step(Step.HOME)
			return true
	return false


## "Un jugador": la lista de modos, con el último que se jugó (si es uno de
## ellos; si no, la carrera).
func open_modes() -> void:
	if not mode in PLAY_MODES:
		mode = GameSettings.GameMode.RACE
	set_step(Step.MODES)


func set_home(i: int) -> void:
	i = clampi(i, 0, HOME_NAMES.size() - 1)
	if i == home:
		return
	home = i
	_tick(1.3)
	_mark()


func set_mode(m: int) -> void:
	m = clampi(m, 0, GameSettings.MODE_NAMES.size() - 1)
	if m == mode:
		return
	mode = m
	_tick(1.3)
	_mark()


func set_setting(i: int) -> void:
	i = clampi(i, 0, SETTING_NAMES.size() - 1)
	if i == setting:
		return
	setting = i
	_tick(1.3)
	_mark()


## El volumen de la fila `which` (0: música, 1: efectos), de 0 a 1.
static func volume(which: int) -> float:
	return GameSettings.music_volume if which == 0 else GameSettings.sfx_volume


## Cambia el volumen de la música (0) o de los efectos (1): suena enseguida
## (el tic, con el volumen nuevo de los efectos) y queda guardado.
func set_volume(which: int, v: float) -> void:
	v = clampf(snappedf(v, VOLUME_STEP), 0.0, 1.0)
	if is_equal_approx(v, volume(which)):
		return
	if which == 0:
		GameSettings.music_volume = v
	else:
		GameSettings.sfx_volume = v
	GameSettings.save_settings()
	var audio := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio:
		audio.apply_volumes()
	_tick(1.3)
	_show_volumes()


func set_count(count: int) -> void:
	count = clampi(count, 1, InputSetup.MAX_PLAYERS)
	if count == GameSettings.player_count:
		return
	GameSettings.player_count = count
	_tick(1.3)
	_mark_count()


func _tick(pitch: float) -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play("trick_tick", -16.0, pitch)


func set_step(s: Step) -> void:
	if s == step:
		return
	step = s
	refresh()
	step_changed.emit()


func set_pad(with_pad: bool) -> void:
	if with_pad == pad:
		return
	pad = with_pad
	refresh()


## Cuántos modos se ven (para los tests; 0 si no está en la lista de modos).
func shown_modes() -> int:
	return _rows.size() if step == Step.MODES else 0


## Los textos de la lista que se ve (para los tests).
func shown_rows() -> Array[String]:
	var out: Array[String] = []
	for l in _rows:
		out.append(l.text)
	return out


## En qué fila de la lista de modos está el modo elegido.
func _mode_row() -> int:
	return maxi(PLAY_MODES.find(mode), 0)


## Hasta dónde llega la lista (x, en la pantalla): a su derecha queda el
## surfista, que se gira arrastrando.
func list_right() -> float:
	return LIST_LEFT + LIST_WIDTH


# ---------------------------------------------------------------- armado

func refresh() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_cursor = null
	_rows.clear()
	_count_tiles.clear()
	_sliders.clear()
	_percents.clear()
	_desc = null
	_build_list()
	_mark()
	_mark_count()


func _build_list() -> void:
	# Una sombra suave del lado de la lista, para leerla sobre el agua.
	var shade := TextureRect.new()
	shade.name = "Shade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.03, 0.12, 0.32, 0.5))
	ramp.set_color(1, Color(0.03, 0.12, 0.32, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.width = 64
	tex.height = 4
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_bottom = 1.0
	shade.offset_right = SHADE_WIDTH
	add_child(shade)
	_cursor = BoardCursor.new()
	_cursor.detail = 0.8
	_cursor.grow_scale = 1.25
	add_child(_cursor)
	var box := VBoxContainer.new()
	box.name = "List"
	box.anchor_bottom = 1.0
	box.offset_left = LIST_LEFT
	box.offset_right = LIST_LEFT + LIST_WIDTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	box.add_child(_logo())
	box.add_child(MenuKit.gap(22.0))
	if step == Step.COUNT:
		box.add_child(_left(MenuKit.title(String(GameSettings.MODE_NAMES[mode]).to_upper(), 34, MenuKit.YELLOW)))
		box.add_child(_left(MenuKit.title("¿CUÁNTOS JUEGAN?", 22)))
		box.add_child(MenuKit.gap(8.0))
		var tiles := _count_row(78.0)
		tiles.alignment = BoxContainer.ALIGNMENT_BEGIN
		box.add_child(tiles)
		box.add_child(MenuKit.gap(10.0))
		box.add_child(_left(_note("Cada uno se une con su mando o con el teclado.")))
		box.add_child(MenuKit.gap(16.0))
		var keys := _count_hints()
		keys.alignment = BoxContainer.ALIGNMENT_BEGIN
		box.add_child(keys)
		return
	match step:
		Step.HOME:
			for i in HOME_NAMES.size():
				box.add_child(_list_row(String(HOME_NAMES[i]), _click_home.bind(i)))
		Step.MODES:
			box.add_child(_left(MenuKit.title("UN JUGADOR", 22, MenuKit.YELLOW)))
			for m: int in PLAY_MODES:
				box.add_child(_list_row(String(GameSettings.MODE_NAMES[m]), _click_mode.bind(m)))
		Step.SETTINGS:
			box.add_child(_left(MenuKit.title("AJUSTES", 22, MenuKit.YELLOW)))
			for i in SETTING_NAMES.size():
				box.add_child(_setting_row(i))
	box.add_child(MenuKit.gap(14.0))
	_desc = _note("")
	box.add_child(_left(_desc))
	box.add_child(MenuKit.gap(16.0))
	var pairs := [[MenuKit.key_name("accept", pad), "elegir"]]
	if step != Step.HOME:
		pairs.append([MenuKit.key_name("back", pad), "volver"])
	var hints := MenuKit.hints(pairs, 14)
	hints.alignment = BoxContainer.ALIGNMENT_BEGIN
	# Girar al surfista del fondo: Q / E, o la palanca derecha del mando.
	if pad:
		hints.add_child(MenuKit.cap("PALANCA DER.", 13))
	else:
		hints.add_child(MenuKit.cap(MenuKit.key_name("prev", false), 13))
		hints.add_child(MenuKit.cap(MenuKit.key_name("next", false), 13))
	var spin := MenuKit.text("girar", 14, MenuKit.SOFT)
	spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hints.add_child(spin)
	box.add_child(hints)


## Una fila de la lista: su nombre grande (con lugar a la izquierda para la
## tabla que marca lo elegido).
func _list_row(words: String, on_click: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 54.0
	row.add_child(MenuKit.gap_x(34.0))
	var l := MenuKit.title(words.to_upper(), 32)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	MenuKit.clickable(row, on_click)
	_rows.append(l)
	return row


## Una fila de los ajustes: "MÚSICA ----o---- 80%" (o "VOLVER"). La barra se
## mueve con izquierda / derecha o arrastrándola. Los nombres van en una
## columna fija (así las barras quedan alineadas y la tabla que marca lo
## elegido no las tapa).
func _setting_row(i: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 54.0
	row.add_theme_constant_override("separation", 0)
	row.add_child(MenuKit.gap_x(34.0))
	var column := Control.new()
	column.custom_minimum_size.x = SETTING_LABEL_WIDTH
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	var l := MenuKit.title(String(SETTING_NAMES[i]).to_upper(), 28)
	l.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(l)
	_rows.append(l)
	MenuKit.clickable(row, _click_setting.bind(i))
	if i == SETTINGS_BACK:
		return row
	var slider := HSlider.new()
	slider.name = "Slider"
	slider.theme = PauseMenu._make_theme()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = VOLUME_STEP
	slider.value = volume(i)
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 28.0
	slider.value_changed.connect(func(v: float) -> void:
		setting = i
		_mark()
		set_volume(i, v))
	row.add_child(slider)
	var pct := MenuKit.title("", 22)
	pct.custom_minimum_size.x = 72.0
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pct)
	_sliders.append(slider)
	_percents.append(pct)
	return row


## Las barras y los porcentajes de los ajustes, con los volúmenes de ahora.
func _show_volumes() -> void:
	for i in _sliders.size():
		_sliders[i].set_value_no_signal(volume(i))
		_percents[i].text = "%d%%" % roundi(volume(i) * 100.0)


## Los cuadrados 1 2 3 4 de cuántos juegan.
func _count_row(tile: float) -> HBoxContainer:
	var row := MenuKit.line(12.0)
	for n in range(1, InputSetup.MAX_PLAYERS + 1):
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(tile, tile)
		var l := MenuKit.text(str(n), roundi(tile * 0.5))
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(l)
		MenuKit.clickable(panel, _click_count.bind(n))
		row.add_child(panel)
		_count_tiles.append(panel)
	return row


func _count_hints() -> HBoxContainer:
	return MenuKit.hints([
		[MenuKit.key_name("accept", pad), "seguir"], [MenuKit.key_name("back", pad), "volver"],
	], 14)


## El logo: un dibujo en vector (se dibuja nítido a cualquier tamaño de
## pantalla), con su sombra suave incluida.
func _logo() -> TextureRect:
	var r := TextureRect.new()
	r.name = "Logo"
	r.texture = LOGO
	r.stretch_mode = TextureRect.STRETCH_KEEP
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _note(words: String) -> Label:
	var l := MenuKit.title(words, 17, Color(1.0, 1.0, 1.0, 0.9))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(LIST_WIDTH - 20.0, 48.0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return l


func _left(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


func _click_home(i: int) -> void:
	set_home(i)
	accept()


func _click_mode(m: int) -> void:
	set_mode(m)
	accept()


func _click_setting(i: int) -> void:
	set_setting(i)
	if i == SETTINGS_BACK:
		accept()


func _click_count(n: int) -> void:
	set_count(n)
	accept()


# ---------------------------------------------------------------- lo elegido

## Marca lo que tiene el cursor (la opción, el modo o la fila de los ajustes).
func _mark() -> void:
	var at := -1
	match step:
		Step.HOME:
			at = home
			if _desc:
				_desc.text = HOME_TEXTS[home]
		Step.MODES:
			at = _mode_row()
			if _desc:
				_desc.text = GameSettings.MODE_TEXTS[mode]
		Step.SETTINGS:
			at = setting
			if _desc:
				_desc.text = "Izquierda y derecha cambian el volumen." if setting != SETTINGS_BACK else ""
			_show_volumes()
	if at < 0:
		if _cursor:
			_cursor.point_at(null)
		return
	for i in _rows.size():
		var l := _rows[i]
		l.add_theme_color_override("font_color", Color.WHITE if i == at else Color(1.0, 1.0, 1.0, 0.82))
		l.add_theme_color_override("font_shadow_color", Color(0.03, 0.08, 0.25, 0.5))
	if _cursor and at < _rows.size():
		_cursor.point_at(_rows[at], [_rows[at]])


func _mark_count() -> void:
	for i in _count_tiles.size():
		var on := i + 1 == GameSettings.player_count
		_count_tiles[i].add_theme_stylebox_override("panel", MenuKit.tile_style(on, on, 14.0))
