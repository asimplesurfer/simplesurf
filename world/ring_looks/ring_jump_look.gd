class_name RingJumpLook
extends RingLook
## Animales que saltan en arco por arriba del lugar por donde se pasa (cruzan
## la pista de costado: el que llega los ve de perfil). Lo comparten los
## delfines (RingDolphinLook) y los pingüinos de los mapas de hielo
## (RingPenguinLook): cada uno pone su animal y arma sus saltos (`add_jump`).
##
## Cada salto sale del agua y vuelve a entrar con un chapuzón; abajo del agua
## no se ven. Para que se sienta que hay que pasar por adentro: saltos grandes
## (el centro por donde se pasa es más ancho que el del aro), varios animales
## que se turnan (casi siempre hay uno en el aire) y cada uno con su estela de
## rocío atrás, que lo sigue por el arco, y gotas que caen de la cola. La
## estela se corta antes de llegar a otro animal: nunca atraviesa a nadie (ver
## `_fit_trail`).
## Sin contorno (regla de los mapas: el contorno es solo para los personajes).
##
## En un mismo arco, los animales se turnan: uno sale cuando el anterior ya
## está cayendo (así siempre hay uno en el aire, con lugar para su estela).
## Los que saltan a la vez van en arcos separados (unos 2 m).

## Cuánto bajo el agua empieza y termina cada salto (m).
const DEPTH := 0.8
## Media distancia de punta a punta de un salto (m) y radio del centro por
## donde se pasa (m; el del aro es 1.8).
const SPAN := 4.8
const CATCH := 2.6
## Estela: largo máximo (en partes del arco), desde dónde empieza (detrás del
## cuerpo) y a cuántos metros de otro animal se corta.
const TRAIL_MAX := 0.45
const TRAIL_FROM := 0.06
const TRAIL_CLEAR := 1.5
const TRAIL_SHADER := preload("res://world/ring_looks/dolphin_trail.gdshader")


## Un salto: de `from` a `to` (al nivel del agua), con la panza a `height` m.
class Jump:
	var node: MeshInstance3D
	## Tamaño del animal (escala de su malla) y a cuántos metros del centro,
	## hacia atrás, le queda la cola (de ahí caen las gotas).
	var size: float = 1.0
	var tail: float = 1.0
	var from: Vector3
	var to: Vector3
	var height: float
	## Segundos en el aire y debajo del agua (vuelve a empezar).
	var air: float
	var under: float
	## Desfase (s).
	var offset: float
	## Ida y vuelta (cada salto al revés que el anterior).
	var back_and_forth: bool = true
	## Vueltas que gira en el aire (sobre su largo).
	var spins: float = 0.0
	var splash_out: CPUParticles3D
	var splash_in: CPUParticles3D
	## La estela (el arco del salto) y las gotas de la cola.
	var trail: ShaderMaterial
	## (La malla de la estela: sin estela no se dibuja.)
	var trail_mesh: MeshInstance3D
	var drops: CPUParticles3D
	## Dónde está en el arco (0..1 de `from` a `to`; más de 1 o menos de 0:
	## abajo del agua) y para qué lado va.
	var head: float = -10.0
	var dir: float = 1.0
	var was_up: bool = false
	var last_u: float = 0.0
	var last_cycle: int = -1


## Cómo se llama cada animal (el nodo) y el radio de su estela (m). Lo pone
## cada diseño antes de armar los saltos.
var animal_name: String = "Animal"
var trail_radius: float = 0.32

var _jumps: Array[Jump] = []


## Suma un salto: el animal `mesh` (mira hacia -Z, con la panza abajo y el
## centro del cuerpo en el origen), agrandado `size` veces, salta de `from` a
## `to` (al nivel del agua) con la panza a `height` m; `air` segundos en el
## aire, `under` abajo del agua, y arranca `offset` segundos después. `tail`:
## a cuántos metros del centro le queda la cola (ya agrandado).
func add_jump(mesh: Mesh, size: float, tail: float, from: Vector3, to: Vector3, height: float, air: float, under: float,
		offset: float) -> Jump:
	var j := Jump.new()
	j.from = from
	j.to = to
	j.height = height
	j.air = air
	j.under = under
	j.offset = offset
	j.size = size
	j.tail = tail
	j.back_and_forth = false
	j.node = MeshInstance3D.new()
	j.node.name = "%s%d" % [animal_name, _jumps.size()]
	j.node.mesh = mesh
	add_child(j.node)
	j.splash_out = _splash()
	j.splash_in = _splash()
	j.trail = _trail(j)
	j.trail_mesh = get_child(get_child_count() - 1) as MeshInstance3D
	# Gotas que caen de la cola (quedan en el aire, atrás: la estela).
	j.drops = particles(20, 0.9, 0.2, Color(0.93, 0.98, 1.0))
	j.drops.name = "Drops%d" % _jumps.size()
	j.drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	j.drops.emission_sphere_radius = 0.25
	j.drops.direction = Vector3.DOWN
	j.drops.spread = 40.0
	j.drops.initial_velocity_min = 0.2
	j.drops.initial_velocity_max = 1.0
	j.drops.gravity = Vector3(0.0, -7.0, 0.0)
	j.drops.emitting = false
	_jumps.append(j)
	# Pasar por adentro: todo lo que queda debajo de los saltos (de donde salen
	# a donde entran, el más corto), con el cuerpo entero adentro.
	var span := INF
	for each in _jumps:
		span = minf(span, minf(absf(each.from.x), absf(each.to.x)))
	open_half_width = (span - BODY_RADIUS) * look_scale
	return j


## El arco del salto: un tubo finito por donde pasa el animal, pintado con la
## estela (dolphin_trail.gdshader).
func _trail(j: Jump) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL_SHADER
	var pts: Array[Vector3] = []
	var segs := 48
	for i in segs + 1:
		pts.append(_arc_point(j.from, j.to, j.height, float(i) / segs))
	var sides := 6
	var radius := trail_radius
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i in pts.size():
		var t := (pts[mini(i + 1, segs)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm := Vector3.FORWARD.cross(t).normalized()
		var bin := t.cross(nrm).normalized()
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			ring.append(pts[i] + (nrm * cos(a) + bin * sin(a)) * radius)
		rings.append(ring)
	for i in segs:
		for k in sides:
			var k2 := (k + 1) % sides
			var quad_pts: Array = [rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k], rings[i + 1][k2], rings[i][k2]]
			var uvs := [Vector2(float(i) / segs, k), Vector2(float(i + 1) / segs, k), Vector2(float(i + 1) / segs, k + 1),
				Vector2(float(i) / segs, k), Vector2(float(i + 1) / segs, k + 1), Vector2(float(i) / segs, k + 1)]
			for n in 6:
				st.set_uv(uvs[n])
				st.add_vertex(quad_pts[n])
	st.generate_normals()
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Trail%d" % _jumps.size()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mat


## Punto del salto de `a` a `b` (con la panza a `height` m) en `u` (0..1).
static func _arc_point(a: Vector3, b: Vector3, height: float, u: float) -> Vector3:
	var rise := height + DEPTH
	return a.lerp(b, u) + Vector3.UP * (-DEPTH + rise * 4.0 * u * (1.0 - u))


func animate(_delta: float) -> void:
	for j in _jumps:
		_place(j)
	for j in _jumps:
		_fit_trail(j)


## La estela, del largo justo: desde atrás del animal hacia atrás por el arco,
## hasta TRAIL_MAX o hasta antes de llegar a otro animal que esté en el aire.
func _fit_trail(j: Jump) -> void:
	var length := TRAIL_MAX
	var back := TRAIL_FROM
	while back < TRAIL_MAX and length == TRAIL_MAX:
		var u := j.head - back * j.dir
		if u >= 0.0 and u <= 1.0:
			var p := _arc_point(j.from, j.to, j.height, u)
			for o in _jumps:
				if o != j and o.node.visible and p.distance_to(o.node.position) < TRAIL_CLEAR:
					length = maxf(back - TRAIL_FROM, 0.0)
					break
		back += 0.02
	j.trail.set_shader_parameter("tail_len", length)
	# Se dibuja solo si queda algo de estela sobre el arco (si no, en el
	# navegador cuesta igual, aunque sea transparente).
	var lo := minf(j.head, j.head - j.dir * length)
	var hi := maxf(j.head, j.head - j.dir * length)
	j.trail_mesh.visible = length > 0.01 and hi > 0.0 and lo < 1.0


func _place(j: Jump) -> void:
	var period := j.air + j.under
	var t := _time + j.offset
	var cycle := int(floor(t / period))
	var local := t - cycle * period
	var a := j.from
	var b := j.to
	var reverse := j.back_and_forth and cycle % 2 == 1
	if reverse:
		a = j.to
		b = j.from
	var u := local / j.air
	# La estela sigue al animal (y después del chapuzón se termina de apagar).
	j.head = 1.0 - u if reverse else u
	j.dir = -1.0 if reverse else 1.0
	j.trail.set_shader_parameter("head", j.head)
	j.trail.set_shader_parameter("forward", j.dir)
	if local > j.air:
		j.node.visible = false
		j.drops.emitting = false
		j.was_up = false
		j.last_u = u
		j.last_cycle = cycle
		return
	var rise := j.height + DEPTH
	var p := _arc_point(a, b, j.height, u)
	var vel := (b - a) + Vector3.UP * rise * 4.0 * (1.0 - 2.0 * u)
	j.node.visible = true
	var basis := Basis.looking_at(vel.normalized(), Vector3.UP)
	if j.spins != 0.0:
		basis = basis * Basis(Vector3(0, 0, 1), TAU * j.spins * smoothstep(0.15, 0.85, u))
	j.node.transform = Transform3D(basis.scaled(Vector3.ONE * j.size), p)
	# Las gotas salen de la cola mientras está fuera del agua.
	j.drops.position = p + basis * Vector3(0.0, 0.0, j.tail)
	# Chapuzones al salir y al entrar (donde el arco cruza el agua).
	var cross := 0.5 * (1.0 - sqrt(maxf(1.0 - DEPTH / rise, 0.0)))
	var emit := u > cross and u < 1.0 - cross
	if emit and not j.drops.emitting:
		wake(j.drops, false)
	elif not emit:
		j.drops.emitting = false
	if not j.was_up and u >= cross and u < 0.5:
		j.splash_out.position = a.lerp(b, cross)
		wake(j.splash_out)
	if j.last_cycle == cycle and j.last_u < 1.0 - cross and u >= 1.0 - cross:
		j.splash_in.position = a.lerp(b, 1.0 - cross)
		wake(j.splash_in)
	j.was_up = u >= cross
	j.last_u = u
	j.last_cycle = cycle


func _splash() -> CPUParticles3D:
	var s := particles(26, 0.8, 0.32, Color(0.95, 0.99, 1.0))
	s.local_coords = true
	s.one_shot = true
	s.explosiveness = 0.85
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	s.emission_sphere_radius = 0.45
	s.direction = Vector3.UP
	s.spread = 30.0
	s.initial_velocity_min = 3.0
	s.initial_velocity_max = 6.0
	s.gravity = Vector3(0.0, -12.0, 0.0)
	s.emitting = false
	return s
