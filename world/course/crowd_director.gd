class_name CrowdDirector
extends Node3D
## El público de la carrera, como conjunto: los puntos de fiesta (tribuna de
## la largada, carpas de las islas, barcos), cómo reacciona la gente y cómo
## suena.
##
## - Le pasa al shader del público dónde están los surfistas: la gente está
##   tranquila, mira al más cercano y se entusiasma (salta) cuando alguien
##   pasa cerca (y más si hace un truco). Ver crowd_motion.gdshaderinc.
## - Murmullo de público que sube al acercarse a un punto de fiesta, y festejo
##   cuando alguien pasa cerca o hace un truco frente a ellos.
## - Arma la tribuna junto a la largada (una palapa sobre pilotes, con
##   fotógrafos que sacan fotos con flash; las olas grandes se apagan antes de
##   llegar) y unos botes de remos anclados con gente afuera de la pista (donde
##   hay lugar: sin islas, rocas ni piezas).
## - En los mapas de hielo todo sale en su versión polar (ver PolarCrowd): la
##   gente abrigada, la tribuna con el techo nevado (sobre la orilla de un
##   glaciar si entra, si no en el agua) y los botes pintados de expedición,
##   a veces con un pingüino a bordo.

## Cerca de esto (m) de un punto de fiesta se escucha el murmullo.
const HEAR_FROM := 110.0
## Pasar a menos de esto (m) de un punto de fiesta lo hace festejar.
const CHEER_NEAR := 28.0
## Cada punto festeja como mucho una vez cada tanto (s).
const CHEER_COOLDOWN := 5.0
## Barcos con gente por mapa.
const BOATS := 3
## Cuántos surfistas mira la gente como mucho (ver crowd_motion.gdshaderinc).
const MAX_RIDERS := 8
## Franja (m) en la que se apagan las olas grandes antes de la tribuna: corta,
## así la pista de al lado no pierde sus olas.
const STAND_CALM := 6.0

var course: Course
## Todo el público enloquecido, esté donde esté el surfista (0 nada, 1
## alentando, 2 con todo). Lo pone el modo trucos con los combos grandes y los
## trucazos (ver TrickWorld); en las carreras queda en 0.
var fever: float = 0.0
## Puntos de fiesta: posición (xz) y cuánto pesan (la tribuna, más).
var _spots: Array[Vector3] = []
var _cooldown: PackedFloat32Array = PackedFloat32Array()
var _murmur: AudioStreamPlayer
var _connected: Dictionary = {}
var _boats: Array[Node3D] = []
var _water: Water
## Dónde quedó la tribuna (+Z mira a la pista) y si hay (puede no haber lugar).
var stand_xf := Transform3D.IDENTITY
var has_stand: bool = false


## El de esta pista (lo crea si no está).
static func of(c: Course) -> CrowdDirector:
	var d := c.get_node_or_null("CrowdDirector") as CrowdDirector
	if d == null:
		d = CrowdDirector.new()
		d.name = "CrowdDirector"
		d.course = c
		c.add_child(d)
	return d


## Un punto de fiesta (para el sonido y el festejo). `weight`: qué tan fuerte
## suena (1 una carpa, 1.6 la tribuna).
func add_spot(p: Vector3, weight: float = 1.0) -> void:
	_spots.append(Vector3(p.x, weight, p.z))
	_cooldown.append(0.0)


func spot_count() -> int:
	return _spots.size()


func _ready() -> void:
	_water = GameSession.find_in_scene(self, "water") as Water
	_murmur = AudioStreamPlayer.new()
	_murmur.stream = SfxLoop.make("res://assets/audio/sfx/crowd_loop.wav")
	_murmur.bus = "SFX"
	_murmur.volume_db = -60.0
	add_child(_murmur)


func _process(delta: float) -> void:
	var riders: Array[Rider] = []
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r and is_instance_valid(r) and not r.is_queued_for_deletion():
			riders.append(r)
	_update_shader(riders)
	_update_sound(riders, delta)
	_bob_boats()


## Dónde están los surfistas y cuántas ganas despiertan (1 pasando, 2 con un
## truco en el aire).
func _update_shader(riders: Array[Rider]) -> void:
	var list := PackedVector4Array()
	list.resize(MAX_RIDERS)
	var n := mini(riders.size(), MAX_RIDERS)
	for i in n:
		var r := riders[i]
		var hype := 2.0 if (not r.grounded and r.live_spins > 0) else 1.0
		list[i] = Vector4(r.position.x, r.position.y, r.position.z, hype)
	var mats := BeachCrowd.materials()
	mats.append_array(PolarCrowd.materials())
	for mat in mats:
		mat.set_shader_parameter("riders", list)
		mat.set_shader_parameter("rider_count", n)
		mat.set_shader_parameter("fever", fever)


func _update_sound(riders: Array[Rider], delta: float) -> void:
	for i in _cooldown.size():
		_cooldown[i] = maxf(_cooldown[i] - delta, 0.0)
	if _spots.is_empty():
		return
	# Quien escucha: las personas (en la demo, los bots).
	var listeners: Array[Rider] = []
	for r in riders:
		if r.is_human:
			listeners.append(r)
	if listeners.is_empty():
		listeners = riders
	var loud := 0.0
	for l in listeners:
		for s in _spots:
			var d := Vector2(l.position.x, l.position.z).distance_to(Vector2(s.x, s.z))
			loud = maxf(loud, smoothstep(HEAR_FROM, 18.0, d) * s.y)
	# Con el público enloquecido se lo escucha desde cualquier lado.
	loud = maxf(loud, fever * 0.8)
	_murmur.volume_db = lerpf(-60.0, -11.0 + 4.0 * clampf(loud - 1.0, 0.0, 1.0), clampf(loud, 0.0, 1.0))
	if loud > 0.01 and not _murmur.playing and _murmur.stream:
		_murmur.play()
	elif loud <= 0.01 and _murmur.playing:
		_murmur.stop()
	# Festejo: alguien pasa cerca de un punto de fiesta.
	for r in riders:
		_connect(r)
		for i in _spots.size():
			if _cooldown[i] > 0.0:
				continue
			var s := _spots[i]
			if Vector2(r.position.x, r.position.z).distance_to(Vector2(s.x, s.z)) < CHEER_NEAR:
				_cooldown[i] = CHEER_COOLDOWN
				_cheer(r, -8.0)


## Al aterrizar un truco cerca de un punto de fiesta, festejo más fuerte.
func _connect(r: Rider) -> void:
	if _connected.has(r):
		return
	_connected[r] = true
	r.trick_landed.connect(func(_spins: int) -> void:
		if is_instance_valid(r) and near_spot(r.position, CHEER_NEAR * 1.6):
			_cheer(r, -3.0)
	)


func near_spot(p: Vector3, radius: float) -> bool:
	for s in _spots:
		if Vector2(p.x, p.z).distance_to(Vector2(s.x, s.z)) < radius:
			return true
	return false


func _cheer(r: Rider, volume_db: float) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play_for(r, "cheer", volume_db, randf_range(0.95, 1.05))


# ---------------------------------------------------------------- tribuna y barcos

## Arma la tribuna junto a la largada y los barcos (si hay lugar).
func build_extras() -> void:
	# El mapa puede traerlos puestos a mano (piezas "grandstand" y
	# "crowd_boat") y decir que no quiere los automáticos.
	if course.map and not course.map.auto_crowd:
		return
	var track := course.track
	var rng := RandomNumberGenerator.new()
	rng.seed = Course.seed_for(Vector2(track.position_at(0.0).x, track.position_at(0.0).z)) + 17
	_build_grandstand(rng)
	for k in BOATS:
		_build_boat(rng, float(k + 1) / (BOATS + 1))


func _find_water() -> void:
	if _water == null and is_inside_tree():
		_water = GameSession.find_in_scene(self, "water") as Water


## Lugar libre para algo de radio `r` en `p` (fuera de la pista, sin islas,
## rocas ni piezas encima). `ends`: puntas de algo largo (la tribuna) que
## tampoco pueden pisar la pista.
func is_clear(p: Vector3, r: float, ends: Array[Vector3] = []) -> bool:
	for q in [p] + ends:
		if absf(course.track.lateral_of(q)) < course.half_width + 3.0:
			return false
	for rock in course.rocks:
		if is_instance_valid(rock) and rock.position.distance_to(Vector3(p.x, rock.position.y, p.z)) < r + 8.0:
			return false
	for piece in course.pieces:
		# Los témpanos no tienen covers (son redondos): se mira su radio entero,
		# con los trozos sueltos (si no, un barco podía quedar adentro de uno).
		var berg := piece as IcebergPiece
		if berg == null and not piece.has_method("covers"):
			continue
		for k in 9:
			var q := p
			if k > 0:
				var a := TAU * k / 8.0
				q += Vector3(cos(a), 0.0, sin(a)) * (r + 4.0)
			if berg:
				if Vector2(q.x, q.z).distance_to(Vector2(berg.x, berg.z)) < berg.size:
					return false
			elif piece.covers(q.x, q.z):
				return false
	return true


## Busca un lugar a un costado de la pista cerca de `angle`, a `gap` metros del
## borde. Devuelve [posición, mirando a la pista (yaw)] o [] si no hay.
func _spot_beside(angle: float, gap: float, r: float, rng: RandomNumberGenerator) -> Array:
	var track := course.track
	var per_meter := TAU / maxf(track.length(), 1.0)
	var first_side := 1.0 if rng.randf() < 0.5 else -1.0
	for step in 12:
		var along := (step / 2 + 1) * 6.0 * (1.0 if step % 2 == 0 else -1.0) if step > 0 else 0.0
		for side in [first_side, -first_side]:
			var a := angle + along * per_meter
			var p := track.position_at(a, side * (course.half_width + gap))
			var tangent := (track.position_at(a + per_meter, side * (course.half_width + gap)) - p).normalized()
			var ends: Array[Vector3] = [p + tangent * r, p - tangent * r]
			if is_clear(p, r, ends):
				var center := track.position_at(a, 0.0)
				return [p, atan2(center.x - p.x, center.z - p.z)]
	return []


func _build_grandstand(rng: RandomNumberGenerator) -> void:
	var start := RaceManager.START_ANGLE + 30.0 * TAU / maxf(course.track.length(), 1.0)
	# En los mapas de hielo, si entra, sobre la orilla de nieve de un glaciar.
	var found: Array = PolarCrowd.stand_site(course) if course.is_ice() else []
	if found.is_empty():
		found = _spot_beside(start, 9.0, BeachCrowd.STAND_LENGTH * 0.5, rng)
	if found.is_empty():
		return
	var p: Vector3 = found[0]
	add_grandstand(Vector3(p.x, 0.0, p.z), found[1], BeachCrowd.STAND_LENGTH, rng)


## Una tribuna en `p`, mirando hacia `yaw`, de `length` metros de largo (más
## larga, más gente). Devuelve cuánta gente tiene.
func add_grandstand(p: Vector3, yaw: float, length: float, rng: RandomNumberGenerator) -> int:
	_find_water()
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.0, p.z))
	if not has_stand:
		stand_xf = xf
	has_stand = true
	var root := Node3D.new()
	root.name = "Grandstand"
	add_child(root, true)
	var hue := rng.randf()
	var stand: Array[Transform3D] = [xf]
	var stand_c: Array[Color] = [BeachCrowd.custom(rng, hue)]
	var big := _multimesh("Stand", BeachCrowd.stand_model(length), stand, stand_c)
	big.visibility_range_end = 0.0
	root.add_child(big)
	# Gente en las gradas (parados, haciendo la ola), no todos en fila: alguno
	# un poco corrido, lugares vacíos y, sobre todo adelante, fotógrafos.
	var people := {}
	var front := BeachCrowd.stand_front()
	var count := 0
	for spot in BeachCrowd.grandstand_spots(length):
		if rng.randf() < 0.1:
			continue
		count += 1
		var first_row := spot.z > front - BeachCrowd.STAND_STEP.y
		var photo := rng.randf() < (0.24 if first_row else 0.1)
		var model := "photo%d" % (rng.randi() % BeachCrowd.PHOTO) if photo \
			else "stand%d" % (rng.randi() % BeachCrowd.STANDING)
		var at := spot + Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.14, 0.14))
		var basis := Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)) * BeachCrowd.body(rng)
		_add_to(people, model, xf * Transform3D(basis, at), BeachCrowd.custom(rng))
	var ola := Vector2(cos(yaw), -sin(yaw))
	for model in people:
		root.add_child(_multimesh("Stand_" + model, model, people[model][0], people[model][1], ola))
	# Banderas arriba del techo.
	var flags: Array[Transform3D] = []
	var flag_c: Array[Color] = []
	for spot in BeachCrowd.stand_flag_spots(length):
		flags.append(xf * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), spot))
		flag_c.append(BeachCrowd.custom(rng, hue + 0.5))
	root.add_child(_multimesh("Stand_flags", "flag", flags, flag_c))
	add_spot(Vector3(p.x, 0.0, p.z), 1.6 * clampf(length / BeachCrowd.STAND_LENGTH, 0.6, 2.5))
	# Las olas grandes se apagan antes de llegar a la tribuna (no se meten
	# entre los pilotes ni atraviesan las gradas).
	if _water:
		var outline := PackedVector2Array()
		for q in BeachCrowd.stand_outline(length):
			var w := xf * Vector3(q.x, 0.0, q.y)
			outline.append(Vector2(w.x, w.z))
		_water.add_calm(outline, STAND_CALM)
	return count


## La MultiMesh de un modelo del público: en los mapas de hielo, la versión
## polar (gente abrigada, tribuna nevada, bote de expedición).
func _multimesh(node_name: String, model: String, items: Array[Transform3D], customs: Array[Color],
		ola: Vector2 = Vector2.ZERO) -> MultiMeshInstance3D:
	if course and course.is_ice():
		return PolarCrowd.multimesh(node_name, model, items, customs, ola)
	return BeachCrowd.multimesh(node_name, model, items, customs, ola)


func _add_to(lists: Dictionary, model: String, xf: Transform3D, custom: Color) -> void:
	if not lists.has(model):
		lists[model] = [[] as Array[Transform3D], [] as Array[Color]]
	lists[model][0].append(xf)
	lists[model][1].append(custom)


func _build_boat(rng: RandomNumberGenerator, fraction: float) -> void:
	var angle := RaceManager.START_ANGLE + TAU * fraction
	var found := _spot_beside(angle, rng.randf_range(14.0, 22.0), 5.0, rng)
	if found.is_empty():
		return
	var p: Vector3 = found[0]
	# De costado a la pista (así se ve la gente a lo largo).
	add_boat(Vector3(p.x, 0.0, p.z), float(found[1]) + PI * 0.5 + rng.randf_range(-0.3, 0.3), BeachCrowd.BOAT_LENGTH, rng)


## Un bote con gente en `p`, girado `yaw` (la gente mira hacia su -X), de
## `length` metros (más largo, más gente). Devuelve cuánta gente lleva.
func add_boat(p: Vector3, yaw: float, length: float, rng: RandomNumberGenerator) -> int:
	_find_water()
	var boat := Node3D.new()
	boat.name = "Boat%d" % _boats.size()
	boat.rotation.y = yaw
	boat.position = Vector3(p.x, 0.0, p.z)
	add_child(boat)
	var hue := rng.randf()
	var hull: Array[Transform3D] = [Transform3D(Basis.from_scale(BeachCrowd.boat_scale(length)), Vector3.ZERO)]
	var hull_c: Array[Color] = [BeachCrowd.custom(rng, hue)]
	var mesh := _multimesh("Hull", "boat", hull, hull_c)
	mesh.visibility_range_end = 0.0
	boat.add_child(mesh)
	var people := {}
	var count := 0
	for spot in BeachCrowd.boat_spots(length):
		count += 1
		var sitting: bool = spot[1]
		var model := "sit%d" % (rng.randi() % BeachCrowd.SITTING) if sitting \
			else "stand%d" % (rng.randi() % BeachCrowd.STANDING)
		# Mirando a la pista (que queda a la izquierda del bote, -X).
		var basis := Basis(Vector3.UP, -PI * 0.5 + rng.randf_range(-0.35, 0.35))
		if not sitting:
			basis = basis * BeachCrowd.body(rng)
		_add_to(people, model, Transform3D(basis, spot[0]), BeachCrowd.custom(rng))
	for model in people:
		boat.add_child(_multimesh("People_" + model, model, people[model][0], people[model][1]))
	if course and course.is_ice():
		PolarCrowd.boat_extras(boat, length, hash([roundi(p.x * 10.0), roundi(p.z * 10.0), 3]))
	boat.set_meta("phase", rng.randf() * TAU)
	_boats.append(boat)
	add_spot(boat.position, 0.8)
	return count


## Los botes suben y bajan con el agua y se mecen un poco.
func _bob_boats() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for boat in _boats:
		var ph: float = boat.get_meta("phase", 0.0)
		var h := _water.height_at(boat.position.x, boat.position.z) if _water else 0.0
		boat.position.y = h * 0.95
		boat.rotation.x = sin(t * 0.9 + ph) * 0.03
		boat.rotation.z = sin(t * 0.7 + ph * 1.7) * 0.05
