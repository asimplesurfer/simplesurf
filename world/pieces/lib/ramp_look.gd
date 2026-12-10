class_name RampLook
extends RefCounted
## Cómo se ve una rampa (pieza "ramp") según el ambiente del mapa. Lo que
## hace la rampa (llevar al surfista, lanzarlo, flotar) está en RampPiece y
## es igual en todos los ambientes: acá solo se elige el modelo.
##
## Hoy hay un solo aspecto, el de hielo (una cuña de hielo que flota), y los
## demás ambientes lo usan también.
##
## Para sumar otro (una rampa de madera para el mar, de troncos para el río):
## 1. Un modelo por tamaño (0 chica, 1 normal, 2 grande) con la pista igual a
##    la del juego (RampPiece.SIZES y RampPiece.deck_local: el script de
##    tools/models/ramp.py es el ejemplo; el origen al nivel del agua, la
##    entrada en +Z y la salida en -Z).
## 2. Una línea en LOOKS (agua del mapa -> nombre) y su caso en `make`.

## El aspecto de cada ambiente (TrackMap.water). El que no está usa DEFAULT.
const LOOKS := {
	WaterPalette.ICE: "ice",
}
const DEFAULT := "ice"


## El nombre del aspecto para un mapa con esa agua.
static func look_for(water: String) -> String:
	return LOOKS.get(water, DEFAULT)


## El modelo de la rampa de ese tamaño para un mapa con esa agua, listo para
## poner (sin contorno: regla de los mapas).
static func make(water: String, level: int) -> Node3D:
	match look_for(water):
		_:
			# Hielo (tools/models/ramp.py).
			return IceModels.instance("ramp_%d" % level)
