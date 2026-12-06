"""La textura de las hojas de la selva (assets/models/jungle/leaves.png).

Cuatro dibujos en una grilla de 2 x 2, con transparencia alrededor (el juego
los recorta):
  0 (arriba a la izquierda): racimo de hojas anchas que salen de un punto.
  1 (arriba a la derecha): mata de hojas (copa tupida).
  2 (abajo a la izquierda): hoja de helecho (un tallo con hojitas a los lados).
  3 (abajo a la derecha): hoja grande con forma de corazón.
Estilo del juego, simple: cada hoja de un solo color plano (apenas un tono
más clara o más oscura que la de al lado, para que se distingan), sin
nervaduras ni bordes dibujados. Se tienen que leer como una masa de follaje,
no como hojas dibujadas una por una. Son verdes medios: el juego los tiñe
(más oscuros, otros verdes).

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

# El verde de las hojas (sRGB): el del relleno de las copas en jungle.py
# (CORE) sale de acá, así no se ve como una mancha aparte.
GREENS = [(84, 136, 60), (76, 128, 56), (92, 144, 64), (80, 132, 66), (96, 140, 58)]


def _green(rng, light=0.0):
    base = GREENS[rng.randrange(len(GREENS))]
    return tuple(max(0, min(255, int(c * (1.0 + light)))) for c in base) + (255,)


def _shade(col, k):
    """El mismo color, un poco más claro (k > 0) o más oscuro (k < 0)."""
    if k >= 0:
        return tuple(min(255, int(c + (255 - c) * k)) for c in col[:3]) + (255,)
    return tuple(int(c * (1.0 + k)) for c in col[:3]) + (255,)


def _leaf(draw, base, angle, length, width, col, rng, curve=0.08, half=0.0):
    """Una hoja lisa: sale de `base` hacia `angle` (radianes, 0 = arriba).
    Con `half` > 0, una mitad apenas más clara (da volumen sin dibujar nada)."""
    d = (math.sin(angle), -math.cos(angle))
    p = (-d[1], d[0])
    bend = rng.uniform(-curve, curve)
    left, right, mid = [], [], []
    n = 16
    for i in range(n + 1):
        t = i / n
        c = (base[0] + d[0] * length * t + p[0] * bend * length * math.sin(math.pi * t),
             base[1] + d[1] * length * t + p[1] * bend * length * math.sin(math.pi * t))
        w = width * (math.sin(math.pi * min(1.0, t ** 0.75)) ** 0.9) * (1.0 - 0.15 * t)
        left.append((c[0] + p[0] * w, c[1] + p[1] * w))
        right.append((c[0] - p[0] * w, c[1] - p[1] * w))
        mid.append(c)
    draw.polygon(left + right[::-1], fill=col)
    if half > 0:
        draw.polygon(left + mid[::-1], fill=_shade(col, half))


def _broad(draw, ox, oy, rng):
    """Racimo de hojas anchas que salen de abajo al medio."""
    base = (ox + TILE * 0.5, oy + TILE * 0.95)
    leaves = []
    n = 7
    for k in range(n):
        a = -1.15 + 2.3 * k / (n - 1) + rng.uniform(-0.08, 0.08)
        length = TILE * rng.uniform(0.68, 0.8) * (1.0 - 0.28 * abs(a) / 1.15)
        leaves.append((abs(a), a, length))
    # Las de los costados atrás (más oscuras), las del medio adelante.
    for far, a, length in sorted(leaves, reverse=True):
        col = _shade(_green(rng), -0.12 * far)
        _leaf(draw, base, a, length, length * rng.uniform(0.24, 0.29), col, rng, half=0.06)


def _small(draw, ox, oy, rng):
    """Mata redonda: una mancha de hojas lisas, tupida en el medio, con el
    borde hecho de puntas de hojas."""
    cx, cy, r = ox + TILE * 0.5, oy + TILE * 0.5, TILE * 0.33
    # El medio, lleno (de lejos es lo que se ve: una masa de un color).
    fill = _green(rng, -0.08)
    draw.ellipse([cx - r * 0.72, cy - r * 0.72, cx + r * 0.72, cy + r * 0.72], fill=fill)
    # Hojas en anillos, todas mirando para afuera: primero el de afuera
    # (más oscuro), encima el de adentro (más claro).
    for ring, (count, dist, size, light) in enumerate([(20, 0.55, 0.25, -0.06), (11, 0.22, 0.24, 0.05)]):
        turn = rng.uniform(0, math.tau)
        for k in range(count):
            a = turn + math.tau * k / count + rng.uniform(-0.1, 0.1)
            d = r * dist * rng.uniform(0.9, 1.1)
            base = (cx + math.cos(a) * d, cy + math.sin(a) * d)
            out = math.atan2(math.cos(a), -math.sin(a)) + rng.uniform(-0.2, 0.2)
            length = TILE * size * rng.uniform(0.88, 1.08)
            col = _shade(_green(rng), light + rng.uniform(-0.03, 0.03))
            _leaf(draw, base, out, length, length * rng.uniform(0.32, 0.37), col, rng, 0.1)


def _fern(draw, ox, oy, rng):
    """Hoja de helecho: tallo de abajo arriba, hojitas a los costados (todo
    del mismo verde)."""
    col = _green(rng, 0.04)
    n = 12
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append((ox + TILE * (0.5 + 0.06 * math.sin(t * 2.4)), oy + TILE * (0.97 - 0.92 * t)))
    draw.line(pts, fill=_shade(col, -0.15), width=int(TILE * 0.014))
    for i in range(1, n):
        t = i / n
        size = TILE * 0.32 * (1.0 - t) ** 0.7 * (0.55 + 0.45 * math.sin(math.pi * min(1.0, t * 1.4)))
        for side in (-1, 1):
            a = side * (1.2 - 0.35 * t) + rng.uniform(-0.06, 0.06)
            _leaf(draw, pts[i], a, size, size * 0.32, _shade(col, rng.uniform(-0.04, 0.04)), rng, 0.04)
    _leaf(draw, pts[-2], 0.0, TILE * 0.09, TILE * 0.03, col, rng)


def _heart(draw, ox, oy, rng):
    """Hoja grande con forma de corazón (oreja de elefante): los lóbulos y el
    tallo arriba, la punta abajo. Lisa, con una mitad apenas más clara."""
    cx, cy = ox + TILE * 0.5, oy + TILE * 0.47
    k = TILE * 0.027
    col = _green(rng, -0.05)
    left, right = [], []
    n = 90
    for i in range(n + 1):
        t = math.pi * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        right.append((cx + x * k, cy - y * k * 1.05))
        left.append((cx - x * k, cy - y * k * 1.05))
    draw.polygon(left, fill=col)
    draw.polygon(right, fill=_shade(col, 0.07))


def make(path, seed=7):
    rng = random.Random(seed)
    img = Image.new("RGBA", (SIZE * SS, SIZE * SS), (60, 110, 40, 0))
    draw = ImageDraw.Draw(img)
    _broad(draw, 0, 0, rng)
    _small(draw, TILE, 0, rng)
    _fern(draw, 0, TILE, rng)
    _heart(draw, TILE, TILE, rng)
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    # Lo transparente toma un verde parecido (así el borde no se ve blanco
    # con los mipmaps).
    solid = Image.new("RGBA", img.size, (70, 118, 52, 0))
    img = Image.alpha_composite(solid, img)
    img.save(path)


if __name__ == "__main__":
    make(sys.argv[1] if len(sys.argv) > 1 else "leaves.png")
