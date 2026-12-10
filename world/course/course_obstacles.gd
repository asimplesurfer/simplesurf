class_name CourseObstacles
extends RefCounted
## Pone los círculos de nitro y las rocas en la pista. Los círculos puestos a
## mano en el mapa (piezas nitro_ring) van donde dicen; los demás (`ring_count`)
## y las rocas se reparten al azar (con una semilla fija: el mismo mapa siempre
## tiene los mismos obstáculos), lejos de la largada y sin pegarse entre sí.
##
## Cada círculo tiene un diseño (delfines o un arco natural; ver RingLook): el
## que le toca en el reparto del mapa, si entra donde cae. Uno ancho se corre
## hacia el medio (no se mete en la orilla); bajo un techo (cueva, techo de
## selva) solo va uno que entre de alto; donde la pista pasa dos veces (un
## cruce, como el del ocho, o un tramo pegado a otro) no va uno que se choca
## (un arco taparía la otra pasada). Si no, el siguiente del reparto. Uno
## puesto a mano no se corre: lleva el diseño que dice el mapa o, si no dice
## (automático), el primero del reparto que entre ahí.

## Cuánto se puede pasar un diseño de las corcheras (m): hasta la orilla hay agua.
const SIDE_ROOM := 2.0
## Lugar que se deja entre lo más alto de un diseño y un techo (m).
const ROOF_ROOM := 1.0


static func place(course: Course, ring_count: int, rock_count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = course.layout_seed
	var lane := course.half_width - 5.0
	# El reparto de diseños del mapa (ver RingLook.designs_for).
	var looks := RingLook.designs_for(course, ring_count)
	var track := course.track as PathTrack
	# Los del azar (en la pista y en los caminos alternativos) van primero en el
	# reparto; los puestos a mano automáticos siguen después. Así tener aros
	# puestos no cambia los del azar.
	var random_total := ring_count
	if track:
		for b in track.branches:
			random_total += roundi(ring_count * b.length / maxf(track.length(), 1.0))
	var index := 0

	# Los puestos a mano: en su lugar, mirando hacia donde va la carrera ahí
	# (en un camino alternativo, hacia donde va ese camino). Van antes de las
	# rocas, para que las rocas los esquiven.
	var spots := course.registered("nitro_ring")
	for j in spots.size():
		var piece := spots[j] as NitroRingPiece
		var ring := NitroRing.new()
		ring.position = Vector3(piece.x, 0.0, piece.z)
		var loc := course.track.locate_route(ring.position)
		var id := piece.look
		if id == "":
			id = _fit_at(course, looks, random_total + j, ring.position, loc.y)
		_set_look(ring, id)
		ring.rotation.y = course.track.heading_on(int(loc.z), loc.x)
		course.add_child(ring)
		course.rings.append(ring)

	for i in ring_count:
		var angle := TAU * (i + 0.5) / ring_count + rng.randf_range(-0.15, 0.15)
		angle = wrapf(angle, -PI, PI)
		if course.in_start_zone(angle):
			angle += 0.6
		var ring := NitroRing.new()
		var lateral := rng.randf_range(-lane, lane)
		# Ni encima de una rampa ni donde se cae al salir volando: más adelante.
		# (Sin rampas en el mapa, nada cambia.)
		var tries := 0
		while tries < 6 and _on_ramp(course, course.track.position_at(angle, lateral)):
			angle = wrapf(angle + 12.0 * TAU / maxf(course.track.length(), 1.0), -PI, PI)
			tries += 1
		var fit := _fit(course, looks, index, lateral,
			func(lat: float) -> Vector3: return course.track.position_at(angle, lat))
		index += 1
		_set_look(ring, fit[0])
		ring.position = course.track.position_at(angle, fit[1])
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
	if track == null:
		return
	for b in track.branches:
		var share := b.length / maxf(track.length(), 1.0)
		var rings_here := roundi(ring_count * share)
		for i in rings_here:
			var s := b.length * (i + 0.5) / rings_here + rng.randf_range(-6.0, 6.0)
			var ring := NitroRing.new()
			var lateral := rng.randf_range(-lane, lane)
			var fit := _fit(course, looks, index, lateral,
				func(lat: float) -> Vector3: return track.branch_position(b, s, lat))
			index += 1
			_set_look(ring, fit[0])
			ring.position = track.branch_position(b, s, fit[1])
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


static func _set_look(ring: NitroRing, id: String) -> void:
	if id == "":
		return
	ring.look_id = id
	# Mientras se eligen los diseños, cada uno con su cartel.
	ring.show_label = RingLook.SHOW_LABELS


## El diseño para un círculo y su desvío: el que le toca (`looks[index]`) o el
## siguiente del reparto que entre. `pos_of(lateral)` da dónde queda con ese
## desvío. Devuelve [id, desvío] ("" si no hay reparto: el aro celeste).
static func _fit(course: Course, looks: Array[String], index: int, lateral: float, pos_of: Callable) -> Array:
	if looks.is_empty():
		return ["", lateral]
	for k in looks.size():
		var id := looks[(index + k) % looks.size()]
		var half: float = RingLook.HALF_WIDTH[id]
		var height: float = RingLook.HEIGHT[id]
		# A lo ancho: que no se meta en la orilla (se corre hacia el medio).
		var room := course.half_width + SIDE_ROOM - half
		if room < 0.0:
			continue
		var lat := clampf(lateral, -room, room)
		# A lo alto: bajo un techo, que entre (en la cueva el techo baja hacia
		# las paredes: se prueba más al medio).
		for tries in [lat, lat * 0.5, 0.0]:
			var p: Vector3 = pos_of.call(tries)
			if height + ROOF_ROOM <= _roof_at(course, p, tries, half) and not _blocks_other_pass(course, id, p, half):
				return [id, tries]
	return [looks[index % looks.size()], 0.0]


## El diseño para un círculo puesto a mano en `p` (sin correrlo): el que le
## toca (`looks[index]`) o el siguiente del reparto que entre ahí, de ancho y
## de alto. Si ninguno entra, el que le toca.
static func _fit_at(course: Course, looks: Array[String], index: int, p: Vector3, lateral: float) -> String:
	if looks.is_empty():
		return ""
	for k in looks.size():
		var id := looks[(index + k) % looks.size()]
		var half: float = RingLook.HALF_WIDTH[id]
		if absf(lateral) + half > course.half_width + SIDE_ROOM:
			continue
		if RingLook.HEIGHT[id] + ROOF_ROOM <= _roof_at(course, p, lateral, half) and not _blocks_other_pass(course, id, p, half):
			return id
	return looks[index % looks.size()]


## true si en `p` el diseño `id` se choca y taparía otra pasada de la pista
## (un cruce o un tramo pegado: a su alcance pasa la pista más de una vez).
static func _blocks_other_pass(course: Course, id: String, p: Vector3, half: float) -> bool:
	if not RingLook.design_is_solid(id):
		return false
	return course.track.angles_near(p, course.half_width + half).size() > 1


## Hasta qué altura hay lugar en p (INF a cielo abierto): el techo de una cueva
## (en arco: más bajo hacia las paredes, contando el ancho del diseño) o el de
## la selva.
static func _roof_at(course: Course, p: Vector3, lateral: float, half: float) -> float:
	var roof := INF
	for piece in course.pieces:
		if piece is RockFormationPiece and piece.is_cave() and piece.covers(p.x, p.z):
			var cave := piece as RockFormationPiece
			# Corte del túnel: paredes rectas hasta wall y techo en arco.
			var wall := cave.ceiling * 0.55
			var x := clampf((absf(lateral) + half * 0.5) / course.half_width, 0.0, 1.0)
			roof = minf(roof, wall + sin(acos(x)) * (cave.ceiling - wall))
		elif piece is JungleCanopyPiece:
			roof = minf(roof, (piece as JungleCanopyPiece).top_at(p.x, p.z))
	return roof


static func _add_rock(course: Course, rng: RandomNumberGenerator, pos: Vector3, rock_seed: int) -> void:
	var rock := Rock.new()
	rock.radius = rng.randf_range(1.4, 2.8)
	rock.height = rock.radius * rng.randf_range(1.0, 1.6)
	rock.rock_seed = rock_seed
	rock.ice = course.is_ice()
	rock.position = pos + Vector3(0.0, -0.6, 0.0)
	rock.rotation.y = rng.randf_range(0.0, TAU)
	course.add_child(rock)
	course.rocks.append(rock)


## true si en `pos` hay una rampa, su entrada o donde se cae al salir volando.
## (La rampa va sin tipo: nombrar RampPiece acá la deja a medio cargar si
## GameSettings arma los mapas en ese momento; ver AIController._ramp_target.)
static func _on_ramp(course: Course, pos: Vector3) -> bool:
	for ramp in course.registered("ramp"):
		if ramp.keeps_clear(pos, 6.0):
			return true
	return false


static func _too_close(course: Course, pos: Vector3, min_distance: float) -> bool:
	for ring in course.rings:
		# (Más lejos de un arco ancho: ni pegada a sus patas.)
		if Vector2(ring.position.x - pos.x, ring.position.z - pos.z).length() < min_distance + ring.solid_half_width():
			return true
	for rock in course.rocks:
		if Vector2(rock.position.x - pos.x, rock.position.z - pos.z).length() < min_distance:
			return true
	# Ni encima de una rampa, ni en su entrada, ni donde se cae al salir volando.
	for ramp in course.registered("ramp"):
		if ramp.keeps_clear(pos, min_distance):
			return true
	return false
