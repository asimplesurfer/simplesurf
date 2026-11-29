"""La textura de las hojas de la selva (assets/models/jungle/leaves.png).

Cuatro dibujos en una grilla de 2 x 2, con transparencia alrededor (el juego
los recorta):
  0 (arriba a la izquierda): racimo de hojas anchas que salen de un punto.
  1 (arriba a la derecha): mata de hojitas (copa tupida).
  2 (abajo a la izquierda): hoja de helecho (un tallo con hojitas a los lados).
  3 (abajo a la derecha): hoja grande con forma de corazón.
Estilo del juego: colores planos, una mitad más clara, nervadura y un borde
oscuro. Son verdes claros: el juego los tiñe (más oscuros, otros verdes).

Lo usa tools/models/jungle.py; también se puede correr solo:
    python tools/models/leaves.py salida.png
"""
import math
import random
import sys

from PIL import Image, ImageDraw

SIZE = 1024
SS = 2  # se dibuja al doble y se achica (bordes suaves)
TILE = SIZE * SS // 2

OUTLINE = (22, 48, 20, 255)
VEIN = (38, 84, 30, 255)


def _green(rng, light=0.0):
    base = [(92, 158, 58), (78, 146, 52), (104, 168, 62), (86, 150, 70), (118, 170, 58)][rng.randrange(5)]
    return tuple(min(255, int(c * (1.0 + light))) for c in base) + (255,)


def _lighter(col, k=0.22):
    return tuple(min(255, int(c + (255 - c) * k)) for c in col[:3]) + (255,)


def _leaf(draw, base, angle, length, width, col, rng, curve=0.08, tip=1.0):
    """Una hoja: sale de `base` hacia `angle` (radianes, 0 = arriba)."""
    d = (math.sin(angle), -math.cos(angle))
    p = (-d[1], d[0])
    bend = rng.uniform(-curve, curve)
    left, right, mid = [], [], []
    n = 18
    for i in range(n + 1):
        t = i / n
        c = (base[0] + d[0] * length * t + p[0] * bend * length * math.sin(math.pi * t),
             base[1] + d[1] * length * t + p[1] * bend * length * math.sin(math.pi * t))
        w = width * (math.sin(math.pi * min(1.0, t ** 0.75)) ** 0.9) * (1.0 - 0.15 * t)
        if t > 0.85:
            w *= (1.0 - t) / 0.15 * tip + (1.0 - tip)
        left.append((c[0] + p[0] * w, c[1] + p[1] * w))
        right.append((c[0] - p[0] * w, c[1] - p[1] * w))
        mid.append(c)
    poly = left + right[::-1]
    draw.polygon(poly, fill=col)
    # Una mitad más clara (como la luz del juego).
    draw.polygon(left + mid[::-1], fill=_lighter(col))
    draw.line(mid, fill=VEIN, width=max(2, int(width * 0.08)))
    # Nervios a los costados.
    for i in range(3, n - 2, 3):
        a, b = mid[i], left[min(i + 2, n)]
        draw.line([a, b], fill=VEIN, width=max(1, int(width * 0.04)))
        a, b = mid[i], right[min(i + 2, n)]
        draw.line([a, b], fill=VEIN, width=max(1, int(width * 0.04)))
    draw.line(poly + [poly[0]], fill=OUTLINE, width=max(3, int(width * 0.09)), joint="curve")


def _broad(draw, ox, oy, rng):
    """Racimo de hojas anchas que salen de abajo al medio."""
    base = (ox + TILE * 0.5, oy + TILE * 0.95)
    leaves = []
    n = 9
    for k in range(n):
        a = -1.2 + 2.4 * k / (n - 1) + rng.uniform(-0.1, 0.1)
        length = TILE * rng.uniform(0.66, 0.8) * (1.0 - 0.28 * abs(a) / 1.2)
        leaves.append((abs(a), a, length))
    # Las de los costados atrás, las del medio adelante.
    for _, a, length in sorted(leaves, reverse=True):
        _leaf(draw, base, a, length, length * rng.uniform(0.2, 0.26), _green(rng), rng)


def _small(draw, ox, oy, rng):
    """Mata redonda de hojitas."""
    cx, cy, r = ox + TILE * 0.5, oy + TILE * 0.5, TILE * 0.36
    for k in range(60):
        a = rng.uniform(0, math.tau)
        d = r * math.sqrt(rng.uniform(0.0, 1.0))
        base = (cx + math.cos(a) * d * 0.75, cy + math.sin(a) * d * 0.75)
        # Las de afuera miran para afuera; las del medio, para cualquier lado.
        out = math.atan2(math.cos(a), -math.sin(a)) + rng.uniform(-0.6, 0.6) if d > r * 0.35 else rng.uniform(0, math.tau)
        length = TILE * rng.uniform(0.14, 0.22)
        _leaf(draw, base, out, length, length * rng.uniform(0.28, 0.36), _green(rng, rng.uniform(-0.1, 0.1)), rng, 0.15)
    # El medio, tapado (si no, queda un agujero).
    for k in range(16):
        a = rng.uniform(0, math.tau)
        base = (cx + math.cos(a) * r * 0.2 * rng.random(), cy + math.sin(a) * r * 0.2 * rng.random())
        length = TILE * rng.uniform(0.15, 0.22)
        _leaf(draw, base, rng.uniform(0, math.tau), length, length * 0.32, _green(rng, rng.uniform(-0.05, 0.12)), rng, 0.15)


def _fern(draw, ox, oy, rng):
    """Hoja de helecho: tallo de abajo arriba, hojitas a los costados."""
    n = 17
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append((ox + TILE * (0.5 + 0.07 * math.sin(t * 2.4)), oy + TILE * (0.97 - 0.92 * t)))
    for i in range(1, n):
        t = i / n
        size = TILE * 0.3 * (1.0 - t) ** 0.7 * (0.5 + 0.5 * math.sin(math.pi * min(1.0, t * 1.4)))
        for side in (-1, 1):
            a = side * (1.25 - 0.35 * t) + rng.uniform(-0.08, 0.08)
            _leaf(draw, pts[i], a, size, size * 0.3, _green(rng, 0.05), rng, 0.05)
    draw.line(pts, fill=VEIN, width=int(TILE * 0.012))
    _leaf(draw, pts[-2], 0.0, TILE * 0.08, TILE * 0.025, _green(rng), rng)


def _heart(img, ox, oy, rng):
    """Hoja grande con forma de corazón (oreja de elefante): los lóbulos y el
    tallo arriba, la punta abajo."""
    cx, cy = TILE * 0.5, TILE * 0.47
    k = TILE * 0.027
    col = _green(rng, -0.05)
    pts = []
    n = 90
    for i in range(n):
        t = math.tau * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * k, cy - y * k * 1.05))
    notch = (cx, cy - 5 * k * 1.05)
    tip = (cx, cy + 17 * k * 1.05)
    # La hoja, en su capa; lo de adentro (mitad clara, nervios) se recorta con su forma.
    mask = Image.new("L", (TILE, TILE), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)
    inside = Image.new("RGBA", (TILE, TILE), col)
    d = ImageDraw.Draw(inside)
    d.rectangle([cx, 0, TILE, TILE], fill=_lighter(col, 0.18))
    d.line([notch, tip], fill=VEIN, width=int(TILE * 0.012))
    for j in range(1, 7):
        t = j / 7
        y = notch[1] + (tip[1] - notch[1]) * t * 0.9
        for side in (-1, 1):
            d.line([(cx, y), (cx + side * TILE * 0.45, y - TILE * 0.12)], fill=VEIN, width=int(TILE * 0.006))
    layer = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    layer.paste(inside, (0, 0), mask)
    ImageDraw.Draw(layer).line(pts + [pts[0]], fill=OUTLINE, width=int(TILE * 0.012), joint="curve")
    img.alpha_composite(layer, (int(ox), int(oy)))


def make(path, seed=7):
    rng = random.Random(seed)
    img = Image.new("RGBA", (SIZE * SS, SIZE * SS), (60, 110, 40, 0))
    draw = ImageDraw.Draw(img)
    _broad(draw, 0, 0, rng)
    _small(draw, TILE, 0, rng)
    _fern(draw, 0, TILE, rng)
    _heart(img, TILE, TILE, rng)
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    # Lo transparente toma el color de lo que tiene al lado (así el borde no
    # se ve blanco con los mipmaps).
    px = img.load()
    solid = Image.new("RGBA", img.size, (40, 80, 30, 0))
    img = Image.alpha_composite(solid, img)
    img.save(path)


if __name__ == "__main__":
    make(sys.argv[1] if len(sys.argv) > 1 else "leaves.png")
