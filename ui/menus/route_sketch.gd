class_name RouteSketch
extends Control
## El dibujo del recorrido de un mapa (su línea central y sus caminos
## alternativos, vistos desde arriba, con un punto en la meta): se ve de un
## vistazo qué forma tiene la pista. Va en una esquina de la foto de cada mapa
## y, si el mapa todavía no tiene foto, en su lugar.

## El mapa (null: no dibuja nada).
var map: TrackMap:
	set(value):
		map = value
		queue_redraw()
var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()
## Grosor de la línea, como fracción del lado más chico.
var weight: float = 0.07
## Margen, como fracción del lado más chico.
var margin: float = 0.14
## Con un cuadrado oscuro de fondo (para leerlo encima de una foto).
var badge: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if map == null:
		return
	var shape := map.track_shape()
	var pts: PackedVector2Array = shape.get("points", PackedVector2Array())
	if pts.size() < 2:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var branches: Array = shape.get("branches", [])
	for b: PackedVector2Array in branches:
		for p in b:
			lo = lo.min(p)
			hi = hi.max(p)
	var side := minf(size.x, size.y)
	if badge:
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.04, 0.08, 0.24, 0.72)
		back.set_corner_radius_all(int(side * 0.2))
		draw_style_box(back, Rect2(Vector2.ZERO, size))
	var room := size - Vector2.ONE * side * margin * 2.0
	var span := (hi - lo).max(Vector2.ONE)
	var zoom := minf(room.x / span.x, room.y / span.y)
	var offset := size * 0.5 - (lo + hi) * 0.5 * zoom
	var width := maxf(side * weight, 1.5)
	var shadow := Color(0.02, 0.06, 0.2, 0.55 * color.a)
	var main := _placed(pts, zoom, offset)
	# Cerrado (la vuelta termina donde empieza).
	main.append(main[0])
	var lines: Array[PackedVector2Array] = []
	for b: PackedVector2Array in branches:
		if b.size() >= 2:
			lines.append(_placed(b, zoom, offset))
	for line in lines:
		draw_polyline(line, shadow, width * 0.6 + 3.0, true)
	draw_polyline(main, shadow, width + 3.0, true)
	for line in lines:
		draw_polyline(line, Color(color, color.a * 0.75), width * 0.6, true)
	draw_polyline(main, color, width, true)
	# La meta.
	draw_circle(main[0], width * 1.25 + 1.5, shadow)
	draw_circle(main[0], width * 1.25, MenuKit.YELLOW)


func _placed(pts: PackedVector2Array, zoom: float, offset: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p * zoom + offset)
	return out
