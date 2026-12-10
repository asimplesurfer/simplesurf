class_name NetLink
extends RefCounted
## La conexión con el servidor del online, por donde van y vienen los
## mensajes (cada uno, un Dictionary). La de verdad es WebSocketLink; los
## tests usan una que habla con un servidor de mentira (tests/net/fake_hub.gd).

enum Status { CLOSED, CONNECTING, OPEN }


## Empieza a conectarse a `url`.
func open(_url: String) -> Error:
	return ERR_UNAVAILABLE


## Lo que llegó desde la última vez (y hace avanzar la conexión).
func poll() -> Array[Dictionary]:
	return []


func send(_message: Dictionary) -> void:
	pass


func status() -> Status:
	return Status.CLOSED


func close() -> void:
	pass
