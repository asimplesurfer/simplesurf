class_name GameSession
extends Node
## Base de una partida: lo que tienen en común la carrera (RaceManager) y el
## modo libre (Sandbox). Crea los surfistas según su RaceConfig, y maneja
## reiniciar, volver al menú y las teclas generales.
##
## La configuración de la partida (modo, mapa, clima, jugadores, bots) llega
## armada en `config`, la pone quien abre la escena (ver `launch`). Si la escena
## se abre sola (tests, editor), se arma con las opciones del menú.
##
## SplitScreen y Hud dependen solo de esto: `racers`, `humans()` y `free_ride()`.

const RIDER_SCENE := preload("res://core/rider/rider.tscn")
const MENU_SCENE := "res://ui/menus/character_select.tscn"

@export var config: RaceConfig
@export var riders_path: NodePath

var racers: Array[Rider] = []
## Prepara los shaders al empezar (ver ShaderWarmup). Lo pide el menú al
## abrir la partida (ver `launch`).
var with_warmup: bool = false


func _enter_tree() -> void:
	# Antes que el _ready de cualquier nodo de la escena (la pista lee el mapa y
	# el clima de acá).
	add_to_group("session")
	GameSettings.load_settings()
	if config == null:
		config = default_config()


## Configuración si nadie la pasó (la escena se abrió sola).
func default_config() -> RaceConfig:
	return RaceConfig.from_settings()


## La partida de la escena de `node` (o null si no hay): se busca entre los
## hermanos de su escena, no en todo el juego (en los tests puede haber más de
## una escena abierta).
static func of(node: Node) -> GameSession:
	var scene_root := node.owner if node.owner else node.get_parent()
	if scene_root == null:
		return null
	for child in scene_root.get_children():
		if child is GameSession:
			return child as GameSession
	return null


## El primer nodo del grupo `group` que está en la misma escena que `node`.
## Al reiniciar, la escena nueva entra antes de que se borre la vieja: buscar en
## todo el juego podía devolver el agua (o la pista) de la escena que se va.
static func find_in_scene(node: Node, group: StringName) -> Node:
	var tree := node.get_tree()
	var scene_root := node
	while scene_root.get_parent() and scene_root.get_parent() != tree.root:
		scene_root = scene_root.get_parent()
	for n in tree.get_nodes_in_group(group):
		if n == scene_root or scene_root.is_ancestor_of(n):
			return n
	return tree.get_first_node_in_group(group)


## Abre `scene_path` con esta configuración en lugar de `old` (por defecto, la
## escena actual).
static func launch(
	tree: SceneTree, scene_path: String, session_config: RaceConfig, old: Node = null, warmup: bool = false
) -> void:
	if old == null:
		old = tree.current_scene
	var replaces_current := old == tree.current_scene or tree.current_scene == null
	# La escena vieja se borra antes de armar la nueva (se borra al final del
	# cuadro igual): si algo fallara al armar la nueva, no queda la vieja (el
	# menú) adelante con la partida corriendo escondida atrás.
	if old:
		old.queue_free()
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	for child in scene.get_children():
		if child is GameSession:
			(child as GameSession).config = session_config
			(child as GameSession).with_warmup = warmup
	tree.root.add_child(scene)
	if replaces_current:
		tree.current_scene = scene


## true en el modo libre (sin vueltas, posiciones ni llegada).
func free_ride() -> bool:
	return false


func humans() -> Array[Rider]:
	var result: Array[Rider] = []
	for r in racers:
		if r.is_human:
			result.append(r)
	return result


## Crea un surfista según su lugar en la partida, en `position` mirando a `heading`.
func spawn_rider(slot: RacerSlot, position: Vector3, heading: float, initial_state: StringName) -> Rider:
	var parent := get_node_or_null(riders_path)
	if parent == null:
		parent = self
	var rider: Rider = RIDER_SCENE.instantiate()
	rider.name = slot.display_name
	rider.player_index = slot.player_index
	rider.display_name = slot.display_name
	rider.is_human = slot.kind == RacerSlot.Kind.HUMAN
	(rider.get_node("Visual") as RiderVisual).character = slot.character
	(rider.get_node("StateMachine") as RiderStateMachine).initial_state = initial_state
	if config and config.is_remote(slot):
		# Online: lo maneja otra compu (ver NetRace); acá no tiene controles
		# ni pantalla, solo se lo pone donde ella dice.
		rider.is_human = false
		rider.remote_person = slot.kind == RacerSlot.Kind.HUMAN
		rider.net = NetPuppet.new()
		var old := rider.get_node("Controller")
		rider.remove_child(old)
		old.free()
		var none := BaseController.new()
		none.name = "Controller"
		rider.add_child(none)
	elif slot.kind == RacerSlot.Kind.BOT:
		# El bot reemplaza al control de mando/teclado.
		var old := rider.get_node("Controller")
		rider.remove_child(old)
		old.free()
		var ai := _make_bot(slot)
		ai.name = "Controller"
		rider.add_child(ai)
	rider.position = position
	rider.rotation.y = heading
	_before_add(rider)
	parent.add_child(rider)
	racers.append(rider)
	return rider


## El que maneja a un bot: por defecto, el bot de carrera (AIController). Cada
## modo puede poner el suyo (el sumo usa SumoBot, que no comparte nada con el
## de carrera más que los controles: los dos devuelven un RiderInput).
func _make_bot(slot: RacerSlot) -> BaseController:
	var ai := AIController.new()
	ai.difficulty = slot.difficulty
	return ai


## Para que cada modo ajuste el surfista antes de que entre a la escena.
func _before_add(_rider: Rider) -> void:
	pass


## Las acciones de mando y teclado de las personas de la partida.
func _setup_input() -> void:
	var humans_count := 0
	for slot in config.slots:
		if slot.kind == RacerSlot.Kind.HUMAN and not config.is_remote(slot):
			InputSetup.ensure_player_actions(slot.player_index)
			humans_count += 1
	InputSetup.apply_player_count(humans_count)


## La misma partida otra vez, con la misma configuración (reemplaza su propia
## escena, sea o no la escena actual del juego).
func restart() -> void:
	get_tree().paused = false
	# Online: la revancha se arma en la sala (ver OnlineMenu).
	if config.online:
		back_to_room()
		return
	var own_scene := owner if owner else get_parent()
	launch(get_tree(), own_scene.scene_file_path, config, own_scene)


func back_to_menu() -> void:
	get_tree().paused = false
	# Online: sale de la sala y vuelve al menú Online.
	if config.online:
		var online := OnlineClient.shared(get_tree())
		online.leave_room()
		CharacterSelect.open_online = true
		get_tree().change_scene_to_file(MENU_SCENE)
		return
	# De una prueba de mapa se vuelve al editor (ver MapEditor).
	if config.is_map_test():
		MapEditor.back_from_test(get_tree())
		return
	get_tree().change_scene_to_file(MENU_SCENE)


## Online: vuelve a la sala (sigue adentro; quien la armó puede largar otra).
func back_to_room() -> void:
	get_tree().paused = false
	CharacterSelect.open_online = true
	get_tree().change_scene_to_file(MENU_SCENE)


## Cambia la cantidad de personas y vuelve a empezar (con la configuración
## de este modo armada de nuevo).
func set_player_count(count: int) -> void:
	count = clampi(count, 1, InputSetup.MAX_PLAYERS)
	if count == GameSettings.player_count:
		return
	GameSettings.player_count = count
	GameSettings.save_settings()
	config = config_for_players()
	restart()


## Configuración de este modo con la cantidad de personas actual.
func config_for_players() -> RaceConfig:
	return RaceConfig.from_settings()


## Cualquier tecla, botón o toque (la demo vuelve al menú con eso).
static func is_any_press(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventJoypadButton:
		return event.is_pressed() and not event.is_echo()
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		return event.is_pressed()
	if event is InputEventAction:
		return event.is_pressed()
	return false


## Menú de pausa (se arma la primera vez que se abre).
var pause_menu: PauseMenu


## Abre o cierra el menú de pausa (ESC / Start).
func toggle_pause() -> void:
	_ensure_pause_menu()
	if pause_menu.is_open():
		pause_menu.close()
	else:
		pause_menu.open()


## Online: otra compu puso la pausa (`by`: quién) o la sacó; acá se abre o se
## cierra sin volver a avisar (ver NetRace).
func remote_pause(paused: bool, by: String = "") -> void:
	_ensure_pause_menu()
	if paused:
		pause_menu.open(by)
	else:
		pause_menu.close(false)


func _ensure_pause_menu() -> void:
	if pause_menu:
		return
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.session = self
	var parent := get_parent() if get_parent() else self
	parent.add_child(pause_menu)


## Truco que muestra la próxima vez el visor (tecla G).
static var _preview_index: int = 0


## Visor de trucos: la primera persona salta y hace el siguiente truco de la
## lista, en cámara lenta (para mirar las animaciones con calma).
func preview_next_trick() -> void:
	var people := humans()
	if people.is_empty():
		return
	people[0].preview_trick(_preview_index % Rider.Trick.size())
	_preview_index += 1


## La versión siguiente del agua (tecla N; ver WaterLooks): se ve al instante,
## queda guardada y arriba aparece cuál es.
func next_water_look() -> void:
	GameSettings.water_look = (GameSettings.water_look + 1) % WaterLooks.count()
	GameSettings.save_settings()
	var water := find_in_scene(self, &"water") as Water
	if water:
		water.set_look(GameSettings.water_look)
	var parent := get_parent()
	var views := parent.get_node_or_null("Views") as SplitScreen if parent else null
	if views:
		for hud in views.huds:
			hud.show_center(WaterLooks.label(GameSettings.water_look), Color.WHITE, 2.5)


## Teclas generales. Devuelve true si la usó. En carrera solo la pausa, el
## contador de FPS y la versión del agua: las teclas de prueba (cambiar de
## jugadores, visor de trucos, cámara lenta, volver al menú de golpe) quedan
## para el modo libre.
const RACE_KEYS: Array[Key] = [KEY_ESCAPE, KEY_P, KEY_N]


func _handle_common_key(key: InputEventKey) -> bool:
	# Probando un mapa desde el editor: ESC vuelve derecho al editor (para
	# retocar y probar de nuevo), y la pausa queda en ENTER.
	if config.is_map_test():
		match key.physical_keycode:
			KEY_ESCAPE:
				back_to_menu()
				return true
			KEY_ENTER, KEY_KP_ENTER:
				toggle_pause()
				return true
	if not free_ride() and not key.physical_keycode in RACE_KEYS:
		return false
	match key.physical_keycode:
		KEY_1:
			set_player_count(1)
		KEY_2:
			set_player_count(2)
		KEY_ESCAPE:
			toggle_pause()
		KEY_C:
			back_to_menu()
		KEY_G:
			# Visor de trucos: salta y hace el siguiente truco en cámara lenta.
			preview_next_trick()
		KEY_F7:
			# Cámara lenta (para mirar animaciones y efectos).
			Engine.time_scale = 1.0 if Engine.time_scale < 1.0 else 0.08
		KEY_P:
			# Contador de FPS en el HUD (para ver si anda lento).
			Hud.show_fps = not Hud.show_fps
		KEY_N:
			# Prueba: la versión siguiente del agua.
			next_water_look()
		_:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		_handle_common_key(key)
		return
	for slot in config.slots:
		if slot.player_index < 0:
			continue
		var p := InputSetup.prefix(slot.player_index)
		if InputMap.has_action(p + "start") and event.is_action_pressed(p + "start"):
			toggle_pause()
			return
		if not config.online and InputMap.has_action(p + "select") and event.is_action_pressed(p + "select"):
			set_player_count(2 if GameSettings.player_count == 1 else 1)
			return
