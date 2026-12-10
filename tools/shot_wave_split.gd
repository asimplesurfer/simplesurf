extends SceneTree
## Capturas de una ola grande de carrera que llega a un arco y se parte (ver
## Swell.gaps): la parte que choca se deshace, con espuma que salpica contra el
## arco, y del otro lado siguen dos olas, una a cada costado. Arma una tira por
## vista (de frente, como la ve quien corre: la ola viene hacia la cámara; desde
## atrás de la ola; y de costado, desde arriba). De izquierda a derecha, la
## cresta acercándose, contra el arco y pasándolo.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 640x360 --script res://tools/shot_wave_split.gd -- carpeta [diseño]

## Dónde está la cresta en cada cuadro: metros antes del arco (negativo: pasándolo).
const STEPS := [16.0, 8.0, 4.0, 1.0, -3.0, -9.0, -18.0]

var _cam: Camera3D
var _water: Water


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir_out: String = args[0] if args.size() > 0 else "user://wave_split"
	DirAccess.make_dir_recursive_absolute(dir_out)
	var look_id: String = args[1] if args.size() > 1 else "arco1"
	GameSettings.load_settings()
	GameSettings.track_layout = TrackMap.index_of("tropical")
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
	var course := m.get_node("Course") as Course
	var rider: Rider = null
	for node in get_nodes_in_group("riders"):
		rider = node as Rider
		rider.process_mode = Node.PROCESS_MODE_DISABLED
	var arch: NitroRing = null
	for r in course.rings:
		if r.look_id == look_id and r.solid_half_width() > 0.0:
			arch = r
			break
	if arch == null:
		print("no hay un arco ", look_id)
		quit(1)
		return
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 900.0
	root.add_child(_cam)
	_cam.current = true

	# La ola viene de frente a la carrera (como en las carreras): atraviesa el
	# arco en el sentido contrario al que se lo pasa.
	var f := -arch.look.global_transform.basis.z
	var fwd := Vector3(f.x, 0.0, f.z).normalized()
	var wave_dir := -Vector2(fwd.x, fwd.z)
	var side := fwd.cross(Vector3.UP)
	var at := Vector3(arch.position.x, 0.0, arch.position.z)
	var views := {
		"frente": [at - fwd * 26.0 + Vector3.UP * 4.0, at + Vector3.UP * 2.0],
		"atras": [at + fwd * 34.0 + Vector3.UP * 7.0, at + Vector3.UP * 1.5],
		"costado": [at + side * 40.0 - fwd * 4.0 + Vector3.UP * 16.0, at + Vector3.UP * 1.0],
	}
	for view in views:
		_water.clear_swells()
		var s := Swell.new()
		s.splits = true
		s.shrinks = true
		s.direction = wave_dir
		s.center = Vector2(at.x, at.z) - wave_dir * (STEPS[0] + 6.0)
		s.speed = 4.0
		s.max_amplitude = 3.5
		s.width = 6.5
		s.half_length = 34.0
		s.lifetime = 200.0
		s.grow_time = 0.01
		_water.add_swell(s)
		# El agua (con las olas) es un plano que sigue al surfista: va detrás
		# de la cámara (fuera de la foto).
		var eye: Vector3 = views[view][0]
		var back := eye - (views[view][1] as Vector3 - eye).normalized() * 15.0
		if rider:
			rider.global_position = Vector3(back.x, 0.0, back.z)
		var shots: Array[Image] = []
		for target in STEPS:
			while s.local_coords(Vector2(at.x, at.z)).x > float(target):
				await physics_frame
			_cam.look_at_from_position(views[view][0], views[view][1])
			await RenderingServer.frame_post_draw
			shots.append(root.get_viewport().get_texture().get_image())
		var w := shots[0].get_width()
		var h := shots[0].get_height()
		var cols := 4
		var rows := ceili(float(shots.size()) / cols)
		var strip := Image.create(w * cols, h * rows, false, shots[0].get_format())
		for i in shots.size():
			strip.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
		var path := dir_out.path_join("ola_se_parte_%s_%s.png" % [look_id, view])
		strip.save_png(path)
		print("guardada: ", path)
	quit()
