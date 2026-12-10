extends "res://tests/test_base.gd"
## El cielo de los mapas de hielo (PolarSky): aurora de noche, horizonte de
## hielo (montañas nevadas y témpanos en vez de islas verdes) y nevada en vez
## de tormenta de lluvia. Y que los demás mapas sigan como siempre.

const DAY := GameSettings.TimeOfDay.DAY
const SUNSET := GameSettings.TimeOfDay.SUNSET
const NIGHT := GameSettings.TimeOfDay.NIGHT
const SUNNY := GameSettings.Weather.SUNNY
const STORM := GameSettings.Weather.STORM


func run() -> void:
	await _test_aurora()
	await _test_horizon()
	await _test_snowstorm()
	await _test_rain_storm_unchanged()
	await _test_clean_restart()


## Una carrera en un mapa de hielo (tests/maps/prueba_hielo.json) o, con
## `ice` en false, en el mapa clásico (mar), a la hora y con el clima pedidos.
func _open(ice: bool, time: int, weather: int) -> Node:
	var m: Node = load("res://main.tscn").instantiate()
	var course := m.get_node("Course") as Course
	course.map = _test_map("prueba_hielo") if ice else TrackMap.for_layout(TrackMap.index_of("classic"))
	course.time_of_day = time
	course.weather = weather
	root.add_child(m)
	# Las vistas, el anillo del horizonte y la lluvia se arman en los primeros cuadros.
	await _wait(0.4)
	return m


func _close(m: Node) -> void:
	m.queue_free()
	await _wait(0.15)


func _sky(m: Node) -> ShaderMaterial:
	return (m.get_node("WorldEnvironment") as WorldEnvironment).environment.sky.sky_material as ShaderMaterial


## Un número del cielo (0 si nadie lo puso).
func _num(m: Node, key: String) -> float:
	var v: Variant = _sky(m).get_shader_parameter(key)
	return v if v is float else 0.0


func _ring(m: Node) -> MeshInstance3D:
	for c in m.get_node("Horizon").get_children():
		if c is MeshInstance3D:
			return c
	return null


func _test_aurora() -> void:
	print("Aurora (mapas de hielo, de noche):")
	var m := await _open(true, NIGHT, SUNNY)
	_check(PolarSky.on(m), "el mapa de hielo tiene cielo polar")
	_check(is_equal_approx(_num(m, "aurora"), 1.0), "de noche hay aurora")
	_check(is_equal_approx(_num(m, "stars"), 1.0) and is_equal_approx(_num(m, "moon"), 1.0),
		"y siguen las estrellas y la luna")
	_check(_num(m, "cloud_coverage") < float(DayTime._NIGHT_SKY.cloud_coverage), "con menos nubes (que no la tapen)")
	var green: Color = _sky(m).get_shader_parameter("aurora_color")
	var violet: Color = _sky(m).get_shader_parameter("aurora_top_color")
	_check(green.g > green.r and green.g > green.b and violet.b > violet.g, "es verde abajo y violeta arriba")
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(env.ambient_light_color == PolarSky.NIGHT_AMBIENT and is_equal_approx(env.ambient_light_energy, 0.55),
		"la luz de la noche toma un poco de su color (igual de fuerte que siempre)")
	var water := m.get_node("Water") as Water
	var glow: Color = water.shader_material().get_shader_parameter("glow_color")
	_check(glow == PolarSky.NIGHT_WATER.glow_color and glow.g > glow.b, "y el brillo de las olas, su verde")
	# El mar lejano es oscuro como el cielo (no una franja clara en el horizonte).
	var ocean: Color = _sky(m).get_shader_parameter("ocean_color")
	var horizon: Color = _sky(m).get_shader_parameter("horizon_color")
	_check(ocean == PolarSky.NIGHT.ocean_color and ocean.v <= horizon.v + 0.02, "el mar lejano es oscuro como el cielo")
	_check(water.shader_material().get_shader_parameter("far_sea_color") == ocean, "y el agua lo usa")
	await _close(m)

	m = await _open(true, DAY, SUNNY)
	_check(_num(m, "aurora") == 0.0 and _num(m, "stars") == 0.0, "de día no hay aurora")
	await _close(m)
	m = await _open(true, SUNSET, SUNNY)
	_check(_num(m, "aurora") == 0.0, "al atardecer tampoco")
	_check(_sky(m).get_shader_parameter("sky_color") == DayTime._SUNSET_SKY.sky_color, "el atardecer es el de siempre")
	await _close(m)

	m = await _open(false, NIGHT, SUNNY)
	_check(not PolarSky.on(m) and _num(m, "aurora") == 0.0, "en un mapa de mar, de noche, no hay aurora")
	var sea_env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(sea_env.ambient_light_color == Color(0.42, 0.5, 0.85), "y la luz de la noche es la de siempre")
	var night_ok := true
	for k: String in DayTime._NIGHT_SKY:
		if _sky(m).get_shader_parameter(k) != DayTime._NIGHT_SKY[k]:
			night_ok = false
	_check(night_ok, "el cielo de noche del mar no cambió")
	_check(_sky(m).get_shader_parameter("ocean_color") == WaterPalette.colors(WaterPalette.NIGHT, WaterPalette.SEA).ocean_color,
		"ni su mar lejano")
	_check((m.get_node("Water") as Water).shader_material().get_shader_parameter("glow_color")
		== WaterPalette.colors(WaterPalette.NIGHT, WaterPalette.SEA).glow_color, "ni el brillo de sus olas")
	await _close(m)


func _test_horizon() -> void:
	print("Horizonte polar:")
	var polar_mesh := HorizonRing.build(true)
	var sea_mesh := HorizonRing.build(false)
	_check(polar_mesh != sea_mesh and HorizonRing.build() == sea_mesh, "el anillo de hielo es otra malla (y se arma una sola vez)")
	var sides := {}
	for c: Color in polar_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		sides[snappedf(c.b, 0.01)] = true
	_check(sides.size() == 3 and sides.has(0.25) and sides.has(0.5) and sides.has(0.75),
		"sus caras dicen para qué lado miran (izquierda, de frente, derecha)")
	var plain := true
	for c: Color in sea_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		if c.b != 0.0:
			plain = false
	_check(plain, "el anillo de islas de siempre no tiene caras marcadas (se pinta igual que antes)")
	var polar_top := polar_mesh.get_aabb().end.y
	_check(polar_top > 35.0 and polar_top < 70.0, "las montañas nevadas son altas pero no tapan el cielo (%.0f m)" % polar_top)
	var verts: PackedVector3Array = polar_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var tris := verts.size() / 3
	_check(tris < 1500, "el anillo polar pesa poco (%d triángulos)" % tris)

	for time: int in [DAY, SUNSET, NIGHT]:
		var m := await _open(true, time, SUNNY)
		var table: Dictionary = [PolarSky.DAY, PolarSky.SUNSET, PolarSky.NIGHT][time]
		var hz := m.get_node("Horizon") as Horizon
		var ring := _ring(m)
		var hour: String = ["de día", "al atardecer", "de noche"][time]
		_check(hz.polar and ring != null and ring.mesh == polar_mesh, "%s el horizonte es de hielo" % hour)
		var mat := ring.material_override as ShaderMaterial
		var shade: Color = mat.get_shader_parameter("island_color")
		var snow: Color = mat.get_shader_parameter("snow_color")
		_check(shade == table.island_color and snow == table.island_snow_color, "con sus colores de %s" % hour.trim_prefix("de ").trim_prefix("al "))
		_check(snow.v > shade.v and shade.b >= shade.g and shade.b > shade.r, "nieve clara y sombra azul (nada de verde)")
		if time == DAY:
			var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
			_check(env.fog_light_color == _sky(m).get_shader_parameter("horizon_color"),
				"de día la niebla es del color del horizonte (no se nota el borde)")
			_check(_sky(m).get_shader_parameter("ocean_color") == WaterPalette.base(WaterPalette.ICE).ocean_color,
				"y el mar lejano es el del agua de hielo")
		await _close(m)

	var sea := await _open(false, DAY, SUNNY)
	var sea_hz := sea.get_node("Horizon") as Horizon
	var sea_ring := _ring(sea)
	_check(not sea_hz.polar and sea_ring != null and sea_ring.mesh == sea_mesh, "en un mapa de mar el horizonte son las islas de siempre")
	# Las islas toman el color que dice el cielo de la escena (sin tocar: el
	# verde que trae el shader).
	_check(_sky(sea).get_shader_parameter("island_color") == null
		and (sea_ring.material_override as ShaderMaterial).get_shader_parameter("island_color") == Horizon._param(_sky(sea), "island_color"),
		"verdes como siempre")
	_check(_sky(sea).get_shader_parameter("zenith_color") == null and _sky(sea).get_shader_parameter("polar") == null,
		"y el cielo de día es el de la escena, sin tocar")
	await _close(sea)


func _test_snowstorm() -> void:
	print("Nevada (tormenta en un mapa de hielo):")
	var am := root.get_node("AudioManager")
	am.recent_sfx.clear()
	var m := await _open(true, DAY, STORM)
	var course := m.get_node("Course") as Course
	var storm := course.storm
	_check(storm != null and storm.snow, "con clima tormenta, en el hielo nieva")
	var views := (m.get_node("Views") as SplitScreen).views.size()
	_check(storm.rain.size() == views and storm.veils.size() == views, "nieva en cada pantalla")
	var drops := storm.rain[0].get_node("Drops") as CPUParticles3D
	var flake_mat := (drops.mesh as QuadMesh).material as ShaderMaterial
	_check(flake_mat.shader == Storm.FLAKE_SHADER, "lo que cae son copos (puntos), no gotas (rayas)")
	_check(drops.emitting and not drops.local_coords and drops.amount <= Storm.DROPS, "copos 3D que vuelan en el mundo (no más que gotas)")
	_check(drops.direction.normalized().y > -0.75 and drops.initial_velocity_max < 15.0, "los lleva el viento: van de costado y despacio")
	var curtains := 0
	var snow_curtains := 0
	for c in storm.rain[0].get_children():
		if c is MeshInstance3D:
			curtains += 1
			if (((c as MeshInstance3D).mesh as CylinderMesh).material as ShaderMaterial).shader == Storm.SNOW_CURTAIN_SHADER:
				snow_curtains += 1
	_check(curtains == 2 and snow_curtains == 2, "las cortinas de lejos también son de copos")
	var water := m.get_node("Water") as Water
	var wm := water.shader_material()
	var ripples: Variant = wm.get_shader_parameter("rain_ripples")
	_check(ripples == null or ripples == 0.0, "los copos no hacen circulitos en el agua")
	var foam: Color = wm.get_shader_parameter("foam_color")
	_check(foam == PolarSky.STORM_WATER.foam_color and foam.b >= foam.r, "la espuma es blanca (no rosada)")
	_check(water.waves.max_height() > 1.4, "el mar se pica igual que con la tormenta (%.1f m)" % water.waves.max_height())
	var zenith: Color = _sky(m).get_shader_parameter("zenith_color")
	_check(zenith == PolarSky.STORM.zenith_color and zenith.v > 0.5 and zenith.s < 0.25, "el cielo es blanco grisáceo")
	_check(_num(m, "polar") == 1.0 and (m.get_node("Horizon") as Horizon).polar, "y a lo lejos sigue habiendo hielo")
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(env.fog_light_color == PolarSky.STORM_FOG and env.fog_density > 0.0065, "se ve menos lejos, todo blanco")
	_check((m.get_node("Sun") as DirectionalLight3D).light_energy < 0.7, "hay menos luz de sol")
	var wind := load("res://assets/audio/sfx/blizzard_loop.wav") as AudioStreamWAV
	_check(storm._rain_sound.playing and (storm._rain_sound.stream as AudioStreamWAV).data == wind.data,
		"se escucha el viento (no la lluvia)")
	# Ni rayos ni truenos: el viento viene de a ráfagas.
	var lo := 1.0
	var hi := 0.0
	var veil_lo := 1.0
	var veil_hi := 0.0
	for i in int(7.0 * FPS):
		lo = minf(lo, storm.gust)
		hi = maxf(hi, storm.gust)
		var veil: Color = (storm.veils[0].material as ShaderMaterial).get_shader_parameter("veil")
		veil_lo = minf(veil_lo, veil.a)
		veil_hi = maxf(veil_hi, veil.a)
		await process_frame
	_check(storm.strikes == 0 and storm.flash == 0.0 and not am.recent_sfx.has("thunder"), "no hay rayos ni truenos")
	_check(lo >= 0.0 and hi <= 1.0 and hi - lo > 0.2, "el viento viene de a ráfagas (%.2f a %.2f)" % [lo, hi])
	_check(veil_lo >= Storm.SNOW_VEIL_CALM - 0.001 and veil_hi <= Storm.SNOW_VEIL_GUST + 0.001 and veil_hi > veil_lo,
		"y con la ráfaga la nieve tapa más la vista")
	_check(_num(m, "bolt_strength") == 0.0, "el cielo no dibuja rayos")
	_check(storm._rain_clock >= 0.0 and storm._rain_clock < 1.0, "el reloj de la nieve no crece sin parar")
	# Si una vista pierde la nieve, vuelve sola.
	var lost := storm.rain[0]
	lost.get_parent().remove_child(lost)
	lost.free()
	await process_frame
	await process_frame
	_check(storm.rain.size() == views and storm.rain[0].get_node_or_null("Drops") != null, "si se pierde la nieve de una vista, vuelve")
	# Se va la nevada: todo como estaba.
	storm.stop()
	await _wait(0.1)
	_check(_sky(m).get_shader_parameter("zenith_color") == PolarSky.DAY.zenith_color, "al irse la nevada vuelve el cielo polar de día")
	_check(wm.get_shader_parameter("foam_color") == WaterPalette.base(WaterPalette.ICE).foam_color
		and wm.get_shader_parameter("sky_tint") == WaterPalette.base(WaterPalette.ICE).sky_tint, "y el agua, a sus colores")
	_check(storm.rain.is_empty() and storm.veils.is_empty() and not storm._rain_sound.playing, "sin copos, sin velo y sin viento")
	await _close(m)

	# De noche: la nevada tapa la aurora y todo es más oscuro, pero se ve.
	m = await _open(true, NIGHT, STORM)
	storm = (m.get_node("Course") as Course).storm
	_check(storm.snow and _num(m, "aurora") == 0.0, "de noche, la nevada tapa la aurora")
	var night_zenith: Color = _sky(m).get_shader_parameter("zenith_color")
	_check(night_zenith.v < zenith.v * 0.5 and night_zenith.v > 0.1, "el cielo de la nevada de noche es más oscuro (pero no negro)")
	_check(night_zenith.b > night_zenith.r * 1.2 and night_env_fog_is_cold(m), "y frío (azul oscuro, no gris)")
	var night_env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(night_env.ambient_light_energy >= 0.45, "y hay luz para ver la pista")
	var night_veil: Color = (storm.veils[0].material as ShaderMaterial).get_shader_parameter("veil")
	_check(night_veil.v < 0.4, "el velo de nieve no ilumina la noche")
	await _close(m)


func night_env_fog_is_cold(m: Node) -> bool:
	var fog := ((m.get_node("WorldEnvironment") as WorldEnvironment).environment).fog_light_color
	return fog.b > fog.r * 1.2


func _test_rain_storm_unchanged() -> void:
	print("Tormenta en un mapa de mar (sigue lloviendo):")
	var m := await _open(false, DAY, STORM)
	var storm := (m.get_node("Course") as Course).storm
	_check(storm != null and not storm.snow, "en el mar la tormenta es de lluvia")
	var drops := storm.rain[0].get_node("Drops") as CPUParticles3D
	_check(((drops.mesh as QuadMesh).material as ShaderMaterial).shader == Storm.DROP_SHADER and drops.amount == Storm.DROPS,
		"caen gotas (rayas), las de siempre")
	_check(is_equal_approx(drops.lifetime, 0.75) and drops.direction == Storm.FALL_DIR and is_equal_approx(drops.initial_velocity_max, 28.0),
		"a la velocidad de siempre")
	var rain_curtains := 0
	for c in storm.rain[0].get_children():
		if c is MeshInstance3D and (((c as MeshInstance3D).mesh as CylinderMesh).material as ShaderMaterial).shader == Storm.CURTAIN_SHADER:
			rain_curtains += 1
	_check(rain_curtains == 2, "con sus cortinas de lluvia")
	var wm := (m.get_node("Water") as Water).shader_material()
	_check(is_equal_approx(wm.get_shader_parameter("rain_ripples"), 1.0), "las gotas pegan en el mar")
	_check(wm.get_shader_parameter("foam_color") == WaterPalette.colors(WaterPalette.STORM, WaterPalette.SEA).foam_color,
		"el agua tiene los colores de la tormenta del mar")
	var sky := _sky(m)
	_check(sky.get_shader_parameter("zenith_color") == Color(0.17, 0.19, 0.24)
		and sky.get_shader_parameter("island_color") == Color(0.12, 0.17, 0.18) and _num(m, "polar") == 0.0,
		"el cielo es el gris oscuro de siempre, con sus islas")
	var env := (m.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(env.fog_light_color == Color(0.42, 0.46, 0.52) and is_equal_approx(env.fog_density, 0.0065)
		and env.ambient_light_color == Color(0.62, 0.66, 0.74), "la bruma y la luz, también")
	var rain := load("res://assets/audio/sfx/rain_loop.wav") as AudioStreamWAV
	_check((storm._rain_sound.stream as AudioStreamWAV).data == rain.data and is_equal_approx(storm._rain_sound.volume_db, -11.0),
		"se escucha la lluvia")
	_check(((storm.veils[0].material as ShaderMaterial).get_shader_parameter("veil")) == null, "el velo gris es el de siempre")
	storm.strike()
	var flashed := false
	for i in int(1.0 * FPS):
		if storm.flash > 0.3:
			flashed = true
		await process_frame
	_check(flashed and storm.strikes >= 1 and is_equal_approx(storm.gust, 0.0), "hay rayos (y no ráfagas de nieve)")
	await _close(m)


## Después de una carrera en el hielo (de noche y con nevada), la próxima en
## otro mapa arranca limpia, y nada se va acumulando.
func _test_clean_restart() -> void:
	print("Después del hielo, todo limpio:")
	var counts: Array[int] = []
	for i in 3:
		var m := await _open(true, NIGHT, STORM)
		await _wait(0.3)
		await _close(m)
		await _wait(0.2)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	_check(counts[2] - counts[1] <= 2, "entre carreras con nevada no se acumulan nodos (%d -> %d)" % [counts[1], counts[2]])
	var fresh: Node = load("res://main.tscn").instantiate()
	var fresh_sky := (fresh.get_node("WorldEnvironment") as WorldEnvironment).environment.sky.sky_material as ShaderMaterial
	var clean := true
	for k: String in ["polar", "aurora", "zenith_color", "island_color", "island_snow_color", "horizon_color", "cloud_coverage"]:
		if fresh_sky.get_shader_parameter(k) != null:
			clean = false
	_check(clean, "el cielo de la escena quedó sin tocar (lo polar va siempre en copias)")
	var fresh_env := (fresh.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(fresh_env.fog_light_color == Color(0.93, 0.9, 0.96) and is_equal_approx(fresh_env.ambient_light_energy, 0.45),
		"y la niebla y la luz de día, también")
	fresh.free()
	var sea := await _open(false, DAY, SUNNY)
	_check(not (sea.get_node("Horizon") as Horizon).polar and (sea.get_node("Course") as Course).storm == null
		and _num(sea, "aurora") == 0.0, "la carrera siguiente en el mar: sin hielo, sin nevada y sin aurora")
	var left := 0
	for cam in (sea.get_node("Views") as SplitScreen).cameras:
		if cam.get_node_or_null("Rain") != null:
			left += 1
	_check(left == 0, "sin copos colgando de las cámaras")
	await _close(sea)
