class_name TutorialDirector
extends Node
## El tutorial: una carrera en Tropical con el Viejo Lobo (ver CoachController)
## que va enseñando todo mientras se corre, sin pausar nunca el juego. Cada
## lección (ver TutorialScript): el maestro dice qué hacer (subtítulos con su
## cara, ver DialogueBox), arriba a la derecha queda el objetivo (ver
## ObjectiveTracker) y el maestro lo muestra adelante. Al cumplirlo (o si pasa
## mucho rato, para no trabar a nadie), sigue la próxima. La guía de controles
## empieza vacía y se llena con lo que se aprende.
##
## Las vueltas de práctica no cuentan. Al final, el maestro desafía a una
## vuelta de verdad: arranca al cruzar la meta (RaceManager.set_final_lap) y
## ahí corre como un bot de los de siempre.
##
## Antes de largar: tocar el botón de saltar empieza; mantenerlo saltea el
## tutorial (también se puede saltear desde la pausa). Terminarlo o saltearlo
## lo deja guardado (GameSettings.tutorial_done): no vuelve a abrirse solo.

signal lesson_started(id: StringName)
signal lesson_finished(id: StringName, succeeded: bool)

## Vueltas de la carrera mientras se practica (no se llega nunca).
const PRACTICE_LAPS := 99
## La dificultad del maestro en la vuelta final (ver AIDifficulty).
const COACH_LEVEL := 1
## Cuánto hay que mantener para saltear (s) y hasta cuánto es un toque.
const HOLD_TO_SKIP := 1.2
## Entre lecciones (s).
const LESSON_GAP := 1.5
## Cada cuánto, como mucho, puede pedir otra ola (s) y a qué distancia.
const WAVE_EVERY := 4.0
const WAVE_AHEAD := 55.0
## Dónde aparece el muñeco (m adelante de quien aprende).
const DUMMY_AHEAD := 30.0
## Al final, cuánto espera para volver al menú solo (s).
const END_WAIT := 15.0

## Para los tests: sin la pantalla de empezar (larga solo).
static var auto_start: bool = false
## Para los tests: los tiempos de espera de cada lección se multiplican por esto.
static var time_scale: float = 1.0

var race: RaceManager
var student: Rider
var coach: Rider
var coach_ai: CoachController
var dummy: Rider
var hud: Hud
var dialogue: DialogueBox
var tracker: ObjectiveTracker
var waves: WaveManager

## Tocó para empezar: la cuenta regresiva corre.
var started: bool = false
## La lección de ahora (&"" entre una y otra) y en qué va.
var lesson: StringName = &""
var lesson_index: int = -1
var count: int = 0
var need: int = 1
## Las que se cumplieron y las que se pasaron por tiempo.
var passed: Array[StringName] = []
var timed_out: Array[StringName] = []
## Terminó la vuelta final (y ya habló el maestro).
var over: bool = false
## Los controles que ya aprendió (la guía muestra estos).
var learned: Array[StringName] = []

var _time: float = 0.0
var _timeout: float = INF
var _phase: int = 0
var _phase_time: float = 0.0
var _gap_left: float = -1.0
var _fell_once: bool = false
var _stood_said: bool = false
var _hold: float = 0.0
var _pressed: bool = false
var _wave_cool: float = 0.0
var _line_cool: float = 0.0
var _wrong_cool: float = 0.0
var _steer_seen: Dictionary = {}
var _steer_time: Dictionary = {}
var _rock_ahead: Dictionary = {}
var _air_handled: bool = false
var _gift_cool: float = 0.0
var _charge_said: bool = false
var _dodge_fell: bool = false
var _end_time: float = 0.0
var _dummy_gone: bool = false

var _prompt: TutorialStartPrompt
var _trick_ring: TrickRing
var _pop_cue: ControlGlyph
var _coach_glyph: ControlGlyph
var _ui_ready: bool = false


## Lo arma RaceManager (después de crear a los corredores).
func setup(p_race: RaceManager) -> void:
	race = p_race
	race.config.laps = PRACTICE_LAPS
	var people := race.humans()
	student = people[0] if not people.is_empty() else null
	for r in race.racers:
		if r.controller is CoachController:
			coach = r
			coach_ai = r.controller as CoachController
	waves = race.get_parent().get_node_or_null("WaveManager") as WaveManager
	if waves:
		# Olas recién cuando se aprende a saltar (las pide el tutorial).
		waves.enabled = false
	if coach_ai:
		coach_ai.student = student
	if student:
		_connect_student()
	race.race_started.connect(_on_race_started)
	race.lap_started.connect(_on_lap_started)
	race.racer_finished.connect(_on_racer_finished)
	if auto_start:
		started = true


## El que maneja a un personaje del tutorial (ver RacerSlot.cast).
static func make_controller(slot: RacerSlot) -> BaseController:
	var ai: AIController = DummyController.new() if slot.cast == Cast.DUMMY else CoachController.new()
	ai.difficulty = slot.difficulty if slot.difficulty else AIDifficulty.preset(COACH_LEVEL)
	return ai


## RaceManager espera esto para empezar la cuenta regresiva.
func may_count() -> bool:
	return started


func _connect_student() -> void:
	student.ring_collected.connect(func() -> void: _event(&"rings"))
	student.popped.connect(func() -> void: _event(&"pop"))
	student.turbo_fired.connect(func() -> void: _event(&"turbo"))
	student.trick_landed.connect(func(spins: int) -> void:
		if spins >= 1 and student.last_landing_clean:
			_event(&"tricks")
	)
	student.sloppy_landed.connect(func() -> void:
		if lesson == &"tricks":
			_hint_line(_line(&"tricks", "sloppy"))
	)
	student.trick_failed.connect(func() -> void:
		if lesson == &"tricks":
			_hint_line(_line(&"tricks", "failed"))
	)
	student.crashed.connect(func() -> void:
		if lesson == &"rocks":
			count = 0
			if tracker:
				tracker.set_count(0)
			_hint_line(_line(&"rocks", "crash"))
	)
	student.drift_hit.connect(func(victim: Rider) -> void:
		if victim == dummy:
			_event(&"drift")
	)
	student.fell.connect(_on_fell)
	student.stood_up.connect(_on_stood_up)


# ------------------------------------------------------------ pantalla

## La HUD de quien aprende (la arma SplitScreen después que la carrera).
func _find_hud() -> Hud:
	var views := race.get_parent().get_node_or_null("Views") as SplitScreen
	if views == null:
		return null
	for h in views.huds:
		if h.rider == student:
			return h
	return null


func _build_ui() -> void:
	hud = _find_hud()
	if hud == null:
		return
	_ui_ready = true
	dialogue = hud.dialogue()
	var layer := hud.story_layer()
	tracker = ObjectiveTracker.new()
	tracker.name = "Objective"
	layer.add_child(tracker)
	_trick_ring = TrickRing.new()
	_trick_ring.visible = false
	layer.add_child(_trick_ring)
	_pop_cue = ControlGlyph.new()
	_pop_cue.icon = 48.0
	_pop_cue.anchor_left = 0.5
	_pop_cue.anchor_right = 0.5
	_pop_cue.anchor_top = 0.5
	_pop_cue.anchor_bottom = 0.5
	_pop_cue.offset_top = 70.0
	_pop_cue.visible = false
	layer.add_child(_pop_cue)
	_coach_glyph = ControlGlyph.new()
	_coach_glyph.icon = 30.0
	_coach_glyph.visible = false
	layer.add_child(_coach_glyph)
	hud.hint_always = true
	hud.race_info = false
	hud.set_hint(learned)
	if not started:
		_prompt = TutorialStartPrompt.new()
		layer.add_child(_prompt)
		_say_all(TutorialScript.INTRO)


func _process(delta: float) -> void:
	if not _ui_ready:
		_build_ui()
		if not _ui_ready:
			return
	if student == null:
		return
	var pad := hud.using_pad()
	if not started:
		_intro_input(delta, pad)
	if _prompt:
		_prompt.pad = pad
	_pop_cue.pad = pad
	_coach_glyph.pad = pad
	_update_pop_cue()
	_update_coach_glyph()
	if over:
		_end_input(delta)


## Antes de largar: tocar empieza, mantener saltea.
func _intro_input(delta: float, _pad: bool) -> void:
	var action := InputSetup.prefix(student.player_index) + "a" if student else ""
	var down := action != "" and InputMap.has_action(action) and Input.is_action_pressed(action)
	if down:
		_pressed = true
		_hold += delta
		if _hold >= HOLD_TO_SKIP:
			skip()
			return
	elif _pressed:
		_pressed = false
		_hold = 0.0
		begin()
	if _prompt:
		_prompt.hold = clampf(_hold / HOLD_TO_SKIP, 0.0, 1.0)


## Empieza (la cuenta regresiva corre).
func begin() -> void:
	if started:
		return
	started = true
	if _prompt:
		_prompt.queue_free()
		_prompt = null
	if dialogue:
		dialogue.clear()
	_say_all(TutorialScript.COUNTDOWN)


## Saltea el tutorial: queda hecho y vuelve al menú.
func skip() -> void:
	mark_done()
	race.back_to_menu()


static func mark_done() -> void:
	if not GameSettings.tutorial_done:
		GameSettings.tutorial_done = true
		GameSettings.save_settings()


## El botón que va apretando el maestro, arriba de su cabeza.
func _update_coach_glyph() -> void:
	_coach_glyph.visible = false
	if coach_ai == null or coach_ai.pressing == &"" or coach_ai.mode == CoachController.Mode.RACE:
		return
	var cam := hud.get_viewport().get_camera_3d()
	if cam == null:
		return
	var head := coach.global_position + Vector3.UP * 3.3
	if cam.is_position_behind(head) or cam.global_position.distance_to(head) > 70.0:
		return
	var p := cam.unproject_position(head)
	if coach_ai.pressing != _coach_glyph.action:
		_coach_glyph.action = coach_ai.pressing
		_coach_glyph.pulse = 1.0
	_coach_glyph.pulse = move_toward(_coach_glyph.pulse, 0.0, 0.08)
	var s := _coach_glyph.get_combined_minimum_size()
	_coach_glyph.position = p - s * 0.5
	_coach_glyph.size = s
	_coach_glyph.visible = true


## El botón grande, latiendo, en el momento justo del pop (mientras se aprende).
func _update_pop_cue() -> void:
	var show := lesson in [&"pop", &"turbo_wave"] and student.pop_ready()
	_pop_cue.visible = show
	if show:
		_pop_cue.action = &"jump"
		_pop_cue.pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)
		var s := _pop_cue.get_combined_minimum_size()
		_pop_cue.offset_left = -s.x * 0.5
		_pop_cue.offset_right = s.x * 0.5
		_pop_cue.offset_bottom = _pop_cue.offset_top + s.y


# ------------------------------------------------------------ lecciones

func _on_race_started() -> void:
	_gap_left = 0.5


func _physics_process(delta: float) -> void:
	if race == null or student == null or race.state != RaceManager.State.RACING:
		return
	_line_cool = maxf(_line_cool - delta, 0.0)
	_wave_cool = maxf(_wave_cool - delta, 0.0)
	_gift_cool = maxf(_gift_cool - delta, 0.0)
	_wrong_cool = maxf(_wrong_cool - delta, 0.0)
	if race.is_wrong_way(student) and _wrong_cool <= 0.0 and lesson != &"final":
		_wrong_cool = 8.0
		_hint_line(TutorialScript.WRONG_WAY)
	_update_dummy()
	if lesson == &"":
		if _gap_left >= 0.0 and lesson_index + 1 < TutorialScript.ORDER.size():
			_gap_left -= delta / maxf(time_scale, 0.001)
			if _gap_left < 0.0:
				_begin(TutorialScript.ORDER[lesson_index + 1])
		return
	_time += delta
	_phase_time += delta
	var tick := "_tick_" + String(lesson)
	if has_method(tick):
		call(tick, delta)
	if lesson != &"" and _time > _timeout * time_scale:
		_finish(false)


func _spec(id: StringName = lesson) -> Dictionary:
	return TutorialScript.LESSONS.get(id, {})


func _line(id: StringName, key: String) -> Array:
	return _spec(id).get(key, [])


func _begin(id: StringName) -> void:
	lesson_index = TutorialScript.ORDER.find(id)
	lesson = id
	_time = 0.0
	_phase = 0
	_phase_time = 0.0
	count = 0
	var spec := _spec(id)
	need = int(spec.get("need", 1))
	_timeout = float(spec.get("timeout", 60.0))
	_say_all(spec.get("lines", []))
	if tracker and spec.has("goal"):
		tracker.set_goal(str(spec.goal), need)
	if spec.has("learn"):
		learn(spec.learn)
	var enter := "_enter_" + String(id)
	if has_method(enter):
		call(enter)
	lesson_started.emit(id)


## Pasó una vez lo que pide la lección `id` (si es la de ahora, suma).
func _event(id: StringName) -> void:
	if lesson == id:
		_add()


func _add() -> void:
	count += 1
	if tracker:
		tracker.set_count(count)
	if count >= need:
		_finish(true)


func _finish(ok: bool, say_done: bool = true) -> void:
	var id := lesson
	if tracker:
		if ok:
			tracker.complete()
		else:
			tracker.clear()
	if say_done:
		# Lo que faltaba explicar de esta lección ya no hace falta: se va
		# (lo que se está diciendo termina de escribirse) y sigue el cierre.
		if dialogue:
			dialogue.queue.clear()
			dialogue.let_go()
		_say_all(_line(id, "done" if ok else "late"))
	var leave := "_exit_" + String(id)
	if has_method(leave):
		call(leave)
	if ok:
		passed.append(id)
	else:
		timed_out.append(id)
	lesson = &""
	_gap_left = LESSON_GAP
	lesson_finished.emit(id, ok)


## Suma un control a la guía (y brilla).
func learn(act: StringName) -> void:
	if act in learned:
		return
	learned.append(act)
	var ordered: Array[StringName] = []
	for act_id in ControlGlyph.ACTIONS:
		if act_id in learned:
			ordered.append(act_id)
	learned = ordered
	if hud:
		hud.set_hint(learned, act)


func _say(line: Array) -> void:
	if dialogue and line.size() >= 2:
		dialogue.say(line[0], line[1])


func _say_all(lines: Array) -> void:
	for line in lines:
		_say(line)


## Un comentario por lo que acaba de pasar: va primero (no espera a lo que
## estaba en la fila) y no se repite seguido.
func _hint_line(line: Array) -> void:
	if dialogue == null or line.size() < 2 or _line_cool > 0.0:
		return
	_line_cool = 6.0
	dialogue.queue.push_front({"who": line[0], "text": line[1], "hold": -1.0})
	dialogue.let_go()


## Pide una ola adelante de quien aprende si no tiene ninguna.
func _ensure_wave() -> void:
	if waves == null or _wave_cool > 0.0 or not student.grounded:
		return
	if waves.has_wave_ahead(student):
		return
	_wave_cool = WAVE_EVERY
	waves.spawn_ahead(student, WAVE_AHEAD)


## Si se quedó sin cargas, el maestro le presta una.
func _ensure_charge(say: bool) -> void:
	if student.turbo_charges() >= 1 or _gift_cool > 0.0:
		return
	_gift_cool = 10.0
	student.add_nitro(Rider.TURBO_CHARGE)
	if say:
		_hint_line(_line(&"turbo", "gift"))


# --- Cada lección: al empezar (_enter_), en cada paso (_tick_) y al terminar
# (_exit_). Lo que se dice está en TutorialScript.

func _enter_steer() -> void:
	_set_coach(12.0, 6.0, &"zigzag")
	_steer_seen.clear()
	_steer_time.clear()


func _tick_steer(delta: float) -> void:
	var s := student.input.steer
	for side in [-1, 1]:
		if signf(s) == side and absf(s) > 0.5:
			_steer_time[side] = float(_steer_time.get(side, 0.0)) + delta
			if _steer_time[side] > 0.25 and not _steer_seen.has(side):
				_steer_seen[side] = true
				_add()
		else:
			_steer_time[side] = 0.0


func _exit_steer() -> void:
	_set_coach(14.0, 6.0, &"")


func _enter_rings() -> void:
	_set_coach(16.0, 6.0, &"rings")
	_charge_said = student.turbo_charges() >= 1


func _tick_rings(_delta: float) -> void:
	if not _charge_said and student.turbo_charges() >= 1:
		_charge_said = true
		_say(_line(&"rings", "charge"))


func _exit_rings() -> void:
	_set_coach(16.0, 6.0, &"")


func _enter_rocks() -> void:
	_rock_ahead.clear()


## Cada roca que queda atrás (cerca, sin chocar) suma; chocar vuelve a cero.
func _tick_rocks(_delta: float) -> void:
	var track := race.course.track
	var here := track.locate(student.position)
	for rock in race.course.rocks:
		if not rock.visible:
			continue
		var id := rock.get_instance_id()
		var ahead := wrapf(track.angle_of(rock.position) - here.x, -PI, PI) * track.radius
		var before: float = _rock_ahead.get(id, ahead)
		_rock_ahead[id] = ahead
		var near := absf(track.lateral_of(rock.position) - here.y) < rock.radius + 10.0
		if before > 0.0 and ahead <= 0.0 and ahead > -10.0 and near and not student.is_fallen():
			_add()
			if lesson != &"rocks":
				return


func _enter_pop() -> void:
	_set_coach(18.0, 6.0, &"")
	coach_ai.pops = true
	_wave_cool = 0.0
	_air_handled = false
	_ensure_wave()


func _tick_pop(_delta: float) -> void:
	_ensure_wave()
	# Lo lanzó la ola y no hizo el pop: cómo hacerlo (sin repetirlo seguido).
	if student.grounded:
		_air_handled = false
	elif not _air_handled and student.wave_air_time > student.stats.pop_coyote and not student.did_pop:
		_air_handled = true
		_hint_line(_line(&"pop", "miss"))


func _enter_tricks() -> void:
	coach_ai.tricks = true
	if _trick_ring:
		_trick_ring.rider = student
	# Desde acá, las olas de siempre (y el tutorial pide más si no viene ninguna).
	if waves:
		waves.enabled = true


func _tick_tricks(_delta: float) -> void:
	_ensure_wave()


func _enter_turbo() -> void:
	_gift_cool = 0.0
	_ensure_charge(true)


func _tick_turbo(_delta: float) -> void:
	_ensure_charge(false)


func _enter_turbo_wave() -> void:
	coach_ai.turbo_on_waves = true
	_air_handled = false


func _tick_turbo_wave(_delta: float) -> void:
	_ensure_wave()
	_ensure_charge(false)
	if student.grounded:
		_air_handled = false
	elif not _air_handled and student.wave_air_time >= 0.0 and student.wave_air_time < 0.4:
		_air_handled = true
		if student.turbo_time > 0.0:
			_add()


func _exit_turbo_wave() -> void:
	coach_ai.turbo_on_waves = false


func _enter_dive() -> void:
	coach_ai.dives = true


func _tick_dive(_delta: float) -> void:
	_ensure_wave()
	if not student.grounded and student.diving:
		_add()


func _enter_drift() -> void:
	# El maestro se abre y se adelanta: el muñeco queda para quien aprende.
	_set_coach(40.0, 9.0, &"")
	_spawn_dummy()


func _tick_drift(_delta: float) -> void:
	if dummy == null:
		return
	# Lo pasó de largo sin tirarlo (o se quedó muy atrás): aparece adelante otra vez.
	var behind := _ahead_of_student(dummy) < -30.0
	if behind and not dummy.is_fallen():
		_place_dummy()
		_hint_line(_line(&"drift", "again"))


func _enter_dodge() -> void:
	# Justo adelante: si se queda atrás, el derrape lo voltea.
	_set_coach(8.0, 0.0, &"")
	_dodge_fell = false


func _tick_dodge(_delta: float) -> void:
	if student.is_fallen():
		_dodge_fell = true
	match _phase:
		0:
			# Cuando terminó de avisar y está adelante, derrapa.
			var g := coach_ai.gap_to_student()
			if dialogue and not dialogue.busy() and _phase_time > 1.0 and g > 3.0 and g < 14.0:
				coach_ai.drift_for(1.8)
				_next_phase()
			elif _phase_time > 12.0 * time_scale:
				coach_ai.drift_for(1.8)
				_next_phase()
		1:
			if _phase_time > 2.6:
				if _dodge_fell:
					_say(_line(&"dodge", "hit"))
					_finish(true, false)
				else:
					_finish(true)


func _exit_dodge() -> void:
	_set_coach(14.0, 6.0, &"")


func _enter_slipstream() -> void:
	_set_coach(7.0, 0.0, &"")


func _tick_slipstream(_delta: float) -> void:
	if student.slipstream and student.slipstream.amount > 0.5:
		_add()


func _enter_overtake() -> void:
	# Un poco más lento que quien aprende con rebufo: se lo puede pasar.
	_set_coach(7.0, 0.0, &"")
	coach_ai.pace_cap = 0.92


func _tick_overtake(_delta: float) -> void:
	if coach_ai.gap_to_student() < -2.0:
		_add()


func _exit_overtake() -> void:
	coach_ai.pace_cap = CoachController.PACE_MAX
	_set_coach(14.0, 6.0, &"")


func _enter_race_info() -> void:
	if hud:
		hud.race_info = true
		hud.lap_text = "PRÁCTICA"


func _tick_race_info(_delta: float) -> void:
	if student.input.look_back:
		_add()


func _exit_race_info() -> void:
	if not _fell_once:
		_say(TutorialScript.FALL_TIP)


## La vuelta final: primero llegar a la meta (fase 0), después la carrera
## (fase 1) y al llegar, lo que dice el maestro (fase 2).
func _enter_final() -> void:
	_set_coach(10.0, 6.0, &"")
	if _trick_ring:
		_trick_ring.rider = null


func _on_lap_started(r: Rider, lap: int) -> void:
	if r != student or lesson != &"final" or _phase != 0:
		return
	race.set_final_lap(lap)
	# El maestro larga a la par (si quedó lejos, aparece al lado).
	var g := coach_ai.gap_to_student()
	if g < -6.0 or g > 18.0:
		coach_ai.warp_ahead(3.0)
	coach_ai.start_racing()
	if hud:
		hud.lap_text = "VUELTA FINAL"
		hud.show_center("¡CARRERA!", Hud.PROMPT_COLOR, 1.6)
	if dialogue:
		dialogue.say_now(_line(&"final", "go")[0], _line(&"final", "go")[1])
	if tracker:
		tracker.set_goal(str(_spec(&"final").get("race_goal", "")), 1)
	_next_phase()


func _on_racer_finished(r: Rider, place: int) -> void:
	if r != student or lesson != &"final":
		return
	mark_done()
	if tracker:
		if place == 1:
			tracker.complete()
		else:
			tracker.clear()
	_say_all(_line(&"final", "win" if place == 1 else "lose"))
	_phase = 2
	_phase_time = 0.0
	over = true
	_end_time = 0.0
	passed.append(&"final")


func _tick_final(_delta: float) -> void:
	pass


## Terminó: cuando el maestro termina de hablar, a tocar para ir al menú (o
## solo, al rato).
func _end_input(delta: float) -> void:
	_end_time += delta
	if dialogue and dialogue.busy():
		return
	if _prompt == null and hud:
		_prompt = TutorialStartPrompt.new()
		_prompt.finish = true
		hud.story_layer().add_child(_prompt)
	var action := InputSetup.prefix(student.player_index) + "a"
	var pressed := InputMap.has_action(action) and Input.is_action_just_pressed(action)
	if pressed or _end_time > END_WAIT:
		over = false
		race.back_to_menu()


func _next_phase() -> void:
	_phase += 1
	_phase_time = 0.0


# ------------------------------------------------------------ caídas

func _on_fell() -> void:
	if not started or (lesson == &"final" and _phase > 0):
		return
	if not _fell_once:
		_fell_once = true
		learn(&"jump")
		if dialogue:
			dialogue.queue.push_front({"who": TutorialScript.FELL[0], "text": TutorialScript.FELL[1], "hold": -1.0})
			dialogue.let_go()
			_line_cool = 3.0


func _on_stood_up() -> void:
	if _fell_once and not _stood_said:
		_stood_said = true
		_say(TutorialScript.STOOD_UP)


# ------------------------------------------------------------ el maestro y el muñeco

func _set_coach(gap: float, side: float, demo: StringName) -> void:
	if coach_ai == null:
		return
	coach_ai.gap = gap
	coach_ai.side = side
	coach_ai.lane = NAN
	coach_ai.demo = demo


## Metros que va `r` adelante (negativo: atrás) de quien aprende, por la pista.
func _ahead_of_student(r: Rider) -> float:
	var track := race.course.track
	return wrapf(track.angle_of(r.position) - track.angle_of(student.position), -PI, PI) * track.radius


## El muñeco aparece adelante, en el carril de quien aprende.
func _spawn_dummy() -> void:
	if dummy:
		dummy.visible = true
		dummy.process_mode = Node.PROCESS_MODE_INHERIT
		dummy.add_to_group("riders")
		_dummy_gone = false
	else:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.player_index = -1
		slot.cast = Cast.DUMMY
		slot.display_name = Cast.display_name(Cast.DUMMY)
		slot.character = Cast.character(Cast.DUMMY)
		slot.difficulty = AIDifficulty.preset(0)
		var track := race.course.track
		var at := track.angle_of(student.position)
		dummy = race.spawn_rider(slot, track.position_at(at), track.heading_at(at), &"riding")
		# No corre: no está en las posiciones ni en el mapa.
		race.racers.erase(dummy)
		(dummy.controller as DummyController).follow = student
	_place_dummy()


## El muñeco, DUMMY_AHEAD m adelante y al costado del carril de quien aprende
## (ver DummyController.lane_for).
func _place_dummy() -> void:
	var ai := dummy.controller as DummyController
	var lane := race.course.track.lateral_of(student.position)
	if ai:
		lane = ai.lane_for(lane)
		ai.place(lane)
	_place_ahead(dummy, DUMMY_AHEAD, lane)


## Pone a `r` `dist` m adelante de quien aprende, en el carril `lateral`.
func _place_ahead(r: Rider, dist: float, lateral: float) -> void:
	var track := race.course.track
	var loc := track.locate(student.position)
	var a := loc.x + dist / maxf(track.radius, 10.0)
	var hw := track.half_width - 3.0
	var p := track.position_at(a, clampf(lateral, -hw, hw))
	r.position = p
	if r.water:
		r.position.y = r.water_height()
	r.heading = track.heading_at(a)
	r.rotation.y = r.heading
	r.speed = r.stats.max_speed * DummyController.PACE


## Pasada la lección del derrape, el muñeco se va (cuando ya no se ve).
func _update_dummy() -> void:
	if dummy == null or _dummy_gone or lesson in [&"drift", &"dodge"]:
		return
	if lesson_index < TutorialScript.ORDER.find(&"drift"):
		return
	if _ahead_of_student(dummy) < -35.0 or _ahead_of_student(dummy) > 120.0:
		_dummy_gone = true
		dummy.visible = false
		dummy.remove_from_group("riders")
		dummy.process_mode = Node.PROCESS_MODE_DISABLED
