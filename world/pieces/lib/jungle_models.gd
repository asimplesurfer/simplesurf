class_name JungleModels
extends RefCounted
## Los árboles y plantas de la selva hechos con Blender
## (tools/models/jungle.py): assets/models/jungle/*.glb y la textura de las
## hojas (leaves.png). Cada modelo trae dos materiales, "bark" (madera y el
## relleno oscuro de las copas, con color por vértice) y "leaves" (tarjetas de
## hojas, con la textura y color por vértice). Acá se les ponen los del juego:
## la madera con el sombreado de dibujo de todo el juego y las hojas con la
## textura recortada (sin transparencias: pesa poco), de las dos caras.
##
## Para cambiar los modelos: se tocan los scripts de tools/models/ y se
## corren (ver ese archivo); no hace falta tocar nada acá.

const FOLDER := "res://assets/models/jungle/"
## El verde de las hojas con el que se dibujó la textura: un mapa que pide
## otro color de hojas las tiñe en proporción.
const DEFAULT_LEAF := Color("1f5a1a")

static var _meshes := {}
static var _leaf_materials := {}
static var _bark: Material
static var _canopy := {}


## El modelo `model_name` (sin .glb), con las hojas del color `leaf`. Se arma
## una vez y se reusa (cada copia del mapa usa la misma malla).
static func mesh(model_name: String, leaf: Color = DEFAULT_LEAF) -> Mesh:
	var key := "%s|%s" % [model_name, leaf.to_html()]
	if _meshes.has(key):
		return _meshes[key]
	var scene := load(FOLDER + model_name + ".glb") as PackedScene
	var node := scene.instantiate()
	var found := node.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (found[0] as MeshInstance3D).mesh
	var out := ArrayMesh.new()
	for i in src.get_surface_count():
		var mat := src.surface_get_material(i)
		var leafy := mat != null and mat.resource_name.begins_with("leaves")
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(i))
		out.surface_set_material(out.get_surface_count() - 1, leaf_material(leaf) if leafy else bark_material())
		out.surface_set_name(out.get_surface_count() - 1, "leaves" if leafy else "bark")
	node.free()
	_meshes[key] = out
	return out


## El modelo partido en dos: [madera y relleno, hojas] (null si no tiene una
## de las dos). Así cada parte se puede dibujar distinto: por ejemplo, que la
## sombra salga solo de la madera (las hojas recortadas pesan mucho en la
## sombra y casi no cambian cómo se ve).
static func parts(model_name: String, leaf: Color = DEFAULT_LEAF) -> Array:
	var key := "parts|%s|%s" % [model_name, leaf.to_html()]
	if _meshes.has(key):
		return _meshes[key]
	var whole := mesh(model_name, leaf)
	var out: Array = [null, null]
	for i in whole.get_surface_count():
		var part := ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole.surface_get_arrays(i))
		part.surface_set_material(0, whole.surface_get_material(i))
		out[1 if whole.surface_get_name(i) == "leaves" else 0] = part
	_meshes[key] = out
	return out


## Lo que dice tools/models/jungle.py de los árboles del techo de selva
## (canopy.json): el techo con el que se hicieron, desde dónde puede empezar el
## agua y, de cada modelo, su largo, sus masas de hojas ([x, y, z, radio x,
## radio y, radio z]) y sus agujeros.
static func canopy_info() -> Dictionary:
	if _canopy.is_empty():
		_canopy = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "canopy.json"))
	return _canopy


## Madera (y el relleno de las copas): color por vértice, sombreado de dibujo.
static func bark_material() -> Material:
	if _bark == null:
		var m := ToonMaterial.make(Color.WHITE, 0.0)
		m.vertex_color_use_as_albedo = true
		_bark = m
	return _bark


## Hojas: la textura (recortada) por el color de cada tarjeta, de las dos caras.
static func leaf_material(leaf: Color = DEFAULT_LEAF) -> Material:
	var key := leaf.to_html()
	if _leaf_materials.has(key):
		return _leaf_materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(FOLDER + "leaves.png")
	m.albedo_color = _tint(leaf)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_leaf_materials[key] = m
	return m


## Cuánto se tiñe la textura para que las hojas sean del color `leaf`.
static func _tint(leaf: Color) -> Color:
	var t := Color(leaf.r / DEFAULT_LEAF.r, leaf.g / DEFAULT_LEAF.g, leaf.b / DEFAULT_LEAF.b)
	return Color(clampf(t.r, 0.4, 1.6), clampf(t.g, 0.4, 1.6), clampf(t.b, 0.4, 1.6))
