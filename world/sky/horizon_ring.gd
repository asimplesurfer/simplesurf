class_name HorizonRing
extends RefCounted
## La malla del anillo de islas lejanas: dos filas de siluetas (islas bajas
## con loma, volcanes, montañas largas) alrededor del origen, a la distancia
## de Horizon.RING_DISTANCE. Muy pocos triángulos; se arma una sola vez.

## En los mapas de hielo (ver PolarSky) las siluetas son otras: atrás,
## cordilleras nevadas de picos filosos; adelante, témpanos (chatos y en
## punta) y tramos de barrera de hielo. Van facetadas: cada cara dice para qué
## lado mira y el shader la pinta de nieve al sol o en sombra según dónde está
## el sol.

static var _mesh: ArrayMesh
static var _polar_mesh: ArrayMesh

## Para qué lado mira una cara del anillo polar (va en el azul del color del
## vértice; 0 = el anillo de siempre, sin caras).
const SIDE_LEFT := 0.25
const SIDE_FRONT := 0.5
const SIDE_RIGHT := 0.75


## La malla del anillo. `polar`: la de los mapas de hielo.
static func build(polar: bool = false) -> ArrayMesh:
	if polar:
		return _build_polar()
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2611
	# Fila de atrás: montañas largas y altas (casi del color del horizonte).
	_row(st, rng, Horizon.RING_DISTANCE + 35.0, 1.0, 9, Vector2(0.35, 0.7), Vector2(16.0, 34.0))
	# Fila de adelante: islas más chicas y separadas, con huecos de mar abierto.
	_row(st, rng, Horizon.RING_DISTANCE, 0.0, 13, Vector2(0.12, 0.3), Vector2(7.0, 20.0))
	_mesh = st.commit()
	return _mesh


## Una fila de `count` siluetas repartidas alrededor (con huecos al azar).
## width: ancho (en radianes, mín y máx). height: alto (m, mín y máx).
static func _row(st: SurfaceTool, rng: RandomNumberGenerator, radius: float, far: float, count: int,
		width: Vector2, height: Vector2) -> void:
	var a := rng.randf() * TAU
	for i in count:
		var w := rng.randf_range(width.x, width.y)
		var h := rng.randf_range(height.x, height.y)
		var kind := rng.randi() % 3
		_silhouette(st, rng, radius + rng.randf_range(-25.0, 25.0), a, w, h, kind, far)
		a += w + rng.randf_range(0.08, 0.5)


## Una silueta: un perfil (alto según el azimut) levantado desde un poco abajo
## del agua. kind 0: loma de isla; 1: volcán; 2: cordillera con picos.
static func _silhouette(st: SurfaceTool, rng: RandomNumberGenerator, radius: float, start: float,
		width: float, height: float, kind: int, far: float) -> void:
	var steps := 18
	var seed := rng.randf() * 100.0
	var prev_b := Vector3.ZERO
	var prev_t := Vector3.ZERO
	var prev_u := 0.0
	for k in steps + 1:
		var s := float(k) / steps
		var ang := start + width * s
		var edge := sin(PI * s)
		var prof: float
		match kind:
			0:
				prof = pow(edge, 0.7) * (0.85 + 0.15 * sin(s * 9.0 + seed))
			1:
				prof = pow(maxf(1.0 - absf(s - 0.5) * 2.0, 0.0), 1.4) * (1.0 + 0.04 * sin(s * 40.0))
			_:
				prof = pow(edge, 0.6) * (0.7 + 0.3 * absf(sin(s * 5.0 + seed)))
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var bottom := dir * (radius + 6.0) + Vector3.DOWN * 3.0
		var top := dir * radius + Vector3.UP * (height * prof)
		var up := clampf(prof, 0.0, 1.0)
		if k > 0:
			_v(st, prev_b, far, 0.0)
			_v(st, prev_t, far, prev_u)
			_v(st, top, far, up)
			_v(st, prev_b, far, 0.0)
			_v(st, top, far, up)
			_v(st, bottom, far, 0.0)
		prev_b = bottom
		prev_t = top
		prev_u = up


static func _v(st: SurfaceTool, p: Vector3, far: float, up: float) -> void:
	st.set_color(Color(far, up, 0.0))
	st.add_vertex(p)


# ------------------------------------------------------------------ polar

static func _build_polar() -> ArrayMesh:
	if _polar_mesh:
		return _polar_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9031
	# Atrás: cordilleras nevadas, altas, casi sin huecos entre una y otra.
	var a := rng.randf() * TAU
	var end := a + TAU
	while a < end - 0.3:
		var w := minf(rng.randf_range(0.4, 0.85), end - a)
		_range(st, rng, Horizon.RING_DISTANCE + 35.0 + rng.randf_range(-20.0, 20.0), a, w, rng.randf_range(30.0, 62.0))
		a += w + rng.randf_range(0.02, 0.22)
	# Adelante: témpanos sueltos y tramos de barrera, con mar abierto entre medio.
	a = rng.randf() * TAU
	end = a + TAU
	while a < end - 0.2:
		var kind := rng.randi() % 5
		var w: float
		if kind == 0:
			# Barrera de hielo: una pared larga y baja.
			w = rng.randf_range(0.35, 0.7)
			_shelf(st, rng, Horizon.RING_DISTANCE + rng.randf_range(-10.0, 20.0), a, w, rng.randf_range(6.0, 10.0), 0.0)
		elif kind <= 2:
			# Témpano chato (tabular), a veces con un escalón.
			w = rng.randf_range(0.07, 0.2)
			_shelf(st, rng, Horizon.RING_DISTANCE + rng.randf_range(-30.0, 10.0), a, w, rng.randf_range(9.0, 18.0), 0.0)
		else:
			# Témpano en punta: uno o dos picos.
			w = rng.randf_range(0.06, 0.13)
			_range(st, rng, Horizon.RING_DISTANCE + rng.randf_range(-30.0, 10.0), a, w, rng.randf_range(14.0, 28.0), 0.0, 2, 0.0)
		a += w + rng.randf_range(0.08, 0.4)
	_polar_mesh = st.commit()
	return _polar_mesh


## Una cordillera (o un témpano en punta): una cresta de picos, hombros y
## collados entre `start` y `start + width`. Cada tramo de la cresta es una
## cara que mira a la izquierda (si sube) o a la derecha (si baja); debajo de
## cada pico la arista baja torcida (así no parece un recorte de papel). Con
## `snowline` (de 0 a 1 del alto), de ahí para abajo la cara es de roca y
## hielo en sombra, y para arriba, de nieve.
static func _range(st: SurfaceTool, rng: RandomNumberGenerator, radius: float, start: float, width: float,
		height: float, far: float = 1.0, max_peaks: int = 7, snowline: float = 0.4) -> void:
	var peaks := clampi(int(round(width / 0.1)), 1, max_peaks)
	# La cresta: (lugar de 0 a 1, alto de 0 a 1), de punta a punta.
	var ridge: Array[Vector2] = [Vector2(0.0, 0.0)]
	# Cuánto se corre el pie de cada punto de la cresta (solo los picos).
	var lean: Array[float] = [0.0]
	for i in peaks:
		var s0 := float(i) / peaks
		var s1 := float(i + 1) / peaks
		var tall := rng.randf_range(0.5, 1.0)
		# Los del medio, más altos (la cordillera baja hacia las puntas).
		tall *= 0.55 + 0.45 * sin(PI * (i + 0.5) / peaks)
		var at := lerpf(s0, s1, rng.randf_range(0.35, 0.65))
		# Un hombro antes o después del pico (a veces): la cresta no es un serrucho.
		if rng.randf() < 0.5:
			ridge.append(Vector2(lerpf(s0, at, 0.55), tall * rng.randf_range(0.5, 0.72)))
			lean.append(0.0)
		ridge.append(Vector2(at, tall))
		lean.append((s1 - s0) * rng.randf_range(0.12, 0.3) * (1.0 if rng.randf() < 0.6 else -1.0))
		if rng.randf() < 0.5:
			ridge.append(Vector2(lerpf(at, s1, 0.5), tall * rng.randf_range(0.5, 0.72)))
			lean.append(0.0)
		if i < peaks - 1:
			ridge.append(Vector2(s1, tall * rng.randf_range(0.28, 0.5)))
			lean.append(0.0)
	ridge.append(Vector2(1.0, 0.0))
	lean.append(0.0)
	var top := 0.0
	for p in ridge:
		top = maxf(top, p.y)
	# Hasta dónde baja la nieve debajo de cada punto de la cresta (despareja:
	# la línea de la nieve hace zigzag).
	var line: Array[float] = []
	for p in ridge:
		line.append(snowline * top * rng.randf_range(0.55, 1.25))
	for i in ridge.size() - 1:
		var p0 := ridge[i]
		var p1 := ridge[i + 1]
		var side := SIDE_LEFT if p1.y > p0.y else SIDE_RIGHT
		var tone := rng.randf_range(0.8, 1.0)
		var rock := rng.randf_range(0.15, 0.4)
		var a0 := start + width * p0.x
		var a1 := start + width * p1.x
		var b0 := _ring_point(radius + 6.0, a0 + width * lean[i], -3.0)
		var b1 := _ring_point(radius + 6.0, a1 + width * lean[i + 1], -3.0)
		var t0 := _ring_point(radius, a0, height * p0.y)
		var t1 := _ring_point(radius, a1, height * p1.y)
		var k0 := clampf(line[i] / maxf(p0.y, 0.001), 0.0, 1.0)
		var k1 := clampf(line[i + 1] / maxf(p1.y, 0.001), 0.0, 1.0)
		var m0 := b0.lerp(t0, k0)
		var m1 := b1.lerp(t1, k1)
		var u0 := p0.y / top
		var u1 := p1.y / top
		# De la base a la línea de la nieve: roca.
		_quad(st, b0, m0, m1, b1, far, 0.0, u0 * k0, u1 * k1, 0.0, side, rock)
		# De ahí a la cresta: nieve.
		_quad(st, m0, t0, t1, m1, far, u0 * k0, u0, u1, u1 * k1, side, tone)


## Una cara de cuatro puntas del anillo polar (a, b, c, d en orden), con el
## alto (0 a 1) de cada punta. Las puntas repetidas no hacen triángulo.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, far: float,
		ua: float, ub: float, uc: float, ud: float, side: float, tone: float) -> void:
	if not a.is_equal_approx(b) and not b.is_equal_approx(c):
		_pv(st, a, far, ua, side, tone)
		_pv(st, b, far, ub, side, tone)
		_pv(st, c, far, uc, side, tone)
	if not c.is_equal_approx(d) and not a.is_equal_approx(d):
		_pv(st, a, far, ua, side, tone)
		_pv(st, c, far, uc, side, tone)
		_pv(st, d, far, ud, side, tone)


## Un témpano chato o un tramo de barrera de hielo: una pared de paneles (cada
## uno con su tono y un poco más alto o más bajo que el de al lado), con las
## dos puntas en chanfle.
static func _shelf(st: SurfaceTool, rng: RandomNumberGenerator, radius: float, start: float, width: float,
		height: float, far: float) -> void:
	var panels := clampi(int(round(width / 0.035)), 2, 18)
	var tilt := rng.randf_range(-0.2, 0.2)
	var chamfer := minf(0.012, width * 0.12)
	for i in panels:
		var s0 := float(i) / panels
		var s1 := float(i + 1) / panels
		var a0 := start + chamfer + (width - chamfer * 2.0) * s0
		var a1 := start + chamfer + (width - chamfer * 2.0) * s1
		var h := height * (1.0 + tilt * (s0 - 0.5)) * rng.randf_range(0.86, 1.0)
		# A veces un escalón: un tramo bastante más bajo.
		if rng.randf() < 0.14:
			h *= 0.6
		var tone := rng.randf_range(0.55, 1.0)
		var b0 := _ring_point(radius + 6.0, a0, -3.0)
		var b1 := _ring_point(radius + 6.0, a1, -3.0)
		var t0 := _ring_point(radius, a0, h)
		var t1 := _ring_point(radius, a1, h)
		if i == 0:
			# Punta izquierda, en chanfle.
			var b := _ring_point(radius + 6.0, start, -3.0)
			_pv(st, b, far, 0.0, SIDE_LEFT, tone)
			_pv(st, t0, far, 1.0, SIDE_LEFT, tone)
			_pv(st, b0, far, 0.0, SIDE_LEFT, tone)
		_pv(st, b0, far, 0.0, SIDE_FRONT, tone)
		_pv(st, t0, far, 1.0, SIDE_FRONT, tone)
		_pv(st, t1, far, 1.0, SIDE_FRONT, tone)
		_pv(st, b0, far, 0.0, SIDE_FRONT, tone)
		_pv(st, t1, far, 1.0, SIDE_FRONT, tone)
		_pv(st, b1, far, 0.0, SIDE_FRONT, tone)
		if i == panels - 1:
			var b := _ring_point(radius + 6.0, start + width, -3.0)
			_pv(st, b1, far, 0.0, SIDE_RIGHT, tone)
			_pv(st, t1, far, 1.0, SIDE_RIGHT, tone)
			_pv(st, b, far, 0.0, SIDE_RIGHT, tone)


static func _ring_point(radius: float, ang: float, y: float) -> Vector3:
	return Vector3(cos(ang) * radius, y, sin(ang) * radius)


## Un vértice del anillo polar. `side`: para qué lado mira su cara (SIDE_*).
## `tone` (0 a 1): cuánta nieve tiene esa cara cuando le da el sol.
static func _pv(st: SurfaceTool, p: Vector3, far: float, up: float, side: float, tone: float) -> void:
	st.set_color(Color(far, up, side, tone))
	st.add_vertex(p)
