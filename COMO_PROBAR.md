# Cómo probar el juego sin tener Godot instalado

Todo se compila solo en GitHub con **GitHub Actions** (el workflow está en
`.github/workflows/web.yml`). Cada vez que se sube un cambio al repositorio:

1. GitHub descarga Godot en una máquina suya.
2. Corre los tests automáticos (`tests/run_tests.gd`).
3. Exporta el juego para navegador (WebAssembly + WebGL 2).
4. Si el cambio está en la rama `main`, lo publica en **GitHub Pages**.

## Jugar en el navegador (GitHub Pages)

Configuración, una sola vez:

1. En GitHub, abre el repositorio → **Settings** → **Pages**.
2. En **Build and deployment → Source**, elige **GitHub Actions**.
3. Sube algo a `main` (o ve a **Actions → Web build → Run workflow** sobre `main`).

El juego queda en `https://<usuario>.github.io/simplesurf/`.

> GitHub Pages en un repositorio **privado** solo está disponible con un plan pago
> (GitHub Pro / Team). Con la cuenta gratis, el repositorio tiene que ser público.

## Ver si un cambio compila

Pestaña **Actions** del repositorio → el último **Web build**:

- ✅ verde: compila y pasan los tests.
- ❌ rojo: abre el paso que falló (normalmente **Tests**) para ver el error.

Cada build deja también un zip descargable (**simplesurf-web**) en la parte de abajo de la ejecución.
Ojo: ese zip no funciona con doble clic en `index.html`, necesita un servidor web.

## Controles

| Acción | Teclado (una sola persona) | Mando |
|---|---|---|
| Frenar (automático) · acelerar/frenar (manual) | S · W / S (o flechas) | Stick o cruceta |
| Girar | A / D (o flechas) | Stick o cruceta |
| Saltar · truco (en el aire, mantener) | Espacio | Botón de abajo (A / ✕) |
| Derrapar (mantener) | S | Botón izquierdo (X / □) o RB |
| Caer rápido (en el aire, mantener abajo) | S (o flecha abajo) | Stick o cruceta hacia abajo (el botón de derrape no) |
| Turbo (tocar: una ráfaga) | E | Botón derecho (B / ○) |
| Levantarse (spamear) | Espacio | Botón de abajo |
| Mirar atrás (mantener) | Q | Gatillo izquierdo (LT / L2) |

El teclado es de una sola persona. Para jugar de a dos o más, los demás usan
mando (por ejemplo: J1 con el teclado y J2 con un mando, o un mando cada uno).

| Tecla | Qué hace |
|---|---|
| 1 / 2 | Cantidad de jugadores (reinicia la carrera). Con mando: Select |
| R | Otra carrera (al terminar). Con mando: Start |
| V | Pantalla dividida: lado a lado (por defecto) o arriba y abajo |
| G | Avance: automático (por defecto; atrás frena) o manual (adelante acelera) |
| O | Salto: de olas (por defecto) o libre |
| M | Distribución del mando: estándar o genérico (tipo PlayStation) |
| H | Ocultar la ayuda |
| P | Mostrar u ocultar los FPS (para ver si anda lento) |

Si el teclado no responde, haz clic dentro del juego.

## Cómo se juega una carrera

1. **Menú principal**: elegí el modo (Carrera, Contrarreloj, Trucos, Sumo o Libre) con
   las flechas y ESPACIO / A. En Carrera, Sumo y Libre después se dice **cuántos
   juegan** (de 1 a 4; ESC / B vuelve a los modos). Contrarreloj y Trucos son de una
   sola persona: pasan directo al surfista.
   - Arriba de la lista va el **logo** ("simple SURF", en blanco): es un dibujo en
     vector, así que se ve nítido en cualquier pantalla.
   - De fondo está el mar del juego con **tu surfista andando solo**: va doblando
     suave y cada tanto hace una curva cerrada que levanta agua, un derrape o un
     salto con truco (si lo clava, festeja mirando a la cámara).
   - **Se lo puede girar** para verlo de todos lados: Q / E, la palanca derecha del
     mando, o arrastrando con el mouse (o el dedo) sobre el mar. Al soltarlo, a los
     pocos segundos vuelve solo a su lugar. Mientras se lo gira no arranca la demo.
2. **Elegí tu surfista**: cada jugador se
   une con ESPACIO / A, elige un surfista de la grilla con las flechas y marca ¡LISTO!
   (ENTER / Start). Cuando todos están listos se pasa a la partida del modo elegido.
   - PERSONALIZAR abre el creador. Q / E (LB / RB): cambiar de pestaña (Cuerpo, Cara,
     Pelo, Ropa, Accesorios, Tabla) · Arriba / abajo: elegir fila · Izquierda / derecha:
     cambiar · ESC / B: volver.
   - Lo que se personaliza queda guardado como "Tu surfista": elegir otro de la grilla
     no lo borra.
   - Físico: de Musculoso a Panzón. Piel: incluye alien verde y azul.
   - Con 3 y 4 jugadores los paneles son angostos y todo va más grande: las opciones
     se ven de a tres (la elegida, grande, al medio; la lista da la vuelta), los
     colores van en dos renglones y Q / E (LB / RB) aparecen al lado del nombre de la
     pestaña.
   - Tiene que responder al instante: el cursor se mueve apenas tocás y el surfista
     grande cambia enseguida. Las fotos de las opciones aparecen cuando dejás de
     moverte (la primera vez; después ya están guardadas).
3. **La partida** (el título dice el modo): a la izquierda, la foto del mapa elegido y
   el resumen de la partida; a la derecha, las pestañas **Mapa** (una foto de cada
   mapa, con el dibujo de su recorrido), **Reglas** y **Ambiente** (clima y hora con
   foto, y la música). Cada modo muestra solo lo que usa.
   - Q / E (LB / RB): cambiar de pestaña · flechas: elegir (en los mapas, moverse ya
     elige) · ESPACIO / A: bajar a ¡A SURFEAR! y arrancar · ENTER / Start: arrancar
     desde cualquier lado · ESC / B: volver a los surfistas.
   - **Carrera**: se eligen las vueltas (de 1 a 30; por defecto las del mapa, y al
     cambiar de mapa vuelven a ser las de ese mapa), los bots, la dificultad y las olas.
     La **contrarreloj** va siempre con las vueltas del mapa (así los récords se comparan).
   - **Libre**: "Mar abierto" (para practicar) o cualquier mapa (para recorrerlo sin
     carrera).
4. **Carrera**: cuenta regresiva, 5 vueltas alrededor de la isla.
5. **Resultados**: R o Start para otra carrera; C o Esc para volver al menú.

## Qué hay por ahora

- **Personajes** armados por piezas (AvatarCore), con animaciones que comparten todos:
  agitar los brazos al caer, mantenerse a flote, subirse a la tabla, remar, pararse,
  equilibrio al girar, agacharse para saltar, truco, derrape, festejo y saludo en el menú.
- **Bots** con dificultad Fácil / Normal / Difícil: se levantan, esquivan rocas, buscan
  círculos, derrapan al que tienen detrás, hacen trucos y usan turbo. Cada uno sigue uno
  de 5 caminos distintos (cambia en cada vuelta) y llegando a la meta va derecho al punto
  más cercano de la línea.
- **Carrera:** isla en el medio, 5 vueltas alrededor. Cuenta regresiva, vueltas,
  posición, aviso de "¡Al revés!", llegada y resultados.
- **Largada:** todos parados en la tabla. Si te caés (choque, truco fallido, derrape de otro), una sola barra: la primera mitad te sube a la tabla y la segunda te para.
- **Pantalla dividida** para 2 jugadores (teclas 1 / 2).
- **Salto (modo olas, por defecto):** la altura la dan las olas. En agua plana, A hace un
  saltito; apretando A al subir una ola (o justo al salir) hacés el **pop** y salís mucho
  más alto. Con O se cambia al salto libre (A salta alto en cualquier lado).
- **Truco:** en el aire, mantener gira la tabla y carga nitro. Si toca el agua girando: se cae y pierde el nitro.
  Cada x del contador (×1, ×2...) suena un **"cling"** que sube de tono: soltar en el cling
  (hasta ~70 ms antes o ~100 ms después) es **limpio**. Soltar en otro momento te deja
  desequilibrado un ratito (0,2 a 0,45 s): si caés así, es **justo** (perdés velocidad y
  parte del nitro).
- **Caer rápido:** en el aire, abajo te lleva hacia el agua mucho más rápido (si ibas subiendo,
  frena la subida enseguida): para pasar abajo del techo de un arco o no quedar en el derrape
  de otro. Menos tiempo en el aire, menos trucos. Si venías con abajo apretado desde antes de
  saltar (derrapando con S), hay que soltarlo y volver a apretarlo en el aire.
- **Derrape:** tabla de costado, frena y tira una cortina de agua hacia atrás que hace caer a quien esté detrás.
- **Rebufo:** yendo por la estela de otro (el recorrido que dejó sobre el agua, con sus
  curvas, mientras no se disolvió: unos 2,6 s, y se va abriendo), la velocidad sube de a
  poco hasta **×1,5** (en 3 s). No hace falta ir justo detrás: vale aunque el otro ya esté
  lejos. Multiplica la velocidad que llevás, también con turbo. Hay que ir para el mismo
  lado que la estela (cruzarla no cuenta). Al salir el bonus dura **2 s** más, para pasarlo
  por el costado antes de que te tire con el derrape; después se apaga. El HUD muestra
  "Rebufo ×1.3" arriba del nitro (fuera de la estela, titila). Solo en carrera.
- **Nitro y turbo:** los círculos de velocidad y los trucos cargan nitro. La barra tiene
  **3 cargas**: cada toque de turbo dispara una ráfaga de 1,5 s y gasta una (mantener apretado
  no hace nada; dos toques seguidos encadenan dos ráfagas). En las rectas el turbo acelera
  poco; donde vale es **justo antes de que una ola te lance**: salís mucho más alto, y en el
  aire la ráfaga te sigue subiendo un poco más.
- **Handicap:** cuanto más lejos del primero, el nitro se carga más rápido (hasta ×2,5,
  y muy atrás también se carga solo) los saltos son más altos (hasta +35%), va hasta un 20% más rápido y
  hay tolerancia al caer de un truco. El tope es a 120 m del primero (medido por la
  pista, sumando vueltas: con una vuelta de atraso, el handicap es el máximo). La barra muestra "NITRO ×1.8" cuando hay ayuda.
- **Motivación:** mini sprint automático al pasar por un círculo o tirar a alguien.
- **Rocas:** chocarlas tira de la tabla (saltando se esquivan). Chocar la isla también.
- **Mapa** (pestaña **Mapa** de la partida):
  - **Archipiélago** (por defecto): un recorrido con curvas a izquierda y derecha entre
    muchas islas (siempre ves islas alrededor). 3 vueltas.
  - **Isla (anillo)**: el circuito de siempre alrededor de una isla. 5 vueltas.
  - La ola constante a la izquierda por ahora solo existe en el mapa Isla.
- **Modo de olas** (fila **Olas**, en las Reglas de la carrera, con flechas o el mando):
  - **Grandes que aparecen** (por defecto): ver abajo.
  - **Constante a la izquierda:** una ola que da toda la vuelta por el lado de afuera de la
    pista (a tu izquierda). Por su cresta vienen picos de frente: andá por arriba de la ola
    (o subila en diagonal) y cuando llega un pico te lanza; apretá A al subir para el pop.
    Ojo: por afuera la vuelta es más larga, así que conviene ir a buscarla solo para saltar.
- **Olas grandes:** la mayoría nacen adelante tuyo (por la pista) y vienen de frente hacia vos, para usarlas de rampa; el resto aparecen al azar. Subirlas rápido te lanza al aire.
- Rayas de velocidad con turbo o motivación.
- **Música** de fondo (`assets/audio/simple_surf.ogg`, convertida del WAV original que
  está en `assets/audio/source/`). Sube de volumen cuando alguien pasa mucho tiempo en el
  aire. En el navegador empieza a sonar después de tocar una tecla o la pantalla.
- **Sonido:** efectos para caer al agua, chocar, saltar, el pop, aterrizar, trucos (logrados
  y fallidos), turbo, círculos, tirar a alguien con el derrape, atravesar una ola, spamear,
  cuenta regresiva, vuelta y llegada; siseo mientras derrapás y el mar de fondo. Los de los
  bots suenan más bajo y solo si están cerca. Se generan con `tools/make_sfx.py`.
- **Demo:** si nadie toca el menú por 10 s, arranca una carrera solo de bots con lo que
  esté armado en el menú: un bot por cada jugador y bot elegidos (mínimo 2, máximo 4), en
  la dificultad, el mapa y el modo de olas elegidos. Por ejemplo, 1 jugador + 1 bot = un
  1 vs 1 de bots; 1 jugador + 3 bots = 4 bots. Pantalla dividida, una vista por bot (sirve
  para mirarlo en una tablet). Cualquier toque vuelve al menú.
- Los valores de balance están en `core/rider/rider_stats.tres`.
