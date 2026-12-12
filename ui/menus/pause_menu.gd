class_name PauseMenu
extends CanvasLayer
## Menú de pausa (ESC o Start durante la partida): frena el juego y deja
## continuar, reiniciar, entrar a los ajustes (volumen de la música y de los
## efectos, por separado; se guardan) o volver al menú. Se maneja con flechas /
## stick y A / ESPACIO; B / ESC vuelve al juego (desde los ajustes, vuelve a la
## pausa).
##
## Atrás, el juego se sigue viendo en vivo pero fuera de foco y luminoso (ver
## ui/shaders/pause_backdrop.gdshader): al abrir, el foco se va de a poco; al
## cerrar, vuelve de a poco mientras el juego ya sigue.
##
## Encima, con la letra del juego: "PAUSA" grande en blanco y las opciones
## (ícono + texto blanco, sin caja). La elegida va arriba de una tabla de surf
## (ui/shaders/surfboard.gdshader) que se desliza de una a otra con un
## rebotecito, se inclina un poco al moverse y flota; arriba de la tabla el
## texto pasa a oscuro.
##
## Con el juego en pausa la escena no cambia: cuando el fondo termina de
## desenfocarse, las vistas 3D dejan de dibujarse (queda su última imagen) y
## solo se mueve el efecto. Al cerrar vuelven a dibujarse enseguida.
##
## Online la pausa es de todos (ver NetRace): al abrirla acá se pausa en todas
## las compus, y a las demás les aparece con "Pausa puesta por ...";
## cualquiera la saca con "Continuar" (o ESC), y se saca en todas.

enum Page { MAIN, SETTINGS }

## Paso de las barras de volumen (0..100).
const VOLUME_STEP := 10.0
const BACKDROP_SHADER := preload("res://ui/shaders/pause_backdrop.gdshader")
const BOARD_SHADER := preload("res://ui/shaders/surfboard.gdshader")
## Segundos que tarda el fondo en desenfocarse al abrir y en volver al cerrar.
const OPEN_TIME := 0.5
const CLOSE_TIME := 0.35
## Tamaño de cada opción (lo que ocupa; la tabla va alrededor) y espacio
## entre ellas.
const OPTION_SIZE := Vector2(360.0, 64.0)
const OPTION_GAP := 14.0
const OPTION_FONT_SIZE := 30
const TITLE_FONT_SIZE := 96
## Tinta del juego: el texto arriba de la tabla y las sombras.
const INK := Palette.UI_INK
## Sombra del texto blanco (para leerse sobre fondos claros).
const TEXT_SHADOW := Color(0.08, 0.05, 0.16, 0.5)
## La tabla es más grande que la opción (de cada lado) y tiene margen
## alrededor para su sombra.
const BOARD_GROW := Vector2(40.0, 18.0)
const BOARD_PAD := 24.0
## Resorte de la tabla al pasar de una opción a otra: qué tan firme y cuánto
## frena (menos de 1: se pasa un poquito y vuelve, un rebotecito).
const BOARD_STIFFNESS := 380.0
const BOARD_DAMPING := 0.55
## La tabla flota: sube y baja apenas y se mece.
const BOB_HEIGHT := 1.6
const BOB_SPEED := 2.4
const ROCK_ANGLE := 0.007
## Al moverse se inclina hacia donde va (como llevada por la punta): radianes
## por píxel por segundo, y lo máximo.
const TILT_PER_SPEED := 0.00012
const TILT_MAX := 0.07
## Qué tan rápido cambian de color los textos al entrar o salir de la tabla.
const TINT_SPEED := 14.0
## Cuánto sube el menú mientras aparece.
const RISE := 14.0
const HELP := {
	Page.MAIN: "ESC / Start / B: continuar · A: elegir · flechas: moverse",
	Page.SETTINGS: "ESC / B: volver · flechas: moverse y cambiar el volumen",
}

var session: GameSession
var music_slider: HSlider
var sfx_slider: HSlider
## Fondo desenfocado (lee la pantalla de atrás).
var backdrop: ColorRect
## Tabla de surf que marca la opción elegida.
var board: ColorRect
var _menu: Control
## Página -> su caja (se ve una sola a la vez).
var _pages: Dictionary = {}
var _page: Page = Page.MAIN
var _first: Button
var _settings_button: Button
var _help: Label
## Opciones: {page, focus: lo que toma el foco, frame: lo que rodea la tabla,
## labels: sus textos, icon: ícono o null, tone: 0 sobre el fondo .. 1 sobre
## la tabla}.
var _options: Array[Dictionary] = []
var _board_pos := Vector2.ZERO
var _board_vel := Vector2.ZERO
var _board_size := Vector2.ZERO
var _board_alpha: float = 0.0
var _opened_frame: int = -1
var _open: bool = false
var _amount: float = 0.0
var _fade: Tween
## Vistas congeladas mientras la pausa está abierta -> cómo se actualizaban.
var _frozen: Dictionary = {}
## Online: "Pausa puesta por ..." (abajo de "PAUSA"; vacío si la puso esta compu).
var _by_label: Label


func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	# Arriba / abajo con la cruz o el stick de cualquier mando (no solo el 0).
	InputSetup.open_ui_to_all_pads()
	_build()


func is_open() -> bool:
	return _open


## Cuánto está desenfocado el fondo (0 nítido, 1 del todo).
func blur_amount() -> float:
	return _amount


## Abre la pausa. `by`: online, quién la puso en otra compu (así no se le
## vuelve a avisar a nadie); vacío, la puso esta compu (online se les avisa a
## las demás).
func open(by: String = "") -> void:
	_by_label.text = "Pausa puesta por %s" % by if by != "" else ""
	_by_label.visible = by != ""
	if _open:
		return
	_open = true
	visible = true
	_opened_frame = Engine.get_process_frames()
	get_tree().paused = true
	if by == "":
		_tell_others(true)
	music_slider.set_value_no_signal(GameSettings.music_volume * 100.0)
	sfx_slider.set_value_no_signal(GameSettings.sfx_volume * 100.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.visible = true
	_menu.modulate.a = 0.0
	_menu.position.y = RISE
	_show_page(Page.MAIN, _first)
	_animate(1.0, OPEN_TIME)


## Vuelve al juego enseguida; el fondo recupera el foco de a poco. `tell`:
## online, se les avisa a las otras compus (false: la sacó otra).
func close(tell: bool = true) -> void:
	if not _open:
		return
	_open = false
	_freeze_views(false)
	_menu.visible = false
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	GameSettings.save_settings()
	_animate(0.0, CLOSE_TIME)
	if tell:
		_tell_others(false)


## Online: la pausa se puso (o se sacó) en esta compu: que se ponga (o se
## saque) en las demás.
func _tell_others(paused: bool) -> void:
	var race := session as RaceManager
	if race and race.net:
		race.net.send_pause(paused)


## Lleva el desenfoque hasta `target` (y el menú aparece al abrir, subiendo
## un poco). Si se abre o se cierra a mitad de camino, sigue desde donde
## estaba.
func _animate(target: float, seconds: float) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	var opening := target > _amount
	_fade.set_trans(Tween.TRANS_SINE if opening else Tween.TRANS_QUAD)
	_fade.set_ease(Tween.EASE_OUT if opening else Tween.EASE_IN_OUT)
	_fade.tween_method(_set_amount, _amount, target, maxf(seconds * absf(target - _amount), 0.01))
	if opening:
		_fade.parallel().tween_property(_menu, "modulate:a", 1.0, seconds * 0.6).set_delay(seconds * 0.15)
		_fade.parallel().tween_property(_menu, "position:y", 0.0, seconds * 0.8).set_delay(seconds * 0.1)
		_fade.tween_callback(func() -> void:
			if _open:
				_freeze_views(true)
		)
	else:
		_fade.tween_callback(func() -> void:
			if not _open:
				visible = false
		)


## Deja de dibujar (o vuelve a dibujar) las vistas 3D del juego. En pausa no
## cambian, y redibujarlas es lo que más le cuesta a la placa de video.
func _freeze_views(on: bool) -> void:
	if on:
		for node in get_tree().get_nodes_in_group(SharpView.GROUP):
			var vp := (node as SharpView).viewport
			if vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
				_frozen[vp] = vp.render_target_update_mode
				vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	for vp in _frozen:
		if is_instance_valid(vp):
			(vp as SubViewport).render_target_update_mode = _frozen[vp]
	_frozen.clear()


## Si la pausa desaparece abierta (por ejemplo, al cambiar de escena), las
## vistas no quedan congeladas.
func _exit_tree() -> void:
	_freeze_views(false)


func _set_amount(value: float) -> void:
	_amount = value
	(backdrop.material as ShaderMaterial).set_shader_parameter("amount", value)


func _unhandled_input(event: InputEvent) -> void:
	if not _open or Engine.get_process_frames() == _opened_frame:
		return
	# En los ajustes, ESC / B vuelven a la pausa (Start la cierra).
	var key := event as InputEventKey
	var esc := key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE
	if _page == Page.SETTINGS and (esc or event.is_action_pressed("ui_cancel") or _pad_role(event) == "right"):
		get_viewport().set_input_as_handled()
		_show_page(Page.MAIN, _settings_button)
		return
	if event.is_action_pressed("ui_cancel") or _is_toggle(event):
		get_viewport().set_input_as_handled()
		close()
		return
	# Mando: las acciones "ui_" de Godot mueven el foco con el stick / la cruz,
	# pero no traen botones para elegir ni volver: A elige, B vuelve al juego.
	match _pad_role(event):
		"bottom":
			get_viewport().set_input_as_handled()
			var focused := get_viewport().gui_get_focus_owner() as Button
			if focused:
				focused.pressed.emit()
		"right":
			get_viewport().set_input_as_handled()
			close()


## Posición del botón del mando apretado ("bottom" = A, "right" = B...), o "".
static func _pad_role(event: InputEvent) -> String:
	var jb := event as InputEventJoypadButton
	if jb == null or not jb.pressed:
		return ""
	var buttons: Dictionary = InputSetup.PAD_BUTTONS[InputSetup.detect_pad_layout(jb.device)]
	for role in buttons:
		if buttons[role] == jb.button_index:
			return role
	return ""


## ESC o Start de cualquier jugador (abre y cierra la pausa).
static func _is_toggle(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		return true
	for i in InputSetup.MAX_PLAYERS:
		var action := InputSetup.prefix(i) + "start"
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false


func _build() -> void:
	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = BACKDROP_SHADER
	backdrop.material = mat
	add_child(backdrop)
	_set_amount(0.0)

	_menu = Control.new()
	_menu.name = "Menu"
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.theme = _make_theme()
	add_child(_menu)
	_menu.add_child(_shade())
	# La tabla va abajo de los textos.
	board = ColorRect.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var board_mat := ShaderMaterial.new()
	board_mat.shader = BOARD_SHADER
	board_mat.set_shader_parameter("pad", BOARD_PAD)
	board_mat.set_shader_parameter("alpha", 0.0)
	board.material = board_mat
	_menu.add_child(board)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Un poco más arriba que el medio (abajo va la ayuda).
	center.offset_bottom = -70.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(center)

	var main := _page_box(center, Page.MAIN, "PAUSA")
	_first = _option(Page.MAIN, main, "Continuar", MenuIcon.Kind.PLAY, close)
	_gap(main, OPTION_GAP)
	# Online no se reinicia (la revancha se arma en la sala).
	if not _online():
		_option(Page.MAIN, main, "Reiniciar", MenuIcon.Kind.RESTART, func() -> void:
			close()
			if session:
				session.restart()
		)
		_gap(main, OPTION_GAP)
	_settings_button = _option(Page.MAIN, main, "Ajustes", MenuIcon.Kind.SETTINGS, func() -> void:
		_show_page(Page.SETTINGS, music_slider)
	)
	_gap(main, OPTION_GAP)
	# Probando un mapa desde el editor, se vuelve al editor.
	var leave := "Volver al editor" if session and session.config and session.config.is_map_test() else "Volver al menú"
	if _online():
		leave = "Salir de la partida"
	# En el tutorial, irse es saltearlo (queda hecho: no vuelve a abrirse solo).
	var tutorial := session is RaceManager and (session as RaceManager).tutorial != null
	if tutorial:
		leave = "Saltear tutorial"
	_option(Page.MAIN, main, leave, MenuIcon.Kind.HOME, func() -> void:
		close()
		if tutorial:
			TutorialDirector.mark_done()
		if session:
			session.back_to_menu()
	)

	var settings := _page_box(center, Page.SETTINGS, "AJUSTES")
	music_slider = _volume_row(settings, "Música", GameSettings.music_volume, func(v: float) -> void:
		GameSettings.music_volume = v
		_apply_volumes()
	)
	_gap(settings, OPTION_GAP)
	sfx_slider = _volume_row(settings, "Efectos", GameSettings.sfx_volume, func(v: float) -> void:
		GameSettings.sfx_volume = v
		_apply_volumes()
	)
	_gap(settings, OPTION_GAP)
	_option(Page.SETTINGS, settings, "Volver", MenuIcon.Kind.BACK, func() -> void:
		_show_page(Page.MAIN, _settings_button)
	)
	for page in _pages:
		_link_focus(page)

	_help = _label("", 16)
	_help.modulate.a = 0.85
	_help.anchor_left = 0.0
	_help.anchor_right = 1.0
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.offset_top = -50.0
	_help.offset_bottom = -20.0
	_menu.add_child(_help)
	_show_page(Page.MAIN, null)


## true en una carrera online (ver NetRace).
func _online() -> bool:
	return session != null and session.config != null and session.config.online


## Muestra una página (la pausa o los ajustes) y pasa el foco a `focus`.
func _show_page(page: Page, focus: Control) -> void:
	if _page == Page.SETTINGS and page != Page.SETTINGS:
		GameSettings.save_settings()
	_page = page
	for p in _pages:
		(_pages[p] as Control).visible = p == page
	_help.text = HELP[page]
	if focus and focus.is_inside_tree():
		focus.grab_focus()


## Caja de una página: el título arriba y abajo lo que se agregue.
func _page_box(parent: Control, page: Page, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Main" if page == Page.MAIN else "Settings"
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	var l := _label(title, TITLE_FONT_SIZE)
	l.add_theme_constant_override("shadow_offset_y", 6)
	l.add_theme_constant_override("shadow_outline_size", 10)
	box.add_child(l)
	if page == Page.MAIN:
		_by_label = _label("", 26)
		_by_label.name = "PausedBy"
		_by_label.visible = false
		box.add_child(_by_label)
	_gap(box, 30.0)
	_pages[page] = box
	return box


## Opción del menú: ícono + texto en mayúsculas, sin caja. El mouse la elige
## al pasar por encima.
func _option(page: Page, parent: Control, title: String, icon: MenuIcon.Kind, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = title
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = OPTION_SIZE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	b.mouse_entered.connect(b.grab_focus)
	parent.add_child(b)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	b.add_child(row)
	var ic := MenuIcon.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(30.0, 30.0)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := _label(title.to_upper(), OPTION_FONT_SIZE)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_options.append({"page": page, "focus": b, "frame": b, "labels": [l], "icon": ic, "tone": 0.0})
	_tint(_options.back(), 0.0)
	return b


## Fila "MÚSICA ----o---- 40%": la barra se mueve con izquierda / derecha.
func _volume_row(parent: Control, title: String, value: float, on_change: Callable) -> HSlider:
	var frame := MarginContainer.new()
	frame.name = title
	frame.custom_minimum_size = OPTION_SIZE
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_constant_override("margin_left", 46)
	frame.add_theme_constant_override("margin_right", 34)
	parent.add_child(frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	frame.add_child(row)
	var l := _label(title.to_upper(), 24)
	l.custom_minimum_size.x = 96.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var slider := HSlider.new()
	slider.name = "Slider"
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = VOLUME_STEP
	slider.value = value * 100.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 28.0
	slider.focus_mode = Control.FOCUS_ALL
	slider.mouse_entered.connect(slider.grab_focus)
	row.add_child(slider)
	var pct := _label("%d%%" % roundi(value * 100.0), 24)
	pct.custom_minimum_size.x = 62.0
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pct)
	slider.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % roundi(v)
		on_change.call(v / 100.0)
	)
	frame.mouse_entered.connect(slider.grab_focus)
	_options.append({"page": Page.SETTINGS, "focus": slider, "frame": frame, "labels": [l, pct], "icon": null, "tone": 0.0})
	_tint(_options.back(), 0.0)
	return slider


## Arriba / abajo recorren las opciones de la página en ronda (de la última a
## la primera).
func _link_focus(page: Page) -> void:
	var list := _options.filter(func(o: Dictionary) -> bool: return o.page == page)
	var n := list.size()
	for i in n:
		var c: Control = list[i].focus
		var prev: Control = list[(i - 1 + n) % n].focus
		var next: Control = list[(i + 1) % n].focus
		c.focus_neighbor_top = c.get_path_to(prev)
		c.focus_neighbor_bottom = c.get_path_to(next)
		c.focus_previous = c.get_path_to(prev)
		c.focus_next = c.get_path_to(next)


## La tabla sigue a la opción elegida (con un resorte, así se pasa un poquito
## y vuelve), se inclina hacia donde va y flota; el texto que queda arriba de
## la tabla pasa a oscuro y el resto queda blanco.
func _process(delta: float) -> void:
	if not visible or not _menu.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	# Recién abierto, todo va directo a su lugar (sin deslizarse).
	var settle := Engine.get_process_frames() - _opened_frame < 3 or _board_size == Vector2.ZERO
	var k := 1.0 if settle else 1.0 - exp(-delta * TINT_SPEED)
	var frame: Control = null
	for o in _options:
		var on: bool = o.focus == focus and (o.focus as Control).is_visible_in_tree()
		if on:
			frame = o.frame
		var tone := lerpf(o.tone, 1.0 if on else 0.0, k)
		if absf(tone - float(o.tone)) > 0.001 or settle:
			_tint(o, tone)
	_board_alpha = lerpf(_board_alpha, 1.0 if frame else 0.0, k)
	var board_mat := board.material as ShaderMaterial
	board_mat.set_shader_parameter("alpha", _board_alpha)
	if frame:
		var goal := frame.global_position - _menu.global_position + frame.size * 0.5
		var goal_size := frame.size + BOARD_GROW * 2.0
		if settle:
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
	var t := Time.get_ticks_msec() / 1000.0
	var bob := sin(t * BOB_SPEED) * BOB_HEIGHT
	var tilt := clampf(_board_vel.y * TILT_PER_SPEED, -TILT_MAX, TILT_MAX)
	var full := _board_size + Vector2.ONE * BOARD_PAD * 2.0
	board.size = full
	board.pivot_offset = full * 0.5
	board.position = _board_pos - full * 0.5 + Vector2(0.0, bob)
	board.rotation = tilt + sin(t * BOB_SPEED * 0.7) * ROCK_ANGLE
	board_mat.set_shader_parameter("rect_size", full)


## Colores de una opción según si está sobre la tabla (`tone` 1) o sobre el
## fondo (0): blanco con sombra sobre el fondo, tinta sin sombra en la tabla.
func _tint(o: Dictionary, tone: float) -> void:
	o.tone = tone
	var c := Color.WHITE.lerp(INK, tone)
	var shadow := Color(TEXT_SHADOW, TEXT_SHADOW.a * (1.0 - tone))
	for l in o.labels:
		(l as Label).add_theme_color_override("font_color", c)
		(l as Label).add_theme_color_override("font_shadow_color", shadow)
	if o.icon:
		(o.icon as MenuIcon).color = c


## Gap vertical fijo entre las partes del menú.
func _gap(parent: Control, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


func _apply_volumes() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.apply_volumes()


## Texto blanco con una sombra suave abajo (sin contorno).
func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(2, font_size / 12))
	l.add_theme_constant_override("shadow_outline_size", maxi(3, font_size / 8))
	return l


## Penumbra suave y redonda detrás del menú: los textos se leen también
## cuando el fondo es muy claro (de día, al atardecer).
static func _shade() -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.12, 0.04, 0.24, 0.34))
	g.set_color(1, Color(0.12, 0.04, 0.24, 0.0))
	g.add_point(0.55, Color(0.12, 0.04, 0.24, 0.2))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 256
	tex.height = 256
	tex.use_hdr = true
	var r := TextureRect.new()
	r.name = "Shade"
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.anchor_left = 0.12
	r.anchor_right = 0.88
	r.anchor_top = -0.05
	r.anchor_bottom = 1.05
	return r


## Botones sin caja y barras de volumen gruesas: lo lleno en el celeste de
## los cantos de la tabla, perilla blanca.
static func _make_theme() -> Theme:
	var t := Theme.new()
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(state, "Button", empty)
	t.set_stylebox("focus", "HSlider", empty)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(INK, 0.35)
	track.set_corner_radius_all(5)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.2, 0.7, 0.84)
	fill.set_corner_radius_all(5)
	fill.content_margin_top = 4.0
	fill.content_margin_bottom = 4.0
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := _knob_texture()
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	return t


## Perilla de las barras: círculo blanco con un borde suave apenas más oscuro.
## Se arma al triple de tamaño y se dibuja chica, así queda nítida en
## pantallas grandes.
static func _knob_texture() -> ImageTexture:
	var px := 66
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / 3.0
			var a := clampf(10.0 - d, 0.0, 1.0)
			var white := clampf(9.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(Color(0.55, 0.6, 0.7).lerp(Color.WHITE, white), a))
	var tex := ImageTexture.create_from_image(img)
	tex.set_size_override(Vector2i(px / 3, px / 3))
	return tex
