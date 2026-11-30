class_name RingLook
extends Node3D
## Cómo se ve un círculo de nitro (NitroRing) que no es el aro celeste: un
## mini rulo de agua, delfines que saltan en arco o un arco natural. Solo es lo
## que se ve: lo que hace el círculo (dónde se agarra, el nitro, los bots que lo
## buscan) sigue en NitroRing.
##
## Se arma de cara a la carrera: el que llega viene desde +Z y sale por -Z (el
## -Z del círculo mira hacia donde va la carrera); X es el costado. El origen
## queda al nivel del agua (el círculo en sí flota más arriba).
##
## PRUEBA (pedido del 2026-11-30): en el mapa Tropical de día los círculos se
## reparten al azar entre todos los diseños (5 de cada uno), cada uno con un
## cartel con su nombre, para elegir cuál queda (ver `preview_for`).

## Los diseños: id -> nombre del cartel.
const NAMES := {
	"rulo1": "Rulo 1", "rulo2": "Rulo 2", "rulo3": "Rulo 3", "rulo4": "Rulo 4", "rulo5": "Rulo 5",
	"delfines1": "Delfines 1", "delfines2": "Delfines 2", "delfines3": "Delfines 3",
	"delfines4": "Delfines 4", "delfines5": "Delfines 5",
	"arco1": "Arco 1", "arco2": "Arco 2", "arco3": "Arco 3", "arco4": "Arco 4", "arco5": "Arco 5",
}

var ring: NitroRing
## Qué diseño de la familia (1..5).
var variant: int = 1
## true: queda quieto aunque el agua suba y baje (un arco de roca). false:
## sube y baja con el agua (la ola, los delfines).
var anchored: bool = false
## Altura (m sobre el agua) del cartel con el nombre.
var label_height: float = 6.0
## Texto del cartel ("" = sin cartel).
var label_text: String = ""

var _time: float = 0.0


## El diseño `id` (null si no existe).
static func make(id: String) -> RingLook:
	var look: RingLook = null
	if id.begins_with("rulo"):
		look = RingWaveLook.new()
	elif id.begins_with("delfines"):
		look = RingDolphinLook.new()
	elif id.begins_with("arco"):
		look = RingArchLook.new()
	if look == null:
		return null
	look.variant = clampi(int(id.right(1)), 1, 5)
	look.name = id.capitalize().replace(" ", "")
	return look


## Los diseños para los círculos de esta pista, en orden al azar (vacío: el
## aro celeste de siempre). Por ahora solo en Tropical de día (la prueba).
static func preview_for(course: Course) -> Array[String]:
	var out: Array[String] = []
	if course.map == null or course.map.id != "tropical":
		return out
	if course.time_of_day != GameSettings.TimeOfDay.DAY:
		return out
	for id in NAMES:
		out.append(id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := out[i]
		out[i] = out[j]
		out[j] = t
	return out


func _ready() -> void:
	build()
	if anchored and ring:
		# Queda donde está el círculo con el agua quieta (el círculo después
		# sube y baja con las olas; esto no).
		top_level = true
		global_transform = ring.global_transform
	if label_text != "":
		_add_label()


func _process(delta: float) -> void:
	_time += delta
	animate(delta)


## Arma todo (lo hace cada diseño).
func build() -> void:
	pass


## Cada frame (lo que se mueve).
func animate(_delta: float) -> void:
	pass


## Alguien lo agarró: un chapuzón de gotas (y lo que agregue cada diseño).
func collected() -> void:
	var burst := particles(60, 0.8, 0.22, Color(0.95, 0.99, 1.0))
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 1.2
	burst.direction = Vector3.UP
	burst.spread = 70.0
	burst.initial_velocity_min = 4.0
	burst.initial_velocity_max = 8.0
	burst.gravity = Vector3(0.0, -12.0, 0.0)
	burst.position = Vector3(0.0, 0.8, 0.0)
	burst.emitting = true
	get_tree().create_timer(1.2).timeout.connect(burst.queue_free)


## Partículas simples (bolitas que se achican al final), en el mundo.
func particles(amount: int, lifetime: float, size: float, color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.5
	mesh.height = size
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	p.mesh = mesh
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.6))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	add_child(p)
	return p


## Un triángulo con la cara hacia `out` (Godot dibuja la cara de adelante con
## los puntos en sentido horario: si están al revés, se dan vuelta).
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, out: Vector3) -> void:
	if (a - c).cross(a - b).dot(out) < 0.0:
		var t := b
		b = c
		c = t
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


## Un cuadrilátero (a, b, c, d en vuelta) con la cara hacia afuera de `center`.
static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, center: Vector3) -> void:
	var out := (a + b + c + d) * 0.25 - center
	tri(st, a, b, c, col, out)
	tri(st, a, c, d, col, out)


## Una parte de malla con color por vértice y el sombreado de dibujo del juego.
static func vertex_color_material(outline: float = 0.03) -> StandardMaterial3D:
	var m := ToonMaterial.make(Color.WHITE, outline)
	m.vertex_color_use_as_albedo = true
	return m


func _add_label() -> void:
	var label := Label3D.new()
	label.name = "Label"
	label.text = label_text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 96
	label.outline_size = 24
	label.pixel_size = 0.012
	label.modulate = Color(1.0, 0.95, 0.55)
	label.outline_modulate = Color(0.05, 0.05, 0.1)
	label.position = Vector3(0.0, label_height, 0.0)
	# (Sin letra propia: usa la del juego, que GameFont pone por defecto.)
	add_child(label)
