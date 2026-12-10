class_name RockPiece
extends MapPiece
## Una roca puesta a mano en el mapa: siempre sale en ese lugar. Chocarla tira
## de la tabla (saltando por encima se esquiva), igual que las que el mapa
## reparte al azar (`rock_count`, que el editor deja en 0 cuando se pasan al
## mapa). En el editor se pone con un clic y se arrastra para moverla.
## En un mapa de hielo es un bloque de hielo (ver Rock.ice).
##
## Se arma antes que las del azar: esas la esquivan (ver CourseObstacles).

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Roca", "place": "point",
	"hint": "Clic para poner una roca. Arrastrala para moverla. Chocarla tira de la tabla.",
	"fields": {
		"size": "Tamaño (m)",
		"shape_seed": {"label": "Forma", "kind": "variant"},
	},
}

## Las del azar miden entre esto y esto (radio, m).
const MIN_SIZE := 1.4
const MAX_SIZE := 2.8

var x: float = 0.0
var z: float = 0.0
## Radio de la roca (m).
var size: float = 2.0
## Cuál de las formas le toca.
var shape_seed: int = 1


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if size < 0.5 or size > 8.0:
		errors.append("una roca tiene que medir entre 0.5 y 8 m (dice %s)" % size)
		size = clampf(size, 0.5, 8.0)


func build(course: Course) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape_seed, roundi(x * 10.0), roundi(z * 10.0)])
	var rock := Rock.new()
	rock.radius = size
	rock.height = size * rng.randf_range(1.0, 1.6)
	rock.rock_seed = shape_seed
	rock.ice = course.is_ice()
	rock.position = Vector3(x, -0.6, z)
	rock.rotation.y = rng.randf_range(0.0, TAU)
	course.add_child(rock)
	course.rocks.append(rock)
