extends "res://tests/test_base.gd"
## El ambiente de hielo: el agua polar, los glaciares, los témpanos, los
## bloques de hielo que se chocan y el mapa Glaciar.


func run() -> void:
	_test_water()
	await _test_ice_map()
	await _test_glacier()
	await _test_glaciar_map()


func _test_water() -> void:
	print("Agua de hielo:")
	_check(WaterPalette.WATERS.has(WaterPalette.ICE), "el hielo es una de las aguas que puede elegir un mapa")
	var day := WaterPalette.colors(WaterPalette.DAY, WaterPalette.ICE)
	var sea := WaterPalette.colors(WaterPalette.DAY, WaterPalette.SEA)
	_check(day.size() == sea.size(), "el agua de hielo tiene todos los colores del mar")
	_check((day.deep_color as Color).g < (sea.deep_color as Color).g, "el agua de hielo es más fría (menos verde) que el mar")
	# Los climas la cambian como al mar (con su cambio general).
	for climate in [WaterPalette.SUNSET, WaterPalette.NIGHT, WaterPalette.STORM]:
		var c := WaterPalette.colors(climate, WaterPalette.ICE)
		_check(c.size() == day.size() and c.deep_color != day.deep_color, "el clima \"%s\" cambia el agua de hielo" % climate)
	# Al atardecer sigue siendo agua fría: azul en lo hondo, no marrón.
	var dusk := WaterPalette.colors(WaterPalette.SUNSET, WaterPalette.ICE)
	for k in ["deep_color", "shallow_color", "outside_color"]:
		var col: Color = dusk[k]
		_check(col.b > col.r * 2.0 and col.b > col.g * 1.5, "al atardecer el agua de hielo (%s) sigue azul" % k)
	var errors := PackedStringArray()
	var m := TrackMap.from_dict({"id": "x", "water": "hielo"}, errors)
	_check(errors.is_empty() and m.is_ice(), "un mapa puede pedir agua de hielo")
	_check(m.to_dict().get("water") == "hielo", "y la guarda")
	_check(not TrackMap.from_dict({"id": "x"}).is_ice(), "un mapa de mar no es de hielo")


func _test_ice_map() -> void:
	print("Mapa de hielo:")
	var m := _main_on("prueba_hielo")
	root.add_child(m)
	await _wait(0.3)
	var course := m.get_node("Course") as Course
	var water := m.get_node("Water") as Water
	_check(course.is_ice(), "la pista sabe que es de hielo")
	_check(water.palette == WaterPalette.ICE, "el agua es la de hielo")
	_check(not course.rocks.is_empty() and course.rocks.all(func(r: Rock) -> bool: return r.ice),
		"las rocas son bloques de hielo")
	var block := course.rocks[0]
	var mi := block.get_child(0) as MeshInstance3D
	_check(mi != null and mi.mesh.surface_get_material(0) == IceLook.material(), "con el material del hielo")
	# El bloque ocupa lo mismo que la roca que reemplaza (se choca igual).
	var box := mi.get_aabb()
	var top := mi.position.y + (box.position.y + box.size.y) * mi.scale.y
	_check(absf(top - block.height * 0.85) < 0.05, "el bloque llega hasta donde la roca deja de chocar")
	var bergs := course.pieces.filter(func(p: MapPiece) -> bool: return p is IcebergPiece)
	_check(bergs.size() == 5, "los témpanos del mapa están")
	_check(course.land_outlines().size() >= bergs.size(), "y las olas los tienen en cuenta (son tierra)")
	var berg := bergs[0] as IcebergPiece
	_check(berg.blocks_track(PackedVector2Array([Vector2(berg.x + 1.0, berg.z)])) != null, "un témpano sobre la pista la tapa")
	_check(berg.blocks_track(PackedVector2Array([Vector2(berg.x + berg.size + 5.0, berg.z)])) == null, "y al lado, no")
	m.queue_free()
	await _wait(0.1)


func _test_glacier() -> void:
	print("Glaciares:")
	var m := _main_on("prueba_glaciar")
	root.add_child(m)
	await _wait(0.3)
	var course := m.get_node("Course") as Course
	var glaciers: Array[GlacierPiece] = []
	for p in course.pieces:
		if p is GlacierPiece and not (p as GlacierPiece).outline().is_empty():
			glaciers.append(p)
	# 6 en el mapa, y el corte parte uno en dos.
	_check(glaciers.size() == 7, "están todos, y el que cruza un corte quedó partido en dos (%d)" % glaciers.size())
	_check(course.land_outlines().size() >= glaciers.size(), "las olas los tienen en cuenta (son tierra)")
	var center := glaciers[0]
	_check(is_equal_approx(center.ground_y(Vector2.ZERO), center.height), "adentro, el hielo llega a la altura que dice el mapa")
	var shore := center.outline()[0].lerp(Vector2.ZERO, 0.03)
	_check(is_equal_approx(center.ground_y(shore), GlacierPiece.SHELF_Y), "en la orilla es una repisa baja de nieve")
	_check(center.ground_y(Vector2(500.0, 500.0)) == -INF, "y afuera no hay hielo")

	# La malla: del hielo de todo el juego, sin contorno, liviana y con todas
	# las caras mirando para afuera (si no, se ve el agua a través).
	var total := 0
	var bad_faces := 0
	var down_faces := 0
	var outlined := false
	for g in glaciers:
		var root3 := _glacier_node(course, g)
		var mi := root3.get_node("Ice") as MeshInstance3D
		var mat := mi.mesh.surface_get_material(0)
		outlined = outlined or mat != IceLook.material() or mat.next_pass != null
		total += g._triangles
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in range(0, verts.size(), 3):
			var n := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i])
			# Godot dibuja la cara que gira como el reloj: su normal va al revés
			# del producto de los lados.
			if n.dot(normals[i]) > 0.0:
				bad_faces += 1
			# Ninguna cara mira para adentro del hielo: las de arriba del agua
			# no pueden mirar bien para abajo (un alero chico sí).
			var lowest := minf(verts[i].y, minf(verts[i + 1].y, verts[i + 2].y))
			if normals[i].y < -0.45 and lowest > 0.3:
				down_faces += 1
	_check(not outlined, "los glaciares usan el material del hielo, sin contorno")
	_check(bad_faces == 0, "todas las caras se ven del lado al que miran (%d al revés)" % bad_faces)
	_check(down_faces == 0, "ninguna cara de arriba del agua mira para abajo (%d)" % down_faces)
	_check(total < 30000, "todos los glaciares del mapa pesan poco (%d triángulos)" % total)
	print("    triángulos por glaciar: %s" % [glaciers.map(func(g: GlacierPiece) -> int: return g._triangles)])

	# La isla de hielo chata: baja, y con público si está cerca de la pista.
	var flat: GlacierPiece
	var far: GlacierPiece
	var near: GlacierPiece
	for g in glaciers:
		if g.height <= 0.5:
			flat = g
		if g.height >= 50.0:
			far = g
		if g.shape_seed == 4:
			near = g
	var flat_box := (_glacier_node(course, flat).get_node("Ice") as MeshInstance3D).get_aabb()
	_check(flat_box.position.y + flat_box.size.y < 4.5, "la isla de hielo chata es baja (%.1f m)" % (flat_box.position.y + flat_box.size.y))
	_check(flat.crowd_amount(course) == 1.0, "cerca de la pista, la isla de hielo tiene público (automático)")
	_check(far.crowd_amount(course) == 0.0, "el glaciar de fondo, no")
	var far_box := (_glacier_node(course, far).get_node("Ice") as MeshInstance3D).get_aabb()
	_check(far_box.position.y + far_box.size.y > 50.0, "el glaciar de fondo es alto (%.0f m)" % (far_box.position.y + far_box.size.y))
	_check(_glacier_node(course, near).get_child_count() > 1, "los de cerca llevan trozos de hielo (bloques, agujas o placas)")

	# Subirse al hielo tira al surfista y lo deja en el agua.
	var rider := get_nodes_in_group("riders")[0] as Rider
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	await _wait(0.2)
	var edge := near.outline()[0]
	for q in near.outline():
		if q.y < edge.y:
			edge = q
	rider.position = Vector3(edge.x, 0.0, edge.y + 0.3)
	rider.speed = 0.0
	await _wait(0.3)
	_check(rider.is_fallen(), "subirse a un glaciar pegado a la pista tira de la tabla")
	_check(not near.covers(rider.position.x, rider.position.z), "y deja al surfista en el agua, fuera del hielo")
	_check(far.affect_rider(course, rider) == false and not far._solid, "un glaciar lejos de la pista no se choca nunca")

	# Un glaciar sobre la pista la tapa (el editor y la revisión lo avisan).
	var on_track := Vector2(course.track.position_at(0.0).x, course.track.position_at(0.0).z)
	_check(near.blocks_track(PackedVector2Array([on_track])) == null, "el que está al lado de la pista no la tapa")
	_check(center.blocks_track(PackedVector2Array([Vector2.ZERO])) != null, "uno dibujado encima, sí")
	m.queue_free()
	await _wait(0.1)


## El nodo que armó un glaciar (están en el orden de las piezas).
func _glacier_node(course: Course, piece: GlacierPiece) -> Node3D:
	var nodes: Array[Node] = []
	for c in course.get_children():
		if String(c.name).begins_with("Glacier"):
			nodes.append(c)
	var index := 0
	for p in course.pieces:
		if p == piece:
			break
		if p is GlacierPiece and not (p as GlacierPiece).outline().is_empty():
			index += 1
	return nodes[index] as Node3D


## El mapa Glaciar del juego: carga bien, es de hielo y los bots lo corren.
func _test_glaciar_map() -> void:
	print("Mapa Glaciar:")
	var index := TrackMap.index_of("glaciar")
	_check(index >= 0, "el mapa Glaciar está en el juego")
	var map := TrackMap.for_layout(index)
	_check(map.is_ice() and map.name == "Glaciar", "es un mapa de hielo")
	_check(map.track_problems().is_empty(), "nada tapa la pista (%s)" % ", ".join(map.track_problems()))
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	config.layout = index
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for level in [1, 3, 4]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m: Node = load("res://main.tscn").instantiate()
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	race.catchup_enabled = false
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	_check(course.map.id == "glaciar" and course.is_ice(), "la carrera es en Glaciar")
	var kinds := {}
	for p in course.pieces:
		kinds[p.type] = int(kinds.get(p.type, 0)) + 1
	_check(int(kinds.get("glacier", 0)) >= 5 and int(kinds.get("iceberg", 0)) >= 8,
		"tiene glaciares y témpanos (%s)" % kinds)
	race.skip_countdown()
	var frames := 0
	while race.state != RaceManager.State.FINISHED and frames < 240 * FPS:
		await process_frame
		frames += 1
	var done := 0
	for r in race.racers:
		done += 1 if race.finished(r) else 0
	_check(done == race.racers.size(), "los bots terminan la vuelta (%d de %d, en %.0f s)" % [done, race.racers.size(), frames / float(FPS)])
	m.queue_free()
	await process_frame
