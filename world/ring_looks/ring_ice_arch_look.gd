class_name RingIceArchLook
extends RingLook
## Un arco natural de hielo por donde se pasa: lo que son los arcos de roca,
## de palmeras o de raíz en los demás mapas, en los de hielo. Queda quieto (no
## sube y baja con el agua) y es un riesgo: pasar por el centro da la
## velocidad; chocar cualquier otra parte (las patas, los costados, el techo,
## también saltando) tira de la tabla.
## Sin contorno (regla de los mapas: el contorno es solo para los personajes).
##
## Los modelos se arman con Blender (tools/models/ice_rings.py:
## assets/models/ice/arch_<n>.glb, con el material de todo el hielo: IceLook).
## Lo que se choca sale de la misma forma con la que se arma cada modelo
## (IceArchShapes, que escribe ese mismo script). Por dentro del hueco el
## hielo es azul hondo y cuelgan carámbanos: así se ve por dónde se pasa.
##
## Diseños (`variant`):
## 1. Témpano con hueco: dos patas gordas de bloques y un arco arriba.
## 2. Losa caída: una torre de un lado, una pata más baja del otro y una losa
##    apoyada entre las dos.
## 3. Picos cruzados: dos picos curvos, como colmillos, que se cruzan arriba.


func build() -> void:
	anchored = true
	var model := model_name(variant)
	var shape: Dictionary = IceArchShapes.SHAPES[model]
	label_height = float(shape.height) + 0.9
	var mi := IceModels.instance(model)
	mi.name = "Ice"
	add_child(mi)
	for c: Array in shape.capsules:
		add_capsule(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), c[6])
	for s: Array in shape.spheres:
		add_sphere(Vector3(s[0], s[1], s[2]), s[3])


## El modelo del diseño `variant` (1, 2, 3...).
static func model_name(variant_id: int) -> String:
	return "arch_%d" % (clampi(variant_id, 1, IceArchShapes.SHAPES.size()) - 1)


func collected() -> void:
	super.collected()
	# Astillas de hielo y nieve que saltan.
	var colors := [IceLook.SNOW, IceLook.ICE_LIGHT, IceLook.ICE]
	for c: Color in colors:
		var p := particles(14, 1.3, 0.24, c)
		p.one_shot = true
		p.explosiveness = 0.9
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 1.6
		p.position = Vector3(0.0, 5.0, 0.0)
		p.direction = Vector3.UP
		p.spread = 80.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 5.5
		p.gravity = Vector3(0.0, -5.0, 0.0)
		wake(p, true, true)
