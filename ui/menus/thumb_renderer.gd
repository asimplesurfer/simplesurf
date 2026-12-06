class_name ThumbRenderer
extends Node
## Fotos chiquitas de cada opción del creador (un peinado, unos ojos, una
## tabla...): arma esa variante del personaje en un mundo aparte, la encuadra
## y guarda la imagen en el cuadrado.
##
## Para que el menú no se trabe: las fotos quedan guardadas mientras el juego
## está abierto (las comparten todos los jugadores y siguen ahí al volver a la
## pantalla), se sacan de a una por cuadro y recién cuando nadie está tocando
## nada, y el mundo aparte solo se dibuja para sacar una foto.

const SIZE := 160
## Encuadres: cabeza, cuerpo entero, pecho, short, solo la tabla, retrato
## (cabeza y hombros, para elegir surfista), la cara de cerca (ojos, nariz,
## boca) y la cabeza con lugar arriba (sombreros).
enum Frame { HEAD, BODY, CHEST, HIPS, BOARD, PORTRAIT, FACE, HAT }
## Cuántas fotos se guardan (la que hace más que no se usa, se olvida).
const CACHE_MAX := 240
## Tiempo sin que nadie toque nada (ms) antes de sacar fotos: mientras el
## jugador va pasando opciones no se saca ninguna, y aparecen cuando para.
const QUIET_MS := 90
## Lo que no cambia la foto del surfista: la tabla va aparte y esas dos
## barras no se usan al armarlo (hay un test que lo revisa). Así, cambiar la
## tabla no obliga a sacar de nuevo las fotos de la cara.
const UNSEEN := ["board", "board_design", "board_design_color", "board_design_color2", "muscle", "head_size"]

## Clave (encuadre + lo que se ve del personaje) -> foto ya sacada. En orden
## de uso: lo primero es lo más viejo.
static var _cache: Dictionary = {}

var _vp: SubViewport
var _pivot: Node3D
var _avatar: Avatar
var _board: Node3D
var _cam: Camera3D
var _jobs: Array[Dictionary] = []
## La foto que se está sacando: se dibuja al final de este cuadro y se guarda
## en el siguiente. Vacío si no hay ninguna.
var _shooting: Dictionary = {}
## Hasta cuándo esperar (ms, ver QUIET_MS).
var _start_at: int = 0


func _ready() -> void:
	# Solo trabaja mientras hay fotos pendientes.
	set_process(not _jobs.is_empty())


## Pide la foto de `data` con ese encuadre; cuando está, la pone en `target`
## (si ya la había sacado, enseguida).
func request(data: CharacterData, frame: Frame, target: TextureRect) -> void:
	var key := _key(data, frame)
	var tex := _cached(key)
	if tex:
		target.texture = tex
		return
	_jobs.append({"data": data, "frame": frame, "target": target, "key": key})
	hold()
	set_process(true)


## Alguien acaba de tocar algo: las fotos esperan un momento más (ver
## QUIET_MS), así nunca frenan al que está eligiendo.
func hold() -> void:
	_start_at = Time.get_ticks_msec() + QUIET_MS


## Cuántas fotos faltan sacar (para esperar a que estén todas).
func pending() -> int:
	return _jobs.size() + (0 if _shooting.is_empty() else 1)


## Olvida lo pendiente (al cambiar de categoría).
func clear() -> void:
	_jobs.clear()


## Olvida las fotos guardadas (para tests y mediciones).
static func forget() -> void:
	_cache.clear()


static func cached_count() -> int:
	return _cache.size()


static func _key(data: CharacterData, frame: Frame) -> String:
	# La tabla sola no depende del resto del personaje.
	if frame == Frame.BOARD:
		return "T|%d|%d|%d|%d" % [
			data.get_option("board"), data.get_option("board_design"),
			data.get_option("board_design_color"), data.get_option("board_design_color2"),
		]
	var seen := data.to_dict()
	for field: String in UNSEEN:
		seen.erase(field)
	return "%d|%s" % [frame, JSON.stringify(seen)]


## La foto guardada con esa clave (y la anota como recién usada), o null.
static func _cached(key: String) -> Texture2D:
	var tex: Texture2D = _cache.get(key)
	if tex:
		_cache.erase(key)
		_cache[key] = tex
	return tex


static func _store(key: String, tex: Texture2D) -> void:
	_cache.erase(key)
	_cache[key] = tex
	while _cache.size() > CACHE_MAX:
		for oldest: String in _cache:
			_cache.erase(oldest)
			break


func _process(_delta: float) -> void:
	if not _shooting.is_empty():
		_collect()
	if Time.get_ticks_msec() < _start_at:
		return
	while not _jobs.is_empty():
		var job: Dictionary = _jobs.pop_front()
		# Sin tipo: el cuadrado pudo haberse borrado mientras esperaba (el
		# panel se rearma cada vez que el jugador toca algo).
		var target: Variant = job.target
		if not is_instance_valid(target) or not (target as TextureRect).is_inside_tree():
			continue
		# Otro cuadrado pidió la misma y ya salió.
		var tex := _cached(job.key)
		if tex:
			(target as TextureRect).texture = tex
			continue
		_build_world()
		_frame_job(job.data, job.frame)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_shooting = job
		return
	if _shooting.is_empty():
		set_process(false)


## Guarda la foto que se dibujó en el cuadro anterior.
func _collect() -> void:
	var job := _shooting
	_shooting = {}
	var img := _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	var tex := ImageTexture.create_from_image(img)
	_store(job.key, tex)
	var target: Variant = job.target
	if is_instance_valid(target):
		(target as TextureRect).texture = tex


## El mundo aparte, la primera vez que hace falta una foto (si ya están todas
## guardadas, ni se arma).
func _build_world() -> void:
	if _vp:
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_pivot = Node3D.new()
	_pivot.rotation.y = -0.35
	_vp.add_child(_pivot)
	_board = Node3D.new()
	_pivot.add_child(_board)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.current = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.9, 1.0)
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0.0)
	_vp.add_child(sun)


func _frame_job(data: CharacterData, frame: Frame) -> void:
	var board := frame == Frame.BOARD
	if _avatar:
		_avatar.visible = not board
	_board.visible = board
	if board:
		for c in _board.get_children():
			c.free()
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.5
		mesh.height = 3.6
		mesh.material = BoardDesign.material(data, 3.6, 1.0)
		var body := MeshInstance3D.new()
		body.mesh = mesh
		body.basis = Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1.0, 1.0, 0.18))
		_board.add_child(body)
		_board.rotation = Vector3(0.0, 0.6, 0.0)
		_look(Vector3(2.6, 3.4, 2.6), Vector3.ZERO)
		return
	if _avatar == null:
		_avatar = Avatar.new()
		_avatar.data = data
		_pivot.add_child(_avatar)
		# Quieto: todas las fotos salen con la misma pose.
		_avatar.set_process(false)
	else:
		_avatar.data = data
		_avatar.rebuild()
	var head := _avatar.head_center()
	var r := _avatar.head_radius()
	match frame:
		Frame.HEAD:
			_look(head + Vector3(0.0, 0.0, 1.2 + r * 3.6), head + Vector3(0.0, -0.06, 0.0))
		Frame.HAT:
			_look(head + Vector3(0.0, 0.2, 1.4 + r * 4.0), head + Vector3(0.0, 0.16, 0.0))
		Frame.FACE:
			_look(head + Vector3(0.0, -0.02, 0.9 + r * 2.5), head + Vector3(0.0, -0.06, 0.0))
		Frame.PORTRAIT:
			_look(head + Vector3(0.0, -0.2, 1.7 + r * 4.6), head + Vector3(0.0, -0.3, 0.0))
		Frame.CHEST:
			_look(Vector3(0.0, 1.5, 3.6), Vector3(0.0, 1.45, 0.0))
		Frame.HIPS:
			_look(Vector3(0.0, 0.85, 3.2), Vector3(0.0, 0.8, 0.0))
		_:
			_look(Vector3(0.0, 1.5, 8.6), Vector3(0.0, 1.35, 0.0))


func _look(eye: Vector3, at: Vector3) -> void:
	_cam.transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)
