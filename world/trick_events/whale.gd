class_name Whale
extends Node3D
## Evento del modo trucos (ver TrickEvents): una ballena gigante que sale a
## la superficie y nada derecho, con el lomo afuera del agua.
##
## - Subirse al lomo (cayendo de un salto o llegando parado) es un truco
##   exótico (ExoticTrick.Kind.WHALE, estado `whale` del surfista): un
##   minijuego de equilibrio mientras la ballena acelera y se sacude. Si
##   aguanta hasta el final, la ballena lo lanza por los aires con su chorro
##   (altísimo, listo para trucos: el combo sigue).
## - Cuando se va, se zambulle levantando la cola y da un coletazo que levanta
##   una ola gigante (para saltar, para el tubo o para el borde).
##
## Se arma por código: el cuerpo en una malla (lomo oscuro, panza clara), y la
## cola y las aletas aparte, para moverlas. Mira hacia -Z.

## Emitido cuando alguien se sube al lomo.
signal mounted(rider: Rider)
## Emitido cuando lanza a alguien con el chorro.
signal spouted(rider: Rider)
## Emitido cuando da el coletazo (con la ola que levantó, o null si no hubo lugar).
signal slapped(wave: Swell)

const KIND := &"whale"
enum Stage { RISING, SWIMMING, DIVING, GONE }

## Largo (m) y cuánto asoma el lomo sobre el agua.
const LENGTH := 22.0
const BACK := 2.4
## Cuánto levanta la cabeza al nadar (rad).
const HEAD_UP := 0.05
## Velocidad nadando, y con alguien encima (m/s).
const SPEED := 7.0
const RIDE_SPEED := 11.0
## Cuánto tarda en salir, cuánto nada si nadie se sube y cuánto tarda en
## zambullirse (s). Después de llevar a alguien se va enseguida (AFTER_RIDE).
const RISE_TIME := 2.2
const SWIM_TIME := 20.0
const DIVE_TIME := 3.8
const AFTER_RIDE := 1.0
## El lomo, donde se puede parar alguien: medio ancho y de dónde a dónde (m,
## desde el medio hacia la cabeza).
const BACK_HALF := 2.5
const BACK_FROM := -5.0
const BACK_TO := 7.0
## Dónde va parado el que la surfea (m hacia la cabeza) y a qué altura se
## puede subir (m sobre el lomo).
const RIDE_AT := 2.5
const MOUNT_ABOVE := 1.3
## Lo que dura el paseo (s) y con qué velocidad lo tira el chorro (m/s: unos
## 26 m de altura).
const RIDE_TIME := 7.0
const SPOUT_UP := 32.0
## Altura de la columna de agua del chorro: cuando lanza a alguien y cuando
## solo respira (m).
const SPOUT_COLUMN := 15.0
const BREATH_COLUMN := 5.0
## La ola del coletazo: altura, largo y cuánto más alto lanza.
const WAVE_AMP := 12.5
const WAVE_HALF := 46.0
const WAVE_LAUNCH := 1.4
## La zambullida: hasta cuándo se clava de cabeza (0..1 del tiempo), cuánto
## se inclina (rad) y cuánto baja el lomo (m): la cola queda parada afuera
## del agua. Y en qué momento pega el coletazo (0..1).
const DIVE_TIP := 0.42
const DIVE_PITCH := 1.1
const DIVE_DOWN := 5.2
const SLAP_AT := 0.64

var session: TrickAttack
var water: Water
var stage: Stage = Stage.RISING
var course_dir := Vector2.RIGHT
## true cuando ya se fue (TrickEvents la saca).
var done: bool = false
## El que va arriba (o null).
var rider_on: Rider = null
## Los que ya se subieron (una vez cada uno).
var used: Dictionary = {}
## La ola que levantó el coletazo.
var wave: Swell = null

var _stage_time: float = 0.0
var _time: float = 0.0
var _swim_left: float = SWIM_TIME
var _slapped: bool = false
var _body: Node3D
var _tail: Node3D
var _fins: Array[Node3D] = []
var _spout: CPUParticles3D
var _splash: CPUParticles3D
var _column: MeshInstance3D
var _spout_time: float = 0.0
## Altura de la columna de agua del chorro ahora, y hasta dónde sube (m).
var _spout_h: float = 0.0
var _spout_top: float = 0.0
var _breath: float = 3.0


func _ready() -> void:
	add_to_group("trick_event")
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	var mat := ToonMaterial.make(Color.WHITE, 0.0)
	mat.vertex_color_use_as_albedo = true
	var mesh := MeshInstance3D.new()
	mesh.name = "Model"
	mesh.mesh = build_body(mat)
	_body.add_child(mesh)
	_tail = Node3D.new()
	_tail.name = "Tail"
	_tail.position = Vector3(0.0, _center_y(1.0), _z(1.0))
	var flukes := MeshInstance3D.new()
	flukes.mesh = build_flukes(mat)
	_tail.add_child(flukes)
	_body.add_child(_tail)
	for side: float in [-1.0, 1.0]:
		var fin := Node3D.new()
		fin.name = "Fin%d" % int(side)
		fin.position = _skin(FIN_AT, side * (_belly_angle(FIN_AT) + 0.2), -0.2)
		var fm := MeshInstance3D.new()
		fm.mesh = build_fin(mat, side)
		fin.add_child(fm)
		_body.add_child(fin)
		_fins.append(fin)
	# El chorro: una nube de gotas que sube.
	_spout = WaterFx.soft_particles(150, 1.7, 2.6)
	_spout.name = "Spout"
	_spout.position = _skin(BLOW_AT, 0.0, 0.1)
	_spout.direction = Vector3.UP
	_spout.spread = 8.0
	_spout.initial_velocity_min = 16.0
	_spout.initial_velocity_max = 30.0
	_spout.gravity = Vector3(0.0, -18.0, 0.0)
	_body.add_child(_spout)
	# Y la columna de agua, que sube y baja con el chorro.
	var col := CylinderMesh.new()
	col.top_radius = 1.1
	col.bottom_radius = 0.75
	col.height = 1.0
	col.radial_segments = 10
	col.cap_bottom = false
	var col_mat := StandardMaterial3D.new()
	col_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	col_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	col_mat.albedo_color = Color(0.9, 0.98, 1.0, 0.8)
	col.material = col_mat
	_column = MeshInstance3D.new()
	_column.name = "Column"
	_column.mesh = col
	_column.visible = false
	_body.add_child(_column)
	# La espuma del coletazo.
	_splash = WaterFx.soft_particles(170, 1.8, 3.6)
	_splash.name = "Splash"
	_splash.direction = Vector3.UP
	_splash.spread = 60.0
	_splash.initial_velocity_min = 9.0
	_splash.initial_velocity_max = 26.0
	_splash.gravity = Vector3(0.0, -18.0, 0.0)
	_splash.one_shot = true
	_splash.explosiveness = 0.9
	add_child(_splash)
	_pose(0.0)


## La pone en `from` (xz) nadando hacia `dir`.
func launch(from: Vector2, dir: Vector2) -> void:
	course_dir = dir.normalized()
	position = Vector3(from.x, 0.0, from.y)
	rotation.y = atan2(-course_dir.x, -course_dir.y)
	stage = Stage.RISING
	_stage_time = 0.0
	_swim_left = SWIM_TIME
	_pose(0.0)


func _physics_process(delta: float) -> void:
	_time += delta
	_stage_time += delta
	var speed := RIDE_SPEED if rider_on else SPEED
	match stage:
		Stage.RISING:
			speed *= clampf(_stage_time / RISE_TIME, 0.2, 1.0)
			if _stage_time >= RISE_TIME:
				_set_stage(Stage.SWIMMING)
		Stage.SWIMMING:
			if rider_on == null:
				_swim_left -= delta
				_check_riders()
				if _swim_left <= 0.0:
					_set_stage(Stage.DIVING)
			# Respira cada tanto.
			_breath -= delta
			if _breath <= 0.0:
				_breath = randf_range(4.0, 6.5)
				_blow(0.8, BREATH_COLUMN)
		Stage.DIVING:
			# Se clava casi en el lugar.
			speed *= 1.0 - 0.85 * smoothstep(0.0, DIVE_TIP, _stage_time / DIVE_TIME)
			if not _slapped and _stage_time >= DIVE_TIME * SLAP_AT:
				_slapped = true
				_slap()
			if _stage_time >= DIVE_TIME:
				_set_stage(Stage.GONE)
				done = true
		Stage.GONE:
			return
	position.x += course_dir.x * speed * delta
	position.z += course_dir.y * speed * delta
	_spout_time = maxf(_spout_time - delta, 0.0)
	if _spout_time <= 0.0 and _spout.emitting:
		WaterFx.emit(_spout, false)
	_spout_h = move_toward(_spout_h, _spout_top if _spout_time > 0.0 else 0.0, delta * (60.0 if _spout_time > 0.0 else 22.0))
	_column.visible = _spout_h > 0.1
	if _column.visible:
		_column.scale = Vector3(1.0, _spout_h, 1.0)
		_column.position = _spout.position + Vector3.UP * (_spout_h * 0.5 - 0.2)
	_pose(delta)
	_push_swimmers()


func _set_stage(s: Stage) -> void:
	stage = s
	_stage_time = 0.0
	if s == Stage.DIVING and rider_on:
		# No tendría que pasar (se va cuando ya no lleva a nadie).
		rider_on = null


## Cuánto asoma (0 abajo del agua, 1 nadando en la superficie).
func surfaced() -> float:
	match stage:
		Stage.RISING:
			return smoothstep(0.0, 1.0, _stage_time / RISE_TIME)
		Stage.SWIMMING:
			return 1.0
		Stage.DIVING:
			return 1.0 - smoothstep(0.1, 0.4, _stage_time / DIVE_TIME)
	return 0.0


## Acomoda el cuerpo: la altura (asoma el lomo), el cabeceo al nadar, la cola
## que sube y baja y las aletas. En la zambullida se clava de cabeza, la cola
## queda parada bien alta afuera del agua, da el coletazo y se hunde.
func _pose(_delta: float) -> void:
	var sea := water.height_at(position.x, position.z) if water else 0.0
	var swim := sin(_time * (3.4 if rider_on else 2.2))
	var diving := stage == Stage.DIVING or stage == Stage.GONE
	var k := clampf(_stage_time / DIVE_TIME, 0.0, 1.0) if diving else 0.0
	# Cuánto se clavó de cabeza, y cuánto se hundió después del coletazo.
	var tip := smoothstep(0.0, DIVE_TIP, k)
	var sink := smoothstep(SLAP_AT + 0.03, 1.0, k)
	var up := 1.0 if diving else surfaced()
	# El lomo queda BACK m arriba del agua; abajo del todo, bien hundida.
	position.y = sea + lerpf(-7.0, BACK, up) + 0.22 * swim * up * (1.0 - tip) - DIVE_DOWN * tip - 13.0 * sink
	# Nada con la cabeza un poco levantada (se le ven los ojos).
	_body.rotation.x = (HEAD_UP - 0.035 * cos(_time * 2.2)) * up * (1.0 - tip) - DIVE_PITCH * tip
	# Con alguien encima se sacude un poco de lado a lado.
	_body.rotation.z = (0.05 * sin(_time * 2.7) if rider_on else 0.0)
	if _tail:
		# (Girar la cola hacia el negativo la levanta.)
		var flick := 0.3 * swim * up * (1.0 - tip)
		if diving:
			# La cola se para derecha, se hamaca un poco y pega de golpe contra el agua.
			flick += -0.55 * tip + 0.12 * sin(_time * 5.0) * tip
			flick += 1.75 * smoothstep(SLAP_AT - 0.05, SLAP_AT + 0.03, k)
		_tail.rotation.x = flick
	for i in _fins.size():
		var side := -1.0 if i == 0 else 1.0
		# Cuelgan hacia abajo y reman despacio; cada tanto una saluda, afuera
		# del agua. Con alguien encima aletea, contenta.
		var lift := -0.5 + 0.15 * sin(_time * 1.5 + i * 2.0)
		if diving:
			lift = -0.7
		elif rider_on:
			lift = 0.15 + 0.55 * sin(_time * 5.0 + i * PI)
		else:
			lift += 1.6 * pow(maxf(sin(_time * 0.6 + i * PI), 0.0), 3.0) * up
		_fins[i].rotation.z = side * lift


## El lomo en el mundo: dónde va parado el que la surfea.
func back_point() -> Vector3:
	var local := Vector3(0.0, _top_y(_t_of(RIDE_AT)) + 0.05, -RIDE_AT)
	return to_global(_body.transform * local) if is_inside_tree() else position + local


## Hacia la derecha de la ballena (vista de arriba).
func _side_dir() -> Vector2:
	return Vector2(-course_dir.y, course_dir.x)


## Un punto respecto de la ballena: (x de costado, z hacia la cabeza), en metros.
func local_of(p: Vector3) -> Vector2:
	var rel := Vector2(p.x - position.x, p.z - position.z)
	return Vector2(rel.dot(_side_dir()), rel.dot(course_dir))


## true si `l` (ver local_of) está sobre el lomo.
static func on_back(l: Vector2) -> bool:
	return absf(l.x) <= BACK_HALF and l.y >= BACK_FROM and l.y <= BACK_TO


## Por qué `r` no se puede subir ahora ("" si puede).
func mount_problem(r: Rider) -> String:
	if stage != Stage.SWIMMING or rider_on != null:
		return "la ballena no está para subirse"
	if used.has(r):
		return "ya se subió"
	if r.is_fallen() or r.recovery_stage != Rider.RecoveryStage.STANDING or r.controls_locked:
		return "no está parado"
	if r.exotic != ExoticTrick.Kind.NONE or r.in_tube() or r.on_lip():
		return "está en otro truco"
	if session and not session.can_score(r):
		return "ya no juega"
	if not on_back(local_of(r.position)):
		return "no está sobre el lomo"
	var top := back_point().y
	if r.position.y > top + MOUNT_ABOVE:
		return "pasa por arriba"
	if not r.grounded and r.vertical_speed > 0.5:
		return "va subiendo"
	return ""


func _check_riders() -> void:
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r and mount_problem(r) == "":
			mount(r)
			return


## `r` se sube al lomo: arranca el truco exótico (estado `whale`).
func mount(r: Rider) -> void:
	# Venía de un salto con trucos ya soltados: cuentan (cayó bien, sobre el lomo).
	if session and not r.grounded:
		session.credit_air_tricks(r)
	used[r] = true
	rider_on = r
	r.mount = self
	r.state_machine.transition_to(&"whale")
	mounted.emit(r)


## El surfista se bajó (se cayó, saltó o lo lanzó el chorro): la ballena se va.
func dismount(r: Rider) -> void:
	if rider_on != r:
		return
	rider_on = null
	_swim_left = minf(_swim_left, AFTER_RIDE)


## El chorro lanza a `r` por los aires.
func spout(r: Rider) -> void:
	_blow(1.5, SPOUT_COLUMN)
	spouted.emit(r)


## Suelta el chorro `seconds` s, con una columna de agua de `height` m.
func _blow(seconds: float, height: float) -> void:
	_spout_time = seconds
	_spout_top = height
	_spout.restart()
	WaterFx.emit(_spout, true)


## El coletazo: espuma y una ola gigante que sale hacia adelante.
func _slap() -> void:
	var tail := Vector2(position.x, position.z) - course_dir * LENGTH * 0.45
	_splash.global_position = Vector3(tail.x, (water.height_at(tail.x, tail.y) if water else 0.0) + 0.5, tail.y)
	_splash.restart()
	WaterFx.emit(_splash, true)
	wave = null
	if water:
		var s := Swell.new()
		s.match_drawn = true
		s.launch_mult = WAVE_LAUNCH
		s.direction = course_dir
		s.center = tail + course_dir * 6.0
		s.speed = 5.5
		s.max_amplitude = WAVE_AMP
		s.width = WAVE_AMP * 1.8
		s.half_length = WAVE_HALF
		s.lifetime = 30.0
		s.grow_time = 3.2
		s.fade_time = 4.0
		# Solo si ahí el mar está abierto (cerca de una isla no levanta nada).
		if water.land_fade(s.center) >= 0.999:
			if not water.can_add_swell():
				_make_room()
			if water.can_add_swell():
				water.add_swell(s)
				wave = s
	slapped.emit(wave)


## Saca la ola más vieja que nadie esté usando.
func _make_room() -> void:
	var worst: Swell = null
	for s in water.swells:
		if s.keep or s.curl > 0.0:
			continue
		if worst == null or s.age > worst.age:
			worst = s
	if worst:
		water.swells.erase(worst)


## Los que están en el agua (caídos, remando) encima de la ballena: al costado.
func _push_swimmers() -> void:
	if surfaced() < 0.5:
		return
	for node in get_tree().get_nodes_in_group("riders"):
		var r := node as Rider
		if r == null or r == rider_on or r.mount == self:
			continue
		var l := local_of(r.position)
		if not on_back(l) or r.position.y > back_point().y + MOUNT_ABOVE:
			continue
		if stage == Stage.SWIMMING and mount_problem(r) == "":
			continue
		var side := signf(l.x) if absf(l.x) > 0.01 else 1.0
		var out := Vector2(position.x, position.z) + _side_dir() * side * (BACK_HALF + 1.5) + course_dir * l.y
		if r.grounded and not r.is_fallen() and r.recovery_stage == Rider.RecoveryStage.STANDING:
			# Parado y no se puede subir (ya se subió, va otro arriba): rebota.
			# (Mientras sale o se va no: le aparecería abajo y lo tiraría sin aviso.)
			if stage == Stage.SWIMMING:
				r.crash(Vector3(out.x, r.position.y, out.y))
		elif r.grounded:
			r.position.x = out.x
			r.position.z = out.y


## El punto de la ballena para la flecha del HUD.
func point_near(_p: Vector3) -> Vector3:
	return back_point() if is_inside_tree() else position


# ---------------------------------------------------------------- el modelo

const DARK := Color("27466a")
const DARKER := Color("182c48")
const BELLY := Color("efe9da")
const GROOVE := Color("c2baa6")
const MOUTH := Color("131e2e")
const EYE_WHITE := Color("fdfdf8")
const EYE := Color("0f1319")
const BUMP := Color("3c5c82")
const RINGS := 24
## Tramos de cada medio anillo: el lomo y la panza (entre los dos, la boca).
const TOP_SIDES := 6
const BELLY_SIDES := 8
## Un poco más ancha que alta.
const WIDE := 1.06
const TALL := 0.92
## Hasta dónde llegan la boca y los pliegues de la garganta, y dónde van los
## ojos, el agujero del chorro, las aletas y la aleta del lomo (0 el hocico ..
## 1 donde empieza la cola).
const MOUTH_TO := 0.3
const GROOVES_TO := 0.56
const EYE_AT := 0.27
const BLOW_AT := 0.25
const FIN_AT := 0.37
const DORSAL_AT := 0.7
## Largo de las aletas del costado (m).
const FIN_LENGTH := 6.4


## Dónde está (z del modelo) el tramo `t` del cuerpo (0 el hocico, 1 donde
## empieza la cola).
static func _z(t: float) -> float:
	return lerpf(-LENGTH * 0.5, LENGTH * 0.5 - 3.0, t)


static func _t_of(forward: float) -> float:
	return inverse_lerp(-LENGTH * 0.5, LENGTH * 0.5 - 3.0, -forward)


## Radio del cuerpo en `t`: cabezota de hocico romo, lo más gordo a un tercio,
## y se afina hasta la cola.
static func _radius(t: float) -> float:
	var head := lerpf(0.34, 1.0, sqrt(clampf(t / 0.24, 0.0, 1.0)))
	var body := lerpf(1.0, 0.15, smoothstep(0.36, 1.0, t))
	return 3.0 * head * body


## Altura del lomo en `t` (0 = lo más alto).
static func _top_y(t: float) -> float:
	return -0.75 * pow(1.0 - clampf(t / 0.24, 0.0, 1.0), 2.0) - 0.9 * smoothstep(0.55, 1.0, t)


## Altura del medio del cuerpo en `t`.
static func _center_y(t: float) -> float:
	return _top_y(t) - _radius(t) * TALL


## Ángulo (rad, desde arriba) donde termina el lomo oscuro y empieza la panza
## clara: en la cabeza es la línea de la boca; hacia la cola baja.
static func _belly_angle(t: float) -> float:
	var jaw := lerpf(1.34, 1.5, smoothstep(0.0, MOUTH_TO, t))
	return lerpf(jaw, 2.75, smoothstep(MOUTH_TO, 1.0, t))


## Un punto de la piel: tramo `t`, ángulo `a` (0 arriba, positivo hacia +X),
## `out` metros hacia afuera.
static func _skin(t: float, a: float, out: float = 0.0) -> Vector3:
	var r := _radius(t) + out
	return Vector3(sin(a) * r * WIDE, _center_y(t) + cos(a) * r * TALL, _z(t))


## Los ángulos de medio anillo (de arriba a abajo): TOP_SIDES tramos de lomo,
## uno finito (la boca) y BELLY_SIDES de panza. Así el borde entre el lomo y
## la panza queda justo en una línea de la malla (nítido).
static func _half_angles(t: float) -> Array[float]:
	var b := _belly_angle(t)
	var angles: Array[float] = []
	for k in TOP_SIDES + 1:
		angles.append((b - 0.055) * k / TOP_SIDES)
	for k in BELLY_SIDES + 1:
		angles.append(lerpf(b, PI, float(k) / BELLY_SIDES))
	return angles


## Color del tramo `j` de medio anillo (ver _half_angles) a la altura `t`.
static func _skin_color(j: int, t: float) -> Color:
	if j < TOP_SIDES:
		return DARK.lerp(DARKER, float(j) / TOP_SIDES)
	if j == TOP_SIDES:
		return MOUTH if t < MOUTH_TO else DARKER
	# La panza: clara, con los pliegues de la garganta (rayas a lo largo).
	var k := j - TOP_SIDES - 1
	return GROOVE if k % 2 == 1 and t < GROOVES_TO else BELLY


## El cuerpo: anillos del hocico a la cola (lomo oscuro, panza clara con
## pliegues, la línea de la boca), y aparte los ojos, el agujero del chorro,
## los bultitos de la cabeza y la aleta del lomo.
static func build_body(material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0.0, _center_y(0.0) + 0.05, _z(0.0) - _radius(0.0) * 0.8)
	var tail_end := Vector3(0.0, _center_y(1.0), _z(1.0) + 0.4)
	for i in RINGS:
		var t0 := float(i) / RINGS
		var t1 := float(i + 1) / RINGS
		var tm := (t0 + t1) * 0.5
		var a0 := _half_angles(t0)
		var a1 := _half_angles(t1)
		var axis := Vector3(0.0, _center_y(tm), _z(tm))
		for side: float in [-1.0, 1.0]:
			for j in a0.size() - 1:
				var color := _skin_color(j, tm)
				var p00 := _skin(t0, side * a0[j])
				var p01 := _skin(t0, side * a0[j + 1])
				var p10 := _skin(t1, side * a1[j])
				var p11 := _skin(t1, side * a1[j + 1])
				var out := (p00 + p11) * 0.5 - axis
				_tri(st, p00, p01, p11, color, out)
				_tri(st, p00, p11, p10, color, out)
				# Las puntas: el hocico y donde empieza la cola.
				if i == 0:
					_tri(st, nose, p00, p01, color, Vector3(out.x, out.y, -3.0))
				if i == RINGS - 1:
					_tri(st, tail_end, p10, p11, color, Vector3(out.x, out.y, 3.0))
	st.generate_normals()
	st.set_material(material)
	var mesh := st.commit()
	# Lo demás, con caras planas.
	var extra := SurfaceTool.new()
	extra.begin(Mesh.PRIMITIVE_TRIANGLES)
	extra.set_smooth_group(-1)
	for side: float in [-1.0, 1.0]:
		# Ojos grandes, arriba de la boca: blanco, pupila y un brillito.
		var ea := side * (_belly_angle(EYE_AT) - 0.33)
		var eye := _skin(EYE_AT, ea, 0.03)
		var n := (eye - Vector3(0.0, _center_y(EYE_AT), _z(EYE_AT))).normalized()
		var fwd := (Vector3.FORWARD - n * Vector3.FORWARD.dot(n)).normalized()
		var up := n.cross(fwd) * side
		if up.y < 0.0:
			up = -up
		_disc(extra, eye, n, fwd, 0.6, EYE_WHITE)
		_disc(extra, eye + n * 0.03 + fwd * 0.12, n, fwd, 0.4, EYE)
		_disc(extra, eye + n * 0.06 + fwd * 0.26 + up * 0.16, n, fwd, 0.12, EYE_WHITE)
	# El agujero del chorro.
	_disc(extra, _skin(BLOW_AT, 0.0, 0.03), Vector3.UP, Vector3.FORWARD, 0.4, MOUTH)
	# Bultitos en la cabeza (como las jorobadas).
	for b: Vector2 in [Vector2(0.05, 0.0), Vector2(0.07, 0.5), Vector2(0.07, -0.5), Vector2(0.11, 0.25),
			Vector2(0.11, -0.25), Vector2(0.12, 0.85), Vector2(0.12, -0.85), Vector2(0.16, 0.0),
			Vector2(0.17, 0.55), Vector2(0.17, -0.55), Vector2(0.21, 0.28), Vector2(0.21, -0.28)]:
		var at := _skin(b.x, b.y, -0.04)
		var bn := (at - Vector3(0.0, _center_y(b.x), _z(b.x))).normalized()
		_bump(extra, at, bn, 0.26, BUMP)
	# La aleta del lomo: una cuña.
	var f0 := Vector3(0.0, _top_y(DORSAL_AT - 0.07) - 0.12, _z(DORSAL_AT - 0.07))
	var f1 := Vector3(0.0, _top_y(DORSAL_AT + 0.06) - 0.12, _z(DORSAL_AT + 0.06))
	var mid := (f0 + f1) * 0.5
	var apex := Vector3(0.0, _top_y(DORSAL_AT) + 1.25, _z(DORSAL_AT + 0.045))
	for side: float in [-1.0, 1.0]:
		var base := mid + Vector3(side * 0.3, -0.05, 0.0)
		_tri(extra, f0, apex, base, DARKER, Vector3(side, 0.2, -0.4))
		_tri(extra, base, apex, f1, DARKER, Vector3(side, 0.2, 0.4))
	extra.generate_normals()
	extra.set_material(material)
	extra.commit(mesh)
	return mesh


## Un triángulo que se ve desde el lado hacia el que apunta `out`.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, out: Vector3) -> void:
	# (Godot: de frente, los vértices van en sentido horario.)
	if (a - c).cross(a - b).dot(out) < 0.0:
		var swap := b
		b = c
		c = swap
	for p in [a, b, c]:
		st.set_color(color)
		st.add_vertex(p)


## Un disco chato en `center`, mirando hacia `n` (`u`: cualquier dirección del
## plano).
static func _disc(st: SurfaceTool, center: Vector3, n: Vector3, u: Vector3, radius: float, color: Color) -> void:
	var v := n.cross(u).normalized()
	var steps := 12
	for k in steps:
		var a0 := TAU * k / steps
		var a1 := TAU * (k + 1) / steps
		_tri(st, center, center + (u * cos(a0) + v * sin(a0)) * radius,
			center + (u * cos(a1) + v * sin(a1)) * radius, color, n)


## Un bultito (una pirámide baja) sobre la piel.
static func _bump(st: SurfaceTool, at: Vector3, n: Vector3, size: float, color: Color) -> void:
	var u := n.cross(Vector3.FORWARD).normalized()
	if u.length() < 0.5:
		u = Vector3.RIGHT
	var v := n.cross(u).normalized()
	var tip := at + n * size * 0.5
	var corners := [at + u * size, at + v * size, at - u * size, at - v * size]
	for k in 4:
		var a: Vector3 = corners[k]
		var b: Vector3 = corners[(k + 1) % 4]
		_tri(st, tip, a, b, color, (a + b) * 0.5 + n * size - at)


## Una lámina con grosor (arriba de un color, abajo de otro) con los
## triángulos `tris` (chata en XZ).
static func _sheet(st: SurfaceTool, tris: Array, top: Color, bottom: Color, thick: float) -> void:
	var up := Vector3(0.0, thick, 0.0)
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		_tri(st, a + up, b + up, c + up, top, Vector3.UP)
		_tri(st, a - up, b - up, c - up, bottom, Vector3.DOWN)


## La cola: dos lóbulos anchos y chatos (oscuros arriba, claros abajo), con el
## origen donde se une al cuerpo.
static func build_flukes(material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var root := Vector3(0.0, 0.0, -0.6)
	var notch := Vector3(0.0, 0.0, 2.3)
	var tris: Array = []
	for side: float in [-1.0, 1.0]:
		var front := Vector3(side * 1.0, 0.0, 0.2)
		var mid := Vector3(side * 3.2, 0.1, 1.2)
		var tip := Vector3(side * 5.6, 0.3, 3.0)
		var back := Vector3(side * 3.3, 0.1, 3.5)
		var inner := Vector3(side * 1.4, 0.0, 3.0)
		tris.append_array([[root, front, notch], [front, mid, inner], [front, inner, notch],
			[mid, tip, back], [mid, back, inner]])
	_sheet(st, tris, DARKER, BELLY, 0.09)
	st.generate_normals()
	st.set_material(material)
	return st.commit()


## Una aleta larga del costado (la de las ballenas jorobadas), hacia `side`:
## oscura arriba con la punta blanca, clara abajo. El origen es donde se une
## al cuerpo; chata, para levantarla girándola.
static func build_fin(material: Material, side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var l := FIN_LENGTH
	# El contorno (x a lo largo de la aleta, z hacia la cola), con el borde de
	# adelante ondulado.
	var outline: Array[Vector2] = [
		Vector2(0.0, -1.0), Vector2(0.22, -1.15), Vector2(0.38, -0.85), Vector2(0.55, -0.8),
		Vector2(0.7, -0.45), Vector2(0.86, -0.3), Vector2(1.0, 0.45),
		Vector2(0.8, 0.95), Vector2(0.5, 1.2), Vector2(0.22, 1.15), Vector2(0.0, 0.9),
	]
	var center := Vector3(side * l * 0.42, 0.0, 0.1)
	var body: Array = []
	var end: Array = []
	for k in outline.size() - 1:
		var a := Vector3(side * outline[k].x * l, 0.0, outline[k].y)
		var b := Vector3(side * outline[k + 1].x * l, 0.0, outline[k + 1].y)
		if minf(outline[k].x, outline[k + 1].x) >= 0.69:
			end.append([center, a, b])
		else:
			body.append([center, a, b])
	_sheet(st, body, DARK, BELLY, 0.1)
	_sheet(st, end, BELLY, BELLY, 0.1)
	st.generate_normals()
	st.set_material(material)
	return st.commit()
