"""Árboles y plantas de la selva (Amazonas), armados con Blender.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez)
    python tools/models/jungle.py

Genera en assets/models/jungle/:
- leaves.png: la textura de las hojas (ver leaves.py).
- canopy_<largo>_<v>.glb: los árboles gigantes de la orilla que se tiran
  sobre el río (el techo de selva, ver JungleCanopyPiece). La base está en
  (0, 0, 0) y el río hacia +x. La copa queda arriba de CEILING (lo más bajo
  de las hojas sobre el agua) y sobre el agua no hay nada más abajo que
  CEILING - CLEAR_BELOW (la cámara en el salto más alto no lo toca).
- canopy.json: de cada uno, su largo y dónde tapa el cielo (masas de
  hojas). La copa es cerrada: los agujeros por donde entra el sol los abre
  el juego (ver JungleCanopyPiece).
- tree_giant_<v>, tree_round_<v>: los árboles de las orillas de selva
  (JungleBankPiece).
- fern_<v>, big_leaves_<v>: helechos y plantas de hojas grandes.
- far_tree_<v>, far_wall_<v>: la selva de lejos (alrededor del mapa).

Cada modelo es una malla con dos materiales: "bark" (madera y el relleno de
las copas, con color por vértice) y "leaves" (tarjetas de hojas con la
textura, recortadas, con color por vértice). El juego les pone sus propios
materiales (ver world/pieces/lib/jungle_models.gd).

Cómo se ven bien las copas: cada masa de hojas es un relleno (del mismo
verde que las hojas, así no se ve como un bloque aparte) y, encima, muchas
tarjetas con racimos de hojas; las tarjetas llevan la normal de la masa
(como si fuera una bola), así la luz las pinta como un volumen suave y no
como papelitos sueltos.

Ejes: en Blender x = hacia el río, y = a lo largo del río, z = arriba. En el
.glb (y en Godot) queda x = hacia el río, y = arriba, z = a lo largo.
"""
import json
import math
import os
import random
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "jungle")
sys.path.insert(0, HERE)
import leaves  # noqa: E402

# Igual que JungleCanopyPiece: el techo de los modelos y cuánto más abajo de
# él puede haber algo sobre el agua.
CEILING = 13.5
CLEAR_BELOW = 0.8
# Hasta dónde llega el tronco hacia el agua (m desde la base). El agua de la
# pista empieza recién a WATER_FROM (el tronco va 3,5 m adentro de la orilla
# y la orilla, al menos a 2,5 m de la corchera; los árboles se estiran hasta
# 1,25 veces): de ahí en más, solo ramas y hojas más altas que el techo.
TRUNK_REACH = 3.2
WATER_FROM = 4.8
HALF_SPAN = 13.0
CANOPY_REACHES = [20, 28, 38]

BARK = 0
LEAVES = 1
# Dibujos de la textura (ver leaves.py).
BROAD, SMALL, FERN, HEART = 0, 1, 2, 3

BARK_DARK = (0.18, 0.13, 0.09)
BARK_LIGHT = (0.33, 0.25, 0.18)
MOSS = (0.24, 0.36, 0.14)
# El relleno de las copas: el verde de la textura de las hojas como se ve en
# el juego (las tarjetas lo oscurecen un poco con su tinte), así se confunde
# con ellas y no se ve como un bloque oscuro.
CORE = tuple(sum(g[i] for g in leaves.GREENS) / len(leaves.GREENS) / 255 * 0.88 for i in range(3))


def lin(c):
    """De sRGB (como se eligen los colores) a lineal (como se guardan)."""
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c[:3])


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


class Builder:
    """Una malla que se arma de a caras (cada cara con sus puntos, su color,
    su normal y su textura por esquina)."""

    def __init__(self):
        self.v, self.f, self.uv, self.col, self.nrm, self.mat = [], [], [], [], [], []

    def face(self, pts, uvs, cols, nrms, mat):
        base = len(self.v)
        self.v.extend(pts)
        self.f.append(tuple(range(base, base + len(pts))))
        self.uv.extend(uvs)
        self.col.extend(cols)
        self.nrm.extend(nrms)
        self.mat.append(mat)

    def tris(self):
        return sum(len(f) - 2 for f in self.f)

    def lowest_over_water(self, x_from):
        """Lo más bajo de la malla con x mayor a `x_from` (sobre el agua)."""
        return min((p.z for p in self.v if p.x > x_from), default=99.0)

    def to_object(self, name, mats):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        me.update()
        uv = me.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [c for t in self.uv for c in t])
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        col.data.foreach_set("color", [c for t in self.col for c in (*lin(t), 1.0)])
        me.color_attributes.active_color = col
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", self.mat)
        me.normals_split_custom_set([tuple(n.normalized()) for n in self.nrm])
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# ------------------------------------------------------------------ partes

def catmull(pts, sub):
    """Una curva suave que pasa por `pts` (con `sub` tramos entre cada par)."""
    out = []
    n = len(pts)
    for i in range(n - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n - 1)]
        for k in range(sub):
            t = k / sub
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-1])
    return out


def tube(b, pts, radii, sides, rng, sub=3, moss=0.3, dark=BARK_DARK, light=BARK_LIGHT, flat=1.0):
    """Un tronco o una rama: un tubo por la curva de `pts`, que se afina
    (radios en cada punto) y termina en punta. Abajo más oscuro, con musgo
    arriba. `flat` < 1 lo aplasta (aletas de las raíces)."""
    pts = [Vector(p) for p in pts]
    path = catmull(pts, sub)
    rad = []
    for i in range(len(path)):
        f = i / sub
        k = min(int(f), len(radii) - 2)
        rad.append(radii[k] + (radii[k + 1] - radii[k]) * (f - k))
    t0 = (path[1] - path[0]).normalized()
    n = t0.cross(Vector((0, 0, 1)) if abs(t0.z) < 0.9 else Vector((1, 0, 0))).normalized()
    rings = []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        n = (n - t * n.dot(t)).normalized()
        bn = t.cross(n)
        ring = []
        wob = 1.0 + rng.uniform(-0.06, 0.06)
        for k in range(sides):
            a = math.tau * k / sides
            d = n * math.cos(a) + bn * math.sin(a) * flat
            ring.append((p + d * rad[i] * wob, (n * math.cos(a) + bn * math.sin(a) / max(flat, 0.2)).normalized()))
        rings.append(ring)
    patch = rng.random() * math.tau
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            q = [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
            cols = []
            for pos, nr in q:
                c = mix(dark, light, 0.5 + 0.5 * nr.z)
                if nr.z > 0.25 and math.sin(pos.x * 0.7 + pos.y * 0.5 + patch) > 1.0 - moss * 2:
                    c = mix(c, MOSS, 0.65)
                cols.append(c)
            b.face([p for p, _ in q], [(0.0, 0.0)] * 4, cols, [nr for _, nr in q], BARK)
    # Punta.
    tip = path[-1] + (path[-1] - path[-2]).normalized() * rad[-1] * 1.5
    last = rings[-1]
    for k in range(sides):
        k2 = (k + 1) % sides
        b.face([last[k][0], last[k2][0], tip], [(0.0, 0.0)] * 3, [light] * 3, [last[k][1], last[k2][1], last[k][1]], BARK)


ICO = None


def ico():
    """Icosaedro partido una vez (42 puntos, 80 caras)."""
    global ICO
    if ICO:
        return ICO
    t = (1 + 5 ** 0.5) / 2
    pts = [Vector(p).normalized() for p in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
             (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    mid = {}

    def half(a, b):
        key = (min(a, b), max(a, b))
        if key not in mid:
            mid[key] = len(pts)
            pts.append((pts[a] + pts[b]).normalized())
        return mid[key]

    out = []
    for a, b, c in faces:
        ab, bc, ca = half(a, b), half(b, c), half(c, a)
        out += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
    ICO = (pts, faces, out)
    return ICO


def tile_uv(tile):
    """Las esquinas de un dibujo de la textura (abajo-izq, abajo-der, arriba-der, arriba-izq)."""
    u0 = 0.5 * (tile % 2)
    v0 = 0.5 if tile < 2 else 0.0
    e = 0.004
    return [(u0 + e, v0 + e), (u0 + 0.5 - e, v0 + e), (u0 + 0.5 - e, v0 + 0.5 - e), (u0 + e, v0 + 0.5 - e)]


def ellipsoid_normal(q, c, r):
    d = q - c
    return Vector((d.x / (r.x * r.x), d.y / (r.y * r.y), d.z / (r.z * r.z))).normalized()


def clump(b, c, r, cards, size, tiles, tint, rng, min_z=None, core=True, under=0.65):
    """Una masa de hojas: un relleno (para que no se vea a través) y
    `cards` tarjetas de hojas sobre su superficie, con la normal de la masa.
    Abajo más oscuras (`under`). Ninguna punta baja de `min_z`."""
    c = Vector(c)
    r = Vector(r)
    if core:
        # El relleno: un icosaedro (20 caras; queda tapado por las hojas).
        pts, faces, _ = ico()
        rc = r * 0.58
        for f in faces:
            q = [c + Vector((pts[i].x * rc.x, pts[i].y * rc.y, max(pts[i].z, -0.7) * rc.z)) for i in f]
            if min_z is not None:
                q = [Vector((p.x, p.y, max(p.z, min_z + 0.3))) for p in q]
            b.face(q, [(0.0, 0.0)] * 3, [CORE] * 3, [ellipsoid_normal(p, c, r) for p in q], BARK)
    for k in range(cards):
        # Más tarjetas a los costados y abajo (es lo que se ve desde el río).
        z = rng.uniform(-1.0, 1.0) ** 1.0
        a = rng.uniform(0, math.tau)
        s = math.sqrt(max(0.0, 1 - z * z))
        d = Vector((math.cos(a) * s, math.sin(a) * s, z))
        p = c + Vector((d.x * r.x, d.y * r.y, d.z * r.z)) * rng.uniform(0.78, 1.0)
        out = ellipsoid_normal(p, c, r)
        rnd = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        nc = (out + rnd * 0.55).normalized()
        right = nc.cross(rnd.normalized() if rnd.length > 0.1 else Vector((1, 0, 0))).normalized()
        if right.length < 0.1:
            right = nc.cross(Vector((0, 0, 1))).normalized()
        up = nc.cross(right).normalized()
        w = rng.uniform(size[0], size[1])
        q = [p - right * w / 2 - up * w / 2, p + right * w / 2 - up * w / 2, p + right * w / 2 + up * w / 2, p - right * w / 2 + up * w / 2]
        if min_z is not None:
            low = min(v.z for v in q)
            if low < min_z:
                q = [v + Vector((0, 0, min_z - low)) for v in q]
        shade = under + (1.0 - under) * (0.5 + 0.5 * d.z)
        tone = rng.uniform(0.82, 1.08)
        col = tuple(min(1.0, x * shade * tone) for x in tint)
        nrm = [(ellipsoid_normal(v, c, r) * 0.8 + nc * 0.2) for v in q]
        b.face(q, tile_uv(rng.choice(tiles)), [col] * 4, nrm, LEAVES)


def frond(b, base, direction, length, width, tile, col, rng, droop=0.6, min_z=None):
    """Una hoja colgando (dos tarjetas que se doblan): de `base` hacia
    `direction`, y la punta cae."""
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 0.1:
        side = Vector((1, 0, 0))
    side.normalize()
    mid = Vector(base) + d * length * 0.5
    bent = (d + Vector((0, 0, -droop))).normalized()
    tip = mid + bent * length * 0.5
    pts = [Vector(base), mid, tip]
    if min_z is not None:
        low = min(p.z for p in pts)
        if low < min_z:
            pts = [p + Vector((0, 0, min_z - low)) for p in pts]
    uv = tile_uv(tile)
    vm = (uv[0][1] + uv[3][1]) / 2
    w = side * width * 0.5
    n1 = side.cross(pts[1] - pts[0]).normalized()
    if n1.z < 0:
        n1 = -n1
    n2 = side.cross(pts[2] - pts[1]).normalized()
    if n2.z < 0:
        n2 = -n2
    b.face([pts[0] - w, pts[0] + w, pts[1] + w, pts[1] - w], [uv[0], uv[1], (uv[1][0], vm), (uv[0][0], vm)], [col] * 4, [n1] * 4, LEAVES)
    b.face([pts[1] - w, pts[1] + w, pts[2] + w, pts[2] - w], [(uv[0][0], vm), (uv[1][0], vm), uv[2], uv[3]], [col] * 4, [n2] * 4, LEAVES)


def vine(b, top, length, rng, sides=3):
    """Una liana que cuelga de `top`."""
    pts = [Vector(top)]
    sway = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized() * 0.35
    for i in range(1, 5):
        t = i / 4
        pts.append(Vector(top) + Vector((0, 0, -length * t)) + sway * math.sin(t * math.pi * 1.4))
    tube(b, pts, [0.07, 0.06, 0.05, 0.045, 0.04], sides, rng, sub=1, moss=0.0, dark=(0.14, 0.22, 0.09), light=(0.24, 0.36, 0.14))


def roots(b, r, count, rng, spread=3.8, height=5.0):
    """Aletas de raíces al pie del tronco."""
    for k in range(count):
        a = math.tau * k / count + rng.uniform(-0.3, 0.3)
        o = Vector((math.cos(a), math.sin(a), 0))
        tube(b, [o * r * spread + Vector((0, 0, -0.4)), o * r * spread * 0.45 + Vector((0, 0, r * height * 0.45)), Vector((0, 0, r * height))],
             [r * 0.42, r * 0.5, r * 0.3], 4, rng, sub=2, moss=0.1, flat=0.35)


def green(rng, light=0.0):
    """El tinte de una tarjeta de hojas: casi blanco (el verde ya lo pone la
    textura), un poco más amarillo, más azulado o más oscuro."""
    base = [(1.0, 1.0, 1.0), (0.9, 0.97, 0.82), (1.0, 0.96, 0.78), (0.84, 0.95, 0.9), (0.8, 0.88, 0.78)][rng.randrange(5)]
    return tuple(min(1.0, x * (1 + light)) for x in base)


# ------------------------------------------------------------------ modelos

def canopy_tree(seed, reach):
    """Árbol gigante de la orilla que se tira sobre el río (ver arriba)."""
    rng = random.Random(seed)
    b = Builder()
    C = CEILING
    r = rng.uniform(0.95, 1.25)
    top = Vector((min(reach * rng.uniform(0.1, 0.2), TRUNK_REACH), rng.uniform(-2, 2), C * rng.uniform(0.9, 0.95)))
    tube(b, [(0, 0, -0.6), (0.3, 0, C * 0.3), (top.x * 0.55, top.y * 0.5, C * 0.62), top], [r * 1.4, r * 1.0, r * 0.8, r * 0.6], 7, rng, sub=2)
    roots(b, r, 4, rng, spread=3.1)
    clumps = []
    # Ramas que cruzan por arriba del agua, en abanico; suben enseguida.
    limbs = 4
    tips = []
    for k in range(limbs):
        y = (-HALF_SPAN * 0.72 + HALF_SPAN * 1.44 * k / (limbs - 1)) + rng.uniform(-1.5, 1.5)
        tip = Vector((reach * rng.uniform(0.72, 0.95), y, C + rng.uniform(1.8, 2.8)))
        rise = Vector((top.x + 1.0, top.y + (y - top.y) * 0.15, C + 1.2))
        mid = Vector((top.x + (tip.x - top.x) * 0.45, top.y + (y - top.y) * 0.6, C + 1.6))
        tube(b, [top, rise, mid, tip], [r * 0.5, r * 0.42, r * 0.32, r * 0.14], 5, rng, sub=1)
        tips.append(tip)
        # Una rama chica que sale para el costado.
        f = mid + (tip - mid) * 0.3
        side = Vector((rng.uniform(-1, 1) * 3, rng.choice([-1, 1]) * rng.uniform(3, 5), rng.uniform(0.8, 2.0)))
        tube(b, [f, f + side * 0.5 + Vector((0, 0, 0.4)), f + side], [r * 0.18, r * 0.12, r * 0.06], 4, rng, sub=1)
    # Copa sobre el agua: masas de hojas en grilla (cerrada: los agujeros por
    # donde entra el sol los abre el juego, justo donde baja cada haz).
    step = 9.8
    nx = max(math.ceil(reach * 1.05 / step), 2)
    ny = max(math.ceil(HALF_SPAN * 2 / step), 2)
    for i in range(nx):
        for j in range(ny):
            x = reach * 1.05 * (i + 0.5) / nx + rng.uniform(-1.5, 1.5)
            y = -HALF_SPAN + HALF_SPAN * 2 * (j + 0.5) / ny + rng.uniform(-1.5, 1.5)
            rad = Vector((rng.uniform(6.2, 8.0), rng.uniform(6.2, 8.0), rng.uniform(2.8, 3.6)))
            c = Vector((x, y, C + 0.6 + rad.z * 0.62 + rng.uniform(0.0, 1.6)))
            clump(b, c, rad, 17, (3.4, 4.6), [SMALL, SMALL, BROAD], green(rng), rng, min_z=C)
            clumps.append((c, rad))
            # Hojas que cuelgan del borde.
            for k in range(2):
                a = rng.uniform(0, math.tau)
                at = c + Vector((math.cos(a) * rad.x * 0.75, math.sin(a) * rad.y * 0.75, -rad.z * 0.3))
                # Las que pueden llegar sobre el agua (con lo que miden), cortas.
                over = at.x > TRUNK_REACH - 3.5
                frond(b, at, (math.cos(a), math.sin(a), -0.6), rng.uniform(1.4, 2.0) if over else rng.uniform(2.2, 3.2), 0.9, FERN,
                      green(rng, 0.1), rng, min_z=C - CLEAR_BELOW if over else None)
    # Detrás del tronco, sobre la orilla: masas más grandes.
    x0 = -reach * 0.55
    for i in range(2):
        for j in range(2):
            c = Vector((x0 * (i + 0.5) / 2 + rng.uniform(-2, 2), (-0.55 + 1.1 * j) * HALF_SPAN + rng.uniform(-2, 2), C + rng.uniform(2.5, 5.0)))
            rad = Vector((rng.uniform(8.0, 9.8), rng.uniform(8.0, 9.8), rng.uniform(3.4, 4.2)))
            # Llegan un poco sobre el agua: tampoco bajan del techo.
            clump(b, c, rad, 14, (4.2, 5.6), [SMALL, BROAD], green(rng, -0.05), rng, min_z=C)
    # Arriba: espesor (de lejos tapa el cielo).
    for k in range(3):
        c = Vector((rng.uniform(x0 * 0.4, reach * 0.9), rng.uniform(-HALF_SPAN, HALF_SPAN) * 0.7, C + rng.uniform(5.5, 7.5)))
        rad = Vector((rng.uniform(5.5, 7.0), rng.uniform(5.5, 7.0), rng.uniform(2.8, 3.4)))
        clump(b, c, rad, 8, (3.6, 4.8), [SMALL, BROAD], green(rng, 0.1), rng, min_z=C, core=False, under=0.85)
    # Lianas: largas sobre la orilla (detrás del tronco), cortas sobre el agua.
    for k in range(5):
        if rng.random() < 0.55:
            vine(b, (rng.uniform(x0 * 0.8, 1.0), rng.uniform(-HALF_SPAN, HALF_SPAN), C + 0.8), rng.uniform(4.0, C * 0.6), rng)
        else:
            vine(b, (rng.uniform(TRUNK_REACH + 1.5, reach), rng.uniform(-HALF_SPAN, HALF_SPAN), C + 0.9), rng.uniform(0.4, 1.4), rng)
    low = b.lowest_over_water(WATER_FROM)
    assert low >= C - CLEAR_BELOW - 0.01, f"canopy {seed}: algo baja a {low:.2f} sobre el agua"
    return b, clumps


def bank_tree(seed, kind):
    """Árbol de la orilla de selva: "giant" (alto y finito, copa ancha y chata
    arriba, con lianas) o "round" (mediano, copa redonda)."""
    rng = random.Random(seed)
    b = Builder()
    h = {"giant": 23.0, "round": 13.0}[kind]
    r = h * (0.03 if kind == "giant" else 0.045)
    bend = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * h * 0.05
    top = Vector((bend.x, bend.y, h * (0.8 if kind == "giant" else 0.6)))
    tube(b, [(0, 0, -0.4), (bend.x * 0.3, bend.y * 0.3, top.z * 0.5), top], [r * 1.3, r * 0.85, r * 0.5], 7, rng)
    roots(b, r, 5 if kind == "giant" else 3, rng, spread=3.4, height=4.5)
    crown_r = h * 0.3
    branches = 4 if kind == "giant" else 3
    centers = []
    for k in range(branches):
        a = math.tau * k / branches + rng.uniform(-0.4, 0.4)
        o = Vector((math.cos(a), math.sin(a), 0))
        start = top.lerp(Vector((0, 0, top.z * 0.6)), rng.uniform(0.0, 0.3))
        end = top + o * crown_r * rng.uniform(0.55, 0.8) + Vector((0, 0, h * rng.uniform(0.05, 0.12)))
        tube(b, [start, (start + end) / 2 + Vector((0, 0, h * 0.04)), end], [r * 0.45, r * 0.32, r * 0.16], 5, rng, sub=2)
        centers.append(end)
    flat = 0.45 if kind == "giant" else 0.7
    center = top + Vector((0, 0, crown_r * (0.18 if kind == "giant" else 0.35)))
    count = {"giant": 6, "round": 5}[kind]
    tiles = [BROAD, SMALL] if kind == "giant" else [SMALL, SMALL, BROAD]
    for k in range(count):
        if k < len(centers):
            c = centers[k] + Vector((0, 0, crown_r * 0.12))
        else:
            a = rng.uniform(0, math.tau)
            c = center + Vector((math.cos(a), math.sin(a), 0)) * crown_r * rng.uniform(0.15, 0.55) + Vector((0, 0, rng.uniform(-0.1, 0.25) * crown_r * flat))
        w = crown_r * rng.uniform(0.5, 0.68)
        rad = Vector((w, w * rng.uniform(0.85, 1.1), w * flat * rng.uniform(0.85, 1.1)))
        clump(b, c, rad, {"giant": 22, "round": 18}[kind], (w * 0.45, w * 0.7), tiles, green(rng), rng)
    if kind == "giant":
        for k in range(5):
            a = rng.uniform(0, math.tau)
            p = center + Vector((math.cos(a), math.sin(a), 0)) * crown_r * rng.uniform(0.4, 0.85) - Vector((0, 0, crown_r * 0.2))
            vine(b, p, h * rng.uniform(0.2, 0.45), rng)
    return b


def fern(seed):
    """Helecho: hojas largas que salen del medio y se doblan hacia afuera."""
    rng = random.Random(seed)
    b = Builder()
    n = rng.randint(8, 11)
    for k in range(n):
        a = math.tau * k / n + rng.uniform(-0.25, 0.25)
        d = (math.cos(a), math.sin(a), rng.uniform(0.9, 1.6))
        frond(b, (0, 0, 0.05), d, rng.uniform(1.6, 2.4), 0.75, FERN, green(rng, rng.uniform(-0.1, 0.15)), rng, droop=1.4)
    return b


def big_leaves(seed):
    """Planta de hojas grandes (como orejas de elefante), al ras del suelo."""
    rng = random.Random(seed)
    b = Builder()
    n = rng.randint(5, 7)
    for k in range(n):
        a = math.tau * k / n + rng.uniform(-0.3, 0.3)
        o = Vector((math.cos(a), math.sin(a), 0))
        tip = o * rng.uniform(0.5, 0.9) + Vector((0, 0, rng.uniform(0.7, 1.2)))
        tube(b, [(0, 0, 0), tip * 0.5 + Vector((0, 0, 0.15)), tip], [0.05, 0.04, 0.03], 4, rng, sub=1, moss=0.0, dark=(0.18, 0.32, 0.1), light=(0.3, 0.48, 0.16))
        # La hoja: cuelga de la punta del tallo, hacia afuera.
        size = rng.uniform(1.3, 1.9)
        nrm = (o * 0.6 + Vector((0, 0, 1))).normalized()
        right = o.cross(Vector((0, 0, 1))).normalized()
        down = nrm.cross(right).normalized()
        if down.dot(o) < 0:
            down = -down
        q = [tip - right * size / 2, tip + right * size / 2, tip + right * size / 2 + down * size, tip - right * size / 2 + down * size]
        uv = tile_uv(HEART)
        col = green(rng, rng.uniform(-0.15, 0.05))
        # La textura tiene el tallo arriba: las esquinas de arriba van en el tallo.
        b.face(q, [uv[3], uv[2], uv[1], uv[0]], [col] * 4, [nrm] * 4, LEAVES)
    return b


def far_tree(seed):
    """Árbol de la selva de lejos: tronco alto y una copa ancha."""
    rng = random.Random(seed)
    b = Builder()
    h = rng.uniform(24, 30)
    top = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), h * 0.7))
    tube(b, [(0, 0, -0.5), top * 0.5, top], [1.2, 0.8, 0.5], 5, rng, sub=1)
    for k in range(3):
        a = math.tau * k / 3 + rng.uniform(-0.5, 0.5)
        c = top + Vector((math.cos(a), math.sin(a), 0)) * rng.uniform(2.5, 5.0) + Vector((0, 0, rng.uniform(1.0, 4.0)))
        w = rng.uniform(7.0, 9.5)
        clump(b, c, (w, w, w * 0.5), 12, (4.0, 5.5), [SMALL, BROAD], green(rng, -0.1), rng)
    return b


def far_wall(seed):
    """La pared de selva del fondo: una columna tupida, del suelo para arriba."""
    rng = random.Random(seed)
    b = Builder()
    h = rng.uniform(30, 38)
    tube(b, [(0, 0, -0.5), (0, 0, h * 0.5)], [1.0, 0.6], 4, rng, sub=1)
    for k in range(4):
        z = h * (k + 0.5) / 4
        w = rng.uniform(8.5, 11.0) * (1 - 0.15 * k / 4)
        clump(b, (rng.uniform(-2, 2), rng.uniform(-2, 2), z), (w, w, h / 4 * 0.85), 12, (5.0, 6.5), [SMALL, BROAD], green(rng, -0.2), rng)
    return b


# ------------------------------------------------------------------ exportar

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def materials():
    out = []
    for name in ("bark", "leaves"):
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        out.append(m)
    return out


def export(builder, name):
    reset()
    ob = builder.to_object(name, materials())
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
        export_normals=True, export_texcoords=True, export_vertex_color="ACTIVE", export_materials="EXPORT",
        export_image_format="NONE", export_apply=True,
    )
    return builder.tris()


def to_game(v):
    """De Blender (x, y a lo largo, z arriba) al juego (x, y arriba, z)."""
    return [round(v[0], 3), round(v[2], 3), round(-v[1], 3)]


def main():
    os.makedirs(OUT, exist_ok=True)
    leaves.make(os.path.join(OUT, "leaves.png"))
    info = {"ceiling": CEILING, "clear_below": CLEAR_BELOW, "water_from": WATER_FROM, "half_span": HALF_SPAN, "models": []}
    report = []
    for reach in CANOPY_REACHES:
        for v in range(2):
            b, clumps = canopy_tree(1000 + reach * 10 + v, reach)
            name = f"canopy_{reach}_{v}"
            report.append((name, export(b, name)))
            info["models"].append({
                "name": name, "reach": reach,
                "clumps": [to_game(c) + [round(r.x, 2), round(r.z, 2), round(r.y, 2)] for c, r in clumps],
            })
    with open(os.path.join(OUT, "canopy.json"), "w") as f:
        json.dump(info, f, indent=1)
    for kind, count in (("giant", 2), ("round", 3)):
        for v in range(count):
            name = f"tree_{kind}_{v}"
            report.append((name, export(bank_tree(2000 + v * 17 + len(kind), kind), name)))
    for v in range(2):
        report.append((f"fern_{v}", export(fern(3000 + v), f"fern_{v}")))
        report.append((f"big_leaves_{v}", export(big_leaves(3100 + v), f"big_leaves_{v}")))
    for v in range(3):
        report.append((f"far_tree_{v}", export(far_tree(4000 + v), f"far_tree_{v}")))
    for v in range(2):
        report.append((f"far_wall_{v}", export(far_wall(4100 + v), f"far_wall_{v}")))
    for name, tris in report:
        print(f"  {name}: {tris} triángulos")
    print("listo:", OUT)


if __name__ == "__main__":
    main()
