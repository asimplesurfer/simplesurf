class_name SumoMatch
extends GameSession
## Modo sumo: todos adentro de un corral redondo de boyas, en mar abierto. El
## que sale del corral queda afuera de la ronda; gana la ronda el último que
## queda adentro, y la partida el primero que gana `config.sumo_wins` rondas.
##
## - Avanzan solos, como en la carrera. Sin olas grandes: A es el saltito
##   (esquiva la cortina de un derrape, no un choque).
## - El borde (la soga entre las boyas): yendo solo contra ella, rebota (te
##   endereza y seguís pegado al borde, como las corcheras de la carrera). Se
##   sale solo empujado (todavía resbalando por un choque, ver PUSH_OUT_SPEED)
##   o caído.
## - Las armas: el choque empuja; el derrape voltea, y al caído también se lo
##   choca y sale más lejos (Rider.sumo_bumps); el turbo es la embestida (más
##   velocidad al chocar = más empujón). Las cargas se recargan solas.
## - A los SHRINK_START segundos el corral se empieza a achicar. Si llega al
##   mínimo y nadie ganó, a los SUDDEN_DEATH_AFTER segundos es muerte súbita:
##   la soga ya no rebota (tocarla es quedar afuera) y el corral se sigue
##   cerrando hasta que no queda lugar. Así toda ronda termina (ver
##   longest_round).
## - Si los últimos salen a la vez, nadie gana la ronda y se juega otra.
##
## Los mapas están en SumoMaps (SumoWorld los arma). Los bots son SumoBot (un
## controlador propio, aparte del de carrera).

signal countdown_tick(value: int)
signal round_started(number: int)
## `rider` quedó afuera de la ronda. `by`: quién lo sacó (null: nadie).
signal rider_out(rider: Rider, by: Rider)
## Terminó la ronda. `winner` null: salieron los últimos a la vez.
signal round_ended(winner: Rider)
## El corral se empezó a achicar.
signal corral_shrinking
## Muerte súbita: la soga ya no rebota.
signal sudden_death_started
## Alguien llegó a las rondas que hacían falta.
signal match_ended(winner: Rider)

enum State { COUNTDOWN, FIGHT, ROUND_END, MATCH_END }

const COUNTDOWN_TIME := 3.0
## Lo que se queda mostrando quién ganó la ronda antes de la siguiente (s).
const ROUND_END_TIME := 3.0
## A los cuántos segundos de pelea se empieza a achicar el corral, y cuánto
## tarda en llegar al mínimo (s): lo mismo con el corral grande (muchos
## surfistas) que con el chico, así las rondas duran parecido.
const SHRINK_START := 6.0
const SHRINK_TIME := 20.0
## Hasta dónde se achica (m de radio); con una roca en el medio, lo que deja
## de lugar alrededor (ver min_radius).
const MIN_RADIUS := 8.0
const ROCK_ROOM := 7.0
## Con el corral en el mínimo, a los cuántos segundos es muerte súbita.
const SUDDEN_DEATH_AFTER := 4.0
## En la muerte súbita el corral se sigue cerrando, a esto (m/s).
const SUDDEN_SHRINK_SPEED := 1.0
## A esta distancia de las boyas (m, hacia adentro) ya se toca la soga.
const EDGE_MARGIN := 0.9
## Sale del corral el que llega a la soga todavía resbalando hacia afuera por
## un choque a más de esto (m/s)...
const PUSH_OUT_SPEED := 2.0
## ...de un choque de hace menos de esto (s).
const PUSH_WINDOW := 2.5
## Al salir, sigue resbalando hacia afuera por lo menos a esto (m/s): queda
## del otro lado de la soga, no encima. Y como mucho a OUT_SLIDE_MAX: no llega
## a los botes.
const OUT_SLIDE := 5.0
const OUT_SLIDE_MAX := 9.0
## A quién se le anota: el último que lo chocó o lo volteó, hasta hace esto (s).
const CREDIT_TIME := 5.0
## Contra la soga (como las corcheras de la carrera, ver Course): cuánto lo
## mete hacia adentro al enderezarlo, cuánta velocidad pierde y cuánto rebota
## hacia el centro, según qué tan de frente pegó (solo al primer toque).
const EDGE_INWARD := 0.12
const EDGE_SPEED_LOSS := 0.2
const EDGE_BOUNCE := 0.35
## Turbo: cada ronda se empieza con una carga y las demás se recargan solas,
## una cada tantos segundos.
const TURBO_REFILL_TIME := 6.0
## La salida: a esta parte del radio del corral, en ronda.
const START_RING := 0.62

@export var world_path: NodePath

var state: State = State.COUNTDOWN
## Ronda que se está jugando (1, 2, 3...).
var round_number: int = 0
## Rondas ganadas por cada surfista.
var wins: Dictionary = {}
## Los que siguen adentro del corral en esta ronda.
var alive: Array[Rider] = []
## Radio del corral ahora (m, hasta las boyas) y con el que empieza cada ronda.
var radius: float = 30.0
var start_radius: float = 30.0
## El centro del corral.
var center := Vector3.ZERO
var sudden_death: bool = false
## El que ganó la partida (null mientras se juega).
var winner: Rider = null
## El que ganó la última ronda (null: nadie).
var round_winner: Rider = null
var map: Dictionary = {}
var world: SumoWorld
var water: Water
## La roca del medio (null si el mapa no tiene).
var rock: Rock = null

var _countdown: float = COUNTDOWN_TIME
var _last_tick: int = -1
var _fight_time: float = 0.0
var _min_time: float = 0.0
var _round_end: float = 0.0
var _shrinking: bool = false
var _time: float = 0.0
## Último que chocó o volteó a cada uno: surfista -> [quién, cuándo, si fue un
## choque (no un derrape)].
var _hits: Dictionary = {}
## Los que están tocando la soga (el primer toque frena un poco; los demás no).
var _on_edge: Dictionary = {}


func default_config() -> RaceConfig:
	return RaceConfig.sumo()


func config_for_players() -> RaceConfig:
	return RaceConfig.sumo(config.slots.size())


func _ready() -> void:
	add_to_group("sumo_match")
	world = get_node_or_null(world_path) as SumoWorld
	water = get_parent().get_node_or_null("Water") as Water
	map = SumoMaps.map_for(config.sumo_map)
	_setup_input()
	var n := config.slots.size()
	start_radius = SumoMaps.start_radius(n, map)
	radius = start_radius
	for i in n:
		var spot := start_spot(i, n, 1)
		var r := spawn_rider(config.slots[i], spot[0], spot[1], &"riding")
		wins[r] = 0
		r.bumped_other.connect(_on_hit.bind(r, true))
		r.drift_hit.connect(_on_hit.bind(r, false))
	if world:
		rock = world.rock
	var waves := get_parent().get_node_or_null("WaveManager") as WaveManager
	if waves:
		# Sin olas grandes: solo el mar de fondo.
		waves.set_mode(GameSettings.WaveMode.SURGES)
		waves.set_amplitude_scale(0.0, true)
		waves.enabled = false
	DayTime.apply(get_parent(), config.time_of_day)
	if with_warmup:
		var warm := ShaderWarmup.new()
		warm.name = "ShaderWarmup"
		add_child(warm)
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.race_started()
		audio.connect_race(self)
	_begin_round()


## Choques de pelea (ver Rider.sumo_bumps); sin rebufo.
func _before_add(rider: Rider) -> void:
	rider.sumo_bumps = true


## Los bots del sumo: SumoBot (aparte del bot de carrera).
func _make_bot(slot: RacerSlot) -> BaseController:
	var bot := SumoBot.new()
	bot.difficulty = slot.difficulty
	return bot


## Hasta dónde se achica el corral en este mapa (m).
func min_radius() -> float:
	return maxf(MIN_RADIUS, float(map.get("rock", 0.0)) + ROCK_ROOM)


## Hasta dónde se cierra en la muerte súbita (m): no queda agua adentro (la
## soga llega al centro o a la roca).
func final_radius() -> float:
	return float(map.get("rock", 0.0)) + EDGE_MARGIN


## Lo más que puede durar una ronda (s de pelea): para entonces el corral se
## cerró del todo.
func longest_round() -> float:
	return SHRINK_START + SHRINK_TIME + SUDDEN_DEATH_AFTER \
		+ (min_radius() - final_radius()) / SUDDEN_SHRINK_SPEED


## A qué velocidad se achica el corral (m/s).
func shrink_speed() -> float:
	return maxf(start_radius - min_radius(), 0.0) / SHRINK_TIME


## La salida del surfista `i` de `n` en la ronda `number`: [posición, rumbo].
## En ronda alrededor del centro, mirando hacia adentro (girados lo que diga el
## mapa: `twist`). Cada ronda la ronda entera gira un poco: no se sale siempre
## del mismo lugar.
func start_spot(i: int, n: int, number: int) -> Array:
	var a := TAU * float(i) / maxf(n, 1.0) + 0.7 * float(number)
	var out := Vector3(cos(a), 0.0, sin(a))
	var inward := atan2(out.x, out.z)
	return [center + out * start_radius * START_RING, inward + float(map.get("twist", 0.0))]


func wins_of(rider: Rider) -> int:
	return int(wins.get(rider, 0))


func is_alive(rider: Rider) -> bool:
	return alive.has(rider)


## Distancia (m) de `p` a la soga, hacia adentro (negativa: afuera).
func room_at(p: Vector3) -> float:
	return radius - EDGE_MARGIN - Vector2(p.x - center.x, p.z - center.z).length()


## Todos a la salida, parados, con una carga de turbo, y la cuenta regresiva.
func _begin_round() -> void:
	round_number += 1
	state = State.COUNTDOWN
	_countdown = COUNTDOWN_TIME
	_last_tick = -1
	_fight_time = 0.0
	_min_time = 0.0
	_shrinking = false
	sudden_death = false
	round_winner = null
	radius = start_radius
	_hits.clear()
	_on_edge.clear()
	alive = racers.duplicate()
	for i in racers.size():
		var r := racers[i]
		var spot := start_spot(i, racers.size(), round_number)
		_place(r, spot[0], spot[1])
		r.sidelined = false
		r.race_finished = false
		r.controls_locked = true
		r.reset_nitro()
		r.add_nitro(Rider.TURBO_CHARGE)
	if world:
		world.set_radius(radius, true)
	round_started.emit(round_number)


## Pone a `r` parado en `at`, mirando a `heading`, quieto.
func _place(r: Rider, at: Vector3, heading: float) -> void:
	if r.state_machine.current_name != &"riding":
		r.state_machine.transition_to(&"riding")
	r.position = Vector3(at.x, 0.0, at.z)
	r.position.y = r.water_height()
	r.heading = heading
	r.rotation.y = heading
	r.speed = 0.0
	r.vertical_speed = 0.0
	r.grounded = true
	r.shove = Vector3.ZERO
	r.motivation_timer = 0.0
	r.turbo_time = 0.0
	r.reset_steer()


## Termina la cuenta regresiva ya (para tests).
func skip_countdown() -> void:
	if state == State.COUNTDOWN:
		_start_fight()


func _start_fight() -> void:
	state = State.FIGHT
	for r in racers:
		r.controls_locked = false
	countdown_tick.emit(0)


## En pasos fijos, después de que se movieron los surfistas (el nodo va
## después de ellos en la escena): igual con cualquier FPS.
func _physics_process(delta: float) -> void:
	_time += delta
	match state:
		State.COUNTDOWN:
			_countdown -= delta
			var tick := ceili(_countdown)
			if tick != _last_tick and tick > 0:
				_last_tick = tick
				countdown_tick.emit(tick)
			if _countdown <= 0.0:
				_start_fight()
		State.FIGHT:
			_fight_time += delta
			_update_corral(delta)
			for r in alive:
				if not r.is_fallen():
					r.add_nitro(Rider.TURBO_CHARGE / TURBO_REFILL_TIME * delta)
		State.ROUND_END:
			_round_end -= delta
			if _round_end <= 0.0:
				if winner:
					state = State.MATCH_END
					match_ended.emit(winner)
				else:
					_begin_round()
				return
	for r in alive.duplicate():
		_hit_rock(r)
		_check_edge(r)
	if state == State.FIGHT and alive.size() <= 1:
		_end_round(alive[0] if alive.size() == 1 else null)


## El corral se achica (y, en el mínimo, llega la muerte súbita).
func _update_corral(delta: float) -> void:
	var smallest := min_radius()
	if sudden_death:
		radius = maxf(final_radius(), radius - SUDDEN_SHRINK_SPEED * delta)
	elif _fight_time >= SHRINK_START and radius > smallest:
		if not _shrinking:
			_shrinking = true
			corral_shrinking.emit()
		radius = maxf(smallest, radius - shrink_speed() * delta)
	elif radius <= smallest:
		_min_time += delta
		if _min_time >= SUDDEN_DEATH_AFTER:
			sudden_death = true
			sudden_death_started.emit()
	if world:
		world.set_radius(radius)


## La roca del medio: parado, chocarla te tira de la tabla (queda al lado, en
## el agua); caído (o con la ronda ya terminada), no se la atraviesa.
func _hit_rock(r: Rider) -> void:
	if rock == null or not rock.is_hitting(r, water):
		return
	if r.is_fallen() or state != State.FIGHT:
		var at := rock.edge_position_for(r)
		r.position.x = at.x
		r.position.z = at.z
	else:
		r.crash(rock.safe_position_for(r))


## La soga: al que llega solo, lo rebota; al que llega empujado o caído (o en
## muerte súbita), lo deja afuera.
func _check_edge(r: Rider) -> void:
	var flat := Vector2(r.position.x - center.x, r.position.z - center.z)
	var d := flat.length()
	var limit := radius - EDGE_MARGIN
	if d <= limit:
		if d < limit - 1.5:
			_on_edge.erase(r)
		return
	var out := flat / d
	var out3 := Vector3(out.x, 0.0, out.y)
	var push := r.shove.dot(out3)
	if state == State.FIGHT and (sudden_death or r.is_fallen() or (push > PUSH_OUT_SPEED and _pushed(r))):
		_eliminate(r, out3, push)
		return
	# Rebota: queda de este lado, sin el empujón hacia afuera.
	r.position.x = center.x + out.x * limit
	r.position.z = center.z + out.y * limit
	if push > 0.0:
		r.shove -= out3 * push
	_slide_along_edge(r, out)


## true si a `r` lo chocaron hace poco (el empujón que trae es de un choque,
## no el rebote de la soga ni el retroceso de chocar él a otro).
func _pushed(r: Rider) -> bool:
	if not _hits.has(r):
		return false
	var hit: Array = _hits[r]
	return bool(hit[2]) and _time - float(hit[1]) <= PUSH_WINDOW


## Contra la soga, solo: nunca se traba. Lo endereza a lo largo del borde
## (para el lado al que ya iba, apenas hacia adentro) y lo deja resbalar pegado
## a las boyas. Frena un poco y rebota hacia el centro una sola vez, al primer
## toque.
func _slide_along_edge(r: Rider, out: Vector2) -> void:
	var f := r.forward()
	var fwd := Vector2(f.x, f.z)
	var into := fwd.dot(out)
	var first_touch := not _on_edge.has(r)
	_on_edge[r] = true
	if into <= 0.0:
		return
	var along := Vector2(-out.y, out.x)
	var side := along.dot(fwd)
	if absf(side) < 0.05:
		# De frente: para el lado al que venía doblando (o cualquiera).
		side = r.current_steer() * along.dot(Vector2(r.right().x, r.right().z))
	if side < 0.0:
		along = -along
	var dir := (along - out * EDGE_INWARD).normalized()
	r.heading = atan2(-dir.x, -dir.y)
	if first_touch:
		r.speed *= 1.0 - EDGE_SPEED_LOSS * into
		var bounce := -out * r.speed * into * EDGE_BOUNCE
		r.shove += Vector3(bounce.x, 0.0, bounce.y)


## `r` pasó la soga: queda afuera de la ronda, en el agua del otro lado.
func _eliminate(r: Rider, out: Vector3, push: float) -> void:
	alive.erase(r)
	_on_edge.erase(r)
	r.sidelined = true
	r.controls_locked = true
	if not r.is_fallen():
		r.fall()
	# Solo resbala hacia afuera (no sigue de largo para donde iba).
	r.speed = 0.0
	r.shove = out * clampf(push, OUT_SLIDE, OUT_SLIDE_MAX)
	var by: Rider = null
	if _hits.has(r):
		var hit: Array = _hits[r]
		if _time - float(hit[1]) <= CREDIT_TIME and is_instance_valid(hit[0]):
			by = hit[0]
	rider_out.emit(r, by)


## `hitter` chocó (o volteó con el derrape) a `victim`.
func _on_hit(victim: Rider, hitter: Rider, bump: bool) -> void:
	_hits[victim] = [hitter, _time, bump]


func _end_round(who: Rider) -> void:
	state = State.ROUND_END
	_round_end = ROUND_END_TIME
	round_winner = who
	if who:
		wins[who] = wins_of(who) + 1
		who.controls_locked = true
		who.race_finished = true
		if wins_of(who) >= config.sumo_wins:
			winner = who
	round_ended.emit(who)


## Surfistas ordenados por rondas ganadas (el que más, primero).
func ranking() -> Array[Rider]:
	var list: Array[Rider] = []
	list.assign(racers)
	list.sort_custom(func(a: Rider, b: Rider) -> bool:
		if wins_of(a) != wins_of(b):
			return wins_of(a) > wins_of(b)
		return racers.find(a) < racers.find(b)
	)
	return list


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		if state == State.MATCH_END and key.physical_keycode == KEY_R:
			restart()
			return
		if state == State.MATCH_END and key.physical_keycode == KEY_C:
			back_to_menu()
			return
		_handle_common_key(key)
		return
	for slot in config.slots:
		var p := InputSetup.prefix(slot.player_index)
		if InputMap.has_action(p + "start") and event.is_action_pressed(p + "start"):
			if state == State.MATCH_END:
				restart()
			else:
				toggle_pause()
			return
