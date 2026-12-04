class_name TrackMinimap
extends Control
## Minimapa de la pista como una maqueta: el mapa visto inclinado, con un
## alfiler por corredor (el de este jugador, amarillo y más alto). Por ahora
## hay 10 estilos de maqueta para probar en carrera: la J pasa al siguiente
## (ver STYLES). Se ven solo las islas que están al lado de la pista (las
## lejanas son decoración del fondo). Con puntos de control, el próximo de
## este jugador va marcado grande (una raya que cruza la pista, del color de
## su luz) y el que le sigue, más tenue.
##
## El agua de la maqueta sale de los colores del agua del juego (WaterPalette,
## leídos del material del agua): cambia sola con la hora, la tormenta o el
## río, y si se cambia la base del agua (ver water_colors).
##
## La pone la HUD arriba a la izquierda. Sin pista (el modo libre en mar
## abierto) no se ve.

enum Style { CLASSIC, DIAMOND, PLATE, TRACK_ONLY, TANK, CORK, FLAGS, BOARDS, FOLLOW, ISLAND }
## Nombre de cada estilo (en el orden de Style): se muestra al cambiar con la J.
const STYLES: Array[String] = [
	"Clásica", "Rombo", "Plato redondo", "Solo la pista", "Pecera",
	"Corcho y chinches", "Banderitas con el puesto", "Tablas clavadas", "Gira con vos", "Isla flotante",
]
## El estilo elegido (se recuerda entre carreras).
static var style: int = Style.CLASSIC
static var _switched_frame: int = -1

const INK := Color(0.05, 0.13, 0.2)
const SAND := Color(0.94, 0.86, 0.62)
const SAND_SIDE := Color(0.7, 0.58, 0.3)
const STEEL := Color(0.84, 0.88, 0.9)
const CORK := Color(0.78, 0.61, 0.38)
const CORK_SIDE := Color(0.56, 0.39, 0.19)
const ROCK := Color(0.54, 0.42, 0.27)
const ROCK_LINE := Color(0.42, 0.31, 0.19)
const BUOY_RED := Color(1.0, 0.32, 0.3)
const SHADOW := Color(0.0, 0.0, 0.0, 0.25)

## El agua de la maqueta, a partir de los colores del agua del juego: lo
## lejano es el agua que levanta la tabla (spray_color, la más clara); lo
## cercano, el agua poco profunda (shallow_color) aclarada; el costado, un
## poco más oscuro.
const WATER_NEAR_GAIN := 1.8
const WATER_SIDE_GAIN := 1.2
## Cada cuánto se vuelven a leer los colores del agua (s): la tormenta los
## cambia de a poco.
const WATER_REFRESH := 0.5

## Puntos de control: largo (m del mapa: el ancho de la pista) y grosor (px)
## de la raya del próximo, y cuánto se ve el que le sigue.
const GATE_WIDTH := 5.0
const GATE_AFTER_ALPHA := 0.45
## Islas: se dibujan las que pasan a menos de esto (m) del borde de la pista.
const LAND_NEAR := 25.0
## Margen del mapa alrededor de la pista (m).
const MARGIN := 34.0
## Lugar arriba de la maqueta para los alfileres de atrás (px).
const TOP := 28.0
## Tamaño (px) que puede ocupar: normal y en la pantalla en 4 (compact).
const MAX_SIZE := Vector2(270.0, 230.0)
const COMPACT := 2.0 / 3.0
## Gira con vos: cuánto se ve alrededor (m: a los costados, adelante y atrás) y
## cuánto más adelante se mira para girar la maqueta.
const FOLLOW_SIDE := 150.0
const FOLLOW_AHEAD := 240.0
const FOLLOW_BEHIND := 60.0
const FOLLOW_LOOK := 100.0

## La HUD que lo tiene (de ahí salen el jugador y la partida).
var hud: Hud
## Vista chica (pantalla en 4).
var compact: bool = false
var _course: Course
## La pista (y los ramales), en metros del mapa (x, z).
var _lines: Array[PackedVector2Array] = []
## Las islas cerca de la pista: [figura (m), es agujero (agua adentro de una tierra)].
var _lands: Array = []
## El rectángulo del mapa (la pista con un margen), en metros.
var _world := Rect2()
var _finish := Vector2.ZERO
var _finish_dir := Vector2.RIGHT
var _half_width: float = 20.0
## Colores del agua de la maqueta (ver water_colors).
var _water: Dictionary = water_colors(WaterPalette.colors(WaterPalette.DAY))
var _water_t: float = 0.0
## Para qué estilo y tamaño está armado lo que sigue.
var _built_style: int = -1
var _built_compact: bool = false
var _px: float = 1.0
## Proyección: "trap" (trapecio con perspectiva), "iso" (rombo) o "disc" (plato).
var _kind: String = "trap"
var _p := {}
## Lo que no se mueve, ya proyectado: la base, las islas, la pista.
var _plate := PackedVector2Array()
var _plate_lands: Array = []
var _plate_lines: Array[PackedVector2Array] = []
var _deco := {}
## De dónde a dónde (y, px) va el agua de lejos a cerca.
var _water_top: float = 0.0
var _water_depth: float = 1.0
## Gira con vos: hacia dónde mira la maqueta (suavizado).
var _follow_rot: float = 0.0
var _follow_ready: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Los colores de la maqueta para un agua (los colores de WaterPalette: el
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
	var cols := water_colors(palette)
	if cols != _water:
		_water = cols
		_built_style = -1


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
	main.append(main[0])
	_lines.append(main)
	if track is PathTrack:
		for b in (track as PathTrack).branches:
			var line := PackedVector2Array()
			for i in range(0, b.points.size(), maxi(b.points.size() / 80, 1)):
				line.append(b.points[i])
			line.append(b.points[b.points.size() - 1])
			_lines.append(line)
	var lo := main[0]
	var hi := main[0]
	for line in _lines:
		for p in line:
			lo = lo.min(p)
			hi = hi.max(p)
	_world = Rect2(lo - Vector2.ONE * MARGIN, hi - lo + Vector2.ONE * MARGIN * 2.0)
	var f := track.position_at(0.0)
	var t := track.tangent_at(0.0)
	_finish = Vector2(f.x, f.z)
	_finish_dir = Vector2(t.x, t.z).normalized()
	_read_lands()


## Las islas que están al lado de la pista (una tierra con agujeros trae sus
## bordes; los agujeros, que son agua, se pintan de agua encima).
func _read_lands() -> void:
	_lands.clear()
	var reach := _half_width + LAND_NEAR
	for g in _course.registered("ground"):
		var loops: Array = g.outlines() if g.has_method("outlines") else [g.outline()]
		var simple: Array[PackedVector2Array] = []
		var near := false
		for o in loops:
			var src := o as PackedVector2Array
			if src.size() < 3:
				continue
			var q := PackedVector2Array()
			for i in range(0, src.size(), maxi(src.size() / 96, 1)):
				q.append(src[i])
			simple.append(q)
			if not near:
				for p in q:
					if absf(_course.track.lateral_of(Vector3(p.x, 0.0, p.y))) <= reach:
						near = true
						break
		if not near:
			continue
		for i in simple.size():
			var depth := 0
			for j in simple.size():
				if i != j and Geometry2D.is_point_in_polygon(simple[i][0], simple[j]):
					depth += 1
			_lands.append([simple[i], depth % 2 == 1, depth])
	_lands.sort_custom(func(a: Array, b: Array) -> bool: return int(a[2]) < int(b[2]))


# ------------------------------------------------------------ proyección

## De metros del mapa a (u, v) de 0 a 1 en el rectángulo del mapa.
func _uv(p: Vector2) -> Vector2:
	return (p - _world.position) / _world.size


## Un punto del mapa en la pantalla: Vector3(x, y, qué tan cerca: 0 lejos, 1 cerca).
func _project(p: Vector2) -> Vector3:
	if style == Style.FOLLOW:
		return _trap(_follow_uv(p))
	match _kind:
		"iso":
			var a: float = (p.x - _world.position.x)
			var b: float = (p.y - _world.position.y)
			var s: float = _p.s
			return Vector3(_p.ox + (a - b + _world.size.y) * s * 0.866, _p.oy + (a + b) * s * 0.5,
				(a + b) / (_world.size.x + _world.size.y))
		"disc":
			var d: Vector2 = (p - _p.center) / _p.rad
			var near := (d.y + 1.0) * 0.5
			return Vector3(_p.cx + d.x * _p.rx * (0.9 + 0.1 * near), _p.cy + d.y * _p.ry, near)
	return _trap(_uv(p))


## (u, v) al trapecio: lo lejano (v = 0) arriba y más angosto.
func _trap(uv: Vector2) -> Vector3:
	var k: float = _p.k
	var vv := uv.y * (1.0 + k) / (1.0 + k * uv.y)
	var l: float = lerpf(_p.l0, _p.l1, vv)
	var r: float = lerpf(_p.r0, _p.r1, vv)
	return Vector3(l + uv.x * (r - l), lerpf(_p.t, _p.b, vv), vv)


func _corner(u: float, v: float) -> Vector2:
	var q := _trap(Vector2(u, v))
	return Vector2(q.x, q.y)


## Gira con vos: (u, v) alrededor del jugador, mirando hacia donde sigue la pista.
func _follow_uv(p: Vector2) -> Vector2:
	var me := _me()
	var o := Vector2(me.global_position.x, me.global_position.z) if me else _world.get_center()
	var d := (p - o).rotated(_follow_rot)
	return Vector2((d.x + FOLLOW_SIDE) / (FOLLOW_SIDE * 2.0), (d.y + FOLLOW_AHEAD) / (FOLLOW_AHEAD + FOLLOW_BEHIND))


func _pt(p: Vector2) -> Vector2:
	var q := _project(p)
	return Vector2(q.x, q.y)


func _pts(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(line.size())
	for i in line.size():
		out[i] = _pt(line[i])
	return out


## Arma la proyección del estilo, el tamaño del minimapa y lo que no se mueve.
func _build() -> void:
	_built_style = style
	_built_compact = compact
	_px = COMPACT if compact else 1.0
	var avail := MAX_SIZE * _px
	var aspect := _world.size.y / _world.size.x
	var top := TOP * _px
	var height := 0.0
	match style:
		Style.DIAMOND:
			var th := 14.0 * _px
			var s := minf((avail.x - 4.0) / ((_world.size.x + _world.size.y) * 0.866),
				(avail.y - top - th) / ((_world.size.x + _world.size.y) * 0.5))
			_kind = "iso"
			_p = {"s": s, "ox": 2.0, "oy": top, "th": th}
			height = top + (_world.size.x + _world.size.y) * s * 0.5 + th
		Style.PLATE:
			var th := 13.0 * _px
			var center := _world.get_center()
			var rad := 0.0
			for p in _lines[0]:
				rad = maxf(rad, p.distance_to(center))
			rad += 22.0
			var rx := minf(avail.x * 0.5 - 2.0, (avail.y - top - th) / (2.0 * 0.54))
			_kind = "disc"
			_p = {"center": center, "rad": rad, "rx": rx, "ry": rx * 0.54, "cx": 2.0 + rx, "cy": top + rx * 0.54, "th": th}
			height = top + rx * 0.54 * 2.0 + th
		Style.FOLLOW:
			height = _layout_trap(avail, (FOLLOW_AHEAD + FOLLOW_BEHIND) / (FOLLOW_SIDE * 2.0), 0.6, 0.8, 0.55, top, 12.0 * _px)
		Style.TANK:
			height = _layout_trap(avail, aspect, 0.6, 0.35, 0.7, top, 36.0 * _px)
		Style.CORK:
			height = _layout_trap(avail, aspect, 0.62, 0.32, 0.7, top, 9.0 * _px)
		Style.FLAGS:
			height = _layout_trap(avail, aspect, 0.6, 0.35, 0.68, top + 12.0 * _px, 12.0 * _px)
		Style.ISLAND:
			height = _layout_trap(avail, aspect, 0.6, 0.35, 0.72, top, 64.0 * _px)
		Style.TRACK_ONLY:
			height = _layout_trap(avail, aspect, 0.62, 0.35, 0.68, top, 10.0 * _px)
		_:
			height = _layout_trap(avail, aspect, 0.62, 0.35, 0.68, top, 12.0 * _px)
	custom_minimum_size = Vector2(avail.x, ceilf(height))
	_plate = _plate_shape()
	var lo := INF
	var hi := -INF
	for p in _plate:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	_water_top = lo
	_water_depth = maxf(hi - lo, 1.0)
	_deco = {}
	if style == Style.CORK:
		_build_cork()
	if style == Style.ISLAND:
		_build_island()
	if style != Style.FOLLOW:
		_plate_lines.clear()
		for line in _lines:
			_plate_lines.append(_pts(line))
		_plate_lands = _clip_lands(_land_clip())


## Trapecio con la proporción del mapa: ancho de cerca, inclinación (`tilt`),
## perspectiva (`k`) y cuánto se achica lo lejano. Devuelve el alto total.
func _layout_trap(avail: Vector2, aspect: float, tilt: float, k: float, far: float, top: float, below: float) -> float:
	_kind = "trap"
	var w := minf(avail.x - 4.0, (avail.y - top - below) / (aspect * tilt))
	var depth := w * aspect * tilt
	var cx := 2.0 + w * 0.5
	_p = {"t": top, "b": top + depth, "l0": cx - w * far * 0.5, "r0": cx + w * far * 0.5,
		"l1": cx - w * 0.5, "r1": cx + w * 0.5, "k": k, "below": below}
	return top + depth + below


## El borde de arriba de la maqueta (el agua).
func _plate_shape() -> PackedVector2Array:
	match _kind:
		"iso":
			var c := PackedVector2Array()
			for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				c.append(_pt(_world.position + uv * _world.size))
			return c
		"disc":
			return _ellipse(Vector2(_p.cx, _p.cy), _p.rx, _p.ry, 64)
	return PackedVector2Array([_corner(0, 0), _corner(1, 0), _corner(1, 1), _corner(0, 1)])


## Dónde se recortan las islas (el agua de la maqueta).
func _land_clip() -> PackedVector2Array:
	if style == Style.CORK:
		return _deco.card
	if style == Style.ISLAND:
		return _deco.water
	return _plate


## Las islas proyectadas y recortadas a `clip`: [figura, es agujero].
func _clip_lands(clip: PackedVector2Array) -> Array:
	var out := []
	for land in _lands:
		for piece in Geometry2D.intersect_polygons(_land_pts(land[0]), clip):
			if not Geometry2D.triangulate_polygon(piece).is_empty():
				out.append([piece, land[1]])
	return out


func _land_pts(shape: PackedVector2Array) -> PackedVector2Array:
	if style == Style.CORK:
		var out := PackedVector2Array()
		for p in shape:
			out.append(_card_pt(p))
		return out
	return _pts(shape)


## Corcho: el mapa impreso va un poco adentro del corcho.
const CARD_INSET := 0.06


func _card_pt(p: Vector2) -> Vector2:
	var uv := _uv(p)
	return _corner(CARD_INSET + uv.x * (1.0 - CARD_INSET * 2.0), CARD_INSET + uv.y * (1.0 - CARD_INSET * 2.0))


func _build_cork() -> void:
	var m := CARD_INSET
	_deco.card = PackedVector2Array([_corner(m, m), _corner(1.0 - m, m), _corner(1.0 - m, 1.0 - m), _corner(m, 1.0 - m)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dots := []
	for i in 160:
		dots.append([_corner(rng.randf(), rng.randf()), 0.6 + rng.randf() * 1.1, rng.randf() > 0.5])
	_deco.dots = dots
	_plate_lines.clear()


func _build_island() -> void:
	var sand := PackedVector2Array()
	var water := PackedVector2Array()
	for i in 48:
		var t := i / 48.0 * TAU
		var n := 1.0 + 0.035 * sin(t * 5.0) + 0.025 * cos(t * 9.0)
		sand.append(_corner(0.5 + cos(t) * 0.54 * n, 0.5 + sin(t) * 0.56 * n))
		water.append(_corner(0.5 + cos(t) * 0.54 * n * 0.91, 0.5 + sin(t) * 0.56 * n * 0.91))
	_deco.sand = sand
	_deco.water = water
	var lo := sand[0]
	var hi := sand[0]
	for p in sand:
		if p.x < lo.x:
			lo = p
		if p.x > hi.x:
			hi = p
	# La roca que cuelga abajo: de la punta izquierda a la derecha de la
	# playa (la playa tapa lo de arriba), con la punta más baja al medio.
	var b: float = _p.b
	var k: float = (_p.below - 4.0 * _px) / 60.0
	var cx := (lo.x + hi.x) * 0.5
	var under: Array[Vector2] = []
	for p in sand:
		if p.y > (_p.t + b) * 0.5:
			under.append(p)
	under.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.x < c.x)
	_deco.rock = PackedVector2Array([
		under[0], Vector2(lo.x + 30.0 * _px, b + 20.0 * k), Vector2(cx - 30.0 * _px, b + 36.0 * k),
		Vector2(cx - 8.0 * _px, b + 60.0 * k), Vector2(cx + 14.0 * _px, b + 40.0 * k),
		Vector2(cx + 46.0 * _px, b + 26.0 * k), Vector2(hi.x - 22.0 * _px, b + 14.0 * k), under[under.size() - 1],
	])
	_deco.rock_line = PackedVector2Array([Vector2(lo.x + 40.0 * _px, b + 16.0 * k), Vector2(cx - 20.0 * _px, b + 28.0 * k), Vector2(cx + 30.0 * _px, b + 22.0 * k)])


# ------------------------------------------------------------ dibujo

func _me() -> Rider:
	var me: Rider = hud.rider if hud else null
	return me if me and is_instance_valid(me) else null


## El agua a esa altura de la pantalla (lo lejano más claro).
func _water_at(y: float) -> Color:
	return (_water.far as Color).lerp(_water.near, clampf((y - _water_top) / _water_depth, 0.0, 1.0))


func _gradient(poly: PackedVector2Array, tint: Color = Color.WHITE) -> PackedColorArray:
	var cols := PackedColorArray()
	for p in poly:
		cols.append(_water_at(p.y) * tint)
	return cols


func _draw() -> void:
	if _lines.is_empty() or _built_style < 0:
		return
	if style == Style.FOLLOW:
		_update_follow()
	match style:
		Style.DIAMOND:
			_draw_diamond_base()
		Style.PLATE:
			_draw_disc_base()
		Style.TRACK_ONLY:
			pass
		Style.TANK:
			_draw_tank_base()
		Style.CORK:
			_draw_cork_base()
		Style.ISLAND:
			_draw_island_base()
		_:
			_draw_trap_base()
	_draw_lands()
	match style:
		Style.TRACK_ONLY:
			_draw_raised_track()
		Style.CORK:
			_draw_printed_track()
		_:
			_draw_track()
	if style == Style.TANK:
		_draw_glass()
	_draw_gates()
	_draw_racers()


func _draw_trap_base() -> void:
	var b: float = _p.b
	var th: float = _p.below
	var side := PackedVector2Array([Vector2(_p.l1, b), Vector2(_p.r1, b), Vector2(_p.r1, b + th), Vector2(_p.l1, b + th)])
	_shadowed([side, _plate])
	draw_colored_polygon(side, _water.side)
	_outline(side)
	draw_polygon(_plate, _gradient(_plate))
	_outline(_plate)


func _draw_diamond_base() -> void:
	var c := _plate
	var th: float = _p.th
	var left := PackedVector2Array([c[3], c[2], c[2] + Vector2(0, th), c[3] + Vector2(0, th)])
	var right := PackedVector2Array([c[2], c[1], c[1] + Vector2(0, th), c[2] + Vector2(0, th)])
	_shadowed([left, right, c])
	draw_colored_polygon(left, (_water.side as Color).darkened(0.12))
	_outline(left)
	draw_colored_polygon(right, _water.side)
	_outline(right)
	draw_polygon(c, _gradient(c))
	_outline(c)


func _draw_disc_base() -> void:
	var th: float = _p.th
	var top := _plate
	var band := PackedVector2Array()
	for p in top:
		if p.y >= _p.cy - 0.01:
			band.append(p)
	band.reverse()
	var lower := PackedVector2Array()
	for p in band:
		lower.append(p + Vector2(0, th))
	var side := PackedVector2Array()
	side.append_array(band)
	lower.reverse()
	side.append_array(lower)
	_shadowed([side, top])
	draw_colored_polygon(side, _water.side)
	_outline(side)
	draw_polygon(top, _gradient(top))
	_outline(top)
	draw_polyline(_ellipse(Vector2(_p.cx, _p.cy), _p.rx - 5.0 * _px, _p.ry - 4.0 * _px, 64, true), Color(1, 1, 1, 0.45), 2.0 * _px, true)


func _draw_tank_base() -> void:
	var b: float = _p.b
	var d: float = _p.below - 2.0 * _px
	var front := PackedVector2Array([Vector2(_p.l1, b), Vector2(_p.r1, b), Vector2(_p.r1, b + d), Vector2(_p.l1, b + d)])
	var side := PackedVector2Array([Vector2(_p.r0, _p.t), Vector2(_p.r1, b), Vector2(_p.r1, b + d), Vector2(_p.r0, _p.t + d * 0.7)])
	_shadowed([front, side, _plate])
	var near: Color = _water.near
	var deep: Color = _water.side
	draw_colored_polygon(side, Color(deep, 0.75))
	draw_polygon(front, PackedColorArray([Color(near, 0.8), Color(near, 0.8), Color(deep, 0.9), Color(deep, 0.9)]))
	var sand_h := 7.0 * _px
	draw_rect(Rect2(_p.l1, b + d - sand_h, _p.r1 - _p.l1, sand_h), SAND)
	for i in 9:
		var x: float = _p.l1 + (14.0 + i * 25.0 + (i % 3) * 4.0) * _px * (_p.r1 - _p.l1) / (236.0 * _px)
		draw_arc(Vector2(x, b + (9.0 + (i * 7) % 18) * _px), (1.6 + i % 3) * _px, 0.0, TAU, 12, Color(1, 1, 1, 0.7), 1.1 * _px, true)
	draw_polygon(_plate, _gradient(_plate))


func _draw_glass() -> void:
	var b: float = _p.b
	var d: float = _p.below - 2.0 * _px
	var glass := Color(1, 1, 1, 0.85)
	var w := 1.6 * _px
	var plate := _plate.duplicate()
	plate.append(plate[0])
	draw_polyline(plate, glass, w, true)
	draw_rect(Rect2(_p.l1, b, _p.r1 - _p.l1, d), glass, false, w)
	draw_polyline(PackedVector2Array([Vector2(_p.r0, _p.t), Vector2(_p.r0, _p.t + d * 0.7), Vector2(_p.r1, b + d)]), glass, w, true)
	draw_line(Vector2(_p.l0, _p.t), Vector2(_p.l0, _p.t + d * 0.5), Color(1, 1, 1, 0.45), w, true)
	draw_line(Vector2(_p.l1 + 8.0 * _px, b + 6.0 * _px), Vector2(_p.l1 + 22.0 * _px, b + d - 10.0 * _px), Color(1, 1, 1, 0.5), 3.0 * _px, true)


func _draw_cork_base() -> void:
	var b: float = _p.b
	var th: float = _p.below
	var side := PackedVector2Array([Vector2(_p.l1, b), Vector2(_p.r1, b), Vector2(_p.r1, b + th), Vector2(_p.l1, b + th)])
	_shadowed([side, _plate])
	draw_colored_polygon(side, CORK_SIDE)
	_outline(side)
	draw_colored_polygon(_plate, CORK)
	_outline(_plate)
	for dot in _deco.dots:
		draw_circle(dot[0], float(dot[1]) * _px, CORK.darkened(0.18) if dot[2] else CORK.lightened(0.2), true, -1.0, true)
	var card: PackedVector2Array = _deco.card
	draw_colored_polygon(card, _water.card)
	var edge := card.duplicate()
	edge.append(edge[0])
	draw_polyline(edge, Color.WHITE, 3.0 * _px, true)


func _draw_island_base() -> void:
	var rock: PackedVector2Array = _deco.rock
	var sand: PackedVector2Array = _deco.sand
	_shadowed([rock, sand])
	if not Geometry2D.triangulate_polygon(rock).is_empty():
		draw_colored_polygon(rock, ROCK)
		_outline(rock)
	draw_polyline(_deco.rock_line, ROCK_LINE, 2.0 * _px, true)
	draw_colored_polygon(sand, SAND)
	_outline(sand)
	var water: PackedVector2Array = _deco.water
	draw_polygon(water, _gradient(water))
	var edge := water.duplicate()
	edge.append(edge[0])
	draw_polyline(edge, SAND.darkened(0.15), 1.5 * _px, true)


## Las islas: en relieve (un borde más oscuro abajo); los agujeros, de agua.
func _draw_lands() -> void:
	var lands := _plate_lands
	if style == Style.FOLLOW:
		lands = _clip_lands(_plate)
	if style == Style.TRACK_ONLY:
		return
	var flat := style == Style.CORK
	var dy := 0.0 if flat else 3.0 * _px
	for land in lands:
		var poly: PackedVector2Array = land[0]
		if land[1]:
			draw_polygon(poly, _flat_colors(poly, _water.card) if flat else _gradient(poly))
			continue
		if dy > 0.0:
			var low := PackedVector2Array()
			for p in poly:
				low.append(p + Vector2(0, dy))
			draw_colored_polygon(low, SAND_SIDE)
		draw_colored_polygon(poly, SAND)
		var edge := poly.duplicate()
		edge.append(edge[0])
		draw_polyline(edge, SAND_SIDE, 1.0 * _px, true)


func _flat_colors(poly: PackedVector2Array, c: Color) -> PackedColorArray:
	var cols := PackedColorArray()
	cols.resize(poly.size())
	cols.fill(c)
	return cols


## Las líneas de la pista ya proyectadas (en Gira con vos, recortadas a la maqueta).
func _screen_lines() -> Array[PackedVector2Array]:
	if style != Style.FOLLOW:
		return _plate_lines
	var out: Array[PackedVector2Array] = []
	for line in _lines:
		for piece in Geometry2D.intersect_polyline_with_polygon(_pts(line), _plate):
			if piece.size() >= 2:
				out.append(piece)
	return out


## La pista: una franja clara (el agua de la pista) y una línea blanca al medio.
func _draw_track() -> void:
	var lines := _screen_lines()
	var wide := (12.0 if style == Style.FOLLOW else 7.0) * _px
	for line in lines:
		var cols := PackedColorArray()
		for p in line:
			cols.append(_water_at(p.y).lerp(_water.foam, 0.55))
		draw_polyline_colors(line, cols, wide, true)
	for line in lines:
		draw_polyline(line, _water.foam, (2.4 if style == Style.FOLLOW else 2.2) * _px, true)
	_draw_finish(9.0 if style != Style.FOLLOW else 12.0)


## Solo la pista: una cinta de agua con grosor y las corcheras rojas y blancas.
func _draw_raised_track() -> void:
	var w := 11.0 * _px
	var th := 7.0 * _px
	for line in _plate_lines:
		var low := PackedVector2Array()
		for p in line:
			low.append(p + Vector2(0, th))
		draw_polyline(low, SHADOW, w + 8.0 * _px, true)
	for line in _plate_lines:
		var steps := 5
		for s in range(steps, -1, -1):
			var off := th * s / steps
			var shifted := PackedVector2Array()
			for p in line:
				shifted.append(p + Vector2(0, off))
			draw_polyline(shifted, INK if s == steps else _water.side, (w + 4.0 * _px) if s == steps else w + 2.0 * _px, true)
	for line in _plate_lines:
		draw_polyline(line, INK, w + 4.0 * _px, true)
	for line in _plate_lines:
		draw_polyline(line, Color.WHITE, w + 1.0 * _px, true)
		_draw_dashes(line, BUOY_RED, w + 1.0 * _px, 3.0 * _px)
	for line in _plate_lines:
		draw_polyline(line, _water.lane, w - 3.0 * _px, true)
	_draw_finish(10.0)


## Corcho: la pista impresa (azul) con una línea de puntos blanca.
func _draw_printed_track() -> void:
	var lines: Array[PackedVector2Array] = []
	for line in _lines:
		var q := PackedVector2Array()
		for p in line:
			q.append(_card_pt(p))
		lines.append(q)
	for line in lines:
		draw_polyline(line, _water.near, 5.0 * _px, true)
	for line in lines:
		_draw_dashes(line, Color.WHITE, 1.4 * _px, 3.0 * _px)
	_draw_finish(8.0, true)


## Rayitas alternadas a lo largo de una línea (cada `dash` px).
func _draw_dashes(line: PackedVector2Array, color: Color, width: float, dash: float) -> void:
	var segs := PackedVector2Array()
	var acc := 0.0
	for i in range(1, line.size()):
		var a := line[i - 1]
		var b := line[i]
		var seg := a.distance_to(b)
		var start := 0.0
		while start < seg:
			var phase := fmod(acc + start, dash * 2.0)
			var run := minf(dash - phase if phase < dash else dash * 2.0 - phase, seg - start)
			if phase < dash:
				segs.append(a.lerp(b, start / seg))
				segs.append(a.lerp(b, (start + run) / seg))
			start += maxf(run, 0.01)
		acc += seg
	if not segs.is_empty():
		draw_multiline(segs, color, width, true)


## La meta: una franja a cuadros que cruza la pista.
func _draw_finish(length: float, printed: bool = false) -> void:
	var a: Vector2
	var b: Vector2
	if printed:
		a = _card_pt(_finish)
		b = _card_pt(_finish + _finish_dir * 10.0)
	else:
		var q := _project(_finish)
		if style == Style.FOLLOW and not Geometry2D.is_point_in_polygon(Vector2(q.x, q.y), _plate):
			return
		a = Vector2(q.x, q.y)
		b = _pt(_finish + _finish_dir * 10.0)
	var cw := length * _px / 4.0
	draw_set_transform(a, (b - a).angle())
	for i in 4:
		for j in 2:
			draw_rect(Rect2(-cw + j * cw, -length * _px * 0.5 + i * cw, cw, cw), Color.WHITE if (i + j) % 2 else Color(0.07, 0.07, 0.07))
	draw_set_transform(Vector2.ZERO)


## Puntos de control: el próximo, grande; el que le sigue, tenue.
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
		var a := _pt(c - across) if style != Style.CORK else _card_pt(c - across)
		var b := _pt(c + across) if style != Style.CORK else _card_pt(c + across)
		if style == Style.FOLLOW and not Geometry2D.is_point_in_polygon((a + b) * 0.5, _plate):
			continue
		var alpha := 1.0 if i == 0 else GATE_AFTER_ALPHA
		var w := GATE_WIDTH * _px * (1.0 if i == 0 else 0.7)
		draw_line(a, b, Color(INK, 0.6 * alpha), w + 2.5 * _px, true)
		draw_line(a, b, Color(gate.color(), alpha), w, true)


## Los corredores: de lejos a cerca (los de adelante tapan a los de atrás).
func _draw_racers() -> void:
	var session := hud.session if hud else null
	if session == null:
		return
	var me := _me()
	var race := session as RaceManager
	var ranking: Array[Rider] = race.ranking() if race else []
	var items := []
	for i in session.racers.size():
		var r: Rider = session.racers[i]
		if not is_instance_valid(r):
			continue
		var w := Vector2(r.global_position.x, r.global_position.z)
		var q := _project(w) if style != Style.CORK else Vector3(_card_pt(w).x, _card_pt(w).y, _trap(_uv(w)).z)
		if style == Style.FOLLOW and not Geometry2D.is_point_in_polygon(Vector2(q.x, q.y), _plate):
			continue
		var col: Color = RaceReplay.ME if r == me else RaceReplay.COLORS[i % RaceReplay.COLORS.size()]
		items.append([q, col, r == me, ranking.find(r) + 1])
	items.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).y < (b[0] as Vector3).y)
	for it in items:
		var q: Vector3 = it[0]
		var p := Vector2(q.x, q.y)
		var sc := (0.8 + 0.35 * q.z) * _px
		if style == Style.FOLLOW:
			sc = (0.65 + 0.6 * q.z) * _px
		match style:
			Style.CORK:
				_draw_tack(p, it[1], it[2])
			Style.FLAGS:
				_draw_flag(p, sc, it[1], it[2], it[3])
			Style.BOARDS:
				_draw_board(p, sc, it[1], it[2])
			_:
				_draw_pin(p, (24.0 if it[2] else 16.0) * sc, (6.5 if it[2] else 4.6) * sc, it[1])


## Alfiler: sombra en el agua, aguja y cabeza con brillo.
func _draw_pin(p: Vector2, h: float, r: float, col: Color) -> void:
	_draw_ellipse(p, r * 0.9, r * 0.35, SHADOW)
	var head := p - Vector2(0, h)
	draw_line(p, head, INK, 3.0 * _px, true)
	draw_line(p, head, STEEL, 1.2 * _px, true)
	draw_circle(head, r + 2.0 * _px, INK, true, -1.0, true)
	draw_circle(head, r, col, true, -1.0, true)
	draw_circle(head + Vector2(-0.35, -0.4) * r, r * 0.38, Color(1, 1, 1, 0.75), true, -1.0, true)


## Banderita con el puesto.
func _draw_flag(p: Vector2, sc: float, col: Color, mine: bool, place: int) -> void:
	var h := (34.0 if mine else 26.0) * sc
	var fw := (22.0 if mine else 17.0) * _px
	var fh := (16.0 if mine else 13.0) * _px
	_draw_ellipse(p, 4.0 * _px, 1.6 * _px, SHADOW)
	var top := p - Vector2(0, h)
	draw_line(p, top, INK, 3.0 * _px, true)
	draw_line(p, top, STEEL, 1.2 * _px, true)
	var flag := PackedVector2Array([
		top + Vector2(1, 0), top + Vector2(fw, 1), top + Vector2(fw - 3.0 * _px, fh * 0.5),
		top + Vector2(fw, fh), top + Vector2(1, fh),
	])
	draw_colored_polygon(flag, col)
	_outline(flag, 1.8)
	if place > 0:
		var font := get_theme_default_font()
		var fs := int(round((11.0 if mine else 9.0) * _px))
		draw_string(font, top + Vector2(0.0, fh * 0.5 + font.get_ascent(fs) * 0.36), str(place),
			HORIZONTAL_ALIGNMENT_CENTER, fw - 2.0 * _px, fs, INK)
	draw_circle(top - Vector2(0, 1), (3.4 if mine else 2.6) * _px, INK, true, -1.0, true)


## Tablita de surf clavada en el agua.
func _draw_board(p: Vector2, sc: float, col: Color, mine: bool) -> void:
	var h := (30.0 if mine else 21.0) * sc
	var w := (10.0 if mine else 7.4) * sc
	_draw_ellipse(p, w * 0.95, w * 0.35, Color(1, 1, 1, 0.85))
	var shape := PackedVector2Array()
	var left := [p + Vector2(-w * 0.5, 0), p + Vector2(-w * 0.5, -h * 0.6), p + Vector2(-w * 0.3, -h), p + Vector2(0, -h)]
	var right := [p + Vector2(0, -h), p + Vector2(w * 0.3, -h), p + Vector2(w * 0.5, -h * 0.6), p + Vector2(w * 0.5, 0)]
	for seg in [left, right]:
		for i in 12:
			var t := i / 12.0
			shape.append(_bezier(seg[0], seg[1], seg[2], seg[3], t))
	shape.append(p + Vector2(w * 0.5, 0))
	draw_colored_polygon(shape, col)
	_outline(shape, 2.0)
	draw_line(p - Vector2(0, 1), p - Vector2(0, h - 3.0 * _px), Color(1, 1, 1, 0.8), 1.2 * _px, true)


## Chinche: cabeza redonda y chata, de costado se ve su grosor.
func _draw_tack(p: Vector2, col: Color, mine: bool) -> void:
	var rx := (8.5 if mine else 6.2) * _px
	var ry := rx * 0.55
	var hh := (6.0 if mine else 4.5) * _px
	var top := p - Vector2(0, hh + 2.0 * _px)
	_draw_ellipse(p + Vector2(3.0 * _px, 1.0 * _px), rx, ry * 0.8, Color(0, 0, 0, 0.3))
	var body := PackedVector2Array([top + Vector2(-rx, 0)])
	for i in 13:
		var a := PI - PI * i / 12.0
		body.append(top + Vector2(0, hh) + Vector2(cos(a) * rx, sin(a) * ry))
	body.append(top + Vector2(rx, 0))
	draw_colored_polygon(body, col.darkened(0.22))
	_outline(body, 1.8)
	var cap := _ellipse(top, rx, ry, 24)
	draw_colored_polygon(cap, col)
	_outline(cap, 1.8)
	_draw_ellipse(top + Vector2(-rx * 0.3, -ry * 0.25), rx * 0.35, ry * 0.3, Color(1, 1, 1, 0.7))


# ------------------------------------------------------------ Gira con vos

## Gira la maqueta (suave) para mirar hacia donde va la pista un poco más
## adelante del jugador.
func _update_follow() -> void:
	var me := _me()
	if me == null:
		return
	var track := _course.track
	var at := track.angle_of(me.global_position)
	var ahead := track.position_at(at + FOLLOW_LOOK / maxf(track.length(), 1.0) * TAU)
	var d := Vector2(ahead.x - me.global_position.x, ahead.z - me.global_position.z)
	if d.length() < 1.0:
		return
	# Que esa dirección quede para arriba (-y).
	var target := -PI * 0.5 - d.angle()
	if not _follow_ready:
		_follow_rot = target
		_follow_ready = true
	_follow_rot = lerp_angle(_follow_rot, target, minf(get_process_delta_time() * 3.0, 1.0))


# ------------------------------------------------------------ ayudas

func _bezier(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * u * u * u + b * 3.0 * u * u * t + c * 3.0 * u * t * t + d * t * t * t


func _ellipse(c: Vector2, rx: float, ry: float, n: int, closed: bool = false) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if closed:
		out.append(out[0])
	return out


func _draw_ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_colored_polygon(_ellipse(c, rx, ry, 20), col)


## Borde oscuro de una figura cerrada.
func _outline(poly: PackedVector2Array, width: float = 2.5) -> void:
	var edge := poly.duplicate()
	edge.append(edge[0])
	draw_polyline(edge, INK, width * _px, true)


## Sombra suave abajo de la maqueta.
func _shadowed(polys: Array) -> void:
	for poly in polys:
		var low := PackedVector2Array()
		for p in poly as PackedVector2Array:
			low.append(p + Vector2(0, 4.0 * _px))
		if not Geometry2D.triangulate_polygon(low).is_empty():
			draw_colored_polygon(low, SHADOW)
