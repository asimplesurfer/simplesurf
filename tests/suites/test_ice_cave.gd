extends "res://tests/test_base.gd"
## La cueva de hielo: una cueva (rock_formation sobre la pista) en un mapa de
## hielo se arma con las piezas de Blender (CaveBuilder) en vez de tallar la
## roca. El mapa de prueba es Glaciar con una cueva en la esquina noreste
## (tests/maps/prueba_cueva_hielo.json).

## Lo que puede pesar como mucho la cueva del mapa de prueba (260 m de túnel,
## con su masa de hielo): triángulos y mallas (llamadas de dibujo). Ahora son
## unos 26.000 y 13. La roca tallada de antes (tests/maps/cave.json) eran
## 24.500 triángulos y 3 mallas, pero con 9 luces.
const MAX_TRIANGLES := 32000
const MAX_MESHES := 16


func run() -> void:
	await _test_ice_cave()
	await _test_bots_through()


func _cave_of(course: Course) -> RockFormationPiece:
	for p in course.pieces:
		if p is RockFormationPiece and (p as RockFormationPiece).is_cave():
			return p
	return null


func _test_ice_cave() -> void:
	print("Cueva de hielo:")
	var map := _test_map("prueba_cueva_hielo")
	_check(map != null and map.is_ice(), "el mapa de prueba es de hielo")
	_check(map.track_problems().is_empty(), "la cueva no tapa la pista (%s)" % ", ".join(map.track_problems()))
	var m := _main_on("prueba_cueva_hielo")
	root.add_child(m)
	await _wait(0.3)
	var course := m.get_node("Course") as Course
	var cave := _cave_of(course)
	_check(cave != null and cave._ice != null, "en un mapa de hielo la cueva es de hielo (hecha con las piezas de Blender)")
	if cave == null or cave._ice == null:
		m.queue_free()
		await _wait(0.1)
		return
	var node := course.get_node_or_null("Cave") as Node3D
	var inside := node.get_node_or_null("Rock") as MeshInstance3D
	var mouths := node.get_node_or_null("Mouths") as MeshInstance3D
	_check(inside != null and mouths != null and node.get_node_or_null("Mass") != null,
		"tiene el adentro (Cave/Rock), los marcos de las bocas y la masa de hielo")
	var inner_mat := inside.mesh.surface_get_material(0) as ShaderMaterial
	_check(inner_mat != null and inner_mat.shader == CaveBuilder.SHADER, "adentro, el material de la cueva de hielo")
	_check(mouths.mesh.surface_get_material(0) == IceLook.material(), "las bocas, con el material del hielo")
	var ice := node.find_children("Ice", "MeshInstance3D", true, false)
	_check(not ice.is_empty() and ice.all(func(n: Node) -> bool: return (n as MeshInstance3D).mesh.surface_get_material(0) == IceLook.material()),
		"la masa de afuera es un glaciar (material del hielo)")
	# Sin contorno: nada de la cueva tiene un segundo pase (el contorno negro
	# es solo de los personajes).
	var outlined := 0
	var lights := 0
	var tris := 0
	var meshes := 0
	for n in node.find_children("*", "", true, false):
		if n is Light3D:
			lights += 1
		if n is GeometryInstance3D and (n as GeometryInstance3D).material_override != null:
			outlined += 1
		var mesh: Mesh = null
		var copies := 1
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh.instance_count > 0:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
			copies = (n as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			meshes += 1
			var mat := mesh.surface_get_material(s)
			if mat != null and mat.next_pass != null:
				outlined += 1
			tris += _surface_tris(mesh, s) * copies
	_check(outlined == 0, "sin contorno")
	_check(lights == 0, "sin luces (la luz de adentro ya viene pintada)")
	_check(tris <= MAX_TRIANGLES and meshes <= MAX_MESHES,
		"pesa poco: %d triángulos (hasta %d) y %d mallas (hasta %d)" % [tris, MAX_TRIANGLES, meshes, MAX_MESHES])
	# Nada cuelga por debajo del techo sobre la pista (ni el túnel, ni los
	# carámbanos, ni los marcos, ni la masa).
	var low := cave._ice.lowest_over_track(node)
	_check(low >= cave.ceiling, "nada baja del techo (%.0f m) sobre la pista: lo más bajo está a %.1f m" % [cave.ceiling, low])
	_check(cave._ice.icicles >= 10, "cuelgan carámbanos del techo (%d)" % cave._ice.icicles)
	# Los ojos y el techo funcionan igual que en la cueva de roca.
	var t: Vector4 = cave._ice.tunnels[0]
	var mid := course.track.position_at((t.y + t.z) * 0.5 / course.track.length() * TAU)
	_check(cave.darkness_at(mid + Vector3.UP * 2.0) > 0.6, "adentro está oscuro (los ojos se acostumbran)")
	_check(cave.darkness_at(mid + Vector3.UP * (cave.ceiling + 30.0)) == 0.0, "arriba de la cueva, no")
	_check(course.get_node("CaveEyes") is CaveEyes and (course.get_node("CaveEyes") as CaveEyes).caves.has(cave),
		"la cueva se anota para los ojos")
	var rider: Rider = null
	for r in get_nodes_in_group("riders"):
		rider = r
		break
	if rider:
		rider.position = mid + Vector3.UP * (cave.ceiling + 3.0)
		rider.vertical_speed = 8.0
		cave.affect_rider(course, rider)
		_check(rider.position.y <= cave.ceiling - 2.4 + 0.01 and rider.vertical_speed <= 0.0,
			"adentro no se sube más que el techo")
	m.queue_free()
	await _wait(0.1)


func _surface_tris(mesh: Mesh, s: int) -> int:
	var arrays := mesh.surface_get_arrays(s)
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0:
		return (idx as PackedInt32Array).size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


## Una vuelta de bots por el mapa de prueba: todos pasan por la cueva y
## terminan.
func _test_bots_through() -> void:
	print("Bots por la cueva de hielo:")
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	config.custom_map = _test_map("prueba_cueva_hielo")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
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
	(m.get_node("Course") as Course).map = config.custom_map
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var cave := _cave_of(course)
	_check(cave != null and cave._ice != null, "la carrera tiene la cueva de hielo")
	race.skip_countdown()
	var through := {}
	var frames := 0
	while race.state != RaceManager.State.FINISHED and frames < 240 * FPS:
		await process_frame
		frames += 1
		if cave != null and frames % 10 == 0:
			for r in race.racers:
				if cave.darkness_at((r as Rider).position) > 0.3:
					through[r] = true
	var done := 0
	for r in race.racers:
		done += 1 if race.finished(r) else 0
	_check(through.size() == race.racers.size(), "todos pasan por adentro de la cueva (%d de %d)" % [through.size(), race.racers.size()])
	_check(done == race.racers.size(), "y terminan la vuelta (%d de %d, en %.0f s)" % [done, race.racers.size(), frames / float(FPS)])
	m.queue_free()
	await process_frame
