#!/usr/bin/env python3
"""Corre los tests del juego: solo los grupos que tocan lo que cambió, y en
tres partes a la vez (como el CI).

    python3 tests/run.py            los grupos según los archivos que cambiaron
    python3 tests/run.py todo       todos
    python3 tests/run.py hud menu   esos grupos
    python3 tests/run.py --lista    solo muestra qué correría

Lo que cambió: lo que la rama tiene de distinto de origin/main, más lo que
está sin commitear. Termina en "TESTS OK" si todo salió bien (el CI en main
corre siempre todos los grupos: esto es para antes de commitear).

Cada parte corre con su propia carpeta de datos del juego (vacía), así no se
pisan entre sí ni dependen de un settings.cfg viejo.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTS = 3

HUD = "hud finish pause feel fallen explore checkpoints time_trial tricks trick_events sumo sandbox race bots"
ICE = "ice ice_rings polar_sky ramp polar_crowd ice_cave"
MAPS = "maps branches checkpoints explore edge_aim fallen time_trial bots menu eights " + ICE

# Carpeta (o archivo) -> grupos que la prueban. Gana la regla más larga que
# coincida. "todo": todos los grupos; "": ninguno. Lo que no esté en ninguna
# regla corre todo (ante la duda, todo).
RULES = {
    # El corazón del juego: lo usa todo.
    "core/": "todo",
    "world/": "todo",
    "autoload/": "todo",
    "main.tscn": "todo",
    "main.gd": "todo",
    "project.godot": "todo",
    "tests/test_base.gd": "todo",
    "tests/run_tests.gd": "todo",
    # Pantalla.
    "ui/": HUD + " menu memory characters",
    "ui/hud/": HUD,
    "ui/race/": HUD,
    "ui/shaders/": HUD,
    "ui/split_screen/": HUD + " maps",
    "ui/menus/": "menu characters bots memory explore pause sandbox time_trial tricks trick_events sumo input",
    # Personajes.
    "characters/": "characters menu bots race feel memory",
    "assets/models/hair/": "characters",
    # Las fotos de los menús (el test del menú revisa que no falte ninguna).
    "assets/menu/": "menu",
    # Bots.
    "ai/": "bots branches checkpoints maps race memory eights sumo",
    # Mapas y sus piezas.
    "world/pieces/": MAPS,
    "world/course/": MAPS,
    "world/ring_looks/": MAPS,
    "world/maps/": MAPS,
    "world/sky/": MAPS,
    "tests/maps/": "maps",
    "assets/models/jungle/": "maps",
    "assets/models/ice/": ICE,
    "assets/models/polar/": ICE,
    "assets/models/cave/": "ice_cave maps",
    # Efectos, cámara y controles.
    "effects/": "race feel finish rider_states sandbox tricks trick_events",
    "core/camera/": "race feel finish rider_states sandbox tricks trick_events",
    "core/visual/": "race feel finish rider_states sandbox tricks trick_events characters",
    # El editor de mapas dentro del juego.
    "core/editor/": "map_editor menu pause",
    "core/input/": "input menu race fallen pause",
    # El online (el servidor de server/ tiene sus propios tests, en Node).
    "core/net/": "online menu race pause",
    "ui/menus/online_menu.gd": "online menu",
    "tests/net/": "online",
    "server/": "",
    "core/controllers/": "input menu race fallen pause bots sumo",
    # La historia: diálogos, personajes y el tutorial.
    "story/": "tutorial hud menu pause",
    "assets/audio/sfx/": "tutorial",
    # El tubo está apagado (TUBO.md): su grupo no está en la corrida.
    "world/tube/": "",
    # Lo que no cambia el juego, o lo prueba otro paso del CI.
    "assets/": "",
    "tools/": "",
    "tests/sims/": "",
    "tests/suites/test_tube.gd": "",
    "tests/": "",
    ".github/": "",
    "core/build_info.gd": "",
}
NO_TESTS_EXT = (".md", ".txt", ".mjs", ".js", ".json", ".toml", ".py", ".uid", ".import", ".html", ".yml", ".sh")


def suites_all():
    text = open(os.path.join(ROOT, "tests/run_tests.gd"), encoding="utf-8").read()
    return re.findall(r'"res://tests/suites/test_(\w+)\.gd"', text)


def changed_files():
    files = set()
    for cmd in (
        ["git", "diff", "--name-only", "origin/main...HEAD"],
        ["git", "status", "--porcelain", "--untracked-files=all"],
    ):
        out = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True).stdout
        for line in out.splitlines():
            if cmd[1] == "status":
                line = line[3:].split(" -> ")[-1].strip('"')
            if line.strip():
                files.add(line.strip())
    return sorted(files)


def suites_for(path, everything):
    m = re.fullmatch(r"tests/suites/test_(\w+)\.gd", path)
    if m and m.group(1) in everything:
        return [m.group(1)]
    best = None
    for prefix in RULES:
        if path == prefix or (prefix.endswith("/") and path.startswith(prefix)):
            if best is None or len(prefix) > len(best):
                best = prefix
    if best is None:
        return [] if path.endswith(NO_TESTS_EXT) else list(everything)
    if RULES[best] == "todo":
        return list(everything)
    return RULES[best].split()


def find_godot():
    for cand in (os.environ.get("GODOT"), shutil.which("godot"), os.path.expanduser("~/godot/godot")):
        if cand and os.path.exists(cand):
            return cand
    sys.exit("No encuentro Godot: ponelo en el PATH o en la variable GODOT.")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    only_list = "--lista" in sys.argv
    everything = suites_all()
    if args == ["todo"]:
        chosen = set(everything)
    elif args:
        chosen = set()
        for a in args:
            hits = [s for s in everything if a in s]
            if not hits:
                sys.exit("No hay ningún grupo que se llame '%s'. Los que hay: %s" % (a, " ".join(everything)))
            chosen.update(hits)
    else:
        chosen = set()
        files = changed_files()
        if not files:
            print("No cambió nada respecto de origin/main.")
        for f in files:
            s = suites_for(f, everything)
            chosen.update(s)
            what = "todos" if len(s) == len(everything) else (" ".join(s) or "(ninguno)")
            print("  %-48s -> %s" % (f, what))
    order = [s for s in everything if s in chosen]
    skipped = [s for s in everything if s not in chosen]
    print("\nGrupos a correr (%d de %d): %s" % (len(order), len(everything), " ".join(order) or "ninguno"))
    if skipped:
        print("No corren: %s" % " ".join(skipped))
    if only_list:
        return
    if not order:
        print("\nTESTS OK (no hay grupos que correr para estos cambios)")
        return

    godot = find_godot()
    names = ["test_%s.gd" % s for s in order]
    procs = []
    for part in range(1, PARTS + 1):
        data = tempfile.mkdtemp(prefix="simplesurf_tests_")
        log = open(os.path.join(data, "tests.log"), "w+", encoding="utf-8")
        env = dict(os.environ, XDG_DATA_HOME=data)
        cmd = [godot, "--headless", "--path", ROOT, "--fixed-fps", "60",
               "--script", "res://tests/run_tests.gd", "--", "parte%d" % part] + names
        procs.append((part, data, log, subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, env=env)))
    ok = True
    checks = 0
    for part, data, log, proc in procs:
        proc.wait()
        log.seek(0)
        text = log.read()
        log.close()
        shutil.rmtree(data, ignore_errors=True)
        m = re.search(r"TESTS OK \((\d+) comprobaciones\)", text)
        errors = re.findall(r".*(?:SCRIPT ERROR|Parse Error|Failed to load script|Compile Error).*", text)
        if m and not errors:
            checks += int(m.group(1))
            print("parte %d: OK (%s comprobaciones)" % (part, m.group(1)))
            continue
        ok = False
        print("\n===== parte %d: FALLÓ =====" % part)
        for line in text.splitlines():
            if re.match(r"\s*(FALLA|FALLÓ)|=== |TESTS FALLIDOS|\s+estado=", line) or line in errors:
                print(line)
        if not m and "TESTS FALLIDOS" not in text:
            print("(no terminó: últimas líneas)")
            print("\n".join(text.splitlines()[-15:]))
    if ok:
        print("\nTESTS OK (%d comprobaciones)" % checks)
    else:
        print("\nTESTS FALLIDOS")
        sys.exit(1)


if __name__ == "__main__":
    main()
