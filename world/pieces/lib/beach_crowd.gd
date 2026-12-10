class_name BeachCrowd
extends RefCounted
## El público: gente (parada, sentada en sillas playeras o tirada en toallas),
## reposeras, sombrillas a rayas, carpas, banderas, la tribuna de la largada
## (palapa sobre pilotes en el agua) y los botes de remos con gente. Cada cosa
## es una malla chica armada con cajas y esferas, que se repite con MultiMesh;
## el color de cada uno y cómo se mueve salen del shader (crowd.gdshader) y de
## los datos de cada instancia (ver custom()). La gente está tranquila y se
## entusiasma cuando pasa un surfista cerca, y siempre mira al más cercano
## (ver CrowdDirector, que les avisa dónde están).
##
## Para que la gente no se parezca entre sí: muchas remeras (lisas, a rayas,
## con lunares o sin remera), shorts, pieles y pelos, varios peinados y
## sombreros, y cosas que lleva solo alguno (anteojos de sol, collar de
## flores). Lo que lleva cada uno lo elige el shader con sus datos, así no
## hace falta una malla por combinación.
##
## Todo mira hacia +Z (hacia la pista, una vez girado) con la base en y = 0.

const SHADER := preload("res://world/pieces/lib/crowd.gdshader")
const OUTLINE_SHADER := preload("res://world/pieces/lib/crowd_outline.gdshader")
const SHADOW_SHADER := preload("res://world/pieces/lib/crowd_shadow.gdshader")

## Qué parte es cada vértice (ver crowd.gdshader).
const FIXED := 0.0
const SKIN := 0.25
const OWN := 0.5
const FLOWER := 0.625
const ACCENT := 0.75
const HAIR := 0.875
const WHITE := 1.0

## Tonos de piel y colores de pelo de la gente. Cada persona saca uno de cada
## lista (ver el shader): los dos últimos pelos son teñidos y salen poco.
const SKIN_TONES := [
	Color("#f3d0b0"), Color("#fbe4d0"), Color("#e8b98f"), Color("#d09a6a"), Color("#b97b45"), Color("#8a5a3b"),
	Color("#6b432a"), Color("#4a2e1c"),
]
const HAIR_TONES := [
	Color("#f0c13a"), Color("#7a4a24"), Color("#222222"), Color("#d2552b"), Color("#e8e8e8"), Color("#9a521c"),
	Color("#3b2416"), Color("#c9a26b"), Color("#ef6fb0"), Color("#3fa7e0"),
]
## Remeras: colores de playa bien distintos entre sí (vivos, oscuros y claros).
const SHIRT_COLORS := [
	Color("#e8574a"), Color("#f39a2b"), Color("#f6d53b"), Color("#9bd147"), Color("#3fa35b"), Color("#2ec4b6"),
	Color("#4aa8e8"), Color("#2b3f7a"), Color("#8a5cc9"), Color("#f07aa8"), Color("#d6336c"), Color("#f4f1ea"),
	Color("#2d2d33"), Color("#9a9ea6"), Color("#d8c08a"), Color("#8c2f39"),
]
## Shorts y mallas (y la gorra).
const SHORTS_COLORS := [
	Color("#4a6fa5"), Color("#26335a"), Color("#c8b07a"), Color("#2a2a2e"), Color("#ecebe6"), Color("#c94a3c"),
	Color("#2d8f8a"), Color("#6f7a3a"),
]

## Colores fijos (caños, paja, madera, ojos...). Van al shader como una lista
## (fixed_colors) y cada vértice dice cuál usa: el color de vértice no llega
## a la MultiMesh en el navegador.
const FIXED_COLORS := [
	Color("2b1d14"), Color("5a3a22"), Color("c99a4b"), Color("111111"),
	Color("c8c8cc"), Color("d9b56a"), Color("f2efe6"), Color("1a1a1a"), Color("7a2e26"),
	Color("c9a46a"), Color("8f6440"), Color("34404f"), Color("a87d3e"), Color("b98a5a"), Color("5e3b22"),
	Color("4b5320"),
]
const FRAME := Color("c8c8cc")
const STRAW := Color("d9b56a")
const POLE := Color("f2efe6")
const EYES := Color("1a1a1a")
const BAMBOO := Color("c9a46a")
const WOOD := Color("8f6440")
const DARK := Color("34404f")
const STRAW_DARK := Color("a87d3e")
const WOOD_LIGHT := Color("b98a5a")
const WOOD_DARK := Color("5e3b22")
const LEAF := Color("4b5320")

## Cosas que lleva solo alguno (ver crowd_motion.gdshaderinc).
const OPT_SHADES := 1
const OPT_LEI := 2
const OPT_FLASH := 3
const OPT_HAIR := 4
const OPT_BUN := 5
const OPT_TAIL := 6

## Modelos de gente (pocos: cada uno es una llamada de dibujo por isla; el
## color y lo que lleva cada persona sale del shader).
## Parados: pelo corto (o pelado), pelo largo, gorra, sombrero de paja,
## rodete (o colita) y afro.
const STANDING := 6
const SITTING := 3
const LYING := 2
## Sentados en la toalla (de noche no se toma sol).
const GROUND_SITTING := 3
## Fotógrafos (en la tribuna de la meta): sacan fotos con flash.
const PHOTO := 2

## Hasta dónde se ve el público (m): más lejos son puntitos y pesan mucho.
const VISIBLE_UP_TO := 200.0
## Tamaño del público al lado del personaje jugable (que mide ~2,7 m).
const PERSON_SCALE := 0.62
## Tamaño de todo el público (gente y cosas, en la misma proporción para que
## los sentados entren en sus sillas). Al lado del personaje jugable, la gente
## mide unos 2,3 m.
const SIZE := 1.35

static var _models: Dictionary = {}
## Por modelo de persona: dónde tiene la cabeza y cómo gira para mirar (ver
## material()).
static var _meta: Dictionary = {}
static var _last_meta: Dictionary = {}
## Materiales compartidos (uno por modelo): CrowdDirector les pasa dónde están
## los surfistas en cada cuadro.
static var _materials: Dictionary = {}
## Escala con la que se arma la pieza actual.
static var _k: float = SIZE
## Movimiento de la pieza actual (la gente acostada se arma en su lugar).
static var _pose := Transform3D.IDENTITY
## Mientras se arma de la cintura para arriba (gira con la mirada) y qué cosa
## opcional es (ver OPT_*).
static var _upper: bool = false
static var _opt: int = 0
## Lista de colores fijos de la pieza que se está armando (UV2.y dice cuál):
## la de la playa, o la de la nieve mientras PolarCrowd arma sus cosas con
## estas mismas piezas (ver PolarCrowd.FIXED_COLORS).
static var fixed_palette: Array = FIXED_COLORS


## Las mallas (se arman una sola vez).
static func models() -> Dictionary:
	if _models.is_empty():
		for i in STANDING:
			_add_model("stand%d" % i, _person(i, false))
		for i in SITTING:
			_add_model("sit%d" % i, _person([0, 1, 3][i], true))
		for i in LYING:
			_add_model("lie%d" % i, _lying(i))
		for i in GROUND_SITTING:
			_add_model("sitground%d" % i, _ground_sitter([0, 5, 4][i]))
		for i in PHOTO:
			_add_model("photo%d" % i, _photographer([2, 0][i]))
		_models["chair"] = _chair()
		_models["lounger"] = _lounger()
		_models["umbrella"] = _umbrella()
		_models["flag"] = _flag()
		_models["towel"] = _towel()
		_models["shadow"] = _shadow()
		_models["tent"] = _tent()
		_models["grandstand"] = _grandstand()
		_models["boat"] = _boat()
	return _models


static func _add_model(key: String, mesh: ArrayMesh) -> void:
	_models[key] = mesh
	_meta[key] = _last_meta


## Tamaño de cada persona parada (chicos, bajos, altos, flacos, anchos). Solo
## en los que están parados: los sentados tienen que entrar en su silla. Ancho
## y fondo iguales, así al girar para mirar no se deforman.
static func body(rng: RandomNumberGenerator) -> Basis:
	var roll := rng.randf()
	var s := 1.0
	if roll < 0.12:
		s = rng.randf_range(0.68, 0.78)
	elif roll < 0.32:
		s = rng.randf_range(0.87, 0.95)
	elif roll > 0.84:
		s = rng.randf_range(1.04, 1.12)
	var w := rng.randf_range(0.92, 1.1)
	return Basis.from_scale(Vector3(s * w, s * rng.randf_range(0.95, 1.05), s * w))


# ---------------------------------------------------------------- tribuna

## Largo y fondo de la tribuna (m), sus gradas (alto, fondo de cada una) y la
## altura del piso sobre el agua.
const STAND_LENGTH := 22.0
const STAND_TIERS := 3
const STAND_STEP := Vector2(0.9, 1.7)
const STAND_FLOOR := 1.1
## Hasta dónde bajan los pilotes (bajo el agua).
const STAND_BOTTOM := -2.6
## Techo de paja a un agua: la parte de abajo de las vigas atrás y adelante
## (y = altura; cae hacia la pista), y cuánto sale el techo afuera.
const STAND_ROOF_BACK := 7.3
const STAND_ROOF_FRONT := 5.95
const STAND_EAVE_FRONT := 1.5
const STAND_EAVE_BACK := 1.0
const STAND_EAVE_SIDE := 0.8
## Grosor de las vigas, de los cabios y de la paja.
const STAND_BEAM := 0.26
const STAND_RAFTER := 0.16
const STAND_THATCH := 0.24


## Mitad del fondo de la tribuna (las gradas van de -esto a +esto en z).
static func stand_front() -> float:
	return STAND_TIERS * STAND_STEP.y * 0.5


## Altura de la parte de arriba de las vigas del techo en `z` (cae hacia la
## pista): ahí terminan las columnas y se apoyan los cabios.
static func stand_roof_y(z: float) -> float:
	var front := stand_front()
	return lerpf(STAND_ROOF_BACK, STAND_ROOF_FRONT, (z + front) / (2.0 * front))


## Altura de arriba de la paja en `z`.
static func stand_roof_top(z: float) -> float:
	return stand_roof_y(z) + STAND_RAFTER + STAND_THATCH


## Dónde van las columnas que van del agua al techo (x).
static func stand_columns(length: float = STAND_LENGTH) -> Array[float]:
	var h := length * 0.5 - 0.2
	if is_equal_approx(length, STAND_LENGTH):
		return [-h, -STAND_LENGTH / 6.0, STAND_LENGTH / 6.0, h]
	# Más larga o más corta: una columna cada 7 m, más o menos.
	var gaps := maxi(roundi(length / (STAND_LENGTH / 3.0)), 1)
	var out: Array[float] = []
	for k in gaps + 1:
		out.append(lerpf(-h, h, float(k) / gaps))
	return out


## Cuánto puede medir una tribuna (m).
const STAND_MIN := 8.0
const STAND_MAX := 80.0


## El modelo de una tribuna de ese largo (se arma la primera vez que se pide).
static func stand_model(length: float = STAND_LENGTH) -> String:
	models()
	if is_equal_approx(length, STAND_LENGTH):
		return "grandstand"
	var key := "grandstand_%d" % roundi(length * 10.0)
	if not _models.has(key):
		_models[key] = _grandstand(length)
	return key


## Lugar mínimo entre dos personas paradas (m, de centro a centro): con las
## manos arriba no se tocan la cabeza (las manos llegan a ~0,8 m del centro).
const SPOT_GAP := 1.4


## Dónde va parada la gente en la tribuna (en su espacio: +Z mira a la pista).
## Cada grada, una fila; sin pegarse a las columnas (la gente del borde
## chocaría las manos con ellas).
static func grandstand_spots(length: float = STAND_LENGTH) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var front := stand_front()
	var cols := stand_columns(length)
	for tier in STAND_TIERS:
		var y := STAND_FLOOR + tier * STAND_STEP.x
		var z := front - (tier + 0.5) * STAND_STEP.y
		var x := -length * 0.5 + 0.9 + (SPOT_GAP * 0.5 if tier % 2 else 0.0)
		while x < length * 0.5 - 0.8:
			var free := true
			if tier == 0 or tier == STAND_TIERS - 1:
				for c in cols:
					free = free and absf(x - c) > 0.75
			if free:
				out.append(Vector3(x, y, z))
			x += SPOT_GAP
	return out


## Dónde van las banderas arriba del techo (la base del palo sobre la paja).
static func stand_flag_spots(length: float = STAND_LENGTH) -> Array[Vector3]:
	var z := -stand_front() - 0.4
	var out: Array[Vector3] = []
	# Una en cada punta y, entre ellas, una cada 10 m más o menos.
	var gaps := maxi(roundi(length / (STAND_LENGTH * 0.5)), 1)
	for k in gaps + 1:
		var x := lerpf(-length * 0.5 + 1.0, length * 0.5 - 1.0, float(k) / gaps)
		out.append(Vector3(x, stand_roof_top(z) - 0.06, z))
	return out


## La tribuna vista desde arriba (en su espacio), para que las olas grandes se
## apaguen antes de llegar.
static func stand_outline(length: float = STAND_LENGTH) -> PackedVector2Array:
	var hx := length * 0.5 + 0.5
	var front := stand_front()
	return PackedVector2Array([Vector2(-hx, -front - 0.6), Vector2(hx, -front - 0.6), Vector2(hx, front + 0.6),
		Vector2(-hx, front + 0.6)])


# ---------------------------------------------------------------- bote

## Bote de remos de madera (m): largo, manga, quilla (abajo del agua), borda
## (arriba) y el piso de adentro, donde se para la gente.
const BOAT_LENGTH := 6.4
const BOAT_BEAM := 2.1
const BOAT_KEEL := -0.42
const BOAT_GUNWALE := 0.8
const BOAT_DECK := 0.22
## Bancos: dónde van (z) y a qué altura queda el asiento. En el de atrás van
## los remos.
const BOAT_SEATS := [1.9, -0.9, -2.3]
const BOAT_SEAT_Y := 0.72


## La gente del bote (en su espacio: la pista queda a -X): [lugar, sentado].
## Los sentados van en los dos primeros bancos y uno parado entre ellos, sin
## tocarse (ver SPOT_GAP).
## En un bote más largo (`length`) los bancos quedan más separados y entra más
## gente parada entre ellos.
static func boat_spots(length: float = BOAT_LENGTH) -> Array:
	var k := length / BOAT_LENGTH
	var out := [
		[Vector3(0.15, BOAT_DECK, 1.9 * k), true],
		[Vector3(0.25, BOAT_DECK, 0.5 * k), false],
		[Vector3(0.15, BOAT_DECK, -0.9 * k), true],
	]
	if k <= 1.05:
		return out
	# Entre los que ya están, y hacia la punta de atrás hasta el banco de los remos.
	var zs: Array[float] = [1.9 * k, 0.5 * k, -0.9 * k, -2.3 * k + SPOT_GAP * 0.5]
	for i in zs.size() - 1:
		var room := zs[i] - zs[i + 1]
		var extra := int(floor(room / SPOT_GAP)) - (1 if i < zs.size() - 2 else 0)
		for j in extra:
			var z := zs[i] - room * float(j + 1) / (extra + 1)
			out.append([Vector3(0.2 if j % 2 == 0 else 0.1, BOAT_DECK, z), false])
	return out


## Cuánto puede medir un bote con gente (m) y cuánto se ensancha al alargarlo
## (menos que a lo largo: un bote el doble de largo no es el doble de ancho).
const BOAT_MIN := 4.0
const BOAT_MAX := 24.0


static func boat_scale(length: float = BOAT_LENGTH) -> Vector3:
	var k := length / BOAT_LENGTH
	var wide := pow(k, 0.35)
	return Vector3(wide, pow(k, 0.2), k)


## Datos de una instancia: color propio, piel, fase y ganas (ver
## crowd.gdshader). Con `hue` (0..1) el color propio es de esa familia: así
## las cosas de un mismo lugar (carpa, banderas, sillas) combinan. La gente no
## lo usa: cada uno tiene su ropa.
static func custom(rng: RandomNumberGenerator, hue: float = -1.0) -> Color:
	var own := rng.randf() if hue < 0.0 else fposmod(hue + rng.randf_range(-0.09, 0.09), 1.0)
	# Ganas: hay de todo; los que tienen muchas saltan mucho.
	return Color(own, rng.randf(), rng.randf(), pow(rng.randf(), 0.9))


## Todos los materiales del público (para CrowdDirector).
static func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for m in _materials.values():
		out.append(m)
		if m.next_pass:
			out.append(m.next_pass as ShaderMaterial)
	return out


static func is_person(model: String) -> bool:
	return model.begins_with("stand") or model.begins_with("sit") or model.begins_with("lie") \
		or model.begins_with("photo")


## El material de un modelo (compartido). `ola`: la gente de la tribuna, que
## además hace la ola (dirección a lo largo de la tribuna).
static func material(model: String, ola: Vector2 = Vector2.ZERO) -> ShaderMaterial:
	var key := model if ola == Vector2.ZERO else "%s@%.2f,%.2f" % [model, ola.x, ola.y]
	if _materials.has(key):
		return _materials[key]
	models()
	var mat := ShaderMaterial.new()
	if model == "shadow":
		mat.shader = SHADOW_SHADER
		_materials[key] = mat
		return mat
	mat.shader = SHADER
	var person := is_person(model)
	mat.set_shader_parameter("fixed_colors", _vec3s(FIXED_COLORS))
	mat.set_shader_parameter("skin_tones", _vec3s(SKIN_TONES))
	mat.set_shader_parameter("hair_tones", _vec3s(HAIR_TONES))
	mat.set_shader_parameter("shirt_colors", _vec3s(SHIRT_COLORS))
	mat.set_shader_parameter("shorts_colors", _vec3s(SHORTS_COLORS))
	mat.set_shader_parameter("people", 1.0 if person else 0.0)
	# Las cosas de la playa, un poco vivas (la ropa sale de las listas).
	mat.set_shader_parameter("own_saturation", 0.4)
	mat.set_shader_parameter("accent_saturation", 0.38)
	var ola3 := Vector3(ola.x, ola.y, 1.2 if ola != Vector2.ZERO else 0.0)
	_set_motion(mat, model, ola3)
	# Contorno negro solo en la gente (como los personajes jugables).
	if person:
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		_set_motion(outline, model, ola3)
		mat.next_pass = outline
	_materials[key] = mat
	return mat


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


## Una MultiMesh de un modelo (ver material() por `ola`).
static func multimesh(node_name: String, model: String, items: Array[Transform3D], customs: Array[Color],
		ola: Vector2 = Vector2.ZERO) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = models()[model]
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i])
		mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = material(model, ola)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = VISIBLE_UP_TO
	return mmi


static func _vec3s(colors: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c in colors:
		out.append(Vector3(c.r, c.g, c.b))
	return out


# ---------------------------------------------------------------- gente

## Una persona con la misma estructura que los personajes jugables, pero más
## simple: cabeza grande de huevo con ojos de punto (sin boca), pecho y short redondeados,
## piernas cortas, pies redondos y las manos sueltas (sin brazos), arriba para
## alentar. variant: 0 pelo corto (o pelado), 1 pelo largo, 2 gorra, 3
## sombrero de paja, 4 rodete (o colita), 5 afro. El color del pelo y de la
## piel es de cada persona. Se arma con las medidas del personaje jugable y se
## achica a PERSON_SCALE.
static func _person(variant: int, sitting: bool) -> ArrayMesh:
	var st := _begin()
	_k = PERSON_SCALE * SIZE
	var torso := Vector3(0.0, 1.24, 0.0)
	var head := Vector3(0.0, 2.08, 0.02)
	if sitting:
		# Sentado en la silla: muslos para adelante y piernas para abajo.
		_ellipsoid(st, Vector3(0.36, 0.25, 0.38), Vector3(0.0, 0.85, 0.08), ACCENT)
		for side in [-1.0, 1.0]:
			_ellipsoid(st, Vector3(0.15, 0.14, 0.28), Vector3(side * 0.2, 0.86, 0.4), ACCENT)
			_ellipsoid(st, Vector3(0.13, 0.3, 0.13), Vector3(side * 0.2, 0.52, 0.64), SKIN)
			_ellipsoid(st, Vector3(0.13, 0.08, 0.2), Vector3(side * 0.2, 0.12, 0.74), SKIN)
		torso = Vector3(0.0, 1.28, -0.06)
		head = Vector3(0.0, 2.12, -0.06)
	else:
		_legs(st)
	# De la cintura para arriba: gira para mirar al surfista.
	_upper = true
	# Pecho (remera de cada uno) y cabeza de huevo.
	_ellipsoid(st, Vector3(0.37, 0.44, 0.27), torso, OWN)
	_head(st, head, variant)
	_lei(st, torso)
	_cheer_hands(st, head)
	_upper = false
	_last_meta = {"head": head * _k, "turn": 1.0 if sitting else 1.9, "all": not sitting,
		"pivot": Vector2(0.0, torso.z * _k) if sitting else Vector2.ZERO}
	_k = SIZE
	return _commit(st)


## Piernas, pies y short de alguien parado.
static func _legs(st: SurfaceTool) -> void:
	for side in [-1.0, 1.0]:
		_ellipsoid(st, Vector3(0.14, 0.09, 0.21), Vector3(side * 0.24, 0.09, 0.07), SKIN)
		_ellipsoid(st, Vector3(0.15, 0.3, 0.15), Vector3(side * 0.24, 0.42, 0.0), SKIN)
	_ellipsoid(st, Vector3(0.36, 0.3, 0.3), Vector3(0.0, 0.82, 0.0), ACCENT)


## Cabeza de huevo con ojos de punto (sin boca) y el pelo o lo que lleva
## puesto (ver _person). `basis`: giro de la cabeza alrededor de su centro.
## `shades`: algunos con anteojos de sol.
static func _head(st: SurfaceTool, head: Vector3, variant: int, basis: Basis = Basis(), shades: bool = true) -> void:
	var at := func(offset: Vector3) -> Vector3: return head + basis * offset
	_prim_ellipsoid(st, Vector3(0.5, 0.6, 0.47), head, SKIN, Color.WHITE, basis, 2)
	for side in [-1.0, 1.0]:
		_prim_ellipsoid(st, Vector3(0.05, 0.05, 0.02), at.call(Vector3(side * 0.15, 0.06, 0.45)), FIXED, EYES, basis, 0)
	if shades:
		_opt = OPT_SHADES
		for side in [-1.0, 1.0]:
			_prim_ellipsoid(st, Vector3(0.14, 0.09, 0.035), at.call(Vector3(side * 0.16, 0.07, 0.455)), FIXED, EYES,
				basis, 1)
		_prim_ellipsoid(st, Vector3(0.06, 0.025, 0.03), at.call(Vector3(0.0, 0.1, 0.47)), FIXED, EYES, basis, 0)
		_opt = 0
	match variant:
		2:
			# Gorra con visera.
			_prim_ellipsoid(st, Vector3(0.51, 0.34, 0.49), at.call(Vector3(0.0, 0.27, -0.01)), ACCENT, Color.WHITE, basis)
			_prim_ellipsoid(st, Vector3(0.28, 0.035, 0.24), at.call(Vector3(0.0, 0.31, 0.45)), ACCENT, Color.WHITE, basis)
		3:
			# Sombrero de paja con cinta.
			_cylinder(st, 0.72, 0.72, 0.04, at.call(Vector3(0.0, 0.34, 0.0)), FIXED, STRAW)
			_cylinder(st, 0.34, 0.42, 0.28, at.call(Vector3(0.0, 0.48, 0.0)), FIXED, STRAW)
			_cylinder(st, 0.425, 0.43, 0.08, at.call(Vector3(0.0, 0.4, 0.0)), ACCENT, Color.WHITE)
		5:
			# Afro: una nube de pelo redonda.
			_prim_ellipsoid(st, Vector3(0.7, 0.62, 0.64), at.call(Vector3(0.0, 0.3, -0.1)), HAIR, Color.WHITE, basis, 2)
		_:
			# Pelo corto (los pelados no lo tienen), largo o con rodete o colita.
			if variant == 0:
				_opt = OPT_HAIR
			_prim_ellipsoid(st, Vector3(0.53, 0.4, 0.5), at.call(Vector3(0.0, 0.22, -0.06)), HAIR, Color.WHITE, basis, 2)
			_opt = 0
			if variant == 1:
				# Pelo largo: cae por atrás hasta los hombros.
				_prim_ellipsoid(st, Vector3(0.5, 0.55, 0.26), at.call(Vector3(0.0, -0.15, -0.28)), HAIR, Color.WHITE, basis, 1)
			elif variant == 4:
				# Rodete arriba, o colita atrás.
				_opt = OPT_BUN
				_prim_ellipsoid(st, Vector3(0.2, 0.18, 0.2), at.call(Vector3(0.0, 0.62, -0.12)), HAIR, Color.WHITE, basis)
				_opt = OPT_TAIL
				_prim_ellipsoid(st, Vector3(0.13, 0.3, 0.13), at.call(Vector3(0.0, 0.05, -0.62)), HAIR, Color.WHITE,
					basis * Basis(Vector3.RIGHT, 0.5))
				_prim_ellipsoid(st, Vector3(0.09, 0.07, 0.09), at.call(Vector3(0.0, 0.28, -0.52)), ACCENT, Color.WHITE, basis, 0)
				_opt = 0


## Collar de flores (solo algunos lo llevan): alrededor del cuello, más bajo
## adelante.
static func _lei(st: SurfaceTool, torso: Vector3) -> void:
	_opt = OPT_LEI
	var n := 12
	for i in n:
		var a := TAU * i / n
		var front := maxf(cos(a), 0.0)
		var p := torso + Vector3(sin(a) * 0.4, 0.36 - 0.16 * front, cos(a) * 0.33)
		_ellipsoid(st, Vector3(0.085, 0.085, 0.085), p, FLOWER, Color.WHITE, 0, 0)
	_opt = 0


## Manos sueltas, en alto para alentar (se mueven en el shader).
static func _cheer_hands(st: SurfaceTool, head: Vector3) -> void:
	for side in [-1.0, 1.0]:
		var hand := 1 if side < 0.0 else 2
		_ellipsoid(st, Vector3(0.15, 0.15, 0.17), head + Vector3(side * 0.78, 0.42, 0.12), SKIN, Color.WHITE, hand)


## Alguien parado con una cámara de fotos delante de la cara (las manos la
## sostienen) y el flash, que se ve solo cuando saca una foto (ver el shader).
static func _photographer(variant: int) -> ArrayMesh:
	var st := _begin()
	_k = PERSON_SCALE * SIZE
	_legs(st)
	_upper = true
	var torso := Vector3(0.0, 1.24, 0.0)
	var head := Vector3(0.0, 2.08, 0.02)
	_ellipsoid(st, Vector3(0.37, 0.44, 0.27), torso, OWN)
	_head(st, head, variant, Basis(), false)
	_lei(st, torso)
	# Cámara: cuerpo, objetivo y el flash arriba.
	var cam := head + Vector3(0.0, -0.06, 0.64)
	_box(st, Vector3(0.5, 0.32, 0.22), cam, FIXED, Basis(), 0, Vector3.ZERO, 1.0, DARK)
	_box(st, Vector3(0.14, 0.12, 0.2), cam + Vector3(-0.16, 0.2, 0.0), FIXED, Basis(), 0, Vector3.ZERO, 1.0, DARK)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.12
	lens.bottom_radius = 0.13
	lens.height = 0.22
	lens.radial_segments = 8
	lens.rings = 1
	_prim(st, lens, cam + Vector3(0.05, 0.0, 0.2), FIXED, Basis(Vector3.RIGHT, PI * 0.5), Vector3.ONE, 0, Vector3.ZERO,
		1.0, EYES)
	var unit := cam + Vector3(0.14, 0.25, 0.02)
	_box(st, Vector3(0.18, 0.12, 0.12), unit, FIXED, Basis(), 0, Vector3.ZERO, 1.0, POLE)
	# Las manos, a los costados de la cámara (quietas).
	for side in [-1.0, 1.0]:
		_ellipsoid(st, Vector3(0.15, 0.15, 0.17), cam + Vector3(side * 0.33, -0.08, -0.04), SKIN)
	# El flash: una estrella blanca que brilla (ver el shader).
	_opt = OPT_FLASH
	var burst := unit + Vector3(0.0, 0.02, 0.2)
	_ellipsoid(st, Vector3(0.17, 0.17, 0.12), burst, WHITE)
	for k in 4:
		_prim_ellipsoid(st, Vector3(0.62, 0.05, 0.05), burst, WHITE, Color.WHITE, Basis(Vector3.BACK, PI * 0.25 * k), 0)
	_opt = 0
	_upper = false
	_last_meta = {"head": head * _k, "turn": 1.9, "all": true, "pivot": Vector2.ZERO}
	_k = SIZE
	return _commit(st)


## Elipsoide girado (`basis`), para las partes de las poses.
static func _prim_ellipsoid(st: SurfaceTool, radii: Vector3, pos: Vector3, part: float, color: Color, basis: Basis,
		detail: int = 1) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = [4, 7, 10][detail]
	m.rings = [2, 3, 5][detail]
	_prim(st, m, pos, part, basis, radii, 0, Vector3.ZERO, 0.0, color)


## Alguien sentado en la toalla con las rodillas arriba, alentando con las
## manos en alto (de noche, en vez de tomar sol).
static func _ground_sitter(variant: int) -> ArrayMesh:
	var st := _begin()
	_k = PERSON_SCALE * SIZE
	var g := TOWEL_TOP / _k
	for side in [-1.0, 1.0]:
		var hip := Vector3(side * 0.2, 0.28 + g, 0.05)
		var knee := Vector3(side * 0.21, 0.62, 0.5)
		var foot := Vector3(side * 0.22, 0.1 + g, 0.78)
		_limb(st, hip, knee, 0.15, ACCENT)
		_limb(st, knee, foot, 0.13, SKIN)
		_ellipsoid(st, Vector3(0.13, 0.08, 0.2), foot + Vector3(0.0, -0.02, 0.08), SKIN)
	_ellipsoid(st, Vector3(0.36, 0.24, 0.32), Vector3(0.0, 0.24 + g, 0.0), ACCENT)
	_upper = true
	var torso := Vector3(0.0, 0.72, -0.08)
	_ellipsoid(st, Vector3(0.37, 0.44, 0.27), torso, OWN)
	var head := Vector3(0.0, 1.56, -0.06)
	_head(st, head, variant)
	_lei(st, torso)
	_cheer_hands(st, head)
	_upper = false
	_last_meta = {"head": head * _k, "turn": 0.9, "all": false, "pivot": Vector2(0.0, torso.z * _k)}
	_k = SIZE
	return _commit(st)


## Un hueso redondeado de `a` a `b` (muslo, pierna), de radio `r`.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r: float, part: float) -> void:
	var len := a.distance_to(b)
	_prim_ellipsoid(st, Vector3(r, len * 0.5 + r * 0.6, r), (a + b) * 0.5, part, Color.WHITE, _along(b - a))


## Un giro cuyo eje Y apunta hacia `dir`.
static func _along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD).normalized() if absf(y.dot(Vector3.FORWARD)) < 0.95 else y.cross(Vector3.RIGHT).normalized()
	var z := x.cross(y)
	return Basis(x, y, z)


## Altura de arriba de la toalla (m): ahí se apoya la gente tirada.
const TOWEL_TOP := 0.03


## Alguien tirado en una toalla tomando sol (no alienta: está tranquilo). Se
## arma ya acostado, con el cuerpo apoyado en la toalla (la espalda o la
## panza, la cola y las piernas tocan la toalla) y centrado en ella.
## 0: boca arriba, con las manos detrás de la cabeza y una rodilla arriba
## (algunos con anteojos de sol). 1: boca abajo, apoyado en los codos con la
## cara en las manos y los pies para arriba.
static func _lying(variant: int) -> ArrayMesh:
	var st := _begin()
	_k = PERSON_SCALE * SIZE
	var g := TOWEL_TOP / _k
	var head: Vector3
	if variant == 0:
		# La cabeza hacia atrás (-z), los pies hacia la pista.
		_pose = Transform3D(Basis(), Vector3(0.0, 0.0, 0.55 * _k))
		_ellipsoid(st, Vector3(0.36, 0.28, 0.32), Vector3(0.0, 0.28 + g, 0.0), ACCENT)
		_prim_ellipsoid(st, Vector3(0.37, 0.26, 0.45), Vector3(0.0, 0.27 + g, -0.5), OWN, Color.WHITE,
			Basis(Vector3.RIGHT, 0.06))
		head = Vector3(0.0, 0.58 + g, -1.3)
		# Cara para arriba, el mentón un poco hacia el pecho.
		var face_up := Basis(Vector3.RIGHT, -PI * 0.5 + 0.3)
		_head(st, head, 0, face_up)
		# Manos detrás de la cabeza (asoman a los costados) y los codos abiertos.
		for side in [-1.0, 1.0]:
			_ellipsoid(st, Vector3(0.15, 0.15, 0.17), Vector3(side * 0.36, 0.17 + g, -1.5), SKIN)
			_ellipsoid(st, Vector3(0.12, 0.12, 0.12), Vector3(side * 0.7, 0.12 + g, -1.22), SKIN)
		# Una pierna estirada (los dedos para arriba) y la otra con la rodilla arriba.
		_limb(st, Vector3(-0.2, 0.15 + g, 0.1), Vector3(-0.22, 0.14 + g, 0.62), 0.15, SKIN)
		_ellipsoid(st, Vector3(0.13, 0.2, 0.09), Vector3(-0.22, 0.2 + g, 0.72), SKIN)
		var knee := Vector3(0.22, 0.6 + g, 0.42)
		var foot := Vector3(0.22, 0.1 + g, 0.66)
		_limb(st, Vector3(0.2, 0.15 + g, 0.1), knee, 0.15, SKIN)
		_limb(st, knee, foot, 0.14, SKIN)
		_ellipsoid(st, Vector3(0.13, 0.08, 0.2), Vector3(0.22, 0.08 + g, 0.74), SKIN)
	else:
		# La cabeza hacia la pista (+z), los pies para atrás y para arriba.
		_pose = Transform3D(Basis(), Vector3(0.0, 0.0, -0.34 * _k))
		_ellipsoid(st, Vector3(0.36, 0.28, 0.32), Vector3(0.0, 0.28 + g, 0.0), ACCENT)
		# El pecho apenas levantado, apoyado en los codos.
		_prim_ellipsoid(st, Vector3(0.37, 0.26, 0.45), Vector3(0.0, 0.29 + g, 0.52), OWN, Color.WHITE,
			Basis(Vector3.RIGHT, -0.18))
		for side in [-1.0, 1.0]:
			_ellipsoid(st, Vector3(0.12, 0.1, 0.12), Vector3(side * 0.42, 0.1 + g, 0.9), SKIN)
		# La cara mira para adelante (no al piso), bajita, con el mentón en las
		# manos.
		head = Vector3(0.0, 0.74 + g, 1.34)
		_head(st, head, 1, Basis(Vector3.RIGHT, -0.1), false)
		for side in [-1.0, 1.0]:
			_ellipsoid(st, Vector3(0.15, 0.13, 0.17), Vector3(side * 0.2, 0.17 + g, 1.56), SKIN)
		# Muslos en la toalla, rodillas dobladas, los pies para arriba (uno más
		# que el otro).
		for side in [-1.0, 1.0]:
			var knee := Vector3(side * 0.21, 0.15 + g, -0.62)
			var foot := knee + (Vector3(0.0, 0.56, 0.1) if side < 0.0 else Vector3(0.0, 0.42, -0.36))
			_limb(st, Vector3(side * 0.2, 0.15 + g, -0.1), knee, 0.15, SKIN)
			_limb(st, knee, foot, 0.14, SKIN)
			_ellipsoid(st, Vector3(0.13, 0.09, 0.2), foot + Vector3(0.0, 0.06, 0.0), SKIN)
	_last_meta = {"head": _pose * (head * _k), "turn": 0.0, "all": false, "pivot": Vector2.ZERO}
	_pose = Transform3D.IDENTITY
	_k = SIZE
	return _commit(st)


# ---------------------------------------------------------------- cosas

## Sombra: un cuadrado de 1 m (se agranda en cada instancia) con UV para el
## círculo suave del shader.
static func _shadow() -> ArrayMesh:
	var st := _begin()
	var corners := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
	for k in [0, 1, 2, 0, 2, 3]:
		var c: Vector2 = corners[k]
		st.set_uv(c + Vector2(0.5, 0.5))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(c.x, 0.04, c.y))
	return st.commit()


## Carpa de los puntos de fiesta: cuatro palos y un techo plano a rayas, con
## una cenefa colgando adelante.
static func _tent() -> ArrayMesh:
	var st := _begin()
	var w := 3.4
	var d := 2.6
	var h := 2.4
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_box(st, Vector3(0.07, h, 0.07), Vector3(x * w * 0.5, h * 0.5, z * d * 0.5), FIXED, Basis(), 0,
				Vector3.ZERO, 1.0, POLE)
	var stripes := 6
	for k in stripes:
		var part := OWN if k % 2 == 0 else WHITE
		var x := -w * 0.5 + (k + 0.5) * w / stripes
		_box(st, Vector3(w / stripes, 0.06, d + 0.2), Vector3(x, h + 0.03, 0.0), part)
		_box(st, Vector3(w / stripes, 0.32, 0.03), Vector3(x, h - 0.13, d * 0.5 + 0.1), part)
	return _commit(st)


## Tribuna de la largada: una palapa de madera y bambú sobre pilotes en el
## agua. Gradas que suben hacia atrás, baranda adelante y a los costados,
## columnas que van del agua hasta las vigas del techo (adelante y atrás),
## pilotes debajo del piso unidos con largueros y cruces, y un techo de paja a
## un agua (cae hacia la pista) sobre cabios, con flecos en el borde y
## banderines colgando de la viga de adelante. Todo apoya en algo: nada flota
## ni se pasa del techo. Se arma en metros (sin escala).
static func _grandstand(length: float = STAND_LENGTH) -> ArrayMesh:
	var st := _begin()
	_k = 1.0
	var half := length * 0.5
	var front := stand_front()
	var deck := STAND_FLOOR - 0.25
	var cols := stand_columns(length)
	# Con otro largo, lo que se repite (pilotes, cabios) mantiene su separación.
	var scale_n := length / STAND_LENGTH
	var col_z := [front - 0.12, -front + 0.12]
	# Columnas: del agua hasta abajo de las vigas del techo, con amarras.
	for x in cols:
		for z in col_z:
			var top := stand_roof_y(z) - STAND_BEAM
			_pole(st, Vector3(x, STAND_BOTTOM, z), Vector3(x, top + 0.02, z), 0.14, FIXED, BAMBOO)
			for y in [deck - 0.05, STAND_FLOOR + 0.95, top - 0.12]:
				_cylinder(st, 0.165, 0.165, 0.09, Vector3(x, y, z), FIXED, WOOD_DARK)
	# Pilotes debajo de las gradas (donde no hay columna) y lo que los une.
	var piles: Array[float] = []
	var pile_gaps := maxi(roundi(6.0 * scale_n), 1)
	for k in pile_gaps + 1:
		piles.append(lerpf(-half + 0.2, half - 0.2, float(k) / pile_gaps))
	for x in piles:
		for z in [front - 0.12, 0.0, -front + 0.12]:
			var column := false
			for c in cols:
				column = column or (absf(c - x) < 0.3 and absf(z) > 0.1)
			if not column:
				_pole(st, Vector3(x, STAND_BOTTOM, z), Vector3(x, deck, z), 0.11, FIXED, BAMBOO)
		# Travesaño de adelante hacia atrás, debajo del piso.
		_plank(st, Vector3(x, deck - 0.1, front), Vector3(x, deck - 0.1, -front), 0.16, 0.16, WOOD_DARK)
	for z in [front - 0.12, -front + 0.12]:
		# Larguero a lo largo y cruces entre pilotes.
		_plank(st, Vector3(-half, 0.3, z), Vector3(half, 0.3, z), 0.14, 0.14, WOOD_DARK)
		for k in piles.size() - 1:
			var a: float = piles[k]
			var b: float = piles[k + 1]
			_pole(st, Vector3(a, -0.4, z), Vector3(b, deck - 0.1, z), 0.06, FIXED, BAMBOO)
			_pole(st, Vector3(b, -0.4, z), Vector3(a, deck - 0.1, z), 0.06, FIXED, BAMBOO)
	# Gradas: cajas de madera con el borde de bambú y una tabla más oscura.
	for tier in STAND_TIERS:
		var top := STAND_FLOOR + tier * STAND_STEP.x
		var z := front - (tier + 0.5) * STAND_STEP.y
		_box(st, Vector3(length, top - deck, STAND_STEP.y), Vector3(0.0, (top + deck) * 0.5, z), FIXED, Basis(), 0,
			Vector3.ZERO, 1.0, WOOD)
		_box(st, Vector3(length + 0.02, 0.12, 0.14), Vector3(0.0, top - 0.02, z + STAND_STEP.y * 0.5), FIXED, Basis(),
			0, Vector3.ZERO, 1.0, BAMBOO)
		if top - deck > 0.6:
			_box(st, Vector3(length + 0.02, 0.1, 0.04), Vector3(0.0, (top + deck) * 0.5, z + STAND_STEP.y * 0.5),
				FIXED, Basis(), 0, Vector3.ZERO, 1.0, WOOD_DARK)
	# Baranda de adelante: pasamanos, una baranda del medio y barrotes.
	var rail_z := front + 0.04
	for y in [STAND_FLOOR + 0.95, STAND_FLOOR + 0.5]:
		_pole(st, Vector3(-half, y, rail_z), Vector3(half, y, rail_z), 0.055, FIXED, BAMBOO)
	var post := -half
	while post <= half + 0.01:
		_pole(st, Vector3(post, STAND_FLOOR - 0.02, rail_z), Vector3(post, STAND_FLOOR + 1.0, rail_z), 0.04, FIXED,
			BAMBOO)
		post += 1.1
	# Barandas de los costados, una por grada (siguen la escalera).
	for side in [-1.0, 1.0]:
		var sx: float = side * (half - 0.04)
		for tier in STAND_TIERS:
			var top := STAND_FLOOR + tier * STAND_STEP.x
			var z0 := front - tier * STAND_STEP.y
			var z1 := z0 - STAND_STEP.y
			_pole(st, Vector3(sx, top + 0.95, z0), Vector3(sx, top + 0.95, z1), 0.05, FIXED, BAMBOO)
			_pole(st, Vector3(sx, top - 0.02, z1 + 0.06), Vector3(sx, top + 1.0, z1 + 0.06), 0.045, FIXED, BAMBOO)
			_pole(st, Vector3(sx, top - 0.02, z0 - 0.06), Vector3(sx, top + 1.0, z0 - 0.06), 0.045, FIXED, BAMBOO)
	# Vigas del techo (sobre las columnas, de punta a punta) y cabios (de
	# atrás hacia adelante, apoyados en las vigas).
	for z in col_z:
		var y := stand_roof_y(z) - STAND_BEAM * 0.5
		_plank(st, Vector3(-half - 0.3, y, z), Vector3(half + 0.3, y, z), STAND_BEAM, STAND_BEAM, WOOD_DARK)
	var z_back := -front - STAND_EAVE_BACK
	var z_front := front + STAND_EAVE_FRONT
	var rafters := maxi(roundi(12.0 * scale_n), 2)
	for k in rafters + 1:
		var rx := lerpf(-half - 0.2, half + 0.2, float(k) / rafters)
		var r0 := Vector3(rx, stand_roof_y(z_back) + STAND_RAFTER * 0.5, z_back)
		var r1 := Vector3(rx, stand_roof_y(z_front) + STAND_RAFTER * 0.5, z_front)
		_plank(st, r0, r1, 0.12, STAND_RAFTER, BAMBOO)
	# Paja: hileras que se pisan de abajo hacia arriba (cada una un poco más
	# empinada que el techo, así se ve el escalón), y flecos en el borde.
	var slope := atan((STAND_ROOF_BACK - STAND_ROOF_FRONT) / (2.0 * front))
	var rows := 6
	var span := z_front - z_back
	for r in rows:
		var za := z_front - span * r / rows
		var zb := za - span / rows * 1.35
		var zc := (za + zb) * 0.5
		var yc := stand_roof_y(zc) + STAND_RAFTER + STAND_THATCH * 0.5 + 0.03 * r
		var row_len := (za - zb) / cos(slope)
		var color := STRAW if r % 2 == 0 else STRAW_DARK
		_box(st, Vector3(length + 2.0 * STAND_EAVE_SIDE, STAND_THATCH, row_len), Vector3(0.0, yc, zc), FIXED,
			Basis(Vector3.RIGHT, slope + 0.06), 0, Vector3.ZERO, 1.0, color)
	var eave := Vector3(0.0, stand_roof_y(z_front) + STAND_RAFTER - 0.02, z_front + 0.02)
	var fx := -half - STAND_EAVE_SIDE
	var tooth := 0
	while fx < half + STAND_EAVE_SIDE - 0.1:
		var drop := 0.4 + 0.18 * absf(sin(tooth * 12.9898))
		_tooth(st, Vector3(fx, eave.y, eave.z), Vector3(fx + 0.34, eave.y, eave.z), drop, STRAW_DARK)
		fx += 0.3
		tooth += 1
	for side in [-1.0, 1.0]:
		var sx: float = side * (half + STAND_EAVE_SIDE)
		var fz := z_back
		while fz < z_front - 0.1:
			var drop := 0.3 + 0.15 * absf(sin(tooth * 12.9898))
			var a := Vector3(sx, stand_roof_y(fz) + STAND_RAFTER - 0.02, fz)
			var b := Vector3(sx, stand_roof_y(fz + 0.34) + STAND_RAFTER - 0.02, fz + 0.34)
			_tooth(st, a, b, drop, STRAW_DARK)
			fz += 0.3
			tooth += 1
	# Cumbrera: un tronco de bambú a lo largo del borde de arriba.
	var ridge_y := stand_roof_top(z_back + 0.3) + 0.02
	_pole(st, Vector3(-half - STAND_EAVE_SIDE, ridge_y, z_back + 0.3), Vector3(half + STAND_EAVE_SIDE, ridge_y,
		z_back + 0.3), 0.12, FIXED, BAMBOO)
	# Banderines de colores colgando de la viga de adelante.
	var bz: float = col_z[0] + STAND_BEAM * 0.5 + 0.02
	var by := stand_roof_y(col_z[0]) - STAND_BEAM
	var bx := -half + 0.2
	var flag := 0
	while bx < half - 0.4:
		var part: float = [OWN, WHITE, ACCENT][flag % 3]
		var a := Vector3(bx, by, bz)
		var b := Vector3(bx + 0.5, by, bz)
		var tip := Vector3(bx + 0.25, by - 0.55, bz)
		var n := Vector3.BACK
		for v in [a, b, tip]:
			_vertex(st, v, n, part, Color.WHITE)
		bx += 0.62
		flag += 1
	_k = SIZE
	return _commit(st)


## Un diente del fleco de paja: un triángulo que cuelga de `a`-`b`.
static func _tooth(st: SurfaceTool, a: Vector3, b: Vector3, drop: float, color: Color) -> void:
	var tip := (a + b) * 0.5 + Vector3(0.0, -drop, 0.06)
	var n := (b - a).cross(tip - a).normalized()
	for v in [a, b, tip]:
		_vertex(st, v * _k, n, FIXED, color)


## Bote de remos de madera, anclado, con gente arriba: todo de madera (casco
## de tablas de dos tonos, la de arriba más clara), piso, tres bancos, dos
## remos apoyados en las chumaceras con la pala en el agua y unos cocos. Se
## arma en metros (sin escala).
## +Z es la proa; la línea del agua es y = 0.
static func _boat() -> ArrayMesh:
	var st := _begin()
	_k = 1.0
	var stations := 18
	var across := 16
	for i in stations - 1:
		var t0 := lerpf(-1.0, 1.0, float(i) / (stations - 1))
		var t1 := lerpf(-1.0, 1.0, float(i + 1) / (stations - 1))
		for j in across:
			var u0 := lerpf(-1.0, 1.0, float(j) / across)
			var u1 := lerpf(-1.0, 1.0, float(j + 1) / across)
			# Por fuera: tablas de dos maderas, y la de arriba más clara.
			var band := mini(j, across - 1 - j)
			var color := WOOD if band % 2 == 0 else WOOD_DARK
			if band == 0:
				color = WOOD_LIGHT
			_hull_quad(st, _hull_point(t0, u0, false), _hull_point(t1, u0, false), _hull_point(t1, u1, false),
				_hull_point(t0, u1, false), 1.0, t0, FIXED, color)
			# Por dentro: madera clara.
			_hull_quad(st, _hull_point(t0, u0, true), _hull_point(t1, u0, true), _hull_point(t1, u1, true),
				_hull_point(t0, u1, true), -1.0, t0, FIXED, WOOD_LIGHT)
		# Borda: de la tabla de afuera a la de adentro, arriba.
		for u in [-1.0, 1.0]:
			var a := _hull_point(t0, u, false)
			var b := _hull_point(t1, u, false)
			var c := _hull_point(t1, u, true)
			var d := _hull_point(t0, u, true)
			for v in [a, b, c, a, c, d]:
				_vertex(st, v, Vector3.UP, FIXED, WOOD_DARK)
		# Piso: tablas de lado a lado a la altura de BOAT_DECK.
		var tm := (t0 + t1) * 0.5
		var w := _hull_inner_half(tm, BOAT_DECK)
		if w > 0.05:
			var seg := (t1 - t0) * BOAT_LENGTH * 0.5
			_box(st, Vector3(w * 2.0, 0.05, seg + 0.02), Vector3(0.0, BOAT_DECK - 0.025, tm * BOAT_LENGTH * 0.5),
				FIXED, Basis(), 0, Vector3.ZERO, 1.0, WOOD if i % 2 == 0 else WOOD_LIGHT)
	# Popa: la tabla de atrás, cerrando el casco.
	var center := Vector3(0.0, (_hull_top(-1.0) + _hull_keel(-1.0)) * 0.5, -BOAT_LENGTH * 0.5)
	for j in across:
		var a := _hull_point(-1.0, lerpf(-1.0, 1.0, float(j) / across), false)
		var b := _hull_point(-1.0, lerpf(-1.0, 1.0, float(j + 1) / across), false)
		for v in [center, a, b]:
			_vertex(st, v, Vector3.FORWARD, FIXED, WOOD_DARK)
	# Roda: el palo de la proa.
	_plank(st, Vector3(0.0, _hull_keel(1.0) - 0.02, BOAT_LENGTH * 0.5), Vector3(0.0, _hull_top(1.0) + 0.14,
		BOAT_LENGTH * 0.5 + 0.06), 0.1, 0.12, WOOD_DARK)
	# Bancos (de borda a borda).
	for z in BOAT_SEATS:
		var t: float = z / (BOAT_LENGTH * 0.5)
		var w := _hull_inner_half(t, BOAT_SEAT_Y)
		_box(st, Vector3(w * 2.0, 0.06, 0.32), Vector3(0.0, BOAT_SEAT_Y - 0.03, z), FIXED, Basis(), 0, Vector3.ZERO,
			1.0, WOOD_LIGHT)
	# Remos: apoyados en las chumaceras del banco de atrás, la pala en el agua.
	var z_lock: float = BOAT_SEATS[2]
	var t_lock := z_lock / (BOAT_LENGTH * 0.5)
	for side in [-1.0, 1.0]:
		var lock := Vector3(side * _hull_hb(t_lock), _hull_top(t_lock) + 0.06, z_lock)
		_box(st, Vector3(0.1, 0.12, 0.12), lock + Vector3(0.0, -0.02, 0.0), FIXED, Basis(), 0, Vector3.ZERO, 1.0, DARK)
		var dir := Vector3(side * 0.78, -0.34, -0.52).normalized()
		var handle := lock - dir * 1.05
		var blade := lock + dir * 2.0
		_pole(st, handle, blade, 0.04, FIXED, WOOD_LIGHT)
		_prim(st, _box_mesh(Vector3(0.05, 0.8, 0.24)), blade + dir * 0.35, FIXED, _along(dir), Vector3.ONE, 0,
			Vector3.ZERO, 1.0, WOOD_LIGHT)
	# Unos cocos en el piso de adelante.
	for c in [Vector3(-0.16, 0.0, 2.55), Vector3(0.12, 0.0, 2.68), Vector3(0.0, 0.14, 2.6)]:
		_ellipsoid(st, Vector3(0.16, 0.14, 0.16), c + Vector3(0.0, BOAT_DECK + 0.13, 0.0), FIXED, WOOD_DARK, 0, 0)
	_k = SIZE
	return _commit(st)


## Media manga del casco en `t` (-1 popa, 1 proa): angosto y en punta
## adelante, con popa plana.
static func _hull_hb(t: float) -> float:
	if t >= 0.0:
		return BOAT_BEAM * 0.5 * pow(maxf(1.0 - pow(t, 2.2), 0.0), 0.6)
	return BOAT_BEAM * 0.5 * (0.38 + 0.62 * pow(maxf(1.0 - pow(-t, 2.6), 0.0), 0.5))


## La borda sube en las puntas (más en la proa).
static func _hull_top(t: float) -> float:
	return BOAT_GUNWALE + 0.22 * pow(absf(t), 2.5) + 0.18 * pow(maxf(t, 0.0), 3.0)


## La quilla sube en las puntas.
static func _hull_keel(t: float) -> float:
	return BOAT_KEEL + 0.32 * pow(absf(t), 3.0)


## Un punto del casco: `t` a lo largo (-1 popa, 1 proa), `u` de borda a borda
## (-1 babor, 0 quilla, 1 estribor). `inner`: la cara de adentro.
static func _hull_point(t: float, u: float, inner: bool) -> Vector3:
	var hb := _hull_hb(t)
	var keel := _hull_keel(t)
	if inner:
		hb = maxf(hb - 0.07, 0.0)
		keel += 0.08
	var phi := u * PI * 0.5
	var y := keel + (_hull_top(t) - keel) * pow(1.0 - cos(phi), 0.7)
	return Vector3(hb * sin(phi), y, t * BOAT_LENGTH * 0.5)


## Media manga de adentro del casco en `t` a la altura `y`.
static func _hull_inner_half(t: float, y: float) -> float:
	var steps := 40
	for k in steps + 1:
		var p := _hull_point(t, float(k) / steps, true)
		if p.y >= y:
			return p.x
	return _hull_point(t, 1.0, true).x


## Una cara del casco (dos triángulos, plana). `outward` 1: la normal hacia
## afuera del casco; -1: hacia adentro.
static func _hull_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: float, t: float,
		part: float, color: Color) -> void:
	var n := (b - a).cross(d - a)
	if n.length() < 1e-6:
		n = (c - b).cross(d - b)
	var mid := (a + b + c + d) * 0.25
	var hint := Vector3(mid.x, mid.y - _hull_top(t), 0.0) * outward
	if n.length() < 1e-6:
		n = hint
	n = n.normalized()
	if n.dot(hint) < 0.0:
		n = -n
	for v in [a, b, c, a, c, d]:
		_vertex(st, v * _k, n, part, color)


## Silla playera: caño de aluminio y lona a rayas (color propio y blanco).
static func _chair() -> ArrayMesh:
	var st := _begin()
	for side in [-1.0, 1.0]:
		_box(st, Vector3(0.03, 0.4, 0.03), Vector3(side * 0.25, 0.2, 0.22), FIXED, Basis(), 0, Vector3.ZERO, 1.0, FRAME)
		_box(st, Vector3(0.03, 0.7, 0.03), Vector3(side * 0.25, 0.42, -0.2), FIXED, Basis(Vector3.RIGHT, -0.35), 0,
			Vector3.ZERO, 1.0, FRAME)
	for k in 3:
		var part := OWN if k != 1 else WHITE
		var x := (k - 1) * 0.167
		_box(st, Vector3(0.167, 0.03, 0.42), Vector3(x, 0.37, 0.04), part)
		_box(st, Vector3(0.167, 0.55, 0.03), Vector3(x, 0.63, -0.2), part, Basis(Vector3.RIGHT, -0.35))
	return _commit(st)


## Reposera: larga, con el respaldo levantado.
static func _lounger() -> ArrayMesh:
	var st := _begin()
	for z in [0.75, -0.35]:
		for side in [-1.0, 1.0]:
			_box(st, Vector3(0.04, 0.28, 0.04), Vector3(side * 0.28, 0.14, z), FIXED, Basis(), 0, Vector3.ZERO, 1.0, FRAME)
	for k in 4:
		var part := OWN if k % 2 == 0 else WHITE
		var x := (k - 1.5) * 0.15
		_box(st, Vector3(0.15, 0.05, 1.25), Vector3(x, 0.3, 0.3), part)
		_box(st, Vector3(0.15, 0.05, 0.7), Vector3(x, 0.52, -0.55), part, Basis(Vector3.RIGHT, 0.65))
	return _commit(st)


## Sombrilla: palo blanco y gajos a rayas.
static func _umbrella() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0.05, 2.4, 0.05), Vector3(0.0, 1.2, 0.0), FIXED, Basis(), 0, Vector3.ZERO, 1.0, POLE)
	var apex := Vector3(0.0, 2.5, 0.0)
	var segs := 10
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var r0 := Vector3(cos(a0) * 1.3, 2.08, sin(a0) * 1.3)
		var r1 := Vector3(cos(a1) * 1.3, 2.08, sin(a1) * 1.3)
		var part := OWN if i % 2 == 0 else WHITE
		var n := (r1 - apex).cross(r0 - apex).normalized()
		for v in [apex, r0, r1]:
			_vertex(st, v * _k, n, part, Color.WHITE)
	return _commit(st)


## Toalla tirada en la arena: rayas del color propio y blancas, y un borde
## del segundo color.
static func _towel() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0.84, 0.015, 1.64), Vector3(0.0, 0.008, 0.0), ACCENT)
	for k in 5:
		var part := OWN if k % 2 == 0 else WHITE
		_box(st, Vector3(0.76, 0.02, 0.31), Vector3(0.0, 0.012, (k - 2) * 0.31), part)
	return _commit(st)


## Bandera en un palo (flamea en el shader).
static func _flag() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0.05, 3.3, 0.05), Vector3(0.0, 1.65, 0.0), FIXED, Basis(), 0, Vector3.ZERO, 1.0, POLE)
	var top := Vector3(0.0, 3.25, 0.0)
	var low := Vector3(0.0, 2.6, 0.0)
	var tip := Vector3(1.0, 2.92, 0.0)
	for v in [top, tip, low]:
		st.set_uv(Vector2(3.0, (v as Vector3).x))
		st.set_uv2(Vector2(OWN, 0.0))
		st.set_normal(Vector3.BACK)
		st.add_vertex(v * _k)
	return _commit(st)


# ---------------------------------------------------------------- piezas

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()


## move: qué se mueve (ver crowd_motion.gdshaderinc). Con `length` 0 se
## mueve entero (una mano); si no, más cuanto más lejos de `origin`. En UV.x
## va también si es de la cintura para arriba (_upper) y si es algo que no
## todos llevan (_opt).
static func _vertex(st: SurfaceTool, v: Vector3, n: Vector3, part: float, color: Color,
		move: int = 0, origin: Vector3 = Vector3.ZERO, length: float = 0.0) -> void:
	st.set_uv2(Vector2(part, float(maxi(fixed_palette.find(color), 0))))
	var amount := 0.0
	if move > 0:
		amount = 1.0 if length <= 0.0 else clampf(v.distance_to(origin) / length, 0.0, 1.0)
	st.set_uv(Vector2(float(move + (4 if _upper else 0) + 8 * _opt), amount))
	st.set_normal(n)
	st.add_vertex(v)


## Agrega una malla primitiva movida a `pos` (y girada con `basis`).
static func _prim(st: SurfaceTool, mesh: PrimitiveMesh, pos: Vector3, part: float, basis: Basis, scale: Vector3,
		move: int, origin: Vector3, length: float, color: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var xf := _pose * Transform3D(Basis.from_scale(Vector3.ONE * _k)) * Transform3D(basis * Basis.from_scale(scale), pos)
	for k in idx:
		_vertex(st, xf * verts[k], (_pose.basis * basis * normals[k] / scale).normalized(), part, color, move,
			origin, length)


static func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _box(st: SurfaceTool, size: Vector3, pos: Vector3, part: float, basis: Basis = Basis(),
		move: int = 0, origin: Vector3 = Vector3.ZERO, length: float = 1.0, color: Color = Color.WHITE) -> void:
	_prim(st, _box_mesh(size), pos, part, basis, Vector3.ONE, move, origin, length, color)


## Una tabla o viga de `a` a `b`: `w` de ancho (en horizontal) y `h` de alto.
static func _plank(st: SurfaceTool, a: Vector3, b: Vector3, w: float, h: float, color: Color) -> void:
	var dir := b - a
	var len := dir.length()
	var y := dir / len
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	_prim(st, _box_mesh(Vector3(w, len, h)), (a + b) * 0.5, FIXED, Basis(x, y, z), Vector3.ONE, 0, Vector3.ZERO, 1.0,
		color)


## Un palo redondo (bambú, pilote) de `a` a `b`, de radio `r`.
static func _pole(st: SurfaceTool, a: Vector3, b: Vector3, r: float, part: float, color: Color) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = a.distance_to(b)
	m.radial_segments = 7
	m.rings = 1
	m.cap_top = true
	m.cap_bottom = true
	_prim(st, m, (a + b) * 0.5, part, _along(b - a), Vector3.ONE, 0, Vector3.ZERO, 1.0, color)


## Elipsoide de radios `radii` (cabeza, pecho, manos...).
## `detail` 0: lo mínimo (ojos, boca), 1: lo normal (pocas caras: se ven
## chicos y son muchos), 2: más redondo (la cabeza, que es lo que más se ve).
static func _ellipsoid(st: SurfaceTool, radii: Vector3, pos: Vector3, part: float, color: Color = Color.WHITE,
		move: int = 0, detail: int = 1) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = [4, 7, 10][detail]
	m.rings = [2, 3, 5][detail]
	_prim(st, m, pos, part, Basis(), radii, move, Vector3.ZERO, 0.0, color)


static func _cylinder(st: SurfaceTool, top: float, bottom: float, height: float, pos: Vector3, part: float,
		color: Color) -> void:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 10
	m.rings = 1
	_prim(st, m, pos, part, Basis(), Vector3.ONE, 0, Vector3.ZERO, 1.0, color)
