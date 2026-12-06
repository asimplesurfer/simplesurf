class_name JungleModels
extends RefCounted
## Los árboles y plantas de la selva hechos con Blender
## (tools/models/jungle.py): assets/models/jungle/*.glb y la textura de las
## hojas (leaves.png). Cada modelo trae dos materiales, "bark" (madera y el
## relleno de las copas, con color por vértice) y "leaves" (tarjetas de hojas,
## con la textura y color por vértice). Acá se les ponen los del juego
## (jungle_bark.gdshader y jungle_leaves.gdshader): la madera con el sombreado
## de dibujo de todo el juego y las hojas con la textura recortada (sin
## transparencias: pesa poco), de las dos caras.
##
## Los dos materiales saben abrir los agujeros de luz de un techo de selva
## (ver set_light_holes): así el agujero queda justo arriba de cada haz de
## sol, en los árboles del techo y en los de las orillas.
##
## Para cambiar los modelos: se tocan los scripts de tools/models/ y se
## corren (ver ese archivo); no hace falta tocar nada acá.

const FOLDER := "res://assets/models/jungle/"
## El verde de las hojas con el que se dibujó la textura: un mapa que pide
## otro color de hojas las tiñe en proporción.
const DEFAULT_LEAF := Color("1f5a1a")

const LEAF_SHADER := preload("res://world/pieces/lib/jungle_leaves.gdshader")
const BARK_SHADER := preload("res://world/pieces/lib/jungle_bark.gdshader")

static var _meshes := {}
static var _leaf_materials := {}
static var _bark: ShaderMaterial
static var _canopy := {}
## Los agujeros de luz de ahora (parámetros de light_holes.gdshaderinc) y de
## quién son (el techo de selva que los puso).
static var _holes := {}
static var _holes_owner: int = 0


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
## agua y, de cada modelo, su largo y sus masas de hojas ([x, y, z, radio x,
## radio y, radio z]).
static func canopy_info() -> Dictionary:
	if _canopy.is_empty():
		_canopy = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "canopy.json"))
	return _canopy


## Madera (y el relleno de las copas): color por vértice, sombreado de dibujo.
static func bark_material() -> ShaderMaterial:
	if _bark == null:
		_bark = ShaderMaterial.new()
		_bark.shader = BARK_SHADER
		_apply_holes(_bark)
	return _bark


## Hojas: la textura (recortada) por el color de cada tarjeta, de las dos caras.
static func leaf_material(leaf: Color = DEFAULT_LEAF) -> ShaderMaterial:
	var key := leaf.to_html()
	if _leaf_materials.has(key):
		return _leaf_materials[key]
	var m := ShaderMaterial.new()
	m.shader = LEAF_SHADER
	m.set_shader_parameter("leaf_texture", load(FOLDER + "leaves.png"))
	m.set_shader_parameter("tint", _tint(leaf))
	_apply_holes(m)
	_leaf_materials[key] = m
	return m


## Abre los agujeros de luz de un techo de selva (`by`) en todas las hojas y la
## madera de la selva: `params` son los de light_holes.gdshaderinc. Quedan
## hasta que el mismo techo los saque (clear_light_holes).
static func set_light_holes(by: Object, params: Dictionary) -> void:
	_holes = params.duplicate()
	_holes_owner = by.get_instance_id()
	for m in _materials():
		_apply_holes(m)


## Saca los agujeros de luz que puso el techo `by` (si otro puso los suyos
## después, quedan esos).
static func clear_light_holes(by: Object) -> void:
	if _holes_owner != by.get_instance_id():
		return
	_holes = {}
	_holes_owner = 0
	for m in _materials():
		_apply_holes(m)


## Los agujeros de luz de ahora (vacío si no hay).
static func light_holes() -> Dictionary:
	return _holes


static func _materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	if _bark:
		out.append(_bark)
	for m in _leaf_materials.values():
		out.append(m)
	return out


static func _apply_holes(m: ShaderMaterial) -> void:
	if _holes.is_empty():
		m.set_shader_parameter("light_holes_rect", Vector4.ZERO)
		return
	for k in _holes:
		m.set_shader_parameter(k, _holes[k])


## Cuánto se tiñe la textura para que las hojas sean del color `leaf`.
static func _tint(leaf: Color) -> Color:
	var t := Color(leaf.r / DEFAULT_LEAF.r, leaf.g / DEFAULT_LEAF.g, leaf.b / DEFAULT_LEAF.b)
	return Color(clampf(t.r, 0.4, 1.6), clampf(t.g, 0.4, 1.6), clampf(t.b, 0.4, 1.6))
