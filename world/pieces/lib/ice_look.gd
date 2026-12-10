class_name IceLook
extends RefCounted
## Cómo se ve el hielo en todo el juego: los colores y el material que
## comparten los glaciares, los témpanos, los bloques de hielo que se chocan,
## los arcos, las rampas y la cueva (ver ice.gdshader). Así todo el hielo de
## un mapa polar parece del mismo lugar, hecho en el juego o con Blender
## (tools/models/ice_common.py usa estos mismos colores).
##
## Estilo: pocas caras, planas (facetado, como cristal), sin contorno. Nieve
## blanca arriba, hielo celeste en las paredes y azul más hondo a la altura
## del agua y en las grietas.

## Nieve (arriba de todo) y su tono en sombra.
const SNOW := Color("e6eff6")
const SNOW_SHADE := Color("aac8e2")
## Hielo, de claro (arriba) a hondo (a la altura del agua).
const ICE_LIGHT := Color("b4e2f0")
const ICE := Color("7cc8e4")
const ICE_BLUE := Color("4aa8d8")
const ICE_DEEP := Color("2a84c0")

const SHADER := preload("res://world/pieces/lib/ice.gdshader")

static var _material: ShaderMaterial


## El material del hielo (uno solo para todo: cada malla trae su color en los
## vértices).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


## Color de una cara de hielo según su altura (0 = al nivel del agua, 1 =
## arriba de todo), con el alfa en 1 (hielo: brilla). `jitter` (de -1 a 1): un
## poco más claro o más oscuro, para que las caras vecinas no sean iguales.
static func ice(height01: float, jitter: float = 0.0) -> Color:
	var t := clampf(height01, 0.0, 1.0)
	var c := ICE_DEEP.lerp(ICE, clampf(t / 0.35, 0.0, 1.0))
	if t > 0.35:
		c = ICE.lerp(ICE_LIGHT, (t - 0.35) / 0.65)
	c = c.lightened(0.08 * jitter) if jitter >= 0.0 else c.darkened(-0.08 * jitter)
	return vertex(c, 1.0)


## Color de una cara de nieve (alfa 0: mate). `shade` (0 a 1): cuánto tira al
## tono en sombra.
static func snow(shade: float = 0.0) -> Color:
	return vertex(SNOW.lerp(SNOW_SHADE, clampf(shade, 0.0, 1.0)), 0.0)


## Un color (como se elige: sRGB) listo para ser color de vértice: el shader
## los toma tal cual (lineales), así que se pasa a lineal acá. `icy`: 1 =
## hielo (brilla), 0 = nieve (mate).
static func vertex(c: Color, icy: float) -> Color:
	var out := c.srgb_to_linear()
	out.a = icy
	return out
