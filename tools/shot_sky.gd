extends SceneTree
## Capturas del cielo y del clima de un mapa, con la cámara del juego (así
## sale también lo que cuelga de ella: la lluvia o la nieve de la tormenta y
## su velo). Para revisar a ojo la aurora, el horizonte y la nevada de los
## mapas de hielo (ver PolarSky y Storm.snow), o el cielo de cualquier mapa.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path . --rendering-driver opengl3 \
##     --resolution 960x540 --script res://tools/shot_sky.gd -- carpeta mapa [dia|atardecer|noche] [sol|tormenta] [olas] [espera=3] [vistas...]
## - mapa: el nombre de un mapa del juego ("glaciar") o un archivo .json.
## - vistas: "nombre:x,y,z:tx,ty,tz" (la cámara en x,y,z mirando a tx,ty,tz).
##   Sin vistas: cuatro, desde la largada, mirando a cada lado a la altura de
##   quien corre.
## - "espera=N": de cada vista saca otra N segundos después (nombre_b.png),
##   para ver cómo se mueven la aurora o la nieve.
## - "olas": deja las olas grandes (sin esto no hay: tapan la vista).
## - "juego": una sola captura (juego.png) tal como se ve jugando, con la
##   cámara de siempre detrás del surfista en la largada y el HUD.

var _dir: String
var _cam: ChaseCamera
var _rider: Rider


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "user://sky"
	DirAccess.make_dir_recursive_absolute(_dir)
	var map_arg: String = args[1] if args.size() > 1 else TrackMap.DEFAULT_ID
	var times := {"dia": GameSettings.TimeOfDay.DAY, "atardecer": GameSettings.TimeOfDay.SUNSET,
		"noche": GameSettings.TimeOfDay.NIGHT}
	var hour: int = GameSettings.TimeOfDay.DAY
	var weather: int = GameSettings.Weather.SUNNY
	var views: Array[String] = []
	var wait := 0.0
	for i in range(2, args.size()):
		var a := args[i]
		if times.has(a):
			hour = times[a]
		elif a == "tormenta":
			weather = GameSettings.Weather.STORM
		elif a.begins_with("espera="):
			wait = a.trim_prefix("espera=").to_float()
		elif a.contains(":"):
			views.append(a)
	GameSettings.load_settings()
	GameSettings.time_of_day = hour
	GameSettings.weather = weather
	var config := RaceConfig.create(1, 0, 1)
	config.time_of_day = hour
	config.weather = weather
	if map_arg.ends_with(".json"):
		var errors := PackedStringArray()
		config.custom_map = TrackMap.load_file(map_arg, errors)
		if config.custom_map == null or not errors.is_empty():
			push_error("mapa con errores: %s" % "; ".join(errors))
			quit(1)
			return
	else:
		GameSettings.track_layout = TrackMap.index_of(map_arg)
		config.layout = GameSettings.track_layout
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	if not args.has("olas"):
		var water := m.get_node("Water") as Water
		(m.get_node("WaveManager") as WaveManager).enabled = false
		water.swells.clear()
		water.clear_swells()
	var split := m.get_node("Views") as SplitScreen
	if args.has("juego"):
		# Tal como se ve jugando: la cámara de siempre detrás del surfista
		# (quieto en la largada) y con el HUD.
		for i in 150:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_dir.path_join("juego.png"))
		print("captura juego")
		quit()
		return
	for hud in split.huds:
		hud.visible = false
	_cam = split.cameras[0]
	_cam.set_process(false)
	_cam.set_physics_process(false)
	_cam.fov = 70.0
	for node in get_nodes_in_group("riders"):
		_rider = node as Rider
		break
	if _rider:
		_rider.process_mode = Node.PROCESS_MODE_DISABLED
		_rider.visible = false
	var course := m.get_node("Course") as Course
	if views.is_empty():
		var p := course.track.position_at(-PI + 0.3)
		for i in 4:
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 4.0 + 0.4)
			var from := p + Vector3.UP * 2.7
			var at := from + d * 30.0 + Vector3.UP * 2.0
			views.append("lado_%d:%s:%s" % [i, _txt(from), _txt(at)])
	for i in 30:
		await process_frame
	for v in views:
		var parts := v.split(":")
		if parts.size() < 3:
			continue
		await _shot(parts[0], _vec(parts[1]), _vec(parts[2]))
		if wait > 0.0:
			for i in int(wait * 60.0):
				await process_frame
			await _shot(parts[0] + "_b", _vec(parts[1]), _vec(parts[2]))
	quit()


func _txt(v: Vector3) -> String:
	return "%.2f,%.2f,%.2f" % [v.x, v.y, v.z]


func _vec(s: String) -> Vector3:
	var f := s.split_floats(",")
	return Vector3(f[0], f[1], f[2]) if f.size() >= 3 else Vector3.ZERO


func _shot(shot_name: String, from: Vector3, at: Vector3) -> void:
	# El agua de cada vista sigue a su surfista: va con la cámara.
	if _rider:
		_rider.position = Vector3(from.x, 0.0, from.z)
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	# Que la nieve o la lluvia (que caen en el mundo) lleguen a la vista nueva.
	for i in 70:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join(shot_name + ".png"))
	print("captura ", shot_name)
