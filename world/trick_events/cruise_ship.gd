class_name CruiseShip
extends Node3D
## Evento del modo trucos (ver TrickEvents): un crucero que cruza el mar en
## línea recta. A cada lado lleva su estela, una ola que lanza mucho más alto
## que una de su tamaño (Swell.launch_mult): agarrándola de frente y rápido se
## pasa por arriba del barco. Saltarlo (cruzarlo de lado a lado por el aire y
## caer bien) es un trucazo: TrickAttack.award_trucazo.
##
## Tocarlo (de costado, o caer sobre la cubierta) es chocar: al agua, afuera.
##
## El barco se arma por código (una sola malla con colores por vértice), mira
## hacia -Z como todo lo que avanza y aparece y se va esfumándose a lo lejos.

## Emitido cuando alguien lo saltó (puntos ya sumados).
signal jumped(rider: Rider, gained: int)
## Emitido cuando alguien lo chocó.
signal crashed(rider: Rider)

const KIND := &"ship"
## Largo y ancho del casco (m), altura de la cubierta sobre el agua, medio
## ancho y altura de la parte de arriba (los pisos con ventanas) y de las
## chimeneas.
const LENGTH := 64.0
const BEAM := 11.0
const DECK := 6.0
const HOUSE_HALF := 3.9
const HOUSE_FROM := -22.0
const HOUSE_TO := 15.0
const HOUSE_TOP := 12.0
const FUNNEL_TOP := 15.6
## Velocidad (m/s) y cuánto recorre (m).
const SPEED := 8.5
const TRAVEL := 250.0
## Aparece y se va en este tiempo (s), esfumándose.
const FADE := 1.6
## La estela: a cuántos metros del medio del barco va la cresta (a la altura
## de WAKE_AFT metros hacia la popa), cuánto se abre hacia atrás (una V vista
## de arriba, rad), su altura, su ancho y cuántas veces más alto lanza que una
## ola común de ese tamaño. Es baja a propósito: no tiene que tapar el casco.
const WAKE_OFF := 17.0
const WAKE_AFT := 8.0
const WAKE_ANGLE := 0.17
const WAKE_AMP := 3.4
const WAKE_WIDTH := 8.0
const WAKE_LAUNCH := 10.0
## Puntos por saltarlo (después, la mitad, un tercio... por cada salto más).
const POINTS := 15000
## Margen para pasar por arriba sin chocar (m).
const CLEAR := 0.3
## Al chocar queda a esta distancia del casco (m).
const CRASH_OUT := 4.0

var session: TrickAttack
var water: Water
## Hacia dónde va (vista de arriba, normalizado).
var course_dir := Vector2.RIGHT
## Lo que ya recorrió (m).
var travelled: float = 0.0
## true cuando ya terminó de pasar (TrickEvents lo saca).
var done: bool = false
## Cuántas veces lo saltó cada uno.
var jumps: Dictionary = {}

var _wakes: Array[Swell] = []
var _material: StandardMaterial3D
var _alpha: float = 0.0
## Los que están pasando por arriba: surfista -> de qué lado entró (-1 / 1).
var _over: Dictionary = {}
## Los que ya cruzaron por arriba y falta que caigan bien.
var _pending: Dictionary = {}
var _time: float = 0.0


func _ready() -> void:
	add_to_group("trick_event")
	_material = ToonMaterial.make(Color.WHITE, 0.0)
	_material.vertex_color_use_as_albedo = true
	var mesh := MeshInstance3D.new()
	mesh.name = "Model"
	mesh.mesh = build_mesh(_material)
	add_child(mesh)
	_set_alpha(0.0)


## Lo pone en `from` (xz) yendo hacia `dir` y le arma la estela.
func launch(from: Vector2, dir: Vector2) -> void:
	course_dir = dir.normalized()
	position = Vector3(from.x, 0.0, from.y)
	# El modelo mira hacia -Z.
	rotation.y = atan2(-course_dir.x, -course_dir.y)
	travelled = 0.0
	if water == null:
		return
	for side: float in [-1.0, 1.0]:
		var s := Swell.new()
		s.match_drawn = true
		s.keep = true
		s.no_tricks = true
		s.launch_mult = WAKE_LAUNCH
		# Avanza de costado, con el barco (ver _move_wakes): mira hacia afuera
		# (y un poco hacia la proa: se abre hacia atrás), así el que viene
		# hacia el barco la agarra de frente.
		s.direction = (_side_dir() * side * cos(WAKE_ANGLE) + course_dir * sin(WAKE_ANGLE)).normalized()
		s.speed = 0.0
		s.max_amplitude = WAKE_AMP
		s.width = WAKE_WIDTH
		s.half_length = LENGTH * 0.5 + 8.0
		s.edge = 10.0
		s.lifetime = 1.0e6
		s.grow_time = 2.5
		s.fade_time = 2.5
		_wakes.append(s)
		water.add_swell(s)
	_move_wakes()


## Hacia la derecha del barco (vista de arriba).
func _side_dir() -> Vector2:
	return Vector2(-course_dir.y, course_dir.x)


func _move_wakes() -> void:
	var c := Vector2(position.x, position.z)
	for s in _wakes:
		var side := signf(s.direction.dot(_side_dir()))
		# (crest_u: la cresta se dibuja corrida hacia adelante de su centro.)
		s.center = c + _side_dir() * side * WAKE_OFF - course_dir * WAKE_AFT - s.direction * s.crest_u()


func _exit_tree() -> void:
	_drop_wakes(true)


func _drop_wakes(now: bool) -> void:
	for s in _wakes:
		s.keep = false
		if now and water:
			water.swells.erase(s)
		else:
			s.retire()
	_wakes.clear()


func _physics_process(delta: float) -> void:
	_time += delta
	if done:
		return
	travelled += SPEED * delta
	position += Vector3(course_dir.x, 0.0, course_dir.y) * SPEED * delta
	# Se mece apenas (es enorme).
	position.y = 0.25 * sin(_time * 0.7)
	rotation.z = 0.012 * sin(_time * 0.55)
	_move_wakes()
	# Aparece y se va esfumándose.
	var left := (TRAVEL - travelled) / SPEED
	var want := 1.0 if left > FADE else 0.0
	_set_alpha(move_toward(_alpha, want, delta / FADE))
	if left <= FADE and not _wakes.is_empty():
		_drop_wakes(false)
	if travelled >= TRAVEL:
		done = true
		return
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r:
			_check(r)


func _set_alpha(a: float) -> void:
	_alpha = a
	_material.albedo_color.a = a
	_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if a >= 0.999 else BaseMaterial3D.TRANSPARENCY_ALPHA
	visible = a > 0.01


## Un surfista respecto del barco: (x de costado, z hacia la proa), en metros.
func local_of(p: Vector3) -> Vector2:
	var rel := Vector2(p.x - position.x, p.z - position.z)
	return Vector2(rel.dot(_side_dir()), rel.dot(course_dir))


## Medio ancho del casco a `z` metros del medio hacia la proa (0 afuera).
static func half_beam_at(z: float) -> float:
	var half := LENGTH * 0.5
	if absf(z) > half:
		return 0.0
	var full := BEAM * 0.5
	if z > half - 15.0:
		# La proa se afina hasta la punta.
		return full * sqrt(clampf((half - z) / 15.0, 0.0, 1.0))
	if z < -half + 5.0:
		return full * lerpf(0.7, 1.0, (z + half) / 5.0)
	return full


## Altura del barco sobre el agua en ese punto (0 afuera del casco).
static func height_at(l: Vector2) -> float:
	var hb := half_beam_at(l.y)
	if hb <= 0.0 or absf(l.x) > hb:
		return 0.0
	var h := DECK
	if absf(l.x) <= HOUSE_HALF and l.y >= HOUSE_FROM and l.y <= HOUSE_TO:
		h = HOUSE_TOP
		if absf(l.x) <= 1.7 and l.y >= -15.0 and l.y <= -1.0:
			h = FUNNEL_TOP
	return h


func _check(r: Rider) -> void:
	var l := local_of(r.position)
	var top := height_at(l)
	var above := r.position.y - (water.height_at(r.position.x, r.position.z) if water else 0.0)
	if top > 0.0:
		if r.is_fallen() or r.recovery_stage != Rider.RecoveryStage.STANDING:
			# En el agua, con el barco encima: lo corre al costado.
			_push_out(r, l)
			return
		if r.grounded or r.position.y < top + CLEAR + position.y:
			_crash(r, l)
			return
		# Pasando por arriba.
		if not _over.has(r):
			_over[r] = signf(l.x) if absf(l.x) > 0.01 else 1.0
		elif signf(l.x) != float(_over[r]) and absf(l.x) > 0.5:
			_pending[r] = true
		return
	_over.erase(r)
	if not _pending.has(r):
		return
	# Ya cruzó: falta caer bien.
	if r.is_fallen():
		_pending.erase(r)
	elif r.grounded and above < 1.0:
		_pending.erase(r)
		_award(r)


func _award(r: Rider) -> void:
	var n := int(jumps.get(r, 0))
	jumps[r] = n + 1
	var gained := 0
	if session:
		var text := "¡Saltaste el crucero!" if n == 0 else "¡Otra vez el crucero!"
		gained = session.award_trucazo(r, KIND, text, roundi(float(POINTS) / (n + 1)))
	jumped.emit(r, gained)


## Chocó: al agua, al costado del barco (del lado por el que venía).
func _crash(r: Rider, l: Vector2) -> void:
	_over.erase(r)
	_pending.erase(r)
	var out := _out_point(l)
	r.crash(Vector3(out.x, r.position.y, out.y))
	crashed.emit(r)


func _push_out(r: Rider, l: Vector2) -> void:
	var out := _out_point(l)
	r.position.x = out.x
	r.position.z = out.y


## El punto del agua más cerca de `l`, afuera del casco (xz del mundo).
func _out_point(l: Vector2) -> Vector2:
	var side := signf(l.x) if absf(l.x) > 0.01 else 1.0
	var x := side * (BEAM * 0.5 + CRASH_OUT)
	var c := Vector2(position.x, position.z)
	return c + _side_dir() * x + course_dir * l.y


## El punto del barco más cerca de `p` (para la flecha del HUD).
func point_near(p: Vector3) -> Vector3:
	var l := local_of(p)
	var z := clampf(l.y, -LENGTH * 0.4, LENGTH * 0.4)
	var c := Vector2(position.x, position.z) + course_dir * z
	return Vector3(c.x, DECK, c.y)


# ---------------------------------------------------------------- el modelo

const WHITE := Color("f6f3ec")
const NAVY := Color("1f3a5f")
const RED := Color("c8452f")
const WINDOW := Color("2b4d73")
const WOOD := Color("c9a46a")
const YELLOW := Color("f2c744")
const ORANGE := Color("ef7d2f")
const POOL := Color("5fd3e8")
const DARK := Color("2a2f3a")


## El barco entero en una malla: casco afinado en la proa, tres pisos con
## ventanas, el puente, dos chimeneas, botes salvavidas, una pileta en la popa
## y banderines de punta a punta. (+Y arriba, la proa hacia -Z.)
static func build_mesh(material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_hull(st)
	# La cubierta.
	_deck(st, DECK, 1.0, WOOD)
	# Tres pisos, cada uno un poco más corto, con su franja de ventanas.
	var floors := 3
	var floor_h := (HOUSE_TOP - DECK) / floors
	for k in floors:
		var from := HOUSE_FROM + k * 2.2
		var to := HOUSE_TO - k * 3.4
		var half := HOUSE_HALF - k * 0.35
		var y0 := DECK + k * floor_h
		_box(st, Vector3(0.0, y0 + floor_h * 0.5, (from + to) * 0.5), Vector3(half * 2.0, floor_h, to - from), WHITE)
		# Ventanas: una franja a cada lado y al frente.
		for side: float in [-1.0, 1.0]:
			_box(st, Vector3(side * (half + 0.02), y0 + floor_h * 0.58, (from + to) * 0.5),
				Vector3(0.06, floor_h * 0.36, to - from - 1.6), WINDOW)
		_box(st, Vector3(0.0, y0 + floor_h * 0.58, to + 0.02), Vector3(half * 2.0 - 1.0, floor_h * 0.36, 0.06), WINDOW)
		# Un alero entre piso y piso.
		_box(st, Vector3(0.0, y0 + floor_h, (from + to) * 0.5), Vector3(half * 2.0 + 0.7, 0.14, to - from + 0.7), WHITE)
	# El puente, adelante y arriba, con su ventanal.
	_box(st, Vector3(0.0, HOUSE_TOP + 0.75, HOUSE_TO - 9.5), Vector3(7.6, 1.5, 4.0), WHITE)
	_box(st, Vector3(0.0, HOUSE_TOP + 0.9, HOUSE_TO - 7.47), Vector3(7.0, 0.7, 0.06), WINDOW)
	# Chimeneas amarillas con la punta oscura, echadas hacia atrás.
	for z: float in [-5.0, -11.5]:
		var lean := Basis(Vector3.RIGHT, -0.16)
		_box(st, Vector3(0.0, HOUSE_TOP + 1.4, z), Vector3(2.6, 2.8, 3.4), YELLOW, lean)
		_box(st, Vector3(0.0, HOUSE_TOP + 2.95, z - 0.47), Vector3(2.7, 0.5, 3.5), DARK, lean)
		_box(st, Vector3(0.0, HOUSE_TOP + 1.9, z - 0.15), Vector3(2.66, 0.45, 3.46), RED, lean)
	# Botes salvavidas colgando a los costados.
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var z := HOUSE_FROM + 5.0 + k * 6.0
			_box(st, Vector3(side * (HOUSE_HALF + 0.75), DECK + 1.25, z), Vector3(1.1, 0.8, 3.6), ORANGE)
			_box(st, Vector3(side * (HOUSE_HALF + 0.75), DECK + 1.72, z), Vector3(1.0, 0.16, 3.2), WHITE)
	# La pileta, en la popa.
	_box(st, Vector3(0.0, DECK + 0.12, HOUSE_FROM - 5.0), Vector3(5.0, 0.24, 5.0), WHITE)
	_box(st, Vector3(0.0, DECK + 0.26, HOUSE_FROM - 5.0), Vector3(4.2, 0.06, 4.2), POOL)
	# El mástil con el radar.
	_box(st, Vector3(0.0, HOUSE_TOP + 3.3, HOUSE_TO - 10.5), Vector3(0.22, 3.8, 0.22), WHITE)
	_box(st, Vector3(0.0, HOUSE_TOP + 4.6, HOUSE_TO - 10.5), Vector3(2.4, 0.16, 0.5), DARK)
	# Banderines de la proa al mástil y del mástil a la popa.
	var mast := Vector3(0.0, HOUSE_TOP + 5.1, HOUSE_TO - 10.5)
	_pennants(st, Vector3(0.0, DECK + 1.2, LENGTH * 0.5 - 1.5), mast, 12)
	_pennants(st, mast, Vector3(0.0, DECK + 1.6, -LENGTH * 0.5 + 1.0), 16)
	st.generate_normals()
	st.set_material(material)
	return st.commit()


## Un vértice (el modelo mira hacia -Z: la z del barco se da vuelta acá).
static func _v(st: SurfaceTool, p: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(Vector3(p.x, p.y, -p.z))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	# (Dar vuelta la z invierte las caras: se arman al revés.)
	for p in [a, c, b, a, d, c]:
		_v(st, p, color)


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var c: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				c.append(center + basis * Vector3(sx * h.x, sy * h.y, sz * h.z))
	# c[i]: i = x*4 + y*2 + z.
	_quad(st, c[0], c[1], c[3], c[2], color)
	_quad(st, c[4], c[6], c[7], c[5], color)
	_quad(st, c[0], c[4], c[5], c[1], color)
	_quad(st, c[2], c[3], c[7], c[6], color)
	_quad(st, c[0], c[2], c[6], c[4], color)
	_quad(st, c[1], c[5], c[7], c[3], color)


## El casco: tramos a lo largo con el ancho de half_beam_at; abajo azul con la
## línea de flotación roja, arriba blanco con una fila de ojos de buey.
static func _hull(st: SurfaceTool) -> void:
	var half := LENGTH * 0.5
	var steps := 26
	# (altura, cuánto del ancho, color hacia arriba)
	var bands := [[-2.0, 0.8, NAVY], [0.3, 0.9, RED], [0.8, 0.92, NAVY], [2.7, 0.96, WHITE], [DECK, 1.0, WHITE]]
	for i in steps:
		var z0 := lerpf(-half, half, float(i) / steps)
		var z1 := lerpf(-half, half, float(i + 1) / steps)
		for side: float in [-1.0, 1.0]:
			for k in bands.size() - 1:
				var y0: float = bands[k][0]
				var y1: float = bands[k + 1][0]
				var w0: float = bands[k][1]
				var w1: float = bands[k + 1][1]
				var a := Vector3(side * half_beam_at(z0) * w0, y0, z0)
				var b := Vector3(side * half_beam_at(z1) * w0, y0, z1)
				var c := Vector3(side * half_beam_at(z1) * w1, y1, z1)
				var d := Vector3(side * half_beam_at(z0) * w1, y1, z0)
				if side > 0.0:
					_quad(st, a, d, c, b, bands[k][2])
				else:
					_quad(st, a, b, c, d, bands[k][2])
			# Ojos de buey.
			if i % 2 == 0 and i > 1 and i < steps - 5:
				var zm := (z0 + z1) * 0.5
				var x := side * (half_beam_at(zm) * 0.985 + 0.03)
				_box(st, Vector3(x, DECK - 1.3, zm), Vector3(0.06, 0.55, 0.9), WINDOW)
				_box(st, Vector3(x * 0.985, DECK - 2.5, zm), Vector3(0.06, 0.55, 0.9), WINDOW)
	# La popa (plana).
	var hb := half_beam_at(-half)
	_quad(st, Vector3(-hb * 0.8, -2.0, -half), Vector3(-hb, DECK, -half), Vector3(hb, DECK, -half),
		Vector3(hb * 0.8, -2.0, -half), WHITE)


## Una tapa con la forma del casco a la altura `y` (`k`: parte del ancho).
static func _deck(st: SurfaceTool, y: float, k: float, color: Color) -> void:
	var half := LENGTH * 0.5
	var steps := 26
	for i in steps:
		var z0 := lerpf(-half, half, float(i) / steps)
		var z1 := lerpf(-half, half, float(i + 1) / steps)
		var w0 := half_beam_at(z0) * k
		var w1 := half_beam_at(z1) * k
		_quad(st, Vector3(-w0, y, z0), Vector3(-w1, y, z1), Vector3(w1, y, z1), Vector3(w0, y, z0), color)


## Una soga con banderines de colores de `a` a `b` (cuelga un poco en el medio).
static func _pennants(st: SurfaceTool, a: Vector3, b: Vector3, count: int) -> void:
	var colors := [Color("ffd24a"), Color("3fb4d8"), Color("e8553f"), Color("6fcf6a"), Color("f4efe4")]
	for k in count:
		var t0 := (k + 0.2) / count
		var t1 := (k + 0.8) / count
		var p0 := a.lerp(b, t0) - Vector3.UP * sin(PI * t0) * 1.2
		var p1 := a.lerp(b, t1) - Vector3.UP * sin(PI * t1) * 1.2
		var tip := (p0 + p1) * 0.5 - Vector3.UP * 0.9
		for face in [[p0, p1, tip], [p0, tip, p1]]:
			for p: Vector3 in face:
				_v(st, p, colors[k % colors.size()])
