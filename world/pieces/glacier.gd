class_name GlacierPiece
extends MapPiece
## Glaciar dibujado como figura (puntos y manijas Bézier, como la pista): una
## orilla baja de nieve (una repisa de hielo que apenas asoma del agua) y, más
## adentro, paredes de hielo facetadas con nieve arriba. Según la altura es
## una isla de hielo chata (con público), un glaciar o una montaña de fondo.
## Se choca como una isla: subirse al hielo tira al surfista.
##
## Cómo se arma, para cualquier figura y sin que pese (una sola malla de
## caras planas, con el color en los vértices: ver IceLook):
## - La orilla: nieve entre el borde y el pie de la pared, y un borde a pique
##   con un escalón de hielo al ras del agua.
## - La pared: desde el pie, tiras de caras grandes hacia adentro y hacia
##   arriba, en tres escalones (el frente casi a pique, el hombro y la entrada
##   a la meseta). La altura cambia por bloques de unos metros (bajo, medio,
##   alto), así la pared tiene columnas, como un glaciar que se va partiendo.
## - La meseta: nieve con lomas suaves.
## - Encima van trozos hechos con Blender (tools/models/ice.py), repetidos con
##   MultiMesh: bloques al pie de la pared, agujas arriba y placas que flotan
##   en el agua de alrededor.
## - Del lado que no da a la pista y de lejos, todo más simple.

const REQUIRED := ["shape"]

## Público automático: hay gente si la orilla queda a menos de estos metros
## del borde de la pista; más lejos, nadie (no se ve y pesa).
const CROWD_NEAR := 20.0

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Glaciar", "place": "shape", "solid": true, "what": "un glaciar",
	"hint": "Dibujá la figura del glaciar como la pista (clic: punto, arrastrar: curva) y cerrala tocando el primer punto. Cerca de la pista es una isla de hielo; lejos y alto, un glaciar de fondo.",
	"fields": {
		"height": {"label": "Altura", "kind": "level",
			"options": [[0, "Chata (isla de hielo)"], [7, "Baja"], [15, "Normal"], [28, "Alta"], [50, "Montaña"]]},
		"shore_width": {"label": "Orilla de nieve", "kind": "level", "options": [[2, "Angosta"], [5, "Normal"], [9, "Ancha"], [14, "Muy ancha"]]},
		"spires": {"label": "Agujas de hielo", "kind": "level", "options": [[0, "Ninguna"], [1, "Algunas"], [2.5, "Muchas"]]},
		"crowd": {"label": "Público en la orilla", "kind": "numbool", "auto_near": CROWD_NEAR},
		"shape_seed": {"label": "Variante", "kind": "variant"},
	},
}

## Contorno visto desde arriba: [[x, z], {"p": [x, z], "in": [..], "out": [..]}, ...].
var shape: Array = []
## Alto de la pared de hielo (m). 0 = una isla de hielo chata, con lomas de nieve.
var height: float = 15.0
## Ancho de la orilla de nieve antes de la pared (m).
var shore_width: float = 5.0
## Agujas de hielo arriba: 0 = ninguna, 1 = algunas, más = muchas.
var spires: float = 1.0
## Público en la orilla del lado de la pista (gente abrigada y pingüinos):
## 1 = normal, 0 = nadie, 2 = el doble. -1 (lo que queda si el mapa no lo
## dice) = automático: hay público si está cerca de la pista (CROWD_NEAR).
var crowd: float = -1.0
var shape_seed: int = 1

## Altura de la orilla de nieve sobre el agua (m).
const SHELF_Y := 0.6
## Hasta dónde baja el borde de la orilla bajo el agua.
const SHELF_BOTTOM := -2.4
## Distancia de la orilla a la que tira al surfista (m). El borde es a pique
## (no entra al agua como una playa).
const SHORE := 0.8
## Las que están a más de esto de las corcheras no se chocan nunca.
const SOLID_MARGIN := 4.0
## Cada cuántos metros hay un punto en el borde, cerca y lejos de la pista.
const STEP_NEAR := 3.0
const STEP_FAR := 6.0
## Lejos de la pista (m): más simple (menos puntos, sin sombra, sin placas).
const FAR := 70.0
## Tamaño de los bloques en que cambia la altura de la pared (m).
const COLUMN := 13.0

var _outline := PackedVector2Array()
var _lo := Vector2.ZERO
var _hi := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _cut_away: bool = false
var _solid: bool = true
var _gap: float = 0.0
var _track_pts := PackedVector2Array()
## El borde de adentro de la orilla (donde empieza la pared): una o más figuras.
var _foot: Array[PackedVector2Array] = []
## Para los tests y las mediciones: triángulos de la malla y trozos puestos.
var _triangles: int = 0
var _chunks: int = 0


## Antes de construir: la forma. Si algún corte (IslandSplitPiece) lo cruza,
## queda partido en dos glaciares con un canal de agua en el medio.
func prepare(course: Course) -> void:
	if _outline.is_empty():
		var bez := BezierShape.parse(shape)
		if not bez.is_valid():
			return
		var parts := IslandSplitPiece.cut(bez.polygon(4.0), course.pieces)
		if parts.is_empty():
			_cut_away = true
			return
		_outline = parts[0]
		for k in range(1, parts.size()):
			var twin := GlacierPiece.new()
			twin.type = type
			twin.apply(to_dict())
			twin.shape_seed = shape_seed * 13 + k
			twin._outline = parts[k]
			course.pieces.append(twin)
	_lo = _outline[0]
	_hi = _outline[0]
	for p in _outline:
		_lo = _lo.min(p)
		_hi = _hi.max(p)
	_rng.seed = shape_seed
	for g in Geometry2D.offset_polygon(_outline, -maxf(shore_width, 0.5)):
		if g.size() >= 3 and not Geometry2D.is_polygon_clockwise(g):
			_foot.append(g)
	course.register("ground", self)


func blocks_track(samples: PackedVector2Array) -> Variant:
	var bez := BezierShape.parse(shape)
	if not bez.is_valid():
		return null
	var poly := bez.polygon(4.0)
	for q in samples:
		if Geometry2D.is_point_in_polygon(q, poly):
			return q
	return null


## La figura vista desde arriba (vacía si un corte se lo comió).
func outline() -> PackedVector2Array:
	return _outline


## Altura del hielo en un punto (-INF si ahí no hay glaciar): la orilla, o la
## meseta más adentro.
func ground_y(p: Vector2) -> float:
	if _outline.is_empty() or not Geometry2D.is_point_in_polygon(p, _outline):
		return -INF
	return maxf(height, SHELF_Y) if on_wall(p) else SHELF_Y


## true si el punto está pared adentro (no en la orilla de nieve).
func on_wall(p: Vector2) -> bool:
	if height <= 0.5:
		return false
	for g in _foot:
		if Geometry2D.is_point_in_polygon(p, g):
			return true
	return false


func build(course: Course) -> void:
	if _outline.is_empty():
		if not _cut_away:
			push_error("glacier: la figura necesita al menos 3 puntos")
		return
	_sample_track(course.track)
	_gap = track_gap(course)
	_solid = _touches_track(course)
	var root := Node3D.new()
	root.name = "Glacier"
	course.add_child(root, true)
	var far := _gap > FAR
	var mi := MeshInstance3D.new()
	mi.name = "Ice"
	mi.mesh = _mesh(STEP_FAR if far else STEP_NEAR)
	# Sin sombra propia: una pared tan alta dejaría media pista a oscuras (el
	# agua en sombra se ve gris). La de los bloques del pie alcanza.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_add_chunks(root, course, far)
	# El público (gente abrigada y pingüinos) en la orilla que da a la pista.
	PolarCrowd.build(root, course, self)


## true si (x, z) está sobre el glaciar (con el borde que se choca).
func covers(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if p.x < _lo.x - SHORE or p.y < _lo.y - SHORE or p.x > _hi.x + SHORE or p.y > _hi.y + SHORE:
		return false
	return Geometry2D.is_point_in_polygon(p, _outline) or BezierShape.distance_to_edge(_outline, p) < SHORE


## Subirse al hielo: se cae y queda afuera, en el agua. Solo los glaciares que
## tocan la pista (o están a pocos metros de las corcheras).
func affect_rider(course: Course, rider: Rider) -> bool:
	if not _solid or not course.hazards_enabled or rider.is_fallen() or _outline.is_empty():
		return false
	if not covers(rider.position.x, rider.position.z):
		return false
	var p := Vector2(rider.position.x, rider.position.z)
	var q := _closest_edge_point(p)
	var out := _outward_at(q, p)
	var safe := q + out * (SHORE + 3.0)
	course.crash(rider, Vector3(safe.x, rider.position.y, safe.y))
	return true


## Cuánto público lleva: lo que dice el mapa, o en automático, 1 si está cerca
## de la pista y 0 si está lejos.
func crowd_amount(course: Course) -> float:
	if crowd >= 0.0:
		return crowd
	return 1.0 if track_gap(course) < CROWD_NEAR else 0.0


## Metros de la orilla al borde de la pista (0 si la toca o la tapa).
func track_gap(course: Course) -> float:
	if course.track == null or _outline.is_empty():
		return 0.0
	var best := INF
	for p in _outline:
		best = minf(best, absf(course.track.locate(Vector3(p.x, 0.0, p.y)).y) - course.half_width)
	return maxf(best, 0.0)


func _touches_track(course: Course) -> bool:
	if course.track == null:
		return true
	if _gap < SHORE + SOLID_MARGIN:
		return true
	for q in _track_pts:
		if Geometry2D.is_point_in_polygon(q, _outline):
			return true
	return false


func _sample_track(track: TrackSpace) -> void:
	_track_pts.clear()
	if track == null:
		return
	var n := maxi(int(track.length() / 10.0), 24)
	for i in n:
		var p := track.position_at(-PI + TAU * i / n)
		_track_pts.append(Vector2(p.x, p.z))


## Qué tan de frente a la pista queda un punto de la orilla: 1 si la pista
## está cerca, 0 si está lejos (del otro lado del glaciar).
func facing(p: Vector2) -> float:
	var best := INF
	for q in _track_pts:
		best = minf(best, p.distance_squared_to(q))
	return clampf(1.0 - (sqrt(best) - 30.0) / 60.0, 0.0, 1.0)


func _closest_edge_point(p: Vector2) -> Vector2:
	var best := _outline[0]
	var best_d := INF
	var n := _outline.size()
	for i in n:
		var q := Geometry2D.get_closest_point_to_segment(p, _outline[i], _outline[(i + 1) % n])
		var d := p.distance_squared_to(q)
		if d < best_d:
			best_d = d
			best = q
	return best


## Dirección hacia afuera del glaciar en un punto del borde.
func _outward_at(q: Vector2, from: Vector2) -> Vector2:
	var d := q - from
	if d.length() < 0.01:
		d = q - (_lo + _hi) * 0.5
	d = d.normalized()
	if not Geometry2D.is_point_in_polygon(q - d * 0.5, _outline):
		d = -d
	return d


# ------------------------------------------------------------------- malla

## La figura con puntos cada `step` metros como mucho.
static func _resample(poly: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var parts := maxi(1, ceili(a.distance_to(b) / step))
		for k in parts:
			out.append(a.lerp(b, float(k) / parts))
	return out


## Normal hacia afuera de cada punto de un contorno.
static func _normals(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var t := (poly[(i + 1) % n] - poly[(i - 1 + n) % n]).normalized()
		var nr := Vector2(t.y, -t.x)
		if Geometry2D.is_point_in_polygon(poly[i] + nr * 0.3, poly):
			nr = -nr
		out.append(nr)
	return out


## Los escalones de la pared, desde el pie hacia adentro: cuánto más adentro
## queda cada uno (m) y qué parte de la altura le toca (de, a). El primero es
## el frente (casi a pique), después el hombro y la entrada a la meseta.
func _tiers() -> Array:
	var h := height
	return [
		[1.2 + 0.04 * h, 0.5, 0.72],
		[3.0 + 0.13 * h, 0.78, 0.96],
		[6.0 + 0.3 * h, 0.96, 1.06],
	]


## Toda la malla del glaciar: la orilla (con su borde a pique bajo el agua),
## la pared (tiras de caras grandes, por escalones) y la meseta. Caras planas,
## con el color en los vértices (IceLook).
func _mesh(step: float) -> ArrayMesh:
	var blocks := FastNoiseLite.new()
	blocks.seed = shape_seed
	blocks.noise_type = FastNoiseLite.TYPE_CELLULAR
	blocks.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	blocks.frequency = 1.0 / COLUMN
	var soft := FastNoiseLite.new()
	soft.seed = shape_seed + 7
	soft.frequency = 0.03
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangles = 0
	var top := maxf(height * 1.1, SHELF_Y + 1.6)
	var flat := height <= 0.5
	var edge := _resample(_outline, step)
	var edge_n := _normals(edge)

	# La orilla de nieve: entre el borde y el pie de la pared (o toda la
	# figura, si es una isla chata), apenas ondulada.
	var pts := PackedVector2Array()
	var ys := PackedFloat32Array()
	for p in edge:
		pts.append(p)
		ys.append(SHELF_Y)
	if shore_width > 3.5 or flat:
		for g in Geometry2D.offset_polygon(_outline, -minf(shore_width, 6.0) * 0.5):
			for p in _resample(g, step * 1.5):
				pts.append(p + Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)))
				ys.append(SHELF_Y + _rng.randf_range(0.05, 0.45))
	var feet: Array[PackedVector2Array] = []
	if flat:
		# Lomas de nieve: puntos sueltos adentro.
		_scatter(pts, ys, [_outline] as Array[PackedVector2Array], maxf(step * 1.6, 5.0), 3.0, func(p: Vector2) -> float:
			var dome := 0.5 + 0.5 * soft.get_noise_2d(p.x * 2.0, p.y * 2.0)
			return SHELF_Y + 0.15 + 2.6 * dome * dome + _rng.randf_range(0.0, 0.3))
	else:
		for g in _foot:
			var ring := _resample(g, step * 1.25)
			if ring.size() < 4:
				continue
			feet.append(ring)
			for p in ring:
				pts.append(p)
				ys.append(SHELF_Y + 0.05)
	_delaunay(st, pts, ys, [_outline] as Array[PackedVector2Array], feet, top, true)

	# La pared: desde cada pie, tiras de caras hacia adentro y hacia arriba.
	var plateau: Array[PackedVector2Array] = []
	var plateau_y: Array[PackedFloat32Array] = []
	for foot in feet:
		var lower := foot
		var lower_y := PackedFloat32Array()
		lower_y.resize(foot.size())
		lower_y.fill(SHELF_Y + 0.05)
		var reach := _inradius(foot)
		var normals := _normals(foot)
		var k := 0
		for tier in _tiers():
			var d := minf(float(tier[0]), reach * (0.3 + 0.25 * k))
			var upper := _inset(foot, normals, d)
			var upper_y := PackedFloat32Array()
			for i in upper.size():
				# Por bloques: tres alturas (bajo, medio, alto), así la pared
				# tiene columnas y no dientes.
				var u := snappedf(0.5 + 0.5 * blocks.get_noise_2d(foot[i].x, foot[i].y), 0.5)
				upper_y.append(height * lerpf(float(tier[1]), float(tier[2]), u) + _rng.randf_range(-0.25, 0.25))
			for i in foot.size():
				var j := (i + 1) % foot.size()
				var a0 := Vector3(lower[i].x, lower_y[i], lower[i].y)
				var b0 := Vector3(lower[j].x, lower_y[j], lower[j].y)
				var a1 := Vector3(upper[i].x, upper_y[i], upper[i].y)
				var b1 := Vector3(upper[j].x, upper_y[j], upper[j].y)
				# Adentro del hielo: debajo del borde de arriba (que está más
				# adentro que el de abajo), a la altura del de abajo.
				var inside := (a1 + b1) * 0.5
				var back := (normals[i] + normals[j]).normalized() * 0.6
				inside = Vector3(inside.x - back.x, minf(a0.y, b0.y) - 0.5, inside.z - back.y)
				# La diagonal, para un lado o para el otro (así no se repite).
				if _rng.randf() < 0.5:
					_face(st, a0, b0, b1, top, k == 2, inside)
					_face(st, a0, b1, a1, top, k == 2, inside)
				else:
					_face(st, a0, b0, a1, top, k == 2, inside)
					_face(st, b0, b1, a1, top, k == 2, inside)
			lower = upper
			lower_y = upper_y
			k += 1
		plateau.append(lower)
		plateau_y.append(lower_y)

	# La meseta de nieve: el último anillo de cada pared y puntos sueltos adentro.
	for k in plateau.size():
		var ring := plateau[k]
		var mp := PackedVector2Array()
		var my := PackedFloat32Array()
		for i in ring.size():
			mp.append(ring[i])
			my.append(plateau_y[k][i])
		_scatter(mp, my, [ring] as Array[PackedVector2Array], clampf(height * 0.6, step * 1.6, 16.0), 2.5, func(p: Vector2) -> float:
			var dome := 0.5 + 0.5 * soft.get_noise_2d(p.x, p.y)
			return height * (1.02 + 0.2 * dome) + _rng.randf_range(-0.3, 0.3))
		_delaunay(st, mp, my, [ring] as Array[PackedVector2Array], [] as Array[PackedVector2Array], top, true)

	# El borde de la orilla: a pique, con un escalón de hielo al ras del agua.
	var n := edge.size()
	for i in n:
		var j := (i + 1) % n
		var a0 := Vector3(edge[i].x, SHELF_Y, edge[i].y)
		var b0 := Vector3(edge[j].x, SHELF_Y, edge[j].y)
		var a1 := Vector3(edge[i].x + edge_n[i].x * 0.35, 0.08, edge[i].y + edge_n[i].y * 0.35)
		var b1 := Vector3(edge[j].x + edge_n[j].x * 0.35, 0.08, edge[j].y + edge_n[j].y * 0.35)
		var a2 := Vector3(edge[i].x - edge_n[i].x * 0.5, SHELF_BOTTOM, edge[i].y - edge_n[i].y * 0.5)
		var b2 := Vector3(edge[j].x - edge_n[j].x * 0.5, SHELF_BOTTOM, edge[j].y - edge_n[j].y * 0.5)
		var back := (edge_n[i] + edge_n[j]).normalized() * 2.5
		var inside := Vector3((a0.x + b0.x) * 0.5 - back.x, -0.8, (a0.z + b0.z) * 0.5 - back.y)
		_face(st, a0, b0, b1, top, false, inside)
		_face(st, a0, b1, a1, top, false, inside)
		_face(st, a1, b1, b2, top, false, inside)
		_face(st, a1, b2, a2, top, false, inside)
	st.set_material(IceLook.material())
	return st.commit()


## Puntos sueltos adentro de `rings` (a más de `margin` del borde), uno por
## celda de `grid` metros, con la altura que da `height_at`.
func _scatter(pts: PackedVector2Array, ys: PackedFloat32Array, rings: Array[PackedVector2Array], grid: float, margin: float,
		height_at: Callable) -> void:
	var lo := rings[0][0]
	var hi := rings[0][0]
	for g in rings:
		for p in g:
			lo = lo.min(p)
			hi = hi.max(p)
	var x := lo.x
	while x < hi.x:
		var z := lo.y
		while z < hi.y:
			var p := Vector2(x + _rng.randf_range(0.15, 0.85) * grid, z + _rng.randf_range(0.15, 0.85) * grid)
			z += grid
			for g in rings:
				if Geometry2D.is_point_in_polygon(p, g) and BezierShape.distance_to_edge(g, p) > margin:
					pts.append(p)
					ys.append(height_at.call(p))
					break
		x += grid


## Triángulos (Delaunay) entre los puntos: se quedan los que caen adentro de
## alguna figura de `inside` y afuera de todas las de `holes`.
func _delaunay(st: SurfaceTool, pts: PackedVector2Array, ys: PackedFloat32Array, inside: Array[PackedVector2Array],
		holes: Array[PackedVector2Array], top: float, snow: bool) -> void:
	if pts.size() < 3:
		return
	var tris := Geometry2D.triangulate_delaunay(pts)
	for t in range(0, tris.size(), 3):
		var ia := tris[t]
		var ib := tris[t + 1]
		var ic := tris[t + 2]
		var c2 := (pts[ia] + pts[ib] + pts[ic]) / 3.0
		var ok := false
		for g in inside:
			if Geometry2D.is_point_in_polygon(c2, g):
				ok = true
				break
		for g in holes:
			if ok and Geometry2D.is_point_in_polygon(c2, g):
				ok = false
		if not ok:
			continue
		_face(st, Vector3(pts[ia].x, ys[ia], pts[ia].y), Vector3(pts[ib].x, ys[ib], pts[ib].y),
			Vector3(pts[ic].x, ys[ic], pts[ic].y), top, snow)


## El anillo corrido `d` metros hacia adentro, punto por punto (la misma
## cantidad de puntos: así la pared es una tira). Si al correrlo se cruza
## (una figura muy angosta), se corre menos.
func _inset(ring: PackedVector2Array, normals: PackedVector2Array, d: float) -> PackedVector2Array:
	for k: float in [1.0, 0.6, 0.35, 0.15]:
		var out := PackedVector2Array()
		for i in ring.size():
			out.append(ring[i] - normals[i] * d * k * _rng.randf_range(0.8, 1.2))
		# Un poco más suave que el de abajo: sin picos hacia adentro.
		var smooth := PackedVector2Array()
		for i in out.size():
			smooth.append(out[i] * 0.6 + (out[(i + 1) % out.size()] + out[(i - 1 + out.size()) % out.size()]) * 0.2)
		if not Geometry2D.triangulate_polygon(smooth).is_empty():
			return smooth
	return ring.duplicate()


## Más o menos, lo más lejos del borde que se puede estar adentro de la
## figura (m): para que los escalones de la pared entren.
func _inradius(ring: PackedVector2Array) -> float:
	var lo := ring[0]
	var hi := ring[0]
	for p in ring:
		lo = lo.min(p)
		hi = hi.max(p)
	var best := 0.0
	for ix in 7:
		for iz in 7:
			var p := Vector2(lerpf(lo.x, hi.x, (ix + 0.5) / 7.0), lerpf(lo.y, hi.y, (iz + 0.5) / 7.0))
			if Geometry2D.is_point_in_polygon(p, ring):
				best = maxf(best, BezierShape.distance_to_edge(ring, p))
	return maxf(best, 1.0)


## Una cara plana. `inside`: un punto de adentro del hielo, detrás de la cara
## (la cara mira para el otro lado); sin `inside`, la cara mira para arriba.
## `snow`: nieve si no es muy empinada; si no, hielo (más hondo cerca del
## agua, con algunas caras más azules: vetas).
func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, top: float, snow: bool = false, inside: Vector3 = Vector3.INF) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.000001:
		return
	n = n.normalized()
	var facing_ok := n.y >= 0.0
	if inside != Vector3.INF:
		var away := n.dot((a + b + c) / 3.0 - inside)
		if absf(away) > 0.02:
			facing_ok = away > 0.0
	if not facing_ok:
		n = -n
	# Godot dibuja las caras que se ven girando como el reloj: se ordenan los
	# vértices para que la cara se vea del lado al que mira.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	var jitter := _rng.randf_range(-1.0, 1.0)
	var snowy := snow and n.y > 0.5
	var vein := not snowy and _rng.randf() < 0.14
	for v: Vector3 in [a, b, c]:
		var col: Color
		if snowy:
			col = IceLook.snow(clampf((1.0 - n.y) * 3.5, 0.0, 0.7) + 0.3 * (jitter * 0.5 + 0.5))
		else:
			col = IceLook.ice(clampf((v.y - 0.2) / top, 0.0, 1.0) * 0.8, jitter * 1.5)
			if vein:
				col = col.lerp(IceLook.vertex(IceLook.ICE_BLUE, 1.0), 0.6)
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(v)
	_triangles += 1


# ------------------------------------------------------------------ trozos

## Trozos hechos con Blender, repetidos: bloques al pie de la pared (del lado
## de la pista), agujas arriba y placas que flotan alrededor.
func _add_chunks(root: Node3D, course: Course, far: bool) -> void:
	_chunks = 0
	var serac_n := IceModels.count("serac")
	var spire_n := IceModels.count("spire")
	var floe_n := IceModels.count("floe")
	if height > 3.0 and serac_n > 0:
		var lists: Array = []
		for k in serac_n:
			lists.append([] as Array[Transform3D])
		for g in _foot:
			var ring := _resample(g, 9.0 if not far else 16.0)
			var normals := _normals(ring)
			for i in ring.size():
				var p := ring[i]
				var f := facing(p)
				if _rng.randf() > 0.12 + 0.3 * f:
					continue
				var out := normals[i]
				var h := height * _rng.randf_range(0.25, 0.5)
				var w := _rng.randf_range(0.9, 1.5) * clampf(height / 12.0, 0.7, 1.8)
				var at := p - out * _rng.randf_range(0.4, 1.4)
				# El frente del modelo (-Z) mira hacia afuera.
				var basis := Basis(Vector3.UP, atan2(-out.x, -out.y) + _rng.randf_range(-0.3, 0.3)).scaled_local(Vector3(w, h, w))
				(lists[_rng.randi() % serac_n] as Array[Transform3D]).append(Transform3D(basis, Vector3(at.x, SHELF_Y - 0.1, at.y)))
		for k in serac_n:
			_add_multi(root, "Seracs%d" % k, "serac_%d" % k, lists[k], not far)
	if height > 6.0 and spires > 0.0 and spire_n > 0:
		var lists: Array = []
		for k in spire_n:
			lists.append([] as Array[Transform3D])
		var area := absf(_area(_outline))
		var count := int(clampf(area / 900.0, 1.0, 10.0) * spires * (0.5 if far else 1.0))
		var tries := 0
		while count > 0 and tries < 200:
			tries += 1
			var p := Vector2(_rng.randf_range(_lo.x, _hi.x), _rng.randf_range(_lo.y, _hi.y))
			if not _deep_inside(p, shore_width + 4.0 + 0.25 * height):
				continue
			var h := height * _rng.randf_range(0.35, 0.8)
			var w := h * _rng.randf_range(0.8, 1.2)
			var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled_local(Vector3(w, h, w))
			(lists[_rng.randi() % spire_n] as Array[Transform3D]).append(Transform3D(basis, Vector3(p.x, height * 0.92, p.y)))
			count -= 1
		for k in spire_n:
			_add_multi(root, "Spires%d" % k, "spire_%d" % k, lists[k], not far)
	if not far and floe_n > 0:
		var lists: Array = []
		for k in floe_n:
			lists.append([] as Array[Transform3D])
		var ring := _resample(_outline, 11.0)
		var normals := _normals(ring)
		var land := course.land_outlines()
		for i in ring.size():
			if _rng.randf() > 0.55:
				continue
			var p := ring[i] + normals[i] * _rng.randf_range(2.5, 9.0)
			# Ni en la pista ni encima de otra tierra.
			var loc := course.track.locate_route(Vector3(p.x, 0.0, p.y))
			if absf(loc.y) < course.half_width + 3.0:
				continue
			var blocked := false
			for o in land:
				if Geometry2D.is_point_in_polygon(p, o):
					blocked = true
					break
			if blocked:
				continue
			var r := _rng.randf_range(0.8, 2.4)
			var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled_local(Vector3(r, r * _rng.randf_range(0.7, 1.1), r))
			(lists[_rng.randi() % floe_n] as Array[Transform3D]).append(Transform3D(basis, Vector3(p.x, 0.0, p.y)))
		for k in floe_n:
			_add_multi(root, "Floes%d" % k, "floe_%d" % k, lists[k], false)


## true si el punto está adentro de la figura y a más de `d` metros del borde.
func _deep_inside(p: Vector2, d: float) -> bool:
	return Geometry2D.is_point_in_polygon(p, _outline) and BezierShape.distance_to_edge(_outline, p) > d


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


func _add_multi(root: Node3D, node_name: String, model: String, items: Array, shadows: bool) -> void:
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = IceModels.mesh(model)
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	# Para PolarCrowd (sin pantalla, en los tests, MultiMesh no las devuelve).
	mmi.set_meta("items", items)
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	_chunks += items.size()
