class_name WaterLooks
extends RefCounted
## Versiones del agua para elegir: se cambian jugando con la tecla N (ver
## GameSession.next_water_look) y arriba se ve cuál es. Es una prueba: cuando
## se elija una, quedan sus valores en el shader y esto (con la tecla) se va.
##
## Todas usan el mismo shader (water_main.gdshaderinc); cada una pone sus
## valores (ver los "uniform" de las versiones ahí):
## - "tile": cuántos metros cubre la textura de ondas en cada capa (sin esto,
##   no hay ondas). "strength": cuánto inclinan la luz. "speed": m/s.
## - "mirror": cuánto espeja el cielo. "toon": dibujo animado.
## - "clear": se ve la arena a través del agua en la orilla (usa el shader
##   con transparencia, water_clear.gdshader).
## - "vivid": cuánto más vivo y más claro es el mar hondo. "deep" y "shallow":
##   por cuánto se multiplican el color del mar hondo y el del bajito.
## - "reach": hasta cuántos metros de la orilla el mar es bajito.
## - "rough" y "spec": el brillo del sol (más fino con menos "rough").
## - "old": el agua de antes, tal cual.

const SHADER := preload("res://world/water/water.gdshader")
const SHADER_CLEAR := preload("res://world/water/water_clear.gdshader")
## La textura de ondas (la hace tools/water_ripples.py). Se carga al usarla.
const RIPPLES_PATH := "res://assets/textures/water_ripples.png"
static var _ripples: Texture2D

## Turquesa de la orilla respecto del color de los arrecifes (reef_color).
const SHALLOW := Vector3(0.35, 0.78, 0.86)

const LOOKS: Array[Dictionary] = [
	{"name": "Ondas finas", "tile": Vector2(5.0, 13.0), "strength": 0.26, "rough": 0.24, "spec": 0.4},
	{"name": "Limpia", "rough": 0.55, "spec": 0.25},
	{"name": "Ondas grandes", "tile": Vector2(14.0, 37.0), "strength": 0.42, "speed": 0.5, "rough": 0.26, "spec": 0.45},
	{"name": "Espejo", "tile": Vector2(7.0, 19.0), "strength": 0.18, "mirror": 1.0, "rough": 0.16, "spec": 0.5},
	{"name": "Acuarela", "tile": Vector2(30.0, 71.0), "strength": 0.55, "speed": 0.6, "rough": 1.0, "spec": 0.0},
	{"name": "Dibujo", "toon": 1.0, "tile": Vector2(3.0, 7.0), "strength": 0.0, "rough": 1.0, "spec": 0.0},
	{"name": "Cristalina", "clear": 1.0, "tile": Vector2(5.0, 13.0), "strength": 0.26, "rough": 0.24, "spec": 0.4},
	{"name": "Cristalina dibujo", "clear": 1.0, "toon": 1.0, "tile": Vector2(3.0, 7.0), "strength": 0.0,
		"rough": 1.0, "spec": 0.0},
	{"name": "Caribe", "tile": Vector2(5.0, 13.0), "strength": 0.26, "rough": 0.24, "spec": 0.4,
		"vivid": Vector2(1.45, 1.55), "deep": Vector3(0.75, 1.1, 1.0), "shallow": Vector3(0.35, 0.95, 0.95), "reach": 34.0},
	{"name": "Laguna", "clear": 1.0, "tile": Vector2(6.0, 16.0), "strength": 0.22, "mirror": 0.5, "rough": 0.22,
		"spec": 0.4, "vivid": Vector2(1.35, 1.45), "shallow": Vector3(0.35, 0.9, 0.92), "reach": 30.0},
	{"name": "La de antes", "old": true},
]
## La que se ve si nadie eligió.
const DEFAULT := 0


static func count() -> int:
	return LOOKS.size()


static func name_of(index: int) -> String:
	return str(LOOKS[posmod(index, LOOKS.size())].name)


## Cartel al cambiar: "Agua 2/11: Limpia".
static func label(index: int) -> String:
	var i := posmod(index, LOOKS.size())
	return "Agua %d/%d: %s" % [i + 1, LOOKS.size(), name_of(i)]


## Si esa versión se dibuja con transparencia (ver water_clear.gdshader).
static func is_clear(index: int) -> bool:
	return float(LOOKS[posmod(index, LOOKS.size())].get("clear", 0.0)) > 0.0


## Pone la versión en el material del agua.
static func apply(mat: ShaderMaterial, index: int) -> void:
	var look: Dictionary = LOOKS[posmod(index, LOOKS.size())]
	var old: bool = look.get("old", false)
	var clear := float(look.get("clear", 0.0))
	mat.shader = SHADER_CLEAR if clear > 0.0 else SHADER
	# El agua transparente se dibuja antes que el resto de lo transparente
	# (la estela, las salpicaduras): si no, las taparía.
	mat.render_priority = -100 if clear > 0.0 else 0
	mat.set_shader_parameter("look_new", 0.0 if old else 1.0)
	if _ripples == null:
		_ripples = load(RIPPLES_PATH) as Texture2D
	mat.set_shader_parameter("ripple_tex", _ripples)
	mat.set_shader_parameter("ripple_tile", look.get("tile", Vector2.ZERO))
	mat.set_shader_parameter("ripple_strength", float(look.get("strength", 0.0)))
	mat.set_shader_parameter("ripple_speed", float(look.get("speed", 0.3)))
	mat.set_shader_parameter("look_mirror", float(look.get("mirror", 0.0)))
	mat.set_shader_parameter("look_toon", float(look.get("toon", 0.0)))
	mat.set_shader_parameter("look_clear", clear)
	mat.set_shader_parameter("look_vivid", look.get("vivid", Vector2(1.25, 1.3)))
	mat.set_shader_parameter("tint_deep", look.get("deep", Vector3.ONE))
	mat.set_shader_parameter("tint_shallow", look.get("shallow", SHALLOW))
	mat.set_shader_parameter("shallow_reach", float(look.get("reach", 20.0)))
	# El agua de antes: su brillo de siempre.
	mat.set_shader_parameter("look_rough", 0.26 if old else float(look.get("rough", 0.26)))
	mat.set_shader_parameter("look_spec", 0.38 if old else float(look.get("spec", 0.38)))
