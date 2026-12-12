class_name DialogueBox
extends Control
## Subtítulos de los diálogos, como en los juegos de mundo abierto: abajo al
## medio, la cara de quien habla (en vivo, ver SpeakerPortrait), su nombre y lo
## que dice, que aparece letra por letra con su voz de pititos. No es una
## ventana: nunca pausa el juego ni hay que apretar nada para seguir. Cada
## línea se va sola cuando dio tiempo a leerla (o cuando quien la puso la
## cambia).
##
## Una línea es un dato (Dictionary): quién habla ("who", ver Cast), qué dice
## ("text") y cuánto queda después de escrita ("hold", en s: negativo, lo que
## lleve leerla; INF, hasta que llegue otra). En el texto:
##   [jump] [turbo] [drift] [steer] [dive] [look_back]: el ícono de ese
##       control, botón del mando o tecla según con qué se juega (ControlGlyph).
##   *así*: resaltado.
## La usa el tutorial (ver TutorialDirector) y la puede usar cualquier modo
## con personajes que hablan: Hud.dialogue() la arma la primera vez.

signal line_started(line: Dictionary)
## La línea terminó: se fue sola o la reemplazó otra.
signal line_done(line: Dictionary)

const TEXT_SIZE := 25
const NAME_SIZE := 17
const PORTRAIT := 104.0
const WIDTH := 690.0
const GAP := 16.0
## Abajo de todo (px desde el borde).
const BOTTOM := 18.0
const CHARS_PER_SECOND := 40.0
## Tiempo para leer después de escrita: lo de base más esto por letra (s;
## mientras se escribe ya se va leyendo: una línea larga queda unos 7 s).
const READ_BASE := 1.4
const READ_PER_CHAR := 0.035
const EMPH_COLOR := Color(1.0, 0.86, 0.2)
const VOICE_DB := -9.0
const GLYPH := &"glyph"
## Las vocales de las voces (ver tools/make_sfx.py, voice_sounds).
const VOWELS := {"a": "a", "á": "a", "e": "e", "é": "e", "i": "i", "í": "i", "o": "o", "ó": "o", "u": "u", "ú": "u"}

## true: íconos de mando; false: teclas (lo pone la HUD).
var pad: bool = true:
	set(value):
		if value != pad:
			pad = value
			for part in _parts:
				if part[0] is ControlGlyph:
					(part[0] as ControlGlyph).pad = value
## Cuánto se sube (px): cuando abajo al medio está el cartel de levantarse.
var lift: float = 0.0

## Las que esperan su turno.
var queue: Array[Dictionary] = []
## Cuántas sílabas sonaron (para los tests).
var syllables: int = 0
## La que se está mostrando (vacía: ninguna).
var current: Dictionary = {}

var _portrait: SpeakerPortrait
var _name: Label
var _flow: HFlowContainer
var _column: VBoxContainer
var _shade: TextureRect
var _voice: AudioStreamPlayer
## [nodo, desde qué letra, cuántas letras] de cada pedazo del texto.
var _parts: Array = []
## El texto sin marcas (los íconos cuentan como una letra).
var _plain: String = ""
var _shown: float = 0.0
var _hold: float = 0.0
var _pause: float = 0.0
var _last_voiced: int = -1
var _alpha: float = 0.0
var _lift_now: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5


func _ready() -> void:
	# Una sombra suave detrás (no una caja): para leer sobre el agua clara.
	_shade = TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.03, 0.08, 0.5))
	grad.set_color(1, Color(0.0, 0.03, 0.08, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 64
	_shade.texture = tex
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_portrait = SpeakerPortrait.new()
	_portrait.name = "Portrait"
	_portrait.size = Vector2(PORTRAIT, PORTRAIT)
	add_child(_portrait)
	_column = VBoxContainer.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", 2)
	_column.position = Vector2(PORTRAIT + GAP, 0.0)
	_column.custom_minimum_size.x = WIDTH - PORTRAIT - GAP
	add_child(_column)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", NAME_SIZE)
	_name.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_name.add_theme_constant_override("outline_size", 6)
	_name.uppercase = true
	_column.add_child(_name)
	_flow = HFlowContainer.new()
	_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flow.add_theme_constant_override("h_separation", 7)
	_flow.add_theme_constant_override("v_separation", 0)
	_column.add_child(_flow)
	_voice = AudioStreamPlayer.new()
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		_voice.bus = audio.SFX_BUS
	add_child(_voice)
	modulate.a = 0.0
	visible = false


## Pone una línea en la fila (se muestra cuando terminen las de antes).
func say(who: StringName, text: String, hold: float = -1.0) -> Dictionary:
	var line := {"who": who, "text": text, "hold": hold}
	queue.append(line)
	return line


## La muestra ya, sacando lo que se estaba diciendo y lo que esperaba.
func say_now(who: StringName, text: String, hold: float = -1.0) -> Dictionary:
	queue.clear()
	_end_current()
	var line := say(who, text, hold)
	_next()
	return line


## Que se vaya todo.
func clear() -> void:
	queue.clear()
	_end_current()


## true mientras hay algo que decir (lo que se muestra o lo que espera).
func busy() -> bool:
	return not current.is_empty() or not queue.is_empty()


## La línea actual ya terminó de escribirse.
func typed() -> bool:
	return not current.is_empty() and _shown >= _plain.length()


## Que la línea actual se vaya apenas termine de escribirse.
func let_go() -> void:
	if not current.is_empty():
		_hold = minf(_hold, 0.6)
		current["hold"] = 0.6


func _end_current() -> void:
	if current.is_empty():
		return
	var old := current
	current = {}
	line_done.emit(old)


func _next() -> void:
	if queue.is_empty():
		return
	current = queue.pop_front()
	_build(str(current.get("text", "")))
	var who: StringName = current.get("who", &"")
	_name.text = Cast.display_name(who)
	_name.add_theme_color_override("font_color", Cast.color(who))
	_portrait.show_speaker(who)
	_shown = 0.0
	_pause = 0.0
	_last_voiced = -1
	var hold := float(current.get("hold", -1.0))
	_hold = hold if hold >= 0.0 else READ_BASE + READ_PER_CHAR * _plain.length()
	visible = true
	line_started.emit(current)


## Arma los pedazos del texto: palabras (con su color) e íconos. Cada palabra
## (con lo que tenga pegado: un ícono y su punto) va junta en la fila.
func _build(text: String) -> void:
	for c in _flow.get_children():
		c.queue_free()
	_parts.clear()
	_plain = ""
	var emph := false
	var re := RegEx.create_from_string("\\[([a-z_]+)\\]|\\*")
	for word in text.split(" ", false):
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flow.add_child(box)
		var at := 0
		for m in re.search_all(word):
			if m.get_start() > at:
				_add_text(box, word.substr(at, m.get_start() - at), emph)
			if m.get_string() == "*":
				emph = not emph
			else:
				_add_glyph(box, StringName(m.get_string(1)))
			at = m.get_end()
		if at < word.length():
			_add_text(box, word.substr(at), emph)
		_plain += " "
	_plain = _plain.strip_edges(false, true)


func _add_text(box: HBoxContainer, text: String, emph: bool) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", TEXT_SIZE)
	l.add_theme_color_override("font_color", EMPH_COLOR if emph else Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	l.visible_characters = 0
	box.add_child(l)
	_parts.append([l, _plain.length(), text.length()])
	_plain += text


func _add_glyph(box: HBoxContainer, act: StringName) -> void:
	var g := ControlGlyph.new()
	g.icon = 30.0
	g.pad = pad
	g.action = act
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.modulate.a = 0.0
	box.add_child(g)
	_parts.append([g, _plain.length(), 1])
	_plain += "#"


func _process(delta: float) -> void:
	if current.is_empty() and not queue.is_empty():
		_next()
	var talking := not current.is_empty()
	if talking:
		_type(delta)
	_alpha = move_toward(_alpha, 1.0 if talking else 0.0, delta / (0.15 if talking else 0.3))
	modulate.a = _alpha
	if _alpha <= 0.0 and not talking:
		if visible:
			visible = false
			_portrait.hide_speaker()
		return
	_lift_now = move_toward(_lift_now, lift, delta * 900.0)
	_layout()


func _type(delta: float) -> void:
	var total := _plain.length()
	if _shown < total:
		if _pause > 0.0:
			_pause -= delta
		else:
			var before := int(_shown)
			_shown = minf(_shown + delta * CHARS_PER_SECOND * Cast.rate(current.get("who", &"")), total)
			for i in range(before, int(_shown)):
				_on_letter(i)
		_reveal()
		return
	_hold -= delta
	if _hold <= 0.0 and float(current.get("hold", -1.0)) != INF:
		_end_current()
		_next()


## Apareció la letra `i`: una sílaba cada dos letras (con su vocal) y un
## respiro en los puntos y las comas.
func _on_letter(i: int) -> void:
	var ch := _plain[i]
	if ch in ".!?":
		_pause = 0.2
	elif ch in ",:;":
		_pause = 0.09
	if i - _last_voiced < 2 or not _is_letter(ch):
		return
	_last_voiced = i
	syllables += 1
	_portrait.syllable()
	var vowel := "a"
	for k in range(i, mini(i + 4, _plain.length())):
		var c := _plain[k].to_lower()
		if VOWELS.has(c):
			vowel = VOWELS[c]
			break
	var audio := get_node_or_null("/root/AudioManager")
	var stream: AudioStream = audio.sfx_stream("voice_" + vowel) if audio else null
	if stream:
		_voice.stream = stream
		_voice.volume_db = VOICE_DB
		_voice.pitch_scale = Cast.pitch(current.get("who", &"")) * randf_range(0.93, 1.07)
		_voice.play()


static func _is_letter(ch: String) -> bool:
	return ch.to_lower() != ch.to_upper() or ch.is_valid_int()


func _reveal() -> void:
	var n := int(_shown)
	for part in _parts:
		var node: Control = part[0]
		var from: int = part[1]
		if node is Label:
			(node as Label).visible_characters = clampi(n - from, 0, int(part[2]))
		else:
			node.modulate.a = 1.0 if n > from else 0.0


## Abajo al medio, creciendo para arriba: la cara a la izquierda, centrada
## con el texto.
func _layout() -> void:
	var col_h := _column.get_combined_minimum_size().y
	var h := maxf(PORTRAIT, col_h)
	offset_bottom = -BOTTOM - _lift_now
	offset_top = offset_bottom - h
	_portrait.position = Vector2(0.0, (h - PORTRAIT) * 0.5)
	_column.position = Vector2(PORTRAIT + GAP, (h - col_h) * 0.5)
	_column.size = Vector2(WIDTH - PORTRAIT - GAP, col_h)
	var pad_px := Vector2(70.0, 26.0)
	_shade.position = -pad_px
	_shade.size = Vector2(WIDTH, h) + pad_px * 2.0


## El texto tal como se lee (sin marcas; cada ícono, su nombre de tecla). Para
## los tests y para medir.
static func plain_text(text: String) -> String:
	var out := RegEx.create_from_string("\\[([a-z_]+)\\]").sub(text, "#", true)
	return out.replace("*", "")
