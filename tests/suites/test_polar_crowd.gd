extends "res://tests/test_base.gd"
## El público de los mapas de hielo: la gente abrigada, los pingüinos y la
## tribuna nevada.

## Lo que pesa el público de Tropical (triángulos y dibujos), medido antes de
## que existiera el público polar: tiene que seguir igual.
const TROPICAL_TRIANGLES := 278486
const TROPICAL_DRAWS := 248


func run() -> void:
	var tropical := await _test_tropical()
	await _test_glaciar(tropical)
	await _test_prueba_glaciar()
	await _test_night()
	await _test_memory()


## Arma la pista de un mapa (del juego o de prueba) a una hora.
func _course_on(map: TrackMap, hour: int) -> Node:
	var m: Node = load("res://main.tscn").instantiate()
	var course := m.get_node("Course") as Course
	course.map = map
	course.time_of_day = hour
	root.add_child(m)
	await _wait(0.3)
	return m


func _game_map(id: String) -> TrackMap:
	return TrackMap.for_layout(TrackMap.index_of(id))


## Todos los MultiMesh del público (de la playa o polar) debajo de `node`.
func _crowd_mmis(node: Node) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for n in node.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mat := mmi.material_override
		var crowd := mat is ShaderMaterial and ((mat as ShaderMaterial).shader.resource_path.contains("crowd")
			or (mat as ShaderMaterial).shader.resource_path.contains("polar"))
		if crowd or mat == PenguinModels.material():
			out.append(mmi)
	return out


## [triángulos, dibujos] del público de una pista armada.
func _weight(course: Course) -> Vector2i:
	var tris := 0
	var draws := 0
	for mmi in _crowd_mmis(course):
		tris += _tris(mmi.multimesh.mesh) * mmi.multimesh.instance_count
		draws += 2 if mmi.material_override.next_pass else 1
	return Vector2i(tris, draws)


func _tris(mesh: Mesh) -> int:
	var t := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var idx: Variant = a[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			t += (idx as PackedInt32Array).size() / 3
		else:
			t += (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t


## El nodo que armó cada glaciar (en el orden de las piezas).
func _glacier_roots(course: Course) -> Dictionary:
	var nodes: Array[Node] = []
	for c in course.get_children():
		if String(c.name).begins_with("Glacier"):
			nodes.append(c)
	var out := {}
	var index := 0
	for p in course.pieces:
		if p is GlacierPiece and not (p as GlacierPiece).outline().is_empty():
			out[p] = nodes[index]
			index += 1
	return out


func _winter(mat: Material) -> bool:
	if not mat is ShaderMaterial:
		return false
	var v: Variant = (mat as ShaderMaterial).get_shader_parameter("winter")
	return v != null and float(v) > 0.5


## Tropical: el público de la playa, igual que antes (y nada polar).
func _test_tropical() -> Vector2i:
	print("Público de Tropical (sin cambios):")
	var m: Node = await _course_on(_game_map("tropical"), GameSettings.TimeOfDay.DAY)
	var course := m.get_node("Course") as Course
	_check(course.find_children("PolarCrowd", "", true, false).is_empty(), "no hay público polar")
	var mmis := _crowd_mmis(course)
	_check(not mmis.is_empty() and mmis.all(func(x: MultiMeshInstance3D) -> bool: return not _winter(x.material_override)),
		"toda la gente es la de la playa (sin abrigo)")
	var w := _weight(course)
	_check(w.x == TROPICAL_TRIANGLES and w.y == TROPICAL_DRAWS,
		"el público pesa lo mismo que antes (%d triángulos y %d dibujos; antes %d y %d)" % [w.x, w.y,
		TROPICAL_TRIANGLES, TROPICAL_DRAWS])
	m.queue_free()
	await _wait(0.1)
	return w


## Glaciar: público en los glaciares cerca de la pista (gente abrigada y
## pingüinos), tribuna y barcos de invierno, y que pese como Tropical.
func _test_glaciar(tropical: Vector2i) -> void:
	print("Público de Glaciar:")
	var m: Node = await _course_on(_game_map("glaciar"), GameSettings.TimeOfDay.DAY)
	var course := m.get_node("Course") as Course
	_check_glaciers(course, 4)
	var crowds := course.find_children("PolarCrowd", "", true, false)
	var people := 0
	var penguins := 0
	for c in crowds:
		people += int(c.get_meta("people", 0))
		penguins += int(c.get_meta("penguins", 0))
	_check(people >= 40 and penguins >= 40, "hay gente y pingüinos en las orillas (%d y %d)" % [people, penguins])
	_check_looks(crowds)
	_check(course.find_children("Crowd_campfire", "MultiMeshInstance3D", true, false).size() > 0
		and course.find_children("Crowd_igloo", "MultiMeshInstance3D", true, false).size() > 0,
		"en la isla chata hay fogatas e iglúes")
	_check(course.find_children("Crowd_still_*", "MultiMeshInstance3D", true, false).size() > 0,
		"y pingüinos en las placas de hielo")
	# La tribuna y los barcos: los de siempre, con la gente abrigada.
	var director := CrowdDirector.of(course)
	_check(director.has_stand, "la tribuna entra (sobre la nieve de un glaciar)")
	var stand := director.get_node_or_null("Grandstand")
	var stand_mmis := _crowd_mmis(stand) if stand else [] as Array[MultiMeshInstance3D]
	_check(not stand_mmis.is_empty() and stand_mmis.all(func(x: MultiMeshInstance3D) -> bool: return _winter(x.material_override)),
		"la tribuna es la de invierno (techo nevado, gente abrigada)")
	var structure := stand.get_node_or_null("Stand") as MultiMeshInstance3D if stand else null
	_check(structure != null and structure.material_override.next_pass == null, "y la tribuna no tiene contorno")
	var boats := 0
	var winter_boats := 0
	var in_berg := false
	for b in director.get_children():
		if String(b.name).begins_with("Boat"):
			boats += 1
			var bm := _crowd_mmis(b)
			if not bm.is_empty() and bm.all(func(x: MultiMeshInstance3D) -> bool: return _winter(x.material_override)):
				winter_boats += 1
			for berg in course.pieces:
				if berg is IcebergPiece:
					var d := Vector2(b.position.x, b.position.z).distance_to(Vector2(berg.x, berg.z))
					in_berg = in_berg or d < berg.size
	_check(boats > 0 and winter_boats == boats, "los barcos llevan gente abrigada (%d)" % boats)
	_check(not in_berg, "ningún barco queda adentro de un témpano")
	var w := _weight(course)
	print("    Glaciar: %d triángulos y %d dibujos (Tropical: %d y %d)" % [w.x, w.y, tropical.x, tropical.y])
	_check(w.x <= tropical.x * 1.1 and w.y <= tropical.y * 1.2,
		"el público de Glaciar pesa como el de Tropical (%d y %d triángulos)" % [w.x, tropical.x])
	m.queue_free()
	await _wait(0.1)


## Los glaciares cerca de la pista tienen público; los lejanos, no. Nadie
## queda en el agua, sobre la pared ni en la pista.
func _check_glaciers(course: Course, min_with: int) -> void:
	var roots := _glacier_roots(course)
	var with := 0
	var far_ok := true
	var near_ok := true
	var placed_ok := true
	for g: GlacierPiece in roots:
		var crowd := (roots[g] as Node).get_node_or_null("PolarCrowd")
		if g.crowd_amount(course) <= 0.0:
			far_ok = far_ok and crowd == null
			continue
		var n := int(crowd.get_meta("people", 0)) + int(crowd.get_meta("penguins", 0)) if crowd else 0
		near_ok = near_ok and n > 0
		with += 1 if n > 0 else 0
		if crowd == null:
			continue
		for mmi in _crowd_mmis(crowd):
			var model := String(mmi.name).trim_prefix("Crowd_")
			if not (PolarCrowd.is_person(model) or model.begins_with("penguin_")):
				continue
			for i in mmi.multimesh.instance_count:
				var o: Vector3 = (mmi.get_meta("items") as Array)[i].origin
				var p := Vector2(o.x, o.z)
				if not Geometry2D.is_point_in_polygon(p, g.outline()) or g.on_wall(p) \
						or absf(course.track.lateral_of(Vector3(o.x, 0.0, o.z))) < course.half_width:
					placed_ok = false
	_check(near_ok and with >= min_with, "los glaciares cerca de la pista tienen público (%d)" % with)
	_check(far_ok, "los lejanos no")
	_check(placed_ok, "nadie queda en el agua, sobre la pared ni en la pista")


## Cómo se ve: la gente es la abrigada (con contorno), los pingüinos son los
## de PenguinModels (sin contorno) y las cosas del mapa, sin contorno.
func _check_looks(crowds: Array[Node]) -> void:
	var people_ok := true
	var people_seen := 0
	var penguin_ok := true
	var penguin_seen := 0
	var still_ok := true
	var props_ok := true
	for c in crowds:
		for mmi in _crowd_mmis(c):
			var model := String(mmi.name).trim_prefix("Crowd_")
			var mat := mmi.material_override
			if PolarCrowd.is_person(model):
				people_seen += 1
				people_ok = people_ok and _winter(mat) and mat.next_pass != null \
					and mmi.multimesh.mesh == PolarCrowd.models()[model]
			elif model.begins_with("penguin_"):
				penguin_seen += 1
				penguin_ok = penguin_ok and mat.next_pass == null \
					and mmi.multimesh.mesh == PenguinModels.mesh(model.trim_prefix("penguin_"))
			elif model.begins_with("still_"):
				still_ok = still_ok and mat == PenguinModels.material() \
					and mmi.multimesh.mesh == PenguinModels.mesh(model.trim_prefix("still_"))
			else:
				props_ok = props_ok and mat.next_pass == null
	_check(people_seen > 0 and people_ok, "la gente es la abrigada (campera, gorro, mitones) y con contorno")
	_check(penguin_seen > 0 and penguin_ok, "los pingüinos son los de PenguinModels, sin contorno")
	_check(still_ok and PenguinModels.material().next_pass == null,
		"los de las placas, con PenguinModels.material() (sin contorno)")
	_check(props_ok, "iglúes, carpas, fogatas, muñecos de nieve y banderas, sin contorno")
	# Las partes de la gente abrigada: nadie en malla ni con brazos al aire.
	var mesh := PolarCrowd.models()["stand0"] as Mesh
	var beach := BeachCrowd.models()["stand0"] as Mesh
	_check(mesh.get_aabb().size.x > beach.get_aabb().size.x * 0.9 and mesh != beach,
		"el modelo abrigado es otro (más ancho, con campera)")


## El mapa de prueba de glaciares: público cerca, nada lejos.
func _test_prueba_glaciar() -> void:
	print("Público en prueba_glaciar:")
	var m: Node = await _course_on(_test_map("prueba_glaciar"), GameSettings.TimeOfDay.DAY)
	var course := m.get_node("Course") as Course
	_check_glaciers(course, 3)
	_check_looks(course.find_children("PolarCrowd", "", true, false))
	m.queue_free()
	await _wait(0.1)


## De noche las fogatas brillan (la luz en la nieve y el resplandor); de día,
## no hace falta.
func _test_night() -> void:
	print("Fogatas de noche:")
	var day := PolarCrowd.fire_light(GameSettings.TimeOfDay.DAY)
	var night := PolarCrowd.fire_light(GameSettings.TimeOfDay.NIGHT)
	var sunset := PolarCrowd.fire_light(GameSettings.TimeOfDay.SUNSET)
	_check(day.y == 0.0 and night.y > 0.0 and sunset.y > 0.0, "la luz de las fogatas se prende al atardecer y de noche")
	var m: Node = await _course_on(_game_map("glaciar"), GameSettings.TimeOfDay.NIGHT)
	var course := m.get_node("Course") as Course
	var glows := course.find_children("Crowd_glow", "MultiMeshInstance3D", true, false)
	var fires := course.find_children("Crowd_fire", "MultiMeshInstance3D", true, false)
	_check(not glows.is_empty() and not fires.is_empty(), "de noche hay fuego y su luz en la nieve")
	var fire_mat := (fires[0] as MultiMeshInstance3D).material_override as ShaderMaterial if fires else null
	_check(fire_mat != null and float(fire_mat.get_shader_parameter("bright")) >= 1.0, "y el fuego brilla")
	m.queue_free()
	await _wait(0.1)
	# Y de nuevo de día (el material es compartido).
	PolarCrowd.light_fires(GameSettings.TimeOfDay.DAY)


## Varias pistas de hielo seguidas: el público polar no deja nada atrás.
func _test_memory() -> void:
	print("Memoria del público polar:")
	var rows: Array[Vector3i] = []
	for i in 4:
		var m: Node = await _course_on(_test_map("prueba_glaciar"), GameSettings.TimeOfDay.DAY)
		m.queue_free()
		for k in 5:
			await process_frame
		rows.append(Vector3i(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))))
		print("    vuelta %d: nodos %d, objetos %d, recursos %d" % [i + 1, rows[i].x, rows[i].y, rows[i].z])
	var a := rows[1]
	var b := rows[3]
	_check(b.x - a.x <= 2 and b.y - a.y <= 50 and b.z - a.z <= 20,
		"no se acumula nada entre pistas (nodos %+d, objetos %+d, recursos %+d)" % [b.x - a.x, b.y - a.y, b.z - a.z])
