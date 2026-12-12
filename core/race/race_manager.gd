class_name RaceManager
extends GameSession
## La carrera (y la demo): cuenta regresiva, vueltas, posiciones, handicap,
## llegada y reinicio. Crea los corredores en la largada según su RaceConfig
## (lo común con el modo libre está en GameSession).
##
## El progreso de cada corredor es el ángulo recorrido alrededor de la isla,
## acumulado (si va para atrás, resta). Así no se puede hacer trampa dando la
## vuelta al revés, y el orden de carrera sale de comparar ese número.
##
## Con puntos de control en el mapa (CheckpointPiece), además hay que pasar por
## todos, en orden, para que la meta cuente la vuelta. El progreso no pasa del
## próximo control que falta (el que corta camino no adelanta) y al cruzar cada
## control queda justo en ese lugar de la vuelta.

signal countdown_tick(value: int)
signal race_started
signal lap_started(rider: Rider, lap: int)
signal racer_finished(rider: Rider, place: int)
signal race_finished(ranking: Array[Rider])
## Se descargó el registro de la carrera (dónde quedó).
signal record_downloaded(where: String)
## Pasó el punto de control número `number` (de `count`) de esta vuelta.
signal checkpoint_passed(rider: Rider, number: int, count: int)
## Cruzó la meta sin pasar por el punto de control número `number`: la vuelta
## no cuenta hasta que vuelva a pasar por ahí.
signal checkpoint_missed(rider: Rider, number: int)

enum State { COUNTDOWN, RACING, FINISHED }

## Un poco antes de la meta, para que la largada cuente como el inicio de la vuelta 1.
const START_ANGLE := -0.03
## Demo: segundos entre que termina una carrera y empieza la siguiente.
const DEMO_RESTART_DELAY := 6.0
## Separación lateral entre corredores en la largada (m).
const GRID_SPACING := 7.0
## En una pista angosta se larga más juntos, hasta esto (m); si así tampoco
## entran, en filas.
const GRID_MIN_SPACING := 5.0
## Distancia mínima de los de las puntas a la corchera (m).
const GRID_EDGE := 2.5
## Distancia entre filas (m).
const GRID_ROW_GAP := 7.0
## La meta con puntos de control: cuánto más allá de las corcheras se cuenta
## que la cruzó (m).
const FINISH_REACH_MARGIN := 3.0
## Con puntos de control (ver _segment_angle): cuánto de más se busca en cada
## punta del tramo (m) y cuánto antes de la meta se puede estar al largar (la
## grilla, en ángulo de la vuelta).
const SEGMENT_MARGIN := 20.0
const START_SLACK := 0.5
## La zona de cada control (ver _touches_zone): cuántos metros antes y después
## del control, cuánto más allá del borde de la pista, cada cuántos metros se
## mira el camino de un paso y hasta cuántas veces.
const ZONE_DEPTH := 4.0
const ZONE_SLACK := 3.0
const ZONE_STEP := 1.0
const ZONE_MAX_STEPS := 64
## Hasta cuánto más allá del borde de su tramo (m) se toma que sigue sobre él
## (ver aim_for): contra la corchera queda un poco afuera.
const OWN_TRACK_SLACK := 3.0
## Contra las boyas (ver edge_passes): cada cuántos metros se mira el tramo y
## hasta cuánto más allá del medio ancho se toma que una pasada está debajo.
const EDGE_PASS_STEP := 2.0
const EDGE_PASS_SLACK := 1.0
## Cuánto (m) se prueba moverse para ver qué lado lo acerca a su control (ver
## goal_gains).
const GOAL_PROBE := 3.0

## Los puntos de cada tramo (ver _tramo_samples).
var _tramo_cache := {}

@export var countdown_time: float = 3.0
@export var course_path: NodePath

var state: State = State.COUNTDOWN
## Handicap para los que van atrás (se puede apagar para comparar).
var catchup_enabled: bool = true
var course: Course
var race_time: float = 0.0
var finish_times: Dictionary = {}

var _progress: Dictionary = {}
var _last_angle: Dictionary = {}
## Puntos de control del mapa, en el orden de la carrera (vacío: no hay).
var _gates: Array[CheckpointPiece] = []
## La meta como línea a cruzar (con puntos de control): centro, dirección, alcance.
var _finish_center := Vector2.ZERO
var _finish_dir := Vector2.RIGHT
var _finish_reach := 0.0
## Por corredor (con puntos de control): el próximo control (== _gates.size():
## le falta la meta), las vueltas hechas, el avance sin tope y dónde estaba.
var _next_gate: Dictionary = {}
var _laps_done: Dictionary = {}
var _raw: Dictionary = {}
var _last_flat: Dictionary = {}
var _wrong_way_time: Dictionary = {}
var _finish_order: Array[Rider] = []
var _countdown: float = 0.0
var _demo_restart_timer: float = -1.0
var _last_tick: int = -1
## Registro de la carrera (para analizar cómo se jugó; no en la demo).
var recorder: RaceRecorder
## Contrarreloj: tiempos, récords y fantasma (null en las carreras normales).
var time_trial: TimeTrial
## Olas tubo para el que va último (null en la contrarreloj y el modo libre).
var tubes: TubeDirector
## Online: la conexión de la carrera con las otras compus (null sin online).
var net: NetRace
## El tutorial: las lecciones, el maestro y el muñeco (null en las carreras).
var tutorial: TutorialDirector


func _ready() -> void:
	add_to_group("race_manager")
	course = get_node(course_path) as Course
	# Una partida para mirar (ver RaceConfig.backdrop) no toca los mandos.
	if not config.backdrop:
		_setup_input()
	_setup_gates()
	_spawn_racers()
	_update_guides()
	# La línea de carrera de los bots se calcula ahora (al cargar), no al largar.
	if course and course.track:
		RacingLine.for_track(course.track, course.half_width - 3.0)
		# Y la red de caminos y cruces, con la línea de las mejores vueltas
		# (si la pista tiene bifurcaciones).
		if course.track is PathTrack and not (course.track as PathTrack).branches.is_empty():
			RouteNetwork.for_track(course.track as PathTrack)
	_countdown = countdown_time
	if config.is_time_trial():
		time_trial = TimeTrial.new()
		time_trial.name = "TimeTrial"
		add_child(time_trial)
		time_trial.setup(self)
		# El mismo mar en cada intento, con su reloj (ver FixedSea): para que
		# los tiempos se comparen y el fantasma salte olas que están.
		var waves := get_parent().get_node_or_null("WaveManager") as WaveManager
		if waves:
			waves.set_mode(GameSettings.WaveMode.SURGES)
			waves.fixed_waves = true
	if config.online:
		# Online: el mar con reloj de la contrarreloj (ver FixedSea): así
		# todas las compus tienen las mismas olas en el mismo lugar.
		var sea_waves := get_parent().get_node_or_null("WaveManager") as WaveManager
		if sea_waves:
			sea_waves.set_mode(GameSettings.WaveMode.SURGES)
			sea_waves.fixed_waves = true
		net = NetRace.new()
		net.name = "Net"
		add_child(net)
		net.setup(self)
	if config.is_explore():
		# Modo libre dentro del mapa: sin cuenta regresiva ni final, con los
		# controles de olas, tormenta y boyas (ver ExploreMode).
		var explore := ExploreMode.new()
		explore.name = "Explore"
		add_child(explore)
		skip_countdown.call_deferred()
	elif config.is_tutorial():
		# El tutorial: las lecciones van mientras se corre (sin registro).
		tutorial = TutorialDirector.new()
		tutorial.name = "Tutorial"
		add_child(tutorial)
		tutorial.setup(self)
	elif not is_demo():
		recorder = RaceRecorder.new()
		recorder.name = "Recorder"
		recorder.race = self
		add_child(recorder)
	# Olas tubo para el que va último: en la carrera (y la demo), no en la
	# contrarreloj (los tiempos dejarían de compararse). En el modo libre no
	# aparecen solas (solo con la tecla de prueba). Por ahora apagadas (TUBO.md).
	if TubeDirector.ENABLED and not config.is_time_trial():
		tubes = TubeDirector.new()
		tubes.name = "Tubes"
		tubes.automatic = not config.is_explore()
		add_child(tubes)
		tubes.setup(self)
	if with_warmup:
		# Durante la cuenta, se dibujan una vez todos los materiales (sin tirones
		# la primera vez que aparece un efecto).
		var warm := ShaderWarmup.new()
		warm.name = "ShaderWarmup"
		add_child(warm)
	for r in racers:
		r.controls_locked = true
	if config.backdrop:
		# Para mirar: sin sonido de carrera y ya largada.
		skip_countdown.call_deferred()
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.race_started()
		audio.connect_race(self)


## Descarga el registro de la carrera. Devuelve dónde quedó ("" si no hay).
func download_record() -> String:
	if recorder == null:
		return ""
	var where := recorder.download()
	record_downloaded.emit(where)
	return where


func is_demo() -> bool:
	return config.mode == RaceConfig.Mode.DEMO


func config_for_players() -> RaceConfig:
	if config.is_map_test():
		return RaceConfig.map_test(config.custom_map, config.slots.size() > humans().size(), GameSettings.player_count)
	if config.is_explore():
		return RaceConfig.explore()
	if config.is_tutorial():
		return RaceConfig.tutorial()
	return RaceConfig.demo() if is_demo() else RaceConfig.from_settings()


## Modo libre dentro del mapa: sin vueltas, posiciones ni llegada.
func free_ride() -> bool:
	return config.is_explore()


## El tutorial pone a los suyos (el maestro y el muñeco: ver
## TutorialDirector.make_controller); los demás, el bot de siempre.
func _make_bot(slot: RacerSlot) -> BaseController:
	if config.is_tutorial() and slot.cast != &"":
		return TutorialDirector.make_controller(slot)
	return super(slot)


## En el modo libre dentro del mapa se maneja como en el modo libre (sin
## aceleración automática; lento, se rema acostado).
func _before_add(rider: Rider) -> void:
	if config.is_explore():
		rider.free_ride = true
	# Rebufo: en las carreras (y la demo), no en el modo libre.
	rider.slipstream_enabled = not config.is_explore()


func _spawn_racers() -> void:
	var n := config.slots.size()
	for i in n:
		var slot := grid_slot(i, n, course.half_width, course.track.length())
		# La carrera empieza con todos parados en la tabla.
		var rider := spawn_rider(
			config.slots[i], course.track.position_at(slot.x, slot.y),
			course.track.heading_at(slot.x), &"riding"
		)
		_progress[rider] = slot.x
		_last_angle[rider] = slot.x
		_wrong_way_time[rider] = 0.0
		_raw[rider] = slot.x
		_next_gate[rider] = 0
		_laps_done[rider] = 0
		_last_flat[rider] = Vector2(rider.global_position.x, rider.global_position.z)


## Lugar de largada del corredor `i` de `n`: Vector2(ángulo, lateral). Todos
## en una fila, a GRID_SPACING; si no entran entre las corcheras (una pista
## angosta, o muchos corredores), más juntos, y si así tampoco, en filas una
## detrás de la otra. Antes la fila era siempre igual de ancha: en el Amazonas
## (pista de 24 m) los de las puntas largaban afuera de las corcheras.
static func grid_slot(i: int, n: int, half_width: float, track_length: float) -> Vector2:
	var usable := maxf(2.0 * (half_width - GRID_EDGE), 0.0)
	var per_row := n
	if (n - 1) * GRID_SPACING > usable:
		var most := int(usable / GRID_MIN_SPACING) + 1
		var rows := ceili(float(n) / most)
		per_row = ceili(float(n) / rows)
	var row := i / per_row
	var col := i % per_row
	var in_row := mini(per_row, n - row * per_row)
	var spacing := GRID_SPACING
	if in_row > 1:
		spacing = minf(GRID_SPACING, usable / (in_row - 1))
	var angle := START_ANGLE - row * GRID_ROW_GAP / maxf(track_length, 1.0) * TAU
	return Vector2(angle, (col - (in_row - 1) * 0.5) * spacing)


## El reloj de la carrera contando la cuenta regresiva: negativo mientras
## cuenta (de -3 a 0) y después race_time. El de la contrarreloj (FixedSea).
func clock() -> float:
	return -maxf(_countdown, 0.0) if state == State.COUNTDOWN else race_time


## Online: la largada llegó `seconds` tarde (ver NetRace): la cuenta se
## adelanta eso, así el reloj de la carrera va igual que en las otras compus.
func catch_up(seconds: float) -> void:
	if state == State.COUNTDOWN:
		_countdown = maxf(_countdown - seconds, 0.0)


## Termina la cuenta regresiva ya (para tests).
func skip_countdown() -> void:
	if state == State.COUNTDOWN:
		_start_race()


func _start_race() -> void:
	state = State.RACING
	for r in racers:
		r.controls_locked = false
	countdown_tick.emit(0)
	race_started.emit()


## En pasos fijos (cuenta regresiva, progreso, tiempos): igual con cualquier FPS.
func _physics_process(delta: float) -> void:
	if state == State.COUNTDOWN:
		# Online: la cuenta arranca cuando lo dice quien armó la partida
		# (ver NetRace: espera a que estén todos).
		if net and not net.started:
			return
		# El tutorial: cuando se toca para empezar (ver TutorialDirector).
		if tutorial and not tutorial.may_count():
			return
		_countdown -= delta
		var tick := ceili(_countdown)
		if tick != _last_tick and tick > 0:
			_last_tick = tick
			countdown_tick.emit(tick)
		if _countdown <= 0.0:
			_start_race()
		return

	race_time += delta
	for r in racers:
		_update_progress(r, delta)
	_update_catchup()
	_update_parade(delta)

	if is_demo() and state == State.FINISHED:
		if _demo_restart_timer < 0.0:
			_demo_restart_timer = DEMO_RESTART_DELAY
		_demo_restart_timer -= delta
		if _demo_restart_timer <= 0.0:
			restart()


func _update_progress(r: Rider, delta: float) -> void:
	var angle := course.track.angle_of(r.global_position)
	var d := wrapf(angle - float(_last_angle[r]), -PI, PI)
	_last_angle[r] = angle
	if finished(r):
		return
	var before: float = _progress[r]
	var now := before + d
	if not _gates.is_empty():
		now = _gated_progress(r, d)
	_progress[r] = now

	var lap_before := lap_from_progress(before)
	var lap_now := lap_from_progress(now)
	if lap_now > lap_before and lap_now <= config.laps:
		lap_started.emit(r, lap_now)

	# Al revés: mirando contra hacia donde tiene que ir y avanzando (con
	# puntos de control, por su tramo: ver aim_for).
	var aim := aim_for(r, r.global_position)
	var tangent := course.track.tangent_on(int(aim.z), aim.x) * aim.w
	if r.speed > 2.0 and r.forward().dot(tangent) < -0.3 and not r.is_fallen():
		_wrong_way_time[r] = float(_wrong_way_time[r]) + delta
	else:
		_wrong_way_time[r] = 0.0

	# Online: la llegada de los que maneja otra compu la avisa esa compu
	# (ver net_finish), con su tiempo.
	if now >= config.laps * TAU and r.net == null:
		_finish(r)


## Los puntos de control del mapa y la meta como línea a cruzar.
func _setup_gates() -> void:
	if course == null or course.track == null:
		return
	_gates = CheckpointPiece.ordered(course)
	_tramo_cache.clear()
	var c := course.track.position_at(0.0)
	var t := course.track.tangent_at(0.0)
	_finish_center = Vector2(c.x, c.z)
	_finish_dir = Vector2(t.x, t.z).normalized()
	_finish_reach = course.half_width + FINISH_REACH_MARGIN


## Progreso con puntos de control: el avance de siempre (`d` de este paso),
## pero sin pasar del próximo control que falta; al pasarlo, queda justo ahí.
## La vuelta la cuenta la meta, solo con todos los controles pasados.
##
## El próximo control (o la meta, con todos pasados) se pasa llegando a su
## zona (ver _touches_zone): el lugar de la pista donde está, de borde a borde,
## venga de donde venga. Solo cuenta el que le toca: llegar a la zona del
## siguiente del siguiente no cuenta nada (antes se fijaba solo hasta dónde
## llegaba el avance por su tramo, sin mirar si estaba sobre la pista de ese
## tramo: estando en el control 3 le daba por pasados el 2 y el 3).
func _gated_progress(r: Rider, d: float) -> float:
	var raw: float = float(_raw.get(r, 0.0)) + d
	var at := Vector2(r.global_position.x, r.global_position.z)
	var from: Vector2 = _last_flat.get(r, at)
	_last_flat[r] = at
	var k: int = _next_gate.get(r, 0)
	var done: int = _laps_done.get(r, 0)
	var changed := false
	# Varios en un mismo paso solo si este movimiento pasó por la zona de
	# cada uno, en orden (dos controles muy juntos).
	for i in _gates.size() + 1:
		if not _touches_zone(k, from, at, _facing(r)):
			break
		changed = true
		if k < _gates.size():
			raw = done * TAU + _gates[k].track_angle()
			k += 1
			checkpoint_passed.emit(r, k, _gates.size())
		else:
			done += 1
			k = 0
			raw = done * TAU
			break
	if not changed and k < _gates.size() and raw - done * TAU > PI \
			and CheckpointPiece.gate_crossed(_finish_center, _finish_dir, _finish_reach, from, at):
		# Llegó a la meta dando la vuelta (más de media) sin un control: no
		# cuenta. (Al largar también se cruza la meta: eso no avisa.)
		checkpoint_missed.emit(r, k + 1)
	_raw[r] = raw
	_next_gate[r] = k
	_laps_done[r] = done
	if changed:
		_update_guides()
	return done * TAU + _segment_angle(r, k, done)


## Dónde va `r` dentro del tramo de la vuelta que le toca (del último control
## que pasó, o la meta, al próximo, o la meta), en ángulo de la vuelta. Se
## busca solo en ese tramo: en un cruce (un ocho) la pista pasa dos veces por
## el mismo lugar y el lugar más cercano de toda la pista a veces era la otra
## pasada (el avance caía media vuelta y la posición saltaba). Nunca pasa del
## próximo control (el que corta camino no adelanta) ni, en la vuelta, vuelve
## antes del último que pasó (así la vuelta no cambia de número para atrás);
## al largar puede estar un poco antes de la meta (la grilla).
func _segment_angle(r: Rider, k: int, done: int) -> float:
	var from := _segment_start(k)
	var low := from - START_SLACK if k == 0 and done == 0 else from
	return clampf(_segment_located(r, k), low, _segment_end(k))


## Si al moverse de `from` a `at` (en el plano) pasó por la zona del final del
## tramo `k` (el control `k`, o la meta): el lugar de la pista donde está, de
## borde a borde (y ZONE_SLACK m más), ZONE_DEPTH m antes y después. Cuenta
## estar ahí, entrando por adelante, por atrás o de costado (en un ocho se
## puede llegar por la otra pasada del cruce): lo que importa es llegar.
##
## Se mira el camino del paso cada ZONE_STEP m (un salto o un choque que lo
## mueve no la saltea) y solo sobre la pista de ese tramo: estando en otra
## parte (el control siguiente, del otro lado del agua) no cuenta. También
## cuenta pasar de un lado al otro del control sobre la pista de su tramo (en
## una curva muy cerrada, cortando por adentro, el lugar de la pista salta de
## un costado de la curva al otro y puede no caer adentro de la zona).
func _touches_zone(k: int, from: Vector2, at: Vector2, facing: Vector2 = Vector2.ZERO) -> bool:
	var goal := _segment_end(k)
	var per_meter := TAU / maxf(course.track.length(), 1.0)
	var depth := ZONE_DEPTH * per_meter
	var max_jump := 2.0 * SEGMENT_MARGIN * per_meter
	var reach := course.half_width + ZONE_SLACK
	var steps := clampi(ceili(from.distance_to(at) / ZONE_STEP), 1, ZONE_MAX_STEPS)
	var prev_on := false
	var prev_a := 0.0
	for i in steps + 1:
		var q := from.lerp(at, float(i) / steps)
		var loc := _segment_locate(Vector3(q.x, 0.0, q.y), k, facing)
		var on := loc.y <= reach
		if on and absf(loc.x - goal) <= depth:
			return true
		if on and prev_on and signf(prev_a - goal) != signf(loc.x - goal) and absf(prev_a - loc.x) <= max_jump:
			return true
		prev_on = on
		prev_a = loc.x
	return false


## Dónde empieza y dónde termina el tramo `k` (del control anterior, o la meta,
## al control `k`, o la meta), en ángulo de la vuelta.
func _segment_start(k: int) -> float:
	return _gates[k - 1].track_angle() if k > 0 else 0.0


func _segment_end(k: int) -> float:
	return _gates[k].track_angle() if k < _gates.size() else TAU - 0.0001


## Dónde va `r` buscando solo en el tramo `k` (y SEGMENT_MARGIN m más allá de
## cada punta), sin recortar: más que _segment_end(k) es que ya pasó el final
## del tramo (el control o la meta).
func _segment_located(r: Rider, k: int) -> float:
	return _segment_locate(r.global_position, k, _facing(r)).x


## Hacia dónde mira `r` en el plano (para elegir entre la ida y la vuelta de
## una pista de ida y vuelta, ver PathTrack.locate_between).
static func _facing(r: Rider) -> Vector2:
	var f := r.forward()
	return Vector2(f.x, f.z)


## Como _segment_located, para un lugar cualquiera: Vector2(ángulo de la
## vuelta, a cuántos metros está de la línea del medio de ese tramo).
func _segment_locate(p: Vector3, k: int, facing: Vector2 = Vector2.ZERO) -> Vector2:
	var from := _segment_start(k)
	var to := _segment_end(k)
	var loc := course.track.locate_between(p, from, to, SEGMENT_MARGIN, facing)
	var a := loc.x
	# La vuelta del ángulo (a, a ± TAU) que cae en el tramo o más cerca de él.
	var best := a
	var best_gap := INF
	for c in [a - TAU, a, a + TAU]:
		var gap := 0.0 if c >= from and c <= to else minf(absf(c - from), absf(c - to))
		if gap < best_gap:
			best_gap = gap
			best = c
	return Vector2(best, loc.z)


## Hacia dónde tiene que ir `r` estando en `p`: Vector4(ángulo, lateral, ruta,
## sentido). La dirección es la de la pista en ese lugar (tangent_on(ruta,
## ángulo)) por el sentido (1 o -1): siempre a lo largo de la pista, nunca en
## línea recta al control. La usan las corcheras (para qué lado lo enderezan),
## los choques (para dónde queda mirando) y el cartel de contramano.
##
## Sin puntos de control: el camino más cercano, hacia adelante.
## Con puntos de control, primero su tramo (del último control que pasó al
## próximo): si está sobre él (hasta OWN_TRACK_SLACK m más allá del borde),
## ese, hacia adelante. En un cruce (un ocho) la pista pasa dos veces por el
## mismo lugar y el camino más cercano a veces era la otra pasada: las boyas y
## los choques lo ponían mirando por la otra diagonal, y salía el cartel de
## contramano yendo bien. Si de verdad está en otra parte de la pista (se metió
## por la diagonal equivocada), esa parte, hacia el lado por el que llega antes
## (yendo por la pista) a su próximo control.
func aim_for(r: Rider, p: Vector3) -> Vector4:
	var g := course.track.locate_route(p)
	if _gates.is_empty() or not _next_gate.has(r) or finished(r):
		return Vector4(g.x, g.y, g.z, 1.0)
	var k: int = _next_gate[r]
	var to := _segment_end(k)
	var own := course.track.locate_between(p, _segment_start(k), to, SEGMENT_MARGIN, _facing(r))
	if own.z <= course.half_width + OWN_TRACK_SLACK:
		return Vector4(own.x, own.y, 0.0, 1.0)
	# Fuera de su tramo (en la otra pasada de un ocho, por ejemplo): para el
	# lado de esta pista que más lo acerca a su control, contando volver a un
	# cruce y doblar (no solo dar la vuelta por la pista).
	var t3 := course.track.tangent_on(int(g.z), g.x)
	var t := Vector2(t3.x, t3.z)
	var gains := goal_gains(k, p, [t, -t])
	if gains.size() == 2 and not is_equal_approx(gains[0], gains[1]):
		return Vector4(g.x, g.y, g.z, 1.0 if gains[0] > gains[1] else -1.0)
	var at := wrapf(g.x, 0.0, TAU)
	var ahead := wrapf(to - at, 0.0, TAU)
	var back := wrapf(at - to, 0.0, TAU)
	return Vector4(g.x, g.y, g.z, 1.0 if ahead <= back else -1.0)


## Contra las boyas (ver Course._along_edge), para ir a lo largo de la línea
## de boyas `along` (o al revés): {"gain": cuánto lo acerca a su próximo
## control ir hacia `along` frente a ir al revés (ver goal_gains; de -1 a 1),
## "passes": las direcciones de las pasadas de su tramo que tiene debajo (en
## Ida y vuelta, después del control de la punta, la de ida y la de vuelta)}.
## Cuentan solo las pasadas que tiene al lado (a medio ancho más
## OWN_TRACK_SLACK): así no corta camino a través de una isla. Vacío sin
## controles (o si no tiene ninguna al lado).
func edge_passes(r: Rider, p: Vector3, along: Vector2) -> Dictionary:
	var k := _gate_of(r)
	if k < 0:
		return {}
	var gains := goal_gains(k, p, [along, -along], course.half_width + OWN_TRACK_SLACK)
	if gains.is_empty():
		return {}
	var samples := _tramo_samples(k)
	var pts: PackedVector2Array = samples[0]
	var tangents: PackedVector2Array = samples[2]
	var q := Vector2(p.x, p.z)
	var under := course.half_width + EDGE_PASS_SLACK
	var passes: Array[Vector2] = []
	for i in pts.size():
		if q.distance_to(pts[i]) <= under:
			passes.append(tangents[i])
	return {"gain": (gains[0] - gains[1]) * 0.5, "passes": passes}


## Cuánto lo acerca a su próximo control (el final del tramo `k`) moverse
## desde `p` hacia cada una de `options` (direcciones): de -1 (se aleja todo
## lo que se mueve) a 1. "Cuánto le falta" desde un lugar es lo derecho hasta
## un punto de su tramo más lo que falta por la pista desde ahí hasta el
## control (con lo más corto); así cuenta doblar en un cruce o volver en Ida y
## vuelta, no solo seguir la pista. Solo los puntos del tramo a menos de
## `reach` m de `p`; vacío si no hay ninguno.
func goal_gains(k: int, p: Vector3, options: Array, reach: float = INF) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var samples := _tramo_samples(k)
	var pts: PackedVector2Array = samples[0]
	var left: PackedFloat32Array = samples[1]
	var q := Vector2(p.x, p.z)
	var near := PackedInt32Array()
	for i in pts.size():
		if q.distance_to(pts[i]) <= reach:
			near.append(i)
	if near.is_empty():
		return out
	var here := _goal_cost(q, pts, left, near)
	for o: Vector2 in options:
		var moved := _goal_cost(q + o.normalized() * GOAL_PROBE, pts, left, near)
		out.append(clampf((here - moved) / GOAL_PROBE, -1.0, 1.0))
	return out


static func _goal_cost(q: Vector2, pts: PackedVector2Array, left: PackedFloat32Array, near: PackedInt32Array) -> float:
	var best := INF
	for i in near:
		best = minf(best, q.distance_to(pts[i]) + left[i])
	return best


## El tramo `k` (del control anterior al que le toca) cada EDGE_PASS_STEP m:
## [puntos, cuánto falta por la pista desde cada uno hasta el final del
## tramo, la dirección de la pista en cada uno]. No cambia en la carrera.
func _tramo_samples(k: int) -> Array:
	if _tramo_cache.has(k):
		return _tramo_cache[k]
	var from := _segment_start(k)
	var span := wrapf(_segment_end(k) - from, 0.0, TAU)
	if span < 0.0001:
		span = TAU
	var track := course.track
	var metres := span / TAU * track.length()
	var steps := maxi(1, ceili(metres / EDGE_PASS_STEP))
	var pts := PackedVector2Array()
	var left := PackedFloat32Array()
	var tangents := PackedVector2Array()
	for i in steps + 1:
		var a := from + span * i / steps
		var c := track.position_at(a)
		var t := track.tangent_at(a)
		pts.append(Vector2(c.x, c.z))
		left.append(metres * (steps - i) / steps)
		tangents.append(Vector2(t.x, t.z).normalized())
	_tramo_cache[k] = [pts, left, tangents]
	return _tramo_cache[k]


## El tramo que le toca a `r` (ver _next_gate); -1 sin controles o si ya llegó.
func _gate_of(r: Rider) -> int:
	if _gates.is_empty() or not _next_gate.has(r) or finished(r):
		return -1
	return _next_gate[r]


## El próximo control de cada uno, para el HUD (0 si no hay controles; el
## número de controles + 1 si ya pasó todos y le falta la meta).
func next_checkpoint(r: Rider) -> int:
	if _gates.is_empty():
		return 0
	return int(_next_gate.get(r, 0)) + 1


func checkpoint_count() -> int:
	return _gates.size()


## El tramo de la vuelta donde tiene que andar `r` ahora: del último punto de
## control que pasó (o la meta) al que le toca (o la meta), en ángulos de 0 a
## TAU. Lo usan los bots para ir hacia su próximo control. (-1, -1) sin
## controles.
func route_span(r: Rider) -> Vector2:
	if _gates.is_empty():
		return Vector2(-1.0, -1.0)
	var k: int = _next_gate.get(r, 0)
	var from := _gates[k - 1].track_angle() if k > 0 else 0.0
	var to := _gates[k].track_angle() if k < _gates.size() else TAU
	return Vector2(from, to)


## Los próximos puntos de control de `r` (hasta `count`), en el orden en que
## tiene que pasarlos: los de esta vuelta y, si le quedan vueltas, los de la
## siguiente. Para el minimapa.
func upcoming_checkpoints(r: Rider, count: int = 2) -> Array[CheckpointPiece]:
	var out: Array[CheckpointPiece] = []
	if _gates.is_empty() or finished(r):
		return out
	var k: int = _next_gate.get(r, 0)
	var done: int = _laps_done.get(r, 0)
	var left := (config.laps - done - 1) * _gates.size() + (_gates.size() - k)
	for i in mini(count, left):
		out.append(_gates[(k + i) % _gates.size()])
	return out


## La guía (la luz del próximo control, con los metros que faltan) de cada
## persona, en su pantalla: solo la del próximo, las demás no se ven. Con todos
## pasados (o al llegar), ninguna: la guía es la meta.
func _update_guides() -> void:
	if _gates.is_empty():
		return
	var people := _guide_views()
	for view in people.size():
		var k: int = _next_gate.get(people[view], 0)
		for i in _gates.size():
			_gates[i].set_guide(view, i == k and not finished(people[view]))
	_update_meters()


## Los metros (en línea recta) de cada persona hasta su próximo control.
func _update_meters() -> void:
	var people := _guide_views()
	for view in people.size():
		var r := people[view]
		var k: int = _next_gate.get(r, 0)
		if k < _gates.size():
			_gates[k].set_meters(view, _gates[k].spot().distance_to(Vector2(r.global_position.x, r.global_position.z)))


## A quién sigue cada pantalla: en el orden de las personas; sin personas (la
## demo), en el de los corredores (como SplitScreen).
func _guide_views() -> Array[Rider]:
	var people := humans()
	if people.is_empty():
		people = racers.slice(0, 4)
	return people


func _process(_delta: float) -> void:
	if not _gates.is_empty():
		_update_meters()


## Handicap: empareja a las personas entre sí. Cuanto más lejos de la persona
## que va primera, más ayuda (hasta un tope). Contra bots solos no hay handicap:
## para eso se elige la dificultad de los bots.
func _update_catchup() -> void:
	var leader := -1e9
	var people := 0
	for r in racers:
		if is_person(r):
			people += 1
			if not finished(r):
				leader = maxf(leader, progress_of(r))
	for r in racers:
		if finished(r) or leader <= -1e8 or not catchup_enabled or not r.is_human or people < 2:
			r.catchup = 0.0
			continue
		var gap_m := (leader - progress_of(r)) * course.track.radius
		r.catchup = clampf(gap_m / r.stats.catchup_full_gap, 0.0, 1.0)


func _finish(r: Rider, at_time: float = -1.0) -> void:
	var t := race_time if at_time < 0.0 else at_time
	_start_parade(r)
	finish_times[r] = t
	_finish_order.append(r)
	if config.online:
		# Las llegadas de otras compus llegan un poco tarde: van en el orden
		# de sus tiempos, no en el de los avisos.
		_finish_order.sort_custom(func(a: Rider, b: Rider) -> bool:
			return float(finish_times[a]) < float(finish_times[b]))
	_update_guides()
	r.race_finished = true
	if net and r.net == null:
		net.send_finish(r, t)
	racer_finished.emit(r, _finish_order.find(r) + 1)
	_check_all_done()


## Online: llegó uno que maneja otra compu, con su tiempo.
func net_finish(r: Rider, at_time: float) -> void:
	if not finished(r) and r in racers:
		_finish(r, at_time)


## true si es una persona (de esta compu o, online, de otra).
func is_person(r: Rider) -> bool:
	return r.is_human or r.remote_person


## A quiénes espera la carrera para terminar: las personas (online, también
## las de otras compus, salvo las que se fueron) o todos, si solo hay bots.
func _waiting_for() -> Array[Rider]:
	var waiting: Array[Rider] = []
	for r in racers:
		if is_person(r) and not (r.net and r.net.gone):
			waiting.append(r)
	if waiting.is_empty() and not config.online:
		waiting = racers
	return waiting


## Online: el surfista de esta compu (alrededor de él se ponen las olas).
func sea_focus() -> Rider:
	for r in racers:
		if r.is_human:
			return r
	return racers[0] if not racers.is_empty() else null


## Termina cuando llegan todas las personas que espera (ver _waiting_for).
func _check_all_done() -> void:
	var waiting := _waiting_for()
	var all_done := true
	for h in waiting:
		if not finished(h):
			all_done = false
	if all_done and state != State.FINISHED:
		state = State.FINISHED
		_simulate_the_rest()
		race_finished.emit(ranking())


## Llegaron todas las personas: los bots que faltan no se esperan. A cada uno
## se le calcula el tiempo con que llegaría (lo que le falta, a su ritmo de la
## carrera hasta ahora), en el orden en que van y nunca antes que el de
## adelante; con ese tiempo llegan y pasan al desfile.
func _simulate_the_rest() -> void:
	var last: float = race_time
	for r in _finish_order:
		last = maxf(last, float(finish_times[r]))
	# Ritmo de los que llegaron (vueltas por segundo), por si alguno casi no avanzó.
	var done_pace := 0.0
	for r in _finish_order:
		done_pace = maxf(done_pace, config.laps * TAU / maxf(float(finish_times[r]), 1.0))
	for r in ranking():
		# Online: los de otras compus los resuelve su compu (los bots, la de
		# quien armó la partida).
		if finished(r) or r.net:
			continue
		var run := maxf(progress_of(r), 0.0)
		var pace := run / maxf(race_time, 0.1)
		if pace < done_pace * 0.3:
			pace = maxf(done_pace * 0.3, 0.01)
		var t := race_time + maxf(config.laps * TAU - run, 0.0) / pace
		t = maxf(t, last + SIMULATED_MIN_GAP)
		last = t
		_finish(r, t)


## Desfile: al llegar, cada uno sigue solo por la pista, en fila en el orden de
## llegada, a PARADE_GAP m del de adelante (ver Rider.parading). El primero va
## a PARADE_SPEED; cada uno acelera o frena para quedar a esa distancia del de
## adelante. Va por un costado de la pista (PARADE_LANE, parte del medio
## ancho), así los que siguen corriendo pasan por el otro.
const PARADE_SPEED := 9.0
const PARADE_GAP := 7.0
const PARADE_MIN_SPEED := 2.5
const PARADE_MAX_SPEED := 16.0
## Cuánto acelera por cada metro que le falta (o le sobra) para su lugar (1/s)
## y cuánto puede cambiar la velocidad (m/s²).
const PARADE_PULL := 0.9
const PARADE_ACCEL := 4.0
const PARADE_LANE := 0.55
## Con qué rapidez se corre al costado (m/s).
const PARADE_LANE_SPEED := 2.0
## Resultados que no llegaron: como mínimo esto después del de adelante (s).
const SIMULATED_MIN_GAP := 0.4

## Por corredor del desfile: metros recorridos por la pista (sin dar la
## vuelta), su costado y su velocidad.
var _parade_s: Dictionary = {}
var _parade_lat: Dictionary = {}
var _parade_v: Dictionary = {}


func _start_parade(r: Rider) -> void:
	if course == null or course.track == null:
		return
	# Dónde está, por su tramo (en un cruce, la pasada por la que va).
	var aim := aim_for(r, r.global_position)
	var length := course.track.length()
	_parade_s[r] = wrapf(aim.x, 0.0, TAU) / TAU * length
	_parade_lat[r] = clampf(aim.y, -course.half_width, course.half_width)
	_parade_v[r] = clampf(r.speed, PARADE_MIN_SPEED, PARADE_MAX_SPEED)
	r.controls_locked = true
	r.catchup = 0.0
	r.parading = true
	_place_in_parade(r)


func _update_parade(delta: float) -> void:
	if _finish_order.is_empty():
		return
	var length := course.track.length()
	var lane := course.half_width * PARADE_LANE
	for i in _finish_order.size():
		var r := _finish_order[i]
		if not _parade_s.has(r):
			continue
		var want := PARADE_SPEED
		if i > 0 and _parade_s.has(_finish_order[i - 1]):
			var ahead := wrapf(float(_parade_s[_finish_order[i - 1]]) - float(_parade_s[r]), -length * 0.5, length * 0.5)
			want = PARADE_SPEED + (ahead - PARADE_GAP) * PARADE_PULL
		want = clampf(want, PARADE_MIN_SPEED, PARADE_MAX_SPEED)
		_parade_v[r] = move_toward(float(_parade_v[r]), want, PARADE_ACCEL * delta)
		_parade_s[r] = float(_parade_s[r]) + float(_parade_v[r]) * delta
		_parade_lat[r] = move_toward(float(_parade_lat[r]), lane, PARADE_LANE_SPEED * delta)
		_place_in_parade(r)


## Adónde va `r` en este paso del desfile.
func _place_in_parade(r: Rider) -> void:
	var angle := float(_parade_s[r]) / course.track.length() * TAU
	var p := course.track.position_at(angle, float(_parade_lat[r]))
	r.parade_to = Vector3(p.x, 0.0, p.z)
	r.parade_heading = course.track.heading_at(angle)
	r.parade_speed = float(_parade_v[r])


## El tutorial: la carrera termina al completar la vuelta `lap` (las de
## práctica no cuentan; ver TutorialDirector).
func set_final_lap(lap: int) -> void:
	config.laps = maxi(lap, 1)


## Pone el avance de `r` en la misma vuelta que el de `like`, según dónde está
## `r` ahora (después de moverlo de lugar: el maestro del tutorial aparece
## delante de quien aprende). Sin puntos de control.
func match_progress(r: Rider, like: Rider) -> void:
	if not _progress.has(r) or not _progress.has(like):
		return
	var angle := course.track.angle_of(r.global_position)
	var ref := progress_of(like)
	var p := ref + wrapf(angle - course.track.angle_of(like.global_position), -PI, PI)
	_progress[r] = p
	_last_angle[r] = angle
	_raw[r] = p


func lap_from_progress(p: float) -> int:
	return int(floor(p / TAU)) + 1


## Vuelta actual (1..laps).
func lap_of(r: Rider) -> int:
	if finished(r):
		return config.laps
	return clampi(lap_from_progress(_progress.get(r, 0.0)), 1, config.laps)


func progress_of(r: Rider) -> float:
	return _progress.get(r, 0.0)


func finished(r: Rider) -> bool:
	return r in _finish_order


## Orden de carrera: primero los que llegaron (en orden), después por progreso.
func ranking() -> Array[Rider]:
	var result: Array[Rider] = _finish_order.duplicate()
	var rest: Array[Rider] = []
	for r in racers:
		if not finished(r):
			rest.append(r)
	rest.sort_custom(func(a: Rider, b: Rider) -> bool: return progress_of(a) > progress_of(b))
	result.append_array(rest)
	return result


func place_of(r: Rider) -> int:
	return ranking().find(r) + 1


func is_wrong_way(r: Rider) -> bool:
	return float(_wrong_way_time.get(r, 0.0)) > 1.0


func _input(event: InputEvent) -> void:
	# En la demo, cualquier tecla, botón o toque vuelve al menú (en una partida
	# para mirar, no: ver RaceConfig.backdrop).
	if is_demo() and not config.backdrop and is_any_press(event):
		get_viewport().set_input_as_handled()
		if not CharacterSelect.is_touch(event):
			CharacterSelect.someone_played = true
		back_to_menu()


func _unhandled_input(event: InputEvent) -> void:
	if config.backdrop:
		return
	var key := event as InputEventKey
	# Y: prueba de la ola tubo (aparece adelante de J1).
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_Y and tubes and state == State.RACING:
		var people := humans()
		if not people.is_empty():
			get_viewport().set_input_as_handled()
			tubes.spawn_test(people[0])
		return
	# L: descargar el registro de la carrera (en cualquier momento).
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_L and recorder:
		get_viewport().set_input_as_handled()
		download_record()
		return
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_R:
		# En la contrarreloj, R reinicia en cualquier momento (otro intento ya).
		# Y probando un mapa desde el editor también.
		if (state == State.FINISHED and tutorial == null) or time_trial or config.is_map_test():
			get_viewport().set_input_as_handled()
			restart()
		return
	for slot in config.slots:
		var p0 := InputSetup.prefix(slot.player_index)
		if time_trial and InputMap.has_action(p0 + "select") and event.is_action_pressed(p0 + "select"):
			get_viewport().set_input_as_handled()
			restart()
			return
	for slot in config.slots:
		var p := InputSetup.prefix(slot.player_index)
		if InputMap.has_action(p + "start") and event.is_action_pressed(p + "start") and state == State.FINISHED \
				and tutorial == null:
			restart()
			return
	super(event)
