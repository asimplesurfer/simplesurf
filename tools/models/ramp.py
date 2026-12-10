"""Rampas de hielo (pieza "ramp" de los mapas), armadas con Blender.

    pip install bpy pillow numpy     (Blender como módulo de Python, una vez;
                                      necesita Python 3.11)
    python tools/models/ramp.py
    godot --headless --path . --import

Genera assets/models/ice/ramp_<n>.glb, una por tamaño (0 chica, 1 normal,
2 grande): una cuña de hielo que flota. Por arriba, la pista: hielo azul
pulido en el medio (el carril, con caras en punta de flecha hacia donde se
sale volando), un filo de hielo claro y nieve en los bordes. A los costados
y atrás, paredes de hielo facetado con lomos de nieve. Por abajo sigue
hondo (como todo témpano): cuando una ola grande la levanta de punta, lo que
asoma es más pared de hielo y nunca se le ve el fondo.

La forma de la pista tiene que ser LA MISMA que usa el juego para llevar al
surfista (RampPiece, world/pieces/ramp.gd): SIZES, ENTRY_FLARE, SINK y
profile() están copiados de ahí, y un test compara el modelo con esos
números. Si se cambia uno, se cambia el otro.

Ejes: el surfista entra por -y de Blender (+z en el juego) y sale volando
por +y (-z en el juego); z = arriba, el agua en z = 0.
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ice_common import (  # noqa: E402
    ICE_BLUE, ICE_DEEP, ICE_LIGHT, SNOW, SNOW_SHADE, chunk, cut, export_colored, join, mix, paint, place, tiers,
)

import bmesh  # noqa: E402  (después de ice_common, que trae bpy)

# Por tamaño: largo, medio ancho de la pista arriba (en la salida) y alto de
# la salida sobre el agua (m). Igual que RampPiece.SIZES.
SIZES = [(9.0, 2.6, 1.5), (12.0, 3.2, 2.3), (16.0, 4.0, 3.4)]
# La entrada es más ancha que la salida (así es fácil embocarla).
ENTRY_FLARE = 1.3
# La entrada queda apenas hundida: el agua la tapa y se sube sin escalón.
SINK = 0.25
# Filas de caras a lo largo de la pista.
ROWS = 8
# Parte del ancho que ocupa el carril azul del medio, y el filo claro.
LANE = 0.6
RIM = 0.71

# Qué es cada cara de la pista (las demás se pintan solas: ver ice_common.paint).
AUTO, LANE_A, LANE_B, RIM_ICE, EDGE_SNOW, BANK = 0, 1, 2, 3, 4, 5


def profile(t):
    """Cuánto sube la pista (0 a 1) a lo largo (t: 0 = entrada, 1 = salida):
    arranca suave y se empina hacia la salida."""
    return t * (0.5 + 0.5 * t)


def deck_z(t, height):
    return height * profile(t) - SINK * (1.0 - t) ** 2


def half_width(t, half):
    return half * (ENTRY_FLARE + (1.0 - ENTRY_FLARE) * t)


def ramp(level):
    length, half, height = SIZES[level]
    rng = random.Random(7000 + level)
    # Cuánto se hunde atrás, bajo la punta (m). Una ola grande la levanta de
    # punta hasta RampPiece.MAX_PITCH (0,35 por metro de largo): con esto ni
    # así se le ve el fondo. Hacia la entrada se hunde menos.
    draft = 0.35 * length + 0.6

    def draft_at(t):
        return draft * (0.4 + 0.6 * t)
    bm = bmesh.new()
    tag = bm.faces.layers.int.new("tag")

    def face(points, kind=AUTO):
        f = bm.faces.new(points)
        f[tag] = kind
        return f

    def y_of(t):
        return (t - 0.5) * length

    # --- La pista: por fila, siete puntos de costado a costado. El del medio
    # va medio paso adelantado (así las caras del carril quedan en punta).
    rows = []
    for i in range(ROWS + 1):
        t = i / ROWS
        tc = min(1.0, t + 0.5 / ROWS) if i < ROWS else 1.0
        row = []
        for k in (-1.0, -RIM, -LANE, 0.0, LANE, RIM, 1.0):
            tt = tc if k == 0.0 else t
            # El carril y el filo no son rectos (es hielo gastado, no pintura);
            # la entrada tampoco. La altura no cambia: es la de la pista.
            if abs(k) in (LANE, RIM):
                k *= 1.0 + rng.uniform(-0.05, 0.05)
            if i == 0 and k != 0.0:
                tt = rng.uniform(-0.03, 0.02)
            row.append(bm.verts.new((k * half_width(tt, half), y_of(tt), deck_z(max(tt, 0.0), height))))
        rows.append(row)
    for i in range(ROWS):
        a, b = rows[i], rows[i + 1]
        lane = LANE_A if i % 2 == 0 else LANE_B
        # Nieve en los bordes, filo de hielo claro y el carril (dos caras en V).
        face((a[0], a[1], b[1], b[0]), EDGE_SNOW)
        face((a[1], a[2], b[2], b[1]), RIM_ICE)
        face((a[2], a[3], b[3], b[2]), lane)
        face((a[3], a[4], b[4], b[3]), lane)
        face((a[4], a[5], b[5], b[4]), RIM_ICE)
        face((a[5], a[6], b[6], b[5]), EDGE_SNOW)

    # --- Los costados: del borde de la pista sube a un lomo de nieve (más alto
    # hacia la punta: la pista queda como un tobogán entre dos lomos), baja a
    # un hombro, a la panza (a la altura del agua, lo más ancho) y a la quilla
    # (hundida, más angosta). En la parte baja no hay lomo: por ahí se sube
    # de costado.
    def j(a):
        return rng.uniform(-a, a)

    def side_ring(i, s):
        t = i / ROWS
        w = half_width(t, half)
        zd = deck_z(t, height)
        y = y_of(t)
        top = rows[i][6 if s > 0 else 0]
        ring = [top]
        high = zd > 0.3
        if high:
            bank = min(1.0, (zd - 0.3) / 0.8) * (0.2 + 0.05 * height) * rng.uniform(0.7, 1.3)
            ring.append(bm.verts.new((s * (w + 0.42 + j(0.1)), y + j(0.25), zd + bank)))
            # Hasta acá llega la nieve; más abajo, la pared de hielo.
            ring.append(bm.verts.new((s * (w + 0.8 + j(0.1)), y + j(0.3), zd - rng.uniform(0.05, 0.3))))
            ring.append(bm.verts.new((s * (w + 1.0 + j(0.14)), y + j(0.35), zd * rng.uniform(0.3, 0.6))))
        ring.append(bm.verts.new((s * (w + (1.08 if high else 0.5) + j(0.1)), y + j(0.3), min(zd - 0.15, -0.08))))
        # Bajo el agua: un escalón a media profundidad y la quilla.
        d = draft_at(t)
        ring.append(bm.verts.new((s * (w * 0.95 + 0.35 + j(0.18)), y + j(0.3), -d * rng.uniform(0.32, 0.48))))
        ring.append(bm.verts.new((s * (w * 0.6 + j(0.1)), y + j(0.2), -d * rng.uniform(0.9, 1.0))))
        return ring

    def strip(ra, rb):
        """Caras entre dos anillos vecinos (uno puede tener más puntos: los
        de más se cierran en abanico contra el último punto en común)."""
        # Los tres últimos (panza, escalón hundido y quilla) van juntos.
        face((ra[-2], ra[-1], rb[-1], rb[-2]))
        face((ra[-3], ra[-2], rb[-2], rb[-3]))
        ua, ub = ra[:-2], rb[:-2]
        if len(ua) == len(ub):
            for k in range(len(ua) - 1):
                # (Con lomo: sus dos caras, la de adentro y la de afuera, son nieve.)
                face((ua[k], ua[k + 1], ub[k + 1], ub[k]), BANK if len(ua) == 5 and k < 2 else AUTO)
        else:
            long_, short = (ua, ub) if len(ua) > len(ub) else (ub, ua)
            # short = [borde, panza]; long_ = [borde, lomo, nieve, hombro, panza].
            face((long_[0], long_[1], short[0]), BANK)
            face((long_[1], long_[2], short[0]), BANK)
            face((long_[2], long_[3], short[1], short[0]))
            face((long_[3], long_[4], short[1]))

    sides = {}
    for s in (-1.0, 1.0):
        rings = [side_ring(i, s) for i in range(ROWS + 1)]
        sides[s] = rings
        for i in range(ROWS):
            strip(rings[i], rings[i + 1])

    # --- La entrada: el borde hundido baja hasta la quilla.
    front = rows[0]
    keel_l, keel_r = sides[-1.0][0][-1], sides[1.0][0][-1]
    under_l, under_r = sides[-1.0][0][-2], sides[1.0][0][-2]
    belly_l, belly_r = sides[-1.0][0][-3], sides[1.0][0][-3]
    nose = bm.verts.new((j(0.3), y_of(0.0) - 0.6, -draft_at(0.0) * 0.4))
    # (El borde de adelante de la pista hace una V: el punto del medio va adelantado.)
    face((belly_l, front[0], front[1], front[2], front[3], nose))
    face((nose, front[3], front[4], front[5], front[6], belly_r))
    face((under_l, belly_l, nose))
    face((nose, belly_r, under_r))
    face((keel_l, under_l, nose))
    face((nose, under_r, keel_r))
    face((keel_l, nose, keel_r))

    # --- Atrás (debajo de la punta): una pared rota, con un alero arriba, un
    # escalón a media altura y la panza al nivel del agua.
    back = rows[ROWS]
    yb = y_of(1.0)
    left, right = sides[-1.0][ROWS], sides[1.0][ROWS]
    # De costado a costado: el lomo y el hombro de la izquierda, la pista, y
    # los de la derecha. Cada columna: (punto de arriba, x).
    tops = [left[1], back[0], back[2], back[3], back[4], back[6], right[1]]
    lip, ledge, belly, under, keel = [], [], [], [], []
    for n, v in enumerate(tops):
        x = v.co.x
        edge = n in (0, len(tops) - 1)
        out = 0.0 if edge else 1.0
        lip.append(bm.verts.new((x, yb + 0.12 + 0.3 * out * rng.random(), v.co.z - rng.uniform(0.25, 0.45))))
        ledge.append(bm.verts.new((x * 1.03, yb + 0.2 + out * rng.uniform(0.15, 0.7), height * rng.uniform(0.3, 0.5))))
        belly.append(bm.verts.new((x * 1.05, yb + 0.25 + out * rng.uniform(0.3, 0.7), -0.1)))
        under.append(bm.verts.new((x * 0.98, yb + 0.1 + out * rng.uniform(0.0, 0.5), -draft * rng.uniform(0.32, 0.48))))
        keel.append(bm.verts.new((x * 0.6, yb - rng.uniform(0.3, 0.9), -draft * rng.uniform(0.9, 1.0))))
    for n in range(len(tops) - 1):
        # (Entre columna y columna de la pista puede haber un punto de más.)
        between = [v for v in back if tops[n].co.x < v.co.x < tops[n + 1].co.x] if 0 < n < len(tops) - 2 else []
        face([tops[n + 1]] + between[::-1] + [tops[n], lip[n], lip[n + 1]])
        face((lip[n + 1], lip[n], ledge[n], ledge[n + 1]))
        face((ledge[n + 1], ledge[n], belly[n], belly[n + 1]))
        face((belly[n + 1], belly[n], under[n], under[n + 1]))
        face((under[n + 1], under[n], keel[n], keel[n + 1]))
    # Las esquinas de atrás, con los costados (lomo, hombro, panza, quilla).
    for ring, n in ((left, 0), (right, len(tops) - 1)):
        face((ring[1], ring[2], lip[n]))
        face((ring[2], ring[3], ledge[n], lip[n]))
        face((ring[3], ring[4], belly[n], ledge[n]))
        face((ring[4], ring[5], under[n], belly[n]))
        face((ring[5], ring[6], keel[n], under[n]))
    # Por abajo no se ve nunca: una tapa simple.
    bottom = [sides[-1.0][i][-1] for i in range(ROWS + 1)] + keel + [sides[1.0][i][-1] for i in range(ROWS, -1, -1)]
    face(bottom[::-1])

    # Es un cuerpo cerrado: todas las caras, para afuera. (Blender las deja
    # parejas pero a veces todas para adentro: la pista tiene que mirar para
    # arriba, y si no, se dan vuelta todas.)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    if sum(f.normal.z for f in bm.faces if f[tag] in (LANE_A, LANE_B)) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.normal_update()

    # --- Bloques rotos, para que sea un hielo del lugar y no una rampa de
    # fábrica. Todo por fuera de la pista (y adentro de lo que se choca: ver
    # RampPiece.SHOULDER y BACK).
    # A los lados de la punta, dos bloques que marcan por dónde se sale: de
    # un lado un colmillo alto, del otro uno bajo y ancho (no es simétrica).
    tall = rng.choice((-1.0, 1.0))
    for s in (-1.0, 1.0):
        big = s == tall
        h = height + (rng.uniform(0.9, 1.2) + 0.1 * height if big else rng.uniform(0.35, 0.6))
        lean = rng.uniform(0.05, 0.2) * s
        deep = 1.3 if big else 1.25
        fang = tiers(rng, [(height * 0.3, 0.48, 0.85 * deep), (height + 0.05, 0.45, 0.75 * deep),
            (h * 0.9, 0.36, 0.5 * deep, lean, 0.15), (h, 0.2 if big else 0.26, 0.22 * deep, lean * 1.5, 0.3)],
            sides=5, wobble=0.14, twist=0.5)
        # Una cara lisa, de cuando se partió.
        cut(fang, (0.0, 0.0, h * (0.9 if big else 0.97)), (rng.uniform(-0.6, 0.6), rng.uniform(0.3, 0.8), 1.0))
        join(bm, fang, place((s * (half + 0.62), y_of(1.0) - rng.uniform(0.75, 0.95) * deep, 0.0)))
    for n in range(2):
        # Bloques caídos al pie de la pared de atrás.
        g = rng.uniform(0.7, 1.0) + 0.08 * height
        bit = chunk(rng, (g * 1.5, g * 0.9, g), n=10, at=(0.0, 0.0, -g * 0.4), round_=0.4)
        xs = (-0.55 + 1.1 * n + rng.uniform(-0.2, 0.2)) * half
        join(bm, bit, place((xs, y_of(1.0) + 0.35, 0.0), rng.uniform(-0.4, 0.4)))

    # --- Pintar: lo demás solo (nieve arriba, hielo en las paredes, más hondo
    # cerca del agua); la pista, a mano.
    cols_out = paint(bm, rng, top=height + 1.0, snow_up=0.55, snow_from=0.3)
    # paint() triangula (cada triángulo conserva la etiqueta de su cara) y
    # devuelve los colores en el orden de las esquinas.
    out = []
    k = 0
    for f in bm.faces:
        kind = f[tag]
        t = f.calc_center_median().y / length + 0.5
        for _ in f.loops:
            c = cols_out[k]
            if kind in (LANE_A, LANE_B):
                base = mix(ICE_BLUE, ICE_DEEP, 0.2 if kind == LANE_A else 0.55)
                c = (*base, 1.0)
            elif kind == RIM_ICE:
                c = (*mix(ICE_LIGHT, SNOW, 0.25), 1.0)
            elif kind == BANK:
                # El lomo de nieve: más sombra en las caras más paradas.
                c = (*mix(SNOW, SNOW_SHADE, min(0.6, max(0.0, 1.0 - f.normal.z) * 0.7)), 0.0)
            elif kind == EDGE_SNOW:
                # Cerca del agua, hielo mojado; más arriba, nieve.
                wet = max(0.0, 1.0 - t / 0.16)
                snow = mix(SNOW, SNOW_SHADE, 0.12 + 0.1 * ((round(t * ROWS) % 2)))
                c = (*mix(snow, ICE_LIGHT, wet), 1.0 if wet > 0.5 else 0.0)
            out.append(c)
            k += 1
    return export_colored(bm, "ramp_%d" % level, out)


def main():
    for level in range(len(SIZES)):
        print("ramp_%d: %d triángulos" % (level, ramp(level)))


if __name__ == "__main__":
    main()
