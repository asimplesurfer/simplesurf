class_name MenuPhotos
extends RefCounted
## Las fotos de los menús: los mapas desde el aire, el clima, la hora y los
## modos de juego. Son imágenes guardadas en assets/menu (las saca del juego
## tools/shot_menu_photos.gd), así el menú no tiene que armar ningún mapa para
## mostrarlas. Si falta una (un mapa nuevo al que todavía no se le sacó la
## foto), devuelven null y el menú dibuja el recorrido (RouteSketch).

const FOLDER := "res://assets/menu/"
const WEATHER := ["sunny", "storm"]
const TIMES := ["sunny", "sunset", "night"]
const MODES := ["race", "time_trial", "tricks", "sumo", "free"]
## El mar abierto del modo libre.
const OPEN_SEA := "maps/_mar"

static var _cache: Dictionary = {}


## La foto `file` (sin la extensión), o null si no está.
static func photo(file: String) -> Texture2D:
	if not _cache.has(file):
		var path := FOLDER + file + ".jpg"
		_cache[file] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _cache[file]


## El mapa de carrera con ese nombre interno (TrackMap.id).
static func map(id: String) -> Texture2D:
	return photo("maps/" + id)


static func open_sea() -> Texture2D:
	return photo(OPEN_SEA)


static func sumo_map(id: String) -> Texture2D:
	return photo("sumo/" + id)


static func trick_map(id: String) -> Texture2D:
	return photo("tricks/" + id)


static func weather(index: int) -> Texture2D:
	return photo("ambience/" + WEATHER[clampi(index, 0, WEATHER.size() - 1)])


static func time(index: int) -> Texture2D:
	return photo("ambience/" + TIMES[clampi(index, 0, TIMES.size() - 1)])


static func mode(index: int) -> Texture2D:
	return photo("modes/" + MODES[clampi(index, 0, MODES.size() - 1)])
