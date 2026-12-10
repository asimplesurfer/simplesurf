class_name IcebergPiece
extends MapPiece
## Un témpano: un bloque de hielo grande que flota, puesto a mano. Es de
## paisaje (va fuera de la pista, cerca de la orilla o bien al fondo); si
## queda al alcance, se choca como una isla. Alrededor el agua se ve bajita
## (el hielo de abajo) y las olas grandes se apagan antes de llegar.
##
## Los modelos están hechos con Blender (tools/models/ice.py: berg_<v>): hay
## varios, cada uno con otra silueta; `shape_seed` elige cuál y cómo gira.

const REQUIRED := ["x", "z"]

## Cómo se ve en el editor de mapas (ver MapPiece.editor_entry).
const EDITOR := {
	"name": "Témpano", "place": "point", "solid": true, "what": "un témpano",
	"hint": "Clic para poner un témpano (un bloque de hielo grande que flota). Arrastralo para moverlo. Va fuera de la pista: cerca de la orilla o al fondo.",
	"fields": {
		"size": "Tamaño (m)",
		"shape_seed": {"label": "Forma", "kind": "variant"},
	},
}

## Los modelos entran en un círculo de este radio (m).
const MODEL_RADIUS := 10.0
const MIN_SIZE := 3.0
const MAX_SIZE := 80.0
## Parte del radio que se choca (lo de más afuera son trozos sueltos).
const SOLID_PART := 0.82

var x: float = 0.0
var z: float = 0.0
## Radio del témpano (m). El alto sale solo: más grande, más alto.
var size: float = 10.0
## Cuál de las formas le toca y cómo gira.
var shape_seed: int = 1

var _solid: bool = false
var _node: MeshInstance3D


func apply(data: Dictionary, errors: PackedStringArray = PackedStringArray()) -> void:
	super(data, errors)
	if size < MIN_SIZE or size > MAX_SIZE:
		errors.append("un témpano tiene que medir entre %d y %d m (dice %s)" % [MIN_SIZE, MAX_SIZE, size])
		size = clampf(size, MIN_SIZE, MAX_SIZE)


func prepare(course: Course) -> void:
	course.register("ground", self)


## Su figura vista desde arriba (un círculo): el agua apaga las olas cerca.
func outline() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 14:
		out.append(Vector2(x, z) + Vector2.from_angle(TAU * i / 14.0) * size * SOLID_PART)
	return out


## Altura del hielo en un punto (-INF si ahí no hay témpano).
func ground_y(p: Vector2) -> float:
	return size * 0.3 if p.distance_to(Vector2(x, z)) < size * SOLID_PART else -INF


func blocks_track(samples: PackedVector2Array) -> Variant:
	var c := Vector2(x, z)
	for q in samples:
		if q.distance_to(c) < size * SOLID_PART:
			return q
	return null


func build(course: Course) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape_seed, roundi(x * 10.0), roundi(z * 10.0)])
	var models := maxi(IceModels.count("berg"), 1)
	# De lejos no hace falta su sombra.
	var loc := course.track.locate_route(Vector3(x, 0.0, z))
	var gap := absf(loc.y) - course.half_width - size
	_solid = gap < 6.0
	_node = IceModels.instance("berg_%d" % posmod(shape_seed, models), gap < 60.0)
	_node.name = "Iceberg"
	var k := size / MODEL_RADIUS
	_node.scale = Vector3(k, k * rng.randf_range(0.9, 1.15), k)
	_node.position = Vector3(x, 0.0, z)
	_node.rotation.y = rng.randf_range(0.0, TAU)
	course.add_child(_node, true)


## Chocarlo tira de la tabla y deja afuera, en el agua (como una isla). Solo
## los que están al alcance de la pista.
func affect_rider(course: Course, rider: Rider) -> bool:
	if not _solid or not course.hazards_enabled or rider.is_fallen():
		return false
	var d := Vector2(rider.position.x - x, rider.position.z - z)
	var reach := size * SOLID_PART + 0.5
	if d.length() >= reach:
		return false
	var out := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
	var safe := Vector2(x, z) + out * (reach + 3.0)
	course.crash(rider, Vector3(safe.x, rider.position.y, safe.y))
	return true
