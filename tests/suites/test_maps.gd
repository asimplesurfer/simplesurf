extends "res://tests/test_base.gd"
## Mapas: los archivos de mapas y piezas, y los mapas de prueba de tests/maps/
## (archipiélago, la cueva y El Atolón con tormenta), que ya no están en el juego.


func run() -> void:
	_test_map_files()
	_test_pieces()
	_test_editor_catalog()
	_test_bezier()
	_test_start_straight()
	_test_start_grid()
	_test_land_region()
	_test_edges_on_border()
	_test_edges_never_stick()
	_test_water_palette()
	await _test_cave()
	await _test_cave_map()
	await _test_tropical_island()
	await _test_tropical_buoys_stuck()
	await _test_bump_never_crosses_buoys()
	await _test_jungle_bank()
	await _test_jungle_ring()
	await _test_jungle_canopy()
	await _test_no_land_on_track()
	await _test_waves_narrow_river()
	await _test_night()
	await _test_ring_looks()
	await _test_ring_openings()
	await _test_arch_play()
	await _test_waves_split()
	await _test_ring_designs_fit()
	await _test_placed_rings()
	await _test_placed_rocks()
	await _test_placed_crowd()
	await _test_buoys()
	await _test_calm_zone()
	await _test_archipelago()
	await _test_atoll()


func _test_map_files() -> void:
	print("Archivos de mapas:")
	var maps := TrackMap.all()
	_check(maps.size() >= 3, "se leen los mapas de la carpeta (%d)" % maps.size())
	var listed := PackedStringArray()
	for m in maps:
		listed.append(m.id)
	_check(
		listed.has("classic") and listed.has("tropical") and listed.has("amazonas") and listed.has("ocho")
		and not listed.has("archipelago") and not listed.has("atoll") and not listed.has("cave"),
		"en el juego están Anillo, Tropical, Amazonas y Ocho (%s)" % ", ".join(listed)
	)
	var orders := {}
	var ids := {}
	var all_ok := true
	for m in maps:
		var errors := PackedStringArray()
		TrackMap.load_file(TrackMap.FOLDER + m.id + ".json", errors)
		if not errors.is_empty():
			all_ok = false
			print("    %s: %s" % [m.id, "; ".join(errors)])
		orders[m.order] = true
		ids[m.id] = true
	_check(all_ok, "todos los mapas están bien escritos")
	_check(orders.size() == maps.size() and ids.size() == maps.size(), "cada mapa tiene su número y su nombre propios")
	_check(GameSettings.track_layout_names().size() == maps.size(), "el menú muestra todos los mapas")
	# Ida y vuelta: leer y volver a escribir un mapa da lo mismo.
	var tropical := maps[TrackMap.index_of("tropical")]
	var again := TrackMap.from_dict(JSON.parse_string(JSON.stringify(tropical.to_dict())))
	_check(
		again.path == tropical.path and again.pieces == tropical.pieces
		and again.laps == tropical.laps,
		"un mapa se puede exportar y volver a leer igual"
	)


## Las corcheras nunca traban: en todos los mapas, por los dos bordes y por
## cada ramal, alguien que va a fondo empujando contra las boyas siempre sigue
## avanzando. (En el Tropical, del lado de afuera de un quiebre del camino, el
## borde lo devolvía cada cuadro al mismo punto y quedaba quieto con turbo.)
func _test_edges_never_stick() -> void:
	print("Corcheras que no traban ni se atraviesan:")
	const STEP := 0.3  # m por cuadro (18 m/s a 60 cuadros por segundo)
	const STUCK_STEPS := 12  # 0,2 s sin avanzar
	for m in TrackMap.all():
		var t := m.make_track()
		var limit: float = m.half_width - Course.EDGE_MARGIN
		var worst := 0
		var where := Vector2.ZERO
		var widest := 0.0
		var widest_at := Vector2.ZERO
		for route in t.route_count():
			for side in [-1.0, 1.0]:
				# Torcido apenas hacia la corchera, y a 45 grados contra ella.
				for push in [0.15, 1.0]:
					var a0 := 0.0
					if route > 0:
						var b = (t as PathTrack).branches[route - 1]
						a0 = (b.s_from + 2.0) / t.length() * TAU
					var p := t.position_on(route, a0, side * (limit - 0.3))
					var run := 0
					var n := int(t.length() / STEP)
					for i in n:
						var loc := t.locate_route(p)
						var r := int(loc.z)
						var tan := t.tangent_on(r, loc.x)
						var out := t.position_on(r, loc.x, side) - t.position_on(r, loc.x, 0.0)
						var dir: Vector2 = (Vector2(tan.x, tan.z).normalized() + Vector2(out.x, out.z).normalized() * float(push)).normalized()
						var before := Vector2(p.x, p.z)
						p += Vector3(dir.x, 0.0, dir.y) * STEP
						loc = t.locate_route(p)
						if absf(loc.y) > limit:
							p = Course.edge_clamp(t, p, loc, limit)
						var lat := absf(t.locate_route(p).y)
						if lat > widest:
							widest = lat
							widest_at = Vector2(p.x, p.z)
						var moved := (Vector2(p.x, p.z) - before).dot(Vector2(tan.x, tan.z).normalized())
						run = run + 1 if moved < STEP * 0.25 else 0
						if run > worst:
							worst = run
							where = Vector2(p.x, p.z)
						# Un ramal que vuelve a la principal termina su recorrido ahí.
						if route > 0 and int(t.locate_route(p).z) != route and i > 20:
							break
		_check(worst < STUCK_STEPS, "%s: contra las boyas nunca queda quieto (peor: %d cuadros en %s)" % [m.name, worst, where])
		_check(widest <= limit + 0.25, "%s: nunca atraviesa las boyas, de ningún lado (máx %.2f m de %.1f, en %s)" % [m.name, widest, m.half_width, widest_at])


## Boyas y corcheras: todas en el borde real de la pista. En las curvas
## cerradas el borde de adentro hacía un rulo y dejaba boyas dentro de la pista
## (se atravesaban) y corcheras cruzadas.
func _test_edges_on_border() -> void:
	print("Boyas en el borde:")
	for m in TrackMap.all():
		if m.is_ring():
			continue
		var t := PathTrack.new(m.path, m.half_width, m.handles_in, m.handles_out, m.smoothing, m.start)
		var markers := CourseMarkers.new()
		markers.track = t
		var inside := 0
		var total := 0
		for side in [-1.0, 1.0]:
			var lat: float = side * m.half_width
			var n := int(t.length() / 2.0)
			for i in n:
				var p := t.position_at(TAU * i / n, lat)
				if markers._on_edge(p, lat):
					total += 1
					if absf(t.lateral_of(p)) < m.half_width - 1.0:
						inside += 1
		markers.free()
		_check(inside == 0 and total > 0, "%s: ninguna boya adentro de la pista (%d en el borde)" % [m.name, total])


## Colores del agua: una base (día) y los climas salen de ella.
func _test_water_palette() -> void:
	print("Colores del agua por clima:")
	for climate in WaterPalette.CLIMATES:
		var cols := WaterPalette.colors(climate)
		var own: Dictionary = WaterPalette.CLIMATES[climate].colors
		var all_keys := WaterPalette.BASE.keys().all(func(k: String) -> bool: return cols.has(k))
		# Lo que el clima no decide no queda con el color del día: se ajusta solo.
		var leaked := WaterPalette.BASE.keys().filter(
			func(k: String) -> bool: return not own.has(k) and cols[k] == WaterPalette.BASE[k]
		)
		var own_kept := own.keys().all(func(k: String) -> bool: return cols[k] == own[k])
		_check(all_keys and leaked.is_empty() and own_kept, "%s: todos los colores del agua, propios o sacados de la base %s" % [climate, leaked])
	var sunset_far: Color = WaterPalette.colors(WaterPalette.SUNSET).ocean_color
	_check(sunset_far.r > sunset_far.b + 0.2, "al atardecer el mar lejano es naranja (no celeste)")
	# Agua de río: su propia base, más oscura que el mar, y los climas la cambian igual.
	var lum := func(c: Color) -> float: return c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var darker := true
	var changes := true
	for climate in [WaterPalette.DAY] + WaterPalette.CLIMATES.keys():
		var sea := WaterPalette.colors(climate)
		var river := WaterPalette.colors(climate, WaterPalette.RIVER)
		darker = darker and sea.keys().all(func(k: String) -> bool: return river.has(k))
		darker = darker and lum.call(river.deep_color) < lum.call(sea.deep_color) and lum.call(river.shallow_color) < lum.call(sea.shallow_color)
		if climate != WaterPalette.DAY:
			changes = changes and river.deep_color != WaterPalette.RIVER_BASE.deep_color
	_check(darker, "el agua de río es más oscura que el mar con cualquier clima")
	_check(changes, "los climas también cambian el agua de río")
	# El agua que levanta la tabla no recibe luz: cada clima la oscurece.
	var dim := is_equal_approx(WaterPalette.values(WaterPalette.DAY).spray_light, 1.0)
	for climate in WaterPalette.CLIMATES:
		dim = dim and float(WaterPalette.values(climate).spray_light) < 1.0
		dim = dim and WaterPalette.colors(climate, WaterPalette.RIVER).spray_color != WaterPalette.RIVER_BASE.spray_color
	_check(dim, "el agua que levanta la tabla se oscurece con cada clima (mar y río)")
	var rm := TrackMap.from_dict({"id": "r", "path": [[0, 0], [100, 0], [50, 80]], "water": "rio"})
	_check(rm.water == WaterPalette.RIVER and TrackMap.from_dict(rm.to_dict()).water == WaterPalette.RIVER, "un mapa puede tener agua de río (y se guarda)")
	var bad := PackedStringArray()
	TrackMap.from_dict({"id": "x", "water": "lago"}, bad)
	_check(not bad.is_empty(), "un agua desconocida da error")
	_check(TrackMap.for_layout(TrackMap.index_of("tropical")).water == WaterPalette.SEA, "los mapas de siempre son de mar")


func _test_pieces() -> void:
	print("Piezas de mapa:")
	var errors := PackedStringArray()
	var g := MapPiece.create({"type": "geyser", "x": 5, "z": -3, "calm": 2.0}, errors)
	_check(errors.is_empty() and g is GeyserPiece, "una pieza se arma por el nombre de su archivo")
	_check(
		is_equal_approx(g.x, 5.0) and is_equal_approx(g.calm, 2.0) and is_equal_approx(g.warn, Geyser.WARN),
		"toma los valores del mapa y deja por defecto los que no dice"
	)
	_check(g.to_dict().type == "geyser" and is_equal_approx(g.to_dict().calm, 2.0), "y se puede volver a escribir")
	errors.clear()
	MapPiece.create({"type": "no_existe"}, errors)
	_check(errors.size() == 1, "avisa si la pieza no existe")
	errors.clear()
	MapPiece.create({"type": "geyser", "x": 1}, errors)
	_check(errors.size() == 1 and errors[0].contains("\"z\""), "avisa si falta un dato obligatorio (%s)" % ", ".join(errors))
	errors.clear()
	MapPiece.create({"type": "geyser", "x": 1, "z": 1, "fuerza": 3}, errors)
	_check(errors.size() == 1 and errors[0].contains("fuerza"), "avisa si un dato no existe (mal escrito)")
	errors.clear()
	var arch := MapPiece.create({"type": "rock_arch", "x": 0, "z": 0, "stone_color": "#ff8000"}, errors)
	_check(errors.is_empty() and arch.stone_color == Color8(255, 128, 0), "los colores se escriben como en la web (#rrggbb)")


func _test_bezier() -> void:
	print("Recorrido con manijas (Bézier):")
	var square := PackedVector2Array([Vector2(0, 0), Vector2(200, 0), Vector2(200, 200), Vector2(0, 200)])
	var auto := PathTrack.new(square, 20.0)
	var none := [null, null, null, null]
	var same := PathTrack.new(square, 20.0, none, none)
	_check(auto.points == same.points, "sin manijas, la curva es la de siempre (pasa suave por los puntos)")
	# Manijas en cero: esquinas (sin suavizado, los lados quedan rectos).
	var zero := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var corners := PathTrack.new(square, 20.0, zero, zero, 0)
	_check(absf(corners.length() - 800.0) < 1.0, "manijas en cero: lados rectos (%.0f m)" % corners.length())
	# Una manija larga hacia afuera en un lado: ese lado se curva (más largo).
	var outs := [Vector2(60, -80), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	var ins := [Vector2.ZERO, Vector2(-60, -80), Vector2.ZERO, Vector2.ZERO]
	var bent := PathTrack.new(square, 20.0, ins, outs, 0)
	var bulge := bent.position_at(TAU * 0.125)
	_check(bent.length() > 830.0 and bulge.z < -30.0, "girando las manijas, el tramo se curva (%.0f m)" % bent.length())


## Recta de la meta: la largada siempre en un tramo recto (40 m antes y 60
## después por defecto) que no se suaviza; los surfistas arrancan mirando
## hacia donde va la pista.
func _test_start_straight() -> void:
	print("Recta de la meta:")
	var control := PackedVector2Array([Vector2(200, 80), Vector2(120, 220), Vector2(-80, 200)])
	var start := {"x": 0.0, "z": 0.0, "angle": 30.0, "back": 40.0, "front": 60.0}
	var t := PathTrack.new(control, 20.0, [], [], 40, start)
	var p0 := t.position_at(0.0)
	_check(Vector2(p0.x, p0.z).length() < 0.5, "la meta está en la recta (y la vuelta empieza ahí)")
	var dir := Vector2(cos(deg_to_rad(30.0)), -sin(deg_to_rad(30.0)))
	var straight := true
	for m in range(-36, 57, 3):
		var tg := t.tangent_at(float(m) / t.length() * TAU)
		if absf(Vector2(tg.x, tg.z).angle_to(dir)) > deg_to_rad(0.5):
			straight = false
	_check(straight, "40 m antes y 60 m después la pista es recta (no la redondea el suavizado)")
	var h := t.heading_at(RaceManager.START_ANGLE)
	_check(Vector2(-sin(h), -cos(h)).dot(dir) > 0.999, "en la largada se mira hacia donde va la pista")
	var q := t.position_at(TAU * 0.5)
	_check(absf(t.lateral_of(q)) < 0.5 and t.length() > 600.0, "la recta empalma con el resto de la pista (%.0f m)" % t.length())
	# Curva leve: gira de punta a punta lo que se pidió.
	start["bend"] = 8.0
	var tb := PathTrack.new(control, 20.0, [], [], 40, start)
	var a0 := tb.tangent_at(-36.0 / tb.length() * TAU)
	var a1 := tb.tangent_at(56.0 / tb.length() * TAU)
	var turn := rad_to_deg(absf(Vector2(a0.x, a0.z).angle_to(Vector2(a1.x, a1.z))))
	_check(turn > 5.0 and turn < 9.0, "con curva leve, la recta gira apenas (%.1f grados)" % turn)
	# El archivo del mapa la guarda y la lee igual.
	var d := TrackMap.from_dict({"id": "x", "path": [[200, 80]], "start": start}).to_dict()
	_check(d.get("start", {}).get("bend") == 8.0, "el mapa guarda la recta de la meta")


## La fila de largada entra entre las corcheras: en una pista angosta (el
## Amazonas mide 24 m) se larga más juntos o en filas. Antes era siempre igual
## de ancha y los de las puntas largaban afuera.
func _test_start_grid() -> void:
	print("Fila de largada:")
	var inside := true
	var apart := true
	for half_width in [12.0, 14.0, 20.0, 30.0]:
		for n in range(1, 8):
			var slots: Array[Vector2] = []
			for i in n:
				var s := RaceManager.grid_slot(i, n, half_width, 1000.0)
				slots.append(Vector2(s.x / TAU * 1000.0, s.y))
				if absf(s.y) > half_width - RaceManager.GRID_EDGE + 0.01 or s.x > RaceManager.START_ANGLE + 0.0001:
					inside = false
			for a in n:
				for b in range(a + 1, n):
					if slots[a].distance_to(slots[b]) < RaceManager.GRID_MIN_SPACING - 0.01:
						apart = false
	_check(inside, "con cualquier cantidad de corredores, todos largan entre las corcheras y detrás de la meta")
	_check(apart, "y separados (al menos %.0f m)" % RaceManager.GRID_MIN_SPACING)
	var wide := RaceManager.grid_slot(0, 4, 20.0, 1000.0)
	_check(is_equal_approx(wide.x, RaceManager.START_ANGLE) and is_equal_approx(wide.y, -1.5 * RaceManager.GRID_SPACING),
		"en una pista ancha la fila es la de siempre")
	var rows := {}
	for i in 7:
		rows[RaceManager.grid_slot(i, 7, 12.0, 1000.0).x] = true
	_check(rows.size() == 2, "en una pista angosta, muchos corredores largan en dos filas")


## Tierra con agujeros (LandRegion): un anillo dibujado de un solo trazo (el
## borde de adentro, un salto afuera y el de afuera al revés) es tierra con un
## agujero; triangularlo no tapa el agujero.
func _test_land_region() -> void:
	print("Tierra que rodea agua:")
	var square := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	var plain := LandRegion.from_polygon(square)
	_check(plain.size() == 1 and plain[0].size() == 1 and plain[0][0] == square, "una figura simple queda tal cual")
	var crossed := LandRegion.from_polygon(BezierShape.parse(_ring_shape(Rect2(-50, -30, 100, 60), 20.0, true)).polygon(4.0))
	_check(crossed.size() == 1 and crossed[0].size() == 2, "un anillo cuyo salto se cruza también")
	var ring := BezierShape.parse(_ring_shape(Rect2(-50, -30, 100, 60), 20.0)).polygon(4.0)
	var regions := LandRegion.from_polygon(ring)
	_check(regions.size() == 1 and regions[0].size() == 2, "un anillo de un trazo es una zona con un agujero")
	if regions.size() != 1 or regions[0].size() != 2:
		return
	var region: Array[PackedVector2Array] = regions[0]
	_check(not LandRegion.has_point(region, Vector2(0, 0)) and LandRegion.has_point(region, Vector2(0, -40))
		and LandRegion.has_point(region, Vector2(60, 0)) and not LandRegion.has_point(region, Vector2(100, 0)),
		"el agujero es agua y el anillo es tierra")
	var land := 0.0
	for r in region:
		land += LandRegion.area(r)
	var tris := LandRegion.triangulate(region)
	var covered := 0.0
	var in_hole := false
	for i in range(0, tris.size(), 3):
		covered += absf((tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i])) * 0.5
		if Geometry2D.is_point_in_polygon((tris[i] + tris[i + 1] + tris[i + 2]) / 3.0, region[1]):
			in_hole = true
	_check(absf(covered - land) < 1.0 and not in_hole,
		"los triángulos cubren el anillo y no el agujero (%.0f de %.0f m²)" % [covered, land])
	var grown := LandRegion.offset(region, 3.0)
	_check(grown.size() == 1 and LandRegion.has_point(grown[0], Vector2(0, -28)) and not LandRegion.has_point(grown[0], Vector2(0, -26)),
		"agrandar el anillo achica el agujero")


## Un anillo de un solo trazo alrededor de `inner`, de `width` metros, como se
## dibuja en el editor: el borde de adentro, un salto afuera, el de afuera al
## revés y de vuelta por el mismo salto. `crossed`: el salto de ida y el de
## vuelta no coinciden y se cruzan apenas (como la orilla del Amazonas).
func _ring_shape(inner: Rect2, width: float, crossed: bool = false) -> Array:
	var a := inner.position
	var b := inner.end
	var shape: Array = [[a.x, a.y], [b.x, a.y], [b.x, b.y], [a.x, b.y]]
	if crossed:
		shape.append_array([[a.x - 0.1, a.y + 0.1], [a.x - width + 6.0, a.y - width], [a.x - width, a.y - width + 4.0]])
	else:
		shape.append_array([[a.x, a.y], [a.x - width, a.y - width]])
	shape.append_array([[a.x - width, b.y + width], [b.x + width, b.y + width], [b.x + width, a.y - width]])
	shape.append([a.x - width + 3.0, a.y - width] if crossed else [a.x - width, a.y - width])
	var out: Array = []
	for p in shape:
		out.append({"p": p, "in": [0, 0], "out": [0, 0]})
	return out


## Un círculo de radio r (como figura de una pieza, con esquinas).
func _circle_shape(r: float, n: int = 48) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * i / n
		out.append({"p": [cos(a) * r, sin(a) * r], "in": [0, 0], "out": [0, 0]})
	return out


## Tierra alrededor de un círculo de agua de radio r, de `width` m de ancho (un
## solo trazo: el círculo, un salto afuera y el borde de afuera al revés).
func _circle_ring_shape(r: float, width: float, n: int = 48) -> Array:
	var shape: Array = []
	for i in n + 1:
		var a := deg_to_rad(225.0) + TAU * i / n
		shape.append([cos(a) * r, sin(a) * r])
	var e := r + width
	shape.append_array([[-e, -e], [-e, e], [e, e], [e, -e], [-e, -e]])
	var out: Array = []
	for q in shape:
		out.append({"p": q, "in": [0, 0], "out": [0, 0]})
	return out


## El archipiélago con una cueva dibujada sobre la pista y una roca de paisaje.
func _test_cave() -> void:
	print("Cueva y roca dibujadas:")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_MAPS + "archipelago.json"))
	d.pieces = [
		{"type": "rock_formation", "shape": [[55, -125], [100, -140], [145, -95], [138, -50], [105, -52], [85, -85], [50, -92]],
			"ceiling": 9.0, "skylights": [[118, -88]]},
		{"type": "rock_formation", "shape": [[280, 0], [320, -10], [330, 30], [300, 50], [275, 35]], "opening": true},
	]
	var errors := PackedStringArray()
	var map := TrackMap.from_dict(d, errors)
	_check(errors.is_empty(), "la cueva se escribe como una pieza más (%s)" % ", ".join(errors))
	var m: Node = load("res://main.tscn").instantiate()
	var course := m.get_node("Course") as Course
	course.map = map
	root.add_child(m)
	var race := m.get_node("RaceManager") as RaceManager
	await process_frame
	await process_frame
	await process_frame
	var cave: RockFormationPiece = course.pieces[0]
	var rock: RockFormationPiece = course.pieces[1]
	_check(cave.is_cave() and not rock.is_cave(), "si tapa la pista es cueva; si no, roca de paisaje")
	_check(
		course.get_node_or_null("Cave/Rock") != null and course.get_node_or_null("RockFormation/Rock") != null,
		"las dos se arman (roca tallada)"
	)
	# Un punto de la pista adentro de la cueva.
	var inside := Vector3.ZERO
	for i in 400:
		var p := course.track.position_at(-PI + TAU * i / 400.0)
		if cave.covers(p.x, p.z) and BezierShape.distance_to_edge(cave._outline, Vector2(p.x, p.z)) > 15.0:
			inside = p
			break
	_check(inside != Vector3.ZERO, "la pista pasa por adentro de la cueva")
	_check(cave.darkness_at(inside + Vector3.UP * 2.0) > 0.6 and cave.darkness_at(Vector3(0, 2, 300)) == 0.0, "adentro está oscuro y afuera no")
	# Con el techo a 9 m no se sube más que el techo, aunque algo lo lance fuerte.
	race.skip_countdown()
	await process_frame
	var r: Rider = race.racers[0]
	var top := -100.0
	for i in int(1.5 * FPS):
		if i == 0:
			r.position = Vector3(inside.x, r.position.y, inside.z)
			r.geyser_launch(30.0)
		r.position.x = inside.x
		r.position.z = inside.z
		top = maxf(top, r.position.y)
		await process_frame
	_check(top > 2.0 and top < 9.0 - 2.0, "con techo bajo el salto no llega al techo (%.1f m)" % top)
	# Los ojos: al entrar se ve oscuro y después se acostumbran; al salir, fogonazo.
	var dark := 1.0 - cave.darkness
	_check(CaveEyes.seen_brightness(dark, 1.0) < 0.35, "al entrar a la cueva se ve casi negro")
	_check(CaveEyes.seen_brightness(dark, dark) > 0.7, "con los ojos acostumbrados se ve")
	_check(CaveEyes.seen_brightness(1.0, dark) > 2.0, "al salir hay un fogonazo de luz")
	_check(is_equal_approx(CaveEyes.seen_brightness(1.0, 1.0), 1.0), "y afuera todo vuelve a lo normal")
	m.queue_free()
	await process_frame
	GameSettings.track_layout = TrackMap.index_of("classic")


## El mapa de prueba La cueva (tests/maps): se entra a la cueva, se sale por
## detrás de la cascada.
func _test_cave_map() -> void:
	print("Mapa de prueba la cueva:")
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for level in [2, 1]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m := _main_on("cave")
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	race.catchup_enabled = false
	root.add_child(m)
	await process_frame
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var cave: RockFormationPiece = null
	var fall: WaterfallPiece = null
	for p in course.pieces:
		if p is RockFormationPiece and p.is_cave():
			cave = p
		if p is WaterfallPiece:
			fall = p
	_check(cave != null and course.get_node_or_null("Cave/Rock") != null, "hay una cueva sobre la pista")
	_check(fall != null and course.get_node_or_null("Waterfall/Curtain") != null, "hay una cascada")
	_check(_land_clear_of_track(course, 0.5), "las islas no pisan la pista")
	# La cascada cruza la pista en la salida de la cueva.
	var on_track := absf(course.track.lateral_of(Vector3(fall.x, 0, fall.z))) < 6.0
	var at_exit := false
	for i in 12:
		var q := Vector3(fall.x, 0, fall.z) - Vector3(fall._across.x, 0, fall._across.y) * float(i)
		if cave.covers(q.x, q.z):
			at_exit = true
	_check(on_track and at_exit, "la cascada está en la salida de la cueva, cruzando la pista")
	# Atravesarla moja la pantalla.
	race.skip_countdown()
	await process_frame
	var r: Rider = race.racers[0]
	var wet := [false]
	r.wave_punched.connect(func() -> void: wet[0] = true)
	var c := Vector2(fall.x, fall.z)
	for i in 6:
		var q := c + fall._across * (6.0 - 2.4 * i)
		r.position = Vector3(q.x, r.position.y, q.y)
		await process_frame
	_check(wet[0], "atravesar la cascada moja (como una ola que rompe)")
	m.queue_free()
	await process_frame
	GameSettings.track_layout = TrackMap.index_of("classic")


## Isla larga e irregular, al este del archipiélago, con la panza hacia la pista.
const ISLAND_SHAPE := [[200, -110], [232, -128], [256, -95], [246, -45], [264, 5], [252, 60], [216, 90], [194, 55], [212, 5], [194, -52]]


## De noche: cielo oscuro con estrellas y luna, luz tenue y las guirnaldas
## prendidas (con su halo de luz).
func _test_night() -> void:
	print("De noche:")
	var saved := GameSettings.time_of_day
	GameSettings.time_of_day = GameSettings.TimeOfDay.NIGHT
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_MAPS + "archipelago.json"))
	d.pieces = [
		{"type": "tropical_island", "shape": ISLAND_SHAPE, "crowd": 1},
		{"type": "island_split", "path": [[170, -20], [290, -20]], "width": 14},
		{"type": "light_string", "a": [225, -60], "b": [225, 10], "lines": 2, "style": "fria"},
	]
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = TrackMap.from_dict(d)
	root.add_child(m)
	await process_frame
	await process_frame
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sky := env.sky.sky_material as ShaderMaterial
	var sun := m.get_node("Sun") as DirectionalLight3D
	_check(float(sky.get_shader_parameter("stars")) > 0.5 and float(sky.get_shader_parameter("moon")) > 0.5
		and sun.light_energy < 0.6 and env.fog_light_color.v < 0.3, "cielo oscuro con estrellas y luna, luz tenue")
	var lights := m.find_child("LightString", true, false)
	var glow := lights.get_node_or_null("Glow") if lights else null
	_check(glow != null and float((glow as MultiMeshInstance3D).material_override.get_shader_parameter("strength")) > 0.3,
		"las guirnaldas están prendidas (con halo de luz)")
	# El agua que levanta la tabla es la de noche (no la blanca y celeste del día).
	var vis := m.get_tree().get_first_node_in_group("riders").get_node("Visual") as RiderVisual
	var fx := vis.water_colors()
	var day_spray: Color = WaterPalette.BASE.spray_color
	var day_foam: Color = WaterPalette.BASE.foam_color
	_check(not fx.is_empty() and (fx.spray as Color).v < day_spray.v * 0.8 and (fx.foam as Color).v < day_foam.v * 0.85,
		"de noche el agua que levanta la tabla es más oscura que de día, como el mar (%s)" % [fx])
	var sheet := vis._carve._sheet_material
	_check(sheet.get_shader_parameter("water") == fx.spray and vis._carve._drop_shape.colors[2] == Color(fx.spray, 1.0),
		"la pared y las gotas del giro usan esos colores")
	m.queue_free()
	await process_frame
	GameSettings.time_of_day = saved
	GameSettings.track_layout = TrackMap.index_of("classic")


## Aros de nitro puestos a mano en el mapa (pieza nitro_ring): salen justo
## donde dice el mapa, mirando hacia donde va la carrera (también en un camino
## alternativo) y con su diseño. Los que se reparten al azar (ring_count) se
## suman aparte y no cambian por tener aros puestos; las rocas los esquivan.
func _test_placed_rings() -> void:
	print("Aros de nitro puestos en el mapa:")
	var d := {
		"id": "test_rings", "name": "prueba", "order": 98, "laps": 1, "half_width": 16,
		"start": {"x": 0, "z": 0, "angle": 0},
		"path": [[250, -20], [320, -150], [250, -300], [0, -330], [-180, -250], [-200, -80]],
		"branches": [{"from": 1, "to": 3, "path": [[440, -300], [220, -460]]}],
		"ring_count": 0, "rock_count": 6, "pieces": [],
	}
	var track := TrackMap.from_dict(d.duplicate(true)).make_track() as PathTrack
	var b: PathTrack.Branch = track.branches[0]
	var spots := [track.position_at(1.2, 5.0), track.position_at(-2.0, -8.0), track.branch_position(b, b.length * 0.5, 3.0)]
	var looks := ["", "arco3", "delfines1"]
	for i in spots.size():
		var piece := {"type": "nitro_ring", "x": spots[i].x, "z": spots[i].z}
		if looks[i] != "":
			piece["look"] = looks[i]
		(d.pieces as Array).append(piece)
	var errors := PackedStringArray()
	var m := TrackMap.from_dict(d.duplicate(true), errors)
	_check(errors.is_empty(), "el mapa con aros puestos se lee sin errores %s" % str(errors))
	var again := TrackMap.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	_check(again.pieces.size() == 3 and again.pieces[1].get("look") == "arco3", "los aros se guardan y se vuelven a leer igual")
	var course := _course_for(m)
	await process_frame
	_check(course.rings.size() == 3, "sin aros al azar, solo los puestos (%d)" % course.rings.size())
	var placed_ok := true
	var facing_ok := true
	var looks_ok := true
	for i in mini(course.rings.size(), 3):
		var r := course.rings[i]
		placed_ok = placed_ok and Vector2(r.position.x - spots[i].x, r.position.z - spots[i].z).length() < 0.01
		var loc := course.track.locate_route(r.position)
		facing_ok = facing_ok and (-r.global_transform.basis.z).dot(course.track.tangent_on(int(loc.z), loc.x)) > 0.99
		# Elegido: ese, aunque no entre (no se corrige). Sin elegir: automático,
		# uno del reparto que entra ahí.
		if looks[i] != "":
			looks_ok = looks_ok and r.look_id == looks[i] and r.look != null
		else:
			looks_ok = looks_ok and r.look != null and RingLook.NAMES.has(r.look_id) \
				and absf(loc.y) + RingLook.HALF_WIDTH[r.look_id] <= course.half_width + CourseObstacles.SIDE_ROOM
	_check(placed_ok, "cada aro sale justo donde dice el mapa")
	_check(facing_ok, "y mira hacia donde va la carrera (también en el camino alternativo)")
	_check(looks_ok, "con el diseño elegido (o uno automático que entra ahí: %s)" % course.rings[0].look_id)
	# Agarrar un aro con arco y pausar enseguida: las gotas y los pétalos que
	# saltan se frenan con la pausa y se borran cuando terminan, después. (Los
	# borraba un temporizador que sigue andando en pausa: quedaban anotados ya
	# borrados, el arco usaba un nodo borrado en cada cuadro y en el navegador
	# se trababa todo el juego.)
	var arch_look := course.rings[1].look
	arch_look.collected()
	var bursts := arch_look._dispose.size()
	root.get_tree().paused = true
	for i in 150:
		await process_frame
	var kept := true
	for q in arch_look._awake.keys():
		kept = kept and is_instance_valid(q)
	_check(bursts >= 2 and kept and arch_look._dispose.size() == bursts,
		"en pausa, lo que salta al agarrar un aro con arco espera (no se borra a medias; %d)" % bursts)
	root.get_tree().paused = false
	for i in 150:
		await process_frame
	var valid := true
	for q in arch_look._awake.keys():
		valid = valid and is_instance_valid(q)
	_check(arch_look._dispose.is_empty() and valid, "al seguir, termina y se borra (sin quedar nada borrado anotado)")
	course.queue_free()
	# Con aros al azar: se suman, y los del azar y las rocas quedan donde estaban.
	var with_random: Dictionary = d.duplicate(true)
	with_random.ring_count = 5
	var only_random: Dictionary = with_random.duplicate(true)
	only_random.pieces = []
	var c1 := _course_for(TrackMap.from_dict(with_random))
	var c2 := _course_for(TrackMap.from_dict(only_random))
	await process_frame
	# (5 en la pista y algunos más en el camino alternativo, según su largo.)
	var same := c2.rings.size() > 5 and c1.rings.size() == c2.rings.size() + 3
	for i in mini(c2.rings.size(), maxi(c1.rings.size() - 3, 0)):
		same = same and c1.rings[i + 3].position.is_equal_approx(c2.rings[i].position) \
			and c1.rings[i + 3].look_id == c2.rings[i].look_id
	_check(same, "los del azar se suman (%d) y no cambian (lugar ni diseño) por tener aros puestos" % c1.rings.size())
	var apart := true
	for rock in c1.rocks:
		for r in c1.rings:
			apart = apart and Vector2(rock.position.x - r.position.x, rock.position.z - r.position.z).length() >= 10.0
	_check(apart and c1.rocks.size() == c2.rocks.size(), "las rocas no caen encima de ningún aro (%d rocas)" % c1.rocks.size())
	c1.queue_free()
	c2.queue_free()
	# El validador avisa si uno queda fuera de la pista; un diseño mal escrito es error.
	var outside := MapPiece.create({"type": "nitro_ring", "x": 600.0, "z": 600.0})
	var inside := MapPiece.create(d.pieces[0])
	_check(outside.check(track, 16.0) != "" and inside.check(track, 16.0) == "", "un aro fuera de la pista es un error del mapa")
	errors = PackedStringArray()
	MapPiece.create({"type": "nitro_ring", "x": 0.0, "z": 0.0, "look": "arco9"}, errors)
	_check(not errors.is_empty(), "un diseño que no existe es un error del mapa")
	# En el editor, cada diseño con un nombre que dice qué es (no "Arco 3").
	var named := true
	for id in RingLook.NAMES:
		named = named and RingLook.DESCRIPTIONS.has(id) and not str(RingLook.DESCRIPTIONS[id]).right(1).is_valid_int()
	var entry: Dictionary = MapPiece.create({"type": "nitro_ring", "x": 0.0, "z": 0.0}).editor_entry()
	var options: Array = entry.params[0][4]
	_check(named and options.size() == RingLook.NAMES.size() + 1 and str(options[3][1]).begins_with(RingLook.DESCRIPTIONS[options[3][0]]),
		"en el editor cada diseño tiene un nombre que dice qué es (%s)" % options[3][1])
	await process_frame


## Una pista suelta (sin carrera) con el mapa `m`.
func _course_for(m: TrackMap) -> Course:
	var course := Course.new()
	course.map = m
	course.time_of_day = GameSettings.TimeOfDay.DAY
	course.weather = GameSettings.Weather.SUNNY
	root.add_child(course)
	return course


## Los diseños de los círculos de nitro (delfines y arcos; acá en Tropical de
## día), todos, cada uno con su cartel; hacen lo mismo que el aro. Los arcos se
## chocan: por el centro se pasa, cualquier otra parte tira de la tabla y deja
## al surfista pasando el arco. A otra hora, también.
func _test_ring_looks() -> void:
	print("Diseños de los círculos (Tropical de día):")
	var saved := GameSettings.time_of_day
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var m: Node = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var ids := {}
	var labeled := true
	var arches_still := true
	var no_outline := true
	for ring in course.rings:
		if ring.look:
			ids[ring.look_id] = true
			labeled = labeled and ring.look.get_node_or_null("Label") != null
			if ring.look is RingArchLook:
				arches_still = arches_still and ring.look.top_level
			for mi in ring.look.find_children("*", "MeshInstance3D", true, false):
				var mesh := (mi as MeshInstance3D).mesh
				for k in mesh.get_surface_count() if mesh else 0:
					var mat := mesh.surface_get_material(k)
					if mat and mat.next_pass:
						no_outline = false
	var own := RingLook.ids_for(course)
	var none_ice := true
	for id: String in ids:
		none_ice = none_ice and not RingLook.design_is_ice(id)
	_check(ids.size() == own.size() and none_ice and course.rings.size() >= ids.size(),
		"están todos los diseños de su ambiente (%d de %d, ninguno de hielo) en los %d círculos" % [ids.size(), own.size(), course.rings.size()])
	_check(not ids.has("rulo1"), "sin los mini rulos (descartados)")
	_check(labeled, "cada uno con su cartel")
	_check(arches_still, "los arcos quedan quietos (no suben y bajan con el agua)")
	_check(no_outline, "sin contorno (el contorno es solo para los personajes)")
	var rock := Rock.new()
	_check(rock._build_mesh().surface_get_material(0).next_pass == null, "las rocas que tiran, tampoco")
	rock.free()
	var rider := m.get_tree().get_first_node_in_group("riders") as Rider
	var water := m.get_node("Water") as Water
	# Hace lo mismo que el aro: nitro y motivación.
	var ring := course.rings[0]
	rider.position = Vector3(ring.position.x, ring.position.y - 0.9, ring.position.z)
	var before := rider.nitro
	_check(ring.try_collect(rider, 1000.0) and rider.nitro > before and rider.motivation_timer > 0.0,
		"pasar por adentro carga nitro y da motivación (%s)" % ring.look_id)
	# Los delfines: el centro, más grande que el del aro.
	for r in course.rings:
		if r.look is RingDolphinLook:
			_check(r.catch_radius() > r.radius * 1.2 and not r.is_hitting(rider),
				"los delfines tienen el centro más grande (%.1f m) y no se chocan" % r.catch_radius())
			break
	# Los arcos: el centro no se choca y es más grande que una pata; una pata sí.
	var center_ok := true
	var leg_hits := true
	var sizes := PackedStringArray()
	for r in course.rings:
		var look := r.look as RingArchLook
		if look == null:
			continue
		var ground := look.global_position.y
		rider.position = Vector3(r.position.x, ground, r.position.z)
		center_ok = center_ok and not r.is_hitting(rider) and r.catch_radius() >= 1.5
		var at := look.to_global(_arch_leg(look))
		rider.position = Vector3(at.x, ground, at.z)
		leg_hits = leg_hits and r.is_hitting(rider)
		sizes.append("%s %.1f" % [r.look_id, r.catch_radius()])
	_check(center_ok, "por el centro de los arcos se pasa sin chocar (centro: %s)" % ", ".join(sizes))
	_check(leg_hits, "las patas de los arcos se chocan")
	var roofs := PackedStringArray()
	var high := true
	for r in course.rings:
		if r.look is RingArchLook:
			high = high and r.look.catch_top >= 6.0
			roofs.append("%s %.1f" % [r.look_id, r.look.catch_top])
	_check(high, "los arcos tienen el techo alto: 6 m o más (%s)" % ", ".join(roofs))
	# Adentro de un arco ninguna ola grande levanta (ni nace una nueva).
	var some_arch: NitroRing = null
	for r in course.rings:
		if r.look is RingArchLook:
			some_arch = r
			break
	var at_arch := Vector2(some_arch.position.x, some_arch.position.z)
	var zone: Vector4 = course.calm_zones()[0]
	var swell := Swell.new()
	swell.center = at_arch
	swell.direction = Vector2(1.0, 0.0)
	swell.speed = 0.0
	swell.max_amplitude = 3.0
	swell.width = 5.0
	swell.half_length = zone.w + 20.0
	swell.lifetime = 100.0
	swell.grow_time = 0.01
	swell.update(0.05)
	water.add_swell(swell)
	var along := at_arch + Vector2(0.0, zone.w + 6.0)
	_check(water.land_fade(at_arch) < 0.01 and water.swell_height_at(at_arch.x, at_arch.y) < 0.05
		and water.swell_height_at(along.x, along.y) > 1.0,
		"adentro de un arco la ola grande no levanta (%.2f m; más allá, %.1f m) y ahí no nacen olas" % [
			water.swell_height_at(at_arch.x, at_arch.y), water.swell_height_at(along.x, along.y)])
	water.swells.erase(swell)
	water.clear_swells()
	# Chocar una pata de verdad: tira de la tabla y lo deja pasando el arco (el
	# arco más al medio de la pista: la pata no queda afuera de las boyas).
	var arch: NitroRing = null
	for r in course.rings:
		if r.look is RingArchLook and (arch == null
				or absf(course.track.lateral_of(r.position)) < absf(course.track.lateral_of(arch.position))):
			arch = r
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	var leg_at := arch.look.to_global(_arch_leg(arch.look))
	rider.position = Vector3(leg_at.x, water.height_at(leg_at.x, leg_at.z), leg_at.z)
	rider.vertical_speed = 0.0
	for i in 3:
		await m.get_tree().physics_frame
	var fwd := -arch.global_transform.basis.z
	var past := Vector2(rider.position.x - arch.position.x, rider.position.z - arch.position.z).dot(Vector2(fwd.x, fwd.z).normalized())
	_check(rider.is_fallen() and past > arch.solid_half_depth(),
		"chocar el arco (%s) tira de la tabla y lo deja pasando el arco (%.1f m)" % [arch.look_id, past])
	m.queue_free()
	await process_frame
	GameSettings.time_of_day = GameSettings.TimeOfDay.SUNSET
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	course = m.get_node("Course") as Course
	var designed := not course.rings.is_empty()
	for r in course.rings:
		designed = designed and r.look != null
	_check(designed, "al atardecer, también los diseños (no el aro celeste)")
	m.queue_free()
	await process_frame
	GameSettings.time_of_day = saved
	GameSettings.track_layout = TrackMap.index_of("classic")


## Todos los mapas usan los diseños (no el aro celeste), y cada uno entra donde
## está: a lo ancho, sin meterse en la orilla; bajo un techo (la cueva, el
## techo de selva), de alto. Y las medidas de cada diseño (RingLook.HALF_WIDTH
## y HEIGHT, con las que se acomoda) no se quedan cortas.
## Pasar por adentro, en todos los diseños: cruzar por cualquier lugar del hueco
## por donde se pasa sin chocar da la velocidad. Se mide aparte de cómo lo hace
## el juego: en los arcos, el lugar tiene algo que se choca a la izquierda, a la
## derecha y arriba (está adentro) y cruzarlo no choca nada; en los animales que saltan (delfines y pingüinos),
## todo lo que queda debajo del salto. Al costado del diseño o por arriba, no.
func _test_ring_openings() -> void:
	print("Pasar por adentro de los arcos y los delfines:")
	for id in RingLook.NAMES:
		var ring := NitroRing.new()
		ring.look_id = id
		ring.position = Vector3(5000.0, 0.0, 5000.0)
		root.add_child(ring)
		await process_frame
		var look := ring.look
		var k := look.look_scale
		var inside := 0
		var missed := PackedStringArray()
		var wmax := maxf(look.solid_half_width, RingLook.HALF_WIDTH[id]) + 1.0
		var x := -wmax
		while x <= wmax + 0.001:
			for y in [0.0, 1.0, 2.5, 4.0, 5.5, 7.0]:
				# Cruzarlo (de 3 m antes a 3 m después, en pasos de 0.5 m) sin chocar.
				var hits := false
				var z := 3.0
				while z >= -3.0 and not hits:
					hits = look.is_hitting_at(look.to_global(Vector3(x, y, z) / k))
					z -= 0.5
				if hits or not _ring_enclosed(look, Vector3(x, y, 0.0) / k):
					continue
				inside += 1
				if not ring.passes_through(look.to_global(Vector3(x, y, 0.2) / k), look.to_global(Vector3(x, y, -0.2) / k)) \
						or not ring.passes_through(look.to_global(Vector3(x, y, -0.2) / k), look.to_global(Vector3(x, y, 0.2) / k)):
					missed.append("%.1f, %.1f" % [x, y])
			x += 0.5
		var beside := look.solid_half_width + 1.0 if look.is_solid() else look.open_half_width + 1.0
		var outside := false
		for at in [Vector3(beside, 0.0, 0.0), Vector3(-beside, 0.0, 0.0), Vector3(0.0, RingLook.HEIGHT[id] + 1.0, 0.0)]:
			outside = outside or ring.passes_through(look.to_global((at + Vector3(0, 0, 0.2)) / k), look.to_global((at - Vector3(0, 0, 0.2)) / k))
		_check(inside > 20 and missed.is_empty() and not outside,
			"%s: por cualquier lugar del hueco por donde se pasa sin chocar, da la velocidad (%d lugares; no daban: %s), al costado y por arriba no" % [
				id, inside, ", ".join(missed.slice(0, 4))])
		if look is RingJumpLook:
			_check(look.open_half_width >= 4.0, "%s: debajo de todo el salto (%.1f m a cada lado; antes, el centro de 2.6)" % [id, look.open_half_width])
		ring.queue_free()
	await process_frame


## Adentro del diseño (sin cómo lo mide el juego): en un arco, algo que se choca
## a la izquierda, a la derecha y arriba de un cuerpo con los pies en `c`
## (coordenadas propias); en los animales que saltan, debajo de todos los saltos.
static func _ring_enclosed(look: RingLook, c: Vector3) -> bool:
	if look is RingJumpLook:
		var span := INF
		for j in (look as RingJumpLook)._jumps:
			span = minf(span, minf(absf(j.from.x), absf(j.to.x)))
		return absf(c.x) * look.look_scale <= span - RingLook.BODY_RADIUS and c.y * look.look_scale + RingLook.BODY_MID <= look.catch_top
	var left := false
	var right := false
	var up := false
	var d := 0.0
	while d < 14.0 and not (left and right and up):
		d += 0.2
		left = left or look._body_hits(c + Vector3(-d, 0.0, 0.0))
		right = right or look._body_hits(c + Vector3(d, 0.0, 0.0))
		up = up or look._body_hits(c + Vector3(0.0, d, 0.0))
	return left and right and up


## Los arcos, jugando: pasar por el borde del hueco de las palmeras (más allá
## del centro de antes, que no pasaba de 3 m) da nitro y motivación; saltando
## por adentro, el techo choca más chico que lo que se ve; y cayendo arriba de
## un arco no se cae: rebota hacia adelante con motivación.
func _test_arch_play() -> void:
	print("Los arcos, jugando:")
	var saved_layout := GameSettings.track_layout
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var m: Node = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	course.bounds_enabled = false
	var water := m.get_node("Water") as Water
	var race := m.get_node("RaceManager") as RaceManager
	(m.get_node("WaveManager") as WaveManager).enabled = false
	water.clear_swells()
	race.skip_countdown()
	var rider: Rider = race.racers[0]
	for r in race.racers:
		if r != rider:
			r.process_mode = Node.PROCESS_MODE_DISABLED
			r.position += Vector3(0.0, 0.0, 3000.0)
	var palm: NitroRing = null
	var rock: NitroRing = null
	for r in course.rings:
		if r.look_id == "arco3" and palm == null:
			palm = r
		if r.look_id == "arco1" and rock == null:
			rock = r
	_check(palm != null and rock != null, "en el mapa están las palmeras y la roca")
	if palm == null or rock == null:
		m.queue_free()
		await process_frame
		return
	await _wait(0.3)
	# 1. Por el borde de las palmeras: entre los 3 m del centro de antes y la pata.
	var look := palm.look
	var edge := 0.0
	while not look.is_hitting_at(look.to_global(Vector3(edge + 0.05, 0.0, 0.0) / look.look_scale)) and edge < 8.0:
		edge += 0.05
	var lane := (3.0 + edge) * 0.5
	rider.process_mode = Node.PROCESS_MODE_DISABLED
	rider.nitro = 0.0
	rider.motivation_timer = 0.0
	var fwd := -look.global_transform.basis.z.normalized()
	var z := 6.0
	while z > -6.0:
		var p := look.to_global(Vector3(lane, 0.0, z) / look.look_scale)
		rider.position = Vector3(p.x, water.height_at(p.x, p.z), p.z)
		await m.get_tree().physics_frame
		z -= 0.4
	_check(edge > 3.2 and rider.nitro > 0.0 and rider.motivation_timer > 0.0 and not rider.is_fallen(),
		"pasando por el borde de las palmeras (a %.1f m del medio; la pata, a %.1f) da nitro y motivación" % [lane, edge])
	await _wait(2.2)
	# 2. El techo por dentro: se choca recién medio metro más arriba que lo que se ve.
	var rl := rock.look
	var roof_now := _first_roof_hit(rl, RingLook.ROOF_GIVE)
	var roof_drawn := _first_roof_hit(rl, 0.0)
	var side_now := _first_side_hit(rl, RingLook.ROOF_GIVE)
	var side_drawn := _first_side_hit(rl, 0.0)
	_check(roof_now - roof_drawn >= 0.4 and absf(side_now - side_drawn) < 0.06,
		"saltando por adentro, el techo choca %.2f m más arriba que lo que se ve; las patas, igual (%.2f m)" % [
			roof_now - roof_drawn, side_now - side_drawn])
	# 3. Cayendo arriba de la roca: rebota hacia adelante y arriba, con motivación.
	var top := 0.0
	while rl.is_hitting_at(rl.global_position + Vector3.UP * top) or top < rl.catch_top:
		top += 0.1
	var bounces := []
	rider.arch_bounced.connect(func() -> void: bounces.append(true))
	rider.process_mode = Node.PROCESS_MODE_INHERIT
	rider.motivation_timer = 0.0
	var rfwd := -rl.global_transform.basis.z.normalized()
	var start := rl.global_position + Vector3.UP * (top + 0.8) - rfwd * 0.3
	rider.position = start
	rider.heading = atan2(-rfwd.x, -rfwd.z)
	rider.speed = 6.0
	rider.vertical_speed = -7.0
	rider.grounded = false
	rider.state_machine.transition_to(&"airborne")
	var fell := false
	var went_up := false
	var motivated := false
	for i in int(2.5 * 60):
		await m.get_tree().physics_frame
		fell = fell or rider.is_fallen()
		went_up = went_up or (not bounces.is_empty() and rider.vertical_speed > 0.0)
		motivated = motivated or (not bounces.is_empty() and rider.motivation_timer > 0.0)
	var flat_rfwd := Vector2(rfwd.x, rfwd.z).normalized()
	var past := Vector2(rider.position.x - rock.position.x, rider.position.z - rock.position.z).dot(flat_rfwd)
	var bounced := not bounces.is_empty()
	_check(bounced and went_up and not fell and motivated and past > rock.solid_half_depth(),
		"cayendo arriba del arco (%s) no se cae: rebota hacia adelante y arriba, con motivación (quedó %.1f m pasándolo; rebotó %s, subió %s, se cayó %s)" % [
			rock.look_id, past, bounced, went_up, fell])
	m.queue_free()
	await process_frame
	GameSettings.track_layout = saved_layout


## Una ola de carrera que llega a un arco se parte: la parte que choca se
## deshace (con espuma que salpica contra el arco, una vez) y del otro lado
## quedan dos olas, una a cada costado, que siguen sin volver a juntarse. Una
## ola que nace con el arco ya atrás no se parte.
func _test_waves_split() -> void:
	print("Las olas que llegan a un arco se parten en dos:")
	var saved_layout := GameSettings.track_layout
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var m: Node = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var water := m.get_node("Water") as Water
	(m.get_node("WaveManager") as WaveManager).enabled = false
	water.clear_swells()
	var arch: NitroRing = null
	for r in course.rings:
		if r.look is RingArchLook and r.look_id == "arco1":
			arch = r
	var index := course._breaker_rings.find(arch)
	_check(arch != null and index >= 0 and water.breakers.size() == course._breaker_rings.size(),
		"los arcos parten las olas (%d arcos)" % water.breakers.size())
	if index < 0:
		m.queue_free()
		await process_frame
		return
	var splashes := []
	water.swell_broke.connect(func(i: int, _s: Swell) -> void: splashes.append(i))
	var at := Vector2(arch.position.x, arch.position.z)
	var f := -arch.look.global_transform.basis.z
	var dir := Vector2(f.x, f.z).normalized()
	var wave := _split_swell(at - dir * 30.0, dir)
	water.add_swell(wave)
	# Del otro lado: nace con el arco atrás.
	var after := _split_swell(at + dir * 25.0, dir)
	water.add_swell(after)
	# Hasta que la cresta pasó el arco 10 m.
	await _wait(40.0 / wave.speed)
	var half := arch.solid_half_width()
	var w0 := wave.local_coords(at).y
	var crest := func(w: float) -> float:
		return wave.amplitude * wave._cross(w)
	var mid: float = crest.call(w0)
	var left: float = crest.call(w0 - half - Swell.GAP_EDGE)
	var right: float = crest.call(w0 + half + Swell.GAP_EDGE)
	var past := wave.local_coords(at).x
	_check(wave.has_hit(index) and past < -8.0 and mid < 0.05 and left > 2.5 and right > 2.5,
		"pasando el arco, en el medio no queda ola (%.2f m) y quedan dos, una a cada costado (%.1f y %.1f m)" % [mid, left, right])
	var h_mid := water.swell_height_at(at.x + dir.x * -past, at.y + dir.y * -past)
	_check(h_mid < 0.05, "y eso es lo que se siente en el agua (%.2f m detrás del arco)" % h_mid)
	_check(splashes.count(index) == 1, "la ola salpica contra el arco, una vez (%d)" % splashes.count(index))
	_check(not after.has_hit(index) and after.gaps.y == Swell.NO_GAP, "una ola que nace con el arco atrás no se parte")
	await _wait(3.0)
	_check(wave.amplitude * wave._cross(w0) < 0.05 and wave.gaps.y >= half - Water.BREAK_INSIDE - 0.01,
		"las dos olas siguen separadas (no se vuelven a juntar)")
	# El salto: con la misma subida, en la parte entera de la ola sale igual
	# que siempre; donde le queda un cuarto de su altura, a la mitad de
	# velocidad (un cuarto de alto).
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	var rider: Rider = race.racers[0]
	rider.process_mode = Node.PROCESS_MODE_DISABLED
	var perp := Vector2(-wave.direction.y, wave.direction.x)
	var gap_now := wave.gaps.y
	var t := 0.3263
	var launches := []
	for w in [w0 + gap_now + Swell.GAP_EDGE + 2.0, w0 + gap_now + Swell.GAP_EDGE * t]:
		var p: Vector2 = wave.center + perp * w
		rider.turbo_active = false
		rider.position = Vector3(p.x, water.height_at(p.x, p.y), p.y)
		rider.vertical_speed = 10.0
		rider.grounded = true
		var launched := rider.stick_to_water(1.0 / 60.0)
		launches.append([launched, rider.vertical_speed, water.swell_fullness_at(p.x, p.y)])
	var base := (10.0 - rider.stats.gravity / 60.0) * rider.stats.wave_launch_boost * rider.jump_mult()
	_check(launches[0][0] and absf(launches[0][1] - base) < 0.01 and absf(launches[0][2] - 1.0) < 0.001,
		"en la parte entera de la ola el salto es el de siempre (%.2f m/s; entera: %.2f)" % [launches[0][1], launches[0][2]])
	_check(launches[1][0] and absf(launches[1][2] - 0.25) < 0.03 and absf(launches[1][1] - base * 0.5) < 0.3,
		"donde a la ola le queda un cuarto (%.2f), sale a la mitad de velocidad: un cuarto de alto (%.2f de %.2f m/s)" % [
			launches[1][2], launches[1][1], base])
	# Cerca de un arco (donde la ola se apaga) y mientras se va, también.
	var zone: Vector4 = course.calm_zones()[0]
	var near := Vector2(zone.x, zone.y) + Vector2(zone.z + (zone.w - zone.z) * 0.4, 0.0)
	var calm := _split_swell(near, Vector2(0.0, 1.0))
	calm.splits = false
	calm.update(1.0)
	water.add_swell(calm)
	var fade := water.land_fade(near)
	var calm_full := water.swell_fullness_at(near.x, near.y)
	calm.leave_within(1.0)
	calm.update(0.5)
	var leaving_full := water.swell_fullness_at(near.x, near.y)
	_check(fade < 0.8 and absf(calm_full - fade) < 0.02 and leaving_full < calm_full * 0.8,
		"cerca de un arco la ola cuenta como achicada (%.2f, como se apaga: %.2f), y yéndose, más (%.2f)" % [calm_full, fade, leaving_full])
	m.queue_free()
	await process_frame
	GameSettings.track_layout = saved_layout


## Una ola de carrera (que se parte con los arcos) en `center`, hacia `dir`.
static func _split_swell(center: Vector2, dir: Vector2) -> Swell:
	var s := Swell.new()
	s.splits = true
	s.shrinks = true
	s.center = center
	s.direction = dir
	s.speed = 5.0
	s.max_amplitude = 3.0
	s.width = 5.5
	s.half_length = 30.0
	s.lifetime = 100.0
	s.grow_time = 0.01
	return s


## Altura de los pies (m sobre el agua) a la que el cuerpo, en el medio del
## arco, choca el techo (con `give` m de perdón desde abajo).
static func _first_roof_hit(look: RingLook, give: float) -> float:
	var y := 0.0
	while y < 20.0 and not look._body_hits(Vector3(0.0, y, 0.0) / look.look_scale, give):
		y += 0.02
	return y


## Hasta dónde (m del medio) se puede ir hacia un costado a la altura del agua
## sin chocar la pata (con `give` m de perdón desde abajo).
static func _first_side_hit(look: RingLook, give: float) -> float:
	var x := 0.0
	while x < 15.0 and not look._body_hits(Vector3(x, 0.3, 0.0) / look.look_scale, give):
		x += 0.02
	return x


func _test_ring_designs_fit() -> void:
	print("Diseños de los círculos en todos los mapas:")
	var saved := GameSettings.time_of_day
	GameSettings.time_of_day = GameSettings.TimeOfDay.NIGHT
	var bad := PackedStringArray()
	var all_designed := true
	for map in TrackMap.all():
		var m: Node = load("res://main.tscn").instantiate()
		(m.get_node("Course") as Course).map = map
		root.add_child(m)
		await process_frame
		var course := m.get_node("Course") as Course
		for r in course.rings:
			if r.look == null:
				all_designed = false
				continue
			var lat := absf(course.track.lateral_of(r.position))
			if lat + RingLook.HALF_WIDTH[r.look_id] > course.half_width + CourseObstacles.SIDE_ROOM + 0.05:
				bad.append("%s: %s se mete en la orilla" % [map.id, r.look_id])
			var roof := CourseObstacles._roof_at(course, r.position, lat, RingLook.HALF_WIDTH[r.look_id])
			if RingLook.HEIGHT[r.look_id] + CourseObstacles.ROOF_ROOM > roof + 0.01:
				bad.append("%s: %s no entra bajo el techo (%.1f m)" % [map.id, r.look_id, roof])
		m.queue_free()
		await process_frame
	GameSettings.time_of_day = saved
	GameSettings.track_layout = TrackMap.index_of("classic")
	_check(all_designed, "todos los mapas, de noche también, con los diseños nuevos (no el aro celeste)")
	_check(bad.is_empty(), "cada diseño entra donde está: no se mete en la orilla ni atraviesa un techo %s" % [bad])
	# Las medidas de cada diseño (los delfines, en varios momentos del salto).
	var short := PackedStringArray()
	for id in RingLook.NAMES:
		var ring := NitroRing.new()
		ring.look_id = id
		root.add_child(ring)
		await process_frame
		var base := ring.look.global_position
		var wide := 0.0
		var tall := 0.0
		for f in 60:
			ring.look._time += 0.06
			ring.look.animate(0.06)
			for mi in ring.look.find_children("*", "MeshInstance3D", true, false):
				var mesh_i := mi as MeshInstance3D
				if not mesh_i.visible or mesh_i.mesh == null:
					continue
				var box: AABB = mesh_i.global_transform * mesh_i.get_aabb()
				wide = maxf(wide, maxf(absf(box.position.x - base.x), absf(box.end.x - base.x)))
				tall = maxf(tall, box.end.y - base.y)
		if wide > RingLook.HALF_WIDTH[id] or tall > RingLook.HEIGHT[id] or ring.solid_half_width() > RingLook.HALF_WIDTH[id]:
			short.append("%s (%.1f x %.1f m)" % [id, wide, tall])
		ring.free()
	_check(short.is_empty(), "las medidas de cada diseño alcanzan %s" % [short])


## Una pata del arco (coordenadas propias): lo primero que se choca al nivel
## del agua, yendo del centro hacia los costados.
static func _arch_leg(look: RingLook) -> Vector3:
	var x := 0.0
	while x < 15.0:
		for side in [1.0, -1.0]:
			var p := Vector3(side * x, 0.3, 0.0)
			if look._inside(p, 0.0):
				return p
		x += 0.1
	return Vector3.ZERO


## Una isla tropical dibujada: arena, selva y palmeras (todo en pocas
## MultiMesh) y se choca como una isla.
func _test_tropical_island() -> void:
	print("Isla tropical dibujada:")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_MAPS + "archipelago.json"))
	d.pieces = [
		{"type": "tropical_island", "shape": ISLAND_SHAPE, "crowd": 1},
		{"type": "island_split", "path": [[170, -20], [290, -20]], "width": 14},
		{"type": "light_string", "a": [225, -60], "b": [225, 10], "lines": 4, "style": "navidad"},
	]
	var m: Node = load("res://main.tscn").instantiate()
	var course := m.get_node("Course") as Course
	course.map = TrackMap.from_dict(d)
	root.add_child(m)
	var race := m.get_node("RaceManager") as RaceManager
	await process_frame
	await process_frame
	var isl := course.get_node_or_null("TropicalIsland")
	_check(isl != null and isl.get_node_or_null("Sand") != null and isl.get_node_or_null("Grass") != null, "tiene arena y pasto")
	var palms := 0
	var in_sand := 0
	for p in course.pieces:
		if p is TropicalIslandPiece:
			var piece := p as TropicalIslandPiece
			palms += piece.palm_count()
			# Ninguna palmera en medio de la playa (solo en el pasto o pegadas a él).
			for node in course.find_children("*Palms*", "MultiMeshInstance3D", true, false):
				var mm := (node as MultiMeshInstance3D).multimesh
				for k in mm.instance_count:
					var o := mm.get_instance_transform(k).origin
					var q := Vector2(o.x, o.z)
					if Geometry2D.is_point_in_polygon(q, piece._outline) and not piece._near_grass(q, TropicalIslandPiece.PALM_SAND_REACH + 0.5):
						in_sand += 1
	_check(in_sand == 0, "ninguna palmera en medio de la playa (%d)" % in_sand)
	var draws := 0
	for c in isl.get_children():
		if (c is MultiMeshInstance3D or c is MeshInstance3D) and not String(c.name).begins_with("Crowd_"):
			draws += 1
	_check(palms > 50 and draws <= 20, "palmeras en pocas mallas (%d palmeras, %d mallas)" % [palms, draws])
	_check(
		(isl.get_node("Ferns0") as MultiMeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"los helechos no hacen sombra"
	)
	# El corte parte la isla en dos islas, con mar en el medio (sin palmeras).
	var parts: Array[TropicalIslandPiece] = []
	for p in course.pieces:
		if p is TropicalIslandPiece:
			parts.append(p)
	_check(parts.size() == 2 and course.get_node_or_null("TropicalIsland2") != null,
		"el corte divide la isla en dos islas (%d)" % parts.size())
	var in_channel := 0
	for node in course.get_children():
		if not String(node.name).begins_with("TropicalIsland"):
			continue
		for c in node.get_children():
			if c is MultiMeshInstance3D and String(c.name).contains("Palms"):
				var mm: MultiMesh = c.multimesh
				for k in mm.instance_count:
					var o := mm.get_instance_transform(k).origin
					if absf(o.z + 20.0) < 7.0 and o.x > 180.0 and o.x < 280.0:
						in_channel += 1
	_check(in_channel == 0, "no hay palmeras en el mar del corte")
	# Público: en la orilla (no en el medio de la isla), sin chocarse, en pocas mallas.
	var spots := 0
	var far_from_shore := 0
	var crowd_meshes := 0
	for node in course.get_children():
		if String(node.name).begins_with("TropicalIsland"):
			for c in node.get_children():
				if c is MultiMeshInstance3D and String(c.name).begins_with("Crowd_"):
					crowd_meshes += 1
	for p in parts:
		for spot in p._crowd_spots:
			spots += 1
			if BezierShape.distance_to_edge(p._outline, spot) > TropicalIslandPiece.CROWD_DEPTH + 1.0:
				far_from_shore += 1
	# Las olas grandes no pasan por encima de las islas tropicales: se apagan
	# sobre la isla y cerca de la orilla.
	var water := m.get_node("Water") as Water
	var on_isle := water._island_fade(Vector2(225, -60))
	var shore := water._island_fade(Vector2(255, -60))
	var open_sea := water._island_fade(Vector2(320, -20))
	_check(on_isle < 0.01 and shore < 0.3 and open_sea > 0.99,
		"las olas grandes se apagan sobre las islas tropicales (isla %.2f, orilla %.2f, mar %.2f)" % [on_isle, shore, open_sea])
	# Guirnalda entre las dos mitades: cada cable sale atado a una palmera de
	# una isla y llega a una palmera de la otra, sin cruzarse.
	var ls: LightStringPiece = null
	for p in course.pieces:
		if p is LightStringPiece:
			ls = p
	var tied := 0
	for cab in ls.cables if ls else []:
		var ok_a := false
		var ok_b := false
		for t in ls.island_a.palm_ties:
			ok_a = ok_a or (t[0] as Vector3).distance_to(cab[0]) < 1.5
		for t in ls.island_b.palm_ties:
			ok_b = ok_b or (t[0] as Vector3).distance_to(cab[1]) < 1.5
		if ok_a and ok_b and (cab[0] as Vector3).y > 4.0 and (cab[1] as Vector3).y > 4.0:
			tied += 1
	var side := Vector2(1, 0)
	var ordered := true
	if ls:
		for k in range(1, ls.cables.size()):
			var prev: Array = ls.cables[k - 1]
			var cur: Array = ls.cables[k]
			if (cur[0].x - prev[0].x) * (cur[1].x - prev[1].x) < -0.01:
				ordered = false
	_check(ls != null and ls.island_a != ls.island_b and ls.cables.size() == 4 and tied == 4 and ordered
		and course.get_node_or_null("LightString") != null,
		"guirnalda: 4 cables atados de palmera a palmera entre las dos islas, sin cruzarse (%d atados)" % tied)
	# Puntos de fiesta: uno por isla como mucho; la gente se entera de dónde
	# están los surfistas (para entusiasmarse cuando pasan cerca).
	var director := course.get_node_or_null("CrowdDirector") as CrowdDirector
	var parties := 0
	for p in parts:
		parties += p.party_spots.size()
	await process_frame
	var mats := BeachCrowd.materials()
	_check(director != null and director.spot_count() >= parties and parties <= parts.size()
		and not mats.is_empty() and int(mats[0].get_shader_parameter("rider_count")) >= 1,
		"puntos de fiesta (%d) y la gente sabe dónde están los surfistas" % parties)
	_check(spots > 4 and far_from_shore == 0 and crowd_meshes <= 2 * (BeachCrowd.STANDING + BeachCrowd.SITTING + 5),
		"público en la orilla que da a la pista (%d cosas, %d lejos del agua, %d mallas)" % [spots, far_from_shore, crowd_meshes])
	# Nada del público encima de una piedra, y la gente parada no se toca (con
	# las manos arriba no le pega en la cabeza al de al lado).
	var on_stone := 0
	var too_close := 0
	var stand_room: float = TropicalIslandPiece.CROWD_ROOM["stand"]
	for p in parts:
		for k in p._crowd_spots.size():
			var q: Vector2 = p._crowd_spots[k]
			for stone in p._stones:
				if (stone[0] as Vector2).distance_to(q) < float(stone[1]) + p._crowd_room[k]:
					on_stone += 1
			for j in range(k + 1, p._crowd_spots.size()):
				if p._crowd_room[k] == stand_room and p._crowd_room[j] == stand_room \
						and q.distance_to(p._crowd_spots[j]) < 2.0 * stand_room - 0.01:
					too_close += 1
	_check(on_stone == 0 and too_close == 0,
		"el público esquiva las piedras (%d encima) y la gente no se toca (%d pegados)" % [on_stone, too_close])
	# Los que toman sol apoyan el cuerpo en la toalla (no flotan).
	var lowest := []
	for model in ["lie0", "lie1", "sitground0"]:
		var aabb: AABB = (BeachCrowd.models()[model] as Mesh).get_aabb()
		lowest.append(snappedf(aabb.position.y, 0.001))
	var resting := true
	for y in lowest:
		resting = resting and y >= -0.005 and y <= BeachCrowd.TOWEL_TOP + 0.03
	_check(resting, "los acostados apoyan en la toalla (lo más bajo: %s m)" % str(lowest))
	# La gente: remeras y shorts de muchos colores (de una lista, no un tono
	# pastel por grupo).
	var people_mat := BeachCrowd.material("stand0")
	_check(float(people_mat.get_shader_parameter("people")) == 1.0 and BeachCrowd.SHIRT_COLORS.size() >= 16
		and (people_mat.get_shader_parameter("shirt_colors") as PackedVector3Array).size() == BeachCrowd.SHIRT_COLORS.size(),
		"la gente tiene remeras de %d colores" % BeachCrowd.SHIRT_COLORS.size())
	# La tribuna: las olas grandes se apagan antes de llegar, pero no en la pista.
	if director and director.has_stand:
		var sx := director.stand_xf
		var c := sx.origin
		var front := sx * Vector3(0.0, 0.0, BeachCrowd.stand_front() + 0.6)
		var q3 := course.track.locate(c)
		var lane := course.track.position_at(q3.x)
		var outline := PackedVector2Array()
		for o in BeachCrowd.stand_outline():
			var w := sx * Vector3(o.x, 0.0, o.y)
			outline.append(Vector2(w.x, w.z))
		var reach := BezierShape.distance_to_edge(outline, Vector2(lane.x, lane.z))
		_check(water.calm_count() >= 1 and water.land_fade(Vector2(c.x, c.z)) < 0.01
			and water.land_fade(Vector2(front.x, front.z)) < 0.05 and reach > CrowdDirector.STAND_CALM,
			"las olas grandes se apagan en la tribuna (%.2f) y no en la pista de al lado (a %.1f m)" % [
				water.land_fade(Vector2(c.x, c.z)), reach])
	# Público automático (si el mapa no lo dice): cerca de la pista hay, lejos no.
	var edge := course.track.position_at(0.5, course.half_width + 6.0)
	var out := (edge - course.track.position_at(0.5, 0.0)).normalized() * 30.0
	var along := course.track.tangent_at(0.5) * 20.0
	var near_shape := []
	for q in [edge - along, edge + along, edge + out]:
		near_shape.append([q.x, q.z])
	var near := MapPiece.create({"type": "tropical_island", "shape": near_shape}) as TropicalIslandPiece
	near.prepare(course)
	var far := MapPiece.create({"type": "tropical_island", "shape": [[1500, 1500], [1560, 1500], [1530, 1550]]}) as TropicalIslandPiece
	far.prepare(course)
	var far_on := MapPiece.create({"type": "tropical_island", "shape": [[1500, 1500], [1560, 1500], [1530, 1550]], "crowd": 1}) as TropicalIslandPiece
	far_on.prepare(course)
	_check(near.crowd < 0.0 and near.crowd_amount(course) == 1.0 and far.crowd_amount(course) == 0.0,
		"público automático: una isla a %.0f m de la pista tiene, una a %.0f m no" % [near.track_gap(course), far.track_gap(course)])
	_check(far_on.crowd_amount(course) == 1.0, "si el mapa pide público, lo tiene aunque esté lejos")
	var covered := func(x: float, z: float) -> bool:
		for p in parts:
			if p.covers(x, z):
				return true
		return false
	_check(not covered.call(225.0, -20.0) and covered.call(225.0, 10.0) and covered.call(225.0, -60.0),
		"en el medio hay mar; a cada lado, isla")
	var piece: TropicalIslandPiece = course.pieces[0]
	_check(piece.ground_y(Vector2(0, 0)) == -INF, "la isla dice dónde hay tierra")
	# Un corte que no llega a la isla no la cambia; uno que la tapa entera la borra.
	var whole := IslandSplitPiece.cut(BezierShape.parse(ISLAND_SHAPE).polygon(4.0), [] as Array[MapPiece])
	_check(whole.size() == 1, "sin cortes la isla queda entera")
	var eat := MapPiece.create({"type": "island_split", "path": [[230, -140], [230, 100]], "width": 200})
	_check(IslandSplitPiece.cut(whole[0], [eat] as Array[MapPiece]).is_empty(), "un corte que la tapa entera la borra")
	race.skip_countdown()
	await process_frame
	var r: Rider = race.racers[0]
	# Esta isla está lejos de la pista (a más de 100 m): no se puede alcanzar,
	# así que no choca.
	_check(parts.all(func(p: TropicalIslandPiece) -> bool: return not p._solid),
		"las islas lejos de la pista no chocan")
	for p in parts:
		p._solid = true
	# Seguro: un choque que lo mandaría lejos no cuenta.
	var before := r.position
	course._crash(r, before + Vector3(40, 0, 0))
	_check(not r.is_fallen() and r.position.distance_to(before) < 0.1, "un choque nunca lo manda lejos")
	# Entra por la orilla (como en el juego): justo pasando el borde.
	var z := -20.0
	while z < 10.0 and not covered.call(225.0, z):
		z += 0.25
	r.position = Vector3(225, r.position.y, z + 0.5)
	await process_frame
	await process_frame
	_check(r.is_fallen() and not covered.call(r.position.x, r.position.z), "subirse a la isla tira al surfista y lo deja en el agua")

	m.queue_free()
	await process_frame
	GameSettings.track_layout = TrackMap.index_of("classic")


## El mapa de prueba archipiélago (tests/maps): recorrido propio con muchas
## islas y siempre con olas.
func _test_archipelago() -> void:
	print("Mapa de prueba archipiélago:")
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for level in [2, 2, 1]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m := _main_on("archipelago")
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	race.catchup_enabled = false
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var track := course.track
	# Sin olas tubo (frenan las olas comunes mientras están): acá se miden las olas.
	if race.tubes:
		race.tubes.automatic = false
	_check(track is PathTrack, "el recorrido no es un círculo")
	_check(course.registered("ground").size() >= 12, "hay muchas islas (%d)" % course.registered("ground").size())
	_check(
		track.length() > 700.0 and track.length() < 1000.0,
		"una vuelta mide %.0f m" % track.length()
	)

	# Ida y vuelta: posición <-> (ángulo, lateral).
	var roundtrip := true
	for i in 40:
		var a := -PI + TAU * i / 40.0
		var lat := -15.0 + 30.0 * (i % 7) / 6.0
		var p := track.position_at(a, lat)
		var back := track.locate(p)
		if absf(wrapf(back.x - a, -PI, PI)) > 0.02 or absf(back.y - lat) > 0.6:
			roundtrip = false
			print("    ida y vuelta: %.2f, %.1f -> %.2f, %.1f" % [a, lat, back.x, back.y])
	_check(roundtrip, "posiciones y coordenadas de pista coinciden")

	# Curvas a la izquierda y a la derecha.
	var lefts := 0
	var rights := 0
	for i in 200:
		var a := -PI + TAU * i / 200.0
		var t0 := track.tangent_at(a)
		var t1 := track.tangent_at(a + 0.05)
		var turn := t0.x * t1.z - t0.z * t1.x
		if turn > 0.01:
			lefts += 1
		elif turn < -0.01:
			rights += 1
	_check(lefts > 10 and rights > 10, "hay curvas a los dos lados (%d / %d)" % [lefts, rights])

	# Ninguna isla pisa la pista.
	_check(_land_clear_of_track(course, 4.0), "las islas no pisan la pista")
	# Desde cualquier lugar de la pista se ven islas cerca.
	var always_islands := true
	for i in 30:
		var p := track.position_at(-PI + TAU * i / 30.0)
		var near := 0
		for o in course.land_outlines():
			if BezierShape.distance_to_edge(o, Vector2(p.x, p.z)) < 110.0:
				near += 1
		if near < 2:
			always_islands = false
	_check(always_islands, "siempre hay islas a la vista")

	# Unos 20 s de carrera de bots (no la vuelta entera: el mapa ya no está en
	# el juego), para ver que no dejan de venir olas.
	var waves := m.get_node("WaveManager") as WaveManager
	var lead: Rider = race.racers[0]
	var gap := 0.0
	var longest_gap := 0.0
	var racing_time := 0.0
	for i in int(60.0 * FPS):
		if race.state == RaceManager.State.FINISHED or racing_time > 20.0:
			break
		# (Los primeros segundos de la largada son de calma a propósito.)
		if race.state == RaceManager.State.RACING and not race.finished(lead) and race.race_time > WaveManager.START_CALM + 1.0:
			racing_time += 1.0 / FPS
			if waves.has_wave_ahead(lead):
				gap = 0.0
			else:
				gap += 1.0 / FPS
				longest_gap = maxf(longest_gap, gap)
		await process_frame
	_check(
		racing_time > 10.0 and longest_gap < 3.0,
		"siempre hay una ola grande viniendo (el rato más largo sin ola: %.1f s)" % longest_gap
	)
	m.queue_free()
	await process_frame
	GameSettings.track_layout = TrackMap.index_of("classic")


## El mapa de prueba El Atolón (tests/maps), con tormenta: géiseres, arco de
## roca y barco hundido.
func _test_atoll() -> void:
	print("Mapa de prueba el atolón (con tormenta):")
	GameSettings.weather = GameSettings.Weather.STORM
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for level in [2, 2, 1]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m := _main_on("atoll")
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	race.catchup_enabled = false
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var track := course.track
	_check(track is PathTrack, "el atolón tiene recorrido propio")
	_check(
		track.length() > 1000.0 and track.length() < 1300.0,
		"una vuelta mide %.0f m" % track.length()
	)
	_check(_distance_to_land(course, Vector2.ZERO) == 0.0, "hay una isla en el medio de la laguna")
	_check(course.get_node_or_null("RockArch") != null, "hay un arco de roca sobre el paso norte")
	_check(course.get_node_or_null("Shipwreck") != null, "hay un barco hundido en la laguna")
	_check(_land_clear_of_track(course, 0.5), "las islas no pisan la pista")
	var geysers := _geysers(course)
	_check(geysers.size() >= 3, "hay géiseres en la laguna (%d)" % geysers.size())
	# Tormenta: cielo gris, poca luz, mar picado, rayos con trueno.
	var storm := course.storm
	_check(storm != null, "con clima tormenta hay tormenta")
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	var zenith: Color = env.sky.sky_material.get_shader_parameter("zenith_color")
	_check(zenith.s < 0.3 and zenith.v < 0.35, "el cielo está gris y oscuro")
	_check((m.get_node("Sun") as DirectionalLight3D).light_energy < 0.7, "hay menos luz de sol")
	var water := m.get_node("Water") as Water
	_check(water.waves.max_height() > 1.4, "el mar está mucho más picado (%.1f m)" % water.waves.max_height())
	var wm := water.shader_material()
	_check(
		wm.get_shader_parameter("deep_color") == Color(0.05, 0.15, 0.23)
		and wm.get_shader_parameter("sky_tint") == Color(0.5, 0.55, 0.62)
		and is_equal_approx(wm.get_shader_parameter("sky_reflect"), 0.6),
		"el agua de la tormenta tiene sus colores propios (no depende del día)"
	)
	storm.strike()
	var flashed := false
	var thunder := false
	for i in int(3.0 * FPS):
		if storm.flash > 0.3:
			flashed = true
		if root.get_node("AudioManager").recent_sfx.has("thunder"):
			thunder = true
		await process_frame
	_check(flashed, "un rayo ilumina todo")
	_check(thunder, "y después suena el trueno")
	_check(storm.last_strike.length() > 400.0, "los rayos caen lejos")
	_check(storm.rain.size() == (m.get_node("Views") as SplitScreen).views.size(), "llueve en cada pantalla")
	var drops := storm.rain[0].get_node("Drops") as CPUParticles3D
	_check(drops.emitting and not drops.local_coords, "la lluvia son gotas 3D que caen en el mundo")
	# Si una vista pierde la lluvia, vuelve sola.
	var lost := storm.rain[0]
	lost.get_parent().remove_child(lost)
	lost.free()
	await process_frame
	await process_frame
	_check(
		storm.rain.size() == (m.get_node("Views") as SplitScreen).views.size()
		and storm.rain[0].get_node_or_null("Drops") != null,
		"si se pierde la lluvia de una vista, vuelve"
	)
	_check(storm._rain_clock >= 0.0 and storm._rain_clock < 1.0, "el reloj de la lluvia no crece sin parar")
	_check(storm._rain_sound.playing, "se escucha la lluvia")
	var on_track := true
	for g in geysers:
		if absf(track.lateral_of(g.position)) > track.half_width - 2.0:
			on_track = false
	_check(on_track, "los géiseres están sobre la pista")

	# Un géiser que explota lanza al que pasa por arriba.
	var g0: Geyser = geysers[0]
	var r0: Rider = race.racers[0]
	race.skip_countdown()
	await process_frame
	g0._t = Geyser.CALM - 0.05
	var launched := [false]
	r0.geyser_launched.connect(func() -> void: launched[0] = true)
	var max_y := -100.0
	for i in int(2.5 * FPS):
		if not launched[0]:
			r0.position = Vector3(g0.position.x, r0.position.y, g0.position.z)
		max_y = maxf(max_y, r0.position.y)
		await process_frame
	_check(launched[0], "el géiser lanza al que está arriba cuando explota")
	_check(max_y > 4.0, "y lo manda alto (%.1f m)" % max_y)
	m.queue_free()
	await process_frame
	# La próxima carrera con sol arranca limpia.
	GameSettings.weather = GameSettings.Weather.SUNNY
	var sunny: Node = load("res://main.tscn").instantiate()
	root.add_child(sunny)
	await process_frame
	var sunny_env := (sunny.get_node("WorldEnvironment") as WorldEnvironment).environment
	# La luz ambiente de día, tal como viene en la escena.
	var fresh: Node = load("res://main.tscn").instantiate()
	var day_ambient: float = (fresh.get_node("WorldEnvironment") as WorldEnvironment).environment.ambient_light_energy
	fresh.free()
	_check(
		(sunny.get_node("Course") as Course).storm == null and sunny_env.sky.sky_material.get_shader_parameter("zenith_color") == null
		and absf(sunny_env.ambient_light_energy - day_ambient) < 0.01
		and (sunny.get_node("Water") as Water).waves.max_height() < 1.0,
		"con sol, sin tormenta (cielo azul y mar normal)"
	)
	sunny.queue_free()
	await process_frame
	GameSettings.track_layout = TrackMap.index_of("classic")


func _geysers(course: Course) -> Array[Geyser]:
	var out: Array[Geyser] = []
	for n in course.get_tree().get_nodes_in_group("geyser"):
		if course.is_ancestor_of(n):
			out.append(n as Geyser)
	return out


## Distancia de p a la tierra más cercana (0 si está encima).
func _distance_to_land(course: Course, p: Vector2) -> float:
	var best := INF
	for o in course.land_outlines():
		if Geometry2D.is_point_in_polygon(p, o):
			return 0.0
		best = minf(best, BezierShape.distance_to_edge(o, p))
	return best


## Ninguna isla llega a menos de `margin` metros del borde de la pista.
func _land_clear_of_track(course: Course, margin: float) -> bool:
	var ok := true
	for i in 300:
		var p := course.track.position_at(-PI + TAU * i / 300.0)
		var d := _distance_to_land(course, Vector2(p.x, p.z))
		if d < course.half_width + margin:
			ok = false
			print("    isla a %.1f m del centro de la pista en (%d, %d)" % [d, p.x, p.z])
			break
	return ok


## Cada pieza dice cómo se ve en el editor de mapas (su constante EDITOR), así
## el editor la toma sola (ver MapPiece.editor_entry).
func _test_editor_catalog() -> void:
	var catalog := MapPiece.editor_catalog()
	var files := 0
	for f in DirAccess.get_files_at(MapPiece.FOLDER):
		if f.trim_suffix(".remap").get_extension() == "gd" and not f.begins_with("map_piece"):
			files += 1
	_check(catalog.size() == files and files > 0, "el editor conoce todas las piezas (%d de %d)" % [catalog.size(), files])
	var kinds := ["num", "int", "bool", "color", "text", "choice", "level", "numbool", "variant"]
	var problems: Array[String] = []
	for c in catalog:
		var piece := MapPiece.create({"type": c.type})
		var vars := piece.params()
		var place: String = c.place
		if not MapPiece.PLACES.has(place):
			problems.append("%s: EDITOR sin \"place\" válido" % c.type)
			continue
		var need: Array = {"point": ["x", "z"], "two_points": ["a", "b"], "shape": [c.get("key", "")], "path": [c.get("key", "")]}[place]
		for k in need:
			if not vars.has(k):
				problems.append("%s: para \"%s\" le falta la variable %s" % [c.type, place, k])
		for row in c.params:
			if not kinds.has(row[2]):
				problems.append("%s.%s: campo \"%s\" desconocido" % [c.type, row[0], row[2]])
			if row[1] == String(row[0]).capitalize():
				problems.append("%s.%s: sin etiqueta (un comentario ## arriba o en EDITOR.fields)" % [c.type, row[0]])
			if (row[2] == "choice" or row[2] == "level") and row.size() < 5:
				problems.append("%s.%s: le faltan las opciones" % [c.type, row[0]])
	for pr in problems:
		print("    " + pr)
	_check(problems.is_empty(), "cada pieza dice cómo se pone y cada parámetro tiene su etiqueta en el editor")


## El lugar exacto del Tropical donde un jugador quedó trabado contra las boyas
## (registro del 23/11, 2.a vuelta): a fondo, pegado al borde, sigue de largo.
func _test_tropical_buoys_stuck() -> void:
	print("Tropical: boyas que trababan:")
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var m: Node = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	var course := m.get_node("Course") as Course
	race.skip_countdown()
	await process_frame
	var rider: Rider = null
	for r in race.racers:
		if r.is_human and rider == null:
			rider = r
		else:
			r.position = Vector3(0.0, 0.0, 3000.0)
			r.controls_locked = true
	rider.position = Vector3(-100.17, 0.0, -13.18)
	rider.heading = -0.038
	rider.speed = 16.9
	var start := rider.position
	var still := 0
	var worst := 0
	var last := rider.position
	for i in 60:
		await get_tree().physics_frame
		# Ahí la pista va hacia -z: avanzar es que z baje.
		still = still + 1 if last.z - rider.position.z < 0.05 else 0
		worst = maxi(worst, still)
		last = rider.position
	var gone := start.z - rider.position.z
	_check(gone > 10.0 and worst < 6, "pasa de largo pegado a las boyas (%.1f m en 1 s, quieto %d cuadros)" % [gone, worst])
	m.queue_free()
	await process_frame


## Orilla de selva que rodea todo el río, dibujada de un solo trazo (como la
## del Amazonas). Antes, el río (el agujero) quedaba como suelo de selva: se
## largaba entre árboles y había árboles en toda la pista.
func _test_jungle_ring() -> void:
	print("Orilla de selva que rodea el río:")
	var d := {
		"id": "selva_anillo", "name": "selva", "order": 61, "laps": 1, "half_width": 14, "water": "rio",
		"path": [[200, -100], [260, 0], [200, 100], [-200, 100], [-260, 0], [-200, -100]],
		"pieces": [{"type": "jungle_bank", "shape": _ring_shape(Rect2(-295, -128, 590, 256), 60.0, true)}],
	}
	var errors := PackedStringArray()
	var map := TrackMap.from_dict(d, errors)
	_check(errors.is_empty(), "el mapa se lee sin errores %s" % str(errors))
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = map
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var bank: JungleBankPiece = course.pieces.filter(func(p: MapPiece) -> bool: return p is JungleBankPiece)[0]
	_check(bank.outlines().size() == 2 and course.land_outlines().size() == 2,
		"queda como tierra con un agujero (el agua sabe que el río es agua)")
	var on_track := 0
	for i in 200:
		for lat in [-course.half_width, 0.0, course.half_width]:
			var p := course.track.position_at(TAU * i / 200.0, lat)
			if bank.ground_y(Vector2(p.x, p.z)) > -INF or bank._on_ground(Vector2(p.x, p.z)) or bank.covers(p.x, p.z):
				on_track += 1
	_check(on_track == 0, "ni suelo ni orilla sobre la pista (%d puntos)" % on_track)
	_check(bank.ground_y(Vector2(0, -150)) > 0.5 and bank.ground_y(Vector2(320, 0)) > 0.5,
		"el anillo sí es suelo de selva")
	_check(bank._solid and bank.tree_count() > 100, "se choca y tiene árboles (%d)" % bank.tree_count())
	m.queue_free()
	await process_frame


## Techo de selva sobre un río rodeado de selva: los árboles de las orillas
## tapan el cielo de la pista, nada del techo queda al alcance de la cámara
## sobre el agua y no se puede saltar hasta las hojas (como en las cuevas).
func _test_jungle_canopy() -> void:
	print("Techo de selva:")
	var d := {
		"id": "selva_techo", "name": "selva", "order": 62, "laps": 1, "half_width": 14, "water": "rio",
		"path": [[200, -100], [260, 0], [200, 100], [-200, 100], [-260, 0], [-200, -100]],
		"pieces": [
			{"type": "jungle_bank", "shape": _ring_shape(Rect2(-295, -128, 590, 256), 60.0)},
			{"type": "jungle_bank", "shape": [[-180, -78], [180, -78], [226, 0], [180, 78], [-180, 78], [-226, 0]]},
			{"type": "jungle_canopy", "shape": [[-400, -250], [400, -250], [400, 250], [-400, 250]], "ceiling": 10},
		],
	}
	var errors := PackedStringArray()
	var map := TrackMap.from_dict(d, errors)
	_check(errors.is_empty(), "el techo se escribe como una pieza más %s" % str(errors))
	var m: Node = load("res://main.tscn").instantiate()
	var course := m.get_node("Course") as Course
	course.map = map
	root.add_child(m)
	var race := m.get_node("RaceManager") as RaceManager
	await process_frame
	await process_frame
	var canopy: JungleCanopyPiece = course.pieces.filter(func(p: MapPiece) -> bool: return p is JungleCanopyPiece)[0]
	var n := int(course.track.length() / 3.0)
	var shaded := 0
	for i in n:
		var q := course.track.position_at(TAU * i / n)
		if canopy.shaded(Vector2(q.x, q.z)):
			shaded += 1
	_check(canopy.tree_count() > 60 and shaded > n * 0.85,
		"los árboles de las orillas tapan el cielo de la pista (%d árboles, %d%% tapado)" % [canopy.tree_count(), 100 * shaded / n])
	_check(canopy.beam_count() > 0, "por los agujeros entran haces de sol (%d)" % canopy.beam_count())
	# Cada haz baja por un agujero de verdad: donde las hojas lo cruzan, la
	# máscara de agujeros dice que ahí no hay hojas (ver light_holes.gdshaderinc),
	# y las hojas y la madera de la selva usan esa máscara.
	var holes := JungleModels.light_holes()
	var beams := canopy.beam_transforms()
	var open_beams := 0
	if not holes.is_empty():
		for xf in beams:
			var ok := true
			# Por el medio del haz, desde el techo hasta donde entra en las hojas.
			for f in [canopy.ceiling, canopy.ceiling + 3.0, canopy.ceiling + 5.5]:
				var at: Vector3 = xf.origin + xf.basis.y * (f / xf.basis.y.y)
				if canopy.light_at(at) <= 0.5:
					ok = false
			if ok:
				open_beams += 1
	_check(beams.size() == canopy.beam_count() and open_beams == beams.size(),
		"cada haz de sol baja por un agujero de las hojas (%d de %d)" % [open_beams, beams.size()])
	var leaf_mat := JungleModels.leaf_material()
	var water_mat := (m.get_node("Water") as Water).shader_material()
	_check(not holes.is_empty() and leaf_mat.get_shader_parameter("light_holes_rect") == holes.light_holes_rect
		and JungleModels.bark_material().get_shader_parameter("light_holes_rect") == holes.light_holes_rect,
		"las hojas y la madera de la selva se abren donde pasa la luz")
	_check(water_mat.get_shader_parameter("light_holes_rect") == holes.get("light_holes_rect") and (water_mat.get_shader_parameter("light_spot") as Vector3).length() > 0.05,
		"las manchas de sol están pintadas en el agua (siguen las olas)")
	# Entre los troncos no se ve el horizonte: el cielo de abajo es la bruma de la selva.
	var sky_mat := ((m.get_node("WorldEnvironment") as WorldEnvironment).environment.sky.sky_material as ShaderMaterial)
	_check(sky_mat.get_shader_parameter("forest") == 1.0, "bajo el techo, el horizonte es bruma de selva")
	# Sobre el agua de la pista, nada del techo más abajo de donde llega la
	# cámara en el salto más alto (el surfista hasta ceiling - CLEAR, la
	# cámara 2,7 m más arriba).
	var lowest := INF
	var checked := 0
	for tree in canopy.placed_trees():
		var xf: Transform3D = tree[1]
		for part in tree[0]:
			if part == null:
				continue
			var verts: PackedVector3Array = (part as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for vi in range(0, verts.size(), 3):
				var v := xf * verts[vi]
				checked += 1
				if v.y < canopy.ceiling - 3.0 and absf(course.track.locate_route(v).y) < course.half_width:
					lowest = minf(lowest, v.y)
	_check(checked > 10000, "se revisan los árboles del techo (%d puntos)" % checked)
	var cam_top := canopy.ceiling - JungleCanopyPiece.CLEAR + 2.7
	_check(lowest > cam_top, "nada del techo baja hasta la cámara sobre la pista (lo más bajo: %.1f m; la cámara llega a %.1f)" % [minf(lowest, 99.0), cam_top])
	# Aunque algo lo lance fuerte, no sube más que el techo.
	race.skip_countdown()
	await process_frame
	var p := course.track.position_at(0.3)
	var r: Rider = race.racers[0]
	var top := -100.0
	for i in int(2.0 * FPS):
		if i == 0:
			r.position = Vector3(p.x, r.position.y, p.z)
			r.geyser_launch(30.0)
		r.position.x = p.x
		r.position.z = p.z
		top = maxf(top, r.position.y)
		await process_frame
	_check(top > 4.0 and top <= canopy.ceiling - JungleCanopyPiece.CLEAR + 0.05,
		"bajo el techo el salto no llega a las hojas (%.1f m, techo a %.0f)" % [top, canopy.ceiling])
	_check(canopy.blocks_track(PackedVector2Array([Vector2(p.x, p.z)])) == null, "el techo no tapa la pista (se pasa por abajo)")
	m.queue_free()
	await process_frame
	_check(JungleModels.light_holes().is_empty() and JungleModels.leaf_material().get_shader_parameter("light_holes_rect") == Vector4.ZERO,
		"al irse del mapa, los agujeros de luz no quedan en la selva de otros mapas")


## En ningún mapa hay tierra sobre la pista ni sobre sus caminos alternativos
## (islas, orillas: lo que se arma, no solo la figura dibujada).
func _test_no_land_on_track() -> void:
	print("Tierra sobre la pista (todos los mapas):")
	for map in TrackMap.all():
		var m: Node = load("res://main.tscn").instantiate()
		(m.get_node("Course") as Course).map = map
		root.add_child(m)
		await process_frame
		var course := m.get_node("Course") as Course
		var samples := PackedVector2Array()
		var n := int(course.track.length() / 4.0)
		for i in n:
			var p := course.track.position_at(TAU * i / n)
			samples.append(Vector2(p.x, p.z))
		if course.track is PathTrack:
			for b in (course.track as PathTrack).branches:
				for i in range(0, b.points.size(), 2):
					samples.append(b.points[i])
		var hit: Variant = null
		for g in course.registered("ground"):
			for q in samples:
				if g.ground_y(q) > -INF:
					hit = q
					break
			if hit != null:
				break
		_check(hit == null, "%s: la pista va por el agua%s" % [map.name, "" if hit == null else " (hay tierra en %s)" % str(hit)])
		m.queue_free()
		await process_frame


## Zona sin olas dibujada en el mapa: adentro no nacen olas grandes y las que
## llegan se van achicando en la franja de afuera (como en la tribuna o en el
## hueco de un arco), con la figura que se quiera.
func _test_calm_zone() -> void:
	print("Zona sin olas:")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/maps/classic.json"))
	# Sin aros ni rocas al azar (los arcos traen sus propias zonas quietas).
	d.ring_count = 0
	d.rock_count = 0
	# Un rectángulo sobre la pista del anillo (radio 92), del lado de +x (esquinas
	# rectas: sin manijas; un punto solo [x, z] hace curva).
	var corners := []
	for q in [[78, -15], [106, -15], [106, 15], [78, 15]]:
		corners.append({"p": q, "in": [0, 0], "out": [0, 0]})
	d.pieces.append({"type": "calm_zone", "shape": corners, "fade": 12.0})
	var errors := PackedStringArray()
	var map := TrackMap.from_dict(d, errors)
	_check(errors.is_empty(), "la zona se escribe como una pieza más (%s)" % ", ".join(errors))
	var narrow: Dictionary = d.duplicate(true)
	narrow.pieces[-1].fade = 1.0
	var bad := PackedStringArray()
	TrackMap.from_dict(narrow, bad)
	_check(not bad.is_empty(), "una franja de menos de %d m es un error del mapa (el agua haría de rampa)" % int(CalmZonePiece.MIN_FADE))
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = map
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var water := m.get_node("Water") as Water
	var waves := m.get_node("WaveManager") as WaveManager
	var zones := course.registered("calm")
	_check(zones.size() == 1 and (zones[0] as CalmZonePiece).covers(92.0, 0.0) and not (zones[0] as CalmZonePiece).covers(92.0, 40.0),
		"el juego arma la zona con la figura del mapa")
	var inside := Vector2(92.0, 0.0)
	var in_band := Vector2(92.0, 15.0 + 7.0)
	var open := Vector2(92.0, 15.0 + 18.0)
	var band := water.land_fade(in_band)
	_check(water.land_fade(inside) < 0.01 and band > 0.15 and band < 0.85 and water.land_fade(open) >= 0.999,
		"adentro no hay olas, en la franja se achican (%d %%) y más allá están enteras" % roundi(band * 100.0))
	# Una ola grande que pasa por encima: adentro no levanta, en la franja menos.
	var swell := Swell.new()
	swell.center = inside
	swell.direction = Vector2(0.0, 1.0)
	swell.speed = 0.0
	swell.max_amplitude = 3.0
	swell.width = 80.0
	swell.half_length = 60.0
	swell.lifetime = 100.0
	swell.grow_time = 0.01
	swell.update(0.05)
	water.add_swell(swell)
	var h_in := water.swell_height_at(inside.x, inside.y)
	var h_band := water.swell_height_at(in_band.x, in_band.y)
	var h_open := water.swell_height_at(open.x, open.y)
	_check(h_in < 0.05 and h_band > h_in and h_band < h_open and h_open > 0.5,
		"una ola que llega se achica al acercarse (%.1f m afuera, %.1f m en la franja, %.2f m adentro)" % [h_open, h_band, h_in])
	water.swells.erase(swell)
	water.clear_swells()
	# Adentro (y en la franja) no nacen olas; afuera sí.
	var born_in := Swell.new()
	born_in.center = inside
	var born_out := Swell.new()
	born_out.center = open + Vector2(0.0, 10.0)
	_check(not waves._far_from_island(born_in) and waves._far_from_island(born_out), "adentro no nacen olas grandes; afuera sí")
	m.queue_free()
	await process_frame


## Un río angosto (pista de 16 m en anillo, selva a 2 m de las corcheras de
## los dos lados): igual hay olas como en el mar, con toda su fuerza en el
## medio del río.
func _test_waves_narrow_river() -> void:
	print("Olas en un río angosto:")
	var radius := 150.0
	var hw := 8.0
	var d := {
		"id": "rio_angosto", "name": "rio angosto", "order": 63, "laps": 3, "half_width": hw, "water": "rio",
		"ring_radius": radius,
		"pieces": [
			{"type": "jungle_bank", "shape": _circle_shape(radius - hw - 2.0)},
			{"type": "jungle_bank", "shape": _circle_ring_shape(radius + hw + 2.0, 60.0)},
		],
	}
	var map := TrackMap.from_dict(d)
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = map
	root.add_child(m)
	await process_frame
	var course := m.get_node("Course") as Course
	var water := m.get_node("Water") as Water
	var race := m.get_node("RaceManager") as RaceManager
	var p := course.track.position_at(1.0)
	var edge := course.track.position_at(1.0, course.half_width - 0.5)
	var mid_f := water.land_fade(Vector2(p.x, p.z))
	var edge_f := water.land_fade(Vector2(edge.x, edge.z))
	_check(mid_f > 0.99 and edge_f > 0.2 and edge_f < mid_f,
		"en el medio del río las olas tienen toda su fuerza y se apagan hacia la orilla (medio %.2f, corchera %.2f)" % [mid_f, edge_f])
	race.skip_countdown()
	var seen := {}
	for i in int(20.0 * FPS):
		await get_tree().physics_frame
		for sw in water.swells:
			seen[sw] = true
	_check(seen.size() >= 5, "en 20 s nacen olas en el río (%d)" % seen.size())
	m.queue_free()
	await process_frame


## Un bot que choca de costado no puede sacar al jugador de la pista: en el
## Tropical (registro del 29/11) un choque lo mandó del otro lado de las boyas
## del lado izquierdo. Se prueba de los dos lados, con un empujón fuerte.
func _test_bump_never_crosses_buoys() -> void:
	print("Choques contra las boyas:")
	GameSettings.track_layout = TrackMap.index_of("tropical")
	var m: Node = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	var course := m.get_node("Course") as Course
	race.skip_countdown()
	await process_frame
	var rider: Rider = null
	for r in race.racers:
		if r.is_human and rider == null:
			rider = r
		else:
			r.position = Vector3(0.0, 0.0, 3000.0)
			r.controls_locked = true
	var widest := 0.0
	for side in [-1.0, 1.0]:
		for a in [2.9, 1.0, -1.5]:
			var p := course.track.position_at(a, side * (course.half_width - 3.5))
			rider.position = Vector3(p.x, 0.0, p.z)
			rider.heading = course.track.heading_at(a)
			rider.speed = 17.0
			# Empujón de costado hacia afuera, como el de un bot que choca fuerte.
			var out := course.track.position_at(a, side) - course.track.position_at(a, 0.0)
			rider.shove = out.normalized() * 14.0
			# Y el jugador sigue girando hacia afuera (como en el registro).
			var steer_out := &"p1_left" if side > 0.0 else &"p1_right"
			Input.action_press(steer_out)
			for i in 90:
				await get_tree().physics_frame
				widest = maxf(widest, absf(course.track.lateral_of(rider.position)))
			Input.action_release(steer_out)
	_check(widest <= course.half_width, "un choque nunca lo saca de la pista por ningún lado (máx %.2f m de %.1f)" % [widest, course.half_width])
	m.queue_free()
	await process_frame


## Orilla de selva: tierra como la isla tropical (se choca, apaga las olas), con
## árboles de jungla y bambú; en un mapa de río.
func _test_jungle_bank() -> void:
	print("Orilla de selva:")
	var d := {
		"id": "selva", "name": "selva", "order": 60, "laps": 1, "half_width": 14, "water": "rio",
		"path": [[200, -100], [260, 0], [200, 100], [-200, 100], [-260, 0], [-200, -100]],
		"pieces": [
			{"type": "jungle_bank", "shape": [[-200, -117], [200, -117], [200, -190], [-200, -190]], "shape_seed": 3},
			{"type": "jungle_bank", "shape": [[-150, -60], [150, -60], [150, 60], [-150, 60]], "bamboo": 2, "tree_density": 1.6},
		],
	}
	var errors := PackedStringArray()
	var map := TrackMap.from_dict(d, errors)
	_check(errors.is_empty(), "el mapa con orillas de selva se lee sin errores %s" % str(errors))
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = map
	root.add_child(m)
	await process_frame
	await process_frame
	var course := m.get_node("Course") as Course
	var banks: Array = course.pieces.filter(func(p: MapPiece) -> bool: return p is JungleBankPiece)
	_check(banks.size() == 2 and course.registered("ground").size() == 2, "las orillas son tierra (el agua sabe dónde están)")
	_check(banks.all(func(b: JungleBankPiece) -> bool: return b.tree_count() > 50), "tienen árboles de selva (%s)" % str(banks.map(func(b: JungleBankPiece) -> int: return b.tree_count())))
	var near: JungleBankPiece = banks[0]
	_check(near._solid, "la orilla pegada a la pista se choca")
	_check(near.ground_y(Vector2(0, -150)) > 0.5 and near.ground_y(Vector2(0, 0)) == -INF, "el suelo está donde está la orilla")
	var water := m.get_node("Water") as Water
	_check(water.palette == WaterPalette.RIVER
		and water.shader_material().get_shader_parameter("deep_color") == WaterPalette.RIVER_BASE.deep_color,
		"el mapa de río tiene el agua de río")
	m.queue_free()
	await process_frame


## Las rocas puestas a mano (piezas "rock"): salen en su lugar y con su
## tamaño, y las que el mapa reparte al azar las esquivan.
func _test_placed_rocks() -> void:
	print("Rocas puestas a mano:")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/maps/classic.json"))
	var at: Vector3 = TrackMap.from_dict(data).make_track().position_at(2.0, 3.0)
	data["rock_count"] = 0
	data["pieces"] = (data.get("pieces", []) as Array) + [{"type": "rock", "x": at.x, "z": at.z, "size": 2.5, "shape_seed": 7}]
	var errors := PackedStringArray()
	var m := TrackMap.from_dict(data, errors)
	var course := _course_for(m)
	await process_frame
	_check(errors.is_empty() and m.track_problems().is_empty(), "un mapa con una roca puesta a mano se carga %s" % str(errors))
	_check(course.rocks.size() == 1, "sin rocas al azar, quedan solo las puestas a mano (%d)" % course.rocks.size())
	if course.rocks.size() == 1:
		var rock := course.rocks[0]
		_check(Vector2(rock.position.x - at.x, rock.position.z - at.z).length() < 0.01 and is_equal_approx(rock.radius, 2.5),
			"la roca sale donde dice el mapa, con su tamaño")
	course.queue_free()
	await process_frame
	# Con rocas al azar además: ninguna pegada a la puesta a mano.
	data["rock_count"] = 12
	var course2 := _course_for(TrackMap.from_dict(data))
	await process_frame
	var near := 0
	for rock in course2.rocks:
		var d := Vector2(rock.position.x - at.x, rock.position.z - at.z).length()
		if d > 0.01 and d < 10.0:
			near += 1
	_check(course2.rocks.size() == 13 and near == 0, "las rocas al azar esquivan a la puesta a mano (%d rocas, %d pegadas)" % [course2.rocks.size(), near])
	course2.queue_free()
	await process_frame
	errors = PackedStringArray()
	MapPiece.create({"type": "rock", "x": 0.0, "z": 0.0, "size": 40.0}, errors)
	_check(not errors.is_empty(), "una roca de un tamaño imposible es un error del mapa")


func _test_placed_crowd() -> void:
	print("Tribuna y barcos puestos a mano:")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/maps/classic.json"))
	var track := TrackMap.from_dict(data).make_track()
	var half := float(data.get("half_width", 20.0))
	var a: Vector3 = track.position_at(1.0, half + 14.0)
	var b: Vector3 = track.position_at(2.5, half + 14.0)
	var c: Vector3 = track.position_at(4.0, half + 16.0)
	var d: Vector3 = track.position_at(5.0, half + 16.0)
	data["auto_crowd"] = false
	data["pieces"] = (data.get("pieces", []) as Array) + [
		{"type": "grandstand", "x": a.x, "z": a.z, "angle": 30},
		{"type": "grandstand", "x": b.x, "z": b.z, "angle": 200, "length": 44},
		{"type": "crowd_boat", "x": c.x, "z": c.z, "angle": 90},
		{"type": "crowd_boat", "x": d.x, "z": d.z, "length": 14},
	]
	var errors := PackedStringArray()
	var m := TrackMap.from_dict(data, errors)
	_check(errors.is_empty() and not m.auto_crowd and m.to_dict().get("auto_crowd") == false,
		"un mapa con tribunas y barcos puestos a mano se carga %s" % str(errors))
	var course := _course_for(m)
	await process_frame
	var director := course.get_node_or_null("CrowdDirector") as CrowdDirector
	var stands: Array[GrandstandPiece] = []
	var boats: Array[CrowdBoatPiece] = []
	for piece in course.pieces:
		if piece is GrandstandPiece:
			stands.append(piece)
		elif piece is CrowdBoatPiece:
			boats.append(piece)
	var stand_nodes := 0
	var boat_nodes := 0
	if director:
		for child in director.get_children():
			if String(child.name).begins_with("Grandstand"):
				stand_nodes += 1
			elif String(child.name).begins_with("Boat"):
				boat_nodes += 1
	_check(director != null and stand_nodes == 2 and boat_nodes == 2,
		"sin los automáticos, salen solo los puestos a mano (%d tribunas, %d barcos)" % [stand_nodes, boat_nodes])
	if director and stands.size() == 2 and boats.size() == 2:
		_check(director.has_stand and director.stand_xf.origin.distance_to(Vector3(a.x, 0.0, a.z)) < 0.01
			and absf(angle_difference(director.stand_xf.basis.get_euler().y, deg_to_rad(30.0))) < 0.01,
			"la tribuna sale donde dice el mapa, girada")
		_check(stands[0]._people > 20 and stands[1]._people > stands[0]._people * 1.7,
			"una tribuna el doble de larga lleva más gente (%d y %d)" % [stands[0]._people, stands[1]._people])
		_check(boats[0]._people == 3 and boats[1]._people > boats[0]._people,
			"un barco más largo lleva más gente (%d y %d)" % [boats[0]._people, boats[1]._people])
		var long_mesh := BeachCrowd.models()[BeachCrowd.stand_model(44.0)] as Mesh
		_check(long_mesh.get_aabb().size.x > 44.0 and long_mesh.get_aabb().size.x < 48.0,
			"la tribuna larga mide lo que dice (%.1f m)" % long_mesh.get_aabb().size.x)
		# En el bote largo nadie se toca.
		var spots := BeachCrowd.boat_spots(14.0)
		var close := 0
		for i in spots.size():
			for j in range(i + 1, spots.size()):
				if absf((spots[i][0] as Vector3).z - (spots[j][0] as Vector3).z) < BeachCrowd.SPOT_GAP * 0.7:
					close += 1
		_check(close == 0, "en el barco largo la gente no se toca (%d pegados de %d)" % [close, spots.size()])
	course.queue_free()
	await process_frame


func _test_buoys() -> void:
	print("Boyas: sacar las automáticas y poner sueltas:")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/maps/classic.json"))
	var plain := _course_for(TrackMap.from_dict(data))
	await process_frame
	var before := plain.markers.buoy_count
	plain.queue_free()
	await process_frame
	var track := TrackMap.from_dict(data).make_track()
	var half := float(data.get("half_width", 20.0))
	# Sobre el borde de afuera: un círculo de 30 m agarra 2 o 3 boyas (van cada 24 m).
	var at: Vector3 = track.position_at(1.0, half)
	var loose: Vector3 = track.position_at(3.0, half + 30.0)
	data["pieces"] = (data.get("pieces", []) as Array) + [
		{"type": "no_buoy", "x": at.x, "z": at.z, "radius": 30},
		{"type": "buoy", "x": loose.x, "z": loose.z, "color": "#ffffff"},
	]
	var errors := PackedStringArray()
	var m := TrackMap.from_dict(data, errors)
	var course := _course_for(m)
	await process_frame
	var mk := course.markers
	_check(errors.is_empty(), "un mapa con boyas sacadas y sueltas se carga %s" % str(errors))
	_check(before > 10 and mk.skipped_buoys >= 2 and mk.skipped_buoys <= 4 and mk.buoy_count == before - mk.skipped_buoys,
		"el círculo saca solo las boyas de adentro (%d de %d)" % [mk.skipped_buoys, before])
	var near_gap := 0
	var near_loose := 0
	for o in mk.buoy_points:
		if Vector2(o.x - at.x, o.z - at.z).length() < 29.0:
			near_gap += 1
		if Vector2(o.x - loose.x, o.z - loose.z).length() < 0.1:
			near_loose += 1
	_check(near_gap == 0 and near_loose == 1, "no queda ninguna en el círculo (%d) y la suelta sale donde dice el mapa (%d)" % [near_gap, near_loose])
	course.queue_free()
	await process_frame
