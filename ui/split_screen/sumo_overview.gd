class_name SumoOverview
extends Node
## Modo sumo: cuando sacan a una persona del corral, su pantalla pasa a una
## vista general de la pelea (desde atrás de donde quedó, mirando al corral)
## hasta que empieza la ronda siguiente. Ahí vuelve su cámara de siempre.

@export var session_path: NodePath
@export var views_path: NodePath

## Qué tan rápido se acomoda la vista (por segundo).
const FOLLOW := 2.5
const FOV := 60.0

var session: SumoMatch
var views: SplitScreen
## Cámara general de cada persona (surfista -> Camera3D).
var cameras: Dictionary = {}
## Los que la están mirando ahora.
var _watching: Dictionary = {}


func _ready() -> void:
	session = get_node_or_null(session_path) as SumoMatch
	views = get_node_or_null(views_path) as SplitScreen
	if session == null or views == null:
		return
	var people := session.humans()
	for i in mini(people.size(), views.views.size()):
		var cam := Camera3D.new()
		cam.name = "Overview"
		cam.fov = FOV
		cam.far = Horizon.VIEW_FAR
		cam.cull_mask = Water.camera_cull_mask(i)
		views.views[i].add_child(cam)
		cameras[people[i]] = cam
	session.rider_out.connect(func(r: Rider, _by: Rider) -> void: watch(r, true))
	session.round_started.connect(func(_n: int) -> void:
		for r in cameras:
			watch(r, false)
	)


## true si `rider` está mirando la vista general.
func watching(rider: Rider) -> bool:
	return _watching.has(rider)


## Pasa la pantalla de `rider` a la vista general (o la devuelve a su cámara).
func watch(rider: Rider, on: bool) -> void:
	if not cameras.has(rider):
		return
	var cam: Camera3D = cameras[rider]
	var at := session.humans().find(rider)
	if on:
		_watching[rider] = true
		_frame(cam, rider, 1.0)
		cam.current = true
	else:
		_watching.erase(rider)
		if at >= 0 and at < views.cameras.size():
			views.cameras[at].current = true


func _process(delta: float) -> void:
	for r in _watching:
		_frame(cameras[r], r, 1.0 - exp(-FOLLOW * minf(delta, 0.1)))


## Acomoda la vista: desde atrás y arriba de donde quedó `rider`, con todo el
## corral adelante (se acerca a medida que el corral se achica).
func _frame(cam: Camera3D, rider: Rider, weight: float) -> void:
	var c := session.center
	var out := rider.position - c
	out.y = 0.0
	out = out.normalized() if out.length() > 0.5 else Vector3.BACK
	var r := maxf(session.radius, 12.0)
	var eye := c + out * (r * 1.3 + 9.0) + Vector3.UP * (r * 0.7 + 7.0)
	cam.global_position = cam.global_position.lerp(eye, weight)
	cam.look_at(c + out * r * 0.2 + Vector3.UP * 0.5, Vector3.UP)
