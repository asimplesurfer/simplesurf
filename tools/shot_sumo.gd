extends SceneTree
## Capturas del modo sumo: los dos mapas (de arriba, de costado y con la
## cámara del juego), la pelea, el que quedó afuera (su vista general), la
## muerte súbita, los resultados y la pantalla del menú.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_sumo.gd -- carpeta [qué]
## `qué`: mapas, pelea, afuera, subita, final, dos, menu (sin nada: todo;
## varios separados por comas).
## (Primero la configuración: si lo primero que se compila es la sesión, los
## scripts del juego, que se nombran en círculo, no cargan.)
var _config: RaceConfig
var _dir: String
var _m: Node
var _sumo: SumoMatch
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if root.get_node_or_null("AudioManager") == null:
		var audio: Node = load("res://autoload/audio_manager.gd").new()
		audio.name = "AudioManager"
		root.add_child(audio)
	var args := OS.get_cmdline_user_args()
	_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var only := (args[1] if args.size() > 1 else "").split(",", false)
	GameSettings.load_settings()
	seed(7)
	if only.is_empty() or only.has("mapas"):
		await _mapas()
	if only.is_empty() or only.has("pelea"):
		await _pelea()
	if only.is_empty() or only.has("afuera"):
		await _afuera()
	if only.is_empty() or only.has("subita"):
		await _subita()
	if only.is_empty() or only.has("final"):
		await _final()
	if only.is_empty() or only.has("dos"):
		await _dos()
	if only.is_empty() or only.has("menu"):
		await _menu()
	quit()


func _open(people: int, total: int, map: int) -> void:
	if _m:
		_m.queue_free()
		await process_frame
	GameSettings.player_count = people
	GameSettings.sumo_map = map
	GameSettings.bot_level = 1
	_m = load("res://sumo.tscn").instantiate()
	(_m.get_node("Session") as GameSession).config = RaceConfig.sumo(total)
	root.add_child(_m)
	await process_frame
	await process_frame
	_sumo = _m.get_node("Session") as SumoMatch


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(name + ".png"))
	print("captura ", name)


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame


## Cámara propia (sin la pantalla dividida).
func _look(from: Vector3, to: Vector3) -> void:
	(_m.get_node("Views") as CanvasItem).visible = false
	if _cam == null or not is_instance_valid(_cam):
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_cam.far = 2000.0
		root.add_child(_cam)
	_cam.current = true
	_cam.global_position = from
	_cam.look_at(to, Vector3.UP)
	for i in 3:
		await process_frame


## Vuelve a la cámara del juego (la pantalla dividida).
func _game_camera() -> void:
	(_m.get_node("Views") as CanvasItem).visible = true
	if _cam and is_instance_valid(_cam):
		_cam.current = false


## Los dos mapas en la salida: de arriba, en diagonal, a ras del agua y con la
## cámara del juego.
func _mapas() -> void:
	for map in SumoMaps.MAPS.size():
		var id := String(SumoMaps.MAPS[map].id)
		await _open(1, 6, map)
		await _wait(0.5)
		await _shot("%s_1_salida" % id)
		var r := _sumo.start_radius
		await _look(Vector3(0.0, r * 2.6, 0.1), Vector3.ZERO)
		await _shot("%s_2_arriba" % id)
		await _look(Vector3(r * 1.5, r * 0.8, r * 1.5), Vector3.ZERO)
		await _shot("%s_3_diagonal" % id)
		await _look(Vector3(r + 8.0, 2.2, 4.0), Vector3(0.0, 1.5, 0.0))
		await _shot("%s_4_costado" % id)
		await _look(Vector3(r * 0.55, 3.0, r * 0.55), Vector3(0.0, 2.0, 0.0))
		await _shot("%s_5_cerca" % id)
		var boat := _sumo.world.boats[0]
		await _look(boat.position * 0.82 + Vector3.UP * 3.0, boat.position + Vector3.UP * 1.0)
		await _shot("%s_6_bote" % id)
		_game_camera()


## La pelea con la cámara del juego (8 en el corral) y de arriba.
func _pelea() -> void:
	await _open(1, 8, 0)
	_sumo.skip_countdown()
	for k in 3:
		await _wait(2.0)
		await _shot("pelea_%d" % (k + 1))
	await _look(Vector3(0.0, _sumo.radius * 2.4, 0.1), Vector3.ZERO)
	await _shot("pelea_4_arriba")
	_game_camera()
	await _open(1, 4, 1)
	_sumo.skip_countdown()
	await _wait(3.0)
	await _shot("pelea_5_islote")
	await _wait(3.0)
	await _shot("pelea_6_islote")


## La persona queda afuera: el cartel y su vista general del corral.
func _afuera() -> void:
	await _open(1, 6, 0)
	_sumo.skip_countdown()
	await _wait(1.5)
	var p := _sumo.racers[0]
	var out := Vector3(p.position.x, 0.0, p.position.z).normalized()
	_sumo._on_hit(p, _sumo.racers[1], true)
	p.position = out * (_sumo.radius - 1.0)
	_sumo._eliminate(p, out, 7.0)
	await _wait(0.6)
	await _shot("afuera_1")
	await _wait(1.5)
	await _shot("afuera_2")
	await _wait(4.0)
	await _shot("afuera_3")


## El corral chico y la muerte súbita (la corchera roja), de arriba y jugando.
func _subita() -> void:
	await _open(1, 4, 0)
	_sumo.skip_countdown()
	await _wait(1.0)
	_sumo._fight_time = SumoMatch.SHRINK_START
	await _wait(0.3)
	await _shot("subita_1_se_achica")
	for r in _sumo.racers:
		r.controls_locked = true
	_sumo.radius = _sumo.min_radius()
	_sumo._min_time = SumoMatch.SUDDEN_DEATH_AFTER
	await _wait(0.3)
	await _shot("subita_2_cartel")
	await _look(Vector3(0.0, 26.0, 14.0), Vector3.ZERO)
	await _shot("subita_3_arriba")
	_sumo.radius = 4.0
	await _wait(0.2)
	await _look(Vector3(0.0, 12.0, 9.0), Vector3.ZERO)
	await _shot("subita_4_casi_cerrado")
	_game_camera()


## Fin de ronda y de partida.
func _final() -> void:
	await _open(1, 4, 0)
	_sumo.skip_countdown()
	await _wait(1.0)
	var p := _sumo.racers[0]
	_sumo.wins[p] = 2
	_sumo.wins[_sumo.racers[2]] = 1
	for i in range(1, 4):
		_sumo._eliminate(_sumo.racers[i], _sumo.racers[i].position.normalized(), 6.0)
	await _wait(1.0)
	await _shot("final_1_ronda")
	await _wait(SumoMatch.ROUND_END_TIME)
	await _shot("final_2_resultados")


## Dos personas: pantalla dividida.
func _dos() -> void:
	await _open(2, 6, 1)
	_sumo.skip_countdown()
	await _wait(3.0)
	await _shot("dos_1")
	var p := _sumo.racers[1]
	_sumo._eliminate(p, p.position.normalized(), 6.0)
	await _wait(2.0)
	await _shot("dos_2_uno_afuera")


## La pantalla del menú.
func _menu() -> void:
	if _m:
		_m.queue_free()
		_m = null
		await process_frame
	GameSettings.player_count = 1
	var menu: CharacterSelect = load("res://ui/menus/character_select.tscn").instantiate()
	menu.auto_start = false
	root.add_child(menu)
	await process_frame
	menu.go_setup(GameSettings.GameMode.RACE)
	await _wait(0.3)
	await _shot("menu_1_armar")
	menu.go_sumo()
	await _wait(0.3)
	await _shot("menu_2_sumo")
	menu.queue_free()
