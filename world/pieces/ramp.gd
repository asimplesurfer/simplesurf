class_name RampPiece
extends MapPiece
## Una rampa que flota sobre la pista: se entra por la parte baja, se sube y
## en la punta se sale volando (un salto como cualquier otro: se pueden hacer
## trucos). Usarla da lo mismo que un aro de nitro: nitro y motivación, una
## vez por pasada. Atrás (debajo de la punta) y a los costados de la parte
## alta es un bloque: chocarlo tira de la tabla.
##
## Flota: sube, baja y se ladea con el agua. La entrada va siempre al ras
## del agua (se sube sin escalón) y la mitad de arriba, de donde se sale
## volando, nunca queda tapada (ni con tormenta ni cuando pasa una ola
## grande, que solo moja la parte baja, como a un témpano). Alrededor las
## olas grandes llegan más chicas (CALM_KEEP). El surfista va por la misma
## superficie que se dibuja (ver `deck_height`).
##
## Cómo se ve depende del ambiente del mapa (RampLook): hoy, una cuña de
## hielo. Lo que hace es igual en todos; para sumar otro aspecto no se toca
## nada de acá.
##
## Mira sola hacia donde va la carrera en ese lugar (como los aros de nitro).

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Rampa", "place": "point", "what": "una rampa",
	"hint": "Clic sobre la pista para poner una rampa. Arrastrala para moverla; mira sola hacia donde va la carrera. Subiendo por la parte baja se sale volando y se gana nitro; por atrás y por los costados altos se choca.",
	"fields": {
		"size": {"label": "Tamaño", "kind": "level", "options": [[0, "Chica"], [1, "Normal"], [2, "Grande"]]},
		"reverse": "Mira para el otro lado",
	},
}

## Por tamaño (chica, normal, grande): el largo, el medio ancho de la pista de
## arriba en la punta, el alto de la punta sobre el agua (m) y con qué
## velocidad hacia arriba sale el que llega a la punta a su velocidad máxima
## (m/s; más despacio sale menos, con turbo un poco más). Los modelos
## (tools/models/ramp.py) tienen estas mismas medidas: un test los compara.
const SIZES: Array[Dictionary] = [
	{"length": 9.0, "half_width": 2.6, "height": 1.5, "launch": 8.5},
	{"length": 12.0, "half_width": 3.2, "height": 2.3, "launch": 10.5},
	{"length": 16.0, "half_width": 4.0, "height": 3.4, "launch": 13.0},
]
## La entrada es más ancha que la punta (así es fácil embocarla).
const ENTRY_FLARE := 1.3
## La entrada queda apenas hundida: el agua la tapa y se sube sin escalón.
const SINK := 0.25
## El escalón más alto que se sube de costado (m): más alto es pared.
const STEP := 0.5
## Lo que ocupa el bloque por fuera de la pista de arriba (m): a los costados
## (los montones de nieve y los picos) y atrás (la pared de la punta).
const SHOULDER := 1.25
const BACK := 1.0
## Más allá de la punta y de los bordes la pista sigue este tramo (m) para el
## que viene encima: así nunca se cae de golpe entre un paso y el siguiente
## (en el paso siguiente ya salió volando).
const APRON := 1.0
## Desde qué parte de la subida (0 a 1) se cobra el nitro y la motivación.
const REWARD_AT := 0.2
## Segundos antes de que el mismo surfista pueda volver a cobrarla.
const COOLDOWN := 2.0
## Con menos velocidad que esta (m/s) no se cobra (hay que venir andando).
const MIN_SPEED := 3.0
## Lo más que se ladea con las olas (pendiente: 0,12 son unos 7°).
const MAX_TILT := 0.12
## Lo más que la empina una ola que le pasa por abajo (pendiente: unos 19°).
const MAX_PITCH := 0.35
## Desde qué parte de la subida el agua no la tapa nunca (0 = entrada, 1 =
## punta): la mitad de arriba, de donde se sale volando. La de abajo va al ras
## del agua, y una ola grande que pasa la moja (el surfista va por arriba del
## agua igual).
const DRY_FROM := 0.5
## Ahí la pista queda al menos así de arriba del agua (m).
const DRY := 0.05
## Las olas grandes le llegan más chicas: alrededor quedan en esta parte de su
## tamaño. Enteras (3 o 4 m de alto y más angostas que la rampa) la pararían
## de punta y le dejarían la entrada en el aire; así se ve que sube y se
## ladea con cada ola, y se puede usar siempre.
const CALM_KEEP := 0.45
## Hasta cuántos metros alrededor del bloque llega eso, y en cuántos más las
## olas vuelven a su tamaño.
const CALM_REACH := 2.0
const CALM_FADE := 8.0
## Filas de puntos donde mira el agua para flotar (de la entrada a la punta).
const FLOAT_ROWS := 5
## Hasta cuánto por encima de la punta (m) cuenta como salir por la rampa (el
## que apretó saltar justo al final sale volando igual).
const LIP_REACH := 1.2
## Al chocarla queda al costado, a esta distancia del bloque (m).
const CRASH_GAP := 1.5
## Sin rocas del reparto del mapa antes de la entrada y después de la punta
## (m): para apuntarle tranquilo y caer en agua limpia.
const CLEAR_BEFORE := 14.0
const CLEAR_AFTER := 30.0

var x: float = 0.0
var z: float = 0.0
## Tamaño: 0 = chica, 1 = normal, 2 = grande.
var size: int = 1
## Mira para el otro lado (para la vuelta, en una pista de ida y vuelta).
var reverse: bool = false

var _node: Node3D
var _water: Water
## Hacia dónde se sale volando y su derecha (en el plano, normalizados).
var _dir := Vector2(0.0, -1.0)
var _right := Vector2(1.0, 0.0)
var _heading: float = 0.0
## Cómo flota ahora: la altura del agua en el centro y cuánto se ladea hacia
## adelante y hacia la derecha (pendientes).
var _y: float = 0.0
var _tilt_fwd: float = 0.0
var _tilt_side: float = 0.0
var _time: float = 0.0
## id del surfista -> hasta cuándo no vuelve a cobrarla.
var _cooldowns: Dictionary = {}
## Cuántas veces dio nitro y cuántas lanzó (para los tests).
var _rewards: int = 0
var _launches: int = 0


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if size < 0 or size >= SIZES.size():
		errors.append("una rampa puede ser chica (0), normal (1) o grande (2) (dice %s)" % size)
		size = clampi(size, 0, SIZES.size() - 1)


## Se anota para que los demás la tengan en cuenta (los bots la buscan o la
## esquivan; las rocas no caen encima) y mira hacia donde va la carrera ahí.
func prepare(course: Course) -> void:
	course.register("ramp", self)
	var loc := course.track.locate_route(Vector3(x, 0.0, z))
	_heading = course.track.heading_on(int(loc.z), loc.x) + (PI if reverse else 0.0)
	_dir = Vector2(-sin(_heading), -cos(_heading))
	_right = Vector2(cos(_heading), -sin(_heading))
	# Alrededor, las olas grandes más chicas (ver CALM_KEEP): un óvalo que
	# cubre el bloque.
	var oval := PackedVector2Array()
	for k in 16:
		var a := TAU * k / 16.0
		oval.append(Vector2(x, z) + _right * cos(a) * (solid_half_width() + CALM_REACH) * 1.2
			+ _dir * sin(a) * (solid_half_depth() + CALM_REACH) * 1.2)
	course.register("calm", SmallerWaves.new(oval))


## Lo que la rampa le pide al agua (ver MapPiece.prepare, "calm").
class SmallerWaves:
	var fade: float = CALM_FADE
	var keep: float = CALM_KEEP
	var _points: PackedVector2Array

	func _init(points: PackedVector2Array) -> void:
		_points = points

	func outline() -> PackedVector2Array:
		return _points


## Tiene que estar entera sobre la pista: afuera nadie pasa.
func check(track: TrackSpace, half_width: float) -> String:
	var lateral := absf(track.lateral_of(Vector3(x, 0.0, z)))
	if lateral > half_width:
		return "una rampa quedó fuera de la pista cerca de (%d, %d)" % [roundi(x), roundi(z)]
	if lateral + entry_half_width() > half_width:
		return "una rampa se sale de la pista cerca de (%d, %d): correla hacia el medio" % [roundi(x), roundi(z)]
	return ""


func build(course: Course) -> void:
	_water = GameSession.find_in_scene(course, "water") as Water
	_node = RampLook.make(course.map.water if course.map else WaterPalette.ICE, size)
	_node.name = "Ramp"
	course.add_child(_node, true)
	_float()


## Flota en cada paso (antes de que Course la aplique a los surfistas).
func update(_course: Course, delta: float) -> void:
	_time += delta
	_float()


# ------------------------------------------------------------------ medidas

func length() -> float:
	return SIZES[size].length


func lip_half_width() -> float:
	return SIZES[size].half_width


func entry_half_width() -> float:
	return lip_half_width() * ENTRY_FLARE


func lip_height() -> float:
	return SIZES[size].height


## El centro (al nivel del agua de ahora).
func center() -> Vector3:
	return Vector3(x, _y, z)


## Hacia dónde se sale volando (en el plano).
func direction() -> Vector2:
	return _dir


## true si yendo en la dirección `dir` (en el plano) se la agarra de frente,
## por la entrada (y no por atrás).
func faces(dir: Vector2) -> bool:
	return dir.dot(_dir) > 0.5


## Hasta dónde llega lo que se choca (m desde el centro): a los costados y a
## lo largo de la carrera. Como en los arcos (NitroRing).
func solid_half_width() -> float:
	return entry_half_width() + SHOULDER


func solid_half_depth() -> float:
	return length() * 0.5 + BACK


## true si `p` queda donde no tiene que haber una roca: a menos de `gap` m
## del bloque, en la entrada (lo que se recorre apuntándole) o donde se cae
## después de salir volando.
func keeps_clear(p: Vector3, gap: float) -> bool:
	var local := to_local(p)
	if absf(local.x) > entry_half_width() + SHOULDER + gap * 0.5:
		return false
	return local.y > -length() * 0.5 - CLEAR_BEFORE and local.y < length() * 0.5 + CLEAR_AFTER


## Medio ancho de la pista de arriba en ese punto de la subida (0 = entrada,
## 1 = punta).
func half_width_at(t: float) -> float:
	return lip_half_width() * lerpf(ENTRY_FLARE, 1.0, clampf(t, 0.0, 1.0))


## Altura de la pista de arriba sobre el agua quieta, a lo largo de la subida
## (t: 0 = entrada, 1 = punta): arranca suave y se empina hacia la punta. La
## misma cuenta que el modelo (tools/models/ramp.py).
static func deck_local(level: int, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return float(SIZES[level].height) * t * (0.5 + 0.5 * t) - SINK * (1.0 - t) * (1.0 - t)


## Un punto del mundo en las medidas de la rampa: (al costado, a lo largo), en
## metros desde el centro. A lo largo: negativo hacia la entrada.
func to_local(p: Vector3) -> Vector2:
	var d := Vector2(p.x - x, p.z - z)
	return Vector2(d.dot(_right), d.dot(_dir))


## Un punto de la pista de arriba en el mundo. `t`: 0 = entrada, 1 = punta;
## `side`: metros hacia la derecha.
func deck_point(t: float, side: float = 0.0) -> Vector3:
	var along := (t - 0.5) * length()
	var p := Vector2(x, z) + _dir * along + _right * side
	return Vector3(p.x, _surface(Vector2(side, along)), p.y)


## Altura (en el mundo) de la pista de arriba en un punto, como está flotando
## ahora. Fuera de la subida sigue pareja (para el bloque y para APRON).
func _surface(local: Vector2) -> float:
	return _y + _tilt_fwd * local.y + _tilt_side * local.x + deck_local(size, local.y / length() + 0.5)


## true si el punto (en las medidas de la rampa) está sobre la pista de
## arriba, con `margin` m de más hacia la punta y los costados.
func _on_deck(local: Vector2, margin: float = 0.0) -> bool:
	var t := local.y / length() + 0.5
	return t >= 0.0 and local.y <= length() * 0.5 + margin and absf(local.x) <= half_width_at(t) + margin


## true si el punto está adentro de lo que ocupa el bloque visto desde arriba
## (la pista más los costados y la pared de atrás).
func _in_block(local: Vector2) -> bool:
	return _on_deck(local, 0.0) or (
		local.y >= -length() * 0.5 and local.y <= length() * 0.5 + BACK
		and absf(local.x) <= half_width_at(local.y / length() + 0.5) + SHOULDER
	)


## Para el surfista que la tiene debajo (Rider.deck): la altura de la pista en
## ese punto, o -INF si ahí ya no hay rampa.
func deck_height(p: Vector3) -> float:
	var local := to_local(p)
	return _surface(local) if _on_deck(local, APRON) else -INF


## Para el surfista que la tiene debajo: hacia dónde mira la superficie donde
## está parado (`fallback` si ahí lo que pisa es agua: la entrada, hundida).
func deck_normal(p: Vector3, fallback: Vector3) -> Vector3:
	var local := to_local(p)
	if not _on_deck(local, APRON) or p.y > _surface(local) + 0.05:
		return fallback
	var t := clampf(local.y / length() + 0.5, 0.0, 1.0)
	# Cuánto sube por metro hacia adelante: la subida más lo que se ladea.
	var climb := (lip_height() * (0.5 + t) + 2.0 * SINK * (1.0 - t)) / length() + _tilt_fwd
	var grad := _dir * climb + _right * _tilt_side
	return Vector3(-grad.x, 1.0, -grad.y).normalized()


# ------------------------------------------------------------------- flotar

## Se acomoda al agua de ahora. La entrada va siempre al ras del agua que
## tiene ahí (así se puede subir venga la ola que venga); de ahí para adelante
## se ladea como el agua, y se empina lo que haga falta para que ninguna ola
## tape la pista (una ola grande que le pasa por abajo la levanta de punta).
func _float() -> void:
	if _water == null:
		_place()
		return
	var half_len := length() * 0.5
	# Filas de la entrada a la punta; en cada una, el medio y los bordes.
	var spots: Array[Vector2] = []
	for i in FLOAT_ROWS:
		var t := i / float(FLOAT_ROWS - 1)
		var edge := half_width_at(t)
		for side: float in [0.0, -edge, edge]:
			spots.append(Vector2(side, (t - 0.5) * 2.0 * half_len))
	var heights := PackedFloat32Array()
	var mean := 0.0
	for s in spots:
		var p := Vector2(x, z) + _right * s.x + _dir * s.y
		var h := _water.height_at(p.x, p.y)
		heights.append(h)
		mean += h / spots.size()
	# Cuánto sube el agua por metro hacia adelante y hacia la derecha.
	var fwd := 0.0
	var fwd_span := 0.0
	var across := 0.0
	var across_span := 0.0
	for i in spots.size():
		fwd += spots[i].y * (heights[i] - mean)
		fwd_span += spots[i].y * spots[i].y
		across += spots[i].x * (heights[i] - mean)
		across_span += spots[i].x * spots[i].x
	_tilt_side = clampf(across / across_span, -MAX_TILT, MAX_TILT)
	var entry := (heights[0] + heights[1] + heights[2]) / 3.0
	# Más empinada (girando sobre la entrada) hasta que el agua no la tape;
	# y si ni así alcanza, toda más arriba.
	var pitch := clampf(fwd / fwd_span, -MAX_TILT, MAX_TILT)
	var needs := PackedFloat32Array()
	var runs := PackedFloat32Array()
	for i in spots.size():
		var t := spots[i].y / length() + 0.5
		if t < DRY_FROM - 0.001:
			continue
		needs.append(heights[i] + DRY - entry - _tilt_side * spots[i].x - deck_local(size, t))
		runs.append(spots[i].y + half_len)
		pitch = maxf(pitch, needs[-1] / runs[-1])
	pitch = minf(pitch, MAX_PITCH)
	var lift := 0.0
	for i in needs.size():
		lift = maxf(lift, needs[i] - pitch * runs[i])
	_tilt_fwd = pitch
	_y = entry + pitch * half_len + lift
	_place()


## Pone el modelo como está flotando. Se ladea "torcida" (sin girar): así cada
## punto de la pista queda justo a la altura que da `_surface`.
func _place() -> void:
	if _node == null:
		return
	var basis := Basis(
		Vector3(_right.x, _tilt_side, _right.y), Vector3.UP, Vector3(-_dir.x, -_tilt_fwd, -_dir.y)
	)
	_node.transform = Transform3D(basis, Vector3(x, _y, z))


# --------------------------------------------------------------- surfistas

func affect_rider(course: Course, rider: Rider) -> bool:
	if not course.hazards_enabled:
		if rider.deck == self:
			rider.deck = null
		return false
	var local := to_local(rider.position)
	if rider.deck == self:
		if _on_deck(local):
			_ride(rider, local)
		else:
			rider.deck = null
			_leave(rider, local)
		return false
	if not _in_block(local):
		return false
	# A la altura de la pista (o por encima, o apenas un escalón más abajo):
	# se sube, o le pasa por arriba.
	if rider.position.y >= _surface(local) - STEP:
		if _on_deck(local):
			rider.deck = self
		return false
	# Más abajo es el bloque. El que está en el agua (caído o remando) no lo
	# atraviesa: queda contra el borde. El que venía andando se cae.
	var out := _beside(course, local, 0.3 if _down(rider) else CRASH_GAP)
	if _down(rider):
		rider.position.x = out.x
		rider.position.z = out.y
		return false
	course.crash(rider, Vector3(out.x, rider.position.y, out.y))
	return true


## Va por la pista de arriba: subiendo, se cobra (una vez por pasada).
func _ride(rider: Rider, local: Vector2) -> void:
	if not rider.grounded or rider.is_fallen() or rider.speed < MIN_SPEED:
		return
	if local.y / length() + 0.5 < REWARD_AT or not _going_up(rider):
		return
	var id := rider.get_instance_id()
	if _cooldowns.get(id, -100.0) > _time:
		return
	_cooldowns[id] = _time + COOLDOWN
	_rewards += 1
	rider.add_nitro(rider.stats.ring_nitro)
	rider.trigger_motivation()
	rider.ring_collected.emit()


## Dejó la pista de arriba. Por la punta, yendo hacia adelante: sale volando
## (más alto cuanto más rápido venía). Por un costado: cae al agua.
func _leave(rider: Rider, local: Vector2) -> void:
	if rider.is_fallen():
		return
	var lip := _surface(Vector2(local.x, length() * 0.5))
	if local.y > length() * 0.5 and _going_up(rider) and rider.position.y < lip + LIP_REACH:
		var k := rider.speed / maxf(rider.stats.max_speed, 0.1)
		var power := clampf(k, 0.3, 1.0) + 0.3 * clampf(k - 1.0, 0.0, 0.7)
		var up: float = float(SIZES[size].launch) * power * rider.jump_mult()
		_launches += 1
		rider.launch(maxf(up, rider.vertical_speed))
	elif rider.grounded and _water and rider.position.y - _water.height_at(rider.position.x, rider.position.z) > STEP:
		rider.launch(clampf(rider.vertical_speed, 0.0, 3.0))


func _going_up(rider: Rider) -> bool:
	var f := rider.forward()
	return Vector2(f.x, f.z).dot(_dir) > 0.3


## Caído o acostado en la tabla (como Course._down_in_water).
static func _down(rider: Rider) -> bool:
	return rider.is_fallen() or rider.state_machine.current_name == &"paddling"


## Al costado del bloque, a `gap` m, a la misma altura de la subida: del lado
## donde estaba, salvo que de ese lado se acabe la pista. Yendo para adelante
## desde ahí se pasa la rampa por el costado (no se la vuelve a chocar).
func _beside(course: Course, local: Vector2, gap: float) -> Vector2:
	var side := 1.0 if local.x >= 0.0 else -1.0
	var reach := half_width_at(local.y / length() + 0.5) + SHOULDER + gap
	var out := Vector2(x, z) + _dir * local.y + _right * side * reach
	if absf(course.track.lateral_of(Vector3(out.x, 0.0, out.y))) > course.half_width - Course.EDGE_MARGIN:
		out = Vector2(x, z) + _dir * local.y - _right * side * reach
	return out


## Para el editor de mapas: además de lo de siempre, las medidas de cada
## tamaño (largo, medio ancho de la punta y de la entrada, y lo que ocupa el
## bloque), así la dibuja a escala.
func editor_entry() -> Dictionary:
	var entry := super()
	var sizes := []
	for sz in SIZES:
		sizes.append({"length": sz.length, "half_width": sz.half_width, "entry_half_width": float(sz.half_width) * ENTRY_FLARE})
	entry["sizes"] = sizes
	entry["shoulder"] = SHOULDER
	entry["back"] = BACK
	return entry
