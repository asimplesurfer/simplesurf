class_name CheckpointPiece
extends MapPiece
## Punto de control: un lugar de la pista por donde hay que pasar en cada
## vuelta. Van numerados: el número es el orden en el mapa (el orden en que se
## ponen en el editor), en el sentido de la carrera desde la meta. Solo cuenta
## el que te toca ahora (pasar por otro no hace nada) y la vuelta cuenta solo
## si pasaste por todos, en orden (ver RaceManager). Así un mapa que se cruza
## consigo mismo (un ocho) no deja cortar camino: el que corta no avanza más
## allá del control que le falta y la meta no le cuenta la vuelta. Los bots
## van hacia su próximo control.
##
## Se pasa cruzando, hacia adelante, la línea que atraviesa la pista en ese
## lugar, por cualquier parte del ancho (no hace falta tocar la luz). En un
## cruce la pista pasa dos veces por el mismo lugar: el orden dice cuál de las
## dos pasadas es (la que viene después del control anterior), así que también
## se puede poner un control en el cruce.
##
## En el juego no se ve el número: cada jugador ve solo la luz del próximo
## control al que tiene que ir (en su pantalla; los demás no se ven), con un
## número chico de los metros que faltan. Es la guía. Con todos pasados, la
## guía es la meta.
##
## No va en un tramo con caminos alternativos (el que va por el otro camino no
## lo pasaría): ver `check`.

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Punto de control", "place": "point",
	"hint": "Clic sobre la pista para poner un punto de control. Se numeran en el orden en que los ponés (el sentido de la carrera, desde la meta): solo cuenta el que te toca y la vuelta cuenta si pasaste por todos.",
}

## Cuánto más allá de las corcheras llega la línea que hay que cruzar (m).
const REACH_MARGIN := 3.0
## La columna de luz: alto (m; empieza un poco bajo el agua), ancho y fuerza.
const BEAM_HEIGHT := 40.0
const BEAM_RADIUS := 1.5
const STRENGTH := 1.0
## Su color según la hora (GameSettings.TimeOfDay): blanca de día (contra el
## cielo y el mar celestes), turquesa a la tarde (contra el cielo naranja) y
## dorada de noche. Elegidos por el usuario con capturas.
const COLORS := {
	GameSettings.TimeOfDay.DAY: Color(1.0, 1.0, 1.0),
	GameSettings.TimeOfDay.SUNSET: Color(0.18, 1.0, 0.78),
	GameSettings.TimeOfDay.NIGHT: Color(1.0, 0.66, 0.16),
}
## Los metros que faltan: a qué altura (m sobre el agua) y cuánto se ven. Se
## ven siempre del mismo tamaño en pantalla, chicos.
const LABEL_HEIGHT := 7.0
const LABEL_ALPHA := 0.95
## Cómo aparece y desaparece la luz: cuánto tarda en crecer desde el agua (s),
## cuánto en irse al pasar el control (s), qué tan fina queda (parte del
## ancho), cuánto sube (m) y qué tan fuerte es el destello del principio. Se
## afina en vez de abrirse: abierta tapaba la vista justo al pasar.
const SHOW_TIME := 0.5
const PASS_TIME := 0.6
const PASS_THIN := 0.12
const PASS_RISE := 10.0
const PASS_FLASH := 1.6
const BEAM_SHADER := preload("res://world/shaders/checkpoint_beam.gdshader")

## Dónde va la luz (sobre la pista). La línea que hay que cruzar atraviesa la
## pista entera en ese lugar.
var x: float = 0.0
var z: float = 0.0

## La línea que hay que cruzar: su centro (en la línea del medio de la
## pista), hacia dónde va la carrera y hasta dónde llega de cada lado (m).
var _center := Vector2.ZERO
var _dir := Vector2.RIGHT
var _reach := 0.0
## Dónde está en la vuelta ("ángulo" de la pista, de 0 a TAU desde la meta).
var _angle := 0.0
var _root: Node3D
var _color: Color = COLORS[GameSettings.TimeOfDay.DAY]
## La guía de cada pantalla (vista 0 a 3): {pivot, beam, label, mat, on,
## tween} (se crea la primera vez que hace falta; ver _make_guide).
var _guides: Dictionary = {}


func prepare(course: Course) -> void:
	course.register("checkpoint", self)


## Ubica la línea que hay que cruzar en esta pista, en la primera pasada que
## viene después de `after` (ángulo de la vuelta, de 0 a TAU): en un cruce la
## pista pasa dos veces por acá y el control anterior dice cuál es. Devuelve
## false si no hay ninguna pasada después (está fuera de orden) o si no está
## sobre la pista; entonces queda en la más cercana.
func setup(track: TrackSpace, half_width: float, after: float = 0.0) -> bool:
	var at := Vector3(x, 0.0, z)
	var best := INF
	for a in track.angles_near(at, half_width):
		if a >= after - 0.0001 and a < best:
			best = a
	var ok := best < INF
	_angle = best if ok else wrapf(track.angle_of(at), 0.0, TAU)
	var c := track.position_at(_angle)
	var t := track.tangent_at(_angle)
	_center = Vector2(c.x, c.z)
	_dir = Vector2(t.x, t.z).normalized()
	_reach = half_width + REACH_MARGIN
	return ok


func build(course: Course) -> void:
	_color = COLORS.get(course.time_of_day, _color)
	_root = Node3D.new()
	_root.name = "Checkpoint"
	_root.position = Vector3(x, 0.0, z)
	course.add_child(_root, true)


## Los puntos de control del mapa, por número (el orden en el mapa), cada uno
## ubicado en su pasada (ver `setup`).
static func ordered(course: Course) -> Array[CheckpointPiece]:
	var out: Array[CheckpointPiece] = []
	for p in course.registered("checkpoint"):
		out.append(p as CheckpointPiece)
	place_all(out, course.track, course.half_width)
	return out


## Ubica cada control en su pasada, en orden (cada uno después del anterior).
## Devuelve el número (1, 2...) del primero que no va después del anterior, o 0
## si están todos en orden.
static func place_all(gates: Array, track: TrackSpace, half_width: float) -> int:
	var after := 0.0
	var bad := 0
	for i in gates.size():
		var g := gates[i] as CheckpointPiece
		if not g.setup(track, half_width, after) and bad == 0:
			bad = i + 1
		after = g._angle
	return bad


## Para el validador: si los controles del mapa (`pieces`, como en el archivo)
## van en el orden de la carrera; "" si sí, o qué está mal.
static func check_order(pieces: Array, track: TrackSpace, half_width: float) -> String:
	var gates: Array = []
	for d in pieces:
		if str(d.get("type", "")) == "checkpoint":
			var g := MapPiece.create(d) as CheckpointPiece
			if g:
				gates.append(g)
	var bad := place_all(gates, track, half_width)
	if bad == 0:
		return ""
	return "los puntos de control no van en el orden de la carrera: el %d no viene después del %d (se numeran en el sentido de la carrera, desde la meta)" % [bad, bad - 1] if bad > 1 \
		else "el punto de control 1 no está sobre la pista"


## Dónde está en la vuelta (de 0 a TAU desde la meta).
func track_angle() -> float:
	return _angle


## El color de la luz (según la hora).
func color() -> Color:
	return _color


## Cambia el color de la luz (para probar colores: tools/shot_checkpoints.gd).
func set_color(c: Color) -> void:
	_color = c
	for view in _guides:
		(_guides[view].mat as ShaderMaterial).set_shader_parameter("color", c)


## Dónde está la luz, vista desde arriba.
func spot() -> Vector2:
	return Vector2(x, z)


## La línea que hay que cruzar (vista desde arriba): su centro, hacia dónde va
## la carrera y hasta dónde llega de cada lado (m).
func gate_center() -> Vector2:
	return _center


func gate_direction() -> Vector2:
	return _dir


func gate_reach() -> float:
	return _reach


## true si de `from` a `to` (vistos desde arriba) se cruzó la línea hacia
## adelante, por cualquier parte del ancho de la pista.
func crossed(from: Vector2, to: Vector2) -> bool:
	return gate_crossed(_center, _dir, _reach, from, to)


## Lo mismo para cualquier línea que atraviesa la pista (la meta también):
## centro, hacia dónde va la carrera y hasta dónde llega de cada lado.
static func gate_crossed(center: Vector2, dir: Vector2, reach: float, from: Vector2, to: Vector2) -> bool:
	var d0 := (from - center).dot(dir)
	var d1 := (to - center).dot(dir)
	if d0 >= 0.0 or d1 < 0.0:
		return false
	var q := from.lerp(to, -d0 / (d1 - d0))
	return absf((q - center).dot(Vector2(dir.y, -dir.x))) <= reach


## Prende o apaga la guía (la luz y los metros) en la pantalla `view` (0 a 3):
## se ve solo ahí (ver Water.camera_cull_mask). No es de golpe: al prenderse
## la luz crece desde el agua y al apagarse (al pasar el control) da un
## destello, se afina y sube mientras se desvanece (ver `_show` y `_pass`).
func set_guide(view: int, on: bool) -> void:
	if _root == null or view < 0:
		return
	if on and not _guides.has(view):
		_guides[view] = _make_guide(view)
	if not _guides.has(view):
		return
	var g: Dictionary = _guides[view]
	if bool(g.on) == on:
		return
	g.on = on
	if g.tween and (g.tween as Tween).is_valid():
		(g.tween as Tween).kill()
	g.tween = _show(g) if on else _pass(g)


## true si la guía de esa pantalla está prendida (aunque se esté apagando).
func is_guide(view: int) -> bool:
	return _guides.has(view) and bool(_guides[view].on)


## La guía de una pantalla: la luz (colgada de un pivote al nivel del agua,
## así crece desde abajo) y los metros. Empieza apagada.
func _make_guide(view: int) -> Dictionary:
	var layer := 1 << (Water.FOLLOWER_LAYER_BASE + view)
	var pivot := Node3D.new()
	pivot.name = "Guide%d" % (view + 1)
	pivot.position.y = -1.0
	_root.add_child(pivot)
	var beam := _beam()
	beam.name = "Beam"
	beam.layers = layer
	beam.position.y = BEAM_HEIGHT * 0.5
	pivot.add_child(beam)
	var label := Label3D.new()
	label.name = "Meters%d" % (view + 1)
	label.layers = layer
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.font_size = 56
	label.outline_size = 12
	label.pixel_size = 0.0006
	label.modulate = Color(1.0, 1.0, 1.0, LABEL_ALPHA)
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.55)
	# Por delante de la luz (las dos son transparentes).
	label.render_priority = 10
	label.outline_render_priority = 9
	label.position = Vector3(0.0, LABEL_HEIGHT, 0.0)
	# (Sin letra propia: usa la del juego, que GameFont pone por defecto.)
	_root.add_child(label)
	pivot.visible = false
	label.visible = false
	var mat := (beam.mesh as CylinderMesh).material as ShaderMaterial
	return {"pivot": pivot, "beam": beam, "label": label, "mat": mat, "on": false, "tween": null}


## Se prende: la luz crece desde el agua y aparecen los metros.
func _show(g: Dictionary) -> Tween:
	var pivot := g.pivot as Node3D
	var label := g.label as Label3D
	var mat := g.mat as ShaderMaterial
	pivot.visible = true
	label.visible = true
	pivot.scale = Vector3(1.0, 0.02, 1.0)
	mat.set_shader_parameter("strength", 0.0)
	label.modulate.a = 0.0
	var tw := _root.create_tween().set_parallel(true)
	tw.tween_property(pivot, "scale", Vector3.ONE, SHOW_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("strength", v), 0.0, STRENGTH, SHOW_TIME)
	tw.tween_property(label, "modulate:a", LABEL_ALPHA, SHOW_TIME)
	return tw


## Al pasarlo: un destello (más fuerte), la luz se afina y sube mientras se
## desvanece; los metros se van enseguida.
func _pass(g: Dictionary) -> Tween:
	var pivot := g.pivot as Node3D
	var label := g.label as Label3D
	var mat := g.mat as ShaderMaterial
	var low := pivot.position.y
	var tw := _root.create_tween().set_parallel(true)
	tw.tween_property(pivot, "scale", Vector3(PASS_THIN, 1.3, PASS_THIN), PASS_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "position:y", low + PASS_RISE, PASS_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("strength", v), STRENGTH * PASS_FLASH, 0.0, PASS_TIME).set_ease(Tween.EASE_IN)
	tw.tween_property(label, "modulate:a", 0.0, PASS_TIME * 0.35)
	tw.chain().tween_callback(func() -> void:
		pivot.visible = false
		label.visible = false
		pivot.scale = Vector3.ONE
		pivot.position.y = low)
	return tw


## Los metros que le faltan al jugador de la pantalla `view` (de 5 en 5; de
## cerca, de a 1).
func set_meters(view: int, meters: float) -> void:
	if not _guides.has(view):
		return
	var m := roundi(meters) if meters < 20.0 else roundi(meters / 5.0) * 5
	(_guides[view].label as Label3D).text = "%d m" % m


func meters_text(view: int) -> String:
	return (_guides[view].label as Label3D).text if _guides.has(view) else ""


## Una columna de luz que se apaga hacia arriba (sin contorno: es del mapa).
func _beam() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = BEAM_RADIUS
	mesh.bottom_radius = BEAM_RADIUS
	mesh.height = BEAM_HEIGHT
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter("color", _color)
	mat.set_shader_parameter("strength", STRENGTH)
	mat.set_shader_parameter("height", BEAM_HEIGHT)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Tiene que estar sobre la pista y no en un tramo con caminos alternativos
## (el que va por el otro camino no lo pasaría). El orden lo revisa
## `check_order` (con todos los controles del mapa).
func check(track: TrackSpace, half_width: float) -> String:
	var at := Vector3(x, 0.0, z)
	var where := "cerca de (%d, %d)" % [roundi(x), roundi(z)]
	var loc := track.locate_route(at)
	if absf(loc.y) > half_width:
		return "un punto de control quedó fuera de la pista %s" % where
	if int(loc.z) != 0:
		return "un punto de control está en un camino alternativo %s: ponelo donde haya un solo camino" % where
	var path := track as PathTrack
	if path:
		for a in path.angles_near(at, half_width):
			var s := a / TAU * path.length()
			for b in path.branches:
				if s >= b.s_from - half_width and s <= b.s_to + half_width:
					return "un punto de control está en un tramo con caminos alternativos %s: ponelo donde haya un solo camino" % where
	return ""
