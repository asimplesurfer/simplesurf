class_name Course
extends Node3D
## El circuito. Lee el mapa de la partida (un TrackMap en world/maps/: el
## recorrido, cuántos obstáculos, sus piezas) y lo arma: la pista, el agua
## alrededor, y delega lo demás:
## - CourseMarkers: corcheras, boyas y meta (flotan con el agua).
## - CourseObstacles: círculos de nitro y rocas.
## - las piezas del mapa (world/pieces/: islas, géiseres, arco, cueva...). Cada
##   una se arma sola y hace lo suyo con los surfistas; acá no se sabe qué son.
## Lo que sí hace acá, en pasos fijos: aplicar a cada surfista las piezas, los
## choques con rocas, los círculos y los límites de la pista.

## -1: el mapa elegido en el menú (GameSettings.track_layout).
@export var layout: int = -1

## Datos del mapa (salen del TrackMap; quedan acá porque los usa todo el juego).
## Radio del anillo (solo en los mapas anillo).
var track_radius: float = 82.0
## Mitad del ancho de la pista (m): la pista mide el doble.
var half_width: float = 20.0
var map: TrackMap
@export var layout_seed: int = 42
## Zona sin obstáculos alrededor de la salida (ángulos, en radianes).
@export var start_clear_from: float = -0.12
@export var start_clear_to: float = 0.45

## Choques con rocas e isla, y círculos de velocidad (los tests lo apagan).
var hazards_enabled: bool = true
## No dejar salir del circuito por afuera.
var bounds_enabled: bool = true

var track: TrackSpace
var rings: Array[NitroRing] = []
## La carrera (RaceManager), para aim_for (se busca la primera vez).
var _race: Node
var _race_looked := -1
var rocks: Array[Rock] = []
## Las piezas del mapa (armadas para esta carrera).
var pieces: Array[MapPiece] = []
## Registro de las piezas: cada una se anota con un tipo para que las otras la
## encuentren (por ejemplo "ground": las que son tierra).
var _registry: Dictionary = {}
## -1: el clima elegido en el menú (GameSettings.weather).
@export var weather: int = -1
## -1: la hora elegida en el menú (GameSettings.time_of_day; ver DayTime).
@export var time_of_day: int = -1
## La tormenta, si hay.
var storm: Storm = null

var markers: CourseMarkers
var _water: Water
var _time: float = 0.0
## Corcheras: cuánto hacia adentro sale después de tocarlas (0 = paralelo), cuánta
## velocidad pierde al pegarles de frente y qué tan fuerte rebota.
const EDGE_INWARD := 0.12
const EDGE_SPEED_LOSS := 0.2
const EDGE_BOUNCE := 0.35


func _ready() -> void:
	add_to_group("course")
	GameSettings.load_settings()
	if layout < 0:
		layout = _session_config().layout
	_water = GameSession.find_in_scene(self, "water") as Water
	# Un mapa ya puesto antes de entrar (tests, probar un mapa nuevo) se usa tal cual.
	# Y el que se está probando desde el editor de mapas viaja en la partida.
	if map == null:
		map = _session_config().custom_map
	if map == null:
		map = TrackMap.for_layout(layout)
	# El agua del mapa (mar o río) va antes que la hora: la hora y el clima la
	# cambian a partir de su base (ver WaterPalette).
	if _water:
		_water.set_palette(map.water)
	# La hora va primero: las piezas (las guirnaldas) miran si es de noche.
	if time_of_day < 0:
		time_of_day = _session_config().time_of_day
	if get_parent() and get_parent().get_node_or_null("WorldEnvironment"):
		DayTime.apply(get_parent(), time_of_day)

	half_width = map.half_width
	if map.is_ring():
		track_radius = map.ring_radius
	track = map.make_track()
	pieces = map.make_pieces()
	# Primero todas se preparan (y se anotan: "soy tierra"...), después se
	# construyen: así cada una puede tener en cuenta a las demás. Al prepararse
	# una pieza puede sumar otras (una isla partida en dos por un corte): esas
	# también se preparan.
	var k := 0
	while k < pieces.size():
		pieces[k].prepare(self)
		k += 1
	for piece in pieces:
		piece.build(self)

	# Los círculos (y las rocas) antes que el agua: los arcos suman sus zonas
	# tranquilas a la tierra (ver calm_zones), y la máscara se arma una vez.
	CourseObstacles.place(self, map.ring_count, map.rock_count)
	if _water:
		for zone in calm_zones():
			var circle := PackedVector2Array()
			for side in 20:
				circle.append(Vector2(zone.x, zone.y) + Vector2.from_angle(TAU * side / 20.0) * zone.z)
			_water.add_calm(circle, zone.w - zone.z, false)
		# Las olas de las carreras se parten contra los arcos (ver Water.set_breakers).
		_breaker_rings.clear()
		var breakers: Array[Vector4] = []
		for ring in rings:
			if ring.solid_half_width() > 0.0:
				_breaker_rings.append(ring)
				breakers.append(Vector4(ring.position.x, ring.position.z, ring.solid_half_width(), ring.solid_half_depth()))
		_water.set_breakers(breakers)
		if not _water.swell_broke.is_connected(_on_swell_broke):
			_water.swell_broke.connect(_on_swell_broke)
		# Las zonas sin olas que dibujó el mapa (ver CalmZonePiece), y las de
		# olas más chicas de lo que flota (`keep`: ver RampPiece).
		for zone in registered("calm"):
			_water.add_calm(zone.outline(), zone.fade, false, zone.keep if "keep" in zone else 0.0)
		# La tierra apaga las olas grandes cerca de la orilla.
		_water.set_land(land_outlines())
		if uses_path():
			_water.set_track(Vector2.ZERO, 0.0, 0.0)
			# Con los caminos alternativos (el agua de la pista es una banda por todos).
			_water.set_track_path((track as PathTrack).all_points(), half_width)
		else:
			_water.set_track(track.center, inner_limit(), outer_limit())
	markers = CourseMarkers.new()
	markers.name = "Markers"
	add_child(markers)
	for piece in pieces:
		if piece.has_method("buoy_gap"):
			markers.skip_buoys.append(piece.buoy_gap())
	markers.build(track, half_width, _water)
	for piece in pieces:
		piece.finish(self)
	# Público: la tribuna de la largada y los barcos con gente (las islas
	# tropicales ya pusieron su gente en la playa).
	CrowdDirector.of(self).build_extras()
	if weather < 0:
		weather = _session_config().weather
	if weather == GameSettings.Weather.STORM:
		storm = Storm.new()
		storm.name = "Storm"
		add_child(storm)


## Configuración de la partida (mapa, clima). Sin partida (una pista suelta en
## un test), la del menú.
func _session_config() -> RaceConfig:
	var session := GameSession.of(self)
	return session.config if session else RaceConfig.from_settings()


## Mapas con recorrido libre (no el anillo alrededor de la isla).
func uses_path() -> bool:
	return map != null and not map.is_ring()


## true en los mapas de hielo (TrackMap.water = "hielo"): lo que el juego pone
## solo sale en su versión polar (rocas de hielo, aros de hielo, público
## abrigado, horizonte con témpanos, aurora de noche, nevada en la tormenta).
func is_ice() -> bool:
	return map != null and map.is_ice()


## Anota algo en el registro de las piezas (ver `_registry`).
func register(kind: String, item: Object) -> void:
	if not _registry.has(kind):
		_registry[kind] = []
	_registry[kind].append(item)


## Lo anotado de un tipo (vacío si no hay nada).
func registered(kind: String) -> Array:
	return _registry.get(kind, [])


## Toda la tierra del mapa, vista desde arriba (las figuras de las piezas
## anotadas como "ground"; ver MapPiece.prepare). Una tierra que rodea agua
## trae también los bordes de sus agujeros: se toman par-impar.
func land_outlines() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for g in registered("ground"):
		var loops: Array = g.outlines() if g.has_method("outlines") else [g.outline()]
		for o in loops:
			if (o as PackedVector2Array).size() >= 3:
				out.append(o)
	return out


## Semilla para algo que no la trae: sale de dónde está, así no cambia si se
## agregan o sacan otras cosas del mapa.
static func seed_for(pos: Vector2) -> int:
	return absi(int(round(pos.x)) * 73856093 ^ int(round(pos.y)) * 19349663) % 100000 + 1




## Borde de afuera de la pista (corchera de afuera).
func outer_limit() -> float:
	return track_radius + half_width


## Borde de adentro de la pista (corchera de adentro, del lado del centro).
func inner_limit() -> float:
	return track_radius - half_width



## Lo que afecta al juego (círculos, choques, géiseres, límites) va en pasos
## fijos, igual que la física de los surfistas.
func _physics_process(delta: float) -> void:
	_time += delta
	for ring in rings:
		ring.position.y = _water_height(ring.position.x, ring.position.z) + ring.radius * 0.8
	for piece in pieces:
		piece.update(self, delta)
	for node in get_tree().get_nodes_in_group("riders"):
		var rider := node as Rider
		if rider:
			_apply_to_rider(rider)


func _apply_to_rider(rider: Rider) -> void:
	# Adentro de un tubo lo lleva la ola, y en el desfile (ya llegó) lo lleva
	# la carrera por la pista: nada del mapa lo toca.
	if rider.in_tube() or rider.parading:
		return
	# Lo que hacen las piezas del mapa (una isla que se choca, un géiser que
	# lanza, una cueva...).
	for piece in pieces:
		if piece.affect_rider(self, rider):
			return

	# Las corcheras no dejan salir de la pista (por ningún lado). En las puntas
	# de una pista de ida y vuelta, la corchera es medio círculo (ver
	# _shuttle_tip_edge).
	if bounds_enabled and not _shuttle_tip_edge(rider):
		# Sobre el camino más cercano (en una bifurcación, por el que va).
		var loc := track.locate_route(rider.position)
		var route := int(loc.z)
		var limit := half_width - EDGE_MARGIN
		if absf(loc.y) > limit:
			var p := edge_clamp(track, rider.position, loc, limit)
			rider.position.x = p.x
			rider.position.z = p.z
			_cancel_outward_shove(rider, Vector2(loc.x, loc.y), route)
			# La corchera es la del camino donde está (loc); hacia dónde lo
			# endereza, hacia donde tiene que ir (con puntos de control, por su
			# tramo: en un cruce el camino más cercano puede ser la otra pasada).
			var aim := aim_for(rider, rider.position)
			_slide_along_edge(rider, Vector2(loc.x, loc.y), signf(loc.y), route, aim)
			_unstick(rider, Vector2(loc.x, loc.y), route, limit, aim)
		elif absf(loc.y) < limit - 1.5:
			_leave_edge(rider)

	if not hazards_enabled:
		return

	# En el agua (caído, subiéndose o acostado en la tabla) no se choca: las
	# rocas y los arcos son sólidos, no se los atraviesa (resbala por el borde).
	if _down_in_water(rider):
		_keep_out_of_obstacles(rider)
		return

	for rock in rocks:
		# Las que esconde un tubo no están.
		if rock.visible and not rider.is_fallen() and rock.is_hitting(rider, _water):
			var at := aim_for(rider, rider.position)
			_crash(rider, _safe_position_beside(rock, rider, at), at)
			return

	# Los círculos con arco se chocan: por adentro se pasa (y da la velocidad);
	# cualquier otra parte tira de la tabla. Cayendo arriba del arco, rebota
	# (y un rato después del rebote no choca el arco: va pasándolo).
	for ring in rings:
		if ring.visible and not rider.is_fallen() and rider.arch_grace <= 0.0 and ring.is_hitting(rider):
			var at := aim_for(rider, rider.position)
			if _bounce_off_top(ring, rider, at):
				return
			_crash(rider, _safe_position_past(ring, rider, at), at)
			return

	if not rider.is_fallen():
		for ring in rings:
			if ring.visible:
				ring.try_collect(rider, _time)


## Contra la corchera: nunca se traba. Lo endereza hacia donde avanza la
## carrera (un poquito hacia adentro), le da un rebote hacia el centro y lo deja
## resbalar pegado al borde. Frena solo un poco y una sola vez, al primer toque
## (seguir apretando contra la corchera no lo frena más). La cámara sigue sola
## el rumbo nuevo.
func _slide_along_edge(rider: Rider, loc: Vector2, side: float, route: int = 0, aim: Variant = null) -> void:
	var edge := track.position_on(route, loc.x, side * half_width)
	var center := track.position_on(route, loc.x, 0.0)
	var out := Vector2(edge.x - center.x, edge.z - center.z).normalized()
	var f := rider.forward()
	var fwd := Vector2(f.x, f.z)
	var into := fwd.dot(out)
	var first_touch := not rider.has_meta("on_edge")
	rider.set_meta("on_edge", true)
	if into <= 0.0:
		return
	# Hacia donde lo acerca más a su próximo control, apenas hacia adentro
	# (así se despega).
	var race_dir := aim_dir(aim if aim is Vector4 else Vector4(loc.x, loc.y, route, 1.0))
	var dir := (_along_edge(rider, out, race_dir) - out * EDGE_INWARD).normalized()
	rider.heading = atan2(-dir.x, -dir.y)
	if first_touch:
		# Pierde algo de velocidad según qué tan de frente pegó (de refilón, casi nada).
		rider.speed *= 1.0 - EDGE_SPEED_LOSS * into
		# Rebote hacia el centro de la pista.
		var push := -out * rider.speed * into * EDGE_BOUNCE
		rider.shove += Vector3(push.x, 0.0, push.y)


## Contra las boyas: hacia dónde lo endereza (antes de meterlo apenas hacia
## adentro). Con puntos de control, a lo largo de la línea de boyas (`out`:
## hacia afuera de la pista), para el lado que más lo acerca a su próximo
## control (ver RaceManager.goal_gains: cuenta volver a un cruce y doblar),
## ponderado con hacia dónde mira (EDGE_FACING_WEIGHT):
## si los dos lados lo acercan parecido, el que más se parece a hacia dónde
## mira. Un roce no lo da vuelta (más de EDGE_MAX_TURN) si para el otro lado
## también avanza por su tramo (en Ida y vuelta, yendo hacia la punta después
## del control). Sin controles (o fuera de su tramo), `fallback`.
func _along_edge(rider: Rider, out: Vector2, fallback: Vector2) -> Vector2:
	var race := _race_manager()
	if race == null or not race.has_method("edge_passes"):
		return fallback
	var along := Vector2(-out.y, out.x)
	var info: Dictionary = race.edge_passes(rider, rider.position, along)
	if info.is_empty():
		return fallback
	var f := rider.forward()
	var fwd := Vector2(f.x, f.z)
	var plus: float = info["gain"] + EDGE_FACING_WEIGHT * along.dot(fwd)
	var go := along if plus >= 0.0 else -along
	if go.dot(fwd) < cos(EDGE_MAX_TURN):
		var other := -go
		for t: Vector2 in info["passes"]:
			if other.dot(t) > EDGE_OTHER_WAY:
				return other
	return go


## Al alejarse del borde se vuelve a poder "tocar" (el próximo toque frena).
func _leave_edge(rider: Rider) -> void:
	if rider.has_meta("on_edge"):
		rider.remove_meta("on_edge")
	if rider.has_meta("edge_stuck"):
		rider.remove_meta("edge_stuck")


## Contra la corchera, un empujón (de otro surfista) no lo puede sacar: se
## anula la parte del empujón que va hacia afuera de la pista.
func _cancel_outward_shove(rider: Rider, loc: Vector2, route: int) -> void:
	if rider.shove == Vector3.ZERO:
		return
	var edge := track.position_on(route, loc.x, signf(loc.y) * half_width)
	var center := track.position_on(route, loc.x, 0.0)
	var out := Vector2(edge.x - center.x, edge.z - center.z)
	if out.length_squared() < 0.0001:
		return
	out = out.normalized()
	var push := Vector2(rider.shove.x, rider.shove.z).dot(out)
	if push > 0.0:
		rider.shove -= Vector3(out.x, 0.0, out.y) * push


## Distancia de la corchera a la que choca el surfista (m, adentro del borde).
const EDGE_MARGIN := 0.6
## En una pista de ida y vuelta, desde cuántos metros antes de cada punta el
## borde es el medio círculo de la punta (ver _shuttle_tip_edge).
const SHUTTLE_TIP_ZONE := 4.0
## Contra las boyas (ver _along_edge): cuánto pesa hacia dónde mira frente a
## cuánto lo acerca a su próximo control (1 = lo mismo), el giro más grande que
## le da un roce si para el otro lado también avanza, y cuánto tiene que ir el
## otro lado a favor de una pasada de su tramo para contar como avanzar.
const EDGE_FACING_WEIGHT := 0.5
const EDGE_MAX_TURN := 2.0944  # 120°
const EDGE_OTHER_WAY := 0.5


## Las puntas de una pista de ida y vuelta (ver PathTrack._build_shuttle): la
## corchera da la vuelta en medio círculo alrededor de la punta, a medio ancho
## de pista (las corcheras son un óvalo). Ahí la línea del medio se da vuelta
## de golpe y el borde de los costados no sirve: no deja seguir de largo y, al
## tocar la curva, lo hace resbalar alrededor de ella para el lado al que ya
## iba (así da la vuelta). Devuelve true si está en una punta (ya está
## resuelto); false en el resto de la pista (y en las demás pistas).
func _shuttle_tip_edge(rider: Rider) -> bool:
	if not track.is_shuttle():
		return false
	var tips := (track as PathTrack).shuttle_tips
	var front := tips[0]
	var back := tips[1]
	var length := front.distance_to(back)
	if length < 0.001:
		return false
	var axis := (front - back) / length
	var p := Vector2(rider.position.x, rider.position.z)
	var u := (p - back).dot(axis)
	if u > SHUTTLE_TIP_ZONE and u < length - SHUTTLE_TIP_ZONE:
		return false
	# Lo más cerca del carril (de punta a punta) y cuánto se pasó de ahí.
	var near := back + axis * clampf(u, 0.0, length)
	var off := p - near
	var d := off.length()
	var limit := half_width - EDGE_MARGIN
	if d <= limit:
		if d < limit - 1.5:
			_leave_edge(rider)
		return true
	var out := off / d
	var q := near + out * limit
	rider.position.x = q.x
	rider.position.z = q.y
	# Un empujón no lo saca para afuera.
	var push := Vector2(rider.shove.x, rider.shove.z).dot(out)
	if push > 0.0:
		rider.shove -= Vector3(out.x, 0.0, out.y) * push
	var f := rider.forward()
	var fwd := Vector2(f.x, f.z)
	var into := fwd.dot(out)
	var first_touch := not rider.has_meta("on_edge")
	rider.set_meta("on_edge", true)
	if into <= 0.0:
		return true
	# A lo largo de la corchera, para el lado que más lo acerca a su próximo
	# control (si da parecido, para el lado al que iba), apenas hacia adentro.
	var along := Vector2(-out.y, out.x)
	if along.dot(fwd) < 0.0:
		along = -along
	var dir := (_along_edge(rider, out, along) - out * EDGE_INWARD).normalized()
	rider.heading = atan2(-dir.x, -dir.y)
	if first_touch:
		rider.speed *= 1.0 - EDGE_SPEED_LOSS * into
		var bounce := -out * rider.speed * into * EDGE_BOUNCE
		rider.shove += Vector3(bounce.x, 0.0, bounce.y)
	return true


## Devuelve `p` metido adentro del borde: le saca SOLO lo que se pasó hacia
## afuera (de costado) y le deja todo el avance a lo largo de la pista.
## Antes lo ponía en el punto del borde que daba la proyección; del lado de
## afuera de un quiebre del camino todos los puntos cercanos se proyectan al
## mismo punto, así que cada cuadro volvía al mismo lugar: quedaba trabado
## contra las boyas aunque fuera a fondo y con turbo (mapa Tropical).
static func edge_clamp(t: TrackSpace, p: Vector3, loc: Vector3, limit: float) -> Vector3:
	var route := int(loc.z)
	var lat := clampf(loc.y, -limit, limit)
	var edge := t.position_on(route, loc.x, lat)
	var center := t.position_on(route, loc.x, 0.0)
	var out := Vector2(edge.x - center.x, edge.z - center.z)
	if out.length_squared() < 0.0001:
		return Vector3(edge.x, p.y, edge.z)
	# edge - center ya apunta hacia afuera de ese lado (el lateral tiene signo).
	out = out.normalized()
	var past := Vector2(p.x - edge.x, p.z - edge.z).dot(out)
	var q := p if past <= 0.0 else Vector3(p.x - out.x * past, p.y, p.z - out.y * past)
	# Seguro: si en un quiebre del camino igual quedó afuera, al borde sí o sí.
	# Nunca se atraviesan las boyas (si ahí se traba, lo destraba _unstick).
	var again := t.locate_route(q)
	if absf(again.y) > limit + 0.2:
		var e := t.position_on(int(again.z), again.x, clampf(again.y, -limit, limit))
		q = Vector3(e.x, p.y, e.z)
	return q


## Seguro contra trabarse en la corchera: si pegado al borde casi no avanza en
## el sentido de la carrera durante EDGE_STUCK_TIME, lo mete hacia adentro y lo
## pone mirando hacia donde sigue la pista. Ningún borde puede dejarlo quieto.
const EDGE_STUCK_TIME := 0.2
const EDGE_STUCK_MIN_SPEED := 2.0


func _unstick(rider: Rider, loc: Vector2, route: int, limit: float, aim: Variant = null) -> void:
	if rider.is_fallen() or rider.speed < EDGE_STUCK_MIN_SPEED:
		return
	var now := Vector2(rider.position.x, rider.position.z)
	var frame := Engine.get_physics_frames()
	var info: Array = rider.get_meta("edge_stuck", [now, 0.0, frame - 1])
	# Si el último toque no fue el cuadro anterior, empieza a contar de nuevo.
	if int(info[2]) != frame - 1:
		info = [now, 0.0, frame - 1]
	var last: Vector2 = info[0]
	var stuck: float = info[1]
	var go := aim_dir(aim if aim is Vector4 else Vector4(loc.x, loc.y, route, 1.0))
	var along := (now - last).dot(go)
	var dt := get_physics_process_delta_time()
	# Casi no se mueve a lo largo de la pista (ni para adelante ni para atrás,
	# así ir al revés pegado al borde no cuenta): está trabado.
	if absf(along) < rider.speed * dt * 0.25:
		stuck += dt
	else:
		stuck = 0.0
	if stuck >= EDGE_STUCK_TIME:
		# Adentro del camino donde está, un poco más allá hacia donde tiene
		# que ir (ese camino puede ir al revés que su tramo), y mirando para ahí.
		var t3 := track.tangent_on(route, loc.x)
		var sense := 1.0 if Vector2(t3.x, t3.z).dot(go) >= 0.0 else -1.0
		var inside := signf(loc.y) * (limit - 2.5)
		var ahead := rider.speed * dt * 3.0 / maxf(track.length() / TAU, 1.0)
		var p := track.position_on(route, loc.x + ahead * sense, inside)
		rider.position.x = p.x
		rider.position.z = p.z
		rider.heading = atan2(-go.x, -go.y)
		stuck = 0.0
		now = Vector2(p.x, p.z)
	rider.set_meta("edge_stuck", [now, stuck, frame])


## Choque: se cae, queda fuera del obstáculo y mirando en el sentido de la
## carrera (para no volver a chocarlo apenas se levanta). Lo usan también las
## piezas que se chocan (una isla tropical).
func crash(rider: Rider, safe_position: Vector3) -> void:
	_crash(rider, safe_position)


## Seguro: un choque nunca lleva al surfista a más de MAX_CRASH_SHIFT metros
## de donde estaba (el lugar "afuera" de una roca o de la orilla queda siempre
## cerca). Si da más lejos, algo salió mal: no cuenta como choque.
const MAX_CRASH_SHIFT := 10.0


## `at`: dónde iba (aim_for) antes del choque; si se da, queda mirando hacia
## donde sigue ese camino (y no el más cercano al lugar nuevo). Si no, hacia
## donde tiene que ir desde el lugar nuevo.
func _crash(rider: Rider, safe_position: Vector3, at: Variant = null) -> void:
	var shift := Vector2(safe_position.x - rider.position.x, safe_position.z - rider.position.z).length()
	if shift > MAX_CRASH_SHIFT:
		push_warning("choque ignorado: lo mandaba %.0f m lejos" % shift)
		return
	rider.crash(safe_position)
	var aim: Vector4 = at if at is Vector4 else aim_for(rider, rider.position)
	var go := aim_dir(aim)
	rider.heading = atan2(-go.x, -go.y)


## La carrera (el RaceManager), buscada a lo sumo una vez por cuadro. null en
## el modo de trucos (no hay).
func _race_manager() -> Node:
	if not is_instance_valid(_race) and _race_looked != Engine.get_physics_frames() and is_inside_tree():
		_race_looked = Engine.get_physics_frames()
		_race = get_tree().get_first_node_in_group("race_manager")
	return _race if is_instance_valid(_race) else null


## Hacia dónde tiene que ir `rider` estando en `p` (ver RaceManager.aim_for):
## Vector4(ángulo, lateral, ruta, sentido). Sin carrera (o en la demo de
## trucos), el camino más cercano hacia adelante.
func aim_for(rider: Rider, p: Vector3) -> Vector4:
	var race := _race_manager()
	if race != null and race.has_method("aim_for"):
		return race.aim_for(rider, p)
	var g := track.locate_route(p)
	return Vector4(g.x, g.y, g.z, 1.0)


## La dirección (en el plano, normalizada) de un aim_for: la de la pista en ese
## lugar, en ese sentido.
func aim_dir(aim: Vector4) -> Vector2:
	var t := track.tangent_on(int(aim.z), aim.x)
	return Vector2(t.x, t.z).normalized() * aim.w


## Al lado de la roca, hacia adentro o afuera de la pista (del lado donde estaba
## el Rider). Así, al seguir en el sentido de la carrera, se aleja de la roca.
## "De costado" según el camino por el que va (`at`, de locate_route): donde
## dos caminos se cruzan, el costado de uno es el adelante del otro, y lo
## dejaba justo detrás de la roca y mirándola. Al levantarse la volvía a
## chocar, una y otra vez (un bot quedó así 8 s en el Amazonas).
func _safe_position_beside(rock: Rock, rider: Rider, at: Vector4) -> Vector3:
	var loc := at
	var side_dir := track.position_on(int(loc.z), loc.x, 1.0) - track.position_on(int(loc.z), loc.x, 0.0)
	var radial := Vector2(side_dir.x, side_dir.z).normalized()
	var rel := Vector2(rider.position.x - rock.position.x, rider.position.z - rock.position.z)
	var side := 1.0 if rel.dot(radial) >= 0.0 else -1.0
	var p := Vector2(rock.position.x, rock.position.z) + radial * side * (rock.radius + 2.0)
	return Vector3(p.x, rider.position.y, p.y)






## Alrededor de cada arco que se choca, las olas grandes se apagan (y no nacen):
## adentro del hueco del arco ninguna ola levanta al surfista contra el techo.
## Cada zona: (x, z del centro, radio quieto, radio desde donde están enteras).
## Quietas en el hueco (el centro por donde se pasa, más CALM_MARGIN m, y todo
## el largo del arco) y enteras CALM_FADE m más allá; van al agua como una
## construcción más (Water.add_calm, como la tribuna). Chicas a propósito: las
## olas son lo que hace divertida la carrera.
const CALM_MARGIN := 0.75
const CALM_FADE := 4.0


## Los arcos que parten las olas, en el orden de Water.breakers.
var _breaker_rings: Array[NitroRing] = []


## Una ola grande llegó a un arco: se deshace contra él (espuma que salpica).
func _on_swell_broke(index: int, swell: Swell) -> void:
	if index >= _breaker_rings.size():
		return
	var ring := _breaker_rings[index]
	if is_instance_valid(ring) and ring.visible and ring.look:
		ring.look.wave_splash(swell.direction, swell.amplitude)


func calm_zones() -> Array[Vector4]:
	var out: Array[Vector4] = []
	for ring in rings:
		if ring.solid_half_width() <= 0.0:
			continue
		var r0 := maxf(ring.catch_radius(), ring.solid_half_depth()) + CALM_MARGIN
		out.append(Vector4(ring.position.x, ring.position.z, r0, r0 + CALM_FADE))
	return out


## Cayendo arriba de un arco (en el aire y bien arriba del agua, tocándolo
## desde arriba: ver RingLook.top_above) no se cae: rebota hacia adelante (el
## sentido de la carrera) y arriba, con motivación. Devuelve true si rebotó.
func _bounce_off_top(ring: NitroRing, rider: Rider, at: Vector4) -> bool:
	if ring.look == null or rider.grounded:
		return false
	if rider.position.y - _water_height(rider.position.x, rider.position.z) < ARCH_TOP_MIN:
		return false
	var top := ring.look.top_above(rider.position)
	if is_nan(top):
		return false
	rider.arch_bounce(top, aim_dir(at))
	return true


## Cuánto arriba del agua (m) tienen que estar los pies para rebotar en un arco
## (más abajo, contra la base o una islita, se choca como siempre).
const ARCH_TOP_MIN := 1.5


## Después de chocar un arco: pasando el arco hacia donde va el Rider en la
## carrera (`at`, ver aim_for), en el mismo costado. Así, al levantarse, ya lo
## dejó atrás y no lo vuelve a chocar. No sirve hacia donde mira el arco: en una
## pista de ida y vuelta se lo pasa en los dos sentidos.
func _safe_position_past(ring: NitroRing, rider: Rider, at: Vector4) -> Vector3:
	var fwd := aim_dir(at)
	var rel := Vector2(rider.position.x - ring.position.x, rider.position.z - ring.position.z)
	var move := ring.solid_half_depth() + 2.0 - rel.dot(fwd)
	return Vector3(rider.position.x + fwd.x * move, rider.position.y, rider.position.z + fwd.y * move)


## Caído o acostado en la tabla (subiéndose, remando): no se choca, pero
## tampoco atraviesa nada.
static func _down_in_water(rider: Rider) -> bool:
	return rider.is_fallen() or rider.state_machine.current_name == &"paddling"


## Si quedó adentro de una roca o de lo sólido de un arco, lo saca al punto
## libre más cercano: contra el borde. Como se mueve hacia adelante y lo saca
## cada vez, resbala por el costado (puede rodearlo).
func _keep_out_of_obstacles(rider: Rider) -> void:
	for rock in rocks:
		if rock.visible and rock.is_hitting(rider, _water):
			var out := rock.edge_position_for(rider)
			rider.position.x = out.x
			rider.position.z = out.z
	for ring in rings:
		if ring.visible and ring.is_hitting(rider):
			var out := ring.free_position_near(rider.position)
			rider.position.x = out.x
			rider.position.z = out.z


## Zona sin obstáculos alrededor de la salida.
func in_start_zone(angle: float) -> bool:
	return angle > start_clear_from and angle < start_clear_to










func _water_height(x: float, z: float) -> float:
	return _water.height_at(x, z) if _water else 0.0
