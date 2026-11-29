class_name JungleMesh
extends RefCounted
## El bambú de la selva, armado por código en una sola malla (para repetirlo
## con MultiMesh): una mata de cañas (con sus nudos) que se abren hacia
## afuera, con hojitas finas arriba.
##
## Los árboles y las demás plantas de la selva están hechos con Blender (ver
## JungleModels y tools/models/jungle.py).
##
## Base en (0, 0, 0). Superficie 0: cañas; superficie 1: hojas.

const LEAF_DARK := Color("173f17")
const LEAF_LIGHT := Color("4c8a2a")
const CANE_DARK := Color("6f8a2a")
const CANE_LIGHT := Color("a9b850")
const CANE_NODE := Color("4f5a22")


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


## Arma la malla con sus dos superficies (madera y hojas), sin contorno (como
## las palmeras) y con las hojas de las dos caras.
static func _finish(wood: SurfaceTool, leaves: SurfaceTool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	wood.generate_normals()
	var wood_mat := ToonMaterial.make(Color.WHITE, 0.0)
	wood_mat.vertex_color_use_as_albedo = true
	wood.set_material(wood_mat)
	wood.commit(mesh)
	leaves.generate_normals()
	var leaf_mat := ToonMaterial.make(Color.WHITE, 0.0)
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.set_material(leaf_mat)
	leaves.commit(mesh)
	return mesh
