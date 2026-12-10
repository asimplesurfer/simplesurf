"""Los arcos de hielo de los aros de nitro (mapas polares), armados con
Blender. Son arcos naturales: se pasa por el hueco (da nitro) y cualquier
otra parte se choca.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez;
                                      necesita Python 3.11)
    python tools/models/ice_rings.py
    godot --headless --path . --import

Genera:
- assets/models/ice/arch_<n>.glb (ver ice_common.py para el estilo y el
  formato). El hueco mira hacia y de Blender (z en el juego): se llega y se
  sale por ahí. El agua está en z = 0. Medidas reales, en metros.
    arch_0  un témpano con un hueco: patas gordas de bloques y un arco arriba.
    arch_1  una losa caída: una torre de un lado, una pata corta del otro y
            una losa apoyada entre las dos.
    arch_2  dos picos que se inclinan uno hacia el otro y se cruzan arriba.
- world/ring_looks/ice_arch_shapes.gd: lo que se choca de cada arco
  (cápsulas y esferas que siguen la misma forma con la que se arma la
  malla) y sus medidas. Lo lee RingIceArchLook. No se toca a mano.

Reglas de los arcos (las revisan los tests): el hueco se ve bien marcado
(hielo azul hondo por dentro, nieve por fuera), mide más de 3 m de medio
ancho al nivel del agua y el techo queda a más de 6 m.

Se revisan en el juego con tools/shot_ring_looks.gd.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ice_common import (ICE_BLUE, ICE_DEEP, ICE_LIGHT, ROOT, SNOW, SNOW_SHADE, chunk, cut, export_colored, hull, join,  # noqa: E402
    mix, paint, roughen, tiers)

from mathutils import Matrix, Vector  # noqa: E402  isort: skip (viene con bpy)

SHAPES_FILE = os.path.join(ROOT, "world", "ring_looks", "ice_arch_shapes.gd")


# La nieve de los arcos es nieve helada (casi hielo: el alfa del color, ver
# ice_common): así las caras que no miran al sol quedan celestes, como el
# resto del arco, y no grises.
FROST = 0.8


def step(x, lo, hi):
    return max(0.0, min(1.0, (x - lo) / (hi - lo)))


class Arch:
    """Un arco: sus partes (cada una con sus colores) y lo que se choca."""

    def __init__(self, name, seed, half, roof):
        self.name = name
        self.rng = random.Random(seed)
        # Medio ancho del hueco y altura del techo (más o menos): para pintar
        # de azul hondo las caras que dan al hueco.
        self.half = half
        self.roof = roof
        self.parts = []
        self.capsules = []
        self.spheres = []

    # -- lo que se choca (en metros de Blender; se pasa a los ejes del juego al guardar)

    def capsule(self, a, b, r):
        self.capsules.append((Vector(a), Vector(b), r))

    def sphere(self, c, r):
        self.spheres.append((Vector(c), r))

    # -- partes

    def add(self, bm, deepen=True, tint=None, snow=False, **paint_args):
        """Suma una parte: se pinta sola (ver ice_common.paint) y, con
        `deepen`, las caras que dan al hueco van de azul hondo; las de
        afuera, más claras (así el hueco se distingue de lejos). `tint`: un
        color para todo el hielo de la parte (los carámbanos). `snow`: toda
        de nieve (las tapas de nieve)."""
        paint_args.setdefault("snow_up", 0.8)
        paint_args.setdefault("snow_from", 1.0)
        cols = paint(bm, self.rng, **paint_args)
        i = 0
        for f in bm.faces:
            c = f.calc_center_median()
            n = f.normal
            k = 0.0
            if deepen and -0.6 < c.z < self.roof + 1.6 and abs(c.x) < self.half + 1.3:
                inward = -n.x * (1.0 if c.x > 0.0 else -1.0)
                k = step(inward, 0.2, 0.65)
                if abs(c.x) < self.half + 0.3:
                    k = max(k, step(-n.z, 0.25, 0.7))
            jit = self.rng.uniform(0.0, 1.0)
            for _ in f.loops:
                col = cols[i]
                if snow:
                    shade = 0.1 * jit + (0.0 if n.z > 0.5 else 0.35)
                    cols[i] = (*mix(SNOW, SNOW_SHADE, shade), FROST)
                elif col[3] < 0.5:
                    cols[i] = (*col[:3], FROST)
                elif tint is not None:
                    cols[i] = (*mix(col[:3], tint, 0.7), 1.0)
                elif k > 0.0:
                    deep = mix(ICE_DEEP, ICE_BLUE, 0.15 + 0.4 * jit)
                    cols[i] = (*mix(col[:3], deep, 0.9 * k), 1.0)
                else:
                    cols[i] = (*mix(col[:3], ICE_LIGHT, 0.5), 1.0)
                i += 1
        self.parts.append((bm, cols))

    def export(self):
        bm, cols = self.parts[0]
        cols = list(cols)
        for other, other_cols in self.parts[1:]:
            join(bm, other)
            cols += other_cols
        zs = [v.co.z for v in bm.verts]
        xs = [abs(v.co.x) for v in bm.verts]
        ys = [abs(v.co.y) for v in bm.verts]
        self.size = (max(xs), max(ys), max(zs))
        return export_colored(bm, self.name, cols)


def ring(rng, at, axis, radius, sides, wobble, spin):
    """Puntos alrededor de `at`, en el plano que cruza `axis`."""
    axis = Vector(axis).normalized()
    ref = Vector((0.0, 1.0, 0.0)) if abs(axis.y) < 0.9 else Vector((1.0, 0.0, 0.0))
    u = axis.cross(ref).normalized()
    w = axis.cross(u).normalized()
    pts = []
    for i in range(sides):
        a = spin + math.tau * (i + rng.uniform(-0.25, 0.25)) / sides
        r = radius * (1.0 + rng.uniform(-wobble, wobble))
        pts.append(Vector(at) + (u * math.cos(a) + w * math.sin(a)) * r)
    return pts


def block_between(rng, a, b, ra, rb, sides=6, wobble=0.16, overlap=0.35, depth=1.0):
    """Un bloque facetado de `a` a `b` (se pasa un poco de cada punta, para
    pisarse con el vecino). `depth`: cuánto más ancho es hacia y (el fondo
    del arco) que hacia los otros lados."""
    a = Vector(a)
    b = Vector(b)
    axis = (b - a).normalized()
    spin = rng.uniform(0.0, math.tau)
    pts = ring(rng, a - axis * ra * overlap, axis, ra, sides, wobble, spin)
    pts += ring(rng, b + axis * rb * overlap, axis, rb, sides, wobble, spin + rng.uniform(0.3, 0.9))
    mid = (a + b) * 0.5
    pts += ring(rng, mid, axis, (ra + rb) * 0.54, sides, wobble, spin + 0.5)
    if depth != 1.0:
        pts = [Vector((p.x, mid.y + (p.y - mid.y) * depth, p.z)) for p in pts]
    return hull(pts)


def chain(arch, nodes, sides=6, wobble=0.16, depth=1.0, cuts=0.5):
    """Bloques apilados siguiendo los puntos `nodes` (x, y, z, radio): cada
    tramo es un bloque y se choca como una cápsula."""
    rng = arch.rng
    for i in range(len(nodes) - 1):
        a, b = nodes[i], nodes[i + 1]
        bm = block_between(rng, a[:3], b[:3], a[3], b[3], sides, wobble, depth=depth)
        if rng.random() < cuts:
            # Una cara lisa hacia afuera (donde se desprendió un pedazo).
            mid = (Vector(a[:3]) + Vector(b[:3])) * 0.5
            out = Vector((mid.x, 0.0, mid.z - arch.roof * 0.45))
            if out.length > 0.1:
                out = out.normalized() + Vector((0.0, rng.uniform(-0.6, 0.6), 0.0))
                r = (a[3] + b[3]) * 0.5
                cut(bm, mid + out.normalized() * r * 0.86, out)
        arch.add(bm)
        arch.capsule(a[:3], b[:3], (a[3] + b[3]) * 0.5)


def growlers(arch, spots):
    """Trozos sueltos al pie (x, y, tamaño): también se chocan."""
    rng = arch.rng
    for x, y, s in spots:
        g = chunk(rng, (s * 2.0, s * 1.8, s * 1.5), n=11, at=(x, y, -s * 0.6), round_=0.45)
        arch.add(g, deepen=False, snow_up=0.6, snow_from=0.35)
        arch.sphere((x, y, s * 0.1), s * 0.95)


def snow_caps(arch, spots):
    """Tapas de nieve (x, y, z de abajo, ancho, fondo, alto, inclinación
    hacia x en radianes): montones chatos apoyados arriba del hielo. No se
    chocan aparte: van pegados a lo que tapan."""
    rng = arch.rng
    for x, y, z, w, d, h, tilt in spots:
        pts = []
        for k, (zz, r) in enumerate(((0.0, 1.0), (h * 0.6, 0.86), (h, 0.5))):
            for i in range(7):
                a = math.tau * (i + rng.uniform(-0.3, 0.3)) / 7 + k * 0.4
                rr = r * rng.uniform(0.86, 1.0)
                pts.append(Vector((math.cos(a) * w * 0.5 * rr, math.sin(a) * d * 0.5 * rr, zz)))
        m = Matrix.Translation(Vector((x, y, z))) @ Matrix.Rotation(-tilt, 4, "Y")
        arch.add(hull([m @ p for p in pts]), deepen=False, snow=True)


def icicles(arch, spots):
    """Carámbanos que cuelgan del techo del hueco (x, y, z de donde salen,
    largo): marcan por dónde se pasa. Cortos: no se chocan (el techo sí)."""
    rng = arch.rng
    for x, y, z, length in spots:
        r = 0.11 + 0.05 * length
        pts = ring(rng, (x, y, z + 0.25), (0, 0, 1), r, 4, 0.15, rng.uniform(0.0, math.tau))
        pts.append(Vector((x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05), z - length)))
        arch.add(hull(pts), deepen=False, tint=ICE_LIGHT, snow_up=2.0)


# ------------------------------------------------------------------ arcos

def berg_arch():
    """Un témpano con un hueco: dos patas gordas de bloques apilados que se
    juntan arriba en un arco, con hombros a los costados y nieve arriba."""
    arch = Arch("arch_0", 7101, half=3.7, roof=7.7)
    rng = arch.rng
    nodes = [
        (-5.7, 0.0, -1.4, 2.0), (-5.4, 0.15, 1.7, 1.7), (-5.0, -0.1, 4.3, 1.55), (-4.0, 0.1, 6.7, 1.4),
        (-2.1, -0.05, 8.35, 1.25), (0.2, 0.1, 8.95, 1.2), (2.4, -0.05, 8.25, 1.25),
        (4.1, 0.1, 6.6, 1.4), (5.0, -0.1, 4.2, 1.55), (5.4, 0.15, 1.7, 1.7), (5.7, 0.0, -1.4, 2.0),
    ]
    chain(arch, nodes, sides=6, wobble=0.15, depth=1.12)
    # Hombros: un bloque bajo y ancho pegado a cada pata, del lado de afuera.
    for side, h, r in ((-1.0, 3.9, 1.8), (1.0, 2.7, 1.6)):
        x = side * 7.0
        bm = tiers(rng, [(-1.4, r * 1.05, r * 1.15), (0.3, r, r * 1.1), (h * 0.85, r * 0.88, r * 0.98, -side * 0.25), (h, r * 0.7, r * 0.8, -side * 0.4)],
            sides=6, at=(x, rng.uniform(-0.3, 0.3)), wobble=0.14)
        cut(bm, (x + side * r * 0.82, 0.0, 0.0), (side, rng.uniform(-0.3, 0.3), 0.12))
        arch.add(bm)
        arch.capsule((x, 0.0, -1.0), (x - side * 0.3, 0.0, h - r * 0.75), r * 0.95)
    snow_caps(arch, [(-2.5, 0.0, 9.15, 2.9, 2.5, 0.55, 0.42), (0.15, 0.05, 9.85, 3.0, 2.6, 0.6, 0.0), (2.7, 0.0, 9.1, 2.9, 2.5, 0.55, -0.42),
        (-4.5, 0.0, 7.55, 2.2, 2.3, 0.45, 0.8), (4.6, 0.0, 7.45, 2.2, 2.3, 0.45, -0.8)])
    growlers(arch, [(-7.3, 1.9, 0.7), (6.9, -1.9, 0.8), (-5.2, -2.3, 0.55)])
    icicles(arch, [(-2.6, 0.3, 7.0, 0.7), (-1.4, -0.4, 7.45, 1.0), (-0.3, 0.2, 7.7, 0.6), (0.9, -0.2, 7.7, 1.1), (2.0, 0.4, 7.3, 0.75),
        (3.0, -0.3, 6.75, 0.55)])
    return arch


def slab_arch():
    """Una losa caída: una torre de hielo de un lado (dos bloques grandes
    apilados, con un contrafuerte), una pata más baja del otro y una losa
    larga apoyada entre las dos, inclinada."""
    arch = Arch("arch_1", 7202, half=3.8, roof=7.9)
    rng = arch.rng
    # La torre (a la izquierda): un bloque gordo abajo, con un escalón, y
    # otro más angosto arriba, corrido hacia el hueco.
    tx = -6.3
    low = tiers(rng, [(-1.6, 2.5, 2.6), (0.5, 2.4, 2.5), (4.4, 2.25, 2.3, 0.1), (5.5, 1.85, 1.9, 0.25)], sides=7, at=(tx, 0.0),
        wobble=0.13, twist=0.3)
    cut(low, (tx + 2.25, 0.0, 0.0), (1.0, 0.12, -0.05))
    cut(low, (tx, 2.2, 0.0), (0.25, 1.0, 0.1))
    arch.add(low)
    arch.capsule((tx, 0.0, -1.0), (tx + 0.1, 0.0, 3.6), 2.25)
    ux = tx + 0.7
    up = tiers(rng, [(4.0, 2.0, 2.0), (7.6, 1.9, 1.85, 0.1), (9.3, 1.75, 1.7, 0.15), (9.8, 1.2, 1.25, 0.2)], sides=6, at=(ux, -0.1),
        wobble=0.12, twist=0.5)
    cut(up, (ux + 1.75, 0.0, 0.0), (1.0, -0.15, -0.04))
    cut(up, (ux - 1.7, 0.0, 0.0), (-1.0, 0.3, 0.2))
    arch.add(up)
    arch.capsule((ux, -0.1, 4.6), (ux + 0.15, -0.1, 8.2), 1.8)
    # Contrafuerte: un bloque más bajo pegado por afuera.
    bx = tx - 1.7
    side_block = tiers(rng, [(-1.4, 1.3, 1.5), (0.4, 1.25, 1.45), (2.8, 1.1, 1.25, 0.2), (3.5, 0.7, 0.85, 0.3)], sides=6, at=(bx, 1.5),
        wobble=0.15)
    arch.add(side_block, deepen=False)
    arch.capsule((bx, 1.5, -1.0), (bx + 0.2, 1.5, 2.4), 1.2)
    # La pata corta (a la derecha): bloques apilados.
    px = 5.75
    chain(arch, [(px + 0.2, 0.1, -1.4, 2.0), (px, -0.1, 2.3, 1.8), (px - 0.1, 0.1, 5.0, 1.65), (px - 0.15, 0.0, 6.2, 1.35)], sides=6,
        wobble=0.14, cuts=0.8, depth=1.1)
    # La losa: una placa larga y chata, apoyada arriba de la torre y de la
    # pata, inclinada.
    a = Vector((ux - 0.6, 0.0, 10.25))
    b = Vector((px + 1.5, 0.0, 7.45))
    length = (b - a).length
    slab = chunk(rng, (length, 3.6, 1.3), n=30, at=(0.0, 0.0, -0.65), round_=0.12)
    roughen(slab, rng, 0.07)
    tilt = math.atan2(b.z - a.z, b.x - a.x)
    m = Matrix.Translation((a + b) * 0.5) @ Matrix.Rotation(-tilt, 4, "Y")
    for v in slab.verts:
        v.co = m @ v.co
    slab.normal_update()
    arch.add(slab, snow_up=0.7)
    for y in (-1.1, 0.0, 1.1):
        arch.capsule((a.x + 0.5, y, a.z - 0.1), (b.x - 0.5, y, b.z + 0.1), 0.7)
    # Un bloque caído arriba de la losa (sobre la torre) y nieve.
    top = chunk(rng, (2.3, 2.0, 1.5), n=12, at=(ux - 0.2, 0.3, 10.7), round_=0.35)
    arch.add(top, deepen=False, snow_up=0.6)
    arch.sphere((ux - 0.2, 0.3, 11.4), 1.1)
    snow_caps(arch, [(-2.6, 0.1, 10.05, 3.2, 2.7, 0.5, tilt), (0.9, -0.1, 9.25, 3.0, 2.6, 0.45, tilt), (4.4, 0.1, 8.45, 3.0, 2.7, 0.45, tilt),
        (bx + 0.25, 1.5, 3.4, 1.3, 1.5, 0.4, 0.0)])
    growlers(arch, [(7.7, 1.7, 0.7), (-7.4, -2.3, 0.75), (4.6, -2.5, 0.5)])
    icicles(arch, [(-3.4, 0.6, 9.1, 0.9), (-2.2, -0.8, 8.85, 1.2), (-0.9, 0.3, 8.55, 0.7), (0.5, -0.5, 8.25, 1.1), (1.9, 0.8, 7.95, 0.8),
        (3.1, -0.2, 7.7, 0.6)])
    return arch


def peaks_arch():
    """Dos picos de hielo que salen del agua, uno de cada lado, se inclinan
    uno hacia el otro y se cruzan arriba (uno pasa por delante). Cada uno
    con un pico más chico pegado por afuera."""
    arch = Arch("arch_2", 7303, half=4.6, roof=9.0)
    rng = arch.rng
    for side, y, top in ((-1.0, 0.7, 13.0), (1.0, -0.7, 12.1)):
        bx = side * 6.8
        k = top / 13.0
        # Pisos: (z, radio x, radio y, corrido hacia el centro).
        # Curvo, como un colmillo: sale casi derecho y se va acostando.
        layers = [(-1.6, 2.35, 2.3, 0.0), (0.6, 2.25, 2.2, 0.2), (3.4, 1.9, 1.85, 1.15), (6.3 * k, 1.45, 1.4, 2.8),
            (8.9 * k, 1.0, 1.0, 5.0), (11.0 * k, 0.55, 0.55, 7.3), (top, 0.04, 0.04, 9.3)]
        # En tres tramos (cada uno, un casco): así sigue la curva.
        for lo, hi in ((0, 3), (2, 5), (4, 7)):
            part = tiers(rng, [(z, rx, ry, -side * dx, 0.0) for z, rx, ry, dx in layers[lo:hi]], sides=6, at=(bx, y), wobble=0.12,
                twist=0.4)
            if lo == 0:
                # Caras lisas hacia afuera (donde se desprendió hielo).
                cut(part, (bx + side * 1.85, y, 0.0), (side, rng.uniform(-0.3, 0.3), 0.1))
                cut(part, (bx, y + 1.85 * (1.0 if y > 0 else -1.0), 0.0), (rng.uniform(-0.2, 0.2), (1.0 if y > 0 else -1.0), -0.04))
            arch.add(part, snow_up=0.72, snow_from=1.5)
        for i in range(len(layers) - 1):
            z0, rx0, ry0, dx0 = layers[i]
            z1, rx1, ry1, dx1 = layers[i + 1]
            r = (rx0 + ry0 + rx1 + ry1) * 0.25 * 0.93
            arch.capsule((bx - side * dx0, y, z0), (bx - side * dx1, y, z1), max(r, 0.2))
        # El pico chico, por afuera, y otro más chico todavía por delante.
        for dx, dy, h, r, lean in ((1.65, -0.5, 6.0, 1.3, 0.1), (0.7, 1.7, 3.4, 1.0, -0.05)):
            sx = bx + side * dx
            sy = y + dy * (1.0 if side < 0.0 else -1.0)
            small = tiers(rng, [(-1.4, r, r), (0.5, r * 0.95, r * 0.95), (h * 0.55, r * 0.62, r * 0.62, side * lean * h * 0.5),
                (h * 0.85, r * 0.3, r * 0.3, side * lean * h * 0.85), (h, 0.04, 0.04, side * lean * h)], sides=5, at=(sx, sy),
                wobble=0.14, twist=0.5)
            arch.add(small, deepen=False, snow_up=0.72, snow_from=1.5)
            arch.capsule((sx, sy, -1.0), (sx + side * lean * h * 0.6, sy, h * 0.62), r * 0.82)
    snow_caps(arch, [(-6.1, 0.7, 4.75, 1.8, 2.0, 0.4, 0.3), (6.15, -0.7, 4.55, 1.8, 2.0, 0.4, -0.3),
        (-3.3, 0.7, 8.75, 1.3, 1.5, 0.32, 0.7), (3.3, -0.7, 8.2, 1.3, 1.5, 0.32, -0.7)])
    growlers(arch, [(-5.2, -2.3, 0.6), (5.4, 2.4, 0.65)])
    return arch


# ---------------------------------------------------------------- guardar

def to_game(v):
    """De los ejes de Blender (z arriba) a los del juego (y arriba)."""
    return (round(v.x, 3), round(v.z, 3), round(-v.y, 3))


def write_shapes(arches):
    lines = [
        "class_name IceArchShapes",
        "extends RefCounted",
        "## Lo que se choca de cada arco de hielo de los aros de nitro (ver",
        "## RingIceArchLook) y sus medidas. Sale de la misma forma con la que se arma",
        "## cada malla.",
        "##",
        "## Lo escribe tools/models/ice_rings.py junto con los modelos",
        "## (assets/models/ice/arch_<n>.glb): no tocar a mano; se cambia ahí y se",
        "## vuelve a correr.",
        "##",
        "## Por arco: \"capsules\" ([ax, ay, az, bx, by, bz, radio]) y \"spheres\" ([x, y,",
        "## z, radio]), en metros y en los ejes del diseño (x: al costado, y: arriba, z:",
        "## por donde se llega); \"half_width\" y \"height\": hasta dónde llega la malla.",
        "",
        "const SHAPES := {",
    ]
    for arch in arches:
        lines.append("\t\"%s\": {" % arch.name)
        lines.append("\t\t\"half_width\": %.2f, \"height\": %.2f, \"half_depth\": %.2f," % (arch.size[0], arch.size[2], arch.size[1]))
        lines.append("\t\t\"capsules\": [")
        for a, b, r in arch.capsules:
            ga, gb = to_game(a), to_game(b)
            lines.append("\t\t\t[%s, %s, %s, %s, %s, %s, %s]," % (*ga, *gb, round(r, 3)))
        lines.append("\t\t],")
        lines.append("\t\t\"spheres\": [")
        for c, r in arch.spheres:
            lines.append("\t\t\t[%s, %s, %s, %s]," % (*to_game(c), round(r, 3)))
        lines.append("\t\t],")
        lines.append("\t},")
    lines.append("}")
    with open(SHAPES_FILE, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def main():
    arches = []
    for make in (berg_arch, slab_arch, peaks_arch):
        arch = make()
        tris = arch.export()
        arches.append(arch)
        print("%s: %d triángulos, medio ancho %.1f m, alto %.1f m, medio fondo %.1f m" % (arch.name, tris, arch.size[0], arch.size[2],
            arch.size[1]))
    write_shapes(arches)
    print("Listo: %s" % os.path.relpath(SHAPES_FILE, ROOT))


if __name__ == "__main__":
    main()
