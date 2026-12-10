extends SceneTree
## Capturas de un mapa para revisarlo a ojo: desde donde se pida, o un
## recorrido automático (la vista de quien corre, cada tanto, y una desde
## arriba). Sirve para revisar piezas y modelos nuevos dentro del juego (de
## frente, de costado, desde abajo) a cualquier hora y con cualquier clima.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_map.gd -- carpeta mapa [dia|atardecer|noche] [sol|tormenta] [olas] [vistas...]
## - mapa: el nombre de un mapa del juego ("glaciar") o un archivo .json.
## - vistas: "nombre:x,y,z:tx,ty,tz" (la cámara en x,y,z mirando a tx,ty,tz).
##   Sin vistas: el recorrido automático.
## - "olas": deja las olas grandes (sin esto no hay: tapan la vista).
## - "corredor": deja al surfista y lo pone delante de la cámara en cada
##   vista del recorrido (para ver los tamaños al lado suyo).

var _cam: Camera3D
var _dir: String
var _rider: Rider


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "user://map"
	DirAccess.make_dir_recursive_absolute(_dir)
	var map_arg: String = args[1] if args.size() > 1 else TrackMap.DEFAULT_ID
	var times := {"dia": GameSettings.TimeOfDay.DAY, "atardecer": GameSettings.TimeOfDay.SUNSET,
		"noche": GameSettings.TimeOfDay.NIGHT}
	var hour: int = GameSettings.TimeOfDay.DAY
	var weather: int = GameSettings.Weather.SUNNY
	var views: Array[String] = []
	for i in range(2, args.size()):
		var a := args[i]
		if times.has(a):
			hour = times[a]
		elif a == "tormenta":
			weather = GameSettings.Weather.STORM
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
	(m.get_node("Views") as CanvasItem).visible = false
	if not args.has("olas"):
		var water := m.get_node("Water") as Water
		(m.get_node("WaveManager") as WaveManager).enabled = false
		water.swells.clear()
		water.clear_swells()
	var course := m.get_node("Course") as Course
	for node in get_nodes_in_group("riders"):
		_rider = node as Rider
		break
	if _rider:
		_rider.process_mode = Node.PROCESS_MODE_DISABLED
		if not args.has("corredor"):
			_rider.visible = false
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = Horizon.VIEW_FAR
	root.add_child(_cam)
	_cam.current = true
	for i in 30:
		await process_frame
	# El anillo de islas lejanas de la cámara del juego queda quieto donde ella
	# estaba (a 430 m): lejos de la largada se vería como una pared en la pista.
	for h in get_nodes_in_group("horizon"):
		var rings = h.get("_rings")
		if rings is Dictionary:
			for c in rings.keys():
				if c != _cam:
					(rings[c] as Node3D).visible = false

	if views.is_empty():
		var n := 8
		for i in n:
			var a := -PI + TAU * (i + 0.25) / n
			var p := course.track.position_at(a)
			var ahead := course.track.position_at(a + 28.0 / maxf(course.track.length() / TAU, 1.0))
			var dir := (ahead - p).normalized()
			if _rider and args.has("corredor"):
				_rider.position = p + dir * 9.0
				_rider.heading = atan2(-dir.x, -dir.z)
			await _shot("pista_%d" % i, p - dir * 4.0 + Vector3.UP * 4.2, p + dir * 30.0 + Vector3.UP * 1.5)
		await _shot("arriba", Vector3(0.0, 330.0, 1.0), Vector3.ZERO)
	for v in views:
		var parts := v.split(":")
		if parts.size() < 3:
			continue
		await _shot(parts[0], _vec(parts[1]), _vec(parts[2]))
	quit()


func _vec(s: String) -> Vector3:
	var f := s.split_floats(",")
	return Vector3(f[0], f[1], f[2]) if f.size() >= 3 else Vector3.ZERO


func _shot(shot_name: String, from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join(shot_name + ".png"))
	print("captura ", shot_name)
