class_name OnlineClient
extends Node
## La compu en el online: se conecta al servidor (ver OnlineConfig y
## server/src/hub.js, que tiene la lista de mensajes), arma salas o se une a
## una, y manda y recibe los mensajes de la partida.
##
## Hay una sola para todo el juego (ver `shared`): vive en la raíz del árbol,
## así sigue conectada al pasar del menú a la carrera y de vuelta.
##
## La sala (`room`) es lo que manda el servidor: {code, host, open, max,
## started, info, ver, members: [{id, name, data}]}. Cada uno es un número
## (`my_id`); `data` de cada uno lleva su surfista.

signal status_changed
## Llegó la lista de salas abiertas: [{code, host, people, max, info, ver}].
signal rooms_listed(rooms: Array)
## Cambió la sala (alguien entró, salió o cambió algo). {} = ya no hay sala.
signal room_changed(room: Dictionary)
## Se fue alguien de la sala.
signal member_left(id: int)
## La sala se terminó: "host_left" (se fue quien la armó) o "offline" (se
## cortó la conexión).
signal room_closed(why: String)
## El servidor no pudo hacer lo pedido (ver ERROR_TEXTS).
signal failed(what: String)
## Un mensaje de otro de la sala.
signal message(from: int, data: Dictionary)

enum Status { OFFLINE, CONNECTING, ONLINE }

## Cada cuánto se avisa que se sigue ahí (s): si no, la conexión se cae sola.
const PING_EVERY := 15.0
## Si en este tiempo (s) no termina de conectarse, se rinde.
const CONNECT_TIMEOUT := 10.0
const NAME_MAX := 14

const ERROR_TEXTS := {
	"no_room": "No hay ninguna partida con ese código.",
	"full": "Esa partida ya está llena.",
	"started": "Esa partida ya empezó: esperá a que termine.",
	"version": "Esa partida es de otra versión del juego: recarguen la página los dos.",
	"not_host": "Eso lo puede hacer solo quien armó la partida.",
	"busy": "El servidor está lleno: probá en un rato.",
	"bad": "El servidor no entendió el pedido.",
	"offline": "Se cortó la conexión con el servidor.",
	"no_server": "El online todavía no está listo: falta el servidor (ver ONLINE.md).",
	"timeout": "No se pudo conectar con el servidor.",
}

var status: Status = Status.OFFLINE
var my_id: int = 0
var room: Dictionary = {}
## Lo último que salió mal ("" si nada): una clave de ERROR_TEXTS.
var last_error: String = ""
## El nombre con el que se presenta.
var player_name: String = "Surfista"
## La versión del juego (las salas son solo entre compus de la misma).
var version: int = BuildInfo.BUILD
## La conexión (WebSocketLink; en los tests, una de mentira).
var link: NetLink
## Para los tests: la conexión que se usa al conectarse (si no, WebSocketLink).
var make_link: Callable

var _outbox: Array[Dictionary] = []
var _ping: float = 0.0
var _waited: float = 0.0


## La de todo el juego (la crea la primera vez).
static func shared(tree: SceneTree) -> OnlineClient:
	var node := tree.root.get_node_or_null("Online") as OnlineClient
	if node == null:
		node = OnlineClient.new()
		node.name = "Online"
		tree.root.add_child.call_deferred(node)
	return node


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# ---------------------------------------------------------------- conexión

## Se conecta (si no lo está). false si no hay adónde (ver OnlineConfig).
func go_online(url: String = "") -> bool:
	if status != Status.OFFLINE:
		return true
	if url == "":
		url = OnlineConfig.server_url()
	if url == "" and not make_link.is_valid():
		_fail("no_server")
		return false
	link = make_link.call() if make_link.is_valid() else WebSocketLink.new()
	if link.open(url) != OK:
		link = null
		_fail("timeout")
		return false
	last_error = ""
	_waited = 0.0
	_set_status(Status.CONNECTING)
	_outbox.clear()
	_send_now({"t": "hello", "name": player_name, "ver": version})
	return true


func go_offline() -> void:
	if link:
		link.close()
	link = null
	_outbox.clear()
	var had_room := not room.is_empty()
	room = {}
	my_id = 0
	_set_status(Status.OFFLINE)
	if had_room:
		room_changed.emit(room)


func is_online() -> bool:
	return status == Status.ONLINE


func _set_status(s: Status) -> void:
	if s == status:
		return
	status = s
	status_changed.emit()


func _fail(what: String) -> void:
	last_error = what
	failed.emit(what)


## Un texto para mostrar de lo que salió mal.
static func error_text(what: String) -> String:
	return String(ERROR_TEXTS.get(what, "Algo salió mal (%s)." % what))


# ---------------------------------------------------------------- pedidos

func set_player_name(new_name: String) -> void:
	player_name = clean_name(new_name)
	if status != Status.OFFLINE:
		_send({"t": "name", "name": player_name})


func list_rooms() -> void:
	_send({"t": "list"})


## Arma una sala (abierta: aparece en la lista; si no, solo con el código).
func host_room(open: bool, max_people: int, info: Dictionary, data: Dictionary) -> void:
	_send({"t": "host", "open": open, "max": max_people, "info": info, "data": data})


func join_room(code: String, data: Dictionary) -> void:
	_send({"t": "join", "code": code, "data": data})


func leave_room() -> void:
	if room.is_empty():
		return
	_send({"t": "leave"})
	room = {}
	room_changed.emit(room)


## Cambia la sala (solo quien la armó): open, max, info, started.
func update_room(fields: Dictionary) -> void:
	var m := fields.duplicate()
	m["t"] = "room"
	_send(m)


## Cambia lo suyo en la sala (el surfista).
func set_my_data(data: Dictionary) -> void:
	_send({"t": "me", "data": data})


## Le manda `data` a uno de la sala (`to` = 0: a todos los demás).
func send_to(to: int, data: Dictionary) -> void:
	_send({"t": "send", "to": to, "d": data})


func send_all(data: Dictionary) -> void:
	send_to(0, data)


# ---------------------------------------------------------------- la sala

func in_room() -> bool:
	return not room.is_empty()


func is_host() -> bool:
	return in_room() and int(room.get("host", 0)) == my_id and my_id != 0


func room_code() -> String:
	return str(room.get("code", ""))


## Los de la sala, en el orden en que entraron (el primero armó la sala).
func members() -> Array:
	return room.get("members", [])


func member(id: int) -> Dictionary:
	for m: Dictionary in members():
		if int(m.get("id", 0)) == id:
			return m
	return {}


func member_name(id: int) -> String:
	return str(member(id).get("name", "?"))


## El nombre como lo ve el servidor: sin espacios de más, solo letras que
## tiene la fuente del juego (Latin-1) y no muy largo.
static func clean_name(text: String) -> String:
	var out := ""
	for ch in text.strip_edges():
		var c := ch.unicode_at(0)
		if c < 32 or (c >= 127 and c < 160) or c > 255:
			continue
		if ch == " " and out.ends_with(" "):
			continue
		out += ch
	out = out.strip_edges().substr(0, NAME_MAX).strip_edges()
	return out if out != "" else "Surfista"


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	# En la web, en una partida online el juego sigue con la pestaña escondida
	# (ver BackgroundPlay). Solo la conexión de todo el juego (no las de los tests).
	if name == "Online":
		BackgroundPlay.update(in_room(), delta)
	if link == null:
		return
	for m in link.poll():
		_handle(m)
	if link == null:
		return
	var now := link.status()
	match status:
		Status.CONNECTING:
			_waited += delta
			if now == NetLink.Status.OPEN:
				_flush()
			elif now == NetLink.Status.CLOSED or _waited > CONNECT_TIMEOUT:
				go_offline()
				_fail("timeout")
		Status.ONLINE:
			if now == NetLink.Status.CLOSED:
				_lost()
				return
			_ping += delta
			if _ping >= PING_EVERY:
				_ping = 0.0
				_send_now({"t": "ping"})


## Se cortó la conexión: se avisa y se queda afuera.
func _lost() -> void:
	var had_room := in_room()
	go_offline()
	_fail("offline")
	if had_room:
		room_closed.emit("offline")


func _handle(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"welcome":
			my_id = int(m.get("id", 0))
			_set_status(Status.ONLINE)
			_flush()
		"rooms":
			rooms_listed.emit(m.get("rooms", []))
		"room":
			var r: Variant = m.get("room")
			if r is Dictionary:
				room = _ints(r)
				room_changed.emit(room)
		"left":
			member_left.emit(int(m.get("id", 0)))
		"closed":
			room = {}
			room_changed.emit(room)
			room_closed.emit(str(m.get("why", "")))
		"error":
			_fail(str(m.get("what", "bad")))
		"msg":
			var d: Variant = m.get("d")
			if d is Dictionary:
				message.emit(int(m.get("from", 0)), d)


## Los números que llegan en JSON son float: los que son números de compu
## (host, id) vuelven a ser int.
static func _ints(r: Dictionary) -> Dictionary:
	var out := r.duplicate(true)
	out["host"] = int(out.get("host", 0))
	out["max"] = int(out.get("max", 0))
	out["ver"] = int(out.get("ver", 0))
	out["code"] = str(out.get("code", ""))
	var list: Array = []
	for mem: Variant in out.get("members", []):
		if mem is Dictionary:
			var d := (mem as Dictionary).duplicate()
			d["id"] = int(d.get("id", 0))
			list.append(d)
	out["members"] = list
	return out


func _send(m: Dictionary) -> void:
	if status == Status.ONLINE:
		_send_now(m)
	elif status == Status.CONNECTING:
		_outbox.append(m)


func _send_now(m: Dictionary) -> void:
	if link == null:
		return
	if link.status() == NetLink.Status.OPEN:
		link.send(m)
	elif m.get("t") == "hello":
		_outbox.push_front(m)
	else:
		_outbox.append(m)


## Manda lo que quedó esperando (el hello primero, después el resto cuando
## el servidor ya contestó).
func _flush() -> void:
	if link == null or link.status() != NetLink.Status.OPEN:
		return
	var keep: Array[Dictionary] = []
	for m in _outbox:
		if m.get("t") == "hello" or status == Status.ONLINE:
			link.send(m)
		else:
			keep.append(m)
	_outbox = keep
