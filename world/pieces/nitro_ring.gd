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
## Diseño: "" es el aro celeste; si no, uno de RingLook.NAMES (delfines, arcos).
var look: String = ""


## Un diseño que no existe (mal escrito) es un error del mapa.
func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if look != "" and not RingLook.NAMES.has(look):
		errors.append("%s: diseño desconocido \"%s\" (son %s)" % [type, look, ", ".join(RingLook.NAMES.keys())])


func prepare(course: Course) -> void:
	course.register("nitro_ring", self)


## Para el editor: las opciones de "Cómo se ve" (el aro celeste y cada diseño)
## y cuánto ocupa cada uno de costado (m desde el centro), para dibujarlo a
## escala. Salen del juego: un diseño nuevo aparece solo en el editor.
func editor_entry() -> Dictionary:
	var entry := super()
	var options := [["", "Aro celeste"]]
	var plain := NitroRing.new()
	var sizes := {"": plain.radius}
	plain.free()
	for id in RingLook.NAMES:
		options.append([id, RingLook.NAMES[id]])
		sizes[id] = look_half_width(id)
	for row in entry.params:
		if row[0] == "look":
			row.append(options)
	entry["looks"] = sizes
	return entry


## Hasta dónde llega de costado el diseño `id` (m desde el centro): lo que se
## choca de un arco, o la punta de los saltos de los delfines.
static func look_half_width(id: String) -> float:
	var l := RingLook.make(id)
	if l == null:
		return 0.0
	l.build()
	l._finish_solids()
	var w := l.solid_half_width
	if l is RingDolphinLook:
		w = RingDolphinLook.SPAN
	l.free()
	return snappedf(w, 0.1)


## Tiene que estar sobre la pista (o un camino alternativo): afuera nadie pasa.
func check(track: TrackSpace, half_width: float) -> String:
	if absf(track.lateral_of(Vector3(x, 0.0, z))) > half_width:
		return "un aro de nitro quedó fuera de la pista cerca de (%d, %d)" % [roundi(x), roundi(z)]
	return ""
