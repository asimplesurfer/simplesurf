class_name TutorialStartPrompt
extends Control
## Antes de largar el tutorial: "Tocá [jump] para empezar" y "Mantené [jump]
## para saltear", con un círculo que se llena mientras se mantiene (ver
## TutorialDirector). El director le pasa cuánto se mantuvo (`hold`, 0..1).
## Al terminar (`finish`), solo "[jump] Ir al menú".

const ICON := 34.0
const TEXT_SIZE := 22

var pad: bool = true
## 0..1: cuánto se mantuvo para saltear.
var hold: float = 0.0
## Terminó el tutorial: solo el botón para ir al menú.
var finish: bool = false
var _t: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -320.0
	offset_right = 320.0
	offset_top = -205.0
	offset_bottom = -145.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var y := size.y * 0.5
	var start := "Ir al menú" if finish else "Empezar"
	var skip := "Mantené para saltear"
	var gw := ControlGlyph.width(&"jump", pad, ICON, font)
	# A la izquierda: el botón y "Empezar" (late un poco).
	var beat := 1.0 + 0.05 * sin(_t * 6.0)
	# (Separados: en el medio queda la tabla de quien juega.)
	var left_c := Vector2(size.x * 0.5 - 60.0 if finish else size.x * 0.18 - 50.0, y)
	draw_set_transform(left_c * (1.0 - beat), 0.0, Vector2.ONE * beat)
	ControlGlyph.draw_glyph(self, left_c, &"jump", pad, ICON, font)
	draw_set_transform(Vector2.ZERO)
	_text(font, Vector2(left_c.x + gw * 0.5 + 10.0, y), start, Color.WHITE)
	if finish:
		return
	# A la derecha: el botón dentro de un círculo que se llena, y el texto.
	var right_c := Vector2(size.x * 0.67, y)
	var r := maxf(gw, ICON) * 0.5 + 9.0
	draw_circle(right_c, r, Color(0.0, 0.0, 0.0, 0.4))
	draw_arc(right_c, r, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.3), 4.0, true)
	if hold > 0.0:
		draw_arc(right_c, r, -PI / 2.0, -PI / 2.0 + TAU * hold, 40, Color(1.0, 0.86, 0.2), 5.0, true)
	ControlGlyph.draw_glyph(self, right_c, &"jump", pad, ICON * 0.8, font)
	_text(font, Vector2(right_c.x + r + 10.0, y), skip, Color(0.85, 0.92, 1.0))


func _text(font: Font, at: Vector2, text: String, color: Color) -> void:
	var p := at + Vector2(0.0, font.get_ascent(TEXT_SIZE) * 0.36)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, 7, Color(0.0, 0.0, 0.0, 0.85))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, color)
