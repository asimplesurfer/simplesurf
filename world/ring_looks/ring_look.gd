class_name RingLook
extends Node3D
## Cómo se ve un círculo de nitro (NitroRing) que no es el aro celeste:
## animales que saltan en arco (delfines; en los mapas de hielo, pingüinos) o
## un arco natural (de roca, palmeras o raíz; en los de hielo, de hielo). Lo
## que hace el círculo (el nitro, la motivación, los bots que lo buscan) sigue
## en NitroRing; acá está cómo se ve, el tamaño del centro por donde se pasa
## (`catch_radius`) y, en los arcos, lo que se choca (`is_hitting`: chocarlo
## tira de la tabla).
##
## Se arma de cara a la carrera: el que llega viene desde +Z y sale por -Z (el
## -Z del círculo mira hacia donde va la carrera); X es el costado. El origen
## queda al nivel del agua (el círculo en sí flota más arriba).
##
## Regla de los mapas: sin contorno (el contorno es solo para los personajes).
##
## Todos los mapas (a cualquier hora) usan estos diseños en vez del aro celeste
## (pedido del 2026-11-30): se reparten entre todos (ver `designs_for`) y, por
## ahora, cada uno con un cartel con su nombre, para elegir cuáles quedan. Los
## mini rulos se descartaron (una ola quieta en un mar que se mueve quedaba muy
## mal); el Arco 2 (coral) y el 5 (roca con ventana), también. El aro celeste queda solo en el circuito
## de práctica del modo libre (SandboxWorld).
##
## Cada ambiente tiene los suyos: los mapas de hielo usan solo los de ICE
## (pingüinos y arcos de hielo) y los demás mapas, el resto (ver `ids_for`).

## Los diseños: id -> nombre del cartel.
const NAMES := {
	"delfines1": "Delfines 1", "delfines2": "Delfines 2", "delfines3": "Delfines 3",
	"delfines4": "Delfines 4", "delfines5": "Delfines 5",
	"arco1": "Arco 1", "arco3": "Arco 3", "arco4": "Arco 4",
	"pinguinos1": "Pingüinos 1", "pinguinos2": "Pingüinos 2", "pinguinos3": "Pingüinos 3",
	"hielo1": "Hielo 1", "hielo2": "Hielo 2", "hielo3": "Hielo 3",
}
## Los diseños de los mapas de hielo (ver Course.is_ice).
const ICE := ["pinguinos1", "pinguinos2", "pinguinos3", "hielo1", "hielo2", "hielo3"]
## Cómo se llama cada diseño en el editor de mapas: lo que se ve, en palabras
## (el cartel del juego sigue con NAMES mientras se eligen los diseños).
const DESCRIPTIONS := {
	"delfines1": "Delfines uno tras otro", "delfines2": "Delfines que se cruzan",
	"delfines3": "Manada de delfines", "delfines4": "Delfines rosados",
	"delfines5": "Delfines acróbatas",
	"arco1": "Roca con musgo", "arco3": "Palmeras cruzadas", "arco4": "Raíz retorcida",
	"pinguinos1": "Pingüinos en fila", "pinguinos2": "Pingüinos que se cruzan",
	"pinguinos3": "Colonia de pingüinos",
	"hielo1": "Témpano con hueco", "hielo2": "Losa de hielo caída", "hielo3": "Picos de hielo cruzados",
}
## Mientras se eligen los diseños: un cartel con el nombre arriba de cada uno.
const SHOW_LABELS := true
## Cuánto ocupa cada diseño (m, en el mundo): hasta dónde llega hacia los
## costados desde el centro, y su alto sobre el agua (los delfines, en lo más
## alto del salto). Para que entre donde se pone (ver CourseObstacles); un test
## comprueba que no se quede corto.
const HALF_WIDTH := {
	"delfines1": 6.4, "delfines2": 6.3, "delfines3": 6.3, "delfines4": 5.8, "delfines5": 6.5,
	"arco1": 7.4, "arco3": 10.2, "arco4": 6.0,
	"pinguinos1": 6.0, "pinguinos2": 6.0, "pinguinos3": 6.0,
	"hielo1": 8.8, "hielo2": 9.4, "hielo3": 9.9,
}
const HEIGHT := {
	"delfines1": 6.4, "delfines2": 6.6, "delfines3": 6.5, "delfines4": 5.6, "delfines5": 7.3,
	"arco1": 8.9, "arco3": 15.0, "arco4": 8.3,
	"pinguinos1": 6.0, "pinguinos2": 6.2, "pinguinos3": 6.0,
	"hielo1": 10.6, "hielo2": 12.2, "hielo3": 13.1,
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
## En los diseños que no se chocan, hasta dónde a cada costado (m, en el mundo,
## desde el centro) cuenta como pasar por adentro (los delfines: todo lo que
## queda debajo del salto). 0: el centro (`catch_radius`). En los que se
## chocan sale de lo que se choca (ver `opening_has`).
var open_half_width: float = 0.0

## Lo que se choca, en coordenadas propias (sin la escala): esferas, cápsulas
## y elipsoides.
var _solids: Array[Dictionary] = []
## El cuerpo del surfista: puntos a estas alturas sobre la tabla, con este radio (m).
const BODY_HEIGHTS := [0.35, 1.0, 1.6]
const BODY_RADIUS := 0.35
## El medio del cuerpo (m sobre la tabla): hasta `catch_top`.
const BODY_MID := 0.9
## Desde abajo, lo que se choca es más chico que lo que se ve (m): saltando por
## adentro del arco, el techo perdona (como en los juegos, donde lo que choca es
## un poco más chico que el dibujo). De costado y desde arriba, como se ve.
## Cuenta como "desde abajo" si lo que toca está mayormente arriba (ver `_from_below`).
const ROOF_GIVE := 0.5
## Cayendo sobre el arco: hasta cuánto (m) se lo puede subir para dejarlo
## arriba de lo que choca (ver `top_above`).
const LAND_LIFT := 1.2
## Paso (m) con el que se busca qué hay a los costados y arriba (ver
## `_solid_toward`).
const OPEN_STEP := 0.1
## El centro se achica esto (m) para no agarrar la velocidad rozando una pata,
## y no pasa de MAX_CATCH (m; en un arco muy ancho, igual hay que apuntar).
const CATCH_MARGIN := 0.1
const MAX_CATCH := 3.0

var _time: float = 0.0
## Partículas despiertas (se apagan solas: quietas no se dibujan, que en el
## navegador cuesta aunque no tengan nada): nodo -> segundos que les quedan.
var _awake: Dictionary = {}
## Las despiertas que se borran al terminar (las de agarrar el círculo), en
## vez de volver a dormirse. Las borra el propio diseño, en su _process: así
## se frenan con la pausa. (Antes las borraba un temporizador del árbol, que
## sigue corriendo en pausa: al pausar justo después de agarrar un círculo, se
## borraban mientras seguían anotadas acá y el diseño usaba un nodo borrado en
## cada cuadro; en el navegador eso trababa todo el juego.)
var _dispose: Dictionary = {}


## true si el diseño `id` se choca (un arco): ver RingArchLook y RingIceArchLook.
static func design_is_solid(id: String) -> bool:
	return id.begins_with("arco") or id.begins_with("hielo")


## true si el diseño `id` es de los mapas de hielo.
static func design_is_ice(id: String) -> bool:
	return ICE.has(id)


## Los diseños del ambiente de esta pista, en el orden de NAMES: en un mapa de
## hielo, los de ICE; en los demás, el resto.
static func ids_for(course: Course) -> Array[String]:
	var ice := course != null and course.is_ice()
	var out: Array[String] = []
	for id: String in NAMES:
		if design_is_ice(id) == ice:
			out.append(id)
	return out


## El diseño `id` (null si no existe).
static func make(id: String) -> RingLook:
	var look: RingLook = null
	if id.begins_with("delfines"):
		look = RingDolphinLook.new()
	elif id.begins_with("arco"):
		look = RingArchLook.new()
	elif id.begins_with("pinguinos"):
		look = RingPenguinLook.new()
	elif id.begins_with("hielo"):
		look = RingIceArchLook.new()
	if look == null:
		return null
	look.variant = clampi(int(id.right(1)), 1, 5)
	look.name = id.capitalize().replace(" ", "")
	return look


## El reparto de diseños para los círculos de esta pista: todos los de su
## ambiente salen (si hay lugar) y, si hay más círculos que diseños, se
## repiten. Siempre el mismo para el mismo mapa (los corredores aprenden la
## pista y la contrarreloj se puede comparar); cada mapa, el suyo.
static func designs_for(course: Course, count: int = 0) -> Array[String]:
	var out: Array[String] = []
	var ids := ids_for(course)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.layout_seed, course.map.id if course.map else ""])
	while out.size() < maxi(count, ids.size()):
		var round: Array[String] = ids.duplicate()
		_shuffle(round, rng)
		out.append_array(round)
	return out.slice(0, maxi(count, ids.size()))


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
	for p in _awake.keys():
		if not is_instance_valid(p):
			_awake.erase(p)
			_dispose.erase(p)
			continue
		var node := p as CPUParticles3D
		if node.emitting and not node.one_shot:
			continue
		_awake[p] -= delta
		if _awake[p] <= 0.0:
			_awake.erase(p)
			if _dispose.has(p):
				_dispose.erase(p)
				node.queue_free()
			else:
				node.visible = false
	animate(delta)


## Prende unas partículas (que arrancan dormidas: ver `particles`). Se vuelven
## a dormir solas cuando terminan; con `dispose`, en vez de dormirse se borran
## (las que se arman para una sola vez, como el chapuzón de agarrar el círculo).
func wake(p: CPUParticles3D, from_start: bool = true, dispose: bool = false) -> void:
	p.visible = true
	if from_start:
		p.restart()
	p.emitting = true
	_awake[p] = p.lifetime + 0.2
	if dispose:
		_dispose[p] = true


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
	wake(burst, true, true)


## Una ola grande llegó al arco (avanzando hacia `dir`, de `amplitude` m) y se
## deshace contra él: espuma que salpica hacia arriba contra la cara del arco
## que mira a la ola, a lo ancho del arco, más alta cuanto más grande la ola.
func wave_splash(dir: Vector2, amplitude: float) -> void:
	if solid_half_width <= 0.0 or dir.length() < 0.1:
		return
	var d := dir.normalized()
	var fwd := Vector3(d.x, 0.0, d.y)
	var across := Vector3(-d.y, 0.0, d.x)
	var base := Vector3(global_position.x, global_position.y, global_position.z) - fwd * solid_half_depth
	var place := Transform3D(Basis(across, Vector3.UP, fwd), base + Vector3.UP * 0.3)
	var k := clampf(amplitude / 4.0, 0.3, 1.5)
	# Gotas que saltan contra el arco y caen.
	var drops := particles(int(70 * k) + 30, 1.4, 0.45, Color(0.95, 0.99, 1.0))
	drops.top_level = true
	drops.global_transform = place
	drops.one_shot = true
	drops.explosiveness = 0.75
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(solid_half_width * 0.85, 0.3, 0.6)
	drops.direction = Vector3(0.0, 1.0, -0.35)
	drops.spread = 25.0
	drops.initial_velocity_min = 5.0 * k + 3.0
	drops.initial_velocity_max = 9.0 * k + 4.0
	drops.gravity = Vector3(0.0, -14.0, 0.0)
	wake(drops, true, true)
	# Espuma blanca (bruma) que sube y se deshace.
	var foam := WaterFx.soft_particles(int(36 * k) + 14, 1.8, 2.4)
	add_child(foam)
	foam.top_level = true
	foam.global_transform = place
	foam.one_shot = true
	foam.explosiveness = 0.6
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(solid_half_width * 0.9, 0.4, 0.8)
	foam.direction = Vector3(0.0, 1.0, -0.2)
	foam.spread = 30.0
	foam.initial_velocity_min = 3.0 * k + 1.5
	foam.initial_velocity_max = 6.0 * k + 2.0
	foam.gravity = Vector3(0.0, -6.0, 0.0)
	wake(foam, true, true)


## Partículas simples (bolitas que se achican al final), en el mundo.
## Arrancan dormidas (sin dibujarse): se prenden con `wake`.
func particles(amount: int, lifetime: float, size: float, color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.visible = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.5
	mesh.height = size
	mesh.radial_segments = 6
	mesh.rings = 3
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


func is_solid() -> bool:
	return not _solids.is_empty()


## true si el surfista choca algo (no el centro por donde se pasa).
func is_hitting(rider: Rider) -> bool:
	return is_hitting_at(rider.global_position)


## true si un cuerpo parado en `at` (al nivel de sus pies) choca algo.
func is_hitting_at(at: Vector3) -> bool:
	if _solids.is_empty():
		return false
	var flat := Vector2(at.x - global_position.x, at.z - global_position.z)
	if flat.length() > maxf(solid_half_width, solid_half_depth) + 1.0:
		return false
	return _body_hits(to_local(at))


## true si el punto `p` (coordenadas propias) está a menos de `pad` de algo que
## se choca. Lo que le queda arriba (lo toca desde abajo) choca `roof_give` m
## (en el mundo) más chico.
func _inside(p: Vector3, pad: float, roof_give: float = ROOF_GIVE) -> bool:
	var give := roof_give / look_scale
	for sh in _solids:
		match sh.kind:
			"sphere":
				var to: Vector3 = sh.c - p
				if to.length() < sh.r + pad - give * _from_below(to):
					return true
			"capsule":
				var q := Geometry3D.get_closest_point_to_segment(p, sh.a, sh.b)
				if p.distance_to(q) < sh.r + pad - give * _from_below(q - p):
					return true
			"ellipsoid":
				var pe: float = pad - give * _from_below(sh.c - p)
				if ((p - sh.c) / (sh.size + Vector3.ONE * pe)).length() < 1.0:
					return true
	return false


## Cuánto se lo toca desde abajo (0..1) si lo que se choca está hacia `to`:
## 1 si está justo arriba, 0 de costado o abajo.
static func _from_below(to: Vector3) -> float:
	var d := to.length()
	if d < 0.0001:
		return 0.0
	return smoothstep(0.5, 0.9, to.y / d)


## true si un cuerpo con los pies en `feet` (coordenadas propias) choca algo.
func _body_hits(feet: Vector3, roof_give: float = ROOF_GIVE) -> bool:
	var pad := BODY_RADIUS / look_scale
	for h in BODY_HEIGHTS:
		if _inside(feet + Vector3.UP * h / look_scale, pad, roof_give):
			return true
	return false


## true si un cuerpo con los pies en `c` (coordenadas propias, al cruzar el
## plano del medio: z = 0) está pasando por adentro. En los que se chocan:
## adentro del arco, con algo que se choca a la izquierda, a la derecha y
## arriba (las patas y el techo, tengan la forma que tengan). Por dónde se puede
## pasar sin chocar lo decide el choque (con la misma forma): acá solo se mira
## que sea adentro. En los demás: hasta `open_half_width` a cada costado y con
## el medio del cuerpo hasta `catch_top`.
func opening_has(c: Vector3) -> bool:
	var feet := c.y * look_scale
	if feet < -1.5:
		return false
	if _solids.is_empty():
		var half := open_half_width if open_half_width > 0.0 else catch_radius
		return half > 0.0 and absf(c.x) * look_scale <= half and (catch_top <= 0.0 or feet + BODY_MID <= catch_top)
	for dir in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP]:
		if not _solid_toward(c, dir):
			return false
	return true


## true si, desde un cuerpo con los pies en `c` (coordenadas propias), hacia
## `dir` hay algo que se choca (a lo sumo a OPEN_SCAN m).
func _solid_toward(c: Vector3, dir: Vector3) -> bool:
	var d := OPEN_STEP
	while d <= OPEN_SCAN:
		if _body_hits(c + dir * d / look_scale):
			return true
		d += OPEN_STEP * 2.0
	return false


## Hasta dónde se busca a los costados y arriba (m; ver _solid_toward).
const OPEN_SCAN := 16.0


## Cayendo sobre el arco: la altura (m, en el mundo) a la que hay que subir un
## cuerpo parado en `at` para que no choque (hasta LAND_LIFT m): queda arriba de
## lo que tocó. NAN si subiéndolo igual choca (no lo tocó desde arriba: le
## pegó de costado o desde abajo).
func top_above(at: Vector3) -> float:
	var k := 1
	while k * 0.1 <= LAND_LIFT + 0.001:
		var up := at + Vector3.UP * 0.1 * k
		if not is_hitting_at(up):
			return up.y
		k += 1
	return NAN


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
		x += 0.1
	catch_radius = clampf(free * look_scale - CATCH_MARGIN, 1.0, MAX_CATCH)
	# El techo del hueco, en el medio.
	var y := 0.0
	var roof := 0.0
	while y < 30.0 and roof == 0.0:
		for z in [-0.6, 0.0, 0.6]:
			if _inside(Vector3(0.0, y, z), pad):
				roof = y
		y += 0.2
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
