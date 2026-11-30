class_name RingWaveLook
extends RingLook
## Mini rulo: una ola chica que rompe siempre en el mismo lugar y forma un
## tubito; se pasa por adentro (como en los ríos, donde hay olas que no se
## mueven). Se pinta con el shader de la ola tubo, con los colores del agua de
## ahora (la hora, la tormenta).
##
## La boca mira hacia el que llega (+Z) y la salida queda en -Z, donde el labio
## se abre y la ola baja. X: el costado (u en el perfil); la pared, a la derecha.
## La boca está cortada de golpe (con tapa): así, desde atrás, se ve el tubo
## (si la ola bajara hacia la boca, taparía el agujero).
##
## Diseños (`variant`):
## 1. Rulo: el de base.
## 2. Con arcoíris: el mismo, con rocío arriba y un arcoíris que lo enmarca.
## 3. Largo: un túnel más largo, con la luz de la salida al fondo.
## 4. Doble: dos labios, uno de cada lado, que casi se tocan arriba (un túnel
##    de agua, con una raja de luz y espuma en el medio).
## 5. Rompiendo: la boca blanca de espuma, más gotas del labio y cada tanto
##    escupe rocío por la salida.

const SHADER := preload("res://world/tube/tube_wave.gdshader")

## Perfil (u, y) de adentro, cerrado: la cara (del lado abierto, bajo el agua),
## el piso, la pared, el techo y el labio hasta la punta.
const INNER := [
	Vector2(-7.0, -0.5), Vector2(-4.5, -0.3), Vector2(-2.5, -0.22), Vector2(-0.5, -0.18),
	Vector2(0.8, -0.1), Vector2(1.6, 0.1), Vector2(2.2, 0.45), Vector2(2.6, 1.0),
	Vector2(2.82, 1.7), Vector2(2.85, 2.45), Vector2(2.7, 3.15), Vector2(2.35, 3.72),
	Vector2(1.8, 4.15), Vector2(1.1, 4.45), Vector2(0.3, 4.55), Vector2(-0.5, 4.45),
	Vector2(-1.25, 4.15), Vector2(-1.85, 3.7), Vector2(-2.25, 3.15), Vector2(-2.45, 2.6),
	Vector2(-2.45, 2.2), Vector2(-2.3, 1.95),
]
## Dónde la pared está más afuera (de ahí para arriba es el labio).
const WALL_TOP := 9
## De afuera: desde la punta del labio, por arriba, hasta la espalda (bajo el agua).
const OUTER := [
	Vector2(-2.65, 2.15), Vector2(-2.85, 2.65), Vector2(-2.8, 3.25), Vector2(-2.45, 3.85),
	Vector2(-1.9, 4.38), Vector2(-1.15, 4.78), Vector2(-0.3, 5.0), Vector2(0.6, 5.05),
	Vector2(1.5, 4.92), Vector2(2.4, 4.6), Vector2(3.3, 4.0), Vector2(4.2, 3.2),
	Vector2(5.2, 2.3), Vector2(6.3, 1.45), Vector2(7.6, 0.7), Vector2(9.0, 0.1),
	Vector2(10.5, -0.5),
]
## Doble: media ola (la de la derecha). Sin cara: el piso llega al medio y el
## labio termina arriba, cerca del medio (la otra mitad es igual, espejada).
const HALF_INNER := [
	Vector2(-0.05, -0.2), Vector2(0.8, -0.12), Vector2(1.6, 0.1), Vector2(2.2, 0.45),
	Vector2(2.6, 1.0), Vector2(2.82, 1.7), Vector2(2.85, 2.45), Vector2(2.7, 3.15),
	Vector2(2.35, 3.72), Vector2(1.8, 4.15), Vector2(1.15, 4.42), Vector2(0.6, 4.5),
	Vector2(0.35, 4.38),
]
const HALF_WALL_TOP := 6
const HALF_OUTER := [
	Vector2(0.3, 4.6), Vector2(0.6, 4.85), Vector2(1.5, 4.95), Vector2(2.4, 4.6),
	Vector2(3.3, 4.0), Vector2(4.2, 3.2), Vector2(5.2, 2.3), Vector2(6.3, 1.45),
	Vector2(7.6, 0.7), Vector2(9.0, 0.1), Vector2(10.5, -0.5),
]
## Cresta de la ola abierta (antes de enrularse): adonde va el labio a la salida.
const CREST := Vector2(2.6, 3.9)
## Cuánto queda bajo el agua donde la ola termina (m).
const SINK := 0.6
## Separación entre los cortes de la malla (m).
const STEP := 0.45
## Desde la boca, el tramo donde caen las gotas del labio (m); a la salida el
## labio se abre y la ola baja.
const MOUTH_RISE := 0.8
const EXIT_OPEN := 4.5
const EXIT_DROP := 3.0

var length := 10.0
var _material: ShaderMaterial
var _spit: CPUParticles3D
var _spit_timer := 0.0


func build() -> void:
	label_height = 6.6
	length = 18.0 if variant == 3 else 11.0
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_copy_water_colors()
	var broken := variant == 5
	# UV.y: metros desde la boca (la luz de la salida al fondo). Sin espuma
	# del shader (con sombra se veía como manchas grises): la espuma del que
	# rompe son partículas blancas.
	_material.set_shader_parameter("back_s", -1000.0)
	_material.set_shader_parameter("front_s", length + 12.0)
	_material.set_shader_parameter("exit_light", 1.0 if variant == 3 else 0.6)
	_material.set_shader_parameter("collapse", 0.0)
	if variant == 4:
		_add_wave(HALF_INNER, HALF_OUTER, HALF_WALL_TOP, 1.0, broken)
		_add_wave(HALF_INNER, HALF_OUTER, HALF_WALL_TOP, -1.0, broken)
	else:
		_add_wave(INNER, OUTER, WALL_TOP, 1.0, broken)
	_add_drops()
	if variant == 2:
		_add_rainbow()
	if broken:
		_add_spit()


func animate(delta: float) -> void:
	# Respira un poco (el agua nunca está quieta).
	scale = Vector3(1.0 + 0.015 * sin(_time * 1.7 + 1.0), 1.0 + 0.03 * sin(_time * 1.7), 1.0)
	if _spit:
		_spit_timer -= delta
		if _spit_timer <= 0.0:
			_spit_timer = 2.4
			_spit.restart()
			_spit.emitting = true


func collected() -> void:
	super.collected()
	if _spit:
		_spit.restart()
		_spit.emitting = true


## Los colores del agua de ahora (como la ola tubo).
func _copy_water_colors() -> void:
	var water := GameSession.find_in_scene(self, "water") as Water if is_inside_tree() else null
	if water == null:
		return
	var wm := water.shader_material()
	if wm == null:
		return
	for k in TubeWave.WATER_COLORS:
		var v: Variant = wm.get_shader_parameter(k)
		if v != null:
			_material.set_shader_parameter(k, v)


## La ola (o media ola, en el doble): el perfil `inner` + `outer` barrido de la
## boca a la salida. `side` -1 la espeja (la pared a la izquierda).
func _add_wave(inner: Array, outer: Array, wall_top: int, side: float, broken: bool) -> void:
	var closed_pts: Array[Vector2] = []
	var open_pts: Array[Vector2] = []
	var zones := PackedFloat32Array()
	var n_in := inner.size()
	var n_out := outer.size()
	var top: Vector2 = inner[wall_top]
	for i in n_in:
		var p: Vector2 = inner[i]
		closed_pts.append(p)
		if i <= wall_top:
			open_pts.append(p)
		else:
			open_pts.append(top.lerp(CREST, sqrt(float(i - wall_top) / (n_in - 1 - wall_top))))
		zones.append(float(i) / (n_in - 1))
	# Afuera: hasta el lomo, el labio abierto se junta con la cresta; la espalda
	# queda (un poco más baja).
	var back_from := 0
	for j in n_out:
		if (outer[j] as Vector2).x >= 3.0:
			back_from = j
			break
	for j in n_out:
		var p: Vector2 = outer[j]
		closed_pts.append(p)
		if j < back_from:
			var b: Vector2 = outer[back_from]
			open_pts.append(CREST.lerp(Vector2(b.x, b.y * 0.88), float(j) / back_from))
		else:
			open_pts.append(Vector2(p.x, p.y * 0.88))
		zones.append(1.0 + float(j + 1) / n_out)
	var count := closed_pts.size()
	var rings := maxi(int(ceil(length / STEP)), 2)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	verts.resize((rings + 1) * count)
	uvs.resize(verts.size())
	uv2s.resize(verts.size())
	for r in rings + 1:
		var s := length * r / rings
		var to_exit := length - s
		var h := sqrt(smoothstep(0.0, EXIT_DROP, to_exit))
		var closed := smoothstep(0.0, EXIT_OPEN, to_exit)
		# De la boca (+Z) a la salida (-Z).
		var z := length * 0.5 - s
		for k in count:
			var p := open_pts[k].lerp(closed_pts[k], closed)
			var y := p.y * h - SINK * (1.0 - h)
			var idx := r * count + k
			verts[idx] = Vector3(p.x * side, y, z)
			uvs[idx] = Vector2(zones[k], s)
			uv2s[idx] = Vector2(maxf(p.y, 0.0) * h, closed)
	var indices := PackedInt32Array()
	for r in rings:
		for k in count - 1:
			var a := r * count + k
			var b := a + count
			indices.append_array([a, b, a + 1, a + 1, b, b + 1])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for r in rings + 1:
		for k in count:
			var along := verts[mini(r + 1, rings) * count + k] - verts[maxi(r - 1, 0) * count + k]
			var across := verts[r * count + mini(k + 1, count - 1)] - verts[r * count + maxi(k - 1, 0)]
			normals[r * count + k] = across.cross(along).normalized()
	# Que el piso (al medio, adentro) mire hacia arriba.
	if normals[int(rings / 2.0) * count + 3].y < 0.0:
		for i in normals.size():
			normals[i] = -normals[i]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	# La tapa de la boca: el corte de la ola, de frente al que llega.
	var poly := PackedVector2Array()
	for k in count:
		poly.append(Vector2(verts[k].x, verts[k].y))
	var cap := Geometry2D.triangulate_polygon(poly)
	if not cap.is_empty():
		var cap_arrays := []
		cap_arrays.resize(Mesh.ARRAY_MAX)
		var cap_normals := PackedVector3Array()
		cap_normals.resize(count)
		cap_normals.fill(Vector3.BACK)
		cap_arrays[Mesh.ARRAY_VERTEX] = verts.slice(0, count)
		cap_arrays[Mesh.ARRAY_NORMAL] = cap_normals
		cap_arrays[Mesh.ARRAY_TEX_UV] = uvs.slice(0, count)
		cap_arrays[Mesh.ARRAY_TEX_UV2] = uv2s.slice(0, count)
		cap_arrays[Mesh.ARRAY_INDEX] = cap
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cap_arrays)
		mesh.surface_set_material(1, _material)
	var mi := MeshInstance3D.new()
	mi.name = "Wave" if side > 0.0 else "WaveLeft"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Gotas que caen de la punta del labio (en el doble, de la raja de arriba).
func _add_drops() -> void:
	var tip: Vector2 = INNER[INNER.size() - 1]
	if variant == 4:
		tip = Vector2(0.0, 4.3)
	var drops := particles(60 if variant == 5 else 26, 0.75, 0.16, Color(0.88, 0.97, 1.0))
	drops.name = "LipDrops"
	drops.local_coords = true
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var along := (length - EXIT_OPEN - MOUTH_RISE) * 0.5
	drops.emission_box_extents = Vector3(0.6 if variant == 4 else 0.25, 0.05, along)
	drops.position = Vector3(tip.x, tip.y, length * 0.5 - MOUTH_RISE - along)
	drops.direction = Vector3.DOWN
	drops.spread = 12.0
	drops.initial_velocity_min = 0.4
	drops.initial_velocity_max = 1.4
	drops.gravity = Vector3(0.0, -12.0, 0.0)
	drops.emitting = true
	# Rocío que sale por la salida (la ola respira).
	var mist := particles(18, 1.4, 0.7, Color(0.95, 0.99, 1.0, 0.45))
	mist.name = "ExitMist"
	mist.local_coords = true
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(1.6, 1.0, 0.5)
	mist.position = Vector3(0.0, 2.2, -length * 0.5 + EXIT_OPEN * 0.6)
	mist.direction = Vector3(0.0, 0.3, -1.0)
	mist.spread = 30.0
	mist.initial_velocity_min = 1.0
	mist.initial_velocity_max = 2.5
	mist.gravity = Vector3(0.0, -1.0, 0.0)
	mist.emitting = true


## Rompiendo: un soplido de rocío por la salida cada tanto.
func _add_spit() -> void:
	_spit = particles(70, 0.8, 0.3, Color(0.97, 1.0, 1.0))
	_spit.name = "Spit"
	_spit.local_coords = true
	_spit.one_shot = true
	_spit.explosiveness = 0.8
	_spit.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_spit.emission_sphere_radius = 1.2
	_spit.position = Vector3(0.2, 2.0, -length * 0.5 + EXIT_OPEN * 0.7)
	_spit.direction = Vector3(0.0, 0.2, -1.0)
	_spit.spread = 25.0
	_spit.initial_velocity_min = 8.0
	_spit.initial_velocity_max = 15.0
	_spit.damping_min = 6.0
	_spit.damping_max = 9.0
	_spit.gravity = Vector3(0.0, -8.0, 0.0)
	_spit.emitting = false
	_spit_timer = randf_range(0.5, 2.4)
	# Rocío blanco que sale del lomo del labio, a lo largo de toda la ola.
	var spray := particles(70, 1.0, 0.5, Color(1.0, 1.0, 1.0))
	spray.name = "LipSpray"
	spray.local_coords = true
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(1.4, 0.2, (length - EXIT_OPEN) * 0.5)
	spray.position = Vector3(-0.8, 4.9, length * 0.5 - (length - EXIT_OPEN) * 0.5)
	spray.direction = Vector3(-0.5, 1.0, 0.0)
	spray.spread = 30.0
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 3.5
	spray.gravity = Vector3(0.0, -7.0, 0.0)
	spray.emitting = true
	# Espuma que hierve abajo del labio, donde caen las gotas (del lado abierto).
	var foam := particles(60, 0.9, 0.6, Color(1.0, 1.0, 1.0))
	foam.name = "BaseFoam"
	foam.local_coords = true
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(0.9, 0.1, (length - EXIT_OPEN) * 0.5)
	foam.position = Vector3(-2.6, 0.1, length * 0.5 - (length - EXIT_OPEN) * 0.5)
	foam.direction = Vector3(-0.4, 1.0, 0.0)
	foam.spread = 40.0
	foam.initial_velocity_min = 0.8
	foam.initial_velocity_max = 2.2
	foam.gravity = Vector3(0.0, -6.0, 0.0)
	foam.emitting = true


## Arcoíris: un medio aro de bandas de colores, transparente, parado sobre la
## ola (de frente al que llega), con rocío alrededor.
func _add_rainbow() -> void:
	var colors := [
		Color(0.95, 0.25, 0.25), Color(1.0, 0.6, 0.15), Color(1.0, 0.92, 0.25),
		Color(0.35, 0.85, 0.35), Color(0.3, 0.55, 1.0), Color(0.6, 0.35, 0.9),
	]
	var outer_r := 8.4
	var band := 0.32
	var segs := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in colors.size():
		var r0 := outer_r - band * b
		var r1 := r0 - band
		var c: Color = colors[b]
		for i in segs:
			var a0 := PI * i / segs
			var a1 := PI * (i + 1) / segs
			# Se desvanece en las puntas (abajo, contra el agua).
			var f0 := 0.55 * smoothstep(0.0, 0.5, sin(a0))
			var f1 := 0.55 * smoothstep(0.0, 0.5, sin(a1))
			var p00 := Vector3(cos(a0) * r0, sin(a0) * r0, 0.0)
			var p01 := Vector3(cos(a0) * r1, sin(a0) * r1, 0.0)
			var p10 := Vector3(cos(a1) * r0, sin(a1) * r0, 0.0)
			var p11 := Vector3(cos(a1) * r1, sin(a1) * r1, 0.0)
			for v in [[p00, f0], [p10, f1], [p01, f0], [p01, f0], [p10, f1], [p11, f1]]:
				st.set_color(Color(c.r, c.g, c.b, v[1]))
				st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Rainbow"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Detrás de la salida, más grande que la ola: desde atrás la enmarca.
	mi.position = Vector3(0.6, -1.0, -length * 0.5 - 1.5)
	add_child(mi)
	var mist := particles(24, 2.0, 1.1, Color(1.0, 1.0, 1.0, 0.3))
	mist.name = "RainbowMist"
	mist.local_coords = true
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(3.5, 0.6, 2.5)
	mist.position = Vector3(2.0, 4.8, 0.0)
	mist.direction = Vector3.UP
	mist.spread = 40.0
	mist.initial_velocity_min = 0.3
	mist.initial_velocity_max = 1.0
	mist.gravity = Vector3(0.0, -0.3, 0.0)
	mist.emitting = true
