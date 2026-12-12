class_name ControlGlyph
extends Control
## Ícono de un control del juego: con mando, los cuatro botones en rombo con
## el que toca lleno (y su forma), el stick o el gatillo; con teclado, la tecla.
## Lo usan la guía de controles (ControlsHint), los subtítulos de los diálogos
## (adentro del texto, ver DialogueBox) y el maestro del tutorial (arriba de
## la cabeza, el botón que aprieta).
##
## Las acciones: &"jump" (saltar / trucos / levantarse), &"turbo", &"drift",
## &"steer" (girar), &"dive" (caer rápido) y &"look_back" (mirar atrás).

## [botón del mando, tecla] de cada acción (la tecla es la de J1).
const ACTIONS := {
	&"jump": ["bottom", "ESPACIO"],
	&"turbo": ["right", "E"],
	&"drift": ["left", "S"],
	&"steer": ["stick", "A  D"],
	&"dive": ["stick_down", "S"],
	&"look_back": ["lt", "Q"],
}

const INK := Color(0.05, 0.13, 0.2)
const WHITE := Color(1.0, 1.0, 1.0)
const DIM := Color(1.0, 1.0, 1.0, 0.3)

var action: StringName = &"jump":
	set(value):
		action = value
		_resize()
var pad: bool = true:
	set(value):
		if value != pad:
			pad = value
			_resize()
## Alto del ícono (px).
var icon: float = 28.0:
	set(value):
		icon = value
		_resize()
## 0..1: lo agranda un momento (al apretarlo).
var pulse: float = 0.0:
	set(value):
		pulse = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resize()


func _resize() -> void:
	custom_minimum_size = Vector2(width(action, pad, icon, get_theme_default_font()), icon)
	queue_redraw()


func _draw() -> void:
	var s := 1.0 + 0.25 * pulse
	draw_set_transform(size * 0.5 * (1.0 - s), 0.0, Vector2.ONE * s)
	draw_glyph(self, size * 0.5, action, pad, icon, get_theme_default_font())
	draw_set_transform(Vector2.ZERO)


## Ancho del ícono de `act` (con teclado, lo que mida la tecla).
static func width(act: StringName, with_pad: bool, h: float, font: Font) -> float:
	if with_pad or font == null:
		return h
	var fs := key_font_size(h)
	return maxf(h, font.get_string_size(key_text(act), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + h * 0.5)


static func key_text(act: StringName) -> String:
	return str(ACTIONS.get(act, ["", "?"])[1])


static func key_font_size(h: float) -> int:
	return maxi(int(round(h * 0.46)), 8)


## Dibuja el ícono de `act` en `ci`, centrado en `c`, de alto `h`.
static func draw_glyph(ci: CanvasItem, c: Vector2, act: StringName, with_pad: bool, h: float, font: Font) -> void:
	var entry: Array = ACTIONS.get(act, ["bottom", "?"])
	if with_pad:
		draw_pad(ci, c, entry[0], h)
	else:
		draw_key(ci, c, width(act, false, h, font), h, entry[1], font)


## Los cuatro botones en rombo, con el que corresponde lleno y su forma; o el
## stick, o el gatillo izquierdo.
static func draw_pad(ci: CanvasItem, c: Vector2, which: String, h: float) -> void:
	var r := h * 0.5
	var k := h / 28.0
	if which == "stick":
		ci.draw_circle(c, r, Color(0.0, 0.0, 0.0, 0.35))
		ci.draw_arc(c, r, 0.0, TAU, 28, WHITE, 1.6 * k, true)
		ci.draw_circle(c, r * 0.48, WHITE)
		# Flechitas a los costados (izquierda / derecha).
		for s in [-1.0, 1.0]:
			var tip := c + Vector2(s * r * 0.92, 0.0)
			ci.draw_colored_polygon(PackedVector2Array([
				tip, tip + Vector2(-s * 4.0, -3.5) * k, tip + Vector2(-s * 4.0, 3.5) * k]), WHITE)
		return
	if which == "stick_down":
		# El stick empujado hacia abajo, con su flechita.
		ci.draw_circle(c, r, Color(0.0, 0.0, 0.0, 0.35))
		ci.draw_arc(c, r, 0.0, TAU, 28, WHITE, 1.6 * k, true)
		ci.draw_circle(c + Vector2(0.0, -r * 0.2), r * 0.36, WHITE)
		var tip := c + Vector2(0.0, r * 0.68)
		ci.draw_polyline(PackedVector2Array([
			tip + Vector2(-r * 0.36, -r * 0.3), tip, tip + Vector2(r * 0.36, -r * 0.3)]), WHITE, 2.2 * k, true)
		return
	if which == "lt":
		# El gatillo izquierdo: una pestaña redondeada arriba, llena.
		var rect := Rect2(c - Vector2(r * 0.8, r * 0.85), Vector2(r * 1.6, r * 1.7))
		var box := StyleBoxFlat.new()
		box.bg_color = WHITE
		box.border_color = Color(0.0, 0.0, 0.0, 0.45)
		box.set_border_width_all(int(maxf(1.0, 1.5 * k)))
		box.corner_radius_top_left = int(r * 0.9)
		box.corner_radius_top_right = int(r * 0.3)
		box.corner_radius_bottom_left = int(r * 0.25)
		box.corner_radius_bottom_right = int(r * 0.25)
		ci.draw_style_box(box, rect)
		return
	var offs := {"top": Vector2(0, -1), "right": Vector2(1, 0), "bottom": Vector2(0, 1), "left": Vector2(-1, 0)}
	var d := r * 0.6
	var br := r * 0.38
	for key in offs:
		if key == which:
			continue
		ci.draw_circle(c + offs[key] * d, br * 0.8, DIM)
	# El botón que toca: más grande, blanco, con su forma en oscuro.
	var p: Vector2 = c + offs.get(which, Vector2.DOWN) * d
	var big := br * 1.5
	ci.draw_circle(p, big + 1.5 * k, Color(0.0, 0.0, 0.0, 0.45))
	ci.draw_circle(p, big, WHITE)
	var s := big * 0.5
	match which:
		"bottom":
			ci.draw_line(p + Vector2(-s, -s), p + Vector2(s, s), INK, 1.8 * k, true)
			ci.draw_line(p + Vector2(-s, s), p + Vector2(s, -s), INK, 1.8 * k, true)
		"right":
			ci.draw_arc(p, s * 1.05, 0.0, TAU, 20, INK, 1.6 * k, true)
		"left":
			ci.draw_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), INK, false, 1.6 * k)


## Una tecla con su nombre.
static func draw_key(ci: CanvasItem, c: Vector2, w: float, h: float, text: String, font: Font) -> void:
	var k := h / 28.0
	var rect := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	var box := StyleBoxFlat.new()
	box.bg_color = INK
	box.border_color = WHITE
	box.set_border_width_all(int(maxf(1.0, 2.0 * k)))
	box.border_width_bottom = int(maxf(2.0, 4.0 * k))
	box.set_corner_radius_all(int(5.0 * k))
	ci.draw_style_box(box, rect)
	if font == null:
		return
	var fs := key_font_size(h)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, Vector2(c.x - tw * 0.5, c.y + font.get_ascent(fs) * 0.3), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, WHITE)
