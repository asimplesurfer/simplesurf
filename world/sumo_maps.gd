class_name SumoMaps
extends RefCounted
## Los mapas del modo sumo: la lista (SumoWorld los arma). Va aparte y sin
## depender de nada, como TrickMaps: GameSettings, que carga antes que todo lo
## demás, necesita saber cuántos hay.
##
## Cada mapa es una entrada de MAPS: agregar uno = agregar una entrada (y, si
## trae algo nuevo, armarlo en SumoWorld._build_map).

## Surfistas en el corral: de 2 a 8 (personas más bots).
const MIN_RIDERS := 2
const MAX_RIDERS := 8
## Rondas que hay que ganar para llevarse la partida.
const WINS := 3

## id: nombre interno. name: el del menú. rock: radio (m) de la roca del medio
## (0 = no hay). twist: cuánto giran los surfistas en la salida respecto de
## mirar al centro (rad): con algo en el medio salen en remolino, no de frente.
const MAPS: Array[Dictionary] = [
	{"id": "mar", "name": "Mar abierto", "rock": 0.0, "twist": 0.3},
	{"id": "islote", "name": "El islote", "rock": 4.5, "twist": 0.95},
]


static func names() -> Array[String]:
	var out: Array[String] = []
	for m in MAPS:
		out.append(String(m.name))
	return out


static func map_for(index: int) -> Dictionary:
	return MAPS[clampi(index, 0, MAPS.size() - 1)]


## Radio del corral al empezar la ronda (m), según cuántos surfistas hay y el
## mapa: con más gente, más lugar; con una roca en el medio, lo que ocupa.
static func start_radius(riders: int, map: Dictionary) -> float:
	return 15.0 + 1.0 * clampi(riders, MIN_RIDERS, MAX_RIDERS) + float(map.get("rock", 0.0)) * 0.8
