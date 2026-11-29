class_name MenuIcon
extends Control
## Ícono de línea fina para el menú de pausa, dibujado con trazos: se ve
## nítido en cualquier tamaño y no depende de la letra (que no tiene flechas ni
## triángulos).
##   WAVE: el logo (dos olas), PLAY: seguir, RESTART: reiniciar (flecha que da
##   la vuelta), BACK: volver (flecha que dobla hacia la izquierda).

enum Kind { WAVE, PLAY, RESTART, BACK }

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
		Kind.WAVE:
			_waves()
		Kind.PLAY:
			_play(c, s)
		Kind.RESTART:
			_restart(c, s)
		Kind.BACK:
			_back(c, s)


## Dos olas una arriba de la otra: trazos de pincel, finos en las puntas y
## gruesos en el medio.
func _waves() -> void:
	var w := size.x
	var h := size.y
	for i in 2:
		var y := h * (0.3 + 0.42 * i)
		var x0 := w * (0.04 if i == 0 else 0.12)
		var x1 := w * (0.88 if i == 0 else 0.96)
		_stroke(x0, x1, y, h * 0.12, h * 0.24)


## Trazo de una ola (una subida y una bajada) entre `x0` y `x1`, de grosor
## `thick` en el medio.
func _stroke(x0: float, x1: float, y: float, amp: float, thick: float) -> void:
	var n := 28
	var center := PackedVector2Array()
	for k in n + 1:
		var t := float(k) / n
		center.append(Vector2(lerpf(x0, x1, t), y - sin(t * TAU) * amp))
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for k in n + 1:
		var t := float(k) / n
		var along := center[mini(k + 1, n)] - center[maxi(k - 1, 0)]
		var normal := Vector2(-along.y, along.x).normalized()
		var half := thick * 0.5 * (0.25 + 0.75 * pow(sin(PI * t), 0.7))
		top.append(center[k] + normal * half)
		bottom.append(center[k] - normal * half)
	bottom.reverse()
	_fill(top + bottom)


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
