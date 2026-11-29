class_name JungleCanopyPiece
extends MapPiece
## Techo de selva: en la zona dibujada, el río queda bajo la selva. Árboles
## gigantes que crecen en las orillas (en las orillas de selva y en cualquier
## tierra: islas, rocas) se tiran sobre el agua: el tronco sube inclinado,
## las ramas cruzan por arriba de la pista y la copa se junta con la de los
## árboles de la otra orilla. Arriba no se ve el cielo: solo agujeritos por
## donde entra el sol, con sus haces de luz, y la sombra de las hojas en el
## agua. De las ramas cuelgan lianas (largas sobre la orilla, cortas sobre el
## agua).
##
## Como en las cuevas, hay techo: debajo no se puede saltar hasta las hojas
## (se sube más despacio y se frena antes), y la cámara tampoco llega.
##
## Los árboles se plantan siguiendo la pista y sus caminos alternativos: cada
## pocos metros, de un lado o del otro, donde está la orilla más cercana. Sin
## orilla cerca no hay árbol (el techo necesita de dónde agarrarse).
##
## Bajo el techo la luz es de selva: el sol entra apenas (manchas de sol en el
## agua y haces por los agujeros, cerca y lejos), la bruma es verde oscura y
## el horizonte del cielo también. Y la selva sigue hasta el horizonte
## (`horizon`): alrededor de la tierra que rodea el río, suelo de selva que
## tapa el mar, árboles altos y al fondo una pared de copas que se pierde en
## la bruma. Así no se ve que el mapa es una isla: estás adentro de la selva.
##
## Los árboles están hechos con Blender (tools/models/jungle.py, ver
## JungleModels). Para que no pese: pocos modelos repetidos con MultiMesh, en pedazos del mapa (así se dibuja solo lo que se
## ve).

const REQUIRED := ["shape"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Techo de selva", "place": "shape", "zone": true, "what": "un techo de selva",
	"hint": "Dibujá la zona del río que queda bajo la selva y cerrala tocando el primer punto. Ahí los árboles de las orillas cruzan por arriba de la pista y tapan el cielo. No se puede saltar más alto que sus hojas.",
	"fields": {
		"shape_seed": {"label": "Variante", "kind": "variant"},
	},
}

## Zona del río tapada por la selva: [[x, z], ...] (puntos y manijas, como una isla).
var shape: Array = []
## Altura del techo (m): lo más bajo de las hojas sobre el agua. Se salta hasta 4 m menos.
var ceiling: float = 13.5
## Color de las hojas
var leaf_color: Color = Color("1f5a1a")
## Selva hasta el horizonte (alrededor de la tierra que rodea el río)
var horizon: bool = true
var shape_seed: int = 1

## Cuánto más abajo de las hojas queda lo más alto que se salta (m): así la
## cámara, que va 2,7 m arriba del surfista, tampoco las toca.
const CLEAR := 4.0
## Cada cuántos metros de río sale un árbol (de un lado o del otro).
const STEP := 10.0
## Hasta cuántos metros del centro de la pista se busca la orilla.
const SEARCH := 48.0
## Cuánto adentro de la orilla va el tronco (m): detrás del barro.
const INLAND := 3.5
## Pedazos del mapa (m): cada uno se dibuja aparte (si se ve).
const CHUNK := 150.0
## Lo más lejos que se dibuja un árbol (m).
const VIEW := 320.0

var _outline := PackedVector2Array()
var _lo := Vector2.ZERO
var _hi := Vector2.ZERO
var _trees: int = 0
var _beams: int = 0
## Donde la copa tapa el cielo, vista desde arriba: [centro (x, z), radio],
## en una grilla de COVER_CELL metros (para buscar rápido).
var _cover: Dictionary = {}
const COVER_CELL := 12.0


func prepare(_course: Course) -> void:
	var bez := BezierShape.parse(shape)
	if not bez.is_valid():
		return
	_outline = bez.polygon(4.0)
	_lo = _outline[0]
	_hi = _outline[0]
	for p in _outline:
		_lo = _lo.min(p)
		_hi = _hi.max(p)


## true si (x, z) está bajo el techo.
func covers(x: float, z: float) -> bool:
	if _outline.is_empty() or x < _lo.x or z < _lo.y or x > _hi.x or z > _hi.y:
		return false
	return Geometry2D.is_point_in_polygon(Vector2(x, z), _outline)


## Lo más alto que llega un surfista acá (INF si no hay techo).
func top_at(x: float, z: float) -> float:
	return ceiling - CLEAR if covers(x, z) else INF


## Bajo el techo no se sube más que el techo (y se sube más despacio cuanto
## más cerca está), como en las cuevas.
func affect_rider(_course: Course, rider: Rider) -> bool:
	if not covers(rider.position.x, rider.position.z):
		return false
	var top := ceiling - CLEAR
	if rider.position.y > top:
		rider.position.y = top
		rider.vertical_speed = minf(rider.vertical_speed, 0.0)
	elif rider.vertical_speed > 0.0:
		var room := top - rider.position.y
		rider.vertical_speed = minf(rider.vertical_speed, sqrt(2.0 * rider.stats.gravity * room))
	return false


## Cuántos árboles y haces de luz tiene (para los tests).
func tree_count() -> int:
	return _trees


func beam_count() -> int:
	return _beams


## true si las hojas tapan el cielo arriba de (x, z).
func shaded(p: Vector2) -> bool:
	var k := Vector2i(floori(p.x / COVER_CELL), floori(p.y / COVER_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for c in _cover.get(k + Vector2i(dx, dz), []):
				if p.distance_squared_to(c[0]) < c[1] * c[1]:
					return true
	return false


func build(course: Course) -> void:
	if _outline.is_empty():
		push_error("jungle_canopy: la figura necesita al menos 3 puntos")
		return
	if course.track == null:
		return
	var ground: Array = course.registered("ground")
	var rng := RandomNumberGenerator.new()
	rng.seed = shape_seed
	# Los modelos (hechos con Blender, ver JungleModels): varios largos de
	# copa, con algunas variantes cada uno. Se hicieron para un techo; si el
	# de este mapa es otro, se estiran para arriba.
	var info := JungleModels.canopy_info()
	var lift := ceiling / float(info.ceiling)
	var models: Array = []
	var reaches: Array[float] = []
	for d in info.models:
		var blobs: Array = []
		for c in d.clumps:
			blobs.append([Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5])])
		var gaps: Array = []
		for g in d.gaps:
			gaps.append(Vector3(g[0], g[1], g[2]))
		models.append({"parts": JungleModels.parts(d.name, leaf_color), "reach": float(d.reach), "blobs": blobs, "gaps": gaps})
		if not reaches.has(float(d.reach)):
			reaches.append(float(d.reach))
	# Dónde va cada árbol.
	var placed: Array = []
	var bases := {}
	for route in _routes(course):
		var pts: PackedVector2Array = route[0]
		var closed: bool = route[1]
		var along := 0.0
		var n := pts.size()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		for i in n:
			if i > 0:
				along += pts[i].distance_to(pts[i - 1])
			if along < STEP and i > 0:
				continue
			along = 0.0
			var c := pts[i]
			if not covers(c.x, c.y):
				continue
			var a := pts[(i - 1 + n) % n] if closed or i > 0 else pts[i]
			var b := pts[(i + 1) % n] if closed or i < n - 1 else pts[i]
			var t := (b - a).normalized()
			if t == Vector2.ZERO:
				continue
			var nrm := Vector2(-t.y, t.x)
			side = -side
			var near := _shore(ground, c, nrm * side, course.half_width)
			var far := _shore(ground, c, -nrm * side, course.half_width)
			if near < 0.0:
				# De este lado no hay orilla: del otro.
				side = -side
				var swap := near
				near = far
				far = swap
			if near < 0.0:
				continue
			var out := nrm * side
			var base := c + out * (near + INLAND)
			if not _on_land(ground, base):
				base = c + out * (near + 1.5)
			var y := _ground_y(ground, base)
			if _taken(bases, base, STEP * 0.7):
				continue
			_take(bases, base)
			# La copa cruza hasta pasar el medio (los de enfrente tapan el resto).
			var across := (far if far > 0.0 else course.half_width + 4.0)
			var reach := clampf(near + INLAND + across * 0.65, 16.0, 46.0)
			placed.append([base, -out, reach, y])
	if placed.is_empty():
		return
	# Cada árbol, con el modelo más parecido (estirado lo que falte).
	var root := Node3D.new()
	root.name = "JungleCanopy"
	course.add_child(root, true)
	var chunks := {}
	var holes: Array = []
	for t in placed:
		var base: Vector2 = t[0]
		var dir: Vector2 = t[1]
		var reach: float = t[2]
		var y: float = t[3]
		var best := reaches[0]
		for r in reaches:
			if absf(r - reach) < absf(best - reach):
				best = r
		var options: Array[int] = []
		for k in models.size():
			if models[k].reach == best:
				options.append(k)
		var mi := options[rng.randi() % options.size()]
		var model: Dictionary = models[mi]
		var stretch := reach / float(model.reach)
		var turn := rng.randf_range(-0.3, 0.3)
		var d := dir.rotated(turn)
		var xa := Vector3(d.x, 0.0, d.y)
		var xf := Transform3D(Basis(xa * stretch, Vector3.UP * lift, xa.cross(Vector3.UP)), Vector3(base.x, y - 0.2, base.y))
		var key := Vector2i(floori(base.x / CHUNK), floori(base.y / CHUNK))
		if not chunks.has(key):
			chunks[key] = {}
		if not chunks[key].has(mi):
			chunks[key][mi] = [] as Array[Transform3D]
		chunks[key][mi].append(xf)
		for bl in model.blobs:
			var w: Vector3 = xf * (bl[0] as Vector3)
			var r: Vector3 = bl[1]
			var ck := Vector2i(floori(w.x / COVER_CELL), floori(w.z / COVER_CELL))
			if not _cover.has(ck):
				_cover[ck] = []
			_cover[ck].append([Vector2(w.x, w.z), minf(r.x * stretch, r.z) * 0.85])
		for g in model.gaps:
			var w: Vector3 = xf * (g as Vector3)
			holes.append(Vector2(w.x, w.z))
		_trees += 1
	# Cada pedazo, cada modelo en dos partes (madera y hojas). El techo no
	# hace sombra de verdad: la luz de abajo ya es de sombra (ver _shade) y lo
	# que entra por los agujeros son las manchas de sol y los haces. Así se ve
	# igual cerca y lejos (las sombras de verdad llegan solo a 50 m) y pesa
	# mucho menos.
	for key in chunks:
		for mi in chunks[key]:
			var items: Array[Transform3D] = chunks[key][mi]
			for part in 2:
				var part_mesh: Mesh = models[mi].parts[part]
				if part_mesh == null:
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = part_mesh
				mm.instance_count = items.size()
				for i in items.size():
					mm.set_instance_transform(i, items[i])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "%s_%d_%d_%d" % ["Leaves" if part == 1 else "Wood", key.x, key.y, mi]
				mmi.multimesh = mm
				mmi.visibility_range_end = VIEW
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mmi)
	_add_beams(course, root, holes, rng)
	if horizon:
		_add_far_jungle(course, root, rng)
	_shade(course)


## Si toda la pista va bajo el techo, la luz de todo el mapa es de selva: el
## sol entra apenas (lo que llega por los agujeros son las manchas de sol y
## los haces), la luz de alrededor es verdosa (la que rebota en las hojas), la
## bruma es verde oscura (de lejos todo se pierde entre las hojas) y el
## horizonte del cielo también (no hay mar). El agua casi no refleja el cielo
## ni brilla con el sol. Sobre lo que ya puso la hora (atardecer, noche).
func _shade(course: Course) -> void:
	var n := 48
	for i in n:
		var p := course.track.position_at(TAU * i / n)
		if not covers(p.x, p.z):
			return
	var main := course.get_parent()
	if main == null:
		return
	var dark := DayTime.darkness(course)
	var world_env := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env and world_env.environment:
		var env := world_env.environment.duplicate() as Environment
		env.fog_light_color = env.fog_light_color.lerp(FOG.darkened(0.6 * dark), 0.85)
		env.fog_density = maxf(env.fog_density, FOG_DENSITY)
		env.ambient_light_color = env.ambient_light_color.lerp(AMBIENT, 0.7)
		env.ambient_light_energy *= 1.4
		if env.sky and env.sky.sky_material is ShaderMaterial:
			env.sky = env.sky.duplicate() as Sky
			var sky := env.sky.sky_material.duplicate() as ShaderMaterial
			env.sky.sky_material = sky
			sky.set_shader_parameter("ocean_color", FOG.darkened(0.2 + 0.6 * dark))
		world_env.environment = env
	var sun := main.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.light_energy *= SUN
	var water := main.get_node_or_null("Water") as Water
	if water and water.shader_material():
		var wm := water.shader_material()
		wm.set_shader_parameter("sun_glitter", 0.15)
		wm.set_shader_parameter("sky_tint", FOG.lightened(0.15))


const FOG := Color(0.17, 0.26, 0.16)
const FOG_DENSITY := 0.0085
const AMBIENT := Color(0.6, 0.85, 0.55)
## Cuánto sol pasa por las hojas (el resto lo tapan).
const SUN := 0.45


## Selva de lejos, alrededor de la tierra que rodea el río (el borde de tierra
## más grande que encierra la pista; sin eso no hay): suelo de selva hasta el
## horizonte (tapa el mar), árboles altos en una franja de FAR_BAND metros y,
## más allá, una pared de copas que se pierde en la bruma.
func _add_far_jungle(course: Course, root: Node3D, rng: RandomNumberGenerator) -> void:
	var start := course.track.position_at(0.0)
	var s2 := Vector2(start.x, start.z)
	var edge := PackedVector2Array()
	var best := 0.0
	for o in course.land_outlines():
		var a := absf(LandRegion.area(o))
		if a > best and Geometry2D.is_point_in_polygon(s2, o):
			best = a
			edge = o
	if edge.is_empty():
		return
	edge = LandRegion.ccw(edge)
	var lo := edge[0]
	var hi := edge[0]
	for q in edge:
		lo = lo.min(q)
		hi = hi.max(q)
	var mid := (lo + hi) * 0.5
	# El suelo: todo menos lo de adentro de la orilla de afuera (un poco
	# metido debajo de su selva, así no queda una rendija de agua).
	var hole := PackedVector2Array()
	for h in Geometry2D.offset_polygon(edge, -8.0):
		if not Geometry2D.is_polygon_clockwise(h) and absf(LandRegion.area(h)) > absf(LandRegion.area(hole)):
			hole = h
	if hole.is_empty():
		return
	var r := FAR_FLOOR
	var region: Array[PackedVector2Array] = [PackedVector2Array([mid + Vector2(-r, -r), mid + Vector2(r, -r), mid + Vector2(r, r), mid + Vector2(-r, r)]), hole]
	region[0] = LandRegion.ccw(region[0])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in LandRegion.triangulate(region):
		st.set_normal(Vector3.UP)
		st.set_color(FLOOR_COLOR)
		st.add_vertex(Vector3(q.x, FLOOR_Y, q.y))
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "FarFloor"
	floor_mi.mesh = st.commit()
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(floor_mi)
	# Árboles altos en la franja de afuera.
	var band := PackedVector2Array()
	for b in Geometry2D.offset_polygon(edge, FAR_BAND):
		if not Geometry2D.is_polygon_clockwise(b) and absf(LandRegion.area(b)) > absf(LandRegion.area(band)):
			band = b
	var models: Array[Mesh] = []
	for k in 3:
		models.append(JungleModels.mesh("far_tree_%d" % k, leaf_color))
	var chunks := {}
	var spacing := 19.0
	var x := lo.x - FAR_BAND
	while x < hi.x + FAR_BAND:
		var z := lo.y - FAR_BAND
		while z < hi.y + FAR_BAND:
			var p := Vector2(x, z) + Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)) * spacing
			z += spacing
			if not Geometry2D.is_point_in_polygon(p, band) or Geometry2D.is_point_in_polygon(p, edge):
				continue
			var s := rng.randf_range(0.85, 1.25)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, FLOOR_Y - 0.3, p.y))
			_chunk_add(chunks, p, rng.randi() % models.size(), xf)
		x += spacing
	_add_chunks(root, "FarTrees", chunks, models, FAR_VIEW)
	# La pared del fondo: dos filas de selva tupida, del suelo para arriba.
	var wall_models: Array[Mesh] = []
	for k in 2:
		wall_models.append(JungleModels.mesh("far_wall_%d" % k, leaf_color))
	var wall := {}
	for row in 2:
		for ring in Geometry2D.offset_polygon(edge, FAR_BAND + 30.0 + row * 18.0, Geometry2D.JOIN_ROUND):
			if Geometry2D.is_polygon_clockwise(ring):
				continue
			var along := 0.0
			for i in ring.size():
				along += ring[i].distance_to(ring[(i + 1) % ring.size()])
				if along < 14.0:
					continue
				along = rng.randf_range(0.0, 4.0)
				var s := rng.randf_range(1.0, 1.4)
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(ring[i].x, FLOOR_Y - 0.5, ring[i].y))
				_chunk_add(wall, ring[i], rng.randi() % wall_models.size(), xf)
	_add_chunks(root, "FarWall", wall, wall_models, 0.0)


func _chunk_add(chunks: Dictionary, p: Vector2, model: int, xf: Transform3D) -> void:
	var key := Vector3i(floori(p.x / CHUNK), floori(p.y / CHUNK), model)
	if not chunks.has(key):
		chunks[key] = [] as Array[Transform3D]
	chunks[key].append(xf)


## Un MultiMesh por pedazo y modelo (así se dibuja solo lo que se ve).
func _add_chunks(root: Node3D, prefix: String, chunks: Dictionary, models: Array[Mesh], view: float) -> void:
	for key in chunks:
		var items: Array[Transform3D] = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = models[key.z]
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d_%d" % [prefix, key.x, key.y, key.z]
		mmi.multimesh = mm
		mmi.visibility_range_end = view
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)


## Selva de lejos: hasta dónde llega el suelo (m desde el medio del mapa), el
## ancho de la franja de árboles altos, a qué altura va el suelo (abajo del
## de las orillas, que lo tapa) y su color, y lo más lejos que se dibujan.
const FAR_FLOOR := 2500.0
const FAR_BAND := 80.0
const FLOOR_Y := 0.8
const FLOOR_COLOR := Color("1c2a14")
const FAR_VIEW := 700.0


## La pista y cada camino alternativo, como líneas: [[puntos, cerrada], ...].
func _routes(course: Course) -> Array:
	if course.track is PathTrack:
		var pt := course.track as PathTrack
		var out := [[pt.points, true]]
		for b in pt.branches:
			out.append([b.points, false])
		return out
	var pts := PackedVector2Array()
	var n := maxi(int(course.track.length() / 2.0), 32)
	for i in n:
		var p := course.track.position_at(TAU * i / n)
		pts.append(Vector2(p.x, p.z))
	return [[pts, true]]


## Distancia del centro de la pista a la primera tierra hacia `dir` (-1 si no
## hay hasta SEARCH metros).
func _shore(ground: Array, c: Vector2, dir: Vector2, half_width: float) -> float:
	var d := half_width + 0.5
	while d <= SEARCH:
		if _on_land(ground, c + dir * d):
			return d
		d += 1.0
	return -1.0


func _on_land(ground: Array, p: Vector2) -> bool:
	return _ground_y(ground, p) > -INF


## Altura del suelo en `p` (-INF si es agua).
func _ground_y(ground: Array, p: Vector2) -> float:
	var y := -INF
	for g in ground:
		y = maxf(y, g.ground_y(p))
	return y


func _taken(grid: Dictionary, p: Vector2, gap: float) -> bool:
	var k := Vector2i(floori(p.x / 10.0), floori(p.y / 10.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q in grid.get(k + Vector2i(dx, dz), []):
				if p.distance_to(q) < gap:
					return true
	return false


func _take(grid: Dictionary, p: Vector2) -> void:
	var k := Vector2i(floori(p.x / 10.0), floori(p.y / 10.0))
	if not grid.has(k):
		grid[k] = []
	grid[k].append(p)


## Haces de sol por los agujeros que de verdad quedan abiertos (que ninguna
## otra copa tapa) y que caen sobre el río. Inclinados como viene el sol; de
## noche, apenas (la luna).
func _add_beams(course: Course, root: Node3D, holes: Array, rng: RandomNumberGenerator) -> void:
	var sun: DirectionalLight3D = null
	if course.get_parent():
		sun = course.get_parent().get_node_or_null("Sun") as DirectionalLight3D
	var down := Vector3(0.25, -1.0, 0.15).normalized()
	var strength := 1.0
	if sun:
		down = -sun.global_transform.basis.z
		strength = clampf(sun.light_energy, 0.0, 1.2)
	if down.y > -0.3:
		# Sol muy bajo: los haces irían casi acostados.
		down = Vector3(down.x, -0.3, down.z).normalized()
	# Los agujeros que de verdad quedan abiertos sobre el río: en todos, una
	# mancha de sol en el agua; en algunos (separados), además un haz.
	var open: Array[Vector2] = []
	var picked: Array[Vector2] = []
	for h in holes:
		var p: Vector2 = h
		if shaded(p) or not covers(p.x, p.y):
			continue
		if absf(course.track.locate_route(Vector3(p.x, 0.0, p.y)).y) > course.half_width + 10.0:
			continue
		var near_spot := false
		for q in open:
			if p.distance_to(q) < 6.0:
				near_spot = true
				break
		if near_spot:
			continue
		open.append(p)
		var near := false
		for q in picked:
			if p.distance_to(q) < 24.0:
				near = true
				break
		if not near:
			picked.append(p)
	if picked.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _beam_mesh(0.07 * strength)
	mm.instance_count = picked.size()
	var top_y := ceiling + 1.0
	var length := top_y / -down.y
	for i in picked.size():
		var p := picked[i]
		var y := -down
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		var w := rng.randf_range(0.8, 1.3)
		var basis := Basis(x * w, y * length, z * w)
		mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, top_y, p.y) + down * length))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Sunbeams"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	_beams = picked.size()
	# Donde cae cada haz, una mancha de sol en el agua (también lejos, donde
	# ya no llegan las sombras de verdad).
	var spots := MultiMesh.new()
	spots.transform_format = MultiMesh.TRANSFORM_3D
	spots.mesh = _spot_mesh(0.22 * strength)
	spots.instance_count = open.size()
	for i in open.size():
		var p := open[i] + Vector2(down.x, down.z) * length
		var s := rng.randf_range(1.0, 1.5)
		spots.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s * 1.4, 1.0, s)).rotated(Vector3.UP, rng.randf() * TAU), Vector3(p.x, 0.12, p.y)))
	var smi := MultiMeshInstance3D.new()
	smi.name = "SunSpots"
	smi.multimesh = spots
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smi)


## Una mancha de sol en el agua: un círculo de 3 m que se apaga hacia el borde.
func _spot_mesh(alpha: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 12
	var center := Color(1.0, 0.95, 0.75, alpha)
	var rim := Color(1.0, 0.95, 0.75, 0.0)
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		for v in [[Vector3.ZERO, center], [Vector3(cos(a1), 0.0, sin(a1)) * 3.0, rim], [Vector3(cos(a0), 0.0, sin(a0)) * 3.0, rim]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


## Un haz de luz: un cono abierto de 1 de alto (de y = 0, en el agua, a y = 1,
## en las hojas), que se apaga hacia abajo y en los bordes.
func _beam_mesh(alpha: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var b0 := Vector3(cos(a0) * 2.6, 0.0, sin(a0) * 2.6)
		var b1 := Vector3(cos(a1) * 2.6, 0.0, sin(a1) * 2.6)
		var t0 := Vector3(cos(a0) * 1.5, 1.0, sin(a0) * 1.5)
		var t1 := Vector3(cos(a1) * 1.5, 1.0, sin(a1) * 1.5)
		var top := Color(1.0, 0.93, 0.72, alpha)
		var bottom := Color(1.0, 0.93, 0.72, alpha * 0.15)
		for v in [[b0, bottom], [t0, top], [t1, top], [b0, bottom], [t1, top], [b1, bottom]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()
