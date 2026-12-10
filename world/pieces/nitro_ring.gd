class_name NitroRingPiece
extends MapPiece
## Un círculo de nitro puesto a mano en el mapa: siempre sale en ese lugar. En
## el editor se pone con un clic y se arrastra para moverlo, uno por uno.
##
## Mira solo hacia donde va la carrera en ese lugar (de la pista o del camino
## alternativo por el que pasa). Lo arma CourseObstacles junto con los que el
## mapa reparte al azar (`ring_count`, que el editor deja en 0 cuando se pasan
## al mapa): así todos los círculos son iguales para el juego (nitro,
## motivación, los bots que los buscan, los arcos que se chocan).

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry). Las opciones
## de "look" salen de RingLook.NAMES (ver editor_entry, más abajo).
const EDITOR := {
	"name": "Aro de nitro", "place": "point",
	"hint": "Clic sobre la pista para poner un aro de nitro. Arrastralo para moverlo; mira solo hacia donde va la carrera.",
	"fields": {"look": {"label": "Cómo se ve", "kind": "choice"}},
}

## Centro del círculo (al nivel del agua).
var x: float = 0.0
var z: float = 0.0
## Diseño: uno de RingLook.NAMES (delfines, arcos; en los mapas de hielo,
## pingüinos y arcos de hielo) o "" (automático: el que le toca en el reparto
## del mapa, de los de su ambiente, y entra ahí; ver CourseObstacles).
var look: String = ""


## Un diseño que no existe (mal escrito) es un error del mapa.
func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if look != "" and not RingLook.NAMES.has(look):
		errors.append("%s: diseño desconocido \"%s\" (son %s)" % [type, look, ", ".join(RingLook.NAMES.keys())])


func prepare(course: Course) -> void:
	course.register("nitro_ring", self)


## Tiene que estar sobre la pista (o un camino alternativo): afuera nadie pasa.
func check(track: TrackSpace, half_width: float) -> String:
	if absf(track.lateral_of(Vector3(x, 0.0, z))) > half_width:
		return "un aro de nitro quedó fuera de la pista cerca de (%d, %d)" % [roundi(x), roundi(z)]
	return ""


## Para el editor: las opciones de "Cómo se ve" (automático y cada diseño, con
## su nombre descriptivo: RingLook.DESCRIPTIONS),
## cuánto ocupa cada diseño de costado (m desde el centro, RingLook.HALF_WIDTH),
## para dibujarlo a escala, y cuáles son de los mapas de hielo ("ice_looks":
## los demás son de los mapas de mar y de río; en automático cada mapa usa
## los suyos). Salen del juego: un diseño nuevo aparece solo.
func editor_entry() -> Dictionary:
	var entry := super()
	var options := [["", "Automático"]]
	for id in RingLook.NAMES:
		# Lo que se ve, en palabras; mientras el juego muestra los carteles, con
		# el nombre del cartel al lado (así se los reconoce en el juego).
		var text: String = RingLook.DESCRIPTIONS.get(id, RingLook.NAMES[id])
		if RingLook.SHOW_LABELS:
			text += " (%s)" % RingLook.NAMES[id]
		options.append([id, text])
	for row in entry.params:
		if row[0] == "look":
			row.append(options)
	entry["looks"] = RingLook.HALF_WIDTH.duplicate()
	entry["ice_looks"] = RingLook.ICE.duplicate()
	return entry
