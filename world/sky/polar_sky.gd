class_name PolarSky
extends RefCounted
## El cielo de los mapas de hielo (TrackMap.water = "hielo"; ver
## WaterPalette.ICE): lo que cambia respecto del cielo de siempre.
##
## - De noche hay aurora: cortinas verdes que se pierden en violeta, sobre el
##   horizonte (las dibuja el cielo: `aurora` en tropical_sky.gdshader).
## - A lo lejos no hay islas verdes: montañas nevadas, témpanos y barrera de
##   hielo (las dibuja el anillo de Horizon: `polar`, `island_color` para las
##   caras en sombra, `island_snow_color` para las que dan al sol).
## - De día el cielo es un poco más frío (sin el rosado tropical del horizonte).
## - La tormenta es una nevada (ver Storm.snow): cielo blanco grisáceo.
##
## Como DayTime y Storm, se pinta siempre sobre copias del ambiente y del
## cielo (nunca los recursos de la escena): la próxima carrera en un mapa que
## no es de hielo arranca con el cielo de siempre, sin tocar nada.

## De día: lo que cambia del cielo de la escena.
const DAY := {
	"polar": 1.0,
	"zenith_color": Color(0.26, 0.52, 0.9),
	"sky_color": Color(0.6, 0.8, 0.97),
	"horizon_color": Color(0.9, 0.93, 0.98),
	"glow_color": Color(1.0, 0.9, 0.84),
	"island_color": Color(0.43, 0.6, 0.85),
	"island_snow_color": Color(0.98, 0.99, 1.0),
}
## La niebla de día (igual al horizonte, para que no se note el borde).
const DAY_FOG := Color(0.9, 0.93, 0.98)

## Al atardecer: el cielo de DayTime, con las siluetas de hielo (nieve rosada
## del lado del sol, sombra violeta).
const SUNSET := {
	"polar": 1.0,
	"island_color": Color(0.42, 0.36, 0.6),
	"island_snow_color": Color(1.0, 0.76, 0.66),
}

## De noche: el cielo de DayTime, con aurora, menos nubes (que no la tapen) y
## las siluetas apenas iluminadas por la luna.
const NIGHT := {
	"polar": 1.0,
	"aurora": 1.0,
	# Verde abajo, violeta arriba (como las auroras de las fotos).
	"aurora_color": Color(0.2, 1.0, 0.58),
	"aurora_top_color": Color(0.62, 0.3, 0.95),
	"cloud_coverage": 0.2,
	"island_color": Color(0.05, 0.08, 0.17),
	"island_snow_color": Color(0.24, 0.34, 0.5),
	# El mar lejano, oscuro como el cielo de la noche. (El que sale solo de
	# WaterPalette para el hielo queda claro: una franja gris en el horizonte.)
	"ocean_color": Color(0.05, 0.09, 0.17),
}
## El agua de noche: lo que cambia de lo que da WaterPalette. El brillo del
## cuerpo de las olas grandes toma el verde de la aurora.
const NIGHT_WATER := {
	"glow_color": Color(0.24, 0.72, 0.62),
}
## De noche la aurora tiñe apenas la luz que llega de todos lados (el hielo y
## la nieve la devuelven): un poco más verde agua que en los otros mapas.
const NIGHT_AMBIENT := Color(0.38, 0.58, 0.82)

## Nevada (clima "tormenta"): cielo cerrado, blanco grisáceo, sin aurora. Storm
## lo oscurece si es de noche o atardece, igual que a su tormenta de siempre.
const STORM := {
	"polar": 1.0,
	"aurora": 0.0,
	# Cielo cerrado y parejo: las nubes casi no se distinguen del fondo (con
	# el contraste de la tormenta de lluvia parecían manchones oscuros).
	"zenith_color": Color(0.6, 0.64, 0.7),
	"sky_color": Color(0.66, 0.7, 0.76),
	"horizon_color": Color(0.68, 0.72, 0.78),
	"glow_color": Color(0.7, 0.73, 0.78),
	"sun_color": Color(0.74, 0.77, 0.82),
	"cloud_color": Color(0.71, 0.745, 0.795),
	"cloud_shade": Color(0.665, 0.705, 0.765),
	"cloud_warm": Color(0.69, 0.725, 0.775),
	"island_color": Color(0.4, 0.46, 0.55),
	"island_snow_color": Color(0.66, 0.7, 0.77),
	"island_far_color": Color(0.5, 0.55, 0.62),
}
## De noche la nevada no se apaga a gris: queda de un azul oscuro y frío
## (cuánto de cada color queda cuando es noche cerrada; ver storm_dim).
const STORM_NIGHT := Color(0.26, 0.29, 0.36)
## La niebla y la luz de la nevada (de día).
const STORM_FOG := Color(0.68, 0.72, 0.78)
const STORM_FOG_DENSITY := 0.0078
const STORM_AMBIENT := Color(0.72, 0.77, 0.86)
const STORM_AMBIENT_ENERGY := 0.6
## El agua de la nevada: lo que cambia de lo que da WaterPalette. La espuma y
## el reflejo del cielo, blancos grisáceos (los que salen solos de la tormenta
## del mar quedan rosados sobre el agua del hielo).
const STORM_WATER := {
	"foam_color": Color(0.86, 0.9, 0.95),
	"sky_tint": Color(0.58, 0.62, 0.7),
}


## true si la escena `main` es de un mapa de hielo (lo dice su agua).
static func on(main: Node) -> bool:
	var water := (main.get_node_or_null("Water") as Water) if main else null
	return water != null and water.palette == WaterPalette.ICE


## De día: copia el ambiente y el cielo de la escena y les pone lo polar (de
## día DayTime no toca nada; por eso la copia se hace acá).
static func paint_day(main: Node) -> void:
	var world_env := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null or world_env.environment == null:
		return
	var env := world_env.environment.duplicate() as Environment
	env.fog_light_color = DAY_FOG
	if env.sky and env.sky.sky_material is ShaderMaterial:
		env.sky = env.sky.duplicate() as Sky
		var sky := env.sky.sky_material.duplicate() as ShaderMaterial
		env.sky.sky_material = sky
		paint(sky, DAY)
	world_env.environment = env


## Al atardecer o de noche: lo polar encima de lo que ya pintó DayTime (sobre
## sus copias del ambiente y del cielo).
static func paint_time(env: Environment, sky: ShaderMaterial, night: bool) -> void:
	if sky:
		paint(sky, NIGHT if night else SUNSET)
	if night and env:
		env.ambient_light_color = NIGHT_AMBIENT


## De noche: lo polar del agua, encima de los colores que ya le puso DayTime.
static func paint_night_water(water: ShaderMaterial) -> void:
	paint(water, NIGHT_WATER)


## Cuánto se oscurece cada color de la nevada con la noche (0 = de día,
## 1 = noche cerrada): igual que la tormenta de siempre, pero hacia el azul.
static func storm_dim(darkness: float) -> Color:
	return Color.WHITE.lerp(STORM_NIGHT, darkness)


## Pone en un material (el cielo o el agua) los valores de una de las tablas
## de arriba.
static func paint(mat: ShaderMaterial, values: Dictionary) -> void:
	for k in values:
		mat.set_shader_parameter(k, values[k])
