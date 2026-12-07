class_name TrackMinimap
extends Control
## Minimapa de hilos: la pista entera, siempre a la vista y quieta (ni se
## mueve ni gira). Los hilos son los bordes reales de la pista y sus ramales
## (la unión de todos, con su ancho de verdad: las bocas quedan abiertas).
## Vos sos una flecha amarilla que gira marcando para dónde
## vas; los rivales, puntos de su color. Se marcan los próximos controles (el
## que viene, fuerte; el que sigue, tenue) y la meta a cuadros.
##
## Por ahora hay 3 estilos para probar en carrera: la J pasa al siguiente
## (ver STYLES).
##
## La pone la HUD arriba a la izquierda. Sin pista (el modo libre en mar
## abierto) no se ve.

enum Style { THREADS, SINGLE, RELIEF }
## Nombre de cada estilo (en el orden de Style): se muestra al cambiar con la J.
const STYLES: Array[String] = ["Hilos", "Un hilo", "Relieve"]
## El estilo elegido (se recuerda entre carreras).
static var style: int = Style.THREADS
static var _switched_frame: int = -1

const INK := Color(0.05, 0.13, 0.2)
## Tamaño máximo (px) del mapa, y el margen para que los trazos no se corten.
const MAX_SIZE := Vector2(206.0, 166.0)
const PAD := 4.0
const COMPACT := 2.0 / 3.0
## Grosor de la raya del próximo control (px) y cuánto se ve el que le sigue.
const GATE_WIDTH := 3.2
const GATE_AFTER_ALPHA := 0.45

## La HUD que lo tiene (de ahí salen el jugador y la partida).
var hud: Hud
## Vista chica (pantalla en 4).
var compact: bool = false
var _course: Course
var _half_width: float = 20.0
## Las líneas del medio (la vuelta primero, después los ramales) y los hilos:
## los bordes de la unión de la vuelta con los ramales, en metros del mundo
## (x, z). Como es la unión, donde un ramal desemboca en la pista la boca
## queda abierta (ningún borde la cruza).
var _centers: Array[PackedVector2Array] = []
var _edges: Array[PackedVector2Array] = []
var _finish := Vector2.ZERO
var _finish_dir := Vector2.RIGHT
## La proyección fija: metros del mundo → px del control.
var _map_scale: float = 1.0
var _map_off := Vector2.ZERO
## Las líneas ya proyectadas (no cambian durante la carrera).
var _centers_px: Array[PackedVector2Array] = []
var _edges_px: Array[PackedVector2Array] = []
## Para qué estilo y tamaño está armado.
var _built_style: int = -1
var _built_compact: bool = false
var _px: float = 1.0
## Tu flecha: dónde está y hacia dónde apunta (en _process, para los tests).
var _me_px := Vector2.ZERO
var _me_ang: float = 0.0
var _me_ready: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Pasa al estilo siguiente (la J). Con varias pantallas, cada minimapa recibe
## la tecla: se cambia una sola vez por cuadro.
static func next_style() -> void:
	if Engine.get_process_frames() == _switched_frame:
		return
	_switched_frame = Engine.get_process_frames()
	style = (style + 1) % STYLES.size()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_J or not visible:
		return
	next_style()
	if hud:
		hud.show_message("Minimapa %d/%d: %s" % [style + 1, STYLES.size(), STYLES[style]], Color.WHITE)


func _process(_delta: float) -> void:
	if _course == null or not is_instance_valid(_course):
		_course = GameSession.find_in_scene(self, &"course") as Course
		_centers.clear()
		_edges.clear()
		if _course == null or _course.track == null:
			visible = false
			return
		_read_course()
		_built_style = -1
	visible = not _centers.is_empty()
	if not visible:
		return
	if _built_style != style or _built_compact != compact:
		_build()
	var me := _me()
	if me:
		_me_px = _pt(Vector2(me.global_position.x, me.global_position.z))
		# Hacia dónde mira el surfista (ver Rider: su frente es -sin/-cos).
		_me_ang = Vector2(-sin(me.heading), -cos(me.heading)).angle() + PI * 0.5
		_me_ready = true
	queue_redraw()


# ------------------------------------------------------------ datos del mapa

## Lee la pista: la línea del medio de la vuelta (cerrada) y de cada ramal, y
## sus bordes corridos a lo ancho.
func _read_course() -> void:
	var track := _course.track
	_half_width = _course.half_width
	var main := PackedVector2Array()
	if track is PathTrack:
		var src := (track as PathTrack).points
		var step := maxi(src.size() / 240, 1)
		for i in range(0, src.size(), step):
			main.append(src[i])
	else:
		for i in 96:
			var q := track.position_at(-PI + TAU * i / 96.0)
			main.append(Vector2(q.x, q.z))
	if main.size() < 3:
		return
	var branches: Array[PackedVector2Array] = []
	if track is PathTrack:
		for b in (track as PathTrack).branches:
			var line := PackedVector2Array()
			for i in range(0, b.points.size(), maxi(b.points.size() / 80, 1)):
				line.append(b.points[i])
			line.append(b.points[b.points.size() - 1])
			branches.append(line)
	_edges = _road_outline(main, branches)
	var closed := main.duplicate()
	closed.append(closed[0])
	_centers.append(closed)
	_centers.append_array(branches)
	var f := track.position_at(0.0)
	var t := track.tangent_at(0.0)
	_finish = Vector2(f.x, f.z)
	_finish_dir = Vector2(t.x, t.z).normalized()


## Los hilos: engrosa la vuelta y cada ramal a su ancho real y une todo en
## una sola región; devuelve sus bordes (cerrados). Así los ramales también
## tienen dos hilos, y en las bocas el hilo se abre en vez de cruzarlas.
func _road_outline(main: PackedVector2Array, branches: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var outers: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []
	for poly in Geometry2D.offset_polyline(main, _half_width, Geometry2D.JOIN_ROUND, Geometry2D.END_JOINED):
		var p := poly
		if Geometry2D.is_polygon_clockwise(p):
			p.reverse()
			holes.append(p)
		else:
			outers.append(p)
	for b in branches:
		for stroke in Geometry2D.offset_polyline(b, _half_width, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
			if not Geometry2D.is_polygon_clockwise(stroke):
				_union_into(outers, holes, stroke)
	var out: Array[PackedVector2Array] = []
	for poly in outers + holes:
		if poly.size() < 3:
			continue
		var ring: PackedVector2Array = poly.duplicate()
		ring.append(ring[0])
		out.append(ring)
	return out


## Suma el trazo de un ramal a la región (bordes de afuera y agujeros, todos
## en sentido antihorario): junta los de afuera que toca y recorta los
## agujeros, para que adentro de la unión no quede ninguna raya.
func _union_into(outers: Array[PackedVector2Array], holes: Array[PackedVector2Array], stroke: PackedVector2Array) -> void:
	var work := stroke
	while true:
		var hit := -1
		for i in outers.size():
			if not Geometry2D.intersect_polygons(outers[i], work).is_empty():
				hit = i
				break
		if hit < 0:
			break
		var merged := Geometry2D.merge_polygons(outers[hit], work)
		outers.remove_at(hit)
		work = PackedVector2Array()
		for poly in merged:
			var p := poly
			if Geometry2D.is_polygon_clockwise(p):
				p.reverse()
				holes.append(p)
			elif work.is_empty():
				work = p
			else:
				outers.append(p)
	if work.size() >= 3:
		outers.append(work)
	var cut: Array[PackedVector2Array] = []
	for hole in holes:
		for piece in Geometry2D.clip_polygons(hole, stroke):
			if piece.size() >= 3 and not Geometry2D.is_polygon_clockwise(piece):
				cut.append(piece)
	holes.assign(cut)


# ------------------------------------------------------------ proyección fija

func _pt(w: Vector2) -> Vector2:
	return _map_off + w * _map_scale


## Arma la proyección: el mapa entero (bordes incluidos) metido en MAX_SIZE,
## quieto, y las líneas ya pasadas a px.
func _build() -> void:
	_built_style = style
	_built_compact = compact
	_px = COMPACT if compact else 1.0
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for line in _edges + _centers:
		for p in line:
			lo = lo.min(p)
			hi = hi.max(p)
	var span := (hi - lo).max(Vector2.ONE)
	var box := (MAX_SIZE - Vector2.ONE * PAD * 2.0) * _px
	_map_scale = minf(box.x / span.x, box.y / span.y)
	_map_off = Vector2.ONE * PAD * _px - lo * _map_scale
	custom_minimum_size = span * _map_scale + Vector2.ONE * PAD * _px * 2.0
	_centers_px.clear()
	_edges_px.clear()
	for line in _centers:
		_centers_px.append(_project(line))
	for edge in _edges:
		_edges_px.append(_project(edge))


func _project(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(line.size())
	for i in line.size():
		out[i] = _pt(line[i])
	return out


# ------------------------------------------------------------ dibujo

func _me() -> Rider:
	var me: Rider = hud.rider if hud else null
	return me if me and is_instance_valid(me) else null


func _draw() -> void:
	if _centers.is_empty() or _built_style < 0:
		return
	match style:
		Style.SINGLE:
			# Una sola línea fina por el medio: lo mínimo posible.
			for line in _centers_px:
				draw_polyline(line, Color(INK, 0.45), 4.6 * _px, true)
			for line in _centers_px:
				draw_polyline(line, Color.WHITE, 2.4 * _px, true)
		Style.RELIEF:
			# El borde oscuro apenas corrido para abajo: hilos en relieve.
			for edge in _edges_px:
				var low := PackedVector2Array()
				for p in edge:
					low.append(p + Vector2(0, 2.4) * _px)
				draw_polyline(low, Color(INK, 0.55), 3.6 * _px, true)
			for edge in _edges_px:
				draw_polyline(edge, Color.WHITE, 2.6 * _px, true)
		_:
			# Hilos: los dos bordes finitos, con su sombrita oscura.
			for edge in _edges_px:
				draw_polyline(edge, Color(INK, 0.45), 4.4 * _px, true)
			for edge in _edges_px:
				draw_polyline(edge, Color.WHITE, 2.2 * _px, true)
	_draw_finish()
	_draw_gates()
	_draw_racers()


## La meta: una franja a cuadros que cruza la pista.
func _draw_finish() -> void:
	var across := Vector2(-_finish_dir.y, _finish_dir.x) * _half_width
	var a := _pt(_finish - across)
	var b := _pt(_finish + across)
	var cw := a.distance_to(b) / 4.0
	draw_set_transform(a, (b - a).angle())
	for i in 4:
		for j in 2:
			draw_rect(Rect2(Vector2(i * cw, -cw + j * cw), Vector2(cw, cw)), Color.WHITE if (i + j) % 2 else Color(0.07, 0.07, 0.07))
	draw_set_transform(Vector2.ZERO)


## Los próximos controles: el que viene, fuerte; el que le sigue, tenue.
func _draw_gates() -> void:
	var race := hud.session as RaceManager if hud else null
	var me := _me()
	if race == null or me == null:
		return
	var gates := race.upcoming_checkpoints(me, 2)
	for i in range(gates.size() - 1, -1, -1):
		var gate := gates[i]
		var c := gate.gate_center()
		var across := Vector2(gate.gate_direction().y, -gate.gate_direction().x) * _half_width
		var a := _pt(c - across)
		var b := _pt(c + across)
		var alpha := 1.0 if i == 0 else GATE_AFTER_ALPHA
		var w := GATE_WIDTH * _px * (1.0 if i == 0 else 0.75)
		draw_line(a, b, Color(INK, 0.5 * alpha), w + 2.0 * _px, true)
		draw_line(a, b, Color(gate.color(), alpha), w, true)


## Los corredores: vos sos la flecha amarilla que gira con tu rumbo; los
## demás, puntos de su color.
func _draw_racers() -> void:
	var session := hud.session if hud else null
	var me := _me()
	if session == null or me == null:
		return
	for i in session.racers.size():
		var r: Rider = session.racers[i]
		if not is_instance_valid(r) or r == me:
			continue
		var p := _pt(Vector2(r.global_position.x, r.global_position.z))
		var col: Color = RaceReplay.COLORS[i % RaceReplay.COLORS.size()]
		draw_circle(p, 4.4 * _px, col, true, -1.0, true)
		draw_arc(p, 4.4 * _px, 0.0, TAU, 20, INK, 2.0 * _px, true)
	if not _me_ready:
		return
	var shape := PackedVector2Array()
	for v in [Vector2(0, -9), Vector2(7, 7), Vector2(0, 3), Vector2(-7, 7)]:
		shape.append(_me_px + (v * _px).rotated(_me_ang))
	draw_colored_polygon(shape, RaceReplay.ME)
	var edge := shape.duplicate()
	edge.append(edge[0])
	draw_polyline(edge, INK, 2.4 * _px, true)
