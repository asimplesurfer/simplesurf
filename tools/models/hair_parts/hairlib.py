"""Herramientas para modelar pelos con Blender (bpy como módulo).

Todo se calcula en el espacio de la cabeza del juego (Godot): x a la derecha
del personaje, y arriba, z hacia la cara. El cráneo mide ~0.5 de radio.
Al crear las mallas de Blender se pasa a sus ejes (x, -z, y) y el exportador
glTF (+Y arriba) lo vuelve a dejar igual que en Godot.

Un pelo es una lista de mechones (tubos de sección elíptica que se afinan
hasta la punta) más piezas sueltas; todo se funde en una sola malla (remesh de
vóxeles), así el contorno del juego (casco invertido) solo marca la silueta y
los mechones que se separan, nunca las uniones.

Color por vértice (lo lee el juego):
  R = sombra (0..1, > 0.5 es la cara de adentro del pelo, más oscura)
  G = brillo (> 0.5)
  B = línea (> 0.5, raya oscura)
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
# Cráneos y cuerpo del juego en OBJ (los genera dump_ref.gd, ver hair.py).
REF = os.path.join(HERE, "ref")


# ------------------------------------------------------------------ cráneo

def read_obj(path):
    verts, faces = [], []
    for line in open(path):
        if line.startswith("v "):
            verts.append(tuple(float(x) for x in line.split()[1:4]))
        elif line.startswith("f "):
            faces.append(tuple(int(x.split("/")[0]) - 1 for x in line.split()[1:4]))
    return verts, faces


class Skull:
    def __init__(self, path):
        verts, faces = read_obj(path)
        self.verts = np.array(verts)
        self.faces = faces
        self.bvh = BVHTree.FromPolygons([Vector(v) for v in verts], faces)
        self.center = Vector((0.0, 0.0, -0.01))

    def point(self, d):
        """Punto del cráneo en la dirección d (desde el centro)."""
        d = Vector(d).normalized()
        hit = self.bvh.ray_cast(self.center, d, 5.0)
        if hit[0] is None:
            return self.center + d * 0.5, d
        n = hit[1]
        # El cráneo viene de Godot (triángulos al revés): normal hacia afuera.
        if n.dot(d) < 0:
            n = -n
        return hit[0], n

    def inside(self, p):
        """Distancia con signo al cráneo (< 0 adentro)."""
        if not hasattr(self, "_flip"):
            self._flip = 1.0
            loc, nrm, _i, _d = self.bvh.find_nearest(Vector((0.0, 3.0, 0.0)))
            if (Vector((0.0, 3.0, 0.0)) - loc).dot(nrm) < 0:
                self._flip = -1.0
        loc, nrm, _i, dist = self.bvh.find_nearest(Vector(p))
        if loc is None:
            return 1.0
        s = 1.0 if (Vector(p) - loc).dot(nrm) * self._flip >= 0.0 else -1.0
        return s * dist


def check_clearance(obj, skulls, hairline, clearance=0.012, margin=6.0):
    """Revisa que el pelo no se meta en la cara ni en la cabeza: los vértices
    fuera del cuero cabelludo (debajo del borde del pelo `hairline(az)` menos
    `margin` grados) tienen que estar a `clearance` o más de cada cráneo.
    Devuelve la lista de problemas (vacía si está bien)."""
    bad = []
    for v in obj.data.vertices:
        p = to_godot(v.co)
        d = p - Vector((0.0, 0.0, -0.01))
        if d.length < 1e-6:
            continue
        dn = d.normalized()
        az = math.degrees(math.atan2(dn.x, dn.z))
        el = math.degrees(math.asin(max(-1.0, min(1.0, dn.y))))
        if el > hairline(az) - margin:
            continue
        for name, sk in skulls.items():
            s = sk.inside(p)
            if s < clearance:
                bad.append((name, round(az), round(el), round(s, 3), tuple(round(x, 2) for x in p)))
                break
    return bad


def smooth01(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def sph(az, el):
    """Dirección desde el centro: az en grados (0 = cara, 90 = derecha +x,
    180 = nuca), el en grados (0 = ecuador, 90 = arriba)."""
    a, e = math.radians(az), math.radians(el)
    return Vector((math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)))


# ------------------------------------------------------------------ curvas

def catmull(points, step=0.012):
    """Curva suave (Catmull-Rom centrípeta) por los puntos, re-muestreada
    cada `step` de largo."""
    pts = [Vector(p) for p in points]
    if len(pts) < 2:
        return pts
    ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    dense = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        n = 24
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            dense.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                                + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    dense.append(pts[-1])
    # Re-muestreo por largo.
    out = [dense[0]]
    acc = 0.0
    for i in range(1, len(dense)):
        seg = (dense[i] - dense[i - 1]).length
        acc += seg
        while acc >= step:
            over = acc - step
            t = 1.0 - over / seg if seg > 0 else 1.0
            out.append(dense[i - 1].lerp(dense[i], t))
            acc = over
    if (out[-1] - dense[-1]).length > step * 0.3:
        out.append(dense[-1])
    else:
        out[-1] = dense[-1]
    return out


def axis_point(p):
    """Eje del pelo: centro de la cabeza arriba, línea vertical abajo."""
    return Vector((0.0, min(p.y, 0.02), -0.04))


def outward(p):
    v = p - axis_point(p)
    if v.length < 1e-6:
        return Vector((0, 0, -1))
    return v.normalized()


# ------------------------------------------------------------------ piezas

class Builder:
    """Junta las piezas de un pelo (en coordenadas de Godot)."""

    # Separación del borde del pelo con la piel: así el contorno del juego se
    # ve también donde el pelo toca la cara (como en un flequillo).
    LIP = 0.034  # el contorno del juego se infla 0.024 en estas medidas
    # Aire entre lo de adentro de una barba y el pecho (ver curtain).
    CHEST_GAP = 0.045
    LIP_FLAT = 9.0

    def __init__(self, skull):
        self.skull = skull
        self.skulls = [skull]  # todas las formas de cabeza (styles.py las pone)
        self.verts = []
        self.faces = []
        self.paint = []  # (verts, faces, canal) piezas que pintan (no se funden)
        # Piezas sueltas (no se funden: cada una lleva su contorno, como las
        # vueltas de una trenza o la gomita). color None = pelo.
        self.loose = []
        self.loose_color = None
        self.loose_mode = False

    # -- ayudas de posición

    def skin_dist(self, p):
        """Distancia (con signo) a la forma de cabeza más cercana."""
        return min(sk.inside(p) for sk in self.skulls)

    def lift(self, p, d, need, iters=8):
        """Corre `p` por `d` hasta quedar a `need` de todas las cabezas."""
        p = Vector(p)
        for _ in range(iters):
            s = self.skin_dist(p)
            if s >= need:
                break
            p = p + d * (need - s + 0.001)
        return p

    def surf(self, az, el, off):
        """Punto sobre el cráneo (az, el) a `off` de la piel."""
        p, n = self.skull.point(sph(az, el))
        return p + sph(az, el).lerp(n, 0.5).normalized() * off

    # -- mallas

    def begin_loose(self, color=None):
        self.loose_mode = True
        self.loose_color = color

    def end_loose(self):
        self.loose_mode = False
        self.loose_color = None

    def add_mesh(self, verts, faces):
        if self.loose_mode:
            self.loose.append(([Vector(v) for v in verts], faces, self.loose_color))
            return
        base = len(self.verts)
        self.verts.extend([Vector(v) for v in verts])
        self.faces.extend([tuple(base + i for i in f) for f in faces])

    def tube(self, points, width, thick, ring=14, step=0.012, normal_fn=None, twist=None, closed_root=True):
        """Mechón: tubo de sección elíptica por `points`. `width(t)` y
        `thick(t)` (t de 0 a 1 por el largo) son los semiejes: ancho
        (tangente a la cabeza) y grosor (hacia afuera). `twist(t)`: giro de
        la sección en radianes."""
        spine = catmull(points, step)
        n = len(spine)
        if n < 2:
            return
        # Largo acumulado.
        lens = [0.0]
        for i in range(1, n):
            lens.append(lens[-1] + (spine[i] - spine[i - 1]).length)
        total = lens[-1]
        verts, faces = [], []
        prev_b = None
        for i, p in enumerate(spine):
            t = lens[i] / total if total > 0 else 0.0
            if i == 0:
                tan = spine[1] - spine[0]
            elif i == n - 1:
                tan = spine[-1] - spine[-2]
            else:
                tan = spine[i + 1] - spine[i - 1]
            tan.normalize()
            out = normal_fn(p, t) if normal_fn else outward(p)
            nrm = out - tan * out.dot(tan)
            if nrm.length < 1e-5:
                nrm = prev_b.cross(tan) if prev_b else Vector((0, 0, 1))
            nrm.normalize()
            b = tan.cross(nrm).normalized()
            if prev_b is not None and b.dot(prev_b) < 0:
                b = -b
                nrm = -nrm
            prev_b = b
            if twist:
                a = twist(t)
                b, nrm = b * math.cos(a) + nrm * math.sin(a), nrm * math.cos(a) - b * math.sin(a)
            w = max(width(t), 0.002)
            th = max(thick(t), 0.002)
            for k in range(ring):
                ang = 2 * math.pi * k / ring
                verts.append(p + b * (w * math.cos(ang)) + nrm * (th * math.sin(ang)))
        for i in range(n - 1):
            for k in range(ring):
                a = i * ring + k
                b2 = i * ring + (k + 1) % ring
                c = (i + 1) * ring + (k + 1) % ring
                d = (i + 1) * ring + k
                faces.append((a, d, c, b2))
        # Tapas.
        verts.append(spine[0])
        root = len(verts) - 1
        for k in range(ring):
            faces.append((root, k, (k + 1) % ring))
        tip_dir = (spine[-1] - spine[-2]).normalized()
        verts.append(spine[-1] + tip_dir * 0.004)
        tip = len(verts) - 1
        last = (n - 1) * ring
        for k in range(ring):
            faces.append((last + (k + 1) % ring, last + k, tip))
        self.add_mesh(verts, faces)
        return spine

    def ellipsoid(self, center, radii, rot=None, seg=24, rings=14):
        verts, faces = [], []
        for r in range(rings + 1):
            v = math.pi * r / rings
            for s in range(seg):
                u = 2 * math.pi * s / seg
                p = Vector((math.sin(v) * math.cos(u) * radii[0], math.cos(v) * radii[1],
                            math.sin(v) * math.sin(u) * radii[2]))
                if rot is not None:
                    p = rot @ p
                verts.append(Vector(center) + p)
        for r in range(rings):
            for s in range(seg):
                a = r * seg + s
                b = r * seg + (s + 1) % seg
                faces.append((a, b, b + seg, a + seg))
        self.add_mesh(verts, faces)

    def torus(self, center, axis, major, minor, seg=28, rings=10):
        axis = Vector(axis).normalized()
        a = axis.orthogonal().normalized()
        b = axis.cross(a).normalized()
        verts, faces = [], []
        for i in range(seg):
            u = 2 * math.pi * i / seg
            d = a * math.cos(u) + b * math.sin(u)
            for j in range(rings):
                v = 2 * math.pi * j / rings
                verts.append(Vector(center) + d * (major + minor * math.cos(v)) + axis * (minor * math.sin(v)))
        for i in range(seg):
            for j in range(rings):
                i2, j2 = (i + 1) % seg, (j + 1) % rings
                faces.append((i * rings + j, i2 * rings + j, i2 * rings + j2, i * rings + j2))
        self.add_mesh(verts, faces)

    def cap(self, off, hairline, rows=40, cols=96, extra_back=0.0):
        """Casquete: la piel del cráneo inflada `off(az, el)` (por dentro va
        0.03 adentro de la piel, así tiene grosor), desde la coronilla hasta
        `hairline(az)` (elevación del borde del pelo para cada azimut).
        Volumen cerrado y con las caras hacia afuera."""
        verts, faces = [], []

        def ring_point(az, el, sign):
            p, n = self.skull.point(sph(az, el))
            d = sph(az, el).lerp(n, 0.5).normalized()
            q = p + d * (off(az, el) if sign > 0 else -0.03)
            # Cerca del borde: por dentro sale de la piel (queda a LIP) y por
            # fuera tiene grosor, así el contorno se dibuja en el borde.
            # Por dentro, los últimos LIP_FLAT° van despegados del todo y en
            # 5° más vuelve a la piel: así el contorno que se ve por el hueco
            # no lo tapa la frente aunque se mire de abajo. Por fuera el grosor
            # crece de a poco (sin escalón).
            de = el - hairline(az)
            if sign > 0:
                k = 1.0 - smooth01((de - self.LIP_FLAT) / 14.0)
                if k > 0.0:
                    q = q.lerp(self.lift(p + d * off(az, el), d, self.LIP + 0.026), k)
            else:
                k = 1.0 - smooth01((de - self.LIP_FLAT) / 5.0)
                if k > 0.0:
                    q = q.lerp(self.lift(p, d, self.LIP), k)
            return q

        # Polos (coronilla) de afuera y de adentro.
        verts.append(ring_point(0.0, 90.0, 1))
        verts.append(ring_point(0.0, 90.0, -1))
        P_OUT, P_IN = 0, 1
        R = rows  # filas sin contar el polo
        base_out = len(verts)
        for c in range(cols):
            az = 360.0 * c / cols
            edge = hairline(az)
            for r in range(1, rows + 1):
                el = 90.0 - (90.0 - edge) * r / rows
                verts.append(ring_point(az, el, 1))
        base_in = len(verts)
        for c in range(cols):
            az = 360.0 * c / cols
            edge = hairline(az)
            for r in range(1, rows + 1):
                el = 90.0 - (90.0 - edge) * r / rows
                verts.append(ring_point(az, el, -1))

        def o(c, r):
            return base_out + (c % cols) * R + (r - 1)

        def i(c, r):
            return base_in + (c % cols) * R + (r - 1)

        for c in range(cols):
            # Abanico del polo (afuera hacia afuera, adentro al revés).
            faces.append((P_OUT, o(c, 1), o(c + 1, 1)))
            faces.append((P_IN, i(c + 1, 1), i(c, 1)))
            for r in range(1, rows):
                faces.append((o(c, r), o(c, r + 1), o(c + 1, r + 1), o(c + 1, r)))
                faces.append((i(c, r), i(c + 1, r), i(c + 1, r + 1), i(c, r + 1)))
            # Borde: une afuera con adentro.
            faces.append((o(c, rows), i(c, rows), i(c + 1, rows), o(c + 1, rows)))
        self.add_mesh(verts, faces)

    def curtain(self, azs, column, keep, thick, rows=48, step=0.01):
        """Cortina de pelo: una columna por azimut de `azs` (lista ordenada).
        `column(az)` da el camino (lista de puntos) de la raíz a la punta más
        larga; `keep(az)` la fracción del largo que queda (el borde de abajo,
        con sus puntas); `thick(az, s)` el grosor (s de 0 a 1 por lo que
        queda). Es un volumen cerrado: afuera, adentro, costados y bordes."""
        cols = len(azs)
        outer = []
        for az in azs:
            spine = catmull(column(az), step)
            lens = [0.0]
            for i in range(1, len(spine)):
                lens.append(lens[-1] + (spine[i] - spine[i - 1]).length)
            total = lens[-1] * min(max(keep(az), 0.02), 1.0)
            col = []
            j = 0
            for r in range(rows + 1):
                target = total * r / rows
                while j < len(lens) - 2 and lens[j + 1] < target:
                    j += 1
                seg = lens[j + 1] - lens[j]
                t = (target - lens[j]) / seg if seg > 0 else 0.0
                col.append(spine[j].lerp(spine[j + 1], min(max(t, 0.0), 1.0)))
            outer.append(col)
        # Normales de la superficie de afuera (hacia afuera de la cabeza).
        inner = []
        for c in range(cols):
            col = []
            for r in range(rows + 1):
                p = outer[c][r]
                du = outer[min(c + 1, cols - 1)][r] - outer[max(c - 1, 0)][r]
                dv = outer[c][min(r + 1, rows)] - outer[c][max(r - 1, 0)]
                n = du.cross(dv)
                if n.length < 1e-8:
                    n = outward(p)
                n.normalize()
                if n.dot(outward(p)) < 0:
                    n = -n
                t = thick(azs[c], r / rows)
                room = self.skin_dist(p) - self.LIP
                # Con un cuerpo (una barba sobre el pecho): por dentro no lo toca.
                if getattr(self, "chest", None) is not None:
                    room = min(room, self.chest.inside(p) - self.CHEST_GAP)
                t = min(t, max(room, 0.015))
                col.append(p - n * t)
            inner.append(col)
        verts = []
        for c in range(cols):
            verts.extend(outer[c])
        base_in = len(verts)
        for c in range(cols):
            verts.extend(inner[c])
        R = rows + 1
        faces = []
        for c in range(cols - 1):
            for r in range(rows):
                a, b = c * R + r, (c + 1) * R + r
                faces.append((a, a + 1, b + 1, b))
                faces.append((base_in + a, base_in + b, base_in + b + 1, base_in + a + 1))
        for r in range(rows):
            # Costados.
            a = r
            faces.append((a, base_in + a, base_in + a + 1, a + 1))
            a = (cols - 1) * R + r
            faces.append((a, a + 1, base_in + a + 1, base_in + a))
        for c in range(cols - 1):
            # Raíz y borde de abajo.
            a, b = c * R, (c + 1) * R
            faces.append((a, b, base_in + b, base_in + a))
            a, b = c * R + rows, (c + 1) * R + rows
            faces.append((a, base_in + a, base_in + b, b))
        self.add_mesh(verts, faces)
        return outer

    # -- pintura (líneas y brillos: no se funden, se proyectan después)

    def stroke(self, points, width, ink=False):
        """Línea oscura apoyada sobre el pelo (se pega a la superficie al
        final, ver add_strokes): `width(t)` el medio ancho por el largo.
        ink: negra como el contorno (G y B), para las separaciones entre
        mechones que se tapan (las vueltas de una trenza)."""
        if not hasattr(self, "strokes"):
            self.strokes = []
        self.strokes.append((points, width, ink))

    def paint_tube(self, points, radius, channel):
        spine = catmull(points, 0.01)
        self.paint.append((spine, radius, channel))


# ------------------------------------------------------------------ armado

def _new_object(name, verts, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(v.x, -v.z, v.y) for v in verts], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _apply_modifiers(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    mesh = bpy.data.meshes.new_from_object(ev, depsgraph=dg)
    obj.modifiers.clear()
    old = obj.data
    obj.data = mesh
    bpy.data.meshes.remove(old)


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)


def fuse(builder, name, voxel=0.0075, smooth=4, target_tris=7000):
    """Funde todas las piezas en una malla suave y la deja con pocos triángulos."""
    obj = _new_object(name, builder.verts, builder.faces)
    m = obj.modifiers.new("remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    m.use_smooth_shade = True
    _apply_modifiers(obj)
    if smooth:
        s = obj.modifiers.new("smooth", "SMOOTH")
        s.factor = 0.5
        s.iterations = smooth
        _apply_modifiers(obj)
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris > target_tris:
        d = obj.modifiers.new("dec", "DECIMATE")
        d.ratio = target_tris / tris
        _apply_modifiers(obj)
    obj.data.validate()
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def to_godot(v):
    return Vector((v.x, v.z, -v.y))


def colorize(obj, builder, shade_dot=-0.2, shade_fn=None, smooth_iters=8):
    """Colores por vértice (ver arriba): sombra en la cara de adentro (con el
    borde suavizado, así no quedan puntitos) y las líneas/brillos pintados."""
    mesh = obj.data
    attr = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    mesh.color_attributes.active_color = attr
    paint = builder.paint
    vals = []
    for v in mesh.vertices:
        p = to_godot(v.co)
        n = to_godot(v.normal).normalized()
        out = outward(p)
        d = n.dot(out)
        # Sombra: continuo, la mitad (0.5) justo en shade_dot.
        r = min(max(0.5 - (d - shade_dot) * 2.5, 0.0), 1.0)
        # Arriba de la cabeza no hay sombra (la raíz de los mechones que
        # mira para adelante quedaría como un filo oscuro sobre la frente).
        r *= 1.0 - min(max((p.y - 0.22) / 0.08, 0.0), 1.0)
        if shade_fn:
            r = shade_fn(p, n, r)
        g = 0.0
        b = 0.0
        for spine, radius, channel in paint:
            best = min((p - s).length for s in spine)
            val = min(max(0.5 + (radius - best) / radius * 0.5, 0.0), 1.0)
            if channel == "line":
                b = max(b, val)
            else:
                g = max(g, val)
        vals.append([r, g, b])
    vals = np.array(vals)
    nb = [[] for _ in mesh.vertices]
    for e in mesh.edges:
        a, b2 = e.vertices
        nb[a].append(b2)
        nb[b2].append(a)
    for _ in range(smooth_iters):
        new = vals.copy()
        for i, ns in enumerate(nb):
            if ns:
                new[i, 0] = 0.5 * vals[i, 0] + 0.5 * vals[ns, 0].mean()
        vals = new
    for i in range(len(mesh.vertices)):
        attr.data[i].color = (float(vals[i, 0]), float(vals[i, 1]), float(vals[i, 2]), 1.0)


def add_strokes(obj, builder, lift=0.004):
    """Pega las líneas (`Builder.stroke`) sobre la superficie del pelo: tiras
    finitas que siguen la superficie, color de línea (B = 1), sin contorno."""
    strokes = getattr(builder, "strokes", [])
    if not strokes:
        return
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bvh = BVHTree.FromBMesh(bm)
    col = bm.verts.layers.float_color.get("Color")
    for points, width, ink in strokes:
        color = (0.0, 1.0, 1.0, 1.0) if ink else (0.0, 0.0, 1.0, 1.0)
        spine = catmull(points, 0.008)
        n = len(spine)
        if n < 2:
            continue
        lens = [0.0]
        for i in range(1, n):
            lens.append(lens[-1] + (spine[i] - spine[i - 1]).length)
        made = []
        for i, p in enumerate(spine):
            pb = Vector((p.x, -p.z, p.y))
            loc, nrm, _f, _d = bvh.find_nearest(pb)
            if loc is None:
                continue
            t = lens[i] / lens[-1] if lens[-1] > 0 else 0
            tan = (spine[min(i + 1, n - 1)] - spine[max(i - 1, 0)])
            tb = Vector((tan.x, -tan.z, tan.y)).normalized()
            side = tb.cross(nrm).normalized()
            w = max(width(t), 0.0005)
            c = loc + nrm * lift
            made.append((c - side * w, c + side * w, nrm))
        prev = None
        for a, b, nrm in made:
            va, vb = bm.verts.new(a), bm.verts.new(b)
            for vv in (va, vb):
                vv[col] = color
            if prev:
                try:
                    f = bm.faces.new((prev[0], va, vb, prev[1]))
                    f.normal_update()
                    if f.normal.dot(nrm) < 0:
                        f.normal_flip()
                except ValueError:
                    pass
            prev = (va, vb)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True


def add_loose(obj, builder, shade_dot=-0.2):
    """Suma las piezas sueltas a la malla (sin fundir), con su color."""
    if not builder.loose:
        return
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    col = bm.verts.layers.float_color.get("Color")
    for verts, faces, color in builder.loose:
        bv = [bm.verts.new((v.x, -v.z, v.y)) for v in verts]
        new_faces = []
        for f in faces:
            try:
                new_faces.append(bm.faces.new([bv[i] for i in f]))
            except ValueError:
                pass
        bmesh.ops.recalc_face_normals(bm, faces=new_faces)
        for f in new_faces:
            f.smooth = True
        for v in bv:
            v.normal_update()
        for v in bv:
            if color is not None:
                v[col] = (color[0], color[1], color[2], 1.0)
            else:
                p = to_godot(v.co)
                n = to_godot(v.normal).normalized()
                d = n.dot(outward(p))
                r = min(max(0.5 - (d - shade_dot) * 2.5, 0.0), 1.0)
                v[col] = (r, 0.0, 0.0, 1.0)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()


# ------------------------------------------------------------------ movimiento

# Cómo se mueve cada vértice en el juego (ver HairModels): va en la UV,
#   u = cuánto sigue al pecho en vez de a la cabeza (0 arriba ... 1 desde los
#       hombros): así el pelo largo no se mete en el cuerpo cuando la cabeza gira.
#   v = cuánto se balancea (el resorte del pelo): 0 pegado a la cabeza, 1 las
#       puntas que cuelgan. Lo que cae adelante, sobre el pecho, no se va para
#       atrás (eso lo decide el juego: hair_model.gdshader).
BODY_TOP, BODY_LOW = -0.42, -0.75


def weights_at(p, skin, sway_top=-0.25, sway_len=0.6, sway=1.0, follow=1.0):
    """(sigue al pecho, balanceo) del punto p (espacio de la cabeza) que está
    a `skin` del cráneo. `follow`: cuánto sigue al pecho lo de abajo (una
    barba va más con el mentón)."""
    body = smooth01((BODY_TOP - p.y) / (BODY_TOP - BODY_LOW)) * follow
    w = smooth01((sway_top - p.y) / sway_len) * smooth01((skin - 0.06) / 0.1)
    return body, w * sway


def add_weights(obj, builder, **kw):
    """Guarda en la UV los pesos de movimiento de cada vértice (ver arriba).
    El exportador glTF da vuelta la v (1 - v): se guarda al revés."""
    mesh = obj.data
    per_vertex = []
    for v in mesh.vertices:
        p = to_godot(v.co)
        per_vertex.append(weights_at(p, builder.skin_dist(p), **kw))
    uv = mesh.uv_layers.new(name="move")
    for loop in mesh.loops:
        b, w = per_vertex[loop.vertex_index]
        uv.data[loop.index].uv = (b, 1.0 - w)


def export(obj, path):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True,
        export_normals=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_materials="NONE", export_apply=False,
    )
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    print("  ->", os.path.basename(path), tris, "triángulos")
