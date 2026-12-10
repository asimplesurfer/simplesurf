extends SceneTree
## Capturas de una ola grande de carrera yéndose, para revisar a ojo cómo se
## achica y se hunde en el agua (Swell.shrinks). Arma una tira por vista (de
## frente, como la ve quien corre; desde atrás, como con "Mirar atrás"; y de
## costado): arriba, cómo se iba antes
## (solo bajaba); abajo, cómo se va ahora. De izquierda a derecha, de entera
## a casi ida.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 640x360 --script res://tools/shot_wave_leave.gd -- carpeta [mapa]

## Cuánto le queda para irse en cada cuadro (1 = entera, 0 = ida).
const STEPS := [1.0, 0.8, 0.6, 0.4, 0.25, 0.1]

var _cam: Camera3D
var _water: Water


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "user://wave_leave"
	DirAccess.make_dir_recursive_absolute(dir)
	var map_id: String = args[1] if args.size() > 1 else "tropical"
	GameSettings.load_settings()
	GameSettings.track_layout = TrackMap.index_of(map_id)
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 0, 1)
	config.layout = GameSettings.track_layout
	config.time_of_day = GameSettings.TimeOfDay.DAY
	config.weather = GameSettings.Weather.SUNNY
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	(m.get_node("Views") as CanvasItem).visible = false
	(m.get_node("WaveManager") as WaveManager).enabled = false
	_water = m.get_node("Water") as Water
	_water.clear_swells()
	# La ola la mueve este script (cuadro por cuadro), no el agua.
	_water.set_physics_process(false)
	var course := m.get_node("Course") as Course
	var rider: Rider = null
	for node in get_nodes_in_group("riders"):
		rider = node as Rider
		rider.process_mode = Node.PROCESS_MODE_DISABLED
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 900.0
	root.add_child(_cam)
	_cam.current = true

	# Una ola sobre la pista, adelante de la largada, que viene de frente: en
	# el primer tramo donde el agua está abierta a lo largo de toda la cresta
	# (cerca de la tierra, de las rocas y de los aros las olas se apagan).
	var full_half := course.half_width + 10.0
	var pos := Vector3.ZERO
	var fwd := Vector3.FORWARD
	for step in 40:
		var angle := RaceManager.START_ANGLE + (100.0 + step * 15.0) / maxf(course.track.radius, 10.0)
		pos = course.track.position_at(angle)
		var tan := course.track.tangent_at(angle)
		fwd = Vector3(tan.x, 0.0, tan.z).normalized()
		var across := fwd.cross(Vector3.UP)
		var open := true
		for k in 9:
			for along in [-12.0, 0.0, 12.0]:
				var p: Vector3 = pos + across * lerpf(-full_half, full_half, k / 8.0) + fwd * float(along)
				open = open and _water.land_fade(Vector2(p.x, p.z)) >= 0.999
		if open:
			break
	var side := fwd.cross(Vector3.UP)
	var s := Swell.new()
	s.center = Vector2(pos.x, pos.z)
	s.direction = -Vector2(fwd.x, fwd.z)
	s.speed = 0.0
	s.max_amplitude = 4.0
	s.grow_time = 0.01
	s.fade_time = 4.0
	s.lifetime = 100.0
	_water.add_swell(s)
	var full_width := 7.0
	var views := {
		"frente": [pos - fwd * 30.0 + Vector3.UP * 5.0, pos + Vector3.UP * 1.5],
		"atras": [pos + fwd * 30.0 + Vector3.UP * 5.0, pos + Vector3.UP * 1.5],
		"costado": [pos - side * 34.0 - fwd * 6.0 + Vector3.UP * 6.0, pos + Vector3.UP * 1.0],
	}
	for view in views:
		# El agua (con las olas) es un plano que sigue al surfista: va detrás
		# de la cámara (fuera de la foto).
		var eye: Vector3 = views[view][0]
		var back := eye - (views[view][1] as Vector3 - eye).normalized() * 15.0
		if rider:
			rider.global_position = Vector3(back.x, 0.0, back.z)
		var shots: Array[Image] = []
		for shrinks in [false, true]:
			for k in STEPS:
				s.shrinks = shrinks
				s.age = s.lifetime - float(k) * s.fade_time
				s.set_full_size(full_width, full_half)
				s.update(0.0)
				_water._push_swells()
				_cam.look_at_from_position(views[view][0], views[view][1])
				for i in 4:
					await process_frame
				await RenderingServer.frame_post_draw
				shots.append(root.get_viewport().get_texture().get_image())
		var w := shots[0].get_width()
		var h := shots[0].get_height()
		var strip := Image.create(w * STEPS.size(), h * 2, false, shots[0].get_format())
		for i in shots.size():
			strip.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % STEPS.size()) * w, (i / STEPS.size()) * h))
		strip.save_png(dir.path_join("ola_se_va_%s.png" % view))
		print("guardada: ", dir.path_join("ola_se_va_%s.png" % view))
	quit()
