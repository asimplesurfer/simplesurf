extends "res://tests/test_base.gd"
## Puntos de control (CheckpointPiece): van numerados (el orden del mapa) y
## solo cuenta el que te toca. En un ocho, cortar por el cruce no cuenta la
## vuelta; la vuelta completa, pasando por todos, sí. Se pasan por cualquier
## parte del ancho de la pista y solo se ve la luz del próximo (la guía), con
## los metros que faltan. Los bots van hacia su próximo control.

## Un ocho (como el "Ocho" del editor): la pista se cruza en el medio. Sin
## controles, el lazo de arriba solo (la mitad) contaba como una vuelta.
const EIGHT := {
	"id": "test_eight", "name": "ocho", "order": 97, "laps": 2, "half_width": 15, "smoothing": 20,
	"start": {"x": 14.248, "z": -170.253, "angle": 0.2, "back": 40, "front": 37},
	"path": [[90.001, -75.367], [-70.924, 47.549], [22.353, 129.287], [110.719, 56.769], [-67.713, -86.605]],
	"ring_count": 0, "rock_count": 0, "pieces": [],
}
## Arriba a la derecha (antes del cruce) y abajo (el lazo que se cortaba).
const GATES := [[90.001, -75.367], [22.353, 129.287]]
## Los del Ocho del editor, en orden: arriba a la derecha, el cruce (bajando),
## los tres del lazo de abajo, el cruce (subiendo), arriba a la izquierda y
## antes de la meta.
const EIGHT_GATES := [[91.812, -106.04], [19.012, -20.545], [-73.228, 52.693], [21.85, 129.882],
	[106.548, 65.512], [16.207, -19.693], [-74.766, -107.674], [8.937, -169.977]]

## Un ocho chico, con curvas muy cerradas a los costados (como el Ocho del
## juego): del lado de adentro de esas curvas, la pista de un tramo se junta
## con la del otro.
const TIGHT := {
	"id": "test_tight", "name": "ocho cerrado", "order": 95, "laps": 2, "half_width": 15, "smoothing": 20,
	"start": {"x": -1.516, "z": -65.54, "angle": 0, "back": 17.037, "front": 17.037},
	"path": [[41.076, -46.329], [-1.516, 0.049], [-44.106, 46.427], [-1.516, 65.638], [41.076, 46.427],
		[-1.516, 0.049], [-44.106, -46.329]],
	"ring_count": 0, "rock_count": 0, "pieces": [],
}
const TIGHT_GATES := [[38.423, -42.137], [-16.565, 14.395], [-40.058, 38.679], [-1.516, 65.209],
	[37.028, 38.679], [-18.879, -17.035], [-41.452, -42.137], [-6.031, -65.54]]

## Pista de ida y vuelta (la meta y un solo punto): un solo carril derecho
## que se recorre de ida y de vuelta. La meta mira hacia +z; el punto queda
## atrás, así que se va 60 m (hasta la punta de la recta), se vuelve hasta
## z = -250 y se vuelve a la meta. Un control cerca de cada punta.
const SHUTTLE := {
	"id": "test_shuttle", "name": "ida y vuelta", "order": 94, "laps": 1, "half_width": 10, "smoothing": 20,
	"start": {"x": 0, "z": 0, "angle": -90, "back": 40, "front": 60},
	"path": [[0, -250]],
	"ring_count": 0, "rock_count": 0,
	"pieces": [{"type": "checkpoint", "x": 0, "z": 50}, {"type": "checkpoint", "x": 0, "z": -230}],
}

var _missed: Array[int] = []
var _passed: Array[int] = []


func run() -> void:
	_test_rules()
	await _test_figure_eight()
	await _test_bots_figure_eight()
	await _test_no_arch_at_crossing()
	await _test_tight_corner_cut()
	await _test_no_skipping()
	await _test_crossing_aim()
	await _test_shuttle()
	await _test_bots_shuttle()


func _map(with_gates: bool, gates: Array = GATES, base: Dictionary = EIGHT) -> TrackMap:
	var d: Dictionary = base.duplicate(true)
	if with_gates:
		for g in gates:
			(d.pieces as Array).append({"type": "checkpoint", "x": g[0], "z": g[1]})
	var errors := PackedStringArray()
	var m := TrackMap.from_dict(d, errors)
	_check(errors.is_empty(), "el ocho se lee sin errores %s" % str(errors))
	return m


## Dónde se puede poner un control (lo mismo que revisa el validador).
func _test_rules() -> void:
	print("Puntos de control: dónde van")
	var track := _map(false).make_track() as PathTrack
	var ok := MapPiece.create({"type": "checkpoint", "x": GATES[1][0], "z": GATES[1][1]})
	_check(ok.check(track, 15.0) == "", "sobre la pista está bien")
	# En el cruce también: el orden dice cuál de las dos pasadas es.
	var pieces: Array = []
	for g in EIGHT_GATES:
		pieces.append({"type": "checkpoint", "x": g[0], "z": g[1]})
	_check(CheckpointPiece.check_order(pieces, track, 15.0) == "", "los del Ocho van en orden (dos en el cruce)")
	var gates: Array = []
	for d in pieces:
		gates.append(MapPiece.create(d))
	CheckpointPiece.place_all(gates, track, 15.0)
	var down: float = gates[1].track_angle() / TAU
	var up: float = gates[5].track_angle() / TAU
	_check(down > 0.2 and down < 0.3 and up > 0.7 and up < 0.8,
		"en el cruce, el 2 es la pasada de bajada y el 6 la de subida (%.2f y %.2f de la vuelta)" % [down, up])
	# Fuera de orden (el 3 antes que el 2): error.
	var swapped := pieces.duplicate(true)
	var t: Variant = swapped[2]
	swapped[2] = swapped[3]
	swapped[3] = t
	var msg := CheckpointPiece.check_order(swapped, track, 15.0)
	_check(msg.contains("orden"), "fuera de orden, no (%s)" % msg)
	var outside := MapPiece.create({"type": "checkpoint", "x": 400.0, "z": 400.0})
	_check(outside.check(track, 15.0).contains("fuera"), "fuera de la pista, no")
	# En un tramo con caminos alternativos, no (el que va por el otro no lo pasa).
	var forked := TrackMap.from_dict({
		"id": "test_fork", "name": "prueba", "order": 96, "laps": 1, "half_width": 16,
		"start": {"x": 0, "z": 0, "angle": 0},
		"path": [[250, -20], [320, -150], [250, -300], [0, -330], [-180, -250], [-200, -80]],
		"branches": [{"from": 1, "to": 3, "path": [[440, -300], [220, -460]]}],
	}).make_track() as PathTrack
	var b := forked.branches[0]
	var mid := forked.position_at(((b.s_from + b.s_to) * 0.5) / forked.length() * TAU)
	var on_main := MapPiece.create({"type": "checkpoint", "x": mid.x, "z": mid.z})
	var on_branch_p := forked.branch_position(b, b.length * 0.5)
	var on_branch := MapPiece.create({"type": "checkpoint", "x": on_branch_p.x, "z": on_branch_p.z})
	_check(on_main.check(forked, 16.0).contains("alternativos") and on_branch.check(forked, 16.0) != "",
		"en un tramo con caminos alternativos, no")


## Los índices de las muestras de la pista donde está el cruce (ida y vuelta).
func _crossing_samples(track: PathTrack) -> Vector2i:
	var pts := track.points
	var n := pts.size()
	for i in n:
		for j in range(i + 20, n - 20):
			if Geometry2D.segment_intersects_segment(pts[i], pts[(i + 1) % n], pts[j], pts[(j + 1) % n]) != null:
				return Vector2i(i, j)
	return Vector2i(-1, -1)


func _start(m: TrackMap) -> void:
	_main = load("res://main.tscn").instantiate()
	(_main.get_node("Course") as Course).map = m
	root.add_child(_main)
	await process_frame
	await process_frame
	_race = _main.get_node("RaceManager") as RaceManager
	_course = _main.get_node("Course") as Course
	_water = _main.get_node("Water") as Water
	_rider = _race.humans()[0]
	# Las vueltas de este mapa (la partida trae las del mapa del menú).
	_race.config.laps = m.laps
	_course.hazards_enabled = false
	_race.skip_countdown()
	_missed.clear()
	_passed.clear()
	_race.checkpoint_missed.connect(func(r: Rider, number: int) -> void:
		if r == _rider:
			_missed.append(number))
	_race.checkpoint_passed.connect(func(r: Rider, number: int, _count: int) -> void:
		if r == _rider:
			_passed.append(number))
	await process_frame


## Lleva al surfista por estas muestras de la pista, una por cuadro (corrido
## `lateral` metros: los controles se pasan por cualquier parte del ancho).
func _ride(samples: Array, lateral: float = 0.0) -> void:
	var track := _course.track as PathTrack
	for i in samples:
		var k := posmod(int(i), track.points.size())
		var p := track.points[k]
		var q := track.points[(k + 1) % track.points.size()]
		var side := (q - p).normalized().orthogonal() * lateral
		_teleport(Vector3(p.x + side.x, 0.0, p.y + side.y))
		await process_frame


func _test_figure_eight() -> void:
	print("Puntos de control en un ocho:")
	var hud: Hud = null
	# Sin controles: el atajo por el cruce cuenta como vuelta (el problema).
	await _start(_map(false))
	var track := _course.track as PathTrack
	var n := track.points.size()
	var cross := _crossing_samples(track)
	var shortcut := range(0, cross.x + 1) + range(cross.y + 1, n) + range(0, 12)
	await _ride(shortcut)
	_check(_race.lap_of(_rider) == 2, "sin controles, el lazo de arriba solo cuenta como vuelta (el problema; vuelta %d)" % _race.lap_of(_rider))
	_main.queue_free()
	await process_frame

	# Con controles: el mismo atajo no cuenta y avisa cuál falta.
	await _start(_map(true))
	var gates := CheckpointPiece.ordered(_course)
	_check(gates.size() == 2 and gates[0].spot() == Vector2(GATES[0][0], GATES[0][1]),
		"los controles van en el orden de la carrera (desde la meta)")
	_check(gates[0].is_guide(0) and not gates[1].is_guide(0),
		"al largar se ve solo la luz del primero (la del otro no)")
	var next := _race.upcoming_checkpoints(_rider)
	_check(next.size() == 2 and next[0] == gates[0] and next[1] == gates[1],
		"el minimapa marca el próximo y el que le sigue")
	var far := gates[0].meters_text(0)
	await _ride(range(0, 30))
	var near := gates[0].meters_text(0)
	_check(far.ends_with(" m") and near.ends_with(" m") and int(near.to_int()) < int(far.to_int()),
		"con los metros que faltan, que bajan al acercarse (%s, %s)" % [far, near])
	var shown := 0
	for node in _course.find_children("*", "Label3D", true, false):
		if node.visible and (node as Label3D).text.is_valid_int():
			shown += 1
	_check(shown == 0, "sin números de orden en los controles")
	for h in _main.find_children("*", "Hud", true, false):
		if (h as Hud).rider == _rider:
			hud = h
	await _ride(range(30, cross.x + 1), 9.0)
	_check(_passed == [1], "el primero se pasa por un costado de la pista, sin tocar la luz")
	_check(gates[1].is_guide(0) and not gates[0].is_guide(0), "pasado, la luz pasa al próximo")
	next = _race.upcoming_checkpoints(_rider)
	_check(next.size() == 2 and next[0] == gates[1] and next[1] == gates[0],
		"y en el minimapa, el próximo es el otro y después el de la vuelta siguiente")
	var at_gate := gates[1].track_angle()
	await _ride(range(cross.y + 1, n) + range(0, 12))
	_check(_race.lap_of(_rider) == 1, "con controles, cortar por el cruce no cuenta la vuelta (vuelta %d)" % _race.lap_of(_rider))
	_check(_race.progress_of(_rider) <= at_gate + 0.0001, "ni adelanta más allá del control que le falta")
	_check(_missed == [2], "al llegar a la meta avisa que falta uno (%s)" % str(_missed))
	_check(hud != null and hud._center_label.text == "¡Te falta un control!", "y se ve en el HUD")
	_check(gates[1].is_guide(0), "y la luz sigue marcando el que falta")
	# La vuelta completa (ya había pasado el 1): pasa el 2 y la meta la cuenta.
	await _ride(range(12, n) + range(0, 12), -9.0)
	_check(_passed == [1, 2], "en el lazo de abajo pasa el control 2 (%s)" % str(_passed))
	_check(_race.lap_of(_rider) == 2, "y la meta cuenta la vuelta (vuelta %d)" % _race.lap_of(_rider))
	_check(gates[0].is_guide(0) and not gates[1].is_guide(0), "en la vuelta nueva, la luz vuelve al primero")
	# Otra vuelta completa, por el medio: termina la carrera.
	await _ride(range(12, n) + range(0, 12))
	_check(_race.finished(_rider), "con todas las vueltas completas, llega a la meta")
	_check(_race.upcoming_checkpoints(_rider).is_empty(), "al llegar, el minimapa no marca ninguno")
	_check(not gates[0].is_guide(0) and not gates[1].is_guide(0), "al llegar, no queda ninguna guía prendida")
	_main.queue_free()
	await process_frame

	# El avance (de él sale la posición) nunca cae al pasar el cruce: antes, en
	# el cruce, el lugar más cercano a veces era la otra pasada y el avance caía
	# media vuelta (la posición saltaba).
	await _start(_map(true, EIGHT_GATES))
	var last := _race.progress_of(_rider)
	var worst := 0.0
	for k in n + 12:
		await _ride([k])
		var now := _race.progress_of(_rider)
		worst = minf(worst, now - last)
		last = now
	_check(worst > -0.001 and _race.lap_of(_rider) == 2,
		"yendo por el camino, el avance nunca cae al pasar el cruce (caída mayor: %.3f vueltas)" % (worst / TAU))
	_main.queue_free()
	await process_frame

	# Con los del Ocho (dos en el cruce): solo cuenta el que te toca. Cortando
	# por el cruce pasa el 1 y el 2 (el cruce, bajando), sube por el otro tramo
	# y pasa por el 7 y la meta: el 7 no le toca (le toca el 3) y no cuenta.
	await _start(_map(true, EIGHT_GATES))
	await _ride(shortcut)
	_check(_passed == [1, 2], "en el atajo solo cuentan el 1 y el 2; el 7 no le tocaba (%s)" % str(_passed))
	_check(_missed == [3] and _race.lap_of(_rider) == 1, "y la meta no cuenta la vuelta: le falta el 3 (%s)" % str(_missed))
	# La vuelta entera: pasa del 3 al 8 en orden, el 6 en el cruce subiendo.
	await _ride(range(12, n) + range(0, 12))
	_check(_passed == [1, 2, 3, 4, 5, 6, 7, 8] and _race.lap_of(_rider) == 2,
		"la vuelta entera pasa por todos en orden y cuenta (%s)" % str(_passed))
	_main.queue_free()
	await process_frame


## Bots en el ocho: siguen el tramo por el que vienen (en el cruce no se
## cambian al otro), así pasan por todos los controles y terminan. Antes
## doblaban en el cruce y daban vueltas sin terminar.
func _test_bots_figure_eight() -> void:
	print("Bots en un ocho con puntos de control:")
	var d: Dictionary = EIGHT.duplicate(true)
	d.laps = 1
	for g in EIGHT_GATES:
		(d.pieces as Array).append({"type": "checkpoint", "x": g[0], "z": g[1]})
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for level in [1, 4]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = TrackMap.from_dict(d)
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	race.catchup_enabled = false
	root.add_child(m)
	await process_frame
	await process_frame
	var missed: Array[int] = []
	race.checkpoint_missed.connect(func(_r: Rider, number: int) -> void: missed.append(number))
	race.skip_countdown()
	var frames := 0
	while race.state != RaceManager.State.FINISHED and frames < 150 * FPS:
		await process_frame
		frames += 1
	var done := 0
	for r in race.racers:
		done += 1 if race.finished(r) else 0
	_check(done == race.racers.size(), "los bots terminan la carrera (%d de %d, en %.0f s)" % [done, race.racers.size(), frames / float(FPS)])
	_check(missed.is_empty(), "sin saltearse ningún control (%s)" % str(missed))
	m.queue_free()
	await process_frame


## Donde la pista pasa dos veces (el cruce del ocho) no va un arco (se choca):
## taparía la otra pasada. Ahí va un diseño que no se choca (delfines).
func _test_no_arch_at_crossing() -> void:
	print("Aros en el cruce:")
	var d: Dictionary = EIGHT.duplicate(true)
	d.ring_count = 15
	var course := Course.new()
	course.map = TrackMap.from_dict(d)
	course.time_of_day = GameSettings.TimeOfDay.DAY
	root.add_child(course)
	await process_frame
	var near_cross := 0
	var blocking := 0
	for r in course.rings:
		var passes := course.track.angles_near(r.position, course.half_width + r.solid_half_width())
		if course.track.angles_near(r.position, course.half_width + 8.0).size() > 1:
			near_cross += 1
		if r.solid_half_width() > 0.0 and passes.size() > 1:
			blocking += 1
	_check(near_cross > 0 and blocking == 0,
		"cerca del cruce hay aros (%d) pero ningún arco que tape la otra pasada (%d)" % [near_cross, blocking])
	course.queue_free()
	await process_frame


## Cortar una curva muy cerrada por adentro, bien pegado al borde: ahí la pista
## sigue más allá de la punta de la línea de antes (el ancho de la pista y 3 m
## más), así que se pasaba la altura del control sin que contara, y como ya
## estaba pasado no se volvía a cruzar: quedaba trabado. Ahora cuenta el avance
## por el tramo (ver RaceManager._gated_progress).
func _test_tight_corner_cut() -> void:
	print("Cortar una curva cerrada por adentro:")
	await _start(_map(true, TIGHT_GATES, TIGHT))
	var track := _course.track as PathTrack
	var n := track.points.size()
	var g: CheckpointPiece = CheckpointPiece.ordered(_course)[0]
	var hw := _course.half_width
	var limit := hw - Course.EDGE_MARGIN
	var length := track.length()
	var ga := g.track_angle()
	# Un corte recto de la curva del control 1, de antes a después del control,
	# que va todo por la pista y que la línea de antes (el ancho de la pista y
	# 3 m más) no contaba: la cruza más allá de la punta, del lado de adentro.
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var found := false
	for s1 in range(8, 40, 4):
		for s2 in range(8, 40, 4):
			for l1 in range(-14, 15, 2):
				for l2 in range(-14, 15, 2):
					if found:
						break
					var pa := track.position_at(ga - s1 / length * TAU, l1)
					var pb := track.position_at(ga + s2 / length * TAU, l2)
					var qa := Vector2(pa.x, pa.z)
					var qb := Vector2(pb.x, pb.z)
					# Cruza hacia adelante la altura del control (la recta de la línea,
					# sin punta), pero no dentro de la línea de antes...
					var c := g.gate_center()
					var dir := g.gate_direction()
					if (qa - c).dot(dir) >= 0.0 or (qb - c).dot(dir) < 0.0:
						continue
					if CheckpointPiece.gate_crossed(c, dir, hw + 3.0, qa, qb):
						continue
					# ... y termina después del control (por la pista).
					if wrapf(track.locate_between(pb, ga, ga, 60.0).x - ga, -PI, PI) <= 0.0:
						continue
					var inside := true
					for i in 41:
						var q := qa.lerp(qb, i / 40.0)
						if absf(track.locate_route(Vector3(q.x, 0.0, q.y)).y) > limit:
							inside = false
							break
					if inside:
						a = qa
						b = qb
						found = true
	_check(found, "en la curva cerrada hay cortes por la pista que la línea de antes no contaba")
	# Por el medio hasta antes de la curva, el corte, y después por la pista.
	var at := int(g.track_angle() / TAU * n)
	await _ride(range(0, at - 12))
	var steps := int(a.distance_to(b) / 0.5) + 1
	for i in steps + 1:
		var q := a.lerp(b, float(i) / steps)
		_teleport(Vector3(q.x, 0.0, q.y))
		await process_frame
	var after := int(track.locate_between(Vector3(b.x, 0.0, b.y), ga, ga, 60.0).x / TAU * n)
	await _ride(range(posmod(after, n) + 1, n) + range(0, 12))
	_check(_passed == [1, 2, 3, 4, 5, 6, 7, 8] and _race.lap_of(_rider) == 2,
		"cortando por adentro el control cuenta y la vuelta también (%s, vuelta %d)" % [str(_passed), _race.lap_of(_rider)])
	_check(_missed.is_empty(), "y no avisa que falte ninguno (%s)" % str(_missed))
	_main.queue_free()
	await process_frame


## En el cruce del ocho, las boyas, los choques y el cartel de contramano van
## por el tramo que le toca (RaceManager.aim_for), no por el camino más cercano:
## ese a veces era la otra pasada, y lo ponían mirando por la otra diagonal (y
## salía el cartel de contramano yendo bien). Nunca apunta en línea recta al
## control: a lo largo de la pista.
func _test_crossing_aim() -> void:
	print("Boyas y choques en el cruce del ocho:")
	await _start(_map(true, EIGHT_GATES))
	var track := _course.track as PathTrack
	var n := track.points.size()
	var cross := _crossing_samples(track)
	var hw := _course.half_width
	# Bajando hacia el cruce, después del control 1: le toca el 2.
	await _ride(range(0, cross.x - 25))
	_check(_race.next_checkpoint(_rider) == 2, "antes del cruce le toca el control 2 (%d)" % _race.next_checkpoint(_rider))
	# Lugares del cruce (sobre su pasada) donde el camino más cercano es la otra.
	var spots: Array[Vector3] = []
	var dirs: Array[Vector2] = []
	for i in range(cross.x - 8, cross.x + 9):
		for lat in range(-12, 13, 3):
			var p := track.points[i] + _dir_at(track, i).orthogonal() * lat
			var q := Vector3(p.x, 0.0, p.y)
			var t := track.tangent_on(0, track.locate_route(q).x)
			if Vector2(t.x, t.z).normalized().dot(_dir_at(track, i)) < 0.5:
				spots.append(q)
				dirs.append(_dir_at(track, i))
	_check(spots.size() > 3, "en el cruce hay lugares donde lo más cercano es la otra pasada (%d)" % spots.size())
	var bad_aim := 0
	var bad_crash := 0
	for k in spots.size():
		var go := _course.aim_dir(_course.aim_for(_rider, spots[k]))
		if go.dot(dirs[k]) < 0.9:
			bad_aim += 1
		_teleport(spots[k])
		_rider.heading = atan2(-dirs[k].x, -dirs[k].y)
		_course._crash(_rider, _rider.position)
		var f := _rider.forward()
		if Vector2(f.x, f.z).dot(dirs[k]) < 0.9:
			bad_crash += 1
	_check(bad_aim == 0, "ahí, hacia donde tiene que ir es por su pasada (mal en %d de %d)" % [bad_aim, spots.size()])
	_check(bad_crash == 0, "y al chocar queda mirando por su pasada, hacia adelante (mal en %d de %d)" % [bad_crash, spots.size()])
	_main.queue_free()
	await process_frame

	# El cartel de contramano: yendo bien por el cruce, en un lugar donde lo
	# más cercano es la otra pasada, no sale.
	await _start(_map(true, EIGHT_GATES))
	await _ride(range(0, cross.x - 25))
	var spot := spots[spots.size() / 2]
	var dir := dirs[spots.size() / 2]
	var wrong := false
	for frame in 90:
		_teleport(spot)
		_rider.heading = atan2(-dir.x, -dir.y)
		_rider.speed = 12.0
		await process_frame
		wrong = wrong or _race.is_wrong_way(_rider)
	# (Ahí está el control 2: al llegar a su zona cuenta y le toca el 3.)
	_check(not wrong and _race.next_checkpoint(_rider) in [2, 3],
		"yendo bien por el cruce no sale el cartel de contramano")
	# Y yendo al revés por su pasada, sí.
	for frame in 90:
		_teleport(spot)
		_rider.heading = atan2(dir.x, dir.y)
		_rider.speed = 12.0
		await process_frame
	_check(_race.is_wrong_way(_rider), "yendo al revés por su pasada, sí sale")
	_main.queue_free()
	await process_frame

	# En otra parte de la pista (lejos de su tramo): a lo largo de esa parte,
	# no en línea recta al control.
	await _start(_map(true, EIGHT_GATES))
	await _ride(range(0, cross.x - 25))
	var other := track.points[(cross.y + 30) % n]
	var aim := _course.aim_for(_rider, Vector3(other.x, 0.0, other.y))
	var go := _course.aim_dir(aim)
	var along := _dir_at(track, (cross.y + 30) % n)
	_check(absf(go.dot(along)) > 0.95 and absf(aim.w) == 1.0,
		"en otra parte de la pista lo endereza a lo largo de esa parte (%.2f)" % go.dot(along))
	_main.queue_free()
	await process_frame


## Hacia dónde va la pista en la muestra `i` (en el plano).
func _dir_at(track: PathTrack, i: int) -> Vector2:
	var n := track.points.size()
	return (track.points[(i + 1) % n] - track.points[posmod(i, n)]).normalized()


## Hay que pasar por cada control, sin saltearse ninguno: ir al siguiente del
## siguiente no cuenta nada (antes contaba los dos). Lo que importa es llegar
## a la zona del que toca, entrando por donde sea (también por atrás).
func _test_no_skipping() -> void:
	print("Sin saltearse controles:")
	await _start(_map(true, EIGHT_GATES))
	# Se lo lleva por fuera de la pista (por el medio del lazo): sin corcheras.
	_course.bounds_enabled = false
	var track := _course.track as PathTrack
	var n := track.points.size()
	var gates := CheckpointPiece.ordered(_course)
	var at := func(g: int) -> int:
		return int(gates[g].track_angle() / TAU * n)
	# Por la pista hasta pasar el 3 (le toca el 4).
	await _ride(range(0, at.call(2) + 6))
	_check(_passed == [1, 2, 3] and _race.next_checkpoint(_rider) == 4,
		"por la pista pasa del 1 al 3 (%s)" % str(_passed))
	# Directo al 5 (por el medio del lazo, sin pasar por el 4): no cuenta nada.
	var g5 := gates[4].spot()
	var before := _race.progress_of(_rider)
	await _ride_straight(Vector2(track.points[at.call(2) + 6]), g5)
	await _ride(range(at.call(4) - 3, at.call(4) + 4))
	_check(_passed == [1, 2, 3] and _race.next_checkpoint(_rider) == 4,
		"yendo al siguiente del siguiente (el 5) no cuenta ninguno (%s, le toca el %d)" % [str(_passed), _race.next_checkpoint(_rider)])
	_check(_race.progress_of(_rider) <= gates[3].track_angle() + 0.0001 and _race.progress_of(_rider) >= before - 0.0001,
		"ni adelanta más allá del 4")
	_check(gates[3].is_guide(0), "y la luz sigue marcando el 4")
	# Al 4 llegando por atrás (desde más allá, yendo al revés): cuenta.
	var behind := range(at.call(3) + 10, at.call(3) - 1, -1)
	await _ride_straight(g5, Vector2(track.points[behind[0]]))
	await _ride(behind)
	_check(_passed == [1, 2, 3, 4], "al 4 llegando por atrás también cuenta (lo que importa es llegar; %s)" % str(_passed))
	# Y de ahí, por la pista, el resto de la vuelta.
	await _ride(range(at.call(3), n) + range(0, 12))
	_check(_passed == [1, 2, 3, 4, 5, 6, 7, 8] and _race.lap_of(_rider) == 2,
		"después sigue en orden y la vuelta cuenta (%s, vuelta %d)" % [str(_passed), _race.lap_of(_rider)])
	_main.queue_free()
	await process_frame


## Lleva al surfista en línea recta de `a` a `b`, de a 0.5 m por cuadro.
func _ride_straight(a: Vector2, b: Vector2) -> void:
	var steps := int(a.distance_to(b) / 0.5) + 1
	for i in steps + 1:
		var q := a.lerp(b, float(i) / steps)
		_teleport(Vector3(q.x, 0.0, q.y))
		await process_frame


## Ida y vuelta: el carril va derecho de punta a punta (una a la altura del
## punto, la otra en la punta de la recta), las corcheras son un óvalo
## alrededor (a medio ancho de pista del carril, también en las puntas), en las
## puntas no se puede seguir de largo, y entre la ida y la vuelta (que van por
## la misma agua) cuenta la que va para donde mira cada uno.
func _test_shuttle() -> void:
	print("Pista de ida y vuelta:")
	var m := TrackMap.from_dict(SHUTTLE.duplicate(true))
	var track := m.make_track() as PathTrack
	_check(track.is_shuttle(), "con la meta y un solo punto es de ida y vuelta")
	var tips := track.shuttle_tips
	_check(tips[0].distance_to(Vector2(0, 60)) < 0.01 and tips[1].distance_to(Vector2(0, -250)) < 0.01,
		"las puntas: la de la recta (z = 60) y la del punto (z = -250): %s" % str(tips))
	_check(absf(track.length() - 620.0) < 1.0, "la vuelta es ir y volver (%.0f m)" % track.length())
	var off := 0.0
	for p in track.points:
		off = maxf(off, absf(p.x))
	_check(off < 0.01, "derecho, sin curvas (se aparta %.2f m)" % off)
	var outline := CourseMarkers.shuttle_outline(tips[0], tips[1], 10.0, 2.2)
	var worst := 0.0
	var top := -INF
	var bottom := INF
	for q in outline:
		var p := Vector2(q.x, q.z)
		var near := Vector2(0.0, clampf(p.y, -250.0, 60.0))
		worst = maxf(worst, absf(p.distance_to(near) - 10.0))
		top = maxf(top, p.y)
		bottom = minf(bottom, p.y)
	_check(worst < 0.01 and top > 69.9 and bottom < -259.9,
		"las corcheras: un óvalo a 10 m del carril, que rodea las puntas (de z = %.1f a %.1f)" % [bottom, top])
	# La ida y la vuelta pasan por el mismo lugar: cuenta la que va para su lado.
	var from := 50.0 / track.length() * TAU
	var to := (60.0 + 60.0 + 230.0) / track.length() * TAU
	var going := track.locate_between(Vector3(2, 0, 55), from, to, 20.0, Vector2(0, 1))
	var coming := track.locate_between(Vector3(2, 0, 55), from, to, 20.0, Vector2(0, -1))
	var s_going := wrapf(going.x, 0.0, TAU) / TAU * track.length()
	var s_coming := wrapf(coming.x, 0.0, TAU) / TAU * track.length()
	_check(absf(s_going - 55.0) < 1.0 and absf(s_coming - 65.0) < 1.0,
		"en el mismo lugar, yendo cuenta la ida y volviendo la vuelta (%.0f y %.0f m)" % [s_going, s_coming])
	_check(going.y * coming.y < 0.0, "y el costado es el de cada uno (%.1f y %.1f)" % [going.y, coming.y])
	# En las puntas no se sigue de largo: queda adentro del medio círculo.
	await _start(m)
	var inside := true
	var report := []
	for spot in [Vector3(3, 0, -268), Vector3(0, 0, 80), Vector3(9, 0, 66)]:
		_teleport(spot)
		_rider.heading = PI if spot.z > 0.0 else 0.0
		_rider.speed = 15.0
		for i in 3:
			await get_tree().physics_frame
		var p := Vector2(_rider.position.x, _rider.position.z)
		var d := p.distance_to(Vector2(0.0, clampf(p.y, -250.0, 60.0)))
		report.append("%.1f" % d)
		inside = inside and d <= 10.0
	_check(inside, "en las puntas, la corchera no deja seguir de largo (queda a %s m del carril)" % ", ".join(report))
	_main.queue_free()
	await process_frame


## Bots en una pista de ida y vuelta: dan la vuelta en cada punta y terminan.
## Con la ida y la vuelta en la misma agua, el que ya había dado la vuelta se
## ubicaba en la ida, creía que iba al revés y volvía a girar: quedaba dando
## vueltas en la punta.
func _test_bots_shuttle() -> void:
	print("Bots en una pista de ida y vuelta:")
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for level in [1, 2, 4]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = TrackMap.from_dict(SHUTTLE.duplicate(true))
	var race := m.get_node("RaceManager") as RaceManager
	race.config = config
	race.catchup_enabled = false
	root.add_child(m)
	await process_frame
	await process_frame
	var missed: Array[int] = []
	race.checkpoint_missed.connect(func(_r: Rider, number: int) -> void: missed.append(number))
	race.skip_countdown()
	var frames := 0
	while race.state != RaceManager.State.FINISHED and frames < 120 * FPS:
		await process_frame
		frames += 1
	var done := 0
	for r in race.racers:
		done += 1 if race.finished(r) else 0
	_check(done == race.racers.size(), "los bots terminan la carrera (%d de %d, en %.0f s)" % [done, race.racers.size(), frames / float(FPS)])
	_check(missed.is_empty(), "sin saltearse ningún control (%s)" % str(missed))
	m.queue_free()
	await process_frame
