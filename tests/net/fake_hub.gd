extends RefCounted
## Un servidor del online de mentira, para los tests: hace lo mismo que el de
## verdad (server/src/hub.js, con los mismos mensajes), pero adentro del
## juego. Cada "compu" es un OnlineClient con una FakeLink (ver `client`).
## Todo lo que pasa por acá va y vuelve como JSON, como por la red de verdad
## (los números llegan como float).

class FakeLink extends NetLink:
	var hub: RefCounted
	var id: int = 0
	var inbox: Array[Dictionary] = []
	var _status: Status = Status.CLOSED

	func open(_url: String) -> Error:
		_status = Status.OPEN
		id = hub.call("_connect", self)
		return OK

	func poll() -> Array[Dictionary]:
		var out := inbox
		inbox = []
		return out

	func send(message: Dictionary) -> void:
		if _status == Status.OPEN and hub:
			hub.call("_receive", self, JSON.stringify(message))

	func status() -> Status:
		return _status

	func close() -> void:
		if _status != Status.CLOSED and hub:
			hub.call("_disconnect", self)
		_status = Status.CLOSED

	## Se corta la conexión (como si se cayera internet).
	func drop() -> void:
		close()


var conns: Dictionary = {}
var rooms: Dictionary = {}
var _next_id: int = 1
var _next_code: int = 4821


## Una compu nueva (sin conectar todavía), en el árbol bajo `parent`.
func client(parent: Node, player_name: String, version: int = 0) -> OnlineClient:
	var c := OnlineClient.new()
	c.name = "Online_%s" % player_name
	c.player_name = player_name
	c.version = version
	c.make_link = func() -> NetLink:
		var link := FakeLink.new()
		link.hub = self
		return link
	parent.add_child(c)
	return c


## Suelta todo (las conexiones guardan al servidor y él a ellas: si no, no
## se liberan nunca).
func shutdown() -> void:
	for c: Dictionary in conns.values():
		(c.link as FakeLink).hub = null
	conns.clear()
	rooms.clear()


func _connect(link: FakeLink) -> int:
	var id := _next_id
	_next_id += 1
	conns[id] = {"link": link, "name": "Surfista", "ver": 0, "room": "", "data": {}, "hello": false}
	return id


func _disconnect(link: FakeLink) -> void:
	if not conns.has(link.id):
		return
	_leave(link.id)
	conns.erase(link.id)


func _out(id: int, m: Dictionary) -> void:
	var c: Dictionary = conns.get(id, {})
	if c.is_empty():
		return
	(c.link as FakeLink).inbox.append(JSON.parse_string(JSON.stringify(m)))


func _receive(link: FakeLink, text: String) -> void:
	var id := link.id
	if not conns.has(id):
		return
	var m: Variant = JSON.parse_string(text)
	if not m is Dictionary:
		_out(id, {"t": "error", "what": "bad"})
		return
	var c: Dictionary = conns[id]
	var t := str(m.get("t", ""))
	if t != "hello" and not c.hello:
		_out(id, {"t": "error", "what": "bad"})
		return
	match t:
		"hello":
			c.hello = true
			c.name = OnlineClient.clean_name(str(m.get("name", "")))
			c.ver = int(m.get("ver", 0))
			_out(id, {"t": "welcome", "id": id})
		"name":
			c.name = OnlineClient.clean_name(str(m.get("name", "")))
			_room_changed(c.room)
		"list":
			_out(id, {"t": "rooms", "rooms": open_rooms()})
		"host":
			_leave(id)
			var code := str(_next_code)
			_next_code += 1
			c.data = m.get("data", {})
			rooms[code] = {
				"code": code, "host": id, "open": bool(m.get("open", false)),
				"max": clampi(int(m.get("max", 4)), 1, 8), "started": false,
				"info": m.get("info", {}), "ver": c.ver, "members": [id],
			}
			c.room = code
			_room_changed(code)
		"join":
			var code := str(m.get("code", ""))
			var room: Dictionary = rooms.get(code, {})
			if room.is_empty():
				_out(id, {"t": "error", "what": "no_room"})
			elif c.room == code:
				_room_changed(code)
			elif int(room.ver) != int(c.ver):
				_out(id, {"t": "error", "what": "version"})
			elif room.started:
				_out(id, {"t": "error", "what": "started"})
			elif (room.members as Array).size() >= int(room.max):
				_out(id, {"t": "error", "what": "full"})
			else:
				_leave(id)
				c.data = m.get("data", {})
				(room.members as Array).append(id)
				c.room = code
				_room_changed(code)
		"leave":
			_leave(id)
		"me":
			c.data = m.get("data", {})
			_room_changed(c.room)
		"room":
			var room: Dictionary = rooms.get(c.room, {})
			if room.is_empty():
				_out(id, {"t": "error", "what": "no_room"})
			elif int(room.host) != id:
				_out(id, {"t": "error", "what": "not_host"})
			else:
				for key in ["info", "open", "max", "started"]:
					if m.has(key):
						room[key] = m[key]
				room.max = clampi(int(room.max), maxi(1, (room.members as Array).size()), 8)
				_room_changed(c.room)
		"send":
			var room: Dictionary = rooms.get(c.room, {})
			if room.is_empty():
				_out(id, {"t": "error", "what": "no_room"})
				return
			var out := {"t": "msg", "from": id, "d": m.get("d", {})}
			var to := int(m.get("to", 0))
			for other: int in room.members:
				if other != id and (to == 0 or to == other):
					_out(other, out)
		"ping":
			_out(id, {"t": "pong"})
		_:
			_out(id, {"t": "error", "what": "bad"})


func open_rooms() -> Array:
	var out := []
	for room: Dictionary in rooms.values():
		if not room.open or room.started or (room.members as Array).size() >= int(room.max):
			continue
		out.append({
			"code": room.code, "host": conns[room.host].name if conns.has(room.host) else "",
			"people": (room.members as Array).size(), "max": room.max, "info": room.info, "ver": room.ver,
		})
	return out


func _leave(id: int) -> void:
	var c: Dictionary = conns.get(id, {})
	if c.is_empty() or c.room == "":
		return
	var code: String = c.room
	c.room = ""
	var room: Dictionary = rooms.get(code, {})
	if room.is_empty():
		return
	(room.members as Array).erase(id)
	if int(room.host) == id:
		rooms.erase(code)
		for other: int in room.members:
			if conns.has(other):
				conns[other].room = ""
				_out(other, {"t": "closed", "why": "host_left"})
		return
	for other: int in room.members:
		_out(other, {"t": "left", "id": id})
	_room_changed(code)


func _room_changed(code: String) -> void:
	var room: Dictionary = rooms.get(code, {})
	if room.is_empty():
		return
	var members := []
	for id: int in room.members:
		var c: Dictionary = conns.get(id, {})
		members.append({"id": id, "name": c.get("name", ""), "data": c.get("data", {})})
	var view := {
		"code": room.code, "host": room.host, "open": room.open, "max": room.max, "started": room.started,
		"info": room.info, "ver": room.ver, "members": members,
	}
	for id: int in room.members:
		_out(id, {"t": "room", "room": view})
