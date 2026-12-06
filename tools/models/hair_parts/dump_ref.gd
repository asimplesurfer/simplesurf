extends SceneTree
## Exporta a OBJ, en el espacio de la cabeza del personaje, lo que los pelos de
## Blender necesitan para quedar a medida (lo usa tools/models/hair.py):
## - skull_<forma>.obj: la piel del cráneo de cada forma de cabeza que cambia
##   el perfil (0 normal y 4..7; las demás son la misma escalada).
## - <pose>_<parte>.obj: el cuerpo (torso, manos, etc.) quieto ("idle") y
##   andando ("ride"), con el cuerpo flaco con el que se modelan.
## Uso: godot --headless --path . --script res://tools/models/hair_parts/dump_ref.gd -- carpeta

const SKULL_SHAPES := [0, 4, 5, 6, 7]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	for shape in SKULL_SHAPES:
		var data := CharacterData.new()
		data.head_index = shape
		var av := _avatar(data)
		await process_frame
		_dump_skull(av._kit.head, "%s/skull_%d.obj" % [dir, shape])
		av.free()
	var body := CharacterData.new()
	body.head_index = 6
	body.build_index = 1
	body.bottom_index = 1
	body.top_index = 1
	body.weight = 0.1
	var av := _avatar(body)
	await process_frame
	var kit: SurferKit = av._kit
	for pose in ["idle", "ride"]:
		kit.animate({"anim": StringName(pose), "t": 0.0, "time": 0.0, "steer": 0.0, "charge": 0.0,
			"drift_side": 1, "effort": 0.0, "speed": 0.5, "vy": 0.0, "land": 0.0, "pop": 0.0,
			"turbo": false, "shake": 0.0, "cheer": 0.0, "look": 0.0, "pop_time": 0.3,
			"paddle_phase": 0.0}, 0.0, true)
		await process_frame
		_dump_body(kit, pose, dir)
	av.free()
	print("OK")
	quit()


func _avatar(data: CharacterData) -> Avatar:
	data.hair_index = 0
	var av := Avatar.new()
	av.data = data
	root.add_child(av)
	return av


## La piel de la cabeza (sin orejas ni detalles).
func _dump_skull(head: Node3D, path: String) -> void:
	var inv := head.global_transform.affine_inverse()
	var f := FileAccess.open(path, FileAccess.WRITE)
	var base := 1
	for mi in head.find_children("*", "MeshInstance3D", false, false):
		var inst := mi as MeshInstance3D
		var xf: Transform3D = inv * inst.global_transform
		for s in inst.mesh.get_surface_count():
			var mat := inst.mesh.surface_get_material(s)
			if mat == null or mat.resource_name != "skin":
				continue
			base = _write(f, inst.mesh.surface_get_arrays(s), xf, base)
	f.close()


## Cada parte del cuerpo en su archivo.
func _dump_body(kit: SurferKit, pose: String, dir: String) -> void:
	var inv := kit.head.global_transform.affine_inverse()
	var parts := {}
	for mi in kit.character.find_children("*", "MeshInstance3D", true, false):
		var owner_name := String(mi.get_parent().name)
		if not parts.has(owner_name):
			parts[owner_name] = []
		parts[owner_name].append(mi)
	for owner_name in parts:
		var f := FileAccess.open("%s/%s_%s.obj" % [dir, pose, owner_name], FileAccess.WRITE)
		var base := 1
		for inst in parts[owner_name]:
			var m: Mesh = (inst as MeshInstance3D).mesh
			var xf: Transform3D = inv * (inst as MeshInstance3D).global_transform
			for s in m.get_surface_count():
				var mat := m.surface_get_material(s)
				f.store_line("o %s_%d_%s" % [inst.name, s, mat.resource_name if mat else ""])
				base = _write(f, m.surface_get_arrays(s), xf, base)
		f.close()


func _write(f: FileAccess, arr: Array, xf: Transform3D, base: int) -> int:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for p in v:
		var q := xf * p
		f.store_line("v %f %f %f" % [q.x, q.y, q.z])
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	for t in range(0, idx.size(), 3):
		f.store_line("f %d %d %d" % [base + idx[t], base + idx[t + 1], base + idx[t + 2]])
	return base + v.size()
