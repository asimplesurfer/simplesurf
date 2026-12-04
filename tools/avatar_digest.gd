extends SceneTree
## Huella de la geometría de muchos surfistas (ver tests/avatar_dump.gd), para
## comprobar que un cambio en cómo se arman no cambia cómo se ven.
##
## Uso:
##   godot --headless --path . --script res://tools/avatar_digest.gd -- antes.txt
##   (se cambia el código)
##   godot --headless --path . --script res://tools/avatar_digest.gd -- despues.txt
##   diff antes.txt despues.txt
## Cada línea es un surfista: número, huella y sus opciones. Con un número
## después del archivo, escribe el detalle de ese surfista (nodo por nodo).

const Dump := preload("res://tests/avatar_dump.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "user://avatar_digest.txt"
	var only := int(args[1]) if args.size() > 1 else -1
	var avatar := Avatar.new()
	avatar.data = CharacterData.new()
	root.add_child(avatar)
	var sample := Dump.sample(160)
	var lines := PackedStringArray()
	var t := Time.get_ticks_usec()
	for i in sample.size():
		if only >= 0 and i != only:
			continue
		avatar.data = sample[i]
		avatar.rebuild()
		if only >= 0:
			lines.append_array(Dump.describe(avatar))
		else:
			lines.append("%d %s %s" % [i, Dump.digest(avatar), JSON.stringify(sample[i].to_dict())])
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("%d surfistas en %.0f ms (%.1f ms cada uno) -> %s" % [lines.size(), ms, ms / maxf(sample.size(), 1.0), path])
	quit()
