# SimpleSurf: cómo trabajar en este repo

Juego de surf en Godot 4.5.1 (GDScript), publicado en
https://asimplesurfer.github.io/simplesurf/ por GitHub Actions ("Web build").

## Con el usuario

- Respondé en español rioplatense.
- Cuando te pida crear o cambiar algo, primero decile qué entendiste y **no empieces
  hasta que te confirme** que es eso.
- Cuando termines un cambio: hacé el PR y **mergealo vos** (no esperes al CI).
- Después revisá el CI del merge en `main` (unos 10 minutos) y arreglá lo que falle.
- **Siempre decile el número de build** que tiene que ver para probar el cambio:
  "para ver esto tiene que decir **build N**" (arriba a la derecha en el menú).
  - N es el `run_number` de la corrida de "Web build" que disparó tu merge en `main`
    (por ejemplo, con `mcp__github__actions_list` → `list_workflow_runs`, rama `main`).
  - Avisale cuando esa corrida termine bien: recién ahí está online.
  - Si en el menú ve un número menor, tiene una versión vieja (Cmd+Shift+R para recargar).
- El número lo pone el CI en `core/build_info.gd` (`const BUILD := 0` se reemplaza al
  publicar). No cambies esa línea a mano: en local dice "build local".

## Antes de commitear

- Tests: `python3 tests/run.py`. Corre solo los grupos que tocan lo que cambió
  (la tabla de carpeta a grupos está en ese archivo) y en tres partes a la vez.
  Commiteá solo si termina en `TESTS OK`. El CI en `main` corre siempre todos.
  - Todos: `python3 tests/run.py todo`. Algunos: `python3 tests/run.py hud menu`.
    Ver qué correría: `python3 tests/run.py --lista`.
  - Si agregás una carpeta de código nueva, sumala a `RULES` en `tests/run.py`
    (mientras no esté, sus cambios corren todos los grupos).
  - A mano, sin el script:
    `godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd`.
    Ahí, si fallan "por defecto el mapa..." o "por defecto el salto...", es un
    `settings.cfg` viejo en `~/.local/share/godot/app_userdata/SimpleSurf/`: borralo
    y volvé a correr (con `tests/run.py` y en el CI no pasa).
- Si agregás un `class_name` nuevo, corré `godot --headless --path . --import` antes
  de los tests.
- Nada de force-push: si la rama quedó atrás, mergeá `origin/main`.

## Modelos 3D

- Los árboles y plantas de la selva salen de Blender por código:
  `tools/models/jungle.py` (y la textura de hojas, `tools/models/leaves.py`).
  Para rehacerlos: `pip install bpy pillow numpy` (Blender como módulo de
  Python) y `python tools/models/jungle.py`; escribe `assets/models/jungle/`.
- Los pelos largos y recogidos del creador (del "Lacio con raya" a la "Media
  cola") también: `python tools/models/hair.py` escribe `assets/models/hair/`;
  después `godot --headless --path . --import`. Se revisan con
  `tools/shot_hair.gd` (de frente, de costado, de espalda y andando).
- `pip install bpy` necesita Python 3.11 (si el de sistema es otro:
  `python3.11 -m venv venv` y el pip/python de ese venv).
- Revisalos con capturas en el juego (de frente, desde abajo y de costado).

## Reglas del juego

- Textos de la interfaz: solo caracteres Latin-1 (la fuente web no tiene ◀ ▶ ← → etc.;
  hay un test que lo revisa).
- Personajes y accesorios de cultura pop: inspirados o genéricos, nunca copias.
- Contorno negro solo en los personajes (los surfistas con su tabla y la gente del
  público). Todo lo del mapa va sin contorno: obstáculos, arcos, boyas, islas, barcos,
  animales y decoración. Las demás reglas de los gráficos de los mapas están en el
  artefacto "Reglas de los Claude" (graficos-mapas.md).
- Si encontrás un problema, contalo y no lo arregles hasta que te lo aprueben (y no
  saques nada sin preguntar).
- Las animaciones nuevas se revisan con capturas (de costado también), no solo con tests.
