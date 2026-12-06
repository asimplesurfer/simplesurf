class_name TrickCombo
extends RefCounted
## Combo del modo trucos (ver TrickAttack): una cadena de trucos hechos uno
## atrás del otro, sin caerse y sin dejar pasar mucho tiempo entre uno y otro.
##
## Cada truco es un eslabón (`links`): los del aire (AIR), cada truco exótico
## (ver ExoticTrick.link) y los trucazos de los eventos (el crucero, etc.).
## Cada eslabón que se suma sube el multiplicador (`mult`): STEP_NEW si es
## distinto del anterior, STEP_SAME si es del mismo tipo (premia variar). Todo
## lo que se suma mientras dura el combo se multiplica.
##
## Entre un truco y el siguiente hay WINDOW segundos (`time_left`), que no
## corren mientras se está haciendo algo que suma puntos (ver
## TrickAttack.in_action). Mientras el combo está vivo el surfista sigue
## motivado (va más rápido): llegar rápido a la próxima ola es parte del combo.
##
## COMBO MAXIMO: una cadena que tiene trucos en el aire y todos los trucos
## exóticos que siempre se pueden hacer (ExoticTrick.CORE), completados. Da
## MAXIMO_BONUS puntos, una sola vez por combo.

const AIR := &"air"
const WINDOW := 6.0
const STEP_NEW := 1.0
const STEP_SAME := 0.5
const MAX_MULT := 10.0
const MAXIMO_BONUS := 30000
## Nombres de los eslabones (para el HUD).
const NAMES := {
	&"air": "Aire", &"lip": "Borde", &"tube": "Tubo", &"whale": "Ballena",
	&"ship": "Crucero", &"monster": "Ola monstruo",
}

## Los eslabones, en orden.
var links: Array[StringName] = []
## Los tipos de truco que ya se completaron en este combo (para el COMBO MAXIMO).
var done: Dictionary = {}
var mult: float = 1.0
## Segundos que quedan para enganchar el próximo truco.
var time_left: float = 0.0
## Puntos sumados en este combo (ya multiplicados).
var points: int = 0
## Ya se cobró el COMBO MAXIMO en este combo.
var maximo: bool = false


## true si hay un combo en curso (al menos un truco).
func active() -> bool:
	return not links.is_empty()


## true si ya es un combo de verdad (dos trucos o más encadenados).
func chained() -> bool:
	return links.size() >= 2


## Suma un eslabón: sube el multiplicador (salvo el primero) y renueva el tiempo.
func add(kind: StringName) -> void:
	if not links.is_empty():
		var step := STEP_SAME if links[links.size() - 1] == kind else STEP_NEW
		mult = minf(mult + step, MAX_MULT)
	links.append(kind)
	time_left = WINDOW


## Un truco de este tipo se completó (cayó bien del salto, terminó el exótico).
func complete(kind: StringName) -> void:
	done[kind] = true
	time_left = WINDOW


## true si la cadena ya tiene todo lo del COMBO MAXIMO (y todavía no se cobró).
func maximo_ready() -> bool:
	if maximo or not done.has(AIR):
		return false
	for k in ExoticTrick.core_links():
		if not done.has(k):
			return false
	return true


func clear() -> void:
	links.clear()
	done.clear()
	mult = 1.0
	time_left = 0.0
	points = 0
	maximo = false


## Lo que le falta a la cadena para el COMBO MAXIMO (nombres para el HUD).
func missing_for_maximo() -> Array[String]:
	var out: Array[String] = []
	if not done.has(AIR):
		out.append(link_name(AIR))
	for k in ExoticTrick.core_links():
		if not done.has(k):
			out.append(link_name(k))
	return out


static func link_name(kind: StringName) -> String:
	return String(NAMES.get(kind, String(kind)))


## El multiplicador como se muestra: "×3" o "×2,5".
static func mult_text(m: float) -> String:
	if absf(m - roundf(m)) < 0.01:
		return "×%d" % roundi(m)
	return "×%d,%d" % [int(m), roundi((m - int(m)) * 10.0)]


## La cadena como se muestra: "Aire + Borde + Aire" (si es larga, los últimos
## `max_links`, con "... + " adelante).
func chain_text(max_links: int = 5) -> String:
	var from := maxi(links.size() - max_links, 0)
	var names: PackedStringArray = []
	for i in range(from, links.size()):
		names.append(link_name(links[i]))
	return ("... + " if from > 0 else "") + " + ".join(names)
