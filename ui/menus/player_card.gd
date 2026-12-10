class_name PlayerCard
extends Control
## Panel de un jugador en "Elegí tu surfista": su surfista en 3D y, al lado o
## abajo, lo que está eligiendo. Cada panel lo maneja un solo dispositivo (el
## teclado o un mando), el que se unió en él.
##
## Tiene dos pasos:
##   1. Elegir surfista: una grilla con "tu surfista" (el que armaste) y los
##      surfistas armados. Moverse cambia el surfista; abajo, PERSONALIZAR y
##      ¡LISTO!.
##   2. Personalizar (opcional): pestañas con nombre (Cuerpo, Cara, Pelo,
##      Ropa, Accesorios, Tabla) y todas las filas de la pestaña a la vista.
##      Arriba / abajo elige la fila; izquierda / derecha cambia el valor. Lo
##      que se cambia queda como "tu surfista".
## Los controles son siempre los mismos: flechas / stick para moverse y
## cambiar, A / ESPACIO sigue adelante (elige o pasa a lo siguiente), B / ESC
## vuelve, LB RB / Q E cambian de pestaña y Start / ENTER es "listo".
##
## Lo elegido se marca con una tabla de surf (la de la pausa, con los cantos
## del color del jugador) que se desliza de un lugar a otro.

signal ready_changed
## Se tocó el panel libre con el mouse (el menú lo une con el teclado).
signal join_clicked

enum Step { ROSTER, EDIT }
## Dónde está el cursor: la grilla de surfistas, las pestañas, las filas de la
## pestaña o los botones de abajo.
enum Zone { GRID, TABS, ROWS, BUTTONS }
## Qué muestra la cámara: el cuerpo entero, la cara o la tabla sola, desde
## arriba (para ver bien el dibujo).
enum View { BODY, FACE, BOARD }

const BOARD_SHADER := preload("res://ui/shaders/surfboard.gdshader")
const YELLOW := Palette.BUTTER
const INK := Palette.UI_INK
## Color de cada jugador (su etiqueta, lo que tiene elegido y los cantos de su
## tabla) y el filete de la tabla.
const TEAM := [
	{"color": Color(0.26, 0.76, 0.92), "pin": Color(1.0, 0.84, 0.4)},
	{"color": Color(1.0, 0.76, 0.28), "pin": Color(0.16, 0.6, 0.78)},
	{"color": Color(1.0, 0.55, 0.72), "pin": Color(1.0, 0.9, 0.55)},
	{"color": Color(0.52, 0.86, 0.46), "pin": Color(1.0, 0.9, 0.55)},
]
## Pestañas del creador: [nombre (ver CharacterSelect.CATEGORIES), ícono, qué
## muestra la cámara].
const TABS := [
	["Cuerpo", CategoryIcon.Kind.BODY, View.BODY],
	["Cara", CategoryIcon.Kind.FACE, View.FACE],
	["Pelo", CategoryIcon.Kind.HAIR, View.FACE],
	["Ropa", CategoryIcon.Kind.SHORTS, View.BODY],
	["Accesorios", CategoryIcon.Kind.ACCESSORIES, View.FACE],
	["Tabla", CategoryIcon.Kind.BOARD, View.BOARD],
]
## Filas que se ven de cuerpo entero aunque su pestaña muestre la cara.
const BODY_ROWS := ["wrists"]
## Filas que dependen de la de arriba (el color del sombrero, del estampado...):
## van un poco corridas.
const SUB_ROWS := [
	"hair_color", "hat_color", "top_color", "top_color2", "shorts", "shorts_pattern_color",
	"shorts_pattern_color2", "board_design_color", "board_design_color2",
]
## Paso de las barras (el cuerpo).
const SLIDER_STEP := 0.1
## Lo más que espera el surfista grande para ponerse al día mientras el
## jugador sigue pasando opciones (ms).
const AVATAR_WAIT_MS := 220
## Columnas de la grilla de surfistas.
const GRID_COLS := 4
## Margen del panel y ancho de la vista 3D cuando va al costado.
const PAD := 14.0
const STAGE_WIDE := 250.0
const STAGE_SOLO := 500.0
const PAD_SOLO := 22.0
## Con la vista 3D arriba (3 y 4 jugadores) los paneles son angostos. Para
## que no quede todo chico, ahí todo va a esta escala (más grande que lo que
## daría el ancho) y lo que no entra a lo ancho se acomoda: las pestañas van
## sin las teclas a los costados, las opciones se ven de a tres (la elegida,
## grande, al medio) y los colores, en dos renglones.
const NARROW_SCALE := 1.1
const PAD_NARROW := 12.0
## La foto elegida y las de al lado, en ese caso.
const STRIP_BIG := 80.0
const STRIP_SIDE := 0.78
## En el creador, las filas ocupan lo que necesitan, pero al surfista le
## quedan por lo menos STAGE_MIN de alto (si no entran, la lista corre).
## ROWS_MAX: el tope cuando todavía no se sabe el alto del panel.
const STAGE_MIN := 144.0
const ROWS_MIN := 150.0
const ROWS_MAX := 240.0
const PANEL_COLOR := Color(0.08, 0.13, 0.33, 0.76)
## Cuadrados (surfistas, opciones, pestañas) sin elegir y elegidos.
const TILE := Color(1.0, 1.0, 1.0, 0.1)
const TILE_ON := Color(1.0, 1.0, 1.0, 0.24)
## El color de los cuadrados sobre el panel, sin transparencia (para los
## huecos de los íconos).
const TILE_SOLID := Color(0.19, 0.24, 0.42)
const SOFT := Color(1.0, 1.0, 1.0, 0.72)
const TEXT_SHADOW := Color(0.03, 0.04, 0.14, 0.55)
## La tabla: cuánto sobresale del texto que marca, margen para su sombra,
## resorte (ver PauseMenu) y cuánto flota.
const BOARD_GROW := Vector2(20.0, 8.0)
const BOARD_PAD := 14.0
const BOARD_DETAIL := 0.55
const BOARD_STIFFNESS := 420.0
const BOARD_DAMPING := 0.62
const BOB_HEIGHT := 1.0
const BOB_SPEED := 2.4
const ROCK_ANGLE := 0.006
const TILT_PER_SPEED := 0.00012
const TILT_MAX := 0.06
const TINT_SPEED := 16.0
## Cámara: ángulo de visión y cuánto tiene que entrar (media altura y medio
## ancho) con el cuerpo entero y con la cara.
const CAM_FOV := 34.0
const BODY_HALF_HEIGHT := 2.3
const BODY_HALF_WIDTH := 1.6
const FACE_HALF_WIDTH := 1.0
## La tabla sola: a lo largo ocupa más (media tabla y un margen) que a lo ancho.
const DECK_LONG := 1.8
const DECK_SHORT := 1.0

## Jugador (0..3) de este panel.
var index: int = 0
## Dispositivo que lo maneja: -1 = libre, InputSetup.KEYBOARD o el id de un mando.
var device: int = -1
## Ancho del panel (lo fija el menú antes de agregarlo).
var width: float = 400.0
## La vista 3D va al costado (1 y 2 jugadores) en vez de arriba.
var wide: bool = false
## Un solo jugador: el surfista va suelto sobre el fondo y el panel al lado.
var solo: bool = false
## El teclado ya lo tiene otro jugador (para el cartel de "unirte").
var keyboard_taken: bool = false
var thumbs: ThumbRenderer

var step: Step = Step.ROSTER
var zone: Zone = Zone.GRID
## Surfista elegido en la grilla: 0 = el tuyo, 1.. = los armados.
var look: int = 0
## Pestaña del creador (índice en TABS) y fila dentro de la pestaña.
var tab: int = 0
var row: int = 0
## Botón de abajo: 0 = el de la izquierda (personalizar / surfistas), 1 = listo.
var button: int = 1
var is_ready: bool = false
## Tabla de surf que marca dónde está el cursor.
var board: ColorRect

var _view: SharpView
var _avatar: Avatar
var _pivot: Node3D
var _board_mesh: Node3D
var _cam: Camera3D
var _face: float = 0.0
var _deck: float = 0.0
var _pop: float = 0.0
## Segundos que quedan sin girar solo (después de girarlo a mano).
var _manual_time: float = 0.0
var _dragging: bool = false
var _bg: Panel
var _bg_style: StyleBoxFlat
var _stage: Control
var _chip: Label
var _chip_style: StyleBoxFlat
var _who: Label
var _content_wrap: MarginContainer
var _content: VBoxContainer
## Ancho útil del contenido y escala de sus textos y cuadrados.
var _cw: float = 300.0
var _u: float = 1.0
## Lo que la tabla tiene atrás: el control, sus textos ([Label, color]) e
## íconos ([MenuIcon, color]) y un nombre para saber si cambió.
var _focus_node: Control
var _focus_labels: Array = []
var _focus_icons: Array = []
var _focus_key: String = ""
var _tone: float = 1.0
var _board_pos := Vector2.ZERO
var _board_vel := Vector2.ZERO
var _board_size := Vector2.ZERO
var _board_alpha: float = 0.0
## Cuadro en el que se rearmó el contenido (recién al siguiente está acomodado).
var _built_frame: int = -1
var _scroll: ScrollContainer
var _scroll_to: Control
var _scroll_at: int = 0
## Tiempo que queda del aviso "copiado".
var _copied_time: float = 0.0
## Hay que rearmar lo que muestra el panel (ver refresh).
var _refresh_due: bool = false
## El surfista grande quedó viejo: cuadro del último cambio (-1 = está al
## día) y desde cuándo espera (ms).
var _stale_frame: int = -1
var _stale_since: int = 0
## Cuántas veces se rearmó el surfista grande y el contenido (para tests).
var avatar_builds: int = 0
var content_builds: int = 0


func _ready() -> void:
	_build()


func data() -> CharacterData:
	return GameSettings.character_for(index)


func joined() -> bool:
	return device != -1


## Color del jugador.
func team_color() -> Color:
	return TEAM[index % TEAM.size()].color


## Cuántos surfistas hay en la grilla (el tuyo + los armados).
func looks_count() -> int:
	return 1 + CharacterData.PRESET_NAMES.size()


func look_name(i: int) -> String:
	return "Tu surfista" if i == 0 else String(CharacterData.PRESET_NAMES[i - 1])


## El surfista `i` de la grilla.
func look_data(i: int) -> CharacterData:
	if i == 0:
		return CharacterData.from_dict(GameSettings.own_character_for(index))
	var d := CharacterData.new()
	d.apply_preset(i - 1)
	return d


# ---------------------------------------------------------------- acciones

## Se une el dispositivo `dev` a este panel.
func join(dev: int) -> void:
	device = dev
	is_ready = false
	step = Step.ROSTER
	zone = Zone.GRID
	look = _find_look()
	refresh()


func leave() -> void:
	device = -1
	is_ready = false
	step = Step.ROSTER
	zone = Zone.GRID
	refresh()


## Mueve el cursor (x: izquierda / derecha, y: arriba / abajo).
func move(dir: Vector2i) -> void:
	if not joined() or is_ready:
		return
	if step == Step.ROSTER:
		_move_roster(dir)
	else:
		_move_edit(dir)
	refresh()


## A / ESPACIO: sigue adelante. En la grilla pasa a ¡LISTO!; en una fila del
## creador, a la siguiente; en un botón, lo aprieta.
func accept() -> void:
	if not joined() or is_ready:
		return
	if zone == Zone.BUTTONS:
		_press(button)
		return
	if step == Step.ROSTER:
		zone = Zone.BUTTONS
		button = 1
	elif zone == Zone.TABS:
		zone = Zone.ROWS
		row = 0
	else:
		row += 1
		if row >= tab_rows().size():
			zone = Zone.BUTTONS
			button = 1
	refresh()


## Vuelve atrás. Devuelve false si ya no hay a dónde (el menú lo desune).
func back() -> bool:
	if not joined():
		return false
	if is_ready:
		toggle_ready()
		return true
	if step == Step.EDIT:
		close_editor()
		return true
	if zone == Zone.BUTTONS:
		zone = Zone.GRID
		refresh()
		return true
	return false


func toggle_ready() -> void:
	if not joined():
		return
	is_ready = not is_ready
	if is_ready:
		_avatar.cheer()
		_sfx("trick_ok", -10.0, 1.15)
	refresh()
	ready_changed.emit()


## Abre el creador con el surfista que se está viendo.
func open_editor() -> void:
	if not joined() or is_ready:
		return
	step = Step.EDIT
	zone = Zone.ROWS
	row = 0
	refresh()


## Vuelve a la grilla de surfistas.
func close_editor() -> void:
	step = Step.ROSTER
	zone = Zone.GRID
	refresh()


## Pasa a la pestaña de al lado (LB / RB, Q / E).
func shift_tab(by: int) -> void:
	if not joined() or is_ready or step != Step.EDIT:
		return
	tab = posmod(tab + by, TABS.size())
	row = 0
	if zone == Zone.BUTTONS:
		zone = Zone.ROWS
	_sfx("trick_tick", -16.0, 1.3)
	refresh()


## Copia los datos del personaje al portapapeles (Select / C; para pasarlo y
## guardarlo como surfista armado).
func export_character() -> void:
	if not joined():
		return
	var text := data().export_text()
	DisplayServer.clipboard_set(text)
	print("Personaje J%d: %s" % [index + 1, text])
	_copied_time = 2.5
	refresh()


## Elige el surfista `i` de la grilla (el personaje pasa a ser ese).
func set_look(i: int) -> void:
	look = posmod(i, looks_count())
	GameSettings.characters[index] = look_data(look)
	_sfx("trick_tick", -16.0, 1.0)
	_changed()


## Filas de la pestaña elegida: [título, tipo, campo, encuadre de la foto].
## Las que no tienen sentido con lo elegido (el color del gorro de paja, el
## del estampado si el short es liso) no se muestran.
func tab_rows() -> Array:
	var out := []
	for section in CharacterSelect.CATEGORIES[TABS[tab][0]]:
		var field: String = section[2]
		if CharacterData.FIELDS.has(field) and not data().field_applies(field):
			continue
		var title: String = section[0]
		# Con la camisa hawaiana, el segundo color es el de las flores.
		if field == "top_color2" and data().get_option("top") == CharacterData.HAWAIIAN:
			title = "Color de las flores"
		out.append([title, section[1], section[2], section[3]])
	return out


## Campo de la fila elegida ("" si no hay ninguna elegida).
func _row_field() -> String:
	if zone != Zone.ROWS:
		return ""
	var rows := tab_rows()
	return rows[row][2] if row >= 0 and row < rows.size() else ""


## Cambia el valor de la fila `r` un paso (by = -1 o 1).
func change(r: Array, by: int) -> void:
	var field: String = r[2]
	if r[1] == "slider":
		data().set(field, clampf(snappedf(float(data().get(field)) + by * SLIDER_STEP, SLIDER_STEP), 0.0, 1.0))
	else:
		data().step_option(field, by)
	_edited(r)


## Pone la opción `i` en la fila `r` (con el mouse).
func set_value(r: Array, i: int) -> void:
	var field: String = r[2]
	data().set(CharacterData.FIELDS[field][0], i)
	_edited(r)


# ---------------------------------------------------------------- cursor

func _move_roster(dir: Vector2i) -> void:
	var count := looks_count()
	if zone == Zone.BUTTONS:
		if dir.x != 0:
			button = posmod(button + dir.x, 2)
		else:
			zone = Zone.GRID
		return
	if dir.x != 0:
		set_look(look + dir.x)
		return
	var target := look + dir.y * GRID_COLS
	if target >= 0 and target < count:
		set_look(target)
	elif dir.y > 0 and look / GRID_COLS < (count - 1) / GRID_COLS:
		# Abajo hay una fila más corta: va a su último surfista.
		set_look(count - 1)
	else:
		zone = Zone.BUTTONS


func _move_edit(dir: Vector2i) -> void:
	var rows := tab_rows()
	match zone:
		Zone.TABS:
			if dir.x != 0:
				tab = posmod(tab + dir.x, TABS.size())
				_sfx("trick_tick", -16.0, 1.3)
			elif dir.y > 0:
				zone = Zone.ROWS
				row = 0
			else:
				zone = Zone.BUTTONS
		Zone.ROWS:
			row = clampi(row, 0, rows.size() - 1)
			if dir.x != 0:
				change(rows[row], dir.x)
			elif row + dir.y < 0:
				zone = Zone.TABS
			elif row + dir.y >= rows.size():
				zone = Zone.BUTTONS
			else:
				row += dir.y
		_:
			if dir.x != 0:
				button = posmod(button + dir.x, 2)
			elif dir.y < 0:
				zone = Zone.ROWS
				row = rows.size() - 1
			else:
				zone = Zone.TABS


## Aprieta el botón de abajo `i`.
func _press(i: int) -> void:
	if i == 1:
		toggle_ready()
	elif step == Step.ROSTER:
		open_editor()
	else:
		close_editor()


## Lo que se cambió en el creador pasa a ser "tu surfista".
func _edited(r: Array) -> void:
	GameSettings.own_characters[index] = data().to_dict()
	look = 0
	# Puede aparecer o desaparecer una fila (el color del gorro, del estampado).
	var rows := tab_rows()
	var at := -1
	for i in rows.size():
		if rows[i][2] == r[2]:
			at = i
	row = at if at >= 0 else clampi(row, 0, rows.size() - 1)
	_sfx("trick_tick", -16.0, 1.0)
	_changed()


## Con qué surfista de la grilla coincide el personaje guardado.
func _find_look() -> int:
	var now := data().to_dict()
	if now == GameSettings.own_character_for(index):
		return 0
	for i in range(1, looks_count()):
		if look_data(i).to_dict() == now:
			return i
	GameSettings.own_characters[index] = now
	return 0


## Cambió el personaje. Lo que se lee (cursor, nombres, valores) se pone al
## día en este cuadro; el surfista grande, que es lo que más tarda, en el
## siguiente. Si el jugador sigue tocando en cada cuadro, se rearma una sola
## vez cuando afloja (o cada AVATAR_WAIT_MS, para que no quede clavado).
func _changed() -> void:
	if _stale_frame < 0:
		_stale_since = Time.get_ticks_msec()
	_stale_frame = Engine.get_process_frames()
	refresh()


## Rearma el surfista grande y su tabla con el personaje de ahora.
func _update_avatar() -> void:
	_stale_frame = -1
	avatar_builds += 1
	_avatar.data = data()
	_avatar.rebuild()
	_rebuild_board()
	_pop = 1.0


func _sfx(sfx_name: String, volume_db: float, pitch: float) -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play(sfx_name, volume_db, pitch)


# ---------------------------------------------------------------- armado

func _build() -> void:
	custom_minimum_size.x = width
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var edge := _edge()
	_cw = width - edge * 2.0
	_u = NARROW_SCALE
	if solo:
		_cw = width - STAGE_SOLO - PAD_SOLO * 2.0
	elif wide:
		_cw = width - STAGE_WIDE - PAD * 2.0
	if wide:
		_u = clampf(_cw / 340.0, 0.92, 1.3)

	_bg = Panel.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_style = StyleBoxFlat.new()
	_bg_style.set_corner_radius_all(22)
	_bg.add_theme_stylebox_override("panel", _bg_style)
	add_child(_bg)

	board = ColorRect.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = BOARD_SHADER
	mat.set_shader_parameter("pad", BOARD_PAD)
	mat.set_shader_parameter("detail", BOARD_DETAIL)
	mat.set_shader_parameter("alpha", 0.0)
	mat.set_shader_parameter("rail_color", TEAM[index % TEAM.size()].color * Color(0.62, 0.86, 0.9))
	mat.set_shader_parameter("pinline", TEAM[index % TEAM.size()].pin)
	board.material = mat
	add_child(board)

	var main: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	main.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.add_theme_constant_override("separation", 0)
	add_child(main)

	# El surfista en 3D, con la etiqueta del jugador encima.
	var stage_wrap := MarginContainer.new()
	stage_wrap.add_theme_constant_override("margin_left", int(edge))
	stage_wrap.add_theme_constant_override("margin_top", int(edge))
	stage_wrap.add_theme_constant_override("margin_right", 0 if wide else int(edge))
	stage_wrap.add_theme_constant_override("margin_bottom", int(edge) if wide else 0)
	if wide:
		stage_wrap.custom_minimum_size.x = STAGE_SOLO if solo else STAGE_WIDE
	else:
		stage_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(stage_wrap)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage.gui_input.connect(_stage_input)
	stage_wrap.add_child(_stage)
	_build_view()
	var header := HBoxContainer.new()
	header.position = Vector2(2.0, 0.0)
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(header)
	_chip = Label.new()
	_chip.text = "J%d" % (index + 1)
	_chip.add_theme_font_size_override("font_size", _px(17.0))
	_chip.add_theme_color_override("font_color", INK)
	_chip_style = StyleBoxFlat.new()
	_chip_style.set_corner_radius_all(9)
	_chip_style.content_margin_left = 10.0
	_chip_style.content_margin_right = 10.0
	_chip_style.content_margin_top = 1.0
	_chip_style.content_margin_bottom = 2.0
	_chip.add_theme_stylebox_override("normal", _chip_style)
	header.add_child(_chip)
	_who = _text("", _px(13.0), SOFT)
	_who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_who)

	var pad := int(PAD_SOLO if solo else edge)
	_content_wrap = MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_content_wrap.add_theme_constant_override(side, pad)
	if wide:
		_content_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_child(_content_wrap)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", _px(8.0))
	_content_wrap.add_child(_content)
	if not wide:
		# Que el panel no salte de tamaño al unirse o al quedar listo.
		_content.custom_minimum_size.y = _roster_height()
	resized.connect(_place_bg)
	_content_wrap.resized.connect(_place_bg)
	_place_bg.call_deferred()
	refresh_now()


## Margen del panel.
func _edge() -> float:
	return PAD if wide else PAD_NARROW


## El fondo del panel: todo, o (con un solo jugador) solo lo de la derecha.
func _place_bg() -> void:
	if solo:
		_bg.position = _content_wrap.position
		_bg.size = _content_wrap.size
	else:
		_bg.position = Vector2.ZERO
		_bg.size = size


func _build_view() -> void:
	_view = SharpView.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_view)
	var vp := _view.viewport
	vp.own_world_3d = true
	vp.transparent_bg = true
	_pivot = Node3D.new()
	vp.add_child(_pivot)
	_avatar = Avatar.new()
	_avatar.data = data()
	_pivot.add_child(_avatar)
	_board_mesh = Node3D.new()
	_pivot.add_child(_board_mesh)
	_cam = Camera3D.new()
	_cam.fov = CAM_FOV
	vp.add_child(_cam)
	_cam.current = true
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.9, 1.0)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0.0)
	vp.add_child(sun)
	_pivot.rotation.y = -0.35
	_rebuild_board()


func _rebuild_board() -> void:
	for c in _board_mesh.get_children():
		c.free()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.5
	mesh.height = 3.6
	mesh.material = BoardDesign.material(data(), 3.6, 1.0)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.basis = Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1.0, 1.0, 0.18))
	body.position.y = -0.06
	_board_mesh.add_child(body)


## Con el mouse: arrastrar el surfista lo gira.
func _stage_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed and joined()
	var mm := ev as InputEventMouseMotion
	if mm and _dragging:
		_pivot.rotation.y += mm.relative.x * 0.012
		_manual_time = 2.5


## Con el mouse: tocar un panel libre lo une.
func _gui_input(ev: InputEvent) -> void:
	if _is_click(ev) and not joined():
		join_clicked.emit()


# ---------------------------------------------------------------- contenido

## Pide rearmar lo que muestra el panel. Se hace una sola vez por cuadro (en
## _process), aunque en ese cuadro hayan llegado varios toques.
func refresh() -> void:
	_refresh_due = true
	if thumbs:
		thumbs.hold()


## Rearma ya lo que muestra el panel según en qué está el jugador.
func refresh_now() -> void:
	_refresh_due = false
	if _content == null:
		return
	content_builds += 1
	_focus_node = null
	_focus_labels = []
	_focus_icons = []
	_scroll = null
	_scroll_to = null
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var color := team_color()
	_bg_style.bg_color = PANEL_COLOR if joined() else Color(PANEL_COLOR, 0.4)
	_bg_style.set_border_width_all(4 if is_ready else 0)
	_bg_style.border_color = color
	_chip_style.bg_color = color if joined() else Color(1.0, 1.0, 1.0, 0.45)
	_who.text = ""
	if device == InputSetup.KEYBOARD:
		_who.text = "TECLADO"
	elif device >= 0:
		_who.text = "MANDO"
	_view.modulate = Color(1.0, 1.0, 1.0, 1.0 if joined() else 0.4)
	var key := "free"
	if not joined():
		_build_free()
	elif is_ready:
		_build_ready()
		key = "ready"
	elif step == Step.ROSTER:
		_build_roster()
		key = "grid" if zone == Zone.GRID else "roster:%d" % button
	else:
		_build_edit()
		key = "tabs"
		if zone == Zone.ROWS:
			key = "row:%d:%d" % [tab, row]
		elif zone == Zone.BUTTONS:
			key = "edit:%d" % button
	# El texto recién elegido arranca blanco y se oscurece cuando llega la tabla.
	if key != _focus_key:
		_focus_key = key
		_tone = 0.0
	_apply_tone()
	_built_frame = Engine.get_process_frames()


func _build_free() -> void:
	_content.add_child(_spacer())
	var s := _px(19.0)
	var line := _line(_px(8.0))
	line.add_child(_text("APRETÁ", s))
	line.add_child(_cap("A"))
	if not keyboard_taken:
		line.add_child(_text("O", s))
		line.add_child(_cap("ESPACIO"))
	_content.add_child(line)
	_content.add_child(_text("PARA UNIRTE", s))
	_content.add_child(_spacer())


func _build_ready() -> void:
	_content.add_child(_spacer())
	var big := _text("¡LISTO!", _px(38.0), YELLOW)
	big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	big.custom_minimum_size.y = _px(58.0)
	big.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_content.add_child(big)
	_focus_on(big, [big], [])
	_content.add_child(_gap(_px(10.0)))
	_content.add_child(_text("Esperando a los demás...", _px(14.0), SOFT))
	_content.add_child(_spacer())
	var change_button := _text_button("Cambiar", MenuIcon.Kind.BACK, Color.WHITE, _px(15.0), toggle_ready)
	change_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(change_button)
	_content.add_child(_hints([[_key("back"), "cambiar"]]))


## Paso 1: el nombre del surfista, la grilla y los botones.
func _build_roster() -> void:
	if wide:
		_content.add_child(_spacer())
	var plate := _text(look_name(look).to_upper(), _px(21.0))
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.custom_minimum_size.y = _px(38.0)
	plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_content.add_child(plate)
	if zone == Zone.GRID:
		_focus_on(plate, [plate], [])
	var gap := _grid_gap()
	var tile := _look_tile_size()
	var named := tile >= 110.0
	var count := looks_count()
	var grid := VBoxContainer.new()
	grid.add_theme_constant_override("separation", int(gap))
	_content.add_child(grid)
	var line: HBoxContainer
	for i in count:
		if i % GRID_COLS == 0:
			line = _line(gap)
			grid.add_child(line)
		line.add_child(_look_tile(i, tile, named))
	_content.add_child(_gap(_px(2.0)))
	_add_buttons([["Personalizar", MenuIcon.Kind.EDIT, Color.WHITE], ["¡Listo!", MenuIcon.Kind.CHECK, YELLOW]])
	if wide:
		_content.add_child(_spacer())
	_content.add_child(_status([[_key("accept"), "elegir"], [_key("back"), "salir"]]))


func _look_tile_size() -> float:
	var gap := _grid_gap()
	return minf(floorf((_cw - gap * (GRID_COLS - 1)) / GRID_COLS), 126.0 if solo else 92.0)


## Espacio entre los retratos: en los paneles angostos, menos (así son más
## grandes).
func _grid_gap() -> float:
	return _px(7.0) if wide else 5.0


## Alto del paso 1 (para reservarlo cuando la vista 3D va arriba).
func _roster_height() -> float:
	var sep := _px(8.0)
	var rows := ceili(looks_count() / float(GRID_COLS))
	var grid := rows * _look_tile_size() + (rows - 1) * _grid_gap()
	return _px(38.0) + grid + _px(2.0) + _px(40.0) + _px(22.0) + sep * 4.0


## Cuadrado de un surfista de la grilla: su retrato (y su nombre, si entra).
func _look_tile(i: int, tile: float, named: bool) -> Control:
	var on := i == look
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(tile, tile)
	panel.add_theme_stylebox_override("panel", _tile_style(on, on and zone == Zone.GRID, _px(12.0)))
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(pic)
	if thumbs:
		thumbs.request(look_data(i), ThumbRenderer.Frame.PORTRAIT, pic)
	if i == 0:
		# "Tu surfista" lleva una estrella.
		var corner := Control.new()
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(corner)
		var star := CategoryIcon.new()
		star.kind = CategoryIcon.Kind.STYLES
		star.color = YELLOW
		star.position = Vector2(1.0, 1.0)
		star.size = Vector2.ONE * maxf(tile * 0.26, 16.0)
		corner.add_child(star)
	panel.gui_input.connect(func(ev: InputEvent) -> void:
		if _is_click(ev) and joined() and not is_ready:
			zone = Zone.GRID
			set_look(i)
	)
	if not named:
		return panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(panel)
	var caption := _text(look_name(i).to_upper(), 12, Color.WHITE if on else SOFT)
	caption.custom_minimum_size.x = tile
	caption.clip_text = true
	box.add_child(caption)
	return box


## Paso 2: pestañas, el nombre de la pestaña, sus filas y los botones.
func _build_edit() -> void:
	var rows := tab_rows()
	row = clampi(row, 0, rows.size() - 1)
	_content.add_child(_tab_bar())
	var tab_name: String = String(TABS[tab][0]).to_upper()
	var head := _text("<  %s  >" % tab_name if zone == Zone.TABS else tab_name, _px(21.0 if wide else 19.0))
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	head.custom_minimum_size.y = _px(30.0)
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wide:
		_content.add_child(head)
	else:
		# En los paneles angostos las teclas que cambian de pestaña van acá, a
		# las puntas (las pestañas usan todo el ancho). Con el cursor en el
		# nombre no hacen falta: ahí se cambia con izquierda / derecha.
		var head_line := HBoxContainer.new()
		head_line.add_theme_constant_override("separation", 0)
		var prev := _cap(_key("prev"))
		var next := _cap(_key("next"))
		for cap: Label in [prev, next]:
			cap.modulate.a = 0.0 if zone == Zone.TABS else 1.0
		head.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		head_line.add_child(prev)
		head_line.add_child(head)
		head_line.add_child(next)
		_content.add_child(head_line)
	if zone == Zone.TABS:
		_focus_on(head, [head], [])
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if wide:
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", _px(2.0))
	_scroll.add_child(list)
	for i in rows.size():
		list.add_child(_row(rows[i], i, zone == Zone.ROWS and i == row))
	# Sigue donde estaba (las filas se rearman cada vez).
	_scroll.set_deferred("scroll_vertical", _scroll_at)
	_add_buttons([["Surfistas", MenuIcon.Kind.BACK, Color.WHITE], ["¡Listo!", MenuIcon.Kind.CHECK, YELLOW]])
	_content.add_child(_status([[_key("back"), "volver"], [_key("ready"), "listo"]]))
	if not wide:
		_scroll.custom_minimum_size.y = minf(_rows_height(), _rows_room())


## Alto de las filas de la pestaña cuando la vista 3D va arriba: lo que ocupa
## con todas sus filas (así no cambia al aparecer o irse una).
func _rows_height() -> float:
	var rows: int = (CharacterSelect.CATEGORIES[TABS[tab][0]] as Array).size()
	var open := _px(32.0) + _strip_tile() + _px(22.0) + _px(12.0)
	return (rows - 1) * (_row_height() + _px(2.0)) + open


## Alto de una fila sin el cursor.
func _row_height() -> float:
	return _px(25.0) if wide else _px(23.5)


## Lo más que pueden ocupar las filas con la vista 3D arriba: lo que queda
## del panel sacando lo demás (pestañas, botones, ayudas) y el lugar del
## surfista. Se llama con el resto del contenido ya armado.
func _rows_room() -> float:
	if size.y <= 0.0:
		return ROWS_MAX
	var rest := _content.get_minimum_size().y - _scroll.get_combined_minimum_size().y
	return maxf(size.y - _edge() * 3.0 - rest - STAGE_MIN, ROWS_MIN)


## Las pestañas, con las teclas que las cambian en las puntas. Con lugar (un
## jugador), cada una lleva su nombre.
func _tab_bar() -> Control:
	var named := solo
	var gap := _px(5.0)
	var line := _line(gap)
	if wide:
		line.add_child(_cap(_key("prev")))
	# En los paneles angostos, todo el ancho es para las pestañas (las teclas
	# van al lado del nombre, ver _build_edit).
	var tab_size := Vector2(92.0, 56.0) if named else Vector2(_px(38.0), _px(36.0))
	if not wide:
		tab_size.x = floorf((_cw - gap * (TABS.size() - 1)) / TABS.size())
	for i in TABS.size():
		var on := i == tab
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = team_color() if on else TILE
		sb.set_corner_radius_all(int(_px(10.0)))
		sb.set_content_margin_all(_px(5.0))
		panel.add_theme_stylebox_override("panel", sb)
		panel.custom_minimum_size = tab_size
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.tooltip_text = TABS[i][0]
		var mark := CategoryIcon.new()
		mark.kind = TABS[i][1] as CategoryIcon.Kind
		mark.color = INK if on else Color(1.0, 1.0, 1.0, 0.9)
		mark.hole = team_color() if on else TILE_SOLID
		if named:
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 0)
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(box)
			mark.size_flags_vertical = Control.SIZE_EXPAND_FILL
			box.add_child(mark)
			var caption := Label.new()
			caption.text = String(TABS[i][0]).to_upper()
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.add_theme_font_size_override("font_size", 12)
			caption.add_theme_color_override("font_color", INK if on else Color.WHITE)
			box.add_child(caption)
		else:
			panel.add_child(mark)
		panel.gui_input.connect(func(ev: InputEvent) -> void:
			if _is_click(ev) and not is_ready:
				tab = i
				row = 0
				zone = Zone.ROWS
				refresh()
		)
		line.add_child(panel)
	if wide:
		line.add_child(_cap(_key("next")))
	return line


## Una fila del creador: su nombre y lo elegido; la que tiene el cursor
## muestra abajo todas sus opciones.
func _row(r: Array, i: int, focused: bool) -> Control:
	var kind: String = r[1]
	var field: String = r[2]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(3.0))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", _px(6.0))
	head.custom_minimum_size.y = _px(32.0) if focused else _row_height()
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.add_child(head)
	head.add_child(_gap_x(BOARD_GROW.x * _u * 0.7 + (_px(10.0) if field in SUB_ROWS else 0.0)))
	var title := _text(String(r[0]).to_upper(), _px(15.0), Color.WHITE if focused else Color(1.0, 1.0, 1.0, 0.86))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	# A la derecha: lo elegido. Con el cursor en una fila de fotos, el nombre
	# va abajo de las fotos y acá queda cuál es de cuántas.
	var value := ""
	if kind == "slider":
		value = "%d%%" % roundi(float(data().get(field)) * 100.0)
	elif focused and kind == "option":
		value = "%d / %d" % [data().get_option(field) + 1, (CharacterData.FIELDS[field][1] as Array).size()]
	else:
		value = data().option_name(field).to_upper()
	var val := _text(value, _px(13.0), SOFT)
	if focused and kind != "option":
		val.add_theme_color_override("font_color", YELLOW)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	val.clip_text = true
	val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(val)
	if kind == "color" and not focused:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2.ONE * _px(14.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", _swatch_style(_colors(field)[data().get_option(field)], false, _px(14.0)))
		head.add_child(dot)
	head.add_child(_gap_x(_px(2.0)))
	head.gui_input.connect(func(ev: InputEvent) -> void:
		if _is_click(ev) and not is_ready:
			zone = Zone.ROWS
			row = i
			refresh()
	)
	if not focused:
		return box
	_focus_on(title, [title], [])
	_scroll_to = box
	match kind:
		"slider":
			box.add_child(_slider(r))
		"color":
			box.add_child(_swatches(r))
		_:
			box.add_child(_strip(r))
			var caption := _text(data().option_name(field).to_upper(), _px(13.0), YELLOW)
			caption.custom_minimum_size.y = _px(19.0)
			box.add_child(caption)
	box.add_child(_gap(_px(3.0)))
	return box


## Las opciones de la fila con su foto: la elegida marcada y las de al lado
## (la lista corre cuando hace falta).
func _strip(r: Array) -> Control:
	if not wide:
		return _strip_of_three(r)
	var field: String = r[2]
	var count: int = (CharacterData.FIELDS[field][1] as Array).size()
	var current := data().get_option(field)
	var gap := _px(5.0)
	var arrow := _px(14.0)
	var most := _strip_count()
	var tile := _strip_tile()
	var shown := mini(count, most)
	var first := clampi(current - shown / 2, 0, count - shown)
	var line := _line(gap)
	var less := _text("<", _px(16.0), SOFT if first > 0 else Color(1.0, 1.0, 1.0, 0.25))
	less.custom_minimum_size.x = arrow
	less.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clickable(less, func() -> void: change(r, -1))
	line.add_child(less)
	for k in shown:
		var i := first + k
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(tile, tile)
		panel.add_theme_stylebox_override("panel", _tile_style(i == current, i == current, _px(9.0)))
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(pic)
		if thumbs:
			thumbs.request(_variant(field, i), r[3], pic)
		_clickable(panel, func() -> void: set_value(r, i))
		line.add_child(panel)
	var more := _text(">", _px(16.0), SOFT if first + shown < count else Color(1.0, 1.0, 1.0, 0.25))
	more.custom_minimum_size.x = arrow
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clickable(more, func() -> void: change(r, 1))
	line.add_child(more)
	return line


## En los paneles angostos: la opción elegida, grande, al medio, y la
## anterior y la siguiente a los costados (la lista da la vuelta, igual que al
## pasar con izquierda / derecha).
func _strip_of_three(r: Array) -> Control:
	var field: String = r[2]
	var count: int = (CharacterData.FIELDS[field][1] as Array).size()
	var current := data().get_option(field)
	var shown: Array[int] = []
	if count >= 3:
		shown = [posmod(current - 1, count), current, posmod(current + 1, count)]
	else:
		shown.assign(range(count))
	var big := _strip_tile()
	var small := roundf(big * STRIP_SIDE)
	var lit := SOFT if count > 1 else Color(1.0, 1.0, 1.0, 0.25)
	var line := _line(_px(5.0))
	var less := _text("<", _px(16.0), lit)
	less.custom_minimum_size.x = _px(14.0)
	less.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clickable(less, func() -> void: change(r, -1))
	line.add_child(less)
	for i: int in shown:
		var side := big if i == current else small
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(side, side)
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		panel.add_theme_stylebox_override("panel", _tile_style(i == current, i == current, _px(9.0)))
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(pic)
		if thumbs:
			thumbs.request(_variant(field, i), r[3], pic)
		_clickable(panel, func() -> void: set_value(r, i))
		line.add_child(panel)
	var more := _text(">", _px(16.0), lit)
	more.custom_minimum_size.x = _px(14.0)
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clickable(more, func() -> void: change(r, 1))
	line.add_child(more)
	return line


## Cuántas fotos entran en la tira y de qué tamaño (en los paneles angostos,
## el de la elegida).
func _strip_count() -> int:
	return 5 if _cw < 500.0 else 7


func _strip_tile() -> float:
	if not wide:
		return STRIP_BIG
	var most := _strip_count()
	return minf(floorf((_cw - _px(14.0) * 2.0 - _px(5.0) * (most + 1)) / most), _px(64.0))


## Todos los colores de la fila a la vista; el elegido, más grande.
func _swatches(r: Array) -> Control:
	var field: String = r[2]
	var colors := _colors(field)
	var current := data().get_option(field)
	var gap := _px(5.0)
	# En los paneles angostos van en dos renglones, así son más grandes.
	var per_line: int = colors.size() if wide else ceili(colors.size() / 2.0)
	var side := minf(floorf((_cw - gap * (per_line + 1)) / per_line), _px(26.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(_px(2.0)))
	var line: HBoxContainer
	for i in colors.size():
		if i % per_line == 0:
			line = _line(gap)
			line.custom_minimum_size.y = side + _px(8.0)
			box.add_child(line)
		var on := i == current
		var sw := Panel.new()
		var tall: float = side + (_px(6.0) if on else 0)
		sw.custom_minimum_size = Vector2(side + (_px(3.0) if on else 0), tall)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.add_theme_stylebox_override("panel", _swatch_style(colors[i], on, side))
		_clickable(sw, func() -> void: set_value(r, i))
		line.add_child(sw)
	return box


## Barra (el cuerpo): de un extremo al otro, con sus nombres.
func _slider(r: Array) -> Control:
	var field: String = r[2]
	var ends: Array = CharacterSelect.SLIDER_ENDS[field]
	var line := _line(_px(8.0))
	line.add_child(_text(String(ends[0]).to_upper(), _px(12.0), SOFT))
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = float(data().get(field))
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(maxf(_cw * 0.36, 90.0), _px(14.0))
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.0, 0.0, 0.0, 0.35)
	track.set_corner_radius_all(7)
	var filled := StyleBoxFlat.new()
	filled.bg_color = team_color()
	filled.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", filled)
	bar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	bar.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not is_ready:
			data().set(field, clampf(snappedf(mb.position.x / maxf(bar.size.x, 1.0), SLIDER_STEP), 0.0, 1.0))
			_edited(r)
	)
	line.add_child(bar)
	line.add_child(_text(String(ends[1]).to_upper(), _px(12.0), SOFT))
	return line


## El personaje con esa opción cambiada (para la foto de la opción).
func _variant(field: String, i: int) -> CharacterData:
	var d := CharacterData.from_dict(data().to_dict())
	d.set(CharacterData.FIELDS[field][0], i)
	# Para ver los ojos y las cejas, la foto va sin anteojos; el peinado, sin
	# sombrero.
	if field in ["eyes", "extra"]:
		d.glasses_index = 0
	if field == "hair":
		d.hat_index = 0
	return d


## Colores de la lista del campo.
func _colors(field: String) -> Array:
	return CharacterSelect.COLOR_LISTS.get(field, CharacterData.ACCENT_COLORS)


## Agrega los dos botones de abajo: [título, ícono, color].
func _add_buttons(defs: Array) -> void:
	var gap := BOARD_GROW.x * _u * 2.0 + _px(10.0)
	var line := _line(gap)
	line.custom_minimum_size.y = _px(40.0)
	# Ya en el panel: recién ahí los textos saben cuánto miden.
	_content.add_child(line)
	var across := 0.0
	var reach := 0.0
	for i in defs.size():
		var def: Array = defs[i]
		var b := _text_button(def[0], def[1], def[2], _px(17.0 if wide else 15.5), func() -> void:
			zone = Zone.BUTTONS
			button = i
			_press(i)
		)
		line.add_child(b)
		var w := b.get_combined_minimum_size().x
		across += w
		reach = maxf(reach, _board_grow(w))
		if zone == Zone.BUTTONS and button == i:
			_focus_on(b, [b.get_child(1)], [b.get_child(0)])
	# En los paneles angostos, con menos aire entre los dos: la tabla que
	# marca al elegido no tiene que salirse del panel.
	if not wide:
		var room := _cw - across - maxf(reach - _edge(), 0.0) * 2.0
		line.add_theme_constant_override("separation", int(clampf(room, _px(20.0), gap)))


## Botón de texto con su ícono, sin caja.
func _text_button(title: String, icon: MenuIcon.Kind, color: Color, font_size: int, on_press: Callable) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", int(font_size * 0.45))
	var ic := MenuIcon.new()
	ic.kind = icon
	ic.color = color
	ic.custom_minimum_size = Vector2.ONE * font_size
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(ic)
	var l := _text(title.to_upper(), font_size, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(l)
	_clickable(box, on_press)
	return box


## La línea de abajo: las teclas, o el aviso de que se copió el personaje.
func _status(pairs: Array) -> Control:
	if _copied_time > 0.0:
		var l := _text("¡Personaje copiado!", _px(13.0), YELLOW)
		l.custom_minimum_size.y = _px(22.0)
		return l
	return _hints(pairs)


## Ayuda de teclas: [[tecla, qué hace], ...].
func _hints(pairs: Array) -> Control:
	var line := _line(_px(6.0))
	line.custom_minimum_size.y = _px(22.0)
	for p in pairs:
		line.add_child(_cap(p[0]))
		var l := _text(p[1], _px(13.0), SOFT)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(l)
		line.add_child(_gap_x(_px(4.0)))
	return line


## Nombre de la tecla o el botón del dispositivo de este panel.
func _key(action: String) -> String:
	var pad := device >= 0
	match action:
		"accept":
			return "A" if pad else "ESPACIO"
		"back":
			return "B" if pad else "ESC"
		"ready":
			return "START" if pad else "ENTER"
		"prev":
			return "LB" if pad else "Q"
		_:
			return "RB" if pad else "E"


# ---------------------------------------------------------------- por cuadro

func _process(delta: float) -> void:
	if _cam == null:
		return
	if _copied_time > 0.0:
		_copied_time -= delta
		if _copied_time <= 0.0:
			refresh()
	if _refresh_due:
		refresh_now()
	if _stale_frame >= 0:
		var waited := Time.get_ticks_msec() - _stale_since
		if Engine.get_process_frames() > _stale_frame or waited > AVATAR_WAIT_MS:
			_update_avatar()
	_move_board(delta)
	_move_camera(delta)


## La tabla sigue a lo elegido con un resorte, se inclina hacia donde va y
## flota; el texto que le queda encima pasa a oscuro.
func _move_board(delta: float) -> void:
	var settled := Engine.get_process_frames() > _built_frame
	if settled and _scroll and _scroll_to and is_instance_valid(_scroll_to):
		_scroll.ensure_control_visible(_scroll_to)
		_scroll_at = _scroll.scroll_vertical
		_scroll_to = null
	var k := 1.0 - exp(-delta * TINT_SPEED)
	var target: Control = _focus_node if is_instance_valid(_focus_node) else null
	_board_alpha = lerpf(_board_alpha, 1.0 if target else 0.0, k)
	var mat := board.material as ShaderMaterial
	mat.set_shader_parameter("alpha", _board_alpha)
	if target and settled and target.size.x > 1.0:
		var goal := target.global_position - global_position + target.size * 0.5
		var grow := BOARD_GROW * _u
		if is_ready:
			grow *= 1.5
		grow.x = maxf(grow.x, _board_grow(target.size.x))
		var goal_size := target.size + grow * 2.0
		if _board_size == Vector2.ZERO or _board_alpha < 0.05:
			_board_pos = goal
			_board_vel = Vector2.ZERO
			_board_size = goal_size
		else:
			var damping := 2.0 * sqrt(BOARD_STIFFNESS) * BOARD_DAMPING
			var h := minf(delta, 1.0 / 30.0) * 0.5
			for i in 2:
				_board_vel += ((goal - _board_pos) * BOARD_STIFFNESS - _board_vel * damping) * h
				_board_pos += _board_vel * h
			_board_size = _board_size.lerp(goal_size, k)
		# El texto se oscurece cuando la tabla ya está llegando.
		var near := 1.0 - clampf((_board_pos.distance_to(goal) - 6.0) / 40.0, 0.0, 1.0)
		_tone = minf(lerpf(_tone, 1.0, k), near) if near < _tone else lerpf(_tone, near, k)
		_apply_tone()
	var t := Time.get_ticks_msec() / 1000.0 + index * 0.7
	var full := _board_size + Vector2.ONE * BOARD_PAD * 2.0
	board.size = full
	board.pivot_offset = full * 0.5
	board.position = _board_pos - full * 0.5 + Vector2(0.0, sin(t * BOB_SPEED) * BOB_HEIGHT)
	var tilt := clampf((_board_vel.y - _board_vel.x * 0.4) * TILT_PER_SPEED, -TILT_MAX, TILT_MAX)
	board.rotation = tilt + sin(t * BOB_SPEED * 0.7) * ROCK_ANGLE
	mat.set_shader_parameter("rect_size", full)


## Cuánto sobresale la tabla a cada lado de algo de ese ancho: más con textos
## largos, así el grip de la cola no los tapa.
func _board_grow(across: float) -> float:
	return maxf(BOARD_GROW.x * _u, across * 0.17 + 6.0)


## Los textos de lo elegido: blancos con sombra sobre el panel, tinta sin
## sombra arriba de la tabla.
func _apply_tone() -> void:
	var shadow := Color(TEXT_SHADOW, TEXT_SHADOW.a * (1.0 - _tone))
	for pair in _focus_labels:
		var l: Label = pair[0]
		if not is_instance_valid(l):
			continue
		l.add_theme_color_override("font_color", (pair[1] as Color).lerp(INK, _tone))
		l.add_theme_color_override("font_shadow_color", shadow)
	for pair in _focus_icons:
		var ic: MenuIcon = pair[0]
		if is_instance_valid(ic):
			ic.color = (pair[1] as Color).lerp(INK, _tone)


## La cámara encuadra el cuerpo entero, la cara o la tabla según la pestaña,
## y el surfista gira solo (o con el stick derecho / arrastrando el mouse).
func _move_camera(delta: float) -> void:
	var view: int = View.BODY
	var editing := joined() and not is_ready and step == Step.EDIT
	if editing:
		view = TABS[tab][2]
		if view == View.FACE and _row_field() in BODY_ROWS:
			view = View.BODY
	_face = move_toward(_face, 1.0 if view == View.FACE else 0.0, delta * 3.0)
	_deck = move_toward(_deck, 1.0 if view == View.BOARD else 0.0, delta * 3.0)
	var aspect := maxf(_view.size.x, 1.0) / maxf(_view.size.y, 1.0)
	var reach := tan(deg_to_rad(CAM_FOV * 0.5))
	var dist := maxf(BODY_HALF_HEIGHT / reach, BODY_HALF_WIDTH / (reach * aspect))
	var eye := Vector3(0.0, 1.65, dist)
	var at := Vector3(0.0, 1.3, 0.0)
	var head_y := _avatar.head_center().y
	var head_r := _avatar.head_radius()
	var zf := smoothstep(0.0, 1.0, _face)
	var face_dist := maxf(1.9 + head_r * 4.9, FACE_HALF_WIDTH / (reach * aspect))
	eye = eye.lerp(Vector3(0.0, head_y + 0.05, face_dist), zf)
	at = at.lerp(Vector3(0.0, head_y - 0.1, 0.0), zf)
	var zb := smoothstep(0.0, 1.0, _deck)
	# La tabla sola, desde arriba: parada en las vistas altas y acostada en
	# las anchas, así entra lo más grande posible.
	var upright := aspect < 1.0
	var deck_dist := maxf(
		(DECK_LONG if upright else DECK_SHORT) / reach,
		(DECK_SHORT * 1.2 if upright else DECK_LONG * 1.1) / (reach * aspect)
	)
	eye = eye.lerp(Vector3(0.0, deck_dist * 0.79, deck_dist * 0.62), zb)
	at = at.lerp(Vector3(0.0, -0.05, 0.0), zb)
	_avatar.visible = _deck < 0.5
	_cam.transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)
	# Giro a mano: el stick derecho del mando de este panel.
	if device >= 0:
		var stick := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
		if absf(stick) > 0.25:
			_pivot.rotation.y += stick * delta * 3.2
			_manual_time = 2.5
	_manual_time = maxf(_manual_time - delta, 0.0)
	if _manual_time <= 0.0 and not _dragging:
		var t := Time.get_ticks_msec() * 0.001 + index * 1.3
		if view == View.FACE:
			_turn_to(-0.35 + sin(t) * 0.35, delta)
		elif view == View.BOARD:
			_turn_to((0.0 if upright else PI * 0.5) + sin(t * 0.9) * 0.3, delta)
		elif editing and view == View.BODY:
			_turn_to(-0.3 + sin(t * 0.8) * 0.75, delta)
		elif is_ready:
			_turn_to(-0.35 + sin(t * 1.4) * 0.25, delta)
		else:
			_pivot.rotation.y += delta * 0.6
	# Un saltito al cambiar algo.
	_pop = move_toward(_pop, 0.0, delta / 0.22)
	_pivot.scale = Vector3.ONE * (1.0 + 0.05 * sin(_pop * PI))


func _turn_to(angle: float, delta: float) -> void:
	_pivot.rotation.y = lerp_angle(_pivot.rotation.y, angle, 1.0 - exp(-4.0 * delta))


## 0 = lejos ... 1 = encima de la cara (para tests).
func zoom() -> float:
	return _face


# ---------------------------------------------------------------- piezas

## Lo que la tabla tiene que marcar, con los textos e íconos que le quedan
## encima.
func _focus_on(node: Control, labels: Array, icons: Array) -> void:
	_focus_node = node
	_focus_labels = []
	for l in labels:
		_focus_labels.append([l, (l as Label).get_theme_color("font_color")])
	_focus_icons = []
	for ic in icons:
		_focus_icons.append([ic, (ic as MenuIcon).color])


func _px(base: float) -> int:
	return roundi(base * _u)


## Texto blanco con una sombra suave (sin contorno).
func _text(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(1, font_size / 12))
	l.add_theme_constant_override("shadow_outline_size", maxi(2, font_size / 6))
	return l


## Una tecla o un botón del mando, dibujado como tecla.
func _cap(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", _px(12.0))
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.9)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 1.0
	sb.border_width_bottom = 2
	sb.border_color = Color(0.62, 0.68, 0.82)
	l.add_theme_stylebox_override("normal", sb)
	l.custom_minimum_size.x = _px(20.0)
	return l


## Renglón centrado.
func _line(gap: float) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", int(gap))
	return line


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _gap_x(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = w
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Fondo de un cuadrado: el elegido lleva el borde del color del jugador (más
## grueso si el cursor está ahí).
func _tile_style(on: bool, strong: bool, radius: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = TILE_ON if on else TILE
	sb.set_corner_radius_all(int(radius))
	sb.set_content_margin_all(3.0)
	if on:
		sb.set_border_width_all(4 if strong else 3)
		sb.border_color = team_color() if strong else Color(team_color(), 0.7)
	return sb


## Un color de la paleta: redondo; el elegido, con borde blanco y sombra.
func _swatch_style(color: Color, on: bool, side: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(side * 0.5 + 4.0))
	sb.set_border_width_all(3 if on else 1)
	sb.border_color = Color.WHITE if on else Color(0.0, 0.0, 0.0, 0.25)
	if on:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		sb.shadow_size = 4
	return sb


func _clickable(c: Control, on_click: Callable) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.gui_input.connect(func(ev: InputEvent) -> void:
		if _is_click(ev) and joined():
			on_click.call()
	)


static func _is_click(ev: InputEvent) -> bool:
	var mb := ev as InputEventMouseButton
	return mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
