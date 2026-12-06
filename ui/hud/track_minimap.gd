class_name TrackMinimap
extends Control
## Minimapa de carrera que gira con vos: tu rumbo real queda para arriba (si
## vas derecho, la pista sale derecha hacia arriba) y vos sos una flecha
## amarilla quieta abajo al centro. La vista es plana (o con inclinación
## lineal): nada de perspectiva que curve las rectas.
##
## Por ahora hay 10 estilos minimalistas para probar en carrera: la J pasa al
## siguiente (ver STYLES). Se marcan los próximos controles (el que viene,
## fuerte; el que sigue, tenue), la meta a cuadros y los rivales como puntos
## de su color.
##
## El agua del minimapa sale de los colores del agua del juego (WaterPalette,
## leídos del material del agua): cambia sola con la hora, la tormenta o el
## río, y si se cambia la base del agua (ver water_colors).
##
## La pone la HUD arriba a la izquierda. Sin pista (el modo libre en mar
## abierto) no se ve.

enum Style { GLASS, RING, LOOSE, RADAR, ROAD, STRIP, MODEL, STRETCH, THREADS, DROP }
## Nombre de cada estilo (en el orden de Style): se muestra al cambiar con la J.
const STYLES: Array[String] = [
	"Vidrio", "Aro", "Suelta", "Radar", "Camino",
	"Tira", "Maqueta mini", "Tramo", "Dos hilos", "Gota",
]
## El estilo elegido (se recuerda entre carreras).
static var style: int = Style.GLASS
static var _switched_frame: int = -1

const INK := Color(0.05, 0.13, 0.2)
const SAND := Color(0.94, 0.86, 0.62)
## Tamaño máximo (px) que puede ocupar un estilo.
const MAX_SIZE := Vector2(220.0, 230.0)
const COMPACT := 2.0 / 3.0

## El agua del minimapa, a partir de los colores del agua del juego: lo
## lejano es el agua que levanta la tabla (spray_color, la más clara); lo
## cercano, el agua poco profunda (shallow_color) aclarada; el costado, un
## poco más oscuro.
const WATER_NEAR_GAIN := 1.8
const WATER_SIDE_GAIN := 1.2
## Cada cuánto se vuelven a leer los colores del agua (s): la tormenta los
## cambia de a poco.
const WATER_REFRESH := 0.5

## Qué tan rápido acompaña el giro (por segundo): alcanza al rumbo enseguida
## pero sin vibrar.
const TURN_SPEED := 6.0
## Grosor de la raya del próximo control (px) y cuánto se ve el que le sigue.
const GATE_WIDTH := 4.0
const GATE_AFTER_ALPHA := 0.45

## La HUD que lo tiene (de ahí salen el jugador y la partida).
var hud: Hud
## Vista chica (pantalla en 4).
var compact: bool = false
var _course: Course
## La pista (y los ramales), en metros del mundo (x, z). La primera es la
## vuelta principal, cerrada.
var _lines: Array[PackedVector2Array] = []
## Los dos bordes reales de la vuelta principal (a lo ancho de la pista).
var _edges: Array[PackedVector2Array] = []
var _finish := Vector2.ZERO
var _finish_dir := Vector2.RIGHT
var _half_width: float = 20.0
## Colores del minimapa (ver water_colors).
var _water: Dictionary = water_colors(WaterPalette.colors(WaterPalette.DAY))
var _water_t: float = 0.0
## Para qué estilo y tamaño está armado lo fijo del panel.
var _built_style: int = -1
var _built_compact: bool = false
var _px: float = 1.0
## Dónde quedás vos en el panel (px), metros→px, y el aplastado vertical
## (1 = vista plana; Maqueta mini usa menos, que es lineal y no deforma).
var _anchor := Vector2.ZERO
var _scale: float = 0.6
var _squash: float = 1.0
## El recorte del panel (vacío = sin recorte) y el desvanecido (radio 0 = no).
var _clip := PackedVector2Array()
var _fade_center := Vector2.ZERO
var _fade_radius: float = 0.0
## Cómo gira el mapa ahora (suavizado hacia el rumbo del jugador).
var _rot: float = 0.0
var _rot_ready: bool = false
var _cos_r: float = 1.0
var _sin_r: float = 0.0
var _me_pos := Vector2.ZERO
## Cajas del panel (Vidrio y Tira) ya armadas.
var _fill_box: StyleBoxFlat
var _edge_box: StyleBoxFlat
## Gota: la forma del panel.
var _blob := PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Los colores del minimapa para un agua (los colores de WaterPalette: el
## del día, un clima, el río...). Si cambia la base del agua, cambian solos.
static func water_colors(palette: Dictionary) -> Dictionary:
	var shallow: Color = palette.get("shallow_color", WaterPalette.BASE.shallow_color)
	var spray: Color = palette.get("spray_color", WaterPalette.BASE.spray_color)
	var foam: Color = palette.get("foam_color", WaterPalette.BASE.foam_color)
	var near := _gain(shallow, WATER_NEAR_GAIN)
	return {
		"far": spray,
		"near": near,
		"side": _gain(shallow, WATER_SIDE_GAIN),
		"lane": spray.lerp(near, 0.45),
		"foam": foam,
		"card": spray.lerp(foam, 0.55),
	}


static func _gain(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0), c.a)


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


func _process(delta: float) -> void:
	if _course == null or not is_instance_valid(_course):
		_course = GameSession.find_in_scene(self, &"course") as Course
		_lines.clear()
		_edges.clear()
		if _course == null or _course.track == null:
			visible = false
			return
		_read_course()
		_built_style = -1
	visible = not _lines.is_empty()
	if not visible:
		return
	_water_t -= delta
	if _water_t <= 0.0:
		_water_t = WATER_REFRESH
		_read_water()
	if _built_style != style or _built_compact != compact:
		_build()
	_update_rotation(delta)
	queue_redraw()


## Los colores del agua de ahora (del material del agua: la hora y la tormenta
## los cambian ahí).
func _read_water() -> void:
	var w := GameSession.find_in_scene(self, &"water") as Water
	var mat := w.shader_material() if w else null
	if mat == null:
		return
	var palette := {}
	for k in ["shallow_color", "spray_color", "foam_color"]:
		var v: Variant = mat.get_shader_parameter(k)
		if v is Color:
			palette[k] = v
	_water = water_colors(palette)


# ------------------------------------------------------------ datos del mapa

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
	# Los bordes reales, corridos a lo ancho (antes de cerrar la vuelta).
	for side in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		for i in main.size():
			var a := main[(i - 1 + main.size()) % main.size()]
			var b := main[(i + 1) % main.size()]
			var t := (b - a).normalized()
			edge.append(main[i] + Vector2(-t.y, t.x) * _half_width * side)
		edge.append(edge[0])
		_edges.append(edge)
	main.append(main[0])
	_lines.append(main)
	if track is PathTrack:
		for b in (track as PathTrack).branches:
			var line := PackedVector2Array()
			for i in range(0, b.points.size(), maxi(b.points.size() / 80, 1)):
				line.append(b.points[i])
			line.append(b.points[b.points.size() - 1])
			_lines.append(line)
	var f := track.position_at(0.0)
	var t := track.tangent_at(0.0)
	_finish = Vector2(f.x, f.z)
	_finish_dir = Vector2(t.x, t.z).normalized()


# ------------------------------------------------------------ giro y proyección

## Gira el mapa para que tu rumbo real quede para arriba (suave, sin vibrar).
func _update_rotation(delta: float) -> void:
	var me := _me()
	if me == null:
		return
	_me_pos = Vector2(me.global_position.x, me.global_position.z)
	# Hacia dónde mira el surfista (ver Rider: su frente es -sin/-cos).
	var fwd := Vector2(-sin(me.heading), -cos(me.heading))
	var target := -PI * 0.5 - fwd.angle()
	if not _rot_ready:
		_rot = target
		_rot_ready = true
	_rot = lerp_angle(_rot, target, minf(delta * TURN_SPEED, 1.0))
	_cos_r = cos(_rot)
	_sin_r = sin(_rot)


## Un punto del mundo en px del panel (girado; adelante tuyo es arriba).
func _pt(w: Vector2) -> Vector2:
	var d := w - _me_pos
	var l := Vector2(d.x * _cos_r - d.y * _sin_r, d.x * _sin_r + d.y * _cos_r)
	return _anchor + Vector2(l.x * _scale, l.y * _scale * _squash)


func _pts(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(line.size())
	for i in line.size():
		out[i] = _pt(line[i])
	return out


## Cuánto se ve algo a esa distancia del centro del desvanecido (1 = pleno).
func _fade(p: Vector2) -> float:
	if _fade_radius <= 0.0:
		return 1.0
	var d := p.distance_to(_fade_center)
	return clampf(1.0 - (d - _fade_radius * 0.55) / (_fade_radius * 0.45), 0.0, 1.0)


## Arma el panel del estilo: tamaño, dónde quedás vos, recorte y desvanecido.
func _build() -> void:
	_built_style = style
	_built_compact = compact
	_px = COMPACT if compact else 1.0
	_squash = 1.0
	_clip = PackedVector2Array()
	_fade_radius = 0.0
	_fill_box = null
	var size_px: Vector2
	match style:
		Style.GLASS:
			size_px = Vector2(190, 150)
			_anchor = Vector2(95, 104) * _px
			_scale = 0.60 * _px
			_clip = _round_rect_poly(Rect2(Vector2.ZERO, size_px * _px), 16.0 * _px)
			_make_boxes(16.0, Color(INK, 0.3), Color(1, 1, 1, 0.8))
		Style.RING:
			size_px = Vector2(180, 180)
			_anchor = Vector2(90, 112) * _px
			_scale = 0.58 * _px
			_clip = _circle_poly(Vector2(90, 90) * _px, 86.0 * _px)
		Style.LOOSE:
			size_px = Vector2(200, 196)
			_anchor = Vector2(100, 106) * _px
			_scale = 0.60 * _px
			_fade_center = Vector2(100, 90) * _px
			_fade_radius = 104.0 * _px
		Style.RADAR:
			size_px = Vector2(176, 176)
			_anchor = Vector2(88, 112) * _px
			_scale = 0.55 * _px
			_clip = _circle_poly(Vector2(88, 88) * _px, 84.0 * _px)
		Style.ROAD:
			size_px = Vector2(200, 196)
			_anchor = Vector2(100, 108) * _px
			_scale = 0.56 * _px
			_fade_center = Vector2(100, 92) * _px
			_fade_radius = 106.0 * _px
		Style.STRIP:
			size_px = Vector2(66, 210)
			_anchor = Vector2(33, 171) * _px
			_scale = 0.72 * _px
			_clip = _round_rect_poly(Rect2(Vector2.ZERO, size_px * _px), 14.0 * _px)
			_make_boxes(14.0, Color(INK, 0.3), Color(1, 1, 1, 0.8))
		Style.MODEL:
			size_px = Vector2(180, 138)
			_anchor = Vector2(90, 84) * _px
			_scale = 0.62 * _px
			_squash = 0.6
			_clip = _round_rect_poly(Rect2(Vector2.ZERO, Vector2(180, 128) * _px), 14.0 * _px)
		Style.STRETCH:
			size_px = Vector2(200, 196)
			_anchor = Vector2(100, 108) * _px
			_scale = 0.62 * _px
			_fade_center = Vector2(100, 92) * _px
			_fade_radius = 110.0 * _px
		Style.THREADS:
			size_px = Vector2(200, 196)
			_anchor = Vector2(100, 106) * _px
			_scale = 0.58 * _px
			_fade_center = Vector2(100, 90) * _px
			_fade_radius = 104.0 * _px
		Style.DROP:
			size_px = Vector2(196, 180)
			_anchor = Vector2(98, 110) * _px
			_scale = 0.56 * _px
			_blob = PackedVector2Array()
			for i in 48:
				var t := i / 48.0 * TAU
				var n := 1.0 + 0.045 * sin(t * 4.0) + 0.03 * cos(t * 7.0)
				_blob.append(Vector2(98, 86) * _px + Vector2(cos(t) * 96.0 * n, sin(t) * 82.0 * n) * _px)
			_clip = _blob
	custom_minimum_size = size_px * _px


func _make_boxes(radius: float, fill: Color, edge: Color) -> void:
	_fill_box = StyleBoxFlat.new()
	_fill_box.bg_color = fill
	_fill_box.set_corner_radius_all(int(radius * _px))
	_edge_box = StyleBoxFlat.new()
	_edge_box.bg_color = Color(0, 0, 0, 0)
	_edge_box.set_corner_radius_all(int(radius * _px))
	_edge_box.set_border_width_all(maxi(2, int(2.0 * _px)))
	_edge_box.border_color = edge


# ------------------------------------------------------------ dibujo

func _me() -> Rider:
	var me: Rider = hud.rider if hud else null
	return me if me and is_instance_valid(me) else null


func _draw() -> void:
	if _lines.is_empty() or _built_style < 0 or not _rot_ready:
		return
	match style:
		Style.GLASS, Style.STRIP:
			draw_style_box(_fill_box, Rect2(Vector2.ZERO, custom_minimum_size))
		Style.RING:
			draw_circle(_clip_center(), 86.0 * _px, Color(_water.far, 0.22), true, -1.0, true)
		Style.RADAR:
			var c := _clip_center()
			draw_circle(c, 84.0 * _px, Color(0.03, 0.09, 0.13, 0.62), true, -1.0, true)
			for rr in [0.45, 0.78]:
				draw_arc(c, 84.0 * rr * _px, 0.0, TAU, 48, Color(_water.far, 0.25), 1.0 * _px, true)
		Style.MODEL:
			draw_style_box(_model_bar_box(), Rect2(Vector2(0, 126) * _px, Vector2(180, 12) * _px))
			_draw_gradient_poly(_clip)
		Style.DROP:
			var low := PackedVector2Array()
			for p in _blob:
				low.append(p + Vector2(0, 5.0 * _px))
			draw_colored_polygon(low, Color(INK, 0.25))
			_draw_gradient_poly(_blob, 0.92)
	# La pista, los controles, la meta y los corredores.
	match style:
		Style.STRIP:
			_draw_stretch_lines(45.0, 260.0, 4.4, false)
		Style.STRETCH:
			_draw_stretch_lines(50.0, 230.0, 7.0, true)
		Style.ROAD:
			_draw_road()
		Style.THREADS:
			_draw_threads()
		Style.RADAR:
			_draw_radar_track()
		_:
			for line in _lines:
				_draw_ribbon(_pts(line), 8.0)
			_draw_finish()
	_draw_gates()
	_draw_racers()
	# Los bordes del panel, por encima.
	match style:
		Style.GLASS, Style.STRIP:
			draw_style_box(_edge_box, Rect2(Vector2.ZERO, custom_minimum_size))
		Style.RING:
			var c := _clip_center()
			draw_arc(c, 86.0 * _px, 0.0, TAU, 64, Color(INK, 0.5), 4.0 * _px, true)
			draw_arc(c, 86.0 * _px, 0.0, TAU, 64, Color.WHITE, 2.0 * _px, true)
		Style.RADAR:
			draw_arc(_clip_center(), 84.0 * _px, 0.0, TAU, 64, Color(_water.far, 0.7), 1.6 * _px, true)
		Style.MODEL:
			var edge := _clip.duplicate()
			edge.append(edge[0])
			draw_polyline(edge, INK, 2.6 * _px, true)
		Style.DROP:
			var edge := _blob.duplicate()
			edge.append(edge[0])
			draw_polyline(edge, SAND, 3.4 * _px, true)
			draw_polyline(edge, Color(INK, 0.5), 1.6 * _px, true)


func _clip_center() -> Vector2:
	return custom_minimum_size * 0.5


func _model_bar_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = _water.near
	sb.set_corner_radius_all(int(4.0 * _px))
	sb.set_border_width_all(maxi(2, int(2.0 * _px)))
	sb.border_color = INK
	return sb


## Un polígono relleno con el agua de lejos arriba y la de cerca abajo.
func _draw_gradient_poly(poly: PackedVector2Array, alpha: float = 1.0) -> void:
	var lo := INF
	var hi := -INF
	for p in poly:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var cols := PackedColorArray()
	for p in poly:
		cols.append(Color((_water.far as Color).lerp(_water.near, (p.y - lo) / maxf(hi - lo, 1.0)), alpha))
	draw_polygon(poly, cols)


## La cinta de la pista: oscura abajo, el carril de agua y la espuma al medio.
## Con recorte se corta en el panel; con desvanecido se apaga en los bordes.
func _draw_ribbon(pts: PackedVector2Array, wide: float, lane: Color = Color(0, 0, 0, 0)) -> void:
	if lane.a == 0.0:
		lane = _water.lane
	for piece in _clipped(pts):
		_draw_faded(piece, Color(INK, 0.4), (wide + 4.0) * _px)
		_draw_faded(piece, lane, wide * _px)
		_draw_faded(piece, _water.foam, 2.2 * _px)


## Los pedazos de una línea que entran en el panel.
func _clipped(pts: PackedVector2Array) -> Array[PackedVector2Array]:
	if _clip.is_empty():
		return [pts]
	var out: Array[PackedVector2Array] = []
	for piece in Geometry2D.intersect_polyline_with_polygon(pts, _clip):
		if piece.size() >= 2:
			out.append(piece)
	return out


## Una línea con el desvanecido del estilo (si no hay, pareja).
func _draw_faded(pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	if _fade_radius <= 0.0:
		draw_polyline(pts, color, width, true)
		return
	var cols := PackedColorArray()
	var any := false
	for p in pts:
		var a := _fade(p)
		any = any or a > 0.01
		cols.append(Color(color, color.a * a))
	if any:
		draw_polyline_colors(pts, cols, width, true)


## Tira y Tramo: solo tu pedazo de pista (atrás y adelante tuyo, en metros).
func _draw_stretch_lines(back: float, ahead: float, wide: float, fade_ends: bool) -> void:
	var me := _me()
	if me == null:
		return
	var track := _course.track
	var a0 := track.angle_of(me.global_position)
	var pts := PackedVector2Array()
	var m := -back
	while m <= ahead:
		var q := track.position_at(a0 + m / maxf(track.length(), 1.0) * TAU)
		pts.append(_pt(Vector2(q.x, q.z)))
		m += 6.0
	var pieces := _clipped(pts)
	for piece in pieces:
		_draw_stretch_piece(piece, Color(INK, 0.4), (wide + 4.5) * _px, fade_ends)
	for piece in pieces:
		_draw_stretch_piece(piece, _water.foam if fade_ends else Color.WHITE, wide * _px, fade_ends)


## Un pedazo del tramo; con fade_ends se apaga hacia las puntas.
func _draw_stretch_piece(pts: PackedVector2Array, color: Color, width: float, fade_ends: bool) -> void:
	if pts.size() < 2:
		return
	if not fade_ends:
		draw_polyline(pts, color, width, true)
		return
	var cols := PackedColorArray()
	for i in pts.size():
		var t := i / float(pts.size() - 1)
		var a := clampf(minf(t, 1.0 - t) / 0.18, 0.0, 1.0)
		cols.append(Color(color, color.a * a * _fade(pts[i])))
	draw_polyline_colors(pts, cols, width, true)


## Camino: la pista con su ancho real y las corcheras punteadas en los bordes.
func _draw_road() -> void:
	var road := _half_width * 2.0 * _scale
	for line in _lines:
		var pts := _pts(line)
		_draw_faded(pts, Color(INK, 0.35), road + 4.0 * _px)
		_draw_faded(pts, Color(_water.lane, 0.9), road)
	for edge in _edges:
		_draw_dashes(_pts(edge), Color(1, 1, 1, 0.95), 2.0 * _px, 5.0 * _px, 6.0 * _px)
	_draw_finish()


## Dos hilos: los dos bordes reales de la pista, finitos y sin relleno.
func _draw_threads() -> void:
	for edge in _edges:
		var pts := _pts(edge)
		_draw_faded(pts, Color(INK, 0.45), 4.6 * _px)
		_draw_faded(pts, Color.WHITE, 2.2 * _px)
	for i in range(1, _lines.size()):
		_draw_faded(_pts(_lines[i]), Color(1, 1, 1, 0.8), 2.0 * _px)
	_draw_finish()


## Radar: la pista brillante con un halo, sobre el disco oscuro.
func _draw_radar_track() -> void:
	var glow := _gain(_water.far, 1.15)
	for line in _lines:
		for piece in _clipped(_pts(line)):
			draw_polyline(piece, Color(glow, 0.18), 9.0 * _px, true)
			draw_polyline(piece, Color(glow, 0.32), 5.0 * _px, true)
			draw_polyline(piece, _gain(_water.foam, 1.05), 2.6 * _px, true)
	_draw_finish()


## Rayitas a lo largo de una línea, con el desvanecido del estilo.
func _draw_dashes(pts: PackedVector2Array, color: Color, width: float, dash: float, gap: float) -> void:
	var acc := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		var start := 0.0
		while start < seg:
			var phase := fmod(acc + start, dash + gap)
			var run := minf((dash - phase) if phase < dash else (dash + gap - phase), seg - start)
			if phase < dash:
				var p0 := a.lerp(b, start / seg)
				var p1 := a.lerp(b, (start + run) / seg)
				var al := _fade((p0 + p1) * 0.5)
				if al > 0.03 and (_clip.is_empty() or Geometry2D.is_point_in_polygon(p0, _clip)):
					draw_line(p0, p1, Color(color, color.a * al), width, true)
			start += maxf(run, 0.01)
		acc += seg


## La meta: una franja a cuadros que cruza la pista.
func _draw_finish() -> void:
	var across := Vector2(-_finish_dir.y, _finish_dir.x) * _half_width
	var a := _pt(_finish - across)
	var b := _pt(_finish + across)
	var mid := (a + b) * 0.5
	if _fade(mid) < 0.4 or (not _clip.is_empty() and not Geometry2D.is_point_in_polygon(mid, _clip)):
		return
	var length := a.distance_to(b)
	var cw := length / 4.0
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
		var seg := PackedVector2Array([_pt(c - across), _pt(c + across)])
		var alpha := (1.0 if i == 0 else GATE_AFTER_ALPHA) * _fade((seg[0] + seg[1]) * 0.5)
		if alpha < 0.03:
			continue
		var w := GATE_WIDTH * _px * (1.0 if i == 0 else 0.7)
		for piece in _clipped(seg):
			draw_polyline(piece, Color(INK, 0.55 * alpha), w + 2.4 * _px, true)
			draw_polyline(piece, Color(gate.color(), alpha), w, true)


## Los corredores: vos sos la flecha (en Maqueta mini, el alfiler grande);
## los demás, puntos de su color.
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
		var alpha := _fade(p)
		var inside := _clip.is_empty() or Geometry2D.is_point_in_polygon(p, _clip)
		if style == Style.RING and not inside:
			# Afuera de la lente: un puntito en el borde, hacia donde está.
			var c := _clip_center()
			var d := p - c
			if d.length() > 1.0:
				var rim := c + d.normalized() * (86.0 - 7.0) * _px
				draw_circle(rim, 3.4 * _px, Color(col, 0.8), true, -1.0, true)
				draw_arc(rim, 3.4 * _px, 0.0, TAU, 16, Color(INK, 0.8), 1.6 * _px, true)
			continue
		if not inside or alpha < 0.05:
			continue
		if style == Style.MODEL:
			draw_line(p, p + Vector2(0, -11.0 * _px), INK, 2.4 * _px, true)
			draw_circle(p + Vector2(0, -13.0 * _px), 4.4 * _px, Color(col, alpha), true, -1.0, true)
			draw_arc(p + Vector2(0, -13.0 * _px), 4.4 * _px, 0.0, TAU, 20, Color(INK, alpha), 2.0 * _px, true)
		elif style == Style.RADAR:
			draw_circle(p, 5.5 * _px, Color(col, 0.4 * alpha), true, -1.0, true)
			draw_circle(p, 3.2 * _px, Color(col, alpha), true, -1.0, true)
		else:
			draw_circle(p, 4.6 * _px, Color(col, alpha), true, -1.0, true)
			draw_arc(p, 4.6 * _px, 0.0, TAU, 20, Color(INK, alpha), 2.0 * _px, true)
	if style == Style.MODEL:
		draw_line(_anchor, _anchor + Vector2(0, -15.0 * _px), INK, 2.6 * _px, true)
		draw_circle(_anchor + Vector2(0, -17.0 * _px), 6.0 * _px, RaceReplay.ME, true, -1.0, true)
		draw_arc(_anchor + Vector2(0, -17.0 * _px), 6.0 * _px, 0.0, TAU, 24, INK, 2.2 * _px, true)
	else:
		_draw_chevron()


## La flecha amarilla: vos, siempre quieta y apuntando para arriba.
func _draw_chevron() -> void:
	var sc := _px * (0.85 if style == Style.STRIP else 1.0)
	var shape := PackedVector2Array()
	for v in [Vector2(0, -10), Vector2(8, 8), Vector2(0, 3.5), Vector2(-8, 8)]:
		shape.append(_anchor + v * sc)
	draw_colored_polygon(shape, RaceReplay.ME)
	var edge := shape.duplicate()
	edge.append(edge[0])
	draw_polyline(edge, INK, 2.6 * sc, true)


# ------------------------------------------------------------ formas

func _circle_poly(c: Vector2, r: float, n: int = 48) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


func _round_rect_poly(rect: Rect2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var centers := [
		rect.position + Vector2(r, r), Vector2(rect.end.x - r, rect.position.y + r),
		rect.end - Vector2(r, r), Vector2(rect.position.x + r, rect.end.y - r),
	]
	for k in 4:
		var start := PI + k * PI * 0.5
		for i in 7:
			out.append((centers[k] as Vector2) + Vector2(cos(start + i / 6.0 * PI * 0.5), sin(start + i / 6.0 * PI * 0.5)) * r)
	return out
