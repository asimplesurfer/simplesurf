class_name IceModels
extends RefCounted
## Los modelos de hielo hechos con Blender (tools/models/ice*.py):
## assets/models/ice/*.glb. Cada uno es una malla facetada con el color en
## los vértices (alfa 1 = hielo, 0 = nieve); acá se le pone el material del
## juego (IceLook) y se guarda para reusarla (cada copia del mapa usa la
## misma malla).
##
## Para cambiar los modelos: se tocan los scripts de tools/models/ y se corren
## (ver tools/models/ice.py); no hace falta tocar nada acá.

const FOLDER := "res://assets/models/ice/"

static var _meshes := {}


## true si existe ese modelo (sin .glb).
static func has(model_name: String) -> bool:
	return ResourceLoader.exists(FOLDER + model_name + ".glb")


## El modelo `model_name` (sin .glb) con el material del hielo.
static func mesh(model_name: String) -> Mesh:
	if _meshes.has(model_name):
		return _meshes[model_name]
	var scene := load(FOLDER + model_name + ".glb") as PackedScene
	var node := scene.instantiate()
	var found := node.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (found[0] as MeshInstance3D).mesh
	var out := ArrayMesh.new()
	for i in src.get_surface_count():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(i))
		out.surface_set_material(out.get_surface_count() - 1, IceLook.material())
	node.free()
	_meshes[model_name] = out
	return out


## Cuántos modelos hay con ese nombre y un número atrás ("berg" -> berg_0,
## berg_1...).
static func count(prefix: String) -> int:
	var n := 0
	while has("%s_%d" % [prefix, n]):
		n += 1
	return n


## Un nodo con el modelo, listo para poner en el mapa (sin sombra propia si
## `shadows` es false: lo de lejos no la necesita).
static func instance(model_name: String, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(model_name)
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
