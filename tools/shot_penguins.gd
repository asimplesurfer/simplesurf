extends SceneTree
## Capturas de los pingüinos (PenguinModels) dentro del juego, para revisarlos
## a ojo: las cuatro poses en fila sobre un témpano chato, de frente, de
## costado, de espalda, desde abajo y de cerca, a la hora que se pida.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_penguins.gd -- carpeta [dia|atardecer|noche]

const MAP := "res://tests/maps/prueba_hielo.json"
## Dónde se ponen (lejos de la pista y de los témpanos del mapa de prueba).
const AT := Vector3(40.0, 0.0, 40.0)
## Van en diagonal: de frente se ven uno al lado del otro y de costado, también.
const STEP := Vector3(1.5, 0.0, 1.5)
const VIEWS := {
	"frente": [Vector3(0.0, 1.0, -5.4), Vector3(0.0, 0.6, 0.0)],
	"costado": [Vector3(5.4, 1.0, 0.0), Vector3(0.0, 0.6, 0.0)],
	"espalda": [Vector3(0.0, 1.5, 5.6), Vector3(0.0, 0.6, 0.0)],
	"abajo": [Vector3(-4.0, 0.45, -4.0), Vector3(0.0, 0.8, 0.0)],
	"cerca": [Vector3(-0.2, 0.9, -3.6), Vector3(1.3, 0.6, 0.0)],
	"arriba": [Vector3(-2.0, 5.0, -3.4), Vector3(0.0, 0.4, 0.0)],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if args.size() > 0 else "user://penguins"
	DirAccess.make_dir_recursive_absolute(dir)
	var times := {"dia": GameSettings.TimeOfDay.DAY, "atardecer": GameSettings.TimeOfDay.SUNSET,
		"noche": GameSettings.TimeOfDay.NIGHT}
	var hour: int = GameSettings.TimeOfDay.DAY
	var tag := "dia"
	for a in args:
		if times.has(a):
			hour = times[a]
			tag = a
	GameSettings.load_settings()
	GameSettings.time_of_day = hour
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 0, 1)
	config.time_of_day = hour
	config.weather = GameSettings.Weather.SUNNY
	config.custom_map = TrackMap.load_file(MAP)
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	(m.get_node("Views") as CanvasItem).visible = false
	(m.get_node("WaveManager") as WaveManager).enabled = false
	var water := m.get_node("Water") as Water
	if water:
		water.swells.clear()
		water.clear_swells()
	# Una placa de hielo para pararlos.
	var floe := IceModels.instance("floe_1", false)
	floe.position = AT
	floe.scale = Vector3(7.0, 2.0, 7.0)
	m.add_child(floe)
	var k_pose := 0
	for pose in PenguinModels.POSES:
		var p := PenguinModels.instance(pose, true)
		p.position = AT + STEP * (k_pose - 1.5) + Vector3(0.0, 0.32 + (0.7 if pose == PenguinModels.DIVE else 0.0), 0.0)
		m.add_child(p)
		k_pose += 1
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var sheet := Image.create(1920, 720, false, Image.FORMAT_RGB8)
	var k := 0
	for view in VIEWS:
		cam.global_position = AT + (VIEWS[view][0] as Vector3)
		cam.look_at(AT + (VIEWS[view][1] as Vector3), Vector3.UP)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((k % 3) * 640, (k / 3) * 360))
		k += 1
	sheet.save_png(dir.path_join("pinguinos_%s.png" % tag))
	print("captura pinguinos_", tag)
	quit()
