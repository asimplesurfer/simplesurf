class_name PolarCrowd
extends RefCounted
## El público de los mapas de hielo. Es la misma gente de la playa (BeachCrowd:
## cabeza de huevo, manos sueltas, contorno negro, el mismo shader y los
## mismos movimientos: miran al surfista más cercano y saltan cuando pasa),
## pero abrigada, y con lo que se arma en la nieve: fogatas, iglúes, carpas de
## expedición, bancos, troncos, trineos, muñecos de nieve, banderas,
## guirnaldas de banderines y cajones. Y pingüinos (PenguinModels) mezclados
## con la gente, en grupitos atrás, en fila, de panza y arriba de las placas
## de hielo que flotan cerca de la orilla.
##
## - La gente: campera inflable (más ancha, con hombros abultados y costuras:
##   ver `winter` en crowd.gdshader), pantalón largo, botas, bufanda, mitones
##   y algo en la cabeza (gorro con pompón, capucha con piel, gorro con
##   orejeras, orejeras, gorro con raya, gorro largo). Nadie en malla ni
##   tomando sol: parados alentando, sacando fotos o sentados alrededor del
##   fuego.
## - Contorno negro solo en la gente; las cosas de la nieve y los pingüinos,
##   sin contorno (son del mapa).
## - Los colores fijos van al shader como lista (FIXED_COLORS), como los de
##   la playa: es el mismo shader (crowd.gdshader), que los lee así.
## - La tribuna y los botes son los de la playa con otros colores (ver
##   STAND_COLORS y BOAT_COLORS): techo de nieve con carámbanos en vez de
##   paja, y un bote pintado de expedición.
##
## Dónde va: en la orilla de los glaciares que dan a la pista (build, lo llama
## GlacierPiece) y, en los mapas de hielo, en la tribuna y los botes (ver
## CrowdDirector). Todo con MultiMesh y sin código por cuadro.

const PENGUIN_SHADER := preload("res://world/pieces/lib/polar_penguin.gdshader")
const FIRE_SHADER := preload("res://world/pieces/lib/polar_fire.gdshader")
const GLOW_SHADER := preload("res://world/pieces/lib/polar_glow.gdshader")
const HALO_SHADER := preload("res://world/pieces/lib/string_glow.gdshader")

## Colores fijos de lo que se arma en la nieve (UV2.y dice cuál: ver
## BeachCrowd.fixed_palette).
const SNOW := Color("eef4fa")
const SNOW_SHADE := Color("bcd3e8")
const ICE_BLUE := Color("a6d6ee")
const WOOD := Color("8a5a36")
const WOOD_DARK := Color("4e3322")
const WOOD_LIGHT := Color("b98c5e")
const CHAR := Color("2b2522")
const STONE := Color("7e8792")
const EYES := Color("1a1a1a")
const BOOT := Color("3d2b22")
const FUR := Color("f3ead9")
const CHEEK := Color("f19a9a")
const CARROT := Color("f08a24")
const RED := Color("c8382e")
const METAL := Color("b9c2cb")
const DOOR := Color("23344a")
const FIXED_COLORS := [SNOW, SNOW_SHADE, ICE_BLUE, WOOD, WOOD_DARK, WOOD_LIGHT, CHAR, STONE, EYES, BOOT, FUR,
	CHEEK, CARROT, RED, METAL, DOOR]

## Camperas: colores vivos que se ven contra la nieve (y alguna blanca, negra
## o gris, como en la vida).
const PARKA_COLORS := [
	Color("#e0443a"), Color("#f28c28"), Color("#f4c430"), Color("#8cc63f"), Color("#2e9e5b"), Color("#1fa8a8"),
	Color("#3d9be9"), Color("#27407e"), Color("#7b4bb7"), Color("#ee6aa0"), Color("#c2185b"), Color("#f2f1ec"),
	Color("#2b2c31"), Color("#8b939e"), Color("#c99d62"), Color("#8c2a3c"),
]
## Pantalones (oscuros casi todos; alguno de esquí, rojo o blanco).
const TROUSER_COLORS := [
	Color("#2b3550"), Color("#232327"), Color("#4a4f58"), Color("#4a6fa5"), Color("#5b4030"), Color("#5d6b3a"),
	Color("#a8322d"), Color("#b9bec6"),
]

## La tribuna de la playa en invierno: el mismo armazón pintado de rojo (los
## palos de bambú), gradas de madera oscura, el techo de nieve (la paja) y
## carámbanos (los flecos). Se cambian los colores de la lista, no la malla.
const STAND_COLORS := {
	BeachCrowd.BAMBOO: Color("a8402f"),
	BeachCrowd.STRAW: Color("f3f7fb"),
	BeachCrowd.STRAW_DARK: Color("cde5f4"),
	BeachCrowd.WOOD: Color("6f4a30"),
}
## El bote de remos pintado como uno de expedición: casco rojo y gris oscuro
## con la borda blanca.
const BOAT_COLORS := {
	BeachCrowd.WOOD: Color("c0452f"),
	BeachCrowd.WOOD_DARK: Color("38404c"),
	BeachCrowd.WOOD_LIGHT: Color("efece4"),
}

## Gente sentada en un trineo (las piernas para adelante).
const SLEDDING := 2

## Las poses de la gente.
const _STAND := 0
const _SIT := 1
const _SLED := 2
const _PHOTO := 3

## Qué parte es cada vértice (ver crowd.gdshader).
const FIXED := BeachCrowd.FIXED
const SKIN := BeachCrowd.SKIN
const OWN := BeachCrowd.OWN
const FLOWER := BeachCrowd.FLOWER
const ACCENT := BeachCrowd.ACCENT
const HAIR := BeachCrowd.HAIR
const WHITE := BeachCrowd.WHITE

static var _models: Dictionary = {}
static var _meta: Dictionary = {}
static var _materials: Dictionary = {}


## Las mallas (se arman una sola vez). La gente con los mismos nombres que en
## la playa ("stand0", "sit1", "photo0"...): así la tribuna y los botes eligen
## igual en los dos ambientes.
static func models() -> Dictionary:
	if _models.is_empty():
		var keep: Array = BeachCrowd.fixed_palette
		BeachCrowd.fixed_palette = FIXED_COLORS
		for i in BeachCrowd.STANDING:
			_add_person("stand%d" % i, i, _STAND)
		for i in BeachCrowd.SITTING:
			_add_person("sit%d" % i, [0, 1, 3][i], _SIT)
		for i in SLEDDING:
			_add_person("sitground%d" % i, [4, 2][i], _SLED)
		for i in BeachCrowd.PHOTO:
			_add_person("photo%d" % i, [2, 0][i], _PHOTO)
		_models["campfire"] = _campfire()
		_models["fire"] = _fire()
		_models["igloo"] = _igloo()
		_models["tent"] = _tent()
		_models["bench"] = _bench()
		_models["log"] = _log()
		_models["sled"] = _sled()
		_models["snowman"] = _snowman()
		_models["flag"] = _flag()
		_models["garland"] = _garland()
		_models["crates"] = _crates()
		_models["halo"] = _halo()
		BeachCrowd.fixed_palette = keep
		BeachCrowd._k = BeachCrowd.SIZE
	return _models


static func _add_person(key: String, variant: int, pose: int) -> void:
	_models[key] = _photographer(variant) if pose == _PHOTO else _person(variant, pose)
	_meta[key] = BeachCrowd._last_meta


## La malla de un modelo: los de la nieve, los de la playa que se usan con
## otros colores (la tribuna, el bote, la sombra) y los pingüinos
## ("penguin_<pose>", o "still_<pose>": los quietos de las placas de hielo).
static func mesh_of(model: String) -> Mesh:
	if model.begins_with("grandstand") or model == "boat" or model == "shadow":
		return BeachCrowd.models()[model]
	if model == "glow":
		return BeachCrowd.models()["shadow"]
	if model.begins_with("penguin_"):
		return PenguinModels.mesh(model.trim_prefix("penguin_"))
	if model.begins_with("still_"):
		return PenguinModels.mesh(model.trim_prefix("still_"))
	return models()[model]


static func is_person(model: String) -> bool:
	return model.begins_with("stand") or model.begins_with("sit") or model.begins_with("photo")


static func is_penguin(model: String) -> bool:
	return model.begins_with("penguin_") or model.begins_with("still_")


## El material de un modelo (compartido, como en BeachCrowd). `ola`: la gente
## de la tribuna, que además hace la ola.
static func material(model: String, ola: Vector2 = Vector2.ZERO) -> Material:
	var base := "grandstand" if model.begins_with("grandstand") else model
	if base.begins_with("penguin_"):
		base = "penguin"
	if base.begins_with("still_"):
		return PenguinModels.material()
	var key := base if ola == Vector2.ZERO else "%s@%.2f,%.2f" % [base, ola.x, ola.y]
	if _materials.has(key):
		return _materials[key]
	models()
	var mat := ShaderMaterial.new()
	match base:
		"shadow":
			# Sombra azulada (en la nieve la sombra es fría).
			mat.shader = BeachCrowd.SHADOW_SHADER
			mat.set_shader_parameter("tint", Vector3(0.18, 0.28, 0.45))
			mat.set_shader_parameter("strength", 0.3)
		"glow":
			mat.shader = GLOW_SHADER
		"fire":
			mat.shader = FIRE_SHADER
		"halo":
			mat.shader = HALO_SHADER
			mat.set_shader_parameter("twinkle", 0.3)
		"penguin":
			mat.shader = PENGUIN_SHADER
			mat.set_shader_parameter("palette", PenguinModels.PALETTE)
			mat.set_shader_parameter("turn_max", 1.3)
		_:
			mat.shader = BeachCrowd.SHADER
			var palette: Array = FIXED_COLORS
			if base == "grandstand":
				palette = _swap(STAND_COLORS)
			elif base == "boat":
				palette = _swap(BOAT_COLORS)
			var person := is_person(base)
			mat.set_shader_parameter("fixed_colors", BeachCrowd._vec3s(palette))
			mat.set_shader_parameter("skin_tones", BeachCrowd._vec3s(BeachCrowd.SKIN_TONES))
			mat.set_shader_parameter("hair_tones", BeachCrowd._vec3s(BeachCrowd.HAIR_TONES))
			mat.set_shader_parameter("shirt_colors", BeachCrowd._vec3s(PARKA_COLORS))
			mat.set_shader_parameter("shorts_colors", BeachCrowd._vec3s(TROUSER_COLORS))
			mat.set_shader_parameter("people", 1.0 if person else 0.0)
			mat.set_shader_parameter("winter", 1.0)
			# Carpas, banderas y banderines bien vivos contra la nieve.
			mat.set_shader_parameter("own_saturation", 0.68)
			mat.set_shader_parameter("accent_saturation", 0.55)
			var ola3 := Vector3(ola.x, ola.y, 1.2 if ola != Vector2.ZERO else 0.0)
			_set_motion(mat, base, ola3)
			# Contorno negro solo en la gente (como los personajes jugables).
			if person:
				var outline := ShaderMaterial.new()
				outline.shader = BeachCrowd.OUTLINE_SHADER
				_set_motion(outline, base, ola3)
				mat.next_pass = outline
	_materials[key] = mat
	return mat


## La lista de colores fijos de la playa con algunos cambiados.
static func _swap(colors: Dictionary) -> Array:
	var out := []
	for c in BeachCrowd.FIXED_COLORS:
		out.append(colors.get(c, c))
	return out


## Lo que necesita el movimiento (ver crowd_motion.gdshaderinc).
static func _set_motion(mat: ShaderMaterial, model: String, ola3: Vector3) -> void:
	var jumps := model.begins_with("stand") or model.begins_with("photo")
	mat.set_shader_parameter("jump", 1.0 if jumps else 0.0)
	mat.set_shader_parameter("ola", ola3)
	var meta: Dictionary = _meta.get(model, {})
	mat.set_shader_parameter("turn_max", float(meta.get("turn", 0.0)))
	mat.set_shader_parameter("turn_pivot", meta.get("pivot", Vector2.ZERO))
	mat.set_shader_parameter("turn_all", 1.0 if meta.get("all", false) else 0.0)
	mat.set_shader_parameter("head_pos", meta.get("head", Vector3.ZERO))


## Los materiales que se mueven con los surfistas (para CrowdDirector, que les
## pasa dónde están).
static func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for key in _materials:
		var m := _materials[key] as ShaderMaterial
		if m.shader != BeachCrowd.SHADER and m.shader != PENGUIN_SHADER:
			continue
		out.append(m)
		if m.next_pass:
			out.append(m.next_pass as ShaderMaterial)
	return out


## Qué tan encendidas se ven las fogatas según la hora: [llamas, luz en la
## nieve, halo] (de día casi no se nota la luz; de noche, a full).
static func fire_light(hour: int) -> Vector3:
	match hour:
		GameSettings.TimeOfDay.NIGHT:
			return Vector3(1.15, 0.85, 0.55)
		GameSettings.TimeOfDay.SUNSET:
			return Vector3(1.05, 0.45, 0.3)
	return Vector3(0.95, 0.0, 0.0)


## Prende las fogatas según la hora (los materiales son compartidos: lo hace
## cada carrera).
static func light_fires(hour: int) -> void:
	var l := fire_light(hour)
	(material("fire") as ShaderMaterial).set_shader_parameter("bright", l.x)
	(material("glow") as ShaderMaterial).set_shader_parameter("strength", l.y)
	(material("halo") as ShaderMaterial).set_shader_parameter("strength", l.z)


## Una MultiMesh de un modelo (como BeachCrowd.multimesh).
static func multimesh(node_name: String, model: String, items: Array[Transform3D], customs: Array[Color],
		ola: Vector2 = Vector2.ZERO) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh_of(model)
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i])
		mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material(model, ola)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = BeachCrowd.VISIBLE_UP_TO
	return mmi


## Datos de un pingüino (ver polar_penguin.gdshader): qué hace (0 mira y
## salta, 0.5 camina en fila, 1 quieto), fase y ganas.
static func penguin_custom(rng: RandomNumberGenerator, doing: float = 0.0) -> Color:
	return Color(doing, 0.0, rng.randf(), rng.randf())


# ---------------------------------------------------------------- gente

## Una persona abrigada, con las medidas de la de la playa (BeachCrowd._person)
## pero con campera inflable, pantalón, botas, bufanda, mitones y algo en la
## cabeza. variant: 0 gorro con pompón, 1 capucha con piel, 2 gorro con
## orejeras, 3 orejeras (con el pelo a la vista), 4 gorro con raya y pelo
## largo, 5 gorro largo con la punta caída. pose: parado, sentado en un banco
## o en un trineo.
static func _person(variant: int, pose: int) -> ArrayMesh:
	var st := BeachCrowd._begin()
	BeachCrowd._k = BeachCrowd.PERSON_SCALE * BeachCrowd.SIZE
	var torso := Vector3(0.0, 1.24, 0.0)
	var head := Vector3(0.0, 2.08, 0.02)
	var sitting := pose != _STAND
	match pose:
		_SIT:
			# En el banco: la campera apoyada, muslos para adelante y las
			# piernas para abajo.
			_ell(st, Vector3(0.43, 0.27, 0.4), Vector3(0.0, 0.86, 0.04), OWN)
			for side in [-1.0, 1.0]:
				_ell(st, Vector3(0.17, 0.16, 0.3), Vector3(side * 0.21, 0.86, 0.4), ACCENT)
				_ell(st, Vector3(0.16, 0.3, 0.16), Vector3(side * 0.21, 0.52, 0.64), ACCENT)
				_ell(st, Vector3(0.18, 0.12, 0.25), Vector3(side * 0.21, 0.12, 0.76), FIXED, BOOT, 0, MID)
			torso = Vector3(0.0, 1.3, -0.06)
			head = Vector3(0.0, 2.14, -0.04)
		_SLED:
			# En el trineo: bien abajo, con las piernas estiradas hacia la
			# punta y las rodillas un poco arriba.
			_ell(st, Vector3(0.42, 0.26, 0.38), Vector3(0.0, 0.62, 0.0), OWN)
			for side in [-1.0, 1.0]:
				var hip := Vector3(side * 0.2, 0.62, 0.1)
				var knee := Vector3(side * 0.21, 0.82, 0.55)
				var foot := Vector3(side * 0.22, 0.46, 0.92)
				BeachCrowd._limb(st, hip, knee, 0.17, ACCENT)
				BeachCrowd._limb(st, knee, foot, 0.15, ACCENT)
				_ell(st, Vector3(0.17, 0.12, 0.24), foot + Vector3(0.0, -0.04, 0.1), FIXED, BOOT, 0, MID)
			torso = Vector3(0.0, 1.08, -0.08)
			head = Vector3(0.0, 1.92, -0.06)
		_:
			_legs(st)
	# De la cintura para arriba: gira para mirar al surfista.
	BeachCrowd._upper = true
	_parka(st, torso)
	if variant != 1:
		_scarf(st, torso)
	_head(st, head, variant)
	_mittens(st, head)
	BeachCrowd._upper = false
	var k := BeachCrowd._k
	BeachCrowd._last_meta = {"head": head * k, "turn": 1.0 if sitting else 1.9, "all": not sitting,
		"pivot": Vector2(0.0, torso.z * k) if sitting else Vector2.ZERO}
	BeachCrowd._k = BeachCrowd.SIZE
	return BeachCrowd._commit(st)


## Botas, pantalón y la parte de abajo de la campera (larga, hasta la mitad
## del muslo) de alguien parado.
static func _legs(st: SurfaceTool) -> void:
	for side in [-1.0, 1.0]:
		_ell(st, Vector3(0.17, 0.12, 0.24), Vector3(side * 0.23, 0.1, 0.07), FIXED, BOOT, 0, MID)
		_ell(st, Vector3(0.17, 0.33, 0.17), Vector3(side * 0.23, 0.45, 0.0), ACCENT, Color.WHITE, 0, MID)
	_ell(st, Vector3(0.44, 0.32, 0.37), Vector3(0.0, 0.84, 0.0), OWN)


## Campera inflable: más ancha que la remera de la playa, con los hombros
## abultados y el cierre adelante (las costuras las pone el shader).
static func _parka(st: SurfaceTool, torso: Vector3) -> void:
	_ell(st, Vector3(0.46, 0.5, 0.36), torso, OWN, Color.WHITE, 0, 2)
	for side in [-1.0, 1.0]:
		_ell(st, Vector3(0.21, 0.23, 0.22), torso + Vector3(side * 0.42, 0.2, 0.0), OWN, Color.WHITE, 0, MID)
	for dy in [-0.17, 0.17]:
		var z := 0.36 * sqrt(1.0 - pow(dy / 0.5, 2.0))
		_ell(st, Vector3(0.022, 0.19, 0.02), torso + Vector3(0.0, dy - 0.04, z), FIXED, EYES, 0, 0)


## Bufanda: una vuelta alrededor del cuello y la punta que cuelga adelante.
static func _scarf(st: SurfaceTool, torso: Vector3) -> void:
	_ell(st, Vector3(0.41, 0.14, 0.37), torso + Vector3(0.0, 0.4, 0.02), FLOWER, Color.WHITE, 0, MID)
	BeachCrowd._prim_ellipsoid(st, Vector3(0.1, 0.24, 0.05), torso + Vector3(0.17, 0.12, 0.34), FLOWER,
		Color.WHITE, Basis(Vector3.FORWARD, 0.15), 0)


## Cabeza de huevo (la de la playa, con los cachetes colorados del frío) y lo
## que lleva puesto (ver _person). `shades`: algunos con anteojos de sol (el
## sol en la nieve encandila).
static func _head(st: SurfaceTool, head: Vector3, variant: int, shades: bool = true) -> void:
	BeachCrowd._prim_ellipsoid(st, Vector3(0.5, 0.6, 0.47), head, SKIN, Color.WHITE, Basis(), 2)
	for side in [-1.0, 1.0]:
		_ell(st, Vector3(0.05, 0.05, 0.02), head + Vector3(side * 0.15, 0.06, 0.45), FIXED, EYES, 0, 0)
		_ell(st, Vector3(0.085, 0.055, 0.03), head + Vector3(side * 0.27, -0.1, 0.405), FIXED, CHEEK, 0, 0)
	if shades:
		BeachCrowd._opt = BeachCrowd.OPT_SHADES
		for side in [-1.0, 1.0]:
			_ell(st, Vector3(0.14, 0.09, 0.035), head + Vector3(side * 0.16, 0.07, 0.455), FIXED, EYES, 0, 0)
		_ell(st, Vector3(0.06, 0.025, 0.03), head + Vector3(0.0, 0.1, 0.47), FIXED, EYES, 0, 0)
		BeachCrowd._opt = 0
	match variant:
		1:
			# Capucha de la campera (del mismo color) con piel alrededor de la cara.
			_ell(st, Vector3(0.63, 0.7, 0.56), head + Vector3(0.0, 0.1, -0.13), OWN, Color.WHITE, 0, 2)
			var fur := TorusMesh.new()
			fur.inner_radius = 0.78
			fur.outer_radius = 1.0
			fur.rings = 12
			fur.ring_segments = 4
			BeachCrowd._prim(st, fur, head + Vector3(0.0, 0.07, 0.3), FIXED, Basis(Vector3.RIGHT, PI * 0.5),
				Vector3(0.5, 0.6, 0.62), 0, Vector3.ZERO, 0.0, FUR)
		2:
			# Gorro con orejeras, tiras y pompones.
			_beanie(st, head)
			for side in [-1.0, 1.0]:
				BeachCrowd._prim_ellipsoid(st, Vector3(0.15, 0.25, 0.1), head + Vector3(side * 0.47, -0.08, -0.03),
					FLOWER, Color.WHITE, Basis(Vector3.FORWARD, side * 0.12), 1)
				_ell(st, Vector3(0.03, 0.17, 0.03), head + Vector3(side * 0.44, -0.45, 0.0), WHITE, Color.WHITE, 0, 0)
				_ell(st, Vector3(0.07, 0.07, 0.07), head + Vector3(side * 0.44, -0.63, 0.0), WHITE, Color.WHITE, 0, 0)
			_ell(st, Vector3(0.16, 0.15, 0.16), head + Vector3(0.0, 0.7, -0.05), WHITE, Color.WHITE, 0, MID)
		3:
			# Orejeras de peluche con la vincha, y el pelo a la vista (largo atrás).
			_ell(st, Vector3(0.53, 0.4, 0.5), head + Vector3(0.0, 0.22, -0.06), HAIR, Color.WHITE, 0, 2)
			_ell(st, Vector3(0.5, 0.55, 0.26), head + Vector3(0.0, -0.15, -0.28), HAIR)
			for i in 5:
				var a := lerpf(-1.3, 1.3, i / 4.0)
				_ell(st, Vector3(0.06, 0.06, 0.06), head + Vector3(0.55 * sin(a), 0.2 + 0.43 * cos(a), -0.02), FLOWER,
					Color.WHITE, 0, 0)
			for side in [-1.0, 1.0]:
				_ell(st, Vector3(0.16, 0.19, 0.15), head + Vector3(side * 0.5, 0.02, -0.02), FLOWER)
		4:
			# Gorro de lana con una raya, y el pelo largo que sale por abajo.
			_ell(st, Vector3(0.54, 0.4, 0.51), head + Vector3(0.0, 0.27, -0.04), FLOWER, Color.WHITE, 0, 2)
			_ell(st, Vector3(0.548, 0.06, 0.518), head + Vector3(0.0, 0.36, -0.04), WHITE)
			_ell(st, Vector3(0.5, 0.5, 0.28), head + Vector3(0.0, -0.18, -0.24), HAIR)
			for side in [-1.0, 1.0]:
				_ell(st, Vector3(0.12, 0.34, 0.12), head + Vector3(side * 0.44, -0.22, 0.08), HAIR)
		5:
			# Gorro largo con la punta caída hacia atrás y pompón.
			_beanie(st, head)
			_ell(st, Vector3(0.32, 0.3, 0.32), head + Vector3(0.0, 0.62, -0.1), FLOWER)
			_ell(st, Vector3(0.21, 0.22, 0.21), head + Vector3(0.0, 0.86, -0.27), FLOWER)
			_ell(st, Vector3(0.13, 0.14, 0.13), head + Vector3(0.0, 0.96, -0.48), FLOWER)
			_ell(st, Vector3(0.13, 0.13, 0.13), head + Vector3(0.0, 0.92, -0.66), WHITE, Color.WHITE, 0, MID)
			_tail_hair(st, head)
		_:
			# Gorro de lana con pompón.
			_beanie(st, head)
			_ell(st, Vector3(0.17, 0.16, 0.17), head + Vector3(0.0, 0.7, -0.05), WHITE, Color.WHITE, 0, MID)
			_tail_hair(st, head)


## Gorro de lana (tapa la cabeza hasta arriba de los ojos) con el doblez
## blanco.
static func _beanie(st: SurfaceTool, head: Vector3) -> void:
	_ell(st, Vector3(0.54, 0.42, 0.51), head + Vector3(0.0, 0.26, -0.03), FLOWER, Color.WHITE, 0, 2)
	_ell(st, Vector3(0.56, 0.1, 0.53), head + Vector3(0.0, 0.2, -0.03), WHITE)


## Pelo largo que sale por abajo del gorro, atrás (solo algunos: ver
## crowd_motion.gdshaderinc, la "colita").
static func _tail_hair(st: SurfaceTool, head: Vector3) -> void:
	BeachCrowd._opt = BeachCrowd.OPT_TAIL
	_ell(st, Vector3(0.46, 0.34, 0.26), head + Vector3(0.0, -0.14, -0.26), HAIR)
	BeachCrowd._opt = 0


## Mitones sueltos (como las manos de la gente de la playa), con el pulgar y
## el puño blanco; se mueven en el shader.
static func _mittens(st: SurfaceTool, head: Vector3, at: Array = []) -> void:
	for side in [-1.0, 1.0]:
		var hand := 1 if side < 0.0 else 2
		var p: Vector3 = head + Vector3(side * 0.78, 0.42, 0.12)
		var move := hand
		if not at.is_empty():
			p = at[0 if side < 0.0 else 1]
			move = 0
		_ell(st, Vector3(0.16, 0.18, 0.15), p, FLOWER, Color.WHITE, move, MID)
		_ell(st, Vector3(0.07, 0.09, 0.07), p + Vector3(-side * 0.14, -0.03, 0.05), FLOWER, Color.WHITE, move, 0)
		_ell(st, Vector3(0.15, 0.06, 0.14), p + Vector3(0.0, -0.17, 0.0), WHITE, Color.WHITE, move, 0)


## Alguien abrigado sacando fotos (la cámara delante de la cara, sostenida con
## los mitones) y el flash, que se ve solo cuando saca una (ver el shader).
static func _photographer(variant: int) -> ArrayMesh:
	var st := BeachCrowd._begin()
	BeachCrowd._k = BeachCrowd.PERSON_SCALE * BeachCrowd.SIZE
	_legs(st)
	BeachCrowd._upper = true
	var torso := Vector3(0.0, 1.24, 0.0)
	var head := Vector3(0.0, 2.08, 0.02)
	_parka(st, torso)
	if variant != 1:
		_scarf(st, torso)
	_head(st, head, variant, false)
	var cam := head + Vector3(0.0, -0.06, 0.66)
	_box(st, Vector3(0.5, 0.32, 0.22), cam, CHAR)
	_box(st, Vector3(0.14, 0.12, 0.2), cam + Vector3(-0.16, 0.2, 0.0), CHAR)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.12
	lens.bottom_radius = 0.13
	lens.height = 0.22
	lens.radial_segments = 8
	lens.rings = 1
	BeachCrowd._prim(st, lens, cam + Vector3(0.05, 0.0, 0.2), FIXED, Basis(Vector3.RIGHT, PI * 0.5), Vector3.ONE, 0,
		Vector3.ZERO, 1.0, EYES)
	var unit := cam + Vector3(0.14, 0.25, 0.02)
	_box(st, Vector3(0.18, 0.12, 0.12), unit, METAL)
	_mittens(st, head, [cam + Vector3(-0.36, -0.08, -0.04), cam + Vector3(0.36, -0.08, -0.04)])
	# El flash: una estrella blanca que brilla (ver crowd.gdshader).
	BeachCrowd._opt = BeachCrowd.OPT_FLASH
	var burst := unit + Vector3(0.0, 0.02, 0.2)
	_ell(st, Vector3(0.17, 0.17, 0.12), burst, WHITE)
	for k in 4:
		BeachCrowd._prim_ellipsoid(st, Vector3(0.62, 0.05, 0.05), burst, WHITE, Color.WHITE,
			Basis(Vector3.BACK, PI * 0.25 * k), 0)
	BeachCrowd._opt = 0
	BeachCrowd._upper = false
	BeachCrowd._last_meta = {"head": head * BeachCrowd._k, "turn": 1.9, "all": true, "pivot": Vector2.ZERO}
	BeachCrowd._k = BeachCrowd.SIZE
	return BeachCrowd._commit(st)


# ---------------------------------------------------------------- cosas

## Fogata: piedras en ronda, la ceniza y leños parados en punta (las llamas
## son otra malla, "fire", con su shader).
static func _campfire() -> ArrayMesh:
	var st := _thing()
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		var r := 0.52 + 0.04 * sin(i * 7.1)
		BeachCrowd._prim_ellipsoid(st, Vector3(0.14, 0.1, 0.12), Vector3(cos(a) * r, 0.06, sin(a) * r), FIXED, STONE,
			Basis(Vector3.UP, -a), 0)
	_ell(st, Vector3(0.4, 0.05, 0.4), Vector3(0.0, 0.03, 0.0), FIXED, CHAR, 0, 0)
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		BeachCrowd._pole(st, Vector3(cos(a) * 0.36, 0.03, sin(a) * 0.36), Vector3(cos(a) * 0.05, 0.62, sin(a) * 0.05),
			0.055, FIXED, WOOD_DARK)
	return BeachCrowd._commit(st)


## Las llamas: conos de tres colores (naranja afuera, amarillo adentro) que
## titilan y se mecen en el shader (polar_fire.gdshader). UV.y: qué tan arriba
## en su llama; UV2.x: cuál.
static func _fire() -> ArrayMesh:
	var st := _thing()
	var k := BeachCrowd._k
	var flames := [
		[0.0, 0.14, 0.95, 0.21], [2.1, 0.15, 0.8, 0.2], [4.2, 0.14, 0.88, 0.2],
		[1.0, 0.07, 0.66, 0.15, 0.5], [3.1, 0.08, 0.6, 0.15, 0.5], [5.2, 0.07, 0.7, 0.15, 0.5],
		[0.0, 0.0, 0.46, 0.12, 1.0],
	]
	for f in flames:
		var a: float = f[0]
		var base := Vector3(cos(a) * float(f[1]), 0.05, sin(a) * float(f[1]))
		var h: float = f[2]
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = f[3]
		cone.height = h
		cone.radial_segments = 6
		cone.rings = 2
		cone.cap_top = false
		cone.cap_bottom = false
		var lean := Vector3(base.x, 0.0, base.z) * 0.8
		var part: float = f[4] if f.size() > 4 else 0.0
		var dir := (Vector3.UP + lean).normalized()
		BeachCrowd._prim(st, cone, base + dir * h * 0.5, part, BeachCrowd._along(dir), Vector3.ONE, 1, base * k, h * k,
			Color.WHITE)
	return BeachCrowd._commit(st)


## Iglú: hileras de bloques de nieve que se van cerrando hacia arriba (con
## una cúpula adentro que tapa las juntas: se ven como líneas azuladas), la
## tapa, y el túnel de la entrada con la puerta oscura mirando a +Z.
static func _igloo() -> ArrayMesh:
	var st := _thing()
	var r := 1.7
	var rows := 5
	BeachCrowd._prim_ellipsoid(st, Vector3.ONE * (r - 0.1), Vector3.ZERO, FIXED, SNOW_SHADE, Basis(), 2)
	for row in rows:
		var a0 := PI * 0.5 * row / (rows + 0.35)
		var a1 := PI * 0.5 * (row + 1) / (rows + 0.35)
		var am := (a0 + a1) * 0.5
		var ring := r * cos(am)
		var n := maxi(roundi(TAU * ring / 0.72), 5)
		var off := 0.5 if row % 2 == 1 else 0.0
		for i in n:
			var t := TAU * (i + off) / n
			var dir := Vector3(sin(t), 0.0, cos(t))
			if row < 2 and dir.z > 0.9:
				continue
			var basis := Basis(Vector3.UP, t) * Basis(Vector3.RIGHT, -am)
			var at := dir * ring + Vector3.UP * r * sin(am)
			_box(st, Vector3(TAU * ring / n * 0.93, r * (a1 - a0) * 0.9, 0.3), at, SNOW, basis)
	_ell(st, Vector3(0.5, 0.22, 0.5), Vector3(0.0, r - 0.06, 0.0), FIXED, SNOW, 0, 1)
	# El túnel de la entrada (medio enterrado) y la puerta.
	_ell(st, Vector3(0.78, 0.86, 0.9), Vector3(0.0, 0.0, r + 0.15), FIXED, SNOW, 0, 2)
	_ell(st, Vector3(0.44, 0.55, 0.05), Vector3(0.0, 0.0, r + 1.03), FIXED, DOOR, 0, 1)
	return BeachCrowd._commit(st)


## Carpa de expedición: dos paños inclinados del color de la carpa con una
## franja de abajo de otro, el frente con la puerta oscura, el palo de la
## cumbrera, los vientos y nieve amontonada contra los costados. La puerta
## mira a +Z.
static func _tent() -> ArrayMesh:
	var st := _thing()
	var w := 1.0
	var l := 1.3
	var h := 1.45
	var skirt := 0.3 / h
	for side in [-1.0, 1.0]:
		var b0 := Vector3(side * w, 0.02, -l)
		var b1 := Vector3(side * w, 0.02, l)
		var t0 := Vector3(0.0, h, -l)
		var t1 := Vector3(0.0, h, l)
		var n := Vector3(side * h, w, 0.0).normalized()
		_quad(st, b0, b1, b1.lerp(t1, skirt), b0.lerp(t0, skirt), n, ACCENT)
		_quad(st, b0.lerp(t0, skirt), b1.lerp(t1, skirt), t1, t0, n, OWN)
	for end in [-1.0, 1.0]:
		_tri(st, Vector3(-w, 0.02, end * l), Vector3(w, 0.02, end * l), Vector3(0.0, h, end * l), Vector3(0.0, 0.0, end),
			OWN)
	_tri(st, Vector3(-0.42, 0.03, l + 0.015), Vector3(0.42, 0.03, l + 0.015), Vector3(0.0, 1.0, l + 0.015), Vector3.BACK,
		FIXED, DOOR)
	BeachCrowd._pole(st, Vector3(0.0, h + 0.03, -l - 0.15), Vector3(0.0, h + 0.03, l + 0.15), 0.035, FIXED, METAL)
	for end in [-1.0, 1.0]:
		BeachCrowd._pole(st, Vector3(0.0, h, end * (l + 0.12)), Vector3(0.0, 0.02, end * (l + 1.0)), 0.014, FIXED, EYES)
	for side in [-1.0, 1.0]:
		for k in 3:
			_ell(st, Vector3(0.22, 0.13, 0.42), Vector3(side * (w + 0.04), 0.05, (k - 1) * 0.85), FIXED, SNOW)
	return BeachCrowd._commit(st)


## Banco de madera (para sentarse alrededor del fuego), con un poco de nieve
## en las puntas. El asiento, a la altura del de las sillas de la playa.
static func _bench() -> ArrayMesh:
	var st := _thing()
	_box(st, Vector3(1.7, 0.07, 0.42), Vector3(0.0, 0.385, 0.0), WOOD)
	for x in [-0.68, 0.68]:
		_box(st, Vector3(0.08, 0.35, 0.36), Vector3(x, 0.175, 0.0), WOOD_DARK)
	for x in [-0.78, 0.78]:
		_ell(st, Vector3(0.14, 0.04, 0.17), Vector3(x, 0.43, 0.0), FIXED, SNOW, 0, 0)
	return BeachCrowd._commit(st)


## Tronco para sentarse (a lo largo de X), con las puntas cortadas más claras
## y nieve arriba en un costado.
static func _log() -> ArrayMesh:
	var st := _thing()
	BeachCrowd._pole(st, Vector3(-0.85, 0.21, 0.0), Vector3(0.85, 0.21, 0.0), 0.21, FIXED, WOOD)
	for side in [-1.0, 1.0]:
		BeachCrowd._pole(st, Vector3(side * 0.84, 0.21, 0.0), Vector3(side * 0.87, 0.21, 0.0), 0.18, FIXED, WOOD_LIGHT)
	_ell(st, Vector3(0.5, 0.05, 0.13), Vector3(0.3, 0.41, 0.0), FIXED, SNOW, 0, 0)
	return BeachCrowd._commit(st)


## Trineo de madera: patines rojos que se doblan adelante, tablitas para
## sentarse y una barra adelante. La punta mira a +Z.
static func _sled() -> ArrayMesh:
	var st := _thing()
	for side in [-1.0, 1.0]:
		var x: float = side * 0.3
		var pts := [Vector3(x, 0.04, -0.72), Vector3(x, 0.04, 0.42), Vector3(x, 0.1, 0.62), Vector3(x, 0.24, 0.72),
			Vector3(x, 0.37, 0.68)]
		for i in pts.size() - 1:
			BeachCrowd._plank(st, pts[i], pts[i + 1], 0.05, 0.05, RED)
		for z in [-0.5, 0.25]:
			BeachCrowd._plank(st, Vector3(x, 0.05, z), Vector3(x, 0.26, z), 0.04, 0.04, WOOD_DARK)
	for k in 5:
		_box(st, Vector3(0.72, 0.035, 0.15), Vector3(0.0, 0.27, -0.62 + k * 0.2), WOOD_LIGHT)
	BeachCrowd._plank(st, Vector3(-0.32, 0.37, 0.68), Vector3(0.32, 0.37, 0.68), 0.05, 0.05, RED)
	return BeachCrowd._commit(st)


## Muñeco de nieve: tres bolas, ojos y botones de carbón, nariz de zanahoria,
## brazos de rama, galera y bufanda (del color propio).
static func _snowman() -> ArrayMesh:
	var st := _thing()
	_ell(st, Vector3(0.4, 0.37, 0.4), Vector3(0.0, 0.33, 0.0), FIXED, SNOW, 0, 2)
	_ell(st, Vector3(0.3, 0.28, 0.3), Vector3(0.0, 0.87, 0.0), FIXED, SNOW, 0, 2)
	_ell(st, Vector3(0.22, 0.21, 0.22), Vector3(0.0, 1.3, 0.0), FIXED, SNOW, 0, 2)
	for side in [-1.0, 1.0]:
		_ell(st, Vector3(0.035, 0.035, 0.02), Vector3(side * 0.08, 1.36, 0.2), FIXED, EYES, 0, 0)
	for k in 5:
		var x := (k - 2) * 0.05
		_ell(st, Vector3(0.02, 0.02, 0.02), Vector3(x, 1.22 + 0.012 * (k - 2) * (k - 2), 0.19), FIXED, EYES, 0, 0)
	for y in [0.98, 0.86, 0.74]:
		var z := 0.3 * sqrt(maxf(1.0 - pow((y - 0.87) / 0.28, 2.0), 0.0))
		_ell(st, Vector3(0.035, 0.035, 0.025), Vector3(0.0, y, z), FIXED, EYES, 0, 0)
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = 0.045
	nose.height = 0.26
	nose.radial_segments = 6
	nose.rings = 1
	BeachCrowd._prim(st, nose, Vector3(0.0, 1.3, 0.32), FIXED, Basis(Vector3.RIGHT, PI * 0.5), Vector3.ONE, 0,
		Vector3.ZERO, 1.0, CARROT)
	for side in [-1.0, 1.0]:
		BeachCrowd._pole(st, Vector3(side * 0.26, 0.95, 0.0), Vector3(side * 0.64, 1.22, 0.05), 0.022, FIXED, WOOD_DARK)
		BeachCrowd._pole(st, Vector3(side * 0.53, 1.15, 0.04), Vector3(side * 0.6, 1.32, 0.0), 0.016, FIXED, WOOD_DARK)
	BeachCrowd._cylinder(st, 0.27, 0.27, 0.03, Vector3(0.0, 1.47, 0.0), FIXED, CHAR)
	BeachCrowd._cylinder(st, 0.16, 0.16, 0.26, Vector3(0.0, 1.6, 0.0), FIXED, CHAR)
	BeachCrowd._cylinder(st, 0.166, 0.166, 0.05, Vector3(0.0, 1.51, 0.0), OWN, Color.WHITE)
	_ell(st, Vector3(0.25, 0.07, 0.24), Vector3(0.0, 1.12, 0.0), OWN)
	BeachCrowd._prim_ellipsoid(st, Vector3(0.06, 0.16, 0.035), Vector3(0.12, 0.98, 0.25), OWN, Color.WHITE,
		Basis(Vector3.FORWARD, 0.2), 1)
	return BeachCrowd._commit(st)


## Bandera en un palo de madera: tres franjas (del color propio, blanca y del
## propio) que flamean en el shader.
static func _flag() -> ArrayMesh:
	var st := _thing()
	_box(st, Vector3(0.06, 3.3, 0.06), Vector3(0.0, 1.65, 0.0), WOOD_DARK)
	_ell(st, Vector3(0.07, 0.07, 0.07), Vector3(0.0, 3.33, 0.0), FIXED, METAL, 0, 0)
	var bands := [OWN, WHITE, OWN]
	for b in 3:
		var y0 := 3.22 - (b + 1) * 0.21
		var y1 := 3.22 - b * 0.21
		_cloth(st, [Vector3(0.03, y1, 0.0), Vector3(1.05, y1, 0.0), Vector3(1.05, y0, 0.0), Vector3(0.03, y0, 0.0)],
			bands[b])
	return BeachCrowd._commit(st)


## Guirnalda de banderines entre dos palos (los banderines flamean).
static func _garland() -> ArrayMesh:
	var st := _thing()
	var half := 3.3
	for x in [-half, half]:
		_box(st, Vector3(0.06, 2.5, 0.06), Vector3(x, 1.25, 0.0), WOOD_DARK)
	var rope := func(x: float) -> float: return 2.42 - 0.38 * (1.0 - pow(x / half, 2.0))
	var segs := 12
	for i in segs:
		var x0 := lerpf(-half, half, float(i) / segs)
		var x1 := lerpf(-half, half, float(i + 1) / segs)
		BeachCrowd._pole(st, Vector3(x0, rope.call(x0), 0.0), Vector3(x1, rope.call(x1), 0.0), 0.012, FIXED, EYES)
	var parts := [OWN, WHITE, ACCENT, FLOWER]
	var n := 11
	for i in n:
		var x := lerpf(-half + 0.55, half - 0.55, float(i) / (n - 1))
		var a := Vector3(x - 0.18, rope.call(x - 0.18) - 0.02, 0.0)
		var b := Vector3(x + 0.18, rope.call(x + 0.18) - 0.02, 0.0)
		var tip := Vector3(x, rope.call(x) - 0.44, 0.0)
		for v in [a, b, tip]:
			st.set_uv(Vector2(3.0, 1.0 if v == tip else 0.0))
			st.set_uv2(Vector2(parts[i % parts.size()], 0.0))
			st.set_normal(Vector3.BACK)
			st.add_vertex(v * BeachCrowd._k)
	return BeachCrowd._commit(st)


## Dos cajones de madera (uno arriba del otro, con nieve) y un termo rojo.
static func _crates() -> ArrayMesh:
	var st := _thing()
	_box(st, Vector3(0.6, 0.48, 0.5), Vector3(0.0, 0.24, 0.0), WOOD)
	for y in [0.1, 0.4]:
		_box(st, Vector3(0.62, 0.06, 0.52), Vector3(0.0, y, 0.0), WOOD_DARK)
	_box(st, Vector3(0.46, 0.36, 0.4), Vector3(0.04, 0.66, 0.02), WOOD_LIGHT, Basis(Vector3.UP, 0.35))
	_ell(st, Vector3(0.24, 0.05, 0.2), Vector3(0.04, 0.85, 0.02), FIXED, SNOW, 0, 0)
	BeachCrowd._cylinder(st, 0.075, 0.075, 0.34, Vector3(0.45, 0.17, 0.12), FIXED, RED)
	BeachCrowd._cylinder(st, 0.06, 0.06, 0.07, Vector3(0.45, 0.375, 0.12), FIXED, METAL)
	return BeachCrowd._commit(st)


## El halo de luz de una fogata (de noche y al atardecer): un cuadrado que
## mira siempre a la cámara (string_glow.gdshader, el de las guirnaldas).
static func _halo() -> ArrayMesh:
	var q := QuadMesh.new()
	q.size = Vector2(3.6, 3.6)
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q.get_mesh_arrays())
	return out


# ---------------------------------------------------------------- piezas

## Empieza una cosa (con la escala de las cosas del público).
## Detalle intermedio para las partes chicas de la gente (botas, mitones,
## pompones): la gente abrigada tiene más partes que la de la playa y así
## pesa parecido.
const MID := -1


static func _thing() -> SurfaceTool:
	BeachCrowd._k = BeachCrowd.SIZE
	return BeachCrowd._begin()


static func _ell(st: SurfaceTool, radii: Vector3, pos: Vector3, part: float, color: Color = Color.WHITE,
		move: int = 0, detail: int = 1) -> void:
	if detail != MID:
		BeachCrowd._ellipsoid(st, radii, pos, part, color, move, detail)
		return
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 6
	m.rings = 2
	BeachCrowd._prim(st, m, pos, part, Basis(), radii, move, Vector3.ZERO, 0.0, color)


## Una caja de color fijo.
static func _box(st: SurfaceTool, size: Vector3, pos: Vector3, color: Color, basis: Basis = Basis()) -> void:
	BeachCrowd._box(st, size, pos, FIXED, basis, 0, Vector3.ZERO, 1.0, color)


## Un cuadrilátero plano (a-b-c-d) con su normal.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, part: float,
		color: Color = Color.WHITE) -> void:
	_tri(st, a, b, c, n, part, color)
	_tri(st, a, c, d, n, part, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, part: float,
		color: Color = Color.WHITE) -> void:
	var k := BeachCrowd._k
	for v in [a, b, c]:
		BeachCrowd._vertex(st, v * k, n, part, color)


## Un paño de bandera (a-b-c-d, con a-d junto al palo): flamea más cuanto más
## lejos del palo (como la bandera de la playa).
static func _cloth(st: SurfaceTool, corners: Array, part: float) -> void:
	var k := BeachCrowd._k
	for i in [0, 1, 2, 0, 2, 3]:
		var v: Vector3 = corners[i]
		st.set_uv(Vector2(3.0, v.x))
		st.set_uv2(Vector2(part, 0.0))
		st.set_normal(Vector3.BACK)
		st.add_vertex(v * k)


# ---------------------------------------------------------------- en los glaciares

## Hasta cuántos metros del borde de la pista se pone público en la orilla.
const CROWD_REACH := 45.0
## Puntos de fiesta: donde la pista pasa a menos de PARTY_REACH (m) del borde,
## a PARTY_GAP (m) de cualquier otro del mapa (y de la tribuna), y como mucho
## PARTIES por glaciar (son largos: la isla de la largada acompaña toda la
## recta). Cada uno ocupa PARTY_HALF (m) de orilla para cada lado.
const PARTY_REACH := 30.0
const PARTY_GAP := 150.0
const PARTIES := 2
const PARTY_HALF := 8.5
## Parte de la orilla que tiene que estar libre para armar una fiesta ahí
## (al pie de las paredes altas hay bloques de hielo que la ocupan).
const PARTY_OPEN := 0.6
## Probabilidad de un rincón tranquilo cada CALM_EVERY m de orilla (con
## público 1): pocos, para que el glaciar entero pese como la playa.
const CALM_EVERY := 11.0
const CALM_CHANCE := 0.1
## Islas chatas: un campamento atrás (iglú, fogata, carpa, pingüinos) cada
## tantos metros de orilla que da a la pista.
const CAMP_EVERY := 60.0
## Lugar que ocupa cada cosa (radio en m): nada se pone encima de otra.
const ROOM := {"stand": 0.7, "photo": 0.7, "penguin": 0.42, "bench": 1.25, "log": 1.25, "sled": 0.95,
	"campfire": 1.1, "tent": 2.2, "igloo": 3.0, "snowman": 0.7, "flag": 0.3, "garland": 0.4, "crates": 0.6}
## Tamaño de la sombra de cada cosa (m).
const SHADOW_SIZE := {"stand": 1.35, "photo": 1.35, "sit": 1.4, "sitground": 1.5, "penguin": 0.95,
	"snowman": 1.3, "bench": 2.0, "log": 2.0, "sled": 1.5, "tent": 4.4, "igloo": 6.2, "crates": 1.2, "campfire": 2.0}
## Distancia mínima al agua y al pie de la pared (m). En una orilla angosta
## (como la del fiordo) se achican, así entran al menos pingüinos en fila.
const EDGE_MARGIN := 0.5
const FOOT_MARGIN := 1.2
## El público de un glaciar se agrupa en celdas de este tamaño (m), cada una
## con sus MultiMesh: así se recorta lo que no se ve y lo lejano se apaga
## (BeachCrowd.VISIBLE_UP_TO), aunque el glaciar sea enorme.
const CELL := 150.0
## Probabilidad de que una placa de hielo cerca de la pista tenga pingüinos.
const FLOE_CHANCE := 0.07


## Pone el público en la orilla de `glacier` que da a la pista (lo llama
## GlacierPiece.build con su nodo `root`). Nada si el glaciar no lleva
## público (ver GlacierPiece.crowd_amount). Devuelve el nodo (o null).
static func build(root: Node3D, course: Course, glacier: GlacierPiece) -> Node3D:
	if course.track == null or glacier.outline().size() < 3:
		return null
	var amount := glacier.crowd_amount(course)
	if amount <= 0.0:
		return null
	light_fires(DayTime.of(course))
	var plan := _Plan.new(root, course, glacier, amount)
	plan.run()
	return plan.emit()


## Dónde va la tribuna automática en un mapa de hielo: sobre la orilla de
## nieve de un glaciar con público, cerca de la largada (en tierra firme, con
## el techo nevado). [centro, giro (mirando a la pista)], o [] si no entra en
## ningún glaciar (entonces va al agua, como en los otros mapas). Se busca una
## vez por pista (la usan los glaciares, para dejarle el lugar, y
## CrowdDirector, para ponerla).
static func stand_site(course: Course) -> Array:
	if not course.has_meta("polar_stand_site"):
		course.set_meta("polar_stand_site", _find_stand_site(course))
	return course.get_meta("polar_stand_site")


static func _find_stand_site(course: Course) -> Array:
	if course.track == null or not course.is_ice() or (course.map and not course.map.auto_crowd):
		return []
	var hosts: Array = []
	for piece in course.pieces:
		var g := piece as GlacierPiece
		if g == null or g.outline().size() < 3 or g.crowd_amount(course) <= 0.0:
			continue
		hosts.append([_ccw(Geometry2D.offset_polygon(g.outline(), -0.7)), _grown_feet(g, 1.0)])
	if hosts.is_empty():
		return []
	var track := course.track
	var per_m := TAU / maxf(track.length(), 1.0)
	var start := RaceManager.START_ANGLE + 30.0 * per_m
	var half_depth := BeachCrowd.stand_front() + 0.6
	var footprint := BeachCrowd.stand_outline(BeachCrowd.STAND_LENGTH)
	var probe: Array[Vector3] = [Vector3.ZERO]
	for i in footprint.size():
		var a := footprint[i]
		var b := footprint[(i + 1) % footprint.size()]
		for k in 4:
			var q := a.lerp(b, k / 4.0)
			probe.append(Vector3(q.x, 0.0, q.y))
	for step in 13:
		var along := ((step + 1) / 2) * 6.0 * (1.0 if step % 2 == 1 else -1.0)
		var a := start + along * per_m
		for side in [1.0, -1.0]:
			for gap in [4.0, 6.0, 8.0, 10.0, 12.0, 14.0]:
				var c := track.position_at(a, side * (course.half_width + gap + half_depth))
				var center := track.position_at(a, 0.0)
				var yaw := atan2(center.x - c.x, center.z - c.z)
				var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, 0.0, c.z))
				for host in hosts:
					var ok := true
					for v in probe:
						var w: Vector3 = xf * v
						var p := Vector2(w.x, w.z)
						if not _in_any(p, host[0]) or _in_any(p, host[1]) \
								or absf(track.locate(w).y) < course.half_width + 3.0:
							ok = false
							break
					if ok:
						return [Vector3(c.x, 0.0, c.z), yaw]
	return []


## Lo que se suma a un bote con gente en un mapa de hielo: a veces un pingüino
## polizón parado en el banco de atrás (mira la carrera y salta como la
## gente).
static func boat_extras(boat: Node3D, length: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if rng.randf() > 0.6:
		return
	var k := length / BeachCrowd.BOAT_LENGTH
	var s := BeachCrowd.boat_scale(length)
	var at := Vector3(0.0, BeachCrowd.BOAT_SEAT_Y * s.y, -2.45 * k)
	# El frente del pingüino (-Z) hacia la pista (el -X del bote).
	var basis := Basis(Vector3.UP, PI * 0.5 + PI + rng.randf_range(-0.4, 0.4))
	var items: Array[Transform3D] = [Transform3D(basis, at)]
	var customs: Array[Color] = [penguin_custom(rng)]
	boat.add_child(multimesh("Penguin", "penguin_" + PenguinModels.STAND, items, customs))


## Los polígonos de `polys` que no son agujeros.
## Dónde está cada bloque o placa de un MultiMesh del glaciar: lo que guardó
## GlacierPiece al armarlo (sin pantalla, como en los tests, el MultiMesh no
## devuelve sus transformaciones y la gente terminaba encima de los bloques).
static func _items(mmi: MultiMeshInstance3D) -> Array:
	if mmi.has_meta("items"):
		return mmi.get_meta("items")
	var out: Array = []
	for i in mmi.multimesh.instance_count:
		out.append(mmi.multimesh.get_instance_transform(i))
	return out


## La huella en el piso de un bloque de hielo (su mitad de abajo vista desde
## arriba, en coordenadas del modelo): la caja entera tapaba casi toda la
## orilla de las paredes altas, y los bloques se angostan.
static func _footprint(mesh: Mesh) -> PackedVector2Array:
	if _footprints.has(mesh):
		return _footprints[mesh]
	var box := mesh.get_aabb()
	var low := box.position.y + box.size.y * 0.5
	var pts := PackedVector2Array()
	for v in mesh.get_faces():
		if v.y <= low:
			pts.append(Vector2(v.x, v.z))
	var hull := Geometry2D.convex_hull(pts)
	_footprints[mesh] = hull
	return hull


static var _footprints := {}


static func _ccw(polys: Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for g in polys:
		if (g as PackedVector2Array).size() >= 3 and not Geometry2D.is_polygon_clockwise(g):
			out.append(g)
	return out


## El pie de la pared de un glaciar, agrandado `margin` metros (donde empieza
## el hielo alto, con un margen).
static func _grown_feet(g: GlacierPiece, margin: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if g.height <= 0.5:
		return out
	for foot in g._foot:
		out.append_array(_ccw(Geometry2D.offset_polygon(foot, margin)))
	return out


static func _in_any(p: Vector2, polys: Array) -> bool:
	for g in polys:
		if Geometry2D.is_point_in_polygon(p, g):
			return true
	return false


## El público de un glaciar: dónde va cada cosa. Como en la isla tropical
## (TropicalIslandPiece._plan_crowd): puntos de fiesta donde la pista pasa más
## cerca y, en el resto de la orilla que da a la pista, rincones tranquilos.
## En las islas chatas, además, campamentos más adentro.
class _Plan:
	extends RefCounted

	var root: Node3D
	var course: Course
	var glacier: GlacierPiece
	var amount: float
	var rng := RandomNumberGenerator.new()
	var outline := PackedVector2Array()
	var flat: bool = false
	## Dónde se puede pisar: la figura achicada (lejos del agua) y, fuera, el
	## pie de la pared agrandado.
	var inner: Array[PackedVector2Array] = []
	var walls: Array[PackedVector2Array] = []
	## Lo que ya está puesto (por celdas de 6 m) y el lugar que ocupa.
	var spots := PackedVector2Array()
	var rooms := PackedFloat32Array()
	var near := {}
	## Bloques de hielo del pie de la pared (por celdas de 10 m).
	var seracs := {}
	## Otras piezas que pueden quedar sobre la orilla: [pieza, radio].
	var blockers: Array = []
	## La tribuna, si va en este glaciar (con un margen).
	var stand: Array[PackedVector2Array] = []
	var stand_at := Vector2.INF
	## Triángulos de arriba de la nieve (por celdas de 4 m), para la altura.
	var tris := PackedVector3Array()
	var tri_cells := {}
	## Lo que va: modelo -> [transformaciones, datos].
	var lists := {}
	var hour: int = 0
	var people: int = 0
	var penguins: int = 0

	func _init(r: Node3D, c: Course, g: GlacierPiece, a: float) -> void:
		root = r
		course = c
		glacier = g
		amount = a
		outline = g.outline()
		flat = g.height <= 0.5
		rng.seed = hash([g.shape_seed, roundi(outline[0].x), roundi(outline[0].y), 7])
		hour = DayTime.of(c)
		var edge := minf(PolarCrowd.EDGE_MARGIN, g.shore_width * 0.25)
		inner = PolarCrowd._ccw(Geometry2D.offset_polygon(outline, -edge))
		walls = PolarCrowd._grown_feet(g, minf(PolarCrowd.FOOT_MARGIN, g.shore_width * 0.2))
		var site := PolarCrowd.stand_site(c)
		if not site.is_empty():
			var at: Vector3 = site[0]
			if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), outline):
				stand_at = Vector2(at.x, at.z)
				var xf := Transform3D(Basis(Vector3.UP, float(site[1])), at)
				var poly := PackedVector2Array()
				for q in BeachCrowd.stand_outline(BeachCrowd.STAND_LENGTH):
					var w: Vector3 = xf * Vector3(q.x, 0.0, q.y)
					poly.append(Vector2(w.x, w.z))
				stand = PolarCrowd._ccw(Geometry2D.offset_polygon(poly, 1.6))
		_index_ground()
		_index_seracs()
		_find_blockers()

	# ------------------------------------------------------------ el plan

	func run() -> void:
		var shore := _shore()
		if shore.is_empty():
			return
		var perimeter: float = shore[-1][4] + 2.0
		# Puntos de fiesta: donde la pista pasa más cerca.
		var by_distance := shore.duplicate()
		by_distance.sort_custom(func(x: Array, y: Array) -> bool: return x[3] < y[3])
		var director := CrowdDirector.of(course)
		var parties: Array = []
		for cand in by_distance:
			if cand[3] > PolarCrowd.PARTY_REACH or parties.size() >= PolarCrowd.PARTIES:
				break
			var q: Vector2 = cand[0]
			if director.near_spot(Vector3(q.x, 0.0, q.y), PolarCrowd.PARTY_GAP):
				continue
			if stand_at != Vector2.INF and stand_at.distance_to(q) < PolarCrowd.PARTY_GAP:
				continue
			if _openness(cand) < PolarCrowd.PARTY_OPEN:
				continue
			parties.append(cand)
			director.add_spot(Vector3(q.x, GlacierPiece.SHELF_Y, q.y))
		for p in parties:
			_party(p)
		# El resto de la orilla: grupitos, pingüinos, algún banco o muñeco de nieve.
		var last := -INF
		# Un rincón que tocó en un lugar ocupado (al pie de las paredes altas
		# hay bloques de hielo) se prueba en los puntos siguientes, hasta que
		# entre: así aparece en los huecos entre bloques.
		var due := false
		for s in shore:
			if float(s[4]) - last < PolarCrowd.CALM_EVERY:
				continue
			var busy := false
			for p in parties:
				var gap := absf(float(s[4]) - float(p[4]))
				busy = busy or minf(gap, perimeter - gap) < PolarCrowd.PARTY_HALF + 7.0
			if busy:
				due = false
				continue
			# En una orilla angosta casi no entran fiestas: más rincones (de
			# pingüinos, que entran en fila).
			var chance := PolarCrowd.CALM_CHANCE * minf(amount, 1.5) * (1.6 if glacier.shore_width < 3.5 else 1.0)
			if not due and rng.randf() > chance:
				continue
			var before := people + penguins
			_calm(s)
			due = people + penguins == before
			if not due:
				last = float(s[4])
		if flat:
			_camps(shore)
		_floe_penguins()

	## Qué parte de la orilla de una fiesta en `s` está libre (sin bloques de
	## hielo al pie de la pared, sin la tribuna ni otras piezas): de 0 a 1.
	func _openness(s: Array) -> float:
		var q: Vector2 = s[0]
		var out: Vector2 = s[1]
		var side := Vector2(-out.y, out.x)
		var front := clampf(minf(float(s[5]), 9.0) - 0.6, 1.0, 3.0)
		var free := 0
		var total := 0
		for d in [1.0, (1.0 + front) * 0.5, front]:
			for i in 7:
				var x := lerpf(-PolarCrowd.PARTY_HALF, PolarCrowd.PARTY_HALF, i / 6.0)
				total += 1
				if _free(q - out * d + side * x, PolarCrowd.ROOM["stand"]):
					free += 1
		return float(free) / total

	## La orilla que da a la pista, cada 2 m: [punto, hacia afuera, punto de la
	## pista más cercano, distancia al borde de la pista, recorrido, cuánta
	## orilla hay hasta la pared].
	func _shore() -> Array:
		var out: Array = []
		var normals := GlacierPiece._normals(outline)
		var n := outline.size()
		var along := 0.0
		var next := 0.0
		for i in n:
			var a := outline[i]
			var b := outline[(i + 1) % n]
			var seg := a.distance_to(b)
			while next < along + seg:
				var k := (next - along) / maxf(seg, 0.001)
				var q := a.lerp(b, k)
				var nrm := normals[i].lerp(normals[(i + 1) % n], k).normalized()
				var t := _nearest_track(q)
				var d := q.distance_to(t) - course.half_width
				if d < PolarCrowd.CROWD_REACH and nrm.dot((t - q).normalized()) >= 0.35:
					out.append([q, nrm, t, d, next, _depth(q, nrm)])
				next += 2.0
			along += seg
		return out

	## Cuánta orilla hay hacia adentro desde `q` (hasta el pie de la pared; en
	## una isla chata, mucha).
	func _depth(q: Vector2, out: Vector2) -> float:
		if flat:
			return 40.0
		var d := 0.0
		while d < 16.0:
			d += 0.5
			if PolarCrowd._in_any(q - out * d, walls):
				return d
		return d

	func _nearest_track(p: Vector2) -> Vector2:
		var pts := glacier._track_pts
		var best := pts[0]
		var best_d := INF
		for t in pts:
			var d := p.distance_squared_to(t)
			if d < best_d:
				best_d = d
				best = t
		return best

	## Un punto de fiesta: gente apretada alentando cerca del agua (en grupitos,
	## con pingüinos en el medio), fotógrafos adelante, banderas en las puntas
	## y, si la orilla es ancha, una fogata con bancos y gente sentada, una
	## guirnalda de banderines, una carpa con cajones atrás, un muñeco de nieve
	## y una colonia de pingüinos al costado.
	func _party(s: Array) -> void:
		var q: Vector2 = s[0]
		var out: Vector2 = s[1]
		var track_q: Vector2 = s[2]
		var room := minf(float(s[5]), 9.0)
		var side := Vector2(-out.y, out.x)
		var hue := rng.randf()
		var front := clampf(room - 0.6, 1.0, 3.0)
		var groups := 4 + rng.randi() % 3
		for g in groups:
			if rng.randf() > 0.4 + 0.6 * minf(amount, 1.0):
				continue
			var gx := lerpf(-PolarCrowd.PARTY_HALF, PolarCrowd.PARTY_HALF, (g + rng.randf_range(0.15, 0.85)) / groups)
			var gd := rng.randf_range(1.0, front)
			var members := 2 + rng.randi() % 3
			var placed := 0
			for k in members * 4:
				if placed >= members:
					break
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.0, 1.8)
				var p := q - out * clampf(gd + sin(a) * r * 0.7, 0.9, front + 0.3) + side * (gx + cos(a) * r)
				if rng.randf() < 0.2:
					if _penguin(p, track_q, PenguinModels.CHEER if rng.randf() < 0.6 else PenguinModels.STAND):
						placed += 1
				elif _person("stand%d" % (rng.randi() % BeachCrowd.STANDING), p, track_q, 0.45):
					placed += 1
		for k in 1 + rng.randi() % 3:
			var p := q - out * rng.randf_range(0.9, front) + side * rng.randf_range(-PolarCrowd.PARTY_HALF,
				PolarCrowd.PARTY_HALF)
			_person("stand%d" % (rng.randi() % BeachCrowd.STANDING), p, track_q, 0.45)
		for k in 1 + rng.randi() % 2:
			var p := q - out * rng.randf_range(0.9, 1.4) + side * rng.randf_range(-PolarCrowd.PARTY_HALF,
				PolarCrowd.PARTY_HALF)
			_person("photo%d" % (rng.randi() % BeachCrowd.PHOTO), p, track_q, 0.3)
		for end in [-1.0, 1.0]:
			_thing("flag", q - out * minf(1.2, front) + side * end * (PolarCrowd.PARTY_HALF + 1.2), rng.randf() * TAU,
				hue + 0.5)
		var s_side := 1.0 if rng.randf() < 0.5 else -1.0
		var other := q - out * minf(room * 0.5, 1.6) + side * (PolarCrowd.PARTY_HALF + 3.2) * -s_side
		if room < 4.2:
			# Orilla angosta: no entra más que la gente; unos pingüinos en una punta.
			_colony(other, track_q, 4 + rng.randi() % 4, 1.6)
			return
		_campfire(q - out * minf(room - 1.9, 3.6) + side * (PolarCrowd.PARTY_HALF + 4.0) * s_side, track_q, hue)
		if room >= 5.2:
			_thing("garland", q - out * minf(room - 0.9, 4.4) + side * rng.randf_range(-2.0, 2.0),
				_facing(q, track_q), hue)
		if room >= 7.2:
			var t := q - out * (room - 2.2) + side * rng.randf_range(-4.0, 4.0)
			if _thing("tent", t, _facing(t, track_q) + rng.randf_range(-0.4, 0.4), hue):
				_thing("crates", t + side * 2.6 * s_side + out * 0.6, rng.randf() * TAU, hue)
		_thing("snowman", other + out * 0.4, _facing(other, track_q) + rng.randf_range(-0.5, 0.5), hue + 0.3,
			Vector3.ONE * rng.randf_range(0.8, 0.95))
		_colony(other + side * 3.0 * -s_side - out * 0.6, track_q, 4 + rng.randi() % 4, 2.2)

	## Un rincón tranquilo de la orilla.
	func _calm(s: Array) -> void:
		var q: Vector2 = s[0]
		var out: Vector2 = s[1]
		var track_q: Vector2 = s[2]
		var room := minf(float(s[5]), 9.0)
		var side := Vector2(-out.y, out.x)
		var base := q - out * rng.randf_range(1.0, clampf(room - 0.6, 1.0, 2.6))
		var roll := rng.randf()
		if room < 3.0:
			# Orilla angosta: una fila de pingüinos caminando por el borde y, a
			# veces, alguien mirando.
			var dir := side if rng.randf() < 0.5 else -side
			_penguin_line(q - out * room * 0.5 - dir * 3.0, dir, 2 + rng.randi() % 4)
			if rng.randf() < 0.4:
				_person("stand%d" % (rng.randi() % BeachCrowd.STANDING), q - out * room * 0.5 + dir * 3.5, track_q, 0.4)
			return
		if roll < 0.36:
			# Un grupito mirando (alguno sacando fotos) y a veces un pingüino curioso.
			var n := 2 + rng.randi() % 3
			var placed := 0
			for k in n * 3:
				if placed >= n:
					break
				var p := base + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 1.4)
				var model := "photo%d" % (rng.randi() % BeachCrowd.PHOTO) if rng.randf() < 0.15 \
					else "stand%d" % (rng.randi() % BeachCrowd.STANDING)
				if _person(model, p, track_q, 0.5):
					placed += 1
			if rng.randf() < 0.45:
				_penguin(base + side * rng.randf_range(1.4, 2.2) * (1.0 if rng.randf() < 0.5 else -1.0), track_q,
					PenguinModels.STAND)
		elif roll < 0.58:
			_colony(base, track_q, 3 + rng.randi() % 4, 1.5)
		elif roll < 0.7 and room >= 2.8:
			# Un banco mirando a la pista con gente sentada.
			var p := q - out * clampf(room - 1.2, 1.4, 2.4)
			var yaw := _facing(p, track_q)
			if _thing("bench", p, yaw):
				_seated(p, yaw, 1.0)
		elif roll < 0.8:
			# Un muñeco de nieve y quienes lo hicieron (algunos chicos).
			var yaw := _facing(base, track_q) + rng.randf_range(-0.5, 0.5)
			if _thing("snowman", base, yaw, rng.randf(), Vector3.ONE * rng.randf_range(0.75, 0.95)):
				for k in 1 + rng.randi() % 2:
					_person("stand%d" % (rng.randi() % BeachCrowd.STANDING), base + side * rng.randf_range(1.2, 1.8)
						* (1.0 if k == 0 else -1.0), track_q, 0.6)
		elif roll < 0.9 and room >= 2.6:
			# Alguien sentado en su trineo y un amigo parado al lado.
			var p := q - out * clampf(room - 1.0, 1.3, 2.0)
			var yaw := _facing(p, track_q) + rng.randf_range(-0.3, 0.3)
			if _thing("sled", p, yaw):
				_add("sitground%d" % (rng.randi() % PolarCrowd.SLEDDING), Transform3D(Basis(Vector3.UP, yaw),
					_at(p) + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -0.2)), BeachCrowd.custom(rng), "sitground")
				people += 1
				_person("stand%d" % (rng.randi() % BeachCrowd.STANDING), p + side * 1.5, track_q, 0.4)
		else:
			_person("photo%d" % (rng.randi() % BeachCrowd.PHOTO), base, track_q, 0.3)
			_person("stand%d" % (rng.randi() % BeachCrowd.STANDING), base + side * 1.5, track_q, 0.5)

	## Islas chatas: campamentos más adentro, de fondo detrás de la gente.
	func _camps(shore: Array) -> void:
		var last := -INF
		var k := 0
		for s in shore:
			if float(s[4]) - last < PolarCrowd.CAMP_EVERY:
				continue
			last = float(s[4])
			if rng.randf() > 0.8 * minf(amount, 1.25):
				continue
			var q: Vector2 = s[0]
			var out: Vector2 = s[1]
			var track_q: Vector2 = s[2]
			var side := Vector2(-out.y, out.x)
			_camp(q - out * rng.randf_range(10.0, 15.0) + side * rng.randf_range(-6.0, 6.0), out, track_q)
			if k % 2 == 0:
				# Una colonia de pingüinos más atrás y una fila que va al agua.
				var c := q - out * rng.randf_range(20.0, 28.0) + side * rng.randf_range(-12.0, 12.0)
				_colony(c, track_q, 5 + rng.randi() % 4, 3.0)
				_penguin_line(c + out * 4.0, (out + side * rng.randf_range(-0.4, 0.4)).normalized(), 3 + rng.randi() % 4)
			k += 1

	## Un campamento: iglú, fogata con gente, carpa, bandera, a veces un muñeco
	## de nieve y algún pingüino dando vueltas.
	func _camp(c: Vector2, out: Vector2, track_q: Vector2) -> void:
		var side := Vector2(-out.y, out.x)
		var hue := rng.randf()
		var igloo := c - out * rng.randf_range(1.0, 3.0) + side * rng.randf_range(-2.0, 2.0)
		_thing("igloo", igloo, _facing(igloo, track_q) + rng.randf_range(-0.6, 0.6))
		var fire := c + out * 3.2 + side * rng.randf_range(-2.0, 2.0)
		_campfire(fire, track_q, hue)
		var s_side := 1.0 if rng.randf() < 0.5 else -1.0
		var tent := c + side * 6.5 * s_side + out * rng.randf_range(-1.0, 1.5)
		if _thing("tent", tent, _facing(tent, fire), hue):
			_thing("crates", tent + side * 2.4 * s_side, rng.randf() * TAU, hue)
		_thing("flag", igloo + side * 3.4 * -s_side, rng.randf() * TAU, hue + 0.5)
		if rng.randf() < 0.5:
			var p := c + side * 5.0 * -s_side + out * 2.0
			_thing("snowman", p, _facing(p, track_q), hue + 0.3, Vector3.ONE * rng.randf_range(0.8, 0.95))
		for k in 1 + rng.randi() % 3:
			_person("stand%d" % (rng.randi() % BeachCrowd.STANDING), fire + out * rng.randf_range(1.8, 3.0)
				+ side * rng.randf_range(-3.0, 3.0), track_q, 0.5)
		for k in 1 + rng.randi() % 3:
			_penguin(c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.0, 7.0), track_q, PenguinModels.STAND,
				0.0, rng.randf() * TAU)

	## Fogata con las llamas, la luz en la nieve y, alrededor, dos o tres
	## bancos o troncos mirando al fuego con gente sentada.
	func _campfire(c: Vector2, track_q: Vector2, hue: float) -> bool:
		if not _thing("campfire", c, rng.randf() * TAU, hue):
			return false
		var at := _at(c)
		var data := Color(0.0, 0.0, rng.randf(), 0.0)
		_add("fire", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at), data)
		if hour != GameSettings.TimeOfDay.DAY:
			_add("glow", Transform3D(Basis.from_scale(Vector3(9.0, 1.0, 9.0)), at + Vector3.UP * 0.05), data)
			_add("halo", Transform3D(Basis(), at + Vector3.UP * 1.1), Color(1.0, 0.55, 0.2, data.b))
		var n := 2 + rng.randi() % 2
		var a0 := rng.randf() * TAU
		for i in n:
			var a := a0 + TAU * i / n + rng.randf_range(-0.25, 0.25)
			var p := c + Vector2.from_angle(a) * 2.2
			var yaw := _facing(p, c)
			if _thing("bench" if rng.randf() < 0.5 else "log", p, yaw):
				_seated(p, yaw, 0.8)
		return true

	## Gente sentada en un banco o tronco en `p` (mirando hacia `yaw`).
	func _seated(p: Vector2, yaw: float, chance: float) -> void:
		var basis := Basis(Vector3.UP, yaw)
		for x in [-0.55, 0.55]:
			if rng.randf() > chance:
				continue
			var w: Vector3 = _at(p) + basis * Vector3(x * BeachCrowd.SIZE, 0.0, 0.0)
			_add("sit%d" % (rng.randi() % BeachCrowd.SITTING), Transform3D(basis, w), BeachCrowd.custom(rng), "sit")
			people += 1

	## Unos pingüinos juntos alrededor de `c` (parados, festejando con las
	## aletas arriba y alguno de panza).
	func _colony(c: Vector2, track_q: Vector2, count: int, radius: float) -> void:
		var placed := 0
		for k in count * 3:
			if placed >= count:
				break
			var p := c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius
			var roll := rng.randf()
			var pose := PenguinModels.STAND if roll < 0.55 else (PenguinModels.CHEER if roll < 0.8 else PenguinModels.SLIDE)
			if _penguin(p, track_q, pose, 0.8 if pose == PenguinModels.SLIDE else 0.6):
				placed += 1

	## Una fila de pingüinos caminando hacia `dir` (se bambolean en el shader).
	func _penguin_line(start: Vector2, dir: Vector2, count: int) -> void:
		var perp := Vector2(-dir.y, dir.x)
		var yaw := atan2(dir.x, dir.y)
		var room: float = PolarCrowd.ROOM["penguin"]
		for i in count:
			var p := start + dir * (i * 1.3) + perp * sin(i * 0.9) * 0.3
			if not _free(p, room):
				continue
			var s := rng.randf_range(1.05, 1.3)
			var basis := Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * s)
			_take(p, room)
			_add("penguin_" + PenguinModels.STAND, Transform3D(basis, _at(p)), Color(0.5, 0.0, fposmod(i * 0.37, 1.0),
				0.5), "penguin", s)
			penguins += 1

	## Pingüinos en las placas de hielo que flotan cerca (del lado de la pista):
	## quietos, con el material de siempre (PenguinModels.material()).
	func _floe_penguins() -> void:
		for node in root.get_children():
			var mmi := node as MultiMeshInstance3D
			if mmi == null or not String(mmi.name).begins_with("Floes"):
				continue
			var mm := mmi.multimesh
			var top := mm.mesh.get_aabb().end.y
			# Donde la orilla es angosta (y la tapan los bloques), el público
			# son los pingüinos de las placas.
			var chance := PolarCrowd.FLOE_CHANCE * minf(amount, 1.5) * (3.0 if glacier.shore_width < 3.5 else 1.0)
			for xf: Transform3D in PolarCrowd._items(mmi):
				var p := Vector2(xf.origin.x, xf.origin.z)
				if glacier.facing(p) < 0.6 or rng.randf() > chance:
					continue
				var scale := xf.basis.get_scale()
				var r := minf(scale.x, scale.z) * 0.45
				for k in 1 + rng.randi() % 2:
					var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, r)
					var pose := PenguinModels.SLIDE if rng.randf() < 0.3 else PenguinModels.STAND
					var s := rng.randf_range(1.0, 1.25)
					var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
					_add("still_" + pose, Transform3D(basis, Vector3(q.x, top * scale.y * 0.8, q.y)),
						PolarCrowd.penguin_custom(rng, 1.0))
					penguins += 1

	# ------------------------------------------------------------ poner cosas

	## Giro para que el +Z de algo en `p` mire hacia `to`.
	func _facing(p: Vector2, to: Vector2) -> float:
		var d := to - p
		return atan2(d.x, d.y)

	## Una persona parada (o sacando fotos) en `p`, mirando a la pista.
	func _person(model: String, p: Vector2, track_q: Vector2, turn: float) -> bool:
		var room: float = PolarCrowd.ROOM["stand"]
		if not _free(p, room):
			return false
		_take(p, room)
		var yaw := _facing(p, track_q) + rng.randf_range(-turn, turn)
		var basis := Basis(Vector3.UP, yaw) * BeachCrowd.body(rng)
		_add(model, Transform3D(basis, _at(p)), BeachCrowd.custom(rng), model.rstrip("0123456789"))
		people += 1
		return true

	## Un pingüino en `p`, mirando a la pista (o hacia `yaw`).
	func _penguin(p: Vector2, track_q: Vector2, pose: String, turn: float = 0.6, yaw: float = INF) -> bool:
		var s := rng.randf_range(1.1, 1.45)
		var room: float = PolarCrowd.ROOM["penguin"] * s * (1.4 if pose == PenguinModels.SLIDE else 1.0)
		if not _free(p, room):
			return false
		_take(p, room)
		if yaw == INF:
			yaw = _facing(p, track_q) + rng.randf_range(-turn, turn)
		# El frente de los pingüinos es -Z: media vuelta.
		var basis := Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * s)
		var doing := 1.0 if pose == PenguinModels.SLIDE else 0.0
		_add("penguin_" + pose, Transform3D(basis, _at(p)), PolarCrowd.penguin_custom(rng, doing), "penguin", s)
		penguins += 1
		return true

	## Una cosa de la nieve en `p`, girada `yaw`. false si ahí no entra.
	func _thing(model: String, p: Vector2, yaw: float, hue: float = -1.0, scale: Vector3 = Vector3.ONE) -> bool:
		var room: float = PolarCrowd.ROOM.get(model, 0.5) * scale.x
		if not _free(p, room):
			return false
		_take(p, room)
		var basis := Basis(Vector3.UP, yaw).scaled(scale)
		_add(model, Transform3D(basis, _at(p)), BeachCrowd.custom(rng, fposmod(hue, 1.0) if hue >= 0.0 else -1.0),
			model, scale.x)
		return true

	## Agrega una instancia (y su sombra, si tiene: `shadow` dice cuál).
	func _add(model: String, xf: Transform3D, data: Color, shadow: String = "", size: float = 1.0) -> void:
		if not lists.has(model):
			lists[model] = [[] as Array[Transform3D], [] as Array[Color]]
		(lists[model][0] as Array[Transform3D]).append(xf)
		(lists[model][1] as Array[Color]).append(data)
		if PolarCrowd.SHADOW_SIZE.has(shadow):
			var w: float = PolarCrowd.SHADOW_SIZE[shadow] * size
			_add("shadow", Transform3D(Basis.from_scale(Vector3(w, 1.0, w)), xf.origin + Vector3.UP * 0.02), Color())

	## El punto en la nieve (a la altura del suelo).
	func _at(p: Vector2) -> Vector3:
		return Vector3(p.x, _ground(p), p.y)

	## true si algo de radio `room` entra en `p`: sobre la nieve (lejos del agua
	## y del pie de la pared), sin bloques de hielo, sin la tribuna, sin otras
	## piezas y sin nada ya puesto.
	func _free(p: Vector2, room: float) -> bool:
		var r := room * 0.7
		for k in 5:
			var q := p
			if k > 0:
				q += Vector2.from_angle(TAU * k / 4.0) * r
			if not PolarCrowd._in_any(q, inner) or PolarCrowd._in_any(q, walls) or PolarCrowd._in_any(q, stand):
				return false
		var cell := Vector2i(floori(p.x / 10.0), floori(p.y / 10.0))
		var around := room * 0.8
		for item in seracs.get(cell, []):
			var to_local: Transform3D = item[0]
			var foot: PackedVector2Array = item[1]
			for k in 5:
				var q := p
				if k > 0:
					q += Vector2.from_angle(TAU * k / 4.0 + 0.4) * around
				var local := to_local * Vector3(q.x, 0.0, q.y)
				if Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), foot):
					return false
		for b in blockers:
			var piece: MapPiece = b[0]
			var br: float = b[1]
			if br >= 0.0:
				if Vector2(piece.get("x"), piece.get("z")).distance_to(p) < br + room:
					return false
				continue
			for k in 5:
				var q := p
				if k > 0:
					q += Vector2.from_angle(TAU * k / 4.0) * (room + 0.4)
				if piece.covers(q.x, q.y):
					return false
		var c := Vector2i(floori(p.x / 6.0), floori(p.y / 6.0))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for k in near.get(Vector2i(c.x + dx, c.y + dy), []):
					if spots[k].distance_to(p) < room + rooms[k]:
						return false
		return true

	## Anota que algo de radio `room` ocupa `p`.
	func _take(p: Vector2, room: float) -> void:
		var c := Vector2i(floori(p.x / 6.0), floori(p.y / 6.0))
		if not near.has(c):
			near[c] = []
		(near[c] as Array).append(spots.size())
		spots.append(p)
		rooms.append(room)

	# ------------------------------------------------------------ el lugar

	## La altura de la nieve, sacada de la malla del glaciar (las islas chatas
	## tienen lomas): los triángulos de arriba, por celdas.
	func _index_ground() -> void:
		var mi := root.get_node_or_null("Ice") as MeshInstance3D
		if mi == null or mi.mesh == null:
			return
		var arrays := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var order := PackedInt32Array()
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			order = idx
		else:
			order.resize(verts.size())
			for i in verts.size():
				order[i] = i
		for t in range(0, order.size() - 2, 3):
			var a := verts[order[t]]
			var b := verts[order[t + 1]]
			var c := verts[order[t + 2]]
			if maxf(a.y, maxf(b.y, c.y)) > 5.0:
				continue
			var nrm := (b - a).cross(c - a)
			if nrm.length_squared() < 1e-8 or absf(nrm.normalized().y) < 0.6:
				continue
			var k := tris.size() / 3
			tris.append(a)
			tris.append(b)
			tris.append(c)
			var x0 := floori(minf(a.x, minf(b.x, c.x)) / 4.0)
			var x1 := floori(maxf(a.x, maxf(b.x, c.x)) / 4.0)
			var z0 := floori(minf(a.z, minf(b.z, c.z)) / 4.0)
			var z1 := floori(maxf(a.z, maxf(b.z, c.z)) / 4.0)
			for x in range(x0, x1 + 1):
				for z in range(z0, z1 + 1):
					var key := Vector2i(x, z)
					if not tri_cells.has(key):
						tri_cells[key] = []
					(tri_cells[key] as Array).append(k)

	func _ground(p: Vector2) -> float:
		var best := -INF
		for k in tri_cells.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), []):
			var a := tris[k * 3]
			var b := tris[k * 3 + 1]
			var c := tris[k * 3 + 2]
			var v0 := Vector2(b.x - a.x, b.z - a.z)
			var v1 := Vector2(c.x - a.x, c.z - a.z)
			var v2 := Vector2(p.x - a.x, p.y - a.z)
			var den := v0.x * v1.y - v1.x * v0.y
			if absf(den) < 1e-6:
				continue
			var u := (v2.x * v1.y - v1.x * v2.y) / den
			var w := (v0.x * v2.y - v2.x * v0.y) / den
			if u < -0.001 or w < -0.001 or u + w > 1.001:
				continue
			best = maxf(best, a.y + u * (b.y - a.y) + w * (c.y - a.y))
		return best if best > -INF else GlacierPiece.SHELF_Y

	## Los bloques de hielo del pie de la pared (los pone GlacierPiece antes):
	## la gente no se mete adentro.
	func _index_seracs() -> void:
		for node in root.get_children():
			var mmi := node as MultiMeshInstance3D
			if mmi == null or not String(mmi.name).begins_with("Seracs"):
				continue
			var box := mmi.multimesh.mesh.get_aabb()
			var foot := PolarCrowd._footprint(mmi.multimesh.mesh)
			for xf: Transform3D in PolarCrowd._items(mmi):
				var item := [xf.affine_inverse(), foot]
				var s := xf.basis.get_scale()
				var reach := maxf(box.size.x * s.x, box.size.z * s.z) * 0.6 + 2.0
				var lo := Vector2i(floori((xf.origin.x - reach) / 10.0), floori((xf.origin.z - reach) / 10.0))
				var hi := Vector2i(floori((xf.origin.x + reach) / 10.0), floori((xf.origin.z + reach) / 10.0))
				for x in range(lo.x, hi.x + 1):
					for z in range(lo.y, hi.y + 1):
						var key := Vector2i(x, z)
						if not seracs.has(key):
							seracs[key] = []
						(seracs[key] as Array).append(item)

	## Otras piezas del mapa que pueden quedar sobre la orilla (como en la isla
	## tropical: formaciones de roca, arcos, barcos hundidos...), solo las que
	## están cerca de este glaciar.
	func _find_blockers() -> void:
		var lo := outline[0]
		var hi := outline[0]
		for p in outline:
			lo = lo.min(p)
			hi = hi.max(p)
		var area := Rect2(lo, hi - lo).grow(40.0)
		for piece in course.pieces:
			if piece == glacier or piece is IslandSplitPiece or piece is LightStringPiece or piece is JungleCanopyPiece:
				continue
			var x: Variant = piece.get("x")
			var z: Variant = piece.get("z")
			if x != null and z != null and not area.has_point(Vector2(float(x), float(z))):
				continue
			if piece.has_method("outline"):
				var o: PackedVector2Array = piece.outline()
				if o.is_empty():
					continue
				var bounds := Rect2(o[0], Vector2.ZERO)
				for q in o:
					bounds = bounds.expand(q)
				if not area.intersects(bounds):
					continue
			if piece is ShipwreckPiece:
				blockers.append([piece, 9.0 * (piece as ShipwreckPiece).size])
			elif piece is RockArchPiece:
				blockers.append([piece, (piece as RockArchPiece).span * 1.1])
			elif piece is WaterfallPiece:
				blockers.append([piece, (piece as WaterfallPiece).width * 0.5])
			elif piece is GeyserPiece:
				blockers.append([piece, Geyser.RADIUS + 2.0])
			elif piece.has_method("covers"):
				blockers.append([piece, -1.0])

	# ------------------------------------------------------------ armar

	## Arma las MultiMesh, por celdas (ver CELL), en un nodo "PolarCrowd".
	func emit() -> Node3D:
		if lists.is_empty():
			return null
		var crowd := Node3D.new()
		crowd.name = "PolarCrowd"
		crowd.set_meta("people", people)
		crowd.set_meta("penguins", penguins)
		root.add_child(crowd)
		var cells := {}
		for model in lists:
			var xfs: Array[Transform3D] = lists[model][0]
			var data: Array[Color] = lists[model][1]
			for i in xfs.size():
				var o := xfs[i].origin
				var key := Vector2i(floori(o.x / PolarCrowd.CELL), floori(o.z / PolarCrowd.CELL))
				if not cells.has(key):
					cells[key] = {}
				var per: Dictionary = cells[key]
				if not per.has(model):
					per[model] = [[] as Array[Transform3D], [] as Array[Color]]
				(per[model][0] as Array[Transform3D]).append(xfs[i])
				(per[model][1] as Array[Color]).append(data[i])
		for key in cells:
			var cell := Node3D.new()
			cell.name = "Cell_%d_%d" % [key.x, key.y]
			crowd.add_child(cell)
			var per: Dictionary = cells[key]
			for model in per:
				var mmi := PolarCrowd.multimesh("Crowd_" + model, model, per[model][0], per[model][1])
				# Que se vea hasta VISIBLE_UP_TO desde cualquier punto del grupo
				# (el alcance se mide desde el centro).
				var box := mmi.multimesh.get_aabb()
				mmi.visibility_range_end = BeachCrowd.VISIBLE_UP_TO + Vector2(box.size.x, box.size.z).length() * 0.5
				# Dónde está cada uno (sin pantalla, como en los tests, el
				# MultiMesh no lo devuelve).
				mmi.set_meta("items", per[model][0])
				cell.add_child(mmi)
		return crowd
