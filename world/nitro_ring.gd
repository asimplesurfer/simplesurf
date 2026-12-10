class_name NitroRing
extends Node3D
## Círculo de velocidad: pasar por adentro carga nitro y da motivación
## (un mini sprint automático). Flota sobre el agua de frente a la carrera.
## Se ve como un aro celeste, o con otro diseño (`look_id`: delfines o un arco
## natural; ver RingLook). Un arco se choca: pasar por el centro da la
## velocidad, chocar cualquier otra parte tira de la tabla (ver Course).

@export var radius: float = 1.9
## Segundos antes de que el mismo Rider pueda volver a agarrarlo.
@export var cooldown: float = 2.0
## Diseño (ver RingLook.NAMES). "" = el aro celeste.
@export var look_id: String = ""
## Con el diseño, un cartel con su nombre arriba (para la prueba de diseños).
@export var show_label: bool = false

const COLOR := Color(0.25, 0.9, 1.0)
## Para sacar del arco al que está en el agua: hasta dónde busca un lugar libre
## (m) y en cuántas direcciones.
const FREE_SEARCH := 4.0
const FREE_DIRECTIONS := 16

var _ring: MeshInstance3D
var look: RingLook
var _cooldowns: Dictionary = {}
## Dónde estaba cada surfista en el paso anterior: id -> [paso de física,
## punto]. Para ver si cruzó por adentro.
var _last: Dictionary = {}
## Más que esto (m) de un paso al otro no es moverse: lo pusieron en otro lado.
const MAX_STEP := 3.0
var _pulse: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	if look_id != "":
		look = RingLook.make(look_id)
	if look:
		look.ring = self
		if show_label:
			look.label_text = RingLook.NAMES.get(look_id, look_id)
		# El círculo flota más arriba (ver Course): el diseño va al nivel del agua.
		look.position.y = -radius * 0.8
		add_child(look)
		return
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.22
	torus.outer_radius = radius + 0.22
	torus.rings = 32
	torus.ring_segments = 10
	var mat := ToonMaterial.make(COLOR, 0.0)
	mat.emission_enabled = true
	mat.emission = COLOR * 0.6
	torus.material = mat
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	# El toro viene acostado; se para de frente al sentido de la carrera.
	_ring.rotation.x = PI / 2.0
	add_child(_ring)


## Llamado por Course cada frame. Devuelve true si el Rider lo agarró: si está
## en el centro, o si de un paso al otro cruzó el diseño por adentro (por
## cualquier lugar del hueco por donde se pasa sin chocar: ver
## RingLook.opening_has).
func try_collect(rider: Rider, now: float) -> bool:
	var id := rider.get_instance_id()
	var crossed := _crossed_inside(rider, id)
	if _cooldowns.get(id, -100.0) > now:
		return false
	if not crossed and not _in_center(rider):
		return false
	_cooldowns[id] = now + cooldown
	_pulse = 1.0
	if look:
		look.collected()
	rider.add_nitro(rider.stats.ring_nitro)
	rider.trigger_motivation()
	rider.ring_collected.emit()
	return true


## true si está en el centro (cerca del medio, a la altura del círculo).
func _in_center(rider: Rider) -> bool:
	var d := Vector2(rider.position.x - position.x, rider.position.z - position.z).length()
	# Altura del medio del cuerpo sobre el agua (el círculo flota más arriba).
	var body := rider.position.y + RingLook.BODY_MID - (position.y - radius * 0.8)
	var top := look.catch_top if look and look.catch_top > 0.0 else radius * 1.8 + 0.6
	return d <= catch_radius() and body <= top and body >= -radius * 0.2 - 0.6


## true si desde el paso anterior cruzó el plano del diseño (de adelante hacia
## atrás o al revés: en Ida y vuelta se lo pasa en los dos sentidos) por adentro.
func _crossed_inside(rider: Rider, id: int) -> bool:
	if look == null:
		return false
	var frame := Engine.get_physics_frames()
	var here := rider.global_position
	var prev: Array = _last.get(id, [])
	_last[id] = [frame, here]
	return not prev.is_empty() and int(prev[0]) == frame - 1 and passes_through(prev[1], here)


## true si yendo de `from` a `to` (los pies, en el mundo) cruza el plano del
## diseño por adentro (ver RingLook.opening_has).
func passes_through(from: Vector3, to: Vector3) -> bool:
	if look == null or from.distance_to(to) > MAX_STEP:
		return false
	var a := look.to_local(from)
	var b := look.to_local(to)
	if (a.z > 0.0) == (b.z > 0.0):
		return false
	return look.opening_has(a.lerp(b, a.z / (a.z - b.z)))


## Radio (m) del centro por donde se pasa y se agarra la velocidad.
func catch_radius() -> float:
	return look.catch_radius if look and look.catch_radius > 0.0 else radius * 0.95


## true si el Rider choca el diseño (un arco: las patas, los costados o el
## techo, no el centro).
func is_hitting(rider: Rider) -> bool:
	return look != null and look.is_hitting(rider)


## El punto más cercano a `at` (en el plano, a su altura) donde un cuerpo no
## choca nada del arco. Para el que está en el agua: queda contra el borde.
func free_position_near(at: Vector3) -> Vector3:
	if look == null or not look.is_hitting_at(at):
		return at
	var step := 0.1
	var dist := step
	while dist <= FREE_SEARCH:
		for k in FREE_DIRECTIONS:
			var a := TAU * k / FREE_DIRECTIONS
			var p := at + Vector3(cos(a), 0.0, sin(a)) * dist
			if not look.is_hitting_at(p):
				return p
		dist += step
	return at


## Hasta dónde llega lo que se choca (m desde el centro; 0 si no se choca): a
## los costados y a lo largo de la carrera.
func solid_half_width() -> float:
	return look.solid_half_width if look else 0.0


func solid_half_depth() -> float:
	return look.solid_half_depth if look else 0.0


func _process(delta: float) -> void:
	if _ring == null:
		return
	_time += delta
	_pulse = move_toward(_pulse, 0.0, delta * 2.5)
	_ring.scale = Vector3.ONE * (1.0 + 0.25 * _pulse + 0.03 * sin(_time * 3.0))
