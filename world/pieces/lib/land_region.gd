class_name LandRegion
extends RefCounted
## Tierra vista desde arriba que puede rodear agua. Una zona es una lista de
## bordes cerrados: el primero es el de afuera y los demás, sus agujeros (por
## ejemplo, el río que rodea una orilla de selva). Un punto es tierra si está
## adentro del borde de afuera y de ningún agujero.
##
## Así se dibuja un anillo de un solo trazo en el editor: el borde de adentro,
## un salto hacia afuera y el borde de afuera al revés. Geometry2D trabaja con
## figuras sin agujeros (achicar una figura así devuelve el agujero como otra
## figura más, y triangularla tapa el agujero): acá están las cuentas que sí
## los tienen en cuenta. La usa la orilla de selva (JungleBankPiece).

## Bordes a menos del doble de esto (m) se juntan: un anillo dibujado
## volviendo por el mismo camino (o cruzándolo apenas, como la orilla del
## Amazonas) queda cerrado, sin una rendija de agua de punta a punta.
const CLOSE := 0.25
## Bordes con menos área que esto (m²) son restos de un cruce: no cuentan.
const MIN_AREA := 1.0


## Las zonas de una figura dibujada. Una figura simple queda tal cual (una
## zona sin agujeros); una que rodea agua, como zona con agujero.
static func from_polygon(poly: PackedVector2Array) -> Array:
	# Agrandarla un poco junta los bordes que se tocan (y separa el agujero);
	# después se achica lo mismo, ya con el agujero aparte.
	var loops := Geometry2D.offset_polygon(poly, CLOSE, Geometry2D.JOIN_ROUND)
	if loops.size() == 1 and not Geometry2D.is_polygon_clockwise(loops[0]):
		return [_region([poly])]
	var out: Array = []
	for region in group(loops):
		out.append_array(offset(region, -CLOSE, Geometry2D.JOIN_ROUND))
	return out


## Agrupa bordes como los devuelve Geometry2D (los de afuera en sentido
## antihorario, los agujeros en horario): cada agujero va con el borde de
## afuera más chico que lo contiene.
static func group(loops: Array) -> Array:
	var outers: Array[PackedVector2Array] = []
	var holes: Array[PackedVector2Array] = []
	for l in loops:
		var loop := l as PackedVector2Array
		if loop.size() < 3 or absf(area(loop)) < MIN_AREA:
			continue
		if Geometry2D.is_polygon_clockwise(loop):
			holes.append(loop)
		else:
			outers.append(loop)
	outers.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return absf(area(a)) < absf(area(b)))
	var regions: Array = []
	for o in outers:
		regions.append(_region([o]))
	for h in holes:
		for r in regions:
			if Geometry2D.is_point_in_polygon(h[0], r[0]):
				r.append(h)
				break
	return regions


## true si `p` es tierra en la zona.
static func has_point(region: Array[PackedVector2Array], p: Vector2) -> bool:
	if region.is_empty() or not Geometry2D.is_point_in_polygon(p, region[0]):
		return false
	for i in range(1, region.size()):
		if Geometry2D.is_point_in_polygon(p, region[i]):
			return false
	return true


## Distancia de `p` al borde más cercano (el de afuera o el de un agujero).
static func distance_to_edge(region: Array[PackedVector2Array], p: Vector2) -> float:
	var best := INF
	for ring in region:
		best = minf(best, BezierShape.distance_to_edge(ring, p))
	return best


## El punto del borde (de afuera o de un agujero) más cercano a `p`.
static func closest_edge_point(region: Array[PackedVector2Array], p: Vector2) -> Vector2:
	var best := p
	var best_d := INF
	for ring in region:
		var n := ring.size()
		for i in n:
			var q := Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % n])
			var d := p.distance_squared_to(q)
			if d < best_d:
				best_d = d
				best = q
	return best


## Normal de cada punto de un borde de la zona, hacia el agua (afuera de la
## tierra: en un agujero, hacia adentro del agujero).
static func normals(ring: PackedVector2Array, region: Array[PackedVector2Array]) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ring.size()
	for i in n:
		var t := (ring[(i + 1) % n] - ring[(i - 1 + n) % n]).normalized()
		var nr := Vector2(t.y, -t.x)
		if has_point(region, ring[i] + nr * 0.5):
			nr = -nr
		out.append(nr)
	return out


## La zona agrandada (`d` > 0) o achicada (`d` < 0) `d` metros: el borde de
## afuera se mueve hacia afuera y los agujeros se achican (o al revés). Puede
## quedar en varias zonas (o en ninguna).
static func offset(region: Array[PackedVector2Array], d: float, join: Geometry2D.PolyJoinType = Geometry2D.JOIN_SQUARE) -> Array:
	var out := group(Geometry2D.offset_polygon(region[0], d, join))
	for i in range(1, region.size()):
		for h in Geometry2D.offset_polygon(ccw(region[i]), -d, join):
			if Geometry2D.is_polygon_clockwise(h):
				continue
			var next: Array = []
			for r in out:
				next.append_array(minus(r, h))
			out = next
	return out


## La zona menos una figura (`hole`, en sentido antihorario).
static func minus(region: Array[PackedVector2Array], hole: PackedVector2Array) -> Array:
	var out := group(Geometry2D.clip_polygons(region[0], hole))
	for i in range(1, region.size()):
		for r in out:
			if Geometry2D.is_point_in_polygon(region[i][0], r[0]):
				r.append(region[i])
				break
	return out


## La zona partida por los cortes (IslandSplitPiece) que haya en `pieces`.
static func cut(region: Array[PackedVector2Array], pieces: Array[MapPiece]) -> Array:
	var out: Array = []
	for part in IslandSplitPiece.cut(region[0], pieces):
		var parts: Array = [_region([part])]
		for i in range(1, region.size()):
			var next: Array = []
			for r in parts:
				next.append_array(minus(r, ccw(region[i])))
			parts = next
		out.append_array(parts)
	return out


## Triángulos que cubren la zona (de a tres puntos). Geometry2D no triangula
## figuras con agujeros: se corta en franjas verticales, una por el medio de
## cada agujero, así ningún pedazo tiene agujeros; se triangula cada pedazo.
## La tapa queda plana y sin costuras.
static func triangulate(region: Array[PackedVector2Array]) -> PackedVector2Array:
	var out := PackedVector2Array()
	var outer := region[0]
	if region.size() == 1:
		for k in Geometry2D.triangulate_polygon(outer):
			out.append(outer[k])
		return out
	var lo := outer[0]
	var hi := outer[0]
	for q in outer:
		lo = lo.min(q)
		hi = hi.max(q)
	var xs: Array[float] = [lo.x - 1.0, hi.x + 1.0]
	var holes: Array[PackedVector2Array] = []
	for i in range(1, region.size()):
		var h := ccw(region[i])
		holes.append(h)
		var h_lo := h[0].x
		var h_hi := h[0].x
		for q in h:
			h_lo = minf(h_lo, q.x)
			h_hi = maxf(h_hi, q.x)
		xs.append((h_lo + h_hi) * 0.5)
	xs.sort()
	for i in xs.size() - 1:
		if xs[i + 1] - xs[i] < 0.01:
			continue
		var strip := PackedVector2Array([
			Vector2(xs[i], lo.y - 1.0), Vector2(xs[i + 1], lo.y - 1.0),
			Vector2(xs[i + 1], hi.y + 1.0), Vector2(xs[i], hi.y + 1.0),
		])
		var parts: Array = Geometry2D.intersect_polygons(outer, strip)
		for h in holes:
			var next: Array = []
			for p in parts:
				next.append_array(Geometry2D.clip_polygons(p, h))
			parts = next
		for p in parts:
			var poly := p as PackedVector2Array
			# Cada agujero cruza el borde de su franja: no quedan agujeros.
			if Geometry2D.is_polygon_clockwise(poly):
				continue
			for k in Geometry2D.triangulate_polygon(poly):
				out.append(poly[k])
	return out


## La misma figura en sentido antihorario.
static func ccw(poly: PackedVector2Array) -> PackedVector2Array:
	if not Geometry2D.is_polygon_clockwise(poly):
		return poly
	var out := poly.duplicate()
	out.reverse()
	return out


## Área con signo (positiva en sentido antihorario).
static func area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var j := (i + 1) % p.size()
		a += p[i].x * p[j].y - p[j].x * p[i].y
	return a * 0.5


static func _region(loops: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for l in loops:
		out.append(l)
	return out
