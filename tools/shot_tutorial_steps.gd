extends Node
## Los pasos de tools/shot_tutorial.gd (se carga después de main.tscn: ver ahí).

var _out := ""
var _race: RaceManager
var _dir: TutorialDirector
## Quien aprende va por el medio de la pista (como si doblara).
var _follow := true


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://tutorial"
	DirAccess.make_dir_recursive_absolute(_out)
	GameSettings.load_settings()
	CharacterSelect.first_run = false
	TutorialDirector.auto_start = false
	var m: Node = load("res://main.tscn").instantiate()
	_race = m.get_node("RaceManager") as RaceManager
	_race.config = RaceConfig.tutorial()
	get_tree().root.add_child(m)
	_dir = _race.tutorial
	await _frames(100)
	await _save("1_saludo.png")
	_dir.begin()
	await _frames(60)
	await _save("2_cuenta.png")
	await _until(&"steer", 8.0)
	await _frames(150)
	await _save("3_doblar.png")
	await _until(&"rings", 40.0)
	await _frames(200)
	await _save("4_aros.png")
	await _until(&"tricks", 60.0)
	await _frames(60)
	# Un truco: en el aire, manteniendo el botón.
	var me := _race.humans()[0]
	me.launch(13.0)
	await _frames(8)
	_act(&"p1_a", true)
	await _frames(26)
	await _save("5_truco.png")
	_act(&"p1_a", false)
	await _until(&"drift", 80.0)
	await _frames(150)
	await _save("6_muneco.png")
	await _until(&"race_info", 80.0)
	await _frames(120)
	await _save("7_carrera_info.png")
	# El maestro de costado, hablando (la cámara va en la vista de quien juega).
	_follow = false
	var cam := Camera3D.new()
	_dir.hud.get_viewport().add_child(cam)
	var coach := _dir.coach
	_dir.dialogue.say_now(Cast.VIEJO_LOBO, "¡Mirá cómo se hace, pibe!")
	cam.current = true
	for i in 3:
		for f in 12 + i * 20:
			var side := coach.global_transform.basis.x.normalized()
			cam.global_position = coach.global_position + side * 4.5 + Vector3.UP * 1.4
			cam.look_at(coach.global_position + Vector3.UP * 1.1)
			RenderingServer.render_loop_enabled = f >= 8 + i * 20
			await get_tree().process_frame
		await _save("8_maestro_costado_%d.png" % i)
	cam.queue_free()
	print("LISTO ", _out)
	get_tree().quit()


func _physics_process(_delta: float) -> void:
	if not _follow or _race == null or _race.humans().is_empty():
		return
	var me := _race.humans()[0]
	if me.is_fallen():
		return
	var track := _race.course.track
	var at := track.locate(me.global_position)
	me.heading = track.heading_at(at.x + 4.0 / track.radius)


func _until(id: StringName, seconds: float) -> void:
	TutorialDirector.time_scale = 0.05
	RenderingServer.render_loop_enabled = false
	for i in int(seconds * 60.0):
		if _dir.lesson == id:
			break
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	TutorialDirector.time_scale = 1.0
	if _dir.lesson != id:
		print("no llegó a ", id, " (está en ", _dir.lesson, ")")


func _act(action: StringName, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


## Deja pasar `n` cuadros; sin dibujar salvo los últimos (con el dibujo por
## software cada cuadro tarda: así las capturas salen en minutos).
func _frames(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		if i == n - 6:
			RenderingServer.render_loop_enabled = true
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(_out.path_join(file))
	print("foto ", file, " (", Time.get_ticks_msec() / 1000, " s)")
