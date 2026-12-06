class_name JungleCanopyPiece
extends MapPiece
## Techo de selva: en la zona dibujada, el río queda bajo la selva. Árboles
## gigantes que crecen en las orillas (en las orillas de selva y en cualquier
## tierra: islas, rocas) se tiran sobre el agua: el tronco sube inclinado,
## las ramas cruzan por arriba de la pista y la copa se junta con la de los
## árboles de la otra orilla. Arriba no se ve el cielo: solo los agujeros por
## donde entra el sol, cada uno con su haz de luz y su mancha de sol en el
## agua (ver _add_light). De las ramas cuelgan lianas (largas sobre la orilla,
## cortas sobre el agua).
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
## de lejos, entre los troncos, no se ve cielo sino esa bruma (ver _shade). Y
## la selva sigue hasta el horizonte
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
## Lo que se armó, para los tests (sin pantalla, un MultiMesh no guarda
## dónde va cada copia): cada árbol ([partes, transformación]) y cada haz.
var _placed: Array = []
var _beam_xforms: Array[Transform3D] = []
## La máscara de los agujeros de luz (ver _add_light) y cómo se lee.
var _light_mask: Image
var _light_rect := Rect2()
var _light_slant := Vector2.ZERO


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


## Cada árbol del techo: [[malla de madera, malla de hojas], transformación].
func placed_trees() -> Array:
	return _placed


## Cada haz de luz: va de la mancha en el agua (el origen) hasta adentro de
## las hojas (origen + eje y).
func beam_transforms() -> Array[Transform3D]:
	return _beam_xforms


## Cuánta luz de los agujeros pasa por el punto `w` (0 a 1): lo mismo que
## light_hole_at en light_holes.gdshaderinc (más de 0,5: ahí no hay hojas).
func light_at(w: Vector3) -> float:
	if _light_mask == null:
		return 0.0
	var q := Vector2(w.x, w.z) + _light_slant * w.y
	var uv := (q - _light_rect.position) / _light_rect.size
	if uv.x <= 0.0 or uv.y <= 0.0 or uv.x >= 1.0 or uv.y >= 1.0:
		return 0.0
	var px := Vector2i(int(uv.x * _light_mask.get_width()), int(uv.y * _light_mask.get_height()))
	return _light_mask.get_pixelv(px).r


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
		models.append({"parts": JungleModels.parts(d.name, leaf_color), "reach": float(d.reach), "blobs": blobs})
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
		_placed.append([models[mi].parts, xf])
		for bl in model.blobs:
			var w: Vector3 = xf * (bl[0] as Vector3)
			var r: Vector3 = bl[1]
			var ck := Vector2i(floori(w.x / COVER_CELL), floori(w.z / COVER_CELL))
			if not _cover.has(ck):
				_cover[ck] = []
			_cover[ck].append([Vector2(w.x, w.z), minf(r.x * stretch, r.z) * 0.85])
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
	_add_light(course, root, rng)
	if horizon:
		_add_far_jungle(course, root, rng)
	_shade(course)


## Si toda la pista va bajo el techo, la luz de todo el mapa es de selva: el
## sol entra apenas (lo que llega por los agujeros son las manchas de sol y
## los haces), la luz de alrededor es verdosa y tenue (la que rebota en las
## hojas: es un lugar cerrado), la bruma es verde oscura y de lejos todo se
## pierde en ella. El cielo también: abajo, entre los troncos, es esa bruma
## (no se ve el horizonte); arriba, por los agujeros, es el de la hora que
## sea (celeste de día, con estrellas de noche). El agua casi no refleja el
## cielo. Sobre lo que ya puso la hora (atardecer, noche).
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
	var fog := FOG.darkened(0.55 * dark)
	var world_env := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env and world_env.environment:
		var env := world_env.environment.duplicate() as Environment
		env.fog_light_color = env.fog_light_color.lerp(fog, 0.9)
		env.fog_density = maxf(env.fog_density, FOG_DENSITY)
		env.ambient_light_color = env.ambient_light_color.lerp(AMBIENT, 0.7)
		env.ambient_light_energy *= AMBIENT_ENERGY
		if env.sky and env.sky.sky_material is ShaderMaterial:
			env.sky = env.sky.duplicate() as Sky
			var sky := env.sky.sky_material.duplicate() as ShaderMaterial
			env.sky.sky_material = sky
			sky.set_shader_parameter("ocean_color", fog)
			sky.set_shader_parameter("forest", 1.0)
			sky.set_shader_parameter("forest_color", fog)
		world_env.environment = env
	var sun := main.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.light_energy *= SUN
	var water := main.get_node_or_null("Water") as Water
	if water and water.shader_material():
		water.shader_material().set_shader_parameter("sky_tint", fog.lightened(0.1))
		# El sol no se refleja en el agua (las hojas lo tapan), salvo en las
		# manchas de luz.
		water.shader_material().set_shader_parameter("sun_specular", 0.1)


## La bruma de la selva (de día; de noche, más oscura).
const FOG := Color(0.1, 0.16, 0.1)
const FOG_DENSITY := 0.009
## La luz de alrededor: verdosa, y cuánta (sobre la de la hora).
const AMBIENT := Color(0.6, 0.85, 0.55)
const AMBIENT_ENERGY := 1.05
## Cuánto sol pasa por las hojas (el resto lo tapan).
const SUN := 0.36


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


## La luz que entra por las hojas: agujeros en el techo, cada pocos metros de
## río, cada uno con su mancha de sol en el agua y su haz de luz. Los tres
## salen de lo mismo: una máscara vista desde arriba con las manchas (ver
## light_holes.gdshaderinc). El agua la pinta (así la mancha sigue las olas),
## las hojas y la madera de la selva no se dibujan donde pasa esa luz (el
## agujero queda justo arriba de la mancha, inclinado como viene el sol, y
## por ahí se ve el cielo), y el haz baja por el agujero hasta la mancha, del
## mismo ancho. De noche, apenas (la luna).
func _add_light(course: Course, root: Node3D, rng: RandomNumberGenerator) -> void:
	var main := course.get_parent()
	var sun: DirectionalLight3D = main.get_node_or_null("Sun") as DirectionalLight3D if main else null
	var down := Vector3(0.25, -1.0, 0.15).normalized()
	var strength := 1.0
	var tone := Color(1.0, 0.93, 0.72)
	if sun:
		down = -sun.global_transform.basis.z
		strength = clampf(sun.light_energy, 0.0, 1.2)
		tone = tone * sun.light_color
	if down.y > -0.45:
		# Sol bajo: la luz igual baja bastante parada (si no, los agujeros
		# quedarían muy lejos de su mancha).
		down = Vector3(down.x, -0.45, down.z).normalized()
	var slant := Vector2(down.x, down.z) / -down.y
	# Dónde cae cada mancha (en el agua, sobre la pista o sus caminos).
	var spots: Array = []
	for route in _routes(course):
		var pts: PackedVector2Array = route[0]
		var closed: bool = route[1]
		var n := pts.size()
		var along := rng.randf_range(0.0, HOLE_STEP)
		for i in range(1, n):
			along += pts[i].distance_to(pts[i - 1])
			if along < HOLE_STEP:
				continue
			along = rng.randf_range(-HOLE_STEP * 0.25, HOLE_STEP * 0.25)
			var a := pts[i - 1]
			var b := pts[(i + 1) % n] if closed or i < n - 1 else pts[i]
			var t := (b - a).normalized()
			var p := pts[i] + Vector2(-t.y, t.x) * rng.randf_range(-1.0, 1.0) * maxf(course.half_width - 4.0, 0.0)
			if not covers(p.x, p.y):
				continue
			var near := false
			for q in spots:
				if p.distance_to(q[0]) < HOLE_STEP * 0.6:
					near = true
					break
			if near:
				continue
			# Cada claro distinto: casi siempre uno mediano; a veces uno finito,
			# uno ancho o un grupo de dos o tres finitos juntos.
			var roll := rng.randf()
			if roll < 0.2:
				spots.append([p, rng.randf_range(1.1, 1.6)])
			elif roll < 0.35:
				spots.append([p, rng.randf_range(3.4, 4.2)])
			elif roll < 0.55:
				var turn := rng.randf() * TAU
				for k in rng.randi_range(2, 3):
					var q2 := p + Vector2.RIGHT.rotated(turn + k * 2.1 + rng.randf_range(-0.4, 0.4)) * rng.randf_range(1.8, 3.2) * float(k > 0)
					spots.append([q2, rng.randf_range(0.9, 1.5)])
			else:
				spots.append([p, rng.randf_range(HOLE_SIZE.x, HOLE_SIZE.y)])
	if spots.is_empty():
		return
	# Cada haz baja un poco distinto (las hojas desvían la luz): unos grados
	# para cualquier lado de la dirección del sol.
	var dirs: Array[Vector3] = []
	for sp in spots:
		var axis := down.cross(Vector3.UP if absf(down.y) < 0.99 else Vector3.RIGHT).normalized().rotated(down, rng.randf() * TAU)
		dirs.append(down.rotated(axis, deg_to_rad(rng.randf_range(0.0, BEAM_SPREAD))))
	# La máscara: cada mancha es un círculo y un par más chicos corridos (así
	# el agujero no es redondo perfecto); 1 en el medio y 0 en el borde.
	var lo: Vector2 = spots[0][0]
	var hi: Vector2 = spots[0][0]
	for sp in spots:
		lo = lo.min(sp[0])
		hi = hi.max(sp[0])
	lo -= Vector2.ONE * (HOLE_SIZE.y * 1.6)
	hi += Vector2.ONE * (HOLE_SIZE.y * 1.6)
	var size := hi - lo
	var texel := clampf(maxf(size.x, size.y) / 1024.0, 0.35, 2.0)
	var w := int(ceil(size.x / texel))
	var h := int(ceil(size.y / texel))
	var img := Image.create(w, h, false, Image.FORMAT_L8)
	var data := PackedByteArray()
	data.resize(w * h)
	for i in spots.size():
		var c: Vector2 = spots[i][0]
		var r: float = spots[i][1]
		var blobs := [[c, r]]
		for k in 2:
			var dir := Vector2.RIGHT.rotated(rng.randf() * TAU)
			blobs.append([c + dir * r * rng.randf_range(0.35, 0.55), r * rng.randf_range(0.55, 0.75)])
		# Si este haz baja un poco torcido, el agujero lo sigue por las hojas
		# (en la máscara, eso es correrse un poco por cada metro de altura).
		var own := Vector2(dirs[i].x, dirs[i].z) / -dirs[i].y
		for f in [ceiling, ceiling + 4.0, ceiling + 8.0]:
			blobs.append([c + (slant - own) * f, r * 0.85])
		for bl in blobs:
			_stamp(data, w, h, ((bl[0] as Vector2) - lo) / texel, (bl[1] as float) / texel)
	img.set_data(w, h, false, Image.FORMAT_L8, data)
	_light_mask = img
	_light_rect = Rect2(lo, Vector2(w * texel, h * texel))
	_light_slant = slant
	var params := {
		"light_holes": ImageTexture.create_from_image(img),
		"light_holes_rect": Vector4(lo.x, lo.y, w * texel, h * texel),
		"light_holes_slant": slant,
		"light_holes_from": ceiling - 1.0,
	}
	JungleModels.set_light_holes(self, params)
	root.tree_exiting.connect(JungleModels.clear_light_holes.bind(self))
	var water := main.get_node_or_null("Water") as Water if main else null
	if water and water.shader_material():
		var wm := water.shader_material()
		for k in params:
			wm.set_shader_parameter(k, params[k])
		var spot := tone * SPOT_LIGHT * strength
		wm.set_shader_parameter("light_spot", Vector3(spot.r, spot.g, spot.b))
	# Los haces: de la mancha para arriba, hacia el sol, hasta adentro de las
	# hojas (pasan por el agujero). Del ancho del agujero (lo de la máscara
	# que pasa de 0,5: un poco menos que el círculo grande).
	# Cada uno con su brillo (unos apenas se ven, otros fuertes) y su ritmo
	# (ver sunbeam.gdshader).
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _beam_mesh(BEAM_LIGHT * strength, tone)
	mm.instance_count = spots.size()
	var top_y := ceiling + BEAM_INTO_LEAVES
	for i in spots.size():
		var c: Vector2 = spots[i][0]
		var r: float = spots[i][1] * 0.72 * rng.randf_range(0.9, 1.0)
		var up := -dirs[i]
		var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(up)
		var beam := Transform3D(Basis(x * r, up * (top_y / up.y), z * r), Vector3(c.x, 0.0, c.y))
		mm.set_instance_transform(i, beam)
		_beam_xforms.append(beam)
		# Los finitos, más tenues; los anchos, más fuertes (y todos, distintos).
		var k := clampf(r / 2.0, 0.55, 1.2) * rng.randf_range(0.45, 1.25)
		mm.set_instance_color(i, Color(k, k, k, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Sunbeams"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	_beams = spots.size()


## Cada cuántos metros de río hay un agujero de luz, y de qué radio es su
## mancha (m; el agujero y el haz son un poco más angostos).
const HOLE_STEP := 21.0
const HOLE_SIZE := Vector2(2.4, 3.3)
## Cuánto aclara la mancha del agua y cuánto se ve el haz (con sol de día).
const SPOT_LIGHT := 0.42
const BEAM_LIGHT := 0.08
## Cuánto entra el haz en las hojas (m arriba del techo).
const BEAM_INTO_LEAVES := 6.0
## Cuánto se puede torcer cada haz de la dirección del sol (grados).
const BEAM_SPREAD := 3.5

const BEAM_SHADER := preload("res://world/pieces/lib/sunbeam.gdshader")


## Una mancha en la máscara: un círculo de radio `r` (en texels) en `c`, 1 en
## el medio y 0 en el borde (se queda con el más alto donde se pisan).
func _stamp(data: PackedByteArray, w: int, h: int, c: Vector2, r: float) -> void:
	for y in range(maxi(0, int(c.y - r)), mini(h, int(c.y + r) + 2)):
		for x in range(maxi(0, int(c.x - r)), mini(w, int(c.x + r) + 2)):
			var d2 := (Vector2(x + 0.5, y + 0.5) - c).length_squared() / (r * r)
			if d2 >= 1.0:
				continue
			var v := int((1.0 - d2) * 255.0)
			var i := y * w + x
			if v > data[i]:
				data[i] = v


## Un haz de luz: un cono abierto, de radio 1,25 abajo (y = 0, en el agua) a 1
## arriba (y = 1, en las hojas), que se apaga hacia abajo y en las puntas.
func _beam_mesh(alpha: float, tone: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 12
	# Anillos: abajo (casi nada), un poco más arriba (lo más fuerte) y arriba
	# (se apaga adentro de las hojas).
	var rings := [[0.0, 1.25, 0.25], [0.35, 1.15, 0.8], [0.8, 1.05, 1.0], [1.0, 1.0, 0.0]]
	for j in rings.size() - 1:
		var r0: Array = rings[j]
		var r1: Array = rings[j + 1]
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var b0 := Vector3(cos(a0) * r0[1], r0[0], sin(a0) * r0[1])
			var b1 := Vector3(cos(a1) * r0[1], r0[0], sin(a1) * r0[1])
			var t0 := Vector3(cos(a0) * r1[1], r1[0], sin(a0) * r1[1])
			var t1 := Vector3(cos(a1) * r1[1], r1[0], sin(a1) * r1[1])
			var cb := Color(tone.r, tone.g, tone.b, alpha * float(r0[2]))
			var ct := Color(tone.r, tone.g, tone.b, alpha * float(r1[2]))
			for v in [[b0, cb], [t0, ct], [t1, ct], [b0, cb], [t1, ct], [b1, cb]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	st.set_material(mat)
	return st.commit()
