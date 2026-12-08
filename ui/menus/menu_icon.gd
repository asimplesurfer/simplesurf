class_name MenuIcon
extends Control
## Ícono de línea para los menús (la pausa, elegir surfista), dibujado con
## trazos: se ve nítido en cualquier tamaño y no depende de la letra (que no
## tiene flechas ni triángulos).
##   PLAY: continuar, RESTART: reiniciar (flecha que da la vuelta), SETTINGS:
##   ajustes (engranaje), HOME: volver al menú (casita), BACK: volver (flecha
##   que dobla hacia la izquierda), EDIT: personalizar (lápiz), CHECK: listo
##   (tilde), MAP: el mapa (un plano plegado), FLAG: las reglas de la partida
##   (una bandera), SUN: el ambiente (un sol).

enum Kind { PLAY, RESTART, SETTINGS, HOME, BACK, EDIT, CHECK, MAP, FLAG, SUN }

var kind: Kind = Kind.PLAY:
	set(value):
		kind = value
		queue_redraw()
var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	match kind:
		Kind.PLAY:
			_play(c, s)
		Kind.RESTART:
			_restart(c, s)
		Kind.SETTINGS:
			_gear(c, s)
		Kind.HOME:
			_home(c, s)
		Kind.BACK:
			_back(c, s)
		Kind.EDIT:
			_pencil(c, s)
		Kind.CHECK:
			_check(c, s)
		Kind.MAP:
			_map(c, s)
		Kind.FLAG:
			_flag(c, s)
		Kind.SUN:
			_sun(c, s)


## Triángulo que apunta a la derecha, con las puntas redondeadas.
func _play(c: Vector2, s: float) -> void:
	var h := s * 0.82
	var w := h * 0.88
	var x := c.x - w * 0.42
	var corners := [Vector2(x, c.y - h * 0.5), Vector2(x + w, c.y), Vector2(x, c.y + h * 0.5)]
	_fill(_rounded(corners, s * 0.08))


## Flecha que da casi toda la vuelta (contra el reloj) y termina arriba a la
## izquierda, con la punta en ángulo.
func _restart(c: Vector2, s: float) -> void:
	var r := s * 0.36
	var width := maxf(s * 0.075, 1.2)
	var from := PI
	var to := -PI * 0.75
	var arc := PackedVector2Array()
	for k in 33:
		var a := lerpf(from, to, k / 32.0)
		arc.append(c + Vector2(cos(a), sin(a)) * r)
	draw_polyline(arc, color, width, true)
	# Punta: hacia donde iba la flecha (abajo a la izquierda), en ángulo recto.
	var tip := arc[arc.size() - 1]
	var dir := Vector2(sin(to), -cos(to))
	var arm := s * 0.24
	var head := PackedVector2Array([
		tip - dir.rotated(PI * 0.25) * arm, tip, tip - dir.rotated(-PI * 0.25) * arm
	])
	draw_polyline(head, color, width, true)


## Flecha hacia la izquierda que sale de una línea que baja y dobla.
func _back(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	var y := c.y - s * 0.14
	var tip := Vector2(c.x - s * 0.42, y)
	var bend := c.x + s * 0.1
	var r := s * 0.28
	var line := PackedVector2Array([tip + Vector2(width * 0.6, 0.0)])
	for k in 13:
		var a := lerpf(-PI * 0.5, 0.0, k / 12.0)
		line.append(Vector2(bend, y + r) + Vector2(cos(a), sin(a)) * r)
	line.append(Vector2(bend + r, c.y + s * 0.34))
	draw_polyline(line, color, width, true)
	var arm := s * 0.24
	var head := PackedVector2Array([
		tip + Vector2(1.0, -1.0).normalized() * arm, tip, tip + Vector2(1.0, 1.0).normalized() * arm
	])
	draw_polyline(head, color, width, true)


## Lápiz en diagonal, con la punta abajo a la izquierda.
func _pencil(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	var along := Vector2(1.0, -1.0).normalized()
	var side := Vector2(1.0, 1.0).normalized()
	var half := s * 0.12
	var tip := c - along * s * 0.56
	var from := c - along * s * 0.3
	var to := c + along * s * 0.5
	var body := PackedVector2Array([
		tip, from + side * half, to + side * half, to - side * half, from - side * half, tip,
	])
	draw_polyline(body, color, width, true)
	# La goma, atrás.
	var band := c + along * s * 0.3
	draw_line(band + side * half, band - side * half, color, width, true)


## Tilde.
func _check(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.11, 1.6)
	var line := PackedVector2Array([
		c + Vector2(-0.4, 0.02) * s, c + Vector2(-0.12, 0.3) * s, c + Vector2(0.42, -0.3) * s,
	])
	draw_polyline(line, color, width, true)


## Plano plegado en tres, con sus dos dobleces.
func _map(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	var outline := PackedVector2Array([
		c + Vector2(-0.44, -0.26) * s, c + Vector2(-0.15, -0.36) * s, c + Vector2(0.15, -0.26) * s,
		c + Vector2(0.44, -0.36) * s, c + Vector2(0.44, 0.26) * s, c + Vector2(0.15, 0.36) * s,
		c + Vector2(-0.15, 0.26) * s, c + Vector2(-0.44, 0.36) * s, c + Vector2(-0.44, -0.26) * s,
	])
	draw_polyline(outline, color, width, true)
	draw_line(c + Vector2(-0.15, -0.36) * s, c + Vector2(-0.15, 0.26) * s, color, width, true)
	draw_line(c + Vector2(0.15, -0.26) * s, c + Vector2(0.15, 0.36) * s, color, width, true)


## Bandera en su mástil, flameando.
func _flag(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	var x := c.x - s * 0.3
	draw_line(Vector2(x, c.y - s * 0.44), Vector2(x, c.y + s * 0.44), color, width, true)
	var cloth := PackedVector2Array()
	for k in 13:
		var t := k / 12.0
		cloth.append(Vector2(x + s * 0.72 * t, c.y - s * 0.4 + sin(t * TAU) * s * 0.05))
	for k in 13:
		var t := 1.0 - k / 12.0
		cloth.append(Vector2(x + s * 0.72 * t, c.y + s * 0.04 + sin(t * TAU) * s * 0.05))
	draw_polyline(cloth, color, width, true)


## Sol: un círculo con ocho rayos.
func _sun(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	draw_arc(c, s * 0.19, 0.0, TAU, 28, color, width, true)
	for k in 8:
		var dir := Vector2.RIGHT.rotated(TAU * k / 8.0)
		draw_line(c + dir * s * 0.31, c + dir * s * 0.45, color, width, true)


## Polígono relleno con el borde suavizado: una franja finita alrededor que se
## desvanece hacia afuera. No se superpone con el relleno, así el ícono puede ir
## medio transparente sin que se le marque el contorno.
func _fill(pts: PackedVector2Array) -> void:
	draw_colored_polygon(pts, color)
	var n := pts.size()
	# Sentido del polígono: para que la franja vaya hacia afuera.
	var area := 0.0
	for i in n:
		area += pts[i].cross(pts[(i + 1) % n])
	var out_side := 1.0 if area > 0.0 else -1.0
	# Un píxel de pantalla, más o menos (el menú se agranda con la ventana).
	var screen := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var feather := 1.0 / maxf(screen.get_scale().x, 0.01)
	var ring := PackedVector2Array()
	for i in n:
		var a := (pts[i] - pts[(i - 1 + n) % n]).normalized()
		var b := (pts[(i + 1) % n] - pts[i]).normalized()
		var normal := (Vector2(a.y, -a.x) + Vector2(b.y, -b.x)).normalized() * out_side
		ring.append(pts[i] + normal * feather)
	var clear := Color(color, 0.0)
	var colors := PackedColorArray([color, color, clear, clear])
	for i in n:
		var j := (i + 1) % n
		draw_polygon(PackedVector2Array([pts[i], pts[j], ring[j], ring[i]]), colors)


## Engranaje: ocho dientes alrededor y un agujero redondo al medio.
func _gear(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	var outer := s * 0.43
	var inner := s * 0.33
	var teeth := 8
	var pts := PackedVector2Array()
	for i in teeth:
		var a := TAU * i / teeth
		var step := TAU / teeth
		# Cada diente: sube, meseta arriba, baja, meseta abajo.
		for corner in [[-0.25, inner], [-0.14, outer], [0.14, outer], [0.25, inner], [0.5, inner]]:
			var ang: float = a + step * float(corner[0])
			pts.append(c + Vector2(cos(ang), sin(ang)) * float(corner[1]))
	pts.append(pts[0])
	draw_polyline(pts, color, width, true)
	draw_arc(c, s * 0.13, 0.0, TAU, 24, color, width, true)


## Casita: techo en punta, paredes y una puerta.
func _home(c: Vector2, s: float) -> void:
	var width := maxf(s * 0.075, 1.2)
	var roof := PackedVector2Array([
		c + Vector2(-0.46, 0.0) * s, c + Vector2(0.0, -0.42) * s, c + Vector2(0.46, 0.0) * s
	])
	draw_polyline(roof, color, width, true)
	var walls := PackedVector2Array([
		c + Vector2(-0.31, -0.12) * s, c + Vector2(-0.31, 0.4) * s,
		c + Vector2(-0.1, 0.4) * s, c + Vector2(-0.1, 0.14) * s,
		c + Vector2(0.1, 0.14) * s, c + Vector2(0.1, 0.4) * s,
		c + Vector2(0.31, 0.4) * s, c + Vector2(0.31, -0.12) * s,
	])
	draw_polyline(walls, color, width, true)


## El polígono `corners` con cada esquina cambiada por un arco de radio `r`.
static func _rounded(corners: Array, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := corners.size()
	for i in n:
		var p: Vector2 = corners[i]
		var a: Vector2 = (corners[(i - 1 + n) % n] - p).normalized()
		var b: Vector2 = (corners[(i + 1) % n] - p).normalized()
		var half := a.angle_to(b) * 0.5
		var dist := r / tan(absf(half))
		var center := p + (a + b).normalized() * (r / sin(absf(half)))
		var start := p + a * dist
		var end := p + b * dist
		var a0 := (start - center).angle()
		var a1 := (end - center).angle()
		var sweep := wrapf(a1 - a0, -PI, PI)
		for k in 7:
			var ang := a0 + sweep * k / 6.0
			out.append(center + Vector2(cos(ang), sin(ang)) * r)
	return out
