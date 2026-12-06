class_name TrickWorld
extends Node3D
## Mapas del modo trucos (ver TrickAttack): mar abierto con olas como en el
## modo libre y algo en el medio. Por ahora hay uno solo: una isla grande, con
## un cerro con selva y un faro, y mucha gente en la playa.
##
## Se sale desde la playa de la salida (LAUNCH_ANGLE: tribunas, un arco y el
## público más apretado), mirando hacia el mar con la isla detrás (ver
## spawn_point). Subirse a la arena tira al surfista (queda afuera, en el agua).
##
## El público está tranquilo y alienta cuando alguien pasa cerca; con un combo
## grande o un trucazo se enloquece toda la isla (`fever`, ver CrowdDirector).
##
## Los mapas están en TrickMaps (agregar uno = agregar una entrada ahí y, si
## trae algo nuevo, armarlo en `_build_map`).

const MAPS := TrickMaps.MAPS

const SAND_Y := 0.55
const GRASS_Y := 0.85
const SAND_COLOR := Color("f2d8a0")
const GRASS_COLOR := Color("3f7f2c")
const JUNGLE_COLOR := Color("28591f")
## Ancho de la playa, de la orilla al pasto (m); en la playa de la salida, más.
const BEACH := 13.0
const LAUNCH_BEACH := 27.0
## Distancia de la orilla a la que tira al surfista (la playa entra al agua).
const SHORE := 1.5
## Puntos del contorno de la isla.
const OUTLINE_POINTS := 144
## Árboles de la selva de la isla: [modelo, color de las hojas, tamaño] (los
## modelos miden unos 25 m el gigante y 12 m los redondos).
const TREES := [
	["tree_giant_0", "2f6b25", 0.76],
	["tree_round_0", "3a7a2a", 1.0],
	["tree_round_1", "2c6a2f", 0.86],
	["tree_round_2", "3f7f2c", 0.5],
]
## Cuánto se sale el contorno del círculo (m): que no se vea hecho con compás.
const WOBBLE := 11.0
## Altura del cerro del medio (m).
const HILL := 16.0
## Anillos de la malla del cerro.
const HILL_RINGS := 12
## Dónde queda la playa de la salida (ángulo visto desde arriba: +Z) y cuánto
## ocupa para cada lado (rad): ahí la orilla es pareja y la playa, más ancha.
const LAUNCH_ANGLE := PI * 0.5
const LAUNCH_HALF := 0.5
## La salida: a cuántos metros de la orilla, en el agua, y cuánto hay entre un
## surfista y otro.
const SPAWN_OFF := 5.0
const SPAWN_GAP := 3.0
## Público: puntos de fiesta alrededor de la isla (uno cada tanto, en rad) y
## cuánta orilla ocupa cada uno para cada lado (m).
const PARTY_EVERY := 0.5
const PARTY_HALF := 6.5
## Filas de gente parada en la orilla: a cuántos metros de la orilla va cada
## una y cuánto hay entre uno y otro de la misma fila (m). Van intercaladas.
const ROWS: Array[float] = [1.0, 2.1, 3.2]
const ROW_STEP := 1.3
## En cuántos gajos se reparte el público de la orilla (cada uno se deja de
## dibujar de lejos por separado).
const SECTORS := 6
## Lugar que ocupa cada cosa del público (radio en m) y el tamaño de su sombra.
const CROWD_ROOM := {"stand": 0.55, "chair": 0.6, "lounger": 0.65, "towel": 0.7, "umbrella": 0.25, "flag": 0.3,
	"tent": 2.4}
const SHADOW_SIZE := {"stand": Vector2(1.0, 1.0), "sit": Vector2(1.1, 1.2), "sitground": Vector2(1.1, 1.3),
	"chair": Vector2(0.9, 0.9), "lie": Vector2(1.1, 2.3), "lounger": Vector2(0.9, 2.4),
	"umbrella": Vector2(3.0, 3.0), "tent": Vector2(5.0, 4.0)}
## Con un combo de este multiplicador el público empieza a enloquecerse, y con
## este otro ya está con todo.
const FEVER_FROM := 2.0
const FEVER_FULL := 6.0
## Un trucazo (saltar el crucero, etc.) enloquece a todos durante esto (s).
const TRUCAZO_FEVER := 6.0

## El mapa que se armó (una entrada de MAPS).
var map: Dictionary = MAPS[0]
## Radio de la isla (m): el del círculo; el contorno se sale un poco.
var island_radius: float = 95.0
## Contorno de la isla visto desde arriba.
var outline := PackedVector2Array()
## Cuánta gente hay en la playa.
var crowd_count: int = 0
## Puntos de fiesta (para los tests).
var party_spots := PackedVector2Array()
## El que maneja cómo reacciona y suena el público.
var director: CrowdDirector

var _water: Water
var _rng := RandomNumberGenerator.new()
## Radio de la orilla y del pasto en cada punto del contorno.
var _radii := PackedFloat32Array()
var _grass_radii := PackedFloat32Array()
var _hill_noise := FastNoiseLite.new()
var _session: TrickAttack
var _fever_time: float = 0.0
## Lo que ya hay puesto del grupo de público que se está armando.
var _spots: Array[Vector2] = []
var _rooms: Array[float] = []


static func map_names() -> Array[String]:
	return TrickMaps.names()


static func map_for(index: int) -> Dictionary:
	return TrickMaps.map_for(index)


func _ready() -> void:
	add_to_group("trick_world")
	var session := GameSession.of(self)
	var index := session.config.trick_map if session else GameSettings.trick_map
	map = map_for(index)
	_rng.seed = 7
	_build_map()
	_water = GameSession.find_in_scene(self, "water") as Water
	if _water:
		# Sin pista: el agua de todo el mar es igual. La isla apaga las olas
		# grandes cerca de la orilla.
		_water.set_track(Vector2.ZERO, 0.0, 0.0)
		var land: Array[PackedVector2Array] = [outline]
		_water.set_land(land)
	_session = session as TrickAttack
	if _session:
		_session.trucazo.connect(func(_r: Rider, _kind: StringName, _text: String, _gained: int) -> void:
			_fever_time = TRUCAZO_FEVER)
		_session.combo_maximo.connect(func(_r: Rider, _bonus: int) -> void: _fever_time = TRUCAZO_FEVER)


func _exit_tree() -> void:
	# Los materiales del público se comparten entre partidas.
	for mat in BeachCrowd.materials():
		mat.set_shader_parameter("fever", 0.0)


func _process(delta: float) -> void:
	if director == null:
		return
	_fever_time = maxf(_fever_time - delta, 0.0)
	var want := 2.0 if _fever_time > 0.0 else 0.0
	if _session:
		for r in _session.combos:
			var c: TrickCombo = _session.combos[r]
			if c.chained():
				want = maxf(want, 2.0 * smoothstep(FEVER_FROM, FEVER_FULL, c.mult))
	director.fever = move_toward(director.fever, want, delta * (3.0 if want > director.fever else 0.6))


func _build_map() -> void:
	island_radius = float(map.radius)
	_shape()
	var island := Node3D.new()
	island.name = "Island"
	island.add_to_group("island")
	add_child(island)
	var sand := MeshInstance3D.new()
	sand.name = "Sand"
	sand.mesh = BeachMesh.build(outline, _normals(outline), SAND_Y, -1.8, 9.0, SAND_COLOR, 11)
	island.add_child(sand)
	island.add_child(_hill_mesh())
	_add_plants(island)
	_add_lighthouse(island)
	_add_arch(island)
	director = CrowdDirector.new()
	director.name = "CrowdDirector"
	add_child(director)
	_add_crowd(island)


# ---------------------------------------------------------------- la forma

## Arma el contorno de la isla y el del pasto: un círculo que se sale un poco
## para acá y para allá, salvo en la playa de la salida (pareja y más ancha).
func _shape() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.55
	var fine := FastNoiseLite.new()
	fine.seed = 9
	fine.frequency = 2.2
	_hill_noise.seed = 21
	_hill_noise.frequency = 0.018
	_radii.resize(OUTLINE_POINTS)
	_grass_radii.resize(OUTLINE_POINTS)
	outline = PackedVector2Array()
	for i in OUTLINE_POINTS:
		var a := TAU * i / OUTLINE_POINTS
		var free := 1.0 - launch_k(a)
		var c := cos(a)
		var s := sin(a)
		_radii[i] = island_radius + (noise.get_noise_2d(c, s) * WOBBLE + fine.get_noise_2d(c, s) * 1.2) * free
		var beach := lerpf(LAUNCH_BEACH, BEACH + fine.get_noise_2d(s, c) * 3.0, free)
		_grass_radii[i] = _radii[i] - beach
		outline.append(Vector2(c, s) * _radii[i])


## 0..1: cuánto es de la playa de la salida este ángulo.
static func launch_k(angle: float) -> float:
	return 1.0 - smoothstep(LAUNCH_HALF * 0.85, LAUNCH_HALF * 1.6, absf(angle_difference(angle, LAUNCH_ANGLE)))


## Radio de la orilla (el borde de arriba de la playa) hacia `angle` (m).
func radius_at(angle: float) -> float:
	return _lookup(_radii, angle)


## Radio del pasto hacia `angle` (m).
func grass_radius_at(angle: float) -> float:
	return _lookup(_grass_radii, angle)


func _lookup(table: PackedFloat32Array, angle: float) -> float:
	if table.is_empty():
		return island_radius
	var f := fposmod(angle, TAU) / TAU * table.size()
	var i := int(f) % table.size()
	return lerpf(table[i], table[(i + 1) % table.size()], f - floorf(f))


## Altura del suelo de la isla en `p` (arena o cerro).
func ground_y(p: Vector2) -> float:
	var d := p.length()
	var gr := grass_radius_at(atan2(p.y, p.x))
	if d >= gr:
		return SAND_Y
	var t := 1.0 - d / maxf(gr, 1.0)
	var bump := 0.55 + 0.9 * (0.5 + 0.5 * _hill_noise.get_noise_2d(p.x, p.y))
	return GRASS_Y + HILL * pow(smoothstep(0.0, 1.0, t), 1.25) * bump


## Un punto de la playa: a `arc` metros a lo largo de la orilla desde `angle`
## y `inland` metros tierra adentro.
func shore_point(angle: float, arc: float, inland: float) -> Vector2:
	var a := angle + arc / island_radius
	return Vector2(cos(a), sin(a)) * (radius_at(a) - inland)


## Normal hacia afuera de cada punto del contorno.
func _normals(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var t := poly[(i + 1) % n] - poly[(i + n - 1) % n]
		var nrm := Vector2(t.y, -t.x).normalized()
		out.append(nrm if nrm.dot(poly[i]) >= 0.0 else -nrm)
	return out


## El cerro: pasto que sube hacia el medio, más oscuro (selva) arriba.
func _hill_mesh() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := OUTLINE_POINTS
	var tone := FastNoiseLite.new()
	tone.seed = 5
	tone.frequency = 0.03
	# Anillos de afuera (el borde del pasto) hacia el medio.
	for j in HILL_RINGS:
		var t := float(j) / HILL_RINGS
		for i in n:
			var a := TAU * i / n
			var p := Vector2(cos(a), sin(a)) * _grass_radii[i] * (1.0 - t)
			var dark := clampf(t * 1.6, 0.0, 1.0) * 0.75 + tone.get_noise_2d(p.x, p.y) * 0.35
			st.set_color(GRASS_COLOR.lerp(JUNGLE_COLOR, clampf(dark, 0.0, 1.0)))
			st.add_vertex(Vector3(p.x, ground_y(p * 0.999), p.y))
	st.set_color(JUNGLE_COLOR)
	st.add_vertex(Vector3(0.0, ground_y(Vector2.ZERO), 0.0))
	var center := HILL_RINGS * n
	for j in HILL_RINGS:
		for i in n:
			var i2 := (i + 1) % n
			var a0 := j * n + i
			var a1 := j * n + i2
			if j == HILL_RINGS - 1:
				for k in [a0, center, a1]:
					st.add_index(k)
				continue
			var b0 := (j + 1) * n + i
			var b1 := (j + 1) * n + i2
			for k in [a0, b0, b1, a0, b1, a1]:
				st.add_index(k)
	st.generate_normals()
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mesh := st.commit()
	# El borde: una faldita que baja hasta la arena.
	var skirt := SurfaceTool.new()
	skirt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := GRASS_COLOR.darkened(0.12)
	for i in n:
		var i2 := (i + 1) % n
		var da := Vector2(cos(TAU * i / n), sin(TAU * i / n))
		var db := Vector2(cos(TAU * i2 / n), sin(TAU * i2 / n))
		var a0 := da * _grass_radii[i]
		var b0 := db * _grass_radii[i2]
		var a1 := a0 + da * 0.7
		var b1 := b0 + db * 0.7
		for v in [Vector3(a0.x, GRASS_Y, a0.y), Vector3(b0.x, GRASS_Y, b0.y), Vector3(b1.x, SAND_Y + 0.02, b1.y),
				Vector3(a0.x, GRASS_Y, a0.y), Vector3(b1.x, SAND_Y + 0.02, b1.y), Vector3(a1.x, SAND_Y + 0.02, a1.y)]:
			skirt.set_normal(Vector3.UP)
			skirt.set_color(side)
			skirt.add_vertex(v)
	skirt.set_material(mat)
	skirt.commit(mesh)
	var mi := MeshInstance3D.new()
	mi.name = "Grass"
	mi.mesh = mesh
	return mi


# ---------------------------------------------------------------- las plantas

## Palmeras altas e inclinadas hacia el mar en el borde del pasto; adentro,
## palmeras más chicas y derechas y árboles de selva; y helechos y arbustos al
## pie. Unos pocos modelos repetidos (MultiMesh).
func _add_plants(root: Node3D) -> void:
	var meshes: Array[Mesh] = []
	var lists: Array = []
	var add := func(mesh: Mesh) -> int:
		meshes.append(mesh)
		lists.append([] as Array[Transform3D])
		return meshes.size() - 1
	var tall: Array[int] = []
	for i in 4:
		tall.append(add.call(PalmMesh.build(31 + i, _rng.randf_range(8.5, 12.0), lerpf(0.35, 0.9, i / 3.0))))
	var mid: Array[int] = []
	for i in 3:
		mid.append(add.call(PalmMesh.build(57 + i, _rng.randf_range(6.5, 9.5), _rng.randf_range(0.0, 0.25), 0.5)))
	# Árboles de selva: los modelos de las pistas (ver JungleModels), achicados
	# para que el gigante no tape el faro.
	var trees: Array[int] = []
	var tree_scale: Array[float] = []
	for t: Array in TREES:
		trees.append(add.call(JungleModels.mesh(t[0], Color(t[1] as String))))
		tree_scale.append(t[2])
	var ferns: Array[int] = []
	for i in 2:
		ferns.append(add.call(PalmMesh.build(81 + i, _rng.randf_range(2.0, 3.0), 0.0, 0.3, false)))
	var bushes: Array[Transform3D] = []
	var bush_colors: Array[Color] = []
	var n := OUTLINE_POINTS

	# El borde del pasto: una vuelta de palmeras con huecos.
	var count := int(TAU * (island_radius - BEACH) / 5.5)
	for k in count:
		if _rng.randf() < 0.22:
			continue
		var a := TAU * (k + _rng.randf_range(-0.3, 0.3)) / count
		var out := Vector2(cos(a), sin(a))
		var p := out * (grass_radius_at(a) - _rng.randf_range(0.8, 4.0))
		var dir := out.rotated(_rng.randf_range(-0.5, 0.5))
		lists[tall[_rng.randi() % tall.size()]].append(_placed(p, dir, _rng.randf_range(0.8, 1.25)))
		for c in 2:
			_cover(lists, ferns, bushes, bush_colors, p + Vector2.RIGHT.rotated(_rng.randf() * TAU) * _rng.randf_range(0.6, 1.6))
	# Helechos y arbustos justo adentro del borde (tapan la costura con la arena).
	for i in n:
		if _rng.randf() < 0.3:
			continue
		var a := TAU * (i + _rng.randf()) / n
		_cover(lists, ferns, bushes, bush_colors, Vector2(cos(a), sin(a)) * (grass_radius_at(a) - _rng.randf_range(1.0, 3.0)))
	# Adentro: selva, cada vez más tupida hacia arriba.
	var placed: Array[Vector2] = []
	for k in 420:
		var a := _rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * sqrt(_rng.randf()) * (grass_radius_at(a) - 6.0)
		# El faro va en la cima: sin nada encima.
		if p.distance_to(_peak()) < 7.0:
			continue
		var crowded := false
		for q in placed:
			if q.distance_squared_to(p) < 30.0:
				crowded = true
				break
		if crowded:
			continue
		placed.append(p)
		var dir := Vector2.RIGHT.rotated(_rng.randf() * TAU)
		var roll := _rng.randf()
		var size := _rng.randf_range(0.8, 1.2)
		if roll < 0.45:
			lists[mid[_rng.randi() % mid.size()]].append(_placed(p, dir, size))
		elif roll < 0.55:
			lists[tall[_rng.randi() % tall.size()]].append(_placed(p, dir, size))
		else:
			var t := _rng.randi() % trees.size()
			lists[trees[t]].append(_placed(p, dir, size * tree_scale[t]))
		_cover(lists, ferns, bushes, bush_colors, p + dir * _rng.randf_range(1.5, 3.0))
	for i in meshes.size():
		var items: Array[Transform3D] = lists[i]
		if items.is_empty():
			continue
		var colors: Array[Color] = []
		for j in items.size():
			colors.append(Color.WHITE.lerp(Color(0.55, 0.68, 0.55), _rng.randf()))
		var mmi := _multi("Plants%d" % i, meshes[i], items, colors, not ferns.has(i))
		root.add_child(mmi)
	var bush := SphereMesh.new()
	bush.radius = 1.0
	bush.height = 2.0
	bush.radial_segments = 7
	bush.rings = 4
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	bush.material = mat
	root.add_child(_multi("Bushes", bush, bushes, bush_colors, false))


## Un helecho o un arbusto en `p` (si es pasto).
func _cover(lists: Array, ferns: Array[int], bushes: Array[Transform3D], colors: Array[Color], p: Vector2) -> void:
	if p.length() > grass_radius_at(atan2(p.y, p.x)) - 0.8:
		return
	var y := ground_y(p)
	if _rng.randf() < 0.5:
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.5)),
			Vector3(p.x, y + 0.05, p.y))
		(lists[ferns[_rng.randi() % ferns.size()]] as Array[Transform3D]).append(xf)
	else:
		var r := _rng.randf_range(0.5, 1.2)
		var tall := _rng.randf_range(0.7, 1.3)
		bushes.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(r, r * tall, r)),
			Vector3(p.x, y + r * tall * 0.35, p.y)))
		colors.append(Color("35702a").lerp(Color("4f8f33"), _rng.randf()))


## Una planta modelo en `p`, inclinada hacia `dir` (los modelos se arman
## inclinados hacia +X).
func _placed(p: Vector2, dir: Vector2, size: float) -> Transform3D:
	var basis := Basis(Vector3.UP, atan2(-dir.y, dir.x)).scaled(Vector3.ONE * size)
	return Transform3D(basis, Vector3(p.x, ground_y(p) - 0.3, p.y))


func _multi(node_name: String, mesh: Mesh, items: Array[Transform3D], colors: Array[Color],
		shadows: bool) -> MultiMeshInstance3D:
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
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


# ---------------------------------------------------------------- faro y arco

## La cima del cerro (donde va el faro).
var _peak_at := Vector2.INF


func _peak() -> Vector2:
	if _peak_at != Vector2.INF:
		return _peak_at
	var best := Vector2.ZERO
	var best_y := -INF
	for i in 24:
		for j in 6:
			var p := Vector2.RIGHT.rotated(TAU * i / 24.0) * (island_radius * 0.07 * j)
			var y := ground_y(p)
			if y > best_y:
				best_y = y
				best = p
	_peak_at = best
	return best


## Un faro en la cima: se ve desde todo el mar (sirve para ubicarse).
func _add_lighthouse(root: Node3D) -> void:
	var at := _peak()
	var base := Vector3(at.x, ground_y(at) - 0.6, at.y)
	var house := Node3D.new()
	house.name = "Lighthouse"
	house.position = base
	root.add_child(house)
	var white := ToonMaterial.make(Color("f4efe4"), 0.0)
	var red := ToonMaterial.make(Color("d8493d"), 0.0)
	var dark := ToonMaterial.make(Color("3a3f4a"), 0.0)
	var glow := ToonMaterial.flat(Color("ffe9a0"))
	# Torre a franjas, cada tramo un poco más fino.
	var bands := 5
	var height := 15.0
	var y := 0.0
	for k in bands:
		var r0 := lerpf(2.3, 1.45, float(k) / bands)
		var r1 := lerpf(2.3, 1.45, float(k + 1) / bands)
		house.add_child(_cylinder(r1, r0, height / bands, y, red if k % 2 == 1 else white))
		y += height / bands
	house.add_child(_cylinder(2.1, 2.1, 0.3, y, dark))
	house.add_child(_cylinder(1.15, 1.15, 1.8, y + 0.3, glow))
	house.add_child(_cylinder(0.05, 1.6, 1.4, y + 2.1, red))


func _cylinder(top: float, bottom: float, height: float, y: float, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 10
	m.rings = 1
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position.y = y + height * 0.5
	return mi


## El arco de la salida, en la orilla: dos postes de bambú, un cartel a cuadros
## y banderines.
func _add_arch(root: Node3D) -> void:
	var out := Vector2(cos(LAUNCH_ANGLE), sin(LAUNCH_ANGLE))
	var at := out * (radius_at(LAUNCH_ANGLE) - 0.4)
	var arch := Node3D.new()
	arch.name = "Arch"
	arch.position = Vector3(at.x, SAND_Y, at.y)
	arch.rotation.y = atan2(out.x, out.y)
	root.add_child(arch)
	var bamboo := ToonMaterial.make(BeachCrowd.BAMBOO, 0.0)
	var half := 5.4
	var top := 6.0
	for side in [-1.0, 1.0]:
		var post := _cylinder(0.14, 0.2, top + 1.0, -1.0, bamboo)
		post.position.x = half * float(side)
		arch.add_child(post)
	# Cartel a cuadros (dos filas).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 18
	var cell := half * 2.0 / cols
	for row in 2:
		for c in cols:
			var color := Color("f4efe4") if (row + c) % 2 == 0 else Color("e8553f")
			var x0 := -half + c * cell
			var y0 := top - 0.2 - (row + 1) * cell
			var quad := [Vector3(x0, y0, 0.0), Vector3(x0 + cell, y0, 0.0), Vector3(x0 + cell, y0 + cell, 0.0),
				Vector3(x0, y0 + cell, 0.0)]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.BACK)
				st.set_color(color)
				st.add_vertex(quad[k])
	# Banderines colgando debajo.
	var pennants := 14
	var colors := [Color("ffd24a"), Color("3fb4d8"), Color("e8553f"), Color("6fcf6a")]
	for k in pennants:
		var x0 := -half + (k + 0.15) * half * 2.0 / pennants
		var w := half * 2.0 / pennants * 0.7
		var y0 := top - 0.2 - 2.0 * cell - 0.05
		for v in [Vector3(x0, y0, 0.0), Vector3(x0 + w, y0, 0.0), Vector3(x0 + w * 0.5, y0 - 0.6, 0.0)]:
			st.set_normal(Vector3.BACK)
			st.set_color(colors[k % colors.size()])
			st.add_vertex(v)
	var mat := ToonMaterial.flat(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var banner := MeshInstance3D.new()
	banner.name = "Banner"
	banner.mesh = st.commit()
	arch.add_child(banner)


# ---------------------------------------------------------------- el público

## Mucha gente: la playa de la salida llena (tribunas, filas de gente en la
## orilla, carpas) y puntos de fiesta todo alrededor de la isla, con rincones
## tranquilos entre uno y otro. Cada gajo de la isla va en sus propias
## MultiMesh (de lejos no se dibuja).
func _add_crowd(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var groups := {}
	_launch_crowd(root, rng, _group(groups, "Launch"))
	var a := LAUNCH_ANGLE + LAUNCH_HALF + PARTY_EVERY * 0.6
	var last := LAUNCH_ANGLE + TAU - LAUNCH_HALF - PARTY_EVERY * 0.5
	while a < last:
		var lists := _group(groups, "Shore%d" % (int(fposmod(a, TAU) / TAU * SECTORS) % SECTORS))
		_party(lists, rng, a)
		_calm(lists, rng, a + PARTY_EVERY * 0.5)
		a += PARTY_EVERY
	for group_name in groups:
		var holder := Node3D.new()
		holder.name = "Crowd" + String(group_name)
		root.add_child(holder)
		var lists: Dictionary = groups[group_name]
		for model in lists:
			var mmi := BeachCrowd.multimesh(String(model), String(model), lists[model][0], lists[model][1])
			holder.add_child(mmi)
			if BeachCrowd.is_person(String(model)):
				mmi.add_to_group("trick_crowd")
				crowd_count += mmi.multimesh.instance_count


func _group(groups: Dictionary, group_name: String) -> Dictionary:
	if not groups.has(group_name):
		groups[group_name] = {}
	return groups[group_name]


## La playa de la salida: un pasillo en el medio (por ahí salen los
## surfistas), filas de gente apretada a los dos lados, dos tribunas atrás,
## carpas, banderas y unas sillas en las puntas.
func _launch_crowd(root: Node3D, rng: RandomNumberGenerator, lists: Dictionary) -> void:
	_spots.clear()
	_rooms.clear()
	var hue := 0.02
	var center := shore_point(LAUNCH_ANGLE, 0.0, 6.0)
	party_spots.append(center)
	director.add_spot(Vector3(center.x, SAND_Y, center.y), 1.6)
	# Tribunas (con su gente haciendo la ola).
	for side: float in [-1.0, 1.0]:
		var arc := side * 17.0
		var p := shore_point(LAUNCH_ANGLE, arc, 11.0)
		var face := _out_at(LAUNCH_ANGLE, arc)
		var yaw := atan2(face.x, face.y)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, SAND_Y - 0.35, p.y))
		var stand_hue := hue + (0.0 if side < 0.0 else 0.55)
		var stand: Array[Transform3D] = [xf]
		var stand_c: Array[Color] = [BeachCrowd.custom(rng, stand_hue)]
		var big := BeachCrowd.multimesh("Grandstand%d" % int(side), "grandstand", stand, stand_c)
		big.visibility_range_end = 0.0
		root.add_child(big)
		var people := {}
		for spot in BeachCrowd.grandstand_spots():
			if rng.randf() < 0.1:
				continue
			var model := "stand%d" % (rng.randi() % BeachCrowd.STANDING)
			_add_item(people, model, xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), spot),
				BeachCrowd.custom(rng, stand_hue))
		var ola := Vector2(cos(yaw), -sin(yaw))
		for model in people:
			var mmi := BeachCrowd.multimesh("Grandstand%d_%s" % [int(side), model], String(model), people[model][0],
				people[model][1], ola)
			mmi.add_to_group("trick_crowd")
			crowd_count += mmi.multimesh.instance_count
			root.add_child(mmi)
		var roof := BeachCrowd.STAND_FLOOR + BeachCrowd.STAND_TIERS * BeachCrowd.STAND_STEP.x + 2.4
		for x in [-BeachCrowd.STAND_LENGTH * 0.5, 0.0, BeachCrowd.STAND_LENGTH * 0.5]:
			_add_item(lists, "flag", xf * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, roof, 0.0)),
				BeachCrowd.custom(rng, stand_hue + 0.5))
		# Que nada se ponga debajo de la tribuna.
		for x in [-9.0, -4.5, 0.0, 4.5, 9.0]:
			_spots.append(shore_point(LAUNCH_ANGLE, arc + float(x), 11.0))
			_rooms.append(3.6)
	# El pasillo: banderas a los dos lados, de la orilla a las tribunas.
	for side: float in [-1.0, 1.0]:
		for inland: float in [1.2, 4.8, 8.4, 12.0, 15.6]:
			_put(lists, rng, "flag", shore_point(LAUNCH_ANGLE, side * 4.4, inland), Vector2.ZERO, hue + 0.5)
	# Carpas atrás y a los costados.
	for arc: float in [-36.0, -5.5, 5.5, 36.0]:
		var inland := 19.5 if absf(arc) < 10.0 else 8.5
		_put(lists, rng, "tent", shore_point(LAUNCH_ANGLE, arc, inland), _out_at(LAUNCH_ANGLE, arc),
			hue + (0.3 if arc < 0.0 else 0.75), 0.05)
	# Filas de gente en la orilla, a los dos lados del pasillo.
	for side: float in [-1.0, 1.0]:
		var block_hue := hue + (0.12 if side < 0.0 else 0.6)
		var x := 5.6
		while x <= 44.0:
			for row in ROWS.size():
				if row == 2 and x > 30.0:
					continue
				if rng.randf() < 0.88:
					# Cada fila corrida media persona respecto de la de adelante.
					var arc := side * (x + (ROW_STEP * 0.5 if row % 2 == 1 else 0.0) + rng.randf_range(-0.1, 0.1))
					_put(lists, rng, "stand%d" % (rng.randi() % BeachCrowd.STANDING),
						shore_point(LAUNCH_ANGLE, arc, ROWS[row] + rng.randf_range(-0.08, 0.08)),
						_out_at(LAUNCH_ANGLE, arc), block_hue, 0.3)
			x += ROW_STEP
	# Sillas con sombrilla cerca de las puntas, y sentados en la arena atrás
	# del pasillo.
	for arc: float in [-41.0, -29.0, 29.0, 41.0]:
		_seats(lists, rng, LAUNCH_ANGLE, arc, 5.6, hue)
	for k in 10:
		var arc := rng.randf_range(-3.2, 3.2)
		_put(lists, rng, "sitground%d" % (rng.randi() % BeachCrowd.GROUND_SITTING),
			shore_point(LAUNCH_ANGLE, arc, rng.randf_range(15.0, 18.0)), _out_at(LAUNCH_ANGLE, arc), hue, 0.3)


## Un punto de fiesta en la orilla hacia `angle`: carpa atrás, filas de gente
## apretada, banderas en las puntas y unas sillas a un costado.
func _party(lists: Dictionary, rng: RandomNumberGenerator, angle: float) -> void:
	_spots.clear()
	_rooms.clear()
	var hue := rng.randf()
	var q := shore_point(angle, 0.0, 0.0)
	party_spots.append(q)
	director.add_spot(Vector3(q.x, SAND_Y, q.y))
	_put(lists, rng, "tent", shore_point(angle, 0.0, 6.4), _out_at(angle, 0.0), hue, 0.05)
	var x := -PARTY_HALF
	while x <= PARTY_HALF:
		for row in ROWS.size():
			if row == 2 and absf(x) > 3.0:
				continue
			if rng.randf() < 0.88:
				var arc := x + (ROW_STEP * 0.5 if row % 2 == 1 else 0.0) + rng.randf_range(-0.1, 0.1)
				_put(lists, rng, "stand%d" % (rng.randi() % BeachCrowd.STANDING),
					shore_point(angle, arc, ROWS[row] + rng.randf_range(-0.08, 0.08)), _out_at(angle, arc), hue, 0.3)
		x += ROW_STEP
	for end: float in [-1.0, 1.0]:
		_put(lists, rng, "flag", shore_point(angle, end * (PARTY_HALF + 1.2), 1.3), Vector2.ZERO, hue + 0.5)
	_seats(lists, rng, angle, (PARTY_HALF + 3.4) * (1.0 if rng.randf() < 0.5 else -1.0), 2.2, hue)


## Dos sillas con gente sentada bajo una sombrilla.
func _seats(lists: Dictionary, rng: RandomNumberGenerator, angle: float, arc: float, inland: float, hue: float) -> void:
	var face := _out_at(angle, arc)
	_put(lists, rng, "umbrella", shore_point(angle, arc, inland + 0.8), Vector2.ZERO, hue)
	for k: float in [-0.88, 0.88]:
		var p := shore_point(angle, arc + k, inland)
		if _put(lists, rng, "chair", p, face, hue, 0.25):
			_put(lists, rng, "sit%d" % (rng.randi() % BeachCrowd.SITTING), p, Vector2.ZERO, hue, 0.0, _last_yaw)


## Un rincón tranquilo: alguien tomando sol en su toalla, o dos reposeras
## bajo una sombrilla.
func _calm(lists: Dictionary, rng: RandomNumberGenerator, angle: float) -> void:
	_spots.clear()
	_rooms.clear()
	var face := _out_at(angle, 0.0)
	if rng.randf() < 0.55:
		for k in 2:
			var p := shore_point(angle, rng.randf_range(-5.0, 5.0), rng.randf_range(2.0, 4.5))
			if _put(lists, rng, "towel", p, face, -1.0, 0.5):
				_put(lists, rng, "lie%d" % (rng.randi() % BeachCrowd.LYING), p, Vector2.ZERO, -1.0, 0.0, _last_yaw)
		_put(lists, rng, "umbrella", shore_point(angle, rng.randf_range(-2.0, 2.0), 5.5), Vector2.ZERO)
	else:
		_put(lists, rng, "umbrella", shore_point(angle, 0.0, 4.4), Vector2.ZERO)
		for k: float in [-0.62, 0.62]:
			_put(lists, rng, "lounger", shore_point(angle, k, 3.2), face, -1.0, 0.15)


## Hacia el mar desde un punto de la playa (ver shore_point).
func _out_at(angle: float, arc: float) -> Vector2:
	var a := angle + arc / island_radius
	return Vector2(cos(a), sin(a))


var _last_yaw: float = 0.0


## Pone una cosa del público en `p` mirando hacia `face` (más un poco de giro
## al azar; Vector2.ZERO = para cualquier lado), con su sombra. Devuelve false
## si ahí ya hay otra cosa. `hue`: familia de colores (ver BeachCrowd.custom).
func _put(lists: Dictionary, rng: RandomNumberGenerator, model: String, p: Vector2, face: Vector2,
		hue: float = -1.0, turn: float = 0.0, yaw: float = INF) -> bool:
	var kind := model.rstrip("0123456789")
	var room: float = CROWD_ROOM.get(kind, 0.0)
	if room > 0.0:
		for k in _spots.size():
			if _spots[k].distance_to(p) < room + _rooms[k]:
				return false
	_spots.append(p)
	_rooms.append(room)
	if yaw == INF:
		yaw = rng.randf() * TAU if face == Vector2.ZERO else atan2(face.x, face.y) + rng.randf_range(-turn, turn)
	_last_yaw = yaw
	var y := ground_y(p)
	_add_item(lists, model, Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y)), BeachCrowd.custom(rng, hue))
	if SHADOW_SIZE.has(kind):
		var size: Vector2 = SHADOW_SIZE[kind] * BeachCrowd.SIZE
		var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(size.x, 1.0, size.y))
		_add_item(lists, "shadow", Transform3D(basis, Vector3(p.x, y, p.y)), Color())
	return true


func _add_item(lists: Dictionary, model: String, xf: Transform3D, custom: Color) -> void:
	if not lists.has(model):
		lists[model] = [[] as Array[Transform3D], [] as Array[Color]]
	(lists[model][0] as Array[Transform3D]).append(xf)
	(lists[model][1] as Array[Color]).append(custom)


# ---------------------------------------------------------------- las reglas

## Dónde arranca el surfista: en el agua, pegado a la playa de la salida y
## mirando hacia el mar (la isla queda detrás). Devuelve [posición, rumbo].
func spawn_point(index: int, count: int) -> Array:
	var arc := (index - (count - 1) * 0.5) * SPAWN_GAP
	var out := _out_at(LAUNCH_ANGLE, arc)
	var p := out * (radius_at(LAUNCH_ANGLE + arc / island_radius) + SHORE + SPAWN_OFF)
	# Rumbo 0 mira hacia -Z.
	return [Vector3(p.x, 0.0, p.y), atan2(-out.x, -out.y)]


## true si (x, z) está sobre la isla (con la playa que entra al agua).
func covers(x: float, z: float) -> bool:
	var d2 := x * x + z * z
	# Lejos de todo: sin mirar el contorno.
	var far := island_radius + WOBBLE + SHORE
	if d2 > far * far:
		return false
	return sqrt(d2) < radius_at(atan2(z, x)) + SHORE


## Cuánto falta desde (x, z) hasta la orilla (m; negativo si ya está encima).
func distance_to_shore(x: float, z: float) -> float:
	return Vector2(x, z).length() - radius_at(atan2(z, x)) - SHORE


func _physics_process(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group("riders"):
		var rider := node as Rider
		if rider == null or rider.is_fallen() or rider.in_tube():
			continue
		if covers(rider.position.x, rider.position.z):
			# Se subió a la arena: se cae y queda afuera, en el agua.
			var out := Vector2(rider.position.x, rider.position.z)
			out = out.normalized() if out.length() > 0.01 else Vector2.RIGHT
			var safe := out * (radius_at(atan2(out.y, out.x)) + SHORE + 3.0)
			rider.crash(Vector3(safe.x, rider.position.y, safe.y))
			# Al levantarse sigue de costado a la orilla (para el lado al que
			# iba), no de nuevo contra la isla.
			var f := rider.forward()
			var tangent := Vector2(-out.y, out.x)
			if tangent.dot(Vector2(f.x, f.z)) < 0.0:
				tangent = -tangent
			rider.heading = atan2(-tangent.x, -tangent.y)
