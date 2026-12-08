class_name MainMenu
extends Control
## El menú principal: se elige el modo de juego y, en los modos de más de una
## persona, cuántos juegan. Los modos van en una lista a la izquierda, encima
## del fondo 3D (MenuBackdrop: el mar con el surfista del J1 andando a la
## derecha). Lo maneja CharacterSelect, que le pasa lo que toca el jugador
## (move, accept, back).

signal mode_chosen(mode: int)
signal count_chosen

enum Step { MODES, COUNT }

## La lista: dónde empieza y cuánto mide de ancho, y hasta dónde llega la
## sombra que la deja leer sobre el agua.
const LIST_LEFT := 76.0
const LIST_WIDTH := 400.0
const SHADE_WIDTH := 720.0
## El logo (assets/menu/logo.svg, importado como DPITexture: un vector que el
## motor vuelve a dibujar a la resolución de la pantalla).
const LOGO: Texture2D = preload("res://assets/menu/logo.svg")

var step: Step = Step.MODES
## El modo que tiene el cursor.
var mode: int = 0
## true: las ayudas nombran los botones del mando (si no, las teclas).
var pad: bool = false

var _cursor: BoardCursor
var _rows: Array[Label] = []
var _desc: Label
var _count_tiles: Array[PanelContainer] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	refresh()


# ---------------------------------------------------------------- acciones

## Mueve el cursor: entre los modos (arriba y abajo), o cambia cuántos juegan
## (de costado).
func move(dir: Vector2i) -> void:
	if step == Step.COUNT:
		if dir.x != 0:
			set_count(GameSettings.player_count + dir.x)
		return
	if dir.y != 0:
		set_mode(posmod(mode + dir.y, GameSettings.MODE_NAMES.size()))


func accept() -> void:
	_tick(1.0)
	if step == Step.COUNT:
		count_chosen.emit()
	else:
		mode_chosen.emit(mode)


func set_mode(m: int) -> void:
	m = clampi(m, 0, GameSettings.MODE_NAMES.size() - 1)
	if m == mode:
		return
	mode = m
	_tick(1.3)
	_mark()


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


func set_pad(with_pad: bool) -> void:
	if with_pad == pad:
		return
	pad = with_pad
	refresh()


## Cuántos modos se ven (para los tests).
func shown_modes() -> int:
	return _rows.size()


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
	for i in GameSettings.MODE_NAMES.size():
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 54.0
		row.add_child(MenuKit.gap_x(34.0))
		var l := MenuKit.title(String(GameSettings.MODE_NAMES[i]).to_upper(), 32)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		MenuKit.clickable(row, _click_mode.bind(i))
		box.add_child(row)
		_rows.append(l)
	box.add_child(MenuKit.gap(14.0))
	_desc = _note("")
	box.add_child(_left(_desc))
	box.add_child(MenuKit.gap(16.0))
	var hints := MenuKit.hints([[MenuKit.key_name("accept", pad), "elegir"]], 14)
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


func _click_mode(i: int) -> void:
	set_mode(i)
	accept()


func _click_count(n: int) -> void:
	set_count(n)
	accept()


# ---------------------------------------------------------------- lo elegido

## Marca el modo que tiene el cursor.
func _mark() -> void:
	if step != Step.MODES:
		if _cursor:
			_cursor.point_at(null)
		return
	if _desc:
		_desc.text = GameSettings.MODE_TEXTS[mode]
	for i in _rows.size():
		var l := _rows[i]
		l.add_theme_color_override("font_color", Color.WHITE if i == mode else Color(1.0, 1.0, 1.0, 0.82))
		l.add_theme_color_override("font_shadow_color", Color(0.03, 0.08, 0.25, 0.5))
	if _cursor and mode < _rows.size():
		_cursor.point_at(_rows[mode], [_rows[mode]])


func _mark_count() -> void:
	for i in _count_tiles.size():
		var on := i + 1 == GameSettings.player_count
		_count_tiles[i].add_theme_stylebox_override("panel", MenuKit.tile_style(on, on, 14.0))
