class_name CaveBuilder
extends RefCounted
## La cueva de hielo: una RockFormationPiece que tapa la pista en un mapa de
## hielo (Course.is_ice). Se arma con piezas hechas con Blender
## (tools/models/cave.py, assets/models/cave/) en vez de tallar una roca:
##
## - Adentro: tramos de túnel (cáscaras irregulares, todas con la misma punta
##   para que encastren) uno detrás de otro, doblados siguiendo la pista y
##   estirados al ancho de la pista y al techo del mapa. Un tramo distinto
##   cada vez (seis, que además se dan vuelta y se espejan), con carámbanos
##   colgando del techo, montículos al pie de las paredes y alguna columna.
##   Sobre la pista nada baja del techo del mapa (`ceiling`). La luz ya viene
##   pintada en cada cara (la que entra por las bocas, la que pasa por el hielo
##   fino, la del agua): todo es UNA malla con un material sin luces
##   (cave_ice.gdshader). Nada se calcula en cada frame.
## - Las bocas: un tramo que se abre en una boca más alta, y por afuera un
##   marco: un arco de bloques de hielo desparejos con carámbanos, apoyado en
##   dos pies (material del hielo, sin contorno).
## - Afuera: la masa de hielo es un glaciar (GlacierPiece, el mismo de los
##   mapas de hielo) con la figura de la roca, más ancho donde pasa el túnel y
##   abierto donde la pista entra y sale; en cada boca se le abre el hueco.
##
## Medidas de las piezas de Blender ("de molde"): x = 1 es la pared (`_w`, el
## ancho de la pista más un margen), y = 1 es el techo (`_h`) y -z va de 0 a 1
## a lo largo del tramo.

const FOLDER := "res://assets/models/cave/"
const SHADER := preload("res://world/pieces/lib/cave_ice.gdshader")

## Largo de cada tramo del túnel y de cada boca (m, más o menos).
const SEGMENT := 17.0
const MOUTH := 16.0
## Orilla de nieve de la masa (m); la boca queda apenas detrás.
const SHORE := 2.0
## Cuánto más ancha que el túnel es la masa a cada lado (en paredes, más m).
const MASS_SIDE := 1.4
const MASS_EXTRA := 9.0
## El hueco de cada boca en la masa: el anillo de los tramos agrandado
## (ancho, alto). Las bocas de Blender caben adentro y el marco lo tapa.
const HOLE := Vector2(1.2, 1.3)
## La punta de los tramos (mitad derecha, de abajo del agua a la clave), igual
## que SEAM en tools/models/cave.py.
const HALF_SEAM := [
	Vector2(1.05, -0.35), Vector2(1.02, 0.10), Vector2(1.08, 0.42), Vector2(1.00, 0.74), Vector2(0.93, 1.04),
	Vector2(0.78, 1.24), Vector2(0.55, 1.36), Vector2(0.28, 1.43), Vector2(0.0, 1.46),
]

## Colores de adentro (sRGB): abajo, al medio, arriba, el hielo fino que deja
## pasar la luz y lo que tiñe la luz de las bocas.
const DEEP := Color("1b4f9e")
const MID := Color("3a8fd8")
const HIGH := Color("86d0f4")
const THIN := Color("e4fcff")
const DAYLIGHT := Color("f0faff")
## De dónde parece venir la luz (siempre la misma: así las caras vecinas se
## ven distintas, como facetas).
const KEY := Vector3(0.45, -0.55, 0.7)
## El agua de la cueva si el mapa no eligió otra (la de siempre es turquesa,
## de las cuevas de roca): celeste hielo.
const ICE_GLOW := Color("6fdcff")

var piece: RockFormationPiece
var course: Course
var track: TrackSpace
var total: float
var rng := RandomNumberGenerator.new()
## Los túneles: Vector4(entra, boca de entrada, boca de salida, sale), en m de
## pista (de menor a mayor; pueden pasar de `total`).
var tunnels: Array[Vector4] = []
## Para los tests y las mediciones.
var triangles: int = 0
var icicles: int = 0

var _w: float
var _h: float
## Lo de adentro (una malla) y los marcos de las bocas (otra).
var _iv := PackedVector3Array()
var _in := PackedVector3Array()
var _ic := PackedColorArray()
var _iu := PackedVector2Array()
var _fv := PackedVector3Array()
var _fn := PackedVector3Array()
var _fc := PackedColorArray()
## Del túnel que se está armando: dónde empieza la tabla de centros (m de
## pista), los centros cada 1 m y el costado derecho.
var _s0: float = 0.0
var _cs := PackedVector3Array()
var _ns := PackedVector3Array()
var _tun := Vector4.ZERO
## Lugares del techo de donde puede colgar algo: [posición, lateral, s].
var _hangs: Array = []
var _skylights: Array[Vector3] = []

static var _models := {}


func _init(p_piece: RockFormationPiece, p_course: Course) -> void:
	piece = p_piece
	course = p_course
	track = course.track
	total = track.length()
	_w = piece._tunnel_half
	_h = piece.ceiling
	rng.seed = piece.shape_seed * 7919 + 3


## true si hay piezas de Blender para armarla (si no, se talla la roca vieja).
static func available() -> bool:
	return ResourceLoader.exists(FOLDER + "tunnel_0.glb")


## Arma todo debajo de `root`. Devuelve false si la figura no deja un túnel
## (la pista no pasa por adentro): ahí conviene la roca de siempre.
func build(root: Node3D) -> bool:
	_find_tunnels()
	if tunnels.is_empty():
		return false
	var mass := Node3D.new()
	mass.name = "Mass"
	root.add_child(mass)
	_build_mass(mass)
	for t in tunnels:
		_tun = t
		_make_frames(t.x - 30.0, t.w + 30.0)
		_hangs.clear()
		_build_tunnel()
		_add_icicles()
		_add_stubs()
		_add_pillars()
		_cut_mass(mass)
		_add_lamps()
	_finish(root)
	return true


## Luces en el agua de adentro (ver Water.add_lamp): el agua brilla del color
## de la cueva y refleja, en vez de verse gris a la sombra.
func _add_lamps() -> void:
	var water := course.get_tree().get_first_node_in_group("water") as Water if course.is_inside_tree() else null
	if water == null:
		return
	var s := _tun.y + 10.0
	while s < _tun.z - 6.0:
		water.add_lamp(_at(s, 0.0, 3.0), glow_color(), 30.0, 0.8)
		s += 16.0


## Los puntos del centro de la pista adentro de cada túnel (cada 4 m), para el
## brillo del agua.
func inside_points() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for t in tunnels:
		var pts := PackedVector2Array()
		var s := t.y - 6.0
		while s <= t.z + 6.0:
			var c := _pos(s)
			pts.append(Vector2(c.x, c.z))
			s += 4.0
		out.append(pts)
	return out


# ----------------------------------------------------------- dónde va el túnel

func _pos(s: float) -> Vector3:
	return track.position_at(s / total * TAU)


func _inside(s: float) -> bool:
	var c := _pos(s)
	return Geometry2D.is_point_in_polygon(Vector2(c.x, c.z), piece._outline)


## Los tramos de pista con el centro adentro de la figura. Los muy cortos
## (menos de 30 m) no son túnel: la masa se corre y la pista pasa por afuera.
func _find_tunnels() -> void:
	var n := maxi(int(total / 2.0), 64)
	var inside: Array[bool] = []
	for i in n:
		inside.append(_inside(total * i / n))
	if not inside.has(false) or not inside.has(true):
		return
	var start := inside.find(false)
	var i := 0
	while i < n:
		if not inside[(start + i) % n]:
			i += 1
			continue
		var j := i
		while j < n and inside[(start + j) % n]:
			j += 1
		var s_in := _crossing(total * (start + i - 1) / n, total * (start + i) / n)
		var s_out := _crossing(total * (start + j) / n, total * (start + j - 1) / n)
		if s_out < s_in:
			s_out += total
		if s_out - s_in >= 30.0:
			var gap := SHORE + 1.5
			tunnels.append(Vector4(s_in, s_in + gap, s_out - gap, s_out))
		i = j


## Dónde cruza el borde de la figura entre `outside` (afuera) e `inside`.
func _crossing(outside: float, inside: float) -> float:
	for k in 10:
		var m := (outside + inside) * 0.5
		if _inside(m):
			inside = m
		else:
			outside = m
	return (outside + inside) * 0.5


## La tabla de centros y costados cada 1 m entre `from` y `to` (m de pista).
func _make_frames(from: float, to: float) -> void:
	_s0 = floorf(from)
	_cs.clear()
	_ns.clear()
	for i in int(ceilf(to - _s0)) + 2:
		var s := _s0 + i
		var tan := _pos(s + 3.0) - _pos(s - 3.0)
		tan.y = 0.0
		_cs.append(_pos(s))
		_ns.append(tan.normalized().cross(Vector3.UP).normalized())


## Un punto del túnel: a `s` m de pista, `x` m al costado (+ = derecha) y `y`
## m de alto.
func _at(s: float, x: float, y: float) -> Vector3:
	var f := clampf(s - _s0, 0.0, _cs.size() - 1.001)
	var i := int(f)
	var t := f - i
	var n := _ns[i].lerp(_ns[i + 1], t).normalized()
	return _cs[i].lerp(_cs[i + 1], t) + n * x + Vector3(0.0, y, 0.0)


## Hacia adelante (sentido de la pista) en `s`.
func _forward(s: float) -> Vector3:
	var i := clampi(int(s - _s0), 0, _ns.size() - 1)
	return Vector3.UP.cross(_ns[i])


## Al revés que _at: Vector2(s, x) de un punto cerca del túnel.
func _local(p: Vector3) -> Vector2:
	var q := Vector2(p.x, p.z)
	var best := INF
	var bi := 0
	for i in range(0, _cs.size(), 5):
		var d := q.distance_squared_to(Vector2(_cs[i].x, _cs[i].z))
		if d < best:
			best = d
			bi = i
	for i in range(maxi(bi - 5, 0), mini(bi + 6, _cs.size())):
		var d := q.distance_squared_to(Vector2(_cs[i].x, _cs[i].z))
		if d < best:
			best = d
			bi = i
	var off := p - _cs[bi]
	off.y = 0.0
	return Vector2(_s0 + bi + off.dot(Vector3.UP.cross(_ns[bi])), off.dot(_ns[bi]))


# -------------------------------------------------------------------- la masa

## La masa de hielo: un glaciar (sin público) con la figura de la roca, sin lo
## que cae sobre la pista afuera del túnel y con lugar de sobra alrededor del
## túnel. Bien alta: el techo del túnel nunca la asoma.
func _build_mass(mass: Node3D) -> void:
	var tall := maxf(piece.height, _h * 2.3 + 6.0)
	var k := 0
	for poly in _mass_outlines():
		if absf(_area(poly)) < 300.0:
			continue
		var g := Mass.new()
		g.height = tall
		g.shore_width = SHORE
		g.spires = 1.0
		g.crowd = 0.0
		g.setup(poly, piece.shape_seed * 31 + k)
		g.build(course)
		var node := course.get_child(course.get_child_count() - 1)
		course.remove_child(node)
		node.name = "Ice%d" % k
		mass.add_child(node)
		k += 1


func _mass_outlines() -> Array[PackedVector2Array]:
	var side := MASS_SIDE * _w + MASS_EXTRA
	var out: Array[PackedVector2Array] = [piece._outline]
	# El canal: la pista que pasa cerca de la figura, con ese ancho.
	for line in _lines_near(side + 30.0):
		for cut in Geometry2D.offset_polyline(line, side, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
			if Geometry2D.is_polygon_clockwise(cut):
				continue
			var next: Array[PackedVector2Array] = []
			for poly in out:
				for part in Geometry2D.clip_polygons(poly, cut):
					if not Geometry2D.is_polygon_clockwise(part):
						next.append(part)
			out = next
	# Los túneles: la pista de punta a punta con ese ancho y un poco más (así
	# se pega con lo que quedó a los costados del canal y queda una sola masa;
	# puntas rectas: la cara de la boca).
	for t in tunnels:
		var line := PackedVector2Array()
		var s := t.x
		while s < t.w:
			var c := _pos(s)
			line.append(Vector2(c.x, c.z))
			s += 3.0
		var c_end := _pos(t.w)
		line.append(Vector2(c_end.x, c_end.z))
		for box in Geometry2D.offset_polyline(line, side + 2.0, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
			if Geometry2D.is_polygon_clockwise(box):
				continue
			var merged := box
			var rest: Array[PackedVector2Array] = []
			for poly in out:
				var outer: Array[PackedVector2Array] = []
				for part in Geometry2D.merge_polygons(merged, poly):
					if not Geometry2D.is_polygon_clockwise(part):
						outer.append(part)
				if outer.size() == 1:
					merged = outer[0]
				else:
					rest.append(poly)
			rest.append(merged)
			out = rest
	return out


## La pista cerca de la figura (a menos de `reach` m), en tramos de a lo sumo
## 180 m (así ninguno se cierra sobre sí mismo) que se pisan un poco (si no,
## entre uno y otro el corte deja una rendija en la masa).
func _lines_near(reach: float) -> Array[PackedVector2Array]:
	var lines: Array[PackedVector2Array] = []
	var cur := PackedVector2Array()
	var s := 0.0
	while s <= total:
		var c3 := _pos(s)
		var c := Vector2(c3.x, c3.z)
		if Geometry2D.is_point_in_polygon(c, piece._outline) or BezierShape.distance_to_edge(piece._outline, c) < reach:
			cur.append(c)
			if cur.size() >= 60:
				lines.append(cur)
				cur = cur.slice(cur.size() - 6)
		else:
			if cur.size() >= 2:
				lines.append(cur)
			cur = PackedVector2Array()
		s += 3.0
	if cur.size() >= 2:
		lines.append(cur)
	return lines


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## El hueco de las bocas: se sacan las caras de la masa que caen adentro (las
## grandes se parten antes, así el borde del hueco sigue la boca), y los
## bloques del pie que quedarían en la entrada.
func _cut_mass(mass: Node3D) -> void:
	for ice in mass.get_children():
		var mi := ice.get_node_or_null("Ice") as MeshInstance3D
		if mi != null:
			mi.mesh = _cut_mesh(mi.mesh as ArrayMesh)
		for mm in ice.get_children():
			if mm is MultiMeshInstance3D:
				_cut_multimesh(mm as MultiMeshInstance3D)


func _cut_mesh(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var src_c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count := idx.size() if not idx.is_empty() else src_v.size()
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var mouths: Array[Vector3] = [_at(_tun.y, 0.0, 0.0), _at(_tun.z, 0.0, 0.0)]
	var reach := (HOLE.x * _w + 25.0) * (HOLE.x * _w + 25.0)
	for t in range(0, count, 3):
		var ids := [idx[t], idx[t + 1], idx[t + 2]] if not idx.is_empty() else [t, t + 1, t + 2]
		var a: Vector3 = src_v[ids[0]]
		var b: Vector3 = src_v[ids[1]]
		var c: Vector3 = src_v[ids[2]]
		var mid := (a + b + c) / 3.0
		var near := false
		for m in mouths:
			near = near or Vector2(mid.x - m.x, mid.z - m.z).length_squared() < reach
		if not near:
			for k in 3:
				out_v.append(src_v[ids[k]])
				out_n.append(src_n[ids[k]])
				out_c.append(src_c[ids[k]])
			continue
		_clip_tri(a, b, c, src_c[ids[0]], src_c[ids[1]], src_c[ids[2]], src_n[ids[0]], out_v, out_n, out_c, 0)
	var out := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = out_v
	arr[Mesh.ARRAY_NORMAL] = out_n
	arr[Mesh.ARRAY_COLOR] = out_c
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out.surface_set_material(0, mesh.surface_get_material(0))
	return out


## Una cara de la masa cerca de una boca: si queda afuera del hueco va
## entera; si queda adentro se saca; si lo cruza se parte por el lado más
## largo (las mitades son la misma cara plana: se ve igual) hasta que los
## pedazos son chicos.
func _clip_tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, n: Vector3,
		out_v: PackedVector3Array, out_n: PackedVector3Array, out_c: PackedColorArray, depth: int) -> void:
	var ab := a.distance_to(b)
	var bc := b.distance_to(c)
	var ca_len := c.distance_to(a)
	var longest := maxf(ab, maxf(bc, ca_len))
	var mid := (a + b + c) / 3.0
	if longest < 1.6 or depth > 14:
		if not _in_hole(_local(mid), mid.y):
			out_v.append_array([a, b, c])
			out_n.append_array([n, n, n])
			out_c.append_array([ca, cb, cc])
		return
	var la := _local(a)
	var lb := _local(b)
	var lc := _local(c)
	if not _box_meets_hole(la, lb, lc, a.y, b.y, c.y):
		out_v.append_array([a, b, c])
		out_n.append_array([n, n, n])
		out_c.append_array([ca, cb, cc])
		return
	if longest < 4.0 and _in_hole(la, a.y) and _in_hole(lb, b.y) and _in_hole(lc, c.y):
		return
	# Partir el lado más largo (el orden de los vértices se mantiene).
	if longest == ab:
		var m := (a + b) * 0.5
		var cm := ca.lerp(cb, 0.5)
		_clip_tri(a, m, c, ca, cm, cc, n, out_v, out_n, out_c, depth + 1)
		_clip_tri(m, b, c, cm, cb, cc, n, out_v, out_n, out_c, depth + 1)
	elif longest == bc:
		var m := (b + c) * 0.5
		var cm := cb.lerp(cc, 0.5)
		_clip_tri(a, b, m, ca, cb, cm, n, out_v, out_n, out_c, depth + 1)
		_clip_tri(a, m, c, ca, cm, cc, n, out_v, out_n, out_c, depth + 1)
	else:
		var m := (c + a) * 0.5
		var cm := cc.lerp(ca, 0.5)
		_clip_tri(a, b, m, ca, cb, cm, n, out_v, out_n, out_c, depth + 1)
		_clip_tri(m, b, c, cm, cb, cc, n, out_v, out_n, out_c, depth + 1)


## true si (s, x) y la altura `y` caen en el hueco del túnel (el anillo de los
## tramos agrandado), entre las dos bocas.
func _in_hole(l: Vector2, y: float) -> bool:
	if l.x < _tun.y - 8.0 or l.x > _tun.z + 8.0 or y < -6.0:
		return false
	return _in_ring(absf(l.y) / (_w * HOLE.x), y / (_h * HOLE.y))


## true si (x, y) en medidas de molde (x >= 0) cae adentro del anillo.
static func _in_ring(x: float, y: float) -> bool:
	if y <= 0.0:
		return x < 1.08
	if _hole.is_empty():
		_hole.append(Vector2(0.0, -1.0))
		for p: Vector2 in HALF_SEAM:
			_hole.append(p)
	return Geometry2D.is_point_in_polygon(Vector2(x, y), _hole)


static var _hole := PackedVector2Array()


## true si la cara (en s, x, y) puede tocar el hueco: su esquina más cerca del
## centro (abajo y adentro) cae en el hueco. El anillo es un arco: más arriba
## o más afuera de un punto que no está, tampoco hay hueco.
func _box_meets_hole(la: Vector2, lb: Vector2, lc: Vector2, ya: float, yb: float, yc: float) -> bool:
	var s_lo := minf(la.x, minf(lb.x, lc.x))
	var s_hi := maxf(la.x, maxf(lb.x, lc.x))
	if s_hi < _tun.y - 8.0 or s_lo > _tun.z + 8.0:
		return false
	var x_lo := minf(absf(la.y), minf(absf(lb.y), absf(lc.y)))
	if signf(la.y) != signf(lb.y) or signf(lb.y) != signf(lc.y):
		x_lo = 0.0
	var y_lo := minf(ya, minf(yb, yc))
	var qx := x_lo / (_w * HOLE.x)
	var qy := y_lo / (_h * HOLE.y)
	return _in_ring(qx, maxf(qy, 0.0)) or (qy < 0.42 and qx < 1.08)


func _cut_multimesh(mmi: MultiMeshInstance3D) -> void:
	var mm := mmi.multimesh
	var keep: Array[Transform3D] = []
	var items: Array = mmi.get_meta("items", [])
	for i in mm.instance_count:
		var tr: Transform3D = items[i] if i < items.size() else mm.get_instance_transform(i)
		var l := _local(tr.origin)
		var in_mouth := l.x > _tun.y - 14.0 and l.x < _tun.z + 14.0 and absf(l.y) < _w * HOLE.x * 1.25
		# Los bloques del pie al costado del túnel no se ven desde la pista (las
		# paredes del túnel los tapan) y pesan: fuera.
		var hidden := mmi.name.begins_with("Seracs") and l.x > _tun.y + 12.0 and l.x < _tun.z - 12.0
		if not in_mouth and not hidden:
			keep.append(tr)
	if keep.size() == mm.instance_count:
		return
	mm.instance_count = keep.size()
	for i in keep.size():
		mm.set_instance_transform(i, keep[i])
	mmi.set_meta("items", keep)


# ----------------------------------------------------------------- el túnel

## Los modelos (triángulos sueltos, en el orden en que Godot los dibuja) y su
## color de vértices.
static func model(model_name: String) -> Dictionary:
	if _models.has(model_name):
		return _models[model_name]
	var scene := load(FOLDER + model_name + ".glb") as PackedScene
	var node := scene.instantiate()
	var found := node.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (found[0] as MeshInstance3D).mesh
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var tv := PackedVector3Array()
	var tc := PackedColorArray()
	var count := idx.size() if not idx.is_empty() else verts.size()
	for i in count:
		var k := idx[i] if not idx.is_empty() else i
		tv.append(verts[k])
		tc.append(cols[k] if not cols.is_empty() else Color.BLACK)
	node.free()
	var m := {"verts": tv, "colors": tc}
	_models[model_name] = m
	return m


static func count(prefix: String) -> int:
	var n := 0
	while ResourceLoader.exists(FOLDER + "%s_%d.glb" % [prefix, n]):
		n += 1
	return n


## Las bocas, los tramos del medio (cada uno distinto del anterior, a veces
## dado vuelta o espejado) y los marcos de afuera.
func _build_tunnel() -> void:
	var a := _tun.y
	var b := _tun.z
	var length := b - a
	var mouth := minf(MOUTH, length * 0.5)
	var middle := length - mouth * 2.0
	var n := int(roundf(middle / SEGMENT))
	if n == 0 and middle > 0.5:
		mouth = length * 0.5
		middle = 0.0
	var mouth_n := count("mouth")
	var tunnel_n := count("tunnel")
	var face_n := count("face")
	# Boca de entrada (se abre hacia atrás) y de salida (hacia adelante).
	_bend(model("mouth_%d" % rng.randi_range(0, mouth_n - 1)), a, mouth, false, false)
	_bend(model("mouth_%d" % rng.randi_range(0, mouth_n - 1)), b, -mouth, true, false)
	var last := -1
	for k in n:
		var v := rng.randi_range(0, tunnel_n - 1)
		if v == last:
			v = (v + 1 + rng.randi_range(0, tunnel_n - 2)) % tunnel_n
		last = v
		var seg := middle / n
		_bend(model("tunnel_%d" % v), a + mouth + seg * k, seg, rng.randf() < 0.5, rng.randf() < 0.5)
	_frame(model("face_%d" % rng.randi_range(0, face_n - 1)), a, false)
	_frame(model("face_%d" % rng.randi_range(0, face_n - 1)), b, true)


## Un tramo doblado por la pista: empieza en `s0` y mide `length` m (si es
## negativo va para atrás: la boca de salida). `flip_x`: espejado; `reverse`:
## dado vuelta a lo largo.
func _bend(m: Dictionary, s0: float, length: float, flip_x: bool, reverse: bool) -> void:
	var src: PackedVector3Array = m.verts
	var data: PackedColorArray = m.colors
	# Espejar o dar vuelta da vuelta las caras: se ordenan al revés.
	var swap := (flip_x != reverse) != (length < 0.0)
	# Sobre la pista (con un metro de más) el techo no baja del del mapa: el
	# hombro del arco y el relieve a veces se acercan un poco.
	var lane := course.half_width + Course.EDGE_MARGIN + 1.0
	for i in range(0, src.size(), 3):
		var p: Array[Vector3] = []
		var ss := PackedFloat32Array()
		var xs := PackedFloat32Array()
		for k in 3:
			var v := src[i + k]
			var t := -v.z
			if reverse:
				t = 1.0 - t
			var s := s0 + t * length
			var x := (-v.x if flip_x else v.x) * _w
			var y := v.y * _h
			if absf(x) < lane and y > _h * 0.5:
				y = maxf(y, _h + 0.3)
			p.append(_at(s, x, y))
			ss.append(s)
			xs.append(x)
		if swap:
			var tmp := p[1]
			p[1] = p[2]
			p[2] = tmp
		var mid := (p[0] + p[1] + p[2]) / 3.0
		var s_mid := (ss[0] + ss[1] + ss[2]) / 3.0
		var x_mid := (xs[0] + xs[1] + xs[2]) / 3.0
		var normal := (p[2] - p[0]).cross(p[1] - p[0]).normalized()
		var d := data[i]
		_inner_face(p[0], p[1], p[2], normal, s_mid, d.r, d.g)
		# De dónde puede colgar un carámbano: techo casi chato que mira abajo.
		if normal.y < -0.82 and mid.y > _h * 1.02:
			_hangs.append([mid, x_mid, s_mid])


## El marco de afuera de una boca: rígido (no se dobla), con los colores del
## hielo tal cual. `back`: la boca de salida (mira para adelante).
func _frame(m: Dictionary, s: float, back: bool) -> void:
	var c := _at(s, 0.0, 0.0)
	var i := clampi(int(s - _s0), 0, _ns.size() - 1)
	var side := _ns[i] * (-1.0 if back else 1.0)
	var out := Vector3.UP.cross(_ns[i]) * (1.0 if back else -1.0)
	var depth := _h * 0.95
	var src: PackedVector3Array = m.verts
	var cols: PackedColorArray = m.colors
	for k in range(0, src.size(), 3):
		var p: Array[Vector3] = []
		for j in 3:
			var v := src[k + j]
			p.append(c + side * v.x * _w + Vector3.UP * v.y * _h + out * v.z * depth)
		var n := (p[2] - p[0]).cross(p[1] - p[0]).normalized()
		for j in 3:
			_fv.append(p[j])
			_fn.append(n)
			_fc.append(cols[k + j])


## Cuánto se acerca a una boca (m a lo largo, 0 en la boca) y hacia dónde
## queda esa boca.
func _to_mouth(s: float) -> Array:
	var da := s - _tun.y
	var db := _tun.z - s
	if da < db:
		return [maxf(da, 0.0), -_forward(s)]
	return [maxf(db, 0.0), _forward(s)]


## Una cara de adentro con su luz: el hielo más hondo abajo y más claro
## arriba; la luz de las bocas (se apaga a los pocos metros), el hielo fino
## que brilla, los huecos más oscuros y el agua que tiñe desde abajo. Cada
## cara un poco distinta (facetas).
func _inner_face(a: Vector3, b: Vector3, c: Vector3, n: Vector3, s: float, thin: float, deep: float) -> void:
	var mid := (a + b + c) / 3.0
	var mouth := _to_mouth(s)
	var dist: float = mouth[0]
	var toward: Vector3 = mouth[1]
	for sky in _skylights:
		var d2 := Vector2(mid.x - sky.x, mid.z - sky.z).length()
		if mid.y > _h * 0.7:
			thin = maxf(thin, clampf(1.6 - d2 / 8.0, 0.0, 1.0))
	var h := clampf(mid.y / (_h * 1.5), 0.0, 1.0)
	var albedo := DEEP.lerp(MID, smoothstep(0.0, 0.5, h)).lerp(HIGH, smoothstep(0.5, 1.0, h))
	var day := exp(-dist / 12.0)
	var facing := maxf(n.dot(toward), 0.0)
	var lum := 0.8 + 0.22 * n.dot(KEY.normalized()) + rng.randf_range(-0.07, 0.07)
	var col := albedo * lum
	col = col.lerp(DAYLIGHT, day * (0.25 + 0.55 * facing))
	col = col.lerp(THIN, clampf(thin * 1.1, 0.0, 0.9))
	col = col.darkened(0.45 * deep)
	var glow := 0.28 * pow(1.0 - clampf(mid.y / _h, 0.0, 1.0), 2.0) * (0.45 + 0.55 * maxf(-n.y, 0.0) + 0.3 * (1.0 - absf(n.y)))
	var lin := col.srgb_to_linear()
	for v: Vector3 in [a, b, c]:
		_iv.append(v)
		_in.append(n)
		_ic.append(lin)
		_iu.append(Vector2(glow, 0.0))


## Carámbanos colgando del techo, más o menos cada 3 m. Sobre la pista nunca
## bajan del techo del mapa (`ceiling`); arriba de las paredes, más largos.
func _add_icicles() -> void:
	var n := count("icicle")
	if n == 0 or _hangs.is_empty():
		return
	_hangs.sort_custom(func(p: Array, q: Array) -> bool: return float(p[2]) < float(q[2]))
	var lane := course.half_width + Course.EDGE_MARGIN
	var last := -INF
	for spot in _hangs:
		var s: float = spot[2]
		if s - last < rng.randf_range(3.0, 6.0) or rng.randf() < 0.3:
			continue
		var at: Vector3 = spot[0]
		var x: float = absf(spot[1])
		var length := _h * rng.randf_range(0.14, 0.4)
		var width := clampf(length * rng.randf_range(0.6, 0.85), 1.1, 3.6)
		var spread := width * 0.6
		if x - spread < lane + 0.4:
			# Sobre la pista (o casi): que la punta quede arriba del techo del mapa.
			length = minf(length, at.y - _h - 0.4)
			if length < 0.9:
				continue
		else:
			length = minf(length * 1.6, at.y - 2.0)
		last = s
		var m := model("icicle_%d" % rng.randi_range(0, n - 1))
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3(width, length, width))
		_item(m, Transform3D(basis, at + Vector3.UP * 0.25 * width), s, 1.0, 0.45)
		icicles += 1


## Montículos al pie de las paredes (lo que goteó y se juntó), de a ratos.
func _add_stubs() -> void:
	var n := count("stub")
	if n == 0:
		return
	var lane := course.half_width + Course.EDGE_MARGIN
	for side: float in [-1.0, 1.0]:
		var s := _tun.y + rng.randf_range(4.0, 12.0)
		while s < _tun.z - 4.0:
			var r := rng.randf_range(1.6, 3.2)
			var x := maxf(_w * 1.0, lane + 0.8 + r) * side
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3(r, r * rng.randf_range(0.6, 1.1), r))
			_item(model("stub_%d" % rng.randi_range(0, n - 1)), Transform3D(basis, _at(s, x, -0.2)), s, 0.5)
			s += rng.randf_range(9.0, 22.0)


## Columnas de hielo pegadas a la pared (del agua al techo), de a ratos y de
## los dos lados. Gruesas abajo y arriba, finas al medio; nunca en la pista.
func _add_pillars() -> void:
	var n := count("pillar")
	if n == 0:
		return
	var lane := course.half_width + Course.EDGE_MARGIN
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var s := _tun.y + MOUTH + rng.randf_range(4.0, 20.0)
	while s < _tun.z - MOUTH - 4.0:
		var wide := _h * rng.randf_range(0.6, 0.85)
		var x := maxf(_w * 0.98, lane + 0.6 + 0.3 * wide) * side
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(Vector3(wide, _h * 1.05, wide))
		_item(model("pillar_%d" % rng.randi_range(0, n - 1)), Transform3D(basis, _at(s, x, 0.0)), s, 0.6)
		side = -side
		s += rng.randf_range(30.0, 55.0)


## Algo de adentro (carámbano, montículo, columna), con la misma luz que las paredes.
## El rojo de sus vértices dice cuánto brilla (las puntas finas).
func _item(m: Dictionary, tr: Transform3D, s: float, glint: float = 1.0, bright: float = 0.0) -> void:
	var src: PackedVector3Array = m.verts
	var data: PackedColorArray = m.colors
	# Lo que asoma sobre la pista (con medio metro de más) por abajo del techo
	# del mapa se corre hasta el borde: el capitel de una columna ancha, la
	# punta de un carámbano de costado.
	var center := _at(s, 0.0, 0.0)
	var side := _ns[clampi(int(s - _s0), 0, _ns.size() - 1)]
	var lane := course.half_width + Course.EDGE_MARGIN + 0.5
	var pts := PackedVector3Array()
	for v in src:
		var p := tr * v
		var x := (p - center).dot(side)
		if absf(x) < lane and p.y < _h + 0.3 and p.y > 0.5:
			p += side * (signf(x) * lane - x)
		pts.append(p)
	for i in range(0, src.size(), 3):
		var a := pts[i]
		var b := pts[i + 1]
		var c := pts[i + 2]
		var normal := (c - a).cross(b - a).normalized()
		_inner_face(a, b, c, normal, s, maxf(data[i].r * glint, bright), 0.0)


func _finish(root: Node3D) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _iv
	arr[Mesh.ARRAY_NORMAL] = _in
	arr[Mesh.ARRAY_COLOR] = _ic
	arr[Mesh.ARRAY_TEX_UV] = _iu
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("glow", glow_color())
	mat.set_shader_parameter("day", lerpf(1.0, 0.4, DayTime.darkness(course)))
	mesh.surface_set_material(0, mat)
	var inside := MeshInstance3D.new()
	inside.name = "Rock"
	inside.mesh = mesh
	# Su sombra (de los dos lados) deja adentro en sombra al surfista y al agua.
	inside.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	root.add_child(inside)
	triangles = _iv.size() / 3
	if not _fv.is_empty():
		var farr := []
		farr.resize(Mesh.ARRAY_MAX)
		farr[Mesh.ARRAY_VERTEX] = _fv
		farr[Mesh.ARRAY_NORMAL] = _fn
		farr[Mesh.ARRAY_COLOR] = _fc
		var fmesh := ArrayMesh.new()
		fmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, farr)
		fmesh.surface_set_material(0, IceLook.material())
		var frames := MeshInstance3D.new()
		frames.name = "Mouths"
		frames.mesh = fmesh
		root.add_child(frames)
		triangles += _fv.size() / 3


## Lo más bajo de la cueva (adentro, los marcos de las bocas y la masa) por
## encima de la pista, entre las bocas: tiene que quedar arriba del techo del
## mapa (`ceiling`). INF si no hay nada. Para los tests (tarda un poco).
func lowest_over_track(root: Node3D) -> float:
	var lane := course.half_width + Course.EDGE_MARGIN
	var lists: Array[PackedVector3Array] = [_iv, _fv]
	for mi in root.find_children("Ice", "MeshInstance3D", true, false):
		lists.append((mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var low := INF
	for t in tunnels:
		_tun = t
		_make_frames(t.x - 30.0, t.w + 30.0)
		for arr in lists:
			for i in range(0, arr.size() - 2, 3):
				for p: Vector3 in [arr[i], arr[i + 1], arr[i + 2], (arr[i] + arr[i + 1] + arr[i + 2]) / 3.0]:
					if p.y >= low or p.y > _h + 6.0:
						continue
					var l := _local(p)
					if l.x > t.x - 2.0 and l.x < t.w + 2.0 and absf(l.y) < lane:
						low = p.y
	return low


## El color del agua y la luz de adentro: el del mapa, o celeste hielo si
## dejó el de siempre (turquesa, de las cuevas de roca).
func glow_color() -> Color:
	if piece.glow_color.is_equal_approx(Color("2fe3c8")):
		return ICE_GLOW
	return piece.glow_color


## Los agujeros del techo (skylights del mapa): ahí el hielo es fino y brilla.
func set_skylights(points: PackedVector2Array) -> void:
	for p in points:
		_skylights.append(Vector3(p.x, 0.0, p.y))


## La masa: un glaciar que se arma con una figura ya calculada y no se anota
## como tierra (no tapa el agua de la pista ni tira al que pasa: el túnel la
## atraviesa).
class Mass extends GlacierPiece:
	func setup(poly: PackedVector2Array, p_seed: int) -> void:
		_outline = poly
		_lo = poly[0]
		_hi = poly[0]
		for p in poly:
			_lo = _lo.min(p)
			_hi = _hi.max(p)
		shape_seed = p_seed
		_rng.seed = p_seed
		for g in Geometry2D.offset_polygon(_outline, -maxf(shore_width, 0.5)):
			if g.size() >= 3 and not Geometry2D.is_polygon_clockwise(g):
				_foot.append(g)

	## Como el del glaciar, y además anota las posiciones en el nodo (para
	## sacar después los trozos de las bocas).
	func _add_multi(root: Node3D, node_name: String, model: String, items: Array, shadows: bool) -> void:
		super._add_multi(root, node_name, model, items, shadows)
		var node := root.get_node_or_null(node_name)
		if node != null:
			node.set_meta("items", items.duplicate())
