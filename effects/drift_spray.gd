class_name DriftSpray
extends Node3D
## Agua que levanta el derrape: una cortina translúcida en abanico que sale de
## la cola de la tabla recta hacia atrás, más bruma de gotas.
## El abanico tiene el mismo largo y apertura que el cono que tumba a los rivales
## (RiderStats.drift_range y drift_cone_half_angle): lo que se ve es lo que pega.

const SHEET_SHADER := preload("res://effects/shaders/spray_sheet.gdshader")

## Largo de la cortina hacia atrás (m). Lo pone RiderVisual con
## RiderStats.drift_range (ver set_shape).
@export var length: float = 4.5
## Apertura a cada lado (grados). Lo pone RiderVisual con
## RiderStats.drift_cone_half_angle (ver set_shape).
@export var half_angle: float = 20.0
## Altura máxima de la cortina (m).
@export var height: float = 1.4

var _sheet: MeshInstance3D
var _sheet_material := ShaderMaterial.new()
var _mist: CPUParticles3D
var _amount: float = 0.0
var _side: int = 1


func _ready() -> void:
	_sheet_material.shader = SHEET_SHADER
	_sheet = MeshInstance3D.new()
	_sheet.name = "Sheet"
	_sheet.mesh = _build_sheet_mesh()
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	add_child(_sheet)

	_mist = WaterFx.soft_particles(110, 0.9, 0.75)
	_mist.name = "Mist"
	add_child(_mist)
	_shape_mist()


## Largo y apertura de la cortina (los del cono que tumba, RiderStats): rehace
## el abanico y la bruma para que lo que se ve sea lo que pega.
func set_shape(p_length: float, p_half_angle: float) -> void:
	length = p_length
	half_angle = p_half_angle
	if _sheet:
		_sheet.mesh = _build_sheet_mesh()
		_shape_mist()


## La bruma llega más o menos hasta la punta de la cortina (con 6 m de largo
## salía a 4,5..8,5 m/s).
func _shape_mist() -> void:
	var k := length / 6.0
	_mist.initial_velocity_min = 4.5 * k
	_mist.initial_velocity_max = 8.5 * k
	_mist.spread = half_angle


## Colores del agua de ahora (ver Water.fx_colors).
func set_water_colors(foam: Color, _spray: Color) -> void:
	_sheet_material.set_shader_parameter("color", foam)
	WaterFx.tint(_mist, foam)


## Llamar cada frame. side = lado del derrape (-1 / 1), 0 si no derrapa.
func update_spray(side: int, strength: float, delta: float) -> void:
	var active := side != 0
	if active:
		_side = side
	var target := clampf(strength, 0.0, 1.0) if active else 0.0
	var rate := 6.0 if target > _amount else 3.5
	_amount = move_toward(_amount, target, rate * delta)

	_sheet.visible = _amount > 0.01
	# Crece desde la tabla al empezar y se achica al terminar.
	_sheet.scale = Vector3(0.6 + 0.4 * _amount, _amount, 0.4 + 0.6 * _amount)
	_sheet_material.set_shader_parameter("intensity", _amount)

	WaterFx.emit(_mist, active)
	_mist.direction = Vector3(0.0, 0.7, 1.0).normalized()


## true si el punto (los pies de un rival) queda adentro de la cortina tal como
## se ve ahora: entre la tabla y la punta, y dentro del ancho del abanico a esa
## distancia (más `radius`, el medio ancho del cuerpo). Se mide visto desde
## arriba (la altura no importa: la cortina sale del agua).
func covers(world_pos: Vector3, radius: float) -> bool:
	if not _sheet.visible or _amount < 0.15 or not _sheet.is_inside_tree():
		return false
	var xf := _sheet.global_transform
	var local := xf.affine_inverse() * world_pos
	if local.z < 0.0 or local.z > length:
		return false
	var sx := xf.basis.x.length()
	var half := 0.5 + local.z * tan(deg_to_rad(half_angle))
	return absf(local.x) <= half + radius / maxf(sx, 0.01)


## Abanico recto hacia atrás (+Z): s = distancia desde la tabla (0..1),
## t = de un lado al otro (-1..1). El ancho crece como el cono que tumba.
func _build_sheet_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 14
	var cols := 10
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for r in rows + 1:
		var s := float(r) / rows
		for c in cols + 1:
			var t := float(c) / cols * 2.0 - 1.0
			var x := t * (0.5 + length * s * tan(deg_to_rad(half_angle)))
			var y := height * sin(PI * 0.85 * s) * (1.0 - 0.35 * absf(t))
			var z := length * s
			verts.append(Vector3(x, y, z))
			uvs.append(Vector2(float(c) / cols, s))
	for r in rows:
		for c in cols:
			var i0 := r * (cols + 1) + c
			var i1 := i0 + 1
			var i2 := i0 + cols + 1
			var i3 := i2 + 1
			for i in [i0, i2, i1, i1, i2, i3]:
				st.set_uv(uvs[i])
				st.add_vertex(verts[i])
	st.set_material(_sheet_material)
	return st.commit()
