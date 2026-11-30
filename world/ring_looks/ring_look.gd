class_name RingLook
extends Node3D
## Cómo se ve un círculo de nitro (NitroRing) que no es el aro celeste:
## delfines que saltan en arco o un arco natural. Lo que hace el círculo (el
## nitro, la motivación, los bots que lo buscan) sigue en NitroRing; acá está
## cómo se ve, el tamaño del centro por donde se pasa (`catch_radius`) y, en
## los arcos, lo que se choca (`is_hitting`: chocarlo tira de la tabla).
##
## Se arma de cara a la carrera: el que llega viene desde +Z y sale por -Z (el
## -Z del círculo mira hacia donde va la carrera); X es el costado. El origen
## queda al nivel del agua (el círculo en sí flota más arriba).
##
## Regla de los mapas: sin contorno (el contorno es solo para los personajes).
##
## PRUEBA (pedido del 2026-11-30): en el mapa Tropical de día los círculos se
## reparten al azar entre todos los diseños, cada uno con un cartel con su
## nombre, para elegir cuál queda (ver `preview_for`). Los mini rulos se
## descartaron (una ola quieta en un mar que se mueve quedaba muy mal).

## Los diseños: id -> nombre del cartel.
const NAMES := {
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
## Tamaño (los arcos, un poco más grandes que como se arman).
var look_scale: float = 1.0
## Radio (m, en el mundo) del centro por donde se pasa y se agarra la
## velocidad. 0: el de NitroRing. Con lo que se choca, sale solo (ver
## `_finish_solids`): todo el hueco por donde se pasa sin chocar.
var catch_radius: float = 0.0
## Hasta qué altura (m sobre el agua, el medio del cuerpo) se agarra la
## velocidad pasando por el centro. 0: la de NitroRing. Con lo que se choca,
## sale sola: hasta el techo del hueco (más alto, igual se chocaría).
var catch_top: float = 0.0
## Hasta dónde llega lo que se choca (m, en el mundo, desde el centro): a los
## costados y hacia adelante y atrás. 0: no se choca.
var solid_half_width: float = 0.0
var solid_half_depth: float = 0.0

## Lo que se choca, en coordenadas propias (sin la escala): esferas, cápsulas,
## elipsoides y perfiles (un contorno de frente con un espesor).
var _solids: Array[Dictionary] = []
## El cuerpo del surfista: puntos a estas alturas sobre la tabla, con este radio (m).
const BODY_HEIGHTS := [0.35, 1.0, 1.6]
const BODY_RADIUS := 0.35
## El centro se achica esto (m) para no agarrar la velocidad rozando una pata,
## y no pasa de MAX_CATCH (m; en un arco muy ancho, igual hay que apuntar).
const CATCH_MARGIN := 0.1
const MAX_CATCH := 3.0

var _time: float = 0.0


## El diseño `id` (null si no existe).
static func make(id: String) -> RingLook:
	var look: RingLook = null
	if id.begins_with("delfines"):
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
## Todos salen una vez; si hay más círculos que diseños, los que sobran se
## repiten al azar.
static func preview_for(course: Course, count: int = 0) -> Array[String]:
	var out: Array[String] = []
	if course.map == null or course.map.id != "tropical":
		return out
	if course.time_of_day != GameSettings.TimeOfDay.DAY:
		return out
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	while out.size() < maxi(count, NAMES.size()):
		var round: Array[String] = []
		for id in NAMES:
			round.append(id)
		_shuffle(round, rng)
		out.append_array(round)
	return out.slice(0, maxi(count, NAMES.size()))


static func _shuffle(list: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := list[i]
		list[i] = list[j]
		list[j] = t


func _ready() -> void:
	build()
	if anchored and ring:
		# Queda donde está el círculo con el agua quieta (el círculo después
		# sube y baja con las olas; esto no).
		top_level = true
		global_transform = ring.global_transform
	scale = Vector3.ONE * look_scale
	_finish_solids()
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


## Una parte de malla con color por vértice y el sombreado de dibujo del juego
## (sin contorno: es del mapa, no un personaje).
static func vertex_color_material() -> StandardMaterial3D:
	var m := ToonMaterial.make(Color.WHITE, 0.0)
	m.vertex_color_use_as_albedo = true
	return m


# --- Lo que se choca ----------------------------------------------------------

func add_sphere(c: Vector3, r: float) -> void:
	_solids.append({"kind": "sphere", "c": c, "r": r})


func add_capsule(a: Vector3, b: Vector3, r: float) -> void:
	_solids.append({"kind": "capsule", "a": a, "b": b, "r": r})


## Un tubo (puntos y radios, como los de las mallas): una cápsula por tramo.
func add_tube(pts: Array, radii: Array) -> void:
	for i in pts.size() - 1:
		var r0: float = radii[mini(i, radii.size() - 1)]
		var r1: float = radii[mini(i + 1, radii.size() - 1)]
		add_capsule(pts[i], pts[i + 1], maxf(r0, r1))


func add_ellipsoid(c: Vector3, size: Vector3) -> void:
	_solids.append({"kind": "ellipsoid", "c": c, "size": size})


## Un contorno de frente (en X, Y) con espesor `half_depth` para adelante y atrás.
func add_profile(poly: PackedVector2Array, half_depth: float) -> void:
	_solids.append({"kind": "profile", "poly": poly, "half": half_depth})


func is_solid() -> bool:
	return not _solids.is_empty()


## true si el surfista choca algo (no el centro por donde se pasa).
func is_hitting(rider: Rider) -> bool:
	if _solids.is_empty():
		return false
	var at := rider.global_position
	var flat := Vector2(at.x - global_position.x, at.z - global_position.z)
	if flat.length() > maxf(solid_half_width, solid_half_depth) + 1.0:
		return false
	var pad := BODY_RADIUS / look_scale
	for h in BODY_HEIGHTS:
		if _inside(to_local(at + Vector3.UP * h), pad):
			return true
	return false


## true si el punto `p` (coordenadas propias) está a menos de `pad` de algo que se choca.
func _inside(p: Vector3, pad: float) -> bool:
	for sh in _solids:
		match sh.kind:
			"sphere":
				if p.distance_to(sh.c) < sh.r + pad:
					return true
			"capsule":
				if p.distance_to(Geometry3D.get_closest_point_to_segment(p, sh.a, sh.b)) < sh.r + pad:
					return true
			"ellipsoid":
				if ((p - sh.c) / (sh.size + Vector3.ONE * pad)).length() < 1.0:
					return true
			"profile":
				if absf(p.z) < sh.half + pad:
					var q := Vector2(p.x, p.y)
					if Geometry2D.is_point_in_polygon(q, sh.poly) or _distance_to_poly(q, sh.poly) < pad:
						return true
	return false


static func _distance_to_poly(q: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, q.distance_to(c))
	return best


## Con lo que se choca ya puesto: hasta dónde llega y el centro por donde se
## pasa sin chocar (lo más ancho que entra el cuerpo, de los dos lados, a la
## altura del agua y un poco más arriba).
func _finish_solids() -> void:
	if _solids.is_empty():
		return
	var reach_x := 0.0
	var reach_z := 0.0
	for sh in _solids:
		var pts: Array = []
		var r := 0.0
		match sh.kind:
			"sphere":
				pts = [sh.c]
				r = sh.r
			"capsule":
				pts = [sh.a, sh.b]
				r = sh.r
			"ellipsoid":
				pts = [sh.c + sh.size, sh.c - sh.size]
			"profile":
				for v in sh.poly:
					pts.append(Vector3(v.x, v.y, sh.half))
		for v in pts:
			reach_x = maxf(reach_x, absf((v as Vector3).x) + r)
			reach_z = maxf(reach_z, absf((v as Vector3).z) + r)
	solid_half_width = reach_x * look_scale
	solid_half_depth = reach_z * look_scale
	var pad := BODY_RADIUS / look_scale
	var free := 0.0
	var x := 0.0
	while x < reach_x:
		var clear := true
		for side in [-1.0, 1.0]:
			for h in BODY_HEIGHTS:
				for z in [-0.6, 0.0, 0.6]:
					if _inside(Vector3(side * x, h / look_scale, z), pad):
						clear = false
		if not clear:
			break
		free = x
		x += 0.05
	catch_radius = clampf(free * look_scale - CATCH_MARGIN, 1.0, MAX_CATCH)
	# El techo del hueco, en el medio.
	var y := 0.0
	var roof := 0.0
	while y < 30.0 and roof == 0.0:
		for z in [-0.6, 0.0, 0.6]:
			if _inside(Vector3(0.0, y, z), pad):
				roof = y
		y += 0.1
	catch_top = roof * look_scale if roof > 0.0 else 0.0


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
