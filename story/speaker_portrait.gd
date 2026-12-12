class_name SpeakerPortrait
extends Control
## La cara de quien habla en los diálogos (ver DialogueBox): su personaje en
## 3D, en vivo (respira, mira, y mueve la cabeza con cada sílaba), redondo y
## con un aro de su color. Cada personaje se arma una sola vez y queda guardado
## (ver Cast).

const PORTRAIT_SHADER := preload("res://story/portrait.gdshader")
## Resolución de la cara (px; se dibuja más chica).
const RENDER_SIZE := 192
## Qué tanto entra en el cuadro: radios de la cabeza desde el centro.
const FRAME := 1.8

var _view: SubViewport
var _cam: Camera3D
var _rect: TextureRect
var _mat: ShaderMaterial
var _avatars: Dictionary = {}
var _who: StringName = &""
var _reveal: float = 0.0
var _talk: float = 0.0
## Adónde mira la cámara: sigue a la cabeza con un poco de demora (así se ve
## que se mueve).
var _focus := Vector3.ZERO
var _snap: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_view = SubViewport.new()
	_view.name = "Face"
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.size = Vector2i(RENDER_SIZE, RENDER_SIZE)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.9, 1.0)
	env.environment.ambient_light_energy = 0.9
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.55, 0.6, 0.0)
	sun.light_energy = 1.1
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_view.add_child(_cam)
	_cam.current = true
	_rect = TextureRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.texture = _view.get_texture()
	_mat = ShaderMaterial.new()
	_mat.shader = PORTRAIT_SHADER
	_rect.material = _mat
	add_child(_rect)


## Muestra a `who` (ver Cast).
func show_speaker(who: StringName) -> void:
	if who != _who:
		_who = who
		_reveal = 0.0
		_snap = true
		for key in _avatars:
			(_avatars[key] as Avatar).visible = key == who
		if not _avatars.has(who):
			var avatar := Avatar.new()
			avatar.data = Cast.character(who)
			avatar.anim = &"idle"
			_view.add_child(avatar)
			_avatars[who] = avatar
	_mat.set_shader_parameter("ring_color", Cast.color(who))
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Ya no habla nadie: deja de dibujar la cara (no gasta).
func hide_speaker() -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Dijo una sílaba: la cabeza acompaña.
func syllable() -> void:
	_talk = 1.0


func avatar() -> Avatar:
	return _avatars.get(_who)


func _process(delta: float) -> void:
	var a := avatar()
	if a == null or not is_visible_in_tree():
		return
	_reveal = move_toward(_reveal, 1.0, delta / 0.22)
	var e := 1.0 - pow(1.0 - _reveal, 3.0)
	_mat.set_shader_parameter("reveal", e)
	_talk = move_toward(_talk, 0.0, delta / 0.12)
	a.talk = _talk
	# De tres cuartos, a la altura de los ojos, y un poco de abajo (se ve
	# más imponente).
	var r := a.head_radius()
	var head := a.head_center()
	if _snap:
		_snap = false
		_focus = head
	_focus = _focus.lerp(head, 1.0 - exp(-2.5 * delta))
	head = _focus
	var dir := Vector3(0.42, -0.02, 1.0).normalized()
	var dist := r * FRAME / tan(deg_to_rad(_cam.fov * 0.5))
	_cam.position = head + dir * dist + Vector3(0.0, -r * 0.08, 0.0)
	_cam.look_at(head + Vector3(0.0, -r * 0.18, 0.0), Vector3.UP)
