extends SceneTree
## Capturas del final de carrera: la cámara dando la vuelta, el festejo de
## frente (con el HUD: solo el puesto), los resultados y el desfile en fila
## visto de costado.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_celebrate.gd -- salida.png [mapa]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://celebrate.png"
	GameSettings.load_settings()
	GameSettings.track_layout = TrackMap.index_of(args[1] if args.size() > 1 else "classic")
	GameSettings.time_of_day = GameSettings.TimeOfDay.DAY
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 3, 1)
	var m: Node = load("res://main.tscn").instantiate()
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	root.add_child(m)
	for i in 10:
		await process_frame
	var course := m.get_node("Course") as Course
	course.hazards_enabled = false
	race.skip_countdown()
	for i in 120:
		await physics_frame
	var me: Rider = race.humans()[0]
	# Da la vuelta enseguida, a un costado del medio.
	var a := race.progress_of(me)
	while not race.finished(me):
		var p := course.track.position_at(a)
		me.position = Vector3(p.x, me.position.y, p.z)
		me.heading = course.track.heading_at(a)
		me.speed = 14.0
		await physics_frame
		a += 0.06
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	var shots := [0.8, 2.0, 3.8]
	var t := 0.0
	if args.has("sin-resultados"):
		(m.get_node("Results") as CanvasLayer).visible = false
	for k in shots.size():
		while t < float(shots[k]):
			await physics_frame
			t += 1.0 / 60.0
		await _grab(sheet, k)
	# El desfile en fila, de costado (después de que se acomodan).
	for i in 60 * 20:
		await physics_frame
	(m.get_node("Results") as CanvasLayer).visible = false
	(m.get_node("Views") as CanvasItem).visible = false
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var order := race._finish_order
	var mid := (order[0].position + order[order.size() - 1].position) * 0.5
	var side := order[0].global_transform.basis.x
	cam.global_position = mid - side * 22.0 + Vector3.UP * 5.0
	cam.look_at(mid + Vector3.UP * 1.0, Vector3.UP)
	await _grab(sheet, 3)
	sheet.save_png(out)
	print("captura ", out)
	quit()


func _grab(sheet: Image, k: int) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(640, 360)
	sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((k % 2) * 640, (k / 2) * 360))
