class_name CourseMarkers
extends Node3D
## Lo que marca la pista: una corchera continua a cada lado, boyas grandes cada
## tanto y la meta. Corcheras y boyas flotan con el agua (solo las que están
## cerca de algún corredor: las lejanas casi no se ven y calcularlas es caro).

## Distancia a la que todavía se mueven boyas y corcheras (m).
const FLOAT_UPDATE_DISTANCE := 90.0
## Separación entre flotadores de las corcheras (m).
const FLOAT_SPACING := 2.2

var track: TrackSpace
var half_width: float = 20.0
var float_spacing: float = FLOAT_SPACING
## Lugares donde el mapa no quiere boyas grandes de las automáticas: cada uno
## es [centro (Vector2), radio (m)]. Lo llena Course antes de build() con las
## piezas "no_buoy". Las boyas sueltas (pieza "buoy") salen igual.
var skip_buoys: Array = []
## Cuántas boyas grandes automáticas quedaron puestas y cuántas se sacaron.
var buoy_count: int = 0
var skipped_buoys: int = 0
## Dónde quedó cada boya grande (las automáticas y las sueltas).
var buoy_points: Array[Vector3] = []

var _buoys: Array[Node3D] = []
## Cuánto puede alejarse una boya o corchera del borde real (m) antes de saltearla.
const EDGE_TOLERANCE := 1.0
## Corcheras: flotadores (MultiMesh) que marcan los bordes de la pista.
var _ropes: Array[MultiMeshInstance3D] = []
## Altura sobre el agua de cada MultiMesh de _ropes.
var _float_offsets: Array[float] = []
## Posición (x, z) de cada flotador de cada MultiMesh de _ropes.
var _float_points: Array[PackedVector2Array] = []
var _water: Water
## Grilla de flotadores (celda -> índices k * ROPE_STRIDE + i), para buscar
## solo los cercanos a cada corredor sin recorrer todos.
var _cells: Dictionary = {}
var _cells_built: bool = false
var _frame: int = 0
## Tamaño de celda de la grilla (m).
const CELL := 30.0
const ROPE_STRIDE := 1000000


func build(p_track: TrackSpace, p_half_width: float, water: Water) -> void:
	track = p_track
	half_width = p_half_width
	_water = water
	_build_buoys()
	_build_finish_line()


func _process(_delta: float) -> void:
	# Boyas y corcheras flotan con el agua. Solo las que están cerca de algún
	# corredor (las lejanas casi no se ven y calcular todas es caro).
	# Solo alrededor de quien tiene pantalla (los bots lejos nadie los ve);
	# sin pantallas (tests), alrededor de todos.
	var near: Array[Vector2] = []
	var all_near: Array[Vector2] = []
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r:
			all_near.append(Vector2(r.position.x, r.position.z))
			if r.has_view:
				near.append(Vector2(r.position.x, r.position.z))
	if near.is_empty():
		near = all_near
	for b in _buoys:
		if _is_near(near, b.position.x, b.position.z):
			b.position.y = _water_height(b.position.x, b.position.z)
	# Corcheras: cada 2 cuadros (a 30 por segundo el vaivén se ve igual) y solo
	# las celdas cerca de algún corredor.
	_frame += 1
	if _frame % 2 != 0:
		return
	if not _cells_built:
		_build_cells()
	var reach := int(ceil(FLOAT_UPDATE_DISTANCE / CELL))
	# Las de lejos (a más de una celda) se ven chicas: se mueven la mitad de
	# veces, cada vez la mitad de esas celdas (en damero). En mapas con muchos
	# caminos alternativos (más corcheras cerca) era lo que más costaba.
	var turn := (_frame / 2) % 2
	var seen := {}
	for p in near:
		var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var key := Vector2i(c.x + dx, c.y + dz)
				if seen.has(key) or not _cells.has(key):
					continue
				if maxi(absi(dx), absi(dz)) > 1 and posmod(key.x + key.y, 2) != turn:
					continue
				seen[key] = true
				for code in (_cells[key] as PackedInt32Array):
					var k := code / ROPE_STRIDE
					var i := code % ROPE_STRIDE
					var q := _float_points[k][i]
					var y := _water_height(q.x, q.y) + _float_offsets[k]
					_ropes[k].multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(q.x, y, q.y)))


## Bordes de la pista: una corchera continua a cada lado (flotadores cada
## pocos metros, de dos colores) y boyas grandes cada tanto para verlas de lejos.
func _build_buoys() -> void:
	var yellow := Color(1.0, 0.82, 0.2)
	var red := Color(0.95, 0.28, 0.25)
	if track.is_shuttle():
		_build_shuttle_buoys(yellow, red)
		return
	# Adentro (derecha del que corre) amarilla; afuera (izquierda) roja.
	_add_rope(-half_width, yellow)
	_add_rope(half_width, red)
	_add_buoy_circle(-half_width, yellow, 24.0)
	_add_buoy_circle(half_width, red, 24.0)
	# Caminos alternativos: sus bordes, con los mismos colores. Donde se abren
	# de la principal, cada corchera se corta sola (ver _on_edge).
	for route in range(1, track.route_count()):
		_add_rope(-half_width, yellow, route)
		_add_rope(half_width, red, route)
		_add_buoy_circle(-half_width, yellow, 24.0, route)
		_add_buoy_circle(half_width, red, 24.0, route)


## Largo del borde a esa distancia de la línea central.
func _edge_length(lateral: float, route: int = 0) -> float:
	if route > 0:
		return (track as PathTrack).branches[route - 1].length
	return track.length() * maxf(1.0 + lateral / track.radius, 0.2)


## Punto del borde número i de `count` (de una vuelta, o de punta a punta del
## camino alternativo `route`).
func _edge_point(i: int, count: int, lateral: float, route: int) -> Vector3:
	if route > 0:
		var b: PathTrack.Branch = (track as PathTrack).branches[route - 1]
		return (track as PathTrack).branch_position(b, b.length * i / maxf(count - 1, 1), lateral)
	return track.position_at(TAU * i / count, lateral)


## Corchera: muchos flotadores chicos alternando color y blanco.
func _add_rope(lateral: float, color: Color, route: int = 0) -> void:
	var count := int(_edge_length(lateral, route) / float_spacing)
	var kept: Array[Vector3] = []
	var colors: Array[Color] = []
	for i in count:
		var p := _edge_point(i, count, lateral, route)
		if not _on_edge(p, lateral) or not _edge_forward(i, count, lateral, route):
			continue
		kept.append(p)
		colors.append(color if (i / 2) % 2 == 0 else Color(0.97, 0.97, 0.97))
	_add_floats(kept, colors)


## Pista de ida y vuelta (ver PathTrack._build_shuttle): las corcheras son un
## óvalo alrededor del carril, a medio ancho de pista de la línea del medio:
## los dos costados rectos y medio círculo alrededor de cada punta. Del lado
## derecho del que sale de la meta, amarilla; del izquierdo, roja (cada punta,
## mitad y mitad). Con boyas grandes cada tanto, como las demás.
func _build_shuttle_buoys(yellow: Color, red: Color) -> void:
	var tips := (track as PathTrack).shuttle_tips
	var outline := shuttle_outline(tips[0], tips[1], half_width, float_spacing)
	var floats: Array[Vector3] = []
	var colors: Array[Color] = []
	for i in outline.size():
		var q: Vector3 = outline[i]
		floats.append(Vector3(q.x, 0.0, q.z))
		colors.append((yellow if q.y < 0.0 else red) if (i / 2) % 2 == 0 else Color(0.97, 0.97, 0.97))
	_add_floats(floats, colors)
	var big := shuttle_outline(tips[0], tips[1], half_width, 24.0)
	var yellow_buoys: Array[Vector3] = []
	var red_buoys: Array[Vector3] = []
	for q: Vector3 in big:
		(yellow_buoys if q.y < 0.0 else red_buoys).append(Vector3(q.x, 0.0, q.z))
	_add_buoys(yellow_buoys, yellow)
	_add_buoys(red_buoys, red)


## El óvalo de corcheras de una pista de ida y vuelta, de la punta de adelante
## (`front`) a la de atrás (`back`): puntos cada más o menos `spacing` metros.
## Cada uno es Vector3(x, lado, z): lado -1 a la derecha del que sale de la
## meta (hacia `front`), 1 a la izquierda.
static func shuttle_outline(front: Vector2, back: Vector2, radius: float, spacing: float) -> Array[Vector3]:
	var axis := (front - back).normalized()
	if axis == Vector2.ZERO:
		axis = Vector2(0.0, 1.0)
	# Hacia la izquierda del que va hacia `front` (el lateral positivo de la pista).
	var left := Vector2(axis.y, -axis.x)
	var straight := front.distance_to(back)
	var total := 2.0 * straight + TAU * radius
	var count := maxi(int(round(total / spacing)), 8)
	var out: Array[Vector3] = []
	for i in count:
		var s := total * i / count
		var p: Vector2
		var side := -1.0
		if s < straight:
			# Costado derecho, de atrás hacia adelante.
			p = back + axis * s - left * radius
		elif s < straight + PI * radius:
			# Punta de adelante: de la derecha a la izquierda.
			var a := (s - straight) / radius
			p = front + (-left * cos(a) + axis * sin(a)) * radius
			side = -1.0 if a < PI * 0.5 else 1.0
		elif s < 2.0 * straight + PI * radius:
			# Costado izquierdo, de adelante hacia atrás.
			p = front - axis * (s - straight - PI * radius) + left * radius
			side = 1.0
		else:
			# Punta de atrás: de la izquierda a la derecha.
			var a := (s - 2.0 * straight - PI * radius) / radius
			p = back + (left * cos(a) - axis * sin(a)) * radius
			side = 1.0 if a < PI * 0.5 else -1.0
		out.append(Vector3(p.x, side, p.y))
	return out


## Flotadores chicos (una corchera) en esos puntos, cada uno de su color.
func _add_floats(kept: Array[Vector3], colors: Array[Color]) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.3
	mesh.height = 0.45
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.roughness = 0.8
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = kept.size()
	for i in kept.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, kept[i]))
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Rope"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 4.0
	add_child(mmi)
	_ropes.append(mmi)
	_float_offsets.append(0.05)
	_float_points.append(_points_of(mm))


## true si el punto quedó de verdad en el borde de la pista. En las curvas más
## cerradas que el ancho de la pista, correr la línea del centro hacia adentro
## hace un rulo: esos puntos caen DENTRO de la pista (boyas que se atraviesan y
## corcheras cruzadas), y se saltean. El borde real es donde se cruzan los dos
## tramos del rulo.
func _on_edge(p: Vector3, lateral: float) -> bool:
	var lat := track.lateral_of(p)
	return signf(lat) == signf(lateral) and absf(absf(lat) - absf(lateral)) < EDGE_TOLERANCE


## true si ahí el borde corrido avanza con la pista. En una curva más cerrada
## que `lateral`, el borde del lado de adentro se pliega sobre sí mismo: los
## puntos del pliegue van marcha atrás respecto de la línea central, y
## dibujarlos estira la curva de más (parece que la pista sigue de largo).
func _edge_forward(i: int, count: int, lateral: float, route: int) -> bool:
	var i0 := maxi(i - 1, 0) if route > 0 else (i - 1 + count) % count
	var i1 := mini(i + 1, count - 1) if route > 0 else (i + 1) % count
	var e0 := _edge_point(i0, count, lateral, route)
	var e1 := _edge_point(i1, count, lateral, route)
	var c0 := _edge_point(i0, count, 0.0, route)
	var c1 := _edge_point(i1, count, 0.0, route)
	return (e1.x - e0.x) * (c1.x - c0.x) + (e1.z - e0.z) * (c1.z - c0.z) > 0.0


func _add_buoy_circle(lateral: float, color: Color, spacing: float, route: int = 0) -> void:
	var count := int(_edge_length(lateral, route) / spacing)
	var points: Array[Vector3] = []
	for i in count:
		var p := _edge_point(i, count, lateral, route)
		if _on_edge(p, lateral) and _edge_forward(i, count, lateral, route):
			points.append(p)
	_add_buoys(points, color)


## Una boya grande suelta (la pone el mapa donde quiere).
func add_buoy(p: Vector3, color: Color) -> void:
	_add_buoys([Vector3(p.x, 0.0, p.z)] as Array[Vector3], color, true)


## Boyas grandes de ese color en esos puntos. Las automáticas (no `loose`) no
## salen donde el mapa las sacó (ver skip_buoys).
func _add_buoys(all_points: Array[Vector3], color: Color, loose: bool = false) -> void:
	var points: Array[Vector3] = []
	for p in all_points:
		var skip := false
		if not loose:
			for gap in skip_buoys:
				skip = skip or (gap[0] as Vector2).distance_to(Vector2(p.x, p.z)) <= float(gap[1])
		if skip:
			skipped_buoys += 1
		else:
			points.append(p)
	if not loose:
		buoy_count += points.size()
	if points.is_empty():
		return
	buoy_points.append_array(points)
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.35
	base_mesh.bottom_radius = 0.6
	base_mesh.height = 1.6
	base_mesh.radial_segments = 10
	base_mesh.material = ToonMaterial.make(color, 0.0)
	var top_mesh := SphereMesh.new()
	top_mesh.radius = 0.25
	top_mesh.height = 0.5
	top_mesh.radial_segments = 8
	top_mesh.rings = 4
	top_mesh.material = ToonMaterial.make(Color(0.97, 0.97, 0.97), 0.0)
	# Todas las boyas de un borde en dos MultiMesh (base y punta): pocas
	# llamadas de dibujo. Flotan igual que las corcheras.
	_add_floating_multimesh(base_mesh, points, 0.4, "BuoyBases")
	_add_floating_multimesh(top_mesh, points, 1.2, "BuoyTops")


func _add_floating_multimesh(mesh: Mesh, points: Array[Vector3], y_offset: float, node_name: String) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i] + Vector3(0.0, y_offset, 0.0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 4.0
	add_child(mmi)
	_ropes.append(mmi)
	_float_offsets.append(y_offset)
	_float_points.append(_points_of(mm))


func _points_of(mm: MultiMesh) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(mm.instance_count)
	for i in mm.instance_count:
		var o := mm.get_instance_transform(i).origin
		pts[i] = Vector2(o.x, o.z)
	return pts


## Meta en el ángulo 0, minimalista: dos postes blancos y finos (con un
## flotador rojo abajo, una franja roja y una bolita arriba), una bandera a
## cuadros de tela que cruza la pista (cae un poco en el medio y flamea), un
## banderín rojo arriba de cada poste y la línea marcada en el agua con
## flotadores negros y blancos. Sin contorno (es del mapa, no un personaje).
const FINISH_RED := Color(0.94, 0.32, 0.28)
const FINISH_WHITE := Color(0.96, 0.96, 0.96)
const FINISH_POLE_HEIGHT := 11.0
const FLAG_SHADER := preload("res://world/shaders/finish_flag.gdshader")


func _build_finish_line() -> void:
	var inner := track.position_at(0.0, -half_width)
	var outer := track.position_at(0.0, half_width)
	var across := (outer - inner)
	across.y = 0.0
	across = across.normalized()
	var heading := track.heading_at(0.0)
	var white := ToonMaterial.make(FINISH_WHITE, 0.0)
	var red := ToonMaterial.make(FINISH_RED, 0.0)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.26
	pole_mesh.bottom_radius = 0.38
	pole_mesh.height = FINISH_POLE_HEIGHT
	pole_mesh.radial_segments = 16
	pole_mesh.material = white
	var band := CylinderMesh.new()
	band.top_radius = 0.33
	band.bottom_radius = 0.35
	band.height = 0.45
	band.radial_segments = 16
	band.material = red
	var cap := SphereMesh.new()
	cap.radius = 0.38
	cap.height = 0.76
	cap.material = red
	var float_mesh := CylinderMesh.new()
	float_mesh.top_radius = 0.75
	float_mesh.bottom_radius = 0.95
	float_mesh.height = 0.7
	float_mesh.radial_segments = 20
	float_mesh.material = red
	var top := FINISH_POLE_HEIGHT - 1.0
	for k in 2:
		var p: Vector3 = inner if k == 0 else outer
		var pole := Node3D.new()
		pole.name = "FinishPole%d" % k
		pole.position = p
		pole.rotation.y = heading
		add_child(pole)
		_finish_part(pole, pole_mesh, Vector3(0.0, top - FINISH_POLE_HEIGHT * 0.5, 0.0))
		_finish_part(pole, float_mesh, Vector3(0.0, 0.05, 0.0))
		_finish_part(pole, band, Vector3(0.0, 6.2, 0.0))
		_finish_part(pole, cap, Vector3(0.0, top + 0.25, 0.0))
		# Banderín rojo arriba, hacia afuera de la pista.
		var out := -1.0 if k == 0 else 1.0
		var pennant := MeshInstance3D.new()
		pennant.name = "Pennant"
		pennant.mesh = _flag_mesh(1.9, 0.9, 8, 2, true)
		pennant.material_override = _flag_material(1.9, 0.0, 0.0, 0.12, 0.0, 1.0)
		pennant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pennant.position = Vector3(0.2 * out, top - 0.25, 0.0)
		# El banderín se arma hacia +X (que en el poste mira hacia adentro de la
		# pista desde el de afuera): se da vuelta el que haga falta.
		pennant.rotation.y = PI if out > 0.0 else 0.0
		pole.add_child(pennant)

	# La bandera: tela entre los dos postes, cuadros parejos de 3 filas.
	var width := inner.distance_to(outer) - 0.5
	var height := 2.4
	var banner := MeshInstance3D.new()
	banner.name = "FinishBanner"
	banner.mesh = _flag_mesh(width, height, maxi(int(width / 0.8), 8), 3, false)
	banner.material_override = _flag_material(width, 1.0, 0.45, 0.18, roundf(width / (height / 3.0)), 3.0)
	# Sin sombra: si no, deja una franja oscura enorme justo en la largada.
	banner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	banner.position = (inner + outer) * 0.5 + Vector3(0.0, top - 0.6 - height * 0.5, 0.0)
	# A lo ancho del circuito: mirando en el sentido de la carrera.
	banner.rotation.y = heading
	add_child(banner)

	# La línea en el agua: flotadores negros y blancos, intercalados.
	var black_float := SphereMesh.new()
	black_float.radius = 0.32
	black_float.height = 0.5
	black_float.material = ToonMaterial.make(Color(0.08, 0.08, 0.1), 0.0)
	var white_float := SphereMesh.new()
	white_float.radius = 0.32
	white_float.height = 0.5
	white_float.material = white
	var steps := int(half_width * 2.0 / 2.0)
	for i in range(1, steps):
		var buoy := MeshInstance3D.new()
		buoy.mesh = black_float if i % 2 == 0 else white_float
		buoy.position = track.position_at(0.0, -half_width + i * 2.0)
		add_child(buoy)
		_buoys.append(buoy)


func _finish_part(parent: Node3D, mesh: Mesh, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)


## Una tela de `width` x `height` (m) en el plano XY, mirando a +Z, con su
## borde de arriba en y = 0 si `pennant` (banderín: sale de x = 0 y termina en
## punta) o centrada si no. UV.x de punta a punta, UV.y de arriba a abajo.
static func _flag_mesh(width: float, height: float, cols: int, rows: int, pennant: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in cols:
		for j in rows:
			var u0 := float(i) / cols
			var u1 := float(i + 1) / cols
			var v0 := float(j) / rows
			var v1 := float(j + 1) / rows
			var pts: Array[Vector3] = []
			for uv in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]:
				var x: float = uv.x * width
				var y: float
				if pennant:
					# Se angosta hasta la punta (un triángulo).
					var half: float = 0.5 * height * (1.0 - uv.x)
					y = -height * 0.5 + half - uv.y * half * 2.0
				else:
					x -= width * 0.5
					y = height * 0.5 - uv.y * height
				pts.append(Vector3(x, y, 0.0))
			var uvs := [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
			for n in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.BACK)
				st.set_uv(uvs[n])
				st.add_vertex(pts[n])
	return st.commit()


static func _flag_material(width: float, pin_both: float, sag: float, sway: float, columns: float, rows: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FLAG_SHADER
	mat.set_shader_parameter("width", width)
	mat.set_shader_parameter("pin_both", pin_both)
	mat.set_shader_parameter("sag", sag)
	mat.set_shader_parameter("sway", sway)
	mat.set_shader_parameter("columns", columns)
	mat.set_shader_parameter("rows", rows)
	mat.set_shader_parameter("checker", 1.0 if columns > 0.0 else 0.0)
	mat.set_shader_parameter("solid", FINISH_RED)
	return mat


func _build_cells() -> void:
	_cells_built = true
	_cells.clear()
	for k in _float_points.size():
		var pts := _float_points[k]
		for i in pts.size():
			var key := Vector2i(floori(pts[i].x / CELL), floori(pts[i].y / CELL))
			# (Los Packed se copian: se saca, se agrega y se vuelve a guardar.)
			var list: PackedInt32Array = _cells.get(key, PackedInt32Array())
			list.append(k * ROPE_STRIDE + i)
			_cells[key] = list


func _is_near(points: Array[Vector2], x: float, z: float) -> bool:
	for p in points:
		if absf(p.x - x) < FLOAT_UPDATE_DISTANCE and absf(p.y - z) < FLOAT_UPDATE_DISTANCE:
			return true
	return false


func _water_height(x: float, z: float) -> float:
	return _water.height_at(x, z) if _water else 0.0
