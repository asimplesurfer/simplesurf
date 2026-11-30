extends SceneTree
## Capturas de la meta (CourseMarkers): una hoja con cuatro vistas (llegando
## como el jugador, de lejos, de costado y de cerca, desde abajo de la bandera).
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_finish.gd -- salida.png [mapa] [poste]
## Con "poste", las cuatro vistas son de cerca de la punta de un poste (el banderín).

const VIEWS := [
	Vector3(-3.0, 2.7, 18.0),
	Vector3(8.0, 6.0, 70.0),
	Vector3(38.0, 4.0, -6.0),
	Vector3(-14.0, 1.6, 4.0),
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://finish.png"
	GameSettings.load_settings()
	GameSettings.track_layout = TrackMap.index_of(args[1] if args.size() > 1 else "tropical")
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 0, 1)
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	(m.get_node("Views") as CanvasItem).visible = false
	(m.get_node("WaveManager") as WaveManager).enabled = false
	var course := m.get_node("Course") as Course
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var center := course.track.position_at(0.0, 0.0)
	var side_dir := (course.track.position_at(0.0, 1.0) - center).normalized()
	var t := course.track.tangent_at(0.0)
	var fwd := Vector3(t.x, 0.0, t.z).normalized()
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	var pole := args.has("poste")
	for k in VIEWS.size():
		var off: Vector3 = VIEWS[k]
		# x: de costado; y: altura; z: antes de la meta (por donde se llega).
		cam.global_position = center + side_dir * off.x + Vector3.UP * off.y - fwd * off.z
		var look := center + Vector3.UP * (7.0 if k == 3 else 4.0)
		if k == 2:
			look = center + side_dir * course.half_width * 0.6 + Vector3.UP * 4.0
		if pole:
			var top := center + side_dir * course.half_width + Vector3.UP * 9.0
			var around := [Vector3(-6.0, 1.0, 7.0), Vector3(5.0, 0.5, 6.0), Vector3(0.0, -6.0, 6.0), Vector3(-2.0, 2.0, -7.0)]
			var a: Vector3 = around[k]
			cam.global_position = top + side_dir * a.x + Vector3.UP * a.y - fwd * a.z
			look = top
		cam.look_at(look, Vector3.UP)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((k % 2) * 640, (k / 2) * 360))
	sheet.save_png(out)
	print("captura ", out)
	quit()
