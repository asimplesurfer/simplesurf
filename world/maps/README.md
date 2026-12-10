# Mapas

> **Para subir un mapa desde el editor sin tocar código: ver [COMO_SUBIR_UN_MAPA.md](COMO_SUBIR_UN_MAPA.md).**

Cada mapa es un archivo `.json` en esta carpeta. **Agregar un mapa = agregar un
archivo**: el juego lee la carpeta y lo muestra en el menú. No hay que tocar
código, salvo que el mapa necesite una pieza que todavía no existe.

El editor de mapas lee y escribe este mismo formato. Es un artefacto en Claude:
https://claude.ai/artifact/AWpL9C2N5dKRnid5Fdxyo7. Su código está en
`tools/map_editor/`. Las piezas no se escriben en el editor: salen del código
del juego (la constante `EDITOR` de cada pieza) cuando se arma con
`python3 tools/map_editor/build.py`. Después de un cambio en mapas o piezas,
Claude lo arma y lo vuelve a publicar.

El mismo editor está también **dentro del juego** (en la web): en el menú
principal, **Editor de mapas** (tecla M), o directo con la dirección del juego
terminada en `?editor`. Ahí se puede probar el mapa al toque, sin subirlo:

- **Probar con bots** (Ctrl+Enter) o **Probar solo** (Ctrl+Shift+Enter) arranca
  una carrera en el mapa tal como está. Si tiene algo mal, no arranca y dice qué.
- En la carrera, **Esc** vuelve al editor, que quedó como estaba; **R** empieza
  de nuevo y **Enter** pausa.
- La prueba no guarda nada: ni el mapa, ni récords. El mapa en el que se está
  trabajando queda en el navegador (borrador); para llevarlo al juego,
  **Descargar mapa** y pasárselo a Claude (o subirlo, ver
  [COMO_SUBIR_UN_MAPA.md](COMO_SUBIR_UN_MAPA.md)).
- Ahí no está **Guardar para el juego** (esa base solo existe en Claude).

Para pasar un mapa del editor (el artefacto) al juego:

1. En el editor, tocar **Guardar para el juego**.
2. Claude lo lee de la base del editor (colección `maps`, campo `json`), lo
   revisa, lo guarda como `world/maps/<id>.json` y corre los tests.

También se puede usar **Ver JSON** y pegar el archivo a mano. Un mapa de acá se
puede abrir en el editor para cambiarlo.

Los guardados que ya no sirven se borran con **Borrar**, en la lista
**Guardados para el juego** del editor (cada uno dice si es igual al del juego,
distinto o si no está en el juego). Borrarlos no cambia el juego. Un mapa nuevo
o importado que no se guardó queda como **Borrador** en el menú de mapas; se
tira con **Descartar este borrador**, en el panel Mapa.

## El archivo

```jsonc
{
  "format": 1,              // versión del formato
  "id": "tropical",         // nombre interno (igual al del archivo)
  "name": "Tropical",       // como se ve en el menú
  "order": 4,               // número del mapa (ver abajo)
  "laps": 2,
  "path": [                 // recorrido, en el sentido de la carrera
    [215, 0],                                        // punto con curva automática
    {"p": [200, -85], "in": [10, -20], "out": [-10, 20]}  // punto con manijas
  ],
  "smoothing": 60,          // cuánto se redondean las curvas
  "half_width": 20,         // mitad del ancho de la pista (m)
  "ring_count": 14,         // círculos de nitro que se reparten al azar
  "rock_count": 12,         // rocas sobre la pista
  "pieces": [               // islas, géiseres, cuevas... (ver Piezas)
    {"type": "tropical_island", "shape": [[300, -40], [360, 0], [300, 40]]},
    {"type": "geyser", "x": -85.2, "z": -44.4, "phase": 0}
  ]
}
```

- **Coordenadas**: metros, vistas desde arriba. `x` hacia la derecha, `z` hacia abajo.
- **Nombre del archivo y `order`**: el juego guarda el mapa elegido y los
  récords de contrarreloj por el nombre del archivo, con el número (`order`) al
  lado como salvavidas. Se puede cambiar el número (reordenar el menú) o el
  nombre del archivo, de a uno por vez: el otro sirve para encontrar los datos
  y se actualizan solos. Dos mapas no pueden tener el mismo número; uno nuevo
  lleva el siguiente libre.
- **Récords y cambios de pista**: un récord vale solo en la pista donde se hizo.
  Si cambian el recorrido (más de unos 3 m), las vueltas o el ancho, los
  récords de antes quedan archivados y se empieza de cero; si la pista vuelve a
  ser la de antes, vuelven. Las islas, piezas, rocas y aros no cuentan.
- **Recorrido**: es cerrado (el último punto se une con el primero). La largada
  está en el primer punto. Cada punto puede tener manijas Bézier, relativas al
  punto, como en Illustrator o Figma:
  - Sin `in`/`out`: la manija es automática y la curva pasa suave por los vecinos.
  - `[0, 0]`: sin manija, el tramo llega recto (esquina).
  - Otro valor: el tramo se curva hacia donde apunta la manija.

  Después, el juego redondea un poco todo (`smoothing`), para que no queden
  esquinas imposibles de doblar.
- **Agrandar o achicar todo el mapa** (en el editor, **Ctrl+A**): elige todo y
  se agranda o achica arrastrando una esquina del recuadro, con "Achicar /
  Agrandar 10 %" o escribiendo el largo de la vuelta. La pista conserva su forma
  y **su ancho no cambia** (`half_width` queda igual). Lo que está cerca de la
  pista (islas, orillas, aros, controles) queda a la misma distancia de ella y
  lo de lejos se acerca o se aleja con todo; las piezas no cambian de tamaño.
  La selva muy pegada a la pista (o entre caminos alternativos) conviene
  rehacerla después con **Agregar borde**.
- **Recta de la meta** (`start`, opcional, recomendada): `{"x", "z", "angle",
  "back", "front", "bend"}`. La largada va en una recta de `back` metros antes
  y `front` después de la meta (40 y 60 por defecto), en la dirección `angle`
  (grados: 0 = +x, 90 = -z). `bend` (de -10 a 10 grados) la curva apenas. La
  pista sale de la punta de adelante, pasa por los puntos de `path` y vuelve
  por la de atrás. El suavizado no toca la recta, así los surfistas arrancan
  mirando hacia donde va la pista. Sin `start`, la meta va en el primer punto.
- **Pista de ida y vuelta**: con `start` y un solo punto en `path` (como "Ida
  y vuelta"). Es un solo carril derecho, en la línea de la recta de la meta:
  se va hasta una punta, se da la vuelta y se vuelve por el mismo carril. Una
  punta queda a la altura del punto y la otra en la punta de la recta del otro
  lado. Las corcheras rodean el carril como un óvalo (medio círculo en cada
  punta) y no dejan salir. La recta va derecha (sin `bend`) y no se suaviza.
  Con un punto de control en cada punta, hay que llegar hasta el fondo.
- **Caminos alternativos** (`branches`, opcional): bifurcaciones. Cada uno
  sale de un punto del recorrido y vuelve a entrar en otro más adelante:
  `{"from": 2, "to": 5, "path": [[x, z], ...]}` (`from` y `to` son el número
  de punto en `path`, contando desde 0; los puntos del camino pueden tener
  manijas como los del recorrido). Varios con las mismas puntas = varios
  caminos en el mismo tramo. Reglas:
  - `from` < `to`: un tramo con varios caminos no puede pasar por la meta.
  - Los caminos se pueden pisar en parte (uno sale antes de que vuelva otro):
    en cada vuelta se toma uno de ellos.
  - Los caminos se pueden cruzar entre sí (como una X): ahí las corcheras se
    abren solas y se puede pasar de uno al otro.

  En el juego, el avance por un camino cuenta como el tramo que reemplaza
  (vueltas y posiciones no cambian), las corcheras se abren donde se separa,
  los aros y rocas se reparten también por ahí (según su largo) y los bots
  eligen un camino en cada vuelta (los mejores, más seguido el más corto).
  En el editor: herramienta **Camino alternativo** (B).
- **Aros de nitro**: los que se ponen a mano son piezas `nitro_ring` (ver
  Piezas): siempre salen en ese lugar, mirando hacia donde va la carrera. Además,
  el juego reparte `ring_count` aros al azar (con semilla fija: siempre los
  mismos, pero no se sabe dónde caen). En el editor, **Pasar los aros al mapa**
  (panel Mapa) convierte los del azar en piezas para moverlos de a uno y deja
  `ring_count` en 0. Las rocas van igual: las puestas a mano son piezas `rock` y
  además el juego reparte `rock_count` al azar (esquivan los aros y las otras
  rocas); **Pasar las rocas al mapa** las convierte en piezas y deja
  `rock_count` en 0.
- **Mostrar u ocultar** (en el editor): arriba del mapa, un botón por tipo
  (aros, rocas, puntos de control). Lo escondido no se ve ni se toca en el
  editor; en el juego sale igual.
- **Para dónde salen**: la flecha amarilla de la meta. **Dar vuelta la largada**
  (panel Mapa o Recta de la meta) hace que salgan para el otro lado por la
  misma pista: da vuelta la recta, el orden de los puntos, los caminos
  alternativos y los puntos de control.
- **Agua** (`water`, opcional): `"mar"` (la de siempre), `"rio"` (más oscura
  y verdosa, para mapas de selva) o `"hielo"` (azul fría y honda, para mapas
  polares). Los climas (atardecer, noche, tormenta) cambian cualquiera de las
  tres a partir de su base (ver `world/water/water_palette.gd`). El agua
  también dice de qué ambiente es el mapa: ver **Mapas de hielo** más abajo.
- **Sin `path`**: la pista es un anillo de radio `ring_radius` alrededor del
  centro del mapa (0, 0), como el mapa "Anillo". Una isla en el medio es
  opcional: se dibuja como cualquier otra.
- **Islas**: todas son piezas `tropical_island` (ver abajo). Ya no hay islas
  redondas aparte (`islands`): un mapa que las tenga no se carga. El editor
  las pasa solo a islas tropicales redondas al importarlo.

## Piezas

Una pieza es algo especial que el mapa pone en un lugar. Cada una es un archivo
en `world/pieces/`, y `type` es el nombre de ese archivo. Los demás valores son
sus parámetros: lo que no se escribe queda con su valor por defecto. La misma
pieza se puede repetir todas las veces que haga falta.

| Pieza | Qué es | Parámetros |
|---|---|---|
| `nitro_ring` | Aro de nitro puesto a mano: pasar por el medio carga nitro. Mira solo hacia donde va la carrera ahí (también en un camino alternativo). Tiene que estar sobre la pista | `x`, `z`; `look` (un diseño de `RingLook.NAMES`: `"delfines1"`..`"delfines5"`, `"arco1"`, `"arco3"`, `"arco4"`; en los mapas de hielo, `"pinguinos1"`..`"pinguinos3"` (pingüinos que saltan: centro más grande, nada para chocar) y `"hielo1"`..`"hielo3"` (arcos de hielo: el centro da nitro, el hielo tira y deja del otro lado, adentro el agua está quieta); sin `look`, automático: el que le toca en el reparto del mapa (de su ambiente) y entra ahí) |
| `rock` | Roca puesta a mano: chocarla tira de la tabla (saltando se esquiva). Las del azar (`rock_count`) la esquivan | `x`, `z`; `size` (radio, de 0.5 a 8 m; 2 si no dice), `shape_seed` |
| `grandstand` | Tribuna con público puesta a mano (gradas con techo de paja). Más larga, más gente; las olas grandes se apagan antes de llegar | `x`, `z`; `angle` (grados; la gente mira a +Z con 0), `length` (de 8 a 80 m; 22 si no dice), `shape_seed` |
| `crowd_boat` | Barco con gente puesto a mano. Más largo, más gente | `x`, `z`; `angle` (igual que la tribuna), `length` (de 4 a 24 m; 6.4 si no dice), `shape_seed` |
| `buoy` | Boya grande suelta, puesta a mano (una marca: no se choca) | `x`, `z`; `color` (roja si no dice) |
| `no_buoy` | "Acá no van boyas": saca las boyas grandes automáticas de la corchera que caen adentro del círculo (la corchera no cambia) | `x`, `z`; `radius` (de 1 a 200 m; 5 si no dice) |
| `checkpoint` | Punto de control: la vuelta cuenta solo si se pasa por todos (ver abajo) | `x`, `z` |
| `geyser` | Géiser que explota cada tanto y lanza al que pasa | `x`, `z`; `phase`, `calm`, `warn`, `erupt` (s), `launch_speed` |
| `rock_arch` | Arco de roca de paisaje, se pasa por debajo | `x`, `z`; `angle` (grados), `span`, `height`, `shape_seed`, `stone_color`, `moss_color` |
| `shipwreck` | Barco hundido de paisaje | `x`, `z`; `angle` (grados), `size` |
| `waterfall` | Cascada que se atraviesa: moja la pantalla y frena un poco | `x`, `z`; `angle` (grados), `width`, `height`, `color`, `drag` |
| `tropical_island` | Isla tropical dibujada como figura: arena, selva, palmeras, helechos y arbustos. Se choca | `shape`; `beach_width`, `palm_density`, `rocks`, `crowd`, `sand_color`, `grass_color`, `leaf_color`, `shape_seed` |
| `jungle_canopy` | Techo de selva dibujado como zona: árboles gigantes de las orillas que cruzan por arriba del río y tapan el cielo (con agujeros de luz, haces y manchas de sol). Bajo el techo no se salta más que sus hojas. Si toda la pista va abajo, luz y bruma de selva en todo el mapa y selva hasta el horizonte (ver abajo) | `shape`; `ceiling`, `leaf_color`, `horizon`, `shape_seed` |
| `calm_zone` | Zona sin olas dibujada como figura: adentro no nacen olas grandes y las que llegan se van achicando en una franja de afuera hasta apagarse en el borde (como en la tribuna o en el hueco de un arco que se choca). En el juego no se ve: solo cambia el agua | `shape`; `fade` (m de la franja, 4 o más; 15 si no dice) |
| `jungle_bank` | Orilla de selva dibujada como figura: barro que entra al agua, suelo de selva con árboles de jungla, bambú, helechos y plantas de hojas grandes (para mapas de río). Se choca. Puede rodear todo el río (ver abajo) | `shape`; `bank_width`, `tree_density`, `bamboo`, `mud_color`, `ground_color`, `leaf_color`, `shape_seed` |
| `light_string` | Guirnalda de luces entre dos islas tropicales: cables atados a palmeras de cada una, con focos que se prenden de noche (y al atardecer) | `a`, `b` (un punto en cada isla); `lines` (1 a 20), `style` (`"calida"`, `"fria"` o `"navidad"`) |
| `island_split` | Dividir isla: línea abierta que parte en dos (o más) las islas tropicales y los glaciares que cruza, con mar en el medio | `path`; `width` |
| `glacier` | Glaciar dibujado como figura: una orilla baja de nieve y, más adentro, paredes de hielo con nieve arriba, bloques al pie, agujas y placas que flotan alrededor. Con altura 0 es una isla de hielo chata (para el público); alto y lejos, un glaciar de fondo. Se choca | `shape`; `height` (m: 0, 7, 15, 28 o 50 en el editor), `shore_width`, `spires`, `crowd`, `shape_seed` |
| `iceberg` | Témpano: un bloque de hielo grande que flota, fuera de la pista (al lado es un obstáculo de la orilla; lejos, paisaje). Se choca | `x`, `z`; `size` (de 3 a 80 m; 10 si no dice), `shape_seed` |
| `ramp` | Rampa que flota sobre la pista: se sube por la parte baja y en la punta se sale volando (se pueden hacer trucos). Da lo mismo que un aro de nitro: nitro y motivación. Atrás y a los costados de la parte alta se choca. Sube, baja y se ladea con las olas. Mira sola hacia donde va la carrera; tiene que quedar entera adentro de la pista | `x`, `z`; `size` (0 chica, 1 normal, 2 grande; 1 si no dice), `reverse` (`true`: mira para el otro lado) |
| `rock_formation` | Roca o cueva dibujada como figura (ver abajo) | `shape`; `height`, `ceiling`, `opening`, `opening_width`, `skylights`, `stone_low`, `stone_high`, `grass_color`, `moss_color`, `glow_color`, `darkness`, `adapt_time`, `shape_seed` |

Los colores se escriben como en la web: `"#8a6d5a"`.

Si un mapa pide una pieza que no existe, le falta un parámetro obligatorio o
tiene uno mal escrito, el juego lo avisa al cargar. Los tests (`test_maps`)
revisan que todos los mapas de la carpeta estén bien escritos.

### Puntos de control (`checkpoint`)

Para mapas donde se podría cortar camino, por ejemplo un ocho (la pista se
cruza consigo misma y en el cruce se puede doblar y saltearse un lazo). Con
puntos de control, la meta cuenta la vuelta solo si se pasó por todos.
En el editor se ponen con la herramienta **Punto de control** (tecla C, o el
botón **Poner puntos de control** del panel Mapa): se toca la pista en el orden
de la carrera (1, 2, 3...) y la herramienta queda puesta hasta tocar V.


- **Van numerados**: el número es el orden en el mapa (el orden en que se
  ponen en el editor, que también se puede cambiar), en el sentido de la
  carrera desde la meta. **Solo cuenta el que te toca**: pasar por otro no hace
  nada.
- Se pasa cruzando, hacia adelante, la línea que atraviesa la pista en ese
  lugar, por cualquier parte del ancho (no hace falta tocar la luz).
- **En un cruce también se puede poner**: la pista pasa dos veces por ahí y el
  número dice cuál de las dos pasadas es (la primera que viene después del
  control anterior). En el Ocho, el 2 es el cruce bajando y el 6, subiendo.
- El que corta no avanza en las posiciones más allá del control que le falta;
  si llega a la meta sin él, la vuelta no cuenta y el HUD dice "¡Te falta un
  control!".
- Se ve solo la luz del próximo control de cada jugador (en su pantalla), con
  un número chico de los metros que faltan: es la guía. Blanca de día, turquesa
  a la tarde, dorada de noche. Con todos pasados, la guía es la meta. En el
  minimapa, el próximo va marcado grande y el que le sigue, tenue.
- **Los bots van hacia su próximo control**: se ubican en el tramo de la pista
  entre el último que pasaron y el que les toca, así en un cruce siguen derecho.
- No van en un tramo con caminos alternativos (el que va por el otro no lo
  pasaría) y tienen que ir en el orden de la carrera. El validador y el editor
  lo revisan.

Los mapas sin puntos de control cuentan las vueltas (y guían a los bots) como
siempre.

### Rocas y cuevas (`rock_formation`)

Se dibujan como una figura cerrada, con los mismos puntos y manijas que el
recorrido (`shape`). Lo que hacen depende de dónde se dibujan:

- **Si tapan la pista**, esa parte es una cueva:
  - Un túnel del ancho de la pista, con techo a `ceiling` metros.
  - Agua turquesa que brilla y paredes oscuras teñidas de turquesa abajo.
  - Haces de sol por los agujeros del techo (`skylights`: puntos [x, z]).
  - Los ojos se acostumbran: al entrar se ve casi negro y de a poco aparece
    todo; al salir hay un fogonazo de luz. Es por jugador.
  - Con el techo bajo no se puede saltar hasta el techo: se sube más despacio y
    se frena antes de tocarlo.
- **Si no tocan la pista**, es una roca grande de paisaje. Con `opening: true`
  tiene un arco abajo por donde se ve el mar.
- **Si la tocan un poco**, las dos cosas a la vez.

El túnel siempre es del ancho de la pista: el borde de la figura no la angosta
(por ahora).

**Estilo buscado.** Las referencias son fotos de acantilados, arcos naturales y
cuevas marinas, llevadas al estilo low-poly del juego:

- **Afuera**: piedra en capas, rojiza y ocre abajo, clara (beige o gris) arriba,
  con un poco de pasto arriba y musgo o algas en la base. Formas de peñasco
  alto, o arcos con el mar del otro lado.
- **Boca**: un arco irregular, bien oscuro adentro.
- **Adentro**: el agua es la luz. Turquesa brillante que tiñe las paredes de
  abajo; arriba la piedra queda cálida. Si hay agujeros en el techo, haces de sol.
- **Luz**: el contraste al entrar y al salir es parte de la experiencia (los ojos
  que se acostumban), en todas las cuevas de todos los mapas.

Para cambiar el clima de una cueva (volcánica...) se usan sus colores.

**En los mapas de hielo** la cueva es de hielo y está hecha con Blender
(`tools/models/cave.py` escribe `assets/models/cave/`; la arma
`world/pieces/lib/cave_builder.gd`): un túnel facetado azul con carámbanos,
el agua que brilla adentro, luz en las bocas y un arco de hielo en cada boca
que se funde con las paredes del glaciar. Pesa menos que la de piedra (sin
luces). Los colores de piedra no cambian nada ahí; `ceiling`, `skylights`,
`height` y `shape_seed` sí. En los demás mapas sigue la cueva de piedra de
siempre. El Glaciar tiene una, en la salida del fiordo del este.

### Islas tropicales y cortes

La isla tropical se dibuja como figura cerrada. Toda la figura es arena; más
adentro (a `beach_width` de la orilla, un poco irregular) empieza la selva.
Del lado que da a la pista la vegetación va tupida; atrás, más rala (pesa
menos y casi no se ve). En la orilla que mira a la pista hay público (gente
alentando, sillas, reposeras, toallas, sombrillas y banderas): `crowd` dice
cuánto (1 normal, 0 nadie, 2 el doble). Si el mapa no lo dice es automático:
hay público si la isla queda a menos de 20 m de la pista y no hay si está más
lejos (ahí no se ve y pesa).

Para partir una isla en dos se dibuja un corte (`island_split`): una línea
abierta que cruce la isla de mar a mar. Cada isla tropical que cruza queda
partida en islas independientes (cada una con su playa, su selva y sus
palmeras) y en el medio queda mar de `width` metros. Si la línea entra desde
el mar sin cruzarla entera, le hace una bahía. No importa en qué lugar de la
lista de piezas esté el corte: las islas lo buscan al prepararse (ver
`TropicalIslandPiece.prepare`).

### Mapas de hielo (glaciares y témpanos)

Un mapa con `"water": "hielo"` es un mapa polar. Además del agua (azul fría y
honda), el juego cambia solo lo que hace falta para que todo sea del mismo
lugar, sin que el mapa lo pida:

- Las rocas (`rock_count` y las piezas `rock`) son **bloques de hielo**. Se
  chocan igual que una roca.
- Los aros de nitro son **de hielo** (arcos de hielo y pingüinos que saltan en
  vez de delfines).
- El público va **abrigado**, con pingüinos alrededor, y la tribuna y los
  barcos, nevados.
- De noche hay **aurora boreal**, el horizonte es de montañas nevadas y la
  tormenta es una **nevada**.

El glaciar (`glacier`) se dibuja como figura cerrada, igual que una isla
tropical. Toda la figura es hielo: una orilla baja de nieve (`shore_width`) y,
más adentro, la pared de hielo con nieve arriba. `height` dice qué es:

- **0**: una isla de hielo chata, con lomas de nieve (para el público).
- **7 a 28**: un glaciar; con la pista al lado hace de pared (un fiordo, si
  hay uno de cada lado).
- **50**: una montaña de hielo, para el fondo.

En la orilla que mira a la pista hay público (`crowd`, igual que en la isla
tropical: automático si queda a menos de 20 m de la pista). Del lado de la
pista lleva bloques de hielo al pie y placas que flotan; arriba, agujas
(`spires`). De lejos y del lado que no se ve, todo más simple (pesa menos).
Un corte (`island_split`) también parte glaciares.

El público de la orilla va abrigado (gorros, camperas infladas) y con
pingüinos (ver `world/pieces/lib/polar_crowd.gd`): fiestas donde la pista pasa
más cerca y la orilla está libre (gente alentando, fotógrafos, fogata con
bancos, guirnalda, carpa, muñeco de nieve, pingüinos), rincones en los huecos
entre los bloques del pie, pingüinos en las placas y, en las islas chatas
(`height` 0), campamentos más adentro (iglú, fogata, carpa, colonia de
pingüinos). En los glaciares altos los bloques del pie ocupan casi toda la
orilla: para una fiesta conviene `shore_width` de 6 o más; con menos de 3,5 m
casi solo entran pingüinos.

El témpano (`iceberg`) es un punto: un bloque de hielo que flota, de `size`
metros. Va fuera de la pista: pegado a la corchera es un obstáculo de la
orilla (por ejemplo, del lado de adentro de una curva) y lejos, paisaje.

La rampa (`ramp`) es un punto sobre la pista. En los mapas de hielo es una
cuña de hielo; lo que hace es igual en todos los ambientes y su aspecto lo
elige `world/pieces/lib/ramp_look.gd` (para otro ambiente se suma ahí un
modelo, sin tocar la pieza). Las rocas y los aros del azar la esquivan, y los
bots la usan.

Los modelos de hielo salen de Blender por código y escriben
`assets/models/ice/` (ver `tools/models/ice_common.py`): `tools/models/ice.py`
(témpanos, bloques, agujas y placas) y `tools/models/ice_rings.py` (los arcos
de los aros) y `tools/models/ramp.py` (las rampas). Los pingüinos, de `tools/models/penguin.py` en
`assets/models/polar/` (ver `PenguinModels`). Después de rehacerlos:
`godot --headless --path . --import`. Los colores y el material del hielo de todo el
juego están en `world/pieces/lib/ice_look.gd`.

### Orillas de selva que rodean el río

Una orilla de selva (`jungle_bank`) puede encerrar todo el río: se dibuja de un
solo trazo, primero el borde de adentro (el que da al río), después un salto
hacia afuera y el borde de afuera al revés, volviendo por el mismo salto (no
importa si el salto de ida y el de vuelta se cruzan apenas). Queda como tierra
con un agujero: el río es agua, sin suelo ni árboles encima de la pista (ver
`world/pieces/lib/land_region.gd`). El Amazonas está hecho así.

En el editor, **Agregar borde** (O) las pone solas siguiendo la pista y todos
sus caminos alternativos, a la distancia que se elija de las corcheras:

- **Borde de la pista**: una franja de selva del ancho que se elija de los dos
  lados (los huecos angostos entre caminos quedan llenos; más lejos, agua).
- **En todos lados**: selva en todo lo que no es pista, alrededor del
  recorrido y en cada hueco entre caminos. Los huecos chiquitos de los cruces
  llevan la orilla más pegada a la corchera (2,5 m), así también tienen selva.

Sale una orilla por zona (la de afuera, con el salto al agujero del río) y
todas con la misma variante, así comparten los modelos de las plantas. Las
orillas que ya había se reemplazan (con sus colores) o se dejan, y entonces la
selva nueva va solo donde no toca ninguna. Las islas y rocas se rodean.

Con **Con techo de selva** además pone un techo de selva sobre todo el mapa.

### Techo de selva (`jungle_canopy`)

Una zona (figura cerrada, como una isla) donde el río va bajo la selva. Cada
pocos metros de pista, de un lado o del otro, crece en la orilla más cercana
(orilla de selva, isla o roca) un árbol gigante que se tira sobre el agua:
el tronco sube inclinado, las ramas cruzan por arriba de la pista y la copa
se junta con la de enfrente. Sin orilla cerca no hay árbol.

- **Techo** (`ceiling`, 13,5 m): lo más bajo de las hojas sobre el agua. Como
  en las cuevas, bajo el techo el salto llega hasta 4 m menos (la cámara, que
  va arriba del surfista, tampoco toca las hojas).
- **Luz**: cada unos 20 m de río hay un agujero en las hojas (por ahí se ve
  el cielo de la hora que sea), con su haz de sol del mismo ancho y su
  mancha de sol pintada en el agua (sigue las olas). Si toda la pista va
  bajo el techo, todo el mapa tiene la luz de selva: el sol entra apenas, la
  luz de alrededor es verdosa y tenue, la bruma es verde oscura y, de lejos,
  entre los troncos, no se ve el horizonte sino esa bruma.
- **Selva hasta el horizonte** (`horizon`, sí por defecto): alrededor de la
  tierra que rodea el río (el borde de tierra más grande que encierra la
  pista), suelo de selva que tapa el mar, árboles altos y al fondo una pared
  de selva. Así no parece una isla.

En el editor la zona se dibuja con su herramienta, se ve solo el contorno
(punteado) y se elige tocando el borde, no adentro.

Los árboles y plantas de la selva (los del techo, los de las orillas, los
helechos y las hojas grandes) están hechos con Blender: ver
`tools/models/jungle.py`.

La selva puede ir hasta 1,5 m de la corchera (el surfista no pasa de la
corchera y la orilla lo tira recién a 1,5 m del barro); lo demás que se
choca, hasta 4 m.

### Hacer una pieza nueva

1. Crear `world/pieces/<nombre>.gd`, que herede de `MapPiece`.
2. Sus variables son sus parámetros. Los que el mapa tiene que dar sí o sí van en
   `const REQUIRED := ["x", "z"]`.
3. Hacer lo que necesite, todo dentro de la pieza:
   - `build(course)`: construirse. Se llama apenas está el recorrido.
   - `finish(course)`: si necesita ver el mapa entero.
   - `affect_rider(course, rider)`: qué le pasa a un surfista que la toca.
     Devuelve `true` si eso corta el resto del paso, por ejemplo si se cayó.
   - `update(course, delta)`: algo que haga sola en cada paso.
   - `blocks_track(samples)`: si se choca, el punto de la pista que tapa (o
     `null`). Lo usa el validador de mapas antes de publicar.
   - Si es tierra: anotarse como `"ground"` en `prepare` y tener `ground_y(p)`
     y `outline()` (así el agua y las olas la tienen en cuenta).
4. Decir cómo se ve en el editor, con `const EDITOR := {...}`: su nombre,
   cómo se pone (`"place"`: `"point"`, `"shape"`, `"path"` o `"two_points"`),
   si se choca (`"solid"`) y la ayuda (`"hint"`). Cada parámetro lleva un
   comentario `##` arriba: es su etiqueta en el editor (o se da en
   `EDITOR.fields`, ver `MapPiece.editor_entry`). El editor la toma sola, con
   un botón y un dibujo genéricos; un ícono o un dibujo propio son opcionales
   (en `editor.src.html`). Un test revisa que no falte nada.
5. Sumarla a la tabla de arriba.

`Course` no sabe qué hace cada pieza: solo las arma y las llama.

## Tribuna y barcos con gente

Si el mapa no dice nada, el juego pone solo una tribuna cerca de la largada y
tres barcos con gente (ver `CrowdDirector`). Con `"auto_crowd": false` no los
pone: salen solo las piezas `grandstand` y `crowd_boat` del mapa. En el editor,
en el panel Mapa (Público), "Pasar la tribuna y los barcos al mapa" los deja
como piezas para moverlos, girarlos, alargarlos o sacarlos.

En los mapas de hielo la tribuna automática va, si entra, sobre la orilla de
nieve de un glaciar cerca de la largada (si no, en el agua), con techo nevado
y carámbanos; los barcos llevan gente abrigada y a veces un pingüino. Ningún
barco automático cae adentro de un témpano.

## Boyas

Las boyas grandes de la corchera salen solas cada 24 m en los dos bordes de la
pista y de los caminos alternativos (`CourseMarkers`). El editor las muestra
(calculadas igual que el juego): tocando una se la saca (queda una pieza
`no_buoy` encima) o se la cambia por una suelta (`buoy`) para moverla.
