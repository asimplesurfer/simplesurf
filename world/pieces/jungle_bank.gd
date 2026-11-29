class_name JungleBankPiece
extends MapPiece
## Orilla de selva: tierra dibujada como figura (puntos y manijas, como la
## isla tropical) para poner a los lados de un río. En la orilla, barro que
## entra al agua; adentro, suelo de selva con árboles de jungla de varios
## tamaños (gigantes con lianas, medianos y chicos), matas de bambú, helechos
## y plantas de hojas grandes. Los árboles de la orilla se inclinan un poco
## hacia el agua.
##
## Funciona como la isla tropical (TropicalIslandPiece): es tierra (apaga las
## olas grandes cerca de la orilla), se choca si llega a la pista y un corte
## (IslandSplitPiece) la parte. No tiene público.
##
## Puede rodear agua: una orilla que encierra todo el río se dibuja de un solo
## trazo (el borde de adentro, un salto afuera y el de afuera al revés) y queda
## como tierra con un agujero (ver LandRegion). El agua del agujero no es
## selva: ni suelo ni árboles encima de la pista.
##
## Para que no pese: pocos modelos de cada planta (JungleMesh) repetidos con
## MultiMesh, y del lado que no da a la pista la selva es más rala.

const REQUIRED := ["shape"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Orilla de selva", "place": "shape", "solid": true, "what": "una orilla de selva",
	"hint": "Dibujá la figura de la orilla como la pista (clic: punto, arrastrar: curva) y cerrala tocando el primer punto. Es tierra con selva: ponela a los lados del río.",
	"fields": {
		"bank_width": {"label": "Orilla de barro", "kind": "level", "options": [[1.5, "Angosta"], [3, "Normal"], [6, "Ancha"]]},
		"tree_density": {"label": "Árboles", "kind": "level", "options": [[0.5, "Pocos"], [1, "Normal"], [1.6, "Muchos"], [2.4, "Selva cerrada"]]},
		"bamboo": {"label": "Bambú", "kind": "level", "options": [[0, "Nada"], [1, "Algo"], [2, "Mucho"]]},
		"mud_color": "Color del barro", "ground_color": "Color del suelo", "leaf_color": "Color de las hojas",
		"shape_seed": {"label": "Variante", "kind": "variant"},
	},
}

## Contorno visto desde arriba: [[x, z], {"p": [x, z], "in": [..], "out": [..]}, ...].
var shape: Array = []
## Ancho de la franja de barro antes de la selva (m).
var bank_width: float = 3.0
## Árboles cada 100 m² (más = más tupida).
var tree_density: float = 1.0
## Cuánto bambú: 0 nada, 1 algo, 2 mucho.
var bamboo: float = 1.0
var mud_color: Color = Color("4e3420")
var ground_color: Color = Color("2c4519")
var leaf_color: Color = Color("1f5a1a")
var shape_seed: int = 1

const MUD_Y := 0.55
const GROUND_Y := 0.9
## Distancia de la orilla a la que tira al surfista (m, el barro entra al agua).
const SHORE := 1.5
## Hasta cuántos metros afuera de las corcheras una orilla todavía choca.
const SOLID_MARGIN := 4.0
## Escaloncito entre el barro y el suelo de la selva (m).
const DROP := 0.8
## Más adentro que esto del suelo, cuánto exactamente ya no importa (las
## plantas de abajo no llegan al barro): no se calcula, y armar una orilla
## grande tarda mucho menos.
const DEPTH_CAP := 3.0

## La orilla: el borde de afuera y sus agujeros (ver LandRegion).
var _rings: Array[PackedVector2Array] = []
var _lo := Vector2.ZERO
var _hi := Vector2.ZERO
## El suelo de la selva: zonas (de LandRegion) y, para cada una, las normales
## de cada borde hacia el barro.
var _ground: Array = []
var _ground_normals: Array = []
## El suelo achicado DEPTH_CAP metros (ver _ground_depth).
var _ground_deep: Array = []
## La orilla agrandada SHORE metros: hasta ahí tira al surfista.
var _reach: Array = []
var _rng := RandomNumberGenerator.new()
var _cut_away: bool = false
var _solid: bool = true
var _track_pts := PackedVector2Array()
var _trees: int = 0


## Antes de construir: la forma y dónde empieza la selva. Si un corte la
## cruza, queda partida (como la isla tropical).
func prepare(course: Course) -> void:
	if _rings.is_empty():
		var bez := BezierShape.parse(shape)
		if not bez.is_valid():
			return
		var parts: Array = []
		for region in LandRegion.from_polygon(bez.polygon(4.0)):
			parts.append_array(LandRegion.cut(region, course.pieces))
		if parts.is_empty():
			_cut_away = true
			return
		_rings = parts[0]
		for k in range(1, parts.size()):
			var twin := JungleBankPiece.new()
			twin.type = type
			twin.apply(to_dict())
			twin.shape_seed = shape_seed * 13 + k
			twin._rings = parts[k]
			course.pieces.append(twin)
	var outer := _rings[0]
	_lo = outer[0]
	_hi = outer[0]
	for p in outer:
		_lo = _lo.min(p)
		_hi = _hi.max(p)
	_rng.seed = shape_seed
	_make_ground()
	_reach = LandRegion.offset(_rings, SHORE, Geometry2D.JOIN_ROUND)
	course.register("ground", self)


## El suelo de la selva empieza a distinta distancia de la orilla según el tramo.
func _make_ground() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = shape_seed
	noise.frequency = 0.04
	# Si la orilla rodea el río, el suelo también: sus agujeros son agua.
	for region in LandRegion.offset(_rings, -bank_width):
		var moved_region: Array[PackedVector2Array] = []
		for g0 in region:
			var g := TropicalIslandPiece._resample(g0, 1.2)
			var normals := _normals(g)
			var moved := g
			for k in [1.0, 0.5, 0.0]:
				var tryp := PackedVector2Array()
				var along := 0.0
				for i in g.size():
					if i > 0:
						along += g[i].distance_to(g[i - 1])
					var push := noise.get_noise_1d(along) * bank_width * 0.6 + _rng.randf_range(-0.4, 0.4)
					tryp.append(g[i] + normals[i] * push * k)
				if not Geometry2D.triangulate_polygon(tryp).is_empty():
					moved = tryp
					break
			moved_region.append(moved)
		_ground.append(moved_region)
		var region_normals: Array[PackedVector2Array] = []
		for g in moved_region:
			region_normals.append(LandRegion.normals(g, moved_region))
		_ground_normals.append(region_normals)
		_ground_deep.append_array(LandRegion.offset(moved_region, -DEPTH_CAP, Geometry2D.JOIN_ROUND))


func blocks_track(samples: PackedVector2Array) -> Variant:
	var bez := BezierShape.parse(shape)
	if not bez.is_valid():
		return null
	for region in LandRegion.from_polygon(bez.polygon(4.0)):
		for q in samples:
			if LandRegion.has_point(region, q):
				return q
	return null


## El borde de afuera (los agujeros, en outlines()).
func outline() -> PackedVector2Array:
	return _rings[0] if not _rings.is_empty() else PackedVector2Array()


## Todos los bordes: el de afuera y los de sus agujeros (el agua los toma
## par-impar: adentro de un agujero hay agua).
func outlines() -> Array[PackedVector2Array]:
	return _rings


## Altura del suelo en un punto (-INF si ahí no hay tierra).
func ground_y(p: Vector2) -> float:
	if not LandRegion.has_point(_rings, p):
		return -INF
	if _on_ground(p):
		return GROUND_Y
	var d := INF
	for region in _ground:
		d = minf(d, LandRegion.distance_to_edge(region, p))
	return lerpf(GROUND_Y, MUD_Y, clampf(d / DROP, 0.0, 1.0))


func build(course: Course) -> void:
	if _rings.is_empty():
		if not _cut_away:
			push_error("jungle_bank: la figura necesita al menos 3 puntos")
		return
	var root := Node3D.new()
	root.name = "JungleBank"
	course.add_child(root, true)
	var mud := MeshInstance3D.new()
	mud.name = "Mud"
	if _rings.size() == 1:
		mud.mesh = BeachMesh.build(_rings[0], _normals(_rings[0]), MUD_Y, -1.8, 6.0, mud_color, shape_seed)
	else:
		var normals: Array[PackedVector2Array] = []
		for ring in _rings:
			normals.append(LandRegion.normals(ring, _rings))
		mud.mesh = BeachMesh.build_rings(_rings, normals, LandRegion.triangulate(_rings), MUD_Y, -1.8, 6.0, mud_color, shape_seed)
	root.add_child(mud)
	if not _ground.is_empty():
		root.add_child(_ground_mesh())
	_sample_track(course.track)
	_solid = _touches_track(course)
	_add_vegetation(root, _models(course))


## true si (x, z) está sobre la orilla (con el barro que entra al agua).
func covers(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	if p.x < _lo.x - SHORE or p.y < _lo.y - SHORE or p.x > _hi.x + SHORE or p.y > _hi.y + SHORE:
		return false
	# La orilla ya agrandada: solo cuentas de Geometry2D (rápidas), aunque la
	# orilla rodee todo el mapa y el surfista ande siempre adentro de su caja.
	for region in _reach:
		if LandRegion.has_point(region, p):
			return true
	return false


## Subirse al barro: se cae y queda afuera, en el agua (solo si la orilla llega
## a la pista; las de lejos no se pueden alcanzar).
func affect_rider(course: Course, rider: Rider) -> bool:
	if not _solid or not course.hazards_enabled or rider.is_fallen() or _rings.is_empty():
		return false
	if not covers(rider.position.x, rider.position.z):
		return false
	var p := Vector2(rider.position.x, rider.position.z)
	var q := _closest_edge_point(p)
	var out := _outward_at(q, p)
	var safe := q + out * (SHORE + 3.0)
	course.crash(rider, Vector3(safe.x, rider.position.y, safe.y))
	return true


## Cuántos árboles tiene (para los tests).
func tree_count() -> int:
	return _trees


func _touches_track(course: Course) -> bool:
	if course.track == null:
		return true
	var reach := course.half_width + SHORE + SOLID_MARGIN
	for ring in _rings:
		for p in ring:
			if absf(course.track.locate(Vector3(p.x, 0.0, p.y)).y) < reach:
				return true
	for q in _track_pts:
		if LandRegion.has_point(_rings, q):
			return true
	return false


func _sample_track(track: TrackSpace) -> void:
	_track_pts.clear()
	if track == null:
		return
	var n := maxi(int(track.length() / 8.0), 16)
	for i in n:
		var q := track.position_at(-PI + TAU * i / n)
		_track_pts.append(Vector2(q.x, q.z))
	if track is PathTrack:
		for b in (track as PathTrack).branches:
			for i in range(0, b.points.size(), 4):
				_track_pts.append(b.points[i])


## 1 = cerca de la pista (se ve de cerca), 0 = lejos.
func _facing(p: Vector2) -> float:
	if _track_pts.is_empty():
		return 1.0
	var best := INF
	for q in _track_pts:
		best = minf(best, p.distance_squared_to(q))
	return clampf(1.0 - (sqrt(best) - 70.0) / 110.0, 0.0, 1.0)


func _closest_edge_point(p: Vector2) -> Vector2:
	return LandRegion.closest_edge_point(_rings, p)


## Dirección hacia afuera de la orilla en un punto del borde.
func _outward_at(q: Vector2, from: Vector2) -> Vector2:
	var d := q - from
	if d.length() < 0.01:
		d = q - (_lo + _hi) * 0.5
	d = d.normalized()
	if not LandRegion.has_point(_rings, q - d * 0.5):
		d = -d
	return d


func _normals(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var t := (poly[(i + 1) % n] - poly[(i - 1 + n) % n]).normalized()
		var nr := Vector2(t.y, -t.x)
		if Geometry2D.is_point_in_polygon(poly[i] + nr * 0.5, poly):
			nr = -nr
		out.append(nr)
	return out


func _on_ground(p: Vector2) -> bool:
	for region in _ground:
		if LandRegion.has_point(region, p):
			return true
	return false


## Cuánto adentro del suelo de selva está `p` (0 si está en el barro), hasta
## DEPTH_CAP.
func _ground_depth(p: Vector2) -> float:
	for region in _ground:
		if LandRegion.has_point(region, p):
			for deep in _ground_deep:
				if LandRegion.has_point(deep, p):
					return DEPTH_CAP
			return minf(LandRegion.distance_to_edge(region, p), DEPTH_CAP)
	return 0.0


## Suelo de la selva: más alto que el barro, con un escaloncito de tierra.
func _ground_mesh() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := mud_color.darkened(0.15)
	for r in _ground.size():
		var region: Array[PackedVector2Array] = _ground[r]
		for ring_i in region.size():
			var g := region[ring_i]
			var normals: PackedVector2Array = _ground_normals[r][ring_i]
			var n := g.size()
			for i in n:
				var j := (i + 1) % n
				var a0 := Vector3(g[i].x, GROUND_Y, g[i].y)
				var b0 := Vector3(g[j].x, GROUND_Y, g[j].y)
				var ai := g[i] + normals[i] * DROP
				var bj := g[j] + normals[j] * DROP
				var a1 := Vector3(ai.x, MUD_Y + 0.02, ai.y)
				var b1 := Vector3(bj.x, MUD_Y + 0.02, bj.y)
				for v in [a0, b0, b1, a0, b1, a1]:
					st.set_normal(Vector3.UP)
					st.set_color(side)
					st.add_vertex(v)
		# La tapa, sin tapar los agujeros (el río).
		for q in LandRegion.triangulate(region):
			st.set_normal(Vector3.UP)
			st.set_color(ground_color)
			st.add_vertex(Vector3(q.x, GROUND_Y, q.y))
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = st.commit()
	return mi


## Modelos de cada planta (se repiten con MultiMesh).
const GIANT_MODELS := 2
const ROUND_MODELS := 3
const SMALL_MODELS := 3
const BAMBOO_MODELS := 2
const FERN_MODELS := 2
const LEAF_MODELS := 2


## Los modelos de cada planta. Las orillas de un mapa con la misma variante y
## el mismo color de hojas los comparten: un borde hecho de muchas orillas
## (como el que pone "Agregar borde" en el editor, una por cada hueco entre
## caminos) no los arma una vez por cada una. Quedan guardados en el
## recorrido, así se van con él.
func _models(course: Course) -> Dictionary:
	var cache: Dictionary = course.get_meta(&"jungle_models", {})
	var key := "%d|%s" % [shape_seed, leaf_color.to_html()]
	if not cache.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = shape_seed
		var m := {"giants": [], "rounds": [], "smalls": [], "canes": [], "ferns": [], "leaves": [], "bush": _bush_mesh()}
		# Árboles y plantas hechos con Blender (ver JungleModels); el bambú, acá.
		for i in GIANT_MODELS:
			m.giants.append(JungleModels.mesh("tree_giant_%d" % ((shape_seed + i) % GIANT_MODELS), leaf_color))
		for i in ROUND_MODELS:
			m.rounds.append(JungleModels.mesh("tree_round_%d" % ((shape_seed + i) % ROUND_MODELS), leaf_color))
		for i in SMALL_MODELS:
			m.smalls.append(JungleModels.mesh("tree_small_%d" % ((shape_seed + i) % SMALL_MODELS), leaf_color))
		for i in BAMBOO_MODELS:
			m.canes.append(JungleMesh.bamboo(shape_seed * 47 + i, rng.randf_range(8.0, 11.0), rng.randi_range(9, 14)))
		for i in FERN_MODELS:
			m.ferns.append(JungleModels.mesh("fern_%d" % ((shape_seed + i) % FERN_MODELS), leaf_color))
		for i in LEAF_MODELS:
			m.leaves.append(JungleModels.mesh("big_leaves_%d" % ((shape_seed + i) % LEAF_MODELS), leaf_color))
		cache[key] = m
		course.set_meta(&"jungle_models", cache)
	return cache[key]


## La selva: árboles (gigantes adentro, medianos y chicos en todos lados; los
## de la orilla se inclinan hacia el agua), matas de bambú (más en la orilla),
## y abajo helechos, plantas de hojas grandes y arbustos.
func _add_vegetation(root: Node3D, models: Dictionary) -> void:
	var giants: Array = models.giants
	var rounds: Array = models.rounds
	var smalls: Array = models.smalls
	var canes: Array = models.canes
	var ferns: Array = models.ferns
	var big_leaves: Array = models.leaves
	var giant_xf := _lists(GIANT_MODELS)
	var round_xf := _lists(ROUND_MODELS)
	var small_xf := _lists(SMALL_MODELS)
	var cane_xf := _lists(BAMBOO_MODELS)
	var fern_xf := _lists(FERN_MODELS)
	var leaf_xf := _lists(LEAF_MODELS)
	var bushes: Array[Transform3D] = []
	var bush_colors: Array[Color] = []

	# Árboles: grilla movida (más pareja que al azar).
	var spacing := sqrt(100.0 / maxf(tree_density, 0.05))
	var x := _lo.x + spacing * 0.5
	while x < _hi.x:
		var z := _lo.y + spacing * 0.5
		while z < _hi.y:
			var p := Vector2(x + _rng.randf_range(-0.45, 0.45) * spacing, z + _rng.randf_range(-0.45, 0.45) * spacing)
			z += spacing
			if not _on_ground(p):
				continue
			var facing := _facing(p)
			if _rng.randf() > 0.25 + 0.75 * facing:
				continue
			var q := _closest_edge_point(p)
			var to_water := (q - p).normalized() if q.distance_to(p) > 0.01 else Vector2.RIGHT
			var edge := q.distance_to(p)
			var roll := _rng.randf()
			if edge > 14.0 and roll < 0.3:
				giant_xf[_rng.randi() % GIANT_MODELS].append(_placed(p, Vector2.RIGHT.rotated(_rng.randf() * TAU), 0.0, _rng.randf_range(0.85, 1.15)))
			elif edge > 5.0 and roll < 0.75:
				# Medianos: los de la orilla, inclinados hacia el agua.
				var lean := 0.12 if edge < 12.0 else 0.0
				round_xf[_rng.randi() % ROUND_MODELS].append(_placed(p, to_water, lean, _rng.randf_range(0.8, 1.2)))
			else:
				var lean := 0.18 if edge < 8.0 else 0.0
				small_xf[_rng.randi() % SMALL_MODELS].append(_placed(p, to_water, lean, _rng.randf_range(0.8, 1.25)))
			_trees += 1
			# Al pie: plantas, para que no se vea de dónde sale el tronco.
			for k in (3 if facing > 0.3 else 1):
				_cover_at(fern_xf, leaf_xf, bushes, bush_colors, p + Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(1.5, 3.5), 1.1)
		x += spacing

	# Bambú: matas en la orilla (y alguna adentro).
	if bamboo > 0.0:
		for ring in _ground_rings():
			var g: PackedVector2Array = ring[0]
			var gn: PackedVector2Array = ring[1]
			var along := 0.0
			var every := 26.0 / bamboo
			for i in g.size():
				along += g[i].distance_to(g[(i + 1) % g.size()])
				if along < every:
					continue
				along = _rng.randf_range(0.0, every * 0.5)
				if _rng.randf() > 0.2 + 0.8 * _facing(g[i]):
					continue
				var p := g[i] - gn[i] * _rng.randf_range(1.5, 3.5)
				if _ground_depth(p) <= 0.5:
					continue
				cane_xf[_rng.randi() % BAMBOO_MODELS].append(_placed(p, Vector2.RIGHT.rotated(_rng.randf() * TAU), 0.0, _rng.randf_range(0.8, 1.2)))

	# Borde del suelo: plantas justo adentro (en el barro no va nada).
	for ring in _ground_rings():
		var g: PackedVector2Array = ring[0]
		var gn: PackedVector2Array = ring[1]
		var along := 0.0
		for i in g.size():
			along += g[i].distance_to(g[(i + 1) % g.size()])
			if along < 2.6:
				continue
			along = 0.0
			if _rng.randf() > 0.15 + 0.85 * _facing(g[i]):
				continue
			_cover_at(fern_xf, leaf_xf, bushes, bush_colors, g[i] - gn[i] * _rng.randf_range(1.2, 3.0), 1.0)

	# Suelo de la selva: más plantas.
	var bs := 6.0
	x = _lo.x + bs * 0.5
	while x < _hi.x:
		var z := _lo.y + bs * 0.5
		while z < _hi.y:
			var p := Vector2(x + _rng.randf_range(-2.0, 2.0), z + _rng.randf_range(-2.0, 2.0))
			z += bs
			if _on_ground(p) and _rng.randf() < 0.25 + 0.75 * _facing(p):
				_cover_at(fern_xf, leaf_xf, bushes, bush_colors, p, 1.3)
		x += bs

	for i in GIANT_MODELS:
		_add_multi(root, "Giants%d" % i, giants[i], giant_xf[i], _tints(giant_xf[i].size()), true)
	for i in ROUND_MODELS:
		_add_multi(root, "Trees%d" % i, rounds[i], round_xf[i], _tints(round_xf[i].size()), true)
	for i in SMALL_MODELS:
		_add_multi(root, "SmallTrees%d" % i, smalls[i], small_xf[i], _tints(small_xf[i].size()), false)
	for i in BAMBOO_MODELS:
		_add_multi(root, "Bamboo%d" % i, canes[i], cane_xf[i], _tints(cane_xf[i].size()), false)
	for i in FERN_MODELS:
		_add_multi(root, "Ferns%d" % i, ferns[i], fern_xf[i], _tints(fern_xf[i].size()), false, 360.0)
	for i in LEAF_MODELS:
		_add_multi(root, "BigLeaves%d" % i, big_leaves[i], leaf_xf[i], _tints(leaf_xf[i].size()), false, 360.0)
	_add_multi(root, "Bushes", models.bush, bushes, bush_colors, false, 420.0)


## Cada borde del suelo de la selva (de afuera y de los agujeros), con sus
## normales hacia el barro: [borde, normales].
func _ground_rings() -> Array:
	var out := []
	for r in _ground.size():
		for i in (_ground[r] as Array).size():
			out.append([_ground[r][i], _ground_normals[r][i]])
	return out


## Un helecho, una planta de hojas grandes o un arbusto (solo en el suelo de
## la selva, sin que las hojas lleguen al barro).
func _cover_at(ferns: Array, leaves: Array, bushes: Array[Transform3D], colors: Array[Color], p: Vector2, size: float) -> void:
	var depth := _ground_depth(p)
	if depth <= 0.0:
		return
	var roll := _rng.randf()
	if roll < 0.4:
		var s := minf(_rng.randf_range(0.6, 1.6) * size, depth * 0.9)
		if s >= 0.45:
			ferns[_rng.randi() % FERN_MODELS].append(_placed(p, Vector2.RIGHT.rotated(_rng.randf() * TAU), 0.0, s, 0.05))
	elif roll < 0.7:
		var s := minf(_rng.randf_range(0.7, 1.3) * size, depth * 0.6)
		if s >= 0.45:
			leaves[_rng.randi() % LEAF_MODELS].append(_placed(p, Vector2.RIGHT.rotated(_rng.randf() * TAU), 0.0, s, 0.0))
	else:
		var r := minf(_rng.randf_range(0.5, 1.2) * size, depth * 0.8)
		if r < 0.35:
			return
		var tall := _rng.randf_range(0.7, 1.3)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(r, r * tall, r))
		bushes.append(Transform3D(basis, Vector3(p.x, GROUND_Y + r * tall * 0.35, p.y)))
		colors.append(Color("0f3312").lerp(Color("3f7f2a"), _rng.randf()))


## Una planta en `p`, girada hacia `dir` e inclinada `lean` rad hacia allá.
func _placed(p: Vector2, dir: Vector2, lean: float, size: float, lift: float = -0.2) -> Transform3D:
	var yaw := atan2(-dir.y, dir.x)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -lean)
	return Transform3D(basis.scaled(Vector3.ONE * size), Vector3(p.x, GROUND_Y + lift, p.y))


func _lists(count: int) -> Array:
	var out := []
	for i in count:
		out.append([] as Array[Transform3D])
	return out


## Un tono por planta (más claro o más oscuro).
func _tints(count: int) -> Array[Color]:
	var out: Array[Color] = []
	for i in count:
		out.append(Color.WHITE.lerp(Color(0.6, 0.7, 0.6), _rng.randf()))
	return out


func _bush_mesh() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 7
	m.rings = 4
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	return m


## Las plantas de un modelo, todas juntas (si no hay ninguna, nada: las
## orillas chicas no tienen de todo).
func _add_multi(root: Node3D, node_name: String, mesh: Mesh, items: Array[Transform3D], colors: Array[Color], shadows: bool, range_end: float = 0.0) -> void:
	if items.is_empty():
		return
	var mmi := _multi(node_name, mesh, items, colors, shadows)
	mmi.visibility_range_end = range_end
	root.add_child(mmi)


func _multi(node_name: String, mesh: Mesh, items: Array[Transform3D], colors: Array[Color], shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
