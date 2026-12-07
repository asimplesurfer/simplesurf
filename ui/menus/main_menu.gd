class_name MainMenu
extends Control
## El menú principal: se elige el modo de juego y, en los modos de más de una
## persona, cuántos juegan. Va encima del fondo 3D (MenuBackdrop); lo maneja
## CharacterSelect, que le pasa lo que toca el jugador (move, accept, back).
##
## Hay tres estilos de prueba, para compararlos y quedarse con uno (se pasa de
## uno a otro con Q / E o LB / RB):
## - SEA: los modos en una lista a la izquierda, sobre el mar, con el
##   surfista del J1 flotando a la derecha.
## - MATCH: la misma lista sobre una franja translúcida, con una carrera de
##   bots de fondo.
## - CARDS: los modos como tarjetas con foto, una al lado de la otra.

signal mode_chosen(mode: int)
signal count_chosen
signal style_changed

enum Style { SEA, MATCH, CARDS }
const STYLE_NAMES := ["Mar y surfista", "Partida de fondo", "Tarjetas"]
enum Step { MODES, COUNT }

## La lista (estilos SEA y MATCH): dónde empieza y cuánto mide de ancho.
const LIST_LEFT := 76.0
const LIST_WIDTH := 400.0
const BAND_WIDTH := 500.0
## Las tarjetas (estilo CARDS): tamaño, separación y cuánto crece la elegida.
const CARD := Vector2(214.0, 246.0)
const CARD_GAP := 16.0
const CARD_GROW := 1.07
const CARD_REST := 0.96

var style: int = Style.SEA
var step: Step = Step.MODES
## El modo que tiene el cursor.
var mode: int = 0
## true: las ayudas nombran los botones del mando (si no, las teclas).
var pad: bool = false

var _cursor: BoardCursor
var _rows: Array[Label] = []
var _cards: Array[Control] = []
var _desc: Label
var _count_tiles: Array[PanelContainer] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	refresh()


# ---------------------------------------------------------------- acciones

## Mueve el cursor: entre los modos (arriba y abajo en las listas, de costado
## en las tarjetas), o cambia cuántos juegan.
func move(dir: Vector2i) -> void:
	if step == Step.COUNT:
		if dir.x != 0:
			set_count(GameSettings.player_count + dir.x)
		return
	var by := dir.x if style == Style.CARDS else dir.y
	if by != 0:
		set_mode(posmod(mode + by, GameSettings.MODE_NAMES.size()))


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


## Pasa al estilo siguiente (o al anterior).
func shift_style(by: int) -> void:
	style = posmod(style + by, STYLE_NAMES.size())
	_tick(1.0)
	refresh()
	style_changed.emit()


func set_pad(with_pad: bool) -> void:
	if with_pad == pad:
		return
	pad = with_pad
	refresh()


## Cuántos modos se ven (para los tests).
func shown_modes() -> int:
	return _cards.size() if style == Style.CARDS else _rows.size()


# ---------------------------------------------------------------- armado

func refresh() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_cursor = null
	_rows.clear()
	_cards.clear()
	_count_tiles.clear()
	_desc = null
	if style == Style.CARDS:
		_build_cards()
	else:
		_build_list()
	if step == Step.MODES:
		_build_switch()
	_mark()
	_mark_count()


func _build_list() -> void:
	if style == Style.MATCH:
		var band := Panel.new()
		band.name = "Band"
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.add_theme_stylebox_override("panel", MenuKit.panel_style(0.0))
		band.anchor_bottom = 1.0
		band.offset_right = BAND_WIDTH
		add_child(band)
	else:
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
		shade.offset_right = BAND_WIDTH + 220.0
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
	box.add_child(_left(_logo(66)))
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
	box.add_child(hints)


func _build_cards() -> void:
	var box := VBoxContainer.new()
	box.name = "Cards"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	box.add_child(_logo(62))
	box.add_child(MenuKit.gap(12.0))
	if step == Step.COUNT:
		var wrap := CenterContainer.new()
		box.add_child(wrap)
		var panel := PanelContainer.new()
		var sb := MenuKit.panel_style(22.0)
		sb.set_content_margin_all(26.0)
		panel.add_theme_stylebox_override("panel", sb)
		wrap.add_child(panel)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 12)
		panel.add_child(inner)
		inner.add_child(MenuKit.text(String(GameSettings.MODE_NAMES[mode]).to_upper(), 30, MenuKit.YELLOW))
		inner.add_child(MenuKit.text("¿CUÁNTOS JUEGAN?", 20))
		inner.add_child(_count_row(84.0))
		inner.add_child(_note("Cada uno se une con su mando o con el teclado."))
		inner.add_child(_count_hints())
		return
	var row := MenuKit.line(CARD_GAP)
	row.custom_minimum_size.y = CARD.y * CARD_GROW + 8.0
	box.add_child(row)
	for i in GameSettings.MODE_NAMES.size():
		var card := _card(i)
		row.add_child(card)
		_cards.append(card)
	_desc = MenuKit.title("", 20)
	_desc.custom_minimum_size.y = 30.0
	box.add_child(_desc)
	box.add_child(MenuKit.hints([[MenuKit.key_name("accept", pad), "elegir"]], 14))


## La tarjeta de un modo: su foto y su nombre (de qué se trata el elegido
## va abajo de las tarjetas).
func _card(i: int) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = CARD
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(inner)
	var photo := MenuKit.picture(MenuPhotos.mode(i), 12.0)
	photo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(photo)
	var title := MenuKit.text(String(GameSettings.MODE_NAMES[i]).to_upper(), 22)
	title.name = "Title"
	title.custom_minimum_size.y = 34.0
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inner.add_child(title)
	MenuKit.clickable(panel, _click_mode.bind(i))
	return panel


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


## El botón provisorio para pasar de un estilo de menú a otro.
func _build_switch() -> void:
	var row := HBoxContainer.new()
	row.name = "StyleSwitch"
	row.add_theme_constant_override("separation", 8)
	row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -18.0
	row.offset_bottom = -12.0
	var tag := MenuKit.title("MENÚ DE PRUEBA", 12, MenuKit.SOFT)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tag)
	row.add_child(MenuKit.cap(MenuKit.key_name("prev", pad)))
	var which := MenuKit.title("%d DE %d · %s" % [style + 1, STYLE_NAMES.size(), String(STYLE_NAMES[style]).to_upper()], 15)
	which.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(which)
	row.add_child(MenuKit.cap(MenuKit.key_name("next", pad)))
	MenuKit.clickable(row, shift_style.bind(1))
	add_child(row)


func _logo(font_size: int) -> Label:
	var l := MenuKit.title("SimpleSurf", font_size, MenuKit.YELLOW)
	l.name = "Logo"
	return l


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
	for i in _cards.size():
		var on := i == mode
		var sb := MenuKit.panel_style(18.0, Color(0.08, 0.13, 0.33, 0.9 if on else 0.72))
		sb.set_content_margin_all(12.0)
		if on:
			sb.set_border_width_all(4)
			sb.border_color = MenuKit.ACCENT
		_cards[i].add_theme_stylebox_override("panel", sb)
		var title := _cards[i].find_child("Title", true, false) as Label
		if title:
			title.add_theme_color_override("font_color", MenuKit.YELLOW if on else Color.WHITE)


func _mark_count() -> void:
	for i in _count_tiles.size():
		var on := i + 1 == GameSettings.player_count
		_count_tiles[i].add_theme_stylebox_override("panel", MenuKit.tile_style(on, on, 14.0))


## La tarjeta elegida crece un poco (y las demás se achican), de a poco.
func _process(delta: float) -> void:
	if _cards.is_empty():
		return
	var k := 1.0 - exp(-14.0 * delta)
	for i in _cards.size():
		var card := _cards[i]
		card.pivot_offset = card.size * 0.5
		var want := CARD_GROW if i == mode else CARD_REST
		card.scale = card.scale.lerp(Vector2.ONE * want, k)
		card.z_index = 1 if i == mode else 0
