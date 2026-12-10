extends SceneTree
## Capturas de los diseños de los círculos de nitro (RingLook) en un mapa
## (Tropical si no se dice otro: mapa=<id> o mapa=<archivo.json>), a la hora
## que se pida (de día si no se dice): por cada círculo, una hoja con seis
## vistas (como lo ve el que llega de lejos y de cerca, de costado, de frente
## bien cerca, desde arriba y desde abajo, mirando el techo).
## Con "anim", además, una tira de cuadros (para ver lo que se mueve): tres
## como lo ve el que llega (los que saltan se ven de perfil) y tres en
## diagonal, más de cerca.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_ring_looks.gd -- carpeta [ids,separados|todos] [anim] \
##     [mapa=<id o archivo.json>] [dia|atardecer|noche]

const VIEWS := {
	"lejos": Vector3(0.0, 2.7, 34.0),
	"llegando": Vector3(0.0, 2.7, 13.0),
	"costado": Vector3(17.0, 3.5, 0.0),
	"cerca": Vector3(-0.6, 2.2, 6.0),
	"arriba": Vector3(-9.0, 15.0, 14.0),
	"abajo": Vector3(1.2, 0.9, 3.4),
}
## Hacia dónde mira cada vista (m sobre el agua, en el centro del círculo).
const LOOK_AT := {"abajo": 7.0, "arriba": 3.0}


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
	var times := {"dia": GameSettings.TimeOfDay.DAY, "atardecer": GameSettings.TimeOfDay.SUNSET,
		"noche": GameSettings.TimeOfDay.NIGHT}
	var hour: int = GameSettings.TimeOfDay.DAY
	var tag := ""
	for a in args:
		if a.begins_with("mapa="):
			map_id = a.substr(5)
		elif times.has(a):
			hour = times[a]
			tag = "" if a == "dia" else "_" + a
	GameSettings.time_of_day = hour
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 0, 1)
	config.time_of_day = hour
	config.weather = GameSettings.Weather.SUNNY
	if map_id.ends_with(".json"):
		config.custom_map = TrackMap.load_file(map_id)
	else:
		GameSettings.track_layout = TrackMap.index_of(map_id)
		config.layout = GameSettings.track_layout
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
	var done := {}
	for ring in course.rings:
		if ring.look == null or done.has(ring.look_id):
			continue
		if not only.is_empty() and not only.has(ring.look_id):
			continue
		done[ring.look_id] = true
		var sheet := Image.create(1920, 720, false, Image.FORMAT_RGB8)
		var k := 0
		for view in VIEWS:
			_aim(cam, ring, VIEWS[view], LOOK_AT.get(view, 2.0))
			for i in 4:
				await process_frame
			sheet.blit_rect(await _grab(), Rect2i(0, 0, 640, 360), Vector2i((k % 3) * 640, (k / 3) * 360))
			k += 1
		sheet.save_png(dir.path_join(ring.look_id + tag + ".png"))
		print("captura ", ring.look_id)
		if anim:
			# Tres cuadros seguidos como lo ve el que llega (a 10 m) y tres en diagonal.
			var strip := Image.create(1920, 720, false, Image.FORMAT_RGB8)
			for f in 6:
				_aim(cam, ring, Vector3(-1.0, 2.7, 10.0) if f < 3 else Vector3(6.5, 2.4, 6.5), 2.0 if f < 3 else 3.0)
				for i in 9:
					await process_frame
				strip.blit_rect(await _grab(), Rect2i(0, 0, 640, 360), Vector2i((f % 3) * 640, (f / 3) * 360))
			strip.save_png(dir.path_join(ring.look_id + tag + "_anim.png"))
	quit()


## La pantalla, achicada para la hoja.
func _grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(640, 360)
	return img


## La cámara en `off` (x: costado, y: altura, z: atrás del círculo, por donde
## se llega), mirando al círculo a `height` m sobre el agua.
func _aim(cam: Camera3D, ring: NitroRing, off: Vector3, height: float = 2.0) -> void:
	var b := ring.global_transform.basis
	var base := ring.look.global_position
	base.y = 0.0
	cam.global_position = base + b.x * off.x + Vector3.UP * off.y + b.z * off.z
	cam.look_at(base + Vector3.UP * height, Vector3.UP)
