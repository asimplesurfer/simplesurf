#!/usr/bin/env python3
"""Arma el editor de mapas (editor.html) con los mapas y las piezas actuales del juego.

    python3 tools/map_editor/build.py

- Los mapas: los world/maps/*.json.
- Las piezas: las arma Godot con lo que dice cada world/pieces/*.gd (su
  constante EDITOR; ver MapPiece.editor_entry). Una pieza nueva aparece sola en
  el editor, sin tocar editor.src.html. Hace falta `godot` en el PATH (o en la
  variable GODOT).

El mismo editor.html va a dos lugares:
- como artefacto en Claude (lo publica Claude, después de cada cambio en mapas
  o piezas);
- adentro del juego: al publicar, el CI lo arma y lo deja al lado del juego
  (editor.html). El menú lo abre encima del juego y ahí se puede probar el
  mapa al toque (ver core/editor/map_editor.gd).
"""
import json
import os
import pathlib
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
root = here.parent.parent
maps_dir = root / "world" / "maps"
maps = sorted((json.loads(p.read_text()) for p in maps_dir.glob("*.json")), key=lambda m: m.get("order", 0))

godot = os.environ.get("GODOT", "godot")
run = subprocess.run(
    [godot, "--headless", "--path", str(root), "--script", "res://tools/export_pieces.gd"],
    capture_output=True, text=True, timeout=300,
)
line = next((l for l in run.stdout.splitlines() if l.startswith("PIECES_JSON ")), None)
if line is None:
    sys.exit("No se pudo leer el catálogo de piezas de Godot:\n" + run.stdout[-2000:] + run.stderr[-2000:])
pieces = json.loads(line[len("PIECES_JSON "):])
files = [f for f in (root / "world" / "pieces").glob("*.gd") if f.name != "map_piece.gd"]
if len(pieces) != len(files):
    missing = sorted({f.stem for f in files} - {p["type"] for p in pieces})
    sys.exit(f"Godot no pudo leer estas piezas (¿no compilan?): {', '.join(missing)}\n" + run.stderr[-2000:])

src = (here / "editor.src.html").read_text()
for mark in ("/*MAPS*/", "/*PIECES*/"):
    if src.count(mark) != 1:
        sys.exit(f"editor.src.html tiene que tener {mark} una vez")
out = src.replace("/*MAPS*/", json.dumps(maps, ensure_ascii=False, separators=(",", ":")))
out = out.replace("/*PIECES*/", json.dumps(pieces, ensure_ascii=False, separators=(",", ":")))
# Una página entera (no solo el contenido), igual en los dos lugares: con el
# mismo arranque que tiene el artefacto publicado (modo estándar, sin márgenes).
head = (
    '<!doctype html><html lang="es"><head><meta charset="utf-8">'
    '<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">'
    "<style>:root{color-scheme:light;box-sizing:border-box;padding-top:env(safe-area-inset-top,0px);"
    "padding-bottom:env(safe-area-inset-bottom,0px)}html{scroll-padding-top:env(safe-area-inset-top,0px)}"
    "body{margin:0;padding:0;font:14px -apple-system,BlinkMacSystemFont,sans-serif;background:#fff;color:#000}"
    "img{max-width:100%}[hidden]:not([hidden=until-found i]){display:none!important}</style></head><body>\n"
)
(here / "editor.html").write_text(head + out + "</body></html>\n")
print(f"editor.html armado con {len(maps)} mapas y {len(pieces)} piezas")
