class_name PauseMenu
extends CanvasLayer
## Menú de pausa (ESC o Start durante la partida): frena el juego y deja seguir,
## reiniciar, volver al menú y bajar el volumen de la música y de los efectos
## por separado (se guardan). Se maneja con flechas / stick y A / ESPACIO;
## B / ESC vuelve al juego.
##
## Atrás, el juego se sigue viendo en vivo pero fuera de foco y luminoso (ver
## ui/shaders/pause_backdrop.gdshader): al abrir, el foco se va de a poco; al
## cerrar, vuelve de a poco mientras el juego ya sigue.
##
## Encima, sin caja: un logo de olas, "Pausa" en letra fina y espaciada, y las
## opciones como ícono + texto. La elegida queda adentro de una píldora de
## vidrio con brillo (ui/shaders/menu_pill.gdshader) que se desliza de una a
## otra; las demás quedan más tenues.
##
## Con el juego en pausa la escena no cambia: cuando el fondo termina de
## desenfocarse, las vistas 3D dejan de dibujarse (queda su última imagen) y
## solo se mueve el efecto. Al cerrar vuelven a dibujarse enseguida.

## Paso de las barras de volumen (0..100).
const VOLUME_STEP := 10.0
const BACKDROP_SHADER := preload("res://ui/shaders/pause_backdrop.gdshader")
const PILL_SHADER := preload("res://ui/shaders/menu_pill.gdshader")
## Letra del menú: Nunito (redondeada; se le elige el grosor). Licencia OFL,
## ver assets/fonts/nunito-OFL.txt.
const FONT := preload("res://assets/fonts/nunito-latin-wght.woff2")
## Segundos que tarda el fondo en desenfocarse al abrir y en volver al cerrar.
const OPEN_TIME := 0.5
const CLOSE_TIME := 0.35
## Tamaño de cada opción (el de la píldora que la marca) y espacio entre ellas.
const OPTION_SIZE := Vector2(340.0, 60.0)
const OPTION_GAP := 12.0
## Margen alrededor de la píldora para su brillo.
const PILL_GLOW := 34.0
## Qué tan rápido se desliza la píldora y se aclaran / apagan los textos.
const PILL_SPEED := 16.0
## Transparencia del texto de las opciones no elegidas.
const DIM_ALPHA := 0.7
## Espacio extra entre las letras del título.
const TITLE_SPACING := 16
## Cuánto sube el menú mientras aparece.
const RISE := 14.0

var session: GameSession
var music_slider: HSlider
var sfx_slider: HSlider
## Fondo desenfocado (lee la pantalla de atrás).
var backdrop: ColorRect
## Píldora de vidrio que marca la opción elegida.
var pill: ColorRect
var _menu: Control
var _first: Button
## Opciones en orden: {focus: lo que toma el foco, frame: lo que rodea la
## píldora, content: lo que se apaga si no está elegida}.
var _options: Array[Dictionary] = []
var _pill_alpha: float = 0.0
var _opened_frame: int = -1
var _open: bool = false
var _amount: float = 0.0
var _fade: Tween
## Vistas congeladas mientras la pausa está abierta -> cómo se actualizaban.
var _frozen: Dictionary = {}


func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_build()


func is_open() -> bool:
	return _open


## Cuánto está desenfocado el fondo (0 nítido, 1 del todo).
func blur_amount() -> float:
	return _amount


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_opened_frame = Engine.get_process_frames()
	get_tree().paused = true
	music_slider.set_value_no_signal(GameSettings.music_volume * 100.0)
	sfx_slider.set_value_no_signal(GameSettings.sfx_volume * 100.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu.visible = true
	_menu.modulate.a = 0.0
	_menu.position.y = RISE
	_first.grab_focus()
	_animate(1.0, OPEN_TIME)


## Vuelve al juego enseguida; el fondo recupera el foco de a poco.
func close() -> void:
	if not _open:
		return
	_open = false
	_freeze_views(false)
	_menu.visible = false
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	GameSettings.save_settings()
	_animate(0.0, CLOSE_TIME)


## Lleva el desenfoque hasta `target` (y el menú aparece al abrir, subiendo
## un poco). Si se
## abre o se cierra a mitad de camino, sigue desde donde estaba.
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
	# La píldora va antes que las opciones: queda atrás de los textos.
	pill = ColorRect.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_mat := ShaderMaterial.new()
	pill_mat.shader = PILL_SHADER
	pill_mat.set_shader_parameter("glow", PILL_GLOW)
	pill.material = pill_mat
	_menu.add_child(pill)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	center.add_child(box)
	var logo := MenuIcon.new()
	logo.kind = MenuIcon.Kind.WAVE
	logo.color = Color(1.0, 0.95, 1.0, 0.88)
	logo.custom_minimum_size = Vector2(54.0, 30.0)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(logo)
	_gap(box, 16.0)
	box.add_child(_title("Pausa"))
	_gap(box, 34.0)

	_first = _option(box, "Seguir", MenuIcon.Kind.PLAY, close)
	_gap(box, OPTION_GAP)
	_option(box, "Reiniciar", MenuIcon.Kind.RESTART, func() -> void:
		close()
		if session:
			session.restart()
	)
	_gap(box, OPTION_GAP)
	_option(box, "Volver al menú", MenuIcon.Kind.BACK, func() -> void:
		close()
		if session:
			session.back_to_menu()
	)
	_gap(box, 26.0)
	var line := ColorRect.new()
	line.color = Color(1.0, 1.0, 1.0, 0.16)
	line.custom_minimum_size = Vector2(OPTION_SIZE.x * 0.55, 1.0)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	_gap(box, 16.0)
	music_slider = _volume_row(box, "Música", GameSettings.music_volume, func(v: float) -> void:
		GameSettings.music_volume = v
		_apply_volumes()
	)
	_gap(box, OPTION_GAP)
	sfx_slider = _volume_row(box, "Efectos", GameSettings.sfx_volume, func(v: float) -> void:
		GameSettings.sfx_volume = v
		_apply_volumes()
	)
	_link_focus()

	var help := _label("ESC / Start / B: seguir · A: elegir · flechas: moverse y cambiar el volumen", 15)
	help.modulate.a = 0.55
	help.anchor_left = 0.0
	help.anchor_right = 1.0
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_top = -46.0
	help.offset_bottom = -22.0
	_menu.add_child(help)


## Penumbra suave y redonda detrás del menú: el texto blanco se lee también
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


## Letra fina y estirada para el título, como un cartel de cine.
func _title(text: String) -> Control:
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {"wght": 220}
	font.spacing_glyph = TITLE_SPACING
	var l := _label(text, 48)
	l.add_theme_font_override("font", font)
	l.modulate.a = 0.96
	# El espacio de más va después de cada letra (también la última): se
	# compensa a la izquierda para que la palabra quede centrada.
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", TITLE_SPACING)
	pad.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(l)
	return pad


## Opción del menú: ícono + texto, sin caja (la marca la píldora cuando está
## elegida). El mouse la elige al pasar por encima.
func _option(parent: Control, text: String, icon: MenuIcon.Kind, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = text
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
	row.add_theme_constant_override("separation", 18)
	b.add_child(row)
	var ic := MenuIcon.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(24.0, 24.0)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := _label(text, 24)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_options.append({"focus": b, "frame": b, "content": row})
	return b


## Fila "Música ----o---- 40%": la barra se mueve con izquierda / derecha.
func _volume_row(parent: Control, title: String, value: float, on_change: Callable) -> HSlider:
	var frame := MarginContainer.new()
	frame.custom_minimum_size = Vector2(OPTION_SIZE.x, 46.0)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_constant_override("margin_left", 30)
	frame.add_theme_constant_override("margin_right", 26)
	parent.add_child(frame)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	frame.add_child(row)
	var l := _label(title, 18)
	l.custom_minimum_size.x = 74.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = VOLUME_STEP
	slider.value = value * 100.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 24.0
	slider.focus_mode = Control.FOCUS_ALL
	slider.mouse_entered.connect(slider.grab_focus)
	row.add_child(slider)
	var pct := _label("%d%%" % roundi(value * 100.0), 18)
	pct.custom_minimum_size.x = 48.0
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pct)
	slider.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % roundi(v)
		on_change.call(v / 100.0)
	)
	frame.mouse_entered.connect(slider.grab_focus)
	_options.append({"focus": slider, "frame": frame, "content": row})
	return slider


## Arriba / abajo recorren las opciones en ronda (de la última a la primera).
func _link_focus() -> void:
	var n := _options.size()
	for i in n:
		var c: Control = _options[i].focus
		var prev: Control = _options[(i - 1 + n) % n].focus
		var next: Control = _options[(i + 1) % n].focus
		c.focus_neighbor_top = c.get_path_to(prev)
		c.focus_neighbor_bottom = c.get_path_to(next)
		c.focus_previous = c.get_path_to(prev)
		c.focus_next = c.get_path_to(next)


## La píldora sigue a la opción elegida (se desliza) y el texto de las demás
## queda más tenue.
func _process(delta: float) -> void:
	if not visible or not _menu.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	# Recién abierto, todo va directo a su lugar (sin deslizarse).
	var settle := Engine.get_process_frames() - _opened_frame < 3
	var k := 1.0 if settle else 1.0 - exp(-delta * PILL_SPEED)
	var frame: Control = null
	for o in _options:
		var on: bool = o.focus == focus
		if on:
			frame = o.frame
		var content := o.content as CanvasItem
		content.modulate.a = lerpf(content.modulate.a, 1.0 if on else DIM_ALPHA, k)
	var pill_mat := pill.material as ShaderMaterial
	_pill_alpha = lerpf(_pill_alpha, 1.0 if frame else 0.0, k)
	pill_mat.set_shader_parameter("alpha", _pill_alpha)
	if frame == null:
		return
	var goal := Rect2(frame.global_position - _menu.global_position, frame.size).grow(PILL_GLOW)
	pill.position = pill.position.lerp(goal.position, k)
	pill.size = pill.size.lerp(goal.size, k)
	pill_mat.set_shader_parameter("rect_size", pill.size)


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


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	return l


## Letra redondeada y fina (Nunito), texto blanco, botones sin caja y barras
## de volumen finas con un punto brillante.
static func _make_theme() -> Theme:
	var t := Theme.new()
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {"wght": 500}
	t.default_font = font
	t.default_font_size = 22
	t.set_color("font_color", "Label", Color.WHITE)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(state, "Button", empty)
	t.set_stylebox("focus", "HSlider", empty)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1.0, 1.0, 1.0, 0.22)
	track.set_corner_radius_all(2)
	track.content_margin_top = 2.0
	track.content_margin_bottom = 2.0
	t.set_stylebox("slider", "HSlider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color(1.0, 1.0, 1.0, 0.85)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var dot := _dot_texture()
	t.set_icon("grabber", "HSlider", dot)
	t.set_icon("grabber_highlight", "HSlider", dot)
	return t


## Punto blanco con un halo suave (el que se arrastra en las barras). Se arma
## al triple de tamaño y se dibuja chico, así queda nítido en pantallas grandes.
static func _dot_texture() -> ImageTexture:
	var px := 54
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / 3.0
			var core := clampf(6.0 - d, 0.0, 1.0)
			var halo := clampf(1.0 - (d - 6.0) / 3.0, 0.0, 1.0) * 0.3
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, maxf(core, halo)))
	var tex := ImageTexture.create_from_image(img)
	tex.set_size_override(Vector2i(px / 3, px / 3))
	return tex
