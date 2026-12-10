extends "res://tests/test_base.gd"
## El ambiente de hielo: el agua polar, los glaciares, los témpanos, los
## bloques de hielo que se chocan y el mapa Glaciar.


func run() -> void:
	_test_water()
	await _test_ice_map()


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
