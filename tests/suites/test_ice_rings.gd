extends "res://tests/test_base.gd"
## Los aros de nitro de los mapas de hielo: arcos de hielo y pingüinos que
## saltan (en vez de los delfines). Y los modelos de los pingüinos, que
## también usa el público de los glaciares.

## Los diseños de antes del hielo (los de los mapas de mar y de río).
const LEGACY := ["delfines1", "delfines2", "delfines3", "delfines4", "delfines5", "arco1", "arco3", "arco4"]


func run() -> void:
	_test_penguin_models()
	_test_designs()
	await _test_ice_rings()


## Los pingüinos: una malla por pose, todas con el mismo material (colores de
## una textura chiquita), sin contorno y con las medidas que dice PenguinModels.
func _test_penguin_models() -> void:
	print("Modelos de pingüino:")
	var loaded := true
	var one_surface := true
	var light := true
	var with_uv := true
	var tris := PackedStringArray()
	for pose: String in PenguinModels.POSES:
		var mesh := PenguinModels.mesh(pose)
		loaded = loaded and mesh != null and PenguinModels.has(pose)
		if mesh == null:
			continue
		one_surface = one_surface and mesh.get_surface_count() == 1 and mesh.surface_get_material(0) == PenguinModels.material()
		var arrays := mesh.surface_get_arrays(0)
		var count := (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		light = light and count > 100 and count <= 700
		with_uv = with_uv and arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() > 0
		tris.append("%s %d" % [pose, count])
	_check(loaded and PenguinModels.POSES.size() == 4, "están las cuatro poses (parado, festejando, estirado y de panza)")
	_check(one_surface, "cada una es una sola malla con el mismo material (sirve para repetirla con MultiMesh)")
	_check(with_uv and PenguinModels.material().albedo_texture != null,
		"los colores salen de una textura (no del color de vértice, que en el navegador no llega a las MultiMesh)")
	_check(light, "pocas caras cada una (%s)" % ", ".join(tris))
	_check(PenguinModels.material().next_pass == null, "sin contorno (son animales del mapa)")
	var stand := PenguinModels.mesh(PenguinModels.STAND).get_aabb()
	_check(absf(stand.position.y) < 0.02 and absf(stand.end.y - PenguinModels.HEIGHT) < 0.05,
		"parado: los pies en el piso y mide lo que dice (%.2f m)" % stand.end.y)
	var cheer := PenguinModels.mesh(PenguinModels.CHEER).get_aabb()
	_check(absf(cheer.position.y) < 0.02 and cheer.size.x > stand.size.x + 0.1, "festejando: parado igual, con las aletas abiertas")
	var dive := PenguinModels.mesh(PenguinModels.DIVE).get_aabb()
	_check(absf(dive.size.z - PenguinModels.LENGTH) < 0.06 and dive.get_center().length() < 0.05 and dive.size.z > dive.size.y * 1.6,
		"estirado: acostado, con el centro en el origen y el largo que dice (%.2f m)" % dive.size.z)
	var slide := PenguinModels.mesh(PenguinModels.SLIDE).get_aabb()
	_check(absf(slide.position.y) < 0.02 and slide.size.y < stand.size.y * 0.8, "de panza: apoyado en el piso")
	var node := PenguinModels.instance(PenguinModels.STAND)
	_check(node.mesh == PenguinModels.mesh(PenguinModels.STAND) and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"instance() da un nodo listo, sin sombra propia si no se pide")
	node.free()


## El reparto de diseños: en un mapa de hielo, solo los de hielo; en los
## demás, exactamente los de siempre (el reparto no cambió).
func _test_designs() -> void:
	print("Reparto de diseños por ambiente:")
	var complete := true
	for id: String in RingLook.ICE:
		complete = complete and RingLook.NAMES.has(id) and RingLook.DESCRIPTIONS.has(id) and RingLook.HALF_WIDTH.has(id) \
			and RingLook.HEIGHT.has(id) and RingLook.design_is_ice(id)
	_check(complete and RingLook.ICE.size() == 6, "los seis diseños de hielo tienen nombre, descripción y medidas")
	var kinds := true
	for id: String in RingLook.ICE:
		var look := RingLook.make(id)
		if id.begins_with("hielo"):
			kinds = kinds and look is RingIceArchLook and RingLook.design_is_solid(id)
		else:
			kinds = kinds and look is RingPenguinLook and not RingLook.design_is_solid(id)
		look.free()
	_check(kinds, "los arcos de hielo se chocan; los pingüinos, no")
	_check(not RingLook.design_is_ice("delfines1") and RingLook.design_is_solid("arco1") and not RingLook.design_is_solid("delfines1"),
		"los de siempre siguen igual (los arcos se chocan, los delfines no)")
	# Hielo: solo los de hielo, todos.
	var ice := Course.new()
	ice.map = TrackMap.from_dict({"id": "hielo_x", "water": "hielo"})
	var ice_designs := RingLook.designs_for(ice, 14)
	var only_ice := ice_designs.size() == 14
	var seen := {}
	for id in ice_designs:
		only_ice = only_ice and RingLook.ICE.has(id)
		seen[id] = true
	_check(only_ice and seen.size() == RingLook.ICE.size(), "un mapa de hielo reparte solo diseños de hielo, y salen todos (%d)" % seen.size())
	_check(RingLook.designs_for(ice, 14) == ice_designs, "siempre el mismo reparto para el mismo mapa")
	ice.free()
	# Mar y río: el reparto de siempre, sin ninguno de hielo.
	var same := true
	var maps: Array[TrackMap] = [TrackMap.from_dict({"id": "mar_x"}), TrackMap.from_dict({"id": "rio_x", "water": "rio"})]
	for map in TrackMap.all():
		if not map.is_ice():
			maps.append(map)
	for map in maps:
		var course := Course.new()
		course.map = map
		for count: int in [0, 5, 8, 13, 20]:
			same = same and RingLook.designs_for(course, count) == _legacy_designs(course, count)
		course.free()
	_check(same, "los mapas de mar y de río reparten exactamente los diseños de siempre (%d mapas)" % maps.size())


## El reparto como era antes de que hubiera diseños de hielo.
static func _legacy_designs(course: Course, count: int) -> Array[String]:
	var out: Array[String] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.layout_seed, course.map.id if course.map else ""])
	while out.size() < maxi(count, LEGACY.size()):
		var round: Array[String] = []
		for id: String in LEGACY:
			round.append(id)
		RingLook._shuffle(round, rng)
		out.append_array(round)
	return out.slice(0, maxi(count, LEGACY.size()))


## En un mapa de hielo: todos los aros con un diseño de hielo. Los arcos
## cumplen las reglas de los arcos (quietos, techo alto, por el centro se pasa
## y da nitro, las patas tiran de la tabla, adentro ninguna ola levanta); los
## pingüinos saltan.
func _test_ice_rings() -> void:
	print("Aros de nitro en un mapa de hielo:")
	var m := _main_on("prueba_aros_hielo")
	root.add_child(m)
	await _wait(0.3)
	var course := m.get_node("Course") as Course
	var water := m.get_node("Water") as Water
	var ids := {}
	var all_ice := course.is_ice() and not course.rings.is_empty()
	var no_outline := true
	var ice_material := true
	for ring in course.rings:
		all_ice = all_ice and ring.look != null and RingLook.ICE.has(ring.look_id)
		ids[ring.look_id] = true
		if ring.look == null:
			continue
		for mi in ring.look.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			for k in mesh.get_surface_count() if mesh else 0:
				var mat := mesh.surface_get_material(k)
				if mat and mat.next_pass:
					no_outline = false
		if ring.look is RingIceArchLook:
			var ice := ring.look.get_node("Ice") as MeshInstance3D
			ice_material = ice_material and ice != null and ice.mesh.surface_get_material(0) == IceLook.material()
	_check(all_ice, "todos los aros tienen un diseño de hielo (%d aros)" % course.rings.size())
	_check(ids.size() == RingLook.ICE.size(), "y están los seis (%s)" % ", ".join(ids.keys()))
	_check(no_outline, "sin contorno (el contorno es solo para los personajes)")
	_check(ice_material, "los arcos, con el material de todo el hielo")
	# El aro puesto a mano con su diseño.
	var placed := course.rings[0]
	_check(placed.look_id == "hielo1" and placed.look is RingIceArchLook and Vector2(placed.position.x, placed.position.z + 90.0).length() < 0.01,
		"un aro puesto a mano lleva el diseño de hielo que dice el mapa")

	var rider := m.get_tree().get_first_node_in_group("riders") as Rider
	# Los arcos de hielo: las reglas de los arcos.
	var arches: Array[NitroRing] = []
	for r in course.rings:
		if r.look is RingIceArchLook:
			arches.append(r)
	var still := true
	var center_ok := true
	var leg_hits := true
	var high := true
	var fits := true
	var sizes := PackedStringArray()
	for r in arches:
		var look := r.look
		still = still and look.top_level and look.anchored
		var ground := look.global_position.y
		rider.position = Vector3(r.position.x, ground, r.position.z)
		center_ok = center_ok and not r.is_hitting(rider) and r.catch_radius() >= 2.5
		var at := look.to_global(_arch_leg(look))
		rider.position = Vector3(at.x, ground, at.z)
		leg_hits = leg_hits and r.is_hitting(rider)
		high = high and look.catch_top >= 6.0
		fits = fits and r.solid_half_width() <= RingLook.HALF_WIDTH[r.look_id] and r.solid_half_width() > 4.0
		sizes.append("%s: centro %.1f m, techo %.1f m" % [r.look_id, r.catch_radius(), look.catch_top])
	_check(arches.size() >= 3 and still, "los arcos de hielo quedan quietos (no suben y bajan con el agua)")
	_check(center_ok, "por el centro se pasa sin chocar, con lugar (%s)" % "; ".join(sizes))
	_check(leg_hits, "las patas se chocan")
	_check(high, "el techo queda alto: 6 m o más")
	_check(fits, "lo que se choca entra en el ancho que se le reserva")
	# Pasar por el centro: nitro y motivación.
	var arch := arches[0]
	for r in arches:
		if absf(course.track.lateral_of(r.position)) < absf(course.track.lateral_of(arch.position)):
			arch = r
	rider.position = Vector3(arch.position.x, arch.position.y - 0.9, arch.position.z)
	var before := rider.nitro
	_check(arch.try_collect(rider, 1000.0) and rider.nitro > before and rider.motivation_timer > 0.0,
		"pasar por el centro de un arco de hielo carga nitro y da motivación (%s)" % arch.look_id)
	# Adentro del arco ninguna ola grande levanta.
	_check(course.calm_zones().size() == arches.size(), "cada arco de hielo tiene su zona de agua quieta")
	var at_arch := Vector2(arch.position.x, arch.position.z)
	var reach := maxf(arch.catch_radius(), arch.solid_half_depth()) + Course.CALM_MARGIN + Course.CALM_FADE
	var swell := Swell.new()
	swell.center = at_arch
	swell.direction = Vector2(1.0, 0.0)
	swell.speed = 0.0
	swell.max_amplitude = 3.0
	swell.width = 5.0
	swell.half_length = reach + 20.0
	swell.lifetime = 100.0
	swell.grow_time = 0.01
	swell.update(0.05)
	water.add_swell(swell)
	var along := at_arch + Vector2(0.0, reach + 6.0)
	_check(water.land_fade(at_arch) < 0.01 and water.swell_height_at(at_arch.x, at_arch.y) < 0.05
		and water.swell_height_at(along.x, along.y) > 1.0,
		"adentro del arco la ola grande no levanta (%.2f m; más allá, %.1f m)" % [
			water.swell_height_at(at_arch.x, at_arch.y), water.swell_height_at(along.x, along.y)])
	water.swells.erase(swell)
	water.clear_swells()

	# Los pingüinos: el centro grande, no se chocan y saltan.
	var penguins: Array[NitroRing] = []
	for r in course.rings:
		if r.look is RingPenguinLook:
			penguins.append(r)
	var roomy := true
	var dive_pose := true
	var jumping := true
	var counts := PackedStringArray()
	for r in penguins:
		rider.position = Vector3(r.position.x, r.look.global_position.y, r.position.z)
		roomy = roomy and r.catch_radius() > r.radius * 1.2 and not r.is_hitting(rider) and r.solid_half_width() == 0.0
		var birds := r.look.find_children("Penguin*", "MeshInstance3D", true, false)
		counts.append("%s %d" % [r.look_id, birds.size()])
		for b in birds:
			dive_pose = dive_pose and (b as MeshInstance3D).mesh == PenguinModels.mesh(PenguinModels.DIVE)
		# Un par de segundos de saltos: todos salen del agua, bien alto, y vuelven a entrar.
		var top := {}
		var hidden := {}
		for f in 90:
			r.look._time += 0.05
			r.look.animate(0.05)
			for b in birds:
				var bird := b as MeshInstance3D
				if bird.visible:
					top[bird] = maxf(top.get(bird, 0.0), bird.position.y)
				else:
					hidden[bird] = true
		for b in birds:
			jumping = jumping and top.get(b, 0.0) > 3.5 and hidden.has(b)
		jumping = jumping and birds.size() >= 4
	_check(penguins.size() >= 3 and roomy, "los pingüinos tienen el centro más grande que el aro y no se chocan")
	_check(dive_pose, "saltan estirados (la pose del salto) (%s)" % ", ".join(counts))
	_check(jumping, "todos saltan alto por arriba del paso y vuelven a entrar al agua")
	var ring := penguins[0]
	rider.position = Vector3(ring.position.x, ring.position.y - 0.9, ring.position.z)
	before = rider.nitro
	_check(ring.try_collect(rider, 2000.0) and rider.nitro > before, "pasar por abajo de los pingüinos carga nitro (%s)" % ring.look_id)

	# Chocar una pata de verdad: tira de la tabla y lo deja pasando el arco.
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	var leg_at := arch.look.to_global(_arch_leg(arch.look))
	rider.position = Vector3(leg_at.x, water.height_at(leg_at.x, leg_at.z), leg_at.z)
	rider.vertical_speed = 0.0
	for i in 3:
		await m.get_tree().physics_frame
	var fwd := -arch.global_transform.basis.z
	var past := Vector2(rider.position.x - arch.position.x, rider.position.z - arch.position.z).dot(Vector2(fwd.x, fwd.z).normalized())
	_check(rider.is_fallen() and past > arch.solid_half_depth(),
		"chocar el arco de hielo (%s) tira de la tabla y lo deja pasando el arco (%.1f m)" % [arch.look_id, past])
	m.queue_free()
	await _wait(0.1)


## Una pata del arco (coordenadas propias): lo primero que se choca al nivel
## del agua, yendo del centro hacia los costados.
static func _arch_leg(look: RingLook) -> Vector3:
	var x := 0.0
	while x < 15.0:
		for side: float in [1.0, -1.0]:
			var p := Vector3(side * x, 0.3, 0.0)
			if look._inside(p, 0.0):
				return p
		x += 0.1
	return Vector3.ZERO
