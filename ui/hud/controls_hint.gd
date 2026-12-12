extends Control
## Guía chiquita de controles (abajo a la derecha, arriba del puesto): un ícono
## y qué hace cada botón. Con mando, los botones en rombo con su forma (✕ ○ □);
## con teclado, la tecla (los íconos los dibuja ControlGlyph). La HUD decide
## cuándo se ve (ver Hud._update_hint) y la desliza hacia la derecha para
## esconderla. En el tutorial arranca vacía y se va llenando con lo que se
## aprende (ver `only`).

## true: íconos de mando; false: teclas.
var pad: bool = true:
	set(value):
		if value != pad:
			pad = value
			queue_redraw()

## [acción (ver ControlGlyph), qué hace].
const ROWS := [
	[&"jump", "Saltar · trucos"],
	[&"turbo", "Nitro"],
	[&"drift", "Derrape"],
	[&"steer", "Girar"],
	[&"dive", "Caer rápido"],
	[&"look_back", "Mirar atrás"],
]
## Las que se ven en las carreras de siempre.
const NORMAL: Array[StringName] = [&"jump", &"turbo", &"drift", &"steer", &"dive"]
const ROW_H := 30.0
const ICON := 28.0
const TEXT_SIZE := 17

const WHITE := Color(1.0, 1.0, 1.0)

## Las acciones que se muestran, en el orden de ROWS.
var only: Array[StringName] = NORMAL.duplicate():
	set(value):
		only = value
		_resize()
## La fila recién sumada brilla un momento (0..1; la baja la HUD).
var fresh: StringName = &""
var fresh_glow: float = 0.0:
	set(value):
		fresh_glow = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resize()


func rows() -> Array:
	return ROWS.filter(func(row: Array) -> bool: return row[0] in only)


func _resize() -> void:
	custom_minimum_size = Vector2(230.0, ROW_H * NORMAL.size())
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var shown := rows()
	# Abajo de todo, como siempre: con menos filas, quedan pegadas abajo.
	var top := size.y - shown.size() * ROW_H
	for i in shown.size():
		var row: Array = shown[i]
		var act: StringName = row[0]
		var y := top + i * ROW_H + ROW_H * 0.5
		# El texto a la izquierda, alineado a la derecha; el ícono al final.
		var icon_w := ControlGlyph.width(act, pad, ICON, font)
		var icon_c := Vector2(size.x - icon_w * 0.5, y)
		var label: String = row[1]
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var tp := Vector2(size.x - icon_w - 10.0 - tw, y + font.get_ascent(TEXT_SIZE) * 0.36)
		var col := WHITE
		if act == fresh and fresh_glow > 0.0:
			col = WHITE.lerp(Color(1.0, 0.86, 0.2), fresh_glow)
		draw_string_outline(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 5, Color(0.0, 0.0, 0.0, 0.55))
		draw_string(font, tp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, col)
		ControlGlyph.draw_glyph(self, icon_c, act, pad, ICON, font)
