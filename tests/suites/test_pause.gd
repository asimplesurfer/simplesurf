extends "res://tests/test_base.gd"
## La pausa con mando: la cruz y el stick mueven las opciones con CUALQUIER
## mando, no solo con el número 0. (Las acciones de menú de Godot, ui_up /
## ui_down..., traen el mando solo para el dispositivo 0: con el mando en otro
## número, A elegía pero no se podía subir ni bajar. Pasó más de una vez.)

## Mandos con los que se prueba (en el navegador el id no siempre es 0).
const DEVICES := [0, 1, 2, 5]


func run() -> void:
	print("Pausa con mando (cualquier mando):")
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame
	_race = _main.get_node("RaceManager") as RaceManager
	_race.skip_countdown()
	for i in 5:
		await process_frame
	_race.toggle_pause()
	for i in 3:
		await process_frame
	var pause := _race.pause_menu
	_check(pause != null and pause.is_open(), "Start / ESC abre la pausa")

	# Lo que mueve los menús de Godot escucha a todos los mandos.
	var stuck: Array[String] = []
	for action in InputSetup.UI_NAV_ACTIONS:
		for ev in InputMap.action_get_events(action):
			if (ev is InputEventJoypadButton or ev is InputEventJoypadMotion) and ev.device != InputSetup.ALL_PADS:
				stuck.append("%s (%s, mando %d)" % [action, ev.as_text(), ev.device])
	_check(stuck.is_empty(), "las acciones de los menús escuchan a todos los mandos %s" % str(stuck))

	var names := ["Continuar", "Reiniciar", "Ajustes", "Volver al menú"]
	for device in DEVICES:
		_focus(pause, "Continuar")
		await _pad_button(device, JOY_BUTTON_DPAD_DOWN)
		var after_dpad := _focused_name()
		await _stick(device, JOY_AXIS_LEFT_Y, 1.0)
		var after_stick := _focused_name()
		await _pad_button(device, JOY_BUTTON_DPAD_UP)
		await _pad_button(device, JOY_BUTTON_DPAD_UP)
		var after_up := _focused_name()
		await _stick(device, JOY_AXIS_LEFT_Y, -1.0)
		var wrapped := _focused_name()
		_check(after_dpad == names[1] and after_stick == names[2] and after_up == names[0] and wrapped == names[3],
			"mando %d: la cruz y el stick suben y bajan de a una (%s, %s, %s, %s)" % [device, after_dpad, after_stick, after_up, wrapped])

	# El teclado sigue igual.
	_focus(pause, "Continuar")
	await _arrow(KEY_DOWN)
	_check(_focused_name() == "Reiniciar", "las flechas también (%s)" % _focused_name())

	# En Ajustes, con un mando que no es el 0: baja a Efectos y el stick a la
	# derecha sube el volumen.
	var settings := pause.get_node("Menu").find_child("Ajustes", true, false) as Button
	settings.pressed.emit()
	await process_frame
	await process_frame
	var saved_sfx := pause.sfx_slider.value
	pause.sfx_slider.value = 50.0
	await _pad_button(2, JOY_BUTTON_DPAD_DOWN)
	var on_sfx := pause.sfx_slider.has_focus()
	await _stick(2, JOY_AXIS_LEFT_X, 1.0)
	_check(on_sfx and is_equal_approx(pause.sfx_slider.value, 50.0 + PauseMenu.VOLUME_STEP),
		"en Ajustes, otro mando baja a Efectos y sube el volumen (%.0f)" % pause.sfx_slider.value)
	pause.sfx_slider.value = saved_sfx

	# A elige con cualquier mando (Volver de los ajustes y Continuar).
	await _pad_button(2, JOY_BUTTON_DPAD_DOWN)
	await _pad_button(2, JOY_BUTTON_A)
	await process_frame
	_check(settings.has_focus(), "A (otro mando) en Volver lleva a la pausa (%s)" % _focused_name())
	_focus(pause, "Continuar")
	await _pad_button(5, JOY_BUTTON_A)
	_check(not pause.is_open() and not root.get_tree().paused, "A (otro mando) en Continuar vuelve al juego")
	_main.queue_free()
	await process_frame


func _focused_name() -> String:
	var f := root.get_viewport().gui_get_focus_owner()
	return String(f.name) if f else "(nada)"


func _focus(pause: PauseMenu, option: String) -> void:
	(pause.get_node("Menu").find_child(option, true, false) as Control).grab_focus()


func _pad_button(device: int, button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	var released := e.duplicate() as InputEventJoypadButton
	released.pressed = false
	Input.parse_input_event(released)
	await process_frame


## Empuja el stick a fondo y lo suelta.
func _stick(device: int, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await process_frame
	var back := e.duplicate() as InputEventJoypadMotion
	back.axis_value = 0.0
	Input.parse_input_event(back)
	await process_frame


func _arrow(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	var up := e.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
