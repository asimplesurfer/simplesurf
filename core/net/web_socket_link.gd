class_name WebSocketLink
extends NetLink
## La conexión de verdad con el servidor del online: un WebSocket, con un
## mensaje JSON por paquete (en la web usa el WebSocket del navegador).

var _ws := WebSocketPeer.new()
var _opened := false


func open(url: String) -> Error:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	_ws.outbound_buffer_size = 1 << 18
	_opened = true
	return _ws.connect_to_url(url)


func poll() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _opened:
		return out
	_ws.poll()
	while _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			out.append(parsed)
	return out


func send(message: Dictionary) -> void:
	if _opened and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(message))


func status() -> Status:
	if not _opened:
		return Status.CLOSED
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			return Status.OPEN
		WebSocketPeer.STATE_CONNECTING:
			return Status.CONNECTING
	return Status.CLOSED


func close() -> void:
	if _opened:
		_ws.close(1000, "chau")
		_ws.poll()
	_opened = false
