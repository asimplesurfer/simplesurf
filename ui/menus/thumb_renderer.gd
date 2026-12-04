class_name ThumbRenderer
extends Node
## Fotos chiquitas de cada opción del creador (un peinado, unos ojos, una
## tabla...): arma esa variante del personaje en un mundo aparte, la encuadra
## y guarda la imagen en el cuadrado. Hace una por vez, de a pocos cuadros,
## para que el menú no se trabe.

const SIZE := 160
## Encuadres: cabeza, cuerpo entero, pecho, short, solo la tabla, retrato
## (cabeza y hombros, para elegir surfista), la cara de cerca (ojos, nariz,
## boca) y la cabeza con lugar arriba (sombreros).
enum Frame { HEAD, BODY, CHEST, HIPS, BOARD, PORTRAIT, FACE, HAT }
## Fotos que se guardan para no volver a sacarlas (al pasar por las mismas
## opciones, o si dos jugadores miran lo mismo).
const CACHE_MAX := 260

var _vp: SubViewport
var _pivot: Node3D
var _avatar: Avatar
var _board: Node3D
var _cam: Camera3D
var _jobs: Array[Dictionary] = []
var _busy: bool = false
## Clave (encuadre + personaje) -> foto ya sacada, y el orden en que entraron.
var _cache: Dictionary = {}
var _cache_order: Array[String] = []


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_avatar = Avatar.new()
	_avatar.data = CharacterData.new()
	_pivot.add_child(_avatar)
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


## Pide la foto de `data` con ese encuadre; cuando está, la pone en `target`
## (si ya la había sacado, enseguida).
func request(data: CharacterData, frame: Frame, target: TextureRect) -> void:
	var key := _key(data, frame)
	if _cache.has(key):
		target.texture = _cache[key]
		return
	_jobs.append({"data": data, "frame": frame, "target": target, "key": key})
	if not _busy:
		_run()


## Cuántas fotos faltan sacar (para esperar a que estén todas).
func pending() -> int:
	return _jobs.size() + (1 if _busy else 0)


static func _key(data: CharacterData, frame: Frame) -> String:
	# La tabla sola no depende del resto del personaje.
	if frame == Frame.BOARD:
		return "T|%d|%d|%d|%d" % [
			data.get_option("board"), data.get_option("board_design"),
			data.get_option("board_design_color"), data.get_option("board_design_color2"),
		]
	return "%d|%s" % [frame, JSON.stringify(data.to_dict())]


func _store(key: String, tex: Texture2D) -> void:
	if not _cache.has(key):
		_cache_order.append(key)
	_cache[key] = tex
	while _cache_order.size() > CACHE_MAX:
		_cache.erase(_cache_order.pop_front())


## Olvida lo pendiente (al cambiar de categoría).
func clear() -> void:
	_jobs.clear()


func _run() -> void:
	_busy = true
	while not _jobs.is_empty():
		var job: Dictionary = _jobs.pop_front()
		# Sin tipo: el cuadrado pudo haberse borrado mientras esperaba.
		var target: Variant = job.target
		if not is_instance_valid(target):
			continue
		# Otro cuadrado pidió la misma y ya salió.
		if _cache.has(job.key):
			(target as TextureRect).texture = _cache[job.key]
			continue
		_frame_job(job.data, job.frame)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			break
		var img := _vp.get_texture().get_image()
		if img and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_store(job.key, tex)
			if is_instance_valid(target):
				(target as TextureRect).texture = tex
	_busy = false


func _frame_job(data: CharacterData, frame: Frame) -> void:
	var board := frame == Frame.BOARD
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
	_avatar.data = data
	_avatar.rebuild()
	_pivot.rotation.y = -0.35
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
