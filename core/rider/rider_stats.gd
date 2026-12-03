class_name RiderStats
extends Resource
## Valores de balance del Rider. Se editan en rider_stats.tres sin tocar código.

@export_group("Movimiento")
## Velocidad máxima acelerando a fondo (m/s).
@export var max_speed: float = 13.0
## Aceleración con W / stick arriba (m/s²).
@export var acceleration: float = 6.0
## Frenado al soltar el acelerador (m/s²).
@export var coast_decel: float = 2.5
## Frenado con S / stick abajo (m/s²).
@export var brake_decel: float = 9.0
## Velocidad de giro con el stick a fondo (radianes por segundo).
@export var turn_speed: float = 1.3
## Qué tan rápido responde el giro (más alto = más directo).
@export var steer_response: float = 3.5

@export_group("Salto y olas")
@export var gravity: float = 20.0
## Velocidad hacia arriba de un salto sin cargar (toque rápido) (m/s).
@export var jump_speed_min: float = 4.7
## Velocidad hacia arriba con el salto cargado al máximo (m/s).
@export var jump_speed_max: float = 7.83
## Tiempo manteniendo ESPACIO para cargar el salto al máximo (s). Al llegar, salta solo.
@export var jump_charge_time: float = 1.0
## Velocidad hacia arriba en el modo "tocar para saltar" (m/s).
@export var jump_speed_tap: float = 7.27
## Modo olas: velocidad del saltito en agua plana (m/s); ~40 cm de alto.
@export var hop_speed: float = 4.47
## Modo olas: el "pop" multiplica el impulso con el que te lanza la ola.
@export var pop_mult: float = 1.35
## Modo olas: velocidad hacia arriba que suma el pop además del multiplicador (m/s).
@export var pop_extra: float = 1.12
## Modo olas: segundos que se recuerda el A apretado subiendo la ola (y
## después del lanzamiento en los que todavía vale el pop).
@export var pop_window: float = 0.12
## Modo olas: segundos después de que la ola lo lanzó en los que todavía vale el
## pop (coyote time). Sale igual que si lo hubiera hecho justo al despegar.
@export var pop_coyote: float = 0.25
## En los saltos enormes (al salir de la ola con turbo) el pop suma menos: entre
## estas velocidades de salida (m/s) pasa de sumar todo a sumar pop_big_scale.
@export var pop_big_from: float = 13.0
@export var pop_big_to: float = 22.0
@export var pop_big_scale: float = 0.75
## Velocidad hacia arriba subiendo una ola para que A cuente como pop (m/s).
@export var pop_min_climb: float = 1.5
## Velocidad vertical mínima para que una ola te lance al aire (m/s).
@export var min_launch_speed: float = 4.5
## Multiplica la velocidad hacia arriba al salir despedido de una ola.
@export var wave_launch_boost: float = 1.12
## Multiplicador de giro en el aire.
@export var air_turn_factor: float = 0.5
## Apretando abajo en el aire: cae más rápido. Aceleración hacia abajo que se
## suma a la gravedad (m/s²; si iba subiendo, frena la subida enseguida)...
@export var dive_accel: float = 45.0
## ...hasta esta velocidad de caída (m/s; después sigue solo la gravedad).
@export var dive_max_speed: float = 20.0

@export_group("Truco")
## Tiempo manteniendo A en el aire antes de que empiece a girar la tabla (s).
@export var trick_hold_delay: float = 0.12
## Velocidad de giro de la tabla en el truco (radianes por segundo).
@export var trick_spin_speed: float = 20.0
## Nitro que carga por segundo girando (1.0 = barra llena).
@export var trick_nitro_rate: float = 0.5
## Estilo de trucos SOLTAR: al soltar A a mitad de un truco, la tabla vuelve
## a su lugar así de rápido (veces la velocidad del truco). Es solo para
## verse: ya no cuenta.
@export var trick_release_speed_mult: float = 3.0
## Estilo de trucos LIMPIO_JUSTO: aterrizaje justo (todavía desequilibrado).
## Se queda con esta parte de la velocidad y del nitro del salto.
@export var trick_sloppy_speed_mult: float = 0.6
@export var trick_sloppy_nitro_mult: float = 0.5
## Estilo LIMPIO_JUSTO: cada tiempo completo (cada x del contador, cuando
## suena el "cling") es un punto limpio para soltar. Soltar hasta esto después
## (en tiempos de truco; 0.32 = ~100 ms) es limpio (no se desequilibra)...
@export var trick_cut_clean_units: float = 0.32
## ...y soltar hasta esto antes (0.22 = ~70 ms) cuenta ese tiempo como hecho
## y también es limpio (se suelta siguiendo el ritmo, no reaccionando).
@export var trick_cut_early_units: float = 0.22
## Estilo LIMPIO_JUSTO: cuánto tarda en acomodarse al soltar fuera de esos
## momentos (s): del mínimo (recién pasado un tiempo) al máximo (a punto de
## completar el siguiente).
@export var trick_recover_min: float = 0.2
@export var trick_recover_max: float = 0.45

@export_group("Turbo y motivación")
## Multiplica la velocidad máxima con el turbo.
@export var turbo_speed_mult: float = 1.3
## Multiplica la aceleración con el turbo.
@export var turbo_accel_mult: float = 2.5
## Duración de cada ráfaga de turbo (s). Cada toque gasta una carga (1/3 de la barra).
@export var turbo_burst_time: float = 1.5
## Duración del mini sprint automático (motivación) (s).
@export var motivation_time: float = 1.3
## Multiplica la velocidad máxima durante la motivación.
@export var motivation_speed_mult: float = 1.3
## Nitro que da pasar por un círculo de velocidad.
@export var ring_nitro: float = 0.25
## Si una ola te lanza mientras usás el turbo, el impulso hacia arriba se multiplica.
@export var turbo_launch_mult: float = 2.2
## Turbo en el aire: empujón hacia arriba, una sola vez por salto (m/s).
## Después la gravedad es la normal (no flota).
@export var air_turbo_kick: float = 5.5
## "Aire fino": desde esta altura sobre el agua (m) el impulso hacia arriba
## se va perdiendo de a poco y el turbo empuja cada vez menos.
@export var air_soft_height: float = 4.38
## Altura (m) a la que el turbo ya no empuja nada y el frenado es pleno.
## No es un techo duro: la subida se va frenando y el salto hace la curva.
@export var air_max_height: float = 7.5
## Frenado extra de la subida en el aire fino (veces la gravedad, al máximo).
@export var air_thin_gravity: float = 1.5
## Frenado extra proporcional a la velocidad de subida (por segundo, al máximo).
@export var air_thin_drag: float = 2.5

@export_group("Rebufo (ir por la estela de otro)")
## Con el rebufo al máximo, la velocidad que lleva (con turbo, motivación o
## sin nada) se multiplica por esto (1.5 = x1.5).
@export var slipstream_speed_mult: float = 1.5
## Segundos en la estela de otro para llegar al máximo (sube de a poco).
@export var slipstream_build_time: float = 3.0
## Al salir de la estela, el bonus se mantiene este tiempo (s): para pasar al
## de adelante por el costado sin que te tire con el derrape.
@export var slipstream_hold_time: float = 2.0
## Después, el bonus se apaga en este tiempo (s).
@export var slipstream_fade_time: float = 1.0
## Cuánto dura la estela que cuenta (s): como la que se ve (BoardTrail.lifetime).
@export var slipstream_wake_time: float = 2.6
## Medio ancho de la estela recién hecha (m, a cada lado de por donde pasó)...
@export var slipstream_half_width: float = 1.0
## ...y cuánto se abre por segundo (m), como la que se ve.
@export var slipstream_spread: float = 0.9
## Yendo más lento que esto (m/s) no deja estela que cuente.
@export var slipstream_min_speed: float = 6.0

@export_group("Handicap (los de atrás se acercan)")
## Distancia al primero (m, medida por la pista sumando las vueltas) a la que el
## handicap llega al máximo. Una vuelta mide ~515 m: con una vuelta de atraso
## ya es el máximo.
## Pasada esta parte de la primera barra de nitro (0.65 = 65 %), se termina de
## llenar sola (solo la primera).
@export var first_charge_autofill: float = 0.65
## Cuánto de la barra se llena por segundo al completarse sola.
@export var first_charge_fill_rate: float = 0.12
@export var catchup_full_gap: float = 120.0
## Multiplicador máximo del nitro que se gana (círculos y trucos).
@export var catchup_nitro_mult: float = 1.6
## Nitro que se carga solo por segundo con el handicap al máximo.
@export var catchup_nitro_trickle: float = 0.02
## Cuánto más alto salta (olas, pop, saltito) con el handicap al máximo (0.35 = +35%).
@export var catchup_jump_bonus: float = 0.15
## Velocidad máxima extra con el handicap al máximo (0.2 = +20%).
@export var catchup_speed_bonus: float = 0.08
## Tolerancia al caer de un truco con el handicap al máximo (estilos de
## trucos SOLTAR y LIMPIO_JUSTO): si le falta
## menos que esto para tocar el agua (s) y sigue con A apretada, el juego
## suelta el truco solo y aterriza bien.
@export var catchup_trick_grace: float = 0.1
## Lo mismo para el estilo de trucos TERMINAR: radianes que le pueden faltar
## al giro al caer para que igual cuente como bien hecho (~35°).
@export var catchup_trick_grace_angle: float = 0.6

@export_group("Derrape")
## Velocidad mínima para poder derrapar (m/s).
@export var drift_min_speed: float = 6.0
## Si baja de esta velocidad, el derrape termina (m/s).
@export var drift_end_speed: float = 3.0
## Cuánto frena derrapando (m/s²).
@export var drift_decel: float = 4.0
## Largo del cono de agua hacia atrás (m). La cortina de agua (DriftSpray)
## toma este largo: lo que se ve es lo que pega.
@export var drift_range: float = 4.5
## Apertura del cono (grados a cada lado). Al final del cono, cada costado
## llega a 0,5 + drift_range * tan(apertura) m del centro (~2,1 m).
@export var drift_cone_half_angle: float = 20.0

@export_group("Caída y levantarse")
## Cuánto llena la barra cada pulsación (1.0 = barra llena: subirse y pararse).
## 1/6: con 6 pulsaciones estás de pie. La barra nunca baja.
@export var mash_fill_per_press: float = 0.167
## Duración de la animación de subirse a la tabla (s).
@export var climb_time: float = 0.45
## Tiempo tras pararse en el que A no salta (para que el spam no te haga saltar).
@export var stand_jump_lock: float = 0.4
## Frenado al caer al agua viniendo rápido (m/s²).
@export var water_drag: float = 9.0
## Frenado suave mientras se rema acostado (m/s²).
@export var paddle_drag: float = 1.2
## Velocidad que suma cada pulsación estando acostado (remar).
@export var paddle_impulse: float = 0.6
## Velocidad máxima remando.
@export var paddle_max_speed: float = 3.0
## Multiplicador de giro estando acostado.
@export var prone_turn_factor: float = 0.6
