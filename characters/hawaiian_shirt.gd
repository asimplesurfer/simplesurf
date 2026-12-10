class_name HawaiianShirt
extends RefCounted
## Camisa hawaiana abierta: una tela con grosor que envuelve el torso por fuera
## (pecho, cintura, hombros, panza y la parte de arriba del short), abierta
## adelante, con solapas, gastada. Se arma a la medida de cada cuerpo: en cada
## altura se mide hasta dónde llega el cuerpo en cada dirección (cortes de los
## elipsoides de las piezas) y la tela va un poco más afuera, más suelta abajo.
##
## Flamea con el viento: lo hace el shader (hawaiian_shirt.gdshader), con el
## viento aparente que le pasa SurferKit cada cuadro (ver set_wind).

const SHADER := preload("res://characters/hawaiian_shirt.gdshader")
## Distancia a la piel y grosor de la tela.
const GAP := 0.035
const THICK := 0.014
## Cuánto más suelta va abajo (en el ruedo).
const LOOSE := 0.035
## Cuánto baja el ruedo por debajo de donde asoma el short.
const HEM_BELOW_SHORTS := 0.06
## Medio ancho del cuello (arriba de todo la camisa llega hasta acá).
const NECK_R := 0.19
const ROWS := 34
const COLS := 48
## Solapas: desde qué altura (0 ruedo ... 1 cuello) y qué ancho.
const LAPEL_FROM := 0.55
const LAPEL_W := 0.085
const LAPEL_COLS := 4
## Radio de referencia para el estampado (metros de tela alrededor).
const PRINT_R := 0.36
const NODE_NAME := "HawaiianShirt"
## Medidas por pieza a lo alto (ver _add_shape) y direcciones para la
## envolvente de cada corte.
const PROFILE_N := 25
const HULL_SAMPLES := 72


## Las piezas del cuerpo (antes de juntarlas), en el espacio del torso: ver
## _add_shape.
static func measure(torso: Node3D, hips: Node3D) -> Array:
	var shapes := []
	var torso_inv := _to_char(torso).affine_inverse()
	for mi in torso.find_children("*_fill", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var kind := String(inst.name).trim_suffix("_fill")
		if kind in ["Chest", "Waist", "DeltL", "DeltR", "Egg"]:
			_add_shape(shapes, torso_inv * _to_char(inst), inst, kind)
	for mi in hips.find_children("*_fill", "MeshInstance3D", true, false):
		_add_shape(shapes, torso_inv * _to_char(mi as Node3D), mi as MeshInstance3D, "hips")
	return shapes


## [centro, medio tamaño, perfil, nombre]. El perfil: a cada altura (de
## abajo a arriba, PROFILE_N medidas), qué parte del medio tamaño ocupa el
## corte (1 = todo el ancho); las piezas no son elipsoides justos (la cintura
## es casi un cilindro, la panza es más ancha abajo).
static func _add_shape(shapes: Array, xf: Transform3D, inst: MeshInstance3D, kind: String) -> void:
	var box := inst.mesh.get_aabb()
	var center := box.get_center()
	var half := box.size * 0.5
	var prof := PackedFloat32Array()
	prof.resize(PROFILE_N)
	for v in (inst.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		var q := (v - center) / half
		var k := Vector2(q.x, q.z).length()
		var b := (clampf(q.y, -1.0, 1.0) * 0.5 + 0.5) * (PROFILE_N - 1)
		for i in [int(floor(b)), int(ceil(b))]:
			prof[i] = maxf(prof[i], k)
	# Alturas sin vértices (el medio de la cintura, que es casi un cilindro):
	# lo que hay entre las medidas de al lado.
	for i in PROFILE_N:
		if prof[i] > 0.0:
			continue
		var lo := i - 1
		while lo >= 0 and prof[lo] <= 0.0:
			lo -= 1
		var hi := i + 1
		while hi < PROFILE_N and prof[hi] <= 0.0:
			hi += 1
		if lo >= 0 and hi < PROFILE_N:
			prof[i] = lerpf(prof[lo], prof[hi], float(i - lo) / (hi - lo))
	shapes.append([xf * center, half * xf.basis.get_scale(), prof, kind])


## Transformación del nodo hasta la raíz de la escena (sin la del personaje).
static func _to_char(node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n is Node3D and String(n.name) != "Character":
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Arma la camisa como hija de `torso`. `belly` = cuánto de panza redonda
## (0..1): con panza va más abierta y más suelta. `to_char` = del torso al
## personaje (para el grosor del contorno).
static func build(torso: Node3D, shapes: Array, base: Color, flowers: Color, belly: float,
		to_char: Basis) -> MeshInstance3D:
	# Alturas: del ruedo (abajo de donde asoma el short) al cuello.
	var span := span_of(shapes)
	var hem := span.x
	var top := span.y
	var g := {"verts": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(),
		"colors": PackedColorArray(), "tris": PackedInt32Array()}
	# Tela: filas de abajo para arriba, columnas desde el borde izquierdo de la
	# abertura, por la espalda, hasta el derecho.
	var outer := []
	var opening := []
	var hulls := []
	for i in ROWS + 1:
		var h := _row_h(i)
		var y := lerpf(hem, top, h)
		var hull := _hull_at(shapes, y)
		hulls.append(hull)
		var gap := _gap(h, belly)
		var front := _hull_reach(hull, 0.0) + gap
		var w := _open_width(h, belly)
		var a0 := asin(clampf(w / maxf(front, 0.05), 0.0, 0.9))
		opening.append(a0)
		var row := []
		for j in COLS + 1:
			var a := lerpf(a0, TAU - a0, j / float(COLS))
			row.append(_on_hull(hull, y, a, gap))
		outer.append(row)
	var info := func(i: int, j: int) -> Array:
		var h := _row_h(i)
		var a0: float = opening[i]
		var a := lerpf(a0, TAU - a0, j / float(COLS))
		return [_freedom(h, minf(a - a0, TAU - a0 - a)), Vector2(a * PRINT_R, lerpf(hem, top, h))]
	_slab(g, outer, info)
	# Solapas: sobre la tela, al lado de la abertura, de la mitad del pecho al cuello.
	for side in [1.0, -1.0]:
		var lap := []
		var lap_info := []
		var first := 0
		while _row_h(first) < LAPEL_FROM:
			first += 1
		for i in range(first, ROWS + 1):
			var h := _row_h(i)
			var y := lerpf(hem, top, h)
			var gap := _gap(h, belly)
			var a0: float = opening[i]
			var lw := LAPEL_W * smoothstep(LAPEL_FROM, LAPEL_FROM + 0.3, h)
			var hull: PackedVector2Array = hulls[i]
			var front := _hull_reach(hull, 0.0) + gap
			var arc := maxf(lw / maxf(front, 0.05), 0.004)
			var row := []
			var row_info := []
			for k in LAPEL_COLS + 1:
				var t := k / float(LAPEL_COLS)
				var a := a0 + arc * t if side > 0.0 else TAU - a0 - arc * t
				var p: Vector3 = _on_hull(hull, y, a, gap + THICK + 0.004)
				row.append(p)
				row_info.append([_freedom(h, 0.0), Vector2(a * PRINT_R, y)])
			lap.append(row if side > 0.0 else _reversed(row))
			lap_info.append(row_info if side > 0.0 else _reversed(row_info))
		_slab(g, lap, func(i: int, j: int) -> Array: return lap_info[i][j])
	var mesh := ArrayMesh.new()
	var normals := _normals(g.verts, g.tris)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = g.verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = g.colors
	arrays[Mesh.ARRAY_TEX_UV] = g.uv
	arrays[Mesh.ARRAY_TEX_UV2] = g.uv2
	arrays[Mesh.ARRAY_INDEX] = g.tris
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Contorno: la tela inflada y dada vuelta, con los mismos pesos (flamea igual).
	var hull := [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	SurferKit.append_hull(hull, g.verts, normals, g.tris, to_char, SurferKit.OUTLINE_WIDTH)
	var hull_arrays := []
	hull_arrays.resize(Mesh.ARRAY_MAX)
	hull_arrays[Mesh.ARRAY_VERTEX] = hull[0]
	hull_arrays[Mesh.ARRAY_NORMAL] = hull[1]
	hull_arrays[Mesh.ARRAY_TEX_UV] = g.uv
	hull_arrays[Mesh.ARRAY_TEX_UV2] = g.uv2
	hull_arrays[Mesh.ARRAY_INDEX] = hull[2]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hull_arrays)
	var cloth := ShaderMaterial.new()
	cloth.shader = SHADER
	cloth.set_shader_parameter("base_color", base)
	cloth.set_shader_parameter("flower_color", flowers)
	var line := ShaderMaterial.new()
	line.shader = SHADER
	line.set_shader_parameter("outline", true)
	mesh.surface_set_material(0, cloth)
	mesh.surface_set_material(1, line)
	var mi := MeshInstance3D.new()
	mi.name = NODE_NAME
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Los vértices se mueven en el shader (flamea).
	mi.extra_cull_margin = 0.3
	torso.add_child(mi)
	return mi


## Alturas de la camisa en el torso: (ruedo, cuello). Arriba llega hasta el
## cuello (o hasta arriba de los hombros, si los tiene); abajo, un poco más
## abajo de donde el short asoma por fuera de la panza.
static func span_of(shapes: Array) -> Vector2:
	var chest: Array = shapes[0]
	var body := []
	var shorts := []
	var shoulders := -INF
	for sh in shapes:
		if sh[3] == "Chest":
			chest = sh
		if String(sh[3]).begins_with("Delt"):
			shoulders = maxf(shoulders, (sh[0] as Vector3).y + (sh[1] as Vector3).y)
		(shorts if sh[3] == "hips" else body).append(sh)
	var cc: Vector3 = chest[0]
	var cr: Vector3 = chest[1]
	var top := maxf(cc.y + cr.y * sqrt(maxf(1.0 - pow(NECK_R / cr.x, 2.0), 0.0)), shoulders + 0.01)
	return Vector2(_shorts_from(body, shorts, cc.y) - HEM_BELOW_SHORTS, top)


## Altura (0 ruedo ... 1 cuello) de la fila i: más juntas arriba (los hombros
## son casi planos y ahí la tela tiene que seguir bien la forma).
static func _row_h(i: int) -> float:
	return 1.0 - pow(1.0 - i / float(ROWS), 1.6)


## Distancia de la cara de afuera de la camisa al cuerpo, a la altura h.
static func outer_gap(h: float, belly: float) -> float:
	return _gap(h, belly) + THICK


## Altura desde la que el short asoma por fuera de la panza (bajando desde
## `from`): donde llega más lejos que el cuerpo, en promedio alrededor.
static func _shorts_from(body: Array, shorts: Array, from: float) -> float:
	var y := from
	while y > from - 1.2:
		var b := 0.0
		var s := 0.0
		for k in 8:
			var a := k * TAU / 8.0
			b += _reach(body, y, a)
			s += _reach(shorts, y, a)
		if s >= b - 0.08:
			return y
		y -= 0.01
	return y


## Viento aparente (en el espacio del torso, de largo 0..1): lo que flamea.
static func set_wind(mi: MeshInstance3D, wind: Vector3) -> void:
	for s in 2:
		(mi.mesh.surface_get_material(s) as ShaderMaterial).set_shader_parameter("wind", wind)


## Distancia de la tela a la piel: más suelta abajo y con panza.
static func _gap(h: float, belly: float) -> float:
	return GAP + LOOSE * (1.0 - smoothstep(0.0, 0.45, h)) + 0.02 * belly


## Medio ancho de la abertura de adelante: más abierta abajo (y con panza) y
## en V arriba (el cuello abierto).
static func _open_width(h: float, belly: float) -> float:
	return 0.095 + 0.04 * (1.0 - h) + 0.1 * smoothstep(0.62, 0.97, h) + 0.08 * belly * (1.0 - h)


## Cuánto se suelta al flamear (va en la UV): x = qué tan abajo (el ruedo
## se suelta del todo, de la mitad del pecho para arriba nada); y = qué tan
## cerca de la abertura (los paños de adelante se abren como puertas).
## `from_edge` = ángulo hasta el borde de la abertura.
static func _freedom(h: float, from_edge: float) -> Vector2:
	return Vector2(1.0 - smoothstep(0.0, 0.6, h), 1.0 - smoothstep(0.0, 1.4, from_edge))


## Corte del cuerpo a la altura y, como lo cubre una tela estirada: la
## envolvente (sin huecos, por ejemplo entre el pecho y los hombros), en el
## plano (x, z), en orden alrededor.
static func _hull_at(shapes: Array, y: float) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	for k in HULL_SAMPLES:
		var a := k * TAU / HULL_SAMPLES
		var d := _reach(shapes, y, a)
		pts.append(Vector2(sin(a), cos(a)) * maxf(d, 0.02))
	pts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x or (p.x == q.x and p.y < q.y))
	var hull: Array[Vector2] = []
	for pass_i in 2:
		var start := hull.size()
		var list := pts if pass_i == 0 else _reversed(pts)
		for p in list:
			while hull.size() >= start + 2 and (hull[-1] - hull[-2]).cross(p - hull[-2]) <= 0.0:
				hull.pop_back()
			hull.append(p)
		hull.pop_back()
	return PackedVector2Array(hull)


## Distancia desde el eje hasta la envolvente, en la dirección a.
static func _hull_reach(hull: PackedVector2Array, a: float) -> float:
	var dir := Vector2(sin(a), cos(a))
	var best := 0.0
	for k in hull.size():
		var p := hull[k]
		var q := hull[(k + 1) % hull.size()]
		var e := q - p
		var den := dir.cross(e)
		if absf(den) < 1e-8:
			continue
		var t := p.cross(e) / den
		var u := p.cross(dir) / den
		if t > 0.0 and u >= -1e-4 and u <= 1.0001:
			best = maxf(best, t)
	return best


## Punto de la tela a la altura y, en la dirección a (0 = adelante), `gap`
## afuera de la envolvente del cuerpo.
static func _on_hull(hull: PackedVector2Array, y: float, a: float, gap: float) -> Vector3:
	var d := _hull_reach(hull, a) + gap
	return Vector3(sin(a) * d, y, cos(a) * d)


## Hasta dónde llega el cuerpo desde el eje del torso, a la altura y, en la
## dirección a (el corte de cada elipsoide es una elipse; la más lejana).
static func _reach(shapes: Array, y: float, a: float) -> float:
	var dx := sin(a)
	var dz := cos(a)
	var best := 0.0
	for sh in shapes:
		var c: Vector3 = sh[0]
		var r: Vector3 = sh[1]
		var qy := (y - c.y) / r.y
		if absf(qy) >= 1.0:
			continue
		var prof: PackedFloat32Array = sh[2]
		var b := (qy * 0.5 + 0.5) * (PROFILE_N - 1)
		var i0 := int(floor(b))
		var k := lerpf(prof[i0], prof[mini(i0 + 1, PROFILE_N - 1)], b - i0)
		if k <= 0.001:
			continue
		var ea := r.x * k
		var eb := r.z * k
		var px := -c.x
		var pz := -c.z
		var qa := dx * dx / (ea * ea) + dz * dz / (eb * eb)
		var qb := 2.0 * (px * dx / (ea * ea) + pz * dz / (eb * eb))
		var qc := px * px / (ea * ea) + pz * pz / (eb * eb) - 1.0
		var disc := qb * qb - 4.0 * qa * qc
		if disc < 0.0:
			continue
		best = maxf(best, (-qb + sqrt(disc)) / (2.0 * qa))
	return best


static func _reversed(a: Array) -> Array:
	var out := a.duplicate()
	out.reverse()
	return out


## Agrega una lámina con grosor: `outer` = filas de puntos de la cara de
## afuera; la de adentro va THICK hacia el cuerpo, y los cuatro bordes se
## cierran (así el contorno la rodea entera). `info(i, j)` = [cuánto se suelta,
## coordenadas del estampado].
static func _slab(g: Dictionary, outer: Array, info: Callable) -> void:
	var rows := outer.size()
	var cols := (outer[0] as Array).size()
	var base: int = (g.verts as PackedVector3Array).size()
	var count := rows * cols
	var nrm := []
	for i in rows:
		for j in cols:
			var p: Vector3 = outer[i][j]
			var tj: Vector3 = outer[i][mini(j + 1, cols - 1)] - outer[i][maxi(j - 1, 0)]
			var ti: Vector3 = outer[mini(i + 1, rows - 1)][j] - outer[maxi(i - 1, 0)][j]
			var n := ti.cross(tj).normalized()
			if n.dot(Vector3(p.x, 0.0, p.z)) < 0.0:
				n = -n
			nrm.append(n)
	for side in 2:
		for i in rows:
			for j in cols:
				var p: Vector3 = outer[i][j]
				var n: Vector3 = nrm[i * cols + j]
				g.verts.append(p if side == 0 else p - n * THICK)
				var inf: Array = info.call(i, j)
				g.uv.append(inf[0])
				g.uv2.append(inf[1])
				g.colors.append(Color(0, 0, 0) if side == 0 else Color(1, 0, 0))
	var verts: PackedVector3Array = g.verts
	var tris: PackedInt32Array = g.tris
	for i in rows - 1:
		for j in cols - 1:
			var a := base + i * cols + j
			var b := a + 1
			var c := a + cols + 1
			var d := a + cols
			var out: Vector3 = nrm[i * cols + j]
			AvatarFeatures._quad(tris, verts, a, b, c, d, out)
			AvatarFeatures._quad(tris, verts, a + count, b + count, c + count, d + count, -out)
	# Bordes: ruedo, cuello y los dos lados.
	for j in cols - 1:
		for edge in [[0, -1.0], [rows - 1, 1.0]]:
			var i: int = edge[0]
			var a := base + i * cols + j
			var up: Vector3 = (outer[mini(i + 1, rows - 1)][j] - outer[maxi(i - 1, 0)][j]) * float(edge[1])
			AvatarFeatures._quad(tris, verts, a, a + 1, a + 1 + count, a + count, up)
	for i in rows - 1:
		for edge in [[0, -1.0], [cols - 1, 1.0]]:
			var j: int = edge[0]
			var a := base + i * cols + j
			var along: Vector3 = (outer[i][mini(j + 1, cols - 1)] - outer[i][maxi(j - 1, 0)]) * float(edge[1])
			AvatarFeatures._quad(tris, verts, a, a + cols, a + cols + count, a + count, along)
	g.tris = tris


## Normales suaves (promedio de las caras): el contorno no se corta en los bordes.
static func _normals(verts: PackedVector3Array, tris: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, tris.size(), 3):
		var n := -(verts[tris[t + 1]] - verts[tris[t]]).cross(verts[tris[t + 2]] - verts[tris[t]])
		for k in 3:
			normals[tris[t + k]] += n
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length() > 0.0 else Vector3.UP
	return normals
