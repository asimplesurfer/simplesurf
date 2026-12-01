class_name CourseObstacles
extends RefCounted
## Pone los círculos de nitro y las rocas en la pista. Los círculos puestos a
## mano en el mapa (piezas nitro_ring) van donde dicen; los demás (`ring_count`)
## y las rocas se reparten al azar (con una semilla fija: el mismo mapa siempre
## tiene los mismos obstáculos), lejos de la largada y sin pegarse entre sí.


static func place(course: Course, ring_count: int, rock_count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = course.layout_seed
	var lane := course.half_width - 5.0
	var spots := course.registered("nitro_ring")
	# Prueba de diseños (Tropical de día): cada círculo sin diseño elegido, con
	# uno distinto y su cartel (ver RingLook.preview_for). Vacío: el aro celeste.
	var looks := RingLook.preview_for(course, ring_count + spots.size())

	# Los puestos a mano: en su lugar, mirando hacia donde va la carrera ahí
	# (en un camino alternativo, hacia donde va ese camino). No usan el azar:
	# los que se reparten solos quedan como siempre (las rocas los esquivan).
	for spot in spots:
		var piece := spot as NitroRingPiece
		var ring := NitroRing.new()
		if piece.look != "":
			ring.look_id = piece.look
		else:
			_set_look(ring, looks, course.rings.size())
		ring.position = Vector3(piece.x, 0.0, piece.z)
		var loc := course.track.locate_route(ring.position)
		ring.rotation.y = course.track.heading_on(int(loc.z), loc.x)
		course.add_child(ring)
		course.rings.append(ring)

	for i in ring_count:
		var angle := TAU * (i + 0.5) / ring_count + rng.randf_range(-0.15, 0.15)
		angle = wrapf(angle, -PI, PI)
		if course.in_start_zone(angle):
			angle += 0.6
		var ring := NitroRing.new()
		_set_look(ring, looks, course.rings.size())
		ring.position = course.track.position_at(angle, rng.randf_range(-lane, lane))
		ring.rotation.y = course.track.heading_at(angle)
		course.add_child(ring)
		course.rings.append(ring)

	var placed := 0
	var attempts := 0
	while placed < rock_count and attempts < 500:
		attempts += 1
		var angle := rng.randf_range(-PI, PI)
		if course.in_start_zone(angle):
			continue
		var pos := course.track.position_at(angle, rng.randf_range(-lane, lane))
		if _too_close(course, pos, 10.0):
			continue
		_add_rock(course, rng, pos, placed + 1)
		placed += 1

	# Caminos alternativos: aros y rocas en la misma proporción que la
	# principal (según su largo). Van después, así los mapas sin bifurcaciones
	# siguen con los obstáculos de siempre.
	var track := course.track as PathTrack
	if track == null:
		return
	for b in track.branches:
		var share := b.length / maxf(track.length(), 1.0)
		var rings_here := roundi(ring_count * share)
		for i in rings_here:
			var s := b.length * (i + 0.5) / rings_here + rng.randf_range(-6.0, 6.0)
			var ring := NitroRing.new()
			_set_look(ring, looks, course.rings.size())
			ring.position = track.branch_position(b, s, rng.randf_range(-lane, lane))
			var d := track.branch_position(b, s + 1.0) - track.branch_position(b, s)
			ring.rotation.y = atan2(-d.x, -d.z)
			course.add_child(ring)
			course.rings.append(ring)
		var rocks_here := roundi(rock_count * share)
		var done := 0
		var tries := 0
		while done < rocks_here and tries < 200:
			tries += 1
			# Lejos de las puntas (ahí se abre de la principal).
			var s := rng.randf_range(25.0, maxf(b.length - 25.0, 26.0))
			var pos := track.branch_position(b, s, rng.randf_range(-lane, lane))
			if _too_close(course, pos, 10.0):
				continue
			_add_rock(course, rng, pos, course.rocks.size() + 1)
			done += 1


static func _set_look(ring: NitroRing, looks: Array[String], index: int) -> void:
	if looks.is_empty():
		return
	ring.look_id = looks[index % looks.size()]
	ring.show_label = true


static func _add_rock(course: Course, rng: RandomNumberGenerator, pos: Vector3, rock_seed: int) -> void:
	var rock := Rock.new()
	rock.radius = rng.randf_range(1.4, 2.8)
	rock.height = rock.radius * rng.randf_range(1.0, 1.6)
	rock.rock_seed = rock_seed
	rock.position = pos + Vector3(0.0, -0.6, 0.0)
	rock.rotation.y = rng.randf_range(0.0, TAU)
	course.add_child(rock)
	course.rocks.append(rock)


static func _too_close(course: Course, pos: Vector3, min_distance: float) -> bool:
	for ring in course.rings:
		if Vector2(ring.position.x - pos.x, ring.position.z - pos.z).length() < min_distance:
			return true
	for rock in course.rocks:
		if Vector2(rock.position.x - pos.x, rock.position.z - pos.z).length() < min_distance:
			return true
	return false
