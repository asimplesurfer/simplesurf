extends SceneTree
## Saca del juego las fotos que usan los menús y las guarda en assets/menu/:
## cada mapa visto desde el aire (maps/<id>.jpg), los mapas del sumo y de los
## trucos (sumo/<id>.jpg, tricks/<id>.jpg), el mar abierto (maps/_mar.jpg), el
## clima y la hora (ambience/...) y una de cada modo (modes/...).
##
## Hay que volver a correrla cuando cambia un mapa o se agrega uno (un mapa
## sin foto muestra el dibujo de su recorrido: ver MenuPhotos).
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x800 --fixed-fps 60 --script res://tools/shot_menu_photos.gd -- [qué] [carpeta]
## `qué`: mapas, sumo, trucos, mar, ambiente, modos (sin nada: todo; varios
## separados por comas; "mapas:tropical" saca solo ese mapa). `carpeta`: dónde
## guardarlas (por defecto, assets/menu del proyecto).
## Después: godot --headless --path . --import (las fotos nuevas, con
## compress/mode=1 y mipmaps/generate=true en su .import, como las demás).

## Tamaño de las fotos (16:10).
const PHOTO := Vector2i(800, 500)
const SMALL := Vector2i(480, 300)
## Cuadros que se dejan pasar para que el mundo se acomode.
const SETTLE := 40

var _dir := "res://assets/menu"
var _scene: Node3D
var _cam: Camera3D
var _focus: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var what := args[0] if args.size() > 0 else ""
	if args.size() > 1:
		_dir = args[1]
	var only := what.split(",", false)
	GameSettings.load_settings()
	CharacterSelect.someone_played = true
	for part in ["maps", "sumo", "tricks", "ambience", "modes"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir + "/" + part))
	var some_maps: Array[String] = []
	for o in only:
		if o.begins_with("mapas:"):
			some_maps.append(o.trim_prefix("mapas:"))
	if only.is_empty() or only.has("mapas") or not some_maps.is_empty():
		for i in TrackMap.count():
			if some_maps.is_empty() or TrackMap.for_layout(i).id in some_maps:
				await _map_photo(i)
	if only.is_empty() or only.has("sumo"):
		for i in SumoMaps.MAPS.size():
			await _sumo_photo(i)
	if only.is_empty() or only.has("trucos"):
		for i in TrickMaps.MAPS.size():
			await _trick_photo(i)
	if only.is_empty() or only.has("mar"):
		await _sea_photo()
	if only.is_empty() or only.has("ambiente"):
		await _ambience_photos()
	if only.is_empty() or only.has("modos"):
		await _mode_photos()
	quit()


# ---------------------------------------------------------------- mapas

## Un mapa de carrera desde el aire: todo el recorrido, de día y sin bruma.
func _map_photo(index: int) -> void:
	var map := TrackMap.for_layout(index)
	var config := RaceConfig.menu_backdrop()
	config.layout = index
	await _open("res://main.tscn", "RaceManager", config, ["Views", "Results"])
	var pts: PackedVector2Array = map.track_shape().points
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	lo -= Vector2.ONE * (map.half_width + 14.0)
	hi += Vector2.ONE * (map.half_width + 14.0)
	_aerial((lo + hi) * 0.5, (hi - lo) * 0.5)
	await _settle()
	await _save("maps/%s.jpg" % map.id, PHOTO)
	await _close()


## Un corral del sumo desde el aire, con los surfistas adentro.
func _sumo_photo(index: int) -> void:
	var saved := GameSettings.sumo_map
	GameSettings.sumo_map = index
	var config := RaceConfig.sumo(6)
	GameSettings.sumo_map = saved
	for slot in config.slots:
		(slot as RacerSlot).kind = RacerSlot.Kind.BOT
	config.backdrop = true
	await _open("res://sumo.tscn", "Session", config, ["Views", "Results"])
	_aerial(Vector2.ZERO, Vector2(34.0, 30.0), 0.9)
	await _settle(150)
	await _save("sumo/%s.jpg" % SumoMaps.MAPS[index].id, PHOTO)
	await _close()


## Un mapa de trucos desde el aire.
func _trick_photo(index: int) -> void:
	var saved := GameSettings.trick_map
	GameSettings.trick_map = index
	var config := RaceConfig.tricks()
	GameSettings.trick_map = saved
	config.backdrop = true
	await _open("res://tricks.tscn", "Session", config, ["Views", "Results"])
	var radius := float(TrickMaps.MAPS[index].get("radius", 95.0))
	_aerial(Vector2.ZERO, Vector2(radius, radius) * 0.62, 0.62)
	await _settle(90)
	await _save("tricks/%s.jpg" % TrickMaps.MAPS[index].id, PHOTO)
	await _close()


## El mar abierto del modo libre (con sus circuitos de práctica).
func _sea_photo() -> void:
	var config := RaceConfig.sandbox()
	config.slots.clear()
	config.backdrop = true
	await _open("res://sandbox.tscn", "Session", config, ["Views"])
	_cam.fov = 46.0
	_look(Vector3(-46.0, 30.0, 40.0), Vector3(4.0, 0.0, -150.0))
	await _settle(90)
	await _save("maps/_mar.jpg", PHOTO)
	await _close()


# ---------------------------------------------------------------- ambiente

## El mismo lugar (el mar abierto, con el cielo bien a la vista) con cada
## clima y cada hora.
func _ambience_photos() -> void:
	var shots := [
		["sunny", GameSettings.Weather.SUNNY, GameSettings.TimeOfDay.DAY],
		["storm", GameSettings.Weather.STORM, GameSettings.TimeOfDay.DAY],
		["sunset", GameSettings.Weather.SUNNY, GameSettings.TimeOfDay.SUNSET],
		["night", GameSettings.Weather.SUNNY, GameSettings.TimeOfDay.NIGHT],
	]
	for shot in shots:
		var config := RaceConfig.sandbox()
		config.slots.clear()
		config.backdrop = true
		config.weather = shot[1]
		config.time_of_day = shot[2]
		await _open("res://sandbox.tscn", "Session", config, ["Views"], false)
		_cam.fov = 50.0
		_focus.position = Vector3(-40.0, 0.0, 20.0)
		_look(Vector3(-46.0, 9.0, 40.0), Vector3(4.0, 12.0, -150.0))
		await _settle(160)
		await _save("ambience/%s.jpg" % shot[0], SMALL)
		await _close()


# ---------------------------------------------------------------- modos

## Una foto de cada modo. Los bots no hacen siempre lo mismo: conviene sacar
## varias y quedarse con la mejor.
func _mode_photos() -> void:
	# Carrera: el grupo recién largado, de atrás y un poco arriba.
	var config := RaceConfig.menu_backdrop()
	await _open("res://main.tscn", "RaceManager", config, ["Views", "Results"], false)
	var race := _scene.get_node("RaceManager") as RaceManager
	await _settle(330)
	await _snap(race.racers, 11.0, 4.2, 0.5, "modes/race.jpg")
	await _close()

	# Contrarreloj: uno solo, de costado, en el Anillo.
	config = RaceConfig.menu_backdrop()
	config.layout = TrackMap.find("classic")
	config.slots.resize(1)
	await _open("res://main.tscn", "RaceManager", config, ["Views", "Results"], false)
	race = _scene.get_node("RaceManager") as RaceManager
	await _settle(150)
	await _snap(race.racers, 7.0, 2.2, -1.2, "modes/time_trial.jpg")
	await _close()

	# Trucos: un surfista en el aire, en la mitad de un truco (un bot de
	# carrera: en el modo trucos no hay bots).
	config = RaceConfig.menu_backdrop()
	config.slots.resize(1)
	await _open("res://main.tscn", "RaceManager", config, ["Views", "Results"], false)
	race = _scene.get_node("RaceManager") as RaceManager
	await _settle(200)
	race.racers[0].preview_trick(2)
	await _settle(45)
	await _snap(race.racers, 5.5, 0.4, -0.8, "modes/tricks.jpg")
	Engine.time_scale = 1.0
	await _close()

	# Sumo: el corral desde arriba, recién empezada la ronda.
	config = RaceConfig.sumo(6)
	for slot in config.slots:
		(slot as RacerSlot).kind = RacerSlot.Kind.BOT
	config.backdrop = true
	await _open("res://sumo.tscn", "Session", config, ["Views", "Results"])
	_cam.fov = 40.0
	_look(Vector3(15.0, 17.0, 27.0), Vector3(0.0, 0.5, 2.0))
	await _settle(300)
	await _save("modes/sumo.jpg", SMALL)
	await _close()

	# Libre: el mar abierto del menú principal, con su surfista.
	_scene = null
	var back := MenuBackdrop.new()
	back.subject_side = 0.0
	back.set_surfer(GameSettings.character_for(0))
	root.add_child(back)
	back.show_kind(MenuBackdrop.Kind.SEA, true)
	for i in 80:
		await process_frame
	await _save("modes/free.jpg", SMALL)
	back.queue_free()
	await process_frame


# ---------------------------------------------------------------- piezas

## Abre una escena del juego con esa configuración, sin lo que no hace falta
## (las vistas de los jugadores, los resultados) y con una cámara propia.
## `clear`: sin bruma (para las fotos desde lejos).
func _open(path: String, session_name: String, config: RaceConfig, extras: Array, clear: bool = true) -> void:
	_scene = (load(path) as PackedScene).instantiate()
	for extra: String in extras:
		var node := _scene.get_node_or_null(extra)
		if node:
			_scene.remove_child(node)
			node.free()
	(_scene.get_node(session_name) as GameSession).config = config
	if clear:
		var world_env := _scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if world_env and world_env.environment:
			var env := world_env.environment.duplicate() as Environment
			env.fog_enabled = false
			world_env.environment = env
	_focus = Node3D.new()
	_scene.add_child(_focus)
	_cam = Camera3D.new()
	_cam.fov = 36.0
	_cam.far = 4000.0
	_cam.cull_mask = Water.camera_cull_mask(0)
	_scene.add_child(_cam)
	root.add_child(_scene)
	_cam.current = true
	var water := _scene.get_node_or_null("Water") as Water
	if water:
		water.add_follower(_focus, 0)
		if clear:
			# El agua tiene su propia bruma a lo lejos: desde el aire, afuera.
			var mat := water.shader_material()
			mat.set_shader_parameter("far_sea_range", Vector2(9000.0, 9500.0))
			mat.set_shader_parameter("haze_range", Vector2(9000.0, 9500.0))
	await process_frame
	await process_frame


func _close() -> void:
	if _scene:
		_scene.queue_free()
		_scene = null
	await process_frame
	await process_frame


## La cámara mira desde el sur y desde arriba un rectángulo del mapa (centro y
## mitad de cada lado, en metros): se aleja hasta que entra entero. `fill`:
## cuánto de la foto ocupa; `elevation`: qué tan de arriba (grados).
func _aerial(center: Vector2, half: Vector2, fill: float = 0.92, elevation: float = 44.0) -> void:
	var target := Vector3(center.x, 0.0, center.y)
	_focus.position = target
	# Sin olas grandes: desde el aire son manchas grises que tapan el mapa.
	var waves := _scene.get_node_or_null("WaveManager") as WaveManager
	if waves:
		waves.enabled = false
	var water := _scene.get_node_or_null("Water") as Water
	if water:
		water.clear_swells()
	# Ni las islas del horizonte: desde arriba son siluetas grises acostadas.
	var horizon := _scene.get_node_or_null("Horizon") as Node3D
	if horizon:
		horizon.visible = false
	var e := deg_to_rad(elevation)
	var away := Vector3(0.0, sin(e), cos(e))
	var forward := -away
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	var tan_v := tan(deg_to_rad(_cam.fov) * 0.5)
	var tan_h := tan_v * float(PHOTO.x) / float(PHOTO.y)
	var corners: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			corners.append(target + Vector3(half.x * sx, 0.0, half.y * sz))
	var dist := 20.0
	while dist < 3000.0:
		var eye := target + away * dist
		var worst := 0.0
		for c in corners:
			var v := c - eye
			var depth := maxf(v.dot(forward), 0.01)
			worst = maxf(worst, maxf(absf(v.dot(right)) / (depth * tan_h), absf(v.dot(up)) / (depth * tan_v)))
		if worst <= fill:
			break
		dist *= 1.03
	_look(target + away * dist, target)


## La cámara sigue al grupo: a `back` m detrás, `up` m arriba y girada
## `around` radianes alrededor de ellos.
func _chase(riders: Array, back: float, up: float, around: float) -> void:
	var center := Vector3.ZERO
	var heading := 0.0
	for r: Rider in riders:
		center += r.global_position
		heading = r.heading
	center /= maxi(riders.size(), 1)
	_focus.position = center
	var forward := Vector3(-sin(heading), 0.0, -cos(heading))
	var from := (-forward).rotated(Vector3.UP, around)
	_cam.fov = 50.0
	_look(center + from * back + Vector3.UP * up, center + Vector3.UP * 1.3)


## Apunta la cámara al grupo (ver _chase), congela la partida y saca la foto.
func _snap(riders: Array, back: float, up: float, around: float, file: String) -> void:
	_chase(riders, back, up, around)
	await _settle(2)
	paused = true
	_chase(riders, back, up, around)
	await _save(file, SMALL)
	paused = false


func _look(eye: Vector3, target: Vector3) -> void:
	_cam.look_at_from_position(eye, target, Vector3.UP)


func _settle(frames: int = SETTLE) -> void:
	var horizon := _scene.get_node_or_null("Horizon")
	for i in frames:
		await process_frame
		# El horizonte acorta lo que ve la cámara (para el juego); acá no.
		_cam.far = 4000.0
	if horizon:
		horizon.set_process(false)
	_cam.far = 4000.0
	await process_frame


## Guarda lo que se ve, recortado a 16:10 y achicado a `size`.
func _save(file: String, size: Vector2i) -> void:
	# Los carteles de los puntos de control son para el que corre.
	if _scene:
		for label in _scene.find_children("*", "Label3D", true, false):
			(label as Label3D).visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var want := float(size.x) / float(size.y)
	var w := img.get_width()
	var h := img.get_height()
	var crop_w := mini(w, roundi(h * want))
	var crop_h := mini(h, roundi(w / want))
	img = img.get_region(Rect2i((w - crop_w) / 2, (h - crop_h) / 2, crop_w, crop_h))
	img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	var path := ProjectSettings.globalize_path(_dir + "/" + file)
	img.save_jpg(path, 0.9)
	print("Foto: ", path)
