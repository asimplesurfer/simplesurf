class_name RingArchLook
extends RingLook
## Un arco natural chico por donde se pasa. Queda quieto (no sube y baja con
## el agua, como una roca). Es un riesgo: pasar por el centro da la velocidad,
## chocar cualquier otra parte (las patas, los costados, el techo, también
## saltando) tira de la tabla. Lo que se choca sale de la misma forma que se
## dibuja (ver RingLook.add_*); las lianas y las flores sueltas no.
## Sin contorno (regla de los mapas: el contorno es solo para los personajes).
##
## Diseños (`variant`):
## 1. Roca con musgo: piedras de arenisca (no grises como las que tiran) en
##    semicírculo, musgo arriba, lianas colgando y flores.
## 2. Coral: un arco de coral rosado con bultitos, corales de colores en las
##    patas (cerebro, abanico, esponjas) y estrellas de mar.
## 3. Palmeras cruzadas: dos islitas de arena con palmeras que se inclinan una
##    hacia la otra y se cruzan arriba, con una guirnalda de flores entre las dos.
## 4. Raíz: un tronco viejo retorcido que sale del agua y vuelve a entrar, con
##    raíces como patas, lianas con hojas y flores.
## 5. Roca con ventana: una roca alta con un agujero abajo por donde se pasa,
##    con capas de colores, plantas y una palmerita arriba y gaviotas volando.

var _birds: Array[Node3D] = []
var _sway: Array[Node3D] = []


func build() -> void:
	anchored = true
	look_scale = 1.1
	match variant:
		1:
			label_height = 9.8
			_rock_arch()
		2:
			label_height = 9.4
			_coral_arch()
		3:
			label_height = 13.6
			_palm_arch()
		4:
			label_height = 9.6
			_root_arch()
		5:
			label_height = 15.4
			_window_rock()


func animate(_delta: float) -> void:
	for i in _birds.size():
		var b := _birds[i]
		var a := _time * 0.6 + TAU * i / _birds.size()
		var r := 4.5 + 0.8 * i
		b.position = Vector3(cos(a) * r, 15.0 + 0.6 * sin(_time * 1.3 + i), sin(a) * r)
		b.rotation.y = -a
		# Aletean.
		b.scale = Vector3(1.0, 1.0 + 0.5 * sin(_time * 9.0 + i * 2.0), 1.0)
	for i in _sway.size():
		_sway[i].rotation.z = 0.06 * sin(_time * 1.6 + i * 1.3)


func collected() -> void:
	super.collected()
	# Pétalos y hojas que vuelan.
	var colors := [Color(1.0, 0.35, 0.45), Color(1.0, 0.85, 0.25), Color(0.4, 0.8, 0.35)]
	for c in colors:
		var p := particles(14, 1.4, 0.22, c)
		p.one_shot = true
		p.explosiveness = 0.9
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 1.5
		p.position = Vector3(0.0, 5.5, 0.0)
		p.direction = Vector3.UP
		p.spread = 80.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 5.0
		p.gravity = Vector3(0.0, -3.0, 0.0)
		p.emitting = true
		get_tree().create_timer(1.6).timeout.connect(p.queue_free)


func _add_mesh(st: SurfaceTool, node_name: String) -> MeshInstance3D:
	st.generate_normals()
	st.set_material(vertex_color_material())
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	add_child(mi)
	return mi


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


# --- 1. Roca con musgo ---------------------------------------------------------

func _rock_arch() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1301
	var stone := Color(0.66, 0.55, 0.42)
	var stone_dark := Color(0.52, 0.42, 0.32)
	var moss := Color(0.36, 0.58, 0.28)
	var st := _begin()
	st.set_smooth_group(0xFFFFFFFF)
	var steps := 15
	var tops: Array[Vector3] = []
	for k in steps + 1:
		var t := float(k) / steps
		var ang := PI * t
		var thick := lerpf(1.35, 0.85, sin(ang))
		var c := Vector3(cos(ang) * 4.3, sin(ang) * 7.2 - 0.3, rng.randf_range(-0.25, 0.25))
		var col := stone.lerp(stone_dark, rng.randf() * 0.6)
		_boulder(st, c, Vector3(thick * 1.15, thick * 0.95, thick * 1.1), rng, col, moss if sin(ang) > 0.8 else Color(0, 0, 0, 0))
		add_sphere(c, thick * 1.1)
		if sin(ang) > 0.55:
			tops.append(c + Vector3.UP * thick * 0.85)
	# Piedras sueltas en las patas.
	for side in [-1.0, 1.0]:
		for k in 2:
			var c := Vector3(side * rng.randf_range(5.1, 5.9), -0.2, rng.randf_range(-1.2, 1.2))
			var size := rng.randf_range(0.5, 0.8)
			_boulder(st, c, Vector3.ONE * size, rng, stone_dark, Color(0, 0, 0, 0))
			add_sphere(c, size)
	_add_mesh(st, "Stones")
	# Lianas colgando con hojitas y flores (y flores en el musgo de arriba).
	var plants := _begin()
	for k in 6:
		var x := -2.0 + k * 0.8 + rng.randf_range(-0.2, 0.2)
		var top_y := sqrt(maxf(1.0 - pow(x / 4.3, 2.0), 0.0)) * 7.2 - 0.3 - 0.55
		var length := rng.randf_range(1.0, 2.0)
		_vine(plants, Vector3(x, top_y, rng.randf_range(-0.6, 0.6)), length, rng, moss.darkened(0.15))
	var flower_colors := [Color(0.95, 0.2, 0.3), Color(1.0, 0.55, 0.75), Color(1.0, 0.82, 0.2)]
	for p in tops:
		for k in 2:
			var at := p + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.1, 0.15), rng.randf_range(-0.7, 0.7))
			_flower(plants, at, Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.5, 0.5)).normalized(),
				0.28, flower_colors[rng.randi() % flower_colors.size()], Color(1.0, 0.9, 0.35))
	_add_mesh(plants, "Plants")


## Una piedra facetada (esfera deformada) en `st`. Con `moss` (alfa > 0), el
## musgo arriba.
static func _boulder(st: SurfaceTool, c: Vector3, size: Vector3, rng: RandomNumberGenerator, col: Color, moss: Color) -> void:
	var lat := 5
	var lon := 8
	var s := rng.randf() * 10.0
	var spin := rng.randf() * TAU
	var pts: Array = []
	for i in lat + 1:
		var a := PI * i / lat
		var row: Array = []
		for j in lon:
			var b := TAU * j / lon + spin
			var v := Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
			var bump := 1.0 + 0.18 * sin(v.x * 3.1 + s) * cos(v.z * 2.7 + s * 0.5) + 0.12 * sin(v.y * 4.3 + s)
			row.append(c + v * size * bump)
		pts.append(row)
	for i in lat:
		for j in lon:
			var j2 := (j + 1) % lon
			# Musgo en las caras de arriba.
			var up := (pts[i][j] as Vector3 - c).normalized().y
			var face := col
			if moss.a > 0.0 and up > 0.35:
				face = moss
			elif moss.a > 0.0 and up > 0.1:
				face = col.lerp(moss, 0.5)
			quad(st, pts[i][j], pts[i + 1][j], pts[i + 1][j2], pts[i][j2], face, c)


## Una liana que cuelga de `top`, con hojitas.
static func _vine(st: SurfaceTool, top: Vector3, length: float, rng: RandomNumberGenerator, col: Color) -> void:
	var bottom := top + Vector3(rng.randf_range(-0.15, 0.15), -length, rng.randf_range(-0.15, 0.15))
	_tube(st, [top, top.lerp(bottom, 0.5) + Vector3(0.08, 0, 0), bottom], [0.05, 0.04, 0.03], 5, col)
	var leaf := Color(0.3, 0.62, 0.25)
	var n := int(length / 0.35)
	for k in n:
		var at := top.lerp(bottom, (k + 0.5) / n)
		var side := -1.0 if k % 2 == 0 else 1.0
		_leaf(st, at, Vector3(side, -0.3, rng.randf_range(-0.4, 0.4)).normalized(), 0.3, leaf)


## Una hojita (rombo de dos caras) que sale de `at` hacia `dir`.
static func _leaf(st: SurfaceTool, at: Vector3, dir: Vector3, size: float, col: Color) -> void:
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.1:
		side = Vector3.RIGHT
	side = side.normalized() * size * 0.3
	var tip := at + dir * size
	var mid := at + dir * size * 0.45
	var n := dir.cross(side)
	# De las dos caras.
	for f in [n, -n]:
		tri(st, at, mid + side, tip, col, f)
		tri(st, at, tip, mid - side, col, f)


## Una flor de cinco pétalos mirando hacia `n`, con el centro de otro color.
static func _flower(st: SurfaceTool, c: Vector3, n: Vector3, r: float, petal: Color, center: Color) -> void:
	var u := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	var w := n.cross(u).normalized()
	for k in 5:
		var a := TAU * k / 5.0
		var d := (u * cos(a) + w * sin(a))
		var e := (u * cos(a + PI / 2.0) + w * sin(a + PI / 2.0))
		var tip := c + d * r + n * 0.04
		var l := c + d * r * 0.5 + e * r * 0.32
		var rr := c + d * r * 0.5 - e * r * 0.32
		for f in [n, -n]:
			tri(st, c, l, tip, petal, f)
			tri(st, c, tip, rr, petal, f)
	var ci := r * 0.22
	for k in 5:
		var a0 := TAU * k / 5.0
		var a1 := TAU * (k + 1) / 5.0
		tri(st, c + n * 0.06, c + (u * cos(a0) + w * sin(a0)) * ci + n * 0.03, c + (u * cos(a1) + w * sin(a1)) * ci + n * 0.03, center, n)


## Un tubo por los puntos `pts` con los radios `radii` (se interpolan), de `sides` lados.
static func _tube(st: SurfaceTool, pts: Array, radii: Array, sides: int, col: Variant, twist_dark: Color = Color(0, 0, 0, 0)) -> void:
	var rings: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var t: Vector3
		if i == 0:
			t = (pts[1] as Vector3) - p
		elif i == pts.size() - 1:
			t = p - (pts[i - 1] as Vector3)
		else:
			t = (pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)
		t = t.normalized()
		var ref := Vector3.FORWARD if absf(t.dot(Vector3.FORWARD)) < 0.9 else Vector3.UP
		var nrm := ref.cross(t).normalized()
		var bin := t.cross(nrm).normalized()
		var r: float = radii[mini(i, radii.size() - 1)] if radii.size() == pts.size() else lerpf(radii[0], radii[radii.size() - 1], float(i) / (pts.size() - 1))
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			ring.append(p + (nrm * cos(a) + bin * sin(a)) * r)
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var c: Color = col if col is Color else (col as Callable).call(i, k)
			# Vetas oscuras que dan la vuelta de a poco (madera retorcida).
			if twist_dark.a > 0.0 and posmod(k - int(i * 0.5), sides) % 3 == 0:
				c = twist_dark
			var axis := ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
			quad(st, rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k2], c, axis)


## Bolita (puntas del coral).
static func _blob(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	var lat := 4
	var lon := 7
	for i in lat:
		var a0 := PI * i / lat
		var a1 := PI * (i + 1) / lat
		for j in lon:
			var b0 := TAU * j / lon
			var b1 := TAU * (j + 1) / lon
			quad(st, c + Vector3(sin(a0) * cos(b0), cos(a0), sin(a0) * sin(b0)) * r,
				c + Vector3(sin(a1) * cos(b0), cos(a1), sin(a1) * sin(b0)) * r,
				c + Vector3(sin(a1) * cos(b1), cos(a1), sin(a1) * sin(b1)) * r,
				c + Vector3(sin(a0) * cos(b1), cos(a0), sin(a0) * sin(b1)) * r, col, c)


# --- 2. Coral ------------------------------------------------------------------

func _coral_arch() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var pink := Color(0.98, 0.48, 0.5)
	var light := Color(1.0, 0.74, 0.62)
	var st := _begin()
	# El arco: un tubo grueso y con bultos.
	var pts: Array = []
	var radii: Array = []
	var n := 28
	for i in n + 1:
		var a := PI * i / n
		var bump := 0.12 * sin(i * 2.3) + 0.08 * cos(i * 4.1)
		pts.append(Vector3(cos(a) * 4.1, sin(a) * 7.2 - 0.4, 0.25 * sin(a * 3.0)))
		radii.append(lerpf(0.95, 0.55, sin(a)) + bump)
	# Franjas suaves a lo largo (más claro y más oscuro), sin cuadritos.
	_tube(st, pts, radii, 10, func(i: int, _k: int) -> Color:
		return pink.lerp(light, 0.3 + 0.3 * sin(i * 0.8)))
	add_tube(pts, radii)
	# Ramitas gorditas con la punta redonda y más clara (coral cuerno de ciervo).
	for i in range(2, n - 1, 2):
		var a := PI * i / n
		var base: Vector3 = pts[i]
		var out := Vector3(cos(a), sin(a), 0.0)
		for k in 2:
			var dir := (out + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.0, 0.5), rng.randf_range(-0.8, 0.8))).normalized()
			var r0: float = radii[i] * 0.8
			var start := base + dir * r0
			var mid := start + dir * rng.randf_range(0.25, 0.4)
			var tip := mid + (dir + Vector3(0, 0.5, 0)).normalized() * rng.randf_range(0.15, 0.3)
			_tube(st, [start, mid, tip], [0.2, 0.17, 0.15], 6, pink.lerp(light, 0.4))
			_blob(st, tip, 0.17, light)
	_add_mesh(st, "Coral")
	# Corales de colores en las patas.
	var deco := _begin()
	for side in [-1.0, 1.0]:
		var foot := Vector3(side * 4.1, 0.0, 0.0)
		# Coral cerebro (bola con surcos).
		_brain(deco, foot + Vector3(side * 1.2, 0.1, 1.0), 0.75, Color(0.95, 0.75, 0.3), Color(0.8, 0.55, 0.2))
		add_ellipsoid(foot + Vector3(side * 1.2, 0.1, 1.0), Vector3(0.75, 0.6, 0.75))
		# Abanico violeta.
		_fan(deco, foot + Vector3(side * 0.4, 0.4, -1.1), 1.4, side, Color(0.62, 0.35, 0.85))
		add_sphere(foot + Vector3(side * 0.4, 0.9, -1.1), 0.85)
		# Esponjas tubo amarillas.
		for k in 3:
			var b := foot + Vector3(side * (1.1 + 0.35 * k), -0.2, -0.6 + 0.4 * k)
			_tube(deco, [b, b + Vector3(0, 0.9 + 0.3 * k, 0)], [0.18, 0.2], 7, Color(1.0, 0.85, 0.2))
			add_capsule(b, b + Vector3(0, 0.9 + 0.3 * k, 0), 0.2)
	# Estrellas de mar sobre el arco.
	for k in 3:
		var a := PI * (0.22 + 0.28 * k)
		var p: Vector3 = Vector3(cos(a) * 4.1, sin(a) * 7.2 - 0.4, 0.0)
		var r := lerpf(0.95, 0.55, sin(a))
		_starfish(deco, p + Vector3(0, 0, r * 0.95), Vector3(0, 0, 1), 0.38, [Color(1.0, 0.45, 0.15), Color(0.3, 0.45, 0.95), Color(1.0, 0.85, 0.2)][k])
	_add_mesh(deco, "Deco")


## Coral cerebro: media bola con surcos (franjas de dos colores).
static func _brain(st: SurfaceTool, c: Vector3, r: float, col: Color, groove: Color) -> void:
	var lat := 6
	var lon := 12
	for i in lat:
		var a0 := PI * 0.5 * i / lat
		var a1 := PI * 0.5 * (i + 1) / lat
		for j in lon:
			var b0 := TAU * j / lon
			var b1 := TAU * (j + 1) / lon
			var q := [
				c + Vector3(sin(a0) * cos(b0), cos(a0) * 0.8, sin(a0) * sin(b0)) * r,
				c + Vector3(sin(a1) * cos(b0), cos(a1) * 0.8, sin(a1) * sin(b0)) * r,
				c + Vector3(sin(a0) * cos(b1), cos(a0) * 0.8, sin(a0) * sin(b1)) * r,
				c + Vector3(sin(a1) * cos(b1), cos(a1) * 0.8, sin(a1) * sin(b1)) * r,
			]
			# Surcos que dan la vuelta (franjas, no cuadritos).
			var face := groove if i % 2 == 1 else col
			quad(st, q[0], q[1], q[3], q[2], face, c)


## Coral abanico: medio disco parado, de dos caras, con borde ondulado.
static func _fan(st: SurfaceTool, base: Vector3, r: float, side: float, col: Color) -> void:
	var segs := 10
	var face := Vector3(1.0, 0.0, 0.3 * side).normalized()
	var across := face.cross(Vector3.UP).normalized()
	for k in segs:
		var a0 := PI * k / segs
		var a1 := PI * (k + 1) / segs
		var r0 := r * (0.85 + 0.15 * sin(k * 2.0))
		var r1 := r * (0.85 + 0.15 * sin((k + 1) * 2.0))
		var p0 := base + (across * cos(a0) + Vector3.UP * sin(a0)) * r0
		var p1 := base + (across * cos(a1) + Vector3.UP * sin(a1)) * r1
		var c := col if k % 2 == 0 else col.lightened(0.15)
		tri(st, base, p0, p1, c, face)
		tri(st, base, p0, p1, c, -face)


## Estrella de mar de cinco puntas, apoyada mirando hacia `n`.
static func _starfish(st: SurfaceTool, c: Vector3, n: Vector3, r: float, col: Color) -> void:
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := n.cross(u).normalized()
	var top := c + n * 0.08
	for k in 10:
		var a0 := TAU * k / 10.0 + PI / 2.0
		var a1 := TAU * (k + 1) / 10.0 + PI / 2.0
		var r0 := r if k % 2 == 0 else r * 0.4
		var r1 := r if (k + 1) % 2 == 0 else r * 0.4
		var p0 := c + (u * cos(a0) + w * sin(a0)) * r0
		var p1 := c + (u * cos(a1) + w * sin(a1)) * r1
		tri(st, top, p0, p1, col, n)


# --- 3. Palmeras cruzadas ------------------------------------------------------

func _palm_arch() -> void:
	var sand := Color(0.93, 0.84, 0.6)
	var wet := Color(0.78, 0.68, 0.48)
	var st := _begin()
	var height := 11.5
	var lean := 0.62
	var base_x := 6.0
	for side in [-1.0, 1.0]:
		# Islita de arena (un montículo chato).
		_mound(st, Vector3(side * (base_x + 0.4), -0.5, 0.0), Vector3(2.6, 1.05, 2.2), sand, wet)
		add_ellipsoid(Vector3(side * (base_x + 0.4), -0.5, 0.0), Vector3(2.6, 1.05, 2.2))
	_add_mesh(st, "Sand")
	var trunk_pts: Array[Vector3] = []
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var palm := MeshInstance3D.new()
		palm.name = "Palm%d" % k
		palm.mesh = PalmMesh.build(3301 + k * 7, height, lean)
		palm.position = Vector3(side * base_x, 0.2, 0.3 * side)
		# Se arma inclinada hacia +X: la de la derecha se da vuelta.
		palm.rotation.y = 0.0 if side < 0.0 else PI
		add_child(palm)
		_sway.append(palm)
		# Un helecho al pie.
		var fern := MeshInstance3D.new()
		fern.mesh = PalmMesh.build(3401 + k, 1.6, 0.0, 0.4, false)
		fern.position = Vector3(side * (base_x + 1.1), 0.35, -0.6 * side)
		add_child(fern)
		trunk_pts.append(palm.position + Vector3(-side, 0, 0) * _palm_reach(height, lean, 6.6) + Vector3.UP * 6.6)
		# El tronco se choca (la misma curva que arma PalmMesh).
		var reach := height * sin(lean)
		var rise := height * cos(lean * 0.6)
		var trunk: Array = []
		for i in 9:
			var t := i / 8.0
			var q := Vector3(2.0 * (1.0 - t) * t * reach * 0.62 + t * t * reach, 2.0 * (1.0 - t) * t * rise * 0.42 + t * t * rise, 0.0)
			trunk.append(palm.transform * q)
		add_tube(trunk, [0.4])
	# Guirnalda de flores entre los dos troncos (cae un poco en el medio).
	var lei := _begin()
	var a := trunk_pts[0]
	var b := trunk_pts[1]
	var colors := [Color(0.95, 0.25, 0.35), Color(1.0, 0.6, 0.15), Color(1.0, 0.88, 0.25), Color(1.0, 0.5, 0.75)]
	var n := 26
	var prev := a
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t) + Vector3.DOWN * 0.4 * 4.0 * t * (1.0 - t)
		if i > 0:
			_tube(lei, [prev, p], [0.03, 0.03], 4, Color(0.25, 0.5, 0.2))
			_flower(lei, p + Vector3(0, -0.05, 0.12), Vector3(0, 0.2, 1).normalized(), 0.26, colors[i % colors.size()], Color(1.0, 0.95, 0.5))
			_flower(lei, p + Vector3(0, -0.05, -0.12), Vector3(0, 0.2, -1).normalized(), 0.26, colors[(i + 2) % colors.size()], Color(1.0, 0.95, 0.5))
			# La guirnalda también se choca (saltando por el arco).
			add_capsule(prev, p, 0.3)
		prev = p
	_add_mesh(lei, "Lei")


## Cuánto se corrió el tronco de la palmera (PalmMesh) a la altura `y`.
static func _palm_reach(height: float, lean: float, y: float) -> float:
	var reach := height * sin(lean)
	var rise := height * cos(lean * 0.6)
	var p1 := Vector2(reach * 0.62, rise * 0.42)
	var p2 := Vector2(reach, rise)
	var best := 0.0
	for i in 101:
		var t := i / 100.0
		var py := 2.0 * (1.0 - t) * t * p1.y + t * t * p2.y
		if py >= y:
			best = 2.0 * (1.0 - t) * t * p1.x + t * t * p2.x
			break
	return best


## Montículo de arena: media esfera chata, mojada cerca del agua.
static func _mound(st: SurfaceTool, c: Vector3, size: Vector3, sand: Color, wet: Color) -> void:
	var lat := 5
	var lon := 14
	for i in lat:
		var a0 := PI * 0.5 * i / lat
		var a1 := PI * 0.5 * (i + 1) / lat
		for j in lon:
			var b0 := TAU * j / lon
			var b1 := TAU * (j + 1) / lon
			var q := [
				c + Vector3(sin(a0) * cos(b0), cos(a0), sin(a0) * sin(b0)) * size,
				c + Vector3(sin(a1) * cos(b0), cos(a1), sin(a1) * sin(b0)) * size,
				c + Vector3(sin(a0) * cos(b1), cos(a0), sin(a0) * sin(b1)) * size,
				c + Vector3(sin(a1) * cos(b1), cos(a1), sin(a1) * sin(b1)) * size,
			]
			var y := ((q[0] as Vector3).y + (q[3] as Vector3).y) * 0.5
			quad(st, q[0], q[1], q[3], q[2], sand.lerp(wet, 1.0 - smoothstep(0.35, 0.75, y + 0.5)), c)


# --- 4. Raíz -------------------------------------------------------------------

func _root_arch() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4409
	var bark := Color(0.45, 0.33, 0.22)
	var bark_dark := Color(0.37, 0.27, 0.18)
	var moss := Color(0.38, 0.56, 0.26)
	var st := _begin()
	# El tronco: sale del agua de un lado, sube retorcido y entra del otro.
	var pts: Array = []
	var radii: Array = []
	var n := 30
	for i in n + 1:
		var t := float(i) / n
		var a := PI * t
		var x := -cos(a) * 4.0 + 0.35 * sin(a * 2.0)
		var y := sin(a) * 7.2 - 0.6 + 0.3 * sin(a * 3.0)
		var z := 0.5 * cos(a * 1.5)
		pts.append(Vector3(x, y, z))
		radii.append(lerpf(0.75, 0.48, sin(a)) * (1.0 + 0.1 * sin(i * 1.9)))
	_tube(st, pts, radii, 9, bark, bark_dark)
	add_tube(pts, radii)
	# Raíces como patas, que entran al agua.
	for end in [0, n]:
		var foot: Vector3 = pts[end] + Vector3(0.0, 1.5, 0.0)
		var out := -1.0 if end == 0 else 1.0
		for k in 3:
			var spread := Vector3(out * rng.randf_range(0.5, 1.0), 0.0, -0.9 + 0.9 * k + rng.randf_range(-0.2, 0.2)).normalized()
			# Raíces cortas que salen del tronco y bajan derecho al agua (como un manglar).
			var foot_k := foot + Vector3.DOWN * 0.4 * k
			var mid := foot_k + spread * 0.55 + Vector3.DOWN * 0.1
			var tip := foot_k + spread * 0.95 + Vector3.DOWN * 1.9
			_tube(st, [foot_k, mid, tip], [0.3, 0.22, 0.16], 6, bark)
			add_tube([foot_k, mid, tip], [0.3, 0.22, 0.16])
	# Ramas cortas arriba.
	for k in 3:
		var i := 10 + k * 5
		var base: Vector3 = pts[i]
		var dir := Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.6, 0.6)).normalized()
		var tip := base + dir * rng.randf_range(0.9, 1.4)
		_tube(st, [base, base.lerp(tip, 0.5) + Vector3(0.1, 0, 0), tip], [0.18, 0.12, 0.05], 5, bark)
		add_tube([base, tip], [0.18])
	_add_mesh(st, "Trunk")
	# Musgo, lianas con hojas y flores.
	var plants := _begin()
	for i in range(6, n - 5, 2):
		var p: Vector3 = pts[i]
		var r: float = radii[i]
		_mound(plants, p + Vector3(rng.randf_range(-0.1, 0.1), r * 0.65, 0.0), Vector3(r * 0.95, r * 0.45, r * 0.95), moss, moss.darkened(0.2))
	for k in 5:
		var i := 9 + k * 3
		var p: Vector3 = pts[i]
		_vine(plants, p + Vector3(0, -radii[i] * 0.8, rng.randf_range(-0.2, 0.2)), rng.randf_range(1.2, 2.4), rng, moss.darkened(0.25))
	var flower_colors := [Color(0.8, 0.35, 0.95), Color(1.0, 1.0, 1.0), Color(1.0, 0.45, 0.6)]
	for k in 7:
		var i := 8 + k * 2
		var p: Vector3 = pts[i]
		var r: float = radii[i]
		var nrm := Vector3(rng.randf_range(-0.4, 0.4), 1.0, rng.randf_range(-0.8, 0.8)).normalized()
		_flower(plants, p + nrm * r * 1.05, nrm, 0.3, flower_colors[k % flower_colors.size()], Color(1.0, 0.85, 0.3))
	_add_mesh(plants, "Plants")


# --- 5. Roca con ventana -------------------------------------------------------

func _window_rock() -> void:
	# Contorno (de frente): la roca por afuera y el agujero, en un solo trazo
	# (una U al revés), de pata a pata.
	var outline := PackedVector2Array([
		Vector2(-6.7, -1.0), Vector2(-6.5, 2.0), Vector2(-6.05, 4.75), Vector2(-5.6, 7.4),
		Vector2(-4.75, 9.75), Vector2(-3.35, 11.5), Vector2(-1.5, 12.4), Vector2(0.45, 12.8),
		Vector2(2.4, 12.3), Vector2(4.0, 11.1), Vector2(5.2, 9.1), Vector2(5.95, 6.45),
		Vector2(6.35, 3.45), Vector2(6.7, -1.0),
		Vector2(2.9, -1.0), Vector2(3.0, 1.2), Vector2(2.9, 3.45), Vector2(2.45, 5.25),
		Vector2(1.7, 6.6), Vector2(0.55, 7.3), Vector2(-0.65, 7.2), Vector2(-1.8, 6.4),
		Vector2(-2.6, 4.95), Vector2(-2.95, 3.0), Vector2(-3.0, 0.9), Vector2(-2.9, -1.0),
	])
	var n := outline.size()
	# Normal de cada punto hacia afuera de la roca (en el agujero, hacia el agujero).
	var ccw := LandRegion.area(outline) > 0.0
	var normals := PackedVector2Array()
	for i in n:
		var a := outline[(i + n - 1) % n]
		var b := outline[i]
		var c := outline[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		var n1 := Vector2(e1.y, -e1.x)
		var n2 := Vector2(e2.y, -e2.x)
		var nv := (n1 + n2).normalized()
		normals.append(nv if ccw else -nv)
	# Cortes a lo hondo: el canto se redondea (adelante y atrás se mete hacia
	# adentro y se achica), con un poco de relieve.
	var depth := 4.6
	add_profile(outline, depth * 0.5 + 0.15)
	var slices := [[1.0, 0.55], [0.8, 0.12], [0.3, -0.05], [-0.3, -0.05], [-0.8, 0.12], [-1.0, 0.55]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501
	var rows: Array = []
	for sl in slices:
		var row := PackedVector3Array()
		for i in n:
			var p := outline[i]
			# Las patas no se meten (entran derecho al agua).
			var inset: float = sl[1] * smoothstep(-1.0, 0.5, p.y)
			var q := p - normals[i] * inset + normals[i] * 0.25 * sin(p.y * 1.7 + p.x * 0.9 + float(sl[0]) * 2.0)
			row.append(Vector3(q.x, q.y, float(sl[0]) * depth * 0.5 + rng.randf_range(-0.12, 0.12)))
		rows.append(row)
	var st := _begin()
	st.set_smooth_group(0xFFFFFFFF)
	# Adelante y atrás: el contorno del primer y el último corte, rellenos.
	for end in [0, slices.size() - 1]:
		var row: PackedVector3Array = rows[end]
		var flat := PackedVector2Array()
		for v in row:
			flat.append(Vector2(v.x, v.y))
		var tris := Geometry2D.triangulate_polygon(flat)
		var out := Vector3.BACK if end == 0 else Vector3.FORWARD
		for i in range(0, tris.size(), 3):
			var a := row[tris[i]]
			var b := row[tris[i + 1]]
			var c := row[tris[i + 2]]
			tri(st, a, b, c, _strata((a.y + b.y + c.y) / 3.0, (a.x + b.x) * 0.5), out)
	# Los costados y el túnel, de corte a corte.
	for k in slices.size() - 1:
		var r0: PackedVector3Array = rows[k]
		var r1: PackedVector3Array = rows[k + 1]
		for i in n:
			var j := (i + 1) % n
			if i == 13 or i == n - 1:
				# El piso (de pata a pata, abajo del agua): no hace falta.
				continue
			var nm := (normals[i] + normals[j]).normalized()
			var out := Vector3(nm.x, nm.y, 0.0)
			var mid := (r0[i] + r0[j] + r1[i] + r1[j]) * 0.25
			var col := _strata(mid.y, mid.z)
			tri(st, r0[i], r1[i], r0[j], col, out)
			tri(st, r0[j], r1[i], r1[j], col, out)
	# Sin contorno: en las caras facetadas se veían rayas negras.
	_add_mesh(st, "Rock")
	# Arriba: pasto, helechos y una palmerita.
	var palm := MeshInstance3D.new()
	palm.name = "TopPalm"
	palm.mesh = PalmMesh.build(5601, 3.6, 0.25, 0.5)
	palm.position = Vector3(1.2, 12.4, 0.2)
	add_child(palm)
	_sway.append(palm)
	for k in 4:
		var fern := MeshInstance3D.new()
		fern.mesh = PalmMesh.build(5701 + k, 1.3, 0.0, 0.4, false)
		fern.position = Vector3(-2.6 + k * 1.5, 12.0 + 0.4 * sin(k * 1.7), rng.randf_range(-1.0, 1.0))
		add_child(fern)
	# Gaviotas dando vueltas arriba.
	var bird_mesh := _gull_mesh()
	for k in 3:
		var b := MeshInstance3D.new()
		b.name = "Gull%d" % k
		b.mesh = bird_mesh
		add_child(b)
		_birds.append(b)


## Capas de la roca según la altura: mojada abajo, franjas de arenisca y
## verde arriba (pasto).
static func _strata(y: float, w: float = 0.0) -> Color:
	var a := Color(0.7, 0.5, 0.36)
	var b := Color(0.62, 0.43, 0.31)
	var band := y + 0.25 * sin(w * 0.9)
	var c := a if int(floor(band / 1.6)) % 2 == 0 else b
	if y < 0.5:
		c = c.darkened(0.3)
	if y > 12.1:
		c = Color(0.42, 0.62, 0.3)
	return c


## Gaviota: una V blanca con las puntas grises (mira hacia -Z).
static func _gull_mesh() -> ArrayMesh:
	var st := _begin()
	var white := Color(0.97, 0.97, 0.97)
	var gray := Color(0.55, 0.58, 0.62)
	for side in [-1.0, 1.0]:
		var root := Vector3(0, 0, 0)
		var mid := Vector3(side * 0.45, 0.15, 0.05)
		var tip := Vector3(side * 0.9, -0.05, 0.15)
		for p in [root + Vector3(0, 0, -0.15), mid, root + Vector3(0, 0, 0.15)]:
			st.set_color(white)
			st.add_vertex(p)
		for p in [mid + Vector3(0, 0, -0.12), tip, mid + Vector3(0, 0, 0.12)]:
			st.set_color(gray)
			st.add_vertex(p)
	# Cuerpo.
	for p in [Vector3(0, 0, -0.35), Vector3(0.08, 0, 0.3), Vector3(-0.08, 0, 0.3)]:
		st.set_color(white)
		st.add_vertex(p)
	st.generate_normals()
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()
