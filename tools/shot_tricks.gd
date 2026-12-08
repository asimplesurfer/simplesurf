extends SceneTree
## Capturas del modo trucos: la salida desde la isla (con la cámara del juego),
## la isla y su público (con una cámara propia: de arriba, de frente y de
## costado), el HUD de los combos con los fans, y los eventos (el crucero y la
## ballena).
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_tricks.gd -- carpeta [qué]
## `qué`: salida, isla, hud, crucero, ballena, monstruo (sin nada: todo; varios
## separados por comas).
## (Primero la configuración: si lo primero que se compila es la sesión, los
## scripts del juego, que se nombran en círculo, no cargan.)
var _config: RaceConfig
var _dir: String
var _m: Node
var _session: TrickAttack
var _rider: Rider
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var what := args[1] if args.size() > 1 else ""
	var only := what.split(",", false)
	GameSettings.load_settings()
	if only.is_empty() or only.has("salida"):
		await _salida()
	if only.is_empty() or only.has("isla"):
		await _isla()
	if only.is_empty() or only.has("hud"):
		await _hud()
	if only.is_empty() or only.has("crucero"):
		await _crucero()
	if only.is_empty() or only.has("ballena"):
		await _ballena()
	if only.is_empty() or only.has("monstruo"):
		await _monstruo()
	quit()


func _open(seconds: int = 120) -> void:
	if _m:
		_m.queue_free()
		await process_frame
	var config := RaceConfig.tricks()
	config.trick_seconds = seconds
	_m = load("res://tricks.tscn").instantiate()
	(_m.get_node("Session") as GameSession).config = config
	root.add_child(_m)
	await process_frame
	await process_frame
	_session = _m.get_node("Session") as TrickAttack
	_rider = _session.racers[0]
	_cam = null


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(name + ".png"))
	print("captura ", name)


func _wait(seconds: float) -> void:
	var frames := int(seconds * 60.0)
	for i in frames:
		await physics_frame


## Cámara propia (sin la pantalla dividida).
func _own_camera() -> Camera3D:
	(_m.get_node("Views") as CanvasItem).visible = false
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_cam.far = 2000.0
		root.add_child(_cam)
	_cam.current = true
	return _cam


## Vuelve a la cámara del juego (la pantalla dividida).
func _game_camera() -> void:
	(_m.get_node("Views") as CanvasItem).visible = true
	if _cam:
		_cam.current = false


## Arranca la partida sin olas ni eventos y deja al surfista parado, andando,
## en `at` con rumbo `heading`.
func _play_at(at: Vector3, heading: float) -> void:
	(_m.get_node("WaveManager") as WaveManager).enabled = false
	_session.events.enabled = false
	_session.start()
	await _wait(0.2)
	(_m.get_node("Water") as Water).clear_swells()
	_put(at, heading)
	await _wait(0.3)


func _put(at: Vector3, heading: float) -> void:
	_rider.position = at
	_rider.heading = heading
	_rider.rotation.y = heading
	_rider.recovery_stage = Rider.RecoveryStage.STANDING
	_rider.state_machine.transition_to(&"riding")
	_rider.speed = _rider.stats.max_speed
	_rider.vertical_speed = 0.0
	_rider.grounded = true
	_rider._has_prev = false


func _look(from: Vector3, to: Vector3) -> void:
	var cam := _own_camera()
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	for i in 3:
		await process_frame


## La salida, con la cámara del juego: de frente, girando, y ya detrás.
func _salida() -> void:
	await _open()
	(_m.get_node("WaveManager") as WaveManager).enabled = false
	await _wait(0.15)
	await _shot("salida_1_de_frente")
	await _wait(1.3)
	await _shot("salida_2_girando")
	await _wait(0.8)
	await _shot("salida_3_casi_detras")
	await _wait(1.6)
	await _shot("salida_4_ya")
	await _wait(1.5)
	await _shot("salida_5_parado")


## La isla: de arriba, la playa de la salida de frente y de costado, y un
## punto de fiesta de cerca.
func _isla() -> void:
	await _open()
	(_m.get_node("WaveManager") as WaveManager).enabled = false
	_session.set_physics_process(false)
	var world := _m.get_node("World") as TrickWorld
	var r := world.island_radius
	await _look(Vector3(0.0, 260.0, r * 2.4), Vector3(0.0, 0.0, 10.0))
	await _shot("isla_1_de_arriba")
	await _look(Vector3(0.0, 9.0, r + 48.0), Vector3(0.0, 4.0, r - 10.0))
	await _shot("isla_2_salida_de_frente")
	await _look(Vector3(62.0, 7.0, r + 22.0), Vector3(0.0, 2.0, r - 6.0))
	await _shot("isla_3_salida_de_costado")
	await _look(Vector3(-14.0, 3.5, r + 9.0), Vector3(-22.0, 2.0, r - 6.0))
	await _shot("isla_4_publico_de_cerca")
	var q := world.party_spots[3]
	var out := q.normalized()
	var side := Vector2(-out.y, out.x)
	var from := q + out * 22.0 + side * 9.0
	await _look(Vector3(from.x, 5.0, from.y), Vector3(q.x, 1.5, q.y))
	await _shot("isla_5_punto_de_fiesta")
	await _look(Vector3(-r * 2.2, 30.0, -r * 1.2), Vector3(0.0, 8.0, 0.0))
	await _shot("isla_6_de_lejos")
	# Con todo el público enloquecido (un combo grande).
	world._fever_time = 30.0
	await _wait(1.5)
	await _look(Vector3(18.0, 4.0, r + 14.0), Vector3(-6.0, 2.5, r - 8.0))
	await _shot("isla_7_fiebre")


## El HUD de los combos: el cartel de COMBO, los fans y las fotos, y el COMBO MAXIMO.
func _hud() -> void:
	await _open()
	await _play_at(Vector3(0.0, 0.0, 420.0), PI)
	await _wait(0.3)
	var links: Array[StringName] = [&"air", &"lip", &"air"]
	for k in links:
		_session._add_link(_rider, k)
	_session._add_points(_rider, 1200)
	await _wait(0.6)
	await _shot("hud_1_combo_x3")
	for k in [&"tube", &"air", &"lip", &"air"]:
		_session._add_link(_rider, k)
		_session._add_points(_rider, 900)
	await _wait(1.2)
	await _shot("hud_2_combo_grande_fans")
	await _wait(0.5)
	await _shot("hud_3_combo_grande_fans_b")
	_session.combo_of(_rider).complete(&"air")
	_session.combo_of(_rider).complete(&"lip")
	_session.combo_of(_rider).complete(&"tube")
	_session._check_maximo(_rider)
	await _wait(0.5)
	await _shot("hud_4_combo_maximo")
	await _wait(1.0)
	await _shot("hud_5_combo_maximo_b")


## El crucero: de costado, de frente y de arriba (con su estela), y el salto
## con la cámara del juego.
func _crucero() -> void:
	await _open()
	await _play_at(Vector3(0.0, 0.0, 420.0), PI)
	_session.events.start_event(&"ship")
	var ship := _session.events.current as CruiseShip
	await _wait(4.5)
	var d := Vector3(ship.course_dir.x, 0.0, ship.course_dir.y)
	var s := Vector3(-d.z, 0.0, d.x)
	var c := ship.position
	await _look(c + s * 62.0 + Vector3.UP * 9.0 + d * 8.0, c + Vector3.UP * 5.0)
	await _shot("crucero_1_de_costado")
	c = ship.position
	await _look(c + d * 70.0 + s * 26.0 + Vector3.UP * 8.0, c + Vector3.UP * 5.0)
	await _shot("crucero_2_de_frente")
	c = ship.position
	await _look(c + Vector3.UP * 85.0 - d * 20.0, c)
	await _shot("crucero_3_de_arriba")
	c = ship.position
	await _look(c - d * 60.0 + s * 20.0 + Vector3.UP * 14.0, c + Vector3.UP * 5.0)
	await _shot("crucero_4_de_atras")
	# El salto, con la cámara del juego: viene de costado, derecho a la estela.
	_game_camera()
	c = ship.position + d * 9.0
	var from := c + s * 58.0
	_put(Vector3(from.x, 0.0, from.z), atan2(s.x, s.z))
	await _wait(1.6)
	await _shot("crucero_5_llegando")
	for i in 7:
		await _wait(0.45)
		await _shot("crucero_6_salto_%d" % i)
	await _wait(1.2)
	await _shot("crucero_7_despues")
	print("saltos: ", ship.jumps, " puntos: ", _session.score_of(_rider))
	# El salto visto de costado (cámara propia).
	c = ship.position + d * 9.0
	from = c - s * 58.0
	_put(Vector3(from.x, 0.0, from.z), atan2(-s.x, -s.z))
	await _wait(2.6)
	for i in 4:
		c = ship.position
		await _look(c + d * 55.0 + Vector3.UP * 12.0, c + Vector3.UP * 12.0)
		await _shot("crucero_8_salto_de_frente_%d" % i)
		await _wait(0.4)


## La ballena: nadando (de costado y de arriba), con el surfista en el lomo,
## el chorro, y la zambullida con el coletazo y su ola.
func _ballena() -> void:
	await _open()
	await _play_at(Vector3(0.0, 0.0, 420.0), PI)
	_session.events.start_event(&"whale")
	var whale := _session.events.current as Whale
	whale._swim_left = 40.0
	_put(Vector3(60.0, 0.0, 380.0), 0.0)
	await _wait(1.2)
	var d := Vector3(whale.course_dir.x, 0.0, whale.course_dir.y)
	var s := Vector3(-d.z, 0.0, d.x)
	await _look(whale.position + s * 26.0 + Vector3.UP * 5.0, whale.position + Vector3.UP * 0.5)
	await _shot("ballena_1_saliendo")
	await _wait(2.5)
	await _look(whale.position + s * 26.0 + Vector3.UP * 5.0 + d * 4.0, whale.position + Vector3.UP * 0.5)
	await _shot("ballena_2_de_costado")
	await _look(whale.position + Vector3.UP * 30.0 - d * 6.0, whale.position)
	await _shot("ballena_3_de_arriba")
	await _look(whale.position + d * 24.0 + s * 8.0 + Vector3.UP * 4.0, whale.position + Vector3.UP * 1.0)
	await _shot("ballena_4_de_frente")
	await _look(whale.position + d * 15.0 + s * 9.0 + Vector3.DOWN * 0.6, whale.position + d * 6.0 + Vector3.DOWN * 1.0)
	await _shot("ballena_4b_la_cara")
	# Con una aleta saludando.
	for i in 40:
		if whale._fins[1].rotation.z > 0.75:
			break
		await _wait(0.15)
	await _look(whale.position + s * 24.0 + Vector3.UP * 4.0 + d * 10.0, whale.position + Vector3.UP * 1.0)
	await _shot("ballena_4c_saluda")
	# Se sube: con la cámara del juego y de costado.
	var back := whale.back_point()
	_put(back, whale.rotation.y)
	whale.mount(_rider)
	_game_camera()
	await _wait(1.5)
	await _shot("ballena_5_surfeando")
	await _look(whale.position + s * 20.0 + Vector3.UP * 5.0 + d * 6.0, whale.back_point() + Vector3.UP)
	await _shot("ballena_6_surfeando_de_costado")
	_game_camera()
	# Aguanta el equilibrio hasta el final.
	var hold := func() -> void:
		var st := _rider.state_machine.current
		if _rider.on_whale():
			st.set("balance", 0.0)
			st.set("_push", 0.0)
			st.set("_push_target", 0.0)
	physics_frame.connect(hold)
	await _wait(Whale.RIDE_TIME - 1.5 + 0.25)
	await _shot("ballena_7_chorro")
	await _wait(0.5)
	await _look(whale.position + s * 34.0 + Vector3.UP * 9.0, whale.position + Vector3.UP * 9.0)
	await _shot("ballena_8_chorro_de_costado")
	_game_camera()
	await _wait(0.6)
	await _shot("ballena_9_por_los_aires")
	physics_frame.disconnect(hold)
	# La zambullida y el coletazo (se va 1 s después de lanzarlo): cuadro por
	# cuadro, con la ballena quieta en cada momento.
	var slap := {"wave": null}
	whale.slapped.connect(func(w: Swell) -> void: slap.wave = w)
	for i in 200:
		if whale.stage == Whale.Stage.DIVING:
			break
		await physics_frame
	whale.set_physics_process(false)
	var n := 0
	for k: float in [0.12, 0.28, 0.42, 0.55, Whale.SLAP_AT + 0.02, Whale.SLAP_AT + 0.1, 0.85]:
		whale._stage_time = k * Whale.DIVE_TIME
		whale._time += 0.25
		if k >= Whale.SLAP_AT and not whale._slapped:
			whale._slapped = true
			whale._slap()
		whale._pose(0.0)
		var wp := Vector3(whale.position.x, 0.0, whale.position.z)
		await _look(wp + s * 32.0 + Vector3.UP * 6.0 - d * 8.0, wp - d * 5.0 + Vector3.UP * 3.0)
		await _shot("ballena_10_zambullida_%d" % n)
		if n == 3:
			# La cola parada, vista desde atrás (como la ve el que la sigue).
			await _look(wp - d * 30.0 + Vector3.UP * 3.0 + s * 4.0, wp + Vector3.UP * 3.5)
			await _shot("ballena_10b_cola_de_atras")
		n += 1
	whale.set_physics_process(true)
	await _wait(3.0)
	var w: Swell = slap.wave
	if w:
		var wc := Vector3(w.center.x, 0.0, w.center.y)
		var wd := Vector3(w.direction.x, 0.0, w.direction.y)
		await _look(wc + wd * 60.0 + Vector3.UP * 12.0 + Vector3(-wd.z, 0.0, wd.x) * 30.0, wc + Vector3.UP * 5.0)
		await _shot("ballena_11_ola_del_coletazo")
	print("puntos: ", _session.score_of(_rider))


## La ola monstruo: de costado y con la cámara del juego.
func _monstruo() -> void:
	await _open()
	await _play_at(Vector3(0.0, 0.0, 420.0), PI)
	_session.events.start_event(&"monster")
	var w := _session.events.monster
	await _wait(5.0)
	var wc := Vector3(w.center.x, 0.0, w.center.y)
	var wd := Vector3(w.direction.x, 0.0, w.direction.y)
	var ws := Vector3(-wd.z, 0.0, wd.x)
	await _look(wc + ws * 120.0 + wd * 40.0 + Vector3.UP * 14.0, wc + Vector3.UP * 8.0)
	await _shot("monstruo_1_de_costado")
	_game_camera()
	wc = Vector3(w.center.x, 0.0, w.center.y)
	var from := wc + wd * 75.0
	_put(Vector3(from.x, 0.0, from.z), atan2(wd.x, wd.z))
	await _wait(1.0)
	await _shot("monstruo_2_viene")
	for i in 6:
		await _wait(0.7)
		await _shot("monstruo_3_salto_%d" % i)
	print("puntos: ", _session.score_of(_rider))
