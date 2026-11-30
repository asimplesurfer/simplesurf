extends SceneTree
## Capturas del público para revisar a ojo: la tribuna de la largada (de frente,
## de costado y de cerca), un punto de fiesta de la playa, alguien tomando sol
## en su toalla y un barco con gente. Un surfista quieto delante de cada cosa
## (así la gente lo mira y se entusiasma). Con "anim", además, una tira de
## cuadros seguidos de la tribuna con el surfista pasando (para ver cómo lo
## siguen con la mirada, los saltos y los flashes).
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_crowd.gd -- carpeta [mapa] [dia|atardecer|noche] [anim] [olas]
## No hay olas grandes al azar (tapan la vista). Con "olas", una ola grande
## viene de la pista hacia la tribuna (tiene que apagarse antes de llegar).

var _cam: Camera3D
var _rider: Rider
var _course: Course
var _dir: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "user://crowd"
	DirAccess.make_dir_recursive_absolute(_dir)
	var map_id: String = args[1] if args.size() > 1 else "tropical"
	var times := {"dia": GameSettings.TimeOfDay.DAY, "atardecer": GameSettings.TimeOfDay.SUNSET,
		"noche": GameSettings.TimeOfDay.NIGHT}
	var hour: int = times.get(args[2] if args.size() > 2 else "dia", GameSettings.TimeOfDay.DAY)
	var waves := args.has("olas")
	GameSettings.load_settings()
	GameSettings.track_layout = TrackMap.index_of(map_id)
	GameSettings.time_of_day = hour
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 0, 1)
	config.layout = GameSettings.track_layout
	config.time_of_day = hour
	config.weather = GameSettings.Weather.SUNNY
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	root.add_child(m)
	for i in 20:
		await process_frame
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	(m.get_node("Views") as CanvasItem).visible = false
	var water := m.get_node("Water") as Water
	(m.get_node("WaveManager") as WaveManager).enabled = false
	if water:
		water.swells.clear()
		water.clear_swells()
	_course = m.get_node("Course") as Course
	for node in get_nodes_in_group("riders"):
		_rider = node as Rider
		break
	if _rider:
		_rider.process_mode = Node.PROCESS_MODE_DISABLED
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 900.0
	root.add_child(_cam)
	_cam.current = true
	for i in 30:
		await process_frame

	var director := _course.get_node_or_null("CrowdDirector") as CrowdDirector
	var stand := director.get_node_or_null("Grandstand") as Node3D if director else null
	if stand:
		var xf := _stand_xf(stand)
		# El surfista en la pista, delante de la tribuna.
		_put_rider(xf.origin + xf.basis.z * 16.0)
		await _shot("tribuna_frente", xf * Vector3(0.0, 4.0, 30.0), xf * Vector3(0.0, 3.0, 0.0))
		await _shot("tribuna_costado", xf * Vector3(-24.0, 3.5, 10.0), xf * Vector3(0.0, 2.5, 0.0))
		await _shot("tribuna_cerca", xf * Vector3(-4.0, 2.6, 11.0), xf * Vector3(-1.0, 3.0, 0.0))
		await _shot("tribuna_atras", xf * Vector3(-14.0, 6.0, -22.0), xf * Vector3(0.0, 2.5, 0.0))
		await _shot("tribuna_abajo", xf * Vector3(9.0, 0.6, 9.0), xf * Vector3(4.0, 1.5, 0.0))
		if waves:
			await _wave_strip(water, xf)
		if args.has("anim"):
			await _pass_strip(xf)
			await _photo_strip(xf)
	# Un punto de fiesta de la playa (el más cercano a la largada).
	var start := _course.track.position_at(RaceManager.START_ANGLE)
	var party := Vector2.INF
	for piece in _course.pieces:
		if piece is TropicalIslandPiece:
			for p in (piece as TropicalIslandPiece).party_spots:
				if party == Vector2.INF or p.distance_to(Vector2(start.x, start.z)) < party.distance_to(Vector2(start.x, start.z)):
					party = p
	if party != Vector2.INF:
		var p3 := Vector3(party.x, 0.6, party.y)
		var to_track := _to_track(p3)
		_put_rider(p3 + to_track * 14.0)
		await _shot("fiesta", p3 + to_track * 24.0 + Vector3.UP * 4.0, p3 + Vector3.UP * 1.2)
		var side := to_track.cross(Vector3.UP)
		await _shot("fiesta_costado", p3 + to_track * 9.0 + side * 16.0 + Vector3.UP * 3.0, p3 + Vector3.UP * 1.0)
		await _shot("fiesta_arriba", p3 + to_track * 6.0 + Vector3.UP * 16.0, p3 - to_track * 1.5)
	# Alguien tomando sol (o sentado en la toalla, de noche).
	for prefix in ["lie0", "lie1", "sitground0", "sit0"]:
		var item := _first_item("Crowd_" + prefix)
		if item == Transform3D():
			continue
		var fwd := item.basis.z.normalized()
		var right := item.basis.x.normalized()
		_put_rider(item.origin + fwd * 14.0)
		await _shot("playa_" + prefix, item.origin + right * 4.0 + fwd * 1.0 + Vector3.UP * 1.0, item.origin + Vector3.UP * 0.3)
		await _shot("playa_" + prefix + "_b", item.origin + fwd * 4.5 + Vector3.UP * 1.6, item.origin + Vector3.UP * 0.4)
	# Un barco con gente.
	var boat := director.get_node_or_null("Boat0") as Node3D if director else null
	if boat:
		var b := boat.global_transform
		var to_track := _to_track(b.origin)
		_put_rider(b.origin + to_track * 12.0)
		await _shot("barco", b.origin + to_track * 14.0 + Vector3.UP * 3.0, b.origin + Vector3.UP * 1.0)
		await _shot("barco_costado", b.origin + b.basis.z * 12.0 + b.basis.x * 4.0 + Vector3.UP * 2.0, b.origin + Vector3.UP * 0.8)
		await _shot("barco_arriba", b.origin + to_track * 4.0 + Vector3.UP * 11.0, b.origin)
	quit()


## Dónde está la tribuna (+Z mira a la pista).
func _stand_xf(stand: Node3D) -> Transform3D:
	var mmi := stand.get_node("Stand") as MultiMeshInstance3D
	return stand.global_transform * mmi.multimesh.get_instance_transform(0)


func _first_item(node_name: String) -> Transform3D:
	for node in root.find_children(node_name, "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi.multimesh and mmi.multimesh.instance_count > 0:
			return mmi.global_transform * mmi.multimesh.get_instance_transform(mmi.multimesh.instance_count / 2)
	return Transform3D()


func _to_track(p: Vector3) -> Vector3:
	var q := _course.track.locate(p)
	var c := _course.track.position_at(q.x)
	var d := Vector3(c.x - p.x, 0.0, c.z - p.z)
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


func _put_rider(p: Vector3) -> void:
	if _rider:
		_rider.position = Vector3(p.x, 0.0, p.z)


func _shot(shot_name: String, from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join(shot_name + ".png"))
	print("captura ", shot_name)


## Seis cuadros: el surfista pasa por delante de la tribuna, de punta a punta
## (la gente lo sigue con la mirada). Después, seis cuadros de costado con el
## surfista quieto adelante (saltos y flashes).
func _pass_strip(xf: Transform3D) -> void:
	var strip := Image.create(1920, 720, false, Image.FORMAT_RGB8)
	_cam.global_position = xf * Vector3(-3.0, 3.6, 12.5)
	_cam.look_at(xf * Vector3(-3.0, 3.4, 0.0), Vector3.UP)
	for f in 6:
		_put_rider(xf * Vector3(lerpf(-28.0, 28.0, f / 5.0), 0.0, 14.0))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		strip.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((f % 3) * 640, (f / 3) * 360))
	strip.save_png(_dir.path_join("tribuna_paso.png"))
	print("captura tribuna_paso")
	var jumps := Image.create(1920, 720, false, Image.FORMAT_RGB8)
	_put_rider(xf * Vector3(-2.0, 0.0, 12.0))
	_cam.global_position = xf * Vector3(-16.0, 3.4, 6.5)
	_cam.look_at(xf * Vector3(-5.0, 3.4, 0.0), Vector3.UP)
	for f in 6:
		for i in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		jumps.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((f % 3) * 640, (f / 3) * 360))
	jumps.save_png(_dir.path_join("tribuna_saltos.png"))
	print("captura tribuna_saltos")


## Una ola grande que viene de la pista hacia la tribuna: seis cuadros de
## costado (se tiene que apagar antes de llegar a los pilotes).
func _wave_strip(water: Water, xf: Transform3D) -> void:
	if water == null:
		return
	var strip := Image.create(1920, 720, false, Image.FORMAT_RGB8)
	_cam.global_position = xf * Vector3(-30.0, 4.5, 16.0)
	_cam.look_at(xf * Vector3(-2.0, 1.0, 4.0), Vector3.UP)
	_put_rider(xf * Vector3(-40.0, 0.0, 40.0))
	var swell := Swell.new()
	var toward := -xf.basis.z.normalized()
	swell.direction = Vector2(toward.x, toward.z)
	var c := xf * Vector3(0.0, 0.0, 26.0)
	swell.center = Vector2(c.x, c.z)
	swell.speed = 5.0
	swell.lifetime = 9.0
	swell.max_amplitude = 2.2
	swell.half_length = 22.0
	if water.can_add_swell():
		water.add_swell(swell)
	for f in 6:
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		strip.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((f % 3) * 640, (f / 3) * 360))
	strip.save_png(_dir.path_join("tribuna_ola.png"))
	print("captura tribuna_ola")


## Nueve cuadros seguidos de un fotógrafo de cerca, con el surfista adelante
## (para ver el flash).
func _photo_strip(xf: Transform3D) -> void:
	var item := _first_item("Stand_photo0")
	if item == Transform3D():
		item = _first_item("Stand_photo1")
	if item == Transform3D():
		return
	_put_rider(xf * Vector3(0.0, 0.0, 12.0))
	var to_rider := (_rider.position - item.origin) * Vector3(1, 0, 1)
	var dir := to_rider.normalized()
	var head := item.origin + Vector3.UP * 1.9
	_cam.global_position = head + dir * 3.2 + dir.cross(Vector3.UP) * 1.2 + Vector3.UP * 0.3
	_cam.look_at(head, Vector3.UP)
	var strip := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	for f in 9:
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		strip.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((f % 3) * 640, (f / 3) * 360))
	strip.save_png(_dir.path_join("fotografo.png"))
	print("captura fotografo")
