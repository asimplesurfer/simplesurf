extends SceneTree
## Capturas de personajes para revisar pelos (y sombreros, cuerpos, poses):
## una fila por personaje y una columna por vista.
##
## Uso: godot --path . --script res://tools/shot_hair.gd -- salida.png config.json
## config.json:
##   {"base": {personaje}, "cell": 360,
##    "views": ["front", "q_front", "side", "q_back", "back", "ride", "ride_far",
##              {"view": "side", "anim": "ride", "look": 1.0, "time": 0.4,
##               "sway": [0.4, 0.1]}, ...],
##    "rows": [{"hair": 19, "hair_color": 2, ...cambios al personaje}, ...]}
## Con "cols": [{...}, ...] cada columna es otro personaje (fila + columna)
## en una sola vista (la primera de "views").
## Vistas: board (la tabla sola, de arriba), front, q_front, q_front_l, side, q_back, back (de cuerpo entero),
## con h_ la cabeza de cerca, z_ de la cara al pecho, t_ la cabeza con lo de
## arriba, w_ de lejos (poses acostado o estirado); ride y ride_far, andando en la tabla (ride_far: como la cámara del
## juego). Con "anim" se elige la pose (idle, ride, air, trick...) y sus datos;
## con "sway", cuánto está sacudido el pelo ([para atrás, de costado]); con
## "wind", el viento de la camisa hawaiana ([x, y, z] en el torso, largo hasta 1).
## Remando (paddle, climb) y en las vistas ride, acostado en la tabla.

var CELL := 360
var _vp: SubViewport
var _avatar: Avatar
var _pivot: Node3D
var _cam: Camera3D
var _board: Node3D
var _prone := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	CELL = int(cfg.get("cell", 360))
	_build()
	var views: Array = cfg.get("views", ["front", "q_front", "side", "q_back", "back", "ride"])
	var rows: Array = cfg.rows
	# Con "cols", cada columna es otro personaje (los cambios de la fila y los
	# de la columna) en la misma vista ("views" con una sola).
	var cols: Array = cfg.get("cols", [])
	var n_cols := cols.size() if not cols.is_empty() else views.size()
	var sheet := Image.create(CELL * n_cols, CELL * rows.size(), false, Image.FORMAT_RGBA8)
	for r in rows.size():
		var dict: Dictionary = (cfg.get("base", {}) as Dictionary).duplicate()
		dict.merge(rows[r], true)
		if cols.is_empty():
			_avatar.data = CharacterData.from_dict(dict)
			_avatar.rebuild()
			_paint_board()
		for c in n_cols:
			if not cols.is_empty():
				var cell: Dictionary = dict.duplicate()
				cell.merge(cols[c], true)
				_avatar.data = CharacterData.from_dict(cell)
				_avatar.rebuild()
				_paint_board()
			var view = views[0] if not cols.is_empty() else views[c]
			var v: Dictionary = view if view is Dictionary else {"view": view}
			_pose(v)
			await process_frame
			_frame(String(v.view))
			for k in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := _vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(c * CELL, r * CELL))
	sheet.save_png(args[0])
	print("OK ", args[0])
	quit()


func _state(v: Dictionary) -> Dictionary:
	var s := {"anim": &"idle", "t": 0.0, "time": 0.0, "steer": 0.0, "charge": 0.0,
		"drift_side": 1, "effort": 0.0, "speed": 0.5, "vy": 0.0, "land": 0.0, "pop": 0.0,
		"turbo": false, "shake": 0.0, "cheer": 0.0, "look": 0.0, "pop_time": 0.3,
		"paddle_phase": 0.0}
	for k in v:
		if k != "view":
			s[k] = StringName(v[k]) if k == "anim" else v[k]
	return s


func _pose(v: Dictionary) -> void:
	var view := String(v.view)
	_prone = v.get("anim", "") in ["paddle", "climb"]
	var riding := view.begins_with("ride")
	if not v.has("anim") and riding:
		v["anim"] = "ride"
	_board.visible = riding or SurferAnim.is_stance(StringName(v.get("anim", "idle"))) and v.get("anim", "idle") != "idle"
	var kit: SurferKit = _avatar._kit
	kit.animate(_state(v), 0.0, true)
	# Partes escondidas (para ver qué asoma).
	for part in v.get("hide", []):
		var n := kit.character.find_child(String(part), true, false) as Node3D
		if n:
			n.visible = false
	# Resorte del pelo forzado ([atrás, de costado], en radianes).
	if v.has("sway"):
		kit._hair_rot = Vector3(v.sway[0], 0.0, v.sway[1])
		kit.hair_rig.basis = Basis.from_euler(kit._hair_rot)
		kit._move_hair_model()
	if kit._hawaiian:
		# Viento de la camisa (en el espacio del torso), si se pide.
		var w: Array = v.get("wind", [0.0, 0.0, 0.0])
		HawaiianShirt.set_wind(kit._hawaiian, Vector3(w[0], w[1], w[2]))


const YAW := {"front": 0.0, "q_front": -0.65, "side": -PI / 2.0, "q_back": -2.35, "back": PI,
	"q_front_l": 0.65, "side_l": PI / 2.0}


## La tabla con el diseño del personaje (como en el juego).
func _paint_board() -> void:
	var body := _board.get_child(0) as MeshInstance3D
	(body.mesh as CapsuleMesh).material = BoardDesign.material(_avatar.data, 4.4, 1.1)


func _frame(v: String) -> void:
	_avatar.visible = v != "board"
	if v == "board":
		# Solo la tabla, vista de arriba y un poco de costado.
		_board.visible = true
		_look(Vector3(3.4, 7.2, 2.2), Vector3(0.0, 0.0, 0.0))
		return
	if v.begins_with("ride"):
		_pivot.transform = Transform3D(Basis(Vector3.UP, PI))
		if _prone:
			# Acostado en la tabla (remando), como en el juego.
			# (En el Rider el cuerpo va girado, mirando hacia adelante.)
			_pivot.transform = _pivot.transform * RiderVisual.body_pose(Rider.RecoveryStage.PRONE) \
				* Transform3D(Basis(Vector3.UP, PI))
		if v == "ride":
			_look(Vector3(-4.6, 3.4, -4.2), Vector3(0.0, 1.5, 0.0))
		else:
			# Como la cámara del juego: atrás y arriba, lejos.
			_look(Vector3(-2.0, 5.5, -13.0), Vector3(0.0, 1.3, 0.0))
		return
	_pivot.transform = Transform3D.IDENTITY
	var fwd: Vector3 = _avatar._kit.head.global_basis.z
	var prefix := v.substr(0, 2)
	var key := v.substr(2) if prefix in ["z_", "h_", "t_", "w_"] else v
	_pivot.rotation.y = -atan2(fwd.x, fwd.z) + YAW.get(key, 0.0)
	var head := _avatar.to_global(_avatar.head_center())
	match prefix:
		"t_":
			_look(Vector3(head.x, head.y + 0.6, head.z + 4.4), head + Vector3(0.0, 0.3, 0.0))
		"h_":
			_look(Vector3(head.x, head.y + 0.1, head.z + 2.3), head + Vector3(0.0, -0.05, 0.0))
		"w_":
			_look(Vector3(head.x, head.y + 0.6, head.z + 7.0), head + Vector3(0.0, -0.6, 0.0))
		"z_":
			_look(Vector3(head.x, head.y - 0.1, head.z + 2.9), head + Vector3(0.0, -0.75, 0.0))
		_:
			_look(Vector3(head.x, head.y + 0.2, head.z + 4.3), head + Vector3(0.0, -0.42, 0.0))


func _build() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(CELL, CELL)
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#86d6f5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.9, 1.0)
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0.0)
	_vp.add_child(sun)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_avatar = Avatar.new()
	_avatar.data = CharacterData.new()
	_pivot.add_child(_avatar)
	_avatar.set_process(false)
	_board = Node3D.new()
	_vp.add_child(_board)
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.55
	mesh.height = 4.4
	mesh.material = ToonMaterial.make(Color("#fff1c9"), 0.0)
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.basis = Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(1.0, 1.0, 0.18))
	_board.add_child(body)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.current = true


func _look(eye: Vector3, at: Vector3) -> void:
	_cam.transform = Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)
