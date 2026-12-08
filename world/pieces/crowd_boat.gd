class_name CrowdBoatPiece
extends MapPiece
## Un bote de madera con gente mirando la carrera, puesto a mano en el mapa.
## Sube y baja con el agua. Se puede alargar: más largo, más gente.
##
## El juego pone tres a lo largo de la vuelta si el mapa no dice otra cosa
## (`auto_crowd`, ver CrowdDirector); el editor los pasa al mapa como esta pieza.

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Barco con gente", "place": "point",
	"hint": "Clic para poner un barco con gente. Arrastralo para moverlo; el puntito de la punta lo gira y lo alarga.",
	"fields": {
		"angle": "Ángulo (°)", "length": "Largo (m)",
		"shape_seed": {"label": "Gente y colores", "kind": "variant"},
	},
}

var x: float = 0.0
var z: float = 0.0
## Hacia dónde apunta (grados): con 0, el largo va en X y la gente mira a +Z
## (igual que la tribuna).
var angle: float = 0.0
## Largo del bote (m).
var length: float = BeachCrowd.BOAT_LENGTH
## Semilla de la gente y los colores.
var shape_seed: int = 1

## Cuánta gente lleva (para los tests).
var _people: int = 0


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if length < BeachCrowd.BOAT_MIN or length > BeachCrowd.BOAT_MAX:
		errors.append("un barco con gente tiene que medir entre %d y %d m (dice %s)" % [
			BeachCrowd.BOAT_MIN, BeachCrowd.BOAT_MAX, length])
		length = clampf(length, BeachCrowd.BOAT_MIN, BeachCrowd.BOAT_MAX)


func finish(course: Course) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape_seed, roundi(x * 10.0), roundi(z * 10.0)])
	# El bote tiene el largo en su Z y la gente mira a su -X.
	_people = CrowdDirector.of(course).add_boat(Vector3(x, 0.0, z), deg_to_rad(angle) + PI * 0.5, length, rng)
