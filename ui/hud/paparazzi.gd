class_name Paparazzi
extends Control
## Modo trucos: con mucho combo el público aparece en la pantalla y le saca
## fotos al surfista. Es la misma gente de las playas y las tribunas (los
## modelos y el shader de BeachCrowd, con su ropa, sus sombreros y su
## contorno), dibujada en una vista 3D propia que se pega abajo de la
## pantalla: asoman desde el borde, se los ve de atrás y de costado (miran al
## surfista, que está en el medio), saltan y agitan las manos igual que en la
## tribuna, y los fotógrafos disparan el flash.
##
## `level` lo pone el HUD según el combo: 0 = nadie; hasta 1 = todos (primero
## aparecen los de las esquinas; el medio, donde está el surfista, se llena al
## final y asoma menos); más de 1 = locura (el COMBO MAXIMO, un trucazo):
## saltan todos y los flashes no paran.

## Alto de la pantalla en metros del público (así de grande se ve la gente) y
## la parte de abajo de la pantalla que ocupa la vista.
const SCREEN_M := 9.6
const STRIP := 0.46
## Filas, y gente como mucho por fila (entran menos si la pantalla es angosta).
const ROWS := 2
const PER_ROW := 16
## Lugar entre dos personas de la misma fila (m): apretados, como en un
## recital (en la tribuna hay más lugar, ver BeachCrowd.SPOT_GAP).
const GAP := 1.32
## La fila de atrás: cuánto más lejos está (m). Como la cámara mira un poco
## hacia abajo, se la ve más arriba: asoma entre las cabezas de la primera.
const ROW_BACK := 1.5
## Hasta dónde tapa el borde de abajo a la primera fila (m desde los pies: la
## cintura) y cuánto más abajo están los del medio.
const WAIST := 0.66
const DIP := 0.5
## Del medio para acá (0 = el medio, 1 = el borde) no hay fila de atrás.
const MIDDLE := 0.3
## Cuánto baja el que todavía no asomó (m).
const DROP := 3.6
## A qué distancia hacia adentro de la pantalla miran (m): los del medio
## quedan de espaldas y los demás, de perfil (y un poco más: `FACE_OUT`, para
## que se les vea la cara).
const LOOK_AHEAD := 1.1
const FACE_OUT := 1.12
## La cámara: cuánto mira hacia abajo (rad) y a qué distancia está (m).
const CAM_PITCH := 0.12
const CAM_BACK := 9.0
## Cuánto saltan (1 = como en la playa): menos, que acá no se les ven los
## pies y si saltan mucho quedan flotando.
const JUMP := 0.42
## Cada tanto, los que no sacan fotos se dan vuelta a festejar con nosotros
## (se les ve la cara): cada cuánto (s, mínimo y máximo) y qué parte de ese
## tiempo se quedan dados vuelta.
const TURN_EVERY := Vector2(4.5, 8.0)
const TURN_PART := 0.3
## El elenco: con este número salen bien repartidos (ropa, pelos, sombreros
## y fotógrafos). Se eligió mirando capturas.
const CAST := 8
## Uno de cada tantos es fotógrafo (repartidos: no quedan todos juntos).
const PHOTO_EVERY_FAN := 4
## La luz: la del sol del modo trucos y bastante luz pareja (no hay sombras
## fuertes: se tienen que ver bien sobre el mar).
const SUN := 1.1
const AMBIENT := Color(0.86, 0.92, 1.0)
const AMBIENT_ENERGY := 0.95
## El contorno, más grueso que en la playa (acá se los ve de cerca).
const OUTLINE := 0.022
## Tope de ancho de la vista (px): más no se nota y pesa en la web.
const MAX_WIDTH := 1920.0
## Dónde tiene el flash un fotógrafo, en su modelo (ver BeachCrowd._photographer).
const FLASH_AT := Vector3(0.14, 2.29, 0.88) * BeachCrowd.PERSON_SCALE * BeachCrowd.SIZE
## Cada cuánto alguien saca una foto (s): con poco público y con todos.
const PHOTO_EVERY := Vector2(1.1, 0.16)
const FLASH_TIME := 0.24
## Cada cuánto puede sonar el clic de una ráfaga (s).
const CLICK_GAP := 0.07

## Cuánto público tiene que haber (lo pone el HUD) y cuánto hay (va de a poco).
var level: float = 0.0
var shown: float = 0.0
## Fotos que se sacaron (para los tests).
var photos: int = 0
## Lo que hay que dejar libre a la izquierda (px): ahí está el minimapa.
var clear_left: float = 0.0:
	set(v):
		if not is_equal_approx(v, clear_left):
			clear_left = v
			_dirty = true

var _view: SubViewport
var _cam: Camera3D
## La gente: quién es cada uno (modelo, ropa, tamaño) y dónde va (ver _layout).
var _fans: Array = []
## Por modelo: su MultiMesh.
var _meshes: Dictionary = {}
var _materials: Array[ShaderMaterial] = []
var _dirty: bool = true
var _fever: float = -1.0
var _flashes: Array = []
var _photo_timer: float = 0.0
var _screen_flash: float = 0.0
var _clicked_at: float = -10.0
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = int(get_meta("seed", CAST))
	_build_view()
	_build_fans()
	resized.connect(_fit)
	# Si cambia el tamaño de la ventana cambian los píxeles reales, aunque la
	# interfaz mida lo mismo.
	get_tree().root.size_changed.connect(_refit)
	_fit()


## La vista 3D: un mundo aparte, con fondo transparente, su luz y su cámara
## (sin perspectiva: todos del mismo tamaño, y la cuenta de dónde cae cada uno
## en la pantalla es directa).
func _build_view() -> void:
	_view = SubViewport.new()
	_view.name = "Fans"
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.size = Vector2i(64, 64)
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = AMBIENT
	env.environment.ambient_light_energy = AMBIENT_ENERGY
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.45, 0.0)
	sun.light_energy = SUN
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.5
	_cam.far = 40.0
	_view.add_child(_cam)
	_cam.current = true


## Quién es cada uno: los modelos del público (parados y fotógrafos), cada
## uno con su ropa, su piel y su tamaño, como en la playa.
func _build_fans() -> void:
	var counts: Dictionary = {}
	for i in ROWS * PER_ROW:
		var row := i / PER_ROW
		var k := i % PER_ROW
		# Fotógrafos cada tantos lugares (corridos en la fila de atrás), y los
		# demás van cambiando de modelo: dos vecinos nunca son iguales.
		var photo := (k + 2 * row) % PHOTO_EVERY_FAN == 1
		var model := "photo%d" % ((k / PHOTO_EVERY_FAN + row) % BeachCrowd.PHOTO) if photo \
				else "stand%d" % ((k * 5 + row * 3) % BeachCrowd.STANDING)
		var slot: int = counts.get(model, 0)
		counts[model] = slot + 1
		_fans.append({
			"model": model,
			"slot": slot,
			"photo": photo,
			"custom": BeachCrowd.custom(_rng),
			"body": BeachCrowd.body(_rng),
			"noise": _rng.randf_range(-0.06, 0.06),
			"turn_every": _rng.randf_range(TURN_EVERY.x, TURN_EVERY.y),
			"turn_phase": _rng.randf(),
			"yaw": 0.0,
			"active": false,
			"at": 0.0,
			"pos": Vector3.ZERO,
		})
	for model: String in counts:
		var items: Array[Transform3D] = []
		var customs: Array[Color] = []
		for f in _fans:
			if f.model == model:
				items.append(_hidden())
				customs.append(f.custom)
		var mmi := BeachCrowd.multimesh("Fans_" + model, model, items, customs)
		mmi.material_override = _own_material(model)
		mmi.visibility_range_end = 0.0
		_view.add_child(mmi)
		_meshes[model] = mmi.multimesh


## El material de un modelo, propio de esta vista: el del público de la playa
## sigue a los surfistas (ver CrowdDirector); acá están siempre alentando
## (`fever`) y los giramos nosotros. Los fotógrafos no saltan: sostienen la
## cámara (y así el destello cae justo en su flash).
func _own_material(model: String) -> ShaderMaterial:
	var base := BeachCrowd.material(model)
	var mat := base.duplicate() as ShaderMaterial
	var outline := (base.next_pass as ShaderMaterial).duplicate() as ShaderMaterial
	outline.set_shader_parameter("width", OUTLINE)
	mat.next_pass = outline
	for m: ShaderMaterial in [mat, outline]:
		m.set_shader_parameter("rider_count", 0)
		m.set_shader_parameter("turn_max", 0.0)
		m.set_shader_parameter("jump", 0.0 if model.begins_with("photo") else JUMP)
		_materials.append(m)
	return mat


## Donde va el que no entra en la pantalla (afuera de la vista).
func _hidden() -> Transform3D:
	return Transform3D(Basis(), Vector3(0.0, -100.0, 0.0))


## La parte de la pantalla donde se dibuja la vista (px).
func strip() -> Rect2:
	return Rect2(0.0, size.y * (1.0 - STRIP), size.x, size.y * STRIP)


## Ancho de la pantalla en metros del público.
func _width_m() -> float:
	return size.x / maxf(size.y, 1.0) * SCREEN_M


## Acomoda la vista al tamaño de la pantalla (con sus píxeles reales, así la
## gente sale nítida) y la cámara: el borde de abajo corta a la primera fila
## por la cintura.
func _fit() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var f := 1.0
	if is_inside_tree():
		f = get_viewport().get_final_transform().get_scale().x
	if not is_finite(f) or f <= 0.0:
		f = 1.0
	var px := strip().size * clampf(f, 0.5, 3.0)
	if px.x > MAX_WIDTH:
		px *= MAX_WIDTH / px.x
	_view.size = Vector2i(maxi(int(round(px.x)), 16), maxi(int(round(px.y)), 16))
	_cam.size = STRIP * SCREEN_M
	_cam.rotation = Vector3(-CAM_PITCH, 0.0, 0.0)
	_cam.position = Vector3(_width_m() * 0.5,
		WAIST + (_cam.size * 0.5 + CAM_BACK * sin(CAM_PITCH)) / cos(CAM_PITCH), CAM_BACK)
	_dirty = true


## (Después de que la vista del juego se acomodó: ver SharpView.)
func _refit() -> void:
	_fit.call_deferred()


## Dónde va cada uno: las filas van de `clear_left` al borde derecho, la de
## atrás corrida medio lugar (se asoman entre las cabezas de los de adelante).
## Los de las esquinas aparecen primero; el medio, al final y más abajo.
func _layout() -> void:
	_dirty = false
	var width := _width_m()
	var left := clear_left / maxf(size.y, 1.0) * SCREEN_M
	var room := width - left
	var count := clampi(int(room / GAP), 0, PER_ROW)
	var start := left + (room - count * GAP) * 0.5
	for i in _fans.size():
		var f: Dictionary = _fans[i]
		var row := i / PER_ROW
		var k := i % PER_ROW
		var x := start + GAP * (k + 0.5 + 0.5 * row)
		var side := clampf(absf(x - width * 0.5) / (width * 0.5), 0.0, 1.0)
		f.active = k < count - row and not (row > 0 and side < MIDDLE)
		if not f.active:
			(_meshes[f.model] as MultiMesh).set_instance_transform(f.slot, _hidden())
			continue
		f.at = clampf(lerpf(0.7, 0.02, side) + float(f.noise) + 0.07 * row, 0.0, 0.8)
		var dip := DIP * (1.0 - smoothstep(0.1, 0.5, side))
		# A cada uno el borde lo corta por su cintura (los chicos van más arriba).
		var lift := WAIST * (1.0 - (f.body as Basis).get_scale().y)
		f.pos = Vector3(x, lift - dip, -row * ROW_BACK)
		# Mira al surfista: hacia el medio y hacia adentro de la pantalla.
		var a := minf(atan2(absf(width * 0.5 - x), LOOK_AHEAD) * FACE_OUT, PI * 0.6)
		f.yaw = (PI - a) * (1.0 if x < width * 0.5 else -1.0)


## Varias fotos juntas (un momento grande).
func burst(count: int = 6) -> void:
	for i in count:
		_take_photo(true)
	_screen_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	shown = move_toward(shown, level, delta * (1.6 if level > shown else 0.7))
	# La vista 3D se dibuja solo mientras hay alguien asomado.
	var live := SubViewport.UPDATE_ALWAYS if shown > 0.001 else SubViewport.UPDATE_DISABLED
	if _view.render_target_update_mode != live:
		_view.render_target_update_mode = live
	if shown <= 0.001 and _flashes.is_empty() and _screen_flash <= 0.0:
		if visible:
			visible = false
		return
	visible = true
	_place()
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


## Sube a cada uno lo que le toca y les pone las ganas: alentando desde que
## asoman; con todo (saltan todos) cuando es una locura.
func _place() -> void:
	if _dirty:
		_layout()
	var fever := minf(0.9 + 0.3 * minf(shown, 1.0) + 2.0 * maxf(shown - 1.0, 0.0), 2.0)
	if absf(fever - _fever) > 0.01:
		_fever = fever
		for m in _materials:
			m.set_shader_parameter("fever", fever)
	for f in _fans:
		if f.active:
			(_meshes[f.model] as MultiMesh).set_instance_transform(f.slot, _fan_xf(f))


## Cuánto asomó `f` (0 escondido .. 1 entero).
func _risen(f: Dictionary) -> float:
	return smoothstep(float(f.at), float(f.at) + 0.22, shown)


## Cuánto está dado vuelta hacia nosotros `f` (0 mira al surfista .. 1 nos
## mira): un rato cada tanto, cada uno a su tiempo. Los fotógrafos, nunca.
func turned(f: Dictionary) -> float:
	if f.photo:
		return 0.0
	var u := fposmod(_time / float(f.turn_every) + float(f.turn_phase), 1.0)
	return smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(TURN_PART, TURN_PART + 0.05, u))


## Dónde está `f` ahora: entra de abajo, frenando al llegar, mirando al
## surfista (o dado vuelta, festejando).
func _fan_xf(f: Dictionary) -> Transform3D:
	var e := 1.0 - pow(1.0 - _risen(f), 3.0)
	var yaw := lerp_angle(float(f.yaw), 0.25 * signf(float(f.yaw)), turned(f))
	return Transform3D(Basis(Vector3.UP, yaw) * (f.body as Basis),
		(f.pos as Vector3) - Vector3(0.0, (1.0 - e) * DROP, 0.0))


## Un punto de la vista 3D, en la pantalla (px de este control).
func _on_screen(world: Vector3) -> Vector2:
	var s := strip()
	return s.position + _cam.unproject_position(world) / Vector2(_view.size) * s.size


## Los que se ven (asomaron más de la mitad). `photo`: solo los fotógrafos.
func fans_up(photo: bool = false) -> Array:
	if _dirty:
		_layout()
	var out: Array = []
	for f in _fans:
		if f.active and _risen(f) > 0.6 and (f.photo or not photo):
			out.append(f)
	return out


## Los modelos del público que se usan (para los tests).
func models_used() -> Array:
	return _meshes.keys()


## Alguien dispara el flash: un fotógrafo de los que asomaron (el destello
## sale de su cámara) o, si todavía no hay, desde abajo de la pantalla.
## `big`: también destella la pantalla.
func _take_photo(big: bool) -> void:
	var at := Vector2(_rng.randf_range(0.1, 0.9) * size.x, size.y * _rng.randf_range(0.82, 0.94))
	var ready := fans_up(true)
	if not ready.is_empty() and _cam.is_inside_tree():
		var f: Dictionary = ready[_rng.randi() % ready.size()]
		at = _on_screen(_fan_xf(f) * FLASH_AT)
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
	if shown > 0.001:
		draw_texture_rect(_view.get_texture(), strip(), false)
	if _screen_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.16 * _screen_flash))
	for fl in _flashes:
		_draw_flash(fl, unit)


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
