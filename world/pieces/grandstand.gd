class_name GrandstandPiece
extends MapPiece
## Una tribuna con público puesta a mano en el mapa: gradas de madera sobre
## pilotes, con techo de paja y banderas. Se puede alargar: más larga, más
## gente. Las olas grandes se apagan antes de llegar (como en la automática).
##
## El juego pone una sola cerca de la largada si el mapa no dice otra cosa
## (`auto_crowd`, ver CrowdDirector); el editor la pasa al mapa como esta pieza.

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Tribuna", "place": "point",
	"hint": "Clic para poner una tribuna con público. Arrastrala para moverla; el puntito de la punta la gira y la alarga.",
	"fields": {
		"angle": "Ángulo (°)", "length": "Largo (m)",
		"shape_seed": {"label": "Gente y colores", "kind": "variant"},
	},
}

var x: float = 0.0
var z: float = 0.0
## Hacia dónde mira (grados): con 0, el largo va en X y la gente mira a +Z.
var angle: float = 0.0
## Largo de las gradas (m).
var length: float = BeachCrowd.STAND_LENGTH
## Semilla de la gente y los colores.
var shape_seed: int = 1

## Cuánta gente quedó en las gradas (para los tests).
var _people: int = 0


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if length < BeachCrowd.STAND_MIN or length > BeachCrowd.STAND_MAX:
		errors.append("una tribuna tiene que medir entre %d y %d m (dice %s)" % [
			BeachCrowd.STAND_MIN, BeachCrowd.STAND_MAX, length])
		length = clampf(length, BeachCrowd.STAND_MIN, BeachCrowd.STAND_MAX)


## Se arma al final (con el agua ya lista, para apagarle las olas).
func finish(course: Course) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape_seed, roundi(x * 10.0), roundi(z * 10.0)])
	_people = CrowdDirector.of(course).add_grandstand(Vector3(x, 0.0, z), deg_to_rad(angle), length, rng)
