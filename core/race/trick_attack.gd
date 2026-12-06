class_name TrickAttack
extends GameSession
## Modo trucos: hacer la mayor cantidad de puntos con trucos antes de que se
## termine el tiempo (cuenta para abajo; por defecto 2 minutos).
##
## - Los trucos dan puntos, no nitro (no hay turbo). La motivación sí queda
##   (derrapar y tirar al de atrás te da velocidad), y completar un truco
##   también la da.
## - Más combo vale más que proporcional (ver `points_for`). Aterrizaje limpio:
##   todo; justo: menos (TIGHT_MULT). Si te caés, perdés los puntos de ese salto.
## - Al terminar: el puntaje y los mejores del mapa (con ese tiempo).
## - Olas: de distintos tamaños a la vez (chicas, medianas y gigantes), que
##   nacen alrededor y van para cualquier lado: hay que buscarlas. Sin techo
##   invisible en los saltos.
## - Cada LIP_EVERY segundos, una ola de borde (larga y alta): si llegás a la
##   cresta desde atrás, te lleva por el borde con un minijuego de equilibrio
##   (ver el estado `lip`). Es un truco exótico (ver ExoticTrick: puntos
##   mientras se hace, música que sube, bonus y motivación al completarlo; si te
##   caés, te quedás con lo juntado). Dura hasta el final de la cresta.
## - Combos (ver TrickCombo): los trucos hechos uno atrás del otro (en el aire,
##   exóticos, trucazos) se encadenan y cada uno sube el multiplicador de todo
##   lo que se suma. Mientras el combo vive, el surfista sigue motivado. Con
##   trucos en el aire y todos los exóticos de siempre en la misma cadena:
##   COMBO MAXIMO.
## - Tiempo extra: al llegar el reloj a cero, el que está en medio de algo que
##   suma (en el aire, en un borde, en un tubo) lo termina; los demás quedan
##   quietos enseguida (ver `in_action` y State.OVERTIME).
## - Cada tanto pasa algo grande (ver TrickEvents): un crucero para saltar,
##   una ballena para surfear.
##
## Por ahora se juega solo (J1). Pensado para después: bots y otros jugadores
## (un puntaje por surfista: `scores` ya va por surfista), el clima que cambia
## durante la partida.

signal countdown_tick(value: int)
signal started
## Sumó puntos (gained) con un truco; total es lo que lleva.
signal scored(rider: Rider, gained: int, total: int, clean: bool)
## Salió una ola de borde (el HUD avisa).
signal lip_wave_spawned(wave: Swell)
## Se terminó el tiempo. rank: puesto entre los mejores (-1 = no entró).
signal finished(score: int, rank: int)
## El combo de `rider` sumó un truco (ver TrickCombo; el HUD lo muestra).
signal combo_changed(rider: Rider, combo: TrickCombo)
## Se cortó el combo (se cayó o se le pasó el tiempo): lo que había sumado.
signal combo_ended(rider: Rider, points: int, mult: float, links: int)
## COMBO MAXIMO: todos los trucos en la misma cadena.
signal combo_maximo(rider: Rider, bonus: int)
## Un trucazo de los eventos (saltar el crucero, etc.): `text` es el cartel.
signal trucazo(rider: Rider, kind: StringName, text: String, gained: int)
## El reloj llegó a cero pero alguien sigue en medio de un truco.
signal overtime_started

## OVERTIME: tiempo extra (el reloj en cero; juegan solo los que estaban en
## medio de un truco, hasta que lo terminan). Va al final para no cambiar los
## números de los otros estados (el registro los guarda).
enum State { COUNTDOWN, PLAYING, FINISHED, OVERTIME }

## Puntos por cada tiempo de truco (×1). Ver `points_for`.
const BASE_POINTS := 100
## Aterrizaje justo: esta parte de los puntos.
const TIGHT_MULT := 0.5
const COUNTDOWN_TIME := 3.0
## Olas de borde: con LIP_ANY_WAVE, toda ola de LIP_MIN_HEIGHT m o más (por
## ahora 0: todas) se engancha si se llega a su cresta desde atrás (y dura lo
## que le queda de cresta, o de vida). Si no da para recorrerla LIP_MIN_TIME
## segundos, lanza por arriba. Con LIP_SPECIAL_WAVES, además sale cada
## LIP_EVERY segundos una ola de borde especial (larga, con rocío). Por ahora:
## todas, sin la especial (para probar cómo queda).
const LIP_ANY_WAVE := true
const LIP_SPECIAL_WAVES := false
const LIP_MIN_HEIGHT := 0.0
## Hace falta poder recorrerla al menos esto (s) para engancharse.
const LIP_MIN_TIME := 1.5
## Ola de borde: la primera a los LIP_FIRST segundos, después cada LIP_EVERY.
const LIP_FIRST := 10.0
const LIP_EVERY := 20.0
## Para probar: una flecha en el borde de la pantalla apunta a la ola de borde
## (y un cartel cuando sale). La idea es sacarla: con el rocío de la cresta
## (LipWaveSpray) ya se tiene que reconocer.
const SHOW_LIP_POINTER := true
## Tubos: una ola de TUBE_MIN_HEIGHT m o más no rompe sola. Si el surfista
## pasa de costado por debajo del labio (por la cara de adelante, abajo de la
## cresta, andando a lo largo de la ola), la ola rompe en tubo ahí mismo, justo
## delante de él, y queda adentro (estado `barrel`, un truco exótico: ver
## ExoticTrick). Rompe como un pico, para los dos lados (ver Swell.peel_from):
## el punto de rotura corre por la cresta (PEEL_SPEED) hacia donde iba él, con
## el tubo abierto detrás (BARREL_LEN) y la ola que se cae más atrás.
const TUBE_MIN_HEIGHT := 6.0
## Dónde engancha: delante de la cresta, hasta TUBE_CATCH_FRONT veces el ancho
## de la ola, donde el agua está a menos de TUBE_CATCH_LOW de la altura (abajo
## del labio, no arriba: arriba engancha la ola de borde). Andando a lo largo
## de la ola (el ángulo con la cresta, de frente o de espaldas, como mucho
## TUBE_CATCH_ANGLE rad) y con al menos TUBE_ROOM m de cresta por delante.
const TUBE_CATCH_FRONT := 0.35
const TUBE_CATCH_LOW := 0.6
const TUBE_CATCH_ANGLE := 1.0
const TUBE_ROOM := 18.0
const PEEL_SPEED := 10.0
## El estado del tubo (dónde va el bolsillo y dónde termina).
const BarrelState := preload("res://core/rider/states/state_barrel.gd")
const LipState := preload("res://core/rider/states/state_lip.gd")
const BARREL_LEN := 28.0
## Cuánto tarda en formarse el tubo (s): primero la ola se para (la cara sube
## hasta hacerse pared) y después el labio se tira hacia adelante y cae. La
## forma (Swell.curl) sigue BARREL_FORM_POW: despacio al principio, así la
## parte en que la cara se para no es de golpe. Y cuánto tarda en deshacerse
## al final.
const BARREL_START := 2.4
const BARREL_FORM_POW := 1.3
const TUBE_FADE := 2.5
## Lo que dura el tubo: una vez que tapa al surfista (BarrelState.FORMED),
## al menos TUBE_RIDE s hasta que acelera hacia el ojo. Si no queda ola para
## eso, la ola se alarga hacia adelante (hacia donde rompe) mientras él está
## adentro, como una ola de verdad que sigue creciendo de un lado mientras
## rompe del otro: la punta de adelante se estira a lo sumo a EXTEND_SPEED m/s
## (la de atrás queda donde estaba), hasta MAX_HALF_LENGTH m de media cresta.
## EXTEND_MARGIN: los metros de más (para no quedar justo).
const TUBE_RIDE := 4.0
const EXTEND_SPEED := 18.0
const EXTEND_MARGIN := 2.0
const MAX_HALF_LENGTH := 150.0
## Concentración: yendo derecho, sin girar (para cualquier lado: no hace falta
## tener una ola adelante), se va cargando: al segundo (FOCUS_DELAY) la velocidad
## empieza a subir y en FOCUS_RAMP segundos llega al doble (Rider.focus y
## FOCUS_SPEED_MULT); con ella aparecen las rayas de velocidad y la cámara se
## aleja. Hasta FOCUS_STRICT_AT (×1,5) hay tolerancia: moverse apenas para
## los costados no la corta (solo girar más de FOCUS_STEER). Desde ahí, solo
## se mantiene yendo totalmente recto (girar más de FOCUS_STEER_STRICT la
## corta). Al cortarse se descarga de a poco (FOCUS_DRAIN veces más rápido de
## lo que carga), no de golpe.
const FOCUS_STEER := 0.85
const FOCUS_STEER_STRICT := 0.06
const FOCUS_STRICT_AT := 0.5
const FOCUS_DELAY := 1.0
const FOCUS_RAMP := 4.0
const FOCUS_DRAIN := 2.5
## Para engancharse al borde hay que querer (antes pasaba sin querer, al
## cruzar cualquier ola): arriba de todo (LIP_CATCH_UP de la altura o más),
## tocando la espuma de la cresta (de LIP_CATCH_BACK veces el ancho por detrás
## a LIP_CATCH_FRONT por delante) y andando A LO LARGO de la cresta: a lo sumo
## LIP_CATCH_ANGLE rad con ella (más cruzado, la ola lo lanza por arriba como
## siempre). O cayendo de un salto justo sobre la cresta, con el truco ya
## soltado (a menos de LIP_CATCH_HEIGHT m del agua): ahí engancha venga como
## venga (menos de frente contra la ola).
const LIP_CATCH_UP := 0.82
const LIP_CATCH_FRONT := 0.3
const LIP_CATCH_BACK := 0.45
const LIP_CATCH_ANGLE := 0.6
const LIP_CATCH_HEIGHT := 1.6
## Un tubo o un borde no empiezan si la ola va a llegar cerca de una isla
## (donde el agua la apaga) antes de este tiempo (s).
const LAND_LOOK_AHEAD := 14.0
## Tiempo extra: como mucho esto (s), por si algo no termina nunca.
const OVERTIME_MAX := 45.0
## La salida: mientras dura la cuenta regresiva, los surfistas van remando
## acostados desde la playa (ver Rider.paddle_out); con el "¡Ya!" se paran.
const PADDLE_OUT := 0.75
## Récords: los mejores TOP puntajes de cada mapa y duración.
const SAVE_PATH := "user://trucos.cfg"
const TOP := 3

@export var world_path: NodePath

var state: State = State.COUNTDOWN
## Segundos que quedan (cuenta para abajo).
var time_left: float = 120.0
## Puntos de cada surfista.
var scores: Dictionary = {}
## Mejores puntajes del mapa con esta duración (al terminar, ya con el nuevo).
var top: Array = []
var world: Node3D
var _countdown: float = COUNTDOWN_TIME
var _last_tick: int = -1
var waves: WaveManager
var water: Water
## La ola de borde de ahora (null si no hay) y cuánto falta para la próxima.
var lip_wave: Swell = null
var _lip_timer: float = LIP_FIRST
## Puntos del borde que todavía no llegan a uno entero (por surfista).
## Trucos exóticos (ver ExoticTrick): puntos que todavía no llegan a uno
## entero (por surfista).
var _exotic_points: Dictionary = {}
## Una ola gigante empieza a romper en tubo (el HUD avisa).
signal barrel_started(wave: Swell)
## La ola que está rompiendo en tubo (null si no hay).
var barrel_wave: Swell = null
## Cuánto se formó el tubo que está rompiendo (0..1, en BARREL_START s).
var _barrel_form: float = 0.0
## Cuánto le queda al tubo armado antes del tramo final (s; ver TUBE_RIDE).
var _ride_left: float = 0.0
## Concentración: cuánto hace que va derecho (por surfista).
var _focus_time: Dictionary = {}
## Velocidad mínima para concentrarse (m/s).
const FOCUS_MIN_SPEED := 4.0
## El combo de cada surfista (ver TrickCombo).
var combos: Dictionary = {}
## El mejor combo de cada surfista en la partida: {mult, points, links}.
var best_combos: Dictionary = {}
## Trucos exóticos: lo que lleva juntado en el que está haciendo (sin
## multiplicar) y cuánto hace que lo empezó (s), por surfista: de eso sale el
## bonus al completarlo (ver ExoticTrick.bonus_for).
var _exotic_earned: Dictionary = {}
var _exotic_time: Dictionary = {}
## Tiempo extra: los que siguen jugando (estaban en medio de un truco) y
## cuánto lleva (s).
var _overtime: Array[Rider] = []
var _overtime_time: float = 0.0
## Los eventos de la partida (el crucero, la ballena; ver TrickEvents).
var events: TrickEvents
## Empezó la concentración (el HUD avisa).
signal focus_started(rider: Rider)
## Registro (ver TrickRecorder): se marcó un momento (Tab: número y qué pasa
## con el tubo en la ola más cerca) y se descargó (L: dónde quedó).
signal report_marked(n: int, tube: String)
signal record_downloaded(where: String)
## Registro de la partida (tecla L: descargar; Tab: marcar un momento).
var recorder: TrickRecorder


func default_config() -> RaceConfig:
	return RaceConfig.tricks()


func config_for_players() -> RaceConfig:
	return RaceConfig.tricks()


func _ready() -> void:
	world = get_node_or_null(world_path) as Node3D
	_setup_input()
	time_left = float(config.trick_seconds)
	top = top_scores(map_id(), config.trick_seconds)
	var tw := world as TrickWorld
	var n := config.slots.size()
	for i in n:
		var spot: Array = tw.spawn_point(i, n) if tw else [Vector3(i * 6.0, 0.0, 0.0), 0.0]
		# Salen acostados sobre la tabla, remando desde la playa (PADDLE_OUT);
		# con el "¡Ya!" se paran.
		var r := spawn_rider(config.slots[i], spot[0], spot[1], &"paddling")
		scores[r] = 0
		combos[r] = TrickCombo.new()
		r.controls_locked = true
		r.paddle_out = PADDLE_OUT
		r.intro_view = 1.0
		r.trick_landed.connect(_on_trick_landed.bind(r))
		r.exotic_started.connect(_on_exotic_started.bind(r))
		r.exotic_finished.connect(_on_exotic_finished.bind(r))
		r.lip_exited.connect(_on_lip_exited.bind(r))
		r.fell.connect(_on_fell.bind(r))
		r.landed.connect(_on_landed.bind(r))
	water = get_parent().get_node_or_null("Water") as Water
	waves = get_parent().get_node_or_null("WaveManager") as WaveManager
	if waves:
		waves.set_mode(GameSettings.WaveMode.SURGES)
		waves.trick_mode = true
		# Los tamaños son los del modo trucos (TRICK_SIZES), sin escalar.
		waves.set_amplitude_scale(1.0, true)
	DayTime.apply(get_parent(), config.time_of_day)
	recorder = TrickRecorder.new()
	recorder.name = "Recorder"
	recorder.session = self
	add_child(recorder)
	events = TrickEvents.new()
	events.name = "Events"
	events.session = self
	add_child(events)
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.race_started()
		audio.connect_race(self)
		audio.connect_events(events)


## Tab: marca este momento en el registro (para contar después qué pasó: "en
## la marca 4 la ola tendría que haber hecho tubo"). Devuelve la marca.
func mark_report() -> Dictionary:
	if recorder == null:
		return {}
	var m := recorder.mark()
	report_marked.emit(int(m.n), str(m.tube))
	return m


## L: descarga el registro (con las marcas). Devuelve dónde quedó.
func download_record() -> String:
	if recorder == null:
		return ""
	var where := recorder.download()
	record_downloaded.emit(where)
	return where


## Sin nitro (los trucos dan puntos), sin techo invisible en los saltos, y
## las olas lanzan según su tamaño (también pasándolas por arriba desde atrás).
func _before_add(rider: Rider) -> void:
	rider.nitro_enabled = false
	rider.air_ceiling = false
	rider.wave_sized_launch = true


## Nombre interno del mapa (para los récords).
func map_id() -> String:
	return String(TrickWorld.map_for(config.trick_map).id)




## Puntos de un salto con `spins` tiempos de truco: cada tiempo vale más que
## el anterior (×1 = 100, ×2 = 300, ×3 = 600, ×5 = 1500, ×10 = 5500). Con
## aterrizaje justo, la mitad.
static func points_for(spins: int, clean: bool) -> int:
	if spins <= 0:
		return 0
	var p := BASE_POINTS * spins * (spins + 1) / 2
	return p if clean else roundi(p * TIGHT_MULT)


func score_of(rider: Rider) -> int:
	return int(scores.get(rider, 0))


## El combo de `rider` (ver TrickCombo).
func combo_of(rider: Rider) -> TrickCombo:
	if not combos.has(rider):
		combos[rider] = TrickCombo.new()
	return combos[rider]


## true si lo que hace `rider` ahora suma puntos: se está jugando, o es tiempo
## extra y él es de los que siguen.
func can_score(rider: Rider) -> bool:
	return state == State.PLAYING or (state == State.OVERTIME and _overtime.has(rider))


## true si `r` está en medio de algo que suma puntos: un truco exótico (un
## borde, un tubo...) o en el aire en un salto de los que dejan hacer trucos
## (no el saltito). Mientras tanto el combo no se le vence y, si se termina el
## tiempo, lo puede terminar (tiempo extra).
func in_action(r: Rider) -> bool:
	if r.is_fallen():
		return false
	if r.exotic != ExoticTrick.Kind.NONE:
		return true
	return not r.grounded and r.can_trick and r.state_machine.current_name == &"airborne"


## Suma `base` puntos a `rider`, multiplicados por su combo. Devuelve lo que sumó.
func _add_points(rider: Rider, base: float) -> int:
	var c := combo_of(rider)
	var gained := roundi(base * c.mult)
	scores[rider] = score_of(rider) + gained
	c.points += gained
	return gained


## Suma un truco al combo de `rider` (sube el multiplicador).
func _add_link(rider: Rider, kind: StringName) -> TrickCombo:
	var c := combo_of(rider)
	c.add(kind)
	combo_changed.emit(rider, c)
	return c


func _on_trick_landed(spins: int, rider: Rider) -> void:
	if not can_score(rider):
		return
	var clean := rider.last_landing_clean
	# Completar un truco (sin caerse) da motivación: un rato más rápido.
	rider.trigger_motivation()
	var c := _add_link(rider, TrickCombo.AIR)
	c.complete(TrickCombo.AIR)
	var gained := _add_points(rider, points_for(spins, clean))
	scored.emit(rider, gained, score_of(rider), clean)
	_check_maximo(rider)


## Un trucazo de los eventos (saltar el crucero, el salto de la ballena...):
## `base` puntos por el combo, y un eslabón más. Devuelve lo que sumó.
func award_trucazo(rider: Rider, kind: StringName, text: String, base: int) -> int:
	if not can_score(rider):
		return 0
	rider.trigger_motivation()
	var c := _add_link(rider, kind)
	c.complete(kind)
	var gained := _add_points(rider, base)
	trucazo.emit(rider, kind, text, gained)
	scored.emit(rider, gained, score_of(rider), true)
	_check_maximo(rider)
	return gained


## COMBO MAXIMO: la cadena ya tiene trucos en el aire y todos los exóticos de
## siempre (ver TrickCombo.maximo_ready). Una vez por combo.
func _check_maximo(rider: Rider) -> void:
	var c := combo_of(rider)
	if not c.maximo_ready():
		return
	c.maximo = true
	scores[rider] = score_of(rider) + TrickCombo.MAXIMO_BONUS
	c.points += TrickCombo.MAXIMO_BONUS
	combo_maximo.emit(rider, TrickCombo.MAXIMO_BONUS)
	scored.emit(rider, TrickCombo.MAXIMO_BONUS, score_of(rider), true)


## El combo sigue mientras hace algo que suma; entre un truco y otro corre el
## tiempo (TrickCombo.WINDOW). Mientras vive, sigue motivado.
func _update_combo(r: Rider, delta: float) -> void:
	var c := combo_of(r)
	if not c.active():
		return
	if in_action(r):
		# En un truco exótico el tiempo se renueva; en el aire, espera.
		if r.exotic != ExoticTrick.Kind.NONE:
			c.time_left = TrickCombo.WINDOW
		return
	c.time_left -= delta
	if c.time_left <= 0.0:
		_end_combo(r)
		return
	r.motivation_timer = maxf(r.motivation_timer, c.time_left)


## Se cortó el combo de `r` (se cayó, se le pasó el tiempo, terminó la partida).
func _end_combo(r: Rider) -> void:
	var c := combo_of(r)
	if not c.active():
		return
	var best: Dictionary = best_combos.get(r, {})
	if c.chained() and c.points > int(best.get("points", 0)):
		best_combos[r] = {"points": c.points, "mult": c.mult, "links": c.links.size(), "chain": c.chain_text(8), "maximo": c.maximo}
	var points := c.points
	var mult := c.mult
	var links := c.links.size()
	c.clear()
	combo_ended.emit(r, points, mult, links)


## El mejor combo de `rider` en la partida: {points, mult, links, chain,
## maximo} (vacío si no encadenó ninguno).
func best_combo_of(rider: Rider) -> Dictionary:
	return best_combos.get(rider, {})


func _on_fell(rider: Rider) -> void:
	_end_combo(rider)
	# El combo era lo que lo tenía motivado.
	rider.motivation_timer = 0.0


## Cuándo tocó el agua por última vez al caer de un salto de los que dejan
## hacer trucos (s de partida; para enganchar el borde al caer sobre la cresta).
var _landed_at: Dictionary = {}
var _clock: float = 0.0
## Recién caído de un salto, engancha el borde venga como venga durante esto (s).
const LIP_LAND_TIME := 0.25


func _on_landed(rider: Rider) -> void:
	if rider.can_trick:
		_landed_at[rider] = _clock


## En pasos fijos: la cuenta regresiva y el reloj, igual con cualquier FPS.
func _physics_process(delta: float) -> void:
	match state:
		State.COUNTDOWN:
			_countdown -= delta
			var tick := ceili(_countdown)
			if tick != _last_tick and tick > 0:
				_last_tick = tick
				countdown_tick.emit(tick)
			# La cámara arranca mirando la isla y termina detrás del surfista.
			for r in racers:
				r.intro_view = clampf(_countdown / COUNTDOWN_TIME, 0.0, 1.0)
			if _countdown <= 0.0:
				start()
		State.PLAYING:
			time_left = maxf(time_left - delta, 0.0)
			_play(delta)
			if time_left <= 0.0:
				_time_up()
		State.OVERTIME:
			_overtime_time += delta
			_play(delta)
			_update_overtime()


## Un paso de la partida (jugando o en tiempo extra).
func _play(delta: float) -> void:
	_clock += delta
	_update_exotic(delta)
	_update_lip(delta)
	_update_tubes(delta)
	for r in racers:
		_update_focus(r, delta)
		_update_combo(r, delta)


## El reloj llegó a cero: los que están en medio de algo que suma lo terminan
## (tiempo extra); los demás quedan quietos ya. Si no hay nadie, se terminó.
func _time_up() -> void:
	_overtime.clear()
	for r in racers:
		if in_action(r):
			_overtime.append(r)
		else:
			_stop(r)
	if _overtime.is_empty():
		finish()
		return
	state = State.OVERTIME
	_overtime_time = 0.0
	overtime_started.emit()


## Tiempo extra: cada uno juega hasta que termina lo que estaba haciendo.
func _update_overtime() -> void:
	for r in _overtime.duplicate():
		if not in_action(r):
			_stop(r)
			_overtime.erase(r)
	if _overtime.is_empty() or _overtime_time >= OVERTIME_MAX:
		finish()


## true si `r` sigue jugando en el tiempo extra.
func in_overtime(r: Rider) -> bool:
	return state == State.OVERTIME and _overtime.has(r)


## Se le terminó el tiempo: queda quieto.
func _stop(r: Rider) -> void:
	r.controls_locked = true
	r.focus = 0.0
	_focus_time[r] = 0.0


## Ola de borde: sale cada LIP_EVERY segundos (si no hay otra), engancha a
## quien llega a su cresta desde atrás y da puntos mientras lo lleva.
func _update_lip(delta: float) -> void:
	if lip_wave and (lip_wave.is_dead() or water == null or not water.swells.has(lip_wave)):
		lip_wave = null
	_lip_timer -= delta
	if LIP_SPECIAL_WAVES and _lip_timer <= 0.0:
		_lip_timer = LIP_EVERY
		var people := humans()
		if lip_wave == null and waves and not people.is_empty():
			var p := people[0].global_position
			lip_wave = waves.spawn_lip_wave(Vector2(p.x, p.z))
			if lip_wave == null:
				# No hubo lugar: prueba de nuevo enseguida.
				_lip_timer = 1.0
			else:
				add_lip_spray(lip_wave)
				lip_wave_spawned.emit(lip_wave)
	for r in racers:
		if r.on_lip():
			continue
		elif lip_wave and try_catch_lip(r, lip_wave):
			pass
		elif LIP_ANY_WAVE and water:
			for s in water.swells:
				if try_catch_lip(r, s):
					break


## El rocío de la cresta, para reconocer la ola de borde (ver LipWaveSpray).
func add_lip_spray(wave: Swell) -> LipWaveSpray:
	var spray := LipWaveSpray.new()
	spray.name = "LipSpray"
	spray.add_to_group("lip_spray")
	get_parent().add_child(spray)
	spray.setup(wave, water)
	return spray


## Tubos (uno a la vez): una ola gigante rompe en tubo cuando alguien pasa de
## costado por debajo del labio. Mientras rompe, otro que pase por debajo
## también entra. Cuando la rotura llega a la punta, la ola se deshace.
func _update_tubes(delta: float) -> void:
	if water == null:
		return
	if barrel_wave != null:
		if not water.swells.has(barrel_wave):
			barrel_wave = null
			return
		_barrel_form = move_toward(_barrel_form, 1.0, delta / BARREL_START)
		barrel_wave.curl = maxf(pow(_barrel_form, BARREL_FORM_POW), 0.01)
		if barrel_wave.curl >= BarrelState.FORMED:
			_ride_left = maxf(_ride_left - delta, 0.0)
		_extend_barrel(delta)
		for r in racers:
			try_enter_barrel(r)
		# Ya rompió toda: se deshace (si nadie sigue adentro).
		var done_at := barrel_wave.half_length + Swell.BARREL_THROAT
		var someone := false
		for r in racers:
			if r.barrel_wave == barrel_wave:
				someone = true
		if barrel_wave.peel_w * barrel_wave.peel_dir > done_at and not someone:
			barrel_wave.keep = false
			barrel_wave.fade_time = TUBE_FADE
			barrel_wave.retire()
			barrel_wave = null
		return
	for r in racers:
		for sw in water.swells:
			if try_start_tube(r, sw):
				return


## Mientras alguien va adentro: si no le queda ola para TUBE_RIDE s de tubo
## armado (más lo que falta para que se arme y el tramo final hacia el ojo),
## la ola se alarga hacia adelante, de a poco (ver Swell.extend_front).
func _extend_barrel(delta: float) -> void:
	var s := barrel_wave
	# Ya pasó su rato de tubo: lo que queda es el tramo final (no se alarga más;
	# si no, nunca llega a la punta).
	if _ride_left <= 0.0:
		return
	var along := -INF
	for r in racers:
		if r.barrel_wave == s and r.state_machine.current_name == &"barrel":
			along = maxf(along, float(r.state_machine.current.call("along")))
	if along == -INF:
		return
	var form_left := maxf(pow(BarrelState.FORMED, 1.0 / BARREL_FORM_POW) - _barrel_form, 0.0) * BARREL_START
	var want := BarrelState.EXIT_RUSH_AT + EXTEND_MARGIN + PEEL_SPEED * (form_left + _ride_left)
	var room := s.half_length - s.edge - BarrelState.END_MARGIN - along
	var grow := minf(minf(want - room, EXTEND_SPEED * delta), 2.0 * (MAX_HALF_LENGTH - s.half_length))
	if grow <= 0.0:
		return
	s.extend_front(grow)
	# Que dure hasta terminar de romper (hasta la punta nueva) y deshacerse.
	var travel := s.half_length - s.peel_w * s.peel_dir + Swell.BARREL_THROAT + BARREL_LEN + Swell.BARREL_COLLAPSE
	s.lifetime = maxf(s.lifetime, s.age + travel / PEEL_SPEED + s.fade_time + 2.0)


## Entrar al tubo: el que anda por el piso de adentro, debajo del labio (pasó
## por el hueco de adelante, o la rotura le pasó por encima).
func try_enter_barrel(r: Rider) -> bool:
	var s := barrel_wave
	if s == null or s.curl < 0.9 or r.in_tube() or r.on_lip():
		return false
	if r.is_fallen() or not r.grounded or r.controls_locked:
		return false
	# El que ya estuvo en este tubo (salió o se cayó) no vuelve a entrar: al
	# levantarse jugaba el mismo tubo otra vez.
	if r.last_barrel_wave == s or r.recovery_stage != Rider.RecoveryStage.STANDING:
		return false
	var uw := s.local_coords(Vector2(r.position.x, r.position.z))
	var rel := (uw.y - s.peel_w) * s.peel_dir
	if rel < -s.barrel_len + 2.0 or rel > 1.0:
		return false
	# Que todavía quede tubo por recorrer.
	if s.peel_w * s.peel_dir + rel > s.half_length - s.edge - 8.0:
		return false
	if not water.under_roof(r.position.x, r.position.z, r.position.y):
		return false
	r.barrel_wave = s
	r.state_machine.transition_to(&"barrel")
	return true


## true si la ola ya puede romper en tubo (grande, crecida, sin usar).
func ready_for_tube(s: Swell) -> bool:
	return tube_wave_problem(s) == ""


## Por qué la ola todavía no puede romper en tubo ("" si puede). Para el
## registro (ver TrickRecorder y la tecla Tab).
func tube_wave_problem(s: Swell) -> String:
	if s.max_amplitude < TUBE_MIN_HEIGHT:
		return "ola chica (%.1f m; mínimo %.0f m)" % [s.max_amplitude, TUBE_MIN_HEIGHT]
	if s.keep or s.lip_used:
		return "la ola ya se usó (borde o tubo)"
	if s.amplitude < s.max_amplitude * 0.95:
		return "todavía crece (%.0f%%)" % (100.0 * s.amplitude / s.max_amplitude)
	if s.breaking < 1.0:
		return "todavía no rompió"
	if s.lifetime - s.age <= s.fade_time + 1.0:
		return "se está por ir"
	if s.no_tricks:
		return "no es una ola para tubos"
	if heads_to_land(s, LAND_LOOK_AHEAD):
		return "va hacia una isla (ahí la ola se apaga)"
	return ""


## true si la cresta de `s`, avanzando como avanza, llega en `seconds` s a
## donde una isla apaga las olas.
func heads_to_land(s: Swell, seconds: float) -> bool:
	if water == null:
		return false
	var perp := Vector2(-s.direction.y, s.direction.x)
	var t := 0.0
	while t <= seconds:
		for k in 5:
			var w := lerpf(-s.half_length, s.half_length, k / 4.0)
			var p := s.center + s.direction * (s.crest_u() + s.speed * t) + perp * w
			if water.land_fade(p) < 0.999:
				return true
		t += 2.0
	return false


## Hacia dónde rompería la ola si `r` pasara por ahí (+1 / -1 a lo ancho: hacia
## donde va él), o 0 si no está pasando de costado por debajo del labio.
func tube_side(r: Rider, s: Swell) -> float:
	return tube_check(r, s).side


## Si `r` está pasando de costado por debajo del labio de `s` (sin mirar si la
## ola ya puede romper): {side: +1 / -1 / 0, problem: por qué no ("" si sí),
## y los números que se miran}. Para el registro también (ver TrickRecorder).
func tube_check(r: Rider, s: Swell) -> Dictionary:
	var p := Vector2(r.position.x, r.position.z)
	var uw := s.local_coords(p)
	var from_crest := uw.x - s.crest_u()
	var f := Vector2(r.forward().x, r.forward().z)
	var along := f.dot(Vector2(-s.direction.y, s.direction.x))
	var height := s.height_at(p) / maxf(s.amplitude, 0.01)
	var side := signf(along) if along != 0.0 else 1.0
	var end := s.half_length - s.edge - BarrelState.END_MARGIN
	var room := end - uw.y * side
	var out := {
		"side": 0.0, "problem": "",
		"from_crest": from_crest, "front_max": s.width * TUBE_CATCH_FRONT,
		"height": height, "height_max": TUBE_CATCH_LOW,
		"angle": rad_to_deg(acos(clampf(absf(along), 0.0, 1.0))), "angle_max": rad_to_deg(TUBE_CATCH_ANGLE),
		"room": room, "room_min": TUBE_ROOM, "w": uw.y,
	}
	var problem := ""
	if r.is_fallen():
		problem = "está caído"
	elif r.in_tube() or r.on_lip():
		problem = "ya está en un tubo o un borde"
	elif not r.grounded:
		problem = "en el aire"
	elif r.controls_locked:
		problem = "sin control"
	elif r.recovery_stage != Rider.RecoveryStage.STANDING:
		problem = "no está parado"
	elif r.last_barrel_wave == s:
		problem = "ya estuvo en este tubo"
	elif r.trick_angle > 0.0:
		problem = "haciendo un truco"
	elif from_crest < 0.0:
		problem = "detrás de la cresta (%.1f m)" % -from_crest
	elif from_crest > out.front_max:
		problem = "muy adelante de la ola (%.1f m; hasta %.1f)" % [from_crest, out.front_max]
	elif height > TUBE_CATCH_LOW:
		problem = "muy arriba en la cara (%.0f%% de la altura; hasta %.0f%%)" % [height * 100.0, TUBE_CATCH_LOW * 100.0]
	elif out.angle > out.angle_max:
		problem = "no va de costado (%.0f grados; hasta %.0f)" % [out.angle, out.angle_max]
	elif absf(uw.y) > s.half_length - s.edge:
		problem = "en la punta de la ola"
	elif room < TUBE_ROOM:
		problem = "casi en la punta (quedan %.0f m; hacen falta %.0f)" % [room, TUBE_ROOM]
	out.problem = problem
	if problem == "":
		out.side = side
	return out


## Si `r` pasa de costado por debajo del labio de una ola gigante, la ola
## rompe en tubo ahí mismo y él queda adentro.
func try_start_tube(r: Rider, s: Swell) -> bool:
	if barrel_wave != null or not ready_for_tube(s):
		return false
	var side := tube_side(r, s)
	if side == 0.0:
		return false
	start_barrel(s, r, side)
	r.barrel_wave = s
	r.state_machine.transition_to(&"barrel")
	return true


## Empieza a romper en tubo justo delante de `r` (que va hacia `side` a lo
## ancho de la ola): el labio se tira ahí y la rotura corre hacia donde va él,
## que queda en el bolsillo. Dura lo que tarda en recorrer la ola.
func start_barrel(s: Swell, r: Rider, side: float) -> void:
	barrel_wave = s
	_barrel_form = 0.0
	s.keep = true
	s.lip_used = true
	s.curl = 0.01
	s.tube_close = 0.0
	s.peel_speed = PEEL_SPEED
	s.barrel_len = BARREL_LEN
	s.peel_dir = side
	var w := s.local_coords(Vector2(r.position.x, r.position.z)).y
	# Arranca un poco delante de él: queda justo en el bolsillo.
	s.peel_from = w - side * BarrelState.POCKET
	s.peel_w = s.peel_from
	# Hasta la punta más lejana (rompe para los dos lados).
	var far := s.half_length + absf(s.peel_from)
	var travel := far + Swell.BARREL_THROAT + BARREL_LEN + Swell.BARREL_COLLAPSE
	s.lifetime = maxf(s.lifetime, s.age + travel / PEEL_SPEED + s.fade_time + 2.0)
	_ride_left = TUBE_RIDE
	# La espuma que salta donde cae el labio y en la garganta.
	var spray := BarrelSpray.new()
	spray.name = "BarrelSpray"
	get_parent().add_child(spray)
	spray.setup(s, water)
	barrel_started.emit(s)


## Concentración: si va derecho (sin girar), la velocidad sube de a poco.
func _update_focus(r: Rider, delta: float) -> void:
	var t: float = _focus_time.get(r, 0.0)
	if going_straight(r):
		var was := t
		t = minf(t + delta, FOCUS_DELAY + FOCUS_RAMP)
		if was < FOCUS_DELAY and t >= FOCUS_DELAY:
			focus_started.emit(r)
	else:
		t = maxf(t - delta * FOCUS_DRAIN, 0.0)
	r.focus = clampf((t - FOCUS_DELAY) / FOCUS_RAMP, 0.0, 1.0)
	_focus_time[r] = t


## Concentración cargada (0..1): 0,5 = recién empieza a subir la velocidad,
## 1 = al máximo. Para el HUD.
func focus_charge(r: Rider) -> float:
	return clampf(float(_focus_time.get(r, 0.0)) / (FOCUS_DELAY + FOCUS_RAMP), 0.0, 1.0)


## true si va andando derecho: parado en la tabla, en el agua, sin girar (o
## girando apenas, ver FOCUS_STEER). No importa hacia dónde.
func going_straight(r: Rider) -> bool:
	if not r.grounded or r.is_fallen() or r.on_lip() or r.in_tube() or r.controls_locked:
		return false
	if r.recovery_stage != Rider.RecoveryStage.STANDING or r.exotic != ExoticTrick.Kind.NONE:
		return false
	var max_steer := FOCUS_STEER_STRICT if r.focus >= FOCUS_STRICT_AT else FOCUS_STEER
	return absf(r.steer_amount) <= max_steer and r.speed >= FOCUS_MIN_SPEED


## Si `r` anda por la cresta de la ola (a lo largo), o cae de un salto justo
## sobre ella, la ola lo engancha y lo lleva por el borde (ver LIP_CATCH_UP).
func try_catch_lip(r: Rider, s: Swell) -> bool:
	return lip_check(r, s) == "" and _catch_lip(r, s)


## Por qué la ola `s` no engancha a `r` en el borde ("" si lo engancha).
func lip_check(r: Rider, s: Swell) -> String:
	if water == null:
		return "sin agua"
	if s.lip_used or s.no_tricks:
		return "la ola ya se usó"
	if r.controls_locked or r.is_fallen() or r.in_tube() or r.on_lip() or r.exotic != ExoticTrick.Kind.NONE:
		return "no está andando"
	if r.recovery_stage != Rider.RecoveryStage.STANDING:
		return "no está parado"
	if r.trick_angle > 0.0:
		return "haciendo un truco"
	if s.amplitude < s.max_amplitude * 0.8:
		return "la ola todavía crece"
	# Las chicas no (esas lanzan); la ola de borde especial, siempre.
	if not s.lip and s.max_amplitude < LIP_MIN_HEIGHT:
		return "ola chica"
	var p := Vector2(r.position.x, r.position.z)
	var uw := s.local_coords(p)
	# Tocando la espuma de la cresta: un poco atrás o un poco adelante de lo
	# más alto (la ola avanza hacia +u), y no en las puntas.
	var from_crest := uw.x - s.crest_u()
	if from_crest > s.width * LIP_CATCH_FRONT or from_crest < -s.width * LIP_CATCH_BACK:
		return "lejos de la cresta"
	if absf(uw.y) > s.half_length - s.edge - 4.0:
		return "en la punta de la ola"
	var f := r.forward()
	var across := Vector2(f.x, f.z).dot(s.direction)
	# De frente contra la ola nunca: ahí quiere saltarla.
	if across < -0.3:
		return "de frente contra la ola"
	# Cayendo de un salto sobre la cresta (o recién caído): engancha venga
	# como venga. Andando: solo si va a lo largo de la cresta (cruzándola, la
	# ola lo lanza por arriba).
	var falling := not r.grounded and r.can_trick and r.vertical_speed <= 0.0
	var just_landed := r.grounded and _clock - float(_landed_at.get(r, -1e9)) <= LIP_LAND_TIME
	if not r.grounded and not falling:
		return "subiendo en el aire"
	if r.grounded and not just_landed and absf(across) > sin(LIP_CATCH_ANGLE):
		return "cruzando la ola (no va a lo largo de la cresta)"
	if s.height_at(p) < s.amplitude * LIP_CATCH_UP:
		return "muy abajo de la cresta"
	if r.position.y - water.height_at(p.x, p.y) > LIP_CATCH_HEIGHT:
		return "muy arriba en el aire"
	# Que se pueda recorrer un rato (lo que queda de cresta, de ola y de mar:
	# cerca de una isla la ola se apaga).
	var side: float = LipState.choose_side(s, uw.y, f)
	if LipState.ride_time_for(s, uw.y, side, water) < LIP_MIN_TIME:
		return "no queda ola para recorrer"
	return ""


## Venía de un salto con trucos ya soltados y cayó sobre algo que sigue el
## combo (el borde de una ola, el lomo de la ballena): los trucos cuentan (cayó
## bien).
func credit_air_tricks(r: Rider) -> void:
	if r.grounded:
		return
	var spins := r.trick_scored if Rider.release_tricks() else r.trick_units_done
	if spins > 0:
		r.last_landing_clean = true
		r.best_combo = maxi(r.best_combo, spins)
		r.trick_landed.emit(spins)


func _catch_lip(r: Rider, s: Swell) -> bool:
	credit_air_tricks(r)
	s.lip_used = true
	s.keep = true
	r.lip_wave = s
	r.state_machine.transition_to(&"lip")
	return true


## Salió de la ola de borde: ya no hay ola de borde (la sacó él).
func _on_lip_exited(_success: bool, rider: Rider) -> void:
	if lip_wave and rider.lip_wave == lip_wave:
		lip_wave = null


## Trucos exóticos (ver ExoticTrick): mientras se hacen, se juntan puntos
## (por el multiplicador del combo).
func _update_exotic(delta: float) -> void:
	for r in racers:
		if r.exotic == ExoticTrick.Kind.NONE or not can_score(r):
			continue
		var base := ExoticTrick.points_per_sec(r.exotic) * delta
		_exotic_earned[r] = float(_exotic_earned.get(r, 0.0)) + base
		_exotic_time[r] = float(_exotic_time.get(r, 0.0)) + delta
		var c := combo_of(r)
		var acc: float = float(_exotic_points.get(r, 0.0)) + base * c.mult
		var whole := int(acc)
		_exotic_points[r] = acc - whole
		scores[r] = score_of(r) + whole
		c.points += whole


## Empezó un truco exótico: un eslabón más del combo.
func _on_exotic_started(kind: ExoticTrick.Kind, rider: Rider) -> void:
	_exotic_points[rider] = 0.0
	_exotic_earned[rider] = 0.0
	_exotic_time[rider] = 0.0
	if can_score(rider):
		_add_link(rider, ExoticTrick.link(kind))


## Lo que lleva juntado `rider` en el truco exótico que está haciendo (sin
## multiplicar) y el bonus que le daría completarlo ahora.
func exotic_earned(rider: Rider) -> float:
	return float(_exotic_earned.get(rider, 0.0))


func exotic_bonus_now(rider: Rider) -> int:
	if rider.exotic == ExoticTrick.Kind.NONE:
		return 0
	return ExoticTrick.bonus_for(rider.exotic, exotic_earned(rider), float(_exotic_time.get(rider, 0.0)))


## Terminó un truco exótico: si lo completó, el bonus, que depende de cómo le
## fue (lo que juntó y cuánto duró: ver ExoticTrick.bonus_for; si se cayó, se
## queda con lo que juntó). La motivación la da el surfista (Rider.finish_exotic).
func _on_exotic_finished(kind: ExoticTrick.Kind, success: bool, rider: Rider) -> void:
	var earned := exotic_earned(rider)
	var seconds := float(_exotic_time.get(rider, 0.0))
	_exotic_points[rider] = 0.0
	_exotic_earned[rider] = 0.0
	_exotic_time[rider] = 0.0
	if not success or not can_score(rider):
		return
	var c := combo_of(rider)
	c.complete(ExoticTrick.link(kind))
	var b := _add_points(rider, ExoticTrick.bonus_for(kind, earned, seconds, rider.exotic_quality))
	if b > 0:
		scored.emit(rider, b, score_of(rider), true)
	_check_maximo(rider)


## Arranca (termina la cuenta regresiva).
func start() -> void:
	if state != State.COUNTDOWN:
		return
	state = State.PLAYING
	for r in racers:
		r.controls_locked = false
		r.paddle_out = 0.0
		r.intro_view = 0.0
	countdown_tick.emit(0)
	started.emit()


## Se terminó el tiempo: todos quietos, se guarda el puntaje.
func finish() -> void:
	if state == State.FINISHED:
		return
	state = State.FINISHED
	time_left = 0.0
	_overtime.clear()
	for r in racers:
		_end_combo(r)
		_stop(r)
	var people := humans()
	var score := score_of(people[0]) if not people.is_empty() else 0
	var rank := save_score(map_id(), config.trick_seconds, score)
	top = top_scores(map_id(), config.trick_seconds)
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play("finish", -1.0)
	finished.emit(score, rank)


# ---------------------------------------------------------------- récords

static func _key(id: String, seconds: int) -> String:
	return "%s_%d" % [id, seconds]


## Los mejores puntajes de un mapa con esa duración (de mayor a menor).
static func top_scores(id: String, seconds: int) -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return []
	var list: Variant = cfg.get_value("top", _key(id, seconds), [])
	return (list as Array).duplicate() if list is Array else []


## Guarda un puntaje. Devuelve su puesto entre los mejores (-1 si no entró).
static func save_score(id: String, seconds: int, score: int) -> int:
	if score <= 0:
		return -1
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var list: Array = top_scores(id, seconds)
	var rank := list.size()
	for i in list.size():
		if score > int(list[i]):
			rank = i
			break
	if rank >= TOP:
		return -1
	list.insert(rank, score)
	list.resize(mini(list.size(), TOP))
	cfg.set_value("top", _key(id, seconds), list)
	cfg.save(SAVE_PATH)
	return rank


## El puntaje con separador de miles (12.400).
static func format_score(score: int) -> String:
	var s := str(absi(score))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if score < 0 else "") + s + out


## El reloj en minutos y segundos (1:05). Redondea para arriba: muestra 0:00
## recién cuando se terminó.
static func format_clock(t: float) -> String:
	var s := ceili(maxf(t, 0.0) - 0.0001)
	return "%d:%02d" % [s / 60, s % 60]


# ---------------------------------------------------------------- teclas

## Teclas: la pausa y el FPS, como en carrera; al terminar, R / Start: otra
## vez y C: al menú. (Sin teclas de prueba: el visor de trucos o la cámara
## lenta harían trampa; tampoco cambiar la cantidad de jugadores, por ahora.)
func _handle_common_key(key: InputEventKey) -> bool:
	match key.physical_keycode:
		KEY_L:
			download_record()
			return true
		KEY_TAB:
			if state != State.COUNTDOWN:
				mark_report()
			return true
	if state == State.FINISHED:
		match key.physical_keycode:
			KEY_R, KEY_ENTER, KEY_KP_ENTER:
				restart()
				return true
			KEY_C:
				back_to_menu()
				return true
	return super(key)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		_handle_common_key(key)
		return
	for slot in config.slots:
		var p := InputSetup.prefix(slot.player_index)
		if InputMap.has_action(p + "start") and event.is_action_pressed(p + "start"):
			if state == State.FINISHED:
				restart()
			else:
				toggle_pause()
			return
