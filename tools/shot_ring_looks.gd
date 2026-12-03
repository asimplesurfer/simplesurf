extends SceneTree
## Capturas de los diseños de los círculos de nitro (RingLook) en un mapa
## (Tropical si no se dice otro: mapa=<id>), de día: por cada círculo, una hoja con cuatro vistas (como lo ve el
## que llega de lejos y de cerca, de costado y de frente bien cerca).
## Con "anim", además, una tira de cuadros de costado (para ver lo que se mueve).
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_ring_looks.gd -- carpeta [ids,separados|todos] [anim] [mapa=<id>]

const VIEWS := {
	"lejos": Vector3(0.0, 2.7, 34.0),
	"llegando": Vector3(0.0, 2.7, 13.0),
	"costado": Vector3(15.0, 3.5, 0.0),
	"cerca": Vector3(-0.6, 2.2, 6.0),
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if args.size() > 0 else "user://ring_looks"
	DirAccess.make_dir_recursive_absolute(dir)
	var only: Array = []
	if args.size() > 1 and args[1] != "todos":
		only = args[1].split(",")
	var anim := args.has("anim")
	GameSettings.load_settings()
	var map_id := "tropical"
	for a in args:
		if a.begins_with("mapa="):
			map_id = a.substr(5)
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
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	(m.get_node("Views") as CanvasItem).visible = false
	# Sin olas grandes (tapan la vista).
	(m.get_node("WaveManager") as WaveManager).enabled = false
	var water := m.get_node("Water") as Water
	if water:
		water.swells.clear()
		water.clear_swells()
	var course := m.get_node("Course") as Course
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	for i in 30:
		await process_frame
	for ring in course.rings:
		if ring.look == null:
			continue
		if not only.is_empty() and not only.has(ring.look_id):
			continue
		var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
		var k := 0
		for view in VIEWS:
			_aim(cam, ring, VIEWS[view])
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((k % 2) * 640, (k / 2) * 360))
			k += 1
		sheet.save_png(dir.path_join(ring.look_id + ".png"))
		print("captura ", ring.look_id)
		if anim:
			# Cuatro cuadros seguidos, como lo ve el que llega (a 10 m).
			var strip := Image.create(1280, 720, false, Image.FORMAT_RGB8)
			_aim(cam, ring, Vector3(-1.0, 2.7, 10.0))
			for f in 4:
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				img.resize(640, 360)
				strip.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((f % 2) * 640, (f / 2) * 360))
			strip.save_png(dir.path_join(ring.look_id + "_anim.png"))
	quit()


## La cámara en `off` (x: costado, y: altura, z: atrás del círculo, por donde
## se llega), mirando al círculo.
func _aim(cam: Camera3D, ring: NitroRing, off: Vector3) -> void:
	var b := ring.global_transform.basis
	var base := ring.look.global_position
	base.y = 0.0
	cam.global_position = base + b.x * off.x + Vector3.UP * off.y + b.z * off.z
	cam.look_at(base + Vector3.UP * 2.0, Vector3.UP)
