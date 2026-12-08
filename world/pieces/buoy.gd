class_name BuoyPiece
extends MapPiece
## Una boya grande suelta, puesta a mano en el mapa (igual que las de la
## corchera). Flota con el agua. Es una marca: no se choca.

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Boya", "place": "point",
	"hint": "Clic para poner una boya grande suelta. Arrastrala para moverla.",
	"fields": {"color": "De qué color"},
}

var x: float = 0.0
var z: float = 0.0
## Rojo, como las del borde de afuera (el de adentro es amarillo).
var color: Color = Color(0.95, 0.28, 0.25)


## Con el mapa entero (las corcheras ya están armadas).
func finish(course: Course) -> void:
	if course.markers:
		course.markers.add_buoy(Vector3(x, 0.0, z), color)
