class_name MatchSetup
extends Control
## "Armá la partida": lo que se elige de la partida del modo que ya se eligió
## en el menú principal, con el estilo de "Elegí tu surfista". A la izquierda,
## la foto grande del mapa elegido con el resumen de la partida; a la
## derecha, un panel con pestañas:
##   - Mapa: una grilla con la foto de cada mapa (moverse lo elige).
##   - Reglas: vueltas, bots, dificultad, olas, tiempo... según el modo.
##   - Ambiente: el clima y la hora (con foto) y la música.
## Cada modo muestra solo lo suyo (ver _make_tabs).
##
## Los controles son los del creador: flechas / stick para moverse y cambiar,
## Q E / LB RB cambian de pestaña, A / ESPACIO sigue adelante, B / ESC vuelve
## a los surfistas y Start / ENTER arranca. Lo maneja CharacterSelect, que le
## pasa lo que toca cualquiera de los jugadores.

signal start_requested
signal back_requested

## Dónde está el cursor: las pestañas, la grilla de mapas, las filas de la
## pestaña o los botones de abajo.
enum Zone { TABS, GRID, ROWS, BUTTONS }

const TITLES := ["Armá la carrera", "Contrarreloj", "Modo trucos", "Modo sumo", "Modo libre", "Partida online"]
const YELLOW := MenuKit.YELLOW
const SOFT := MenuKit.SOFT
## Ancho de la vista de la izquierda, márgenes de la pantalla y del panel.
const STAGE := 480.0
const MARGIN := 20.0
const PAD := 22.0
## La foto grande (16:10).
const PHOTO := Vector2(440.0, 275.0)
## Cuánto se oscurece o se tiñe la foto del mapa con cada hora y con tormenta.
const TIME_TINTS := [Color.WHITE, Color(1.0, 0.8, 0.68), Color(0.42, 0.5, 0.82)]
const STORM_TINT := Color(0.72, 0.76, 0.84)

## El modo que se arma (GameSettings.GameMode).
var mode: int = GameSettings.GameMode.RACE
var tab: int = 0
var row: int = 0
var zone: Zone = Zone.GRID
## Botón de abajo con el cursor: 0 = volver a los surfistas, 1 = arrancar.
var button: int = 1
## true: las ayudas nombran los botones del mando (si no, las teclas).
var pad: bool = false
## Cuántas veces se rearmó el contenido (para los tests).
var content_builds: int = 0
## Online: ya hay sala (el botón de arrancar la actualiza en vez de armarla).
var in_room: bool = false

var _tabs: Array = []
var _cursor: BoardCursor
var _content: VBoxContainer
var _cw: float = 680.0
var _photo_box: Control
var _name: Label
var _lines: VBoxContainer
var _refresh_due: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_tabs = _make_tabs()
	zone = Zone.GRID if _is_grid(0) else Zone.ROWS
	_build()


# ---------------------------------------------------------------- lo que se elige

## Las pestañas del modo: [{name, icon, grid | rows}]. La grilla:
## {items: [{name, photo, map, note}], get, set}. Cada fila: {title, kind
## ("photos", "chips" o "number"), names, photos, get, set, note}.
func _make_tabs() -> Array:
	var tabs := []
	var rules := []
	var ambience := []
	var levels: Array = AIDifficulty.NAMES.duplicate()
	levels.append(AIDifficulty.MIXED_NAME)
	var weather_row := {
		"title": "Clima", "kind": "photos", "names": _capitalized(GameSettings.WEATHER_NAMES),
		"photos": [MenuPhotos.weather(0), MenuPhotos.weather(1)],
		"get": func() -> int: return GameSettings.weather,
		"set": func(i: int) -> void: GameSettings.weather = i as GameSettings.Weather,
	}
	var time_row := {
		"title": "Hora", "kind": "photos", "names": _capitalized(GameSettings.TIME_NAMES),
		"photos": [MenuPhotos.time(0), MenuPhotos.time(1), MenuPhotos.time(2)],
		"get": func() -> int: return GameSettings.time_of_day,
		"set": func(i: int) -> void: GameSettings.time_of_day = i as GameSettings.TimeOfDay,
	}
	var music_row := {
		"title": "Música", "kind": "chips", "names": GameSettings.music_names(),
		"get": func() -> int: return GameSettings.music_choice,
		"set": set_music,
	}
	var level_row := {
		"title": "Dificultad", "kind": "chips", "names": levels,
		"get": func() -> int: return GameSettings.bot_level,
		"set": func(i: int) -> void: GameSettings.bot_level = i,
	}
	match mode:
		GameSettings.GameMode.RACE, GameSettings.GameMode.ONLINE:
			tabs.append(_map_tab(_race_maps(), func() -> int: return GameSettings.track_layout, set_track_layout))
			var map_laps := GameSettings.laps_for(GameSettings.track_layout)
			var laps := []
			for n in range(1, GameSettings.MAX_LAPS + 1):
				laps.append("1 vuelta" if n == 1 else "%d vueltas" % n)
			rules.append({
				"title": "Vueltas", "kind": "number", "names": laps,
				"get": func() -> int: return GameSettings.race_laps_now() - 1,
				"set": func(i: int) -> void: GameSettings.set_race_laps(i + 1),
				"note": "Las de este mapa: %d." % map_laps,
			})
			var most := GameSettings.max_bots_for(GameSettings.track_layout)
			GameSettings.bot_count = mini(GameSettings.bot_count, most)
			var bots := ["Sin bots"]
			for n in range(1, most + 1):
				bots.append("1 bot" if n == 1 else "%d bots" % n)
			var online := mode == GameSettings.GameMode.ONLINE
			rules.append({
				"title": "Bots", "kind": "number", "names": bots,
				"get": func() -> int: return GameSettings.bot_count,
				"set": func(i: int) -> void: GameSettings.bot_count = i,
				"note": ("Completan los lugares libres: entran %d en este mapa." % (most + 1)) if online
					else "En este mapa entran hasta %d." % most,
			})
			rules.append(level_row)
			if online:
				# Online las olas son las de la contrarreloj (iguales en todas
				# las compus: ver NetRace).
				rules.append({
					"title": "Partida", "kind": "chips", "names": ["Abierta", "Privada"],
					"get": func() -> int: return 0 if GameSettings.online_open else 1,
					"set": func(i: int) -> void: GameSettings.online_open = i == 0,
					"note": "Abierta: aparece en la lista. Privada: solo con el código.",
				})
			else:
				rules.append({
					"title": "Olas", "kind": "chips", "names": _capitalized(GameSettings.WAVE_MODE_NAMES),
					"get": func() -> int: return GameSettings.wave_mode,
					"set": set_wave_mode,
				})
			ambience = [weather_row, time_row, music_row]
		GameSettings.GameMode.TIME_TRIAL:
			tabs.append(_map_tab(_race_maps(), func() -> int: return GameSettings.track_layout, set_track_layout))
			ambience = [time_row, music_row]
		GameSettings.GameMode.TRICKS:
			var items := []
			for m: Dictionary in TrickMaps.MAPS:
				items.append({"name": String(m.name), "photo": MenuPhotos.trick_map(String(m.id))})
			tabs.append(_map_tab(items, func() -> int: return GameSettings.trick_map,
				func(i: int) -> void: GameSettings.trick_map = i))
			rules.append({
				"title": "Tiempo", "kind": "chips", "names": GameSettings.TRICK_TIME_NAMES,
				"get": func() -> int: return GameSettings.trick_time,
				"set": func(i: int) -> void: GameSettings.trick_time = i,
			})
			ambience = [music_row]
		GameSettings.GameMode.SUMO:
			var items := []
			for m: Dictionary in SumoMaps.MAPS:
				items.append({"name": String(m.name), "photo": MenuPhotos.sumo_map(String(m.id))})
			tabs.append(_map_tab(items, func() -> int: return GameSettings.sumo_map,
				func(i: int) -> void: GameSettings.sumo_map = i))
			# De 2 a 8 en el corral, nunca menos que las personas que juegan.
			var least := maxi(SumoMaps.MIN_RIDERS, GameSettings.people())
			GameSettings.sumo_riders = clampi(GameSettings.sumo_riders, least, SumoMaps.MAX_RIDERS)
			var counts := []
			for n in range(least, SumoMaps.MAX_RIDERS + 1):
				counts.append("%d surfistas" % n)
			rules.append({
				"title": "Surfistas", "kind": "number", "names": counts,
				"get": func() -> int: return GameSettings.sumo_riders - least,
				"set": func(i: int) -> void: GameSettings.sumo_riders = least + i,
				"note": "Las personas y los bots que falten para llegar.",
			})
			level_row.title = "Bots"
			rules.append(level_row)
			ambience = [music_row]
		_:
			var items := [{"name": "Mar abierto", "photo": MenuPhotos.open_sea(), "note": "Sin islas ni pista: para practicar."}]
			items.append_array(_race_maps())
			tabs.append(_map_tab(items,
				func() -> int: return 0 if GameSettings.free_open_sea else GameSettings.track_layout + 1,
				func(i: int) -> void:
					GameSettings.free_open_sea = i == 0
					if i > 0:
						set_track_layout(i - 1)
			))
			ambience = [weather_row, time_row, music_row]
	if not rules.is_empty():
		tabs.append({"name": "Reglas", "icon": MenuIcon.Kind.FLAG, "rows": rules})
	tabs.append({"name": "Ambiente", "icon": MenuIcon.Kind.SUN, "rows": ambience})
	return tabs


func _map_tab(items: Array, getter: Callable, setter: Callable) -> Dictionary:
	return {"name": "Mapa", "icon": MenuIcon.Kind.MAP, "grid": {"items": items, "get": getter, "set": setter}}


## Los mapas de carrera, en el orden del menú.
func _race_maps() -> Array:
	var items := []
	for m in TrackMap.all():
		items.append({
			"name": m.name, "photo": MenuPhotos.map(m.id), "map": m,
			"note": "1 vuelta" if m.laps == 1 else "%d vueltas" % m.laps,
		})
	return items


func _capitalized(names: Array) -> Array:
	var out := []
	for n in names:
		var t := String(n)
		out.append(t.substr(0, 1).to_upper() + t.substr(1))
	return out


## Música: una canción en bucle o aleatoria (suena enseguida, para escucharla).
func set_music(choice: int) -> void:
	GameSettings.music_choice = choice
	var audio := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio:
		audio.set_music(choice)


func set_wave_mode(wave_mode: int) -> void:
	if GameSettings.wave_mode != wave_mode:
		GameSettings.toggle_wave_mode()


## El mapa elegido en la lista (exactamente ese). Las vueltas vuelven a ser
## las del mapa y, si había más bots de los que entran, quedan los que entran.
func set_track_layout(layout: int) -> void:
	GameSettings.set_track_layout(layout)
	GameSettings.bot_count = mini(GameSettings.bot_count, GameSettings.max_bots_for(GameSettings.track_layout))


## Las filas de la pestaña de ahora (vacío en la del mapa).
func tab_rows() -> Array:
	return _tabs[tab].get("rows", [])


## La fila con ese título en cualquier pestaña ({} si este modo no la tiene).
func find_row(title: String) -> Dictionary:
	for t: Dictionary in _tabs:
		for r: Dictionary in t.get("rows", []):
			if r.title == title:
				return r
	return {}


## Los nombres de las pestañas de este modo.
func tab_names() -> Array:
	var names := []
	for t: Dictionary in _tabs:
		names.append(t.name)
	return names


## Los mapas de la grilla (sus nombres).
func map_names() -> Array:
	var names := []
	for it: Dictionary in _tabs[0].grid.items:
		names.append(it.name)
	return names


func _is_grid(i: int) -> bool:
	return _tabs[i].has("grid")


# ---------------------------------------------------------------- acciones

func move(dir: Vector2i) -> void:
	match zone:
		Zone.TABS:
			if dir.x != 0:
				_go_tab(tab + dir.x, false)
				return
			if dir.y > 0:
				zone = Zone.GRID if _is_grid(tab) else Zone.ROWS
				row = 0
		Zone.GRID:
			_move_grid(dir)
		Zone.ROWS:
			if dir.x != 0:
				change(tab_rows()[row], dir.x)
				return
			if dir.y < 0 and row == 0:
				zone = Zone.TABS
			elif dir.y > 0 and row >= tab_rows().size() - 1:
				zone = Zone.BUTTONS
			else:
				row += dir.y
		Zone.BUTTONS:
			if dir.x != 0:
				button = clampi(button + dir.x, 0, 1)
			elif dir.y < 0:
				zone = Zone.GRID if _is_grid(tab) else Zone.ROWS
				row = maxi(tab_rows().size() - 1, 0)
			else:
				return
	_tick(1.3)
	refresh()


func _move_grid(dir: Vector2i) -> void:
	var grid: Dictionary = _tabs[tab].grid
	var count: int = (grid.items as Array).size()
	var cols := _grid_cols(count)
	var at: int = grid.get.call()
	if dir.y != 0:
		var to := at + dir.y * cols
		if to < 0:
			zone = Zone.TABS
		elif to >= count:
			# Desde la última fila se baja a los botones (salvo que debajo, un
			# poco al costado, quede un mapa de una fila incompleta).
			if at / cols < (count - 1) / cols:
				grid.set.call(count - 1)
			else:
				zone = Zone.BUTTONS
		else:
			grid.set.call(to)
	elif dir.x != 0:
		var to := at + dir.x
		if to >= 0 and to < count and to / cols == at / cols:
			grid.set.call(to)
	changed()


## A / ESPACIO: sigue adelante (de las pestañas al contenido, de ahí al
## botón de arrancar, y ahí arranca).
func accept() -> void:
	match zone:
		Zone.TABS:
			zone = Zone.GRID if _is_grid(tab) else Zone.ROWS
			row = 0
		Zone.GRID, Zone.ROWS:
			zone = Zone.BUTTONS
			button = 1
		Zone.BUTTONS:
			if button == 0:
				back_requested.emit()
			else:
				start()
			return
	_tick(1.0)
	refresh()


func back() -> void:
	back_requested.emit()


func start() -> void:
	GameSettings.save_settings()
	start_requested.emit()


## Q E / LB RB: la pestaña de al lado.
func shift_tab(by: int) -> void:
	_go_tab(tab + by, true)
	_tick(1.3)
	refresh()


func _go_tab(to: int, into: bool) -> void:
	tab = posmod(to, _tabs.size())
	row = 0
	if into or zone != Zone.TABS:
		zone = Zone.GRID if _is_grid(tab) else Zone.ROWS


## Cambia el valor de una fila un paso (las de fotos y nombres dan la vuelta;
## las de cantidad, no).
func change(r: Dictionary, by: int) -> void:
	var count: int = (r.names as Array).size()
	var at: int = r.get.call()
	var to := clampi(at + by, 0, count - 1) if r.kind == "number" else posmod(at + by, count)
	set_value(r, to)


func set_value(r: Dictionary, i: int) -> void:
	if i == int(r.get.call()):
		return
	r.set.call(i)
	changed()
	_tick(1.0)
	refresh()


## Algo de la partida cambió: se guarda, y las pestañas se arman de nuevo
## (lo que ofrece una fila puede depender de otra: los bots, del mapa).
func changed() -> void:
	GameSettings.save_settings()
	_tabs = _make_tabs()
	row = clampi(row, 0, maxi(tab_rows().size() - 1, 0))


func _tick(pitch: float) -> void:
	if not is_inside_tree():
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play("trick_tick", -16.0, pitch)


# ---------------------------------------------------------------- armado

func _build() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = MARGIN
	root.offset_right = -MARGIN
	root.offset_top = 10.0
	root.offset_bottom = -12.0
	root.add_theme_constant_override("separation", 10)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var title := MenuKit.title(String(TITLES[mode]).to_upper(), 38)
	title.name = "Title"
	title.custom_minimum_size.y = 50.0
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(title)
	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", int(MARGIN))
	main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(main)

	# La vista de la izquierda: la foto del mapa y el resumen.
	var stage := VBoxContainer.new()
	stage.custom_minimum_size.x = STAGE
	stage.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_theme_constant_override("separation", 8)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_child(stage)
	var chip := Label.new()
	chip.name = "ModeChip"
	chip.text = String(GameSettings.MODE_NAMES[mode]).to_upper()
	chip.add_theme_font_size_override("font_size", 17)
	chip.add_theme_color_override("font_color", MenuKit.INK)
	var chip_style := StyleBoxFlat.new()
	chip_style.bg_color = MenuKit.ACCENT
	chip_style.set_corner_radius_all(9)
	chip_style.content_margin_left = 12.0
	chip_style.content_margin_right = 12.0
	chip_style.content_margin_top = 1.0
	chip_style.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("normal", chip_style)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage.add_child(chip)
	_photo_box = Control.new()
	_photo_box.name = "Photo"
	_photo_box.custom_minimum_size = PHOTO
	_photo_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_photo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_photo_box)
	_name = MenuKit.title("", 30)
	_name.name = "MapName"
	stage.add_child(_name)
	_lines = VBoxContainer.new()
	_lines.name = "Summary"
	_lines.add_theme_constant_override("separation", 2)
	_lines.custom_minimum_size.y = 76.0
	stage.add_child(_lines)

	# El panel de la derecha.
	var card := Control.new()
	card.name = "Card"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	main.add_child(card)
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
		wrap.add_theme_constant_override(side, int(PAD))
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(wrap)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.add_theme_constant_override("separation", 8)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(_content)
	_cw = 1280.0 - MARGIN * 3.0 - STAGE - PAD * 2.0

	refresh_now()


## Pide rearmar lo que se ve (una sola vez por cuadro).
func refresh() -> void:
	_refresh_due = true


func _process(_delta: float) -> void:
	if _refresh_due:
		refresh_now()


func refresh_now() -> void:
	_refresh_due = false
	if _content == null:
		return
	content_builds += 1
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_cursor.point_at(null)
	_content.add_child(_tab_bar())
	var tab_name := String(_tabs[tab].name).to_upper()
	var head := MenuKit.text("<  %s  >" % tab_name if zone == Zone.TABS else tab_name, 21)
	head.name = "TabName"
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	head.custom_minimum_size.y = 30.0
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_content.add_child(head)
	if zone == Zone.TABS:
		_cursor.point_at(head, [head])
	if _is_grid(tab):
		_content.add_child(_grid(_tabs[tab].grid))
	else:
		_content.add_child(MenuKit.gap(2.0))
		var rows := tab_rows()
		for i in rows.size():
			_content.add_child(_row(rows[i], i, zone == Zone.ROWS and i == row))
	_content.add_child(MenuKit.spacer())
	_content.add_child(_buttons())
	_content.add_child(MenuKit.hints([
		[MenuKit.key_name("accept", pad), "seguir"],
		[MenuKit.key_name("start", pad), String(_start_words()).to_lower()],
		[MenuKit.key_name("back", pad), "volver" if mode == GameSettings.GameMode.ONLINE else "surfistas"],
	]))
	_update_preview()


func _start_words() -> String:
	if mode == GameSettings.GameMode.ONLINE:
		return "Listo" if in_room else "Crear partida"
	return "¡A pelear!" if mode == GameSettings.GameMode.SUMO else "¡A surfear!"


## Las pestañas, con su ícono y su nombre, y en las puntas las teclas que las
## cambian.
func _tab_bar() -> Control:
	var line := MenuKit.line(6.0)
	line.add_child(MenuKit.cap(MenuKit.key_name("prev", pad)))
	for i in _tabs.size():
		var on := i == tab
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = MenuKit.ACCENT if on else MenuKit.TILE
		sb.set_corner_radius_all(10)
		sb.set_content_margin_all(5.0)
		panel.add_theme_stylebox_override("panel", sb)
		panel.custom_minimum_size = Vector2(112.0, 56.0)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(box)
		var mark := MenuIcon.new()
		mark.kind = _tabs[i].icon as MenuIcon.Kind
		mark.color = MenuKit.INK if on else Color(1.0, 1.0, 1.0, 0.9)
		mark.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(mark)
		var caption := Label.new()
		caption.text = String(_tabs[i].name).to_upper()
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 12)
		caption.add_theme_color_override("font_color", MenuKit.INK if on else Color.WHITE)
		box.add_child(caption)
		MenuKit.clickable(panel, func() -> void:
			_go_tab(i, true)
			refresh()
		)
		line.add_child(panel)
	line.add_child(MenuKit.cap(MenuKit.key_name("next", pad)))
	return line


func _grid_cols(count: int) -> int:
	return 3 if count <= 6 else 4


## La grilla de mapas: la foto de cada uno (con el dibujo de su recorrido en
## una esquina) y su nombre abajo.
func _grid(grid: Dictionary) -> Control:
	var items: Array = grid.items
	var at: int = grid.get.call()
	var cols := _grid_cols(items.size())
	var gap := 10.0
	var tile_w := minf(floorf((_cw - gap * (cols - 1)) / cols), 210.0)
	var tile := Vector2(tile_w, roundf(tile_w * 0.625))
	var box := VBoxContainer.new()
	box.name = "Maps"
	box.add_theme_constant_override("separation", 6)
	var line: HBoxContainer
	for i in items.size():
		if i % cols == 0:
			line = MenuKit.line(gap)
			box.add_child(line)
		var it: Dictionary = items[i]
		var on := i == at
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		var panel := PanelContainer.new()
		panel.custom_minimum_size = tile
		panel.add_theme_stylebox_override("panel", MenuKit.tile_style(on, on and zone == Zone.GRID, 14.0))
		panel.add_child(_map_picture(it, 11.0, 44.0 if cols <= 3 else 36.0))
		MenuKit.clickable(panel, func() -> void:
			zone = Zone.GRID
			if i != int(grid.get.call()):
				grid.set.call(i)
				changed()
				_tick(1.0)
			refresh()
		)
		cell.add_child(panel)
		var font := 15 if cols <= 3 else 13
		var caption := MenuKit.text(String(it.name).to_upper(), font, Color.WHITE if on else SOFT)
		caption.custom_minimum_size = Vector2(tile.x, 24.0)
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.clip_text = true
		cell.add_child(caption)
		line.add_child(cell)
		if on and zone == Zone.GRID:
			# La tabla marca el nombre (lo justo de ancho, no todo el cuadrado).
			var mark := Control.new()
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mark.set_anchors_preset(Control.PRESET_CENTER)
			var text_w := caption.get_theme_font("font").get_string_size(
				caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font).x
			var w := minf(text_w, tile.x - 40.0)
			mark.offset_left = -w * 0.5
			mark.offset_right = w * 0.5
			mark.offset_top = -9.0
			mark.offset_bottom = 9.0
			caption.add_child(mark)
			_cursor.point_at(mark, [caption])
	return box


## La foto de un mapa con el dibujo de su recorrido en una esquina (un
## cuadrado de `badge` px). Si no hay foto, el dibujo solo, grande.
func _map_picture(it: Dictionary, radius: float, badge: float) -> Control:
	var photo: Texture2D = it.get("photo")
	var map: TrackMap = it.get("map")
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if photo:
		var pic := MenuKit.picture(photo, radius)
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(pic)
	else:
		var blank := Panel.new()
		blank.set_anchors_preset(Control.PRESET_FULL_RECT)
		blank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blank.add_theme_stylebox_override("panel", MenuKit.panel_style(radius, MenuKit.TILE_SOLID))
		holder.add_child(blank)
	if map:
		var sketch := RouteSketch.new()
		sketch.name = "Route"
		sketch.map = map
		if photo:
			# Abajo a la derecha.
			var edge := roundf(badge * 0.14)
			sketch.badge = true
			sketch.margin = 0.2
			sketch.weight = 0.065
			sketch.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			sketch.offset_left = -badge - edge
			sketch.offset_top = -badge - edge
			sketch.offset_right = -edge
			sketch.offset_bottom = -edge
		else:
			sketch.set_anchors_preset(Control.PRESET_FULL_RECT)
			sketch.weight = 0.05
		holder.add_child(sketch)
	return holder


## Una fila: su nombre y lo elegido; la que tiene el cursor muestra abajo
## todas sus opciones.
func _row(r: Dictionary, i: int, focused: bool) -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.09 if focused else 0.05)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 5.0 if focused else 2.0
	sb.content_margin_bottom = 8.0 if focused else 2.0
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.custom_minimum_size.y = 38.0 if focused else 34.0
	box.add_child(head)
	head.add_child(MenuKit.gap_x(26.0))
	var title := MenuKit.text(String(r.title).to_upper(), 17, Color.WHITE if focused else Color(1.0, 1.0, 1.0, 0.86))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var at: int = r.get.call()
	var names: Array = r.names
	var value := MenuKit.text(String(names[clampi(at, 0, names.size() - 1)]).to_upper(), 15, SOFT)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value.visible = not focused
	head.add_child(value)
	if not focused:
		MenuKit.clickable(panel, func() -> void:
			zone = Zone.ROWS
			row = i
			refresh()
		)
		return panel
	_cursor.point_at(title, [title])
	match String(r.kind):
		"photos":
			box.add_child(_photo_strip(r, at))
		"number":
			box.add_child(_stepper(r, at))
		_:
			box.add_child(_chips(r, at))
	if r.has("note"):
		var note := MenuKit.text(String(r.note), 13, SOFT)
		note.custom_minimum_size.y = 20.0
		box.add_child(note)
	return panel


## Las opciones con foto (el clima, la hora), cada una con su nombre.
func _photo_strip(r: Dictionary, at: int) -> Control:
	var names: Array = r.names
	var photos: Array = r.photos
	var tile := Vector2(176.0, 110.0)
	var line := MenuKit.line(12.0)
	for i in names.size():
		var on := i == at
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var panel := PanelContainer.new()
		panel.custom_minimum_size = tile
		panel.add_theme_stylebox_override("panel", MenuKit.tile_style(on, on, 12.0))
		if photos[i]:
			panel.add_child(MenuKit.picture(photos[i], 9.0))
		MenuKit.clickable(panel, set_value.bind(r, i))
		cell.add_child(panel)
		var caption := MenuKit.text(String(names[i]).to_upper(), 14, YELLOW if on else SOFT)
		cell.add_child(caption)
		line.add_child(cell)
	return line


## Las opciones con nombre (la dificultad, las olas, la música...).
func _chips(r: Dictionary, at: int) -> Control:
	var names: Array = r.names
	var line := MenuKit.line(8.0)
	# Con muchas opciones o nombres largos, la letra va más chica.
	var letters := 0
	for n in names:
		letters += String(n).length()
	var font := 15 if letters + names.size() * 3 <= 62 else 13
	for i in names.size():
		var on := i == at
		var panel := PanelContainer.new()
		panel.custom_minimum_size.y = 42.0
		var sb := MenuKit.tile_style(on, on, 10.0, 6.0)
		sb.content_margin_left = 12.0
		sb.content_margin_right = 12.0
		panel.add_theme_stylebox_override("panel", sb)
		var l := MenuKit.text(String(names[i]).to_upper(), font, Color.WHITE if on else SOFT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(l)
		MenuKit.clickable(panel, set_value.bind(r, i))
		line.add_child(panel)
	return line


## Una cantidad (vueltas, bots, surfistas): el valor entre dos flechas.
func _stepper(r: Dictionary, at: int) -> Control:
	var names: Array = r.names
	var line := MenuKit.line(14.0)
	line.custom_minimum_size.y = 46.0
	var less := MenuKit.text("<", 24, Color.WHITE if at > 0 else Color(1.0, 1.0, 1.0, 0.25))
	less.custom_minimum_size.x = 34.0
	less.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuKit.clickable(less, change.bind(r, -1))
	line.add_child(less)
	var value := MenuKit.text(String(names[at]).to_upper(), 24, YELLOW)
	value.name = "Value"
	value.custom_minimum_size.x = 220.0
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(value)
	var more := MenuKit.text(">", 24, Color.WHITE if at < names.size() - 1 else Color(1.0, 1.0, 1.0, 0.25))
	more.custom_minimum_size.x = 34.0
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuKit.clickable(more, change.bind(r, 1))
	line.add_child(more)
	return line


## Los botones de abajo: volver a los surfistas y arrancar.
func _buttons() -> Control:
	var line := MenuKit.line(64.0)
	line.name = "Buttons"
	line.custom_minimum_size.y = 44.0
	var defs := [
		["Volver" if mode == GameSettings.GameMode.ONLINE else "Surfistas", MenuIcon.Kind.BACK, Color.WHITE, back],
		[_start_words(), MenuIcon.Kind.CHECK, YELLOW, start],
	]
	for i in defs.size():
		var def: Array = defs[i]
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 9)
		var ic := MenuIcon.new()
		ic.kind = def[1]
		ic.color = def[2]
		ic.custom_minimum_size = Vector2.ONE * 20.0
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(ic)
		var l := MenuKit.text(String(def[0]).to_upper(), 20, def[2])
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(l)
		MenuKit.clickable(box, def[3])
		line.add_child(box)
		if zone == Zone.BUTTONS and i == button:
			_cursor.point_at(box, [l], [ic])
	return line


# ---------------------------------------------------------------- la vista

## Lo elegido en la grilla de mapas de este modo.
func current_map() -> Dictionary:
	var grid: Dictionary = _tabs[0].grid
	var items: Array = grid.items
	return items[clampi(int(grid.get.call()), 0, items.size() - 1)]


## El resumen de la partida (los renglones de abajo de la foto).
func summary() -> Array[String]:
	var out: Array[String] = []
	var ambience := "%s · %s" % [
		GameSettings.WEATHER_NAMES[GameSettings.weather], GameSettings.TIME_NAMES[GameSettings.time_of_day]]
	match mode:
		GameSettings.GameMode.RACE, GameSettings.GameMode.ONLINE:
			var laps := GameSettings.race_laps_now()
			var bots := GameSettings.bot_count
			var levels: Array = AIDifficulty.NAMES.duplicate()
			levels.append(AIDifficulty.MIXED_NAME)
			var rivals := "sin bots" if bots == 0 else "%d %s (%s)" % [
				bots, "bot" if bots == 1 else "bots", String(levels[GameSettings.bot_level]).to_lower()]
			out.append("%d %s · %s" % [laps, "vuelta" if laps == 1 else "vueltas", rivals])
			out.append(ambience)
			if mode == GameSettings.GameMode.ONLINE:
				out.append("abierta: aparece en la lista" if GameSettings.online_open else "privada: solo con el código")
		GameSettings.GameMode.TIME_TRIAL:
			var laps := GameSettings.laps_for(GameSettings.track_layout)
			out.append("%d %s · vos contra tu mejor tiempo" % [laps, "vuelta" if laps == 1 else "vueltas"])
			var top := TimeTrial.top_times(GameSettings.track_layout)
			out.append("récord: %s" % ResultsPanel.format_time(float(top[0].time)) if not top.is_empty()
				else "todavía no hay récord")
		GameSettings.GameMode.TRICKS:
			out.append(String(GameSettings.TRICK_TIME_NAMES[GameSettings.trick_time]))
			var top := TrickAttack.top_scores(String(TrickMaps.map_for(GameSettings.trick_map).id), GameSettings.trick_seconds())
			out.append("récord: %s pts" % TrickAttack.format_score(int(top[0])) if not top.is_empty()
				else "todavía no hay récord")
		GameSettings.GameMode.SUMO:
			var people := GameSettings.people()
			var total := GameSettings.sumo_riders
			var bots := total - people
			out.append("%d surfistas en el corral" % total)
			out.append("%d %s y %d %s" % [
				people, "persona" if people == 1 else "personas", bots, "bot" if bots == 1 else "bots"])
		_:
			out.append("sin carrera: para pasear y practicar")
			out.append(ambience)
	return out


func _update_preview() -> void:
	var it := current_map()
	for c in _photo_box.get_children():
		_photo_box.remove_child(c)
		c.queue_free()
	var pic := _map_picture(it, 18.0, 88.0)
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	# La foto es de día y con sol: se tiñe con la hora y el clima elegidos.
	var tint := Color.WHITE
	if mode in [GameSettings.GameMode.RACE, GameSettings.GameMode.TIME_TRIAL, GameSettings.GameMode.FREE,
			GameSettings.GameMode.ONLINE]:
		tint = TIME_TINTS[GameSettings.time_of_day]
		if mode != GameSettings.GameMode.TIME_TRIAL and GameSettings.weather == GameSettings.Weather.STORM:
			tint *= STORM_TINT
	var photo := pic.find_child("Picture", true, false) as TextureRect
	if photo:
		photo.modulate = tint
	_photo_box.add_child(pic)
	_name.text = String(it.name).to_upper()
	for c in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	for words in summary():
		_lines.add_child(MenuKit.title(words.to_upper(), 16, Color(1.0, 1.0, 1.0, 0.92)))
