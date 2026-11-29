class_name JungleMesh
extends RefCounted
## Plantas de selva armadas por código, cada una en una sola malla (para
## repetirlas con MultiMesh, como las palmeras de PalmMesh):
## - tree: árbol de selva. Tronco que se afina, con raíces que se abren abajo y
##   alguna rama; copa hecha de varias bolas de hojas (low poly). Tres estilos:
##   GIANT (alto y finito con la copa ancha y chata arriba, con lianas
##   colgando), ROUND (mediano, copa redonda) y SMALL (bajito y tupido).
## - bamboo: una mata de cañas de bambú (con sus nudos) que se abren hacia
##   afuera, con hojitas finas arriba.
## - big_leaves: planta de hojas grandes al ras del suelo.
##
## Base en (0, 0, 0). Superficie 0: madera / cañas; superficie 1: hojas.

enum { GIANT, ROUND, SMALL }

const BARK_DARK := Color("2e2118")
const BARK_LIGHT := Color("4f3d2e")
const LEAF_DARK := Color("173f17")
const LEAF_LIGHT := Color("4c8a2a")
const VINE := Color("2f5a1e")
const CANE_DARK := Color("6f8a2a")
const CANE_LIGHT := Color("a9b850")
const CANE_NODE := Color("4f5a22")


## Árbol de selva de `height` m. `leaf`: el verde principal de las hojas.
static func tree(tree_seed: int, height: float, style: int, leaf: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := height * (0.028 if style == GIANT else 0.045)
	# Tronco: una curva suave, apenas torcida.
	var bend := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * height * 0.06
	var top := Vector3(bend.x, height * (0.82 if style == GIANT else 0.62), bend.z)
	var mid := Vector3(bend.x * 0.3, top.y * 0.5, bend.z * 0.3)
	_tube(wood, [Vector3.ZERO, mid, top], [radius * 1.25, radius * 0.85, radius * 0.5], 7, BARK_DARK, BARK_LIGHT)
	# Raíces que se abren abajo (aletas), en los grandes y medianos.
	if style != SMALL:
		var count := 4 if style == GIANT else 3
		for k in count:
			var a := TAU * k / count + rng.randf_range(-0.3, 0.3)
			var out := Vector3(cos(a), 0.0, sin(a))
			_tube(wood, [out * radius * 3.2 + Vector3(0, -0.2, 0), out * radius * 1.4 + Vector3(0, radius * 2.2, 0), Vector3(0, radius * 4.5, 0)],
				[radius * 0.35, radius * 0.45, radius * 0.3], 4, BARK_DARK, BARK_DARK)
	# Ramas que salen de arriba del tronco hacia la copa.
	var crown_r := height * (0.32 if style == GIANT else 0.3 if style == ROUND else 0.38)
	var branches := 4 if style == GIANT else 3
	var crown_pts: Array[Vector3] = []
	for k in branches:
		var a := TAU * k / branches + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(a), 0.0, sin(a))
		var from := top.lerp(mid, rng.randf_range(0.0, 0.35))
		var to := top + out * crown_r * rng.randf_range(0.5, 0.8) + Vector3(0, height * rng.randf_range(0.04, 0.1), 0)
		_tube(wood, [from, (from + to) * 0.5 + Vector3(0, height * 0.04, 0), to], [radius * 0.45, radius * 0.32, radius * 0.18], 5, BARK_DARK, BARK_LIGHT)
		crown_pts.append(to)
	# Copa: bolas de hojas. Los gigantes, chata y ancha (como un paraguas); los
	# otros, más redonda.
	var blobs := 9 if style == GIANT else 7 if style == ROUND else 6
	var flat := 0.5 if style == GIANT else 0.75
	var center := top + Vector3(0, crown_r * (0.15 if style == GIANT else 0.35), 0)
	for k in blobs:
		var p: Vector3
		if k < crown_pts.size():
			p = crown_pts[k] + Vector3(0, crown_r * 0.12, 0)
		else:
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.2, 0.75) * crown_r
			p = center + Vector3(cos(a) * d, rng.randf_range(-0.25, 0.35) * crown_r * flat, sin(a) * d)
		var r := crown_r * rng.randf_range(0.42, 0.62)
		var shade := rng.randf()
		var col := leaf.darkened(0.35).lerp(leaf.lightened(0.1), shade)
		_blob(leaves, p, Vector3(r, r * flat * rng.randf_range(0.8, 1.1), r), col, rng)
	# Lianas colgando de la copa de los gigantes.
	if style == GIANT:
		for k in 5:
			var a := rng.randf() * TAU
			var p := center + Vector3(cos(a), 0.0, sin(a)) * crown_r * rng.randf_range(0.4, 0.85) - Vector3(0, crown_r * 0.2, 0)
			_vine(leaves, p, height * rng.randf_range(0.2, 0.45), rng)
	return _finish(wood, leaves)


## Mata de bambú: `stalks` cañas de hasta `height` m.
static func bamboo(cane_seed: int, height: float, stalks: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = cane_seed
	var canes := SurfaceTool.new()
	canes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in stalks:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var base := out * rng.randf_range(0.0, 0.9)
		var h := height * rng.randf_range(0.6, 1.0)
		var lean := rng.randf_range(0.08, 0.3)
		var r := rng.randf_range(0.07, 0.11)
		# La caña: se abre hacia afuera y se curva arriba.
		var pts: Array[Vector3] = []
		var radii: Array[float] = []
		var segs := 8
		for i in segs + 1:
			var t := float(i) / segs
			pts.append(base + out * (h * lean * t * t) + Vector3(0, h * t, 0))
			radii.append(r * (1.0 - 0.45 * t))
		_tube(canes, pts, radii, 5, CANE_DARK, CANE_LIGHT, CANE_NODE)
		# Hojitas finas en la mitad de arriba.
		for i in range(segs / 2, segs + 1):
			if rng.randf() > 0.75:
				continue
			for j in 3:
				var yaw := rng.randf() * TAU
				var dir := Vector3(cos(yaw), rng.randf_range(-0.5, -0.1), sin(yaw)).normalized()
				_leaf(leaves, pts[i], dir, rng.randf_range(0.7, 1.2), 0.14,
					LEAF_LIGHT.lerp(Color("8fbf4a"), rng.randf()), LEAF_DARK.lerp(LEAF_LIGHT, 0.4))
	return _finish(canes, leaves)


## Planta de hojas grandes (como una oreja de elefante), al ras del suelo.
static func big_leaves(plant_seed: int, size: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = plant_seed
	var stems := SurfaceTool.new()
	stems.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := rng.randi_range(5, 7)
	for k in count:
		var yaw := TAU * k / count + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(yaw), 0.0, sin(yaw))
		var tip := out * size * rng.randf_range(0.35, 0.6) + Vector3(0, size * rng.randf_range(0.5, 0.9), 0)
		_tube(stems, [Vector3.ZERO, tip * 0.5 + Vector3(0, size * 0.1, 0), tip], [0.05, 0.04, 0.03], 4, VINE, LEAF_LIGHT)
		var dir := (out + Vector3(0, rng.randf_range(-0.35, 0.1), 0)).normalized()
		_leaf(leaves, tip, dir, size * rng.randf_range(0.75, 1.0), 0.45, LEAF_DARK.lerp(LEAF_LIGHT, rng.randf_range(0.2, 0.7)), LEAF_DARK)
	return _finish(stems, leaves)


## Árbol gigante de la orilla que se tira sobre el río (el techo de selva, ver
## JungleCanopyPiece). Base en (0, 0, 0) y el río hacia +x: el tronco sube
## inclinándose hacia el agua, las ramas lo cruzan por arriba y la copa (ancha
## y chata, de dos capas de bolas de hojas) va de un poco detrás del tronco
## (sobre la orilla) a x = `reach` y de z = -`half_span` a `half_span`,
## siempre por encima de `ceiling` (lo más bajo
## de las hojas). Las lianas cuelgan largas sobre la orilla y cortas sobre el
## agua. `holes`: qué parte de las bolas de abajo falta (agujeros de luz).
## En `blobs` deja [centro, radios] de cada bola de abajo (lo que tapa el
## cielo) y en `gaps` el centro de cada agujero.
## Hasta dónde llega el tronco hacia el agua (m desde la base).
const OVERHANG_TRUNK := 4.5


static func overhang(tree_seed: int, ceiling: float, reach: float, half_span: float, leaf: Color, holes: float, vine_amount: float, blobs: Array, gaps: Array) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := rng.randf_range(0.95, 1.25)
	# Tronco: sale de la orilla y se va inclinando hacia el agua (unos más
	# derechos, otros más tirados). Llega arriba antes de la pista (a menos de
	# OVERHANG_TRUNK m de la base): sobre el agua solo hay ramas, más altas
	# que el techo.
	var top := Vector3(minf(reach * rng.randf_range(0.1, 0.2), OVERHANG_TRUNK), ceiling * rng.randf_range(0.9, 0.96), rng.randf_range(-2.0, 2.0))
	_tube(wood, [Vector3(0, -0.4, 0), Vector3(reach * 0.02, ceiling * 0.3, 0), Vector3(reach * 0.08, ceiling * 0.58, top.z * 0.5), top],
		[r * 1.4, r, r * 0.82, r * 0.62], 7, BARK_DARK, BARK_LIGHT)
	# Aletas grandes al pie (más del lado de tierra, que lo sostienen).
	for k in 5:
		var a := TAU * k / 5.0 + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0.0, sin(a))
		_tube(wood, [out * r * 3.8 + Vector3(0, -0.3, 0), out * r * 1.6 + Vector3(0, r * 2.4, 0), Vector3(0, r * 5.0, 0)],
			[r * 0.4, r * 0.5, r * 0.32], 4, BARK_DARK, BARK_DARK)
	# Ramas que cruzan por arriba del agua, abiertas en abanico.
	var limbs := 4
	var tips: Array[Vector3] = []
	for k in limbs:
		var z := lerpf(-half_span * 0.75, half_span * 0.75, float(k) / (limbs - 1)) + rng.randf_range(-1.5, 1.5)
		var tip := Vector3(reach * rng.randf_range(0.72, 0.95), ceiling + rng.randf_range(1.6, 2.6), z)
		var mid := Vector3(lerpf(top.x, tip.x, 0.38), ceiling + 1.1, lerpf(top.z, z, 0.5))
		_tube(wood, [top, mid, tip], [r * 0.5, r * 0.34, r * 0.16], 5, BARK_DARK, BARK_LIGHT)
		tips.append(tip)
	# Copa sobre el agua: masas de hojas con bultos (con agujeros entre
	# algunas). Lo más bajo de cada una queda arriba del techo.
	var step := 9.8
	var nx := maxi(int(ceil(reach * 1.05 / step)), 2)
	var nz := maxi(int(ceil(half_span * 2.0 / step)), 2)
	for i in nx:
		for j in nz:
			var x := reach * 1.05 * (float(i) + 0.5) / nx + rng.randf_range(-1.5, 1.5)
			var z := -half_span + half_span * 2.0 * (float(j) + 0.5) / nz + rng.randf_range(-1.5, 1.5)
			if rng.randf() < holes:
				gaps.append(Vector3(x, ceiling, z))
				continue
			var rad := Vector3(rng.randf_range(6.4, 8.2), rng.randf_range(2.6, 3.6), rng.randf_range(6.4, 8.2))
			var c := Vector3(x, ceiling + 0.5 + rad.y * LUMP_LOW + rng.randf_range(0.0, 1.8), z)
			_lump(leaves, c, rad, _canopy_green(leaf, rng), rng)
			_fringe(leaves, c, rad, leaf, rng, x > OVERHANG_TRUNK + 1.0)
			blobs.append([c, rad * 0.9])
	# Detrás del tronco, sobre la orilla: masas más grandes (para que de
	# costado tampoco se vea el cielo).
	var x0 := -reach * 0.55
	for i in 2:
		for j in 2:
			var c := Vector3(x0 * (float(i) + 0.5) / 2.0 + rng.randf_range(-2.0, 2.0), ceiling + rng.randf_range(2.5, 5.0),
				lerpf(-half_span * 0.55, half_span * 0.55, float(j)) + rng.randf_range(-2.0, 2.0))
			var rad := Vector3(rng.randf_range(8.0, 9.8), rng.randf_range(3.2, 4.2), rng.randf_range(8.0, 9.8))
			_lump(leaves, c, rad, _canopy_green(leaf, rng), rng)
			_fringe(leaves, c, rad, leaf, rng, false)
	# Arriba: unas masas más, que le dan espesor (de lejos tapan el cielo).
	for k in 3:
		var c := Vector3(rng.randf_range(x0 * 0.4, reach * 0.9), ceiling + rng.randf_range(5.5, 7.5), rng.randf_range(-half_span, half_span) * 0.7)
		var rad := Vector3(rng.randf_range(5.5, 7.0), rng.randf_range(2.6, 3.4), rng.randf_range(5.5, 7.0))
		_lump(leaves, c, rad, _canopy_green(leaf, rng).lightened(0.08), rng)
	# Lianas: largas sobre la orilla (detrás del tronco), cortas sobre el agua
	# (no llegan a la cámara).
	var count := roundi(6.0 * vine_amount)
	for k in count:
		var over_shore := rng.randf() < 0.55
		var x := rng.randf_range(x0 * 0.8, 1.0) if over_shore else rng.randf_range(OVERHANG_TRUNK + 1.0, reach)
		var p := Vector3(x, ceiling + 0.8, rng.randf_range(-half_span, half_span))
		var length := rng.randf_range(4.0, ceiling * 0.6) if over_shore else rng.randf_range(0.5, 1.5)
		_vine(leaves, p, length, rng, true)
	return _finish(wood, leaves, true)


## Árbol de la selva de lejos (alrededor del mapa, ver JungleCanopyPiece):
## tronco alto y una copa ancha de dos masas de hojas.
static func far_tree(tree_seed: int, height: float, leaf: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(rng.randf_range(-1.0, 1.0), height * 0.7, rng.randf_range(-1.0, 1.0))
	_tube(wood, [Vector3(0, -0.5, 0), top * 0.5, top], [1.2, 0.8, 0.5], 5, BARK_DARK, BARK_LIGHT)
	for k in 2:
		var a := PI * k + rng.randf_range(-0.6, 0.6)
		var c := top + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(2.5, 4.5) + Vector3(0, rng.randf_range(1.0, 4.0), 0)
		var w := rng.randf_range(8.5, 11.0)
		var rad := Vector3(w, w * rng.randf_range(0.42, 0.55), w * rng.randf_range(0.85, 1.1))
		_lump(leaves, c, rad, _canopy_green(leaf, rng).darkened(0.1), rng)
	return _finish(wood, leaves, true)


## La pared de selva del fondo (ver JungleCanopyPiece): una columna de masas
## de hojas bastas, desde el suelo hasta `height`, sin huecos (de lejos no se
## tiene que ver el cielo entre los troncos).
static func far_wall(tree_seed: int, height: float, leaf: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(wood, [Vector3(0, -0.5, 0), Vector3(0, height * 0.5, 0)], [1.0, 0.6], 4, BARK_DARK, BARK_DARK)
	var levels := 4
	for k in levels:
		var y := height * (float(k) + 0.5) / levels
		var w := rng.randf_range(8.5, 11.0) * (1.0 - 0.15 * k / levels)
		var c := Vector3(rng.randf_range(-2.0, 2.0), y, rng.randf_range(-2.0, 2.0))
		_lump(leaves, c, Vector3(w, height / levels * 0.85, w * rng.randf_range(0.85, 1.1)), _canopy_green(leaf, rng).darkened(0.2), rng, true)
	return _finish(wood, leaves, true)


## Hasta dónde baja una masa de hojas, en radios (de su centro para abajo).
const LUMP_LOW := 0.85
## Icosaedro partido una vez (42 puntos, 80 triángulos): la base de cada masa
## de hojas. Se arma una sola vez.
static var _ico_pts := PackedVector3Array()
static var _ico_tris := PackedInt32Array()
static var _ico0_tris := PackedInt32Array()


static func _ico() -> void:
	if not _ico_pts.is_empty():
		return
	var t := (1.0 + sqrt(5.0)) / 2.0
	var pts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in pts.size():
		pts[i] = pts[i].normalized()
	var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for f in faces:
		_ico0_tris.append(f)
	var mid := {}
	var half := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not mid.has(key):
			mid[key] = pts.size()
			pts.append((pts[a] + pts[b]).normalized())
		return mid[key]
	for i in range(0, faces.size(), 3):
		var a: int = faces[i]
		var b: int = faces[i + 1]
		var c: int = faces[i + 2]
		var ab: int = half.call(a, b)
		var bc: int = half.call(b, c)
		var ca: int = half.call(c, a)
		for tri in [[a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca]]:
			for v in tri:
				_ico_tris.append(v)
	_ico_pts = PackedVector3Array(pts)


## Una masa de hojas: una esfera con bultos (no una pelota perfecta), más chata
## abajo, con sombreado suave. Arriba más clara, abajo más oscura y con manchas
## de otros verdes. Lo más bajo queda a LUMP_LOW radios del centro.
static func _lump(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, rng: RandomNumberGenerator, rough: bool = false) -> void:
	_ico()
	var ph: Array[float] = []
	for k in 6:
		ph.append(rng.randf() * TAU)
	var light := col.lightened(0.2).lerp(Color("9bbf3a"), 0.15)
	var dark := col.darkened(0.45)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for d in _ico_pts:
		var bump := 1.0 + 0.17 * sin(d.x * 3.1 + ph[0]) * cos(d.z * 2.7 + ph[1]) + 0.11 * sin(d.y * 4.3 + d.x * 2.1 + ph[2]) + 0.07 * sin(d.z * 6.9 + d.y * 3.0 + ph[3])
		var e := d * bump
		# Abajo más chata (pero no lisa).
		if e.y < -0.5:
			e.y = lerpf(e.y, -0.5, 0.6)
		e.y = maxf(e.y, -LUMP_LOW)
		verts.append(c + Vector3(e.x * r.x, e.y * r.y, e.z * r.z))
		norms.append(Vector3(e.x / r.x, e.y / r.y, e.z / r.z).normalized())
		var cc := dark.lerp(light, clampf(d.y * 0.6 + 0.5, 0.0, 1.0))
		var patch := sin(d.x * 5.0 + ph[4]) * sin(d.z * 4.0 + ph[5])
		if patch > 0.5:
			cc = cc.lerp(Color("6f9a28"), 0.3)
		elif patch < -0.55:
			cc = cc.darkened(0.18)
		cols.append(cc)
	var tris := _ico0_tris if rough else _ico_tris
	# Godot toma de frente los triángulos en sentido horario: se dan vuelta.
	for i in range(0, tris.size(), 3):
		for k in [0, 2, 1]:
			var v := tris[i + k]
			st.set_normal(norms[v])
			st.set_color(cols[v])
			st.add_vertex(verts[v])


## Hojas sueltas que cuelgan del borde de una masa (la recortan: así no se ve
## como una pelota). `low`: sobre el agua, más cortas (no llegan a la cámara).
static func _fringe(st: SurfaceTool, c: Vector3, r: Vector3, leaf: Color, rng: RandomNumberGenerator, low: bool) -> void:
	for k in 5:
		var a := rng.randf() * TAU
		var at := c + Vector3(cos(a) * r.x * 0.82, -r.y * 0.35, sin(a) * r.z * 0.82)
		var dir := Vector3(cos(a), -0.55 if low else -0.9, sin(a)).normalized()
		var length := rng.randf_range(1.1, 1.6) if low else rng.randf_range(1.8, 3.0)
		var col := leaf.darkened(0.25).lerp(leaf.lightened(0.25), rng.randf())
		_frond(st, at, dir, length, rng.randf_range(0.34, 0.46), col, leaf.darkened(0.4))


## Una hoja grande colgando: ancha en el medio y con la punta que se dobla
## para abajo (con su normal para la luz).
static func _frond(st: SurfaceTool, at: Vector3, dir: Vector3, length: float, width: float, col: Color, base: Color) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var mid := at + dir * length * 0.5
	var bent := (dir + Vector3(0, -0.8, 0)).normalized()
	var tip := mid + bent * length * 0.5
	var w := side * length * width
	var w2 := side * length * width * 0.6
	var mid2 := mid + bent * length * 0.25 + Vector3(0, length * width * 0.15, 0)
	var n := (Vector3.UP + dir * 0.3).normalized()
	for v in [[at, base], [mid + w, col], [mid, col], [at, base], [mid, col], [mid - w, col],
			[mid, col], [mid + w, col], [mid2 + w2, col], [mid, col], [mid2 + w2, col], [mid2, col],
			[mid, col], [mid2, col], [mid2 - w2, col], [mid, col], [mid2 - w2, col], [mid - w, col],
			[mid2, col], [mid2 + w2, col], [tip, col], [mid2, col], [tip, col], [mid2 - w2, col]]:
		st.set_normal(n)
		st.set_color(v[1])
		st.add_vertex(v[0])



## Un verde de copa de selva: del oscuro al verde vivo, alguno amarillento.
static func _canopy_green(leaf: Color, rng: RandomNumberGenerator) -> Color:
	var c := leaf.darkened(0.2).lerp(leaf.lightened(0.3), rng.randf())
	if rng.randf() < 0.2:
		c = c.lerp(Color("6f8f22"), 0.35)
	# Más saturado que las hojas de siempre (abajo de la copa casi no le da el sol).
	c.s = minf(c.s * 1.25, 1.0)
	return c


# ------------------------------------------------------------------ partes

## Un tubo por los puntos `pts` (con su radio en cada uno). Con `node` pinta un
## anillo oscuro en cada punto (los nudos del bambú).
static func _tube(st: SurfaceTool, pts: Array, radii: Array, sides: int, dark: Color, light: Color, node: Color = Color(0, 0, 0, 0)) -> void:
	var rings: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var dir: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := dir.cross(Vector3.FORWARD if absf(dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir).normalized()
		var ring: Array[Vector3] = []
		for k in sides:
			var a := TAU * k / sides
			ring.append(p + (side * cos(a) + up * sin(a)) * float(radii[i]))
		rings.append(ring)
	for i in pts.size() - 1:
		var a: Array[Vector3] = rings[i]
		var b: Array[Vector3] = rings[i + 1]
		for k in sides:
			var k2 := (k + 1) % sides
			var shade := 0.5 + 0.5 * cos(TAU * k / sides)
			var c := dark.lerp(light, shade)
			var cb := c
			if node.a > 0.0:
				# Abajo de cada tramo, el nudo (más oscuro).
				c = node
			for v in [[a[k], c], [b[k], cb], [b[k2], cb], [a[k], c], [b[k2], cb], [a[k2], c]]:
				st.set_color(v[1])
				st.add_vertex(v[0])


## Una bola de hojas (esfera chata, con los vértices movidos un poco al azar
## para que no se vea perfecta).
static func _blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, rng: RandomNumberGenerator) -> void:
	var lat := 4
	var lon := 7
	var grid: Array = []
	for i in lat + 1:
		var row: Array[Vector3] = []
		var th := PI * i / lat
		for j in lon:
			var ph := TAU * j / lon + (0.4 if i % 2 == 1 else 0.0)
			var jitter := 1.0 if i == 0 or i == lat else rng.randf_range(0.85, 1.12)
			row.append(c + Vector3(sin(th) * cos(ph) * r.x, cos(th) * r.y, sin(th) * sin(ph) * r.z) * jitter)
		grid.append(row)
	var top := col.lightened(0.12)
	var bottom := col.darkened(0.3)
	for i in lat:
		for j in lon:
			var j2 := (j + 1) % lon
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i][j2]
			var d: Vector3 = grid[i + 1][j]
			var e: Vector3 = grid[i + 1][j2]
			var shade := top.lerp(bottom, float(i) / lat)
			for v in [a, d, e, a, e, b]:
				st.set_color(shade)
				st.add_vertex(v)


## Una hoja larga (rombo con un pliegue en el medio) que sale de `at` hacia `dir`.
static func _leaf(st: SurfaceTool, at: Vector3, dir: Vector3, length: float, width: float, col: Color, base: Color) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var mid := at + dir * length * 0.45 + Vector3(0, -length * 0.06, 0)
	var tip := at + dir * length + Vector3(0, -length * 0.2, 0)
	var w := side * length * width
	var fold := Vector3(0, length * width * 0.25, 0)
	for v in [[at, base], [mid + w, col], [mid + fold, col], [mid + fold, col], [mid + w, col], [tip, col],
			[at, base], [mid + fold, col], [mid - w, col], [mid + fold, col], [tip, col], [mid - w, col]]:
		st.set_color(v[1])
		st.add_vertex(v[0])


## Una liana que cuelga de `at` (una tira finita que baja haciendo eses).
static func _vine(st: SurfaceTool, at: Vector3, length: float, rng: RandomNumberGenerator, lit: bool = false) -> void:
	var segs := 6
	var sway := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 0.4
	var prev := at
	for i in range(1, segs + 1):
		var t := float(i) / segs
		var p := at + Vector3(0, -length * t, 0) + sway * sin(t * PI * 1.5)
		var w := Vector3(0.06, 0, 0.06)
		for v in [prev - w, p - w, p + w, prev - w, p + w, prev + w]:
			if lit:
				st.set_normal(Vector3.UP)
			st.set_color(VINE)
			st.add_vertex(v)
		prev = p


## Arma la malla con sus dos superficies (madera y hojas), sin contorno (como
## las palmeras) y con las hojas de las dos caras.
## `lit`: las hojas ya traen sus normales (masas con sombreado suave).
static func _finish(wood: SurfaceTool, leaves: SurfaceTool, lit: bool = false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	wood.generate_normals()
	var wood_mat := ToonMaterial.make(Color.WHITE, 0.0)
	wood_mat.vertex_color_use_as_albedo = true
	wood.set_material(wood_mat)
	wood.commit(mesh)
	if not lit:
		leaves.generate_normals()
	var leaf_mat := ToonMaterial.make(Color.WHITE, 0.0)
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.set_material(leaf_mat)
	leaves.commit(mesh)
	return mesh
