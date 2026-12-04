extends SceneTree
## Capturas del HUD de carrera: la cuenta regresiva, la pantalla entera y el
## minimapa en cada uno de sus estilos (ver TrackMinimap.STYLES), con los
## corredores repartidos por la pista.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 --resolution 1920x1080
##        --fixed-fps 60 --script res://tools/shot_hud.gd -- carpeta [dia|atardecer|noche] [sol|tormenta] [mapa]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://hud"
	DirAccess.make_dir_recursive_absolute(out)
	var hour := args[1] if args.size() > 1 else "dia"
	var storm := args.size() > 2 and args[2] == "tormenta"
	GameSettings.load_settings()
	GameSettings.time_of_day = {"atardecer": GameSettings.TimeOfDay.SUNSET, "noche": GameSettings.TimeOfDay.NIGHT}.get(hour, GameSettings.TimeOfDay.DAY)
	GameSettings.weather = GameSettings.Weather.STORM if storm else GameSettings.Weather.SUNNY
	if args.size() > 3:
		GameSettings.track_layout = TrackMap.index_of(args[3])
	var config := RaceConfig.create(1, 5, 2)
	var m: Node = load("res://main.tscn").instantiate()
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	root.add_child(m)
	for i in 50:
		await process_frame
	await _save(out.path_join("cuenta.png"))
	race.skip_countdown()
	for i in 40 if not storm else 400:
		await process_frame
	var track := race.course.track
	var me := race.humans()[0]
	var a0 := track.angle_of(me.global_position)
	# (Se carga acá: nombrarlo arriba hace que se arme antes que sus clases.)
	var minimap: GDScript = load("res://ui/hud/track_minimap.gd")
	for i in (minimap.get("STYLES") as Array).size():
		minimap.set("style", i)
		for f in 3:
			_spread(race, a0)
			await process_frame
		await _save(out.path_join("estilo_%02d.png" % (i + 1)), Rect2i(0, 0, 500, 420))
		if i == 0:
			await _save(out.path_join("pantalla.png"))
	print("LISTO ", out)
	quit()


## Los corredores repartidos por la pista (el jugador, tercero).
func _spread(race: Node, a0: float) -> void:
	var track: TrackSpace = race.get("course").track
	var racers: Array = race.get("racers")
	var offsets := [0.0, 0.55, 0.3, -0.35, 1.4, -1.1]
	for i in racers.size():
		var r: Node3D = racers[i]
		var a: float = a0 + float(offsets[i % offsets.size()])
		var p := track.position_at(a)
		var t := track.tangent_at(a)
		var side := Vector3(-t.z, 0.0, t.x).normalized() * 6.0 * float((i % 3) - 1)
		r.global_position = Vector3(p.x, r.global_position.y, p.z) + side


func _save(path: String, crop: Rect2i = Rect2i()) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if crop.size != Vector2i.ZERO:
		img = img.get_region(crop)
	img.save_png(path)
