class_name CalmZonePiece
extends MapPiece
## Zona sin olas: adentro de la figura no nacen olas grandes, y las que llegan
## de afuera se van achicando al acercarse (en los últimos `fade` metros antes
## del borde) hasta apagarse. Es lo mismo que pasa alrededor de la tribuna y en
## el hueco de un arco que se choca (ver Water.add_calm y Course.calm_zones),
## pero con la figura que quiera quien arma el mapa.
##
## En el juego no se ve nada: solo cambia el agua (la física, el dibujo de las
## olas y lo que miran los bots, porque todos leen la misma máscara).

const REQUIRED := ["shape"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Zona sin olas", "place": "shape", "zone": true, "what": "una zona sin olas",
	"hint": "Clic pone un punto y arrastrar hace curva; cerrala tocando el primer punto. Adentro no nacen olas, y las que llegan se van achicando antes del borde.",
}

## Figura de la zona: [[x, z], ...] (puntos y manijas, como una isla).
var shape: Array = []
## Franja donde se achican las olas que llegan (m)
var fade: float = 15.0

## La franja más angosta que se acepta (m): más angosta, el agua sube de golpe
## al salir de la zona y hace de rampa (saltos gigantes).
const MIN_FADE := 4.0

var _outline := PackedVector2Array()


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if fade < MIN_FADE:
		errors.append("%s: la franja donde se achican las olas tiene que ser de %d m o más (dice %s)" % [type, int(MIN_FADE), fade])
		fade = MIN_FADE


## Se anota como zona sin olas: Course la suma al agua junto con la tierra
## (Water.add_calm), antes de armar la máscara una sola vez.
func prepare(course: Course) -> void:
	var bez := BezierShape.parse(shape)
	if not bez.is_valid():
		return
	_outline = bez.polygon(4.0)
	course.register("calm", self)


## La figura de la zona, vista desde arriba.
func outline() -> PackedVector2Array:
	return _outline


## true si (x, z) está adentro de la zona (sin olas).
func covers(x: float, z: float) -> bool:
	return _outline.size() >= 3 and Geometry2D.is_point_in_polygon(Vector2(x, z), _outline)
