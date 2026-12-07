extends "res://tests/test_base.gd"
## Los ochos: el Ocho simétrico y el Ocho asimétrico, hecho para que haya más
## choques en el cruce (los que van para un lado contra los que vienen del otro).
##
## Dos corredores se chocan en el cruce si uno va adelante del otro justo lo
## que hay de una pasada por el cruce a la otra (por cualquiera de los dos
## bucles). En el Ocho es media vuelta, unos 265 m (14 s), y casi nunca quedan
## así de separados: en partidas de 8 corredores, de cada 100 pares, unos 17
## van a menos de 1 s y solo 1 a 13-14 s. El asimétrico es más chico (con más
## vueltas, la carrera es igual de larga) y tiene un bucle chico y uno grande:
## alcanza con ir a unos 120 m (6 s) o 190 m (10 s), y se pasa por el cruce
## más seguido. Las cuentas con registros de carreras: tools/choques_en_el_cruce.py.

const EIGHTS := ["ocho", "ocho_asimetrico"]
## Hasta cuántos metros del cruce tiene que haber un control antes y después
## de cada pasada (así nadie corta camino doblando en el cruce).
const GATE_REACH := 45.0


func run() -> void:
	_test_in_game()
	_test_crossing_shape()
	_test_gates_around_crossing()
	await _test_bots_finish()


func _map(id: String) -> TrackMap:
	return TrackMap.all()[TrackMap.index_of(id)]


func _test_in_game() -> void:
	print("Los ochos:")
	for id in EIGHTS:
		var i := TrackMap.index_of(id)
		_check(i >= 0, "%s está en el juego" % id)
		if i >= 0:
			_check(GameSettings.max_bots_for(i) == TrackMap.MAX_BOTS, "%s admite %d bots" % [id, TrackMap.MAX_BOTS])
	if TrackMap.index_of("ocho") >= 0 and TrackMap.index_of("ocho_asimetrico") >= 0:
		_check(_map("ocho_asimetrico").order == _map("ocho").order + 1, "en el menú, el asimétrico va después del Ocho")


## Dónde se cruza la pista consigo misma: [pasada 1, pasada 2] como parte de
## la vuelta (0..1, desde la meta) y el ángulo del cruce (grados). Vacío si no
## se cruza.
static func crossing(track: PathTrack) -> Array:
	var pts := track.points
	var n := pts.size()
	var acc := PackedFloat32Array([0.0])
	for i in n:
		acc.append(acc[i] + pts[i].distance_to(pts[(i + 1) % n]))
	var total: float = acc[n]
	for i in n:
		for j in range(i + 2, n):
			if (j + 1) % n == i:
				continue
			var a := pts[i]
			var b := pts[(i + 1) % n]
			var c := pts[j]
			var d := pts[(j + 1) % n]
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
			if hit == null:
				continue
			var p: Vector2 = hit
			var first: float = (acc[i] + a.distance_to(p)) / total
			var second: float = (acc[j] + c.distance_to(p)) / total
			var angle: float = absf(rad_to_deg((b - a).angle_to(d - c)))
			return [first, second, angle]
	return []


## La curva más cerrada de la pista: el radio (m) del círculo que pasa por
## tres puntos a 6 m entre sí.
static func tightest_radius(track: PathTrack) -> float:
	var pts := track.points
	var n := pts.size()
	var best := INF
	for i in n:
		var a := pts[(i - 3 + n) % n]
		var b := pts[i]
		var c := pts[(i + 3) % n]
		var cross := absf((b - a).cross(c - a))
		if cross < 0.001:
			continue
		best = minf(best, a.distance_to(b) * b.distance_to(c) * a.distance_to(c) / (2.0 * cross))
	return best


func _test_crossing_shape() -> void:
	print("Entre las dos pasadas por el cruce:")
	var ocho := _map("ocho")
	var asim := _map("ocho_asimetrico")
	var t_ocho := ocho.make_track() as PathTrack
	var t_asim := asim.make_track() as PathTrack
	var x_ocho := crossing(t_ocho)
	var x_asim := crossing(t_asim)
	_check(x_ocho.size() == 3 and x_asim.size() == 3, "los dos se cruzan en el medio")
	if x_ocho.size() < 3 or x_asim.size() < 3:
		return
	var len_ocho := t_ocho.length()
	var len_asim := t_asim.length()
	var loop_ocho: float = float(x_ocho[1]) - float(x_ocho[0])
	var loop_asim: float = float(x_asim[1]) - float(x_asim[0])
	var small := minf(loop_asim, 1.0 - loop_asim) * len_asim
	var big := maxf(loop_asim, 1.0 - loop_asim) * len_asim
	var half := 0.5 * len_ocho
	_check(absf(loop_ocho - 0.5) < 0.03, "Ocho: media vuelta entre pasadas (%.2f de la vuelta, %.0f m)" % [loop_ocho, loop_ocho * len_ocho])
	# Lo que hace que se choquen más: las dos distancias entre pasadas, mucho
	# más cortas que la media vuelta del Ocho.
	_check(small < 0.55 * half and big < 0.8 * half,
		"asimétrico: de una pasada a la otra hay %.0f m por el bucle chico y %.0f m por el grande (en el Ocho, %.0f m)" % [small, big, half])
	_check(small / len_asim > 0.3 and small / len_asim < 0.45, "asimétrico: el bucle chico es un 30-45 %% de la vuelta (%.2f)" % (small / len_asim))
	_check(len_asim / len_ocho > 0.5 and len_asim / len_ocho < 0.65,
		"asimétrico: la vuelta es más chica que la del Ocho (%.0f m contra %.0f m)" % [len_asim, len_ocho])
	var race_ratio := asim.laps * len_asim / (ocho.laps * len_ocho)
	_check(absf(race_ratio - 1.0) < 0.1,
		"asimétrico: con %d vueltas la carrera es tan larga como la del Ocho (%.0f m contra %.0f m)"
		% [asim.laps, asim.laps * len_asim, ocho.laps * len_ocho])
	_check(asim.half_width == ocho.half_width, "asimétrico: la pista es igual de ancha")
	_check(float(x_asim[2]) > 70.0 and float(x_asim[2]) < 110.0, "asimétrico: se cruzan casi en ángulo recto (%.0f°)" % x_asim[2])
	var r_ocho := tightest_radius(t_ocho)
	var r_asim := tightest_radius(t_asim)
	_check(r_asim > 0.85 * r_ocho, "asimétrico: las curvas no son más cerradas que las del Ocho (radio %.1f m contra %.1f m)" % [r_asim, r_ocho])


## Un control antes y otro después de cada pasada por el cruce, cerca: así
## no se puede cortar camino doblando ahí (ver CheckpointPiece).
func _test_gates_around_crossing() -> void:
	print("Controles alrededor del cruce:")
	for id in EIGHTS:
		var m := _map(id)
		var track := m.make_track() as PathTrack
		var x := crossing(track)
		if x.size() < 3:
			_check(false, "%s se cruza" % id)
			continue
		var gates: Array = []
		for d in m.pieces:
			if d.type == "checkpoint":
				gates.append(MapPiece.create(d))
		CheckpointPiece.place_all(gates, track, m.half_width)
		var reach := GATE_REACH / track.length()
		var missing: Array[String] = []
		for pass_at in [x[0], x[1]]:
			for side in [-1.0, 1.0]:
				var found := false
				for g in gates:
					var at: float = (g as CheckpointPiece).track_angle() / TAU
					var ahead: float = wrapf(at - float(pass_at), -0.5, 0.5) * side
					if ahead > 0.0 and ahead < reach:
						found = true
				if not found:
					missing.append("%s de la pasada %.2f" % ["después" if side > 0.0 else "antes", pass_at])
		_check(missing.is_empty(), "%s: controles antes y después de las dos pasadas %s" % [id, str(missing)])


## Bots en el asimétrico: dan la vuelta entera sin saltearse controles (el
## bucle chico es redondo y cerrado).
func _test_bots_finish() -> void:
	print("Bots en el Ocho asimétrico:")
	GameSettings.jump_style = GameSettings.JumpStyle.WAVES
	var config := RaceConfig.new()
	config.laps = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for level in [1, 4]:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.display_name = "Bot %d" % level
		slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(level)
		config.slots.append(slot)
	var m: Node = load("res://main.tscn").instantiate()
	(m.get_node("Course") as Course).map = _map("ocho_asimetrico")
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
	while race.state != RaceManager.State.FINISHED and frames < 90 * FPS:
		await process_frame
		frames += 1
	var done := 0
	for r in race.racers:
		done += 1 if race.finished(r) else 0
	_check(done == race.racers.size(), "los bots terminan la vuelta (%d de %d, en %.0f s)" % [done, race.racers.size(), frames / float(FPS)])
	_check(missed.is_empty(), "sin saltearse ningún control (%s)" % str(missed))
	m.queue_free()
	await process_frame
