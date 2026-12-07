class_name SumoWorld
extends Node3D
## Los mapas del modo sumo (ver SumoMatch): mar abierto con un corral redondo
## de boyas unidas por una corchera, y botes con público alrededor. El corral
## se achica (lo maneja SumoMatch con `set_radius`): las boyas y la corchera
## se cierran, y el agua de adentro se ve más clara que la de afuera.
##
## Mapas (ver SumoMaps): "Mar abierto" (el corral limpio) y "El islote" (con
## una roca grande en el medio: chocarla te tira de la tabla).
##
## Todo lo del mapa va sin contorno (el contorno es solo de los personajes).

## Separación entre boyas grandes y entre flotadores de la corchera, con el
## corral en su tamaño de salida (m). Al achicarse quedan más juntos.
const BUOY_SPACING := 6.0
const FLOAT_SPACING := 1.2
## Lugar que ocupa cada boya y cada flotador a lo largo de la soga (m): con
## menos que eso entre uno y otro, se achican.
const BUOY_ROOM := 1.5
const FLOAT_ROOM := 0.62
## Botes con público: cuántos y a cuántos metros de las boyas (con el corral
## en su tamaño de salida).
const BOATS := 6
const BOAT_GAP := 12.0
## Cuánto se enloquece el público cuando sacan a alguien y cuánto dura (s).
const OUT_FEVER := 1.6
const RED := Color(0.95, 0.28, 0.25)
const WHITE := Color(0.97, 0.97, 0.97)
const YELLOW := Color(1.0, 0.82, 0.2)
## Muerte súbita: la corchera entera, de rojo (dos tonos).
const DANGER := Color(1.0, 0.16, 0.1)
const DANGER_DARK := Color(0.62, 0.06, 0.05)

var map: Dictionary = {}
## Radio del corral ahora y al empezar la ronda (m).
var radius: float = 30.0
var start_radius: float = 30.0
var center := Vector3.ZERO
## La roca del medio (null si el mapa no tiene).
var rock: Rock = null
var boats: Array[Node3D] = []
## El que maneja cómo reacciona y suena el público de los botes.
var director: CrowdDirector
var buoy_count: int = 0
var float_count: int = 0

var _water: Water
var _bases: MultiMesh
var _tops: MultiMesh
var _floats: MultiMesh
var _danger: bool = false
var _fever_time: float = 0.0
var _session: SumoMatch


func _ready() -> void:
	add_to_group("sumo_world")
	var session := GameSession.of(self)
	var index := session.config.sumo_map if session else GameSettings.sumo_map
	var riders := session.config.slots.size() if session else GameSettings.sumo_riders
	map = SumoMaps.map_for(index)
	start_radius = SumoMaps.start_radius(riders, map)
	radius = start_radius
	_water = GameSession.find_in_scene(self, "water") as Water
	if _water:
		var none: Array[PackedVector2Array] = []
		_water.set_land(none)
	_build_corral()
	_build_map()
	_build_boats()
	set_radius(radius, true)
	_session = session as SumoMatch
	if _session:
		_session.rider_out.connect(func(_r: Rider, _by: Rider) -> void: _fever_time = OUT_FEVER)
		_session.round_ended.connect(func(_w: Rider) -> void: _fever_time = OUT_FEVER * 2.0)
		_session.sudden_death_started.connect(func() -> void: set_danger(true))
		_session.round_started.connect(func(_n: int) -> void: set_danger(false))


func _exit_tree() -> void:
	# Los materiales del público se comparten entre partidas.
	for mat in BeachCrowd.materials():
		mat.set_shader_parameter("fever", 0.0)


## Cambia el radio del corral: las boyas y la corchera se acomodan, y el agua
## clara de adentro también.
func set_radius(r: float, _instant: bool = false) -> void:
	radius = r
	if _water:
		# El agua de afuera del corral, más oscura (como afuera de una pista).
		_water.set_track(Vector2(center.x, center.z), -40.0, radius)


## Muerte súbita: la corchera se pone toda roja.
func set_danger(on: bool) -> void:
	_danger = on
	_paint_floats()


## Dónde está la boya `i` (de `buoy_count`) con el corral como está ahora.
func buoy_point(i: int) -> Vector3:
	var a := TAU * float(i) / maxf(buoy_count, 1.0)
	return center + Vector3(cos(a), 0.0, sin(a)) * radius


func _build_corral() -> void:
	var around := TAU * start_radius
	buoy_count = maxi(8, roundi(around / BUOY_SPACING))
	# Los flotadores, un múltiplo de las boyas: entre boya y boya van los mismos.
	var per_gap := maxi(1, roundi(around / FLOAT_SPACING / buoy_count))
	float_count = buoy_count * per_gap

	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.35
	base_mesh.bottom_radius = 0.6
	base_mesh.height = 1.6
	base_mesh.radial_segments = 10
	base_mesh.material = ToonMaterial.make(YELLOW, 0.0)
	_bases = _multimesh(base_mesh, buoy_count, "BuoyBases", false)
	var top_mesh := SphereMesh.new()
	top_mesh.radius = 0.25
	top_mesh.height = 0.5
	top_mesh.radial_segments = 8
	top_mesh.rings = 4
	top_mesh.material = ToonMaterial.make(WHITE, 0.0)
	_tops = _multimesh(top_mesh, buoy_count, "BuoyTops", false)

	var float_mesh := SphereMesh.new()
	float_mesh.radius = 0.3
	float_mesh.height = 0.45
	float_mesh.radial_segments = 8
	float_mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.roughness = 0.8
	float_mesh.material = mat
	_floats = _multimesh(float_mesh, float_count, "Rope", true)
	_paint_floats()


func _multimesh(mesh: Mesh, count: int, node_name: String, colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Las instancias se mueven todo el tiempo: que no se recorte por una caja vieja.
	mmi.custom_aabb = AABB(Vector3(-80.0, -6.0, -80.0), Vector3(160.0, 16.0, 160.0))
	add_child(mmi)
	return mm


## Corchera de dos colores (rojo y blanco); en muerte súbita, toda roja.
func _paint_floats() -> void:
	if _floats == null:
		return
	for i in float_count:
		var even := i % 2 == 0
		var color := (DANGER if even else DANGER_DARK) if _danger else (RED if even else WHITE)
		_floats.set_instance_color(i, color)


## Lo propio de cada mapa.
func _build_map() -> void:
	var rock_radius := float(map.get("rock", 0.0))
	if rock_radius <= 0.0:
		return
	# El islote: una roca grande (la que se choca) con otras más chicas pegadas
	# (adentro de lo que se choca) y una palmera.
	rock = Rock.new()
	rock.name = "Islet"
	rock.radius = rock_radius
	rock.height = rock_radius * 1.25
	rock.rock_seed = 11
	rock.position = center
	add_child(rock)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for k in 4:
		var small := Rock.new()
		small.name = "IsletRock%d" % k
		small.radius = rock_radius * rng.randf_range(0.3, 0.42)
		small.height = small.radius * rng.randf_range(1.0, 1.5)
		small.rock_seed = 31 + k * 5
		var a := TAU * k / 4.0 + rng.randf_range(-0.4, 0.4)
		# Pegadas a la grande, sin salirse de lo que se choca.
		var reach := rock_radius - small.radius * 0.95
		small.position = center + Vector3(cos(a), 0.0, sin(a)) * reach
		small.rotation.y = rng.randf() * TAU
		add_child(small)
	var palm := MeshInstance3D.new()
	palm.name = "IsletPalm"
	palm.mesh = PalmMesh.build(4107, 7.5, 0.55)
	palm.position = center + Vector3(-0.6, rock.height * 0.62, 0.4)
	palm.rotation.y = 0.8
	add_child(palm)
	var fern := MeshInstance3D.new()
	fern.name = "IsletFern"
	fern.mesh = PalmMesh.build(4203, 1.8, 0.0, 0.4, false)
	fern.position = center + Vector3(1.0, rock.height * 0.66, -0.7)
	add_child(fern)


## Botes de remos con gente, anclados alrededor del corral, de costado (así se
## ve la gente a lo largo), mirando la pelea.
func _build_boats() -> void:
	director = CrowdDirector.new()
	director.name = "CrowdDirector"
	add_child(director)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41 + int(float(map.get("rock", 0.0)) * 10.0)
	for k in BOATS:
		var a := TAU * (k + 0.5) / BOATS + rng.randf_range(-0.12, 0.12)
		var out := Vector3(cos(a), 0.0, sin(a))
		var boat := Node3D.new()
		boat.name = "Boat%d" % k
		boat.position = center + out * (start_radius + BOAT_GAP + rng.randf_range(0.0, 5.0))
		# La gente mira hacia la izquierda del bote (-X): ese lado, al corral.
		boat.rotation.y = atan2(-out.z, out.x) + rng.randf_range(-0.25, 0.25)
		add_child(boat)
		var hue := rng.randf()
		var hull: Array[Transform3D] = [Transform3D.IDENTITY]
		var hull_c: Array[Color] = [BeachCrowd.custom(rng, hue)]
		var mesh := BeachCrowd.multimesh("Hull", "boat", hull, hull_c)
		mesh.visibility_range_end = 0.0
		boat.add_child(mesh)
		var people := {}
		for spot in BeachCrowd.boat_spots():
			var sitting: bool = spot[1]
			var model := "sit%d" % (rng.randi() % BeachCrowd.SITTING) if sitting \
				else "stand%d" % (rng.randi() % BeachCrowd.STANDING)
			var basis := Basis(Vector3.UP, -PI * 0.5 + rng.randf_range(-0.35, 0.35))
			if not sitting:
				basis = basis * BeachCrowd.body(rng)
			if not people.has(model):
				people[model] = [[] as Array[Transform3D], [] as Array[Color]]
			people[model][0].append(Transform3D(basis, spot[0]))
			people[model][1].append(BeachCrowd.custom(rng))
		for model in people:
			boat.add_child(BeachCrowd.multimesh("People_" + model, model, people[model][0], people[model][1]))
		boat.set_meta("phase", rng.randf() * TAU)
		boats.append(boat)
		director.add_spot(boat.position, 0.8)


func _process(delta: float) -> void:
	_place_floaters()
	# Los botes suben y bajan con el agua y se mecen un poco.
	var t := Time.get_ticks_msec() / 1000.0
	for boat in boats:
		var ph: float = boat.get_meta("phase", 0.0)
		boat.position.y = _height(boat.position.x, boat.position.z) * 0.95
		boat.rotation.x = sin(t * 0.9 + ph) * 0.03
		boat.rotation.z = sin(t * 0.7 + ph * 1.7) * 0.05
	# El público se enloquece un momento cuando sacan a alguien.
	_fever_time = maxf(_fever_time - delta, 0.0)
	if director:
		var want := 2.0 if _fever_time > 0.0 else 0.0
		director.fever = move_toward(director.fever, want, delta * (4.0 if want > director.fever else 1.2))


## Boyas y corchera en su lugar del círculo, flotando con el agua.
func _place_floaters() -> void:
	if _bases == null:
		return
	# Con el corral casi cerrado (muerte súbita) ya no entran: se achican para
	# no quedar unos adentro de otros.
	var around := TAU * radius
	var buoy_size := clampf(around / buoy_count / BUOY_ROOM, 0.2, 1.0)
	var float_size := clampf(around / float_count / FLOAT_ROOM, 0.2, 1.0)
	var buoy_basis := Basis.IDENTITY.scaled(Vector3.ONE * buoy_size)
	var float_basis := Basis.IDENTITY.scaled(Vector3.ONE * float_size)
	for i in buoy_count:
		var p := buoy_point(i)
		p.y = _height(p.x, p.z)
		_bases.set_instance_transform(i, Transform3D(buoy_basis, p + Vector3(0.0, 0.4 * buoy_size, 0.0)))
		_tops.set_instance_transform(i, Transform3D(buoy_basis, p + Vector3(0.0, 1.2 * buoy_size, 0.0)))
	for i in float_count:
		# Corridos medio paso: ninguno cae justo donde hay una boya.
		var a := TAU * (float(i) + 0.5) / float_count
		var p := center + Vector3(cos(a), 0.0, sin(a)) * radius
		p.y = _height(p.x, p.z) + 0.05
		_floats.set_instance_transform(i, Transform3D(float_basis, p))


func _height(x: float, z: float) -> float:
	return _water.height_at(x, z) if _water else 0.0
