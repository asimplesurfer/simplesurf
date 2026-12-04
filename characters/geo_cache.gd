class_name GeoCache
extends RefCounted
## Piezas del surfista ya calculadas, para no volver a calcularlas.
##
## Armar un surfista es juntar muchas piezas (cuerpo, cara, pelo) moviendo sus
## vértices uno por uno: lleva decenas de milisegundos. Pero casi siempre las
## mismas piezas ya se armaron antes: al cambiar el peinado, el cuerpo y la
## cara son los de recién; dos bots flacos tienen las mismas piernas. Acá se
## guarda el resultado de cada pieza según con qué se armó (las mallas de
## origen, dónde va cada una, los colores): si eso es igual, el resultado es
## igual, y se usa el guardado.
##
## La clave es una lista con todo lo que entra en la cuenta (mallas,
## transformaciones, colores, números). Nunca hay que cambiar lo que se guarda
## ni lo que se devuelve: lo comparten todos los surfistas.

## Memoria máxima de lo guardado (lo que hace más que no se usa, se olvida).
const MAX_BYTES := 32 * 1024 * 1024

## false: todo se calcula siempre desde cero (para los tests, que comparan).
static var enabled: bool = true
## Cuántas veces sirvió lo guardado y cuántas hubo que calcular.
static var hits: int = 0
static var misses: int = 0

## clave -> [valor, bytes, número]. En orden de uso: lo primero es lo más viejo.
static var _entries: Dictionary = {}
static var _bytes: int = 0
static var _next_id: int = 1
## Mallas hechas por código (ver mesh): no se olvidan, son pocas y chicas.
static var _meshes: Dictionary = {}


## Lo guardado con esa clave, o null si no está (o si no se usa la memoria).
static func fetch(key: Array) -> Variant:
	if not enabled:
		return null
	var e: Variant = _entries.get(key)
	if e == null:
		misses += 1
		return null
	hits += 1
	# Recién usado: pasa al final de la fila.
	_entries.erase(key)
	_entries[key] = e
	return e[0]


## Guarda `value` (que ocupa unos `bytes`) con esa clave.
static func store(key: Array, value: Variant, bytes: int) -> void:
	if not enabled:
		return
	if _entries.has(key):
		_bytes -= int(_entries[key][1])
		_entries.erase(key)
	_entries[key] = [value, bytes, _next_id]
	_next_id += 1
	_bytes += bytes
	while _bytes > MAX_BYTES and _entries.size() > 1:
		for oldest: Variant in _entries:
			_bytes -= int(_entries[oldest][1])
			_entries.erase(oldest)
			break


## Número de lo guardado con esa clave (distinto para cada cosa guardada), o 0.
## Sirve para armar otras claves: "lo que salió de aquella cuenta".
static func id_of(key: Array) -> int:
	if not enabled:
		return 0
	var e: Variant = _entries.get(key)
	return int(e[2]) if e != null else 0


## Una malla hecha por código con esas medidas: la misma para todos (si no,
## cada surfista haría la suya, igual a las demás). null si todavía no se hizo.
static func mesh(key: Array) -> Mesh:
	if not enabled:
		return null
	return _meshes.get(key)


static func keep_mesh(key: Array, made: Mesh) -> void:
	if enabled:
		_meshes[key] = made


## Tamaño aproximado (bytes) de unos arreglos de vértices, colores o índices.
static func size_of(arrays: Array) -> int:
	var total := 0
	for a in arrays:
		if a is PackedVector3Array:
			total += (a as PackedVector3Array).size() * 12
		elif a is PackedColorArray:
			total += (a as PackedColorArray).size() * 16
		elif a is PackedInt32Array:
			total += (a as PackedInt32Array).size() * 4
		elif a is PackedVector2Array:
			total += (a as PackedVector2Array).size() * 8
		elif a is PackedFloat32Array:
			total += (a as PackedFloat32Array).size() * 4
		elif a is Array:
			total += size_of(a)
	return total


## Olvida todo (y pone los contadores en cero).
static func clear() -> void:
	_entries.clear()
	_meshes.clear()
	_bytes = 0
	hits = 0
	misses = 0


## Cuántas piezas hay guardadas y cuánto ocupan (bytes).
static func stats() -> Dictionary:
	return {"pieces": _entries.size(), "meshes": _meshes.size(), "bytes": _bytes}
