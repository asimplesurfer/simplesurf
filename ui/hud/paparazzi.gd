class_name Paparazzi
extends Control
## Modo trucos: con mucho combo aparecen los aficionados en la pantalla y le
## sacan fotos al surfista. Se asoman desde el borde de abajo (se los ve de
## espaldas, mirando al surfista como nosotros): saltan, agitan los brazos,
## levantan carteles y celulares, y cada tanto alguien dispara un flash.
##
## `level` lo pone el HUD según el combo: 0 = nadie; hasta 1 = la fila
## completa (primero aparecen los de las esquinas; el medio, donde está el
## surfista, se llena al final y con gente más baja); más de 1 = locura (el
## COMBO MAXIMO, un trucazo): saltan más y los flashes no paran.

const INK := Color(0.05, 0.13, 0.2)
const FANS := 15
const SKINS: Array[Color] = [Color("f6d2ad"), Color("e0aa78"), Color("b97a4c"), Color("8a5632"), Color("ffe1c4")]
const SHIRTS: Array[Color] = [
	Color("ff5a5f"), Color("ffb400"), Color("19c3a6"), Color("3d8bfd"), Color("b25cff"),
	Color("ff7ac8"), Color("f4f4f4"), Color("7bd63c"),
]
const HAIRS: Array[Color] = [Color("2b1b12"), Color("5a3418"), Color("d9a441"), Color("111418"), Color("a8431f"), Color("e8e2d8")]
const SIGNS: Array[String] = ["10", "¡OLÉ!", "10", "WOW", "¡GOL!"]
## Lo que mide un aficionado a tamaño 1, en una pantalla de 1080 de alto (px):
## ancho de hombros, radio de la cabeza y cuánto asoma.
const SHOULDERS := 62.0
const HEAD := 31.0
const RISE := 205.0
## Cada cuánto alguien saca una foto (s): con poco público y con la fila llena.
const PHOTO_EVERY := Vector2(1.1, 0.16)
const FLASH_TIME := 0.24

## Cuánto público tiene que haber (lo pone el HUD) y cuánto hay (va de a poco).
var level: float = 0.0
var shown: float = 0.0
## Fotos que se sacaron (para los tests).
var photos: int = 0
## Lo que hay que dejar libre a la izquierda (px): ahí está el minimapa.
var clear_left: float = 0.0

var _fans: Array = []
var _flashes: Array = []
var _photo_timer: float = 0.0
var _screen_flash: float = 0.0
## Cuándo sonó el último clic de una ráfaga (s) y cada cuánto pueden sonar.
const CLICK_GAP := 0.07
var _clicked_at: float = -10.0
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 23
	for i in FANS:
		var x := (i + 0.5) / FANS + _rng.randf_range(-0.012, 0.012)
		# Las esquinas primero; el medio al final (y más bajos: ahí está el surfista).
		var side := absf(x - 0.5) * 2.0
		var prop := 0
		var roll := _rng.randf()
		if roll < 0.42:
			prop = 1
		elif roll < 0.6:
			prop = 2
		_fans.append({
			"x": x,
			"size": lerpf(0.78, 1.12, side) * _rng.randf_range(0.92, 1.08),
			"at": clampf(lerpf(0.72, 0.02, side) + _rng.randf_range(-0.06, 0.06), 0.0, 0.8),
			"skin": SKINS[_rng.randi() % SKINS.size()],
			"shirt": SHIRTS[_rng.randi() % SHIRTS.size()],
			"hair": HAIRS[_rng.randi() % HAIRS.size()],
			"style": _rng.randi() % 3,
			"phase": _rng.randf() * TAU,
			"speed": _rng.randf_range(6.5, 9.5),
			# 0: agita los brazos; 1: celular; 2: cartel.
			"prop": prop,
			"sign": SIGNS[_rng.randi() % SIGNS.size()],
			"hand": Vector2.ZERO,
		})


## Varias fotos juntas (un momento grande).
func burst(count: int = 6) -> void:
	for i in count:
		_take_photo(true)
	_screen_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	shown = move_toward(shown, level, delta * (1.6 if level > shown else 0.7))
	if shown <= 0.001 and _flashes.is_empty() and _screen_flash <= 0.0:
		if visible:
			visible = false
		return
	visible = true
	if shown > 0.05:
		_photo_timer -= delta
		if _photo_timer <= 0.0:
			var k := clampf(shown, 0.0, 1.0)
			_photo_timer = lerpf(PHOTO_EVERY.x, PHOTO_EVERY.y, k) * _rng.randf_range(0.6, 1.4)
			if shown > 1.0:
				_photo_timer *= 0.6
			_take_photo(false)
	for f in _flashes:
		f.age += delta
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return f.age < FLASH_TIME)
	_screen_flash = maxf(_screen_flash - delta * 3.5, 0.0)
	queue_redraw()


## Dónde va el aficionado `f` a lo ancho (px): repartidos en lo que queda a
## la derecha de `clear_left`.
func fan_x(f: Dictionary, unit: float) -> float:
	var from := clear_left + SHOULDERS * unit * 0.7 if clear_left > 0.0 else 0.0
	return lerpf(from, size.x, float(f.x))


## Cuánto asomó el aficionado `f` (0 escondido .. 1 entero).
func _risen(f: Dictionary) -> float:
	return smoothstep(float(f.at), float(f.at) + 0.22, shown)


## Alguien dispara el flash: uno de los que tienen celular (si asomó), o
## cualquiera. `big`: también destella la pantalla.
func _take_photo(big: bool) -> void:
	var ready: Array = []
	for f in _fans:
		if _risen(f) > 0.6 and int(f.prop) == 1:
			ready.append(f)
	if ready.is_empty():
		for f in _fans:
			if _risen(f) > 0.6:
				ready.append(f)
	var at := Vector2(_rng.randf_range(0.1, 0.9) * size.x, size.y * _rng.randf_range(0.78, 0.9))
	if not ready.is_empty():
		var f: Dictionary = ready[_rng.randi() % ready.size()]
		if f.hand != Vector2.ZERO:
			at = f.hand
	_flashes.append({"at": at, "age": 0.0, "size": _rng.randf_range(0.8, 1.25) * (1.3 if big else 1.0)})
	_screen_flash = maxf(_screen_flash, 0.55 if big else 0.3)
	photos += 1
	_click(big)


## El clic de la cámara (en una ráfaga, no todos: sería una ametralladora).
func _click(big: bool) -> void:
	if big and _time - _clicked_at < CLICK_GAP:
		return
	_clicked_at = _time
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play("shutter", -9.0 if big else -13.0, _rng.randf_range(0.9, 1.25))


func _draw() -> void:
	var unit := size.y / 1080.0
	for f in _fans:
		var k := _risen(f)
		if k > 0.001:
			_draw_fan(f, k, unit)
	if _screen_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.16 * _screen_flash))
	for fl in _flashes:
		_draw_flash(fl, unit)


func _draw_fan(f: Dictionary, k: float, unit: float) -> void:
	var s: float = float(f.size) * unit
	var cx: float = fan_x(f, unit)
	# Cuánto salta: más con más público.
	var crazy := clampf(shown, 0.3, 1.6)
	var beat := absf(sin(_time * float(f.speed) + float(f.phase)))
	var jump := beat * 26.0 * s * crazy
	# Entra de abajo, con un rebote chico al llegar.
	var e := 1.0 - pow(1.0 - k, 3.0)
	var top := size.y + (1.0 - e) * RISE * s * 1.3 - jump
	var head_c := Vector2(cx, top - RISE * s + HEAD * s)
	var shoulder_y := head_c.y + HEAD * s * 1.25
	var sw := SHOULDERS * s
	# Todavía entero debajo de la pantalla (con las manos y todo): nada que dibujar.
	if head_c.y - 190.0 * s > size.y:
		f.hand = Vector2.ZERO
		return
	var skin: Color = f.skin
	var shirt: Color = f.shirt
	var hair: Color = f.hair
	# Brazos (detrás del cuerpo): los dos arriba, moviéndose.
	var wave := sin(_time * float(f.speed) * 0.5 + float(f.phase) * 1.7)
	var prop := int(f.prop)
	var hands: Array[Vector2] = []
	for side: float in [-1.0, 1.0]:
		var sh := Vector2(cx + side * sw * 0.86, shoulder_y + 12.0 * s)
		var spread: float = 0.55 + 0.28 * wave * side
		if prop == 2:
			spread = 0.22
		elif prop == 1 and side > 0.0:
			spread = 0.12 + 0.05 * wave
		var elbow := sh + Vector2(side * sin(spread) * 52.0, -cos(spread) * 52.0) * s
		var fore: float = spread * 0.35 - 0.25 * wave * side
		if prop == 2:
			fore = 0.0
		var hand := elbow + Vector2(side * sin(fore) * 50.0, -cos(fore) * 50.0) * s
		draw_polyline(PackedVector2Array([sh, elbow, hand]), INK, 26.0 * s, true)
		draw_polyline(PackedVector2Array([sh, elbow, hand]), skin, 17.0 * s, true)
		# La manga.
		var sleeve := sh.lerp(elbow, 0.55)
		draw_line(sh, sleeve, INK, 30.0 * s, true)
		draw_line(sh, sleeve, shirt, 21.0 * s, true)
		draw_circle(hand, 15.0 * s, INK)
		draw_circle(hand, 11.0 * s, skin)
		hands.append(hand)
	# El cuerpo: de los hombros hasta abajo de la pantalla.
	var bottom := maxf(size.y + 40.0 * unit, shoulder_y + 60.0 * s)
	var body := PackedVector2Array([
		Vector2(cx - sw, shoulder_y + 20.0 * s), Vector2(cx - sw * 0.72, shoulder_y),
		Vector2(cx + sw * 0.72, shoulder_y), Vector2(cx + sw, shoulder_y + 20.0 * s),
		Vector2(cx + sw * 1.06, bottom), Vector2(cx - sw * 1.06, bottom),
	])
	draw_colored_polygon(body, shirt)
	var outline := body.duplicate()
	outline.append(body[0])
	draw_polyline(outline, INK, 5.0 * s, true)
	# Una franja en la remera (para que no sean todos iguales).
	if int(f.style) == 1:
		draw_line(Vector2(cx - sw * 0.9, shoulder_y + 62.0 * s), Vector2(cx + sw * 0.9, shoulder_y + 62.0 * s), shirt.lightened(0.45), 16.0 * s)
	# El cuello y la cabeza, de atrás: el pelo, y las orejas a los costados.
	draw_rect(Rect2(cx - 13.0 * s, head_c.y + HEAD * s * 0.6, 26.0 * s, HEAD * s * 0.9), skin)
	for side: float in [-1.0, 1.0]:
		draw_circle(head_c + Vector2(side * HEAD * s * 0.98, 4.0 * s), 9.0 * s, INK)
		draw_circle(head_c + Vector2(side * HEAD * s * 0.98, 4.0 * s), 6.0 * s, skin)
	draw_circle(head_c, HEAD * s + 3.0 * s, INK)
	draw_circle(head_c, HEAD * s, hair)
	match int(f.style):
		0:
			# Una gorra con la visera para atrás.
			draw_arc(head_c, HEAD * s * 0.72, PI * 1.08, PI * 1.92, 12, shirt.darkened(0.25), HEAD * s * 0.56, true)
		2:
			# Un rodete.
			draw_circle(head_c + Vector2(0.0, -HEAD * s * 1.02), 15.0 * s, INK)
			draw_circle(head_c + Vector2(0.0, -HEAD * s * 1.02), 11.5 * s, hair)
	draw_arc(head_c + Vector2(0.0, -HEAD * s * 0.15), HEAD * s * 0.6, PI * 1.15, PI * 1.5, 8, hair.lightened(0.25), 4.0 * s, true)
	# Lo que lleva en las manos.
	f.hand = Vector2.ZERO
	if prop == 1:
		var h: Vector2 = hands[1]
		var phone := Rect2(h + Vector2(-17.0, -58.0) * s, Vector2(34.0, 60.0) * s)
		draw_rect(phone.grow(3.0 * s), INK)
		draw_rect(phone, Color("26303c"))
		# La pantalla: el mar y el surfista, chiquitos.
		var screen := phone.grow(-4.0 * s)
		draw_rect(screen, Color("7fd3f7"))
		draw_rect(Rect2(screen.position + Vector2(0.0, screen.size.y * 0.55), Vector2(screen.size.x, screen.size.y * 0.45)), Color("2f8fd0"))
		draw_circle(screen.get_center() + Vector2(0.0, 2.0 * s), 4.0 * s, Color("ffd34d"))
		f.hand = phone.position + Vector2(phone.size.x * 0.5, 0.0)
	elif prop == 2:
		var mid: Vector2 = (hands[0] + hands[1]) * 0.5
		var board := Rect2(mid + Vector2(-66.0, -78.0) * s, Vector2(132.0, 74.0) * s)
		draw_line(hands[0], board.position + Vector2(18.0 * s, board.size.y), INK, 7.0 * s)
		draw_line(hands[1], board.end - Vector2(18.0 * s, 0.0), INK, 7.0 * s)
		draw_rect(board.grow(4.0 * s), INK)
		draw_rect(board, Color("fffbe8"))
		var font := get_theme_default_font()
		var text := String(f.sign)
		var fs := int((54.0 if text.length() <= 2 else 36.0) * s)
		var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, board.get_center() + Vector2(-ts.x * 0.5, ts.y * 0.32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("e23a3a"))
		f.hand = board.position + Vector2(board.size.x * 0.5, 0.0)
	else:
		f.hand = hands[0]


## El destello de una foto: una estrella blanca que se abre y se apaga.
func _draw_flash(fl: Dictionary, unit: float) -> void:
	var p: float = float(fl.age) / FLASH_TIME
	var k := 1.0 - p
	var at: Vector2 = fl.at
	var r: float = float(fl.size) * unit * (40.0 + 80.0 * p)
	draw_circle(at, r * 1.5, Color(1.0, 1.0, 0.9, 0.22 * k))
	draw_circle(at, r * 0.55 * k + 4.0 * unit, Color(1.0, 1.0, 1.0, 0.95 * k))
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI * 0.5 + 0.35)
		var tip := r * (2.4 if i % 2 == 0 else 1.5)
		draw_line(at - d * tip * 0.1, at + d * tip, Color(1.0, 1.0, 1.0, 0.9 * k), maxf(7.0 * unit * k, 1.0), true)
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI * 0.5 + 0.35 + PI * 0.25)
		draw_line(at, at + d * r * 0.95, Color(1.0, 1.0, 0.85, 0.7 * k), maxf(4.0 * unit * k, 1.0), true)
