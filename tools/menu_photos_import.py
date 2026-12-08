#!/usr/bin/env python3
"""Deja las fotos de los menús (assets/menu) livianas para la web: compresión
con pérdida y versiones reducidas (mipmaps), que no titilan al achicarlas.

Uso, después de sacar fotos nuevas con tools/shot_menu_photos.gd:
    godot --headless --path . --import      (crea los .import que falten)
    python3 tools/menu_photos_import.py     (les pone estos ajustes)
    godot --headless --path . --import      (las vuelve a importar)
"""
import glob
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WANT = {
    "compress/mode": "1",
    "compress/lossy_quality": "0.82",
    "mipmaps/generate": "true",
    "detect_3d/compress_to": "0",
}

changed = 0
for path in sorted(glob.glob(os.path.join(ROOT, "assets", "menu", "**", "*.import"), recursive=True)):
    text = open(path, encoding="utf-8").read()
    new = text
    for key, value in WANT.items():
        new = re.sub(r"^%s=.*$" % re.escape(key), "%s=%s" % (key, value), new, flags=re.M)
    if new != text:
        open(path, "w", encoding="utf-8").write(new)
        changed += 1
        # Que Godot la vuelva a importar con los ajustes nuevos.
        found = re.search(r'^path="res://(.+)"$', new, flags=re.M)
        if found:
            imported = os.path.join(ROOT, found.group(1))
            for extra in (imported, imported[: -len(".ctex")] + ".md5"):
                if os.path.exists(extra):
                    os.remove(extra)
print("fotos ajustadas: %d" % changed)
