class_name BoardCursor
extends ColorRect
## La tabla de surf que marca lo elegido en los menús (la misma de la pausa y
## de "Elegí tu surfista"): sigue a lo elegido con un resorte, se inclina
## hacia donde va y flota. El texto que le queda encima pasa a oscuro.
##
## Va como hija del panel que marca, antes que su contenido (así queda
## debajo de los textos). `point_at` le dice qué marcar.

const SHADER := preload("res://ui/shaders/surfboard.gdshader")
## Cuánto sobresale del texto que marca y margen para su sombra.
const GROW := Vector2(20.0, 8.0)
const PAD := 14.0
const STIFFNESS := 420.0
const DAMPING := 0.62
const BOB_HEIGHT := 1.0
const BOB_SPEED := 2.4
const ROCK_ANGLE := 0.006
const TILT_PER_SPEED := 0.00012
const TILT_MAX := 0.06
const TINT_SPEED := 16.0

## Tamaño de los detalles de la tabla (1 = la grande de la pausa).
var detail: float = 0.55
## Escala de lo que sobresale (con la del menú).
var grow_scale: float = 1.0
var _target: Control
var _labels: Array = []
var _icons: Array = []
var _pos := Vector2.ZERO
var _vel := Vector2.ZERO
var _size := Vector2.ZERO
var _alpha: float = 0.0
var _tone: float = 1.0
var _since: int = -1


func _init() -> void:
	name = "Board"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("pad", PAD)
	mat.set_shader_parameter("alpha", 0.0)
	mat.set_shader_parameter("rail_color", MenuKit.ACCENT * Color(0.62, 0.86, 0.9))
	mat.set_shader_parameter("pinline", MenuKit.PIN)
	material = mat


func _ready() -> void:
	(material as ShaderMaterial).set_shader_parameter("detail", detail)


## Marca `node` (null: nada). `labels` e `icons`: los textos e íconos que
## quedan encima de la tabla (pasan a tinta oscura).
func point_at(node: Control, labels: Array = [], icons: Array = []) -> void:
	_target = node
	_labels = []
	for l in labels:
		_labels.append([l, (l as Label).get_theme_color("font_color")])
	_icons = []
	for ic in icons:
		_icons.append([ic, ic.color])
	_since = Engine.get_process_frames()


## Dónde está la tabla (su centro, en el espacio del panel) y si ya llegó.
func center() -> Vector2:
	return _pos


func target() -> Control:
	return _target if is_instance_valid(_target) else null


func _process(delta: float) -> void:
	# Recién al cuadro siguiente lo marcado tiene su lugar definitivo.
	var settled := Engine.get_process_frames() > _since
	var k := 1.0 - exp(-delta * TINT_SPEED)
	var goal_node := target()
	_alpha = lerpf(_alpha, 1.0 if goal_node else 0.0, k)
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("alpha", _alpha)
	var base := get_parent() as Control
	if goal_node and base and settled and goal_node.size.x > 1.0:
		var goal := goal_node.global_position - base.global_position + goal_node.size * 0.5
		var grow := GROW * grow_scale
		grow.x = maxf(grow.x, goal_node.size.x * 0.17 + 6.0)
		var goal_size := goal_node.size + grow * 2.0
		if _size == Vector2.ZERO or _alpha < 0.05:
			_pos = goal
			_vel = Vector2.ZERO
			_size = goal_size
		else:
			var damping := 2.0 * sqrt(STIFFNESS) * DAMPING
			var h := minf(delta, 1.0 / 30.0) * 0.5
			for i in 2:
				_vel += ((goal - _pos) * STIFFNESS - _vel * damping) * h
				_pos += _vel * h
			_size = _size.lerp(goal_size, k)
		# El texto se oscurece cuando la tabla ya está llegando.
		var near := 1.0 - clampf((_pos.distance_to(goal) - 6.0) / 40.0, 0.0, 1.0)
		_tone = minf(lerpf(_tone, 1.0, k), near) if near < _tone else lerpf(_tone, near, k)
		_apply_tone()
	var t := Time.get_ticks_msec() / 1000.0
	var full := _size + Vector2.ONE * PAD * 2.0
	size = full
	pivot_offset = full * 0.5
	position = _pos - full * 0.5 + Vector2(0.0, sin(t * BOB_SPEED) * BOB_HEIGHT)
	var tilt := clampf((_vel.y - _vel.x * 0.4) * TILT_PER_SPEED, -TILT_MAX, TILT_MAX)
	rotation = tilt + sin(t * BOB_SPEED * 0.7) * ROCK_ANGLE
	mat.set_shader_parameter("rect_size", full)


func _apply_tone() -> void:
	var shadow := Color(MenuKit.TEXT_SHADOW, MenuKit.TEXT_SHADOW.a * (1.0 - _tone))
	for pair in _labels:
		var l: Variant = pair[0]
		if not is_instance_valid(l):
			continue
		(l as Label).add_theme_color_override("font_color", (pair[1] as Color).lerp(MenuKit.INK, _tone))
		(l as Label).add_theme_color_override("font_shadow_color", shadow)
	for pair in _icons:
		var ic: Variant = pair[0]
		if is_instance_valid(ic):
			ic.color = (pair[1] as Color).lerp(MenuKit.INK, _tone)
