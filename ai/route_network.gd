class_name RouteNetwork
extends RefCounted
## Red de caminos de una pista con bifurcaciones (para los bots).
##
## Los caminos alternativos no solo salen de la principal y vuelven a ella:
## también se cruzan entre sí (en el Amazonas, en casi 20 lugares) y en cada
## cruce se puede cambiar de camino. La red tiene un nodo en cada salida,
## vuelta y cruce, y una vuelta es un recorrido de la meta a la meta pasando
## de nodo en nodo, siempre para adelante en cada camino.
##
## Al cargar se arman todas las vueltas razonables (hasta MAX_EXTRA más largas
## que la mejor), ordenadas por lo que cuestan: los metros más un costo por
## cada giro cerrado en un cruce. Las REFINE mejores se miden con la línea más
## corta de verdad (RacingLine), que es por donde van los mejores bots.
##
## Una vuelta son sus tramos ("legs"): Vector3(ruta, desde, hasta), en metros
## de esa ruta (0 = principal, k = ramal k). Para seguirla, el bot usa la
## pista armada con esos tramos (view), como antes PathTrack.variant.

## Cruces más cerca que esto (m) son el mismo.
const MERGE := 8.0
## Giro más cerrado que se puede hacer en un cruce (grados).
const MAX_TURN := 120.0
## Costo de un giro: metros por grado de más sobre TURN_FREE (un giro de 100°
## cuesta ~10 m: hay que frenar un poco y abrirse).
const TURN_FREE := 30.0
const TURN_COST := 0.15
## Cruces más abiertos que esto (grados) no cuentan: dos caminos casi paralelos
## que se tocan (una salida o una vuelta, que ya están como nodos).
const MIN_CROSS := 15.0
## Vueltas que se guardan: hasta este tanto más largas que la mejor.
const MAX_EXTRA := 0.35
const MAX_LAPS := 4000
## Cuántas de las mejores se miden con la línea más corta.
const REFINE := 12
## Para la línea más corta: metros que se dejan al borde (como los bots).
const EDGE := 3.0
const CELL := 20.0

static var _cache: Dictionary = {}

var track: PathTrack
## Línea central de cada ruta (la principal, cerrada: termina en su primer punto).
var lines: Array[PackedVector2Array] = []
## Metros acumulados en cada punto de cada ruta.
var cum: Array[PackedFloat32Array] = []
var node_pos: PackedVector2Array = PackedVector2Array()
## Por nodo: ruta -> metros de esa ruta donde está.
var node_routes: Array[Dictionary] = []
## Por ruta: nodos ordenados, Vector2(metros, nodo).
var on_route: Array = []
var start_node: int = -1
var end_node: int = -1
## Vueltas, de la mejor a la peor: {legs, cost, refined}.
var laps: Array[Dictionary] = []
var _views: Dictionary = {}


static func for_track(t: PathTrack) -> RouteNetwork:
	var key := t.get_instance_id()
	if not _cache.has(key):
		_cache[key] = RouteNetwork.new(t)
	return _cache[key]


func _init(t: PathTrack) -> void:
	track = t
	_build_lines()
	_build_nodes()
	_enumerate()
	_refine()


# ------------------------------------------------------------- armado

func _build_lines() -> void:
	var main := track.points.duplicate()
	main.append(track.points[0])
	lines.append(main)
	for b in track.branches:
		lines.append(b.points)
	for line in lines:
		var c := PackedFloat32Array()
		c.resize(line.size())
		c[0] = 0.0
		for i in range(1, line.size()):
			c[i] = c[i - 1] + line[i].distance_to(line[i - 1])
		cum.append(c)
	on_route.resize(lines.size())
	for r in lines.size():
		on_route[r] = []


func length_of(route: int) -> float:
	return cum[route][cum[route].size() - 1]


func _add_node(p: Vector2, routes: Dictionary, merge: bool = true) -> int:
	if merge:
		for n in node_pos.size():
			if n == start_node or n == end_node:
				continue
			if node_pos[n].distance_to(p) < MERGE:
				for r in routes:
					if not node_routes[n].has(r):
						node_routes[n][r] = routes[r]
				return n
	node_pos.append(p)
	node_routes.append(routes.duplicate())
	return node_pos.size() - 1


func _build_nodes() -> void:
	var main_len := length_of(0)
	start_node = _add_node(lines[0][0], {0: 0.0}, false)
	end_node = _add_node(lines[0][0], {0: main_len}, false)
	# Salidas y vueltas de cada ramal (sobre la principal).
	for k in track.branches.size():
		var b := track.branches[k]
		var r := k + 1
		_add_node(lines[r][0], {r: 0.0, 0: b.s_from})
		_add_node(lines[r][lines[r].size() - 1], {r: length_of(r), 0: b.s_to})
	# Cruces: cada tramo en las celdas que toca; se prueban solo los de la misma celda.
	var cells := {}
	for r in lines.size():
		var line: PackedVector2Array = lines[r]
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var lo := Vector2i(int(floor(minf(a.x, b.x) / CELL)), int(floor(minf(a.y, b.y) / CELL)))
			var hi := Vector2i(int(floor(maxf(a.x, b.x) / CELL)), int(floor(maxf(a.y, b.y) / CELL)))
			for cx in range(lo.x, hi.x + 1):
				for cy in range(lo.y, hi.y + 1):
					var key := Vector2i(cx, cy)
					if not cells.has(key):
						cells[key] = []
					cells[key].append(Vector2i(r, i))
	var seen := {}
	for key in cells:
		var list: Array = cells[key]
		for x in list.size():
			for y in range(x + 1, list.size()):
				var s1: Vector2i = list[x]
				var s2: Vector2i = list[y]
				if s1.x == s2.x:
					continue
				var id := "%d:%d:%d:%d" % [s1.x, s1.y, s2.x, s2.y]
				if seen.has(id):
					continue
				seen[id] = true
				_try_cross(s1, s2)
	for n in node_pos.size():
		for r in node_routes[n]:
			on_route[r].append(Vector2(node_routes[n][r], n))
	for r in lines.size():
		on_route[r].sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)


func _try_cross(s1: Vector2i, s2: Vector2i) -> void:
	var a: Vector2 = lines[s1.x][s1.y]
	var b: Vector2 = lines[s1.x][s1.y + 1]
	var c: Vector2 = lines[s2.x][s2.y]
	var e: Vector2 = lines[s2.x][s2.y + 1]
	var d1 := b - a
	var d2 := e - c
	var den := d1.cross(d2)
	if absf(den) < 1e-6:
		return
	var t := (c - a).cross(d2) / den
	var u := (c - a).cross(d1) / den
	if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0:
		return
	if rad_to_deg(d1.angle_to(d2)) < MIN_CROSS and rad_to_deg(d1.angle_to(d2)) > -MIN_CROSS:
		return
	var p := a + d1 * t
	var da: float = cum[s1.x][s1.y] + d1.length() * t
	var dc: float = cum[s2.x][s2.y] + d2.length() * u
	# La principal: un cruce justo en la meta no (es START / END).
	if (s1.x == 0 and (da < MERGE or da > length_of(0) - MERGE)) or (s2.x == 0 and (dc < MERGE or dc > length_of(0) - MERGE)):
		return
	_add_node(p, {s1.x: da, s2.x: dc})


## Dirección de una ruta a esos metros.
func dir_at(route: int, d: float) -> Vector2:
	var line: PackedVector2Array = lines[route]
	var c: PackedFloat32Array = cum[route]
	var i := clampi(c.bsearch(d) - 1, 0, line.size() - 2)
	return (line[i + 1] - line[i]).normalized()


## Punto de una ruta a esos metros.
func point_at(route: int, d: float) -> Vector2:
	var line: PackedVector2Array = lines[route]
	var c: PackedFloat32Array = cum[route]
	var i := clampi(c.bsearch(d) - 1, 0, line.size() - 2)
	var seg := maxf(c[i + 1] - c[i], 0.0001)
	return line[i].lerp(line[i + 1], clampf((d - c[i]) / seg, 0.0, 1.0))


static func turn_cost(angle_deg: float) -> float:
	return maxf(angle_deg - TURN_FREE, 0.0) * TURN_COST


## Para dónde puede seguir desde un nodo, llegando por `route`: Array de
## [ruta, metros donde sale, próximo nodo, metros del próximo nodo, costo].
func _moves(n: int, route: int) -> Array:
	var out: Array = []
	var here: Dictionary = node_routes[n]
	var din := dir_at(route, float(here.get(route, 0.0)) - 0.5)
	for r2 in here:
		var d2: float = here[r2]
		var angle := 0.0
		if r2 != route:
			angle = absf(rad_to_deg(din.angle_to(dir_at(r2, d2 + 0.5))))
			if angle > MAX_TURN:
				continue
		var next := _next_node(r2, d2)
		if next.y < 0:
			continue
		out.append([r2, d2, int(next.y), next.x, next.x - d2 + turn_cost(angle)])
	return out


## El próximo nodo de una ruta después de esos metros: Vector2(metros, nodo) (nodo -1 si no hay).
func _next_node(route: int, d: float) -> Vector2:
	for e in on_route[route]:
		if e.x > d + 0.5:
			return e
	return Vector2(0.0, -1.0)


## La vuelta más barata (Dijkstra): costo, sin armar los tramos.
func _best_cost() -> float:
	var best := {}
	var queue: Array = [[0.0, start_node, 0]]
	while not queue.is_empty():
		var bi := 0
		for i in queue.size():
			if queue[i][0] < queue[bi][0]:
				bi = i
		var item: Array = queue.pop_at(bi)
		var cost: float = item[0]
		var n: int = item[1]
		var r: int = item[2]
		if n == end_node:
			return cost
		var key := Vector2i(n, r)
		if best.has(key) and best[key] <= cost:
			continue
		best[key] = cost
		for m in _moves(n, r):
			queue.append([cost + float(m[4]), int(m[2]), int(m[0])])
	return INF


func _enumerate() -> void:
	var best := _best_cost()
	if best == INF:
		return
	var limit := best * (1.0 + MAX_EXTRA)
	var found: Array[Dictionary] = []
	var walk := func(rec: Callable, n: int, r: int, cost: float, visited: Dictionary, legs: Array) -> void:
		if found.size() >= MAX_LAPS:
			return
		if n == end_node:
			found.append({"legs": legs.duplicate(), "cost": cost, "refined": false})
			return
		for m in _moves(n, r):
			var nn: int = m[2]
			var c: float = cost + float(m[4])
			if visited.has(nn) or c > limit:
				continue
			var leg := Vector3(m[0], m[1], m[3])
			var next_legs := legs.duplicate()
			if not next_legs.is_empty() and int(next_legs[-1].x) == int(leg.x) and absf(next_legs[-1].z - leg.y) < 0.01:
				next_legs[-1] = Vector3(leg.x, next_legs[-1].y, leg.z)
			else:
				next_legs.append(leg)
			visited[nn] = true
			rec.call(rec, nn, int(m[0]), c, visited, next_legs)
			visited.erase(nn)
	walk.call(walk, start_node, 0, 0.0, {start_node: true}, [])
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cost < b.cost)
	laps = found


## Las mejores, medidas por la línea más corta (y las demás, en la misma escala).
func _refine() -> void:
	if laps.is_empty():
		return
	var ratio_sum := 0.0
	var n := mini(REFINE, laps.size())
	for i in n:
		var lap: Dictionary = laps[i]
		var real := racing_length(lap.legs) + _turns_cost(lap.legs)
		ratio_sum += real / maxf(lap.cost, 1.0)
		lap.cost = real
		lap.refined = true
	var ratio := ratio_sum / n
	for i in range(n, laps.size()):
		laps[i].cost *= ratio
	laps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cost < b.cost)


func _turns_cost(legs: Array) -> float:
	var total := 0.0
	for i in range(1, legs.size()):
		var a: Vector3 = legs[i - 1]
		var b: Vector3 = legs[i]
		total += turn_cost(absf(rad_to_deg(dir_at(int(a.x), a.z - 0.5).angle_to(dir_at(int(b.x), b.y + 0.5)))))
	return total


## Largo de la línea más corta de esa vuelta.
func racing_length(legs: Array) -> float:
	var v := view(legs)
	var rl := RacingLine.for_track(v, v.half_width - EDGE)
	var total := 0.0
	var steps := maxi(int(v.length() / 2.0), 32)
	var prev := v.position_at(0.0, rl.lateral_at(0.0))
	for i in range(1, steps + 1):
		var a := i * TAU / steps
		var p := v.position_at(a, rl.lateral_at(a))
		total += p.distance_to(prev)
		prev = p
	return total


# ------------------------------------------------------------- usar

## La pista de esa vuelta (una vuelta cerrada que empieza en la meta).
func view(legs: Array) -> PathTrack:
	var key := str(legs)
	if _views.has(key):
		return _views[key]
	var pts := PackedVector2Array()
	for leg in legs:
		var r := int(leg.x)
		var line: PackedVector2Array = lines[r]
		var c: PackedFloat32Array = cum[r]
		pts.append(point_at(r, leg.y))
		for i in line.size():
			if c[i] > leg.y + 0.5 and c[i] < leg.z - 0.5:
				pts.append(line[i])
		pts.append(point_at(r, leg.z))
	var clean := PackedVector2Array()
	for p in pts:
		if clean.is_empty() or clean[-1].distance_to(p) > 0.5:
			clean.append(p)
	if clean.size() > 2 and clean[-1].distance_to(clean[0]) < 1.0:
		clean.remove_at(clean.size() - 1)
	# Los quiebres de los cruces, un poco redondeados.
	for it in 6:
		var smooth := clean.duplicate()
		var m := clean.size()
		for i in m:
			smooth[i] = (clean[(i - 1 + m) % m] + clean[i] * 2.0 + clean[(i + 1) % m]) * 0.25
		clean = smooth
	var v := PathTrack.from_points(clean, track.half_width)
	_views[key] = v
	return v


## Las rutas de la vuelta que son ramales (en orden, sin repetir seguidas).
static func branches_of(legs: Array) -> Array:
	var out: Array = []
	for leg in legs:
		var r := int(leg.x)
		if r > 0 and (out.is_empty() or out[-1] != r):
			out.append(r)
	return out


## Elige una vuelta: una cualquiera entre las que cuestan hasta `tolerance`
## más que la mejor (0 = siempre la mejor). `refined_only`: solo de las
## medidas con la línea más corta (las que ya tienen su línea calculada).
func pick(tolerance: float, rng: RandomNumberGenerator, refined_only: bool = false) -> Dictionary:
	if laps.is_empty():
		return {}
	var limit: float = laps[0].cost * (1.0 + tolerance)
	var options: Array[Dictionary] = []
	for lap in laps:
		if lap.cost > limit + 0.01:
			break
		if refined_only and not lap.refined:
			continue
		options.append(lap)
	if options.is_empty():
		return laps[0]
	return options[rng.randi() % options.size()]


## Ruta y metros de esa ruta donde está un punto (el camino más cercano).
func locate(p: Vector3) -> Vector2:
	var loc := track.locate_route(p)
	var r := int(loc.z)
	var s := wrapf(loc.x, 0.0, TAU) / TAU * track.length()
	if r == 0:
		return Vector2(0, s)
	return Vector2(r, track.branches[r - 1].own_s(s))


## true si la vuelta pasa por ese punto de esa ruta.
static func contains(legs: Array, route: int, d: float) -> bool:
	for leg in legs:
		if int(leg.x) == route and d >= leg.y - 1.0 and d <= leg.z + 1.0:
			return true
	return false


## La vuelta más barata que pasa por todos esos puntos (Vector2(ruta, metros)),
## o {} si ninguna. Busca entre las armadas.
func best_through(points: Array, refined_only: bool = false) -> Dictionary:
	for lap in laps:
		if refined_only and not lap.refined:
			continue
		var ok := true
		for q in points:
			if not contains(lap.legs, int(q.x), q.y):
				ok = false
				break
		if ok:
			return lap
	return {}


## Lo que le falta (costo) a la vuelta desde ese punto hasta la meta.
func cost_from(legs: Array, route: int, d: float) -> float:
	var total := 0.0
	var started := false
	for i in legs.size():
		var leg: Vector3 = legs[i]
		if not started:
			if int(leg.x) == route and d >= leg.y - 1.0 and d <= leg.z + 1.0:
				started = true
				total += leg.z - d
			continue
		total += leg.z - leg.y
		var prev: Vector3 = legs[i - 1]
		total += turn_cost(absf(rad_to_deg(dir_at(int(prev.x), prev.z - 0.5).angle_to(dir_at(int(leg.x), leg.y + 0.5)))))
	return total if started else INF


## Metros desde la meta hasta ese punto, siguiendo la vuelta (-1 si no pasa).
static func lap_pos(legs: Array, route: int, d: float) -> float:
	var total := 0.0
	for leg in legs:
		if int(leg.x) == route and d >= leg.y - 1.0 and d <= leg.z + 1.0:
			return total + clampf(d - leg.y, 0.0, leg.z - leg.y)
		total += leg.z - leg.y
	return -1.0
