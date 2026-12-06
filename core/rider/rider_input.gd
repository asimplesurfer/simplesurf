class_name RiderInput
extends RefCounted
## Lo que el Rider recibe cada frame. Lo genera un PlayerController (mando/teclado)
## o, más adelante, un AIController (bot). El Rider no sabe quién lo controla.

## -1 = izquierda, +1 = derecha.
var steer: float = 0.0
## -1 = frenar, +1 = acelerar a fondo.
var throttle: float = 0.0
## Botón A pulsado este frame (saltar).
var jump_pressed: bool = false
## Botón A mantenido (en el aire: truco).
var trick: bool = false
## Botón de derrape mantenido.
var drift: bool = false
## Abajo mantenido (stick o cruceta hacia abajo, S o flecha abajo; no el botón
## de derrape del mando): en el aire, cae más rápido.
var dive: bool = false
## Botón B mantenido (turbo). Todavía no se usa.
var turbo: bool = false
## Cuántas veces se pulsó un botón para levantarse (cualquiera de los cuatro
## de la derecha del mando) desde el frame anterior (para levantarse spameando).
var mash_presses: int = 0
## La palanca hacia adelante (+1) o hacia atrás (-1), siempre la de verdad
## (throttle, en carrera, avanza solo). Caído: para remar acostado en la tabla.
var paddle: float = 0.0

## Mirar hacia atrás (gatillo izquierdo / Q): solo cambia la cámara.
var look_back: bool = false

## Tocó el turbo este frame (cada toque dispara una ráfaga).
var turbo_pressed: bool = false
