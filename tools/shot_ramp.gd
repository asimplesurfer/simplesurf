extends SceneTree
## Capturas de un surfista usando una rampa (pieza "ramp"), cuadro por cuadro:
## para revisar que la tabla va apoyada en el hielo (ni hundida ni flotando),
## que el salto se ve natural y que la rampa flota con el agua.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##     --resolution 960x540 --script res://tools/shot_ramp.gd -- carpeta [rampa] [vista] [olas] [tormenta] [turbo] [atras]
## - rampa: cuál de las del mapa de prueba (tests/maps/prueba_rampa.json): 0 la
##   normal, 1 la chica, 2 la grande.
## - vista: "costado" (por defecto), "alto" (de costado y desde arriba),
##   "detras" (de atrás y arriba, para ver la tabla sobre el hielo), "jugador"
##   (la cámara del juego), "frente" (desde adelante de la punta) o "arriba".
## - "olas": con las olas grandes; "tormenta": con tormenta; "turbo": entra
##   con turbo; "atras": viene de frente a la pared de atrás (la choca).
## - "ola": una ola grande sola que le pasa por abajo a la rampa (de la punta
##   a la entrada), más lento: un cuadro cada 15 pasos. Con "solo", sin el
##   surfista (para mirar la rampa flotando).
## Deja cuadro_00.png, cuadro_01.png... (uno cada 6 pasos de física).

const EVERY := 6
const FRAMES := 20


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "user://ramp"
	DirAccess.make_dir_recursive_absolute(dir)
	var index := 0
	var view := "costado"
	for a in args.slice(1):
		if a.is_valid_int():
			index = int(a)
		elif a in ["costado", "alto", "detras", "jugador", "frente", "arriba"]:
			view = a
	GameSettings.load_settings()
	var config := RaceConfig.create(1, 0, 1)
	config.time_of_day = GameSettings.TimeOfDay.DAY
	config.weather = GameSettings.Weather.STORM if args.has("tormenta") else GameSettings.Weather.SUNNY
	config.custom_map = TrackMap.load_file("res://tests/maps/prueba_rampa.json")
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	var water := m.get_node("Water") as Water
	if not args.has("olas"):
		(m.get_node("WaveManager") as WaveManager).enabled = false
		water.clear_swells()
	var every := 15 if args.has("ola") else EVERY
	var pin := Vector2.INF
	var course := m.get_node("Course") as Course
	var ramp := course.registered("ramp")[index] as RampPiece
	var rider := race.humans()[0]
	var fwd := ramp.direction()
	var right := Vector2(-fwd.y, fwd.x)
	var c := ramp.center()
	var cam: Camera3D = null
	if view != "jugador":
		(m.get_node("Views") as CanvasItem).visible = false
		cam = Camera3D.new()
		cam.fov = 50.0
		cam.far = Horizon.VIEW_FAR
		root.add_child(cam)
		cam.current = true
		var len := ramp.length()
		var from := Vector3.ZERO
		var at := Vector3(c.x + fwd.x * len * 0.45, ramp.lip_height() * 0.9, c.z + fwd.y * len * 0.45)
		match view:
			"costado":
				from = Vector3(c.x + right.x * (len * 0.8 + 5.0) + fwd.x * len * 0.35, 1.2 + ramp.lip_height() * 0.8,
					c.z + right.y * (len * 0.8 + 5.0) + fwd.y * len * 0.35)
				at = Vector3(c.x + fwd.x * len * 0.35, ramp.lip_height() * 0.9, c.z + fwd.y * len * 0.35)
			"alto":
				# De costado y desde arriba (una ola grande no tapa la cámara).
				from = Vector3(c.x + right.x * (len * 0.6 + 7.0) - fwd.x * len * 0.5, 13.0 + ramp.lip_height(),
					c.z + right.y * (len * 0.6 + 7.0) - fwd.y * len * 0.5)
				at = Vector3(c.x, ramp.lip_height() * 0.5, c.z)
			"detras":
				from = Vector3(c.x - fwd.x * (len * 0.5 + 7.0) + right.x * 3.0, 3.0 + ramp.lip_height() * 0.5,
					c.z - fwd.y * (len * 0.5 + 7.0) + right.y * 3.0)
				at = Vector3(c.x + fwd.x * len * 0.3, ramp.lip_height() * 0.8, c.z + fwd.y * len * 0.3)
			"frente":
				from = Vector3(c.x + fwd.x * (len * 1.6 + 8.0) + right.x * 3.0, 1.2, c.z + fwd.y * (len * 1.6 + 8.0) + right.y * 3.0)
				at = Vector3(c.x, ramp.lip_height() + 1.0, c.z)
			"arriba":
				from = Vector3(c.x + fwd.x * len * 0.4 + 0.1, len * 2.4, c.z + fwd.y * len * 0.4)
				at = Vector3(c.x + fwd.x * len * 0.4, 0.0, c.z + fwd.y * len * 0.4)
		cam.global_position = from
		cam.look_at(at, Vector3.UP)
	# Sale desde atrás de la entrada, derecho a la rampa y ya andando.
	var back := args.has("atras")
	var start := Vector2(c.x, c.z) - fwd * (ramp.length() * 0.5 + 11.0)
	if back:
		start = Vector2(c.x, c.z) + fwd * (ramp.length() * 0.5 + 11.0)
	rider.position = Vector3(start.x, water.height_at(start.x, start.y), start.y)
	var go := -fwd if back else fwd
	rider.heading = atan2(-go.x, -go.y)
	rider.speed = rider.stats.max_speed
	if args.has("turbo"):
		rider.add_nitro(Rider.NITRO_MAX)
	if args.has("ola"):
		var swell := Swell.new()
		swell.center = Vector2(c.x, c.z) + fwd * (ramp.length() * 0.5 + 9.0)
		swell.direction = -fwd
		swell.speed = 5.0
		swell.max_amplitude = 3.5
		swell.amplitude = 3.5
		swell.width = 5.5
		swell.half_length = 30.0
		swell.lifetime = 100.0
		swell.grow_time = 0.01
		water.add_swell(swell)
		if args.has("solo"):
			# El surfista, quieto del otro lado de la rampa (el agua se dibuja
			# con detalle cerca de él: lejos, la ola no se vería).
			pin = Vector2(c.x, c.z) - right * (ramp.solid_half_width() + 9.0) - fwd * 4.0
		else:
			# Llega a la rampa cuando la ola está por la mitad.
			var wait := Vector2(c.x, c.z) - fwd * (ramp.length() * 0.5 + 30.0)
			rider.position = Vector3(wait.x, 0.0, wait.y)
	for i in 4:
		await process_frame
	if args.has("turbo"):
		rider.fire_turbo()
	for k in FRAMES:
		for i in every:
			if pin != Vector2.INF:
				rider.position = Vector3(pin.x, water.height_at(pin.x, pin.y), pin.y)
				rider.speed = 0.0
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join("cuadro_%02d.png" % k))
		# La rampa: cuánto subió, cuánto se ladeó y lo menos que la pista
		# (de la mitad para arriba) le saca al agua.
		var dry := INF
		for i in 6:
			var t := 0.5 + 0.1 * i
			for side: float in [-0.9, 0.0, 0.9]:
				var q := ramp.deck_point(t, side * ramp.half_width_at(t))
				dry = minf(dry, q.y - water.height_at(q.x, q.z))
		var front := ramp.deck_point(0.0)
		print("  rampa: y=%.2f empinada=%.2f ladeada=%.2f entrada=%.2f sobre el agua, pista seca por %.2f" % [
			ramp.center().y, ramp._tilt_fwd, ramp._tilt_side, front.y - water.height_at(front.x, front.z), dry])
		var local := ramp.to_local(rider.position)
		print("cuadro %02d: estado=%s y=%.2f pista=%.2f agua=%.2f a_lo_largo=%.1f vel=%.1f vert=%.1f nitro=%.2f" % [
			k, rider.state_machine.current_name, rider.position.y, ramp.deck_height(rider.position),
			water.height_at(rider.position.x, rider.position.z), local.y, rider.speed, rider.vertical_speed, rider.nitro])
	quit()
