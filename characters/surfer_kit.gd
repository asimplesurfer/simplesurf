class_name SurferKit
extends RefCounted
## Arma el cuerpo de cualquier personaje con las piezas del surfista original
## (assets/characters/surfista.glb): cráneo, pecho, cintura, hombros, short,
## piernas, pies y puños. Con las barras se deforma (panza, músculos, tamaño de
## cabeza) y los accesorios se eligen: la melena, los anteojos de sol, la sonrisa
## de costado, el collar de perlas y las flores del short son los del modelo; el
## resto (otros pelos, ojos, narices, bocas...) los agrega AvatarFeatures.
##
## Con los valores por defecto (musculoso, cabeza normal, esos accesorios) queda
## exactamente igual al modelo original.
##
## Cada parte que se anima es un nodo; sus piezas se juntan en una sola malla
## por color (pocas llamadas de dibujo). Parado sobre la tabla queda de costado
## (postura de surf) mirando hacia adelante; caído, nadando o festejando, de frente.

const SCENE := preload("res://assets/characters/surfista.glb")
const SHORTS_SHADER := preload("res://characters/shorts_pattern.gdshader")
## Pieza del Avatar (las que mueven las animaciones) -> partes del modelo.
const PART_MAP := {
	"head": ["Head"],
	"chest": ["Torso"],
	"hips": ["ShortsHips"],
	"thigh_L": ["SleeveL"],
	"thigh_R": ["SleeveR"],
	"leg_L": ["ThighL", "ShinL"],
	"leg_R": ["ThighR", "ShinR"],
	"foot_L": ["FootL"],
	"foot_R": ["FootR"],
	"hand_L": ["HandL"],
	"hand_R": ["HandR"],
}
const STANCE_YAW := PI / 2.0
const FRONT_YAW := 0.0
## De dónde cuelga el pelo (coronilla) y el collar (cuello), en su parte.
const HAIR_PIVOT := Vector3(0.0, 0.42, -0.05)
const NECK_PIVOT := Vector3(0.0, 0.62, 0.04)
## Resortes de la pose: rigidez y amortiguación (un poco menos que crítica).
const SPRING_K := 240.0
const SPRING_D := 21.0
## Punto entre los ojos, en el espacio de la cabeza del modelo.
const FACE_LOCAL := Vector3(0.0, 0.1, 0.45)
## Medio tamaño del pecho y de la cadera del modelo (para ubicar collares y estampados).
const CHEST_RADII := Vector3(0.426, 0.326, 0.276)
## Grosor del contorno, igual en todo el cuerpo y en todos los accesorios, sea
## cual sea el tamaño de cada parte (como en pixel art: un solo grosor de trazo).
## Se mide en el espacio del personaje: agrandar la panza o la cabeza no lo
## engorda.
const OUTLINE_WIDTH := 0.025
const HIPS_RADII := Vector3(0.321, 0.326, 0.246)

var character: Node3D
var head: Node3D
var _parts: Dictionary = {}
var _base: Dictionary = {}
## Partes animadas: nombre -> nodo, con su transformación original.
var _nodes: Dictionary = {}
var _base_xf: Dictionary = {}
## Pose actual: parte -> {pos, rot, vpos, vrot} (resortes: con velocidad, así
## los movimientos tienen peso, se pasan un poco y vuelven).
var _pose: Dictionary = {}
## Pelo y collar: se mueven solos (con la velocidad, los saltos, los giros).
var hair_rig: Node3D
var necklace_rig: Node3D
## Panza redonda de los gorditos (cuerpo de huevo): rebota sola.
var belly_rig: Node3D
var _belly_sq: float = 0.0
var _belly_v: float = 0.0
## Centro y radios del cuerpo de huevo (en el torso), para los collares.
## Cuánto de hombros grandes tiene (para subir y cerrar los collares).
var _shoulder_k: float = 0.0
var _egg_center := Vector3.ZERO
var _egg_radii := Vector3.ZERO
## Musculosa puesta (con panza redonda, la panza es de tela).
var _shirt: bool = false
var _hair_rot := Vector3.ZERO
var _hair_vel := Vector3.ZERO
## Pelo modelado con Blender (ver HairModels), si tiene: se le pasa cada
## cuadro cómo están el pecho y el resorte del pelo.
var _hair_model: MeshInstance3D
## Barba de Blender (ver HairModels), si tiene: se mueve como el pelo.
var _beard_model: MeshInstance3D
var _neck_rot := Vector3.ZERO
var _neck_vel := Vector3.ZERO
var _prev_head := Vector3.ZERO
var _prev_head_vel := Vector3.ZERO
var _prev_chest := Vector3.ZERO
var _prev_chest_vel := Vector3.ZERO
var _has_prev: bool = false
## Piernas (cinemática inversa): puntos de cadera, rodilla y tobillo del modelo.
var _legs: Dictionary = {}
var _yaw: float = STANCE_YAW
var _materials: Dictionary = {}
## Con rastas el pelo se sacude menos (ver _secondary).
var _dreads: bool = false
## Con la lycra puesta, el pecho, la cintura y los hombros son de tela.
var _lycra: bool = false
## Bikini abajo: las piernas del short no se arman (queda la cadera).
var _bikini: bool = false
## Camisa hawaiana abierta (ver HawaiianShirt) y el viento que la hace flamear.
var _hawaiian: MeshInstance3D
var _shirt_wind := Vector3.ZERO
## Viento aparente de la camisa por cada m/s de velocidad (largo hasta 1).
const SHIRT_WIND := 0.06


## Arma el personaje dentro de `parent` según `data`.
func build(parent: Node3D, data: CharacterData, features: AvatarFeatures) -> void:
	var root := SCENE.instantiate()
	character = root.find_child("Character", true, false) as Node3D
	character.get_parent().remove_child(character)
	root.free()
	parent.add_child(character)
	character.basis = Basis(Vector3.UP, _yaw)
	_lycra = data.get_option("top") == CharacterData.LYCRA
	_shirt = data.get_option("top") == 2
	_bikini = data.get_option("bottom") == CharacterData.BIKINI
	_fist_left_hand()
	_choose_accessories(data)
	_apply_sliders(data)
	_reshape_skull(data)
	_make_materials(data)
	# La camisa hawaiana (y la medalla, que se apoya sobre la panza) se miden
	# sobre las piezas del cuerpo antes de juntarlas.
	var hawaiian := data.get_option("top") == CharacterData.HAWAIIAN
	var body_shapes := []
	if hawaiian or data.get_option("neck") == AvatarFeatures.CHAMPION_MEDAL:
		body_shapes = HawaiianShirt.measure(character.find_child("Torso", false, false) as Node3D,
			character.find_child("ShortsHips", false, false) as Node3D)
	# Pelo y collar del modelo en sus propios nodos (colgando de la coronilla y
	# del cuello), para que se muevan solos.
	var head_node := character.find_child("Head", false, false) as Node3D
	hair_rig = _rig(head_node, "HairRig", HAIR_PIVOT, ["Hair", "HairStrand"])
	var torso_node := character.find_child("Torso", false, false) as Node3D
	necklace_rig = _rig(torso_node, "NecklaceRig", NECK_PIVOT, ["PearlNecklace"])
	var egg := torso_node.find_child("Egg_fill", false, false) as Node3D
	if egg:
		belly_rig = _rig(torso_node, "BellyRig", egg.position, ["Egg", "Navel"])
		_bake(belly_rig)
	_bake(hair_rig)
	_bake(necklace_rig)
	# Juntar las piezas de cada parte animada en una malla por color.
	for id in PART_MAP:
		var nodes: Array[Node3D] = []
		for node_name in PART_MAP[id]:
			var n := character.find_child(node_name, false, false) as Node3D
			if n:
				_bake(n)
				nodes.append(n)
				_base[n] = n.position
				_nodes[node_name] = n
				_base_xf[node_name] = n.transform
		_parts[id] = nodes
	var belly := clampf((data.weight - 0.5) / 0.5, 0.0, 1.0)
	if hawaiian:
		_hawaiian = HawaiianShirt.build(torso_node, body_shapes, data.accent("top_color"), data.accent("top_color2"),
			belly, _relative(torso_node, character).basis)
	features.set_body(body_shapes, HawaiianShirt.span_of(body_shapes) if hawaiian else Vector2.ZERO, belly)
	head = character.find_child("Head", false, false) as Node3D
	# Accesorios armados (pelo, ojos, nariz, boca, orejas, collar, estampado).
	features.char_root = character
	var head_group := _group(head, "HeadFeatures")
	var hair_group := _group(hair_rig, "HairFeatures")
	hair_group.position = -HAIR_PIVOT
	features.build_head(head_group, hair_group, data, data.skin_color())
	var chest_group := _group(necklace_rig, "ChestFeatures")
	chest_group.position = Vector3(0.0, 0.24, 0.0) - NECK_PIVOT
	var chest_node := character.find_child("Torso", false, false).find_child("Chest", false, false) as Node3D
	var neck := Vector2(chest_node.scale.x, chest_node.scale.z) if chest_node else Vector2.ONE
	neck = _neck_over_belly(neck)
	features.build_chest(chest_group, data, CHEST_RADII, neck, _shoulder_k, _neck_shift_z())
	_hair_model = features.build_hair_model(head_group, data)
	_beard_model = features.build_beard_model(head_group, data)
	# Rastas: las tiras se mueven poco y nunca hacia la cabeza (solo para atrás).
	_dreads = data.get_option("hair") == AvatarFeatures.DREADS
	_setup_legs()
	var hips := character.find_child("ShortsHips", false, false) as Node3D
	features.build_hips(_group(hips, "HipsFeatures"), data, HIPS_RADII)
	if data.get_option("wrists") != 0:
		var wrists := []
		for hand in ["HandL", "HandR"]:
			wrists.append(_group(character.find_child(hand, false, false) as Node3D, "WristFeatures"))
		features.build_wrists(wrists, data)


func free_model() -> void:
	if character and is_instance_valid(character):
		if character.get_parent():
			character.get_parent().remove_child(character)
		character.queue_free()
	character = null
	head = null
	_parts.clear()
	_base.clear()


## Pone al personaje en la pose de la animación (ver SurferAnim), suavizando
## el paso de una pose a otra. `snap` = sin suavizar.
func animate(state: Dictionary, delta: float, snap: bool = false) -> void:
	if character == null:
		return
	var target_pose := SurferAnim.pose(state)
	var dt := clampf(delta, 0.0, 1.0 / 30.0)
	for part in target_pose:
		var goal: Dictionary = target_pose[part]
		if not _pose.has(part) or snap:
			_pose[part] = {"pos": goal.pos, "rot": goal.rot, "vpos": Vector3.ZERO, "vrot": Vector3.ZERO}
			continue
		var cur: Dictionary = _pose[part]
		cur.vpos += ((goal.pos - cur.pos) * SPRING_K - cur.vpos * SPRING_D) * dt
		cur.vrot += ((goal.rot - cur.rot) * SPRING_K - cur.vrot * SPRING_D) * dt
		cur.pos += cur.vpos * dt
		cur.rot += cur.vrot * dt
	var target_yaw := STANCE_YAW if SurferAnim.is_stance(state.anim) else FRONT_YAW
	_yaw = target_yaw if snap else lerp_angle(_yaw, target_yaw, 1.0 - exp(-10.0 * delta))
	var root: Dictionary = _pose["root"]
	character.transform = Transform3D(
		Basis(Vector3.UP, _yaw) * Basis.from_euler(root.rot), Vector3(0.0, 0.05, 0.0) + root.pos
	)
	for part in _nodes:
		if part in ["ThighL", "ThighR", "ShinL", "ShinR", "SleeveL", "SleeveR"]:
			continue
		var node := _nodes[part] as Node3D
		var base: Transform3D = _base_xf[part]
		var pp: Dictionary = _pose.get(part, {"pos": Vector3.ZERO, "rot": Vector3.ZERO})
		node.transform = Transform3D(Basis.from_euler(pp.rot) * base.basis, base.origin + pp.pos)
	_solve_legs()
	_secondary(state, dt, snap)
	_move_hair_model()


## Pelo de Blender: lo de abajo sigue al pecho (lo que se movió el pecho
## respecto de la cabeza desde la pose de reposo) y las puntas se balancean.
func _move_hair_model() -> void:
	if (_hair_model == null and _beard_model == null) or not _nodes.has("Torso"):
		return
	var head_node := _nodes["Head"] as Node3D
	var torso := _nodes["Torso"] as Node3D
	var body: Transform3D = head_node.transform.affine_inverse() * torso.transform \
		* (_base_xf["Torso"] as Transform3D).affine_inverse() * (_base_xf["Head"] as Transform3D)
	for mi in [_hair_model, _beard_model]:
		if mi:
			HairModels.update(mi, body, Vector2(_hair_rot.x, _hair_rot.z), HAIR_PIVOT)


## Piernas: con la cadera y el pie donde los pone la pose, se calcula dónde
## queda la rodilla (doblándose hacia adelante, como en el modelo) y se
## acomodan muslo, canilla y pierna del short.
func _setup_legs() -> void:
	for side in ["L", "R"]:
		var thigh: Transform3D = _base_xf.get("Thigh" + side, Transform3D())
		var shin: Transform3D = _base_xf.get("Shin" + side, Transform3D())
		var t_ends := _ends(thigh, 0.21)
		var s_ends := _ends(shin, 0.223)
		var hip: Vector3 = t_ends[0]
		var knee: Vector3 = (t_ends[1] + s_ends[0]) * 0.5
		var ankle: Vector3 = s_ends[1]
		var mid := (hip + ankle) * 0.5
		_legs[side] = {
			"hip": hip, "knee": knee, "ankle": ankle,
			"l1": hip.distance_to(knee), "l2": knee.distance_to(ankle),
			"pole": (knee - mid).normalized(),
		}


## Extremos (arriba, abajo) de una parte alargada: su eje Y local, `half` de largo.
func _ends(xf: Transform3D, half: float) -> Array:
	var a := xf.origin + xf.basis.y * half
	var b := xf.origin - xf.basis.y * half
	return [a, b] if a.y >= b.y else [b, a]


func _solve_legs() -> void:
	var hips_off: Vector3 = (_pose.get("ShortsHips", {"pos": Vector3.ZERO}) as Dictionary).pos
	for side in _legs:
		var leg: Dictionary = _legs[side]
		var foot_off: Vector3 = (_pose.get("Foot" + side, {"pos": Vector3.ZERO}) as Dictionary).pos
		var hip: Vector3 = leg.hip + hips_off
		var ankle: Vector3 = leg.ankle + foot_off
		var l1: float = leg.l1
		var l2: float = leg.l2
		var to_ankle := ankle - hip
		var d := clampf(to_ankle.length(), 0.01, l1 + l2 - 0.001)
		var dir := to_ankle.normalized()
		var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
		var pole: Vector3 = leg.pole - dir * (leg.pole as Vector3).dot(dir)
		if pole.length() < 0.001:
			pole = Vector3.BACK
		var knee := hip + dir * a + pole.normalized() * h
		# Muslo y pierna del short giran sobre la cadera; la canilla sobre la rodilla.
		var r1 := _rotation_between((leg.knee as Vector3) - leg.hip, knee - hip)
		var r2 := _rotation_between((leg.ankle as Vector3) - leg.knee, (ankle - knee))
		for part in ["Thigh" + side, "Sleeve" + side]:
			if _nodes.has(part):
				var base: Transform3D = _base_xf[part]
				(_nodes[part] as Node3D).transform = Transform3D(r1 * base.basis, hip + r1 * (base.origin - leg.hip))
		if _nodes.has("Shin" + side):
			var base: Transform3D = _base_xf["Shin" + side]
			(_nodes["Shin" + side] as Node3D).transform = Transform3D(r2 * base.basis, knee + r2 * (base.origin - leg.knee))


func _rotation_between(from: Vector3, to: Vector3) -> Basis:
	var a := from.normalized()
	var b := to.normalized()
	var axis := a.cross(b)
	if axis.length() < 0.00001:
		return Basis.IDENTITY
	return Basis(axis.normalized(), a.angle_to(b))


## Pelo y collar: resortes que reaccionan al movimiento de la cabeza y del
## pecho (se quedan atrás al arrancar, flamean con la velocidad, rebotan en los
## saltos y en los giros).
func _secondary(state: Dictionary, dt: float, snap: bool) -> void:
	if hair_rig == null or not hair_rig.is_inside_tree() or dt <= 0.0:
		return
	var head_pos := head.global_position
	var chest_pos := necklace_rig.global_position
	if not _has_prev or snap:
		_prev_head = head_pos
		_prev_chest = chest_pos
		_prev_head_vel = Vector3.ZERO
		_prev_chest_vel = Vector3.ZERO
		_has_prev = true
		return
	var hv := (head_pos - _prev_head) / dt
	var ha := (hv - _prev_head_vel) / dt
	var cv := (chest_pos - _prev_chest) / dt
	var ca := (cv - _prev_chest_vel) / dt
	_prev_head = head_pos
	_prev_chest = chest_pos
	_prev_head_vel = hv
	_prev_chest_vel = cv
	# Al espacio de la cabeza (sin escala): la velocidad empuja el pelo para
	# atrás (viento) y la aceleración lo sacude.
	var hb := head.global_transform.basis.orthonormalized().inverse()
	var v_local := hb * hv
	var a_local := hb * ha
	var target := Vector3(
		clampf(v_local.z * 0.035 - a_local.z * 0.004 + a_local.y * 0.003, -0.6, 0.6),
		0.0,
		clampf(-v_local.x * 0.035 + a_local.x * 0.004, -0.5, 0.5)
	)
	if _dreads:
		# Solo hacia atrás (hacia adelante entrarían en la cabeza) y casi nada
		# de costado.
		target.x = clampf(target.x, 0.0, 0.45)
		target.z = clampf(target.z, -0.06, 0.06)
	_hair_vel += ((target - _hair_rot) * 120.0 - _hair_vel * 9.0) * dt
	_hair_rot += _hair_vel * dt
	if _dreads:
		_hair_rot.x = clampf(_hair_rot.x, -0.02, 0.5)
		_hair_rot.z = clampf(_hair_rot.z, -0.07, 0.07)
	if _hair_model:
		# Pelo de Blender: las puntas van para atrás (para adelante se meterían
		# en la espalda) y poco de costado.
		_hair_rot.x = clampf(_hair_rot.x, 0.0, 0.4)
		_hair_rot.z = clampf(_hair_rot.z, -0.12, 0.12)
	hair_rig.basis = Basis.from_euler(_hair_rot)
	var tb: Basis = (necklace_rig.get_parent() as Node3D).global_transform.basis.orthonormalized().inverse()
	var cv_local := tb * cv
	var ca_local := tb * ca
	var neck_target := Vector3(
		clampf(cv_local.z * 0.02 - ca_local.z * 0.006 + ca_local.y * 0.004, -0.5, 0.5),
		0.0,
		clampf(-cv_local.x * 0.02 + ca_local.x * 0.006, -0.4, 0.4)
	)
	_neck_vel += ((neck_target - _neck_rot) * 90.0 - _neck_vel * 5.0) * dt
	_neck_rot += _neck_vel * dt
	necklace_rig.basis = Basis.from_euler(_neck_rot)
	if _hawaiian:
		# La camisa flamea con el viento aparente (para atrás de la velocidad).
		var wind := -cv_local * SHIRT_WIND
		if wind.length() > 1.0:
			wind = wind.normalized()
		_shirt_wind = _shirt_wind.lerp(wind, clampf(dt * 6.0, 0.0, 1.0))
		HawaiianShirt.set_wind(_hawaiian, _shirt_wind)
	if belly_rig:
		# La panza rebota: al caer (aceleración para arriba) se aplasta y
		# después vuelve, con resorte.
		var squash := clampf(-ca_local.y * 0.0022 + absf(cv_local.y) * 0.0, -0.14, 0.14)
		_belly_v += ((squash - _belly_sq) * 160.0 - _belly_v * 7.0) * dt
		_belly_sq += _belly_v * dt
		var q := clampf(_belly_sq, -0.18, 0.18)
		belly_rig.scale = Vector3(1.0 + q * 0.6, 1.0 - q, 1.0 + q * 0.6)


func face_position() -> Vector3:
	return head.global_transform * FACE_LOCAL


# ---------------------------------------------------------------- armado

## La mano izquierda del modelo señala con el dedo: se cambia por un puño igual
## al de la derecha.
func _fist_left_hand() -> void:
	var left := character.find_child("HandL", false, false) as Node3D
	var right := character.find_child("HandR", false, false) as Node3D
	for c in left.get_children():
		left.remove_child(c)
		c.free()
	for c in right.get_children():
		left.add_child(c.duplicate())
	left.basis = Basis.IDENTITY


## Muestra solo los accesorios del modelo que se eligieron.
func _choose_accessories(data: CharacterData) -> void:
	var keep_hair := data.get_option("hair") == 2
	var keep_glasses := data.get_option("glasses") == 1
	# La sonrisa de costado del modelo es una línea sin grosor que con el contorno
	# parejo no se dibuja: la arma AvatarFeatures (boca 2).
	var keep_smirk := false
	var keep_pearls := data.get_option("neck") == 1
	var to_remove: Array[Node] = []
	for n in character.find_children("*", "Node3D", true, false):
		var node_name := String(n.name)
		var remove := false
		if node_name == "Hair" or node_name.begins_with("HairStrand"):
			remove = not keep_hair
		elif node_name.begins_with("Lens") or node_name == "GlassesBridge":
			remove = not keep_glasses
		elif node_name.begins_with("Smirk"):
			remove = not keep_smirk
		elif node_name == "PearlNecklace":
			remove = not keep_pearls
		elif node_name.begins_with("Flower"):
			# Las flores del short ahora se pintan (ver shorts_pattern.gdshader).
			remove = true
		if remove:
			to_remove.append(n)
	# Se borran al final (borrar un padre ya borra sus hijos de la lista).
	for n in to_remove:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()


## Ancho y fondo del aro del collar (como `neck` en build_chest) para que
## quede apoyado por fuera de la panza redonda a la altura del cuello.
func _neck_over_belly(neck: Vector2) -> Vector2:
	if _egg_radii == Vector3.ZERO:
		return neck
	# El aro del collar está a esta altura del torso (adelante, más abajo).
	var y := 0.24 + 0.1
	var t := clampf((y - _egg_center.y) / _egg_radii.y, -0.99, 0.99)
	var narrow := 1.0 - 0.08 * clampf(t, 0.0, 1.0)
	var k := sqrt(1.0 - t * t) * narrow
	var rx := _egg_radii.x * k
	var rz := _egg_radii.z * k
	# El aro se centra en la panza (que está corrida para adelante, ver
	# _neck_shift_z): así ajusta adelante y atrás, sin quedar flotando atrás.
	return Vector2(maxf(neck.x, rx * 1.05 / 0.32), maxf(neck.y, rz * 1.05 / 0.285))


## Cuánto se corre para adelante el centro del aro del collar con la panza.
func _neck_shift_z() -> float:
	return _egg_center.z if _egg_radii != Vector3.ZERO else 0.0


## Cuerpo de huevo: una forma redonda de piel que envuelve el pecho y la
## panza (más ancha abajo), y un ombligo. `k` va de 0 (normal) a 1 (panzón).
func _add_egg(torso: Node3D, chest: Node3D, waist: Node3D, k: float) -> void:
	var box := AABB()
	var first := true
	var skin_mat: Material = null
	for part in [chest, waist]:
		for mi in (part as Node3D).find_children("*_fill", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			var xf := _relative(inst, torso)
			var bb := xf * inst.mesh.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
			if skin_mat == null:
				skin_mat = inst.mesh.surface_get_material(0)
	if first:
		return
	var center := box.get_center()
	var half := box.size * 0.5
	var radii := half * lerpf(0.92, 1.04, k) + Vector3(0.05, 0.02, 0.06) * k
	# La misma panza sirve para todos los que la tienen de ese tamaño.
	var egg_key := [&"egg", radii, skin_mat]
	var mesh := GeoCache.mesh(egg_key) as ArrayMesh
	if mesh == null:
		var src := SphereMesh.new()
		src.radius = 1.0
		src.height = 2.0
		src.radial_segments = 24
		src.rings = 12
		var arrays := src.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var v := verts[i]
			# Más ancho abajo (forma de huevo / pera).
			var widen := 1.0 + 0.2 * clampf(-v.y, 0.0, 1.0) - 0.08 * clampf(v.y, 0.0, 1.0)
			verts[i] = Vector3(v.x * widen, v.y, v.z * widen) * radii
			normals[i] = (normals[i] / radii).normalized()
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, skin_mat)
		GeoCache.keep_mesh(egg_key, mesh)
	var egg := MeshInstance3D.new()
	egg.name = "Egg_fill"
	egg.mesh = mesh
	egg.position = center + Vector3(0.0, -0.02 * k, 0.03 * k)
	_egg_center = egg.position
	_egg_radii = radii
	torso.add_child(egg)
	var outline := Node3D.new()
	outline.name = "Egg_outline"
	torso.add_child(outline)
	# Ombligo (del color de las líneas de la piel).
	var line_mat: Material = null
	for mi in torso.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh.surface_get_material(0)
		if m and m.resource_name == "skin_line":
			line_mat = m
			break
	if line_mat == null:
		line_mat = _line_material()
	var navel_key := [&"navel", line_mat]
	var navel_mesh := GeoCache.mesh(navel_key) as SphereMesh
	if navel_mesh == null:
		navel_mesh = SphereMesh.new()
		navel_mesh.radius = 1.0
		navel_mesh.height = 2.0
		navel_mesh.material = line_mat
		GeoCache.keep_mesh(navel_key, navel_mesh)
	var navel := MeshInstance3D.new()
	navel.name = "Navel"
	navel.mesh = navel_mesh
	var widen_at := 1.0 + 0.2 * 0.25
	navel.position = egg.position + Vector3(0.0, -0.25 * radii.y, radii.z * widen_at * 0.97)
	navel.scale = Vector3(0.028, 0.04, 0.02)
	torso.add_child(navel)


## Material de las líneas de la piel para cuando el torso no trae ninguna (el
## mismo para todos: así el ombligo es la misma pieza, ver GeoCache).
static var _shared_line: StandardMaterial3D


static func _line_material() -> StandardMaterial3D:
	if GeoCache.enabled and _shared_line:
		return _shared_line
	var m := StandardMaterial3D.new()
	m.resource_name = "skin_line"
	if GeoCache.enabled:
		_shared_line = m
	return m


## De normal a panzón la panza crece esta parte de lo que crecía antes (hacia
## adelante y para abajo) y esta otra a los costados.
const BELLY_GROWTH := 0.5
const BELLY_SIDE := 0.25
## Cuánto más adelante va el short con la panza (de normal a panzón).
const SHORTS_FOLLOW := 0.7
## Tamaño de la cabeza (ya no se elige).
const HEAD_SCALE := 1.085
## Silueta flaca: cuánto se afinan el pecho, la cintura, la cadera y las piernas.
const SLIM_CHEST := Vector3(0.92, 1.0, 0.93)
const SLIM_WAIST := Vector3(0.84, 1.0, 0.84)
const SLIM_HIPS := Vector3(0.94, 1.0, 0.94)
const SLIM_LEGS := Vector3(0.87, 1.0, 0.87)
## Músculos desde los que aparecen los hombros (0..1).
const SHOULDERS_FROM := 0.45


## Músculos (0..1) según la barra de cuerpo: 1 en musculoso, 0 desde normal.
static func muscle_for(weight: float) -> float:
	return clampf(1.0 - 2.0 * weight, 0.0, 1.0)


## Una sola barra de cuerpo: 0 = musculoso ... 0.5 = normal ... 1 = panzón.
## Los músculos salen de la misma barra (de musculoso a normal se van).
func _apply_sliders(data: CharacterData) -> void:
	# Hasta normal (0.5), todo como siempre (`w`). De normal a panzón (`e`, 0..0.5)
	# solo crece la panza, hacia adelante (cervecera): la mitad que antes, poco
	# a los costados, y sin inflar el pecho ni los brazos.
	var e := maxf(data.weight - 0.5, 0.0)
	var w := minf(data.weight, 0.5)
	var m := muscle_for(data.weight)
	var torso := character.find_child("Torso", false, false) as Node3D
	var waist := torso.find_child("Waist", false, false) as Node3D
	var chest := torso.find_child("Chest", false, false) as Node3D
	# Panza: la cintura se hace una panza redonda que sale para adelante.
	# De normal a panzón crece solo hacia adelante (ni para arriba, que se
	# vuelve pecho, ni para abajo, que tapa el short).
	waist.scale = Vector3(
		1.0 + 1.25 * w + 1.25 * BELLY_SIDE * e,
		1.0 + 0.45 * w,
		1.0 + 1.7 * w + 1.7 * BELLY_GROWTH * e
	)
	waist.position += Vector3(0.0, -0.06 * w, 0.13 * w + 0.13 * BELLY_GROWTH * e)
	# Pecho: con músculos más ancho; con panza, más redondo.
	chest.scale = Vector3((0.8 + 0.2 * m) * (1.0 + 0.08 * w), 0.92 + 0.08 * m, 1.0 + 0.3 * w)
	# Hombros: solo del lado musculoso, y ya grandes (nunca hombritos chicos).
	var slim := data.get_option("build") == CharacterData.SLIM
	var shoulders := m >= SHOULDERS_FROM and not slim
	_shoulder_k = clampf(inverse_lerp(SHOULDERS_FROM, 1.0, m), 0.0, 1.0) if shoulders else 0.0
	var delt := lerpf(0.8, 1.0, inverse_lerp(SHOULDERS_FROM, 1.0, m))
	for side in ["DeltL", "DeltR"]:
		var d := torso.find_child(side, false, false) as Node3D
		if not shoulders:
			torso.remove_child(d)
			d.free()
			continue
		d.scale = Vector3.ONE * delt
		d.position.x *= 0.85 + 0.15 * m
	var lines_visible := m > 0.55 and w < 0.4 and not slim
	if slim:
		# Flaca: pecho y cintura más finitos (sin músculos).
		chest.scale *= SLIM_CHEST
		waist.scale *= SLIM_WAIST
	for line in ["PecLineL", "PecLineR", "Sternum", "AbMid"]:
		var l := torso.find_child(line, false, false) as Node3D
		if l and not lines_visible:
			torso.remove_child(l)
			l.free()
	# Collar de perlas: acompaña el ancho del pecho.
	var pearls := torso.find_child("PearlNecklace", false, false) as Node3D
	if pearls:
		pearls.scale = Vector3(chest.scale.x * (1.0 - AvatarFeatures.NECK_TIGHT * _shoulder_k), 1.0,
			chest.scale.z * (1.0 - 0.06 * _shoulder_k))
		pearls.position.y += AvatarFeatures.NECK_LIFT * _shoulder_k
		# Con panza redonda, por fuera de la panza (ver _neck_over_belly; se
		# vuelve a medir cuando ya está la panza).
		pearls.set_meta("chest_scale", Vector2(chest.scale.x, chest.scale.z))
	# Short y piernas: más anchos con la panza.
	var hips := character.find_child("ShortsHips", false, false) as Node3D
	# El short acompaña la panza por delante (así se sigue viendo).
	hips.scale = Vector3(1.0 + 0.35 * w + 0.35 * BELLY_SIDE * e, 1.0 + 0.08 * w, 1.0 + 0.45 * w + SHORTS_FOLLOW * e)
	if data.get_option("bottom") == CharacterData.BIKINI:
		# Bikini: la cadera más chica y más abajo (no un short). Con panza
		# redonda, menos achicada (si no, la tapa la panza).
		var kb := e / 0.5
		hips.scale *= Vector3(0.94 + 0.1 * kb, 0.62 + 0.25 * kb, 0.9 + 0.15 * kb)
		hips.position.y -= 0.06 + 0.02 * kb
	for part in ["SleeveL", "SleeveR", "ThighL", "ThighR"]:
		(character.find_child(part, false, false) as Node3D).scale *= Vector3(1.0 + 0.35 * w, 1.0, 1.0 + 0.35 * w)
	for part in ["ShinL", "ShinR"]:
		(character.find_child(part, false, false) as Node3D).scale *= Vector3(1.0 + 0.2 * w, 1.0, 1.0 + 0.2 * w)
	if slim:
		hips.scale *= SLIM_HIPS
		for part in ["SleeveL", "SleeveR", "ThighL", "ThighR", "ShinL", "ShinR"]:
			(character.find_child(part, false, false) as Node3D).scale *= SLIM_LEGS
		for part in ["HandL", "HandR"]:
			var hand := character.find_child(part, false, false) as Node3D
			hand.position.x *= 0.95
	# Las manos se abren un poco con la panza.
	for part in ["HandL", "HandR"]:
		var hand := character.find_child(part, false, false) as Node3D
		var out := Vector3(hand.position.x, 0.0, hand.position.z).normalized()
		hand.position += out * (0.18 * w + 0.12 * e)
	# Gordito: cuerpo de huevo (pecho y panza en una sola forma redonda), manos
	# más grandes y piernas más gorditas.
	var k := e / 0.5
	if k > 0.0:
		_add_egg(torso, chest, waist, k)
		var pearls_node := torso.find_child("PearlNecklace", false, false) as Node3D
		if pearls_node:
			var ns := _neck_over_belly(Vector2(chest.scale.x, chest.scale.z))
			pearls_node.scale = Vector3(ns.x, 1.0, ns.y)
			pearls_node.position.z += _neck_shift_z()
		for part in ["HandL", "HandR"]:
			(character.find_child(part, false, false) as Node3D).scale *= 1.0 + 0.3 * k
		for part in ["ThighL", "ThighR", "ShinL", "ShinR", "SleeveL", "SleeveR"]:
			(character.find_child(part, false, false) as Node3D).scale *= Vector3(1.0 + 0.28 * k, 1.0, 1.0 + 0.28 * k)
		hips.scale *= Vector3(1.0 + 0.15 * k, 1.0, 1.0)
	# Cabeza: siempre del mismo tamaño; la forma se elige. Se sube para no
	# hundirse en el pecho.
	var s := HEAD_SCALE
	var shape := data.head_scale()
	var h := character.find_child("Head", false, false) as Node3D
	h.basis = h.basis * Basis.from_scale(shape * s)
	h.position.y += (s * shape.y - 1.0) * 0.42


## Formas de cabeza con otro perfil (Redonda, Ovalada, Suave): se deforma el
## cráneo del modelo para que cachetes y mentón sigan ese perfil. Los detalles
## de la cara usan el mismo perfil (AvatarFeatures._face), así quedan apoyados.
func _reshape_skull(data: CharacterData) -> void:
	var shape := data.get_option("head")
	if not AvatarFeatures.HEAD_PROFILES.has(shape):
		return
	var target: Array = AvatarFeatures.profile_for(shape)
	var head_node := character.find_child("Head", false, false) as Node3D
	var skull := head_node.find_child("Skull", false, false) as Node3D
	if skull == null:
		return
	for mi in skull.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		# El cráneo con esa forma se deforma una vez y sirve para todos.
		var key := [&"skull", inst.mesh, shape]
		var mesh := GeoCache.mesh(key) as ArrayMesh
		if mesh == null:
			var arrays := inst.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in verts.size():
				var v := verts[i]
				var old := AvatarFeatures.profile_at(AvatarFeatures.SKULL_PROFILE, v.y)
				var new := AvatarFeatures.profile_at(target, v.y)
				v.x *= new.x / maxf(old.x, 0.01)
				if v.z > 0.0:
					v.z *= new.y / maxf(old.y, 0.01)
				verts[i] = v
			arrays[Mesh.ARRAY_VERTEX] = verts
			var mat := inst.mesh.surface_get_material(0)
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, mat)
			GeoCache.keep_mesh(key, mesh)
		inst.mesh = mesh


func _make_materials(data: CharacterData) -> void:
	var skin := data.skin_color()
	var colors := {
		"skin": skin,
		"skin_line": skin.darkened(0.36),
		"shorts": data.shorts_color(),
		"hair": data.hair_color(),
	}
	for mi in character.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
		if m == null or _materials.has(m.resource_name):
			continue
		var copy := m.duplicate() as BaseMaterial3D
		copy.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if m.resource_name == "outline":
			# Contorno: la malla inflada ya viene dada vuelta (se ve por dentro).
			copy.cull_mode = BaseMaterial3D.CULL_BACK
		if colors.has(m.resource_name):
			copy.albedo_color = colors[m.resource_name]
		_materials[m.resource_name] = copy
	# Short: el estampado se pinta sobre la tela (plano, sin relieve).
	var shorts := ShaderMaterial.new()
	shorts.shader = SHORTS_SHADER
	shorts.set_shader_parameter("base_color", data.shorts_color())
	shorts.set_shader_parameter("color1", data.accent("shorts_pattern_color"))
	shorts.set_shader_parameter("color2", data.accent("shorts_pattern_color2"))
	shorts.set_shader_parameter("pattern", data.get_option("shorts_pattern"))
	_materials["shorts"] = shorts
	var top := (_materials["skin"] as BaseMaterial3D).duplicate() as BaseMaterial3D
	top.albedo_color = data.accent("top_color")
	_materials["top"] = top
	var shirt := (_materials["skin"] as BaseMaterial3D).duplicate() as BaseMaterial3D
	shirt.albedo_color = data.shorts_color()
	_materials["shirt"] = shirt


## Junta todas las piezas debajo de `part` en una malla (una superficie por color),
## con las posiciones relativas a `part`, y borra las piezas sueltas.
func _bake(part: Node3D) -> void:
	# De la parte al personaje (con la escala de las barras: cabeza, panza...).
	var to_char := _relative(part, character).basis
	# Qué piezas entran, de qué color y dónde: con eso igual, la malla es igual
	# (ver GeoCache), así que la cuenta de abajo se hace una sola vez.
	var pieces := []
	var key := [&"bake", to_char]
	for mi in part.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if _inside_rig(inst, part):
			continue
		var mat := inst.mesh.surface_get_material(0) as BaseMaterial3D
		var color := mat.resource_name if mat else "skin"
		if _bikini and String(part.name).begins_with("Sleeve"):
			continue
		if belly_rig and part == belly_rig and (_lycra or _shirt):
			# La panza redonda con remera puesta: es de tela, sin ombligo.
			if color == "skin_line":
				continue
			if color == "skin":
				color = "top" if _lycra else "shirt"
		if _lycra and part.name == "Torso":
			# La lycra tapa el torso: la piel se vuelve tela y las líneas de
			# los músculos no se ven.
			if color == "skin_line":
				continue
			if color == "skin":
				color = "top"
		# El contorno del modelo no se usa tal cual (se agrandaría con la pieza):
		# se vuelve a armar abajo a partir de la pieza, con el grosor de siempre.
		if color == "outline":
			continue
		var piece := [inst.mesh, color, _has_outline(inst), _relative(inst, part)]
		pieces.append(piece)
		key.append_array(piece)
	var batches: Variant = GeoCache.fetch(key)
	if batches == null:
		batches = _join(pieces, to_char)
		GeoCache.store(key, batches, GeoCache.size_of((batches as Dictionary).values()))
	for c in part.get_children():
		if c == hair_rig or c == necklace_rig or (belly_rig and c == belly_rig):
			continue
		part.remove_child(c)
		c.free()
	var mesh := ArrayMesh.new()
	for color: String in batches:
		var b: Array = batches[color]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b[0]
		arrays[Mesh.ARRAY_NORMAL] = b[1]
		arrays[Mesh.ARRAY_INDEX] = b[2]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat: Material = _materials.get(color)
		if color == "shorts" and mat:
			# Cada pieza del short con su vuelta (celdas alrededor) y su altura.
			mat = mat.duplicate()
			var to_char_xf := _relative(part, character)
			mat.set_shader_parameter("ring", 16.0 if String(part.name) == "ShortsHips" else 8.0)
			mat.set_shader_parameter("y_offset", to_char_xf.origin.y)
			mat.set_shader_parameter("y_scale", to_char_xf.basis.get_scale().y)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	if mesh.get_surface_count() == 0:
		# Parte sin nada que dibujar (por ejemplo, las piernas del short con bikini).
		return
	var out := MeshInstance3D.new()
	out.name = "Mesh"
	out.mesh = mesh
	# De qué cuenta salió (para quien arma algo a partir de esta malla).
	out.set_meta("geo_id", GeoCache.id_of(key))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.add_child(out)


## Las piezas ([malla, color, con contorno, dónde va]) juntas: color ->
## [vértices, normales, índices], más "outline" con el contorno de las que llevan.
func _join(pieces: Array, to_char: Basis) -> Dictionary:
	var batches := {}
	for piece: Array in pieces:
		var color: String = piece[1]
		var outlined: bool = piece[2]
		var xf: Transform3D = piece[3]
		var nb := xf.basis.inverse().transposed()
		var arrays := (piece[0] as Mesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if not batches.has(color):
			batches[color] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
		var b: Array = batches[color]
		var base := (b[0] as PackedVector3Array).size()
		# Espejado (escala negativa): se da vuelta el orden de los triángulos.
		var flip := xf.basis.determinant() < 0.0
		b[0].append_array(xf * verts)
		for nrm in normals:
			b[1].append((nb * nrm).normalized())
		if indices.is_empty():
			for i in verts.size():
				indices.append(i)
		for t in range(0, indices.size(), 3):
			if flip:
				b[2].append_array([base + indices[t], base + indices[t + 2], base + indices[t + 1]])
			else:
				b[2].append_array([base + indices[t], base + indices[t + 1], base + indices[t + 2]])
		if outlined:
			if not batches.has("outline"):
				batches["outline"] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
			var ob: Array = batches["outline"]
			var count := verts.size()
			var part_verts := (b[0] as PackedVector3Array).slice(base, base + count)
			var part_normals := (b[1] as PackedVector3Array).slice(base, base + count)
			var part_indices := (b[2] as PackedInt32Array).slice(b[2].size() - indices.size())
			for t in part_indices.size():
				part_indices[t] -= base
			append_hull(ob, part_verts, part_normals, part_indices, to_char, OUTLINE_WIDTH)
	return batches


## true si la pieza tenía contorno en el modelo original (una malla "_outline"
## al lado de la "_fill").
func _has_outline(inst: MeshInstance3D) -> bool:
	var n := String(inst.name)
	if not n.ends_with("_fill"):
		return false
	return inst.get_parent().has_node(n.replace("_fill", "_outline"))


## Contorno estilo "casco invertido" de una malla: la misma malla inflada por sus
## normales, con los triángulos dados vuelta (se ve solo por dentro, detrás de la
## pieza). `to_char` lleva del espacio de la malla al del personaje: el inflado
## mide `width` en el personaje, así el trazo es igual de grueso aunque la pieza
## esté estirada o agrandada. Se agrega a `batch` ([verts, normals, indices]).
static func append_hull(
	batch: Array, verts: PackedVector3Array, normals: PackedVector3Array,
	indices: PackedInt32Array, to_char: Basis, width: float
) -> void:
	var inv := to_char.inverse()
	var normal_to_char := inv.transposed()
	var base := (batch[0] as PackedVector3Array).size()
	for i in verts.size():
		var n_char := (normal_to_char * normals[i]).normalized()
		batch[0].append(verts[i] + inv * (n_char * width))
		batch[1].append(normals[i])
	for t in range(0, indices.size(), 3):
		batch[2].append_array([base + indices[t], base + indices[t + 2], base + indices[t + 1]])


## Crea un nodo colgando de `pivot` dentro de `parent` y le pasa las partes
## cuyos nombres empiezan con alguno de `prefixes` (manteniendo su lugar).
func _rig(parent: Node3D, rig_name: String, pivot: Vector3, prefixes: Array) -> Node3D:
	var rig := Node3D.new()
	rig.name = rig_name
	rig.position = pivot
	var moving: Array[Node3D] = []
	for c in parent.get_children():
		for prefix in prefixes:
			if String(c.name).begins_with(prefix):
				moving.append(c)
				break
	parent.add_child(rig)
	for c in moving:
		var xf := c.transform
		parent.remove_child(c)
		rig.add_child(c)
		c.transform = Transform3D(Basis.IDENTITY, -pivot) * xf
	return rig


func _inside_rig(node: Node, part: Node3D) -> bool:
	if part == hair_rig or part == necklace_rig or (belly_rig and part == belly_rig):
		return false
	var n := node.get_parent()
	while n != null and n != part:
		if n == hair_rig or n == necklace_rig or (belly_rig and n == belly_rig):
			return true
		n = n.get_parent()
	return false


## Transformación de `node` vista desde `ancestor`.
func _relative(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != ancestor and n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


func _group(parent: Node3D, group_name: String) -> Node3D:
	var g := Node3D.new()
	g.name = group_name
	parent.add_child(g)
	return g
