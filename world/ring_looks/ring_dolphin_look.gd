class_name RingDolphinLook
extends RingLook
## Delfines que saltan en arco por arriba del lugar por donde se pasa (cruzan
## la pista de costado: el que llega los ve de perfil). Cada salto sale del
## agua y vuelve a entrar con un chapuzón; abajo del agua no se ven.
## Para que se sienta que hay que pasar por adentro: saltos grandes (el centro
## por donde se pasa es más ancho que el del aro), varios delfines que se
## turnan (casi siempre hay uno en el aire) y cada uno con su estela de rocío
## atrás, que lo sigue por el arco y gotas que caen de la cola. La estela se
## corta antes de llegar a otro delfín: nunca atraviesa a nadie (ver
## `_fit_trail`).
## Sin contorno (regla de los mapas: el contorno es solo para los personajes).
##
## En un mismo arco, los delfines se turnan: uno sale cuando el anterior ya
## está cayendo (así siempre hay uno en el aire, con lugar para su estela).
## Los que saltan a la vez van en arcos separados (unos 2 m).
##
## Diseños (`variant`):
## 1. Uno tras otro: dos que saltan para el mismo lado, por turnos.
## 2. Se cruzan: de a dos, uno de cada lado a la vez, que se cruzan arriba
##    (dos parejas que se turnan).
## 3. Manada: tres que saltan casi juntos, uno al lado del otro.
## 4. Rosados: dos delfines rosados de río (pico largo, sin aleta alta), que
##    saltan para el mismo lado, por turnos.
## 5. Acróbatas: dos que cruzan más alto, uno de cada lado y por turnos, dando
##    una vuelta entera en el aire (tirabuzón).

## Cuánto bajo el agua empieza y termina cada salto (m).
const DEPTH := 0.8
## Media distancia de punta a punta de un salto (m) y radio del centro por
## donde se pasa (m; el del aro es 1.8).
const SPAN := 4.8
const CATCH := 2.6
## Tamaño de los delfines (el modelo mide 2.2 m).
const DOLPHIN_SCALE := 1.15
## Estela: largo máximo (en partes del arco), desde dónde empieza (detrás del
## cuerpo) y a cuántos metros de otro delfín se corta.
const TRAIL_MAX := 0.45
const TRAIL_FROM := 0.06
const TRAIL_CLEAR := 1.5
const TRAIL_SHADER := preload("res://world/ring_looks/dolphin_trail.gdshader")

## Un salto: de `from` a `to` (al nivel del agua), con la panza a `height` m.
class Jump:
	var node: MeshInstance3D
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

static var _meshes := {}


func build() -> void:
	label_height = 7.2
	catch_radius = CATCH
	catch_top = 4.5
	var s := SPAN
	# (Todos para el mismo lado o en arcos separados: así nunca chocan entre ellos.)
	match variant:
		1:
			for k in 2:
				_jump(Vector3(-s, 0, 0), Vector3(s, 0, 0), 5.0, 1.5, 0.5, 1.0 * k)
		2:
			for k in 2:
				_jump(Vector3(-s, 0, 1.0), Vector3(s, 0, 1.0), 5.2, 1.5, 0.5, 1.0 * k)
				_jump(Vector3(s, 0, -1.0), Vector3(-s, 0, -1.0), 4.6, 1.5, 0.5, 1.0 * k)
		3:
			for k in 3:
				_jump(Vector3(-s, 0, 1.8 * (k - 1)), Vector3(s, 0, 1.8 * (k - 1)),
					4.8 + 0.3 * (k % 2), 1.5, 0.5, 0.2 * k)
		4:
			for k in 2:
				_jump(Vector3(-s * 0.95, 0, 0), Vector3(s * 0.95, 0, 0), 4.5, 1.4, 0.5, 0.95 * k, true)
		5:
			for k in 2:
				var side := -1.0 if k == 0 else 1.0
				var j := _jump(Vector3(s * 1.05 * side, 0, 1.0 * side), Vector3(-s * 1.05 * side, 0, 1.0 * side),
					6.0, 1.7, 0.6, 1.15 * k)
				j.spins = side
	# Pasar por adentro: todo lo que queda debajo de los saltos (de donde salen a
	# donde entran, el más corto), con el cuerpo entero adentro.
	var span := INF
	for j in _jumps:
		span = minf(span, minf(absf(j.from.x), absf(j.to.x)))
	open_half_width = (span - BODY_RADIUS) * look_scale


var _jumps: Array[Jump] = []


func _jump(from: Vector3, to: Vector3, height: float, air: float, under: float, offset: float,
		pink: bool = false) -> Jump:
	var j := Jump.new()
	j.from = from
	j.to = to
	j.height = height
	j.air = air
	j.under = under
	j.offset = offset
	j.back_and_forth = false
	j.node = MeshInstance3D.new()
	j.node.name = "Dolphin%d" % _jumps.size()
	j.node.mesh = dolphin_mesh(pink)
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
	return j


## El arco del salto: un tubo finito por donde pasa el delfín, pintado con la
## estela (dolphin_trail.gdshader).
func _trail(j: Jump) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL_SHADER
	var pts: Array[Vector3] = []
	var segs := 48
	for i in segs + 1:
		pts.append(_arc_point(j.from, j.to, j.height, float(i) / segs))
	var sides := 6
	var radius := 0.32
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


## La estela, del largo justo: desde atrás del delfín hacia atrás por el arco,
## hasta TRAIL_MAX o hasta antes de llegar a otro delfín que esté en el aire.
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
	# La estela sigue al delfín (y después del chapuzón se termina de apagar).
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
	j.node.transform = Transform3D(basis.scaled(Vector3.ONE * DOLPHIN_SCALE), p)
	# Las gotas salen de la cola mientras está fuera del agua.
	j.drops.position = p + basis * Vector3(0.0, 0.0, 1.0 * DOLPHIN_SCALE)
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


# --- El delfín -----------------------------------------------------------------

## El delfín (se arma una vez y se reusa). Mira hacia -Z, con la panza abajo;
## mide unos 2.2 m. `pink`: el rosado de río (pico más largo, cabeza más
## redonda y sin aleta alta: una lomita).
static func dolphin_mesh(pink: bool = false) -> ArrayMesh:
	var key := "pink" if pink else "gray"
	if _meshes.has(key):
		return _meshes[key]
	var back := Color(0.36, 0.45, 0.56)
	var cape := Color(0.26, 0.33, 0.43)
	var belly := Color(0.86, 0.89, 0.92)
	if pink:
		back = Color(0.93, 0.56, 0.62)
		cape = Color(0.82, 0.45, 0.53)
		belly = Color(0.99, 0.82, 0.84)
	# Cortes del cuerpo, de la punta del pico a la cola: (t, ancho, alto, centro).
	var keys := [
		[0.0, 0.02, 0.02, -0.03], [0.05, 0.05, 0.045, -0.03], [0.1, 0.065, 0.06, -0.02],
		[0.14, 0.09, 0.09, 0.0], [0.2, 0.17, 0.19, 0.06], [0.3, 0.24, 0.26, 0.05],
		[0.42, 0.27, 0.29, 0.03], [0.55, 0.25, 0.27, 0.02], [0.68, 0.19, 0.22, 0.03],
		[0.8, 0.11, 0.15, 0.04], [0.9, 0.055, 0.1, 0.04], [0.97, 0.035, 0.06, 0.03],
		[1.0, 0.02, 0.03, 0.03],
	]
	if pink:
		# Pico largo y finito, y una frente bien redonda.
		keys = [
			[0.0, 0.018, 0.018, -0.04], [0.06, 0.035, 0.035, -0.04], [0.13, 0.045, 0.045, -0.03],
			[0.18, 0.07, 0.07, -0.01], [0.24, 0.19, 0.22, 0.08], [0.32, 0.25, 0.27, 0.05],
			[0.44, 0.28, 0.29, 0.02], [0.57, 0.26, 0.27, 0.01], [0.7, 0.2, 0.22, 0.03],
			[0.82, 0.11, 0.14, 0.04], [0.91, 0.055, 0.09, 0.04], [0.97, 0.035, 0.055, 0.03],
			[1.0, 0.02, 0.03, 0.03],
		]
	var length := 2.2
	var nose_z := -length * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sections := 28
	var around := 14
	var rings: Array = []
	var centers: Array[Vector3] = []
	for i in sections + 1:
		var t := float(i) / sections
		var k := _key_at(keys, t)
		centers.append(Vector3(0.0, k[2], nose_z + t * length))
		var ring: Array = []
		for a in around:
			var ang := TAU * a / around
			# ang 0 = arriba.
			var v := Vector3(sin(ang) * k[0], cos(ang) * k[1] + k[2], nose_z + t * length)
			var up := cos(ang)
			var col := belly.lerp(back, smoothstep(-0.45, 0.05, up))
			col = col.lerp(cape, smoothstep(0.55, 0.95, up) * smoothstep(0.15, 0.3, t) * (1.0 - smoothstep(0.7, 0.85, t)))
			ring.append([v, col])
		rings.append(ring)
	for i in sections:
		var axis := (centers[i] + centers[i + 1]) * 0.5
		for a in around:
			var a2 := (a + 1) % around
			var p00: Array = rings[i][a]
			var p01: Array = rings[i][a2]
			var p10: Array = rings[i + 1][a]
			var p11: Array = rings[i + 1][a2]
			var out := ((p00[0] as Vector3) + (p11[0] as Vector3)) * 0.5 - axis
			# Cada triángulo con el color de sus puntos (la panza se funde con el lomo).
			_tri_colors(st, [p00, p10, p11], out)
			_tri_colors(st, [p00, p11, p01], out)
	# Tapas (la punta del pico y la de la cola): un abanico.
	for end in [0, sections]:
		var ring: Array = rings[end]
		var center: Vector3 = centers[end]
		var out := Vector3.FORWARD if end == 0 else Vector3.BACK
		for a in around:
			var v0: Array = ring[a]
			var v1: Array = ring[(a + 1) % around]
			tri(st, center, v0[0], v1[0], back, out)
	# Ojos: bolitas negras a los costados de la cabeza.
	var eye_t := 0.235 if pink else 0.2
	var ek := _key_at(keys, eye_t)
	for side in [-1.0, 1.0]:
		var c := Vector3(side * ek[0] * 0.82, ek[2] + ek[1] * 0.12, nose_z + eye_t * length)
		_ball(st, c, 0.035, Color(0.05, 0.05, 0.08))
	# Aletas (planas, sin suavizar).
	st.set_smooth_group(0xFFFFFFFF)
	var fin_col := cape
	# Dorsal: en el medio del lomo, para atrás.
	var dk := _key_at(keys, 0.5)
	var top: float = dk[2] + dk[1] - 0.03
	var z0 := nose_z + 0.44 * length
	var z1 := nose_z + 0.62 * length
	var fin_h := 0.1 if pink else 0.36
	var dorsal := [
		Vector2(z0, top), Vector2(z0 + 0.12, top + fin_h * 0.55), Vector2(z0 + 0.26, top + fin_h * 0.92),
		Vector2(z1 + 0.12, top + fin_h), Vector2(z1 + 0.02, top + fin_h * 0.5), Vector2(z1, top),
	]
	var pts3: Array[Vector3] = []
	for p in dorsal:
		pts3.append(Vector3(0.0, p.y, p.x))
	_slab(st, pts3, Vector3.RIGHT, 0.035, fin_col)
	# Pectorales: abajo a los costados, para atrás y afuera.
	var pk := _key_at(keys, 0.3)
	var pz := nose_z + 0.3 * length
	var pec_len := 0.42 if pink else 0.34
	for side in [-1.0, 1.0]:
		var root := Vector3(side * pk[0] * 0.8, pk[2] - pk[1] * 0.45, pz)
		var out := Vector3(side * 0.85, -0.45, 0.6).normalized()
		var back_dir := Vector3(0, 0, 1)
		var pec: Array[Vector3] = [
			root, root + back_dir * 0.16, root + out * pec_len + back_dir * 0.12,
			root + out * pec_len * 0.85 + back_dir * 0.02,
		]
		var n := out.cross(back_dir).normalized()
		_slab(st, pec, n, 0.025, fin_col)
	# Cola: dos lóbulos horizontales con la muesca en el medio.
	var tz := nose_z + length - 0.04
	var fluke := [
		Vector2(0.0, -0.08), Vector2(0.22, 0.08), Vector2(0.46, 0.24), Vector2(0.42, 0.3),
		Vector2(0.22, 0.26), Vector2(0.0, 0.2), Vector2(-0.22, 0.26), Vector2(-0.42, 0.3),
		Vector2(-0.46, 0.24), Vector2(-0.22, 0.08),
	]
	var fpts: Array[Vector3] = []
	var ty: float = _key_at(keys, 1.0)[2]
	for p in fluke:
		fpts.append(Vector3(p.x, ty, tz + p.y))
	_slab(st, fpts, Vector3.UP, 0.03, fin_col)
	st.generate_normals()
	st.set_material(vertex_color_material())
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh


## (ancho, alto, centro) del cuerpo en `t`.
static func _key_at(keys: Array, t: float) -> Array:
	for i in keys.size() - 1:
		var k0: Array = keys[i]
		var k1: Array = keys[i + 1]
		if t <= k1[0]:
			var f := smoothstep(0.0, 1.0, inverse_lerp(k0[0], k1[0], t))
			return [lerpf(k0[1], k1[1], f), lerpf(k0[2], k1[2], f), lerpf(k0[3], k1[3], f)]
	var last: Array = keys[keys.size() - 1]
	return [last[1], last[2], last[3]]


## Bolita (para los ojos).
static func _ball(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	var lat := 5
	var lon := 8
	for i in lat:
		var a0 := PI * i / lat
		var a1 := PI * (i + 1) / lat
		for j in lon:
			var b0 := TAU * j / lon
			var b1 := TAU * (j + 1) / lon
			var p00 := c + Vector3(sin(a0) * cos(b0), cos(a0), sin(a0) * sin(b0)) * r
			var p01 := c + Vector3(sin(a0) * cos(b1), cos(a0), sin(a0) * sin(b1)) * r
			var p10 := c + Vector3(sin(a1) * cos(b0), cos(a1), sin(a1) * sin(b0)) * r
			var p11 := c + Vector3(sin(a1) * cos(b1), cos(a1), sin(a1) * sin(b1)) * r
			quad(st, p00, p10, p11, p01, col, c)


## Un triángulo con un color por punto ([posición, color]), de cara hacia `out`.
static func _tri_colors(st: SurfaceTool, v: Array, out: Vector3) -> void:
	var a: Vector3 = v[0][0]
	var b: Vector3 = v[1][0]
	var c: Vector3 = v[2][0]
	var order := [0, 1, 2] if (a - c).cross(a - b).dot(out) >= 0.0 else [0, 2, 1]
	for i in order:
		st.set_color(v[i][1])
		st.add_vertex(v[i][0])


## Una placa con grosor (aleta): el contorno `pts` (en un plano de normal `n`)
## por las dos caras, y el canto. Las puntas se afinan solas (el grosor es poco).
static func _slab(st: SurfaceTool, pts: Array[Vector3], n: Vector3, thick: float, col: Color) -> void:
	var off := n.normalized() * thick * 0.5
	# Triangulación del contorno en 2D (puede tener muescas, como la cola).
	var u := (pts[1] - pts[0]).normalized()
	if absf(u.dot(n.normalized())) > 0.9:
		u = n.cross(Vector3.UP).normalized()
	u = (u - n.normalized() * u.dot(n.normalized())).normalized()
	var w := n.normalized().cross(u)
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(Vector2((p - pts[0]).dot(u), (p - pts[0]).dot(w)))
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		return
	var centroid := Vector3.ZERO
	for p in pts:
		centroid += p
	centroid /= pts.size()
	for i in range(0, tris.size(), 3):
		var a := pts[tris[i]]
		var b := pts[tris[i + 1]]
		var c := pts[tris[i + 2]]
		tri(st, a + off, b + off, c + off, col, off)
		tri(st, a - off, b - off, c - off, col, -off)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		quad(st, a + off, a - off, b - off, b + off, col, centroid)
