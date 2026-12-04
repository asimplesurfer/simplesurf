"""Trenza de tres mechones, apoyada sobre el cuerpo.

Cada vuelta es un óvalo inclinado: nace en el borde de la trenza (arriba) y
baja hacia el centro, donde la vuelta siguiente (del otro lado) la tapa. Las
vueltas se turnan de un lado y del otro y forman las "V" de una trenza.

Todo se funde en una sola malla (el contorno del juego marca solo la silueta,
que queda con el borde ondulado de las vueltas); las uniones entre vueltas se
dibujan con líneas (B) y la punta de cada vuelta, donde se mete debajo de la
siguiente, va con sombra (R).
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import hairlib as H

HEAD = H.REF


class Body:
    """Torso del personaje (más la ropa del pecho) en el espacio de la cabeza."""

    def __init__(self, pose="idle"):
        self.parts = []
        all_v, all_f = [], []
        for part in ("Torso", "ChestFeatures"):
            v, f = H.read_obj(os.path.join(HEAD, "%s_%s.obj" % (pose, part)))
            self.parts.append(BVHTree.FromPolygons([Vector(x) for x in v], f))
            base = len(all_v)
            all_v += v
            all_f += [tuple(base + i for i in ff) for ff in f]
        self.bvh = BVHTree.FromPolygons([Vector(x) for x in all_v], all_f)
        # El torso viene de Godot (triángulos al revés): ver para dónde apuntan
        # sus normales mirando desde bien arriba.
        top = Vector((0.0, 3.0, -0.1))
        loc, nrm, _i, _d = self.parts[0].find_nearest(top)
        self._flip = 1.0 if (top - loc).dot(nrm) >= 0 else -1.0

    def inside(self, p):
        """Distancia con signo (< 0 adentro del torso). La ropa del pecho es
        una cáscara: solo suma distancia."""
        p = Vector(p)
        loc, nrm, _i, dist = self.parts[0].find_nearest(p)
        s = 1.0 if (p - loc).dot(nrm) * self._flip >= 0 else -1.0
        d = s * dist
        loc2, _n2, _i2, d2 = self.parts[1].find_nearest(p)
        if loc2 is not None and d > 0:
            d = min(d, d2)
        return d

    def away(self, p):
        """Dirección para alejarse del cuerpo."""
        loc, _n, _i, _d = self.bvh.find_nearest(Vector(p))
        v = Vector(p) - loc
        if v.length < 1e-6:
            return Vector((0, 0, 1))
        return v.normalized() * (1.0 if self.inside(p) >= 0 else -1.0)


def push_clear(points, obstacles, need, iters=20):
    """Corre los puntos hasta que queden a `need(i)` de cada obstáculo
    (objetos con .inside(p) con signo)."""
    out = []
    for i, p in enumerate(points):
        p = Vector(p)
        for _ in range(iters):
            moved = False
            for ob in obstacles:
                d = ob.inside(p)
                if d < need(i):
                    if isinstance(ob, Body):
                        dirv = ob.away(p)
                    else:
                        dirv = (p - Vector((0.0, 0.0, -0.01))).normalized()
                    p = p + dirv * (need(i) - d + 0.002)
                    moved = True
            if not moved:
                break
        out.append(p)
    return out


class Lobe:
    def __init__(self, center, rot, radii, side, k):
        self.c = Vector(center)
        self.rot = rot  # columnas: ancho, largo (hacia abajo/adentro), frente
        self.inv = rot.transposed()
        self.r = radii
        self.side = side
        self.k = k

    def local(self, p):
        q = self.inv @ (Vector(p) - self.c)
        return Vector((q.x / self.r[0], q.y / self.r[1], q.z / self.r[2]))

    def q(self, p):
        return self.local(p).length_squared

    def point(self, u, v):
        """Punto de la superficie: u de -1 (punta de arriba, en el borde) a 1
        (punta de abajo, en el centro); v ángulo alrededor (0 = al frente)."""
        y = u
        rr = math.sqrt(max(1.0 - u * u, 0.0))
        loc = Vector((rr * math.sin(v) * self.r[0], y * self.r[1], rr * math.cos(v) * self.r[2]))
        return self.c + self.rot @ loc


def frames(spine, facing_fn):
    """Marco (tangente, frente, costado) a lo largo de la trenza, suavizado."""
    n = len(spine)
    out = []
    prev_f = None
    for i in range(n):
        t = (spine[min(i + 1, n - 1)] - spine[max(i - 1, 0)]).normalized()
        f = facing_fn(spine[i])
        f = (f - t * f.dot(t)).normalized()
        if prev_f is not None:
            f = (prev_f * 0.75 + f * 0.25)
            f = (f - t * f.dot(t)).normalized()
        b = t.cross(f).normalized()
        out.append((t, f, b))
        prev_f = f
    return out


def build(skull, spine, frame, width, pitch=0.85, tilt=38.0, start=0.0, end=None):
    """Arma las vueltas sobre la columna `spine` (re-muestreada) con el marco
    `frame[i] = (tangente, frente, costado)`. `width(s)`: medio ancho de la
    trenza a s (0..1). Devuelve (builder, lobes)."""
    bld = H.Builder(skull)
    lens = [0.0]
    for i in range(1, len(spine)):
        lens.append(lens[-1] + (spine[i] - spine[i - 1]).length)
    total = lens[-1]
    end = total if end is None else end

    def at(s):
        j = 0
        while j < len(lens) - 2 and lens[j + 1] < s:
            j += 1
        return j

    lobes = []
    s = start
    k = 0
    th = math.radians(tilt)
    while s <= end:
        j = at(s)
        p = spine[j]
        t, f, b = frame[j]
        w = width(s / total)
        side = 1 if k % 2 == 0 else -1
        long_ax = (t * math.cos(th) - b * side * math.sin(th)).normalized()
        front = f
        wide_ax = long_ax.cross(front).normalized()
        front = wide_ax.cross(long_ax).normalized()
        rot = Matrix((wide_ax, long_ax, front)).transposed()
        c = p + b * side * w * 0.3
        radii = (w * 0.56, w * 1.06, w * 0.6)
        bld.ellipsoid(c, radii, rot, seg=28, rings=16)
        lobes.append(Lobe(c, rot, radii, side, k))
        s += w * pitch
        k += 1
    return bld, lobes


def creases(lobes, facing_min=-0.15, steps=60, vsteps=40):
    """Líneas donde cada vuelta tapa la punta de abajo de la anterior."""
    lines = []
    for a, b in zip(lobes[:-1], lobes[1:]):
        pts = []
        for iv in range(vsteps + 1):
            v = -math.pi * 0.62 + math.pi * 1.24 * iv / vsteps
            hit = None
            for iu in range(steps + 1):
                u = 1.0 - 2.0 * iu / steps
                p = a.point(u, v)
                if b.q(p) > 1.0:
                    hit = p
                    break
            if hit is None:
                continue
            # Solo la parte que se ve (del lado de afuera de la trenza).
            if (hit - a.c).dot(a.rot.col[2]) < facing_min * a.r[2]:
                continue
            pts.append(hit)
        if len(pts) >= 3:
            lines.append(pts)
    return lines


def colorize(obj, lobes, smooth_iters=5, tuck=(0.22, 0.5), back=-0.5):
    """Sombra de la trenza: la punta de abajo de cada vuelta (donde se mete
    debajo de la siguiente) y la cara que mira al cuerpo."""
    mesh = obj.data
    attr = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    mesh.color_attributes.active_color = attr
    vals = np.zeros((len(mesh.vertices), 3))
    for i, v in enumerate(mesh.vertices):
        p = H.to_godot(v.co)
        n = H.to_godot(v.normal).normalized()
        best = min(lobes, key=lambda lb: abs(lb.q(p) - 1.0))
        loc = best.local(p)
        u = loc.y / max(loc.length, 1e-6) if loc.length > 0 else 0.0
        r = min(max((u - tuck[0]) / (tuck[1] - tuck[0]), 0.0), 1.0)
        facing = n.dot(best.rot.col[2])
        r = max(r, min(max((back - facing) / 0.2 + 0.5, 0.0), 1.0))
        vals[i, 0] = r
    nb = [[] for _ in mesh.vertices]
    for e in mesh.edges:
        a, b = e.vertices
        nb[a].append(b)
        nb[b].append(a)
    for _ in range(smooth_iters):
        new = vals.copy()
        for i, ns in enumerate(nb):
            if ns:
                new[i, 0] = 0.5 * vals[i, 0] + 0.5 * vals[ns, 0].mean()
        vals = new
    for i in range(len(mesh.vertices)):
        attr.data[i].color = (float(vals[i, 0]), 0.0, 0.0, 1.0)


def join_into(obj, other):
    """Suma la malla de `other` (con sus colores) a `obj` y borra `other`."""
    m2 = other.data
    c2 = m2.color_attributes["Color"]
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    col = bm.verts.layers.float_color.get("Color")
    bv = []
    for i, v in enumerate(m2.vertices):
        nv = bm.verts.new(v.co)
        nv[col] = tuple(c2.data[i].color)
        bv.append(nv)
    for poly in m2.polygons:
        try:
            f = bm.faces.new([bv[i] for i in poly.vertices])
            f.smooth = True
        except ValueError:
            pass
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = True
    bpy.data.objects.remove(other)


def front_z(body, x, y):
    """z del frente del cuerpo en (x, y) (o None si no hay cuerpo ahí)."""
    hit = body.bvh.ray_cast(Vector((x, y, 1.5)), Vector((0, 0, -1)), 3.0)
    return None if hit[0] is None else hit[0].z


def drape(body, top, xs, y0, y1, off, n=24, half=lambda t: 0.0):
    """Parte de la trenza que cae por adelante: va pegada al pecho y, pasado
    el punto más salido (el busto), cuelga derecha (z no vuelve a bajar).
    `xs(t)` la x a lo largo (t de 0 a 1), de y0 a y1. `off(t)`: separación del
    eje de la trenza a la piel."""
    pts = []
    zmax = top.z
    for i in range(n + 1):
        t = i / n
        y = lerp(y0, y1, t)
        x = xs(t)
        zs = [front_z(body, x + dx * half(t), y) for dx in (-1.0, -0.5, 0.0, 0.5, 1.0)]
        zs = [z for z in zs if z is not None]
        z = (max(zs) if zs else -1.0) + off(t)
        zmax = max(zmax, z)
        pts.append(Vector((x, y, zmax)))
    return pts


def lerp(a, b, t):
    return a + (b - a) * t
