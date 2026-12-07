class_name MenuBackdrop
extends Control
## El fondo del menú principal: el mar abierto del juego de verdad (su agua, su
## cielo y su horizonte) con un surfista andando, visto por una cámara propia
## que lo acompaña.
##
## El surfista es un Rider como los de una partida, manejado por una rutina
## (MenuSurfer): tiene su tabla, su estela y sus salpicaduras, y cada tanto
## dobla fuerte, derrapa o salta con un truco. La cámara se puede girar
## alrededor de él (`turn` y `spin`); suelta, vuelve sola a su lugar.
##
## El mundo vive dentro de su propia vista (un SharpView con mundo 3D propio):
## no se mezcla con la partida que abre el menú y, mientras el fondo está
## escondido (`set_active(false)`), ni se dibuja ni avanza. Se arma un par de
## cuadros después de pedirlo, así el menú aparece enseguida.

const SCENE := "res://sandbox.tscn"
const RIDER_SCENE := preload("res://core/rider/rider.tscn")
## Lo que le sobra a la escena del modo libre para ser un fondo: su partida,
## sus circuitos de práctica y las vistas de los jugadores con su HUD (acá la
## cámara es propia).
const EXTRAS: Array[String] = ["Session", "Views", "World"]
const FOV := 40.0
## Cuadros que espera para armar el mundo y cuánto tarda en aparecer (s).
const BUILD_DELAY := 2
const FADE_TIME := 0.6
## La cámara: a qué distancia y altura va del surfista (m), a qué altura de él
## mira, y desde dónde lo mira (radianes desde adelante de él: lo ve venir, un
## poco de costado).
const DISTANCE := 6.6
const HEIGHT := 1.5
const LOOK_HEIGHT := 1.1
const VIEW_ANGLE := 0.62
## Cuánto se mece sola de lado a lado (radianes) y cada cuánto (s).
const SWAY := 0.12
const SWAY_TIME := 46.0
## Qué tan rápido acompaña la cámara los giros del surfista (1/s): despacio,
## así se lo ve doblar en vez de quedar clavado.
const FOLLOW_TURN := 0.9
## En los saltos sube con él solo esta parte de lo que él sube (así se lo ve
## despegar sin que se vaya de la pantalla), con esta rapidez (1/s).
const JUMP_SHARE := 0.6
const FOLLOW_JUMP := 7.0
## Girar a mano: radianes por segundo con la tecla o la palanca a fondo,
## cuánto espera suelta antes de volver (s) y qué tan rápido vuelve (1/s).
const TURN_SPEED := 2.4
const TURN_HOLD := 3.0
const TURN_BACK := 1.4
## Después de clavar un truco, mira a la cámara este rato (s).
const LOOK_TIME := 1.6

## El mundo armado (null mientras no hay).
var world: Node3D
## El surfista (null si no hay) y su rutina.
var rider: Rider
var routine: MenuSurfer
## Dónde queda el surfista en la pantalla: 0 al medio, 1 en el borde derecho
## (el menú principal pone la lista a la izquierda).
var subject_side: float = 0.42
var _view: SharpView
var _cam: Camera3D
var _focus: Node3D
var _water: Water
var _surfer: CharacterData
## Lo que distingue al surfista armado (para no rehacerlo si es el mismo).
var _surfer_key: Dictionary = {}
var _wanted: bool = false
var _wait: int = 0
var _time: float = 0.0
var _shown: float = 0.0
var _active: bool = true
## Cuadros que faltan para esconder los carteles (ver _hide_signs).
var _signs_in: int = 0
## Hacia dónde mira la cámara: el rumbo del surfista, suavizado.
var _view_heading: float = 0.0
## Altura que sigue la cámara (la del agua bajo el surfista y parte de su
## salto, suavizada).
var _view_y: float = 0.0
## Giro a mano del surfista (radianes) y cuánto falta para que empiece a
## volver (s).
var _turn: float = 0.0
var _turn_hold: float = 0.0
var _look_left: float = 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SharpView.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.viewport.own_world_3d = true
	_view.modulate.a = 0.0
	add_child(_view)


## Pide el fondo (se arma en un par de cuadros; `now`: ya mismo).
func open(now: bool = false) -> void:
	_wanted = true
	if world:
		return
	_wait = BUILD_DELAY
	if now:
		_build()


## El surfista que anda en el mar (null: ninguno).
func set_surfer(data: CharacterData) -> void:
	var key: Dictionary = data.to_dict() if data else {}
	var same := (data == null) == (_surfer == null) and key == _surfer_key
	_surfer = data
	_surfer_key = key
	# El mismo de antes sigue andando: no se rehace.
	if world and (not same or (rider == null and data != null)):
		_build_surfer()


## Prende o apaga el fondo: apagado no se dibuja ni avanza (queda armado).
func set_active(on: bool) -> void:
	_active = on
	visible = on
	if world:
		world.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Saca el mundo ya mismo (antes de abrir una partida: que no convivan).
func clear() -> void:
	_wanted = false
	_free_world()


## true cuando el fondo pedido ya está armado.
func built() -> bool:
	return _wanted == (world != null)


## true cuando el fondo ya apareció del todo (tapa lo que tiene atrás).
func covering() -> bool:
	return world != null and _active and _shown >= 1.0


## Gira al surfista `by` radianes, como en el creador (positivo: hacia la
## derecha). En realidad la que gira, para el otro lado, es la cámara
## alrededor de él: él sigue andando para donde iba.
func turn(by: float) -> void:
	_turn += by
	_turn_hold = TURN_HOLD


## Gira mientras se mantiene una tecla o la palanca: `axis` de -1 a 1.
func spin(axis: float, delta: float) -> void:
	turn(clampf(axis, -1.0, 1.0) * TURN_SPEED * delta)


## Cuánto está girado a mano ahora (radianes; 0 = en su lugar).
func turned() -> float:
	return _turn


func _free_world() -> void:
	if world:
		world.get_parent().remove_child(world)
		world.free()
	world = null
	rider = null
	routine = null
	_cam = null
	_focus = null
	_water = null
	_shown = 0.0
	_turn = 0.0
	_turn_hold = 0.0
	_view.modulate.a = 0.0


func _build() -> void:
	_free_world()
	if not _wanted:
		return
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	for extra in EXTRAS:
		var node := scene.get_node_or_null(extra)
		if node:
			scene.remove_child(node)
			node.free()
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
	# El mar tranquilo: sin las olas grandes del modo libre (taparían al
	# surfista y lo sacarían de cuadro).
	var waves := scene.get_node_or_null("WaveManager") as WaveManager
	if waves:
		waves.set_mode(GameSettings.WaveMode.SURGES)
		waves.set_amplitude_scale(0.0, true)
	_build_surfer()
	_time = 0.0
	_film(0.0)
	set_active(_active)


## Los carteles (el nombre arriba de cada surfista y demás) son para el que
## juega: en el fondo del menú no van.
func _hide_signs() -> void:
	if world == null:
		return
	for label in world.find_children("*", "Label3D", true, false):
		(label as Label3D).visible = false


## Arma el surfista (si ya había uno, el nuevo sigue desde donde iba el otro).
func _build_surfer() -> void:
	var at := Vector3.ZERO
	var heading := 0.0
	var first := rider == null
	if rider:
		at = rider.position
		heading = rider.heading
		rider.get_parent().remove_child(rider)
		rider.free()
		rider = null
		routine = null
	if _surfer == null or world == null:
		return
	rider = RIDER_SCENE.instantiate()
	rider.name = "MenuSurfer"
	rider.display_name = ""
	# No es una persona: así no suena (ver AudioManager.play_for) ni usa mandos.
	rider.is_human = false
	(rider.get_node("Visual") as RiderVisual).character = _surfer
	(rider.get_node("StateMachine") as RiderStateMachine).initial_state = &"riding"
	var old := rider.get_node("Controller")
	rider.remove_child(old)
	old.free()
	routine = MenuSurfer.new()
	routine.name = "Controller"
	rider.add_child(routine)
	rider.position = at
	rider.rotation.y = heading
	var riders := world.get_node_or_null("Riders")
	(riders if riders else world).add_child(rider)
	# Ya viene andando, y con alguien mirándolo (la estela y las salpicaduras
	# solo se arman para los surfistas que se ven).
	rider.speed = rider.stats.max_speed
	rider.has_view = true
	rider.nitro_enabled = false
	rider.trick_landed.connect(func(_spins: int) -> void:
		if rider and rider.last_landing_clean:
			_look_left = LOOK_TIME
	)
	if first:
		_view_heading = heading
		_view_y = rider.position.y
	_hide_signs()
	_signs_in = 4


func _process(delta: float) -> void:
	if _wanted != (world != null):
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


## La cámara acompaña al surfista: lo mira venir, un poco de costado, más el
## giro a mano.
func _film(delta: float) -> void:
	var at := Vector3.ZERO
	var heading := 0.0
	var level := 0.0
	if rider:
		at = rider.render_transform().origin
		heading = rider.heading
		var sea := rider.water_height()
		level = sea + maxf(at.y - sea, 0.0) * JUMP_SHARE
	_focus.position = Vector3(at.x, 0.0, at.z)
	if delta > 0.0:
		_view_heading = lerp_angle(_view_heading, heading, 1.0 - exp(-FOLLOW_TURN * delta))
		_view_y = lerpf(_view_y, level, 1.0 - exp(-FOLLOW_JUMP * delta))
		# Suelta, la cámara vuelve a su lugar por el lado más corto.
		_turn_hold = maxf(_turn_hold - delta, 0.0)
		if _turn_hold <= 0.0 and _turn != 0.0:
			_turn = wrapf(_turn, -PI, PI)
			_turn = lerpf(_turn, 0.0, 1.0 - exp(-TURN_BACK * delta))
			if absf(_turn) < 0.002:
				_turn = 0.0
		_look_left = maxf(_look_left - delta, 0.0)
	else:
		_view_heading = heading
		_view_y = level
	var sway := sin(_time * TAU / SWAY_TIME) * SWAY
	# Adelante del surfista es -Z girado su rumbo (ver Rider.forward).
	var a := _view_heading + PI + VIEW_ANGLE + sway - _turn
	var feet := Vector3(at.x, _view_y, at.z)
	var eye := feet + Vector3(sin(a) * DISTANCE, HEIGHT + sin(_time * 0.31) * 0.08, cos(a) * DISTANCE)
	_aim(eye, feet + Vector3.UP * LOOK_HEIGHT)
	if rider and rider.visual:
		# Recién clavó un truco: festeja mirando a la cámara.
		rider.visual.look_point = _cam.global_position if _look_left > 0.0 else null


## Apunta la cámara desde `eye` de modo que `target` quede corrido a la
## derecha de la pantalla (ver `subject_side`).
func _aim(eye: Vector3, target: Vector3) -> void:
	var to := target - eye
	var right := to.cross(Vector3.UP).normalized()
	var aspect := size.x / maxf(size.y, 1.0) if size.y > 0.0 else 16.0 / 9.0
	var half_width := to.length() * tan(deg_to_rad(FOV) * 0.5) * aspect
	_cam.look_at_from_position(eye, target - right * half_width * subject_side, Vector3.UP)
