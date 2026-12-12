class_name TrickRing
extends Control
## Ayuda del tutorial para el momento de soltar un truco: un aro que se llena
## con cada vuelta de la tabla. Arriba tiene una marca: el "cling" (la vuelta
## completa). Cuando soltar es limpio (ver Rider.release_is_clean), se pone
## verde. Se ve solo mientras gira.

const RADIUS := 34.0
## Dónde va (px desde arriba al medio de la pantalla).
const CENTER := Vector2(-170.0, 108.0)
const CLEAN := Color(0.4, 1.0, 0.45)

var rider: Rider
var _alpha: float = 0.0
var _flash: float = 0.0
var _last_units: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Arriba, a la izquierda del contador de vueltas (×N): ahí no tapa al
	# surfista en el aire.
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = CENTER.x - RADIUS - 6.0
	offset_right = CENTER.x + RADIUS + 6.0
	offset_top = CENTER.y - RADIUS - 6.0
	offset_bottom = CENTER.y + RADIUS + 6.0


func _process(delta: float) -> void:
	var spinning := rider != null and is_instance_valid(rider) and not rider.grounded and rider.trick_angle > 0.0
	_alpha = move_toward(_alpha, 1.0 if spinning else 0.0, delta / 0.15)
	if spinning:
		var u := int(floor(rider.trick_units_now() + 0.0001))
		if u > _last_units:
			_flash = 1.0
		_last_units = u
	elif rider and rider.grounded:
		_last_units = 0
	_flash = move_toward(_flash, 0.0, delta / 0.35)
	modulate.a = _alpha
	visible = _alpha > 0.0
	queue_redraw()


func _draw() -> void:
	if rider == null or not is_instance_valid(rider):
		return
	var c := size * 0.5
	var u := rider.trick_units_now()
	var frac: float = u - floor(u)
	var clean := rider.release_is_clean()
	var col := CLEAN if clean else Color.WHITE
	draw_circle(c, RADIUS + 4.0, Color(0.0, 0.0, 0.0, 0.35))
	draw_arc(c, RADIUS, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.25), 5.0, true)
	draw_arc(c, RADIUS, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, col, 6.0, true)
	# La marca del cling, arriba.
	var top := c + Vector2(0.0, -RADIUS)
	draw_line(top + Vector2(0.0, -9.0), top + Vector2(0.0, 9.0), CLEAN, 4.0, true)
	if _flash > 0.0:
		draw_arc(c, RADIUS + 6.0 + 10.0 * (1.0 - _flash), 0.0, TAU, 48, Color(CLEAN, _flash), 3.0, true)
