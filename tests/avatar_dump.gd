extends RefCounted
## Para comparar surfistas armados: describe todo lo que se dibuja de un Avatar
## (cada nodo con su lugar, cada malla con sus vértices, normales, colores e
## índices, y cada material con sus valores) y lo resume en una huella. Dos
## surfistas con la misma huella se ven exactamente igual.
##
## Lo usan los tests (el surfista armado con piezas guardadas tiene que ser
## idéntico al armado desde cero) y tools/avatar_digest.gd.


## Surfistas de muestra: los armados, los de cada jugador, cada opción de cada
## campo por separado y `random` combinaciones al azar (siempre las mismas).
static func sample(random: int, sweep: bool = true) -> Array[CharacterData]:
	var out: Array[CharacterData] = []
	for p in CharacterData.PRESETS.size():
		var c := CharacterData.new()
		c.apply_preset(p)
		out.append(c)
	for i in 4:
		out.append(CharacterData.default_for_player(i))
	if sweep:
		for field in CharacterData.FIELDS:
			var count: int = (CharacterData.FIELDS[field][1] as Array).size()
			for i in count:
				var c := CharacterData.new()
				c.apply_preset(3 if field in ["top_color", "top_color2", "trim_color"] else 0)
				c.set(CharacterData.FIELDS[field][0], i)
				out.append(c)
		for w in 11:
			for build in 2:
				var c := CharacterData.new()
				c.apply_preset(1)
				c.weight = w / 10.0
				c.build_index = build
				out.append(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240607
	for n in random:
		var c := CharacterData.new()
		c.weight = rng.randi_range(0, 10) / 10.0
		for field in CharacterData.FIELDS:
			var count: int = (CharacterData.FIELDS[field][1] as Array).size()
			c.set(CharacterData.FIELDS[field][0], rng.randi_range(0, count - 1))
		out.append(c)
	return out


## Huella de todo lo que se dibuja debajo de `node`.
static func digest(node: Node) -> String:
	return "\n".join(describe(node)).md5_text()


## Una línea por nodo y por superficie (para ver en qué difieren dos surfistas).
static func describe(node: Node, path: String = "") -> PackedStringArray:
	var lines := PackedStringArray()
	for child in node.get_children():
		var here := path + "/" + String(child.name)
		var line := here
		var n3 := child as Node3D
		if n3:
			line += " xf=%s vis=%s" % [var_to_str(n3.transform), n3.visible]
		for key in child.get_meta_list():
			# Lo que se anota para armar más rápido no cambia lo que se ve.
			if String(key).begins_with("geo_"):
				continue
			line += " meta:%s=%s" % [key, var_to_str(child.get_meta(key))]
		var mi := child as MeshInstance3D
		if mi:
			line += " range=%s margin=%s shadow=%d override=%s" % [
				mi.visibility_range_end, mi.extra_cull_margin, mi.cast_shadow, _material(mi.material_override),
			]
		lines.append(line)
		if mi and mi.mesh:
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var parts := PackedStringArray()
				for a in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
					var arr: Variant = arrays[a]
					parts.append("-" if arr == null else "%d:%s" % [arr.size(), _md5(var_to_bytes(arr))])
				var over := mi.get_surface_override_material(s)
				lines.append("%s #%d %s mat=%s over=%s" % [
					here, s, " ".join(parts), _material(mi.mesh.surface_get_material(s)), _material(over),
				])
		lines.append_array(describe(child, here))
	return lines


static func _md5(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


static func _material(m: Material) -> String:
	if m == null:
		return "-"
	var base := m as BaseMaterial3D
	if base:
		return "base(%s %s shade=%d cull=%d vcol=%s transp=%d)" % [
			base.resource_name, var_to_str(base.albedo_color), base.shading_mode, base.cull_mode,
			base.vertex_color_use_as_albedo, base.transparency,
		]
	var sm := m as ShaderMaterial
	if sm:
		var parts := PackedStringArray()
		for u in sm.shader.get_shader_uniform_list():
			parts.append("%s=%s" % [u.name, var_to_str(sm.get_shader_parameter(u.name))])
		return "shader(%s %s)" % [sm.shader.resource_path.get_file(), " ".join(parts)]
	return m.get_class()
