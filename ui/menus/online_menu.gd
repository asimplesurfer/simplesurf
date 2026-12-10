class_name OnlineMenu
extends Control
## El menú Online (ver ONLINE.md), en pasos:
##   - NAME: cómo te llamás (así te ven los demás).
##   - LOBBY: armar una partida, unirse con un código o elegir una de la
##     lista de partidas abiertas.
##   - CODE: escribir el código de 4 números que te pasaron.
##   - ROOM: la sala: el código, quiénes están y la partida; quien la armó
##     la larga (o la cambia), los demás esperan.
## El surfista se elige entre NAME y LOBBY (en "Elegí tu surfista") y la
## partida se arma en MatchSetup (modo Online). Todo eso lo lleva
## CharacterSelect, que le pasa lo que toca el jugador (move, accept, back,
## start y las teclas para escribir: ver key_input).

## Terminó de escribir su nombre.
signal name_done
## Quiere volver (desde el nombre o la lista).
signal back_requested
## Armar una partida (o cambiar la de la sala): la pantalla de la partida.
signal setup_requested
## Quien armó la partida la largó: esta es la carrera (también en las otras compus).
signal race_started(config: RaceConfig)

enum Step { NAME, LOBBY, CODE, ROOM }
## Qué devuelve key_input: nada que ver, ya la usó, o es para el cuadro de texto.
enum KeyUse { NONE, USED, TYPING }

const YELLOW := MenuKit.YELLOW
const SOFT := MenuKit.SOFT
const CODE_LEN := 4
## Cada cuánto se pide de nuevo la lista de partidas abiertas (s).
const LIST_EVERY := 2.0
## Las opciones de la izquierda de la lista.
const LOBBY_OPTIONS := ["Crear partida", "Unirse con código", "Cambiar de nombre"]

var step: Step = Step.NAME
## true: las ayudas nombran los botones del mando (si no, las teclas).
var pad: bool = false
## La conexión (la de todo el juego; en los tests, otra).
var client: OnlineClient
## LOBBY: 0 = las opciones de la izquierda, 1 = la lista de la derecha.
var column: int = 0
var option: int = 0
var pick: int = 0
## Las partidas abiertas (lo que mandó el servidor).
var rooms: Array = []
## CODE: los números escritos y dónde está el cursor.
var digits: Array[int] = []
var digit_at: int = 0
## ROOM: el botón con el cursor (ver _room_buttons).
var room_button: int = 0
## Lo último que salió mal (se muestra abajo).
var notice: String = ""

var _cursor: BoardCursor
var _name_edit: LineEdit
var _list_timer: float = 0.0
var _refresh_due: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if client == null:
		client = OnlineClient.shared(get_tree())
	client.status_changed.connect(_on_status)
	client.rooms_listed.connect(_on_rooms)
	client.room_changed.connect(_on_room)
	client.room_closed.connect(_on_room_closed)
	client.failed.connect(_on_failed)
	client.message.connect(_on_message)
	_build()


func _exit_tree() -> void:
	if client == null:
		return
	for pair in [
		[client.status_changed, _on_status], [client.rooms_listed, _on_rooms], [client.room_changed, _on_room],
		[client.room_closed, _on_room_closed], [client.failed, _on_failed], [client.message, _on_message],
	]:
		if (pair[0] as Signal).is_connected(pair[1]):
			(pair[0] as Signal).disconnect(pair[1])


## Lo de esta compu en la sala: el surfista del J1.
static func my_data() -> Dictionary:
	return {"c": GameSettings.character_for(0).to_dict()}


## Lo que se muestra de la partida en la lista y en la sala.
static func room_info() -> Dictionary:
	var map := TrackMap.for_layout(GameSettings.track_layout)
	return {
		"map": map.id, "map_name": map.name, "laps": GameSettings.race_laps_now(),
		"bots": mini(GameSettings.bot_count, map.max_bots), "level": GameSettings.bot_level,
		"weather": GameSettings.weather, "time": GameSettings.time_of_day,
	}


func set_step(s: Step) -> void:
	step = s
	notice = ""
	column = 0
	option = 0
	room_button = 0
	if s == Step.CODE:
		digits.clear()
		digit_at = 0
	if s in [Step.LOBBY, Step.CODE, Step.ROOM]:
		_connect()
	if s == Step.LOBBY:
		_list_timer = 0.0
	_build()


func _connect() -> void:
	client.player_name = OnlineClient.clean_name(GameSettings.online_name)
	if client.status == OnlineClient.Status.OFFLINE:
		if not client.go_online():
			notice = OnlineClient.error_text(client.last_error)


# ---------------------------------------------------------------- acciones

func move(dir: Vector2i) -> void:
	match step:
		Step.LOBBY:
			if dir.x != 0:
				column = clampi(column + dir.x, 0, 1 if not rooms.is_empty() else 0)
			elif column == 0:
				option = clampi(option + dir.y, 0, LOBBY_OPTIONS.size() - 1)
			else:
				pick = clampi(pick + dir.y, 0, maxi(rooms.size() - 1, 0))
		Step.CODE:
			if dir.x != 0:
				digit_at = clampi(digit_at + dir.x, 0, CODE_LEN - 1)
			elif dir.y != 0:
				while digits.size() <= digit_at:
					digits.append(0)
				digits[digit_at] = posmod(digits[digit_at] - dir.y, 10)
		Step.ROOM:
			var count := _room_buttons().size()
			if dir.x != 0:
				room_button = clampi(room_button + dir.x, 0, count - 1)
		_:
			return
	_tick(1.3)
	refresh()


func accept() -> void:
	match step:
		Step.NAME:
			_finish_name()
			return
		Step.LOBBY:
			if column == 1 and pick < rooms.size():
				join(str(rooms[pick].get("code", "")))
			else:
				_lobby_option(option)
		Step.CODE:
			if digits.size() >= CODE_LEN:
				join(code_text())
			else:
				digit_at = mini(digits.size(), CODE_LEN - 1)
		Step.ROOM:
			var buttons := _room_buttons()
			(buttons[clampi(room_button, 0, buttons.size() - 1)][1] as Callable).call()
			return
	_tick(1.0)
	refresh()


## Start / ENTER: en la sala, larga (quien la armó); en el código, se une.
func start() -> void:
	match step:
		Step.ROOM:
			if client.is_host():
				start_race()
		Step.CODE:
			accept()
		Step.NAME:
			_finish_name()
		_:
			accept()


func back() -> void:
	match step:
		Step.NAME:
			back_requested.emit()
		Step.LOBBY:
			back_requested.emit()
		Step.CODE:
			set_step(Step.LOBBY)
		Step.ROOM:
			leave()


## Lo que se escribe: el nombre (en el cuadro de texto) y los números del
## código. Devuelve si la tecla ya la usó, si es para el cuadro de texto o
## si no tiene nada que ver (y sigue como siempre).
func key_input(event: InputEventKey) -> KeyUse:
	if not event.pressed:
		return KeyUse.TYPING if step == Step.NAME else KeyUse.NONE
	match step:
		Step.NAME:
			match event.physical_keycode:
				KEY_ENTER, KEY_KP_ENTER:
					_finish_name()
					return KeyUse.USED
				KEY_ESCAPE:
					back()
					return KeyUse.USED
			return KeyUse.TYPING
		Step.CODE:
			var n := _digit_of(event)
			if n >= 0:
				type_digit(n)
				return KeyUse.USED
			if event.physical_keycode == KEY_BACKSPACE:
				erase_digit()
				return KeyUse.USED
			if event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
				accept()
				return KeyUse.USED
	return KeyUse.NONE


static func _digit_of(event: InputEventKey) -> int:
	if event.unicode >= 48 and event.unicode <= 57:
		return event.unicode - 48
	if event.unicode == 0 and event.keycode >= KEY_0 and event.keycode <= KEY_9:
		return event.keycode - KEY_0
	if event.physical_keycode >= KEY_KP_0 and event.physical_keycode <= KEY_KP_9:
		return event.physical_keycode - KEY_KP_0
	return -1


func type_digit(n: int) -> void:
	while digits.size() <= digit_at:
		digits.append(0)
	digits[digit_at] = n
	digit_at = mini(digit_at + 1, CODE_LEN - 1)
	if digits.size() > CODE_LEN:
		digits.resize(CODE_LEN)
	notice = ""
	_tick(1.3)
	refresh()


func erase_digit() -> void:
	if digits.size() > digit_at:
		digits.resize(digit_at)
	elif digit_at > 0:
		digit_at -= 1
		digits.resize(digit_at)
	_tick(1.0)
	refresh()


func code_text() -> String:
	var t := ""
	for d in digits:
		t += str(d)
	return t


func _finish_name() -> void:
	var typed := _name_edit.text if _name_edit else GameSettings.online_name
	GameSettings.online_name = OnlineClient.clean_name(typed)
	GameSettings.save_settings()
	client.set_player_name(GameSettings.online_name)
	_tick(1.0)
	name_done.emit()


func _lobby_option(i: int) -> void:
	match i:
		0:
			if not client.is_online():
				_retry()
				return
			setup_requested.emit()
		1:
			set_step(Step.CODE)
		2:
			set_step(Step.NAME)


## Sin conexión: se vuelve a intentar (y se avisa por qué no anda).
func _retry() -> void:
	if client.status == OnlineClient.Status.OFFLINE:
		_connect()
	if notice == "":
		notice = "Conectando con el servidor..." if client.status == OnlineClient.Status.CONNECTING \
			else OnlineClient.error_text(client.last_error)
	refresh()


func join(code: String) -> void:
	if not client.is_online():
		_retry()
		return
	notice = "Entrando a la partida %s..." % code
	client.join_room(code, my_data())
	refresh()


## Arma la sala con lo elegido en la pantalla de la partida (o, si ya está
## en una, la cambia).
func host_or_update() -> void:
	var info := room_info()
	var most := RaceConfig.online_capacity(GameSettings.track_layout)
	if not client.is_online():
		set_step(Step.LOBBY)
		notice = OnlineClient.error_text(client.last_error if client.last_error != "" else "offline")
		refresh()
		return
	if client.in_room() and client.is_host():
		client.update_room({"open": GameSettings.online_open, "max": most, "info": info})
		set_step(Step.ROOM)
		return
	notice = "Armando la partida..."
	client.host_room(GameSettings.online_open, most, info, my_data())
	set_step(Step.ROOM)


func leave() -> void:
	client.leave_room()
	set_step(Step.LOBBY)


## Quien armó la partida la larga: le manda la carrera a los demás y arranca.
func start_race() -> void:
	if not client.is_host():
		return
	var config := RaceConfig.online_race(client.members(), client.my_id)
	client.update_room({"started": true})
	client.send_all({"k": "start", "cfg": config.to_net()})
	race_started.emit(config)


# ---------------------------------------------------------------- lo que avisa el servidor

func _on_status() -> void:
	if client.is_online() and step == Step.LOBBY:
		client.list_rooms()
	refresh()


func _on_rooms(list: Array) -> void:
	rooms = []
	for r: Variant in list:
		if r is Dictionary:
			rooms.append(r)
	pick = clampi(pick, 0, maxi(rooms.size() - 1, 0))
	if rooms.is_empty():
		column = 0
	if step == Step.LOBBY:
		refresh()


func _on_room(_room: Dictionary) -> void:
	if client.in_room() and step in [Step.LOBBY, Step.CODE]:
		set_step(Step.ROOM)
		return
	if client.in_room() and step == Step.ROOM and notice.begins_with("Armando"):
		notice = ""
	refresh()


func _on_room_closed(why: String) -> void:
	if step == Step.ROOM:
		set_step(Step.LOBBY)
		notice = "Se fue quien armó la partida." if why == "host_left" else OnlineClient.error_text("offline")
		refresh()


func _on_failed(what: String) -> void:
	notice = OnlineClient.error_text(what)
	if step == Step.ROOM and not client.in_room():
		set_step(Step.CODE if what in ["no_room", "full", "started", "version"] else Step.LOBBY)
		notice = OnlineClient.error_text(what)
	refresh()


func _on_message(from: int, d: Dictionary) -> void:
	if str(d.get("k", "")) != "start" or not client.in_room() or from != int(client.room.get("host", 0)):
		return
	var config := RaceConfig.from_net(d.get("cfg", {}), client.my_id)
	if config == null:
		notice = OnlineClient.error_text("version")
		refresh()
		return
	race_started.emit(config)


func _process(delta: float) -> void:
	if step == Step.LOBBY and client.is_online():
		_list_timer -= delta
		if _list_timer <= 0.0:
			_list_timer = LIST_EVERY
			client.list_rooms()
	if _refresh_due:
		_refresh_due = false
		_build()


func _tick(pitch: float) -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play("trick_tick", -16.0, pitch)


# ---------------------------------------------------------------- armado

## Pide rearmar lo que se ve (una sola vez por cuadro).
func refresh() -> void:
	_refresh_due = true


func _build() -> void:
	var typed := _name_edit.text if _name_edit else ""
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_name_edit = null
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 40.0
	root.offset_right = -40.0
	root.offset_top = 10.0
	root.offset_bottom = -14.0
	root.add_theme_constant_override("separation", 10)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var title := MenuKit.title("ONLINE" if step != Step.ROOM else "PARTIDA ONLINE", 38)
	title.name = "Title"
	title.custom_minimum_size.y = 50.0
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(title)
	var card := Control.new()
	card.name = "Card"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(card)
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", MenuKit.panel_style(22.0))
	card.add_child(bg)
	_cursor = BoardCursor.new()
	card.add_child(_cursor)
	var wrap := MarginContainer.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		wrap.add_theme_constant_override(side, 26)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(wrap)
	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 10)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(content)
	match step:
		Step.NAME:
			_build_name(content, typed)
		Step.LOBBY:
			_build_lobby(content)
		Step.CODE:
			_build_code(content)
		Step.ROOM:
			_build_room(content)
	var status := MenuKit.text(_status_line(), 15, SOFT)
	status.name = "Status"
	root.add_child(status)
	root.add_child(MenuKit.hints(_hints()))


func _status_line() -> String:
	if notice != "":
		return notice
	match client.status:
		OnlineClient.Status.CONNECTING:
			return "Conectando con el servidor..."
		OnlineClient.Status.ONLINE:
			return "Conectado como %s" % client.player_name
	if step == Step.NAME:
		return ""
	return OnlineClient.error_text(client.last_error) if client.last_error != "" else "Sin conexión"


func _hints() -> Array:
	match step:
		Step.NAME:
			return [["ENTER", "seguir"], ["ESC", "volver"]]
		Step.CODE:
			return [["0-9", "escribir"], [MenuKit.key_name("accept", pad), "entrar"], [MenuKit.key_name("back", pad), "volver"]]
		Step.ROOM:
			if client.is_host():
				return [[MenuKit.key_name("start", pad), "¡a surfear!"], [MenuKit.key_name("back", pad), "salir"]]
			return [[MenuKit.key_name("back", pad), "salir"]]
	return [[MenuKit.key_name("accept", pad), "elegir"], [MenuKit.key_name("back", pad), "volver"]]


func _heading(words: String, size: int = 24, color: Color = Color.WHITE) -> Label:
	var l := MenuKit.text(words, size, color)
	l.custom_minimum_size.y = size + 12.0
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _build_name(content: VBoxContainer, typed: String) -> void:
	content.add_child(MenuKit.spacer())
	content.add_child(_heading("¿CÓMO TE LLAMÁS?", 30))
	content.add_child(_heading("Así te van a ver los demás.", 17, SOFT))
	var edit := LineEdit.new()
	edit.name = "NameEdit"
	edit.max_length = OnlineClient.NAME_MAX
	edit.text = typed if typed != "" else GameSettings.online_name
	edit.placeholder_text = "Tu nombre"
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.custom_minimum_size = Vector2(420.0, 64.0)
	edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	edit.add_theme_font_size_override("font_size", 30)
	var sb := MenuKit.tile_style(true, true, 14.0, 8.0)
	edit.add_theme_stylebox_override("normal", sb)
	edit.add_theme_stylebox_override("focus", sb)
	edit.text_submitted.connect(func(_t: String) -> void: _finish_name())
	content.add_child(edit)
	_name_edit = edit
	content.add_child(MenuKit.spacer())
	var line := MenuKit.line(64.0)
	line.add_child(_button("Volver", MenuIcon.Kind.BACK, Color.WHITE, back, false))
	line.add_child(_button("Seguir", MenuIcon.Kind.CHECK, YELLOW, _finish_name, false))
	content.add_child(line)
	edit.caret_column = edit.text.length()
	# (Cuando ya está en pantalla; si se rearmó antes, ese ya no está.)
	(func() -> void:
		if is_instance_valid(edit) and edit.is_inside_tree():
			edit.grab_focus()
	).call_deferred()


func _build_lobby(content: VBoxContainer) -> void:
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 40)
	content.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 380.0
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	left.add_child(_heading("HOLA, %s" % GameSettings.online_name.to_upper(), 22, YELLOW))
	left.add_child(MenuKit.gap(6.0))
	for i in LOBBY_OPTIONS.size():
		var on := column == 0 and option == i
		var row := _option_row(LOBBY_OPTIONS[i], on)
		MenuKit.clickable(row, func() -> void:
			column = 0
			option = i
			_lobby_option(i)
			refresh()
		)
		left.add_child(row)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(_heading("PARTIDAS ABIERTAS", 22))
	if not client.is_online():
		right.add_child(_heading("(Sin conexión)", 17, SOFT))
	elif rooms.is_empty():
		right.add_child(_heading("No hay ninguna. ¡Armá una!", 17, SOFT))
	for i in rooms.size():
		var r: Dictionary = rooms[i]
		var row := _room_row(r, column == 1 and pick == i)
		MenuKit.clickable(row, func() -> void:
			column = 1
			pick = i
			join(str(r.get("code", "")))
		)
		right.add_child(row)


## Una opción de la lista de la izquierda.
func _option_row(words: String, on: bool) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 52.0
	var sb := MenuKit.tile_style(on, on, 12.0, 8.0)
	sb.content_margin_left = 34.0
	panel.add_theme_stylebox_override("panel", sb)
	var l := MenuKit.text(words.to_upper(), 21, Color.WHITE if on else SOFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(l)
	if on:
		_cursor.point_at(l, [l])
	return panel


## Una partida de la lista: quién la armó, el mapa y cuántos hay.
func _room_row(r: Dictionary, on: bool) -> Control:
	var info: Dictionary = r.get("info", {}) if r.get("info") is Dictionary else {}
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 50.0
	var sb := MenuKit.tile_style(on, on, 12.0, 8.0)
	sb.content_margin_left = 34.0
	sb.content_margin_right = 16.0
	panel.add_theme_stylebox_override("panel", sb)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	panel.add_child(line)
	var who := MenuKit.text(str(r.get("host", "?")).to_upper(), 19, Color.WHITE if on else SOFT)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	line.add_child(who)
	var map := MenuKit.text(str(info.get("map_name", "")).to_upper(), 15, SOFT)
	line.add_child(map)
	var count := MenuKit.text("%d/%d" % [int(r.get("people", 0)), int(r.get("max", 0))], 17, YELLOW)
	line.add_child(count)
	if int(r.get("ver", 0)) != client.version:
		var old := MenuKit.text("otra versión", 13, SOFT)
		line.add_child(old)
	if on:
		_cursor.point_at(who, [who])
	return panel


func _build_code(content: VBoxContainer) -> void:
	content.add_child(MenuKit.spacer())
	content.add_child(_heading("ESCRIBÍ EL CÓDIGO DE LA PARTIDA", 28))
	content.add_child(_heading("Son 4 números: te los pasa quien la armó.", 17, SOFT))
	var line := MenuKit.line(16.0)
	line.name = "Digits"
	for i in CODE_LEN:
		var on := i == digit_at
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(84.0, 104.0)
		panel.add_theme_stylebox_override("panel", MenuKit.tile_style(on, on, 16.0))
		var l := MenuKit.text(str(digits[i]) if i < digits.size() else "", 58, YELLOW if on else Color.WHITE)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(l)
		MenuKit.clickable(panel, func() -> void:
			digit_at = i
			refresh()
		)
		line.add_child(panel)
	content.add_child(line)
	content.add_child(MenuKit.spacer())
	var buttons := MenuKit.line(64.0)
	buttons.add_child(_button("Volver", MenuIcon.Kind.BACK, Color.WHITE, back, false))
	buttons.add_child(_button("Entrar", MenuIcon.Kind.CHECK, YELLOW, accept, false))
	content.add_child(buttons)


## Los botones de la sala: [texto, qué hace, ícono, color].
func _room_buttons() -> Array:
	var out := []
	if client.is_host():
		out.append(["¡A surfear!", start_race, MenuIcon.Kind.CHECK, YELLOW])
		out.append(["Cambiar la partida", func() -> void: setup_requested.emit(), MenuIcon.Kind.SETTINGS, Color.WHITE])
	out.append(["Salir", leave, MenuIcon.Kind.BACK, Color.WHITE])
	return out


func _build_room(content: VBoxContainer) -> void:
	var room := client.room
	var info: Dictionary = room.get("info", {}) if room.get("info") is Dictionary else {}
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 40)
	content.add_child(cols)
	# A la izquierda: el código y la partida.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 440.0
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	if room.is_empty():
		left.add_child(_heading("Armando la partida..." if notice == "" else notice, 22, SOFT))
	else:
		left.add_child(_heading("CÓDIGO", 18, SOFT))
		var code := MenuKit.title(client.room_code(), 64, YELLOW)
		code.name = "Code"
		left.add_child(code)
		left.add_child(_heading("Abierta: aparece en la lista" if bool(room.get("open", false))
			else "Privada: pasales el código", 16, SOFT))
		left.add_child(MenuKit.gap(8.0))
		var map_id := str(info.get("map", ""))
		var photo := MenuPhotos.map(map_id) if map_id != "" else null
		if photo:
			var pic := MenuKit.picture(photo, 14.0)
			pic.custom_minimum_size = Vector2(320.0, 200.0)
			pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			left.add_child(pic)
		left.add_child(_heading(str(info.get("map_name", "")).to_upper(), 22))
		left.add_child(_heading(_room_summary(info), 15, SOFT))
	# A la derecha: quiénes están.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	var people := client.members()
	right.add_child(_heading("SURFISTAS (%d/%d)" % [people.size(), int(room.get("max", 0))], 22))
	for m: Dictionary in people:
		var id := int(m.get("id", 0))
		var tags := []
		if id == int(room.get("host", 0)):
			tags.append("armó la partida")
		if id == client.my_id:
			tags.append("vos")
		var words := str(m.get("name", "?")).to_upper()
		if not tags.is_empty():
			words += "  (%s)" % ", ".join(tags)
		var l := MenuKit.text(words, 19, YELLOW if id == client.my_id else Color.WHITE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.custom_minimum_size.y = 34.0
		right.add_child(l)
	right.add_child(MenuKit.spacer())
	if not room.is_empty() and not client.is_host():
		right.add_child(_heading("Esperando a que %s largue..." % client.member_name(int(room.get("host", 0))), 16, SOFT))
	var line := MenuKit.line(48.0)
	line.name = "Buttons"
	var buttons := _room_buttons()
	room_button = clampi(room_button, 0, buttons.size() - 1)
	for i in buttons.size():
		var b: Array = buttons[i]
		line.add_child(_button(b[0], b[2], b[3], b[1], i == room_button))
	content.add_child(line)


static func _room_summary(info: Dictionary) -> String:
	var laps := int(info.get("laps", 1))
	var bots := int(info.get("bots", 0))
	var level := int(info.get("level", 1))
	var levels: Array = AIDifficulty.NAMES.duplicate()
	levels.append(AIDifficulty.MIXED_NAME)
	var rivals := "sin bots" if bots == 0 else "hasta %d %s (%s)" % [
		bots, "bot" if bots == 1 else "bots", String(levels[clampi(level, 0, levels.size() - 1)]).to_lower()]
	var weather := int(info.get("weather", 0))
	var time := int(info.get("time", 0))
	return "%d %s · %s\n%s · %s" % [laps, "vuelta" if laps == 1 else "vueltas", rivals,
		GameSettings.WEATHER_NAMES[clampi(weather, 0, GameSettings.WEATHER_NAMES.size() - 1)],
		GameSettings.TIME_NAMES[clampi(time, 0, GameSettings.TIME_NAMES.size() - 1)]]


## Un botón (ícono y texto); `on`: tiene el cursor.
func _button(words: String, icon: MenuIcon.Kind, color: Color, on_press: Callable, on: bool) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	box.custom_minimum_size.y = 44.0
	var ic := MenuIcon.new()
	ic.kind = icon
	ic.color = color
	ic.custom_minimum_size = Vector2.ONE * 20.0
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(ic)
	var l := MenuKit.text(words.to_upper(), 20, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(l)
	MenuKit.clickable(box, on_press)
	if on:
		_cursor.point_at(box, [l], [ic])
	return box
