extends SceneTree
## Capturas de los puntos de control (CheckpointPiece) en un ocho de prueba
## (como el "Ocho" del editor), desde la cámara del jugador: al largar (la
## guía, el control 1, a lo lejos), llegando al control 1, pasado el 1 (la
## guía pasa al 2, abajo) y una de costado. Con "anim", además, una tira de
## cuadros del control 1 (para ver el pulso de la luz). Con "color=rrggbb",
## la luz de ese color (para probar colores). Con "paso", en cambio, una tira
## de cuadros pasando el control 1 (la luz se desvanece y crece la del 2); con
## "paso costado", vista de costado.
##
## Uso (con pantalla, o con xvfb-run):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://tools/shot_checkpoints.gd -- carpeta [dia|atardecer|noche] [anim] [color=rrggbb]
## (Para "paso", con --fixed-fps 60: si no, la animación corre con el reloj y
## sin placa de video cada cuadro tarda mucho.)

const EIGHT := {
	"id": "shot_eight", "name": "ocho", "order": 97, "laps": 3, "half_width": 15, "smoothing": 20,
	"start": {"x": 14.248, "z": -170.253, "angle": 0.2, "back": 40, "front": 37},
	"path": [[90.001, -75.367], [-70.924, 47.549], [22.353, 129.287], [110.719, 56.769], [-67.713, -86.605]],
	"ring_count": 0, "rock_count": 0,
	"pieces": [
		{"type": "checkpoint", "x": 90.001, "z": -75.367},
		{"type": "checkpoint", "x": 22.353, "z": 129.287},
	],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if args.size() > 0 else "user://checkpoints"
	DirAccess.make_dir_recursive_absolute(dir)
	var hour := GameSettings.TimeOfDay.DAY
	if args.has("atardecer"):
		hour = GameSettings.TimeOfDay.SUNSET
	elif args.has("noche"):
		hour = GameSettings.TimeOfDay.NIGHT
	GameSettings.load_settings()
	GameSettings.time_of_day = hour
	GameSettings.weather = GameSettings.Weather.SUNNY
	var config := RaceConfig.create(1, 0, 1)
	config.time_of_day = hour
	config.weather = GameSettings.Weather.SUNNY
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("RaceManager") as RaceManager).config = config
	(m.get_node("Course") as Course).map = TrackMap.from_dict(EIGHT.duplicate(true))
	root.add_child(m)
	for i in 20:
		await process_frame
	var race := m.get_node("RaceManager") as RaceManager
	race.skip_countdown()
	(m.get_node("WaveManager") as WaveManager).enabled = false
	var water := m.get_node("Water") as Water
	water.swells.clear()
	water.clear_swells()
	var course := m.get_node("Course") as Course
	course.hazards_enabled = false
	var rider := race.humans()[0]
	var track := course.track as PathTrack
	var gates := CheckpointPiece.ordered(course)
	for a in args:
		if a.begins_with("color="):
			for g in gates:
				g.set_color(Color.html(a.substr(6)))
	var first := _sample_near(track, gates[0])
	var second := _sample_near(track, gates[1])

	if args.has("paso"):
		await _ride_to(rider, water, track, first - 8)
		if args.has("costado"):
			var side := Camera3D.new()
			side.fov = 60.0
			side.far = 900.0
			side.cull_mask = Water.camera_cull_mask(0)
			(m.get_node("Views") as SplitScreen).views[0].add_child(side)
			var at := gates[0]._root.position
			side.look_at_from_position(at + Vector3(38.0, 9.0, 14.0), at + Vector3(0.0, 10.0, 0.0))
			side.current = true
		var i := first - 8
		# Con --fixed-fps 60: una foto cada 4 cuadros (2 de avance y 2 de la foto),
		# 1/15 s.
		for k in 14:
			for f in 2:
				i += 1
				var p := track.points[posmod(i, track.points.size())]
				rider.position = Vector3(p.x, water.height_at(p.x, p.y), p.y)
				rider.heading = track.heading_at(float(i) / track.points.size() * TAU)
				rider.speed = 12.0
				await process_frame
			await _shot(dir, "paso_%02d" % k, false)
		print("captura: paso")
		quit()
		return
	# Al largar: la guía (control 1) a lo lejos.
	await _ride_to(rider, water, track, 4)
	await _shot(dir, "1_largada")
	# Llegando al control 1.
	await _ride_to(rider, water, track, first - 14)
	await _shot(dir, "2_llegando")
	if args.has("anim"):
		for k in 6:
			for f in 5:
				await process_frame
			await _shot(dir, "anim_%d" % k, false)
	# Pasado el control 1: la guía pasa al 2 (abajo, después del cruce).
	await _ride_to(rider, water, track, first + 30)
	await _shot(dir, "3_pasado")
	await _ride_to(rider, water, track, second - 40)
	await _shot(dir, "4_hacia_el_2")
	# De costado, con la cámara del jugador 1 (ve su guía).
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	cam.cull_mask = Water.camera_cull_mask(0)
	var view := (m.get_node("Views") as SplitScreen).views[0]
	view.add_child(cam)
	var c := gates[1]._root.position
	cam.look_at_from_position(c + Vector3(45.0, 12.0, -20.0), c + Vector3(0.0, 8.0, 0.0))
	cam.current = true
	await _shot(dir, "5_costado")
	quit()


## La muestra de la pista más cercana al control.
func _sample_near(track: PathTrack, gate: CheckpointPiece) -> int:
	var best := 0
	for i in track.points.size():
		if track.points[i].distance_to(gate._center) < track.points[best].distance_to(gate._center):
			best = i
	return best


## Lleva al surfista por la pista (una muestra por cuadro) hasta la muestra
## `to`, mirando hacia adelante, y deja que la cámara se acomode.
func _ride_to(rider: Rider, water: Water, track: PathTrack, to: int) -> void:
	var from := posmod(int(track.locate(rider.position).x / TAU * track.length() / 2.0), track.points.size())
	var steps := posmod(to - from, track.points.size())
	for k in steps + 1:
		var i := posmod(from + k, track.points.size())
		var p := track.points[i]
		rider.position = Vector3(p.x, water.height_at(p.x, p.y), p.y)
		rider.heading = track.heading_at(float(i) / track.points.size() * TAU)
		rider.speed = 12.0
		await process_frame
	for k in 40:
		rider.speed = 0.0
		await process_frame


func _shot(dir: String, name: String, log: bool = true) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))
	if log:
		print("captura: ", dir.path_join(name + ".png"))
