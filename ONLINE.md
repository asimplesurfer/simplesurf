# El modo Online

Carreras contra gente de otras compus. Alguien arma una partida y los demás
se unen poniendo el código de 4 números que les pasa, o eligiéndola de la
lista si la marcó como **abierta**.

Todo el juego ya está hecho y probado. Lo único que falta es **el servidor**:
un programita que conecta a los jugadores entre sí. GitHub Pages solo sirve
archivos, así que el servidor va en **Cloudflare** (gratis). Ya está escrito
(carpeta `server/`) y el CI lo publica solo: falta que le des permiso a GitHub
para publicarlo en tu cuenta de Cloudflare. Son unos 10 minutos y se hace una
sola vez.

## Lo que tenés que hacer (una sola vez)

### 1. Crear la cuenta de Cloudflare

1. Entrá a <https://dash.cloudflare.com/sign-up> y creá una cuenta (plan
   **Free**: no pide tarjeta).
2. En el menú de la izquierda entrá a **Compute (Workers)** (en algunas
   cuentas se llama **Workers & Pages**). La primera vez te pide elegir un
   **subdominio** `workers.dev` (por ejemplo `simplesurf`): elegí uno y
   confirmá. Sin esto la publicación falla.

### 2. Sacar el token y el Account ID

1. Arriba a la derecha, el muñequito → **My Profile** → **API Tokens** →
   **Create Token**.
2. En la plantilla **Edit Cloudflare Workers** tocá **Use template**.
3. En **Account Resources** elegí tu cuenta. En **Zone Resources** dejá
   **All zones** (no se usa).
4. **Continue to summary** → **Create Token**. Copiá el token: **se ve una
   sola vez** (si lo perdés, hacé otro).
5. El **Account ID**: está en la página de **Compute (Workers)**, a la
   derecha, o en la dirección del navegador
   (`dash.cloudflare.com/ESTE-NUMERO-LARGO/...`).

### 3. Ponerlos en GitHub

En el repo: **Settings** → **Secrets and variables** → **Actions** →
**New repository secret**, dos veces:

| Name | Secret |
| --- | --- |
| `CLOUDFLARE_API_TOKEN` | el token del paso 2 |
| `CLOUDFLARE_ACCOUNT_ID` | el Account ID |

Los secretos no los ve nadie (ni en el código ni en los logs): solo el CI al
publicar. **No los pegues en ningún otro lado** (ni en el chat).

### 4. Publicar

Con el próximo merge en `main` el CI publica el servidor y le pone su
dirección al juego. Si no querés esperar: **Actions** → **Web build** →
**Run workflow** (rama `main`).

### 5. Ver que anda

1. En la corrida de **Web build**, el resumen tiene que decir
   **Online: servidor publicado** (o **el servidor ya estaba al día**) y
   `El juego usa el servidor wss://simplesurf-online.TU-SUBDOMINIO.workers.dev/ws`.
2. Abrí `https://simplesurf-online.TU-SUBDOMINIO.workers.dev/`: dice
   `SimpleSurf online`.
3. En el juego (con el número de build de esa corrida): **Multijugador** → tu
   nombre. Arriba tiene que decir **Conectado como ...** y aparecer
   **Crear partida**.
4. Para probar de verdad hacen falta dos compus (o dos ventanas del navegador
   una al lado de la otra; ver "Lo que todavía no hace"). En una: **Crear
   partida**. En la otra: **Unirse con código** o elegirla de la lista.

Listo: de ahí en adelante, cada merge en `main` vuelve a publicar el servidor
si cambió algo en `server/`.

## Si algo falla

| Qué pasa | Qué revisar |
| --- | --- |
| El resumen dice "Online: sin servidor" | Faltan los secretos (paso 3) o tienen otro nombre. |
| "NO se pudo publicar el servidor" y en el paso dice algo de `workers.dev` o `subdomain` | Falta elegir el subdominio (paso 1.2). |
| Lo mismo con `Authentication error` o `10000` | El token está mal copiado o no es de la plantilla "Edit Cloudflare Workers" (paso 2). Hacé otro. |
| Lo mismo con `account` | El Account ID está mal copiado. |
| En el juego: "El online todavía no está listo: falta el servidor" | Ese build salió sin servidor: mirá el resumen de su corrida. O es una versión vieja (Cmd+Shift+R). |
| "Esa partida es de otra versión del juego" | Uno de los dos tiene un build viejo: recarguen la página los dos. |
| "No se pudo conectar con el servidor" | Probá abrir la dirección del paso 5.2. Si no abre, mirá el panel de Cloudflare (Compute (Workers) → simplesurf-online). |

## Lo que ya está hecho

- **Menú Online** (en el menú principal, **Multijugador**): te pide el nombre (se
  guarda), elegís el surfista, y en el lobby: **Crear partida**, **Unirse con
  código** (4 números), la lista de **partidas abiertas** (se actualiza sola) y
  **Cambiar de nombre**.
- **Crear partida**: es la pantalla de siempre de la carrera (mapa, vueltas,
  bots, clima), con una fila **Partida: Abierta / Privada**. Después queda la
  sala con el código grande, quiénes están y los botones **¡A surfear!**,
  **Cambiar la partida** y **Salir**.
- **La carrera**: entran todos los de la sala; los bots llenan los lugares que
  sobran (y los maneja la compu de quien armó la partida). Cada uno ve a los
  demás con su nombre arriba de la cabeza. Los choques valen entre compus (si
  le das a alguien, se cae en su compu). Arrancan juntos (cada compu avisa
  cuando cargó y recién ahí empieza la cuenta) y los resultados salen iguales
  en todas.
- **Pausa**: la pausa de uno pausa a todos; a los demás les dice **Pausa
  puesta por** (el nombre). Cualquiera la saca (Continuar o ESC) y se saca para
  todos; si se va el que la puso, también se saca. Tiene **Salir de la
  partida**. Al terminar, se vuelve a la sala para correr otra.
- **Pestaña de fondo**: en una partida online (en la sala o corriendo) el juego
  sigue andando aunque la pestaña no esté a la vista (otra pestaña adelante,
  la ventana minimizada): tu surfista sigue, la cuenta regresiva va pareja y,
  si armaste la partida, los bots siguen. Mientras está escondida no se dibuja.
  En los otros modos, de fondo se frena como siempre.
- Si alguien se va, sus surfistas desaparecen y la carrera sigue. Si se va
  quien armó la partida, la sala se cierra y los demás vuelven al lobby.
- Las olas online son siempre las del modo contrarreloj (iguales en todas las
  compus, así nadie surfea una ola que el otro no ve).

## Lo que todavía no hace

- **Una persona por compu** (nada de pantalla dividida online).
- **Solo el modo carrera** (ni trucos, ni sumo, ni contrarreloj).
- Si la pestaña queda **de fondo mucho rato** o la compu ahorra energía (por
  ejemplo, una notebook con la tapa cerrada), el navegador puede congelarla
  igual: eso no se puede evitar desde la página. Ese surfista se queda quieto
  para los demás (y si es quien armó la partida, también los bots).
- Solo los mapas que vienen con el juego (no los del editor).
- Con joystick no se puede escribir el nombre: queda el que estaba guardado
  (o "Surfista", si nunca se escribió uno).
- Si se va quien armó la partida, se cierra (no pasa a otro).

## Lo que da el plan gratis de Cloudflare

Más o menos (los números exactos están en el panel de Cloudflare):

- Unos **2 millones de mensajes por día**. Cada compu manda 15 por segundo
  mientras corre: con 4 compus son unas **9 horas de carreras por día** (con
  2 compus, el doble). Los menús casi no gastan.
- Si se pasa, el online deja de andar hasta el otro día (00:00 hora de
  Londres) y el juego avisa que no se pudo conectar. No se cobra nada: el plan
  gratis no tiene tarjeta.

## Para programar (cómo funciona)

- `server/`: el servidor (Cloudflare Worker con un Durable Object). Toda la
  lógica de las salas está en `server/src/hub.js` (sin nada de Cloudflare);
  arriba de ese archivo están los mensajes que entiende. Sus tests:
  `node --test server/test/*.test.mjs` (también corren en el CI).
- `core/net/`: el cliente del juego. `OnlineClient` (la conexión y la sala),
  `OnlineConfig` (la dirección del servidor), `NetRace` (la carrera entre
  compus) y `NetPuppet` (los surfistas de otras compus: se mueven con lo que
  llega, un poquito atrasados para que se vean suaves).
- `ui/menus/online_menu.gd`: el menú.
- `tests/suites/test_online.gd`: los tests, con un servidor de mentira
  (`tests/net/fake_hub.gd`, que hace lo mismo que `hub.js`).

Probar todo en la compu, sin Cloudflare:

```bash
cd server && npm install && npm run dev
```

y en otra terminal, la prueba completa (dos "compus" que arman una partida,
corren y terminan):

```bash
godot --headless --path . --script res://tools/online_check.gd -- --online-server=ws://127.0.0.1:8787/ws
```

Tiene que terminar en `ONLINE OK`. Para jugar contra ese servidor: en Godot,
correr con `-- --online-server=ws://127.0.0.1:8787/ws`; en la web, agregar
`?server=ws://localhost:8787/ws` a la dirección (sirve para probar cualquier
otro servidor sin publicar el juego).

Si algún día el servidor va en otra dirección (un dominio propio), se puede
poner en la variable del repo `ONLINE_SERVER` (Settings → Secrets and
variables → Actions → Variables), con la forma `wss://.../ws`.
