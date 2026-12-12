class_name MapEditor
extends RefCounted
## El editor de mapas dentro del juego (solo en la web).
##
## Es el mismo editor del artefacto de Claude (tools/map_editor/): al publicar,
## el CI lo arma y lo deja al lado del juego como editor.html. Acá se abre en
## un marco que tapa toda la página, encima del juego, y los dos se hablan:
##
## - En el menú principal, "Editor de mapas" (o la tecla M) lo abre: `open`.
##   También abre solo si la dirección de la página termina en "?editor".
## - En el editor, "Probar" le pasa al juego el mapa tal como está (el JSON de
##   siempre) y el juego arranca una carrera ahí, sin guardarlo en ningún lado:
##   `test`. Si el mapa tiene algo mal, no arranca y el editor dice qué es.
## - En la carrera de prueba, ESC vuelve al editor, que quedó como estaba:
##   `back_from_test` (ver GameSession.back_to_menu).
## - En el editor, "Volver al juego" lo cierra: `close`.
##
## Mientras el editor está abierto el juego queda quieto atrás (en pausa y sin
## dibujar), para que el editor ande liviano.

const MENU_SCENE := "res://ui/menus/character_select.tscn"
const RACE_SCENE := "res://main.tscn"
## El marco con el editor y lo que el editor usa para hablarle al juego
## (window.simpleSurf en la página del juego; el editor lo ve como
## parent.simpleSurf). Se arma una sola vez.
const PAGE_JS := """
(function () {
  if (window.simpleSurf) return;
  var frame = document.createElement('iframe');
  frame.id = 'map-editor';
  frame.title = 'Editor de mapas';
  frame.style.cssText = 'position:fixed;inset:0;width:100%;height:100%;border:0;z-index:1000;display:none;background:#f4efe6';
  document.body.appendChild(frame);
  window.simpleSurf = {
    frame: frame,
    loaded: false,
    visible: false,
    // Los pone el juego (ver MapEditor._setup).
    onTest: null,
    onClose: null,
    show: function () {
      if (!this.loaded) { frame.src = 'editor.html?juego=1'; this.loaded = true; }
      frame.style.display = 'block';
      this.visible = true;
      try { frame.focus(); frame.contentWindow.focus(); frame.contentWindow.simpleSurfShown && frame.contentWindow.simpleSurfShown(); } catch (e) {}
    },
    hide: function () {
      frame.style.display = 'none';
      this.visible = false;
      var canvas = document.querySelector('canvas');
      if (canvas) canvas.focus();
    },
    // El juego contesta si pudo armar el mapa (lista de problemas, vacía si sí).
    result: function (text) {
      try { frame.contentWindow.simpleSurfResult(JSON.parse(text)); } catch (e) {}
    },
  };
})();
"""

## Para los tests: hace de cuenta que el editor está (como en la web).
static var force_available: bool = false
## true mientras el editor tapa el juego.
static var is_open: bool = false
## El último mapa que se mandó a probar (para los tests).
static var last_test: RaceConfig

static var _ready_done: bool = false
## Volviendo de una prueba: el editor se abre apenas esté el menú.
static var _reopen: bool = false
## Las funciones que llama la página (hay que guardarlas: si no, se borran).
static var _callbacks: Array = []


## true si el editor se puede abrir acá (en la web).
static func available() -> bool:
	return force_available or OS.has_feature("web")


## Lo llama el menú cuando ya está armado: prepara la página (la primera vez)
## y abre el editor si se venía de probar un mapa o si la dirección lo pide.
## true si lo abre (el menú no arranca el tutorial de la primera vez).
static func menu_ready() -> bool:
	if not available():
		return false
	var first := not _ready_done
	_setup()
	var asked := first and OS.has_feature("web") \
		and bool(JavaScriptBridge.eval("/[?&]editor\\b/.test(window.location.search)", true))
	if _reopen or asked:
		_reopen = false
		# Un cuadro después: que el menú termine de armarse antes de quedar quieto.
		open.call_deferred()
		return true
	return false


static func _setup() -> void:
	if _ready_done:
		return
	_ready_done = true
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval(PAGE_JS, true)
	var page := JavaScriptBridge.get_interface("simpleSurf")
	if page == null:
		return
	var on_test := JavaScriptBridge.create_callback(_page_test)
	var on_close := JavaScriptBridge.create_callback(_page_close)
	_callbacks = [on_test, on_close]
	page.onTest = on_test
	page.onClose = on_close


## Abre el editor encima del juego.
static func open() -> void:
	if not available():
		return
	_setup()
	is_open = true
	_freeze(true)
	_page_call("show")


## Cierra el editor: se vuelve al juego, que sigue donde estaba.
static func close() -> void:
	is_open = false
	_freeze(false)
	_page_call("hide")


## Lee el mapa que manda el editor (el JSON de world/maps/). Devuelve null y
## deja en `errors` lo que está mal si no se puede correr: es la misma revisión
## que pasan los mapas del juego antes de publicarse.
static func read_map(text: String, errors: PackedStringArray) -> TrackMap:
	var json := JSON.new()
	var data: Variant = json.data if json.parse(text) == OK else null
	if not data is Dictionary:
		errors.append("el mapa no se pudo leer")
		return null
	var map := TrackMap.from_dict(data, errors)
	if map.id.is_empty():
		map.id = "prueba"
	if map.name.is_empty():
		map.name = map.id
	if errors.is_empty():
		errors.append_array(map.track_problems())
	return map if errors.is_empty() else null


## Prueba un mapa: arranca una carrera en él (con los bots del menú o J1
## solo). Devuelve lo que está mal (vacío si arrancó). No guarda nada: ni el
## mapa, ni récords, ni el mapa elegido en el menú.
static func test(text: String, with_bots: bool) -> PackedStringArray:
	var errors := PackedStringArray()
	var map := read_map(text, errors)
	if map == null:
		return errors
	GameSettings.load_settings()
	last_test = RaceConfig.map_test(map, with_bots)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return errors
	is_open = false
	_freeze(false)
	_page_call("hide")
	# El fondo del menú no convive con la partida.
	var menu := tree.current_scene as CharacterSelect
	if menu and menu.backdrop:
		menu.backdrop.clear()
	GameSession.launch(tree, RACE_SCENE, last_test, null, true)
	return errors


## De la carrera de prueba al editor, que quedó como estaba. Atrás queda el
## menú (ahí se cae con "Volver al juego").
static func back_from_test(tree: SceneTree) -> void:
	tree.paused = false
	_reopen = true
	# El editor ya tapa la pantalla mientras se arma el menú.
	if available():
		is_open = true
		_page_call("show")
	tree.change_scene_to_file(MENU_SCENE)


## El juego quieto atrás del editor: en pausa (tampoco escucha los mandos) y
## sin dibujar.
static func _freeze(on: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.paused = on
	if OS.has_feature("web"):
		RenderingServer.render_loop_enabled = not on


static func _page_call(method: String, arg: Variant = null) -> void:
	if not OS.has_feature("web"):
		return
	var page := JavaScriptBridge.get_interface("simpleSurf")
	if page == null:
		return
	if arg == null:
		page.call(method)
	else:
		page.call(method, arg)


## El editor tocó "Probar": (el JSON del mapa, con bots o no).
static func _page_test(args: Array) -> void:
	var text := str(args[0]) if args.size() > 0 else ""
	var with_bots := args.size() > 1 and bool(args[1])
	# Fuera de la llamada de la página: arrancar una carrera lleva su tiempo.
	_run_test.call_deferred(text, with_bots)


static func _run_test(text: String, with_bots: bool) -> void:
	var errors := test(text, with_bots)
	_page_call("result", JSON.stringify(Array(errors)))


static func _page_close(_args: Array) -> void:
	close.call_deferred()
