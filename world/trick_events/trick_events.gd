class_name TrickEvents
extends Node
## Los eventos del modo trucos (ver TrickAttack): cada tanto pasa algo en el
## mar que da la chance de un trucazo. De a uno por vez, en este orden
## (ORDER), y vuelve a empezar:
##
## - El crucero (CruiseShip): cruza por delante del surfista con una estela
##   que lanza altísimo. Saltarlo de lado a lado es un trucazo.
## - La ballena (Whale): sale a la superficie cerca. Subirse al lomo es un
##   truco exótico (equilibrio); al final lo lanza con el chorro, y al irse da
##   un coletazo que levanta una ola gigante.
## - La ola monstruo: una ola enorme que viene de frente. Despegar desde su
##   cresta y caer bien es un trucazo.
##
## El primero llega a los FIRST_AT s; entre uno y otro pasan GAP s; con menos
## de MIN_LEFT s de partida ya no arranca ninguno. Nunca pasan por la isla.
##
## Para agregar uno: su nombre en ORDER, sus textos en ANNOUNCE y LABELS, y
## cómo arranca en `start_event`.

## Arrancó un evento (`text`: el aviso para el HUD).
signal event_started(kind: StringName, text: String)
signal event_ended(kind: StringName)
## Algo para avisarle a un jugador (null: a todos).
signal message(rider: Rider, text: String)

const FIRST_AT := 10.0
const GAP := Vector2(9.0, 15.0)
const MIN_LEFT := 16.0
const ORDER: Array[StringName] = [&"ship", &"whale", &"monster"]
const ANNOUNCE := {
	&"ship": "¡Un crucero!\nSaltalo por arriba",
	&"whale": "¡Una ballena!\nSubite al lomo",
	&"monster": "¡Ola monstruo!\nSaltala desde la cresta",
}
## Nombre de cada uno (para la flecha del HUD).
const LABELS := {&"ship": "Crucero", &"whale": "Ballena", &"monster": "Ola monstruo"}

## El crucero cruza a esta distancia por delante del surfista, y arranca a
## esta otra distancia de ese punto (m). Pasa a más de SHIP_MARGIN de la isla.
const SHIP_AHEAD := 70.0
const SHIP_BEFORE := 115.0
const SHIP_MARGIN := 55.0
## La ballena sale a esta distancia por delante y a este costado (m).
const WHALE_AHEAD := 34.0
const WHALE_SIDE := 8.0
const WHALE_MARGIN := 40.0
## La ola monstruo: a qué distancia nace (m), altura, largo, velocidad, lo que
## dura (s) y los puntos por saltarla.
const MONSTER_AHEAD := 100.0
const MONSTER_AMP := 20.0
const MONSTER_HALF := 85.0
const MONSTER_SPEED := 7.0
const MONSTER_LIFE := 30.0
const MONSTER_POINTS := 6000
const MONSTER_MARGIN := 70.0

var session: TrickAttack
## Si arrancan solos (los tests lo apagan y los arrancan a mano).
var enabled: bool = true
## El evento en curso (el crucero o la ballena), o null.
var current: Node3D = null
## Cuál es el que está en curso (&"" si no hay).
var kind: StringName = &""
## La ola monstruo en curso, o null.
var monster: Swell = null
## Cuántos arrancaron en esta partida.
var count: int = 0

var _timer: float = FIRST_AT
var _next: int = 0
var _water: Water
var _world: TrickWorld
## Ola monstruo: los que despegaron de su cresta y falta que caigan bien, los
## que ya la saltaron y si cada uno estaba en el agua en el paso anterior.
var _monster_pending: Dictionary = {}
var _monster_done: Dictionary = {}
var _was_grounded: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_water = GameSession.find_in_scene(self, "water") as Water
	_world = GameSession.find_in_scene(self, &"trick_world") as TrickWorld


## true si hay un evento en curso.
func active() -> bool:
	return current != null or monster != null


func _physics_process(delta: float) -> void:
	if session == null:
		return
	_update_monster()
	if current and bool(current.get("done")):
		_end_current()
	if not enabled or session.state != TrickAttack.State.PLAYING or active():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	if session.time_left < MIN_LEFT:
		# Ya no da el tiempo para otro.
		_timer = INF
		return
	if start_event(ORDER[_next % ORDER.size()]):
		_next += 1
	else:
		# No había lugar (la isla en el medio, el mar lleno de olas): enseguida prueba de nuevo.
		_timer = 2.5


## Arranca el evento `k` ya. Devuelve false si ahora no se puede (hay otro en
## curso o no hay lugar).
func start_event(k: StringName) -> bool:
	if active() or session == null or _water == null:
		return false
	var r := _target()
	if r == null:
		return false
	var ok := false
	match k:
		&"ship":
			ok = _start_ship(r)
		&"whale":
			ok = _start_whale(r)
		&"monster":
			ok = _start_monster(r)
	if not ok:
		return false
	kind = k
	count += 1
	event_started.emit(k, String(ANNOUNCE.get(k, "")))
	return true


## Termina ya el evento en curso (lo saca).
func stop_current() -> void:
	if current:
		_end_current()
	if monster:
		monster.keep = false
		monster.retire()
		_end_monster()


func _end_current() -> void:
	var k := kind
	if current:
		current.queue_free()
	current = null
	kind = &""
	_timer = _rng.randf_range(GAP.x, GAP.y)
	event_ended.emit(k)


## A quién se le aparecen: el primer jugador (si no hay, el primero que haya).
func _target() -> Rider:
	for r in session.racers:
		if r.is_human:
			return r
	return session.racers[0] if not session.racers.is_empty() else null


## true si el camino de `a` a `b` pasa a más de `margin` m de la isla.
func _clear_of_island(a: Vector2, b: Vector2, margin: float) -> bool:
	if _world == null:
		return true
	var c := Vector2(_world.global_position.x, _world.global_position.z)
	var q := Geometry2D.get_closest_point_to_segment(c, a, b)
	return q.distance_to(c) > _world.island_radius + TrickWorld.WOBBLE + margin


## Deja `slots` lugares libres para olas (las que nadie ve salen primero).
## Devuelve false si todavía no los hay (se van desvaneciendo).
func _room_for_swells(slots: int) -> bool:
	var waves := session.waves
	for i in slots:
		if _water.swells.size() + slots <= Water.MAX_SWELLS:
			return true
		if waves:
			waves._free_slot()
	return _water.swells.size() + slots <= Water.MAX_SWELLS


## Hacia dónde va `r` (vista de arriba).
func _heading_of(r: Rider) -> Vector2:
	var f := r.forward()
	var v := Vector2(f.x, f.z)
	return v.normalized() if v.length() > 0.01 else Vector2.DOWN


# ---------------------------------------------------------------- el crucero

func _start_ship(r: Rider) -> bool:
	if not _room_for_swells(2):
		return false
	var p := Vector2(r.position.x, r.position.z)
	var f := _heading_of(r)
	var first := 1.0 if _rng.randf() < 0.5 else -1.0
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4, PI]:
		var ahead := f.rotated(turn)
		for side: float in [first, -first]:
			# Cruza de un costado al otro por delante del surfista.
			var dir := Vector2(-ahead.y, ahead.x) * side
			var from := p + ahead * SHIP_AHEAD - dir * SHIP_BEFORE
			if not _clear_of_island(from, from + dir * CruiseShip.TRAVEL, SHIP_MARGIN):
				continue
			var ship := CruiseShip.new()
			ship.name = "CruiseShip"
			ship.session = session
			ship.water = _water
			add_child(ship)
			ship.launch(from, dir)
			ship.crashed.connect(func(who: Rider) -> void: message.emit(who, "¡Chocaste el crucero!"))
			current = ship
			return true
	return false


# ---------------------------------------------------------------- la ballena

func _start_whale(r: Rider) -> bool:
	var p := Vector2(r.position.x, r.position.z)
	var f := _heading_of(r)
	var first := 1.0 if _rng.randf() < 0.5 else -1.0
	for turn: float in [0.0, 0.6, -0.6, 1.3, -1.3, PI]:
		var dir := f.rotated(turn)
		for side: float in [first, -first]:
			var from := p + dir * WHALE_AHEAD + Vector2(-dir.y, dir.x) * side * WHALE_SIDE
			var to := from + dir * Whale.RIDE_SPEED * (Whale.SWIM_TIME + Whale.DIVE_TIME)
			if not _clear_of_island(from, to, WHALE_MARGIN):
				continue
			var whale := Whale.new()
			whale.name = "Whale"
			whale.session = session
			whale.water = _water
			add_child(whale)
			whale.launch(from, dir)
			whale.mounted.connect(func(who: Rider) -> void:
				message.emit(who, "¡Sobre la ballena! Equilibrio (A: saltar)"))
			whale.spouted.connect(func(who: Rider) -> void: message.emit(who, "¡El chorro te lanza!"))
			whale.slapped.connect(func(wave: Swell) -> void:
				if wave:
					message.emit(null, "¡Coletazo! Ola gigante"))
			current = whale
			return true
	return false


# ---------------------------------------------------------------- la ola monstruo

func _start_monster(r: Rider) -> bool:
	if not _room_for_swells(1):
		return false
	var p := Vector2(r.position.x, r.position.z)
	var f := _heading_of(r)
	for turn: float in [0.0, 0.6, -0.6, 1.3, -1.3, PI, 2.2, -2.2]:
		var ahead := f.rotated(turn)
		var center := p + ahead * MONSTER_AHEAD
		# Viene hacia el surfista (un poco cruzada).
		var dir := (-ahead).rotated(_rng.randf_range(-0.25, 0.25))
		var perp := Vector2(-dir.y, dir.x)
		var end := center + dir * MONSTER_SPEED * MONSTER_LIFE
		if not _clear_of_island(center - perp * MONSTER_HALF, center + perp * MONSTER_HALF, MONSTER_MARGIN):
			continue
		if not _clear_of_island(center, end, MONSTER_MARGIN * 0.5):
			continue
		var s := Swell.new()
		s.match_drawn = true
		s.keep = true
		s.no_tricks = true
		s.center = center
		s.direction = dir
		s.speed = MONSTER_SPEED
		s.max_amplitude = MONSTER_AMP
		s.width = MONSTER_AMP * 1.7
		s.half_length = MONSTER_HALF
		s.edge = 18.0
		s.lifetime = MONSTER_LIFE
		s.grow_time = 4.5
		s.fade_time = 5.0
		_water.add_swell(s)
		monster = s
		_monster_pending.clear()
		_monster_done.clear()
		_was_grounded.clear()
		return true
	return false


## true si `r` está arriba de la ola monstruo (cerca de la cresta).
func on_monster(r: Rider) -> bool:
	if monster == null or monster.amplitude < MONSTER_AMP * 0.5:
		return false
	return monster.height_at(Vector2(r.position.x, r.position.z)) > monster.amplitude * 0.55


func _update_monster() -> void:
	if monster == null:
		return
	if monster.is_dead() or not _water.swells.has(monster):
		_end_monster()
		return
	for r in session.racers:
		var was := bool(_was_grounded.get(r, true))
		_was_grounded[r] = r.grounded
		# Despegó desde la cresta, en un salto de los que dejan hacer trucos.
		if was and not r.grounded and r.can_trick and not _monster_done.has(r) and on_monster(r):
			_monster_pending[r] = true
		if not _monster_pending.has(r):
			continue
		if r.is_fallen():
			_monster_pending.erase(r)
		elif r.grounded:
			_monster_pending.erase(r)
			_monster_done[r] = true
			session.award_trucazo(r, &"monster", "¡Domaste la ola monstruo!", MONSTER_POINTS)


func _end_monster() -> void:
	if monster:
		monster.keep = false
	monster = null
	kind = &""
	_timer = _rng.randf_range(GAP.x, GAP.y)
	event_ended.emit(&"monster")


# ---------------------------------------------------------------- el HUD

## Nombre del evento en curso (para la flecha; "" si no hay).
func label() -> String:
	return String(LABELS.get(kind, ""))


## A dónde apunta la flecha del HUD de `r` (null si no hay nada que señalar).
func pointer_target(r: Rider) -> Variant:
	if current is CruiseShip:
		return (current as CruiseShip).point_near(r.position)
	if current is Whale:
		var w := current as Whale
		if w.stage == Whale.Stage.DIVING or w.stage == Whale.Stage.GONE or w.used.has(r):
			return null
		return w.point_near(r.position)
	if monster and not _monster_done.has(r):
		var p := Vector2(r.position.x, r.position.z)
		var along := clampf(monster.local_coords(p).y, -monster.half_length + monster.edge, monster.half_length - monster.edge)
		var c := monster.center + Vector2(-monster.direction.y, monster.direction.x) * along \
				+ monster.direction * monster.crest_u()
		return Vector3(c.x, monster.amplitude, c.y)
	return null
