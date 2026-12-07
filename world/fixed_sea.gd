class_name FixedSea
extends RefCounted
## Contrarreloj: el mar tiene su propio reloj (el de la carrera) y es igual en
## todos los intentos. Las olas no esperan al corredor: si llega a tiempo, la
## ola está; si no, ya pasó. Y el fantasma comparte el mar: si se lo ve saltar
## adelante, debajo hay una ola de verdad.
##
## Las olas vienen en series, como en el mar: de 2 a 4 olas seguidas que van
## creciendo (la última, la más grande, es la mejor rampa) y un respiro entre
## series. Todo ese dibujo de series avanza por la pista hacia los corredores
## (al revés de la carrera) a SPEED m/s: cada ola es un "lugar" del dibujo.
##
## Cada ola vive LIFE segundos y se apaga; en su lugar vuelve a nacer otra
## cada CYCLE segundos (más atrás en la pista: el dibujo siguió avanzando).
## Las olas vecinas se turnan (nacen medio ciclo corridas): mientras una
## descansa, la de al lado está viva. Así nunca se pasa mucho rato sin una ola
## adelante (los tests piden a lo sumo 3,5 s, como con las olas de antes).
##
## Las olas siguen la pista (en las curvas doblan con ella) y su cresta la
## cruza de lado a lado. Dónde está cada ola en cada momento depende solo del
## reloj y del nombre del mapa (la semilla), nunca de dónde va el corredor.

## A qué velocidad avanza el dibujo de series hacia los corredores (m/s).
const SPEED := 5.0
## Cada cuánto vuelve a nacer una ola en su lugar de la serie (s).
const CYCLE := 34.0
## Cuánto vive cada ola (s): entre los dos.
const LIFE := Vector2(18.0, 21.0)
## Cuánto tarda en crecer y en apagarse (s).
const GROW := 2.5
const FADE := 4.0
## Olas por serie (entre los dos), metros entre olas de una misma serie y
## entre series.
const SET_SIZE := Vector2i(2, 4)
const SPACING := Vector2(24.0, 34.0)
const SET_GAP := Vector2(42.0, 56.0)
## Altura (m) de la primera ola de una serie y de la última.
const FIRST_AMP := Vector2(3.4, 4.2)
const LAST_AMP := Vector2(5.0, 6.0)
## Ancho de la loma (veces la altura): más alta = más ancha, para poder subir.
const WIDTH := Vector2(1.6, 2.0)
## De qué lado de la pista entra cada serie (m del centro) y cuánto se corre
## cada ola de la serie; nunca más lejos del centro que SIDE_MAX.
const SIDE := 5.0
const SIDE_JITTER := 2.0
const SIDE_MAX := 6.0
## Cuánto puede venir torcida cada ola (rad).
const TURN := 0.15
## La mitad de la cuenta regresiva (s, en el reloj de la carrera: va de -3 a
## 0): ahí el corredor está en el medio de un respiro más largo, de START_GAP
## m (ver build): en toda la cuenta (y al largar) no tiene ninguna ola cerca.
const COUNTDOWN_MID := -1.5
const START_GAP := 62.0

## Largo de la vuelta (m).
var lap_m: float = 0.0
## Los lugares del dibujo de series, en orden por la pista: [metro del dibujo
## (en el reloj 0), altura, lateral, ancho (x altura), vida, giro, fase].
var slots: Array = []


## El mar de un mapa: siempre el mismo para el mismo nombre (y el mismo largo
## de vuelta). `start_m`: dónde se larga (metros de la vuelta).
static func build(map_id: String, p_lap_m: float, start_m: float = 0.0) -> FixedSea:
	var sea := FixedSea.new()
	sea.lap_m = maxf(p_lap_m, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (map_id.hash() % 100000 + 1) + 31
	# El dibujo de series a lo largo de una vuelta.
	var u := 0.0
	var gaps: Array[int] = []
	while u < sea.lap_m - SET_GAP.x or sea.slots.size() < 2:
		var count := rng.randi_range(SET_SIZE.x, SET_SIZE.y)
		var first := rng.randf_range(FIRST_AMP.x, FIRST_AMP.y)
		var last := rng.randf_range(LAST_AMP.x, LAST_AMP.y)
		var side := rng.randf_range(-SIDE, SIDE)
		for i in count:
			var amp := lerpf(first, last, float(i) / float(count - 1))
			sea.slots.append([
				u, amp, clampf(side + rng.randf_range(-SIDE_JITTER, SIDE_JITTER), -SIDE_MAX, SIDE_MAX),
				rng.randf_range(WIDTH.x, WIDTH.y), rng.randf_range(LIFE.x, LIFE.y),
				rng.randf_range(-TURN, TURN), 0.0,
			])
			if i < count - 1:
				u += rng.randf_range(SPACING.x, SPACING.y)
		gaps.append(sea.slots.size() - 1)
		u += START_GAP if gaps.size() == 1 else rng.randf_range(SET_GAP.x, SET_GAP.y)
	# Cantidad par: así los vecinos se turnan también al dar la vuelta.
	if sea.slots.size() % 2 == 1:
		sea.slots.pop_back()
	# Que cierre justo en la vuelta: del último lugar al primero (de la vuelta
	# siguiente) hay un respiro entre series, como entre las demás.
	var last_u: float = sea.slots[-1][0]
	var scale := sea.lap_m / (last_u + rng.randf_range(SET_GAP.x, SET_GAP.y))
	# En la cuenta regresiva, el corredor queda en el medio del primer respiro
	# entre series (el largo): no le pasa ninguna ola por debajo antes de largar.
	var gap_mid: float
	if gaps[0] < sea.slots.size() - 1:
		gap_mid = (float(sea.slots[gaps[0]][0]) + float(sea.slots[gaps[0] + 1][0])) * 0.5 * scale
	else:
		gap_mid = (last_u * scale + sea.lap_m) * 0.5
	# (meter_of: en el momento t, el dibujo está SPEED * t metros más atrás.)
	var shift := start_m + SPEED * COUNTDOWN_MID - gap_mid
	var phase := rng.randf_range(0.0, CYCLE)
	for i in sea.slots.size():
		var s: Array = sea.slots[i]
		s[0] = fposmod(float(s[0]) * scale + shift, sea.lap_m)
		# Los vecinos, medio ciclo corridos.
		s[6] = phase + (i % 2) * CYCLE * 0.5
	return sea


## Las olas vivas en el momento `t` (reloj de la carrera, s): por cada una,
## [id (Vector2i: lugar, vez), metro de la vuelta donde está, edad (s), lugar].
func waves_at(t: float) -> Array:
	var out: Array = []
	for i in slots.size():
		var s: Array = slots[i]
		var n := floori((t - float(s[6])) / CYCLE)
		var age := t - (float(s[6]) + n * CYCLE)
		if age < float(s[4]):
			out.append([Vector2i(i, n), meter_of(i, t), age, i])
	return out


## Dónde está (metro de la vuelta) el lugar `i` del dibujo en el momento `t`.
func meter_of(i: int, t: float) -> float:
	return fposmod(float(slots[i][0]) - SPEED * t, lap_m)


## Lo que le queda de vida a una ola de waves_at (s).
func life_left(w: Array) -> float:
	return float(slots[w[3]][4]) - float(w[2])


## Distancia por la pista (m) desde `from_m` hasta `to_m`, hacia adelante en la
## carrera: de -behind a lap_m - behind.
func ahead_of(from_m: float, to_m: float, behind: float = 0.0) -> float:
	return fposmod(to_m - from_m + behind, lap_m) - behind
