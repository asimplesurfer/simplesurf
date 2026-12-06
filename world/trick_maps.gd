class_name TrickMaps
extends RefCounted
## Los mapas del modo trucos: la lista (TrickWorld los arma). Va aparte y sin
## depender de nada: GameSettings, que carga antes que todo lo demás, necesita
## saber cuántos hay, y TrickWorld depende de media partida (el público, la
## sesión...).
##
## Cada mapa es una entrada de MAPS: agregar uno = agregar una entrada (y, si
## trae algo nuevo, armarlo en TrickWorld._build_map).

## id: nombre interno (con él se guardan los récords). radius: radio de la
## isla (m).
const MAPS: Array[Dictionary] = [
	{"id": "isla", "name": "Isla", "radius": 95.0},
]


static func names() -> Array[String]:
	var out: Array[String] = []
	for m in MAPS:
		out.append(String(m.name))
	return out


static func map_for(index: int) -> Dictionary:
	return MAPS[clampi(index, 0, MAPS.size() - 1)]
