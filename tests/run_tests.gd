extends SceneTree
## Tests automáticos (sin pantalla). Se corren en GitHub Actions con:
##   godot --headless --fixed-fps 60 --script res://tests/run_tests.gd
## Para correr solo algunos grupos (por nombre, o parte del nombre):
##   godot --headless --fixed-fps 60 --script res://tests/run_tests.gd -- maps sandbox
## Para correr una de las tres partes en que se reparten (el CI corre las tres
## a la vez, cada una en su máquina): `-- parte1`, `-- parte2` o `-- parte3`.
## Con parte y nombres, corren los grupos nombrados que estén en esa parte.
##
## Lo más cómodo es tests/run.py: elige los grupos según los archivos que
## cambiaron y corre las partes a la vez (ver CLAUDE.md).
##
## Cada grupo es un archivo en tests/suites/ (hereda de tests/test_base.gd).
## Antes de cada uno se dejan las opciones en un estado conocido, así cada
## grupo se puede correr solo.

## En orden: los primeros prueban lo básico.
const SUITES := [
	"res://tests/suites/test_menu.gd",
	"res://tests/suites/test_input.gd",
	"res://tests/suites/test_characters.gd",
	"res://tests/suites/test_race.gd",
	"res://tests/suites/test_bots.gd",
	"res://tests/suites/test_memory.gd",
	"res://tests/suites/test_maps.gd",
	"res://tests/suites/test_branches.gd",
	"res://tests/suites/test_checkpoints.gd",
	"res://tests/suites/test_explore.gd",
	"res://tests/suites/test_sandbox.gd",
	"res://tests/suites/test_time_trial.gd",
	"res://tests/suites/test_tricks.gd",
	"res://tests/suites/test_trick_events.gd",
	"res://tests/suites/test_sumo.gd",
	"res://tests/suites/test_feel.gd",
	"res://tests/suites/test_rider_states.gd",
	"res://tests/suites/test_pause.gd",
	"res://tests/suites/test_finish.gd",
	"res://tests/suites/test_hud.gd",
	"res://tests/suites/test_fallen.gd",
	"res://tests/suites/test_edge_aim.gd",
	"res://tests/suites/test_eights.gd",
	"res://tests/suites/test_map_editor.gd",
	"res://tests/suites/test_ice.gd",
	"res://tests/suites/test_ice_rings.gd",
	"res://tests/suites/test_polar_sky.gd",
	"res://tests/suites/test_ramp.gd",
	"res://tests/suites/test_polar_crowd.gd",
	"res://tests/suites/test_ice_cave.gd",
	"res://tests/suites/test_online.gd",
	"res://tests/suites/test_tutorial.gd",
]

## Los grupos más lentos, repartidos para que las tres partes tarden parecido
## (unos 2 minutos en el CI). La parte 3 es todo lo que no está acá: un grupo
## nuevo cae ahí solo.
const PARTS := [
	["test_branches", "test_memory", "test_tricks"],
	["test_checkpoints", "test_bots"],
]

var _checks: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# En modo --script el autoload puede no estar: se crea a mano.
	if root.get_node_or_null("AudioManager") == null:
		var audio: Node = load("res://autoload/audio_manager.gd").new()
		audio.name = "AudioManager"
		root.add_child(audio)
	GameSettings.load_settings()
	# El menú principal sin su fondo 3D (lo prende el test que lo prueba).
	CharacterSelect.backdrops = false
	# Sin el tutorial de la primera vez (lo prueba test_tutorial).
	CharacterSelect.first_run = false
	var defaults := {
		"jump_style": GameSettings.jump_style,
		"wave_mode": GameSettings.wave_mode,
		"track_layout": GameSettings.track_layout,
	}
	var only: Array[String] = []
	var part := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("parte"):
			part = int(arg.trim_prefix("parte"))
			if part < 1 or part > PARTS.size() + 1:
				print("No existe la %s (van de parte1 a parte%d)" % [arg, PARTS.size() + 1])
				quit(1)
				return
		else:
			only.append(arg)
	for path in SUITES:
		if not only.is_empty() and not only.any(func(w: String) -> bool: return path.contains(w)):
			continue
		if part > 0 and _part_of(path) != part:
			continue
		_reset_settings()
		var suite: Node = (load(path) as GDScript).new()
		suite.name = path.get_file().get_basename()
		suite.set("defaults", defaults)
		root.add_child(suite)
		print("\n=== %s ===" % suite.name)
		await suite.run()
		_checks += int(suite.get("_checks"))
		for f in suite.get("_failures"):
			_failures.append("%s: %s" % [suite.name, f])
		suite.queue_free()
		await process_frame
	_finish()


## En qué parte corre un grupo (1, 2 o 3).
func _part_of(path: String) -> int:
	var suite := path.get_file().get_basename()
	for i in PARTS.size():
		if PARTS[i].has(suite):
			return i + 1
	return PARTS.size() + 1


## Estado conocido antes de cada grupo: 1 jugador, sin bots, mapa Isla, sol,
## salto libre, y "atrás" apretado (avanza solo: los tests arrancan quietos y
## sueltan cuando hay que avanzar).
func _reset_settings() -> void:
	GameSettings.player_count = 1
	GameSettings.bot_count = 0
	GameSettings.track_layout = TrackMap.index_of("classic")
	GameSettings.weather = GameSettings.Weather.SUNNY
	GameSettings.jump_style = GameSettings.JumpStyle.FREE
	GameSettings.game_mode = GameSettings.GameMode.RACE
	GameSettings.race_laps = 0
	GameSettings.free_open_sea = true
	Engine.time_scale = 1.0
	for action in InputMap.get_actions():
		if String(action).begins_with("p1_") or String(action).begins_with("p2_"):
			Input.action_release(action)
	var ev := InputEventAction.new()
	ev.action = &"p1_down"
	ev.pressed = true
	ev.strength = 1.0
	Input.parse_input_event(ev)


func _finish() -> void:
	print("")
	if _failures.is_empty():
		print("TESTS OK (%d comprobaciones)" % _checks)
		quit(0)
	else:
		for f in _failures:
			print("  FALLÓ ", f)
		print("TESTS FALLIDOS: %d de %d" % [_failures.size(), _checks])
		quit(1)
