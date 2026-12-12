class_name NetRace
extends Node
## Online: la carrera entre compus (ver ONLINE.md). Lo arma RaceManager
## cuando la carrera es online.
##
## Cada compu simula lo suyo (su surfista; la que armó la partida, además, los
## bots) y les manda a las demás dónde está cada uno, SEND_RATE veces por
## segundo. Los de otras compus se ven como dicen ellas (ver NetPuppet). Lo que
## le pasa a uno por culpa de otro lo resuelve la compu de la víctima: si acá
## alguien derrapa encima de uno de otra compu, se le avisa a esa ("hit") y
## ella lo tira. La llegada de cada uno la avisa su compu, con su tiempo
## ("fin"). Así nadie tiene que esperar a nadie para moverse.
##
## La largada: cada compu avisa que ya cargó la carrera ("ready") y quien
## armó la partida da la largada ("go") cuando están todas (o pasado
## READY_TIMEOUT); recién ahí empieza la cuenta regresiva. A cada "ready" le
## contesta enseguida ("echo"): así cada compu sabe cuánto tarda en llegarle
## un mensaje, y al recibir la largada adelanta su cuenta eso mismo (si no,
## su reloj de carrera iría atrasado y en una llegada pareja perdería). El mar es el de la
## contrarreloj (FixedSea), que depende solo del reloj de la carrera: con la
## misma largada, las mismas olas en todas.
##
## Los mensajes (ver OnlineClient.send_to), cada uno con su tipo en "k":
##   ready {t}                    a quien armó la partida (t: la hora de esa compu)
##   echo  {t}                    la respuesta (el mismo t)
##   go    {}                     de quien armó la partida a todos
##   s     {t, r: [foto, ...]}    dónde está cada uno de esta compu (NetPuppet.snapshot)
##   hit   {i}                    a la compu del surfista `i`: lo tiraron
##   fin   {i, time}              el surfista `i` llegó en `time`
##   pause {}                     esta compu puso la pausa: se pausa en todas
##   resume {}                    esta compu sacó la pausa: sigue en todas
##   start {cfg}                  quien armó la partida largó otra (ver OnlineMenu)
##
## La pausa es de todos: la pone cualquiera y la saca cualquiera (ver
## PauseMenu). Si se va quien la puso, se saca sola.

## Fotos por segundo de los surfistas de esta compu.
const SEND_RATE := 15.0
## Lo más que se espera a que carguen todos (s).
const READY_TIMEOUT := 15.0
## Cada cuánto se repite el "ya cargué" hasta la largada (s).
const READY_REPEAT := 1.0
## Cuánto se ve el aviso de que se cortó todo antes de volver al menú (s).
const CLOSED_WAIT := 4.0
## Lo más que se adelanta la cuenta al largar (s): con más, algo anda mal.
const MAX_CATCH_UP := 0.5
## Altura del nombre sobre la cabeza de los de otras compus (m).
const TAG_HEIGHT := 2.6

var race: RaceManager
var client: OnlineClient
var my_id: int = 0
var host_id: int = 0
## Ya se dio la largada (arrancó la cuenta regresiva).
var started: bool = false
## Se cortó la partida (se fue quien la armó o se cortó la conexión).
var closed: bool = false

## Los de esta compu (se mandan) y de qué compu es cada uno.
var _mine: Array[Rider] = []
var _owner: Dictionary = {}
var _ready_from: Dictionary = {}
var _wait: float = 0.0
var _send_timer: float = 0.0
var _ready_timer: float = 0.0
var _closed_timer: float = -1.0
var _tags: Dictionary = {}
## Cuánto tarda en llegar un mensaje de quien armó la partida (s; -1: no se sabe).
var latency: float = -1.0
## Quién puso la pausa (0: nadie).
var paused_by: int = 0


func setup(r: RaceManager) -> void:
	race = r
	var config := race.config
	client = config.net_client if config.net_client else OnlineClient.shared(race.get_tree())
	my_id = config.my_id
	host_id = config.host_id
	for i in race.racers.size():
		var rider := race.racers[i]
		var slot := config.slots[i]
		_owner[rider] = slot.net_owner
		if rider.net:
			rider.net.on_hit = _send_hit.bind(i)
			if rider.remote_person:
				_add_tag(rider)
		else:
			_mine.append(rider)
	client.message.connect(_on_message)
	client.member_left.connect(_on_left)
	client.room_closed.connect(_on_closed)
	# (Cuando ya están las pantallas: se arman después de la carrera.)
	_show.call_deferred(_waiting_text(), 30.0)


func _exit_tree() -> void:
	if client == null:
		return
	if client.message.is_connected(_on_message):
		client.message.disconnect(_on_message)
	if client.member_left.is_connected(_on_left):
		client.member_left.disconnect(_on_left)
	if client.room_closed.is_connected(_on_closed):
		client.room_closed.disconnect(_on_closed)


func is_host() -> bool:
	return my_id == host_id


## Las compus de la carrera (sin repetir; con esta).
func peers() -> Array[int]:
	var out: Array[int] = []
	for slot in race.config.slots:
		if slot.net_owner != 0 and not slot.net_owner in out:
			out.append(slot.net_owner)
	return out


func _waiting_text() -> String:
	return "Esperando a los demás..." if race.config.slots.size() > _mine.size() else ""


func _physics_process(delta: float) -> void:
	if _closed_timer >= 0.0:
		_closed_timer -= delta
		if _closed_timer < 0.0:
			race.back_to_menu()
		return
	if not started:
		_wait += delta
		if is_host():
			if _everyone_ready() or _wait > READY_TIMEOUT:
				client.send_all({"k": "go"})
				_go()
		else:
			_ready_timer -= delta
			if _ready_timer <= 0.0:
				_ready_timer = READY_REPEAT
				client.send_to(host_id, {"k": "ready", "t": NetPuppet.now()})
		return
	_send_timer -= delta
	if _send_timer <= 0.0:
		_send_timer += 1.0 / SEND_RATE
		if _send_timer < 0.0:
			_send_timer = 0.0
		_send_snapshots()


func _everyone_ready() -> bool:
	for peer in peers():
		if peer != my_id and not _ready_from.has(peer) and not _left(peer):
			return false
	return true


func _left(peer: int) -> bool:
	for r: Rider in _owner:
		if int(_owner[r]) == peer and r.net and not r.net.gone:
			return false
	return peer != my_id


## La largada: empieza la cuenta regresiva.
func _go() -> void:
	if started:
		return
	started = true
	_show("", 0.0)
	# La largada salió hace un ratito (lo que tardó en llegar): la cuenta va
	# adelantada eso mismo.
	if not is_host() and latency > 0.0:
		race.catch_up(minf(latency, MAX_CATCH_UP))


func _send_snapshots() -> void:
	if _mine.is_empty():
		return
	var list := []
	for r in _mine:
		list.append(NetPuppet.snapshot(race.racers.find(r), r))
	client.send_all({"k": "s", "t": NetPuppet.now(), "r": list})


## Acá alguien tiró al surfista `index`, que maneja otra compu: que lo tire ella.
func _send_hit(index: int) -> void:
	var rider := race.racers[index]
	var owner := int(_owner.get(rider, 0))
	if owner != 0 and owner != my_id:
		client.send_to(owner, {"k": "hit", "i": index})


## La pausa se puso (o se sacó) en esta compu: que se ponga (o se saque) en
## todas.
func send_pause(paused: bool) -> void:
	paused_by = my_id if paused else 0
	client.send_all({"k": "pause" if paused else "resume"})


## Llegó uno de esta compu: que lo sepan las demás.
func send_finish(rider: Rider, time: float) -> void:
	var index := race.racers.find(rider)
	if index >= 0:
		client.send_all({"k": "fin", "i": index, "time": time})


func _rider_of(d: Dictionary, from: int) -> Rider:
	var index := int(d.get("i", -1))
	if index < 0 or index >= race.racers.size():
		return null
	var rider := race.racers[index]
	return rider if int(_owner.get(rider, 0)) == from else null


func _on_message(from: int, d: Dictionary) -> void:
	match str(d.get("k", "")):
		"s":
			var t := float(d.get("t", 0.0))
			var list: Variant = d.get("r", [])
			if not list is Array:
				return
			for snap: Variant in list:
				if not snap is Array or (snap as Array).is_empty():
					continue
				var index := int(snap[0])
				if index < 0 or index >= race.racers.size():
					continue
				var rider := race.racers[index]
				if rider.net and int(_owner.get(rider, 0)) == from:
					rider.net.push(t, snap)
		"ready":
			_ready_from[from] = true
			client.send_to(from, {"k": "echo", "t": d.get("t", 0.0)})
		"echo":
			# La mitad de la ida y vuelta (la más corta que se vio).
			var half := maxf(NetPuppet.now() - float(d.get("t", 0.0)), 0.0) * 0.5
			latency = half if latency < 0.0 else minf(latency, half)
		"go":
			if from == host_id:
				_go()
		"hit":
			var index := int(d.get("i", -1))
			if index < 0 or index >= race.racers.size():
				return
			var victim := race.racers[index]
			if victim.net == null and _can_fall(victim):
				victim.fall()
		"pause":
			paused_by = from
			race.remote_pause(true, client.member_name(from))
		"resume":
			paused_by = 0
			race.remote_pause(false)
		"fin":
			var rider := _rider_of(d, from)
			if rider:
				race.net_finish(rider, float(d.get("time", race.race_time)))
		"start":
			if from == host_id:
				var config := RaceConfig.from_net(d.get("cfg", {}), my_id)
				if config:
					NetRace.launch(race.get_tree(), config, race.config.net_client)


## Lo pueden tirar (como en el derrape: ver state_drifting).
static func _can_fall(r: Rider) -> bool:
	return not r.is_fallen() and r.grounded and not r.in_tube() and not r.parading and not r.sidelined \
		and not r.race_finished


## Se fue alguien: sus surfistas desaparecen y la carrera ya no lo espera.
func _on_left(id: int) -> void:
	var who := ""
	for r: Rider in _owner:
		if int(_owner[r]) != id or r.net == null or r.net.gone:
			continue
		r.net.gone = true
		r.sidelined = true
		r.visible = false
		if r.remote_person:
			who = r.display_name
		var tag: Label3D = _tags.get(r)
		if tag:
			tag.visible = false
	if who != "":
		_message("%s se fue" % who)
	# Si la pausa la había puesto el que se fue, se saca.
	if paused_by == id:
		paused_by = 0
		race.remote_pause(false)
	race._check_all_done()


## Se terminó la partida (se fue quien la armó, o se cortó la conexión).
func _on_closed(why: String) -> void:
	if closed:
		return
	closed = true
	# En pausa no correría la espera para volver al menú.
	if paused_by != 0 or (race.pause_menu and race.pause_menu.is_open()):
		paused_by = 0
		race.remote_pause(false)
	var text := "Se cortó la conexión" if why == "offline" else "Se fue quien armó la partida"
	_show(text, CLOSED_WAIT + 1.0)
	_closed_timer = CLOSED_WAIT


# ---------------------------------------------------------------- lo que se ve

## El nombre arriba de la cabeza de los que juegan en otras compus.
func _add_tag(rider: Rider) -> void:
	var tag := Label3D.new()
	tag.name = "NameTag"
	tag.text = rider.display_name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true
	tag.pixel_size = 0.0009
	tag.font_size = 30
	tag.outline_size = 9
	tag.modulate = Color.WHITE
	tag.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
	tag.position = Vector3(0.0, TAG_HEIGHT, 0.0)
	rider.add_child(tag)
	_tags[rider] = tag


func _huds() -> Array:
	var views := race.get_parent().get_node_or_null("Views") as SplitScreen if race.get_parent() else null
	return views.huds if views else []


func _show(text: String, seconds: float) -> void:
	for hud: Hud in _huds():
		hud.show_center(text, Color.WHITE, seconds)


func _message(text: String) -> void:
	for hud: Hud in _huds():
		hud.show_message(text, Color.WHITE)


# ---------------------------------------------------------------- largar

## Abre la carrera online `config` (desde el menú o desde los resultados de
## la anterior). `client` solo para los tests (si no, la de todo el juego).
static func launch(tree: SceneTree, config: RaceConfig, client: OnlineClient = null) -> void:
	config.net_client = client
	CharacterSelect.open_online = false
	GameSession.launch(tree, CharacterSelect.RACE_SCENE, config, null, true)
