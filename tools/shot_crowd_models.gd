extends SceneTree
## Hoja con los modelos del público solos, sobre arena, para revisar las poses
## a ojo: de costado y de frente (los acostados en su toalla, los sentados en
## su silla, los parados, el fotógrafo y el bote).
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_crowd_models.gd -- salida.png

const ITEMS := [
	["towel", "lie0"], ["towel", "lie1"], ["towel", "sitground0"], ["chair", "sit0"], ["stand0"], ["stand5"],
	["photo0"],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://crowd_models.png"
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fd3f0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("f2d8a0")
	ground.material_override = mat
	world.add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spacing := 3.6
	var holders: Array[Node3D] = []
	for i in ITEMS.size():
		var holder := Node3D.new()
		holder.position = Vector3((i - (ITEMS.size() - 1) * 0.5) * spacing, 0.0, 0.0)
		world.add_child(holder)
		holders.append(holder)
		var custom := BeachCrowd.custom(rng)
		for model in ITEMS[i]:
			var items: Array[Transform3D] = [Transform3D.IDENTITY]
			var customs: Array[Color] = [custom]
			holder.add_child(BeachCrowd.multimesh(model, model, items, customs))
	var boat_items: Array[Transform3D] = [Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.0, -40.0))]
	var boat_c: Array[Color] = [BeachCrowd.custom(rng)]
	world.add_child(BeachCrowd.multimesh("boat", "boat", boat_items, boat_c))
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.current = true
	# Cada modelo de cerca: de frente (izquierda) y de costado (derecha; girado
	# un cuarto de vuelta). Al final, el bote.
	var rows := ITEMS.size() + 1
	var sheet := Image.create(1280, 360 * rows, false, Image.FORMAT_RGB8)
	for i in ITEMS.size():
		var h := holders[i]
		for side in 2:
			h.rotation.y = PI * 0.5 * side
			var tall: bool = (ITEMS[i] as Array).size() == 1
			cam.global_position = h.position + Vector3(0.0, 1.5 if tall else 1.0, 6.5 if tall else 5.0)
			cam.look_at(h.position + Vector3(0.0, 1.2 if tall else 0.55, 0.0), Vector3.UP)
			await _grab(sheet, Vector2i(side * 640, i * 360))
		h.rotation.y = 0.0
	cam.global_position = Vector3(6.0, 4.5, -32.0)
	cam.look_at(Vector3(0.0, 0.3, -40.0), Vector3.UP)
	await _grab(sheet, Vector2i(0, ITEMS.size() * 360))
	cam.global_position = Vector3(0.0, 1.2, -32.0)
	cam.look_at(Vector3(0.0, 0.4, -40.0), Vector3.UP)
	await _grab(sheet, Vector2i(640, ITEMS.size() * 360))
	sheet.save_png(out)
	print("Captura: ", out)
	quit()


func _grab(sheet: Image, at: Vector2i) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(640, 360)
	sheet.blit_rect(img, Rect2i(0, 0, 640, 360), at)
