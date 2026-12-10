extends SceneTree
## Capturas del rebote arriba de un arco (ver Rider.arch_bounce): el surfista
## cae desde un salto sobre la parte de arriba del arco y, en vez de caerse,
## rebota hacia adelante y arriba y pasa el arco. Una tira por vista (de
## costado y de atrás), de izquierda a derecha cada 0,13 s.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 640x360 --script res://tools/shot_arch_bounce.gd -- carpeta [diseño]

const FRAMES := 8
const EVERY := 8

var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir_out: String = args[0] if args.size() > 0 else "user://arch_bounce"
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
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	race.skip_countdown()
	(m.get_node("Views") as CanvasItem).visible = false
	(m.get_node("WaveManager") as WaveManager).enabled = false
	var water := m.get_node("Water") as Water
	water.clear_swells()
	var course := m.get_node("Course") as Course
	var rider: Rider = race.racers[0]
	for r in race.racers:
		if r != rider:
			r.process_mode = Node.PROCESS_MODE_DISABLED
			r.position += Vector3(0.0, 0.0, 3000.0)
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
	_cam.fov = 55.0
	_cam.far = 900.0
	root.add_child(_cam)
	var look := arch.look
	var f := -look.global_transform.basis.z
	var fwd := Vector3(f.x, 0.0, f.z).normalized()
	var side := fwd.cross(Vector3.UP)
	var top := 0.0
	while look.is_hitting_at(look.global_position + Vector3.UP * top) or top < look.catch_top:
		top += 0.1
	var base := look.global_position
	var views := {
		"costado": [base + side * 22.0 + fwd * 3.0 + Vector3.UP * 6.0, base + fwd * 3.0 + Vector3.UP * 6.0],
		"atras": [base - fwd * 18.0 + side * 6.0 + Vector3.UP * 9.0, base + fwd * 4.0 + Vector3.UP * 6.0],
	}
	for view in views:
		rider.arch_grace = 0.0
		rider.position = base + Vector3.UP * (top + 1.5) - fwd * 1.5
		rider.heading = atan2(-fwd.x, -fwd.z)
		rider.speed = 6.0
		rider.vertical_speed = 2.0
		rider.grounded = false
		rider.state_machine.transition_to(&"airborne")
		_cam.current = true
		_cam.look_at_from_position(views[view][0], views[view][1])
		var shots: Array[Image] = []
		for k in FRAMES:
			for i in EVERY:
				await physics_frame
			_cam.current = true
			await RenderingServer.frame_post_draw
			shots.append(root.get_viewport().get_texture().get_image())
		var w := shots[0].get_width()
		var h := shots[0].get_height()
		var cols := 4
		var strip := Image.create(w * cols, h * ceili(float(FRAMES) / cols), false, shots[0].get_format())
		for i in shots.size():
			strip.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
		var path := dir_out.path_join("rebote_arco_%s_%s.png" % [look_id, view])
		strip.save_png(path)
		print("guardada: ", path)
		await process_frame
	quit()
