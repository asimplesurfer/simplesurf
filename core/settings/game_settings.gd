class_name GameSettings
extends RefCounted
## Preferencias del jugador (las elige en el menú y se guardan para la próxima
## vez). Lo propio de cada partida (modo, mapa, clima, corredores) va en su
## RaceConfig, que se arma con estas opciones al empezar.

enum JumpMode { CHARGE, TAP }
## WAVES: la altura la dan las olas (A en el agua: saltito; A en la ola: "pop").
## FREE: A salta alto en cualquier lado (como antes).
enum JumpStyle { WAVES, FREE }
## SURGES: olas grandes que aparecen solas (casi siempre vienen de frente).
## CONSTANT_LEFT: una ola constante a la izquierda (lado de afuera de la pista).
enum WaveMode { SURGES, CONSTANT_LEFT }
const WAVE_MODE_NAMES := ["grandes que aparecen", "constante a la izquierda"]
## Clima: sol o tormenta eléctrica (cielo gris, rayos, mar picado).
enum Weather { SUNNY, STORM }
const WEATHER_NAMES := ["soleado", "tormenta"]
## Hora del día de la partida: cambia el cielo, la luz y el mar (ver DayTime).
enum TimeOfDay { DAY, SUNSET, NIGHT }
const TIME_NAMES := ["día", "atardecer", "noche"]

## Los modos de juego, en el orden del menú principal. SOLO: los que juega
## una sola persona (no preguntan cuántos juegan).
## ONLINE: carreras contra gente de otras compus (ver ONLINE.md); una
## persona por compu. TUTORIAL: aprender a correr con el Viejo Lobo (ver
## TutorialDirector).
enum GameMode { RACE, TIME_TRIAL, TRICKS, SUMO, FREE, ONLINE, TUTORIAL }
const MODE_NAMES := ["Carrera", "Contrarreloj", "Trucos", "Sumo", "Libre", "Online", "Tutorial"]
const MODE_TEXTS := [
	"Corré contra bots o contra tus amigos.",
	"Vos solo contra tu mejor tiempo.",
	"Sumá puntos con trucos antes de que se acabe el tiempo.",
	"Sacá a los demás del corral.",
	"Paseá y practicá sin apuro.",
	"Corré contra gente de otras compus: armá una partida o unite a una.",
	"Aprendé a correr con el Viejo Lobo: todo lo de las carreras, jugando.",
]
const MODE_SOLO := [false, true, true, false, false, true, true]
## Lo más que se puede elegir de vueltas en una carrera.
const MAX_LAPS := 30

const PATH := "user://settings.cfg"
const JUMP_MODE_NAMES := ["mantener para cargar", "tocar para saltar"]

## CHARGE: mantener carga el salto (salta solo al llegar al máximo).
## TAP: tocar salta enseguida, con una altura fija.
## Por ahora el salto es solo "tocar para saltar" (el cargado queda en el código
## para probarlo más adelante; no se carga de la configuración guardada).
static var jump_mode: JumpMode = JumpMode.TAP
static var jump_style: JumpStyle = JumpStyle.WAVES
static var wave_mode: WaveMode = WaveMode.SURGES
## El mapa elegido: su lugar en la lista de mapas de hoy (TrackMap.all()).
## Sirve mientras el juego está abierto; se guarda por nombre y número (ver
## save_settings), así sacar o reordenar mapas no cambia el elegido.
static var track_layout: int = TrackMap.default_index()
static var weather: Weather = Weather.SUNNY
static var time_of_day: TimeOfDay = TimeOfDay.DAY
## El modo elegido en el menú principal.
static var game_mode: GameMode = GameMode.RACE
## Vueltas de la carrera: 0 = las del mapa (cada mapa dice las suyas); si no,
## las que se eligieron para el mapa de ahora (al cambiar de mapa vuelve a 0).
static var race_laps: int = 0
## Modo libre: en el mar abierto (true) o adentro del mapa elegido.
static var free_open_sea: bool = true
## Cuántas personas juegan (pantalla dividida). Se elige en el menú (y en el
## modo libre, con las teclas 1 / 2).
static var player_count: int = 1
## Bots en la carrera (0 a 3) y su dificultad (0 Fácil, 1 Normal, 2 Difícil).
static var bot_count: int = 1
static var bot_level: int = 1
## Canciones del juego (assets/audio). La música elegida: una canción en bucle
## (su índice) o MUSIC_SHUFFLE = todas, una distinta cuando termina la anterior.
const SONG_NAMES := ["Simple Surf", "King of the Tide"]
const SONG_PATHS := ["res://assets/audio/simple_surf.ogg", "res://assets/audio/king_of_the_tide.ogg"]
const MUSIC_SHUFFLE := 2
static var music_choice: int = MUSIC_SHUFFLE
## Volúmenes (0..1) de la música y de los efectos (menú de pausa).
static var music_volume: float = 1.0
static var sfx_volume: float = 1.0
## Modo libre: nivel de las olas (0 = sin olas grandes .. SANDBOX_WAVE_LEVELS =
## como en una carrera). Se recuerda mientras el juego está abierto.
const SANDBOX_WAVE_LEVELS := 5
static var sandbox_wave_level: int = 3
## Modo trucos: el mapa elegido (su lugar en TrickMaps.MAPS) y cuánto dura la
## partida (su lugar en TRICK_TIMES).
const TRICK_TIMES: Array[int] = [60, 120, 180, 300]
const TRICK_TIME_NAMES := ["1 minuto", "2 minutos", "3 minutos", "5 minutos"]
static var trick_map: int = 0
static var trick_time: int = 1
## Modo sumo: el mapa elegido (su lugar en SumoMaps.MAPS) y cuántos surfistas
## hay en el corral en total (personas más bots).
static var sumo_map: int = 0
static var sumo_riders: int = 4
## La demo siempre es igual: dos bots en Imposible, en Tropical con tormenta
## (ver RaceConfig.demo; el modo de la partida va en su RaceConfig, no acá).
const DEMO_MAP := "tropical"
const DEMO_WEATHER := Weather.STORM
const DEMO_BOTS := 2
const DEMO_LEVEL := 4
## La carrera de las fotos de los menús (ver RaceConfig.menu_backdrop).
const BACKDROP_BOTS := 3
const BACKDROP_LEVEL := 2
## Personaje de cada jugador (índice -> CharacterData): con el que juega.
static var characters: Dictionary = {}
## El surfista que armó cada jugador a su gusto (índice -> Dictionary, ver
## CharacterData.to_dict). Se guarda aparte: si un día juega con uno de los
## surfistas armados, el suyo no se pierde.
static var own_characters: Dictionary = {}
## Online: el nombre con que te ven los demás ("" = todavía no lo eligió) y
## si la partida que armás aparece en la lista (si no, solo con el código).
static var online_name: String = ""
static var online_open: bool = true
## La versión del agua (su lugar en WaterLooks.LOOKS). Se cambia jugando con la
## tecla N: es una prueba para elegir una.
static var water_look: int = WaterLooks.DEFAULT
## Ya hizo (o salteó) el tutorial: no se abre solo al entrar al juego.
static var tutorial_done: bool = false
static var _loaded: bool = false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		player_count = clampi(int(cfg.get_value("gameplay", "player_count", 1)), 1, InputSetup.MAX_PLAYERS)
		# Se juega siempre con el salto de olas (saltito + pop): ya no se elige.
		jump_style = JumpStyle.WAVES
		# El mapa va por nombre y número. Antes iba solo "track_layout" (el
		# lugar en la lista, que era igual al número).
		var map_id := str(cfg.get_value("gameplay", "map", ""))
		var map_order := int(cfg.get_value("gameplay", "map_order", cfg.get_value("gameplay", "track_layout", -1)))
		track_layout = TrackMap.find(map_id, map_order)
		weather = clampi(int(cfg.get_value("gameplay", "weather", Weather.SUNNY)), 0, WEATHER_NAMES.size() - 1) as Weather
		time_of_day = clampi(int(cfg.get_value("gameplay", "time_of_day", TimeOfDay.DAY)), 0, TIME_NAMES.size() - 1) as TimeOfDay
		wave_mode = clampi(int(cfg.get_value("gameplay", "wave_mode", WaveMode.SURGES)), 0, 1) as WaveMode
		bot_count = clampi(int(cfg.get_value("gameplay", "bot_count", 1)), 0, TrackMap.MAX_BOTS)
		bot_level = clampi(int(cfg.get_value("gameplay", "bot_level", 1)), 0, AIDifficulty.MIXED)
		game_mode = clampi(int(cfg.get_value("gameplay", "mode", GameMode.RACE)), 0, MODE_NAMES.size() - 1) as GameMode
		race_laps = clampi(int(cfg.get_value("gameplay", "laps", 0)), 0, MAX_LAPS)
		free_open_sea = bool(cfg.get_value("gameplay", "free_open_sea", true))
		trick_map = clampi(int(cfg.get_value("tricks", "map", 0)), 0, TrickMaps.MAPS.size() - 1)
		trick_time = clampi(int(cfg.get_value("tricks", "time", 1)), 0, TRICK_TIMES.size() - 1)
		sumo_map = clampi(int(cfg.get_value("sumo", "map", 0)), 0, SumoMaps.MAPS.size() - 1)
		sumo_riders = clampi(int(cfg.get_value("sumo", "riders", 4)), SumoMaps.MIN_RIDERS, SumoMaps.MAX_RIDERS)
		music_choice = clampi(int(cfg.get_value("audio", "music", MUSIC_SHUFFLE)), 0, MUSIC_SHUFFLE)
		water_look = WaterLooks.index_of(str(cfg.get_value("video", "water", "")))
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", 1.0)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)
		online_name = str(cfg.get_value("online", "name", ""))
		online_open = bool(cfg.get_value("online", "open", true))
		tutorial_done = bool(cfg.get_value("progress", "tutorial_done", false))
		for i in InputSetup.MAX_PLAYERS:
			var key := "player_%d" % i
			if not cfg.has_section_key("characters", key):
				continue
			var d: Variant = cfg.get_value("characters", key)
			if d is Dictionary:
				characters[i] = CharacterData.from_dict(d)
			var own: Variant = cfg.get_value("characters", "own_%d" % i, null)
			if own is Dictionary:
				own_characters[i] = CharacterData.from_dict(own).to_dict()


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("gameplay", "jump_mode", jump_mode)
	cfg.set_value("gameplay", "player_count", player_count)
	cfg.set_value("gameplay", "jump_style", jump_style)
	cfg.set_value("gameplay", "wave_mode", wave_mode)
	var map := TrackMap.for_layout(track_layout)
	cfg.set_value("gameplay", "map", map.id)
	cfg.set_value("gameplay", "map_order", map.order)
	if cfg.has_section_key("gameplay", "track_layout"):
		cfg.erase_section_key("gameplay", "track_layout")
	cfg.set_value("gameplay", "weather", weather)
	cfg.set_value("gameplay", "time_of_day", time_of_day)
	cfg.set_value("gameplay", "bot_count", bot_count)
	cfg.set_value("gameplay", "bot_level", bot_level)
	cfg.set_value("gameplay", "mode", game_mode)
	cfg.set_value("gameplay", "laps", race_laps)
	cfg.set_value("gameplay", "free_open_sea", free_open_sea)
	cfg.set_value("tricks", "map", trick_map)
	cfg.set_value("tricks", "time", trick_time)
	cfg.set_value("sumo", "map", sumo_map)
	cfg.set_value("sumo", "riders", sumo_riders)
	cfg.set_value("audio", "music", music_choice)
	cfg.set_value("video", "water", WaterLooks.name_of(water_look))
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("online", "name", online_name)
	cfg.set_value("online", "open", online_open)
	cfg.set_value("progress", "tutorial_done", tutorial_done)
	for i in characters:
		cfg.set_value("characters", "player_%d" % i, (characters[i] as CharacterData).to_dict())
	for i in own_characters:
		cfg.set_value("characters", "own_%d" % i, own_characters[i])
	cfg.save(PATH)


## Nombres para el menú: cada canción y "Aleatoria".
static func music_names() -> Array:
	var names: Array = SONG_NAMES.duplicate()
	names.append("Aleatoria")
	return names


static func toggle_jump_mode() -> void:
	jump_mode = JumpMode.TAP if jump_mode == JumpMode.CHARGE else JumpMode.CHARGE
	save_settings()


static func jump_mode_name() -> String:
	return JUMP_MODE_NAMES[jump_mode]


## Personaje guardado del jugador (o uno por defecto).
static func character_for(player_index: int) -> CharacterData:
	if not characters.has(player_index):
		characters[player_index] = CharacterData.default_for_player(player_index)
	return characters[player_index]


## El surfista que el jugador armó a su gusto (si nunca armó uno, con el que
## viene jugando).
static func own_character_for(player_index: int) -> Dictionary:
	if not own_characters.has(player_index):
		own_characters[player_index] = character_for(player_index).to_dict()
	return own_characters[player_index]


static func jump_style_name() -> String:
	return "olas (saltito + pop en la ola)" if jump_style == JumpStyle.WAVES else "libre"


static func toggle_wave_mode() -> void:
	wave_mode = WaveMode.CONSTANT_LEFT if wave_mode == WaveMode.SURGES else WaveMode.SURGES
	save_settings()


static func wave_mode_name() -> String:
	return WAVE_MODE_NAMES[wave_mode]


static func toggle_track_layout() -> void:
	set_track_layout((track_layout + 1) % TrackMap.count())


## Elige el mapa número `layout` (su lugar en la lista de mapas). Las vueltas
## vuelven a ser las de ese mapa.
static func set_track_layout(layout: int) -> void:
	layout = clampi(layout, 0, TrackMap.count() - 1)
	if layout != track_layout:
		race_laps = 0
	track_layout = layout
	save_settings()


static func track_layout_name() -> String:
	return TrackMap.for_layout(track_layout).name


## Nombres de todos los mapas (para el menú), en orden.
static func track_layout_names() -> Array[String]:
	return TrackMap.names()


## Segundos que dura una partida del modo trucos (según lo elegido).
static func trick_seconds() -> int:
	return TRICK_TIMES[clampi(trick_time, 0, TRICK_TIMES.size() - 1)]


## Vueltas de la carrera según el mapa (cada mapa dice las suyas).
static func laps_for(layout: int) -> int:
	return TrackMap.for_layout(layout).laps


## Vueltas de una carrera en el mapa elegido: las que se eligieron o, si no se
## tocó, las del mapa.
static func race_laps_now() -> int:
	return race_laps if race_laps > 0 else laps_for(track_layout)


## Elige cuántas vueltas tiene la carrera (las del mapa se guardan como 0:
## así siguen al mapa si un día cambia las suyas).
static func set_race_laps(laps: int) -> void:
	laps = clampi(laps, 1, MAX_LAPS)
	race_laps = 0 if laps == laps_for(track_layout) else laps


## true si ese modo lo juega una sola persona.
static func mode_is_solo(mode: int = -1) -> bool:
	return MODE_SOLO[game_mode if mode < 0 else mode]


## Cuántas personas juegan el modo elegido (una sola en los modos de uno).
static func people() -> int:
	return 1 if mode_is_solo() else player_count


## Cuántos bots se pueden poner en ese mapa como máximo.
static func max_bots_for(layout: int) -> int:
	return TrackMap.for_layout(layout).max_bots

