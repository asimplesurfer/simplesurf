class_name MenuKit
extends RefCounted
## Piezas de los menús con el estilo de "Elegí tu surfista" (PlayerCard):
## textos blancos con sombra suave, paneles azules translúcidos, cuadrados
## que se marcan con un borde celeste y teclas dibujadas como teclas. Las usan
## el menú principal (MainMenu) y la pantalla de la partida (MatchSetup).

const YELLOW := Palette.BUTTER
const INK := Palette.UI_INK
## El celeste de lo elegido (el del jugador 1).
const ACCENT := Color(0.26, 0.76, 0.92)
const PIN := Color(1.0, 0.84, 0.4)
const PANEL_COLOR := Color(0.08, 0.13, 0.33, 0.76)
const TILE := Color(1.0, 1.0, 1.0, 0.1)
const TILE_ON := Color(1.0, 1.0, 1.0, 0.24)
const TILE_SOLID := Color(0.19, 0.24, 0.42)
const SOFT := Color(1.0, 1.0, 1.0, 0.72)
const TEXT_SHADOW := Color(0.03, 0.04, 0.14, 0.55)


## Texto blanco con una sombra suave (sin contorno).
static func text(words: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = words
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(1, font_size / 12))
	l.add_theme_constant_override("shadow_outline_size", maxi(2, font_size / 6))
	return l


## Texto grande para leer sobre el mar o el cielo: con más sombra.
static func title(words: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var l := text(words, font_size, color)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.08, 0.25, 0.5))
	l.add_theme_constant_override("shadow_offset_y", maxi(2, font_size / 12))
	l.add_theme_constant_override("shadow_outline_size", maxi(3, font_size / 6))
	return l


## Una tecla o un botón del mando, dibujado como tecla.
static func cap(words: String, font_size: int = 12) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.9)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 1.0
	sb.border_width_bottom = 2
	sb.border_color = Color(0.62, 0.68, 0.82)
	l.add_theme_stylebox_override("normal", sb)
	l.custom_minimum_size.x = roundf(font_size * 1.7)
	return l


## Ayuda de teclas en un renglón: [[tecla, qué hace], ...].
static func hints(pairs: Array, font_size: int = 13) -> HBoxContainer:
	var row := line(6.0)
	row.custom_minimum_size.y = roundf(font_size * 1.7)
	for p in pairs:
		row.add_child(cap(p[0], font_size - 1))
		var l := text(p[1], font_size, SOFT)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		row.add_child(gap_x(4.0))
	return row


## Renglón centrado.
static func line(separation: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(separation))
	return row


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func gap_x(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = width
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Fondo de un panel (azul translúcido, esquinas redondas).
static func panel_style(radius: float = 22.0, color: Color = PANEL_COLOR) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	return sb


## Fondo de un cuadrado: el elegido lleva el borde celeste (más grueso si el
## cursor está ahí).
static func tile_style(on: bool, strong: bool, radius: float, margin: float = 3.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = TILE_ON if on else TILE
	sb.set_corner_radius_all(int(radius))
	sb.set_content_margin_all(margin)
	if on:
		sb.set_border_width_all(4 if strong else 3)
		sb.border_color = ACCENT if strong else Color(ACCENT, 0.7)
	return sb


## Una imagen que llena su cuadrado (recortando lo que sobra) con las
## esquinas redondeadas.
static func picture(tex: Texture2D, radius: float) -> Control:
	var clip := Panel.new()
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.set_corner_radius_all(int(radius))
	clip.add_theme_stylebox_override("panel", sb)
	var pic := TextureRect.new()
	pic.name = "Picture"
	pic.texture = tex
	# Las fotos se ven mucho más chicas de lo que son: con sus versiones
	# reducidas no titilan.
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(pic)
	return clip


## Hace que `c` responda al click del mouse.
static func clickable(c: Control, on_click: Callable) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.gui_input.connect(func(ev: InputEvent) -> void:
		if is_click(ev):
			on_click.call()
	)


static func is_click(ev: InputEvent) -> bool:
	var mb := ev as InputEventMouseButton
	return mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT


## Nombre de la tecla o del botón del mando para esa acción ("accept",
## "back", "start", "prev", "next"). `pad`: con mando.
static func key_name(action: String, pad: bool) -> String:
	match action:
		"accept":
			return "A" if pad else "ESPACIO"
		"back":
			return "B" if pad else "ESC"
		"start":
			return "START" if pad else "ENTER"
		"prev":
			return "LB" if pad else "Q"
		_:
			return "RB" if pad else "E"
