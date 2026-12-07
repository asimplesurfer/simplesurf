class_name MenuBackdrop
extends Control
## El fondo del menú principal: el mundo del juego de verdad (su agua, su
## cielo y su horizonte) visto por una cámara propia. Hay dos:
## - SEA: el mar abierto, con un surfista flotando parado en su tabla.
## - MATCH: una carrera de bots (RaceConfig.menu_backdrop) vista de lejos por
##   una cámara que va girando despacio alrededor de ellos.
##
## El mundo vive dentro de su propia vista (un SharpView con mundo 3D propio):
## no se mezcla con la partida que abre el menú y, mientras el fondo está
## escondido (`set_active(false)`), ni se dibuja ni avanza. Se arma un par de
## cuadros después de pedirlo, así el menú aparece enseguida.

enum Kind { NONE, SEA, MATCH }

const SEA_SCENE := "res://sandbox.tscn"
const MATCH_SCENE := "res://main.tscn"
## Lo que le sobra a cada escena para ser un fondo: la partida del modo libre
## y sus circuitos de práctica, y las vistas de los jugadores con su HUD (acá
## la cámara es propia).
const SEA_EXTRAS: Array[String] = ["Session", "Views", "World"]
const MATCH_EXTRAS: Array[String] = ["Views", "Results"]
const FOV := 40.0
## Cuadros que espera para armar el mundo y cuánto tarda en aparecer (s).
const BUILD_DELAY := 2
const FADE_TIME := 0.6
## El mar: a qué distancia y altura mira la cámara al surfista (m), cuánto se
## mece de lado a lado (radianes) y cada cuánto (s).
const SEA_DISTANCE := 9.5
const SEA_HEIGHT := 2.2
const SEA_ANGLE := 0.5
const SEA_SWAY := 0.14
const SEA_SWAY_TIME := 46.0
## La tabla (como la del panel de cada jugador).
const BOARD_LENGTH := 3.6
## La carrera: distancia (m) de la cámara al grupo según qué tan separados
## van, altura, y cuánto y cada cuánto se mece alrededor de ellos.
const MATCH_DISTANCE := Vector2(24.0, 60.0)
const MATCH_HEIGHT := 0.36
## La bruma del juego está pensada para una cámara pegada al surfista: desde
## lejos lo dejaría todo lavado. En la carrera de fondo va a esta fracción.
const MATCH_FOG := 0.35
const MATCH_SWAY := 0.7
const MATCH_SWAY_TIME := 70.0
## Qué tan rápido sigue la cámara al grupo (1/s).
const FOLLOW := 1.2

## Qué fondo se ve (NONE: ninguno todavía).
var kind: Kind = Kind.NONE
## El mundo armado (null mientras no hay).
var world: Node3D
## Dónde queda en la pantalla lo que se mira: 0 al medio, 1 en el borde
## derecho (el menú principal pone la lista a la izquierda).
var subject_side: float = 0.42
var _view: SharpView
var _cam: Camera3D
var _focus: Node3D
var _water: Water
var _raft: Node3D
var _avatar: Avatar
var _board: MeshInstance3D
var _surfer: CharacterData
var _wanted: Kind = Kind.NONE
var _wait: int = 0
var _time: float = 0.0
var _shown: float = 0.0
var _active: bool = true
## Cuadros que faltan para esconder los carteles del mapa (ver _hide_signs).
var _signs_in: int = 0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SharpView.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.viewport.own_world_3d = true
	_view.modulate.a = 0.0
	add_child(_view)


## Pide ese fondo (se arma en un par de cuadros; `now`: ya mismo).
func show_kind(k: Kind, now: bool = false) -> void:
	_wanted = k
	if k == kind:
		return
	_wait = BUILD_DELAY
	if now:
		_build()


## El surfista que flota en el mar (null: ninguno).
func set_surfer(data: CharacterData) -> void:
	_surfer = data
	if kind == Kind.SEA and world:
		_build_surfer()


## Prende o apaga el fondo: apagado no se dibuja ni avanza (queda armado).
func set_active(on: bool) -> void:
	_active = on
	visible = on
	if world:
		world.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Saca el mundo ya mismo (antes de abrir una partida: que no convivan).
func clear() -> void:
	_wanted = Kind.NONE
	_free_world()


## true cuando el fondo pedido ya está armado.
func built() -> bool:
	return kind == _wanted and (world != null or kind == Kind.NONE)


## true cuando el fondo ya apareció del todo (tapa lo que tiene atrás).
func covering() -> bool:
	return world != null and _active and _shown >= 1.0


## Los surfistas de la carrera de fondo (vacío si no hay).
func racers() -> Array[Rider]:
	var race := _race()
	if race == null:
		var none: Array[Rider] = []
		return none
	return race.racers


func _race() -> RaceManager:
	if world == null or kind != Kind.MATCH:
		return null
	return world.get_node_or_null("RaceManager") as RaceManager


func _free_world() -> void:
	if world:
		world.get_parent().remove_child(world)
		world.free()
	world = null
	_cam = null
	_focus = null
	_water = null
	_raft = null
	_avatar = null
	_board = null
	kind = Kind.NONE
	_shown = 0.0
	_view.modulate.a = 0.0


func _build() -> void:
	_free_world()
	kind = _wanted
	if kind == Kind.NONE:
		return
	var scene: Node3D = (load(SEA_SCENE if kind == Kind.SEA else MATCH_SCENE) as PackedScene).instantiate()
	for extra in (SEA_EXTRAS if kind == Kind.SEA else MATCH_EXTRAS):
		var node := scene.get_node_or_null(extra)
		if node:
			scene.remove_child(node)
			node.free()
	if kind == Kind.MATCH:
		(scene.get_node("RaceManager") as RaceManager).config = RaceConfig.menu_backdrop()
		var world_env := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if world_env and world_env.environment:
			var env := world_env.environment.duplicate() as Environment
			env.fog_density *= MATCH_FOG
			world_env.environment = env
	world = scene
	# La cámara va adentro del mundo: el horizonte busca ahí las cámaras.
	_focus = Node3D.new()
	_focus.name = "MenuFocus"
	scene.add_child(_focus)
	_cam = Camera3D.new()
	_cam.name = "MenuCamera"
	_cam.fov = FOV
	_cam.far = Horizon.VIEW_FAR
	_cam.cull_mask = Water.camera_cull_mask(0)
	scene.add_child(_cam)
	_view.viewport.add_child(scene)
	_cam.current = true
	_water = scene.get_node_or_null("Water") as Water
	if _water:
		_water.add_follower(_focus, 0)
	if kind == Kind.SEA:
		_build_surfer()
	else:
		_focus.position = _pack()[0]
	_time = 0.0
	_film(0.0)
	_hide_signs()
	_signs_in = 4
	set_active(_active)


## Los carteles del mapa (el nombre de cada aro, los metros de los puntos de
## control) son para el que corre: en el fondo del menú no van.
func _hide_signs() -> void:
	if world == null:
		return
	for label in world.find_children("*", "Label3D", true, false):
		(label as Label3D).visible = false


func _build_surfer() -> void:
	if _raft:
		_raft.get_parent().remove_child(_raft)
		_raft.free()
		_raft = null
		_avatar = null
		_board = null
	if _surfer == null or world == null:
		return
	_raft = Node3D.new()
	_raft.name = "MenuSurfer"
	world.add_child(_raft)
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.5
	mesh.height = BOARD_LENGTH
	mesh.material = BoardDesign.material(_surfer, BOARD_LENGTH, 1.0)
	_board = MeshInstance3D.new()
	_board.mesh = mesh
	_board.basis = Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1.0, 1.0, 0.18))
	_raft.add_child(_board)
	_avatar = Avatar.new()
	_avatar.data = _surfer
	_avatar.position.y = 0.06
	_raft.add_child(_avatar)
	_avatar.anim = &"ride"
	_float_raft(1.0)


func _process(delta: float) -> void:
	if _wanted != kind:
		_wait -= 1
		if _wait <= 0:
			_build()
		return
	if world == null or not _active:
		return
	if _signs_in > 0:
		_signs_in -= 1
		if _signs_in == 0:
			_hide_signs()
	_time += delta
	_shown = minf(_shown + delta / FADE_TIME, 1.0)
	_view.modulate.a = smoothstep(0.0, 1.0, _shown)
	_film(delta)


func _film(delta: float) -> void:
	if kind == Kind.SEA:
		_float_raft(1.0 - exp(-6.0 * delta) if delta > 0.0 else 1.0)
		var sway := sin(_time * TAU / SEA_SWAY_TIME) * SEA_SWAY
		var a := SEA_ANGLE + sway
		var eye := Vector3(sin(a) * SEA_DISTANCE, SEA_HEIGHT + sin(_time * 0.31) * 0.12, cos(a) * SEA_DISTANCE)
		_aim(eye, Vector3(0.0, 1.5, 0.0))
	else:
		var pack := _pack()
		var center: Vector3 = pack[0]
		var spread: float = pack[1]
		_focus.position = _focus.position.lerp(center, 1.0 - exp(-FOLLOW * delta) if delta > 0.0 else 1.0)
		var away := _outward(_focus.position)
		var a := sin(_time * TAU / MATCH_SWAY_TIME) * MATCH_SWAY
		var dir := away.rotated(Vector3.UP, a)
		var dist := clampf(MATCH_DISTANCE.x + spread * 1.1, MATCH_DISTANCE.x, MATCH_DISTANCE.y)
		var eye := _focus.position + dir * dist + Vector3.UP * dist * MATCH_HEIGHT
		_aim(eye, _focus.position + Vector3.UP * 1.5)


## Apunta la cámara desde `eye` de modo que `target` quede corrido a la
## derecha de la pantalla (ver `subject_side`).
func _aim(eye: Vector3, target: Vector3) -> void:
	var to := target - eye
	var right := to.cross(Vector3.UP).normalized()
	var aspect := size.x / maxf(size.y, 1.0) if size.y > 0.0 else 16.0 / 9.0
	var half_width := to.length() * tan(deg_to_rad(FOV) * 0.5) * aspect
	_cam.look_at_from_position(eye, target - right * half_width * subject_side, Vector3.UP)


## El surfista sigue el agua: sube y baja con ella y se inclina con la ola.
func _float_raft(weight: float) -> void:
	if _raft == null:
		return
	var h := 0.0
	var up := Vector3.UP
	if _water:
		h = _water.height_at(0.0, 0.0)
		up = _water.normal_at(0.0, 0.0)
	_raft.position.y = lerpf(_raft.position.y, h, weight)
	var yaw := 0.9 + sin(_time * 0.17) * 0.25
	var flat := Basis(Vector3.UP, yaw)
	var tilted := Basis(Quaternion(Vector3.UP, up.normalized())) * flat
	_raft.basis = _raft.basis.orthonormalized().slerp(tilted.orthonormalized(), weight)
	if _avatar:
		_avatar.speed = 0.15
		_avatar.steer = sin(_time * 0.4) * 0.2


## El grupo de la carrera: [centro (a la altura del agua), separación (m)].
func _pack() -> Array:
	var all := racers()
	if all.is_empty():
		return [Vector3.ZERO, 0.0]
	var center := Vector3.ZERO
	for r in all:
		center += r.global_position
	center /= all.size()
	center.y = 0.0
	var spread := 0.0
	for r in all:
		var d := r.global_position - center
		d.y = 0.0
		spread = maxf(spread, d.length())
	return [center, spread]


## Hacia afuera de la pista en ese lugar: la cámara mira la carrera desde
## afuera, con la isla de fondo.
func _outward(at: Vector3) -> Vector3:
	var race := _race()
	if race and race.course and race.course.track:
		var track := race.course.track
		var angle := track.angle_of(at)
		var out := track.position_at(angle, 10.0) - track.position_at(angle, 0.0)
		out.y = 0.0
		if out.length() > 0.01:
			return out.normalized()
	return Vector3(0.0, 0.0, 1.0)
