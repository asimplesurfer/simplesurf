class_name RaceConfig
extends Resource
## Configuración de una partida: modo, mapa, clima, vueltas y corredores.
## La arma el menú y se la pasa a la escena (GameSession.launch); reiniciar es
## abrir la escena otra vez con la misma configuración. No depende de nada
## global mientras dura la partida.

## RACE: carrera normal. DEMO: carrera de bots que arranca sola desde el menú
## (cualquier tecla vuelve). SANDBOX: modo libre (mar abierto). TIME_TRIAL:
## contrarreloj (solo J1 contra su fantasma, con las mismas olas siempre).
## EXPLORE: modo libre dentro del mapa elegido (sin bots, sin carrera; ver
## ExploreMode). TRICKS: modo trucos (puntos por trucos contra reloj, ver
## TrickAttack). SUMO: modo sumo (sacar a los demás de un corral de boyas, por
## rondas; ver SumoMatch).
enum Mode { RACE, DEMO, SANDBOX, TIME_TRIAL, EXPLORE, TRICKS, SUMO }

@export var mode: Mode = Mode.RACE
## El mapa: su lugar en la lista de mapas (TrackMap.for_layout).
@export var layout: int = 0
@export var weather: GameSettings.Weather = GameSettings.Weather.SUNNY
@export var time_of_day: GameSettings.TimeOfDay = GameSettings.TimeOfDay.DAY
@export var laps: int = 5
@export var slots: Array[RacerSlot] = []
## Modo trucos: el mapa (su lugar en TrickMaps.MAPS) y cuánto dura (s).
@export var trick_map: int = 0
@export var trick_seconds: int = 120
## Modo sumo: el mapa (su lugar en SumoMaps.MAPS) y cuántas rondas hay que
## ganar para llevarse la partida.
@export var sumo_map: int = 0
@export var sumo_wins: int = 3
## Una partida para mirar, sin nadie jugando (las fotos de los menús: ver
## tools/shot_menu_photos.gd): sin cuenta regresiva, sin sonido, sin teclas y
## sin final.
@export var backdrop: bool = false

## Un mapa que no está en la lista del juego: el que se está probando desde el
## editor de mapas (ver MapEditor). Si está, la pista es esta y no `layout`.
var custom_map: TrackMap


## true si es una prueba de un mapa desde el editor (ver `map_test`).
func is_map_test() -> bool:
	return custom_map != null


## Una carrera para probar `map` desde el editor de mapas: las personas (J1
## si no se dice) y, con `with_bots`, los bots elegidos en el menú (uno por lo
## menos, y nunca más de los que entran en el mapa). Con el clima y la hora
## del menú y las vueltas del mapa. No toca nada guardado.
static func map_test(map: TrackMap, with_bots: bool, people: int = 1) -> RaceConfig:
	var bots := mini(maxi(GameSettings.bot_count, 1), map.max_bots) if with_bots else 0
	var config := create(people, bots, GameSettings.bot_level)
	config.custom_map = map
	config.laps = maxi(map.laps, 1)
	return config


## Una configuración nueva arranca con el mapa y el clima elegidos en el menú.
func _init() -> void:
	layout = GameSettings.track_layout
	weather = GameSettings.weather
	time_of_day = GameSettings.time_of_day


## `player_count` humanos (con sus personajes guardados) y `bot_count` bots.
static func create(player_count: int, bot_count: int, bot_level: int) -> RaceConfig:
	var config := RaceConfig.new()
	config.layout = GameSettings.track_layout
	config.weather = GameSettings.weather
	config.time_of_day = GameSettings.time_of_day
	config.laps = GameSettings.laps_for(config.layout)
	for i in player_count:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.HUMAN
		slot.player_index = i
		slot.display_name = "J%d" % (i + 1)
		slot.character = GameSettings.character_for(i)
		config.slots.append(slot)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var styles := bot_styles(config.slots, bot_count, rng)
	# Mezclados: cada bot con su dificultad (y se ve en su nombre).
	var mixed := bot_level == AIDifficulty.MIXED
	var levels: Array[int] = []
	if mixed:
		levels = AIDifficulty.mixed_levels(bot_count, rng)
	# Estilos que ya tiene alguien: si un bot tiene que repetir uno (hay más
	# corredores que estilos), lo repite con otros colores (nunca igual a una
	# persona ni a otro bot).
	var used := {}
	for slot in config.slots:
		var st := style_of((slot as RacerSlot).character)
		if st >= 0:
			used[st] = true
	for i in bot_count:
		var slot := RacerSlot.new()
		slot.kind = RacerSlot.Kind.BOT
		slot.player_index = -1
		slot.display_name = "Bot %d" % (i + 1)
		var style := styles[i % styles.size()] if not styles.is_empty() else -1
		if style >= 0:
			slot.character = CharacterData.new()
			slot.character.apply_preset(style)
			if used.has(style):
				recolor(slot.character, rng)
			used[style] = true
		else:
			slot.character = CharacterData.random(rng)
		slot.difficulty = AIDifficulty.preset(levels[i] if mixed else bot_level)
		if mixed:
			slot.display_name += " (%s)" % slot.difficulty.display_name
		config.slots.append(slot)
	return config


## Estilos armados para los bots: sin repetir, y sin el que ya tiene alguna
## persona (si alcanzan; si no, se repiten los que usan las personas antes que
## quedarse sin estilo). En orden al azar.
static func bot_styles(humans: Array, count: int, rng: RandomNumberGenerator) -> Array[int]:
	var taken := {}
	for slot in humans:
		var style := style_of((slot as RacerSlot).character)
		if style >= 0:
			taken[style] = true
	var free: Array[int] = []
	var used: Array[int] = []
	for i in CharacterData.PRESET_NAMES.size():
		if taken.has(i):
			used.append(i)
		else:
			free.append(i)
	_shuffle(free, rng)
	_shuffle(used, rng)
	free.append_array(used)
	return free.slice(0, mini(count, free.size()))


## Lo que hace reconocible un estilo (la forma, no los colores): un estilo
## con otros colores o algún detalle cambiado sigue siendo ese estilo.
const STYLE_KEYS := ["hair", "hat", "glasses", "head", "top", "bottom", "neck", "extra", "shorts_pattern",
	"board_design"]
## Cuántas de esas tienen que coincidir (además del pelo).
const STYLE_MATCH := 7


## Qué estilo armado es el personaje (-1 si está armado a gusto): el mismo,
## o uno que se le parece mucho (mismo pelo y casi todo lo demás igual; por
## ejemplo, el Rasta con el short de otro color).
static func style_of(character: CharacterData) -> int:
	if character == null:
		return -1
	var mine := character.to_dict()
	var best := -1
	var best_score := 0
	for i in CharacterData.PRESET_NAMES.size():
		var p := CharacterData.new()
		p.apply_preset(i)
		var theirs := p.to_dict()
		if theirs == mine:
			return i
		if theirs.get("hair") != mine.get("hair"):
			continue
		var score := 0
		for k in STYLE_KEYS:
			if theirs.get(k) == mine.get(k):
				score += 1
		if score >= STYLE_MATCH and score > best_score:
			best = i
			best_score = score
	return best


## Otros colores (pelo, ropa, tabla) para un estilo repetido.
static func recolor(c: CharacterData, rng: RandomNumberGenerator) -> void:
	for key in ["hair_color", "shorts", "shorts_pattern_color", "top_color", "hat_color", "board",
			"board_design_color"]:
		if not CharacterData.FIELDS.has(key):
			continue
		var field: Array = CharacterData.FIELDS[key]
		var count: int = (field[1] as Array).size()
		var now: int = c.get(field[0])
		c.set(field[0], (now + rng.randi_range(1, maxi(count - 1, 1))) % count)


static func _shuffle(list: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := list[i]
		list[i] = list[j]
		list[j] = t


## Demo: la misma carrera que está armada en el menú, pero todos bots:
## un bot por cada jugador y bot elegidos (mínimo 2), en la dificultad elegida.
## Ej.: 1 jugador + 1 bot -> 1 vs 1 de bots; 1 jugador + 3 bots -> 4 bots.
static func demo() -> RaceConfig:
	var config := create(0, GameSettings.DEMO_BOTS, GameSettings.DEMO_LEVEL)
	config.mode = Mode.DEMO
	config.layout = TrackMap.find(GameSettings.DEMO_MAP)
	config.weather = GameSettings.DEMO_WEATHER
	config.time_of_day = GameSettings.TimeOfDay.DAY
	config.laps = GameSettings.laps_for(config.layout)
	return config


## Una carrera para mirar (las fotos de los menús): bots solos en el mapa de
## la demo, de día y con sol, que no termina nunca (ver `backdrop`).
static func menu_backdrop() -> RaceConfig:
	var config := create(0, GameSettings.BACKDROP_BOTS, GameSettings.BACKDROP_LEVEL)
	config.mode = Mode.DEMO
	config.backdrop = true
	config.layout = TrackMap.find(GameSettings.DEMO_MAP)
	config.weather = GameSettings.Weather.SUNNY
	config.time_of_day = GameSettings.TimeOfDay.DAY
	config.laps = 100000
	return config


## Modo libre: solo las personas, sin bots; el clima arranca como en el menú.
static func sandbox() -> RaceConfig:
	var config := create(GameSettings.player_count, 0, 0)
	config.mode = Mode.SANDBOX
	config.laps = 1
	return config


## Contrarreloj: J1 solo, en el mapa elegido, de día y con el mismo mar en cada
## intento (ver FixedSea: así los tiempos se pueden comparar).
static func time_trial() -> RaceConfig:
	var config := create(1, 0, 0)
	config.mode = Mode.TIME_TRIAL
	config.weather = GameSettings.Weather.SUNNY
	return config


## Modo libre dentro del mapa elegido: las personas solas, sin carrera (no
## termina nunca), con el clima del menú.
static func explore() -> RaceConfig:
	var config := create(GameSettings.player_count, 0, 0)
	config.mode = Mode.EXPLORE
	config.laps = 999
	return config


## Modo trucos: J1 solo (por ahora), en el mapa y con el tiempo elegidos, de
## día y sin tormenta (el clima que cambia durante la partida viene después).
static func tricks() -> RaceConfig:
	var config := create(1, 0, 0)
	config.mode = Mode.TRICKS
	config.laps = 1
	config.weather = GameSettings.Weather.SUNNY
	config.time_of_day = GameSettings.TimeOfDay.DAY
	config.trick_map = GameSettings.trick_map
	config.trick_seconds = GameSettings.trick_seconds()
	return config


## Modo sumo: las personas de siempre más los bots que hagan falta para llegar
## a `total` surfistas en el corral (de 2 a SumoMaps.MAX_RIDERS), en el mapa
## elegido, de día y sin tormenta.
static func sumo(total: int = -1) -> RaceConfig:
	if total < 0:
		total = GameSettings.sumo_riders
	var people := GameSettings.player_count
	total = clampi(total, maxi(people, SumoMaps.MIN_RIDERS), SumoMaps.MAX_RIDERS)
	var config := create(people, total - people, GameSettings.bot_level)
	config.mode = Mode.SUMO
	config.laps = 1
	config.weather = GameSettings.Weather.SUNNY
	config.time_of_day = GameSettings.TimeOfDay.DAY
	config.sumo_map = GameSettings.sumo_map
	config.sumo_wins = SumoMaps.WINS
	return config


func is_explore() -> bool:
	return mode == Mode.EXPLORE


func is_time_trial() -> bool:
	return mode == Mode.TIME_TRIAL


## Configuración según lo elegido en el menú (GameSettings).
static func from_settings() -> RaceConfig:
	var bots := mini(GameSettings.bot_count, GameSettings.max_bots_for(GameSettings.track_layout))
	var config := create(GameSettings.player_count, bots, GameSettings.bot_level)
	# Las vueltas que se eligieron en el menú (si no, las del mapa).
	config.laps = GameSettings.race_laps_now()
	return config
