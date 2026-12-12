class_name ObjectiveTracker
extends Control
## El objetivo de ahora, chiquito arriba a la derecha (como en los juegos de
## mundo abierto): qué hacer y cuánto falta ("Pasá por aros 1/3"). Al
## cumplirlo se tilda en verde y se va solo. Lo usa el tutorial (ver
## TutorialDirector); sirve para cualquier modo con historia.

const WIDTH := 300.0
const TOP := 18.0
const MARGIN := 18.0
const DONE_COLOR := Color(0.45, 1.0, 0.5)
const HEAD_COLOR := Color(1.0, 0.86, 0.2)

var text: String = ""
var need: int = 0
var count: int = 0
var done: bool = false

var _head: Label
var _label: Label
var _show: float = 0.0
var _pop: float = 0.0
var _done_time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -WIDTH - MARGIN
	offset_right = -MARGIN
	offset_top = TOP
	offset_bottom = TOP + 70.0


func _ready() -> void:
	_head = _make(15, HEAD_COLOR)
	_head.text = "OBJETIVO"
	_head.position = Vector2(40.0, 4.0)
	_label = _make(22, Color.WHITE)
	_label.position = Vector2(40.0, 22.0)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size.x = WIDTH - 44.0
	modulate.a = 0.0


func _make(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


## Un objetivo nuevo: `goal` y, si se cuenta, cuántas veces (`times` > 1).
func set_goal(goal: String, times: int = 1) -> void:
	text = goal
	need = times
	count = 0
	done = false
	_done_time = 0.0
	_pop = 1.0
	_refresh()


func set_count(n: int) -> void:
	if n == count:
		return
	count = n
	_pop = 1.0
	_refresh()


## Cumplido: se tilda y se va al rato.
func complete() -> void:
	if done or text == "":
		return
	done = true
	count = need
	_pop = 1.0
	_done_time = 1.8
	_refresh()


func clear() -> void:
	text = ""
	done = false


func _refresh() -> void:
	if _label == null:
		return
	_label.text = text if need <= 1 else "%s  %d/%d" % [text, count, need]
	_label.add_theme_color_override("font_color", DONE_COLOR if done else Color.WHITE)
	queue_redraw()


func _process(delta: float) -> void:
	if done:
		_done_time -= delta
		if _done_time <= 0.0:
			text = ""
	var want := 1.0 if text != "" else 0.0
	_show = move_toward(_show, want, delta / 0.25)
	modulate.a = _show
	# Entra deslizándose desde la derecha.
	var e := _show * _show * (3.0 - 2.0 * _show)
	var slide := (1.0 - e) * 60.0
	offset_left = -WIDTH - MARGIN + slide
	offset_right = -MARGIN + slide
	_pop = move_toward(_pop, 0.0, delta / 0.4)
	_label.size.x = WIDTH - 44.0
	offset_bottom = TOP + maxf(70.0, _label.position.y + _label.get_combined_minimum_size().y + 6.0)
	queue_redraw()


func _draw() -> void:
	if text == "":
		return
	# Un círculo a la izquierda: vacío mientras falta, verde y tildado al cumplir.
	var c := Vector2(18.0, 38.0)
	var r := 11.0 * (1.0 + 0.3 * _pop)
	draw_circle(c, r + 2.0, Color(0.0, 0.0, 0.0, 0.5))
	if done:
		draw_circle(c, r, DONE_COLOR)
		draw_polyline(PackedVector2Array([c + Vector2(-5.5, 0.0), c + Vector2(-1.5, 4.5), c + Vector2(6.0, -5.0)]),
			Color(0.05, 0.2, 0.08), 3.0, true)
	else:
		draw_arc(c, r, 0.0, TAU, 32, Color.WHITE, 2.5, true)
		if need > 1 and count > 0:
			draw_arc(c, r * 0.55, -PI / 2.0, -PI / 2.0 + TAU * count / need, 24, HEAD_COLOR, r * 0.9, false)
