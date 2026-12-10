class_name RingPenguinLook
extends RingJumpLook
## Pingüinos que saltan en arco por arriba del lugar por donde se pasa: lo
## que son los delfines en los demás mapas, en los de hielo. Cómo saltan, las
## estelas y los chapuzones: ver RingJumpLook (lo comparten con los
## delfines); el pingüino, PenguinModels (el que va estirado: "dive").
## Sin contorno (regla de los mapas: el contorno es solo para los personajes).
##
## Son más chicos que un delfín: van de a más, seguidos, y entre todos
## dibujan el arco por el que se pasa.
##
## Diseños (`variant`):
## 1. En fila: cuatro por el mismo arco, uno atrás del otro.
## 2. Se cruzan: dos filas de tres, una de cada lado, que se cruzan arriba.
## 3. Colonia: seis que saltan para el mismo lado en tres arcos pegados, de a
##    tandas.

## Tamaño de los pingüinos (más grandes que los del público: se tienen que
## ver de lejos).
const PENGUIN_SCALE := 1.45


func build() -> void:
	animal_name = "Penguin"
	trail_radius = 0.24
	label_height = 7.0
	catch_radius = CATCH
	catch_top = 4.5
	var s := SPAN
	# (Todos para el mismo lado o en arcos separados: así nunca chocan entre ellos.)
	match variant:
		1:
			for k in 4:
				_jump(Vector3(-s, 0, 0), Vector3(s, 0, 0), 4.9, 1.5, 0.5, 0.5 * k)
		2:
			for k in 3:
				_jump(Vector3(-s, 0, 0.9), Vector3(s, 0, 0.9), 5.1, 1.5, 0.6, 0.7 * k)
				_jump(Vector3(s, 0, -0.9), Vector3(-s, 0, -0.9), 4.5, 1.5, 0.6, 0.7 * k + 0.35)
		3:
			for k in 6:
				var lane := k % 3
				@warning_ignore("integer_division")
				var turn := k / 3
				_jump(Vector3(-s, 0, 1.5 * (lane - 1)), Vector3(s, 0, 1.5 * (lane - 1)),
					4.6 + 0.35 * (lane % 2), 1.45, 0.55, 0.22 * lane + 1.0 * turn)


func _jump(from: Vector3, to: Vector3, height: float, air: float, under: float, offset: float) -> Jump:
	return add_jump(PenguinModels.mesh(PenguinModels.DIVE), PENGUIN_SCALE, 0.5 * PenguinModels.LENGTH * PENGUIN_SCALE,
		from, to, height, air, under, offset)
