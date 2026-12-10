"""Hielo de los mapas polares, armado con Blender: témpanos, bloques que se
chocan, placas que flotan y los trozos de los glaciares.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez;
                                      necesita Python 3.11)
    python tools/models/ice.py
    godot --headless --path . --import

Genera en assets/models/ice/ (ver ice_common.py para el estilo y el formato):
- berg_<v>: témpanos (pieza "iceberg"). Entran en un círculo de 10 m de
  radio; el juego los agranda o achica. Cada uno con otra silueta: de mesa,
  con picos, en cuña, doble.
- block_<v>: bloques de hielo que se chocan (las "rocas" de los mapas de
  hielo, ver Rock). Radio 1 y de -0,6 a 1 de alto: el juego los estira al
  radio y al alto de cada roca.
- serac_<v>: trozos de pared de glaciar (pieza "glacier"), con el frente
  hacia +y de Blender (-z en el juego) y unos 6 m de ancho.
- spire_<v>: agujas de hielo (arriba de los glaciares).
- floe_<v>: placas chatas de hielo que flotan (decoración).

Se revisan en el juego con tools/shot_ice.gd.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ice_common import chunk, cut, export, join, place, roughen, tiers  # noqa: E402

BERGS = 4
BLOCKS = 4
SERACS = 4
SPIRES = 3
FLOES = 3


def side_cuts(bm, rng, radius, count, lean=0.3, low=0.0):
    """Cortes casi verticales alrededor: las caras lisas de donde se
    desprendió hielo."""
    a0 = rng.uniform(0.0, math.tau)
    for i in range(count):
        a = a0 + math.tau * i / count + rng.uniform(-0.4, 0.4)
        d = radius * rng.uniform(0.78, 0.95)
        n = (math.cos(a), math.sin(a), rng.uniform(-lean, lean))
        cut(bm, (math.cos(a) * d, math.sin(a) * d, low), n)


def growlers(bm, rng, count, ring, size):
    """Trozos chicos sueltos alrededor (se desprendieron del grande)."""
    for _ in range(count):
        a = rng.uniform(0.0, math.tau)
        r = ring * rng.uniform(0.82, 1.0)
        s = size * rng.uniform(0.6, 1.2)
        g = chunk(rng, (s * 1.5, s * 1.2, s), n=10, at=(0.0, 0.0, -s * 0.45), round_=0.5)
        join(bm, g, place((math.cos(a) * r, math.sin(a) * r, 0.0), rng.uniform(0, math.tau)))


def berg(seed):
    rng = random.Random(1000 + seed)
    kind = seed % 4
    if kind == 0:
        # De mesa: paredes rectas y arriba chato, con un escalón.
        bm = tiers(rng, [(-2.6, 8.6, 6.6), (0.3, 9.0, 7.0), (5.2, 8.4, 6.4), (6.3, 7.0, 5.2)], sides=8, wobble=0.14)
        side_cuts(bm, rng, 8.0, 3, lean=0.12)
        top = tiers(rng, [(5.0, 4.6, 3.8), (8.4, 4.2, 3.4), (9.3, 3.0, 2.4)], sides=6, at=(-2.6, 1.2), wobble=0.16)
        join(bm, top)
        growlers(bm, rng, 2, 9.0, 1.6)
    elif kind == 1:
        # Con picos: base baja y ancha, una aguja alta y otra más chica.
        bm = tiers(rng, [(-2.6, 8.4, 7.4), (0.4, 8.8, 7.8), (2.4, 7.0, 6.0), (3.6, 4.4, 3.8)], sides=8, wobble=0.2)
        peak = tiers(rng, [(1.0, 4.2, 3.6), (6.0, 2.9, 2.5, 0.5, 0.2), (10.5, 1.5, 1.3, 1.0, 0.4), (13.6, 0.25, 0.25, 1.3, 0.5)],
            sides=6, at=(1.6, -0.8), wobble=0.18, twist=0.9)
        side_cuts(peak, rng, 3.4, 2, lean=0.35, low=6.0)
        join(bm, peak)
        small = tiers(rng, [(1.0, 3.0, 2.6), (4.6, 1.8, 1.6), (8.2, 0.3, 0.3, -0.5, 0.3)], sides=5, at=(-4.0, 2.2), wobble=0.2)
        join(bm, small)
        growlers(bm, rng, 3, 9.0, 1.4)
    elif kind == 2:
        # En cuña: un acantilado alto de un lado que baja en rampa de nieve
        # hasta el agua del otro.
        bm = tiers(rng, [(-2.6, 8.8, 6.8), (0.3, 9.0, 7.0)], sides=9, wobble=0.14)
        ramp = tiers(rng, [(0.2, 8.4, 6.4), (4.4, 5.6, 5.4, 3.0, 0.0), (9.6, 2.6, 4.2, 5.6, 0.0), (11.0, 1.0, 2.6, 6.4, 0.0)],
            sides=7, wobble=0.12, twist=0.15)
        cut(ramp, (7.4, 0.0, 0.0), (1.0, 0.0, 0.14))
        join(bm, ramp)
        growlers(bm, rng, 2, 9.0, 1.5)
    else:
        # Doble: dos cuerpos con un paso bajo en el medio.
        bm = tiers(rng, [(-2.6, 9.0, 6.2), (0.3, 9.2, 6.4), (1.6, 8.0, 5.2)], sides=9, wobble=0.16)
        a = tiers(rng, [(0.8, 4.4, 4.2), (6.4, 3.8, 3.6), (8.6, 2.6, 2.6, 0.4, 0.0), (9.6, 1.2, 1.4, 0.6, 0.0)],
            sides=7, at=(-4.4, 0.4), wobble=0.16)
        side_cuts(a, rng, 3.6, 2, lean=0.2, low=3.0)
        b = tiers(rng, [(0.8, 3.6, 3.6), (4.6, 3.0, 3.0), (6.6, 1.6, 1.8, 0.3, 0.2)], sides=6, at=(4.6, -0.6), wobble=0.18)
        join(bm, a)
        join(bm, b)
        growlers(bm, rng, 3, 9.2, 1.3)
    roughen(bm, rng, 0.12, keep_below=-1.0)
    return export(bm, "berg_%d" % seed, rng, snow_from=1.2, deep_band=0.0)


def block(seed):
    """Bloque que se choca: compacto, de cristal, con una tapa de nieve."""
    rng = random.Random(2000 + seed)
    lean = rng.uniform(-0.18, 0.18)
    bm = tiers(rng, [(-0.6, 0.78, 0.7), (0.0, 0.98, 0.9), (0.5, 0.86, 0.78, lean, 0.0), (0.86, 0.6, 0.52, lean * 1.6, 0.05),
        (1.0, 0.3, 0.26, lean * 2.0, 0.08)], sides=6, wobble=0.16, twist=0.7)
    side_cuts(bm, rng, 0.86, 2, lean=0.25, low=0.4)
    a = rng.uniform(0.0, math.tau)
    nub = tiers(rng, [(-0.5, 0.4, 0.36), (0.1, 0.44, 0.4), (0.5, 0.2, 0.2)], sides=5, at=(math.cos(a) * 0.62, math.sin(a) * 0.62),
        wobble=0.2)
    join(bm, nub)
    return export(bm, "block_%d" % seed, rng, top=1.0, snow_up=0.5, snow_from=0.55)


def serac(seed):
    """Trozo de pared de glaciar: una columna ancha con el frente (+y) cortado
    a pique, hombros a los costados y nieve arriba. Mide 1 de alto: el juego
    lo estira al alto de la pared."""
    rng = random.Random(3000 + seed)
    w = rng.uniform(2.6, 3.4)
    bm = tiers(rng, [(-0.25, w, 2.2), (0.3, w * 0.98, 2.1), (0.8, w * 0.9, 1.9, 0.0, -0.2), (1.0, w * 0.74, 1.5, 0.0, -0.4)],
        sides=7, wobble=0.12, twist=0.2)
    cut(bm, (0.0, 1.5, 0.0), (rng.uniform(-0.15, 0.15), 1.0, rng.uniform(0.02, 0.16)))
    for s in (-1.0, 1.0):
        if rng.random() < 0.8:
            h = rng.uniform(0.45, 0.8)
            sh = tiers(rng, [(-0.25, 1.4, 1.5), (h * 0.7, 1.3, 1.4), (h, 0.9, 1.0)], sides=5, at=(s * w * 0.82, rng.uniform(0.2, 0.9)),
                wobble=0.16)
            cut(sh, (0.0, 1.9, 0.0), (rng.uniform(-0.2, 0.2), 1.0, 0.1))
            join(bm, sh)
    return export(bm, "serac_%d" % seed, rng, top=1.0, snow_up=0.55, snow_from=0.5)


def spire(seed):
    """Aguja de hielo: 1 de alto, la base en z = 0."""
    rng = random.Random(4000 + seed)
    lx, ly = rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12)
    bm = tiers(rng, [(-0.1, 0.3, 0.26), (0.3, 0.24, 0.2, lx, ly), (0.7, 0.13, 0.11, lx * 2, ly * 2), (1.0, 0.02, 0.02, lx * 3, ly * 3)],
        sides=5, wobble=0.2, twist=0.8)
    if seed % 2 == 1:
        a = rng.uniform(0.0, math.tau)
        twin = tiers(rng, [(-0.1, 0.2, 0.18), (0.35, 0.12, 0.1), (0.62, 0.015, 0.015)], sides=4,
            at=(math.cos(a) * 0.28, math.sin(a) * 0.28), wobble=0.2)
        join(bm, twin)
    return export(bm, "spire_%d" % seed, rng, top=1.0, snow_up=0.8, snow_from=0.2)


def floe(seed):
    """Placa chata que flota: radio 1, apenas asoma del agua."""
    rng = random.Random(5000 + seed)
    bm = tiers(rng, [(-0.22, 0.86, 0.8), (0.0, 1.0, 0.92), (0.12, 0.96, 0.88), (0.16, 0.8, 0.74)], sides=7 + seed, wobble=0.2,
        twist=0.1)
    if seed % 2 == 0:
        a = rng.uniform(0.0, math.tau)
        lump = chunk(rng, (0.5, 0.42, 0.3), n=9, at=(math.cos(a) * 0.3, math.sin(a) * 0.3, 0.1), round_=0.5)
        join(bm, lump)
    return export(bm, "floe_%d" % seed, rng, top=0.5, snow_up=0.5, snow_from=0.08)


def main():
    total = 0
    for name, fn, count in (("berg", berg, BERGS), ("block", block, BLOCKS), ("serac", serac, SERACS), ("spire", spire, SPIRES),
            ("floe", floe, FLOES)):
        for i in range(count):
            t = fn(i)
            total += t
            print("%s_%d: %d triángulos" % (name, i, t))
    print("Listo: %d triángulos en total." % total)


if __name__ == "__main__":
    main()
