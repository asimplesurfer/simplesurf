class_name SumoBot
extends BaseController
## Bot del modo sumo (ver SumoMatch). Es un controlador propio: no comparte
## nada con el bot de carrera (AIController) más que los controles (los dos
## devuelven un RiderInput, los mismos botones que aprieta una persona). Tocar
## uno no cambia al otro.
##
## Como una persona, solo usa lo que se ve: dónde está cada surfista, el corral
## y la roca. No toca posiciones ni velocidades.
##
## Qué hace, por prioridad:
##   1. Caído: spamea para levantarse (y rema hacia el centro).
##   2. No chocar la roca del medio (si hay).
##   3. No irse contra la soga: si va a tocarla enseguida, dobla hacia adentro
##      (y afloja si no le da el giro). Si lo vienen empujando, contravolantea.
##   4. Saltar la cortina de un derrape que le tiran adelante.
##   5. Derrapar si tiene a alguien justo atrás.
##   6. Atacar: elige a quién (al caído, al que está cerca de la soga, al que
##      le queda de frente para empujarlo hacia afuera), le apunta y, si lo
##      tiene servido, le tira el turbo.
##   7. Si no hay a quién, da vueltas por el medio del corral.
## Qué tan bien lo hace depende del nivel (ver SKILLS).

## Lo que cambia con la dificultad elegida en el menú (Fácil .. Imposible).
## think: cada cuánto vuelve a decidir (s). noise: cuánto le erra al apuntar
## (rad). attack: probabilidad de ir a buscar a alguien (si no, pasea un rato).
## caution: metros que le gusta dejar hasta la soga. drift / hop / turbo:
## probabilidad de derrapar al de atrás, de saltar una cortina y de usar el
## turbo cuando conviene. mash: pulsaciones por segundo para levantarse.
const SKILLS: Array[Dictionary] = [
	{"think": 0.35, "noise": 0.35, "attack": 0.45, "caution": 3.0, "drift": 0.15, "hop": 0.1, "turbo": 0.2, "mash": 4.5},
	{"think": 0.22, "noise": 0.2, "attack": 0.7, "caution": 4.5, "drift": 0.4, "hop": 0.3, "turbo": 0.5, "mash": 6.0},
	{"think": 0.12, "noise": 0.1, "attack": 0.9, "caution": 5.5, "drift": 0.7, "hop": 0.6, "turbo": 0.8, "mash": 7.5},
	{"think": 0.08, "noise": 0.05, "attack": 1.0, "caution": 6.0, "drift": 0.85, "hop": 0.8, "turbo": 0.9, "mash": 8.5},
	{"think": 0.05, "noise": 0.02, "attack": 1.0, "caution": 6.5, "drift": 0.95, "hop": 0.95, "turbo": 1.0, "mash": 9.0},
]
## Segundos de margen hasta la soga con los que ya dobla hacia adentro.
const EDGE_TIME := 0.9
## Y con los que además afloja (no le da el giro).
const EDGE_BRAKE_TIME := 0.45
## Lugar que deja al rodear la roca (m, además de su radio).
const ROCK_CLEAR := 3.0
## Segundos hasta la roca con los que la esquiva.
const ROCK_TIME := 1.4
## Cuánto se queda con el mismo rival antes de volver a elegir (s).
const TARGET_HOLD := 1.2
## Cuánto pasea cuando decide no atacar (s).
const WANDER_TIME := 2.0
## Hasta dónde le tira el turbo a un rival que tiene servido (m).
const TURBO_RANGE := 16.0
## Cuánto mantiene el derrape (s).
const DRIFT_HOLD := 0.6
## Por dónde pasea: a esta parte del radio del corral.
const ORBIT := 0.45

## Nivel (0 Fácil .. 4 Imposible): su lugar en SKILLS.
var level: int = 1
## La dificultad elegida para este bot en el menú (de ahí sale el nivel).
var difficulty: AIDifficulty:
	set(value):
		difficulty = value
		if value:
			var at := AIDifficulty.NAMES.find(value.display_name)
			level = clampi(at if at >= 0 else 1, 0, SKILLS.size() - 1)

var rider: Rider
var sumo: SumoMatch
## Lo que está haciendo (para los tests y para mirarlo): "fallen", "rock",
## "edge", "pushed", "attack", "wander".
var doing: String = ""
## A quién va a buscar (null: a nadie).
var target: Rider = null

var _rng := RandomNumberGenerator.new()
var _think: float = 0.0
var _aim := Vector3.ZERO
var _noise: float = 0.0
var _target_time: float = 0.0
var _wander: float = 0.0
## Para qué lado pasea (1 / -1).
var _orbit_dir: float = 1.0
var _drift: float = 0.0
var _mash_timer: float = 0.0
## Derrapes ajenos que ya decidió saltar o no (id del que derrapa -> bool).
var _hop_choice: Dictionary = {}
var _hop_done: Dictionary = {}


func _ready() -> void:
	rider = get_parent() as Rider
	_rng.randomize()
	_orbit_dir = 1.0 if _rng.randf() < 0.5 else -1.0
	sumo = GameSession.find_in_scene(self, "sumo_match") as SumoMatch


func skill(key: String) -> float:
	return float(SKILLS[level][key])


func get_input(delta: float) -> RiderInput:
	var input := RiderInput.new()
	if rider == null or sumo == null or rider.controls_locked:
		return input
	if rider.is_fallen():
		doing = "fallen"
		return _recover(delta, input)
	_mash_timer = 0.0
	input.throttle = 1.0
	_think -= delta
	if _think <= 0.0:
		_think = skill("think")
		_decide()
	input.steer = _steer_to(_aim)
	_watch_edge(input)
	_dodge_drifts(input)
	# Derrape (para voltear al de atrás).
	if _drift > 0.0:
		_drift -= delta
		input.drift = true
	# Turbo: con el rival servido adelante.
	if doing == "attack" and _turbo_now(input):
		input.turbo_pressed = true
		input.turbo = true
	return input


# ---------------------------------------------------------------- caído

## Spamea para levantarse (a su ritmo) y, ya arriba de la tabla, rema hacia el
## centro del corral.
func _recover(delta: float, input: RiderInput) -> RiderInput:
	_mash_timer -= delta
	if _mash_timer <= 0.0:
		_mash_timer = 1.0 / (skill("mash") * _rng.randf_range(0.8, 1.0))
		input.mash_presses = 1
	if rider.recovery_stage == Rider.RecoveryStage.PRONE:
		input.steer = _steer_to(sumo.center)
		input.paddle = 1.0
	return input


# ---------------------------------------------------------------- decidir

## Elige adónde va: esquivar la roca, volver del borde, atacar o pasear.
func _decide() -> void:
	_noise = _rng.randf_range(-1.0, 1.0) * skill("noise")
	_target_time -= skill("think")
	_wander -= skill("think")
	var here := rider.position
	# Lo vienen empujando hacia afuera: contravolantea hacia el centro.
	var out := _out_dir(here)
	if rider.shove.dot(out) > 1.0:
		doing = "pushed"
		target = null
		_aim = sumo.center
		return
	# Muy cerca de la soga: primero, volver.
	var caution := skill("caution") if not sumo.sudden_death else maxf(skill("caution"), sumo.radius * 0.45)
	if sumo.room_at(here) < caution * 0.5:
		doing = "edge"
		_aim = _around_rock(here, sumo.center - out * _orbit_radius() * 0.3)
		return
	_maybe_drift()
	if _wander > 0.0:
		doing = "wander"
		target = null
		_aim = _orbit_point(here)
		return
	if target == null or _target_time <= 0.0 or not _valid(target):
		target = _pick_target()
		_target_time = TARGET_HOLD
		if target == null or _rng.randf() > skill("attack"):
			target = null
			_wander = WANDER_TIME
			doing = "wander"
			_aim = _orbit_point(here)
			return
	doing = "attack"
	_aim = _around_rock(here, _attack_point(target))


func _valid(v: Rider) -> bool:
	return is_instance_valid(v) and sumo.is_alive(v) and not v.sidelined


## A quién conviene ir a buscar: al caído (para rematarlo), al que está cerca
## de la soga, al que tiene cerca y al que le queda de frente para empujarlo
## hacia afuera. null si no hay nadie que valga la pena.
func _pick_target() -> Rider:
	var best: Rider = null
	var best_score := -INF
	var here := rider.position
	for v in sumo.alive:
		if v == rider or not _valid(v):
			continue
		var to := v.position - here
		to.y = 0.0
		var dist := to.length()
		if dist < 0.01:
			continue
		# 1: lo empujaría derecho hacia afuera. -1: hacia el centro.
		var align := (to / dist).dot(_out_dir(v.position))
		var room := sumo.room_at(v.position)
		var score := -dist - 1.2 * room + 8.0 * align
		if v.is_fallen():
			score += 12.0
		# De espaldas a la soga y con el otro lejos de ella: no sirve de nada.
		if align < -0.3 and room > 8.0 and not v.is_fallen():
			score -= 20.0
		if score > best_score:
			best_score = score
			best = v
	return best


## Adónde apuntar para chocar a `v`: adonde va a estar cuando llegue, apenas
## del lado del centro (así el choque lo manda hacia afuera).
func _attack_point(v: Rider) -> Vector3:
	var to := v.position - rider.position
	to.y = 0.0
	var t := to.length() / maxf(rider.speed, 6.0)
	var at := v.position
	if not v.is_fallen():
		at += v.forward() * v.speed * minf(t, 1.2) * 0.8
	at -= _out_dir(at) * 0.6
	# Nunca apunta más allá de la soga.
	var flat := at - sumo.center
	flat.y = 0.0
	var limit := maxf(sumo.radius - 2.0, 1.0)
	if flat.length() > limit:
		at = sumo.center + flat.normalized() * limit
	return at


# ---------------------------------------------------------------- manejar

## Volante hacia `point` (con el error de su nivel).
func _steer_to(point: Vector3) -> float:
	var to := point - rider.position
	var ahead := to.dot(rider.forward())
	var side := to.dot(rider.right())
	return clampf((atan2(side, ahead) + _noise) * 1.8, -1.0, 1.0)


## Si así como va toca la soga enseguida, dobla hacia adentro; si ya no le da
## el giro, además afloja (tira para atrás, como una persona).
func _watch_edge(input: RiderInput) -> void:
	if doing == "attack" and target and rider.position.distance_to(target.position) < 5.0 and not sumo.sudden_death:
		return
	var f := rider.forward()
	var p := rider.position - sumo.center
	var limit := sumo.radius - SumoMatch.EDGE_MARGIN
	var along := p.x * f.x + p.z * f.z
	var inside := limit * limit - (p.x * p.x + p.z * p.z)
	if inside <= 0.0:
		input.steer = _steer_to(sumo.center)
		return
	var reach := -along + sqrt(along * along + inside)
	var t := reach / maxf(rider.speed, 1.0)
	var margin := EDGE_TIME * (1.6 if sumo.sudden_death else 1.0)
	if t < margin:
		doing = "edge"
		# Hacia el centro, por el lado al que ya está girando.
		var side := signf(-p.dot(rider.right()))
		input.steer = side if side != 0.0 else _orbit_dir
		if t < EDGE_BRAKE_TIME * (2.0 if sumo.sudden_death else 1.0):
			input.throttle = -1.0
			input.drift = true


## La roca del medio: si el camino a `point` pasa por encima, apunta a un
## costado (rodeándola por el lado más corto).
func _around_rock(from: Vector3, point: Vector3) -> Vector3:
	var rock := sumo.rock
	if rock == null:
		return point
	var clear := rock.radius + ROCK_CLEAR
	var c := rock.position
	var seg := point - from
	seg.y = 0.0
	var length := seg.length()
	if length < 0.01:
		return point
	var dir := seg / length
	var to_c := c - from
	to_c.y = 0.0
	var along := clampf(to_c.dot(dir), 0.0, length)
	var closest := from + dir * along
	var off := closest - c
	off.y = 0.0
	if off.length() >= clear or along <= 0.0:
		return point
	var side := off.normalized() if off.length() > 0.05 else Vector3(-dir.z, 0.0, dir.x) * _orbit_dir
	return c + side * (clear + 1.5)


# ---------------------------------------------------------------- recursos

## Si tiene a alguien justo atrás (adentro de donde llega la cortina), derrapa.
func _maybe_drift() -> void:
	if _drift > 0.0 or rider.speed < rider.stats.drift_min_speed + 1.0:
		return
	var reach := rider.stats.drift_range
	var tan_cone := tan(deg_to_rad(rider.stats.drift_cone_half_angle))
	for v in sumo.alive:
		if v == rider or not _valid(v) or v.is_fallen() or not v.grounded:
			continue
		var rel := v.position - rider.position
		var back := rel.dot(-rider.forward())
		if back < 0.6 or back > reach:
			continue
		if absf(rel.dot(rider.right())) > 0.5 + back * tan_cone:
			continue
		if _rng.randf() < skill("drift"):
			_drift = DRIFT_HOLD
		return


## Un rival adelante derrapa y la cortina le va a llegar: salta (según su
## nivel; lo decide una vez por derrape).
func _dodge_drifts(input: RiderInput) -> void:
	if not rider.grounded:
		return
	for v in sumo.alive:
		if v == rider or not _valid(v):
			continue
		var id := v.get_instance_id()
		if v.drift_side == 0:
			_hop_choice.erase(id)
			_hop_done.erase(id)
			continue
		var rel := rider.position - v.position
		var back := rel.dot(-v.forward())
		if back < 0.0 or back > v.stats.drift_range + 2.5:
			continue
		if absf(rel.dot(v.right())) > 1.0 + back * tan(deg_to_rad(v.stats.drift_cone_half_angle)):
			continue
		if not _hop_choice.has(id):
			_hop_choice[id] = _rng.randf() < skill("hop")
		if _hop_choice[id] and not _hop_done.has(id):
			_hop_done[id] = true
			input.jump_pressed = true


## true si conviene el turbo ahora: tiene una carga, el rival está adelante y
## cerca, bien apuntado, y un empujón fuerte lo saca (está caído o cerca de la
## soga).
func _turbo_now(input: RiderInput) -> bool:
	if target == null or not _valid(target):
		return false
	if rider.turbo_time > 0.0 or rider.turbo_charges() < 1 or absf(input.steer) > 0.45:
		return false
	var to := target.position - rider.position
	to.y = 0.0
	var dist := to.length()
	if dist > TURBO_RANGE or dist < 2.0 or to.dot(rider.forward()) < 0.8 * dist:
		return false
	if not target.is_fallen() and sumo.room_at(target.position) > 12.0:
		return false
	if (to / dist).dot(_out_dir(target.position)) < 0.2:
		return false
	return _rng.randf() < skill("turbo") * 0.12


# ---------------------------------------------------------------- ayudas

## Hacia afuera del corral desde `p` (del centro hacia ahí).
func _out_dir(p: Vector3) -> Vector3:
	var flat := p - sumo.center
	flat.y = 0.0
	return flat.normalized() if flat.length() > 0.05 else rider.forward()


## Radio por el que pasea (lejos de la soga y de la roca).
func _orbit_radius() -> float:
	var r := sumo.radius * ORBIT
	if sumo.rock:
		r = maxf(r, sumo.rock.radius + ROCK_CLEAR + 2.0)
	return minf(r, maxf(sumo.radius - 3.0, 1.0))


## Un punto un poco más adelante en su vuelta de paseo.
func _orbit_point(here: Vector3) -> Vector3:
	var flat := here - sumo.center
	var a := atan2(flat.z, flat.x) + _orbit_dir * 0.7
	return sumo.center + Vector3(cos(a), 0.0, sin(a)) * _orbit_radius()
