#!/usr/bin/env python3
"""Genera la textura de ondas del agua (assets/textures/water_ripples.png).

Es un relieve de ondas chicas que se repite sin costura (se puede poner una al
lado de la otra). El shader del agua la usa para que la luz del sol y el
reflejo del cielo cambien con las ondas (ver world/water/water_main.gdshaderinc).

    R, G: hacia dónde se inclina la superficie (normal, x e y)
    B:    cuánto mira hacia arriba (normal, z)
    A:    la altura de la onda (0 = valle, 1 = cresta)

Uso:  pip install numpy pillow
      python3 tools/water_ripples.py
Después: godot --headless --path . --import
"""
import os

import numpy as np
from PIL import Image

SIZE = 256
# Cada capa: (cuántas ondas entran a lo ancho, cuánto pesa).
LAYERS = [(4, 1.0), (8, 0.55), (16, 0.28), (32, 0.12)]
# Cuánto se inclina la superficie (más = ondas más marcadas).
SLOPE = 2.2
SEED = 11
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "assets", "textures", "water_ripples.png")


def perlin(size, period, rng):
    """Ruido suave que se repite cada `period` celdas."""
    angle = rng.uniform(0.0, 2.0 * np.pi, (period, period))
    gx, gy = np.cos(angle), np.sin(angle)
    lin = np.arange(size) * period / size
    x, y = np.meshgrid(lin, lin)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    x1, y1 = (x0 + 1) % period, (y0 + 1) % period

    def dot(ix, iy, dx, dy):
        return gx[iy, ix] * dx + gy[iy, ix] * dy

    def fade(t):
        return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)

    u, v = fade(fx), fade(fy)
    top = dot(x0, y0, fx, fy) * (1.0 - u) + dot(x1, y0, fx - 1.0, fy) * u
    bottom = dot(x0, y1, fx, fy - 1.0) * (1.0 - u) + dot(x1, y1, fx - 1.0, fy - 1.0) * u
    return top * (1.0 - v) + bottom * v


def main():
    rng = np.random.default_rng(SEED)
    height = np.zeros((SIZE, SIZE))
    for period, weight in LAYERS:
        height += perlin(SIZE, period, rng) * weight
    height = (height - height.min()) / (height.max() - height.min())
    # Pendiente (con la textura repetida: los bordes siguen del otro lado).
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * SIZE / 16.0
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * SIZE / 16.0
    nx, ny, nz = -dx * SLOPE, -dy * SLOPE, np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgba = np.stack([nx / length * 0.5 + 0.5, ny / length * 0.5 + 0.5, nz / length * 0.5 + 0.5, height], axis=-1)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray(np.round(rgba * 255.0).astype(np.uint8), "RGBA").save(OUT)
    slope = np.sqrt(nx * nx + ny * ny) / length
    print("escrita %s (inclinación media %.2f, máxima %.2f)" % (OUT, slope.mean(), slope.max()))


if __name__ == "__main__":
    main()
