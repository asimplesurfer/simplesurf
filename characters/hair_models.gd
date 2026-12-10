class_name HairModels
extends RefCounted
## Los peinados modelados con Blender (tools/models/hair.py):
## assets/models/hair/<nombre>.glb, uno por peinado, al final de la lista del
## creador (CharacterData.HAIR_STYLES, desde FIRST).
##
## Cada uno es una sola malla con color por vértice (sombra, moño, líneas) y,
## en la UV, cómo se mueve cada vértice (ver hair_model.gdshader): la parte de
## arriba va con la cabeza, la de abajo sigue al pecho (así el pelo largo no
## se mete en los hombros cuando la cabeza gira) y las puntas se balancean con
## el resorte del pelo. El personaje (SurferKit) le pasa cada cuadro cómo
## están el pecho y el resorte (ver update).
##
## Va en el grupo de la cabeza (no en el del pelo, que gira entero): lo que
## está apoyado en el cráneo no se mueve.
##
## Al armarlo se acomoda al personaje: se corre para afuera si el cuerpo es
## más grande que el de referencia (_fit) y, con un sombrero que tapa toda la
## cabeza, lo que sobresale arriba (rodete, cola alta) queda debajo (_under_hat).

const FOLDER := "res://assets/models/hair/"
## El primero de estos en CharacterData.HAIR_STYLES (los demás siguen en orden).
const FIRST := 19
const MODELS := [
	"lacio_raya_medio", "flequillo_recto", "ondulado", "melena_hombros", "cola_alta",
	"trenza_costado", "raya_costado", "rodete", "media_cola", "melena_leyenda",
]
## Barba de Blender (CharacterData.FACE_EXTRAS: la "Barba de leyenda"): se arma
## igual que un pelo, del color del pelo.
const BEARD := "barba_leyenda"
const SHADER := preload("res://characters/hair_model.gdshader")
const NODE_NAME := "HairModel"
const BEARD_NODE := "BeardModel"
## Color de las gomitas y moños (y otro si el pelo es rosa: si no, no se ve).
const TIE := Color("#ff4f8b")
const TIE_ON_PINK := Color("#3fc5e8")

## Mallas leídas (nombre -> {verts, normals, colors, uvs, indices, solid}).
static var _sources := {}

## Ajuste al cuerpo: el torso se mide en franjas de altura y direcciones (el
## radio más grande de cada una, en el espacio del torso; ver body_profile).
## El pelo se modeló sobre el cuerpo flaco de peso 0.1 con bikini
## (REF_PROFILE); con un cuerpo más grande, lo que cuelga sobre la espalda y el
## pecho se corre para afuera lo necesario (ver _fit), así no se mete adentro.
const BAND_Y0 := -0.5
const BAND_STEP := 0.1
const BANDS := 12
const SECTORS := 16
## Hasta dónde de la copa del sombrero se mete lo que sobresale (1 = el borde;
## un poco menos, así el contorno del pelo tampoco asoma).
const HAT_INSIDE := 0.92
## Aire entre el pelo y el cuerpo (los dos contornos y un poco más).
const FIT_GAP := 0.06
const REF_PROFILE: Array[float] = [
	0.157, 0.167, 0.173, 0.173, 0.172, 0.162, 0.145, 0.128, 0.128, 0.145, 0.162, 0.172, 0.173, 0.173, 0.167, 0.157,
	0.191, 0.198, 0.213, 0.213, 0.212, 0.201, 0.181, 0.162, 0.162, 0.181, 0.201, 0.212, 0.213, 0.213, 0.198, 0.191,
	0.191, 0.198, 0.213, 0.213, 0.212, 0.201, 0.181, 0.162, 0.162, 0.181, 0.201, 0.212, 0.213, 0.213, 0.198, 0.191,
	0.191, 0.209, 0.232, 0.239, 0.238, 0.227, 0.200, 0.174, 0.174, 0.200, 0.227, 0.238, 0.239, 0.232, 0.209, 0.191,
	0.191, 0.219, 0.252, 0.265, 0.265, 0.252, 0.219, 0.186, 0.186, 0.219, 0.252, 0.265, 0.265, 0.252, 0.219, 0.191,
	0.349, 0.406, 0.427, 0.427, 0.427, 0.427, 0.347, 0.287, 0.287, 0.347, 0.427, 0.427, 0.427, 0.427, 0.406, 0.349,
	0.349, 0.406, 0.427, 0.427, 0.427, 0.427, 0.347, 0.287, 0.287, 0.347, 0.427, 0.427, 0.427, 0.427, 0.406, 0.349,
	0.341, 0.366, 0.369, 0.369, 0.369, 0.369, 0.301, 0.251, 0.251, 0.301, 0.369, 0.369, 0.369, 0.369, 0.366, 0.341,
	0.336, 0.336, 0.337, 0.354, 0.354, 0.337, 0.294, 0.249, 0.249, 0.294, 0.337, 0.354, 0.354, 0.337, 0.336, 0.336,
	0.323, 0.323, 0.310, 0.325, 0.325, 0.310, 0.270, 0.229, 0.229, 0.270, 0.310, 0.325, 0.325, 0.310, 0.323, 0.323,
	0.257, 0.257, 0.227, 0.238, 0.238, 0.227, 0.198, 0.168, 0.168, 0.198, 0.227, 0.238, 0.238, 0.227, 0.257, 0.257,
	0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000, 0.000
]


static func is_model(style: int) -> bool:
	return style >= FIRST and style < FIRST + MODELS.size()


static func model_name(style: int) -> String:
	return MODELS[style - FIRST]


## Arma el pelo `style` del color `hair` en `group` (el de la cabeza).
## `to_char`: del grupo al espacio del personaje (para el grosor del contorno).
## `to_torso`: del grupo al torso y `profile` las medidas del torso (ver
## body_profile), para correr el pelo si el cuerpo es más grande.
## `hat_shell`: la copa del sombrero si tapa toda la cabeza ([centro, radios]
## de un elipsoide, en el grupo), para meter debajo lo que sobresale.
static func add(
	group: Node3D, style: int, hair: Color, to_char: Basis, to_torso := Transform3D.IDENTITY,
	profile := PackedFloat32Array(), hat_shell := []
) -> MeshInstance3D:
	return add_model(group, model_name(style), NODE_NAME, hair, to_char, to_torso, profile, hat_shell)


## Arma el modelo `model` (un pelo o la barba) como `node_name`; lo demás,
## como en add. `face`: el perfil de la cara (AvatarFeatures.profile_for), para
## una barba (se modeló sobre la cara normal; ver _fit_face).
static func add_model(
	group: Node3D, model: String, node_name: String, hair: Color, to_char: Basis,
	to_torso := Transform3D.IDENTITY, profile := PackedFloat32Array(), hat_shell := [], face := []
) -> MeshInstance3D:
	var src := source(model)
	# Acomodado a esa cara, ese cuerpo y ese sombrero se calcula una vez (ver GeoCache).
	var key := [&"hair_model", model, to_char, to_torso, profile, hat_shell, face]
	var fitted: Variant = GeoCache.fetch(key)
	if fitted == null:
		var moved: PackedVector3Array = src.verts
		if not face.is_empty():
			moved = _fit_face(moved, face)
		if not profile.is_empty():
			moved = _fit(moved, src.uvs, to_torso, profile)
		if not hat_shell.is_empty():
			moved = _under_hat(moved, hat_shell[0], hat_shell[1])
		fitted = [moved, _hull(src, moved, to_char)]
		GeoCache.store(key, fitted, GeoCache.size_of(fitted))
	var verts: PackedVector3Array = fitted[0]
	var hull: Array = fitted[1]
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = src.normals
	arrays[Mesh.ARRAY_COLOR] = src.colors
	arrays[Mesh.ARRAY_TEX_UV] = src.uvs
	arrays[Mesh.ARRAY_INDEX] = src.indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hull)
	var body := ShaderMaterial.new()
	body.shader = SHADER
	_set_colors(body, hair)
	var outline := ShaderMaterial.new()
	outline.shader = SHADER
	outline.set_shader_parameter("outline", true)
	mesh.surface_set_material(0, body)
	mesh.surface_set_material(1, outline)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Los vértices se mueven en el shader (siguen al pecho, se balancean).
	mi.extra_cull_margin = 0.8
	mi.visibility_range_end = AvatarFeatures.FAR_HIDE
	mi.visibility_range_end_margin = 4.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	group.add_child(mi)
	return mi


## Pasa al pelo `mi` cómo se movió el pecho (`body`: del pecho de reposo al de
## ahora, en el espacio del pelo) y el resorte (`sway`: para atrás y de
## costado, en radianes, girando en `pivot`).
static func update(mi: MeshInstance3D, body: Transform3D, sway: Vector2, pivot: Vector3) -> void:
	var q := body.basis.get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	for s in 2:
		var m := mi.mesh.surface_get_material(s) as ShaderMaterial
		m.set_shader_parameter("body_rot", Vector4(q.x, q.y, q.z, q.w))
		m.set_shader_parameter("body_move", body.origin)
		m.set_shader_parameter("sway", sway)
		m.set_shader_parameter("pivot", pivot)


## Sombra: más oscura y más saturada (los rubios tiran a naranja, no a verde).
static func shade_of(c: Color) -> Color:
	var h := c.h
	if h > 0.08 and h < 0.2:
		h -= 0.035
	return Color.from_hsv(h, minf(c.s * 1.12 + 0.05, 1.0), c.v * 0.7)


static func _set_colors(m: ShaderMaterial, hair: Color) -> void:
	var shade := shade_of(hair)
	var pink := hair.s > 0.3 and (hair.h > 0.85 or hair.h < 0.02)
	m.set_shader_parameter("main_color", Vector3(hair.r, hair.g, hair.b))
	m.set_shader_parameter("shade_color", Vector3(shade.r, shade.g, shade.b))
	var line := shade_of(shade)
	m.set_shader_parameter("line_color", Vector3(line.r, line.g, line.b))
	var tie := TIE_ON_PINK if pink else TIE
	m.set_shader_parameter("tie_color", Vector3(tie.r, tie.g, tie.b))


## La malla del modelo (se lee una vez).
static func source(model: String) -> Dictionary:
	if _sources.has(model):
		return _sources[model]
	var scene := load(FOLDER + model + ".glb") as PackedScene
	var node := scene.instantiate()
	var mi: MeshInstance3D = node if node is MeshInstance3D else node.find_children("*", "MeshInstance3D", true, false)[0]
	# La malla puede venir dentro de nodos con su transformación.
	var xf := Transform3D.IDENTITY
	var n: Node = mi
	while n != null and n != node.get_parent():
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var arr := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var nb := xf.basis.inverse().transposed()
	for i in verts.size():
		verts[i] = xf * verts[i]
		normals[i] = (nb * normals[i]).normalized()
	var colors: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	# El contorno solo va en el pelo (las líneas pintadas no llevan).
	var solid := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		if colors[indices[t]].b < 0.5:
			solid.append_array([indices[t], indices[t + 1], indices[t + 2]])
	node.free()
	var src := {
		"verts": verts, "normals": normals, "colors": colors, "uvs": arr[Mesh.ARRAY_TEX_UV],
		"indices": indices, "solid": solid,
	}
	_sources[model] = src
	return src


## Contorno: el pelo inflado (con el mismo grosor que todo el personaje) y
## dado vuelta, con los mismos pesos de movimiento.
static func _hull(src: Dictionary, verts: PackedVector3Array, to_char: Basis) -> Array:
	var batch := [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	SurferKit.append_hull(batch, verts, src.normals, src.solid, to_char, SurferKit.OUTLINE_WIDTH)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = batch[0]
	arrays[Mesh.ARRAY_NORMAL] = batch[1]
	arrays[Mesh.ARRAY_TEX_UV] = src.uvs
	arrays[Mesh.ARRAY_INDEX] = batch[2]
	return arrays


## Medidas del torso: el radio más grande (desde el eje vertical del torso) de
## su malla en cada franja de altura y cada dirección, en el espacio del torso.
## Sin el collar ni la ropa del pecho (todavía no están cuando se arma el pelo).
static func body_profile(torso: Node3D) -> PackedFloat32Array:
	# Qué mallas tiene el torso y dónde: si todas salieron de cuentas ya
	# guardadas (ver GeoCache), las medidas de ese mismo torso también.
	var parts := []
	var key := [&"body_profile"]
	var known := GeoCache.enabled
	for mi in torso.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != torso:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var mesh := (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		var counted := PackedInt32Array()
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			# El contorno (negro) no cuenta: es igual en todos los cuerpos.
			if mat and mat.albedo_color.v < 0.1 and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue
			counted.append(s)
		var id := int(mi.get_meta("geo_id", 0))
		known = known and id != 0
		parts.append([mesh, xf, counted])
		key.append_array([id, xf, counted])
	if known:
		var saved: Variant = GeoCache.fetch(key)
		if saved != null:
			return saved
	var prof := PackedFloat32Array()
	prof.resize(BANDS * SECTORS)
	for part: Array in parts:
		var mesh: Mesh = part[0]
		var xf: Transform3D = part[1]
		for s in (part[2] as PackedInt32Array):
			for v in (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var p := xf * v
				var r := Vector2(p.x, p.z).length()
				# Cada vértice cuenta en las dos franjas y las dos direcciones
				# más cercanas (la malla es de pocos vértices: si no, quedan
				# franjas vacías).
				var b0 := int(floor((p.y - BAND_Y0) / BAND_STEP - 0.5))
				var s0 := int(floor(fposmod(atan2(p.x, p.z), TAU) / TAU * SECTORS - 0.5))
				for b in [b0, b0 + 1]:
					if b < 0 or b >= BANDS:
						continue
					for sct in [s0, s0 + 1]:
						var k: int = b * SECTORS + posmod(sct, SECTORS)
						prof[k] = maxf(prof[k], r)
	# Franjas casi vacías entre dos llenas (donde se juntan pecho y cintura no
	# caen vértices): el promedio de las de al lado.
	for b in range(1, BANDS - 1):
		for sct in SECTORS:
			var k := b * SECTORS + sct
			var lo := prof[k - SECTORS]
			var hi := prof[k + SECTORS]
			if prof[k] < 0.5 * minf(lo, hi):
				prof[k] = 0.5 * (lo + hi)
	if known:
		GeoCache.store(key, prof, prof.size() * 4)
	return prof


## Mete adentro de la copa del sombrero (elipsoide `center`, `radii`) lo que
## sobresale arriba y atrás (un rodete, una cola alta): lo acerca al centro de
## la copa. Adelante no (el flequillo queda como está, sin meterse en la
## frente), y abajo se va soltando (lo que cuelga sale por debajo del gorro).
static func _under_hat(verts: PackedVector3Array, center: Vector3, radii: Vector3) -> PackedVector3Array:
	var out := verts.duplicate()
	for i in out.size():
		var q := (out[i] - center) / radii
		var k := q.length()
		if k <= HAT_INSIDE:
			continue
		var w := smoothstep(-0.75, -0.45, q.y) * (1.0 - smoothstep(0.0, 0.3, q.z))
		if w <= 0.0:
			continue
		var target := center + (out[i] - center) * (HAT_INSIDE / k)
		out[i] = out[i].lerp(target, w)
	return out


## Hasta dónde se mide la cara para acomodar la barba (más abajo, el mentón
## se achica a un punto y las diferencias entre caras se agrandan de más).
const FACE_LOW := -0.42


## La barba se modeló apoyada en la cara normal (AvatarFeatures.SKULL_PROFILE):
## con otra forma de cara, cada punto se corre lo mismo que se corre la piel en
## su dirección (a su altura; lo que cuelga, como el mentón), así queda
## apoyada igual en una cara fina que en una con cachetes.
static func _fit_face(verts: PackedVector3Array, face: Array) -> PackedVector3Array:
	if face == AvatarFeatures.SKULL_PROFILE:
		return verts
	var out := verts.duplicate()
	for i in out.size():
		var p := out[i]
		var d := Vector2(p.x, p.z)
		if p.z <= 0.0 or d.length() < 0.001:
			continue
		var y := clampf(p.y, FACE_LOW, 0.5)
		var a := AvatarFeatures.profile_at(AvatarFeatures.SKULL_PROFILE, y)
		var b := AvatarFeatures.profile_at(face, y)
		# Dónde corta la piel la recta desde el eje hasta el punto, con cada cara.
		var ka := 1.0 / sqrt(pow(d.x / a.x, 2) + pow(d.y / a.y, 2))
		var kb := 1.0 / sqrt(pow(d.x / b.x, 2) + pow(d.y / b.y, 2))
		var move := d * (kb - ka)
		out[i] = p + Vector3(move.x, 0.0, move.y)
	return out


## Franja y dirección (con fracción) de un punto del espacio del torso.
static func _cell(p: Vector3) -> Vector2:
	return Vector2((p.y - BAND_Y0) / BAND_STEP - 0.5, fposmod(atan2(p.x, p.z), TAU) / TAU * SECTORS - 0.5)


static func _at(grid: PackedFloat32Array, b: int, sct: int) -> float:
	if b < 0 or b >= BANDS:
		return 0.0
	return grid[b * SECTORS + posmod(sct, SECTORS)]


## Corre para afuera (desde el eje del torso) el pelo que cae sobre el cuerpo,
## lo justo para que no toque un cuerpo más grande que el de referencia: en
## cada franja y dirección, todo el pelo junto (así no se aplasta ni se abre
## como pollera), y repartido entre las de al lado (así no hay escalones).
static func _fit(
	verts: PackedVector3Array, uvs: PackedVector2Array, to_torso: Transform3D, profile: PackedFloat32Array
) -> PackedVector3Array:
	if REF_PROFILE.size() != profile.size():
		return verts
	var n := BANDS * SECTORS
	# Lo más adentro que llega el pelo en cada franja y dirección.
	var inner := PackedFloat32Array()
	inner.resize(n)
	inner.fill(INF)
	var pts := PackedVector3Array()
	pts.resize(verts.size())
	for i in verts.size():
		var p := to_torso * verts[i]
		pts[i] = p
		var c := _cell(p)
		var r := Vector2(p.x, p.z).length()
		for b in [int(floor(c.x)), int(floor(c.x)) + 1]:
			if b < 0 or b >= BANDS:
				continue
			for sct in [int(floor(c.y)), int(floor(c.y)) + 1]:
				var k: int = b * SECTORS + posmod(sct, SECTORS)
				inner[k] = minf(inner[k], r)
	# Cuánto hay que correrlo: lo que el cuerpo crece por encima de lo que el
	# pelo ya tenía de aire (si con el de referencia estaba más cerca que
	# FIT_GAP, lo mismo que creció el cuerpo).
	var push := PackedFloat32Array()
	push.resize(n)
	var any := false
	for k in n:
		if inner[k] == INF or REF_PROFILE[k] < 0.05:
			continue
		push[k] = maxf(profile[k] + FIT_GAP - maxf(inner[k], REF_PROFILE[k] + FIT_GAP), 0.0)
		any = any or push[k] > 0.0
	if not any:
		return verts
	# El pelo cuelga: lo que se corrió sobre un bulto (un hombro, el pecho)
	# sigue corrido hasta la punta, y desde más arriba se va abriendo de a poco.
	for b in range(BANDS - 2, -1, -1):
		for sct in SECTORS:
			push[b * SECTORS + sct] = maxf(push[b * SECTORS + sct], push[(b + 1) * SECTORS + sct])
	for b in range(1, BANDS):
		for sct in SECTORS:
			push[b * SECTORS + sct] = maxf(push[b * SECTORS + sct], 0.6 * push[(b - 1) * SECTORS + sct])
	# Y un poco a los costados también.
	var wide := push.duplicate()
	for b in BANDS:
		for sct in SECTORS:
			var near := maxf(_at(push, b, sct - 1), _at(push, b, sct + 1))
			wide[b * SECTORS + sct] = maxf(push[b * SECTORS + sct], 0.7 * near)
	var out := verts.duplicate()
	var back := to_torso.affine_inverse()
	for i in out.size():
		var p := pts[i]
		var c := _cell(p)
		var b0 := int(floor(c.x))
		var s0 := int(floor(c.y))
		var tb := c.x - b0
		var ts := c.y - s0
		var d := lerpf(
			lerpf(_at(wide, b0, s0), _at(wide, b0, s0 + 1), ts),
			lerpf(_at(wide, b0 + 1, s0), _at(wide, b0 + 1, s0 + 1), ts), tb
		)
		if d <= 0.0:
			continue
		var dir := Vector3(p.x, 0.0, p.z).normalized()
		out[i] = back * (p + dir * d)
	return out
