class_name OnlineConfig
extends RefCounted
## Dónde está el servidor del online (ver ONLINE.md).
##
## La dirección la pone el CI al publicar, igual que el número de build: si
## en el repo está el token de Cloudflare, publica el servidor y reemplaza la
## línea de SERVER con su dirección. Si no, queda vacía y el menú Online
## avisa que todavía no está listo. No hay que cambiarla a mano.
##
## Para probar con otro servidor (por ejemplo, uno corriendo en la compu con
## `npm run dev` en server/):
##   - en la web: agregar ?server=ws://localhost:8787/ws a la dirección;
##   - en Godot: correr con -- --online-server=ws://localhost:8787/ws

const SERVER := ""


## La dirección del servidor ("" si no hay ninguno).
static func server_url() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--online-server="):
			return arg.trim_prefix("--online-server=")
	if OS.has_feature("web"):
		var from_page: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('server') || ''", true)
		if from_page is String and String(from_page) != "":
			return String(from_page)
	return SERVER


## true si el juego sabe adónde conectarse.
static func available() -> bool:
	return server_url() != ""
