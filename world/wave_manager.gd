class_name WaveManager
extends Node
## Maneja las olas grandes según el modo (GameSettings.WaveMode):
## - SURGES: hace aparecer olas grandes al azar alrededor del jugador. Nunca
##   aparecen encima del jugador: nacen lejos de él y crecen de a poco.
## - CONSTANT_LEFT: una ola constante a la izquierda (lado de afuera de la
##   pista), con picos que vienen de frente. No aparecen otras olas grandes.

@export var enabled: bool = true
## 0 = distinto cada partida.
@export var random_seed: int = 0
@export var spawn_interval_min: float = 1.5
@export var spawn_interval_max: float = 3.5
## Distancia al jugador a la que pueden nacer (m).
@export var spawn_distance_min: float = 30.0
@export var spawn_distance_max: float = 70.0
## Distancia mínima entre el jugador y cualquier parte de la ola al nacer (m).
@export var clearance: float = 12.0
@export var amplitude_min: float = 2.5
@export var amplitude_max: float = 4.0
## Probabilidad de que la ola nazca adelante del jugador (por la pista) y venga
## de frente hacia él: lo mejor para usarla de rampa y hacer trucos.
@export_range(0.0, 1.0) var incoming_chance: float = 0.75
## Distancia por la pista a la que nacen las olas que vienen de frente (m).
@export var incoming_distance_min: float = 40.0
@export var incoming_distance_max: float = 75.0
## Ola constante: a cuántos metros del centro de la pista va la cresta
## (+ = hacia afuera, que es la izquierda de quien corre).
@export var constant_lateral: float = 12.0

## Cada cuánto se revisa que cada jugador tenga una ola grande viniendo (s).
@export var ensure_interval: float = 0.4
## Tramo adelante (por la pista, m) en el que siempre tiene que haber una ola.
@export var ahead_min: float = 10.0
@export var ahead_max: float = 95.0

var mode: GameSettings.WaveMode = GameSettings.WaveMode.SURGES
## Modo trucos (ver TrickAttack): las olas nacen alrededor del surfista, en
## cualquier dirección (no vienen hacia él: hay que buscarlas), cada una de un
## tamaño (TRICK_SIZES, todos mezclados), y cada tanto una ola de borde
## (`spawn_lip_wave`).
var trick_mode: bool = false
## Modo trucos: tamaños de ola [altura mínima, máxima (m), probabilidad].
const TRICK_SIZES := [[4.0, 5.0, 0.5], [6.0, 8.0, 0.35], [10.0, 13.0, 0.15]]
## Modo trucos: a qué distancia del surfista nacen (m).
const TRICK_SPAWN_DISTANCE := Vector2(20.0, 60.0)
## Modo trucos: lo mínimo (m) entre el surfista y cualquier parte de una ola
## que nace (contando su ancho).
const TRICK_CLEARANCE := 6.0
## Ola de borde: altura (m), mitad del largo de la cresta (m), velocidad (m/s)
## y cuánto dura si nadie la usa (s). Larga y alta: se reconoce de lejos.
const LIP_AMPLITUDE := 7.0
const LIP_HALF_LENGTH := 75.0
const LIP_SPEED := 3.5
const LIP_LIFETIME := 30.0
const LIP_SPAWN_DISTANCE := Vector2(55.0, 95.0)
## Modo libre: multiplica la altura de las olas nuevas (0 = no aparecen olas
## grandes; 1 = como en una carrera).
var amplitude_scale: float = 1.0
var _target_scale: float = 1.0
## Qué tan rápido cambia la altura de las olas (escala por segundo).
const SCALE_RATE := 0.35
var _ensure_timer: float = 0.0

var _rng := RandomNumberGenerator.new()
var _timer: float = 1.0
var _water: Water
## Contrarreloj: el mar tiene su propio reloj (el de la carrera) y es igual en
## todos los intentos (ver FixedSea). Así los tiempos se pueden comparar y el
## fantasma salta olas que están de verdad. Se ponen en el agua las olas del
## mar más cercanas al corredor (hasta Water.MAX_SWELLS).
var fixed_waves: bool = false
## Versión de las olas de la contrarreloj: si cambia la forma de armarlas, los
## récords hechos con las de antes quedan archivados (ver TimeTrial._version).
## 2: las series que salían cuando llegaba el corredor; 3: el mar con reloj.
const FIXED_VERSION := 3
## El mar de la contrarreloj (se arma con el mapa, al empezar).
var sea: FixedSea
## Las olas del mar que están en el agua: id (ver FixedSea.waves_at) -> Swell.
var _sea_swells: Dictionary = {}
## Cuánto se ve cada una (0..1): las que entran lejos a mitad de su vida van
## apareciendo de a poco; las demás, enteras.
var _sea_fade: Dictionary = {}
var _sea_started := false
## Qué olas del mar se ponen en el agua: las que están a menos de SEA_AHEAD m
## del corredor (se ven hasta ~320 m, con bruma desde ~170); si son más de las
## que entran, las más cercanas. Las que quedan más de SEA_BEHIND m detrás de
## donde mira (no se ven) cuentan como SEA_BEHIND_PENALTY m más lejos.
const SEA_AHEAD := 300.0
const SEA_BEHIND := 30.0
const SEA_BEHIND_PENALTY := 150.0
## Una ola que entra al agua a mitad de su vida y lejos (más de SEA_FADE_FROM
## m, en la bruma) aparece de a poco, en SEA_FADE_IN s: nunca de golpe.
const SEA_FADE_FROM := 150.0
const SEA_FADE_IN := 1.0
## Una ola que deja de estar entre las más cercanas se va achicando en esto (s).
const SEA_FADE_OUT := 2.5
## Las olas del mar que tendrían que estar en el agua pero esperan lugar
## (otra se está yendo): id -> true. Al entrar, aparecen de a poco.
var _sea_waiting: Dictionary = {}
## Las que salieron y se están yendo (achicándose): id -> Swell.
var _sea_leaving: Dictionary = {}


func _ready() -> void:
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	_water = GameSession.find_in_scene(self, "water") as Water
	GameSettings.load_settings()
	set_mode(GameSettings.wave_mode)


## Cambia el modo de olas (saca las olas del modo anterior).
func set_mode(new_mode: GameSettings.WaveMode) -> void:
	mode = new_mode
	if _water == null:
		return
	_water.clear_swells()
	# La ola constante da la vuelta a la isla: solo existe en el mapa Isla.
	var course := GameSession.find_in_scene(self, "course") as Course
	if course and course.track is PathTrack and mode == GameSettings.WaveMode.CONSTANT_LEFT:
		mode = GameSettings.WaveMode.SURGES
	if mode == GameSettings.WaveMode.CONSTANT_LEFT:
		_water.set_ring_wave(make_ring_wave())
	else:
		_water.set_ring_wave(null)


## Modo libre: cambia la altura de las olas. Va de a poco (las que ya están
## crecen o se achican durante un par de segundos); con 0 se van todas.
## Con `instant`, sin transición (al arrancar el modo libre en el nivel guardado).
func set_amplitude_scale(value: float, instant: bool = false) -> void:
	_target_scale = maxf(value, 0.0)
	if instant:
		amplitude_scale = _target_scale


## Altura a la que van las olas (modo libre).
func target_scale() -> float:
	return _target_scale


func _ramp_scale(delta: float) -> void:
	if is_equal_approx(amplitude_scale, _target_scale):
		return
	var next := move_toward(amplitude_scale, _target_scale, SCALE_RATE * delta)
	if _water:
		for s in _water.swells:
			if next <= 0.0:
				s.retire()
			elif amplitude_scale > 0.0:
				var k := next / amplitude_scale
				s.max_amplitude *= k
				s.width *= k
	amplitude_scale = next
	_ensure_timer = 0.0


## La ola constante, alrededor de la isla por el lado de afuera de la pista.
func make_ring_wave() -> RingWave:
	var rw := RingWave.new()
	var course := GameSession.find_in_scene(self, "course") as Course
	if course:
		rw.center = course.track.center
		rw.radius = course.track.radius + constant_lateral
	return rw


## En pasos fijos: cuándo y dónde nacen las olas no depende de los FPS.
func _physics_process(delta: float) -> void:
	_ramp_scale(delta)
	if not enabled or _water == null or mode != GameSettings.WaveMode.SURGES or amplitude_scale <= 0.0:
		return
	if fixed_waves:
		# (Sin sacar olas: cuánto vive cada una lo dice el reloj del mar.)
		_update_sea(delta)
		return
	_retire_passed()
	if trick_mode:
		_dissolve_collisions()
		# Mientras hay un tubo no nacen olas nuevas (se mezclarían con él).
		if not get_tree().get_nodes_in_group("tube_waves").is_empty():
			return
		_timer -= delta
		if _timer <= 0.0:
			_timer = _rng.randf_range(spawn_interval_min, spawn_interval_max)
			_free_slot()
			if _water.can_add_swell():
				var ts := _make_trick_swell()
				if ts:
					_water.add_swell(ts)
		return
	# Mientras hay una ola tubo no salen olas nuevas (se mezclarían con el tubo y
	# así se ve claro adónde ir).
	if not get_tree().get_nodes_in_group("tube_waves").is_empty():
		return
	# Recién largada: unos segundos de calma (si no, al estar todos juntos les
	# llegan varias olas seguidas antes de poder verlas).
	var race := GameSession.find_in_scene(self, "race_manager") as RaceManager
	if race and (race.state == RaceManager.State.COUNTDOWN or race.race_time < START_CALM):
		return
	# Nunca un rato largo sin olas: cada grupo de corredores (los que van a
	# menos de GROUP_DISTANCE entre sí) tiene que tener una viniendo. Los que
	# van juntos comparten las olas (no una por cada uno).
	_ensure_timer -= delta
	if _ensure_timer <= 0.0:
		_ensure_timer = ensure_interval
		var served: Array[Rider] = []
		for target in _targets():
			var grouped := false
			for other in served:
				if other.global_position.distance_to(target.global_position) < GROUP_DISTANCE:
					grouped = true
					break
			if grouped:
				continue
			served.append(target)
			if not has_wave_ahead(target):
				_free_slot()
				if _water.can_add_swell():
					var incoming := _make_incoming_retry(target)
					if incoming:
						_add_race_swell(incoming)
	# Además, olas al azar (más variedad), sin ocupar el último lugar: queda
	# para la que tiene que venir (si no, habría que esperar a que otra se
	# termine de ir para hacerle lugar).
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = _rng.randf_range(spawn_interval_min, spawn_interval_max)
	if _water.swells.size() < Water.MAX_SWELLS - 1:
		var s := make_swell()
		if s:
			_add_race_swell(s)


## Pone una ola de carrera en el agua: al irse se achica entera (Swell.shrinks).
func _add_race_swell(s: Swell) -> void:
	s.shrinks = true
	s.splits = true
	_water.add_swell(s)


## Contrarreloj: pone en el agua las olas del mar (FixedSea) más cercanas al
## corredor, tal como están en este momento del reloj de la carrera. Dónde
## está cada una no depende de dónde va el corredor (solo cuáles se ponen).
func _update_sea(delta: float) -> void:
	var course := GameSession.find_in_scene(self, "course") as Course
	var race := GameSession.find_in_scene(self, "race_manager") as RaceManager
	if course == null or race == null or race.racers.is_empty():
		return
	var track := course.track
	if sea == null:
		var lap_m := track.length()
		sea = FixedSea.build(course.map.id, lap_m, wrapf(RaceManager.START_ANGLE, 0.0, TAU) / TAU * lap_m)
		_sea_arches = _arches_on_track(track, lap_m, course.half_width)
	var t := race.clock()
	# El surfista de esta compu (online, los demás pueden ser de otras).
	var r := race.sea_focus()
	var me := Vector2(r.global_position.x, r.global_position.z)
	var f := r.forward()
	var look := Vector2(f.x, f.z).normalized()
	# Las vivas que se pueden ver, las más cercanas (en línea recta: en una
	# pista corta, una ola lejos por la pista puede estar al lado) primero; las
	# de atrás (no se ven), después. (Las que están por apagarse del todo, no:
	# el agua ya las saca.)
	var near: Array = []
	for w in sea.waves_at(t):
		if sea.life_left(w) <= 0.05:
			continue
		var pos := track.position_at(float(w[1]) / sea.lap_m * TAU, float(sea.slots[w[3]][2]))
		var rel := Vector2(pos.x, pos.z) - me
		var dist := rel.length()
		if dist > SEA_AHEAD:
			continue
		var key := dist if rel.dot(look) > -SEA_BEHIND else dist + SEA_BEHIND_PENALTY
		near.append([key, w, dist])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), Water.MAX_SWELLS))
	var keep := {}
	for e in near:
		keep[e[1][0]] = true
	# Las que salen no se sacan de golpe (de atrás también se ven: "Mirar
	# atrás", la vuelta en Ida y vuelta): se van achicando en SEA_FADE_OUT s,
	# siguiendo de largo (el agua las mueve). Mientras, ocupan su lugar.
	for id in _sea_swells.keys():
		if not keep.has(id):
			var gone: Swell = _sea_swells[id]
			if _water.swells.has(gone):
				gone.leave_within(SEA_FADE_OUT)
				_sea_leaving[id] = gone
			_sea_swells.erase(id)
			_sea_fade.erase(id)
	for id in _sea_leaving.keys():
		if not _water.swells.has(_sea_leaving[id]):
			_sea_leaving.erase(id)
	for e in near:
		var w: Array = e[1]
		var id: Vector2i = w[0]
		var s: Swell = _sea_swells.get(id)
		if s == null or not _water.swells.has(s):
			# Si no hay lugar (otra se está yendo), o es una que se está yendo
			# y vuelve a estar entre las cercanas (no se la duplica), espera.
			if not _water.can_add_swell() or _sea_leaving.has(id):
				_sea_waiting[id] = true
				continue
			s = Swell.new()
			s.shrinks = true
			_sea_swells[id] = s
			# Entra lejos y ya crecida (se acercó, o se hizo lugar), o tuvo que
			# esperar: de a poco.
			var grown := float(w[2]) > FixedSea.GROW
			var late := _sea_started and ((grown and float(e[2]) > SEA_FADE_FROM) or _sea_waiting.has(id))
			_sea_fade[id] = 0.0 if late else 1.0
			_sea_waiting.erase(id)
			_water.add_swell(s)
		_sea_fade[id] = minf(float(_sea_fade[id]) + delta / SEA_FADE_IN, 1.0)
		_place_sea_swell(s, w, track, course.half_width, float(_sea_fade[id]))
	for id in _sea_waiting.keys():
		if not keep.has(id):
			_sea_waiting.erase(id)
	_sea_started = true


## Pone la ola `w` del mar (ver FixedSea.waves_at) como está ahora: sobre la
## pista (con su lateral), viniendo de frente a los corredores, con su edad.
func _place_sea_swell(s: Swell, w: Array, track: TrackSpace, half_width: float, fade: float) -> void:
	var slot: Array = sea.slots[w[3]]
	var angle := float(w[1]) / sea.lap_m * TAU
	var pos := track.position_at(angle, float(slot[2]))
	var tangent := track.tangent_at(angle)
	s.center = Vector2(pos.x, pos.z)
	s.direction = -Vector2(tangent.x, tangent.z).normalized().rotated(float(slot[5]))
	s.speed = FixedSea.SPEED
	s.max_amplitude = float(slot[1]) * fade
	s.set_full_size(float(slot[1]) * float(slot[3]), half_width + 10.0)
	s.lifetime = float(slot[4])
	s.grow_time = FixedSea.GROW
	s.fade_time = FixedSea.FADE
	s.age = float(w[2])
	_sea_cuts(s, w, track)
	# La altura según la edad (sin moverla: el agua la mueve en cada paso).
	s.update(0.0)


## Contrarreloj: dónde está cada arco que parte las olas (Water.breakers) por la
## pista: [cuál, metro de la vuelta, lateral], uno por cada vez que la pista
## pasa por ahí (en Ida y vuelta, de ida y de vuelta).
var _sea_arches: Array = []


func _arches_on_track(track: TrackSpace, lap_m: float, half_width: float) -> Array:
	var out: Array = []
	for i in _water.breakers.size():
		var b := _water.breakers[i]
		var p := Vector3(b.x, 0.0, b.y)
		for a in track.angles_near(p, half_width + 2.0):
			var mid := track.position_at(a, 0.0)
			var side := track.position_at(a, 1.0) - mid
			var lateral := Vector2(p.x - mid.x, p.z - mid.z).dot(Vector2(side.x, side.z).normalized())
			out.append([i, fposmod(a / TAU * lap_m, lap_m), lateral])
	return out


## Contrarreloj: los arcos que ya alcanzó la ola `w` del mar (ver
## Water._split_swells), según el reloj: como las olas, los cortes son iguales en
## todos los intentos (y en el mar del fantasma).
func _sea_cuts(s: Swell, w: Array, track: TrackSpace) -> void:
	var slot: Array = sea.slots[w[3]]
	var angle := float(w[1]) / sea.lap_m * TAU
	var mid := track.position_at(angle, 0.0)
	var side := track.position_at(angle, 1.0) - mid
	# Un metro hacia el costado de la pista, cuánto es a lo ancho de la ola.
	var across := Vector2(-s.direction.y, s.direction.x).dot(Vector2(side.x, side.z).normalized())
	var age := float(w[2])
	var ids: Array[int] = []
	for arch in _sea_arches:
		var b := _water.breakers[int(arch[0])]
		var reach := s.width * Water.BREAK_LEAD + b.w
		# Cuánto le falta a la ola (que va hacia atrás en la pista) para llegar al arco.
		var d := sea.ahead_of(float(arch[1]), float(w[1]), FixedSea.SPEED * FixedSea.LIFE.y + reach)
		if d > reach or d + FixedSea.SPEED * age < -(s.width * 2.0 + b.w):
			continue
		var gw := (float(arch[2]) - float(slot[2])) * across
		if absf(gw) > s.half_length + b.z or ids.has(int(arch[0])):
			continue
		ids.append(int(arch[0]))
		s.hit_breaker(int(arch[0]), gw, b.z - Water.BREAK_INSIDE, maxf(age - (reach - d) / FixedSea.SPEED, 0.0))
	s.keep_hits(ids)


## Corredores a los que se les garantizan olas: todos, personas y bots (antes
## solo las personas, y los bots que quedaban lejos no tenían ninguna ola:
## no saltaban, no juntaban nitro y quedaban muy atrás).
func _targets() -> Array[Rider]:
	var everyone: Array[Rider] = []
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r and not r.race_finished:
			everyone.append(r)
	return everyone


## Dirección de la pista donde está el corredor (o su frente, si no hay pista).
func _track_dir(r: Rider) -> Vector2:
	var course := GameSession.find_in_scene(self, "course") as Course
	if course:
		var loc := course.track.locate_route(r.global_position)
		var t := course.track.tangent_on(int(loc.z), loc.x)
		return Vector2(t.x, t.z).normalized()
	var f := r.forward()
	return Vector2(f.x, f.z).normalized()


## true si hay una ola grande (que no se está yendo) adelante del corredor.
func has_wave_ahead(r: Rider) -> bool:
	var pos := Vector2(r.global_position.x, r.global_position.z)
	var dir := _track_dir(r)
	var side := Vector2(-dir.y, dir.x)
	for s in _water.swells:
		if s.max_amplitude < amplitude_min * amplitude_scale * 0.9 or s.lifetime - s.age < 3.0:
			continue
		var rel := s.center - pos
		var along := rel.dot(dir)
		if along > ahead_min and along < ahead_max and absf(rel.dot(side)) < s.half_length + 4.0:
			return true
	return false


## Las olas que ya no le sirven a nadie se van (dejan lugar a nuevas): en las
## carreras, achicándose (ver Swell.shrinks).
## Una ola sirve si algún corredor la tiene adelante y cerca, o si alguna
## persona la puede estar viendo (así nunca se ve desaparecer una ola).
func _retire_passed() -> void:
	var targets := _targets()
	if targets.is_empty():
		return
	var points: Array[Vector2] = []
	var dirs: Array[Vector2] = []
	for t in targets:
		points.append(Vector2(t.global_position.x, t.global_position.z))
		dirs.append(_track_dir(t))
	for s in _water.swells:
		if s.keep or _seen_by_people(s):
			continue
		var useful := false
		for i in points.size():
			var rel := s.center - points[i]
			# Modo trucos: sirve si está cerca, de cualquier lado.
			if (trick_mode or rel.dot(dirs[i]) > -s.width * 3.0) and rel.length() < 160.0:
				useful = true
				break
		if not useful:
			s.retire()


## Distancia hasta la que una persona puede ver una ola (m): la cámara ve hasta
## ~320 m, con bruma desde ~170.
const SEEN_DISTANCE := 260.0
## Una ola a la que le queda menos que esto (s) ya casi no se ve.
const ALMOST_GONE := 0.8
## Desvanecido rápido (s) cuando hay que hacer lugar y todas se ven.
const QUICK_FADE := 1.5


## true si alguna persona (o la cámara de la demo) puede estar viendo la ola:
## la tiene adelante y no muy lejos (las de atrás no se ven).
func _seen_by_people(s: Swell) -> bool:
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r == null or not r.has_view:
			continue
		var p := Vector2(r.global_position.x, r.global_position.z)
		var rel := s.center - p
		# Adelante (donde mira la cámara) y dentro de lo que llega a verse.
		if rel.length() - s.half_length < SEEN_DISTANCE and rel.dot(_track_dir(r)) > -s.width * 3.0 - 8.0:
			return true
	return false


## Si no entra otra ola, hace lugar. En las carreras, nunca de golpe: aunque
## nadie la tenga adelante, una ola de atrás se ve con "Mirar atrás" o al dar
## la vuelta en Ida y vuelta. La menos útil se va achicando (en
## MAKE_ROOM_FADE s) y la nueva espera; si ya hay una yéndose, esa termina
## (a lo sumo en MAKE_ROOM_FADE s). En el modo trucos, como antes (ver
## _free_slot_tricks).
func _free_slot() -> void:
	if _water.can_add_swell() or _water.swells.is_empty():
		return
	if trick_mode:
		_free_slot_tricks()
		return
	var soonest: Swell = null
	var worst: Swell = null
	var worst_score := -INF
	for s in _water.swells:
		if s.keep:
			continue
		if s.is_leaving():
			if soonest == null or s.lifetime - s.age < soonest.lifetime - soonest.age:
				soonest = s
			continue
		# La más vieja y más baja; mejor una que nadie tenga adelante.
		var score := s.age - s.amplitude + (0.0 if _seen_by_people(s) else 1000.0)
		if score > worst_score:
			worst_score = score
			worst = s
	if soonest:
		soonest.leave_within(MAKE_ROOM_FADE)
	elif worst:
		worst.leave_within(MAKE_ROOM_FADE)


## En cuánto se va (achicándose) una ola cuando hay que hacer lugar (s).
const MAKE_ROOM_FADE := 2.0


## Modo trucos: si no entra otra ola, saca la menos útil que nadie esté viendo
## (la que ya se está yendo, o la más vieja). Si todas se ven, no saca ninguna
## de golpe: la menos útil empieza a desvanecerse y la nueva espera.
func _free_slot_tricks() -> void:
	var worst: Swell = null
	var worst_score := -INF
	var worst_seen: Swell = null
	var worst_seen_score := -INF
	for s in _water.swells:
		if s.keep:
			continue
		var leaving := s.lifetime - s.age < s.fade_time + 0.1
		var score := s.age + (1000.0 if leaving else 0.0) - s.amplitude
		if _seen_by_people(s):
			if score > worst_seen_score:
				worst_seen_score = score
				worst_seen = s
		elif score > worst_score:
			worst_score = score
			worst = s
	if worst:
		_water.swells.erase(worst)
		return
	# Todas se ven: sale una que ya casi terminó de desvanecerse (no se nota);
	# si no hay, la menos útil se desvanece rápido (nunca de golpe).
	for sw in _water.swells:
		if not sw.keep and sw.lifetime - sw.age < ALMOST_GONE:
			_water.swells.erase(sw)
			return
	if worst_seen:
		worst_seen.fade_time = minf(worst_seen.fade_time, QUICK_FADE)
		worst_seen.retire()


## Corredores a menos de esto (m) comparten las olas.
const GROUP_DISTANCE := 35.0
## Distancia mínima (m) entre una ola nueva y las que ya hay: siempre se llega a
## ver la siguiente antes de que llegue.
const MIN_WAVE_GAP := 30.0
## Segundos de calma (sin olas grandes nuevas) al largar.
const START_CALM := 3.0


## true si la ola nueva queda lejos de las que ya hay.
func _spaced(s: Swell) -> bool:
	for other in _water.swells:
		if other.lifetime - other.age < other.fade_time:
			continue
		if other.center.distance_to(s.center) < MIN_WAVE_GAP:
			return false
	return true


## Ola de frente, probando a varias distancias (puede caer cerca de una isla).
func _make_incoming_retry(target: Rider) -> Swell:
	var player := Vector2(target.global_position.x, target.global_position.z)
	for attempt in 5:
		var s := _make_incoming(target, player)
		if s:
			return s
	return null


## Elige al azar un corredor (persona o bot, de los que siguen corriendo)
## alrededor del cual crear la ola: así todos tienen las mismas olas.
func _pick_target() -> Rider:
	var racing: Array[Rider] = []
	var everyone: Array[Rider] = []
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r:
			everyone.append(r)
			if not r.race_finished:
				racing.append(r)
	var pool := racing if not racing.is_empty() else everyone
	if pool.is_empty():
		return null
	return pool[_rng.randi() % pool.size()]


## Crea una ola en una posición válida (o null si no encontró lugar).
func make_swell() -> Swell:
	var target := _pick_target()
	if target == null:
		return null
	var player := Vector2(target.global_position.x, target.global_position.z)
	var f := target.forward()
	var forward := Vector2(f.x, f.z)
	if _rng.randf() < incoming_chance:
		var incoming := _make_incoming(target, player)
		if incoming:
			return incoming
	# En pistas angostas, la cresta más corta (la de una pista de 40 m, igual).
	var course := GameSession.find_in_scene(self, "course") as Course
	var narrow := clampf(course.half_width / 20.0, 0.6, 1.0) if course else 1.0
	for attempt in 12:
		var s := Swell.new()
		# Más seguido adelante del jugador, para que las vea venir.
		var angle := _rng.randf_range(-1.6, 1.6)
		var dist := _rng.randf_range(spawn_distance_min, spawn_distance_max)
		s.center = player + forward.rotated(angle) * dist
		# Avanza más o menos hacia el jugador.
		s.direction = (player - s.center).normalized().rotated(_rng.randf_range(-0.8, 0.8))
		s.speed = _rng.randf_range(2.5, 5.0)
		s.max_amplitude = _rng.randf_range(amplitude_min, amplitude_max) * amplitude_scale
		# Más alta = más ancha, para que se pueda subir.
		s.width = s.max_amplitude * _rng.randf_range(1.6, 2.0)
		s.half_length = _rng.randf_range(22.0, 40.0) * narrow
		s.lifetime = _rng.randf_range(22.0, 32.0)
		s.grow_time = 3.0
		s.fade_time = 4.0
		if is_clear_of(s, player) and _far_from_island(s) and _spaced(s):
			return s
	# Alrededor no hubo lugar (mucha tierra: un río, pasos angostos): sobre la pista.
	return _make_on_track(target)


## Ola al azar sobre la pista, adelante del corredor, que viene hacia él de
## frente o en diagonal, con la cresta del ancho de la pista. Para cuando
## alrededor hay mucha tierra (un río) y las olas al azar no encuentran lugar
## en otro lado.
func _make_on_track(target: Rider) -> Swell:
	var course := GameSession.find_in_scene(self, "course") as Course
	if course == null:
		return null
	var track := course.track
	var player := Vector2(target.global_position.x, target.global_position.z)
	var loc := track.locate_route(target.global_position)
	var route := int(loc.z)
	var limit := _center_limit(course)
	for attempt in 8:
		var at := loc.x + _rng.randf_range(spawn_distance_min, spawn_distance_max) / maxf(track.radius, 10.0)
		var pos := track.position_on(route, at, _rng.randf_range(-limit, limit))
		var t := track.tangent_on(route, at)
		var s := Swell.new()
		s.center = Vector2(pos.x, pos.z)
		s.direction = -Vector2(t.x, t.z).normalized().rotated(_rng.randf_range(-0.5, 0.5))
		s.speed = _rng.randf_range(2.5, 5.0)
		s.max_amplitude = _rng.randf_range(amplitude_min, amplitude_max) * amplitude_scale
		s.width = s.max_amplitude * _rng.randf_range(1.6, 2.0)
		s.half_length = course.half_width + _rng.randf_range(4.0, 10.0)
		s.lifetime = _rng.randf_range(22.0, 32.0)
		s.grow_time = 3.0
		s.fade_time = 4.0
		if is_clear_of(s, player) and _far_from_island(s) and _spaced(s):
			return s
	return null


## Hasta dónde se puede correr del centro de la pista el medio de una ola que
## nace sobre ella (m): sobre el agua de la pista, lejos de la orilla (la cresta
## igual cruza todo el ancho).
static func _center_limit(course: Course) -> float:
	return maxf(course.half_width - 8.0, course.half_width * 0.5)


## Ola que nace adelante del jugador, siguiendo su camino (la pista o el camino
## alternativo por el que va), y viene de frente hacia él (cruza todo el ancho
## de la pista).
func _make_incoming(target: Rider, player: Vector2) -> Swell:
	var course := GameSession.find_in_scene(self, "course") as Course
	var s := Swell.new()
	var dist := _rng.randf_range(incoming_distance_min, incoming_distance_max)
	if course:
		var track := course.track
		var loc := track.locate_route(target.global_position)
		var lateral := loc.y
		var ahead_angle := loc.x + dist / maxf(track.radius + lateral, 10.0)
		var limit := _center_limit(course)
		var pos := track.position_on(int(loc.z), ahead_angle, clampf(lateral + _rng.randf_range(-4.0, 4.0), -limit, limit))
		var t := track.tangent_on(int(loc.z), ahead_angle)
		s.center = Vector2(pos.x, pos.z)
		s.direction = -Vector2(t.x, t.z).normalized().rotated(_rng.randf_range(-0.15, 0.15))
		s.half_length = course.half_width + 10.0
	else:
		var f := target.forward()
		s.center = player + Vector2(f.x, f.z) * dist
		s.direction = (player - s.center).normalized()
		s.half_length = 30.0
	s.speed = _rng.randf_range(4.0, 6.5)
	s.max_amplitude = _rng.randf_range(amplitude_min, amplitude_max) * amplitude_scale
	s.width = s.max_amplitude * _rng.randf_range(1.6, 2.0)
	s.lifetime = _rng.randf_range(18.0, 26.0)
	# Crece mientras se acerca (se ve venir) y rompe más o menos cuando llega.
	s.grow_time = 2.5
	s.fade_time = 4.0
	if is_clear_of(s, player) and _far_from_island(s) and _spaced(s):
		return s
	return null


## Una ola que viene de frente hacia `target`, naciendo `dist` m adelante por
## su camino y a su altura de la pista (el tutorial la pide para enseñar a
## saltar: ver TutorialDirector). Si ahí no entra (una isla, otra ola), prueba
## un poco más lejos. Devuelve la ola (o null si no hubo lugar).
func spawn_ahead(target: Rider, dist: float, amplitude: float = -1.0) -> Swell:
	var course := GameSession.find_in_scene(self, "course") as Course
	if course == null or _water == null or target == null:
		return null
	_free_slot()
	if not _water.can_add_swell():
		return null
	var track := course.track
	var player := Vector2(target.global_position.x, target.global_position.z)
	var loc := track.locate_route(target.global_position)
	var limit := _center_limit(course)
	for attempt in 6:
		var d := dist + attempt * 8.0
		var ahead_angle := loc.x + d / maxf(track.radius + loc.y, 10.0)
		var pos := track.position_on(int(loc.z), ahead_angle, clampf(loc.y, -limit, limit))
		var t := track.tangent_on(int(loc.z), ahead_angle)
		var s := Swell.new()
		s.center = Vector2(pos.x, pos.z)
		s.direction = -Vector2(t.x, t.z).normalized()
		s.half_length = course.half_width + 10.0
		s.speed = 4.5
		s.max_amplitude = amplitude if amplitude > 0.0 else amplitude_max
		s.width = s.max_amplitude * 1.8
		s.lifetime = 22.0
		s.grow_time = 2.0
		s.fade_time = 4.0
		if is_clear_of(s, player) and _far_from_island(s) and _spaced(s):
			_add_race_swell(s)
			return s
	return null


## Modo trucos: cuando dos olas se chocan (sus crestas se cruzan), las dos se
## empiezan a disolver (en COLLIDE_FADE segundos), en vez de sumarse en una
## masa de agua enorme. La que alguien está recorriendo (keep) aguanta.
const COLLIDE_FADE := 2.0


func _dissolve_collisions() -> void:
	var list := _water.swells
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a: Swell = list[i]
			var b: Swell = list[j]
			if a.amplitude <= 0.5 or b.amplitude <= 0.5:
				continue
			if not crests_touch(a, b):
				continue
			for s in [a, b]:
				if not s.keep and s.lifetime - s.age > COLLIDE_FADE:
					s.fade_time = COLLIDE_FADE
					s.retire()


## true si las crestas de dos olas se tocan (están más cerca que la mitad de
## lo que miden de ancho entre las dos).
static func crests_touch(a: Swell, b: Swell) -> bool:
	var pa := Vector2(-a.direction.y, a.direction.x) * (a.half_length - a.edge * 0.5)
	var pb := Vector2(-b.direction.y, b.direction.x) * (b.half_length - b.edge * 0.5)
	var ca := a.center + a.direction * a.crest_u()
	var cb := b.center + b.direction * b.crest_u()
	var pts := Geometry2D.get_closest_points_between_segments(ca - pa, ca + pa, cb - pb, cb + pb)
	return pts[0].distance_to(pts[1]) < (a.width + b.width) * 0.5


## Modo trucos: una ola de un tamaño al azar (TRICK_SIZES), alrededor de un
## surfista y avanzando para cualquier lado (no hacia él).
func _make_trick_swell() -> Swell:
	var target := _pick_target()
	if target == null:
		return null
	var player := Vector2(target.global_position.x, target.global_position.z)
	var amp := trick_amplitude(_rng.randf(), _rng.randf())
	for attempt in 16:
		var s := Swell.new()
		# Lo que se siente es lo que se ve (con olas tan altas el labio se nota).
		s.match_drawn = true
		var angle := _rng.randf() * TAU
		# Cerca; si no encuentra lugar, cada vez un poco más lejos.
		var far := TRICK_SPAWN_DISTANCE.y + attempt * 5.0
		var dist := _rng.randf_range(TRICK_SPAWN_DISTANCE.x, far)
		s.center = player + Vector2.RIGHT.rotated(angle) * dist
		s.direction = Vector2.RIGHT.rotated(_rng.randf() * TAU)
		s.speed = _rng.randf_range(3.0, 6.0)
		s.max_amplitude = amp * amplitude_scale
		s.width = s.max_amplitude * _rng.randf_range(1.6, 2.0)
		# Las más grandes, más largas.
		s.half_length = _rng.randf_range(20.0, 35.0) + amp * 1.5
		s.lifetime = _rng.randf_range(24.0, 34.0)
		s.grow_time = 3.0
		s.fade_time = 4.0
		if _trick_clear_of(s) and _far_from_island(s) and _spaced_trick(s):
			return s
	return null


## Modo trucos: la ola nace cerca, pero no encima de ningún surfista.
func _trick_clear_of(s: Swell) -> bool:
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r == null:
			continue
		var uw := s.local_coords(Vector2(r.global_position.x, r.global_position.z))
		var along := absf(uw.x) - s.width * 1.6
		var across := absf(uw.y) - s.half_length
		if along < TRICK_CLEARANCE and across < TRICK_CLEARANCE:
			return false
	return true


## Altura de una ola del modo trucos según dos números al azar (0..1): el
## primero elige el tamaño (chica, mediana o gigante), el segundo la altura
## dentro de ese tamaño.
static func trick_amplitude(pick: float, within: float) -> float:
	var acc := 0.0
	for size in TRICK_SIZES:
		acc += float(size[2])
		if pick <= acc:
			return lerpf(float(size[0]), float(size[1]), within)
	var last: Array = TRICK_SIZES[TRICK_SIZES.size() - 1]
	return lerpf(float(last[0]), float(last[1]), within)


## Modo trucos: lejos de las otras olas (las más grandes ocupan más lugar).
func _spaced_trick(s: Swell) -> bool:
	for other in _water.swells:
		if other.lifetime - other.age < other.fade_time:
			continue
		var gap := MIN_WAVE_GAP + (s.width + other.width) * 0.6
		if other.lip:
			gap = maxf(gap, other.half_length + s.width * 2.0)
		if other.center.distance_to(s.center) < gap:
			return false
		# Que no vayan a chocarse mientras duran (se disolverían las dos).
		if _will_collide(s, other):
			return false
	return true


## Cada cuánto (s) se mira hacia adelante si dos olas van a chocarse.
const COLLIDE_LOOK_STEP := 2.0


## true si `a` y `b`, avanzando como avanzan, se van a tocar mientras duren las dos.
func _will_collide(a: Swell, b: Swell) -> bool:
	var span := minf(a.lifetime - a.age, b.lifetime - b.age)
	var t := 0.0
	var ca := a.center
	var cb := b.center
	while t <= span:
		a.center = ca + a.direction * a.speed * t
		b.center = cb + b.direction * b.speed * t
		var touch := crests_touch(a, b)
		a.center = ca
		b.center = cb
		if touch:
			return true
		t += COLLIDE_LOOK_STEP
	return false


## Modo trucos: una ola de borde cerca de `near` (larga y alta; ver
## Swell.lip). Devuelve la ola, o null si no encontró lugar.
func spawn_lip_wave(near: Vector2) -> Swell:
	if _water == null:
		return null
	for attempt in 16:
		var s := Swell.new()
		s.lip = true
		s.match_drawn = true
		var angle := _rng.randf() * TAU
		s.center = near + Vector2.RIGHT.rotated(angle) * _rng.randf_range(LIP_SPAWN_DISTANCE.x, LIP_SPAWN_DISTANCE.y)
		s.direction = Vector2.RIGHT.rotated(_rng.randf() * TAU)
		s.speed = LIP_SPEED
		s.max_amplitude = LIP_AMPLITUDE
		s.width = LIP_AMPLITUDE * 1.5
		s.half_length = LIP_HALF_LENGTH
		s.lifetime = LIP_LIFETIME
		s.grow_time = 3.0
		s.fade_time = 3.0
		if not is_clear_of(s, near) or not _lip_far_from_island(s):
			continue
		# Hace lugar: saca las olas que quedan encima de la cresta.
		for other in _water.swells.duplicate():
			if other.keep:
				continue
			var uw := s.local_coords(other.center)
			if absf(uw.y) < s.half_length + other.half_length and absf(uw.x) < s.width * 3.0 + other.width * 3.0:
				other.fade_time = minf(other.fade_time, QUICK_FADE)
				other.retire()
		_free_slot()
		if not _water.can_add_swell():
			return null
		_water.add_swell(s)
		return s
	return null


## Toda la cresta de la ola de borde (y lo que recorre mientras dura) lejos de
## las islas.
func _lip_far_from_island(s: Swell) -> bool:
	if _water == null:
		return true
	var perp := Vector2(-s.direction.y, s.direction.x)
	var travel := s.speed * s.lifetime
	for k in 9:
		var w := lerpf(-s.half_length, s.half_length, k / 8.0)
		for t in [0.0, 0.5, 1.0]:
			var p: Vector2 = s.center + perp * w + s.direction * travel * t
			if _water.land_fade(p) < 0.999:
				return false
	return true


## true si el punto está lejos de la ola (ni encima ni pegado).
func is_clear_of(s: Swell, point: Vector2) -> bool:
	var uw := s.local_coords(point)
	var along := absf(uw.x) - s.width * 2.5
	var across := absf(uw.y) - s.half_length
	return along > clearance or across > clearance


## Que la ola no nazca pegada a la tierra (donde el agua ya apaga las olas
## grandes: ver Water.set_land).
func _far_from_island(s: Swell) -> bool:
	return _water == null or _water.land_fade(s.center) >= 0.999
