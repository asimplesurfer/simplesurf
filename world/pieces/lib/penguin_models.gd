class_name PenguinModels
extends RefCounted
## Los pingüinos de los mapas polares, hechos con Blender
## (tools/models/penguin.py): assets/models/polar/penguin_<pose>.glb. Los usan
## los aros de nitro de hielo (los que saltan, ver RingPenguinLook) y el
## público de los glaciares.
##
## Sin contorno: son animales del mapa (el contorno es solo para los
## personajes).
##
## Cómo usarlos:
## - `mesh(pose)`: la malla de esa pose, ya con su material. Una sola
##   superficie y el mismo material en todas las poses: sirve tal cual para
##   repetirla con MultiMesh (los colores salen de una textura chiquita, no
##   del color de vértice, que en el navegador no llega a las MultiMesh).
## - `instance(pose)`: un nodo listo para poner en el mapa.
## - Para cambiar de pose (aplaudir, tirarse de panza) se cambia la malla:
##   todas las poses tienen el mismo tamaño y el mismo frente.
##
## Medidas, con escala 1:
## - Miran hacia -Z (el frente de Godot, como `look_at`). Ojo: el público
##   (BeachCrowd) arma todo mirando hacia +Z: ahí se giran media vuelta.
## - "stand" y "cheer": parados, con los pies en y = 0; miden HEIGHT de alto
##   y unos 0,6 m de ancho (con las aletas abiertas, "cheer" llega a 1,2 m).
## - "slide": de panza, con la panza en y = 0; LENGTH de largo.
## - "dive": estirado, con el centro del cuerpo en el origen (para girarlo
##   sobre sí mismo mientras salta); LENGTH de largo.

const FOLDER := "res://assets/models/polar/"
const PALETTE := preload("res://assets/models/polar/penguin_palette.png")

## Las poses: parado, festejando (aletas arriba), estirado en el aire (el
## del salto) y de panza en el hielo.
const STAND := "stand"
const CHEER := "cheer"
const DIVE := "dive"
const SLIDE := "slide"
const POSES := [STAND, CHEER, DIVE, SLIDE]

## Alto de un pingüino parado y largo de uno estirado (m, con escala 1). Un
## poco más grandes que uno de verdad: de lejos se ven mejor.
const HEIGHT := 1.0
const LENGTH := 1.28

static var _meshes := {}
static var _material: StandardMaterial3D


## El material de todos los pingüinos: colores planos de la paleta, con la
## luz de dibujo del juego y sin contorno.
static func material() -> StandardMaterial3D:
	if _material == null:
		_material = ToonMaterial.make(Color.WHITE, 0.0)
		_material.albedo_texture = PALETTE
		# Cada cara apunta a un cuadradito de la paleta: sin mezclar vecinos.
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return _material


## true si `pose` es una de POSES.
static func has(pose: String) -> bool:
	return POSES.has(pose)


## La malla de la pose `pose` (una de POSES), con su material.
static func mesh(pose: String) -> Mesh:
	if _meshes.has(pose):
		return _meshes[pose]
	var scene := load(FOLDER + "penguin_" + pose + ".glb") as PackedScene
	var node := scene.instantiate()
	var found := node.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else (found[0] as MeshInstance3D).mesh
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(0))
	out.surface_set_material(0, material())
	node.free()
	_meshes[pose] = out
	return out


## Un nodo con el pingüino en esa pose (sin sombra propia si `shadows` es
## false: los de lejos no la necesitan).
static func instance(pose: String = STAND, shadows: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(pose)
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
