"""Los pelos modelados con Blender (los peinados largos y recogidos del creador).

    pip install bpy numpy          (Blender como módulo de Python, una vez)
    python tools/models/hair.py [nombres...]

Genera assets/models/hair/<nombre>.glb (sin nombres, todos los del juego:
hair_parts/styles.py, GAME). La primera vez abre el juego (godot tiene que
estar en el PATH) para sacar a OBJ el cráneo de cada forma de cabeza y el
cuerpo (hair_parts/dump_ref.gd -> hair_parts/ref/): los pelos se arman a
medida, sin meterse en la cara ni en el cuerpo. Si cambia la cabeza o el
cuerpo del personaje, se borra esa carpeta y se vuelve a correr.

Cómo están hechos (hair_parts/hairlib.py): un casquete sobre el cráneo,
cortinas de mechones, colas, trenzas y moños; todo se funde en una sola malla
(remesh de vóxeles), así el contorno del juego (casco invertido) marca la
silueta y no las uniones. El borde del pelo sobre la frente queda despegado
de la piel (Builder.LIP), así el contorno se ve también ahí.

Lo que lee el juego (characters/hair_models.gd):
- Color por vértice: R = sombra (la cara de adentro), G = moño o gomita,
  B = línea (raya oscura); G y B juntos = tinta negra. Los colores salen del
  color de pelo elegido.
- UV: cómo se mueve cada vértice (hairlib.weights_at): u = cuánto sigue al
  pecho en vez de a la cabeza, v = cuánto se balancea.

Ejes: los del espacio de la cabeza del juego (x a la derecha del personaje,
y arriba, z hacia la cara; el cráneo mide ~0.5 de radio).

Para revisar un cambio: capturas en el juego de frente, de costado, de
espalda y andando (tools/shot_hair.gd).
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(HERE, "hair_parts"))

OUT = os.path.join(ROOT, "assets", "models", "hair")
REF = os.path.join(HERE, "hair_parts", "ref")


def dump_ref():
    if os.path.exists(os.path.join(REF, "skull_0.obj")) and os.path.exists(os.path.join(REF, "idle_Torso.obj")):
        return
    print("Sacando el cráneo y el cuerpo del juego...")
    subprocess.run(
        ["godot", "--headless", "--path", ROOT, "--script", "res://tools/models/hair_parts/dump_ref.gd", "--", REF],
        check=True,
    )


def main():
    dump_ref()
    import styles  # después de dump_ref: lee los cráneos al cargarse

    os.makedirs(OUT, exist_ok=True)
    names = sys.argv[1:] or styles.GAME + styles.BEARDS
    ok = True
    for name in names:
        ok = styles.build(name, OUT) and ok
    if not ok:
        sys.exit("Hay pelos que se meten en la cara (ver arriba).")


if __name__ == "__main__":
    main()
