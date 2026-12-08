class_name NoBuoyPiece
extends MapPiece
## "Acá no van boyas": saca las boyas grandes automáticas de la corchera que
## caen adentro de un círculo. Sirve donde dos caminos pasan muy cerca y queda
## una boya en el medio sin sentido. La corchera (los flotadores chicos) no
## cambia, y las boyas sueltas (pieza "buoy") tampoco.

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Sin boyas", "place": "point",
	"hint": "Clic para sacar las boyas grandes de ese lugar (las que caen adentro del círculo). Borrá el círculo para que vuelvan.",
	"fields": {"radius": "Radio (m)"},
}

var x: float = 0.0
var z: float = 0.0
## Radio del círculo (m).
var radius: float = 5.0


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if radius < 1.0 or radius > 200.0:
		errors.append("el círculo sin boyas tiene que medir entre 1 y 200 m de radio (dice %s)" % radius)
		radius = clampf(radius, 1.0, 200.0)


## Para CourseMarkers.skip_buoys.
func buoy_gap() -> Array:
	return [Vector2(x, z), radius]
