extends "res://tests/test_base.gd"
## Personajes: piezas, accesorios, contorno parejo y piezas guardadas.

const AvatarDump := preload("res://tests/avatar_dump.gd")

## Rayos desde el eje del torso (camisa y medalla): en cuántas direcciones y
## en qué franjas de altura se guardan los triángulos.
const RAY_SECTORS := 48
const RAY_BAND := 0.05


func run() -> void:
	_test_avatar()
	_test_outline_width()
	_test_customization()
	_test_hair_models()
	_test_geo_cache()
	_test_photo_keys()
	_test_legend_pieces()


func _test_avatar() -> void:
	print("Personaje:")
	var parts := AvatarCore.get_avatar(0.0)
	_check(parts.size() == 14, "el personaje tiene 14 piezas, con las piernas del short (%d)" % parts.size())
	_check(AvatarCore.stage_name(0.0) == "Musculoso", "t=0 es Musculoso")
	_check(AvatarCore.stage_name(1.0) == "Cervecero", "t=1 es Cervecero")
	_check(AvatarCore.stage_name(0.45) == "Delgado", "t=0.45 es Delgado")
	var fat := AvatarCore.get_avatar(1.0)
	var delt_hidden := false
	var belly_big := false
	for p in fat:
		var r: Vector3 = p.radii
		if p.id == "delt_L" and minf(r.x, minf(r.y, r.z)) < 0.05:
			delt_hidden = true
		if p.id == "belly" and r.z > 0.3:
			belly_big = true
	_check(delt_hidden, "Cervecero: los hombros desaparecen")
	_check(belly_big, "Cervecero: panza grande")
	var green := AvatarCore.get_avatar(0.5, CharacterData.SKIN_COLORS[5])
	_check(green[0].color == CharacterData.SKIN_COLORS[5], "se puede cambiar el color de piel")
	# Creador: estilos, guardado y opciones de chiste.
	var c := CharacterData.new()
	c.apply_preset(0)
	var back := CharacterData.from_dict(c.to_dict())
	_check(back.to_dict() == c.to_dict(), "el personaje se guarda y se carga igual")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var all_ok := true
	var far_cut := 0
	for i in 30:
		var r := CharacterData.random(rng)
		var av := Avatar.new()
		av.data = r
		root.add_child(av)
		if av.find_child("HeadFeatures", true, false) == null:
			all_ok = false
		far_cut += _far_cut(av)
		av.free()
	_check(all_ok, "30 personajes al azar se arman sin errores")
	_check(far_cut == 0, "de lejos se ven enteros: nada (ropa, pelo, cara) se deja de dibujar por distancia (%d mallas)" % far_cut)
	# Una sola barra de cuerpo: los hombros solo del lado musculoso (y
	# grandes); la cabeza siempre del mismo tamaño.
	var radii: Array[float] = []
	var face := Vector3.ZERO
	for w in [0.0, 0.5, 1.0]:
		var body := CharacterData.new()
		body.weight = w
		body.head_size = 1.0 if w > 0.7 else 0.0
		var av2 := Avatar.new()
		av2.data = body
		root.add_child(av2)
		radii.append(av2.head_radius())
		if w == 0.5:
			face = av2.face_position()
		av2.free()
	_check(SurferKit.muscle_for(0.0) >= SurferKit.SHOULDERS_FROM, "musculoso: con hombros")
	_check(
		SurferKit.muscle_for(0.5) < SurferKit.SHOULDERS_FROM and SurferKit.muscle_for(1.0) < SurferKit.SHOULDERS_FROM,
		"normal y panzón: sin hombros (nada de hombritos chicos)"
	)
	_check(is_equal_approx(radii[0], radii[2]), "la cabeza es siempre del mismo tamaño (%.2f / %.2f)" % [radii[0], radii[2]])
	_check(face.z > 0.3 and face.y > 1.9, "la cara está adelante de la cabeza (%s)" % face)


## El contorno mide siempre lo mismo, aunque la pieza esté estirada o agrandada.
func _test_outline_width() -> void:
	print("Contorno parejo:")
	var sphere := SphereMesh.new()
	var arr := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var worst := 0.0
	for scale in [Vector3.ONE, Vector3(2.2, 1.4, 2.7), Vector3(0.4, 0.4, 0.4)]:
		var to_char := Basis.from_scale(scale) * Basis(Vector3.UP, 0.7)
		var hull := [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
		SurferKit.append_hull(hull, verts, normals, indices, to_char, SurferKit.OUTLINE_WIDTH)
		for i in range(0, verts.size(), 7):
			var gap := (to_char * (hull[0] as PackedVector3Array)[i]).distance_to(to_char * verts[i])
			worst = maxf(worst, absf(gap - SurferKit.OUTLINE_WIDTH))
	_check(worst < 0.002, "el trazo tiene el mismo grosor en piezas chicas, grandes y estiradas (error %.4f)" % worst)
	# Un personaje gordo y cabezón: todo su contorno sale del mismo grosor.
	var d := CharacterData.new()
	d.weight = 1.0
	var a := Avatar.new()
	a.data = d
	root.add_child(a)
	var outlines := 0
	for mi in a.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for k in mesh.get_surface_count():
			var m := mesh.surface_get_material(k) as BaseMaterial3D
			if m and m.albedo_color.v < 0.15 and m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX].size() > 30:
				outlines += 1
	_check(outlines > 5, "el personaje tiene sus contornos (%d)" % outlines)
	a.queue_free()


## Rastas, collares, estampados, colores y exportar.
func _test_customization() -> void:
	print("Personalización:")
	# Rastas: ninguna pieza dentro de la cabeza, con cualquier forma de cabeza
	# y con el pelo sacudido al máximo (para atrás y de costado).
	var worst := 99.0
	for shape in CharacterData.HEAD_SHAPES.size():
		var d := CharacterData.new()
		d.hair_index = AvatarFeatures.DREADS
		d.head_index = shape
		var av := Avatar.new()
		av.data = d
		root.add_child(av)
		for group_name in ["HairFeatures"]:
			var g := av.find_child(group_name, true, false) as Node3D
			for mi in g.find_children("*", "MeshInstance3D", false, false):
				var mesh := (mi as MeshInstance3D).mesh
				var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var swings := [Vector3.ZERO, Vector3(0.5, 0, 0.07), Vector3(0.5, 0, -0.07), Vector3(-0.02, 0, 0.07), Vector3(-0.02, 0, -0.07)]
				for sw in swings:
					var rot := Basis.from_euler(sw)
					for v in verts:
						# Del grupo del pelo a la cabeza: gira en el pivote.
						var hv: Vector3 = v
						if group_name == "HairFeatures":
							hv = SurferKit.HAIR_PIVOT + rot * (v - SurferKit.HAIR_PIVOT)
						# Solo la parte de la cabeza (de la frente a la pera).
						if hv.y < -0.5 or hv.y > 0.5:
							continue
						var k := Vector3(hv.x / 0.48, hv.y / 0.5, hv.z / 0.44).length()
						worst = minf(worst, k)
		av.free()
	_check(worst > 0.98, "las rastas no atraviesan ninguna cabeza (lo más cerca: %.2f)" % worst)
	# Collares: dan toda la vuelta (también se ven por detrás).
	var all_around := true
	for neck in range(2, CharacterData.NECKLACES.size()):
		var d := CharacterData.new()
		d.neck_index = neck
		var av := Avatar.new()
		av.data = d
		root.add_child(av)
		var g := av.find_child("ChestFeatures", true, false) as Node3D
		var behind := 0
		for mi in g.find_children("*", "MeshInstance3D", false, false):
			for v in ((mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				if v.z < -0.2:
					behind += 1
		if behind < 20:
			all_around = false
		av.free()
	_check(all_around, "todos los collares rodean el cuello (se ven por detrás)")
	# Estampado del short: pintado (sin piezas con relieve).
	var flat := true
	for pattern in CharacterData.SHORTS_PATTERNS.size():
		var d := CharacterData.new()
		d.shorts_pattern_index = pattern
		var av := Avatar.new()
		av.data = d
		root.add_child(av)
		var hips := av.find_child("HipsFeatures", true, false)
		if hips and int(hips.get_meta("pieces", 0)) > 0:
			flat = false
		if av.find_child("Flower*", true, false) != null:
			flat = false
		av.free()
	_check(flat, "los estampados del short son planos (sin piezas encima)")
	# Colores: el gorro de lana cambia, el de paja no; sin estampado no hay color.
	var c := CharacterData.new()
	c.hat_index = 7
	_check(c.field_applies("hat_color"), "el gorro de lana cambia de color")
	c.hat_index = 1
	_check(not c.field_applies("hat_color"), "el sombrero de paja no cambia de color")
	c.shorts_pattern_index = 0
	_check(not c.field_applies("shorts_pattern_color"), "short liso: sin color de estampado")
	c.shorts_pattern_index = 4
	_check(c.field_applies("shorts_pattern_color2"), "hawaiano: con dos colores")
	_check(CharacterData.PRESET_NAMES[0] == "Surfista rubio", "el primer estilo armado es el surfista rubio")
	_check(CharacterData.PRESETS.size() == CharacterData.PRESET_NAMES.size(), "cada estilo armado tiene nombre")
	var rasta := CharacterData.new()
	rasta.apply_preset(CharacterData.PRESET_NAMES.find("Rasta"))
	_check(rasta.get_option("hair") == AvatarFeatures.DREADS and rasta.get_option("hat") == 9,
		"estilo Rasta: rastas y gorro rasta")
	var shaggy_style := CharacterData.new()
	shaggy_style.apply_preset(CharacterData.PRESET_NAMES.find("Despeinado"))
	_check(shaggy_style.option_name("hair") == "Despeinado" and shaggy_style.option_name("glasses") == "Envolventes"
		and shaggy_style.option_name("nose") == "Con protector solar", "estilo Despeinado: pelo, anteojos y protector")
	var red_style := CharacterData.new()
	red_style.apply_preset(CharacterData.PRESET_NAMES.find("Pelirroja"))
	_check(red_style.option_name("hair") == "Melena ondulada" and red_style.option_name("hat") == "Sombrero de paja"
		and red_style.option_name("head") == "Suave", "estilo Pelirroja: melena, sombrero de paja y cabeza suave")
	# Piezas para armar un abuelo.
	var old_man := CharacterData.from_dict({"head": 7, "hair": 18, "hat": 13, "extra": 11, "mouth": 14})
	_check(old_man.option_name("head") == "Cachetes" and old_man.option_name("hair") == "Científico"
		and old_man.option_name("hat") == "Bombín" and old_man.option_name("extra") == "Arrugas y bigotón"
		and old_man.option_name("mouth") == "Abuelo feliz", "piezas de abuelo: cachetes, científico, bombín, arrugas y boca")
	_check(old_man.field_applies("hat_color"), "el bombín se puede pintar de cualquier color")
	var old_av := Avatar.new()
	old_av.data = old_man
	root.add_child(old_av)
	_check(old_av.find_children("*", "MeshInstance3D", true, false).size() > 5, "el abuelo se arma entero")
	old_av.free()
	var grandpa := CharacterData.new()
	grandpa.apply_preset(CharacterData.PRESET_NAMES.find("Abuelo"))
	_check(grandpa.option_name("hair") == "Científico" and grandpa.option_name("hat") == "Bombín"
		and grandpa.option_name("glasses") == "Culo de botella"
		and grandpa.option_name("board_design") == "Remendada", "estilo Abuelo: científico, bombín, culo de botella y tabla remendada")
	var brunette := CharacterData.new()
	brunette.apply_preset(CharacterData.PRESET_NAMES.find("Morocha"))
	_check(brunette.option_name("hair") == "Raya al costado" and brunette.option_name("hair_color") == "Negro"
		and brunette.option_name("skin") == "Morena" and brunette.option_name("top") == "Bikini"
		and brunette.option_name("extra") == "Pecas", "estilo Morocha: raya al costado negra, piel morena, bikini y pecas")
	var brunette_av := Avatar.new()
	brunette_av.data = brunette
	root.add_child(brunette_av)
	_check(brunette_av.find_child("HairModel", true, false) != null, "la Morocha se arma con su pelo de Blender")
	brunette_av.free()
	# Gordito: cuerpo de huevo (una panza redonda que rebota), solo con panza.
	for w in [0.5, 1.0]:
		var chubby := Avatar.new()
		chubby.data = CharacterData.from_dict({"weight": w})
		root.add_child(chubby)
		var belly := chubby.find_child("BellyRig", true, false)
		_check((belly != null) == (w > 0.5), "cuerpo de huevo solo con panza (peso %.1f)" % w)
		chubby.free()
	_check(CharacterData.MOUTHS.has("Canchera") and CharacterData.MOUTHS.has("Sonrisa ancha")
		and CharacterData.MOUTHS.has("Pícara"), "sonrisas confiadas de una línea")
	# Piezas del despeinado (pelo, anteojos y cuellito). Un personaje guardado
	# con el cordón del short (que ya no está) se sigue leyendo.
	var shaggy := CharacterData.from_dict({"hair": 15, "glasses": 13, "neck": 9, "shorts_tie": 1})
	_check(shaggy.option_name("hair") == "Despeinado" and shaggy.option_name("glasses") == "Envolventes"
		and not CharacterData.FIELDS.has("shorts_tie"), "despeinado: pelo y anteojos (y ya no hay cordón)")
	var red := CharacterData.from_dict({"weight": 0.3, "build": 1, "hair": 17, "eyes": 11, "neck": 10,
		"hat": 1, "top": 1, "bottom": 1, "shorts": 8, "shorts_pattern": 2, "shorts_pattern_color": 10})
	_check(red.option_name("hair") == "Melena ondulada" and red.option_name("bottom") == "Bikini"
		and red.option_name("build") == "Flaca", "piezas nuevas: melena, bikini y silueta flaca")
	# Bikini abajo: no se arman las piernas del short.
	var av_red := Avatar.new()
	av_red.data = red
	root.add_child(av_red)
	var sleeve := av_red.find_child("SleeveL", true, false)
	_check(sleeve != null and sleeve.find_children("*", "MeshInstance3D", true, false).is_empty(),
		"bikini: sin piernas de short")
	av_red.free()
	var mar := CharacterData.from_dict({"weight": 0.4, "head": 1, "hair": 16, "eyes": 10, "mouth": 10,
		"extra": 9, "ears": 4, "top": 3, "top_color": 4, "top_color2": 2})
	_check(mar.option_name("hair") == "Colita alta" and mar.option_name("top") == "Lycra de surf"
		and mar.option_name("mouth") == "Sonrisa abierta" and mar.option_name("ears") == "Con aritos",
		"piezas nuevas: colita alta, lycra, sonrisa abierta y aritos")
	_check(mar.field_applies("top_color") and not CharacterData.new().field_applies("top_color"),
		"el color de la lycra solo aparece con la lycra puesta")
	# Con la lycra, el torso es de tela (otro material que la piel).
	var av := Avatar.new()
	av.data = mar
	root.add_child(av)
	var torso := av.find_child("Torso", true, false)
	var has_top := false
	for mi in torso.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var m := mesh.surface_get_material(si) as BaseMaterial3D
			if m and m.albedo_color.is_equal_approx(mar.accent("top_color")):
				has_top = true
	_check(has_top, "lycra: el torso se pinta del color de la lycra")
	av.free()
	var groups := {}
	for g in ["head", "hair", "chest", "hips"]:
		groups[g] = Node3D.new()
	var feats := AvatarFeatures.new()
	feats.build_head(groups.head, groups.hair, shaggy, shaggy.skin_color())
	feats.build_chest(groups.chest, shaggy, SurferKit.CHEST_RADII)
	feats.build_hips(groups.hips, shaggy, SurferKit.HIPS_RADII)
	_check(int(groups.hair.get_meta("pieces", 0)) >= 10, "despeinado: cáscara, mechones y flequillo")
	var plain := CharacterData.new()
	var plain_hips := Node3D.new()
	feats.build_hips(plain_hips, plain, SurferKit.HIPS_RADII)
	_check(int(groups.hips.get_meta("pieces", 0)) == 0 and int(plain_hips.get_meta("pieces", 0)) == 0,
		"el short no tiene cordón")
	for g in groups.values():
		(g as Node3D).free()
	plain_hips.free()
	# Exportar: el texto vuelve a dar el mismo personaje.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var r := CharacterData.random(rng)
	var parsed: Variant = JSON.parse_string(r.export_text())
	var back := CharacterData.from_dict(parsed)
	var same := true
	for f in CharacterData.FIELDS:
		if back.get_option(f) != r.get_option(f):
			same = false
	_check(same and absf(back.weight - r.weight) < 0.001, "exportar: el texto copiado arma el mismo personaje")


## Cuántas mallas debajo de `node` se dejan de dibujar según la distancia a la
## cámara (tiene que ser ninguna: de lejos los surfistas se ven completos).
func _far_cut(node: Node) -> int:
	var n := 0
	var g := node as GeometryInstance3D
	if g and (g.visibility_range_end > 0.0 or g.visibility_range_begin > 0.0):
		n += 1
	for child in node.get_children():
		n += _far_cut(child)
	return n


## Pelos de Blender (HairModels): en el creador, livianos, sin meterse en la
## cabeza ni en el cuerpo (con cualquier cuerpo) y debajo de los sombreros.
func _test_hair_models() -> void:
	print("Pelos de Blender:")
	var names := CharacterData.HAIR_STYLES
	_check(names.size() == HairModels.FIRST + HairModels.MODELS.size(),
		"los pelos de Blender están al final del creador (%d peinados)" % names.size())
	_check(names[HairModels.FIRST] == "Lacio con raya" and names[names.size() - 1] == "Melena de leyenda",
		"del Lacio con raya a la Melena de leyenda")
	var built := true
	var heaviest := 0
	var far_cut := 0
	for i in HairModels.MODELS.size():
		var av := _hair_avatar({"hair": HairModels.FIRST + i})
		var mi := av.find_child(HairModels.NODE_NAME, true, false) as MeshInstance3D
		if mi == null or mi.mesh.get_surface_count() != 2:
			built = false
		else:
			heaviest = maxi(heaviest, (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
		far_cut += _far_cut(av)
		av.free()
	_check(built, "los %d pelos de Blender se arman (pelo y contorno)" % HairModels.MODELS.size())
	_check(far_cut == 0, "los pelos de Blender se ven también de lejos (%d mallas con corte por distancia)" % far_cut)
	_check(heaviest <= 20000, "livianos para la web (el más pesado: %d triángulos)" % heaviest)
	# Cabeza: ningún pelo adentro del cráneo, con cada forma que cambia el perfil
	# (las demás solo agrandan la cabeza, con el pelo).
	var worst := 1.0
	var worst_at := ""
	for shape in [0, 4, 5, 6, 7]:
		for i in HairModels.MODELS.size():
			var av := _hair_avatar({"hair": HairModels.FIRST + i, "head": shape})
			var inside := _hair_inside_skull(av)
			if inside < worst:
				worst = inside
				worst_at = "%s, cabeza %d" % [HairModels.MODELS[i], shape]
			av.free()
	_check(worst > -0.01, "ningún pelo se mete en la cabeza (lo más adentro: %.3f, %s)" % [worst, worst_at])
	# Cuerpo: el torso (con la ropa) no se mete en el pelo, ni con el cuerpo
	# de referencia ni con uno más grande. El de referencia es el de REF_PROFILE.
	var ref := _hair_avatar({"hair": HairModels.FIRST, "head": 6, "build": 1, "weight": 0.1, "top": 1, "bottom": 1})
	var prof := HairModels.body_profile(ref.find_child("Torso", true, false) as Node3D)
	var off := 0.0
	for k in prof.size():
		off = maxf(off, absf(prof[k] - HairModels.REF_PROFILE[k]))
	_check(off < 0.005, "REF_PROFILE es el cuerpo de referencia (diferencia %.3f)" % off)
	ref.free()
	var deepest := 0.0
	var deepest_at := ""
	for body in [{"build": 0, "weight": 0.0}, {"build": 0, "weight": 1.0}, {"build": 1, "weight": 1.0},
			{"build": 0, "weight": 0.5, "top": 3}, {"build": 1, "weight": 0.1},
			{"build": 0, "weight": 0.5, "top": CharacterData.HAWAIIAN},
			{"build": 0, "weight": 1.0, "top": CharacterData.HAWAIIAN}]:
		for style in [0, 2, 3, 6, 8, 9]:
			var cfg := {"hair": HairModels.FIRST + style, "top": 1, "bottom": 1}
			cfg.merge(body, true)
			var av := _hair_avatar(cfg)
			var depth := _body_into_hair(av)
			if depth > deepest:
				deepest = depth
				deepest_at = "%s, %s" % [HairModels.MODELS[style], body]
			av.free()
	# (Menos que el grosor del pelo: lo que roza la cara de adentro no se ve.)
	_check(deepest < 0.045, "el cuerpo no atraviesa el pelo largo (lo más: %.3f %s)" % [deepest, deepest_at])
	# Sombreros que tapan la cabeza: el rodete y la cola alta quedan debajo.
	var out := true
	for hat in AvatarFeatures.HAT_SHELLS:
		for style in [4, 7]:
			var av := _hair_avatar({"hair": HairModels.FIRST + style, "hat": hat})
			var mi := av.find_child(HairModels.NODE_NAME, true, false) as MeshInstance3D
			var xf := AvatarFeatures._hat_xf(HairModels.FIRST + style)
			var top: float = (xf * (AvatarFeatures.HAT_SHELLS[hat][0] as Vector3)).y \
				+ (AvatarFeatures.HAT_SHELLS[hat][1] as Vector3).y * xf.basis.get_scale().y
			for v in (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				if (mi.transform * v).y > top:
					out = false
			av.free()
	_check(out, "con gorra, pañuelo, gorro o tiburón, el rodete y la cola no salen por arriba")


## Piezas guardadas (GeoCache): armar un surfista con las piezas ya calculadas
## da exactamente lo mismo que armarlo desde cero, y lo que ya se calculó no se
## vuelve a calcular (ni al rearmar el mismo, ni para otro igual, ni lo que no
## cambió al tocar una sola cosa).
func _test_geo_cache() -> void:
	print("Piezas guardadas:")
	# Los armados, los de cada jugador y unos al azar (siempre los mismos).
	var sample := AvatarDump.sample(8, false)
	var av := Avatar.new()
	av.data = sample[0]
	root.add_child(av)
	GeoCache.clear()
	GeoCache.enabled = false
	var scratch: Array[String] = []
	for c in sample:
		av.data = c
		av.rebuild()
		scratch.append(AvatarDump.digest(av))
	_check(GeoCache.stats().pieces == 0 and GeoCache.stats().meshes == 0, "apagada, no guarda nada")
	GeoCache.enabled = true
	var different: Array[int] = []
	var second_pass := 0
	for turn in 2:
		var before := GeoCache.misses
		for i in sample.size():
			av.data = sample[i]
			av.rebuild()
			if AvatarDump.digest(av) != scratch[i] and not different.has(i):
				different.append(i)
		second_pass = GeoCache.misses - before
	_check(
		different.is_empty(),
		"con piezas guardadas cada surfista sale idéntico al armado desde cero (%d surfistas) %s" % [sample.size(), str(different)]
	)
	_check(second_pass == 0, "la segunda vez no se calcula ninguna pieza (%d)" % second_pass)
	# Otro surfista igual (otro jugador, una foto del menú) usa las mismas piezas.
	var misses := GeoCache.misses
	var twin := Avatar.new()
	twin.data = sample[sample.size() - 1]
	root.add_child(twin)
	_check(GeoCache.misses == misses, "otro surfista igual no calcula nada")
	_check(AvatarDump.digest(twin) == scratch[scratch.size() - 1], "y sale idéntico")
	# Al cambiar solo los ojos, el cuerpo y el pelo son los de recién.
	var data := CharacterData.new()
	data.apply_preset(1)
	av.data = data
	av.rebuild()
	misses = GeoCache.misses
	var hits := GeoCache.hits
	data.step_option("eyes", 1)
	av.rebuild()
	_check(
		GeoCache.misses - misses <= 2 and GeoCache.hits - hits >= 10,
		"cambiar los ojos solo vuelve a calcular la cara (%d cuentas, %d guardadas)" % [GeoCache.misses - misses, GeoCache.hits - hits]
	)
	var size: int = GeoCache.stats().bytes
	_check(size > 0 and size <= GeoCache.MAX_BYTES, "lo guardado no pasa del tope de memoria (%.1f MB)" % (size / 1048576.0))
	av.queue_free()
	twin.queue_free()


## Las fotos del menú se guardan según lo que muestran: lo que la foto del
## surfista deja afuera (la tabla) no puede cambiar cómo se arma.
func _test_photo_keys() -> void:
	print("Fotos del menú:")
	var head := ThumbRenderer.Frame.HEAD
	var board := ThumbRenderer.Frame.BOARD
	var base := CharacterData.new()
	base.apply_preset(3)
	var av := Avatar.new()
	av.data = base
	root.add_child(av)
	var digest := AvatarDump.digest(av)
	var key := ThumbRenderer._key(base, head)
	var changed: Array[String] = []
	var rekeyed: Array[String] = []
	var tried := 0
	for field: String in ThumbRenderer.UNSEEN:
		var values: Array = [0.0, 1.0]
		if CharacterData.FIELDS.has(field):
			values = range((CharacterData.FIELDS[field][1] as Array).size())
		for v: Variant in values:
			var c := CharacterData.from_dict(base.to_dict())
			c.set(CharacterData.FIELDS[field][0] if CharacterData.FIELDS.has(field) else CharacterData.SLIDERS[field], v)
			av.data = c
			av.rebuild()
			tried += 1
			if AvatarDump.digest(av) != digest and not changed.has(field):
				changed.append(field)
			if ThumbRenderer._key(c, head) != key and not rekeyed.has(field):
				rekeyed.append(field)
	_check(changed.is_empty(), "lo que la foto del surfista no mira no cambia al surfista (%d variantes) %s" % [tried, str(changed)])
	_check(rekeyed.is_empty(), "y la foto sirve igual aunque eso cambie %s" % str(rekeyed))
	var other := CharacterData.from_dict(base.to_dict())
	other.step_option("eyes", 1)
	_check(ThumbRenderer._key(other, head) != key, "con otros ojos es otra foto")
	_check(ThumbRenderer._key(base, ThumbRenderer.Frame.FACE) != key, "y con otro encuadre también")
	_check(ThumbRenderer._key(other, board) == ThumbRenderer._key(base, board), "la foto de la tabla no depende del surfista")
	other.step_option("board_design", 1)
	_check(ThumbRenderer._key(other, board) != ThumbRenderer._key(base, board), "y cambia con el diseño de la tabla")
	av.queue_free()


## Piezas del maestro de surf (barba, camisa hawaiana, medalla, sombrero
## viejo, anteojos en la punta de la nariz, pulseras y tabla de madera vieja).
func _test_legend_pieces() -> void:
	print("Piezas del maestro:")
	_check(CharacterData.FACE_EXTRAS[AvatarFeatures.LEGEND_BEARD] == "Barba de leyenda"
		and CharacterData.HATS[AvatarFeatures.OLD_HAT] == "Sombrero viejo"
		and CharacterData.GLASSES[AvatarFeatures.NOSE_TIP_GLASSES] == "En la punta de la nariz"
		and CharacterData.NECKLACES[AvatarFeatures.CHAMPION_MEDAL] == "Medalla de campeón"
		and CharacterData.TOPS[CharacterData.HAWAIIAN] == "Camisa hawaiana"
		and CharacterData.BOARD_DESIGNS[CharacterData.OLD_WOOD] == "Madera vieja",
		"el creador tiene la barba, el sombrero, los anteojos, la medalla, la camisa y la tabla")
	# Barba: se arma con cada forma de cabeza, del color del pelo, sin meterse
	# en la cara (nace sobre la piel: se tolera lo que roza el borde).
	var worst := 1.0
	var worst_at := 0
	var built := true
	for shape in [0, 4, 5, 6, 7]:
		var av := _hair_avatar({"extra": AvatarFeatures.LEGEND_BEARD, "head": shape, "hair_color": 4})
		var mi := av.find_child(HairModels.BEARD_NODE, true, false) as MeshInstance3D
		if mi == null or mi.mesh.get_surface_count() != 2:
			built = false
		else:
			var inside := _hair_inside_skull(av, HairModels.BEARD_NODE)
			if inside < worst:
				worst = inside
				worst_at = shape
		av.free()
	_check(built, "la barba de leyenda se arma con todas las cabezas (barba y contorno)")
	_check(worst > -0.02, "la barba no se mete en la cara (lo más adentro: %.3f, cabeza %d)" % [worst, worst_at])
	var plain := _hair_avatar({"extra": 0})
	_check(plain.find_child(HairModels.BEARD_NODE, true, false) == null, "sin la barba de leyenda no hay barba de Blender")
	plain.free()
	# Camisa hawaiana: con cualquier cuerpo, el cuerpo no la atraviesa.
	var deepest := 0.0
	var deepest_at := ""
	var covered := 100000
	var shirts := true
	for body in [{"weight": 0.0}, {"weight": 0.5}, {"weight": 1.0}, {"build": 1, "weight": 0.2},
			{"build": 1, "weight": 1.0}, {"weight": 0.3}]:
		var cfg := {"top": CharacterData.HAWAIIAN}
		cfg.merge(body, true)
		var av := _hair_avatar(cfg)
		var shirt := av.find_child(HawaiianShirt.NODE_NAME, true, false) as MeshInstance3D
		if shirt == null or shirt.mesh.get_surface_count() != 2:
			shirts = false
			av.free()
			continue
		var through := _body_through_shirt(av, shirt)
		covered = mini(covered, int(through.y))
		if through.x > deepest:
			deepest = through.x
			deepest_at = str(body)
		av.free()
	_check(shirts, "la camisa hawaiana se arma con todos los cuerpos (tela y contorno)")
	_check(covered > 300 and deepest < 0.005,
		"el cuerpo no atraviesa la camisa (%d puntos tapados; lo más afuera: %.3f %s)" % [covered, deepest, deepest_at])
	var lycra := _hair_avatar({"top": CharacterData.LYCRA})
	_check(lycra.find_child(HawaiianShirt.NODE_NAME, true, false) == null, "sin camisa hawaiana no hay camisa")
	lycra.free()
	# Medalla: por delante del pecho o de la panza (con y sin camisa).
	var hidden := 0.0
	var hidden_at := ""
	for body in [{"weight": 0.0}, {"weight": 0.5}, {"weight": 1.0}, {"weight": 0.5, "top": CharacterData.HAWAIIAN},
			{"weight": 1.0, "top": CharacterData.HAWAIIAN}, {"build": 1, "weight": 0.2}]:
		var cfg := {"neck": AvatarFeatures.CHAMPION_MEDAL}
		cfg.merge(body, true)
		var av := _hair_avatar(cfg)
		var depth := _medal_depth(av)
		if depth > hidden:
			hidden = depth
			hidden_at = str(body)
		av.free()
	_check(hidden < 0.005, "la medalla queda por delante del cuerpo (lo más hundida: %.3f %s)" % [hidden, hidden_at])
	# Sombrero viejo: el ala (con el agujero y el borde mordido) es cerrada,
	# así el contorno la rodea entera.
	var feats := AvatarFeatures.new()
	var brim := feats._old_brim()
	var edges := {}
	var tris: PackedInt32Array = brim.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for t in range(0, tris.size(), 3):
		for k in 3:
			var a := tris[t + k]
			var b := tris[t + (k + 1) % 3]
			var key := Vector2i(mini(a, b), maxi(a, b))
			edges[key] = int(edges.get(key, 0)) + 1
	var open := 0
	for key in edges:
		if edges[key] != 2:
			open += 1
	_check(open == 0 and tris.size() > 0, "el ala del sombrero viejo es cerrada (%d bordes sueltos)" % open)
	_check(AvatarFeatures.OLD_HAT in CharacterData.HAT_COLORABLE, "al sombrero viejo se le cambia el color de la cinta")
	_check(not AvatarFeatures.NOSE_TIP_GLASSES in AvatarFeatures.OPAQUE_GLASSES,
		"con los anteojos en la punta de la nariz se ven los ojos")
	# Pulseras: en las dos manos (y nada sin pulseras).
	var with := _hair_avatar({"wrists": 1})
	var wrists := with.find_children("WristFeatures", "Node3D", true, false)
	var both := wrists.size() == 2
	for w in wrists:
		both = both and (w as Node3D).get_child_count() > 0
	_check(both, "las pulseras van en las dos manos")
	with.free()
	var without := _hair_avatar({"wrists": 0})
	_check(without.find_children("WristFeatures", "Node3D", true, false).is_empty(), "sin pulseras, nada en las manos")
	without.free()
	# Tabla de madera vieja: es toda de madera (sin color de tabla) y el parche
	# es de un solo color.
	var wood := CharacterData.from_dict({"board_design": CharacterData.OLD_WOOD})
	_check(not wood.field_applies("board") and wood.field_applies("board_design_color")
		and not wood.field_applies("board_design_color2"), "la tabla de madera vieja no usa el color de la tabla")
	var shirt_data := CharacterData.from_dict({"top": CharacterData.HAWAIIAN})
	_check(shirt_data.field_applies("top_color") and shirt_data.field_applies("top_color2"),
		"la camisa hawaiana usa los dos colores de arriba (la tela y las flores)")


## Cuánto se sale el torso por afuera de la camisa: desde el eje del cuerpo,
## hacia cada vértice de la piel, lo que pasa la cara de afuera de la tela
## (medido de frente a la tela: arriba de los hombros la tela es casi chata).
func _body_through_shirt(av: Avatar, shirt: MeshInstance3D) -> Vector2:
	var torso := av.find_child("Torso", true, false) as Node3D
	var inv := torso.global_transform.affine_inverse()
	var outer := _ray_tris(inv * shirt.global_transform, shirt.mesh, 0, false, true)
	var deepest := 0.0
	var covered := 0
	for p in _skin_points(torso, inv):
		var r := Vector2(p.x, p.z).length()
		if r < 0.02:
			continue
		var from := Vector3(0.0, p.y, 0.0)
		var hits := _ray_hits(outer, from, from + (p - from) / r, true)
		if not hits.is_empty():
			covered += 1
		for hit in hits:
			deepest = maxf(deepest, (r - hit.x) * hit.y)
	return Vector2(deepest, covered)


## Cuánto queda la medalla (su disco dorado) adentro del cuerpo: desde el eje,
## hacia cada vértice del disco, lo que la piel llega más lejos que él.
func _medal_depth(av: Avatar) -> float:
	var torso := av.find_child("Torso", true, false) as Node3D
	var inv := torso.global_transform.affine_inverse()
	var body := torso.get_node("Mesh") as MeshInstance3D
	var skin := _ray_tris(inv * body.global_transform, body.mesh, 0, false)
	var gold := Color("#c9a33a")
	var found := false
	var deepest := 0.0
	for mi in av.find_children("Outlined", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if not String(inst.get_parent().name).begins_with("Chest"):
			continue
		var xf := inv * inst.global_transform
		var arr := inst.mesh.surface_get_arrays(0)
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			if not cs[i].is_equal_approx(gold):
				continue
			found = true
			var q := xf * vs[i]
			var from := Vector3(0.0, q.y, 0.0)
			var r := Vector2(q.x, q.z).length()
			var hits := _ray_hits(skin, from, from + (q - from) * (1.0 / r))
			if not hits.is_empty():
				deepest = maxf(deepest, hits.max() - r)
	return deepest if found else 1.0


## Los vértices de la piel del torso, en el espacio del torso.
func _skin_points(torso: Node3D, inv: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var body := torso.get_node("Mesh") as MeshInstance3D
	var xf := inv * body.global_transform
	for v in (body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		out.append(xf * v)
	return out


## Los triángulos de una superficie (en el espacio del torso), por dirección
## alrededor del eje y por altura, para tirarles rayos desde el eje. Con
## `inner_only`, solo los de la cara de adentro de la camisa (COLOR.r = 1).
func _ray_tris(xf: Transform3D, mesh: Mesh, surface: int, inner_only: bool, outer_only := false) -> Dictionary:
	var arr := mesh.surface_get_arrays(surface)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var buckets := {}
	for t in range(0, idx.size(), 3):
		var tri := [xf * vs[idx[t]], xf * vs[idx[t + 1]], xf * vs[idx[t + 2]]]
		if inner_only and (cs[idx[t]].r < 0.5 or cs[idx[t + 1]].r < 0.5 or cs[idx[t + 2]].r < 0.5):
			continue
		if outer_only and (cs[idx[t]].r > 0.5 or cs[idx[t + 1]].r > 0.5 or cs[idx[t + 2]].r > 0.5):
			continue
		var angs := []
		var ys := []
		for p in tri:
			angs.append(fposmod(atan2(p.x, p.z), TAU))
			ys.append(p.y)
		var lo: float = angs.min()
		var hi: float = angs.max()
		if hi - lo > PI:
			lo = INF
			hi = -INF
			for a in angs:
				var w: float = a if a > PI else a + TAU
				lo = minf(lo, w)
				hi = maxf(hi, w)
		for s in range(int(floor(lo / TAU * RAY_SECTORS)), int(floor(hi / TAU * RAY_SECTORS)) + 1):
			for band in range(int(floor(ys.min() / RAY_BAND)), int(floor(ys.max() / RAY_BAND)) + 1):
				var key := Vector2i(posmod(s, RAY_SECTORS), band)
				if not buckets.has(key):
					buckets[key] = []
				buckets[key].append(tri)
	return buckets


## Dónde corta el rayo (del eje hacia afuera, de `from` a `to`, un metro) a
## los triángulos: las distancias desde el eje. Con `facing`, cada corte es
## Vector2(distancia, cuánto mira la tela hacia el rayo).
func _ray_hits(tris: Dictionary, from: Vector3, to: Vector3, facing := false) -> Array:
	var out := []
	var key := Vector2i(int(floor(fposmod(atan2(to.x - from.x, to.z - from.z), TAU) / TAU * RAY_SECTORS)),
		int(floor(from.y / RAY_BAND)))
	for tri in tris.get(key, []):
		var hit = Geometry3D.segment_intersects_triangle(from, to, tri[0], tri[1], tri[2])
		if hit != null:
			var d := Vector2((hit as Vector3).x, (hit as Vector3).z).length()
			if facing:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				out.append(Vector2(d, absf(n.dot((to - from).normalized()))))
			else:
				out.append(d)
	return out


func _hair_avatar(cfg: Dictionary) -> Avatar:
	var av := Avatar.new()
	av.data = CharacterData.from_dict(cfg)
	root.add_child(av)
	return av


## Lo más adentro de la piel del cráneo que llega el pelo (negativo = adentro),
## en el espacio de la cabeza. Cada vértice del pelo se compara con el de la
## piel más cercano (y su normal).
func _hair_inside_skull(av: Avatar, node_name := HairModels.NODE_NAME) -> float:
	var head := av.find_child("Head", true, false) as Node3D
	var inv := head.global_transform.affine_inverse()
	var cell := 0.08
	var grid := {}
	for mi in head.find_children("*", "MeshInstance3D", false, false):
		var inst := mi as MeshInstance3D
		var xf := inv * inst.global_transform
		var nb := xf.basis.inverse().transposed()
		for s in inst.mesh.get_surface_count():
			var mat := inst.mesh.surface_get_material(s)
			if mat == null or mat.resource_name != "skin":
				continue
			var arr := inst.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in vs.size():
				var p := xf * vs[i]
				var key := Vector3i((p / cell).floor())
				if not grid.has(key):
					grid[key] = []
				grid[key].append([p, (nb * ns[i]).normalized()])
	var hair := av.find_child(node_name, true, false) as MeshInstance3D
	var hx := inv * hair.global_transform
	var hn := hx.basis.inverse().transposed()
	var arr := hair.mesh.surface_get_arrays(0)
	var hair_n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var worst := 1.0
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		var p := hx * vs[i]
		var c := Vector3i((p / cell).floor())
		var best := 9.0
		var near: Array = []
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					for e in grid.get(c + Vector3i(dx, dy, dz), []):
						var d: float = p.distance_squared_to(e[0])
						if d < best:
							best = d
							near = e
		# Solo la cara de afuera del pelo (la de adentro, contra la cabeza, no
		# se ve aunque toque la piel).
		if near.is_empty() or (hn * hair_n[i]).dot(near[1]) < 0.0:
			continue
		worst = minf(worst, (p - (near[0] as Vector3)).dot(near[1]))
	return worst


## Cuánto se mete el torso (con la ropa) en el pelo: en el espacio del torso,
## por franjas finas de altura y dirección, lo más afuera del cuerpo contra lo
## más adentro del pelo (donde hay pelo).
func _body_into_hair(av: Avatar) -> float:
	var torso := av.find_child("Torso", true, false) as Node3D
	var inv := torso.global_transform.affine_inverse()
	var bands := 0.03
	var sectors := 72
	var inner := {}
	var hair := av.find_child(HairModels.NODE_NAME, true, false) as MeshInstance3D
	var hx := inv * hair.global_transform
	for v in (hair.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		var p := hx * v
		var key := Vector2i(int(floor(p.y / bands)), int(fposmod(atan2(p.x, p.z), TAU) / TAU * sectors))
		inner[key] = minf(inner.get(key, 9.0), Vector2(p.x, p.z).length())
	var deepest := 0.0
	for mi in torso.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		var xf := inv * inst.global_transform
		for s in inst.mesh.get_surface_count():
			var mat := inst.mesh.surface_get_material(s) as BaseMaterial3D
			if mat and mat.albedo_color.v < 0.1 and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue
			for v in (inst.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var p := xf * v
				var key := Vector2i(int(floor(p.y / bands)), int(fposmod(atan2(p.x, p.z), TAU) / TAU * sectors))
				if inner.has(key):
					deepest = maxf(deepest, Vector2(p.x, p.z).length() - float(inner[key]))
	return deepest
