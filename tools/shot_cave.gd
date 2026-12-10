extends SceneTree
## Capturas de las cuevas de un mapa (piezas rock_formation sobre la pista),
## para revisarlas a ojo: de lejos, llegando a la boca, recién adentro, en el
## medio mirando para adelante y para atrás, el techo y la salida. También
## dice cuánto pesa cada una (triángulos, mallas, luces) y cuánto tardó en
## armarse el mapa.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 960x540x24" godot --path . --rendering-driver opengl3 \
##     --resolution 960x540 --script res://tools/shot_cave.gd -- carpeta mapa [dia|atardecer|noche] [sol|tormenta] [corredor] [vistas...]
## - mapa: el nombre de un mapa del juego o un archivo .json.
## - vistas: "nombre:x,y,z:tx,ty,tz" (además de las automáticas).

var _cam: Camera3D
var _dir: String
var _rider: Rider
var _course: Course


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "user://cave"
	DirAccess.make_dir_recursive_absolute(_dir)
	var map_arg: String = args[1] if args.size() > 1 else "cave"
	var times := {"dia": GameSettings.TimeOfDay.DAY, "atardecer": GameSettings.TimeOfDay.SUNSET,
		"noche": GameSettings.TimeOfDay.NIGHT}
	var hour: int = GameSettings.TimeOfDay.DAY
	var weather: int = GameSettings.Weather.SUNNY
	var views: Array[String] = []
	for i in range(2, args.size()):
		var a := args[i]
		if times.has(a):
			hour = times[a]
		elif a == "tormenta":
			weather = GameSettings.Weather.STORM
		elif a.contains(":"):
			views.append(a)
	GameSettings.load_settings()
	GameSettings.time_of_day = hour
	GameSettings.weather = weather
	var config := RaceConfig.create(1, 0, 1)
	config.time_of_day = hour
	config.weather = weather
	if map_arg.ends_with(".json"):
		var errors := PackedStringArray()
		config.custom_map = TrackMap.load_file(map_arg, errors)
		if config.custom_map == null or not errors.is_empty():
			push_error("mapa con errores: %s" % "; ".join(errors))
			quit(1)
			return
	else:
		GameSettings.track_layout = TrackMap.index_of(map_arg)
		config.layout = GameSettings.track_layout
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	var t0 := Time.get_ticks_msec()
	root.add_child(m)
	for i in 4:
		await process_frame
	print("armado del mapa: %d ms" % (Time.get_ticks_msec() - t0))
	for i in 20:
		await process_frame
	(m.get_node("RaceManager") as RaceManager).skip_countdown()
	(m.get_node("Views") as CanvasItem).visible = false
	var water := m.get_node("Water") as Water
	(m.get_node("WaveManager") as WaveManager).enabled = false
	water.swells.clear()
	water.clear_swells()
	var course := m.get_node("Course") as Course
	_course = course
	for node in get_nodes_in_group("riders"):
		_rider = node as Rider
		break
	if _rider:
		_rider.process_mode = Node.PROCESS_MODE_DISABLED
		if not args.has("corredor"):
			_rider.visible = false
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = Horizon.VIEW_FAR
	root.add_child(_cam)
	_cam.current = true
	for i in 30:
		await process_frame

	var k := 0
	for piece in course.pieces:
		if not (piece is RockFormationPiece) or not (piece as RockFormationPiece).is_cave():
			continue
		var cave := piece as RockFormationPiece
		_measure(course, cave, k)
		# Para buscar qué es qué: SHOT_HIDE=Mass,Rock esconde esos nodos.
		for path in OS.get_environment("SHOT_HIDE").split(",", false):
			for n in course.get_parent().find_children(path, "", true, false):
				if n is Node3D:
					(n as Node3D).visible = false
		await _tour(course, cave, "cueva%d_" % k, args.has("corredor"))
		k += 1
	for v in views:
		var parts := v.split(":")
		if parts.size() < 3:
			continue
		await _shot(parts[0], _vec(parts[1]), _vec(parts[2]))
	quit()


## Cuánto pesa la cueva: triángulos, mallas (más o menos, llamadas de dibujo)
## y luces.
func _measure(course: Course, cave: RockFormationPiece, index: int) -> void:
	var node: Node = null
	var seen := 0
	for c in course.get_children():
		if String(c.name).begins_with("Cave"):
			if seen == index:
				node = c
			seen += 1
	if node == null:
		return
	var tris := 0
	var draws := 0
	var lights := 0
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mesh := (n as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				draws += 1
				tris += _surface_tris(mesh, s)
				print("  %s: %d" % [node.get_path_to(n), _surface_tris(mesh, s)])
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm.instance_count == 0:
				continue
			for s in mm.mesh.get_surface_count():
				draws += 1
				tris += _surface_tris(mm.mesh, s) * mm.instance_count
				print("  %s: %d x %d" % [node.get_path_to(n), _surface_tris(mm.mesh, s), mm.instance_count])
		elif n is Light3D:
			lights += 1
	print("cueva %d (%s): %d triángulos, %d mallas, %d luces, techo %.0f m" % [index, node.name, tris, draws, lights, cave.ceiling])


func _surface_tris(mesh: Mesh, s: int) -> int:
	var arrays := mesh.surface_get_arrays(s)
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0:
		return (idx as PackedInt32Array).size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


## El recorrido de la primera pasada de la pista por adentro de la cueva.
func _tour(course: Course, cave: RockFormationPiece, prefix: String, with_rider: bool) -> void:
	var track := course.track
	var n := 800
	var inside: Array[int] = []
	var first := -1
	# Empezar afuera, y quedarse con el primer tramo seguido que pasa por adentro.
	var start := 0
	for i in n:
		var p := track.position_at(-PI + TAU * i / n)
		if not cave.covers(p.x, p.z):
			start = i
			break
	for j in n:
		var i := (start + j) % n
		var p := track.position_at(-PI + TAU * i / n)
		if cave.covers(p.x, p.z):
			if first < 0:
				first = j
			inside.append(i)
		elif first >= 0:
			break
	if inside.size() < 4:
		return
	var at := func(i: int) -> Vector3: return track.position_at(-PI + TAU * posmod(i, n) / n)
	var dir_at := func(i: int) -> Vector3: return (at.call(i + 3) - at.call(i - 3)).normalized()
	var a: int = inside[0]
	var b: int = inside[inside.size() - 1]
	var mid: int = inside[inside.size() / 2]
	var per_m: float = n / track.length()
	var up := Vector3.UP
	var entry: Vector3 = at.call(a)
	var d0: Vector3 = dir_at.call(a)
	var side := Vector3(-d0.z, 0.0, d0.x)
	var i0 := a - int(110.0 * per_m)
	await _shot(prefix + "1_lejos", at.call(i0) + side * 6.0 + up * 9.0, entry + up * 9.0)
	var i1 := a - int(38.0 * per_m)
	await _rider_shot(prefix + "2_boca", at.call(i1), dir_at.call(i1), with_rider)
	var i2 := a + int(6.0 * per_m)
	await _rider_shot(prefix + "3_entrando", at.call(i2), dir_at.call(i2), with_rider)
	await _rider_shot(prefix + "4_medio", at.call(mid), dir_at.call(mid), with_rider)
	var pm: Vector3 = at.call(mid)
	var dm: Vector3 = dir_at.call(mid)
	await _shot(prefix + "5_atras", pm + up * 3.0, pm - dm * 30.0 + up * 3.5)
	await _shot(prefix + "6_techo", pm + up * 2.0, pm + dm * 9.0 + up * 12.0)
	var i3 := b - int(26.0 * per_m)
	await _rider_shot(prefix + "7_salida", at.call(i3), dir_at.call(i3), with_rider)
	var exit_p: Vector3 = at.call(b)
	var d1: Vector3 = dir_at.call(b)
	await _shot(prefix + "8_de_afuera", exit_p + d1 * 45.0 + up * 5.0, exit_p + up * 5.0)
	var i4 := a - int(22.0 * per_m)
	await _shot(prefix + "9_boca_de_costado", at.call(i4) + side * 30.0 + up * 7.0, entry + d0 * 4.0 + up * 8.0)
	var sm := Vector3(-dm.z, 0.0, dm.x)
	await _shot(prefix + "10_pared", pm + up * 3.0 - sm * 8.0, pm + sm * 30.0 + up * 4.0)
	var i5 := a + int(14.0 * per_m)
	await _shot(prefix + "11_mirando_afuera", at.call(i5) + up * 3.0, entry - d0 * 30.0 + up * 5.0)
	var i6 := a - int(90.0 * per_m)
	await _shot(prefix + "12_masa", at.call(i6) + up * 45.0 - side * 40.0, pm + up * 15.0)


## Como la cámara del juego: detrás del surfista, a unos 4 m de alto.
func _rider_shot(shot_name: String, p: Vector3, dir: Vector3, with_rider: bool) -> void:
	if _rider and with_rider:
		_rider.position = p + dir * 9.0
		_rider.heading = atan2(-dir.x, -dir.z)
	await _shot(shot_name, p - dir * 4.0 + Vector3.UP * 4.2, p + dir * 30.0 + Vector3.UP * 2.5)


func _vec(s: String) -> Vector3:
	var f := s.split_floats(",")
	return Vector3(f[0], f[1], f[2]) if f.size() >= 3 else Vector3.ZERO


## Como se ve con los ojos ya acostumbrados (ver CaveEyes): adentro de una
## cueva la cámara del juego sube la exposición a los pocos segundos.
func _shot(shot_name: String, from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	var dark := 0.0
	var eyes := _course.get_node_or_null("CaveEyes") as CaveEyes
	if eyes:
		for cave in eyes.caves:
			dark = maxf(dark, cave.darkness_at(from))
	_cam.environment = null
	if dark > 0.0:
		var base := _cam.get_world_3d().environment
		if base:
			var env := base.duplicate() as Environment
			env.tonemap_exposure = base.tonemap_exposure * CaveEyes.seen_brightness(1.0 - dark, 1.0 - dark)
			_cam.environment = env
	for i in 6:
		await process_frame
	# El anillo de islas lejanas de la cámara del juego (que ya no es la que
	# mira) queda donde estaba y se vería de cerca: solo el de esta cámara.
	for ring in root.find_children("HorizonRing*", "MeshInstance3D", true, false):
		var r := ring as MeshInstance3D
		r.visible = Vector2(r.global_position.x - from.x, r.global_position.z - from.z).length() < 1.0
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join(shot_name + ".png"))
	print("captura ", shot_name)
